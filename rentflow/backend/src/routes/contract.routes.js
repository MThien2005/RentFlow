const express = require("express");
const { authenticate } = require("../middlewares/auth.middleware");
const { createContractTerminationController } = require("../controllers/contract-termination.controller");

function createContractRoutes({ authorization, service }) {
  const router = express.Router();
  const controller = createContractTerminationController(service);
  router.use(authenticate, authorization.loadBusinessUser);
  router.get(
    "/properties/:propertyId/active-room-rents",
    authorization.requireRole("OWNER", "MANAGER"),
    authorization.requirePermission("contracts"),
    controller.activeRoomRents,
  );
  router.use(authorization.requireRole("OWNER"));
  router.get("/:id/termination-preview", controller.preview);
  router.post("/:id/terminate", controller.terminate);
  router.patch("/:id/terms", controller.updateTerms);
  router.get("/:id/deletion-preview", controller.deletionPreview);
  router.post("/:id/delete", controller.deleteOrArchive);
  return router;
}

module.exports = { createContractRoutes };
