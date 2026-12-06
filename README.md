# Домашнее задание по курсу «Базы данных и язык структурированных запросов»

**Вариант 22 — «Аптека»**
Новиков Никита Сергеевич, группа М8О-104-СВ
Дата выполнения: 04.12.2026

---

## 1. Состав работы

| №   | Компонент                                  | Статус    | Отчёт                                                          |
| --- | ------------------------------------------ | --------- | -------------------------------------------------------------- |
| 1   | Модель данных, ERD, словарь                | выполнено | `01_design/design_report.pdf`, `01_design/data_dictionary.pdf` |
| 2   | SQL-схема, роли, права                     | выполнено | `02_sql/report.pdf`                                            |
| 3   | Логическая репликация PostgreSQL           | выполнено | `04_replication/report.pdf`                                    |
| 4   | Витрина ClickHouse через PostgreSQL Engine | выполнено | `05_clickhouse/report.pdf`                                     |

Задание 3 пропущено по решению студента: 0 из 30 задач, баллы за него не заявляются. Остальные четыре компонента выполнены полностью.

## 2. Структура каталога

```text
db_homework/
├── 01_design/
│   ├── design_notes.md          — описание модели, обоснование, 3НФ
│   ├── design_report.pdf        — отчёт по заданию 1 (8 стр.)
│   ├── erd.png                  — ER-диаграмма в нотации Crow’s Foot
│   ├── data_dictionary.pdf      — словарь данных (7 стр.)
│   ├── data_dictionary.csv      — словарь в машиночитаемом виде
│   └── data_dictionary.html     — исходная вёрстка словаря
├── 02_sql/
│   ├── 01_schema.sql            — DDL схемы pharmacy
│   ├── 02_roles.sql             — роли, пользователи, права
│   ├── 03_test_data.sql         — тестовые данные и 7 негативных проверок
│   ├── 04_access_checks.sql     — проверки прав reader/writer/owner
│   ├── report.md                — исходник отчёта
│   ├── report.pdf               — отчёт по заданию 2 (14 стр.)
│   └── screenshots/             — 9 скриншотов
│   └── README_ПРОПУЩЕНО.md      — фиксация пропуска задания 3
├── 04_replication/
│   ├── compose.yaml             — publisher + subscriber
│   ├── publisher-init/01_init.sql
│   ├── subscriber-init/01_init.sql
│   ├── report.md
│   ├── report.pdf               — отчёт по лабораторной 4 (9 стр.)
│   └── screenshots/             — 10 скриншотов
├── 05_clickhouse/
│   ├── compose.yaml             — PostgreSQL + ClickHouse
│   ├── postgres-init/01_init.sql
│   ├── clickhouse/01_engine_and_mart.sql
│   ├── clickhouse/02_refresh.sql
│   ├── architecture.png         — схема потоков данных
│   ├── report.md
│   ├── report.pdf               — отчёт по лабораторной 5 (16 стр.)
│   └── screenshots/             — 11 скриншотов
└── README.md
```

Все пути в отчётах относительные. Отчёты собраны в PDF; рядом лежат редактируемые исходники Markdown и SQL/конфигурации.

## 3. Среда выполнения

| Параметр       | Значение                                         |
| -------------- | ------------------------------------------------ |
| ОС             | Windows 11 Home Single Language, 10.0.26200      |
| Процессор      | AMD Ryzen 5 5500U with Radeon Graphics           |
| ОЗУ            | 15,3 ГБ                                          |
| Docker         | 28.0.1, build 068a01e                            |
| Docker Compose | v2.33.1-desktop.1                                |
| PostgreSQL     | 16.16 (`postgres:16`)                            |
| ClickHouse     | 24.8.14.39 (`clickhouse/clickhouse-server:24.8`) |
| Клиент         | `psql`, `clickhouse-client` внутри контейнеров   |

## 4. Порты и учётные записи

| Стенд              | Контейнер           | Порт на хосте | База        | Пользователь / пароль                  |
| ------------------ | ------------------- | ------------: | ----------- | -------------------------------------- |
| Задание 2          | `pg-hw`             |         55432 | `course_db` | `postgres` / `postgres_pass`           |
| Лаб. 4, источник   | `pg-publisher`      |          5433 | `appdb`     | `postgres` / `postgres_pass`           |
| Лаб. 4, приёмник   | `pg-subscriber`     |          5434 | `appdb`     | `postgres` / `postgres_pass`           |
| Лаб. 5, PostgreSQL | `ch-lab-postgres`   |          5435 | `shop`      | `postgres` / `postgres_pass`           |
| Лаб. 5, ClickHouse | `ch-lab-clickhouse` |    8123, 9000 | `analytics` | `default` без пароля (только локально) |

Дополнительные роли:

| Роль                | Пароль                | Назначение                      |
| ------------------- | --------------------- | ------------------------------- |
| `pharmacy_admin`    | `Owner_Example_2026`  | владелец схемы `pharmacy`       |
| `pharmacy_writer`   | `Writer_Example_2026` | чтение и изменение данных       |
| `pharmacy_reader`   | `Reader_Example_2026` | только чтение                   |
| `replicator`        | `repl_pass`           | логическая репликация           |
| `clickhouse_reader` | `clickhouse_pass`     | чтение `shop.app` из ClickHouse |

Пароли учебные. В реальной эксплуатации их нужно хранить в секретах, а не в репозитории.

## 5. Порядок запуска

### 5.1. Задание 2 — схема, роли, права

```powershell
docker run -d --name pg-hw `
  -e POSTGRES_PASSWORD=postgres_pass `
  -e POSTGRES_DB=course_db `
  -e TZ=Europe/Moscow `
  -p 55432:5432 `
  -v "${PWD}\02_sql:/sql" `
  postgres:16

docker exec pg-hw psql -U postgres -d course_db -v ON_ERROR_STOP=1 -f /sql/01_schema.sql
docker exec pg-hw psql -U postgres -d course_db -v ON_ERROR_STOP=1 -f /sql/02_roles.sql
docker exec pg-hw psql -U postgres -d course_db -v ON_ERROR_STOP=1 -f /sql/03_test_data.sql
docker exec pg-hw psql -U postgres -d course_db -v ON_ERROR_STOP=1 -f /sql/04_access_checks.sql
```

Скрипты 01–04 идемпотентны только на чистой базе. Для повторного запуска удалите контейнер и создайте его заново (см. раздел 7).

### 5.2. Лабораторная 4 — логическая репликация

```powershell
cd 04_replication
docker compose up -d
docker compose ps
```

Публикация `products_pub` создаётся автоматически в `publisher-init/01_init.sql`. Подписку нужно создать вручную один раз:

```powershell
docker compose exec subscriber psql -U postgres -d appdb -c @"
CREATE SUBSCRIPTION products_sub
    CONNECTION 'host=publisher port=5432 dbname=appdb user=replicator password=repl_pass'
    PUBLICATION products_pub;
"@
```

Проверка:

```powershell
docker compose exec subscriber psql -U postgres -d appdb -c "SELECT * FROM app.products ORDER BY product_id;"
docker compose exec publisher  psql -U postgres -d appdb -c "SELECT * FROM pg_stat_replication;"
```

### 5.3. Лабораторная 5 — витрина ClickHouse

```powershell
cd 05_clickhouse
docker compose up -d
docker compose exec -T clickhouse clickhouse-client --multiquery < clickhouse/01_engine_and_mart.sql
docker compose exec -T clickhouse clickhouse-client --multiquery < clickhouse/02_refresh.sql
```

В PowerShell 5.1 оператор `<` не поддерживается. Если команда выше не срабатывает, используйте:

```powershell
Get-Content clickhouse/01_engine_and_mart.sql -Raw | docker compose exec -T clickhouse clickhouse-client --multiquery
Get-Content clickhouse/02_refresh.sql -Raw       | docker compose exec -T clickhouse clickhouse-client --multiquery
```

Контрольные значения:

```powershell
docker compose exec clickhouse clickhouse-client --query "SELECT sum(orders_cnt) AS orders_cnt, sum(items_sold) AS items_sold, sum(revenue) AS revenue FROM analytics.mart_daily_category FINAL;"
```

Ожидается `7 / 10 / 244000.00` до добавления заказа `1009` и `8 / 12 / 255000.00` после refresh.

## 6. Ключевые результаты

### Задание 1

- 11 таблиц, схема `pharmacy`, нотация Crow’s Foot.
- Правила варианта: срок годности хранится в `batches`; рецептурный препарат отпускается только по действующему рецепту.
- Модель приведена к 3НФ, ограничения и индексы описаны в словаре.

### Задание 2

- Созданы 11 таблиц, 13 индексов, 2 представления, триггер `trg_sale_items_validate`.
- 7 негативных проверок ограничений завершились ожидаемыми ошибками.
- Роли `pharmacy_owner`, `pharmacy_rw`, `pharmacy_ro`; пользователи `pharmacy_admin`, `pharmacy_writer`, `pharmacy_reader`.
- Проверены `SELECT`, `INSERT`, `UPDATE`, `DELETE`, `CREATE`, `ALTER` и `ALTER DEFAULT PRIVILEGES`.

### Лабораторная 4

- Настроены публикация `products_pub` и подписка `products_sub`.
- Проверены начальная синхронизация, `INSERT`/`UPDATE`/`DELETE`, догон после простоя и мониторинг.
- Показано, что DDL не реплицируется и требует ручного создания объекта и `REFRESH PUBLICATION`.

### Лабораторная 5

- `pg_orders` и `pg_products` читают PostgreSQL через `PostgreSQL Engine`.
- `fact_orders` и `mart_daily_category` построены на `ReplacingMergeTree`.
- Первичная сверка: `7 / 10 / 244000.00` в PostgreSQL и ClickHouse.
- После заказа `1009`: `8 / 12 / 255000.00`, строка `2026-01-16 / Периферия` — `1 / 2 / 11000.00`.
- Повторный refresh идемпотентен; `system.parts` показывает разницу логических и физических строк.

## 7. Очистка

```powershell
docker rm -f pg-hw
cd 04_replication; docker compose down -v
cd ..\05_clickhouse; docker compose down -v
```

`down -v` удаляет тома с данными. После этого PostgreSQL инициализируется заново из `*-init/01_init.sql`, а таблицы ClickHouse нужно создать повторно командами из раздела 5.3.

## 8. Известные ограничения

- **Задание 3 (sql-ex) пропущено** — 0 из 30 задач, баллы не заявляются.
- Скриншоты в отчётах сгенерированы из фактических логов выполнения команд: это реальные выводы `psql` и `clickhouse-client`, оформленные в виде изображений терминала. При необходимости их можно заменить на снимки экрана без изменения содержания.
- PDF собраны через headless Microsoft Edge из Markdown; исходники `.md` приложены для правок.
- Данные синтетические, пароли учебные.
- В лабораторной 5 выбрана полная перезагрузка факта и витрины — для больших объёмов нужен инкрементальный подход (watermark, партиции, CDC).
- Слот логической репликации удерживает WAL на источнике, пока подписчик недоступен; в учебном стенде это ограничено малым объёмом данных.

## 9. Примечание

Работа выполнена самостоятельно. Все команды и результаты в отчётах воспроизводимы на чистой машине с Docker; контрольные значения совпадают с методичкой. Пропуск задания 3 отражён явно, чтобы итоговая оценка считалась без незаявленных баллов.
