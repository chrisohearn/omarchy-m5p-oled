#!/bin/bash
# Exercise k114s-release's record writes with a fake root and a stub pacman.
# Usage: bash tests/linux/test-r3-uki-publication.sh [LINUX_DIR]
set -u
. "$(dirname "$0")/r3-lib.sh" "${1:-}"
have bsdtar flock iconv python3 || { echo "UKI publication tests: SKIPPED (bsdtar, flock, iconv, python3 required)"; exit 77; }
OLD=7.3.0-1-ARCH
NEW=7.4.4-1-ARCH
REPAIR=EFI/Linux/omarchy_linux-aurora-k114s.efi
STANDARD=EFI/Linux/omarchy_linux-aurora.efi
archive=$BASE/linux-aurora.pkg.tar
mkdir -p "$BASE/archive/usr/lib/modules/$NEW" "$BASE/bin"
printf 'Linux version %s (fixture) #1 SMP\0' "$NEW" > "$BASE/archive/usr/lib/modules/$NEW/vmlinuz"
bsdtar -cf "$archive" -C "$BASE/archive" "usr/lib/modules/$NEW/vmlinuz" || exit 1
printf "stand-in signature\n" > "$archive.sig"
# Only the release tool calls these stubs. No real package manager is invoked.
cat > "$BASE/bin/pacman-stub" <<'SH'
#!/bin/bash
set -euo pipefail
r=$K114S_ROOT
db=$r/var/lib/pacman/local
case " $* " in
  *" -Sp "*) printf 'linux-aurora 2-1\n' ;;
  *" -U "*)
    if [[ ${!#} == "$r"/var/lib/omarchy-k114s/rollback/*/packages/linux-aurora-1-1.pkg.tar.zst ]]; then
      [[ $(cat -- "${!#}") == "old package evidence" ]]
      mv "$db/linux-aurora-2-1" "$db/linux-aurora-1-1"
      sed -i 's/^2-1$/1-1/' "$db/linux-aurora-1-1/desc"
      printf '%s\n' rollback >> "$r/transactions"
      exit 0
    fi
    [[ ${!#} == "$TEST_ARCHIVE" ]] || exit 2
    [[ ! -f $r/refuse-transaction ]] || exit 1
    printf '%s\n' transaction >> "$r/transactions"
    mv "$db/linux-aurora-1-1" "$db/linux-aurora-2-1"
    sed -i 's/^1-1$/2-1/' "$db/linux-aurora-2-1/desc"
    bsdtar -xf "$TEST_ARCHIVE" -C "$r"
    if [[ ! -f $r/fail-hook ]]; then
      python3 -I "$TEST_DIR/mkuki.py" "$r/usr/lib/modules/$TEST_RELEASE/vmlinuz" \
        "$TEST_RELEASE" "$r/boot/efi/EFI/Linux/omarchy_linux-aurora.efi"
    fi ;;
  *) exit 2 ;;
esac
SH
cat > "$BASE/bin/mv" <<'SH'
#!/bin/bash
dest=${!#}
if [[ -n ${BLOCK_RENAME:-} && $dest == "$K114S_ROOT/var/lib/omarchy-k114s/release/$BLOCK_RENAME" ]]; then
  printf 'injected rename failure for %s\n' "$BLOCK_RENAME" >&2
  exit 1
fi
exec /usr/bin/mv "$@"
SH
cat > "$BASE/bin/rm" <<'SH'
#!/bin/bash
dest=${!#}
if [[ -n ${BLOCK_REMOVE:-} && $dest == "$K114S_ROOT/var/lib/omarchy-k114s/release/$BLOCK_REMOVE" ]]; then
  printf 'injected removal failure for %s\n' "$BLOCK_REMOVE" >&2
  exit 1
fi
exec /usr/bin/rm "$@"
SH
chmod +x "$BASE/bin/"*

fake_root() {
  local r=$1 d
  d=$(lib "$r")
  mkdir -p "$d" "$r/boot/efi/EFI/Linux" "$r/boot/efi/m1n1" "$r/var/lib/omarchy-k114s/release" "$r/etc/omarchy-k114s"
  dbpkg "$r" linux-aurora 1-1
  printf 'Linux version %s (fixture) #1 SMP\0' "$OLD" > "$r/boot/efi/$REPAIR"
  printf 'stale UKI\n' > "$r/boot/efi/$STANDARD"
  printf 'standard Stage 2\n' > "$r/boot/efi/m1n1/boot-ctxr.bin"
  cat > "$r/boot/efi/limine.conf" <<'CONF'
default_entry: 1
/Proven
  protocol: efi
  path: boot():/EFI/Linux/omarchy_linux-aurora-k114s.efi
/Candidate
  protocol: efi
  path: boot():/EFI/Linux/omarchy_linux-aurora.efi
CONF
  { printf '\6\0\0\0'; printf '/\%s' "$(printf '%s' "$REPAIR" | tr / '\\')" | iconv -f ascii -t utf-16le; } > "$r/stub-id"
  : > "$r/transactions"
  printf 'linux-aurora\n' > "$d/holds.list"
  printf 'package linux-aurora boot-uki\n' > "$d/release-criteria.conf"
  cat > "$d/k114s-release-check" <<'SH'
#!/bin/bash
set -euo pipefail
mkdir -p "$2"
digest=$(sha256sum "$TEST_ARCHIVE" | cut -d' ' -f1)
verdict=fixed
if [[ -d $K114S_ROOT/var/lib/pacman/local/linux-aurora-2-1 ]]; then verdict=not-fixed; fi
printf 'linux-aurora\tboot-uki\t%s\t1-1\t2-1\tfixture\t%s\t%s\n' "$verdict" "$digest" "$TEST_ARCHIVE" > "$2/verdict.tsv"
SH
  cat > "$d/k114s-recovery-set" <<'SH'
#!/bin/bash
set -euo pipefail
dir=$2
mkdir -p "$dir/packages"
printf 'old package evidence\n' > "$dir/packages/linux-aurora-1-1.pkg.tar.zst"
cp -r "$K114S_ROOT/boot/efi" "$dir/esp"
if [[ -f $K114S_ROOT/etc/m1n1.conf ]]; then
  bsdtar -cf "$dir/extras.tar" -C "$K114S_ROOT" etc/m1n1.conf
fi
(
  cd "$dir"
  files=(esp/limine.conf packages/*.zst)
  [[ ! -f extras.tar ]] || files+=(extras.tar)
  sha256sum "${files[@]}" > SHA256SUMS
)
SH
  chmod +x "$d/k114s-release-check" "$d/k114s-recovery-set"
}
run() {
  env PATH="$BASE/bin:$PATH" K114S_ROOT="$r" K114S_EFI_STUB_ID="$r/stub-id" K114S_UNAME_R="$OLD" \
    K114S_PROC_VERSION="Linux version $OLD (fixture) #1 SMP" K114S_BOOT_ID=fixture01 K114S_ESP_FREE=300000000 K114S_NOTIFY_LOG="$r/notifications" \
    K114S_PACMAN="$BASE/bin/pacman-stub" K114S_SIGCHECK=true TEST_ARCHIVE="$archive" TEST_RELEASE="$NEW" TEST_DIR="$T" \
    bash "$L/k114s-release" "$@" 2>&1
}
failed_without_advice() {
  grep -q "$1" <<< "$out" &&
    ! grep -qiE 'ADDITIONAL boot entry|restart and choose|reboot' <<< "$out" &&
    ! grep -qiE 'ADDITIONAL boot entry|restart and choose|reboot' "$r/notifications" 2>/dev/null
}
today_roll() { awk '$1 == "rollback" { print $2 }' "$1"; }
verified_roll() { (cd "$1" && sha256sum --status -c SHA256SUMS); }

r=$BASE/before; fake_root "$r"; state=$r/var/lib/omarchy-k114s/release
out=$(run mark-known-good); ok "fixture has a proven boot path" "$?" 0
out=$(BLOCK_RENAME=pending-uki run release linux-aurora)
ok "pending rename failure prevents package installation and reboot advice" \
  "$(wc -l < "$r/transactions") $(test -e "$state/trial"; echo $?) $(failed_without_advice 'could not save the pending record'; echo $?)" "0 1 0"
sets=("$r"/var/lib/omarchy-k114s/rollback/*-boot)
ok "pending rename failure reports the intact recovery set" \
  "${#sets[@]} $(grep -Fc "Recovery set: ${sets[0]}" <<< "$out") $(verified_roll "${sets[0]}"; echo $?)" "1 1 0"

r=$BASE/refused; fake_root "$r"; state=$r/var/lib/omarchy-k114s/release
out=$(run mark-known-good); ok "refused-transaction fixture marks its proven path" "$?" 0
touch "$r/refuse-transaction"
out=$(run release linux-aurora)
ok "a refused transaction clears the pending record and leaves the rollback set" \
  "$(test -e "$state/pending-uki"; echo $?) $(test -e "$state/trial"; echo $?) $(find "$r/var/lib/omarchy-k114s/rollback" -name SHA256SUMS | wc -l) $(failed_without_advice 'the transaction did not go through'; echo $?)" "1 1 1 0"

# A failed post-transaction hook leaves a stale image and an installed package.
r=$BASE/trial; fake_root "$r"; state=$r/var/lib/omarchy-k114s/release
out=$(run mark-known-good); ok "fixture marks its proven path" "$?" 0
touch "$r/fail-hook"
out=$(run auto)
pending=$(sum "$state/pending-uki"); rollback=$(today_roll "$state/pending-uki")
ok "auto leaves the failed hook pending with the original rollback" \
  "$(wc -l < "$r/transactions") $(test -s "$state/pending-uki"; echo $?) $(test -e "$state/trial"; echo $?) $(verified_roll "$rollback"; echo $?)" "1 0 1 0"
python3 -I "$T/mkuki.py" "$r/usr/lib/modules/$NEW/vmlinuz" "$NEW" "$r/boot/efi/$STANDARD"
out=$(BLOCK_RENAME=trial run release linux-aurora)
ok "trial rename failure retains pending and rollback without success or reboot advice" \
  "$? $(failed_without_advice 'could not publish the active trial'; echo $?) $(sum "$state/pending-uki") $(test -e "$state/trial"; echo $?) $(verified_roll "$rollback"; echo $?)" "0 0 $pending 1 0"
rm -f -- "$state/trial.new"
mkdir "$state/trial.new"
out=$(run release linux-aurora)
ok "trial record write failure retains pending and suppresses advice" \
  "$(failed_without_advice 'could not publish the active trial'; echo $?) $(test -e "$state/trial"; echo $?) $(sum "$state/pending-uki")" "0 1 $pending"
rmdir "$state/trial.new"
mkdir "$state/trial"
out=$(run release linux-aurora)
ok "a directory at trial cannot silently consume trial.new" \
  "$(failed_without_advice 'could not publish the active trial'; echo $?) $(test -e "$state/trial/trial.new"; echo $?) $(sum "$state/pending-uki")" "0 1 $pending"
rm -r -- "$state/trial" </dev/null
out=$(BLOCK_REMOVE=pending-uki run auto)
ok "failed pending cleanup keeps both records and leaves advice suppressed" \
  "$? $(failed_without_advice 'could not clear the pending record'; echo $?) $(sum "$state/pending-uki") $(today_roll "$state/trial")" "0 0 $pending $rollback"
out=$(run auto)
ok "healthy auto retry clears pending and gives verified advice using the original trial" \
  "$? $(test -e "$state/pending-uki"; echo $?) $(today_roll "$state/trial") $(wc -l < "$r/transactions") $(grep -ci 'restart and choose' <<< "$out")" "0 1 $rollback 1 1"

# A fresh direct release can retry publication without another transaction.
r=$BASE/named; fake_root "$r"; state=$r/var/lib/omarchy-k114s/release
out=$(run mark-known-good); ok "direct release fixture marks its proven path" "$?" 0
out=$(BLOCK_RENAME=trial run release linux-aurora); rc=$?
rollback=$(today_roll "$state/pending-uki")
ok "direct release retains the rollback when publication fails after pacman" \
  "$rc $(failed_without_advice 'could not publish the active trial'; echo $?) $(test -e "$state/trial"; echo $?) $(verified_roll "$rollback"; echo $?)" "0 0 1 0"
out=$(run release linux-aurora)
ok "healthy named retry records the trial with no repeated transaction" \
  "$? $(test -e "$state/pending-uki"; echo $?) $(today_roll "$state/trial") $(wc -l < "$r/transactions") $(grep -c 'ADDITIONAL boot entry' <<< "$out")" "0 1 $rollback 1 1"
# Losing the original recovery set must block a rebuilt candidate before it becomes a trial.
r=$BASE/lost-rollback; fake_root "$r"; state=$r/var/lib/omarchy-k114s/release
run mark-known-good >/dev/null
touch "$r/fail-hook"
out=$(run auto)
pending=$(sum "$state/pending-uki"); rollback=$(today_roll "$state/pending-uki")
python3 -I "$T/mkuki.py" "$r/usr/lib/modules/$NEW/vmlinuz" "$NEW" "$r/boot/efi/$STANDARD"
mv -- "$rollback" "$rollback.aside"
out=$(run release linux-aurora)
ok "missing rollback blocks publication of a healthy rebuilt UKI" \
  "$(failed_without_advice 'rollback set.*unavailable'; echo $?) $(sum "$state/pending-uki") $(test -e "$state/trial"; echo $?)" "0 $pending 1"
mv -- "$rollback.aside" "$rollback"
archive_old=$rollback/packages/linux-aurora-1-1.pkg.tar.zst
cp "$archive_old" "$r/old-archive"
printf 'bad data\n' >> "$archive_old"
out=$(run auto)
ok "corrupt rollback archive blocks automatic publication of the candidate" \
  "$(failed_without_advice 'rollback set.*unavailable'; echo $?) $(sum "$state/pending-uki") $(test -e "$state/trial"; echo $?)" "0 $pending 1"
cp "$r/old-archive" "$archive_old"
out=$(run release linux-aurora)
ok "restoring the original rollback lets release finish without another transaction" \
  "$(verified_roll "$rollback"; echo $?) $(today_roll "$state/trial") $(test -e "$state/pending-uki"; echo $?) $(wc -l < "$r/transactions") $(grep -c 'ADDITIONAL boot entry' <<< "$out")" "0 $rollback 1 1 1"

# If the final pending deletion failed, neither CLI may discard recovery metadata or
# advise booting the old candidate while the installed package version has changed.
r=$BASE/version-drift; fake_root "$r"; state=$r/var/lib/omarchy-k114s/release
run mark-known-good >/dev/null
out=$(BLOCK_REMOVE=pending-uki run auto)
pending=$(sum "$state/pending-uki"); trial=$(sum "$state/trial")
db=$r/var/lib/pacman/local/linux-aurora-2-1/desc
sed -i 's/^2-1$/3-1/' "$db"
for command in auto 'release linux-aurora'; do
  read -ra args <<< "$command"
  out=$(run "${args[@]}")
  ok "$command suppresses stale trial advice and retains both records after package drift" \
    "$(failed_without_advice 'linux-aurora is no longer at 2-1'; echo $?) $(sum "$state/pending-uki") $(sum "$state/trial") $(wc -l < "$r/transactions")" "0 $pending $trial 1"
done
sed -i 's/^3-1$/2-1/' "$db"
rollback=$(today_roll "$state/trial")
mv -- "$rollback" "$rollback.aside"
out=$(run auto)
ok "interrupted publication retains both records while the rollback set is unavailable" \
  "$(failed_without_advice 'rollback set.*unavailable'; echo $?) $(sum "$state/pending-uki") $(sum "$state/trial")" "0 $pending $trial"
mv -- "$rollback.aside" "$rollback"
out=$(run auto)
ok "matching package evidence again permits safe cleanup and verified trial advice" \
  "$(test -e "$state/pending-uki"; echo $?) $(sum "$state/trial") $(grep -ci 'restart and choose' <<< "$out") $(wc -l < "$r/transactions")" "1 $trial 1 1"
: > "$r/notifications"
sed -i 's/^2-1$/3-1/' "$db"
out=$(run release linux-aurora)
ok "new-format active trial checks the recorded package version after cleanup" \
  "$(failed_without_advice 'linux-aurora is no longer at 2-1'; echo $?) $(sum "$state/trial")" "0 $trial"
sed -i '/^kernel_release /d; /^package_version /d' "$state/trial"
out=$(run release linux-aurora)
ok "historical trial without recorded versions retains its existing advice" "$(grep -ci 'restart and choose' <<< "$out")" 1
# A pending-only rollback must validate the extras archive before changing any package.
r=$BASE/abandon-extras; fake_root "$r"; state=$r/var/lib/omarchy-k114s/release
printf '[options]\n' > "$r/etc/pacman.conf"
printf 'saved loader configuration\n' > "$r/etc/m1n1.conf"
config=$(sum "$r/etc/m1n1.conf")
run mark-known-good >/dev/null
touch "$r/fail-hook"
out=$(run auto)
pending=$(sum "$state/pending-uki"); rollback=$(today_roll "$state/pending-uki")
frozen=$r/etc/omarchy-k114s/stage2-frozen
freeze=$(sum "$frozen"); holds_before=$(sum "$r/etc/pacman.conf")
ok "failed hook leaves a pending-only release with manifest-listed extras and Stage 2 frozen" \
  "$(verified_roll "$rollback"; echo $?) $(grep -c '  extras.tar$' "$rollback/SHA256SUMS") $(test -s "$state/pending-uki"; echo $?) $(test -s "$frozen"; echo $?) $(test -e "$state/trial"; echo $?)" "0 1 0 0 1"
mv -- "$rollback/extras.tar" "$r/extras.saved"
rm -- "$r/etc/m1n1.conf" </dev/null
out=$(run auto)
ok "auto asks for the original rollback set to be restored before any retry" \
  "$(failed_without_advice 'Restore the original set at that path before retrying'; echo $?) $(grep -c 'k114s-release abandon' <<< "$out") $(sum "$state/pending-uki")" "0 0 $pending"
out=$(run abandon); rc=$?
ok "abandon refuses missing extras before package, hold, or state mutation" \
  "$rc $(grep -c 'Restore the original set at that path before retrying' <<< "$out") $(wc -l < "$r/transactions") $(test -d "$r/var/lib/pacman/local/linux-aurora-2-1"; echo $?) $(sum "$state/pending-uki") $(sum "$frozen") $(sum "$r/etc/pacman.conf")" \
  "1 1 1 0 $pending $freeze $holds_before"
mv -- "$r/extras.saved" "$rollback/extras.tar"
out=$(run abandon); rc=$?
ok "abandon retry restores the old package and saved config before clearing pending and freeze" \
  "$rc $(grep -c '^rollback$' "$r/transactions") $(test -d "$r/var/lib/pacman/local/linux-aurora-1-1"; echo $?) $(sum "$r/etc/m1n1.conf") $(test -e "$state/pending-uki"; echo $?) $(test -e "$frozen"; echo $?) $(sum "$state/history/${rollback##*/}.abandoned")" \
  "0 1 0 $config 1 1 $pending"
finish "UKI record publication"
