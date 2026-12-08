import { query } from '@/lib/db';
import { requireUser } from '@/lib/auth';
import { addDays, dt, label, rs, todayISO } from '@/lib/format';

export const metadata = { title: 'Sales reports' };
const isDate = (s) => /^\d{4}-\d{2}-\d{2}$/.test(s || '');

export default async function Reports({ searchParams }) {
  await requireUser('reports');
  const sp = await searchParams;
  const today = todayISO();
  let from = isDate(sp.from) ? sp.from : addDays(today, -13);
  let to = isDate(sp.to) ? sp.to : today;
  if (from > to) [from, to] = [to, from];
  const rng = [from, to];
  const inRange = "(o.order_time AT TIME ZONE 'Asia/Karachi')::date BETWEEN $1 AND $2 AND o.status <> 'cancelled'";

  // READ: day-by-day sales (stored function)
  const days = await query('SELECT * FROM fn_sales_report($1, $2)', rng);
  // READ: sales per category
  const categories = await query(`
    SELECT l.category, SUM(l.quantity) AS qty, SUM(l.line_total) AS revenue
    FROM   v_order_lines l JOIN restaurant_order o USING (order_id)
    WHERE  ${inRange}
    GROUP  BY l.category ORDER BY revenue DESC`, rng);
  // READ: top 10 dishes
  const dishes = await query(`
    SELECT l.item_name, l.category, SUM(l.quantity) AS qty, SUM(l.line_total) AS revenue
    FROM   v_order_lines l JOIN restaurant_order o USING (order_id)
    WHERE  ${inRange}
    GROUP  BY l.item_name, l.category ORDER BY qty DESC, revenue DESC LIMIT 10`, rng);
  // READ: orders by seating area / channel
  const areas = await query(`
    SELECT COALESCE(o.seating_area, 'foodpanda') AS area, COUNT(*) AS orders, SUM(o.total) AS revenue
    FROM   v_order_summary o
    WHERE  ${inRange}
    GROUP  BY 1 ORDER BY revenue DESC`, rng);
  // READ: orders taken per staff member
  const takers = await query(`
    SELECT COALESCE(o.taken_by_name, '—') AS name, COUNT(*) AS orders, SUM(o.total) AS revenue
    FROM   v_order_summary o
    WHERE  ${inRange}
    GROUP  BY 1 ORDER BY orders DESC`, rng);
  // READ: busiest hours (service runs noon -> past midnight, so order 06:00 -> 05:00)
  const hours = await query(`
    SELECT hour, orders FROM (
      SELECT EXTRACT(HOUR FROM o.order_time AT TIME ZONE 'Asia/Karachi')::int AS hour, COUNT(*) AS orders
      FROM   restaurant_order o
      WHERE  ${inRange}
      GROUP  BY 1) h
    ORDER  BY (hour + 18) % 24`, rng);

  const sum = (k) => days.reduce((s, d) => s + d[k], 0);
  const t = { orders: sum('orders'), dine_in: sum('dine_in'), foodpanda: sum('foodpanda'), cancelled: sum('cancelled'),
    revenue: sum('revenue'), cash: sum('cash_received'), online: sum('online_received') };
  const avg = t.orders ? Math.round(t.revenue / t.orders) : 0;
  const maxDay = Math.max(1, ...days.map((d) => d.revenue));
  const maxCat = Math.max(1, ...categories.map((c) => c.revenue));
  const maxHour = Math.max(1, ...hours.map((h) => h.orders));

  return (
    <>
      <div className="page-head">
        <div><h1>Sales reports</h1><p>{dt(from, 'date')} – {dt(to, 'date')} · cancelled orders excluded</p></div>
        <form method="get" className="row">
          <input type="date" name="from" defaultValue={from} style={{ width: 'auto' }} />
          <input type="date" name="to" defaultValue={to} style={{ width: 'auto' }} />
          <button className="btn primary">Show</button>
        </form>
      </div>
      <div className="grid g4">
        <div className="kpi"><div className="k">Revenue</div><div className="v">{rs(t.revenue)}</div><div className="s">{t.orders} orders</div></div>
        <div className="kpi"><div className="k">Average bill</div><div className="v">{rs(avg)}</div><div className="s">per order</div></div>
        <div className="kpi"><div className="k">Dine-in / Foodpanda</div><div className="v">{t.dine_in} / {t.foodpanda}</div><div className="s">{t.cancelled} cancelled</div></div>
        <div className="kpi"><div className="k">Cash / Online received</div><div className="v" style={{ fontSize: '1.2rem' }}>{rs(t.cash)}<br />{rs(t.online)}</div></div>
      </div>

      <div className="card mt">
        <h3>Revenue per day</h3>
        <div className="bars" style={{ height: 190 }}>
          {days.map((d) => (
            <div className="bar" key={d.sale_date} title={`${dt(d.sale_date, 'wdm')}: ${rs(d.revenue)} from ${d.orders} orders`}>
              <b>{d.revenue ? `${Math.round(d.revenue / 1000)}k` : ''}</b>
              <i style={{ height: `${(d.revenue / maxDay) * 100}%` }} />
              <small>{dt(d.sale_date, 'daynum')}<br />{dt(d.sale_date, 'weekday')}</small>
            </div>
          ))}
        </div>
      </div>

      <div className="grid g2 mt" style={{ alignItems: 'start' }}>
        <div className="card">
          <h3>Sales by category</h3>
          {categories.map((c) => (
            <div className="hbar" key={c.category}><span>{c.category}</span><div className="track"><i style={{ width: `${(c.revenue / maxCat) * 100}%` }} /></div><span className="num">{rs(c.revenue)}</span></div>
          ))}
          {!categories.length && <p className="empty">No sales.</p>}
        </div>
        <div className="card">
          <h3>Busiest hours</h3>
          {hours.map((h) => (
            <div className="hbar" key={h.hour} style={{ gridTemplateColumns: '70px 1fr 60px' }}><span>{String(h.hour).padStart(2, '0')}:00</span>
              <div className="track"><i style={{ width: `${(h.orders / maxHour) * 100}%`, background: 'var(--saffron)' }} /></div><span className="num">{h.orders}</span></div>
          ))}
          {!hours.length && <p className="empty">No orders.</p>}
        </div>
      </div>

      <div className="grid g3 mt" style={{ alignItems: 'start' }}>
        <div className="card table-wrap">
          <h3>Top dishes</h3>
          <table><thead><tr><th>Dish</th><th className="num">Qty</th><th className="num">Revenue</th></tr></thead><tbody>
            {dishes.map((d) => <tr key={d.item_name}><td>{d.item_name}</td><td className="num">{d.qty}</td><td className="num">{rs(d.revenue)}</td></tr>)}
          </tbody></table>
        </div>
        <div className="card table-wrap">
          <h3>By seating / channel</h3>
          <table><thead><tr><th>Area</th><th className="num">Orders</th><th className="num">Revenue</th></tr></thead><tbody>
            {areas.map((a) => <tr key={a.area}><td>{label(a.area)}</td><td className="num">{a.orders}</td><td className="num">{rs(a.revenue)}</td></tr>)}
          </tbody></table>
        </div>
        <div className="card table-wrap">
          <h3>Orders taken by</h3>
          <table><thead><tr><th>Staff</th><th className="num">Orders</th><th className="num">Revenue</th></tr></thead><tbody>
            {takers.map((x) => <tr key={x.name}><td>{x.name}</td><td className="num">{x.orders}</td><td className="num">{rs(x.revenue)}</td></tr>)}
          </tbody></table>
        </div>
      </div>

      <div className="card mt table-wrap">
        <h3>Daily breakdown</h3>
        <table>
          <thead><tr><th>Date</th><th className="num">Orders</th><th className="num">Dine-in</th><th className="num">Foodpanda</th><th className="num">Cancelled</th><th className="num">Cash</th><th className="num">Online</th><th className="num">Revenue</th></tr></thead>
          <tbody>
            {[...days].reverse().map((d) => (
              <tr key={d.sale_date}><td>{dt(d.sale_date, 'wdate')}</td><td className="num">{d.orders}</td><td className="num">{d.dine_in}</td><td className="num">{d.foodpanda}</td><td className="num">{d.cancelled}</td>
                <td className="num">{rs(d.cash_received)}</td><td className="num">{rs(d.online_received)}</td><td className="num"><b>{rs(d.revenue)}</b></td></tr>
            ))}
          </tbody>
          <tfoot><tr><td>Total</td><td className="num">{t.orders}</td><td className="num">{t.dine_in}</td><td className="num">{t.foodpanda}</td><td className="num">{t.cancelled}</td><td className="num">{rs(t.cash)}</td><td className="num">{rs(t.online)}</td><td className="num">{rs(t.revenue)}</td></tr></tfoot>
        </table>
      </div>
    </>
  );
}
