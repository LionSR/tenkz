#!/usr/bin/env python3
"""A name is written once and finds a free place: outside the picture if it is about a side of it,
and beyond the point where a line ends."""
import os, pathlib, re, subprocess, sys, tempfile
TEX = pathlib.Path(__file__).resolve().parent.parent / "tex"
PATCH = r"\code{ : surface \face (1,1)..(5,5) \\ %s }"
CASES = [                                            # a picture; its texts and where they are
    (PATCH % r"\wire (1,3), (5,3) : red, start=\bar X \\ \wire (3,1), (3,5) : blue, end=\bar Z",
     {r"\bar X": "left", r"\bar Z": "above"}),
    (PATCH % r'"n" \on (1,5)..(5,5) \\ "s" \on (1,1)..(5,1) \\ "w" \on (1,1)..(1,5) \\ "e" \on (5,1)..(5,5)',
     {"n": "above", "s": "below", "w": "left", "e": "right"}),
    (r"\code{ T : surface, above \face (1,1)..(5,5) \\ a : hole \at (2.5,2.5) }", {"T": "above", "a": "within"}),
    (PATCH % r"E \wire (2,2), (4,2), (4,4), (2,4), cycle : red", {"E": "within"}),
    (r'\tn{ A & B & C \\ D & E & F \\ "r" \on (1,2)..(3,2) \\ "l" \on (3,1)..(3,2) }', {"r": "above", "l": "right"}),
]
document = "\\documentclass{article}\\usepackage{tenkz2}\\begin{document}\n%s\n\\end{document}\n" % "\n\n".join(
    f"${picture}$" for picture, _ in CASES)
with tempfile.TemporaryDirectory() as d:
    pathlib.Path(d, "n.tex").write_text(document)
    subprocess.run(["lualatex", "-interaction=nonstopmode", "n.tex"], cwd=d, capture_output=True,
                   env=os.environ | {"TEXINPUTS": f"{TEX}:"})
    drawn = re.findall(r"^\\tnsaved\{\w+\}\{(.*)\}\s*$", pathlib.Path(d, "n.tn").read_text(), re.M)[1:]

def side(picture, x, y):
    """where a place is, seen from the tensors"""
    boxes = [[float(v) for v in t] for t in re.findall(r"\\tnshapeat\[[^]]*\]\{\w+\}" + r"\{([-\d.]+)\}" * 4, picture)]
    left, right = min(a - w / 2 for a, b, w, h in boxes), max(a + w / 2 for a, b, w, h in boxes)
    low, high = min(b - h / 2 for a, b, w, h in boxes), max(b + h / 2 for a, b, w, h in boxes)
    return "left" if x < left else "right" if x > right else "below" if y < low else "above" if y > high else "within"

bad = []
for (picture, names), strokes in zip(CASES, drawn, strict=True):
    texts = re.findall(r"\\tntext\[[^]]*\]\{([-\d.]+)\}\{([-\d.]+)\}\{\\\w+style (.*?)\}(?= ?\\)", strokes)
    seen = [(re.sub(r"\\tnwords\{(.*)\}", r"\1", text), side(strokes, float(x), float(y))) for x, y, text in texts]
    if sorted(seen) != sorted(names.items()): bad.append(f"{sorted(seen)}  instead of  {sorted(names.items())}  in  {picture}")
print("\n".join(bad) or f"names: {sum(len(n) for _, n in CASES)} in {len(CASES)} pictures, each once and in its place")
sys.exit(bool(bad))
