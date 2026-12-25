#!/bin/sh
# Compile the examples: LuaLaTeX computes the pictures, pdfLaTeX and XeLaTeX read them.  No leg may
# end in front of a tensor that has none there.
root=$(cd "$(dirname "$0")/.." && pwd); out=${1:-$(mktemp -d)}; export TEXINPUTS=".:$root/tex:$root/examples:"
mkdir -p "$out"; cp -r "$root"/examples/*.tex "$root"/examples/files "$out"; cd "$out" || exit 2
# an engine that does not even begin has no log, but says why
run() { $1 -interaction=nonstopmode "$2.tex" >"$2.out" 2>&1; [ -f "$2.log" ] || tail -3 "$2.out"; }
one() {
  run lualatex "$1"; cp "$1.log" "$1.lua.log"
  for e in pdflatex xelatex; do
    mkdir -p $e; cp "$1.tex" "$1.tn" $e/; ( cd $e && run $e "$1"; cp "$1.log" "../$1.$e.log" )
  done
}
for f in *.tex; do one "${f%.tex}" & done; wait
grep -A1 -e "^! " -e "tenkz2 Warning: the leg" ./*.*.log >errors; bad=$?; head -20 errors
missing=$(ls ./*.tex | wc -l); found=$(cat ./*.*.log | grep -c "Output written")
echo "$missing examples, $found of $((3 * missing)) documents"
[ $bad = 1 ] && [ "$found" = $((3 * missing)) ]
