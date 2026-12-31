const test = require("node:test");
const assert = require("node:assert/strict");
const { createAuthenticate } = require("../src/middlewares/auth.middleware");

function response() {
  return {
    statusCode: 200,
    body: null,
    status(code) {
      this.statusCode = code;
      return this;
    },
    json(value) {
      this.body = value;
      return this;
    },
  };
}

test("known invalid, expired, and revoked Firebase tokens return 401", async () => {
  for (const code of [
    "auth/invalid-id-token",
    "auth/id-token-expired",
    "auth/id-token-revoked",
  ]) {
    const diagnostics = [];
    const middleware = createAuthenticate(
      {
        async verifyIdToken() {
          throw Object.assign(new Error("private"), { code });
        },
      },
      (entry) => diagnostics.push(entry),
    );
    const res = response();
    await middleware(
      { headers: { authorization: "Bearer firebase-token" } },
      res,
      () => {},
    );
    assert.equal(res.statusCode, 401);
    assert.equal(res.body.error.code, "AUTH_TOKEN_INVALID");
    assert.equal(diagnostics[0].firebaseCode, code);
    assert.equal(JSON.stringify(diagnostics).includes("firebase-token"), false);
    assert.equal(JSON.stringify(diagnostics).includes("private"), false);
  }
});

test("Firebase Auth or IAM verification failures return 503 with safe diagnostics", async () => {
  const diagnostics = [];
  const middleware = createAuthenticate(
    {
      async verifyIdToken() {
        throw Object.assign(new Error("private token-shaped text"), {
          code: "auth/insufficient-permission",
        });
      },
    },
    (entry) => diagnostics.push(entry),
  );
  const res = response();
  await middleware(
    { headers: { authorization: "Bearer firebase-token" }, requestId: "req-1" },
    res,
    () => {},
  );
  assert.equal(res.statusCode, 503);
  assert.equal(res.body.error.code, "AUTH_VERIFICATION_UNAVAILABLE");
  assert.deepEqual(diagnostics[0], {
    severity: "ERROR",
    event: "firebase_id_token_verification_unavailable",
    requestId: "req-1",
    firebaseCode: "auth/insufficient-permission",
  });
  assert.equal(JSON.stringify(diagnostics).includes("firebase-token"), false);
  assert.equal(JSON.stringify(diagnostics).includes("private"), false);
});

test("valid Firebase ID token passes its decoded identity", async () => {
  const middleware = createAuthenticate({
    async verifyIdToken(token, checkRevoked) {
      assert.equal(token, "valid-token");
      assert.equal(checkRevoked, true);
      return {
        uid: "owner-1",
        email: "owner@example.test",
        email_verified: true,
      };
    },
  });
  const req = { headers: { authorization: "Bearer valid-token" } };
  const res = response();
  let continued = false;
  await middleware(req, res, () => {
    continued = true;
  });
  assert.equal(continued, true);
  assert.deepEqual(req.identity, {
    uid: "owner-1",
    email: "owner@example.test",
    emailVerified: true,
  });
});
