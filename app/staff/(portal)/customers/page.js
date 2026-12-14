import Link from 'next/link';
import RowLink from '@/components/RowLink';
import { query } from '@/lib/db';
import { requireUser } from '@/lib/auth';
import { dt, rs } from '@/lib/format';
import { createCustomer } from '../../actions/records';

export const metadata = { title: 'Customers' };

export default async function Customers({ searchParams }) {
  await requireUser('customers');
  const q = ((await searchParams).q || '').trim();
  // READ: customers with number of orders, total spend and last visit
  const customers = await query(`
    SELECT c.customer_id, c.name, c.phone, c.created_at,
           COUNT(o.order_id) FILTER (WHERE o.status <> 'cancelled')        AS orders,
           COALESCE(SUM(o.total) FILTER (WHERE o.status <> 'cancelled'), 0) AS spent,
           MAX(o.order_time)                                               AS last_order
    FROM   customer c
    LEFT   JOIN v_order_summary o ON o.customer_id = c.customer_id
    WHERE  ($1 = '' OR c.name ILIKE '%' || $1 || '%' OR c.phone ILIKE '%' || $1 || '%')
    GROUP  BY c.customer_id
    ORDER  BY spent DESC, c.name`, [q]);
  return (
    <>
      <div className="page-head"><div><h1>Customers</h1><p>Regulars who left a name or phone number. Walk-ins don&apos;t need a record.</p></div></div>
      <div className="grid" style={{ gridTemplateColumns: 'minmax(0,2fr) minmax(0,1fr)', alignItems: 'start' }}>
        <div className="card">
          <form method="get" className="row" style={{ flexWrap: 'nowrap', marginBottom: '1rem' }}>
            <input name="q" defaultValue={q} placeholder="Search name or phone" /><button className="btn">Search</button>
          </form>
          <div className="table-wrap">
            <table>
              <thead><tr><th>Name</th><th>Phone</th><th className="num">Orders</th><th className="num">Spent</th><th>Last visit</th></tr></thead>
              <tbody>
                {customers.map((c) => (
                  <RowLink key={c.customer_id} href={`/staff/customers/${c.customer_id}`}>
                    <td><Link href={`/staff/customers/${c.customer_id}`}><b>{c.name}</b></Link></td>
                    <td>{c.phone || '—'}</td><td className="num">{c.orders}</td><td className="num">{rs(c.spent)}</td>
                    <td><small>{dt(c.last_order, 'date')}</small></td>
                  </RowLink>
                ))}
                {!customers.length && <tr><td colSpan={5} className="empty">No customers found.</td></tr>}
              </tbody>
            </table>
          </div>
        </div>
        <form className="card" action={createCustomer}>
          <h3>Add customer</h3>
          <div className="field"><label>Name</label><input name="name" required maxLength={150} /></div>
          <div className="field"><label>Phone</label><input name="phone" placeholder="03xx xxxxxxx" maxLength={30} /></div>
          <button className="btn primary">Add customer</button>
        </form>
      </div>
    </>
  );
}
