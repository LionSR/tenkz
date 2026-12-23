#!/usr/bin/env python3
"""Compile the TeX examples of README.md; every one must run without an error."""
import pathlib, re, subprocess, sys, tempfile
ROOT = pathlib.Path(__file__).resolve().parent.parent
blocks = re.findall(r"```tex\n(.*?)```", (ROOT / "README.md").read_text(), re.S)
body = "\n".join(b.replace("\\usepackage{tenkz2}\n", "") for b in blocks)
source = ("\\documentclass{article}\\usepackage[a4paper,margin=2cm]{geometry}\\usepackage{amsmath,tenkz2}\\begin{document}\n"
          "\\tndeclare{T}{peps}\\tndeclare{C}{corner}\\tndeclare{E}{edge}\\tndeclare[circuit]{X,Z,H}{op}\n" + body + "\\end{document}\n")
with tempfile.TemporaryDirectory() as d:
    (pathlib.Path(d) / "readme.tex").write_text(source)
    import os
    subprocess.run(["lualatex", "-interaction=nonstopmode", "readme.tex"], cwd=d, stdout=subprocess.DEVNULL,
                   env={**os.environ, "TEXINPUTS": f"{ROOT / 'tex'}:"})
    log = (pathlib.Path(d) / "readme.log").read_text(errors="replace")
    if len(sys.argv) > 1:
        pathlib.Path(sys.argv[1]).write_bytes((pathlib.Path(d) / "readme.pdf").read_bytes())
errors = re.findall(r"^! .*|^Package tenkz2 Warning: the leg.*", log, re.M)
print("\n".join(errors) or f"README.md: {len(blocks)} examples compile")
sys.exit(bool(errors))
