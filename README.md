# Comrex "The Gold Eagle" — Z80 SBC conversion

Reverse engineering notes and a machine-code monitor for the Comrex
"The Gold Eagle" board (E18155 Rev. B, ©1982), originally an intelligent
serial printer-interface/buffer board (a Computer History Museum example is
associated with an Epson FX-80 serial text). The board arrived with a 2716
EPROM reading all 00h — original firmware effectively absent — so it was
reverse engineered from continuity checks and bench tests and converted into
a small standalone Z80 single-board computer.

![Gold Eagle SBC with USB-TTL adapter](SBC_with_TTL_USB.jpg)

## Hardware summary

| Ref | Part | Role |
|-----|------|------|
| U4 | Z80A | CPU, RC clock ≈943 kHz (U5 CD4069 + C6/R6/R7) |
| U16 | 2716 EPROM socket | Firmware ROM at 0000h (2 KiB) |
| U8 | Zilog Z6132 | 4K×8 quasi-static RAM at 1000–1FFFh |
| U11 | Intersil IM6402 | UART, separate RX/TX data buses |
| U3 | 74C154 | 1-of-16 decoder, enables tied to /MREQ — the memory map |
| U1/U5/U6 | CD4069 | Baud oscillator, CPU clock, glue/inversion |
| U2 | CD4024 | Baud divider from 153.6 kHz resonator Y1 |
| U7 | CD4013 | Dual D flip-flop (handshake/timing glue, partly unmapped) |
| U12/U13 | CD4503 | Tri-state status/input buffers |
| U14/U15 | 74C373 | Output latches (printer data/control, unmapped) |
| U9/U10 | DS1488/DS1489 | RS-232 drivers/receivers on the DB-25 |

Baud rate is jumper-selected from the CD4024 taps of the 153.6 kHz
resonator (9600 direct, ÷2…÷128 = 4800…75 baud; no 110). As documented
here the jumpers match the Computer History Museum catalogue photo:
÷8 tap, 19.08 kHz UART clocks, **1200 baud, 8N2** (format pins strapped:
no parity, 2 stop bits, CLS2 tied high; shunts #7/#8/#9 open with R4
pull-ups).

## Memory map (bench-confirmed)

The 74C154 is wired in normal order: Y index = high address nibble.
Everything is memory-mapped in 4 KiB blocks; Z80 IN/OUT space is unused.
Strobes are not qualified by /RD or /WR at the decoder, so avoid stray
accesses to the UART blocks.

| Block | Function |
|-------|----------|
| 0000–0FFFh | ROM block: 2716 (2 KiB) at 0000h, aliased again at 0800h |
| 1000–1FFFh | RAM (Z6132, 4 KiB) |
| 2000–5FFFh | Unknown (decoder outputs not yet traced) |
| 6000–6FFFh | UART RX data read (RRD + DRR: read clears DR) |
| 7000–7FFFh | UART TX data write (TBRL) |
| 8000–8FFFh | Status read via U12 (TBRE = bit D2) |
| 9000–9FFFh | U13 buffer (second status/input read, partly mapped) |
| A000–FFFFh | Unknown (decoder outputs not yet traced) |

Note the block size is set by the decoder (A12–A15 → 4 KiB blocks), not
by the device: the 4 KiB RAM fills its block exactly, while the 2 KiB
2716 only decodes A0–A10, so A11 is ignored and the ROM image repeats at
0800h (dump 0800h and you get the same bytes as 0000h). The monitor lives
in the low copy. U16 pin 21 is tied to VCC (2716 VPP read mode, verified
by continuity). Optional modification: cut U16-21 from VCC and wire it to
CPU A11 (Z80 pin 1) to run a 2732 with the full 4 KiB ROM block — after
that change a 2716 no longer has its VPP pin at VCC, so treat the socket
as 2732-only (or fit a changeover jumper).

UART details: DR (U11-19) is inverted by U1 into CPU /INT — original
firmware was RX-interrupt-driven. UART master reset (U11-21) is the
inverted CPU /RESET via U1 (U1-13 in, U1-12 out); there is no software
UART reset. Transmitter data inputs U11-26..33 wire straight to D0–D7.

## Host connector CN3 (partially mapped)

| Pin | Signal |
|-----|--------|
| 12, 24, 26 | GND |
| 13 | /RESET in from host (100 kΩ pull-up R10 on board, no capacitor) |
| 14 | Charge-pump drive for the −12 V rail (AC/square from host) |
| 15 | +5 V VCC |
| 20 | Positive RS-232 rail to DS1488 pin 14 (host-supplied, voltage TBD) |

The −12 V rail is a 79L12 (VR1) fed by a charge pump from CN3-14
(47 µF series cap, D2 clamp to GND, D1 into reservoir C3, R3 100 Ω to the
regulator). The DB-25/RS-232 side has **not** been bench-tested; do not
apply voltages to CN3-14 or CN3-20 until their expected levels are
characterised.

## SBC conversion (this build)

Three small modifications make the board standalone:

1. **Reset capacitor:** 1 µF from /RESET (CN3-13 / U1-13 net) to GND.
   With the 100 kΩ pull-up this gives a ~100 ms power-on reset; without
   it (host absent) startup was ~50% reliable.
2. **TTL serial on CN3:** link U11-20 (RRI, UART RX in) to CN3-25, and
   U11-25 (TRO, UART TX out) via 1 kΩ to CN3-23.
3. **USB-TTL adapter** wired to CN3: GND→26, VCC→16, adapter TX→25,
   adapter RX→23. (CN3-15 was also measured as VCC.) The adapter powers
   the board at 5 V; terminal settings **1200 baud, 8N2**.

The RS-232 level shifters are bypassed entirely in this configuration.

## Monitor

`monitor.bin` is a 2 KiB 2716 image; `monitor.asm` is the source and
`build-monitor.py` the (hand-assembly) builder that produced the binary.
Burn to a 2716, verify after programming, fit at U16.

On reset: ~1 s startup delay, then banner and `>` prompt. RX is
interrupt-driven (IM 1, handler at 0038h, ring buffer in RAM); TX polls
TBRE. Commands are case-insensitive and may be CR-terminated:

| Command | Action |
|---------|--------|
| `D<addr>` | Dump 256 bytes from addr |
| `E<addr> <bytes...>` | Enter hex bytes; end with `.` or CR |
| `G<addr>` | Jump to addr |
| `T` | RAM test 1000–1DFFh (AA/55 patterns), prints error count |
| `?` | Print command list |

Example:

```
GOLD EAGLE MONITOR V5
github.com/Kris-Sekula/comrex-gold-eagle-sbc
type ? for commands
>E1100 3E 55 32 00 70 76
>G1100U
```

Bench status: dump, enter, go and RAM test all proven on hardware
(RAM test repeatedly 0000 errors); v4's CR-terminated enter and v5's banner URL / `?` help are the only
changes since the fully proven v3.

## Still unknown / for whoever continues

- Decoder blocks 2000–5FFFh and A000–FFFFh destinations (presumably
  U14/U15 latch strobes and host handshake).
- U12/U13 full status-bit maps; U14/U15 latch output destinations;
  remaining CN3 pins; C-2 footprint.
- U7 flip-flop roles; UART CRL (U11-34) and CLS1 (U11-38) wiring.
- RS-232 rails: CN3-20 expected voltage, CN3-14 pump drive waveform;
  DB-25 pinout.
- Exact jumper/shunt positions of the as-found configuration should be
  photographed before changing anything.
