
// Local .env is Emulator-only. Never load it into Staging or Production.
if (!new Set(["staging", "production"]).has(process.env.NODE_ENV)) {
  require("dotenv").config();
}

const app = require("./app");
const {
  notFound,
  centralizedErrorHandler,
} = require("./middlewares/request-observability.middleware");

// Terminal handlers are installed by the production/local process entrypoint
// after route registration, so injected test routes can still run in tests.
app.use(notFound);
app.use(centralizedErrorHandler);

const PORT = Number(process.env.PORT || 3000);
const HOST = process.env.HOST || (process.env.NODE_ENV === "production" ? "0.0.0.0" : "127.0.0.1");

if (!Number.isInteger(PORT) || PORT < 1 || PORT > 65535) {
  throw new Error("PORT must be an integer between 1 and 65535.");
}
if (typeof HOST !== "string" || !HOST.trim()) {
  throw new Error("HOST must be a non-empty bind address.");
}
if (process.env.NODE_ENV === "production" && ["127.0.0.1", "::1", "localhost"].includes(HOST)) {
  throw new Error("Production must bind to a host-reachable interface.");
}

const server = app.listen(PORT, HOST, () => {
  console.log("==============================");
  console.log("RentFlow Backend is running");
  console.log(`Server: http://${HOST}:${PORT}`);
  console.log(`Liveness: http://localhost:${PORT}/api/health/live`);
  console.log(`Readiness: http://localhost:${PORT}/api/health/ready`);
  console.log("==============================");
});

server.keepAliveTimeout = 5_000;
server.headersTimeout = 10_000;
server.requestTimeout = 30_000;

let shuttingDown = false;
function shutdown(signal) {
  if (shuttingDown) return;
  shuttingDown = true;
  console.log(`Received ${signal}; closing HTTP server.`);
  const forceClose = setTimeout(() => server.closeAllConnections(), 10_000);
  forceClose.unref();
  server.close((error) => {
    clearTimeout(forceClose);
    if (error) {
      console.error("HTTP server shutdown failed.");
      process.exitCode = 1;
    }
  });
}

process.once("SIGINT", () => shutdown("SIGINT"));
process.once("SIGTERM", () => shutdown("SIGTERM"));
