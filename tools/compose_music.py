# Original instrumental for PhaseFlipper: building drums, then violin theme, flute, piano, climax.
# Renders the whole track from code (no samples), so it is ours to upload to Roblox.
#   python3 tools/compose_music.py phaseflipper-theme.mp3   (needs numpy and ffmpeg)
import numpy as np, subprocess, sys
SR = 44100
BPM = 120
BEAT = 60 / BPM
BAR = 4 * BEAT
NBARS = 40
N = int(NBARS * BAR * SR) + SR * 3
rng = np.random.default_rng(7)
L = np.zeros(N); R = np.zeros(N); VERB = np.zeros(N)  # dry stereo + reverb send (mono)

def mtof(m): return 440.0 * 2 ** ((m - 69) / 12)
def t_of(bar, beat=0.0): return int(((bar - 1) * BAR + beat * BEAT) * SR)

def put(sig, start, pan=0.0, gain=1.0, send=0.25):
    end = min(start + len(sig), N)
    s = sig[: end - start] * gain
    l = np.cos((pan + 1) * np.pi / 4); r = np.sin((pan + 1) * np.pi / 4)
    L[start:end] += s * l * 1.41; R[start:end] += s * r * 1.41
    VERB[start:end] += s * send

def bandnoise(n, lo, hi):
    x = rng.standard_normal(n)
    X = np.fft.rfft(x); f = np.fft.rfftfreq(n, 1 / SR)
    X[(f < lo) | (f > hi)] = 0
    y = np.fft.irfft(X, n)
    return y / (np.abs(y).max() + 1e-9)

def env_ad(n, a, d):
    t = np.arange(n) / SR
    e = np.exp(-t / d)
    na = max(1, int(a * SR)); e[:na] *= np.linspace(0, 1, na)
    return e

# ---------- drums ----------
def kick():
    n = int(0.45 * SR); t = np.arange(n) / SR
    f = 45 + 90 * np.exp(-t / 0.035)
    ph = 2 * np.pi * np.cumsum(f) / SR
    return np.sin(ph) * np.exp(-t / 0.16) + 0.15 * bandnoise(n, 1000, 4000) * np.exp(-t / 0.006)
def taiko():
    n = int(1.2 * SR); t = np.arange(n) / SR
    f = 55 + 40 * np.exp(-t / 0.06)
    ph = 2 * np.pi * np.cumsum(f) / SR
    return np.sin(ph) * np.exp(-t / 0.45) + 0.35 * bandnoise(n, 60, 600) * np.exp(-t / 0.08)
def tom(pitch):
    n = int(0.5 * SR); t = np.arange(n) / SR
    f = pitch * (1 + 0.6 * np.exp(-t / 0.03))
    ph = 2 * np.pi * np.cumsum(f) / SR
    return np.sin(ph) * np.exp(-t / 0.18) + 0.25 * bandnoise(n, 200, 2500) * np.exp(-t / 0.03)
def snare():
    n = int(0.35 * SR); t = np.arange(n) / SR
    return 0.5 * np.sin(2 * np.pi * 190 * t) * np.exp(-t / 0.05) + bandnoise(n, 1500, 9000) * np.exp(-t / 0.09)
def hat():
    n = int(0.08 * SR); t = np.arange(n) / SR
    return bandnoise(n, 7000, 16000) * np.exp(-t / 0.018)
def crash():
    n = int(2.5 * SR); t = np.arange(n) / SR
    return bandnoise(n, 4000, 16000) * np.exp(-t / 0.55) * 0.5
def riser(seconds):
    n = int(seconds * SR); t = np.arange(n) / SR
    return bandnoise(n, 2000, 12000) * (t / seconds) ** 2.5

K, TK, SN, HT, CR = kick(), taiko(), snare(), hat(), crash()
TOMS = [tom(90), tom(120), tom(160)]

# ---------- tonal instruments (additive) ----------
def violin(m, dur, vel=1.0):
    n = int((dur + 0.35) * SR); t = np.arange(n) / SR
    f0 = mtof(m)
    vib = 1 + 0.006 * np.sin(2 * np.pi * 5.6 * t) * np.clip((t - 0.15) / 0.3, 0, 1)
    ph = 2 * np.pi * np.cumsum(f0 * vib) / SR
    y = np.zeros(n)
    for k in range(1, 18):
        if f0 * k > 9000: break
        amp = (1 / k) * (1.0 if k < 6 else 0.7 ** (k - 5))
        y += amp * np.sin(k * ph + k * 0.3)
    e = np.minimum(1, t / 0.07) * np.where(t < dur, 1, np.exp(-(t - dur) / 0.12))
    e *= 0.85 + 0.15 * np.sin(np.pi * np.clip(t / max(dur, 0.01), 0, 1))  # bow swell
    bow = 0.04 * bandnoise(n, 2000, 7000)
    return (y * 0.6 + bow) * e * vel
def flute(m, dur, vel=1.0):
    n = int((dur + 0.25) * SR); t = np.arange(n) / SR
    f0 = mtof(m)
    vib = 1 + 0.004 * np.sin(2 * np.pi * 5.0 * t) * np.clip((t - 0.12) / 0.25, 0, 1)
    ph = 2 * np.pi * np.cumsum(f0 * vib) / SR
    y = np.sin(ph) + 0.18 * np.sin(2 * ph) + 0.06 * np.sin(3 * ph)
    breath = 0.10 * bandnoise(n, f0 * 0.8, f0 * 3)
    e = np.minimum(1, t / 0.05) * np.where(t < dur, 1, np.exp(-(t - dur) / 0.08))
    chiff = 1 + 0.8 * np.exp(-t / 0.03)
    return (y + breath * chiff) * e * vel * 0.7
def pad(ms, dur, vel=1.0):
    n = int((dur + 1.0) * SR); t = np.arange(n) / SR
    y = np.zeros(n)
    for m in ms:
        for det in (-0.07, 0.0, 0.07):
            f0 = mtof(m + det)
            for k in range(1, 7):
                y += (1 / k) * np.sin(2 * np.pi * f0 * k * t + rng.uniform(0, 6.28))
    e = np.minimum(1, t / 0.6) * np.where(t < dur, 1, np.exp(-(t - dur) / 0.4))
    return y * e * vel / (len(ms) * 3)
def stab(ms, dur, vel=1.0):  # staccato strings
    n = int((dur + 0.15) * SR); t = np.arange(n) / SR
    y = np.zeros(n)
    for m in ms:
        f0 = mtof(m)
        for k in range(1, 10):
            y += (1 / k) * np.sin(2 * np.pi * f0 * k * t)
    e = np.minimum(1, t / 0.012) * np.exp(-t / 0.09)
    return y * e * vel / len(ms)
def bass(m, dur, vel=1.0):
    n = int((dur + 0.1) * SR); t = np.arange(n) / SR
    f0 = mtof(m); y = np.zeros(n)
    for k in range(1, 8):
        y += (1 / k) * np.sin(2 * np.pi * f0 * k * t)
    e = np.minimum(1, t / 0.008) * np.exp(-t / 0.25) * np.where(t < dur, 1, np.exp(-(t - dur) / 0.03))
    return y * e * vel

# ---------- harmony & melody ----------
# chord per bar over an 8-bar cycle (root midi in octave 2, triad tones in octave 4)
CYCLE = [("Dm", 38, [62, 65, 69]), ("Bb", 46, [58, 62, 65]), ("F", 41, [60, 65, 69]), ("C", 36, [60, 64, 67]),
         ("Dm", 38, [62, 65, 69]), ("Bb", 46, [58, 62, 65]), ("C", 36, [60, 64, 67]), ("A", 45, [61, 64, 69])]
def chord(bar): return CYCLE[(bar - 1) % 8]
THEME = [  # (bar in cycle, beat, beats, midi)
    (1, 0, 1.5, 69), (1, 1.5, .5, 74), (1, 2, 1, 77), (1, 3, .5, 76), (1, 3.5, .5, 74),
    (2, 0, 1.5, 77), (2, 1.5, .5, 74), (2, 2, 2, 70),
    (3, 0, 1, 72), (3, 1, 1, 77), (3, 2, 1.5, 81), (3, 3.5, .5, 79),
    (4, 0, 1.5, 79), (4, 1.5, .5, 76), (4, 2, 2, 72),
    (5, 0, 1, 69), (5, 1, .5, 74), (5, 1.5, .5, 76), (5, 2, 1, 77), (5, 3, 1, 81),
    (6, 0, 1.5, 82), (6, 1.5, .5, 81), (6, 2, 1, 77), (6, 3, 1, 74),
    (7, 0, 1, 76), (7, 1, 1, 79), (7, 2, 1, 84), (7, 3, .5, 82), (7, 3.5, .5, 81),
    (8, 0, 2, 81), (8, 2, 1, 76), (8, 3, 1, 73)]
def play_theme(start_bar, inst, transpose=0, vel=1.0, pan=0.0, send=0.3):
    for b, beat, beats, m in THEME:
        sig = inst(m + transpose, beats * BEAT * 0.95, vel)
        put(sig, t_of(start_bar + b - 1, beat), pan, 1.0, send)
def arp_counter(start_bar, bars, vel=0.6, pan=0.3):
    pat = [0, 1, 2, 3, 2, 1, 2, 3]  # flowing eighths over chord tones (+octave)
    for i in range(bars):
        _, _, tri = chord(start_bar + i)
        tones = [tri[0] + 12, tri[1] + 12, tri[2] + 12, tri[0] + 24]
        for j, p in enumerate(pat):
            put(flute(tones[p], BEAT * 0.45, vel * (0.8 + 0.2 * (j % 2 == 0))), t_of(start_bar + i, j * 0.5), pan, 1.0, 0.3)

def piano(m, dur, vel=1.0):
    n = int((dur + 1.2) * SR); t = np.arange(n) / SR
    f0 = mtof(m); y = np.zeros(n)
    B = 0.0004  # string stiffness: slightly sharp upper partials
    for k in range(1, 12):
        fk = f0 * k * np.sqrt(1 + B * k * k)
        if fk > 10000: break
        dk = 1.6 / (1 + 0.5 * k) * (220 / max(f0, 110)) ** 0.5
        y += (1 / k ** 1.3) * np.sin(2 * np.pi * fk * t) * np.exp(-t / dk)
    hammer = 0.15 * bandnoise(n, 800, 5000) * np.exp(-t / 0.008)
    e = np.minimum(1, t / 0.003) * np.where(t < dur, 1, np.exp(-(t - dur) / 0.25))
    return (y * 0.8 + hammer) * e * vel
def piano_arp(bar, vel=0.3, pan=0.2):
    _, root, tri = chord(bar)
    notes = [root + 24, tri[0], tri[1], tri[2], tri[0] + 12, tri[2], tri[1], tri[0]]
    for e, m in enumerate(notes):
        put(piano(m, BEAT * 0.9, vel * (1.0 if e == 0 else 0.75)), t_of(bar, e * 0.5), pan, 1.0, 0.35)
def piano_chord(bar, beat, vel=0.35, octave=0):
    _, root, tri = chord(bar)
    for m in [root + 12 + octave] + [x + octave for x in tri]:
        put(piano(m, BEAT * 1.8, vel), t_of(bar, beat), 0.1, 1.0, 0.35)

# ---------- arrangement ----------
def drums_main(bar, intensity=1.0, fill=False):
    for b in (0, 2.5, 3): put(K, t_of(bar, b), 0, 0.9 * intensity, 0.05)
    for b in (1, 3): put(SN, t_of(bar, b), 0.05, 0.5 * intensity, 0.2)
    for e in range(8): put(HT, t_of(bar, e * 0.5), 0.35, (0.18 if e % 2 else 0.28) * intensity, 0.05)
    put(TK, t_of(bar, 0), -0.1, 0.55 * intensity, 0.3)
    if fill:
        for i, b in enumerate(np.arange(2, 4, 0.25)):
            put(TOMS[2 - (i // 3) % 3], t_of(bar, b), [-0.4, 0, 0.4][i % 3], 0.45 * intensity, 0.2)
def strings_drive(bar, vel=0.35):
    _, _, tri = chord(bar)
    for e in range(8):
        if e in (0, 3, 6) or e % 2 == 1:
            put(stab(tri, BEAT * 0.4, vel * (1.2 if e in (0, 3, 6) else 0.7)), t_of(bar, e * 0.5), -0.3, 1.0, 0.2)
def bass_line(bar, vel=0.5):
    _, root, _ = chord(bar)
    for e in range(8):
        put(bass(root + (12 if e in (3, 7) else 0), BEAT * 0.4, vel), t_of(bar, e * 0.5), 0, 1.0, 0.03)
def pad_bar(bar, vel=0.25, octave=0):
    _, _, tri = chord(bar)
    put(pad([m + octave for m in tri] + [tri[0] - 12], BAR * 0.98, vel), t_of(bar), 0, 1.0, 0.5)

# Bars 1-8: drums build from a lone big drum to a full roll; a drone fades in.
for bar in range(1, 9):
    g = 0.35 + 0.65 * (bar - 1) / 7
    put(TK, t_of(bar, 0), 0, 0.8 * g, 0.35)
    if bar >= 2: put(TK, t_of(bar, 2), 0.1, 0.6 * g, 0.35)
    if bar >= 3:
        step = 0.5 if bar < 7 else 0.25
        for i, b in enumerate(np.arange(0, 4, step)):
            acc = 1.0 if (b % 1 == 0) else 0.6
            put(TOMS[(i // 2) % 3], t_of(bar, b), [-0.5, 0.1, 0.5][(i // 2) % 3], 0.32 * g * acc, 0.25)
    if bar >= 5:
        for e in range(8): put(HT, t_of(bar, e * 0.5), 0.35, 0.15 * g, 0.05)
        pad_bar(bar, 0.12 + 0.04 * (bar - 5))
    if bar >= 7: bass_line(bar, 0.25 * g)
for i, b in enumerate(np.arange(0, 4, 0.125)):  # snare roll into the drop
    put(SN, t_of(8, b), 0, 0.08 + 0.4 * i / 32, 0.25)
put(riser(BAR), t_of(8), 0, 0.15, 0.3)

for bar in range(5, 9): piano_arp(bar, 0.18 + 0.04 * (bar - 5))

# Bars 9-16: drop. Violin theme over full drums.
put(CR, t_of(9), 0.3, 0.35, 0.4)
for bar in range(9, 17):
    drums_main(bar, 0.9, fill=(bar == 16)); strings_drive(bar, 0.28); bass_line(bar, 0.5); pad_bar(bar, 0.12)
play_theme(9, violin, 0, 0.55, -0.15)

# Bars 17-24: flute takes the theme up an octave, violin harmonises below.
put(CR, t_of(17), -0.3, 0.3, 0.4)
for bar in range(17, 25):
    drums_main(bar, 1.0, fill=(bar == 24)); strings_drive(bar, 0.3); bass_line(bar, 0.5); pad_bar(bar, 0.14)
play_theme(17, flute, 12, 0.5, 0.25, 0.35)
play_theme(17, violin, -5, 0.3, -0.3)  # a fourth below: modal harmony

# Bars 25-28: breakdown. Big drums, pad, lone flute.
for bar in range(25, 29):
    put(TK, t_of(bar, 0), 0, 0.7, 0.4); pad_bar(bar, 0.2, 12)
    if bar == 28:
        for i, b in enumerate(np.arange(0, 4, 0.25)):
            put(TOMS[i % 3], t_of(bar, b), [-0.5, 0, 0.5][i % 3], 0.15 + 0.35 * i / 16, 0.25)
        put(riser(BAR), t_of(28), 0, 0.18, 0.3)
for b, beat, beats, m in THEME[:15]:  # first half of the theme, slow and soft
    if b <= 4: put(flute(m + 12, beats * BEAT * 0.95, 0.4), t_of(25 + b - 1, beat), 0.2, 1.0, 0.55)

for bar in range(25, 29):
    piano_arp(bar, 0.32, -0.2)
for bar in range(17, 25): piano_chord(bar, 0, 0.2, 12)

# Bars 29-38: climax. Violin theme, flute counter-melody, everything in.
put(CR, t_of(29), 0.3, 0.45, 0.4); put(CR, t_of(37), -0.3, 0.4, 0.4)
for bar in range(29, 39):
    drums_main(bar, 1.05, fill=(bar in (32, 36))); strings_drive(bar, 0.34); bass_line(bar, 0.55); pad_bar(bar, 0.16, 12)
play_theme(29, violin, 0, 0.6, -0.15)
play_theme(29, violin, -12, 0.3, 0.15)
arp_counter(29, 8, 0.32, 0.35)
put(violin(74, BAR * 1.9, 0.6), t_of(37), -0.15, 1.0, 0.4)
put(flute(81, BAR * 1.9, 0.4), t_of(37), 0.25, 1.0, 0.4)

for bar in range(29, 37):
    piano_chord(bar, 0, 0.28, 12); piano_chord(bar, 2, 0.2, 12)

# Bars 39-40: settle back to the opening drums so the track loops into itself.
for bar in (39, 40):
    put(TK, t_of(bar, 0), 0, 0.6, 0.35); put(TK, t_of(bar, 2), 0.1, 0.45, 0.35)
    pad_bar(bar, 0.14 - 0.05 * (bar - 39)); piano_arp(bar, 0.2 - 0.05 * (bar - 39))

# ---------- reverb & master ----------
def reverb(x, seed):
    r = np.random.default_rng(seed)
    n = int(2.2 * SR); t = np.arange(n) / SR
    ir = r.standard_normal(n) * np.exp(-t / 0.55)
    IR = np.fft.rfft(ir); f = np.fft.rfftfreq(n, 1 / SR)
    IR *= 1 / (1 + (f / 5000) ** 2)  # darker tail
    ir = np.fft.irfft(IR, n); ir[: int(0.02 * SR)] *= np.linspace(0, 1, int(0.02 * SR))
    ir /= np.sqrt((ir ** 2).sum())
    m = len(x) + n
    y = np.fft.irfft(np.fft.rfft(x, m) * np.fft.rfft(ir, m), m)[: len(x)]
    return y
wl, wr = reverb(VERB, 1), reverb(VERB, 2)
L2 = L + 0.55 * wl; R2 = R + 0.55 * wr
end = t_of(NBARS + 1)
mix = np.stack([L2[:end], R2[:end]], 1)
mix /= np.abs(mix).max()
mix = np.tanh(mix * 1.6) / np.tanh(1.6) * 0.92
pcm = (mix * 32767).astype(np.int16)
out = sys.argv[1]
subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-f", "s16le", "-ar", str(SR), "-ac", "2", "-i", "-",
                "-c:a", "libmp3lame", "-b:a", "192k", out], input=pcm.tobytes(), check=True)
print("wrote", out, f"{end / SR:.1f}s")
