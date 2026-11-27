#!/usr/bin/env python3
"""Three-way merge for the settings files jaf-rice edits in place.

    merge_tuned.py BASE LIVE REPO OUT

BASE is what install.sh placed last time, LIVE what is in ~/.config now,
REPO the repo's copy. A value changed live (jaf-rice, SUPER + Z, the bar edge)
since the last install wins; a value changed only in the repo lands. Objects
merge key by key; arrays of objects that all carry an "id" (shell.json's
plugins, the bar's widgets) merge entry by entry; other arrays are taken
whole. Exits non-zero when a file isn't plain JSON (install.sh then keeps
LIVE as it is).
"""
import json
import sys

MISSING = object()


def by_id(value):
    if isinstance(value, list) and value and all(isinstance(x, dict) and "id" in x for x in value):
        return {x["id"]: x for x in value}
    return None


def merge(base, live, repo):
    if live == base:
        return repo
    if repo == base or repo == live:
        return live
    if all(isinstance(v, dict) for v in (base, live, repo) if v is not MISSING) and isinstance(live, dict) and isinstance(repo, dict):
        b = base if isinstance(base, dict) else {}
        out = {}
        for key in list(repo) + [k for k in live if k not in repo]:
            value = merge(b.get(key, MISSING), live.get(key, MISSING), repo.get(key, MISSING))
            if value is not MISSING:
                out[key] = value
        return out
    lb, ll, lr = by_id(base if base is not MISSING else []) or {}, by_id(live), by_id(repo)
    if ll is not None and lr is not None:
        order = list(lr) + [k for k in ll if k not in lr]
        out = []
        for key in order:
            value = merge(lb.get(key, MISSING), ll.get(key, MISSING), lr.get(key, MISSING))
            if value is not MISSING:
                out.append(value)
        return out
    # Changed on both sides and not mergeable: the live change wins.
    return live


def main():
    base_path, live_path, repo_path, out_path = sys.argv[1:5]
    docs = []
    for path in (base_path, live_path, repo_path):
        with open(path, encoding="utf-8") as f:
            docs.append(json.load(f))
    merged = merge(*docs)
    with open(out_path, "w", encoding="utf-8") as f:
        json.dump(merged, f, indent=2, ensure_ascii=False)
        f.write("\n")


if __name__ == "__main__":
    try:
        main()
    except (ValueError, OSError, IndexError) as e:
        print(f"merge_tuned: {e}", file=sys.stderr)
        sys.exit(1)
