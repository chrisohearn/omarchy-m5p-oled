# Plymouth with a crash fix

Plymouth draws the boot and shutdown screen. Arch's build crashed on about one start in three on this Mac
([issue #262](https://github.com/chrisohearn/omarchy-m5p-oled/issues/262)): when the display driver takes over from the
boot framebuffer, Plymouth frees a keyboard that the splash screen still uses. The Mac runs our own build of Arch's package
with [one patch](../packaging/plymouth-k114s/0001-notify-before-freeing-renderer-keyboard.patch) for that.

    pacman -Q plymouth; pacman -T plymouth-k114s

The second command prints nothing and exits 0 while our build is installed. With Arch's build it prints the name and exits 127.

## When Arch ships a newer Plymouth

Our `26.134.222-3.1` sorts after Arch's `-3` and before `-4`, and nothing holds the package. So an ordinary update to a newer
release replaces our build and rebuilds both K114s boot images. Only the crash fix is lost. Then:

1. Check whether the new release has the fix. If it does, delete [the recipe](../packaging/plymouth-k114s/PKGBUILD) and this
   page.
2. Otherwise start from Arch's new recipe, add the patch and the `provides=(plymouth-k114s)` line, pin the new source commit
   and checksums, and set `pkgrel` to Arch's number plus `.1`.
3. On the Mac, copy `packaging/plymouth-k114s/` to a new empty folder and run `makepkg` there as an ordinary user.
4. Installing it rebuilds both boot images. Follow the package steps in the [nightly runbook](nightly-rollout.md), keep the old
   package for the way back, and run P9 ([what it checks](k114s-boot.md#what-p9-checks)) before you restart.
