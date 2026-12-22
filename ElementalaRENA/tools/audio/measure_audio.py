"""Measures the preview sounds against the current ones and draws spectrograms (needs Pillow)."""
import glob
import os

import numpy as np
from PIL import Image, ImageDraw
from scipy.signal import stft

from synth_core import GENERATED, PREVIEW, SR, loudness, read_wav
from synth_sfx import SOUNDS

BANDS = ((20, 150), (150, 600), (600, 2500), (2500, 20000))


def mono(x):
    return x if x.ndim == 1 else x.mean(axis=1)


def band_share(x):
    """Percent of energy in each band."""
    power = np.abs(np.fft.rfft(mono(x))) ** 2
    f = np.fft.rfftfreq(len(x), 1 / SR)
    total = power[(f >= 20) & (f < 20000)].sum()
    return [100 * power[(f >= a) & (f < b)].sum() / total for a, b in BANDS]


def seam(x):
    """Largest step across the loop point, relative to the 99.9th percentile step inside the file."""
    step = np.abs(np.diff(mono(x)))
    m = mono(x)
    return abs(m[0] - m[-1]) / np.percentile(step, 99.9)


def seam_level(x, window=0.05):
    """Level change (dB) between the last and first 50 ms."""
    w = int(window * SR)
    m = mono(x)
    return 10 * np.log10((m[:w] ** 2).mean() / (m[-w:] ** 2).mean())


def fingerprint(x):
    """Log spectrum over 24 bands x 12 slices of 25 ms: used to say how different two takes are."""
    _, _, s = stft(np.pad(mono(x), (0, SR // 2)), SR, nperseg=1102, noverlap=0)
    f = np.geomspace(80, 12000, 25)
    k = (f / (SR / 1102)).astype(int)
    p = np.array([(np.abs(s[a:max(b, a + 1), :12]) ** 2).mean(axis=0) for a, b in zip(k[:-1], k[1:])])
    level = 10 * np.log10(p + 1e-12)
    return np.maximum(level, level.max() - 50)


def spread(files):
    """Mean dB difference between takes of one sound."""
    prints = [fingerprint(read_wav(p)) for p in files]
    pairs = [np.abs(a - b).mean() for i, a in enumerate(prints) for b in prints[:i]]
    return float(np.mean(pairs)) if pairs else 0.0


def line(path):
    x = read_wav(path)
    peak = np.abs(x).max()
    rms = 20 * np.log10(np.sqrt((x ** 2).mean()))
    shares = " ".join(f"{v:3.0f}" for v in band_share(x))
    clipped = int((np.abs(x) >= 0.999).sum())
    text = f"{os.path.basename(path):28s} {len(x) / SR:6.2f}s peak {20 * np.log10(peak):6.1f} rms {rms:6.1f} loud {loudness(x):6.1f} bands% {shares} dc {abs(x.mean()):.5f} clip {clipped}"
    if "_loop" in path or "music" in os.path.dirname(path):
        text += f" seam {seam(x):.2f} seam-level {seam_level(x):+.1f}dB"
    return text


def spectrogram(x, width, height=190):
    """Log-frequency picture, 40 Hz to 18 kHz, 75 dB range."""
    x = np.pad(mono(x), (0, max(0, 4096 - len(x))))
    _, _, s = stft(x, SR, nperseg=2048, noverlap=2048 - max(64, min(1024, len(x) // width)))
    level = 20 * np.log10(np.abs(s) + 1e-7)
    rows = np.geomspace(18000, 40, height) / (SR / 2048)
    cols = np.linspace(0, level.shape[1] - 1, width).astype(int)
    z = np.clip((level[np.clip(rows.round().astype(int), 0, 1024)][:, cols] - level.max() + 75) / 75, 0, 1)
    rgb = np.stack([np.clip(z * 2.2, 0, 1), np.clip(z * 2.2 - 0.8, 0, 1), np.clip(0.35 * np.sin(z * np.pi) + (z - 0.8) * 3 * (z > 0.8), 0, 1)], axis=2)
    return Image.fromarray((rgb * 255).astype(np.uint8))


def sheet(rows, path, width=230):
    """Rows of (label, files); all pictures in a row share a time scale."""
    columns = max(len(files) for _, files in rows)
    page = Image.new("RGB", (columns * (width + 6) + 6, len(rows) * 212 + 4), (24, 24, 28))
    pen = ImageDraw.Draw(page)
    for r, (label, files) in enumerate(rows):
        sounds = [read_wav(p) for p in files]
        longest = max(len(x) for x in sounds)
        for c, (file, x) in enumerate(zip(files, sounds)):
            padded = np.zeros(longest)
            padded[:len(x)] = mono(x)
            page.paste(spectrogram(padded, width), (6 + c * (width + 6), 18 + r * 212))
            pen.text((8 + c * (width + 6), 4 + r * 212), f"{label} {os.path.basename(file)} ({longest / SR:.2f}s)", fill=(235, 235, 235))
    page.save(path)


def build():
    from build_audio_preview import MUSIC, SFX, takes
    lines = [f"bands: {BANDS} Hz; loud = K-weighted level of the loudest 200 ms; seam <= 1 means the loop point is no bigger than a normal sample step", ""]
    for name in SOUNDS:
        for tag, folder in (("OLD", GENERATED), ("NEW", SFX)):
            files = takes(folder, name)
            lines += [f"{tag} {line(p)}" for p in files]
            if len(files) > 1:
                lines.append(f"{tag} {name}: takes differ by {spread(files):.1f} dB on average")
        lines.append("")
    lines += [line(p) for p in sorted(glob.glob(os.path.join(MUSIC, "*.wav")) + glob.glob(os.path.join(PREVIEW, "*.wav")))]
    with open(os.path.join(PREVIEW, "measurements.txt"), "w", encoding="utf-8") as f:
        f.write("\n".join(lines) + "\n")
    print("\n".join(lines))
    names = list(SOUNDS)
    for index in range(0, len(names), 5):
        rows = [(tag, takes(folder, n)) for n in names[index:index + 5] for tag, folder in (("OLD", GENERATED), ("NEW", SFX))]
        sheet(rows, os.path.join(PREVIEW, f"spectrograms_sfx_{index // 5 + 1}.png"))
    music = sorted(glob.glob(os.path.join(MUSIC, "*.wav")))
    if music:
        sheet([("MUSIC", [p]) for p in music], os.path.join(PREVIEW, "spectrograms_music.png"), 1500)
