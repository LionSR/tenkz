#!/bin/sh
# Typesets chapters of a blueprint as in print, without the rest of it.  Run it in the folder that has  blueprint/src :
#     PATH/TO/typeset_chapter.sh OUT ch03_single [ch04_x ...]        writes  OUT/chapter.pdf
# References to other chapters are printed as ?? .  Messages about the formulas with tensor networks are shown.
# With the same OUT only the formulas that have changed are set again.
set -e
here=$(cd "$(dirname "$0")" && pwd) source=$(cd blueprint/src && pwd)
out=$1; shift
mkdir -p "$out"; cd "$out"
printf '\\input{chapter/%s}\n' "$@" >chosen.tex
printf '%s\n' '\def\blueprinttitle{Chapter}\def\blueprintcontent{chosen}\input{print}' >chapter.tex
export TEXINPUTS="$PWD:$source:$here:$here/../tex//:$here/../../tex/tenkz//:"
run() { "$1" -interaction=nonstopmode "$2" >run.log || true; }
# NAME.set  is the text that  NAME.pdf  shows
cat >formula.sh <<'EOT'
name=${1%.tnm}
cmp -s "$1" "$name.set" && [ -z "$(find "$2/macros/common.tex" "$3" -type f -newer "$name.pdf")" ] && exit 0
for time in 1 2; do
  lualatex -interaction=nonstopmode "$1" >/dev/null || true
  grep -q 'Rerun to get\|undefined references' "$name.log" || break
done
cp "$1" "$name.set"
EOT
formulas() { ls | grep 'chapter-tn[0-9]*\.tnm$' | xargs -r -P4 -I{} sh formula.sh {} "$source" "$here/.."; }
rm -f chapter-tn*.tnm
run xelatex chapter.tex
grep -E -A4 '^!' run.log | head -30 || true
formulas
run xelatex chapter.tex
formulas                                         # now the numbers of the equations that they cite are known
for name in $(ls | sed -n 's/^\(chapter-tn[0-9]*\)\.tnm$/\1/p'); do
  grep -E -A6 '^!|tenkz2 (Warning|Info: .*step)|Overfull .hbox' "$name.log" | sed "s/^/$name: /" | head -40 || true
done
run xelatex chapter.tex
grep -E -A4 '^!|No file .*tn|Output written' run.log
