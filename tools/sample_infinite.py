"""Renders the infinite track with real CC0 samples from VCSL where it has them.

Usage: python3 tools/sample_infinite.py VCSL_DIR out.mp3

Sampled: tenor sax (VCSL), grand piano (VCSL Steinway B, no sustain pedal, close mic),
drum kit (VCSL). Everything else still comes from the General MIDI soundfont.
Notes come from tools/compose_infinite.py so the arrangement is the same.
"""
import os, re, subprocess, sys, tempfile, wave
from concurrent.futures import ThreadPoolExecutor

import numpy as np
import mido

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import compose_infinite as ci

VCSL, OUT = sys.argv[1], sys.argv[2]
SRC_RATE, RATE = 48000, 44100
SAMPLED = {"sax", "piano_high", "piano_low", "drums"}
NOTE_RE = re.compile(r"_([A-G]#?\d)(?=_)")
NAMES = {"C": 0, "D": 2, "E": 4, "F": 5, "G": 7, "A": 9, "B": 11}


def midi_of(token):
    m = re.match(r"([A-G])(#?)(\d)", token)
    return (int(m.group(3)) + 1) * 12 + NAMES[m.group(1)] + (1 if m.group(2) else 0)


def read_mono(path):
    raw = subprocess.run(["ffmpeg", "-loglevel", "error", "-i", path, "-ac", "1", "-ar", str(SRC_RATE),
                          "-f", "f32le", "-"], capture_output=True).stdout
    return np.frombuffer(raw, "<f4").copy()


def load_bank(files):
    """(midi note, samples) for every file whose name has a note."""
    out = []
    for f in files:
        m = NOTE_RE.search(os.path.basename(f))
        if m:
            out.append((midi_of(m.group(1)), f))
    with ThreadPoolExecutor(8) as pool:
        return [(n, a) for (n, _), a in zip(out, pool.map(lambda x: read_mono(x[1]), out))]


def wavs(folder, pattern=None, skip=()):
    res = []
    for root, dirs, files in os.walk(folder):
        if any(s in root for s in skip):
            continue
        for fn in files:
            if fn.endswith(".wav") and (pattern is None or re.search(pattern, fn)):
                res.append(os.path.join(root, fn))
    return sorted(res)


def pick(bank, note):
    """Nearest sampled note; (sample, base note)."""
    base, sample = min(bank, key=lambda b: (abs(b[0] - note), b[0]))
    return sample, base


def play(out, start, length, sample, base, note, vel, gain):
    semis = note - base
    step = 2 ** (semis / 12) * (SRC_RATE / RATE)
    n = int(min(length, len(sample) / step) * RATE)
    if n <= 0:
        return
    pos = np.arange(n) * step
    seg = np.interp(pos, np.arange(len(sample)), sample).astype(np.float32)
    fade = min(int(0.02 * RATE), n // 4)
    env = np.ones(n, np.float32)
    env[:fade] = np.linspace(0, 1, fade)
    tail = min(int(0.4 * RATE), n // 2)
    env[-tail:] *= np.linspace(1, 0, tail)
    seg *= env * gain * (vel / 127) ** 1.4
    end = min(len(out), start + n)
    out[start:end] += seg[: end - start]


def render_sampled(part, banks, folder_events):
    bank_of = banks[part]
    total = folder_events["total"]
    out = np.zeros((total, 2), np.float32)
    for lap in (0, 1):
        for beat, length, pitch, vel in ci.notes[part]:
            at = int((beat + lap * ci.BARS * 4) * 60 / ci.BPM * RATE)
            if part == "drums":
                sample, base = bank_of[pitch]
                mono_gain = 1.0
            else:
                sample, base = pick(bank_of, pitch)
                mono_gain = 1.0
            mono = np.zeros(total, np.float32)
            play(mono, at, length * 60 / ci.BPM, sample, base, pitch if part != "drums" else base, vel, mono_gain)
            out[:, 0] += mono
            out[:, 1] += mono
    return out


def main():
    banks = {}
    sax = wavs(os.path.join(VCSL, "Aerophones/Reed Aerophones/Tenor Saxophone"), r"NV_Main")
    banks["sax"] = load_bank(sax)
    piano = wavs(os.path.join(VCSL, "Chordophones/Zithers/Grand Piano, Steinway B/NoSus"), r"Close.*vl2_rr1")
    banks["piano_high"] = banks["piano_low"] = load_bank(piano)
    kit = {}
    for note, folder, name in [
        (36, "Membranophones/Struck Membranophones/Bass Drum 1", "BDrumNew_hit_v2_rr1"),
        (38, "Membranophones/Struck Membranophones/Snare Drum, Modern 1", "Snare2_HitNS_v2_rr1"),
        (42, "Idiophones/Struck Idiophones/Hi-Hat Cymbal", "HiHat_Close_rr1"),
        (46, "Idiophones/Struck Idiophones/Hi-Hat Cymbal", "HiHat_HitC_v1_rr1"),
        (49, "Idiophones/Struck Idiophones/Clash Cymbals 1", "cymbal_crash1"),
        (51, "Idiophones/Struck Idiophones/Suspended Cymbal 1", ""),
        (50, "Membranophones/Struck Membranophones/Tom 1", "rr1"),
        (47, "Membranophones/Struck Membranophones/Tom 1", "rr1"),
        (45, "Membranophones/Struck Membranophones/Tom 2", "rr1"),
        (43, "Membranophones/Struck Membranophones/Tom 2", "rr1"),
    ]:
        hits = wavs(os.path.join(VCSL, folder), name or None)
        if hits:
            kit[note] = (read_mono(hits[0]), 0)  # drums are not pitch-shifted
            base = kit[note]
    banks["drums"] = {n: (a, n if n not in (43, 45, 47, 50) else (47 if n in (47, 50) else 43)) for n, (a, _) in kit.items()}
    print({k: len(v) for k, v in banks.items() if k != "drums"}, "drum notes:", sorted(banks["drums"]))

    total = int(2 * ci.LOOP + RATE * 2)
    stems = {}
    for part in ci.PARTS:
        if part in SAMPLED:
            audio = render_sampled(part, banks, {"total": total})
            audio = audio[ci.LOOP:2 * ci.LOOP]
            level = np.sqrt((audio ** 2).mean()) + 1e-9
            _, db, pan, _ = ci.PARTS[part]
            stems[part] = audio * (10 ** (db / 20) / level)
        else:
            stems[part] = None
    rest = [p for p in ci.PARTS if p not in SAMPLED]
    with tempfile.TemporaryDirectory() as folder:
        with ThreadPoolExecutor(4) as pool:
            for p, audio in zip(rest, pool.map(lambda q: ci.render(q, folder), rest)):
                stems[p] = audio
        mix = sum(stems.values())
        mix *= 0.7 / np.abs(mix).max()
        wav = os.path.join(folder, "mix.wav")
        with wave.open(wav, "wb") as w:
            w.setnchannels(2); w.setsampwidth(2); w.setframerate(RATE)
            w.writeframes((mix * 32767).astype("<i2").tobytes())
        log = subprocess.run(["ffmpeg", "-i", wav, "-af", "ebur128", "-f", "null", "-"],
                             capture_output=True, text=True).stderr
        loudness = float(re.findall(r"I:\s+(-?[\d.]+) LUFS", log)[-1])
        gain = ci.LUFS - loudness
        subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", wav, "-af",
                        f"volume={gain}dB,alimiter=limit=0.84:level=false:latency=true",
                        "-ar", str(RATE), "-c:a", "libmp3lame", "-b:a", "192k", OUT], check=True)
    print(f"wrote {OUT}: {ci.LOOP / RATE:.1f}s, gain {gain:+.1f} dB")


if __name__ == "__main__":
    main()
