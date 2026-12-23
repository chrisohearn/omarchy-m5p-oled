#!/bin/bash
# Every script in the repository parses, every JSON file loads, and what gets started by its own name is executable.
set -u
cd "$(dirname "$0")/.." || exit 1
bad=0 n=0
fail() { echo "FAIL $1"; bad=$((bad + 1)); }
while IFS= read -r -d '' f; do
  [ -f "$f" ] || continue
  line=; IFS= read -r line < "$f" 2>/dev/null || true
  case $line in '#!'*) ;; *) line= ;; esac
  case $f:$line in
    *.py:* | *:*python3*) why=$(python3 -I -B -c 'import sys; compile(open(sys.argv[1], encoding="utf-8").read(), sys.argv[1], "exec")' "$f" 2>&1) ;;
    *:*bash* | *.sh:* | */PKGBUILD:*) why=$(bash -n "$f" 2>&1) ;;
    *:*'/sh'*) why=$(sh -n "$f" 2>&1) ;;
    *.json:*) why=$(python3 -I -B -c 'import json, sys; json.load(open(sys.argv[1], encoding="utf-8"))' "$f" 2>&1) ;;
    *) continue ;;
  esac && [ -z "$why" ] || fail "$f does not parse: $why"
  n=$((n + 1))
  case $f in # the kept copies of Omarchy's files, and what makepkg installs, get their mode elsewhere
    patches/* | packaging/plymouth-k114s/* | macos/tools/* | tests/*) continue ;;
  esac
  [ -z "$line" ] || [ -x "$f" ] || fail "$f starts with #! but is not executable"
done < <(git ls-files -z)
echo "syntax: $n files checked, $bad problems"
[ "$bad" = 0 ]
