#!/usr/bin/env python3
"""
End-to-end test of memory reads from the real client - no API calls.

The proxy reads the Apple II's memory with PEEK packets (it answers MEM from
its wait loop) and the client snapshots zero page, the stack page and the
text screen each time a program ends. /PEEK typed on the Apple II drives it
all here, as it would for a user.

    .venv/bin/python tests/e2e_memory.py

Same setup as e2e_agent.py (port 6599, its own discovery channel): run one
test at a time.
"""

import os
import re
import sys
import time
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import e2e_agent as e  # noqa: E402

VERBOSE = os.environ.get("E2E_VERBOSE") == "1"


def main():
    os.makedirs(e.WORK, exist_ok=True)
    if os.path.exists(f"{e.WORK}/proxy.log"):
        os.remove(f"{e.WORK}/proxy.log")
    e.make_disk()
    results = []

    def check(name, ok, detail=""):
        results.append(bool(ok))
        print(("PASS " if ok else "FAIL ") + name + ("" if ok else f"\n{detail}"))

    def typed(text):
        sock.inject_keys(text + "\r")

    def peek(args):
        """/PEEK on the Apple II; returns {address: byte} from the dump on screen."""
        typed("/CLEAR")
        e.nap(0.5)
        typed(f"/PEEK {args}")
        first = args.split()[0].upper().zfill(4)
        deadline = time.time() + 20 * e.SLOW
        sc = e.screen(sock)
        while time.time() < deadline and not re.search(rf"^{first}: ", sc, re.M) \
                and not re.search(r"DIDN'T ANSWER|WON'T READ|OLDER AGENT|USE: /PEEK", sc):
            time.sleep(0.3)
            sc = e.screen(sock)
        if VERBOSE:
            print(f"--- /PEEK {args}\n{sc}")
        found = {}
        for m in re.finditer(r"^([0-9A-F]{4}): ((?:(?:[0-9A-F]{2}|--) ?)+)", sc, re.M):
            base = int(m.group(1), 16)
            for i, h in enumerate(m.group(2).split()):
                found[base + i] = None if h == "--" else int(h, 16)
        return found, sc

    def send_and_run(name):
        typed("/CLEAR")
        e.nap(0.5)
        typed(f"/SEND {name}")
        e.wait_for(sock, "IS READY", 60)
        sock.inject_keys("\r")

    proxy = e.start_proxy()
    apple, sock = e.start_apple()
    try:
        e.wait_for(sock, "AGENT>", 60)
        log = open(f"{e.WORK}/proxy.log").read()
        check("the client says it can be read (INIT)", "peek=True" in log, log[-400:])

        # ROM and the agent's own code read back exactly what's in memory
        rom = sock.peek(0xF800, 8)
        got, sc = peek("F800 8 MAIN")
        check("main memory: ROM at $F800 reads back right",
              [got.get(0xF800 + i) for i in range(8)] == list(rom), f"{rom}\n{sc}")
        agent = sock.peek(0x6000, 8)
        got, sc = peek("6000 8 MAIN")
        check("main memory: the agent's own code at $6000",
              [got.get(0x6000 + i) for i in range(8)] == list(agent), f"{agent}\n{sc}")

        # I/O is never read: the proxy doesn't even ask
        got, sc = peek("C000 8 MAIN")
        check("$C000-$CFFF is shown as not readable", got and all(v is None for v in got.values()), sc)

        # A program that writes $7000-$70FF: in a 128K launch that part of
        # memory went back to aux when it returned - 'program' finds it there
        send_and_run("MEMTST.S")
        e.wait_for(sock, "WELCOME BACK", 30)
        got, sc = peek("7000 8")
        check("program memory: $7000 as the program left it (in aux)",
              [got.get(0x7000 + i) for i in range(8)] == list(range(8)), sc)
        got, sc = peek("70F8 8 AUX")
        check("aux memory reads directly too",
              [got.get(0x70F8 + i) for i in range(8)] == list(range(0xF8, 0x100)), sc)
        got, sc = peek("7000 8 MAIN")
        check("...while main $7000 is the agent again",
              [got.get(0x7000 + i) for i in range(8)] == list(sock.peek(0x7000, 8)), sc)

        # A crash: registers, stack and screen in the snapshot
        send_and_run("REGCRASH.S")
        sc = e.wait_for(sock, "PROGRAM HIT A PROBLEM", 30)
        check("the crash comes back with FIX", "BRK AT $" in sc, sc)
        sock.inject_keys("\x7f" * 60)          # not now: clear the FIX line
        got, sc = peek("45 5 SNAPSHOT")
        check("snapshot: A, X, Y as the ROM saved them at the BRK",
              [got.get(0x45 + i) for i in range(3)] == [0x11, 0x22, 0x33], sc)
        regs = [got.get(0x45 + i) for i in range(5)]
        got, sc = peek("3A 2 SNAPSHOT")
        pc = (got.get(0x3B, 0) << 8) | got.get(0x3A, 0)
        check("snapshot: the BRK address", pc - 2 == 0x0916, f"PC={pc:04X}\n{sc}")
        got, sc = peek("1F8 8")
        stack = [got.get(0x1F8 + i) for i in range(8)]
        check("snapshot: the program's pushes are on the stack page", 0xAB in stack and 0xCD in stack,
              f"{stack}\n{sc}")
        got, sc = peek("400 2")
        check("snapshot: the program's screen (HI at the top left)",
              [got.get(0x400), got.get(0x401)] == [0xC8, 0xC9], sc)
        print(f"     (ROM's saved P=${regs[3] or 0:02X} S=${regs[4] or 0:02X}; stack $01F8-$01FF {stack})")

        # The language card: read, then back to ROM (the agent keeps working)
        got, sc = peek("D000 8 LC2")
        check("language card bank 2 reads", len([v for v in got.values() if v is not None]) == 8, sc)
        got, sc = peek("F800 8 MAIN")
        check("...and ROM is back after it", [got.get(0xF800 + i) for i in range(8)] == list(rom), sc)

        # The agent is fine afterwards: a program still runs and comes back
        send_and_run("TESTML.S")
        e.nap(2.5)
        pc = sock.get_cpu_state()["pc"]
        sock.reset(cold=False)
        sc = e.wait_for(sock, "WELCOME BACK", 30)
        check("a program still runs and comes back after all that",
              0x4000 <= pc < 0x4100 and "WELCOME BACK" in sc, f"{pc:04X}\n{sc}")

        # In 80 columns (80STORE on), reading aux doesn't scramble the screen
        typed("/DISPLAY 80")
        e.wait_for(sock, "80", 30)
        e.nap(1)
        got, sc = peek("800 8 AUX")
        check("aux read in 80 columns answers", len([v for v in got.values() if v is not None]) == 8, sc)
        typed("/CLEAR")
        e.nap(0.5)
        typed("/HELP")
        sc = e.wait_for(sock, "/PEEK", 30)
        check("80 columns still draw right after it", "JUST TYPE WHAT YOU WANT" in sc, sc)
    finally:
        try:
            sock.disconnect()
        except Exception:
            pass
        for p in (apple, proxy):
            try:
                os.killpg(p.pid, 15)
            except Exception:
                pass
    print(f"{sum(results)}/{len(results)} passed")
    return 0 if all(results) else 1


if __name__ == "__main__":
    sys.exit(main())
