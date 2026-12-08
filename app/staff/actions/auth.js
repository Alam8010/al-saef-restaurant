'use server';
import { redirect } from 'next/navigation';
import { queryOne } from '@/lib/db';
import { setSession, clearSession } from '@/lib/session';
import { HOME } from '@/lib/access';
import { back } from '@/lib/auth';
import { field } from '@/lib/forms';

export async function login(formData) {
  // READ (+UPDATE last_login): password is checked inside PostgreSQL with crypt()
  const user = await queryOne('SELECT * FROM fn_authenticate($1, $2)',
    [field(formData, 'username'), (formData.get('password') ?? '').toString()]);
  if (!user) back('/staff/login', 'Wrong username or password, or the account is disabled.', 'err');
  await setSession({ user_id: user.user_id, staff_id: user.staff_id, name: user.staff_name, access_level: user.access_level });
  back(HOME[user.access_level], `Welcome, ${user.staff_name}.`);
}

export async function logout() {
  await clearSession();
  redirect('/staff/login?ok=' + encodeURIComponent('You have been signed out.'));
}
