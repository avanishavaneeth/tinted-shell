#!/usr/bin/env python3
"""For widget auto-hide: stream the pointer position and which monitors have windows open.

Talks to Hyprland's socket directly (no hyprctl process per poll). If the window list
can't be read it reports busy ["*"], so widgets stay hidden rather than cover a window.
"""
import json, os, socket, sys, time

def socket_path():
    return os.path.join(os.environ.get("XDG_RUNTIME_DIR", "/tmp"), "hypr",
                        os.environ.get("HYPRLAND_INSTANCE_SIGNATURE", ""), ".socket.sock")

def ask(request):
    with socket.socket(socket.AF_UNIX, socket.SOCK_STREAM) as s:
        s.settimeout(1)
        s.connect(socket_path())
        s.sendall(request.encode())
        chunks = []
        while True:
            chunk = s.recv(65536)
            if not chunk:
                return b"".join(chunks).decode(errors="replace")
            chunks.append(chunk)

def load(text):
    # window titles can carry raw control characters; don't choke on them
    return json.loads(text, strict=False)

def busy_monitors(monitors, clients):
    """Names of monitors that are showing at least one window."""
    windows = [c for c in clients if c.get("mapped", True)]
    out = []
    for m in monitors:
        shown = {m.get("activeWorkspace", {}).get("id"), m.get("specialWorkspace", {}).get("id")}
        shown -= {None, 0}
        if any(c.get("workspace", {}).get("id") in shown
               or (c.get("pinned") and c.get("monitor") == m.get("id")) for c in windows):
            out.append(m["name"])
    return out

def sample():
    try:
        busy = busy_monitors(load(ask("j/monitors")), load(ask("j/clients")))
        x, y = (int(float(v)) for v in ask("cursorpos").split(","))
        return {"x": x, "y": y, "busy": busy}
    except (OSError, ValueError, KeyError, TypeError, AttributeError) as error:
        return {"x": -1, "y": -1, "busy": ["*"], "error": str(error)}

def main():
    parent = os.getppid()
    while os.getppid() == parent:
        print(json.dumps(sample()), flush=True)
        time.sleep(0.15)

if __name__ == "__main__":
    try:
        main()
    except (BrokenPipeError, KeyboardInterrupt):
        sys.exit(0)
