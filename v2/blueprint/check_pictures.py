#!/usr/bin/env python3
"""check_pictures.py [PATH ...] : the formulas with tensor networks in a blueprint and the text around them.
A path is a file or a folder with all that is in it; without one it is  blueprint/src .  A file is read together with
those that it inputs, so far as they are among the paths.

A label  eq:...  in a  tnmath  is an equation of the text, which both can cite.  Any other label is a letter that is
known only in the formulas of its  tntensors ,  \tninline  among them.  Within another one a  tnmath  would take a
page too many, and every later formula of its  tntensors  would be a wrong one.
"""
import os
import pathlib
import re
import sys

SOURCES = "blueprint/src"
COMMENT = re.compile(r"(?<!\\)((?:\\\\)*)%.*")
INPUT = re.compile(r"\\(?:input|include)\s*\{([^}]*)\}")
TENSORS = re.compile(r"(?=\\begin\{tntensors\})")
BRACED = r"(?:[^{}\\]|\\.)*"
for _ in range(9):                                                             # braces within braces
    BRACED = rf"(?:[^{{}}\\]|\\.|\{{{BRACED}\}})*"
FORMULA = re.compile(rf"\\begin\{{tnmath\}}(.*?)\\end\{{tnmath\}}|\\tninline\s*\{{({BRACED})\}}", re.S)
LABEL = re.compile(r"\\label\{([^}]*)\}")
CITED = re.compile(r"\\(eq|c|C)?ref\{([^}]*)\}")


class Sources:
    """The files that are checked, and which of them another one inputs."""

    def __init__(self, files):
        self.lines = {file: COMMENT.sub(r"\1", file.read_text(encoding="utf-8")).split("\n") for file in files}
        self.at = {str(file.resolve()): file for file in files}
        parts = {part for file in files for line in self.lines[file] for part in self.inputs(file, line)}
        self.whole = [file for file in files if file not in parts]

    def inputs(self, file, line):
        """The files that a line of this file inputs.  TeX runs in a folder above it: the uppermost one that fits."""
        names = INPUT.findall(line)
        folders = names and [*reversed(file.resolve().parents)]
        for name in names:
            name = f"{os.path.normpath(name.strip()).removesuffix('.tex')}.tex"
            tried = (os.path.normpath(folder / name) for folder in folders)
            yield from [self.at[path] for path in tried if path in self.at][:1]

    def document(self, file, within=()):
        """The lines of a file, each with its place, and behind a line those of the files that it inputs"""
        for number, line in enumerate(self.lines[file], 1):
            yield line, f"{file.name}:{number}"
            for part in self.inputs(file, line):
                if part not in (*within, file):
                    yield from self.document(part, (*within, file))


def labels(text):
    """The labels that a text sets:  (offset, label)"""
    return [(m.start(1), m[1]) for m in LABEL.finditer(text)]


def citations(text):
    """The labels that a text cites:  (offset, label) ; only  \\cref  takes several of them, between commas"""
    for m in CITED.finditer(text):
        for label in re.finditer("[^,]+" if m[1] in ("c", "C") else ".+", m[2]):
            yield m.start(2) + label.start(), label[0].strip()


def letters(find, formulas):
    """What  labels  or  citations  finds in the formulas and is known only there, with its places"""
    return {label: start + at for start, formula in formulas for at, label in find(formula)
            if not label.startswith("eq:")}


def remarks(text):
    """What is wrong in a document:  (offset, message)"""
    around = FORMULA.sub(lambda m: re.sub(r"[^\n]", " ", m[0]), text)
    known, start = {}, 0
    for scope in TENSORS.split(text):
        formulas = [(start + m.start(m.lastindex), m[m.lastindex]) for m in FORMULA.finditer(scope)]
        own, cited = letters(labels, formulas), letters(citations, formulas)
        yield from ((at, "a tnmath within a tnmath") for at, formula in formulas if r"\begin{tnmath}" in formula)
        yield from ((at, f"a tnmath cites {label}, which is not a label of one")
                    for label, at in cited.items() if label not in own)
        yield from ((at, f"nobody cites {label} : without a number the formula is easier to read")
                    for label, at in own.items() if label not in cited)
        known |= own
        start += len(scope)
    of_the_text = {label for _, label in labels(around)}
    yield from ((at, f"the text cites {label}, a letter within a tnmath: call it eq:{label}")
                for at, label in citations(around) if label in known and label not in of_the_text)


def main():
    paths = [pathlib.Path(p) for p in sys.argv[1:] or [SOURCES]]
    files = [f for p in paths for f in (sorted(p.rglob("*.tex")) if p.is_dir() else [p])]
    if not files or not all(f.is_file() for f in files):
        sys.exit("there is no .tex file:  " + "  ".join(map(str, paths)))
    sources, said = Sources(files), {}
    for file in sources.whole:
        lines, places = zip(*sources.document(file))
        text = "\n".join(lines)
        said |= {f"{places[text.count(chr(10), 0, at)]}: {message}": None for at, message in remarks(text)}
    print(*said, f"{len(files)} files, {len(said)} remarks", sep="\n")
    return bool(said)


if __name__ == "__main__":
    sys.exit(main())
