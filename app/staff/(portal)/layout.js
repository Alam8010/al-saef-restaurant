import { Suspense } from 'react';
import Link from 'next/link';
import { requireUser } from '@/lib/auth';
import { can, HOME } from '@/lib/access';
import { label } from '@/lib/format';
import NavLink from '@/components/NavLink';
import Flash from '@/components/Flash';
import { logout } from '../actions/auth';

export default async function PortalLayout({ children }) {
  const user = await requireUser();
  const show = (area) => can(user, area);
  return (
    <div className="staff-body">
      <div className="shell">
        <aside className="sidebar">
          <Link className="logo" href={HOME[user.access_level]}>Al-Saef <span>Hotel</span><small>Restaurant system</small></Link>
          {show('dashboard') && <NavLink href="/staff/dashboard" icon="dashboard">Dashboard</NavLink>}
          {show('pos') && <NavLink href="/staff/pos" icon="pos">New order</NavLink>}
          {show('orders') && <NavLink href="/staff/orders" icon="orders">Orders</NavLink>}
          {show('kitchen') && <NavLink href="/staff/kitchen" icon="kitchen">Kitchen</NavLink>}
          {(show('menu') || show('customers')) && <div className="sep">Records</div>}
          {show('menu') && <NavLink href="/staff/menu" icon="menu">Menu</NavLink>}
          {show('customers') && <NavLink href="/staff/customers" icon="customers">Customers</NavLink>}
          {show('staff') && <div className="sep">Owner</div>}
          {show('staff') && <NavLink href="/staff/team" icon="staff">Staff</NavLink>}
          {show('payroll') && <NavLink href="/staff/payroll" icon="payroll">Wages</NavLink>}
          {show('reports') && <NavLink href="/staff/reports" icon="reports">Sales reports</NavLink>}
          <NavLink href="/" icon="site" external>Public website</NavLink>
          <div className="me">
            <div><b>{user.name}</b><small>{label(user.access_level)}</small></div>
            <form action={logout}><button className="btn sm signout">Sign out</button></form>
          </div>
        </aside>
        <main className="main">
          <Suspense><Flash /></Suspense>
          {children}
        </main>
      </div>
    </div>
  );
}
