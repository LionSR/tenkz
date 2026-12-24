#!/usr/bin/env python3
r"""Samples and examples say what they mean in words of the language.  A style of TikZ in many of them
is a word that is missing; it may stand only where a shape, a style or a theme is declared.  A text whose
place was tried out, .6 beside a line, is the name of that line, or a note about what is there: names and
notes find their places by themselves.  A text  \at  a place stands on a site or in the middle of two."""
import pathlib, re, sys
ROOT = pathlib.Path(__file__).resolve().parent.parent
RAW = r"\b(?:fill|draw|opacity|line width|dash pattern|preaction|postaction|double)\s*="
DECLARED = r"^\s*(?:##|%|\\tn(?:shape|theme|type|declare|set)\b|\\(?:usetikzlibrary|tikzset|definecolor)\b)"
TRIED = r"""(?:: text|"[^"]*")[^\\]*\\at (\([^()]*\))"""      # x+.5 is a middle, x+.24 is not
FREE = {"style.tex"}                                 # shows that styles of TikZ may be used
found, files = [], [*ROOT.glob("samples/*.txt"), *ROOT.glob("examples/*.tex")]
for path in sorted(files):
    for number, line in enumerate(path.read_text().splitlines(), 1):
        if path.name not in FREE and not re.match(DECLARED, line):
            found += [f"{path.name}:{number}: {m}" for m in re.findall(RAW, line)]
            places = [p for p in re.findall(TRIED, line) if re.search(r"\.(?!5\b|\.)\d", p)]
            found += [f"{path.name}:{number}: text at {p}" for p in places]
print("\n".join(found))
print(f"plain: {len(files)} files, {len(found)} styles of TikZ or places tried out")
sys.exit(bool(found))
