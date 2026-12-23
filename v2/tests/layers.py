#!/usr/bin/env python3
"""Every module of the compiler may use only the modules below it, and the core knows no
physics.  The table is the architecture; change it on purpose or not at all."""
import pathlib, re, sys
TEX = pathlib.Path(__file__).resolve().parent.parent / "tex"
MAY = {
    # core: text -> cells -> network
    "syntax": "", "space": "", "world": "syntax",
    "cell": "syntax world space", "ports": "syntax world space", "refer": "syntax space ports",
    "net": "syntax world space cell ports refer",
    # core: network -> paper
    "geometry": "syntax", "size": "syntax space geometry", "frame": "syntax space geometry",
    "ends": "space geometry", "layout": "syntax space geometry size frame ends refer",
    "pen": "syntax geometry", "leader": "syntax geometry pen",
    "notes": "syntax space geometry layout pen leader",
    "draw": "syntax space geometry layout pen notes",
    # modules: a step of the compiler each, by the hooks of net
    "tn": "syntax world space refer net", "circuit": "syntax world space net", "code": "world net",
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
