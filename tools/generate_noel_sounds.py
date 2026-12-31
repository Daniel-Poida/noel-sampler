#!/usr/bin/env python3
"""Synthesises the original EP-1320 Noel Christmas sample bank.

Generates 220 numbered festive one-shots/phrases/foley samples (same category
layout as the Medieval factory bank) + 5 loopable Noel kits into `Noel sounds/`.
All sounds are synthesised from scratch with NumPy/SciPy; spoken lines use the
system `say` command when available. Run:

    uv run --python 3.12 --with numpy --with scipy python tools/generate_noel_sounds.py
"""
from __future__ import annotations

import math
import os
import subprocess
import sys
import tempfile
import wave
from pathlib import Path

import numpy as np
from scipy.io import wavfile
from scipy.signal import butter, fftconvolve, resample_poly, sosfilt

SR = 48000
ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / "Noel sounds"
KITS = OUT / "KITS"


def midi_freq(m: float) -> float:
    return 440.0 * 2.0 ** ((m - 69.0) / 12.0)


def n_samples(dur: float) -> int:
    return max(1, int(round(dur * SR)))


def time_axis(dur: float) -> np.ndarray:
    return np.arange(n_samples(dur)) / SR


def fade(x: np.ndarray, fi: float = 0.003, fo: float = 0.02) -> np.ndarray:
    x = x.copy()
    a = min(len(x), int(fi * SR))
    b = min(len(x), int(fo * SR))
    if a > 1:
        x[:a] *= np.linspace(0.0, 1.0, a) ** 1.2
    if b > 1:
        x[-b:] *= np.linspace(1.0, 0.0, b) ** 1.2
    return x


def norm(x: np.ndarray, peak: float = 0.9, drive: float = 0.0) -> np.ndarray:
    x = np.asarray(x, dtype=np.float64)
    if drive > 0:
        x = np.tanh(x * drive) / drive
    x = x - np.mean(x)
    m = float(np.max(np.abs(x))) if len(x) else 0.0
    if m < 1e-9:
        return x
    return x / m * peak


def filt(x: np.ndarray, kind: str, cutoff, order: int = 2) -> np.ndarray:
    nyq = SR / 2.0
    if isinstance(cutoff, (tuple, list)):
        wn = [max(10.0, cutoff[0]) / nyq, min(nyq * 0.98, cutoff[1]) / nyq]
    else:
        wn = min(nyq * 0.98, max(10.0, cutoff)) / nyq
    sos = butter(order, wn, btype=kind, output="sos")
    return sosfilt(sos, x)


def add(buf: np.ndarray, sig: np.ndarray, at: float, gain: float = 1.0) -> None:
    i = int(round(at * SR))
    if i >= len(buf) or i < 0:
        return
    n = min(len(sig), len(buf) - i)
    if n > 0:
        buf[i:i + n] += sig[:n] * gain


def mix(*parts: np.ndarray) -> np.ndarray:
    """Sums signals of different lengths, left-aligned at t=0."""
    n = max((len(p) for p in parts), default=0)
    out = np.zeros(n)
    for p in parts:
        out[:len(p)] += p
    return out


def reverb(x: np.ndarray, decay: float = 1.4, mix: float = 0.2,
           tone: float = 5500.0, seed: int = 1) -> np.ndarray:
    rng = np.random.default_rng(seed)
    n = int(decay * SR)
    tt = np.arange(n) / SR
    ir = rng.standard_normal(n) * np.exp(-tt / (decay * 0.22))
    ir = filt(ir, "low", tone, 1)
    ir = filt(ir, "high", 180.0, 1)
    ir[0] = 0.0
    ir /= max(1e-9, math.sqrt(float(np.sum(ir ** 2))))
    wet = fftconvolve(x, ir)[:len(x)]
    out = np.zeros(len(x) + int(0.15 * SR))
    out[:len(x)] += x * (1.0 - mix * 0.35)
    out[:len(wet)] += wet * mix
    return out


# ---------------------------------------------------------------------------
# Tuned instruments and bells
# ---------------------------------------------------------------------------

def partial_bell(freq: float, dur: float, ratios, amps, decays,
                 attack: float = 0.002, jitter: float = 0.0,
                 seed: int = 1) -> np.ndarray:
    t = time_axis(dur)
    rng = np.random.default_rng(seed)
    y = np.zeros_like(t)
    for i, (r, a, d) in enumerate(zip(ratios, amps, decays)):
        f = freq * r * (1.0 + jitter * rng.standard_normal())
        if f > 18500 or f < 20:
            continue
        env = (1.0 - np.exp(-t / max(1e-4, attack))) * np.exp(-t / d)
        y += a * np.sin(2 * np.pi * f * t + rng.uniform(0, 6.283)) * env
    return y


def celesta(freq: float, dur: float = 1.6, seed: int = 1) -> np.ndarray:
    y = partial_bell(freq, dur, [1.0, 2.0, 3.01, 4.18, 5.42],
                     [1.0, 0.24, 0.11, 0.06, 0.025],
                     [1.25, 0.55, 0.30, 0.17, 0.10], seed=seed)
    rng = np.random.default_rng(seed + 1)
    t = time_axis(min(dur, 0.03))
    y[:len(t)] += 0.12 * rng.standard_normal(len(t)) * np.exp(-t / 0.004)
    return fade(y, 0.001, 0.03)


def music_box(freq: float, dur: float = 1.4, seed: int = 1) -> np.ndarray:
    y = partial_bell(freq, dur, [1.0, 2.0, 3.0, 5.04, 7.12],
                     [1.0, 0.30, 0.19, 0.09, 0.04],
                     [0.95, 0.45, 0.28, 0.14, 0.08], seed=seed)
    rng = np.random.default_rng(seed + 2)
    t = time_axis(min(dur, 0.025))
    y[:len(t)] += 0.10 * rng.standard_normal(len(t)) * np.exp(-t / 0.003)
    return fade(y, 0.001, 0.03)


def glock(freq: float, dur: float = 1.6, seed: int = 1) -> np.ndarray:
    y = partial_bell(freq, dur, [1.0, 2.76, 5.4, 8.93],
                     [1.0, 0.30, 0.12, 0.05],
                     [1.5, 0.65, 0.30, 0.15], seed=seed)
    return fade(y, 0.001, 0.03)


def tubular(freq: float, dur: float = 3.6, seed: int = 1) -> np.ndarray:
    scale = max(0.55, min(1.0, 260.0 / max(60.0, freq)))
    y = partial_bell(
        freq, dur,
        [0.5, 1.0, 1.19, 1.50, 2.0, 2.52, 3.0, 4.1, 5.4],
        [0.55, 0.9, 0.6, 0.36, 0.3, 0.2, 0.15, 0.08, 0.04],
        [d * scale for d in [3.4, 2.5, 1.7, 1.25, 0.9, 0.7, 0.5, 0.35, 0.25]],
        attack=0.004, jitter=0.0008, seed=seed)
    rng = np.random.default_rng(seed + 5)
    t = time_axis(0.018)
    y[:len(t)] += 0.15 * filt(rng.standard_normal(len(t)), "high", 2000, 2) * np.exp(-t / 0.006)
    return fade(y, 0.001, 0.08)


def church_bell(freq: float, dur: float = 4.5, seed: int = 1) -> np.ndarray:
    y = partial_bell(
        freq, dur,
        [0.5, 1.0, 1.183, 1.506, 2.0, 2.514, 3.011, 4.166, 5.433],
        [0.8, 0.9, 0.55, 0.35, 0.45, 0.25, 0.2, 0.12, 0.07],
        [5.0, 3.8, 2.7, 2.1, 1.6, 1.2, 0.95, 0.6, 0.4],
        attack=0.006, jitter=0.0006, seed=seed)
    rng = np.random.default_rng(seed + 7)
    t = time_axis(0.025)
    y[:len(t)] += 0.22 * filt(rng.standard_normal(len(t)), "band", (800, 5200), 2) * np.exp(-t / 0.008)
    return fade(y, 0.001, 0.1)


def hand_bell(freq: float, dur: float = 2.2, seed: int = 1) -> np.ndarray:
    y = partial_bell(freq, dur, [0.5, 1.0, 1.2, 1.5, 2.0, 2.51, 3.3, 4.2],
                     [0.35, 0.9, 0.5, 0.35, 0.4, 0.26, 0.15, 0.08],
                     [1.9, 1.45, 1.05, 0.82, 0.65, 0.5, 0.36, 0.26],
                     attack=0.002, jitter=0.0007, seed=seed)
    return fade(y, 0.001, 0.06)


def bass_bell(freq: float, dur: float = 2.6, seed: int = 1) -> np.ndarray:
    y = partial_bell(freq, dur, [0.5, 1.0, 1.5, 2.0, 2.67, 3.5],
                     [0.5, 0.95, 0.4, 0.34, 0.2, 0.1],
                     [2.4, 1.8, 1.1, 0.85, 0.55, 0.38], seed=seed)
    return fade(y, 0.002, 0.06)


def organ(freq: float, dur: float = 2.0, seed: int = 1) -> np.ndarray:
    t = time_axis(dur)
    rng = np.random.default_rng(seed)
    y = np.zeros_like(t)
    for k in range(1, 10):
        f = freq * k
        if f > 14000:
            break
        a = [1.0, 0.62, 0.44, 0.32, 0.24, 0.17, 0.12, 0.08, 0.05][k - 1]
        vib = 1.0 + 0.0016 * np.sin(2 * np.pi * 5.1 * t + rng.uniform(0, 6))
        y += a * np.sin(2 * np.pi * f * t * vib + rng.uniform(0, 6))
    env = np.minimum(1.0, t / 0.025) * np.exp(-t / (dur * 1.5))
    rel = min(len(t), int(0.12 * SR))
    env[-rel:] *= np.linspace(1, 0, rel)
    return fade(y * env, 0.003, 0.02)


def accordion(freq: float, dur: float = 1.8, seed: int = 1) -> np.ndarray:
    t = time_axis(dur)
    rng = np.random.default_rng(seed)
    y = np.zeros_like(t)
    for det in (-0.0035, 0.0035):
        vib = 1.0 + 0.004 * np.sin(2 * np.pi * 5.3 * t + rng.uniform(0, 6))
        ph = 2 * np.pi * np.cumsum(freq * (1 + det) * vib) / SR
        for k in range(1, 16):
            if freq * k > 12000:
                break
            y += (1.0 / (k ** 0.85)) * np.sin(k * ph + rng.uniform(0, 6))
    env = np.minimum(1.0, t / 0.035) * (0.86 + 0.14 * np.sin(2 * np.pi * 6.0 * t))
    rel = min(len(t), int(0.13 * SR))
    env[-rel:] *= np.linspace(1, 0, rel)
    return fade(y * env, 0.002, 0.02)


def toy_piano(freq: float, dur: float = 1.1, seed: int = 1) -> np.ndarray:
    y = partial_bell(freq, dur, [1.0, 2.0, 3.41, 5.2, 7.4],
                     [1.0, 0.42, 0.20, 0.10, 0.05],
                     [0.55, 0.26, 0.16, 0.10, 0.07], seed=seed)
    rng = np.random.default_rng(seed + 1)
    t = time_axis(min(dur, 0.02))
    y[:len(t)] += 0.2 * filt(rng.standard_normal(len(t)), "band", (500, 4500), 2) * np.exp(-t / 0.004)
    return fade(y, 0.001, 0.03)


def harp(freq: float, dur: float = 1.8, seed: int = 1) -> np.ndarray:
    t = time_axis(dur)
    rng = np.random.default_rng(seed)
    y = np.zeros_like(t)
    for k in range(1, 13):
        f = freq * k * (1.0 + 0.0004 * rng.standard_normal())
        if f > 15000:
            break
        a = 1.0 / (k ** 1.25)
        d = (0.95 / (1 + 0.35 * (k - 1))) * max(0.6, min(1.8, 330.0 / freq))
        y += a * np.sin(2 * np.pi * f * t + rng.uniform(0, 6)) * np.exp(-t / d)
    y *= (1 - np.exp(-t / 0.002))
    n = min(len(t), int(0.02 * SR))
    y[:n] += 0.12 * rng.standard_normal(n) * np.exp(-t[:n] / 0.004)
    return fade(y, 0.001, 0.03)


def choir(freq: float, dur: float = 2.2, attack: float = 0.16,
          seed: int = 1, vowel: str = "a") -> np.ndarray:
    t = time_axis(dur)
    rng = np.random.default_rng(seed)
    formants = {
        "a": [(700, 1.0, 110), (1150, 0.6, 130), (2600, 0.28, 180), (3400, 0.12, 200)],
        "o": [(480, 1.0, 90), (850, 0.55, 110), (2500, 0.18, 170), (3300, 0.08, 200)],
        "e": [(530, 1.0, 90), (1750, 0.55, 130), (2550, 0.26, 170), (3500, 0.1, 200)],
    }[vowel]
    y = np.zeros_like(t)
    for v in range(3):
        det = 1.0 + (v - 1) * 0.0035 + rng.uniform(-0.001, 0.001)
        vib = 1.0 + 0.0055 * np.sin(2 * np.pi * (5.0 + rng.uniform(-0.3, 0.3)) * t + rng.uniform(0, 6))
        ph = 2 * np.pi * freq * det * vib * t + rng.uniform(0, 6)
        for k in range(1, 42):
            f = freq * k * det
            if f > 7000:
                break
            w = 0.02
            for (fc, amp, bw) in formants:
                w += amp * math.exp(-0.5 * ((f - fc) / bw) ** 2)
            y += (w / (k ** 0.35)) * np.sin(k * ph + rng.uniform(0, 6))
    env = np.minimum(1.0, t / max(0.01, attack)) ** 1.4
    rel = min(len(t), int(min(0.45, dur * 0.4) * SR))
    env[-rel:] *= np.linspace(1, 0, rel) ** 1.5
    return fade(y * env / 3.0, 0.004, 0.02)


# ---------------------------------------------------------------------------
# Percussion and bells
# ---------------------------------------------------------------------------

def sleigh_grain(seed: int = 1, dur: float = 0.17, bright: float = 1.0) -> np.ndarray:
    rng = np.random.default_rng(seed)
    t = time_axis(dur)
    y = np.zeros_like(t)
    for _ in range(5):
        f = rng.uniform(2100, 7200) * (0.9 + 0.12 * bright)
        a = rng.uniform(0.25, 1.0)
        d = rng.uniform(0.02, 0.085) + 0.02 * bright
        y += a * np.sin(2 * np.pi * f * t + rng.uniform(0, 6)) * np.exp(-t / d)
    n = filt(rng.standard_normal(len(t)), "high", 2400, 2) * np.exp(-t / 0.011)
    y += 0.55 * n
    y *= 1 - np.exp(-t / 0.0012)
    return y


def sleigh_shake(dur: float = 1.2, rate: float = 14.0, seed: int = 1,
                 bright: float = 1.0, grains_per_hit: int = 1) -> np.ndarray:
    rng = np.random.default_rng(seed)
    buf = np.zeros(n_samples(dur + 0.25))
    count = int(dur * rate)
    for i in range(count):
        at = i / rate + rng.uniform(-0.008, 0.008)
        if at < 0:
            at = 0.0
        # Accent pattern: strong-weak pairs typical for sleigh bell shaking.
        accent = 1.0 if i % 2 == 0 else 0.62
        for g in range(grains_per_hit):
            sig = sleigh_grain(seed * 97 + i * 13 + g, 0.17 + rng.uniform(-0.03, 0.05), bright)
            add(buf, sig, at + g * 0.006, accent * rng.uniform(0.6, 1.0))
    return fade(norm(buf[:n_samples(dur + 0.05)], 0.9), 0.002, 0.06)


def jingle_hit(seed: int = 1, dur: float = 0.9, grains: int = 10,
               bright: float = 1.0) -> np.ndarray:
    rng = np.random.default_rng(seed)
    buf = np.zeros(n_samples(dur))
    for g in range(grains):
        at = rng.uniform(0, 0.08) + (g % 3) * 0.012
        add(buf, sleigh_grain(seed * 31 + g, 0.18, bright), at, rng.uniform(0.55, 1.0))
    return fade(reverb(norm(buf, 0.9), 0.5, 0.08, 6500, seed)[:len(buf)], 0.001, 0.08)


def kick(f0: float = 150.0, f1: float = 47.0, decay: float = 0.22,
         dur: float = 0.55, click: float = 0.35, drive: float = 1.6,
         seed: int = 1, bell_layer: float = 0.0, jingle_layer: float = 0.0) -> np.ndarray:
    rng = np.random.default_rng(seed)
    t = time_axis(dur)
    f = f1 + (f0 - f1) * np.exp(-t / 0.036)
    ph = 2 * np.pi * np.cumsum(f) / SR
    y = np.sin(ph) * np.exp(-t / decay)
    y += 0.32 * np.sin(2 * np.pi * np.cumsum(f * 2.02) / SR + 0.2) * np.exp(-t / (decay * 0.35))
    c = filt(rng.standard_normal(len(t)), "high", 1500, 2) * np.exp(-t / 0.004) * click
    y += c
    y = np.tanh(y * drive)
    if bell_layer > 0:
        add(y, tubular(f0 * 2.5, min(0.8, dur), seed + 11) * 0.35, 0.0, bell_layer)
    if jingle_layer > 0:
        add(y, sleigh_grain(seed + 17, 0.17, 1.1), 0.0, jingle_layer)
    return fade(norm(y, 0.92), 0.001, 0.03)


def snare(body: float = 190.0, tone_decay: float = 0.07,
          noise_decay: float = 0.17, lo: float = 1200.0, hi: float = 9000.0,
          tone_mix: float = 0.45, dur: float = 0.42, seed: int = 1,
          jingle: float = 0.0, pop: float = 0.0) -> np.ndarray:
    rng = np.random.default_rng(seed)
    t = time_axis(dur)
    f = body * (1.0 + 0.25 * np.exp(-t / 0.012))
    tone = np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-t / tone_decay)
    n = filt(rng.standard_normal(len(t)), "band", (lo, hi), 2) * np.exp(-t / noise_decay)
    n += 0.5 * filt(rng.standard_normal(len(t)), "high", 6000, 1) * np.exp(-t / (noise_decay * 0.45))
    y = norm(tone, 1.0) * tone_mix + norm(n, 1.0) * 0.9
    if jingle > 0:
        add(y, sleigh_grain(seed + 3, 0.18, 1.0), 0.0, jingle)
    if pop > 0:
        add(y, filt(rng.standard_normal(len(t)), "band", (1800, 7000), 2) * np.exp(-t / 0.008), 0.0, pop)
    return fade(norm(y, 0.9, 1.2), 0.001, 0.03)


def clap(seed: int = 1, bursts: int = 4, tail: float = 0.16,
         lo: float = 900.0, hi: float = 5200.0, dur: float = 0.45,
         jingle: float = 0.0) -> np.ndarray:
    rng = np.random.default_rng(seed)
    buf = np.zeros(n_samples(dur))
    t = time_axis(dur)
    n = filt(rng.standard_normal(len(t)), "band", (lo, hi), 2)
    for b in range(bursts):
        at = b * 0.011 + (0.0 if b == 0 else rng.uniform(-0.002, 0.002))
        env = np.exp(-t / (0.008 if b < bursts - 1 else tail))
        add(buf, n * env, at, 0.75 if b < bursts - 1 else 1.0)
    if jingle > 0:
        add(buf, sleigh_grain(seed + 5, 0.16, 1.0), 0.0, jingle)
    return fade(norm(buf, 0.9, 1.15), 0.001, 0.03)


def hat(decay: float = 0.045, lo: float = 6500.0, dur: float = 0.22,
        seed: int = 1, metallic: float = 0.0, bell: float = 0.0) -> np.ndarray:
    rng = np.random.default_rng(seed)
    t = time_axis(dur)
    n = filt(rng.standard_normal(len(t)), "high", lo, 2) * np.exp(-t / decay)
    y = norm(n, 1.0)
    if metallic > 0:
        for f in rng.uniform(4200, 9800, 5):
            y += metallic / 5 * np.sin(2 * np.pi * f * t + rng.uniform(0, 6)) * np.exp(-t / (decay * 1.3))
    if bell > 0:
        add(y, glock(2800 + rng.uniform(0, 1200), min(dur, 0.3), seed + 2), 0.0, bell)
    return fade(norm(y, 0.88), 0.0005, 0.02)


def tom(f0: float = 160.0, f1: float = 85.0, decay: float = 0.36,
        dur: float = 0.75, seed: int = 1, bell_mix: float = 0.0) -> np.ndarray:
    rng = np.random.default_rng(seed)
    t = time_axis(dur)
    f = f1 + (f0 - f1) * np.exp(-t / 0.08)
    y = np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-t / decay)
    y += 0.25 * np.sin(2 * np.pi * np.cumsum(f * 1.5) / SR) * np.exp(-t / (decay * 0.5))
    y += 0.25 * filt(rng.standard_normal(len(t)), "band", (120, 1800), 2) * np.exp(-t / 0.025)
    if bell_mix > 0:
        add(y, tubular(f0 * 1.8, min(0.9, dur), seed + 4), 0.0, bell_mix)
    return fade(norm(y, 0.9, 1.2), 0.001, 0.04)


def block(freq: float = 900.0, dur: float = 0.25, seed: int = 1,
          jingle: float = 0.0, ring: float = 0.04) -> np.ndarray:
    t = time_axis(dur)
    y = (np.sin(2 * np.pi * freq * t) + 0.5 * np.sin(2 * np.pi * freq * 1.52 * t)
         + 0.25 * np.sin(2 * np.pi * freq * 2.41 * t)) * np.exp(-t / ring)
    if jingle > 0:
        add(y, sleigh_grain(seed + 1, 0.16, 1.0), 0.0, jingle)
    return fade(norm(y, 0.88), 0.0005, 0.02)


def shaker(dur: float = 0.35, grains: int = 6, seed: int = 1,
           lo: float = 3800.0, hi: float = 10500.0) -> np.ndarray:
    rng = np.random.default_rng(seed)
    buf = np.zeros(n_samples(dur + 0.15))
    for g in range(grains):
        at = rng.uniform(0, max(0.01, dur * 0.55))
        tt = time_axis(rng.uniform(0.05, 0.11))
        n = filt(rng.standard_normal(len(tt)), "band", (lo, hi), 2)
        env = np.sin(np.pi * np.minimum(1.0, tt / (len(tt) / SR))) ** 1.5
        add(buf, norm(n * env, 1.0), at, rng.uniform(0.4, 1.0))
    return fade(norm(buf[:n_samples(dur + 0.05)], 0.85), 0.002, 0.03)


def chime_tree(seed: int = 1, dur: float = 1.3) -> np.ndarray:
    rng = np.random.default_rng(seed)
    buf = np.zeros(n_samples(dur))
    for i, f in enumerate([1568, 1976, 2349, 2637, 3136, 3520]):
        sig = glock(f * rng.uniform(0.99, 1.01), dur - i * 0.05, seed + i)
        add(buf, sig, i * 0.035, 0.9 - i * 0.07)
    return fade(reverb(norm(buf, 0.88), 1.0, 0.14, 7000, seed)[:n_samples(dur)], 0.001, 0.08)


# ---------------------------------------------------------------------------
# Foley synthesis
# ---------------------------------------------------------------------------

def snow_crunch_burst(dur: float, seed: int = 1, steps: int = 1,
                      spacing: float = 0.32, weight: float = 1.0) -> np.ndarray:
    rng = np.random.default_rng(seed)
    total = spacing * (steps - 1) + dur + 0.12
    buf = np.zeros(n_samples(total))
    for s in range(steps):
        n = n_samples(dur)
        tt = np.arange(n) / SR
        env = np.sin(np.pi * np.clip(tt / dur, 0, 1)) ** 1.3
        # Granular squeaky-crunch modulation + filtered body noise.
        grain_rate = rng.uniform(55, 95)
        grain = 0.45 + 0.55 * (0.5 + 0.5 * np.sin(2 * np.pi * grain_rate * tt
                                                    + 2.0 * np.sin(2 * np.pi * 3.1 * tt)))
        n1 = filt(rng.standard_normal(n), "band", (260, 1900), 2)
        n2 = filt(rng.standard_normal(n), "band", (1800, 6200), 2) * 0.55
        step = (n1 + n2) * grain * env
        thump = np.sin(2 * np.pi * 72 * tt) * np.exp(-tt / 0.035) * 0.5
        step = norm(step, 1.0) + thump * weight
        add(buf, norm(step, 0.9), max(0.0, s * spacing + rng.uniform(-0.015, 0.015)), rng.uniform(0.8, 1.0))
    return fade(norm(buf, 0.88), 0.002, 0.04)


def wind(dur: float, seed: int = 1, strength: float = 1.0,
         base: float = 420.0, tilt: float = 1.0) -> np.ndarray:
    rng = np.random.default_rng(seed)
    n = n_samples(dur)
    tt = np.arange(n) / SR
    y = np.zeros(n)
    for idx, (lo, hi, gain) in enumerate([
        (140, 520, 0.85), (380, 1100, 0.65 * tilt), (900, 2300, 0.35 * tilt),
        (2000, 5200, 0.16 * tilt),
    ]):
        band = filt(rng.standard_normal(n), "band", (lo, hi), 2)
        mod = 0.55 + 0.45 * np.sin(2 * np.pi * (0.11 + 0.07 * idx) * tt
                                    + rng.uniform(0, 6) + 0.6 * np.sin(2 * np.pi * 0.31 * tt))
        y += band * mod * gain
    swell = 0.35 + 0.65 * (0.5 + 0.5 * np.sin(2 * np.pi * (0.16 + 0.05 * strength) * tt
                                                + rng.uniform(0, 6))) ** 1.5
    y *= swell
    return fade(norm(y, 0.85 * min(1.15, 0.7 + 0.3 * strength)), 0.08, 0.25)


def fire(dur: float, seed: int = 1, density: float = 1.0) -> np.ndarray:
    rng = np.random.default_rng(seed)
    n = n_samples(dur)
    tt = np.arange(n) / SR
    low = filt(np.cumsum(rng.standard_normal(n)), "low", 220, 2)
    low = norm(low, 0.35)
    bed = filt(rng.standard_normal(n), "band", (300, 1400), 1) * 0.12
    y = low + bed
    for _ in range(int(dur * 26 * density)):
        at = rng.uniform(0, dur - 0.02)
        length = rng.uniform(0.008, 0.035)
        m = n_samples(length)
        t2 = np.arange(m) / SR
        pop = filt(rng.standard_normal(m), "band", (rng.uniform(700, 1800), rng.uniform(3000, 7500)), 2)
        pop *= np.exp(-t2 / (length * 0.28))
        add(y, norm(pop, 1.0), at, rng.uniform(0.15, 0.85) ** 2 * 2.2)
    for _ in range(int(dur * 2.5 * density)):
        at = rng.uniform(0, dur - 0.1)
        sig = norm(filt(rng.standard_normal(n_samples(0.05)), "band", (300, 2200), 2)
                   * np.exp(-time_axis(0.05) / 0.012), 1.0)
        add(y, sig, at, 0.8)
    return fade(norm(y, 0.85), 0.03, 0.2)


def crinkle(dur: float, seed: int = 1, density: float = 80.0,
            lo: float = 1400.0, hi: float = 9500.0) -> np.ndarray:
    rng = np.random.default_rng(seed)
    n = n_samples(dur + 0.08)
    y = np.zeros(n)
    count = int(dur * density)
    centers = np.sort(rng.uniform(0, dur, count))
    for c in centers:
        length = rng.uniform(0.008, 0.05)
        m = n_samples(length)
        t2 = np.arange(m) / SR
        sig = filt(rng.standard_normal(m), "band", (rng.uniform(lo, lo + 1400), rng.uniform(hi - 1800, hi)), 2)
        sig *= np.exp(-t2 / (length * rng.uniform(0.15, 0.4)))
        env = 0.35 + 0.65 * math.sin(math.pi * min(1.0, c / max(0.01, dur))) if dur > 0 else 0.6
        add(y, norm(sig, 1.0), c, rng.uniform(0.25, 1.0) * env)
    return fade(norm(y[:n_samples(dur + 0.03)], 0.85), 0.004, 0.04)


def swept_noise(dur: float, f0: float, f1: float, seed: int = 1,
                q: float = 0.9, power: float = 1.4) -> np.ndarray:
    rng = np.random.default_rng(seed)
    n = n_samples(dur)
    u = np.linspace(0, 1, n)
    src = rng.standard_normal(n)
    bands = 10
    centers = np.geomspace(min(f0, f1) * 0.7, max(f0, f1) * 1.4, bands)
    cur = math.log(max(20, f0)) + (math.log(max(20, f1)) - math.log(max(20, f0))) * u
    y = np.zeros(n)
    for c in centers:
        bw = c / max(0.5, q)
        lo = max(40.0, c - bw / 2)
        hi = min(SR * 0.45, c + bw / 2)
        band = filt(src, "band", (lo, hi), 1)
        w = np.exp(-0.5 * ((cur - math.log(c)) / (0.22 + 0.08 * math.log(max(1.0, q)))) ** 2)
        y += band * w
    y *= np.sin(np.pi * np.clip(u, 0, 1)) ** power
    return fade(norm(y, 0.86), 0.02, 0.08)


def clink(freqs, dur: float = 1.2, seed: int = 1, noise: float = 0.15) -> np.ndarray:
    rng = np.random.default_rng(seed)
    n = n_samples(dur)
    t = np.arange(n) / SR
    y = np.zeros(n)
    for i, f in enumerate(freqs):
        y += (0.8 / (1 + i * 0.4)) * np.sin(2 * np.pi * f * t + rng.uniform(0, 6)) * np.exp(-t / (0.32 / (1 + i * 0.5)))
    if noise > 0:
        y[:n_samples(0.03)] += noise * filt(rng.standard_normal(n_samples(0.03)), "high", 3200, 2) * np.exp(-time_axis(0.03) / 0.007)
    return fade(norm(y, 0.86), 0.001, 0.05)


def pour(dur: float = 1.8, seed: int = 1, pitch: float = 520.0) -> np.ndarray:
    rng = np.random.default_rng(seed)
    n = n_samples(dur)
    t = np.arange(n) / SR
    src = rng.standard_normal(n)
    body = filt(src, "band", (pitch, pitch * 3.4), 2)
    # Bubbling modulators that wander slightly in frequency.
    bub = 0.0
    for i in range(4):
        rate = rng.uniform(9, 24)
        bub = bub + np.sin(2 * np.pi * rate * t + 3 * np.sin(2 * np.pi * rng.uniform(0.4, 1.3) * t + i))
    bub = np.clip(0.45 + 0.35 * bub, 0.05, 1.0)
    env = np.minimum(1.0, t / 0.09) * np.minimum(1.0, (dur - t) / 0.25)
    y = body * bub * env
    return fade(norm(y, 0.84), 0.02, 0.06)


def say_voice(text: str, voice: str = "Eddy (English (US))", pitch: float = 1.0,
              rate: int | None = None, trim: float = 0.03) -> np.ndarray | None:
    """Synthesise speech through macOS `say`; returns mono float at SR."""
    try:
        with tempfile.TemporaryDirectory() as td:
            wav = os.path.join(td, "v.wav")
            cmd = ["say", "-v", voice, "--data-format=LEI16@48000", "-o", wav]
            if rate:
                cmd += ["-r", str(rate)]
            cmd.append(text)
            subprocess.run(cmd, check=True, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=20)
            sr, data = wavfile.read(wav)
            x = data.astype(np.float64) / 32768.0
            if x.ndim > 1:
                x = x.mean(axis=1)
            if sr != SR:
                g = math.gcd(SR, sr)
                x = resample_poly(x, SR // g, sr // g)
    except Exception as exc:  # pragma: no cover - fallback when say unavailable
        print(f"warning: say failed for {text!r}: {exc}", file=sys.stderr)
        return None
    # Trim silence.
    thr = 10 ** (-42 / 20.0)
    idx = np.where(np.abs(x) > thr)[0]
    if len(idx):
        a = max(0, idx[0] - int(trim * SR))
        b = min(len(x), idx[-1] + int(0.08 * SR))
        x = x[a:b]
    # Pitch/speed shift by resampling (lower pitch = slower/deeper voice).
    if abs(pitch - 1.0) > 1e-3:
        new_len = max(1, int(round(len(x) / pitch)))
        x = np.interp(np.linspace(0, len(x) - 1, new_len), np.arange(len(x)), x)
    return fade(norm(x, 0.9), 0.005, 0.04)


def voice_or_fallback(text: str, voice: str, pitch: float = 1.0,
                      rate: int | None = None, seed: int = 1) -> np.ndarray:
    x = say_voice(text, voice, pitch, rate)
    if x is not None and len(x) > SR * 0.12:
        return x
    # Fallback: festive bell chirp so the bank remains complete without TTS.
    return chime_tree(seed, 0.8)


# ---------------------------------------------------------------------------
# Sample bank definitions (220 numbered + 5 kits)
# ---------------------------------------------------------------------------

def build_drums():
    out = {}
    out[1] = kick(155, 46, 0.23, seed=101, click=0.42)
    out[2] = kick(142, 50, 0.26, seed=102, click=0.30, jingle_layer=0.22)
    out[3] = kick(165, 44, 0.20, seed=103, click=0.55, drive=1.9)
    out[4] = kick(150, 52, 0.22, seed=104, click=0.30, jingle_layer=0.38)
    out[5] = kick(175, 48, 0.18, seed=105, click=0.62, bell_layer=0.25)
    out[6] = kick(132, 44, 0.30, seed=106, click=0.16, drive=1.1)
    out[7] = kick(168, 55, 0.17, seed=107, click=0.5, drive=1.8)
    out[8] = kick(148, 46, 0.24, seed=108, click=0.28, bell_layer=0.5)
    out[9] = kick(138, 40, 0.31, seed=109, click=0.24, drive=1.7)
    out[10] = kick(126, 38, 0.34, seed=110, click=0.4, drive=1.5, bell_layer=0.2)

    out[11] = snare(196, 0.075, 0.16, seed=111, pop=0.35)
    out[12] = snare(210, 0.06, 0.13, seed=112, lo=1600, hi=10000)
    out[13] = snare(182, 0.07, 0.18, seed=113, jingle=0.38)
    out[14] = snare(204, 0.065, 0.15, seed=114, jingle=0.55)
    out[15] = snare(225, 0.05, 0.19, seed=115, lo=1800, hi=11000, tone_mix=0.3)
    out[16] = snare(188, 0.07, 0.14, seed=116, lo=900, hi=7000, tone_mix=0.55)
    out[17] = snare(176, 0.08, 0.17, seed=117, lo=1300, hi=8200)
    out[18] = snare(242, 0.045, 0.12, seed=118, lo=2000, hi=11000, tone_mix=0.32)
    out[19] = snare(198, 0.06, 0.16, seed=119, pop=0.2, jingle=0.2)
    out[20] = snare(170, 0.085, 0.21, seed=120, lo=700, hi=6500, tone_mix=0.5)

    out[21] = clap(121, 4, 0.15)
    out[22] = clap(122, 3, 0.10, 1600, 6500)
    out[23] = clap(123, 4, 0.14, 1100, 5000, jingle=0.25)
    out[24] = clap(124, 5, 0.16, 1100, 6000, jingle=0.45)
    out[25] = clap(125, 3, 0.17, 800, 4200)

    out[26] = sleigh_shake(1.5, 13.0, seed=126, bright=0.9)
    out[27] = sleigh_shake(0.85, 9.0, seed=127, bright=1.0)
    out[28] = sleigh_shake(0.85, 11.0, seed=128, bright=1.2)
    out[29] = jingle_hit(129, 0.95, 12)
    out[30] = jingle_hit(130, 0.95, 8, 1.15)
    out[31] = sleigh_shake(0.7, 22.0, seed=131, bright=1.1)
    out[32] = norm(mix(jingle_hit(132, 0.6, 7) * 0.8, clap(133, 3, 0.1) * 0.3), 0.9)
    out[33] = norm(mix(clap(134, 3, 0.11, 1900, 7000), jingle_hit(135, 0.5, 6) * 0.55), 0.9)
    out[34] = norm(mix(clap(136, 4, 0.12, 1700, 6400), chime_tree(137, 0.45) * 0.25), 0.9)
    out[35] = norm(mix(clap(138, 3, 0.13, 1400, 5600), sleigh_grain(139, 0.17) * 0.2), 0.9)
    out[36] = norm(mix(clap(140, 4, 0.16, 1500, 7200), shaker(0.3, 5, 141) * 0.35), 0.9)
    out[37] = norm(mix(clap(142, 4, 0.12, 2000, 8000), jingle_hit(143, 0.4, 5) * 0.4), 0.9)
    out[38] = norm(mix(clap(144, 4, 0.12, 1200, 4800), block(1850, 0.2, 145, ring=0.02) * 0.3), 0.9)

    out[39] = hat(0.035, 7200, seed=146)
    out[40] = hat(0.06, 6200, seed=147, bell=0.35)
    out[41] = hat(0.05, 7000, seed=148, metallic=0.35)
    out[42] = hat(0.075, 6000, seed=149, metallic=0.5)
    out[43] = hat(0.10, 5200, seed=150)
    out[44] = hat(0.025, 8000, seed=151)
    out[45] = hat(0.09, 5800, seed=152, bell=0.45)
    out[46] = hat(0.12, 7500, seed=153, metallic=0.6)
    out[47] = hat(0.14, 8400, seed=154, metallic=0.25)
    out[48] = hat(0.065, 4600, seed=155, bell=0.25)
    out[49] = hat(0.085, 6800, seed=156, metallic=0.4, bell=0.2)
    out[50] = hat(0.16, 5600, seed=157, metallic=0.5)

    out[51] = tom(170, 96, 0.34, seed=158, bell_mix=0.18)
    out[52] = tom(150, 84, 0.40, seed=159, bell_mix=0.22)
    out[53] = tom(128, 72, 0.46, seed=160, bell_mix=0.3)
    out[54] = tom(185, 105, 0.28, seed=161)
    out[55] = tom(160, 90, 0.34, seed=162)
    out[56] = tom(136, 76, 0.42, seed=163)
    out[57] = tom(210, 118, 0.25, seed=164)
    out[58] = tom(178, 104, 0.31, seed=165)
    out[59] = tom(230, 134, 0.20, seed=166)
    out[60] = tom(196, 112, 0.26, seed=167)

    out[61] = block(1080, 0.26, 168, jingle=0.25)
    out[62] = block(880, 0.28, 169, jingle=0.2)
    out[63] = block(1420, 0.22, 170, jingle=0.35)
    out[64] = shaker(0.36, 7, 171)
    out[65] = shaker(0.42, 9, 172, lo=4200, hi=11000)
    out[66] = shaker(0.30, 6, 173, lo=3200, hi=9000)
    out[67] = chime_tree(174, 1.1)
    out[68] = jingle_hit(175, 0.9, 16, 1.2)
    out[69] = norm(mix(kick(120, 62, 0.16, dur=0.38, click=0.15, seed=176) * 0.8, crinkle(0.18, 177, 60) * 0.35), 0.9)
    return out


TRANSPOSE = {"C": 0, "D": 2, "E": 4, "F": 5, "G": 7, "A": 9}


def seq(events, timbre, total: float, seed: int = 1, rev: float = 0.18,
        rev_tone: float = 6000.0) -> np.ndarray:
    buf = np.zeros(n_samples(total))
    for i, ev in enumerate(events):
        midi, at, dur, vel = ev[:4]
        kind = ev[4] if len(ev) > 4 else None
        fn = timbre if kind is None else kind
        sig = fn(midi_freq(midi), dur)
        add(buf, np.asarray(sig, dtype=np.float64) * vel, at)
    wet = reverb(buf, 1.5, rev, rev_tone, seed)
    out = wet[:n_samples(total)]
    return fade(norm(out, 0.9), 0.003, 0.05)


def _timbre(fn):
    def wrapped(freq, dur):
        return fn(freq, dur)
    return wrapped


def build_phrases():
    out = {}

    def cel(f, d):
        return celesta(f, min(2.2, d + 0.9), seed=int(f) % 997 + 3)

    def mb(f, d):
        return music_box(f, min(1.9, d + 0.8), seed=int(f) % 991 + 5)

    def gl(f, d):
        return glock(f, min(1.8, d + 0.8), seed=int(f) % 983 + 7)

    def tb(f, d):
        return tubular(f, min(3.0, d + 1.8), seed=int(f) % 977 + 11)

    def hb(f, d):
        return hand_bell(f, min(2.2, d + 1.2), seed=int(f) % 971 + 13)

    def tp(f, d):
        return toy_piano(f, min(1.4, d + 0.6), seed=int(f) % 967 + 17)

    def ac(f, d):
        return accordion(f, min(2.2, d + 0.5), seed=int(f) % 953 + 19)

    def ch(f, d):
        return choir(f, min(2.8, d + 0.7), seed=int(f) % 947 + 23)

    def hp(f, d):
        return harp(f, min(2.2, d + 0.8), seed=int(f) % 941 + 29)

    def bb(f, d):
        return bass_bell(f, min(2.6, d + 1.2), seed=int(f) % 937 + 31)

    def make_notes(degrees, start=72, step=0.16, dur=0.2, vel=0.9):
        ev = []
        for i, deg in enumerate(degrees):
            if isinstance(deg, tuple):
                d, v = deg
            else:
                d, v = deg, vel
            ev.append((start + d, i * step, dur, v))
        return ev

    def add_phrase(idx, events, timbre, total, seed, rev=0.18):
        out[idx] = seq(events, timbre, total, seed, rev)

    # 70-72 SLEIGH PHR — jingle bells + celesta motif.
    for v, (root, step, total) in enumerate([(72, 0.17, 2.4), (67, 0.19, 2.6), (74, 0.15, 2.2)]):
        ev = make_notes([0, 4, 7, 12, 7, 4, 0], root, step, step * 1.3)
        buf = np.zeros(n_samples(total))
        add(buf, seq(ev, cel, total, 200 + v, 0.12), 0.0)
        add(buf, sleigh_shake(total - 0.15, 12.0 + v, seed=210 + v), 0.02, 0.35)
        out[70 + v] = fade(norm(reverb(buf, 1.2, 0.1, 6000, 220 + v)[:n_samples(total)], 0.9), 0.003, 0.06)

    # 73-75 JINGLE PHR — sleigh bell figures with handbell accents.
    for v, (root, step, total) in enumerate([(76, 0.13, 2.0), (74, 0.15, 2.2), (79, 0.12, 1.9)]):
        ev = make_notes([0, 0, 0, 4, 0, 7, 0, 0, 4, 0, 7], root, step, step * 1.2)
        buf = np.zeros(n_samples(total))
        add(buf, seq(ev, hb, total, 230 + v, 0.14), 0.0)
        add(buf, sleigh_shake(total - 0.1, 20.0, seed=240 + v, bright=1.1), 0.0, 0.4)
        out[73 + v] = fade(norm(reverb(buf, 1.1, 0.09, 6500, 250 + v)[:n_samples(total)], 0.9), 0.003, 0.06)

    # 76-78 SILENT PHR — slow celesta arpeggio.
    for v, (root, step, total) in enumerate([(72, 0.34, 3.6), (67, 0.36, 3.6), (74, 0.32, 3.4)]):
        ev = make_notes([0, 4, 7, 12, 16, 12, 7, 4, 0], root, step, 0.8)
        out[76 + v] = seq(ev, cel, total, 260 + v, 0.26)

    # 79-81 NOEL PHR — choir chord with tubular bell top.
    for v, (chord, total) in enumerate([([60, 64, 67, 72], 3.4), ([62, 65, 69, 74], 3.4), ([57, 60, 64, 69], 3.2)]):
        buf = np.zeros(n_samples(total))
        for j, m in enumerate(chord):
            add(buf, ch(midi_freq(m), total - 0.2), 0.02 * j, 0.6)
        add(buf, tb(midi_freq(chord[-1] + 12), 2.6), 0.05, 0.5)
        add(buf, hb(midi_freq(chord[1] + 12), 2.0), 0.18, 0.3)
        wet = reverb(buf, 2.0, 0.24, 5200, 270 + v)[:n_samples(total)]
        out[79 + v] = fade(norm(wet, 0.9), 0.01, 0.1)

    # 82-84 FROST PHR — fast glockenspiel sparkle.
    for v, (root, step, total) in enumerate([(84, 0.09, 1.8), (88, 0.08, 1.7), (81, 0.10, 1.9)]):
        ev = make_notes([0, 4, 7, 12, 16, 19, 16, 12, 7, 12], root, step, 0.25)
        out[82 + v] = seq(ev, gl, total, 280 + v, 0.28, 7200)

    # 85-87 STAR PHR — tubular bell chord peal.
    for v, (root, total) in enumerate([(60, 3.4), (65, 3.2), (67, 3.4)]):
        ev = [(root, 0.0, 2.4, 0.9), (root + 7, 0.16, 2.2, 0.8), (root + 12, 0.34, 2.0, 0.75)]
        out[85 + v] = seq(ev, tb, total, 290 + v, 0.3, 5000)

    # 88-90 BELL PHR — handbell peal.
    for v, (root, step, total) in enumerate([(72, 0.22, 2.6), (67, 0.24, 2.6), (74, 0.2, 2.4)]):
        ev = make_notes([0, 4, 7, 12, 11, 7, 4, 0], root, step, 0.5)
        out[88 + v] = seq(ev, hb, total, 300 + v, 0.24, 5800)

    # 91-93 DELL PHR — toy piano nursery-like motif.
    for v, (root, step, total) in enumerate([(60, 0.15, 2.2), (67, 0.14, 2.1), (65, 0.16, 2.3)]):
        ev = make_notes([0, 4, 7, 12, 11, 7, 4, 2, 0], root, step, step * 1.3)
        out[91 + v] = seq(ev, tp, total, 310 + v, 0.16, 5200)

    # 94-96 CHOIR PHR — choir melody.
    for v, (root, step, total) in enumerate([(60, 0.24, 2.8), (65, 0.26, 2.8), (67, 0.22, 2.6)]):
        ev = make_notes([0, 2, 4, 7, 5, 4, 2, 0], root, step, 0.5)
        out[94 + v] = seq(ev, ch, total, 320 + v, 0.26, 4800)

    # 97-99 HOLLY PHR — accordion melody.
    for v, (root, step, total) in enumerate([(67, 0.17, 2.4), (62, 0.18, 2.4), (69, 0.16, 2.3)]):
        ev = make_notes([0, 5, 9, 5, 7, 4, 0], root, step, step * 1.8)
        out[97 + v] = seq(ev, ac, total, 330 + v, 0.18, 5200)

    # 100-102 CANDY PHR — music box tune.
    for v, (root, step, total) in enumerate([(84, 0.16, 2.2), (79, 0.17, 2.2), (86, 0.15, 2.1)]):
        ev = make_notes([0, -1, -3, -5, -3, 0, 4, 0], root, step, step * 1.4)
        out[100 + v] = seq(ev, mb, total, 340 + v, 0.2, 6200)

    # 103-105 GIFT PHR — harp glissando.
    for v, (root, step, total) in enumerate([(60, 0.085, 2.4), (65, 0.09, 2.4), (67, 0.08, 2.2)]):
        ev = make_notes([0, 4, 7, 12, 16, 19, 24], root, step, 1.1)
        for m, at, d, vel in list(ev):
            ev.append((m + 12, at + 0.02, d, vel * 0.3))
        out[103 + v] = seq(ev, hp, total, 350 + v, 0.22, 5600)

    # 106-108 SNOW PHR — glock + wind bed.
    for v, (root, step, total) in enumerate([(79, 0.2, 2.6), (84, 0.18, 2.5), (76, 0.21, 2.7)]):
        ev = make_notes([0, 7, 12, 16, 19, 16, 12], root, step, 0.5)
        buf = np.zeros(n_samples(total))
        add(buf, seq(ev, gl, total, 360 + v, 0.28, 7400), 0.0)
        add(buf, wind(total - 0.1, 370 + v, 0.5, 480, 0.8) * 0.22, 0.0)
        out[106 + v] = fade(norm(reverb(buf, 1.5, 0.14, 7000, 380 + v)[:n_samples(total)], 0.9), 0.01, 0.08)

    # 109-111 ELF PHR — frantic toy piano.
    for v, (root, step, total) in enumerate([(84, 0.075, 1.7), (87, 0.07, 1.6), (81, 0.08, 1.8)]):
        ev = make_notes([0, 4, 7, 4, 0, 7, 12, 7, 4, 7, 12, 16], root, step, step * 1.2)
        out[109 + v] = seq(ev, tp, total, 390 + v, 0.16, 6000)

    # 112-114 NORTH PHR — bass bell + church bell + handbell.
    for v, (root, total) in enumerate([(48, 3.6), (43, 3.6), (45, 3.4)]):
        buf = np.zeros(n_samples(total))
        add(buf, bb(midi_freq(root), 2.4), 0.0, 0.85)
        add(buf, church_bell(midi_freq(root + 12), 2.8, 400 + v), 0.05, 0.55)
        add(buf, hb(midi_freq(root + 19), 2.0), 0.22, 0.32)
        add(buf, hb(midi_freq(root + 24), 2.0), 0.40, 0.25)
        out[112 + v] = fade(norm(reverb(buf, 2.2, 0.25, 5000, 420 + v)[:n_samples(total)], 0.9), 0.004, 0.1)

    # 115-127 INSTRUMENTS (single playable notes / timbres).
    out[115] = fade(norm(reverb(celesta(midi_freq(72), 1.9, 501), 1.3, 0.16, 6500, 502)[:n_samples(2.0)], 0.9), 0.002, 0.06)
    out[116] = seq([(79, 0.0, 1.0, 0.9), (84, 0.11, 0.9, 0.7), (91, 0.21, 1.0, 0.8), (88, 0.34, 0.9, 0.55)], mb, 1.9, 503, 0.2, 6500)
    out[117] = fade(norm(reverb(tubular(midi_freq(60), 3.4, 504), 1.8, 0.2, 5200, 505)[:n_samples(3.5)], 0.9), 0.002, 0.1)
    out[118] = sleigh_shake(1.9, 12.5, 506, bright=1.0, grains_per_hit=2)
    out[119] = fade(norm(reverb(glock(midi_freq(88), 1.8, 507), 1.3, 0.18, 7600, 508)[:n_samples(2.0)], 0.9), 0.001, 0.06)
    out[120] = seq([(72, 0.0, 0.9, 0.75), (76, 0.01, 0.9, 0.7), (79, 0.02, 0.9, 0.7)], hb, 2.4, 509, 0.22, 6000)
    out[121] = seq([(60, 0.0, 2.8, 0.7), (64, 0.03, 2.8, 0.65), (67, 0.05, 2.8, 0.65), (72, 0.07, 2.8, 0.5)], ch, 3.2, 510, 0.26, 5000)
    out[122] = fade(norm(reverb(church_bell(midi_freq(48), 4.4, 511), 2.2, 0.2, 4800, 512)[:n_samples(4.6)], 0.9), 0.003, 0.15)
    out[123] = fade(norm(reverb(toy_piano(midi_freq(72), 1.2, 513), 1.0, 0.14, 5200, 514)[:n_samples(1.5)], 0.9), 0.001, 0.05)
    out[124] = fade(norm(reverb(accordion(midi_freq(60), 2.2, 515), 1.2, 0.12, 5200, 516)[:n_samples(2.4)], 0.9), 0.004, 0.08)
    out[125] = seq([(60, 0.0, 1.4, 0.9), (72, 0.015, 1.2, 0.55)], hp, 2.1, 517, 0.2, 5800)
    out[126] = seq([(60, 0.0, 3.2, 0.7), (64, 0.04, 3.2, 0.65), (67, 0.06, 3.2, 0.65), (72, 0.09, 3.2, 0.35)], ch, 3.6, 518, 0.28, 4600)
    out[127] = fade(norm(reverb(bass_bell(midi_freq(36), 2.8, 519), 1.9, 0.18, 4600, 520)[:n_samples(3.0)], 0.9), 0.002, 0.1)
    return out


def build_one_shots():
    out = {}
    hb = lambda f, d: hand_bell(f, min(2.2, d + 1.2), seed=int(f) % 971 + 13)
    gl = lambda f, d: glock(f, min(1.8, d + 0.8), seed=int(f) % 983 + 7)
    cel = lambda f, d: celesta(f, min(2.2, d + 0.9), seed=int(f) % 997 + 3)
    tb = lambda f, d: tubular(f, min(3.0, d + 1.8), seed=int(f) % 977 + 11)
    out[128] = fade(norm(reverb(hand_bell(midi_freq(79), 1.7, 601), 1.2, 0.2, 6000, 602)[:n_samples(1.8)], 0.9), 0.001, 0.08)
    out[129] = norm(mix(hand_bell(midi_freq(76), 1.2, 603) * 0.8, clap(604, 3, 0.1) * 0.35), 0.9)
    out[130] = voice_or_fallback("Ho ho ho!", "Grandpa (English (US))", 0.85, 180, 605)
    out[131] = voice_or_fallback("Merry Christmas!", "Eddy (English (US))", 0.92, 175, 606)
    out[132] = voice_or_fallback("Ha ha ha ha!", "Grandpa (English (US))", 0.9, 190, 607)
    out[133] = norm(jingle_hit(608, 0.7, 18, 1.15), 0.9)
    out[134] = norm(snare(230, 0.05, 0.13, seed=609, pop=0.6), 0.9)
    out[135] = norm(mix(crinkle(0.55, 610, 70) * 0.6, kick(180, 60, 0.12, dur=0.3, click=0.5, seed=611) * 0.7, jingle_hit(612, 0.4, 8) * 0.3), 0.9)
    out[136] = seq([(72, 0.0, 0.5, 0.9), (76, 0.03, 0.5, 0.8), (79, 0.06, 0.5, 0.8), (84, 0.09, 0.8, 0.75)], hb, 1.5, 613, 0.22, 6200)
    out[137] = seq([(88, 0.0, 0.5, 0.85), (91, 0.04, 0.5, 0.8), (96, 0.08, 0.8, 0.7)], gl, 1.4, 614, 0.26, 7600)
    out[138] = fade(norm(reverb(glock(midi_freq(96), 1.3, 615), 1.1, 0.2, 8200, 616)[:n_samples(1.6)], 0.9), 0.001, 0.06)
    out[139] = voice_or_fallback("Hello hello!", "Junior", 1.22, 210, 617)
    out[140] = voice_or_fallback("Noel! Noel!", "Flo (English (US))", 1.05, 170, 618)
    out[141] = voice_or_fallback("Hooray! Merry Christmas!", "Samantha", 1.04, 175, 619)
    out[142] = clink([1480, 2210, 3350, 4480], 1.1, 621)
    out[143] = norm(mix(pour(1.2, 622, 300) * 0.6, clink([1120, 1890, 2770], 0.8, 623) * 0.4), 0.9)
    out[144] = norm(mix(block(620, 0.25, 624, ring=0.03) * 0.8, norm(kick(110, 50, 0.14, dur=0.35, click=0.1, seed=625)) * 0.7), 0.9)
    out[145] = norm(snare(260, 0.04, 0.07, seed=626, pop=0.8), 0.9)
    out[146] = crinkle(0.65, 627, 55, 900, 6000)
    out[147] = norm(mix(chime_tree(628, 0.9) * 0.7, clap(629, 3, 0.12) * 0.3), 0.9)
    out[148] = norm(mix(kick(95, 48, 0.24, dur=0.5, click=0.08, seed=630) * 0.8, crinkle(0.3, 631, 30) * 0.3), 0.9)
    out[149] = norm(mix(jingle_hit(632, 0.8, 15, 1.1) * 0.8, block(1400, 0.2, 633, ring=0.025) * 0.35), 0.9)
    out[150] = fade(norm(reverb(glock(3520, 1.4, 634), 1.1, 0.22, 8500, 635)[:n_samples(1.6)], 0.9), 0.001, 0.06)
    out[151] = norm(mix(block(2100, 0.2, 636, ring=0.025) * 0.6, kick(220, 80, 0.1, dur=0.25, click=0.3, seed=637) * 0.7), 0.9)
    out[152] = swept_noise(0.6, 1800, 700, 638, 0.7, 1.8)
    out[153] = voice_or_fallback("Ho ho! Ho ho ho!", "Eddy (English (UK))", 0.88, 180, 639)
    out[154] = seq([(72, 0.0, 0.45, 0.85), (76, 0.05, 0.45, 0.8), (79, 0.09, 0.45, 0.8), (84, 0.14, 0.9, 0.8)], cel, 1.6, 640, 0.22, 6200)
    out[155] = seq([(60, 0.0, 0.8, 0.9), (67, 0.02, 0.8, 0.7), (72, 0.05, 0.9, 0.7)], tb, 2.2, 641, 0.26, 5600)
    return out


def build_foley():
    out = {}
    out[156] = snow_crunch_burst(0.20, 701, steps=3, spacing=0.30)
    out[157] = snow_crunch_burst(0.22, 702, steps=4, spacing=0.34)
    out[158] = snow_crunch_burst(0.34, 703, steps=1, weight=1.2)
    out[159] = snow_crunch_burst(0.38, 704, steps=2, spacing=0.48, weight=1.1)
    out[160] = norm(mix(snow_crunch_burst(0.3, 705, steps=1) * 0.6, kick(100, 60, 0.1, dur=0.3, click=0.05, seed=706) * 0.5), 0.9)
    out[161] = norm(mix(
        np.concatenate([
            clink([3200, 4800, 7100], 0.5, 707, noise=0.5),
            clink([2600, 4300, 6600], 0.6, 708, noise=0.35),
            clink([3900, 5600, 8200], 0.5, 709, noise=0.5),
        ]), crinkle(0.9, 710, 30, 2000, 9000)[:n_samples(1.6)] * 0.25), 0.9)
    out[162] = norm(mix(swept_noise(1.2, 2200, 5200, 711, 1.4, 1.1) * 0.8, crinkle(1.1, 712, 35, 2500, 9000) * 0.3), 0.9)
    out[163] = fade(wind(4.2, 713, 0.25, 520, 0.55), 0.3, 0.6)
    out[164] = wind(4.0, 714, 1.0, 400, 1.0)
    out[165] = norm(mix(wind(4.2, 715, 1.25, 360, 1.2) * 0.85, swept_noise(1.0, 900, 2400, 716, 0.8, 1.5) * 0.35), 0.9)
    out[166] = sleigh_shake(2.3, 11.0, 717, 1.05, grains_per_hit=2)
    out[167] = fade(norm(np.concatenate([
        swept_noise(1.0, 500, 1600, 719, 0.7, 1.8) * 0.5,
        sleigh_shake(1.1, 12.0, 720, 1.0, grains_per_hit=2)[:n_samples(1.1)] * 0.8,
        swept_noise(1.0, 1600, 500, 721, 0.7, 1.8) * 0.45,
    ])[:n_samples(3.0)], 0.9), 0.02, 0.1)
    out[168] = fade(norm(np.concatenate([
        sleigh_shake(0.8, 12.0, 722, 1.0, grains_per_hit=2)[:n_samples(0.8)] * 0.7,
        snow_crunch_burst(0.3, 723, steps=2, spacing=0.22) * 0.6,
    ])[:n_samples(1.5)], 0.9), 0.006, 0.1)
    # Reindeer grunt: low wobbling harmonic + breathy noise puffs.
    def reindeer(dur, seed, f0=118.0):
        rng = np.random.default_rng(seed)
        t = time_axis(dur)
        vibr = 1 + 0.05 * np.sin(2 * np.pi * 7.5 * t) * np.exp(-t / 0.4)
        ph = 2 * np.pi * np.cumsum(f0 * np.exp(-t / 0.9) * vibr) / SR
        y = np.sign(np.sin(ph)) * 0.35 + np.sin(ph) * 0.5 + 0.25 * np.sin(2 * ph) + 0.15 * np.sin(3 * ph)
        y = filt(y, "low", 1400, 2) + 0.35 * filt(rng.standard_normal(len(t)), "band", (500, 2600), 2)
        env = np.minimum(1, t / 0.03) * np.exp(-t / (dur * 0.55)) * (0.55 + 0.45 * np.sin(2 * np.pi * 5.3 * t) ** 2)
        return fade(norm(y * env, 0.88, 1.3), 0.01, 0.05)
    out[169] = reindeer(1.25, 724)
    # Sleigh horn: brassy saw tones with a short two-note call.
    def horn(freq, dur, seed):
        t = time_axis(dur)
        rng = np.random.default_rng(seed)
        ph = 2 * np.pi * np.cumsum(freq * (1 + 0.006 * np.sin(2 * np.pi * 5.2 * t))) / SR
        y = sum((1.0 / k) * np.sin(k * ph + rng.uniform(0, 6)) for k in range(1, 9))
        y = filt(y, "low", 2400, 2)
        env = np.minimum(1, t / 0.045) * np.minimum(1, (dur - t) / 0.12)
        return fade(norm(y * env, 0.88), 0.008, 0.02)
    hb = np.zeros(n_samples(1.6))
    add(hb, horn(midi_freq(60), 0.55, 725), 0.0, 0.9)
    add(hb, horn(midi_freq(67), 0.75, 726), 0.52, 0.9)
    out[170] = fade(norm(reverb(hb, 1.2, 0.2, 4500, 727)[:n_samples(1.7)], 0.9), 0.005, 0.1)
    out[171] = fire(3.6, 728, 1.0)
    out[172] = fire(1.5, 729, 1.5)
    # Kettle whistle: rising pitched tone with breath noise.
    t = time_axis(2.0)
    f_wh = 1650 + 520 * (1 - np.exp(-t / 0.35)) * 0.3 + 60 * np.sin(2 * np.pi * 5.5 * t)
    ph = 2 * np.pi * np.cumsum(f_wh) / SR
    wh = (np.sin(ph) + 0.25 * np.sin(2 * ph)) * np.minimum(1, t / 0.25) * np.minimum(1, (2.0 - t) / 0.35)
    wh += 0.35 * filt(np.random.default_rng(730).standard_normal(len(t)), "band", (1400, 4200), 2)
    out[173] = fade(norm(wh, 0.82), 0.03, 0.08)
    out[174] = pour(2.2, 731, 460)
    out[175] = clink([1650, 2480, 3920, 5230], 1.0, 732, noise=0.2)
    # Spoon stir: repeated soft ceramic tinks.
    buf = np.zeros(n_samples(2.2))
    for i in range(8):
        add(buf, clink([2100 + (i % 3) * 180, 3400, 4900], 0.35, 733 + i, noise=0.1), 0.08 + i * 0.22, 0.55 + 0.15 * (i % 2))
    out[176] = fade(norm(buf, 0.85), 0.005, 0.08)
    out[177] = norm(mix(pour(1.6, 744, 250) * 0.7, fire(1.4, 745, 0.5)[:n_samples(2.0)] * 0.25), 0.88)
    # Feast table: cutlery clinks + murmur.
    buf = np.zeros(n_samples(3.2))
    rng = np.random.default_rng(746)
    for i in range(16):
        fr = rng.uniform(1300, 3600)
        add(buf, clink([fr, fr * 1.5, fr * 2.3], rng.uniform(0.35, 0.8), 747 + i), rng.uniform(0, 2.7), rng.uniform(0.15, 0.5))
    murmur = filt(np.random.default_rng(770).standard_normal(n_samples(3.2)), "band", (250, 1700), 2)
    murmur *= 0.35 + 0.25 * np.sin(2 * np.pi * 2.1 * time_axis(3.2)) * np.sin(2 * np.pi * 0.7 * time_axis(3.2))
    add(buf, norm(murmur, 0.5), 0.0, 0.5)
    out[178] = fade(norm(reverb(buf, 1.2, 0.16, 4500, 771)[:n_samples(3.2)], 0.86), 0.03, 0.2)
    # Crowd beds are layered voice phrases (say), with a noise murmur fallback.
    def crowd(lines, dur, seed, pitch=1.0, rate=170):
        buf = np.zeros(n_samples(dur))
        rng = np.random.default_rng(seed)
        for i, (text, voice) in enumerate(lines):
            sig = say_voice(text, voice, pitch * rng.uniform(0.9, 1.12), rate)
            if sig is not None:
                add(buf, sig, rng.uniform(0.0, max(0.05, dur - 1.2)), 0.6)
        murmur = filt(rng.standard_normal(len(buf)), "band", (220, 1500), 2)
        murmur *= 0.3 + 0.2 * np.sin(2 * np.pi * 0.9 * time_axis(dur)) ** 2
        add(buf, norm(murmur, 0.45), 0.0, 0.45)
        return fade(norm(reverb(buf, 1.4, 0.2, 4200, seed + 1)[:len(buf)], 0.86), 0.03, 0.2)
    out[179] = crowd([("Noel, Noel!", "Samantha"), ("Noel, Noel!", "Daniel"), ("Noel, Noel!", "Flo (English (US))"),
                      ("Oh night divine!", "Eddy (English (US))"), ("Noel!", "Karen")], 3.2, 772)
    out[180] = crowd([("Cheers! Merry Christmas!", "Samantha"), ("Ho ho ho!", "Grandpa (English (US))"),
                      ("Happy New Year!", "Daniel"), ("Cheers!", "Karen"), ("Hooray!", "Junior")], 3.2, 773)
    out[181] = norm(np.concatenate([
        voice_or_fallback("Ha ha ha ha ha!", "Grandpa (English (US))", 0.95, 200, 774),
        voice_or_fallback("Hee hee hee hee!", "Junior", 1.2, 220, 775),
    ]), 0.88)
    out[182] = norm(np.concatenate([
        voice_or_fallback("Yay!", "Junior", 1.25, 200, 776),
        voice_or_fallback("Hooray!", "Flo (English (US))", 1.2, 190, 777),
        voice_or_fallback("Yay!", "Bells", 1.1, 180, 778),
    ]), 0.88)
    out[183] = sleigh_shake(1.7, 19.0, 779, 1.1, grains_per_hit=2)
    # Church bells peal.
    buf = np.zeros(n_samples(4.4))
    add(buf, church_bell(midi_freq(48), 3.6, 780), 0.0, 0.85)
    add(buf, church_bell(midi_freq(52), 3.2, 781), 0.55, 0.7)
    add(buf, church_bell(midi_freq(55), 3.0, 782), 1.10, 0.7)
    add(buf, church_bell(midi_freq(60), 2.6, 783), 1.65, 0.6)
    out[184] = fade(norm(reverb(buf, 2.0, 0.22, 4600, 784)[:n_samples(4.4)], 0.9), 0.004, 0.2)
    # Clock chime: tick-tock + Westminster-like four-note chime.
    buf = np.zeros(n_samples(4.2))
    for i in range(8):
        add(buf, block(1500 if i % 2 == 0 else 1120, 0.12, 785 + i, ring=0.015), i * 0.5, 0.5)
    for i, m in enumerate([64, 60, 62, 55]):
        add(buf, tubular(midi_freq(m), 2.2, 795 + i), 0.4 + i * 0.62, 0.75)
    out[185] = fade(norm(reverb(buf, 1.6, 0.16, 5200, 800)[:n_samples(4.2)], 0.9), 0.004, 0.2)
    # Door bell ding-dong.
    buf = np.zeros(n_samples(2.2))
    add(buf, tubular(midi_freq(76), 1.6, 801), 0.0, 0.85)
    add(buf, tubular(midi_freq(72), 1.8, 802), 0.38, 0.85)
    out[186] = fade(norm(reverb(buf, 1.4, 0.18, 6000, 803)[:n_samples(2.2)], 0.9), 0.004, 0.1)
    # Door open: latch click + creak.
    t = time_axis(1.3)
    cr = np.sin(2 * np.pi * np.cumsum(120 + 50 * np.sin(2 * np.pi * 0.8 * t) + 18 * np.sin(2 * np.pi * 9.0 * t)) / SR)
    cr *= (0.4 + 0.6 * np.sin(2 * np.pi * 1.6 * t) ** 2) * np.sin(np.pi * np.clip(t / 1.3, 0, 1)) ** 1.2
    cr = filt(cr, "band", (180, 1600), 2)
    buf = np.zeros(n_samples(1.5))
    add(buf, block(900, 0.15, 804, ring=0.02), 0.0, 0.7)
    add(buf, norm(cr, 0.8), 0.18, 0.8)
    out[187] = fade(norm(buf, 0.86), 0.002, 0.08)
    # Door close: thump + latch.
    buf = np.zeros(n_samples(0.9))
    add(buf, kick(105, 52, 0.16, dur=0.4, click=0.12, seed=805), 0.0, 0.95)
    add(buf, block(1200, 0.16, 806, ring=0.02), 0.05, 0.55)
    add(buf, snare(230, 0.04, 0.07, seed=807, pop=0.5), 0.12, 0.35)
    out[188] = fade(norm(buf, 0.88), 0.001, 0.08)
    out[189] = crinkle(1.5, 808, 90)
    out[190] = crinkle(1.3, 809, 150, 1800, 10500)
    out[191] = norm(mix(swept_noise(0.72, 800, 5200, 810, 1.1, 1.2) * 0.6, crinkle(0.72, 811, 190, 1300, 10000) * 0.8), 0.9)
    # Ribbon cut: two metallic snips.
    buf = np.zeros(n_samples(0.9))
    for i in range(2):
        add(buf, norm(swept_noise(0.11, 5200, 7200, 812 + i, 2.0, 0.6), 0.8), i * 0.22, 0.9)
        add(buf, clink([4100, 6200, 8300], 0.18, 814 + i, noise=0.3), i * 0.22, 0.5)
    out[192] = fade(norm(buf, 0.86), 0.002, 0.05)
    # Box open: cardboard flap + rustle.
    buf = np.zeros(n_samples(1.1))
    add(buf, norm(swept_noise(0.3, 320, 1200, 816, 0.7, 1.2), 0.7), 0.0, 0.7)
    add(buf, crinkle(0.7, 817, 45, 700, 5200), 0.18, 0.6)
    add(buf, kick(130, 65, 0.09, dur=0.25, click=0.15, seed=818), 0.02, 0.45)
    out[193] = fade(norm(buf, 0.86), 0.004, 0.08)
    # Bow pop: pop + boing.
    t = time_axis(0.55)
    boing = np.sin(2 * np.pi * np.cumsum(420 + 140 * np.sin(2 * np.pi * 13 * t) * np.exp(-t / 0.18)) / SR) * np.exp(-t / 0.16)
    out[194] = fade(norm(np.concatenate([
        norm(snare(240, 0.05, 0.09, seed=819, pop=0.9), 0.9),
        norm(boing, 0.6) * 0.55,
    ]), 0.88), 0.001, 0.04)
    out[195] = crinkle(0.7, 820, 70, 1500, 9500)
    # Cracker: bang + paper + tiny jingle.
    def cracker(seed, big=False):
        buf = np.zeros(n_samples(1.5))
        add(buf, kick(190 if big else 170, 55, 0.15 if big else 0.10, dur=0.45, click=0.85, drive=2.2, seed=seed), 0.0, 1.0)
        add(buf, norm(filt(np.random.default_rng(seed + 1).standard_normal(n_samples(0.08)), "band", (900, 7000), 2) * np.exp(-time_axis(0.08) / 0.014), 1.0), 0.0, 0.9)
        add(buf, crinkle(0.75, seed + 2, 70), 0.18, 0.5)
        add(buf, jingle_hit(seed + 3, 0.45, 8), 0.12, 0.3)
        return fade(norm(reverb(buf, 0.9, 0.1, 5000, seed + 4)[:n_samples(1.5)], 0.9), 0.001, 0.08)
    out[196] = cracker(821, False)
    out[197] = cracker(826, True)
    # Toy squeak: two chirps.
    buf = np.zeros(n_samples(0.8))
    for i, (f0, f1, at, dur) in enumerate([(1800, 2900, 0.02, 0.16), (2300, 1700, 0.26, 0.2)]):
        t2 = time_axis(dur)
        ph = 2 * np.pi * np.cumsum(f0 + (f1 - f0) * t2 / dur) / SR
        chirp = (np.sin(ph) + 0.35 * np.sin(2 * ph)) * np.sin(np.pi * t2 / dur) ** 0.6
        add(buf, norm(chirp, 0.85), at, 0.9)
    out[198] = fade(norm(buf, 0.86), 0.002, 0.04)
    # Toy windup: accelerating ratchet clicks + spring whirr.
    buf = np.zeros(n_samples(1.7))
    at = 0.0
    gap = 0.11
    for i in range(18):
        add(buf, block(1500 + i * 25, 0.08, 830 + i, ring=0.012), at, 0.55 + 0.02 * i)
        at += gap
        gap = max(0.035, gap * 0.86)
    t2 = time_axis(1.3)
    spring = np.sin(2 * np.pi * np.cumsum(480 + 300 * t2 / 1.3) / SR) * (0.5 + 0.5 * np.sin(2 * np.pi * 38 * t2)) * np.sin(np.pi * t2 / 1.3)
    add(buf, norm(spring, 0.4), 0.05, 0.45)
    out[199] = fade(norm(buf, 0.86), 0.002, 0.06)
    # Toy drum: short snare roll + hit.
    buf = np.zeros(n_samples(1.2))
    for i in range(8):
        add(buf, tom(260, 190, 0.08, dur=0.2, seed=850 + i), i * 0.055, 0.35 + i * 0.06)
    add(buf, tom(230, 150, 0.2, dur=0.5, seed=861), 0.5, 0.9)
    out[200] = fade(norm(reverb(buf, 0.9, 0.12, 5000, 862)[:n_samples(1.2)], 0.88), 0.002, 0.06)
    # Nutcracker: hard double crack.
    buf = np.zeros(n_samples(0.7))
    add(buf, norm(snare(320, 0.03, 0.08, seed=863, pop=0.9, tone_mix=0.7), 0.9), 0.0, 0.9)
    add(buf, norm(snare(280, 0.035, 0.09, seed=864, pop=0.8, tone_mix=0.7), 0.9), 0.16, 0.85)
    out[201] = fade(norm(buf, 0.88), 0.001, 0.05)
    out[202] = voice_or_fallback("Hee hee hee hee hee!", "Jester", 1.25, 220, 865)
    out[203] = voice_or_fallback("Ho ho ho ho ho!", "Grandpa (English (US))", 0.82, 165, 866)
    out[204] = voice_or_fallback("Ho, ho, ho! Merry Christmas!", "Eddy (English (US))", 0.86, 170, 867)
    out[205] = reindeer(0.55, 868, f0=130.0)
    # Sleigh rumble: low rolling noise + gentle jingle.
    buf = np.zeros(n_samples(2.8))
    rng = np.random.default_rng(869)
    tt = time_axis(2.8)
    rum = filt(rng.standard_normal(len(tt)), "band", (45, 220), 2)
    rum *= 0.45 + 0.4 * np.sin(2 * np.pi * 6.5 * tt + 0.4 * np.sin(2 * np.pi * 0.8 * tt)) ** 2
    rum *= np.sin(np.pi * tt / 2.8) ** 0.6
    add(buf, norm(rum, 0.7), 0.0, 0.8)
    add(buf, sleigh_shake(2.4, 9.0, 870, 0.9), 0.1, 0.28)
    out[206] = fade(norm(buf, 0.86), 0.03, 0.2)
    # Sleigh crash: jingle burst + noisy thump.
    buf = np.zeros(n_samples(1.4))
    add(buf, jingle_hit(871, 1.0, 24, 1.15), 0.0, 0.9)
    add(buf, kick(170, 50, 0.2, dur=0.5, click=0.6, drive=2.0, seed=872), 0.02, 0.8)
    add(buf, crinkle(0.7, 873, 120, 900, 8000), 0.03, 0.4)
    out[207] = fade(norm(buf, 0.88), 0.001, 0.1)
    out[208] = chime_tree(874, 1.7)
    # Magic sparkle: rising crystal arpeggio.
    buf = np.zeros(n_samples(1.9))
    rng = np.random.default_rng(875)
    for i, m in enumerate([84, 88, 91, 96, 100, 103, 108]):
        add(buf, glock(midi_freq(m), 0.9, 876 + i), i * 0.075, 0.55 + 0.04 * i)
    for i in range(6):
        add(buf, sleigh_grain(890 + i, 0.1, 1.2), rng.uniform(0.1, 1.2), 0.18)
    out[209] = fade(norm(reverb(buf, 1.4, 0.22, 8000, 899)[:n_samples(1.9)], 0.88), 0.002, 0.1)
    # Wand chime: descending bell gliss.
    buf = np.zeros(n_samples(1.4))
    for i, m in enumerate([96, 91, 88, 84, 79]):
        add(buf, celesta(midi_freq(m), 0.9, 900 + i), i * 0.06, 0.8 - 0.06 * i)
    out[210] = fade(norm(reverb(buf, 1.2, 0.2, 7000, 906)[:n_samples(1.4)], 0.88), 0.002, 0.08)
    out[211] = swept_noise(0.9, 1500, 5200, 907, 1.0, 1.5)
    out[212] = swept_noise(1.1, 700, 1800, 908, 0.6, 1.3)
    # Winter thunder: low rolling rumble with crack.
    buf = np.zeros(n_samples(3.0))
    rng = np.random.default_rng(909)
    tt = time_axis(3.0)
    th = filt(np.cumsum(rng.standard_normal(len(tt))) * 0.03, "low", 140, 2)
    th = norm(th, 1.0) * np.exp(-tt / 0.9) * (0.55 + 0.45 * np.sin(2 * np.pi * 3.1 * tt) ** 2)
    add(buf, fade(th, 0.02, 0.5), 0.0, 0.95)
    add(buf, norm(filt(rng.standard_normal(n_samples(0.35)), "low", 1200, 2) * np.exp(-time_axis(0.35) / 0.07), 0.8), 0.06, 0.5)
    out[213] = fade(norm(buf, 0.88), 0.004, 0.3)
    # Fire whoosh: ignition.
    out[214] = fade(norm(swept_noise(0.95, 350, 2600, 910, 0.8, 1.2) * 0.9), 0.01, 0.12)
    # Bell swell: reverse-swell into handbell chord.
    env_t = time_axis(1.2)
    sw = wind(1.2, 911, 0.6, 500, 0.9)
    buf = np.zeros(n_samples(2.0))
    add(buf, sw * (env_t / 1.2) ** 2.5 * 0.6, 0.0)
    add(buf, hand_bell(midi_freq(72), 1.6, 912), 1.08, 0.9)
    add(buf, hand_bell(midi_freq(79), 1.6, 913), 1.1, 0.7)
    out[215] = fade(norm(reverb(buf, 1.2, 0.18, 5200, 914)[:n_samples(2.0)], 0.88), 0.01, 0.12)
    # Glass sparkle cluster.
    buf = np.zeros(n_samples(1.5))
    rng = np.random.default_rng(915)
    for i in range(9):
        fr = rng.uniform(2400, 7200)
        add(buf, clink([fr, fr * 1.47, fr * 2.09], rng.uniform(0.25, 0.6), 916 + i, noise=0.1), rng.uniform(0, 0.55), rng.uniform(0.35, 0.8))
    out[216] = fade(norm(reverb(buf, 1.2, 0.22, 8500, 930)[:n_samples(1.5)], 0.86), 0.002, 0.1)
    # Ice tingle: tiny high chimes.
    buf = np.zeros(n_samples(1.3))
    for i, f in enumerate([3520, 4186, 5274, 6272, 7040, 8372]):
        add(buf, clink([f, f * 1.5], 0.5, 931 + i, noise=0.05), i * 0.055, 0.75 - 0.05 * i)
    out[217] = fade(norm(reverb(buf, 1.0, 0.18, 9000, 940)[:n_samples(1.3)], 0.86), 0.001, 0.08)
    # Snowman plop: soft wet thump.
    t = time_axis(0.5)
    plop = np.sin(2 * np.pi * np.cumsum(70 + 110 * np.exp(-t / 0.035)) / SR) * np.exp(-t / 0.11)
    plop += 0.35 * filt(np.random.default_rng(941).standard_normal(len(t)), "band", (200, 1500), 2) * np.exp(-t / 0.05)
    out[218] = fade(norm(plop, 0.88, 1.2), 0.001, 0.06)
    out[219] = jingle_hit(942, 0.8, 10, 1.1)
    # Final bell: big church bell with shimmer and warm tail.
    buf = np.zeros(n_samples(4.2))
    add(buf, church_bell(midi_freq(48), 4.0, 943), 0.0, 0.95)
    add(buf, hand_bell(midi_freq(72), 3.0, 944), 0.09, 0.3)
    add(buf, hand_bell(midi_freq(76), 2.8, 945), 0.17, 0.25)
    out[220] = fade(norm(reverb(buf, 2.2, 0.22, 5000, 946)[:n_samples(4.2)], 0.9), 0.003, 0.2)
    return out


# ---------------------------------------------------------------------------
# Loopable Noel Kits (6-8 s, 4 bars)
# ---------------------------------------------------------------------------

def build_kits():
    kits = []
    # Common building blocks.
    def place(buf, sig, at, gain=1.0):
        add(buf, sig, at, gain)

    # Kit 1: "Noel Sleigh Groove" — 120 BPM, 4 bars = 8.0 s.
    bpm = 120.0
    beat = 60.0 / bpm
    bar = beat * 4
    total = bar * 4
    buf = np.zeros(n_samples(total + 0.6))
    k_h = kick(155, 46, 0.23, seed=1001, click=0.42)
    sn = snare(196, 0.075, 0.16, seed=1002, pop=0.3, jingle=0.25)
    ht = hat(0.035, 7200, seed=1003)
    jl = sleigh_grain(1004, 0.17)
    for b in range(16):
        at = b * beat
        if b % 4 in (0, 2):
            place(buf, k_h, at, 0.95)
        if b % 4 == 3:
            place(buf, k_h, at + beat * 0.5, 0.55)
        if b % 4 in (1, 3):
            place(buf, sn, at, 0.7)
        for e in range(2):
            place(buf, ht, at + e * beat * 0.5, 0.3 + 0.08 * e)
        place(buf, jl, at + beat * 0.25, 0.18)
        place(buf, jl, at + beat * 0.75, 0.14)
    bass_notes = [(36, 0), (36, 2), (39, 4), (39, 6), (36, 8), (36, 10), (43, 12), (39, 14)]
    for m, b in bass_notes:
        place(buf, bass_bell(midi_freq(m + 12), 1.6, 1005 + m), b * beat, 0.36)
    bell_line = [(72, 0), (76, 2), (79, 4), (84, 6), (79, 8), (76, 10), (74, 12), (72, 14)]
    for m, b in bell_line:
        place(buf, celesta(midi_freq(m), 1.2, 1100 + m), b * beat, 0.28)
    kits.append(fade(norm(buf[:n_samples(total)], 0.9), 0.002, 0.05))

    # Kit 2: "Jingle Break" — 126 BPM, 4 bars.
    bpm = 126.0
    beat = 60.0 / bpm
    bar = beat * 4
    total = bar * 4
    buf = np.zeros(n_samples(total + 0.6))
    for b in range(16):
        at = b * beat
        if b % 4 in (0, 2):
            place(buf, kick(150, 48, 0.21, seed=1201 + b, click=0.32), at, 0.92)
        if b % 4 == 2:
            place(buf, kick(150, 48, 0.21, seed=1220 + b, click=0.3), at + beat * 0.5, 0.55)
        if b % 4 in (1, 3):
            place(buf, snare(204, 0.065, 0.15, seed=1230 + b, jingle=0.45), at, 0.72)
        if b % 8 == 7:
            place(buf, snare(215, 0.05, 0.1, seed=1240, jingle=0.6), at + beat * 0.75, 0.5)
        for s in range(4):
            place(buf, sleigh_grain(1250 + b * 4 + s, 0.17), at + s * beat * 0.25, 0.25 if s % 2 else 0.34)
        place(buf, hat(0.028, 7800, seed=1300 + b), at + beat * 0.5, 0.28)
    for m, b in [(36, 0), (38, 3), (36, 4), (41, 6), (43, 8), (43, 10), (41, 12), (38, 14)]:
        place(buf, accordion(midi_freq(m + 12), 1.2, 1400 + m), b * beat, 0.3)
    for m, b in [(79, 1), (84, 5), (86, 9), (91, 13)]:
        place(buf, music_box(midi_freq(m), 1.0, 1500 + m), b * beat, 0.26)
    kits.append(fade(norm(buf[:n_samples(total)], 0.9), 0.002, 0.05))

    # Kit 3: "Music Box Sleigh" — 116 BPM, 4 bars.
    bpm = 116.0
    beat = 60.0 / bpm
    total = beat * 16
    buf = np.zeros(n_samples(total + 0.6))
    for b in range(16):
        at = b * beat
        if b % 4 in (0, 2):
            place(buf, kick(145, 48, 0.24, seed=1601, click=0.25, drive=1.2), at, 0.82)
        if b % 4 in (1, 3):
            place(buf, clap(1610 + b, 3, 0.1, 1500, 6000), at, 0.5)
        place(buf, sleigh_grain(1650 + b, 0.17, 1.0), at + beat * 0.5, 0.3)
        if b % 2 == 0:
            place(buf, shaker(0.25, 4, 1700 + b), at + beat * 0.25, 0.25)
    melody = [72, 76, 79, 84, 79, 76, 74, 79, 76, 72, 74, 76, 79, 84, 83, 79]
    for i, m in enumerate(melody):
        place(buf, music_box(midi_freq(m), 1.0, 1800 + i), i * beat * 0.5, 0.36)
    for m, b in [(48, 0), (43, 4), (45, 8), (48, 12)]:
        place(buf, harp(midi_freq(m), 2.2, 1900 + m), b * beat, 0.36)
    kits.append(fade(norm(buf[:n_samples(total)], 0.9), 0.002, 0.05))

    # Kit 4: "Bell Tower" — 112 BPM, half-time.
    bpm = 112.0
    beat = 60.0 / bpm
    total = beat * 16
    buf = np.zeros(n_samples(total + 1.0))
    for b in range(16):
        at = b * beat
        if b % 4 == 0:
            place(buf, church_bell(midi_freq(48 if b % 8 == 0 else 55), 3.2, 2001 + b), at, 0.55)
            place(buf, kick(132, 42, 0.32, seed=2020 + b, click=0.2), at, 0.9)
        if b % 4 == 2:
            place(buf, snare(176, 0.08, 0.2, seed=2030 + b, jingle=0.25), at, 0.55)
            place(buf, kick(132, 42, 0.32, seed=2040 + b, click=0.2), at, 0.55)
        if b % 2 == 1:
            place(buf, hand_bell(midi_freq(72 if b % 4 == 1 else 79), 1.6, 2050 + b), at, 0.3)
        place(buf, sleigh_grain(2060 + b, 0.17), at + beat * 0.5, 0.2)
    for m, b in [(36, 0), (36, 3), (43, 6), (41, 8), (36, 11), (38, 14)]:
        place(buf, bass_bell(midi_freq(m + 12), 2.0, 2070 + m), b * beat, 0.38)
    kits.append(fade(norm(buf[:n_samples(total)], 0.9), 0.003, 0.08))

    # Kit 5: "Toy March" — 132 BPM, 4 bars.
    bpm = 132.0
    beat = 60.0 / bpm
    total = beat * 16
    buf = np.zeros(n_samples(total + 0.6))
    for b in range(16):
        at = b * beat
        if b % 4 == 0:
            place(buf, tom(230, 134, 0.2, seed=2201, bell_mix=0.05), at, 0.7)
            place(buf, kick(160, 52, 0.18, seed=2202, click=0.3), at, 0.78)
        if b % 4 == 2:
            place(buf, tom(196, 112, 0.22, seed=2203), at, 0.72)
        if b % 4 in (1, 3):
            for r in range(3):
                place(buf, snare(235, 0.045, 0.09, seed=2210 + b + r, pop=0.25), at - 0.03 + r * 0.03, 0.36 + 0.12 * r)
        place(buf, block(1420 if b % 2 == 0 else 1080, 0.2, 2230 + b, jingle=0.2), at + beat * 0.5, 0.3)
        place(buf, sleigh_grain(2240 + b, 0.17, 1.1), at + beat * 0.25, 0.22)
    tune = [72, 72, 76, 76, 79, 79, 84, 0, 83, 83, 79, 79, 76, 76, 72, 0]
    for i, m in enumerate(tune):
        if m == 0:
            continue
        place(buf, toy_piano(midi_freq(m), 0.7, 2300 + i), i * beat * 0.5, 0.38)
    for m, b in [(48, 0), (43, 4), (45, 8), (48, 12)]:
        place(buf, accordion(midi_freq(m + 12), 1.2, 2400 + m), b * beat, 0.25)
    kits.append(fade(norm(buf[:n_samples(total)], 0.9), 0.002, 0.05))
    return kits


SAMPLE_NAMES = {
    1: "HOLLY KIK", 2: "SLEIGH KIK", 3: "FROST KIK", 4: "JINGLE KIK", 5: "STAR KIK",
    6: "SNOW KIK", 7: "CANDY KIK", 8: "BELL KIK", 9: "NORTH KIK", 10: "CHIMNEY KIK",
    11: "CRACKER SNARE", 12: "GIFT SNARE", 13: "SLEIGH SNARE", 14: "JINGLE SNARE",
    15: "FROST SNARE", 16: "RIBBON SNARE", 17: "HOLLY SNARE", 18: "ELF SNARE",
    19: "STAR SNARE", 20: "CRUNCH SNARE", 21: "SNOW CLAP", 22: "ELF CLAP",
    23: "CRACKER CLAP", 24: "JINGLE CLAP", 25: "HOLLY CLAP", 26: "SLEIGH BELL",
    27: "SLEIGH BELL A", 28: "SLEIGH BELL B", 29: "JINGLE BELLS", 30: "JINGLE BELL A",
    31: "BELL SHAKE", 32: "BELL TAMB", 33: "FESTIVE TAMB", 34: "STAR TAMB",
    35: "HOLLY TAMB", 36: "TAMBOURINE", 37: "GOLD TAMB", 38: "SILVER TAMB",
    39: "JINGLE HAT", 40: "BELL HAT", 41: "SLEIGH HAT", 42: "FROST HAT",
    43: "SNOW HAT", 44: "TICK HAT", 45: "CHIME HAT", 46: "CRYSTAL HAT",
    47: "ICE HAT", 48: "CANDY HAT", 49: "MINCE HAT", 50: "NOEL HAT",
    51: "BELL TOM A", 52: "BELL TOM B", 53: "BELL TOM C", 54: "SLEIGH TOM A",
    55: "SLEIGH TOM B", 56: "SLEIGH TOM C", 57: "FROST TOM A", 58: "FROST TOM B",
    59: "WOOD TOM A", 60: "WOOD TOM B", 61: "JINGLE BLOCK", 62: "SLEIGH BLOCK",
    63: "CANDY BLOCK", 64: "HOLLY SHAKER", 65: "SNOW SHAKER", 66: "FROST SHAKER",
    67: "STAR CHIME", 68: "BELL TREE", 69: "GIFT THUMP",
    70: "SLEIGH PHR A", 71: "SLEIGH PHR B", 72: "SLEIGH PHR C",
    73: "JINGLE PHR A", 74: "JINGLE PHR B", 75: "JINGLE PHR C",
    76: "SILENT PHR A", 77: "SILENT PHR B", 78: "SILENT PHR C",
    79: "NOEL PHR A", 80: "NOEL PHR B", 81: "NOEL PHR C",
    82: "FROST PHR A", 83: "FROST PHR B", 84: "FROST PHR C",
    85: "STAR PHR A", 86: "STAR PHR B", 87: "STAR PHR C",
    88: "BELL PHR A", 89: "BELL PHR B", 90: "BELL PHR C",
    91: "DELL PHR A", 92: "DELL PHR B", 93: "DELL PHR C",
    94: "CHOIR PHR A", 95: "CHOIR PHR B", 96: "CHOIR PHR C",
    97: "HOLLY PHR A", 98: "HOLLY PHR B", 99: "HOLLY PHR C",
    100: "CANDY PHR A", 101: "CANDY PHR B", 102: "CANDY PHR C",
    103: "GIFT PHR A", 104: "GIFT PHR B", 105: "GIFT PHR C",
    106: "SNOW PHR A", 107: "SNOW PHR B", 108: "SNOW PHR C",
    109: "ELF PHR A", 110: "ELF PHR B", 111: "ELF PHR C",
    112: "NORTH PHR A", 113: "NORTH PHR B", 114: "NORTH PHR C",
    115: "CELESTA", 116: "MUSIC BOX", 117: "TUBULAR BELL", 118: "SLEIGH BELLS",
    119: "GLOCKENSPIEL", 120: "HAND BELLS", 121: "CAROL CHOIR", 122: "CHURCH BELL",
    123: "TOY PIANO", 124: "ACCORDION", 125: "HARP", 126: "CHOIR PAD", 127: "BASS BELL",
    128: "BELL HIT", 129: "BELL STAB", 130: "HO HO HO", 131: "MERRY XMAS",
    132: "HA HA HA", 133: "JINGLE HIT", 134: "SLEIGH CRACK", 135: "CRACKER POP",
    136: "WISH STAB", 137: "FROST STAB", 138: "STAR DING", 139: "ELF HELLO",
    140: "NOEL VOICE", 141: "CHEERS", 142: "COCOA CLINK", 143: "MULLED WINE",
    144: "GIFT TAP", 145: "RIBBON SNAP", 146: "HOLLY RUSTLE", 147: "BELL TREE HIT",
    148: "CHIMNEY THUD", 149: "SLEIGH BELL HIT", 150: "ICE DING", 151: "CANDY DROP",
    152: "SNOW PFF", 153: "HO HO HA", 154: "FESTIVE STAB", 155: "YULE STAB",
    156: "SNOW STEP A", 157: "SNOW STEP B", 158: "SNOW STEP C", 159: "SNOW CRUNCH",
    160: "SNOW PACK", 161: "ICE CRACK", 162: "ICE SLIDE", 163: "SNOWFALL",
    164: "WINTER WIND", 165: "BLIZZARD", 166: "SLEIGH BELLS RUN", 167: "SLEIGH PASS",
    168: "SLEIGH STOP", 169: "REINDEER", 170: "SLEIGH HORN", 171: "CHIMNEY FIRE",
    172: "FIRE CRACKLE", 173: "KETTLE WHISTLE", 174: "COCOA POUR", 175: "CUP CLINK",
    176: "SPOON STIR", 177: "MULL WINE", 178: "FEAST TABLE", 179: "CAROL CROWD",
    180: "PARTY CROWD", 181: "LAUGHTER", 182: "KIDS CHEER", 183: "BELLS JINGLE",
    184: "CHURCH BELLS", 185: "CLOCK CHIME", 186: "DOOR BELL", 187: "DOOR OPEN",
    188: "DOOR CLOSE", 189: "GIFT WRAP A", 190: "GIFT WRAP B", 191: "GIFT TEAR",
    192: "RIBBON CUT", 193: "BOX OPEN", 194: "BOW POP", 195: "PAPER RUSTLE",
    196: "CRACKER A", 197: "CRACKER B", 198: "TOY SQUEAK", 199: "TOY WINDUP",
    200: "TOY DRUM", 201: "NUTCRACKER", 202: "ELF GIGGLE", 203: "SANTA LAUGH",
    204: "SANTA HO HO", 205: "REINDEER SNORT", 206: "SLEIGH RUMBLE", 207: "SLEIGH CRASH",
    208: "STAR TWINKLE", 209: "MAGIC SPARKLE", 210: "WAND CHIME", 211: "FROST WHOOSH",
    212: "SNOW WHOOSH", 213: "WINTER THUNDER", 214: "FIRE WHOOSH", 215: "BELL SWELL",
    216: "GLASS SPARKLE", 217: "ICE TINGLE", 218: "SNOWMAN PLOP", 219: "HOLLY JINGLE",
    220: "FINAL BELL",
}

KIT_NAMES = [
    "NOEL KIT 001",
    "NOEL KIT 002",
    "NOEL KIT 003",
    "NOEL KIT 004",
    "NOEL KIT 005",
]


def write_wav(path: Path, data: np.ndarray) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    x = np.asarray(data, dtype=np.float64)
    if x.ndim > 1:
        x = x.mean(axis=1)
    x = np.clip(x, -1.0, 1.0)
    # Short safety fades to avoid DC clicks at boundaries.
    x = fade(x, 0.0015, 0.004)
    pcm = np.round(x * 32767.0).astype("<i2")
    with wave.open(str(path), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(pcm.tobytes())


def main() -> None:
    OUT.mkdir(parents=True, exist_ok=True)
    KITS.mkdir(parents=True, exist_ok=True)
    # Remove stale WAVs from earlier runs.
    for p in OUT.glob("*.wav"):
        p.unlink()
    for p in KITS.glob("*.wav"):
        p.unlink()

    samples = {}
    for builder in (build_drums, build_phrases, build_one_shots, build_foley):
        chunk = builder()
        for k, v in chunk.items():
            if k in samples:
                raise RuntimeError(f"duplicate sample id {k}")
            samples[k] = v
    missing = [i for i in range(1, 221) if i not in samples]
    if missing:
        raise RuntimeError(f"missing sample ids: {missing}")

    total = 0.0
    for sid in range(1, 221):
        name = SAMPLE_NAMES[sid]
        x = samples[sid]
        path = OUT / f"{sid:03d} {name}.wav"
        write_wav(path, x)
        total += len(x) / SR
    kits = build_kits()
    for i, kit in enumerate(kits):
        write_wav(KITS / f"noel-kit-{i + 1:03d}.wav", kit)
        total += len(kit) / SR
    (OUT / "Sample-names.txt").write_text("\n".join(SAMPLE_NAMES[i] for i in range(1, 221)) + "\n")
    print(f"generated {len(samples)} samples + {len(kits)} kits, {total:.1f} s audio into {OUT}")


if __name__ == "__main__":
    main()
