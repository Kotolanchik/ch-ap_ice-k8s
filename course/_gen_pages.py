# -*- coding: utf-8 -*-
"""Generate all part chapter HTML files. Run: python course/_gen_pages.py"""
from pathlib import Path
import importlib.util

ROOT = Path(__file__).resolve().parent
spec = importlib.util.spec_from_file_location("shell", ROOT / "_gen_shell.py")
shell_mod = importlib.util.module_from_spec(spec)
spec.loader.exec_module(shell_mod)

W = shell_mod.write
lab = shell_mod.lab
summary = shell_mod.summary
objectives = shell_mod.objectives
table_block = shell_mod.table_block
open_file_btn = shell_mod.open_file_btn
code_panel = shell_mod.code_panel


def interview(q, framework):
    return f"""
    <div class="callout callout--interview" id="interview">
      <h3>Спросят на собесе</h3>
      <p><strong>Вопрос:</strong> {q}</p>
      <p><strong>Каркас (60–90 с):</strong> {framework}</p>
    </div>
"""


def main():
    # ─── Part I ClickHouse ───────────────────────────────────────────
    W(
        "parts/ch/01-architecture.html",
        "Архитектура и MergeTree",
        2,
        eyebrow="Part I · ClickHouse · 45 мин",
        body=objectives(
            [
                "Объяснить columnar + parts + merge + granule + sparse index.",
                "Развести PRIMARY KEY, ORDER BY, PARTITION BY.",
                "Показать префиксное правило фильтра на TransitPulse.",
            ]
        )
        + """
    <p class="lead">Без этой главы нельзя честно ответить «почему ClickHouse быстрый» и «почему мелкие INSERT убивают стенд».</p>
    <h2 id="analogy">Аналогия</h2>
    <p>В OLTP правят строку карандашом. В <strong>MergeTree</strong> кладёте новую брошюру (<strong>part</strong>) после INSERT; библиотекарь ночью склеивает тома (<strong>merge</strong>). Картотека — не на каждую строку, а на пачку ~8192 (<strong>granule</strong>) — это <strong>sparse primary index</strong>.</p>
    <h2 id="columnar">Почему быстро</h2>
    <p>Аналитика = мало колонок × много строк. Колоночность + сжатие + partition pruning + sparse index + marks + векторизация.</p>
    <figure class="diagram"><img src="../../assets/img/ch-parts-granules.svg" alt="parts granules" /><figcaption class="figcap">Единица отсева — granule</figcaption></figure>
    <figure class="diagram"><img src="../../assets/img/merge-lifecycle.svg" alt="merge lifecycle" /><figcaption class="figcap">Жизненный цикл part → merge</figcaption></figure>
"""
        + table_block(
            "Ключи MergeTree",
            [("Ключ", "имя"), ("Роль", "что делает"), ("Типичный выбор", "практика")],
            ["Ключ", "Роль", "Типичный выбор"],
            [
                ["ORDER BY", "физический порядок строк", "то, по чему фильтруют"],
                ["PRIMARY KEY", "префикс для sparse index", "короче ORDER BY при необходимости"],
                ["PARTITION BY", "грубые «папки» parts", "месяц/день, не UUID"],
            ],
        )
        + code_panel(
            "clickhouse/sql/01_mergetree_basics.sql",
            """CREATE TABLE demo.tp_trips_mt (...)
ENGINE = MergeTree
PARTITION BY toYYYYMM(started_at)
<span class="hl-add">ORDER BY (city_id, started_at, trip_id)</span>
SETTINGS index_granularity = 8192;""",
            "<dl><dt>ORDER BY</dt><dd>Низкая→высокая кардинальность: city → time → id. Фильтр без префикса city_id почти не использует индекс.</dd></dl>",
        )
        + lab(
            f"""<ol class="lab-steps">
        <li>Прогони SQL: {open_file_btn('clickhouse/sql/01_mergetree_basics.sql')}</li>
        <li><code>SELECT … FROM system.parts WHERE table='tp_trips_mt' AND active</code></li>
        <li><code>EXPLAIN indexes=1</code> с фильтром по city_id+started_at</li>
      </ol>""",
            "<p>Появятся active parts; EXPLAIN покажет использованные индексы. Мелкие частые INSERT без батчинга раздуют очередь merges.</p>",
        )
        + interview(
            "PRIMARY KEY в MergeTree — это уникальность?",
            "Нет → sparse index по гранулам → ORDER BY задаёт порядок → уникальность не гарантируется → FINAL/движки для дедупа.",
        )
        + summary(
            [
                "Part иммутабелен; merge — фон; OPTIMIZE — ручной рычаг.",
                "Sparse index ≠ B-tree; правило префикса обязательно.",
                "Мелкие INSERT → too many parts.",
            ]
        ),
    )

    W(
        "parts/ch/02-engines.html",
        "Семейство движков",
        2,
        eyebrow="Part I · ClickHouse · 40 мин",
        body=objectives(
            [
                "Назвать MergeTree-семейство и когда какой движок.",
                "Связать RMT / Collapsing / Aggregating с доменами PolyLake.",
            ]
        )
        + """
    <p class="lead">Движок задаёт <em>что происходит на merge</em>. Это контракт eventual consistency, не «магия UNIQUE».</p>
"""
        + table_block(
            "Семейство MergeTree (сжато)",
            [("Движок", "имя"), ("На merge", "поведение"), ("Домен/кейс", "пример"), ("SQL", "файл")],
            ["Движок", "На merge", "Кейс", "SQL"],
            [
                ["MergeTree", "склейка+сорт", "сырые факты TransitPulse", "01"],
                ["ReplacingMergeTree", "оставляет одну версию по ключу", "заказы MarketPulse", "02"],
                ["AggregatingMergeTree", "AggregateFunction states", "MV-агрегаты", "03"],
                ["SummingMergeTree", "суммирует числовые", "счётчики", "15"],
                ["CollapsingMergeTree", "sign +1/−1", "исправления строк", "14"],
                ["VersionedCollapsing", "sign+version", "CDC-подобные правки", "16"],
                ["GraphiteMergeTree", "rollup метрик", "SensorGrid", "17"],
            ],
        )
        + f"<p>{open_file_btn('clickhouse/sql/02_replacing_mergetree.sql')} {open_file_btn('clickhouse/sql/03_aggregating_mergetree_mv.sql')}</p>"
        + """
    <div class="callout callout-warn"><p class="callout-title">Ловушка</p>
    <p>Без <code>FINAL</code> или корректного запроса дубликаты RMT видны до merge — это контракт, не баг. На hot path лучше MV/проекция, чем FINAL на каждый SELECT.</p></div>
"""
        + lab(
            "<ol class=\"lab-steps\"><li>Прогони 02 и 03.</li><li>Сравни SELECT с FINAL и без.</li></ol>",
            "<p>Увидите «лишние» версии до merge и стабильный агрегат через AggregatingMergeTree+MV.</p>",
        )
        + interview(
            "Когда ReplacingMergeTree, а когда Collapsing?",
            "RMT — последняя версия по ключу; Collapsing — явные +1/−1 пары; Versioned — CDC с версией; trade-off — видимость до merge.",
        )
        + summary(
            [
                "Движок = семантика merge.",
                "Не обещай уникальность без FINAL/запроса.",
                "Aggregating+MV — классика serving-агрегатов.",
            ]
        ),
    )

    W(
        "parts/ch/03-types-indexes.html",
        "Типы и индексы",
        2,
        eyebrow="Part I · ClickHouse · 35 мин",
        body=objectives(
            [
                "Выбрать LowCardinality / Decimal / DateTime64 / Array осознанно.",
                "Объяснить secondary (skipping) indexes и когда они помогают.",
            ]
        )
        + f"""
    <p>Типы влияют на сжатие и CPU. Skipping index (вторичный индекс пропуска гранул) — дополнение к sparse PK, не замена.</p>
    <figure class="diagram"><img src="../../assets/img/sparse-index.svg" alt="sparse index" /><figcaption class="figcap">Sparse PK vs skipping</figcaption></figure>
    <p>{open_file_btn('clickhouse/sql/18_data_types_demo.sql')} {open_file_btn('clickhouse/sql/19_skipping_indexes.sql')}</p>
"""
        + table_block(
            "Типы — быстрый выбор",
            [("Тип", "имя"), ("Когда", "сценарий"), ("Осторожно", "ловушка")],
            ["Тип", "Когда", "Осторожно"],
            [
                ["LowCardinality(String)", "мало уникальных значений", "не на high-card UUID"],
                ["Decimal", "деньги MarketPulse", "не Float для денег"],
                ["DateTime64", "субсекунд SensorGrid", "timezone в контракте"],
                ["Array / Map / Nested", "события, метки", "дорогие ARRAY JOIN без нужды"],
            ],
        )
        + lab(
            "<ol class=\"lab-steps\"><li>Прогони 18 и 19.</li><li>EXPLAIN indexes=1 с и без skip index.</li></ol>",
            "<p>Увидите разницу в выбранных гранулах; на низкоселективных фильтрах skip index бесполезен.</p>",
        )
        + interview(
            "Чем skipping index отличается от PRIMARY KEY?",
            "PK — обязательный sparse по ORDER BY; skipping — доп. структуры (minmax/set/ngrambf/bloom) на гранулах; цена — запись и место.",
        )
        + summary(["Тип = сжатие+CPU", "Skipping ≠ PK", "Сначала хороший ORDER BY"])
    )

    # TTL + cold — CRITICAL NEW
    W(
        "parts/ch/04-ttl-partitions.html",
        "TTL · партиции · cold tier",
        2,
        eyebrow="Part I · ClickHouse · 50 мин",
        body=objectives(
            [
                "Перечислить варианты TTL: DELETE, WHERE, GROUP BY SET, TO DISK/VOLUME, RECOMPRESS, column.",
                "Объяснить сценарий hot→cold: parts переезжают на cold volume после TTL.",
                "Связать storage_policy с TO VOLUME; показать демо sql/07.",
            ]
        )
        + """
    <p class="lead">TTL — не только «удалить старое». Для Platform DE ключевой рычаг стоимости: <strong>TTL TO VOLUME/DISK</strong> двигает parts на холодный tier.</p>
    <h2 id="variants">Варианты TTL</h2>
    <figure class="diagram"><img src="../../assets/img/ttl-variants.svg" alt="TTL variants" /><figcaption class="figcap">Семейство TTL в одном взгляде</figcaption></figure>
"""
        + table_block(
            "Матрица TTL",
            [("Вариант", "синтаксис"), ("Эффект", "что делает"), ("SQL", "демо")],
            ["Вариант", "Эффект", "SQL"],
            [
                ["DELETE", "удаляет строки/parts по выражению", "04"],
                ["DELETE WHERE", "условное удаление", "05"],
                ["GROUP BY … SET", "схлопывание агрегатом", "06"],
                ["TO DISK / TO VOLUME", "перенос parts на другой disk/volume", "07"],
                ["RECOMPRESS", "смена кодека со временем", "08"],
                ["column TTL", "обнуление/удаление колонки", "09"],
            ],
        )
        + """
    <h2 id="cold">Сценарий: TTL → cold storage</h2>
    <p><strong>Аналогия:</strong> горячий склад у кассы (SSD/fast volume) и архив на окраине (HDD/S3-like disk). Чеки за неделю — у кассы; старше — в архив; очень старые — уничтожаются (DELETE).</p>
    <p><strong>Точная модель:</strong> задаёте <code>storage_policy</code> с томами <code>hot</code>/<code>cold</code>. В таблице:</p>
"""
        + code_panel(
            "clickhouse/sql/07_ttl_to_disk_volume.sql",
            """-- Идея (когда policy 'tiered' настроена в config.d):
TTL
<span class="hl-add">  ts + INTERVAL 7 DAY TO VOLUME 'cold',</span>
  ts + INTERVAL 180 DAY DELETE
<span class="hl-add">SETTINGS storage_policy = 'tiered';</span>

-- На учебном стенде без tiered policy файл эмулирует колонкой tier
-- и показывает disk_name в system.parts""",
            """<dl>
      <dt>TO VOLUME 'cold'</dt><dd>Background TTL merge <em>перемещает</em> part на диск тома cold — SELECT продолжает работать, меняется стоимость/latency I/O.</dd>
      <dt>storage_policy</dt><dd>Без политики TO VOLUME не к чему привязать; смотрите clickhouse/docker config.d.</dd>
      <dt>system.parts.disk_name</dt><dd>Проверка: старые parts должны оказаться на cold.</dd>
    </dl>""",
        )
        + """
    <figure class="diagram"><img src="../../assets/img/ttl-hot-cold.svg" alt="hot cold" /><figcaption class="figcap">SensorGrid: свежая телеметрия на hot, старше 7 дней — cold, 180 — DELETE</figcaption></figure>
    <div class="mermaid">
flowchart LR
  INS[INSERT] --> HOT[parts on hot volume]
  HOT -->|TTL 7d TO VOLUME cold| COLD[parts on cold volume]
  COLD -->|TTL 180d DELETE| DEL[removed]
  HOT --> Q[SELECT / BI]
  COLD --> Q
    </div>
    <div class="callout callout-warn"><p class="callout-title">Осторожно</p>
    <ul>
      <li>Забыть <code>storage_policy</code> — TO VOLUME не сработает как ожидаете.</li>
      <li>Слишком много партиций + moves = нагрузка на merges.</li>
      <li>Cold не равен «не читать»: запросы к архиву просто дороже/медленнее.</li>
    </ul></div>
    <h2 id="partitions">Партиции</h2>
    <p>PARTITION BY — грубый pruning и DROP/DETACH/ATTACH/MOVE PARTITION.
    {btn}</p>
""".format(btn=open_file_btn("clickhouse/sql/26_partitions_attach_detach.sql"))
        + lab(
            f"""<ol class="lab-steps">
        <li>Открой и прогони {open_file_btn('clickhouse/sql/07_ttl_to_disk_volume.sql')}</li>
        <li>Сравни <code>disk_name</code> в <code>system.parts</code> до/после MATERIALIZE TTL (на стенде с tiered — увидите cold).</li>
        <li>Прочитай <code>docs/clickhouse/ttl-complete.md</code> раздел TO VOLUME.</li>
      </ol>""",
            """<p>На текущем демо без полной tiered-policy: таблица создастся, INSERT пройдёт, MATERIALIZE TTL отработает DELETE-ветку для очень старых строк,
            в <code>system.parts</code> увидите parts и <code>disk_name</code> (обычно default). Когда sibling/стенд добавит disks+policy в config.d —
            те же TTL-выражения начнут показывать перенос на cold. Это и есть ожидаемый «что произойдёт» на полном стенде.</p>""",
        )
        + interview(
            "Как сделать hot/cold в ClickHouse?",
            "storage_policy с томами → TTL TO VOLUME для переноса parts → TTL DELETE для expiry → мониторинг system.parts / moves → не путать с Iceberg expire snapshots.",
        )
        + summary(
            [
                "TTL — семейство операций, не только DELETE.",
                "TO VOLUME = перенос parts на cold tier при наличии storage_policy.",
                "Партиции — pruning и ops (DROP/ATTACH), не high-card ключ.",
            ]
        ),
    )

    W(
        "parts/ch/05-mutations-mv-dict.html",
        "Мутации · MV · проекции · словари",
        2,
        eyebrow="Part I · ClickHouse · 45 мин",
        body=objectives(
            [
                "Развести mutation / LWD / is_deleted.",
                "Сравнить MV vs projection vs dictionary.",
            ]
        )
        + f"""
    <p><strong>mutation</strong> (мутация) — фоновая перепись parts. <strong>LWD</strong> — lightweight delete. MV считает на INSERT; projection хранит альтернативный порядок; dictionary — lookup в памяти.</p>
    <p>{open_file_btn('clickhouse/sql/20_mutations_lightweight_delete.sql')}
       {open_file_btn('clickhouse/sql/10_projections.sql')}
       {open_file_btn('clickhouse/sql/11_dictionaries.sql')}
       {open_file_btn('clickhouse/sql/03_aggregating_mergetree_mv.sql')}</p>
"""
        + table_block(
            "MV vs projection vs dictionary",
            [("Механизм", "имя"), ("Когда", "кейс"), ("Цена", "trade-off")],
            ["Механизм", "Когда", "Цена"],
            [
                ["MV", "готовые агрегаты/ETL в другую таблицу", "дублирование хранения, отладка цепочки"],
                ["Projection", "другой ORDER BY внутри той же таблицы", "место на диске, время merge"],
                ["Dictionary", "частый JOIN к справочнику", "память, refresh"],
            ],
        )
        + lab(
            "<ol class=\"lab-steps\"><li>Прогони 20, 10, 11.</li><li>Сравни plan с projection и без.</li></ol>",
            "<p>Мутация появится в system.mutations; projection может выбраться автоматически; dictGet вернёт атрибут без JOIN.</p>",
        )
        + interview(
            "MV или projection?",
            "MV — отдельная таблица/пайплайн; projection — прозрачно для SELECT той же таблицы; словарь — не для фактов, для справочников.",
        )
        + summary(["Мутации дорогие", "MV/projection/dict — разные рычаги", "Не злоупотреблять FINAL"])
    )

    W(
        "parts/ch/06-kafka-sql.html",
        "Kafka · SQL · JOINs · EXPLAIN",
        2,
        eyebrow="Part I · ClickHouse · 40 мин",
        body=objectives(
            [
                "Собрать Kafka Engine → MV → MergeTree.",
                "Объяснить JOIN/WINDOW и читать EXPLAIN.",
            ]
        )
        + f"""
    <p>Hot path TransitPulse: Redpanda (Kafka) → Kafka engine → MV → MergeTree. SQL: JOINs, ARRAY JOIN, WINDOW, EXPLAIN, async_insert.</p>
    <p>{open_file_btn('clickhouse/sql/12_kafka_pipeline.sql')}
       {open_file_btn('clickhouse/sql/27_joins_array_join.sql')}
       {open_file_btn('clickhouse/sql/21_window_explain.sql')}
       {open_file_btn('clickhouse/sql/22_async_inserts.sql')}</p>
"""
        + lab(
            "<ol class=\"lab-steps\"><li>12_kafka_pipeline после bootstrap.</li><li>EXPLAIN на оконном запросе из 21.</li></ol>",
            "<p>Строки появятся в целевой MergeTree через MV; EXPLAIN покажет пайплайн операторов.</p>",
        )
        + interview(
            "Как забрать Kafka в ClickHouse?",
            "Kafka engine как «кран» → MV как провод → MergeTree как склад; не SELECT * из Kafka напрямую в проде без контроля.",
        )
        + summary(["Kafka→MV→MT", "JOIN осторожно на больших", "EXPLAIN — инструмент диагностики"])
    )

    W(
        "parts/ch/07-system-security.html",
        "System · роли · бэкап",
        2,
        eyebrow="Part I · ClickHouse · 30 мин",
        body=objectives(
            [
                "Назвать ключевые system.* для ops.",
                "Описать roles/quotas и BACKUP/RESTORE.",
            ]
        )
        + f"""
    <p>{open_file_btn('clickhouse/sql/13_system_tables_playbook.sql')}
       {open_file_btn('clickhouse/sql/25_roles_quotas.sql')}
       {open_file_btn('clickhouse/sql/23_backup_restore.sql')}</p>
"""
        + table_block(
            "system.* must-know",
            [("Таблица", "имя"), ("Зачем", "вопрос ops")],
            ["Таблица", "Зачем"],
            [
                ["system.parts / merges", "слишком много parts? очередь merge?"],
                ["system.query_log", "кто тормозил?"],
                ["system.mutations", "застряла мутация?"],
                ["system.replicas / replication_queue", "лаг реплики?"],
            ],
        )
        + lab(
            "<ol class=\"lab-steps\"><li>Прогони playbook 13.</li><li>Создай роль из 25 (на стенде).</li></ol>",
            "<p>Увидите живые метрики parts/merges и объекты доступа.</p>",
        )
        + interview(
            "Как мониторить ClickHouse?",
            "parts/merges/replicas/query_log → алерты на too many parts и replication lag → quotas на шумных пользователей.",
        )
        + summary(["system.* — панель пилота", "роли+квоты", "BACKUP не заменяет репликацию"])
    )

    W(
        "parts/ch/08-cluster.html",
        "Keeper · репликация · шарды",
        2,
        eyebrow="Part I · ClickHouse · 50 мин",
        body=objectives(
            [
                "Нарисовать shard × replica.",
                "Объяснить Keeper, Distributed, quorum, failover.",
            ]
        )
        + """
    <figure class="diagram"><img src="../../assets/img/shard-x-replica.svg" alt="shard replica" /><figcaption class="figcap">Шард = срез данных; реплика = копия среза</figcaption></figure>
    <figure class="diagram"><img src="../../assets/img/ha-topology.svg" alt="HA" /><figcaption class="figcap">HA-топология стенда</figcaption></figure>
"""
        + f"<p>{open_file_btn('clickhouse/sql/24_distributed_and_replicated.sql')} {open_file_btn('clickhouse/sql/29_multishard_and_quorum.sql')}</p>"
        + lab(
            "<ol class=\"lab-steps\"><li>Изучи remote_servers / macros в clickhouse/docker.</li><li>Прогони 24 на кластерном стенде.</li></ol>",
            "<p>Distributed проксирует по шардам; реплики синхронизируются через Keeper; quorum insert ждёт подтверждений.</p>",
        )
        + interview(
            "Шард или реплика?",
            "Реплика — HA и чтение; шард — масштаб данных/CPU; обычно матрица shard×replica; Keeper для координации.",
        )
        + summary(["shard≠replica", "Keeper обязателен для Replicated*", "Distributed — прокси"])
    )

    W(
        "parts/ch/09-iceberg-read.html",
        "Чтение Iceberg из CH",
        2,
        eyebrow="Part I · ClickHouse · 25 мин",
        body=objectives(
            [
                "Показать iceberg() / движок чтения из озера.",
                "Отличить «читать озеро» от «загрузить mart».",
            ]
        )
        + f"""
    <p>ClickHouse умеет читать Iceberg (функция/таблица) для сверки hot/cold. Для BI с низкой задержкой обычно <em>загружают</em> выбранный snapshot в MergeTree-витрины — см. Part VI mart reload.</p>
    <p>{open_file_btn('clickhouse/sql/28_iceberg_read.sql')}</p>
"""
        + lab(
            "<ol class=\"lab-steps\"><li>Нужен заполненный warehouse.</li><li>Прогони 28.</li></ol>",
            "<p>SELECT из Iceberg вернёт строки текущего/указанного снимка; latency выше, чем у локальной витрины.</p>",
        )
        + interview(
            "Читать Iceberg из CH или грузить в mart?",
            "Ad-hoc/сверка — читать; дашборды и SLA — загрузка snapshot→mart; переключение снимка — отдельный runbook.",
        )
        + summary(["iceberg() для чтения", "marts для serving", "связь с time travel"])
    )

    print("Part I done")
    gen_rest()


def gen_rest():
    # Part II Iceberg
    W(
        "parts/iceberg/01-architecture.html",
        "Архитектура и каталоги",
        2,
        eyebrow="Part II · Iceberg · 40 мин",
        body=objectives(
            [
                "Нарисовать metadata stack: metadata.json → manifest list → manifests → data files.",
                "Объяснить роль catalog и atomic commit.",
            ]
        )
        + """
    <p>Iceberg — не «папка Parquet», а табличный формат с ACID snapshot и отделением compute от storage.</p>
    <figure class="diagram"><img src="../../assets/img/iceberg-metadata-stack.svg" alt="metadata" /><figcaption class="figcap">Metadata stack</figcaption></figure>
    <figure class="diagram"><img src="../../assets/img/catalog-pointer-swap.svg" alt="catalog" /><figcaption class="figcap">Catalog атомарно переключает указатель на новый snapshot</figcaption></figure>
"""
        + table_block(
            "Каталоги",
            [("Каталог", "тип"), ("Суть", "как хранит указатель"), ("В PolyLake", "что используем")],
            ["Каталог", "Суть", "В PolyLake"],
            [
                ["REST", "HTTP API каталога", "lakehouse/catalogs + Compose"],
                ["Hive / Hadoop", "metastore", "часто в корпоративных озёрах"],
                ["JDBC", "таблицы в СУБД", "альтернатива"],
            ],
        )
        + lab(
            "<ol class=\"lab-steps\"><li>Прочитай docs/architecture/iceberg-internals.md.</li><li>Открой lakehouse/sql/iceberg/11_metadata_tables.sql если есть.</li></ol>",
            "<p>Поймёте, что current snapshot — указатель; data files не правятся «на месте» без нового снимка.</p>",
        )
        + interview(
            "Чем Iceberg лучше «просто Parquet в S3»?",
            "Снимки+атомарный commit+эволюции+pruning по манифестам; не ручной список файлов; time travel и concurrent writers по спецификации.",
        )
        + summary(["Catalog = указатель", "Manifests = pruning", "Snapshot = ACID версия"])
    )

    W(
        "parts/iceberg/02-acid-cow-mor.html",
        "ACID · CoW / MoR",
        2,
        eyebrow="Part II · Iceberg · 35 мин",
        body=objectives(["Сравнить CoW и MoR", "Объяснить изоляцию читателей"])
        + """
    <figure class="diagram"><img src="../../assets/img/cow-vs-mor.svg" alt="cow mor" /><figcaption class="figcap">Copy-on-Write vs Merge-on-Read</figcaption></figure>
"""
        + table_block(
            "CoW vs MoR",
            [("Режим", "имя"), ("Запись", "цена"), ("Чтение", "цена"), ("Когда", "выбор")],
            ["Режим", "Запись", "Чтение", "Когда"],
            [
                ["CoW", "дороже (перепись файлов)", "дешевле (чистые data files)", "редкие update, частые scan"],
                ["MoR", "дешевле (delete/eq files)", "дороже (merge при read)", "частые точечные правки"],
            ],
        )
        + lab(
            "<ol class=\"lab-steps\"><li>Сравни docs и lakehouse SQL по delete files.</li></ol>",
            "<p>После MoR-delete появятся delete files; compaction/rewrite вернёт «чистый» CoW-подобный вид.</p>",
        )
        + interview(
            "CoW или MoR?",
            "Скажи паттерн update/delete и профиль чтения → trade-off write vs read → compaction как снятие долга.",
        )
        + summary(["ACID через snapshot", "CoW/MoR — trade-off", "compaction обязателен в MoR-мире"])
    )

    W(
        "parts/iceberg/03-evolution.html",
        "Эволюция схемы и партиций",
        2,
        eyebrow="Part II · Iceberg · 35 мин",
        body=objectives(
            [
                "Перечислить безопасные schema evolution.",
                "Объяснить partition evolution и clustering/Z-order.",
            ]
        )
        + """
    <p>Добавление колонок, rename через id, widen типов — по спецификации. Partition evolution меняет spec для <em>новых</em> данных; старые файлы сохраняют старый layout. Clustering/Z-order улучшают locality для фильтров.</p>
"""
        + lab(
            "<ol class=\"lab-steps\"><li>Найди SQL эволюции в lakehouse/sql/iceberg/.</li></ol>",
            "<p>После ADD COLUMN старые файлы читаются с null/default; новые пишут значение.</p>",
        )
        + interview(
            "Как эволюционировать партиции без rewrite всего озера?",
            "Partition evolution: новый spec для новых snapshot; старые данные не обязаны переписываться сразу; query planning учитывает оба.",
        )
        + summary(["Schema by field id", "Partition evolution", "Z-order ≠ магия, нужен rewrite"])
    )

    W(
        "parts/iceberg/04-time-travel.html",
        "Time travel · branches · tags",
        2,
        eyebrow="Part II · Iceberg · 35 мин",
        body=objectives(
            [
                "Считать as-of snapshot/timestamp.",
                "Применить tag/branch для audit и rollback-сценариев.",
            ]
        )
        + """
    <p><strong>time travel</strong> — чтение прошлого снимка. <strong>tag</strong> — именованная метка (например <code>mart_prod_ok</code>). <strong>branch</strong> — изолированная линия коммитов (эксперименты, audit).</p>
    <p>Критично для Part VI: переключение витрин на «хороший» snapshot/tag.</p>
"""
        + lab(
            "<ol class=\"lab-steps\"><li>lakehouse/sql/iceberg/05_time_travel_demo.sql при наличии.</li></ol>",
            "<p>SELECT FOR SYSTEM_TIME AS OF / snapshot_id вернёт прошлое состояние без отката всего озера.</p>",
        )
        + interview(
            "Как откатить ошибочную загрузку в Iceberg?",
            "Не «удалить файлы руками»: cherry-pick/rollback snapshot или читать старый tag и переиздать корректный current; expire — отдельно и осторожно.",
        )
        + summary(["Snapshot id / timestamp", "Tags для prod-якорей", "Branches для изоляции"])
    )

    W(
        "parts/iceberg/05-maintenance.html",
        "Maintenance и экосистема",
        2,
        eyebrow="Part II · Iceberg · 40 мин",
        body=objectives(
            [
                "Назвать compaction, expire snapshots, orphan cleanup.",
                "Связать Spark/Flink/Trino/CH в экосистеме.",
            ]
        )
        + """
    <p><strong>maintenance</strong> (обслуживание) — регулярные работы: compaction, expire snapshots, remove orphan files. Иначе озеро деградирует.</p>
"""
        + table_block(
            "Движки вокруг Iceberg",
            [("Движок", "имя"), ("Сильная сторона", "роль")],
            ["Движок", "Сильная сторона"],
            [
                ["Spark", "ETL, rewrite, maintenance jobs"],
                ["Trino", "ad-hoc SQL, federation"],
                ["Flink", "streaming writes"],
                ["ClickHouse", "read / загрузка в marts"],
            ],
        )
        + lab(
            "<ol class=\"lab-steps\"><li>docs/iceberg/compaction-and-maintenance.md</li></ol>",
            "<p>Поймёте порядок: compact → expire → delete orphans; неправильный порядок опасен.</p>",
        )
        + interview(
            "Что будет без compaction?",
            "Мелкие файлы → взрыв planning/scan latency → дорогой listing; MoR копит delete files.",
        )
        + summary(["Maintenance по расписанию", "Порядок операций важен", "Экосистема = много compute"])
    )

    # Part III Spark
    W(
        "parts/spark/01-runtime-dag.html",
        "Runtime · jobs · DAG",
        2,
        eyebrow="Part III · Spark · 40 мин",
        body=objectives(
            [
                "Объяснить Driver/Executor, job/stage/task.",
                "Сравнить с MapReduce на собесе.",
            ]
        )
        + """
    <figure class="diagram"><img src="../../assets/img/spark-dag-memory.svg" alt="dag" /><figcaption class="figcap">DAG и память</figcaption></figure>
    <p>Driver строит план; executors считают; граница stage — shuffle. Vs MapReduce: DAG + in-memory + ленивые трансформации, не жёсткий map→reduce диск на каждый шаг.</p>
"""
        + lab(
            "<ol class=\"lab-steps\"><li>Открой lakehouse/spark jobs в репо.</li></ol>",
            "<p>В UI Spark увидите stages; shuffle stage обычно самый дорогой.</p>",
        )
        + interview(
            "Что такое stage?",
            "Кусок DAG между shuffle-зависимостями; tasks = параллелизм по partition; wide vs narrow transformation.",
        )
        + summary(["Driver≠Executor", "Shuffle режет stages", "Spark ≠ MR 1:1"])
    )

    W(
        "parts/spark/02-catalyst-shuffle.html",
        "Catalyst · Tungsten · shuffle",
        2,
        eyebrow="Part III · Spark · 40 мин",
        body=objectives(
            [
                "Описать Catalyst и Tungsten.",
                "Назвать причины OOM и роль dynamic allocation.",
            ]
        )
        + """
    <p><strong>Catalyst</strong> — оптимизатор; <strong>Tungsten</strong> — исполнение (codegen, off-heap). Shuffle — главная стоимость. Память: execution vs storage. Dynamic allocation — масштабировать executors.</p>
"""
        + interview(
            "Почему падает с OOM на join?",
            "Перекос партиций / broadcast слишком большой / нет партиционирования → смотри stage shuffle read, AQE, salting.",
        )
        + summary(["Catalyst планирует", "Tungsten исполняет", "Shuffle и skew — ловушки"])
        + lab(
            "<p>Просмотрите конфиги spark в lakehouse/spark.</p>",
            "<p>Увидите типичные spark.sql.* и ресурсы executors.</p>",
        )
    )

    W(
        "parts/spark/03-iceberg-writes.html",
        "Запись в Iceberg",
        2,
        eyebrow="Part III · Spark · 35 мин",
        body=objectives(
            [
                "Описать append/overwrite/merge в Iceberg из Spark.",
                "Связать с compaction job.",
            ]
        )
        + """
    <p>Spark — основной writer озера в PolyLake: ETL в Iceberg, rewrite/compaction. Идемпотентность партиций и commit snapshot — контракт platform DE.</p>
"""
        + lab(
            "<ol class=\"lab-steps\"><li>scripts / lakehouse/spark run-job при наличии.</li></ol>",
            "<p>Появится новый snapshot в каталоге; Trino/CH смогут прочитать.</p>",
        )
        + interview(
            "Как писать идемпотентно в Iceberg?",
            "Детерминированные partition overwrite / MERGE по бизнес-ключу / idempotent DAG interval → не плодить дубли при retry Airflow.",
        )
        + summary(["Spark пишет snapshot", "Retry → идемпотентность", "Compaction отдельным job"])
    )

    # Part IV Trino
    W(
        "parts/trino/01-mpp-connectors.html",
        "MPP · connectors · CBO",
        2,
        eyebrow="Part IV · Trino · 35 мин",
        body=objectives(
            ["Описать coordinator/workers", "Роль connector и CBO"]
        )
        + """
    <figure class="diagram"><img src="../../assets/img/trino-mpp.svg" alt="trino" /><figcaption class="figcap">MPP: coordinator + workers</figcaption></figure>
    <p>Trino — MPP SQL-движок. Connector даёт splits; CBO выбирает join order по статистикам.</p>
"""
        + interview(
            "Где считается запрос Trino?",
            "Coordinator планирует; workers исполняют; данные по возможности pushdown в connector; не путать с Spark driver/executor именами.",
        )
        + summary(["Coordinator/Workers", "Connectors", "CBO нуждается в stats"])
        + lab(
            "<p>Выполни SELECT через Trino к Iceberg каталогу стенда.</p>",
            "<p>Запрос распределится по workers; EXPLAIN покажет фрагменты.</p>",
        )
    )

    W(
        "parts/trino/02-iceberg-federation.html",
        "Iceberg · federation · vs Spark",
        2,
        eyebrow="Part IV · Trino · 30 мин",
        body=objectives(
            ["Federation use-cases", "Когда Trino vs Spark"]
        )
        + """
    <figure class="diagram"><img src="../../assets/img/spark-vs-trino-vs-ch.svg" alt="compare" /><figcaption class="figcap">Роли Spark / Trino / CH</figcaption></figure>
"""
        + table_block(
            "Trino vs Spark",
            [("Критерий", "ось"), ("Trino", "профиль"), ("Spark", "профиль")],
            ["Критерий", "Trino", "Spark"],
            [
                ["Интерактивный SQL", "сильный", "слабее latency"],
                ["Тяжёлый ETL / rewrite", "не основной", "сильный"],
                ["Federation", "сильный", "через connectors/jobs"],
            ],
        )
        + interview(
            "Почему не заменить Spark Trino?",
            "Разные цены latency и модели исполнения; rewrite/compaction и тяжёлые shuffle — Spark; ad-hoc — Trino.",
        )
        + summary(["Iceberg connector", "Federation", "Не конкурируют 1:1 со Spark"])
        + lab("<p>Сверьте EXPLAIN Iceberg scan в Trino.</p>", "<p>Увидите prune по манифестам.</p>")
    )

    # Part V K8s
    W(
        "parts/k8s/01-cluster-model.html",
        "Модель кластера",
        2,
        eyebrow="Part V · Kubernetes · 35 мин",
        body=objectives(
            ["Control plane vs workers", "Объяснить reconcile"]
        )
        + """
    <figure class="diagram"><img src="../../assets/img/k8s-reconcile.svg" alt="reconcile" /><figcaption class="figcap">desired → actual → reconcile</figcaption></figure>
    <p>API server, etcd, controllers, scheduler; на нодах kubelet. Вы декларируете desired state в манифестах.</p>
"""
        + interview(
            "Что такое reconcile?",
            "Контроллер сравнивает желаемое и факт и итеративно сходится; основа GitOps и операторов.",
        )
        + summary(["Декларативность", "Reconcile loop", "kind для локали"])
        + lab(
            "<p>kind / kubectl get nodes на учебном кластере.</p>",
            "<p>Увидите control-plane и worker nodes.</p>",
        )
    )

    W(
        "parts/k8s/02-workloads.html",
        "Workload · storage · сеть",
        2,
        eyebrow="Part V · Kubernetes · 40 мин",
        body=objectives(
            [
                "Pod/Deployment/STS/Service/Ingress/PVC/HPA/RBAC/NetPol/Helm.",
            ]
        )
        + table_block(
            "Объекты must-know для Platform DE",
            [("Объект", "имя"), ("Зачем", "роль")],
            ["Объект", "Зачем"],
            [
                ["Deployment", "stateless сервисы (Trino coordinator UI, BI)"],
                ["StatefulSet", "Stateful: CH, брокеры — стабильные имена/диски"],
                ["Service", "DNS/VIP к подам"],
                ["Ingress", "внешний HTTP"],
                ["PVC", "постоянные диски"],
                ["HPA", "автомасштаб"],
                ["RBAC", "доступ к API"],
                ["NetworkPolicy", "сегментация"],
                ["Helm", "пакетная установка values"],
            ],
        )
        + interview(
            "Deployment или StatefulSet для ClickHouse?",
            "Нужна идентичность и PVC по ординалу — STS; чистый stateless API — Deployment; на собесе свяжи с репликами и дисками.",
        )
        + summary(["Правильный объект под задачу", "PVC+STS для данных", "Helm values = конфиг среды"])
        + lab("<p>kubectl explain / apply из k8s/.</p>", "<p>Поды появятся; PVC Bound.</p>")
    )

    W(
        "parts/k8s/03-polylake.html",
        "PolyLake на K8s",
        2,
        eyebrow="Part V · Kubernetes · 30 мин",
        body=objectives(
            ["Как стенд кладётся в kind/Helm", "Сосуществование с Compose"]
        )
        + """
    <figure class="diagram"><img src="../../assets/img/kind-port-coexist.svg" alt="kind" /><figcaption class="figcap">kind рядом с Compose — порты</figcaption></figure>
    <p>Namespace <code>polylake</code>, chart <code>k8s/helm/polylake/</code>. Compose остаётся для быстрого DE-цикла; K8s — платформенный трек.</p>
"""
        + interview(
            "Зачем K8s, если есть Compose?",
            "Compose — локальная скорость; K8s — reconcile, HPA, RBAC, приближение к прод-платформе.",
        )
        + summary(["Helm chart polylake", "kind coexist", "Манифесты в k8s/"])
        + lab("<p>См. docs/kubernetes и scripts kind.</p>", "<p>Кластер поднимется рядом с Compose при правильных портах.</p>")
    )

    gen_part_vi_vii()


def gen_part_vi_vii():
    W(
        "parts/wiring/01-polylake-map.html",
        "Карта PolyLake и wiring",
        2,
        eyebrow="Part VI · Wiring · 30 мин",
        body=objectives(
            [
                "Нарисовать wiring сервисов PolyLake.",
                "Связать домены TransitPulse / MarketPulse / SensorGrid с паттернами.",
            ]
        )
        + """
    <figure class="diagram"><img src="../../assets/img/polylake-map.svg" alt="map" /><figcaption class="figcap">Карта стенда</figcaption></figure>
    <figure class="diagram"><img src="../../assets/img/polylake-dataflow.svg" alt="flow" /><figcaption class="figcap">Потоки данных</figcaption></figure>
    <p><strong>wiring</strong> (обвязка) — Kafka→CH; Spark→Iceberg→Trino/CH; Airflow дергает jobs; BI читает marts; K8s деплоит платформу.</p>
"""
        + summary(["PolyLake = зонтик стенда", "Три домена — три паттерна", "Wiring важнее логотипа"])
        + interview(
            "Что такое PolyLake?",
            "Учебная платформа/стенд репозитория, не продукт; назови компоненты и hot/cold.",
        )
        + lab(
            "<ol class=\"lab-steps\"><li>bootstrap.ps1 + smoke.ps1</li></ol>",
            "<p>Контейнеры polylake-* healthy; порты 8123/9000/9092 живы.</p>",
        )
    )

    W(
        "parts/wiring/02-decision-matrix.html",
        "Decision matrix",
        2,
        eyebrow="Part VI · Wiring · 35 мин",
        body=objectives(["Выбрать инструмент по latency/стоимости/семантике"])
        + table_block(
            "Когда что брать",
            [("Задача", "сценарий"), ("Выбор", "инструмент"), ("Почему", "аргумент")],
            ["Задача", "Выбор", "Почему"],
            [
                ["Дашборд p95 &lt; 1s", "ClickHouse marts", "локальные parts, MV"],
                ["История 5 лет + time travel", "Iceberg", "снимки, дешёвое хранение"],
                ["Nightly ETL 2TB", "Spark", "shuffle/rewrite"],
                ["Ad-hoc JOIN озера и JDBC", "Trino", "federation"],
                ["Расписание и backfill", "Airflow", "зависимости DAG"],
                ["Деплой HA", "Kubernetes", "reconcile/HPA"],
            ],
        )
        + """
    <figure class="diagram"><img src="../../assets/img/spark-vs-trino-vs-ch.svg" alt="vs" /></figure>
"""
        + interview(
            "Почему не всё в ClickHouse?",
            "Стоимость долгого хранения, time travel, многописатели озера, отделение compute — lakehouse; CH — serving.",
        )
        + summary(["Матрица > фанатизм", "Связка инструментов", "См. mart reload"])
        + lab("<p>Пройдите вопрос «куда положить факт 3 лет» вслух.</p>", "<p>Ответ упрётся в Iceberg+CH mart.</p>")
    )

    # Data Vault 2.0 — NEW exhaustive
    W(
        "parts/wiring/03-data-vault.html",
        "Data Vault 2.0",
        2,
        eyebrow="Part VI · Data Vault · 50 мин",
        body=objectives(
            [
                "Определить hub / link / satellite.",
                "Спроектировать DV2-фрагмент для TransitPulse и MarketPulse.",
                "Объяснить, зачем Platform DE DV2 (аудит, источники, история).",
            ]
        )
        + """
    <p class="lead">Data Vault 2.0 — методология моделирования корпоративного сырого слоя: бизнес-ключи, связи и история атрибутов разделены. Для platform DE это способ принять много источников и меняющиеся атрибуты без ломки фактов.</p>
    <h2 id="analogy">Аналогия</h2>
    <p>Hub — карточка паспорта человека (стабильный ключ). Link — запись «кто с кем связан». Satellite — смена адреса и телефона во времени. Не смешивайте адрес в «карточке связи».</p>
    <h2 id="model">Точная модель</h2>
"""
        + table_block(
            "Элементы DV2",
            [("Элемент", "имя"), ("Содержит", "наполнение"), ("Не содержит", "антипаттерн")],
            ["Элемент", "Содержит", "Не содержит"],
            [
                ["Hub", "business key + load_dts + record_source", "описательные атрибуты"],
                ["Link", "hash ключей связанных hubs + load meta", "атрибуты вроде «статус»"],
                ["Satellite", "атрибуты + hashdiff + load_dts + source", "бизнес-ключ без связи с hub/link"],
            ],
        )
        + """
    <h2 id="transit">Пример: TransitPulse</h2>
    <div class="mermaid">
flowchart LR
  H_TRIP[Hub_Trip trip_bk]
  H_DRV[Hub_Driver]
  H_RDR[Hub_Rider]
  L_RIDE[Link_Ride trip-driver-rider]
  S_TRIP[Sat_Trip_Status fare status]
  S_DRV[Sat_Driver_Profile]
  H_TRIP --> L_RIDE
  H_DRV --> L_RIDE
  H_RDR --> L_RIDE
  H_TRIP --> S_TRIP
  H_DRV --> S_DRV
    </div>
"""
        + code_panel(
            "docs/domains/transitpulse.md",
            """-- Эскиз (PostgreSQL/Iceberg SQL-like)
<span class="hl-add">CREATE TABLE raw.hub_trip (
  hk_trip BINARY, trip_bk STRING, load_dts TIMESTAMP, record_source STRING
);</span>
<span class="hl-add">CREATE TABLE raw.link_ride (
  hk_ride BINARY, hk_trip BINARY, hk_driver BINARY, hk_rider BINARY,
  load_dts TIMESTAMP, record_source STRING
);</span>
<span class="hl-add">CREATE TABLE raw.sat_trip_status (
  hk_trip BINARY, load_dts TIMESTAMP, hashdiff BINARY,
  fare DECIMAL, status STRING, record_source STRING
);</span>""",
            "<dl><dt>hk_*</dt><dd>hash-ключ стабилизирует BK из разных систем.</dd><dt>hashdiff</dt><dd>меняет satellite только при реальном изменении атрибутов.</dd><dt>record_source</dt><dd>обязателен для аудита многоисточниковости.</dd></dl>",
        )
        + """
    <h2 id="market">Пример: MarketPulse</h2>
    <p>Hub_Order, Hub_SKU, Hub_Seller; Link_Order_Item; Sat_Order_Payment, Sat_SKU_Price. Цена SKU исторится в satellite — не переписывайте hub.</p>
    <h2 id="loads">Паттерны загрузки</h2>
    <ul>
      <li><strong>Hubs/Links:</strong> insert-only новых ключей/связей (idempotent по hash key).</li>
      <li><strong>Satellites:</strong> append при изменении hashdiff; текущая строка = max(load_dts).</li>
      <li><strong>Business Vault / marts:</strong> поверх DV строятся пит-таблицы и витрины для BI (часто уже в CH).</li>
    </ul>
    <div class="callout callout-info"><p class="callout-title">Зачем Platform DE</p>
    <p>Много источников, поздние атрибуты, аудит «откуда пришло», независимый load по системам, история без UPDATE-in-place в сырье. DV2 хорошо ложится в Iceberg (append snapshots) + оркестрацию Airflow.</p></div>
"""
        + lab(
            """<ol class="lab-steps">
        <li>Нарисуйте hubs/links/sats для TransitPulse trip на бумаге.</li>
        <li>Скажите, куда пойдёт изменение fare — (ответ: satellite).</li>
        <li>Свяжите с mart reload: DV/raw в Iceberg → snapshot → CH mart.</li>
      </ol>""",
            "<p>Получите модель, где повторная загрузка того же BK не плодит hub, а смена fare добавляет строку sat; витрина читает «текущий» sat.</p>",
        )
        + interview(
            "Что такое Data Vault 2.0 и зачем он на озере?",
            "Hub/link/sat → insert-only история → много источников и аудит → поверх — business vault/marts; на Iceberg append+snapshot естественно; не путать DV с Kimball star как единственным слоем.",
        )
        + summary(
            [
                "Hub = BK; Link = связь; Sat = история атрибутов.",
                "Load идемпотентен по hash keys / hashdiff.",
                "Marts/BI — отдельный слой поверх DV.",
            ]
        ),
    )

    # Airflow — NEW
    W(
        "parts/wiring/04-airflow.html",
        "Apache Airflow",
        2,
        eyebrow="Part VI · Airflow · 45 мин",
        body=objectives(
            [
                "Собрать практики: DAG, schedule, sensors, XCom, idempotency, backfill, pools, SLA.",
                "Описать паттерны reload Iceberg/CH.",
                "Знать, куда смотреть в репо: airflow/ (sibling может добавить DAG).",
            ]
        )
        + """
    <p class="lead">Airflow оркестрирует <em>зависимости и расписание</em>, а не заменяет Spark/CH. Task должен быть идемпотентным.</p>
    <h2 id="core">Ядро</h2>
"""
        + table_block(
            "Практики Airflow",
            [("Тема", "имя"), ("Правило", "как делать"), ("Антипаттерн", "как не надо")],
            ["Тема", "Правило", "Антипаттерн"],
            [
                ["DAG", "явные зависимости, маленькие task", "монолит на 2000 строк"],
                ["Schedule", "data interval понятен", "использовать now() внутри логики"],
                ["Sensors", "poke/reschedule с таймаутом", "вечный sensor без timeout"],
                ["XCom", "мелкие метаданные (paths, ids)", "пихать датафреймы"],
                ["Idempotency", "повтор безопасен", "append без ключа при retry"],
                ["Backfill", "догон интервалов осознанно", "backfill ломает downstream SLA"],
                ["Pools", "лимит параллелизма к CH/Spark", "DDOS своего же кластера"],
                ["SLA", "алерт на просрочку", "SLA без владельца"],
            ],
        )
        + """
    <h2 id="patterns">Паттерны PolyLake</h2>
    <div class="mermaid">
flowchart TB
  S[sensor: snapshot ready] --> SP[Spark: Iceberg ETL]
  SP --> TAG[tag snapshot mart_candidate]
  TAG --> LOAD[CH: load snapshot → staging]
  LOAD --> MART[CH: build marts]
  MART --> BI[BI refresh / notify]
  MART -->|dq fail| ROLL[switch tag / prior snapshot]
  ROLL --> LOAD
    </div>
"""
        + code_panel(
            "airflow/dags/polylake_mart_reload.py",
            """# Ожидаемый путь (sibling может добавить файл)
<span class="hl-add">with DAG("polylake_mart_reload", schedule="@hourly", ... ) as dag:</span>
<span class="hl-add">    wait = ExternalTaskSensor(...)  # или HttpSensor на catalog</span>
<span class="hl-add">    spark = BashOperator(task_id="spark_etl", ...)</span>
<span class="hl-add">    load_ch = BashOperator(task_id="ch_load_snapshot", ...)</span>
<span class="hl-add">    wait >> spark >> load_ch</span>""",
            "<dl><dt>airflow/dags/</dt><dd>Каноническое место DAG в репо; если файла ещё нет — глава задаёт контракт для sibling.</dd><dt>Idempotent load</dt><dd>CH: TRUNCATE staging / PARTITION REPLACE по interval.</dd></dl>",
        )
        + """
    <div class="callout callout-warn"><p class="callout-title">XCom</p>
    <p>Передавайте snapshot_id и path, не таблицы. Большие данные — в Iceberg/CH.</p></div>
"""
        + lab(
            """<ol class="lab-steps">
        <li>Проверьте, появился ли каталог <code>airflow/</code> (sibling).</li>
        <li>Если да — откройте DAG кнопкой «Открыть файл».</li>
        <li>Если нет — набросайте DAG на бумаге по схеме выше.</li>
      </ol>""",
            "<p>При наличии Airflow в Compose: DAG станет Visible в UI, sensor дождётся условия, task залогирует snapshot_id. Без Airflow вы всё равно закрепите контракт оркестрации.</p>",
        )
        + interview(
            "Как оркестровать reload витрин из Iceberg в CH?",
            "Sensor готовности снимка → Spark/noop → передать snapshot_id через XCom → идемпотентная загрузка в CH → DQ → publish mart → при fail switch tag/snapshot; pools на CH.",
        )
        + summary(
            [
                "Airflow = зависимости+время, не compute.",
                "Идемпотентность и мелкий XCom.",
                "Контракт путей: airflow/dags/.",
            ]
        ),
    )

    # BI — NEW
    W(
        "parts/wiring/05-bi-dashboards.html",
        "BI над витринами CH",
        2,
        eyebrow="Part VI · BI · 30 мин",
        body=objectives(
            [
                "Подключить BI (Metabase или Superset — что реализует sibling) к CH marts.",
                "Объяснить, почему BI не должен читать сырой DV/озеро на горячем пути.",
            ]
        )
        + """
    <p class="lead">BI смотрит на <strong>marts</strong> в ClickHouse: готовые зёрна, стабильные имена метрик, быстрые сканы. Сырой Iceberg/DV — для инженеров и Trino ad-hoc.</p>
"""
        + table_block(
            "Слой обслуживания BI",
            [("Слой", "где"), ("Потребитель", "кто"), ("SLA", "ожидание")],
            ["Слой", "Потребитель", "SLA"],
            [
                ["Iceberg raw/DV", "DE / Trino", "минуты–часы ok"],
                ["CH staging", "пайплайн", "внутренний"],
                ["CH marts", "BI dashboards", "секунды"],
            ],
        )
        + code_panel(
            "bi/README.md",
            """# Ожидаемые пути (sibling):
# bi/metabase/ или bi/superset/
# compose сервис bi → CLICKHOUSE_HOST=polylake-ch-01
<span class="hl-add"># Дашборд: TransitPulse trips_by_city_day</span>
<span class="hl-add"># Источник: demo.mart_tp_trips_daily</span>""",
            "<dl><dt>bi/</dt><dd>Канон для демо BI. Пока файла нет — используйте главу как ТЗ.</dd></dl>",
        )
        + """
    <div class="callout callout-info"><p class="callout-title">Связь с snapshot switch</p>
    <p>После reload marts BI либо кеши сбрасываются, либо читают атомарно переключённую таблицу/view — см. следующую главу.</p></div>
"""
        + lab(
            """<ol class="lab-steps">
        <li>Найдите сервис BI в compose (если sibling добавил).</li>
        <li>Подключите JDBC/HTTP к CH и постройте 1 график по mart.</li>
      </ol>""",
            "<p>Дашборд покажет агрегаты из MergeTree; после mart reload цифры обновятся без смены SQL в BI (если имя mart стабильно).</p>",
        )
        + interview(
            "Почему BI не в Trino на озере для CEO-дашборда?",
            "Latency и предсказуемость: marts в CH; озеро — история и гибкость; гибрид допустим для ad-hoc.",
        )
        + summary(["BI → CH marts", "Стабильные имена витрин", "Путь bi/ в репо"])
    )

    # Mart reload — CRITICAL NEW
    W(
        "parts/wiring/06-mart-reload.html",
        "Mart reload · snapshot switch",
        2,
        eyebrow="Part VI · Критический сценарий · 45 мин",
        body=objectives(
            [
                "Рассказать storyboard: много snapshot → load в CH → marts → BI → ошибка → switch snapshot → reload → refresh.",
                "Связать Iceberg tags/time travel, Airflow и BI.",
                "Дать interview framing для Platform DE.",
            ]
        )
        + """
    <p class="lead">Это главный «платформенный сюжет» учебника: озеро хранит историю снимков; serving-слой переключаемо перезагружается.</p>
    <h2 id="storyboard">Storyboard</h2>
    <div class="mermaid">
sequenceDiagram
  participant Ice as Iceberg/MinIO
  participant Cat as Catalog
  participant AF as Airflow
  participant CH as ClickHouse
  participant BI as BI
  Note over Ice,Cat: Много snapshots (s100..s110)
  AF->>Cat: выбрать tag mart_ok / snapshot s108
  AF->>CH: load s108 → staging
  CH->>CH: построить marts
  CH->>BI: данные для дашбордов
  Note over BI: Обнаружена ошибка метрики
  AF->>Cat: switch на tag mart_ok_prev (s105)
  AF->>CH: reload staging из s105
  CH->>CH: rebuild marts (идемпотентно)
  CH->>BI: refresh / новая версия view
    </div>
"""
        + table_block(
            "Шаги runbook",
            [("Шаг", "№"), ("Действие", "что делаем"), ("Артефакт", "где видно")],
            ["Шаг", "Действие", "Артефакт"],
            [
                ["1", "Найти «плохой» и «хороший» snapshot/tag", "Iceberg history / tags"],
                ["2", "Остановить publish (или переключить traffic на prev mart)", "Airflow / feature flag"],
                ["3", "Загрузить выбранный snapshot в CH staging", "INSERT SELECT iceberg() / Spark→CH"],
                ["4", "Пересобрать marts (PARTITION REPLACE / EXCHANGE)", "demo.mart_*"],
                ["5", "DQ checks", "row count, checksum vs Trino"],
                ["6", "Обновить BI кеш / exchange table", "дашборды"],
            ],
        )
        + """
    <h2 id="why">Зачем так (platform DE)</h2>
    <ul>
      <li>Озеро — source of truth с time travel; CH — ускоритель serving.</li>
      <li>Ошибка в трансформации не требует «пилить S3» — переключаете указатель/загрузку.</li>
      <li>Идемпотентный reload + атомарный EXCHANGE в CH уменьшает окно неконсистентности BI.</li>
    </ul>
    <figure class="diagram"><img src="../../assets/img/catalog-pointer-swap.svg" alt="pointer" /><figcaption class="figcap">В озере меняется указатель/выбор снимка; в CH — перезагрузка витрин</figcaption></figure>
"""
        + code_panel(
            "clickhouse/sql/28_iceberg_read.sql",
            """-- Эскиз reload (идея; точные имена — по стенду)
<span class="hl-add">-- 1) читаем нужный snapshot</span>
<span class="hl-add">INSERT INTO demo.stg_tp_trips</span>
<span class="hl-add">SELECT * FROM iceberg('...', SETTINGS ... /* snapshot/tag */);</span>
<span class="hl-add">-- 2) строим mart</span>
<span class="hl-add">TRUNCATE demo.mart_tp_trips_daily;</span>
<span class="hl-add">INSERT INTO demo.mart_tp_trips_daily SELECT ... FROM demo.stg_tp_trips;</span>
<span class="hl-add">-- 3) EXCHANGE/rename для атомарности (если используете пару mart_a/mart_b)</span>""",
            "<dl><dt>snapshot/tag</dt><dd>Берите из catalog history; tag mart_prod_ok — якорь.</dd><dt>EXCHANGE</dt><dd>Классика blue/green витрин в CH.</dd></dl>",
        )
        + lab(
            f"""<ol class="lab-steps">
        <li>Убедитесь, что warehouse заполнен (Spark ETL).</li>
        <li>{open_file_btn('clickhouse/sql/28_iceberg_read.sql')} — чтение.</li>
        <li>Отметьте два snapshot_id; опишите rollback plan устно.</li>
        <li>Если есть <code>airflow/dags/</code> — откройте reload DAG.</li>
      </ol>""",
            """<p>Вы увидите данные снимка в CH; смена snapshot_id в загрузке даст другой состав строк; после пересборки mart дашборд (при наличии BI) покажет прежние «правильные» цифры.
            Если BI/Airflow ещё не в Compose — отрабатываете runbook на SQL+устном пересказе: этого достаточно для собеса platform DE.</p>""",
        )
        + interview(
            "У вас в озере 200 snapshot, витрины в CH покраснели. Что делаете?",
            "Диагноз DQ → найти last known good tag → остановить publish → идемпотентный reload из снимка → rebuild marts (EXCHANGE) → refresh BI → постмортем пайплайна; не удалять data files руками.",
        )
        + summary(
            [
                "Snapshot — валюта отката.",
                "CH marts перезагружаемы и идемпотентны.",
                "Airflow+tags+BI = операционный контур.",
            ]
        ),
    )

    # Part VII
    W(
        "best-practices.html",
        "Best practices",
        0,
        eyebrow="Part VII · Практики · 45 мин",
        body=objectives(["Собрать must-follow практики по каждому слою"])
        + table_block(
            "ClickHouse",
            [("Практика", "что"), ("Почему", "зачем")],
            ["Практика", "Почему"],
            [
                ["Батчить INSERT / async_insert", "не взрывать parts"],
                ["ORDER BY под фильтры", "sparse index"],
                ["TTL TO VOLUME + policy", "стоимость хранения"],
                ["MV/projection вместо FINAL на hot", "latency"],
                ["Смотреть system.parts/merges", "ранний сигнал"],
            ],
        )
        + table_block(
            "Iceberg",
            [("Практика", "что"), ("Почему", "зачем")],
            ["Практика", "Почему"],
            [
                ["Регулярный compaction", "мелкие файлы"],
                ["Expire snapshots по политике", "рост метаданных"],
                ["Tags на prod-якоря", "mart reload"],
                ["Не чистить orphans до expire", "безопасность"],
            ],
        )
        + table_block(
            "Spark / Trino / K8s / Airflow / DV / BI",
            [("Слой", "имя"), ("Практика", "правило")],
            ["Слой", "Практика"],
            [
                ["Spark", "идемпотентные overwrite; следить shuffle/skew"],
                ["Trino", "stats для CBO; не заменять ETL"],
                ["K8s", "STS+PVC для stateful; RBAC least privilege"],
                ["Airflow", "мелкий XCom; pools; SLA с владельцем"],
                ["DV2", "insert-only hubs/links; sat по hashdiff"],
                ["BI", "только marts; стабильные имена"],
            ],
        )
        + summary(["Практика = снятый инцидент", "Связывайте слои", "См. interview matrix"])
        + interview(
            "Назовите 5 практик platform DE на lakehouse+CH",
            "compaction+tags; идемпотентный ETL; CH keys+TTL tiers; orchestrated mart reload; BI на marts.",
        )
        + lab("<p>Пройдитесь чеклистом по своему стенду.</p>", "<p>Отметите пробелы: policy TTL, tags, DAG.</p>")
    )

    W(
        "parts/practice/01-labs-map.html",
        "Карта лаб",
        2,
        eyebrow="Part VII · Labs · 20 мин",
        body=objectives(["Связать главы с SQL/scripts"])
        + table_block(
            "Labs map",
            [("Глава", "курс"), ("Артефакт", "путь"), ("Статус", "ожидание")],
            ["Глава", "Артефакт", "Статус"],
            [
                ["CH TTL cold", "clickhouse/sql/07_…", "есть; policy optional"],
                ["CH matrix 01–29", "clickhouse/sql/", "есть"],
                ["Iceberg SQL", "lakehouse/sql/iceberg/", "по стенду"],
                ["Spark jobs", "lakehouse/spark/", "по стенду"],
                ["Airflow DAGs", "airflow/dags/", "sibling"],
                ["BI", "bi/", "sibling"],
                ["Mart reload", "28 + wiring/06", "runbook"],
                ["K8s", "k8s/helm/polylake/", "есть"],
            ],
        )
        + summary(["Лаба необязательна для чтения", "Кнопки Открыть файл", "Sibling пути зарезервированы"])
        + interview("Где доказательство навыка?", "SQL в репо + RUN_LOG + устный runbook mart reload.")
        + lab("<p>Выберите 3 лабы под вашу роль.</p>", "<p>Получите короткий план на неделю.</p>")
    )

    # Interview — with эталонные ответы via INTERVIEW_ANSWERS
    interview_body = objectives(
        [
            "Закрыть вопросы SubQuery/Iceberg, YC-style CH, K8s, Spark/Trino, DV, Airflow, mart reload.",
            "Открывать эталонный ответ в popup.",
        ]
    ) + """
    <div class="callout callout-info"><p class="callout-title">Как пользоваться</p>
    <p>Колонка «Эталонный ответ» открывает модалку с полным ответом уровня DE/Platform DE и ссылками на скрипты.</p></div>
"""
    # Build compact tables with buttons
    def iq(rows, section_id, title):
        trs = ""
        for i, (qid, q, depth) in enumerate(rows, 1):
            trs += f"""<tr>
              <td>{i}</td><td>{q}</td><td>{depth}</td>
              <td><button type="button" class="btn btn-primary" data-interview-id="{qid}">Эталонный ответ</button></td>
            </tr>"""
        return f"""
    <section id="{section_id}">
      <h2>{title}</h2>
      <div class="table-block">
        <div class="table-legend">
          <strong>{title}</strong>
          <ul>
            <li><strong>#</strong> — номер</li>
            <li><strong>Вопрос</strong> — формулировка</li>
            <li><strong>Глубина</strong> — L1/L2/L3</li>
            <li><strong>Эталонный ответ</strong> — popup</li>
          </ul>
        </div>
        <div class="table-wrap">
          <table>
            <thead><tr><th>#</th><th>Вопрос</th><th>Глубина</th><th>Эталонный ответ</th></tr></thead>
            <tbody>{trs}</tbody>
          </table>
        </div>
      </div>
    </section>
"""

    interview_body += iq(
        [
            ("ice1", "Что такое Iceberg vs просто Parquet в S3?", "L2"),
            ("ice2", "Metadata stack Iceberg?", "L2"),
            ("ice3", "CoW vs MoR?", "L3"),
            ("ice4", "Time travel / tag / branch?", "L2"),
            ("ice5", "Maintenance: compaction, expire, orphans?", "L3"),
        ],
        "iceberg",
        "Apache Iceberg",
    )
    interview_body += iq(
        [
            ("ch1", "Почему ClickHouse быстрый?", "L2"),
            ("ch2", "PRIMARY KEY vs ORDER BY?", "L2"),
            ("ch3", "TTL TO VOLUME / hot-cold?", "L3"),
            ("ch4", "MV vs projection vs dictionary?", "L2"),
            ("ch5", "Shard vs replica, роль Keeper?", "L2"),
        ],
        "ch",
        "ClickHouse",
    )
    interview_body += iq(
        [
            ("sp1", "Driver / executor / stage / shuffle?", "L2"),
            ("tr1", "Trino vs Spark?", "L2"),
            ("k8s1", "Reconcile? Deployment vs StatefulSet?", "L2"),
            ("dv1", "Hub / link / satellite?", "L2"),
            ("af1", "Идемпотентный DAG и XCom?", "L2"),
            ("mart1", "Snapshot switch → reload marts → BI?", "L3"),
        ],
        "platform",
        "Spark · Trino · K8s · DV · Airflow · Marts",
    )
    interview_body += summary(
        [
            "Эталон = тезис → механизм → trade-off → вывод.",
            "Всегда ссылайся на артефакт репо.",
            "Mart reload — must для Platform DE.",
        ]
    )
    interview_body += lab(
        "<p>Ответьте вслух на 5 кнопок подряд.</p>",
        "<p>Сверите с эталоном в popup; отметьте пробелы.</p>",
    )
    interview_body += """
  <script src="../../assets/js/interview-answers.js"></script>
"""
    # Fix: script should be outside main - inject via write wrapper. We'll append script in footer by custom write.
    path = ROOT / "parts/practice/02-interview-matrix.html"
    # Use shell but inject answers script before nav
    html = shell_mod.shell(
        "Interview matrix",
        2,
        interview_body.replace(
            '<script src="../../assets/js/interview-answers.js"></script>', ""
        ),
        "Part VII · Interview · 60 мин",
    )
    html = html.replace(
        '<script src="../../assets/js/curriculum.js"></script>',
        '<script src="../../assets/js/interview-answers.js"></script>\n  <script src="../../assets/js/curriculum.js"></script>',
    )
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(html, encoding="utf-8")
    print("wrote parts/practice/02-interview-matrix.html")


if __name__ == "__main__":
    main()
    print("ALL PAGES GENERATED")
