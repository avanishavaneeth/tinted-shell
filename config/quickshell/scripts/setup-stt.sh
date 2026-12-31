#!/usr/bin/env bash
# One-time setup for the voice recorder's local speech to text.
set -euo pipefail
venv="$HOME/.local/share/tint-stt"
# Python 3.15 has no onnxruntime packages yet, so use an older interpreter
py=$(command -v python3.14 || command -v python3.13 || true)
[ -n "$py" ] || { echo "Run: sudo dnf install python3.14" >&2; exit 1; }
"$py" -m venv --clear "$venv"
"$venv/bin/pip" install --upgrade pip
"$venv/bin/pip" install --only-binary=av,ctranslate2,onnxruntime,numpy faster-whisper numpy
echo "Downloading the speech model..."
"$venv/bin/python" -c 'import os; from faster_whisper import WhisperModel; WhisperModel(os.environ.get("WHISPER_MODEL", "base"), device="cpu", compute_type="int8")'
echo "Speech to text is ready."
