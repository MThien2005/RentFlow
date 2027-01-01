function createBillingController(service) {
  return {
    issueInvoice: async (req, res) => run(res, () =>
      service.issueInvoice(req.businessUser, req.body)),
    recordCashPayment: async (req, res) => run(res, () =>
      service.recordCashPayment(req.params.invoiceId, req.businessUser, req.body)),
    deleteInvoice: async (req, res) => run(res, () =>
      service.deleteInvoice(req.params.invoiceId, req.businessUser, req.body)),
  };
}

async function run(res, operation) {
  try {
    const data = await operation();
    return res.status(200).json({ success: true, data });
  } catch (error) {
    if (Number.isInteger(error.status)) {
      return res.status(error.status).json({ success: false, error: { code: error.code || "BILLING_OPERATION_FAILED", message: error.message } });
    }
    console.error("Billing API operation failed:", error.code || "unknown");
    return res.status(500).json({ success: false, error: { code: "BILLING_OPERATION_FAILED", message: "Không thể hoàn tất thao tác hóa đơn." } });
  }
}

module.exports = { createBillingController };
