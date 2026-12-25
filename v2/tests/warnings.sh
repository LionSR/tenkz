#!/bin/sh
# A step that does not follow gives a warning while the document is typeset, a right one none.
# So does a leg that ends in front of a tensor without a leg there.
cd "$(dirname "$0")/../examples" || exit 2
dir=$(mktemp -d); trap 'rm -rf "$dir"' EXIT
cat >"$dir/legs.tex" <<'EOT'
\documentclass{article}\usepackage{tenkz2}\begin{document}
\tn{ A : mps & B : mps, left=none } \tn{ A : mps & B : mps } \tn{ A : mps, right=none & B : mps, left=none }
\tn{ A : gate & \\ \bullet & \bullet } \circuit{ H & : none } \tn{ B : mps, left=none & A : mps }
\end{document}
EOT
typeset() { TEXINPUTS=../tex: LUAINPUTS=../tex: lualatex -interaction=nonstopmode -output-directory="$dir" "$1" >/dev/null; }
said() { tr -d '\n' <"$dir/$1.log" | grep -o "tenkz2 $2" | wc -l; }
typeset ../tests/right.tex; typeset ../tests/braids.tex; typeset ../tests/wrong.tex; typeset "$dir/legs.tex"
step='\(the \)\?step'
right=$(($(said right "Warning: $step") + $(said braids "Warning: $step")))
wrong="$(said wrong "Warning: $step") wrong, $(said wrong "Info: $step") not checked"
legs=$(said legs 'Warning: the leg')
# the command line finds as many in the same file
want=$(texlua ../tex/tn.lua check ../tests/wrong.tex | sed -n 's/^0 verified, //p')
echo "warnings: $right in right.tex and braids.tex; $wrong in wrong.tex; $legs of 1 for legs"
[ "$right" = 0 ] && [ "$wrong" = "$want" ] && [ "$legs" = 1 ] && [ -s "$dir/right.tn" ] && [ ! -e right.tn ]
