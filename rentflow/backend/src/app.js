const express = require("express");
const helmet = require("helmet");
const { db, runtime } = require("./config/firebase");
const { UserRepository } = require("./repositories/user.repository");
const { AuthService } = require("./services/auth.service");
const {
  createAuthorizationMiddleware,
} = require("./middlewares/authorization.middleware");
const { createAuthRoutes } = require("./routes/auth.routes");
const { ContractRepository } = require("./repositories/contract.repository");
const { ContractTerminationService } = require("./services/contract-termination.service");
const { createContractRoutes } = require("./routes/contract.routes");
const { ContractDocumentRepository } = require("./repositories/contract-document.repository");
const { ContractDocumentService } = require("./services/contract-document.service");
const { BillingRepository } = require("./repositories/billing.repository");
const { BillingService } = require("./services/billing.service");
const { createBillingRoutes } = require("./routes/billing.routes");
const { PayosRepository } = require("./repositories/payos.repository");
const { PayosService } = require("./services/payos.service");
const { createPayosRoutes } = require("./routes/payos.routes");
const { LifecycleRepository } = require("./repositories/lifecycle.repository");
const { LifecycleService } = require("./services/lifecycle.service");
const { createLifecycleRoutes } = require("./routes/lifecycle.routes");
const { createRateLimiter } = require("./middlewares/rate-limit.middleware");
const { requireEnabledWrites } = require("./middlewares/write-mode.middleware");
const { requestObservability } = require("./middlewares/request-observability.middleware");
const { createVercelWifMiddleware } = require("./config/vercel-wif-credential");

const app = express();
const trustProxyHops = process.env.TRUST_PROXY_HOPS === undefined
  ? (runtime.environment === "production" || process.env.VERCEL === "1" ? 1 : 0)
  : Number(process.env.TRUST_PROXY_HOPS);
if (!Number.isInteger(trustProxyHops) || trustProxyHops < 0 || trustProxyHops > 3) {
  throw new Error("TRUST_PROXY_HOPS must be an integer between 0 and 3.");
}
app.set("trust proxy", trustProxyHops);
const authService = new AuthService(new UserRepository(db));
const authorization = createAuthorizationMiddleware(authService);

app.use(helmet());
app.use(requestObservability);
app.use("/api", createRateLimiter({
  limit: Number(process.env.API_RATE_LIMIT_PER_MINUTE || 120),
  windowMs: 60_000,
}));
if (process.env.VERCEL === "1") app.use(createVercelWifMiddleware());
app.use(express.json({ limit: "32kb" }));

function live(_req, res) {
  res.status(200).json({
    success: true,
    status: "live",
    environment: runtime.environment,
    timestamp: new Date().toISOString(),
  });
}
app.get("/api/health", live);
app.get("/api/health/live", live);

async function ready(_req, res) {
  try {
    await db.collection("RentFlowSystemHealth").limit(1).get();
    res.status(200).json({
      success: true,
      status: "ready",
      dependencies: { firestore: "ready" },
      writesEnabled: runtime.writesEnabled,
      environment: runtime.environment,
    });
  } catch (error) {
    process.stderr.write(`${JSON.stringify({
      severity: "ERROR",
      event: "readiness_check_failed",
      dependency: "firestore",
      code: error.code || "unknown",
    })}\n`);
    res.status(503).json({
      success: false,
      status: "not_ready",
      dependencies: { firestore: "unavailable" },
    });
  }
}
app.get("/api/health/ready", ready);
app.get("/api/health/firebase", ready);

app.use("/api", requireEnabledWrites(runtime.writesEnabled));
app.use("/api/auth", createAuthRoutes(authorization));
const contractTerminationService = new ContractTerminationService(new ContractRepository(db));
const contractDocumentService = new ContractDocumentService(new ContractDocumentRepository(db));
app.use("/api/contracts", createContractRoutes({
  authorization,
  service: contractTerminationService,
  documentService: contractDocumentService,
}));
// Backend billing writes always participate in the summary transaction. If a
// migrated summary is missing, the operation fails closed instead of silently
// taking a legacy path that termination cannot observe.
const billingRepository = new BillingRepository(db, { summariesEnabled: true });
const billingService = new BillingService(billingRepository);
app.use("/api/billing", createBillingRoutes({ authorization, service: billingService }));
const payosRepository = new PayosRepository(db);
const payosService = new PayosService(payosRepository);
app.get("/api/health/payos", (_req, res) => res.status(200).json({
  success: true,
  data: payosService.getRuntimeConfigurationStatus(),
}));
app.use("/api/payments", createPayosRoutes({ authorization, service: payosService }));
const lifecycleService = new LifecycleService(new LifecycleRepository(db));
app.use("/api/lifecycle", createLifecycleRoutes({ authorization, service: lifecycleService }));

// Routes added by integration tests can exercise the exact same middleware
// instance without exposing a test-only endpoint in the running server.
app.locals.authorization = authorization;

module.exports = app;
