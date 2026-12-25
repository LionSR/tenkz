#!/bin/sh
# Typesets chapters of a blueprint as in print, without the rest of it.  Run it in the folder that has  blueprint/src :
#     PATH/TO/typeset_chapter.sh OUT ch03_single [ch04_x ...]        writes  OUT/chapter.pdf
# References to other chapters are printed as ?? .  Messages about the formulas with tensor networks are shown.
set -e
here=$(cd "$(dirname "$0")" && pwd) source=$(cd blueprint/src && pwd)
out=$1; shift
mkdir -p "$out"; cd "$out"
printf '\\input{chapter/%s}\n' "$@" >chosen.tex
printf '%s\n' '\def\blueprinttitle{Chapter}\def\blueprintcontent{chosen}\input{print}' >chapter.tex
export TEXINPUTS="$PWD:$source:$here:$here/../tex//:$here/../../tex/tenkz//:"
run() { "$1" -interaction=nonstopmode "$2" >run.log || true; }
rm -f chapter-tn*
run xelatex chapter.tex
grep -E -A4 '^!' run.log | head -30 || true
for formulas in chapter-tn*.tnm; do
  [ -f "$formulas" ] || continue
  run lualatex "$formulas"
  grep -q 'Rerun to get\|undefined references' "${formulas%.tnm}.log" && run lualatex "$formulas"
  grep -E -A6 '^!|tenkz2 (Warning|Info: .*step)|Overfull .hbox' "${formulas%.tnm}.log" | sed "s/^/$formulas: /" | head -40 || true
done
run xelatex chapter.tex; run xelatex chapter.tex
grep -E -A4 '^!|No file .*tn|Output written' run.log
