// Signed session cookie (HMAC-SHA256). Stores who is logged in; no passwords.
import 'server-only';
import crypto from 'node:crypto';
import { cookies } from 'next/headers';

const COOKIE = 'alsaef_session';
const MAX_AGE = 60 * 60 * 12; // 12 hours

function sign(data) {
  return crypto.createHmac('sha256', process.env.SECRET_KEY).update(data).digest('base64url');
}

export async function getSession() {
  const raw = (await cookies()).get(COOKIE)?.value;
  if (!raw) return null;
  const [data, sig] = raw.split('.');
  if (!data || !sig) return null;
  const expected = sign(data);
  if (sig.length !== expected.length || !crypto.timingSafeEqual(Buffer.from(sig), Buffer.from(expected))) return null;
  try {
    const s = JSON.parse(Buffer.from(data, 'base64url').toString());
    return s.exp > Date.now() ? s.user : null;
  } catch {
    return null;
  }
}

export async function setSession(user) {
  const data = Buffer.from(JSON.stringify({ user, exp: Date.now() + MAX_AGE * 1000 })).toString('base64url');
  (await cookies()).set(COOKIE, `${data}.${sign(data)}`, {
    httpOnly: true, sameSite: 'lax', secure: process.env.NODE_ENV === 'production', path: '/', maxAge: MAX_AGE,
  });
}

export async function clearSession() {
  (await cookies()).delete(COOKIE);
}
