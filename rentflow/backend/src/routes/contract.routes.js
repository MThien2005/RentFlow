const express = require("express");
const { authenticate } = require("../middlewares/auth.middleware");
const { createContractTerminationController } = require("../controllers/contract-termination.controller");
const { createContractDocumentController } = require("../controllers/contract-document.controller");
const multer = require("multer");

function createContractRoutes({ authorization, service, documentService }) {
  const router = express.Router();
  const controller = createContractTerminationController(service);
  const documentController = documentService ? createContractDocumentController(documentService) : null;
  const pdfUpload = multer({
    storage: multer.memoryStorage(),
    limits: { fileSize: 2 * 1024 * 1024, files: 1, fields: 1, parts: 2 },
    fileFilter: (_req, file, done) => {
      if (file.fieldname !== "template") return done(new Error("Unexpected upload field."));
      done(null, true);
    },
  });
  const parsePdfUpload = (req, res, next) => pdfUpload.single("template")(req, res, (error) => {
    if (!error) return next();
    if (error instanceof multer.MulterError) {
      const tooLarge = error.code === "LIMIT_FILE_SIZE";
      return res.status(tooLarge ? 413 : 400).json({
        success: false,
        error: {
          code: tooLarge ? "PDF_SIZE_INVALID" : "PDF_UPLOAD_INVALID",
          message: tooLarge ? "PDF phải có dung lượng tối đa 2 MB." : "Yêu cầu tải PDF không hợp lệ.",
        },
      });
    }
    return res.status(400).json({ success: false, error: { code: "PDF_UPLOAD_INVALID", message: "Yêu cầu tải PDF không hợp lệ." } });
  });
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
  router.post("/:id/documents/generate", parsePdfUpload, (req, res, next) => {
    if (!documentController) return res.status(503).json({ success: false, error: { code: "PDF_GENERATION_UNAVAILABLE", message: "Chức năng tạo PDF hợp đồng chưa sẵn sàng." } });
    return documentController.generate(req, res, next);
  });
  return router;
}

module.exports = { createContractRoutes };
