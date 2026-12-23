#!/bin/bash
# Software test of k114s-wifi-check.sh with stubbed iw, ip, ping, systemctl and journalctl on PATH
# (no radio, no root, no journal). It proves the script's own logic: band decision, gateway check,
# failure detection and read errors from the kernel and iwd sources, resume windowing and redaction.
set -u
here=$(cd "$(dirname "$0")" && pwd)
t=$(mktemp -d) || exit 1
trap 'rm -rf "$t"' EXIT
fail=0
ok() { echo "ok   $1"; }
bad() { echo "FAIL $1"; fail=1; }
mkdir "$t/bin"

cat >"$t/bin/iw" <<'S'
#!/bin/bash
[[ $* == "dev wlan0 link" && -n ${FAKE_FREQ:-} ]] && printf 'Connected\n\tfreq: %s\n' "$FAKE_FREQ"
exit 0
S
cat >"$t/bin/ip" <<'S'
#!/bin/bash
[[ -n ${FAKE_NO_ROUTE:-} ]] || echo "default via 192.0.2.1 dev wlan0"
S
# Like the real ping, the exit status is 0 as soon as one reply came back.
cat >"$t/bin/ping" <<'S'
#!/bin/bash
n=${FAKE_REPLIES:-3}
printf 'PING 192.0.2.1 (192.0.2.1) 56(84) bytes of data.\n\n--- 192.0.2.1 ping statistics ---\n'
printf '3 packets transmitted, %s received, %s%% packet loss, time 2003ms\n' "$n" "$(( (3 - n) * 100 / 3 ))"
((n > 0))
S
# journalctl stub: -k reads $FAKE_KERNEL, -u iwd reads $FAKE_IWD; files hold "unixtime|text".
# -k together with -u prints nothing, like the real tool. -o short-unix prefixes the time.
cat >"$t/bin/journalctl" <<'S'
#!/bin/bash
k=0 u=0 unix=0 since=0
while (($#)); do
  case $1 in -k) k=1 ;; -u) u=1; shift ;; -o) [[ $2 == short-unix ]] && unix=1; shift ;; --since) since=${2#@}; shift ;; esac
  shift
done
((k && u)) && exit 0
f=$FAKE_KERNEL; ((u)) && f=$FAKE_IWD
[[ -f $f ]] || exit 0
awk -F'|' -v unix=$unix -v since="$since" '$1 >= since { if (unix) printf "%s.0 host kernel: %s\n", $1, $2; else print $2 }' "$f" || exit $?
source=kernel; ((u)) && source=iwd; ((unix)) && source=resume
if [[ ${FAKE_JOURNAL_FAILURE:-} == "$source" ]]; then
  echo 'journal read failed for "HomeNet" 198.51.100.7' >&2
  exit 1
fi
S
echo '#!/bin/bash' >"$t/bin/systemctl"
chmod +x "$t"/bin/*

run() { # mode -> output, rc in $rc
  out=$(PATH="$t/bin:$PATH" "$here/k114s-wifi-check.sh" "$@" 2>&1); rc=$?
}

journal_read_fails() {
  local mode=$1 source=$2 diagnostic=$3
  FAKE_JOURNAL_FAILURE=$source run "$mode"
  if [[ $rc -eq 1 && $out == *"RESULT: FAIL"* && $out == *"FAIL $diagnostic"* &&
        $out != *"no join or firmware failure logged"* && $out != *HomeNet* && $out != *198.51* ]]; then
    ok "$mode fails when the $source journal read fails"
  else
    bad "$mode $source journal read: rc=$rc $out"
  fi
}

export FAKE_KERNEL=$t/kernel FAKE_IWD=$t/iwd
: >"$t/kernel"; : >"$t/iwd"

# 1. 6 GHz link, gateway up, clean journal: PASS
FAKE_FREQ=6115 run 6ghz
[[ $rc -eq 0 && $out == *"RESULT: PASS"* ]] && ok "6 GHz clean passes" || bad "6 GHz pass: rc=$rc $out"
FAKE_FREQ=6115 journal_read_fails 6ghz kernel "could not read the kernel journal this boot"
FAKE_FREQ=6115 journal_read_fails 6ghz iwd "could not read the iwd journal this boot"

# 2. 5 GHz link: FAIL
FAKE_FREQ=5180 run 6ghz
[[ $rc -eq 1 && $out == *"not 6 GHz"* ]] && ok "5 GHz link fails" || bad "5 GHz: rc=$rc"

# 3. a gateway that answers no ping, or only some of them: FAIL
for n in 0 1 2; do
  FAKE_FREQ=6115 FAKE_REPLIES=$n run 6ghz
  [[ $rc -eq 1 && $out == *"FAIL gateway answered $n of 3 pings"* && $out == *"RESULT: FAIL"* ]] &&
    ok "$n of 3 replies fails" || bad "$n of 3 replies: rc=$rc $out"
done
FAKE_FREQ=6115 FAKE_NO_ROUTE=1 run 6ghz
[[ $rc -eq 1 && $out == *"FAIL no default gateway"* ]] && ok "no gateway fails" || bad "no gateway: rc=$rc $out"

# 4. firmware-dead line in the kernel source, and a SAE failure in the iwd source: each FAILs
mac=$(printf "%s:" aa BB cc dd ee ff); mac=${mac%:}  # built at run time: no MAC literal in the source
echo "100|brcmfmac: firmware dead at $mac" >"$t/kernel"
FAKE_FREQ=6115 run 6ghz
[[ $rc -eq 1 && $out == *"1 failure line"* ]] && ok "kernel firmware failure fails" || bad "kernel failure: rc=$rc $out"
[[ $out == *"<mac>"* && $out != *"BB:cc"* ]] && ok "uppercase MAC redacted" || bad "MAC not redacted: $out"
: >"$t/kernel"; echo '100|SAE auth failed for "HomeNet" 198.51.100.7' >"$t/iwd"
FAKE_FREQ=6115 run 6ghz
[[ $rc -eq 1 && $out == *"<ip>"* && $out == *"<name>"* && $out != *HomeNet* && $out != *198.51* ]] && ok "iwd failure fails, name and IP redacted" || bad "iwd failure: rc=$rc $out"
: >"$t/iwd"

# 5. resume: no resume logged is a FAIL
FAKE_FREQ=5180 run resume
[[ $rc -eq 1 && $out == *"no suspend/resume logged"* ]] && ok "no resume fails" || bad "no resume: rc=$rc $out"

# 6. resume: a failure before the resume is ignored, one after it fails
printf '50|wlan reset after firmware crash\n200|PM: suspend exit\n' >"$t/kernel"
FAKE_FREQ=5180 run resume
[[ $rc -eq 0 && $out == *"RESULT: PASS"* ]] && ok "failure before resume ignored" || bad "pre-resume failure: rc=$rc $out"
FAKE_FREQ=5180 journal_read_fails resume resume "could not read the kernel journal for the last resume"
FAKE_FREQ=5180 journal_read_fails resume kernel "could not read the kernel journal since the last resume"
FAKE_FREQ=5180 journal_read_fails resume iwd "could not read the iwd journal since the last resume"
echo "300|firmware timeout" >>"$t/kernel"
FAKE_FREQ=5180 run resume
[[ $rc -eq 1 && $out == *"since the last resume"* ]] && ok "failure after resume fails" || bad "post-resume failure: rc=$rc $out"

# 7. arguments
PATH="$t/bin:$PATH" "$here/k114s-wifi-check.sh" nonsense >/dev/null 2>&1; [[ $? -eq 2 ]] && ok "unknown mode refused" || bad "unknown mode accepted"

[[ $fail -eq 0 ]] && echo "wifi-check test: passed" || echo "wifi-check test: FAILED"
exit $fail
