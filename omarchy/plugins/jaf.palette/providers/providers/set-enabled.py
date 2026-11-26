#!/usr/bin/env python3
"""Turn a palette provider on or off in jaf-palette.json, keeping comments.

    set-enabled.py <config> <provider-id> on|off

Off writes "enabled": false into the provider's entry under "providers";
on removes it again (and the entry, if nothing else is left). The file is
JSONC, so this edits text rather than re-serialising, and refuses to save
anything that wouldn't parse.
"""
import json, re, sys


def strip_jsonc(text):
    text = re.sub(r"(?m)^\s*//[^\n]*(\n|$)", "", text)
    return re.sub(r",(\s*[}\]])", r"\1", text)


def matching_brace(text, start):
    """Index of the } closing the { at text[start - 1]."""
    depth, i, in_str = 1, start, False
    while i < len(text):
        c = text[i]
        if in_str:
            if c == "\\":
                i += 1
            elif c == '"':
                in_str = False
        elif c == '"':
            in_str = True
        elif c == "/" and text.startswith("//", i):
            i = text.find("\n", i)
            if i < 0:
                break
        elif c == "{":
            depth += 1
        elif c == "}":
            depth -= 1
            if depth == 0:
                return i
        i += 1
    raise ValueError("unbalanced braces")


def main():
    path, pid, state = sys.argv[1], sys.argv[2], sys.argv[3]
    try:
        text = open(path).read()
    except FileNotFoundError:
        text = "{\n}\n"

    m = re.search(r'"providers"\s*:\s*\{', text)
    if not m:
        close = text.rstrip().rfind("}")
        before = text[:close].rstrip()
        sep = "" if before.endswith("{") or before.endswith(",") else ","
        text = before + sep + '\n\n  "providers": {\n  }\n' + text[close:]
        m = re.search(r'"providers"\s*:\s*\{', text)

    start, end = m.end(), matching_brace(text, m.end())
    block = text[start:end]
    # The provider's own entry, on a line that isn't a comment.
    entry = re.search(r'(?m)^([ \t]*)"%s"\s*:\s*\{([^{}]*)\}[ \t]*,?[ \t]*\n?' % re.escape(pid), block)

    if state == "off":
        if entry:
            inner = entry.group(2)
            if re.search(r'"enabled"\s*:', inner):
                inner = re.sub(r'"enabled"\s*:\s*(true|false)', '"enabled": false', inner)
            else:
                inner = ' "enabled": false,' + inner if inner.strip() else ' "enabled": false '
            new = '%s"%s": {%s},\n' % (entry.group(1), pid, inner)
            block = block[:entry.start()] + new + block[entry.end():]
        else:
            block = '\n    "%s": { "enabled": false },' % pid + block
    else:
        if entry:
            inner = re.sub(r'\s*"enabled"\s*:\s*(true|false)\s*,?', "", entry.group(2))
            new = "" if not inner.strip(" ,\n\t") else '%s"%s": {%s},\n' % (entry.group(1), pid, inner)
            block = block[:entry.start()] + new + block[entry.end():]

    out = text[:start] + block + text[end:]
    try:
        parsed = json.loads(strip_jsonc(out))
    except ValueError as e:
        sys.exit("not saving, the result wouldn't parse: %s" % e)
    want_off = state == "off"
    is_off = (parsed.get("providers", {}).get(pid, {}) or {}).get("enabled") is False
    if want_off != is_off:
        sys.exit("not saving, the edit didn't take")
    open(path, "w").write(out)


if __name__ == "__main__":
    main()
