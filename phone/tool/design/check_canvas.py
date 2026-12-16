#!/usr/bin/env python3
"""Check a local copy of the PortaPhone design canvas before it is published.

Usage:
  python3 tool/design/check_canvas.py <dir>

<dir> is the canvas's `project/` folder as read from the artifact: `canvas.json`,
`theme.css` and the `*.dc.html` boards. A partial copy is fine: a board listed in
`canvas.json` whose file is not in <dir> is taken to be unchanged on the canvas and is
not checked. Only the Python standard library is used; `node`, when present, is used to
run each board's script once.

What is checked, all of it read from the files:
  - canvas.json parses, every board and note names a page that exists;
  - every board file in <dir> is listed in canvas.json (the canvas shows an unlisted file
    anyway, with no position, title or page of its own);
  - a drawn screen has its device's size: ph- 390 wide, tb- 600, dt- 1440, wt- 192x192;
  - no two boards of one page overlap, and no board covers a section title;
  - each board's data-props is valid JSON, each dc-import names a board that exists,
    each link to another screen (href="ph-....dc.html") points at a board that exists;
  - no Cyrillic in board files, titles and notes: the canvas is English.

Exits 0 when nothing is wrong, 1 with one line per problem otherwise.
"""

import glob
import html
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile

DEVICE_WIDTH = {"ph": 390, "tb": 600, "dt": 1440, "wt": 192}
CYRILLIC = re.compile("[\\u0400-\\u04ff]")


def main(root):
    problems = []
    say = problems.append
    canvas_path = os.path.join(root, "canvas.json")
    try:
        canvas = json.load(open(canvas_path, encoding="utf-8"))
    except (OSError, ValueError) as e:
        print(f"canvas.json: {e}")
        return 1

    pages = {p["id"] for p in canvas.get("pages", [])}
    boards = canvas.get("boards", {})
    notes = canvas.get("notes", {})
    present = {os.path.basename(f) for f in glob.glob(os.path.join(root, "*.dc.html"))}

    for key, b in boards.items():
        if b.get("page") not in pages:
            say(f"{key}: page {b.get('page')!r} does not exist")
        if CYRILLIC.search(b.get("title", "")):
            say(f"{key}: title is not English")
        prefix = key.split("-", 1)[0]
        if prefix in DEVICE_WIDTH and b.get("w") != DEVICE_WIDTH[prefix]:
            say(f"{key}: width {b.get('w')}, a {prefix}- screen is {DEVICE_WIDTH[prefix]}")
        if prefix == "wt" and b.get("h") != 192:
            say(f"{key}: height {b.get('h')}, a watch screen is 192")
    for key, n in notes.items():
        if n.get("page") not in pages:
            say(f"note {key}: page {n.get('page')!r} does not exist")
        if CYRILLIC.search(n.get("text", "")):
            say(f"note {key}: text is not English")

    for name in sorted(present - set(boards)):
        say(f"{name}: not in canvas.json, the canvas shows it with no place, title or page")

    by_page = {}
    for key, b in boards.items():
        by_page.setdefault(b.get("page"), []).append((key, b))
    for page, items in by_page.items():
        items.sort(key=lambda kb: (kb[1]["y"], kb[1]["x"]))
        for i, (ka, a) in enumerate(items):
            for kb, b in items[i + 1:]:
                if b["y"] >= a["y"] + a["h"]:
                    break
                if a["x"] < b["x"] + b["w"] and b["x"] < a["x"] + a["w"]:
                    say(f"{page}: {ka} overlaps {kb}")
        for kn, n in notes.items():
            if n.get("page") != page or n.get("kind") != "title1":
                continue
            for kb, b in items:
                if b["y"] <= n["y"] < b["y"] + b["h"] and b["x"] <= n["x"] < b["x"] + b["w"]:
                    say(f"{page}: {kb} covers the title {kn}")

    node = shutil.which("node")
    for name in sorted(present):
        text = open(os.path.join(root, name), encoding="utf-8").read()
        if CYRILLIC.search(text):
            say(f"{name}: has Cyrillic text")
        m = re.search(r"data-props='([^']*)'", text)
        if m:
            try:
                json.loads(html.unescape(m.group(1)))
            except ValueError as e:
                say(f"{name}: data-props is not JSON: {e}")
        for imported in re.findall(r'<dc-import name="([A-Za-z0-9]+)"', text):
            if f"{imported}.dc.html" not in boards:
                say(f"{name}: imports {imported}, which is not on the canvas")
        for target in re.findall(r'href="([a-z]{2}-[A-Z0-9-]+\.dc\.html)"', text):
            if target not in boards:
                say(f"{name}: links to {target}, which is not on the canvas")
        script = re.search(r"data-dc-script[^>]*>(.*?)</script>", text, re.S)
        if node and script:
            code = ("class DCLogic { constructor(p) { this.props = p || {} } }\n"
                    + script.group(1)
                    + "\nconsole.log(JSON.stringify(new Component({}).renderVals()) ? 'ok' : '')")
            with tempfile.NamedTemporaryFile("w", suffix=".js", delete=False) as t:
                t.write(code)
            r = subprocess.run([node, t.name], capture_output=True, text=True)
            os.unlink(t.name)
            if r.returncode or "ok" not in r.stdout:
                say(f"{name}: script fails: {r.stderr.strip().splitlines()[-1:] or r.stdout}")

    for p in problems:
        print(p)
    print(f"boards {len(boards)}, files checked {len(present)}, problems {len(problems)}")
    return 1 if problems else 0


if __name__ == "__main__":
    if len(sys.argv) != 2:
        print(__doc__)
        sys.exit(2)
    sys.exit(main(sys.argv[1]))
