#!/bin/sh
# Pictures as TikZ code:  tn to tikz  writes a document that pdfLaTeX typesets in a folder without tenkz.
cd "$(dirname "$0")/.." || exit 2
dir=$(mktemp -d); trap 'rm -rf "$dir"' EXIT
for f in examples/files/teleport.qasm examples/files/ring.json examples/symmetry.tex examples/dualunitary.tex; do
  name=$(basename "${f%.*}")
  texlua tex/tn.lua to tikz "$f" >"$dir/$name.tex" || { echo "$f is not written as TikZ code"; exit 1; }
  if grep -q 'usepackage.*tenkz\|directlua' "$dir/$name.tex"; then echo "$f still needs tenkz"; exit 1; fi
  (cd "$dir" && pdflatex -halt-on-error -interaction=nonstopmode "$name.tex" >"$name.out") ||
    { echo "$f"; grep -A3 '^!' "$dir/$name.out"; exit 1; }
done
echo "four files as TikZ code, typeset by pdfLaTeX without tenkz"
