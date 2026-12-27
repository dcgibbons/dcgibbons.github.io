---
title: Moria8 on the Commodore 128
date: 2026-12-19 05:00:00 +00:00
type: post
categories: [technology, software engineering, retrocomputing, games]
tags: [commodore-128, 8502, vdc, 6502, retrocomputing, moria, moria8, roguelike]
author: chadwick
---

<figure>
  <img src="/assets/images/moria8-loading-screen-c128.png" alt="Moria8 Commodore 128 loading screen">
  <figcaption><em>Moria8's loading screen for the Commodore 128, rendered for the native 80-column VDC display.</em></figcaption>
</figure>

In [The Story of Moria8][story-of-moria8], I talked about how a childhood
spent squinting at 4-pixel-wide VT52 characters on a Commodore 64 led me to
recreate Moria in assembly for 8-bit machines. I also remember dialing in on
my friend's [Commodore 128][commodore-128] using the excellent
[DesTerm][desterm] terminal program, where real 80 columns finally made VMS
Moria readable at home.

The C64 was where the nostalgia started, but the Commodore 128 is where Moria8
really clicked. It brings a native 80-column display, a 2 MHz CPU, and enough
banked memory to hold the full-size VMS Moria dungeon. Getting there meant
learning plenty of C128 hardware quirks the hard way, and eventually adding
support for two hardware upgrades that let floppy-disk builds run without disk
swaps.

If you want to try the C128 build yourself, head over to [moria8.org][moria8]
or the [GitHub releases][moria8-releases] to grab a ROM cartridge image
(`.crt`) or floppy disk images for the 1541 single-sided 5.25" (`.d64`), 1571
double-sided 5.25" (`.d71`), or 1581 3.5" (`.d81`) drives.

## What Makes the Commodore 128 Different

It's tempting to think of the C128 as a C64 with extra RAM glued on. In C128
native mode, it's a noticeably different machine under the hood:

- **A 2 MHz [MOS 8502][mos-8502] CPU:** In 80-column mode with the VIC-IIe
    display blanked, the 8502 runs at 2 MHz outside of 1 MHz I/O accesses
    (`$D000-$DFFF`). Because the 80-column video chip lives on its own clock
    domain, it doesn't steal bus cycles from the CPU the way the VIC-IIe does.
- **The [MOS 8563/8568 Video Display Controller (VDC)][mos-8563-vdc]:**
    Instead of CPU-mapped screen RAM like `$0400` on the C64, the C128's 80x25
    RGBI display uses its own private video RAM: 16 KB on a stock flat C128,
    or 64 KB on a C128DCR and upgraded machines. Every read or write goes
    indirectly through two registers: `$D600` (register select and ready-bit
    status polling) and `$D601` (data).
- **A custom [Memory Management Unit (MMU)][mos-8722-mmu]:**[^mmu] The MMU
    gives you multiple 64 KB RAM banks controlled via `$FF00`, plus
    configurable common RAM windows (`$D506`). Moria8 runs with `$D506 = $0D`,
    keeping 4 KB of common RAM at both the bottom (`$0000-$0FFF`) and top
    (`$F000-$FFFF`) shared across banks so interrupts, stacks, and
    bank-switching trampolines stay coherent.

All three of those features work well once you design around how the hardware
actually behaves, and they caused plenty of strange bugs early on when I (and
the AI agents) treated the C128 like a wider C64.

Here's the power-on layout from the
[Commodore 128 Programmer's Reference Guide][c128-prg] (Chapter 15). Default
Bank 15 exposes only 16 KB of Bank 0 RAM (`$0000-$3FFF`, leaving 9 KB of free
BASIC/bitmap space at `$1C00-$3FFF`) below BASIC and KERNAL ROMs.

<figure>
  <img src="/assets/images/moria8-c128-default-map.svg" alt="Commodore 128 default power-on memory map showing physical RAM Banks 0 and 1 alongside default Bank 15">
  <figcaption><em>The Commodore 128's default power-on memory map (Bank 15, MMU $FF00 = $00) compared against physical RAM Banks 0 and 1.</em></figcaption>
</figure>

## C64 vs. C128: What Changed for Moria8

With the extra screen width, CPU speed, and banked RAM, the C128 version moves
up to full-scale VMS Moria dimensions:

| Feature | Commodore 64 | Commodore 128 |
| --- | --- | --- |
| Display | 40-col (`38x19` viewport, VIC-II) | 80-col (`78x19` viewport, VDC RGBI) |
| CPU clock | 1 MHz [6510][mos-6510] | 2 MHz [8502][mos-8502] |
| Dungeon map | `80x48` (`3,840 B`) | `198x66` (`13,068 B`, full VMS Moria) |
| Active monsters | `32` | `48` |
| Runtime caching | Disk overlays / [REU][commodore-reu] DMA | Bank 1 + VDC RAM + optional Bank 2 (no REU) |
| Media | `.d64`, `.crt` | `.d64`, `.d71`, `.d81`, 256 KB Magic Desk 128 `.crt` |

On the C64, the game compresses the world into an `80x48` map so it fits
alongside resident code and overlays, and external caching relies on a
[REU][commodore-reu]. On the C128, Moria8 doesn't use a REU at all. Instead,
it leans directly into the machine's built-in banks and VDC RAM, giving you
the full `198x66` dungeon, a wide `78x19` viewport, and up to 48 active
monsters at once. Cartridge builds use Magic Desk 128, a bank-switched C128
cartridge format.

<figure>
  <img src="/assets/images/moria8-c128-gameplay-3.gif" alt="Moria8 arcane combat on deep dungeon levels on the Commodore 128">
  <figcaption><em>Arcane combat across the Commodore 128's native 80-column VDC viewport on deep dungeon levels.</em></figcaption>
</figure>

## Memory Banking and Squeezing Every Byte

The full executable layout lives in
[C128_MEMORY_CONTRACT.md][c128-memory-contract], checked on every build by
[Kick Assembler][kick-assembler] assertions (run through a small wrapper
script because Kick Assembler exits 0 even when an `.assert` fails). At a high
level, the stock 128 KB layout splits work cleanly between Bank 0 and Bank 1:

- **Bank 0 (`$3E`, RAM + I/O):** Hosts the consolidated resident engine
    (`moria128.prg`, kept below `$AF00`), a swappable `$AF00-$CFFF` window
    shared by live gameplay routines (`128.play`) and save/load code
    (`128.persist`), I/O at `$D000-$DFFF`, and the `$E000-$EFFF` overlay
    execution window.
- **Bank 1 (`$7E` with I/O, or `$7F` pure RAM):** Acts as a fast data store
    and overlay cache. It holds the entire `13,068 B` `198x66` live dungeon
    map (`$4000-$730B`), hot overlay caches (`UI`, `HELP`, `ITEMS`, `DISARM`,
    `TOWN`, `DEATH`, and `DUNGEON`), persistent monster recall for all 279
    species, and the full monster catalog: base stats (`128.cat`), extended
    stats (`128.cex`), and Huffman-compressed monster names (`128.cnm`).

<figure>
  <img src="/assets/images/moria8-c128-cpu-banks.svg" alt="Commodore 128 stock 128 KB CPU memory map showing Bank 0 and Bank 1">
  <figcaption><em>Moria8's stock 128 KB C128 memory map across MMU Bank 0 ($3E) and Bank 1 ($7E / $7F pure RAM), with 4 KB bottom and top common RAM shared between them.</em></figcaption>
</figure>

Even with 128 KB of CPU RAM, fitting the full catalog, overlays, and runtime
state meant pulling off a few classic 8-bit space tricks:

### Hiding Data Under I/O and Common RAM

In Bank 1, `$D000-$DFFF` normally shows I/O chips, and `$F000-$FFFF` shows top
common RAM shared with Bank 0. Neither region goes to waste:

- **Bank 1 High Data Window (`$D000-$DFFF`):** Holds the `2,232 B` extended
    monster catalog (`128.cex`) and the message history ring buffer. All reads
    and writes go through tiny helpers tucked into bottom common RAM (below
    `$1000`) that run with interrupts disabled (`SEI`), briefly flip the MMU
    to `$7F` so RAM appears instead of I/O, and restore `$3E` before
    returning.
- **Bank 1 Huffman Corpus (`$F000-$FEEA`):** Separate from the monster names
    in `128.cnm`, a `3,819 B` read-only Huffman corpus for general game and UI
    strings sits in *physical* Bank 1 behind the top-common window. It's
    accessed only by atomic helpers that temporarily drop top common RAM, with
    an NMI bridge vector sitting at `$FFFA-$FFFB` just in case.

### The 16 KB VDC Character-Cell Tail Trick

One of my favorite space-saving tricks in the C128 port is how Moria8 fits
`ITEM.CAT` on a **stock 16 KB VDC** without using any CPU RAM. That catalog
holds all 361 VMS Moria item templates and 55 ego names (`7,478 B` total),
while cartridge `.crt` builds simply read it straight from Magic Desk 128 ROM.

In 80x25 text mode, the VDC lays out character sets across `$2000-$3FFF` (8 KB
for 512 glyphs), allocating **16 bytes per character cell** even though an 8x8
font only uses scanlines `0..7`. That leaves bytes `8..15` of every cell
unused.

On stock 16 KB disk builds, Moria8 splits `ITEM.CAT` across two spots inside
video RAM:

- `ITEM.CAT[0..3839]` (`3,840 B`) sits linearly at `$1100-$1FFF`, just above
    the screen, attributes, and scroll scratch buffer.
- `ITEM.CAT[3840..7477]` (`3,638 B`) tucks into bytes `8..15` of 455 character
    cells in `$2008-$200F`, `$2018-$201F`, and so on (454 full cells plus 6
    bytes of the 455th). It's populated at boot strictly *after* the KERNAL's
    `JDLCHR` font-reload routine so it doesn't get clobbered.

In other words, half of the game's item catalog sits in the blank scanlines
beneath the C128's font.

<figure>
  <img src="/assets/images/moria8-c128-vdc-16k-vs-64k.svg" alt="MOS 8563/8568 VDC video RAM comparison between 16 KB stock and 64 KB upgrade">
  <figcaption><em>Stock 16 KB VDC RAM (packing ITEM.CAT into unused scanline bytes 8–15 of each 16-byte character cell) versus the 64 KB VDC extended cache layout covered below.</em></figcaption>
</figure>

## Making the VDC Fast (Why Moving Left Was 10x Slower)

In [Part 1][story-of-moria8], I mentioned that for months moving *left* on the
C128 was noticeably slower than moving *right*. Here's what was actually
happening inside the 8563 VDC, documented in full in
[C128_PERFORMANCE.md][c128-performance].

The VDC has a handy hardware block-copy mode (Registers 24, 30, 32, and 33)
that shifts viewport rows inside video RAM without sending characters over
`$D601`. When the player moves right, each row shifts left (`dest < src`), and
the block copy finishes cleanly in ~12 ms.

When the player moves left, however, each row shifts *right* (`dest > src`).
Because the 8563 always copies forward from low address to high address, an
overlapping forward copy smears the first byte across the rest of the row. To
avoid corrupting the screen, the original renderer fell back to a full
viewport redraw, taking roughly **150 ms** instead of **12 ms**.

Fixing that, along with two other VDC hotspots, made the C128 feel snappy:

- **256-byte scratch-hop block copy:** Reserve `$1000-$10FF` in VDC RAM as
    scratch space (78 B chars at `$1000`, 78 B attrs at `$1080`). For leftward
    scrolls, each row copies into scratch first and then back out to `dest`,
    eliminating overlap smear completely. That dropped leftward scrolling from
    **~150 ms to ~15 ms**.
- **Row-span burst streaming:** The viewport renderer used to redraw each
    dirty tile one at a time, paying ~400 cycles/cell to reprogram VDC address
    registers over and over. Splitting tile computation from a shared burst
    loop that streams bytes through the VDC data register (Reg 31) with
    auto-increment and inlined `bit $D600` polling dropped it to
    **~45 cycles/cell**.
- **Hardware Block Fill clears:** Full screen clears and single-row clears now
    explicitly force `Reg 24 = $00` (Fill mode, so a leftover Copy bit from
    scrolling can't smear memory) and let the VDC clear exact 2,000-byte or
    80-byte planes directly.

<figure>
  <img src="/assets/images/moria8-c128-gameplay-2.gif" alt="Moria8 80-column VDC dungeon exploration on the Commodore 128">
  <figcaption><em>Fast 80-column VDC scrolling and burst redraws in action on the Commodore 128.</em></figcaption>
</figure>

## Recent Hardware Expansions: 64 KB VDC and 256 KB RAM

In v2.1.0, Moria8 gained automatic detection and caching for both of the
classic C128 hardware upgrades, turning floppy-disk builds from occasional
program-disk swaps into completely swap-free play.

### 64 KB VDC RAM Support

The C128DCR (and upgraded flat C128s) quadruple the VDC's private video RAM
from 16 KB to **64 KB**. At startup, Moria8 configures `Reg 28` bit 4 for
`4164/4464` DRAM mode (making sure that bit survives `JDLCHR` font reloads)
and runs a non-aliasing probe across `$1000`, `$1100`, `$5000`, and `$9000`.

When 64 KB VDC RAM is detected on a disk build, `$4000-$5FFF` always holds a
contiguous copy of `ITEM.CAT` (even when a 256 KB CPU RAM expansion is also
installed), leaving the font scanline tails and `$1100-$1FFF` untouched. When
no 256 KB RAM expansion is present, the remaining space up to `$F3FF` also
caches the cold overlays (startup, chests, home, town storage, and misc
modals), the `LEGALUI` version/license viewer, and both `128.play` and
`128.persist`. Even though VDC RAM goes indirectly over `$D600/$D601`, pulling
a 4 KB overlay out of video RAM is still much faster than spinning up a 1541
or 1571 floppy drive.

### 256 KB Internal MMU RAM Expansion

Commodore's MOS 8722 MMU reserves two bank bits in its internal registers
(`$FF00` bits 7–6) for **four** 64 KB RAM banks, even though the 48-pin chip
only brings out two `/CAS` outputs (`CAS0` and `CAS1`) for Banks 0 and 1. Real
256 KB internal upgrades pair a second parallel 8722 MMU (with remapped data
lines during register writes) so its `/CAS1` output decodes Banks 2 and 3
(`$BE` and `$FE`). [VICE][vice] supports the same 4-bank layout with its
`-c128fullbanks` option.

In fact, this support grew out of a hardware project of my own:
[c128-memory][c128-memory], an open-hardware 256 KB upgrade for the C128
family (also available assembled on [Tindie][c128-memory-tindie]). It builds
on the classic dual-MMU approach pioneered by Marko Mäkelä and Pekka Pessi
(documented on [Zimmers.net][zimmers-256k]) and ytmytm's interleaved-footprint
[`c128-mmu-256k-exp`][ytmytm-256k] riser, pairing the dual-MMU riser with a
drop-in SRAM replacement module so the upgrade is completely reversible: no
lifted resistors, no cut traces, and no soldered bodge wires on the
motherboard.

At boot, a non-destructive two-pass, four-bank isolation probe at `$E000`
(saving and restoring Bank 0/1 `$E000` and IRQ state) checks for four distinct
banks and reports `"256KB (4x64KB Banks)"` on the system info screen. On disk
builds, Moria8 preloads all 26 disk files across Bank 1 and Bank 2 at boot,
putting those same cold overlays, `LEGALUI`, `128.play`, and `128.persist`
straight into physical **Bank 2** (see exact addresses in the diagram below).

<figure>
  <img src="/assets/images/moria8-c128-256k-bank2.svg" alt="Commodore 128 256 KB internal MMU RAM expansion and Bank 2 cache layout">
  <figcaption><em>The 256 KB internal MMU expansion layout (4 x 64 KB banks) showing Bank 2's preload cache and the difference between .crt builds and disk cache tiers.</em></figcaption>
</figure>

Transfers run through fast bottom-common page helpers at roughly 29 cycles per
byte. That eliminates program disk swaps across gameplay, save, load, disk
setup, the `Shift+V` version screen, and retirement. Whenever a machine has
both upgrades, Bank 2 takes priority over 64 KB VDC caching for overlays,
because direct CPU Bank 2 RAM beats indirect VDC I/O every time.

## Parting Thoughts

With the 2 MHz 8502, banked memory, the full `198x66` map, and support for
64 KB VDC and 256 KB RAM upgrades, the C128 has become my favorite way to play
Moria8 on Commodore hardware. It feels like the port I wanted back in 1986
when I was dialing into that VAX/VMS box at 300 baud.

If you're curious about the exact byte maps and test harnesses, both
[C128_MEMORY_CONTRACT.md][c128-memory-contract] and
[C128_PERFORMANCE.md][c128-performance] are in the repo, and you can try the
browser edition anytime at [play.moria8.org][play-moria8].

---

This is part two in the Moria8 series (see
[Part 1: The Story of Moria8][story-of-moria8]). Next up, I'll look at how
Moria8 expanded across nine 8-bit platforms (from the VIC-20 to 8080 and Z80
CP/M) and dig into building and playtesting 8-bit assembly games with AI at
[playtest.moria8.org][playtest-moria8].

*Moria8 is a free, open-source project and c128-memory is an independent
open-hardware project; neither is affiliated with or endorsed by Commodore or
Middle-earth Enterprises.*

[^mmu]: Unlike a modern CPU's virtual-memory MMU with page tables and memory
    protection, the Commodore 128's MOS 8722 MMU is a hardware bank-switching
    and memory-mapping controller: it lets an 8-bit CPU with a 16-bit (64 KB)
    address bus dynamically switch between multiple 64 KB RAM banks, ROMs,
    and I/O windows, and designate shared "common RAM" regions across banks.

[story-of-moria8]: {% post_url 2026-12-18-the-story-of-moria8 %}
[desterm]: https://factorofmatt.com/desterm-128-3
[moria8]: https://moria8.org/
[play-moria8]: https://play.moria8.org/
[playtest-moria8]: https://playtest.moria8.org/
[moria8-releases]: https://github.com/dcgibbons/moria8/releases
[c128-memory-contract]: https://github.com/dcgibbons/moria8/blob/main/docs/C128_MEMORY_CONTRACT.md
[c128-performance]: https://github.com/dcgibbons/moria8/blob/main/docs/C128_PERFORMANCE.md
[commodore-128]: https://en.wikipedia.org/wiki/Commodore_128
[c128-prg]: https://archive.org/details/Commodore_128_Programmers_Reference_Guide_1986_Bantam_Books
[mos-8502]: https://en.wikipedia.org/wiki/MOS_Technology_8502
[mos-8563-vdc]: https://en.wikipedia.org/wiki/MOS_Technology_8563
[mos-8722-mmu]: https://www.c64-wiki.com/wiki/MMU
[mos-6510]: https://en.wikipedia.org/wiki/MOS_Technology_6510
[commodore-reu]: https://www.c64-wiki.com/wiki/Commodore_REU
[kick-assembler]: http://theweb.dk/KickAssembler/
[vice]: https://vice-emu.sourceforge.io/
[c128-memory]: https://github.com/dcgibbons/c128-memory
[c128-memory-tindie]: https://www.tindie.com/stores/chadwicks-retro-fun/
[zimmers-256k]: https://www.zimmers.net/anonftp/pub/cbm/documents/projects/memory/c128/1028/1028.html
[ytmytm-256k]: https://github.com/ytmytm/c128-mmu-256k-exp
