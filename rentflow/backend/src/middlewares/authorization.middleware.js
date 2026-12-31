const { AuthServiceError } = require("../services/auth.service");

function createAuthorizationMiddleware(authService) {
  async function loadBusinessUser(req, res, next) {
    try {
      req.businessUser = await authService.resolveBusinessUser(req.identity.uid);
      return next();
    } catch (error) {
      if (error instanceof AuthServiceError) {
        return res.status(error.status).json({
          success: false,
          error: { code: error.code, message: error.message },
        });
      }
      console.error("Business profile lookup failed:", error.code || "unknown");
      return res.status(500).json({
        success: false,
        error: {
          code: "PROFILE_LOOKUP_FAILED",
          message: "Could not load the RentFlow account profile.",
        },
      });
    }
  }

  function requireRole(...allowedRoles) {
    return (req, res, next) => {
      if (!req.businessUser) {
        return res.status(500).json({
          success: false,
          error: { code: "AUTHORIZATION_NOT_INITIALIZED" },
        });
      }
      if (!allowedRoles.includes(req.businessUser.role)) {
        return res.status(403).json({
          success: false,
          error: {
            code: "ROLE_FORBIDDEN",
            message: "This role cannot use this operation.",
          },
        });
      }
      return next();
    };
  }

  /**
   * Protects an operation scoped to one Property. `propertyId` is a resource
   * selector, not an authorization claim: ownership and Manager assignment
   * are always reloaded from Firestore by AuthService.
   */
  function requirePermission(permission, getPropertyId = defaultPropertyId) {
    return async (req, res, next) => {
      const user = req.businessUser;
      if (!user) {
        return res.status(500).json({
          success: false,
          error: { code: "AUTHORIZATION_NOT_INITIALIZED" },
        });
      }

      const propertyId = getPropertyId(req);
      if (typeof propertyId !== "string" || !propertyId) {
        return res.status(400).json({
          success: false,
          error: {
            code: "PROPERTY_SCOPE_REQUIRED",
            message: "A propertyId is required for this operation.",
          },
        });
      }

      try {
        if (!(await authService.canAccessProperty(user, propertyId))) {
          return res.status(403).json({
            success: false,
            error: {
              code: "PROPERTY_FORBIDDEN",
              message: "This property is outside your access scope.",
            },
          });
        }

        if (user.role === "OWNER") return next();
        if (
          user.role === "MANAGER" &&
          user.manager.propertyIds.includes(propertyId) &&
          user.manager.permissions.includes(permission)
        ) {
          return next();
        }
        return res.status(403).json({
          success: false,
          error: {
            code: "PERMISSION_FORBIDDEN",
            message: "This account does not have the required permission.",
          },
        });
      } catch (error) {
        console.error("Permission check failed:", error.code || "unknown");
        return res.status(500).json({
          success: false,
          error: {
            code: "AUTHORIZATION_CHECK_FAILED",
            message: "Could not verify access to this property.",
          },
        });
      }
    };
  }

  return { loadBusinessUser, requireRole, requirePermission };
}

function defaultPropertyId(req) {
  return req.params.propertyId || req.query.propertyId || req.body?.propertyId;
}

module.exports = { createAuthorizationMiddleware };
