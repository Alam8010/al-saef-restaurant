import { query } from '@/lib/db';
import { requireUser } from '@/lib/auth';
import { CATEGORIES, SEATING } from '@/lib/menu';
import PosCart from '@/components/PosCart';
import { placeOrder } from '../../actions/orders';

export const metadata = { title: 'New order' };

export default async function PosPage() {
  const user = await requireUser('pos');
  // READ: dishes that can be ordered now
  const menu = await query(`
    SELECT menu_item_id, name, category, current_price
    FROM   menu_item
    WHERE  availability
    ORDER  BY array_position($1::varchar[], category::varchar), name`, [CATEGORIES]);
  // READ: staff who can take orders (for the "taken by" list)
  const takers = await query(`
    SELECT staff_id, name, role FROM staff
    WHERE  employment_status = 'active' AND role IN ('waiter','cashier','owner')
    ORDER  BY role <> 'waiter', name`);
  return (
    <>
      <div className="page-head">
        <div><h1>New order</h1><p>Tap dishes to add them. The order goes to the kitchen as soon as you place it.</p></div>
      </div>
      <PosCart menu={menu} categories={CATEGORIES} takers={takers} seating={SEATING} me={user.staff_id} action={placeOrder} />
    </>
  );
}
