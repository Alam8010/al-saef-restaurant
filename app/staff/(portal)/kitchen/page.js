import Link from 'next/link';
import { query } from '@/lib/db';
import { requireUser } from '@/lib/auth';
import { can } from '@/lib/access';
import { label } from '@/lib/format';
import AutoRefresh from '@/components/AutoRefresh';
import { advanceKitchen } from '../../actions/orders';

export const metadata = { title: 'Kitchen' };
const COLUMNS = [['placed', 'New orders', 'Start cooking'], ['preparing', 'Cooking', 'Mark ready'], ['ready', 'Ready to serve', null]];

export default async function Kitchen() {
  const user = await requireUser('kitchen');
  // READ: open orders with their dishes from the kitchen view
  const queue = await query(`
    SELECT * FROM v_kitchen_queue
    ORDER  BY array_position(ARRAY['placed','preparing','ready']::varchar[], status::varchar), order_time`);
  return (
    <>
      <AutoRefresh seconds={30} />
      <div className="page-head"><div><h1>Kitchen</h1><p>Oldest orders first · refreshes every 30 seconds</p></div></div>
      <div className="kds">
        {COLUMNS.map(([st, title, btn]) => {
          const list = queue.filter((o) => o.status === st);
          return (
            <section className="kds-col" key={st}>
              <h2>{title} <span className={`badge b-${st}`}>{list.length}</span></h2>
              {list.map((o) => (
                <div key={o.order_id} className={`ticket ${st}${o.minutes_waiting > 30 && st !== 'ready' ? ' late' : ''}`}>
                  <div className="t-head"><b>#{o.order_id}</b>
                    <small>{o.minutes_waiting} min · {label(o.order_type)}{o.seating_area && ` · ${label(o.seating_area)}`}</small></div>
                  {o.notes && <div className="note">{o.notes}</div>}
                  <pre>{o.items}</pre>
                  {btn && can(user, 'cooking') ? (
                    <form action={advanceKitchen.bind(null, o.order_id, st)}>
                      <button className={`btn ${st === 'placed' ? 'primary' : 'success'} block`}>{btn}</button>
                    </form>
                  ) : can(user, 'orders') && <Link className="btn block" href={`/staff/orders/${o.order_id}`}>Open order</Link>}
                </div>
              ))}
              {!list.length && <p className="empty card">Nothing here.</p>}
            </section>
          );
        })}
      </div>
    </>
  );
}
