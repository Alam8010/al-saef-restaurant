'use server';
// Menu, customers, staff, logins and wages.
import { execute } from '@/lib/db';
import { back, requireAction } from '@/lib/auth';
import { attempt, field } from '@/lib/forms';

const res = (path, err, okMsg) => back(path, err || okMsg, err ? 'err' : 'ok');

/* ------------------------------ MENU ------------------------------ */
const dishValues = (fd) => [field(fd, 'name'), field(fd, 'category'), field(fd, 'description') || null,
  field(fd, 'current_price') || null, fd.get('availability') === 'on'];

export async function createDish(formData) {
  await requireAction('menu_edit');
  // CREATE: new dish
  const { err } = await attempt(() => execute(
    `INSERT INTO menu_item (name, category, description, current_price, availability)
     VALUES ($1, $2, $3, $4, $5)`, dishValues(formData)));
  res('/staff/menu', err, 'Dish added to the menu.');
}

export async function updateDish(id, formData) {
  await requireAction('menu_edit');
  // UPDATE: dish details / price (old orders keep their frozen price)
  const { err } = await attempt(() => execute(
    `UPDATE menu_item SET name = $1, category = $2, description = $3, current_price = $4, availability = $5
     WHERE menu_item_id = $6`, [...dishValues(formData), id]));
  if (err) back(`/staff/menu/${id}/edit`, err, 'err');
  back('/staff/menu', 'Dish updated.');
}

export async function toggleDish(id, returnTo) {
  await requireAction('menu');
  // UPDATE: switch availability on/off (e.g. dish finished for the day)
  const row = await execute(
    `UPDATE menu_item SET availability = NOT availability
     WHERE menu_item_id = $1 RETURNING name, availability`, [id]);
  const target = typeof returnTo === 'string' && /^\/staff\/menu(\?category=[\w%.-]*)?$/.test(returnTo) ? returnTo : '/staff/menu';
  back(target, row ? `${row.name} is now ${row.availability ? 'available' : 'unavailable'}.` : null);
}

export async function deleteDish(id) {
  await requireAction('menu_edit');
  // DELETE: only dishes never ordered (FK ON DELETE RESTRICT)
  const { err } = await attempt(() => execute('DELETE FROM menu_item WHERE menu_item_id = $1', [id]));
  res('/staff/menu', err && 'This dish appears in past orders, so it cannot be deleted. Mark it unavailable instead.', 'Dish deleted.');
}

/* ---------------------------- CUSTOMERS --------------------------- */
export async function createCustomer(formData) {
  await requireAction('customers');
  // CREATE: new customer
  const { err } = await attempt(() => execute(
    "INSERT INTO customer (name, phone) VALUES ($1, NULLIF($2, ''))",
    [field(formData, 'name'), field(formData, 'phone')]));
  res('/staff/customers', err, 'Customer added.');
}

export async function updateCustomer(id, formData) {
  await requireAction('customers');
  // UPDATE: customer name / phone
  const { err } = await attempt(() => execute(
    "UPDATE customer SET name = $1, phone = NULLIF($2, '') WHERE customer_id = $3",
    [field(formData, 'name'), field(formData, 'phone'), id]));
  res(`/staff/customers/${id}`, err, 'Customer updated.');
}

export async function deleteCustomer(id) {
  await requireAction('customers');
  // DELETE: past orders are kept; their customer_id becomes NULL (ON DELETE SET NULL)
  await execute('DELETE FROM customer WHERE customer_id = $1', [id]);
  back('/staff/customers', 'Customer deleted. Their past orders are kept as walk-in orders.');
}

/* ------------------------------ STAFF ----------------------------- */
const staffValues = (fd) => [field(fd, 'name'), field(fd, 'role'), field(fd, 'phone') || null,
  field(fd, 'weekly_wage') || 0, field(fd, 'employment_status') || 'active', field(fd, 'hired_on') || null];

export async function createStaff(formData) {
  await requireAction('staff');
  // CREATE: new staff member
  const { err } = await attempt(() => execute(
    `INSERT INTO staff (name, role, phone, weekly_wage, employment_status, hired_on)
     VALUES ($1, $2, $3, $4, $5, COALESCE($6::date, CURRENT_DATE))`, staffValues(formData)));
  res('/staff/team', err, 'Staff member added.');
}

export async function updateStaff(id, formData) {
  await requireAction('staff');
  // UPDATE: staff details (setting inactive also disables the login via trigger)
  const { err } = await attempt(() => execute(
    `UPDATE staff SET name = $1, role = $2, phone = $3, weekly_wage = $4,
            employment_status = $5, hired_on = COALESCE($6::date, hired_on)
     WHERE staff_id = $7`, [...staffValues(formData), id]));
  if (err) back(`/staff/team/${id}`, err, 'err');
  back('/staff/team', 'Staff member updated.');
}

export async function deleteStaff(id) {
  const user = await requireAction('staff');
  if (id === user.staff_id) back('/staff/team', 'You cannot delete your own record.', 'err');
  // DELETE: only staff without wage history (FK RESTRICT); their login is cascaded
  const { err } = await attempt(() => execute('DELETE FROM staff WHERE staff_id = $1', [id]));
  res('/staff/team', err && 'This person has wage or order records, so they cannot be deleted. Set them to inactive instead.', 'Staff member deleted.');
}

export async function createLogin(staffId, formData) {
  await requireAction('staff');
  // CREATE: login account; password hashed with bcrypt inside the procedure
  const { err } = await attempt(() => execute('CALL sp_create_app_user($1, $2, $3, $4)',
    [staffId, field(formData, 'username'), (formData.get('password') ?? '').toString(), field(formData, 'access_level')]));
  res(`/staff/team/${staffId}`, err, 'Login created.');
}

export async function updateLogin(staffId, userId, formData) {
  const user = await requireAction('staff');
  const active = formData.get('is_active') === 'on';
  const level = field(formData, 'access_level');
  if (staffId === user.staff_id && (!active || level !== 'owner')) {
    back(`/staff/team/${staffId}`, 'You cannot disable or downgrade your own login.', 'err');
  }
  // UPDATE: access level / enabled
  const { err } = await attempt(() => execute(
    'UPDATE app_user SET access_level = $1, is_active = $2 WHERE user_id = $3', [level, active, userId]));
  res(`/staff/team/${staffId}`, err, 'Login updated.');
}

export async function resetPassword(staffId, userId, formData) {
  await requireAction('staff');
  // UPDATE: new password (procedure hashes it)
  const { err } = await attempt(() => execute('CALL sp_set_password($1, $2)',
    [userId, (formData.get('password') ?? '').toString()]));
  res(`/staff/team/${staffId}`, err, 'Password changed.');
}

export async function deleteLogin(staffId, userId) {
  const user = await requireAction('staff');
  if (staffId === user.staff_id) back(`/staff/team/${staffId}`, 'You cannot delete your own login.', 'err');
  // DELETE: remove login
  await execute('DELETE FROM app_user WHERE user_id = $1', [userId]);
  back(`/staff/team/${staffId}`, 'Login removed.');
}

/* ------------------------------ WAGES ----------------------------- */
export async function runWages(formData) {
  await requireAction('payroll');
  // CREATE: Thursday wage run for all active staff (stored procedure)
  const { result, err } = await attempt(() => execute(
    'CALL sp_generate_weekly_payroll($1, NULL)', [field(formData, 'period_end')]));
  if (err) back('/staff/payroll', err, 'err');
  const n = result.p_created;
  back('/staff/payroll', n ? `Wage run done: ${n} payment(s) recorded.` : 'Everyone is already paid for that week.', n ? 'ok' : 'err');
}

export async function createPayroll(formData) {
  await requireAction('payroll');
  // CREATE: single wage payment (blank amount = weekly wage, filled in by trigger)
  const { err } = await attempt(() => execute(
    `INSERT INTO payroll (staff_id, pay_period_start, pay_period_end, amount, notes)
     VALUES ($1, $2, $3, NULLIF($4, '')::numeric, NULLIF($5, ''))`,
    [field(formData, 'staff_id'), field(formData, 'pay_period_start'), field(formData, 'pay_period_end'),
     field(formData, 'amount'), field(formData, 'notes')]));
  res('/staff/payroll', err, 'Wage payment recorded.');
}

export async function deletePayroll(id) {
  await requireAction('payroll');
  // DELETE: remove a wrongly entered wage payment
  await execute('DELETE FROM payroll WHERE payroll_id = $1', [id]);
  back('/staff/payroll', 'Wage payment deleted.');
}
