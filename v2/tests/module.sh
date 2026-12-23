#!/bin/sh
# A user's module beside the paper: a vocabulary and one step of the compiler.
root=$(cd "$(dirname "$0")/.." && pwd); d=$(mktemp -d); trap 'rm -rf "$d"' EXIT; cd "$d" || exit 2
export TEXINPUTS="$root/tex:"
printf '%s\n' '\tntype{spider}{}[shape=round, tint=green]' > tenkz2-zx.tex
printf '%s\n' "require_tenkz('net').hook('done', function(net) texio.write_nl('zx saw ' .. #net.nodes .. ' tensors') end)" > tenkz2-zx.lua
printf '%s\n' '\documentclass{article}\usepackage{tenkz2}\tnuse{zx}\begin{document}' \
  '\tn{ \alpha : spider & \beta : spider \\ \wire \alpha, \beta }\end{document}' > paper.tex
lualatex -interaction=nonstopmode paper.tex > out
if grep -q '^!' out || ! grep -q 'zx saw 2 tensors' out; then cat out; exit 1; fi
echo "a module beside the paper is found and runs"
