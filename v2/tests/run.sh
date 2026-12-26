#!/bin/sh
# Every check of tenkz 2, side by side:  tests/run.sh , or only some:  tests/run.sh style layers check-right
# A line is printed when a check is done.  PYTHON is one that has the packages of requirements.txt .  A check
# that finds something missing ends with 77 and is skipped, but one that was asked for by its name must run.
cd "$(dirname "$0")/.." || exit 2
only=" $* "
log=$(mktemp -d); trap 'rm -rf "$log"' EXIT
job() {
  name=$1; shift
  case "$only" in "  " | *" $name "*) ;; *) return ;; esac
  {
    "$@" >"$log/$name" 2>&1; code=$? last=$(tail -1 "$log/$name" | cut -c1-100)
    if [ $code = 0 ]; then echo "ok    $name: $last"
    elif [ $code = 77 ] && [ "$only" = "  " ]; then echo "skip  $name: $last"
    else touch "$log/$name.bad"; echo "FAIL  $name"; tail -15 "$log/$name"; fi
  } &
}
# An engine without its format file makes it when it is started; several at once would break it, and with
# -output-directory it would be put there.
for engine in lualatex pdflatex xelatex; do
  if command -v $engine >"$log/engine"; then
    (cd "$log" && $engine -interaction=batchmode '\stop') >"$log/engine" 2>&1 || tail -3 "$log/engine"
  fi
done
# wrong.tex holds derivations that must be refused
refused() { texlua tex/tn.lua check tests/wrong.tex | tail -1 | tee /dev/stderr | grep -q '^0 verified'; }
job layers  python3 tests/layers.py
job codes   python3 tests/codes.py
job errors  python3 tests/errors.py
job style   python3 tests/style.py
job plain   python3 tests/plain.py
job names   python3 tests/names.py
job words   texlua tests/words.lua
job told    texlua tests/told.lua
job labels  texlua tests/labels.lua
job legs    texlua tests/legs.lua
job order   texlua tests/order.lua
job declared python3 tests/declared.py
job poses   texlua tests/poses.lua
job angles  texlua tests/angles.lua
job networks texlua tests/networks.lua
job grammar python3 tests/grammar.py
job readme  python3 tests/readme.py
job examples tests/examples.sh
job samples python3 samples/build.py
job series  python3 samples/build.py --series
for k in 1 2 3; do
  job "themes-$k" texlua tests/themes.lua $k 3
  job "picture-$k" texlua tests/picture.lua $k 3
  job "whole-$k" texlua tests/whole.lua $k 3
done
job module  tests/module.sh
job blueprint tests/blueprint.sh
job tikz    tests/tikz.sh
job warnings tests/warnings.sh
job time    python3 tests/time.py
job values  ${PYTHON:-python3} tests/values.py
job exchange ${PYTHON:-python3} tests/exchange.py
job kept    ${PYTHON:-python3} tests/kept.py
job strict  ${PYTHON:-python3} tests/strict.py
job refused refused
for f in examples/blueprint examples/symmetry examples/strings examples/braiding examples/renormalization examples/fundamental examples/dualunitary tests/right tests/braids; do
  job "check-${f#*/}" texlua tex/tn.lua check --strict "$f.tex"
done
wait
set -- "$log"/*.bad
[ ! -e "$1" ]
