#!/usr/bin/env python3
"""Every picture belongs to the declarations in front of it, also to those that are declared again later:
in tests/declared.tex and in the examples a picture is the same for LuaLaTeX, for the command line, and in a
file that has only the pictures."""
import json, os, re, shutil, subprocess, sys, tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent


def write(kind, path):
    out = subprocess.run(["texlua", ROOT / "tex/tn.lua", "to", kind, path], capture_output=True, text=True)
    if out.returncode or not out.stdout:
        sys.exit(f"{path} is not written as {kind}: {out.stderr}")
    return out.stdout


def networks(path):
    """what the pictures of a file mean, without the lines where they stand"""
    return [{k: v for k, v in n.items() if k != "line"} for n in json.loads(write("json", path))["networks"]]


def drawn(text):
    """the pictures in some TikZ code"""
    text = text.split(r"\begin{document}")[-1]
    return [re.sub(r"\s|%\n", "", p) for p in re.findall(r"\\begin\{tnpicture\}.*?\\end\{tnpicture\}", text, re.S)]


def typeset(path):
    env = dict(os.environ, TEXINPUTS=f"{ROOT}/tex:")
    subprocess.run(["lualatex", "-interaction=batchmode", path.name], env=env, cwd=path.parent,
                   capture_output=True, check=True)
    return drawn(path.with_suffix(".tn").read_text())


def alone(path):
    """a file beside this one that has only its pictures"""
    out = path.with_name(f"alone-{path.name}")
    out.write_text(write("tex", path))
    return out


bad, count = [], 0
with tempfile.TemporaryDirectory() as folder:
    folder = Path(folder) / "all"
    shutil.copytree(ROOT / "examples", folder)
    declared = Path(shutil.copy(ROOT / "tests" / "declared.tex", folder))
    for path in sorted(folder.glob("*.tex")):
        before, after = networks(path), networks(alone(path))
        count += len(before)
        bad += [f"{path.name}: picture {i} means something else when it is written alone"
                for i, (a, b) in enumerate(zip(before, after), 1) if a != b]
        if len(before) != len(after): bad.append(f"{path.name}: {len(before)} pictures, alone {len(after)}")
    here = drawn(write("tikz", declared))
    others = {"LuaLaTeX": typeset(declared), "a file with only the pictures": drawn(write("tikz", alone(declared)))}
    for what, other in others.items():
        bad += [f"{'only' if p in other else 'not'} in {what}:\n{p}" for p in {*other} ^ {*here}]
print("\n".join(bad[:10] + [f"declared: {count} pictures, {len(bad)} that have lost a declaration"]))
sys.exit(bool(bad))
