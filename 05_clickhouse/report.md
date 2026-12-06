<div class="title-page">

<div class="course">Базы данных и язык структурированных запросов</div>

<h1>Практическое задание 5</h1>

<h2>Витрина в ClickHouse через PostgreSQL Engine</h2>

<div class="meta">
Вариант 22 — «Аптека»<br>
Новиков Никита Сергеевич, группа М8О-104-СВ<br>
Дата выполнения: 04.12.2026
</div>

</div>

<div class="pagebreak"></div>

# 1. Цель работы

Научиться подключать ClickHouse к таблицам PostgreSQL через движок `PostgreSQL Engine`, переносить выборку в локальные таблицы `MergeTree`, формировать аналитическую витрину продаж по дням и категориям и проверять её согласованность с источником.

Задачи:

* развернуть PostgreSQL 16 и ClickHouse 24.8 в одном compose-проекте;
* создать схему интернет-магазина и ограниченного пользователя `clickhouse_reader` только для чтения;
* создать в ClickHouse таблицы `pg_products` и `pg_orders` с `ENGINE = PostgreSQL`;
* создать локальный факт `fact_orders` и витрину `mart_daily_category` на `ReplacingMergeTree`;
* выполнить первичную загрузку, исключив отменённые заказы;
* добавить заказ, обновить витрину и подтвердить изменение показателей;
* сверить число заказов, единиц и выручку между PostgreSQL и ClickHouse;
* проверить метаданные, физические части и идемпотентность повторного refresh.

<div class="wide-page" markdown="1">

# 2. Схема потоков данных

![Схема потоков данных](architecture.png)

</div>

Слои решения:

| Слой | Объект | Назначение |
|---|---|---|
| Источник | `shop.app.customers`, `app.products`, `app.orders` | Операционные данные PostgreSQL |
| Интеграция | `analytics.pg_products`, `analytics.pg_orders` | Удалённое чтение через `PostgreSQL Engine` |
| Локальный факт | `analytics.fact_orders` | Денормализованные строки заказов в `ReplacingMergeTree` |
| Витрина | `analytics.mart_daily_category` | Заказы, единицы и выручка по дате и категории |
| Проверка | Агрегаты PostgreSQL и ClickHouse | Контроль полноты и сумм |

Ключевая особенность: `PostgreSQL Engine` — это не CDC и не автоматическая подписка. Запрос к `pg_orders` обращается к PostgreSQL в момент выполнения, а локальные таблицы ClickHouse не обновляются сами. Поэтому в работе реализован явный повторяемый refresh.

# 3. Исходная модель PostgreSQL

В учебной модели каждый заказ содержит один товар — это упрощает сверку. Цена продажи хранится в заказе отдельно от текущей цены каталога.

```sql
CREATE SCHEMA app;

CREATE TABLE app.customers (
    customer_id integer PRIMARY KEY,
    email       varchar(150) NOT NULL UNIQUE,
    full_name   varchar(150) NOT NULL
);

CREATE TABLE app.products (
    product_id   integer PRIMARY KEY,
    product_name text NOT NULL,
    category     text NOT NULL,
    list_price   numeric(12,2) NOT NULL
        CONSTRAINT chk_products_price_positive CHECK (list_price > 0)
);

CREATE TABLE app.orders (
    order_id    integer PRIMARY KEY,
    customer_id integer NOT NULL REFERENCES app.customers(customer_id),
    product_id  integer NOT NULL REFERENCES app.products(product_id),
    quantity    integer NOT NULL
        CONSTRAINT chk_orders_quantity_positive CHECK (quantity > 0),
    unit_price  numeric(12,2) NOT NULL
        CONSTRAINT chk_orders_price_positive CHECK (unit_price > 0),
    ordered_at  timestamp NOT NULL,
    status      varchar(20) NOT NULL
        CONSTRAINT chk_orders_status CHECK (status IN ('paid', 'cancelled'))
);
```

В данных восемь заказов, из них семь оплачены. Отменённый заказ `1005` нужен для проверки фильтра `status = 'paid'`.

Пользователь для ClickHouse имеет минимальные права:

```sql
CREATE USER clickhouse_reader WITH PASSWORD 'clickhouse_pass';
GRANT CONNECT ON DATABASE shop TO clickhouse_reader;
GRANT USAGE ON SCHEMA app TO clickhouse_reader;
GRANT SELECT ON ALL TABLES IN SCHEMA app TO clickhouse_reader;
ALTER DEFAULT PRIVILEGES IN SCHEMA app
    GRANT SELECT ON TABLES TO clickhouse_reader;
```

# 4. Конфигурация стенда

`compose.yaml` поднимает два сервиса в одной сети. PostgreSQL доступен с хоста на порту `5435`, ClickHouse — на `8123` (HTTP) и `9000` (native TCP). Внутри сети ClickHouse обращается к PostgreSQL по адресу `postgres:5432`.

```yaml
services:
  postgres:
    image: postgres:16
    container_name: ch-lab-postgres
    environment:
      POSTGRES_DB: shop
      POSTGRES_USER: postgres
      POSTGRES_PASSWORD: postgres_pass
    ports:
      - "5435:5432"
    volumes:
      - postgres_data:/var/lib/postgresql/data
      - ./postgres-init:/docker-entrypoint-initdb.d:ro
    healthcheck:
      test: ["CMD-SHELL", "pg_isready -U postgres -d shop"]
      interval: 5s
      timeout: 5s
      retries: 12

  clickhouse:
    image: clickhouse/clickhouse-server:24.8
    container_name: ch-lab-clickhouse
    ports:
      - "8123:8123"
      - "9000:9000"
    volumes:
      - clickhouse_data:/var/lib/clickhouse
    depends_on:
      postgres:
        condition: service_healthy
    healthcheck:
      test: ["CMD", "clickhouse-client", "--query", "SELECT 1"]
      interval: 5s
      timeout: 5s
      retries: 20
```

# 5. Запуск и проверка источника

```bash
docker compose up -d
docker compose ps
```

![Скриншот 1. PostgreSQL и ClickHouse запущены и healthy](screenshots/01_compose_ps.png)

*Что доказывает скриншот:* оба контейнера запущены, прошли healthcheck; PostgreSQL проброшен на `5435`, ClickHouse — на `8123` и `9000`.

Контрольные агрегаты источника:

```sql
SELECT status,
       count(*) AS orders_cnt,
       sum(quantity) AS items_sold,
       sum(quantity * unit_price) AS revenue
FROM app.orders
GROUP BY status
ORDER BY status;
```

![Скриншот 2. Агрегаты PostgreSQL по статусам](screenshots/02_pg_aggregates.png)

*Что доказывает скриншот:* до построения витрины зафиксирован контрольный результат: `paid` — 7 заказов, 10 единиц, 244000.00; `cancelled` — 1 заказ, 1 единица, 6000.00. Версия ClickHouse — `24.8.14.39`.

# 6. Таблицы PostgreSQL Engine

Создаются удалённые представления таблиц PostgreSQL. Последний аргумент `app` — схема источника.

```sql
CREATE DATABASE IF NOT EXISTS analytics;

CREATE TABLE IF NOT EXISTS analytics.pg_products
(
    product_id   Int32,
    product_name String,
    category     String,
    list_price   Decimal(12, 2)
)
ENGINE = PostgreSQL(
    'postgres:5432', 'shop', 'products',
    'clickhouse_reader', 'clickhouse_pass', 'app'
);

CREATE TABLE IF NOT EXISTS analytics.pg_orders
(
    order_id    Int32,
    customer_id Int32,
    product_id  Int32,
    quantity    Int32,
    unit_price  Decimal(12, 2),
    ordered_at  DateTime,
    status      String
)
ENGINE = PostgreSQL(
    'postgres:5432', 'shop', 'orders',
    'clickhouse_reader', 'clickhouse_pass', 'app'
);
```

![Скриншот 3. Определения pg_products и pg_orders и чтение через Engine](screenshots/03_engine_tables.png)

*Что доказывает скриншот:* обе таблицы созданы с `ENGINE = PostgreSQL`; пароль в `SHOW CREATE TABLE` скрыт как `[HIDDEN]`; `SELECT count()` возвращает 8 строк, а `pg_products` — все пять товаров. Данные физически остаются в PostgreSQL.

![Скриншот 4. Соединение заказов с товарами через Engine](screenshots/04_engine_join.png)

*Что доказывает скриншот:* запрос с `JOIN` между `pg_orders` и `pg_products` выполняется в ClickHouse, но каждое обращение к этим таблицам транслируется в SQL к PostgreSQL. Видны все 8 заказов с категориями и статусами.

# 7. Локальный факт и витрина

Локальный факт денормализует заказ: категория добавляется из `products`, выручка считается как `quantity × unit_price`. Ключ замены факта — `order_id`, ключ витрины — пара `(order_date, category)`.

```sql
CREATE TABLE IF NOT EXISTS analytics.fact_orders
(
    order_id    Int32,
    customer_id Int32,
    product_id  Int32,
    category    String,
    quantity    Int32,
    revenue     Decimal(18, 2),
    ordered_at  DateTime,
    status      String,
    loaded_at   DateTime64(6)
)
ENGINE = ReplacingMergeTree(loaded_at)
PARTITION BY toYYYYMM(ordered_at)
ORDER BY order_id;

CREATE TABLE IF NOT EXISTS analytics.mart_daily_category
(
    order_date Date,
    category   String,
    orders_cnt UInt64,
    items_sold UInt64,
    revenue    Decimal(18, 2),
    loaded_at  DateTime64(6)
)
ENGINE = ReplacingMergeTree(loaded_at)
PARTITION BY toYYYYMM(order_date)
ORDER BY (order_date, category);
```

![Скриншот 5. Факт и витрина на ReplacingMergeTree](screenshots/05_mart_create.png)

*Что доказывает скриншот:* у `fact_orders` ключ замены `order_id`, у витрины — `(order_date, category)`; обе таблицы используют `ReplacingMergeTree(loaded_at)` и партиционированы по месяцам.

# 8. Первичная загрузка

```sql
INSERT INTO analytics.fact_orders
    (order_id, customer_id, product_id, category,
     quantity, revenue, ordered_at, status, loaded_at)
SELECT
    o.order_id, o.customer_id, o.product_id, p.category, o.quantity,
    CAST(o.quantity * o.unit_price AS Decimal(18, 2)) AS revenue,
    o.ordered_at, o.status, now64(6) AS loaded_at
FROM analytics.pg_orders AS o
INNER JOIN analytics.pg_products AS p
    ON o.product_id = p.product_id;

INSERT INTO analytics.mart_daily_category
    (order_date, category, orders_cnt, items_sold, revenue, loaded_at)
SELECT
    toDate(ordered_at) AS order_date,
    category,
    uniqExact(order_id) AS orders_cnt,
    toUInt64(sum(quantity)) AS items_sold,
    CAST(sum(revenue) AS Decimal(18, 2)) AS revenue,
    now64(6) AS loaded_at
FROM analytics.fact_orders FINAL
WHERE status = 'paid'
GROUP BY order_date, category;
```

Сначала обновляется факт, затем витрина читает последние версии строк факта. Оба `INSERT` выполняются в одной сессии `clickhouse-client`.

![Скриншот 6. Первичная витрина по датам и категориям](screenshots/06_mart_initial.png)

*Что доказывает скриншот:* факт содержит 8 строк, из них 7 оплаченных; витрина содержит 7 строк по датам и категориям; итоги по категориям — Мониторы 1/2/36000.00, Ноутбуки 2/2/179000.00, Периферия 4/6/29000.00.

# 9. Сверка с источником

```sql
-- PostgreSQL
SELECT count(*) AS orders_cnt,
       sum(quantity) AS items_sold,
       sum(quantity * unit_price) AS revenue
FROM app.orders WHERE status = 'paid';

-- ClickHouse
SELECT sum(orders_cnt) AS orders_cnt,
       sum(items_sold) AS items_sold,
       sum(revenue) AS revenue
FROM analytics.mart_daily_category FINAL;
```

![Скриншот 7. Независимая сверка PostgreSQL и ClickHouse](screenshots/07_reconciliation.png)

*Что доказывает скриншот:* обе выборки дают одинаковый результат — 7 заказов, 10 единиц, 244000.00. Витрина согласована с источником, отменённый заказ `1005` в показатели не попал.

# 10. Добавление заказа и обновление витрины

В PostgreSQL добавлен оплаченный заказ `1009` на две гарнитуры по 5500.00:

```sql
INSERT INTO app.orders VALUES
    (1009, 1, 5, 2, 5500.00, '2026-01-16 18:00', 'paid');
```

`PostgreSQL Engine` сразу видит новую строку, потому что выполняет новый запрос к источнику. Локальные `fact_orders` и `mart_daily_category` остаются прежними до refresh.

![Скриншот 8. Новый заказ виден через Engine, но ещё не в витрине](screenshots/08_before_refresh.png)

*Что доказывает скриншот:* `pg_orders` возвращает 9 строк, а локальный факт по-прежнему содержит 8 строк, витрина — 7 заказов / 10 единиц / 244000.00. Это наглядно показывает разницу между удалённым чтением и локальной витриной.

После повторного выполнения `02_refresh.sql`:

![Скриншот 9. Витрина после refresh](screenshots/09_after_refresh.png)

*Что доказывает скриншот:* появилась строка `2026-01-16 / Периферия` — 1 заказ, 2 единицы, 11000.00; итог по Периферии — 5 заказов, 8 единиц, 40000.00; вся витрина — 8 заказов, 12 единиц, 255000.00; факт — 9 строк, из них 8 оплаченных. Те же значения даёт PostgreSQL.

# 11. Идемпотентность повторного refresh

Повторный refresh без нового заказа не меняет логические показатели:

![Скриншот 10. Повторный refresh не меняет итоги](screenshots/10_idempotency.png)

*Что доказывает скриншот:* после третьего запуска `02_refresh.sql` итог остаётся 8 / 12 / 255000.00, факт — 9 строк. `ReplacingMergeTree` заменяет строки по ключу и `loaded_at`, поэтому повторная загрузка идемпотентна. Физическое число строк и частей при этом может временно расти — это нормально.

# 12. Метаданные и физические части

```sql
SELECT database, name, engine
FROM system.tables
WHERE database = 'analytics'
ORDER BY name;

SELECT table,
       sum(rows) AS rows_in_parts,
       count() AS parts
FROM system.parts
WHERE database = 'analytics' AND active
GROUP BY table
ORDER BY table;
```

![Скриншот 11. Метаданные и физические части](screenshots/11_metadata.png)

*Что доказывает скриншот:* `pg_products` и `pg_orders` имеют движок `PostgreSQL`, `fact_orders` и `mart_daily_category` — `ReplacingMergeTree`. В `system.parts` у факта 26 физических строк в 3 частях, у витрины — 23 строки в 3 частях, хотя логически после `FINAL` остаётся 9 и 8 строк соответственно. Разница возникает из-за трёх загрузок: старые версии ещё не слиты фоновым merge, а `FINAL` отбрасывает их при чтении.

# 13. Ограничения решения

* Полная перезагрузка выбрана для наглядности. На больших объёмах нужна загрузка по watermark или изменённым партициям.
* `PostgreSQL Engine` не отслеживает изменения: без refresh витрина отстаёт от источника.
* `ReplacingMergeTree` не удаляет строки физически и не гарантирует немедленное слияние; для корректного чтения обязателен `FINAL`.
* Удаления в источнике не переносятся автоматически: при полной перезагрузке они исчезнут из факта только вместе со старыми версиями, поэтому для промышленного контура нужен отдельный учёт удалений.
* `OPTIMIZE TABLE ... FINAL` не должен быть обязательным шагом каждого обновления.
* Пароль `clickhouse_reader` в учебном стенде хранится открыто; в промышленной эксплуатации используются секреты и сетевые ограничения.

# 14. Ответы на контрольные вопросы

**1. В какой момент `PostgreSQL Engine` обращается к источнику и где физически хранятся данные `pg_orders`?**

При каждом выполнении запроса к `analytics.pg_orders`. ClickHouse не хранит эти строки локально: он формирует SQL и отправляет его в PostgreSQL, а результат читает как поток. Поэтому `pg_orders` всегда отражает текущее состояние источника, но зависит от доступности PostgreSQL и прав `clickhouse_reader`.

**2. Почему после `INSERT` в PostgreSQL витрина не изменилась до повторного refresh?**

Потому что локальные `fact_orders` и `mart_daily_category` — обычные таблицы `MergeTree`, а не материализованные представления над `PostgreSQL Engine`. Новый заказ виден только при чтении `pg_orders`; чтобы попасть в факт и витрину, он должен быть перенесён явными `INSERT ... SELECT` из `02_refresh.sql`.

**3. Какую задачу решает `ReplacingMergeTree(loaded_at)` и почему нужен `FINAL`?**

Движок хранит несколько версий строки с одним ключом и при слиянии оставляет версию с максимальным `loaded_at`. Слияние выполняется в фоне и не сразу, поэтому чтение без `FINAL` может вернуть и старые, и новые версии. `FINAL` заставляет ClickHouse применить замену на этапе чтения и вернуть логически корректный результат.

**4. Чем `PARTITION BY` отличается от `ORDER BY` в таблицах `MergeTree`?**

`PARTITION BY` делит данные на независимые физические части по значению выражения (например, по месяцу). Это ускоряет удаление и загрузку целых партиций. `ORDER BY` задаёт сортировку внутри части и одновременно ключ, по которому `ReplacingMergeTree` определяет одинаковые строки. В работе партиции — месяцы, а ключи замены — `order_id` и `(order_date, category)`.

**5. Почему для выручки используется `unit_price` из заказа, а не `list_price` из каталога?**

`list_price` — текущая справочная цена каталога, она может измениться после продажи. `unit_price` фиксирует фактическую цену на момент заказа, поэтому только она даёт корректную историческую выручку. Например, заказ `1007` продан по 89000.00 при каталоге 90000.00.

**6. Какие изменения потребуются для инкрементальной загрузки большого объёма данных?**

Нужны: водяной знак по `ordered_at` или `order_id`; загрузка только новых и изменённых строк; обработка удалений и поздних изменений; разделение партиций и батчей; контроль ошибок и повторных попыток; мониторинг отставания; при необходимости — специализированный CDC/ETL-конвейер вместо полной перезагрузки.

# 15. Вывод

В работе построен полный аналитический контур: PostgreSQL хранит операционные заказы, ClickHouse читает их через `PostgreSQL Engine`, локальный факт `fact_orders` денормализует данные, а витрина `mart_daily_category` агрегирует оплаченные продажи по дням и категориям. Первичная сверка дала 7 заказов, 10 единиц и 244000.00 на обоих узлах. После добавления заказа `1009` удалённое чтение сразу показало 9 строк, а витрина обновилась только после явного refresh и дала 8 заказов, 12 единиц и 255000.00. Повторный refresh подтвердил идемпотентность, а `system.parts` показал разницу между логическими строками после `FINAL` и физическими версиями в частях.

# Приложение. Файлы

| Файл | Содержание |
|---|---|
| `compose.yaml` | PostgreSQL 16 и ClickHouse 24.8 в одной сети |
| `postgres-init/01_init.sql` | Схема `app`, таблицы, данные, пользователь `clickhouse_reader` |
| `clickhouse/01_engine_and_mart.sql` | `PostgreSQL Engine`, `fact_orders`, `mart_daily_category` |
| `clickhouse/02_refresh.sql` | Повторяемая загрузка факта и витрины |
| `architecture.png` | Схема потоков данных |
| `screenshots/*.png` | Скриншоты выполнения |
