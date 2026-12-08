import { Suspense } from 'react';
import Link from 'next/link';
import { redirect } from 'next/navigation';
import { getSession } from '@/lib/session';
import { HOME } from '@/lib/access';
import Flash from '@/components/Flash';
import { login } from '../actions/auth';

export const metadata = { title: 'Staff sign in' };

export default async function LoginPage() {
  const user = await getSession();
  if (user) redirect(HOME[user.access_level]);
  return (
    <div className="login-wrap">
      <div className="login-art hero">
        <Link className="logo" href="/" style={{ position: 'relative', zIndex: 1 }}>Al-Saef <span>Hotel</span></Link>
        <div style={{ position: 'relative', zIndex: 1 }}>
          <h1>The counter register, now digital.</h1>
          <p style={{ color: '#e3d0b6', maxWidth: '28em' }}>Orders, kitchen tickets, payments, wages and daily sales — in one simple place.</p>
        </div>
        <small style={{ position: 'relative', zIndex: 1, color: '#bba78c' }}>CS 341 Database Systems · Course project</small>
      </div>
      <div className="login-form">
        <div className="card">
          <h2>Staff sign in</h2>
          <Suspense><Flash /></Suspense>
          <form action={login}>
            <div className="field"><label htmlFor="u">Username</label><input id="u" name="username" autoComplete="username" required autoFocus /></div>
            <div className="field"><label htmlFor="p">Password</label><input id="p" type="password" name="password" autoComplete="current-password" required /></div>
            <button className="btn primary block lg">Sign in</button>
          </form>
          <div className="demo-logins">
            <b>Demo accounts</b><br />
            Owner <code>ismail / owner123</code><br />
            Cashier <code>farhan / cashier123</code><br />
            Waiter <code>sher / waiter123</code><br />
            Kitchen <code>gulagha / kitchen123</code>
          </div>
          <p className="mt mb0"><Link href="/">← Back to website</Link></p>
        </div>
      </div>
    </div>
  );
}
