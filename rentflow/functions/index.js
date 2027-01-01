'use strict';

const { initializeApp } = require('firebase-admin/app');
const { getAuth } = require('firebase-admin/auth');
const { getFirestore } = require('firebase-admin/firestore');
const { HttpsError, onCall } = require('firebase-functions/v2/https');
const { createProfileService } = require('./profile_service');
const { createRegistrationLimiter } = require('./registration_limits');

initializeApp();
const auth = getAuth();
const profiles = createProfileService(getFirestore());
const limiter = createRegistrationLimiter(getFirestore());

async function authenticatedUser(request) {
  const header = request.rawRequest.headers.authorization;
  if (!request.auth || !header || !header.startsWith('Bearer ')) {
    throw new HttpsError('unauthenticated', 'Vui lòng đăng nhập lại.');
  }
  let token;
  try {
    token = await auth.verifyIdToken(header.slice(7), true);
  } catch (error) {
    if (error.code && error.code.startsWith('auth/')) {
      throw new HttpsError('unauthenticated', 'Phiên đăng nhập không hợp lệ.');
    }
    throw error;
  }
  if (token.uid !== request.auth.uid) {
    throw new HttpsError('unauthenticated', 'Phiên đăng nhập không hợp lệ.');
  }
  const user = await auth.getUser(token.uid);
  if (user.disabled) {
    throw new HttpsError('permission-denied', 'Tài khoản đã bị vô hiệu hóa.');
  }
  return user;
}

function register(role) {
  return onCall({ region: 'us-central1' }, async (request) => {
    // The local Functions emulator may omit Express IP/socket properties.
    const ip = request.rawRequest.ip ??
      (process.env.FUNCTIONS_EMULATOR === 'true' && process.env.GCLOUD_PROJECT === 'demo-rentflow'
        ? request.rawRequest.socket?.remoteAddress ?? '127.0.0.1'
        : undefined);
    let user;
    try {
      user = await authenticatedUser(request);
    } catch (error) {
      await limiter.check({ ip });
      throw error;
    }
    const input = {
      uid: user.uid,
      email: user.email,
      role,
      fullName: request.data?.fullName,
      phoneNumber: request.data?.phoneNumber,
    };
    const validRequest = request.data && typeof request.data === 'object' &&
      !Array.isArray(request.data) &&
      Object.keys(request.data).every((key) => key === 'fullName' || key === 'phoneNumber');
    if (user.emailVerified && user.email && validRequest) {
      try {
        if (await profiles.isCompletedRetry(input)) return { status: 'existing' };
      } catch (error) {
        if (!(error instanceof HttpsError) ||
            !['failed-precondition', 'already-exists'].includes(error.code)) throw error;
      }
    }
    await limiter.check({ ip, ...(user.email ? { email: user.email } : {}), uid: user.uid });
    if (!user.emailVerified || !user.email) {
      throw new HttpsError('failed-precondition', 'Vui lòng xác minh email.');
    }
    if (!validRequest) {
      throw new HttpsError('invalid-argument', 'Dữ liệu đăng ký không hợp lệ.');
    }
    return profiles.register(input);
  });
}

exports.registerOwner = register('OWNER');
exports.registerTenant = register('TENANT');
exports.getMyProfile = onCall({ region: 'us-central1' }, async (request) => {
  const user = await authenticatedUser(request);
  if (!user.emailVerified) {
    throw new HttpsError('failed-precondition', 'Vui lòng xác minh email.');
  }
  return profiles.getProfile(user.uid, { emailVerified: user.emailVerified });
});
