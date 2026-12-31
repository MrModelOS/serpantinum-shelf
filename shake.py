"""Own the temporary Hyprland bindings while the shell holds our pipe open."""

import select
import signal
import subprocess
import sys
import time
from pathlib import Path


def clamp(value):
    return max(0, min(100, int(value)))


owner = time.monotonic_ns()
mode = sys.argv[1]
sensitivity = clamp(sys.argv[2]) if len(sys.argv) > 2 else 50
source = Path(__file__).with_suffix(".lua").read_text(encoding="utf-8")


def configure(install):
    # Never pass raw command-line or pipe input to the compositor.
    flags = (install, mode in ("peek", "both"), mode in ("shake", "both"))
    values = ", ".join("true" if flag else "false" for flag in flags)
    header = f"local owner, install, peek, shake, sensitivity = {owner}, {values}, {sensitivity}\n"
    try:
        result = subprocess.run(
            ["hyprctl", "eval", header + source], stdin=subprocess.DEVNULL,
            stdout=subprocess.PIPE, timeout=2, check=False,
        )
    except (OSError, subprocess.TimeoutExpired) as error:
        if install and isinstance(error, FileNotFoundError):
            print("hyprctlMissing", flush=True)
        raise SystemExit(f"Shelf: hyprctl unavailable: {error}") from None
    if result.returncode or result.stdout.strip() != b"ok":
        raise SystemExit("Shelf: Hyprland rejected temporary shake bindings")


# Never interrupt a pending install: the compositor could still process it
# after our removal. SIGTERM only interrupts the blocking read between calls.
stopping = False
idle = False


def stop(*_):
    global stopping
    if stopping:
        return
    stopping = True
    if idle:
        raise SystemExit(0)


signal.signal(signal.SIGTERM, stop)
pipe = select.poll()
pipe.register(sys.stdin, select.POLLHUP)
# A previous shell's helper may only start after its pipe was closed.
if stopping or pipe.poll(0):
    sys.exit(0)
try:
    configure(True)
    print("ready", flush=True)
    while not stopping:
        idle = True
        if stopping:
            break
        line = sys.stdin.readline()
        idle = False
        if not line or stopping or pipe.poll(0):
            break
        if line.strip() == "reload":
            configure(True)
            print("ready", flush=True)
        else:
            try:
                value = clamp(line)
            except ValueError:
                continue
            if sensitivity != value:
                sensitivity = value
                configure(True)
finally:
    idle = False
    configure(False)
