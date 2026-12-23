#!/usr/bin/env python3
"""Every module of the compiler may use only the modules below it, and the core knows no
physics.  The table is the architecture; change it on purpose or not at all."""
import pathlib, re, sys
TEX = pathlib.Path(__file__).resolve().parent.parent / "tex"
MAY = {
    # core: text -> cells -> network
    "syntax": "", "number": "syntax", "space": "",
    "read": "syntax number", "world": "syntax number",
    "cell": "syntax world space", "ports": "syntax number world space",
    "refer": "syntax number space ports", "wires": "syntax world space ports refer",
    "net": "syntax number read world space cell ports refer wires",
    # core: network -> paper
    "geometry": "number", "path": "geometry", "outline": "",
    "size": "syntax space geometry", "frame": "syntax number space geometry",
    "ends": "space geometry path", "layout": "syntax space geometry outline size frame ends refer",
    "pen": "syntax geometry world", "leader": "syntax geometry path pen",
    "notes": "syntax number space geometry path layout pen leader",
    "draw": "syntax space geometry path layout pen notes",
    "tex": "syntax net size draw",
    # modules: a step of the compiler each, by the hooks of net
    "tn": "syntax read world space cell refer net", "circuit": "syntax world space net", "code": "world net",
    # what is read off a network
    "check": "syntax net", "lean": "syntax check", "export": "syntax net check",
}
MODULES = "tn circuit code check lean export".split()
WORDS = r"qubit|\bmeter|measurement|stabilizer|\bmps\b|\bmpo\b|peps|circuit|controls|checks\b"
bad = []
for path in sorted(TEX.glob("tenkz2-*.lua")):
    name = path.stem.removeprefix("tenkz2-")
    code = re.sub(r"--.*|\.\. ?controls", "", path.read_text())     # comments; TikZ's own word for a curve
    if name not in MAY:
        bad.append(f"{name}: not in the table"); continue
    for used in set(re.findall(r"require_tenkz\s*\(?\s*'(\w+)'", code)) - set(MAY[name].split()):
        bad.append(f"{name} uses {used}")
    if name not in MODULES:
        for w in sorted(set(re.findall(WORDS, code))):
            bad.append(f"{name}: the core speaks of {w}")
print("\n".join(bad) or f"layers: {len(MAY)} modules in order")
sys.exit(bool(bad))
