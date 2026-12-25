#!/bin/sh
# Files of a user beside the paper: a module, with a vocabulary and one step of the compiler, and a style
# sheet with a shape of its own, named by one picture only.  pdfLaTeX finds the sheet too.
root=$(cd "$(dirname "$0")/.." && pwd); d=$(mktemp -d); trap 'rm -rf "$d"' EXIT; cd "$d" || exit 2
export TEXINPUTS=".:$root/tex:"
printf '%s\n' '\tntype{spider}{}[shape=round, tint=green]' > tenkz2-mine.tex
printf '%s\n' "require_tenkz('net').hook('done', function(net) texio.write_nl('mine saw ' .. #net.nodes .. ' tensors') end)" > tenkz2-mine.lua
printf '%s\n' '\tnshape{kite}{\typeout{a kite is drawn}\path[tnshape] (0,.6)--(.8,0)--(0,-.6)--(-.8,0)--cycle;}' '' \
  '\tntheme{mine}{theme=ink, matrix[kite]}' > tenkz2-theme-mine.tex
printf '%s\n' '\documentclass{article}\usepackage{tenkz2}\tnuse{mine}\begin{document}' \
  '\tn{ \alpha : spider & \beta : spider \\ \wire \alpha, \beta }' \
  '\[ \tn[theme=mine]{ A } = \tn[theme=mine]{ B } = \tn{ B } \]\end{document}' > paper.tex
lualatex -interaction=nonstopmode paper.tex > out && pdflatex -interaction=nonstopmode paper.tex > out2
if grep -q '^!' out out2 || ! grep -q 'mine saw 2 tensors' out ||
   [ "$(cat out out2 | grep -c 'a kite is drawn')" != 4 ]; then cat out out2; exit 1; fi
echo "a module and a style sheet beside the paper are found"
