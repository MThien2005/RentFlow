const INVALID_TOKEN_CODES = new Set([
  "auth/argument-error",
  "auth/id-token-expired",
  "auth/id-token-revoked",
  "auth/invalid-id-token",
  "auth/invalid-user-token",
  "auth/user-not-found",
]);

function createAuthenticate(
  auth,
  writeDiagnostic = (entry) => {
    process.stderr.write(`${JSON.stringify(entry)}\n`);
  },
) {
  return async function authenticateRequest(req, res, next) {
    const authorization = req.headers.authorization;
    const match =
      typeof authorization === "string"
        ? /^Bearer\s+([^\s]+)$/i.exec(authorization.trim())
        : null;

    if (!match) {
      return res.status(401).json({
        success: false,
        error: {
          code: "AUTH_TOKEN_REQUIRED",
          message: "A Firebase ID token is required.",
        },
      });
    }

    const token = match[1];

    try {
      // Firebase Admin accepts Emulator-signed ID tokens only when the process
      // explicitly has FIREBASE_AUTH_EMULATOR_HOST. Production runtime config
      // rejects that variable, so Emulator tokens fail signature verification.
      const decodedToken = await auth.verifyIdToken(token, true);
      req.identity = {
        uid: decodedToken.uid,
        email: decodedToken.email || null,
        emailVerified: decodedToken.email_verified === true,
      };
      return next();
    } catch (error) {
      const firebaseCode = safeFirebaseCode(error?.code);
      if (!INVALID_TOKEN_CODES.has(firebaseCode)) {
        writeDiagnostic({
          severity: "ERROR",
          event: "firebase_id_token_verification_unavailable",
          requestId: req.requestId || null,
          firebaseCode: firebaseCode || "unknown",
        });
        return res.status(503).json({
          success: false,
          error: {
            code: "AUTH_VERIFICATION_UNAVAILABLE",
            message:
              "Không thể xác minh phiên đăng nhập lúc này. Vui lòng thử lại.",
          },
        });
      }
      writeDiagnostic({
        severity: "WARNING",
        event: "firebase_id_token_rejected",
        requestId: req.requestId || null,
        firebaseCode,
      });
      return res.status(401).json({
        success: false,
        error: {
          code: "AUTH_TOKEN_INVALID",
          message: "The Firebase ID token is invalid, expired, or revoked.",
        },
      });
    }
  };
}

let defaultAuthenticate;
function authenticate(req, res, next) {
  if (!defaultAuthenticate) {
    const { auth } = require("../config/firebase");
    defaultAuthenticate = createAuthenticate(auth);
  }
  return defaultAuthenticate(req, res, next);
}

function safeFirebaseCode(value) {
  return typeof value === "string" && /^[a-z0-9/_-]{1,100}$/.test(value)
    ? value
    : null;
}

module.exports = { authenticate, createAuthenticate, INVALID_TOKEN_CODES };
