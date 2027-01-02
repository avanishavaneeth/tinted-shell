#!/usr/bin/env python3
"""Transcribes a WAV while pw-record is still writing it (48 kHz mono 16-bit).

Prints JSON lines: {"add": settled text to append, "partial": words that may still change}.
Any line on stdin means the recording has ended.
"""
import json, os, sys, threading, time

import numpy as np

from transcribe import load_model, tidy

RATE = 48000


def data_start(path):
    try:
        with open(path, "rb") as f:
            i = f.read(512).find(b"data")
        return i + 8 if i >= 0 else None
    except OSError:
        return None


def read_from(path, offset):
    with open(path, "rb") as f:
        f.seek(offset)
        raw = f.read()
    return raw[: len(raw) - len(raw) % 6]   # whole groups of 3 samples


def main():
    path = sys.argv[1]
    stop = threading.Event()
    threading.Thread(target=lambda: (sys.stdin.readline(), stop.set()), daemon=True).start()
    model = load_model()
    pos, seen, full, gap = None, 0, "", False
    while True:
        last = stop.is_set()
        pos = pos or data_start(path)
        raw = read_from(path, pos) if pos else b""
        if not last and len(raw) - seen < RATE * 2:   # wait for 1 s of new sound
            time.sleep(0.2)
            continue
        seen = len(raw)
        audio = np.frombuffer(raw, dtype="<i2").astype(np.float32) / 32768.0
        audio = audio.reshape(-1, 3).mean(axis=1)     # 16 kHz
        segs = []
        if audio.size:
            it, info = model.transcribe(audio, vad_filter=True, condition_on_previous_text=False,
                                        beam_size=5 if last else 1)
            segs = list(it)
        length = audio.size / 16000
        # settle old sentences so each pass stays short and edits are never overwritten
        if last or length > 25 or not segs:
            done, rest = segs, []
        elif length > 8:
            done, rest = segs[:-1], segs[-1:]
        else:
            done, rest = [], segs
        add = tidy(done, info.language) if done else ""
        if add:
            add = (("\n\n" if gap else " ") if full else "") + add
            full += add
        if done:
            cut = int(done[-1].end * RATE) * 2
            cut -= cut % 6
            gap = bool(rest) and rest[0].start - done[-1].end > 1.5
            pos += cut
            seen -= cut
        elif not segs and length > 8:                 # drop long silence
            cut = (len(raw) - RATE * 2) // 6 * 6
            pos += cut
            seen -= cut
            gap = True
        print(json.dumps({"add": add, "partial": tidy(rest, info.language) if rest else ""}), flush=True)
        if last:
            break
    with open(os.path.splitext(path)[0] + ".txt", "w", encoding="utf-8") as f:
        f.write(full + "\n")


if __name__ == "__main__":
    main()
