#!/usr/bin/env python3
"""The parameters [[n,k]] in the headings of the samples are those of the pictures below."""
import re, subprocess, sys, tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent

lines, claims = [], {}                             # a source with one sample in every line
for f in sorted((ROOT / "samples").glob("*.txt")):
    for sample in re.split(r"^## ", f.read_text(), flags=re.M)[1:]:
        heading, body = sample.split("\n", 1)
        lines.append(body.replace("\n", " "))
        for n, k in re.findall(r"\[\[(\d+),(\d+)(?:,\d+)?\]\]", heading):
            claims.setdefault(len(lines), (f"{f.name}: {heading}", set()))[1].add((n, k))

with tempfile.NamedTemporaryFile("w", suffix=".tex") as doc:
    doc.write("\n".join(lines))
    doc.flush()
    out = subprocess.run(["texlua", "tex/tn.lua", "code", doc.name], cwd=ROOT, capture_output=True, text=True).stdout
found = {}
for line, n, k in re.findall(r":(\d+)  \[\[(\d+),(\d+)\]\]  all checks commute", out):
    found.setdefault(int(line), set()).add((n, k))

bad = [f"{text}\n   the picture: {sorted(found.get(i, []))}" for i, (text, said) in claims.items()
       if not said <= found.get(i, set())]
bad += [f"line {m[1]}: {m[2]}" for m in re.finditer(r":(\d+)  (.*do not commute)", out)]
print("\n".join(bad + [f"codes: {len(claims)} headings, {len(bad)} differ from their pictures"]))
sys.exit(bool(bad))
