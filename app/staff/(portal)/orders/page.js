import Link from 'next/link';
import RowLink from '@/components/RowLink';
import { query } from '@/lib/db';
import { requireUser } from '@/lib/auth';
import { can } from '@/lib/access';
import { dt, label, rs } from '@/lib/format';
import { Status, Pay, OrderType } from '@/components/Badges';

export const metadata = { title: 'Orders' };
const STATUSES = ['placed', 'preparing', 'ready', 'completed', 'cancelled'];

export default async function OrdersPage({ searchParams }) {
  const user = await requireUser('orders');
  const sp = await searchParams;
  const f = { day: sp.day || 'today', status: sp.status || '', type: sp.type || '', q: (sp.q || '').trim() };

  const where = [];
  const params = [];
  const p = (v) => { params.push(v); return `$${params.length}`; };
  if (f.day === 'today') where.push("(order_time AT TIME ZONE 'Asia/Karachi')::date = (now() AT TIME ZONE 'Asia/Karachi')::date");
  else if (f.day === 'week') where.push("order_time >= now() - interval '7 days'");
  if (f.status === 'open') where.push("status IN ('placed','preparing','ready')");
  else if (STATUSES.includes(f.status)) where.push(`status = ${p(f.status)}`);
  if (['dine_in', 'foodpanda'].includes(f.type)) where.push(`order_type = ${p(f.type)}`);
  if (f.q) {
    const q = f.q.replace(/^#/, '');
    if (/^\d{1,12}$/.test(q)) where.push(`order_id = ${p(q)}`);
    else { const like = p(`%${f.q}%`); where.push(`(customer_name ILIKE ${like} OR customer_phone ILIKE ${like} OR taken_by_name ILIKE ${like})`); }
  }

  // READ: filtered order list with totals from the summary view
  const orders = await query(
    `SELECT * FROM v_order_summary ${where.length ? 'WHERE ' + where.join(' AND ') : ''}
     ORDER BY order_time DESC LIMIT 200`, params);
  const live = orders.filter((o) => o.status !== 'cancelled');
  const billed = live.reduce((s, o) => s + o.total, 0);
  const outstanding = live.reduce((s, o) => s + o.balance, 0);

  return (
    <>
      <div className="page-head">
        <div><h1>Orders</h1><p>{orders.length} orders · billed {rs(billed)} · outstanding {rs(outstanding)}</p></div>
        {can(user, 'pos') && <Link className="btn primary" href="/staff/pos">+ New order</Link>}
      </div>
      <form className="card" method="get">
        <div className="formgrid">
          <div><label>Date</label><select name="day" defaultValue={f.day}>
            <option value="today">Today</option><option value="week">Last 7 days</option><option value="all">All dates</option></select></div>
          <div><label>Status</label><select name="status" defaultValue={f.status}>
            <option value="">Any status</option><option value="open">Open (not finished)</option>
            {STATUSES.map((s) => <option key={s} value={s}>{label(s)}</option>)}</select></div>
          <div><label>Type</label><select name="type" defaultValue={f.type}>
            <option value="">Dine-in &amp; Foodpanda</option><option value="dine_in">Dine-in</option><option value="foodpanda">Foodpanda</option></select></div>
          <div><label>Search</label><input name="q" defaultValue={f.q} placeholder="Order #, customer, phone, waiter" /></div>
          <div className="row"><button className="btn primary">Filter</button><Link className="btn" href="/staff/orders">Reset</Link></div>
        </div>
      </form>
      <div className="card mt table-wrap">
        <table>
          <thead><tr><th>#</th><th>Time</th><th>Type</th><th>Customer</th><th>Taken by</th><th>Status</th><th>Payment</th><th className="num">Items</th><th className="num">Bill</th><th className="num">Balance</th></tr></thead>
          <tbody>
            {orders.map((o) => (
              <RowLink key={o.order_id} href={`/staff/orders/${o.order_id}`}>
                <td><Link href={`/staff/orders/${o.order_id}`}><b>#{o.order_id}</b></Link></td>
                <td className="nowrap">{dt(o.order_time, 'short')}</td>
                <td><OrderType o={o} /></td>
                <td>{o.customer_name || 'Walk-in'}{o.customer_phone && <><br /><small>{o.customer_phone}</small></>}</td>
                <td>{o.taken_by_name || '—'}</td>
                <td><Status s={o.status} /></td>
                <td>{o.status !== 'cancelled' && <Pay p={o.payment_status} />}</td>
                <td className="num">{o.item_count}</td>
                <td className="num">{rs(o.total)}</td>
                <td className="num">{o.status !== 'cancelled' ? rs(o.balance) : '—'}</td>
              </RowLink>
            ))}
            {!orders.length && <tr><td colSpan={10} className="empty">No orders match these filters.</td></tr>}
          </tbody>
        </table>
      </div>
    </>
  );
}
