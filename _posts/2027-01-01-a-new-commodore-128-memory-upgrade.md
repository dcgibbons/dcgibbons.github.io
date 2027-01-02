---
title: A New Commodore 128 Memory Upgrade
date: 2027-01-01 17:00:00 -06:00
type: post
categories: [technology, hardware engineering, retrocomputing]
tags: [commodore-128, c128dcr, mmu, sram, open-hardware, retrocomputing, moria8]
author: chadwick
---

<figure>
  <img src="/assets/images/c128-memory-dcr-installed.jpg" alt="Commodore 128DCR motherboard powered on with the v1.1 256 KB SRAM module and dual-MMU riser installed">
  <figcaption><em>A Commodore 128DCR running with the v1.1 256 KB SRAM module (bottom left, PWR and 256K LEDs lit) and discrete-logic dual-MMU riser (top right, carrying two MOS 8722R2 chips), linked by a single keyed cable.</em></figcaption>
</figure>

I've released [`c128-memory`][c128-memory], an MIT-licensed open-hardware
256 KB internal RAM upgrade for the Commodore 128 family. Both the **Commodore
128DCR** and **flat Commodore 128 / plastic C128D** versions are available
now: Gerbers, BOMs, schematics, and logic files are on [GitHub][c128-memory],
and assembled boards are listed in my [Tindie store][tindie-store].

The project grew out of wanting to add 256 KB support to
[Moria8 on the Commodore 128][c128-post]. I wanted a clean, reversible way to
put four full 64 KB banks inside a stock machine without heavy motherboard
modifications.

## No Cut Traces or Bodge Wires

The Commodore 128's MOS 8722 MMU can already address four 64 KB RAM banks,
even though Commodore only wired two (Banks 0 and 1) to the bus. In the late
1980s and 1990s, Marko Mäkelä and Pekka Pessi showed how a second MMU wired in
parallel with a remapped data bus can decode Banks 2 and 3 (documented on
[Zimmers.net][zimmers-256k]). Years later, [ytmytm][ytmytm] modernized the
mechanical side with [`c128-mmu-256k-exp`][ytmytm-256k], using an interleaved
footprint to squeeze two 48-pin DIP MMUs into the C128's tight socket area.

Both earlier approaches still required invasive board mods: lifting resistors
`R29`/`R30`, tapping logic ICs, and running loose wires to the DRAM sockets.
The `c128-memory` project pairs that interleaved dual-MMU riser with a drop-in
low-power SRAM replacement module linked by one keyed 2-pin JST-PH cable
(`BANK_HI` and `GND`). There are no cut traces, no lifted legs, and no bodge
wires. Once the DRAM positions are socketed (on boards where Commodore
soldered them directly), the modules plug straight in and revert cleanly to
stock. If you unplug the cable, the SRAM module automatically falls back to a
stock 128 KB replacement.

## The Original C128, C128D, and C128DCR

At the start of this project, my daily driver C128 was a C128DCR model. This
is a desktop ("pizza box") design with a metal case. The CR stands for cost
reduced, and it was designed by Commodore to minimize production costs on
their end. This means a single PCB for both the computer and internal 1571
drive, and reductions in the number of integrated circuits. Specifically, the
C128DCR only has 4 `41464/4464` DRAM chips instead of the 16 `4164` DRAM
chips used on the original C128.

Starting with the C128DCR made sense - there were fewer DRAM chips to remove
from the motherboard and fewer sockets to align for the new memory PCB. This
is an important facet of this design (and a common technique for most C128
memory upgrade boards) - the new memory board uses the same DRAM footprint as
the original DRAM, but instead of multiple ICs is now a single PCB.

While this simplifies the board design, it does make assembly more difficult
as pin headers and sockets must be precisely aligned. Luckily, we don't need
to plug into every single DRAM socket. On the C128DCR, only the two outer
DRAM sockets are used - `U38` and `U41`. This is because DRAM is organized
into an array by bits, and most of the signals between sockets are shared.

This technique is even more important on the C128 flat and the C128D. Plugging
the upgrade board into all 16 DRAM sockets at once would be a huge hassle, and
error prone. Instead, we are able to use full sockets at the 4 corners, so
`U46`, `U53`, `U38`, and `U45`. Then, to get all the signals we need, we only
need the left row of pins (pins 9-16) on `U39-U44`. On the flat C128 (and
plastic C128D), installation also requires removing the metal RF shield and
gently tilting capacitors `C38-C45` down slightly for clearance under the
board.

<figure>
  <img src="/assets/images/c128-memory-underside-pins.jpg" alt="Underside of the dual-MMU riser and flat Commodore 128 256 KB SRAM board showing the pin-header layout">
  <figcaption><em>Underside of the shared dual-MMU riser (top) and flat Commodore 128 / C128D SRAM module (bottom), showing the four full 16-pin corner headers (U38, U45, U46, U53) and single 8-pin strips along U39-U44.</em></figcaption>
</figure>

## Bugs Fixed From Earlier Designs

Re-engineering and simulating the earlier dual-MMU designs turned up a few
subtle problems worth fixing:

- **Page relocation (`$D507`/`$D509`):** Earlier GAL equations remapped data
    bit 6 to bit 7 on every register except `$D505`. Exempting `P0L` and `P1L`
    prevents relocating zero page or the stack from selecting the wrong bank
    pair.
- **Read-cycle bus contention:** Earlier remap outputs stayed driven even
    during CPU reads. Tri-stating them when reading (`/OE = !R/W`) stops the
    second MMU from fighting the remap circuit.
- **Secondary MMU control pins:** Auxiliary outputs (`/Z80EN`, `/FSDIR`,
    `MS3`) are left open on the second MMU per the C128 Programmer's Reference
    Guide so it acts strictly as a secondary bank decoder.
- **Deterministic SRAM write timing:** Rather than relying on cascaded CMOS
    gate delays, the SRAM module uses a passive RC delay (`680 ohm` / `33 pF`)
    feeding a `74LVC1G17` Schmitt trigger for a guaranteed `>= 13 ns` address
    setup margin before `/WE`.

## From v1.0 (GAL) to v1.1 (Discrete Logic and LEDs)

The first hardware-verified revision (v1.0) used a socketed DIP-20 `ATF16V8B`
GAL on the MMU riser. That worked well, but it meant sourcing a programmable
logic chip and flashing a JEDEC file with a programmer for every build.

In v1.1, I replaced the GAL with four standard SMD 74-series logic ICs: an
`SN74AHCT04` inverter, two `SN74ACT153` dual multiplexers for register decode
and `D0`/`D6` remapping, and a `74AHCT125` tri-state buffer that only drives
during writes (exhaustively verified across all 512 input combinations). That
eliminates the chip programmer step completely, and the v1.0 GAL equations
remain in the repo as reference.

The v1.1 riser and both SRAM boards also add low-current status LEDs:

- **MMU riser:** `PWR` (green, `+5V`).
- **SRAM boards:** `PWR` (green, `+5V`), `WR` (yellow, active-low `/WE`
    writes), and `256K` (white, active-low `A17` when Banks 2 or 3 are
    selected).

The LEDs were a little brighter than I would like, so the next revision of the
board will lower the levels slightly.

## Why a 512 KB SRAM Chip for a 256 KB Upgrade?

If you look closely at the board photos, you'll spot a `CY62148ELL` static
RAM IC, which is a 512 KB (`512K x 8`) chip even though the upgrade exposes
256 KB.

The short answer is parts availability and MMU architecture. Modern 5V 512 KB
parallel SRAMs in SOIC-32 are cheaper and much easier to source (including as
stocked fab parts) than 256 KB parts, so the board simply ties the top
address pin (`A18`) high and uses half the chip.

On the C128 side, the MOS 8722 MMU only has two RAM bank-select bits in its
configuration registers, capping native MMU banking at four 64 KB banks
(256 KB). Using all 512 KB would require a non-standard banking register
outside the 8722's design and break compatibility with standard 256 KB C128
software.

## Assembly Trials and Tribulations

To save costs on the initial prototype version of the board, I did not have
the manufacturer install the SRAM chip onto the board. Those are relatively
easy to hand solder and it was a significant cost savings for an unproven
design. I also limited the number of pins on the `U41` side of the board to
make room for the JST-PH connector. And, of course, none of the headers were
installed by the manufacturer either.

These choices made sense in the design phase, but after assembling a handful
of boards I quickly changed my mind. For the v1.1 revision of the C128DCR
board, I switched to an LCSC-stocked `CY62148ELL` SRAM so the fab installs it
directly, moved to an SMD side-entry JST-PH connector, and extended the PCB
slightly so `J1` clears the full `U41` pin header cleanly. Every
surface-mount part is now turnkey assembled at the fab, leaving only the pin
and socket strips to hand-solder.

Pin header choices have proven to be a tricky set of trade-offs. The first
boards I assembled all used `0.025"` square header pins. While these do work,
they are rough on the single-wipe sockets Commodore used on these boards.

I've been using round machined male pin strips (such as Mill-Max) since then.
They are much gentler on sockets, and pairing them with **dual-wipe DIP
sockets** on the motherboard keeps extraction force much lower than
machined-into-machined so you don't bend pins on removal. I'm replacing
single-wipe sockets on my C128s with dual-wipe sockets as needed, though I
know that isn't always ideal for end users.

### Removing DRAM and Adding Sockets

The real gotcha to this upgrade is that Commodore tended not to use sockets
for the DRAM chips in C128 systems. Since the DRAM is soldered directly onto
the motherboard, the chips must be removed and sockets added.

Removing any chip from an old motherboard is a risky endeavor. Even if you are
meticulous in how you remove ICs, the risk of a lifted trace or pad is a real
concern. I've managed to do this on both my C128DCR and my C128 flat, even
working slowly with a Hakko desoldering gun and hot air. This is a soldering
skill issue, so end users should consider this carefully if they are not
comfortable with this type of desoldering work.

<figure>
  <img src="/assets/images/c128-dram-lifted-traces.jpg" alt="Flat Commodore 128 motherboard showing lifted traces and pad damage after removing original DRAM chips at U48, U49, U50, U40, and U41">
  <figcaption><em>A flat Commodore 128 motherboard with trace and pad damage from desoldering the original DRAM chips at U48, U49, U50, U40, and U41.</em></figcaption>
</figure>

The good news is that the traces around the DRAM areas are some of the easiest
to repair, given the array nature of the memory chips. But no one wants to do
these repairs or damage their original boards, so go slow, be patient, and you
can remove those old DRAM ICs without any damage to the PCB.

## Qualification ROM and Software

The repo also includes a 32 KB `U36` internal Function ROM memory tester
(`tools/memtest/`). It starts before the Kernal initializes RAM, auto-detects
two or four 64 KB banks, and runs a seven-stage test covering 99.98% of each
bank (`$0002-$FFF7`) at both 1 MHz and 2 MHz before looping as a burn-in test.

<figure>
  <img src="/assets/images/c128-memtest-x128.png" alt="C128 memory qualification ROM running in x128 VICE">
  <figcaption><em>The U36 qualification ROM running in x128 VICE: Stage 3/7 at 1 MHz with 128 KB detected and zero errors.</em></figcaption>
</figure>

On the software side, a few projects already take advantage of the extra
internal banks:

- **[Moria8][c128-post]:** Probes for four distinct banks at boot and uses
    Bank 2 as an in-memory overlay cache to eliminate program disk swaps.
- **[The Servant 4.85][servant-256k]:** [ytmytm][ytmytm]'s patched `U36`
    Function ROM turns Bank 3 into a 64 KB Quick Brown Box (QBB) RAM area
    and uses Bank 2 as a second independent C64 mode environment.
- **[GEOS 128 RAM drive][geos-ramdrives]:** Also by [ytmytm][ytmytm], this
    driver exposes Banks 2 and 3 as a 128 KB RAM drive in GEOS 128 without
    needing an REU.

## Availability

- **Commodore 128DCR:** Drop-in SRAM module (replaces the four `41464/4464`
    DRAMs at `U38-U41`) paired with the shared discrete-logic dual-MMU riser.
- **Flat Commodore 128 and plastic C128D:** Low-profile SRAM module (replaces
    the sixteen `4164` DRAMs at `U38-U53`) paired with the same shared
    dual-MMU riser.

Note that the dual-MMU riser requires a second MOS 8722 MMU chip. These extra
MMU chips are available on the Tindie store for every order, as needed.
Luckily, they are still easy to source for now.

<figure>
  <img src="/assets/images/c128-memory-flat-and-riser.jpg" alt="Shared discrete-logic dual-MMU riser above the assembled flat Commodore 128 256 KB SRAM board">
  <figcaption><em>Bench closeup of the shared discrete-logic dual-MMU riser (top, showing the interleaved U2 socket) and the assembled flat Commodore 128 / C128D 256 KB SRAM board (bottom, replacing U38-U53).</em></figcaption>
</figure>

Every board in the repo is generated from Python, routed programmatically,
and verified with KiCad 9 ERC/DRC. Grab the open-hardware release files on
[GitHub][c128-memory] or pick up assembled boards on [Tindie][tindie-store].

---

*c128-memory is an independent open-hardware project and is not affiliated
with or endorsed by Commodore.*

[c128-memory]: https://github.com/dcgibbons/c128-memory
[tindie-store]: https://www.tindie.com/stores/chadwicks-retro-fun/
[c128-post]: {% post_url 2026-12-19-moria8-on-the-commodore-128 %}
[zimmers-256k]: https://www.zimmers.net/anonftp/pub/cbm/documents/projects/memory/c128/1028/1028.html
[ytmytm]: https://github.com/ytmytm
[ytmytm-256k]: https://github.com/ytmytm/c128-mmu-256k-exp
[servant-256k]: https://github.com/ytmytm/c128-theservant-sd2iec
[geos-ramdrives]: https://github.com/ytmytm/c64-geos-ramdrives
