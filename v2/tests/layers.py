#!/usr/bin/env python3
"""Every module of the compiler may use only the modules below it, and the core knows no
physics.  The table is the architecture; change it on purpose or not at all."""
import pathlib, re, sys
TEX = pathlib.Path(__file__).resolve().parent.parent / "tex"
MAY = {
    # core
    "syntax": "", "world": "syntax", "geometry": "syntax",
    "net": "syntax world", "layout": "syntax net geometry", "draw": "syntax net geometry layout",
    # modules: a step of the compiler each, by the hooks of net
    "tn": "syntax world net", "circuit": "syntax world net", "code": "world net",
    # what is read off a network
    "check": "syntax net", "lean": "syntax check", "export": "syntax net check",
}
WORDS = r"qubit|\bmeter|measurement|stabilizer|\bmps\b|\bmpo\b|peps|circuit|controls|checks\b"
bad = []
for path in sorted(TEX.glob("tenkz2-*.lua")):
    name = path.stem.removeprefix("tenkz2-")
    code = re.sub(r"--.*|\.\. ?controls", "", path.read_text())     # comments; TikZ's own word for a curve
    if name not in MAY:
        bad.append(f"{name}: not in the table"); continue
    for used in set(re.findall(r"require_tenkz\s*\(?\s*'(\w+)'", code)) - set(MAY[name].split()):
        bad.append(f"{name} uses {used}")
    if name in ("syntax", "world", "geometry", "net", "layout", "draw"):
        for w in sorted(set(re.findall(WORDS, code))):
            bad.append(f"{name}: the core speaks of {w}")
print("\n".join(bad) or f"layers: {len(MAY)} modules in order")
sys.exit(bool(bad))
