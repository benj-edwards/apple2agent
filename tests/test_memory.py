#!/usr/bin/env python3
"""
Reading the real Apple II's memory: the address map, the screen and crash
report, and the proxy's PEEK/MEM exchange (with a fake Apple II). No sockets.
"""

import os
import sys
import threading
from types import SimpleNamespace as NS

import pytest

sys.path.insert(0, os.path.join(os.path.dirname(__file__), '..', 'proxy'))

import apple_memory as am  # noqa: E402
import deploy  # noqa: E402
import unified_proxy  # noqa: E402
from a2p_protocol import (A2PProtocol, PacketType, Packet, PEEK_MAIN, PEEK_AUX,  # noqa: E402
                          PEEK_SNAP, SNAP_SIZE, MEM_OK, MEM_REFUSED, PEEK_MAX)
from apple_memory import AppleMemoryError  # noqa: E402


# --- the address map ---------------------------------------------------------

def test_program_memory_lives_where_the_program_left_it():
    assert am.segments("program", 0x01F0, 0x20, True) == [(PEEK_SNAP, 0x1F0, 16), (PEEK_MAIN, 0x200, 16)]
    assert am.segments("program", 0x5FF0, 0x20, True) == [(PEEK_MAIN, 0x5FF0, 16), (PEEK_AUX, 0x6000, 16)]
    assert am.segments("program", 0x5FF0, 0x20, False) == [(PEEK_MAIN, 0x5FF0, 32)]
    assert am.segments("program", 0xBEF8, 0x10, True) == [(PEEK_AUX, 0xBEF8, 8), (PEEK_MAIN, 0xBF00, 8)]


def test_the_screen_comes_from_the_snapshot_without_its_holes():
    assert am.screen_offset(0x0400) == 0x200
    assert am.screen_offset(0x0477) == 0x200 + 119
    assert am.screen_offset(0x0478) is None            # a screen hole
    assert am.screen_offset(0x0480) == 0x200 + 120
    assert am.screen_offset(0x07F7) == SNAP_SIZE - 1   # the last byte on show
    segs = am.segments("program", 0x0470, 0x20, True)
    assert segs == [(PEEK_SNAP, 0x200 + 112, 8), (None, 0x0478, 8), (PEEK_SNAP, 0x200 + 120, 16)]


def test_io_and_out_of_area_addresses_are_never_asked_for():
    assert am.segments("main", 0xBFF8, 0x10, True) == [(PEEK_MAIN, 0xBFF8, 8), (None, 0xC000, 8)]
    assert am.segments("program", 0xCFFF, 2, True) == [(None, 0xCFFF, 1), (PEEK_MAIN, 0xD000, 1)]
    assert am.segments("aux", 0x0100, 0x200, True)[0] == (None, 0x0100, 0x100)
    assert am.segments("lc2", 0xCF00, 0x200, True)[0][0] is None
    assert am.segments("snapshot", SNAP_SIZE - 1, 2, True) == [(PEEK_SNAP, SNAP_SIZE - 1, 1), (None, SNAP_SIZE, 1)]


def test_read_area_fills_gaps_with_none():
    reads = []

    def read(bank, at, n):
        reads.append((bank, at, n))
        return bytes(range(n))
    data = am.read_area(read, "main", 0xBFFE, 4, True)
    assert data == [0, 1, None, None] and reads == [(PEEK_MAIN, 0xBFFE, 2)]


# --- the screen and the report -------------------------------------------------

def snapshot_with(zp=None, stack=None, screen_text=None):
    snap = bytearray(SNAP_SIZE)
    for k, v in (zp or {}).items():
        snap[k] = v
    for k, v in (stack or {}).items():
        snap[0x100 + k] = v
    for row, text in (screen_text or {}).items():
        group, third = row % 8, row // 8
        start = 0x200 + group * 120 + third * 40
        for i, ch in enumerate(text):
            snap[start + i] = ord(ch) | 0x80
    return bytes(snap)


def test_screen_rows_decode_normal_inverse_and_lowercase():
    snap = bytearray(snapshot_with(screen_text={0: "HELLO", 9: "ROW NINE", 23: "BOTTOM"}))
    snap[0x200 + 10] = 0x01            # inverse A
    snap[0x200 + 11] = 0xE1            # lowercase a
    rows = am.screen_rows(bytes(snap))
    assert rows[0].startswith("HELLO") and rows[0][10:12] == "Aa"
    assert rows[9].startswith("ROW NINE") and rows[23].startswith("BOTTOM")


def test_crash_report_has_registers_stack_zero_page_and_screen():
    snap = snapshot_with(zp={0x45: 0x11, 0x46: 0x22, 0x47: 0x33, 0x48: 0x30, 0x49: 0xF7,
                             0x3A: 0x18, 0x3B: 0x09},
                         stack={0xFC: 0xCD, 0xFD: 0xAB},
                         screen_text={0: "HI"})
    report = am.crash_report(snap, crashed=True, program="REGCRASH")
    assert "(REGCRASH)" in report
    assert "A=$11 X=$22 Y=$33 P=$30" in report and "BRK at $0916" in report
    assert "01F8: " in report and "CD AB" in report and "01F7:" not in report
    assert "0040: " in report                      # zero page dump
    assert "\nHI" in report                        # the screen


def test_an_applesoft_error_report_has_the_line_instead_of_registers():
    snap = snapshot_with(zp={0x75: 100, 0x76: 0, 0xDE: 16}, screen_text={0: "?SYNTAX ERROR IN 100"})
    report = am.crash_report(snap, crashed=False)
    assert "line in progress 100" in report and "ERRNUM=$10" in report
    assert "Registers" not in report and "?SYNTAX ERROR IN 100" in report


def test_hexdump_marks_unreadable_bytes():
    text = am.hexdump(0xBFFE, [0xC1, 0x41, None, None])
    assert text.startswith("BFFE: C1 41 -- --") and text.rstrip().endswith("AA")


# --- the proxy side: PEEK out, MEM back --------------------------------------------

class FakeApple:
    """Answers PEEKs from a 64K memory, like the client's wait loop would."""

    def __init__(self, session, refuse=False, silent=False, garble_first=False):
        self.session, self.refuse, self.silent, self.garble_first = session, refuse, silent, garble_first
        self.mem = bytes((i * 7) & 0xFF for i in range(0x10000))
        self.peeks = []

    def send(self, packet, pause=0.05):
        p = A2PProtocol().decode_packet(packet)
        assert p.ptype == PacketType.PEEK
        bank, addr, count = p.data[0], p.data[1] | (p.data[2] << 8), p.data[3]
        self.peeks.append((bank, addr, count))
        if self.silent:
            return
        if self.garble_first and len(self.peeks) == 1:
            return                                   # this answer got lost
        status = MEM_REFUSED if self.refuse else MEM_OK
        data = b"" if self.refuse else self.mem[addr:addr + count]
        reply = Packet(PacketType.MEM, 0, bytes([status, bank, addr & 0xFF, addr >> 8]) + data)
        threading.Timer(0.01, self.session._on_mem, args=(reply,)).start()


def make_session(can_peek=True, **apple):
    s = unified_proxy.AppleIISession.__new__(unified_proxy.AppleIISession)
    s.proto = A2PProtocol()
    s.running = True
    s.can_peek = can_peek
    s.has_aux = True
    s.proxy = NS(agentic_claude=None)
    s._peek_lock = threading.Lock()
    s._mem_cond = threading.Condition()
    s._peek_wanted = None
    s._mem_reply = None
    s.PEEK_TIMEOUT = 0.3
    s.apple = FakeApple(s, **apple)
    s._send = s.apple.send
    return s


def test_reads_go_out_in_128_byte_peeks():
    s = make_session()
    data = s.read_memory(PEEK_MAIN, 0x1000, 300)
    assert data == s.apple.mem[0x1000:0x1000 + 300]
    assert s.apple.peeks == [(0, 0x1000, PEEK_MAX), (0, 0x1080, PEEK_MAX), (0, 0x1100, 44)]


def test_a_lost_answer_is_asked_for_again():
    s = make_session(garble_first=True)
    assert s.read_memory(PEEK_MAIN, 0x2000, 16) == s.apple.mem[0x2000:0x2010]
    assert len(s.apple.peeks) == 2


def test_a_silent_apple_ii_gives_an_error_not_a_hang():
    s = make_session(silent=True)
    with pytest.raises(AppleMemoryError, match="didn't answer"):
        s.read_memory(PEEK_MAIN, 0x2000, 16)


def test_a_refusal_is_an_error():
    s = make_session(refuse=True)
    with pytest.raises(AppleMemoryError, match="won't read"):
        s.read_memory(PEEK_AUX, 0x0100, 16)


def test_an_older_client_is_told_apart_at_once():
    s = make_session(can_peek=False)
    with pytest.raises(AppleMemoryError, match="older agent"):
        s.read_memory(PEEK_MAIN, 0, 1)
    assert s.apple.peeks == []


def test_a_late_answer_to_an_old_ask_is_dropped():
    s = make_session()
    s._peek_wanted = (0, 0x3000)
    s._on_mem(Packet(PacketType.MEM, 0, bytes([0, 0, 0x00, 0x20]) + b"x"))   # for $2000: not wanted
    assert s._mem_reply is None


def test_program_memory_follows_the_last_launch_mode():
    s = make_session()
    s.proxy = NS(agentic_claude=NS(deploy_history=[NS(mode=deploy.MODE_RESIDENT, name="X")]))
    assert s._program_exchange() is False
    s.proxy.agentic_claude.deploy_history.append(NS(mode=deploy.MODE_EXCHANGE, name="Y"))
    assert s._program_exchange() is True


def test_a_fix_request_gets_the_crash_report():
    s = make_session()
    snap = snapshot_with(zp={0x45: 0x11, 0x46: 0x22, 0x47: 0x33, 0x48: 0x30, 0x49: 0xF7,
                             0x3A: 0x18, 0x3B: 0x09}, screen_text={0: "HI"})
    s.read_memory = lambda bank, addr, n: snap[addr:addr + n] if bank == PEEK_SNAP else b""
    report = s.crash_report("FIX: PROGRAM CRASHED (BRK AT $0916)")
    assert "A=$11 X=$22 Y=$33" in report and "BRK at $0916" in report


def test_no_crash_report_when_the_apple_ii_cant_answer():
    s = make_session(silent=True)
    assert s.crash_report("FIX: PROGRAM CRASHED (BRK AT $0916)") == ""


# --- Claude's tool ---------------------------------------------------------------

def test_the_tool_shows_a_dump_and_turns_failures_into_tool_errors():
    import agentic_claude
    agent = agentic_claude.AgenticClaude.__new__(agentic_claude.AgenticClaude)
    agent._line = lambda text: None
    agent.session = NS(read_area=lambda area, a, n: [0xC1] * n)
    out = agent._tool_apple_memory({"address": 0x6000, "count": 4})
    assert "program memory on the real Apple II" in out and "6000: C1 C1 C1 C1" in out

    def fail(area, a, n):
        raise AppleMemoryError("The Apple II didn't answer.")
    agent.session = NS(read_area=fail)
    with pytest.raises(agentic_claude.ToolError, match="didn't answer"):
        agent._tool_apple_memory({"address": 0x6000})
    with pytest.raises(agentic_claude.ToolError, match="area must be"):
        agent._tool_apple_memory({"address": 0, "area": "rom"})
