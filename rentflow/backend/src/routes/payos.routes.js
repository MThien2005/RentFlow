"use strict";

const express = require("express");
const { authenticate } = require("../middlewares/auth.middleware");
const { createPayosController } = require("../controllers/payos.controller");

function createPayosRoutes({ authorization, service }) {
  const router = express.Router();
  const controller = createPayosController(service);

  // Provider webhooks are authenticated by their HMAC and provider-state check,
  // not by Firebase user tokens.
  router.get("/return", controller.paymentReturn);
  router.get("/cancel", controller.paymentCancel);
  router.post("/payos/webhooks/:ownerId", controller.webhook);
  router.use(authenticate, authorization.loadBusinessUser);
  router.get("/owner-channel", authorization.requireRole("OWNER"), controller.getOwnerChannel);
  router.put("/owner-channel", authorization.requireRole("OWNER"), controller.connectOwnerChannel);
  router.patch("/owner-channel", authorization.requireRole("OWNER"), controller.setEnabled);
  router.delete("/owner-channel", authorization.requireRole("OWNER"), controller.disconnect);
  router.post("/invoices/:invoiceId/cancel-checkout", authorization.requireRole("OWNER"), controller.cancelInvoiceCheckout);
  router.post("/invoices/:invoiceId/checkout", authorization.requireRole("TENANT"), controller.createCheckout);
  router.get("/invoices/:invoiceId/status", authorization.requireRole("TENANT"), controller.paymentStatus);
  return router;
}

module.exports = { createPayosRoutes };
