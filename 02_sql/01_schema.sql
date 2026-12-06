-- ============================================================================
-- Практическое задание 2. Схема БД «Аптека» (вариант 22)
-- Файл: 01_schema.sql
-- СУБД: PostgreSQL 16
-- Запуск: psql -U postgres -d course_db -v ON_ERROR_STOP=1 -f 01_schema.sql
-- Скрипт создаёт отдельную схему pharmacy, таблицы, ограничения,
-- индексы, триггеры и аналитические представления.
-- ============================================================================

BEGIN;

CREATE SCHEMA pharmacy;

SET search_path TO pharmacy, public;

-- ----------------------------------------------------------------------------
-- Справочник производителей лекарств
-- ----------------------------------------------------------------------------
CREATE TABLE manufacturers (
    manufacturer_id integer GENERATED ALWAYS AS IDENTITY,
    name            varchar(150) NOT NULL,
    country         varchar(80)  NOT NULL,
    inn             varchar(12),
    created_at      timestamptz  NOT NULL DEFAULT now(),
    CONSTRAINT pk_manufacturers PRIMARY KEY (manufacturer_id),
    CONSTRAINT uq_manufacturers_name_country UNIQUE (name, country),
    CONSTRAINT uq_manufacturers_inn UNIQUE (inn),
    CONSTRAINT chk_manufacturers_name_not_blank CHECK (btrim(name) <> '')
);

COMMENT ON TABLE manufacturers IS 'Производители лекарственных препаратов';

-- ----------------------------------------------------------------------------
-- Справочник категорий лекарств
-- ----------------------------------------------------------------------------
CREATE TABLE categories (
    category_id             integer GENERATED ALWAYS AS IDENTITY,
    name                    varchar(100) NOT NULL,
    description             text,
    requires_special_storage boolean     NOT NULL DEFAULT false,
    CONSTRAINT pk_categories PRIMARY KEY (category_id),
    CONSTRAINT uq_categories_name UNIQUE (name),
    CONSTRAINT chk_categories_name_not_blank CHECK (btrim(name) <> '')
);

COMMENT ON TABLE categories IS 'Терапевтические категории лекарств';

-- ----------------------------------------------------------------------------
-- Карточка лекарства (товарная позиция аптеки)
-- ----------------------------------------------------------------------------
CREATE TABLE medicines (
    medicine_id      integer GENERATED ALWAYS AS IDENTITY,
    name             varchar(200) NOT NULL,
    category_id      integer      NOT NULL,
    manufacturer_id  integer      NOT NULL,
    dosage_form      varchar(50)  NOT NULL,
    dosage           varchar(50)  NOT NULL,
    is_prescription  boolean      NOT NULL DEFAULT false,
    list_price       numeric(12,2) NOT NULL,
    min_stock        integer      NOT NULL DEFAULT 0,
    is_active        boolean      NOT NULL DEFAULT true,
    created_at       timestamptz  NOT NULL DEFAULT now(),
    CONSTRAINT pk_medicines PRIMARY KEY (medicine_id),
    CONSTRAINT uq_medicines_name_form_dosage_manufacturer
        UNIQUE (name, dosage_form, dosage, manufacturer_id),
    CONSTRAINT fk_medicines_category
        FOREIGN KEY (category_id) REFERENCES categories(category_id)
        ON UPDATE CASCADE ON DELETE RESTRICT,
    CONSTRAINT fk_medicines_manufacturer
        FOREIGN KEY (manufacturer_id) REFERENCES manufacturers(manufacturer_id)
        ON UPDATE CASCADE ON DELETE RESTRICT,
    CONSTRAINT chk_medicines_name_not_blank CHECK (btrim(name) <> ''),
    CONSTRAINT chk_medicines_list_price_nonnegative CHECK (list_price >= 0),
    CONSTRAINT chk_medicines_min_stock_nonnegative CHECK (min_stock >= 0)
);

COMMENT ON TABLE medicines IS 'Карточки лекарственных препаратов; цена каталога не является ценой продажи';

-- ----------------------------------------------------------------------------
-- Поставщики
-- ----------------------------------------------------------------------------
CREATE TABLE suppliers (
    supplier_id integer GENERATED ALWAYS AS IDENTITY,
    name        varchar(150) NOT NULL,
    inn         varchar(12),
    phone       varchar(30)  NOT NULL,
    email       varchar(150),
    is_active   boolean      NOT NULL DEFAULT true,
    created_at  timestamptz  NOT NULL DEFAULT now(),
    CONSTRAINT pk_suppliers PRIMARY KEY (supplier_id),
    CONSTRAINT uq_suppliers_name UNIQUE (name),
    CONSTRAINT uq_suppliers_inn UNIQUE (inn),
    CONSTRAINT uq_suppliers_phone UNIQUE (phone),
    CONSTRAINT chk_suppliers_name_not_blank CHECK (btrim(name) <> ''),
    CONSTRAINT chk_suppliers_phone_format
        CHECK (phone ~ '^\+?[0-9][0-9 ()\-]{6,29}$')
);

COMMENT ON TABLE suppliers IS 'Поставщики партий лекарств';

-- ----------------------------------------------------------------------------
-- Партии: срок годности относится именно к партии, а не к лекарству
-- ----------------------------------------------------------------------------
CREATE TABLE batches (
    batch_id         integer GENERATED ALWAYS AS IDENTITY,
    medicine_id      integer      NOT NULL,
    supplier_id      integer      NOT NULL,
    batch_number     varchar(50)  NOT NULL,
    manufacture_date date         NOT NULL,
    expiry_date      date         NOT NULL,
    received_on      date         NOT NULL DEFAULT current_date,
    quantity_received integer     NOT NULL,
    purchase_price   numeric(12,2) NOT NULL,
    storage_location varchar(50),
    CONSTRAINT pk_batches PRIMARY KEY (batch_id),
    CONSTRAINT uq_batches_medicine_number UNIQUE (medicine_id, batch_number),
    CONSTRAINT fk_batches_medicine
        FOREIGN KEY (medicine_id) REFERENCES medicines(medicine_id)
        ON UPDATE CASCADE ON DELETE RESTRICT,
    CONSTRAINT fk_batches_supplier
        FOREIGN KEY (supplier_id) REFERENCES suppliers(supplier_id)
        ON UPDATE CASCADE ON DELETE RESTRICT,
    CONSTRAINT chk_batches_expiry_after_manufacture CHECK (expiry_date > manufacture_date),
    CONSTRAINT chk_batches_received_before_expiry CHECK (received_on <= expiry_date),
    CONSTRAINT chk_batches_quantity_positive CHECK (quantity_received > 0),
    CONSTRAINT chk_batches_purchase_price_positive CHECK (purchase_price > 0)
);

COMMENT ON TABLE batches IS 'Партии товара; срок годности и закупочная цена хранятся на уровне партии';

-- ----------------------------------------------------------------------------
-- Клиенты аптеки
-- ----------------------------------------------------------------------------
CREATE TABLE customers (
    customer_id    integer GENERATED ALWAYS AS IDENTITY,
    full_name      varchar(150) NOT NULL,
    phone          varchar(30)  NOT NULL,
    email          varchar(150),
    birth_date     date,
    loyalty_points integer      NOT NULL DEFAULT 0,
    created_at     timestamptz  NOT NULL DEFAULT now(),
    CONSTRAINT pk_customers PRIMARY KEY (customer_id),
    CONSTRAINT uq_customers_phone UNIQUE (phone),
    CONSTRAINT uq_customers_email UNIQUE (email),
    CONSTRAINT chk_customers_name_not_blank CHECK (btrim(full_name) <> ''),
    CONSTRAINT chk_customers_phone_format
        CHECK (phone ~ '^\+?[0-9][0-9 ()\-]{6,29}$'),
    CONSTRAINT chk_customers_birth_date CHECK (birth_date IS NULL OR birth_date > DATE '1900-01-01'),
    CONSTRAINT chk_customers_loyalty_nonnegative CHECK (loyalty_points >= 0)
);

COMMENT ON TABLE customers IS 'Клиенты аптеки; продажа без клиента допускается';

-- ----------------------------------------------------------------------------
-- Сотрудники аптеки
-- ----------------------------------------------------------------------------
CREATE TABLE employees (
    employee_id integer GENERATED ALWAYS AS IDENTITY,
    full_name   varchar(150) NOT NULL,
    position    varchar(30)  NOT NULL,
    phone       varchar(30)  NOT NULL,
    email       varchar(150),
    hired_on    date         NOT NULL,
    is_active   boolean      NOT NULL DEFAULT true,
    CONSTRAINT pk_employees PRIMARY KEY (employee_id),
    CONSTRAINT uq_employees_phone UNIQUE (phone),
    CONSTRAINT uq_employees_email UNIQUE (email),
    CONSTRAINT chk_employees_name_not_blank CHECK (btrim(full_name) <> ''),
    CONSTRAINT chk_employees_position
        CHECK (position IN ('pharmacist', 'cashier', 'manager', 'storekeeper')),
    CONSTRAINT chk_employees_phone_format
        CHECK (phone ~ '^\+?[0-9][0-9 ()\-]{6,29}$')
);

COMMENT ON TABLE employees IS 'Сотрудники аптеки, оформляющие продажи';

-- ----------------------------------------------------------------------------
-- Рецепты
-- ----------------------------------------------------------------------------
CREATE TABLE prescriptions (
    prescription_id     integer GENERATED ALWAYS AS IDENTITY,
    prescription_number varchar(30) NOT NULL,
    customer_id         integer     NOT NULL,
    doctor_name         varchar(150) NOT NULL,
    clinic_name         varchar(150),
    issued_on           date        NOT NULL,
    valid_until         date        NOT NULL,
    status              varchar(20) NOT NULL DEFAULT 'active',
    created_at          timestamptz NOT NULL DEFAULT now(),
    CONSTRAINT pk_prescriptions PRIMARY KEY (prescription_id),
    CONSTRAINT uq_prescriptions_number UNIQUE (prescription_number),
    CONSTRAINT fk_prescriptions_customer
        FOREIGN KEY (customer_id) REFERENCES customers(customer_id)
        ON UPDATE CASCADE ON DELETE RESTRICT,
    CONSTRAINT chk_prescriptions_validity CHECK (valid_until >= issued_on),
    CONSTRAINT chk_prescriptions_status
        CHECK (status IN ('active', 'used', 'expired', 'cancelled'))
);

COMMENT ON TABLE prescriptions IS 'Рецепты клиентов; рецептурный препарат отпускается только по действующему рецепту';

-- ----------------------------------------------------------------------------
-- Позиции рецепта: ассоциативная сущность «рецепт — лекарство» (M:N)
-- ----------------------------------------------------------------------------
CREATE TABLE prescription_items (
    prescription_id     integer NOT NULL,
    medicine_id         integer NOT NULL,
    quantity            integer NOT NULL DEFAULT 1,
    dosage_instructions text,
    CONSTRAINT pk_prescription_items PRIMARY KEY (prescription_id, medicine_id),
    CONSTRAINT fk_prescription_items_prescription
        FOREIGN KEY (prescription_id) REFERENCES prescriptions(prescription_id)
        ON UPDATE CASCADE ON DELETE CASCADE,
    CONSTRAINT fk_prescription_items_medicine
        FOREIGN KEY (medicine_id) REFERENCES medicines(medicine_id)
        ON UPDATE CASCADE ON DELETE RESTRICT,
    CONSTRAINT chk_prescription_items_quantity_positive CHECK (quantity > 0)
);

COMMENT ON TABLE prescription_items IS 'Состав рецепта; связь многие-ко-многим между рецептами и лекарствами';

-- ----------------------------------------------------------------------------
-- Продажи (чек)
-- ----------------------------------------------------------------------------
CREATE TABLE sales (
    sale_id          integer GENERATED ALWAYS AS IDENTITY,
    receipt_number   varchar(30) NOT NULL,
    customer_id      integer,
    employee_id      integer     NOT NULL,
    prescription_id  integer,
    sold_at          timestamptz NOT NULL DEFAULT now(),
    payment_method   varchar(20) NOT NULL,
    status           varchar(20) NOT NULL DEFAULT 'completed',
    created_at       timestamptz NOT NULL DEFAULT now(),
    CONSTRAINT pk_sales PRIMARY KEY (sale_id),
    CONSTRAINT uq_sales_receipt_number UNIQUE (receipt_number),
    CONSTRAINT fk_sales_customer
        FOREIGN KEY (customer_id) REFERENCES customers(customer_id)
        ON UPDATE CASCADE ON DELETE SET NULL,
    CONSTRAINT fk_sales_employee
        FOREIGN KEY (employee_id) REFERENCES employees(employee_id)
        ON UPDATE CASCADE ON DELETE RESTRICT,
    CONSTRAINT fk_sales_prescription
        FOREIGN KEY (prescription_id) REFERENCES prescriptions(prescription_id)
        ON UPDATE CASCADE ON DELETE RESTRICT,
    CONSTRAINT chk_sales_payment_method
        CHECK (payment_method IN ('cash', 'card', 'online')),
    CONSTRAINT chk_sales_status
        CHECK (status IN ('completed', 'returned', 'cancelled')),
    CONSTRAINT chk_sales_prescription_requires_customer
        CHECK (prescription_id IS NULL OR customer_id IS NOT NULL)
);

COMMENT ON TABLE sales IS 'Чеки продаж; цена продажи фиксируется в позициях чека';

-- ----------------------------------------------------------------------------
-- Позиции продажи: ассоциативная сущность «чек — партия» (M:N)
-- ----------------------------------------------------------------------------
CREATE TABLE sale_items (
    sale_item_id     integer GENERATED ALWAYS AS IDENTITY,
    sale_id          integer      NOT NULL,
    batch_id         integer      NOT NULL,
    quantity         integer      NOT NULL,
    unit_price       numeric(12,2) NOT NULL,
    discount_percent numeric(5,2)  NOT NULL DEFAULT 0,
    line_total       numeric(14,2) GENERATED ALWAYS AS
        (round(quantity * unit_price * (1 - discount_percent / 100.0), 2)) STORED,
    CONSTRAINT pk_sale_items PRIMARY KEY (sale_item_id),
    CONSTRAINT uq_sale_items_sale_batch UNIQUE (sale_id, batch_id),
    CONSTRAINT fk_sale_items_sale
        FOREIGN KEY (sale_id) REFERENCES sales(sale_id)
        ON UPDATE CASCADE ON DELETE CASCADE,
    CONSTRAINT fk_sale_items_batch
        FOREIGN KEY (batch_id) REFERENCES batches(batch_id)
        ON UPDATE CASCADE ON DELETE RESTRICT,
    CONSTRAINT chk_sale_items_quantity_positive CHECK (quantity > 0),
    CONSTRAINT chk_sale_items_unit_price_positive CHECK (unit_price > 0),
    CONSTRAINT chk_sale_items_discount_range CHECK (discount_percent BETWEEN 0 AND 100)
);

COMMENT ON TABLE sale_items IS 'Позиции чека; связь многие-ко-многим между продажами и партиями';

-- ----------------------------------------------------------------------------
-- Индексы. Уникальные ограничения уже создают индексы по своим ведущим
-- колонкам, поэтому дублирующие индексы не создаются.
-- ----------------------------------------------------------------------------
CREATE INDEX ix_medicines_category ON medicines (category_id);
CREATE INDEX ix_medicines_manufacturer ON medicines (manufacturer_id);
-- Поддерживает поиск препарата без учёта регистра: lower(name) LIKE 'амок%'.
CREATE INDEX ix_medicines_name_lower ON medicines (lower(name) text_pattern_ops);
-- Поддерживает список рецептурных препаратов в наличии.
CREATE INDEX ix_medicines_active_prescription ON medicines (is_prescription) WHERE is_active;
CREATE INDEX ix_batches_supplier ON batches (supplier_id);
-- Поддерживает контроль сроков годности и отчёт по просроченным партиям.
CREATE INDEX ix_batches_expiry ON batches (expiry_date);
CREATE INDEX ix_prescriptions_customer ON prescriptions (customer_id);
CREATE INDEX ix_prescription_items_medicine ON prescription_items (medicine_id);
CREATE INDEX ix_sales_customer ON sales (customer_id);
CREATE INDEX ix_sales_employee ON sales (employee_id);
CREATE INDEX ix_sales_prescription ON sales (prescription_id);
-- Поддерживает отчёты и выборки за период.
CREATE INDEX ix_sales_sold_at ON sales (sold_at);
CREATE INDEX ix_sale_items_batch ON sale_items (batch_id);

-- ----------------------------------------------------------------------------
-- Представление остатков по партиям
-- ----------------------------------------------------------------------------
CREATE VIEW v_batch_stock AS
SELECT b.batch_id,
       b.batch_number,
       m.medicine_id,
       m.name AS medicine_name,
       m.is_prescription,
       b.expiry_date,
       b.quantity_received,
       COALESCE(x.quantity_sold, 0) AS quantity_sold,
       b.quantity_received - COALESCE(x.quantity_sold, 0) AS quantity_available
FROM batches AS b
JOIN medicines AS m ON m.medicine_id = b.medicine_id
LEFT JOIN LATERAL (
    SELECT sum(si.quantity) AS quantity_sold
    FROM sale_items AS si
    JOIN sales AS s ON s.sale_id = si.sale_id
    WHERE si.batch_id = b.batch_id
      AND s.status = 'completed'
) AS x ON true;

COMMENT ON VIEW v_batch_stock IS 'Остаток каждой партии с учётом только завершённых продаж';

-- ----------------------------------------------------------------------------
-- Представление итогов по чеку
-- ----------------------------------------------------------------------------
CREATE VIEW v_sales_totals AS
SELECT s.sale_id,
       s.receipt_number,
       s.sold_at,
       s.status,
       c.full_name AS customer_name,
       e.full_name AS employee_name,
       count(si.sale_item_id) AS lines_count,
       COALESCE(sum(si.quantity), 0) AS items_count,
       COALESCE(sum(si.line_total), 0)::numeric(14,2) AS total_amount
FROM sales AS s
JOIN employees AS e ON e.employee_id = s.employee_id
LEFT JOIN customers AS c ON c.customer_id = s.customer_id
LEFT JOIN sale_items AS si ON si.sale_id = s.sale_id
GROUP BY s.sale_id, s.receipt_number, s.sold_at, s.status, c.full_name, e.full_name;

COMMENT ON VIEW v_sales_totals IS 'Итоговая сумма чека, рассчитанная из позиций';

-- ----------------------------------------------------------------------------
-- Триггер: проверка партии, срока годности, остатка и рецепта.
-- Эти правила нельзя выразить только декларативными CHECK-ограничениями.
-- ----------------------------------------------------------------------------
CREATE FUNCTION fn_sale_items_validate() RETURNS trigger
LANGUAGE plpgsql
AS $$
DECLARE
    v_medicine_id     integer;
    v_expiry_date     date;
    v_quantity_total  integer;
    v_sale_date       date;
    v_customer_id     integer;
    v_prescription_id integer;
    v_is_prescription boolean;
    v_quantity_sold   integer;
    v_prescription_ok boolean;
BEGIN
    SELECT b.medicine_id, b.expiry_date, b.quantity_received
      INTO v_medicine_id, v_expiry_date, v_quantity_total
      FROM batches AS b
     WHERE b.batch_id = NEW.batch_id;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Партия % не найдена', NEW.batch_id
            USING ERRCODE = 'foreign_key_violation';
    END IF;

    SELECT s.sold_at::date, s.customer_id, s.prescription_id
      INTO v_sale_date, v_customer_id, v_prescription_id
      FROM sales AS s
     WHERE s.sale_id = NEW.sale_id;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Продажа % не найдена', NEW.sale_id
            USING ERRCODE = 'foreign_key_violation';
    END IF;

    IF v_expiry_date < v_sale_date THEN
        RAISE EXCEPTION 'Партия % просрочена: срок годности %, дата продажи %',
            NEW.batch_id, v_expiry_date, v_sale_date
            USING ERRCODE = 'check_violation';
    END IF;

    SELECT COALESCE(sum(si.quantity), 0)
      INTO v_quantity_sold
      FROM sale_items AS si
      JOIN sales AS s ON s.sale_id = si.sale_id
     WHERE si.batch_id = NEW.batch_id
       AND si.sale_item_id <> COALESCE(NEW.sale_item_id, -1)
       AND s.status = 'completed';

    IF v_quantity_sold + NEW.quantity > v_quantity_total THEN
        RAISE EXCEPTION 'Недостаточно товара в партии %: получено %, уже продано %, запрошено %',
            NEW.batch_id, v_quantity_total, v_quantity_sold, NEW.quantity
            USING ERRCODE = 'check_violation';
    END IF;

    SELECT m.is_prescription
      INTO v_is_prescription
      FROM medicines AS m
     WHERE m.medicine_id = v_medicine_id;

    IF v_is_prescription THEN
        IF v_prescription_id IS NULL THEN
            RAISE EXCEPTION 'Препарат % рецептурный: продажа без рецепта запрещена', v_medicine_id
                USING ERRCODE = 'check_violation';
        END IF;

        SELECT EXISTS (
            SELECT 1
            FROM prescriptions AS p
            JOIN prescription_items AS pi
              ON pi.prescription_id = p.prescription_id
            WHERE p.prescription_id = v_prescription_id
              AND pi.medicine_id = v_medicine_id
              AND p.status = 'active'
              AND v_sale_date BETWEEN p.issued_on AND p.valid_until
              AND (v_customer_id IS NULL OR p.customer_id = v_customer_id)
        )
        INTO v_prescription_ok;

        IF NOT v_prescription_ok THEN
            RAISE EXCEPTION 'Рецепт % не покрывает препарат % на дату % или не принадлежит клиенту',
                v_prescription_id, v_medicine_id, v_sale_date
                USING ERRCODE = 'check_violation';
        END IF;
    END IF;

    RETURN NEW;
END;
$$;

COMMENT ON FUNCTION fn_sale_items_validate() IS
    'Проверяет партию, срок годности, остаток и наличие действующего рецепта';

CREATE TRIGGER trg_sale_items_validate
BEFORE INSERT OR UPDATE OF sale_id, batch_id, quantity
ON sale_items
FOR EACH ROW
EXECUTE FUNCTION fn_sale_items_validate();

COMMIT;
