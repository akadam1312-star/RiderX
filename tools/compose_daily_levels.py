"""Composes and renders the soundtracks of the two daily levels, two versions of each to choose from.

Usage: python3 tools/compose_daily_levels.py haze|float|rush|plunge out.mp3 [stems_dir]
Needs: numpy, scipy, numba, mido, ffmpeg. All sounds are synthesised in daily_sounds.py.

adam's brief: three reference songs, the easier level a little more lowkey, vocals treated as
another instrument. Tempo range, drum patterns, sound and loudness balance were measured from
them; every chord, bass line and melody here is new.
  easier: haze    slow and heavy, a kick on every beat, hazy chords, sliding whistle
          float   bouncing off-beat kicks under airy chords, plucks and cut-up voices
  harder: rush    fast club kicks over a huge sub bass, chanting voice, sharp synth riff
          plunge  falling kicks that are the bass, wide wavering chords, sung lead, stop-start
                  middle part, and a pounding climax with the whistle on top
"""
import sys

import numpy as np

import compose_infinite_rock as rk
import daily_sounds as d
from daily_sounds import SR, eq, pan


def level(x, db):
    return rk.at_level(x if x.ndim > 1 else pan(x, 0), db)


def wet(x, seconds, dark, seed, amount):
    x = x if x.ndim > 1 else pan(x, 0)
    return x + amount * rk.space(x, seconds, dark, seed)


def parts(form):
    """[(name, length)] -> bar -> name, and name -> first bar (repeats keep every start)."""
    part, start = {}, {}
    for name, length in form:
        start.setdefault(name, []).append(len(part) + 1)
        for _ in range(length):
            part[len(part) + 1] = name
    return part, start


def place(song, bar, line):
    """(step, length, ...) inside a phrase that starts at a bar -> samples."""
    return [(song.at(bar + int(s // 16), s % 16), song.at(bar + int((s + n) // 16), (s + n) % 16), *rest) for s, n, *rest in line]


def shots(song, sound, where, spread=0.0, seed=0):
    """Plays one sound at many places. where: (bar, step, loudness)."""
    out, rng = song.empty(), np.random.default_rng(seed)
    for bar, step, loud in where:
        x = sound if sound.ndim > 1 else pan(sound, rng.uniform(-spread, spread) if spread else 0)
        song.put(out, x, song.at(bar, step), loud * rng.uniform(.93, 1.04))
    return out


def in_scale(scale, steps):
    """A harmony that stays in the key: moves a pitch by scale steps."""
    ladder = [o * 12 + s for o in range(11) for s in scale]

    def move(_, p):
        k = min(range(len(ladder)), key=lambda i: abs(ladder[i] - p))
        return ladder[k + steps]
    return move


def riser(song, bar, bars, seed=61):
    """Noise that climbs into a bar."""
    s, e = song.at(bar - bars), song.at(bar)
    t = np.linspace(0, 1, e - s)[:, None]
    n = np.random.default_rng(seed).normal(size=(e - s, 2))
    out = song.empty()
    out[s:e] = (eq(n, ("high", 400), ("low", 1600)) * (1 - t) + eq(n, ("high", 3500), ("low", 11000)) * t) * t ** 2.2
    return out


def finish(song, stems, cuts, drive, loud, gains, out, dump):
    """Sum, silence the cuts, tone, soft clipping like the references, loudness."""
    gate = np.ones(song.loop)
    for s, e in cuts:
        gate[s:e] = 0.0
    gate = np.convolve(gate, np.ones(260) / 260, "same")[:, None]
    mix = d.tone(sum(stems.values()) * gate, gains)
    mix = mix / np.sqrt((mix ** 2).mean()) * 0.2 * drive
    mix = np.tanh(mix) * 0.9
    mix = d.tone(mix, [0] * 8 + [-1])
    rk.LUFS = loud
    rk.master({"mix": mix}, out, None)
    if dump:
        import os
        os.makedirs(dump, exist_ok=True)
        np.savez(dump + "/stems.npz", mix=mix.astype("f4"), **{k: (v * gate).astype("f4") for k, v in stems.items()})


def muffled(song, x, bars_, cut):
    """Low-passes a part during some bars, as if it played in the next room."""
    dull = eq(x, ("low", cut), ("low", cut * 1.4))
    m = np.zeros(len(x))
    for a, b in bars_:
        m[song.at(a):min(len(x), song.at(b))] = 1
    m = np.convolve(m, np.ones(2000) / 2000, "same")[:, None]
    return x * (1 - m) + 1.5 * dull * m


# ====================================================================== EASIER 1: haze


def haze(out, dump):
    song = d.Song(102, 50, 0.54)
    part, start = parts([("intro", 2), ("hook", 8), ("verse", 8), ("break", 8), ("hook", 8), ("verse", 8), ("hook", 8)])
    a, b = song.at, lambda bar: (bar - 3) % 4
    # C sharp minor. Four bars: A (6 beats) B (2) | C#m (4) | G#m (2) F#m (2)
    A9, B6, CSM, GSM, FSM = [52, 57, 59, 61, 68], [54, 59, 61, 63, 68], [52, 56, 59, 63, 68], [51, 54, 59, 61, 66], [52, 57, 61, 64, 68]
    chords, roots = [], {}
    for bar, name in part.items():
        k = b(bar) if name != "intro" else (bar + 1) % 4
        row = {0: [(0, 16, A9)], 1: [(0, 8, A9), (8, 8, B6)], 2: [(0, 16, CSM)], 3: [(0, 8, GSM), (8, 8, FSM)]}[k]
        loud = {"intro": .8, "hook": 1, "verse": .7, "break": 1.1}[name]
        chords += [(a(bar, s), a(bar, s) + int(n * song.step * SR), c, loud) for s, n, c in row]
        roots[bar] = {0: (33, 33), 1: (33, 35), 2: (37, 37), 3: (32, 30)}[k]
    pads = d.pad(song, chords, 11, wow=.16, rate=.9, bright=1500, attack=.03, release=.12)
    pads = np.tanh(2.2 * pads / np.percentile(np.abs(pads), 99))

    beats = [b_ for b_, n in part.items() if n in ("hook", "verse")]
    kicks = [(bar, s, 1.0) for bar in beats for s in (0, 4, 8, 12)]
    kicks += [(bar, 14, .8) for bar in beats if b(bar) == 3]
    hits = [a(x, y) for x, y, _ in kicks]
    kick = shots(song, d.kick("round", 38), kicks)
    # the bass speaks between the kicks: long, short, a stab an octave up, rests
    low = []
    for bar in beats:
        r1, r2 = roots[bar]
        pattern = [[(0, 4, r1), (7, 1.5, r1 + 12), (8, 3, r2), (14, 2, r2)], [(0, 2, r1), (3, 1, r1 + 12), (8, 4, r2), (12, 3, r2)],
                   [(0, 4, r1), (6, 2, r1), (10, 1.5, r1 + 12), (12, 4, r1 - 2)], [(0, 4, r1), (6, 1.5, r1 + 7), (8, 3, r2), (12, 4, r2)]][b(bar)]
        for s, n, p in pattern:
            low.append((a(bar, s), a(bar, s) + int(n * song.step * SR), p, 0))
    low = [(s + int((.085 if any(abs(s - h) < 900 for h in hits) else 0) * SR), e, p, x) for s, e, p, x in low]
    bass = d.sub(song, low, grit=.20)
    held = d.sub(song, [(a(bar, s), a(bar, s) + int(8 * song.step * SR), roots[bar][s // 8] + 12, 0) for bar, n in part.items() if n in ("intro", "break") for s in (0, 8)], grit=.05)

    snaps = shots(song, d.snap(), [(bar, s, .9 if s != 11 else .5) for bar in beats for s in ((2, 10) if b(bar) % 2 == 0 else (2, 10, 11))], .3, 1)
    claps = shots(song, d.clap(True), [(bar, s, 1) for bar in beats if part[bar] == "hook" for s in (4, 12)])
    hats = shots(song, d.hat(.018), [(bar, s, (.9, .35, .6, .4)[s % 4]) for bar in beats for s in range(16) if s % 2 == 0 or (part[bar] == "hook" and s in (7, 13, 15))], .25, 2)
    opens = shots(song, d.hat(.09, 6), [(bar, 6, .6) for bar in beats if b(bar) in (1, 3)], .2, 3)
    ticks = shots(song, d.hat(.03, 8), [(bar, s, .6) for bar, n in part.items() if n in ("break", "intro") for s in (2, 6, 10, 14)], .3, 5)
    drums = .55 * snaps + .75 * claps + .5 * hats + .4 * opens + .4 * ticks

    # the whistle: sparse, always sliding up
    call = [(4, 2.5, 80, 3), (9, 1.5, 83, 0), (12, 3, 78, 2), (20, 2, 80, 3), (22, 1.5, 85, 2), (25, 5, 83, 0),
            (36, 2.5, 80, 3), (40, 2, 78, 0), (43, 4, 76, 2), (52, 2, 75, 2), (56, 1.5, 78, 0), (58, 4, 80, 3)]
    air = []
    for s in start["hook"] + start["break"]:
        air += place(song, s, call) + place(song, s + 4, call[:-3] + [(50, 2, 75, 2), (53, 2, 78, 2), (56, 6, 87, 3)])
    air += place(song, 1, call[:6])
    for s in start["verse"][1:]:
        air += place(song, s + 2, call[6:9]) + place(song, s + 6, call[6:9])
    lead = d.whistle(song, air)
    lead = wet(rk.echo(lead, 1.5, .28), 2.6, 5500, 31, .5)

    # voices: a low murmured verse, a stacked hook, an open break
    MIN = [1, 3, 4, 6, 8, 9, 11]
    hook = [(0, 1.5, 68, "<ye"), (2, 1.5, 68, "na"), (4, 1, 71, "da"), (5, 2.5, 73, "wei"), (10, 1.5, 71, "nou"), (12, 3, 68, "a"),
            (18, 1.5, 68, "di"), (20, 1.5, 71, "sa"), (22, 1, 73, "ni"), (23, 3, 75, "<you"), (27, 1.5, 73, "a"), (29, 2, 71, "nei"),
            (34, 1.5, 71, "<wa"), (36, 1.5, 71, "na"), (38, 1, 73, "ti"), (39, 3, 76, "lei"), (43, 1.5, 75, "o"), (45, 2.5, 73, "wou"),
            (50, 1.5, 71, "da"), (52, 1.5, 68, "ni"), (54, 1.5, 66, "yo"), (56, 5, 68, "<nai")]
    murmur = [(1, 1, 64, "da"), (2, 1, 64, "ni"), (3, 1, 64, "ya"), (4, 2, 66, "wA"), (7, 1, 64, "ta"), (8, 1, 64, "di"), (9, 3, 61, "nou"), (14, 1, 59, "na"), (15, 2, 61, "@"),
              (18, 1, 64, "ha"), (19, 1, 64, "di"), (20, 1, 66, "da"), (21, 3, 68, "wei"), (26, 1, 66, "so"), (27, 1, 64, "ni"), (28, 3, 66, "ya"),
              (33, 1, 68, "da"), (34, 1, 68, "ni"), (35, 1, 68, "da"), (36, 2, 71, "wai"), (39, 1, 68, "ti"), (40, 1, 66, "na"), (41, 3, 64, "lou"), (46, 1, 63, "ha"), (47, 2, 64, "ne"),
              (51, 1, 63, "di"), (52, 1, 63, "da"), (53, 2, 66, "nou"), (56, 1, 64, "ya"), (57, 5, 61, "wa>")]
    sky = [(0, 6, 80, "<a"), (6, 2, 78, "ei"), (8, 7, 76, "ou"), (20, 2, 75, "na"), (22, 2, 76, "i"), (24, 7, 78, "<yei"),
           (32, 6, 80, "<a"), (38, 2, 83, "ou"), (40, 6, 80, "wa"), (46, 2, 76, "na"), (48, 6, 75, "ei"), (54, 2, 73, "o"), (56, 7, 73, "a")]
    top, talk, high = [], [], []
    for s in start["hook"]:
        top += place(song, s, hook) + place(song, s + 4, hook[:-4] + [(50, 1.5, 75, "da"), (52, 1.5, 73, "ni"), (54, 1.5, 71, "yo"), (56, 6, 73, "<nai")])
    for s in start["verse"]:
        talk += place(song, s, murmur) + place(song, s + 4, murmur)
    for s in start["break"]:
        high += place(song, s, sky) + place(song, s + 4, sky)
        top += place(song, s + 4, [(p, n, q - 0, t) for p, n, q, t in hook])
    v1 = d.vocal(song, top, 1, 1.06, [in_scale(MIN, -2), in_scale(MIN, 2)], .25)
    v2 = d.vocal(song, talk, 2, 1.0, [], .35, .5)
    v3 = d.vocal(song, high, 3, 1.12, [in_scale(MIN, -2), in_scale(MIN, -4)], .3, .9)
    v1 = wet(rk.echo(v1.mean(1), .75, .22) * .5 + v1, 1.6, 5000, 32, .22)
    v2 = wet(v2, .9, 4500, 33, .12)
    v3 = wet(v3, 3.0, 5000, 34, .5)

    fx = riser(song, 3, 1) + riser(song, start["hook"][1], 2) + .8 * shots(song, d.crash(), [(s, 0, 1) for s in start["hook"] + start["break"]])
    stems = {"kick": level(kick, -12), "bass": level(bass, -13.5) + level(held, -23), "drums": level(drums, -23),
             "pads": level(d.duck(song, muffled(song, pads, [(1, 3)], 900), hits, .75), -21), "whistle": level(d.duck(song, lead, hits, .35), -25),
             "hook": level(d.duck(song, v1, hits, .4), -18), "murmur": level(d.duck(song, v2, hits, .35), -19), "sky": level(v3, -19.5), "fx": level(fx, -31)}
    cuts = [(a(s, 0) - int(2 * song.step * SR), a(s, 0) - 400) for s in (3, start["hook"][1])]
    finish(song, stems, cuts, 2.5, -13, GAINS["haze"], out, dump)


# ====================================================================== EASIER 2: float
CLUB = (0, 4, 8, 11, 14)  # the bouncing off-beat club kick


def float_(out, dump):
    song = d.Song(140, 64, 0.53)
    part, start = parts([("intro", 2), ("bloom", 14), ("glide", 16), ("clouds", 8), ("bloom", 16), ("out", 8)])
    a = song.at
    # G minor, one chord a bar: Eb | F | Gm | Dm, then Eb | F | Bb | Dm
    EB, F6, GM, DM, BB = [55, 58, 62, 65, 67], [57, 60, 62, 65, 69], [55, 58, 62, 65, 69], [53, 57, 60, 64, 69], [53, 57, 62, 65, 72]
    row = [EB, F6, GM, DM, EB, F6, BB, DM]
    root = [39, 41, 43, 38, 39, 41, 34, 38]
    k = lambda bar: (bar - 1) % 8
    pads = d.pad(song, [(a(bar), a(bar) + int(16 * song.step * SR), row[k(bar)], {"clouds": 1.1, "intro": 1}.get(n, .8)) for bar, n in part.items()], 12, wow=.20, rate=1.6,
                 bright=2100, attack=.06, release=.3, spread=.13)
    drumbars = [bar for bar, n in part.items() if n in ("bloom", "glide", "out")]
    kicks = [(bar, s, 1 if s in (0, 8) else .88) for bar in drumbars for s in CLUB if not (bar % 8 == 0 and s > 8)]
    hits = [a(x, y) for x, y, _ in kicks]
    kick = shots(song, d.kick("round", 41), kicks)
    low = []
    for bar in drumbars:
        r = root[k(bar)]
        for s, n in ((0, 8), (8, 3), (11, 5)) if part[bar] != "glide" else ((0, 4), (4, 4), (8, 6)):
            p = r + (12 if part[bar] == "glide" and s == 4 else 0)
            low.append((a(bar, s) + int(.06 * SR), a(bar, s) + int(n * song.step * SR), p, 2 if s == 11 and k(bar) in (0, 4) else 0))
    bass = d.sub(song, low, grit=.12)
    claps = shots(song, d.clap(True), [(bar, s, 1) for bar in drumbars for s in (4, 12)])
    snaps = shots(song, d.snap(), [(bar, s, .7) for bar in drumbars for s in ((7, 15) if bar % 2 else (7, 10, 15))], .4, 1)
    hats = shots(song, d.hat(.016), [(bar, s, (.55, .3, .95, .3)[s % 4]) for bar in drumbars for s in range(16) if s % 2 == 0 or bar % 4 == 0 or s in (3, 13)], .35, 2)
    shake = shots(song, d.hat(.05, 8), [(bar, s, .5) for bar, n in part.items() if n in ("glide", "clouds") for s in (2, 6, 10, 14)], .3, 3)
    drums = .7 * claps + .5 * snaps + .5 * hats + .3 * shake

    # plucks: three-note groups running over the bar line
    pluck, cache = song.empty(), {}
    order = [0, 2, 4, 1, 3, 4, 2, 4, 3, 1, 4, 2, 3, 4, 1, 3]
    for bar, n in part.items():
        if n == "bloom" and bar < start["bloom"][0] + 6: continue
        for s in range(16):
            if s % 3 and (bar + s) % 5 or n == "clouds" and s % 3: continue
            p = row[k(bar)][order[(s + bar * 3) % 16]] + (12 if s % 6 else 24)
            if p not in cache: cache[p] = d.bell(p)
            song.put(pluck, pan(cache[p], .65 * np.sin(s * 1.9 + bar)), a(bar, s), .9 if s % 3 == 0 else .5)
    pluck = wet(pluck + .5 * rk.echo(pluck.mean(1), .75, .35), 2.4, 6000, 31, .4)

    tune = [(2, 2, 82, 3), (6, 1.5, 81, 0), (8, 5, 77, 2), (18, 2, 79, 2), (22, 1.5, 81, 0), (24, 6, 84, 3),
            (34, 2, 82, 3), (38, 1.5, 81, 0), (40, 3, 79, 0), (44, 3, 74, 2), (50, 2, 77, 2), (54, 8, 76, 0)]
    air = place(song, start["glide"][0], tune) + place(song, start["glide"][0] + 8, tune) + place(song, start["bloom"][1] + 8, tune) + place(song, start["clouds"][0] + 4, tune)
    lead = wet(rk.echo(d.whistle(song, air), .75, .3), 2.8, 5500, 32, .55)

    MIN = [0, 2, 3, 5, 7, 9, 10]
    # a pitched-up singer cut into rhythm, and the same singer holding a line
    chop = [(0, 1.5, 74, "yu"), (3, 1, 74, "u"), (6, 1.5, 77, "wu"), (8, 1, 74, "u"), (11, 3, 70, "<ou"), (16, 1.5, 72, "yu"), (19, 1, 72, "u"), (22, 1.5, 77, "wu"), (24, 1, 76, "i"), (27, 3, 72, "<ou"),
            (32, 1.5, 74, "yu"), (35, 1, 74, "u"), (38, 1.5, 79, "wu"), (40, 1, 77, "u"), (43, 3, 74, "<ei"), (48, 1, 72, "da"), (49.5, 1, 72, "da"), (51, 1, 72, "da"), (54, 1.5, 74, "yu"), (56, 5, 69, "<a>")]
    line = [(2, 2, 70, "<wa"), (4, 2, 72, "na"), (6, 5, 74, "sei"), (12, 2, 72, "lo"), (14, 2, 70, "@"), (18, 2, 69, "di"), (20, 2, 72, "ya"), (22, 6, 72, "nou"), (29, 1.5, 70, "ha"), (30.5, 1.5, 72, "ni"),
            (34, 3, 74, "<ya"), (37, 1, 77, "i"), (38, 5, 77, "lai"), (44, 2, 74, "na"), (46, 2, 72, "o"), (50, 2, 69, "di"), (52, 2, 70, "na"), (54, 8, 69, "wa")]
    line2 = line[:-3] + [(50, 2, 72, "di"), (52, 2, 74, "na"), (54, 8, 76, "<wa")]
    cut, long = [], []
    for s in (start["bloom"][0] + 6, start["bloom"][1], start["bloom"][1] + 4, start["bloom"][1] + 8, start["bloom"][1] + 12, start["out"][0]):
        cut += place(song, s, chop)
    cut += place(song, start["bloom"][0], chop) + place(song, start["bloom"][0] + 10, chop)
    for s in (start["glide"][0], start["glide"][0] + 8, start["clouds"][0], start["bloom"][1] + 8):
        long += place(song, s, line) + place(song, s + 4, line2)
    v1 = d.vocal(song, cut, 4, 1.22, [in_scale(MIN, 2)], .0, .8, 2.6)
    v1 = wet(v1 * .8 + .5 * rk.echo(v1.mean(1), .75, .35), 1.8, 6000, 33, .3)
    v2 = d.vocal(song, long, 5, 1.10, [in_scale(MIN, -2), in_scale(MIN, 2)], .2, .7)
    v2 = wet(v2, 2.2, 5000, 34, .35)
    fx = riser(song, 3, 1) + riser(song, start["bloom"][1], 2) + .7 * shots(song, d.crash(), [(s, 0, 1) for v in start.values() for s in v if s > 1])
    stems = {"kick": level(kick, -13.5), "bass": level(d.duck(song, bass, hits, .5, .05, .05), -15), "drums": level(drums, -22.5),
             "pads": level(d.duck(song, muffled(song, pads, [(1, 3)], 900), hits, .65), -20), "pluck": level(d.duck(song, pluck, hits, .3), -25), "whistle": level(lead, -24.5),
             "chops": level(d.duck(song, v1, hits, .35), -19), "line": level(d.duck(song, v2, hits, .3), -18.5), "fx": level(fx, -31)}
    cuts = [(a(s) - int(2 * song.step * SR), a(s) - 400) for s in (3, start["bloom"][1])]
    finish(song, stems, cuts, 2.0, -13, GAINS["float"], out, dump)


# ====================================================================== HARDER 1: rush


def rush(out, dump):
    song = d.Song(158, 72)
    part, start = parts([("intro", 2), ("drop", 16), ("cut", 8), ("drop", 16), ("drift", 8), ("build", 2), ("last", 16), ("end", 4)])
    a = song.at
    # F sharp minor. The bass moves in two-bar steps on the kick; the chord above hardly moves at all.
    LOW = [[(0, 4, 40), (4, 4, 40), (8, 4, 37), (12, 8, 30), (20, 6, 30), (26, 6, 30)], [(0, 4, 40), (4, 4, 40), (8, 4, 37), (12, 8, 30), (20, 6, 30), (26, 6, 33)],
           [(0, 4, 38), (4, 4, 38), (8, 4, 40), (12, 8, 33), (20, 6, 33), (26, 6, 33)], [(0, 4, 38), (4, 4, 38), (8, 4, 37), (12, 8, 30), (20, 6, 30), (26, 3, 30), (29, 3, 42)]]
    HAZE, HAZE2 = [54, 57, 61, 64, 68], [54, 57, 62, 64, 69]
    loudbars = [bar for bar, n in part.items() if n in ("drop", "cut", "last", "end")]
    first = lambda bar: max(s for v in start.values() for s in v if s <= bar)
    kicks, low = [], []
    for bar in loudbars:
        i = bar - first(bar)
        if i % 2: continue
        line = LOW[i // 2 % 4]
        for n_, (s, n, p, *_) in enumerate(line):
            kicks.append((bar + s // 16, s % 16, 1))
            # the deep notes stay an octave up at first and in the thin part, so the drop has somewhere to go
            up = 12 if p < 37 and (part[bar] == "cut" or i < 8 and first(bar) == start["drop"][0]) else 0
            low.append((a(bar + s // 16, s % 16) + int(.035 * SR), a(bar + s // 16, s % 16) + int(n * song.step * SR), p + up, 5 if s == 26 and i // 2 % 4 == 1 else 0))
        if part[bar] == "last":
            kicks += [(bar, 14, .8), (bar + 1, 14, .8)]
    kicks += [(start["build"][0], s, .8) for s in (0, 4, 8, 12)] + [(start["build"][0] + 1, s, .8) for s in range(0, 12, 2)]
    hits = [a(x, y) for x, y, _ in kicks]
    kick = shots(song, d.kick("hard", 40), kicks)
    bass = d.sub(song, low, grit=.34, glide=.02, fade=.012)

    pads = d.pad(song, [(a(bar), a(bar) + int(16 * song.step * SR), HAZE if (bar - first(bar)) % 8 < 4 else HAZE2, {"cut": .5, "drift": 1.2}.get(n, .9)) for bar, n in part.items()], 13,
                 wow=.12, rate=1.3, bright=2300, attack=.02, release=.1, spread=.12)
    claps = shots(song, d.clap(), [(bar, s, 1) for bar in loudbars if part[bar] != "cut" for s in (4, 12)] + [(start["build"][0] + 1, s, .5 + s / 24) for s in range(12)])
    hats = []
    for bar in loudbars:
        for s in range(0, 16, 2): hats.append((bar, s, .9 if s % 4 == 2 else .5))
        if (bar - first(bar)) % 4 == 3: hats += [(bar, s, .45 + .05 * (s - 12)) for s in (12, 12.67, 13.33, 14, 14.67, 15.33)]
        if (bar - first(bar)) % 4 == 1: hats += [(bar, 7, .5), (bar, 7.5, .4), (bar, 9, .5)]
    hats = shots(song, d.hat(.016), hats, .3, 2)
    opens = shots(song, d.hat(.10, 6), [(bar, s, .8) for bar in loudbars if part[bar] in ("drop", "last") for s in (2, 10)], .2, 3)
    snaps = shots(song, d.snap(), [(bar, s, .8) for bar in loudbars for s in ((6, 15) if bar % 2 else (3, 6, 9))], .4, 4)
    drums = .8 * claps + .5 * hats + .42 * opens + .5 * snaps

    # the riff: short, sharp, bends down at the ends of phrases
    riff = [(0, 1, 73, 0), (2, 1, 73, 0), (3, 1, 76, 0), (5, 1.5, 73, 0), (8, 1, 71, 0), (10, 1.5, 69, 0), (14, 1, 68, 0), (15, 1, 69, 0),
            (18, 1, 73, 0), (19, 1, 76, 0), (21, 2, 78, -2), (25, 1, 76, 0), (26, 1.5, 73, 0), (29, 2.5, 71, -5)]
    riff2 = [(0, 1, 74, 0), (2, 1, 74, 0), (3, 1, 78, 0), (5, 1.5, 76, 0), (8, 1, 74, 0), (10, 1.5, 73, 0), (14, 1, 71, 0), (15, 1, 73, 0),
             (18, 1, 81, 0), (19, 1, 80, 0), (21, 1, 78, 0), (22, 1, 76, 0), (23, 1, 73, 0), (25, 1.5, 76, 0), (28, 4, 78, -12)]
    notes = []
    for s in [start["drop"][0] + 8, start["drop"][1], start["drop"][1] + 8, start["last"][0], start["last"][0] + 8]:
        for i, r in enumerate((riff, riff, riff, riff2)): notes += place(song, s + 2 * i, r)
    notes += place(song, start["end"][0], riff) + place(song, start["end"][0] + 2, riff2)
    lead = d.buzz(song, notes)
    lead = wet(lead + .3 * rk.echo(lead.mean(1), .75, .3), 1.0, 6000, 31, .14)
    top = [(0, 3, 85, 3), (4, 2, 83, 0), (8, 6, 80, 2), (18, 3, 81, 3), (22, 2, 83, 0), (24, 7, 85, 3), (32, 3, 88, 3), (36, 2, 85, 0), (40, 6, 83, 2), (50, 2, 81, 2), (52, 2, 80, 0), (54, 8, 78, 2)]
    air = [n for s in (start["last"][0] + 8, start["last"][0] + 12, start["drift"][0] + 4) for n in place(song, s, top)]
    high = wet(rk.echo(d.whistle(song, air), .75, .3), 2.4, 5500, 32, .45)

    # chanting voice: short shouted phrases with answers, and a floating line in the quiet part
    MIN = [1, 3, 4, 6, 8, 9, 11]
    chant = [(0, 1, 73, "ha"), (1, 1, 73, "di"), (2, 1.5, 73, "dA"), (4, 1, 76, "ye"), (6, 1.5, 73, "wo"), (8, 2, 73, "hei>"), (13, 1, 71, "da"), (14, 1, 73, "ni"), (15, 1, 73, "da"),
             (16, 2, 76, "wou"), (19, 1, 73, "ta"), (20, 1.5, 73, "ka"), (22, 2, 71, "hei>"), (26, 1, 69, "da"), (27, 1, 71, "da"), (28, 3, 73, "ya>")]
    chant2 = [(0, 1, 76, "ha"), (1, 1, 76, "di"), (2, 1.5, 76, "dA"), (4, 1, 78, "ye"), (6, 1.5, 76, "wo"), (8, 2, 73, "hei>"), (12, 1, 73, "ta"), (13, 1, 73, "ta"), (14, 1, 76, "ta"), (15, 1, 78, "ta"),
              (16, 3, 80, "<wei"), (20, 1.5, 78, "na"), (22, 1.5, 76, "yo"), (24, 1, 73, "di"), (25, 1, 73, "di"), (26, 4, 73, "wA>")]
    yell = [(12, 2, 81, "hei>"), (30, 2, 80, "ya>")]
    drift = [(0, 5, 73, "<a"), (5, 3, 76, "ei"), (8, 7, 80, "wou"), (18, 2, 78, "na"), (20, 2, 76, "i"), (22, 8, 73, "ya"), (32, 5, 74, "<a"), (37, 3, 78, "ei"), (40, 6, 81, "wai"), (47, 1, 80, "na"), (48, 4, 78, "o"), (52, 11, 76, "<ya")]
    shout, back = [], []
    for name in ("drop", "cut", "last", "end"):
        for s in start[name]:
            n = {"cut": 8, "end": 4}.get(name, 16)
            for i in range(0, n, 2):
                if name == "drop" and s != start["drop"][0] and i % 8 in (0, 2): continue  # leaves room for the riff
                shout += place(song, s + i, chant2 if i % 8 == 6 else chant)
                if i % 4 == 2 or name == "last": back += place(song, s + i, yell)
    shout += place(song, 1, chant)
    v1 = d.vocal(song, shout, 6, 1.05, [], .45, .7, 3.2, vibrato=.05, tune=.010)
    v1 = wet(v1, .7, 5500, 33, .10)
    v2 = d.vocal(song, back, 7, .97, [in_scale(MIN, 2), in_scale(MIN, -2)], .5, 1.0, 3)
    v2 = wet(rk.echo(v2.mean(1), .75, .4) * .6 + v2 * .6, 1.4, 5000, 34, .25)
    v3 = d.vocal(song, place(song, start["drift"][0], drift) + place(song, start["drift"][0] + 4, drift) + place(song, start["last"][0], drift) + place(song, start["last"][0] + 8, drift), 8, 1.12, [in_scale(MIN, -2), in_scale(MIN, 2)], .2, .9)
    v3 = wet(v3, 2.6, 5000, 35, .45)
    fx = sum(riser(song, s, n, 60 + s) for s, n in ((3, 2), (start["drop"][1], 2), (start["last"][0], 4))) + .9 * shots(song, d.crash(), [(s, 0, 1) for n in ("drop", "drift", "last", "end") for s in start[n]] + [(start["last"][0] + 8, 0, 1)])
    stems = {"kick": level(kick, -13), "bass": level(d.duck(song, bass, hits, .75, .05, .04), -12.5), "drums": level(drums, -19.5),
             "pads": level(d.duck(song, pads, hits, .6), -22), "riff": level(d.duck(song, lead, hits, .3), -20.5), "whistle": level(high, -26.5),
             "chant": level(d.duck(song, v1, hits, .2), -17.5), "yells": level(v2, -23), "drift": level(d.duck(song, v3, hits, .3), -20.5), "fx": level(fx, -28)}
    cuts = [(a(s) - int(n * song.step * SR), a(s) - 300) for s, n in ((3, 4), (start["drop"][1], 4), (start["last"][0], 4))]
    finish(song, stems, cuts, 2.7, -12, GAINS["rush"], out, dump)


# ====================================================================== HARDER 2: plunge


def plunge(out, dump):
    song = d.Song(162, 76)
    part, start = parts([("intro", 4), ("fall", 16), ("stop", 16), ("open", 8), ("climax", 24), ("tail", 8)])
    a = song.at
    # E minor, rising: Am | Bm | C | Em, then Am | Bm | C | D
    AM, BM, CM, EM, DM = [57, 60, 64, 67, 71], [57, 62, 66, 69, 74], [55, 59, 64, 67, 74], [55, 59, 62, 66, 71], [57, 61, 64, 66, 74]
    row, root = [AM, BM, CM, EM, AM, BM, CM, DM], [33, 35, 36, 28, 33, 35, 36, 38]
    k = lambda bar: (bar - 1) % 8
    chords = [(a(bar), a(bar) + int(16 * song.step * SR), row[k(bar)], {"stop": .75, "open": 1.15}.get(n, 1)) for bar, n in part.items()]
    pads = d.pad(song, chords, 14, wow=.24, rate=1.85, bright=3800, attack=.03, release=.16, spread=.11)
    octave = d.pad(song, [(s, e, [c[1] + 12, c[3] + 12], l) for s, e, c, l in chords if s >= a(start["climax"][0]) and s < a(start["tail"][0])], 15, wow=.24, rate=1.85, bright=4200, spread=.14)

    kicks, stabs, knocks = [], [], []
    for bar, n in part.items():
        if n in ("fall", "tail"):
            kicks += [(bar, s, 1) for s in (CLUB if bar % 2 else (0, 4, 8, 10, 11, 14))]
        if n == "stop":  # two bars that push, stop dead, answer
            i = (bar - start["stop"][0]) % 4
            steps = {0: (2, 5, 8, 10.5), 1: (2, 5, 8, 12), 2: (2, 5, 8, 10.5), 3: (0, 2, 5, 8)}[i]
            kicks += [(bar, s, 1) for s in steps]
            knocks += [(bar, s, 1) for s in ((0, 6) if i != 3 else (6, 9))]
            stabs += [(bar, s, 2, root[k(bar)] + 12 + (7 if s == 5 else 0)) for s in steps[:3]]
        if n == "climax":
            kicks += [(bar, s, 1) for s in (0, 4, 8, 12)] + ([(bar, 14, .9)] if bar % 4 == 0 else []) + ([(bar, 10, .8)] if bar >= start["climax"][0] + 16 else [])
    hits = [a(x, y) for x, y, _ in kicks]
    # each kick is tuned: it falls onto the root of the chord it plays under
    kick = song.empty()
    for bar, s, loud in kicks:
        tail = float(d.hz(root[k(bar)]))
        while tail > 56: tail /= 2
        while tail < 36: tail *= 2
        song.put(kick, pan(d.kick("hard" if part[bar] == "climax" else "slide", tail), 0), a(bar, s), loud)
    low = [(a(bar, s) + int(.10 * SR), a(bar, s) + int(n * song.step * SR) + 1, p, 0) for bar, s, n, p in stabs]
    for bar, n in part.items():
        if n == "climax":
            r = root[k(bar)] + (12 if root[k(bar)] < 32 else 0)
            i = (bar - start["climax"][0]) % 4
            for s, m, up in (((0, 4, 0), (4, 3, 0), (8, 4, 0), (14, 2, 12)), ((0, 2, 0), (3, 1, 12), (4, 4, 0), (12, 4, 0)), ((0, 4, 0), (6, 2, 0), (8, 4, 0), (12, 2, 12)), ((0, 4, 0), (4, 4, 0), (10, 2, 7), (12, 4, 0)))[i]:
                low.append((a(bar, s) + (int(.075 * SR) if s % 4 == 0 else 0), a(bar, s) + int(m * song.step * SR), r + up, 0))
    bass = d.sub(song, low, grit=.32)
    beat = [bar for bar, n in part.items() if n in ("fall", "climax", "tail", "stop")]
    claps = shots(song, d.clap(), [(bar, s, 1) for bar in beat for s in ((4, 12) if part[bar] != "stop" else (8,))])
    hats = shots(song, d.hat(.016), [(bar, s, .9 if s % 4 == 2 else .45) for bar in beat for s in range(0, 16, 1 if part[bar] == "climax" else 2)]
                 + [(bar, s, .5) for bar in beat if bar % 4 == 0 for s in (13, 13.5, 14.5, 15, 15.5)], .3, 2)
    opens = shots(song, d.hat(.10, 6), [(bar, s, .8) for bar in beat if part[bar] == "climax" for s in (2, 6, 10, 14)], .2, 3)
    toms = shots(song, d.tom(45), knocks + [(bar, s, .6) for bar in beat if part[bar] == "fall" and bar % 4 == 0 for s in (13, 15)])
    snaps = shots(song, d.snap(), [(bar, s, .7) for bar in beat for s in ((3, 7, 15) if bar % 2 else (7, 9))], .4, 4)
    drums = .8 * claps + .45 * hats + .35 * opens + .9 * toms + .4 * snaps

    MIN = [2, 4, 6, 7, 9, 11, 0]
    MIN = sorted(MIN)
    cry = [(0, 3, 71, "<ya"), (3, 1, 74, "i"), (4, 4, 76, "yei"), (9, 1.5, 74, "na"), (10.5, 1.5, 71, "no"), (12, 3.5, 69, "wa"), (16, 2, 71, "di"), (18, 2, 74, "da"), (20, 5, 74, "lou"), (26, 1.5, 71, "ha"), (28, 3.5, 69, "nei"),
           (32, 3, 71, "<ya"), (35, 1, 74, "i"), (36, 4, 79, "yei"), (41, 1.5, 78, "na"), (42.5, 1.5, 76, "no"), (44, 3.5, 74, "wa"), (48, 2, 71, "di"), (50, 2, 74, "sa"), (52, 8, 71, "<lou")]
    cry2 = cry[:-3] + [(48, 2, 74, "di"), (50, 2, 76, "sa"), (52, 10, 78, "<lai")]
    jab = [(0, 1.5, 76, "hei>"), (2, 1, 71, "da"), (3, 1, 71, "ni"), (4, 1, 74, "da"), (5, 2, 76, "wou"), (8, 1.5, 74, "ya"), (11, 1, 71, "da"), (12, 1, 71, "di"), (13, 3, 69, "nou"),
           (18, 1, 71, "da"), (19, 1, 71, "ni"), (20, 1, 74, "da"), (21, 2, 78, "wei"), (24, 3, 76, "a>"), (32, 1.5, 76, "hei>"), (34, 1, 71, "da"), (35, 1, 74, "ni"), (36, 1, 76, "da"), (37, 2, 79, "wou"), (40, 1.5, 78, "ya"), (43, 1, 76, "da"), (44, 1, 74, "di"), (45, 3, 74, "nou"),
           (52, 1, 71, "ha"), (53, 1, 71, "ha"), (54, 1, 74, "ha"), (55, 6, 76, "<yei>")]
    full, quick = [], []
    for s in [start["fall"][0], start["fall"][0] + 8, start["open"][0]] + [start["climax"][0] + i for i in (0, 8, 16)]:
        full += place(song, s, cry) + place(song, s + 4, cry2)
    for i in range(0, 16, 4): quick += place(song, start["stop"][0] + i, jab)
    quick += place(song, start["climax"][0] + 16, jab) + place(song, start["climax"][0] + 20, jab) + place(song, start["tail"][0], jab) + place(song, start["tail"][0] + 4, jab)
    v1 = d.vocal(song, full, 9, 1.08, [in_scale(MIN, -2), in_scale(MIN, 2)], .3, .8, 2.8)
    v1 = wet(v1 + .25 * rk.echo(v1.mean(1), .75, .3), 2.0, 5500, 33, .28)
    v2 = d.vocal(song, quick, 10, 1.02, [in_scale(MIN, -2)], .4, .6, 3)
    v2 = wet(v2, .8, 5500, 34, .12)

    call = [(0, 3, 83, 3), (4, 2, 86, 0), (6, 1.5, 83, 0), (8, 6, 81, 2), (18, 3, 86, 3), (22, 1.5, 85, 0), (24, 6, 81, 2), (32, 3, 83, 3), (36, 2, 86, 0), (38, 1.5, 88, 0), (40, 6, 91, 3), (48, 2, 90, 0), (50, 2, 86, 2), (52, 9, 83, 2)]
    air = [n for i in range(0, 24, 4) for n in place(song, start["climax"][0] + i, call)] + place(song, start["intro"][0], call) + place(song, start["open"][0] + 4, call)
    lead = wet(rk.echo(d.whistle(song, air, octave=.22), .75, .3), 2.2, 6000, 31, .4)
    fx = sum(riser(song, s, n, 60 + s) for s, n in ((5, 2), (start["stop"][0], 1), (start["climax"][0], 4))) + .9 * shots(song, d.crash(), [(s, 0, 1) for n in ("fall", "open", "climax", "tail") for s in start[n]] + [(start["climax"][0] + i, 0, 1) for i in (8, 16)])
    stems = {"kick": level(kick, -11), "bass": level(bass, -15), "drums": level(drums, -17), "pads": level(d.duck(song, muffled(song, pads, [(1, 3)], 1200), hits, .5), -19.5),
             "octave": level(d.duck(song, octave, hits, .5), -23), "whistle": level(d.duck(song, lead, hits, .25), -22.5), "cry": level(d.duck(song, v1, hits, .25), -17), "jab": level(d.duck(song, v2, hits, .2), -17.5), "fx": level(fx, -28)}
    cuts = [(a(s) - int(n * song.step * SR), a(s) - 300) for s, n in ((5, 2), (start["climax"][0], 4))]
    cuts += [(a(bar, 11.5 if i < 2 else 12), a(bar + 1) - 300) for i, bar in enumerate(start["stop"][0] + j for j in (3, 11))]
    finish(song, stems, cuts, 2.8, -12, GAINS["plunge"], out, dump)


# tone of the finished mix, set by comparing it with the references
GAINS = {"haze": [0] * 9, "float": [0] * 9, "rush": [0, 0, 0, 0, -1, 0, 1, -0.5, -4], "plunge": [0, 0, 0, 0, -1, 0, 3.5, 6, 4]}
SONGS = {"haze": haze, "float": float_, "rush": rush, "plunge": plunge}

if __name__ == "__main__":
    SONGS[sys.argv[1]](sys.argv[2], sys.argv[3] if len(sys.argv) > 3 else None)
