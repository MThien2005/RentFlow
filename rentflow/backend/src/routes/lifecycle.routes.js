const express = require("express");
const { authenticate } = require("../middlewares/auth.middleware");
const { createLifecycleController } = require("../controllers/lifecycle.controller");

function createLifecycleRoutes({ authorization, service }) {
  const router = express.Router();
  const controller = createLifecycleController(service);
  const ownerOnly = [authenticate, authorization.loadBusinessUser, authorization.requireRole("OWNER")];
  router.delete("/properties/:propertyId", ...ownerOnly, controller.property);
  router.delete("/rooms/:roomId", ...ownerOnly, controller.room);
  router.post("/rooms/:roomId/archive", ...ownerOnly, controller.archiveRoom);
  router.delete("/tenants/:tenantId", ...ownerOnly, controller.tenant);
  router.delete("/properties/:propertyId/utility-readings/:readingId", authenticate, authorization.loadBusinessUser,
    authorization.requirePermission("utilityReadings"), controller.utilityReading);
  router.delete("/services/:serviceId", ...ownerOnly, controller.service);
  router.delete("/properties/:propertyId/utility-rates/:rateId", ...ownerOnly, controller.utilityRate);
  router.delete("/notifications/:notificationId", authenticate, authorization.loadBusinessUser, controller.notification);
  router.post("/maintenance/:requestId/cancel", authenticate, authorization.loadBusinessUser,
    authorization.requireRole("TENANT"), controller.cancelMaintenance);
  return router;
}
module.exports = { createLifecycleRoutes };
