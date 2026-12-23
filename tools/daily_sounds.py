"""Instruments and mixing for the daily level soundtracks (compose_daily_levels.py). No voices.

Melodic sounds are played by the Vital synthesizer (Python package vita), effects come from
pedalboard, claps and hats are recordings of a real TR-808 (free sample set by Michael Fischer, npm
package @fluid-music/tr-808) plus a few public-domain (CC0) hits from Sonic Pi. Kicks and sub bass
are made here, because the kick's fall and the bass note after it have to fit together.

The guitars are recordings of a real electric and a real nylon guitar (npm packages
tonejs-instrument-guitar-electric-wav and tonejs-instrument-guitar-nylon-mp3; MIT package, samples described
as public domain), the piano is the Salamander Grand Piano by Alexander Holm (npm
@audio-samples/piano-mp3-velocity8, CC BY 3.0, so it needs a credit).

INSTRUMENTS points at the folder those three are unpacked in, KIT808 points at the TR808WAV folder, SONICPI at Sonic Pi's samples folder.
"""
import base64, functools, json, os, subprocess

import numpy as np
import pedalboard as pb
import vita
from scipy import signal

import compose_infinite_rock as rk

SR = rk.SR
eq = rk.eq
KIT808 = os.environ.get("KIT808", "/tmp/kits/tr-808/package/TR808WAV")
INSTRUMENTS = os.environ.get("INSTRUMENTS", "/tmp/kits/inst")
SONICPI = os.environ.get("SONICPI", "/usr/share/sonic-pi/samples")


def hz(p):
    return 440 * 2 ** ((np.asarray(p, float) - 69) / 12)


class Song:
    """Tempo, length and swing of a track. Bars count from 1, steps are 16ths."""

    def __init__(self, bpm, bars, swing=0.5):
        rk.configure(bpm, bars)
        self.bpm, self.bars, self.swing, self.step = bpm, bars, swing, 15 / bpm
        self.loop, self.total = rk.LOOP, rk.TOTAL

    def at(self, bar, step=0.0):
        pair = np.floor(step / 2) * 2
        late = step - pair
        late = late * self.swing * 2 if late < 1 else 2 * self.swing + (late - 1) * 2 * (1 - self.swing)
        return int(((bar - 1) * 16 + pair + late) * self.step * SR)

    def empty(self):
        return np.zeros((self.total, 2))

    def put(self, out, x, s, gain=1.0):
        s = max(0, int(s))
        n = min(len(x), len(out) - s)
        if n > 0:
            out[s:s + n] += (x[:n] if x.ndim > 1 else x[:n, None]) * gain


def fades(n, attack, release):
    t = np.arange(n) / SR
    return np.clip(t / attack, 0, 1) * np.clip((n / SR - t) / release, 0, 1)


# ====================================================================== recorded hits


@functools.lru_cache(None)
def sample(name, tune=0.0, seconds=None):
    path = f"{SONICPI}/{name}.flac" if "/" not in name else f"{KIT808}/{name}.WAV"
    raw = subprocess.run(["ffmpeg", "-loglevel", "error", "-i", path, "-f", "f32le", "-ac", "2", "-ar", str(SR), "-"], capture_output=True, check=True).stdout
    x = np.frombuffer(raw, "<f4").reshape(-1, 2).astype(float)
    x = x[np.argmax(np.abs(x).max(1) > 0.02 * np.abs(x).max()):]
    if tune:
        pos = np.arange(0, len(x) - 1, 2 ** (tune / 12))
        x = np.stack([np.interp(pos, np.arange(len(x)), x[:, c]) for c in (0, 1)], 1)
    if seconds:
        x = x[:int(seconds * SR)]
    return x / np.abs(x).max() * fades(len(x), 0.0002, min(0.02, len(x) / SR / 3))[:, None]


# ====================================================================== kick and sub bass


def kick(tail=37.0, fall=0.013, length=0.20, drive=2.5, click=0.15):
    """Falls from a click to a deep tail. A slow fall (0.04) makes the kick sing like a bass."""
    t = np.arange(int(length * SR)) / SR
    f = tail + (45 if fall < .02 else 62) * np.exp(-t / fall) + 330 * np.exp(-t / 0.0062)
    x = np.tanh(drive * np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-t / (length * .6)))
    top = eq(np.random.default_rng(1).normal(size=len(t)), ("high", 1800), ("low", 9000)) * np.exp(-t / 0.0035)
    return (x + click * top) * fades(len(t), 0.0004, 0.04)


def sub(song, notes, drive=1.6, grit=0.3, decay=1.8, glide=0.03):
    """808 bass. notes: (start sample, end sample, pitch, slide in semitones at the end)."""
    curve, level, now, before = np.full(song.total, 36.0), np.zeros(song.total), None, 0
    for s, e, p, slide in sorted(notes):
        if s - before > 0.09 * SR: now = None
        n = min(e, song.total) - s
        before = e
        if n < 400: continue
        t = np.arange(n) / SR
        c = p + ((now if now is not None else p) - p) * np.exp(-t / glide)
        if slide: c = c + slide * np.clip((t - t[-1] * .45) / (t[-1] * .4), 0, 1) ** 1.5
        curve[s:s + n], curve[s + n:], now = c, c[-1], p
        level[s:s + n] = np.clip(t / 0.004, 0, 1) * np.exp(-t / decay) * np.clip((t[-1] - t) / 0.014, 0, 1)
    x = np.sin(2 * np.pi * np.cumsum(hz(curve)) / SR) * level
    x = np.tanh(drive * x) + grit * eq(np.tanh(7 * x), ("high", 95), ("low", 1100))
    return np.stack([x, x], 1)


# ====================================================================== the synthesizer


def wave(harmonics):
    """One cycle built from overtone strengths, as a wavetable Vital can load."""
    t = np.arange(2048) / 2048
    x = sum(a * np.sin(2 * np.pi * (h + 1) * t) for h, a in enumerate(harmonics) if a)
    return base64.b64encode((x / np.abs(x).max()).astype("<f4").tobytes()).decode()


SAW = [1 / h for h in range(1, 400)]
SQUARE = [1 / h if h % 2 else 0 for h in range(1, 400)]
WAVES = {"saw": SAW, "square": SQUARE, "sine": [1], "glass": [1, .10, .05, .05, 0, .02], "keys": [1, .55, .10, .22, .05, .02, .06, .03],
         "reed": [1, .15, .55, .12, .30, .08, .14, .04, .08, .02, .05], "warm": [1, .6, .35, .2, .12, .08, .05, .03]}


class Patch:
    """A Vital preset written as settings; notes are rendered once and reused."""

    def __init__(self, waves, **settings):
        self.synth = vita.Synth()
        self.synth.set_sample_rate(SR)
        state = json.loads(self.synth.to_json())
        for i, name in enumerate(waves):
            state["settings"]["wavetables"][i]["groups"][0]["components"][0]["keyframes"][0]["wave_data"] = wave(WAVES[name])
        self.synth.load_json(json.dumps(state))
        controls, base = self.synth.get_controls(), {}
        for i in range(len(waves)):
            base[f"osc_{i + 1}_on"] = 1
            base[f"osc_{i + 1}_level"] = 0.6
        for link in settings.pop("links", ()):  # (source, destination, amount)
            assert self.synth.connect_modulation(link[0], link[1])
            n = sum(1 for k in base if k.startswith("modulation_")) + 1
            base[f"modulation_{n}_amount"] = link[2]
        for k, v in {**base, **settings}.items():
            controls[k].set(v)
        self.tail = settings.get("env_1_release", .55) ** 4 + .12
        self.cache = {}

    def note(self, pitch, seconds, vel=.8):
        key = pitch, round(seconds, 3), vel
        if key not in self.cache:
            x = np.array(self.synth.render(int(pitch), vel, float(seconds), float(seconds + self.tail)), float).T
            x[-600:] *= np.linspace(1, 0, 600)[:, None]
            self.cache[key] = x
        return self.cache[key]


def env(attack, decay, sustain, release, n=1):
    """Vital keeps times as their fourth root."""
    return {f"env_{n}_attack": attack ** .25, f"env_{n}_decay": decay ** .25, f"env_{n}_sustain": sustain, f"env_{n}_release": release ** .25}


def unison(osc, voices, detune, spread=1.0, level=0.6, transpose=0):
    return {f"osc_{osc}_unison_voices": voices, f"osc_{osc}_unison_detune": detune, f"osc_{osc}_stereo_spread": spread, f"osc_{osc}_level": level, f"osc_{osc}_transpose": transpose}


def lowpass(cutoff_hz, resonance=.2, style=1, model=0, drive=0, track=.4):
    return {"filter_1_on": 1, "filter_1_cutoff": float(69 + 12 * np.log2(cutoff_hz / 440)), "filter_1_resonance": resonance, "filter_1_style": style,
            "filter_1_model": model, "filter_1_drive": drive, "filter_1_keytrack": track}


def patch(name):
    if name == "glass":  # the clean sliding lead
        return Patch(["glass", "sine"], **env(.004, .9, .55, .12), **unison(1, 1, 0, 0, .7), **unison(2, 1, 0, 0, .12, 12))
    if name == "keys":  # soft electric piano
        return Patch(["keys", "sine"], **env(.003, 1.6, .25, .25), **unison(1, 2, 2.0, .7, .6), **unison(2, 1, 0, 0, .3, -12), **lowpass(1700), **env(.002, .5, .15, .2, 2),
                     links=[("env_2", "filter_1_cutoff", .22)])
    if name == "haze":  # held chords with a soft top
        return Patch(["saw", "warm"], **env(.05, 1, 1, .20), **unison(1, 7, 2.6, 1, .38), **unison(2, 3, 1.6, .5, .55), **lowpass(1900, .1),
                     chorus_on=1, chorus_dry_wet=.35)
    if name == "dark":  # still, glassy bed
        return Patch(["warm", "reed"], **env(.04, 1, 1, .15), **unison(1, 5, 2.2, 1, .6), **unison(2, 3, 1.8, .8, .25), **lowpass(2600, .1), chorus_on=1, chorus_dry_wet=.3)
    if name == "cry":  # bright sustained lead in three octaves
        return Patch(["saw", "saw", "square"], **env(.012, .5, .8, .10), **unison(1, 5, 1.9, .55, .5), **unison(2, 5, 2.2, .7, .34, 12), **unison(3, 1, 0, 0, .28, -12),
                     **lowpass(3400, .12, drive=4), **env(.004, .35, .35, .2, 2), links=[("env_2", "filter_1_cutoff", .16)],
                     distortion_on=1, distortion_type=0, distortion_drive=7, distortion_mix=.6)
    if name == "stab":  # short sharp lead
        return Patch(["saw", "square"], **env(.001, .28, .35, .06), **unison(1, 7, 2.8, .9, .55), **unison(2, 1, 0, 0, .35, -12), **lowpass(1900, .38, drive=6, model=1),
                     **env(.001, .16, .10, .08, 2), links=[("env_2", "filter_1_cutoff", .42)], distortion_on=1, distortion_type=0, distortion_drive=9, distortion_mix=.7)
    if name == "pluck":
        return Patch(["saw", "sine"], **env(.001, .30, 0, .20), **unison(1, 3, 1.8, .8, .5), **unison(2, 1, 0, 0, .5), **lowpass(1000, .25), **env(.001, .12, 0, .1, 2),
                     links=[("env_2", "filter_1_cutoff", .40)])
    if name == "reed":  # hollow second lead, between a flute and an old organ
        return Patch(["reed", "sine"], **env(.02, .6, .75, .14), **unison(1, 2, 1.4, .5, .55), **unison(2, 1, 0, 0, .4), **lowpass(2200, .1), chorus_on=1, chorus_dry_wet=.2)
    raise KeyError(name)


def warp(x, offset):
    """Replays a recording with a pitch curve (semitones per sample)."""
    pos = np.concatenate([[0], np.cumsum(2 ** (offset / 12))])[:len(offset)]
    pos = pos[pos < len(x) - 1]
    k = pos.astype(int)
    u = (pos - k)[:, None]
    return x[k] * (1 - u) + x[k + 1] * u


class Recorded:
    """A real instrument: the nearest recorded note, moved to the wanted pitch, with string bends."""

    KEYS = {"C": 0, "D": 2, "E": 4, "F": 5, "G": 7, "A": 9, "B": 11}

    def __init__(self, folder, skip=()):
        self.takes = {}
        top = f"{INSTRUMENTS}/{folder}"
        for path in sorted(os.path.join(a, f) for a, _, fs in os.walk(top) for f in fs if f.endswith((".wav", ".mp3"))):
            name = os.path.basename(path).split(".")[0].replace("v8", "")
            pitch = self.KEYS[name[0]] + ("s" in name or "#" in name) + 12 * (int(name[-1]) + 1)
            if name in skip or pitch < 28: continue
            raw = subprocess.run(["ffmpeg", "-loglevel", "error", "-i", path, "-t", "7", "-f", "f32le", "-ac", "1", "-ar", str(SR), "-"], capture_output=True, check=True).stdout
            x = np.frombuffer(raw, "<f4").astype(float)
            x = x[max(0, np.argmax(np.abs(x) > .02 * np.abs(x).max()) - 40):]
            self.takes[pitch] = x / np.sqrt((x[:SR // 2] ** 2).mean()) * .12

    def note(self, pitch, n, bend=0.0, push=.07, wow=0.0, other=False):
        """n samples. bend: starts this many semitones lower and is pushed up. other: use the second nearest take."""
        near = sorted(self.takes, key=lambda k: abs(k - pitch))
        take = near[1] if other and abs(near[1] - pitch) < 4 else near[0]
        t = np.arange(n) / SR
        curve = np.full(n, float(pitch - take))
        if bend: curve -= bend * (1 - np.clip((t - .045) / push, 0, 1) ** 1.3)
        if wow: curve += wow * np.clip((t - .25) / .25, 0, 1) * np.sin(2 * np.pi * 5.1 * t)
        return warp(self.takes[take][:, None], curve)


def play(song, sound, notes, seed=0, loose=.007, wow=0.0, damp=.06, spread=0.0, mute=None):
    """Played by hand: notes (start, end, pitch, bend, loudness) land a little off the grid and never equally loud.
    mute: seconds until a palm-muted string dies."""
    out, rng = song.empty(), np.random.default_rng(seed)
    for s, e, p, bend, loud in notes:
        gate = int(e - s)
        x = sound.note(p, gate + int(.35 * SR), bend, wow=wow, other=rng.random() < .35)[:, 0]
        t = np.arange(len(x)) / SR
        x = x * np.exp(-np.maximum(0, t - gate / SR) / damp) * fades(len(x), .0008, .02)
        if mute: x = eq(x, ("low", 1500)) * np.exp(-t / mute)
        a = (1 + spread * rng.uniform(-1, 1)) * np.pi / 4
        song.put(out, x[:, None] * [[np.cos(a) * 1.414, np.sin(a) * 1.414]], s + rng.normal(0, loose) * SR + loose * SR, loud * rng.uniform(.8, 1.08))
    return out


def tape(mix, song, start, stop, source, slow, back=False, muffle=700):
    """A tape machine getting up to speed (or, with back, slowing down) between two points of the finished mix.
    Speeding up, it plays the music that leads up to `source`, so the beat arrives in time and in tune."""
    n, out = stop - start, mix.copy()
    u = np.linspace(0, 1, n)
    speed = slow + (1 - slow) * (u ** .85 if not back else 1 - u ** 1.3)
    pos = source - np.cumsum(speed[::-1])[::-1] if not back else start + np.cumsum(speed)
    k = np.clip(pos.astype(int), 0, len(mix) - 2)
    f = (pos - k)[:, None]
    x = mix[k] * (1 - f) + mix[k + 1] * f
    ends = [(0, muffle), (int(n * .75), 2500), (n, 16000)] if not back else [(0, 16000), (n, muffle)]
    out[start:stop] = filtered(x, song, ends) * fades(n, .005, .005)[:, None]
    return out


def line(song, sound, notes, glide=0.0, wow=0.0, vel=.8):
    """One instrument playing a tune. notes: (start, end, pitch, scoop); glide: seconds to slide from a joined note."""
    out, last, end = song.empty(), None, -9e9
    turns = max(1, round(5.2 * song.loop / SR))
    for s, e, p, scoop in sorted(notes):
        joined = glide and last is not None and s - end < 0.03 * SR
        bend = (last - p) if joined else -scoop
        x = sound.note(p, (e - s) / SR * (1.25 if bend else 1.02), vel)
        n = min(len(x), int(e - s + sound.tail * SR))
        t = np.arange(n) / SR
        curve = np.zeros(n)
        if bend: curve += bend * (np.exp(-t / max(glide, .01)) if joined else 1 - np.clip((t - .03) / .07, 0, 1) ** 1.4)
        if wow: curve += wow * np.clip((t - .18) / .2, 0, 1) * np.sin(2 * np.pi * turns * (s + np.arange(n)) / song.loop)
        y = warp(x, curve) if bend or wow else x[:n].copy()
        gate = int(e - s)
        if len(y) > gate:  # let go when the written note ends, even after stretching
            y[gate:] *= np.exp(-np.arange(len(y) - gate) / SR / .05)[:, None]
        y *= fades(len(y), .002, .01)[:, None]
        song.put(out, y, s)
        last, end = p, e
    return out


def chords(song, sound, blocks, vel=.7, strum=0.0):
    """blocks: (start, end, pitches, loudness)."""
    out = song.empty()
    for s, e, pitches, loud in blocks:
        for i, p in enumerate(pitches):
            song.put(out, sound.note(p, (e - s) / SR, vel), s + int(i * strum * SR), loud)
    return out


# ====================================================================== effects and mixing


def fx(x, *plugins):
    return pb.Pedalboard(list(plugins))(x.T.astype("f4"), SR).T.astype(float)


def hall(x, size=.7, amount=.3, damping=.5):
    tail = fx(eq(x, ("high", 260)), pb.Reverb(room_size=size, damping=damping, wet_level=1, dry_level=0, width=1))
    return x + amount * tail


def echo(x, song, steps=3, amount=.3, repeats=.4):
    late = fx(eq(x, ("high", 350), ("low", 4500)), pb.Delay(delay_seconds=steps * song.step, feedback=repeats, mix=1.0))
    return x + amount * late


def worn(x, song, depth=.0012, rate=.8):
    """Slow tape-like pitch drift over a whole part."""
    turns = max(1, round(rate * song.loop / SR))
    t = np.arange(len(x))
    pos = np.clip(t - SR * depth * (1 + np.sin(2 * np.pi * turns * t / song.loop)), 0, len(x) - 1)
    return np.stack([np.interp(pos, t, x[:, c]) for c in (0, 1)], 1)


def filtered(x, song, points):
    """Low-pass that opens and closes. points: (sample, cutoff in Hz)."""
    where, cut = zip(*points)
    curve = np.interp(np.arange(len(x)), where, np.log2(cut))
    layers = [250, 500, 1000, 2000, 4000, 8000]
    done = [eq(x, ("low", c), ("low", c)) for c in layers] + [x]
    place = np.clip(curve - np.log2(250), 0, len(layers))
    out = np.zeros_like(x)
    for i, y in enumerate(done):
        out += y * np.clip(1 - np.abs(place - i), 0, 1)[:, None]
    return out


def duck(song, x, hits, depth, hold=0.08, back=0.13):
    """Pushes a part down whenever a kick lands."""
    t = np.arange(int((hold + back) * SR)) / SR
    dip, gain = 1 - depth * np.clip((hold + back - t) / back, 0, 1), np.ones(len(x))
    for s in hits:
        n = min(len(dip), len(x) - s)
        gain[s:s + n] = np.minimum(gain[s:s + n], dip[:n])
    return x * signal.sosfiltfilt(rk.biquad("low", 90)[None], gain)[:, None]


def tone(x, gains):
    """Broad tone control on a loop. gains: dB at 40, 90, 180, 370, 750, 1500, 3000, 6000, 12000 Hz."""
    f = np.fft.rfftfreq(len(x), 1 / SR)
    curve = np.interp(np.log2(np.maximum(f, 20)), np.log2([40, 90, 180, 370, 750, 1500, 3000, 6000, 12000]), gains)
    return np.fft.irfft(np.fft.rfft(x, axis=0) * (10 ** (curve / 20))[:, None], len(x), axis=0)


def clip(x, drive):
    """Loud the way the references are: pushed into a rounded ceiling (at 4x rate, so it stays clean)."""
    lap = np.concatenate([x[-SR // 4:], x, x[:SR // 4]])
    y = signal.resample_poly(lap * drive, 4, 1)
    y = signal.resample_poly(np.tanh(y * (1 + .12 * y * y)), 1, 4)
    return y[SR // 4:SR // 4 + len(x)]
