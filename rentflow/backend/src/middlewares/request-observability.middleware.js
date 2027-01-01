const { randomUUID } = require("node:crypto");

function requestObservability(req, res, next) {
  const requestId = randomUUID();
  const startedAt = process.hrtime.bigint();
  req.requestId = requestId;
  res.set("X-Request-Id", requestId);
  res.once("finish", () => {
    const durationMs = Number(process.hrtime.bigint() - startedAt) / 1_000_000;
    process.stdout.write(`${JSON.stringify({
      severity: "INFO",
      event: "http_request_complete",
      requestId,
      method: req.method,
      status: res.statusCode,
      durationMs: Math.round(durationMs * 100) / 100,
    })}\n`);
  });
  next();
}

function notFound(req, res) {
  return res.status(404).json({
    success: false,
    error: { code: "ROUTE_NOT_FOUND", message: "Không tìm thấy API." },
  });
}

function centralizedErrorHandler(error, req, res, _next) {
  if (res.headersSent) return;
  const status = error?.type === "entity.too.large" ? 413
    : error instanceof SyntaxError && error.status === 400 ? 400
      : 500;
  const code = status === 413 ? "REQUEST_TOO_LARGE"
    : status === 400 ? "INVALID_JSON"
      : "INTERNAL_ERROR";
  process.stderr.write(`${JSON.stringify({
    severity: status >= 500 ? "ERROR" : "WARNING",
    event: "http_request_error",
    requestId: req.requestId || null,
    status,
    code,
  })}\n`);
  return res.status(status).json({
    success: false,
    error: {
      code,
      message: status === 413 ? "Dữ liệu gửi lên vượt quá giới hạn." :
        status === 400 ? "JSON gửi lên không hợp lệ." : "Máy chủ không thể xử lý yêu cầu.",
    },
  });
}

module.exports = { requestObservability, notFound, centralizedErrorHandler };
