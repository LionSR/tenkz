#!/bin/sh
# A blueprint of two chapters, for print and, where Python has plasTeX, for the web.  A wrong step stops the web version.
# blueprint.sh web : without plasTeX it fails.
here=$(cd "$(dirname "$0")/.." && pwd)
python=${PYTHON:-python3}
dir=$(mktemp -d); trap 'rm -rf "$dir"' EXIT
mkdir -p "$dir/blueprint/src/chapter" "$dir/blueprint/src/macros"; cd "$dir/blueprint/src" || exit 2
printf '%s\n' '\input{macros/letters}' >macros/common.tex
printf '%s\n' '\newcommand{\C}{\mathbb{C}}' >macros/letters.tex
cat >print.tex <<'EOT'
\documentclass{report}
\usepackage{tnmath}
\input{macros/common}
\begin{document}
\input{\blueprintcontent}
\end{document}
EOT
sed 's/\\blueprintcontent/content/' print.tex >web.tex
printf '\\input{chapter/%s}\n' one two >content.tex
cat >chapter/one.tex <<'EOT'
\chapter{One}
Formulas in front of any declaration:
\begin{tnmath}
  \[ \tn{ A & B } \in \C \]
\end{tnmath}
EOT
cat >chapter/two.tex <<'EOT'
\chapter{Two}
\begin{tntensors}
  \tndeclare{A}{mps, gray}
\end{tntensors}
\begin{tnmath}
  \begin{equation} \tn{ ( & A \\ & \bar A } = \tn{ ( } \label{isometry} \end{equation}
\end{tnmath}
and \tninline { \left\{ \tn{ A } % }
  \right. } twice
\input{chapter/proof}
\section{Numbers}
\begin{equation} a=b \label{eq:first} \end{equation}
\begin{tnmath}
  \begin{gather} \tn{ ( & A \\ & \bar A } = \tn{ ( } \label{eq:second} \\ % \label{eq:old}
  \tn{ A } = \tn{ B } \label{eq:third} \end{gather}
\end{tnmath}
Text cites (\ref{eq:third}).
\begin{tntensors}
\end{tntensors}
\begin{tnmath}
  \[ \tn{ X } \by{\eqref{eq:first}, \eqref{eq:second}, \eqref{eq:fourth}} \tn{ Y } \]
\end{tnmath}
\begin{equation} c=d \label{eq:fourth} \end{equation}
EOT
cat >chapter/proof.tex <<'EOT'
\begin{tnmath}
  \begin{tnproof} \tn{ ( & A & A \\ & \bar A & \bar A } \by{\eqref{isometry}} \tn{ ( & A \\ & \bar A } \by{\eqref{isometry}} \tn{ ( } \end{tnproof}
\end{tnmath}
EOT
cat >chapter/wrong.tex <<'EOT'
\begin{tnmath}
  \begin{tnproof} \tn{ X & Y } \by{} \tn{ Y & X } \end{tnproof}
\end{tnmath}
EOT
fail() { echo "blueprint: $1"; exit 1; }
cd "$dir" || exit 2
python3 "$here/blueprint/check_pictures.py" || fail 'check_pictures.py finds something in a right blueprint'
sed 's/tnproof/align*/; 1i\\\\begin{tntensors}\\\\end{tntensors}' blueprint/src/chapter/proof.tex >apart.tex
python3 "$here/blueprint/check_pictures.py" blueprint/src/chapter/two.tex apart.tex >said && fail 'a letter without use is not found'
grep -q '^two.tex:6: nobody cites isometry' said || { cat said; fail 'check_pictures.py names a wrong place'; }
sed 's/chapter.proof/..\/..\/apart/' blueprint/src/chapter/two.tex >other.tex
python3 "$here/blueprint/check_pictures.py" other.tex apart.tex >said && fail 'a letter of other tensors is not found'
grep -q '^apart.tex:3: a tnmath cites isometry' said || { cat said; fail 'a letter is known behind the next tntensors'; }
cat >several.tex <<'EOT'
\begin{tnmath}
  \[ \tn{ A } = \tn{ B } \label{a} \] \[ \tn{ B } = \tn{ C } \label{b} \] \[ \tn{ A } = \tn{ C } \by{\cref{a, b}} \]
\end{tnmath}
See \tninline{ \tn{ \{ A \} } \ \eqref{a} } and
\cref{eq:first,b}.
EOT
python3 "$here/blueprint/check_pictures.py" several.tex >said && fail 'a letter that the text cites is not found'
[ "$(cat said)" = "several.tex:5: the text cites b, a letter within a tnmath: call it eq:b
1 files, 1 remarks" ] || { cat said; fail 'a citation of several labels is read wrongly'; }
mkdir -p nested; echo 'Nothing.' >nested/several.tex; echo '\input{several}' >all.tex
python3 "$here/blueprint/check_pictures.py" all.tex nested/several.tex several.tex >said
grep -q '^several.tex:5: the text cites b' said || { cat said; fail 'a file of the same name in another folder is taken'; }
# a file that a formula inputs is a part of it, and TeX lets spaces stand before an argument
echo '\[ \tn{ A } = \tn{ B } \label {a} \]' >part.tex
printf '%s\n' '\begin{tnmath}\input{part}\end{tnmath}' '\tninline{ \eqref{a} }' >around.tex
python3 "$here/blueprint/check_pictures.py" around.tex part.tex >said || { cat said; fail 'an \input is not read where it stands'; }
printf '%s\n' '\begin{tnmath} \input part \end{tnmath} \eqref {a}' >around.tex
python3 "$here/blueprint/check_pictures.py" around.tex part.tex >said && fail 'a citation behind an \input is not found'
[ "$(cat said)" = "part.tex:1: nobody cites a : without a number the formula is easier to read
around.tex:1: the text cites a, a letter within a tnmath: call it eq:a
2 files, 2 remarks" ] || { cat said; fail 'a place in or behind an \input is wrong'; }
# only a tnmath is typeset with tenkz 2; what a tntensors declares may hold pictures
printf '%s\n' '\begin{tntensors}\tndefine{\one}{ \tn{ A } }\end{tntensors}' 'Here \tn[trace]{ A } is' '\tninline{ \tn{ A } }.' >apart.tex
python3 "$here/blueprint/check_pictures.py" apart.tex >said && fail 'a picture outside of a tnmath is not found'
[ "$(cat said)" = "apart.tex:2: a picture outside of a tnmath
1 files, 1 remarks" ] || { cat said; fail 'a picture in a tnmath or a tntensors is a wrong one'; }
"$here/blueprint/typeset_chapter.sh" out one two >said 2>&1 || { cat said; fail 'the print version is not set'; }
grep -q 'chapter.pdf (2 pages)' said && ! grep -q 'Warning\|^!' said || { cat said; fail 'the print version is wrong'; }
has() { grep -qF "$2" "out/$1" || fail "$3"; }
has chapter.aux '\newlabel{eq:third}{{2.3}' 'the text does not know the number of an equation in a formula'
has chapter-tn2.aux '\newlabel{eq:third}{{{2.3}}' 'an equation in a formula has a wrong number'
has chapter-tn3.tnm '\tnknown{eq:second}{2.2}' 'a formula does not know the number of an equation in another one'
has chapter-tn3.tnm '\tnknown{eq:fourth}{2.4}' 'a formula does not know the number of an equation in the text'
"$here/blueprint/typeset_chapter.sh" out wrong 2>&1 | grep -q 'tenkz2 Warning' || fail 'a wrong step is not reported'
# the whole text with latexmk, once more after a run that was interrupted while it wrote a formula
sed 's/\\blueprintcontent/content/' blueprint/src/print.tex >blueprint/src/whole.tex
printf '%s\n' '$pdf_mode = 5;' "do '$here/blueprint/latexmkrc' or die;" >blueprint/src/latexmkrc
whole() { (cd blueprint/src && latexmk -interaction=nonstopmode whole.tex) >said 2>&1 || { tail -30 said; fail "$1"; }; }
whole 'latexmk does not set the print version'
(cd blueprint/src; : >whole-tn2.tnm; rm whole-tn1.pdf; echo '\input{macros/common}' >whole-tn1.tnm; echo 'More.' >>chapter/one.tex)
whole 'an interrupted run stops the next one'
grep -q 'end {document}' blueprint/src/whole-tn2.tnm && grep -q '^%PDF' blueprint/src/whole-tn1.pdf ||
  fail 'a formula file that an interruption cut off is not written again'

$python -c 'import plasTeX' 2>said || { [ "$1" = web ] && fail 'there is no plasTeX'; echo 'blueprint: print; no plasTeX for the web'; exit 0; }
cat >web.py <<EOT
import sys
from plasTeX.Compile import run
from plasTeX.Config import defaultConfig
from plasTeX.Renderers.HTML5.Config import addConfig
config = defaultConfig()
addConfig(config)
config["general"]["packages-dirs"] = ["$here/blueprint"]
config["general"]["renderer"] = "HTML5"
config["files"]["directory"] = "../web"
config["files"]["split-level"] = 0
run("web.tex", config)
EOT
web() { (cd blueprint/src && $python ../../web.py) >said 2>&1; }
web || { tail -20 said; fail 'the web version is not set'; }
[ "$(cat blueprint/web/*.html | grep -c '<img src="tnmath/[0-9a-f]*-[1-4].svg"')" = 6 ] || fail 'a picture is missing in the web version'
# plasTeX has 3 for 2.3
number=$(cat blueprint/web/*.html | sed -n 's/.*Text cites (<a href="[^"]*#eq:third">\([^<]*\)<.*/\1/p')
[ "${number##*.}" = 3 ] || fail "the text cites an equation of a formula as '$number' on the web"
cat blueprint/web/*.html | grep -q 'id="eq:third"' || fail 'a citation leads nowhere'
cat blueprint/src/.tnmath/*.tex | grep -q 'tnknown{eq:fourth}{[2.]*4}' || fail 'a formula cites wrong numbers of the text on the web'
[ "$(cat blueprint/web/*.html | grep -c 'twice')" = 1 ] || fail 'a brace in a formula ends the text behind it'
hash() { $python -c "import sys; sys.path[:0] = ['$here/blueprint']; import tnmath, pathlib; print(tnmath.setting(pathlib.Path('blueprint/src')).hex())"; }
before=$(hash); echo '% more' >>blueprint/src/macros/letters.tex
[ "$before" != "$(hash)" ] || fail 'pictures stay the same when a macro changes'
widths=$(cat blueprint/web/*.html | sed -n 's/.*style="--points: \([0-9]*\)[.0-9]*".*/\1/p' | sort -n)
[ "$(echo $widths | cut -d' ' -f1)" -lt 100 ] || fail "pictures are $widths points wide, but A--B is narrow"
printf '%s\n' '\input{chapter/wrong}' >blueprint/src/content.tex
web && fail 'the web version hides a wrong step'
grep -q 'a step does not follow' said || { tail -20 said; fail 'the web version fails for another reason'; }
echo 'blueprint: print and web'
