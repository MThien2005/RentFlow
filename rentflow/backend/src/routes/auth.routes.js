const express = require("express");
const { getMe } = require("../controllers/auth.controller");
const { authenticate } = require("../middlewares/auth.middleware");

function createAuthRoutes(authorization) {
  const router = express.Router();
  router.get("/me", authenticate, authorization.loadBusinessUser, getMe);
  return router;
}

module.exports = { createAuthRoutes };
