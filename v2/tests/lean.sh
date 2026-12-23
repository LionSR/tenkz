#!/bin/sh
# Lean accepts what  tn lean  writes, and  lean/Circuit.lean  writes the circuits in samples/lean.txt :
# tests/lean.sh FTQCLEAN, the folder of FTQCLean after  lake build .
# This is not a part of run.sh, because Mathlib is large.
cd "$(dirname "$0")/.." || exit 2
[ -d "$1" ] || { echo "usage: tests/lean.sh FTQCLEAN"; exit 2; }
PATH="$PATH:$HOME/.elan/bin"
out=$(mktemp -d); trap 'rm -rf "$out"' EXIT
for f in examples/blueprint examples/symmetry examples/strings tests/right; do
  name=$(basename "$f")
  { texlua tex/tn.lua lean "$f.tex" 1 >"$out/$name.lean" &&
    (cd "$1" && lake env lean "$out/$name.lean") >"$out/$name.log" 2>&1 &&
    touch "$out/$name.ok"; } &
done
here=$PWD
(cd "$1" && lake env lean "$here/lean/Circuit.lean") >"$out/circuits" 2>&1 &
wait
bad=0
if cmp -s "$out/circuits" samples/lean.txt; then echo "ok    circuits: $(grep -c '^##' samples/lean.txt) as in samples/lean.txt"
else bad=1; echo "FAIL  circuits"; diff "$out/circuits" samples/lean.txt | head -20; fi
for f in "$out"/*.lean; do
  name=$(basename "$f" .lean)
  if [ -f "$out/$name.ok" ]; then echo "ok    $name: $(grep -c '^theorem' "$f") theorems"
  else bad=1; echo "FAIL  $name"; head -20 "$out/$name.log"; fi
done
exit $bad
