"""STYXBORN procedural audio generator (Lane L4).

Synthesizes 4 seamless dark-mythic music loops and 27 layered, punchy combat/UI SFX as
16-bit PCM WAV files using numpy + scipy only.

Usage:  C:/Python313/python.exe scripts/tools/generate_audio.py

Music loops embed an RIFF `smpl` loop chunk so Godot's WAV importer auto-detects forward
looping (loop_mode "Detect from WAV"). All music tails are folded circularly (FFT reverb /
wrap-around note placement) so the loop point is click-free.
Deterministic: every random source is seeded, so re-runs are byte-identical.
"""
from __future__ import annotations

import os
import struct
import sys

import numpy as np
from scipy import signal

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
MUSIC_DIR = os.path.join(ROOT, "assets", "audio", "music")
SFX_DIR = os.path.join(ROOT, "assets", "audio", "sfx")

SR_SFX = 44100
SR_MUS = 32000
TAU = 2.0 * np.pi

_cache: dict = {}


# --------------------------------------------------------------------------------------
# DSP primitives
# --------------------------------------------------------------------------------------
def rng(seed: int) -> np.random.Generator:
    return np.random.default_rng(seed)


def tvec(dur: float, sr: int) -> np.ndarray:
    return np.arange(int(round(dur * sr)), dtype=np.float64) / sr


def midi(n: float) -> float:
    return 440.0 * 2.0 ** ((n - 69.0) / 12.0)


def lp(x: np.ndarray, fc: float, sr: int, order: int = 2) -> np.ndarray:
    fc = min(fc, sr * 0.45)
    sos = signal.butter(order, fc, btype="low", fs=sr, output="sos")
    return signal.sosfilt(sos, x)


def hp(x: np.ndarray, fc: float, sr: int, order: int = 2) -> np.ndarray:
    sos = signal.butter(order, min(fc, sr * 0.45), btype="high", fs=sr, output="sos")
    return signal.sosfilt(sos, x)


def bp(x: np.ndarray, lo: float, hi: float, sr: int, order: int = 2) -> np.ndarray:
    hi = min(hi, sr * 0.45)
    sos = signal.butter(order, [lo, hi], btype="band", fs=sr, output="sos")
    return signal.sosfilt(sos, x)


def noise(n: int, seed: int) -> np.ndarray:
    return rng(seed).uniform(-1.0, 1.0, n)


def expenv(t: np.ndarray, decay: float, attack: float = 0.002) -> np.ndarray:
    a = np.clip(t / max(attack, 1e-4), 0.0, 1.0)
    return a * np.exp(-t * decay)


def adsr(n: int, sr: int, a: float, d: float, s: float, r: float) -> np.ndarray:
    env = np.ones(n) * s
    na, nd, nr = int(a * sr), int(round(d * sr)), int(r * sr)
    na = min(na, n)
    if na > 0:
        env[:na] = np.linspace(0.0, 1.0, na, endpoint=False)
    nd = min(nd, max(0, n - na))
    if nd > 0:
        env[na:na + nd] = np.linspace(1.0, s, nd, endpoint=False)
    nr = min(nr, n)
    if nr > 0:
        env[n - nr:] *= np.linspace(1.0, 0.0, nr)
    return env


def phase_of(freq, sr: int, n: int) -> np.ndarray:
    f = np.broadcast_to(np.asarray(freq, dtype=np.float64), (n,))
    return np.cumsum(TAU * f / sr)


def saw_bl(freq, sr: int, n: int, k_max: int = 48) -> np.ndarray:
    ph = phase_of(freq, sr, n)
    fmax = float(np.max(np.broadcast_to(np.asarray(freq, dtype=np.float64), (n,))))
    k = int(max(1, min(k_max, (sr * 0.45) / max(fmax, 1.0))))
    out = np.zeros(n)
    for h in range(1, k + 1):
        out += np.sin(h * ph) / h
    return out * (2.0 / np.pi)


def square_bl(freq, sr: int, n: int, k_max: int = 40) -> np.ndarray:
    ph = phase_of(freq, sr, n)
    fmax = float(np.max(np.broadcast_to(np.asarray(freq, dtype=np.float64), (n,))))
    k = int(max(1, min(k_max, (sr * 0.45) / max(fmax, 1.0))))
    out = np.zeros(n)
    for h in range(1, k + 1, 2):
        out += np.sin(h * ph) / h
    return out * (4.0 / np.pi)


def sine(freq, sr: int, n: int) -> np.ndarray:
    return np.sin(phase_of(freq, sr, n))


def soft(x: np.ndarray, drive: float) -> np.ndarray:
    return np.tanh(x * drive) / np.tanh(drive)


def ks_pluck(freq: float, dur: float, sr: int, damp: float = 0.5, seed: int = 1) -> np.ndarray:
    """Karplus-Strong string via IIR comb (vectorised through lfilter)."""
    n = int(round(dur * sr))
    period = sr / freq
    L = int(period)
    frac = period - L
    x = np.zeros(n)
    burst = rng(seed).uniform(-1, 1, L + 2)
    burst = lp(burst, freq * 6.0, sr, 1)
    x[: L + 2] = burst
    decay = 0.996 - 0.002 * (freq / 800.0)
    a = decay
    den = np.zeros(L + 3)
    den[0] = 1.0
    den[L] = -a * damp * (1.0 - frac)
    den[L + 1] = -a * damp * frac + -a * (1.0 - damp) * (1.0 - frac)
    den[L + 2] = -a * (1.0 - damp) * frac
    y = signal.lfilter([1.0], den, x)
    return y / (np.max(np.abs(y)) + 1e-9)


def bell(freq: float, dur: float, sr: int, bright: float = 1.0, seed: int = 5) -> np.ndarray:
    t = tvec(dur, sr)
    ratios = [1.0, 2.0, 2.76, 4.07, 5.4, 6.8]
    amps = [1.0, 0.55, 0.5, 0.32, 0.22, 0.12]
    out = np.zeros_like(t)
    for i, (r, a) in enumerate(zip(ratios, amps)):
        decay = 3.0 + i * 2.4 / bright
        out += a * np.sin(TAU * freq * r * t + i) * np.exp(-t * decay)
    out *= np.clip(t / 0.002, 0, 1)
    return out / (np.max(np.abs(out)) + 1e-9)


def pitch_sweep(f0: float, f1: float, dur: float, sr: int, curve: float = 6.0) -> np.ndarray:
    t = tvec(dur, sr)
    f = f1 + (f0 - f1) * np.exp(-t * curve)
    return f


def circ_reverb(x: np.ndarray, sr: int, seconds: float, wet: float, seed: int, tone: float = 4500.0) -> np.ndarray:
    """Circular (seamless) FFT reverb for stereo (N,2) buffer."""
    n = x.shape[0]
    ln = int(round(seconds * sr))
    out = np.zeros_like(x)
    for ch in range(2):
        ir = rng(seed + ch * 17).normal(0.0, 1.0, ln)
        ir *= np.exp(-np.arange(ln) / sr * (6.9 / seconds))
        ir = lp(ir, tone, sr, 2)
        ir[: int(round(0.012 * sr))] *= np.linspace(0.0, 1.0, int(round(0.012 * sr)))
        ir /= (np.sqrt(np.sum(ir ** 2)) + 1e-9)
        irp = np.zeros(n)
        m = min(n, ln)
        irp[:m] = ir[:m]
        out[:, ch] = np.fft.irfft(np.fft.rfft(x[:, ch]) * np.fft.rfft(irp), n)
    return x * (1.0 - wet * 0.4) + out * wet


def circ_delay(x: np.ndarray, sr: int, delay_s: float, fb: float, wet: float, taps: int = 5) -> np.ndarray:
    out = x.copy()
    d = int(round(delay_s * sr))
    for i in range(1, taps + 1):
        sh = np.roll(x, d * i, axis=0)
        sh = sh[:, ::-1] if i % 2 == 1 else sh  # ping-pong
        out += sh * wet * (fb ** (i - 1))
    return out


def add_wrap(buf: np.ndarray, sig: np.ndarray, start: int, gain: float = 1.0, pan: float = 0.0) -> None:
    n = buf.shape[0]
    L = sig.shape[0]
    idx = (start + np.arange(L)) % n
    gl = gain * np.cos((pan + 1.0) * np.pi / 4.0)
    gr = gain * np.sin((pan + 1.0) * np.pi / 4.0)
    if L > n:
        np.add.at(buf[:, 0], idx, sig * gl)
        np.add.at(buf[:, 1], idx, sig * gr)
    else:
        buf[idx, 0] += sig * gl
        buf[idx, 1] += sig * gr


def normalize(x: np.ndarray, peak: float) -> np.ndarray:
    m = np.max(np.abs(x)) + 1e-9
    return x * (peak / m)


def write_wav(path: str, data: np.ndarray, sr: int, loop: bool = False) -> None:
    os.makedirs(os.path.dirname(path), exist_ok=True)
    arr = np.clip(data, -1.0, 1.0)
    pcm = (arr * 32767.0).astype("<i2")
    channels = 1 if pcm.ndim == 1 else pcm.shape[1]
    raw = pcm.tobytes()
    frames = pcm.shape[0]
    fmt = struct.pack("<HHIIHH", 1, channels, sr, sr * channels * 2, channels * 2, 16)
    chunks = b"fmt " + struct.pack("<I", len(fmt)) + fmt
    chunks += b"data" + struct.pack("<I", len(raw)) + raw
    if loop:
        smpl = struct.pack("<IIIIIIIII", 0, 0, int(1e9 / sr), 60, 0, 0, 0, 1, 0)
        smpl += struct.pack("<IIIIII", 0, 0, 0, frames - 1, 0, 0)
        chunks += b"smpl" + struct.pack("<I", len(smpl)) + smpl
    with open(path, "wb") as f:
        f.write(b"RIFF" + struct.pack("<I", 4 + len(chunks)) + b"WAVE" + chunks)


# --------------------------------------------------------------------------------------
# Music instruments (rendered at SR_MUS, mono arrays, cached)
# --------------------------------------------------------------------------------------
def _memo(key, fn):
    if key not in _cache:
        _cache[key] = fn()
    return _cache[key]


def kick(punch: float = 1.0) -> np.ndarray:
    def f():
        sr = SR_MUS
        t = tvec(0.34, sr)
        fr = 46.0 + 130.0 * np.exp(-t * 32.0)
        body = np.sin(np.cumsum(TAU * fr / sr)) * np.exp(-t * 9.0)
        click = hp(noise(len(t), 3), 2500, sr) * np.exp(-t * 180.0) * 0.35
        return soft(body * 1.2 + click, 1.8) * punch
    return _memo(("kick", punch), f)


def snare(open_: float = 1.0) -> np.ndarray:
    def f():
        sr = SR_MUS
        t = tvec(0.3, sr)
        nz = bp(noise(len(t), 4), 1200, 9000, sr) * np.exp(-t * 16.0)
        tone = np.sin(TAU * 188.0 * t * (1 + 0.15 * np.exp(-t * 40))) * np.exp(-t * 24.0)
        return soft(nz * 0.9 + tone * 0.8, 1.6) * open_
    return _memo(("snare", open_), f)


def hat(open_: bool = False) -> np.ndarray:
    def f():
        sr = SR_MUS
        t = tvec(0.28 if open_ else 0.06, sr)
        return hp(noise(len(t), 8 if open_ else 7), 6500, sr) * np.exp(-t * (11.0 if open_ else 60.0)) * 0.5
    return _memo(("hat", open_), f)


def tom(freq: float) -> np.ndarray:
    def f():
        sr = SR_MUS
        t = tvec(0.45, sr)
        fr = freq * (1.0 + 0.5 * np.exp(-t * 14.0))
        b = np.sin(np.cumsum(TAU * fr / sr)) * np.exp(-t * 7.0)
        s = hp(noise(len(t), 9), 1800, sr) * np.exp(-t * 90.0) * 0.25
        return b + s
    return _memo(("tom", round(freq, 1)), f)


def frame_drum(freq: float) -> np.ndarray:
    def f():
        sr = SR_MUS
        t = tvec(0.6, sr)
        fr = freq * (1.0 + 0.25 * np.exp(-t * 20.0))
        b = np.sin(np.cumsum(TAU * fr / sr)) * np.exp(-t * 6.0)
        s = bp(noise(len(t), 10), 200, 2000, sr) * np.exp(-t * 40.0) * 0.4
        return b + s
    return _memo(("fdrum", round(freq, 1)), f)


def sub_bass(freq: float, dur: float, grit: float = 0.0) -> np.ndarray:
    def f():
        sr = SR_MUS
        n = int(round(dur * sr))
        x = sine(freq, sr, n) + 0.35 * sine(freq * 2, sr, n) + grit * lp(saw_bl(freq, sr, n, 16), 900, sr)
        x = soft(x, 1.3 + grit)
        return x * adsr(n, sr, 0.006, 0.08, 0.8, min(0.05, dur * 0.4))
    return _memo(("sub", round(freq, 2), round(dur, 3), grit), f)


def chug(freq: float, dur: float, mute: float = 0.6) -> np.ndarray:
    """Distorted power-chord (root + fifth + octave) with palm-mute envelope."""
    def f():
        sr = SR_MUS
        n = int(round(dur * sr))
        x = np.zeros(n)
        for ratio, amp in ((1.0, 1.0), (1.5, 0.8), (2.0, 0.7)):
            x += amp * (saw_bl(freq * ratio, sr, n, 30) + saw_bl(freq * ratio * 1.004, sr, n, 30)) * 0.5
        x = hp(x, 70, sr)
        x = soft(x, 7.0)
        x = lp(x, 3400.0, sr, 3)
        x = x * 0.5 + lp(x, 900.0, sr) * 0.5
        t = np.arange(n) / sr
        env = np.exp(-t * (14.0 if mute > 0.5 else 3.2)) * np.clip(t / 0.004, 0, 1)
        if mute <= 0.5:
            env *= np.clip((dur - t) / 0.03, 0, 1)
        return x * env
    return _memo(("chug", round(freq, 2), round(dur, 3), mute > 0.5), f)


def lead_synth(freq: float, dur: float, bright: float = 1.0, vib: float = 0.012) -> np.ndarray:
    def f():
        sr = SR_MUS
        n = int(round(dur * sr))
        t = np.arange(n) / sr
        vibr = 1.0 + vib * np.sin(TAU * 5.6 * t) * np.clip((t - 0.12) / 0.2, 0, 1)
        x = saw_bl(freq * vibr, sr, n, 28) + saw_bl(freq * vibr * 1.007, sr, n, 28) + 0.5 * square_bl(freq * vibr * 0.5, sr, n, 12)
        x = soft(x * 0.5, 2.2)
        x = lp(x, 1500.0 + 3500.0 * bright, sr, 2)
        return x * adsr(n, sr, 0.008, 0.1, 0.78, min(0.12, dur * 0.5))
    return _memo(("lead", round(freq, 2), round(dur, 3), bright, vib), f)


def pad(freqs: tuple, dur: float, cutoff: float = 1400.0) -> np.ndarray:
    def f():
        sr = SR_MUS
        n = int(round(dur * sr))
        x = np.zeros(n)
        for fr in freqs:
            for det in (0.994, 1.0, 1.006):
                x += saw_bl(fr * det, sr, n, 20)
        x = lp(x / (len(freqs) * 3), cutoff, sr, 2)
        return x * adsr(n, sr, min(0.9, dur * 0.3), 0.3, 0.9, min(0.9, dur * 0.3))
    return _memo(("pad", freqs, round(dur, 3), cutoff), f)


def choir(freqs: tuple, dur: float, vowel: int = 0) -> np.ndarray:
    def f():
        sr = SR_MUS
        n = int(round(dur * sr))
        formants = [(650, 1100), (400, 800), (350, 2200)][vowel % 3]
        x = np.zeros(n)
        for fr in freqs:
            t = np.arange(n) / sr
            vibr = 1.0 + 0.006 * np.sin(TAU * 5.2 * t + fr)
            x += saw_bl(fr * vibr, sr, n, 24)
        x /= len(freqs)
        y = bp(x, formants[0] * 0.8, formants[0] * 1.25, sr, 2) * 1.2 + bp(x, formants[1] * 0.85, formants[1] * 1.2, sr, 2) * 0.6
        return y * adsr(n, sr, min(0.5, dur * 0.3), 0.2, 0.85, min(0.6, dur * 0.3))
    return _memo(("choir", freqs, round(dur, 3), vowel), f)


def brass(freqs: tuple, dur: float) -> np.ndarray:
    def f():
        sr = SR_MUS
        n = int(round(dur * sr))
        x = np.zeros(n)
        for fr in freqs:
            x += saw_bl(fr, sr, n, 24) + saw_bl(fr * 1.005, sr, n, 24)
        x = soft(x / (len(freqs) * 2), 2.5)
        t = np.arange(n) / sr
        cut = 500.0 + 3800.0 * np.clip(t / 0.08, 0, 1) * np.exp(-t * 1.5)
        a = lp(x, 900, sr, 2)
        b = lp(x, 4300, sr, 2)
        w = np.clip((cut - 500.0) / 3800.0, 0, 1)
        y = a * (1 - w) + b * w
        return y * adsr(n, sr, 0.015, 0.1, 0.8, min(0.15, dur * 0.4))
    return _memo(("brass", freqs, round(dur, 3)), f)


def pluck_lyre(freq: float, dur: float) -> np.ndarray:
    def f():
        sr = SR_MUS
        y = ks_pluck(freq, dur, sr, damp=0.55, seed=int(freq))
        y = y + 0.25 * np.sin(TAU * freq * 2 * np.arange(len(y)) / sr) * np.exp(-np.arange(len(y)) / sr * 9.0)
        return y * 0.9
    return _memo(("lyre", round(freq, 2), round(dur, 3)), f)


def shimmer_arp(freq: float, dur: float) -> np.ndarray:
    def f():
        sr = SR_MUS
        n = int(round(dur * sr))
        t = np.arange(n) / sr
        x = square_bl(freq, sr, n, 12) * 0.6 + saw_bl(freq * 2.0, sr, n, 10) * 0.4
        x = lp(x, 3200 + 2400 * np.exp(-0.0), sr, 2)
        return x * np.exp(-t * 11.0) * np.clip(t / 0.003, 0, 1)
    return _memo(("arp", round(freq, 2), round(dur, 3)), f)


def wind_bed(n: int, sr: int, seed: int, lo: float = 200, hi: float = 1400) -> np.ndarray:
    x = noise(n, seed)
    y = bp(x, lo, hi, sr, 2)
    t = np.arange(n) / n
    lfo = 0.55 + 0.45 * np.sin(TAU * (t * 2.0))  # integer cycles -> seamless
    return y * lfo


# --------------------------------------------------------------------------------------
# Music tracks
# --------------------------------------------------------------------------------------
class Grid:
    def __init__(self, bpm: float, bars: int, sr: int):
        self.bpm = bpm
        self.sr = sr
        self.spb = 60.0 / bpm  # seconds per beat
        self.bars = bars
        self.beats = bars * 4
        self.n = int(round(self.beats * self.spb * sr))
        self.buf = np.zeros((self.n, 2))

    def at(self, beat: float) -> int:
        return int(round(beat * self.spb * self.sr)) % self.n

    def put(self, sig: np.ndarray, beat: float, gain: float = 1.0, pan: float = 0.0) -> None:
        add_wrap(self.buf, sig, self.at(beat), gain, pan)

    def dur(self, beats: float) -> float:
        return beats * self.spb


def finish_music(g: Grid, rev_s: float, rev_wet: float, delay_beats: float, delay_wet: float, seed: int, target: float = 0.17) -> np.ndarray:
    x = g.buf
    if delay_wet > 0:
        x = circ_delay(x, g.sr, delay_beats * g.spb, 0.5, delay_wet, 4)
    x = circ_reverb(x, g.sr, rev_s, rev_wet, seed)
    # loudness-managed glue: set RMS first (loops sit well under the SFX layer), then soft-limit
    rms = float(np.sqrt(np.mean(x ** 2))) + 1e-9
    x = x * (target / rms)
    x = np.tanh(x * 1.15) / 1.15
    peak = float(np.max(np.abs(x)))
    if peak > 0.92:
        x = x * (0.92 / peak)
    return x


def make_hub() -> np.ndarray:
    """92 BPM D Dorian: Greek lyre arpeggios, frame drum, warm sub-drone, wind bed."""
    g = Grid(92.0, 8, SR_MUS)
    D = lambda n: midi(n)
    # chord roots per bar (MIDI): Dm, Dm, G, G, C, C, Am, Dm
    bars = [
        (50, (50, 57, 60, 65)),   # Dm7-ish
        (50, (50, 57, 62, 65)),
        (55, (55, 59, 62, 64)),   # G (Dorian IV)
        (55, (55, 59, 62, 66 - 2)),
        (48, (48, 55, 60, 64)),   # C maj7 (bVII)
        (48, (48, 55, 59, 64)),
        (57, (45, 52, 57, 60)),   # Am
        (50, (50, 57, 62, 65)),   # Dm
    ]
    # sub-drone + warm pad
    for b, (root, chord) in enumerate(bars):
        beat = b * 4
        g.put(sub_bass(D(root - 24), g.dur(4.0) * 1.02, 0.25), beat, 0.55, 0.0)
        g.put(pad(tuple(D(c) for c in chord[:3]), g.dur(4.4), 900.0), beat, 0.35, -0.3)
        g.put(pad(tuple(D(c + 12) for c in chord[1:4]), g.dur(4.4), 1500.0), beat, 0.2, 0.3)
    # lyre arpeggio: 8th notes up-down through chord tones
    for b, (root, chord) in enumerate(bars):
        order = [0, 1, 2, 3, 2, 1, 2, 1]
        for i in range(8):
            note = chord[order[i]] + 12
            vel = 0.55 if i % 2 == 0 else 0.38
            if i == 0:
                vel = 0.75
            g.put(pluck_lyre(D(note), g.dur(2.0)), b * 4 + i * 0.5, vel, -0.35 + 0.1 * (i % 3))
    # sparse lyre melody (D Dorian) bars 1-8
    mel = [(0, 74, 1.5), (1.5, 72, 0.5), (2, 69, 1.0), (3, 71, 1.0), (4, 72, 1.5), (5.5, 71, 0.5), (6, 69, 2.0),
           (8, 71, 1.0), (9, 74, 1.0), (10, 76, 2.0), (12, 74, 1.5), (13.5, 72, 0.5), (14, 71, 2.0),
           (16, 72, 1.0), (17, 76, 1.0), (18, 74, 1.5), (19.5, 72, 0.5), (20, 71, 1.0), (21, 69, 1.0), (22, 67, 2.0),
           (24, 69, 1.5), (25.5, 72, 0.5), (26, 74, 1.0), (27, 71, 1.0), (28, 69, 2.0), (30, 62 + 12, 2.0)]
    for beat, nt, d in mel:
        g.put(pluck_lyre(D(nt), g.dur(max(d, 1.2)) + 0.6), beat, 0.9, 0.25)
        g.put(bell(D(nt + 12), 1.6, SR_MUS, 0.7) * 0.18, beat, 0.5, 0.45)
    # frame drum heartbeat
    for b in range(8):
        g.put(frame_drum(D(38)), b * 4, 0.55, 0.0)
        g.put(frame_drum(D(41)), b * 4 + 2.5, 0.3, 0.1)
        if b % 2 == 1:
            g.put(frame_drum(D(45)), b * 4 + 3.5, 0.22, -0.1)
    # wind bed
    w = wind_bed(g.n, SR_MUS, 77)
    g.buf[:, 0] += w * 0.05
    g.buf[:, 1] += np.roll(w, 2000) * 0.05
    return finish_music(g, 3.2, 0.55, 0.75, 0.22, 100, 0.12)


def drums_combat(g: Grid, bars: int, pattern: str, hat16: bool = True) -> None:
    for b in range(bars):
        base = b * 4
        k = [0, 1.5, 2.5] if pattern == "rock" else [0, 0.75, 1.5, 2, 2.75, 3.5]
        if pattern == "gallop":
            k = [0, 0.5, 0.75, 1.5, 2, 2.5, 2.75, 3.5]
        if pattern == "blast":
            k = [i * 0.5 for i in range(8)]
        for kb in k:
            g.put(kick(), base + kb, 0.95 if kb % 1 == 0 else 0.7, 0.0)
        sn = [1, 3] if pattern != "blast" else [0.5 + i for i in range(4)]
        for sb in sn:
            g.put(snare(), base + sb, 0.85, 0.05)
        if pattern == "blast":
            for sb in (0.0, 1.0, 2.0, 3.0):
                g.put(snare(0.6), base + sb, 0.5, -0.05)
        step = 0.25 if hat16 else 0.5
        for i in range(int(4 / step)):
            beat = base + i * step
            if i % 2 == 1 and step == 0.5:
                g.put(hat(True), beat, 0.5, 0.25)
            else:
                g.put(hat(False), beat, 0.32 if (i % 4) else 0.5, 0.2 + 0.1 * (i % 2))
        # crash-ish open hat on bar start of every 4 bars
        if b % 4 == 0:
            g.put(hat(True), base, 0.9, 0.0)
        # tom fill at last bar of 4/8
        if b % 4 == 3:
            for j, tf in enumerate((60, 55, 50, 45)):
                g.put(tom(midi(tf - 12)), base + 3.0 + j * 0.25, 0.75, -0.3 + j * 0.2)


def make_combat() -> np.ndarray:
    """142 BPM D Phrygian dark mythic rock/synth anthem."""
    g = Grid(142.0, 16, SR_MUS)
    R = 38  # D2
    # riff: 8th-note gallop on D with b2/b3/4 punctuations
    riff_a = [0, 0, 12, 0, 0, 13, 0, 15,   0, 0, 12, 0, 0, 13, 12, 10]  # semitone offsets per 8th (2 bars -> 16 8ths)
    riff_b = [-2, -2, 10, -2, -2, 11, -2, 13,  -4, -4, 8, -4, -4, 9, -4, 10]  # Bb / C power: lower roots
    prog = [0, 0, 1, 1, 0, 0, 2, 3]  # 2-bar units across 16 bars
    for unit, p in enumerate(prog):
        riff = riff_a if p in (0, 2) else riff_b
        if p == 3:
            riff = [1, 1, 13, 1, 1, 12, 1, 13, 0, 0, 12, 0, 0, 13, 12, 10]
        for i in range(16):
            off = riff[i]
            beat = unit * 8 + i * 0.5
            hi_note = off >= 8
            note = R + off if off < 12 else R + off - 12
            gain = 0.85 if hi_note else 0.7
            g.put(chug(midi(note), g.dur(0.5) * 0.92), beat, gain, -0.3 if i % 2 == 0 else 0.3)
            g.put(chug(midi(note), g.dur(0.5) * 0.92), beat, gain * 0.75, 0.3 if i % 2 == 0 else -0.3)
            g.put(sub_bass(midi(note - 12), g.dur(0.5) * 0.95, 0.5), beat, 0.62, 0.0)
    # synth pad / choir wash
    chords = [(R + 12, R + 19, R + 24), (R + 13, R + 20, R + 25), (R + 10 + 12, R + 17 + 12, R + 24), (R + 12, R + 19, R + 27)]
    for b in range(16):
        c = chords[(b // 2) % 4] if b >= 8 else chords[0 if b % 4 < 2 else 1]
        g.put(pad(tuple(midi(x) for x in c), g.dur(4.4), 2000.0), b * 4, 0.3, 0.0)
        if b >= 4:
            g.put(choir(tuple(midi(x + 12) for x in c), g.dur(4.2), (b // 2) % 3), b * 4, 0.34, 0.0)
    # arp synth (16ths) in bars 5-16
    arp_notes = [0, 7, 12, 7, 13, 7, 12, 7]
    for b in range(4, 16):
        for i in range(16):
            nt = R + 24 + arp_notes[i % 8] + (1 if (b // 2) % 4 == 1 else 0)
            g.put(shimmer_arp(midi(nt), g.dur(0.25)), b * 4 + i * 0.25, 0.26, -0.5 + (i % 4) * 0.33)
    # lead hook (Phrygian) bars 9-16
    hook = [(0, 62 + 12, 1.0), (1, 63 + 12, 0.5), (1.5, 62 + 12, 0.5), (2, 58 + 12, 1.0), (3, 57 + 12, 1.0),
            (4, 62 + 12, 1.0), (5, 65 + 12, 0.5), (5.5, 63 + 12, 0.5), (6, 62 + 12, 2.0),
            (8, 63 + 12, 1.0), (9, 65 + 12, 0.5), (9.5, 67 + 12, 0.5), (10, 65 + 12, 1.0), (11, 63 + 12, 1.0),
            (12, 62 + 12, 2.0), (14, 60 + 12, 0.5), (14.5, 62 + 12, 1.5)]
    for rep in range(2):
        for beat, nt, d in hook:
            g.put(lead_synth(midi(nt + (12 if rep == 1 and beat >= 8 else 0)), g.dur(d) * 0.98 + 0.05, 1.0), 32 + beat + rep * 16, 0.55, 0.15)
    # brass stabs on the downbeat of 4-bar phrases
    for b in range(0, 16, 4):
        g.put(brass((midi(R + 12), midi(R + 19), midi(R + 24)), g.dur(1.0)), b * 4, 0.45, 0.0)
        g.put(brass((midi(R + 13), midi(R + 20), midi(R + 25)), g.dur(1.0)), b * 4 + 2.5, 0.32, 0.0)
    drums_combat(g, 16, "rock")
    return finish_music(g, 1.9, 0.32, 0.75, 0.16, 200, 0.17)


def make_boss(bpm: float, phase2: bool) -> np.ndarray:
    """E Phrygian-dominant Fury boss theme. p1 154 BPM, p2 166 BPM (more layers, double-time)."""
    g = Grid(bpm, 16, SR_MUS)
    R = 40  # E2
    # Phrygian dominant: E F G# A B C D
    gallop = [0, 0, 1, 0, 0, 4, 0, 3]  # offsets, per 8th, repeated
    gallop2 = [0, 1, 4, 1, 0, 3, 1, 0]
    for b in range(16):
        section = (b // 4) % 4
        for i in range(8):
            off = (gallop if section % 2 == 0 else gallop2)[i]
            if section == 3:
                off += 5 if i >= 4 else 0
            note = R + off
            beat = b * 4 + i * 0.5
            g.put(chug(midi(note), g.dur(0.5) * 0.9), beat, 0.85, -0.35 if i % 2 == 0 else 0.35)
            g.put(chug(midi(note), g.dur(0.5) * 0.9), beat, 0.7, 0.35 if i % 2 == 0 else -0.35)
            g.put(sub_bass(midi(note - 12), g.dur(0.5) * 0.95, 0.7), beat, 0.7, 0.0)
        # second half-bar 16ths gallop on guitar for phase 2
        if phase2:
            for i in range(8):
                g.put(chug(midi(R + gallop[i] + 12), g.dur(0.25) * 0.9), b * 4 + 2 + i * 0.25, 0.4, 0.0)
    # tremolo string-like saw stabs (orchestral hits) at phrase starts
    for b in range(0, 16, 2):
        c = (R + 12, R + 19, R + 24) if (b // 2) % 2 == 0 else (R + 13, R + 20, R + 25)
        g.put(brass(tuple(midi(x) for x in c), g.dur(1.5)), b * 4, 0.55, 0.0)
        if phase2:
            g.put(brass(tuple(midi(x + 12) for x in c), g.dur(0.75)), b * 4 + 3.0, 0.4, 0.0)
    # choir drone with dissonant semitone
    for b in range(0, 16, 2):
        n = (R + 12, R + 13, R + 19) if b % 4 == 0 else (R + 15, R + 20, R + 24)
        g.put(choir(tuple(midi(x) for x in n), g.dur(8.3), (b // 2) % 3), b * 4, 0.4, 0.0)
    # fast synth arps
    for b in range(16):
        for i in range(16 if phase2 else 8):
            step = 0.25 if phase2 else 0.5
            seq = [0, 4, 7, 12, 16, 12, 7, 4] if b % 2 == 0 else [1, 4, 8, 13, 16, 13, 8, 4]
            nt = R + 24 + seq[i % 8]
            g.put(shimmer_arp(midi(nt), g.dur(step)), b * 4 + i * step, 0.24 + (0.06 if phase2 else 0.0), -0.6 + (i % 4) * 0.4)
    # lead: wailing minor-second phrase
    lead = [(0, 76, 1.0), (1, 77, 0.5), (1.5, 80, 0.5), (2, 81, 1.5), (3.5, 80, 0.5),
            (4, 83, 1.0), (5, 81, 0.5), (5.5, 80, 0.5), (6, 77, 2.0)]
    for bar in range(8, 16, 2):
        for beat, nt, d in lead:
            g.put(lead_synth(midi(nt + (12 if phase2 else 0)), g.dur(d) * 0.98 + 0.05, 1.0, 0.02), bar * 4 + beat, 0.5 if not phase2 else 0.58, 0.1)
    if phase2:
        for bar in range(0, 8, 2):
            for beat, nt, d in lead:
                g.put(lead_synth(midi(nt), g.dur(d) * 0.98 + 0.05, 0.9, 0.02), bar * 4 + beat, 0.4, -0.1)
    drums_combat(g, 16, "blast" if phase2 else "gallop")
    # extra low war-drum toms on bar 3&4 of every 4 bars
    for b in range(16):
        if b % 4 in (2, 3):
            g.put(tom(midi(R - 12)), b * 4, 0.75, 0.0)
            g.put(tom(midi(R - 7)), b * 4 + 2, 0.6, 0.0)
    return finish_music(g, 2.1, 0.34, 0.75 if not phase2 else 0.5, 0.14, 300 + int(bpm), 0.185)


# --------------------------------------------------------------------------------------
# SFX
# --------------------------------------------------------------------------------------
def sfx_norm(x: np.ndarray, peak: float, fade_ms: float = 6.0) -> np.ndarray:
    x = x - np.mean(x)
    x = normalize(x, peak)
    n = int(SR_SFX * fade_ms / 1000.0)
    x[-n:] *= np.linspace(1.0, 0.0, n)
    x[: 8] *= np.linspace(0.0, 1.0, 8)
    return x


def whoosh(dur: float, f0: float, f1: float, q: float = 1.0, seed: int = 1, peak_at: float = 0.4) -> np.ndarray:
    sr = SR_SFX
    n = int(round(dur * sr))
    t = np.arange(n) / sr
    x = noise(n, seed)
    # time-varying band centre via blending 3 static band filters
    centers = np.geomspace(f0, f1, 5)
    outs = [bp(x, c * 0.6, c * 1.5, sr, 2) for c in centers]
    pos = np.linspace(0, 4, n)
    y = np.zeros(n)
    for i, o in enumerate(outs):
        w = np.clip(1.0 - np.abs(pos - i), 0.0, 1.0)
        y += o * w
    env = np.sin(np.clip(t / dur, 0, 1) ** peak_at * np.pi) ** 1.5
    return y * env


def thump(f0: float, f1: float, dur: float, decay: float, curve: float = 30.0) -> np.ndarray:
    sr = SR_SFX
    t = tvec(dur, sr)
    fr = f1 + (f0 - f1) * np.exp(-t * curve)
    return np.sin(np.cumsum(TAU * fr / sr)) * np.exp(-t * decay)


def crack(dur: float, decay: float, seed: int, lo: float = 1500.0) -> np.ndarray:
    sr = SR_SFX
    t = tvec(dur, sr)
    return hp(noise(len(t), seed), lo, sr) * np.exp(-t * decay)


def pad_to(x: np.ndarray, n: int) -> np.ndarray:
    out = np.zeros(n)
    m = min(n, len(x))
    out[:m] = x[:m]
    return out


def mix(layers, n: int) -> np.ndarray:
    out = np.zeros(n)
    for sig, gain, delay_s in layers:
        s = int(round(delay_s * SR_SFX))
        m = min(len(sig), n - s)
        if m > 0:
            out[s:s + m] += sig[:m] * gain
    return out


def reverb_mono(x: np.ndarray, seconds: float, wet: float, seed: int) -> np.ndarray:
    sr = SR_SFX
    ln = int(round(seconds * sr))
    ir = rng(seed).normal(0, 1, ln) * np.exp(-np.arange(ln) / sr * (6.9 / seconds))
    ir = lp(ir, 5000, sr, 1)
    ir /= np.sqrt(np.sum(ir ** 2)) + 1e-9
    full = signal.fftconvolve(x, ir)[: len(x) + ln]
    out = np.zeros(len(full))
    out[: len(x)] += x * (1 - wet * 0.5)
    out += full * wet
    return out


def sfx_swing(level: int) -> np.ndarray:
    sr = SR_SFX
    dur = (0.24, 0.26, 0.38)[level - 1]
    n = int(round(dur * sr))
    f_lo = (900, 700, 380)[level - 1]
    f_hi = (5200, 4600, 3200)[level - 1]
    sw = whoosh(dur, f_lo, f_hi, seed=10 + level)
    t = np.arange(n) / sr
    shing = np.zeros(n)
    base = (2400.0, 2100.0, 1500.0)[level - 1]
    for r, a in ((1.0, 1.0), (1.51, 0.5), (2.38, 0.3)):
        shing += a * np.sin(TAU * base * r * t * (1.0 + 0.05 * (t / dur))) * np.exp(-t * (30.0 + 10 * r)) * np.clip((t - 0.02) / 0.03, 0, 1)
    low = thump(200 - level * 30, 70, dur, 11.0, 18.0) * (0.25 + 0.2 * level) * np.clip(t / 0.04, 0, 1)
    x = sw * 1.0 + shing * 0.35 + low
    if level == 3:
        x += crack(dur, 14, 33, 800) * 0.3
    return sfx_norm(x, (0.58, 0.62, 0.78)[level - 1])


def sfx_hit_light() -> np.ndarray:
    n = int(round(0.2 * SR_SFX))
    x = mix([(thump(260, 95, 0.2, 22), 0.9, 0), (crack(0.2, 55, 41, 1800), 0.8, 0),
             (bp(noise(n, 42), 400, 3000, SR_SFX) * expenv(tvec(0.2, SR_SFX), 40), 0.6, 0)], n)
    return sfx_norm(soft(x, 1.8), 0.78)


def sfx_hit_heavy() -> np.ndarray:
    n = int(round(0.55 * SR_SFX))
    x = mix([(thump(180, 42, 0.55, 8, 22), 1.2, 0), (crack(0.3, 28, 51, 1200), 0.9, 0),
             (thump(500, 120, 0.1, 40), 0.5, 0),
             (lp(noise(n, 52), 600, SR_SFX) * expenv(tvec(0.55, SR_SFX), 10), 0.45, 0.01)], n)
    return sfx_norm(soft(x, 2.4), 0.9)


def sfx_hit_crit() -> np.ndarray:
    sr = SR_SFX
    n = int(round(0.8 * sr))
    t = tvec(0.8, sr)
    ring = np.zeros(n)
    for r, a in ((1.0, 1.0), (2.76, 0.6), (5.4, 0.35), (8.9, 0.2)):
        ring += a * np.sin(TAU * 1180 * r * t) * np.exp(-t * (6 + 3 * r))
    x = mix([(sfx_hit_heavy(), 1.0, 0), (ring, 0.55, 0.0), (thump(120, 30, 0.8, 5, 14), 0.8, 0),
             (whoosh(0.18, 1500, 7000, seed=61) * 0.5, 0.6, 0),
             (crack(0.25, 22, 62, 3000), 0.7, 0)], n)
    return sfx_norm(soft(x, 2.0), 0.97)


def sfx_wall_slam() -> np.ndarray:
    sr = SR_SFX
    n = int(round(1.1 * sr))
    t = tvec(1.1, sr)
    rumble = lp(noise(n, 70), 240, sr, 2) * np.exp(-t * 4.0)
    crunch = bp(noise(n, 71), 200, 4000, sr) * np.exp(-t * 14.0) * (0.5 + 0.5 * np.sign(noise(n, 72)))
    x = mix([(thump(110, 28, 1.1, 5.0, 12), 1.3, 0), (rumble, 1.0, 0), (crunch, 0.8, 0),
             (crack(0.12, 55, 73, 2000), 0.8, 0)], n)
    return sfx_norm(soft(x, 2.2), 0.95)


def sfx_deflect() -> np.ndarray:
    sr = SR_SFX
    b1 = bell(1318.5, 0.9, sr, 1.2)
    b2 = bell(1976.0, 0.8, sr, 1.0)
    n = int(round(0.95 * sr))
    x = mix([(b1, 0.9, 0), (b2, 0.6, 0.045), (crack(0.05, 120, 81, 5000), 0.7, 0), (bell(2637.0, 0.5, sr, 1.5), 0.35, 0.02)], n)
    return sfx_norm(x, 0.8)


def sfx_dash() -> np.ndarray:
    sr = SR_SFX
    n = int(round(0.34 * sr))
    sw = whoosh(0.34, 350, 5200, seed=91, peak_at=0.55)
    low = lp(noise(n, 92), 320, sr) * np.sin(np.linspace(0, np.pi, n)) ** 2
    return sfx_norm(sw * 1.0 + low * 0.6 + crack(0.34, 40, 93, 3500)[:n] * 0.15, 0.7)


def sfx_special_throw() -> np.ndarray:
    sr = SR_SFX
    n = int(round(0.36 * sr))
    t = tvec(0.36, sr)
    spin = np.sin(TAU * 8 * 14 * t / 1.0) * 0
    sw = whoosh(0.36, 700, 6000, seed=101, peak_at=0.5)
    tone = np.sin(np.cumsum(TAU * (900 + 1400 * t / 0.36) / sr)) * (0.5 + 0.5 * np.sin(TAU * 38 * t)) * np.exp(-t * 7)
    x = sw + tone * 0.25 + thump(240, 90, 0.36, 18) * 0.4 + spin
    return sfx_norm(x, 0.68)


def sfx_cast_fire() -> np.ndarray:
    sr = SR_SFX
    n = int(round(0.6 * sr))
    t = tvec(0.6, sr)
    sizzle = hp(noise(n, 111), 2500, sr) * np.exp(-t * 7) * (0.6 + 0.4 * np.sin(TAU * 60 * t))
    rise = whoosh(0.5, 300, 2500, seed=112, peak_at=0.6)
    x = mix([(thump(300, 55, 0.6, 7, 16), 1.0, 0), (sizzle, 0.6, 0.02), (rise, 0.7, 0), (crack(0.1, 60, 113, 1500), 0.7, 0)], n)
    return sfx_norm(soft(x, 1.8), 0.85)


def sfx_cast_pickup() -> np.ndarray:
    sr = SR_SFX
    n = int(round(0.3 * sr))
    t = tvec(0.3, sr)
    fr = 900 + 1600 * np.clip(t / 0.08, 0, 1)
    chirp = np.sin(np.cumsum(TAU * fr / sr)) * np.exp(-t * 16)
    x = mix([(chirp, 0.8, 0), (bell(2400, 0.28, sr, 2.0), 0.5, 0.02), (crack(0.03, 200, 121, 4000), 0.4, 0)], n)
    return sfx_norm(x, 0.6)


def sfx_call_wrath() -> np.ndarray:
    sr = SR_SFX
    dur = 1.8
    n = int(round(dur * sr))
    t = tvec(dur, sr)
    swell = np.zeros(n)
    for fr in (73.4, 110.0, 146.8, 220.0):
        swell += saw_bl(fr * (1 + 0.1 * (t / dur)), sr, n, 24)
    swell = lp(swell, 1800, sr) * (np.clip(t / 0.9, 0, 1) ** 2) * np.exp(-np.clip(t - 0.9, 0, None) * 2.2)
    thunder = lp(noise(n, 131), 400, sr) * np.exp(-np.clip(t - 0.8, 0, None) * 3.0) * (t > 0.8)
    boom = thump(140, 32, 1.0, 4.0, 14)
    choir_sig = np.zeros(n)
    for fr in (293.7, 440.0, 587.3):
        choir_sig += bp(saw_bl(fr, sr, n, 20), 600, 1400, sr)
    choir_sig *= np.clip(t / 0.7, 0, 1) * np.exp(-np.clip(t - 1.0, 0, None) * 3.5) * 0.6
    x = mix([(swell, 0.6, 0), (thunder, 1.0, 0), (boom, 1.1, 0.8), (crack(0.2, 20, 132, 1500), 0.8, 0.8),
             (choir_sig, 0.5, 0), (whoosh(0.8, 200, 4000, seed=133), 0.6, 0)], n)
    return sfx_norm(soft(reverb_mono(x, 0.8, 0.25, 134)[:n], 1.8), 0.95, 40)


def sfx_doom() -> np.ndarray:
    sr = SR_SFX
    n = int(round(0.8 * sr))
    t = tvec(0.8, sr)
    toll = bell(220.0, 0.8, sr, 0.5)
    fall = np.sin(np.cumsum(TAU * (160 - 90 * t / 0.8) / sr)) * np.exp(-t * 3.5)
    wh = bp(noise(n, 141), 1500, 6000, sr) * np.exp(-t * 6) * (0.6 + 0.4 * np.sin(TAU * 9 * t))
    x = mix([(toll, 0.9, 0), (fall, 0.9, 0), (wh, 0.4, 0.02), (bell(329.6, 0.6, sr, 0.5), 0.35, 0.04)], n)
    return sfx_norm(soft(x, 1.5), 0.75)


def sfx_lightning() -> np.ndarray:
    sr = SR_SFX
    n = int(round(0.55 * sr))
    t = tvec(0.55, sr)
    r = rng(151)
    gate = np.zeros(n)
    for k in range(9):
        s = int(r.uniform(0, 0.4) * sr)
        gate[s:s + int(r.uniform(0.01, 0.05) * sr)] = r.uniform(0.5, 1.0)
    cr = hp(noise(n, 152), 1800, sr) * (gate * 0.8 + np.exp(-t * 18))
    zap = np.sin(np.cumsum(TAU * (2200 + 1500 * np.sin(TAU * 31 * t)) / sr)) * np.exp(-t * 8) * 0.4
    buzz = square_bl(110, sr, n, 20) * np.exp(-t * 6) * 0.25
    return sfx_norm(soft(cr + zap + buzz, 1.6), 0.8)


def sfx_enemy_telegraph() -> np.ndarray:
    sr = SR_SFX
    n = int(round(0.42 * sr))
    t = tvec(0.42, sr)
    f = np.where(t < 0.18, 880.0, 1175.0)
    ping = np.zeros(n)
    for i, (a, b) in enumerate(((0.0, 0.18), (0.18, 0.42))):
        m = (t >= a) & (t < b)
        tt = t[m] - a
        fr = 880.0 if i == 0 else 1319.0
        ping[m] = (np.sin(TAU * fr * tt) + 0.5 * np.sin(TAU * fr * 2.01 * tt)) * np.exp(-tt * 13) * np.clip(tt / 0.003, 0, 1)
    buzz = square_bl(220.0, sr, n, 12) * np.exp(-t * 9) * 0.25
    del f
    return sfx_norm(ping + buzz, 0.72)


def sfx_enemy_death() -> np.ndarray:
    sr = SR_SFX
    n = int(round(0.7 * sr))
    t = tvec(0.7, sr)
    fall = saw_bl(520 * np.exp(-t * 3.2) + 60, sr, n, 20)
    fall = lp(fall, 1800, sr) * np.exp(-t * 5.5)
    poof = lp(noise(n, 161), 1800, sr) * np.exp(-t * 9)
    ember = hp(noise(n, 162), 4000, sr) * np.exp(-t * 4) * (0.5 + 0.5 * np.sign(noise(n, 163))) * 0.3
    x = mix([(fall, 0.6, 0), (poof, 0.8, 0), (thump(170, 50, 0.4, 12), 0.9, 0), (ember, 0.5, 0.03)], n)
    return sfx_norm(soft(x, 1.5), 0.82)


def sfx_boss_phase() -> np.ndarray:
    sr = SR_SFX
    dur = 2.2
    n = int(round(dur * sr))
    t = tvec(dur, sr)
    gong = np.zeros(n)
    for r, a in ((1.0, 1.0), (1.47, 0.7), (2.09, 0.55), (2.56, 0.4), (3.31, 0.3)):
        gong += a * np.sin(TAU * 98 * r * t + r) * np.exp(-t * (1.1 + 0.8 * r))
    drone = lp(saw_bl(55.0, sr, n, 24) + saw_bl(55.8, sr, n, 24), 600, sr) * np.clip(t / 0.5, 0, 1) * np.exp(-t * 1.0)
    brass_sig = lp(saw_bl(146.8, sr, n, 24) + saw_bl(185.0, sr, n, 24) + saw_bl(220.0, sr, n, 24), 2600, sr)
    brass_sig *= np.clip(t / 0.05, 0, 1) * np.exp(-t * 2.6)
    x = mix([(gong, 0.8, 0), (drone, 0.7, 0), (brass_sig, 0.35, 0), (thump(100, 30, 1.2, 4, 14), 1.0, 0),
             (whoosh(0.9, 150, 3000, seed=171), 0.5, 0), (crack(0.2, 18, 172, 1200), 0.6, 0)], n)
    return sfx_norm(soft(reverb_mono(x, 1.2, 0.3, 173)[:n], 1.6), 0.95, 50)


def sfx_boon_open() -> np.ndarray:
    sr = SR_SFX
    dur = 1.3
    n = int(round(dur * sr))
    notes = [587.3, 740.0, 880.0, 1174.7, 1480.0]  # D major pentatonic climb
    layers = []
    for i, f in enumerate(notes):
        layers.append((bell(f, 0.9, sr, 1.3) * 0.7 + ks_pluck(f, 0.9, sr, 0.5, i + 3) * 0.4, 0.7 - i * 0.05, i * 0.09))
    air = bp(noise(n, 181), 2500, 9000, sr) * np.sin(np.linspace(0, np.pi, n)) ** 2 * 0.12
    layers.append((air, 1.0, 0))
    layers.append((thump(110, 55, 0.5, 6, 10), 0.4, 0))
    x = mix(layers, n)
    return sfx_norm(reverb_mono(x, 0.7, 0.3, 182)[:n], 0.7, 40)


def sfx_boon_pick() -> np.ndarray:
    sr = SR_SFX
    dur = 1.6
    n = int(round(dur * sr))
    t = tvec(dur, sr)

    def fan(freqs, d, delay):
        s = np.zeros(int(round(d * sr)))
        tt = np.arange(len(s)) / sr
        for f in freqs:
            s += lp(saw_bl(f, sr, len(s), 24) + saw_bl(f * 1.004, sr, len(s), 24), 3200, sr)
        return s * adsr(len(s), sr, 0.01, 0.1, 0.7, 0.3) / len(freqs) * (1.0 if delay >= 0 else 0.0) * np.exp(-tt * 1.3)

    layers = [(fan([293.7, 369.99, 440.0], 0.5, 0), 0.6, 0.0),
              (fan([440.0, 554.4, 659.3], 1.2, 0), 0.7, 0.16),
              (bell(1760.0, 1.0, sr, 1.5), 0.45, 0.16),
              (bell(2349.0, 0.9, sr, 1.5), 0.3, 0.22),
              (thump(130, 50, 0.4, 7), 0.8, 0.16),
              (hp(noise(n, 191), 6000, sr) * np.exp(-t * 4) * 0.2, 1.0, 0.16)]
    x = mix(layers, n)
    return sfx_norm(reverb_mono(x, 0.9, 0.25, 192)[:n], 0.9, 60)


def sfx_door_unlock() -> np.ndarray:
    sr = SR_SFX
    dur = 1.1
    n = int(round(dur * sr))
    t = tvec(dur, sr)
    clunk = thump(150, 55, 0.4, 10)
    metal = bell(540.0, 0.5, sr, 1.0) * 0.6
    chain = np.zeros(n)
    r = rng(202)
    for k in range(10):
        s = int(r.uniform(0.05, 0.55) * sr)
        seg = bp(noise(int(round(0.03 * sr)), 203 + k), 2500, 7000, sr) * np.exp(-np.arange(int(round(0.03 * sr))) / sr * 90)
        chain[s:s + len(seg)] += seg
    grind = lp(noise(n, 204), 500, sr) * np.sin(np.linspace(0, np.pi, n)) ** 2 * 0.5
    thoom = thump(90, 32, 0.9, 5, 10)
    x = mix([(clunk, 0.8, 0), (metal, 0.5, 0.01), (chain, 0.5, 0), (grind, 0.5, 0.15), (thoom, 1.0, 0.35),
             (crack(0.08, 60, 205, 2500), 0.6, 0.35), (bell(1046.5, 0.6, sr, 1.5), 0.25, 0.4)], n)
    return sfx_norm(soft(x, 1.6), 0.85)


def sfx_urn_break() -> np.ndarray:
    sr = SR_SFX
    n = int(round(0.55 * sr))
    t = tvec(0.55, sr)
    r = rng(211)
    shards = np.zeros(n)
    for k in range(14):
        s = int(r.uniform(0.0, 0.3) * sr)
        f = r.uniform(1800, 5200)
        seg_t = np.arange(int(round(0.12 * sr))) / sr
        shards[s:s + len(seg_t)] += np.sin(TAU * f * seg_t) * np.exp(-seg_t * r.uniform(40, 90)) * r.uniform(0.2, 0.6)
    x = mix([(thump(240, 100, 0.2, 25), 0.8, 0), (crack(0.2, 30, 212, 900), 1.0, 0),
             (bp(noise(n, 213), 500, 3500, sr) * np.exp(-t * 11), 0.7, 0.01), (shards, 0.5, 0.02)], n)
    return sfx_norm(soft(x, 1.8), 0.82)


def sfx_trap_spike() -> np.ndarray:
    sr = SR_SFX
    n = int(round(0.28 * sr))
    t = tvec(0.28, sr)
    snick = crack(0.12, 50, 221, 3000)
    x = mix([(snick, 1.0, 0), (thump(200, 70, 0.25, 22), 0.9, 0.005), (bell(1900.0, 0.25, sr, 2.5), 0.3, 0)], n)
    return sfx_norm(soft(x, 1.8), 0.82)


def sfx_ui_hover() -> np.ndarray:
    sr = SR_SFX
    n = int(round(0.07 * sr))
    t = tvec(0.07, sr)
    x = np.sin(TAU * 1500 * t) * np.exp(-t * 60) + 0.4 * np.sin(TAU * 3010 * t) * np.exp(-t * 90)
    return sfx_norm(x, 0.34, 4)


def sfx_ui_confirm() -> np.ndarray:
    sr = SR_SFX
    n = int(round(0.32 * sr))
    x = mix([(bell(880.0, 0.3, sr, 2.0), 0.7, 0), (bell(1318.5, 0.28, sr, 2.0), 0.8, 0.07), (thump(160, 80, 0.1, 30), 0.35, 0)], n)
    return sfx_norm(x, 0.5)


def sfx_death_defiance() -> np.ndarray:
    sr = SR_SFX
    dur = 1.7
    n = int(round(dur * sr))
    t = tvec(dur, sr)
    beats = np.zeros(n)
    for s in (0.0, 0.22, 0.62, 0.84):
        seg = thump(95, 40, 0.3, 14, 18)
        i = int(s * sr)
        beats[i:i + len(seg)] += seg * (0.9 if s in (0.0, 0.62) else 0.6)
    chorus = np.zeros(n)
    for f in (261.6, 329.6, 392.0, 523.3):
        chorus += bp(saw_bl(f, sr, n, 20), 500, 1600, sr)
    chorus *= np.clip((t - 0.7) / 0.35, 0, 1) * np.exp(-np.clip(t - 1.0, 0, None) * 2.6) * 0.45
    burst = bell(1568.0, 1.0, sr, 1.4)
    air = hp(noise(n, 231), 3500, sr) * np.exp(-np.clip(t - 0.7, 0, None) * 4) * (t > 0.7) * 0.25
    x = mix([(beats, 1.0, 0), (chorus, 1.0, 0), (burst, 0.5, 0.7), (bell(2093.0, 0.9, sr, 1.4), 0.3, 0.72), (air, 1.0, 0)], n)
    return sfx_norm(reverb_mono(x, 0.9, 0.3, 232)[:n], 0.88, 50)


def sfx_player_hurt() -> np.ndarray:
    sr = SR_SFX
    n = int(round(0.38 * sr))
    t = tvec(0.38, sr)
    grunt = saw_bl(150 * np.exp(-t * 2.5) + 70, sr, n, 20)
    grunt = bp(grunt, 200, 1400, sr) * np.exp(-t * 9)
    x = mix([(thump(220, 70, 0.3, 14), 0.9, 0), (crack(0.18, 35, 241, 1500), 0.8, 0), (grunt, 0.8, 0.005),
             (bell(740.0, 0.3, sr, 0.5) * 0.4, 0.4, 0.0)], n)
    return sfx_norm(soft(x, 2.0), 0.88)


SFX = {
    "blade_swing_1": lambda: sfx_swing(1),
    "blade_swing_2": lambda: sfx_swing(2),
    "blade_swing_3": lambda: sfx_swing(3),
    "hit_light": sfx_hit_light,
    "hit_heavy": sfx_hit_heavy,
    "hit_crit": sfx_hit_crit,
    "wall_slam": sfx_wall_slam,
    "deflect_chime": sfx_deflect,
    "dash_whoosh": sfx_dash,
    "special_throw": sfx_special_throw,
    "cast_fire": sfx_cast_fire,
    "cast_pickup": sfx_cast_pickup,
    "call_wrath": sfx_call_wrath,
    "doom_proc": sfx_doom,
    "lightning_chain": sfx_lightning,
    "enemy_telegraph": sfx_enemy_telegraph,
    "enemy_death": sfx_enemy_death,
    "boss_phase": sfx_boss_phase,
    "boon_open": sfx_boon_open,
    "boon_pick": sfx_boon_pick,
    "door_unlock": sfx_door_unlock,
    "urn_break": sfx_urn_break,
    "trap_spike": sfx_trap_spike,
    "ui_hover": sfx_ui_hover,
    "ui_confirm": sfx_ui_confirm,
    "death_defiance": sfx_death_defiance,
    "player_hurt": sfx_player_hurt,
}

MUSIC = {
    "hub": make_hub,
    "combat": make_combat,
    "boss_p1": lambda: make_boss(154.0, False),
    "boss_p2": lambda: make_boss(166.0, True),
}


def main() -> int:
    assert len(SFX) == 27, len(SFX)
    for name, fn in SFX.items():
        data = fn()
        assert np.all(np.isfinite(data)), name
        write_wav(os.path.join(SFX_DIR, name + ".wav"), data, SR_SFX)
        print(f"sfx   {name:<16} {len(data) / SR_SFX:5.2f}s peak={np.max(np.abs(data)):.2f}")
    for name, fn in MUSIC.items():
        data = fn()
        assert np.all(np.isfinite(data)), name
        write_wav(os.path.join(MUSIC_DIR, name + ".wav"), data, SR_MUS, loop=True)
        print(f"music {name:<16} {data.shape[0] / SR_MUS:6.2f}s peak={np.max(np.abs(data)):.2f}")
    print("AUDIO_GENERATED: 4 music loops + 27 sfx")
    return 0


if __name__ == "__main__":
    sys.exit(main())
