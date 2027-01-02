#!/usr/bin/env python3
"""Speech to text, fully local (faster-whisper). Language is detected automatically."""
import os, re, sys, wave

import numpy as np


def load_wav(path):
    """Read the recorder's 16 kHz mono 16-bit WAV without PyAV.

    faster-whisper 1.2.1 decodes files through PyAV, and PyAV 19 removed an argument it
    passes ("metadata_errors"). Handing it samples skips that decoder completely.
    """
    with wave.open(path, "rb") as w:
        rate = w.getframerate()
        if rate not in (16000, 48000) or (w.getnchannels(), w.getsampwidth()) != (1, 2):
            sys.exit("expected a 16 or 48 kHz mono 16-bit WAV")
        data = w.readframes(w.getnframes())
    a = np.frombuffer(data, dtype="<i2").astype(np.float32) / 32768.0
    if rate == 48000:   # average every 3 samples -> 16 kHz
        a = a[: a.size - a.size % 3].reshape(-1, 3).mean(axis=1)
    return a


def tidy(parts, language):
    """Join segments; start a new paragraph after a pause; drop English um / uh."""
    text, last_end = "", 0.0
    for s in parts:
        line = s.text.strip()
        if language == "en":
            line = re.sub(r"(?i)\b(um+|uh+|erm)\b[,.]?\s*", "", line).strip()
        if not line:
            continue
        line = line[0].upper() + line[1:]
        if text:
            text += "\n\n" if s.start - last_end > 1.5 else " "
        text, last_end = text + line, s.end
    return text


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
        segments, info = load_model().transcribe(audio, vad_filter=True, condition_on_previous_text=False)
        text = tidy(segments, info.language)
    with open(os.path.splitext(path)[0] + ".txt", "w", encoding="utf-8") as f:
        f.write(text + "\n")
    print(text)


if __name__ == "__main__":
    main()
