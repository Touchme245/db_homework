-- ============================================================================
-- Практическое задание 2. Роли, пользователи и права (вариант 22)
-- Файл: 02_roles.sql
-- Запуск: psql -U postgres -d course_db -v ON_ERROR_STOP=1 -f 02_roles.sql
-- Скрипт выполняется после 01_schema.sql.
-- Групповые роли NOLOGIN не могут подключаться; пользователи получают
-- привилегии только через членство в группах.
-- ============================================================================

BEGIN;

-- Групповые роли
CREATE ROLE pharmacy_owner NOLOGIN;
CREATE ROLE pharmacy_rw    NOLOGIN;
CREATE ROLE pharmacy_ro    NOLOGIN;

-- Прикладные пользователи
CREATE USER pharmacy_admin
    WITH PASSWORD 'Owner_Example_2026'
    IN ROLE pharmacy_owner;
CREATE USER pharmacy_writer
    WITH PASSWORD 'Writer_Example_2026'
    IN ROLE pharmacy_rw;
CREATE USER pharmacy_reader
    WITH PASSWORD 'Reader_Example_2026'
    IN ROLE pharmacy_ro;

-- Владелец схемы и всех объектов
ALTER SCHEMA pharmacy OWNER TO pharmacy_owner;

DO $$
DECLARE
    r record;
BEGIN
    FOR r IN
        SELECT tablename
        FROM pg_tables
        WHERE schemaname = 'pharmacy'
    LOOP
        EXECUTE format('ALTER TABLE pharmacy.%I OWNER TO pharmacy_owner', r.tablename);
    END LOOP;

    FOR r IN
        SELECT viewname
        FROM pg_views
        WHERE schemaname = 'pharmacy'
    LOOP
        EXECUTE format('ALTER VIEW pharmacy.%I OWNER TO pharmacy_owner', r.viewname);
    END LOOP;

    FOR r IN
        SELECT sequencename
        FROM pg_sequences
        WHERE schemaname = 'pharmacy'
    LOOP
        EXECUTE format('ALTER SEQUENCE pharmacy.%I OWNER TO pharmacy_owner', r.sequencename);
    END LOOP;
END;
$$;

ALTER FUNCTION pharmacy.fn_sale_items_validate() OWNER TO pharmacy_owner;

-- Подключение к текущей базе (course_db) для всех групп
DO $$
BEGIN
    EXECUTE format(
        'GRANT CONNECT ON DATABASE %I TO pharmacy_owner, pharmacy_rw, pharmacy_ro',
        current_database()
    );
END;
$$;

GRANT USAGE ON SCHEMA pharmacy
    TO pharmacy_owner, pharmacy_rw, pharmacy_ro;
REVOKE ALL ON SCHEMA pharmacy FROM PUBLIC;

-- Права на существующие таблицы
GRANT SELECT, INSERT, UPDATE, DELETE
    ON ALL TABLES IN SCHEMA pharmacy TO pharmacy_rw;
GRANT SELECT
    ON ALL TABLES IN SCHEMA pharmacy TO pharmacy_ro;

-- Представления только для чтения: DML через них не поддерживается.
REVOKE INSERT, UPDATE, DELETE
    ON pharmacy.v_batch_stock, pharmacy.v_sales_totals
    FROM pharmacy_rw;

-- Права на последовательности identity
GRANT USAGE, SELECT, UPDATE
    ON ALL SEQUENCES IN SCHEMA pharmacy TO pharmacy_rw;
GRANT SELECT
    ON ALL SEQUENCES IN SCHEMA pharmacy TO pharmacy_ro;

-- Права на объекты, которые владелец создаст в схеме позднее.
-- Это важно: объекты, созданные не владельцем, под действие этих
-- default privileges не попадают.
ALTER DEFAULT PRIVILEGES FOR ROLE pharmacy_owner
    IN SCHEMA pharmacy
    GRANT SELECT, INSERT, UPDATE, DELETE ON TABLES TO pharmacy_rw;
ALTER DEFAULT PRIVILEGES FOR ROLE pharmacy_owner
    IN SCHEMA pharmacy
    GRANT SELECT ON TABLES TO pharmacy_ro;
ALTER DEFAULT PRIVILEGES FOR ROLE pharmacy_owner
    IN SCHEMA pharmacy
    GRANT USAGE, SELECT, UPDATE ON SEQUENCES TO pharmacy_rw;
ALTER DEFAULT PRIVILEGES FOR ROLE pharmacy_owner
    IN SCHEMA pharmacy
    GRANT SELECT ON SEQUENCES TO pharmacy_ro;

-- Удобный search_path для прикладных пользователей
ALTER ROLE pharmacy_admin  SET search_path = pharmacy, public;
ALTER ROLE pharmacy_writer SET search_path = pharmacy, public;
ALTER ROLE pharmacy_reader SET search_path = pharmacy, public;

COMMIT;
