#!/bin/bash
# Both installed kernels are upstream plus one local patch. It stops Linux from ever writing the boot
# flash (SPI NOR) of this Mac: the device tree has no flash to write, and the driver's list of flash
# chips it may write does not hold this Mac's chip (JEDEC c8 83 17). The patch touches nothing else, so
# the speaker driver stays as upstream ships it.
# This reads the patch of each kernel named in pins/sources.json, then breaks copies of it to prove
# that a weakened patch is caught.
set -euo pipefail
cd "$(dirname "$0")/.."
exec python3 - <<'PY'
import json, pathlib, re, subprocess, sys

DTS = "arch/arm64/boot/dts/apple/t6050-k114s.dts"
POLICY = "drivers/spi/spi-apple-qspi-policy.h"
FILES = {DTS, POLICY, "drivers/spi/spi-apple-qspi-policy-test.c", "tools/asahi/qspi-nvram-tests.py"}
DTS_ADDS = '/ { aliases { /delete-property/ nvram; }; }; &qspi { status = "disabled"; /delete-node/ flash@0; };'
POLICY_DROPS = "#define APPLE_QSPI_JEDEC_GD25UF64E { 0xc8, 0x83, 0x17 } { APPLE_QSPI_JEDEC_GD25UF64E, 0x800000, 0 },"


def code(diff, sign):
    """The lines a file's diff adds or drops, without comments and extra spaces."""
    lines = [l[1:] for l in diff.splitlines() if l[:1] == sign and l[:3] not in ("+++", "---")]
    text = re.sub(r"/\*.*?\*/", " ", "\n".join(lines), flags=re.S)
    return " ".join(" ".join(l for l in text.splitlines() if not l.lstrip().startswith("*")).split())


def problems(patch):
    diffs = dict(re.findall(r"^diff --git a/(\S+) b/\1\n(.*?)(?=^diff --git |\Z)", patch, re.M | re.S))
    if set(diffs) != FILES:
        yield f"changes {sorted(diffs)}, not exactly {sorted(FILES)}"
    want = {(DTS, "+"): DTS_ADDS, (DTS, "-"): "", (POLICY, "+"): "", (POLICY, "-"): POLICY_DROPS}
    for (path, sign), text in want.items():
        got = code(diffs.get(path, ""), sign)
        if got != text:
            yield f"{path}: '{sign}' code is [{got}], not [{text}]"


failed = 0
in_use = json.loads(pathlib.Path("pins/sources.json").read_text())["in_use"]
for slot in ("kernel", "backup_kernel"):
    series = pathlib.Path(in_use[slot]["plus"])
    names = [l for l in series.read_text().splitlines() if l.strip() and not l.startswith("#")]
    patch = "".join((series.with_suffix("") / n).read_text() for n in names)
    found = list(problems(patch))
    if len(names) != 1:
        found.append(f"{len(names)} patches, not one")
    # git reads the whole patch and rejects a cut-off or miscounted one; nothing is applied.
    git = subprocess.run(["git", "apply", "--numstat"], input=patch, capture_output=True, text=True)
    if git.returncode:
        found.append(git.stderr.strip())
    for f in found:
        print(f"FAIL {slot} ({series}): {f}")
    failed += len(found)

broken = {
    "empty patch": "",
    "flash controller switched on": patch.replace('+\tstatus = "disabled";', '+\tstatus = "okay";'),
    "flash node kept": patch.replace("+\t/delete-node/ flash@0;\n", ""),
    "nvram alias kept": patch.replace("+\t\t/delete-property/ nvram;\n", ""),
    "device tree part commented out": patch.replace("+&qspi {", "+/* &qspi {").replace("flash@0;\n+};", "flash@0;\n+}; */"),
    "chip still on the write list": patch.replace("-\t{ APPLE_QSPI_JEDEC_GD25UF64E,", " \t{ APPLE_QSPI_JEDEC_GD25UF64E,"),
    "another chip added to the write list": patch.replace(f"+++ b/{POLICY}\n", f"+++ b/{POLICY}\n+\t{{ {{ 0xc8, 0x83, 0x17 }}, 0x800000, 0 }},\n"),
    "another board's device tree": patch.replace(DTS, DTS.replace("k114s", "k116s")),
    "speaker driver touched": patch + "diff --git a/sound/soc/apple/macaudio.c b/sound/soc/apple/macaudio.c\n",
}
for what, text in broken.items():
    if text == patch or not list(problems(text)):
        print(f"FAIL not caught: {what}")
        failed += 1

print(f"NOR write protection patch: 2 kernels, {len(broken)} broken copies, {failed} failed")
sys.exit(failed > 0)
PY
