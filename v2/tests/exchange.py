#!/usr/bin/env python3
"""Circuits go through tenkz and come back: OpenQASM is compared by Qiskit, Stim by Stim, networks by quimb.
Random circuits are read, drawn, read off the picture and written again, and must do the same as before.
It needs a Python that has these programs:  tests/exchange.py [NUMBER]"""
import multiprocessing, pathlib, random, re, sys
sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent.parent / "python"))
try:
    import numpy as np, quimb.tensor as qtn, stim
    from qiskit import QiskitError, QuantumCircuit
    from qiskit.quantum_info import Operator
except ImportError as e:
    print(f"exchange: not run, {e}")
    sys.exit(77)
import tenkz

def ways(source):
    """a circuit read from its text, and read off its picture"""
    direct = tenkz.read(source)
    return direct, tenkz.read(direct.tex)

# ---------------------------------------------------------------- the table of gates
def test_table(rng):
    for g in tenkz.gates().values():
        u = tenkz.matrix(g["name"], [.3, .5, .7][:g["args"]])
        if "stim" in g:
            order = [0, 2, 1, 3] if g["qubits"] == 2 else [0, 1]       # in Stim the first qubit is the last factor
            assert np.allclose(u, stim.gate_data(g["stim"]).unitary_matrix[np.ix_(order, order)]), f"Stim has another matrix for {g['name']}"
        qubits = ", ".join(f"q[{k}]" for k in range(g["qubits"]))
        args = "(0.3, 0.5, 0.7)" if g["args"] == 3 else "(0.3)" if g["args"] else ""
        c = tenkz.read(f"qubit[{g['qubits']}] q; {g['name']}{args} {qubits};", kind="qasm").qiskit().reverse_bits()       # first qubit, last factor
        assert Operator(c).equiv(Operator(u)), f"Qiskit has another matrix for {g['name']}"

def test_inverse(rng):
    """inv @ g undoes g, for every gate of the table, or is refused; so it is for a gate that the file defines."""
    refused = 0
    for g in tenkz.gates().values():
        on = ", ".join(f"q[{k}]" for k in range(g["qubits"]))
        call = g["name"] + {0: "", 1: "(0.3)", 3: "(0.3, 0.5, 0.7)"}[g["args"]] + " " + on
        try: c = tenkz.read(f"qubit[{g['qubits']}] q; {call}; inv @ {call};", kind="qasm").qiskit()
        except tenkz.TenkzError as e:
            assert "has no name" in str(e), f"inv @ {g['name']}: {e}"
            refused += 1
            continue
        assert Operator(c).equiv(Operator(np.eye(2 ** g["qubits"]))), f"inv @ {g['name']} is not its inverse"
    assert refused <= 11, f"{refused} gates have no inverse"
    for head, call in (("rot(a) q", "rot(0.3)"), ("rho q", "rho"), ("h2dg q", "h2dg")):
        try: tenkz.read(f"gate {head} {{ h q; }} qubit[1] q; inv @ {call} q[0];", kind="qasm")
        except tenkz.TenkzError as e: assert "has no name" in str(e), f"inv @ {call}: {e}"
        else: assert False, f"inv @ {call} was not refused"

# ---------------------------------------------------------------- what is written by hand
WRITTEN = [
    (r"\gates{ \bullet(a) \oplus(b) \oplus(c) }", "cx q[0], q[1]; cx q[0], q[2];"),
    (r"\gates{ \bullet(a) \ominus(b) }", "cx q[0], q[1];"),
    (r"\gates{ \bullet(a) X(b) Z(c) }", "cx q[0], q[1]; cz q[0], q[2];"),
    (r"\gates[wires={a,b,c}]{ \bullet(b) X(a) X(c) }", "cx q[1], q[0]; cx q[1], q[2];"),
    (r"\gates{ \circ(a) \bullet(b) \oplus(c) }", "x q[0]; ccx q[0], q[1], q[2]; x q[0];"),
    (r"\gates{ \bullet(a) \bullet(b) \bullet(c) }", "ctrl(2) @ z q[0], q[1], q[2];"),
    (r"\gates{ \bullet(a) \times(b) \times(c) }", "cswap q[0], q[1], q[2];"),
    (r"\gates[upward]{ H(1); \bullet(1) \oplus(3); \sqrt{ZZ}(2,4) }", "h q[0]; cx q[0], q[2]; cx q[1], q[3]; s q[3]; cx q[1], q[3];"),
    (r"\gates[time=left]{ S(1); \bullet(1) H(2); T(2) }", "s q[0]; ch q[0], q[1]; t q[1];"),
    (r"\gates[wires={a,b}]{ \mathrm{CXSWAP}[1](b) \mathrm{CXSWAP}[2](a) }", "cx q[1], q[0]; swap q[0], q[1];"),
    (r"\gates[wires={a,b,c}]{ \sqrt{XX}(a,c); R_z(\pi/2)(b) }", "h q[0]; h q[2]; cx q[0], q[2]; s q[2]; cx q[0], q[2]; h q[0]; h q[2]; s q[1];"),
    (r"\circuit{ & S^\dagger & : perm={2,1}, tall=2 & T^\dagger & \\ & H & & & }", "sdg q[0]; h q[1]; swap q[0], q[1]; tdg q[0];"),
    (r"\circuit{ & X & : perm={2,3,1}, tall=3 & T & \\ & S & & & \\ & H & & & }", "x q[0]; s q[1]; h q[2]; swap q[0], q[1]; swap q[0], q[2]; t q[0];"),
]
def test_written(rng):
    for picture, program in WRITTEN:
        c = tenkz.read(picture).qiskit()
        want = tenkz.read(f"qubit[{c.num_qubits}] q; {program}", kind="qasm").qiskit()
        assert Operator(c).equiv(Operator(want)), f"{picture} is not {program}"

# ---------------------------------------------------------------- unitary circuits
ONE = "h x y z s sdg t tdg sx sxdg".split()
TURN = "rx ry rz p".split()
TWO = "cx cy cz ch swap iswap".split()
TWO_TURN = "cp crx cry crz rzz rxx ryy".split()
THREE = "ccx cswap ccz".split()

def random_unitary(rng, qubits, size):
    c, angle = QuantumCircuit(qubits), lambda: rng.choice([.1, .7, np.pi / 2, 2.5, -np.pi / 8])
    for _ in range(size):
        q, pick = rng.sample(range(qubits), 3), rng.randrange(6)
        if pick == 0: getattr(c, rng.choice(ONE))(q[0])
        elif pick == 1: getattr(c, rng.choice(TURN))(angle(), q[0])
        elif pick == 2: getattr(c, rng.choice(TWO))(q[0], q[1])
        elif pick == 3: getattr(c, rng.choice(TWO_TURN))(angle(), q[0], q[1])
        elif pick == 4: getattr(c, rng.choice(THREE))(*q)
        else: c.u(angle(), angle(), angle(), q[0])
    return c

def test_unitary(rng):
    c, n = random_unitary(rng, 4, 14), 4
    want = Operator(c)
    for net in ways(c):
        assert Operator(net.qiskit()).equiv(want), f"another unitary\n{c}\n{net}"
        inds = [f"{side}{q}" for side in ("out", "in") for q in reversed(range(n))]   # Qiskit counts from the right
        u = net.quimb().contract(output_inds=inds).data.reshape(2 ** n, -1)
        assert Operator(u).equiv(want), f"another network\n{c}\n{net}"

# ---------------------------------------------------------------- circuits of Stim
CLIFFORD = [n for n, g in stim.gate_data().items() if g.is_unitary and g.is_single_qubit_gate]
PAIR = [n for n, g in stim.gate_data().items() if g.is_unitary and g.is_two_qubit_gate and n not in ("II", "SPP", "SPP_DAG")]

def random_stim(rng, qubits, size):
    """After a measurement comes a TICK, so that a picture shows in which order the measurements are."""
    lines, records = [], 0
    for _ in range(size):
        q, pick = rng.sample(range(qubits), 3), rng.randrange(9)
        if pick < 2: lines.append(f"{rng.choice(CLIFFORD)} {q[0]} {q[1]}")
        elif pick < 4: lines.append(f"{rng.choice(PAIR)} {q[0]} {q[1]}")
        elif pick == 4: lines.append(f"{rng.choice(['M', 'MX', 'MY', 'MR', 'MRX'])} {q[0]}\nTICK")
        elif pick == 5: lines.append(f"MPP {rng.choice(['', '!'])}X{q[0]}*Y{q[1]}*Z{q[2]}\nTICK")
        elif pick == 6: lines.append(f"{rng.choice(['R', 'RX', 'RY'])} {q[0]}")
        elif pick == 7 and records: lines.append(f"{rng.choice(['CX', 'CZ', 'CY'])} rec[-{rng.randint(1, records)}] {q[0]}")
        else: lines.append("TICK")
        records += pick in (4, 5)
    return stim.Circuit("\n".join(lines) + f"\nTICK\nM {' '.join(map(str, range(qubits)))}")

def test_stim(rng):
    c = random_stim(rng, 4, 12)
    for net in ways(c):
        out = net.stim()
        assert out.num_measurements == c.num_measurements, f"other measurements\n{c}\n{net}"
        assert out.has_all_flows(c.flow_generators()), f"another circuit\n{c}\n{net}\n{out}"

NOISE = {n: g for n, g in stim.gate_data().items() if g.is_noisy_gate and n not in ("MPAD", "HERALDED_PAULI_CHANNEL_1")
         and (not g.produces_measurements or n.startswith("HERALDED")) and n not in ("II_ERROR", "ELSE_CORRELATED_ERROR")}

def test_noise(rng):
    """Every noise of Stim is in the picture, on its qubits."""
    for name, g in NOISE.items():
        args = ", ".join([".01"] * g.num_parens_arguments_range[0])
        c = stim.Circuit(f"{name}({args}) " + ("X0 Z1 Y2" if g.takes_pauli_targets else "0 2"))
        for net in ways(c): assert net.stim() == c, f"{name}\n{c}\n{net.stim()}"

# ---------------------------------------------------------------- codes: their detectors and what they catch
def test_code(rng):
    task = rng.choice(["surface_code:rotated_memory_z", "surface_code:unrotated_memory_x", "repetition_code:memory",
                       "color_code:memory_xyz"])
    c = stim.Circuit.generated(task, distance=3, rounds=rng.randint(2, 3), after_clifford_depolarization=.01,
                               before_measure_flip_probability=.02)
    out = tenkz.read(c).stim()
    def errors(circuit): return circuit.detector_error_model().flattened()
    assert out.get_final_qubit_coordinates() == c.get_final_qubit_coordinates(), f"{task}: the qubits stand elsewhere"
    assert errors(out).approx_equals(errors(c), atol=1e-9), f"{task}: the detectors catch other errors"

# ---------------------------------------------------------------- networks
NAMES = "k0 k_0 k_0_1 k0_1 k0,1 k_0,1 k-0 k.0 _k0 0 k K k_ KET bra2".split()          # many are almost the same

def random_network(rng, size):
    """a connected network of quimb with open ends; some tensors have no tag of their own"""
    inds = [[] for _ in range(size)]
    edges = [(rng.randrange(v), v) for v in range(1, size)] + [tuple(rng.sample(range(size), 2)) for _ in range(3)]
    for k, (v, w) in enumerate(edges):
        inds[v].append(f"b{k}"); inds[w].append(f"b{k}")
    opens, tags = rng.sample(NAMES, len(range(0, size, 2))), rng.sample(NAMES, size)
    for v, name in zip(range(0, size, 2), opens): inds[v].append(name)
    gen = np.random.default_rng(rng.randrange(10 ** 6))
    own = [rng.choice([[tags[v]], ["T", tags[v]], ["T"], []]) for v in range(size)]
    return qtn.TensorNetwork([qtn.Tensor(gen.normal(size=(2,) * len(i)), i, own[v]) for v, i in enumerate(inds)])

def test_network(rng):
    tn = random_network(rng, 7)
    net = tenkz.read(tn)
    arrays = {t["label"]: x.data for t, x in zip(net.data["tensors"], tn.tensors)}
    back = net.quimb(arrays)
    outer, inner = [], []                         # the open ends before and after
    for x, y in zip(tn.tensors, back.tensors):
        for i, j in zip(x.inds, y.inds):
            if i in tn.outer_inds(): outer.append(i); inner.append(j)
    assert np.allclose(back.contract(output_inds=inner).data, tn.contract(output_inds=outer).data), "another value"
    # its picture has the same tensors and the same wires between them
    drawn = tenkz.read(net.tex)
    def pairs(n): return sorted(sorted(e.split(".")[0] if e[0] != "!" else "" for e in w) for w in n.data["wires"])
    assert pairs(drawn) == pairs(net), f"another network\n{net}"

# ---------------------------------------------------------------- Lean
GATE = {"H": "H", "S": "S", "CNOT": "CX", "CZ": "CZ"}

def of_lean(text):
    """a circuit of FTQCLean in the words of Stim, and the order of its outcomes"""
    lines = []
    for gate, product in re.findall(r"\.gate \(\.(.*?)\)(?=[,\]])|\.mpp \((.*?)\)(?=[,\]])", text):
        if product:
            sign = "!" if product.startswith("-") else ""
            lines.append("MPP " + sign + "*".join(p + q for p, q in re.findall(r"Pauli\.(\w) (\d+)", product)))
        elif pauli := re.match(r"pauli \(Pauli\.(\w) (\d+)", gate): lines.append(" ".join(pauli.groups()))
        elif gate != "pauli 1":
            name, *on = gate.replace("(by decide)", "").split()
            lines.append(" ".join([GATE[name], *on]))
    return stim.Circuit("\n".join(lines))

def test_lean(rng):
    """The unitary part of a random circuit, and products of Pauli operators that are measured at its end."""
    n = 4
    lines = []
    for _ in range(12):
        q = rng.sample(range(n), 2)
        lines.append(f"{rng.choice(CLIFFORD)} {q[0]}" if rng.random() < .5 else f"{rng.choice(PAIR)} {q[0]} {q[1]}")
    lines += ["TICK", "MPP X0*Y1 !Z2*Z3", "TICK", "M 1"]
    circuit = stim.Circuit("\n".join(lines))
    text = tenkz.read(circuit)._write("lean")
    assert of_lean(text).has_all_flows(circuit.flow_generators()), f"another circuit\n{circuit}\n{text}"

TESTS = {test_table: 0, test_inverse: 0, test_noise: 0, test_written: 0, test_unitary: 1, test_stim: 1, test_code: .2, test_lean: .5, test_network: 1}

def run(job):
    test, seed = job
    try: test(random.Random(seed))
    except (AssertionError, tenkz.TenkzError, QiskitError) as e: return test.__name__, f"{test.__name__} {seed}: {e}"

if __name__ == "__main__":
    many, wrong = int(sys.argv[1]) if len(sys.argv) > 1 else 20, {}
    jobs = [(test, seed) for test, share in TESTS.items() for seed in range(max(1, int(share * many)))]
    with multiprocessing.Pool() as pool:
        for result in pool.imap(run, jobs):
            if result: wrong.setdefault(result[0], []).append(result[1])
    for messages in wrong.values(): print(messages[0])                       # the first of each kind
    print(f"exchange: {len(jobs)} circuits and networks, {sum(map(len, wrong.values()))} wrong")
    sys.exit(bool(wrong))
