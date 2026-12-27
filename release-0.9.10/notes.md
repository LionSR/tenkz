Preview of version 2: tensor networks and quantum circuits as a language. You write what is contracted; the compiler finds the wires, lays the picture out, checks graphical proofs and exports them.

```tex
\usepackage{tenkz2}
\tndeclare{A,B}{mps}  \tndeclare{W}{mpo}
\[ \tn{ \bar A & \bar A \\ W & W \\ A & A } = \tn[trace]{ A & A & \cdots & A } \]
```

- One grammar for `\tn`, `\circuit`, `\diagram`, `\graph`, `\code`, `\braid` and `\tree`; pictures are symbols and stand in equations.
- Graphical proofs: `tn check` verifies every step from the equations that it cites, and `tn to lean` writes them for Lean.
- Circuits and networks are read from and written to OpenQASM, Stim, quimb, Lean and JSON. A language that cannot say something refuses it.
- Themes and one style sheet for each series of papers.
- Lean blueprints: the folder `blueprint` sets the pictures in print and on the web, with numbers that the text can cite. The blueprints of [TNLean](https://github.com/LionSR/TNLean) and [QICLean](https://github.com/LionSR/QICLean) use it.
- Mistakes are told in the words of the language, and pictures that can hardly mean what they show give a warning.

**Changes since 0.9.9.**
- In a circuit a control joins the nearest gate of its column, as the manual says. Before, it took the gate below even when the one above was nearer. Of two gates that are equally near, the control takes the one that no other control has. A circuit with several gates in one column can therefore look different; `link=-1` or `link=1` behind a control fixes the side.
- An `\oplus` or `\ominus` that no control reaches gives a warning, and `tn check --strict` fails. If it is meant, write `link=none` behind it.
- A band or an arrow on a single point, and a wire from a point to itself where no tensor stands, give a message that says what is missing.
- `blueprint/check_pictures.py` finds pictures that stand outside of a `tnmath`.

**Installation.** Copy the folder `tex` of the archive to `tex/latex/tenkz2` in your texmf tree. It needs TeX Live 2023 or later. The first run is with LuaLaTeX; pdfLaTeX and XeLaTeX then read the pictures from `JOB.tn`. `README.md` is the manual, and `tenkz2-examples.pdf` shows the examples with their sources.

**Known limits.**
- This is a preview: names may still change before 1.0. There is no typeset manual, and it is not on CTAN.
- The export to Lean was tried by hand on about a dozen cases; the other exports are tested with random circuits and networks against Qiskit, Stim and quimb.
- A step that the checker cannot decide, because the equations it cites let the networks grow without end, is no error: the log names it, and `tn check --strict` fails.
- A picture cannot hold the definition of a gate of its own, a barrier on some qubits becomes one on all, and the name of a qubit that begins with a state is not in the picture.

**Checks.** Commit 90512162614c79d3a0da3176e030e10001074b43: all checks of the pull request, among them TeX Live 2023, 2024 and 2025, and the 48 jobs of `tests/run.sh` with 723 samples in LuaLaTeX. Every picture of the samples was also drawn in 6 of the 18 themes. The pictures that changed were looked at by eye.

**Archive.** `tikz-tensor-networks-0.9.10.zip`, SHA-256 `3bc57348c57940ffc3103bfecbccba03974908b6ac59e7bcd5b65cc96b2b77ab`.

The package is loaded as `tenkz2`, so it can be installed beside version 0.8.0 (`tikz-tensor-networks`), which this release does not change.
