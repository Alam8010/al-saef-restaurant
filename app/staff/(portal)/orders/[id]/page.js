import Link from 'next/link';
import { notFound } from 'next/navigation';
import { query, queryOne } from '@/lib/db';
import { requireUser } from '@/lib/auth';
import { can } from '@/lib/access';
import { toId } from '@/lib/params';
import { CATEGORIES, SEATING } from '@/lib/menu';
import { dt, label, rs } from '@/lib/format';
import { Status, Pay, OrderType } from '@/components/Badges';
import ConfirmButton from '@/components/ConfirmButton';
import {
  addItem, updateQuantity, removeItem, updateDetails, changeStatus, addPayment, deletePayment, deleteOrder,
} from '../../../actions/orders';

export async function generateMetadata({ params }) {
  return { title: `Order #${(await params).id}` };
}
const NEXT = { placed: 'preparing', preparing: 'ready' };

export default async function OrderDetail({ params }) {
  const user = await requireUser('orders');
  const id = toId((await params).id);
  // The four reads are independent, so they run at the same time.
  const [order, lines, payments, menu] = await Promise.all([
    // READ: order header with bill / paid / balance
    queryOne('SELECT * FROM v_order_summary WHERE order_id = $1', [id]),
    // READ: order lines
    query('SELECT * FROM v_order_lines WHERE order_id = $1 ORDER BY category, item_name', [id]),
    // READ: payments received for this order
    query('SELECT * FROM payment WHERE order_id = $1 ORDER BY paid_at', [id]),
    // READ: dishes that can be added
    query(`
      SELECT menu_item_id, name, current_price FROM menu_item WHERE availability
      ORDER BY array_position($1::varchar[], category::varchar), name`, [CATEGORIES]),
  ]);
  if (!order) notFound();

  const editable = ['placed', 'preparing'].includes(order.status);
  const next = NEXT[order.status];
  const open = ['placed', 'preparing', 'ready'].includes(order.status);

  return (
    <>
      <div className="page-head">
        <div>
          <h1>Order #{order.order_id} <Status s={order.status} /></h1>
          <p>{dt(order.order_time)} · <OrderType o={order} /> · taken by {order.taken_by_name || '—'}</p>
        </div>
        <div className="row">
          <Link className="btn" href="/staff/orders">← All orders</Link>
          <Link className="btn" href={`/staff/receipt/${id}`} target="_blank">Print bill</Link>
        </div>
      </div>

      <div className="grid" style={{ gridTemplateColumns: 'minmax(0,1.6fr) minmax(0,1fr)', alignItems: 'start' }}>
        <div>
          <div className="card">
            <h3>Items</h3>
            <div className="table-wrap">
              <table>
                <thead><tr><th>Dish</th><th className="num">Price</th><th className="num">Qty</th><th className="num">Line total</th>{editable && <th />}</tr></thead>
                <tbody>
                  {lines.map((l) => (
                    <tr key={l.order_item_id}>
                      <td>{l.item_name}<br /><small>{l.category}</small></td>
                      <td className="num">{rs(l.unit_price_at_order)}</td>
                      <td className="num">
                        {editable ? (
                          <form className="inline row" style={{ justifyContent: 'flex-end', flexWrap: 'nowrap' }} action={updateQuantity.bind(null, id, l.order_item_id)}>
                            <input type="number" name="quantity" min="1" max="100" defaultValue={l.quantity} style={{ width: 70 }} />
                            <button className="btn sm">Save</button>
                          </form>
                        ) : l.quantity}
                      </td>
                      <td className="num">{rs(l.line_total)}</td>
                      {editable && (
                        <td className="num">
                          <form className="inline" action={removeItem.bind(null, id, l.order_item_id)}>
                            <button className="btn sm danger" title="Remove">✕</button>
                          </form>
                        </td>
                      )}
                    </tr>
                  ))}
                </tbody>
                <tfoot><tr><td colSpan={3}>Total</td><td className="num">{rs(order.total)}</td>{editable && <td />}</tr></tfoot>
              </table>
            </div>
            {editable ? (
              <form action={addItem.bind(null, id)} className="row mt" style={{ flexWrap: 'nowrap' }}>
                <select name="menu_item_id" required defaultValue="">
                  <option value="">Add a dish…</option>
                  {menu.map((m) => <option key={m.menu_item_id} value={m.menu_item_id}>{m.name} — {rs(m.current_price)}</option>)}
                </select>
                <input type="number" name="quantity" defaultValue={1} min="1" max="100" style={{ width: 80 }} />
                <button className="btn primary">Add</button>
              </form>
            ) : <p className="muted mt mb0"><small>Items are locked once the order is {order.status}.</small></p>}
          </div>

          <div className="card">
            <h3>Details</h3>
            <form action={updateDetails.bind(null, id, order.order_type)}>
              <div className="formgrid">
                {order.order_type === 'dine_in' && (
                  <div><label>Seating area</label>
                    <select name="seating_area" defaultValue={order.seating_area}>
                      {SEATING.map((s) => <option key={s} value={s}>{label(s)}</option>)}
                    </select></div>
                )}
                <div style={{ gridColumn: 'span 2' }}><label>Kitchen notes</label><input name="notes" defaultValue={order.notes || ''} maxLength={300} /></div>
                <div><button className="btn">Save details</button></div>
              </div>
            </form>
            <dl className="kv mt">
              <dt>Customer</dt>
              <dd>
                {order.customer_id ? (
                  <>
                    {can(user, 'customers') ? <Link href={`/staff/customers/${order.customer_id}`}>{order.customer_name}</Link> : order.customer_name}
                    {order.customer_phone && ` · ${order.customer_phone}`}
                  </>
                ) : 'Walk-in'}
              </dd>
            </dl>
          </div>
        </div>

        <div>
          <div className="card">
            <h3>Status</h3>
            <div className="row">
              {next && can(user, 'cooking') && (
                <form className="inline" action={changeStatus.bind(null, id, next)}>
                  <button className="btn primary">Mark {label(next).toLowerCase()}</button>
                </form>
              )}
              {order.status === 'ready' && can(user, 'payments') && (
                <form className="inline" action={changeStatus.bind(null, id, 'completed')}>
                  <button className="btn success" disabled={order.balance > 0}>Complete order</button>
                </form>
              )}
              {open && can(user, 'payments') && (
                <form className="inline" action={changeStatus.bind(null, id, 'cancelled')}>
                  <ConfirmButton message={`Cancel order #${id}?`}>Cancel order</ConfirmButton>
                </form>
              )}
              {order.status === 'cancelled' && can(user, 'corrections') && (
                <form className="inline" action={deleteOrder.bind(null, id)}>
                  <ConfirmButton message={`Delete order #${id} permanently?`}>Delete order</ConfirmButton>
                </form>
              )}
            </div>
            {next && !can(user, 'cooking') && <p className="muted mt mb0"><small>The kitchen marks this order {label(next).toLowerCase()}.</small></p>}
            {order.status === 'ready' && order.balance > 0 && <p className="muted mt mb0"><small>Ready orders close automatically once fully paid.</small></p>}
          </div>

          <div className="card">
            <div className="spread"><h3 className="mb0">Payment</h3>{order.status !== 'cancelled' && <Pay p={order.payment_status} />}</div>
            <dl className="kv mt">
              <dt>Bill</dt><dd>{rs(order.total)}</dd>
              <dt>Paid</dt><dd>{rs(order.paid)}</dd>
              <dt>Balance</dt><dd className="money-big">{rs(order.balance)}</dd>
            </dl>
            {payments.length > 0 && (
              <table className="mt">
                <tbody>
                  {payments.map((p) => (
                    <tr key={p.payment_id}>
                      <td>{label(p.method)}{p.reference && <><br /><small>{p.reference}</small></>}</td>
                      <td><small>{dt(p.paid_at, 'short')}</small></td>
                      <td className="num">{rs(p.amount)}</td>
                      {can(user, 'corrections') && order.status !== 'completed' && (
                        <td>
                          <form className="inline" action={deletePayment.bind(null, id, p.payment_id)}>
                            <ConfirmButton className="btn sm danger" message="Delete this payment entry?" title="Delete">✕</ConfirmButton>
                          </form>
                        </td>
                      )}
                    </tr>
                  ))}
                </tbody>
              </table>
            )}
            {can(user, 'payments') && order.status !== 'cancelled' && order.balance > 0 && (
              <form action={addPayment.bind(null, id)} className="mt">
                <div className="grid g2" style={{ gap: '.6rem' }}>
                  <div className="field"><label>Amount</label><input type="number" name="amount" step="1" min="1" defaultValue={Math.round(order.balance)} required /></div>
                  <div className="field"><label>Method</label>
                    <select name="method" defaultValue={order.order_type === 'foodpanda' ? 'online' : 'cash'}>
                      <option value="cash">Cash</option><option value="online">Online</option>
                    </select></div>
                </div>
                <div className="field"><label>Reference <small>(required for online)</small></label><input name="reference" maxLength={60} placeholder="JazzCash / Easypaisa / Foodpanda ID" /></div>
                <button className="btn success block">Record payment</button>
              </form>
            )}
          </div>
        </div>
      </div>
    </>
  );
}
