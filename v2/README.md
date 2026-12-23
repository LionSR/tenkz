# tenkz 2: tensor networks and circuits as a language

You write **what is contracted**; the compiler finds the wires, lays the picture out, checks
graphical proofs and exports them. One program in Lua does all of it, inside LuaLaTeX and on the
command line (`texlua tex/tn.lua`). Pictures compiled once with LuaLaTeX are kept in `JOB.tn`,
which pdfLaTeX and XeLaTeX read.

```tex
\usepackage{tenkz2}
\tndeclare{A,B}{mps}  \tndeclare{W}{mpo}
\[ \tn{ \bar A & \bar A \\ W & W \\ A & A } = \tn[trace]{ A & A & \cdots & A } \]
```

Start by copying from `examples/`: `tn.tex`, `algorithms.tex` (DMRG, TEBD, TDVP, CTMRG, TRG, MERA),
`circuit.tex`, `code.tex` (stabilizer codes), `equations.tex`, `style.tex`, and `blueprint.tex`, `symmetry.tex` (proofs).

## 1. Cells

`\tn[options]{ rows }`. A row is `cell & cell & ...`, rows are separated by `\\`. A cell is

    label : modifier, modifier, ...

The label is mathematics and may be empty. Two neighbouring tensors are joined when each has a
leg toward the other; the other legs are open. Nothing is said about coordinates or wires.

| cell | meaning |
|---|---|
| *empty* | nothing (in a circuit: the wire goes on) |
| `-` `\|` `+` | a wire across, along, both |
| `\ulcorner \urcorner \llcorner \lrcorner` | a wire around a corner |
| `(` `)` | a wire bent from this row down to the next one that can take it; `(l`, `r)` put a matrix on it |
| `\cap` `\cup` | a wire bent over two columns, open below / above |
| `\times`, `: perm={2,3,1}` | crossing of two wires, permutation |
| `\cdots` `\vdots` | dots; wires that reach them count as continued |
| `\|0\rangle` `\langle 0\|` | the end of a wire |
| `\bullet` `\circ` | copy tensor, small ring |
| `\text{...}` | a remark without legs |

`U : gate, wide=2 &` covers two columns, `L : block, tall=3` three rows.

## 2. Types say which legs a tensor has

`\tntype{name}{legs}[look]` and `\tndeclare{A, B_1, \rho}{type, options}` for names; a declared
name keeps its type under indices and `\bar`, `\tilde`, `^\dagger`. In a cell, `A : mpo` says it on
the spot. Legs are directions; `a|b` lets the tensor turn to where its neighbour is, `up!` is one
leg however wide the tensor, `up*2` two.

| type | legs | | type | legs |
|---|---|---|---|---|
| `matrix` (default) | left, right, or turned | | `fuse` `split` | 2 left 1 right / 1 left 2 right |
| `mps` | left, right, up or down | | `isometry` `coisometry` | 2 up 1 down / 1 up 2 down |
| `mpo` | left, right, up, down | | `vertex` `covertex` | the same, drawn as a tree |
| `gate` | up, down under every column | | `site` `peps` `pepo` | plane; with one / two physical legs |
| `state` | up or down | | `corner` `edge` | the environment of a plane |
| `end` | one | | `block` | wherever a neighbour points at it |
| `op` (default in circuits) | left, right | | `node` `point` | only those of `\wire` |

Modifiers on legs: `up` adds a leg, `up=i` labels it, `up=none` removes it, `up*3` makes three,
`left={i,j}` labels two, `right=>j` draws an arrow out of the tensor (`<` into it, `/` a stroke),
`(1,1)=\mu` is a leg in any direction, `left=@x ... right=@x` ties two legs together.
`trace` joins the up and down legs of one tensor, `mid` centres it between two rows.

## 3. One rule for options

Everywhere (theme, picture, type, name, cell, wire) an option is

    word      word=value      word[style]      word[style]=value

* a **type**, a **shape**, a **colour**: `mpo`, `round`, `red`, `blue!50!green`
* a word about the look: `label=above` (`below left right upright ... inside none`), `note=x` (small,
  above), `size=2`, `rotate=30`, `name=q`, `wide tall link`
* a **part with a style**: `bond[red]` (left and right legs), `site[wavy]` (up and down legs),
  `up[blue]=i`, `label[scale=.8]`, `tensor[...]`, `wire[...]`
* **anything else goes to TikZ**: `dashes`, `heavy`, `wavy`, `fill=none`, `opacity=.4`, `<->`

The later wins: theme, picture, type, name, cell, leg. `\tn[mps[red], bond[heavy]]{...}` changes one
picture, `\tnset{...}` the rest of the document.

Colours: `red blue green violet orange gray ink paper`. Shapes: `box sharp round ellipse plain diamond
tri-right tri-left tri-up tri-down funnel flare leftnormal rightnormal bar dot ring square`. A shape is a
list of points or TikZ code: `\tnshape{kite}{(-w/2,0), (0,h/2), (w/2,0), (0,-h)}`.

Themes: `soft` (default), `ink`, `slides`, `compact`, `dots` (small dots, labels beside). Numbers of a
theme, in em, are also picture options: `size gap leg dot stroke corner tint rowgap`.

## 4. Options of a picture

`trace` (close the rows), `closed` (hide open side legs), `periodic=xy`, `left={i,j}` `up={...}` (labels of
the open legs in order), `cut=2.5:D`, `gap=.5`, and the layouts

* `lattice`: the plane seen from above, legs left, right, back, front;
* `peps`: the plane seen from the side, with physical legs up or down; `\at (x,y,z)` stacks layers;
* `ring`: rows become circles;
* `circuit`: rows are wires, a cell is a gate.

## 5. Two and three dimensions: programs

After the rows (or instead of them) a line may place tensors by coordinates, x to the right, y up
(back in space), z up. Loops, conditions and arithmetic are ordinary:

```tex
\[ \tn[peps]{ T \at (x,y,1) \for x=1..3, y=1..3 \where x!=2 or y!=2 \\ \bar T \at (x,y,0) \for x=1..3, y=1..3 }
 \quad \tn[lattice]{ C & E & C \\ E & T & E \\ C & E & C } \]
```

| line | meaning |
|---|---|
| `T : mods \at (x,y) \for x=1..4, y=1..3 \where cond` | tensors; `\at` may be left out when the variables are the site; `1..9..2` steps by 2 |
| `T : mods \over (1,1)..(2,2), (3,1)` | one tensor over a union of boxes |
| `O_a \around (2,2)`, `\around (1,1)..(2,1)` | a string around a tensor or a box: one operator on every leg it crosses |
| `O_a \along (1,1).up, (2,1).up` | a string across the legs named, `, cycle` closes it |
| `\wire A, B.left, (3,2) : label=k, red` | a wire between tensors (label, `name=` or site), or to a free point |
| `\wire A.up, A.left`, `: bend=30` | a loop at one tensor, a bent wire; parallel wires part by themselves |
| `: red \face (0,0), (1,0), (1,1)` | a polygon through points or tensors |
| `\Lambda : region, red \over (1,1)..(2,3)` | remarks without legs: `region brace span cut arrow text`; `label=` places the text, which moves outward until it is free |

In rows, `[ A & B ]_{\Lambda}` marks a region and `\{ A & B \}^{n}` a brace.

## 6. Circuits

```tex
\[ \tn[circuit]{ |\psi\rangle & \bullet & H & \meter & & \bullet \\ |0\rangle & \oplus & & \meter & \bullet & \\ |0\rangle & & & & X & Z } \]
```

`\bullet` and `\circ` join the nearest gate of their column, `\oplus` first; `\times` joins the other
`\times`; two `\bullet` join each other. `link=2` names a gate two rows below, `link=none` none. A wire
after `\meter` is classical. `U : tall=2` covers two wires, `left=/n` draws a bundle, `cut=3.5` a slice.

## 7. Stabilizer codes

Points are qubits, faces are checks, wires are logical operators. A check keeps only the corners at which
there is a qubit, so boundaries and holes need nothing but the condition that removes the qubits:

```tex
\[ \tn[code]{ \for x=1..5, y=1..5 \\
  : zcheck \face (x,y), (x+1,y), (x+1,y+1), (x,y+1) \for x=1..4, y=0..5 \where mod(x+y,2)=0 \\
  : xcheck \face (x,y), (x+1,y), (x+1,y+1), (x,y+1) \for x=0..5, y=1..4 \where mod(x+y,2)=1 } \]
```

Types: `xcheck` (red), `zcheck` (blue), `check` (both kinds, for colour codes); `tint=mod(x,3)` colours by a
number. Layouts: `code`, `triangular`. `texlua tex/tn.lua code FILE.tex` prints `[[n,k]]` of every patch and
fails if two checks do not commute.

## 8. Equations

A picture is one symbol: use it with `=`, `\sum`, `\Bigl( \Bigr)`, `\frac`, in `align`, `cases`. Two sides of an
equation have the same open legs, so a picture sits on the axis of the formula with its open legs to the
left and right, and with its middle if it has none. `axis=A` puts the tensor `A` there, `axis=middle` the
middle. `\by{reason}` is an equality sign with its reason above, `\by[\simeq]{...}` another relation.

## 9. Proofs

```tex
\begin{tnproof}
\tn{ A & V^\dagger } \by{definition} \tn{ A & V^\dagger }
\end{tnproof}
```

Every step is a line, its reason stands beside it. `texlua tex/tn.lua check FILE.tex` verifies the steps
from the labelled equations of the document, `lean` writes Lean statements and proofs, `json` the graph.

## 10. Who does what

The core knows tensors, legs, contraction and drawing, and no physics. A module is a vocabulary, a file of
declarations made with the public commands, and at most one step of the compiler. `tests/layers.py` keeps
this true.

| | declares (`tenkz2-*.tex`) | computes (`tenkz2-*.lua`) |
|---|---|---|
| **core** | `matrix block node point end`, remarks, shapes, themes | `syntax` text to cells; `world` declarations and options; `net` cells to a contracted network; `geometry`, `layout`, `draw` |
| **tn** | `mps mpo gate isometry peps corner ...`, layouts `lattice peps ring` | strings of operators across legs; which layer is the conjugate one |
| **circuit** | `op`, controls, `\meter`, `\times`, layout `circuit` | a control finds its gate; wires after a measurement are classical |
| **code** | `xcheck zcheck check`, layouts `code triangular` | checks end at boundaries and holes; `[[n,k]]`, commutation |
| read off a network | | `check` proofs, `lean` statements and proofs, `export` JSON |

Your own module is a file `tenkz2-NAME.tex` beside your paper (and `tenkz2-NAME.lua` if it computes),
loaded with `\tnuse{NAME}`. The compiler calls it at three stages: `N.hook('join', f)` before contraction,
`'cross'` to put tensors on wires, `'done'` to read off a meaning.

`examples/` is for users. `samples/` is for us: redrawn pictures of the literature, which decide what is a
primitive and guard against regressions; `samples/build.py FILE.txt` typesets them. `tests/run.sh` runs
every check.
