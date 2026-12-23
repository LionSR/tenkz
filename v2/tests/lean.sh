#!/bin/sh
# Lean accepts what  tn lean  writes:  tests/lean.sh PROJECT, a Lean project with a built Mathlib.
# This is not a part of run.sh, because Mathlib is large.
cd "$(dirname "$0")/.." || exit 2
[ -d "$1" ] || { echo "usage: tests/lean.sh PROJECT"; exit 2; }
PATH="$PATH:$HOME/.elan/bin"
out=$(mktemp -d); trap 'rm -rf "$out"' EXIT
for f in examples/blueprint examples/symmetry examples/strings tests/right; do
  name=$(basename "$f")
  { texlua tex/tn.lua lean "$f.tex" 1 >"$out/$name.lean" &&
    (cd "$1" && lake env lean "$out/$name.lean") >"$out/$name.log" 2>&1 &&
    touch "$out/$name.ok"; } &
done
wait
bad=0
for f in "$out"/*.lean; do
  name=$(basename "$f" .lean)
  if [ -f "$out/$name.ok" ]; then echo "ok    $name: $(grep -c '^theorem' "$f") theorems"
  else bad=1; echo "FAIL  $name"; head -20 "$out/$name.log"; fi
done
exit $bad
