function createRateLimiter({
  limit = 120,
  windowMs = 60_000,
  maxKeys = 10_000,
  now = Date.now,
} = {}) {
  if (!Number.isInteger(limit) || limit < 1 || !Number.isInteger(windowMs) || windowMs < 1) {
    throw new TypeError("Rate limiter requires positive integer limits.");
  }
  const buckets = new Map();
  let requests = 0;

  return function rateLimit(req, res, next) {
    if (req.path === "/health" || req.path?.startsWith("/health/")) return next();
    const key = req.ip || req.socket?.remoteAddress || "unknown";
    const time = now();
    let bucket = buckets.get(key);
    if (!bucket || time - bucket.startedAt >= windowMs) {
      if (buckets.size >= maxKeys && !buckets.has(key)) {
        for (const [candidate, value] of buckets) {
          if (time - value.startedAt >= windowMs) buckets.delete(candidate);
        }
      }
      if (buckets.size >= maxKeys && !buckets.has(key)) {
        return res.status(503).json({
          success: false,
          error: { code: "RATE_LIMIT_CAPACITY", message: "Tạm thời không thể tiếp nhận yêu cầu." },
        });
      }
      bucket = { startedAt: time, count: 0 };
      buckets.set(key, bucket);
    }

    bucket.count += 1;
    requests += 1;
    if (requests % 256 === 0) {
      for (const [candidate, value] of buckets) {
        if (time - value.startedAt >= windowMs) buckets.delete(candidate);
      }
    }
    res.set("RateLimit-Limit", String(limit));
    res.set("RateLimit-Remaining", String(Math.max(0, limit - bucket.count)));
    if (bucket.count > limit) {
      res.set("Retry-After", String(Math.max(1, Math.ceil((windowMs - (time - bucket.startedAt)) / 1000))));
      return res.status(429).json({
        success: false,
        error: { code: "RATE_LIMITED", message: "Bạn thao tác quá nhanh. Vui lòng thử lại sau." },
      });
    }
    return next();
  };
}

module.exports = { createRateLimiter };
