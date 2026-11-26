#!/usr/bin/env python3
"""Fetch one story's picture for the news preview.

    python3 -I lead_image.py <out path> <article link> [image url …]

Tries the image URLs in order (the feed's, larger versions first), then the
picture the article page declares for sharing (og:image / twitter:image).
Writes <out path> atomically and exits 0, or exits 1 when there's none.
Only https, only image responses, with time and size limits.
"""
import os
import re
import sys
import urllib.request

UA = "Mozilla/5.0 (X11; Linux x86_64) jaf-palette-news/1.0"
TIMEOUT = 10
MAX_IMAGE = 8_000_000
MAX_PAGE = 1_500_000


def fetch(url, limit, want_image):
    if not re.match(r"^https://[^\s\"'<>]+$", url or "") or len(url) > 2000:
        return None
    req = urllib.request.Request(url, headers={"User-Agent": UA})
    with urllib.request.urlopen(req, timeout=TIMEOUT) as r:
        kind = (r.headers.get("Content-Type") or "").lower()
        if want_image and not kind.startswith("image/"):
            return None
        data = r.read(limit + 1)
    return None if len(data) > limit else data


def share_image(page):
    head = page[:400_000].decode("utf-8", "replace")
    for prop in ("og:image", "twitter:image", "og:image:url"):
        for pat in (r"<meta[^>]+(?:property|name)=[\"']%s[\"'][^>]*content=[\"']([^\"']+)" % re.escape(prop),
                    r"<meta[^>]+content=[\"']([^\"']+)[\"'][^>]*(?:property|name)=[\"']%s[\"']" % re.escape(prop)):
            m = re.search(pat, head, re.I)
            if m:
                return m.group(1).replace("&amp;", "&")
    return ""


def main():
    out, link, candidates = sys.argv[1], sys.argv[2], sys.argv[3:]
    data = None
    for url in candidates:
        try:
            data = fetch(url, MAX_IMAGE, True)
        except Exception:
            data = None
        if data:
            break
    if not data:
        try:
            page = fetch(link, MAX_PAGE, False)
            url = share_image(page) if page else ""
            data = fetch(url, MAX_IMAGE, True) if url else None
        except Exception:
            data = None
    if not data:
        sys.exit(1)
    os.makedirs(os.path.dirname(out), exist_ok=True)
    tmp = out + ".part"
    with open(tmp, "wb") as f:
        f.write(data)
    os.replace(tmp, out)


if __name__ == "__main__":
    main()
