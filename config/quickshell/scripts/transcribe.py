#!/usr/bin/env python3
"""Speech to text, fully local (faster-whisper). Language is detected automatically."""
import os, sys, wave

import numpy as np


def load_wav(path):
    """Read the recorder's 16 kHz mono 16-bit WAV without PyAV.

    faster-whisper 1.2.1 decodes files through PyAV, and PyAV 19 removed an argument it
    passes ("metadata_errors"). Handing it samples skips that decoder completely.
    """
    with wave.open(path, "rb") as w:
        if (w.getframerate(), w.getnchannels(), w.getsampwidth()) != (16000, 1, 2):
            sys.exit("expected a 16 kHz mono 16-bit WAV")
        data = w.readframes(w.getnframes())
    return np.frombuffer(data, dtype="<i2").astype(np.float32) / 32768.0


def load_model():
    from faster_whisper import WhisperModel
    name = os.environ.get("WHISPER_MODEL", "base")
    opts = dict(device="cpu", compute_type="int8",
                cpu_threads=min(4, os.cpu_count() or 4))   # leave room for the desktop
    try:
        return WhisperModel(name, local_files_only=True, **opts)   # offline once downloaded
    except Exception:
        return WhisperModel(name, **opts)


def main():
    path = sys.argv[1]
    audio = load_wav(path)
    text = ""
    if audio.size:
        segments, _ = load_model().transcribe(audio, vad_filter=True)
        text = " ".join(s.text.strip() for s in segments).strip()
    with open(os.path.splitext(path)[0] + ".txt", "w", encoding="utf-8") as f:
        f.write(text + "\n")
    print(text)


if __name__ == "__main__":
    main()
