import { query, queryOne } from '@/lib/db';
import { dt, label, rs } from '@/lib/format';

export const metadata = { title: 'Track your order' };
const STEPS = ['placed', 'preparing', 'ready', 'completed'];
const STEP_TEXT = { placed: 'Received', preparing: 'Cooking', ready: 'Ready', completed: 'Served & paid' };

export default async function TrackPage({ searchParams }) {
  const searched = String((await searchParams).order_id || '').trim().replace(/^#/, '');
  let order = null;
  let lines = [];
  if (/^\d{1,12}$/.test(searched)) {
    // READ: public status of one order (no customer details exposed)
    order = await queryOne(`
      SELECT order_id, order_time, order_type, status, total
      FROM   v_order_summary WHERE order_id = $1`, [searched]);
    if (order) {
      lines = await query(`
        SELECT item_name, quantity FROM v_order_lines
        WHERE  order_id = $1 ORDER BY item_name`, [searched]);
    }
  }
  const cur = order ? STEPS.indexOf(order.status) : -1;

  return (
    <section className="section">
      <div className="container track-box">
        <h1>Track your order</h1>
        <p className="muted">Enter the order number printed on your slip or given by the counter.</p>
        <form method="get" className="row" style={{ flexWrap: 'nowrap' }}>
          <input name="order_id" defaultValue={searched} placeholder="e.g. 112" inputMode="numeric" required />
          <button className="btn primary">Check</button>
        </form>

        {searched && !order && <div className="flash error mt">No order found with number “{searched}”.</div>}
        {order && (
          <div className="card mt2">
            <div className="spread">
              <div>
                <h2 className="mb0">Order #{order.order_id}</h2>
                <small>{dt(order.order_time)} · {label(order.order_type)}</small>
              </div>
              <span className={`badge b-${order.status}`}>{label(order.status)}</span>
            </div>
            {order.status === 'cancelled' ? (
              <div className="flash error mt">This order was cancelled. Please speak to the counter.</div>
            ) : (
              <div className="timeline">
                {STEPS.map((s, i) => (
                  <div key={s} className={`step ${i < cur || order.status === 'completed' ? 'done' : i === cur ? 'now' : ''}`}>
                    <div className="dot">{i + 1}</div>
                    {STEP_TEXT[s]}
                  </div>
                ))}
              </div>
            )}
            <table>
              <tbody>
                {lines.map((l) => <tr key={l.item_name}><td>{l.item_name}</td><td className="num">× {l.quantity}</td></tr>)}
              </tbody>
              <tfoot><tr><td>Total</td><td className="num">{rs(order.total)}</td></tr></tfoot>
            </table>
          </div>
        )}
      </div>
    </section>
  );
}
