#!/bin/sh
# A user's module beside the paper: a vocabulary and one step of the compiler.
root=$(cd "$(dirname "$0")/.." && pwd); d=$(mktemp -d); trap 'rm -rf "$d"' EXIT; cd "$d" || exit 2
export TEXINPUTS="$root/tex:"
printf '%s\n' '\tntype{spider}{}[shape=round, tint=green]' > tenkz2-mine.tex
printf '%s\n' "require_tenkz('net').hook('done', function(net) texio.write_nl('mine saw ' .. #net.nodes .. ' tensors') end)" > tenkz2-mine.lua
printf '%s\n' '\documentclass{article}\usepackage{tenkz2}\tnuse{mine}\begin{document}' \
  '\tn{ \alpha : spider & \beta : spider \\ \wire \alpha, \beta }\end{document}' > paper.tex
lualatex -interaction=nonstopmode paper.tex > out
if grep -q '^!' out || ! grep -q 'mine saw 2 tensors' out; then cat out; exit 1; fi
echo "a module beside the paper is found and runs"
