#!/bin/sh
# A step that does not follow gives a warning while the document is typeset, a right one none.
# So does a picture that can hardly mean what it shows, and only that; the command line says the same.
cd "$(dirname "$0")/../examples" || exit 2
dir=$(mktemp -d); trap 'rm -rf "$dir"' EXIT
cat >"$dir/doubts.tex" <<'EOT'
\documentclass{article}\usepackage{tenkz2}\begin{document}
\tndeclare{C_x}{gate, wide=2}
\tn{ A : mps & B : mps, left=none }
\tn{ A & \bullet \\ B & \bullet }
\tn{ C_x & \\ C_y & }
\tn{ |x\rangle \\ \langle x| }
\tn[trace]{ A : mps & \bullet : up, down }
\circuit{ & \oplus & \\ & H & }
$ \tn{ A : mps & B : mps } \tn{ A : mps, right=none & B : mps, left=none } \tn{ A & \bullet : down \\ B & \bullet }
\tndefine{\tree}{ A : mps } \tn{ \tree } \tn{ C_x & \\ C_x^\dagger & } \tn{ |x\rangle : up \\ \langle x| : down } \tn{ \langle x| \\ |x\rangle }
\tn[downward]{ |x\rangle \\ \langle x| } \tn{ - & \bullet : right=none \\ & } $
\tn{ A : gate \\ \bullet : right } \circuit{ H & : none } \tn{ B : mps, left=none & A : mps } \tn[trace]{ A : mps & B : mps }
\end{document}
EOT
typeset() { TEXINPUTS=../tex: LUAINPUTS=../tex: lualatex -interaction=nonstopmode -output-directory="$dir" "$1" >/dev/null; }
said() { tr -d '\n' <"$dir/$1.log" | grep -o "tenkz2 $2" | wc -l; }
typeset ../tests/right.tex; typeset ../tests/braids.tex; typeset ../tests/wrong.tex; typeset "$dir/doubts.tex"
step='\(the \)\?step'
right=$(($(said right "Warning: $step") + $(said braids "Warning: $step")))
wrong="$(said wrong "Warning: $step") wrong, $(said wrong "Info: $step") not checked"
doubts=$(said doubts Warning:)
printed=$(texlua ../tex/tn.lua check "$dir/doubts.tex" | grep -c 'doubts.tex:[3-8]  ')
# the command line finds as many in the same file
want=$(texlua ../tex/tn.lua check ../tests/wrong.tex | sed -n 's/^0 verified, //p')
echo "warnings: $right in right.tex and braids.tex; $wrong in wrong.tex; $doubts of 6 doubts, $printed on the command line"
[ "$right" = 0 ] && [ "$wrong" = "$want" ] && [ "$doubts" = 6 ] && [ "$printed" = 6 ] && [ -s "$dir/right.tn" ] && [ ! -e right.tn ]
