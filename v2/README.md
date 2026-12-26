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

Six commands for six kinds of pictures, with one grammar:

| command | what one writes |
|---|---|
| `\tn{ A & B \\ C & D }` | a tensor network: tensors in rows, the wires follow from their types |
| `\circuit{ H & \bullet \\ & \oplus }` | a quantum circuit: a row is a wire |
| `\diagram{ A & B \\ f \wire A, B }` | a diagram: formulas or whole pictures, and arrows between them |
| `\graph{ a & b \\ \wire a, b }` | a graph: vertices, and the edges that are written |
| `\code{ : surface \face (1,1)..(5,5) }` | a stabilizer code: areas of qubits and checks, and holes |
| `\braid{ s_1 s_2^{-1} }` | a word: what stands first is above |
| `\tree{ ((a b)_e c)_d }` | a fusion tree: a bracket is a vertex |

**Installation.** Copy the folder `tex` to `tex/latex/tenkz2` in your own texmf tree, which `kpsewhich -var-value TEXMFHOME`
names, or put it on `TEXINPUTS`. It runs in TeX Live 2023 and later, and needs nothing but LaTeX and TikZ. The first run is with
LuaLaTeX; pdfLaTeX and XeLaTeX then read `JOB.tn`. This is version 0.9, a preview: names may still change before 1.0.
`blueprint/` does all this for a [Lean blueprint](blueprint/README.md), in print and on the web.

In all of them text before a colon is what one reads and words after it are options; `\\` ends a line,
`\for` and `\where` repeat it, `{x : red}` gives options to a letter, and lines with `\wire`, `\at`, `\on`,
`\face` may follow. `\usepackage[circuit,code]{tenkz2}` loads only these beside `\tn`; all are loaded without options.

Start by copying from `examples/`: `tn.tex`, `algorithms.tex` (DMRG, TEBD, TDVP, CTMRG, TRG, MERA),
`circuit.tex`, `code.tex` (stabilizer codes), `strings.tex`, `braiding.tex`, `equations.tex`, `annotate.tex`,
`style.tex`, `themes.tex`, and `blueprint.tex`, `symmetry.tex`, `fundamental.tex`,
`dualunitary.tex` (proofs).

[1 Cells](#1-cells) · [2 Types](#2-types-say-which-legs-a-tensor-has) · [3 Options](#3-one-rule-for-options) ·
[4 Pictures](#4-options-of-a-picture) · [5 Wires](#5-wires) · [6 Programs](#6-programs) ·
[7 Remarks](#7-remarks) · [8 Equations](#8-a-picture-is-a-symbol) · [9 Proofs](#9-proofs) ·
[10 Circuits](#10-circuits) · [11 Codes](#11-stabilizer-codes) ·
[12 Networks as data](#12-networks-as-data) ·
[13 Braids, trees, graphs, diagrams](#13-braids-trees-graphs-and-diagrams) · [14 Inside](#14-who-does-what)

## 1. Cells

`\tn[options]{ rows }`. A row is `cell & cell & ...`, rows are separated by `\\`. A cell is

    label : modifier, modifier, ...

The label is mathematics and may be empty. Two neighbouring tensors are joined when each has a
leg toward the other; the other legs are open. Nothing is said about coordinates or wires.

| cell | meaning |
|---|---|
| *empty* | nothing; in a circuit, and in a network that is read `upward` or `downward`, the wire goes on |
| `-` `\|` `+` | a wire across, along, both |
| `\ulcorner \urcorner \llcorner \lrcorner` | a wire around a corner |
| `(` `)` | a wire bent from this row down to the next one that can take it; `(l`, `r)` put a matrix on it, which looks as its name says; `(f(x)` puts `f(x)` there |
| `\cap` `\cup` | a wire bent over two columns, open below / above; `: wide=6` three of them, one in the other |
| `\asymp` | a `\cup` above a `\cap` in one cell |
| `\times`, `: perm={2,3,1}` | crossing of two wires, permutation; `: tall=2` lets them cross sideways |
| `\times : over`, `: under` | a braid: the wire that goes up to the right is over the other one, under it |
| `: wires={left-up, right-down}` | the wires inside a cell, side by side |
| `\cdots` `\vdots` | dots; wires that reach them count as continued |
| `\|0\rangle` `\langle 0\|` | the end of a wire |
| `\bullet` `\circ` | copy tensor, filled or open; it joins every wire that points at it |
| `"any text"` | words, which take the room of a tensor; `: box, left` gives them a shape and legs |

`U : gate, wide=2 &` covers two columns, `L : block, tall=3` three rows.

## 2. Types say which legs a tensor has

`\tntype{name}{legs}[look]` declares a type and `\tndeclare{A, B_1, \rho}{type, options}` gives it to
names; a declared name keeps its type under indices, `\bar` and `\tilde` and in parentheses, wherever it stands. `V^\dagger` and `V^T` have the
legs of `V` exchanged (`V : isometry` gives `V^\dagger : coisometry`, and `down=none` becomes `up=none`), if they have no
declaration of their own and `V` has one input and one output side; `V_k^\dagger` is a `V^\dagger`. The text of a remark or a
qubit is no tensor and takes nothing from a declaration. In a cell, `A : mpo` says it on the spot. Names are those of tensors, in `\tn`, `\braid` and `\tree`; gates, objects, vertices and
qubits are declared by `\tndeclare[circuit]{...}{...}`, `[diagram]`, `[graph]` and `[code]`. Legs are directions; `a|b` lets the tensor
turn to where its neighbour is, `up!` is one leg however wide the tensor, `up*2` two; `down[red]` is a leg with a look and
`up_2[red]` the second one. What the name says wins over the type, and the cell over both. A picture belongs to the
declarations in front of it: a name that is declared again changes only what comes later, and `to tex`, `to tikz` and `to svg`
write or use the declarations that a picture needs.

| type | legs | | type | legs |
|---|---|---|---|---|
| `matrix` (default) | left, right, or turned | | `fuse` `split` | left for every row, 1 right / the reverse; two rows high |
| `mps` | left, right, up or down | | `isometry` `coisometry` | up for every column, 1 down / the reverse; two columns wide |
| `mpo` | left, right, up, down | | `vertex` `covertex` | the same, drawn as a tree |
| `gate` | up, down under every column; in a plane also back, front | | `site` `peps` `pepo` | plane; with one / two physical legs |
| `state` | up or down | | `corner` `edge` `half` | the environment of a plane; a site cut along a diagonal |
| `brick` | a gate on two neighbours that stands on its corner: left, down are its inputs, up, right its outputs | | | |
| `end` | one | | `block` | wherever a neighbour points at it, but not at a side with `none` |
| `op` (default in circuits) | left, right | | `node` `point` | only those of `\wire` |
| `copy` | left, right, or turned, and wherever a neighbour points at it | | | |

`fuse`, `split`, `isometry` and the like join the legs of one side. They have one for every row or column there, and if the
neighbours send fewer, as another `fuse` two rows high does, they have those: `V : fuse & W : fuse, tall=3 \\ & \\ - &`.

A matrix is on a line: on that of its row or on that of its column, whichever ends at more tensors. Other matrices and dots
are parts of the line and no ends. So `V` stands on the leg of `A` in `A & A \\ V & V`, in `A & \cdots & A \\ V & \cdots & V` and with
the rows exchanged, and it lies in `A & V & A \\ \bar A & \bar V & \bar A` and in `V & V`. `V : left, right` puts it in its row.

Some pictures are drawn as they are written and can hardly mean what they show. The compiler gives a warning for each,
and `texlua tex/tn.lua check --strict FILE` fails:

* a leg that ends in front of a tensor without a leg there looks like a contraction and is none;
* a row with a leg at one end only stays open in a picture with `trace`;
* a dot with one leg before it and one behind it is only a piece of wire; `up` or `down` behind it gives it a third;
* a name without a declaration, beside the same letter with another index that has one: `C_y` beside `C_x`;
* a ket above a bra and joined to it is a number; `: up` and `: down` behind them make it an operator;
* an `\oplus` to which no control is joined is the gate $X$; with `link=none` behind it that is meant.

An operator is read as it is drawn, with its output above and its input below: two gates `u \\ v` are the
product $uv$. `\bar u` is the complex conjugate and nothing else; the mirror image of `u` is `u^\dagger`. In a picture
with layers some parts hang:

* An operator between a ket and a bra takes the ket to the bra: `A : mps \\ u \\ \bar A : mps` is
  $\sum_{ij}u_{ji}\,A^i\otimes\bar A^j$, whichever of the two is drawn on top.
* `\bar T` on a wire with `T` is the mirror image of `T` if it has bonds, as a tensor of an MPO or a brick has. For these
  there is no transpose to write. A brick beside its conjugate is reflected from left to right.

A matrix that joins two rows is read along the upper one, from left to right: in `A & X) \\ \bar A &` the first index of
$X$ is above, in `(X & A \\ & \bar A` the second. The pictures are $\sum_iA^iXA^{i\dagger}$ and $\sum_iA^{i\dagger}XA^i$.

In a type `flow={left-up, down-right}` says which input belongs to which output; `flow` alone is `flow=down-up`;
`transpose=coisometry` is the type of the transpose, if it is another one. `mark=right` draws a small corner inside a
tensor on the side of this leg, which shows how it is turned:

```tex
\[ \tn[diagonal, brick[mark=right, label=none]]{ \ulcorner & U \\ \bar U & \lrcorner } = \tn[diagonal]{ : wires={left-up, down-right} } \]
```

Modifiers on legs:

| | |
|---|---|
| `up`, `up=none` | add a leg, remove it |
| `up=i`, `left={i,j}` | label a leg, several legs |
| `up*3` | three legs |
| `up_2=i`, `up_{1,4}[red]`, `up_{2..5}=none` | the second leg, the first and the fourth, a range: name them, give them a look, remove them; the others stay as they are. `up_4` counts columns, `right_2` rows |
| `right=>j` | an arrow out of the tensor (`<` into it, `/` a stroke) |
| `(1,1)=\mu` | a leg in any direction |
| `left=@x ... right=@x` | ties two legs together |

`trace` joins the up and down legs of one tensor, `mid` centres it between two rows.

## 3. One rule for options

Everywhere (theme, picture, type, name, cell, wire, remark) an option is

    word      word=value      word[style]      word[style]=value

* a **type**, a **shape**, a **colour**: `mpo`, `round`, `red`, `blue!50!green`
* a word about the look: `label=above` (`below left right upright ... inside none`; a sign that is drawn as a mark,
  such as `\bullet` or `\oplus`, has no label without this word), `note=x` (small, above), `badge=1` (a small number), `size=2`, `rotate=30`, `name=q`, `hidden`, `wide tall link`
* a **part with a style**: `bond[red]` (left and right legs), `physical[wavy]` (up and down legs),
  `up[blue]=i`, `label[scale=.8]`, `tensor[...]`, `wire[...]`
* how much of its colour is in a thing: `hollow`, `pale` (as without a word), `strong`, `full`; `bare` takes its outline
  away and `clear` lets one see through it. This holds for tensors, surfaces, regions and bands
* a style of a line: `dashes`, `dots`, `heavy`, `wavy`, `<->`
* **anything else goes to TikZ**: `draw=red`, `line cap=butt`

The later wins: theme, picture, type, name, cell, leg. `\tn[mps[red], A_L[blue], bond[heavy]]{...}` changes a type, a
name and a part in one picture, `\tnset{...}` in the rest of the document. A word that neither tenkz nor TikZ knows is an error that
names the nearest one it knows.

Colours: `red blue green violet orange gray ink paper`, and those of the theme; a colour fills a shape, and is that of the text where there is
none. Shapes: `box sharp round ellipse plain diamond
tri-right tri-left tri-up tri-down taper-right taper-left taper-up taper-down leftnormal rightnormal bar dot ring square tile`. A shape is a
list of points or TikZ code: `\tnshape{kite}{(-w/2,0), (0,h/2), (w/2,0), (0,-h)}`.

### Style sheets

A paper, a series of papers or a talk has one style sheet, and names it once:

    \tnset{theme=litinski}

The pictures stay as they are. A theme `NAME` is the file `tenkz2-theme-NAME.tex`, in `tex/` or beside your paper, and is
read when its name is used first; `\tn[theme=ink]{...}` takes it for one picture. `examples/themes.tex` shows the same
pictures under all of them:

| | |
|---|---|
| for every kind of paper | `soft` (default), `ink` (black and white), `compact`, `dots` (labels beside), `print` (greys that stay apart), `slides`, `dark` |
| after a series of papers | `rmp` 2011.12127, `tangent` 1810.07006, `handwaving` 1603.03039, `brickwork` 2207.14280, `fusion` 2112.09091, `stringnet` 2008.11187, `algebra` 2204.05940 2203.12563, `ghent` 2404.14611 2110.12726 1809.06747, `fowler` 1208.0928, `litinski` 1808.02892, `dualunitary` 2505.11489 1904.02140 |

Your own sheet begins with another one and says what is different:

    \tntheme{mine}{theme=ink, gap=1, rounding=.3, palette={wine=8E2A45},
      mps[round], A_L[wine, full], bond[heavy]}

* **numbers**, in em, which are also picture options: `size` of a tensor (1.5), `gap` between two (.8), `rowgap`, `leg` (.6),
  `dot` (.45), `stroke`, `rounding` of the corners, and in percent `colour` for all colours and `asked` for those you ask for
* **palette**: colours by name. `label` is what is written on tensors, `note` what is written on paper
* **looks** of a type (`mps[...]`), of a name (`A_L[...]`, also for `\bar A_L` and `A_L^\dagger`), of a part (`bond[...]`)

A sheet may also hold a `\tnshape`. It says how things look and never what they are: legs and types are an error there, so a
picture has the same network, and a proof the same meaning, under every sheet.

## 4. Options of a picture

| option | meaning |
|---|---|
| `trace`, `trace=y`, `trace=xy` | close the rows, the columns, both |
| `trace=y_2`, `trace={x_1, y_{2,3}}` | close the second column alone, a partial trace; the first row and two columns |
| `periodic=xy`, `periodic=x_2` | the ends are neighbours too, drawn as stubs |
| `time=up` | the way in which the sides `in` and `out` of a type point: `right` `left` `up` `down` |
| `empty=wire` | wires run on through empty cells, along the time |
| `left=none`, `closed` | hide the open legs of one side, of all sides but above and below |
| `left={i,j}`, `up={...}` | labels of the open legs, in order; each needs its leg |
| `title="..."`, `caption="..."` | a text above, below |
| `axis=A`, `axis=middle` | what stands on the axis of the formula |
| `bits={a,b}` | bits of a circuit that come from outside: `X^{a}` waits for one |
| `let={r=1.6, p(k)=(60*k:r)}` | constants and functions for the coordinates |
| `draw={...}` | TikZ code on top; `1-2` is the tensor in column 1 of line 2, `q` one with `name=q` |

and the layouts

* `lattice`: the plane seen from above, legs left, right, back, front;
* `peps`: the plane seen from the side, with physical legs up or down; `\at (x,y,z)` stacks layers;
* `diagonal`: the plane turned by 45 degrees, so that a circuit of gates is a square lattice: `F \for x=1..5, y=1..5 \where x+y<7`
  is the light cone of a brick wall, `x` and `y` run along its two rays;
* `circle`: rows become circles;
* `upward`, `downward`: read in this direction, and wires run on through empty cells;
* `circuit`, `code`: see below.

`view={(1,0),(.5,.866)}` says where the axes x, y (and z) point on paper, `shear` leans it, `layer` is the height of a layer.
`map={1.3*x, .75*y+.2*cos(180*x)}` says it for every site: a lattice that is not square keeps whole numbers as its sites.
`\tnlayout{mine}{lattice, gap=1}` gives a list of options a name.

## 5. Wires

After the rows a line may say what the cells cannot:

```tex
\[ \tn{ A & B & V \\ \wire A.up, (1,2), (3,2), V.up : red, > \\ \rho \at A--B }
 \qquad \tn{ P : node & & Q : node \\ \wire P, Q : bend=30 \\ \wire P, Q : bend=-30, dashes, name=e \\ X : dot, label=below \at e } \]
```

| line | meaning |
|---|---|
| `\wire A, B` | a wire between two tensors; several of them part by themselves |
| `\wire A--B, B--C, C--D--E` | three wires with the same options |
| `\wire A.up, (1,2), (3,2), C.up` | from leg to leg through corners, rounded with `: smooth`; `A.up_2` is the second leg |
| `\wire (0,0), (2,1)`, `\wire (0,0)..(2,1)` | a line that meets no tensor, a rectangle; `, cycle` closes a line |
| `X \at A--B`, `X \at A.right`, `X \at e` | a tensor on a wire: between two tensors, at a leg, on the one with `name=e` |
| `k \wire A, B`, `: start=i`, `: end=j` | its name, once and where there is room, and texts at its ends, beyond a point; `: below` is a side of it |
| `: >`, `: bend=30`, `: red` | an arrow in the middle, a bow, a style |
| `: >`, `: <`, `: /` | an arrow, or a stroke, in the middle; also in a style, `bond[>]` |
| `: blue, paint` | the tensors that it runs through get its colour, as qubits on a string |
| `: over`, `: under`, `: alternate` | over or under all that it crosses, or in turn |
| `X : joint \at (1,1)` | a point without a mark, where lines meet |

A thing is called by its label, its `name=` or its place: `A`, `q`, `(2,1)`; a leg by the tensor and a
direction: `A.right`, `(2,1).up`, `A.(1,-1)`; the wire between two tensors is `A--B`.

**Crossings.** Where one of two wires is interrupted the crossing is a part of the network, a braid, which has
no other meaning than which wire is above. Wires that just cross, `+`, `\times`, `perm` and two `\wire`, are
exchanged and no more; `over`, `under` and `alternate` make braids of them.

```tex
\[ \tn{ \times : over & & | \\ | & \times : over & \\ \times : over & & | } \quad
   \tn[gap=.5]{ \wire {(sin(t)+2*sin(2*t), cos(t)-2*cos(2*t)) \for t=0..345..15}, cycle : smooth, alternate } \quad
   \tn[wire[tube]]{ : joint, name=v \at (2,1.5) \\ \wire (.8,3), v \\ \wire (3.2,3), v \\ \wire v, (2,0) } \]
```

`wire[double]` is two lines, for the double layer of a state, `wire[tube]` a tube, `wire[ribbon]` a gray ribbon with
the wire in its middle; `tube=1.2` gives the width in em and `fill=blue!10` the colour inside. Tubes that meet in a
joint are open to each other.

A style with an arrow, `bond[->]`, follows the wire from end to end. Wires run as one reads, from left to
right and from above, and a `\wire` as it is written.

**Strings.** A string goes through a network and puts an operator on every wire that it crosses:

```tex
\[ \tn[lattice]{ T \for x=1..4, y=1..3 \\ O_g \along (.5,1.5), (2.5,1.5), (2.5,3.5) } \quad
   \tn[lattice]{ T \for x=1..4, y=1..3 \\ a : over \along (.5,1.5), (4.5,1.5) \\ b \around (2,3) } \]
```

| | the string goes |
|---|---|
| `O \along (.5,1.5), (4.5,1.5)` | straight from point to point, and turns at the points in between |
| `O \along A.up, B.right` | across these wires |
| `O \along A, (2.5,1.5), B` | from a tensor to another one; they may be `node` or `point`, where strings meet |
| `O \along (.5,.5)..(3.5,2.5)`, `..., cycle` | around a rectangle, back to its beginning |
| `O \around A`, `O \around (1,1)..(2,1)` | across every wire that leaves a tensor or a box |
| `O : over \along ...`, `O : under ...` | over or under everything, without operators |
| `O \along A, over, (3,2), B` | the same from one stop to the next one only |

Two strings that cross without a tensor there are drawn with a gap: the later one is above, unless `over` or
`under` says otherwise. The operators are small dots; `: tile` or `: square` are other small ones, and with
`: box` each carries the name. `dashes`, `heavy`, `->`, `: >` (an arrow in the middle) and a colour are for the line, in
a style sheet as `string[heavy]`. A string that would run into a tensor is an error. In a proof the operators count as tensors, so
a string can be pulled through a region step by step (`examples/strings.tex`).

## 6. Programs

Tensors may be placed by coordinates: column and row, where the last row of the matrix is 1, or x to the
right, y up (back in space) and z up. Loops, conditions and arithmetic are ordinary:

```tex
\[ \tn[peps]{ T \at (x,y,1) \for x=1..3, y=1..3 \where x!=2 or y!=2 \\ \bar T \at (x,y,0) \for x=1..3, y=1..3 }
 \quad \tn[lattice]{ C & E & C \\ E & T & E \\ C & E & C }
 \quad \tn[let={n=6, r=1.7}]{ A_{k} : node \at (90-360/n*k:r) \for k=1..n \\ \wire A_{k}, A_{mod(k,n)+1} \for k=1..n } \]
```

| | |
|---|---|
| `T : mods \at (x,y) \for x=1..4, y=1..3 \where x<y` | tensors; without `\at` the variables `x`, `y`, `z` are the site; `\at` may also have a list of places |
| `T : mods \on (1,1)..(2,2), (3,1)` | one tensor over a union of boxes |
| `\circ \at left, down`, `a : dot \at down_3` | a tensor with one leg at every open leg of a side, another one at the third of them |
| `\circ : end \at A.up` | the same at one leg of one tensor: what has a single leg ends the wire, anything else lets it go on |
| `: red \face (0,0), (1,0), (1,1)`, `\face (0,0)..(2,1)` | a surface: a polygon, a rectangle, or with `: ellipse` the ellipse in it |
| `(x+1/2,y)`, `(45*k:2)`, `A_{k+1}` | arithmetic in points, polar points, in names |
| `p+(0,1)`, `(p+q)/2`, `(4,4)+(30:1.7)` | points are values: sums, multiples, the middle of two |
| `let={p(k)=(60*k:2), f(x,y)=x+y}` | functions of your own, for points and numbers |
| `1..9..2`, `x=1,3, s=-1,1`, `{(45*k:2) \for k=0..7}` | ranges with a step, lists, a list made by a loop |
| `\for (a,b)={(0,0),(1,2),(3,1)}` | a loop over points; `a` and `b` are their coordinates |

On one place stands one tensor or text. One that is written for that place takes it from one of a `\for`, and of two
with a `\for` the later one counts: `T \for x=1..5, y=1..3 \\ E \at (3,2)` is a plane with one other tensor.

**Words of your own.** `\tndefine{\row}[2]{A : up=#1 & B : up=#2}` gives a word to rows and lines. `\row{i}{j}` puts them in,
and `\row{i}{j} \at (1,3)` puts a copy where you say. Such a word takes what a tensor takes: options, a name, a list of
places, a loop. It may use other words, and other words may use it:

```tex
\tndefine{\hexagon}{ \circ \at (60*k:1) \for k=0..5 \\ \wire {(60*k:1) \for k=0..6} }
\tndefine{\flake}{ \hexagon : blue \at (0,0) \\ \hexagon \at (60*k+30:1.7320508) \for k=0..5 }
\tndefine{\cell}{ A : mps & B : mps }
\[ \graph{ \flake \at (0,0) } \qquad
   \tn{ \cell : red, name=p \at (1,1) \\ \cell : name=q \at (1,3) \\ \wire p.B, q.B : bend=-60 } \]
```

* The first cell of the first row stands at the place, or the point `(0,0)` if the word has no rows.
* The options are those of everything in the word, with `\at` or without, and count more than what is written there.
* Names are local. `p.B` is the `B` in the copy `p`, and `p.q.B` that of a copy in it.
* What two copies share, a site or a wire, is there once: a lattice is copies of its cell.

`\tnuse{lattices}` loads a few such words that many papers draw: `\grid{n}{m}` and `\links{n}{m}`, the lines of a square
lattice, bare and with a qubit on every edge; `\comb{n}{m}` and `\comblinks{n}{m}`, the same for hexagons in the layout
`honeycomb`; and `\cube`.

**Coarse sites.** Renormalization makes one site of several. A line that begins with `\coarse{2}` is written on a
lattice of blocks: each of its cells covers two columns, in a plane two by two sites, and has one leg where a
tensor of the fine lattice has two. The same text is then the next layer:

```tex
\[ \tn{ A & A } = \tn{ U : isometry & \\ \coarse{2} A } \qquad
   \tn[gap=.4]{ \coarse{2^k} w : isometry \at (2*x-1,-k) \for k=0..2, x=1..2^(2-k) } \qquad
   \tn[lattice]{ \coarse{2} : region \on (x,y) \for x=1..2, y=1..2 \\ T : site \for x=1..4, y=1..4 } \to
   \tn[lattice, coarse=2]{ T : site & T : site \\ T : site & T : site } \]
```

`coarse=2` says it of one tensor or of a whole picture, `coarse=2x1` of columns and rows. A point on such a line is
a block, for tensors, regions and wires alike. More in `examples/renormalization.tex`: a fixed point, MERA, and one
step of TRG, HOTRG and CTMRG.

## 7. Remarks

A remark is a text, the thing it is about, and perhaps a side. The compiler finds a free place for it.

```tex
\[ \tn[title="one step"]{ A & \Lambda & B & C \\ "orthogonality\\ center" \on \Lambda \\ "bond $D$" : red \on B.right \\
  "right block" : brace, below \on (3,1)..(4,1) \\ : region \on A..\Lambda } \]
```

| remark | meaning |
|---|---|
| `"text" \on A` | a note outside, with a thin line to the tensor if that is needed |
| `"text" \on A, B.right, A--B` | one note about several things: a tensor, a leg, a wire |
| `"text" \on A..C`, `H : note \on A..C` | the name of a row, a side or a block, beside it; a formula needs the word `note` |
| `"text" : region \on A..C` | a coloured background; also `\face A, B, C` for a polygon |
| `: region \past A`, `\future A` | the light cone of `A`: what it depends on, what depends on it |
| `"text" : brace \on A..C`, `: span` | a brace, a double arrow |
| `D : cut \on A.right`, `: arrow \on (1,2)..(4,2)` | a line across the wires, an arrow; `left` or `right` puts the name of an upright arrow beside its middle |
| `1 : badge \on A` | a small number |
| `: paint, red \on A..C`, `: band, blue \on A..C` | other colours for what is there, a wide line behind it |
| `: band \on A--B--C` | the same along a way, from tensor to tensor or from point to point; a text stands at its end |
| `"text" \at (2,3)` | a text at a place |

The side is a word: `"text" : below`. In rows, `[ A & B ]_{\Lambda}` marks a region and `\{ A & B \}^{n}` a
brace. A text is what stands in quotes, with `\\` for a new line and `$...$` for mathematics.

## 8. A picture is a symbol

Use it with `=`, `\sum`, `\Bigl( \Bigr)`, `\frac`, in `align` and `cases`. It has the size of its place, so it is
smaller in an exponent, and it may stand in the label of a tensor:

```tex
\[ \rho_{\tn{A & B}} = \sum_i \Bigl( \tn{ A : up=i } \Bigr)^{\! n} \qquad
   \tn{ \begin{matrix} a & b \\ c & d \end{matrix} & \frac12 } \qquad \tn{ "$\tn{A & B}$" : box, left, right & V } \]
```

Two sides of an equation have the same open legs, so a picture sits on the axis of the formula with its
open legs to the left and right, and with its middle if it has none. Pictures side by side have rows of
equal height. `\by{reason}` is an equality sign with its reason above, `\by[\simeq]{...}` another relation.

## 9. Proofs

```tex
\begin{align} \tn{ V & V^\dagger } &= \tn{ - } \label{unitary} \end{align}
\begin{tnproof}
\tn{ A & V & V^\dagger } \by{\eqref{unitary}} \tn{ A }
\end{tnproof}
```

Every step is a line, its reason stands beside it. LuaLaTeX checks the step while it typesets it: the part of
a picture that the next step replaces gets a coloured ground, a tensor keeps its column from one line to the next,
and a step that does not follow gives a warning. One that the compiler cannot decide is named in the log.
`\begin{tnproof}[gap=.5]` gives options to all pictures of a proof; `change=none` leaves the ground white,
`change[fill=red!10]` colours it. The command line reads the same source:

| `texlua tex/tn.lua` | |
|---|---|
| `check FILE.tex` | does every step follow from the labelled equations it cites? A column of dots is checked with 0, 1 and 2 more copies. Pictures that can hardly mean what they show are named; with `--strict` they are errors |
| `to json FILE.tex` | their networks; also `tex tikz svg qasm stim lean`, see section 12 |
| `show 'A & B'` | the network of one picture |
| `code FILE.tex` | the parameters of the stabilizer codes |

Equations and steps may be sums of pictures with factors, and `0`:

```tex
\tnvar{s,t} \tndeclare{C,D}{mps}
\begin{align}
  \tn{ - } &= \tn{ V & W } + \tn{ V' & W' } \label{cut} \\
  \tn{ W & V' } &= 0 \label{zero} \\
  \tn{ C_t \\ D_s : up } &= \delta_{st} \tn{ ) & ( \\ & } \label{dual}
\end{align}
\begin{tnproof}
  m_t \tn{ - } \by{\eqref{dual}} \sum_s m_s \tn{ C_s : left=@x, right=@x \\ D_t : up }
\end{tnproof}
```

A step holds if its two sides differ by a combination of the equations, each used in some place of a picture. A
factor is a product of symbols and numbers; `\sum_s` and `\sum_{s=1}^g` bind a name, `\delta_{st}` sets two names
equal. A sum from 1 to `g` with `\delta_{st}` is one term only if `t` runs over the same values. Nothing is divided by a
symbol, since it may be zero. `\eqref{cut}--\eqref{dual}` cites all equations from one to the other. `\quad`, a word,
the columns and the lines of an alignment separate equations; a line that begins with a relation goes on with the one before. Matrices of pictures are equal entry by entry, where an empty entry is zero and
`*` says nothing, so one equation defines the blocks of a tensor:

```tex
\begin{equation}\label{blocks}
  \begin{pmatrix} \tn{ W & B & V } & \tn{ W & B & V' } \\ \tn{ W' & B & V } & \tn{ W' & B & V' } \end{pmatrix}
  = \begin{pmatrix} \tn{ C } & \tn{ N } \\ 0 & \tn{ C' } \end{pmatrix}
\end{equation}
```

`examples/fundamental.tex` proves the fundamental theorem of matrix product states for arbitrary tensors on two pages,
almost without words. Steps with `\by` in other displays are checked too, at the end of the document.

Moving lines needs no equation: `\by{isotopy}`. Two lines may be pulled apart if one of them is above the other at
both crossings, and a line may be pulled across a tensor or a crossing if it is above, or below, all its legs. A
curl is not removed, since it may twist the line (`examples/braiding.tex`).

`V^\dagger` is the conjugate of `V` with its two ends exchanged, `\bar V` the conjugate, `V^T` the transpose. A
tensor with legs both sideways and up or down has no two ends; there `^\dagger` is a part of its name.
How an operator is read between a ket and a bra, and what `\bar U` means, is in section 2.

## 10. Circuits

```tex
\[ \circuit{ |\psi\rangle & \bullet & H & \meter & & \bullet : right=none & \\
  |0\rangle & \oplus & & \meter & \bullet : right=none & & \\ |0\rangle & & & & X & Z & |\psi\rangle } \]
```

A wire runs from the first cell to the last, starts at a ket and ends at a bra or a `right=none`; after a
`\meter` it is classical. `\bullet` and `\circ` join the nearest gate of their column, `\oplus` first, or `\ominus`, which subtracts.
Of two gates that are as near they take the one that has no control yet, else the one below;
`\times` joins the other `\times`; two `\bullet` join each other. `link=2` names a gate two rows below,
`link=none` none. `U : tall=2` covers two wires, `left=/n` draws a bundle, `t : cut \on (3.5,1)..(3.5,3)`
a slice through three wires, `q_1 : qubit` names a wire, and at `: none` there is none.

A gate on wires that are not side by side lets the others pass: `U : tall=3, in_2=none, out_2=none`. `in[inside]={x,y}` writes
the names of its inputs in the box, `out[inside]={x, y\oplus f(x)}` of its outputs. `(` in front of two wires is a Bell pair,
`\ground` a qubit that is lost.

**Circuits without columns.** `\gates` says what happens, and to which wires; the columns are found:

```tex
\[ \gates{ H(b); \bullet(b) \oplus(c); \bullet(a) \oplus(b); H(a) \\ \meter(a); \meter(b); \bullet(b) X(c); \bullet(a) Z(c) } \]
```

The last bracket of a cell holds its wires, `U(a,c)` or `H(1..4)`. Cells side by side are one operation, `;` ends it, and
`\\` lets everything that follows come later. A ket begins its wire, or begins it again after a measurement. `X^{c}(b)` waits
for the bit that `{\meter : bit=c}(a)` writes, or for one that comes from outside: `bits={c}`. `wires={a,b,c}` puts the wires in this order, `names=none` leaves the names out.
A cell is one of `\circuit`, with all its options, and so are remarks and lines behind the gates. `\gates[upward]`,
`downward` and `time=left` need no other text.

Cells of one operation are joined. `\bullet(a) \oplus(b) \oplus(c)` are two gates with one control, `\times(a) \times(b)` is one
gate, since it has a name for two wires, and `U[1](c) U[2](a)` are the two parts of one gate, in this order.

`\circuit[upward]{ ... }` is read upward: a column is a wire, the last row comes first, and `U : wide=2 &` covers two
wires. Nothing else changes, since a gate has its legs `in` and `out` and not left and right; `downward` and `time=left`
are the other ways. `\tn[upward]` does the same for a network: wires run on through its empty cells.

```tex
\[ \tndeclare[circuit]{u,o}{op, wide=2}
   \circuit[upward]{ u & & o & & u & \\ & u & & u & & \\ u & & u & & u & \\ : region \past o } \]
```

**ZX calculus.** `z` and `x` are the green and the red spider, `h` is a Hadamard gate on a wire and `: hadamard` one as an
edge. In a `\circuit` they stand on wires, in a `\graph` they have the edges that are written; `legs=none` takes a
spider in a circuit off the wires:

```tex
\[ \circuit{ & \bullet & \\ & \oplus & } = \circuit{ & : z & \\ & : x & \\ \wire (2,2), (2,1) } \qquad
   \graph{ \alpha : z, (-1,1), (-1,-1) & \beta : z, (1,1), (1,-1) \\ \wire \alpha, \beta }
   = \graph{ \alpha+\beta : z, (-1,1), (-1,-1), (1,1), (1,-1) } \]
```

`\past o` is the light cone of `o`: all gates that it depends on, and the wires between them, found by following
the wires; `\future o` is what depends on it. Both take a list of places like `\on`, in every picture.

**Circuits from Lean.** `lean/Circuit.lean` writes a circuit of [FTQCLean](https://github.com/LionSR/FTQCLean) in this
language: `Picture.circuit C` is the text of a `\circuit`, made by Lean from the same `C` that the theorems are
about. `samples/lean.txt` is what it prints: a Bell pair, and the syndrome extraction of the repetition code and of
the code of Steane. A new kind of wire needs one instance, `Picture.Wires`: the qubits in order with their names.

## 11. Stabilizer codes

Points are qubits, faces are checks, wires are logical operators. An area is a whole code:

```tex
\[ \code{ : surface \face (1,1)..(5,5) \\ \wire (1,3), (5,3) : red, heavy, start=\bar X } \quad
   \code{ T : surface \face (1,1)..(12,7) \\ a : hole \at (3.5,3.5) \\ : hole, sides=Z \face (6,2)..(10,6) } \]
```

| | |
|---|---|
| `: surface \face (1,1)..(5,5)` | qubits on the sites, X and Z checks on the squares; any polygon of upright and level sides |
| `: edges \face (0,0)..(6,4)` | qubits on the edges, stars and plaquettes |
| `: hexagons \face (0,0), (9,0), (0,9)` | the colour code on hexagons, with the layout `triangular` |
| `: hole \at (3.5,4.5)` | this check is not measured |
| `: hole \face (3,3)..(6,6)` | the qubits inside and all checks there are removed; `sides=Z` keeps Z checks and cuts them |
| `sides=ZXZX` | the checks that end at each side, in the order of the corners |

The name of an area stands beside it, as in `T : surface, above \face ...`, and that of a hole inside. The name of an
operator that ends at a qubit stands beyond it. The qubits of an area count as written with a `\for` (section 6), and an
option such as `pale` of an area goes to its checks. All other codes are written check by check. A check keeps only the corners at which there is a qubit,
so boundaries and holes need nothing but the condition that removes the qubits:

```tex
\[ \code{ \for x=1..5, y=1..5 \\
  : zcheck \face (x,y)..(x+1,y+1) \for x=1..4, y=0..5 \where mod(x+y,2)=0 \\
  : xcheck \face (x,y)..(x+1,y+1) \for x=0..5, y=1..4 \where mod(x+y,2)=1 } \quad
 \code[periodic=xy]{ \for x=1..4, y=1..4 \\
  : check, checks=ZXZX, tint=mod(x+y,2) \face (x,y)..(x+1,y+1) \for x=1..4, y=1..4 } \]
```

| | |
|---|---|
| `xcheck` `zcheck` `check` | an X check (red), a Z check (blue), both on the same qubits (green), as in colour codes |
| `checks=ZXZX`, `letters` | one check with a letter for each corner; write the letters |
| `tint=mod(x,3)` | a colour by a number |
| `least=3`, `hidden` | no check with fewer corners; count it but do not draw it |
| `periodic=xy` | a torus; qubits that are met again are drawn as rings |

Layouts: `code`, `triangular`. `texlua tex/tn.lua code FILE.tex` prints `[[n,k]]` of every patch and fails if two
checks do not commute. A line with the name `\bar X_1`, `\bar Y_1` or `\bar Z_1`, in its middle or at an end, is that
logical operator on the qubits it runs through: it must commute with all checks and be no product of them, and
`\bar X_1` commutes with every `\bar Z_k` except `\bar Z_1`.

## 12. Networks as data

Every picture is a network, and every network can be a picture. One format stands between all that is read and all that is
written:

    OpenQASM  Stim  quimb  Qiskit  Lean  \tn  \gates  ->  network  ->  \tn  \gates  TikZ  SVG  OpenQASM  Stim  quimb  Qiskit  Lean

```sh
texlua tex/tn.lua to tex  bell.stim           # a picture of a circuit, to go on from by hand
texlua tex/tn.lua to tikz bell.qasm           # the same as TikZ code: a document for any TeX, without this library
texlua tex/tn.lua to qasm paper.tex           # the circuits of a paper as programs; also stim, json, svg
texlua tex/tn.lua to svg  paper.tex --picture=3
texlua tex/tn.lua to lean paper.tex           # its proofs as theorems, or its circuits as those of FTQCLean
```

In a document `\tninput{bell.stim}` is a picture of the circuit or network in a file `.stim .qasm .json`, with options as for
any picture: `\tninput[upward, picture=2]{paper.json}`.


```python
import tenkz                                  # python/tenkz.py
tenkz.read(circuit)                           # of Stim or Qiskit, or a network of quimb: a notebook shows the picture
tenkz.read("paper.tex", picture=3).quimb(A=a, B=b)      # a picture with arrays put in, to be contracted
tenkz.read(r"\gates{ H(a); \bullet(a) \oplus(b) }").stim()
```

In quimb the bits are indices with their names, and a bit that is written several times has the indices `c@2 c@1 c`, the last
one with its name. A bit that comes from outside is an index too: `net.quimb().isel({"a": 0})`.

A tensor of quimb is called after its first tag that no other tensor has, `I0` as `I_{0}`. Different tensors and different
open ends always get different names; one that is no word is a dot.

A port `up` or `up2` is the first or second leg on that side; one with any other name gets a side in a picture, and then has its
name. A text that a cell could take for something else stands in braces, `{-}` or `{{a:b}}`.

A network without places gets some: distances on paper follow those along the wires, and a chain, a ladder or a lattice
comes out straight. `net.tex` is the source, to go on from by hand. `tests/exchange.py` sends random circuits and
networks through all of this and lets Qiskit, Stim and quimb say whether they are still the same.

**Lean.** `lean/Picture.lean` prints a circuit of FTQCLean as `\gates`, so the picture shows what the theorems are about, and
`tn to lean` writes the circuit of a picture as a `MomentCircuit`, whose moments are lists of gates that do not touch each
other. `tests/lean.sh` goes there and back again.

**The format** is JSON: `{"format": "tenkz-network", "version": 1, "networks": [...], "proofs": [[1, 2], ...]}`. A proof lists
the networks, by number, that are equal. A network has

| | |
|---|---|
| `tensors` | `label`, `ports` in order, `conjugate`, and `at`, its place in the picture |
| `wires` | pairs of ends: `"3.left"` is the port `left` of tensor 3, `"!up.2"` the second open end on the side `up` |
| `names` | what is written at the open ends |
| `loops` | the number of circles without a tensor |
| `line`, `why` | where the picture is, and why the picture of a circuit is not read as one |

A circuit has `qubits` too, and its tensors are operations in the order of time, with the ports `in1 out1 in2 out2 ...` for
their qubits, the controls first:

| | |
|---|---|
| `gate`, `args` | a name of `texlua tex/tn.lua gates`, or `measure reset noise barrier`, or one of `gates`; angles as arithmetic of real numbers, `pi/4` |
| `controls`, `open` | how many qubits control it if they are 1, and then if they are 0 |
| `when` | bits: it happens if their sum is odd |
| `pauli`, `minus`, `bit` | what is measured, with which sign, and the bit that is written; the basis of a reset |
| `kind` | the noise, by its name in Stim; `HERALDED_ERASE` writes a `bit` too |

`gates` are the circuits that define gates of their own, `parities` the detectors and observables of Stim, `places` the
coordinates of qubits. An operation that has a bit writes into it, and one that waits for a bit reads what was written last.
If nothing was written yet, the bit is given from outside, and is 0 if nobody says more: `sweep[0]` in Stim, and a bit of
OpenQASM that is not measured before.

Nothing in a file is passed over: a word, a condition or a field that is not known is an error. A barrier on some qubits is
one on all. What a language cannot say is an error too: OpenQASM has no noise, Stim only Clifford gates, and a dot
behind a measurement is its bit, so a picture cannot have a dot for the qubit there. The factor of a rotation, which a control
sees, is kept too: `U` with a control is written as `p`, `ry`, `p`, since OpenQASM 3 and Qiskit give it different ones. A name in
an angle becomes an `input` of OpenQASM. A gate that a file of OpenQASM defines is the usual one of its name if it does the
same, up to a phase that nothing controls, and another one if not. Where two names would be drawn or written alike, one of them
is written as it is, `\mathrm{alpha1}`, or gets a `_` behind it. In OpenQASM 3 `1/2` is a division of whole numbers and 0: it is refused there, and
written as `1.0/2`. Only what a circuit does not do is a remark: detectors in OpenQASM and Lean, and no
word in a picture. `tests/kept.py` writes random circuits that use all of this in every language, reads them again, and works
out by itself that they do the same. `tests/strict.py` changes words in programs and in networks, and asks Stim, Qiskit and
Python what they mean now.

## 13. Braids, trees, graphs and diagrams

```tex
\[ \braid{ s_1 s_2 s_1 } = \braid{ s_2 s_1 s_2 } \qquad \braid[trace]{ s_1^3 } \qquad
   \braid{ s_1 } = A\, \braid[strands=2]{} + A^{-1}\, \braid{ e_1 } \]
\[ \tree{ ((a b)_e c)_d } = \sum_f F_{ef}\, \tree{ (a (b c)_f)_d } \qquad \tree{ (a b)^\mu_c \to (a b) } \]
\[ \graph{ a & b \\ c & d \\ \wire a, b, d, c, a \\ \wire b, b } \quad
   \graph[circle]{ : z \for k=1..5 \\ \wire (j,1), (k,1) : hadamard \for j=1..5, k=1..5 \where j<k } \]
\[ \diagram{ A & B \\ C & \tn{ V & W } \\ f \wire A, B \\ g : dashes \wire A, C \\ h : below \wire C, (2,1) } \]
```

A **braid** is a word: `s_i` crosses the strands i and i+1, `t_i` too, without saying which one is above, `e_i` cuts
and joins them, `\cap_i` begins two strands and `\cup_i` ends them; any other letter is a gate that begins at strand
i, as wide as it is declared (else 2). Powers and inverses are what they say, also of `( ... )`. Letters that do not meet
stand beside each other, `\\` begins a new row. `strands=4` or `strands={red,,blue}` says how many there are and how
they look, `trace` closes them and `trace=y_{2,3}` the last two of three.

A **tree** is a formula with brackets: `(a b)^\mu_c` joins a and b to c in the vertex mu, and there may be more than
two in a bracket. After `\to` it is split again into a tree with the same root, then fused from the same leaves, and so
on; `\tree{ c \to (a b)^\mu }` only splits. `time=right`, `left` or `up` is the direction in which one reads it.

A **graph** has vertices in rows, or `\at` their places. A vertex is a point with its name beside it, or a tensor of any
type, `type=node` for all of them; `\bullet` and `\circ` have no name. It has no legs but those that edges give it and
those that it names, `a : left`. An edge from a vertex to itself, `\wire b, b`, is a loop; several edges between the same
two part, and `bend=40` bends one.

A **diagram** has formulas and pictures in its cells. Arrows are wires, from label to label or from place to place.

`texlua tex/tn.lua text '\braid{ s_1 s_2 }'` prints what a picture is in the language of `\tn`.

## 14. Who does what

The compiler has seven parts, and each is a folder of `tex/`. A part sees only those it needs, and of these only their
doors; what lies behind a door may change without anybody noticing.

| part | does | uses | doors |
|---|---|---|---|
| **base** | text, numbers, sites, curves, proportions | | all files |
| **language** | a source becomes options, cells and lines | base | all files |
| **network** | cells become tensors with legs, and which leg meets which | base, language | `net` `remark` `meaning` |
| **picture** | a network becomes strokes on paper | base, language, network | `picture` |
| **proof** | what follows from which equations | base, language, network | `check` `change` `lean` |
| **exchange** | QASM, Stim, JSON, SVG, TikZ, Lean | base, language, network, proof | `exchange` `gateset` `json` |
| **modules** | words for tensor networks, circuits, codes, braids, trees | base, language, network, exchange | `code` `logical` |

A network says what a picture means. It knows no theme, and nobody changes it once it is contracted. A picture works on a copy: `Picture.new(net)`
names the texts that TeX has to measure, and `:code()` is the drawing. So one network can be drawn, checked and exported, in
any order. The core, that is `base`, `language`, `network` and `picture`, knows tensors, legs, contraction and drawing, and
no physics. A module is a vocabulary, a file of declarations made with the public commands, and at most one step of the
compiler; nobody calls it. `tests/layers.py` holds the table of parts and doors and keeps all this true, and
`tests/picture.lua` draws every sample twice and compares its network before and after, and `tests/themes.lua` draws one
network in many themes.

| | declares (`tenkz2-*.tex`) | computes (`tenkz2-*.lua`) |
|---|---|---|
| **core** | `matrix block node point end`, remarks, shapes, themes | the first four parts |
| **tn** | `mps mpo gate isometry peps corner ...`, layouts `lattice peps circle` | `route` `onwire` `string` `tn`: strings and what they cross; `layers`: which layer is the conjugate one; `cone`: light cones |
| **circuit** | `op`, controls, `\meter`, `\times`, layout `circuit` | a control finds its gate |
| **gates** | layout `gates` | operations find their columns |
| **code** | `xcheck zcheck check surface edges hexagons hole`, layouts `code triangular` | `tiling`: an area becomes qubits and checks; checks end at boundaries and holes; `[[n,k]]`, commutation, logical operators |
| **diagram**, **graph** | `object`, layouts `diagram`, `graph` | |
| **zx** | `z x h`, the edge `hadamard` | |
| **lattices** | `\grid \links \comb \comblinks \cube`, the layout `honeycomb`; not loaded by itself | |
| **braid**, **tree** | layouts `braid`, `tree` | words and brackets become rows and lines |

The files of every part, in the order in which a picture meets them:

| part | files |
|---|---|
| **base** | `syntax` `number` texts and arithmetic; `space` `way` sites, legs, contraction; `geometry` `path` points and curves; `measure` the proportions of a picture, every number with its meaning |
| **language** | `source` documents, their pictures, equations and proofs; `declare` the commands `\tntype`, `\tnset` ...; `world` `theme` what they have declared; `language` `options` `time` `copy` `read` one picture as options, cells and lines, all loops carried out |
| **network** | `net` the steps in order; `cell` `ports` `pose` `neighbour` `empty` tensors, and which legs they have by their type, by what the cell says, and by what stands beside them; `refer` `line` drawn wires; `remark` remarks and what they are about; `rim` open ends; `cross` which line is above; `meaning` the network as a graph |
| **picture** | `picture` the door; `look` what theme, type, name and cell say together; `size` `room` `frame` `outline` `layout` places on paper; `course` `ends` `strand` `tube` `weave` wires; `pen` `tensor` `leader` `notes` strokes, written as TikZ code |
| **proof** | `match` `isotopy` one picture; `linear` `factor` `sum` `derive` sums of them; `check` `change` a step, and what it changes; `formula` `calc` `lean` theorems |
| **exchange** | `exchange` the door; `format` `fields` `json` networks as data; `angle` `arithmetic` `gateset` `notation` circuits in words and in pictures; `program` `history` from one to the other; `qasm` `stim` `moments` `press` `svg` `tikz` the formats; `draft` `arrange` places for networks without any |
| | `tenkz2.lua` finds the files, `tex` answers LuaLaTeX, `tn` is the command line |

The code follows a few rules, and `tests/style.py` keeps them. A module offers only what another one uses, and a comment
says what that is, so that nobody has to read how it is done. What goes through the whole compiler, the network, its
nodes and their legs, is explained field by field in the heads of `net`, `cell`, `space` and `layout`. A decision is written in one
place: numbers of a drawing in `measure`, looks in `look`, gates in `gateset`, other operations of a circuit in `notation`, options of a picture with their values in `options`, words of a tensor
in `world`. A function fits on a screen, and nothing is a global.

Your own module is a file `tenkz2-NAME.tex` beside your paper (and `tenkz2-NAME.lua` if it computes),
loaded with `\tnuse{NAME}`. The compiler calls it at four stages: `Net.hook('read', f)` when the text is a list of
cells, `'join'` before contraction, `'cross'` to put tensors on wires, `'done'` to read off a meaning. For its work it has
what the network is made of: `Cell.read` makes a tensor of a cell, `Refer.target` finds what `A.right` or `(1,2)` stands for,
`Space.attach` and `Space.join` give legs and contract them, `Line.new` draws a wire.

`\tnlanguage{\flow}{flow}` makes a command `\flow` for pictures with the layout `flow`. That is all if they are written in rows
and lines. If not, `Language.reader('flow', 'option option', f)` gives a function from their lines to rows of `\tn`, as
`tenkz2-tree.lua` does.

`examples/` is for users. `samples/` is for us: redrawn pictures of the literature, which decide what is a
primitive and guard against regressions; `samples/build.py FILE.txt` typesets them, with `--series` each in the sheet of
its source. `tests/networks.txt` records what every sample means, so a change of the compiler that joins other legs is
seen even if the picture still looks fine; `texlua tests/networks.lua --write` accepts new samples. `tests/run.sh` runs
every check, on GitHub in TeX Live 2023, 2024, 2025 and the newest; `tests/lean.sh FTQCLEAN` lets Lean check the
proofs that `tn to lean` writes and write the circuits again.
