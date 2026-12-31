function createLifecycleController(service) {
  return {
    property: (req, res) => run(res, () => service.deleteOrArchiveProperty(req.params.propertyId, req.businessUser)),
    room: (req, res) => run(res, () => service.deleteOrArchiveRoom(req.params.roomId, req.businessUser, false)),
    archiveRoom: (req, res) => run(res, () => service.deleteOrArchiveRoom(req.params.roomId, req.businessUser, true)),
    tenant: (req, res) => run(res, () => service.deleteOrArchiveTenant(req.params.tenantId, req.businessUser)),
    utilityReading: (req, res) => run(res, () => service.deleteUnusedUtilityReading(req.params.readingId, req.params.propertyId, req.businessUser)),
    service: (req, res) => run(res, () => service.removeOrArchiveService(req.params.serviceId, req.businessUser)),
    utilityRate: (req, res) => run(res, () => service.removeOrArchiveUtilityRate(req.params.rateId, req.params.propertyId, req.businessUser)),
    notification: (req, res) => run(res, () => service.hidePersonalNotification(req.params.notificationId, req.businessUser)),
    cancelMaintenance: (req, res) => run(res, () => service.cancelPendingMaintenance(req.params.requestId, req.businessUser)),
  };
}
async function run(res, operation) {
  try { return res.status(200).json({ success: true, data: await operation() }); }
  catch (error) {
    if (Number.isInteger(error.status)) return res.status(error.status).json({ success: false, error: { code: error.code || "LIFECYCLE_OPERATION_FAILED", message: error.message } });
    const code = String(error.code || "unknown");
    // Firestore FAILED_PRECONDITION commonly means a missing index or an
    // invalid transaction operation. Its message contains query/index metadata
    // only; log a bounded version for diagnosis without logging request data,
    // headers, tokens, or document contents.
    const diagnostic = code === "9" || code === "failed-precondition"
      ? String(error.message || "").slice(0, 300)
      : undefined;
    console.error(JSON.stringify({
      severity: "ERROR",
      event: "lifecycle_operation_failed",
      firebaseCode: code,
      ...(diagnostic ? { diagnostic } : {}),
    }));
    return res.status(500).json({ success: false, error: { code: "LIFECYCLE_OPERATION_FAILED", message: "Không thể hoàn tất thao tác dữ liệu." } });
  }
}
module.exports = { createLifecycleController };
