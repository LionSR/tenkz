#!/usr/bin/env python3
"""Every module of the compiler may use only the modules below it, and the core knows no
physics.  The table is the architecture; change it on purpose or not at all."""
import pathlib, re, sys
TEX = pathlib.Path(__file__).resolve().parent.parent / "tex"
MAY = {
    # core: text -> cells -> network
    "syntax": "", "spell": "syntax", "number": "syntax", "space": "",
    "read": "syntax number", "world": "syntax spell number",
    "cell": "syntax spell world space", "ports": "syntax spell number world space",
    "refer": "syntax spell number space ports", "wires": "syntax world space ports refer",
    "net": "syntax spell number read world space cell ports refer wires",
    # core: network -> paper
    "geometry": "number", "path": "geometry", "outline": "",
    "size": "syntax spell space geometry", "frame": "syntax number space geometry",
    "course": "geometry path", "ends": "space geometry path course", "layout": "syntax space geometry outline size frame ends refer",
    "pen": "syntax spell geometry world", "leader": "syntax geometry path pen",
    "notes": "syntax number space geometry path layout pen leader",
    "weave": "geometry path", "strand": "syntax space geometry path course weave pen",
    "draw": "syntax space geometry layout pen strand notes",
    "tex": "syntax net size draw source check change",
    # modules: a step of the compiler each, by the hooks of net
    "onwire": "space", "route": "syntax space refer", "string": "syntax read world space cell refer route onwire",
    "tn": "world space cell refer onwire string net", "circuit": "syntax world space net", "code": "syntax world net",
    # what is read off a network
    "graph": "syntax", "match": "syntax graph", "source": "syntax",
    "change": "space cell graph", "check": "syntax net graph match source change", "export": "syntax source check",
    "formula": "syntax graph", "calc": "syntax graph match formula",
    "lean": "syntax source match check formula calc",
}
MODULES = "onwire route string tn circuit code graph match source change check export formula calc lean".split()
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
