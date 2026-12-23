# Shared by a few tests here. Sourced:  . "$(dirname "$0")/lib.sh" "$LINUX_DIR"
# Gives $L (the linux/ folder), $BASE (a folder that is removed at the end), ok and finish.
L=$(cd "${1:-$(dirname "${BASH_SOURCE[0]}")/../../linux}" && pwd)
pass=0; fail=0
BASE=$(mktemp -d "${TMPDIR:-/tmp}/k114s-test.XXXXXX") || exit 1
trap 'chmod -R u+rwX "$BASE" 2>/dev/null; rm -rf "$BASE"' EXIT
ok() { # ok NAME GOT WANT
  if [ "$2" = "$3" ]; then pass=$((pass+1)); echo "PASS $1"; else fail=$((fail+1)); echo "FAIL $1: got [$2] want [$3]"; fi
}
finish() { echo "$1: $pass passed, $fail failed"; [ "$fail" = 0 ]; }
