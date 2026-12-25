"""Formulas set by LuaLaTeX, and the TikZ code of their pictures, for the tests."""
import os, pathlib, re, subprocess, tempfile

TEX = pathlib.Path(__file__).resolve().parent.parent / "tex"
DOCUMENT = "\\documentclass{article}\\usepackage{tenkz2}\\begin{document}\n%s\n\\end{document}\n"


def pictures(lines):
    """what LuaLaTeX says about a document with these lines, the first of which is line 2, and its pictures"""
    with tempfile.TemporaryDirectory() as d:
        pathlib.Path(d, "t.tex").write_text(DOCUMENT % "\n".join(lines))
        said = subprocess.run(["lualatex", "-interaction=nonstopmode", "-file-line-error", "t.tex"], cwd=d, text=True,
                              capture_output=True, errors="replace",
                              env=os.environ | {"TEXINPUTS": f"{TEX}:", "max_print_line": "1000"}).stdout
        saved = pathlib.Path(d, "t.tn").read_text().split("\\tnsaved{")[2:]           # the first one is the theme
    return said, [re.sub(r"\s+", " ", s[s.index("{") + 1:s.rindex("}")]) for s in saved]
