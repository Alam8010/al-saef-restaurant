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
