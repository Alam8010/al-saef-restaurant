-- =====================================================================
-- 06_app_role.sql : least-privilege login role used by the web app
-- Replace CHANGE_ME with a strong password and put the same password in
-- the DATABASE_URL of the .env file. (Skip this file if you connect as
-- postgres on a local PostgreSQL install.)
-- =====================================================================
CREATE ROLE al_saif_app LOGIN PASSWORD 'CHANGE_ME' CONNECTION LIMIT 20;

GRANT USAGE ON SCHEMA al_saef TO al_saif_app;
GRANT SELECT, INSERT, UPDATE, DELETE ON al_saef.customer, al_saef.menu_item, al_saef.staff,
      al_saef.restaurant_order, al_saef.order_item, al_saef.payment, al_saef.payroll TO al_saif_app;
-- the app may never read password hashes; logins go through fn_authenticate()
GRANT SELECT (user_id, staff_id, username, access_level, is_active, last_login),
      UPDATE (username, access_level, is_active), DELETE ON al_saef.app_user TO al_saif_app;
GRANT SELECT ON al_saef.v_order_summary, al_saef.v_order_lines, al_saef.v_kitchen_queue,
      al_saef.v_daily_sales, al_saef.v_menu_popularity, al_saef.v_staff_payroll_summary TO al_saif_app;
GRANT EXECUTE ON ALL ROUTINES IN SCHEMA al_saef TO al_saif_app;
GRANT USAGE ON ALL SEQUENCES IN SCHEMA al_saef TO al_saif_app;

ALTER ROLE al_saif_app SET search_path = al_saef, public;
ALTER ROLE al_saif_app SET timezone = 'Asia/Karachi';
ALTER ROLE al_saif_app SET statement_timeout = '15s';
