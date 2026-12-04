#!/usr/bin/env python3
"""oma-rice docs: one static site documenting everything in this repo.

Everything is read from the repo at build time, so the site can't drift from it:

    Themes        omarchy/themes/*: colors.toml, shell.bar.toml, hyprland.lua
                  (border, shadow), islands/workspaces style, icons, UI font
                  (jaf.ui-font), launcher logo (jaf.launcher), wallpapers, preview
    Plugins       omarchy/plugins/*/manifest.json, the plugin's README.md, its
                  README row and **`jaf.x`** paragraph, and where shell.json
                  (as committed) puts it in the bar
    Keybindings   o.bind / o.rebind / o.bind_hold calls in hypr/*.lua, with the
                  comment above each one
    Scripts       bin/* and omarchy/hooks/*/*, from each file's header comment
    Components    README's "What's in here" table, searchable
    Guides        every other ## section of README.md

Pick a theme anywhere on the site and the whole site re-themes itself in it:
colours, bar islands and workspace pips, window border and shadow, rounded or
square corners, UI font, launcher logo and wallpaper. A theme folder git doesn't
track yet is badged "Proposed".

    ./gen_docs.py [outdir]          # default: ../build/docs

Requires node (Logos.js), git and magick.
"""

import datetime
import json
import os
import re
import subprocess
import sys
import tomllib

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.abspath(os.path.join(HERE, ".."))
THEMES = os.path.join(REPO, "omarchy", "themes")
PLUGINS = os.path.join(REPO, "omarchy", "plugins")
HOOKS = os.path.join(REPO, "omarchy", "hooks")
LOGOS = os.path.join(PLUGINS, "jaf.launcher", "Logos.js")
FONTS = os.path.join(PLUGINS, "jaf.ui-font", "Service.qml")
LOOK = os.path.join(REPO, "hypr", "looknfeel.lua")
README = os.path.join(REPO, "README.md")

GOOGLE_FONTS = ["Orbitron:wght@500;700;900", "Chakra+Petch:wght@400;600;700", "Oxanium:wght@400;600;800",
                "Patrick+Hand", "VT323", "Saira:ital,wght@0,400;0,600;0,800;1,800", "JetBrains+Mono:wght@400;700"]


# ------------------------------------------------------------------ helpers

def read(p):
    with open(p, encoding="utf-8") as f:
        return f.read()


def first(path, default=""):
    try:
        return read(path).strip()
    except FileNotFoundError:
        return default


def toml(path):
    try:
        with open(path, "rb") as f:
            return tomllib.load(f)
    except FileNotFoundError:
        return {}


def git(*args):
    return subprocess.run(["git", "-C", REPO, *args], capture_output=True, text=True).stdout


def source_base():
    """https://github.com/<owner>/<repo>/blob/<branch>/ for 'view source' links."""
    url = git("remote", "get-url", "origin").strip()
    m = re.search(r"github\.com[:/](.+?)(?:\.git)?$", url)
    branch = git("rev-parse", "--abbrev-ref", "HEAD").strip() or "main"
    return f"https://github.com/{m.group(1)}/blob/{branch}/" if m else ""


def tracked(path):
    return subprocess.run(["git", "-C", REPO, "ls-files", "--error-unmatch", path], capture_output=True).returncode == 0


def title_of(slug):
    return " ".join(w.capitalize() for w in slug.split("-"))


def img(src, dst, width, quality):
    if os.path.exists(dst) and os.path.getmtime(dst) >= os.path.getmtime(src):
        return
    subprocess.run(["magick", src, "-resize", f"{width}x>", "-strip", "-quality", str(quality), dst], check=True)


def header_comment(path):
    """The first comment block of a script (after the shebang and any `set -e`)."""
    lines = read(path).splitlines()
    out, started = [], False
    for line in lines[1:] if lines and lines[0].startswith("#!") else lines:
        s = line.strip()
        if s.startswith("#"):
            started = True
            out.append(re.sub(r"^# ?", "", s))
        elif started:
            break
        elif s and not s.startswith("set "):
            break
    return "\n".join(out).strip()


# ------------------------------------------------------------------ README

def readme_parts(src_base):
    text = read(README)
    # Relative links point at the repo on GitHub.
    if src_base:
        text = re.sub(r"\]\((?!https?:|#|mailto:)([^)]+)\)", lambda m: f"]({src_base}{m.group(1)})", text)
    # In-page anchors (#some-section) point at that section's guide page.
    text = re.sub(r"\]\(#([\w-]+)\)", r"](#/guides/\1)", text)
    intro = text.split("\n## ", 1)[0].split("\n", 1)[1].strip()
    sections = []
    for chunk in re.split(r"^## ", text, flags=re.M)[1:]:
        title, _, body = chunk.partition("\n")
        sections.append({"id": re.sub(r"[^a-z0-9]+", "-", title.lower()).strip("-"), "title": title.strip(), "md": body.strip()})
    rows = []
    whats = next((s for s in sections if s["title"].lower().startswith("what's in here")), None)
    if whats:
        for m in re.finditer(r"^\| (`[^|]+?) \| (.+) \|$", whats["md"], re.M):
            paths = re.findall(r"`([^`]+)`", m.group(1))
            rows.append({"paths": paths, "pathMd": m.group(1), "md": m.group(2)})
    # **`jaf.x`** paragraphs in the Plugins section, until the next one or a ### heading.
    blurbs = {}
    plug = next((s for s in sections if s["title"] == "Plugins"), None)
    if plug:
        cur = None
        for line in plug["md"].splitlines():
            m = re.match(r"\*\*`(jaf\.[\w-]+)`\*\*", line)
            if m:
                cur = m.group(1)
                blurbs[cur] = []
            elif line.startswith("#"):
                cur = None
            if cur:
                blurbs[cur].append(line)
        blurbs = {k: "\n".join(v).strip() for k, v in blurbs.items()}
    guides = [s for s in sections if s is not whats]
    return intro, rows, blurbs, guides


def category(path):
    for prefix, cat in (("omarchy/themes/", "Themes"), ("omarchy/plugins/", "Plugins"), ("hypr/", "Hyprland"),
                        ("bin/", "Scripts"), ("omarchy/hooks/", "Hooks"), ("omarchy/extensions/", "Plugins"),
                        ("hardware/", "Hardware"), ("tools/", "Tools")):
        if path.startswith(prefix):
            return cat
    return "Config"


# ------------------------------------------------------------------ themes

def hypr_color(v):
    m = re.match(r"rgba?\(([0-9a-fA-F]{6})([0-9a-fA-F]{2})?\)", v.strip())
    return "#" + m.group(1) + (m.group(2) or "") if m else None


def window_look(slug, colors):
    lua = read(os.path.join(THEMES, slug, "hyprland.lua"))
    locals_ = dict(re.findall(r'local\s+(\w+)\s*=\s*"([^"]+)"', lua))
    # Gradient borders: local x = { colors = { "rgb(..)", ... }, angle = 45 }
    for name, body in re.findall(r"local\s+(\w+)\s*=\s*(\{\s*colors\s*=.*?\})\s*\n", lua):
        angle = re.search(r"angle\s*=\s*(\d+)", body)
        locals_[name] = " ".join(re.findall(r"rgba?\([0-9a-fA-F]+\)", body)) + (f" {angle.group(1)}deg" if angle else "")
    size = re.search(r"border_size\s*=\s*(\d+)", lua)
    active = re.search(r"\bactive_border\s*=\s*([\w\"(). ]+?),?\n", lua)
    raw = active.group(1).strip() if active else ""
    raw = locals_.get(raw, raw.strip('"')) or colors.get("hyprland_active_border", "")
    cols = [c for c in (hypr_color(x) for x in re.findall(r"rgba?\([0-9a-fA-F]+\)", raw)) if c]
    ang = re.search(r"(\d+)deg", raw)
    sh = re.search(r"shadow\s*=\s*\{(.*?)\}", lua, re.S)
    shadow = {"x": 0, "y": 0, "blur": 0, "color": "transparent"}
    if sh and "enabled = true" in sh.group(1):
        body = sh.group(1)
        off = re.search(r'offset\s*=\s*"(-?\d+)\s+(-?\d+)"', body)
        rng = re.search(r"range\s*=\s*(\d+)", body)
        col = re.search(r"\bcolor\s*=\s*([^,\n]+)", body)
        c = col.group(1).strip() if col else ""
        c = locals_.get(c, c.strip('"'))
        shadow = {"x": int(off.group(1)) if off else 0, "y": int(off.group(2)) if off else 0,
                  "blur": int(rng.group(1)) if rng and int(rng.group(1)) > 1 else 0,
                  "color": hypr_color(c) or "transparent"}
    return {"border": int(size.group(1)) if size else 2, "borderColors": cols or [colors.get("accent", "#888")],
            "angle": int(ang.group(1)) if ang else 45, "shadow": shadow}


def logos():
    js = ("const fs = require('fs');"
          "const src = fs.readFileSync(process.argv[1], 'utf8').replace('.pragma library', '');"
          "eval(src + '; console.log(JSON.stringify(byTheme));');")
    return json.loads(subprocess.run(["node", "-e", js, LOGOS], check=True, capture_output=True, text=True).stdout)


def collect_themes(out, rows):
    fonts = dict(re.findall(r'"([\w-]+)":\s*"([^"]+)"', read(FONTS)))
    square = set()
    for slug in os.listdir(THEMES):
        shape = os.path.join(THEMES, slug, "window-shape.json")
        if os.path.isfile(shape) and '"square"' in read(shape):
            square.add(slug)
    logo_map = logos()
    row_for = {r["paths"][0].split("/")[2]: r["md"] for r in rows if r["paths"][0].startswith("omarchy/themes/")}
    os.makedirs(os.path.join(out, "img"), exist_ok=True)
    themes = []
    for slug in sorted(os.listdir(THEMES)):
        d = os.path.join(THEMES, slug)
        if not os.path.isfile(os.path.join(d, "colors.toml")) or slug.startswith("omagen-preview-"):
            continue
        c = toml(os.path.join(d, "colors.toml"))
        bar = toml(os.path.join(d, "shell.bar.toml"))
        bgdir = os.path.join(d, "backgrounds")
        walls = sorted(f for f in os.listdir(bgdir) if f.endswith((".png", ".jpg", ".webp"))) if os.path.isdir(bgdir) else []
        a = {"preview": None, "bg": None, "walls": []}
        if os.path.exists(os.path.join(d, "preview.png")):
            img(os.path.join(d, "preview.png"), os.path.join(out, "img", f"{slug}-preview.jpg"), 1200, 84)
            a["preview"] = f"img/{slug}-preview.jpg"
        for i, w in enumerate(walls):
            name = os.path.splitext(w)[0]
            img(os.path.join(bgdir, w), os.path.join(out, "img", f"{slug}-{name}.jpg"), 560, 80)
            a["walls"].append({"src": f"img/{slug}-{name}.jpg", "name": re.sub(r"^\d+-", "", name).replace("-", " ")})
            if i == 0:
                img(os.path.join(bgdir, w), os.path.join(out, "img", f"{slug}-bg.jpg"), 1920, 72)
                a["bg"] = f"img/{slug}-bg.jpg"
        palette = {k: v for k, v in c.items() if isinstance(v, str) and v.startswith("#")}
        themes.append({
            "slug": slug, "title": title_of(slug), "mode": c.get("mode", "dark"),
            "proposed": not tracked(f"omarchy/themes/{slug}/colors.toml"),
            "colors": palette,
            "bar": {"bg": bar.get("background", palette.get("background")), "text": bar.get("text", palette.get("foreground")),
                    "active": bar.get("active", palette.get("accent"))},
            "window": window_look(slug, c) | {"rounding": 0 if slug in square else 10},
            "islands": first(os.path.join(d, "islands.style"), "soft"),
            "workspaces": first(os.path.join(d, "workspaces.style"), "dot"),
            "icons": first(os.path.join(d, "icons.theme")),
            "font": fonts.get(slug, "JetBrains Mono"),
            "logo": logo_map.get(slug),
            "md": row_for.get(slug, ""),
            **a,
        })
    themes.sort(key=lambda t: (not t["proposed"], t["slug"]))
    return themes


# ------------------------------------------------------------------ plugins

def bar_placement():
    """Where the committed shell.json puts each widget: {id: {section, island, config}}."""
    try:
        shell = json.loads(git("show", "HEAD:omarchy/shell.json"))
    except json.JSONDecodeError:
        shell = json.loads(read(os.path.join(REPO, "omarchy", "shell.json")))
    placed = {}
    bar = shell.get("bar", {})
    if bar.get("id"):
        placed[bar["id"]] = {"section": "bar itself", "config": {k: v for k, v in bar.items() if k != "layout"}}
    for section, items in (bar.get("layout") or {}).items():
        for i, it in enumerate(items):
            if isinstance(it, dict) and it.get("id"):
                placed.setdefault(it["id"], {"section": section, "position": i + 1, "island": it.get("island"),
                                             "config": {k: v for k, v in it.items() if k not in ("id", "island")}})
    plugins_cfg = shell.get("plugins") or {}
    return placed, plugins_cfg, set(shell.get("disabledPlugins") or []), bar.get("layout") or {}


def collect_plugins(rows, blurbs, placed, plugins_cfg, disabled):
    out = []
    for pid in sorted(os.listdir(PLUGINS)):
        d = os.path.join(PLUGINS, pid)
        man = os.path.join(d, "manifest.json")
        if not os.path.isfile(man):
            continue
        m = json.loads(read(man))
        files = sorted(os.path.relpath(os.path.join(r, f), d) for r, _, fs in os.walk(d) for f in fs
                       if not f.endswith((".png", ".bak")) and "__pycache__" not in r)
        row = next((r for r in rows if any(p.startswith(f"omarchy/plugins/{pid}/") for p in r["paths"])), None)
        cfg = plugins_cfg.get(pid) if isinstance(plugins_cfg, dict) else None
        out.append({
            "id": pid, "name": m.get("name", pid), "version": m.get("version", ""),
            "description": m.get("description", ""), "kinds": m.get("kinds", []),
            "clonedFrom": m.get("clonedFrom"), "keepLoaded": bool(m.get("keepLoaded")),
            "files": files[:60], "rowMd": row["md"] if row else "", "rowPaths": row["pathMd"] if row else "",
            "blurb": blurbs.get(pid, ""),
            # The README, then a PROVIDERS.md (how to write the plugin's providers) when it has one.
            "readme": "\n\n".join(read(os.path.join(d, f)) for f in ("README.md", "PROVIDERS.md") if os.path.exists(os.path.join(d, f))),
            "bar": placed.get(pid), "settings": cfg, "disabled": pid in disabled,
        })
    return out


# ------------------------------------------------------------------ keys, scripts

def collect_keys():
    keys, freed = [], []
    hypr = os.path.join(REPO, "hypr")
    for fname in sorted(os.listdir(hypr)):
        if not fname.endswith(".lua"):
            continue
        text = read(os.path.join(hypr, fname))
        lines = text.splitlines()

        def note_above(lineno):
            out, i = [], lineno - 2
            while i >= 0 and (lines[i].strip().startswith("--") or lines[i].strip().startswith("hl.unbind")):
                if lines[i].strip().startswith("--"):
                    out.insert(0, re.sub(r"^\s*-- ?", "", lines[i]))
                i -= 1
            return "\n".join(out).strip()

        for m in re.finditer(r'^\s*o\.(bind|rebind)\(\s*"([^"]+)"\s*,\s*"([^"]*)"\s*,?\s*("([^"]*)"(?=\s*[,)]))?', text, re.M):
            ln = text.count("\n", 0, m.start()) + 1
            keys.append({"keys": m.group(2), "desc": m.group(3), "cmd": m.group(5) or "",
                         "file": f"hypr/{fname}", "line": ln, "note": note_above(ln)})
        for m in re.finditer(r'ipairs\(\{([^}]*)\}\)\s*do\s*\n\s*o\.bind_hold\(\w+,\s*"([^"]+)"', text):
            ln = text.count("\n", 0, m.start()) + 1
            ks = re.findall(r'"([^"]+)"', m.group(1))
            keys.append({"keys": " / ".join(ks) + " (hold)", "desc": m.group(2), "cmd": "", "file": f"hypr/{fname}",
                         "line": ln, "note": note_above(ln)})
        for m in re.finditer(r'^\s*hl\.unbind\("([^"]+)"\)', text, re.M):
            if not any(k["keys"] == m.group(1) for k in keys) and m.group(1) not in re.findall(r'o\.(?:re)?bind\(\s*"([^"]+)"', text):
                ln = text.count("\n", 0, m.start()) + 1
                freed.append({"keys": m.group(1), "file": f"hypr/{fname}", "line": ln, "note": note_above(ln + 1)})
    return keys, freed


def collect_scripts(rows):
    out = []
    def row_md(path):
        r = next((r for r in rows if path in r["paths"]), None)
        return r["md"] if r else ""
    for f in sorted(os.listdir(os.path.join(REPO, "bin"))):
        p = f"bin/{f}"
        out.append({"name": f, "path": p, "kind": "Command", "doc": header_comment(os.path.join(REPO, p)), "rowMd": row_md(p)})
    for event in sorted(os.listdir(HOOKS)):
        for f in sorted(os.listdir(os.path.join(HOOKS, event))):
            p = f"omarchy/hooks/{event}/{f}"
            out.append({"name": f, "path": p, "kind": f"Hook: {event.removesuffix('.d')}",
                        "doc": header_comment(os.path.join(REPO, p)), "rowMd": row_md(p)})
    return out


def changelog(n=20):
    out = []
    for line in git("log", f"-{n}", "--date=short", "--format=%h%x09%ad%x09%s").splitlines():
        h, d, s = line.split("\t", 2)
        out.append({"hash": h, "date": d, "subject": s})
    return out


# ------------------------------------------------------------------ page

def main():
    out = os.path.abspath(sys.argv[1] if len(sys.argv) > 1 else os.path.join(REPO, "build", "docs"))
    src = source_base()
    intro, rows, blurbs, guides = readme_parts(src)
    placed, plugins_cfg, disabled, layout = bar_placement()
    keys, freed = collect_keys()
    data = {
        "meta": {"date": datetime.date.today().isoformat(), "commit": git("rev-parse", "--short", "HEAD").strip(),
                 "source": src, "intro": intro},
        "themes": collect_themes(out, rows),
        "plugins": collect_plugins(rows, blurbs, placed, plugins_cfg, disabled),
        "layout": layout,
        "keys": keys, "freed": freed,
        "scripts": collect_scripts(rows),
        "components": [{"path": r["paths"][0], "pathMd": r["pathMd"], "md": r["md"], "cat": category(r["paths"][0])} for r in rows],
        "guides": guides,
        "log": changelog(),
    }
    page = (read(os.path.join(HERE, "docs_template.html"))
            .replace("__MARKED__", read(os.path.join(HERE, "vendor", "marked.min.js")).replace("</script", "<\\/script"))
            .replace("__FONTS__", "&".join("family=" + f for f in GOOGLE_FONTS))
            .replace("__DATA__", json.dumps(data, ensure_ascii=False).replace("<", "\\u003c")))
    with open(os.path.join(out, "index.html"), "w", encoding="utf-8") as f:
        f.write(page)
    proposed = [t["slug"] for t in data["themes"] if t["proposed"]]
    print(f"docs -> {out}/index.html  ({len(data['themes'])} themes, {len(data['plugins'])} plugins, "
          f"{len(keys)} keybindings, {len(data['scripts'])} scripts/hooks, {len(guides)} guides"
          + (f"; proposed: {', '.join(proposed)}" if proposed else "") + ")")


if __name__ == "__main__":
    main()
