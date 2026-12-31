"use strict";

function createPayosController(service) {
  return {
    paymentReturn: (_req, res) => paymentLanding(res, "Đã quay lại RentFlow", "Hãy mở ứng dụng RentFlow và kiểm tra trạng thái hóa đơn. Trang này không xác nhận thanh toán."),
    paymentCancel: (_req, res) => paymentLanding(res, "Đã quay lại RentFlow", "Yêu cầu thanh toán có thể đã bị hủy hoặc chưa hoàn tất. Mở ứng dụng RentFlow để kiểm tra trạng thái."),
    getOwnerChannel: (req, res) => run(res, () => service.getOwnerChannel(req.businessUser)),
    connectOwnerChannel: (req, res) => run(res, () => service.connectOwnerChannel(
      req.businessUser, req.body, { requestId: req.requestId || null },
    )),
    setEnabled: (req, res) => run(res, () => service.setOwnerChannelEnabled(req.businessUser, req.body?.enabled)),
    disconnect: (req, res) => run(res, () => service.disconnectOwnerChannel(req.businessUser)),
    cancelInvoiceCheckout: (req, res) => run(res, () => service.cancelInvoiceCheckout(req.businessUser, req.params.invoiceId)),
    createCheckout: (req, res) => run(res, () => service.createCheckout(req.businessUser, req.params.invoiceId)),
    paymentStatus: (req, res) => run(res, () => service.getTenantPaymentStatus(req.businessUser, req.params.invoiceId)),
    webhook: async (req, res) => {
      try {
        const result = await service.receiveWebhook(req.params.ownerId, req.body);
        return res.status(200).json({ success: true, data: result });
      } catch (error) {
        if (Number.isInteger(error.status)) {
          return res.status(error.status).json({ success: false,
            error: { code: error.code || "PAYOS_WEBHOOK_FAILED", message: error.message } });
        }
        process.stderr.write(`${JSON.stringify({ severity: "ERROR", event: "payos_webhook_failed",
          requestId: req.requestId || null, code: error.code || "unknown" })}\n`);
        return res.status(503).json({ success: false,
          error: { code: "PAYOS_WEBHOOK_RETRY", message: "Chưa lưu được kết quả webhook; payOS có thể gửi lại." } });
      }
    },
  };
}

function paymentLanding(res, title, message) {
  res.status(200).set({
    "cache-control": "no-store",
    "content-security-policy": "default-src 'none'; style-src 'unsafe-inline'; base-uri 'none'; frame-ancestors 'none'",
    "x-content-type-options": "nosniff",
  }).type("html").send(`<!doctype html><html lang="vi"><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><title>${title}</title><body style="font:16px system-ui;max-width:36rem;margin:4rem auto;padding:1rem"><h1>${title}</h1><p>${message}</p></body></html>`);
}

async function run(res, operation) {
  try { return res.status(200).json({ success: true, data: await operation() }); }
  catch (error) {
    if (Number.isInteger(error.status)) return res.status(error.status).json({ success: false,
      error: { code: error.code || "PAYOS_OPERATION_FAILED", message: error.message } });
    process.stderr.write(`${JSON.stringify({ severity: "ERROR", event: "payos_api_failed",
      code: error.code || "unknown" })}\n`);
    return res.status(500).json({ success: false,
      error: { code: "PAYOS_OPERATION_FAILED", message: "Không thể hoàn tất thao tác thanh toán." } });
  }
}

module.exports = { createPayosController };
