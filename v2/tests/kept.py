#!/usr/bin/env python3
"""Nothing is left out.  Random circuits with all that an operation can say, and some networks, are written in every
language and read again: they do the same as before, or they are refused.  What a circuit does says a simulation here,
which knows the format and nothing else of tenkz.  It needs quimb and Qiskit:  tests/kept.py [NUMBER]"""
import collections, itertools, math, multiprocessing, pathlib, random, re, sys
sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent.parent / "python"))
try:
    import numpy as np, qiskit, quimb.tensor as qtn
    from qiskit import qasm2, qasm3
    from qiskit.quantum_info import Operator
except ImportError as e:
    print(f"kept: not run, {e}")
    sys.exit(77)
import tenkz

N = 3                                                                      # qubits
PAULI = {"I": np.eye(2), "X": np.array([[0, 1], [1, 0]]), "Y": np.array([[0, -1j], [1j, 0]]), "Z": np.diag([1, -1])}
ANGLES = "pi pi/2 -pi/2 2*pi 3*pi 5*pi/2 pi/4 0.3 1/2*pi 1e-1 2**(-1) sin(0.3) -(pi/3)".split()

def words(text): return [w.replace("~", " ") for w in text.split()]

# ---------------------------------------------------------------- what a circuit does
def number(a): return eval(a, vars(math).copy())

def on_qubits(u, on):
    """a matrix on some qubits as one on all"""
    k = len(on)
    out = np.tensordot(u.reshape((2,) * 2 * k), np.eye(2 ** N).reshape((2,) * 2 * N), (range(k, 2 * k), on))
    return np.moveaxis(out, range(k), on).reshape(2 ** N, 2 ** N)

def product(paulis, on):
    u = np.eye(1)
    for p in paulis: u = np.kron(u, PAULI[p])
    return on_qubits(u, on)

def controlled(u, controls, opens):
    """the matrix  u  on the last qubits if the first are 1 and those behind them 0"""
    for sign in [0] * opens + [1] * controls:
        off, on = np.diag([sign, 1 - sign]), np.diag([1 - sign, sign])
        u = np.kron(off, np.eye(len(u))) + np.kron(on, u)
    return u

def kraus(op, on):
    """the operators of an operation, each with the outcome that it means, if it has any"""
    gate, args = op["gate"], [number(a) for a in op.get("args", ())]
    if gate == "measure":
        p, sign = product(op["pauli"], on), -1 if op.get("minus") else 1
        yes, no = [(np.eye(2 ** N) + s * sign * p) / 2 for s in (1, -1)]
        err = args[0] if args else 0
        return [(math.sqrt(1 - err) * yes, 0), (math.sqrt(err) * no, 0), (math.sqrt(1 - err) * no, 1), (math.sqrt(err) * yes, 1)]
    if gate == "reset":
        p, flip = PAULI[op["pauli"]], PAULI["X" if op["pauli"] == "Z" else "Z"]
        return [(on_qubits(k, on), None) for k in ((np.eye(2) + p) / 2, flip @ (np.eye(2) - p) / 2)]
    if gate == "noise":
        kind, p = op["kind"], args[0]
        if kind == "HERALDED_ERASE": return [(math.sqrt(1 - p) * np.eye(2 ** N), 0)] + [(math.sqrt(p / 4) * product(w, on), 1) for w in "IXYZ"]
        if kind == "DEPOLARIZE1": terms = [("X", p / 3), ("Y", p / 3), ("Z", p / 3)]
        else: terms = [(kind[2:] if kind[:2] == "E " else kind[0], p)]
        return [(math.sqrt(1 - p) * np.eye(2 ** N), None)] + [(math.sqrt(q) * product(w, on), None) for w, q in terms]
    return [(on_qubits(controlled(tenkz.matrix(gate, args), op.get("controls", 0), op.get("open", 0)), on), None)]

def operations(data, own=None):
    """the operations of a circuit in the format, each with its qubits; its own gates are what they are made of"""
    own = own or {g["name"]: g for g in data.get("gates", ())}
    mate = {a: b for w in data["wires"] for a, b in (w, w[::-1])}
    qubits = [int(name) if name.isdigit() else q for q, name in enumerate(data["qubits"])]      # Stim knows only those in use
    at = {f"!in.{k}": q for k, q in enumerate(qubits, 1)}
    for v, op in enumerate(data["tensors"], 1):
        on = [at[mate[f"{v}.in{k + 1}"]] for k in range(len(op["ports"]) // 2)]
        at |= {f"{v}.out{k + 1}": q for k, q in enumerate(on)}
        if op["gate"] in own:
            assert not op.keys() & {"controls", "open"}, "this simulation knows no controls of such a gate"
            value = dict(zip(own[op["gate"]].get("args", ()), op.get("args", ())))
            for inner, where in operations(own[op["gate"]], own):
                args = [re.sub(r"[a-z]\w*", lambda m: f"({value.get(m[0], m[0])})", a) for a in inner.get("args", ())]
                yield inner | {"args": args} | {k: x for k, x in op.items() if k == "when"}, [on[q] for q in where]
        elif op["gate"] in tenkz.gates() or op["gate"] in ("measure", "reset", "noise"): yield op, on
        else: assert op["gate"] == "barrier", f"nobody knows the gate {op['gate']}"

def channel(data):
    """what a circuit does to a state, summed over all outcomes"""
    assert "qubits" in data, "this is no circuit"
    branches = {(): np.eye(4 ** N, dtype=complex)}                         # by the values of the bits
    for op, on in operations(data):
        after = collections.defaultdict(lambda: 0)
        terms = [(np.kron(k, k.conj()), outcome) for k, outcome in kraus(op, on)]
        for bits, s in branches.items():
            value = dict(bits)
            if "when" in op and sum(value.get(b, 0) for b in op["when"]) % 2 == 0:
                after[bits] = after[bits] + s
                continue
            for k, outcome in terms:
                new = value | ({op["bit"]: outcome} if "bit" in op else {})
                after[tuple(sorted(new.items()))] = after[tuple(sorted(new.items()))] + k @ s
        branches = after
    return sum(branches.values())

def channel_of_quimb(net):
    tn = net.quimb()
    inds = [f"{side}{q}" for side in ("out", "in") for q in range(N)]
    lost = [i for i in inds if i not in tn.ind_map]                        # what was there before a reset
    for i in lost: tn &= qtn.Tensor(np.eye(2), [f"_{i}", i])
    outcomes = [i for i in tn.ind_map if i not in inds and (i[0] != "_" or i[:2] == "_m" or i[1:] in lost)]
    measured = {i for t in tn.select_tensors("measure") for i in t.inds} if "measure" in tn.tag_map else set()
    given = [i for i in outcomes if i[0] != "_" and i not in measured]      # bits from outside, all 0 here
    tn, outcomes = tn.isel(dict.fromkeys(given, 0)), [i for i in outcomes if i not in given]
    k = tn.contract(output_inds=outcomes + inds).data.reshape(-1, 2 ** N, 2 ** N)
    return sum(np.kron(x, x.conj()) for x in k)

# ---------------------------------------------------------------- random circuits
def network(ops, qubits=N, names=None):
    """operations  { ..., 'on': qubits }  in the format"""
    tensors, wires, last = [], [], [f"!in.{q + 1}" for q in range(qubits)]
    for v, op in enumerate(ops, 1):
        for k, q in enumerate(op["on"], 1):
            wires.append([last[q], f"{v}.in{k}"])
            last[q] = f"{v}.out{k}"
        tensors.append({key: x for key, x in op.items() if key != "on"} |
                       {"ports": [f"{side}{k}" for k in range(1, len(op["on"]) + 1) for side in ("in", "out")]})
    wires += [[e, f"!out.{q + 1}"] for q, e in enumerate(last)]
    names = names or [f"q_{q}" for q in range(qubits)]
    return tenkz.Network({"tensors": tensors, "wires": wires, "loops": 0, "qubits": names})

QUBITS = words(r"a q_1 q_2 a,b x:y - none \psi_{in} \text{two~words} (k) 1..3 x=y")
BITS = words(r"in0 out1 _m0 a m_1 m_2 a,b x:y a+b none - c^2 \text{two~words} (k)")

def random_circuit(rng, stim_only):
    gates = [g for g in tenkz.gates().values() if not stim_only or "stim" in g or g["name"] in ("rx", "ry", "rz", "p")]
    ops, bits = [], []
    called = rng.sample(BITS, 3)
    def bit(): return rng.choice(called)
    def add(op, size):
        op["on"] = rng.sample(range(N), size)
        if rng.random() < .3: op["when"] = rng.sample(called, rng.randint(1, 3))           # some are given from outside
        ops.append(op)
        if "bit" in op: bits.append(op["bit"])
    for _ in range(rng.randint(1, 5)):
        pick = rng.random()
        if pick < .55:
            g = rng.choice(gates)
            op, free = {"gate": g["name"]}, N - g["qubits"]
            if g["args"]: op["args"] = [rng.choice(ANGLES[:4] if stim_only else ANGLES) for _ in range(g["args"])]
            if rng.random() < .4: op["controls"] = rng.randint(0, min(1, free) if stim_only else free)
            if rng.random() < .1: op["open"] = rng.randint(0, free - op.get("controls", 0))
            op = {k: x for k, x in op.items() if x != 0}
            add(op, g["qubits"] + op.get("controls", 0) + op.get("open", 0))
        elif pick < .8:
            size = rng.choice([1, 1, 1, 2, 3])
            op = {"gate": "measure", "pauli": "".join(rng.choice("XYZ") for _ in range(size)), "bit": bit()}
            if rng.random() < .2: op["minus"] = True
            if rng.random() < .15: op["args"] = ["0.1"]
            add(op, size)
        elif pick < .9: add({"gate": "reset", "pauli": rng.choice("XYZ")}, 1)
        elif pick < .95:
            kind = rng.choice(["X_ERROR", "DEPOLARIZE1", "E XZ", "HERALDED_ERASE"])
            heralds = {"bit": bit()} if kind == "HERALDED_ERASE" else {}
            add({"gate": "noise", "kind": kind, "args": ["0.2"]} | heralds, 2 if kind == "E XZ" else 1)
        else: ops.append({"gate": "barrier", "on": []})
    for k, b in enumerate(sorted(set(bits))): ops.append({"gate": "x", "on": [k], "when": [b]})       # its value matters
    return network(ops, names=rng.sample(QUBITS, N))

KINDS = ("tex", "qasm", "stim", "quimb")

def test_circuit(rng, count):
    net = random_circuit(rng, rng.random() < .5)
    want = channel(net.data)
    for kind in KINDS:
        try:
            if kind == "quimb": got = channel_of_quimb(net)
            else:
                text = net._write(kind)
                again = tenkz.read(text, kind=kind).data
                got = channel(again)
                if kind == "tex":                                              # a wire that begins with a state shows no name
                    first = {q: op["gate"] for op, on in reversed(list(operations(net.data))) for q in on}
                    lost = [n for q, n in enumerate(net.data["qubits"]) if first.get(q) != "reset" and n != again["qubits"][q]]
                    assert not lost, f"these names are lost: {lost}"
        except AssertionError as e: raise AssertionError(f"{kind}: {e}\n{net.data['tensors']}\n{text}")
        except tenkz.TenkzError as e:
            count[f"{kind} refused"] += 1
            assert any(word in str(e) for word in REASONS), f"{kind}: {e}\n{net}"
            continue
        count[kind] += 1
        assert np.allclose(got, want), f"{kind} does something else\n{net.data['tensors']}\n{text if kind != 'quimb' else net}"

# Why something may be refused; anything else is an error
REASONS = ["only Clifford", "Stim has only one control", "in Stim a bit controls only", "OpenQASM has no noise", "no measurement that errs",
           "OpenQASM has no name for", "in a picture", "measurement that errs", "prepared again", "with noise", "waits for a bit", "is written while",
           "two things are called"]

# ---------------------------------------------------------------- gates with a control
def test_controlled(rng, count):
    """A factor in front of a gate is seen by its control: every way to write  ctrl @ g  has the same one."""
    for g in tenkz.gates().values():
        for angle in ("0.3", "pi", "-pi/2", "2*pi", "3*pi")[:5 if g["args"] == 1 else 1]:
            size = g["qubits"] + 1
            args = [angle] * g["args"]
            net = network([{"gate": g["name"], "controls": 1, "on": list(range(size))} | ({"args": args} if args else {})], size)
            want = controlled(tenkz.matrix(g["name"], [number(a) for a in args]), 1, 0)
            order = np.arange(2 ** size).reshape((2,) * size).transpose().ravel()                      # Qiskit counts from the right
            for kind in ("qasm", "stim"):
                try: circuit = net.qiskit() if kind == "qasm" else tenkz.read(net._write("stim"), kind="stim").qiskit()
                except tenkz.TenkzError as e:
                    assert any(word in str(e) for word in REASONS), f"{kind}: {e}"
                    count[f"{kind} refused"] += 1
                    continue
                got = Operator(circuit).data
                got = np.kron(np.eye(2 ** size // len(got)), got)[np.ix_(order, order)]
                assert Operator(got).equiv(Operator(want)), f"{kind}: a controlled {g['name']} {angle} is another gate"
                count[kind] += 1

# ---------------------------------------------------------------- what is refused
HEAD = "qubit[3] q; bit a; bit b; bit[2] c; a = measure q[0]; b = measure q[1]; "
SAME = [                                                                   # two programs that do the same
    ("qasm", HEAD + "if (a ^ b) { x q[2]; }", HEAD + "if (a) x q[2]; if (b == 1) x q[2];"),
    ("qasm", HEAD + "a = measure q[2]; if (a) x q[0];", "qubit[3] q; bit[3] c; c = measure q; if (c[2]) x q[0];"),
    ("qasm", HEAD + "if (b) { a = measure q[2]; } if (a) x q[0];",
     "qubit[3] q; bit[3] c; c[0] = measure q[0]; c[1] = measure q[1]; if (c[1]) c[0] = measure q[2]; if (c[0]) x q[0];"),
    ("qasm", "OPENQASM 2.0; qreg q[3]; rz(1/2*pi) q[0];", "qubit[3] q; rz(1.0/2*pi) q[0];"),
    ("qasm", "gate f(t) a { rz(t/2) a; } qubit[3] q; f(3) q[0];", "qubit[3] q; rz(1.5) q[0];"),
    ("tex", r"\gates[wires={a,b,c}]{ \meter(a) \meter(b); X(c) }", r"\gates[wires={a,b,c}]{ \meter(a); \meter(b); X(c) }"),
    ("tex", r"\gates[wires={a,b,c}]{ H(a); |0\rangle(a) |1\rangle(b); X(c) }", r"\gates[wires={a,b,c}]{ |0\rangle(a); |1\rangle(b); X(c) }"),
    ("tex", r"\gates[wires={a,b,c}]{ \bullet(a) \circ(b); X(c) }", r"\gates[wires={a,b,c}]{ \circ(b) Z(a); X(c) }"),
    ("tex", r"\gates[wires={a,b,c}]{ \meter(b); \bullet(a) \bullet(b); X(c) }", r"\gates[wires={a,b,c}]{ \meter(b); \bullet(b) Z(a); X(c) }"),
    # a bit is read before it is written over, however its name is written
    ("tex", r"\gates[wires={a,b,c}, bits={c_{1}}]{ X(a); X^{c_1}(a); {\meter : bit=c_1}(b); X(c) }",
     r"\gates[wires={a,b,c}]{ X(a); {\meter : bit=c_1}(b); X(c) }"),
    ("tex", r"\gates[wires={a,b,c}]{ {\meter : bit=c_1}(a); X(b); X(b); X^{c_1}(b); {\meter : bit=c_{1}}(c) }",
     r"\gates[wires={a,b,c}]{ {\meter : bit=c}(a); X^{c}(b); {\meter : bit=d}(c) }"),
    ("tex", r"\gates[wires={a,b,c}]{ R_z(\frac12\pi)(a); X(b); X(c) }", r"\gates[wires={a,b,c}]{ S(a); X(b); X(c) }"),
    ("tex", r"\gates[wires={a,b,c}]{ R_x(2^{-1})(a); X(b); X(c) }", r"\gates[wires={a,b,c}]{ R_x(.5)(a); X(b); X(c) }"),
]
REFUSED = [
    ("qasm", HEAD + "if (a) { if (b) { x q[2]; } }", "inside of another"),
    ("qasm", 'qubit q; bit c = "1"; if (c) x q;', "from the beginning"),
    ("qasm", "qubit[2] q; bit c; c = measure q;", "2 qubits are measured into 1 bits"),
    ("qasm", "qubit q; rz(1/2*pi) q;", "with whole numbers"),
    ("qasm", "qubit[2] q; cx q[0], q[0];", "two times the same"),
    ("tex", r"\circuit{ & H : in=none & X & }", "no circuit"),
    ("tex", r"\gates{ \bullet(a) \meter(b) }", "no circuit"),
    ("tex", r"\gates{ \meter(a) H(b) }", "no circuit"),
    ("tex", r"\gates{ \circ(a) \circ(b) }", "no circuit"),
    ("tex", r"\gates{ \meter(a); \meter(b); \bullet(a) \bullet(b) X(c) }", "no circuit"),
    ("tex", r"\gates{ H(a); \bullet(a) |0\rangle(b) }", "no circuit"),
    ("tex", r"\gates{ {H : noise=.1}(a) }", "no circuit"),
    ("tex", r"\gates{ U(a) }", "nothing says what the gate"),
    ("tex", r"\gates{ R_z(\phi^\dagger)(a) }", "no circuit"),
]

def test_same(rng, count):
    for kind, one, other in SAME:
        got, want = (channel(tenkz.read(x, kind=kind).data) for x in (one, other))
        assert np.allclose(got, want), f"these do not do the same:\n{one}\n{other}"
        again = tenkz.read(tenkz.read(one, kind=kind)._write("qasm"), kind="qasm")
        assert np.allclose(channel(again.data), want), f"this is another circuit in OpenQASM:\n{one}\n{again}"
    for kind, text, why in REFUSED:
        try: out = tenkz.read(text, kind=kind)._write("qasm")
        except tenkz.TenkzError as e: assert why in str(e), f"{text} is refused, but not since it is {why}: {e}"
        else: assert False, f"{text} should be refused, but is\n{out}"

# ---------------------------------------------------------------- the names of OpenQASM
def test_library(rng, count):
    """Every gate of the two libraries, also turned back and with a control, is what Qiskit says, with its phase."""
    files = pathlib.Path(qiskit.__file__).parent / "qasm" / "libs"
    for version, file in ((2, "qelib1.inc"), (3, "stdgates.inc")):
        for name, args, on in re.findall(r"^\s*gate\s+(\w+)\s*(?:\(([^)]*)\))?([^{]*)", (files / file).read_text(), re.M):
            if name == "u0": continue                                      # a pause
            args = "(" + ", ".join("0.3 0.5 0.7 0.9".split()[:args.count(",") + 1]) + ")" if args else ""
            for before in ("",) if version == 2 else ("", "inv @ ", "ctrl @ ", "negctrl @ inv @ "):
                n = len(on.split(",")) + before.count("ctrl")
                text = f"OPENQASM {version}.0; include \"{file}\"; " + ("qreg q[%d]; " if version == 2 else "qubit[%d] q; ") % n
                text += f"{before}{name}{args} {', '.join(f'q[{k}]' for k in range(n))};"
                legacy = {"custom_instructions": qasm2.LEGACY_CUSTOM_INSTRUCTIONS}
                want = Operator(qasm2.loads(text, **legacy) if version == 2 else qasm3.loads(text)).data
                net = tenkz.read(text, kind="qasm")
                got = net.quimb().contract(output_inds=[f"{side}{k}" for side in ("out", "in") for k in reversed(range(n))]).data
                assert np.allclose(got.reshape(2 ** n, -1), want), f"another gate: {text}"
                try: again = net._write("qasm")
                except tenkz.TenkzError as e:
                    assert "with controls" in str(e), f"{text}: {e}"
                    continue
                assert "@ U" not in again, f"OpenQASM and Qiskit read this in two ways:\n{again}"
                assert Operator(net.qiskit()).equiv(want), f"another gate in OpenQASM: {text}\n{again}"

# ---------------------------------------------------------------- angles with names
def test_angle(rng, count):
    """An angle is the same number in a picture, in the format and in OpenQASM, where Qiskit reads it."""
    value = dict(theta=.3, theta_prime=.5, theta_1=.7, t=1.1, tau=1.3, q=1.7, angle=1.9, hat_n=2.1)
    for text, want in ((r"\theta", .3), (r"\theta'", .5), (r"\frac12\theta_1", .35), (r"\theta t/2", .165), (r"\tau", 1.3), ("q-t", .6),
                       (r"\hat n\pi", 2.1 * math.pi), (r"2\left(\theta+t\right)", 2.8), (r"\mathrm{angle}/3", 1.9 / 3), (r"-3\cdot2\theta", -1.8)):
        net = tenkz.read(rf"\gates{{ P({text})(a) }}")
        for n in (net, tenkz.read(net.tex)):
            assert abs(np.angle(n.quimb(**value).contract(output_inds=["out0", "in0"]).data[1, 1] * np.exp(-1j * want))) < 1e-9, f"{text} is another number"
        c = net.qiskit()
        c = c.assign_parameters({p: value[p.name.rstrip("_")] for p in c.parameters})
        assert abs(np.angle(Operator(c).data[1, 1] * np.exp(-1j * want))) < 1e-9, f"{text} is another number in OpenQASM"
        assert not set(net._write("qasm").split()) & {"**"}
    for text, want in ((r"\theta^2", .09), (r"\sin\theta", math.sin(.3)), (r"\sqrt{2}\pi", math.sqrt(2) * math.pi), (r"e^{-\theta}", math.exp(-.3)),
                       (r"4^\frac12", 2), (r"1/\frac12", 2), (r"\sin\theta\cos\theta", math.sin(.3) * math.cos(.3)), (r"2(-3)", -6), (r"\sin(2\theta)/2", math.sin(.6) / 2)):
        net = tenkz.read(rf"\gates{{ P({text})(a) }}")
        for n in (net, tenkz.read(net.tex)):
            got = n.quimb(theta=.3).contract(output_inds=["out0", "in0"]).data[1, 1]
            assert abs(np.angle(got * np.exp(-1j * want))) < 1e-9, f"{text} is another number"
    for text in (r"\sin 2\theta", r"\sin\theta/2", r"\sin\theta^2", "1e-3", r"\theta+", r"\oint\theta"):
        try: tenkz.read(rf"\gates{{ P({text})(a) }}").qiskit()
        except tenkz.TenkzError as e: assert text in str(e), e
        else: assert False, f"{text} was not refused"

# ---------------------------------------------------------------- networks
SIDES = "up down left right upleft downright".split()
LABELS = words(r"A B red \Gamma_1 A' - + | = > a:b A,B 1 none \cap \cdots \mathrm{MPO} \text{two~words,~both} \alpha(x:y) A\at~B {a}{b:c}")
NAMES = words(r"i j_1 none a:b i,j > <k /l @x - i' \text{two~words} \alpha\beta")

def facts(data, sides):
    """what a network is, without the order of its wires and, if they are no sides, the names of its ports"""
    names = data.get("names", {})
    def end(e):
        if e[0] == "!": return "!" + names.get(e, "")
        return e if sides else e.split(".")[0]
    return (data["loops"], [(re.sub(r"[{} ]", "", t["label"]), t.get("conjugate", False)) for t in data["tensors"]],
            sorted(sorted(map(end, w)) for w in data["wires"]))

def test_network(rng, count):
    size, sides = rng.randint(0, 4), rng.random() < .5                       # all ports are sides, or none
    tensors = [{"label": rng.choice(LABELS), "conjugate": False, "ports": []} for _ in range(size)]
    for t in tensors: t["conjugate"] = t["label"] in ("A", "B", r"\Gamma_1") and rng.random() < .5
    wires, names, opened = [], {}, itertools.count(1)
    def port():
        v = rng.randrange(size)
        ports = tensors[v]["ports"]
        if sides:
            side = rng.choice([s for s in SIDES if s in SIDES[:4] or s not in ports])     # a corner has one leg
            k = 1 + sum(p.rstrip("0123456789") == side for p in ports)
            ports.append(side + (str(k) if k > 1 else ""))
        else: ports.append(f"p{len(ports) + 1}")
        return f"{v + 1}.{ports[-1]}"
    def end():
        e = f"!open.{next(opened)}"
        if rng.random() < .6: names[e] = rng.choice(NAMES)
        return e
    for _ in range(rng.randint(0, 6)):
        kind = rng.random()
        if size and kind < .5: wires.append([port(), port()])
        elif size and kind < .8: wires.append([port(), end()])
        else: wires.append([end(), end()])
    net = tenkz.Network({"tensors": tensors, "wires": wires, "loops": rng.choice([0, 0, 1, 2]), "names": names})
    if not (tensors or wires or net.data["loops"]): return
    count["networks"] += 1
    drawn = tenkz.read(net.tex)
    before, after = facts(net.data, sides), facts(drawn.data, sides)
    assert before == after, f"another network\n{before}\n{after}\n{net}"

def test_names(rng, count):
    """Two labels never become one name without a word."""
    a, b = np.array([[1., 2], [3, 4]]), np.array([[0., 1], [1, 0]])
    net = tenkz.read(r"\tn{ A : mat, left=i & A' : mat, right=j }")
    assert np.allclose(net.quimb(A=a, A_prime=b).contract(output_inds=["i", "j"]).data, a @ b)
    net = tenkz.read(r"\tn{ A_+ : mat, left=i & A_- : mat, right=j }")
    assert np.allclose(net.quimb({"A_+": a, "A_-": b}).contract(output_inds=["i", "j"]).data, a @ b)
    for picture, given, why in ((r"\tn{ A_+ : mat & A_- : mat }", {"A": a}, "the same name"),
                                (r"\tn{ A : mat, left=i, right=i }", {"A": a}, "two open ends have the same name")):
        try: tenkz.read(picture).quimb(**given)
        except tenkz.TenkzError as e: assert why in str(e), e
        else: assert False, f"{picture} was not refused"

IDENTIFIERS = words("""a a1 a_1 a_2 a12 a_12 a_1_2 a_ a__1 _a a_prime_1 a_1_prime q q1 q2 q_1 c c1 c_0 c_1 m_1 alpha alpha1 alpha_1 hat hat_a
    hat_a_1 lambda sin_1 exp_a e e_1 pi_1 pi2 xx rzz_1 iswap sxx arg1 arg2 arg1_ in0 out1 is not frac mathrm A B Alpha X Y H S R_z R_x P Q1""")
NEW = words("tau euler input let bit box inv ctrl end out in const def for switch int")      # names in version 2, but not in 3

def test_identifiers(rng, count):
    """The names of a program say nothing about what it does: two of them stay two, and none is taken for something else."""
    version, many = rng.choice([2, 3]), rng.choice([2, 2, 11])
    used = [w for w in IDENTIFIERS + NEW if version == 3 and w not in NEW or version == 2 and w[0].islower()]
    gate, other, wire, reg, one, two, *args = rng.sample(used, 6 + many)
    x, y = (one, two) if version == 3 else ("0.3", "0.7")
    inputs = f"input float[64] {one}; input float[64] {two};" if version == 3 else ""
    more = "".join(f" p({a}) {wire};" for a in args[2:])
    rest = "".join(f", {k / 10}" for k in range(len(args) - 2))
    text = f"""OPENQASM {version}.0; include "{'qelib1.inc' if version == 2 else 'stdgates.inc'}"; {inputs}
gate {gate}({", ".join(args)}) {wire} {{ rx({args[0]}) {wire}; ry({args[1]}*2) {wire};{more} }}
gate {other} {wire} {{ {gate}(1, 2{rest}) {wire}; }}
{"qubit[2] " + reg if version == 3 else f"qreg {reg}[2]"};
p({x}) {reg}[0]; p({y}) {reg}[1]; {gate}({x}, {y}{rest}) {reg}[0]; cx {reg}[0], {reg}[1]; {other} {reg}[0]; ry({x}-2*{y}) {reg}[1];"""
    circuit = qiskit.QuantumCircuit(2)
    def own(a, b): circuit.rx(a, 0); circuit.ry(2 * b, 0); circuit.p(sum(k / 10 for k in range(len(args) - 2)), 0)
    circuit.p(.3, 0); circuit.p(.7, 1); own(.3, .7); circuit.cx(0, 1); own(1, 2); circuit.ry(.3 - 1.4, 1)
    want = Operator(circuit).data
    net = tenkz.read(text, kind="qasm")
    def unitary(net, value): return net.quimb(value).contract(output_inds=[f"{s}{k}" for s in ("out", "in") for k in (1, 0)]).data.reshape(4, 4)
    assert np.allclose(unitary(net, {one: .3, two: .7}), want), f"quimb: another circuit\n{text}"
    again = net.qiskit()
    values = {p: {one: .3, two: .7}[p.name if p.name in (one, two) else p.name.rstrip("_")] for p in again.parameters}
    assert np.allclose(Operator(again.assign_parameters(values)).data, want), f"OpenQASM: another circuit\n{text}\n{net._write('qasm')}"
    count["programs"] += 1
    try: drawn = tenkz.read(net._write("tex"))
    except tenkz.TenkzError as e:
        assert "it needs another name" in str(e), f"{e}\n{text}"
        count["programs refused"] += 1
        return
    first, second, *_ = [a for t in drawn.data["tensors"] for a in t.get("args", ())]
    drawn.data["gates"] = net.data["gates"]                                 # a picture does not say what they do
    assert np.allclose(unitary(drawn, {first: .3, second: .7}), want), f"a picture: another circuit\n{text}\n{drawn}"

def run(job):
    test, seed = job
    count = collections.Counter()
    try: test(random.Random(seed), count)
    except Exception as e: return count, test.__name__, f"{test.__name__} {seed}: {type(e).__name__} {e}"
    return count, None, None

def main(title, once, tests, kinds):
    """run some tests once and each of the others some times; not too much of the  kinds  may be refused"""
    many, wrong, count = int(sys.argv[1]) if len(sys.argv) > 1 else 60, {}, collections.Counter()
    jobs = [(test, 0) for test in once] + [(test, seed) for test, share in tests.items() for seed in range(int(share * many))]
    with multiprocessing.Pool() as pool:
        for counted, name, message in pool.imap(run, jobs):
            count += counted
            if name: wrong.setdefault(name, []).append(message)
    few = [kind for kind in kinds if 5 * count[kind] < count[kind] + count[kind + " refused"]]
    if few: wrong["refused"] = [f"too many are refused in {' '.join(few)}"]
    for messages in wrong.values(): print(*sorted(messages, key=len)[:3], sep="\n")     # the shortest of each kind
    print(f"{title}:", ", ".join(f"{n} {what}" for what, n in sorted(count.items())) + f", {sum(map(len, wrong.values()))} wrong")
    return bool(wrong)

if __name__ == "__main__":
    once = [test_controlled, test_library, test_same, test_angle, test_names]
    sys.exit(main("kept", once, {test_circuit: 1, test_network: .5, test_identifiers: .5}, KINDS + ("programs",)))
