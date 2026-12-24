#!/usr/bin/env python3
"""Every language of tenkz 2 has the same grammar: what may stand in a picture of one of them may
stand in all.  The same lines are put behind a picture in each language, and one letter gets a
colour; all must be drawn, and drawn alike."""
import os, pathlib, re, subprocess, sys, tempfile
TEX = pathlib.Path(__file__).resolve().parent.parent / "tex"
# a picture, and the same one with options in place of a letter
PICTURES = {
    r"\tn": ("A & B", "A & {B : violet}"),
    r"\circuit": (r"H & \bullet \\ & X", r"H & \bullet \\ & {X : violet}"),
    r"\gates": (r"H(a); \bullet(a) X(b)", r"H(a); \bullet(a) {X : violet}(b)"),
    r"\diagram": (r"A & B \\ \wire A, B", r"A & {B : violet} \\ \wire A, B"),
    r"\graph": (r"A & B \\ \wire A, B", r"A & {B : violet} \\ \wire A, B"),
    r"\code": (r": surface \face (1,1)..(3,3)", r": surface \face (1,1)..(3,3) \\ {q : point, violet} \at (2,2)"),
    r"\braid": (r"s_1 P_1", r"s_1 {P : violet}_1"),
    r"\tree": (r"((a b)_e c)_d", r"((a b)_{e : violet} c)_d"),
}
LINES = [                                            # behind any picture, and what is drawn of it
    (r"m \wire (0,-1), (2,-1) : green, heavy", r"tnwire\[[^]]*green[^]]*heavy"),
    (r"m : green, heavy \wire (0,-1), (2,-1)", r"tnwire\[[^]]*green[^]]*heavy"),
    (r'"word" : orange \at (0,-2)', r"orange.*word"),
    (r": point, orange \at (x,-2) \for x=0..4 \where x<2 or x=4", r"(?:orange.*){3}"),
    (r": region, green \on (0,-1)..(1,0)", r"tnregion\{?\[?[^\\]*green|green"),
    (r": green \face (0,-1), (1,-1), (1,-2)", r"tnface[^\\]*green"),
    (r'"note" \on (1,-1)', r"note"),
]
CELLS = [                                            # alone in a picture: a colour fills or is that of the text
    r"X : violet", r"X : plain, violet", r'"word" : violet', r"|0\rangle : violet", r"X : text, violet \at (1,1)",
    r"X : point, violet \at (1,1)", r"X : round, violet"]
OPTIONS = ["theme=ink", "wire[blue]", "gap=2", 'title="t"', "unit=2", "wire[>]"]        # each changes the picture

cases = []
for command, (body, coloured) in PICTURES.items():
    cases.append((f"{command}{{ {coloured} }}", "violet"))
    cases += [(rf"{command}{{ {body} \\ {line} }}", drawn) for line, drawn in LINES]
    if command in (r"\tn", r"\circuit", r"\diagram", r"\graph", r"\code"):
        cases += [(f"{command}{{ {cell} }}", "violet") for cell in CELLS]
    changed = r"\wire (0,-1), (2,-1)"                 # a picture with a line
    cases += [(rf"{command}{{ {body} \\ {changed} }}", "")]
    cases += [(rf"{command}[{option}]{{ {body} \\ {changed} }}", None) for option in OPTIONS]
document = "\\documentclass{article}\\usepackage{tenkz2}\\begin{document}\n%s\n\\end{document}\n" % "\n".join(
    code for code, _ in cases)
with tempfile.TemporaryDirectory() as d:
    pathlib.Path(d, "g.tex").write_text(document)
    out = subprocess.run(["lualatex", "-interaction=nonstopmode", "-file-line-error", "g.tex"], cwd=d, capture_output=True,
                         text=True, errors="replace", env=os.environ | {"TEXINPUTS": f"{TEX}:", "max_print_line": "1000"}).stdout
    saved = [                                        # the first one is the theme
             m[1] for m in re.finditer(r"^\\tnsaved\{\w+\}\{(.*)\}\s*$", pathlib.Path(d, "g.tn").read_text(), re.M)]
bad = re.findall(r"g\.tex:(\d+): Package tenkz2 Error: (.*)", out)
bad = [f"{cases[int(line) - 2][0]}\n     {text}" for line, text in bad]
if not bad:
    plain = None
    for (code, drawn), tikz in zip(cases, saved[1:], strict=True):
        if drawn is None and tikz == plain: bad.append(f"{code}\n     the option changes nothing")
        elif drawn and not re.search(drawn, tikz): bad.append(f"{code}\n     not drawn")
        if drawn == "": plain = tikz
print("\n".join(bad))
print(f"grammar: {len(PICTURES)} languages, {len(cases)} pictures, {len(bad)} wrong")
sys.exit(bool(bad))
