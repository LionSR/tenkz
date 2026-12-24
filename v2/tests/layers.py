#!/usr/bin/env python3
"""The architecture.  The compiler has seven parts, folders of tex/ , and the program around them.  A part may use
only those named here, and through their doors; behind its doors it may change without anybody noticing.  No two files
need each other, and the parts below the modules know no physics.  Change the table on purpose or not at all."""
import pathlib, re, sys
TEX = pathlib.Path(__file__).resolve().parent.parent / "tex"
ALL = "every file"
PARTS = {                                            # the parts it may use; its doors
    "base": ("", ALL),                               # text, numbers, sites, curves, and the proportions of a picture
    "language": ("base", ALL),                       # what is written: documents, declarations, cells and lines
    "network": ("base language", "net remark meaning"),     # what a picture says: tensors and which leg meets which
    "picture": ("base language network", "picture"),            # how it looks
    "proof": ("base language network", "check change lean"),      # what follows from what
    "exchange": ("base language network proof", "exchange gateset json"),   # other programs, and their gates
    "modules": ("base language network exchange", "code logical"),          # words for tensor networks, circuits, codes
    "": ("base language network picture proof exchange modules", ""),       # TeX and the command line
}
# a module is a step of the compiler and may work with what the network is made of
WORKBENCH = {"modules": "cell ports refer line"}
WORDS = r"qubit|\bmeter|measurement|stabilizer|\bmps\b|\bmpo\b|peps|circuit|controls|checks\b"
LOOKS = r"\.st\b|label_style|look\.tint|opt\.theme|of_picture"   # a network knows no theme

files = {path.stem.removeprefix("tenkz2-") if "-" in path.stem else path.name: path for path in sorted(TEX.rglob("*.lua"))}
part_of = {name: str(path.parent.relative_to(TEX)).replace(".", "") for name, path in files.items()}
code = {name: re.sub(r"--.*|\.\. ?controls", "", path.read_text()) for name, path in files.items()}   # controls: TikZ
uses = {name: set(re.findall(r"require_tenkz\s*\(?\s*'(\w+)'", text)) - {"files"} for name, text in code.items()}
bad = [f"{name}: {part} is no part" for name, part in part_of.items() if part not in PARTS]
for name in files if not bad else ():
    here = part_of[name]
    for used in sorted(uses[name]):
        there = part_of[used]
        doors = PARTS[there][1]
        if there == here: continue
        if there not in PARTS[here][0].split(): bad.append(f"{here}/{name} uses {there}/{used}, a part above it")
        elif doors is not ALL and used not in (doors + " " + WORKBENCH.get(here, "")).split():
            bad.append(f"{here}/{name} uses {there}/{used}, which is no door")
    if here in ("base", "language", "network", "picture"):
        bad += [f"{here}/{name}: the core speaks of {w}" for w in sorted(set(re.findall(WORDS, code[name])))]
    if here in ("network", "modules", "proof", "exchange"):
        bad += [f"{here}/{name}: {w} is a matter of the picture" for w in sorted(set(re.findall(LOOKS, code[name])))]

done, open_ = set(), []
def visit(name):
    if name in open_: bad.append("a circle: " + " ".join(open_[open_.index(name):] + [name]))
    if name in open_ or name in done: return
    open_.append(name)
    for used in sorted(uses[name]): visit(used)
    done.add(open_.pop())
for name in files: visit(name)
print("\n".join(bad) or f"layers: {len(files)} files in {len(PARTS) - 1} parts, in order")
sys.exit(bool(bad))
