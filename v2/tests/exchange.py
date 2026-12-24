#!/usr/bin/env python3
"""Circuits go through tenkz and come back: OpenQASM is compared by Qiskit, Stim by Stim, networks by quimb.
Random circuits are read, drawn, read off the picture and written again, and must do the same as before.
It needs a Python that has these programs:  tests/exchange.py [NUMBER]"""
import multiprocessing, pathlib, random, sys
sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent.parent / "python"))
try:
    import numpy as np, quimb.tensor as qtn, stim
    from qiskit import QiskitError, QuantumCircuit
    from qiskit.quantum_info import Operator
except ImportError as e:
    print(f"exchange: not run, {e}")
    sys.exit(0)
import tenkz

def ways(source):
    """a circuit read from its text, and read off its picture"""
    direct = tenkz.read(source)
    return direct, tenkz.read(direct.tex)

# ---------------------------------------------------------------- the table of gates
def test_table(rng):
    for g in tenkz.gates().values():
        u = tenkz.matrix(g["name"], [.3, .5, .7][:g["args"]])
        if "stim" in g: assert np.allclose(u, stim.gate_data(g["stim"]).unitary_matrix), f"Stim has another matrix for {g['name']}"
        qubits = ", ".join(f"q[{k}]" for k in range(g["qubits"]))
        args = "(0.3, 0.5, 0.7)" if g["args"] == 3 else "(0.3)" if g["args"] else ""
        c = tenkz.read(f"qubit[{g['qubits']}] q; {g['name']}{args} {qubits};", kind="qasm").qiskit()
        assert Operator(c).equiv(Operator(u)), f"Qiskit has another matrix for {g['name']}"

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
CLIFFORD = "H X Y Z S S_DAG SQRT_X SQRT_X_DAG SQRT_Y SQRT_Y_DAG H_XY H_YZ C_XYZ C_ZYX".split()
PAIR = "CX CY CZ SWAP ISWAP XCZ YCZ SQRT_XX SQRT_ZZ".split()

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
def random_network(rng, size):
    """a connected network of quimb with open ends"""
    inds = [[] for _ in range(size)]
    edges = [(rng.randrange(v), v) for v in range(1, size)] + [tuple(rng.sample(range(size), 2)) for _ in range(3)]
    for k, (v, w) in enumerate(edges):
        inds[v].append(f"b{k}"); inds[w].append(f"b{k}")
    for v in range(0, size, 2): inds[v].append(f"k{v}")
    gen = np.random.default_rng(rng.randrange(10 ** 6))
    return qtn.TensorNetwork([qtn.Tensor(gen.normal(size=(2,) * len(i)), i, f"T{v}") for v, i in enumerate(inds)])

def test_network(rng):
    tn = random_network(rng, 7)
    arrays = {f"T_{v}": tn[f"T{v}"].data for v in range(7)}
    outer = tn.outer_inds()
    want = tn.contract(output_inds=outer).data
    net = tenkz.read(tn)
    got = net.quimb(arrays).contract(output_inds=[f"k_{i[1:]}" for i in outer]).data
    assert np.allclose(got, want), "another value"
    # its picture has the same tensors and the same wires between them
    drawn = tenkz.read(net.tex)
    def pairs(n): return sorted(sorted(e.split(".")[0] if e[0] != "!" else "" for e in w) for w in n.data["wires"])
    assert pairs(drawn) == pairs(net), f"another network\n{net}"

TESTS = {test_table: 0, test_unitary: 1, test_stim: 1, test_code: .2, test_network: 1}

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
