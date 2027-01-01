import { createRemoteJWKSet, jwtVerify } from 'npm:jose@5.9.6';
import { createClient } from 'npm:@supabase/supabase-js@2.49.1';

const FIREBASE_PROJECT_ID = Deno.env.get('FIREBASE_PROJECT_ID') ?? '';
const FIRESTORE_PROJECT_ID = Deno.env.get('FIRESTORE_PROJECT_ID') ?? FIREBASE_PROJECT_ID;
const SUPABASE_URL = Deno.env.get('SUPABASE_URL') ?? '';
const SUPABASE_SERVICE_ROLE_KEY = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY') ?? '';
const IMAGE_BUCKET = Deno.env.get('IMAGE_BUCKET') ?? 'rentflow-images';
const MAX_IMAGE_BYTES = 300 * 1024;
const FIREBASE_JWKS = createRemoteJWKSet(
  new URL('https://www.googleapis.com/service_accounts/v1/jwk/securetoken@system.gserviceaccount.com'),
);

const corsHeaders = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, apikey, content-type',
  'Access-Control-Allow-Methods': 'POST, OPTIONS',
};

const storage = () => createClient(SUPABASE_URL, SUPABASE_SERVICE_ROLE_KEY, {
  auth: { persistSession: false, autoRefreshToken: false, detectSessionInUrl: false },
}).storage.from(IMAGE_BUCKET);

function response(status: number, body: Record<string, unknown>) {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...corsHeaders, 'Content-Type': 'application/json' },
  });
}

function fieldString(fields: Record<string, any> | undefined, name: string): string | null {
  const value = fields?.[name];
  return typeof value?.stringValue === 'string' ? value.stringValue : null;
}

function fieldStrings(fields: Record<string, any> | undefined, name: string): string[] {
  const values = fields?.[name]?.arrayValue?.values ?? [];
  return values
    .map((value: any) => value?.stringValue)
    .filter((value: unknown): value is string => typeof value === 'string');
}

function safeId(value: unknown): value is string {
  return typeof value === 'string' && /^[A-Za-z0-9_-]{1,150}$/.test(value);
}

async function firestoreGet(path: string, firebaseToken: string) {
  const url = `https://firestore.googleapis.com/v1/projects/${encodeURIComponent(FIRESTORE_PROJECT_ID)}/databases/(default)/documents/${path}`;
  const result = await fetch(url, { headers: { Authorization: `Bearer ${firebaseToken}` } });
  if (result.status === 404) return null;
  if (!result.ok) throw new ResponseError(result.status === 403 ? 403 : 502, 'Firestore denied the resource check.');
  return await result.json();
}

class ResponseError extends Error {
  constructor(readonly status: number, message: string) { super(message); }
}

async function verifyFirebaseToken(request: Request) {
  const token = request.headers.get('authorization')?.replace(/^Bearer\s+/i, '');
  if (!token || !FIREBASE_PROJECT_ID) throw new ResponseError(401, 'Firebase sign-in is required.');
  const verified = await jwtVerify(token, FIREBASE_JWKS, {
    issuer: `https://securetoken.google.com/${FIREBASE_PROJECT_ID}`,
    audience: FIREBASE_PROJECT_ID,
  });
  const uid = verified.payload.sub;
  if (typeof uid !== 'string' || uid.length < 1 || uid.length > 128) {
    throw new ResponseError(401, 'Invalid Firebase user identity.');
  }
  return { uid, token };
}

async function ownerOfProperty(propertyId: string, token: string, uid: string) {
  const property = await firestoreGet(`Properties/${propertyId}`, token);
  if (!property || fieldString(property.fields, 'owner_id') !== uid) {
    throw new ResponseError(403, 'This property is outside the signed-in Owner account.');
  }
  return property;
}

async function ownerOfRoom(roomId: string, token: string, uid: string) {
  const room = await firestoreGet(`Rooms/${roomId}`, token);
  const propertyId = fieldString(room?.fields, 'property_id');
  if (!room || !propertyId || !safeId(propertyId)) {
    throw new ResponseError(403, 'The room is not accessible to this account.');
  }
  await ownerOfProperty(propertyId, token, uid);
  return { room, propertyId };
}

async function activeContract(contractId: string, roomId: string, token: string) {
  if (!safeId(contractId) || !safeId(roomId)) {
    throw new ResponseError(400, 'A valid active contract and room are required.');
  }
  const contract = await firestoreGet(`Contracts/${contractId}`, token);
  const status = fieldString(contract?.fields, 'contract_status');
  if (!contract || status !== 'ACTIVE' || fieldString(contract.fields, 'room_id') !== roomId) {
    throw new ResponseError(403, 'An active contract for this room is required.');
  }
  return contract;
}

function bytesFromBase64(value: unknown): Uint8Array {
  if (typeof value !== 'string' || value.length > Math.ceil(MAX_IMAGE_BYTES * 4 / 3) + 8) {
    throw new ResponseError(413, 'Image exceeds the 300 KB limit.');
  }
  let binary: string;
  try { binary = atob(value); } catch { throw new ResponseError(400, 'Invalid image payload.'); }
  const bytes = Uint8Array.from(binary, (char) => char.charCodeAt(0));
  if (bytes.length === 0 || bytes.length > MAX_IMAGE_BYTES) {
    throw new ResponseError(413, 'Image exceeds the 300 KB limit.');
  }
  return bytes;
}

function validatedMime(bytes: Uint8Array): { mime: string; ext: string } {
  const jpeg = bytes.length >= 3 && bytes[0] === 0xff && bytes[1] === 0xd8 && bytes[2] === 0xff;
  const png = bytes.length >= 8 && [0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a].every((v, i) => bytes[i] === v);
  const webp = bytes.length >= 12 && new TextDecoder().decode(bytes.slice(0, 4)) === 'RIFF' && new TextDecoder().decode(bytes.slice(8, 12)) === 'WEBP';
  if (jpeg) return { mime: 'image/jpeg', ext: 'jpg' };
  if (png) return { mime: 'image/png', ext: 'png' };
  if (webp) return { mime: 'image/webp', ext: 'webp' };
  throw new ResponseError(415, 'Only JPEG, PNG, and WebP images are accepted.');
}

async function sha256(bytes: Uint8Array) {
  const digest = await crypto.subtle.digest('SHA-256', bytes);
  return [...new Uint8Array(digest)].map((part) => part.toString(16).padStart(2, '0')).join('');
}

async function authorizeUpload(body: any, uid: string, token: string) {
  switch (body.kind) {
    case 'avatar':
      return `avatars/${uid}`;
    case 'property': {
      if (!safeId(body.propertyId)) throw new ResponseError(400, 'Invalid property identifier.');
      await ownerOfProperty(body.propertyId, token, uid);
      return `properties/${uid}/${body.propertyId}`;
    }
    case 'room': {
      if (!safeId(body.roomId)) throw new ResponseError(400, 'Invalid room identifier.');
      const { propertyId } = await ownerOfRoom(body.roomId, token, uid);
      return `rooms/${uid}/${propertyId}/${body.roomId}`;
    }
    case 'maintenance': {
      if (!safeId(body.requestId) || !safeId(body.roomId) || !safeId(body.contractId)) {
        throw new ResponseError(400, 'A request, room, and contract are required.');
      }
      await activeContract(body.contractId, body.roomId, token);
      const slot = Number(body.slot);
      if (!Number.isInteger(slot) || slot < 0 || slot >= 3) {
        throw new ResponseError(400, 'A maximum of three repair images is supported.');
      }
      return `maintenance/${uid}/${body.requestId}/${slot}`;
    }
    default:
      throw new ResponseError(400, 'Unsupported image category.');
  }
}

async function authorizeRead(body: any, uid: string, token: string, objectPath: string) {
  const parts = objectPath.split('/');
  switch (body.kind) {
    case 'avatar':
      if (parts.length !== 3 || parts[0] !== 'avatars' || parts[1] !== uid) {
        throw new ResponseError(403, 'Avatar access is limited to its owner.');
      }
      return;
    case 'property': {
      const propertyId = body.propertyId;
      if (!safeId(propertyId) || parts.length !== 4 || parts[0] !== 'properties' || parts[2] !== propertyId) {
        throw new ResponseError(403, 'Invalid property image reference.');
      }
      try {
        const property = await ownerOfProperty(propertyId, token, uid);
        if (parts[1] !== uid || !fieldStrings(property.fields, 'image_urls').includes(objectPath)) {
          throw new ResponseError(403, 'The image is not attached to this property.');
        }
        return;
      } catch (error) {
        if (!(error instanceof ResponseError) || error.status !== 403 || !safeId(body.contractId)) throw error;
        const contract = await firestoreGet(`Contracts/${body.contractId}`, token);
        if (!contract || fieldString(contract.fields, 'contract_status') !== 'ACTIVE' || fieldString(contract.fields, 'property_id') !== propertyId) throw error;
      }
      return;
    }
    case 'room': {
      const roomId = body.roomId;
      if (!safeId(roomId) || parts.length !== 5 || parts[0] !== 'rooms' || parts[3] !== roomId) {
        throw new ResponseError(403, 'Invalid room image reference.');
      }
      try {
        const { room, propertyId } = await ownerOfRoom(roomId, token, uid);
        if (parts[1] !== uid || parts[2] !== propertyId || !fieldStrings(room.fields, 'image_urls').includes(objectPath)) {
          throw new ResponseError(403, 'The image is not attached to this room.');
        }
        return;
      } catch (error) {
        if (!(error instanceof ResponseError) || error.status !== 403 || !safeId(body.contractId)) throw error;
        const contract = await activeContract(body.contractId, roomId, token);
        if (fieldString(contract.fields, 'property_id') !== parts[2]) throw error;
      }
      return;
    }
    case 'maintenance': {
      if (!safeId(body.requestId) || parts.length !== 5 || parts[0] !== 'maintenance' || parts[2] !== body.requestId) {
        throw new ResponseError(403, 'Invalid repair image reference.');
      }
      const request = await firestoreGet(`MaintenanceRequests/${body.requestId}`, token);
      if (!request || !fieldStrings(request.fields, 'image_urls').includes(objectPath)) {
        throw new ResponseError(403, 'The image is not attached to an accessible repair request.');
      }
      return;
    }
    default:
      throw new ResponseError(400, 'Unsupported image category.');
  }
}

Deno.serve(async (request) => {
  if (request.method === 'OPTIONS') return new Response('ok', { headers: corsHeaders });
  if (request.method !== 'POST') return response(405, { error: 'POST is required.' });
  try {
    if (!FIREBASE_PROJECT_ID || !FIRESTORE_PROJECT_ID || !SUPABASE_URL || !SUPABASE_SERVICE_ROLE_KEY) {
      throw new ResponseError(503, 'Image storage is not configured.');
    }
    const { uid, token } = await verifyFirebaseToken(request);
    const body = await request.json();
    const bucket = storage();

    if (body.operation === 'upload') {
      const directory = await authorizeUpload(body, uid, token);
      const bytes = bytesFromBase64(body.base64);
      const { mime, ext } = validatedMime(bytes);
      const digest = await sha256(bytes);
      const objectPath = `${directory}/${digest}.${ext}`;
      const { error } = await bucket.upload(objectPath, bytes, {
        contentType: mime,
        cacheControl: '3600',
        upsert: true,
      });
      if (error) throw new ResponseError(502, 'Image upload failed.');
      return response(200, { objectPath, contentType: mime, byteLength: bytes.length });
    }

    if (body.operation === 'signed-url') {
      if (typeof body.objectPath !== 'string' || body.objectPath.includes('..') || body.objectPath.startsWith('/')) {
        throw new ResponseError(400, 'Invalid image reference.');
      }
      await authorizeRead(body, uid, token, body.objectPath);
      const { data, error } = await bucket.createSignedUrl(body.objectPath, 300);
      if (error || !data?.signedUrl) throw new ResponseError(404, 'Image is unavailable.');
      return response(200, { signedUrl: data.signedUrl, expiresInSeconds: 300 });
    }

    if (body.operation === 'delete-orphan') {
      const objectPath = body.objectPath;
      if (typeof objectPath !== 'string' || !objectPath.startsWith(`maintenance/${uid}/`) || objectPath.includes('..')) {
        throw new ResponseError(403, 'Only the caller’s own unattached repair images can be cleaned up.');
      }
      const requestId = objectPath.split('/')[2];
      const requestDoc = await firestoreGet(`MaintenanceRequests/${requestId}`, token);
      if (requestDoc && fieldStrings(requestDoc.fields, 'image_urls').includes(objectPath)) {
        throw new ResponseError(409, 'The image is still referenced by a repair request.');
      }
      const { error } = await bucket.remove([objectPath]);
      if (error) throw new ResponseError(502, 'Orphan image cleanup failed.');
      return response(200, { deleted: true });
    }

    throw new ResponseError(400, 'Unsupported image operation.');
  } catch (error) {
    if (error instanceof ResponseError) return response(error.status, { error: error.message });
    if (error instanceof Response) return error;
    // Avoid logging tokens, user data, or storage credentials.
    console.error('rentflow-image-gateway failed');
    return response(500, { error: 'Image operation failed.' });
  }
});
