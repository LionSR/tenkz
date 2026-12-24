#!/bin/sh
# Compile the examples: LuaLaTeX computes the pictures, pdfLaTeX and XeLaTeX read them.  No leg may
# end in front of a tensor that has none there.
root=$(cd "$(dirname "$0")/.." && pwd); out=${1:-$(mktemp -d)}; export TEXINPUTS=".:$root/tex:$root/examples:"
mkdir -p "$out"; cp -r "$root"/examples/*.tex "$root"/examples/files "$out"; cd "$out" || exit 2
one() {
  lualatex -interaction=nonstopmode "$1.tex" >/dev/null 2>&1
  cp "$1.log" "$1.lua.log"
  for e in pdflatex xelatex; do mkdir -p $e; cp "$1.tex" "$1.tn" $e/; ( cd $e && $e -interaction=nonstopmode "$1.tex" >/dev/null 2>&1; cp "$1.log" "../$1.$e.log" ); done
}
for f in *.tex; do one "${f%.tex}" & done; wait
grep -A1 -e "^! " -e "tenkz2 Warning: the leg" ./*.*.log >errors; bad=$?; head -20 errors
missing=$(ls ./*.tex | wc -l); found=$(cat ./*.*.log | grep -c "Output written")
echo "$missing examples, $found of $((3 * missing)) documents"
[ $bad = 1 ] && [ "$found" = $((3 * missing)) ]
