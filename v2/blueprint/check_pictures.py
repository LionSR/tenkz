#!/usr/bin/env python3
"""check_pictures.py [PATH ...] : the formulas with tensor networks in a blueprint and the text around them.
A path is a file or a folder with all that is in it; without one it is  blueprint/src .

A label  eq:...  in a  tnmath  is an equation of the text, which both can cite.  Any other label is a letter that is known
only in the formulas of its  tntensors .  Within another one a  tnmath  would take a page too many, and every later formula
of its  tntensors  would be a wrong one.
"""
import pathlib
import re
import sys

SOURCES = "blueprint/src"
FORMULA = re.compile(r"\\begin\{tnmath\}(.*?)\\end\{tnmath\}", re.S)
LABEL = re.compile(r"\\label\{([^}]*)\}")
CITED = re.compile(r"\\(?:eq|c|C)?ref\{([^}]*)\}")


def remarks(text):
    """What is wrong in a file:  (line, message)"""
    def line(at):
        return text.count("\n", 0, at) + 1

    def letters(found):
        return {label for label in found if not label.startswith("eq:")}
    text = re.sub(r"(?<!\\)%.*", lambda m: " " * len(m[0]), text)
    formulas = list(FORMULA.finditer(text))
    labels = letters(label for m in formulas for label in LABEL.findall(m[1]))
    cited = letters(label for m in formulas for label in CITED.findall(m[1]))
    around = FORMULA.sub(lambda m: re.sub(r"[^\n]", " ", m[0]), text)
    for m in formulas:
        if r"\begin{tnmath}" in m[1]:
            yield line(m.start()), "a tnmath within a tnmath"
    for m in CITED.finditer(around):
        if m[1] in labels:
            yield line(m.start()), f"the text cites {m[1]}, a letter within a tnmath: call it eq:{m[1]}"
    for label in sorted(cited - labels):
        yield 0, f"a tnmath cites {label}, which is not a label of one"
    for label in sorted(labels - cited):
        yield 0, f"nobody cites {label} : without a number the formula is easier to read"


def main():
    paths = [pathlib.Path(p) for p in sys.argv[1:] or [SOURCES]]
    files = [f for p in paths for f in (sorted(p.rglob("*.tex")) if p.is_dir() else [p])]
    if not files or not all(f.is_file() for f in files):
        sys.exit("there is no .tex file:  " + "  ".join(map(str, paths)))
    wrong = 0
    for file in files:
        for line, message in remarks(file.read_text(encoding="utf-8")):
            print(f"{file.name}:{line}: {message}")
            wrong += 1
    print(f"{len(files)} files, {wrong} remarks")
    return wrong > 0


if __name__ == "__main__":
    sys.exit(main())
