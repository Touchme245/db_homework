<div class="title-page">

<div class="course">Базы данных и язык структурированных запросов</div>

<h1>Практическое задание 4</h1>

<h2>Логическая репликация в PostgreSQL</h2>

<div class="meta">
Вариант 22 — «Аптека»<br>
Новиков Никита Сергеевич, группа М8О-104-СВ<br>
Дата выполнения: 04.12.2026
</div>

</div>

<div class="pagebreak"></div>

# 1. Цель работы

Освоить механизм логической репликации PostgreSQL: настроить публикацию на сервере-источнике и подписку на сервере-приёмнике, проверить начальную синхронизацию и поток изменений `INSERT`/`UPDATE`/`DELETE`, научиться наблюдать состояние репликации по системным представлениям и понимать границы применимости логической репликации.

Задачи:

* поднять два независимых экземпляра PostgreSQL 16 средствами Docker Compose;
* включить логический уровень WAL на источнике;
* создать публикацию `products_pub` для таблицы `app.products`;
* создать на приёмнике подписку `products_sub` и убедиться в начальной синхронизации;
* выполнить на источнике `INSERT`, `UPDATE`, `DELETE` и проверить их появление на приёмнике;
* посмотреть `pg_stat_replication`, `pg_replication_slots`, `pg_stat_subscription`;
* проверить поведение репликации при остановке подписчика и при выполнении DDL;
* разобрать типовую ошибку повторного создания подписки.

# 2. Среда выполнения

| Параметр | Значение |
|---|---|
| СУБД | PostgreSQL 16 (`postgres:16`) |
| Оркестрация | Docker Compose v2.33.1 |
| Источник | контейнер `pg-publisher`, порт `5433` |
| Приёмник | контейнер `pg-subscriber`, порт `5434` |
| База данных | `appdb` на обоих узлах |
| Схема | `app` |
| Роль репликации | `replicator` / `repl_pass` |
| Публикация | `products_pub` |
| Подписка | `products_sub` |
| ОС | Windows 10/11, Docker Desktop |

Оба узла находятся в одной пользовательской сети Docker `04_replication_default`. Внутри сети источник доступен по имени сервиса `publisher` и стандартному порту `5432`; проброс на хост (`5433`, `5434`) нужен только для ручной проверки.

# 3. Состав файлов и запуск

| Файл | Назначение |
|---|---|
| `compose.yaml` | Описание двух сервисов, томов и параметров `wal_level=logical` |
| `publisher-init/01_init.sql` | Схема, таблица `app.products`, тестовые строки, роль `replicator`, публикация |
| `subscriber-init/01_init.sql` | Схема и пустая таблица `app.products` на приёмнике |
| `screenshots/*.png` | Скриншоты выполнения |

Запуск:

```bash
docker compose up -d
docker compose ps
```

Скрипты из `publisher-init` и `subscriber-init` выполняются автоматически при первой инициализации томов. Параметры `wal_level=logical`, `max_wal_senders=10`, `max_replication_slots=10` передаются серверу через `command` в `compose.yaml`.

![Скриншот 1. Запуск контейнеров и состояние сервисов](screenshots/01_compose_up.png)

*Что доказывает скриншот:* оба контейнера запущены, прошли healthcheck и доступны на портах `5433` и `5434`.

# 4. Публикация на источнике

На источнике созданы схема `app`, таблица `app.products` и три исходные строки. Затем создана роль `replicator` с атрибутом `REPLICATION` и публикация:

```sql
CREATE ROLE replicator
    WITH REPLICATION LOGIN PASSWORD 'repl_pass';

GRANT CONNECT ON DATABASE appdb TO replicator;
GRANT USAGE ON SCHEMA app TO replicator;
GRANT SELECT ON app.products TO replicator;

CREATE PUBLICATION products_pub
    FOR TABLE app.products;
```

Проверяются уровень WAL, состав публикации и исходные данные:

```sql
SHOW wal_level;
SELECT pubname, puballtables, pubinsert, pubupdate, pubdelete
FROM pg_publication;
TABLE app.products;
```

![Скриншот 2. Параметры WAL, публикация и исходные данные](screenshots/02_publication.png)

*Что доказывает скриншот:* `wal_level = logical`; публикация `products_pub` включает операции `INSERT`, `UPDATE` и `DELETE`; на источнике три строки.

# 5. Подписка и начальная синхронизация

До создания подписки на приёмнике ноль строк. Подписка создаётся на приёмнике и указывает на контейнер `publisher` по внутреннему имени:

```sql
CREATE SUBSCRIPTION products_sub
    CONNECTION 'host=publisher port=5432 dbname=appdb user=replicator password=repl_pass'
    PUBLICATION products_pub;
```

PostgreSQL автоматически создаёт на источнике слот репликации `products_sub` и копирует существующие строки. Сразу после создания на приёмнике уже видны все три строки.

![Скриншот 3. Создание подписки](screenshots/03_subscription_create.png)

*Что доказывает скриншот:* до подписки на приёмнике `0` строк; команда `CREATE SUBSCRIPTION` выполнена успешно, создан слот репликации `products_sub`.

![Скриншот 4. Начальная синхронизация и состояние подписки](screenshots/04_initial_sync.png)

*Что доказывает скриншот:* на приёмнике появились те же три строки, что и на источнике; в `pg_subscription` подписка включена (`subenabled = t`) и связана с публикацией `products_pub`.

# 6. Репликация изменений DML

На источнике в одной транзакции выполнены вставка, изменение и удаление:

```sql
BEGIN;
INSERT INTO app.products (product_id, sku, name, price, stock)
VALUES (4, 'SKU-004', 'Док-станция', 12800.00, 7);
UPDATE app.products
   SET price = 2400.00, stock = 12, updated_at = now()
 WHERE product_id = 2;
DELETE FROM app.products WHERE product_id = 3;
COMMIT;
```

После этого одинаковый `SELECT` выполняется на источнике и на приёмнике.

![Скриншот 5. Репликация INSERT, UPDATE и DELETE](screenshots/05_dml_replication.png)

*Что доказывает скриншот:* на источнике и приёмнике совпадают все три оставшиеся строки: добавлена `SKU-004`, у `SKU-002` цена `2400.00` и остаток `12`, строка `SKU-003` удалена. Транзакция применена на приёмнике целиком, без промежуточных состояний.

# 7. Мониторинг репликации

Состояние потока проверяется тремя системными представлениями:

```sql
-- на источнике
SELECT pid, usename, application_name, state, sync_state, sent_lsn
FROM pg_stat_replication;

SELECT slot_name, slot_type, active, database, confirmed_flush_lsn
FROM pg_replication_slots;

-- на приёмнике
SELECT subname, received_lsn, last_msg_send_time, received_lsn,
       latest_end_lsn, latest_end_time
FROM pg_stat_subscription;
```

![Скриншот 6. Мониторинг репликации](screenshots/06_monitoring.png)

*Что доказывает скриншот:* на источнике активен процесс `walsender` в состоянии `streaming`; слот `products_sub` типа `logical` активен; на приёмнике `received_lsn` совпадает с `latest_end_lsn`, то есть все переданные изменения применены.

# 8. Поведение при остановке подписчика

Подписчик остановлен, на источнике добавлена строка `SKU-005`. Пока подписчик недоступен, изменения накапливаются в слоте репликации. После запуска подписчика он догоняет пропущенное.

![Скриншот 7. Догон изменений после простоя подписчика](screenshots/07_pause_catchup.png)

*Что доказывает скриншот:* строка `SKU-005`, вставленная при остановленном подписчике, после его запуска автоматически появилась на приёмнике. Данные не потеряны, потому что слот удерживает WAL до подтверждения.

> Важно: слот логической репликации удерживает WAL на источнике. Если подписчик не вернётся, диск источника будет расти. В учебном стенде слот удаляется вместе с подпиской или томом.

# 9. DDL и границы логической репликации

Логическая репликация в PostgreSQL по умолчанию передаёт только DML. Проверяем это: на источнике создаётся новая таблица `app.audit_notes` и в неё вставляется строка.

![Скриншот 8. DDL не реплицируется автоматически](screenshots/08_ddl_boundary.png)

*Что доказывает скриншот:* таблица и строка созданы на источнике, но на приёмнике таблицы нет — `relation "app.audit_notes" does not exist`. Это ожидаемое поведение: структура объектов должна создаваться на приёмнике отдельно.

Чтобы реплицировать новую таблицу, нужно:

1. создать её на приёмнике вручную;
2. добавить таблицу в публикацию на источнике;
3. обновить публикацию в подписке.

```sql
-- приёмник
CREATE TABLE app.audit_notes (note_id integer PRIMARY KEY, note_text text NOT NULL);

-- источник
ALTER PUBLICATION products_pub ADD TABLE app.audit_notes;
GRANT SELECT ON app.audit_notes TO replicator;

-- приёмник
ALTER SUBSCRIPTION products_sub REFRESH PUBLICATION;
```

![Скриншот 9. Добавление таблицы в публикацию и обновление подписки](screenshots/09_publication_refresh.png)

*Что доказывает скриншот:* после создания таблицы на приёмнике, добавления её в публикацию и `REFRESH PUBLICATION` строка `Проверка DDL` появилась на приёмнике. Начальная синхронизация новой таблицы выполняется при обновлении подписки.

# 10. Диагностика типовой ошибки

При повторном выполнении `CREATE SUBSCRIPTION` с тем же именем возникает ошибка:

```text
ERROR: subscription "products_sub" already exists
```

![Скриншот 10. Диагностика повторной подписки](screenshots/10_diagnostics.png)

*Что доказывает скриншот:* СУБД не позволяет создать две подписки с одним именем. Для пересоздания нужно сначала выполнить `DROP SUBSCRIPTION products_sub;`. Если слот на источнике остался «осиротевшим», его удаляют вручную через `pg_drop_replication_slot`.

# 11. Вывод

Логическая репликация PostgreSQL позволяет передавать изменения выбранных таблиц между независимыми экземплярами. В работе настроены публикация и подписка, проверена начальная синхронизация, репликация `INSERT`/`UPDATE`/`DELETE`, догон после простоя подписчика и мониторинг через системные представления. Отдельно показано, что DDL не реплицируется: структуру объектов на приёмнике нужно поддерживать самостоятельно, а новые таблицы — добавлять в публикацию и обновлять подписку.

# Приложение. Файлы

| Файл | Содержание |
|---|---|
| `compose.yaml` | Два сервиса PostgreSQL 16, тома, параметры WAL |
| `publisher-init/01_init.sql` | Схема, таблица, данные, роль репликации, публикация |
| `subscriber-init/01_init.sql` | Схема и таблица на приёмнике |
| `screenshots/01_compose_up.png` | Запуск контейнеров |
| `screenshots/02_publication.png` | Публикация и исходные данные |
| `screenshots/03_subscription_create.png` | Создание подписки |
| `screenshots/04_initial_sync.png` | Начальная синхронизация |
| `screenshots/05_dml_replication.png` | Репликация DML |
| `screenshots/06_monitoring.png` | Мониторинг |
| `screenshots/07_pause_catchup.png` | Догон после простоя |
| `screenshots/08_ddl_boundary.png` | Граница DDL |
| `screenshots/09_publication_refresh.png` | Обновление публикации |
| `screenshots/10_diagnostics.png` | Диагностика ошибки |
