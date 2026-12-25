# tenkz 2 in a blueprint

A [Lean blueprint](https://github.com/PatrickMassot/leanblueprint) is set by XeLaTeX for print and by plasTeX for the web, and
neither runs the compiler of tenkz. Here its formulas are documents of their own, which LuaLaTeX sets for both:

```tex
\begin{tntensors}                         % the tensors of the formulas that follow, up to the next tntensors
  \tndeclare{A,B}{mps, gray}
\end{tntensors}

\begin{tnmath}                            % displays and proofs, which may cite each other by \label and \eqref
  \[ \tn{ \bar A \\ A } = \tn{ ) & ( } \]
\end{tnmath}
```

A `tnmath` stands on lines of its own. The text around it cannot cite its labels, nor can it cite those of the text. A step of
a proof that does not follow, a wrong formula and one that is wider than the text stop the web version. `typeset_chapter.sh`
shows them, and the steps that could not be checked.

With tenkz in `.deps/tenkz` a blueprint needs four lines:

| file in `blueprint/src` | line |
| --- | --- |
| `print.tex` and `web.tex` | `\usepackage{tnmath}` |
| `plastex.cfg` | `packages-dirs=Packages ../../.deps/tenkz/v2/blueprint` |
| `latexmkrc` | `do '../../.deps/tenkz/v2/blueprint/latexmkrc';` |

The macros in `macros/common.tex` are known in the formulas. The web version needs `pdftocairo` and
`pdftoppm` beside LuaLaTeX. There a formula is as large as those of MathJax; one that is much wider than the text scrolls in its box.

- `typeset_chapter.sh OUT CHAPTER...` sets some chapters as in print, in a minute instead of an hour.
- `check_pictures.py [PATH...]`, by default for all of `blueprint/src`, finds labels that cannot be cited and a `tnmath` within another.

## Writing it

Where a picture can say it, draw it and do not repeat it in words. A definition is the picture of the tensor, a proof is a
chain of pictures with a reason beside each step. What stays in words is what no picture shows: a hypothesis, a choice, an
estimate, the theorem that a step cites.

| Formula | Picture |
|---|---|
| $A^i$, $A^w$ for a word $w$ | `\tn{ A }`, `\tn{ A : up[heavy]=w }` |
| $\sum_\sigma\tr(A^{\sigma_1}\cdots A^{\sigma_N})\ket\sigma$ | `\tn[trace]{ A & A & \cdots & A }` |
| $\sum_i A^i X (A^i)^\dagger$, $\sum_i (A^i)^\dagger X A^i$ | `\tn{ A & X) \\ \bar A & }`, `\tn{ (X & A \\ & \bar A }` |
| $\sum_i (A^i)^\dagger A^i=\Id$, $\sum_i A^i(A^i)^\dagger=\Id$ | `\tn{ ( & A \\ & \bar A } = \tn{ ( }`, `\tn{ A & ) \\ \bar A & } = \tn{ ) }` |
| $\E(\rho)=\rho$ | `\tn{ A & \rho) \\ \bar A & } = \tn{ \rho) \\ }` |
| $\tr(XY)$ | `\tn[trace]{ X & Y }` |
| an isometry $V:\C^{D_k}\to\C^D$, $V^\dagger V=\Id$ | `\tndeclare{V}{matrix, taper-right, right[blue]}`, `\tn{ V^\dagger & V } = \tn[bond[blue]]{ - }` |
| $B^i=XA^iX^{-1}$ | `\tn{ B } = \tn{ X & A & X^{-1} }` |
| $\sum_j u_{ij}A^j$ | `\tn{ u \\ A }` with `\tndeclare{u}{gate, yellow}` |
| a vector at the end of a chain | `\tn{ A & \|\varphi\rangle }` |
| $V^\dagger(\rho\otimes\mathbb 1)V$, systems drawn upwards | `\tndeclare{V}{isometry}`, `\tndeclare{V^\dagger}{coisometry}`, `\tn{ V^\dagger & \\ \rho : gate & \| \\ V & }` |
| $\operatorname{Tr}_B\rho_{AB}$ | `\tn[trace=y_2]{ \rho : gate, wide=2 & }` |
| the swap, and $\operatorname{Tr}F(\rho\otimes\sigma)=\operatorname{Tr}\rho\sigma$ | `\tn{ \times }`, `\tn[trace=y]{ \times & \\ \rho : gate & \sigma : gate } = \tn[trace]{ \rho & \sigma }` |

* A `tntensors` begins anew: what an earlier one declared is not known after it.
* A declared name keeps its look under indices, `\bar`, `\tilde` and `^\dagger`: declare `P`, not `P_k`. One tensor has one
  look within a section, the same colour for a block and for the bonds that belong to it.
* A formula whose label the text cites stays as it is, and the picture stands beside it or in the proof. Where nobody cites
  a formula within a `tnmath`, use `\[ \]`, `gather*` and `align*`, which have no number.
* A formula wider than the text is an error: leave out a tensor of a long row, or take two lines.
