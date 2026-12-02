'use strict';

const { createHash, randomUUID } = require('node:crypto');
const { FieldValue } = require('firebase-admin/firestore');
const { HttpsError } = require('firebase-functions/v2/https');

function createProfileService(db) {
  const users = db.collection('Users');
  const tenants = db.collection('Tenants');
  const index = db.collection('AuthUidMappings');

  function uidIndex(uid) {
    if (typeof uid !== 'string' || !uid || uid.includes('/')) {
      throw new HttpsError('failed-precondition', 'UID không hợp lệ.');
    }
    return index.doc(uid);
  }

  async function findUser(transaction, uid) {
    const indexRef = uidIndex(uid);
    const [indexSnapshot, matches] = await Promise.all([
      transaction.get(indexRef),
      transaction.get(users.where('firebase_uid', '==', uid).limit(2)),
    ]);
    if (matches.size > 1) {
      throw new HttpsError('failed-precondition', 'Hồ sơ UID bị trùng; cần quản trị viên hỗ trợ.');
    }
    if (indexSnapshot.exists) {
      const documentId = indexSnapshot.get('user_document_id');
      if (typeof documentId !== 'string' || !documentId || documentId.includes('/')) {
        throw new HttpsError('failed-precondition', 'Liên kết hồ sơ không hợp lệ.');
      }
      if (matches.empty || matches.docs[0].id !== documentId) {
        throw new HttpsError('failed-precondition', 'Liên kết hồ sơ không nhất quán.');
      }
      if (indexSnapshot.get('user_id') !== matches.docs[0].get('user_id') ||
          typeof indexSnapshot.get('user_id') !== 'string' || !indexSnapshot.get('user_id')) {
        throw new HttpsError('failed-precondition', 'Mã hồ sơ không nhất quán.');
      }
    }
    return { indexRef, indexSnapshot, user: matches.docs[0] };
  }

  function validateInput(fullName, phoneNumber) {
    if (typeof fullName !== 'string' || !fullName.trim() || fullName.trim().length > 120) {
      throw new HttpsError('invalid-argument', 'Vui lòng nhập họ và tên hợp lệ.');
    }
    if (typeof phoneNumber !== 'string' ||
        !/^\+?[0-9 ()-]+$/.test(phoneNumber.trim()) ||
        phoneNumber.trim().length > 30 ||
        phoneNumber.replace(/\D/g, '').length < 7 ||
        phoneNumber.replace(/\D/g, '').length > 15) {
      throw new HttpsError('invalid-argument', 'Vui lòng nhập số điện thoại hợp lệ.');
    }
  }

  function requestHash({ uid, email, role, fullName, phoneNumber }) {
    return createHash('sha256')
      .update(JSON.stringify([uid, email, role, fullName.trim(), phoneNumber.trim()]))
      .digest('hex');
  }

  async function checkEmailConflict(transaction, email, userDocumentId) {
    if (typeof email !== 'string' || !email.trim()) {
      throw new HttpsError('failed-precondition', 'Email tài khoản không hợp lệ.');
    }
    const normalizedEmail = email.trim().toLowerCase();
    const snapshots = await transaction.get(users.select('email'));
    if (snapshots.docs.some((doc) =>
      doc.id !== userDocumentId &&
      typeof doc.get('email') === 'string' &&
      doc.get('email').trim().toLowerCase() === normalizedEmail)) {
      throw new HttpsError('already-exists', 'Email đã có hồ sơ; vui lòng liên hệ quản trị viên.');
    }
  }

  async function isCompletedRetry(input) {
    try {
      validateInput(input.fullName, input.phoneNumber);
    } catch (error) {
      if (error instanceof HttpsError && error.code === 'invalid-argument') return false;
      throw error;
    }
    return db.runTransaction(async (transaction) => {
      const { indexSnapshot, user } = await findUser(transaction, input.uid);
      await checkEmailConflict(transaction, input.email, user?.id);
      if (!user || !indexSnapshot.exists ||
          indexSnapshot.get('registration_request_hash') !== requestHash(input) ||
          user.get('role') !== input.role || user.get('account_status') !== 'ACTIVE' ||
          user.get('full_name') !== input.fullName.trim() ||
          user.get('email') !== input.email ||
          user.get('phone_number') !== input.phoneNumber.trim()) return false;
      if (input.role === 'TENANT') {
        const matches = await transaction.get(tenants.where('user_id', '==', user.id).limit(2));
        if (matches.size !== 1 || typeof matches.docs[0].get('tenant_id') !== 'string' ||
            !matches.docs[0].get('tenant_id') || matches.docs[0].get('link_status') !== 'PENDING' ||
            matches.docs[0].get('email') !== input.email ||
            matches.docs[0].get('full_name') !== input.fullName.trim() ||
            matches.docs[0].get('phone_number') !== input.phoneNumber.trim()) return false;
      }
      return true;
    });
  }

  async function register({ uid, email, role, fullName, phoneNumber }) {
    if (role !== 'OWNER' && role !== 'TENANT') {
      throw new HttpsError('invalid-argument', 'Loại đăng ký không hợp lệ.');
    }
    validateInput(fullName, phoneNumber);
    return db.runTransaction(async (transaction) => {
      const { indexRef, indexSnapshot, user } = await findUser(transaction, uid);
      await checkEmailConflict(transaction, email, user?.id);
      if (user) {
        if (!indexSnapshot.exists ||
            indexSnapshot.get('registration_request_hash') !== requestHash({ uid, email, role, fullName, phoneNumber })) {
          throw new HttpsError('failed-precondition', 'Hồ sơ cần được quản trị viên kiểm tra.');
        }
        if (user.get('role') !== role || user.get('account_status') !== 'ACTIVE') {
          throw new HttpsError('failed-precondition', 'Hồ sơ đã tồn tại hoặc không được phép đăng ký.');
        }
        if (user.get('email') !== email || user.get('full_name') !== fullName.trim() ||
            user.get('phone_number') !== phoneNumber.trim()) {
          throw new HttpsError('failed-precondition', 'Thông tin đăng ký không khớp hồ sơ hiện có.');
        }
        const userId = user.get('user_id');
        if (typeof userId !== 'string' || !userId) {
          throw new HttpsError('failed-precondition', 'Hồ sơ thiếu mã người dùng.');
        }
        if (role === 'TENANT') {
          const matches = await transaction.get(tenants.where('user_id', '==', user.id).limit(2));
          if (matches.size !== 1 || matches.docs[0].get('email') !== email ||
              matches.docs[0].get('full_name') !== fullName.trim() ||
              matches.docs[0].get('phone_number') !== phoneNumber.trim() ||
              typeof matches.docs[0].get('tenant_id') !== 'string' ||
              !matches.docs[0].get('tenant_id') || matches.docs[0].get('link_status') !== 'PENDING') {
            throw new HttpsError('failed-precondition', 'Hồ sơ người thuê không đầy đủ hoặc bị trùng.');
          }
        }
        return { status: 'existing' };
      }
      if (indexSnapshot.exists) {
        throw new HttpsError('failed-precondition', 'Liên kết hồ sơ không nhất quán.');
      }
      const userRef = users.doc();
      const now = FieldValue.serverTimestamp();
      const userId = randomUUID();
      transaction.create(userRef, {
        user_id: userId,
        firebase_uid: uid,
        full_name: fullName.trim(),
        email,
        phone_number: phoneNumber.trim(),
        role,
        account_status: 'ACTIVE',
        created_at: now,
        updated_at: now,
        must_change_password: false,
        password_changed_at: null,
      });
      transaction.create(indexRef, {
        user_document_id: userRef.id,
        user_id: userId,
        created_at: now,
        registration_request_hash: requestHash({ uid, email, role, fullName, phoneNumber }),
      });
      if (role === 'TENANT') {
        transaction.create(tenants.doc(), {
          tenant_id: randomUUID(),
          user_id: userRef.id,
          full_name: fullName.trim(),
          email,
          phone_number: phoneNumber.trim(),
          identity_info: {},
          created_at: now,
          updated_at: now,
          link_status: 'PENDING',
          linked_at: null,
          linked_by: null,
        });
      }
      return { status: 'created' };
    });
  }

  async function getProfile(uid, { emailVerified }) {
    return db.runTransaction(async (transaction) => {
      const { user, indexSnapshot } = await findUser(transaction, uid);
      if (!user) {
        throw new HttpsError('not-found', 'Chưa có hồ sơ người dùng.');
      }
      if (!indexSnapshot.exists) {
        throw new HttpsError('failed-precondition', 'Hồ sơ chưa có liên kết UID.');
      }
      const role = user.get('role');
      if (user.get('account_status') !== 'ACTIVE' || !['OWNER', 'MANAGER', 'TENANT'].includes(role)) {
        throw new HttpsError('permission-denied', 'Tài khoản không được phép truy cập.');
      }
      if (emailVerified !== true) {
        throw new HttpsError('failed-precondition', 'Vui lòng xác minh email.');
      }
      const mustChangePassword = user.get('must_change_password');
      if (mustChangePassword !== undefined && typeof mustChangePassword !== 'boolean') {
        throw new HttpsError('failed-precondition', 'Trạng thái mật khẩu không hợp lệ.');
      }
      let access;
      if (role === 'MANAGER') {
        if (mustChangePassword === undefined) {
          throw new HttpsError('failed-precondition', 'Chưa xác định trạng thái mật khẩu.');
        }
        access = mustChangePassword ? 'PASSWORD_CHANGE_REQUIRED' : 'MANAGER_ASSIGNMENT_REQUIRED';
      } else if (role === 'TENANT') {
        const matches = await transaction.get(tenants.where('user_id', '==', user.id).limit(2));
        if (matches.size !== 1) {
          throw new HttpsError('failed-precondition', 'Hồ sơ người thuê không đầy đủ hoặc bị trùng.');
        }
        if (matches.docs[0].get('link_status') !== 'PENDING') {
          throw new HttpsError('failed-precondition', 'Liên kết người thuê chưa được xác minh.');
        }
        access = 'TENANT_LINK_PENDING';
      } else {
        access = 'OWNER';
      }
      return {
        userDocumentId: user.id,
        fullName: user.get('full_name'),
        role,
        access,
      };
    });
  }

  return { register, getProfile, isCompletedRetry };
}

module.exports = { createProfileService };
