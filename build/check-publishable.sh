#!/bin/bash
# Refuse to publish what must stay private. Run before every push:  bash build/check-publishable.sh
# Reads every tracked, staged and new file, and the lines and authors that this branch adds on top of origin/main.
set -u
export LC_ALL=C
cd "$(dirname "$0")/.." || exit 2
bad=0
flag() { echo "check-publishable: $1"; bad=1; }
mapfile -d '' -t files < <({ git ls-files -z; git ls-files -z -o --exclude-standard; } | sort -zu)
(( ${#files[@]} )) || { echo "check-publishable: nothing tracked"; exit 2; }
present=(); for f in "${files[@]}"; do [[ -f $f && ! -L $f ]] && present+=("./$f"); done

# 1. no binaries (kernels, modules, device tree blobs, loader images, firmware, archives) and nothing of Apple's by name
shopt -s nocasematch
for f in "${files[@]}"; do
  case ${f##*/} in
    *.bin|*.ko|*.dtb|*.dtbo|*.efi|*.im4m|*.im4p|*.ipsw|*.img|*.gz|*.zst|*.xz|*.zip|*.pkg|*.dmg|*.cpio|*.tar|*.macho|Image*|*.pyc)
      flag "binary or archive: $f" ;;
    *tpmtfw*|*BuildManifest*) flag "Apple file: $f" ;;
    *.log) flag "log file: $f" ;;
  esac
done
shopt -u nocasematch
while IFS= read -r -d '' f; do flag "larger than 400 kB: $f"; done < <(printf '%s\0' "${present[@]}" | xargs -0 sh -c 'find "$@" -size +400000c -print0' sh)
while IFS= read -r -d '' f; do flag "not a text file: $f"; done < <(printf '%s\0' "${present[@]}" | xargs -0 grep -lZaP '\x00' --)

# 2. no private strings, in the files and in what this branch adds to the history
# an address at one of the usual domains, or the owner's own machine, wherever it stands
near='/Users/[A-Za-z]|/home/[A-Za-z][A-Za-z0-9._-]*|BEGIN [A-Z ]*PRIVATE KEY|gh[opsu]_[A-Za-z0-9]{20,}|github_pat_[A-Za-z0-9_]{20,}|tskey-[a-z]+-[A-Za-z0-9]|sk-ant-[A-Za-z0-9]|AKIA[0-9A-Z]{16}|[A-Za-z0-9][A-Za-z0-9._%+-]*@[A-Za-z0-9-]+\.(me|com|net|org|io)\b|([0-9A-Fa-f]{2}[:-]){5}[0-9A-Fa-f]{2}\b|HmCA-[0-9]|[a-z0-9-]+\.ts\.net\b|\b(10\.[0-9]{1,3}|192\.168|172\.(1[6-9]|2[0-9]|3[01])|100\.(6[4-9]|[7-9][0-9]|1[01][0-9]|12[0-7]))(\.[0-9]{1,3}){2}\b|(cryptdevice=|rd\.luks\.[a-z]+=|root=)(UUID=)?[0-9a-f]{8}-[0-9a-f]{4}-'
# an address at any other domain; other people's patches keep their authors, so not in patches/ or a .patch file
far='[A-Za-z0-9][A-Za-z0-9._%+-]*@[A-Za-z0-9-]+(\.[A-Za-z0-9-]+)*\.[A-Za-z]{2,}\b'
# taken out of a line before it is judged, so that nothing else on that line is let through
safe='s/(noreply@(anthropic|github)\.com|[][A-Za-z0-9._%+-]+@users\.noreply\.github\.com|git@github\.com|[A-Za-z0-9._%+-]+@(localhost|[A-Za-z0-9.-]*\.(invalid|example|service|timer|socket|target))(\.?$|\.?[^A-Za-z0-9.-])|\b(00:){5}00\b|0{8}-0{4}-)//g'
judge() { # PATTERN: reads "place<TAB>line", prints what matches
  sed -E "$safe" | grep -aE "^[^	]*	.*($1)" | cut -c1-200
}
lines() { printf '%s\0' "$@" | xargs -0 grep -naHI -e '' -- | sed -E 's/^([^:]*:[0-9]+):/\1\t/'; }
own=(); others=()
for f in "${present[@]}"; do
  case $f in ./build/check-publishable.sh|./tests/test-check-publishable.sh) ;; ./patches/*|*.patch) others+=("$f") ;; *) own+=("$f") ;; esac
done
if base=$(git merge-base origin/main HEAD 2>/dev/null); then range=("$base..HEAD")
else echo "check-publishable: no origin/main here, so all of the history is read"; range=(HEAD); fi
skip=(':!build/check-publishable.sh' ':!tests/test-check-publishable.sh')
added() { sed -nE 's/^\+([^+]|$)/\1/p' | sed "s/^/$1	/"; }
hits=$({
  { ((${#own[@]})) && lines "${own[@]}"; git log --format='author%x09%ae%ncommitter%x09%ce%nmessage%x09%s' "${range[@]}" --
    git log --format=%b "${range[@]}" -- | sed 's/^/message	/'
    git log -p --format= "${range[@]}" -- . "${skip[@]}" ':!patches' ':!*.patch' | added 'an earlier commit'
    git diff --cached -- . "${skip[@]}" ':!patches' ':!*.patch' | added staged; } | judge "$near|$far"
  { ((${#others[@]})) && lines "${others[@]}"
    git log -p --format= "${range[@]}" -- patches '*.patch' | added 'an earlier commit'
    git diff --cached -- patches '*.patch' | added staged; } | judge "$near"
} 2>/dev/null)
if [[ -n $hits ]]; then echo "$hits" | sort -u | head -40; flag "private-looking strings (above)"; fi

# 3. the owner's own private terms, one extended regex per line, kept outside the repository so the list is never published
deny=${K114S_PUBLISH_DENY:-${XDG_CONFIG_HOME:-$HOME/.config}/omarchy-m5p-oled/publish-deny}
if [[ -r $deny ]]; then
  n=0
  while IFS= read -r p || [[ -n $p ]]; do
    n=$((n + 1))
    case $p in ''|'#'*) continue ;; esac
    echo | grep -E -e "$p" >/dev/null 2>&1; (( $? <= 1 )) || { flag "the local deny list has a line that is not a valid extended regex (line $n)"; continue; }
    h=$({ printf '%s\0' "${present[@]}" | xargs -0 grep -lIE -e "$p" --
          { git log -p --format='%ae %ce %B' "${range[@]}" --; git diff --cached; } | grep -a '^[^-]' | grep -aqE -e "$p" && echo "a commit or staged change"; } 2>/dev/null)
    [[ -z $h ]] || { echo "$h"; flag "a term from the local deny list (line $n) is in the places above"; }
  done < "$deny"
fi
(( bad )) || echo "check-publishable: ok (${#files[@]} files)"
exit $bad
