'use server';
import { execute } from '@/lib/db';
import { back, requireAction } from '@/lib/auth';
import { can } from '@/lib/access';
import { attempt, field } from '@/lib/forms';

const orderPage = (id) => `/staff/orders/${id}`;

export async function placeOrder(formData) {
  const user = await requireAction('pos');
  let items = [];
  try {
    items = JSON.parse(field(formData, 'items_json') || '[]')
      .map((i) => ({ menu_item_id: parseInt(i.menu_item_id, 10), quantity: parseInt(i.quantity, 10) }))
      .filter((i) => i.menu_item_id > 0 && i.quantity > 0);
  } catch { items = []; }
  if (!items.length) back('/staff/pos', 'Add at least one dish to the order.', 'err');

  // CREATE: stored procedure inserts customer (optional), order header and lines in one transaction
  const { result, err } = await attempt(() => execute(
    'CALL sp_place_order($1, $2, $3::jsonb, $4, $5, $6, $7, NULL)',
    [field(formData, 'order_type'), field(formData, 'seating_area') || null, JSON.stringify(items),
     field(formData, 'customer_name'), field(formData, 'customer_phone'),
     parseInt(field(formData, 'taken_by'), 10) || user.staff_id, field(formData, 'notes')]));
  if (err) back('/staff/pos', err, 'err');
  back(orderPage(result.p_order_id), `Order #${result.p_order_id} placed and sent to the kitchen.`);
}

export async function addItem(orderId, formData) {
  await requireAction('orders');
  // CREATE / UPDATE: add dish or increase its quantity (procedure + triggers)
  const { err } = await attempt(() => execute('CALL sp_add_order_item($1, $2, $3)',
    [orderId, parseInt(field(formData, 'menu_item_id'), 10), parseInt(field(formData, 'quantity'), 10) || 1]));
  back(orderPage(orderId), err || 'Item added.', err ? 'err' : 'ok');
}

export async function updateQuantity(orderId, lineId, formData) {
  await requireAction('orders');
  // UPDATE: change quantity of one line
  const { err } = await attempt(() => execute(
    'UPDATE order_item SET quantity = $1 WHERE order_item_id = $2 AND order_id = $3',
    [parseInt(field(formData, 'quantity'), 10), lineId, orderId]));
  back(orderPage(orderId), err || 'Quantity updated.', err ? 'err' : 'ok');
}

export async function removeItem(orderId, lineId) {
  await requireAction('orders');
  // DELETE: remove one line (deferred trigger keeps at least one line per order)
  const { err } = await attempt(() => execute(
    'DELETE FROM order_item WHERE order_item_id = $1 AND order_id = $2', [lineId, orderId]));
  back(orderPage(orderId), err || 'Item removed.', err ? 'err' : 'ok');
}

export async function updateDetails(orderId, orderType, formData) {
  await requireAction('orders');
  const seating = orderType === 'foodpanda' ? null : field(formData, 'seating_area') || null;
  // UPDATE: seating area and kitchen notes
  const { err } = await attempt(() => execute(
    "UPDATE restaurant_order SET seating_area = $1, notes = NULLIF($2, '') WHERE order_id = $3",
    [seating, field(formData, 'notes'), orderId]));
  back(orderPage(orderId), err || 'Order details saved.', err ? 'err' : 'ok');
}

export async function changeStatus(orderId, newStatus) {
  const user = await requireAction('orders');
  if (newStatus === 'cancelled' && !can(user, 'payments')) back(orderPage(orderId), 'Only the counter can cancel orders.', 'err');
  if (['preparing', 'ready'].includes(newStatus) && !can(user, 'cooking')) back(orderPage(orderId), 'Only the kitchen can mark orders preparing or ready.', 'err');
  // UPDATE: status change through the procedure (trigger validates the transition)
  const { err } = await attempt(() => execute('CALL sp_update_order_status($1, $2)', [orderId, newStatus]));
  back(orderPage(orderId), err || `Order marked ${newStatus}.`, err ? 'err' : 'ok');
}

export async function addPayment(orderId, formData) {
  await requireAction('payments');
  // CREATE: record payment (trigger blocks over-payment and may auto-complete the order)
  const { result, err } = await attempt(() => execute('CALL sp_record_payment($1, $2, $3, $4, NULL)',
    [orderId, field(formData, 'amount') || null, field(formData, 'method'), field(formData, 'reference')]));
  back(orderPage(orderId), err || `Payment #${result.p_payment_id} recorded.`, err ? 'err' : 'ok');
}

export async function deletePayment(orderId, paymentId) {
  await requireAction('corrections');
  // DELETE: owner correction of a wrong payment entry (trigger blocks completed orders)
  const { err } = await attempt(() => execute(
    'DELETE FROM payment WHERE payment_id = $1 AND order_id = $2', [paymentId, orderId]));
  back(orderPage(orderId), err || 'Payment entry deleted.', err ? 'err' : 'ok');
}

export async function deleteOrder(orderId) {
  await requireAction('corrections');
  // DELETE: only cancelled orders; their lines go with ON DELETE CASCADE
  const { result, err } = await attempt(() => execute(
    "DELETE FROM restaurant_order WHERE order_id = $1 AND status = 'cancelled'", [orderId]));
  if (err || !result) back(orderPage(orderId), err || 'Only cancelled orders can be deleted.', 'err');
  back('/staff/orders', `Order #${orderId} deleted.`);
}

export async function advanceKitchen(orderId, current) {
  await requireAction('cooking');
  const next = { placed: 'preparing', preparing: 'ready' }[current];
  if (!next) back('/staff/kitchen', 'Nothing to do for this order.', 'err');
  // UPDATE: placed -> preparing -> ready
  const { err } = await attempt(() => execute('CALL sp_update_order_status($1, $2)', [orderId, next]));
  back('/staff/kitchen', err || `Order #${orderId} is now ${next}.`, err ? 'err' : 'ok');
}
