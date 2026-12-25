#!/usr/bin/env python3
"""Typeset the samples: every picture beside its source, and a count of the words they use.

A sample file holds entries of the form

    ## where the picture comes from | what it shows
    LaTeX mathematics with \\tn{...}

Lines before the first entry are declarations for this file (names.tex holds those of all).

Usage: build.py [--series] [FILE ...]    (default: every *.txt here; writes build/NAME.pdf,
or build/NAME-1.pdf, ... for a long file)

--series writes build/series/NAME.pdf, where a sample has the style sheet of its source: the one of the
files tenkz2-theme-*.tex that mentions its arXiv number, or the default.
"""
import collections, concurrent.futures, os, pathlib, re, subprocess, sys, textwrap

HERE = pathlib.Path(__file__).resolve().parent
TEX = HERE.parent / "tex"
SERIES = "--series" in sys.argv
OUT = HERE / "build" / "series" if SERIES else HERE / "build"
PART = 25                                         # samples in one document

HEAD = r"""\documentclass[9pt]{extarticle}
\usepackage[a4paper,margin=1.2cm]{geometry}
\usepackage{amsmath,amssymb,tenkz2}
\setlength\parindent{0pt}\pagestyle{empty}\raggedbottom
\input{%s/names.tex}
\begin{document}
"""


def sheets():
    """arXiv number -> the theme that is made after it"""
    return {number: path.stem.removeprefix("tenkz2-theme-") for path in TEX.glob("tenkz2-theme-*.tex")
            for number in re.findall(r"arXiv:([\w./-]*\d)", path.read_text())}


SHEET = sheets()


def sheet_of(source):
    return next((SHEET[word] for word in source.split() if word in SHEET), "soft")


def declarations(path):
    return path.read_text().split("\n## ", 1)[0] + "\n" if not path.read_text().startswith("## ") else ""


def read(path):
    entry = None
    for line in path.read_text().splitlines():
        if line.startswith("## "):
            if entry:
                yield entry
            source, _, title = line[3:].partition("|")
            entry = [source.strip(), title.strip(), []]
        elif entry and line.strip():
            entry[2].append(line)
    if entry:
        yield entry


def verbatim(lines):
    out = []
    for line in lines:
        out += textwrap.wrap(line, 158, subsequent_indent="  ", break_long_words=False, break_on_hyphens=False)
    return "\\begin{verbatim}\n" + "\n".join(out) + "\n\\end{verbatim}\n"


def page(name, k, source, title, code):
    return ("\\typeout{sample %s-%d}\n" % (name, k) +
            ("\\tnset{theme=%s}\n" % sheet_of(source) if SERIES else "") +
            "\\begin{minipage}{\\linewidth}{\\footnotesize\\textbf{%s-%d}\\enspace %s\\hfill\\textit{%s}}\n"
            "\\[\\displaystyle %s\\]\n{\\fontsize{6}{7}\\selectfont %s}\\end{minipage}\\par\\medskip\\hrule\\medskip\n"
            % (name, k, title, source, "\n".join(code), verbatim(code)))


def words_of(text):
    used = set(re.findall(r"\\(?:at|for|where|on|along|around|wire|face|coarse)\b", text))
    return used | set(re.findall(r"[:,\[]\s*([a-z]+)\s*(?=[=,\]&\\}])", text))


def typeset(name):
    """The errors of build/name.tex, and the warnings of tenkz2, each with its sample."""
    subprocess.run(["lualatex", "-interaction=nonstopmode", name + ".tex"], cwd=OUT, stdout=subprocess.DEVNULL,
                   env={**os.environ, "TEXINPUTS": f"{TEX}:",
                                 "max_print_line": "1000"})
    log = (OUT / (name + ".log")).read_text(errors="replace")
    found, sample = [], name
    for kind, message in re.findall(r"^(sample |! |Package tenkz2 Warning: |.*tenkz2?: )(.*)$", log, re.M):
        if kind == "sample ":
            sample = message
        else:
            found.append(f"{sample}: {message}")
    return found


def main():
    OUT.mkdir(exist_ok=True, parents=True)
    files = [pathlib.Path(a).resolve() for a in sys.argv[1:] if a != "--series"] or sorted(HERE.glob("*.txt"))
    words, total, parts = collections.Counter(), 0, []
    for path in files:
        entries = list(read(path))
        total += len(entries)
        for first in range(0, len(entries), PART):          # a part is one document
            body = [HEAD % HERE, declarations(path)]
            for k, (source, title, code) in enumerate(entries[first:first + PART], first + 1):
                words.update(words_of("\n".join(code)))
                body.append(page(path.stem, k, source, title, code))
            name = path.stem + (f"-{first // PART + 1}" if len(entries) > PART else "")
            (OUT / (name + ".tex")).write_text("".join(body) + "\\end{document}\n")
            parts.append((len(body), name))
    names = [name for _, name in sorted(parts, reverse=True)]
    with concurrent.futures.ThreadPoolExecutor(os.cpu_count()) as pool:
        errors = sum(pool.map(typeset, names), [])
    print("\n".join(errors + [", ".join(f"{w} {n}" for w, n in words.most_common()),
                              f"{total} samples, {len(errors)} errors"]))
    return bool(errors)


if __name__ == "__main__":
    sys.exit(main())
