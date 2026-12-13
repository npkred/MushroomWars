#!/usr/bin/env python3
"""Synthesizes every sound effect and both music loops of Mushroom Wars.

    python3 tools/make_sounds.py          (needs numpy + scipy)

Writes 16-bit mono WAVs to assets/audio/sfx/ and assets/audio/music/.
Everything is generated from code (no samples), so the sounds are ours to
ship. Rerunning overwrites the files with identical output (fixed seed).
Replace any of them with a real recording of the same name whenever you like:
the Audio autoload only cares about the file name (see docs/ART_AND_ASSETS.md).
"""
import os
import wave

import numpy as np
from scipy.signal import butter, lfilter

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SFX = os.path.join(ROOT, "assets", "audio", "sfx")
MUSIC = os.path.join(ROOT, "assets", "audio", "music")
SR = 22050
rng = np.random.default_rng(1234)


# --- basic building blocks ----------------------------------------------------

def t_axis(sec):
    return np.arange(int(sec * SR)) / SR


def note_freq(name):
    """'A4', 'C#5', 'Bb3' -> Hz."""
    names = {"C": 0, "D": 2, "E": 4, "F": 5, "G": 7, "A": 9, "B": 11}
    semis = names[name[0]]
    rest = name[1:]
    if rest[0] == "#":
        semis += 1
        rest = rest[1:]
    elif rest[0] == "b":
        semis -= 1
        rest = rest[1:]
    midi = 12 * (int(rest) + 1) + semis
    return 440.0 * 2 ** ((midi - 69) / 12)


def phase_of(freq, n):
    """Phase array for a constant or swept frequency (array)."""
    f = np.broadcast_to(np.asarray(freq, dtype=float), (n,))
    return 2 * np.pi * np.cumsum(f) / SR


def sine(freq, sec):
    n = int(sec * SR)
    return np.sin(phase_of(freq, n))


def square(freq, sec, duty=0.5):
    n = int(sec * SR)
    ph = (phase_of(freq, n) / (2 * np.pi)) % 1.0
    return np.where(ph < duty, 1.0, -1.0)


def triangle(freq, sec):
    n = int(sec * SR)
    ph = (phase_of(freq, n) / (2 * np.pi)) % 1.0
    return 4 * np.abs(ph - 0.5) - 1


def saw(freq, sec):
    n = int(sec * SR)
    ph = (phase_of(freq, n) / (2 * np.pi)) % 1.0
    return 2 * ph - 1


def noise(sec):
    return rng.uniform(-1, 1, int(sec * SR))


def sweep(f0, f1, sec, curve=1.0):
    x = np.linspace(0, 1, int(sec * SR)) ** curve
    return f0 + (f1 - f0) * x


def env(sec, attack=0.005, decay=None, sustain=1.0, release=0.05, power=1.0):
    """Linear attack, then hold `sustain`, then release to 0. If decay is
    given the level falls exponentially-ish from 1 over `decay` seconds."""
    n = int(sec * SR)
    t = np.arange(n) / SR
    e = np.ones(n)
    a = max(1, int(attack * SR))
    e[:a] = np.linspace(0, 1, a)
    if decay is not None:
        e[a:] = np.exp(-(t[a:] - attack) / max(decay, 1e-4))
    else:
        e[a:] = sustain
    r = min(n, max(1, int(release * SR)))
    e[-r:] *= np.linspace(1, 0, r)
    return e ** power


def lowpass(x, cutoff, order=2):
    b, a = butter(order, min(cutoff / (SR / 2), 0.99), btype="low")
    return lfilter(b, a, x)


def highpass(x, cutoff, order=2):
    b, a = butter(order, min(cutoff / (SR / 2), 0.99), btype="high")
    return lfilter(b, a, x)


def bandpass(x, lo, hi, order=2):
    b, a = butter(order, [lo / (SR / 2), min(hi / (SR / 2), 0.99)], btype="band")
    return lfilter(b, a, x)


def mix(*parts):
    n = max(len(p) for p in parts)
    out = np.zeros(n)
    for p in parts:
        out[: len(p)] += p
    return out


def at(sound, offset_sec, total=None):
    pad = np.zeros(int(offset_sec * SR))
    out = np.concatenate([pad, sound])
    if total:
        out = np.pad(out, (0, max(0, int(total * SR) - len(out))))
    return out


def echo(x, delay=0.12, feedback=0.35, taps=4):
    d = int(delay * SR)
    out = np.concatenate([x, np.zeros(d * taps)])
    for i in range(1, taps + 1):
        out[d * i: d * i + len(x)] += x * feedback ** i
    return out


def pluck(freq, sec, damping=0.996):
    """Karplus-Strong plucked string."""
    n = int(sec * SR)
    period = max(2, int(SR / freq))
    buf = rng.uniform(-1, 1, period)
    out = np.zeros(n)
    for i in range(n):
        out[i] = buf[i % period]
        buf[i % period] = damping * 0.5 * (buf[i % period] + buf[(i + 1) % period])
    return out


def write(path, x, peak=0.89):
    x = np.asarray(x, dtype=float)
    m = np.max(np.abs(x)) or 1.0
    x = np.tanh(1.2 * x / m) / np.tanh(1.2) * peak
    data = (x * 32767).astype("<i2")
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with wave.open(path, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(data.tobytes())
    print("wrote", os.path.relpath(path, ROOT), "%.2fs" % (len(x) / SR))


def sfx(name, x):
    write(os.path.join(SFX, name + ".wav"), x)


# --- sound effects -------------------------------------------------------------

def make_sfx():
    # Swing: a short airy whoosh.
    d = 0.2
    w = bandpass(noise(d), 500, 3500) * env(d, 0.03, decay=0.06, power=1.2)
    sfx("swing", w)

    # Hit: punchy thump + click + body.
    d = 0.22
    kick = sine(sweep(190, 55, d, 0.5), d) * env(d, 0.002, decay=0.07)
    click = highpass(noise(0.02), 2000) * env(0.02, 0.001, decay=0.006)
    body = square(sweep(260, 140, 0.08), 0.08, 0.4) * env(0.08, 0.002, decay=0.025) * 0.4
    sfx("hit", mix(kick, click * 0.8, body))

    # Crit: the hit plus a bright metallic ring.
    d = 0.5
    ring = (sine(1320, d) + 0.6 * sine(1985, d) + 0.3 * sine(2790, d)) * env(d, 0.002, decay=0.12) * 0.45
    sfx("crit", mix(kick * 1.2, click, body, ring, at(highpass(noise(0.05), 3000) * env(0.05, 0.001, decay=0.015) * 0.5, 0.0)))

    # Hurt: low thud and a short descending "oof".
    d = 0.3
    thud = sine(sweep(140, 50, d, 0.5), d) * env(d, 0.002, decay=0.08)
    oof = lowpass(square(sweep(330, 150, 0.18), 0.18, 0.3), 1800) * env(0.18, 0.005, decay=0.07) * 0.5
    sfx("hurt", mix(thud, oof))

    # Dodge: a quick rising whoosh.
    d = 0.18
    sfx("dodge", highpass(noise(d), 900) * env(d, 0.04, decay=0.05) * np.linspace(0.6, 1.0, int(d * SR)))

    # Coin: the classic two-note ding.
    a = square(988, 0.07, 0.5) * env(0.07, 0.001, release=0.005)
    b = square(1319, 0.32, 0.5) * env(0.32, 0.001, decay=0.1)
    sfx("coin", lowpass(np.concatenate([a, b]), 5000) * 0.7)

    # Plant: soft pop in the dirt.
    d = 0.16
    pop = sine(sweep(380, 900, d, 0.4), d) * env(d, 0.002, decay=0.04)
    dirt = lowpass(noise(0.08), 900) * env(0.08, 0.002, decay=0.02) * 0.6
    sfx("plant", mix(pop * 0.7, dirt))

    # Water: little bubbles and a splash.
    parts = [lowpass(noise(0.35), 2500) * env(0.35, 0.03, decay=0.12) * 0.35]
    for i in range(7):
        f = rng.uniform(700, 1500)
        b = sine(sweep(f, f * 1.6, 0.05), 0.05) * env(0.05, 0.002, decay=0.015) * 0.5
        parts.append(at(b, 0.03 + i * 0.04))
    sfx("water", mix(*parts))

    # Harvest: bright pluck arpeggio.
    parts = []
    for i, n in enumerate(["C6", "E6", "G6", "C7"]):
        parts.append(at(triangle(note_freq(n), 0.18) * env(0.18, 0.002, decay=0.06) * 0.6, i * 0.045))
    sfx("harvest", mix(*parts))

    # Chop: wooden knock.
    d = 0.14
    knock = sine(sweep(260, 170, d), d) * env(d, 0.001, decay=0.035)
    crack = bandpass(noise(0.03), 1200, 3200) * env(0.03, 0.001, decay=0.008)
    sfx("chop", mix(knock, crack * 0.9))

    # Tree fall: creak, then a crash and a thud.
    d = 0.6
    creak = lowpass(saw(sweep(95, 70, d) + 6 * np.sin(2 * np.pi * 9 * t_axis(d)), d), 900) * env(d, 0.05, release=0.1) * 0.35
    crash = lowpass(noise(0.5), 1800) * env(0.5, 0.004, decay=0.15)
    thud = sine(sweep(110, 40, 0.4, 0.5), 0.4) * env(0.4, 0.002, decay=0.12)
    sfx("tree_fall", mix(creak, at(crash, 0.45), at(thud, 0.45)))

    # Build: three hammer knocks and a sparkle.
    knocks = [at(mix(sine(sweep(f, f * 0.7, 0.1), 0.1) * env(0.1, 0.001, decay=0.025),
                     bandpass(noise(0.02), 1500, 4000) * env(0.02, 0.001, decay=0.006) * 0.7), i * 0.13)
              for i, f in enumerate([420, 380, 460])]
    sparkle = at(mix(*[at(sine(note_freq(n), 0.25) * env(0.25, 0.002, decay=0.07) * 0.3, j * 0.05)
                       for j, n in enumerate(["G6", "B6", "D7"])]), 0.42)
    sfx("build", mix(*knocks, sparkle))

    # Buy: ka-ching.
    bell = lambda f, d: (sine(f, d) + 0.5 * sine(f * 2.01, d) + 0.25 * sine(f * 3.02, d)) * env(d, 0.001, decay=d / 3)
    shimmer = highpass(noise(0.25), 5000) * env(0.25, 0.01, decay=0.08) * 0.25
    sfx("buy", mix(at(lowpass(noise(0.05), 3000) * env(0.05, 0.001, decay=0.01), 0), at(bell(1568, 0.5) * 0.5, 0.04), at(bell(2093, 0.6) * 0.5, 0.12), at(shimmer, 0.1)))

    # Goal complete: little fanfare.
    parts = []
    for i, n in enumerate(["G5", "B5", "D6"]):
        parts.append(at(lowpass(square(note_freq(n), 0.12, 0.25), 4000) * env(0.12, 0.002, release=0.02) * 0.5, i * 0.09))
    chord = mix(*[lowpass(square(note_freq(n), 0.5, 0.25), 3500) * env(0.5, 0.004, decay=0.2) * 0.35 for n in ["G5", "D6", "G6"]])
    sfx("goal", mix(*parts, at(chord, 0.27)))

    # Sweep (all goals done): bigger fanfare.
    parts = []
    for i, n in enumerate(["C5", "E5", "G5", "C6", "E6", "G6"]):
        parts.append(at(lowpass(square(note_freq(n), 0.1, 0.25), 4500) * env(0.1, 0.002, release=0.02) * 0.45, i * 0.07))
    chord = mix(*[lowpass(square(note_freq(n), 0.9, 0.3), 3500) * env(0.9, 0.004, decay=0.35) * 0.3 for n in ["C5", "G5", "C6", "E6"]])
    sfx("sweep", echo(mix(*parts, at(chord, 0.42)), 0.11, 0.25, 3))

    # Star (night report): bright ping.
    d = 0.6
    sfx("star", echo((sine(1760, d) + 0.5 * sine(2640, d) + 0.2 * sine(3520, d)) * env(d, 0.002, decay=0.12), 0.09, 0.3, 3))

    # Night falls: ominous gong.
    d = 2.6
    t = t_axis(d)
    gong = sum(a * np.sin(2 * np.pi * f * t) for f, a in [(55, 1.0), (82.4, 0.6), (131, 0.35), (207, 0.25), (311, 0.15)])
    gong = gong * env(d, 0.02, decay=0.9)
    hitn = lowpass(noise(0.3), 1200) * env(0.3, 0.002, decay=0.08) * 0.6
    sfx("night", mix(gong, hitn))

    # Blood moon: deep horn swelling up.
    d = 2.8
    t = t_axis(d)
    horn = saw(55 + 1.5 * np.sin(2 * np.pi * 5 * t), d) + 0.7 * saw(55 * 1.5, d) + 0.5 * saw(110.5, d)
    cutoff_env = np.linspace(200, 1400, len(horn))
    horn_f = np.zeros_like(horn)
    step = 2205
    for s in range(0, len(horn), step):
        horn_f[s:s + step] = lowpass(horn[max(0, s - 500):s + step], cutoff_env[s])[-len(horn[s:s + step]):]
    sfx("blood_moon", mix(horn_f * env(d, 0.6, release=0.8) * 0.8, at(gong * 0.6, 0.0)))

    # Morning: bright chime arpeggio.
    parts = []
    for i, n in enumerate(["C5", "E5", "G5", "C6", "E6"]):
        parts.append(at(bell(note_freq(n), 0.9) * 0.4, i * 0.09))
    sfx("day", echo(mix(*parts), 0.15, 0.25, 3))

    # Knock-out: cartoon boing down + poof.
    d = 0.55
    t = t_axis(d)
    boing = sine(sweep(820, 110, d, 0.6) * (1 + 0.06 * np.sin(2 * np.pi * 18 * t)), d) * env(d, 0.003, decay=0.22)
    poof = lowpass(noise(0.35), 1500) * env(0.35, 0.01, decay=0.1) * 0.6
    sfx("ko", mix(boing * 0.8, at(poof, 0.12)))

    # House hit: heavy wooden thud.
    d = 0.3
    sfx("house_hit", mix(sine(sweep(120, 55, d, 0.5), d) * env(d, 0.002, decay=0.08),
                         lowpass(noise(0.15), 1400) * env(0.15, 0.002, decay=0.04) * 0.7,
                         bandpass(noise(0.03), 1500, 3500) * env(0.03, 0.001, decay=0.01) * 0.5))

    # Arrow: twang + fly.
    tw = pluck(196, 0.3, 0.99) * env(0.3, 0.001, decay=0.1)
    fly = bandpass(noise(0.2), 2000, 6000) * env(0.2, 0.02, decay=0.05) * 0.3
    sfx("arrow", mix(tw, at(fly, 0.03)))

    # Golden flower: magic sparkle.
    parts = []
    for i, n in enumerate(["C6", "D6", "E6", "G6", "A6", "C7", "D7", "E7"]):
        parts.append(at(sine(note_freq(n), 0.3) * env(0.3, 0.002, decay=0.08) * 0.45, i * 0.05))
    shimmer = highpass(noise(0.8), 6000) * env(0.8, 0.05, decay=0.25) * 0.2
    sfx("golden", echo(mix(*parts, shimmer), 0.1, 0.3, 3))

    # UI click.
    sfx("click", lowpass(square(1200, 0.03, 0.5), 4000) * env(0.03, 0.001, decay=0.008) * 0.6)

    # Door: wooden creak + soft knock.
    d = 0.35
    t = t_axis(d)
    creak = bandpass(saw(180 + 40 * np.sin(2 * np.pi * 3 * t), d), 300, 1800) * env(d, 0.03, release=0.08) * 0.35
    sfx("door", mix(creak, at(sine(sweep(200, 140, 0.1), 0.1) * env(0.1, 0.001, decay=0.03), 0.25)))

    # Combo tick: short rising ping (the game raises its pitch with the combo).
    sfx("combo", mix(sine(sweep(880, 1320, 0.09), 0.09) * env(0.09, 0.001, decay=0.03),
                     sine(1760, 0.12) * env(0.12, 0.001, decay=0.04) * 0.3))

    # Wake-up: player respawn / level-up style swell.
    parts = [at(triangle(note_freq(n), 0.25) * env(0.25, 0.01, decay=0.1) * 0.5, i * 0.06) for i, n in enumerate(["G4", "C5", "E5", "G5"])]
    sfx("respawn", mix(*parts))


# --- music ------------------------------------------------------------------------

def drum_kick(d=0.25):
    return sine(sweep(150, 45, d, 0.4), d) * env(d, 0.001, decay=0.09)


def drum_snare(d=0.2):
    tone = sine(sweep(240, 180, d), d) * env(d, 0.001, decay=0.04) * 0.5
    sn = bandpass(noise(d), 1200, 7000) * env(d, 0.001, decay=0.06)
    return tone + sn * 0.8


def drum_hat(d=0.05, open_hat=False):
    d = 0.18 if open_hat else d
    return highpass(noise(d), 7000) * env(d, 0.001, decay=0.06 if open_hat else 0.012)


def drum_tom(f, d=0.3):
    return sine(sweep(f, f * 0.6, d, 0.5), d) * env(d, 0.001, decay=0.1)


def render_track(bpm, bars, chords, melody, style):
    """Renders a seamless loop. chords: one chord (list of notes) per bar.
    melody: one string of 8 eighth-note slots per bar ('-' holds, '.' rests)."""
    beat = 60.0 / bpm
    eighth = beat / 2
    bar_len = beat * 4
    total = bars * bar_len
    tail = 2.0
    n = int((total + tail) * SR)
    lead = np.zeros(n)
    harm = np.zeros(n)
    bass = np.zeros(n)
    drums = np.zeros(n)

    def put(buf, sound, start_sec, gain=1.0):
        s = int(start_sec * SR)
        e = min(n, s + len(sound))
        buf[s:e] += sound[: e - s] * gain

    # Melody: parse slots into (note, start, length).
    for b, line in enumerate(melody):
        slots = line.split()
        assert len(slots) == 8, line
        i = 0
        while i < 8:
            tok = slots[i]
            if tok in "-.":
                i += 1
                continue
            length = 1
            while i + length < 8 and slots[i + length] == "-":
                length += 1
            f = note_freq(tok)
            dur = length * eighth
            start = b * bar_len + i * eighth
            t = t_axis(dur + 0.05)
            vib = 1 + 0.004 * np.sin(2 * np.pi * 5.5 * t) * np.clip(t / 0.25, 0, 1)
            if style == "day":
                tone = 0.6 * square(f * vib, dur + 0.05, 0.5) + 0.4 * triangle(f * 2 * vib, dur + 0.05) * 0.5
                tone = lowpass(tone, 3200) * env(dur + 0.05, 0.008, decay=max(dur, 0.2) * 1.2, release=0.04)
            else:
                tone = 0.55 * square(f * vib, dur + 0.05, 0.3) + 0.45 * saw(f * 1.003 * vib, dur + 0.05)
                tone = lowpass(tone, 2600) * env(dur + 0.05, 0.01, decay=max(dur, 0.2) * 1.5, release=0.05)
            put(lead, tone, start)
            i += length

    # Harmony: arpeggios (day) or pad + pulse (night).
    for b, chord in enumerate(chords):
        freqs = [note_freq(c) for c in chord]
        start = b * bar_len
        if style == "day":
            pattern = [0, 1, 2, 1, 0, 1, 2, 1]
            for i, p in enumerate(pattern):
                f = freqs[p % len(freqs)] * 2
                tone = lowpass(square(f, eighth * 0.9, 0.25), 2400) * env(eighth * 0.9, 0.003, decay=0.08)
                put(harm, tone, start + i * eighth, 0.5)
            # marimba-ish off-beat stabs
            for i in (1, 3, 5, 7):
                stab = sum(sine(f * 4, 0.15) for f in freqs) * env(0.15, 0.002, decay=0.04)
                put(harm, stab, start + i * eighth, 0.12)
        else:
            pad = sum(saw(f, bar_len + 0.1) + saw(f * 1.006, bar_len + 0.1) for f in freqs)
            pad = lowpass(pad, 900) * env(bar_len + 0.1, 0.15, release=0.2) * 0.25
            put(harm, pad, start)
            for i in range(16):
                f = freqs[(i * 2) % len(freqs)] * 2
                pl = lowpass(square(f, eighth * 0.4, 0.5), 1800) * env(eighth * 0.4, 0.002, decay=0.04)
                put(harm, pl, start + i * eighth / 2, 0.22)

        # Bass
        root = freqs[0] / 2
        while root > 130:
            root /= 2
        if style == "day":
            for i, (mult, len8) in enumerate([(1, 2), (2, 1), (1, 1), (1.5, 2), (2, 1), (1, 1)]):
                pass
            notes = [(0, root, 1.5), (3, root * 2, 0.5), (4, root * 1.5, 1.5), (7, root * 2, 0.5)]
            for slot, f, beats in notes:
                d = beats * beat
                tone = triangle(f, d) * env(d, 0.005, decay=d * 0.8, release=0.03)
                put(bass, tone, start + slot * eighth, 0.9)
        else:
            for i in range(8):
                f = root * (2 if i in (3, 7) else 1)
                d = eighth * 0.95
                tone = lowpass(saw(f, d) + 0.5 * square(f * 0.5, d), 700) * env(d, 0.003, decay=0.12, release=0.02)
                put(bass, tone, start + i * eighth, 0.75)

        # Drums
        if style == "day":
            for i in range(8):
                put(drums, drum_hat(), start + i * eighth, 0.18 if i % 2 else 0.28)
            put(drums, drum_kick(), start, 0.9)
            put(drums, drum_kick(), start + 2.5 * beat, 0.6)
            put(drums, drum_kick(), start + 2 * beat, 0.8)
            put(drums, drum_snare(), start + beat, 0.45)
            put(drums, drum_snare(), start + 3 * beat, 0.45)
        else:
            for i in range(16):
                put(drums, drum_hat(), start + i * eighth / 2, 0.1 if i % 2 else 0.2)
            for k in (0, 1.5, 2, 2.75):
                put(drums, drum_kick(), start + k * beat, 0.9)
            put(drums, drum_snare(), start + beat, 0.6)
            put(drums, drum_snare(), start + 3 * beat, 0.6)
            if b % 8 == 7:  # fill
                for j, f in enumerate([220, 180, 150, 120]):
                    put(drums, drum_tom(f), start + 3 * beat + j * eighth / 2, 0.6)
            if b % 4 == 0:
                put(drums, drum_hat(open_hat=True), start, 0.2)

    lead_fx = echo(lead, eighth * 1.5, 0.22, 3)[:n] if style == "night" else echo(lead, eighth * 3, 0.15, 2)[:n]
    out = lead_fx * (0.55 if style == "day" else 0.5) + harm * 0.6 + bass * 0.8 + drums * 0.7
    # Fold the tail back onto the start so the loop is seamless.
    L = int(total * SR)
    loop = out[:L].copy()
    loop[: n - L] += out[L:]
    return loop


DAY_CHORDS = [["F4", "A4", "C5"], ["E4", "G4", "C5"], ["D4", "F4", "A4"], ["Bb3", "D4", "F4"],
              ["F4", "A4", "C5"], ["C4", "E4", "G4"], ["Bb3", "D4", "F4"], ["C4", "E4", "G4"]] * 2
DAY_MELODY = [
    "C5 - A4 C5 F5 - E5 F5",
    "G5 - E5 - C5 - . .",
    "D5 - F5 - A5 - G5 F5",
    "F5 - D5 - Bb4 - C5 D5",
    "C5 - A4 C5 F5 - G5 A5",
    "G5 - E5 C5 G4 - C5 E5",
    "D5 - F5 - Bb5 - A5 G5",
    "E5 - - - G5 - - .",
    "A5 - G5 F5 C5 - F5 -",
    "G5 - E5 - G5 A5 G5 E5",
    "F5 - D5 - A4 - D5 F5",
    "Bb5 - A5 - G5 - F5 D5",
    "C5 - F5 - A5 - C6 -",
    "Bb5 - A5 - G5 - E5 C5",
    "D5 - E5 - F5 - G5 -",
    "E5 - D5 - C5 - - .",
]

NIGHT_CHORDS = [["A3", "C4", "E4"], ["A3", "C4", "E4"], ["F3", "A3", "C4"], ["G3", "B3", "D4"],
                ["A3", "C4", "E4"], ["A3", "C4", "E4"], ["D3", "F3", "A3"], ["E3", "G#3", "B3"],
                ["A3", "C4", "E4"], ["A3", "C4", "E4"], ["F3", "A3", "C4"], ["G3", "B3", "D4"],
                ["A3", "C4", "E4"], ["F3", "A3", "C4"], ["D3", "F3", "A3"], ["E3", "G#3", "B3"]]
NIGHT_MELODY = [
    "A4 - - C5 E5 - D5 C5",
    "B4 - C5 - A4 - - .",
    "F4 - A4 C5 F5 - E5 D5",
    "D5 - - - B4 - G4 -",
    "A4 - E5 - A5 - G5 E5",
    "F5 - E5 D5 C5 - B4 C5",
    "D5 - F5 - A5 - G5 F5",
    "E5 - - - G#5 - B5 -",
    "C6 - B5 A5 E5 - A5 -",
    "G5 - F5 - E5 - D5 C5",
    "C5 - F5 - A5 - G5 F5",
    "G5 - D5 - B4 - D5 G5",
    "E5 - A5 - C6 - B5 A5",
    "F5 - A5 - G5 - F5 E5",
    "D5 - F5 - E5 - D5 C5",
    "B4 - - - G#4 - E4 -",
]


def make_music():
    write(os.path.join(MUSIC, "day.wav"), render_track(112, 16, DAY_CHORDS, DAY_MELODY, "day"), 0.8)
    write(os.path.join(MUSIC, "night.wav"), render_track(132, 16, NIGHT_CHORDS, NIGHT_MELODY, "night"), 0.8)


if __name__ == "__main__":
    make_sfx()
    make_music()
