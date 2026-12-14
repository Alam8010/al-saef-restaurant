import Link from 'next/link';
import RowLink from '@/components/RowLink';
import { notFound } from 'next/navigation';
import { query, queryOne } from '@/lib/db';
import { requireUser } from '@/lib/auth';
import { toId } from '@/lib/params';
import { dt, rs } from '@/lib/format';
import { Status, OrderType } from '@/components/Badges';
import ConfirmButton from '@/components/ConfirmButton';
import { updateCustomer, deleteCustomer } from '../../../actions/records';

export const metadata = { title: 'Customer' };

export default async function CustomerDetail({ params }) {
  await requireUser('customers');
  const id = toId((await params).id);
  // READ: customer + order history
  const customer = await queryOne('SELECT * FROM customer WHERE customer_id = $1', [id]);
  if (!customer) notFound();
  const orders = await query('SELECT * FROM v_order_summary WHERE customer_id = $1 ORDER BY order_time DESC', [id]);
  return (
    <>
      <div className="page-head"><div><h1>{customer.name}</h1><p>Customer since {dt(customer.created_at, 'date')}</p></div>
        <Link className="btn" href="/staff/customers">← Customers</Link></div>
      <div className="grid" style={{ gridTemplateColumns: 'minmax(0,1fr) minmax(0,2fr)', alignItems: 'start' }}>
        <div>
          <form className="card" action={updateCustomer.bind(null, id)}>
            <h3>Details</h3>
            <div className="field"><label>Name</label><input name="name" defaultValue={customer.name} required maxLength={150} /></div>
            <div className="field"><label>Phone</label><input name="phone" defaultValue={customer.phone || ''} maxLength={30} /></div>
            <button className="btn primary">Save</button>
          </form>
          <form className="card" action={deleteCustomer.bind(null, id)}>
            <h3>Delete</h3><p className="muted"><small>Past orders are kept; they just lose the customer link.</small></p>
            <ConfirmButton message={`Delete ${customer.name}? Their orders will be kept as walk-in orders.`}>Delete customer</ConfirmButton>
          </form>
        </div>
        <div className="card table-wrap">
          <h3>Order history ({orders.length})</h3>
          <table>
            <thead><tr><th>#</th><th>Date</th><th>Type</th><th>Status</th><th className="num">Bill</th></tr></thead>
            <tbody>
              {orders.map((o) => (
                <RowLink key={o.order_id} href={`/staff/orders/${o.order_id}`}><td><Link href={`/staff/orders/${o.order_id}`}>#{o.order_id}</Link></td>
                  <td>{dt(o.order_time, 'date')}</td><td><OrderType o={o} /></td><td><Status s={o.status} /></td><td className="num">{rs(o.total)}</td></RowLink>
              ))}
              {!orders.length && <tr><td colSpan={5} className="empty">No orders yet.</td></tr>}
            </tbody>
          </table>
        </div>
      </div>
    </>
  );
}
