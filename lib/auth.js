// Guards for pages and server actions.
import 'server-only';
import { redirect } from 'next/navigation';
import { getSession } from './session';
import { can, HOME } from './access';

/** Page guard: returns the user or redirects to login / the user's home page. */
export async function requireUser(area) {
  const user = await getSession();
  if (!user) redirect('/staff/login');
  if (area && !can(user, area)) redirect(`${HOME[user.access_level]}?err=${encodeURIComponent('Your account does not have access to that page.')}`);
  return user;
}

/** Redirect back to a page with a success (ok) or error (err) message. */
export function back(path, msg, kind = 'ok') {
  const sep = path.includes('?') ? '&' : '?';
  redirect(msg ? `${path}${sep}${kind}=${encodeURIComponent(msg)}` : path);
}

/** Server-action guard: user must be logged in and allowed in `area`. */
export async function requireAction(area) {
  const user = await getSession();
  if (!user) redirect('/staff/login');
  if (area && !can(user, area)) back(HOME[user.access_level], 'Your account is not allowed to do that.', 'err');
  return user;
}
