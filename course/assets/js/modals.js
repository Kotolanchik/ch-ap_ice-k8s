/**
 * Modals: repo file viewer + interview answer viewer.
 * Serve from repo root: python -m http.server 8765
 * so /clickhouse/... and /lakehouse/... are fetchable.
 */
(function (global) {
  "use strict";

  var backdrop;
  var dialog;
  var titleEl;
  var metaEl;
  var bodyEl;
  var closeBtn;

  function ensureDom() {
    if (dialog) return;
    backdrop = document.createElement("div");
    backdrop.className = "modal-backdrop";
    backdrop.setAttribute("aria-hidden", "true");
    backdrop.innerHTML =
      '<div class="modal" role="dialog" aria-modal="true" aria-labelledby="modal-title">' +
      '<header class="modal__header">' +
      '<div class="modal__titles"><h2 id="modal-title" class="modal__title"></h2>' +
      '<p class="modal__meta"></p></div>' +
      '<button type="button" class="modal__close" aria-label="Закрыть">×</button>' +
      "</header>" +
      '<div class="modal__body" tabindex="0"></div>' +
      '<footer class="modal__footer">' +
      '<button type="button" class="btn btn-ghost modal__copy">Копировать</button>' +
      '<button type="button" class="btn btn-primary modal__ok">Закрыть</button>' +
      "</footer></div>";
    document.body.appendChild(backdrop);
    dialog = backdrop.querySelector(".modal");
    titleEl = backdrop.querySelector(".modal__title");
    metaEl = backdrop.querySelector(".modal__meta");
    bodyEl = backdrop.querySelector(".modal__body");
    closeBtn = backdrop.querySelector(".modal__close");

    function close() {
      backdrop.classList.remove("is-open");
      backdrop.setAttribute("aria-hidden", "true");
      document.body.classList.remove("modal-open");
    }

    closeBtn.addEventListener("click", close);
    backdrop.querySelector(".modal__ok").addEventListener("click", close);
    backdrop.addEventListener("click", function (e) {
      if (e.target === backdrop) close();
    });
    document.addEventListener("keydown", function (e) {
      if (e.key === "Escape" && backdrop.classList.contains("is-open")) close();
    });
    backdrop.querySelector(".modal__copy").addEventListener("click", function () {
      var text = bodyEl.innerText || "";
      if (navigator.clipboard && navigator.clipboard.writeText) {
        navigator.clipboard.writeText(text).catch(function () {});
      }
    });
  }

  function openModal(title, meta, html) {
    ensureDom();
    titleEl.textContent = title || "Просмотр";
    metaEl.textContent = meta || "";
    bodyEl.innerHTML = html || "";
    backdrop.classList.add("is-open");
    backdrop.setAttribute("aria-hidden", "false");
    document.body.classList.add("modal-open");
    closeBtn.focus();
  }

  function escapeHtml(s) {
    return String(s)
      .replace(/&/g, "&amp;")
      .replace(/</g, "&lt;")
      .replace(/>/g, "&gt;");
  }

  /** Resolve repo path to URL when served from repo root. */
  function repoUrl(path) {
    var p = (path || "").replace(/^\/+/, "").replace(/\\/g, "/");
    return "/" + p;
  }

  function openFile(path, opts) {
    opts = opts || {};
    ensureDom();
    var url = repoUrl(path);
    openModal(
      opts.title || path.split("/").pop(),
      path + " · fetch " + url,
      '<p class="modal-loading">Загрузка…</p>'
    );
    fetch(url)
      .then(function (r) {
        if (!r.ok) throw new Error("HTTP " + r.status + " — открой сервер из корня репо: python -m http.server 8765");
        return r.text();
      })
      .then(function (text) {
        bodyEl.innerHTML =
          '<pre class="modal-code"><code>' + escapeHtml(text) + "</code></pre>";
      })
      .catch(function (err) {
        bodyEl.innerHTML =
          '<div class="callout callout-warn"><p class="callout-title">Не удалось загрузить файл</p>' +
          "<p>" +
          escapeHtml(err.message || String(err)) +
          "</p><p>Запусти из <strong>корня репозитория</strong>:</p>" +
          "<pre><code>python -m http.server 8765</code></pre>" +
          "<p>Затем открой <code>http://127.0.0.1:8765/course/</code></p></div>";
      });
  }

  /**
   * Open interview эталонный ответ.
   * data-interview-id → looks up INTERVIEW_ANSWERS[id] or uses data-answer / inline template.
   */
  function openInterview(idOrEl) {
    var id = typeof idOrEl === "string" ? idOrEl : idOrEl.getAttribute("data-interview-id");
    var bank = global.INTERVIEW_ANSWERS || {};
    var entry = bank[id];
    if (!entry && idOrEl && idOrEl.nodeType) {
      var inline = idOrEl.getAttribute("data-answer");
      var q = idOrEl.getAttribute("data-question") || id;
      entry = {
        question: q,
        answer: inline || "Ответ не найден в банке.",
        diagram: idOrEl.getAttribute("data-diagram") || "",
        scripts: (idOrEl.getAttribute("data-scripts") || "")
          .split(",")
          .map(function (s) {
            return s.trim();
          })
          .filter(Boolean)
      };
    }
    if (!entry) {
      openModal("Эталонный ответ", id, "<p>Запись не найдена.</p>");
      return;
    }
    var html = "";
    if (entry.question) {
      html += '<p class="interview-q"><strong>Вопрос:</strong> ' + escapeHtml(entry.question) + "</p>";
    }
    html += '<div class="interview-a">' + (entry.answerHtml || "<p>" + escapeHtml(entry.answer || "").replace(/\n/g, "</p><p>") + "</p>") + "</div>";
    if (entry.diagram) {
      html += '<div class="diagram">' + entry.diagram + "</div>";
    }
    if (entry.scripts && entry.scripts.length) {
      html += '<p class="modal-scripts-label">Скрипты из репо:</p><ul class="modal-scripts">';
      entry.scripts.forEach(function (s) {
        html +=
          '<li><button type="button" class="btn btn-ghost btn-open-file" data-file="' +
          escapeHtml(s) +
          '">Открыть файл · ' +
          escapeHtml(s.split("/").pop()) +
          "</button></li>";
      });
      html += "</ul>";
    }
    openModal("Эталонный ответ", id || "", html);
    bodyEl.querySelectorAll(".btn-open-file").forEach(function (btn) {
      btn.addEventListener("click", function () {
        openFile(btn.getAttribute("data-file"));
      });
    });
  }

  function wireButtons(root) {
    root = root || document;
    root.querySelectorAll("[data-open-file]").forEach(function (btn) {
      if (btn._fileWired) return;
      btn._fileWired = true;
      btn.addEventListener("click", function (e) {
        e.preventDefault();
        openFile(btn.getAttribute("data-open-file"), {
          title: btn.getAttribute("data-file-title") || undefined
        });
      });
    });
    root.querySelectorAll("[data-interview-id]").forEach(function (btn) {
      if (btn._ivWired) return;
      btn._ivWired = true;
      btn.addEventListener("click", function (e) {
        e.preventDefault();
        openInterview(btn);
      });
    });
  }

  global.CourseModals = {
    openFile: openFile,
    openInterview: openInterview,
    openModal: openModal,
    wireButtons: wireButtons,
    repoUrl: repoUrl
  };

  document.addEventListener("DOMContentLoaded", function () {
    wireButtons(document);
  });
})(typeof window !== "undefined" ? window : this);
