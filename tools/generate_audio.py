#!/usr/bin/env python3
"""Creates App/Resources/Audio: one recording for every word and every sentence.

  generate_audio.py free                         the open Supertonic voice, checked by speech recognition
  generate_audio.py elevenlabs --voice VOICE_ID  ElevenLabs; reads ELEVENLABS_API_KEY

Only missing or outdated recordings are made, so it is safe to stop and run again. The Audio workflow
runs it in parallel and commits the result. Needs ffmpeg, and for `free` espeak-ng and the packages in
requirements-audio.txt; tools/fetch_voice.sh downloads the two models.
"""
import argparse, json, os, re, subprocess, sys, time, urllib.error, urllib.request
from pathlib import Path

import numpy as np

ROOT = Path(__file__).resolve().parent.parent
AUDIO = ROOT / "App/Resources/Audio"
MANIFEST = ROOT / "data/audio.json"          # name -> [voice, text]: what each file says and who says it
RESPELL = ROOT / "data/respell.psv"          # word|spelling,spelling: other ways to write the same sound
MODELS = ROOT / "tools/sources/voice"
RATE = 24_000
ARTICLES = {"le": "l", "la": "la", "l’": "l", "les": "le"}


def wanted():
    """(file name, text, IPA or None) for everything the app says. Matches Word.spoken in FrenchCore."""
    for w in json.loads((ROOT / "App/Resources/words.json").read_text()):
        art = w.get("art") or ""
        text = w["fr"] if not art or "/" in art else art + w["fr"] if art.endswith("’") else f"{art} {w['fr']}"
        yield f"w{w['id']:04d}", text, ("" if "/" in art else ARTICLES.get(art, "")) + w["ipa"]
        for i, s in enumerate(w["s"]):
            yield f"s{w['id']:04d}-{i}", s["fr"], None


def save(samples: np.ndarray, rate: int, path: Path):
    """Trims silence, evens out the volume and writes a small AAC file."""
    a = np.asarray(samples, np.float32)
    loud = np.flatnonzero(np.abs(a) > max(np.abs(a).max() * 0.01, 1e-4))
    if len(loud) == 0:
        raise ValueError("silent recording")
    a = a[max(0, loud[0] - int(0.03 * rate)): loud[-1] + int(0.08 * rate)]
    active = a[np.abs(a) > np.abs(a).max() * 0.05]
    a = a * min(0.12 / float(np.sqrt(np.mean(active ** 2))), 0.95 / float(np.abs(a).max()))
    fade = min(len(a), int(0.02 * rate))
    a[-fade:] *= np.linspace(1, 0, fade)
    a = np.concatenate([np.zeros(int(0.05 * rate), np.float32), a, np.zeros(int(0.1 * rate), np.float32)])
    tmp = path.with_suffix(".part.m4a")
    subprocess.run(["ffmpeg", "-v", "error", "-y", "-f", "f32le", "-ar", str(rate), "-ac", "1", "-i", "-", "-ar", str(RATE),
                    "-c:a", "aac", "-b:a", "32k", "-map_metadata", "-1", "-movflags", "+faststart", str(tmp)],
                   input=a.astype("<f4").tobytes(), check=True)
    tmp.replace(path)


# ---- Free voice

def phonemes(text: str) -> str:
    out = subprocess.run(["espeak-ng", "-v", "fr", "--ipa", "-q", text], capture_output=True, text=True, check=True).stdout
    return plain(re.sub(r"\([a-z-]+\)", "", out))


def plain(ipa: str) -> str:
    """Reduces IPA to what matters here, so that dictionary and espeak notations can be compared."""
    ipa = re.sub(r"[ˈˌː‿\s.\-ə]", "", ipa).replace("œ̃", "ɛ̃").replace("ɹ", "ʁ").replace("ɡ", "g")
    for a, b in ("ɑ̃", "A"), ("ɔ̃", "O"), ("ɛ̃", "E"), ("r", "ʁ"), ("ɑ", "a"), ("ɔ", "o"), ("ɛ", "e"), ("œ", "ø"), ("ɥ", "y"), ("j", "i"), ("ii", "i"), ("ni", "ɲ"), ("ps", "bs"), ("pt", "bt"):
        ipa = ipa.replace(a, b)
    return ipa


def distance(a: str, b: str) -> float:
    """0 when the sounds match. A wrong last sound counts extra: it is what turns "bouger" into "bougère"."""
    d = list(range(len(b) + 1))
    for i, x in enumerate(a, 1):
        prev, d[0] = d[0], i
        for j, y in enumerate(b, 1):
            prev, d[j] = d[j], min(d[j] + 1, d[j - 1] + 1, prev + (x != y))
    return d[-1] / max(1, len(a)) + (0.2 if a[-1:] != b[-1:] else 0)


class FreeVoice:
    """Supertonic 3 (OpenRAIL-M). Each try is transcribed by Whisper and the most faithful one is kept."""

    def __init__(self, voice: int):
        import sherpa_onnx as so
        self.so, self.sid, self.name = so, voice, f"supertonic-{voice}"
        t = next(MODELS.glob("sherpa-onnx-supertonic-3*"))
        cfg = so.OfflineTtsSupertonicModelConfig(
            **{k: str(t / f"{k}.int8.onnx") for k in ("duration_predictor", "text_encoder", "vector_estimator", "vocoder")},
            tts_json=str(t / "tts.json"), unicode_indexer=str(t / "unicode_indexer.bin"), voice_style=str(t / "voice.bin"))
        self.tts = so.OfflineTts(so.OfflineTtsConfig(model=so.OfflineTtsModelConfig(supertonic=cfg, num_threads=4)))
        w = MODELS / "sherpa-onnx-whisper-small"
        self.asr = so.OfflineRecognizer.from_whisper(encoder=str(w / "small-encoder.int8.onnx"), decoder=str(w / "small-decoder.int8.onnx"),
                                                     tokens=str(w / "small-tokens.txt"), language="fr", num_threads=4)
        self.respell = dict(l.split("|", 1) for l in RESPELL.read_text().splitlines() if "|" in l and l[0] != "#") if RESPELL.exists() else {}

    def speak(self, text: str, speed: float, steps: int, voice: int):
        c = self.so.GenerationConfig()
        c.sid, c.speed, c.num_steps, c.extra = voice, speed, steps, {"lang": "fr"}
        g = self.tts.generate(text.replace("’", "'"), c)
        return np.array(g.samples, np.float32), g.sample_rate

    def hear(self, a, rate) -> str:
        s, pad = self.asr.create_stream(), np.zeros(int(rate * 0.4), np.float32)
        s.accept_waveform(rate, np.concatenate([pad, a, pad]))
        self.asr.decode_stream(s)
        return s.result.text.strip()

    def tries(self, text: str, ipa: str | None):
        end = "" if text[-1] in ".!?…" else "."
        yield from [(text + end, 1.0, 10, self.sid), (text + end, 0.9, 12, self.sid), (text[0].upper() + text[1:] + end, 0.95, 16, self.sid),
                    (text + (end and " !"), 0.95, 12, self.sid), (text + end, 0.85, 20, self.sid)]
        yield None      # good enough? Otherwise try other spellings and the other women's voices.
        spellings = [text] + [t for t in self.respell.get(text, "").split(",") if t]
        if ipa and text.endswith("er") and ipa.endswith("e"):
            spellings.insert(1, text[:-2] + "é")
        for voice in [self.sid, *(v for v in (3, 0, 2, 4) if v != self.sid)]:
            for t in spellings:
                for mark in (".", " !") if end else ("",):
                    yield t + ("" if t[-1] in ".!?…" else mark), 0.92, 14, voice

    def record(self, text: str, ipa: str | None):
        goal, best = plain(ipa) if ipa else phonemes(text), None
        for attempt in self.tries(text, ipa):
            if attempt is None:
                if best[0] <= 0.2:
                    break
                continue
            a, rate = self.speak(*attempt)
            heard = self.hear(a, rate)
            miss = distance(goal, phonemes(heard)) if heard else 1.0
            if best is None or miss < best[0]:
                best = (miss, heard, a, rate)
            if miss == 0:
                break
        return best[2], best[3], {"miss": round(best[0], 2), "heard": best[1]}


# ---- ElevenLabs

class ElevenLabs:
    # Flash v2.5 accepts language_code, which keeps single words such as "pain" from being read as English.
    MODEL = "eleven_flash_v2_5"

    def __init__(self, voice: str):
        self.voice, self.name = voice, f"elevenlabs-{voice}"
        self.key = os.environ.get("ELEVENLABS_API_KEY", "").strip() or sys.exit("Set ELEVENLABS_API_KEY first.")

    def record(self, text: str, _):
        body = {"text": text if text[-1] in ".!?…" else text + ".", "model_id": self.MODEL, "language_code": "fr",
                "voice_settings": {"stability": 0.7, "similarity_boost": 0.8, "speed": 0.92}}
        request = urllib.request.Request(
            f"https://api.elevenlabs.io/v1/text-to-speech/{self.voice}?output_format=pcm_{RATE}", json.dumps(body).encode(),
            {"xi-api-key": self.key, "Content-Type": "application/json"})
        for wait in (2, 5, 15, 40, None):
            try:
                with urllib.request.urlopen(request, timeout=60) as reply:
                    return np.frombuffer(reply.read(), "<i2").astype(np.float32) / 32768, RATE, {}
            except urllib.error.HTTPError as e:
                detail = e.read().decode(errors="replace")[:300]
                if e.code not in (429, 500, 502, 503) or wait is None:
                    sys.exit(f"ElevenLabs answered {e.code}: {detail}\nEverything made so far is saved. Run again to continue.")
            except urllib.error.URLError as e:
                if wait is None:
                    sys.exit(f"Could not reach ElevenLabs: {e.reason}")
            time.sleep(wait)


def main():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument("engine", choices=["free", "elevenlabs"])
    p.add_argument("--voice", help="ElevenLabs voice ID, or a number from 0 to 9 for the free voice")
    p.add_argument("--shard", default="0/1", help="for parallel runs: part/parts")
    p.add_argument("--only", help="comma-separated file names to make again, e.g. w0012,s0012-0")
    p.add_argument("--out", type=Path, help="write here instead of into the app, with a manifest.json")
    p.add_argument("--yes", action="store_true", help="do not ask before spending ElevenLabs credits")
    o = p.parse_args()
    if o.engine == "elevenlabs" and not o.voice:
        p.error("--voice is required for elevenlabs")
    engine = ElevenLabs(o.voice) if o.engine == "elevenlabs" else FreeVoice(int(o.voice or DEFAULT_VOICE))

    part, parts = map(int, o.shard.split("/"))
    manifest = json.loads(MANIFEST.read_text()) if MANIFEST.exists() else {}
    items = list(wanted())
    only = set(o.only.split(",")) if o.only else None
    todo = [(n, t, ipa) for n, t, ipa in items
            if (n in only if only else manifest.get(n, [])[:2] != [engine.name, t] or not (AUDIO / f"{n}.m4a").exists())][part::parts]
    print(f"{len(todo)} recordings to make, {sum(len(t) + 1 for _, t, _ in todo):,} characters.")
    if o.engine == "elevenlabs" and todo and not o.yes and input("Continue? [y/N] ").strip().lower() != "y":
        return

    out = o.out or AUDIO
    out.mkdir(parents=True, exist_ok=True)
    made, report = {}, []

    def write_manifest():
        if o.out:
            (out / f"manifest-{part}.json").write_text(json.dumps(made, ensure_ascii=False))
        else:
            finish(manifest | made, items)

    try:
        for i, (name, text, ipa) in enumerate(todo, 1):
            samples, rate, check = engine.record(text, ipa)
            save(samples, rate, out / f"{name}.m4a")
            made[name] = [engine.name, text] + ([check["miss"], check["heard"]] if check.get("miss") else [])
            if check.get("miss", 0) > 0.2:
                report.append((check["miss"], name, text, check["heard"]))
            if i % 50 == 0:
                print(f"{i}/{len(todo)}", flush=True)
    finally:
        write_manifest()
    for miss, name, text, heard in sorted(report, reverse=True):
        print(f"check {name}: “{text}” was heard as “{heard}” ({miss})")


def finish(manifest: dict, items: list):
    """Saves the manifest in order and removes recordings the app no longer uses."""
    names = [n for n, _, _ in items]
    MANIFEST.write_text("{\n" + ",\n".join(f"{json.dumps(n)}: {json.dumps(manifest[n], ensure_ascii=False)}" for n in names if n in manifest) + "\n}\n")
    for f in AUDIO.glob("*.m4a"):
        if f.stem not in set(names):
            f.unlink()


def collect(folder: Path):
    """Moves the results of a parallel run into the app: generate_audio.py collect FOLDER"""
    manifest = json.loads(MANIFEST.read_text()) if MANIFEST.exists() else {}
    for part in folder.rglob("manifest-*.json"):
        manifest |= json.loads(part.read_text())
    for f in folder.rglob("*.m4a"):
        f.replace(AUDIO / f.name)
    items = list(wanted())
    finish(manifest, items)
    missing = [n for n, _, _ in items if not (AUDIO / f"{n}.m4a").exists()]
    print(f"{len(items) - len(missing)} of {len(items)} recordings present")
    if missing:
        sys.exit(f"Missing: {', '.join(missing[:20])}")


DEFAULT_VOICE = "1"

if __name__ == "__main__":
    collect(Path(sys.argv[2])) if sys.argv[1:2] == ["collect"] else main()
