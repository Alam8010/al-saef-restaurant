// Database access layer (server only).
// Uses node-postgres (pg) with a small connection pool and PLAIN SQL.
// Every helper runs one statement = one transaction and returns plain objects.
import 'server-only';
import pg from 'pg';
import { connection } from 'next/server';

// Type parsers: BIGINT/COUNT -> Number, NUMERIC -> Number, DATE -> 'YYYY-MM-DD' string
pg.types.setTypeParser(20, (v) => parseInt(v, 10));
pg.types.setTypeParser(1700, (v) => parseFloat(v));
pg.types.setTypeParser(1082, (v) => v);

function makePool() {
  const url = new URL(process.env.DATABASE_URL);
  const wantsSsl = url.searchParams.has('sslmode') && url.searchParams.get('sslmode') !== 'disable';
  url.searchParams.delete('sslmode');
  return new pg.Pool({
    connectionString: url.toString(),
    // Supabase pooler: encrypted connection (certificate chain not in Node's default store)
    ssl: wantsSsl ? { rejectUnauthorized: false } : undefined,
    max: Number(process.env.DB_POOL_SIZE || 3),
    idleTimeoutMillis: 10_000,
    connectionTimeoutMillis: 10_000,
    // a local PostgreSQL install has no role-level settings, so pass them here
    // (the Supabase pooler role already has search_path and timezone set)
    options: url.hostname.endsWith('pooler.supabase.com') ? undefined : '-c search_path=al_saef,public -c timezone=Asia/Karachi',
  });
}

// keep one pool per server instance (also survives hot reload in dev)
const globalForPool = globalThis;
const pool = globalForPool.__alSaefPool ?? (globalForPool.__alSaefPool = makePool());

export class DBError extends Error {}

const UNIQUE = {
  customer_phone_unique: 'A customer with this phone number already exists.',
  menu_item_name_unique: 'A menu item with this name already exists.',
  app_user_username_unique: 'That username is already taken.',
  app_user_staff_unique: 'This staff member already has a login.',
  payroll_one_per_period: 'This staff member is already paid for that week.',
};
const CHECK = {
  customer_phone_format: 'Phone number should contain 7-20 digits.',
  staff_phone_format: 'Phone number should contain 7-20 digits.',
  payment_online_reference: 'Online payments need a transaction reference.',
  order_seating_by_type: 'Dine-in orders need a seating area.',
  app_user_username_format: "Username: 3-40 lowercase letters, digits, '.' or '_'.",
  menu_item_price_positive: 'Price must be greater than zero.',
  order_item_quantity_range: 'Quantity must be between 1 and 100.',
  payroll_period_max_week: 'A pay period can be at most one week.',
  payroll_period_valid: 'Pay period end must be after its start.',
  customer_name_not_blank: 'Name cannot be empty.',
  staff_name_not_blank: 'Name cannot be empty.',
  menu_item_name_not_blank: 'Name cannot be empty.',
};

// Turn PostgreSQL errors (constraints, trigger RAISE EXCEPTION) into readable text
function friendly(err) {
  switch (err.code) {
    case '23505': return UNIQUE[err.constraint] || 'This record already exists.';
    case '23503': return 'This record is still used elsewhere (for example in orders or payroll) and cannot be deleted.';
    case '23514': return CHECK[err.constraint] || `Invalid value (${err.constraint}).`;
    case '23502': return `Missing required field: ${err.column}.`;
    case '22P02': return 'One of the values has the wrong format.';
    case '22007': case '22008': return 'Please enter a valid date.';
    default: return err.message;
  }
}

async function run(sql, params) {
  await connection(); // always read live data, never at build time
  try {
    return await pool.query(sql, params);
  } catch (err) {
    if (err && err.code) throw new DBError(friendly(err));
    throw err;
  }
}

/** SELECT -> array of row objects */
export async function query(sql, params = []) {
  return (await run(sql, params)).rows;
}

/** SELECT -> first row or null */
export async function queryOne(sql, params = []) {
  return (await run(sql, params)).rows[0] ?? null;
}

/** INSERT / UPDATE / DELETE / CALL -> first returned row (RETURNING / INOUT) or the row count */
export async function execute(sql, params = []) {
  const res = await run(sql, params);
  return res.rows && res.rows.length ? res.rows[0] : res.rowCount;
}
