const { ContractTerminationError } = require("../services/contract-termination.service");

function createContractTerminationController(service) {
  return {
    activeRoomRents: async (req, res) => {
      try {
        const data = await service.activeRoomRents(req.params.propertyId, req.businessUser);
        return res.status(200).json({ success: true, data });
      } catch (error) {
        return respondError(res, error);
      }
    },
    preview: async (req, res) => {
      try {
        const data = await service.preview(req.params.id, req.businessUser.ownerId);
        return res.status(200).json({ success: true, data });
      } catch (error) {
        return respondError(res, error);
      }
    },
    terminate: async (req, res) => {
      try {
        const data = await service.terminate(req.params.id, req.businessUser, req.body);
        return res.status(200).json({ success: true, data });
      } catch (error) {
        return respondError(res, error);
      }
    },
    updateTerms: async (req, res) => {
      try {
        const data = await service.updateTerms(req.params.id, req.businessUser, req.body);
        return res.status(200).json({ success: true, data });
      } catch (error) {
        return respondError(res, error);
      }
    },
    deletionPreview: async (req, res) => {
      try {
        const data = await service.deletionPreview(req.params.id, req.businessUser);
        res.status(200).json({ success: true, data });
      } catch (error) { return respondError(res, error); }
    },
    deleteOrArchive: async (req, res) => {
      try {
        const data = await service.deleteOrArchive(req.params.id, req.businessUser, req.body);
        res.status(200).json({ success: true, data });
      } catch (error) { return respondError(res, error); }
    },
  };
}

function respondError(res, error) {
  if (error instanceof ContractTerminationError || Number.isInteger(error.status)) {
    return res.status(error.status).json({
      success: false,
      error: {
        code: error.code || "CONTRACT_TERMINATION_FAILED",
        message: error.message,
        ...(error.blockers ? { blockers: error.blockers } : {}),
      },
    });
  }
  console.error("Contract termination request failed:", error.code || "unknown");
  return res.status(500).json({
    success: false,
    error: { code: "CONTRACT_TERMINATION_FAILED", message: "Không thể xử lý thanh lý hợp đồng." },
  });
}

module.exports = { createContractTerminationController };
