/**
 * PolyLake course navigation
 * - Highlight current chapter (course-nav + chapter-nav)
 * - Mobile nav toggle (sidebar shell + layout chapter-nav)
 * - Smooth scroll for TOC anchors
 * - Mermaid dark theme init when present
 */
(function () {
  "use strict";

  function pathFile(pathname) {
    var parts = (pathname || "").replace(/\\/g, "/").split("/");
    return (parts[parts.length - 1] || "index.html").split("?")[0].split("#")[0];
  }

  function highlightCurrent() {
    var file = pathFile(window.location.pathname).toLowerCase();
    var selectors = [
      ".course-nav a[href]",
      ".chapter-nav a[href]",
      "aside.toc a[href]",
    ];
    document.querySelectorAll(selectors.join(",")).forEach(function (a) {
      var href = (a.getAttribute("href") || "").split("#")[0];
      if (!href || href.charAt(0) === "#") return;
      var target = pathFile(href).toLowerCase();
      var match = target === file || (file === "" && target === "index.html");
      if (match) {
        a.classList.add("is-active");
        a.setAttribute("aria-current", "page");
      } else {
        a.classList.remove("is-active");
        a.removeAttribute("aria-current");
      }
    });
  }

  function setupMobileNav() {
    var toggles = document.querySelectorAll(".nav-toggle");
    if (!toggles.length) return;

    var sidebar = document.querySelector(".course-shell .course-sidebar");
    var layoutNav =
      document.getElementById("chapter-nav") ||
      document.querySelector(".layout > .chapter-nav") ||
      document.querySelector(".layout > aside.toc");

    var backdrop = document.querySelector(".nav-backdrop");
    if (!backdrop && sidebar) {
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
      if (layoutNav) layoutNav.classList.remove("is-open");
    }

    toggles.forEach(function (toggle) {
      toggle.setAttribute("aria-expanded", "false");
      toggle.addEventListener("click", function () {
        if (sidebar) {
          if (document.body.classList.contains("nav-open")) closeAll();
          else {
            document.body.classList.add("nav-open");
            toggle.setAttribute("aria-expanded", "true");
          }
          return;
        }
        if (layoutNav) {
          var open = layoutNav.classList.toggle("is-open");
          toggle.setAttribute("aria-expanded", open ? "true" : "false");
        }
      });
    });

    document.addEventListener("keydown", function (e) {
      if (e.key === "Escape") closeAll();
    });

    document.querySelectorAll(".course-sidebar a, .layout > .chapter-nav a").forEach(function (a) {
      a.addEventListener("click", function () {
        if (window.matchMedia("(max-width: 900px)").matches) closeAll();
      });
    });

    window.addEventListener("resize", function () {
      if (!window.matchMedia("(max-width: 900px)").matches) closeAll();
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
        else location.hash = id;
        if (target.tabIndex < 0) target.tabIndex = -1;
        try {
          target.focus({ preventScroll: true });
        } catch (_) {
          /* ignore */
        }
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
        fontFamily: "IBM Plex Sans, Segoe UI, sans-serif",
      });
      if (typeof mermaid.run === "function") {
        mermaid.run({ querySelector: ".mermaid" });
      }
    } catch (err) {
      console.warn("mermaid init failed", err);
    }
  }

  document.addEventListener("DOMContentLoaded", function () {
    highlightCurrent();
    setupMobileNav();
    setupSmoothAnchors();
    initMermaid();
  });
})();
