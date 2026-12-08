# Al-Saef Hotel — Restaurant Management System

**CS 341 Database Systems · Fall 2026**
Akash Alam (31682) · Muhammad Alam (30592) · Mubeen Udin (30909)

An OLTP web application for Al-Saef Hotel, an Afghan restaurant near the bus terminal. It replaces
the handwritten counter register: menu, dine-in and Foodpanda orders, kitchen tickets, cash/online
payments, customers, staff, weekly Thursday wages and sales reports.

## Stack

| Layer | Technology |
|---|---|
| Database | PostgreSQL 17 on Supabase, schema `al_saef` |
| Web framework | Next.js 16 (React 19, App Router), hosted on Vercel |
| DB driver | `pg` (node-postgres) with a connection pool — plain SQL, no ORM |
| Server logic | React Server Components (reads) + Server Actions (writes) |

### How the app connects to PostgreSQL
`lib/db.js` creates one `pg.Pool` from the `DATABASE_URL` environment variable. On Vercel this is
Supabase's **transaction pooler** (port 6543), which suits serverless functions. The app logs in as a
least-privilege role `al_saif_app` that can use the restaurant tables, views and procedures but can
never read password hashes. All queries are parameterised (`$1, $2 …`), so user input cannot inject SQL.

- **Pages** (`app/**/page.js`) run `SELECT` queries on the server and render HTML.
- **Server Actions** (`app/staff/actions/*.js`) run `INSERT / UPDATE / DELETE / CALL` when a form is submitted.
- Business rules live **inside PostgreSQL** (triggers and procedures). When a rule is broken, the
  trigger's `RAISE EXCEPTION` message is shown to the user as a red banner.

## Run locally

```powershell
npm install
copy .env.example .env.local   # then fill in DATABASE_URL and SECRET_KEY
npm run dev                    # http://localhost:3000
```

On Windows PCs with *Smart App Control* (which blocks Next.js's native compiler) use the
WebAssembly fallback instead: `npm run dev:safe`.

### Demo logins

| Role | Username | Password | Can use |
|---|---|---|---|
| Owner | `ismail` | `owner123` | everything, incl. staff, wages, reports and corrections |
| Cashier | `farhan` | `cashier123` | dashboard, POS, orders, payments, menu availability, customers |
| Waiter | `sher` | `waiter123` | POS, orders, kitchen |
| Kitchen | `gulagha` | `kitchen123` | kitchen screen |

## Database

| File | Contents |
|---|---|
| `database/al_saef_restaurant_full.sql` | **Complete script** — run once on an empty database |
| `database/01_schema.sql` | 8 tables, keys, CHECK/UNIQUE constraints, indexes |
| `database/02_functions_procedures.sql` | stored procedures and functions |
| `database/03_triggers.sql` | triggers enforcing the business rules |
| `database/04_views.sql` | reporting views |
| `database/05_seed_data.sql` | sample data (14 days of orders) |
| `database/06_app_role.sql` | least-privilege login role for the app |
| `database/reset_demo_data.sql` | wipe and reload sample data (run before a demo) |

**Tables:** `customer`, `menu_item`, `staff`, `app_user`, `restaurant_order`, `order_item`, `payment`, `payroll`.

**Stored procedures / functions**

| Name | Purpose |
|---|---|
| `sp_place_order` | Creates (or finds by phone) the customer, the order header and all its lines in one transaction |
| `sp_add_order_item` | Adds a dish to an open order, or increases its quantity (upsert) |
| `sp_update_order_status` | Moves an order through placed → preparing → ready → completed / cancelled |
| `sp_record_payment` | Records a cash or online payment |
| `sp_generate_weekly_payroll` | Thursday wage run for all active staff (rejects other days, skips already-paid) |
| `sp_create_app_user`, `sp_set_password` | Create a login / reset a password (bcrypt via pgcrypto) |
| `fn_authenticate` | Checks username + password inside the database |
| `fn_order_total`, `fn_order_paid` | Bill amount / amount paid for one order |
| `fn_sales_report` | One row per day: orders, dine-in, Foodpanda, cancelled, revenue, cash, online |

**Triggers**

| Trigger | Rule enforced |
|---|---|
| `trg_order_item_rules` | Lines change only while an order is placed/preparing; dish must be available; current price is copied into `unit_price_at_order` |
| `trg_order_item_delete_rules` | Lines of ready/completed/cancelled orders cannot be removed |
| `trg_bill_not_below_paid` | Editing an order can never make the bill smaller than what was already paid |
| `trg_order_requires_items` / `trg_order_keeps_items` | **Deferred** constraint triggers: every order keeps at least one line (checked at COMMIT) |
| `trg_order_status_rules` | Only valid status changes; *completed* needs full payment; *cancelled* needs no payments |
| `trg_payment_rules` | No payments on cancelled orders; no over-payment |
| `trg_payment_autocomplete` | A *ready* order closes automatically once fully paid |
| `trg_payment_immutable` | Payments are never edited; deletable only (owner correction) while the order is open |
| `trg_payroll_rules` | Only active staff are paid; amount defaults to weekly wage; no overlapping pay periods |
| `trg_staff_deactivate_login` | Setting a worker inactive switches off their login |

**Views:** `v_order_summary`, `v_order_lines`, `v_kitchen_queue`, `v_daily_sales`, `v_menu_popularity`, `v_staff_payroll_summary`.

## Screens

| URL | Screen | Who | Code |
|---|---|---|---|
| `/` | Home: most-ordered dishes, hours | public | `app/(public)/page.js` |
| `/menu` | Menu by category with availability | public | `app/(public)/menu/page.js` |
| `/track` | Order status by order number | public | `app/(public)/track/page.js` |
| `/staff/login` | Staff sign-in | staff | `app/staff/login/page.js` |
| `/staff/dashboard` | Today's sales, cash vs online, 7-day chart, open orders | owner, cashier | `app/staff/(portal)/dashboard/page.js` |
| `/staff/pos` | New order (point of sale) | owner, cashier, waiter | `app/staff/(portal)/pos/page.js` |
| `/staff/orders` | Order list with filters / search | owner, cashier, waiter | `app/staff/(portal)/orders/page.js` |
| `/staff/orders/[id]` | Order detail: items, status, payments | owner, cashier, waiter | `app/staff/(portal)/orders/[id]/page.js` |
| `/staff/receipt/[id]` | Printable bill | owner, cashier, waiter | `app/staff/receipt/[id]/page.js` |
| `/staff/kitchen` | Kitchen ticket board | all staff | `app/staff/(portal)/kitchen/page.js` |
| `/staff/menu` | Menu management | owner (cashier: availability) | `app/staff/(portal)/menu/page.js` |
| `/staff/customers` | Customers and order history | owner, cashier | `app/staff/(portal)/customers/…` |
| `/staff/team` | Staff records and logins | owner | `app/staff/(portal)/team/…` |
| `/staff/payroll` | Weekly wages | owner | `app/staff/(portal)/payroll/page.js` |
| `/staff/reports` | Sales reports | owner | `app/staff/(portal)/reports/page.js` |

Every SQL statement sits next to a comment that says what it does and which CRUD operation it is:
reads in the page files, writes in `app/staff/actions/orders.js` and `app/staff/actions/records.js`.
