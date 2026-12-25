#!/bin/sh
# What tenkz and Lean tell each other:  tests/lean.sh FTQCLEAN , the folder of FTQCLean after  lake build .
#
#   proofs    Lean accepts the theorems that  tn to lean  writes
#   circuits  lean/Samples.lean  writes the circuits in samples/lean.txt
#   there     the circuits of tests/clifford.tex go to Lean, which draws them, and these pictures go to Lean
#             again; the definitions are the same
#
# This is not a part of run.sh, because Mathlib is large.
cd "$(dirname "$0")/.." || exit 2
[ -d "$1" ] || { echo "usage: tests/lean.sh FTQCLEAN"; exit 2; }
PATH="$PATH:$HOME/.elan/bin"
out=$(mktemp -d); trap 'rm -rf "$out"' EXIT
LEAN_PATH=$(cd "$1" && lake env printenv LEAN_PATH):$out; export LEAN_PATH
version=+$(cat "$1/lean-toolchain")
run() { (cd lean && lean "$version" "$@"); }

proofs() { texlua tex/tn.lua to lean "$1.tex" --copies=1 >"$2.lean" && run "$2.lean" && grep -c '^theorem' "$2.lean"; }
circuits() { run Samples.lean >"$1" && diff "$1" samples/lean.txt >&2 && grep -c '^##' "$1"; }
there() {
  texlua tex/tn.lua to lean tests/clifford.tex >"$1.lean" || return 1
  n=$(grep -c '^def' "$1.lean")
  { echo 'import Picture'; cat "$1.lean"
    for k in $(seq "$n"); do echo "#eval IO.println (Picture.circuit circuit$k)"; done; } >"$1-draw.lean"
  run "$1-draw.lean" >"$1-back.tex" || { cat "$1-back.tex" >&2; return 1; }
  texlua tex/tn.lua to lean "$1-back.tex" | grep -v '^/--' >"$1-back.lean"
  grep -v '^/--' "$1.lean" | diff - "$1-back.lean" >&2 && echo "$n"
}

job() { name=$1; shift; { "$@" >"$out/$name.log" 2>"$out/$name.err" && touch "$out/$name.ok"; } & }
run -o "$out/Picture.olean" Picture.lean || exit 1
for f in examples/blueprint examples/symmetry examples/strings tests/right; do
  job "proofs-${f#*/}" proofs "$f" "$out/${f#*/}"
done
job circuits circuits "$out/circuits"
job there there "$out/there"
wait
bad=0
for f in "$out"/*.log; do
  name=$(basename "$f" .log)
  if [ -f "$out/$name.ok" ]; then echo "ok    $name: $(tail -1 "$f")"
  else bad=1; echo "FAIL  $name"; head -20 "$f" "$out/$name.err"; fi
done
exit $bad
