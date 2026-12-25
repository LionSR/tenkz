#!/usr/bin/env python3
"""The parameters [[n,k]] in the headings of the samples are those of the pictures below, their logical
operators are what their names say, and pictures with a mistake are refused."""
import re, subprocess, sys, tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
PATCH = r"\code{ : surface \face (1,1)..(5,5) \\ %s }"
WRONG = {                                            # a picture, and what is said about it
    r"\code{ \for x=1..3 \\ : xcheck \face (1,1), (2,1) \\ : zcheck \face (2,1), (3,1) }":
        "the checks at (1.5,1) and (2.5,1) do not commute",
    PATCH % r"\bar Z \wire (1,3), (5,3)": r"\bar Z does not commute with the check at (1,3.5)",
    PATCH % r"\bar X \wire (1,3), (4,3)": r"\bar X does not commute with the check at (4.5,2.5)",
    PATCH % r"\bar X \wire (1,1)..(2,2)": r"\bar X does not commute with the check at (2.5,1)",
    PATCH % r"\bar X \wire (2,1)..(3,2)": r"\bar X is a product of checks",
    PATCH % r"\bar X \wire (1.5,1.5), (2.5,1.5)": r"\bar X runs through no qubit",
    PATCH % r"\bar X_1 \wire (1,3), (5,3) \\ \bar Z_2 \wire (3,1), (3,5)": r"\bar X_1 does not commute with \bar Z_2",
    r"\code[periodic=xy]{ : edges \face (0,0)..(4,4) \\ \bar Z_1 \wire (1,0), (1,4) \\ \bar X_1 \wire (2.5,0), (2.5,4) }":
        r"\bar Z_1 commutes with \bar X_1",
}

SMALL = {                                            # a picture and its parameters: every point is a qubit
    r"\code{ \for x=1..3 \\ : zcheck \face (1,1), (2,1) }": "[[3,2]]",
    r"\code{ \for x=1..2, y=1..2 \\ : check \face (1,1), (2,1), (2,2), (1,2) }": "[[4,2]]",
    r"\code{ : surface \face (1,1)..(3,3) \\ \at (5,2) }": "[[10,2]]",
    r"\code{ \for x=1..3 \\ : node, fill=black \at (2,2) \\ : zcheck \face (1,1), (2,1) }": "[[3,2]]",
    r"\code{ : surface \face (1,1)..(3,3) \\ \at (5,1) \\ \at (5,2) \\ \bar X \wire (5,1), (5,2) }": "[[11,3]]",
}

lines, claims = [], {}                             # a source with one sample in every line
for f in sorted((ROOT / "samples").glob("*.txt")):
    for sample in re.split(r"^## ", f.read_text(), flags=re.M)[1:]:
        heading, body = sample.split("\n", 1)
        lines.append(body.replace("\n", " "))
        for n, k in re.findall(r"\[\[(\d+),(\d+)(?:,\d+)?\]\]", heading):
            claims.setdefault(len(lines), (f"{f.name}: {heading}", set()))[1].add((n, k))

def code(pictures):
    with tempfile.NamedTemporaryFile("w", suffix=".tex") as doc:
        doc.write("\n".join(pictures))
        doc.flush()
        return subprocess.run(["texlua", "tex/tn.lua", "code", doc.name], cwd=ROOT, capture_output=True, text=True).stdout

out = code(lines)
found = {}
for line, n, k in re.findall(r":(\d+)  \[\[(\d+),(\d+)\]\]  all checks commute", out):
    found.setdefault(int(line), set()).add((n, k))

bad = [f"{text}\n   the picture: {sorted(found.get(i, []))}" for i, (text, said) in claims.items()
       if not said <= found.get(i, set())]
bad += [f"line {m[1]}: {m[2]}" for m in re.finditer(r":(\d+)  (?!.*all checks commute)(.*)", out)]
said = dict(re.findall(r":(\d+)  \[\[\d+,\d+\]\]  (.*)", code(WRONG)))
bad += [f"{picture}\n   {said.get(str(i))}  instead of  {what}" for i, (picture, what) in enumerate(WRONG.items(), 1)
        if said.get(str(i)) != what]
found = re.findall(r":(\d+)  (\[\[.*?\]\])", code(SMALL))
bad += [f"{picture}\n   {dict(found).get(str(i))}  instead of  {what}" for i, (picture, what) in enumerate(SMALL.items(), 1)
        if dict(found).get(str(i)) != what]
print("\n".join(bad + [f"codes: {len(claims) + len(SMALL)} parameters, {len(WRONG)} mistakes, {len(bad)} differ from their pictures"]))
sys.exit(bool(bad))
