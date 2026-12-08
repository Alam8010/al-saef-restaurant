import { redirect } from 'next/navigation';
import { getSession } from '@/lib/session';
import { HOME } from '@/lib/access';

export default async function StaffRoot() {
  const user = await getSession();
  redirect(user ? HOME[user.access_level] : '/staff/login');
}
