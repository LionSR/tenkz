#!/usr/bin/env python3
"""Samples and examples say what they mean in words of the language.  A style of TikZ in many of them
is a word that is missing; it may stand only where a shape, a style or a theme is declared."""
import pathlib, re, sys
ROOT = pathlib.Path(__file__).resolve().parent.parent
RAW = r"\b(?:fill|draw|opacity|line width|dash pattern|preaction|postaction|double)\s*="
DECLARED = r"^\s*(?:##|%|\\tn(?:shape|theme|type|declare|set)\b|\\(?:usetikzlibrary|tikzset|definecolor)\b)"
FREE = {"style.tex"}                                 # shows that styles of TikZ may be used
found, files = [], [*ROOT.glob("samples/*.txt"), *ROOT.glob("examples/*.tex")]
for path in sorted(files):
    for number, line in enumerate(path.read_text().splitlines(), 1):
        if path.name not in FREE and not re.match(DECLARED, line):
            found += [f"{path.name}:{number}: {m}" for m in re.findall(RAW, line)]
print("\n".join(found))
print(f"plain: {len(files)} files, {len(found)} styles of TikZ")
sys.exit(bool(found))
