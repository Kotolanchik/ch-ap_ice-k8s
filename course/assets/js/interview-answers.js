/**
 * Эталонные ответы для Interview matrix (popup via CourseModals).
 */
(function (global) {
  "use strict";

  function p(html) {
    return html;
  }

  global.INTERVIEW_ANSWERS = {
    ice1: {
      question: "Что такое Iceberg vs просто Parquet в S3?",
      answerHtml: p(
        "<p><strong>Тезис:</strong> Iceberg — табличный формат с ACID-снимками и каталогом, а не «директория файлов».</p>" +
          "<p><strong>Опоры:</strong> snapshot + atomic commit указателя в catalog; manifest list→manifest→data files для pruning; schema/partition evolution.</p>" +
          "<p><strong>Trade-off:</strong> нужна maintenance (compaction, expire); без каталога снова ручной ад.</p>" +
          "<p><strong>Вывод:</strong> на собесе противопоставь listing файлов vs snapshot isolation.</p>"
      ),
      scripts: ["docs/architecture/iceberg-internals.md", "docs/iceberg/overview.md"]
    },
    ice2: {
      question: "Metadata stack Iceberg?",
      answerHtml:
        "<p>metadata.json → manifest list → manifests (статистики файлов) → data/delete files. Planning отсекает файлы до чтения Parquet.</p>" +
        '<div class="mermaid">flowchart TD\nM[metadata.json]-->L[manifest list]\nL-->F[manifests]\nF-->D[data files]\n</div>',
      scripts: ["lakehouse/sql/iceberg/11_metadata_tables.sql"]
    },
    ice3: {
      question: "CoW vs MoR?",
      answerHtml:
        "<p><strong>CoW</strong> — перепись data files при изменении: дороже запись, дешевле чтение. <strong>MoR</strong> — delete/eq files: дешевле запись, дороже чтение до compaction. Выбор по профилю update vs scan; compaction снимает долг MoR.</p>",
      scripts: []
    },
    ice4: {
      question: "Time travel / tag / branch?",
      answerHtml:
        "<p>Time travel — чтение as-of snapshot/timestamp. Tag — именованный якорь (mart_prod_ok). Branch — изолированная линия коммитов. Для rollback витрин: грузим good tag, не пилим S3 руками.</p>",
      scripts: ["lakehouse/sql/iceberg/05_time_travel_demo.sql"]
    },
    ice5: {
      question: "Maintenance?",
      answerHtml:
        "<p>Compaction мелких файлов → expire старых snapshots по политике → remove orphan files. Порядок важен. Оркестрация: Spark job / Airflow / CronJob.</p>",
      scripts: ["docs/iceberg/compaction-and-maintenance.md"]
    },
    ch1: {
      question: "Почему ClickHouse быстрый?",
      answerHtml:
        "<p>Columnar + сжатие + partition pruning + sparse primary index по гранулам + marks + векторизация. Не «магия C++». Плохой ORDER BY убивает выигрыш.</p>",
      scripts: ["clickhouse/sql/01_mergetree_basics.sql"]
    },
    ch2: {
      question: "PRIMARY KEY vs ORDER BY?",
      answerHtml:
        "<p>ORDER BY — физический порядок. PRIMARY KEY — префикс для sparse index (по умолчанию = ORDER BY). Это не UNIQUE B-tree.</p>",
      scripts: ["clickhouse/sql/01_mergetree_basics.sql"]
    },
    ch3: {
      question: "TTL TO VOLUME / hot-cold?",
      answerHtml:
        "<p>storage_policy с томами hot/cold → TTL expr TO VOLUME 'cold' переносит parts → позже DELETE. SELECT продолжает работать; меняется стоимость I/O. Смотри system.parts.disk_name. Не путать с Iceberg expire.</p>",
      scripts: ["clickhouse/sql/07_ttl_to_disk_volume.sql", "docs/clickhouse/ttl-complete.md"]
    },
    ch4: {
      question: "MV vs projection vs dictionary?",
      answerHtml:
        "<p>MV — отдельная таблица по потоку INSERT. Projection — альтернативное хранение внутри таблицы. Dictionary — in-memory справочник для dictGet. Разные цены места и прозрачности для SELECT.</p>",
      scripts: [
        "clickhouse/sql/03_aggregating_mergetree_mv.sql",
        "clickhouse/sql/10_projections.sql",
        "clickhouse/sql/11_dictionaries.sql"
      ]
    },
    ch5: {
      question: "Shard vs replica, Keeper?",
      answerHtml:
        "<p>Replica — копия шарда для HA/чтения. Shard — горизонтальный срез данных. Keeper координирует Replicated*. Distributed — прокси по шардам. Quorum — согласованная запись.</p>",
      scripts: ["clickhouse/sql/24_distributed_and_replicated.sql"]
    },
    sp1: {
      question: "Driver / executor / stage / shuffle?",
      answerHtml:
        "<p>Driver планирует; executors считают tasks. Stage — сегмент DAG между shuffle. Shuffle дорогой; skew → OOM/долгие stages. Vs MapReduce: DAG + память + ленивость.</p>",
      scripts: []
    },
    tr1: {
      question: "Trino vs Spark?",
      answerHtml:
        "<p>Trino — интерактивный MPP SQL и federation. Spark — тяжёлый ETL/rewrite/compaction. Не заменяют друг друга; CH — serving marts.</p>",
      scripts: ["docs/operations/spark-vs-trino.md"]
    },
    k8s1: {
      question: "Reconcile? Deployment vs StatefulSet?",
      answerHtml:
        "<p>Reconcile — сходимость desired→actual. Deployment — stateless. StatefulSet — стабильная идентичность и PVC (ClickHouse). Helm values параметризуют.</p>",
      scripts: []
    },
    dv1: {
      question: "Hub / link / satellite?",
      answerHtml:
        "<p>Hub — business key. Link — связь ключей. Satellite — атрибуты+история (hashdiff). Insert-only; marts поверх. На озере хорошо стыкуется с append snapshots.</p>",
      scripts: []
    },
    af1: {
      question: "Идемпотентный DAG и XCom?",
      answerHtml:
        "<p>Повтор task безопасен (partition overwrite / REPLACE). XCom — snapshot_id/paths, не датасеты. Pools ограничивают давление на CH. Sensors с timeout.</p>",
      scripts: ["airflow/dags/polylake_mart_reload.py"]
    },
    mart1: {
      question: "Snapshot switch → reload marts → BI?",
      answerHtml:
        "<p>Озеро хранит историю. Находим last known good tag → идемпотентно грузим snapshot в CH staging → rebuild marts (EXCHANGE blue/green) → DQ → refresh BI. Не удаляем data files вручную. Это must-know Platform DE.</p>" +
        '<div class="mermaid">flowchart LR\nT[good tag]-->L[CH load]\nL-->M[marts]\nM-->B[BI]\n</div>',
      scripts: ["clickhouse/sql/28_iceberg_read.sql", "course/parts/wiring/06-mart-reload.html"]
    }
  };
})(typeof window !== "undefined" ? window : this);
