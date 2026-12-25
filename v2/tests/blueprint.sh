#!/bin/sh
# A blueprint of two chapters, for print and, where Python has plasTeX, for the web.  A wrong step stops the web version.
# blueprint.sh web : without plasTeX it fails.
here=$(cd "$(dirname "$0")/.." && pwd)
python=${PYTHON:-python3}
dir=$(mktemp -d); trap 'rm -rf "$dir"' EXIT
mkdir -p "$dir/blueprint/src/chapter" "$dir/blueprint/src/macros"; cd "$dir/blueprint/src" || exit 2
printf '%s\n' '\newcommand{\C}{\mathbb{C}}' >macros/common.tex
cat >print.tex <<'EOT'
\documentclass{report}
\usepackage{amsmath,tnmath}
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
and twice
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
"$here/blueprint/typeset_chapter.sh" out one two >said 2>&1 || { cat said; fail 'the print version is not set'; }
grep -q 'chapter.pdf (2 pages)' said && ! grep -q 'Warning\|^!' said || { cat said; fail 'the print version is wrong'; }
"$here/blueprint/typeset_chapter.sh" out wrong 2>&1 | grep -q 'tenkz2 Warning' || fail 'a wrong step is not reported'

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
[ "$(cat blueprint/web/*.html | grep -c '<img src="tnmath/[0-9a-f]*-[12].svg"')" = 3 ] || fail 'a picture is missing in the web version'
widths=$(cat blueprint/web/*.html | sed -n 's/.*style="--points: \([0-9]*\)[.0-9]*".*/\1/p' | sort -n)
[ "$(echo $widths | cut -d' ' -f1)" -lt 100 ] || fail "pictures are $widths points wide, but A--B is narrow"
printf '%s\n' '\input{chapter/wrong}' >blueprint/src/content.tex
web && fail 'the web version hides a wrong step'
grep -q 'a step of a proof does not follow' said || { tail -20 said; fail 'the web version fails for another reason'; }
echo 'blueprint: print and web'
