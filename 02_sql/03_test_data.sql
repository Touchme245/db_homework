-- ============================================================================
-- Практическое задание 2. Тестовые данные и демонстрация ограничений
-- Файл: 03_test_data.sql
-- Запуск: psql -U postgres -d course_db -v ON_ERROR_STOP=1 -f 03_test_data.sql
-- Скрипт выполняется после 01_schema.sql и 02_roles.sql.
-- ============================================================================

BEGIN;

SET search_path TO pharmacy, public;

-- ----------------------------------------------------------------------------
-- Справочники
-- ----------------------------------------------------------------------------
INSERT INTO manufacturers (manufacturer_id, name, country, inn)
OVERRIDING SYSTEM VALUE
VALUES
    (1, 'Фармстандарт', 'Россия', '7700000001'),
    (2, 'Bayer',        'Германия', '7700000002'),
    (3, 'KRKA',         'Словения', '7700000003');

INSERT INTO categories (category_id, name, description, requires_special_storage)
OVERRIDING SYSTEM VALUE
VALUES
    (1, 'Антибиотики',          'Противомикробные препараты', false),
    (2, 'Обезболивающие',       'Анальгетики и НПВС', false),
    (3, 'Витамины',             'Витаминные комплексы', false),
    (4, 'Противоаллергические', 'Антигистаминные препараты', false),
    (5, 'Сердечно-сосудистые',  'Препараты для сердца и сосудов', true);

INSERT INTO medicines
    (medicine_id, name, category_id, manufacturer_id, dosage_form, dosage,
     is_prescription, list_price, min_stock)
OVERRIDING SYSTEM VALUE
VALUES
    (1, 'Амоксициллин',  1, 1, 'капсулы',  '500 мг', true,  320.00, 20),
    (2, 'Ибупрофен',     2, 1, 'таблетки', '200 мг', false, 180.00, 30),
    (3, 'Витамин D3',    3, 2, 'капли',    '500 МЕ', false, 550.00, 10),
    (4, 'Лоратадин',     4, 3, 'таблетки', '10 мг',  false, 240.00, 25),
    (5, 'Аспирин Кардио', 5, 2, 'таблетки', '100 мг', true,  210.00, 15),
    (6, 'Метформин',     5, 1, 'таблетки', '500 мг', true,  410.00, 20);

INSERT INTO suppliers (supplier_id, name, inn, phone, email)
OVERRIDING SYSTEM VALUE
VALUES
    (1, 'МедСнаб',     '7800000001', '+7-812-100-20-30', 'sales@medsnab.example'),
    (2, 'ФармЛогистик', '7800000002', '+7-495-200-40-50', 'order@pharmlog.example');

INSERT INTO employees (employee_id, full_name, position, phone, email, hired_on)
OVERRIDING SYSTEM VALUE
VALUES
    (1, 'Новикова Анна Петровна', 'pharmacist', '+7-911-300-10-10', 'a.novikova@apteka.example', DATE '2023-03-01'),
    (2, 'Соколов Дмитрий Ильич',  'cashier',    '+7-911-300-10-11', 'd.sokolov@apteka.example',  DATE '2024-02-12'),
    (3, 'Егорова Мария Сергеевна', 'manager',   '+7-911-300-10-12', 'm.egorova@apteka.example',  DATE '2022-08-15');

INSERT INTO customers (customer_id, full_name, phone, email, birth_date, loyalty_points)
OVERRIDING SYSTEM VALUE
VALUES
    (1, 'Смирнов Алексей Викторович', '+7-921-100-30-30', 'smirnov@example.com', DATE '1985-04-12', 120),
    (2, 'Иванова Ольга Дмитриевна',   '+7-921-100-30-31', 'ivanova@example.com', DATE '1992-09-03', 45),
    (3, 'Петров Глеб Андреевич',      '+7-921-100-30-32', NULL,                  DATE '1978-12-21', 0);

-- ----------------------------------------------------------------------------
-- Партии. Партия 6 просрочена и используется только в демонстрации CHECK.
-- ----------------------------------------------------------------------------
INSERT INTO batches
    (batch_id, medicine_id, supplier_id, batch_number, manufacture_date,
     expiry_date, received_on, quantity_received, purchase_price, storage_location)
OVERRIDING SYSTEM VALUE
VALUES
    (1, 1, 1, 'AMX-2026-01', DATE '2025-11-01', DATE '2027-11-01', DATE '2025-12-01', 100, 210.00, 'A-01'),
    (2, 2, 1, 'IBU-2026-01', DATE '2025-12-01', DATE '2028-01-01', DATE '2026-01-03', 150, 110.00, 'A-02'),
    (3, 3, 2, 'VD3-2026-01', DATE '2026-01-10', DATE '2027-06-01', DATE '2026-02-01', 80,  380.00, 'B-01'),
    (4, 4, 2, 'LOR-2026-01', DATE '2026-02-01', DATE '2027-09-01', DATE '2026-03-01', 60,  150.00, 'B-02'),
    (5, 6, 1, 'MET-2026-01', DATE '2026-03-01', DATE '2028-03-01', DATE '2026-04-01', 70,  290.00, 'C-01'),
    (6, 5, 2, 'ASP-2025-12', DATE '2025-11-01', DATE '2026-11-01', DATE '2025-12-01', 40,  120.00, 'C-02');

-- ----------------------------------------------------------------------------
-- Рецепты и их состав
-- ----------------------------------------------------------------------------
INSERT INTO prescriptions
    (prescription_id, prescription_number, customer_id, doctor_name, clinic_name,
     issued_on, valid_until, status)
OVERRIDING SYSTEM VALUE
VALUES
    (1, 'PN-2026-0001', 1, 'Иванова Е.С.',  'Городская поликлиника № 1', DATE '2026-11-10', DATE '2026-12-10', 'active'),
    (2, 'PN-2026-0002', 2, 'Петров А.Н.',   'Клиника «Медиком»',         DATE '2026-11-18', DATE '2026-12-18', 'active'),
    (3, 'PN-2026-0003', 3, 'Сидорова Л.П.', 'Городская поликлиника № 1', DATE '2026-11-25', DATE '2026-12-25', 'active');

INSERT INTO prescription_items
    (prescription_id, medicine_id, quantity, dosage_instructions)
VALUES
    (1, 1, 1, 'По 1 капсуле 2 раза в день, 7 дней'),
    (1, 2, 1, 'По 1 таблетке при боли'),
    (2, 6, 1, 'По 1 таблетке 2 раза в день, 30 дней'),
    (3, 5, 1, 'По 1 таблетке 1 раз в день, 30 дней');

-- ----------------------------------------------------------------------------
-- Продажи и позиции чеков
-- ----------------------------------------------------------------------------
INSERT INTO sales
    (sale_id, receipt_number, customer_id, employee_id, prescription_id,
     sold_at, payment_method, status)
OVERRIDING SYSTEM VALUE
VALUES
    (1, 'R-2026-0001', 1, 1, 1, TIMESTAMPTZ '2026-11-20 10:15:00+03', 'card', 'completed'),
    (2, 'R-2026-0002', 2, 2, NULL, TIMESTAMPTZ '2026-11-25 11:40:00+03', 'cash', 'completed'),
    (3, 'R-2026-0003', 3, 1, NULL, TIMESTAMPTZ '2026-11-28 09:05:00+03', 'card', 'completed'),
    (4, 'R-2026-0004', 2, 2, 2, TIMESTAMPTZ '2026-12-01 16:20:00+03', 'online', 'completed');

INSERT INTO sale_items (sale_id, batch_id, quantity, unit_price, discount_percent)
VALUES
    (1, 1, 1, 320.00, 0),
    (1, 2, 1, 180.00, 0),
    (2, 3, 2, 550.00, 5),
    (3, 4, 1, 240.00, 0),
    (4, 5, 1, 410.00, 0);

-- Рецепты 1 и 2 уже использованы в оформленных продажах.
UPDATE prescriptions
SET status = 'used'
WHERE prescription_id IN (1, 2);

-- После явной вставки идентификаторов синхронизируем последовательности,
-- чтобы последующие INSERT без id не нарушали уникальность.
SELECT setval(pg_get_serial_sequence('pharmacy.manufacturers', 'manufacturer_id'),
              (SELECT max(manufacturer_id) FROM pharmacy.manufacturers));
SELECT setval(pg_get_serial_sequence('pharmacy.categories', 'category_id'),
              (SELECT max(category_id) FROM pharmacy.categories));
SELECT setval(pg_get_serial_sequence('pharmacy.medicines', 'medicine_id'),
              (SELECT max(medicine_id) FROM pharmacy.medicines));
SELECT setval(pg_get_serial_sequence('pharmacy.suppliers', 'supplier_id'),
              (SELECT max(supplier_id) FROM pharmacy.suppliers));
SELECT setval(pg_get_serial_sequence('pharmacy.batches', 'batch_id'),
              (SELECT max(batch_id) FROM pharmacy.batches));
SELECT setval(pg_get_serial_sequence('pharmacy.customers', 'customer_id'),
              (SELECT max(customer_id) FROM pharmacy.customers));
SELECT setval(pg_get_serial_sequence('pharmacy.employees', 'employee_id'),
              (SELECT max(employee_id) FROM pharmacy.employees));
SELECT setval(pg_get_serial_sequence('pharmacy.prescriptions', 'prescription_id'),
              (SELECT max(prescription_id) FROM pharmacy.prescriptions));
SELECT setval(pg_get_serial_sequence('pharmacy.sales', 'sale_id'),
              (SELECT max(sale_id) FROM pharmacy.sales));
SELECT setval(pg_get_serial_sequence('pharmacy.sale_items', 'sale_item_id'),
              (SELECT max(sale_item_id) FROM pharmacy.sale_items));

COMMIT;

-- ============================================================================
-- Демонстрация срабатывания ограничений.
-- Каждый блок ожидает конкретную ошибку; если строка вставится, скрипт
-- завершится с ошибкой и тестовый пример будет считаться невалидным.
-- ============================================================================

DO $$
BEGIN
    BEGIN
        INSERT INTO pharmacy.manufacturers (name, country)
        VALUES ('Фармстандарт', 'Россия');
        RAISE EXCEPTION 'ОШИБКА: дубликат производителя был принят';
    EXCEPTION
        WHEN unique_violation THEN
            RAISE NOTICE 'OK 1/7: uq_manufacturers_name_country отклонил дубликат';
    END;
END;
$$;

DO $$
BEGIN
    BEGIN
        INSERT INTO pharmacy.batches
            (medicine_id, supplier_id, batch_number, manufacture_date,
             expiry_date, received_on, quantity_received, purchase_price)
        VALUES
            (1, 1, 'BAD-EXP', DATE '2026-05-01', DATE '2026-04-01',
             DATE '2026-05-01', 10, 100.00);
        RAISE EXCEPTION 'ОШИБКА: партия с истёкшим сроком раньше выпуска была принята';
    EXCEPTION
        WHEN check_violation THEN
            RAISE NOTICE 'OK 2/7: chk_batches_expiry_after_manufacture отклонил даты';
    END;
END;
$$;

DO $$
BEGIN
    BEGIN
        INSERT INTO pharmacy.sale_items (sale_id, batch_id, quantity, unit_price)
        VALUES (1, 1, 0, 320.00);
        RAISE EXCEPTION 'ОШИБКА: нулевое количество в позиции было принято';
    EXCEPTION
        WHEN check_violation THEN
            RAISE NOTICE 'OK 3/7: chk_sale_items_quantity_positive отклонил quantity = 0';
    END;
END;
$$;

DO $$
BEGIN
    BEGIN
        INSERT INTO pharmacy.medicines
            (name, category_id, manufacturer_id, dosage_form, dosage, list_price)
        VALUES ('Неизвестная категория', 999, 1, 'таблетки', '1 мг', 10.00);
        RAISE EXCEPTION 'ОШИБКА: ссылка на несуществующую категорию была принята';
    EXCEPTION
        WHEN foreign_key_violation THEN
            RAISE NOTICE 'OK 4/7: fk_medicines_category отклонил category_id = 999';
    END;
END;
$$;

DO $$
DECLARE
    v_sale_id integer;
BEGIN
    BEGIN
        INSERT INTO pharmacy.sales
            (receipt_number, customer_id, employee_id, sold_at, payment_method)
        VALUES
            ('R-TEST-NOPRESC', 1, 1, TIMESTAMPTZ '2026-12-02 10:00:00+03', 'cash')
        RETURNING sale_id INTO v_sale_id;

        INSERT INTO pharmacy.sale_items (sale_id, batch_id, quantity, unit_price)
        VALUES (v_sale_id, 1, 1, 320.00);

        RAISE EXCEPTION 'ОШИБКА: рецептурный препарат продан без рецепта';
    EXCEPTION
        WHEN check_violation THEN
            RAISE NOTICE 'OK 5/7: триггер отклонил продажу рецептурного препарата без рецепта';
    END;
END;
$$;

DO $$
DECLARE
    v_sale_id integer;
BEGIN
    BEGIN
        INSERT INTO pharmacy.sales
            (receipt_number, customer_id, employee_id, sold_at, payment_method)
        VALUES
            ('R-TEST-OVERSELL', 2, 1, TIMESTAMPTZ '2026-12-02 10:30:00+03', 'cash')
        RETURNING sale_id INTO v_sale_id;

        INSERT INTO pharmacy.sale_items (sale_id, batch_id, quantity, unit_price)
        VALUES (v_sale_id, 2, 1000, 180.00);

        RAISE EXCEPTION 'ОШИБКА: продажа больше остатка партии была принята';
    EXCEPTION
        WHEN check_violation THEN
            RAISE NOTICE 'OK 6/7: триггер отклонил продажу 1000 единиц из партии с остатком 150';
    END;
END;
$$;

DO $$
DECLARE
    v_sale_id integer;
BEGIN
    BEGIN
        INSERT INTO pharmacy.sales
            (receipt_number, customer_id, employee_id, prescription_id,
             sold_at, payment_method)
        VALUES
            ('R-TEST-EXPIRED', 3, 1, 3,
             TIMESTAMPTZ '2026-12-03 12:00:00+03', 'cash')
        RETURNING sale_id INTO v_sale_id;

        INSERT INTO pharmacy.sale_items (sale_id, batch_id, quantity, unit_price)
        VALUES (v_sale_id, 6, 1, 210.00);

        RAISE EXCEPTION 'ОШИБКА: продажа из просроченной партии была принята';
    EXCEPTION
        WHEN check_violation THEN
            RAISE NOTICE 'OK 7/7: триггер отклонил продажу из партии со сроком годности 2026-11-01';
    END;
END;
$$;

-- ----------------------------------------------------------------------------
-- Контрольные выборки после загрузки
-- ----------------------------------------------------------------------------
SELECT 'manufacturers' AS entity, count(*) AS rows FROM pharmacy.manufacturers
UNION ALL SELECT 'categories', count(*) FROM pharmacy.categories
UNION ALL SELECT 'medicines', count(*) FROM pharmacy.medicines
UNION ALL SELECT 'suppliers', count(*) FROM pharmacy.suppliers
UNION ALL SELECT 'batches', count(*) FROM pharmacy.batches
UNION ALL SELECT 'customers', count(*) FROM pharmacy.customers
UNION ALL SELECT 'employees', count(*) FROM pharmacy.employees
UNION ALL SELECT 'prescriptions', count(*) FROM pharmacy.prescriptions
UNION ALL SELECT 'prescription_items', count(*) FROM pharmacy.prescription_items
UNION ALL SELECT 'sales', count(*) FROM pharmacy.sales
UNION ALL SELECT 'sale_items', count(*) FROM pharmacy.sale_items
ORDER BY entity;

SELECT sale_id, receipt_number, customer_name, items_count, total_amount
FROM pharmacy.v_sales_totals
ORDER BY sale_id;

SELECT batch_id, medicine_name, expiry_date, quantity_received,
       quantity_sold, quantity_available
FROM pharmacy.v_batch_stock
ORDER BY batch_id;

