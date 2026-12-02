# r3g.pr3461 kernel

The 2026-11-30 Backup one-shot passed on the K114s. It used the
[r3g source and config](r3g-kernel.md) plus Wi-Fi PR [#3458](https://github.com/aurora-silicon/linux/pull/3458)
at `625fd0f15687` and Bluetooth PR [#3461](https://github.com/aurora-silicon/linux/pull/3461)
at `0042866636a6`. The kernel release is
`7.3.0-17.v272-18-k114s-r3g-pr3461-ARCH`. The build produced 1,973 modules
and 46 DTBs. The K114s DTB matches r3g byte for byte.

| Package | SHA-256 |
| --- | --- |
| Tested Backup `linux-k114s 7.3.0.r3g.pr3461-1` | `1b115ce4531c1b161de341063d1170ffdfd748371c0992771dcc88fb1e262e36` |
| Promotion Main `linux-k114s-r3b 7.3.0.r3g.pr3461-1` | `bc6e6bff62bb8d06650bdd486ea2558d374a1d3d8e2445d088a2935accb2c375` |
| Promotion Backup `linux-k114s 7.3.0.r3g-1` | `4803ee2c400c845c748b1c7fd12243a55f43b56c4197100cc11e9b46a143dc47` |

The AirPods Pro microphone worked over mSBC, the owner heard a recording
through the AirPods, and A2DP AAC resumed. The trial recorded zero
Bluetooth transport failures, stable Wi-Fi and no new error-priority
kernel lines, GPU events or failed units against Main. See the
[Bluetooth evidence](r3-bluetooth-audio.md) and the [upstream hardware row](https://github.com/aurora-silicon/linux/pull/3461#issuecomment-7290265969).

After the trial, the machine returned to r3g Main and restored r3f Backup.
The owner approved adoption. The offline promotion keeps the tested kernel,
modules, DTBs and config bytes and changes package identity for the slot
move. It keeps Main as the Limine default, gives Backup the proven r3g
payload, and archives the current two packages, UKIs, menu and boot guards.
Promoted on 2026-11-30 (owner's go). The first ordinary Main boot passed every comparison against r3g (Wi-Fi,
Bluetooth, compositor, GPU, 120 Hz panel, camera, ALS, SEP, Touch ID, trackpad, QSPI read-only, speaker gate,
Tailscale; no new failed units, GPU events or kernel errors) and P9 with the new pins.

## Reproduce either package slot

Set `repo` to this repository's checkout. Start with the pinned r3g base and
apply the r3g series followed by the same Centauri mbox used for r3i.
The resulting source tree is `5e6583b9a1e8dd6e044d507b7e6ebda323164279`.

```bash
source "$HOME/k114s-build/env.sh"
src="$B/src/r3g.pr3461"
out="$B/out/r3g.pr3461"
base=2094ccb2a03610eec4362ee3a47f8cf0aeba58e1
git -C "$B/src/linux.git" worktree add --detach "$src" "$base"
mapfile -t series < <(sed '/^#/d; /^$/d' "$repo/patches/linux/r3g.series")
for index in "${!series[@]}"; do
    series[$index]="$repo/patches/linux/${series[index]}"
done
git -C "$src" am "${series[@]}" \
    "$repo/patches/linux/r3i/0032-apple-centauri-wifi-and-headset-audio.patch"
printf -- '-17.v272-18-k114s-r3g-pr3461\n' >"$src/localversion.10-pkgrel"
mkdir -p "$out"
cp "$B/out/r3g/.config" "$out/.config"
cd "$src"
export K114S_LABEL=K114S-R3G-PR3461
kmake O="$out" olddefconfig
kmake O="$out" Image modules dtbs

cd "$repo/packaging/linux-k114s"
K114S_CAND=r3g.pr3461 K114S_SRC="$src" K114S_OUT="$out" makepkg --nodeps --skipinteg
K114S_CAND=r3g.pr3461-main K114S_SRC="$src" K114S_OUT="$out" makepkg --nodeps --skipinteg
```

`r3g.pr3461` produces `linux-k114s 7.3.0.r3g.pr3461-1`.
`r3g.pr3461-main` produces `linux-k114s-r3b 7.3.0.r3g.pr3461-1`.
Run `check-package.sh` for each archive with `"$out/Module.symvers"`
and an installed companion kernel with a different release. See the [subsystem
matrix](matrix.md) for the current boot pair.
