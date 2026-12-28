#!/usr/bin/env python3
"""Synthesizes the Start and Stop sounds of Dark Roast: a breath of the steam wand. Needs only numpy.

Usage: python3 make_sounds.py OUT_DIR
Everything is computed here: no samples, no recordings, no generated music.
"""
import sys, wave
from pathlib import Path
import numpy as np

SR = 48000
rng = np.random.default_rng(7)  # fixed seed: the same files on every run
rng.standard_normal(13920)  # skips the noise other candidates used, so this is the exact steam that was chosen

# Loudest 50 ms, A-weighted, in dB below full scale. Low on purpose.
LEVEL = {"start": -37.0, "stop": -39.0}


def silence(sec): return np.zeros(int(sec * SR))


def put(buf, sig, at, gain=1.0):
    i = int(at * SR); n = min(len(sig), len(buf) - i)
    buf[i:i + n] += sig[:n] * gain


def attack(sig, ms):
    """Raised-cosine fade in. A hard edge would sound like a digital click."""
    n = max(2, int(ms / 1000 * SR)); s = sig.copy()
    s[:n] *= 0.5 - 0.5 * np.cos(np.pi * np.arange(n) / n)
    return s


def modes(parts, sec, attack_ms=1.5):
    """A struck object: sines that die at their own speed. parts = (Hz, gain, seconds to -60 dB)."""
    t = np.arange(int(sec * SR)) / SR
    return attack(sum(g * np.sin(2 * np.pi * f * t) * 10 ** (-3 * t / d) for f, g, d in parts), attack_ms)


def band(sig, lo, hi):
    """Soft band-pass, 12 dB per octave on each side."""
    n = len(sig) + SR // 4
    f = np.maximum(np.fft.rfftfreq(n, 1 / SR), 1e-3)
    return np.fft.irfft(np.fft.rfft(sig, n) / np.sqrt((1 + (lo / f) ** 4) * (1 + (f / hi) ** 4)), n)[:len(sig)]


def noise(sec, lo, hi):
    s = band(rng.standard_normal(int(sec * SR)), lo, hi)
    return s / np.sqrt(np.mean(s ** 2))


def puff(sec, lo, hi, rise, t60):
    t = np.arange(int(sec * SR)) / SR
    return noise(sec, lo, hi) * np.sin(np.pi / 2 * np.minimum(t / rise, 1)) ** 2 * 10 ** (-3 * np.maximum(t - rise, 0) / t60)


# A short breath of the steam wand over a warm note.
def steam_start():
    b = silence(.62); put(b, puff(.6, 900, 3200, .10, .38), 0, .30)
    put(b, modes([(587.3, 1, .5), (1174.7, .25, .3)], .5, 25), .07, .42)
    put(b, modes([(880, 1, .45), (1760, .15, .25)], .48, 25), .13, .34); return b

def steam_stop():
    b = silence(.42); put(b, puff(.3, 600, 1900, .012, .17), 0, .34)
    put(b, modes([(587.3, 1, .3), (293.7, .6, .3)], .4, 8), .05, .5); return b


PAIRS = {"steam": (steam_start, steam_stop)}


def a_weight(sig):
    n = len(sig) + SR // 4; f = np.fft.rfftfreq(n, 1 / SR); f2 = f ** 2
    a = 1.2589 * 12194 ** 2 * f2 ** 2 / ((f2 + 20.6 ** 2) * np.sqrt((f2 + 107.7 ** 2) * (f2 + 737.9 ** 2)) * (f2 + 12194 ** 2))
    return np.fft.irfft(np.fft.rfft(sig, n) * a, n)


def phone(sig):
    """A rough phone speaker: 24 dB per octave gone below 600 Hz. A model, not a measured iPhone."""
    n = len(sig) + SR // 4; f = np.maximum(np.fft.rfftfreq(n, 1 / SR), 1e-3)
    return np.fft.irfft(np.fft.rfft(sig, n) / np.sqrt(1 + (600 / f) ** 8), n)


def loudest(sig, sec=.05):
    p = np.convolve(a_weight(sig) ** 2, np.ones(int(sec * SR)) / int(sec * SR))
    return 10 * np.log10(p.max())


def finish(sig, level):
    n = int(.03 * SR); sig = sig - 0
    sig[-n:] *= 0.5 + 0.5 * np.cos(np.pi * np.arange(n) / n)
    return sig * 10 ** ((level - loudest(sig)) / 20)


def save(path, sig):
    """24 bit: at this level 16 bit would leave audible grain in the tail."""
    v = (sig * (2 ** 23 - 1)).round().astype("<i4")
    with wave.open(str(path), "wb") as w:
        w.setnchannels(1); w.setsampwidth(3); w.setframerate(SR)
        w.writeframes(v.view(np.uint8).reshape(-1, 4)[:, :3].tobytes())


if __name__ == "__main__":
    out = Path(sys.argv[1]); out.mkdir(parents=True, exist_ok=True)
    print(f"{'file':14}{'peak':>7}{'loud':>7}{'phone':>7}{'loss':>6}{'length':>8}{'center':>8}")
    for name, pair in PAIRS.items():
        for kind, make in zip(("start", "stop"), pair):
            s = finish(make(), LEVEL[kind]); save(out / f"{name}-{kind}.wav", s)
            full, ph = loudest(s), loudest(phone(s))
            e = np.cumsum(s ** 2); ms = 1000 * np.searchsorted(e, .999 * e[-1]) / SR
            P = np.abs(np.fft.rfft(a_weight(s))) ** 2; c = (P * np.linspace(0, SR / 2, len(P))).sum() / P.sum()
            print(f"{name+'-'+kind:14}{20*np.log10(abs(s).max()):7.1f}{full:7.1f}{ph:7.1f}{full-ph:6.1f}{ms:6.0f}ms{c:6.0f}Hz")
