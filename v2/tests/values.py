"""Independent check of the examples: put numbers into every picture of every proof.

The checker rewrites graphs; this file knows nothing about rewriting.  It reads the networks
printed by `tn to json`, fills them with tensors that satisfy the hypotheses, contracts them,
and compares all pictures of a chain."""
import json, subprocess, sys, pathlib
try: import numpy as np
except ImportError as e:
    print(f"values: not run, {e}")
    sys.exit(77)
HERE = pathlib.Path(__file__).parent
rng = np.random.default_rng(7)
def cplx(*s): return rng.normal(size=s) + 1j * rng.normal(size=s)
def unitary(n): return np.linalg.qr(cplx(n, n))[0]

def value(net, model):
    """Contract a network; tensors are given as (array, ports)."""
    args, name = [], {}
    outer = {}
    for k, (a, b) in enumerate(net['wires']):
        name[a] = name[b] = k
    n = len(net['wires'])
    extra = []
    for a, b in net['wires']:
        if a[0] == '!' and b[0] == '!':          # a bare wire is an identity
            i, j = n, n + 1; n += 2; name[a], name[b] = i, j
            sort = 'site' if a.split('.')[0] in ('!up', '!down') else 'bond'
            extra += [np.eye(model['dim'][sort]), [i, j]]
    for v, t in enumerate(net['tensors'], 1):
        array, ports = model[t['label']]
        assert sorted(ports) == sorted(t['ports']), (t, ports)
        if t['conjugate']: array = array.conj()
        args += [array, [name[f'{v}.{p}'] for p in ports]]
    outs = sorted({e for w in net['wires'] for e in w if e[0] == '!'})
    if not args + extra: return np.array(1.0)
    return np.einsum(*args, *extra, [name[e] for e in outs]), outs

D = 2
V = unitary(D); X = cplx(D, D)
A = np.einsum('ia,jb->ijab', np.eye(D), np.eye(D)).reshape(D * D, D, D) / np.sqrt(D)   # A^{ij} = |i><j|, sum A A^+ = 1
u = np.einsum('ij,kl->ikjl', V.T, V.conj().T).reshape(D * D, D * D)                    # V A^{ij} V^+ = sum u A
VA = np.einsum('ab,ibc,cd->iad', V, A, V.conj().T)
u = np.einsum('iab,jab->ij', VA, A.conj()) * D                                         # the matrix of V . V^+ in the basis A
assert np.allclose(np.einsum('ij,jab->iab', u, A), VA)
m, lr, ud = ('up', 'left', 'right'), ('left', 'right'), ('up', 'down')
blueprint = {'dim': dict(site=D * D, bond=D), 'V': (V, lr), 'X': (X, lr), 'X^{-1}': (np.linalg.inv(X), lr), 'u': (u, ud), 'A': (A, m),
             'B': (np.einsum('ab,ibc,cd->iad', X, A, np.linalg.inv(X)), m)}
W = unitary(D); w = np.einsum('iab,jab->ij', np.einsum('ab,ibc,cd->iad', W, A, W.conj().T), A.conj()) * D
P = np.linalg.eigvals; O = cplx(D * D, D * D)
symmetry = {**blueprint, 'V_{g}': (V, lr), 'V_{h}': (W, lr), 'u_{g}': (u, ud), 'u_{h}': (w, ud), 'O': (O, ud), '\\rho': (np.eye(D) / D, lr)}

def run(file, model):
    bad = 0
    for copies in (0, 1, 2):
        out = subprocess.run(['texlua', str(HERE / '../tex/tn.lua'), 'to', 'json', str(HERE / '..' / file), f'--copies={copies}'], capture_output=True, text=True, check=True)
        document = json.loads(out.stdout)
        for proof in document['proofs']:
            first = None
            for k, net in enumerate(document['networks'][n - 1] for n in proof):
                val, outs = value(net, model)
                if first is None: first = val, outs
                ok = outs == first[1] and np.allclose(val, first[0])
                bad += not ok
                if not ok: print(f'{file}: proof at line {net["line"]}, picture {k}, {copies} extra copies: the values differ')
    print(f'{file}: ' + ('all pictures of every proof have equal values' if not bad else f'{bad} wrong'))
    return bad
if __name__ == '__main__':
    sys.exit(bool(run('examples/blueprint.tex', blueprint) + run('examples/symmetry.tex', symmetry)))
