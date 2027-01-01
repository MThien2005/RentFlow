function createContractDocumentController(service) {
  return {
    generate: async (req, res) => {
      try {
        if (!req.file || !Buffer.isBuffer(req.file.buffer)) {
          return res.status(400).json({ success: false, error: { code: "PDF_REQUIRED", message: "Hãy chọn tệp PDF mẫu." } });
        }
        let overrides = {};
        if (typeof req.body?.overrides === "string" && req.body.overrides.length <= 12_000) {
          try { overrides = JSON.parse(req.body.overrides); } catch (_) {
            return res.status(400).json({ success: false, error: { code: "PDF_OVERRIDES_INVALID", message: "Thông tin bổ sung không hợp lệ." } });
          }
        }
        const result = await service.generate({
          contractId: req.params.id,
          ownerId: req.businessUser.ownerId,
          pdfBytes: req.file.buffer,
          overrides,
        });
        res.set({
          "Content-Type": "application/pdf",
          "Content-Disposition": `attachment; filename="rentflow-contract-${safeFilename(req.params.id)}.pdf"`,
          "Cache-Control": "no-store, private",
          "X-RentFlow-Pdf-Pages": String(result.pageCount),
          "X-RentFlow-Pdf-Filled-Fields": Buffer.from(JSON.stringify(result.filledFields)).toString("base64url"),
          "X-RentFlow-Pdf-Review-Fields": Buffer.from(JSON.stringify(result.reviewFields)).toString("base64url"),
          "X-RentFlow-Pdf-Field-Statuses": Buffer.from(JSON.stringify(result.fieldStatuses)).toString("base64url"),
        });
        return res.status(200).send(result.pdfBytes);
      } catch (error) {
        if (Number.isInteger(error.status)) {
          return res.status(error.status).json({ success: false, error: { code: error.code, message: error.message } });
        }
        process.stderr.write(`${JSON.stringify({ severity: "ERROR", event: "contract_pdf_generation_failed", code: error.code || "unknown" })}\n`);
        return res.status(500).json({ success: false, error: { code: "PDF_GENERATION_FAILED", message: "Không thể tạo PDF hợp đồng lúc này." } });
      }
    },
  };
}

function safeFilename(value) {
  return String(value).replace(/[^A-Za-z0-9_-]/g, "_").slice(0, 80) || "contract";
}

module.exports = { createContractDocumentController };
