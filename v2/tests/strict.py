#!/usr/bin/env python3
"""Nothing is passed over.  Programs of Stim and OpenQASM, and networks in JSON, with words changed at random: what the
other program reads is read here as it means it, or refused, and what it refuses is refused.  It needs Stim and Qiskit:
tests/strict.py [NUMBER]"""
import collections, copy, itertools, json, multiprocessing, random, re, sys
import kept                                                                # what an operation does
try:
    import numpy as np, stim
    from qiskit import QiskitError, qasm2, qasm3
    from qiskit.circuit import ClassicalRegister, Clbit
    from qiskit.circuit.classical import expr
    from qiskit.quantum_info import Operator
except ImportError as e:
    print(f"strict: not run, {e}")
    sys.exit(77)
import tenkz

def read(text, kind):
    """a network, or nothing if it is refused; a compiler that stumbles has not refused"""
    try: return tenkz.Network(text).tex if isinstance(text, dict) else tenkz.read(text, kind=kind)
    except tenkz.TenkzError as e:
        assert not re.search(r"attempt to|\.lua:\d|bad argument|stack traceback", str(e)), f"stumbles over\n{text}\n{e}"

def changed(rng, words, others):
    """some words with one of them left out, doubled, or replaced"""
    words, k = list(words), rng.randrange(len(words))
    words[k:k + 1] = rng.choice([[], [words[k]] * 2, [rng.choice(others)], [rng.choice(others), words[k]], [words[k], rng.choice(others)]])
    return words

# ---------------------------------------------------------------- Stim
def said(circuit):
    """the noise in order, with the gates that wait for bits from outside, and the detectors with the numbers of their
    measurements"""
    noise, parities, count = [], [], 0
    for op in circuit.flattened():
        gate = stim.gate_data(op.name)
        if op.name in ("DETECTOR", "OBSERVABLE_INCLUDE"):
            parities.append((op.name, op.gate_args_copy(), sorted(count + t.value for t in op.targets_copy())))
        elif gate.is_noisy_gate and op.gate_args_copy():
            noise += [(op.name, op.gate_args_copy(), [str(t) for t in group]) for group in op.target_groups()]
        else: noise += [sorted(map(str, group)) for group in op.target_groups() if any(t.is_sweep_bit_target for t in group)]
        count += op.num_measurements
    return noise, parities

def test_stim(rng, count):
    names = [name for gate in stim.gate_data().values() for name in gate.aliases]
    targets = "0 1 2 3 !0 !2 rec[-1] rec[-2] rec[-7] sweep[0] X1 !Z2 X0*Y1 X0*!Z1*Y2 !X3*X1 * rec[-1]x 1.0 0x1 X Q1 } #".split()
    lines = ["M 0 1"]
    for _ in range(rng.randint(1, 4)):
        gate = stim.gate_data(rng.choice(names))
        if gate.name in ("REPEAT", "TICK"): continue
        args = [rng.choice(["0.01", "0.02"]) for _ in range(gate.num_parens_arguments_range[0])]
        if gate.name == "OBSERVABLE_INCLUDE": args = ["1"]
        if gate.name in ("DETECTOR", "SHIFT_COORDS", "QUBIT_COORDS"): args = ["1", "2.5"]
        on = rng.sample("0123", 2) if not gate.takes_pauli_targets else rng.sample(["X0", "Y1", "Z2", "X3"], 2)
        if gate.name == "MPP" or gate.name.startswith("SPP"): on = [rng.choice(["", "!"]) + "*".join(on)]
        if gate.takes_measurement_record_targets and (not gate.is_unitary or rng.random() < .3): on[0] = rng.choice(["rec[-1]", "sweep[2]"])
        if gate.name in ("DETECTOR", "OBSERVABLE_INCLUDE"): on = ["rec[-1]", "rec[-2]"]
        if gate.name == "SHIFT_COORDS": on = []
        lines.append(rng.choice(gate.aliases) + ("(" + ", ".join(args) + ")" if args else "") + " " + " ".join(on))
        if rng.random() < .3: lines[-1] = " ".join(changed(rng, lines[-1].split(), targets))
    if rng.random() < .2: lines[1:] = [f"REPEAT {rng.randint(1, 3)} {{", *lines[1:], "}"]
    text = "\n".join(lines + ["CX rec[-1] 0 rec[-2] 1", "M 0 1 2 3"])
    try: want = stim.Circuit(text)
    except (ValueError, IndexError): want = None
    net = read(text, "stim")
    if net is None: count["stim refused"] += 1; return
    assert want is not None, f"Stim refuses this\n{text}\n{net}"
    count["stim"] += 1
    out = net.stim()
    assert said(out) == said(want), f"other noise or detectors\n{text}\n{out}"
    out, want = out.without_noise(), want.without_noise()
    assert out.num_measurements == want.num_measurements, f"other measurements\n{text}\n{out}"
    flows = [f for f in want.flow_generators() if want.has_flow(f)]          # for MRX 0 0 Stim gives one that is not there
    assert out.has_all_flows(flows), f"another circuit\n{text}\n{out}"

# ---------------------------------------------------------------- OpenQASM
def value_of(e, bits):
    """a condition of Qiskit, when some bits have these values"""
    if isinstance(e, tuple): return value_of(e[0], bits) == e[1]
    if isinstance(e, Clbit): return bits.get(e, 0)
    if isinstance(e, ClassicalRegister): return sum(bits.get(b, 0) << k for k, b in enumerate(e))
    if isinstance(e, expr.Var): return value_of(e.var, bits)
    if isinstance(e, expr.Value): return e.value
    if isinstance(e, expr.Cast): return value_of(e.operand, bits)
    if isinstance(e, expr.Index): return value_of(e.target, bits) >> value_of(e.index, bits) & 1
    if isinstance(e, expr.Unary):
        x = value_of(e.operand, bits)
        return not x if "NOT" in e.op.name and e.type.kind.__name__ != "Uint" else ~x & (1 << e.type.width) - 1
    a, b = value_of(e.left, bits), value_of(e.right, bits)
    return {"BIT_AND": lambda: a & b, "BIT_OR": lambda: a | b, "BIT_XOR": lambda: a ^ b, "LOGIC_AND": lambda: a and b, "LOGIC_OR": lambda: a or b,
            "EQUAL": lambda: a == b, "NOT_EQUAL": lambda: a != b, "LESS": lambda: a < b, "GREATER": lambda: a > b}[e.op.name]()

def carry_out(circuit, branches, at, bit):
    """what a circuit of Qiskit does to branches  { bits: matrix } , see kept"""
    for step in circuit.data:
        op, on, after = step.operation, [at[q] for q in step.qubits], collections.defaultdict(lambda: 0)
        for bits, s in branches.items():
            value = dict(bits)
            if op.name == "barrier": after[bits] = after[bits] + s
            elif op.name == "if_else":
                block = op.blocks[0] if value_of(op.condition, value) else (*op.blocks, None)[1]
                part = {bits: s} if block is None else carry_out(block, {bits: s}, dict(zip(block.qubits, on)),
                                                                {b: bit[c] for b, c in zip(block.clbits, step.clbits)})
                for key, x in part.items(): after[key] = after[key] + x
            else:
                if op.name in ("measure", "reset"): terms = kept.kraus({"gate": op.name, "pauli": "Z"}, on)
                else: terms = [(kept.on_qubits(Operator(op).data, on[::-1]), None)]
                for k, outcome in terms:
                    new = value | ({bit[step.clbits[0]]: outcome} if op.name == "measure" else {})
                    key = tuple(sorted(new.items(), key=lambda x: str(x[0])))
                    after[key] = after[key] + np.kron(k, k.conj()) @ s
        branches = after
    return branches

STEPS = {3: ["x q[0];", "cx q[0], q[1];", "h q;", "rz(pi/4) q[-1];", "ctrl @ inv @ s q[1], q[2];", "ctrl(2) @ x q[0], q[1], q[2];", "swap q[0:1], q[2];", "rx(tau/8 + .1e1) q[0];",
             "a = measure q[0];", "c = measure q[0:1];", "c[1] = measure q[2];", "measure q[1] -> b;", "bit d = measure q[0];", "reset q[1];",
             "barrier q[0], q[1];", "if (a) x q[1];", "if (b) { h q[0]; z q[1]; }", "if (c[1] == true) y q[0];",
             "/* a // b */ x q[1];", "// x q[0]; /* \n h q[2];", "gate f(t) u, v { rx(t) u; cx u, v; }", "f(0.3) q[0], q[1];", "id q[1];"],
         2: ["x q[0];", "cx q[0], q[1];", "h q;", "u2(0.1, 0.2) q[2];", "ccx q[0], q[1], q[2];", "rz(2^0.5*ln(3)) q[0];", "measure q[0] -> c[0];", "measure q[2] -> a[0];",
             "if (a == 1) x q[1];", "if (a == 0) x q[1];", "if (c == 1) x q[1];", "reset q[1];", "barrier q;", "gate g u { h u; }", "g q[1];"]}
WORDS = "q a b c d e x h 0 1 2 3 7 -1 == != ^ && || ! | & ( ) [ ] { } , ; : 0:1 1:0 -> = @ tau ln(2) ^ ** 2.5 .5e-1 inv ctrl pow(2) true false else if // /* */ + pi bit qubit".split()

def test_qasm(rng, count):
    version = rng.choice([2, 3, 3])
    head = {2: 'OPENQASM 2.0; include "qelib1.inc"; qreg q[3]; creg a[1]; creg b[1]; creg c[2];',
            3: 'OPENQASM 3.0; include "stdgates.inc"; qubit[3] q; bit a; bit b; bit[2] c;'}[version]
    steps = [rng.choice(STEPS[version]) for _ in range(rng.randint(1, 5))]
    if rng.random() < .5:
        k = rng.randrange(len(steps))
        words = re.findall(r"\s*(?:\w+|==|->|/\*|\*/|//|.)", steps[k], re.S)
        steps[k] = "".join(changed(rng, words, [" " + w for w in WORDS]))
    ends = ["if (a == 1) x q[0];", "if (b == 1) x q[1];"] if version == 2 else ["if (a) x q[0];", "if (b) x q[1];", "if (c[0]) x q[2];", "if (c[1]) z q[2];"]
    text = "\n".join(["h q[0]; h q[2];", *steps, *ends])                    # the values of the bits matter
    net = read(head + text, "qasm")
    if net is None: count["qasm refused"] += 1; return
    try: circuit = qasm2.loads(head + text) if version == 2 else qasm3.loads(head + text)
    except Exception as e:
        harmless = "conditions must be|operator '\\^'|leading zero|constant folding|[Uu]ndefined|not defined"       # nothing is lost
        assert re.search(harmless, str(e)) or ";;" in re.sub(r"\s", "", text), f"Qiskit refuses this: {e}\n{text}\n{net}"
        count["Qiskit cannot read"] += 1
        return
    count["qasm"] += 1
    branches = carry_out(circuit, {(): np.eye(4 ** kept.N, dtype=complex)}, {q: k for k, q in enumerate(circuit.qubits)}, {b: b for b in circuit.clbits})
    assert np.allclose(kept.channel(net.data), sum(branches.values())), f"does something else\n{text}\n{net}"

BINDS = {"==": 6, "!=": 6, "&": 5, "^": 4, "|": 3, "&&": 2, "||": 1}       # how strongly in OpenQASM 3

def random_condition(rng, depth):
    """a condition as a text, how strongly it binds, and what it is for the values of the bits"""
    if depth == 0 or rng.random() < .3:
        name, k = rng.choice([("a", 0), ("b", 1), ("c[0]", 2), ("c[-1]", 3), ("c[1]", 3)])
        return (name, 9, lambda v: v[k]) if rng.random() < .85 else ("!" + name, 8, lambda v: 1 - v[k])
    op, (x, p, f), y = rng.choice([*BINDS, "^", "^"]), random_condition(rng, depth - 1), rng.choice(["0", "1", "true", "false"])
    if op in ("==", "!="): q, g = 9, lambda v: y in ("1", "true")
    else: y, q, g = random_condition(rng, depth - 1)
    text = f"{f'({x})' if p < BINDS[op] else x} {op} {f'({y})' if q <= BINDS[op] else y}"
    return text, BINDS[op], {"==": lambda v: f(v) == g(v), "!=": lambda v: f(v) != g(v), "&": lambda v: f(v) & g(v), "&&": lambda v: f(v) & g(v),
                             "|": lambda v: f(v) | g(v), "||": lambda v: f(v) | g(v), "^": lambda v: f(v) ^ g(v)}[op]

def test_condition(rng, count):
    text, _, value = random_condition(rng, 2)
    net = read(f"qubit[4] q; bit a; bit b; bit[2] c; a = measure q[0]; b = measure q[1]; c = measure q[2:3]; if ({text}) x q[0];", "qasm")
    count["conditions" if net else "conditions refused"] += 1
    if net is None: return
    *measured, gate = net.data["tensors"]
    places = [[op["bit"] for op in measured].index(b) for b in gate["when"]]
    for v in itertools.product((0, 1), repeat=4):
        assert sum(v[k] for k in places) % 2 == int(value(v)), f"another condition: {text}\n{net}"

def random_number(rng, depth):
    """an expression of arithmetic"""
    if depth == 0 or rng.random() < .2: return rng.choice("1 2 3 4 6 7 8 0.5 2.0 1e1 .3 pi".split())
    a, b = random_number(rng, depth - 1), random_number(rng, depth - 1)
    return rng.choice([f"({a})", f"-{a}", *[f"{a}{sign}{b}" for sign in "+-*//"], f"({a}+{b})/{b}", f"{a}*({b}/{a})", f"{a} ** {rng.randint(1, 3)}"])

def test_angle(rng, count):
    """An angle is the same number in every language, though a division in version 3 may be one of whole numbers."""
    text, version = random_number(rng, 3), rng.choice([2, 3])
    program = {2: 'OPENQASM 2.0; include "qelib1.inc"; qreg q[1]; rz(%s) q[0];', 3: 'OPENQASM 3.0; include "stdgates.inc"; qubit q; rz(%s) q;'}[version]
    def of_qiskit(program, loads): return float(loads(program).data[0].operation.params[0])
    net = read(program % (text.replace("**", "^") if version == 2 else text), "qasm")
    count["angles" if net else "angles refused"] += 1
    if version == 3 and "**" not in text or version == 2 and "--" not in text:
        try: want = of_qiskit(program % text.replace("**", "^"), {2: qasm2, 3: qasm3}[version].loads)
        except Exception as e:                                               # a division by zero, say
            assert net is None or "divi" in str(e), f"Qiskit refuses {text}: {e}"
            return
        assert net or version == 3 or "--" in text, f"{text} is refused"
        if net is None: return
    elif net is None: return
    else: want = kept.number(text)
    here, drawn = net.data["tensors"][0]["args"][0], tenkz.read(net.tex).data["tensors"][0]["args"][0]
    for what, value in ("read", kept.number(here)), ("drawn", kept.number(drawn)), ("written", of_qiskit(net._write("qasm"), qasm3.loads)):
        assert np.isclose(value, want, rtol=1e-9), f"{text} in version {version} is {want}, but {what} as {value}\n{net}"

# ---------------------------------------------------------------- JSON
SOURCES = [("qasm", "gate f(t) a { rz(t) a; } qubit[2] q; bit c; c = measure q[0]; if (c) x q[1]; f(0.3) q[0]; cx q[0], q[1];"),
           ("stim", "QUBIT_COORDS(1, 2) 0\nMPP !X0*Z1\nX_ERROR(0.1) 1\nDETECTOR(1) rec[-1]"),
           ("tex", r"\tn{ A : left=i & \bar B : up*2={j,k} & W }")]

def places_in(x, path=()):
    """every place in some data, with what is there"""
    yield path, x
    for k, y in x.items() if isinstance(x, dict) else enumerate(x) if isinstance(x, list) else ():
        yield from places_in(y, (*path, k))

def test_json(rng, count):
    """A field that is left out, renamed or of another kind is refused, or the network is the same as before."""
    data = {"format": "tenkz-network", "version": 1, "networks": [tenkz.read(text, kind=kind).data for kind, text in [rng.choice(SOURCES)]]}
    new = copy.deepcopy(data)
    *path, last = rng.choice([p for p, _ in places_in(new) if p])
    at = new
    for k in path: at = at[k]
    how = rng.choice(["rename", "kind", "twice", "without"])
    if how == "rename" and isinstance(at, dict): at[last + "x"] = at.pop(last)
    elif how == "without": at.pop(last)
    elif how == "twice" and isinstance(at, list): at.insert(last, copy.deepcopy(at[last]))
    else: at[last] = rng.choice([None, 3, "y", [], ["y"], [3], {"y": 1}, True, [None]])
    net = read(json.dumps(new), "json")
    count["json" if net else "json refused"] += 1
    assert not (net and how == "rename" and isinstance(at, dict)), f"{last}x is passed over\n{json.dumps(new)}"
    if net: read(net.data, "tex")

def test_text(rng, count):
    """A text of JSON is what Python says it is."""
    label = "".join(rng.choice(["a", "\u00e9", "\u4e2d", "\U0001d6fc", "\U0001f600", '"', "/", "\\alpha ", "\u20ac"]) for _ in range(4))
    for ascii in (True, False):
        text = json.dumps({"format": "tenkz-network", "version": 1, "networks": [
            {"tensors": [{"label": label, "ports": ["left"]}], "wires": [["1.left", "!left.1"]]}]}, ensure_ascii=ascii)
        assert read(text, "json").data["tensors"][0]["label"] == label, f"another text: {label}"
        k = rng.randrange(len(text))
        text = text[:k] + rng.choice(["", "\\", '"', ",", "null", "\\ud835", "0x1", "[", "}"]) + text[k + 1:]
        try: json.loads(text)
        except ValueError: assert read(text, "json") is None, f"this is no JSON\n{text}"
        else: read(text, "json")
        count["text"] += 1

if __name__ == "__main__":
    tests = {test_stim: 1.5, test_qasm: 2, test_condition: 1, test_angle: 2, test_json: 1, test_text: .5}
    sys.exit(kept.main("strict", [], tests, ("stim", "qasm", "conditions", "angles")))
