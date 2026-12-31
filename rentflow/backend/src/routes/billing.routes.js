const express = require("express");
const { authenticate } = require("../middlewares/auth.middleware");
const { createBillingController } = require("../controllers/billing.controller");

function createBillingRoutes({ authorization, service }) {
  const router = express.Router();
  const controller = createBillingController(service);
  router.use(authenticate, authorization.loadBusinessUser);
  router.post("/invoices", authorization.requirePermission("bills"), controller.issueInvoice);
  router.post("/invoices/:invoiceId/payments/cash", authorization.requireRole("OWNER"), controller.recordCashPayment);
  router.delete("/invoices/:invoiceId", authorization.requireRole("OWNER"), controller.deleteInvoice);
  return router;
}

module.exports = { createBillingRoutes };
