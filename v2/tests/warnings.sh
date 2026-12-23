#!/bin/sh
# A step that does not follow gives a warning while the document is typeset, a right one none.
cd "$(dirname "$0")/../examples" || exit 2
dir=$(mktemp -d); trap 'rm -rf "$dir"' EXIT
count() {
  TEXINPUTS=../tex: LUAINPUTS=../tex: lualatex -interaction=nonstopmode -output-directory="$dir" "$1" >/dev/null
  tr -d '\n' <"$dir/$(basename "$1" .tex).log" | grep -o 'tenkz2 Warning: step' | wc -l
}
right=$(($(count ../tests/right.tex) + $(count ../tests/braids.tex))) wrong=$(count ../tests/wrong.tex)
echo "warnings: $right in right.tex and braids.tex, $wrong in wrong.tex"
[ "$right" = 0 ] && [ "$wrong" = 10 ]
