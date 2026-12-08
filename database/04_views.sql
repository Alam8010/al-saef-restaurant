-- =====================================================================
-- 04_views.sql : reporting / screen views
-- =====================================================================
SET search_path = al_saef, public, extensions;

-- V1. One row per order with customer, waiter, bill, paid and balance
CREATE OR REPLACE VIEW v_order_summary AS
SELECT o.order_id,
       o.order_time,
       o.order_type,
       o.seating_area,
       o.status,
       o.notes,
       o.customer_id,
       c.name                                   AS customer_name,
       c.phone                                  AS customer_phone,
       o.taken_by,
       s.name                                   AS taken_by_name,
       COALESCE(li.item_count, 0)               AS item_count,
       COALESCE(li.total, 0)                    AS total,
       COALESCE(pm.paid, 0)                     AS paid,
       COALESCE(li.total, 0) - COALESCE(pm.paid, 0) AS balance,
       CASE WHEN COALESCE(pm.paid, 0) = 0             THEN 'unpaid'
            WHEN COALESCE(pm.paid, 0) >= li.total     THEN 'paid'
            ELSE 'partial' END                  AS payment_status
FROM   restaurant_order o
LEFT   JOIN customer c ON c.customer_id = o.customer_id
LEFT   JOIN staff    s ON s.staff_id    = o.taken_by
LEFT   JOIN (SELECT order_id, SUM(quantity) AS item_count,
                    SUM(quantity * unit_price_at_order) AS total
             FROM order_item GROUP BY order_id) li ON li.order_id = o.order_id
LEFT   JOIN (SELECT order_id, SUM(amount) AS paid
             FROM payment GROUP BY order_id) pm ON pm.order_id = o.order_id;

-- V2. Order lines with dish names and line totals
CREATE OR REPLACE VIEW v_order_lines AS
SELECT oi.order_item_id,
       oi.order_id,
       oi.menu_item_id,
       m.name      AS item_name,
       m.category,
       oi.quantity,
       oi.unit_price_at_order,
       oi.quantity * oi.unit_price_at_order AS line_total
FROM   order_item oi
JOIN   menu_item  m ON m.menu_item_id = oi.menu_item_id;

-- V3. Kitchen screen: open orders, oldest first
CREATE OR REPLACE VIEW v_kitchen_queue AS
SELECT o.order_id,
       o.order_time,
       o.order_type,
       o.seating_area,
       o.status,
       o.notes,
       ROUND(EXTRACT(EPOCH FROM (now() - o.order_time)) / 60)::INT AS minutes_waiting,
       string_agg(oi.quantity || ' × ' || m.name, E'\n' ORDER BY m.category, m.name) AS items
FROM   restaurant_order o
JOIN   order_item oi ON oi.order_id = o.order_id
JOIN   menu_item  m  ON m.menu_item_id = oi.menu_item_id
WHERE  o.status IN ('placed', 'preparing', 'ready')
GROUP  BY o.order_id;

-- V4. Daily sales (Karachi business date), cancelled orders excluded
CREATE OR REPLACE VIEW v_daily_sales AS
SELECT (order_time AT TIME ZONE 'Asia/Karachi')::date AS sale_date,
       COUNT(*)                                       AS orders,
       COUNT(*) FILTER (WHERE order_type = 'dine_in')   AS dine_in_orders,
       COUNT(*) FILTER (WHERE order_type = 'foodpanda') AS foodpanda_orders,
       SUM(total)                                     AS revenue,
       ROUND(AVG(total), 0)                           AS avg_order_value
FROM   v_order_summary
WHERE  status <> 'cancelled'
GROUP  BY 1;

-- V5. Dish popularity (includes dishes never ordered)
CREATE OR REPLACE VIEW v_menu_popularity AS
SELECT m.menu_item_id,
       m.name,
       m.category,
       m.current_price,
       m.availability,
       COALESCE(SUM(oi.quantity) FILTER (WHERE o.status <> 'cancelled'), 0)                         AS qty_sold,
       COALESCE(SUM(oi.quantity * oi.unit_price_at_order) FILTER (WHERE o.status <> 'cancelled'), 0) AS revenue
FROM   menu_item m
LEFT   JOIN order_item       oi ON oi.menu_item_id = m.menu_item_id
LEFT   JOIN restaurant_order o  ON o.order_id = oi.order_id
GROUP  BY m.menu_item_id;

-- V6. Wage totals per staff member
CREATE OR REPLACE VIEW v_staff_payroll_summary AS
SELECT s.staff_id,
       s.name,
       s.role,
       s.weekly_wage,
       s.employment_status,
       COUNT(p.payroll_id)          AS payments,
       COALESCE(SUM(p.amount), 0)   AS total_paid,
       MAX(p.pay_period_end)        AS last_paid_period
FROM   staff s
LEFT   JOIN payroll p ON p.staff_id = s.staff_id
GROUP  BY s.staff_id;

-- ---------------------------------------------------------------------
-- Hardening: pin search_path on every (non-SECURITY DEFINER) routine so
-- they cannot be hijacked by objects in another schema.
-- ---------------------------------------------------------------------
DO $$
DECLARE r RECORD;
BEGIN
    FOR r IN SELECT p.oid::regprocedure AS sig, p.prokind
             FROM   pg_proc p JOIN pg_namespace n ON n.oid = p.pronamespace
             WHERE  n.nspname = 'al_saef' AND NOT p.prosecdef
    LOOP
        EXECUTE format('ALTER %s %s SET search_path = al_saef, public',
                       CASE WHEN r.prokind = 'p' THEN 'PROCEDURE' ELSE 'FUNCTION' END, r.sig);
    END LOOP;
END;
$$;
