#!/usr/bin/env python3
"""Localization helper: finds the game's player-facing text and keeps the translations.

The game translates by ENGLISH SOURCE TEXT (the English string is the key):
Godot Controls translate their `text` automatically, and code that builds a string
with `%` formatting wraps the template in `tr()`. The `Loc` autoload loads
`assets/i18n/<code>.json` ({"_language": "Deutsch", "strings": {english: translated}})
into the TranslationServer.

    python3 tools/i18n.py extract            # -> tools/i18n_source.json (all strings + where)
    python3 tools/i18n.py status             # translated / missing per language
    python3 tools/i18n.py missing de [N]     # JSON of up to N untranslated strings for de
    python3 tools/i18n.py merge de part.json # add translations from a JSON object {en: de}
    python3 tools/i18n.py prune              # drop translations whose English is gone
    python3 tools/i18n.py check              # placeholders (%s %d %.1f {x}) match in every file
    python3 tools/i18n.py wrap [--apply]     # wrap "..%d.." % x templates in tr() (dry run by default)

Heuristics (extract): .tscn text/tooltip/placeholder/title properties, .tres
display_name/description, and string literals in .gd files under scenes/, scripts/ and
data/ that look like words (not paths, node names, identifiers, signals, action names,
print/push_* messages). `# i18n-skip` at the end of a line skips its strings;
`# i18n-text` takes every string on the line (lowercase words the heuristics skip).
"""
import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
I18N = ROOT / "assets" / "i18n"
SOURCE = ROOT / "tools" / "i18n_source.json"  # not shipped (tools/ has a .gdignore)
SCAN_DIRS = ["scenes", "scripts", "data"]

GD_STRING = re.compile(r'(?<![&^\w"])"((?:[^"\\\n]|\\.)*)"')
TSCN_PROP = re.compile(r'^(text|tooltip_text|placeholder_text|title|prompt|locked_prompt|display_name) = "((?:[^"\\]|\\.)*)"\s*$')
TRES_PROP = re.compile(r'^(display_name|description) = "((?:[^"\\]|\\.)*)"\s*$', re.S)
SKIP_LINE = re.compile(
    r"\b(print|printerr|print_debug|push_error|push_warning|assert|get_node|get_node_or_null|"
    r"has_node|find_child|is_action|is_action_pressed|is_action_released|action_press|"
    r"action_release|has_method|call_deferred|has_signal|emit_signal|set_meta|get_meta|has_meta|"
    r"get_shader_parameter|set_shader_parameter|load|preload|ResourceLoader|add_theme_|"
    r"get_theme_|has_theme_|ProjectSettings|get_value|set_value|has_section_key|is_in_group|"
    r"get_nodes_in_group|get_first_node_in_group|add_to_group|tween_property|tween_method)\b")
FORMAT_SPEC = re.compile(r"%[-+ 0#]*\d*(?:\.\d+)?[sdifxXc%v]|\{[a-z_0-9]*\}")
# "%%" is a literal percent sign; "60% vom" is not a placeholder (no space flag in Godot's %).
PLACEHOLDER = re.compile(r"%%|%[-+0#]*\d*(?:\.\d+)?[sdifxXcv]|\{[a-z_0-9]*\}")


def unescape(s):
    try:
        return bytes(s, "utf-8").decode("unicode_escape").encode("latin-1").decode("utf-8")
    except (UnicodeDecodeError, UnicodeEncodeError):
        return s.replace('\\"', '"').replace("\\n", "\n")


def looks_like_text(s):
    """True for player-facing words, False for identifiers, paths, formats..."""
    if not s or s != s.strip() and not s.strip():
        return False
    if any(p in s for p in ("res://", "user://", "uid://", "http://", "https://")):
        return False
    letters = re.sub(r"[^A-Za-zÀ-ÿ]", "", FORMAT_SPEC.sub("", s))
    if len(letters) < 2:
        return False
    if re.fullmatch(r"#?[0-9a-fA-F]{3,8}", s):
        return False
    if re.search(r"\\[\[\](){}?*+.^$|dwsb]", s):          # regexes
        return False
    bare = FORMAT_SPEC.sub("", s)
    if re.fullmatch(r"[a-z0-9_\-]+", bare):                # ids like fun-day-%d
        return False
    if re.fullmatch(r"[a-z0-9_]+", bare) or re.fullmatch(r"[A-Za-z]+_[A-Za-z0-9_]*", bare):
        return False                                        # ids with a number: tree_%s
    if re.fullmatch(r"[a-z0-9_]+", s):                      # identifiers, actions, groups
        return False
    if re.fullmatch(r"[a-z][A-Za-z0-9_]*", s):              # camelCase / method names
        return False
    if re.fullmatch(r"[A-Z][a-z0-9]+(?:[A-Z][a-z0-9]*)+\d*", s):  # NodeNames
        return False
    if " " not in s and re.search(r"[/.:@]", s) and not re.fullmatch(r"[A-Z0-9.!?:]+", s):
        return False                                        # node paths, file names
    if re.fullmatch(r"[A-Z_][A-Z0-9_]*_[A-Z0-9_]+", s):     # CONSTANT_NAMES
        return False
    if re.fullmatch(r"\w+\.\w{2,5}", s):
        return False
    return True


def scan():
    found = {}

    def add(text, where):
        text = unescape(text)
        if looks_like_text(text):
            found.setdefault(text, []).append(where)

    for d in SCAN_DIRS:
        for path in sorted((ROOT / d).rglob("*")):
            rel = path.relative_to(ROOT).as_posix()
            if path.suffix == ".gd":
                for n, line in enumerate(path.read_text(encoding="utf-8").splitlines(), 1):
                    # A (pre)load("res://...") only hides its own path, not the captions next to it.
                    line = RES_LOAD.sub("_RES_", line)
                    stripped = line.strip()
                    if stripped.startswith("#") or stripped.startswith("##") or line.rstrip().endswith("# i18n-skip"):
                        continue
                    if SKIP_LINE.search(line) or re.search(r"\.name = \"|\bname = \"[A-Z][A-Za-z]+\"$", line):
                        continue
                    code = line.split(" #")[0] if '"' not in line.split(" #")[-1] else line
                    for m in GD_STRING.finditer(code):
                        if "# i18n-text" in line:   # forced: words the heuristics skip
                            found.setdefault(unescape(m.group(1)), []).append(f"{rel}:{n}")
                        else:
                            add(m.group(1), f"{rel}:{n}")
            elif path.suffix == ".tscn":
                for n, line in enumerate(path.read_text(encoding="utf-8").splitlines(), 1):
                    m = TSCN_PROP.match(line)
                    if m:
                        add(m.group(2), f"{rel}:{n}")
            elif path.suffix == ".tres":
                text = path.read_text(encoding="utf-8")
                for m in re.finditer(r'^(display_name|description) = "((?:[^"\\]|\\.)*)"', text, re.M):
                    add(m.group(2), rel)
    return found


## Lines whose formatted string is never shown: node names, seeds, regexes.
RES_LOAD = re.compile(r'\b(?:pre)?load\("[^"]*"\)')
NOT_SHOWN = re.compile(r'\.name\s*=|\.seed\s*=|\.hash\(\)|RegEx|\bStringName\(')
WRAP = re.compile(r'(?<![\w&^"])("(?:[^"\\\n]|\\.)*%[-+ 0#]*\d*(?:\.\d+)?[sdif](?:[^"\\\n]|\\.)*")(\s*%\s)')


def wrap(apply):
    """tr("template") % args for player-facing templates; TranslationServer in static funcs."""
    changed = 0
    for d in SCAN_DIRS:
        for path in sorted((ROOT / d).rglob("*.gd")):
            lines = path.read_text(encoding="utf-8").split("\n")
            is_static = False
            dirty = False
            for i, line in enumerate(lines):
                m_func = re.match(r"^(static\s+)?func\s", line)
                if m_func:
                    is_static = bool(m_func.group(1))
                elif re.match(r"^\S", line):
                    is_static = False
                stripped = line.strip()
                if stripped.startswith("#") or line.rstrip().endswith("# i18n-skip") or SKIP_LINE.search(line):
                    continue
                if NOT_SHOWN.search(line):
                    continue

                def repl(m):
                    literal = m.group(1)
                    if not looks_like_text(unescape(literal[1:-1])):
                        return m.group(0)
                    before = line[:m.start()]
                    if before.endswith("tr(") or before.endswith("translate("):
                        return m.group(0)
                    if is_static:
                        return f"String(TranslationServer.translate({literal})){m.group(2)}"
                    return f"tr({literal}){m.group(2)}"

                new = WRAP.sub(repl, line)
                if new != line:
                    changed += 1
                    print(f"{path.relative_to(ROOT)}:{i + 1}: {new.strip()[:150]}")
                    lines[i] = new
                    dirty = True
            if dirty and apply:
                path.write_text("\n".join(lines), encoding="utf-8")
    print(f"{changed} line(s) {'changed' if apply else 'would change'}")


def load_lang(code):
    p = I18N / f"{code}.json"
    if not p.exists():
        return {"_language": code, "strings": {}}
    return json.loads(p.read_text(encoding="utf-8"))


def save_lang(code, data):
    data["strings"] = dict(sorted(data["strings"].items(), key=lambda kv: kv[0].lower()))
    (I18N / f"{code}.json").write_text(json.dumps(data, ensure_ascii=False, indent=1) + "\n", encoding="utf-8")


def languages():
    return sorted(p.stem for p in I18N.glob("*.json") if p.stem != "source")


def source_strings():
    return json.loads(SOURCE.read_text(encoding="utf-8"))["strings"]


def placeholders(s):
    return sorted(PLACEHOLDER.findall(s))


def main(argv):
    cmd = argv[1] if len(argv) > 1 else "status"
    I18N.mkdir(parents=True, exist_ok=True)
    if cmd == "extract":
        found = scan()
        out = {"note": "Generated by tools/i18n.py extract. Keys = English text.",
               "strings": {k: v[:6] for k, v in sorted(found.items(), key=lambda kv: kv[0].lower())}}
        SOURCE.write_text(json.dumps(out, ensure_ascii=False, indent=1) + "\n", encoding="utf-8")
        print(f"{len(found)} strings -> {SOURCE.relative_to(ROOT)}")
    elif cmd == "status":
        src = source_strings()
        print(f"source: {len(src)} strings")
        for code in languages():
            tr = load_lang(code)["strings"]
            done = sum(1 for k in src if tr.get(k))
            print(f"  {code}: {done}/{len(src)} ({100 * done // max(1, len(src))}%)")
    elif cmd == "missing":
        code = argv[2]
        limit = int(argv[3]) if len(argv) > 3 else 10 ** 9
        tr = load_lang(code)["strings"]
        missing = [k for k in source_strings() if not tr.get(k)][:limit]
        print(json.dumps({k: "" for k in missing}, ensure_ascii=False, indent=1))
    elif cmd == "merge":
        code, part = argv[2], Path(argv[3])
        data = load_lang(code)
        new = json.loads(part.read_text(encoding="utf-8"))
        src = source_strings()
        added = 0
        for k, v in new.items():
            if k in src and isinstance(v, str) and v.strip():
                data["strings"][k] = v
                added += 1
        save_lang(code, data)
        print(f"{code}: +{added} ({len(new) - added} ignored)")
    elif cmd == "prune":
        src = source_strings()
        for code in languages():
            data = load_lang(code)
            before = len(data["strings"])
            data["strings"] = {k: v for k, v in data["strings"].items() if k in src}
            save_lang(code, data)
            print(f"{code}: dropped {before - len(data['strings'])}")
    elif cmd == "wrap":
        wrap("--apply" in argv)
    elif cmd == "check":
        bad = 0
        for code in languages():
            for k, v in load_lang(code)["strings"].items():
                if placeholders(k) != placeholders(v):
                    bad += 1
                    print(f"{code}: placeholders differ: {k!r} -> {v!r}")
        print("placeholders OK" if bad == 0 else f"{bad} problem(s)")
        return 1 if bad else 0
    else:
        print(__doc__)
        return 2
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
