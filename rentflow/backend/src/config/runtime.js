const SUPPORTED_ENVIRONMENTS = new Set(["development", "test", "staging", "production"]);

function validateRuntimeConfig(env = process.env) {
  // Vercel owns NODE_ENV and normally sets it to production for every
  // deployment. RENTFLOW_ENV is the explicit application isolation boundary.
  const environment = env.RENTFLOW_ENV || env.NODE_ENV || "development";
  if (!SUPPORTED_ENVIRONMENTS.has(environment)) {
    throw new Error("NODE_ENV must be development, test, or production.");
  }

  const projectId = env.FIREBASE_PROJECT_ID;
  if (typeof projectId !== "string" || !/^[a-z][a-z0-9-]{4,28}[a-z0-9]$/.test(projectId)) {
    throw new Error("FIREBASE_PROJECT_ID is required and must be a valid project ID.");
  }

  const emulatorVariables = Object.keys(env).filter((key) =>
    key.endsWith("_EMULATOR_HOST") && env[key] !== undefined);

  if (environment === "staging") {
    if (projectId !== "rentflow-staging-2026") {
      throw new Error("Staging must use the rentflow-staging-2026 Firebase project.");
    }
    if (emulatorVariables.length > 0) {
      throw new Error("Staging cannot start with Firebase Emulator host variables.");
    }
    if (env.GOOGLE_APPLICATION_CREDENTIALS) {
      throw new Error("Staging must use Application Default Credentials, not a key file.");
    }
    if (env.GCLOUD_PROJECT && env.GCLOUD_PROJECT !== projectId) {
      throw new Error("GCLOUD_PROJECT must match FIREBASE_PROJECT_ID.");
    }
    const writesEnabled = parseWritesEnabled(env.API_WRITES_ENABLED, false);
    return Object.freeze({ environment, projectId, useEmulators: false, writesEnabled });
  }

  if (environment === "production") {
    if (projectId !== "rentflow-2026") {
      throw new Error("Production must use the rentflow-2026 Firebase project.");
    }
    if (emulatorVariables.length > 0) {
      throw new Error("Production cannot start with Firebase Emulator host variables.");
    }
    if (env.GOOGLE_APPLICATION_CREDENTIALS) {
      throw new Error("Production must use the hosting workload identity, not a key file.");
    }
    if (env.GCLOUD_PROJECT && env.GCLOUD_PROJECT !== projectId) {
      throw new Error("GCLOUD_PROJECT must match FIREBASE_PROJECT_ID.");
    }
    const writesEnabled = parseWritesEnabled(env.API_WRITES_ENABLED, false);
    return Object.freeze({ environment, projectId, useEmulators: false, writesEnabled });
  }

  if (projectId !== "demo-rentflow" ||
      !env.FIRESTORE_EMULATOR_HOST || !env.FIREBASE_AUTH_EMULATOR_HOST) {
    throw new Error("Development and test require demo-rentflow Auth and Firestore Emulator hosts.");
  }
  const writesEnabled = parseWritesEnabled(env.API_WRITES_ENABLED, true);
  return Object.freeze({ environment, projectId, useEmulators: true, writesEnabled });
}

function parseWritesEnabled(value, defaultValue) {
  if (value === undefined) return defaultValue;
  if (value === "true") return true;
  if (value === "false") return false;
  throw new Error("API_WRITES_ENABLED must be true or false.");
}

module.exports = { validateRuntimeConfig };
