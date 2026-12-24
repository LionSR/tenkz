"""Networks and circuits as pictures, and pictures as networks and circuits.

    import tenkz
    tenkz.read(circuit)                 a circuit of Stim or Qiskit, a network of quimb: a notebook shows it
    tenkz.read(r"\\tn{ A & B & C }")     a picture in the words of tenkz
    tenkz.read("paper.tex", picture=3)  the third picture of a file: .tex .qasm .stim .json

    net = tenkz.read(...)
    net.tex  net.svg                    its picture
    net.quimb(A=a, B=b)                 a network of quimb
    net.stim()  net.qiskit()            a circuit

It asks the command line of tenkz, tex/tn.lua, so `texlua` has to be there; quimb, Stim and Qiskit only if they
are used.  The networks are described in section 12 of the README."""
import ast, functools, json, math, operator, pathlib, re, subprocess, tempfile

TN = pathlib.Path(__file__).resolve().parent.parent / "tex" / "tn.lua"


class TenkzError(ValueError):
    """what the compiler has to say about a source"""


def _tn(*args):
    out = subprocess.run(["texlua", str(TN), *map(str, args)], capture_output=True, text=True)
    if out.returncode:
        raise TenkzError(out.stderr.strip() or out.stdout.strip())
    return out.stdout


def _convert(kind, text, suffix, *flags):
    """`tn to KIND` for a text"""
    with tempfile.TemporaryDirectory() as folder:
        path = pathlib.Path(folder, "a" + suffix)
        path.write_text(text)
        return _tn("to", kind, path, *flags)


# ------------------------------------------------------------------ numbers
_DO = {ast.Add: operator.add, ast.Sub: operator.sub, ast.Mult: operator.mul, ast.Div: operator.truediv,
       ast.Pow: operator.pow, ast.USub: operator.neg, ast.UAdd: operator.pos}


def angle(text, values):
    """the number that an angle like -pi/4 or theta_1/2 is"""
    def value(e):
        if isinstance(e, ast.Constant) and isinstance(e.value, (int, float)): return e.value
        if isinstance(e, ast.Name) and e.id in values: return values[e.id]
        if isinstance(e, ast.BinOp) and type(e.op) in _DO: return _DO[type(e.op)](value(e.left), value(e.right))
        if isinstance(e, ast.UnaryOp) and type(e.op) in _DO: return _DO[type(e.op)](value(e.operand))
        raise TenkzError(f"the angle {text} needs a value for {ast.unparse(e)}")
    values = {"pi": math.pi} | values
    return value(ast.parse(text, mode="eval").body)


@functools.lru_cache(1)
def gates():
    """the gates that have a name, by their names"""
    return {g["name"]: g for g in json.loads(_tn("gates"))["gates"]}


def matrix(gate, args=()):
    """the matrix of a gate; its first qubit is the first factor"""
    import numpy as np
    words = {w: getattr(np, w) for w in ("cos", "sin", "exp", "diag", "eye", "kron")} | dict(
        r=math.sqrt(.5), t=.5 + .5j, u=.5 - .5j, X=np.array([[0, 1], [1, 0]]), Y=np.array([[0, -1j], [1j, 0]]), Z=np.diag([1, -1]))
    return np.array(eval(gates()[gate]["matrix"], words | dict(zip("abc", args))), complex)   # our own table


def _controlled(u, controls, opens):
    """the matrix  u  if the first qubits are 1 and the next ones are 0"""
    import numpy as np
    size = len(u)
    out = np.eye(size << controls + opens, dtype=complex)
    first = (((1 << controls) - 1) << opens) * size
    out[first:first + size, first:first + size] = u
    return out


# ------------------------------------------------------------------ networks
def _word(label):
    """a label as a name in Python:  A_{1}  is  A_1 ,  \\Lambda^{-1}  is  Lambda_inv"""
    return re.sub(r"[\W_]+", "_", re.sub(r"\^\s*\{\s*-\s*1\s*\}", "_inv", label)).strip("_")


class Network:
    """One network of the format of tenkz, in  .data ."""

    def __init__(self, data):
        self.data = data

    def _write(self, kind):
        return _convert(kind, json.dumps({"format": "tenkz-network", "version": 1, "networks": [self.data]}), ".json")

    tex = property(lambda self: self._write("tex").strip(), doc="the source of a picture")
    svg = property(lambda self: self._write("svg"), doc="an image")
    is_circuit = property(lambda self: "qubits" in self.data)

    def _repr_svg_(self):
        return self.svg

    def __repr__(self):
        return self.tex

    def stim(self):
        import stim
        return stim.Circuit(self._write("stim"))

    def qiskit(self):
        from qiskit import qasm3
        return qasm3.loads(self._write("qasm"))

    def quimb(self, tensors=None, /, **more):
        """The network for quimb.  Give an array for every label, with an axis for each port in the order of
        .data["tensors"][k]["ports"], or a tensor of quimb with the names of the ports as indices.  Labels that are no
        names stand in a dictionary: net.quimb({r"\\Lambda": s}, A=a).  Open ends keep their names; the wires of a
        circuit are  in0 out0 ... , its bits have their names, and the angles that are names need a value."""
        given = {_word(k): x for k, x in ({} if tensors is None else tensors).items()} | more
        return _circuit(self.data, given) if self.is_circuit else _network(self.data, given)


def _array(t, given):
    name = _word(t["label"])
    if name not in given:
        raise TenkzError(f"there is no tensor {name}; its ports are {', '.join(t['ports'])}")
    x = given[name]
    if hasattr(x, "inds"): x = x.transpose(*t["ports"]).data
    if len(x.shape) != len(t["ports"]):
        raise TenkzError(f"{name} has {len(x.shape)} axes for the ports {', '.join(t['ports'])}")
    return x.conj() if t.get("conjugate") else x


def _network(data, given):
    import quimb.tensor as qtn
    index, names = {}, data.get("names", {})
    for k, (a, b) in enumerate(data["wires"]):
        ends = [e for e in (a, b) if e.startswith("!")]
        if len(ends) == 2: raise TenkzError("a wire without a tensor is not translated")
        index[a] = index[b] = _word(names.get(ends[0], ends[0])) if ends else f"w{k}"
    if data.get("loops"): raise TenkzError("a circle without a tensor is not translated")
    return qtn.TensorNetwork([
        qtn.Tensor(_array(t, given), [index[f"{v}.{p}"] for p in t["ports"]], [_word(t["label"])])
        for v, t in enumerate(data["tensors"], 1)])


# ------------------------------------------------------------------ circuits
_BASIS = {"X": ["h"], "Y": ["sdg", "h"], "Z": []}          # from this basis to that of Z, and back
_BACK = {"X": ["h"], "Y": ["h", "s"], "Z": []}


class _Wires:
    """the tensors of a circuit so far, and the index that every qubit has reached"""

    def __init__(self, count):
        self.tensors, self.now, self.count = [], [f"in{q}" for q in range(count)], 0

    def apply(self, u, on, tags=(), bits=()):
        """a matrix on some qubits; the axes in front of it belong to  bits"""
        import quimb.tensor as qtn
        old = [self.now[q] for q in on]
        for q in on:
            self.count += 1
            self.now[q] = f"w{self.count}"
        shape = (2,) * (len(bits) + 2 * len(on))
        self.tensors.append(qtn.Tensor(u.reshape(shape), [*bits, *(self.now[q] for q in on), *old], tags))


def _measure(wires, op, on, bit):
    import numpy as np
    pauli = functools.reduce(np.kron, [matrix(p.lower()) for p in op["pauli"]])
    one = np.eye(len(pauli))
    sign = -1 if op.get("minus") else 1
    wires.apply(np.stack([(one + sign * pauli) / 2, (one - sign * pauli) / 2]), on, ["measure"], [bit])


def _own_matrix(gate, args, given, gates):
    """the matrix of a gate that the circuit defines"""
    n = len(gate["qubits"])
    net = _circuit(gate, given | dict(zip(gate.get("args", ()), args)), gates)
    return net.contract(output_inds=[f"{side}{q}" for side in ("out", "in") for q in range(n)]).data.reshape(2 ** n, -1)


def _gate(wires, op, on, given, own):
    import numpy as np
    name, args = op["gate"], [angle(a, given) for a in op.get("args", ())]
    controls, opens = op.get("controls", 0), op.get("open", 0)
    if name in gates(): u = matrix(name, args)
    elif name in own: u = _own_matrix(own[name], args, given, own)
    elif _word(name) in given: u = np.asarray(given[_word(name)])
    else: raise TenkzError(f"there is no matrix for {name}")
    u = _controlled(u.reshape(2 ** (len(on) - controls - opens), -1), controls, opens)
    bits = [_word(b) for b in op.get("when", ())]
    if bits:                                               # it happens if the sum of the bits is one
        u = np.stack([u if bin(k).count("1") % 2 else np.eye(len(u)) for k in range(2 ** len(bits))])
    wires.apply(u, on, [name], bits)


def _circuit(data, given, own=None):
    import numpy as np, quimb.tensor as qtn
    own = own or {g["name"]: g for g in data.get("gates", ())}
    wires, qubit = _Wires(len(data["qubits"])), {f"!in.{q + 1}": q for q in range(len(data["qubits"]))}
    mate = {b: a for a, b in data["wires"]} | {a: b for a, b in data["wires"]}
    for v, op in enumerate(data["tensors"], 1):
        on = [qubit[mate[f"{v}.in{k}"]] for k in range(1, len(op["ports"]) // 2 + 1)]
        qubit |= {f"{v}.out{k}": q for k, q in enumerate(on, 1)}
        if op["gate"] == "barrier": continue
        if op["gate"] == "noise": raise TenkzError("a circuit with noise is no network of its gates")
        if op["gate"] == "measure": _measure(wires, op, on, _word(op["bit"]))
        elif op["gate"] == "reset":
            q, = on
            if wires.now[q] != f"in{q}": raise TenkzError("a qubit that is prepared again is no network of its gates")
            wires.now[q] = f"s{q}"
            wires.tensors.append(qtn.Tensor(np.array([1, 0], complex), [f"s{q}"], ["reset"]))
            for g in _BACK[op["pauli"]]: wires.apply(matrix(g), on)
        else: _gate(wires, op, on, given, own)
    net = qtn.TensorNetwork(wires.tensors)
    idle = [q for q, i in enumerate(wires.now) if i == f"in{q}"]
    for q in idle: net &= qtn.Tensor(np.eye(2), [f"out{q}", f"in{q}"])
    return net.reindex({i: f"out{q}" for q, i in enumerate(wires.now) if q not in idle})


# ------------------------------------------------------------------ reading
def _of_quimb(tn, label=None):
    """A network of quimb.  The label of a tensor is its first tag, I0 as I_{0}, or what  label(tensor)  says."""
    def formula(name):
        return re.sub(r"^([A-Za-z]+)_?(\d[\d,]*)$", r"\1_{\2}", name) if re.fullmatch(r"\w[\w,]*", name) else r"\cdot"
    tensors = list(getattr(tn, "tensors", None) or [tn])
    ends = {}
    out = []
    for v, t in enumerate(tensors, 1):
        for p, i in enumerate(t.inds, 1): ends.setdefault(i, []).append(f"{v}.p{p}")
        name = label(t) if label else formula(next(iter(t.tags), "T"))
        out.append({"label": name, "ports": [f"p{p}" for p in range(1, len(t.inds) + 1)]})
    wires, names = [], {}
    for i, at in ends.items():
        if len(at) > 2:                                    # an index of several tensors
            out.append({"label": r"\delta", "ports": [f"p{p}" for p in range(1, len(at) + 1)]})
            wires += [[e, f"{len(out)}.p{p}"] for p, e in enumerate(at, 1)]
        elif len(at) == 2: wires.append(at)
        else:
            names[f"!open.{len(names) + 1}"] = formula(i)
            wires.append([at[0], f"!open.{len(names)}"])
    return Network({"tensors": out, "wires": wires, "loops": 0, "names": names})


def read_all(source, kind=None, copies=0):
    """All networks of a file or a text.   kind  is  tex qasm stim json , if the name of the file does not say it;
    copies  is how many more copies stand in place of dots."""
    flags = [f"--copies={copies}"]
    path = pathlib.Path(source) if len(str(source)) < 1000 and "\n" not in str(source) else None
    if path and re.search(r"\.(tex|qasm|stim|json)$", path.name): out = _tn("to", "json", path, *flags)
    else: out = _convert("json", source, "." + (kind or "tex"), *flags)
    return [Network(n) for n in json.loads(out)["networks"]]


def read(source, picture=None, kind=None, copies=0, label=None):
    """One network: from a file, a text, or a circuit or network of another program."""
    home = type(source).__module__.split(".")[0]
    if home == "quimb": return _of_quimb(source, label)
    if home == "stim": source, kind = str(source), "stim"
    elif home == "qiskit":
        from qiskit import qasm3
        source, kind = qasm3.dumps(source), "qasm"
    networks = read_all(source, kind, copies)
    if picture is None and len(networks) != 1:
        raise TenkzError(f"there are {len(networks)} pictures; choose one with  picture=1")
    return networks[(picture or 1) - 1]
