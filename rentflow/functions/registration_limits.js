'use strict';

const { createHash } = require('node:crypto');
const { isIP } = require('node:net');
const { HttpsError } = require('firebase-functions/v2/https');

const limits = {
  ip: { count: 10, windowMs: 15 * 60 * 1000 },
  email: { count: 3, windowMs: 30 * 60 * 1000 },
  uid: { count: 3, windowMs: 10 * 60 * 1000 },
};

function normalizeIp(value) {
  if (typeof value !== 'string' || !isIP(value)) {
    throw new HttpsError('failed-precondition', 'Không thể xác minh địa chỉ mạng.');
  }
  if (isIP(value) === 4) return value;
  const normalized = new URL(`http://[${value}]`).hostname.slice(1, -1);
  const mapped = /^::ffff:([0-9a-f]{1,4}):([0-9a-f]{1,4})$/.exec(normalized);
  if (!mapped) return normalized;
  const high = parseInt(mapped[1], 16);
  const low = parseInt(mapped[2], 16);
  return `${high >> 8}.${high & 255}.${low >> 8}.${low & 255}`;
}

function createRegistrationLimiter(db, clock = Date.now) {
  async function check(values) {
    const now = clock();
    const entries = Object.entries(values).map(([scope, raw]) => {
      if (!limits[scope] || typeof raw !== 'string' || !raw) {
        throw new HttpsError('failed-precondition', 'Không thể kiểm tra giới hạn đăng ký.');
      }
      const value = scope === 'ip' ? normalizeIp(raw) : scope === 'email' ? raw.trim().toLowerCase() : raw;
      const hash = createHash('sha256').update(`${scope}:${value}`).digest('hex');
      return { ref: db.collection('AuthRegistrationLimits').doc(hash), ...limits[scope] };
    });
    const blocked = await db.runTransaction(async (transaction) => {
      const snapshots = await Promise.all(entries.map((entry) => transaction.get(entry.ref)));
      let denied = false;
      for (let i = 0; i < entries.length; i++) {
        const { ref, count, windowMs } = entries[i];
        const stored = snapshots[i].exists ? snapshots[i].get('attempts') : [];
        if (!Array.isArray(stored) || stored.some((value) => !Number.isSafeInteger(value))) {
          throw new HttpsError('failed-precondition', 'Dữ liệu giới hạn đăng ký không hợp lệ.');
        }
        const active = stored.filter((time) => time > now - windowMs);
        if (active.length >= count) {
          denied = true;
        } else {
          active.push(now);
        }
        transaction.set(ref, { attempts: active, expires_at: new Date(Math.max(...active) + windowMs) });
      }
      return denied;
    });
    if (blocked) {
      throw new HttpsError('resource-exhausted', 'Quá nhiều lần đăng ký. Vui lòng thử lại sau.');
    }
  }
  return { check };
}

module.exports = { createRegistrationLimiter };
