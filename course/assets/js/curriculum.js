/**
 * PolyLake Expert Textbook — curriculum map (Parts → chapters).
 * Paths are relative to course/ root.
 * Serve from repo root: python -m http.server 8765 → http://127.0.0.1:8765/course/
 */
(function (global) {
  "use strict";

  var PARTS = [
    {
      id: "part-0",
      label: "Part 0",
      title: "Ориентация",
      chapters: [
        { id: "index", title: "Обложка и карта курса", href: "index.html", time: "10 мин" },
        { id: "essentials", title: "Самое главное", href: "essentials.html", time: "25 мин" },
        { id: "glossary", title: "Глоссарий", href: "glossary.html", time: "справка" }
      ]
    },
    {
      id: "part-i",
      label: "Part I",
      title: "ClickHouse",
      chapters: [
        { id: "ch-01", title: "Архитектура и MergeTree", href: "parts/ch/01-architecture.html", time: "45 мин" },
        { id: "ch-02", title: "Семейство движков", href: "parts/ch/02-engines.html", time: "40 мин" },
        { id: "ch-03", title: "Типы и индексы", href: "parts/ch/03-types-indexes.html", time: "35 мин" },
        { id: "ch-04", title: "TTL · партиции · cold tier", href: "parts/ch/04-ttl-partitions.html", time: "50 мин" },
        { id: "ch-05", title: "Мутации · MV · проекции · словари", href: "parts/ch/05-mutations-mv-dict.html", time: "45 мин" },
        { id: "ch-06", title: "Kafka · SQL · JOINs · EXPLAIN", href: "parts/ch/06-kafka-sql.html", time: "40 мин" },
        { id: "ch-07", title: "System · роли · бэкап", href: "parts/ch/07-system-security.html", time: "30 мин" },
        { id: "ch-08", title: "Keeper · репликация · шарды", href: "parts/ch/08-cluster.html", time: "50 мин" },
        { id: "ch-09", title: "Чтение Iceberg из CH", href: "parts/ch/09-iceberg-read.html", time: "25 мин" }
      ]
    },
    {
      id: "part-ii",
      label: "Part II",
      title: "Apache Iceberg",
      chapters: [
        { id: "ice-01", title: "Архитектура и каталоги", href: "parts/iceberg/01-architecture.html", time: "40 мин" },
        { id: "ice-02", title: "ACID · CoW / MoR", href: "parts/iceberg/02-acid-cow-mor.html", time: "35 мин" },
        { id: "ice-03", title: "Эволюция схемы и партиций", href: "parts/iceberg/03-evolution.html", time: "35 мин" },
        { id: "ice-04", title: "Time travel · branches · tags", href: "parts/iceberg/04-time-travel.html", time: "35 мин" },
        { id: "ice-05", title: "Maintenance и экосистема", href: "parts/iceberg/05-maintenance.html", time: "40 мин" }
      ]
    },
    {
      id: "part-iii",
      label: "Part III",
      title: "Apache Spark",
      chapters: [
        { id: "spark-01", title: "Runtime · jobs · DAG", href: "parts/spark/01-runtime-dag.html", time: "40 мин" },
        { id: "spark-02", title: "Catalyst · Tungsten · shuffle", href: "parts/spark/02-catalyst-shuffle.html", time: "40 мин" },
        { id: "spark-03", title: "Запись в Iceberg", href: "parts/spark/03-iceberg-writes.html", time: "35 мин" }
      ]
    },
    {
      id: "part-iv",
      label: "Part IV",
      title: "Trino",
      chapters: [
        { id: "trino-01", title: "MPP · connectors · CBO", href: "parts/trino/01-mpp-connectors.html", time: "35 мин" },
        { id: "trino-02", title: "Iceberg · federation · vs Spark", href: "parts/trino/02-iceberg-federation.html", time: "30 мин" }
      ]
    },
    {
      id: "part-v",
      label: "Part V",
      title: "Kubernetes",
      chapters: [
        { id: "k8s-01", title: "Модель кластера", href: "parts/k8s/01-cluster-model.html", time: "35 мин" },
        { id: "k8s-02", title: "Workload · storage · сеть", href: "parts/k8s/02-workloads.html", time: "40 мин" },
        { id: "k8s-03", title: "PolyLake на K8s", href: "parts/k8s/03-polylake.html", time: "30 мин" }
      ]
    },
    {
      id: "part-vi",
      label: "Part VI",
      title: "Совместное использование",
      chapters: [
        { id: "wire-01", title: "Карта PolyLake и wiring", href: "parts/wiring/01-polylake-map.html", time: "30 мин" },
        { id: "wire-02", title: "Decision matrix", href: "parts/wiring/02-decision-matrix.html", time: "35 мин" },
        { id: "wire-03", title: "Data Vault 2.0", href: "parts/wiring/03-data-vault.html", time: "50 мин" },
        { id: "wire-04", title: "Apache Airflow", href: "parts/wiring/04-airflow.html", time: "45 мин" },
        { id: "wire-05", title: "BI над витринами CH", href: "parts/wiring/05-bi-dashboards.html", time: "30 мин" },
        { id: "wire-06", title: "Mart reload · snapshot switch", href: "parts/wiring/06-mart-reload.html", time: "45 мин" }
      ]
    },
    {
      id: "part-vii",
      label: "Part VII",
      title: "Практики и собес",
      chapters: [
        { id: "bp", title: "Best practices", href: "best-practices.html", time: "45 мин" },
        { id: "labs", title: "Карта лаб", href: "parts/practice/01-labs-map.html", time: "20 мин" },
        { id: "interview", title: "Interview matrix", href: "parts/practice/02-interview-matrix.html", time: "60 мин" }
      ]
    }
  ];

  function flatChapters() {
    var out = [];
    PARTS.forEach(function (p) {
      p.chapters.forEach(function (c) {
        out.push({
          partId: p.id,
          partLabel: p.label,
          partTitle: p.title,
          id: c.id,
          title: c.title,
          href: c.href,
          time: c.time
        });
      });
    });
    return out;
  }

  function findByHref(href) {
    var file = (href || "").replace(/\\/g, "/").split("/").pop().toLowerCase();
    var all = flatChapters();
    for (var i = 0; i < all.length; i++) {
      var t = all[i].href.replace(/\\/g, "/").split("/").pop().toLowerCase();
      if (t === file) return { chapter: all[i], index: i, all: all };
    }
    return null;
  }

  global.CourseCurriculum = {
    PARTS: PARTS,
    flatChapters: flatChapters,
    findByHref: findByHref
  };
})(typeof window !== "undefined" ? window : this);
