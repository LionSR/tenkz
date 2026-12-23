#!/usr/bin/env python3
"""The compiler stays readable: short lines, short functions, no accidental globals.

    style.py            check
    style.py --list     the longest functions and lines first"""
import pathlib, re, subprocess, sys
TEX = pathlib.Path(__file__).resolve().parent.parent / "tex"
LINE, BODY = 110, 60
GLOBALS = {"require_tenkz"}                       # set on purpose, by tenkz2.lua
OPEN = re.compile(r"\b(function|do|then|repeat)\b|\b(end|until)\b|\belseif\b")


def functions(text):
    """(name, first line, number of lines) of every function; do/then/end are balanced by hand."""
    stack, out = [], []
    for number, line in enumerate(text.split("\n"), 1):
        code = re.sub(r"'[^']*'|\"[^\"]*\"|--.*", "", re.sub(r"\\.", "", line))    # no strings, no comments
        for m in OPEN.finditer(code):
            word = m.group(0)
            if word == "elseif":                  # its `then' opens nothing new
                stack.pop()
            elif word in ("end", "until"):
                kind, name, first = stack.pop()
                if kind == "function":
                    out.append((name, first, number - first + 1))
            else:
                name = re.match(r"\s*([\w.]+)", code[m.end():]) if word == "function" else None
                stack.append((word, name.group(1) if name else "?", number))
    assert not stack, stack
    return out


def globals_set(path):
    code = subprocess.run(["texluac", "-l", "-p", path], capture_output=True, text=True).stdout
    return set(re.findall(r"SETTABUP\s.*_ENV \"(\w+)\"", code)) - GLOBALS


long_functions, long_lines, bad = [], [], []
for path in sorted(TEX.glob("*.lua")):
    text = path.read_text()
    long_functions += [(n, path.name, name, first) for name, first, n in functions(text)]
    long_lines += [(len(l), path.name, k) for k, l in enumerate(text.split("\n"), 1)]
    bad += [f"{path.name}: sets the global {g}" for g in sorted(globals_set(path))]
if "--list" in sys.argv:
    for n, file, name, first in sorted(long_functions, reverse=True)[:40]:
        print(f"{n:4} lines  {file}:{first}  {name}")
bad += [f"{file}:{first}  {name} has {n} lines" for n, file, name, first in long_functions if n > BODY]
bad += [f"{file}:{k}  is {n} wide" for n, file, k in long_lines if n > LINE]
if "--list" not in sys.argv:
    print("\n".join(bad))
print(f"style: {len(long_functions)} functions, {len(bad)} remarks")
sys.exit(bool(bad))
