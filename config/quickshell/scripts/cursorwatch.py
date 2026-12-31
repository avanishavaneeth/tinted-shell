#!/usr/bin/env python3
"""Print the pointer position "x y" whenever it moves (used by the snowman's eyes)."""
import os, socket, time

def main():
    path = os.path.join(os.environ.get("XDG_RUNTIME_DIR", "/tmp"), "hypr",
                        os.environ.get("HYPRLAND_INSTANCE_SIGNATURE", ""), ".socket.sock")
    last = ""
    parent = os.getppid()
    while os.getppid() == parent:
        try:
            with socket.socket(socket.AF_UNIX, socket.SOCK_STREAM) as s:
                s.settimeout(1)
                s.connect(path)
                s.sendall(b"cursorpos")
                now = s.recv(64).decode().replace(",", " ").strip()
            if now != last:
                last = now
                print(now, flush=True)
        except OSError:
            time.sleep(1)
        time.sleep(0.05)

if __name__ == "__main__":
    main()
