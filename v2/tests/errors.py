#!/usr/bin/env python3
"""Every mistake in tests/errors.tex gets the error that is written behind it, and only that."""
import os, re, subprocess, sys, tempfile
from pathlib import Path

HERE = Path(__file__).resolve().parent


def expected():
    """line -> message"""
    lines = (HERE / "errors.tex").read_text().split("\n")
    return {i: l.rsplit("% ", 1)[1].strip() for i, l in enumerate(lines, 1) if i > 3 and "% " in l}


def reported():
    env = dict(os.environ, TEXINPUTS=f"{HERE.parent}/tex:", max_print_line="1000", error_line="250")
    with tempfile.TemporaryDirectory() as out:
        command = ["lualatex", "-interaction=nonstopmode", f"-output-directory={out}", "errors.tex"]
        log = subprocess.run(command, cwd=HERE, env=env, capture_output=True, text=True, errors="replace").stdout
    errors = re.findall(r"^! (.*?)\n.*?^l\.(\d+)", log, re.M | re.S)
    return [(int(line), re.sub(r"^Package tenkz2 Error: |\.$", "", text)) for text, line in errors]


want, got = expected(), reported()
bad = [f"line {l}: expected  {t}\n   got  {[x for m, x in got if m == l]}" for l, t in want.items()
       if [x for m, x in got if m == l] != [t]]
bad += [f"line {l}: unexpected  {t}" for l, t in got if l not in want]
print("\n".join(bad + [f"errors: {len(want)} mistakes, {len(bad)} with another message"]))
sys.exit(bool(bad))
