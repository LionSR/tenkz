#!/usr/bin/env python3
"""Typeset the samples: every picture beside its source, and a count of the words they use.

A sample file holds entries of the form

    ## where the picture comes from | what it shows
    LaTeX mathematics with \\tn{...}

Lines before the first entry are declarations for this file (names.tex holds those of all).

Usage: build.py [FILE ...]          (default: every *.txt here; writes build/NAME.pdf)
"""
import collections, pathlib, re, subprocess, sys, textwrap

HERE = pathlib.Path(__file__).resolve().parent
OUT = HERE / "build"

HEAD = r"""\documentclass[9pt]{extarticle}
\usepackage[a4paper,margin=1.2cm]{geometry}
\usepackage{amsmath,amssymb,tenkz2}
\setlength\parindent{0pt}\pagestyle{empty}\raggedbottom
\input{%s/names.tex}
\begin{document}
"""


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


def main():
    OUT.mkdir(exist_ok=True)
    files = [pathlib.Path(a).resolve() for a in sys.argv[1:]] or sorted(HERE.glob("*.txt"))
    words, total, bad = collections.Counter(), 0, 0
    jobs = []
    for path in files:
        body = [HEAD % HERE, declarations(path)]
        for k, (source, title, code) in enumerate(read(path), 1):
            total += 1
            text = "\n".join(code)
            used = set(re.findall(r"\\(?:at|for|where|over|along|around|wire)\b", text))
            used |= set(re.findall(r"[:,\[]\s*([a-z]+)\s*(?=[=,\]&\\}])", text))
            words.update(used)
            body.append(
                "\\begin{minipage}{\\linewidth}{\\footnotesize\\textbf{%s-%d}\\enspace %s\\hfill\\textit{%s}}\n"
                "\\[\\displaystyle %s\\]\n{\\fontsize{6}{7}\\selectfont %s}\\end{minipage}\\par\\medskip\\hrule\\medskip\n"
                % (path.stem, k, title, source, text, verbatim(code)))
        body.append("\\end{document}\n")
        (OUT / (path.stem + ".tex")).write_text("".join(body))
        jobs.append((path.stem, subprocess.Popen(
            ["lualatex", "-interaction=nonstopmode", path.stem + ".tex"], cwd=OUT,
            stdout=subprocess.DEVNULL, env={**__import__("os").environ, "TEXINPUTS": f"{HERE.parent / 'tex'}:"})))
    for name, job in jobs:
        job.wait()
        log = (OUT / (name + ".log")).read_text(errors="replace")
        errors = re.findall(r"^(?:! |.*tenkz2?: )(.*)$(?:\n(l\.\d+ .*))?", log, re.M)
        bad += len(errors)
        for message, line in errors:
            print(f"{name}: {message} {line}")
    print(f"{total} samples, {bad} errors")
    print(", ".join(f"{w} {n}" for w, n in words.most_common()))
    return bad > 0


sys.exit(main())
