#!/bin/bash
# Test of build/check-publishable.sh in a throwaway repository. No arguments.
set -u
here=$(cd "$(dirname "$0")/.." && pwd); w=$(mktemp -d) || exit 1; trap 'rm -rf -- "$w"' EXIT
export HOME=$w/home K114S_PUBLISH_DENY=$w/deny GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null
r=$w/repo; pass=0; fail=0
g() { git -C "$r" -c user.name=t -c user.email="${AS:-1+t@users.noreply.github.com}" "$@"; }
fresh() {
  rm -rf -- "$r"; mkdir -p "$r/build" "$HOME"; cp "$here/build/check-publishable.sh" "$r/build/"; : > "$w/deny"
  g init -qb main; echo 'plain text' > "$r/README"; g add -A; g commit -qm start; g update-ref refs/remotes/origin/main HEAD
}
check() { # WANTED-EXIT NAME
  local out rc; out=$(bash "$r/build/check-publishable.sh" 2>&1); rc=$?
  if (( rc == $1 )); then pass=$((pass + 1)); else fail=$((fail + 1)); echo "FAIL $2: exit $rc, wanted $1"; echo "${out:0:600}" | sed 's/^/     /'; fi
}
refuse() { fresh; mkdir -p "$(dirname "$r/$2")"; printf "$3" > "$r/$2"; check 1 "$1"; }
allow() { fresh; mkdir -p "$(dirname "$r/$2")"; printf "$3" > "$r/$2"; check 0 "$1"; }

fresh; check 0 'a clean repository'

# every shape of private text, written so that this file does not hold one itself
at=@ u=/home/ m=/Users/
while IFS='|' read -r name text; do refuse "$name" notes.md "see $text here\n"; done <<LIST
address at a usual domain|jane${at}mail.com
address at another domain|jane.doe${at}mail.example-firm.ca
address beside an allowed one|noreply${at}anthropic.com jane${at}mail.com
address beside the script's own name|build/check-publishable.sh jane${at}mail.com
Linux home folder|${u}jane/x
Linux home folder with a dash|${u}jane-doe/x
Linux home folder, capital, no slash after it|${u}Jane
Mac home folder|${m}Jane/x
private network|192.168.4.20
private network, class A|10.1.2.3
Tailscale address|100.101.1.2
Tailscale name|box.tail1234.ts.net
hardware address|a4:b1:c1:00:11:22
hardware address with dashes|a4-b1-c1-00-11-22
disk to unlock|cryptdevice=UUID=0a1b2c3d-1111-2222-3333-444455556666:root
GitHub token|github_pat_0123456789abcdefghijABC
old GitHub token|ghp_0123456789abcdefghijABC
Tailscale key|tskey-auth-k123
Anthropic key|sk-ant-api03
AWS key|AKIA0123456789ABCDEF
private key|BEGIN OPENSSH PRIVATE KEY
LIST
while IFS='|' read -r name text; do allow "$name" notes.md "see $text here\n"; done <<LIST
GitHub noreply address|1+x${at}users.noreply.github.com
clone address|git${at}github.com:a/b
service instance|k114s-bt-address${at}hci0.service
made-up domain|user${at}host.invalid
Python decorator|+${at}contextlib.contextmanager
package version|kmscon 10.1.3-2
empty disk identifier|cryptdevice=UUID=00000000-0000-0000-0000-000000000000:root
empty hardware address|00:00:00:00:00:00
LIST

# file names git quotes, and names that look like options
bad="jane${at}mail.com\n"
for name in $'\xc3\xa9.txt' $'a\tb.txt' $'a\nb.txt' 'a"b.txt' 'a b.txt' -e; do refuse "private text in a file named ${name@Q}" "$name" "$bad"; done
refuse 'binary without a known ending' tool 'ELF\0\1\2'
refuse 'binary with a known ending' x.DTB text
refuse 'kernel image in a folder' dir/Image text
refuse 'Apple file' x/BuildManifest.plist text
refuse 'log file' x/dmesg.log text
fresh; head -c 400001 /dev/zero | tr '\0' a > "$r/large"; check 1 'a file over 400 kB'
allow 'an author at another domain inside a patch' patches/x.patch "From: J <j${at}kernel.dk>\n"
refuse 'an author at a usual domain inside a patch' patches/x.patch "From: J <j${at}mail.com>\n"

# what a push would publish, beyond the files as they are now
fresh; printf "$bad" > "$r/a"; g add a; g commit -qm one; echo ok > "$r/a"; g commit -qam two; check 1 'private text in an earlier commit of the branch'
g update-ref refs/remotes/origin/main HEAD; check 0 'the same text once it is part of origin/main'
fresh; printf "$bad" > "$r/a"; g add a; g commit -qm one; g update-ref refs/remotes/origin/main HEAD; g rm -q a; g commit -qm two; check 0 'removing private text'
fresh; printf "$bad" > "$r/a"; g add a; rm "$r/a"; check 1 'private text that is staged but gone from disk'
fresh; AS="jane${at}mail.com" g commit -q --allow-empty -m one; check 1 'private author address'
fresh; g commit -q --allow-empty -m "from jane${at}mail.com"; check 1 'private text in a commit message'
fresh; g update-ref -d refs/remotes/origin/main; check 0 'no origin/main'
printf "$bad" > "$r/a"; g add a; g commit -qm one; g rm -q a; g commit -qm two; check 1 'no origin/main: the whole history is read'

# the owner's own list
fresh; echo 'my-host' > "$w/deny"; check 0 'a term that is nowhere'
echo 'on my-host' > "$r/a"; check 1 'a term in a file'
g add a; g commit -qm one; g rm -q a; g commit -qm two; check 1 'a term in an earlier commit'
fresh; printf 'my-host' > "$w/deny"; echo 'my-host' > "$r/a"; check 1 'a list without a line end'
fresh; echo '(' > "$w/deny"; check 1 'a term that is not a valid expression'
echo "check-publishable test: $pass passed, $fail failed"
(( fail == 0 ))
