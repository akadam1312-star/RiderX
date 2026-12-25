# Sound for the two Christmas win animations (Naughty List, Snow Globe), packed into one file
# of their own (shared/SfxConfig, the second of `win.files`): each sits in its own SLOT-second window.
# Instruments, effects and levels come from compose_win_sfx.py. Every hit is at the second it
# happens in client/WinNaughty and client/WinSnowGlobe, so if an animation's timing changes,
# change it here too, render again and upload again. All original, no carols quoted.
#   python3 tools/compose_christmas_sfx.py christmas-sfx.mp3 [folder for one wav per animation]
#   (needs the same as compose_win_sfx.py)
import os, subprocess, sys
import numpy as np
from scipy.io import wavfile
import compose_win_sfx as kit
from compose_win_sfx import (SR, Mix, band, boom, crackle, curve, deep, edges, filt, fire, gcurve,
                             knock, low, master, n_of, osc, ring, rng, saw, smooth_noise, steel, tt, voice, whoosh)

SLOT = 13.0
ORDER = ["naughty", "snowglobe"]
kit.LENGTH.update({"naughty": 12.0, "snowglobe": 12.5})  # keep in step with SfxConfig

# General MIDI instruments, from 0
CELESTA, GLOCK, BOX, TUBULAR, ORGAN, PIZZ, TREMOLO, HARP = 8, 9, 10, 14, 19, 45, 44, 46
STRINGS, CHOIR, TROMBONE, TUBA, HIT, HORN, BRASS, TAIKO = 48, 52, 57, 58, 55, 60, 61, 116

def link(d=0.12):  # one chain link hitting the next
    f = rng.uniform(1100, 2600)
    return ring([f, f * 1.43, f * 1.93, f * 2.71], d, rng.uniform(30, 60))
def chain(d, per_second, swell=False):  # a chain running out, or dragged
    out = np.zeros(n_of(d + 0.2))
    for i in range(int(d * per_second)):
        at = d * i / (d * per_second) + rng.uniform(0, 0.012); g = link() * rng.uniform(0.35, 1) * ((at / d) ** 1.5 if swell else 1)
        k = n_of(at); out[k:k + len(g)] += g[: len(out) - k]
    return out / np.abs(out).max()
def jingle(d=0.32):  # sleigh bells: a handful of little bells, all a bit different
    out = np.zeros(n_of(d))
    for _ in range(9):
        f = rng.uniform(4200, 8200); g = ring([f, f * 1.31, f * 1.72], d * 0.9, rng.uniform(16, 26)); k = n_of(rng.uniform(0, 0.028))
        out[k:k + len(g)] += g[: len(out) - k]
    return out / np.abs(out).max()
def crunch(d=0.22):  # a lump of snow packing down
    t = tt(d)
    return edges(band(d, [(0, 1900), (d, 800)], 0.9, win=512) * (0.35 + 0.65 * np.abs(smooth_noise(d, 150))) * np.exp(-14 * t) + 0.8 * osc(95 + 70 * np.exp(-40 * t)) * np.exp(-22 * t), 0.002)

# --- Naughty List: crack 0.55, chains 0.95 1.13 1.28, you strain 1.45, the road opens 2.05, he
#     climbs out 2.25-2.55, roars 3.15, still 3.85, down 4.15-5.45, up behind you 5.9, hands on
#     the slab 6.3, the big roar 6.65-8.15 ---------------------------------------------------
def naughty():
    m = Mix("naughty"); CRACK, OPEN, SHOULDERS, ROAR, HUSH, YANK, LAND, EMERGE, GRAB, ROAR2 = 0.55, 2.05, 2.55, 3.15, 3.85, 4.15, 5.45, 5.98, 6.3, 6.65
    # A quiet night: a music box that gets three notes in.
    for i, n in enumerate((88, 84, 81)): m.play(BOX, 0.02 + 0.17 * i, 0.5, n, 100, 0.3)
    m.put(edges(band(2.0, [(0, 700), (1, 1000), (2, 600)], 0.4) * curve(2, (0, 0.5), (1, 1), (2, 0)), 0.1, 0.2), 0, 0.09, -0.3, 0.4)
    # The road splits, and something is down there.
    m.put(boom(0.8, 1.4, 5200), CRACK, 0.75, send=0.3); deep(m, CRACK, 108)
    for _ in range(12): m.put(knock(rng.uniform(140, 520)), CRACK + rng.exponential(0.12), 0.28, rng.uniform(-0.6, 0.6), 0.3)
    m.play(TUBULAR, CRACK, 3, 57, 112, -0.2)
    d = OPEN - CRACK
    m.put(edges(low(d, [(0, 80), (d, 260)], 3) * (0.7 + 0.4 * smooth_noise(d, 17)) * curve(d, (0, 0.25), (d, 1)), 0.05, 0.01), CRACK, 0.6)
    m.play(TREMOLO, CRACK, d, [45, 46], 88); m.play(ORGAN, CRACK, d, [33], 84)
    m.put(voice(1.3, [(0, 34), (1.3, 47)], [(0, 0), (0.4, 0.6), (1.25, 1), (1.3, 0)], [(0, 0), (1.3, 0.2)], 0.85), 0.72, 0.36, 0, 0.35)
    # Three chains, each one a semitone nearer.
    for i, at in enumerate((0.95, 1.13, 1.28)):
        pan = (-0.6, 0.6, 0.0)[i]
        m.put(chain(0.2, 75, True), at - 0.2, 0.3, np.linspace(pan, pan * 0.3, n_of(0.4)), 0.25)
        m.put(steel(1250 + 170 * i, 0.5, 13), at, 0.34, pan, 0.35); m.put(knock(190 + 30 * i), at, 0.55, pan * 0.5)
        m.play(TAIKO, at, 0.5, 47 + i, 104 + 8 * i, pan * 0.5); m.play(HORN, at, 0.17, [57 + i, 63 + i], 104 + 6 * i)
    # Full throttle, getting nowhere.
    d = OPEN - 1.45
    rev = saw(gcurve(d, (0, 95), (0.25, 210), (d, 290)), 5200) * (0.75 + 0.25 * osc(np.full(n_of(d), 34.0)))
    m.put(edges(np.tanh(1.6 * filt(rev, "low", 1900)) * curve(d, (0, 0.4), (0.2, 1), (d, 0.9)), 0.02, 0.01), 1.45, 0.24, 0.25, 0.15)
    m.put(edges(band(d, [(0, 1700), (d, 2500)], 0.2) * (0.7 + 0.3 * smooth_noise(d, 25)), 0.03, 0.01), 1.45, 0.17, 0.2)
    m.put(chain(d, 26), 1.45, 0.2, -0.1, 0.25); m.play(TREMOLO, 1.45, d, [57, 63], 112)
    # The road tears open and he comes up out of it.
    m.put(boom(1.4, 2.6, 8000), OPEN, 0.85, send=0.3); deep(m, OPEN, 122); m.play("drums", OPEN, 1.5, [57], 104)
    for _ in range(18): m.put(knock(rng.uniform(70, 340), 0.2), OPEN + rng.exponential(0.28), 0.28, rng.uniform(-0.8, 0.8), 0.3)
    for i, n in enumerate((33, 36, 39, 41)): m.play(TUBA, OPEN + 0.2 + 0.2 * i, 0.24, [n, n + 12], 104 + 5 * i); m.play(TROMBONE, OPEN + 0.2 + 0.2 * i, 0.24, [n + 12, n + 19], 100 + 6 * i)
    m.play(CHOIR, OPEN + 0.2, 0.9, [45, 51, 57], 104); m.play(ORGAN, OPEN, 1.08, [33, 45, 51], 100)
    m.put(edges(band(1.05, [(0, 200), (1.05, 1500)], 0.8) * curve(1.05, (0, 0.2), (1, 1), (1.05, 0))), OPEN, 0.42, send=0.3)
    m.put(boom(0.7, 1.1, 3000), SHOULDERS, 0.6, send=0.25); deep(m, SHOULDERS, 114)
    m.put(chain(0.8, 30), SHOULDERS - 0.2, 0.2, 0.3, 0.3)
    # The first roar, cut dead.
    def roar(at, d, g, low_=0.0):
        m.put(voice(d, [(0, 78), (0.12, 138), (d * 0.6, 112), (d, 60)], [(0, 0), (0.035, 1), (d * 0.7, 0.92), (d, 0)], [(0, 0.45), (0.1, 1), (d * 0.7, 0.9), (d, 0.15)], 0.6), at, g, 0, 0.45)
        m.put(voice(d, [(0, 47), (0.12, 69), (d, 38)], [(0, 0), (0.05, 1), (d * 0.7, 0.9), (d, 0)], [(0, 0.2), (0.1, 0.55), (d, 0.1)], 0.8), at, g * 0.6, 0, 0.3)
    m.put(boom(1.0, 1.6, 7000), ROAR, 0.6, send=0.3); deep(m, ROAR, 120); roar(ROAR, 0.75, 0.78)
    m.play(BRASS, ROAR, 0.6, [45, 51, 57, 60], 118); m.play(HIT, ROAR, 0.5, [45], 108); m.play(ORGAN, ROAR, 0.62, [33, 45, 57, 60, 63], 112)
    # Nothing: one link of chain, and a breath.
    m.put(link(0.3), 3.96, 0.5, 0.3, 0.6); m.put(link(0.3), 4.05, 0.35, -0.3, 0.6)
    # Down through the rock.
    d = LAND - YANK
    m.put(boom(1.3, 1.8, 8000), YANK, 0.85, send=0.3); deep(m, YANK); m.put(chain(d, 42), YANK, 0.27, 0, 0.25)
    fall = band(d, [(0, 3000), (d, 380)], 0.7) * curve(d, (0, 0.7), (0.3, 0.75), (d - 0.05, 1), (d, 0)) * (0.75 + 0.25 * np.sin(2 * np.pi * np.cumsum(gcurve(d, (0, 6), (d, 17))) / SR))
    m.put(edges(fall, 0.01, 0.01), YANK, 0.75, 0.6 * np.sin(2 * np.pi * 1.4 * tt(d)), 0.3)
    m.put(edges(np.tanh(1.5 * (saw(gcurve(d, (0, 440), (d, 58)), 5000) + saw(gcurve(d, (0, 622), (d, 82)), 5000))) * curve(d, (0, 0.8), (d, 1)), 0.01, 0.02), YANK, 0.17, 0, 0.4)
    run = np.linspace(YANK, LAND - 0.06, 19)[:-1]
    for i, at in enumerate(run): m.play(ORGAN, at, 0.1, [84 - 3 * i, 78 - 3 * i], 108); m.play(TREMOLO, at, 0.1, [81 - 2 * i], 104)
    for i in range(7): m.play(TAIKO, YANK + 0.18 * (i + 1) - 0.06, 0.4, 50 - i, 88 + 4 * i, 0.3 * (-1) ** i)
    m.play(CHOIR, YANK, d - 0.04, [57, 63, 69], 116)
    # The slab, over the lava.
    m.put(boom(1.2, 2.2, 6000), LAND, 0.9, send=0.3); m.put(knock(75, 0.35), LAND, 0.8); m.put(chain(0.4, 50), LAND, 0.34, 0, 0.3); deep(m, LAND, 122)
    d = 12.0 - LAND
    m.put(fire(d, curve(d, (0, 0), (0.2, 0.55), (ROAR2 - LAND, 0.7), (ROAR2 - LAND + 0.1, 1), (3.2, 0.55), (d, 0.35)), 420), LAND, 0.2, 0, 0.2)
    m.put(crackle(d, 24), LAND, 0.2, 0.2, 0.25)
    for _ in range(26):  # bubbles
        f = rng.uniform(75, 190); k = rng.uniform(0.09, 0.2)
        m.put(edges(osc(gcurve(k, (0, f), (k, f * 2.4))) * np.sin(np.pi * tt(k) / k), 0.005), LAND + rng.uniform(0.1, d - 0.4), 0.17, rng.uniform(-0.9, 0.9), 0.3)
    # He is behind you.
    m.play(TREMOLO, LAND + 0.1, ROAR2 - LAND - 0.2, [57, 58], 96); m.play(CHOIR, EMERGE - 0.08, 0.66, [45, 51], 102)
    m.put(boom(0.8, 1.4, 2600), EMERGE, 0.62, send=0.3); m.put(whoosh(0.9, 0.25, 260, 1500, 0.9), EMERGE - 0.1, 0.55, send=0.3)
    m.play(TUBA, EMERGE, 0.28, [33, 45], 112)
    for p in (-0.6, 0.6): m.put(boom(0.5, 0.8, 3600), GRAB, 0.5, p, 0.25); m.put(knock(120, 0.25), GRAB, 0.5, p)
    m.play(TUBA, GRAB, 0.22, [36, 48], 118); deep(m, GRAB, 116); m.put(chain(0.25, 60), GRAB, 0.25, 0, 0.3)
    m.put(edges(band(0.3, [(0, 1300), (0.3, 450)], 0.5) * curve(0.3, (0, 0), (0.24, 1), (0.3, 0))), GRAB + 0.02, 0.22, 0, 0.3)  # breathes in
    # The big one.
    m.put(boom(1.9, 4.0, 9000), ROAR2, 0.95, send=0.35); deep(m, ROAR2); m.play("drums", ROAR2, 3, [49, 52, 57], 122); roar(ROAR2, 1.75, 0.92)
    for p in (-0.7, 0.7): m.put(fire(1.9, curve(1.9, (0, 0), (0.06, 1), (1.2, 0.8), (1.9, 0)), 950), ROAR2, 0.36, p, 0.2)
    m.play(ORGAN, ROAR2, 1.7, [33, 45, 52, 57, 60, 64], 122); m.play(BRASS, ROAR2, 1.5, [45, 52, 57, 60, 64], 122); m.play(TROMBONE, ROAR2, 1.6, [33, 45], 124)
    m.play(CHOIR, ROAR2, 1.8, [57, 60, 64, 69], 120); m.play(HIT, ROAR2, 0.8, [45, 57], 118); m.play(STRINGS, ROAR2, 1.8, [57, 64, 69, 72], 112)
    for i in range(6): m.play(TAIKO, ROAR2 + 0.25 * (i + 1), 0.5, 45 if i % 2 else 41, 106 - 4 * i, 0.3 * (-1) ** i)
    # Down here for good: a bell, low voices, and the music box again, slower and wrong.
    m.play(TUBULAR, 8.4, 3, 45, 112, -0.2); m.play(TUBULAR, 10.2, 2, 45, 92, -0.2)
    m.play(CHOIR, 8.3, 3.2, [45, 48, 52], 88); m.play(ORGAN, 8.3, 3.2, [33, 45], 70)
    for i, n in enumerate((88, 84, 81, 87, 83, 80, 81)): m.play(BOX, 8.75 + 0.36 * i, 1.0, n, 104 - 5 * i, 0.3)
    m.put(voice(1.3, [(0, 44), (1.3, 34)], [(0, 0), (0.4, 0.8), (1.3, 0)], [(0, 0.05), (1.3, 0.02)], 0.85), 9.3, 0.3, 0, 0.35)
    m.orchestra(0.85, 0.36)
    return m.finish(2.8, [(0, 1), (HUSH - 0.02, 1), (HUSH + 0.03, 0.1), (YANK - 0.006, 0.1), (YANK, 1), (ROAR2 - 0.07, 1), (ROAR2 - 0.055, 0.12), (ROAR2 - 0.004, 0.12), (ROAR2, 1), (10.4, 1), (11.9, 0), (14, 0)])

# --- Snow Globe: the tree's tiers 0.59 0.77 0.95 1.13 1.31, you go 1.35, climb 1.75-3.75, over
#     the star and light it 4.25, down 5.05, the view draws back 5.35, on its stand 6.15 --------
def snowglobe():
    m = Mix("snowglobe"); GO, UP, TOP, LIT, DOWN, CLOSE, SET = 1.35, 1.75, 3.75, 4.25, 5.05, 5.35, 6.15
    # Snow falls and the lights go down.
    m.put(edges(band(6.0, [(0, 900), (3, 1300), (6, 800)], 0.5) * (0.7 + 0.3 * smooth_noise(6, 1.5)), 0.4, 0.8), 0, 0.05, 0, 0.4)
    m.play(HARP, 0.02, 1.2, [57], 84); m.play(STRINGS, 0.0, 1.7, [57, 64], 72)
    for i, n in enumerate((69, 73, 76)): m.play(HARP, 0.1 + 0.09 * i, 1.0, n, 84)
    # Tier by tier, up a chord, each with a thump of snow.
    for i, n in enumerate((69, 73, 76, 81, 85)):
        at = 0.594 + 0.18 * i; pan = 0.35 * (-1) ** i
        m.put(crunch(), at, 0.5, pan, 0.25); m.put(whoosh(0.2, 0.15, 500, 1500 + 350 * i, 0.5), at - 0.15, 0.22, pan, 0.3)
        m.play(PIZZ, at, 0.3, [n - 12, n - 24], 110); m.play(CELESTA, at, 0.9, [n, n + 12], 104); m.play("drums", at, 0.3, [47 + i], 64)
        m.put(jingle(), at, 0.13, pan, 0.4)
    # Off you go.
    d = UP - GO + 0.15
    rev = saw(gcurve(d, (0, 110), (0.2, 170), (d, 250)), 4200)
    m.put(edges(np.tanh(1.4 * filt(rev, "low", 1500)) * curve(d, (0, 0.3), (0.2, 1), (d, 0)), 0.03, 0.05), GO, 0.15, np.linspace(-0.5, 0, n_of(d)), 0.15)
    m.put(whoosh(0.7, 0.42, 400, 2400, 0.6), GO, 0.36, np.linspace(-0.5, 0.2, n_of(0.7)), 0.3)
    # Up and round: a light for every note, faster and higher. `u` = how far up, as in rideAt.
    when = lambda u: UP + (TOP - UP) * (-0.55 + np.sqrt(0.3025 + 1.8 * u)) / 0.9
    tune = [69, 73, 76, 73, 74, 78, 81, 78, 76, 80, 83, 80, 81, 85, 88, 85, 86, 90, 93, 90, 92, 95, 97, 100]
    for i, n in enumerate(tune):
        at = when(i / len(tune)); pan = -0.6 * np.cos(2 * np.pi * 3.5 * i / len(tune))
        m.play(GLOCK, at, 0.5, n, 88 + i, 0.4 if pan > 0 else -0.4); m.play(CELESTA, at, 0.5, n, 104, 0.0)
        if i % 2 == 0: m.play(PIZZ, at, 0.25, [n - 24, n - 12], 96 + i); m.put(jingle(0.26), at, 0.12 + 0.004 * i, pan, 0.3)
        m.put(ring([440 * 2 ** ((n + 12 - 69) / 12)], 0.4, 13), at, 0.05, pan, 0.6)
    turn = tt(TOP - UP)
    round_ = -0.7 * np.cos(2 * np.pi * 3.5 * (0.55 * turn / 2 + 0.45 * (turn / 2) ** 2))
    m.put(edges(band(TOP - UP, [(0, 600), (TOP - UP, 2200)], 0.5) * curve(TOP - UP, (0, 0.3), (TOP - UP, 1)) * (0.6 + 0.4 * np.abs(round_) / 0.7), 0.05, 0.05), UP, 0.17, round_, 0.3)
    for at, dur, notes in ((UP, when(1 / 3) - UP, [57, 61, 64]), (when(1 / 3), when(2 / 3) - when(1 / 3), [59, 62, 66]), (when(2 / 3), TOP - when(2 / 3), [61, 64, 69])):
        m.play(STRINGS, at, dur, notes, 92 + int(8 * (at - UP))); m.play(HORN, at, dur, [notes[0] - 12, notes[2] - 12], 80)
    # Over the top, holding its breath.
    d = LIT - TOP
    for i in range(12): m.play(HARP, TOP + i * d / 12.5, 0.5, [76, 80, 83, 86, 88, 92, 95, 98, 100, 104, 107, 110][i], 92 + 2 * i)
    m.play(TREMOLO, TOP, d - 0.05, [64, 71, 74, 80], 104); m.play("drums", TOP + 0.02, d - 0.06, [59], 40)
    m.put(edges(band(d, [(0, 900), (d, 6000)], 0.5) * curve(d, (0, 0.1), (d, 1)) ** 1.5, 0.03, 0.01), TOP, 0.3, 0, 0.3)
    # The star.
    m.put(boom(0.9, 2.2, 6500), LIT, 0.5, send=0.4); m.play(47, LIT, 1.4, 45, 118); m.play("drums", LIT, 3, [49, 57], 108)
    for p, r in ((-0.5, 1), (0.5, 1.003)): m.put(ring([880 * r, 1109 * r, 1319 * r, 1760 * r, 2637 * r, 3520 * r], 3.0, 1.7), LIT, 0.24, p, 0.6)
    m.play(BRASS, LIT, 1.1, [57, 64, 69, 73, 76], 116); m.play(STRINGS, LIT, 1.75, [57, 64, 69, 76, 81, 85], 114); m.play(CHOIR, LIT, 1.8, [69, 73, 76, 81], 116)
    m.play(TUBULAR, LIT, 2.4, [69, 76], 116); m.play(HORN, LIT, 1.0, [45, 57, 61], 104)
    for i, n in enumerate((105, 100, 97, 93, 88, 85, 81)): m.play(GLOCK, LIT + 0.1 + 0.1 * i, 0.7, n, 100 - 3 * i, 0.4 * (-1) ** i)  # it runs down the tree
    for i in range(7): m.put(jingle(), LIT + 0.115 * i, 0.2 - 0.015 * i, 0.4 * (-1) ** i, 0.4)
    m.put(crackle(1.2, 45) * np.linspace(1, 0, n_of(1.3)), LIT, 0.14, 0, 0.5)
    # Down into the snow.
    m.put(crunch(0.3), DOWN, 0.7, -0.4, 0.25); m.put(boom(0.45, 0.8, 2200), DOWN, 0.42, -0.3, 0.25); m.play(PIZZ, DOWN, 0.4, [45, 57], 116); m.put(jingle(), DOWN, 0.2, -0.4, 0.4)
    # The view draws back... it was all in a globe.
    m.play(HORN, DOWN + 0.05, 1.0, [50, 57, 62], 84); m.play(STRINGS, DOWN + 0.95, 0.2, [56, 62, 64], 70)
    m.put(whoosh(0.85, 0.7, 1500, 300, 0.7), CLOSE, 0.34, send=0.35)
    m.put(knock(130, 0.3), SET, 0.95, 0, 0.3); m.put(knock(210, 0.2), SET + 0.012, 0.45, 0.1, 0.3); m.put(boom(0.4, 0.7, 1300), SET, 0.4, send=0.2)
    m.put(ring([1480, 2290, 3520, 4700], 1.6, 3.6), SET + 0.01, 0.2, 0.1, 0.7)  # the glass rings
    m.play(CELESTA, SET, 1.2, [57, 64, 69], 96)
    # The snow whirls in the glass.
    d = 3.0
    m.put(edges(band(d, [(0, 1800), (0.4, 3400), (d, 1500)], 0.4) * curve(d, (0, 0), (0.3, 1), (1.1, 0.7), (d, 0)), 0.05, 0.1), SET, 0.1, 0.7 * np.sin(2 * np.pi * np.cumsum(gcurve(d, (0, 1.6), (d, 0.4))) / SR), 0.5)
    for i in range(16):
        f = 440 * 2 ** (rng.choice([24, 28, 31, 36, 40]) / 12)
        m.put(ring([f, f * 2.01], 0.7, 8), SET + 0.1 + 2.6 * (i / 16) ** 1.2, 0.055 * (1 - 0.5 * i / 16), rng.uniform(-0.8, 0.8), 0.8)
    # A music box plays, winding down. A waltz of our own.
    beat = 0.24; at = SET + 0.55
    waltz = [(76, 2), (81, 1), (85, 2), (83, 1), (81, 1), (78, 1), (74, 1), (80, 3), (76, 2), (80, 1), (83, 2), (81, 1), (81, 3)]
    bass = [(57, 64), (57, 66), (62, 66), (52, 62), (52, 62), (56, 62), (57, 64)]
    x = at; step = 0
    for n, k in waltz:
        m.play(BOX, x, 1.4, n, 112); m.play(CELESTA, x, 0.9, n, 62, 0.2)
        x += beat * k * (1 + 0.012 * step); step += k
    x = at
    for i, (a, b) in enumerate(bass):
        slow = beat * (1 + 0.012 * 3 * i)
        m.play(BOX, x, 1.2, a, 88, -0.2)
        for j in (1, 2): m.play(BOX, x + slow * j, 0.7, [b, {62: 68}.get(b, 69)], 62, -0.2)
        x += slow * 3
    m.play(STRINGS, SET + 0.5, 5.4, [57, 64], 54)
    # A happy hop, twice.
    for h in (SET + 1.0, SET + 3.6):
        m.put(edges(osc(gcurve(0.2, (0, 330), (0.2, 720))) * np.exp(-9 * tt(0.2)), 0.004), h, 0.1, -0.3, 0.3); m.put(crunch(0.18), h + 0.5, 0.26, -0.3, 0.25); m.put(jingle(), h + 0.5, 0.1, -0.3, 0.4)
    m.orchestra(0.85, 0.36)
    return m.finish(2.4, [(0, 1), (LIT - 0.05, 1), (LIT - 0.035, 0.2), (LIT - 0.004, 0.2), (LIT, 1), (11.7, 1), (12.45, 0), (14, 0)])

if __name__ == "__main__":
    full = np.zeros((n_of(SLOT * len(ORDER)), 2))
    for i, name in enumerate(ORDER):
        x = master({"naughty": naughty, "snowglobe": snowglobe}[name](), name)
        full[n_of(i * SLOT): n_of(i * SLOT) + len(x)] = x
        if len(sys.argv) > 2:
            os.makedirs(sys.argv[2], exist_ok=True)
            wavfile.write(f"{sys.argv[2]}/{name}.wav", SR, (x * 32767).astype(np.int16))
    pcm = (full * 32767).astype(np.int16).tobytes()
    subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-f", "s16le", "-ar", str(SR), "-ac", "2", "-i", "-", "-c:a", "libmp3lame", "-b:a", "192k", sys.argv[1]], input=pcm, check=True)
    print("wrote", sys.argv[1])
