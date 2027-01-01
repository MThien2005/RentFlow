function requireEnabledWrites(enabled) {
  return function writeMode(req, res, next) {
    if (enabled || !["POST", "PUT", "PATCH", "DELETE"].includes(req.method)) {
      return next();
    }
    return res.status(503).json({
      success: false,
      error: { code: "WRITES_PAUSED", message: "Thao tác ghi đang tạm dừng để bảo toàn dữ liệu." },
    });
  };
}

module.exports = { requireEnabledWrites };
