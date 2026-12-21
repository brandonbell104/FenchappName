#!/bin/bash
# Downloads the free French voice (Supertonic 3) and the recogniser that checks it (Whisper small).
set -euo pipefail
cd "$(dirname "$0")"; mkdir -p sources/voice; cd sources/voice
base=https://github.com/k2-fsa/sherpa-onnx/releases/download
for f in tts-models/sherpa-onnx-supertonic-3-tts-int8-2026-05-11 asr-models/sherpa-onnx-whisper-small; do
  [ -d "$(basename "$f")" ] || curl -sSfL --retry 5 "$base/$f.tar.bz2" | tar xj
done
