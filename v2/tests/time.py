#!/usr/bin/env python3
"""A circuit or a tree is the same whichever way it is read: the same rows are written for time that runs to the
right, to the left, up and down, and the networks must be equal.  And a light cone is the region that
one would write by hand."""
import os, pathlib, re, subprocess, sys, tempfile
TEX = pathlib.Path(__file__).resolve().parent.parent / "tex"
CIRCUITS = [                                         # a row is a wire
    r"|0\rangle & H & \bullet & & \\ |0\rangle & & \oplus & \bullet & \\ |0\rangle & & & \oplus & \meter",
    r"& \times & A & \\ & & & \\ B & \times & & C",
    r"\bullet & & \bullet \\ \circ & \oplus & \\ U & \bullet & V",
    r"& \bullet & & \\ |0\rangle & \bullet & \langle 0| & |1\rangle \\ & X & Y & ",
]
TREES = [r"((a b)_e c)^\mu_d \to (a (b c)_f)^\nu", r"d \to ((a b)^\mu_e c) \to (a (b c)_f)_g"]
CONES = [                                            # the cone, and its places
    (r"\circuit[upward]{ : wide=2 \at (x,y) \for x=1..7, y=1..3 \where mod(x+y,2)=0 \\ %s }",
     r": region \past (4,3)..(4,3)", r": region \on (3,3)..(4,3), (2,2)..(5,2), (1,1)..(6,1)"),
    (r"\circuit{ H & \bullet & & \\ & \oplus & \bullet & \\ & & \oplus & \\ & & X & Y \\ %s }",
     r": region \past (3,2)", r": region \on (1,4)..(2,4), (2,3)..(3,3), (3,2)"),
    (r"\circuit{ Z & \bullet & & \\ & \oplus & \bullet & \\ & & \oplus & \\ & & X & Y \\ %s }",
     r": region \future Z", r": region \on (1,4)..(2,4), (2,3)..(3,3), (3,2)"),
]

WAYS = "right", "left", "up", "down"

def written(circuit, way):
    wires = [[cell.strip() for cell in row.split("&")] for row in circuit.split(r"\\")]
    rows = wires if way in ("right", "left") else [list(times) for times in zip(*wires, strict=True)]
    if way == "left": rows = [row[::-1] for row in rows]
    if way == "up": rows = rows[::-1]
    return r"\circuit[time=%s]{ %s }" % (way, r" \\ ".join(" & ".join(row) for row in rows))

def network(picture, way, ports=True):
    """Every tensor with all that is around it, without the numbers of tensors and wires."""
    out = subprocess.run(["texlua", TEX / "tn.lua", "show", picture], capture_output=True, text=True, check=True).stdout
    label = dict(re.findall(r"^tensor (\d+)  (.*)$", out, re.M))
    first, last = {"right": ("left", "right"), "left": ("right", "left"), "up": ("down", "up"), "down": ("up", "down")}[way]
    if not ports: out = re.sub(r"(\d)\.\w+", r"\1.leg", re.sub(r"!\w+\.\d+", f"!{last}.1", out))
    label |= {f"!{first}": "begin", f"!{last}": "end"}
    out = re.sub(r"\.link\d+", ".link", out)
    ends = [a.rsplit(".", 1) + b.rsplit(".", 1) for a, b in re.findall(r"^wire  (\S+) -- (\S+)$", out, re.M)]
    sort = {v: name for v, name in label.items()}
    for _ in label:
        around = {v: [] for v in label}
        for v, port, w, other in ends:
            around[v].append((port, other, sort[w])); around[w].append((other, port, sort[v]))
        sort = {v: str(hash((sort[v], tuple(sorted(around[v]))))) for v in label}
    return sorted(sort.values())

bad = []
for circuit in CIRCUITS:
    shown = {way: network(written(circuit, way), way) for way in WAYS}
    bad += [f"another network: {written(circuit, way)}" for way, sort in shown.items() if sort != shown["right"]]

for tree in TREES:
    shown = {way: network(r"\tree[time=%s]{ %s }" % (way, tree), way, False) for way in WAYS}
    bad += [f"another network: {tree} {way}" for way, sort in shown.items() if sort != shown["right"]]

document = "\\documentclass{article}\\usepackage{tenkz2}\\begin{document}\n%s\n\\end{document}\n" % "\n".join(
    picture % line for picture, *lines in CONES for line in lines)
with tempfile.TemporaryDirectory() as d:
    pathlib.Path(d, "c.tex").write_text(document)
    subprocess.run(["lualatex", "-interaction=nonstopmode", "c.tex"], cwd=d, capture_output=True,
                   env=os.environ | {"TEXINPUTS": f"{TEX}:"})
    drawn = re.findall(r"^\\tnsaved\{\w+\}\{(.*)\}\s*$", pathlib.Path(d, "c.tn").read_text(), re.M)[1:]
for k, (picture, cone, places) in enumerate(CONES):
    if drawn[2 * k] != drawn[2 * k + 1]: bad.append(f"{cone}  is not  {places}  in  {picture}")
print("\n".join(bad) or f"time: {len(CIRCUITS)} circuits and {len(TREES)} trees read in 4 ways, {len(CONES)} light cones")
sys.exit(bool(bad))
