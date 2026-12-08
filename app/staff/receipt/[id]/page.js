import { notFound } from 'next/navigation';
import { query, queryOne } from '@/lib/db';
import { requireUser } from '@/lib/auth';
import { toId } from '@/lib/params';
import { dt, label, rs } from '@/lib/format';
import PrintButton from '@/components/PrintButton';

export const metadata = { title: 'Bill' };

export default async function Receipt({ params }) {
  await requireUser('orders');
  const id = toId((await params).id);
  // READ: order, lines and payments for the printed bill
  const order = await queryOne('SELECT * FROM v_order_summary WHERE order_id = $1', [id]);
  if (!order) notFound();
  const lines = await query('SELECT * FROM v_order_lines WHERE order_id = $1 ORDER BY category, item_name', [id]);
  const payments = await query('SELECT * FROM payment WHERE order_id = $1 ORDER BY paid_at', [id]);
  return (
    <div style={{ background: '#eee', minHeight: '100vh', paddingTop: 1 }}>
      <div className="receipt">
        <h2>AL-SAEF HOTEL</h2>
        <div className="c">Afghan Cuisine · Near Bus Terminal</div>
        <hr />
        <div>Bill #: {order.order_id}</div>
        <div>Date: {dt(order.order_time)}</div>
        <div>{label(order.order_type)}{order.seating_area && ` · ${label(order.seating_area)}`}</div>
        {order.customer_name && <div>Customer: {order.customer_name}</div>}
        <div>Served by: {order.taken_by_name || '-'}</div>
        <hr />
        <table><tbody>
          {lines.map((l) => [
            <tr key={`${l.order_item_id}a`}><td colSpan={2}>{l.item_name}</td></tr>,
            <tr key={`${l.order_item_id}b`}><td>&nbsp;&nbsp;{l.quantity} x {Math.round(l.unit_price_at_order)}</td><td className="num">{Math.round(l.line_total).toLocaleString('en-US')}</td></tr>,
          ])}
        </tbody></table>
        <hr />
        <table><tbody>
          <tr><td><b>TOTAL</b></td><td className="num"><b>{rs(order.total)}</b></td></tr>
          {payments.map((p) => <tr key={p.payment_id}><td>Paid ({p.method})</td><td className="num">{rs(p.amount)}</td></tr>)}
          <tr><td>Balance</td><td className="num">{rs(order.balance)}</td></tr>
        </tbody></table>
        <hr />
        <div className="c">Shukriya! Come again.</div>
      </div>
      <div className="noprint" style={{ textAlign: 'center', paddingBottom: '2rem' }}><PrintButton /></div>
    </div>
  );
}
