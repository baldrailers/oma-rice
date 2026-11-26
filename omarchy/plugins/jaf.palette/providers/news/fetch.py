#!/usr/bin/env python3
"""Fetch the news provider's sources and print one JSON list of stories.

    python3 -I fetch.py <sources as JSON> <mute words, comma separated>

Each source is {"id", "name", "region", "url", "kind": "rss" | "wikipedia"}.
Stories: {"source", "name", "regions", "title", "summary", "link", "time",
"also"}, newest first, at most two days old and at most PER_SOURCE from each
source. A story several sources carry is merged into the first: "also" names
the others and "regions" gathers theirs. Feeds that fail are skipped and
named in a final {"failed": [...]} entry, so one outage never blanks the list.

Network data is untrusted: every response is size- and time-limited, text is
stripped of markup and cut to length, and only http(s) links are kept.
"""
import concurrent.futures
import datetime as dt
import email.utils
import html
import json
import re
import sys
import urllib.parse
import urllib.request
import xml.etree.ElementTree as ET

MAX_BYTES = 3_000_000
TIMEOUT = 12
MAX_AGE = 2 * 86400
PER_SOURCE = 12
UA = "jaf-palette-news/1.0 (personal news reader)"


def get(url):
    req = urllib.request.Request(url, headers={"User-Agent": UA})
    with urllib.request.urlopen(req, timeout=TIMEOUT) as r:
        data = r.read(MAX_BYTES + 1)
    if len(data) > MAX_BYTES:
        raise ValueError("response too large")
    return data


def clean(text, limit):
    text = html.unescape(re.sub(r"<[^>]+>", " ", text or ""))
    text = re.sub(r"\s+", " ", text).strip()
    return text[:limit].rstrip() + ("…" if len(text) > limit else "")


def safe_link(url):
    url = (url or "").strip()
    return url if re.match(r"^https?://[^\s\"'<>]+$", url) and len(url) < 2000 else ""


def when(text):
    text = (text or "").strip()
    if not text:
        return 0
    try:
        return email.utils.parsedate_to_datetime(text).timestamp()
    except (TypeError, ValueError):
        pass
    try:  # ISO 8601 (Atom, RDF dc:date)
        return dt.datetime.fromisoformat(text.replace("Z", "+00:00")).timestamp()
    except ValueError:
        return 0


def local(tag):
    return tag.rsplit("}", 1)[-1].lower()


def child(el, *names):
    for c in el:
        if local(c.tag) in names:
            return c
    return None


def rss(src):
    root = ET.fromstring(get(src["url"]))
    items = [e for e in root.iter() if local(e.tag) in ("item", "entry")]
    out = []
    for it in items[:60]:
        t = child(it, "title")
        title = clean(t.text if t is not None else "", 220)
        if not title:
            continue
        link_el = child(it, "link")
        link = ""
        if link_el is not None:
            link = link_el.get("href") or (link_el.text or "")
        d = child(it, "description", "summary", "content")
        stamp = child(it, "pubdate", "date", "published", "updated")
        out.append({
            "title": title,
            "summary": clean(d.text if d is not None else "", 900),
            "link": safe_link(link),
            "time": when(stamp.text if stamp is not None else ""),
            "images": images_of(it),
        })
    return out


def images_of(it):
    """The item's picture, larger versions first (the feed's own often is a thumbnail)."""
    url = ""
    for c in it.iter():
        t = local(c.tag)
        u = c.get("url") or ""
        if t in ("thumbnail", "content") and u and (c.get("medium", "") == "image" or re.search(r"\.(jpe?g|png|webp)(\?|$)", u, re.I)):
            url = u
            break
        if t == "enclosure" and (c.get("type") or "").startswith("image"):
            url = u
            break
    if not url:
        for c in it:
            m = re.search(r"<img[^>]+src=[\"']([^\"']+)", c.text or "")
            if m:
                url = html.unescape(m.group(1))
                break
    url = safe_link(url)
    if not url.startswith("https://"):
        return []
    bigger = re.sub(r"(ichef\.bbci\.co\.uk/ace/standard/)\d+/", r"\g<1>800/", url)  # BBC sizes by path
    bigger = re.sub(r"-\d{2,4}x\d{2,4}(\.(?:jpe?g|png|webp))(\?.*)?$", r"\1", bigger, flags=re.I)  # WordPress sizes
    bigger = re.sub(r"\?resize=[^#]*$", "", bigger)  # Rappler's tachyon
    return [bigger, url] if bigger != url else [url]


WIKI_API = "https://en.wikipedia.org/w/api.php?action=parse&prop=wikitext&format=json&formatversion=2&page="


def wiki_text(markup):
    s = re.sub(r"<ref[^>]*/>|<ref.*?</ref>|<!--.*?-->", "", markup, flags=re.S)
    s = re.sub(r"\{\{[^{}]*\}\}", "", s)
    s = re.sub(r"\[\[(?:[^|\]]*\|)?([^\]]*)\]\]", r"\1", s)
    s = re.sub(r"\[https?://\S+\s*\(?([^\])]*)\)?\]", "", s)  # the cited sources, kept apart
    s = s.replace("'''", "").replace("''", "")
    return clean(s, 900)


def wikipedia(src):
    now = dt.datetime.now(dt.timezone.utc)
    out = []
    for back in (0, 1):  # today and yesterday, by Wikipedia's (UTC) dates
        day = now - dt.timedelta(days=back)
        page = "Portal:Current_events/%d_%s_%d" % (day.year, day.strftime("%B"), day.day)
        try:
            data = json.loads(get(WIKI_API + urllib.parse.quote(page)))
            text = data["parse"]["wikitext"]
        except Exception:
            continue
        stamp = dt.datetime(day.year, day.month, day.day, 12, tzinfo=dt.timezone.utc).timestamp()
        topic, parent = "", ""
        for line in text.splitlines():
            m = re.match(r"^'''(.+?)'''\s*$", line.strip())
            if m:
                topic, parent = wiki_text(m.group(1)), ""
                continue
            m = re.match(r"^(\*+)\s*(.*)$", line)
            if not m:
                continue
            depth, body = len(m.group(1)), m.group(2)
            cites = re.findall(r"\[(https?://\S+)\s*\(([^)]*)\)\]", body)
            sentence = wiki_text(body)
            if not cites:  # a heading line: "*[[2026 Southeast Asian haze]]"
                if depth == 1:
                    parent = sentence
                continue
            if depth == 1:
                parent = ""
            if not sentence:
                continue
            context = " · ".join(p for p in (topic, parent if depth > 1 else "") if p)
            out.append({
                "title": clean(sentence, 220),
                "summary": sentence + ("\n\n" + context if context else "")
                           + "\n\nReported by: " + ", ".join(clean(c[1], 40) for c in cites[:4]),
                "link": safe_link(cites[0][0]) or "https://en.wikipedia.org/wiki/" + urllib.parse.quote(page),
                "time": stamp,
            })
    return out


WORD = re.compile(r"[a-z0-9]+")
STOP = set("a an the of in on at to for and or with by from as is are was were be after over amid new says say".split())


def words(title):
    return {w for w in WORD.findall(title.lower()) if w not in STOP and len(w) > 2}


def main():
    sources = json.loads(sys.argv[1])
    mutes = [m.strip().lower() for m in (sys.argv[2] if len(sys.argv) > 2 else "").split(",") if m.strip()]
    stories = []

    def run(src):
        return src, (wikipedia(src) if src.get("kind") == "wikipedia" else rss(src))

    with concurrent.futures.ThreadPoolExecutor(max_workers=8) as pool:
        futures = [pool.submit(run, s) for s in sources if safe_link(s.get("url", ""))]
        for f in concurrent.futures.as_completed(futures):
            try:
                src, items = f.result()
            except Exception:
                continue
            for it in items:
                it.update(source=str(src["id"]), name=str(src["name"]), region=str(src["region"]))
                stories.append(it)
    # A source with nothing (an error, or an empty feed) is named, not fatal.
    got = {x["source"] for x in stories}
    failed = [s["name"] for s in sources if s.get("id") not in got]

    now = dt.datetime.now(dt.timezone.utc).timestamp()
    stories = [s for s in stories if not s["time"] or now - s["time"] < MAX_AGE]
    if mutes:
        stories = [s for s in stories if not any(m in (s["title"] + " " + s["summary"]).lower() for m in mutes)]
    stories.sort(key=lambda s: s["time"], reverse=True)
    count = {}
    capped = []
    for s in stories:
        count[s["source"]] = count.get(s["source"], 0) + 1
        if count[s["source"]] <= PER_SOURCE:
            capped.append(s)
    stories = capped

    # The same story from several sources: keep the first, note the others.
    kept = []
    for s in stories:
        w = words(s["title"])
        for k in kept:
            kw = k["_w"]
            if w and kw and len(w & kw) / len(w | kw) >= 0.5:
                if s["name"] not in k["also"] and s["name"] != k["name"]:
                    k["also"].append(s["name"])
                if s["region"] not in k["regions"]:
                    k["regions"].append(s["region"])
                if not k.get("images") and s.get("images"):
                    k["images"] = s["images"]
                break
        else:
            s["_w"], s["also"], s["regions"] = w, [], [s["region"]]
            kept.append(s)
    for k in kept:
        del k["_w"], k["region"]
    print(json.dumps(kept[:400] + [{"failed": failed}], ensure_ascii=False))



if __name__ == "__main__":
    main()
