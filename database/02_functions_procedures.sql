-- =====================================================================
-- 02_functions_procedures.sql : stored functions and procedures
-- =====================================================================
SET search_path = al_saef, public, extensions;

-- ---------------------------------------------------------------------
-- fn_order_total : bill amount of one order (sum of its lines)
-- ---------------------------------------------------------------------
CREATE OR REPLACE FUNCTION fn_order_total(p_order_id BIGINT)
RETURNS NUMERIC LANGUAGE sql STABLE AS $$
    SELECT COALESCE(SUM(quantity * unit_price_at_order), 0)
    FROM   al_saef.order_item
    WHERE  order_id = p_order_id;
$$;

-- ---------------------------------------------------------------------
-- fn_order_paid : amount already paid against an order
-- ---------------------------------------------------------------------
CREATE OR REPLACE FUNCTION fn_order_paid(p_order_id BIGINT)
RETURNS NUMERIC LANGUAGE sql STABLE AS $$
    SELECT COALESCE(SUM(amount), 0)
    FROM   al_saef.payment
    WHERE  order_id = p_order_id;
$$;

-- ---------------------------------------------------------------------
-- sp_place_order : creates an order + all its lines in ONE transaction.
--   p_items is a JSON array: [{"menu_item_id": 3, "quantity": 2}, ...]
--   Customer is optional: phone given -> find or create by phone,
--   only name given -> new customer, nothing given -> walk-in (NULL).
-- Usage: CALL al_saef.sp_place_order('dine_in','family_area','[...]',
--                                    'Ali','0300 1111111', 4, 'no chilli', NULL);
-- ---------------------------------------------------------------------
CREATE OR REPLACE PROCEDURE sp_place_order(
    p_order_type     VARCHAR,
    p_seating_area   VARCHAR,
    p_items          JSONB,
    p_customer_name  VARCHAR DEFAULT NULL,
    p_customer_phone VARCHAR DEFAULT NULL,
    p_taken_by       BIGINT  DEFAULT NULL,
    p_notes          VARCHAR DEFAULT NULL,
    INOUT p_order_id BIGINT  DEFAULT NULL)
LANGUAGE plpgsql AS $$
DECLARE
    v_customer_id BIGINT;
    v_name  VARCHAR := NULLIF(btrim(p_customer_name), '');
    v_phone VARCHAR := NULLIF(btrim(p_customer_phone), '');
BEGIN
    IF p_items IS NULL OR jsonb_typeof(p_items) <> 'array' OR jsonb_array_length(p_items) = 0 THEN
        RAISE EXCEPTION 'An order must contain at least one menu item';
    END IF;

    -- optional customer
    IF v_phone IS NOT NULL THEN
        INSERT INTO al_saef.customer (name, phone)
        VALUES (COALESCE(v_name, 'Guest'), v_phone)
        ON CONFLICT (phone) DO UPDATE
            SET name = COALESCE(v_name, al_saef.customer.name)
        RETURNING customer_id INTO v_customer_id;
    ELSIF v_name IS NOT NULL THEN
        INSERT INTO al_saef.customer (name) VALUES (v_name)
        RETURNING customer_id INTO v_customer_id;
    END IF;

    -- order header
    INSERT INTO al_saef.restaurant_order (customer_id, taken_by, order_type, seating_area, notes)
    VALUES (v_customer_id, p_taken_by, p_order_type,
            CASE WHEN p_order_type = 'foodpanda' THEN NULL ELSE p_seating_area END,
            NULLIF(btrim(p_notes), ''))
    RETURNING order_id INTO p_order_id;

    -- order lines (duplicates in the cart are merged; price is filled by trigger)
    INSERT INTO al_saef.order_item (order_id, menu_item_id, quantity)
    SELECT p_order_id, x.menu_item_id, SUM(x.quantity)
    FROM   jsonb_to_recordset(p_items) AS x(menu_item_id BIGINT, quantity INT)
    GROUP  BY x.menu_item_id;
END;
$$;

-- ---------------------------------------------------------------------
-- sp_add_order_item : add a dish to an open order (or increase its qty)
-- ---------------------------------------------------------------------
CREATE OR REPLACE PROCEDURE sp_add_order_item(
    p_order_id BIGINT, p_menu_item_id BIGINT, p_quantity INT)
LANGUAGE plpgsql AS $$
BEGIN
    INSERT INTO al_saef.order_item (order_id, menu_item_id, quantity)
    VALUES (p_order_id, p_menu_item_id, p_quantity)
    ON CONFLICT (order_id, menu_item_id)
    DO UPDATE SET quantity = al_saef.order_item.quantity + EXCLUDED.quantity;
END;
$$;

-- ---------------------------------------------------------------------
-- sp_update_order_status : move an order through its life-cycle.
-- Allowed transitions are enforced by trigger trg_order_status_rules.
-- ---------------------------------------------------------------------
CREATE OR REPLACE PROCEDURE sp_update_order_status(p_order_id BIGINT, p_new_status VARCHAR)
LANGUAGE plpgsql AS $$
BEGIN
    UPDATE al_saef.restaurant_order
    SET    status = p_new_status
    WHERE  order_id = p_order_id;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Order #% does not exist', p_order_id;
    END IF;
END;
$$;

-- ---------------------------------------------------------------------
-- sp_record_payment : record a cash/online payment against an order.
-- Over-payment and paying cancelled orders are blocked by trigger;
-- a fully paid "ready" order is closed automatically by trigger.
-- ---------------------------------------------------------------------
CREATE OR REPLACE PROCEDURE sp_record_payment(
    p_order_id   BIGINT,
    p_amount     NUMERIC,
    p_method     VARCHAR,
    p_reference  VARCHAR DEFAULT NULL,
    INOUT p_payment_id BIGINT DEFAULT NULL)
LANGUAGE plpgsql AS $$
BEGIN
    INSERT INTO al_saef.payment (order_id, amount, method, reference)
    VALUES (p_order_id, p_amount, lower(p_method), NULLIF(btrim(p_reference), ''))
    RETURNING payment_id INTO p_payment_id;
END;
$$;

-- ---------------------------------------------------------------------
-- sp_generate_weekly_payroll : Thursday wage run.
-- Creates one payroll row for every ACTIVE staff member with a weekly
-- wage, for the 7-day period ending on p_period_end (must be Thursday).
-- Staff already paid for that week are skipped. Returns rows created.
-- ---------------------------------------------------------------------
CREATE OR REPLACE PROCEDURE sp_generate_weekly_payroll(
    p_period_end DATE,
    INOUT p_created INT DEFAULT NULL)
LANGUAGE plpgsql AS $$
BEGIN
    IF EXTRACT(ISODOW FROM p_period_end) <> 4 THEN
        RAISE EXCEPTION 'Wages are paid on Thursday; % is a %',
            p_period_end, trim(to_char(p_period_end, 'Day'));
    END IF;

    INSERT INTO al_saef.payroll (staff_id, pay_period_start, pay_period_end, amount, notes)
    SELECT s.staff_id, p_period_end - 6, p_period_end, s.weekly_wage, 'Weekly wage run'
    FROM   al_saef.staff s
    WHERE  s.employment_status = 'active'
      AND  s.weekly_wage > 0
    ON CONFLICT (staff_id, pay_period_start) DO NOTHING;

    GET DIAGNOSTICS p_created = ROW_COUNT;
END;
$$;

-- ---------------------------------------------------------------------
-- fn_sales_report : one row per day in [p_from, p_to] (Karachi time)
-- ---------------------------------------------------------------------
CREATE OR REPLACE FUNCTION fn_sales_report(p_from DATE, p_to DATE)
RETURNS TABLE (sale_date DATE, orders BIGINT, dine_in BIGINT, foodpanda BIGINT,
               cancelled BIGINT, revenue NUMERIC, cash_received NUMERIC, online_received NUMERIC)
LANGUAGE sql STABLE AS $$
    WITH days AS (
        SELECT d::date AS sale_date FROM generate_series(p_from, p_to, interval '1 day') d
    ),
    o AS (
        SELECT (ro.order_time AT TIME ZONE 'Asia/Karachi')::date AS sale_date,
               ro.order_type, ro.status,
               al_saef.fn_order_total(ro.order_id) AS total
        FROM   al_saef.restaurant_order ro
        WHERE  (ro.order_time AT TIME ZONE 'Asia/Karachi')::date BETWEEN p_from AND p_to
    ),
    p AS (
        SELECT (paid_at AT TIME ZONE 'Asia/Karachi')::date AS sale_date, method, amount
        FROM   al_saef.payment
        WHERE  (paid_at AT TIME ZONE 'Asia/Karachi')::date BETWEEN p_from AND p_to
    )
    SELECT d.sale_date,
           (SELECT COUNT(*) FROM o WHERE o.sale_date = d.sale_date AND o.status <> 'cancelled'),
           (SELECT COUNT(*) FROM o WHERE o.sale_date = d.sale_date AND o.status <> 'cancelled' AND o.order_type = 'dine_in'),
           (SELECT COUNT(*) FROM o WHERE o.sale_date = d.sale_date AND o.status <> 'cancelled' AND o.order_type = 'foodpanda'),
           (SELECT COUNT(*) FROM o WHERE o.sale_date = d.sale_date AND o.status = 'cancelled'),
           (SELECT COALESCE(SUM(total), 0) FROM o WHERE o.sale_date = d.sale_date AND o.status <> 'cancelled'),
           (SELECT COALESCE(SUM(amount), 0) FROM p WHERE p.sale_date = d.sale_date AND p.method = 'cash'),
           (SELECT COALESCE(SUM(amount), 0) FROM p WHERE p.sale_date = d.sale_date AND p.method = 'online')
    FROM days d
    ORDER BY d.sale_date;
$$;

-- ---------------------------------------------------------------------
-- Authentication (SECURITY DEFINER: the application role can call these
-- but can never read password hashes directly).
-- ---------------------------------------------------------------------
CREATE OR REPLACE FUNCTION fn_authenticate(p_username VARCHAR, p_password VARCHAR)
RETURNS TABLE (user_id BIGINT, staff_id BIGINT, staff_name VARCHAR, access_level VARCHAR)
LANGUAGE plpgsql SECURITY DEFINER
SET search_path = al_saef, extensions, public AS $$
#variable_conflict use_column
BEGIN
    RETURN QUERY
    WITH ok AS (
        UPDATE al_saef.app_user u
        SET    last_login = now()
        FROM   al_saef.staff s
        WHERE  s.staff_id = u.staff_id
          AND  u.username = lower(btrim(p_username))
          AND  u.is_active
          AND  s.employment_status = 'active'
          AND  u.password_hash = crypt(p_password, u.password_hash)
        RETURNING u.user_id, u.staff_id, s.name, u.access_level
    )
    SELECT ok.user_id, ok.staff_id, ok.name, ok.access_level FROM ok;
END;
$$;

CREATE OR REPLACE PROCEDURE sp_create_app_user(
    p_staff_id BIGINT, p_username VARCHAR, p_password VARCHAR, p_access_level VARCHAR)
LANGUAGE plpgsql SECURITY DEFINER
SET search_path = al_saef, extensions, public AS $$
BEGIN
    IF length(p_password) < 6 THEN
        RAISE EXCEPTION 'Password must be at least 6 characters';
    END IF;
    INSERT INTO al_saef.app_user (staff_id, username, password_hash, access_level)
    VALUES (p_staff_id, lower(btrim(p_username)), crypt(p_password, gen_salt('bf')), p_access_level);
END;
$$;

CREATE OR REPLACE PROCEDURE sp_set_password(p_user_id BIGINT, p_password VARCHAR)
LANGUAGE plpgsql SECURITY DEFINER
SET search_path = al_saef, extensions, public AS $$
BEGIN
    IF length(p_password) < 6 THEN
        RAISE EXCEPTION 'Password must be at least 6 characters';
    END IF;
    UPDATE al_saef.app_user
    SET    password_hash = crypt(p_password, gen_salt('bf'))
    WHERE  user_id = p_user_id;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'User #% does not exist', p_user_id;
    END IF;
END;
$$;

REVOKE ALL ON FUNCTION  fn_authenticate(VARCHAR, VARCHAR)                       FROM PUBLIC;
REVOKE ALL ON PROCEDURE sp_create_app_user(BIGINT, VARCHAR, VARCHAR, VARCHAR)   FROM PUBLIC;
REVOKE ALL ON PROCEDURE sp_set_password(BIGINT, VARCHAR)                        FROM PUBLIC;
