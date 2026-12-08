import 'server-only';
import { DBError } from './db';

/** Read a form field as a trimmed string ('' when missing). */
export const field = (fd, key) => (fd.get(key) ?? '').toString().trim();

/** Run a DB call; DB rule violations become { err: message } instead of crashing. */
export async function attempt(fn) {
  try {
    return { result: await fn() };
  } catch (e) {
    if (e instanceof DBError) return { err: e.message };
    throw e;
  }
}
