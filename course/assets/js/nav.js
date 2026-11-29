/**
 * PolyLake course shell:
 * - Inject persistent PARTS sidebar (collapse, search, highlight)
 * - Top bar: Prev / Next, breadcrumb, «Наверх»
 * - Sticky mini-TOC from h2
 * - Mobile collapse + Mermaid init
 */
(function () {
  "use strict";

  function courseRootFromScript() {
    var scripts = document.querySelectorAll("script[src]");
    for (var i = 0; i < scripts.length; i++) {
      var src = scripts[i].getAttribute("src") || "";
      if (src.indexOf("nav.js") !== -1 || src.indexOf("curriculum.js") !== -1) {
        // .../course/assets/js/nav.js → course root is ../..
        var abs = scripts[i].src || src;
        var u = abs.replace(/\\/g, "/");
        var idx = u.lastIndexOf("/assets/js/");
        if (idx !== -1) return u.substring(0, idx + 1);
        // relative: ../../assets/js/nav.js from parts/...
        return null;
      }
    }
    return null;
  }

  function resolveHref(courseHref) {
    // Prefer absolute-from-server-root when served from repo root
    var path = "course/" + courseHref.replace(/^\//, "");
    // Also support relative via data-course-base on html/body
    var base = document.documentElement.getAttribute("data-course-base");
    if (base) {
      return base.replace(/\/?$/, "/") + courseHref.replace(/^\//, "");
    }
    // Detect depth from current path
    var loc = window.location.pathname.replace(/\\/g, "/");
    var courseIdx = loc.indexOf("/course/");
    if (courseIdx !== -1) {
      return loc.substring(0, courseIdx + "/course/".length) + courseHref.replace(/^\//, "");
    }
    // file:// or --directory course
    var depth = (document.body && document.body.getAttribute("data-depth")) || "0";
    var prefix = "";
    var d = parseInt(depth, 10) || 0;
    for (var i = 0; i < d; i++) prefix += "../";
    return prefix + courseHref;
  }

  function pathFile(pathname) {
    var parts = (pathname || "").replace(/\\/g, "/").split("/");
    return (parts[parts.length - 1] || "index.html").split("?")[0].split("#")[0];
  }

  function currentMatch() {
    var file = pathFile(window.location.pathname).toLowerCase();
    if (!window.CourseCurriculum) return null;
    return window.CourseCurriculum.findByHref(file);
  }

  function buildSidebar() {
    if (!window.CourseCurriculum) return;
    var existing = document.getElementById("course-sidebar");
    if (existing) return existing;

    var aside = document.createElement("aside");
    aside.id = "course-sidebar";
    aside.className = "course-sidebar";
    aside.setAttribute("aria-label", "Навигация по частям курса");

    var brandHref = resolveHref("index.html");
    aside.innerHTML =
      '<a class="brand" href="' +
      brandHref +
      '">PolyLake <span>Textbook</span>' +
      '<span class="brand-sub">DE / Platform DE</span></a>' +
      '<div class="sidebar-tools">' +
      '<label class="sr-only" for="nav-filter">Фильтр глав</label>' +
      '<input type="search" id="nav-filter" class="nav-filter" placeholder="Фильтр глав…" autocomplete="off" />' +
      "</div>" +
      '<nav class="parts-nav" id="parts-nav"></nav>';

    var nav = aside.querySelector("#parts-nav");
    var match = currentMatch();
    var currentPart = match ? match.chapter.partId : null;

    window.CourseCurriculum.PARTS.forEach(function (part) {
      var details = document.createElement("details");
      details.className = "part-group";
      details.dataset.partId = part.id;
      if (part.id === currentPart || (!currentPart && part.id === "part-0")) {
        details.open = true;
      }
      var summary = document.createElement("summary");
      summary.innerHTML =
        '<span class="part-label">' +
        part.label +
        '</span> <span class="part-title">' +
        part.title +
        "</span>";
      details.appendChild(summary);

      var ul = document.createElement("ul");
      ul.className = "course-nav";
      part.chapters.forEach(function (ch) {
        var li = document.createElement("li");
        var a = document.createElement("a");
        a.href = resolveHref(ch.href);
        a.dataset.navTitle = (ch.title + " " + part.title).toLowerCase();
        a.innerHTML =
          '<span class="nav-title">' +
          ch.title +
          '</span><span class="nav-time">' +
          (ch.time || "") +
          "</span>";
        if (match && match.chapter.id === ch.id) {
          a.classList.add("is-active");
          a.setAttribute("aria-current", "page");
        }
        li.appendChild(a);
        ul.appendChild(li);
      });
      details.appendChild(ul);
      nav.appendChild(details);
    });

    var filter = aside.querySelector("#nav-filter");
    filter.addEventListener("input", function () {
      var q = (filter.value || "").trim().toLowerCase();
      aside.querySelectorAll(".part-group").forEach(function (g) {
        var any = false;
        g.querySelectorAll("a").forEach(function (a) {
          var show = !q || (a.dataset.navTitle || "").indexOf(q) !== -1;
          a.parentElement.style.display = show ? "" : "none";
          if (show) any = true;
        });
        g.style.display = any ? "" : "none";
        if (q && any) g.open = true;
      });
    });

    return aside;
  }

  function buildTopbar(match) {
    var bar = document.createElement("div");
    bar.className = "topbar";
    bar.setAttribute("role", "navigation");
    bar.setAttribute("aria-label", "Навигация главы");

    var prev = match && match.index > 0 ? match.all[match.index - 1] : null;
    var next =
      match && match.index < match.all.length - 1 ? match.all[match.index + 1] : null;

    var crumb = "";
    if (match) {
      crumb =
        '<nav class="breadcrumb" aria-label="Хлебные крошки">' +
        '<a href="' +
        resolveHref("index.html") +
        '">Курс</a>' +
        " › <span>" +
        match.chapter.partLabel +
        " · " +
        match.chapter.partTitle +
        "</span>" +
        " › <strong>" +
        match.chapter.title +
        "</strong></nav>";
    } else {
      crumb = '<nav class="breadcrumb"><a href="' + resolveHref("index.html") + '">Курс</a></nav>';
    }

    bar.innerHTML =
      '<button type="button" class="nav-toggle" aria-expanded="false" aria-controls="course-sidebar">Меню</button>' +
      '<div class="topbar__nav">' +
      (prev
        ? '<a class="topbar__prev" href="' + resolveHref(prev.href) + '">← ' + prev.title + "</a>"
        : '<span class="topbar__prev is-disabled">←</span>') +
      crumb +
      (next
        ? '<a class="topbar__next" href="' + resolveHref(next.href) + '">' + next.title + " →</a>"
        : '<span class="topbar__next is-disabled">→</span>') +
      "</div>" +
      '<a class="topbar__up" href="#main">Наверх</a>';

    return bar;
  }

  function buildMiniToc(main) {
    var headings = main.querySelectorAll("h2[id]");
    if (headings.length < 3) return null;
    var nav = document.createElement("nav");
    nav.className = "mini-toc";
    nav.setAttribute("aria-label", "Содержание главы");
    var html = '<p class="mini-toc__title">На этой странице</p><ol>';
    headings.forEach(function (h) {
      html += '<li><a href="#' + h.id + '">' + h.textContent + "</a></li>";
    });
    html += "</ol>";
    nav.innerHTML = html;
    return nav;
  }

  function wrapShell() {
    if (document.querySelector(".course-shell")) return;

    var main =
      document.getElementById("main") ||
      document.querySelector("main.chapter") ||
      document.querySelector("main") ||
      document.querySelector("article.chapter");
    if (!main) return;

    // Remove legacy sidebars / headers that conflict
    document.querySelectorAll(".layout > .chapter-nav, .layout > aside.toc, header.site-header").forEach(function (el) {
      el.remove();
    });

    // Unwrap .layout if present
    var layout = document.querySelector(".layout");
    if (layout && main.parentElement === layout) {
      layout.parentNode.insertBefore(main, layout);
      layout.remove();
    }

    main.id = main.id || "main";
    if (!main.classList.contains("chapter") && !main.classList.contains("chapter-content")) {
      main.classList.add("chapter-content");
    }

    var match = currentMatch();
    var shell = document.createElement("div");
    shell.className = "course-shell";
    var sidebar = buildSidebar();
    var mainWrap = document.createElement("div");
    mainWrap.className = "course-main";
    var topbar = buildTopbar(match);
    mainWrap.appendChild(topbar);

    var contentRow = document.createElement("div");
    contentRow.className = "content-row";
    contentRow.appendChild(main);

    var mini = buildMiniToc(main);
    if (mini) contentRow.appendChild(mini);

    mainWrap.appendChild(contentRow);

    var parent = main.parentNode;
    parent.insertBefore(shell, main);
    shell.appendChild(sidebar);
    shell.appendChild(mainWrap);

    // Part banner
    if (match && !main.querySelector(".part-banner")) {
      var banner = document.createElement("div");
      banner.className = "part-banner";
      banner.innerHTML =
        "<span>" +
        match.chapter.partLabel +
        "</span> " +
        match.chapter.partTitle +
        (match.chapter.time ? ' · <em>' + match.chapter.time + "</em>" : "");
      main.insertBefore(banner, main.firstChild);
    }
  }

  function setupMobileNav() {
    var toggles = document.querySelectorAll(".nav-toggle");
    var sidebar = document.getElementById("course-sidebar");
    if (!sidebar) return;

    var backdrop = document.querySelector(".nav-backdrop");
    if (!backdrop) {
      backdrop = document.createElement("div");
      backdrop.className = "nav-backdrop";
      backdrop.setAttribute("aria-hidden", "true");
      document.body.appendChild(backdrop);
      backdrop.addEventListener("click", closeAll);
    }

    function closeAll() {
      document.body.classList.remove("nav-open");
      toggles.forEach(function (t) {
        t.setAttribute("aria-expanded", "false");
      });
    }

    toggles.forEach(function (toggle) {
      toggle.addEventListener("click", function () {
        if (document.body.classList.contains("nav-open")) closeAll();
        else {
          document.body.classList.add("nav-open");
          toggle.setAttribute("aria-expanded", "true");
        }
      });
    });

    document.addEventListener("keydown", function (e) {
      if (e.key === "Escape") closeAll();
    });

    sidebar.querySelectorAll("a").forEach(function (a) {
      a.addEventListener("click", function () {
        if (window.matchMedia("(max-width: 900px)").matches) closeAll();
      });
    });
  }

  function setupSmoothAnchors() {
    document.querySelectorAll('a[href^="#"]').forEach(function (a) {
      a.addEventListener("click", function (e) {
        var id = a.getAttribute("href");
        if (!id || id === "#") return;
        var target = document.querySelector(id);
        if (!target) return;
        e.preventDefault();
        target.scrollIntoView({ behavior: "smooth", block: "start" });
        if (history.replaceState) history.replaceState(null, "", id);
      });
    });
  }

  function initMermaid() {
    if (typeof mermaid === "undefined") return;
    try {
      mermaid.initialize({
        startOnLoad: true,
        theme: "dark",
        securityLevel: "loose",
        fontFamily: "IBM Plex Sans, Segoe UI, sans-serif"
      });
      if (typeof mermaid.run === "function") {
        mermaid.run({ querySelector: ".mermaid" });
      }
    } catch (err) {
      console.warn("mermaid init failed", err);
    }
  }

  function highlightLegacy() {
    var file = pathFile(window.location.pathname).toLowerCase();
    document.querySelectorAll(".course-nav a[href], .chapter-nav a[href]").forEach(function (a) {
      var href = (a.getAttribute("href") || "").split("#")[0];
      if (!href || href.charAt(0) === "#") return;
      var target = pathFile(href).toLowerCase();
      if (target === file) {
        a.classList.add("is-active");
        a.setAttribute("aria-current", "page");
      }
    });
  }

  document.addEventListener("DOMContentLoaded", function () {
    wrapShell();
    highlightLegacy();
    setupMobileNav();
    setupSmoothAnchors();
    initMermaid();
    if (window.CourseModals) window.CourseModals.wireButtons(document);
  });
})();
