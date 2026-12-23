"""Composes and renders the soundtracks of the two daily levels, two versions of each to choose from.

Usage: python3 tools/compose_daily_levels.py haze|float|rush|plunge out.mp3 [stems_dir]
Needs: numpy scipy numba mido vita pedalboard, ffmpeg, and the drum recordings named in daily_sounds.py.

adam's brief: purely instrumental, each track with the vibe of at least one of his three
references. Tempo range, drum patterns, sound and balance were measured from them; every chord,
bass line and melody here is new. Each track is built on one short tune that keeps coming back.
  easier: haze    like the first reference: a kick on every beat, held chords, clean sliding lead
          float   the same calm sounds with the third one's long singing lead and bouncing kick
  harder: rush    like the second: club kicks over a huge sub bass, still chord, sharp riff
          plunge  like the third: falling kicks that are the bass, bright crying lead, stop-start
                  middle, then a climax with the first one's pounding beat
"""
import os, subprocess, sys, tempfile, wave

import numpy as np

import compose_infinite_rock as rk
import daily_sounds as d
from daily_sounds import SR, eq, sample


class Track(d.Song):
    """A song made of named sections."""

    def __init__(self, bpm, form, swing=0.5):
        super().__init__(bpm, sum(n for _, n in form), swing)
        self.part, self.first, self.starts = {}, {}, {}
        for name, length in form:
            s = len(self.part) + 1
            self.starts.setdefault(name, []).append(s)
            for b in range(s, s + length):
                self.part[b], self.first[b] = name, s

    def bars_of(self, *names):
        return [b for b, n in self.part.items() if n in names]

    def place(self, bar, notes, up=0):
        """(step, length, pitch, extra) in a phrase that starts at a bar -> samples."""
        return [(self.at(bar + int(s // 16), s % 16), self.at(bar + int((s + n) // 16), (s + n) % 16), p + up, x) for s, n, p, x in notes]

    def loop_in(self, names, notes, length, up=0):
        """Repeats a phrase of `length` bars through every section with one of these names."""
        out = []
        for name in names:
            for s in self.starts.get(name, []):
                size = sum(1 for b in self.first.values() if b == s)
                for k in range(0, size, length):
                    out += [n for n in self.place(s + k, notes, up) if n[0] < self.at(s + size)]
        return out

    def hits(self, sound, where, spread=0.0, seed=0, human=0.0):
        """where: (bar, step, loudness)."""
        out, rng = self.empty(), np.random.default_rng(seed)
        for bar, step, loud in where:
            x = sound
            if spread:
                a = (rng.uniform(-spread, spread) + 1) * np.pi / 4
                x = sound * np.array([np.cos(a), np.sin(a)]) * 1.414
            self.put(out, x, self.at(bar, step) + abs(rng.normal(0, human)) * SR, loud * rng.uniform(.92, 1.04))
        return out

    def swell(self, bar, bars=1):
        """A reversed splash and rising noise into a bar."""
        out = self.empty()
        x = sample("drum_splash_hard")[::-1]
        self.put(out, x[-min(len(x), self.at(bar)):], self.at(bar) - min(len(x), self.at(bar)), .7)
        s, e = self.at(bar - bars), self.at(bar)
        t = np.linspace(0, 1, e - s)[:, None]
        n = np.random.default_rng(bar).normal(size=(e - s, 2))
        out[s:e] += .25 * (eq(n, ("high", 500), ("low", 2000)) * (1 - t) + eq(n, ("high", 3500)) * t) * t ** 2
        return out


def finish(song, low, rest, cuts, drive, gains, out, dump, effect=None):
    """low and rest: {name: stereo part}. The bottom is clipped on its own first, so it doesn't choke the tune."""
    gate = np.ones(song.loop)
    for s, e in cuts:
        gate[s:e] = 0
    gate = np.convolve(gate, np.ones(200) / 200, "same")[:, None]
    bottom = sum(low.values())
    bottom = d.clip(bottom / np.percentile(np.abs(bottom), 99) , 1.1)
    top = sum(rest.values())
    mix = d.tone(bottom * .62 + top, gains) * gate
    if effect: mix = effect(mix)
    middle = mix.mean(1, keepdims=True)
    mix = d.clip(middle + .75 * (mix - middle), drive)  # the references are close to mono
    mix *= .93 / np.abs(mix).max()
    if dump:
        os.makedirs(dump, exist_ok=True)
        np.savez(dump + "/stems.npz", mix=mix.astype("f4"), bottom=bottom.astype("f4"), **{k: v.astype("f4") for k, v in rest.items()})
    with tempfile.TemporaryDirectory() as folder:
        with wave.open(folder + "/m.wav", "wb") as w:
            w.setnchannels(2); w.setsampwidth(2); w.setframerate(SR)
            w.writeframes((mix * 32767).astype("<i2").tobytes())
        subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", folder + "/m.wav", "-c:a", "libmp3lame", "-b:a", "192k", out], check=True)
    print(f"wrote {out}: {song.loop / SR:.1f}s")


def level(x, db):
    return rk.at_level(x, db)


# ====================================================================== EASIER 1: haze


def haze(out, dump):
    song = Track(101, [("intro", 2), ("hook", 8), ("low", 8), ("air", 8), ("hook", 8), ("low", 4), ("full", 8), ("end", 4)], .54)
    drums = song.bars_of("hook", "low", "full", "end")
    k = lambda bar: (bar - song.first[bar]) % 4
    # C sharp minor: A for six beats, B for two | C#m | G#m F#m
    A, B, C, G, F = [52, 57, 59, 61, 68], [54, 59, 61, 63, 68], [52, 56, 59, 63, 68], [51, 54, 59, 61, 66], [52, 57, 61, 64, 68]
    blocks, bed = [], []
    for bar in song.part:
        for s, n, c in {0: [(0, 16, A)], 1: [(0, 8, A), (8, 8, B)], 2: [(0, 16, C)], 3: [(0, 8, G), (8, 8, F)]}[k(bar)]:
            blocks.append((song.at(bar, s), song.at(bar, s) + int(n * song.step * SR), c, 1.0))
    pad = d.chords(song, d.patch("haze"), blocks)
    keys = d.chords(song, d.patch("keys"), blocks, .8, .028)
    pad = d.worn(pad * .8 + keys * 1.1, song, .0014, .7)
    open_ = [(0, 700), (song.at(3) - 1, 1500), (song.at(3), 5000)]
    for a, b in zip(song.starts["low"], song.starts["air"] + song.starts["full"]):
        open_ += [(song.at(a) - 1, 5000), (song.at(a), 1300), (song.at(b), 4500)]
    pad = d.hall(d.filtered(pad, song, open_ + [(song.at(47), 5000), (song.loop, 700), (song.total, 700)]), .75, .25)

    kicks = [(b, s, 1) for b in drums for s in (0, 4, 8, 12)]
    hits = [song.at(b, s) for b, s, _ in kicks]
    kick = song.hits(d.kick(37, length=.15, drive=2.4)[:, None] * [[1, 1]], kicks)
    roots = {0: (33, 33), 1: (33, 35), 2: (37, 37), 3: (32, 30)}
    bass = []
    for b in drums:
        r, q = roots[k(b)]
        for s, n, p in [[(0, 4, r), (7, 1.4, r + 12), (8, 3, q), (12, 3.6, q)], [(0, 2.6, r), (3, 1, r + 12), (4, 3, r), (8, 4, q), (12, 2, q), (14.5, 1.4, q + 12)],
                        [(0, 4, r), (6, 1.4, r + 12), (8, 4, r), (13, 3, r - 2)], [(0, 4, r), (4, 2, r), (7, 1, r + 12), (8, 4, q), (12, 4, q)]][k(b)]:
            t = song.at(b, s) + (int(.10 * SR) if s % 4 == 0 else 0)
            bass.append((t, song.at(b, s) + int(n * song.step * SR), p, 0))
    bass = d.sub(song, bass, 1.7, .22, glide=.010)

    clap = song.hits(sample("CP/CP", 0, .35), [(b, s, 1) for b in drums for s in (4, 12)])
    rim = song.hits(sample("RS/RS", -1), [(b, s, .8) for b in drums for s in ((2, 11) if k(b) % 2 else (2, 7, 10))], .3, 1, .003)
    hat = song.hits(sample("CH/CH"), [(b, s, (.9, .4, .7, .4)[s % 4]) for b in song.bars_of("hook", "full") for s in range(16) if s % 2 == 0 or s in (3, 11, 15)]
                    + [(b, s, .6) for b in song.bars_of("low", "end") for s in (2, 6, 10, 14)], .2, 2, .002)
    shake = song.hits(sample("MA/MA"), [(b, s, .5 + .3 * (s % 4 == 2)) for b in song.bars_of("full", "air") for s in range(0, 16, 2)], .4, 3, .003)

    tune = [(2, 2.6, 80, 2), (5, 1, 83, 0), (6, 4, 80, 0), (10, 2, 78, 0), (12, 5, 76, 0),
            (18, 2.6, 80, 2), (21, 1, 83, 0), (22, 4, 85, 0), (26, 2, 83, 0), (28, 5, 78, 0),
            (34, 2.6, 80, 2), (37, 1, 83, 0), (38, 4, 80, 0), (42, 2, 76, 0), (44, 5, 75, 0),
            (50, 2.6, 75, 2), (53, 1, 78, 0), (54, 4, 80, 0), (58, 2, 76, 0), (60, 4, 73, 0)]
    lead = d.line(song, d.patch("glass"), song.loop_in(["hook", "full"], tune, 4) + song.loop_in(["air"], tune, 4) + song.place(1, tune[10:]), .028, .10)
    lead = d.hall(d.echo(lead, song, 6, .25), .85, .5)
    under = [(0, 6, 61, 0), (6, 2, 64, 0), (8, 8, 68, 0), (16, 6, 61, 0), (22, 2, 64, 0), (24, 8, 66, 0), (32, 6, 68, 0), (38, 2, 66, 0), (40, 8, 63, 0), (48, 8, 59, 0), (56, 8, 61, 0)]
    second = d.line(song, d.patch("reed"), song.loop_in(["low", "full", "end"], under, 4), .06, .12)
    second = d.hall(d.echo(second, song, 3, .2), .7, .3)
    cry = d.hall(d.line(song, d.patch("cry"), song.loop_in(["full"], under, 4), .06, .1), .7, .3)

    swells = sum(song.swell(s) for s in (3, 19, 27, 39))
    boom = song.hits(sample("drum_splash_soft"), [(s, 0, .8) for s in (3, 19, 27, 39)])
    finish(song, {"kick": level(kick, -9.5), "bass": level(bass, -9.5)},
           {"pad": level(d.duck(song, pad, hits, .75), -19), "lead": level(d.duck(song, lead, hits, .3), -20), "second": level(d.duck(song, second, hits, .5), -21),
            "cry": level(d.duck(song, cry, hits, .5), -24), "clap": level(clap, -22), "rim": level(rim, -27), "hat": level(hat, -29), "shake": level(shake, -32), "fx": level(swells + boom, -29)},
           [(song.at(s) - int(1.6 * song.step * SR), song.at(s) - 200) for s in (3, 27, 39)], 1.75, GAINS["haze"], out, dump)


# ====================================================================== EASIER 2: float
CLUB = (0, 4, 8, 11, 14)


def float_(out, dump):
    song = Track(146, [("intro", 4), ("bloom", 16), ("glide", 16), ("clouds", 8), ("bloom", 16), ("end", 8)], .53)
    drums = song.bars_of("bloom", "glide", "end")
    k = lambda bar: (bar - song.first[bar]) % 8
    # G minor: Eb | F | Gm | Dm | Eb | F | Bb | Dm
    row = [[55, 58, 62, 65], [57, 60, 62, 65], [55, 58, 62, 65], [53, 57, 60, 64], [55, 58, 62, 67], [57, 60, 62, 67], [53, 58, 62, 65], [53, 57, 60, 65]]
    root = [39, 41, 43, 38, 39, 41, 34, 38]
    blocks = [(song.at(b), song.at(b) + int(16 * song.step * SR), row[k(b)], 1) for b in song.part]
    pad = d.worn(d.chords(song, d.patch("haze"), blocks) + .6 * d.chords(song, d.patch("dark"), blocks), song, .0016, 1.1)
    s = song.starts
    pad = d.hall(d.filtered(pad, song, [(0, 600), (song.at(5) - 1, 2500), (song.at(5), 3000), (song.at(s["glide"][0]), 5500), (song.at(s["clouds"][0]) - 1, 5500), (song.at(s["clouds"][0]), 1200),
                                        (song.at(s["bloom"][1]), 6000), (song.loop, 1200), (song.total, 600)]), .8, .3)
    kicks = [(b, x, 1 if x in (0, 8) else .9) for b in drums for x in CLUB if not (k(b) == 7 and x > 8)]
    hits = [song.at(b, x) for b, x, _ in kicks]
    kick = song.hits(d.kick(43, length=.16, drive=1.9, click=.10)[:, None] * [[1, 1]], kicks)
    bass = []
    for b in drums:
        for x, n, up in ((0, 7.6, 0), (8, 2.8, 0), (11, 4.6, 0)) if b % 2 else ((0, 3.8, 0), (4, 3.8, 0), (8, 5.6, 0), (14, 1.8, 12)):
            bass.append((song.at(b, x) + int(.07 * SR), song.at(b, x) + int(n * song.step * SR), root[k(b)] + up, 0))
    bass = d.sub(song, bass, 1.4, .18)
    clap = song.hits(sample("CP/CP", 1, .3), [(b, x, 1) for b in drums for x in (4, 12)])
    snap = song.hits(sample("perc_snap"), [(b, x, .8) for b in drums for x in ((7, 15) if b % 2 else (10,))], .4, 1, .003)
    hat = song.hits(sample("CH/CH", 1), [(b, x, .9 if x % 4 == 2 else .4) for b in drums for x in range(0, 16, 1 if k(b) % 4 == 3 else 2)], .25, 2, .002)
    shake = song.hits(sample("MA/MA"), [(b, x, .7 if x % 4 == 2 else .4) for b in song.bars_of("glide", "clouds") for x in range(0, 16, 2)], .4, 3, .003)

    tune = [(0, 6, 74, 0), (6, 2, 72, 0), (8, 8, 70, 0), (16, 6, 72, 0), (22, 2, 74, 0), (24, 7, 69, 0), (32, 6, 70, 0), (38, 2, 72, 0), (40, 4, 74, 0), (44, 4, 77, 0), (48, 6, 74, 0), (54, 2, 72, 0), (56, 7, 69, 0),
            (64, 6, 74, 0), (70, 2, 72, 0), (72, 8, 70, 0), (80, 6, 72, 0), (86, 2, 74, 0), (88, 7, 77, 0), (96, 6, 79, 0), (102, 2, 77, 0), (104, 8, 74, 0), (112, 6, 77, 0), (118, 2, 74, 0), (120, 7, 72, 0)]
    cry = d.line(song, d.patch("cry"), song.loop_in(["glide"], tune, 8) + song.place(s["bloom"][1], tune) + song.place(s["bloom"][1] + 8, tune), .03, .16)
    cry = d.hall(d.echo(eq(cry, ("low", 5200)), song, 3, .25), .8, .4)
    soft = d.line(song, d.patch("reed"), song.loop_in(["bloom", "clouds"], tune, 8), .05, .14)
    soft = d.hall(d.echo(soft, song, 3, .3), .85, .45)
    air = d.line(song, d.patch("glass"), song.loop_in(["clouds"], tune, 8, 12) + song.place(s["bloom"][1] + 8, [n for n in tune if n[1] < 7], 12), .05, .1)
    air = d.hall(d.echo(air, song, 6, .3), .9, .6)
    run = []
    for b in song.bars_of("bloom", "glide", "clouds", "end"):
        c = row[k(b)]
        run += song.place(b, [(x, 1.4, c[i] + 12, 0) for x, i in zip((0, 3, 6, 8, 11, 14), (0, 2, 3, 1, 3, 2))])
    pluck = d.hall(d.echo(d.line(song, d.patch("pluck"), run), song, 3, .4), .75, .35)
    starts = [5, s["glide"][0], s["clouds"][0], s["bloom"][1], s["end"][0]]
    noise = sum(song.swell(x) for x in starts[:4]) + song.hits(sample("drum_splash_soft"), [(x, 0, .8) for x in starts])
    finish(song, {"kick": level(kick, -10), "bass": level(bass, -11)},
           {"pad": level(d.duck(song, pad, hits, .65), -19), "cry": level(d.duck(song, cry, hits, .4), -18.5), "soft": level(d.duck(song, soft, hits, .4), -20), "air": level(air, -25),
            "pluck": level(d.duck(song, pluck, hits, .35), -24), "clap": level(clap, -22), "snap": level(snap, -28), "hat": level(hat, -29), "shake": level(shake, -32), "fx": level(noise, -29)},
           [(song.at(x) - int(1.6 * song.step * SR), song.at(x) - 200) for x in (5, s["bloom"][1])], 1.6, GAINS["float"], out, dump)


# ====================================================================== HARDER 1: rush


def rush(out, dump):
    song = Track(158, [("intro", 2), ("drop", 16), ("cut", 8), ("drop", 8), ("still", 8), ("build", 2), ("last", 24), ("end", 4)])
    beat = song.bars_of("drop", "cut", "last", "end")
    s = song.starts
    i = lambda bar: bar - song.first[bar]
    # F sharp minor. Bass and kick move together in two-bar steps, the chord above stays put.
    steps = [[(0, 40), (4, 40), (8, 37), (12, 30), (20, 30), (26, 30)], [(0, 40), (4, 40), (8, 42), (12, 33), (20, 33), (26, 33)],
             [(0, 38), (4, 38), (8, 40), (12, 33), (20, 33), (26, 33)], [(0, 38), (4, 38), (8, 37), (12, 30), (20, 30), (26, 30)]]
    kicks, bass = [], []
    for b in beat:
        if i(b) % 2: continue
        row = steps[i(b) // 2 % 4]
        for j, (x, p) in enumerate(row):
            end = row[j + 1][0] if j + 1 < len(row) else 32
            kicks.append((b + x // 16, x % 16, 1))
            up = 12 if p < 37 and (song.part[b] == "cut" or b < s["drop"][0] + 8) else 0
            bass.append((song.at(b + x // 16, x % 16) + int(.035 * SR), song.at(b, 0) + int(end * song.step * SR) - 200, p + up, 12 if x == 26 and i(b) % 8 == 6 else 0))
        if song.part[b] == "last" and i(b) >= 8:
            kicks += [(b + 1, 14, .85)]
    roll = [(s["build"][0], x, .8) for x in range(0, 16, 4)] + [(s["build"][0] + 1, x, .8) for x in range(0, 12, 2)]
    hits = [song.at(b, x) for b, x, _ in kicks + roll]
    kick = song.hits(d.kick(41, length=.13, drive=3, click=.25)[:, None] * [[1, 1]], kicks + roll)
    bass = d.sub(song, bass, 2.4, .40, 2.6, .022)

    blocks = []  # still for four bars, then one note moves
    for b in song.part:
        if i(b) % 2 == 0:
            blocks.append((song.at(b), song.at(b) + int(32 * song.step * SR), [54, 57, 61, 64, 68] if i(b) % 8 < 4 else [54, 57, 62, 64, 69], 1))
    pad = d.chords(song, d.patch("dark"), blocks) + .35 * d.chords(song, d.patch("haze"), blocks)
    pad = d.hall(d.filtered(pad, song, [(0, 1500), (song.at(3), 5000), (song.at(s["still"][0]) - 1, 5000), (song.at(s["still"][0]), 900), (song.at(s["last"][0]) - 1, 7000), (song.at(s["last"][0]), 5000), (song.total, 1500)]), .7, .3)

    clap = song.hits(sample("CP/CP", 0, .3), [(b, x, 1) for b in beat if song.part[b] != "cut" for x in (4, 12)] + [(s["build"][0] + 1, x, .4 + x / 24) for x in range(12)])
    snare = song.hits(sample("sn_dub", 2), [(b, x, .9) for b in beat if song.part[b] != "cut" for x in (4, 12)])
    hats = [(b, x, .95 if x % 4 == 2 else .5) for b in beat for x in range(0, 16, 2)]
    hats += [(b, x, .55) for b in beat if i(b) % 4 == 3 for x in (12.67, 13.33, 14.67, 15.33)] + [(b, x, .5) for b in beat if i(b) % 4 == 1 for x in (7, 7.5, 9)]
    hat = song.hits(sample("CH/CH", 1.5), hats, .3, 2)
    ohat = song.hits(sample("OH/OH25"), [(b, x, .8) for b in song.bars_of("drop", "last") for x in (2, 6, 10, 14)], .15, 3)
    perc = song.hits(sample("RS/RS"), [(b, x, .8) for b in beat for x in ((6, 15) if b % 2 else (3, 9))], .5, 4) + song.hits(sample("LC/LC75", 5), [(b, x, .7) for b in beat if i(b) % 4 == 3 for x in (10, 13, 14)], .5, 5)

    first = [(0, 1.8, 73, 0), (3, 1.8, 73, 0), (6, 1.4, 76, 0), (8, 1.8, 73, 0), (11, 1.8, 71, 0), (14, 1.4, 69, 0)]
    high = [(0, 1.8, 74, 0), (3, 1.8, 74, 0), (6, 1.4, 78, 0)]
    riff = first + [(16, 2.6, 69, 0), (20, 1.8, 68, 0), (23, 1.8, 64, 0), (26, 4, 66, 0)]
    riff += [(x + 32, n, p, 0) for x, n, p, _ in first + [(16, 2.6, 73, 0), (20, 1.8, 76, 0), (23, 1.8, 78, 0), (26, 4, 76, 0)]]
    riff += [(x + 64, n, p, 0) for x, n, p, _ in high + [(8, 1.8, 76, 0), (11, 1.8, 73, 0), (14, 1.4, 71, 0), (16, 2.6, 73, 0), (20, 1.8, 71, 0), (23, 1.8, 69, 0), (26, 4, 71, 0)]]
    riff += [(x + 96, n, p, 0) for x, n, p, _ in high + [(8, 1.8, 80, 0), (11, 1.8, 78, 0), (14, 1.4, 76, 0), (16, 2.6, 73, 0), (20, 1.4, 73, 0), (22, 1.4, 73, 0), (24, 1.4, 76, 0), (26, 5, 73, 0)]]
    stab = d.line(song, d.patch("stab"), song.loop_in(["drop", "last"], riff, 8) + song.place(s["end"][0], riff[:20]))
    stab = d.hall(d.echo(stab, song, 3, .18, .25), .5, .16)
    pluck = d.line(song, d.patch("pluck"), song.loop_in(["drop", "cut", "last", "end"], riff, 8, 12)) + d.line(song, d.patch("glass"), song.loop_in(["cut", "still"], riff, 8))
    pluck = d.hall(d.echo(pluck, song, 3, .35), .7, .3)
    long = [(0, 12, 73, 0), (12, 4, 76, 0), (16, 14, 80, 0), (32, 12, 78, 0), (44, 4, 76, 0), (48, 14, 73, 0), (64, 12, 74, 0), (76, 4, 78, 0), (80, 14, 81, 0), (96, 12, 80, 0), (108, 4, 78, 0), (112, 15, 73, 0)]
    cry = d.line(song, d.patch("cry"), song.place(s["last"][0] + 8, long) + song.place(s["last"][0] + 16, long) + song.place(s["still"][0], long, -12), .07, .16)
    cry = d.hall(d.echo(cry, song, 3, .25), .8, .35)
    siren = d.line(song, d.patch("glass"), [n for x in (s["drop"][1], s["last"][0], s["last"][0] + 8, s["last"][0] + 16) for y in (2, 6) for n in song.place(x + y, [(0, 3, 85, 5), (4, 3, 85, 5), (8, 7, 88, 5)])], 0, .3)
    siren = d.hall(d.echo(siren, song, 3, .35), .8, .5)
    big = [3, 11, s["cut"][0], s["drop"][1], s["still"][0], s["last"][0], s["last"][0] + 8, s["last"][0] + 16, s["end"][0]]
    noise = sum(song.swell(x, 2 if x > 4 else 1) for x in (3, 11, s["drop"][1], s["last"][0], s["last"][0] + 8)) + song.hits(sample("drum_splash_hard"), [(x, 0, .9) for x in big])
    impact = song.hits(sample("misc_cineboom", 0, 2.5), [(x, 0, 1) for x in (3, s["still"][0], s["last"][0])])
    finish(song, {"kick": level(kick, -9.5), "bass": level(d.duck(song, bass, hits, .7, .04, .03), -8)},
           {"pad": level(d.duck(song, pad, hits, .55), -20.5), "stab": level(d.duck(song, stab, hits, .25), -15.5), "pluck": level(d.duck(song, pluck, hits, .2), -22), "cry": level(d.duck(song, cry, hits, .35), -19),
            "siren": level(siren, -25), "clap": level(clap, -19.5), "snare": level(snare, -23), "hat": level(hat, -27), "ohat": level(ohat, -27), "perc": level(perc, -25), "fx": level(noise, -27), "impact": level(impact, -24)},
           [(song.at(x) - int(n * song.step * SR), song.at(x) - 200) for x, n in ((3, 3), (s["drop"][1], 3), (s["last"][0], 4))], 2.1, GAINS["rush"], out, dump)


# ====================================================================== HARDER 2: plunge


def plunge(out, dump):
    song = Track(162, [("intro", 4), ("fall", 16), ("stop", 16), ("open", 8), ("climax", 24), ("end", 8)])
    s = song.starts
    k = lambda bar: (bar - song.first[bar]) % 8
    # E minor: Am | Bm | C | Em | Am | Bm | C | D
    row = [[57, 60, 64, 67], [57, 62, 66, 69], [55, 59, 64, 67], [55, 59, 62, 66], [57, 60, 64, 67], [57, 62, 66, 69], [55, 60, 64, 71], [57, 62, 66, 69]]
    root = [33, 35, 36, 40, 33, 35, 36, 38]
    blocks = [(song.at(b), song.at(b) + int(16 * song.step * SR), row[k(b)], 1) for b in song.part]
    pad = d.chords(song, d.patch("haze"), blocks) + .5 * d.chords(song, d.patch("cry"), [(a, e, c[1:3], .5) for a, e, c, _ in blocks])
    pad = d.hall(d.filtered(d.worn(pad, song, .0013, 1.8), song, [(0, 900), (song.at(5) - 1, 5000), (song.at(5), 6500), (song.at(s["open"][0]), 1500), (song.at(s["climax"][0]) - 1, 8000), (song.at(s["climax"][0]), 7000), (song.loop, 2500), (song.total, 900)]), .7, .25)

    kicks, stabs, knocks = [], [], []
    for b, name in song.part.items():
        if name in ("fall", "end"):
            kicks += [(b, x, 1) for x in (CLUB if k(b) % 4 != 3 else (0, 4, 8, 10, 11, 12, 14))]
        if name == "stop":
            kicks += [(b, x, 1) for x in {0: (0, 3, 6, 10), 1: (0, 3, 6), 2: (0, 3, 6, 10), 3: (0, 2, 4, 8)}[k(b) % 4]]
            stabs += [(b, x) for x in {0: (0, 3, 6, 10), 1: (0, 3, 6), 2: (0, 3, 6, 10), 3: (0, 4, 8)}[k(b) % 4]]
            knocks += [(b, x, 1) for x in {0: (12, 14), 1: (10, 12, 14), 2: (12, 14), 3: (10, 11)}[k(b) % 4]]
        if name == "climax":
            kicks += [(b, x, 1) for x in (0, 4, 8, 12)] + ([(b, 14, .9)] if k(b) % 4 == 3 else [])
    hits = [song.at(b, x) for b, x, _ in kicks]
    kick = song.empty()
    for b, x, loud in kicks:  # every kick falls onto the root of its chord
        tail = float(d.hz(root[k(b)]))
        tail = tail / 2 if tail > 74 else tail
        song.put(kick, d.kick(tail, length=.15, drive=2.8, click=.2) if song.part[b] == "climax" else d.kick(tail, .040, .25, 3.4, .2), song.at(b, x), loud)
    bass = []
    for b in song.bars_of("climax"):
        r = root[k(b)]
        for x, n, p in [[(0, 4, r), (4, 2, r), (7, 1, r + 12), (8, 4, r), (12, 4, r)], [(0, 4, r), (4, 4, r), (8, 2, r), (11, 1, r + 12), (12, 4, r)]][b % 2]:
            bass.append((song.at(b, x) + (int(.08 * SR) if x % 4 == 0 else 0), song.at(b, x) + int(n * song.step * SR) - 100, p, 0))
    bass = d.sub(song, bass, 2.2, .35, glide=.010)

    beat = song.bars_of("fall", "stop", "climax", "end")
    clap = song.hits(sample("CP/CP", 0, .3), [(b, x, 1) for b in beat for x in ((4, 12) if song.part[b] != "stop" else (8,))])
    snare = song.hits(sample("sn_dub", 1), [(b, x, .9) for b in song.bars_of("climax", "stop") for x in ((4, 12) if song.part[b] == "climax" else (8,))])
    hat = song.hits(sample("CH/CH", 1), [(b, x, .95 if x % 4 == 2 else .45) for b in beat for x in range(0, 16, 1 if song.part[b] == "climax" else 2)] + [(b, x, .5) for b in beat if k(b) % 4 == 3 for x in (12.67, 13.33, 14.67, 15.33)], .3, 2)
    ohat = song.hits(sample("OH/OH25"), [(b, x, .9) for b in song.bars_of("climax") for x in (2, 6, 10, 14)], .15, 3)
    tom = song.hits(sample("LT/LT75", 3), knocks) + song.hits(sample("elec_blip2"), [(b, x, .4) for b, x, _ in knocks])

    tune = [(0, 3, 76, 0), (3, 3, 74, 0), (6, 2, 76, 0), (8, 4, 79, 0), (12, 4, 76, 0), (16, 3, 74, 0), (19, 3, 71, 0), (22, 6, 74, 0), (28, 2, 71, 0), (30, 2, 74, 0),
            (32, 3, 76, 0), (35, 3, 74, 0), (38, 2, 76, 0), (40, 4, 83, 0), (44, 4, 79, 0), (48, 3, 78, 0), (51, 3, 74, 0), (54, 7, 71, 0), (62, 2, 74, 0),
            (64, 3, 76, 0), (67, 3, 74, 0), (70, 2, 76, 0), (72, 4, 79, 0), (76, 4, 76, 0), (80, 3, 78, 0), (83, 3, 74, 0), (86, 6, 78, 0), (92, 2, 76, 0), (94, 2, 78, 0),
            (96, 3, 79, 0), (99, 3, 78, 0), (102, 2, 79, 0), (104, 4, 83, 0), (108, 4, 86, 0), (112, 6, 81, 0), (118, 2, 78, 0), (120, 6, 74, 0), (126, 2, 74, 0)]
    cry = d.line(song, d.patch("cry"), song.loop_in(["fall", "climax", "end"], tune, 8), .014, .18)
    cry = d.hall(d.echo(cry, song, 3, .22), .7, .28)
    jab = []  # the stop-start part: the tune broken into hits that land with the kicks
    for b, x in stabs:
        c = row[k(b)]
        jab += song.place(b, [(x, 1.6, c[j] + 12, 0) for j in ((1, 3) if x in (0, 6) else (2, 3) if x != 10 else (0, 2))])
    jab = d.hall(sum(d.line(song, d.patch("stab"), jab[j::2]) for j in (0, 1)), .5, .2)
    answer = [(8, 2, 83, 0), (10, 1.6, 81, 0), (12, 3.6, 78, 0), (24, 1.6, 79, 0), (26, 1.6, 78, 0), (28, 3.6, 74, 0), (40, 2, 83, 0), (42, 1.6, 86, 0), (44, 3.6, 83, 0), (58, 5, 78, 3)]
    glass = d.line(song, d.patch("glass"), song.loop_in(["stop"], answer, 4) + song.loop_in(["open"], tune, 8) + song.place(1, tune[:19]) + song.place(s["climax"][0] + 8, tune, 12) + song.place(s["climax"][0] + 16, tune, 12), .02, .12)
    glass = d.hall(d.echo(glass, song, 3, .3), .8, .45)
    big = [5, s["stop"][0], s["open"][0], s["climax"][0], s["climax"][0] + 8, s["climax"][0] + 16, s["end"][0]]
    noise = sum(song.swell(x, 2) for x in (5, s["climax"][0], s["climax"][0] + 16)) + song.hits(sample("drum_splash_hard"), [(x, 0, .9) for x in big])
    impact = song.hits(sample("misc_cineboom", 0, 2.5), [(x, 0, 1) for x in (5, s["open"][0], s["climax"][0])])
    cuts = [(song.at(x) - int(n * song.step * SR), song.at(x) - 200) for x, n in ((5, 2), (s["climax"][0], 4))]
    cuts += [(song.at(b, 13), song.at(b + 1) - 200) for b in (s["stop"][0] + 3, s["stop"][0] + 11)]
    finish(song, {"kick": level(kick, -8.5), "bass": level(bass, -9.5)},
           {"pad": level(d.duck(song, pad, hits, .5), -20), "cry": level(d.duck(song, cry, hits, .25), -14.5), "jab": level(d.duck(song, jab, hits, .15), -17.5), "glass": level(d.duck(song, glass, hits, .2), -21),
            "clap": level(clap, -19), "snare": level(snare, -22), "hat": level(hat, -26), "ohat": level(ohat, -25), "tom": level(tom, -20), "fx": level(noise, -27), "impact": level(impact, -24)},
           cuts, 2.0, GAINS["plunge"], out, dump)


# tone of the finished mix, set by comparing it with the references
GAINS = {"haze": [0, 0, 0, 0, 1, 3, 5, 4, 2], "float": [1, 0, 0, 0, 0, 1, 2, 1, 0], "rush": [0, 0, 0, 0, 0, 1, 2, 0, 0], "plunge": [1, 0, 0, 0, 0, 0, 1, 0, 0]}
SONGS = {"haze": haze, "float": float_, "rush": rush, "plunge": plunge}

if __name__ == "__main__":
    SONGS[sys.argv[1]](sys.argv[2], sys.argv[3] if len(sys.argv) > 3 else None)
