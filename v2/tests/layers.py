#!/usr/bin/env python3
"""Every module of the compiler may use only the modules below it, and the core knows no
physics.  The table is the architecture; change it on purpose or not at all."""
import pathlib, re, sys
TEX = pathlib.Path(__file__).resolve().parent.parent / "tex"
MAY = {
    # core: points and curves, the only numbers are those of measure
    "syntax": "", "spell": "syntax", "time": "syntax", "number": "syntax", "space": "", "measure": "", "outline": "",
    "geometry": "number", "path": "geometry", "way": "space geometry path",
    # core: text -> cells -> network
    "copy": "syntax space", "read": "syntax number space world copy", "language": "syntax read world", "world": "syntax spell number",
    "theme": "syntax spell world", "cell": "syntax spell read world space", "ports": "syntax spell number world space",
    "empty": "syntax space ports", "refer": "syntax spell number space ports", "rim": "syntax measure space way cell ports refer", "line": "syntax world space ports refer way",
    "cross": "measure space geometry path way",
    "net": "syntax spell number read language world theme space time cell ports empty refer line rim cross",
    # core: network -> paper
    "size": "syntax spell measure space geometry", "room": "measure space geometry",
    "frame": "syntax number measure space geometry size room",
    "course": "measure space geometry path way", "ends": "syntax measure space geometry path course way",
    "layout": "syntax measure space geometry outline size frame ends refer",
    "pen": "syntax measure spell geometry world space", "tube": "syntax measure geometry pen", "leader": "syntax geometry path pen",
    "notes": "syntax number measure space geometry path room layout pen leader",
    "weave": "measure way tube", "strand": "syntax measure space geometry path way ends course tube weave pen",
    "draw": "syntax measure theme line space geometry layout pen strand notes",
    "rows": "", "tex": "syntax net size draw source check change rows",
    # modules: a step of the compiler each, by the hooks of net
    "onwire": "measure space way", "route": "syntax measure space path way refer line",
    "string": "syntax measure read world space cell refer line route onwire",
    "cone": "read space cell refer net", "tn": "world space cell ports refer onwire string cone net", "circuit": "syntax world space net", "tiling": "syntax world space geometry net",
    "code": "syntax world net tiling", "logical": "syntax line code", "braid": "syntax language", "tree": "syntax language",
    # what is read off a network
    "meaning": "syntax", "match": "syntax meaning", "isotopy": "meaning", "source": "syntax",
    "linear": "", "factor": "syntax linear", "sum": "syntax meaning linear factor", "derive": "meaning match linear factor sum",
    "change": "space cell meaning", "check": "syntax net meaning sum derive isotopy source change", 
    # networks as data
    "json": "syntax", "angle": "syntax number", "gateset": "syntax angle", "program": "syntax angle gateset",
    "gates": "syntax read cell language gateset", "history": "syntax angle gateset program meaning space",
    "qasm": "syntax angle gateset program", "stim": "syntax angle gateset program", "format": "syntax meaning program gateset json",
    "arrange": "", "press": "syntax", "tikz": "syntax press", "draft": "syntax world meaning arrange", "svg": "syntax program format press",
    "moments": "syntax gateset program", "exchange": "syntax net source check meaning history format qasm stim moments draft svg tikz lean", "file": "syntax language exchange",
    "formula": "syntax meaning", "calc": "syntax meaning match formula",
    "lean": "syntax source match check formula calc",
}
MODULES = "cone onwire route string tn circuit tiling code logical braid tree meaning match linear factor sum derive isotopy source change check formula calc lean json angle gateset program gates history qasm stim format moments arrange draft press svg tikz exchange file".split()
WORDS = r"qubit|\bmeter|measurement|stabilizer|\bmps\b|\bmpo\b|peps|circuit|controls|checks\b"
bad = []
listed = [re.findall(r"\w+", re.search(pattern, (TEX / name).read_text())[1])
          for name, pattern in (("tenkz2.sty", r"tnmodules \{(.*?)\}"), ("tenkz2.lua", r"MORE = \{(.*?)\}"))]
if listed[0] != listed[1]: bad.append(f"TeX loads the modules {listed[0]}, the command line {listed[1]}")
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
