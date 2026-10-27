"""
Reading the real Apple II's memory (PEEK / MEM packets), for Claude.

The Apple II answers a PEEK from its wait loop, so reads work while it waits
for a reply - which is all the time Claude works on a request. It refuses
what it can't read safely ($C000-$CFFF: reading I/O switches things).

"Program" memory is memory as the last program left it, wherever that ended
up (asm/agent_deploy.s):
  $0000-$01FF  zero page and the stack page: the snapshot the Apple II took
               the moment the program ended (the agent uses both since)
  $0400-$07FF  the text screen: from the same snapshot (the agent redrew it);
               the 64 "screen hole" bytes aren't kept
  $6000-$BEFF  128K (EXCHANGE) launches: aux, where returning swapped it
  the rest     main memory as it is now
"""

from typing import Callable, List, Optional, Tuple

from a2p_protocol import (PEEK_MAIN, PEEK_AUX, PEEK_LC1, PEEK_LC2, PEEK_SNAP,
                          SNAP_SIZE)

AREAS = {
    "program": None,
    "main": PEEK_MAIN,
    "aux": PEEK_AUX,
    "lc1": PEEK_LC1,
    "lc2": PEEK_LC2,
    "snapshot": PEEK_SNAP,
}
BANK_NAMES = {PEEK_MAIN: "main", PEEK_AUX: "aux", PEEK_LC1: "LC bank 1",
              PEEK_LC2: "LC bank 2", PEEK_SNAP: "snapshot"}

SNAP_ZP = 0x000
SNAP_STACK = 0x100
SNAP_SCREEN = 0x200
SWAP_LO, SWAP_HI = 0x6000, 0xBF00     # what EXCHANGE launches swap with aux

# Where the //e ROM's BRK handler leaves things (they're in the snapshot)
PCL, PCH = 0x3A, 0x3B                 # BRK address + 2
A5H, XREG, YREG, STATUS, SPNT = 0x45, 0x46, 0x47, 0x48, 0x49
# Applesoft
CURLIN, ERRNUM, TXTPTR = 0x75, 0xDE, 0xB8


class AppleMemoryError(Exception):
    """The Apple II couldn't (or wouldn't) answer."""


Segment = Tuple[Optional[int], int, int]   # (bank or None = not available, address in bank, length)


def screen_offset(address: int) -> Optional[int]:
    """Snapshot offset of a text page 1 address, None for a screen hole."""
    rel = address - 0x0400
    group, off = divmod(rel, 128)
    if off >= 120:
        return None
    return SNAP_SCREEN + group * 120 + off


def locate(area: str, address: int, exchange: bool) -> Tuple[Optional[int], int]:
    """(bank, address in that bank) for one byte of an area; bank None = not readable."""
    a = address
    if area == "program":
        if a < 0x0200:
            return PEEK_SNAP, a
        if 0x0400 <= a < 0x0800:
            off = screen_offset(a)
            return (PEEK_SNAP, off) if off is not None else (None, a)
        if 0xC000 <= a < 0xD000:
            return None, a
        if exchange and SWAP_LO <= a < SWAP_HI:
            return PEEK_AUX, a
        return PEEK_MAIN, a
    if area == "main":
        return (None, a) if 0xC000 <= a < 0xD000 else (PEEK_MAIN, a)
    if area == "aux":
        return (PEEK_AUX, a) if 0x0200 <= a < 0xC000 else (None, a)
    if area in ("lc1", "lc2"):
        return (AREAS[area], a) if a >= 0xD000 else (None, a)
    if area == "snapshot":
        return (PEEK_SNAP, a) if a < SNAP_SIZE else (None, a)
    raise ValueError(f"unknown area {area!r}")


def segments(area: str, address: int, count: int, exchange: bool) -> List[Segment]:
    """Split a read of an area into contiguous reads of the banks it lives in."""
    out: List[Segment] = []
    for a in range(address, address + count):
        bank, at = locate(area, a, exchange)
        if out:
            b, start, n = out[-1]
            if b == bank and (bank is None or start + n == at):
                out[-1] = (b, start, n + 1)
                continue
        out.append((bank, at, 1))
    return out


def read_area(read: Callable[[int, int, int], bytes], area: str, address: int, count: int,
              exchange: bool) -> List[Optional[int]]:
    """count bytes of an area through read(bank, address, n); None where not readable."""
    data: List[Optional[int]] = []
    for bank, at, n in segments(area, address, count, exchange):
        data.extend([None] * n if bank is None else read(bank, at, n))
    return data


def apple_char(b: int) -> str:
    """How a text-screen byte looks (inverse/flashing shown as plain)."""
    if b >= 0xA0:
        c = b - 0x80
    elif b >= 0x80:
        c = b - 0x40
    else:
        c = b & 0x3F
        c = c + 0x40 if c < 0x20 else c
    return chr(c) if 0x20 <= c < 0x7F else "."


def screen_rows(snapshot: bytes) -> List[str]:
    """The 24 rows of the text screen in a snapshot."""
    rows = []
    for row in range(24):
        group, third = row % 8, row // 8
        start = SNAP_SCREEN + group * 120 + third * 40
        rows.append("".join(apple_char(b) for b in snapshot[start:start + 40]))
    return rows


def hexdump(address: int, data: List[Optional[int]], width: int = 16) -> str:
    """Hex + ASCII (high bit ignored); '..' where a byte isn't available."""
    lines = []
    for off in range(0, len(data), width):
        chunk = data[off:off + width]
        hexes = " ".join("--" if b is None else f"{b:02X}" for b in chunk)
        text = "".join(" " if b is None else (chr(b & 0x7F) if 0x20 <= (b & 0x7F) < 0x7F else ".")
                       for b in chunk)
        lines.append(f"{address + off:04X}: {hexes.ljust(width * 3 - 1)}  {text}")
    return "\n".join(lines)


def crash_report(snapshot: bytes, crashed: bool, program: str = "") -> str:
    """What Claude gets with a FIX: request from the real Apple II."""
    if len(snapshot) < SNAP_SIZE:
        return ""
    zp = snapshot[SNAP_ZP:SNAP_ZP + 256]
    stack = snapshot[SNAP_STACK:SNAP_STACK + 256]
    out = [f"Crash report from the user's Apple II{(' (' + program + ')') if program else ''}: "
           "how the program left zero page, the stack page and the text screen, "
           "captured the moment it ended. Use apple_memory to look at anything else."]
    if crashed:
        brk = ((zp[PCH] << 8) | zp[PCL]) - 2 & 0xFFFF
        p = zp[STATUS]
        flags = "".join(f if p & (0x80 >> i) else "-" for i, f in enumerate("NV-BDIZC"))
        out.append(f"\nRegisters at the BRK (saved by the //e ROM): A=${zp[A5H]:02X} X=${zp[XREG]:02X} "
                   f"Y=${zp[YREG]:02X} P=${p:02X} [{flags}]  BRK at ${brk:04X}")
        sp = zp[SPNT]
        if sp < 0xFF:
            out.append(f"Stack page from ${0x101 + sp:04X} (S+1; the ROM's saved S=${sp:02X}) up to $01FF. "
                       "The BRK's own return address (crash + 2) is in there; the ones a JSR "
                       "pushes are stored low byte first, one less than where it returns to:")
            out.append(hexdump(0x101 + sp, list(stack[sp + 1:])))
    else:
        out.append(f"\nApplesoft: line in progress {zp[CURLIN] | (zp[CURLIN + 1] << 8)}, "
                   f"error code ERRNUM=${zp[ERRNUM]:02X}, TXTPTR=${zp[TXTPTR] | (zp[TXTPTR + 1] << 8):04X}")
    out.append("\nZero page:")
    out.append(hexdump(0, list(zp)))
    rows = [r.rstrip() for r in screen_rows(snapshot)]
    while rows and not rows[-1]:
        rows.pop()
    out.append("\nText screen when it ended (inverse and flashing shown as plain):")
    out.append("\n".join(rows) if rows else "(blank)")
    return "\n".join(out)
