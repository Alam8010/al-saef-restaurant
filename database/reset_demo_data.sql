-- =====================================================================
-- reset_demo_data.sql : wipe all rows and reload fresh sample data.
-- Run before recording the demo so 'today' has live orders again.
-- =====================================================================
BEGIN;
TRUNCATE al_saef.payroll, al_saef.payment, al_saef.order_item, al_saef.restaurant_order,
         al_saef.app_user, al_saef.customer, al_saef.staff, al_saef.menu_item RESTART IDENTITY CASCADE;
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
