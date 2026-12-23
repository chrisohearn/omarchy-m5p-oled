# Steam

Steam is made for Intel processors. On this Mac it runs through FEX, which translates Intel programs, with its own copy of the
graphics driver for them. All of it is installed (`omarchy-steam-fex`, `fex-emu-steam`, `aurora-userpages` and
`mesa-aurora-fex-guest`, since 2026-12-02), and a small Intel program ran in it (agent-run). Still open: nobody has started Steam
itself or a game.

**Try it.** Save your work, then start Steam from the app launcher. The first start downloads a lot. Sign in and start one small
game. Note what you see, how smooth it is, and whether there is sound.

- Intel programs expect memory in pieces of 4 KB; this kernel uses 16 KB. `aurora-userpages` gives them the smaller pieces, so
  the virtual machine that older instructions use (`muvm`) is not needed.
- `mesa-aurora-fex-guest` and `mesa-aurora` must come from the same graphics build; update them together.
- If the picture freezes and the keyboard is dead, hold the power button.
