"""Shared building blocks for the game's synthesised audio (numpy + scipy, no samples).

Everything here is deterministic: the same seed always rebuilds the same file.
Functions with `loop=True` treat the buffer as a circle, so the result repeats with no seam.
"""
import os
import subprocess
import wave

import numpy as np
from scipy.signal import fftconvolve, lfilter, resample_poly, sosfilt, butter

SR = 44100
ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
GENERATED = os.path.join(ROOT, "assets", "audio", "generated")
PREVIEW = os.path.join(ROOT, "build", "audio_preview")


def secs(seconds):
    return int(round(seconds * SR))


def db(value):
    return 10.0 ** (value / 20.0)


def times(n):
    return np.arange(n) / SR


# ------------------------------------------------------------ envelopes

def decay(n, attack, tau, power=1.0):
    """Smooth (raised cosine) attack, then exponential fall with time constant tau."""
    t = times(n)
    rise = np.where(t < attack, 0.5 - 0.5 * np.cos(np.pi * np.minimum(t / max(attack, 1e-6), 1.0)), 1.0)
    return rise * np.exp(-(np.maximum(t - attack, 0.0) / tau) ** power)


def curve(n, points):
    """Smooth curve through (fraction of length, value) points."""
    x = np.linspace(0.0, 1.0, n)
    px, py = zip(*points)
    out = np.empty(n)
    index = np.clip(np.searchsorted(px, x, side="right") - 1, 0, len(px) - 2)
    px, py = np.array(px, float), np.array(py, float)
    u = np.clip((x - px[index]) / np.maximum(px[index + 1] - px[index], 1e-9), 0.0, 1.0)
    u = u * u * (3.0 - 2.0 * u)
    out[:] = py[index] + (py[index + 1] - py[index]) * u
    return out


def turbulence(n, rng, rate, depth):
    """Random flicker around 1.0: band-limited noise up to `rate` Hz (periodic over n)."""
    spectrum = np.zeros(n // 2 + 1, complex)
    top = max(2, int(rate * n / SR))
    top = min(top, len(spectrum) - 1)
    k = np.arange(1, top + 1)
    spectrum[1:top + 1] = rng.normal(size=top) + 1j * rng.normal(size=top)
    spectrum[1:top + 1] *= (k / top + 0.15) ** -0.5
    x = np.fft.irfft(spectrum, n)
    x /= x.std() + 1e-12
    return np.exp(depth * np.clip(x, -2.5, 2.2))


# ------------------------------------------------------------ noise

def band_noise(n, rng, low, high, slope=1.0):
    """Noise between low and high Hz with soft shoulders (periodic over n), unit RMS."""
    f = np.maximum(np.fft.rfftfreq(n, 1.0 / SR), 1.0)
    shape = 1.0 / np.sqrt((1.0 + (low / f) ** (4 * slope)) * (1.0 + (f / high) ** (4 * slope)))
    shape /= np.sqrt(f)  # pink base: closer to moving air than white noise
    x = np.fft.irfft(np.fft.rfft(rng.normal(size=n)) * shape, n)
    return x / (x.std() + 1e-12)


def moving_noise(n, rng, center, width, loop=False):
    """Noise whose centre frequency (Hz curve) and width (octaves, number or curve) change over time."""
    size, hop = 1024, 256
    pad = 0 if loop else size
    total = n + 2 * pad
    total += (-total) % hop
    source = rng.normal(size=total)
    center = np.pad(np.broadcast_to(center, (n,)), (pad, total - n - pad), mode="edge")
    width = np.pad(np.broadcast_to(width, (n,)).astype(float), (pad, total - n - pad), mode="edge")
    window = np.hanning(size + 1)[:-1]
    octave = np.log2(np.maximum(np.fft.rfftfreq(size, 1.0 / SR), 10.0))
    out = np.zeros(total)
    for start in range(0, total, hop):
        index = np.arange(start, start + size) % total
        mid = index[size // 2]
        shape = np.exp(-0.5 * ((octave - np.log2(center[mid])) / width[mid]) ** 2)
        shape *= 2.0 ** (-0.5 * (octave - np.log2(center[mid])))
        out[index] += np.fft.irfft(np.fft.rfft(source[index] * window) * shape, size) * window
    out = out[pad:pad + n]
    return out / (out.std() + 1e-12)


def crackle(n, rng, rate, low=900.0, high=7000.0, loop=False):
    """Fire pops: sparse damped resonances with a power-law loudness. `rate` is pops/s, number or curve."""
    out = np.zeros(n)
    chance = np.broadcast_to(rate, (n,)) / SR
    for start in np.flatnonzero(rng.random(n) < chance):
        freq = low * (high / low) ** rng.random()
        tau = rng.uniform(0.0006, 0.0035) * (2500.0 / freq) ** 0.3
        m = int(tau * 7 * SR)
        t = times(m)
        pop = np.exp(-t / tau) * (np.sin(2 * np.pi * freq * t) + 0.7 * rng.normal(size=m) * np.exp(-t / (tau * 0.4)))
        pop *= rng.choice((-1.0, 1.0)) * min(rng.pareto(2.2) + 0.15, 3.0)
        index = np.arange(start, start + m)
        if loop:
            np.add.at(out, index % n, pop)
        else:
            keep = index < n
            out[index[keep]] += pop[keep]
    return out


# ------------------------------------------------------------ tones

def thump(n, start, end, sweep, tau, attack=0.0015, drive=1.0):
    """Falling low tone; drive adds harmonics so small speakers still show it."""
    t = times(n)
    freq = end + (start - end) * np.exp(-t / sweep)
    x = np.sin(2 * np.pi * np.cumsum(freq) / SR)
    if drive > 1.0:
        x = np.tanh(x * drive) / np.tanh(drive)
    return x * decay(n, attack, tau)


def modes(n, partials, rng=None, detune=0.0):
    """Sum of damped sines: (freq, gain, decay time) - struck skin, wood, metal."""
    t = times(n)
    out = np.zeros(n)
    for freq, gain, tau in partials:
        shift = 1.0 + (rng.uniform(-detune, detune) if rng is not None else 0.0)
        out += gain * np.exp(-t / tau) * np.sin(2 * np.pi * freq * shift * t)
    return out


def click(n, rng, low, high, tau):
    return band_noise(n, rng, low, high) * decay(n, 0.0003, tau)


# ------------------------------------------------------------ space and dynamics

def filt(x, kind, freq, order=2):
    return sosfilt(butter(order, freq, kind, fs=SR, output="sos"), x, axis=0)


def room(seconds, rng, brightness=4000.0, predelay=0.006):
    """Impulse response of a small synthetic space: a few early echoes, then a darkening tail."""
    n = secs(seconds * 1.3)
    t = times(n)
    tail = np.zeros(n)
    for low, high, scale in ((60, 400, 1.0), (400, 1800, 0.8), (1800, brightness * 1.6, 0.5)):
        tail += band_noise(n, rng, low, high) * np.exp(-6.9 * t / (seconds * scale)) * (0.6 if low < 100 else 1.0)
    tail *= np.minimum(t / 0.012, 1.0)
    tail[:secs(0.05)] *= 0.7
    for _ in range(6):
        tail[secs(rng.uniform(0.004, 0.045))] += rng.choice((-1, 1)) * rng.uniform(2.0, 5.0)
    out = np.concatenate([np.zeros(secs(predelay)), tail])
    return out / np.sqrt(np.sum(out ** 2))


def add_room(x, ir, amount, extra=None, loop=False):
    """Mixes a reverb under x. loop=True folds the tail back onto the start."""
    if loop:
        wet = np.fft.irfft(np.fft.rfft(x) * np.fft.rfft(fold(ir, len(x))), len(x))
        return x + amount * wet
    extra = len(ir) if extra is None else secs(extra)
    # Close the dry sound over its last quarter: a layer still ringing at the end would click.
    m = len(x) // 4
    x = np.concatenate([x[:-m], x[-m:] * np.cos(np.linspace(0, np.pi / 2, m)) ** 2])
    wet = fftconvolve(x, ir)[:len(x) + extra]
    out = np.zeros(len(wet))
    out[:len(x)] = x
    return out + amount * wet


def fold(x, n):
    """Wraps a buffer onto a circle of n samples."""
    padded = np.zeros(-(-len(x) // n) * n)
    padded[:len(x)] = x
    return padded.reshape(-1, n).sum(axis=0)


def saturate(x, drive):
    """Gentle tape-like saturation at unchanged small-signal level, 4x oversampled against aliasing."""
    peak = np.abs(x).max() + 1e-12
    up = resample_poly(x / peak, 4, 1, axis=0)
    return resample_poly(np.tanh(up * drive) / drive, 1, 4, axis=0)[:len(x)] * peak


def limit(x, ceiling, release=0.05, loop=False):
    """Look-ahead peak limiter (stereo linked). loop=True settles the gain around the circle first."""
    level = np.abs(x) if x.ndim == 1 else np.abs(x).max(axis=1)
    need = np.minimum(1.0, ceiling / np.maximum(level, 1e-9))
    if need.min() >= 1.0:
        return x
    if loop:
        need = np.tile(need, 3)
    look = secs(0.0015)
    from scipy.ndimage import minimum_filter1d, uniform_filter1d
    held = minimum_filter1d(need, 2 * look + 1)
    reduction = -np.log(held)
    # Exponential release on the reduction, computed as a running maximum of decayed values.
    step = 1.0 / (release * SR)
    ramp = np.arange(len(reduction)) * step
    released = np.maximum.accumulate(reduction + ramp) - ramp
    gain = np.exp(-uniform_filter1d(np.maximum(released, 0.0), 2 * look + 1))
    gain = np.minimum(gain, 1.0)
    if loop:
        gain = gain[len(x):2 * len(x)]
    return x * (gain if x.ndim == 1 else gain[:, None])


# ------------------------------------------------------------ measurement

def k_weight(x):
    """ITU-R BS.1770 loudness weighting at 44.1 kHz (shelf + high-pass)."""
    def biquad(kind, f0, q, gain=0.0):
        w = 2 * np.pi * f0 / SR
        alpha, c, a = np.sin(w) / (2 * q), np.cos(w), 10 ** (gain / 40)
        if kind == "shelf":
            r = 2 * np.sqrt(a) * alpha
            b = [a * ((a + 1) + (a - 1) * c + r), -2 * a * ((a - 1) + (a + 1) * c), a * ((a + 1) + (a - 1) * c - r)]
            d = [(a + 1) - (a - 1) * c + r, 2 * ((a - 1) - (a + 1) * c), (a + 1) - (a - 1) * c - r]
        else:
            b = [(1 + c) / 2, -(1 + c), (1 + c) / 2]
            d = [1 + alpha, -2 * c, 1 - alpha]
        return np.array(b) / d[0], np.array(d) / d[0]
    for args in (("shelf", 1500.0, 0.707, 4.0), ("high", 38.0, 0.5)):
        b, a = biquad(*args)
        x = lfilter(b, a, x, axis=0)
    return x


def loudness(x, window=0.2):
    """K-weighted level (dB) of the loudest `window` seconds: how loud a one-shot feels."""
    y = np.concatenate([k_weight(x), np.zeros((secs(window),) + x.shape[1:])]) ** 2
    if y.ndim == 2:
        y = y.sum(axis=1)
    c = np.cumsum(np.concatenate([[0.0], y]))
    w = secs(window)
    return 10 * np.log10((c[w:] - c[:-w]).max() / w + 1e-12) - 0.691


# ------------------------------------------------------------ files

def finish(x, target, ceiling=0.94, fade=0.03, drive=0.0, trim=-62.0):
    """One-shot mastering: remove rumble and DC, trim, fade, match loudness, catch peaks."""
    x = filt(x, "high", 28.0)
    if drive > 0.0:
        x = saturate(x, drive)
    level = np.abs(x) if x.ndim == 1 else np.abs(x).max(axis=1)
    x = x[:np.flatnonzero(level > level.max() * db(trim))[-1] + 1]
    m = min(secs(fade), len(x) // 3)
    shape = np.ones(len(x))
    shape[-m:] = np.cos(np.linspace(0, np.pi / 2, m)) ** 2
    shape[:16] *= np.linspace(0, 1, 16)
    x = x * (shape if x.ndim == 1 else shape[:, None])
    for _ in range(6):
        x = limit(x * db(target - loudness(x)), ceiling)
    return x


def write_wav(path, x):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    data = np.round(np.clip(x, -1.0, 1.0) * 32767).astype("<i2")
    with wave.open(path, "wb") as f:
        f.setnchannels(1 if x.ndim == 1 else x.shape[1])
        f.setsampwidth(2)
        f.setframerate(SR)
        f.writeframes(data.tobytes())


def read_wav(path):
    """Reads a 16-bit WAV as floats at 44.1 kHz (mono stays 1-D)."""
    with wave.open(path) as f:
        rate, channels = f.getframerate(), f.getnchannels()
        x = np.frombuffer(f.readframes(-1), "<i2") / 32768.0
    x = x.reshape(-1, channels) if channels > 1 else x
    return x if rate == SR else resample_poly(x, SR // rate, 1, axis=0)


def write_ogg(wav_path):
    """Encodes a WAV next to itself as Ogg Vorbis (needs ffmpeg on PATH)."""
    out = wav_path[:-4] + ".ogg"
    subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", wav_path, "-c:a", "libvorbis", "-q:a", "6",
                    "-map_metadata", "-1", out], check=True)
    return out
