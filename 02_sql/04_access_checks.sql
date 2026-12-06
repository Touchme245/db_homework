-- ============================================================================
-- Практическое задание 2. Проверка прав доступа
-- Файл: 04_access_checks.sql
-- Запуск: psql -U postgres -d course_db -v ON_ERROR_STOP=1 -f 04_access_checks.sql
-- Выполняется после 01_schema.sql, 02_roles.sql и 03_test_data.sql.
-- Скрипт запускается администратором: он переключает роль через SET ROLE,
-- чтобы показать и разрешённые, и запрещённые операции.
-- ============================================================================

SELECT '1. Чтение от имени pharmacy_reader' AS check_section;

SET ROLE pharmacy_reader;

SELECT count(*) AS medicines_visible FROM pharmacy.medicines;
SELECT count(*) AS sales_visible FROM pharmacy.v_sales_totals;

DO $$
BEGIN
    BEGIN
        INSERT INTO pharmacy.customers (full_name, phone)
        VALUES ('Запись читателя', '+7-900-000-00-02');
        RAISE EXCEPTION 'ОШИБКА: reader смог выполнить INSERT';
    EXCEPTION
        WHEN insufficient_privilege THEN
            RAISE NOTICE 'OK: reader INSERT запрещён (insufficient_privilege)';
    END;

    BEGIN
        UPDATE pharmacy.medicines SET list_price = list_price WHERE medicine_id = 1;
        RAISE EXCEPTION 'ОШИБКА: reader смог выполнить UPDATE';
    EXCEPTION
        WHEN insufficient_privilege THEN
            RAISE NOTICE 'OK: reader UPDATE запрещён (insufficient_privilege)';
    END;

    BEGIN
        DELETE FROM pharmacy.sales WHERE sale_id = -1;
        RAISE EXCEPTION 'ОШИБКА: reader смог выполнить DELETE';
    EXCEPTION
        WHEN insufficient_privilege THEN
            RAISE NOTICE 'OK: reader DELETE запрещён (insufficient_privilege)';
    END;

    BEGIN
        EXECUTE 'CREATE TABLE pharmacy.reader_should_not_create (id integer)';
        RAISE EXCEPTION 'ОШИБКА: reader смог создать таблицу';
    EXCEPTION
        WHEN insufficient_privilege THEN
            RAISE NOTICE 'OK: reader CREATE TABLE запрещён (insufficient_privilege)';
    END;
END;
$$;

RESET ROLE;

SELECT '2. Запись от имени pharmacy_writer' AS check_section;

SET ROLE pharmacy_writer;

BEGIN;

INSERT INTO pharmacy.customers (full_name, phone, email)
VALUES ('Тестовый Покупатель', '+7-900-000-00-03', 'writer.test@example.com')
RETURNING customer_id, full_name, phone;

UPDATE pharmacy.customers
SET loyalty_points = 10
WHERE phone = '+7-900-000-00-03'
RETURNING customer_id, loyalty_points;

DELETE FROM pharmacy.customers
WHERE phone = '+7-900-000-00-03'
RETURNING customer_id;

SELECT count(*) AS test_customer_rows_after_delete
FROM pharmacy.customers
WHERE phone = '+7-900-000-00-03';

COMMIT;

DO $$
BEGIN
    BEGIN
        EXECUTE 'CREATE TABLE pharmacy.writer_should_not_create (id integer)';
        RAISE EXCEPTION 'ОШИБКА: writer смог создать таблицу';
    EXCEPTION
        WHEN insufficient_privilege THEN
            RAISE NOTICE 'OK: writer CREATE TABLE запрещён (insufficient_privilege)';
    END;

    BEGIN
        ALTER TABLE pharmacy.medicines ADD COLUMN writer_should_not_add integer;
        RAISE EXCEPTION 'ОШИБКА: writer смог изменить структуру таблицы';
    EXCEPTION
        WHEN insufficient_privilege THEN
            RAISE NOTICE 'OK: writer ALTER TABLE запрещён (insufficient_privilege)';
    END;
END;
$$;

RESET ROLE;

SELECT '3. Права владельца и default privileges на будущие объекты' AS check_section;

SET ROLE pharmacy_owner;

CREATE TABLE pharmacy.audit_log (
    audit_id integer GENERATED ALWAYS AS IDENTITY,
    message  text NOT NULL,
    created_at timestamptz NOT NULL DEFAULT now(),
    CONSTRAINT pk_audit_log PRIMARY KEY (audit_id)
);

INSERT INTO pharmacy.audit_log (message) VALUES ('Строка создана владельцем схемы');

RESET ROLE;

SET ROLE pharmacy_writer;

INSERT INTO pharmacy.audit_log (message)
VALUES ('Строка создана writer через ALTER DEFAULT PRIVILEGES')
RETURNING audit_id, message;

RESET ROLE;

SET ROLE pharmacy_reader;

SELECT count(*) AS audit_rows_visible_to_reader FROM pharmacy.audit_log;

DO $$
BEGIN
    BEGIN
        INSERT INTO pharmacy.audit_log (message) VALUES ('Запись читателя');
        RAISE EXCEPTION 'ОШИБКА: reader смог выполнить INSERT в новую таблицу';
    EXCEPTION
        WHEN insufficient_privilege THEN
            RAISE NOTICE 'OK: reader INSERT в новую таблицу запрещён';
    END;
END;
$$;

RESET ROLE;

SET ROLE pharmacy_owner;
DROP TABLE pharmacy.audit_log;
RESET ROLE;

SELECT '4. Итоговое состояние ролей' AS check_section;

SELECT rolname, rolcanlogin, rolsuper, rolcreaterole, rolcreatedb
FROM pg_roles
WHERE rolname LIKE 'pharmacy_%'
ORDER BY rolname;

SELECT grantee, table_schema, table_name, privilege_type
FROM information_schema.role_table_grants
WHERE table_schema = 'pharmacy'
  AND grantee IN ('pharmacy_rw', 'pharmacy_ro')
ORDER BY grantee, table_name, privilege_type
LIMIT 30;
