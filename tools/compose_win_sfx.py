# Sound for the three biggest win animations (Black Hole, Thousand Cuts, Dragon Rider), packed
# into one file so only one upload is needed: each sits in its own SLOT-second window
# (shared/SfxConfig, `win`). Every hit below is at the second it happens in the animation, so
# if an animation's timing changes, change it here too, render again and upload again.
# Sound design (booms, wind, blades, fire, the dragon's voice) is synthesised here; drums,
# brass, strings, choir and koto are FluidR3 GM (MIT licence). All original, in A minor, the
# key of the game's other effects.
#   python3 tools/compose_win_sfx.py win-sfx.mp3 [folder for one wav per animation]
#   (needs numpy, scipy, mido, fluidsynth, fluid-soundfont-gm, ffmpeg)
import os, subprocess, sys, tempfile
import mido
import numpy as np
from scipy.io import wavfile
from scipy.signal import butter, fftconvolve, sosfilt

SR = 44100
SLOT = 13.0
SF2 = "/usr/share/sounds/sf2/FluidR3_GM.sf2"
ORDER = ["blackhole", "cuts", "dragon"]
LENGTH = {"blackhole": 8.5, "cuts": 8.0, "dragon": 12.5}  # keep in step with SfxConfig.win
rng = np.random.default_rng(7)

# --- building blocks ------------------------------------------------------------------
def n_of(s): return int(round(s * SR))
def tt(d): return np.arange(n_of(d)) / SR
def curve(d, *pts):  # straight lines through (second, value)
    return np.interp(tt(d), [p[0] for p in pts], [p[1] for p in pts])
def gcurve(d, *pts):  # the same for pitches and cutoffs: even steps in octaves
    return np.exp(np.interp(tt(d), [p[0] for p in pts], np.log([p[1] for p in pts])))
def osc(freq): return np.sin(2 * np.pi * np.cumsum(freq) / SR)
def saw(freq, top=9000):
    ph = 2 * np.pi * np.cumsum(freq) / SR
    out = np.zeros(len(freq))
    for h in range(1, 60):
        if h * freq.min() > top: break
        out += np.sin(h * ph) / h * (h * freq < top)
    return out
def smooth_noise(d, hz):  # slow random wobble, about -1..1
    k = max(4, int(d * hz) + 4)
    return np.interp(tt(d) * hz, np.arange(k), rng.uniform(-1, 1, k))
def mask(x, fn, win=2048):  # filter that moves: fn(freqs[:, None], times[None]) -> gain
    hop = win // 4
    w = np.hanning(win + 1)[:-1]
    pad = np.concatenate([np.zeros(win), x, np.zeros(win * 2)])
    idx = np.arange(0, len(pad) - win, hop)
    S = np.fft.rfft(np.stack([pad[i:i + win] * w for i in idx]), axis=1)
    f = np.fft.rfftfreq(win, 1 / SR)
    t = np.clip((idx - win / 2) / SR, 0, len(x) / SR)
    y = np.fft.irfft(S * fn(f[None, :], t[:, None]), n=win, axis=1) * w
    out = np.zeros(len(pad))
    for i, fr in zip(idx, y): out[i:i + win] += fr
    return out[win:win + len(x)] / 1.5
def band(d, centre, width, floor=0.0, win=1024):  # noise round a moving pitch, width in octaves
    c = lambda t: np.exp(np.interp(t, [p[0] for p in centre], np.log([p[1] for p in centre])))
    y = mask(rng.standard_normal(n_of(d)), lambda f, t: np.exp(-(np.log2(np.maximum(f, 1) / c(t)) / width) ** 2) + floor, win)
    return y / (np.abs(y).max() + 1e-9)
def low(d, cut, slope=2.0):  # noise under a moving cutoff
    c = lambda t: np.exp(np.interp(t, [p[0] for p in cut], np.log([p[1] for p in cut])))
    y = mask(rng.standard_normal(n_of(d)), lambda f, t: 1 / (1 + (f / c(t)) ** slope))
    return y / (np.abs(y).max() + 1e-9)
def filt(x, kind, hz, order=2): return sosfilt(butter(order, hz, kind, fs=SR, output="sos"), x, axis=0)
def edges(x, a=0.004, b=0.02):
    x = x.copy(); i, j = max(1, n_of(a)), max(1, n_of(b))
    x[:i] *= np.linspace(0, 1, i); x[-j:] *= np.linspace(1, 0, j)
    return x

class Mix:
    def __init__(self, name):
        self.n = n_of(LENGTH[name] + 1); self.dry = np.zeros((self.n, 2)); self.wet = np.zeros((self.n, 2)); self.notes = []
    def put(self, x, at, gain=1.0, pan=0.0, send=0.25, lead=0.0):  # pan -1..1, may be a curve
        i = n_of(at - lead)
        if x.ndim == 1:
            a = (np.asarray(pan) + 1) * np.pi / 4
            x = np.stack([x * np.cos(a), x * np.sin(a)], axis=1) * 1.2
        if i < 0: x = x[-i:]; i = 0
        x = x[: self.n - i] * gain
        self.dry[i:i + len(x)] += x; self.wet[i:i + len(x)] += x * send
    def play(self, prog, at, dur, notes, vel, pan=0.0):  # an instrument (GM number from 0) or "drums"
        for m in ([notes] if isinstance(notes, int) else notes): self.notes.append((prog, at, dur, m, vel, pan))
    def orchestra(self, gain, send):
        progs = sorted({(str(p), p, q) for p, _, _, _, _, q in self.notes}, key=lambda z: (z[0], z[2]))
        mid = mido.MidiFile(ticks_per_beat=960); track = mido.MidiTrack(); mid.tracks.append(track)
        ev = []; free = [c for c in range(16) if c != 9]; chan = {}
        for _, p, q in progs:
            c = 9 if p == "drums" else free.pop(0)
            chan[(p, q)] = c
            if p != "drums": ev.append((0, 0, mido.Message("program_change", channel=c, program=p)))
            ev.append((0, 0, mido.Message("control_change", channel=c, control=10, value=int(64 + 60 * q))))
            ev.append((0, 0, mido.Message("control_change", channel=c, control=7, value=110)))
        for p, at, dur, m, vel, q in self.notes:
            c = chan[(p, q)]
            ev.append((int(at * 1920), 2, mido.Message("note_on", channel=c, note=m, velocity=int(vel))))
            ev.append((int((at + dur) * 1920), 1, mido.Message("note_off", channel=c, note=m, velocity=0)))
        last = 0
        for at, _, msg in sorted(ev, key=lambda z: (z[0], z[1])):
            track.append(msg.copy(time=at - last)); last = at
        with tempfile.TemporaryDirectory() as d:
            mid.save(d + "/a.mid")
            subprocess.run(["fluidsynth", "-ni", "-q", "-R", "0", "-C", "0", "-g", "0.6", "-r", str(SR), "-O", "float", "-T", "wav", "-F", d + "/a.wav", SF2, d + "/a.mid"], check=True)
            x = np.frombuffer(subprocess.run(["ffmpeg", "-loglevel", "error", "-i", d + "/a.wav", "-f", "f32le", "-"], capture_output=True, check=True).stdout, np.float32).reshape(-1, 2)
        self.put(x.astype(np.float64), 0, gain, send=send)
    def finish(self, room=2.2, ride=None, wet=1.0):  # `ride`: level over time, room included (for silences)
        t = tt(room)
        ir = np.stack([filt(rng.standard_normal(len(t)), "low", 6500) for _ in "LR"], 1) * (np.exp(-6.9 * t / room) * np.minimum(1, t / 0.012))[:, None]
        ir /= np.sqrt((ir ** 2).sum(0))
        x = self.dry + wet * np.stack([fftconvolve(self.wet[:, c], ir[:, c])[: self.n] for c in (0, 1)], 1)
        # Phone speakers play nothing under 120 Hz or so: less down there, more air on top.
        x = filt(x, "high", 34); x = x - 0.45 * filt(x, "low", 120, 1) + 0.9 * filt(x, "high", 2400, 1)
        if ride: x *= np.interp(np.arange(self.n) / SR, [p[0] for p in ride], [p[1] for p in ride])[:, None]
        return x

# --- the sounds they share ------------------------------------------------------------
def boom(size=1.0, d=2.4, bright=7000):
    t = tt(d)
    sub = osc(38 + 95 * np.exp(-9 * t)) * np.exp(-2.6 * t / size)
    blast = low(d, [(0, bright), (0.12, bright * 0.45), (0.7, 420), (d, 110)]) * np.exp(-3.4 * t / size)
    rumble = low(d, [(0, 160), (d, 80)], 3) * np.exp(-1.7 * t / size) * (0.75 + 0.35 * smooth_noise(d, 13))
    crack = filt(rng.standard_normal(len(t)), "high", 1500) * np.exp(-55 * t) * 0.35
    return edges(np.tanh(1.7 * (0.95 * sub + 1.5 * blast + 0.7 * rumble + crack)), 0.001, 0.3)
def whoosh(d, peak, lo, hi, width=0.55):  # swells to `peak` seconds, then away
    t = tt(d)
    env = np.where(t < peak, (t / peak) ** 2.2, np.exp(-5 * (t - peak) / max(d - peak, 0.05)))
    return edges(band(d, [(0, lo), (peak, hi), (d, lo * 0.8)], width) * env)
def ring(freqs, d, decay):  # struck metal or glass
    t = tt(d)
    return edges(sum(np.sin(2 * np.pi * f * t + rng.uniform(0, 6)) * np.exp(-decay * (1 + 0.25 * i) * t) / (1 + 0.4 * i) for i, f in enumerate(freqs)), 0.0015, 0.05)
def knock(hz, d=0.16):  # a lump of road or gate hitting something
    t = tt(d)
    return edges(np.tanh(2 * (osc(hz * (1 + 0.5 * np.exp(-60 * t))) * np.exp(-28 * t) + 0.7 * band(d, [(0, hz * 5), (d, hz * 2)], 0.8, win=512) * np.exp(-40 * t))), 0.001)
def slash(d=0.3):  # a blade through the air; the edge of it is at 0.05
    t = tt(d)
    return edges(band(d, [(0, 900), (0.05, 6500), (0.12, 3600), (d, 1100)], 0.6, win=512) * np.where(t < 0.05, (t / 0.05) ** 2, np.exp(-20 * (t - 0.05))), 0.001)
def steel(root=2350, d=1.4, decay=5.5): return ring([root, root * 1.51, root * 2.17, root * 2.93, root * 3.61], d, decay)
def glass(d=1.8, count=130):
    out = np.zeros(n_of(d + 0.5))
    for _ in range(count):
        at = min(rng.exponential(0.28), d - 0.05); f = rng.uniform(2300, 8500)
        g = ring([f, f * 1.47, f * 2.09], 0.35, rng.uniform(14, 40)) * rng.uniform(0.15, 1) * np.exp(-1.1 * at)
        i = n_of(at); out[i:i + len(g)] += g[: len(out) - i]
    first = band(0.25, [(0, 7000), (0.25, 3500)], 0.9, win=512) * np.exp(-22 * tt(0.25)) * 3
    out[: len(first)] += first
    return out / np.abs(out).max()
def fire(d, env, body=700):  # roaring flames; `env` is their strength
    air = low(d, [(0, body), (d, body * 0.8)], 1.7) * (0.7 + 0.45 * smooth_noise(d, 22)) + 0.8 * low(d, [(0, 130), (d, 110)], 3) * (0.8 + 0.4 * smooth_noise(d, 9))
    hiss = band(d, [(0, 3200), (d, 2600)], 0.9) * (0.5 + 0.5 * np.abs(smooth_noise(d, 30)))
    return edges(np.tanh(1.8 * (air + 0.35 * hiss) * env), 0.005, 0.05)
def crackle(d, per_second):
    out = np.zeros(n_of(d + 0.1))
    for _ in range(int(d * per_second)):
        i = n_of(rng.uniform(0, d)); g = band(0.03, [(0, rng.uniform(1500, 5500)), (0.03, 1200)], 0.6, win=256) * np.exp(-170 * tt(0.03)) * rng.uniform(0.15, 1)
        out[i:i + len(g)] += g
    return out
def voice(d, pitch, env, open_, rough=0.65):  # the dragon: a huge throat. open_ 0 = growl, 1 = roar
    f0 = gcurve(d, *pitch) * (1 + 0.035 * smooth_noise(d, 14) + 0.012 * smooth_noise(d, 55))
    flutter = 0.5 + 0.5 * np.sin(2 * np.pi * np.cumsum(23 + 7 * smooth_noise(d, 5)) / SR)
    src = saw(f0) + 0.8 * saw(f0 * 0.5) + 0.35 * saw(f0 * 1.497)
    o = curve(d, *open_)
    src = np.tanh(1.6 * src) * (1 - rough * flutter) + rng.standard_normal(len(src)) * (0.25 + 0.55 * o) * (1 - 0.5 * flutter)
    at = lambda t: np.interp(t, [p[0] for p in open_], [p[1] for p in open_])
    def throat(f, t):
        k = at(t)
        g = 0.05 + 0.10 * k
        for f1, f2, w, a in ((170, 430, 0.5, 1.0), (420, 1050, 0.36, 0.8), (1300, 2500, 0.34, 0.45)):
            c = f1 * (f2 / f1) ** k
            g = g + a * (0.35 + 0.65 * k if f1 > 200 else 1) * np.exp(-(np.log2(np.maximum(f, 1) / c) / w) ** 2)
        return g / (1 + (f / (1500 + 6500 * k)) ** 2.5)
    y = mask(src, throat, 1024)
    y = np.tanh(2.4 * y / np.abs(y).max())
    return edges(y * curve(d, *env), 0.01, 0.05)
def deep(m, at, vel=127, pan=0.0):  # taiko and timpani together
    m.play(116, at, 1.2, 45, vel, pan); m.play(47, at, 1.4, 33, vel, 0.0)

# --- Black Hole: opens 0-0.75, you slide 0.55, come apart 1.15, winds in 2.3-2.6, dark,
#     supernova 2.8, you land 3.55, a small star is left -------------------------------
def blackhole():
    m = Mix("blackhole"); NOVA, LANDED = 2.8, 3.55
    # The hole: a drone that sinks and swells, beating faster as the disc speeds up.
    d = 2.62
    f = gcurve(d, (0, 62), (0.75, 49), (2.3, 44), (d, 92))
    spin = 0.6 + 0.4 * np.sin(2 * np.pi * np.cumsum(gcurve(d, (0, 3), (1, 5), (2.3, 9), (d, 34))) / SR)
    drone = np.tanh(1.5 * (osc(f) + 0.6 * osc(f * 1.007 * 2) + 0.22 * saw(f * 1.5, 1400)))
    m.put(edges(drone * spin * curve(d, (0, 0), (0.7, 0.75), (2.3, 1), (d, 0.9)), 0.05, 0.03), 0, 0.42, send=0.3)
    # Everything is dragged in: wind that climbs and circles from side to side.
    wind = band(d, [(0, 220), (0.8, 480), (2.2, 1300), (d, 5200)], 0.75) * curve(d, (0, 0), (0.5, 0.35), (1.5, 0.6), (2.45, 1), (d, 1))
    turn = np.sin(2 * np.pi * np.cumsum(gcurve(d, (0, 0.7), (1.5, 1.5), (d, 9))) / SR)
    m.put(edges(wind, 0.05, 0.02), 0, 0.62, 0.8 * turn, 0.3)
    m.put(boom(0.5, 0.9, 1800), 0.02, 0.4, send=0.5)  # the air goes...
    m.put(whoosh(1.0, 0.72, 130, 1100, 0.8), 0, 0.8, send=0.4)  # ...and it opens
    deep(m, 0.72, 92)
    # Slabs of road and gate letting go, whistling in.
    for i in range(15):
        at = 0.42 + 1.25 * (i / 15) ** 0.9 + rng.uniform(0, 0.05); side = rng.uniform(-0.9, 0.9)
        m.put(knock(rng.uniform(70, 210), 0.2), at, 0.34, side, 0.35)
        k = rng.uniform(0.45, 0.7)
        m.put(whoosh(k, k * 0.82, 260, rng.uniform(1300, 2600), 0.3), at + 0.05, 0.16, np.linspace(side, 0.1, n_of(k)), 0.3)
    m.put(edges(band(0.6, [(0, 1500), (0.6, 2300)], 0.25) * curve(0.6, (0, 0), (0.45, 1), (0.6, 0.4))), 0.55, 0.16, -0.2)  # tyres
    # You come apart: a run of metal, higher and higher.
    m.put(edges(np.tanh(3 * band(0.42, [(0, 500), (0.42, 3000)], 0.7, win=512)) * np.abs(smooth_noise(0.42, 70)), 0.002), 1.15, 0.4, 0, 0.3)
    for i in range(11): m.put(ring([420 * 1.13 ** i, 690 * 1.13 ** i, 1130 * 1.13 ** i], 0.3, 17), 1.15 + 0.034 * i + rng.uniform(0, 0.015), 0.15, rng.uniform(-0.6, 0.6), 0.4)
    # Choir and strings climbing with it.
    m.play(52, 0.35, 2.2, [45, 52], 78); m.play(52, 1.15, 1.4, [57, 58], 92); m.play(52, 1.75, 0.82, [64, 65], 108)
    m.play(44, 0.75, 1.8, [33, 45], 88); m.play(44, 1.55, 1.0, [57, 63], 100); m.play(44, 2.05, 0.5, [69, 75], 116)
    # A single point of light in the dark.
    s = tt(0.2)
    point = (np.sin(2 * np.pi * 2637 * s) + 0.5 * np.sin(2 * np.pi * 3951 * s)) * (s / 0.2) ** 2
    m.put(edges(point, 0.01, 0.002), 2.6, 0.13, 0, 0.0)
    # Supernova.
    m.put(boom(1.9, 4.2, 9000), NOVA, 1.0, send=0.35)
    m.put(boom(1.1, 2.0, 12000), NOVA, 0.35, -0.7, 0.4); m.put(boom(1.0, 2.0, 12000), NOVA + 0.03, 0.35, 0.7, 0.4)
    m.put(edges(band(1.6, [(0, 6500), (0.3, 2600), (1.6, 300)], 0.8) * np.exp(-2.4 * tt(1.6)), 0.002), NOVA, 0.5, send=0.4)  # jets
    deep(m, NOVA); m.play(55, NOVA, 0.9, [45, 57], 122); m.play("drums", NOVA, 2.5, [49, 57], 122)
    m.play(61, NOVA, 1.0, [45, 52, 57, 64], 120); m.play(57, NOVA, 1.1, [33, 45], 122)
    # Thrown clear, two turns over.
    d = LANDED - NOVA
    m.put(edges(band(d, [(0, 1900), (d, 750)], 0.4) * (0.35 + 0.65 * np.sin(2 * np.pi * 2 * tt(d) / d) ** 2), 0.08, 0.02), NOVA, 0.4, np.linspace(0.6, 0, n_of(d)), 0.25)
    m.put(boom(0.6, 1.0, 3500), LANDED, 0.62, send=0.25); m.put(knock(95, 0.3), LANDED, 0.6); deep(m, LANDED, 112)
    m.play("drums", LANDED, 1.5, [55], 90)
    # The little star that is left: open and warm, A minor turned to its major.
    at = LANDED + 0.05
    m.play(52, at, 3.4, [57, 64, 69, 73], 80); m.play(48, at, 3.4, [45, 52, 61, 64], 76)
    for i, n in enumerate([69, 73, 76, 81, 85, 88, 93]): m.play(46, at + 0.2 + 0.12 * i, 1.6, n, 84 - 4 * i, 0.4)
    for i in range(12):
        f = rng.choice([1760, 2217, 2637, 3520, 4435]); u = i / 12
        m.put(ring([f, f * 2.01], 1.0, 5), at + 0.7 + 3 * u + rng.uniform(0, 0.15), 0.05 * (1 - 0.6 * u), rng.uniform(-0.8, 0.8), 0.8)
    m.orchestra(0.85, 0.35)
    return m.finish(2.8, [(0, 1), (2.56, 1), (2.61, 0.16), (2.79, 0.16), (2.798, 1), (6.6, 1), (8.4, 0), (10, 0)])

# --- Thousand Cuts: roll back 0-0.45, ready 0.45-0.8, 15 cuts 0.8-1.89, slide to a stop
#     2.06, nothing, glint 3.03, pull back 3.21, it slides apart 3.46, shatters 3.86 -------
CUTS = [0.800, 1.100, 1.211, 1.306, 1.388, 1.459, 1.520, 1.572, 1.617, 1.662, 1.707, 1.752, 1.797, 1.842, 1.887]
def cuts():
    m = Mix("cuts"); BACKED, OUT, LET_GO, BLOW = 2.057, 3.207, 3.457, 3.857
    # Colour drains: the air is sucked out of the scene while the engine winds up.
    m.put(whoosh(0.8, 0.76, 200, 3600, 0.8), 0, 0.42, send=0.3)
    d = 0.8
    rev = saw(gcurve(d, (0, 70), (0.4, 95), (0.46, 105), (d, 265)), 5000) * (0.75 + 0.25 * osc(np.full(n_of(d), 31.0)))
    m.put(edges(np.tanh(1.6 * filt(rev, "low", 1700)) * curve(d, (0, 0.3), (0.45, 0.55), (0.78, 1), (d, 0)), 0.03, 0.01), 0, 0.34, -0.35, 0.15)
    m.put(edges(band(0.33, [(0, 1700), (0.33, 2500)], 0.22) * curve(0.33, (0, 0), (0.08, 1), (0.33, 0.8)), 0.01, 0.01), 0.47, 0.22, -0.4)  # tyres
    m.put(steel(3136, 0.5, 9), 0.66, 0.16, -0.4, 0.5)  # a glint
    # The first cut is you, straight through; then the storm, a koto running up under it.
    scale = [57, 60, 62, 64, 67, 69, 72, 74, 76, 79, 81, 84, 86, 88, 93]
    for i, at in enumerate(CUTS):
        big = i == 0; pan = 0.0 if big else (-1) ** i * rng.uniform(0.3, 0.9)
        k = 0.3
        sweep = np.linspace(-pan, pan, n_of(k)) if not big else np.linspace(-0.9, 0.9, n_of(k))
        m.put(slash(k), at + 0.02, 0.95 if big else 0.62, sweep, 0.35, lead=0.05)
        m.put(steel(rng.uniform(1900, 3300), 0.9 if big else 0.4, 5 if big else 11), at + 0.02, 0.22 if big else 0.12, pan, 0.45)
        m.play(107, at + 0.02, 0.5, scale[i], 104)
        if i in (0, 1, 3, 5, 7, 9, 11, 13): m.play(116, at + 0.02, 0.6, 45 + i // 3, 122 if big else 84 + i)
    m.put(boom(0.6, 1.0, 5000), 0.82, 0.55, send=0.3)
    # Sliding to a stop, and then nothing: a heart, and hardly any air.
    m.put(edges(band(0.55, [(0, 2300), (0.55, 1100)], 0.35) * np.exp(-5.5 * tt(0.55)), 0.01), BACKED, 0.42, np.linspace(0, 0.35, n_of(0.55)), 0.3)
    m.put(crackle(0.4, 60), BACKED, 0.25, 0.2)
    def heart(at, g):
        for dt, k in ((0, 1), (0.17, 0.7)):
            t = tt(0.3); m.put(edges(np.tanh(2 * osc(48 + 34 * np.exp(-40 * t)) * np.exp(-15 * t)), 0.004), at + dt, g * k, 0, 0.12)
    heart(2.45, 0.42); heart(2.98, 0.55)
    m.put(edges(band(1.1, [(0, 420), (1.1, 560)], 0.4) * curve(1.1, (0, 0), (0.5, 1), (1.1, 0.5))), 2.1, 0.05, 0.3)
    # One glint runs off you: the blade goes home.
    m.put(edges(band(0.16, [(0, 2600), (0.16, 6200)], 0.3, win=512) * curve(0.16, (0, 0), (0.14, 1), (0.16, 0.2))), 2.88, 0.13, 0.2)
    m.put(steel(2637, 2.0, 2.6), 3.03, 0.27, 0.2, 0.7)
    m.put(whoosh(0.3, 0.18, 300, 1500, 0.7), OUT, 0.42, send=0.3)
    # It lets go: slices of gate grinding past each other, strings leaning up.
    d = BLOW - LET_GO
    m.put(steel(1975, 0.6, 8), LET_GO, 0.17, -0.3, 0.5); m.put(slash(), LET_GO, 0.35, 0, 0.3, lead=0.05)
    m.put(edges(np.tanh(2 * band(d, [(0, 240), (d, 520)], 0.9)) * (0.6 + 0.4 * smooth_noise(d, 45)) * curve(d, (0, 0.3), (d - 0.05, 1), (d, 0)), 0.02, 0.01), LET_GO, 0.42)
    m.play(44, LET_GO, d - 0.06, [57, 64, 68, 74], 118); m.play(119, LET_GO - 0.25, d + 0.2, 60, 90)
    # Everything shatters and the colours are back.
    m.put(boom(1.5, 3.2, 9000), BLOW, 0.92, send=0.3)
    for p in (-0.75, 0.75): m.put(glass(1.9, 110), BLOW + (0.015 if p > 0 else 0), 0.55, p, 0.4)
    for i in range(16): m.put(knock(rng.uniform(80, 320)), BLOW + 0.1 + rng.exponential(0.35), 0.2, rng.uniform(-0.8, 0.8), 0.3)
    deep(m, BLOW); m.play("drums", BLOW, 2.5, [49, 52], 120); m.play(55, BLOW, 0.7, [45, 57], 116)
    m.play(61, BLOW, 1.5, [45, 52, 57, 60, 64], 118); m.play(48, BLOW, 2.6, [57, 60, 64, 69], 98); m.play(57, BLOW, 1.4, [33, 45], 118)
    # Embers, and the koto walking back down.
    for i, n in enumerate([76, 74, 72, 69, 64, 69]): m.play(107, BLOW + 1.25 + 0.26 * i, 1.6, n, 92 - 6 * i, 0.25)
    m.play(77, BLOW + 1.3, 1.9, 69, 58, -0.3)
    m.put(crackle(2.6, 16) * np.linspace(1, 0.1, n_of(2.7)), BLOW + 0.7, 0.16, 0, 0.3)
    m.orchestra(0.85, 0.32)
    # The storm's echo stops as you do; a breath is held before it blows.
    return m.finish(2.0, [(0, 1), (2.0, 1), (2.06, 0.75), (2.5, 0.75), (3.0, 1), (BLOW - 0.055, 1), (BLOW - 0.045, 0.1), (BLOW - 0.003, 0.1), (BLOW, 1), (6.4, 1), (7.9, 0), (10, 0)])

# --- Dragon Rider: eyes 0.3 and 0.95, blows 1.4 1.78 2.08, still 2.28, bursts out 2.5,
#     sweeps in 4.09, gate 4.15, you're on 4.34, pulls up 5.94, power to 6.83, fire till
#     8.33, a puff of flame at 9.2-11 ----------------------------------------------------
def dragon():
    m = Mix("dragon"); GLARE, HUSH, RISE, SMASH, PICK, STOP, ROAR = 0.95, 2.28, 2.5, 4.145, 4.337, 5.94, 6.827
    # Something breathing under the road.
    m.put(voice(0.8, [(0, 38), (0.8, 33)], [(0, 0), (0.25, 0.8), (0.8, 0)], [(0, 0), (0.8, 0.05)], 0.85), 0.25, 0.42, 0.15, 0.4)
    m.put(voice(1.4, [(0, 40), (0.5, 48), (1.4, 58)], [(0, 0), (0.1, 0.8), (0.7, 0.6), (1.33, 1), (1.4, 0)], [(0, 0.05), (1.4, 0.3)], 0.85), GLARE - 0.05, 0.42, 0.15, 0.35)
    m.put(steel(1760, 0.9, 6), GLARE, 0.12, 0.2, 0.7)  # the eyes gleam
    m.play(57, GLARE, 1.2, [33, 34], 96); m.play(44, GLARE, 1.3, [45, 46], 84); m.play(43, GLARE, 1.3, [33], 100)
    d = HUSH - GLARE
    m.put(edges(low(d, [(0, 70), (d, 190)], 3) * (0.75 + 0.4 * smooth_noise(d, 16)) * curve(d, (0, 0.1), (d, 1)), 0.05, 0.02), GLARE, 0.65)
    m.put(crackle(d, 45) * np.linspace(0.1, 1, n_of(d + 0.1)), GLARE, 0.25)
    for i, at in enumerate((1.4, 1.78, 2.08)):
        g = 0.6 + 0.17 * i
        m.put(boom(0.55 + 0.1 * i, 0.9, 2600 + 900 * i), at, 0.72 * g, send=0.25); deep(m, at, 96 + 14 * i)
        for _ in range(4 + 3 * i): m.put(knock(rng.uniform(90, 300)), at + rng.exponential(0.09), 0.3 * g, rng.uniform(-0.6, 0.6), 0.25)
    # Out of the road.
    m.put(boom(1.4, 3.0, 8000), RISE, 0.9, send=0.3); deep(m, RISE); m.play("drums", RISE, 2, [49], 118)
    for _ in range(16): m.put(knock(rng.uniform(70, 320), 0.2), RISE + 0.05 + rng.exponential(0.3), 0.28, rng.uniform(-0.8, 0.8), 0.3)
    m.put(voice(1.45, [(0, 85), (0.18, 150), (0.7, 128), (1.45, 62)], [(0, 0), (0.05, 1), (0.8, 0.85), (1.45, 0)], [(0, 0.4), (0.15, 1), (0.8, 0.85), (1.45, 0.1)]), RISE + 0.06, 0.62, curve(1.45, (0, 0.3), (1.45, -0.5)), 0.5)
    def thunder(at, g, pan):
        k = 2.2; t = tt(k)
        m.put(edges(np.tanh(2.5 * low(k, [(0, 5000), (0.1, 1500), (0.5, 260), (k, 90)]) * np.exp(-1.9 * t) * (0.55 + 0.6 * np.abs(smooth_noise(k, 11)))), 0.001, 0.3), at, g, pan, 0.4)
    thunder(RISE + 0.12, 0.4, -0.5)
    # The flight: wind that follows how fast and how near it is, from side to side.
    d = STOP - RISE
    speed = [(0, 1), (0.25, 0.55), (0.75, 0.3), (1.1, 0.35), (1.5, 0.75), (1.75, 1), (2.0, 0.7), (2.4, 0.35), (2.75, 0.75), (3.0, 0.85), (3.25, 0.4), (d, 0)]
    where = curve(d, (0, 0.6), (0.5, 0.2), (1.25, -0.9), (1.5, -0.7), (2.0, 0.7), (2.5, -0.2), (3.0, 0.7), (d, 0.8))
    air = band(d, [(t, 260 + 1500 * v) for t, v in speed], 0.85) * curve(d, *speed) * (0.8 + 0.3 * smooth_noise(d, 7))
    m.put(edges(air, 0.02, 0.05), RISE, 0.6, where, 0.25)
    m.put(edges(low(d, [(t, 90 + 140 * v) for t, v in speed], 3) * curve(d, *speed), 0.02, 0.05), RISE, 0.42, where * 0.5, 0.15)
    # Drums and brass: it hangs in the sky, then comes for you.
    for i, at in enumerate(np.linspace(2.92, SMASH, 9)[:-1]): m.play(116, at, 0.5, 45 if i % 4 == 0 else 50, 74 + 5 * i, 0.25 * (-1) ** i)
    m.play(60, 2.85, 0.58, [57, 64], 98); m.play(60, 3.43, 0.36, [60, 67], 104); m.play(60, 3.79, 0.33, [62, 69], 112)
    m.play(48, 2.85, 1.25, [45, 52, 57], 84); m.play(52, 3.4, 0.72, [57, 64], 94)
    m.put(whoosh(0.7, 0.55, 180, 1500, 0.8), 3.54, 0.5, curve(0.7, (0, -0.9), (0.7, 0.1)), 0.25)
    # Through the gate, claws along the road, and you're on its neck.
    m.put(boom(0.9, 1.6, 7000), SMASH, 0.72, send=0.25); deep(m, SMASH, 122); m.play("drums", SMASH, 1.5, [57], 108)
    for _ in range(18): m.put(knock(rng.uniform(150, 620)), SMASH + rng.exponential(0.16), 0.28, rng.uniform(-0.2, 0.9), 0.3)
    m.put(glass(0.9, 40), SMASH, 0.24, 0.4, 0.3)
    k = 0.34
    m.put(edges(np.tanh(3 * band(k, [(0, 2700), (k, 1900)], 0.3, win=512)) * (0.55 + 0.45 * smooth_noise(k, 90)) * curve(k, (0, 0.3), (0.08, 1), (k, 0))), 4.2, 0.24, np.linspace(-0.4, 0.5, n_of(k)), 0.3)
    m.put(knock(70, 0.35), PICK, 0.7, 0, 0.15); m.play(116, PICK, 0.8, 41, 112)
    m.put(steel(880, 0.8, 7), PICK, 0.07, 0, 0.6)
    # Riding it: the theme opens out for the loop.
    for at, dur, hi in ((PICK, 0.42, 69), (4.76, 0.40, 72), (5.16, 0.38, 76), (5.54, 0.44, 74)):
        m.play(60, at, dur, [hi - 12, hi - 5 if hi != 74 else 67], 112); m.play(48, at, dur + 0.05, [hi, hi - 12], 100); m.play(56, at, dur, hi, 92)
    m.play(57, PICK, 0.8, [33, 45], 108); m.play(57, 5.16, 0.76, [29, 41], 108); m.play(52, PICK, 1.6, [57, 64, 69], 96)
    for i in range(8): m.play(116, PICK + 0.2 * (i + 1), 0.4, 50 if i % 2 else 45, 84 + 3 * i, 0.3 * (-1) ** i)
    # Its weight comes down.
    m.put(boom(0.8, 1.3, 2600), STOP, 0.75, send=0.25); deep(m, STOP, 118)
    # Power runs up it, tail to head... and for an instant, nothing.
    d = ROAR - STOP - 0.09
    m.put(edges(np.tanh(1.4 * saw(gcurve(d, (0, 55), (d, 220)), 4500)) * (0.55 + 0.45 * np.sin(2 * np.pi * np.cumsum(gcurve(d, (0, 7), (d, 32))) / SR)) * curve(d, (0, 0.1), (d, 1)), 0.05, 0.01), STOP, 0.3, np.linspace(-0.6, 0.4, n_of(d)), 0.3)
    m.put(edges(band(d, [(0, 500), (d, 5500)], 0.6) * curve(d, (0, 0), (d, 1)) ** 1.5, 0.05, 0.01), STOP, 0.45, 0.2, 0.3)
    m.put(voice(d, [(0, 42), (d, 74)], [(0, 0), (d * 0.6, 0.6), (d, 1)], [(0, 0), (d, 0.35)], 0.85), STOP, 0.42, 0.35, 0.25)
    m.play(44, STOP, d - 0.02, [45, 52, 57], 106); m.play(44, STOP + 0.4, d - 0.42, [64, 68], 118); m.play(52, STOP + 0.2, d - 0.22, [57, 64, 68], 108)
    # The roar, and the fire.
    m.put(boom(1.7, 3.6, 9000), ROAR, 0.85, send=0.3); deep(m, ROAR); m.play("drums", ROAR, 3, [49, 52, 57], 122)
    d = 2.1
    m.put(voice(d, [(0, 95), (0.15, 172), (0.9, 150), (1.45, 128), (d, 58)], [(0, 0), (0.04, 1), (1.35, 0.95), (d, 0)], [(0, 0.5), (0.1, 1), (1.35, 0.95), (d, 0.1)], 0.6), ROAR, 0.8, curve(d, (0, 0.2), (d, 0.35)), 0.5)
    for p in (-0.6, 0.75): m.put(fire(2.0, curve(2.0, (0, 0), (0.07, 1), (1.1, 1), (1.55, 0.35), (2.0, 0)), 950), ROAR, 0.42, p, 0.2)
    thunder(ROAR + 0.05, 0.42, -0.6); thunder(ROAR + 0.32, 0.26, 0.7)
    m.play(61, ROAR, 1.5, [45, 52, 57, 64, 69], 122); m.play(57, ROAR, 1.6, [33, 45], 124); m.play(52, ROAR, 1.9, [57, 60, 64, 69], 118)
    m.play(48, ROAR, 1.8, [57, 64, 69, 76], 112); m.play(55, ROAR, 0.8, [45, 57], 116)
    for i in range(6): m.play(116, ROAR + 0.25 * (i + 1), 0.5, 45 if i % 2 else 41, 108 - 4 * i, 0.3 * (-1) ** i)
    # It stays there, breathing, with a last puff of flame.
    m.play(48, 8.62, 2.8, [45, 52, 57, 61], 80); m.play(60, 8.62, 2.3, [57, 64], 72); m.play(52, 8.62, 2.6, [57, 64, 69], 68); deep(m, 8.62, 92)
    m.put(crackle(3.4, 26) * np.linspace(1, 0.15, n_of(3.5)), 8.0, 0.22, 0.2, 0.25)
    m.put(voice(1.0, [(0, 46), (1.0, 38)], [(0, 0), (0.4, 0.7), (1.0, 0)], [(0, 0.05), (1.0, 0.05)], 0.85), 8.5, 0.3, 0.3, 0.35)
    m.put(fire(1.85, curve(1.85, (0, 0), (0.35, 0.35), (0.9, 1), (1.85, 0)), 700), 9.15, 0.34, 0.4, 0.25)
    m.put(voice(1.5, [(0, 52), (0.6, 70), (1.5, 42)], [(0, 0), (0.6, 0.8), (1.5, 0)], [(0, 0.05), (0.6, 0.35), (1.5, 0)], 0.8), 9.3, 0.32, 0.35, 0.35)
    m.orchestra(0.85, 0.34)
    return m.finish(2.6, [(0, 1), (HUSH - 0.03, 1), (HUSH + 0.03, 0.05), (RISE - 0.01, 0.03), (RISE, 1), (ROAR - 0.09, 1), (ROAR - 0.07, 0.08), (ROAR - 0.004, 0.08), (ROAR, 1), (10.4, 1), (12.4, 0), (14, 0)])

# --- level, limit, pack ---------------------------------------------------------------
def master(x, name):
    x = x[: n_of(LENGTH[name])]
    # Bring the quiet build-ups closer to the hits, by 7 dB at most.
    level = np.sqrt(np.maximum(fftconvolve((x ** 2).mean(1), np.hanning(n_of(0.35)) / np.hanning(n_of(0.35)).sum(), "same"), 1e-9))
    x = x * np.minimum(2.2, (level / level.max()) ** -0.3)[:, None]
    x = x / np.sqrt(np.mean(np.sort((x ** 2).mean(1))[-n_of(1.0):])) * 0.30  # its loudest second
    # A limiter that looks 5 ms ahead, so hits stay hits.
    peak = np.abs(x).max(1); w = n_of(0.005)
    need = np.maximum(1, np.lib.stride_tricks.sliding_window_view(np.pad(peak, (w, w)), 2 * w + 1).max(1) / 0.9)
    g = 1 / need; out = np.empty_like(g); k = np.exp(-1 / (0.12 * SR)); v = 1.0
    for i, a in enumerate(g): v = min(a, 1 - (1 - v) * k); out[i] = v
    soft = np.convolve(np.pad(out, w // 2, mode="edge"), np.ones(w // 2 * 2 + 1) / (w // 2 * 2 + 1), "valid")
    return np.clip(x * soft[:, None], -0.92, 0.92)

if __name__ == "__main__":
    full = np.zeros((n_of(SLOT * len(ORDER)), 2))
    for i, name in enumerate(ORDER):
        x = master({"blackhole": blackhole, "cuts": cuts, "dragon": dragon}[name](), name)
        full[n_of(i * SLOT): n_of(i * SLOT) + len(x)] = x
        if len(sys.argv) > 2:
            os.makedirs(sys.argv[2], exist_ok=True)
            wavfile.write(f"{sys.argv[2]}/{name}.wav", SR, (x * 32767).astype(np.int16))
    pcm = (full * 32767).astype(np.int16).tobytes()
    subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-f", "s16le", "-ar", str(SR), "-ac", "2", "-i", "-", "-c:a", "libmp3lame", "-b:a", "192k", sys.argv[1]], input=pcm, check=True)
    print("wrote", sys.argv[1])
