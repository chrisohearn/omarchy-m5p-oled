#!/bin/bash
# Put the K114s sound files in place: a lock on every service that can drive the loudspeakers, and the
# WirePlumber rules. Read docs/r3-audio.md first.
#
#   sudo bash linux/audio/install-audio.sh        install, or repair (safe to repeat)
#   bash linux/audio/install-audio.sh --check     compare the installed files, change nothing
#
# It starts and stops nothing and never creates the owner's marker file. K114S_ROOT is a fake root for tests.
set -euo pipefail
ROOT=${K114S_ROOT:-}
HERE=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
MARKER=/etc/omarchy-k114s/speaker-qualification
say() { echo "install-audio: $*"; }
die() { say "$*" >&2; exit 1; }

# "source destination", one file a line
files() {
  local lock=99-k114s-speaker-guard.conf unit
  for unit in speakersafetyd.service speakerguardd.service speakerguardd-v2.service speakerguardd-v2-provision.service \
    speakerguardd-v2-selfcheck.service speakerguardd-v2-seat.service speakerguardd-v2-seat.path \
    speakerguardd-v2-switchtest.service speakerguardd-v2-sleep.service aurora-speaker-upgrade.service; do
    echo "systemd/$lock /etc/systemd/system/$unit.d/$lock"
  done
  for unit in speakerguardd-v2-graph.service speakerguardd-v2-session.service; do
    echo "systemd/$lock /etc/systemd/user/$unit.d/$lock"
  done
  echo "wireplumber/82-k114-audio.conf /etc/wireplumber/wireplumber.conf.d/82-k114-audio.conf"
}

case ${1:-install} in
  install)
    [[ $(id -u) == 0 || -n $ROOT ]] || die "run with sudo"
    grep -zFxq 'apple,k114s' "${K114S_DT_COMPATIBLE:-/sys/firmware/devicetree/base/compatible}" 2>/dev/null ||
      die "this is not an apple,k114s Mac: nothing installed"
    while read -r src dst; do
      cmp -s "$HERE/$src" "$ROOT$dst" && continue
      install -D -m 0644 "$HERE/$src" "$ROOT$dst"
      say "installed $dst"
    done < <(files)
    [[ -n $ROOT ]] || systemctl daemon-reload
    say "done. Log out and in to load the new files"
    [[ -e $ROOT$MARKER ]] || say "NOTE: $MARKER does not exist, so the loudspeakers stay off (docs/r3-audio.md)"
    ;;
  --check)
    bad=0
    while read -r src dst; do
      cmp -s "$HERE/$src" "$ROOT$dst" || { say "missing or different: $dst"; bad=1; }
    done < <(files)
    [[ -e $ROOT$MARKER ]] || say "NOTE: $MARKER does not exist, so the loudspeakers stay off (docs/r3-audio.md)"
    [[ $bad == 0 ]] || exit 1
    say "every file is in place"
    ;;
  *) die "usage: install-audio.sh [--check]" ;;
esac
