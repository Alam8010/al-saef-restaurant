-- =====================================================================
-- AL-SAEF HOTEL RESTAURANT MANAGEMENT SYSTEM - complete database script
-- CS 341 Database Systems, Fall 2026
-- Akash Alam (31682), Muhammad Alam (30592), Mubeen Udin (30909)
--
-- Run this whole file once on an empty PostgreSQL 14+ database
-- (pgAdmin Query Tool, psql, or the Supabase SQL editor).
-- Sections: 1 schema  2 functions & procedures  3 triggers  4 views
--           5 sample data   (the app login role is in 06_app_role.sql)
-- =====================================================================
BEGIN;


-- =====================================================================
-- Al-Saef Hotel Restaurant Management System
-- 01_schema.sql  :  schema, tables, constraints, indexes
-- Target: PostgreSQL 14+ (tested on Supabase Postgres 17)
-- All objects live in their own schema "al_saef".
-- =====================================================================

CREATE EXTENSION IF NOT EXISTS pgcrypto;          -- crypt()/gen_salt() for password hashing

CREATE SCHEMA IF NOT EXISTS al_saef;
SET search_path = al_saef, public, extensions;

-- ---------------------------------------------------------------------
-- 1. CUSTOMER  (optional contact details; walk-ins may have none)
-- ---------------------------------------------------------------------
CREATE TABLE customer (
    customer_id  BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    name         VARCHAR(150) NOT NULL,
    phone        VARCHAR(30),
    created_at   TIMESTAMPTZ  NOT NULL DEFAULT now(),
    CONSTRAINT customer_name_not_blank  CHECK (length(btrim(name)) > 0),
    CONSTRAINT customer_phone_format    CHECK (phone IS NULL OR phone ~ '^\+?[0-9 -]{7,20}$'),
    CONSTRAINT customer_phone_unique    UNIQUE (phone)
);

-- ---------------------------------------------------------------------
-- 2. MENU_ITEM  (food & drink catalogue)
-- ---------------------------------------------------------------------
CREATE TABLE menu_item (
    menu_item_id  BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    name          VARCHAR(150)  NOT NULL,
    category      VARCHAR(60)   NOT NULL,
    description   VARCHAR(300),
    current_price NUMERIC(10,2) NOT NULL,
    availability  BOOLEAN       NOT NULL DEFAULT TRUE,
    created_at    TIMESTAMPTZ   NOT NULL DEFAULT now(),
    CONSTRAINT menu_item_name_unique     UNIQUE (name),
    CONSTRAINT menu_item_name_not_blank  CHECK (length(btrim(name)) > 0),
    CONSTRAINT menu_item_category_valid  CHECK (category IN
        ('Pulao & Rice','Karahi & Rosh','BBQ & Grill','Starters','Bread','Desserts','Drinks')),
    CONSTRAINT menu_item_price_positive  CHECK (current_price > 0)
);

-- ---------------------------------------------------------------------
-- 3. STAFF  (owner and workers)
-- ---------------------------------------------------------------------
CREATE TABLE staff (
    staff_id          BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    name              VARCHAR(150)  NOT NULL,
    role              VARCHAR(30)   NOT NULL,
    phone             VARCHAR(30),
    weekly_wage       NUMERIC(10,2) NOT NULL DEFAULT 0,
    employment_status VARCHAR(10)   NOT NULL DEFAULT 'active',
    hired_on          DATE          NOT NULL DEFAULT CURRENT_DATE,
    CONSTRAINT staff_name_not_blank   CHECK (length(btrim(name)) > 0),
    CONSTRAINT staff_role_valid       CHECK (role IN ('owner','cashier','waiter','cook','grill_worker','helper')),
    CONSTRAINT staff_status_valid     CHECK (employment_status IN ('active','inactive')),
    CONSTRAINT staff_wage_nonnegative CHECK (weekly_wage >= 0),
    CONSTRAINT staff_phone_format     CHECK (phone IS NULL OR phone ~ '^\+?[0-9 -]{7,20}$')
);

-- ---------------------------------------------------------------------
-- 4. APP_USER  (login account for a staff member, 1:1 with STAFF)
-- ---------------------------------------------------------------------
CREATE TABLE app_user (
    user_id       BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    staff_id      BIGINT       NOT NULL,
    username      VARCHAR(40)  NOT NULL,
    password_hash TEXT         NOT NULL,
    access_level  VARCHAR(10)  NOT NULL,
    is_active     BOOLEAN      NOT NULL DEFAULT TRUE,
    last_login    TIMESTAMPTZ,
    CONSTRAINT app_user_staff_fk     FOREIGN KEY (staff_id) REFERENCES staff (staff_id)
                                     ON UPDATE CASCADE ON DELETE CASCADE,
    CONSTRAINT app_user_staff_unique UNIQUE (staff_id),
    CONSTRAINT app_user_username_unique UNIQUE (username),
    CONSTRAINT app_user_username_format CHECK (username ~ '^[a-z0-9_.]{3,40}$'),
    CONSTRAINT app_user_access_valid CHECK (access_level IN ('owner','cashier','waiter','kitchen'))
);

-- ---------------------------------------------------------------------
-- 5. RESTAURANT_ORDER  (order header: dine-in or Foodpanda)
-- ---------------------------------------------------------------------
CREATE TABLE restaurant_order (
    order_id      BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    customer_id   BIGINT,
    taken_by      BIGINT,
    order_time    TIMESTAMPTZ NOT NULL DEFAULT now(),
    order_type    VARCHAR(10) NOT NULL,
    seating_area  VARCHAR(20),
    status        VARCHAR(10) NOT NULL DEFAULT 'placed',
    notes         VARCHAR(300),
    CONSTRAINT order_customer_fk FOREIGN KEY (customer_id) REFERENCES customer (customer_id)
                                 ON UPDATE CASCADE ON DELETE SET NULL,
    CONSTRAINT order_staff_fk    FOREIGN KEY (taken_by) REFERENCES staff (staff_id)
                                 ON UPDATE CASCADE ON DELETE SET NULL,
    CONSTRAINT order_type_valid   CHECK (order_type IN ('dine_in','foodpanda')),
    CONSTRAINT order_status_valid CHECK (status IN ('placed','preparing','ready','completed','cancelled')),
    CONSTRAINT order_seating_valid CHECK (seating_area IS NULL OR seating_area IN
        ('family_area','main_hall','floor_seating','rooftop')),
    -- dine-in orders sit somewhere; Foodpanda orders never have a seating area
    CONSTRAINT order_seating_by_type CHECK (
        (order_type = 'dine_in'   AND seating_area IS NOT NULL) OR
        (order_type = 'foodpanda' AND seating_area IS NULL))
);

-- ---------------------------------------------------------------------
-- 6. ORDER_ITEM  (order lines; price frozen at time of order)
-- ---------------------------------------------------------------------
CREATE TABLE order_item (
    order_item_id       BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    order_id            BIGINT        NOT NULL,
    menu_item_id        BIGINT        NOT NULL,
    quantity            INTEGER       NOT NULL,
    unit_price_at_order NUMERIC(10,2) NOT NULL,
    CONSTRAINT order_item_order_fk FOREIGN KEY (order_id) REFERENCES restaurant_order (order_id)
                                   ON UPDATE CASCADE ON DELETE CASCADE,
    CONSTRAINT order_item_menu_fk  FOREIGN KEY (menu_item_id) REFERENCES menu_item (menu_item_id)
                                   ON UPDATE CASCADE ON DELETE RESTRICT,
    CONSTRAINT order_item_one_line_per_dish UNIQUE (order_id, menu_item_id),
    CONSTRAINT order_item_quantity_range CHECK (quantity BETWEEN 1 AND 100),
    CONSTRAINT order_item_price_nonneg   CHECK (unit_price_at_order >= 0)
);

-- ---------------------------------------------------------------------
-- 7. PAYMENT  (cash or online; an order may be paid in parts)
-- ---------------------------------------------------------------------
CREATE TABLE payment (
    payment_id  BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    order_id    BIGINT        NOT NULL,
    amount      NUMERIC(10,2) NOT NULL,
    method      VARCHAR(10)   NOT NULL,
    reference   VARCHAR(60),
    paid_at     TIMESTAMPTZ   NOT NULL DEFAULT now(),
    CONSTRAINT payment_order_fk FOREIGN KEY (order_id) REFERENCES restaurant_order (order_id)
                                ON UPDATE CASCADE ON DELETE RESTRICT,
    CONSTRAINT payment_amount_positive CHECK (amount > 0),
    CONSTRAINT payment_method_valid    CHECK (method IN ('cash','online')),
    -- online transfers (JazzCash / Easypaisa / bank / Foodpanda) must carry a reference
    CONSTRAINT payment_online_reference CHECK (method = 'cash' OR reference IS NOT NULL)
);

-- ---------------------------------------------------------------------
-- 8. PAYROLL  (weekly wage payments, normally on Thursday)
-- ---------------------------------------------------------------------
CREATE TABLE payroll (
    payroll_id       BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    staff_id         BIGINT        NOT NULL,
    pay_period_start DATE          NOT NULL,
    pay_period_end   DATE          NOT NULL,
    amount           NUMERIC(10,2) NOT NULL,
    paid_at          TIMESTAMPTZ   NOT NULL DEFAULT now(),
    notes            VARCHAR(200),
    CONSTRAINT payroll_staff_fk FOREIGN KEY (staff_id) REFERENCES staff (staff_id)
                                ON UPDATE CASCADE ON DELETE RESTRICT,
    CONSTRAINT payroll_period_valid    CHECK (pay_period_end >= pay_period_start),
    CONSTRAINT payroll_period_max_week CHECK (pay_period_end - pay_period_start <= 6),
    CONSTRAINT payroll_amount_nonneg   CHECK (amount >= 0),
    CONSTRAINT payroll_one_per_period  UNIQUE (staff_id, pay_period_start)
);

-- ---------------------------------------------------------------------
-- Indexes on foreign keys and frequent filters
-- ---------------------------------------------------------------------
CREATE INDEX idx_order_customer     ON restaurant_order (customer_id);
CREATE INDEX idx_order_taken_by     ON restaurant_order (taken_by);
CREATE INDEX idx_order_time         ON restaurant_order (order_time);
CREATE INDEX idx_order_status       ON restaurant_order (status);
CREATE INDEX idx_order_item_order   ON order_item (order_id);
CREATE INDEX idx_order_item_menu    ON order_item (menu_item_id);
CREATE INDEX idx_payment_order      ON payment (order_id);
CREATE INDEX idx_payment_paid_at    ON payment (paid_at);
CREATE INDEX idx_payroll_staff      ON payroll (staff_id);
CREATE INDEX idx_menu_category      ON menu_item (category, availability);

COMMENT ON TABLE customer         IS 'Optional customer contact record; walk-in orders may have no customer.';
COMMENT ON TABLE menu_item        IS 'Food and drink catalogue with current price and availability.';
COMMENT ON TABLE staff            IS 'Owner and workers with role, weekly wage and employment status.';
COMMENT ON TABLE app_user         IS 'Login account (1:1) for staff who use the system; access_level drives screen permissions.';
COMMENT ON TABLE restaurant_order IS 'Order header for dine-in and Foodpanda orders.';
COMMENT ON TABLE order_item       IS 'Order lines; unit_price_at_order freezes the price charged.';
COMMENT ON TABLE payment          IS 'Cash or online payments; an order may receive several part-payments.';
COMMENT ON TABLE payroll          IS 'Weekly wage payment records per staff member.';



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



-- =====================================================================
-- 03_triggers.sql : triggers that enforce the business rules
-- =====================================================================
SET search_path = al_saef, public, extensions;

-- ---------------------------------------------------------------------
-- T1. trg_order_item_rules  (BEFORE INSERT/UPDATE on order_item)
--   * lines can only change while the order is 'placed' or 'preparing'
--   * new lines: dish must exist and be available; the CURRENT menu price
--     is copied into unit_price_at_order (price frozen at order time)
--   * a line cannot be switched to another dish
-- ---------------------------------------------------------------------
CREATE OR REPLACE FUNCTION trg_order_item_rules()
RETURNS TRIGGER LANGUAGE plpgsql AS $$
DECLARE
    v_status VARCHAR;
    v_price  NUMERIC;
    v_avail  BOOLEAN;
    v_name   VARCHAR;
BEGIN
    SELECT status INTO v_status FROM al_saef.restaurant_order WHERE order_id = NEW.order_id;
    IF v_status NOT IN ('placed', 'preparing') THEN
        RAISE EXCEPTION 'Order #% is %; its items can no longer be changed', NEW.order_id, v_status;
    END IF;

    IF TG_OP = 'INSERT' THEN
        SELECT current_price, availability, name INTO v_price, v_avail, v_name
        FROM   al_saef.menu_item WHERE menu_item_id = NEW.menu_item_id;
        IF NOT FOUND THEN
            RAISE EXCEPTION 'Menu item #% does not exist', NEW.menu_item_id;
        END IF;
        IF NOT v_avail THEN
            RAISE EXCEPTION '"%" is not available right now', v_name;
        END IF;
        IF NEW.unit_price_at_order IS NULL THEN
            NEW.unit_price_at_order := v_price;
        END IF;
    ELSIF NEW.menu_item_id <> OLD.menu_item_id OR NEW.order_id <> OLD.order_id THEN
        RAISE EXCEPTION 'An order line cannot be moved to another dish or order; remove it and add a new one';
    END IF;
    RETURN NEW;
END;
$$;

CREATE TRIGGER trg_order_item_rules
BEFORE INSERT OR UPDATE ON order_item
FOR EACH ROW EXECUTE FUNCTION trg_order_item_rules();

-- ---------------------------------------------------------------------
-- T2. trg_order_item_delete_rules  (BEFORE DELETE on order_item)
--   lines of a ready/completed/cancelled order cannot be removed
--   (cascading deletes of a whole order are allowed)
-- ---------------------------------------------------------------------
CREATE OR REPLACE FUNCTION trg_order_item_delete_rules()
RETURNS TRIGGER LANGUAGE plpgsql AS $$
DECLARE
    v_status VARCHAR;
BEGIN
    SELECT status INTO v_status FROM al_saef.restaurant_order WHERE order_id = OLD.order_id;
    IF FOUND AND v_status NOT IN ('placed', 'preparing') THEN
        RAISE EXCEPTION 'Order #% is %; its items can no longer be removed', OLD.order_id, v_status;
    END IF;
    RETURN OLD;
END;
$$;

CREATE TRIGGER trg_order_item_delete_rules
BEFORE DELETE ON order_item
FOR EACH ROW EXECUTE FUNCTION trg_order_item_delete_rules();

-- ---------------------------------------------------------------------
-- T3. trg_bill_not_below_paid  (AFTER UPDATE/DELETE on order_item)
--   reducing an order must never make the bill smaller than what the
--   customer has already paid
-- ---------------------------------------------------------------------
CREATE OR REPLACE FUNCTION trg_bill_not_below_paid()
RETURNS TRIGGER LANGUAGE plpgsql AS $$
BEGIN
    IF al_saef.fn_order_paid(OLD.order_id) > al_saef.fn_order_total(OLD.order_id) THEN
        RAISE EXCEPTION 'Order #% has already been paid Rs %; the bill cannot drop below that',
            OLD.order_id, al_saef.fn_order_paid(OLD.order_id);
    END IF;
    RETURN NULL;
END;
$$;

CREATE TRIGGER trg_bill_not_below_paid
AFTER UPDATE OR DELETE ON order_item
FOR EACH ROW EXECUTE FUNCTION trg_bill_not_below_paid();

-- ---------------------------------------------------------------------
-- T4. trg_order_requires_items  (DEFERRED constraint triggers)
--   Business rule: "an order contains one or more order lines".
--   Checked at COMMIT, so the header and its lines can be inserted in
--   the same transaction (see sp_place_order).
-- ---------------------------------------------------------------------
CREATE OR REPLACE FUNCTION trg_order_requires_items()
RETURNS TRIGGER LANGUAGE plpgsql AS $$
DECLARE
    v_order_id BIGINT;
BEGIN
    IF TG_TABLE_NAME = 'restaurant_order' THEN
        v_order_id := NEW.order_id;
    ELSE
        v_order_id := OLD.order_id;
    END IF;

    IF EXISTS (SELECT 1 FROM al_saef.restaurant_order WHERE order_id = v_order_id)
       AND NOT EXISTS (SELECT 1 FROM al_saef.order_item WHERE order_id = v_order_id) THEN
        RAISE EXCEPTION 'Order #% must contain at least one item (cancel the order instead of emptying it)', v_order_id;
    END IF;
    RETURN NULL;
END;
$$;

CREATE CONSTRAINT TRIGGER trg_order_requires_items
AFTER INSERT ON restaurant_order
DEFERRABLE INITIALLY DEFERRED
FOR EACH ROW EXECUTE FUNCTION trg_order_requires_items();

CREATE CONSTRAINT TRIGGER trg_order_keeps_items
AFTER DELETE ON order_item
DEFERRABLE INITIALLY DEFERRED
FOR EACH ROW EXECUTE FUNCTION trg_order_requires_items();

-- ---------------------------------------------------------------------
-- T5. trg_order_status_rules  (BEFORE UPDATE OF status on restaurant_order)
--   placed -> preparing | cancelled
--   preparing -> ready | cancelled
--   ready -> completed | cancelled
--   completed / cancelled are final.
--   'completed' needs the bill fully paid; 'cancelled' needs no payments.
-- ---------------------------------------------------------------------
CREATE OR REPLACE FUNCTION trg_order_status_rules()
RETURNS TRIGGER LANGUAGE plpgsql AS $$
DECLARE
    v_total NUMERIC;
    v_paid  NUMERIC;
BEGIN
    IF NOT (
        (OLD.status = 'placed'    AND NEW.status IN ('preparing', 'cancelled')) OR
        (OLD.status = 'preparing' AND NEW.status IN ('ready', 'cancelled')) OR
        (OLD.status = 'ready'     AND NEW.status IN ('completed', 'cancelled'))
    ) THEN
        RAISE EXCEPTION 'Order #% cannot go from "%" to "%"', OLD.order_id, OLD.status, NEW.status;
    END IF;

    v_total := al_saef.fn_order_total(OLD.order_id);
    v_paid  := al_saef.fn_order_paid(OLD.order_id);

    IF NEW.status = 'completed' AND v_paid < v_total THEN
        RAISE EXCEPTION 'Order #% still has Rs % unpaid; record the payment first',
            OLD.order_id, v_total - v_paid;
    END IF;
    IF NEW.status = 'cancelled' AND v_paid > 0 THEN
        RAISE EXCEPTION 'Order #% already has payments (Rs %) and cannot be cancelled', OLD.order_id, v_paid;
    END IF;
    RETURN NEW;
END;
$$;

CREATE TRIGGER trg_order_status_rules
BEFORE UPDATE OF status ON restaurant_order
FOR EACH ROW
WHEN (OLD.status IS DISTINCT FROM NEW.status)
EXECUTE FUNCTION trg_order_status_rules();

-- ---------------------------------------------------------------------
-- T6. trg_payment_rules  (BEFORE INSERT on payment)
--   no payment for cancelled orders; no over-payment of the balance
-- ---------------------------------------------------------------------
CREATE OR REPLACE FUNCTION trg_payment_rules()
RETURNS TRIGGER LANGUAGE plpgsql AS $$
DECLARE
    v_status  VARCHAR;
    v_balance NUMERIC;
BEGIN
    SELECT status INTO v_status FROM al_saef.restaurant_order WHERE order_id = NEW.order_id;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Order #% does not exist', NEW.order_id;
    END IF;
    IF v_status = 'cancelled' THEN
        RAISE EXCEPTION 'Order #% is cancelled and cannot be paid', NEW.order_id;
    END IF;

    v_balance := al_saef.fn_order_total(NEW.order_id) - al_saef.fn_order_paid(NEW.order_id);
    IF NEW.amount > v_balance THEN
        RAISE EXCEPTION 'Payment of Rs % is more than the outstanding balance of Rs %', NEW.amount, v_balance;
    END IF;
    RETURN NEW;
END;
$$;

CREATE TRIGGER trg_payment_rules
BEFORE INSERT ON payment
FOR EACH ROW EXECUTE FUNCTION trg_payment_rules();

-- ---------------------------------------------------------------------
-- T7. trg_payment_autocomplete  (AFTER INSERT on payment)
--   once a 'ready' order is fully paid it is closed automatically
-- ---------------------------------------------------------------------
CREATE OR REPLACE FUNCTION trg_payment_autocomplete()
RETURNS TRIGGER LANGUAGE plpgsql AS $$
BEGIN
    UPDATE al_saef.restaurant_order
    SET    status = 'completed'
    WHERE  order_id = NEW.order_id
      AND  status = 'ready'
      AND  al_saef.fn_order_paid(NEW.order_id) >= al_saef.fn_order_total(NEW.order_id);
    RETURN NULL;
END;
$$;

CREATE TRIGGER trg_payment_autocomplete
AFTER INSERT ON payment
FOR EACH ROW EXECUTE FUNCTION trg_payment_autocomplete();

-- ---------------------------------------------------------------------
-- T8. trg_payment_immutable  (BEFORE UPDATE/DELETE on payment)
--   payments are a money trail: never edited; may only be deleted
--   (owner correction) while the order is still open
-- ---------------------------------------------------------------------
CREATE OR REPLACE FUNCTION trg_payment_immutable()
RETURNS TRIGGER LANGUAGE plpgsql AS $$
DECLARE
    v_status VARCHAR;
BEGIN
    IF TG_OP = 'UPDATE' THEN
        RAISE EXCEPTION 'Payments cannot be edited; delete the wrong entry and record it again';
    END IF;
    SELECT status INTO v_status FROM al_saef.restaurant_order WHERE order_id = OLD.order_id;
    IF v_status = 'completed' THEN
        RAISE EXCEPTION 'Payment #% belongs to a completed order and cannot be deleted', OLD.payment_id;
    END IF;
    RETURN OLD;
END;
$$;

CREATE TRIGGER trg_payment_immutable
BEFORE UPDATE OR DELETE ON payment
FOR EACH ROW EXECUTE FUNCTION trg_payment_immutable();

-- ---------------------------------------------------------------------
-- T9. trg_payroll_rules  (BEFORE INSERT/UPDATE on payroll)
--   * only active staff are paid
--   * amount defaults to the staff member's weekly wage
--   * pay periods of one staff member may not overlap
-- ---------------------------------------------------------------------
CREATE OR REPLACE FUNCTION trg_payroll_rules()
RETURNS TRIGGER LANGUAGE plpgsql AS $$
DECLARE
    v_status VARCHAR;
    v_wage   NUMERIC;
BEGIN
    SELECT employment_status, weekly_wage INTO v_status, v_wage
    FROM   al_saef.staff WHERE staff_id = NEW.staff_id;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Staff member #% does not exist', NEW.staff_id;
    END IF;
    IF TG_OP = 'INSERT' AND v_status <> 'active' THEN
        RAISE EXCEPTION 'Staff member #% is inactive and cannot be paid', NEW.staff_id;
    END IF;
    IF NEW.amount IS NULL THEN
        NEW.amount := v_wage;
    END IF;
    IF EXISTS (
        SELECT 1 FROM al_saef.payroll p
        WHERE  p.staff_id = NEW.staff_id
          AND  p.pay_period_start <> NEW.pay_period_start          -- same week = unique key
          AND  p.payroll_id IS DISTINCT FROM NEW.payroll_id
          AND  daterange(p.pay_period_start, p.pay_period_end, '[]')
               && daterange(NEW.pay_period_start, NEW.pay_period_end, '[]')
    ) THEN
        RAISE EXCEPTION 'Staff member #% has already been paid for part of % to %',
            NEW.staff_id, NEW.pay_period_start, NEW.pay_period_end;
    END IF;
    RETURN NEW;
END;
$$;

CREATE TRIGGER trg_payroll_rules
BEFORE INSERT OR UPDATE ON payroll
FOR EACH ROW EXECUTE FUNCTION trg_payroll_rules();

-- ---------------------------------------------------------------------
-- T10. trg_staff_deactivate_login  (AFTER UPDATE on staff)
--   when a worker leaves (inactive) their login is switched off too
-- ---------------------------------------------------------------------
CREATE OR REPLACE FUNCTION trg_staff_deactivate_login()
RETURNS TRIGGER LANGUAGE plpgsql AS $$
BEGIN
    UPDATE al_saef.app_user SET is_active = FALSE WHERE staff_id = NEW.staff_id;
    RETURN NULL;
END;
$$;

CREATE TRIGGER trg_staff_deactivate_login
AFTER UPDATE OF employment_status ON staff
FOR EACH ROW
WHEN (NEW.employment_status = 'inactive' AND OLD.employment_status = 'active')
EXECUTE FUNCTION trg_staff_deactivate_login();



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



-- =====================================================================
-- 05_seed_data.sql : sample data used to test the application
-- (orders are generated for the last 14 days relative to "today")
-- =====================================================================
SET search_path = al_saef, public, extensions;

-- ----------------------------- MENU ---------------------------------
INSERT INTO menu_item (name, category, description, current_price, availability) VALUES
 ('Kabuli Pulao (Single)',     'Pulao & Rice',  'Long-grain rice with tender mutton, carrots and raisins',         650,  TRUE),
 ('Kabuli Pulao (Full)',       'Pulao & Rice',  'Family portion of Kabuli pulao, serves 3-4',                     1250, TRUE),
 ('Chicken Pulao',             'Pulao & Rice',  'Afghan-style chicken pulao with chickpeas',                       550,  TRUE),
 ('Mutton Rosh (Half kg)',     'Karahi & Rosh', 'Slow-cooked mutton in its own broth, salt and pepper',            1700, TRUE),
 ('Mutton Rosh (1 kg)',        'Karahi & Rosh', 'Full kilo of traditional rosh',                                    3200, TRUE),
 ('Mutton Karahi (Half kg)',   'Karahi & Rosh', 'Tomato-based karahi with green chilli and ginger',                1900, TRUE),
 ('Chicken Karahi (Half kg)',  'Karahi & Rosh', 'Classic chicken karahi',                                          1100, TRUE),
 ('Namkeen Gosht',             'Karahi & Rosh', 'Peshawari salted mutton, slow-cooked',                             1800, TRUE),
 ('Afghan Boti (10 pcs)',      'BBQ & Grill',   'Charcoal-grilled mutton tikka boti with fat cubes',                1400, TRUE),
 ('Chicken Tikka',             'BBQ & Grill',   'Quarter chicken marinated and grilled on coal',                    450,  TRUE),
 ('Chapli Kabab',              'BBQ & Grill',   'Peshawari chapli kabab, per piece',                                350,  TRUE),
 ('Seekh Kabab (4 pcs)',       'BBQ & Grill',   'Beef seekh kababs from the grill',                                 600,  TRUE),
 ('Lamb Chops (6 pcs)',        'BBQ & Grill',   'Marinated lamb chops - weekends only',                            1800, FALSE),
 ('Mantu (6 pcs)',             'Starters',      'Steamed Afghan dumplings with yoghurt and lentil sauce',            700,  TRUE),
 ('Bolani',                    'Starters',      'Crisp flatbread stuffed with potato and leek',                      350,  TRUE),
 ('Fresh Salad',               'Starters',      'Cucumber, tomato, onion, lemon',                                    150,  TRUE),
 ('Raita',                     'Starters',      'Mint yoghurt',                                                      120,  TRUE),
 ('Afghani Naan',              'Bread',         'Long tandoori naan',                                                 60,  TRUE),
 ('Roghni Naan',               'Bread',         'Sesame-topped soft naan',                                            80,  TRUE),
 ('Firni',                     'Desserts',      'Chilled rice pudding with pistachio',                               250,  TRUE),
 ('Sheer Yakh',                'Desserts',      'Afghan rosewater and cardamom ice cream',                           300,  TRUE),
 ('Kahwa (Green Tea)',         'Drinks',        'Pot of green tea with cardamom',                                    100,  TRUE),
 ('Doodh Patti Chai',          'Drinks',        'Strong milk tea',                                                   120,  TRUE),
 ('Soft Drink 1.5L',           'Drinks',        'Pepsi / 7Up / Mirinda',                                             280,  TRUE),
 ('Mineral Water 1.5L',        'Drinks',        'Bottled water',                                                     120,  TRUE),
 ('Sweet Lassi',               'Drinks',        'Chilled yoghurt drink',                                             200,  TRUE);

-- ----------------------------- STAFF --------------------------------
INSERT INTO staff (name, role, phone, weekly_wage, employment_status, hired_on) VALUES
 ('Ismail Khan',  'owner',        '0371 3350673', 0,     'active',   '2015-03-01'),
 ('Farhan Khan',  'cashier',      '0300 5512340', 9000,  'active',   '2021-06-15'),
 ('Gul Agha',     'cook',         '0312 4400981', 15000, 'active',   '2016-01-10'),
 ('Noor Wali',    'grill_worker', '0333 7781200', 12000, 'active',   '2019-09-01'),
 ('Sher Khan',    'waiter',       '0345 2210098', 7000,  'active',   '2022-02-20'),
 ('Bilal Ahmed',  'waiter',       '0301 8823411', 7000,  'active',   '2023-04-11'),
 ('Zahid Ullah',  'waiter',       '0315 6670012', 7000,  'active',   '2023-08-05'),
 ('Rahim Gul',    'waiter',       '0342 9031177', 6500,  'active',   '2024-01-15'),
 ('Asif Khan',    'waiter',       '0303 1145566', 6500,  'active',   '2025-05-02'),
 ('Hamza Khan',   'waiter',       '0321 4567012', 6500,  'inactive', '2024-03-10'),
 ('Yasir Khan',   'helper',       NULL,           5000,  'active',   '2025-10-01');

-- -------------------- LOGINS (test accounts) ------------------------
-- owner: ismail / owner123     cashier: farhan / cashier123
-- waiter: sher  / waiter123    kitchen: gulagha / kitchen123
DO $$
DECLARE r RECORD; v_staff BIGINT;
BEGIN
    FOR r IN SELECT * FROM (VALUES ('Ismail Khan','ismail','owner123','owner'),
                                   ('Farhan Khan','farhan','cashier123','cashier'),
                                   ('Sher Khan','sher','waiter123','waiter'),
                                   ('Gul Agha','gulagha','kitchen123','kitchen')) v(staff_name, uname, pwd, lvl)
    LOOP
        SELECT staff_id INTO v_staff FROM al_saef.staff WHERE name = r.staff_name;
        CALL al_saef.sp_create_app_user(v_staff, r.uname, r.pwd, r.lvl);
    END LOOP;
END;
$$;

-- ---------------------------- CUSTOMERS -----------------------------
INSERT INTO customer (name, phone) VALUES
 ('Abdul Wahab',   '0300 1234567'),
 ('Sana Tariq',    '0321 7654321'),
 ('Khalid Mehmood','0333 1112223'),
 ('Ayesha Siddiqui','0345 9988776'),
 ('Imran Yousaf',  '0312 3344556'),
 ('Haji Rehmat',   '0301 6677889'),
 ('Mariam Noor',   '0322 4455667'),
 ('Usman Ghani',   '0340 2233445');

-- ------------------------ ORDERS (generated) ------------------------
-- Each order is created as 'placed', receives 1-4 lines, then walks
-- through the status life-cycle so every trigger is exercised.
DO $$
DECLARE
    v_today     DATE := (now() AT TIME ZONE 'Asia/Karachi')::date;
    v_day       DATE;
    v_n         INT;
    v_time      TIMESTAMPTZ;
    v_type      VARCHAR;
    v_area      VARCHAR;
    v_cust      BIGINT;
    v_waiter    BIGINT;
    v_cashier   BIGINT := (SELECT staff_id FROM al_saef.staff WHERE role = 'cashier' LIMIT 1);
    v_order     BIGINT;
    v_total     NUMERIC;
    v_first     NUMERIC;
    v_method    VARCHAR;
    v_final     VARCHAR;
    v_areas     VARCHAR[] := ARRAY['family_area','main_hall','floor_seating','floor_seating','rooftop'];
    v_notes     VARCHAR[] := ARRAY[NULL, NULL, NULL, 'Less chilli', 'Extra naan with rosh', 'Pack leftovers', 'Birthday table'];
BEGIN
    PERFORM setseed(0.341);

    FOR d IN REVERSE 13..0 LOOP
        v_day := v_today - d;
        -- busier on Friday, Saturday, Sunday
        v_n := 5 + floor(random() * 4)::int
               + CASE WHEN EXTRACT(ISODOW FROM v_day) IN (5, 6, 7) THEN 4 ELSE 0 END;
        IF d = 0 THEN v_n := 9; END IF;

        FOR k IN 1..v_n LOOP
            IF d = 0 THEN
                v_time := now() - (random() * interval '150 minutes');
            ELSE
                -- service runs ~13:00 to ~01:00 the next day (Karachi time)
                v_time := (v_day + time '13:00' + random() * interval '12 hours') AT TIME ZONE 'Asia/Karachi';
            END IF;

            IF random() < 0.75 THEN
                v_type := 'dine_in';
                v_area := v_areas[1 + floor(random() * array_length(v_areas, 1))::int];
                SELECT staff_id INTO v_waiter FROM al_saef.staff
                 WHERE role = 'waiter' AND employment_status = 'active' ORDER BY random() LIMIT 1;
            ELSE
                v_type := 'foodpanda';
                v_area := NULL;
                v_waiter := v_cashier;
            END IF;

            v_cust := NULL;
            IF random() < 0.4 THEN
                SELECT customer_id INTO v_cust FROM al_saef.customer ORDER BY random() LIMIT 1;
            END IF;

            INSERT INTO al_saef.restaurant_order (customer_id, taken_by, order_time, order_type, seating_area, notes)
            VALUES (v_cust, v_waiter, v_time, v_type, v_area,
                    v_notes[1 + floor(random() * array_length(v_notes, 1))::int])
            RETURNING order_id INTO v_order;

            -- 1-4 distinct available dishes; dine-in almost always gets naan + a drink
            INSERT INTO al_saef.order_item (order_id, menu_item_id, quantity)
            SELECT v_order, menu_item_id, 1 + floor(random() * 3)::int
            FROM   al_saef.menu_item
            WHERE  availability AND category IN ('Pulao & Rice','Karahi & Rosh','BBQ & Grill','Starters')
            ORDER  BY random()
            LIMIT  1 + floor(random() * 3)::int;

            IF v_type = 'dine_in' THEN
                INSERT INTO al_saef.order_item (order_id, menu_item_id, quantity)
                SELECT v_order, menu_item_id, 2 + floor(random() * 4)::int
                FROM   al_saef.menu_item WHERE name = 'Afghani Naan';
                INSERT INTO al_saef.order_item (order_id, menu_item_id, quantity)
                SELECT v_order, menu_item_id, 1 + floor(random() * 2)::int
                FROM   al_saef.menu_item WHERE category IN ('Drinks','Desserts') AND availability
                ORDER  BY random() LIMIT 1;
            END IF;

            -- decide how far this order has progressed
            IF d > 0 THEN
                v_final := CASE WHEN random() < 0.06 THEN 'cancelled' ELSE 'completed' END;
            ELSE
                v_final := (ARRAY['placed','preparing','preparing','ready','completed','completed'])
                           [1 + floor(random() * 6)::int];
            END IF;

            IF v_final = 'cancelled' THEN
                UPDATE al_saef.restaurant_order SET status = 'cancelled' WHERE order_id = v_order;
                CONTINUE;
            END IF;
            IF v_final IN ('preparing','ready','completed') THEN
                UPDATE al_saef.restaurant_order SET status = 'preparing' WHERE order_id = v_order;
            END IF;
            IF v_final IN ('ready','completed') THEN
                UPDATE al_saef.restaurant_order SET status = 'ready' WHERE order_id = v_order;
            END IF;

            IF v_final = 'completed' THEN
                v_total  := al_saef.fn_order_total(v_order);
                v_method := CASE WHEN v_type = 'foodpanda' OR random() < 0.35 THEN 'online' ELSE 'cash' END;
                IF v_type = 'dine_in' AND v_total > 3000 AND random() < 0.3 THEN
                    -- split bill: part cash, rest online
                    v_first := round(v_total * 0.5, -2);
                    INSERT INTO al_saef.payment (order_id, amount, method, reference, paid_at)
                    VALUES (v_order, v_first, 'cash', NULL, v_time + interval '45 minutes');
                    INSERT INTO al_saef.payment (order_id, amount, method, reference, paid_at)
                    VALUES (v_order, v_total - v_first, 'online', 'JC-' || (100000 + v_order * 37),
                            v_time + interval '46 minutes');
                ELSE
                    INSERT INTO al_saef.payment (order_id, amount, method, reference, paid_at)
                    VALUES (v_order, v_total, v_method,
                            CASE WHEN v_method = 'cash' THEN NULL
                                 WHEN v_type = 'foodpanda' THEN 'FP-' || (700000 + v_order * 13)
                                 ELSE 'EP-' || (500000 + v_order * 29) END,
                            CASE WHEN d = 0 THEN LEAST(now(), v_time + interval '40 minutes')
                                 ELSE v_time + interval '40 minutes' END);
                END IF;
                -- trigger trg_payment_autocomplete has now closed the order
            END IF;
        END LOOP;
    END LOOP;
END;
$$;

-- ----------------------------- PAYROLL ------------------------------
-- Three past Thursday wage runs via the stored procedure
DO $$
DECLARE
    v_last_thu DATE := (now() AT TIME ZONE 'Asia/Karachi')::date
                       - ((EXTRACT(ISODOW FROM (now() AT TIME ZONE 'Asia/Karachi')::date)::int - 4 + 7) % 7);
    v_created  INT;
BEGIN
    IF v_last_thu = (now() AT TIME ZONE 'Asia/Karachi')::date THEN
        v_last_thu := v_last_thu - 7;      -- leave today's run for the demo
    END IF;
    FOR w IN REVERSE 2..0 LOOP
        CALL al_saef.sp_generate_weekly_payroll(v_last_thu - 7 * w, v_created);
        UPDATE al_saef.payroll
        SET    paid_at = ((v_last_thu - 7 * w) + time '23:30') AT TIME ZONE 'Asia/Karachi'
        WHERE  pay_period_end = v_last_thu - 7 * w;
    END LOOP;
END;
$$;

COMMIT;
