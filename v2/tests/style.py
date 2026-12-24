#!/usr/bin/env python3
"""The compiler stays readable: short lines, short functions, no names from nowhere, and narrow interfaces: what a
module offers is used by another one and says in a comment what it is.

    style.py            check
    style.py --list     the longest functions and lines first"""
import pathlib, re, subprocess, sys, tempfile
TEX = pathlib.Path(__file__).resolve().parent.parent / "tex"
LINE, BODY = 110, 60
GLOBALS = {"require_tenkz"}                       # set on purpose, by tenkz2.lua
KNOWN = GLOBALS | set("""getmetatable rawset ipairs pairs next select type tostring tonumber setmetatable pcall error load loadfile dofile print
  table string math utf8 io os debug arg kpse lfs tex token node status luatexbase""".split())
OPEN = re.compile(r"\b(function|do|then|repeat)\b|\b(end|until)\b|\belseif\b")


def functions(text):
    """(name, first line, number of lines) of every function; do/then/end are balanced by hand."""
    stack, out = [], []
    text = re.sub(r"\[\[.*?\]\]", lambda m: "\n" * m[0].count("\n"), text, flags=re.S)       # long strings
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


def global_names(path):
    """the globals that a file sets on its own, and those that it reads though nobody sets them"""
    code = subprocess.run(["texluac", "-l", "-p", path], capture_output=True, text=True).stdout
    names = lambda op: set(re.findall(op + r"TABUP\s.*_ENV \"(\w+)\"", code))
    return names("SET") - GLOBALS, names("GET") - KNOWN


def offered(text):
    """(name, line, does it have a comment) of everything in the table that a module returns; in a group of
    functions without a line between them the first comment is about all"""
    table = re.search(r"^return (\w+)\s*\Z", text, re.M)
    lines, out = text.split("\n"), []
    for k, line in enumerate(lines):
        m = table and re.match(rf"function {table[1]}[.:](\w+)\(|{table[1]}\.(\w+) = ", line)
        name = m and (m[1] or m[2])
        if name and name != "__index":
            first = k
            while first > 0 and re.match(rf"function {table[1]}[.:].* end$", lines[first - 1]):
                first -= 1
            out.append((name, k + 1, lines[first - 1].startswith("--") or "--" in line))
    return out


def interface_remarks(sources):
    """sources: name of a file -> its text; the tests may look into a module too"""
    for file, text in sources.items():
        first = {}
        for name, line, commented in offered(text) if file.startswith("tenkz2-") else ():
            if first.setdefault(name, line) != line:
                yield f"{file}:{line}  offers {name} , which line {first[name]} offers already"
            if not commented:
                yield f"{file}:{line}  offers {name} without a comment"
            if not any(re.search(rf"[.:]{name}\b", other) for f, other in sources.items() if f != file):
                yield f"{file}:{line}  offers {name} , which nobody else uses"


def missing(sources):
    """what a file takes from a module, itself or another one, though it is not there"""
    names = {file: re.sub(r"tenkz2-|\.lua", "", file) for file in sources if file.startswith("tenkz2-")}
    del names["tenkz2-tex.lua"]                   # which runs only in LuaLaTeX
    ask = "loadfile(arg[1])(arg[1]) for i = 2, #arg do local m = require_tenkz(arg[i]) if type(m) == 'table' then " \
          "for k in pairs(m) do print(arg[i] .. '.' .. tostring(k)) end end end"
    with tempfile.NamedTemporaryFile("w", suffix=".lua") as f:
        f.write(ask)
        f.flush()
        run = subprocess.run(["texlua", f.name, TEX / "tenkz2.lua", "files", *names.values()], capture_output=True, text=True,
                             stdin=subprocess.DEVNULL)
    if run.returncode:
        yield f"the modules do not load: {(run.stderr + run.stdout[-200:]).strip()}"
        return
    there = set(run.stdout.split())
    for file in names:
        text = re.sub(r"--.*", "", sources[file])
        used = re.findall(r"^local (\w+) = require_tenkz '(\w+)'", text, re.M)
        own = re.search(r"^return (\w+)\s*\Z", text, re.M)
        for name, module in used + ([(own[1], names[file])] if own else []):
            for member in sorted(set(re.findall(rf"(?<![\w.']){name}\.(\w+)", text))):
                if f"{module}.{member}" not in there:
                    yield f"{file}: there is no {name}.{member}"


KIND = {"net": "network", "n": "node", "node": "node", "l": "leg", "leg": "leg"}


def unexplained(sources):
    """The records that go through the whole compiler are the network, its nodes and their legs, which are called
    net, n and l everywhere: what two modules know of one is explained in the head of some module."""
    explained, users = set(), {}
    for file, text in sources.items():
        for line in text.split("\n") if file.startswith("tenkz2-") else ():
            code, _, comment = re.sub(r"'[^']*'", "''", line).partition("--")
            explained |= set(re.findall(r"\.(\w+)", line[line.find("--"):] if comment else ""))
            for record, field in re.findall(r"\b(net|n|node|l|leg)\.(\w+)\b(?!\()", code):
                users.setdefault((KIND[record], field), set()).add(file)
    for (record, field), files in sorted(users.items()):
        if len(files) > 1 and field not in explained:
            yield f"nothing explains .{field} of a {record}: {' '.join(sorted(files))}"


long_functions, long_lines, bad = [], [], []
for path in sorted(TEX.rglob("*.lua")):
    text = path.read_text()
    long_functions += [(n, path.name, name, first) for name, first, n in functions(text)]
    long_lines += [(len(l), path.name, k) for k, l in enumerate(text.split("\n"), 1)]
    was_set, from_nowhere = global_names(path)
    bad += [f"{path.name}: sets the global {g}" for g in sorted(was_set)]
    bad += [f"{path.name}: nobody defines {g}" for g in sorted(from_nowhere)]
if "--list" in sys.argv:
    for n, file, name, first in sorted(long_functions, reverse=True)[:40]:
        print(f"{n:4} lines  {file}:{first}  {name}")
bad += [f"{file}:{first}  {name} has {n} lines" for n, file, name, first in long_functions if n > BODY]
bad += [f"{file}:{k}  is {n} wide" for n, file, k in long_lines if n > LINE]
places = [*TEX.rglob("*.lua"), *TEX.glob("*.sty"), *TEX.glob("*.tex"), *pathlib.Path(__file__).parent.glob("*.lua")]
sources = {p.name: p.read_text() for p in places}
bad += [*interface_remarks(sources), *missing(sources), *unexplained(sources)]
if "--list" not in sys.argv:
    print("\n".join(bad))
print(f"style: {len(long_functions)} functions, {len(bad)} remarks")
sys.exit(bool(bad))
