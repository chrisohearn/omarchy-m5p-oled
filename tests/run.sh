#!/bin/bash
# Run every test that needs neither the Mac nor a kernel tree: tests/run.sh [PART-OF-A-PATH]
#
# A test is any tests/**/test-*.{sh,py,mjs} or test_*.py. It runs from the repository root without arguments, next to
# up to seven others. Exit status 0 is a pass, and 77 means that this computer lacks something the test needs. A test that
# needs an argument or a download has this in its first 15 lines, and is never started here:
#     # run.sh: skip (REASON)
# In CI, tests/run.sh --setup COMMAND [ARGS...] starts the two longest tests while COMMAND installs tools.
# Only the output of failed tests is shown. TEST_TIMEOUT=SECONDS changes the limit for one test.
set -u
cd "$(dirname "$0")/.." || exit 1
out=$(mktemp -d) || exit 1; trap 'rm -rf "$out"' EXIT
export out TEST_TIMEOUT=${TEST_TIMEOUT:-300}

one() { # one TEST: writes "STATUS SECONDS TEST" to a file of its own, and the test's output beside it
  local test=$1 file=$out/${1//\//_} start=$EPOCHREALTIME status
  case $test in
    *.sh) set -- bash "$test" ;;
    *.py) set -- python3 -I -B "$test" ;;
    *.mjs) set -- node "$test" ;;
  esac
  timeout "$TEST_TIMEOUT" "$@" > "$file.log" 2>&1 < /dev/null; status=$?
  awk -v a="$start" -v b="$EPOCHREALTIME" -v s=$status -v t="$test" 'BEGIN { printf "%d %.1f %s\n", s, b - a, t }' > "$file.result"
}
export -f one

setup=()
if [[ ${1:-} == --setup ]]; then
  shift
  (( $# )) || { echo "tests/run.sh: --setup needs a command" >&2; exit 2; }
  setup=("$@"); set --
fi

# The largest files take longest, so they start first.
mapfile -t tests < <(find tests \( -name 'test-*.sh' -o -name 'test-*.py' -o -name 'test-*.mjs' -o -name 'test_*.py' \) -printf '%s %p\n' |
  sort -k1,1nr -k2 | cut -d' ' -f2- | grep -F -- "${1:-}")
jobs=$(nproc); [ "$jobs" -le 8 ] || jobs=8
skipped=(); run=()
for t in "${tests[@]}"; do
  if reason=$(head -n 15 "$t" | grep -m1 '# run.sh: skip'); then skipped+=("$t: ${reason#*skip }"); else run+=("$t"); fi
done
[ ${#run[@]} -gt 0 ] || { echo "tests/run.sh: no test matches '${1:-}'" >&2; exit 2; }

# Feed one worker pool. These two tests use only stock tools. Everything else,
# including newly discovered tests, joins the queue after successful setup.
queue() {
  if (( ! ${#setup[@]} )); then printf '%s\0' "${run[@]}"; return; fi
  local t later=()
  for t in "${run[@]}"; do
    case $t in
      tests/macos/test-promoted-esp.sh|tests/linux/test-omarchy-patches.sh) printf '%s\0' "$t" ;;
      *) later+=("$t") ;;
    esac
  done
  "${setup[@]}" >&2 || { echo "tests/run.sh: tool setup failed" >&2; return 1; }
  if (( ${#later[@]} )); then printf '%s\0' "${later[@]}"; fi
}
set -o pipefail
queue | xargs -r -0 -n1 -P"$jobs" bash -c 'one "$1"' _ || exit 1
failed=0
for t in "${run[@]}"; do
  read -r status _ < "$out/${t//\//_}.result" || status=none
  [ "$status" = 0 ] && continue
  [ "$status" = 77 ] && { skipped+=("$t: $(tail -n 1 "$out/${t//\//_}.log")"); continue; }
  failed=$((failed + 1)); echo "=== FAILED ($status) $t"; tail -n 60 "$out/${t//\//_}.log"
done
[ ${#skipped[@]} = 0 ] || printf 'skipped %s\n' "${skipped[@]}"
echo "slowest: $(cat "$out"/*.result | sort -k2,2nr | head -n 3 | awk '{ printf "%s%s %ss", (NR > 1 ? ", " : ""), $3, $2 }')"
echo "tests/run.sh: $((${#tests[@]} - ${#skipped[@]})) run, $failed failed, ${#skipped[@]} skipped, ${SECONDS}s"
[ "$failed" = 0 ]
