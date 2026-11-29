# -*- coding: utf-8 -*-
"""Generate PolyLake course HTML pages with shared shell. Run from repo root or course/."""
from pathlib import Path

ROOT = Path(__file__).resolve().parent


def shell(title, depth, body, eyebrow=""):
    prefix = "../" * depth
    asset = f"{prefix}assets/"
    depth_attr = str(depth)
    return f"""<!DOCTYPE html>
<html lang="ru" data-course-base="">
<head>
  <meta charset="utf-8" />
  <meta name="viewport" content="width=device-width, initial-scale=1" />
  <title>{title} — PolyLake Expert Textbook</title>
  <link rel="stylesheet" href="{asset}css/course.css" />
</head>
<body data-depth="{depth_attr}">
  <a class="skip-link" href="#main">К содержимому</a>
  <main id="main" class="chapter-content">
    <header class="chapter-hero">
      <p class="eyebrow">{eyebrow or title}</p>
      <h1>{title}</h1>
    </header>
{body}
  </main>
  <footer class="site-footer">
    PolyLake Expert Textbook ·
    <a href="{prefix}README.md">course/README</a> ·
    открывай через <code>python -m http.server 8765</code> из корня репо
  </footer>
  <script src="{asset}js/curriculum.js"></script>
  <script src="{asset}js/modals.js"></script>
  <script src="{asset}js/mermaid.min.js"></script>
  <script src="{asset}js/nav.js"></script>
</body>
</html>
"""


def write(rel, title, depth, body, eyebrow=""):
    path = ROOT / rel
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(shell(title, depth, body, eyebrow), encoding="utf-8")
    print("wrote", rel)


def lab(steps_html, outcome_html):
    return f"""
    <div class="callout callout--lab" id="lab">
      <h3>Сделай руками (необязательно)</h3>
      {steps_html}
    </div>
    <div class="callout callout-outcome" id="outcome">
      <p class="callout-title">Что произойдёт, если сделать руками</p>
      {outcome_html}
    </div>
"""


def summary(items):
    lis = "\n".join(f"      <li>{i}</li>" for i in items)
    return f"""
    <section class="chapter-summary" id="summary">
      <h2>Итоги главы</h2>
      <ul>
{lis}
      </ul>
    </section>
"""


def objectives(items):
    lis = "\n".join(f"      <li>{i}</li>" for i in items)
    return f"""
    <section class="objectives" id="objectives">
      <h2>Цели обучения</h2>
      <ul>
{lis}
      </ul>
    </section>
"""


def table_block(name, legend_cols, thead, rows):
    legs = "".join(f"<li><strong>{k}</strong> — {v}</li>" for k, v in legend_cols)
    head = "".join(f"<th>{h}</th>" for h in thead)
    body = "".join(
        "<tr>" + "".join(f"<td>{c}</td>" for c in r) + "</tr>" for r in rows
    )
    return f"""
    <div class="table-block">
      <div class="table-legend">
        <strong>{name}</strong>
        <ul>{legs}</ul>
      </div>
      <div class="table-wrap">
        <table>
          <thead><tr>{head}</tr></thead>
          <tbody>{body}</tbody>
        </table>
      </div>
    </div>
"""


def open_file_btn(path, label=None):
    lab_ = label or path.split("/")[-1]
    return f'<button type="button" class="btn btn-ghost" data-open-file="{path}">Открыть файл · {lab_}</button>'


def code_panel(path, code_html, footnotes_html=""):
    return f"""
    <div class="code-panel">
      <div class="code-panel__bar">
        <span>{path}</span>
        {open_file_btn(path)}
      </div>
      <pre><code>{code_html}</code></pre>
      {f'<div class="code-footnote">{footnotes_html}</div>' if footnotes_html else ''}
    </div>
"""


if __name__ == "__main__":
    print("Import helpers only — chapter bodies live in _gen_pages.py")
