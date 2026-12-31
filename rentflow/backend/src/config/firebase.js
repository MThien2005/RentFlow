
const {
  initializeApp,
  getApps,
  applicationDefault,
} = require("firebase-admin/app");

const {
  getFirestore,
} = require("firebase-admin/firestore");

const {
  getAuth,
} = require("firebase-admin/auth");

const { validateRuntimeConfig } = require("./runtime");
const runtime = validateRuntimeConfig();
const { configureVercelWifAdc } = require("./vercel-wif-credential");
if (process.env.VERCEL === "1") configureVercelWifAdc();

// Hosted Production uses Application Default Credentials from its attached
// workload identity. Local development and tests are deliberately Emulator-only.
const existingApps = getApps();
if (existingApps.length > 0 && existingApps[0].options.projectId !== runtime.projectId) {
  throw new Error("An existing Firebase Admin app targets a different project.");
}
const firebaseApp = existingApps.length === 0
  ? initializeApp({
      projectId: runtime.projectId,
      ...(runtime.useEmulators ? {} : {
        credential: applicationDefault(),
      }),
    })
  : getApps()[0];

// Khởi tạo các dịch vụ
const db = getFirestore(firebaseApp);
const auth = getAuth(firebaseApp);

module.exports = {
  db,
  auth,
  firebaseApp,
  runtime,
};
