#!/usr/bin/env python3
"""Set Quickshell's UI scale and restart it:  ui-scale.py PERCENT [PID-of-running-shell]

The scale is stored as an "Env" pragma at the top of shell.qml. Quickshell reads it at
start-up and does not pass it on to the programs it launches, so only the shell scales.
"""
import os, re, shutil, signal, subprocess, sys, time
from pathlib import Path

SHELL = Path(__file__).resolve().parents[1]
ALLOWED = tuple(range(70, 151, 5))
PRAGMA = re.compile(r"^//@ pragma Env QT_SCALE_FACTOR\b.*\n", re.M)

def write(shell_qml, percent):
    text = PRAGMA.sub("", shell_qml.read_text())
    line = f"//@ pragma Env QT_SCALE_FACTOR = {percent / 100:g}\n"
    tmp = shell_qml.with_name(".shell.qml.tmp")
    tmp.write_text(line + text)          # pragmas must come before the imports
    os.replace(tmp, shell_qml)

def alive(pid):
    try:
        os.kill(pid, 0)
        return True
    except OSError:
        return False

def restart(pid):
    try:
        running = os.readlink(f"/proc/{pid}/exe")
    except OSError:
        running = None
    binary = shutil.which("qs") or shutil.which("quickshell") or running
    if not binary:
        sys.exit("ui-scale: quickshell not found; restart it yourself")
    os.kill(pid, signal.SIGTERM)
    for _ in range(50):
        if not alive(pid):
            break
        time.sleep(0.1)
    else:
        os.kill(pid, signal.SIGKILL)
    env = {k: v for k, v in os.environ.items() if k != "QT_SCALE_FACTOR"}
    subprocess.Popen([binary, "-p", str(SHELL)], env=env, start_new_session=True,
                     stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)

def main(argv):
    if not argv or not argv[0].isdigit() or int(argv[0]) not in ALLOWED:
        sys.exit("usage: ui-scale.py " + "|".join(map(str, ALLOWED)) + " [pid]")
    write(SHELL / "shell.qml", int(argv[0]))
    if len(argv) > 1:
        restart(int(argv[1]))
    else:
        print("Saved. Restart Quickshell to apply.")

if __name__ == "__main__":
    main(sys.argv[1:])
