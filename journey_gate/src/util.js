// Shared helpers for the Journey Gate worker.

export const CORS = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Methods': 'GET,POST,PATCH,PUT,DELETE,OPTIONS',
  'Access-Control-Allow-Headers': 'Content-Type,Authorization,X-File-Name',
};

export const json = (data, status = 200) =>
  new Response(JSON.stringify(data), {
    status,
    headers: { 'Content-Type': 'application/json; charset=utf-8', 'Cache-Control': 'no-store', ...CORS },
  });

export const fail = (status, error) => json({ error }, status);

export const str = (v, max) => (typeof v === 'string' ? v.trim().slice(0, max) : '');

export const now = () => new Date().toISOString();

const hex = (buf) => [...new Uint8Array(buf)].map((b) => b.toString(16).padStart(2, '0')).join('');

export const randomHex = (bytes = 32) => hex(crypto.getRandomValues(new Uint8Array(bytes)));

export const sha256 = async (s) => hex(await crypto.subtle.digest('SHA-256', new TextEncoder().encode(s)));

/** Six random digits, without modulo bias worth caring about for a 10-minute code. */
export const otpCode = () => String(crypto.getRandomValues(new Uint32Array(1))[0] % 1000000).padStart(6, '0');

// Constant-time comparison so secrets cannot be guessed by timing.
export async function sameSecret(a, b) {
  const [x, y] = await Promise.all([sha256(String(a)), sha256(String(b))]);
  let diff = 0;
  for (let i = 0; i < x.length; i++) diff |= x.charCodeAt(i) ^ y.charCodeAt(i);
  return diff === 0;
}

const ITER = 100000; // the most Workers allows for PBKDF2

async function pbkdf2(password, salt) {
  const key = await crypto.subtle.importKey('raw', new TextEncoder().encode(password), 'PBKDF2', false, ['deriveBits']);
  return hex(await crypto.subtle.deriveBits(
    { name: 'PBKDF2', hash: 'SHA-256', salt: new TextEncoder().encode(salt), iterations: ITER }, key, 256));
}

export async function hashPassword(password) {
  const salt = randomHex(16);
  return `${salt}:${await pbkdf2(password, salt)}`;
}

export async function checkPassword(password, stored) {
  const [salt, want] = String(stored).split(':');
  if (!salt || !want) return false;
  return sameSecret(await pbkdf2(password, salt), want);
}

/**
 * Phone numbers are kept as international digits without "+".
 * Iraqi local forms (07XXXXXXXXX, 7XXXXXXXXX) become 9647XXXXXXXXX.
 */
export function normPhone(raw) {
  let d = String(raw || '').replace(/\D/g, '');
  if (d.startsWith('00')) d = d.slice(2);
  if (d.length === 11 && d.startsWith('07')) d = '964' + d.slice(1);
  else if (d.length === 10 && d.startsWith('7')) d = '964' + d;
  return /^[1-9]\d{9,14}$/.test(d) ? d : '';
}

/**
 * Counts an event against a limit within a time window. Returns false once the
 * limit is reached; the count resets when the window has passed.
 */
export async function allow(db, key, limit, windowSec) {
  const t = Date.now();
  const row = await db.prepare('SELECT count, window_start FROM limits WHERE k = ?').bind(key).first();
  if (!row || t - row.window_start > windowSec * 1000) {
    await db.prepare('INSERT INTO limits (k, count, window_start) VALUES (?, 1, ?) ON CONFLICT(k) DO UPDATE SET count = 1, window_start = excluded.window_start')
      .bind(key, t).run();
    return true;
  }
  if (row.count >= limit) return false;
  await db.prepare('UPDATE limits SET count = count + 1 WHERE k = ?').bind(key).run();
  return true;
}

export const bearer = (request) => (request.headers.get('Authorization') || '').replace(/^Bearer\s+/i, '').trim();
