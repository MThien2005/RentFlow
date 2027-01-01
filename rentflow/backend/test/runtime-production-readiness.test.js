const test = require("node:test");
const assert = require("node:assert/strict");
const { validateRuntimeConfig } = require("../src/config/runtime");
const { createRateLimiter } = require("../src/middlewares/rate-limit.middleware");
const { centralizedErrorHandler } = require("../src/middlewares/request-observability.middleware");
const { requireEnabledWrites } = require("../src/middlewares/write-mode.middleware");

test("local runtime requires only the demo project and both Emulator hosts", () => {
  assert.deepEqual(validateRuntimeConfig({
    NODE_ENV: "development",
    FIREBASE_PROJECT_ID: "demo-rentflow",
    FIRESTORE_EMULATOR_HOST: "127.0.0.1:8080",
    FIREBASE_AUTH_EMULATOR_HOST: "127.0.0.1:9099",
  }), {
    environment: "development",
    projectId: "demo-rentflow",
    useEmulators: true,
    writesEnabled: true,
  });
  assert.throws(() => validateRuntimeConfig({
    NODE_ENV: "development",
    FIREBASE_PROJECT_ID: "rentflow-2026",
  }), /require demo-rentflow Auth and Firestore Emulator hosts/);
});

test("production runtime accepts workload identity configuration and rejects Emulator mode", () => {
  assert.deepEqual(validateRuntimeConfig({
    NODE_ENV: "production",
    FIREBASE_PROJECT_ID: "rentflow-2026",
  }), {
    environment: "production",
    projectId: "rentflow-2026",
    useEmulators: false,
    writesEnabled: false,
  });
  assert.throws(() => validateRuntimeConfig({
    NODE_ENV: "production",
    FIREBASE_PROJECT_ID: "rentflow-2026",
    FIRESTORE_EMULATOR_HOST: "",
  }), /cannot start with Firebase Emulator host variables/);
  assert.throws(() => validateRuntimeConfig({
    NODE_ENV: "production",
    FIREBASE_PROJECT_ID: "rentflow-2026",
    FIREBASE_AUTH_EMULATOR_HOST: "127.0.0.1:9099",
  }), /cannot start with Firebase Emulator host variables/);
  assert.throws(() => validateRuntimeConfig({
    NODE_ENV: "production",
    FIREBASE_PROJECT_ID: "demo-rentflow",
  }), /must use the rentflow-2026 Firebase project/);
  assert.throws(() => validateRuntimeConfig({
    NODE_ENV: "production",
    FIREBASE_PROJECT_ID: "rentflow-staging-2026",
  }), /must use the rentflow-2026 Firebase project/);
  assert.throws(() => validateRuntimeConfig({
    NODE_ENV: "production",
    FIREBASE_PROJECT_ID: "rentflow-2026",
    GOOGLE_APPLICATION_CREDENTIALS: "/unsafe/key.json",
  }), /must use the hosting workload identity/);
  assert.throws(() => validateRuntimeConfig({
    NODE_ENV: "production",
    FIREBASE_PROJECT_ID: "rentflow-2026",
    GCLOUD_PROJECT: "another-project",
  }), /must match FIREBASE_PROJECT_ID/);
  assert.throws(() => validateRuntimeConfig({
    NODE_ENV: "production",
    FIREBASE_PROJECT_ID: "rentflow-2026",
    API_WRITES_ENABLED: "yes",
  }), /API_WRITES_ENABLED must be true or false/);
});

test("staging runtime is isolated to its own Firebase project and starts paused", () => {
  assert.deepEqual(validateRuntimeConfig({
    NODE_ENV: "staging",
    FIREBASE_PROJECT_ID: "rentflow-staging-2026",
  }), {
    environment: "staging",
    projectId: "rentflow-staging-2026",
    useEmulators: false,
    writesEnabled: false,
  });
  assert.throws(() => validateRuntimeConfig({
    NODE_ENV: "staging",
    FIREBASE_PROJECT_ID: "rentflow-2026",
  }), /must use the rentflow-staging-2026 Firebase project/);
  assert.throws(() => validateRuntimeConfig({
    NODE_ENV: "staging",
    FIREBASE_PROJECT_ID: "rentflow-staging-2026",
    FIRESTORE_EMULATOR_HOST: "127.0.0.1:8299",
  }), /cannot start with Firebase Emulator host variables/);
  assert.throws(() => validateRuntimeConfig({
    NODE_ENV: "staging",
    FIREBASE_PROJECT_ID: "rentflow-staging-2026",
    GOOGLE_APPLICATION_CREDENTIALS: "/unsafe/key.json",
  }), /must use Application Default Credentials/);
});

test("hosted Vercel runtime can select Staging while Node sets NODE_ENV=production", () => {
  assert.deepEqual(validateRuntimeConfig({
    NODE_ENV: "production",
    RENTFLOW_ENV: "staging",
    FIREBASE_PROJECT_ID: "rentflow-staging-2026",
  }), {
    environment: "staging",
    projectId: "rentflow-staging-2026",
    useEmulators: false,
    writesEnabled: false,
  });
});

test("in-memory rate limiter blocks after the configured per-IP limit and resets by window", () => {
  let time = 1000;
  const limiter = createRateLimiter({ limit: 2, windowMs: 1000, maxKeys: 4, now: () => time });
  function send(ip, path = "/api/auth/me") {
    let status;
    let body;
    let nextCalled = false;
    const headers = {};
    const res = {
      set(name, value) { headers[name] = value; return this; },
      status(value) { status = value; return this; },
      json(value) { body = value; return this; },
    };
    limiter({ ip, path }, res, () => { nextCalled = true; });
    return { status, body, headers, nextCalled };
  }

  assert.equal(send("192.0.2.1").nextCalled, true);
  assert.equal(send("192.0.2.1").nextCalled, true);
  const blocked = send("192.0.2.1");
  assert.equal(blocked.status, 429);
  assert.equal(blocked.body.error.code, "RATE_LIMITED");
  assert.equal(blocked.headers["Retry-After"], "1");
  assert.equal(send("192.0.2.2").nextCalled, true);
  time += 1000;
  assert.equal(send("192.0.2.1").nextCalled, true);
  assert.equal(send("192.0.2.1", "/health/ready").nextCalled, true);
});

test("body parser and unexpected errors return sanitized centralized responses", () => {
  function response() {
    return {
      statusCode: 200,
      status(value) { this.statusCode = value; return this; },
      json(value) { this.body = value; return this; },
    };
  }
  const oversized = response();
  centralizedErrorHandler({ type: "entity.too.large", message: "secret payload" }, { requestId: "req-1" }, oversized, () => {});
  assert.equal(oversized.statusCode, 413);
  assert.equal(JSON.stringify(oversized.body).includes("secret payload"), false);

  const unexpected = response();
  centralizedErrorHandler(new Error("private firestore data"), { requestId: "req-2" }, unexpected, () => {});
  assert.equal(unexpected.statusCode, 500);
  assert.equal(JSON.stringify(unexpected.body).includes("private firestore data"), false);
});

test("write pause blocks all mutation verbs but leaves reads available", () => {
  const middleware = requireEnabledWrites(false);
  function call(method) {
    let status;
    let body;
    let nextCalled = false;
    const res = {
      status(value) { status = value; return this; },
      json(value) { body = value; return this; },
    };
    middleware({ method }, res, () => { nextCalled = true; });
    return { status, body, nextCalled };
  }
  for (const method of ["POST", "PUT", "PATCH", "DELETE"]) {
    const result = call(method);
    assert.equal(result.status, 503);
    assert.equal(result.body.error.code, "WRITES_PAUSED");
    assert.equal(result.nextCalled, false);
  }
  assert.equal(call("GET").nextCalled, true);
  assert.equal(call("HEAD").nextCalled, true);
});
