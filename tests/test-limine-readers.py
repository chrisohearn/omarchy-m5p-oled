#!/usr/bin/env python3
"""The three tools that read the boot default from limine.conf must agree with Limine, and so with each other:
linux/k114s-boot, linux/r3a-trial/k114s-boot-once and the macOS tool (status, and  default k114s). So must the commands to type
by hand, "The other kernel" in docs/k114s-boot.md; GNU sed and this computer's awk stand in for the ones of macOS. Folders stand in for the EFI
partition; nothing real is read. What Limine does, from its common/lib/config.c and common/menu.c (12.9.6 and 12.11.3): it
drops carriage returns and the blanks and tabs at both ends of a line, takes option names in any case, reads no option below
the first menu entry, and uses the first default_entry."""
import contextlib
import hashlib
import io
import os
import re
import subprocess
import sys
import tempfile

REPO = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, REPO + "/macos/tools")
import k114s_repair as repair  # noqa: E402

A, B = "Omarchy/linux-k114s", "Omarchy/linux-k114s-r3b"
IMAGE = {A: b"kernel A", B: b"kernel B"}
repair.manifest = lambda: {"stage2_sha256": {}, "payload": {}, "original_kernel_sha256": "x", "aura_prefix_bytes": 4,
                           "aura_prefix_sha256": "0" * 64, "uboot_trailer_sha256": "0" * 64}


def menu(above, inside="", change=lambda text: text):
    text = "timeout: 5\n" + above + "/+Omarchy\ncomment: the folder\n"
    for path, data in IMAGE.items():
        name = path.split("/")[1]
        text += "  //%s\n  comment: Kernel version: 7.3.0-%s\n%s  protocol: efi\n  path: boot():/EFI/Linux/omarchy_%s.efi#%s\n" % (
            name, name, inside, name, hashlib.blake2b(data).hexdigest())
    return change(text)


# what the menu is: its text, the kernel entry Limine starts, and whether the tools must be content with it
MENUS = {
    "one ordinary line": (menu("default_entry: %s\n" % B), B, True),
    "an indented line before an ordinary one": (menu("  default_entry: %s\ndefault_entry: %s\n" % (B, A)), B, False),
    "an ordinary line before an indented one": (menu("default_entry: %s\n\tdefault_entry: %s\n" % (B, A)), B, False),
    "the same line twice": (menu("default_entry: %s\n" % B * 2), B, False),
    "blanks and tabs around everything": (menu("default_entry:\t %s\n" % B, change=lambda t: re.sub("(?m)^(.*)$", " \t\\1\t ", t)), B, True),
    "Windows line ends": (menu("default_entry: %s\n" % B, change=lambda t: t.replace("\n", "\r\n")), B, True),
    "a carriage return inside the name": (menu("default\r_entry: %s\ndefault_entry: %s\n" % (B, A)), B, False),
    "another case": (menu("Default_ENTRY: %s\n" % B), B, True),
    "a line only inside an entry": (menu("", "  default_entry: %s\n" % B), None, False),
    "one above the entries, another inside one": (menu("default_entry: %s\n" % B, "  default_entry: %s\n" % A), B, True),
    "a form feed is not a blank": (menu("\fdefault_entry: %s\ndefault_entry: %s\n" % (A, B)), B, True),
    "an index": (menu("default_entry: 3\n"), B, True),
    "a folder": (menu("default_entry: Omarchy\n"), None, False),
    "an entry that is not there": (menu("default_entry: Omarchy/gone\n"), None, False),
    "no value": (menu("default_entry:\n"), None, False),
}


def shell(esp, tool, *arguments):
    run = subprocess.run([*tool, *arguments], capture_output=True, text=True, env={
        "PATH": os.environ["PATH"], "LC_ALL": "C", "K114S_ESP": esp, "K114S_EFIVARS": esp + "/none", "K114S_ETC": esp + "/none",
        "K114S_STATE": esp + "/none", "K114S_BOOTID": "b", "K114S_PREVBOOT": "", "K114S_SYSTEMCTL": "echo masked", "K114S_LIDSLEEP": esp + "/none"})
    return run.stdout + run.stderr


def linux_status(esp):
    said = shell(esp, ["bash", REPO + "/linux/k114s-boot"], "status")
    main = re.search(r"(?m)^  Main +(\S+)", said)
    return main and main[1], "default_entry" not in "".join(re.findall("WARNING.*", said))


def linux_check(esp):
    said = shell(esp, ["sh", REPO + "/linux/r3a-trial/k114s-boot-once"], "check")
    good = re.search(r"(?m)^ok    default_entry is .*, id ([^,]*),", said)
    assert good or re.search("(?m)^BAD   .*default_entry", said), said
    return good and good[1].replace(".", "/", 1), bool(good)


def macos_status(esp):
    said = repair.default_text(open(esp + "/limine.conf", encoding="utf-8", newline="").read())
    kernel = re.search(r"-> (linux-\S+)", said)
    return kernel and "Omarchy/" + kernel[1], bool(kernel) and "PROBLEM" not in said


def macos_default(esp):
    with contextlib.redirect_stdout(io.StringIO()):
        try:
            return repair.main(["k114s_repair.py", "default", "k114s", "--esp-dir", esp]) == 0
        except repair.Stop:
            return False


def on_the_page(begin, end, esp):
    """The blocks of commands between two headings of docs/k114s-boot.md, for GNU tools and the folder ESP."""
    with open(REPO + "/docs/k114s-boot.md", encoding="utf-8") as page:
        part = page.read().split(begin)[1].split(end)[0]
    return ["".join(line[4:] + "\n" for line in block.split("\n") if "diskutil" not in line)
            .replace("sudo ", "").replace("sed -i ''", "sed -i").replace("/Volumes/EFI", esp)
            for block in re.findall(r"(?m)(?:^    .*\n)+", part)]


def by_hand(esp):
    """Change the line, look at it, and if it is not right put it at the top and look again."""
    change, *top = on_the_page("**The other kernel.**", "**The old repair kernel.**", esp)
    said = shell(esp, ["bash", "-c", change]).strip()
    if said != "default_entry: " + B and top:
        shell(esp, ["bash", "-c", top[0]])
        said = shell(esp, ["bash", "-c", change.strip().split("\n")[-1]]).strip()
    return said


def turned(text):
    """The same menu with the other kernel in every default_entry line."""
    swap = {B: A, A: B, ": 3": ": 2"}
    return "\n".join(re.sub("%s|%s|: 3" % (B, A), lambda hit: swap[hit[0]], line) if "_entry" in line.lower() else line for line in text.split("\n"))


def without_defaults(text):
    return [line for line in text.replace("\r", "").split("\n") if "default_entry" not in line.lower()]


failed = []


def check(what, got, want):
    if got != want:
        failed.append(what)
        print("FAIL %s\n  got  %s\n  want %s" % (what, got, want))


with tempfile.TemporaryDirectory() as top:
    for number, (name, (text, starts, content)) in enumerate(MENUS.items()):
        esp = "%s/%d" % (top, number)
        for path, data in {"m1n1/boot.bin": b"b", "m1n1/boot-ctxr.bin": b"s", "vendorfw/manifest.txt": b"m", "limine.conf": text.encode(),
                           **{"EFI/Linux/omarchy_%s.efi" % path.split("/")[1]: data for path, data in IMAGE.items()}}.items():
            os.makedirs(os.path.dirname(esp + "/" + path), exist_ok=True)
            with open(esp + "/" + path, "wb") as stream:
                stream.write(data)
        check("%s: k114s-boot" % name, linux_status(esp), (starts, content))
        # the checker refuses a menu it is not content with, and then names no kernel
        check("%s: k114s-boot-once check" % name, linux_check(esp), (starts if content else None, content))
        check("%s: the macOS tool's status" % name, macos_status(esp), (starts, content))
        # Success must mean that Limine now starts the other kernel. With one line it can, whatever that line says now.
        changed = macos_default(esp)
        check("%s: the macOS tool's  default k114s" % name, changed, content or name in ("a folder", "an entry that is not there", "no value"))
        if changed:
            check("%s: after it, all three" % name, [linux_status(esp), linux_check(esp), macos_status(esp)], [(A, True)] * 3)
        else:
            check("%s: refused, and nothing written" % name, open(esp + "/limine.conf", "rb").read(), text.encode())
        # The way by hand never refuses. What it shows at the end must be true, and no other line may change.
        other = turned(text)
        with open(esp + "/limine.conf", "w", encoding="utf-8", newline="") as stream:
            stream.write(other)
        check("%s: by hand, what the page says you must see" % name, by_hand(esp), "default_entry: " + B)
        check("%s: by hand, what starts then" % name, [linux_status(esp)[0], macos_status(esp)[0]], [B, B])
        check("%s: by hand, the rest of the menu" % name,
              without_defaults(open(esp + "/limine.conf", encoding="utf-8", newline="").read()), without_defaults(other))
        said = shell(esp, ["bash", "-c", on_the_page("**If the Test entry keeps coming back**", "## What P9 checks", esp)[0]])
        entries = [entry[1] for entry in repair.limine_entries(open(esp + "/limine.conf", encoding="utf-8", newline="").read())]
        check("%s: by hand, the Test entry renamed" % name, ["//linux-k114s-off" in said, entries], [True, ["Omarchy", A + "-off", B]])

print("limine.conf readers: %d menus, %d failed checks" % (len(MENUS), len(failed)))
sys.exit(bool(failed))
