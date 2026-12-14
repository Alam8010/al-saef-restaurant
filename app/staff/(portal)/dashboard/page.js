import Link from 'next/link';
import { query, queryOne } from '@/lib/db';
import { requireUser } from '@/lib/auth';
import { can } from '@/lib/access';
import { dt, rs } from '@/lib/format';
import { Status, Pay, OrderType } from '@/components/Badges';
import AutoRefresh from '@/components/AutoRefresh';
import RowLink from '@/components/RowLink';

export const metadata = { title: 'Dashboard' };
const TODAY = "(now() AT TIME ZONE 'Asia/Karachi')::date";

export default async function Dashboard() {
  const user = await requireUser('dashboard');
  // The five reads are independent, so they run at the same time.
  const [today, methodRows, week, open, top] = await Promise.all([
  // READ: today's order count, sales, open orders and unpaid balance
  queryOne(`
    SELECT COUNT(*) FILTER (WHERE status <> 'cancelled')                              AS orders,
           COALESCE(SUM(total)   FILTER (WHERE status <> 'cancelled'), 0)            AS revenue,
           COUNT(*) FILTER (WHERE status IN ('placed','preparing','ready'))           AS open_orders,
           COALESCE(SUM(balance) FILTER (WHERE status <> 'cancelled'), 0)            AS outstanding,
           COUNT(*) FILTER (WHERE order_type = 'foodpanda' AND status <> 'cancelled') AS foodpanda
    FROM   v_order_summary
    WHERE  (order_time AT TIME ZONE 'Asia/Karachi')::date = ${TODAY}`),
  // READ: money received today by payment method
  query(`
    SELECT method, SUM(amount) AS amount
    FROM   payment
    WHERE  (paid_at AT TIME ZONE 'Asia/Karachi')::date = ${TODAY}
    GROUP  BY method`),
  // READ: last 7 days of sales (stored function) for the mini chart
  query(`SELECT * FROM fn_sales_report(${TODAY} - 6, ${TODAY})`),
  // READ: orders still in progress, oldest first
  query(`
    SELECT * FROM v_order_summary
    WHERE  status IN ('placed','preparing','ready')
    ORDER  BY order_time`),
  // READ: best sellers by revenue
  query(`
    SELECT name, category, qty_sold, revenue FROM v_menu_popularity
    ORDER  BY revenue DESC LIMIT 5`),
  ]);
  const methods = Object.fromEntries(methodRows.map((r) => [r.method, r.amount]));
  const maxRev = Math.max(1, ...week.map((d) => d.revenue));

  return (
    <>
      <AutoRefresh seconds={60} />
      <div className="page-head">
        <div><h1>Today at Al-Saef</h1><p>{dt(week[week.length - 1].sale_date, 'long')} · refreshes every minute</p></div>
        <Link className="btn primary" href="/staff/pos">+ New order</Link>
      </div>

      <div className="grid g4">
        <div className="kpi"><div className="k">Sales today</div><div className="v">{rs(today.revenue)}</div><div className="s">{today.orders} orders · {today.foodpanda} Foodpanda</div></div>
        <div className="kpi"><div className="k">Cash received</div><div className="v">{rs(methods.cash || 0)}</div><div className="s">at the counter</div></div>
        <div className="kpi"><div className="k">Online received</div><div className="v">{rs(methods.online || 0)}</div><div className="s">JazzCash / Easypaisa / Foodpanda</div></div>
        <div className="kpi"><div className="k">Still to collect</div><div className="v">{rs(today.outstanding)}</div><div className="s">{today.open_orders} orders in progress</div></div>
      </div>

      <div className="grid g2 mt">
        <div className="card">
          <div className="spread"><h3 className="mb0">Last 7 days</h3>{can(user, 'reports') && <Link href="/staff/reports">Full report →</Link>}</div>
          <div className="bars">
            {week.map((d, i) => (
              <div key={d.sale_date} className={`bar${i === week.length - 1 ? ' today' : ''}`}>
                <b>{d.revenue ? `${Math.round(d.revenue / 1000)}k` : '0'}</b>
                <i style={{ height: `${(d.revenue / maxRev) * 100}%` }} />
                <small>{dt(d.sale_date, 'weekday')}</small>
              </div>
            ))}
          </div>
        </div>
        <div className="card">
          <h3>Best sellers</h3>
          <table>
            <thead><tr><th>Dish</th><th className="num">Sold</th><th className="num">Revenue</th></tr></thead>
            <tbody>
              {top.map((t) => <tr key={t.name}><td>{t.name}<br /><small>{t.category}</small></td><td className="num">{t.qty_sold}</td><td className="num">{rs(t.revenue)}</td></tr>)}
            </tbody>
          </table>
        </div>
      </div>

      <div className="card mt">
        <div className="spread"><h3 className="mb0">Orders in progress</h3><Link href="/staff/kitchen">Kitchen screen →</Link></div>
        <div className="table-wrap mt">
          <table>
            <thead><tr><th>#</th><th>Time</th><th>Type</th><th>Customer</th><th>Status</th><th>Payment</th><th className="num">Bill</th><th className="num">Balance</th></tr></thead>
            <tbody>
              {open.map((o) => (
                <RowLink key={o.order_id} href={`/staff/orders/${o.order_id}`}>
                  <td><Link href={`/staff/orders/${o.order_id}`}><b>#{o.order_id}</b></Link></td>
                  <td className="nowrap">{dt(o.order_time, 'time')}</td>
                  <td><OrderType o={o} /></td>
                  <td>{o.customer_name || 'Walk-in'}</td>
                  <td><Status s={o.status} /></td>
                  <td><Pay p={o.payment_status} /></td>
                  <td className="num">{rs(o.total)}</td>
                  <td className="num">{rs(o.balance)}</td>
                </RowLink>
              ))}
              {!open.length && <tr><td colSpan={8} className="empty">No open orders right now.</td></tr>}
            </tbody>
          </table>
        </div>
      </div>
    </>
  );
}
