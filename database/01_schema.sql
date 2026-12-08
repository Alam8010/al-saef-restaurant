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
