#!/usr/bin/env python3
"""Synthesizes every sound effect and music loop of Mushroom Wars.

    python3 tools/make_sounds.py                 everything (~1 min, needs numpy + scipy)
    python3 tools/make_sounds.py hit crit day    only these sounds / music tracks
    python3 tools/make_sounds.py --report        only measure the files on disk
    python3 tools/make_sounds.py --sheet DIR     also draw spectrogram PNGs (needs PIL)
    python3 tools/make_sounds.py --tour WAV [LOG]   levels of a recorded audio tour
                                                 (see tests/shots/b4_audio.gd)

Writes 22050 Hz mono 16-bit WAVs to assets/audio/sfx/ and assets/audio/music/.
Everything is generated from code (no samples), so the sounds are ours to ship.
Deterministic: every sound has its own random generator seeded from its name,
so editing one sound never changes another, and reruns are byte-identical.

Then it MEASURES every file (peak, loudness, NaNs, loop seams), prints a report
(exit code 1 if a check fails) and rewrites the TRIM table in
scripts/autoload/audio.gd (between the "make_sounds TRIM" markers) so every
sound plays at the loudness its category asks for (see `target` below).
Music files carry a RIFF 'smpl' loop chunk: Godot imports them as seamless
forward loops ("Detect From WAV").

Replace any file with a real recording of the same name whenever you like:
the Audio autoload only cares about the file name (see docs/ART_AND_ASSETS.md).
Layout: building blocks -> formant voice -> instruments -> SFX -> music -> checks.
"""
import functools
import os
import re
import struct
import sys
import zlib

import numpy as np
from scipy.signal import butter, fftconvolve, lfilter, resample_poly, sosfilt

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SFX_DIR = os.path.join(ROOT, "assets", "audio", "sfx")
MUSIC_DIR = os.path.join(ROOT, "assets", "audio", "music")
AUDIO_GD = os.path.join(ROOT, "scripts", "autoload", "audio.gd")
SR = 22050
TAU = 2 * np.pi
rng = np.random.default_rng(1234)


def reseed(name):
    """Every sound / track gets its own generator: edits never ripple."""
    global rng
    rng = np.random.default_rng(zlib.crc32(name.encode()))


# =============================================================================
# Building blocks
# =============================================================================

def N(sec):
    return max(1, int(round(sec * SR)))


def T(n):
    return np.arange(n) / SR


def t_axis(sec):
    return T(N(sec))


def track(v, n):
    """Scalar or array -> float array of length n."""
    a = np.asarray(v, dtype=float)
    if a.ndim == 0:
        return np.full(n, float(a))
    if len(a) >= n:
        return a[:n].astype(float)
    return np.concatenate([a, np.full(n - len(a), a[-1])])


def note_midi(name):
    """'A4', 'C#5', 'Bb3' -> MIDI number."""
    names = {"C": 0, "D": 2, "E": 4, "F": 5, "G": 7, "A": 9, "B": 11}
    semis = names[name[0]]
    rest = name[1:]
    if rest[0] == "#":
        semis += 1
        rest = rest[1:]
    elif rest[0] == "b":
        semis -= 1
        rest = rest[1:]
    return 12 * (int(rest) + 1) + semis


def mf(m):
    return 440.0 * 2 ** ((m - 69) / 12)


def note_freq(name):
    return mf(note_midi(name))


def phase01(freq, n, ph0=0.0):
    f = track(freq, n) / SR
    return (ph0 + np.cumsum(f) - f) % 1.0


def _blep(t, dt):
    """PolyBLEP residual (removes most aliasing from saw / square edges)."""
    out = np.zeros_like(t)
    m = t < dt
    x = t[m] / dt[m]
    out[m] = x + x - x * x - 1.0
    m = t > 1.0 - dt
    x = (t[m] - 1.0) / dt[m]
    out[m] = x * x + x + x + 1.0
    return out


def osc_sine(freq, sec, ph0=0.0):
    return np.sin(TAU * phase01(freq, N(sec), ph0))


def osc_saw(freq, sec, ph0=None):
    n = N(sec)
    f = track(freq, n)
    dt = np.clip(np.abs(f) / SR, 1e-7, 0.5)
    t = phase01(f, n, rng.random() if ph0 is None else ph0)
    return 2.0 * t - 1.0 - _blep(t, dt)


def osc_square(freq, sec, duty=0.5, ph0=None):
    n = N(sec)
    f = track(freq, n)
    dt = np.clip(np.abs(f) / SR, 1e-7, 0.5)
    t = phase01(f, n, rng.random() if ph0 is None else ph0)
    d = track(duty, n)
    return np.where(t < d, 1.0, -1.0) + _blep(t, dt) - _blep((t - d) % 1.0, dt)


def osc_tri(freq, sec, ph0=None):
    n = N(sec)
    t = phase01(freq, n, rng.random() if ph0 is None else ph0)
    return 4.0 * np.abs(t - 0.5) - 1.0


def white(sec):
    return rng.uniform(-1, 1, N(sec))


def pink(sec):
    w = rng.standard_normal(N(sec))
    b = [0.049922035, -0.095993537, 0.050612699, -0.004408786]
    a = [1, -2.494956002, 2.017265875, -0.522189400]
    p = lfilter(b, a, w)
    return p / (np.max(np.abs(p)) or 1)


def brown(sec):
    w = rng.standard_normal(N(sec))
    b = lfilter([1.0], [1.0, -0.995], w)
    b = highpass(b, 20)
    return b / (np.max(np.abs(b)) or 1)


# --- envelopes ------------------------------------------------------------------

def fade_out(x, sec):
    x = np.array(x, dtype=float)
    r = min(len(x), N(sec))
    x[-r:] *= np.linspace(1, 0, r)
    return x


def fade_in(x, sec):
    x = np.array(x, dtype=float)
    r = min(len(x), N(sec))
    x[:r] *= np.linspace(0, 1, r)
    return x


def perc(sec, attack=0.002, decay=0.1, release=0.01):
    """Linear attack, exponential decay, short fade at the end."""
    t = t_axis(sec)
    a = max(attack, 1.0 / SR)
    e = np.where(t < a, t / a, np.exp(-(t - a) / max(decay, 1e-4)))
    return fade_out(e, release)


def adsr(sec, a=0.005, d=0.1, s=0.7, r=0.05):
    t = t_axis(sec)
    e = np.where(t < a, t / max(a, 1e-4), s + (1 - s) * np.exp(-(t - a) / max(d, 1e-4)))
    return fade_out(e, r)


def note_env(dur, a=0.004, d=0.12, s=0.6, r=0.05):
    """ADS while the note is held (dur), then an exponential release.
    Returns (envelope, total_seconds)."""
    sec = dur + r * 4
    t = t_axis(sec)
    e = np.where(t < a, t / max(a, 1e-4), s + (1 - s) * np.exp(-(t - a) / max(d, 1e-4)))
    at_dur = s + (1 - s) * np.exp(-(dur - a) / max(d, 1e-4)) if dur > a else dur / max(a, 1e-4)
    rel = t > dur
    e[rel] = at_dur * np.exp(-(t[rel] - dur) / max(r, 1e-4))
    return fade_out(e, 0.004), sec


def lin_env(sec, *points):
    ts, vs = zip(*points)
    return np.interp(t_axis(sec), ts, vs)


def glide(f0, f1, sec, tau=None):
    """Frequency track: exponential approach (tau) or geometric sweep."""
    t = t_axis(sec)
    if tau:
        return f1 + (f0 - f1) * np.exp(-t / tau)
    return f0 * (f1 / f0) ** (t / max(sec, 1e-6))


def sweep(f0, f1, sec, curve=1.0):
    x = np.linspace(0, 1, N(sec)) ** curve
    return f0 + (f1 - f0) * x


# --- filters ----------------------------------------------------------------------

def _sos(kind, f, order):
    nyq = SR / 2
    if kind == "band":
        lo, hi = f
        return butter(order, [max(lo, 5.0) / nyq, min(hi, nyq * 0.98) / nyq], btype="band", output="sos")
    return butter(order, min(max(f, 5.0), nyq * 0.98) / nyq, btype=kind, output="sos")


def lowpass(x, fc, order=2):
    return sosfilt(_sos("low", fc, order), x)


def highpass(x, fc, order=2):
    return sosfilt(_sos("high", fc, order), x)


def bandpass(x, lo, hi, order=2):
    return sosfilt(_sos("band", (lo, hi), order), x)


def _biquad(kind, f, q):
    w = TAU * min(max(f, 10.0), SR * 0.47) / SR
    cw, sw = np.cos(w), np.sin(w)
    al = sw / (2 * q)
    if kind == "lp":
        b = [(1 - cw) / 2, 1 - cw, (1 - cw) / 2]
    elif kind == "hp":
        b = [(1 + cw) / 2, -(1 + cw), (1 + cw) / 2]
    else:  # band-pass, 0 dB peak
        b = [al, 0.0, -al]
    a = [1 + al, -2 * cw, 1 - al]
    return np.array(b) / a[0], np.array(a) / a[0]


def tvf(x, fc, q=0.707, kind="lp", block=64):
    """Time-varying biquad (cutoff/centre may be an array): filter sweeps."""
    x = np.asarray(x, dtype=float)
    n = len(x)
    fc = track(fc, n)
    y = np.empty(n)
    zi = np.zeros(2)
    for s in range(0, n, block):
        e = min(n, s + block)
        b, a = _biquad(kind, fc[(s + e) // 2], q)
        y[s:e], zi = lfilter(b, a, x[s:e], zi=zi)
    return y


def tv_reson(x, f, bw, block=64):
    """Klatt resonator (unity gain at DC) with moving centre / bandwidth."""
    n = len(x)
    f = track(f, n)
    bw = track(bw, n)
    y = np.empty(n)
    zi = np.zeros(2)
    for s in range(0, n, block):
        e = min(n, s + block)
        m = (s + e) // 2
        r = np.exp(-np.pi * bw[m] / SR)
        bb = 2 * r * np.cos(TAU * min(f[m], SR * 0.46) / SR)
        cc = -r * r
        y[s:e], zi = lfilter([1 - bb - cc], [1, -bb, -cc], x[s:e], zi=zi)
    return y


def drive(x, amount=2.0):
    return np.tanh(amount * x) / np.tanh(amount)


def drive_os(x, amount=2.0, factor=4):
    """drive() at 4x the sample rate: distorted tones without aliasing fizz."""
    x = np.asarray(x, dtype=float)
    y = np.tanh(amount * resample_poly(x, factor, 1)) / np.tanh(amount)
    return resample_poly(y, 1, factor)[: len(x)]


def crush(x, hold=3):
    idx = (np.arange(len(x)) // hold) * hold
    return np.asarray(x)[idx]


def norm(x, peak=1.0):
    m = np.max(np.abs(x)) or 1.0
    return np.asarray(x) / m * peak


# --- mixing -----------------------------------------------------------------------

def mix(*parts):
    n = max(len(p) for p in parts)
    out = np.zeros(n)
    for p in parts:
        out[: len(p)] += p
    return out


def at(sound, offset_sec, total=None):
    out = np.concatenate([np.zeros(N(offset_sec) if offset_sec > 0 else 0), sound])
    if total:
        out = np.pad(out, (0, max(0, N(total) - len(out))))
    return out


def cat(*parts):
    return np.concatenate(parts)


# --- space ------------------------------------------------------------------------

@functools.lru_cache(maxsize=None)
def make_ir(sec=1.4, rt60=1.0, damp=3500.0, pre=0.012, seed=7):
    """Synthetic room impulse response (decaying noise, highs die first)."""
    r = np.random.default_rng(seed)
    n = N(sec)
    t = T(n)
    w = r.standard_normal(n)
    dec = 10 ** (-3 * t / rt60)
    ir = lowpass(w, damp) * dec + highpass(w, damp) * dec ** 2.5
    ir[: N(pre)] = 0
    for k in range(6):  # early reflections
        i = N(pre + 0.004 + r.uniform(0, 0.035))
        if i < n:
            ir[i] += r.uniform(-1.5, 1.5)
    return ir / np.sqrt(np.sum(ir ** 2))


def reverb(x, wet=0.2, rt60=1.0, damp=3500.0, sec=None):
    ir = make_ir(sec or rt60 * 1.4, rt60, damp)
    y = fftconvolve(x, ir)
    out = np.zeros(len(y))
    out[: len(x)] += x
    return out + wet * y


def echo(x, delay=0.12, feedback=0.35, taps=4, lp=None):
    d = N(delay)
    out = np.concatenate([x, np.zeros(d * taps)])
    src = np.asarray(x, dtype=float)
    for i in range(1, taps + 1):
        if lp:
            src = lowpass(src, lp, 1)
        out[d * i: d * i + len(x)] += src * feedback ** i
    return out


def pluck(freq, sec, damping=0.996):
    """Karplus-Strong plucked string."""
    n = N(sec)
    period = max(2, int(SR / freq))
    buf = rng.uniform(-1, 1, period)
    out = np.zeros(n)
    for i in range(n):
        out[i] = buf[i % period]
        buf[i % period] = damping * 0.5 * (buf[i % period] + buf[(i + 1) % period])
    return out


# --- legacy helpers (the v0.1-v0.5 sounds still use these names) ---------------

def sine(freq, sec):
    return osc_sine(freq, sec)


def square(freq, sec, duty=0.5):
    return osc_square(freq, sec, duty)


def triangle(freq, sec):
    return osc_tri(freq, sec)


def saw(freq, sec):
    return osc_saw(freq, sec)


def noise(sec):
    return white(sec)


def env(sec, attack=0.005, decay=None, sustain=1.0, release=0.05, power=1.0):
    n = N(sec)
    t = T(n)
    e = np.ones(n)
    a = max(1, N(attack))
    e[:a] = np.linspace(0, 1, a)
    if decay is not None:
        e[a:] = np.exp(-(t[a:] - attack) / max(decay, 1e-4))
    else:
        e[a:] = sustain
    r = min(n, max(1, N(release)))
    e[-r:] *= np.linspace(1, 0, r)
    return e ** power


# =============================================================================
# Formant voice (vocal riffs, growls, roars, crowds)
# =============================================================================

# F1..F4 (Hz) and bandwidths, adult male; `scale` shrinks/grows the "throat".
FORMANTS = {
    "a": ((730, 1090, 2440, 3400), (90, 100, 140, 200)),
    "o": ((500, 840, 2600, 3300), (80, 90, 120, 180)),
    "u": ((330, 780, 2300, 3200), (70, 90, 120, 180)),
    "uh": ((640, 1190, 2390, 3300), (90, 100, 140, 200)),
    "e": ((530, 1840, 2480, 3400), (70, 100, 140, 200)),
    "i": ((280, 2250, 2900, 3500), (60, 100, 140, 200)),
    "ae": ((660, 1720, 2410, 3400), (90, 110, 140, 200)),
    "l": ((380, 1050, 2650, 3300), (110, 160, 220, 260)),
    "r": ((430, 1200, 1600, 3100), (90, 110, 130, 190)),
    "m": ((280, 1100, 2200, 3200), (110, 220, 260, 300)),
    "w": ((310, 640, 2250, 3200), (80, 100, 130, 190)),
    "h": ((700, 1200, 2500, 3400), (220, 250, 300, 350)),
}


def _smooth(x, sec):
    k = max(1, N(sec))
    if k < 3:
        return x
    ker = np.hanning(k + 2)[1:-1]
    ker /= ker.sum()
    pad = k // 2 + 1
    return np.convolve(np.pad(x, pad, mode="edge"), ker, mode="same")[pad: pad + len(x)]


def voice(segs, f0, scale=1.0, breath=0.03, growl=0.0, tilt=900.0, coart=0.035, rough_hz=32.0):
    """Source-filter singer. segs: [(phoneme, seconds, voiced_amp, noise_amp)].
    f0: Hz (scalar or per-sample track). growl adds a subharmonic and rough AM."""
    n = sum(N(s[1]) for s in segs)
    out_len = len(f0) if np.ndim(f0) > 0 else n
    fr = [[] for _ in range(4)]
    bw = [[] for _ in range(4)]
    va, na = [], []
    for ph, sec, v, h in segs:
        k = N(sec)
        ff, bb = FORMANTS[ph]
        for i in range(4):
            fr[i].append(np.full(k, ff[i]))
            bw[i].append(np.full(k, bb[i]))
        va.append(np.full(k, v))
        na.append(np.full(k, h))
    fr = [_smooth(np.concatenate(f), coart) * scale for f in fr]
    bw = [_smooth(np.concatenate(b), coart) * (0.8 + 0.2 * scale) for b in bw]
    va = _smooth(np.concatenate(va), 0.014)
    na = _smooth(np.concatenate(na), 0.008)
    f0 = track(f0, n)
    sec = n / SR
    src = osc_saw(f0, sec)[:n]
    src = lowpass(src, tilt, 1)
    if growl > 0:
        sub = osc_saw(f0 / 2, sec)[:n] * 0.7
        rough = lowpass(rng.standard_normal(n), rough_hz, 2)
        rough = rough / (np.max(np.abs(rough)) or 1)
        src = (src + growl * lowpass(sub, tilt, 1)) * (1 + growl * 0.9 * rough)
    hiss = rng.uniform(-1, 1, n)
    exc = src * va + hiss * (na + breath * va)
    out = exc
    for i in range(4):
        out = tv_reson(out, fr[i], bw[i])
    out = highpass(out, 60)
    out = np.pad(out, (0, max(0, out_len - n)))[:out_len]
    return out / (np.max(np.abs(out)) or 1)


def sung(notes, f_tau=0.022, vib_rate=5.6, vib_depth=0.018, vib_delay=0.16, hz=False):
    """Pitch track from [(midi, seconds)] (or Hz with hz=True), with scoops and late vibrato."""
    parts, vib = [], []
    for m, sec in notes:
        f = m if hz else mf(m)
        k = N(sec)
        parts.append(np.full(k, f))
        tt = T(k)
        vib.append(np.clip((tt - vib_delay) / 0.15, 0, 1))
    f = np.concatenate(parts)
    f = lfilter([1 - np.exp(-1 / (f_tau * SR))], [1, -np.exp(-1 / (f_tau * SR))], f, zi=[f[0] * np.exp(-1 / (f_tau * SR))])[0]
    v = np.concatenate(vib)
    t = T(len(f))
    return f * (1 + vib_depth * v * np.sin(TAU * vib_rate * t))


# =============================================================================
# Instruments (shared by SFX and music)
# =============================================================================

def thump(f0=150.0, f1=45.0, sec=0.3, drop=0.03, decay=0.12, amount=1.5):
    """Kick-like sine with a fast pitch drop: the low-end of every impact."""
    t = t_axis(sec)
    f = f1 + (f0 - f1) * np.exp(-t / drop)
    x = np.sin(TAU * np.cumsum(f) / SR) * perc(sec, 0.001, decay, 0.02)
    return drive(x, amount)


def tick(sec=0.004, hp=2500.0):
    return highpass(white(sec + 0.01), hp)[: N(sec + 0.01)] * perc(sec + 0.01, 0.0005, sec / 2.5, 0.002)


def noise_hit(sec, lo, hi, decay, attack=0.001):
    return bandpass(white(sec), lo, hi) * perc(sec, attack, decay, 0.01)


def whoosh(sec, f_from, f_to, q=1.6, attack=0.4, power=1.0):
    """Band-passed noise with a moving centre and a swell-then-fade envelope."""
    t = t_axis(sec)
    fc = f_from * (f_to / f_from) ** (t / sec)
    x = tvf(pink(sec) * 0.6 + white(sec) * 0.4, fc, q, "bp")
    pk = attack * sec
    e = np.where(t < pk, (t / pk) ** 1.5, np.exp(-(t - pk) / (0.35 * (sec - pk) + 1e-4)))
    return fade_out(x * e ** power, 0.01)


def bell(f, sec, decay=None, partials=((1, 1.0), (2.0, 0.35), (3.0, 0.12), (4.2, 0.08))):
    decay = decay or sec / 3.5
    t = t_axis(sec)
    x = sum(a * np.sin(TAU * f * r * t) * np.exp(-t / (decay / (1 + 0.5 * i)))
            for i, (r, a) in enumerate(partials) if f * r < SR * 0.45)
    return fade_out(x * perc(sec, 0.001, 1e9, 0.01), 0.01)


def glock(f, sec=0.8):
    return bell(f, sec, sec / 3.0, ((1, 1.0), (2.76, 0.35), (5.4, 0.12), (8.93, 0.05)))


def chip(f, sec, duty=0.25, decay=0.08, lp=6000):
    return lowpass(osc_square(f, sec, duty), lp) * perc(sec, 0.001, decay, 0.01)


def fm(f, sec, ratio=1.0, index=2.0, itau=0.2, atau=0.5, attack=0.002, release=0.02):
    t = t_axis(sec)
    I = index * np.exp(-t / itau)
    return np.sin(TAU * f * t + I * np.sin(TAU * f * ratio * t)) * perc(sec, attack, atau, release)


def brass(f, sec, bright=1.0, vib=0.006, attack=0.035, release=0.08):
    """Saw stack whose filter opens with the loudness (brassy 'blat')."""
    t = t_axis(sec)
    fv = f * (1 + vib * np.sin(TAU * 5.4 * t) * np.clip((t - 0.12) / 0.2, 0, 1))
    x = osc_saw(fv, sec) + 0.8 * osc_saw(fv * 1.0045, sec) + 0.5 * osc_square(fv * 0.997, sec, 0.35)
    e = adsr(sec, attack, 0.18, 0.78, release)
    fc = 250 + bright * 3800 * e ** 1.6 + 0.8 * f
    return tvf(x, fc, 0.9) * e


def supersaw(freqs, sec, cutoff=2200.0, attack=0.15, release=0.3, detune=0.008):
    x = np.zeros(N(sec))
    for f in freqs:
        for d in (-detune, -detune / 3, detune / 3, detune):
            x += osc_saw(f * (1 + d), sec)
    return lowpass(x, cutoff) * adsr(sec, attack, 0.5, 0.85, release) / (len(freqs) * 2.5)


def choir(freqs, sec, vowel="a", attack=0.25, release=0.35, scale=1.05, voices=2):
    x = np.zeros(N(sec))
    for f in freqs:
        for v in range(voices):
            d = 1 + rng.uniform(-0.006, 0.006)
            t = t_axis(sec)
            ft = f * d * (1 + 0.012 * np.sin(TAU * (4.8 + v * 0.7) * t + rng.uniform(0, 6)))
            x += voice([(vowel, sec, 1.0, 0.0)], ft, scale=scale * rng.uniform(0.97, 1.03), breath=0.08)[: len(x)]
    return x / (np.max(np.abs(x)) or 1) * adsr(sec, attack, 0.6, 0.9, release)


def crash(sec=1.8, bright=1.0):
    n = N(sec)
    t = T(n)
    metal = sum(osc_square(f, sec, 0.5) for f in (432.1, 579.8, 761.4, 1003.7, 1393.5, 1720.2))
    x = highpass(white(sec) * 0.8 + metal * 0.12, 3200 / bright) * np.exp(-t / (0.45 * sec))
    x += highpass(white(sec), 6000) * np.exp(-t / 0.05) * 0.6
    return fade_out(x * perc(sec, 0.001, 1e9, 0.05), 0.08)


def tom(f, sec=0.4, decay=0.14):
    t = t_axis(sec)
    fr = f * (0.62 + 0.38 * np.exp(-t / 0.05))
    x = np.sin(TAU * np.cumsum(fr) / SR) * perc(sec, 0.001, decay, 0.02)
    return x + lowpass(white(sec), 3000) * perc(sec, 0.001, 0.012, 0.01) * 0.4


def timpani(f, sec=1.4):
    t = t_axis(sec)
    x = (np.sin(TAU * f * t) + 0.5 * np.sin(TAU * f * 1.504 * t) * np.exp(-t / 0.25)
         + 0.3 * np.sin(TAU * f * 1.742 * t) * np.exp(-t / 0.15)) * perc(sec, 0.004, 0.45, 0.05)
    return x + lowpass(white(sec), 900) * perc(sec, 0.001, 0.03, 0.01) * 0.6


def snare_drum(sec=0.3, tone=0.6, snap=1.0, f=190.0):
    t = t_axis(sec)
    fr = f * (1 + 0.25 * np.exp(-t / 0.01))
    body = (np.sin(TAU * np.cumsum(fr) / SR) + 0.5 * np.sin(TAU * np.cumsum(fr * 1.78) / SR)) * perc(sec, 0.001, 0.05, 0.02)
    sn = bandpass(white(sec), 1400, 9500) * perc(sec, 0.001, 0.085, 0.03)
    return drive(body * tone + sn * snap, 1.4)


def clap(sec=0.32):
    x = np.zeros(N(sec))
    for k, o in enumerate((0.0, 0.010, 0.021)):
        b = bandpass(white(0.03), 900, 4000) * perc(0.03, 0.0005, 0.006, 0.003)
        x[N(o): N(o) + len(b)] += b[: len(x) - N(o)]
    tail = bandpass(white(sec), 900, 3500) * perc(sec, 0.001, 0.07, 0.03)
    return x + at(tail, 0.028)[: len(x)] * 0.8


def hat(open_=False, sec=None):
    sec = sec or (0.4 if open_ else 0.08)
    metal = sum(osc_square(f * 2, sec, 0.5) for f in (205.3, 304.4, 369.6, 522.7, 540.0, 800.0))
    x = bandpass(metal * 0.5 + white(sec) * 0.7, 6200, 10500, 2)
    return x * perc(sec, 0.0008, 0.16 if open_ else 0.022, 0.01)


def shaker(sec=0.09):
    return bandpass(white(sec), 4500, 9500) * perc(sec, 0.012, 0.025, 0.01)


def riser(sec, f_from=400.0, f_to=6000.0):
    t = t_axis(sec)
    fc = f_from * (f_to / f_from) ** (t / sec)
    x = tvf(white(sec), fc, 2.0, "bp") * (t / sec) ** 2
    return x


# =============================================================================
# SFX
# =============================================================================
# Each sound has a loudness `target` (dB, our K-weighted 150 ms peak loudness
# after the TRIM is applied). Rough scale: -12 huge moments, -15 impacts,
# -18 pickups/UI moments, -22 small ticks, -27 hover-level blips.

SOUNDS = {}


def sound(name, target, variants=1):
    def deco(fn):
        SOUNDS[name] = (fn, target, variants)
        return fn
    return deco


# --- legacy farm / world sounds (v0.1-v0.5, same recipes) ------------------------

@sound("swing", -19.5)
def s_swing(v):
    d = 0.24
    w = whoosh(d, 500, 2600, 1.3, 0.35)
    tone = osc_sine(glide(240, 110, d), d) * perc(d, 0.02, 0.05) * 0.25
    return mix(w, tone)


@sound("plant", -17.5)
def s_plant(v):
    d = 0.16
    pop = sine(sweep(380, 900, d, 0.4), d) * env(d, 0.002, decay=0.04)
    dirt = lowpass(noise(0.08), 900) * env(0.08, 0.002, decay=0.02) * 0.6
    return mix(pop * 0.7, dirt)


@sound("water", -18.5)
def s_water(v):
    parts = [lowpass(noise(0.35), 2500) * env(0.35, 0.03, decay=0.12) * 0.35]
    for i in range(7):
        f = rng.uniform(700, 1500)
        b = sine(sweep(f, f * 1.6, 0.05), 0.05) * env(0.05, 0.002, decay=0.015) * 0.5
        parts.append(at(b, 0.03 + i * 0.04))
    return mix(*parts)


@sound("harvest", -16.5)
def s_harvest(v):
    parts = []
    for i, n in enumerate(["C6", "E6", "G6", "C7"]):
        parts.append(at(triangle(note_freq(n), 0.18) * env(0.18, 0.002, decay=0.06) * 0.6, i * 0.045))
    return mix(*parts)


@sound("chop", -16.0)
def s_chop(v):
    d = 0.14
    knock = sine(sweep(260, 170, d), d) * env(d, 0.001, decay=0.035)
    crack = bandpass(noise(0.03), 1200, 3200) * env(0.03, 0.001, decay=0.008)
    return mix(knock, crack * 0.9, at(thump(120, 60, 0.15, 0.02, 0.04), 0) * 0.5)


@sound("tree_fall", -15.0)
def s_tree_fall(v):
    d = 0.6
    creak = lowpass(saw(sweep(95, 70, d) + 6 * np.sin(2 * np.pi * 9 * t_axis(d)), d), 900) * env(d, 0.05, release=0.1) * 0.35
    crash_ = lowpass(noise(0.5), 1800) * env(0.5, 0.004, decay=0.15)
    th = sine(sweep(110, 40, 0.4, 0.5), 0.4) * env(0.4, 0.002, decay=0.12)
    return mix(creak, at(crash_, 0.45), at(th, 0.45))


@sound("build", -16.0)
def s_build(v):
    knocks = [at(mix(sine(sweep(f, f * 0.7, 0.1), 0.1) * env(0.1, 0.001, decay=0.025),
                     bandpass(noise(0.02), 1500, 4000) * env(0.02, 0.001, decay=0.006) * 0.7), i * 0.13)
              for i, f in enumerate([420, 380, 460])]
    sparkle = at(mix(*[at(sine(note_freq(n), 0.25) * env(0.25, 0.002, decay=0.07) * 0.3, j * 0.05)
                       for j, n in enumerate(["G6", "B6", "D7"])]), 0.42)
    return mix(*knocks, sparkle)


def _bell3(f, d):
    return (sine(f, d) + 0.5 * sine(f * 2.01, d) + 0.25 * sine(f * 3.02, d)) * env(d, 0.001, decay=d / 3)


@sound("buy", -14.5)
def s_buy(v):
    shimmer = highpass(noise(0.25), 5000) * env(0.25, 0.01, decay=0.08) * 0.25
    return mix(at(lowpass(noise(0.05), 3000) * env(0.05, 0.001, decay=0.01), 0), at(_bell3(1568, 0.5) * 0.5, 0.04),
               at(_bell3(2093, 0.6) * 0.5, 0.12), at(shimmer, 0.1))


@sound("goal", -14.0)
def s_goal(v):
    parts = []
    for i, n in enumerate(["G5", "B5", "D6"]):
        parts.append(at(lowpass(square(note_freq(n), 0.12, 0.25), 4000) * env(0.12, 0.002, release=0.02) * 0.5, i * 0.09))
    chord = mix(*[lowpass(square(note_freq(n), 0.5, 0.25), 3500) * env(0.5, 0.004, decay=0.2) * 0.35 for n in ["G5", "D6", "G6"]])
    return mix(*parts, at(chord, 0.27))


@sound("sweep", -13.0)
def s_sweep(v):
    parts = []
    for i, n in enumerate(["C5", "E5", "G5", "C6", "E6", "G6"]):
        parts.append(at(lowpass(square(note_freq(n), 0.1, 0.25), 4500) * env(0.1, 0.002, release=0.02) * 0.45, i * 0.07))
    chord = mix(*[lowpass(square(note_freq(n), 0.9, 0.3), 3500) * env(0.9, 0.004, decay=0.35) * 0.3 for n in ["C5", "G5", "C6", "E6"]])
    return echo(mix(*parts, at(chord, 0.42)), 0.11, 0.25, 3)


@sound("star", -15.0)
def s_star(v):
    d = 0.6
    return echo((sine(1760, d) + 0.5 * sine(2640, d) + 0.2 * sine(3520, d)) * env(d, 0.002, decay=0.12), 0.09, 0.3, 3)


def _gong(d):
    t = t_axis(d)
    g = sum(a * np.sin(2 * np.pi * f * t) for f, a in [(55, 1.0), (82.4, 0.6), (131, 0.35), (207, 0.25), (311, 0.15)])
    return g * env(d, 0.02, decay=0.9)


@sound("night", -12.5)
def s_night(v):
    d = 2.6
    hitn = lowpass(noise(0.3), 1200) * env(0.3, 0.002, decay=0.08) * 0.6
    return mix(_gong(d), hitn)


@sound("blood_moon", -10.5)
def s_blood_moon(v):
    d = 2.8
    t = t_axis(d)
    horn = saw(55 + 1.5 * np.sin(2 * np.pi * 5 * t), d) + 0.7 * saw(55 * 1.5, d) + 0.5 * saw(110.5, d)
    horn_f = tvf(horn, np.linspace(200, 1400, len(horn)), 0.9)
    return mix(horn_f * env(d, 0.6, release=0.8) * 0.8, _gong(2.6) * 0.6)


@sound("day", -15.0)
def s_day(v):
    parts = []
    for i, n in enumerate(["C5", "E5", "G5", "C6", "E6"]):
        parts.append(at(_bell3(note_freq(n), 0.9) * 0.4, i * 0.09))
    return echo(mix(*parts), 0.15, 0.25, 3)


@sound("house_hit", -14.5)
def s_house_hit(v):
    d = 0.3
    return mix(sine(sweep(120, 55, d, 0.5), d) * env(d, 0.002, decay=0.08),
               lowpass(noise(0.15), 1400) * env(0.15, 0.002, decay=0.04) * 0.7,
               bandpass(noise(0.03), 1500, 3500) * env(0.03, 0.001, decay=0.01) * 0.5,
               crush(noise_hit(0.08, 300, 2000, 0.02), 4) * 0.3)


@sound("arrow", -17.0)
def s_arrow(v):
    tw = pluck(196, 0.3, 0.99) * env(0.3, 0.001, decay=0.1)
    fly = bandpass(noise(0.2), 2000, 6000) * env(0.2, 0.02, decay=0.05) * 0.3
    return mix(tw, at(fly, 0.03))


@sound("golden", -13.5)
def s_golden(v):
    parts = []
    for i, n in enumerate(["C6", "D6", "E6", "G6", "A6", "C7", "D7", "E7"]):
        parts.append(at(sine(note_freq(n), 0.3) * env(0.3, 0.002, decay=0.08) * 0.45, i * 0.05))
    shimmer = highpass(noise(0.8), 6000) * env(0.8, 0.05, decay=0.25) * 0.2
    return echo(mix(*parts, shimmer), 0.1, 0.3, 3)


@sound("door", -18.5)
def s_door(v):
    d = 0.35
    t = t_axis(d)
    creak = bandpass(saw(180 + 40 * np.sin(2 * np.pi * 3 * t), d), 300, 1800) * env(d, 0.03, release=0.08) * 0.35
    return mix(creak, at(sine(sweep(200, 140, 0.1), 0.1) * env(0.1, 0.001, decay=0.03), 0.25))


@sound("combo", -20.0)
def s_combo(v):
    return mix(sine(sweep(880, 1320, 0.09), 0.09) * env(0.09, 0.001, decay=0.03),
               sine(1760, 0.12) * env(0.12, 0.001, decay=0.04) * 0.3,
               chip(1320, 0.1, 0.125, 0.03) * 0.15)


@sound("respawn", -15.0)
def s_respawn(v):
    parts = [at(triangle(note_freq(n), 0.25) * env(0.25, 0.01, decay=0.1) * 0.5, i * 0.06)
             for i, n in enumerate(["G4", "C5", "E5", "G5"])]
    return mix(*parts, at(glock(note_freq("C7"), 0.5) * 0.2, 0.22))


# --- combat ------------------------------------------------------------------------

def _impact(v=0, weight=1.0):
    """The shared punch: sub thump + meaty body + crunch + transient."""
    f0 = (150, 128, 168)[v % 3] * (1.0 / weight ** 0.3)
    sub = thump(f0, 46, 0.3, 0.022, 0.09 * weight, 1.8)
    body = drive(noise_hit(0.12, 180, 1800, 0.032 * weight), 3.0) * 0.75
    crunch = crush(noise_hit(0.05, 1500, 7000, 0.010 + 0.004 * v), 2 + v) * 0.5
    slap = lowpass(osc_square(glide(230 + 25 * v, 140, 0.06, 0.02), 0.06, 0.4), 2200) * perc(0.06, 0.001, 0.02) * 0.3
    return mix(sub, body, at(crunch, 0.002 * v), tick(0.003, 3000) * 0.7, slap)


@sound("hit", -14.0, variants=3)
def s_hit(v):
    return drive(_impact(v), 1.6)


@sound("crit", -12.5)
def s_crit(v):
    base = _impact(1, 1.6)
    crack = mix(*[at(noise_hit(0.012, 2000, 6000, 0.003) * g, o) for o, g in ((0, 1.0), (0.009, 0.8), (0.021, 0.6))])
    ring = mix(bell(1568, 0.55, 0.16, ((1, 1.0), (1.51, 0.6), (2.02, 0.3))), bell(2349, 0.45, 0.1)) * 0.28
    shing = highpass(white(0.25), 5000) * perc(0.25, 0.002, 0.07) * 0.35
    whomp = lowpass(osc_saw(glide(110, 52, 0.3), 0.3), 600) * perc(0.3, 0.004, 0.1) * 0.5
    return reverb(drive(mix(base * 1.1, crack * 0.7, whomp, ring, shing), 1.8), 0.12, 0.5)


@sound("hurt", -13.0)
def s_hurt(v):
    d = 0.3
    th = thump(140, 50, d, 0.03, 0.08)
    f0 = sung([(270, 0.06), (210, 0.14)], 0.03, vib_depth=0.0, hz=True)
    oof = voice([("u", 0.08, 1.0, 0.1), ("uh", 0.12, 0.8, 0.05)], f0, scale=1.18, breath=0.1)
    oof *= perc(len(oof) / SR, 0.006, 0.09)
    return mix(th, at(oof * 0.55, 0.015), noise_hit(0.05, 300, 2500, 0.015) * 0.4)


@sound("dodge", -17.0)
def s_dodge(v):
    d = 0.22
    return mix(whoosh(d, 700, 3600, 1.4, 0.3), osc_sine(glide(500, 1300, d), d) * perc(d, 0.01, 0.05) * 0.12)


@sound("splat", -14.5)
def s_splat(v):
    d = 0.55
    th = thump(120, 50, 0.3, 0.025, 0.07, 1.4)
    t = t_axis(0.2)
    squelch = tvf(white(0.2), 1900 * (250 / 1900) ** (t / 0.12).clip(0, 1), 5.0, "bp") * perc(0.2, 0.002, 0.06) * 2.2
    slap = lowpass(white(0.05), 2500) * perc(0.05, 0.001, 0.012)
    drops = []
    for i in range(7):
        f = rng.uniform(450, 900)
        dd = 0.04
        b = osc_sine(glide(f, f * 2.4, dd), dd) * perc(dd, 0.001, 0.012) * (0.55 - 0.06 * i)
        drops.append(at(b, 0.04 + i * 0.035 + rng.uniform(0, 0.03)))
    return mix(th, drive(squelch, 2.0) * 0.7, slap * 0.6, *drops)


def _slide_whistle(f0, f1, sec, curve=1.5):
    t = t_axis(sec)
    f = f0 + (f1 - f0) * (t / sec) ** curve
    f *= 1 + 0.012 * np.sin(TAU * 7 * t)
    x = osc_sine(f, sec) + 0.08 * osc_sine(f * 2, sec) + 0.05 * bandpass(white(sec), 1500, 5000)
    return x * adsr(sec, 0.015, 0.3, 0.8, 0.06)


@sound("ko", -12.5)
def s_ko(v):
    hitp = drive(_impact(2, 1.4), 1.6)
    launch = whoosh(0.5, 500, 3800, 1.3, 0.25) * 0.8
    whistle = _slide_whistle(600, 1900, 0.45) * 0.32
    return mix(hitp, at(launch, 0.02), at(whistle, 0.04), at(_boing(0.45) * 0.3, 0.05))


def _boing(sec=0.6, f=150.0):
    """Jaw-harp spring: buzzy source through a wobbling resonance."""
    t = t_axis(sec)
    src = osc_saw(f * (1 + 0.04 * np.exp(-t / 0.2)), sec) + 0.5 * osc_square(f * 2.002, sec, 0.3)
    wob = np.exp(-t / 0.28)
    fc = (520 + 1400 * (1 - np.exp(-t / 0.05))) * (1 + 0.38 * wob * np.sin(TAU * 13.0 * t))
    x = tvf(src, fc, 7.0, "bp")
    return x * perc(sec, 0.002, 0.22, 0.04)


@sound("boing", -15.0)
def s_boing(v):
    return mix(_boing(0.6), thump(180, 80, 0.12, 0.01, 0.03) * 0.4)


@sound("poof", -17.0)
def s_poof(v):
    d = 0.45
    puff = lowpass(pink(d), 1300) * perc(d, 0.01, 0.11, 0.05)
    pff = bandpass(white(0.2), 700, 3200) * perc(0.2, 0.004, 0.05) * 0.5
    pop = osc_sine(glide(320, 140, 0.08), 0.08) * perc(0.08, 0.001, 0.02) * 0.6
    return reverb(mix(puff, pff, pop), 0.15, 0.4)


@sound("player_down", -13.0)
def s_player_down(v):
    bonk = mix(bell(880, 0.25, 0.05, ((1, 1.0), (2.4, 0.4))), thump(200, 70, 0.2, 0.02, 0.05) * 0.8,
               tick(0.004, 2000) * 0.6)
    fall = _slide_whistle(1500, 260, 0.65, 0.7) * 0.4
    tweets = mix(*[at(osc_sine(glide(2600 + 200 * i, 3400 + 150 * i, 0.07, 0.02), 0.07) * perc(0.07, 0.003, 0.025) * 0.18,
                      0.78 + 0.1 * i) for i in range(3)])
    return mix(bonk, at(fall, 0.08), tweets)


# --- coins & score -------------------------------------------------------------------

@sound("coin", -15.5)
def s_coin(v):
    a = osc_square(988, 0.07, 0.5) * env(0.07, 0.001, release=0.005)
    b = osc_square(1319, 0.32, 0.5) * env(0.32, 0.001, decay=0.1)
    return mix(lowpass(np.concatenate([a, b]), 5000) * 0.7, at(glock(2637, 0.3) * 0.12, 0.07))


@sound("coin_tick", -21.0)
def s_coin_tick(v):
    d = 0.07
    return mix(bell(2637, d, 0.018, ((1, 1.0), (1.5, 0.5), (2.7, 0.2))), tick(0.002, 5000) * 0.3,
               chip(2637, 0.03, 0.5, 0.01, 8000) * 0.15)


@sound("coin_shower", -16.0)
def s_coin_shower(v):
    scale = ["C6", "D6", "E6", "G6", "A6", "C7", "D7", "E7", "G7", "A7", "C8"]
    parts = []
    for i, n in enumerate(scale):
        f = note_freq(n)
        o = 0.034 * i + rng.uniform(-0.004, 0.004)
        tk = mix(chip(f * 0.5, 0.05, 0.5, 0.015, 7000) * 0.5, bell(f, 0.09, 0.025, ((1, 1.0), (2.0, 0.2))) * 0.8)
        parts.append(at(tk * (0.6 + 0.4 * i / len(scale)), o))
    shimmer = highpass(white(0.6), 6500) * perc(0.6, 0.05, 0.15) * 0.15
    ding = at(mix(bell(note_freq("E7"), 0.5, 0.12), bell(note_freq("B7"), 0.4, 0.08) * 0.4) * 0.7, 0.36)
    return echo(mix(*parts, shimmer, ding), 0.075, 0.2, 2)


@sound("score_pop", -22.0)
def s_score_pop(v):
    d = 0.08
    pop = osc_sine(glide(650, 1500, d, 0.012), d) * perc(d, 0.001, 0.02)
    return mix(pop, tick(0.002, 4000) * 0.25, bell(3000, 0.05, 0.01) * 0.12)


@sound("multi_up", -17.0)
def s_multi_up(v):
    a = chip(note_freq("E6"), 0.07, 0.125, 0.04)
    b = chip(note_freq("B6"), 0.16, 0.125, 0.06)
    return echo(mix(a, at(b, 0.055), at(glock(note_freq("E7"), 0.3) * 0.25, 0.055)), 0.08, 0.25, 2)


@sound("multi_lost", -18.0)
def s_multi_lost(v):
    d = 0.32
    x = lowpass(osc_square(glide(780, 260, d), d, 0.4), 2200) * adsr(d, 0.005, 0.15, 0.6, 0.05)
    return mix(x, at(chip(196, 0.12, 0.5, 0.06, 1800) * 0.4, 0.2))


# --- level up, perks, medals -------------------------------------------------------

def _fanfare_chord(notes, sec, bright=1.0):
    return mix(*[brass(note_freq(n), sec, bright) for n in notes]) / len(notes) ** 0.6


@sound("level_up", -10.5)
def s_level_up(v):
    run = ["C5", "E5", "G5", "C6", "E6", "G6"]
    parts = [at(mix(brass(note_freq(n), 0.12, 1.3, 0, 0.004, 0.03) * 0.5, chip(note_freq(n), 0.1, 0.25, 0.05) * 0.3), i * 0.05)
             for i, n in enumerate(run)]
    hit_t = 0.32
    chord = _fanfare_chord(["C5", "E5", "G5", "C6"], 1.05, 1.2)
    sparkle = mix(*[at(glock(note_freq(n), 0.6) * 0.22, hit_t + 0.06 * i) for i, n in enumerate(["C7", "E7", "G7", "C8"])])
    sweep_up = lowpass(osc_saw(glide(200, 1600, 0.3), 0.3), 3000) * lin_env(0.3, (0, 0), (0.28, 0.3), (0.3, 0)) * 0.6
    boom = mix(thump(120, 45, 0.5, 0.03, 0.2, 1.6), snare_drum(0.3) * 0.5)
    roll = mix(*[at(snare_drum(0.1, 0.3, 0.8) * (0.15 + 0.5 * i / 7), i * 0.04) for i in range(8)])
    x = mix(roll * 0.5, sweep_up, *parts, at(chord, hit_t), at(boom, hit_t), at(crash(1.4) * 0.35, hit_t), sparkle)
    return reverb(x, 0.22, 1.0)


@sound("cards_in", -17.0)
def s_cards_in(v):
    w = whoosh(0.32, 3200, 500, 1.5, 0.75, 1.2)
    thud = at(thump(140, 70, 0.15, 0.015, 0.04, 1.2) * 0.6, 0.27)
    rustle = at(highpass(white(0.12), 3000) * perc(0.12, 0.01, 0.03) * 0.3, 0.25)
    return mix(w, thud, rustle)


@sound("card_flip", -20.0)
def s_card_flip(v):
    flick = highpass(white(0.02), 3500) * perc(0.02, 0.0005, 0.004)
    flick2 = at(highpass(white(0.02), 2500) * perc(0.02, 0.0005, 0.005) * 0.6, 0.028)
    fwip = tvf(white(0.05), glide(1800, 5200, 0.05), 3.0, "bp") * perc(0.05, 0.004, 0.015) * 0.8
    tk = at(bell(1760, 0.08, 0.02) * 0.2, 0.03)
    return mix(flick, flick2, fwip, tk)


@sound("stamp", -12.5)
def s_stamp(v):
    th = thump(115, 45, 0.4, 0.02, 0.1, 2.2)
    knock = drive(noise_hit(0.08, 200, 1300, 0.028), 2.5) * 0.8
    paper = noise_hit(0.05, 2000, 9000, 0.012) * 0.5
    ding = at(mix(fm(note_freq("E6"), 0.6, 1.4, 2.5, 0.1, 0.18), fm(note_freq("B6"), 0.5, 1.4, 1.5, 0.08, 0.14) * 0.5) * 0.35, 0.07)
    return reverb(mix(th, knock, paper, tick(0.003, 2000), ding), 0.12, 0.5)


@sound("shine", -16.0)
def s_shine(v):
    notes = ["C7", "D7", "E7", "G7", "A7", "C8", "D8"]
    parts = [at(bell(note_freq(n), 0.4, 0.09) * 0.4, 0.035 * i) for i, n in enumerate(notes)]
    return echo(mix(*parts, highpass(white(0.7), 7000) * perc(0.7, 0.1, 0.2) * 0.2), 0.09, 0.3, 3)


@sound("buff_on", -17.0)
def s_buff_on(v):
    d = 0.35
    rise = lowpass(osc_square(glide(300, 1200, d), d, 0.3), 3000) * adsr(d, 0.01, 0.2, 0.7, 0.05) * 0.5
    return mix(rise, at(bell(note_freq("G6"), 0.4, 0.1) * 0.4, 0.22))


@sound("buff_end", -17.0)
def s_buff_end(v):
    d = 0.4
    t = t_axis(d)
    down = lowpass(osc_square(glide(900, 170, d) * (1 + 0.03 * np.sin(TAU * 14 * t)), d, 0.4), 2400) * adsr(d, 0.005, 0.25, 0.6, 0.05)
    notes = mix(chip(note_freq("E5"), 0.1, 0.25, 0.05), at(chip(note_freq("C5"), 0.18, 0.25, 0.08), 0.1))
    return mix(down * 0.6, at(notes * 0.4, 0.22))


def _medal(tier):
    motif = {"bronze": ["G5", "C6"], "silver": ["G5", "C6", "E6"],
             "gold": ["G5", "C6", "E6", "G6"], "platinum": ["G5", "G5", "G5", "C6"]}[tier]
    step = 0.09 if tier != "platinum" else 0.1
    parts = []
    for i, n in enumerate(motif):
        ln = 0.16 if i < len(motif) - 1 else 0.3
        parts.append(at(mix(brass(note_freq(n), ln, 1.1, 0.0, 0.006, 0.05) * 0.5,
                            chip(note_freq(n), ln, 0.25, 0.08) * 0.25), i * step))
    hit_t = len(motif) * step
    out = [*parts]
    if tier == "bronze":
        out.append(at(glock(note_freq("E7"), 0.7) * 0.35, hit_t - step + 0.02))
        return mix(*out)
    chord_notes = {"silver": ["C5", "E5", "G5"], "gold": ["C5", "E5", "G5", "C6"],
                   "platinum": ["C5", "G5", "C6", "E6"]}[tier]
    sec = {"silver": 0.7, "gold": 1.0, "platinum": 1.7}[tier]
    out.append(at(_fanfare_chord(chord_notes, sec, 1.1 if tier != "silver" else 0.9), hit_t))
    bells = {"silver": ["E7", "G7"], "gold": ["C7", "E7", "G7", "C8"], "platinum": ["C7", "E7", "G7", "C8", "E8"]}[tier]
    out.append(mix(*[at(glock(note_freq(n), 0.8) * 0.25, hit_t + 0.05 + 0.06 * i) for i, n in enumerate(bells)]))
    if tier in ("gold", "platinum"):
        out.append(at(crash(1.6) * 0.3, hit_t))
        out.append(at(thump(110, 45, 0.5, 0.03, 0.2) * 0.8, hit_t))
        out.append(at(highpass(white(1.2), 6500) * perc(1.2, 0.1, 0.35) * 0.18, hit_t))
    if tier == "platinum":
        out.insert(0, mix(*[at(timpani(note_freq("G2") * (1 + 0.002 * i), 0.3) * (0.2 + 0.05 * i), 0.026 * i) for i in range(12)]))
        out.append(at(choir([note_freq(n) for n in ("C4", "G4", "C5", "E5")], 1.6, "a", 0.15, 0.5) * 0.45, hit_t))
        out.append(at(timpani(note_freq("C2"), 1.6) * 0.9, hit_t))
        out.append(at(_fanfare_chord(["E5", "G5", "C6", "E6"], 0.9, 1.3) * 0.7, hit_t + 0.75))
    return reverb(mix(*out), 0.25 if tier == "platinum" else 0.18, 1.2)


@sound("medal_bronze", -14.0)
def s_medal_bronze(v):
    return _medal("bronze")


@sound("medal_silver", -13.0)
def s_medal_silver(v):
    return _medal("silver")


@sound("medal_gold", -12.0)
def s_medal_gold(v):
    return _medal("gold")


@sound("medal_platinum", -11.0)
def s_medal_platinum(v):
    return _medal("platinum")


# --- callouts -------------------------------------------------------------------------

def _stab(notes, sec=0.22, bright=1.3):
    return mix(*[brass(note_freq(n), sec, bright, 0.0, 0.004, 0.06) for n in notes]) / len(notes) ** 0.6


@sound("callout_hit", -15.0)
def s_callout_hit(v):
    pow_ = mix(thump(170, 55, 0.25, 0.015, 0.06, 2.0), snare_drum(0.2, 0.4, 1.0) * 0.6)
    stab = _stab(["Bb4", "D5", "F5"], 0.16)
    return reverb(mix(whoosh(0.08, 800, 3000, 1.2, 0.8) * 0.4, at(pow_, 0.05), at(stab * 0.45, 0.05)), 0.12, 0.5)


@sound("callout_crit", -13.5)
def s_callout_crit(v):
    ka = mix(snare_drum(0.15, 0.3, 1.2) * 0.7, tick(0.004) * 0.6)
    pow_ = mix(thump(190, 45, 0.4, 0.02, 0.12, 2.2), snare_drum(0.3, 0.6, 1.0) * 0.6)
    t = t_axis(0.4)
    stab = mix(*[brass(note_freq(n) * (1 + 0.06 * (1 - np.exp(-t / 0.04))), 0.4, 1.5, 0.0, 0.004, 0.1)
                 for n in ("C5", "E5", "G5")]) / 1.9
    return reverb(mix(ka, at(pow_, 0.08), at(stab * 0.5, 0.08), at(crash(1.0) * 0.3, 0.08)), 0.15, 0.7)


@sound("callout_ko", -13.5)
def s_callout_ko(v):
    sp = s_splat(0)
    t = t_axis(0.55)
    bwomp = mix(*[brass(mf(m) * (1 - 0.45 * (t / 0.55) ** 1.3), 0.55, 1.0, 0.0, 0.01, 0.12) for m in (45, 52, 57)]) / 1.9
    return reverb(mix(sp * 0.8, at(bwomp * 0.6, 0.04), at(timpani(65, 0.6) * 0.5, 0.04)), 0.15, 0.7)


def _crowd(sec, vowels=("o", "u"), n=7, f_lo=110, f_hi=260, shape=(0.0, 0.25, 0.75, 1.0)):
    x = np.zeros(N(sec))
    for i in range(n):
        f = rng.uniform(f_lo, f_hi)
        k = rng.uniform(0.9, 1.25)
        t = t_axis(sec)
        f0 = f * (1 + 0.18 * np.interp(t / sec, shape, (0, 1, 0.6, -0.1)))
        segs = [(vowels[0], sec * 0.45, 1.0, 0.05), (vowels[1], sec * 0.55, 0.9, 0.05)]
        vv = voice(segs, f0, scale=k, breath=0.15)
        x[: len(vv)] += vv[: len(x)] * rng.uniform(0.6, 1.0)
    return x / n ** 0.5 * lin_env(sec, (0, 0), (sec * 0.2, 1), (sec * 0.6, 0.8), (sec, 0))


@sound("callout_epic", -11.0)
def s_callout_epic(v):
    chord = ["D4", "A4", "D5", "F5", "A5"]
    orch = mix(_stab(chord, 0.5, 1.6), supersaw([note_freq(n) for n in chord], 0.5, 3500, 0.005, 0.2) * 0.8)
    hitp = mix(timpani(note_freq("D2"), 1.2), thump(100, 35, 0.8, 0.04, 0.3, 2.0), crash(2.0) * 0.5)
    crowd = at(_crowd(1.3), 0.15) * 0.45
    return reverb(mix(orch * 0.8, hitp, crowd), 0.3, 1.6)


def _trololo():
    """Original goofy baritone vocalise: 'tro-lo-lo-LO-lo-lo, laaa... HA!'"""
    tempo = 0.145
    notes = [("C4", 1.1, "tro"), ("A3", 1, "lo"), ("C4", 1, "lo"), ("F4", 2, "lo"), ("E4", 1, "lo"),
             ("D4", 1, "lo"), ("C4", 3.2, "laa"), ("F4", 0.9, "ha")]
    segs, pitch = [], []
    for name, beats, syl in notes:
        sec = beats * tempo
        m = note_midi(name)
        if syl == "tro":
            segs += [("o", 0.025, 0.0, 0.0), ("r", 0.05, 0.75, 0.0), ("o", sec - 0.075, 1.0, 0.0)]
        elif syl == "lo":
            segs += [("l", 0.045, 0.55, 0.0), ("o", sec - 0.045, 1.0, 0.0)]
        elif syl == "laa":
            segs += [("l", 0.045, 0.55, 0.0), ("a", sec - 0.1, 1.0, 0.0), ("a", 0.055, 0.0, 0.02)]
        else:
            segs += [("h", 0.035, 0.0, 0.55), ("a", sec - 0.1, 1.0, 0.1), ("a", 0.065, 0.0, 0.05)]
        pitch.append((m, sec))
    f0 = sung(pitch, 0.02, 5.8, 0.03, 0.12)
    # the final "laaa" gets a goofy wide vibrato, the "HA!" a scoop up
    t = T(len(f0))
    laa_start = sum(b for _, b, _ in notes[:6]) * tempo
    laa_end = laa_start + 3.2 * tempo
    f0 = f0 * (1 + 0.035 * np.sin(TAU * 6.5 * t) * ((t > laa_start + 0.12) & (t < laa_end)))
    v = voice(segs, f0, scale=0.98, breath=0.05, tilt=1100)
    burst_t = 0.02
    burst = noise_hit(0.02, 2500, 7000, 0.005) * 0.25
    return mix(v, at(burst, burst_t)), tempo


@sound("callout_troll", -12.0)
def s_callout_troll(v):
    vox, tempo = _trololo()
    beat = tempo * 2
    oom = []
    for i, (bass_n, chord) in enumerate([("F2", ("A3", "C4", "F4")), ("C2", ("G3", "C4", "E4")),
                                         ("F2", ("A3", "C4", "F4")), ("C2", ("G3", "Bb3", "E4"))]):
        tb = i * beat
        tuba = lowpass(osc_saw(note_freq(bass_n), 0.2) + osc_sine(note_freq(bass_n), 0.2), 700) * adsr(0.2, 0.01, 0.1, 0.5, 0.04)
        pah = mix(*[lowpass(osc_square(note_freq(n), 0.1, 0.3), 2500) * perc(0.1, 0.004, 0.04) for n in chord]) * 0.25
        oom += [at(tuba * 0.6, tb), at(pah, tb + beat / 2), at(hat(False) * 0.25, tb + beat / 2)]
    return reverb(mix(vox * 0.9, *oom), 0.15, 0.6)


# --- power-ups -------------------------------------------------------------------------

def _growl(sec, f_from, f_to, scale, growl, vowels=("r", "a"), split=0.35):
    t = t_axis(sec)
    f0 = f_from + (f_to - f_from) * np.clip(t / (sec * 0.35), 0, 1) ** 0.7
    segs = [(vowels[0], sec * split, 0.8, 0.25), (vowels[1], sec * (1 - split), 1.0, 0.2)]
    g = voice(segs, f0, scale=scale, breath=0.25, growl=growl, rough_hz=38)
    return drive_os(g * 1.4, 2.5)


@sound("pu_rage", -12.0)
def s_pu_rage(v):
    d = 0.8
    g = _growl(d, 95, 165, 0.82, 0.9) * adsr(d, 0.02, 0.4, 0.8, 0.12)
    drum = mix(timpani(note_freq("A1"), 0.8), thump(90, 40, 0.6, 0.03, 0.2, 2.0)) * 0.7
    swell = drive_os(lowpass(osc_saw(glide(55, 110, d), d) + osc_saw(glide(55.5, 111, d), d), 900), 3.0) * lin_env(d, (0, 0), (0.6, 0.5), (d, 0))
    return reverb(mix(g * 0.8, drum, swell * 0.35, riser(0.4, 800, 5000) * 0.15), 0.18, 0.8)


def _explosion(sec=1.8, size=1.0):
    t = t_axis(sec)
    sub = drive(np.sin(TAU * np.cumsum(28 + 50 * np.exp(-t / 0.12)) / SR) * perc(sec, 0.002, 0.45 * size), 2.0)
    blast = tvf(pink(sec), 300 + 6500 * np.exp(-t / (0.16 * size)), 0.8) * perc(sec, 0.002, 0.32 * size)
    blast = drive(blast * 2.0, 3.0)
    crackle = np.zeros(N(sec))
    for i in range(70):
        o = (rng.random() ** 1.8) * sec * 0.75
        c = noise_hit(0.01, 1500, 8000, 0.002) * rng.uniform(0.2, 1.0) * np.exp(-o / 0.4)
        s = N(o)
        crackle[s: s + len(c)] += c[: len(crackle) - s]
    rumble = lowpass(brown(sec), 180) * perc(sec, 0.05, 0.6 * size)
    return reverb(mix(sub * 1.1, blast, crackle * 0.5, rumble * 0.8, tick(0.004, 1500) * 0.6), 0.2, 1.2, 2500)


@sound("explosion", -10.5)
def s_explosion(v):
    return _explosion(1.8)


@sound("pu_bomb", -10.5)
def s_pu_bomb(v):
    d = 0.1
    fuse = tvf(white(d), glide(1500, 7000, d), 1.5, "bp") * lin_env(d, (0, 0.5), (d, 1.0)) * 0.5
    charge = lowpass(osc_square(glide(220, 1100, d), d, 0.3), 3000) * lin_env(d, (0, 0.25), (d, 0.6))
    return mix(fuse, charge, tick(0.003, 2000) * 0.5, at(_explosion(1.7, 1.1), d))


@sound("pu_speed", -15.0)
def s_pu_speed(v):
    d = 0.14
    zip_ = osc_saw(glide(300, 2600, d), d) * lin_env(d, (0, 0.2), (d * 0.8, 1), (d, 0))
    zip_ = lowpass(zip_, 6000) * 0.5
    w = whoosh(0.25, 900, 6000, 1.6, 0.4) * 0.6
    notes = mix(chip(note_freq("C6"), 0.08, 0.25, 0.04), at(chip(note_freq("G6"), 0.16, 0.25, 0.06), 0.07))
    return echo(mix(zip_, w, at(notes * 0.6, 0.13)), 0.07, 0.3, 3)


@sound("pu_heal", -15.0)
def s_pu_heal(v):
    notes = ["C6", "E6", "G6", "C7", "E7"]
    arp = mix(*[at(bell(note_freq(n), 0.7, 0.2, ((1, 1.0), (2.0, 0.2), (3.0, 0.05))) * 0.35, 0.06 * i) for i, n in enumerate(notes)])
    d = 1.0
    pad = mix(*[osc_sine(note_freq(n) * (1 + 0.003 * np.sin(TAU * 5 * t_axis(d))), d) for n in ("C5", "E5", "G5")])
    pad *= lin_env(d, (0, 0), (0.25, 0.35), (d, 0))
    sparkle = highpass(white(d), 7000) * perc(d, 0.15, 0.25) * 0.12
    return reverb(echo(mix(arp, pad * 0.5, sparkle), 0.11, 0.25, 2), 0.2, 1.0)


@sound("powerup", -15.0)
def s_powerup(v):
    notes = ["C5", "E5", "G5", "C6", "E6", "G6"]
    parts = [at(chip(note_freq(n), 0.09, 0.25, 0.05), 0.04 * i) for i, n in enumerate(notes)]
    return echo(mix(*parts, at(glock(note_freq("C7"), 0.5) * 0.3, 0.24)), 0.08, 0.25, 2)


# --- boss --------------------------------------------------------------------------------

@sound("boss_roar", -10.0)
def s_boss_roar(v):
    d = 2.1
    t = t_axis(d)
    f0 = 62 + 38 * np.clip(t / 0.3, 0, 1) ** 0.6 - 30 * np.clip((t - 0.6) / 1.4, 0, 1)
    segs = [("r", 0.22, 0.8, 0.35), ("a", 0.95, 1.0, 0.3), ("o", 0.5, 0.95, 0.25), ("u", 0.43, 0.8, 0.2)]
    g = voice(segs, f0, scale=0.66, breath=0.35, growl=1.0, tilt=700, rough_hz=40)
    g = drive_os(g * 1.6, 3.0) * adsr(d, 0.05, 0.9, 0.7, 0.35)
    sub = osc_sine(f0 / 2, d) * adsr(d, 0.08, 0.9, 0.6, 0.3) * 0.5
    air = lowpass(brown(d), 400) * adsr(d, 0.1, 0.8, 0.5, 0.3) * 0.4
    return reverb(mix(g, sub, air, thump(80, 30, 0.8, 0.05, 0.3) * 0.5), 0.3, 1.6, 2500)


@sound("boss_windup", -13.0)
def s_boss_windup(v):
    d = 0.9
    t = t_axis(d)
    g = _growl(d, 60, 95, 0.7, 1.0, ("m", "uh"), 0.5) * lin_env(d, (0, 0), (0.75, 0.9), (d, 0.3)) * 0.6
    r = riser(d, 200, 4000) * 0.5
    scrape = tvf(osc_saw(glide(80, 240, d), d) + white(d) * 0.3, glide(600, 3000, d), 4.0, "bp") * lin_env(d, (0, 0), (0.8, 0.4), (d, 0))
    return mix(g, r, scrape * 0.4)


@sound("slam", -10.0)
def s_slam(v):
    d = 1.4
    t = t_axis(d)
    sub = drive(np.sin(TAU * np.cumsum(25 + 60 * np.exp(-t / 0.06)) / SR) * perc(d, 0.001, 0.5), 2.5)
    rocks = np.zeros(N(d))
    for i in range(14):
        o = rng.uniform(0, 0.18) + (i > 9) * rng.uniform(0.2, 0.6)
        c = drive(noise_hit(0.12, 150, 2500, rng.uniform(0.015, 0.04)), 2.0) * rng.uniform(0.3, 1.0)
        s = N(o)
        rocks[s: s + len(c)] += c[: len(rocks) - s]
    crunchy = crush(lowpass(white(0.3), 3000) * perc(0.3, 0.001, 0.06), 4) * 0.5
    return reverb(mix(sub * 1.2, rocks * 0.5, crunchy, tom(70, 0.6, 0.2) * 0.6, tick(0.004, 1200)), 0.25, 1.3, 2000)


@sound("shockwave", -12.5)
def s_shockwave(v):
    d = 1.3
    t = t_axis(d)
    rumble = lowpass(brown(d), 160) * lin_env(d, (0, 0), (0.12, 1.0), (0.6, 0.7), (d, 0))
    whoom = osc_sine(45 + 15 * np.exp(-t / 0.3), d) * lin_env(d, (0, 0), (0.05, 1.0), (d, 0)) * 0.6
    fc = 300 + 1200 * np.sin(np.pi * np.clip(t / 0.9, 0, 1))
    passby = tvf(pink(d), fc, 1.2, "bp") * lin_env(d, (0, 0), (0.35, 1), (0.9, 0.2), (d, 0)) * 0.6
    return mix(rumble, whoom, passby)


@sound("boss_hurt", -12.5)
def s_boss_hurt(v):
    hitp = _impact(0, 1.8)
    d = 0.42
    f0 = sung([(95, 0.12), (72, 0.3)], 0.04, vib_depth=0.0, hz=True)
    ugh = voice([("uh", 0.3, 1.0, 0.25), ("uh", 0.12, 0.0, 0.1)], f0, scale=0.7, breath=0.25, growl=0.7)
    ugh = drive_os(ugh * 1.3, 2.0) * perc(len(ugh) / SR, 0.01, 0.18)
    return mix(drive(hitp, 1.6), at(ugh * 0.7, 0.03))


@sound("boss_defeated", -10.5)
def s_boss_defeated(v):
    boom = _explosion(1.8, 1.2) * 0.8
    t0 = 0.55
    trip = 0.11
    parts = []
    for i, (n, ln) in enumerate([("G4", trip), ("G4", trip), ("G4", trip), ("C5", 0.55), ("E5", 0.22), ("G5", 0.22)]):
        o = t0 + (i * trip if i < 4 else 3 * trip + 0.55 + (i - 4) * 0.22)
        parts.append(at(_stab([n], ln, 1.3) * 0.5, o))
    final_t = t0 + 3 * trip + 0.55 + 0.44
    chord = at(_fanfare_chord(["C5", "E5", "G5", "C6"], 1.9, 1.3), final_t)
    roll = mix(*[at(timpani(note_freq("C2") * (1 + 0.003 * (i % 2)), 0.3) * (0.15 + 0.03 * i), final_t - 0.5 + 0.03 * i) for i in range(16)])
    choirp = at(choir([note_freq(n) for n in ("C4", "G4", "C5", "E5")], 1.9, "a", 0.1, 0.6) * 0.5, final_t)
    bells = mix(*[at(glock(note_freq(n), 0.9) * 0.22, final_t + 0.07 * i) for i, n in enumerate(["C7", "E7", "G7", "C8"])])
    return reverb(mix(boom, *parts, roll * 0.6, chord, choirp, bells, at(crash(2.0) * 0.4, final_t),
                      at(timpani(note_freq("C2"), 1.6), final_t)), 0.25, 1.4)


# --- UI / meta ----------------------------------------------------------------------------

@sound("click", -24.0)
def s_click(v):
    d = 0.06
    top = lowpass(osc_square(glide(1500, 1050, d, 0.01), d, 0.5), 5000) * perc(d, 0.0005, 0.008)
    tock = osc_sine(glide(520, 380, d, 0.01), d) * perc(d, 0.001, 0.015) * 0.6
    return mix(top, tock, tick(0.002, 4000) * 0.4)


@sound("hover", -28.0)
def s_hover(v):
    d = 0.045
    return mix(osc_sine(glide(1500, 1900, d, 0.01), d) * perc(d, 0.002, 0.012), tick(0.001, 6000) * 0.1)


@sound("tally", -22.0)
def s_tally(v):
    d = 0.06
    return mix(bell(1760, d, 0.012, ((1, 1.0), (2.76, 0.3))), tick(0.002, 3500) * 0.4,
               osc_sine(880, d) * perc(d, 0.001, 0.008) * 0.3)


@sound("results", -12.5)
def s_results(v):
    roll = mix(*[at(snare_drum(0.12, 0.2, 0.8) * (0.15 + 0.6 * (i / 22) ** 1.5), 0.028 * i) for i in range(23)])
    hit_t = 0.65
    chord = _fanfare_chord(["F4", "A4", "C5", "F5"], 0.9, 1.2)
    return reverb(mix(roll * 0.6, at(chord, hit_t), at(crash(1.6) * 0.4, hit_t),
                      at(thump(110, 45, 0.5, 0.03, 0.2) * 0.8, hit_t),
                      at(glock(note_freq("F6"), 0.8) * 0.25, hit_t + 0.05)), 0.2, 1.2)


def _cheer(sec):
    x = np.zeros(N(sec))
    for i in range(10):
        f = rng.uniform(140, 330)
        o = rng.uniform(0, 0.25)
        d = sec - o - rng.uniform(0, 0.4)
        t = t_axis(d)
        f0 = f * (1 + 0.25 * np.exp(-((t - 0.15) / 0.12) ** 2)) * (1 + 0.04 * np.sin(TAU * rng.uniform(5, 9) * t))
        vw = ["e", "a", "ae"][i % 3]
        vv = voice([("w", 0.06, 0.8, 0.1), (vw, d - 0.06, 1.0, 0.1)], f0, scale=rng.uniform(1.0, 1.3), breath=0.2)
        vv *= lin_env(d, (0, 0), (0.08, 1), (d * 0.5, 0.7), (d, 0))
        s = N(o)
        x[s: s + len(vv)] += vv[: len(x) - s] * rng.uniform(0.5, 1.0)
    claps = np.zeros(N(sec))
    for i in range(40):
        o = rng.uniform(0.1, sec - 0.2)
        c = clap(0.1) * rng.uniform(0.2, 0.6)
        s = N(o)
        claps[s: s + len(c)] += c[: len(claps) - s]
    bed = bandpass(pink(sec), 300, 3000) * lin_env(sec, (0, 0), (0.2, 0.6), (sec, 0))
    return x / 3 + claps * 0.25 + bed * 0.15


@sound("highscore", -10.5)
def s_highscore(v):
    run = ["C5", "D5", "E5", "F5", "G5", "A5", "B5", "C6"]
    parts = [at(mix(brass(note_freq(n), 0.09, 1.3, 0, 0.004, 0.03) * 0.45, chip(note_freq(n), 0.08, 0.25, 0.04) * 0.3), 0.045 * i)
             for i, n in enumerate(run)]
    t1 = 0.4
    tadaa = [at(_stab(["E5", "G5", "C6"], 0.14, 1.4) * 0.5, t1), at(_stab(["E5", "G5", "C6"], 0.14, 1.4) * 0.5, t1 + 0.16)]
    t2 = t1 + 0.34
    chord = at(_fanfare_chord(["C5", "E5", "G5", "C6", "E6"], 1.6, 1.3), t2)
    bells = mix(*[at(glock(note_freq(n), 0.9) * 0.25, t2 + 0.06 * i) for i, n in enumerate(["C7", "E7", "G7", "C8", "E8", "G8"])])
    confetti = at(highpass(white(1.6), 6500) * perc(1.6, 0.05, 0.5) * 0.2, t2)
    cheer = at(_cheer(2.2) * 0.6, t2 - 0.05)
    return reverb(mix(*parts, *tadaa, chord, bells, confetti, cheer, at(crash(2.0) * 0.4, t2),
                      at(thump(110, 40, 0.6, 0.03, 0.25) * 0.9, t2)), 0.22, 1.3)


@sound("game_over", -12.0)
def s_game_over(v):
    """Sad plunger-muted trombone: wah, wah, wah, waaaah."""
    notes = [("Bb3", 0.36), ("A3", 0.36), ("Ab3", 0.36), ("G3", 1.35)]
    out = []
    o = 0.0
    for i, (n, d) in enumerate(notes):
        t = t_axis(d)
        f = note_freq(n)
        if i == 3:
            f = f * (1 + 0.035 * np.sin(TAU * 5.0 * t) * np.clip((t - 0.25) / 0.3, 0, 1)) * (1 - 0.03 * np.clip((t - 0.6) / 0.7, 0, 1))
        segs = [("u", 0.07, 1.0, 0.0), ("a", d - 0.07, 1.0, 0.0)]
        if i == 3:
            segs = [("u", 0.07, 1.0, 0.0), ("a", 0.5, 1.0, 0.0), ("o", 0.4, 1.0, 0.0), ("u", d - 0.97, 1.0, 0.0)]
        hornish = voice(segs, f, scale=0.95, breath=0.03, tilt=1500)
        hornish = drive_os(hornish * 1.2, 1.5) * adsr(d, 0.03, 0.3, 0.85, 0.08 if i < 3 else 0.35)
        out.append(at(hornish, o))
        o += d + 0.04
    return reverb(mix(*out), 0.2, 1.0)


# =============================================================================
# v0.7 SFX (stream S1): guns, reloads, impacts, explosions, defenses, raid waves,
# the village, fun events and the new menus.
# =============================================================================
# Gun anatomy: crack (supersonic snap, 1-3 ms) + blast (band-passed, saturated
# noise) + thump (pitch-dropping sine: the weight) + mechanics (inharmonic metal
# clacks) + an outdoor tail (dark reverb + late echoes off the houses).
# Automatics (smg, minigun, turret_mg, raider) are short takes in several
# variants: audio.gd round-robins them and jitters the pitch.

def _crack(bright=1.0, decay=0.0022):
    """Muzzle snap / supersonic crack: a very short, very bright spike."""
    sec = 0.02
    x = highpass(white(sec), 1800 * bright, 2) * perc(sec, 0.0002, decay, 0.002)
    return mix(x, tick(0.0015, 4000) * 0.8)


def _blast(sec, lo, hi, decay, amount=3.0, gain=2.0):
    """Muzzle blast body: band-passed noise, hard-saturated (oversampled)."""
    return drive_os(noise_hit(sec, lo, hi, decay) * gain, amount)


def _bark(sec, lo, hi, decay, gain=2.0, amount=2.5):
    """The 'pop' of the muzzle blast in the mids (what makes a shot read on small speakers)."""
    return drive_os(noise_hit(sec, lo, hi, decay) * gain, amount)


def _metal(f, sec=0.06, decay=0.012, partials=((1.0, 1.0), (1.47, 0.7), (2.09, 0.45), (2.83, 0.3), (3.6, 0.18))):
    """Inharmonic ring: gun actions, casings, clanks (or wooden modes when low)."""
    t = t_axis(sec)
    x = np.zeros(len(t))
    for i, (r, a) in enumerate(partials):
        if f * r < SR * 0.45:
            x += a * np.sin(TAU * f * r * t + rng.uniform(0, TAU)) * np.exp(-t / (decay / (1 + 0.35 * i)))
    return fade_out(x * perc(sec, 0.0003, 1e9, 0.003), 0.003)


def _clack(f=2800.0, gain=1.0, body=0.6):
    """One gun action: metal-on-metal click + a little knock."""
    knock = noise_hit(0.025, 700, 3500, 0.004) * body
    return mix(_metal(f * rng.uniform(0.95, 1.05), 0.05, 0.008) * 0.55, knock, tick(0.002, 3000) * 0.7) * gain


def _rolling_echo(x, taps=((0.11, 0.45), (0.24, 0.3), (0.42, 0.2), (0.66, 0.12)), lp=1800.0):
    """Outdoor echoes off hills and houses: later copies, darker each time."""
    out = np.array(x, dtype=float)
    dark = lowpass(x, lp, 2)
    for d, g in taps:
        out = mix(out, at(dark * g, d))
        dark = lowpass(dark, lp * 0.8, 1)
    return out


def _slide(sec, lo=1200, hi=5500, peak=0.3, gain=0.35):
    """Metal sliding on metal (mags, slides, pumps): a swelling band of noise."""
    return bandpass(white(sec), lo, hi) * lin_env(sec, (0, 0), (sec * peak, 1), (sec, 0)) * gain


def _scatter(sec, count, make, spread=1.0, decay=None):
    """`count` copies of make() at random times (debris, splinters, coins)."""
    x = np.zeros(N(sec))
    for _ in range(count):
        o = rng.random() ** spread * sec * 0.85
        c = make() * (np.exp(-o / decay) if decay else 1.0)
        s = N(o)
        x[s: s + len(c)] += c[: len(x) - s]
    return x


# --- guns --------------------------------------------------------------------------

@sound("gun_pistol", -14.0, variants=3)
def s_gun_pistol(v):
    k = (1.0, 0.95, 1.06)[v]
    blast = _blast(0.1, 1000 * k, 6000 * k, 0.014, 3.0)
    bark = _bark(0.12, 250 * k, 1300 * k, 0.022)
    th = thump(200 * k, 100, 0.12, 0.008, 0.028, 2.0)
    slide = at(_clack(3100 * k, 0.45), 0.048 + 0.004 * v)
    ring = _metal(4200 * k, 0.12, 0.03) * 0.07
    dry = mix(_crack(1.0), blast * 0.7, bark * 0.9, th * 0.55, slide, ring)
    return _rolling_echo(reverb(dry, 0.12, 0.35, 3000), ((0.09, 0.22), (0.2, 0.12)), 1600)


@sound("gun_shotgun", -11.5, variants=2)
def s_gun_shotgun(v):
    d = 0.5
    t = t_axis(d)
    # a wide blast whose filter slams shut from bright to dark: BOOM
    blast = tvf(pink(d) * 0.7 + white(d) * 0.3, 7000 * np.exp(-t / 0.05) + 350, 0.8) * perc(d, 0.0008, 0.07)
    blast = drive_os(blast * 3.0, 3.5)
    th = thump(140 - 12 * v, 42, 0.6, 0.02, 0.14, 2.8)
    sub = osc_sine(glide(70, 36, 0.5, 0.12), 0.5) * perc(0.5, 0.002, 0.16) * 0.5
    crunch = _bark(0.2, 200, 1500, 0.05, 2.0, 3.0)
    dry = mix(_crack(0.8, 0.003), blast * 0.9, crunch * 0.8, th * 0.9, sub)
    return _rolling_echo(reverb(dry, 0.18, 0.8, 2200), ((0.13, 0.35), (0.29, 0.22), (0.5, 0.13), (0.78, 0.07)), 1200)


@sound("shotgun_pump", -16.0)
def s_shotgun_pump(v):
    back = mix(_slide(0.07, 1200, 5000, 0.3), at(_clack(2300, 1.0, 0.9), 0.055))
    fwd = mix(_slide(0.06, 1500, 6000, 0.3, 0.3), at(_clack(2700, 1.2, 1.0), 0.045),
              at(thump(260, 120, 0.08, 0.008, 0.02, 1.4) * 0.4, 0.045))
    return reverb(mix(back, at(fwd, 0.17)), 0.08, 0.3)


@sound("gun_smg", -16.0, variants=4)
def s_gun_smg(v):
    k = (1.0, 1.04, 0.97, 1.08)[v]
    blast = _blast(0.07, 1200 * k, 7000 * k, 0.009, 3.0)
    bark = _bark(0.07, 350 * k, 1600 * k, 0.012)
    th = thump(250 * k, 130, 0.07, 0.006, 0.016, 2.0)
    bolt = at(_metal(3600 * k, 0.04, 0.006) * 0.25, 0.03)
    return reverb(mix(_crack(1.2, 0.0018) * 0.9, blast * 0.7, bark * 0.8, th * 0.4, bolt), 0.1, 0.25, 3200)


@sound("gun_rifle", -12.0, variants=2)
def s_gun_rifle(v):
    crack = mix(_crack(1.6, 0.0015) * 1.2, at(_crack(1.3, 0.002) * 0.5, 0.0035))  # N-wave: double snap
    blast = _blast(0.18, 900, 6000, 0.024, 3.5)
    bark = _bark(0.15, 250, 1100, 0.03)
    th = thump(160 - 10 * v, 60, 0.35, 0.014, 0.06, 2.6)
    boom = lowpass(brown(0.5), 260) * perc(0.5, 0.003, 0.14) * 0.5
    dry = mix(crack, blast * 0.8, bark * 0.8, th * 0.75, boom)
    tail = _rolling_echo(reverb(dry, 0.15, 0.9, 2400),
                         ((0.16, 0.4), (0.34, 0.27), (0.58, 0.17), (0.9, 0.1), (1.25, 0.05)), 1400)
    bolt = mix(_clack(2400, 0.5, 0.7), at(_clack(2900, 0.6, 0.8), 0.11))  # bolt cycles: click-clack
    return mix(tail, at(bolt * 0.6, 0.42))


@sound("gun_rocket", -12.5)
def s_gun_rocket(v):
    d = 1.1
    t = t_axis(d)
    pop = mix(thump(120, 42, 0.35, 0.018, 0.08, 2.5), _blast(0.12, 200, 2500, 0.025, 2.5) * 0.7, _crack(0.7) * 0.5)
    # the motor: a noise roar whose band climbs, then drifts away, with fizzy crackle
    fc = 900 + 2600 * (1 - np.exp(-t / 0.12)) * np.exp(-t / 1.2)
    roar = tvf(pink(d) * 0.6 + white(d) * 0.4, fc, 1.1, "bp")
    crackle = bandpass((rng.random(N(d)) < 0.02) * rng.uniform(-1, 1, N(d)), 1500, 7000) * 1.5
    motor = (roar + crackle * 0.4) * lin_env(d, (0, 0), (0.04, 1.0), (0.3, 0.8), (d, 0))
    hiss = whoosh(0.9, 3000, 900, 1.2, 0.1) * 0.5
    return reverb(mix(pop, at(drive_os(motor * 1.5, 2.0) * 0.8, 0.02), at(hiss, 0.05)), 0.15, 0.8, 2500)


@sound("gun_minigun", -16.5, variants=3)
def s_gun_minigun(v):
    k = (1.0, 0.96, 1.04)[v]
    blast = _blast(0.06, 800 * k, 5000 * k, 0.008, 3.5)
    bark = _bark(0.06, 250 * k, 1400 * k, 0.011)
    th = thump(180 * k, 105, 0.06, 0.006, 0.016, 2.4)
    motor = lowpass(osc_saw(95 * k, 0.07) + osc_square(190 * k, 0.07, 0.3) * 0.5, 900) * perc(0.07, 0.002, 0.03) * 0.3
    clink = at(_metal(5200 * k, 0.03, 0.004) * 0.15, 0.02)
    return reverb(mix(_crack(1.0, 0.0016) * 0.8, blast * 0.7, bark * 0.9, th * 0.5, motor, clink), 0.08, 0.2, 3000)


def _barrels(f, sec, gain=0.15):
    """The minigun's barrels ticking past at their spin rate (f = rev/s track)."""
    ph = np.cumsum(track(f, N(sec)) * 6) / SR  # six barrels
    pulses = np.maximum(0.0, np.sin(TAU * ph)) ** 12
    return bandpass(white(sec) * pulses, 2000, 6500) * gain


@sound("minigun_spin", -17.0)
def s_minigun_spin(v):
    d = 0.6
    t = t_axis(d)
    f = 30 + 170 * (1 - np.exp(-t / 0.22))  # motor revs up
    whine = osc_saw(f, d) * 0.5 + osc_square(f * 2, d, 0.3) * 0.3 + osc_sine(f * 6, d) * 0.15
    whine = tvf(whine, 400 + 3000 * (t / d), 1.4)
    e = lin_env(d, (0, 0), (0.05, 0.6), (0.45, 1.0), (d, 0.8))
    return fade_out(mix(whine, _barrels(f / 3, d, 0.6)) * e, 0.06)


@sound("minigun_stop", -18.0)
def s_minigun_stop(v):
    d = 1.0
    t = t_axis(d)
    f = 200 * np.exp(-t / 0.33) + 15  # winding down
    whine = osc_saw(f, d) * 0.45 + osc_sine(f * 6, d) * 0.12 + osc_square(f * 2, d, 0.3) * 0.2
    whine = tvf(whine, 300 + 2600 * np.exp(-t / 0.3), 1.4) * perc(d, 0.002, 0.35)
    return mix(whine, _barrels(f / 3, d, 0.7) * perc(d, 0.002, 0.45), at(_clack(2100, 0.4), 0.0))


@sound("gun_raider", -15.0, variants=3)
def s_gun_raider(v):
    """The blue raiders' spore blaster: an alien FM 'pew' + a wet spore squelch."""
    d = 0.28
    t = t_axis(d)
    k = (1.0, 1.08, 0.93)[v]
    f = 2100 * k * np.exp(-t / 0.035) + 260 * k
    mod = 2.5 * np.exp(-t / 0.05) * np.sin(TAU * np.cumsum(f * 1.5) / SR)
    pew = np.sin(TAU * np.cumsum(f) / SR + mod) * perc(d, 0.001, 0.07)
    squelch = tvf(white(d), 2600 * np.exp(-t / 0.04) + 300, 6.0, "bp") * perc(d, 0.001, 0.04) * 1.6
    pop = thump(210 * k, 90, 0.12, 0.01, 0.03, 1.6) * 0.7
    bubbles = mix(*[at(osc_sine(glide(fb, fb * 1.8, 0.035), 0.035) * perc(0.035, 0.001, 0.01) * 0.25, rng.uniform(0.04, 0.16))
                    for fb in rng.uniform(600, 1300, 4)])
    return reverb(mix(pew * 0.55, drive(squelch, 2.0) * 0.5, pop, bubbles), 0.12, 0.35)


@sound("gun_neighbor", -13.5, variants=2)
def s_gun_neighbor(v):
    """The neighbor's spore cannon: a fat resonant BWOMP + a spray of spores."""
    d = 0.6
    t = t_axis(d)
    k = (1.0, 0.9)[v]
    src = osc_saw(glide(420 * k, 70, d, 0.06), d) + osc_square(glide(212 * k, 36, d, 0.06), d, 0.3)
    bwomp = drive_os(tvf(src, 2400 * np.exp(-t / 0.08) + 200, 4.0) * 1.2, 2.5) * perc(d, 0.002, 0.16)
    th = thump(150, 40, 0.4, 0.02, 0.1, 2.4)
    spray = tvf(white(0.3), glide(5000, 800, 0.3), 2.0, "bp") * perc(0.3, 0.002, 0.08) * 0.7
    f = 3000 * k * np.exp(-t / 0.05) + 400
    zap = np.sin(TAU * np.cumsum(f) / SR + 3 * np.exp(-t / 0.08) * np.sin(TAU * np.cumsum(f * 0.5) / SR)) * perc(d, 0.001, 0.06)
    return reverb(mix(bwomp * 0.7, th, spray, zap * 0.3, _crack(0.6) * 0.3), 0.15, 0.6, 2500)


@sound("gun_turret_mg", -16.0, variants=3)
def s_gun_turret_mg(v):
    k = (1.0, 0.97, 1.03)[v]
    blast = _blast(0.08, 900 * k, 5500 * k, 0.011, 3.2)
    bark = _bark(0.08, 300 * k, 1300 * k, 0.014)
    th = thump(210 * k, 105, 0.08, 0.007, 0.02, 2.2)
    clank = at(_metal(2600 * k, 0.07, 0.014) * 0.3, 0.012)  # the steel turret rings
    link = at(_clack(4200 * k, 0.25, 0.3), 0.04)  # belt link
    return reverb(mix(_crack(1.1, 0.0018) * 0.7, blast * 0.7, bark * 0.85, th * 0.5, clank, link), 0.12, 0.3, 2800)


@sound("gun_cannon", -12.0)
def s_gun_cannon(v):
    d = 1.2
    t = t_axis(d)
    th = thump(110, 30, 1.0, 0.03, 0.25, 3.0)
    blast = drive_os(tvf(pink(d), 5000 * np.exp(-t / 0.07) + 250, 0.8) * perc(d, 0.001, 0.12) * 3.0, 3.0)
    ring = _metal(620, 0.8, 0.25, ((1, 1), (2.32, 0.5), (4.25, 0.3))) * 0.12  # the barrel rings
    bark = _bark(0.3, 150, 1200, 0.06, 2.0, 3.0)
    dry = mix(_crack(0.7, 0.003), blast, bark * 0.7, th * 1.1, at(ring, 0.01))
    return _rolling_echo(reverb(dry, 0.2, 1.1, 2000), ((0.18, 0.35), (0.38, 0.22), (0.66, 0.12)), 1000)


@sound("gun_mortar", -14.0)
def s_gun_mortar(v):
    """THOONK: a hollow pipe resonance with a pitch drop, then the shell's air."""
    d = 0.7
    t = t_axis(d)
    fr = 230 * (1 + 0.25 * np.exp(-t / 0.02))
    tube = sum(a * np.sin(TAU * np.cumsum(fr * h) / SR) * np.exp(-t / dec)
               for h, a, dec in ((1, 1.0, 0.12), (2.03, 0.5, 0.07), (3.1, 0.3, 0.04), (4.2, 0.15, 0.025)))
    tube = drive(tube * perc(d, 0.001, 1e9, 0.02) * 1.2, 1.6)
    th = thump(130, 60, 0.4, 0.02, 0.07, 2.0)
    air = whoosh(0.45, 600, 2800, 1.3, 0.2) * 0.4
    return reverb(mix(th * 0.7, tube * 0.8, _bark(0.1, 300, 1500, 0.02) * 0.4, _crack(0.5) * 0.3, at(air, 0.04)), 0.15, 0.7, 2200)


# --- reloads, casings, swaps -------------------------------------------------------

@sound("reload_start", -19.0)
def s_reload_start(v):
    drop = _metal(1900, 0.06, 0.012) * 0.25  # the mag leaves the gun
    return mix(_clack(3400, 0.9, 0.4), at(_slide(0.09, 1500, 6000, 0.17, 0.3), 0.02), at(drop, 0.1))


@sound("reload_mag", -18.0)
def s_reload_mag(v):
    seat = mix(_clack(2500, 1.2, 1.0), thump(240, 110, 0.07, 0.006, 0.018, 1.5) * 0.5)
    return mix(_slide(0.07, 1200, 5000, 0.7), at(seat, 0.065))


@sound("reload_end", -17.0)
def s_reload_end(v):
    back = mix(_clack(2900, 0.8, 0.6), at(noise_hit(0.05, 2000, 7000, 0.015) * 0.3, 0.005))
    fwd = mix(_clack(2300, 1.2, 1.0), thump(230, 100, 0.08, 0.006, 0.02, 1.5) * 0.45)
    return reverb(mix(back, at(fwd, 0.085)), 0.08, 0.25)


@sound("reload_shell", -20.0)
def s_reload_shell(v):
    return mix(_slide(0.06, 900, 4000, 0.65, 0.4), at(_clack(2000, 0.8, 0.8), 0.05))


@sound("reload_heavy", -17.0)
def s_reload_heavy(v):
    scrape = tvf(white(0.25), glide(800, 2500, 0.25), 2.0, "bp") * lin_env(0.25, (0, 0), (0.15, 0.6), (0.25, 0)) * 0.4
    clunk = mix(thump(150, 60, 0.2, 0.01, 0.05, 2.0), _metal(900, 0.25, 0.08) * 0.35, noise_hit(0.05, 300, 2000, 0.012) * 0.6)
    return reverb(mix(scrape, at(clunk, 0.24), at(_clack(2600, 1.0), 0.34)), 0.1, 0.35)


@sound("reload_belt", -18.0)
def s_reload_belt(v):
    links = mix(*[at(_metal(rng.uniform(3000, 5000), 0.03, 0.005) * rng.uniform(0.15, 0.35), 0.012 * i + rng.uniform(0, 0.006))
                  for i in range(28)])
    box = mix(thump(140, 60, 0.2, 0.012, 0.05, 1.8), noise_hit(0.06, 300, 2500, 0.015) * 0.6)
    return mix(links, at(box, 0.38), at(_clack(2200, 1.0), 0.48))


@sound("dry_fire", -18.5)
def s_dry_fire(v):
    click = mix(_metal(3800, 0.04, 0.005) * 0.5, tick(0.002, 2500))
    spring = _metal(1500, 0.08, 0.025, ((1, 1), (1.9, 0.3))) * 0.08
    return mix(click, at(spring, 0.004), at(tick(0.002, 3500) * 0.4, 0.018))


@sound("shell_drop", -25.0, variants=4)
def s_shell_drop(v):
    """A brass casing bouncing on the ground: ting, ting-ting."""
    f = rng.uniform(5200, 7400)
    parts, o, g = [], 0.0, 1.0
    gap = rng.uniform(0.05, 0.08)
    for _ in range(3 + v % 2):
        parts.append(at(_metal(f * rng.uniform(0.97, 1.03), 0.12, 0.03 * g + 0.006) * g, o))
        o += gap
        gap *= 0.65
        g *= 0.55
    return mix(*parts)


@sound("weapon_swap", -18.0)
def s_weapon_swap(v):
    cloth = bandpass(white(0.12), 600, 3000) * lin_env(0.12, (0, 0), (0.05, 1), (0.12, 0)) * 0.35
    grab = mix(_clack(2600, 1.0, 0.8), thump(200, 90, 0.08, 0.008, 0.02, 1.4) * 0.4, _metal(1700, 0.2, 0.05) * 0.08)
    return mix(cloth, at(grab, 0.1))


@sound("ammo_low", -24.0)
def s_ammo_low(v):
    return mix(_metal(2200, 0.05, 0.006, ((1, 1), (2.4, 0.3))) * 0.5, tick(0.002, 3000) * 0.4)


@sound("mag_empty", -18.0)
def s_mag_empty(v):
    """The empty clip flies out: a bright metallic PING."""
    ping = _metal(2650, 0.7, 0.18, ((1.0, 1.0), (2.02, 0.35), (2.93, 0.25), (4.1, 0.12)))
    return mix(tick(0.002, 3000) * 0.6, ping * 0.8, _clack(3400, 0.4))


# --- impacts + explosions ----------------------------------------------------------

@sound("impact_flesh", -17.0, variants=3)
def s_impact_flesh(v):
    """Bullet into a mushroom: a splat-thwack."""
    d = 0.2
    t = t_axis(d)
    th = thump((150, 135, 165)[v], 58, 0.16, 0.012, 0.035, 2.0)
    squelch = tvf(white(d), 2600 * np.exp(-t / (0.03 + 0.01 * v)) + 380, 4.5, "bp") * perc(d, 0.001, 0.045) * 2.0
    slap = lowpass(white(0.03), 3000) * perc(0.03, 0.0005, 0.006)
    return mix(th, drive(squelch, 2.2) * 0.6, slap * 0.7, tick(0.002, 2500) * 0.4)


@sound("impact_wood", -18.0, variants=3)
def s_impact_wood(v):
    """Bullet into a building: a woody thunk + splinters."""
    f = (310, 270, 360)[v] * rng.uniform(0.97, 1.03)
    knock = _metal(f, 0.14, 0.04, ((1, 1), (2.31, 0.45), (3.9, 0.2), (5.7, 0.1)))
    thud = thump(180, 80, 0.1, 0.01, 0.025, 1.6) * 0.6
    splinters = _scatter(0.08, 5, lambda: noise_hit(0.012, 2500, 8000, 0.002) * rng.uniform(0.2, 0.6))
    return mix(knock * 0.8, thud, noise_hit(0.03, 500, 3000, 0.006) * 0.7, splinters)


@sound("impact_ground", -21.0, variants=3)
def s_impact_ground(v):
    """A stray bullet in the dirt: a puff (the third take ricochets: pyeeew)."""
    thud = lowpass(white(0.05), 700) * perc(0.05, 0.001, 0.01)
    spray = _scatter(0.1, 9, lambda: noise_hit(0.02, 1200, 5000, 0.004) * rng.uniform(0.1, 0.35))
    puff = lowpass(pink(0.2), 1200) * perc(0.2, 0.006, 0.05) * 0.4
    parts = [thud, spray, puff]
    if v == 2:
        rd = 0.32
        rt = t_axis(rd)
        ric = osc_sine(glide(3800, 2300, rd) * (1 + 0.01 * np.sin(TAU * 40 * rt)), rd) * perc(rd, 0.004, 0.12)
        parts.append(at(ric * 0.2, 0.01))
    return mix(*parts)


@sound("impact_shield", -17.0, variants=2)
def s_impact_shield(v):
    ping = _metal((1450, 1720)[v], 0.6, 0.12, ((1, 1), (1.58, 0.6), (2.37, 0.4), (3.3, 0.25), (4.6, 0.12)))
    clank = mix(noise_hit(0.03, 1500, 6000, 0.005), thump(260, 120, 0.08, 0.008, 0.02, 1.5) * 0.4)
    return mix(clank, ping * 0.5)


def _debris_bit():
    kind = rng.random()
    if kind < 0.4:  # rock
        return mix(thump(rng.uniform(150, 260), 70, 0.08, 0.008, 0.02, 1.5) * 0.5, noise_hit(0.03, 300, 2500, 0.006) * 0.6)
    if kind < 0.75:  # pebble / grit
        return noise_hit(0.02, 1200, 6000, 0.004)
    return _metal(rng.uniform(300, 600), 0.06, 0.015, ((1, 1), (2.3, 0.4))) * 0.4  # plank


def _debris(sec=1.4, amount=1.0):
    """Stuff raining down after a blast: rocks, splinters, pebbles."""
    return _scatter(sec, int(40 * amount), lambda: _debris_bit() * rng.uniform(0.2, 1.0), 0.8, sec * 0.6)


@sound("debris", -17.0)
def s_debris(v):
    return reverb(_debris(1.4), 0.12, 0.6)


@sound("explosion_small", -12.5)
def s_explosion_small(v):
    return _explosion(1.1, 0.6)


@sound("explosion_big", -10.0)
def s_explosion_big(v):
    sec = 2.8
    t = t_axis(sec)
    sub = drive(np.sin(TAU * np.cumsum(22 + 40 * np.exp(-t / 0.2)) / SR) * perc(sec, 0.003, 0.7), 2.0)
    return mix(_explosion(sec, 1.6), sub * 0.8, at(_debris(2.0, 1.3) * 0.5, 0.25))


# --- defenses -------------------------------------------------------------------------

@sound("mortar_whistle", -15.0)
def s_mortar_whistle(v):
    """Incoming! A falling whistle that gets louder as the shell comes down."""
    d = 1.2
    t = t_axis(d)
    f = 2300 * (700 / 2300) ** ((t / d) ** 1.3) * (1 + 0.006 * np.sin(TAU * 9 * t))
    tone = osc_sine(f, d) + 0.15 * osc_sine(f * 2, d)
    air = tvf(white(d), f, 6.0, "bp") * 0.35
    return mix(tone * 0.6, air) * lin_env(d, (0, 0), (0.15, 0.25), (d * 0.9, 1.0), (d, 0))


@sound("tesla_zap", -14.0, variants=3)
def s_tesla_zap(v):
    """Electric arc: a crackling mains buzz + a falling zap."""
    d = 0.42
    t = t_axis(d)
    flicker = lowpass(rng.standard_normal(N(d)), 45)
    flicker = 0.35 + 0.65 * (flicker > np.percentile(flicker, 40))
    hum = drive_os(osc_square(100 + 20 * v, d, 0.5) * 0.6 + osc_saw(150 + 30 * v, d) * 0.4, 3.0)
    hum = bandpass(hum, 200, 5000) * flicker
    spikes = highpass((rng.random(N(d)) < 0.05) * rng.uniform(-1, 1, N(d)), 1500) * 1.6
    f = 4200 * np.exp(-t / 0.06) + 500
    zap = np.sin(TAU * np.cumsum(f) / SR + 4 * np.sin(TAU * np.cumsum(f * 2.3) / SR)) * perc(d, 0.001, 0.05)
    return mix(hum * 0.5, spikes * flicker * 0.6, zap * 0.4) * perc(d, 0.002, 0.16)


@sound("barricade_hit", -16.0, variants=2)
def s_barricade_hit(v):
    th = thump((120, 105)[v], 50, 0.25, 0.015, 0.06, 2.0)
    planks = _metal((190, 165)[v], 0.25, 0.07, ((1, 1), (2.4, 0.5), (3.7, 0.3))) * 0.7
    spikes = mix(*[at(_metal(rng.uniform(1800, 3200), 0.05, 0.01) * 0.12, 0.02 + 0.025 * i + rng.uniform(0, 0.01))
                   for i in range(5)])
    return mix(th, planks, noise_hit(0.06, 400, 3500, 0.012) * 0.7, spikes)


@sound("turret_build", -15.0)
def s_turret_build(v):
    """Ratchet, servo whirr, ka-CHUNK, ding: a turret bolts itself together."""
    clicks, o, gap = [], 0.0, 0.07
    for i in range(9):
        clicks.append(at(_clack(3000 + 120 * i, 0.5, 0.3), o))
        o += gap
        gap *= 0.88
    sd = 0.4
    st = t_axis(sd)
    servo = tvf(osc_saw(glide(150, 420, sd), sd) + osc_square(glide(300, 840, sd), sd, 0.3) * 0.4,
                600 + 1900 * st / sd, 3.0, "bp") * lin_env(sd, (0, 0), (0.05, 1), (0.35, 1), (sd, 0)) * 0.4
    lock = mix(thump(170, 60, 0.25, 0.012, 0.06, 2.2), _clack(2200, 1.3, 1.0), _metal(820, 0.3, 0.08) * 0.2)
    ding = mix(bell(note_freq("E6"), 0.6, 0.15) * 0.3, at(bell(note_freq("B6"), 0.6, 0.15) * 0.25, 0.07))
    return reverb(mix(*clicks, at(servo, 0.3), at(lock, 0.72), at(ding, 0.8)), 0.12, 0.5)


# --- raid waves -------------------------------------------------------------------------

def _horn(f, sec, swell=0.3):
    """A war horn: buzzing brass + a big 'ooo' throat, with a lip scoop."""
    t = t_axis(sec)
    fv = f * (1 + 0.004 * np.sin(TAU * 4.5 * t)) * (1 - 0.03 * np.exp(-t / 0.08))
    x = osc_saw(fv, sec) + 0.7 * osc_saw(fv * 1.003, sec) + 0.4 * osc_square(fv * 0.5, sec, 0.4)
    e = adsr(sec, swell, 0.4, 0.85, 0.3)
    x = tvf(x, 180 + 1600 * e ** 1.5, 1.1) * e
    vox = voice([("u", sec * 0.3, 1.0, 0.05), ("o", sec * 0.7, 1.0, 0.05)], fv, scale=0.62, breath=0.12, growl=0.25)
    return x * 0.7 + vox[: len(x)] * e * 0.4


@sound("wave_horn", -11.0)
def s_wave_horn(v):
    low = _horn(note_freq("D2"), 1.15, 0.3)
    high = _horn(note_freq("A2"), 1.6, 0.18)
    drum = mix(timpani(note_freq("D2"), 1.2), thump(100, 38, 0.6, 0.03, 0.2, 2.0)) * 0.45
    return reverb(mix(low, at(high, 1.0), at(drum, 1.0)), 0.35, 2.2, 2200)


def _war_drum(g=1.0):
    return mix(timpani(note_freq("D2"), 0.8) * 0.8, tom(85, 0.5, 0.18) * 0.8, thump(120, 45, 0.4, 0.02, 0.12, 1.8)) * g


@sound("wave_start", -12.0)
def s_wave_start(v):
    """War drums: BOM . BOM . BOM-BOM-BOM + a minor brass stab."""
    drums = mix(*[at(_war_drum(g), o) for o, g in ((0.0, 1.0), (0.3, 0.85), (0.6, 0.9), (0.75, 0.75), (0.9, 1.0))])
    stab = _stab(["D4", "F4", "A4", "D5"], 0.5, 1.5)
    return reverb(mix(drums, at(stab * 0.6, 0.9), at(crash(1.4) * 0.3, 0.9)), 0.25, 1.2)


@sound("wave_clear", -13.0)
def s_wave_clear(v):
    """Ta-DAA: one wave down."""
    ta = _stab(["D4", "F#4", "A4"], 0.1, 1.4)
    daa = _stab(["D4", "A4", "D5", "F#5"], 0.6, 1.4)
    hitp = mix(snare_drum(0.3, 0.6, 1.0) * 0.6, thump(140, 50, 0.3, 0.02, 0.08, 1.8) * 0.7)
    sparkle = mix(*[at(glock(note_freq(n), 0.5) * 0.18, 0.18 + 0.05 * i) for i, n in enumerate(["D7", "F#7", "A7"])])
    return reverb(mix(ta * 0.5, at(daa * 0.55, 0.14), at(hitp, 0.14), at(crash(1.1) * 0.25, 0.14), sparkle), 0.2, 1.0)


def _mushroom_cheer(sec, n=9, f_lo=260, f_hi=470, claps=28):
    """A crowd of little mushroom villagers: 'yaaay!' + claps."""
    x = np.zeros(N(sec))
    for i in range(n):
        f = rng.uniform(f_lo, f_hi)
        o = rng.uniform(0, 0.2)
        d = sec - o - rng.uniform(0, 0.35)
        t = t_axis(d)
        f0 = f * (1 + 0.3 * np.exp(-((t - 0.12) / 0.1) ** 2)) * (1 + 0.05 * np.sin(TAU * rng.uniform(5, 9) * t))
        vw = ["e", "ae", "a"][i % 3]
        vv = voice([("i", 0.05, 0.7, 0.05), (vw, d - 0.05, 1.0, 0.1)], f0, scale=rng.uniform(1.3, 1.55), breath=0.2)
        vv *= lin_env(d, (0, 0), (0.06, 1), (d * 0.5, 0.7), (d, 0))
        s = N(o)
        x[s: s + len(vv)] += vv[: len(x) - s] * rng.uniform(0.5, 1.0)
    cl = _scatter(sec * 0.9, claps, lambda: clap(0.1) * rng.uniform(0.2, 0.6), 1.0)
    return x / 3 + np.pad(cl, (0, len(x) - len(cl)))[: len(x)] * 0.25


@sound("waves_victory", -10.5)
def s_waves_victory(v):
    """Every wave beaten: a big brass fanfare, war drums, cheering villagers."""
    run = ["D4", "F#4", "A4", "D5", "F#5", "A5"]
    parts = [at(mix(brass(note_freq(n), 0.11, 1.3, 0, 0.004, 0.03) * 0.5, chip(note_freq(n), 0.09, 0.25, 0.05) * 0.25), i * 0.06)
             for i, n in enumerate(run)]
    t1 = 0.4
    tadaa = [at(_stab(["F#4", "A4", "D5"], 0.12, 1.5) * 0.5, t1), at(_stab(["F#4", "A4", "D5"], 0.12, 1.5) * 0.5, t1 + 0.15)]
    t2 = t1 + 0.32
    chord = at(_fanfare_chord(["D4", "A4", "D5", "F#5", "A5"], 1.8, 1.3), t2)
    drums = mix(*[at(_war_drum(0.5 + 0.1 * i), t2 - 0.3 + 0.1 * i) for i in range(3)])
    bells = mix(*[at(glock(note_freq(n), 0.9) * 0.22, t2 + 0.07 * i) for i, n in enumerate(["D7", "F#7", "A7", "D8"])])
    cheer = at(_mushroom_cheer(2.3) * 0.7, t2)
    return reverb(mix(*parts, *tadaa, chord, drums, bells, cheer, at(crash(2.0) * 0.4, t2),
                      at(timpani(note_freq("D2"), 1.6) * 0.8, t2)), 0.22, 1.3)


@sound("raider_warcry", -15.0, variants=3)
def s_raider_warcry(v):
    """Three little blue raiders yelling 'WAAAGH!'"""
    d = 0.85
    x = np.zeros(N(d))
    for i in range(3):
        o = 0.04 * i + rng.uniform(0, 0.03)
        dd = d - o - rng.uniform(0, 0.1)
        t = t_axis(dd)
        base = rng.uniform(190, 280) * (1.0, 1.12, 0.9)[v]
        f0 = base * (1 + 0.35 * np.clip(t / 0.12, 0, 1)) * (1 - 0.2 * np.clip((t - 0.45) / 0.3, 0, 1))
        f0 = f0 * (1 + 0.03 * np.sin(TAU * 7 * t))
        segs = [("w", 0.05, 0.8, 0.2), ("a", dd * 0.6, 1.0, 0.25), ("r", dd * 0.15, 0.9, 0.3), ("uh", dd * 0.25 - 0.05, 0.8, 0.35)]
        vv = voice(segs, f0, scale=rng.uniform(1.15, 1.3), breath=0.25, growl=0.55, rough_hz=45)
        vv = drive_os(vv * 1.3, 2.2) * adsr(len(vv) / SR, 0.03, 0.3, 0.8, 0.12)
        s = N(o)
        x[s: s + len(vv)] += vv[: len(x) - s] * rng.uniform(0.6, 1.0)
    return reverb(x / 2, 0.15, 0.7)


@sound("raider_spawn", -18.0)
def s_raider_spawn(v):
    poof = lowpass(pink(0.35), 1500) * perc(0.35, 0.008, 0.08)
    pop = osc_sine(glide(260, 620, 0.06), 0.06) * perc(0.06, 0.001, 0.02) * 0.6
    steps = mix(at(thump(110, 55, 0.1, 0.01, 0.025, 1.5) * 0.5, 0.12), at(thump(100, 50, 0.1, 0.01, 0.025, 1.5) * 0.45, 0.24))
    spores = _scatter(0.3, 5, lambda: osc_sine(rng.uniform(900, 1600), 0.03) * perc(0.03, 0.001, 0.008) * 0.15)
    return reverb(mix(poof, pop, steps, at(spores, 0.03)), 0.12, 0.5)


@sound("bomber_fuse", -16.0)
def s_bomber_fuse(v):
    """A sizzling fuse and a beeper counting down faster and faster."""
    d = 1.2
    t = t_axis(d)
    fl = lowpass(rng.standard_normal(N(d)), 30)
    sizzle = bandpass(white(d), 2500, 9000) * (0.6 + 0.4 * fl / (np.max(np.abs(fl)) or 1))
    crackle = highpass((rng.random(N(d)) < 0.012) * rng.uniform(-1, 1, N(d)), 2000) * 1.5
    beeps = mix(*[at(osc_square(1800, 0.05, 0.5) * perc(0.05, 0.002, 0.03) * 0.25, o) for o in (0.15, 0.5, 0.75, 0.92, 1.03, 1.11)])
    return fade_out(mix(sizzle * 0.5, crackle * 0.5, lowpass(beeps, 5000)) * lin_env(d, (0, 0), (0.05, 1), (d, 1)), 0.05)


# --- the village ------------------------------------------------------------------------------

def _hammer_hit(f=420.0, metal=2600.0):
    board = _metal(f, 0.18, 0.04, ((1, 1), (2.25, 0.5), (3.8, 0.25)))
    th = thump(200, 90, 0.1, 0.008, 0.025, 1.6) * 0.5
    tink = _metal(metal, 0.12, 0.025, ((1, 1), (2.7, 0.4))) * 0.25  # the hammer head rings
    return mix(board * 0.7, th, tink, noise_hit(0.02, 800, 4000, 0.004) * 0.5)


@sound("hammer", -18.0, variants=3)
def s_hammer(v):
    return reverb(_hammer_hit((420, 380, 470)[v] * rng.uniform(0.97, 1.03), (2600, 2900, 2400)[v]), 0.1, 0.35)


def _saw_rasp(sec):
    t = t_axis(sec)
    strokes = 0.5 + 0.5 * np.sin(TAU * 7 * t) ** 2
    return bandpass(white(sec), 1500, 6000) * strokes * lin_env(sec, (0, 0), (0.05, 1), (sec - 0.05, 1), (sec, 0))


@sound("village_upgrade", -14.0)
def s_village_upgrade(v):
    """Builders at work on the Town Hall: hammers, a saw, a creak, WHOOMP, sparkle."""
    hits = mix(*[at(_hammer_hit(rng.uniform(360, 520), rng.uniform(2300, 3000)) * rng.uniform(0.6, 1.0), 0.11 * i + rng.uniform(0, 0.02))
                 for i in range(6)])
    creak = bandpass(osc_saw(glide(110, 80, 0.3) * (1 + 0.05 * np.sin(TAU * 11 * t_axis(0.3))), 0.3), 300, 1600) \
        * lin_env(0.3, (0, 0), (0.1, 1), (0.3, 0)) * 0.3
    whoomp = mix(thump(110, 40, 0.5, 0.03, 0.15, 2.0), lowpass(pink(0.5), 1100) * perc(0.5, 0.01, 0.12) * 0.6)
    sparkle = mix(*[at(bell(note_freq(n), 0.5, 0.12) * 0.25, 0.05 * i) for i, n in enumerate(["G6", "B6", "D7", "G7"])])
    return reverb(mix(hits, at(_saw_rasp(0.4) * 0.3, 0.2), at(creak, 0.65), at(whoomp, 0.95), at(sparkle, 1.02)), 0.15, 0.7)


@sound("village_level_up", -10.0)
def s_village_level_up(v):
    """The Town Hall levels up: brass fanfare, bells, choir, the whole village cheering."""
    run = ["C5", "E5", "G5", "C6"]
    parts = [at(_stab([n], 0.14, 1.3) * 0.5, 0.11 * i) for i, n in enumerate(run)]
    t1 = 0.5
    roll = mix(*[at(timpani(note_freq("G2") * (1 + 0.002 * (i % 2)), 0.3) * (0.15 + 0.03 * i), 0.03 * i) for i in range(16)])
    chord = at(_fanfare_chord(["C4", "G4", "C5", "E5", "G5"], 2.2, 1.3), t1)
    choirp = at(choir([note_freq(n) for n in ("C4", "G4", "C5", "E5")], 2.0, "a", 0.1, 0.6) * 0.4, t1)
    bells = mix(*[at(glock(note_freq(n), 1.0) * 0.22, t1 + 0.07 * i) for i, n in enumerate(["C7", "E7", "G7", "C8", "E8"])])
    cheer = at(_mushroom_cheer(2.6, 12) * 0.75, t1 + 0.05)
    return reverb(mix(*parts, roll * 0.5, chord, choirp, bells, cheer, at(crash(2.2) * 0.4, t1),
                      at(timpani(note_freq("C2"), 1.8), t1), at(thump(100, 38, 0.6, 0.03, 0.25) * 0.8, t1)), 0.25, 1.4)


@sound("building_upgrade", -14.0)
def s_building_upgrade(v):
    hits = mix(at(_hammer_hit(440, 2700), 0.0), at(_hammer_hit(500, 2900) * 0.9, 0.14))
    arp = mix(*[at(mix(bell(note_freq(n), 0.5, 0.12) * 0.3, chip(note_freq(n), 0.08, 0.25, 0.04) * 0.15), 0.3 + 0.06 * i)
                for i, n in enumerate(["C6", "E6", "G6", "C7"])])
    return reverb(mix(hits, whoosh(0.3, 600, 4000, 1.4, 0.8) * 0.3, arp, at(highpass(white(0.6), 6500) * perc(0.6, 0.05, 0.18) * 0.15, 0.3)), 0.15, 0.7)


@sound("building_wreck", -12.0)
def s_building_wreck(v):
    """A building gives way: splintering crack, beams falling, a dusty collapse."""
    d = 1.6
    crack = mix(drive(noise_hit(0.1, 800, 6000, 0.02) * 2.0, 2.5), _metal(260, 0.3, 0.06, ((1, 1), (2.6, 0.4))) * 0.4)
    beams = mix(*[at(mix(thump(rng.uniform(90, 150), 45, 0.3, 0.02, 0.08, 1.8), _metal(rng.uniform(150, 260), 0.3, 0.08,
                                                                                        ((1, 1), (2.4, 0.4), (3.9, 0.2))) * 0.5) * g, o)
                  for o, g in ((0.12, 1.0), (0.3, 0.8), (0.42, 0.7), (0.6, 0.55))])
    collapse = lowpass(brown(d), 900) * lin_env(d, (0, 0), (0.15, 1), (0.6, 0.6), (d, 0)) * 0.6
    dust = lowpass(pink(1.0), 2200) * perc(1.0, 0.1, 0.3) * 0.3
    return reverb(mix(crack, beams, collapse, at(_debris(1.2, 0.8) * 0.5, 0.15), at(dust, 0.4)), 0.2, 1.0, 2200)


@sound("building_repair", -16.0)
def s_building_repair(v):
    taps = mix(*[at(_hammer_hit(470 + 30 * i, 2800) * (0.6 + 0.15 * i), 0.1 * i) for i in range(3)])
    ding = at(mix(bell(note_freq("G6"), 0.6, 0.15) * 0.3, at(bell(note_freq("C7"), 0.6, 0.15) * 0.3, 0.06)), 0.32)
    return reverb(mix(taps, ding), 0.12, 0.5)


SYLLABLE_VOWELS = ["a", "e", "i", "o", "u", "ae", "uh"]
SYLLABLE_CONSONANTS = ["m", "l", "w", "r", "h", "stop"]


def _gibberish(n_syl, base, scale, question=False):
    """Mushroom small talk: random syllables with a sing-song melody."""
    segs, pitch = [], []
    for i in range(n_syl):
        c = SYLLABLE_CONSONANTS[rng.integers(len(SYLLABLE_CONSONANTS))]
        vw = SYLLABLE_VOWELS[rng.integers(len(SYLLABLE_VOWELS))]
        vd = rng.uniform(0.06, 0.12) * (1.6 if i == n_syl - 1 else 1.0)
        if c == "stop":  # a 'p'/'t'/'k': silence, then a puff
            segs += [("uh", 0.025, 0.0, 0.0), ("h", 0.012, 0.0, 0.7)]
            cd = 0.037
        elif c == "h":
            segs += [("h", 0.03, 0.0, 0.5)]
            cd = 0.03
        else:
            segs += [(c, 0.04, 0.65, 0.0)]
            cd = 0.04
        segs += [(vw, vd, 1.0, 0.03)]
        step = rng.choice([-2, 0, 2, 3, 5, -3])
        f = base * 2 ** (step / 12)
        if i == n_syl - 1:
            f *= 1.25 if question else 0.85
        pitch.append((f, cd + vd))
    f0 = sung(pitch, 0.018, 6.0, 0.01, 0.05, hz=True)
    return voice(segs, f0, scale=scale, breath=0.08, tilt=1300)


@sound("villager_chatter", -20.0, variants=6)
def s_villager_chatter(v):
    base = (300, 340, 270, 380, 320, 250)[v] * rng.uniform(0.95, 1.05)
    scale = (1.35, 1.42, 1.3, 1.5, 1.38, 1.28)[v]
    x = _gibberish(3 + v % 3, base, scale, question=v % 2 == 1)
    return reverb(x * perc(len(x) / SR, 0.01, 1e9, 0.04), 0.08, 0.4)


@sound("villager_cheer", -16.0)
def s_villager_cheer(v):
    return reverb(_mushroom_cheer(1.1, 5, 280, 480, 10), 0.12, 0.6)


@sound("tax_collected", -15.0)
def s_tax_collected(v):
    """Coins in the coffers: a coin bag jingle + the register's ka-CHING."""
    jingle = _scatter(0.35, 18, lambda: bell(rng.uniform(2500, 4200), 0.07, 0.02, ((1, 1.0), (1.5, 0.5), (2.7, 0.2))) * rng.uniform(0.2, 0.6))
    drawer = mix(thump(160, 70, 0.2, 0.012, 0.05, 1.8), _clack(1800, 1.0, 1.0), _metal(700, 0.2, 0.05) * 0.2)
    ching = mix(bell(note_freq("E7"), 0.8, 0.22) * 0.5, at(bell(note_freq("C8"), 0.8, 0.22) * 0.45, 0.07))
    return reverb(mix(jingle * 0.7, at(drawer, 0.3), at(ching, 0.33)), 0.12, 0.6)


@sound("blue_grow", -15.0)
def s_blue_grow(v):
    """The blue village grew: an ominous low 'dun dun DUNN'."""
    a = _stab(["D3", "F3", "A3"], 0.18, 0.9)
    b = _stab(["Db3", "F3", "Ab3"], 0.18, 0.9)
    c = _stab(["D3", "F3", "Ab3", "D4"], 1.0, 1.0)
    drum = mix(timpani(note_freq("D2"), 1.4), thump(90, 35, 0.7, 0.03, 0.25, 1.8) * 0.7)
    return reverb(mix(a * 0.5, at(b * 0.5, 0.25), at(c * 0.6, 0.55), at(drum * 0.7, 0.55)), 0.3, 1.6, 2200)


# --- fun events -------------------------------------------------------------------------------

@sound("plane_flyby", -14.0)
def s_plane_flyby(v):
    """A propeller plane passing overhead (Doppler: higher coming, lower going)."""
    d = 3.6
    t = t_axis(d)
    x = (t - 1.7) / 0.55
    f = 88 * (1 - 0.1 * np.tanh(x))
    ph = np.cumsum(f) / SR
    engine = sum(a * np.sin(TAU * k * ph + rng.uniform(0, 6))
                 for k, a in ((1, 1.0), (2, 0.7), (3, 0.5), (4, 0.35), (5, 0.25), (6, 0.18), (8, 0.1)))
    prop = 0.55 + 0.45 * np.sin(TAU * 0.5 * ph) ** 2
    engine = drive(engine * prop * 0.5, 1.5)
    cutoff = 600 + 2600 / (1 + x ** 2)
    engine = tvf(engine, cutoff, 0.9)
    wind = tvf(pink(d), cutoff * 1.5, 0.8) * 0.25
    return fade_in(fade_out((engine + wind) / (1 + x ** 2) ** 0.8, 0.3), 0.3)


@sound("crate_land", -14.0)
def s_crate_land(v):
    thud = mix(thump(100, 40, 0.4, 0.02, 0.1, 2.2), noise_hit(0.08, 200, 1800, 0.02) * 0.8)
    box = _metal(230, 0.3, 0.07, ((1, 1), (2.3, 0.5), (3.7, 0.25))) * 0.5
    rattle = _scatter(0.25, 6, lambda: _metal(rng.uniform(500, 900), 0.05, 0.012) * 0.2)
    dust = lowpass(pink(0.5), 1500) * perc(0.5, 0.02, 0.12) * 0.35
    return reverb(mix(thud, box, at(rattle, 0.05), dust), 0.12, 0.6)


@sound("crate_open", -14.0)
def s_crate_open(v):
    """Pry, CRACK, the lid clatters off, and the loot sparkles."""
    creak = bandpass(osc_saw(glide(140, 210, 0.3), 0.3), 300, 2000) * lin_env(0.3, (0, 0), (0.25, 1), (0.3, 0)) * 0.3
    snap = mix(drive(noise_hit(0.06, 800, 5000, 0.012) * 2.0, 2.0), _metal(300, 0.2, 0.05) * 0.4)
    lid = mix(at(_metal(260, 0.2, 0.05) * 0.4, 0.0), at(_metal(240, 0.15, 0.04) * 0.3, 0.12), at(thump(130, 60, 0.15, 0.01, 0.04) * 0.4, 0.12))
    sparkle = mix(*[at(bell(note_freq(n), 0.5, 0.12) * 0.25, 0.045 * i) for i, n in enumerate(["C6", "E6", "G6", "C7", "E7"])])
    shimmer = highpass(white(0.7), 6500) * perc(0.7, 0.05, 0.2) * 0.15
    return reverb(mix(creak, at(snap, 0.28), at(lid, 0.34), at(sparkle, 0.42), at(shimmer, 0.42)), 0.12, 0.7)


@sound("goblin_laugh", -15.0, variants=2)
def s_goblin_laugh(v):
    """The loot goblin's squeaky cackle: 'hee-hee-hee-heh!'"""
    n = 4 + v
    segs, pitch = [], []
    for i in range(n):
        vd = 0.07 if i < n - 1 else 0.14
        segs += [("h", 0.03, 0.0, 0.6), ("i" if i < n - 1 else "e", vd, 1.0, 0.15), ("i", 0.025, 0.0, 0.0)]
        pitch.append(((760 - 45 * i) * (1.0, 1.1)[v], 0.03 + vd + 0.025))
    f0 = sung(pitch, 0.012, 9.0, 0.03, 0.02, hz=True)
    x = voice(segs, f0, scale=1.55, breath=0.18, growl=0.2, tilt=1500)
    return reverb(drive_os(x * 1.2, 1.6), 0.1, 0.4)


@sound("goblin_coin", -18.0)
def s_goblin_coin(v):
    return mix(bell(note_freq("B6"), 0.25, 0.05, ((1, 1.0), (2.0, 0.3), (3.0, 0.1))),
               at(bell(note_freq("E7"), 0.3, 0.06) * 0.8, 0.045), chip(note_freq("E7"), 0.05, 0.5, 0.015) * 0.2)


@sound("target_pop", -18.0)
def s_target_pop(v):
    spring = _boing(0.3, 260) * 0.7
    tok = mix(_metal(700, 0.08, 0.015, ((1, 1), (2.5, 0.4))) * 0.6, tick(0.002, 2500) * 0.5)
    return mix(spring, at(tok, 0.03))


@sound("target_hit", -15.0)
def s_target_hit(v):
    """DING! Bullseye bell + the board's wooden tok."""
    ding = mix(fm(note_freq("C7"), 0.7, 3.5, 2.0, 0.05, 0.3), bell(note_freq("C7"), 0.7, 0.25) * 0.6)
    tok = mix(_metal(420, 0.1, 0.025, ((1, 1), (2.3, 0.4))) * 0.7, thump(220, 100, 0.08, 0.008, 0.02, 1.4) * 0.4)
    return reverb(mix(tok, at(ding * 0.5, 0.005)), 0.12, 0.6)


def _whistle(sec, f=2750.0):
    """Referee whistle: a pea trill + breath."""
    t = t_axis(sec)
    trill = 1 + 0.5 * np.sin(TAU * 32 * t)
    tone = osc_sine(f * (1 + 0.012 * np.sin(TAU * 32 * t)), sec) * trill
    breath = bandpass(white(sec), 1500, 6000) * 0.25
    return (tone * 0.6 + breath) * adsr(sec, 0.01, 0.1, 0.85, 0.03)


@sound("range_start", -14.0)
def s_range_start(v):
    go = mix(bell(note_freq("G6"), 0.7, 0.2) * 0.4, chip(note_freq("G5"), 0.3, 0.5, 0.15) * 0.3)
    return reverb(mix(_whistle(0.12), at(_whistle(0.45), 0.2), at(go, 0.66)), 0.12, 0.6)


@sound("range_end", -14.0)
def s_range_end(v):
    """Time's up: a game-show buzzer."""
    d = 0.75
    buzz = lowpass(osc_square(110, d, 0.5) + osc_square(116.5, d, 0.5) + osc_saw(220, d) * 0.5, 2200)
    buzz = drive(buzz * 0.6, 1.8) * adsr(d, 0.005, 0.1, 0.9, 0.06)
    return reverb(mix(buzz, at(bell(note_freq("C6"), 0.8, 0.25) * 0.25, d)), 0.1, 0.5)


@sound("fun_alert", -16.0)
def s_fun_alert(v):
    """Something's happening! A quick rising chime."""
    notes = ["G5", "C6", "E6", "G6"]
    parts = [at(mix(i_marimba_sfx(n), glock(note_freq(n) * 2, 0.4) * 0.2), 0.07 * i) for i, n in enumerate(notes)]
    return echo(mix(*parts), 0.1, 0.25, 2)


def i_marimba_sfx(n):
    f = note_freq(n)
    sec = 0.45
    t = t_axis(sec)
    x = np.sin(TAU * f * t) * np.exp(-t / 0.2) + 0.32 * np.sin(TAU * f * 3.93 * t) * np.exp(-t / 0.05)
    return fade_out(x * perc(sec, 0.0015, 1e9, 0.02), 0.02) * 0.6


@sound("fun_win", -14.0)
def s_fun_win(v):
    run = ["C5", "E5", "G5"]
    parts = [at(mix(brass(note_freq(n), 0.1, 1.3, 0, 0.004, 0.03) * 0.5, chip(note_freq(n), 0.08, 0.25, 0.04) * 0.3), 0.07 * i)
             for i, n in enumerate(run)]
    chord = at(_fanfare_chord(["C5", "E5", "G5", "C6"], 0.6, 1.2), 0.24)
    bells = mix(*[at(glock(note_freq(n), 0.6) * 0.2, 0.26 + 0.05 * i) for i, n in enumerate(["C7", "E7", "G7"])])
    return reverb(mix(*parts, chord, bells, at(snare_drum(0.2, 0.4, 1.0) * 0.4, 0.24)), 0.18, 0.9)


@sound("fun_fail", -16.0)
def s_fun_fail(v):
    """Aww: it got away."""
    a = mix(chip(note_freq("E5"), 0.16, 0.25, 0.1), brass(note_freq("E4"), 0.16, 0.8, 0, 0.01, 0.04) * 0.4)
    d = 0.5
    t = t_axis(d)
    slide = lowpass(osc_square(note_freq("C5") * (1 - 0.12 * (t / d) ** 1.5) * (1 + 0.02 * np.sin(TAU * 6 * t)), d, 0.4), 2000)
    slide = slide * adsr(d, 0.01, 0.2, 0.7, 0.1) * 0.6
    return reverb(mix(a * 0.6, at(slide, 0.18)), 0.15, 0.6)


# --- menus (U1) -----------------------------------------------------------------------------

@sound("ui_open", -20.0)
def s_ui_open(v):
    w = whoosh(0.18, 600, 3500, 1.5, 0.7)
    pop = osc_sine(glide(500, 900, 0.06, 0.02), 0.06) * perc(0.06, 0.001, 0.02) * 0.5
    paper = highpass(white(0.08), 3000) * perc(0.08, 0.005, 0.02) * 0.25
    return mix(w * 0.7, at(pop, 0.14), at(paper, 0.13))


@sound("ui_close", -21.0)
def s_ui_close(v):
    w = whoosh(0.16, 3200, 600, 1.5, 0.3)
    thud = thump(160, 80, 0.1, 0.01, 0.025, 1.4) * 0.5
    return mix(w * 0.7, at(thud, 0.12))


@sound("ui_tab", -23.0)
def s_ui_tab(v):
    flick = highpass(white(0.02), 3000) * perc(0.02, 0.0005, 0.005)
    blip = osc_sine(glide(1100, 1500, 0.05, 0.01), 0.05) * perc(0.05, 0.001, 0.015) * 0.6
    return mix(flick, at(blip, 0.008))


@sound("ui_buy", -15.0)
def s_ui_buy(v):
    """Ka-CHING: the register drawer, a bell and a few coins."""
    drawer = mix(_clack(2000, 0.9, 0.9), thump(180, 80, 0.15, 0.01, 0.04, 1.6) * 0.6)
    ching = mix(bell(note_freq("C7"), 0.7, 0.2) * 0.5, at(bell(note_freq("G7"), 0.7, 0.2) * 0.45, 0.06))
    coins = _scatter(0.25, 8, lambda: bell(rng.uniform(2800, 4200), 0.06, 0.018) * rng.uniform(0.2, 0.5))
    return reverb(mix(drawer, at(ching, 0.04), at(coins, 0.08)), 0.1, 0.5)


@sound("ui_deny", -18.0)
def s_ui_deny(v):
    """Eh-eh: can't do that."""
    def blip():
        return lowpass(osc_square(185, 0.09, 0.5) + osc_square(196, 0.09, 0.5) * 0.6, 1800) * adsr(0.09, 0.004, 0.05, 0.8, 0.015)
    return mix(blip() * 0.6, at(blip() * 0.55, 0.12))


@sound("ui_upgrade", -15.0)
def s_ui_upgrade(v):
    notes = ["C5", "E5", "G5", "C6", "E6"]
    parts = [at(chip(note_freq(n), 0.08, 0.25, 0.04) * 0.5, 0.045 * i) for i, n in enumerate(notes)]
    rise = whoosh(0.3, 500, 5000, 1.4, 0.85) * 0.35
    shine = at(mix(bell(note_freq("C7"), 0.5, 0.15) * 0.35, highpass(white(0.4), 6500) * perc(0.4, 0.02, 0.12) * 0.12), 0.24)
    return echo(mix(rise, *parts, shine, at(_hammer_hit(480, 2800) * 0.35, 0.22)), 0.08, 0.2, 2)


# =============================================================================
# Music: a tiny step sequencer that renders seamless loops
# =============================================================================
# Events are placed CIRCULARLY into a loop-length buffer (a note that rings past
# the end wraps to the start), and every effect (delay, reverb, compressor) is
# circular too, so the loop has no seam at all.

_CACHES = []


def cached(fn):
    c = functools.lru_cache(maxsize=None)(fn)
    _CACHES.append(c)
    return c


class Song:
    def __init__(self, bpm, bars, swing=0.0):
        self.step = 60.0 / bpm / 4
        self.bars = bars
        self.swing = swing
        self.L = int(round(bars * 16 * self.step * SR))
        self.bus = {}

    def time(self, bar, step):
        t = (bar * 16 + step) * self.step
        if self.swing and float(step).is_integer() and int(step) % 2 == 1:
            t += self.swing * self.step
        return t

    def put(self, bus, x, t, gain=1.0):
        buf = self.bus.setdefault(bus, np.zeros(self.L))
        s = int(round(t * SR)) % self.L
        x = np.asarray(x) * gain
        while len(x):
            k = min(len(x), self.L - s)
            buf[s: s + k] += x[:k]
            x = x[k:]
            s = 0

    def notes(self, bus, bar0, lines, inst, gain=1.0, gate=0.92, transpose=0):
        """lines: one string per bar, 16 (or 8 / 4) tokens: note, '-' hold, '.' rest."""
        for b, line in enumerate(lines):
            toks = line.split()
            per = 16 // len(toks)
            assert per * len(toks) == 16, line
            i = 0
            while i < len(toks):
                tok = toks[i]
                if tok in "-.":
                    i += 1
                    continue
                ln = 1
                while i + ln < len(toks) and toks[i + ln] == "-":
                    ln += 1
                dur = round(ln * per * self.step * gate, 3)
                m = note_midi(tok) + transpose
                self.put(bus, inst(m, dur), self.time(bar0 + b, i * per), gain)
                i += ln

    def hits(self, bus, bar0, bars, pattern, inst, gain=1.0, human=0.06):
        """pattern: 16 chars per bar: 'X' accent, 'x' normal, 'o' ghost, '.' none."""
        lv = {"X": 1.0, "x": 0.72, "o": 0.38}
        p = pattern.replace(" ", "")
        for b in range(bars):
            for s, ch in enumerate(p):
                if ch in lv:
                    g = lv[ch] * (1 + rng.uniform(-human, human))
                    self.put(bus, inst(), self.time(bar0 + b, s), gain * g)

    def get(self, bus):
        return self.bus.get(bus, np.zeros(self.L))


def circ_filter(fn, x):
    L = len(x)
    return fn(np.tile(x, 3))[L: 2 * L]


def circ_delay(x, sec, fb=0.3, taps=4, lp=3000.0):
    out = np.zeros(len(x))
    src = x
    d = N(sec)
    for i in range(1, taps + 1):
        src = circ_filter(lambda y: lowpass(y, lp, 1), src)
        out += np.roll(src, d * i) * fb ** i
    return out


def circ_reverb(x, rt60=1.2, damp=3500.0):
    ir = make_ir(rt60 * 1.4, rt60, damp)
    L = len(x)
    h = np.zeros(L)
    for s in range(0, len(ir), L):
        seg = ir[s: s + L]
        h[: len(seg)] += seg
    return np.fft.irfft(np.fft.rfft(x) * np.fft.rfft(h), L)


def pump(song, times, depth=0.6, release=0.14):
    """Side-chain style ducking keyed on kick times (circular)."""
    g = np.zeros(song.L)
    for t in times:
        k = N(release * 4)
        s = int(round(t * SR)) % song.L
        curve = depth * np.exp(-T(k) / release)
        idx = (s + np.arange(k)) % song.L
        g[idx] = np.maximum(g[idx], curve)
    return 1.0 - g


def kweight(x):
    """Rough ITU-style K-weighting: low cut + presence shelf (loudness meter)."""
    y = highpass(x, 60, 2)
    w = TAU * 1700 / SR
    A = 10 ** (4.0 / 40)
    al = np.sin(w) / 2 * np.sqrt(2)
    cw = np.cos(w)
    b = np.array([A * ((A + 1) + (A - 1) * cw + 2 * np.sqrt(A) * al), -2 * A * ((A - 1) + (A + 1) * cw),
                  A * ((A + 1) + (A - 1) * cw - 2 * np.sqrt(A) * al)])
    a = np.array([(A + 1) - (A - 1) * cw + 2 * np.sqrt(A) * al, 2 * ((A - 1) - (A + 1) * cw),
                  (A + 1) - (A - 1) * cw - 2 * np.sqrt(A) * al])
    return lfilter(b / a[0], a / a[0], y)


def loudness(x, win=0.15):
    """Peak short-term loudness (dB): K-weighted power over a sliding window."""
    y = kweight(np.asarray(x, dtype=float)) ** 2
    k = N(win)
    if len(y) < k:
        y = np.pad(y, (0, k - len(y)))
    cs = np.concatenate([[0.0], np.cumsum(y)])
    c = (cs[k:] - cs[:-k]) / k
    return 10 * np.log10(max(c.max(), 1e-12))


def integrated(x):
    y = kweight(np.tile(x, 2))[len(x):]
    return 10 * np.log10(max(np.mean(y ** 2), 1e-12))


def mixdown(song_name, **stems):
    """Sums the stems; MIX_DEBUG=1 prints each stem's level (to balance a mix by numbers)."""
    out = sum(stems.values())
    if os.environ.get("MIX_DEBUG"):  # K-weighted level while the stem plays, vs the whole mix
        def lvl(x):
            p = kweight(np.tile(x, 2))[len(x):] ** 2
            fr = p[: len(p) // 2205 * 2205].reshape(-1, 2205).mean(axis=1)
            act = fr[fr > fr.max() * 1e-3] if fr.max() > 0 else fr
            return 10 * np.log10(np.mean(act) + 1e-12)
        tot = lvl(out)
        print("  %s mix:" % song_name, "  ".join("%s %+.1f" % (k, lvl(v) - tot) for k, v in stems.items()))
    return out


MUSIC_LOUDNESS = -15.5  # K-weighted mean level of every music loop (dB)


def soft_limit(x, ceiling=0.89, knee=0.62):
    a = np.abs(x)
    out = np.array(x, dtype=float)
    m = a > knee
    span = ceiling - knee
    out[m] = np.sign(x[m]) * (knee + span * np.tanh((a[m] - knee) / span))
    return out


def master_loop(x, comp_thresh=0.25, ratio=2.5):
    """Circular glue compressor, then level to MUSIC_LOUDNESS and soft-limit."""
    L = len(x)
    x = circ_filter(lambda y: highpass(y, 38, 2), x - np.mean(x))
    big = np.tile(x, 3)
    pw = lfilter([1 - np.exp(-1 / (0.05 * SR))], [1, -np.exp(-1 / (0.05 * SR))], big ** 2)
    lvl = np.sqrt(np.maximum(pw, 1e-12))[L: 2 * L]
    rms = np.sqrt(np.mean(x ** 2))
    th = comp_thresh * (rms / 0.2)
    gain = np.where(lvl > th, (lvl / th) ** (1 / ratio - 1), 1.0)
    y = x * gain
    for _ in range(4):
        y = y * 10 ** ((MUSIC_LOUDNESS - integrated(soft_limit(y))) / 20)
    return soft_limit(y)


# --- music instruments (cached per pitch + length) ----------------------------------------

@cached
def i_kick(kind="punch"):
    if kind == "boss":
        return drive(mix(thump(180, 52, 0.32, 0.02, 0.11, 2.5), tick(0.003, 2500) * 0.8), 1.4)
    if kind == "deep":
        return mix(thump(160, 48, 0.4, 0.028, 0.15, 1.8), tick(0.002, 3000) * 0.5)
    return mix(thump(170, 54, 0.36, 0.024, 0.12, 1.7), tick(0.002, 3000) * 0.55)


@cached
def i_snare(kind="std"):
    if kind == "tight":
        return snare_drum(0.22, 0.5, 1.0, 210)
    if kind == "fat":
        return drive(snare_drum(0.35, 0.8, 1.2, 175) * 1.3, 1.6)
    return snare_drum(0.28, 0.6, 1.0)


@cached
def i_hat(open_=False, var=0):
    return hat(open_)


@cached
def i_clap():
    return clap()


@cached
def i_shaker():
    return shaker()


@cached
def i_crash():
    return crash(1.8)


@cached
def i_tom(f):
    return tom(f)


@cached
def i_bass_bouncy(m, dur):
    f = mf(m)
    e, sec = note_env(dur, 0.003, 0.1, 0.55, 0.03)
    t = t_axis(sec)
    x = 0.6 * osc_square(f, sec, 0.5) + 0.7 * osc_saw(f, sec)
    x = drive_os(tvf(x, 260 + 2100 * np.exp(-t / 0.055), 1.4) * 1.3, 1.6)
    return (x * 0.8 + np.sin(TAU * f * t) * 0.45) * e


@cached
def i_bass_drive(m, dur):
    f = mf(m)
    e, sec = note_env(dur, 0.003, 0.08, 0.7, 0.025)
    t = t_axis(sec)
    x = osc_saw(f, sec) + osc_saw(f * 1.006, sec) + 0.6 * osc_square(f / 2, sec, 0.5)
    x = drive_os(tvf(x, 200 + 1500 * np.exp(-t / 0.07), 1.6) * 1.2, 1.8)
    return (x * 0.7 + np.sin(TAU * f * t) * 0.35) * e


@cached
def i_bass_boss(m, dur):
    f = mf(m)
    e, sec = note_env(dur, 0.002, 0.07, 0.65, 0.02)
    t = t_axis(sec)
    x = osc_saw(f, sec) + osc_saw(f * 1.01, sec) + osc_square(f * 0.5, sec, 0.5)
    x = drive_os(tvf(x, 300 + 2400 * np.exp(-t / 0.05), 1.2) * 1.2, 3.5)
    x = lowpass(x, 3200)
    return (x * 0.55 + np.sin(TAU * f * t) * 0.35) * e


@cached
def i_bass_funk(m, dur):
    f = mf(m)
    e, sec = note_env(dur, 0.002, 0.07, 0.45, 0.025)
    t = t_axis(sec)
    x = osc_saw(f, sec) * 0.6 + osc_square(f, sec, 0.3) * 0.5
    x = tvf(x, 300 + 2600 * np.exp(-t / 0.04), 2.2)
    thumb = tick(0.003, 1500) * 0.3
    return mix((x * 0.8 + np.sin(TAU * f * t) * 0.5) * e, thumb)


@cached
def i_lead_pluck(m, dur):
    f = mf(m)
    e, sec = note_env(dur, 0.003, 0.12, 0.5, 0.05)
    t = t_axis(sec)
    vib = 1 + 0.006 * np.sin(TAU * 5.6 * t) * np.clip((t - 0.18) / 0.2, 0, 1)
    x = 0.55 * osc_square(f * vib, sec, 0.5) + 0.45 * osc_saw(f * vib * 1.004, sec) + 0.2 * osc_tri(2 * f * vib, sec)
    x = tvf(x, 1000 + 4300 * np.exp(-t / 0.08), 1.1)
    return x * e


@cached
def i_lead_dark(m, dur):
    f = mf(m)
    e, sec = note_env(dur, 0.012, 0.25, 0.7, 0.08)
    t = t_axis(sec)
    vib = 1 + 0.008 * np.sin(TAU * 5.2 * t) * np.clip((t - 0.2) / 0.25, 0, 1)
    x = 0.5 * osc_square(f * vib, sec, 0.3) + 0.5 * osc_saw(f * vib * 1.003, sec) + 0.3 * osc_saw(f * vib * 0.997, sec)
    x = tvf(x, 900 + 2200 * np.exp(-t / 0.2), 1.3)
    return x * e


@cached
def i_lead_siren(m, dur):
    f = mf(m)
    e, sec = note_env(dur, 0.008, 0.3, 0.8, 0.06)
    t = t_axis(sec)
    scoop = 1 - 0.03 * np.exp(-t / 0.03)
    vib = 1 + 0.012 * np.sin(TAU * 6.2 * t) * np.clip((t - 0.15) / 0.2, 0, 1)
    fr = f * scoop * vib
    x = osc_saw(fr, sec) + 0.7 * osc_saw(fr * 1.007, sec) + 0.5 * osc_square(fr * 2, sec, 0.5) * 0.4
    x = drive_os(lowpass(x, 3800) * 0.8, 1.8)
    return x * e


@cached
def i_marimba(m, dur):
    f = mf(m)
    sec = max(0.45, dur + 0.25)
    t = t_axis(sec)
    x = (np.sin(TAU * f * t) * np.exp(-t / 0.28) + 0.32 * np.sin(TAU * f * 3.93 * t) * np.exp(-t / 0.06)
         + 0.12 * np.sin(TAU * f * 9.2 * t) * np.exp(-t / 0.018))
    mallet = lowpass(white(sec), 2500) * np.exp(-t / 0.004) * 0.2
    return fade_out((x + mallet) * perc(sec, 0.0015, 1e9, 0.02), 0.02)


@cached
def i_bell(m, dur):
    f = mf(m)
    sec = max(0.8, dur + 0.5)
    return fm(f, sec, 3.5, 1.8, 0.08, 0.45, 0.001, 0.05) * 0.7 + glock(f * 2, sec) * 0.18


@cached
def i_pluck(m, dur):
    f = mf(m)
    sec = max(0.25, dur + 0.1)
    t = t_axis(sec)
    x = tvf(osc_square(f, sec, 0.5) + osc_saw(f * 1.003, sec), 400 + 3500 * np.exp(-t / 0.035), 1.5)
    return x * perc(sec, 0.002, 0.09, 0.02)


@cached
def i_stab(chord, dur, kind="organ"):
    freqs = [mf(m) for m in chord]
    if kind == "clav":
        sec = dur + 0.04
        t = t_axis(sec)
        x = sum(tvf(osc_square(f, sec, 0.22), 600 + 3800 * np.exp(-t / 0.03), 3.0, "bp") for f in freqs)
        return x * perc(sec, 0.001, 0.07, 0.02) / len(freqs) ** 0.7
    if kind == "brass":
        sec = dur + 0.08
        return mix(*[brass(f, sec, 1.2, 0.0, 0.006, 0.06) for f in freqs]) / len(freqs) ** 0.7
    if kind == "power":
        sec = dur + 0.03
        t = t_axis(sec)
        x = sum(osc_saw(f, sec) + osc_saw(f * 1.008, sec) for f in freqs)
        x = drive_os(tvf(x, 900 + 2600 * np.exp(-t / 0.06), 1.0) * 0.8, 4.0)
        return lowpass(x, 4200) * note_env(dur, 0.002, 0.1, 0.75, 0.03)[0][: N(sec)] / 1.6
    sec = dur + 0.06
    t = t_axis(sec)
    x = sum(osc_sine(f, sec) + 0.5 * osc_sine(f * 2, sec) + 0.25 * osc_sine(f * 4, sec) for f in freqs)
    return x * perc(sec, 0.003, 0.08, 0.03) / len(freqs) ** 0.7


@cached
def i_pad(chord, dur, kind="saw"):
    freqs = [mf(m) for m in chord]
    if kind == "choir":
        return choir(freqs, dur + 0.4, "a", 0.3, 0.4, 1.0, 2)
    if kind == "strings":
        return supersaw(freqs, dur + 0.25, 1800, 0.12, 0.25, 0.006)
    return supersaw(freqs, dur + 0.4, 1100, 0.2, 0.4, 0.01)


@cached
def i_strings_stacc(m, dur):
    f = mf(m)
    sec = dur + 0.06
    x = sum(osc_saw(f * (1 + d), sec) for d in (-0.006, 0.0, 0.006))
    return lowpass(x, 2600) * perc(sec, 0.006, 0.07, 0.02) / 2


def chord_m(names):
    return tuple(note_midi(n) for n in names)


# --- day theme -------------------------------------------------------------------------------

DAY_CHORDS = [("C3", "E3", "G3"), ("B2", "D3", "G3"), ("A2", "C3", "E3"), ("A2", "C3", "F3"),
              ("C3", "E3", "G3"), ("B2", "D3", "G3"), ("A2", "C3", "F3"), ("B2", "D3", "G3"),
              ("A2", "C3", "F3"), ("B2", "D3", "G3"), ("B2", "E3", "G3"), ("A2", "C3", "E3"),
              ("A2", "D3", "F3"), ("C3", "E3", "G3"), ("A2", "C3", "F3"), ("B2", "D3", "G3")]
DAY_ROOTS = ["C2", "G1", "A1", "F1", "C2", "G1", "F1", "G1", "F1", "G1", "E1", "A1", "D2", "C2", "F1", "G1"]
DAY_MELODY = [
    "C5 . E5 G5 . C6 . G5 A5 . G5 . E5 - . .",
    "D5 . G5 B5 . D6 . B5 C6 . B5 . G5 - . D5",
    "E5 . A5 C6 . E6 . C6 D6 . C6 . A5 - . .",
    "F5 . E5 . D5 . C5 . A4 - - . C5 . D5 .",
    "C5 . E5 G5 . C6 . G5 A5 . G5 . E5 - . .",
    "D5 . G5 B5 . D6 . B5 C6 . D6 . E6 - . .",
    "F6 - E6 . D6 . C6 . A5 . C6 . D6 - . .",
    "B5 . G5 . D5 . G5 . B5 - - - . . . .",
    "A5 . A5 . . A5 . G5 A5 . C6 . . A5 . .",
    "B5 . B5 . . B5 . A5 B5 . D6 . . B5 . .",
    "G5 . G5 . . G5 . E5 G5 . B5 . . G5 . .",
    "A5 . C6 . E6 - . . D6 . C6 . A5 - . .",
    "F5 . F5 . . F5 . E5 F5 . A5 . . F5 . .",
    "G5 . G5 . . G5 . F5 E5 . D5 . C5 - . .",
    "A5 . G5 . F5 . E5 . F5 . G5 . A5 . B5 .",
    "D6 . B5 . G5 . F5 . D5 . . . B4 . . .",
]


def song_day():
    s = Song(126, 16, swing=0.22)
    s.notes("lead", 0, DAY_MELODY, i_lead_pluck, 0.5)
    s.notes("lead2", 8, DAY_MELODY[8:], lambda m, d: i_marimba(m + 12, d), 0.25)
    for b, root in enumerate(DAY_ROOTS):
        r = note_midi(root)
        pat = [(0, 0), (2, 12), (5, 0), (7, 12), (8, 0), (10, 12), (12, 7), (14, 12)]
        if b % 4 == 3:
            pat = [(0, 0), (2, 12), (5, 0), (7, 12), (8, 0), (10, 7), (12, 10), (13, 11), (14, 12)]
        for st, iv in pat:
            s.put("bass", i_bass_bouncy(r + iv, round(s.step * 1.4, 3)), s.time(b, st), 0.8)
        ch = chord_m(DAY_CHORDS[b])
        for st in (2, 6, 10, 14):
            s.put("keys", i_stab(tuple(m + 12 for m in ch), round(s.step * 1.2, 3), "organ"), s.time(b, st), 0.28)
        if b >= 8:
            arp = [ch[0], ch[1], ch[2], ch[1] + 12, ch[2], ch[1], ch[0] + 12, ch[1]]
            for k in range(8):
                s.put("arp", i_marimba(arp[k] + 24, 0.1), s.time(b, k * 2 + 1), 0.16)
    s.hits("drums", 0, 16, "X.......x.o.....", lambda: i_kick("punch"), 0.95)
    s.hits("drums", 0, 16, "....X.......X...", lambda: i_snare("tight"), 0.55)
    s.hits("drums", 8, 8, "....x.......x...", i_clap, 0.35)
    s.hits("drums", 0, 16, "x.o.x.o.x.o.x.o.", lambda: i_hat(False), 0.22)
    for b in range(0, 16, 2):
        s.put("drums", i_hat(True), s.time(b + 1, 14), 0.18)
    for b in (0, 8):
        s.put("drums", i_crash(), s.time(b, 0), 0.3)
    for b in (7, 15):
        for k, st in enumerate((12, 13, 14, 15)):
            s.put("drums", i_snare("tight"), s.time(b, st), 0.18 + 0.08 * k)
    for k, (st, f) in enumerate(((8, 220), (10, 180), (12, 140), (14, 110))):
        s.put("drums", i_tom(f), s.time(15, st), 0.45)
    lead = s.get("lead") + s.get("lead2")
    lead = lead + circ_delay(lead, s.step * 3, 0.28, 3, 2500) * 0.5
    harm = s.get("keys") + s.get("arp")
    wet = circ_reverb(lead * 0.6 + harm * 0.6 + s.get("drums") * 0.12, 1.1, 3500)
    return master_loop(mixdown("day", lead=lead * 1.0, harm=harm * 1.0, bass=s.get("bass") * 0.62,
                               drums=s.get("drums") * 0.85, wet=wet * 0.16))


# --- night theme ------------------------------------------------------------------------------

NIGHT_CHORDS = [("A2", "C3", "E3"), ("A2", "C3", "E3"), ("F2", "A2", "C3"), ("G2", "B2", "D3"),
                ("A2", "C3", "E3"), ("A2", "C3", "E3"), ("D2", "F2", "A2"), ("E2", "G#2", "B2"),
                ("A2", "C3", "E3"), ("F2", "A2", "C3"), ("C3", "E3", "G3"), ("G2", "B2", "D3"),
                ("D2", "F2", "A2"), ("F2", "A2", "C3"), ("E2", "G#2", "B2"), ("E2", "G#2", "B2")]
NIGHT_MELODY = [
    "E5 - - . A4 . . . C5 . D5 . E5 - . .",
    "D5 - C5 - B4 - - . A4 . . . . . . .",
    "F5 - - . C5 . . . F5 . G5 . A5 - . .",
    "G5 - F5 - E5 - D5 - B4 - - . . . . .",
    "E5 - - . A5 . . . G5 . E5 . C5 - . .",
    "D5 . E5 . C5 . B4 . A4 - - - . . . .",
    "F5 - A5 - D6 - - . C6 . A5 . F5 . . .",
    "E5 - - - G#5 - - - B5 - - - . . . .",
    "A5 - - . E5 . . . A5 . B5 . C6 - . .",
    "C6 - A5 - F5 - - . E5 . F5 . A5 - . .",
    "G5 - - . E5 . . . G5 . A5 . G5 - . .",
    "G5 - F5 - D5 - - . B4 . C5 . D5 - . .",
    "F5 - - . D5 . . . F5 . G5 . A5 - . .",
    "A5 - G5 - F5 - E5 - C5 - - . . . . .",
    "E5 - - . G#5 . . . B5 . . . D6 - . .",
    "C6 . B5 . A5 . G#5 . F5 . E5 . D5 . B4 .",
]


def song_night():
    s = Song(138, 16)
    s.notes("lead", 0, NIGHT_MELODY, i_lead_dark, 0.42)
    kicks = []
    for b in range(16):
        ch = chord_m(NIGHT_CHORDS[b])
        root = ch[0] - 12
        while mf(root) > 70:
            root -= 12
        for st in range(16):
            iv = 12 if st in (6, 14) else 0
            s.put("bass", i_bass_drive(root + iv, round(s.step * 0.8, 3)), s.time(b, st), 0.55 if st % 4 else 0.75)
        arp = [0, 2, 1, 2, 0, 2, 1, 2, 0, 2, 1, 2, 0, 1, 2, 1]
        for st, k in enumerate(arp):
            s.put("arp", i_pluck(ch[k] + 24 + (12 if st in (4, 12) and k == 0 else 0), round(s.step * 0.6, 3)), s.time(b, st), 0.16)
        s.put("pad", i_pad(tuple(m + 12 for m in ch), round(s.step * 16, 3), "saw"), s.time(b, 0), 0.32)
        if b >= 8:
            for st in (0, 3, 6, 8, 11, 14):
                s.put("strings", i_strings_stacc(ch[(st // 3) % 3] + 24, round(s.step * 1.1, 3)), s.time(b, st), 0.2)
        for st in (0, 6, 8, 11):
            kicks.append(s.time(b, st))
    s.hits("drums", 0, 16, "X.....x.X..x....", lambda: i_kick("deep"), 0.95)
    s.hits("drums", 0, 16, "....X..o....X.o.", lambda: i_snare("std"), 0.5)
    s.hits("drums", 0, 16, "xoXoxoXoxoXoxoXo", lambda: i_hat(False), 0.16)
    for b in (0, 8):
        s.put("drums", i_crash(), s.time(b, 0), 0.32)
    for b in (3, 7, 11, 15):
        for k, (st, f) in enumerate(((12, 200), (13, 170), (14, 140), (15, 115))):
            s.put("drums", i_tom(f), s.time(b, st), 0.4)
    rise = riser(s.step * 16, 300, 7000)
    s.put("fx", rise, s.time(15, 0), 0.12)
    pm = pump(s, kicks, 0.55, 0.12)
    lead = s.get("lead")
    lead = lead + circ_delay(lead, s.step * 3, 0.3, 4, 2200) * 0.55
    pad = (s.get("pad") + s.get("strings")) * pm
    wet = circ_reverb(lead * 0.5 + pad * 0.6 + s.get("arp") * 0.4 + s.get("drums") * 0.1, 1.5, 3000)
    return master_loop(mixdown("night", lead=lead * 0.95, pad=pad * 1.0, arp=s.get("arp") * 0.8,
                               bass=s.get("bass") * pm * 0.85, drums=s.get("drums") * 0.72, fx=s.get("fx"),
                               wet=wet * 0.2))


# --- boss theme -------------------------------------------------------------------------------

BOSS_LEAD = [
    "A5 - - - G#5 - A5 - B5 - C6 - B5 - A5 -",
    "C6 - - - B5 - A5 - G#5 - - - E5 - - -",
    "G5 - - - F5 - E5 - F5 - G5 - A5 - G5 -",
    "D#5 - - - F#5 - - - B5 - - - A5 - G#5 -",
    "A5 - E6 - D6 - C6 - B5 - A5 - G#5 - A5 -",
    "F5 - A5 - C6 - F6 - E6 - - - C6 - - -",
    "D6 - C6 - A5 - F#5 - A5 - C6 - D6 - - -",
    "D#6 - - - B5 - - - F#5 - - - D#5 - - -",
]
BOSS_B_CHORDS = [("A2", "C3", "E3"), ("F2", "A2", "C3"), ("C3", "E3", "G3"), ("B2", "D#3", "F#3"),
                 ("A2", "C3", "E3"), ("F2", "A2", "C3"), ("D3", "F#3", "A3"), ("B2", "D#3", "F#3")]
BOSS_C_CHORDS = [("E3", "G3", "B3"), ("F3", "A3", "C4"), ("E3", "G3", "B3"), ("D3", "F#3", "A3"),
                 ("C3", "E3", "G3"), ("D3", "F#3", "A3"), ("B2", "D#3", "F#3"), ("B2", "D#3", "F#3")]
BOSS_BELLS = [
    "E5 - - - - - - - B5 - - - - - - -",
    "C6 - - - - - - - A5 - - - - - - -",
    "G5 - - - - - - - B5 - - - - - - -",
    "A5 - - - F#5 - - - D5 - - - - - - -",
    "E5 - - - G5 - - - C6 - - - - - - -",
    "D6 - - - C6 - - - A5 - - - - - - -",
    "B5 - - - A5 - - - F#5 - - - D#5 - - -",
    "B4 - - - - - - - . . . . . . . .",
]


def song_boss():
    s = Song(168, 24)
    riff_roots = ["E1", "E1", "F1", "E1", "E1", "E1", "C2", "B1"]
    chug = [(0, 0), (2, 0), (3, 0), (5, 0), (6, 12), (8, 0), (10, 0), (11, 3), (12, 0), (14, 1)]
    kicks = []
    # A: riff (bars 0-7) and B: lead over the riff (8-15)
    for b in range(16):
        r = note_midi(riff_roots[b % 8]) + 12
        for st, iv in chug:
            s.put("bass", i_bass_boss(r + iv, round(s.step * 0.9, 3)), s.time(b, st), 0.62)
        pc = (r + 12, r + 19, r + 24)
        for st in (0, 3, 6, 10):
            s.put("gtr", i_stab(pc, round(s.step * (2.6 if st == 10 else 1.6), 3), "power"), s.time(b, st), 0.3)
        if b >= 8:
            ch = chord_m(BOSS_B_CHORDS[b - 8])
            s.put("pad", i_pad(tuple(m + 12 for m in ch), round(s.step * 16, 3), "strings"), s.time(b, 0), 0.32)
    s.notes("lead", 8, BOSS_LEAD, i_lead_siren, 0.38)
    s.hits("drums", 0, 16, "X.x.X.x.X.x.X.x.", lambda: i_kick("boss"), 0.85)
    s.hits("drums", 0, 16, "....X.......X...", lambda: i_snare("fat"), 0.6)
    s.hits("drums", 0, 16, "x.x.x.x.x.x.x.x.", lambda: i_hat(False), 0.2)
    for b in range(16):
        for st in range(0, 16, 2):
            kicks.append(s.time(b, st))
        if b % 4 == 3:
            for st in (12, 13, 14, 15):
                s.put("drums", i_kick("boss"), s.time(b, st), 0.6)
                kicks.append(s.time(b, st))
    for b in (0, 4, 8, 12):
        s.put("drums", i_crash(), s.time(b, 0), 0.34)
    # C: half-time breakdown with choir (16-23)
    for k in range(8):
        b = 16 + k
        ch = chord_m(BOSS_C_CHORDS[k])
        s.put("choir", i_pad(ch, round(s.step * 16, 3), "choir"), s.time(b, 0), 0.5)
        s.put("bass", i_bass_boss(ch[0] - 12, round(s.step * 7.5, 3)), s.time(b, 0), 0.6)
        s.put("bass", i_bass_boss(ch[0] - 12, round(s.step * 3.5, 3)), s.time(b, 8), 0.5)
        s.put("bass", i_bass_boss(ch[0], round(s.step * 3.5, 3)), s.time(b, 12), 0.45)
        s.put("drums", i_kick("boss"), s.time(b, 0), 0.9)
        s.put("drums", i_kick("boss"), s.time(b, 10), 0.6)
        s.put("drums", i_snare("fat"), s.time(b, 8), 0.65)
        kicks += [s.time(b, 0), s.time(b, 10)]
        for st in range(0, 16, 4):
            s.put("drums", i_hat(False), s.time(b, st + 2), 0.18)
        s.put("drums", timpani_c(ch[0] - 12), s.time(b, 0), 0.4)
    s.notes("bells", 16, BOSS_BELLS, i_bell, 0.3)
    s.put("drums", i_crash(), s.time(16, 0), 0.4)
    for k in range(16):  # snare roll into the loop start
        s.put("drums", i_snare("tight"), s.time(23, k), 0.08 + 0.4 * (k / 15) ** 1.5)
    s.put("fx", riser(s.step * 16, 200, 8000), s.time(23, 0), 0.16)
    pm = pump(s, kicks, 0.35, 0.08)
    lead = s.get("lead")
    lead = lead + circ_delay(lead, s.step * 3, 0.22, 3, 2500) * 0.45
    pads = s.get("pad") * pm + s.get("choir")
    wet = circ_reverb(lead * 0.45 + pads * 0.6 + s.get("bells") * 0.8 + s.get("drums") * 0.12, 1.6, 3000)
    return master_loop(mixdown("boss", lead=lead * 0.75, pads=pads * 1.0, bells=s.get("bells") * 0.8,
                               gtr=s.get("gtr") * 1.9, bass=s.get("bass") * pm * 1.2, drums=s.get("drums") * 0.6,
                               fx=s.get("fx"), wet=wet * 0.2))


@cached
def timpani_c(m):
    return timpani(mf(m), 1.4)


# --- menu theme -------------------------------------------------------------------------------

MENU_CHORDS = [("G3", "B3", "D4"), ("E3", "G3", "B3"), ("C3", "E3", "G3"), ("D3", "F#3", "A3"),
               ("G3", "B3", "D4"), ("E3", "G3", "B3"), ("C3", "E3", "G3"), ("D3", "F#3", "A3"),
               ("C3", "E3", "G3"), ("D3", "F#3", "A3"), ("B2", "D3", "F#3"), ("E3", "G3", "B3"),
               ("A2", "C3", "E3"), ("D3", "F#3", "A3"), ("G3", "B3", "D4"), ("D3", "F#3", "A3")]
MENU_ROOTS = ["G1", "E1", "C2", "D2", "G1", "E1", "C2", "D2", "C2", "D2", "B1", "E1", "A1", "D2", "G1", "D2"]
MENU_MELODY = [
    "G5 . . D5 . . G5 . A5 . B5 . A5 . G5 .",
    "E5 . . B4 . . E5 . F#5 . G5 . F#5 . E5 .",
    "C5 . . E5 . . G5 . C6 . B5 . A5 . G5 .",
    "F#5 . . . D5 . . . A5 - - . . . . .",
    "G5 . . D5 . . G5 . A5 . B5 . A5 . G5 .",
    "E5 . . B4 . . E5 . F#5 . G5 . B5 . E6 .",
    "D6 . C6 . B5 . A5 . G5 . E5 . G5 . A5 .",
    "F#5 - - . . . D5 . E5 . F#5 . A5 . . .",
    "G5 . E5 . G5 . C6 . . . B5 . . . G5 .",
    "A5 . F#5 . A5 . D6 . . . C6 . . . A5 .",
    "B5 . F#5 . B5 . D6 . . . B5 . . . F#5 .",
    "G5 . E5 . G5 . B5 . . . A5 . G5 . E5 .",
    "C6 . . A5 . . E5 . C6 . B5 . A5 . E5 .",
    "F#5 . . A5 . . D6 . C6 . A5 . F#5 . D5 .",
    "G5 . B5 . D6 . G6 . . . D6 . B5 . G5 .",
    "A5 - - . . . F#5 . A5 . . . D5 . . .",
]


def song_menu():
    s = Song(116, 16, swing=0.2)
    s.notes("lead", 0, MENU_MELODY, i_marimba, 0.55)
    s.notes("lead2", 0, MENU_MELODY, lambda m, d: i_bell(m + 12, d), 0.1)
    for b, root in enumerate(MENU_ROOTS):
        r = note_midi(root) + 12
        pat = [(0, 0, 2), (3, 12, 1), (6, 0, 1), (7, 0, 1), (10, 12, 1), (12, 7, 1), (14, 0, 2)]
        if b % 2 == 1:
            pat = [(0, 0, 2), (3, 12, 1), (6, 0, 1), (8, 7, 1), (10, 12, 1), (11, 10, 1), (13, 12, 1), (14, 7, 2)]
        for st, iv, ln in pat:
            s.put("bass", i_bass_funk(r + iv, round(s.step * ln * 0.85, 3)), s.time(b, st), 0.75)
        ch = chord_m(MENU_CHORDS[b])
        for st in (2, 6, 10, 14):
            s.put("keys", i_stab(tuple(m + 12 for m in ch), round(s.step * 0.9, 3), "clav"), s.time(b, st), 0.3)
        if b >= 8:
            s.put("pad", i_pad(tuple(m + 12 for m in ch), round(s.step * 16, 3), "strings"), s.time(b, 0), 0.16)
    s.hits("drums", 0, 16, "X......x..x.....", lambda: i_kick("punch"), 0.9)
    s.hits("drums", 0, 16, "....X.......X...", lambda: i_snare("tight"), 0.4)
    s.hits("drums", 0, 16, "....x.......x...", i_clap, 0.35)
    s.hits("drums", 0, 16, "xoxoxoxoxoxoxoxo", i_shaker, 0.3)
    s.hits("drums", 0, 16, "..............x.", lambda: i_hat(True), 0.14)
    for b in (0, 8):
        s.put("drums", i_crash(), s.time(b, 0), 0.25)
    for k, st in enumerate((8, 10, 12, 13, 14, 15)):
        s.put("drums", i_snare("tight"), s.time(15, st), 0.15 + 0.06 * k)
    lead = s.get("lead") + s.get("lead2")
    lead = lead + circ_delay(lead, s.step * 3, 0.25, 3, 3000) * 0.4
    wet = circ_reverb(lead * 0.6 + s.get("keys") * 0.4 + s.get("pad") * 0.6 + s.get("drums") * 0.1, 1.2, 3500)
    return master_loop(mixdown("menu", lead=lead * 0.9, keys=s.get("keys") * 3.2, pad=s.get("pad") * 1.6,
                               bass=s.get("bass") * 0.72, drums=s.get("drums") * 0.85, wet=wet * 0.17))



# --- siege theme (v0.7: nights with raid waves) ------------------------------------------------

@cached
def i_lead_brass(m, dur):
    return brass(mf(m), dur + 0.08, 1.35, 0.007, 0.012, 0.07)


@cached
def i_hey(var=0):
    """A bunch of mushrooms shouting 'HEY!'"""
    sec = 0.32
    x = np.zeros(N(sec))
    for i in range(6):
        t = t_axis(sec)
        f0 = rng.uniform(170, 300) * (1 + 0.15 * np.exp(-t / 0.05)) * (1 - 0.1 * t / sec)
        vv = voice([("h", 0.04, 0.0, 0.6), ("e", 0.16, 1.0, 0.15), ("i", 0.12, 0.8, 0.1)], f0,
                   scale=rng.uniform(1.0, 1.3), breath=0.2, growl=0.3)
        o = N(rng.uniform(0, 0.015))
        x[o:] += vv[: len(x) - o] * rng.uniform(0.6, 1.0)
    return drive_os(x / 3, 1.8) * lin_env(sec, (0, 0), (0.02, 1), (0.16, 0.8), (sec, 0))


SIEGE_CHORDS = [("D3", "F3", "A3"), ("D3", "F3", "A3"), ("Bb2", "D3", "F3"), ("C3", "E3", "G3"),
                ("D3", "F3", "A3"), ("D3", "F3", "A3"), ("Bb2", "D3", "F3"), ("A2", "C#3", "E3"),
                ("G2", "Bb2", "D3"), ("Bb2", "D3", "F3"), ("C3", "E3", "G3"), ("D3", "F3", "A3"),
                ("G2", "Bb2", "D3"), ("Bb2", "D3", "F3"), ("A2", "C#3", "E3"), ("A2", "C#3", "E3")]
SIEGE_MELODY = [
    "D5 - . D5 F5 - D5 . A5 - - . G5 - F5 .",
    "E5 - . F5 E5 - D5 . C5 - D5 . A4 - - .",
    "D5 - . D5 F5 - D5 . Bb5 - - . A5 - G5 .",
    "A5 - . G5 F5 - E5 . G5 - - - . . . .",
    "D5 - . D5 F5 - D5 . A5 - - . G5 - F5 .",
    "E5 - . F5 G5 - A5 . C6 - - . A5 - . .",
    "Bb5 - A5 - G5 - F5 - G5 - A5 - Bb5 - . .",
    "A5 - - - C#6 - - - E6 - - - . . . .",
    "G5 - - . D6 - - . Bb5 - A5 - G5 - . .",
    "F5 - - . Bb5 - - . D6 - C6 - Bb5 - . .",
    "E5 - - . G5 - - . C6 - Bb5 - A5 - G5 -",
    "A5 - - - - - . . D5 . F5 . A5 . D6 .",
    "Bb5 - - . A5 - - . G5 - - . D6 - - .",
    "D6 - C6 - Bb5 - A5 - Bb5 - C6 - D6 - . .",
    "E6 - - . C#6 - - . A5 - - . E5 - - .",
    "A5 - G5 - F5 - E5 - C#5 - D5 - E5 - . .",
]


def song_siege():
    """D minor war march at 152 BPM: galloping bass, taiko + march snare, power
    chords, a plucky hook (A) that turns into heroic brass (B), 'HEY!' shouts."""
    s = Song(152, 16)
    s.notes("lead", 0, SIEGE_MELODY[:8], i_lead_pluck, 0.42)
    s.notes("brass", 4, SIEGE_MELODY[4:8], i_lead_brass, 0.14, transpose=-12)
    s.notes("brass", 8, SIEGE_MELODY[8:], i_lead_brass, 0.34)
    s.notes("lead", 8, SIEGE_MELODY[8:], i_lead_pluck, 0.16, transpose=12)
    gallop = (0, 2, 3, 4, 6, 7, 8, 10, 11, 12, 14, 15)
    kicks = []
    for b in range(16):
        ch = chord_m(SIEGE_CHORDS[b])
        root = ch[0] - 12
        while mf(root) > 75:
            root -= 12
        for st in gallop:
            iv = 12 if b % 2 == 1 and st in (6, 7, 14, 15) else 0
            ln = 1.6 if st % 4 == 0 else 0.8
            s.put("bass", i_bass_drive(root + iv, round(s.step * ln, 3)), s.time(b, st), 0.75 if st % 4 == 0 else 0.5)
        pc = (root + 12, root + 19, root + 24)
        for st, ln in ((0, 2.6), (3, 1.4), (6, 1.4), (8, 2.6), (11, 1.4), (14, 1.4)):
            s.put("gtr", i_stab(pc, round(s.step * ln, 3), "power"), s.time(b, st), 0.2)
        if b >= 8:
            arp = (0, 1, 2, 1)
            for st in range(16):
                s.put("strings", i_strings_stacc(ch[arp[st % 4]] + 24, round(s.step * 0.7, 3)), s.time(b, st),
                      0.17 if st % 4 == 0 else 0.11)
            s.put("pad", i_pad(tuple(m + 12 for m in ch), round(s.step * 16, 3), "strings"), s.time(b, 0), 0.22)
        elif b % 2 == 1:
            s.put("stabs", i_stab(tuple(m + 12 for m in ch), round(s.step * 1.5, 3), "brass"), s.time(b, 14), 0.3)
        kicks += [s.time(b, 0), s.time(b, 8), s.time(b, 10)]
    s.hits("drums", 0, 16, "X.......X.x.....", lambda: i_kick("deep"), 0.95)
    s.hits("drums", 0, 16, "....X..o....X..o", lambda: i_snare("fat"), 0.45)
    s.hits("drums", 0, 16, "x.x.x.x.x.x.x.x.", lambda: i_hat(False), 0.16)
    s.hits("drums", 0, 16, "X..x..x.X..x..x.", lambda: i_tom(95), 0.26)  # taiko 3-3-2
    for b in (0, 8):
        s.put("drums", i_crash(), s.time(b, 0), 0.32)
    for b in (3, 11):
        s.put("drums", i_hat(True), s.time(b, 14), 0.2)
    for b in (7, 15):  # march-snare roll + 'HEY! HEY!'
        for k, st in enumerate((8, 9, 10, 11)):
            s.put("drums", i_snare("tight"), s.time(b, st), 0.12 + 0.06 * k)
        s.put("vox", i_hey(0), s.time(b, 12), 0.5)
        s.put("vox", i_hey(1), s.time(b, 14), 0.55)
    for st, f in ((12, 210), (13, 175), (14, 140), (15, 110)):
        s.put("drums", i_tom(f), s.time(15, st), 0.42)
    s.put("fx", riser(s.step * 16, 300, 7000), s.time(15, 0), 0.1)
    pm = pump(s, kicks, 0.4, 0.1)
    lead = s.get("lead")
    lead = lead + circ_delay(lead, s.step * 3, 0.25, 3, 2500) * 0.45
    brass_ = s.get("brass") + s.get("stabs")
    pads = (s.get("pad") + s.get("strings")) * pm
    wet = circ_reverb(lead * 0.5 + brass_ * 0.5 + pads * 0.6 + s.get("vox") * 0.5 + s.get("drums") * 0.12, 1.4, 3000)
    return master_loop(mixdown("siege", lead=lead * 0.9, brass=brass_ * 0.9, pads=pads * 1.0, gtr=s.get("gtr") * 1.5,
                               bass=s.get("bass") * pm * 0.85, drums=s.get("drums") * 0.75, vox=s.get("vox") * 0.8,
                               fx=s.get("fx"), wet=wet * 0.18))


MUSIC = {"day": song_day, "night": song_night, "boss": song_boss, "menu": song_menu, "siege": song_siege}


# =============================================================================
# Files, checks, report
# =============================================================================

def write_wav(path, x, loop=False):
    data = np.clip(np.round(np.asarray(x) * 32767), -32768, 32767).astype("<i2").tobytes()
    fmt = struct.pack("<HHIIHH", 1, 1, SR, SR * 2, 2, 16)
    chunks = [b"fmt " + struct.pack("<I", len(fmt)) + fmt]
    if loop:  # RIFF sampler chunk: one forward loop over the whole file
        frames = len(data) // 2
        smpl = struct.pack("<9I", 0, 0, int(1e9 / SR), 60, 0, 0, 0, 1, 0) + struct.pack("<6I", 0, 0, 0, frames, 0, 0)
        chunks.append(b"smpl" + struct.pack("<I", len(smpl)) + smpl)
    chunks.append(b"data" + struct.pack("<I", len(data)) + data + (b"\0" if len(data) % 2 else b""))
    body = b"WAVE" + b"".join(chunks)
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "wb") as f:
        f.write(b"RIFF" + struct.pack("<I", len(body)) + body)


def read_wav(path):
    with open(path, "rb") as f:
        raw = f.read()
    assert raw[:4] == b"RIFF" and raw[8:12] == b"WAVE", path
    pos = 12
    data, loop = None, None
    while pos + 8 <= len(raw):
        cid, size = raw[pos: pos + 4], struct.unpack("<I", raw[pos + 4: pos + 8])[0]
        body = raw[pos + 8: pos + 8 + size]
        if cid == b"data":
            data = np.frombuffer(body, "<i2").astype(float) / 32768.0
        elif cid == b"smpl" and size >= 60:
            loop = struct.unpack("<6I", body[36:60])[2:4]
        pos += 8 + size + (size & 1)
    return data, loop


def finish_sfx(x):
    x = np.nan_to_num(np.asarray(x, dtype=float))
    x = highpass(x, 25, 1)
    # trim silent tail (below -66 dB of the peak)
    m = np.max(np.abs(x)) or 1.0
    loud = np.nonzero(np.abs(x) > m * 10 ** (-66 / 20))[0]
    if len(loud):
        x = x[: min(len(x), loud[-1] + N(0.01))]
    x = x / m * 1.12
    x = fade_in(x, 0.0008)
    x = fade_out(x, 0.008)
    return soft_limit(x)


def make_sfx(names=None):
    for name, (fn, _target, variants) in SOUNDS.items():
        if names and name not in names:
            continue
        for v in range(variants):
            reseed(name if v == 0 else "%s_%d" % (name, v + 1))
            x = finish_sfx(fn(v))
            fname = name if v == 0 else "%s_%d" % (name, v + 1)
            write_wav(os.path.join(SFX_DIR, fname + ".wav"), x)
            print("wrote sfx/%s.wav  %.2fs" % (fname, len(x) / SR))


def make_music(names=None):
    for name, fn in MUSIC.items():
        if names and name not in names:
            continue
        reseed("music_" + name)
        for c in _CACHES:
            c.cache_clear()
        x = fn()
        write_wav(os.path.join(MUSIC_DIR, name + ".wav"), x, loop=True)
        print("wrote music/%s.wav  %.2fs" % (name, len(x) / SR))


def update_trims(levels):
    """Rewrites the generated TRIM table in audio.gd."""
    if not os.path.exists(AUDIO_GD):
        return
    with open(AUDIO_GD) as f:
        src = f.read()
    begin = "# [make_sounds TRIM begin]"
    end = "# [make_sounds TRIM end]"
    if begin not in src or end not in src:
        print("NOTE: TRIM markers not found in audio.gd, table not updated")
        return
    items = ["&\"%s\": %.1f" % (k, levels[k]) for k in sorted(levels)]
    lines, line = [], "\t"
    for it in items:
        if len(line) + len(it) + 2 > 96:
            lines.append(line.rstrip())
            line = "\t"
        line += it + ", "
    lines.append(line.rstrip())
    table = ("%s (generated by tools/make_sounds.py: target loudness - measured; don't edit by hand)\n"
             "const TRIM := {\n%s\n}\n%s" % (begin, "\n".join(lines), end))
    new = re.sub(re.escape(begin) + r".*?" + re.escape(end), lambda _: table, src, flags=re.S)
    if new != src:
        with open(AUDIO_GD, "w") as f:
            f.write(new)
        print("updated TRIM table in scripts/autoload/audio.gd")


def report():
    ok = True
    print("\n== SFX  (peak <= 0.90, loudness = K-weighted 150 ms peak, eff = loudness + trim)")
    print("%-18s %6s %6s %8s %7s %7s  %s" % ("name", "sec", "peak", "loud dB", "trim", "eff", "flags"))
    trims = {}
    for name, (fn, target, variants) in sorted(SOUNDS.items()):
        louds = []
        for v in range(variants):
            fname = name if v == 0 else "%s_%d" % (name, v + 1)
            path = os.path.join(SFX_DIR, fname + ".wav")
            if not os.path.exists(path):
                print("%-18s MISSING" % fname)
                ok = False
                continue
            x, _ = read_wav(path)
            flags = []
            if not np.all(np.isfinite(x)):
                flags.append("NaN")
            pk = np.max(np.abs(x))
            if pk > 0.9:
                flags.append("PEAK")
            if abs(x[0]) > 0.02 or abs(x[-1]) > 0.02:
                flags.append("EDGE-CLICK")
            lo = loudness(x)
            louds.append(lo)
            ok = ok and not flags
            if v == 0:
                first = (fname, len(x) / SR, pk, lo, flags)
        if louds:
            trim = round(target - float(np.mean(louds)), 1)
            trims[name] = trim
            fname, sec, pk, lo, flags = first
            print("%-18s %6.2f %6.2f %8.1f %7.1f %7.1f  %s" % (name + ("" if variants == 1 else " x%d" % variants),
                                                             sec, pk, lo, trim, lo + trim, " ".join(flags)))
    print("\n== Music  (peak <= 0.90, integrated K-loudness within 0.5 dB, seam jump <= p99 step)")
    print("%-8s %6s %6s %8s %8s %8s %8s %s" % ("track", "sec", "peak", "rms dB", "K dB", "seam", "p99", "flags"))
    ks, rmss = [], []
    for name in MUSIC:
        path = os.path.join(MUSIC_DIR, name + ".wav")
        if not os.path.exists(path):
            print("%-8s MISSING" % name)
            ok = False
            continue
        x, loop = read_wav(path)
        flags = []
        if not np.all(np.isfinite(x)):
            flags.append("NaN")
        pk = np.max(np.abs(x))
        if pk > 0.9:
            flags.append("PEAK")
        if len(x) / SR > 42:
            flags.append("TOO-LONG")
        if loop != (0, len(x)):
            flags.append("NO-LOOP-CHUNK")
        d = np.abs(np.diff(x))
        p99 = np.percentile(d, 99)
        seam = abs(x[0] - x[-1])
        if seam > max(p99, 0.01):
            flags.append("SEAM-CLICK")
        # the seam must also not change the spectrum: compare 20 ms around it with the rest
        rms = 20 * np.log10(np.sqrt(np.mean(x ** 2)))
        k = integrated(x)
        ks.append(k)
        rmss.append(rms)
        ok = ok and not flags
        print("%-8s %6.2f %6.2f %8.1f %8.1f %8.4f %8.4f %s" % (name, len(x) / SR, pk, rms, k, seam, p99, " ".join(flags)))
    if ks:
        spread = max(ks) - min(ks)
        print("K-loudness spread %.2f dB, RMS spread %.2f dB" % (spread, max(rmss) - min(rmss)))
        if spread > 0.5:
            print("FAIL: music levels differ")
            ok = False
    return ok, trims


def spectrogram_sheet(outdir):
    """One PNG per file (log-frequency spectrogram) to eyeball the sounds."""
    from PIL import Image
    os.makedirs(outdir, exist_ok=True)
    files = sorted([os.path.join(SFX_DIR, f) for f in os.listdir(SFX_DIR) if f.endswith(".wav")]
                   + [os.path.join(MUSIC_DIR, f) for f in os.listdir(MUSIC_DIR) if f.endswith(".wav")])
    for path in files:
        x, _ = read_wav(path)
        hop, win = 128, 1024
        frames = max(1, (len(x) - win) // hop)
        w = np.hanning(win)
        spec = np.array([np.abs(np.fft.rfft(np.pad(x[i * hop: i * hop + win], (0, max(0, win - len(x[i * hop: i * hop + win])))) * w))
                         for i in range(frames)]).T
        freqs = np.fft.rfftfreq(win, 1 / SR)
        rows = 256
        target = np.geomspace(40, SR / 2, rows)
        img = np.array([np.interp(target, freqs, spec[:, c]) for c in range(spec.shape[1])]).T[::-1]
        db = 20 * np.log10(img + 1e-6)
        db = np.clip((db - (db.max() - 70)) / 70, 0, 1)
        im = Image.fromarray((db * 255).astype(np.uint8)).resize((min(1600, max(200, frames)), rows))
        im.save(os.path.join(outdir, os.path.basename(os.path.dirname(path)) + "_" + os.path.basename(path)[:-4] + ".png"))
    print("spectrograms in", outdir)


def tour_report(wav_path, log_path=None):
    """Levels of a recorded audio tour (tests/shots/b4_audio.gd) per moment."""
    import wave
    with wave.open(wav_path) as w:
        sr = w.getframerate()
        ch = w.getnchannels()
        x = np.frombuffer(w.readframes(w.getnframes()), "<i2").astype(float) / 32768.0
    if ch > 1:
        x = x.reshape(-1, ch).mean(axis=1)
    if sr != SR:  # the meter's filters assume SR
        x = np.interp(np.arange(int(len(x) * SR / sr)) * sr / SR, np.arange(len(x)), x)
    marks = []
    if log_path and os.path.exists(log_path):
        for line in open(log_path):
            m = re.match(r"TOUR\s+([\d.]+) (.*)", line.strip())
            if m:
                marks.append((float(m.group(1)), m.group(2)))
    marks.append((len(x) / SR, "(end)"))
    clip = int(np.sum(np.abs(x) > 0.995))
    print("tour: %.1f s, peak %.3f, samples at full scale: %d" % (len(x) / SR, np.max(np.abs(x)), clip))
    print("%7s %6s %8s %8s  %s" % ("t", "peak", "max dB", "mean dB", "moment"))
    for (t0, what), (t1, _) in zip(marks, marks[1:]):
        seg = x[N(t0): N(t1)]
        if len(seg) < N(0.2):
            continue
        y = kweight(seg) ** 2
        k = N(0.4)
        cs = np.concatenate([[0.0], np.cumsum(y)])
        mom = (cs[k:] - cs[:-k]) / k if len(y) > k else np.array([y.mean()])
        print("%7.2f %6.2f %8.1f %8.1f  %s" % (t0, np.max(np.abs(seg)), 10 * np.log10(mom.max() + 1e-12),
                                              10 * np.log10(y.mean() + 1e-12), what))
    return clip == 0


def main(argv):
    if "--tour" in argv:
        i = argv.index("--tour")
        rest = argv[i + 1:]
        return 0 if tour_report(rest[0], rest[1] if len(rest) > 1 else None) else 1
    names = [a for a in argv if not a.startswith("--")]
    sheet = None
    if "--sheet" in argv:
        i = argv.index("--sheet")
        sheet = argv[i + 1]
        names = [n for n in names if n != sheet]
    if "--report" not in argv:
        make_sfx(set(names) if names else None)
        make_music(set(names) if names else None)
    ok, trims = report()
    if trims and len(trims) == len(SOUNDS):
        update_trims(trims)
    if sheet:
        spectrogram_sheet(sheet)
    print("\nALL AUDIO CHECKS PASSED" if ok else "\nAUDIO CHECKS FAILED")
    return 0 if ok else 1


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
