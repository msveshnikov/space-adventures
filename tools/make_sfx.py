"""Game sound effects from CC0 recordings (0.2.43).

The sources are Kenney's Sci-Fi Sounds, Interface Sounds and Impact Sounds (CC0, kenney.nl), the files actually
used are kept in assets/audio_src/kenney/. Each effect is cut, filtered, layered and pitched here, then brought to
the loudness of the procedural sound it replaces (blender/scripts/make_audio.py), so the game's mix stays as tuned.
The hyperspace jump and its charge are made softer on purpose: a slow swell instead of a bang.

    python tools/make_sfx.py            # all effects -> assets/audio/<name>.wav (44.1 kHz mono 16-bit)
    python tools/make_sfx.py dock jump  # only these

Run it after make_audio.py's "sfx" step (that one writes the procedural versions of the same files). Needs ffmpeg,
numpy and scipy. The engine / cruise / wind loops, the alarm, cruise_on and the atmosphere entry stay procedural.
"""
import os
import subprocess
import sys
import wave

import numpy as np
from scipy import signal

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SRC = os.path.join(ROOT, "assets", "audio_src", "kenney")
OUT = os.path.join(ROOT, "assets", "audio")
SR = 44100


def load(name):
    raw = subprocess.run(["ffmpeg", "-v", "quiet", "-i", os.path.join(SRC, name + ".ogg"), "-f", "f32le", "-ac", "1",
                          "-ar", str(SR), "-"], capture_output=True, check=True).stdout
    return np.frombuffer(raw, np.float32).astype(np.float64)


def rms(x):
    return float(np.sqrt(np.mean(x ** 2))) if len(x) else 0.0


# loudness (RMS of the active part) of the procedural sounds these replace, measured once: the targets, so the mix
# stays as it was tuned and a re-run gives the same files
LOUD = {"laser": 0.4472, "laser_enemy": 0.2819, "missile": 0.2135, "explosion": 0.2831, "explosion_small": 0.1657,
        "shield_hit": 0.2896, "hull_hit": 0.3462, "dock": 0.178, "undock": 0.2102, "jump_charge": 0.2696, "jump": 0.2486,
        "lock_beep": 0.2216, "lock_on": 0.314, "warning": 0.2214, "pickup": 0.2219, "ui_click": 0.2233, "ui_buy": 0.2218,
        "ui_sell": 0.2215, "missile_launch": 0.36}


def active_rms(x):
    a = np.abs(x)
    thr = a.max() * 0.05
    return rms(x[a > thr]) if (a > thr).any() else rms(x)


def lp(x, hz, order=4):
    return signal.sosfilt(signal.butter(order, hz, "low", fs=SR, output="sos"), x)


def hp(x, hz, order=2):
    return signal.sosfilt(signal.butter(order, hz, "high", fs=SR, output="sos"), x)


def pitch(x, k):
    """Play `k` times faster (k < 1: lower and longer), like a tape."""
    n = int(len(x) / k)
    return np.interp(np.arange(n) * k, np.arange(len(x)), x)


def glide(x, k0, k1):
    """Pitch moving from k0 to k1 over the sound."""
    # read position p(i): dp/di = k0 + (k1 - k0) * p / len  ->  p grows exponentially (or linearly when k0 == k1)
    n = len(x)
    i = np.arange(int(n / min(k0, k1)) + 1, dtype=np.float64)
    c = (k1 - k0) / n
    pos = k0 * i if abs(c) < 1e-12 else k0 / c * (np.exp(c * i) - 1.0)
    pos = pos[pos < n - 1]
    return np.interp(pos, np.arange(n), x)


def trim(x, sec):
    return x[:int(sec * SR)]


def fade(x, fin=0.003, fout=0.05):
    x = x.copy()
    a, b = int(fin * SR), int(fout * SR)
    if a > 0:
        x[:a] *= np.linspace(0, 1, a) ** 2
    if b > 0:
        x[-b:] *= np.linspace(1, 0, b) ** 2
    return x


def at(sec, length=None):
    return int(sec * SR)


def mix(parts, sec):
    """parts: [(signal, start_sec, gain)]"""
    out = np.zeros(int(sec * SR))
    for s, t0, g in parts:
        i = int(t0 * SR)
        n = min(len(s), len(out) - i)
        if n > 0:
            out[i:i + n] += s[:n] * g
    return out


def env(n, attack, release, shape=2.0):
    e = np.ones(n)
    a, r = int(attack * SR), int(release * SR)
    if a:
        e[:a] = np.linspace(0, 1, a) ** shape
    if r:
        e[-r:] *= np.linspace(1, 0, r) ** shape
    return e


def save(name, x, rel_db=0.0):
    """Normalize to the replaced sound's loudness (+rel_db), soft-limit the peaks, write 16-bit mono."""
    x = x - np.mean(x)
    target = LOUD[name] * 10 ** (rel_db / 20.0)
    x = x * (target / max(active_rms(x), 1e-9))
    x = np.tanh(x * 1.1) / 1.1 if np.abs(x).max() > 0.9 else x
    x = np.clip(x, -0.98, 0.98)
    pcm = (x * 32767).astype(np.int16)
    with wave.open(os.path.join(OUT, name + ".wav"), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(pcm.tobytes())
    print(f"{name:16s} {len(x) / SR:5.2f} s  peak {np.abs(x).max():.2f}  rms {active_rms(x):.3f}")


# ------------------------------------------------------------------ the effects
def laser():
    save("laser", fade(lp(load("laserSmall_000"), 7000), 0.001, 0.06), -2.0)


def laser_enemy():
    x = pitch(load("laserLarge_001"), 0.85)
    save("laser_enemy", fade(lp(trim(x, 0.6), 5000), 0.001, 0.12))


def missile():
    whoosh = fade(lp(trim(pitch(load("thrusterFire_003"), 0.8), 1.3), 3500), 0.02, 0.5)
    thump = lp(load("impactMetal_002"), 1500)
    save("missile", mix([(thump, 0.0, 0.8), (whoosh, 0.0, 1.0)], 1.3))


def missile_launch():
    """The player's own launch (0.2.51): a hard clamp release, a sub-bass kick and a roaring motor that tears away,
    much louder and longer than the AI's distant "missile" so the launch is felt."""
    clamp = lp(load("impactMetal_heavy_003"), 2500)
    kick = lp(pitch(load("lowFrequency_explosion_001"), 0.8), 260)
    roar = lp(trim(pitch(load("thrusterFire_003"), 0.62), 2.4), 4200)
    roar = fade(roar * env(len(roar), 0.03, 1.4), 0.01, 0.6)
    hiss = hp(lp(trim(load("thrusterFire_003"), 1.6), 9000), 2500)
    hiss = fade(glide(hiss, 1.0, 0.55), 0.005, 0.9)
    save("missile_launch", mix([(clamp, 0.0, 0.9), (kick, 0.0, 1.4), (roar, 0.03, 1.0), (hiss, 0.05, 0.35)], 2.5))


def explosion():
    crunch = lp(load("explosionCrunch_004"), 6000)
    sub = lp(load("lowFrequency_explosion_000"), 400)
    save("explosion", fade(mix([(crunch, 0.0, 1.0), (sub, 0.0, 1.3)], 2.2), 0.002, 0.6))


def explosion_small():
    crunch = lp(load("explosionCrunch_000"), 6000)
    sub = lp(load("lowFrequency_explosion_001"), 400)
    save("explosion_small", fade(mix([(crunch, 0.0, 1.0), (sub, 0.0, 0.8)], 0.85), 0.002, 0.3))


def shield_hit():
    """The force field flares: the hum starts at full strength (its own slow fade-in is cut off), a light crack on top."""
    x = trim(pitch(load("forceField_002"), 1.25)[int(0.08 * SR):], 0.4)
    crack = hp(load("impactPlate_heavy_001"), 2500)
    save("shield_hit", fade(mix([(hp(x, 120), 0.0, 1.0), (crack, 0.0, 0.35)], 0.4), 0.002, 0.2))


def hull_hit():
    plate = lp(load("impactPlate_heavy_001"), 5000)
    body = lp(pitch(load("impactMetal_001"), 1.1), 900)
    save("hull_hit", fade(mix([(plate, 0.0, 1.0), (body, 0.0, 1.2)], 0.5), 0.001, 0.15))


def thump(sec=0.35, f0=70.0, f1=38.0):
    """A soft low "body" under a metal clunk: a falling sine with a quick decay."""
    n = int(sec * SR)
    tt = np.arange(n) / SR
    return np.sin(2 * np.pi * np.cumsum(f0 * (f1 / f0) ** (tt / sec)) / SR) * np.exp(-tt * 9.0) * env(n, 0.004, 0.02)


def dock():
    """Docking: the clamps bite twice (deep metal clunks), the airlock seals with a soft hiss, a gentle chime."""
    clamp1 = lp(pitch(load("impactMetal_heavy_001"), 0.7), 1800)
    clamp2 = lp(pitch(load("impactMetal_heavy_004"), 0.75), 1800)
    body = lp(pitch(load("impactMetal_001"), 0.8), 500)
    hiss = fade(lp(hp(pitch(load("doorClose_001"), 0.85), 300), 3500), 0.05, 0.2)
    chime = lp(load("confirmation_004"), 6000)
    x = mix([(clamp1, 0.0, 1.0), (body, 0.0, 0.9), (thump(), 0.0, 0.5), (clamp2, 0.32, 0.85), (body, 0.32, 0.6), (thump(), 0.32, 0.4),
             (hiss, 0.55, 0.7), (chime, 1.45, 0.55)], 2.3)
    save("dock", fade(x, 0.002, 0.3))


def undock():
    """Undocking: the airlock opens (hiss), the clamps let go, the thrusters lift the ship out."""
    hiss = fade(lp(hp(pitch(load("doorOpen_001"), 0.85), 300), 3500), 0.02, 0.2)
    release = lp(pitch(load("impactMetal_heavy_003"), 0.75), 1800)
    thrust = lp(trim(load("thrusterFire_003"), 1.6), 1400) * env(int(1.6 * SR), 0.6, 0.6)
    x = mix([(hiss, 0.0, 0.6), (release, 0.35, 1.0), (thump(0.3, 60.0, 40.0), 0.35, 0.4), (thrust, 0.4, 0.9)], 2.0)
    save("undock", fade(x, 0.005, 0.25))


def jump_charge():
    """4 s of the drive spooling up: a low hum rising in pitch and loudness, no clicks."""
    hum = lp(load("spaceEngineLow_001"), 2500)
    x = glide(np.concatenate([hum, hum]), 0.6, 1.25)[:int(4.0 * SR)]
    x = x * env(len(x), 3.2, 0.15, 1.6)
    shimmer = lp(hp(glide(np.concatenate([load("forceField_000")] * 5), 0.5, 1.0), 300), 3000)[:len(x)]
    shimmer = shimmer * env(len(shimmer), 3.5, 0.1, 2.5)
    save("jump_charge", mix([(x, 0.0, 1.0), (shimmer, 0.0, 0.25)], 4.0), -3.0)


def jump():
    """The jump itself: a soft whoosh into hyperspace - swells in over 0.35 s, a falling filtered rush, a low
    sine underneath, no bang. Quieter than the old one (it scared a young pilot)."""
    n = int(2.6 * SR)
    rng = np.random.default_rng(7)
    noise = rng.standard_normal(n)
    # a band of noise whose centre glides 1800 -> 250 Hz: the "rush"
    out = np.zeros(n)
    blk = 1024
    zi = None
    for i in range(0, n, blk):
        t = i / n
        fc = 1800 * (250 / 1800) ** t
        sos = signal.butter(2, [fc * 0.5, fc * 1.6], "band", fs=SR, output="sos")
        if zi is None:
            zi = signal.sosfilt_zi(sos) * 0
        y, zi = signal.sosfilt(sos, noise[i:i + blk], zi=zi)
        out[i:i + blk] = y
    tt = np.arange(n) / SR
    tone = np.sin(2 * np.pi * np.cumsum(110 * (45 / 110) ** (tt / 2.6)) / SR)
    x = out * 1.0 + tone * 0.35
    x = x * env(n, 0.35, 1.4, 1.8)
    save("jump", x, -6.0)


def lock_beep():
    save("lock_beep", fade(load("tick_004"), 0.0005, 0.01))


def lock_on():
    save("lock_on", fade(load("confirmation_003"), 0.001, 0.08))


def warning():
    save("warning", fade(lp(load("error_006"), 6000), 0.002, 0.1))


def pickup():
    save("pickup", fade(load("maximize_009"), 0.001, 0.06))


def ui_click():
    save("ui_click", fade(lp(load("click_002"), 9000), 0.0005, 0.004))


def ui_buy():
    save("ui_buy", fade(load("confirmation_001"), 0.001, 0.06))


def ui_sell():
    save("ui_sell", fade(load("glass_002"), 0.001, 0.04))


ALL = {f.__name__: f for f in [laser, laser_enemy, missile, missile_launch, explosion, explosion_small, shield_hit, hull_hit, dock,
                               undock, jump_charge, jump, lock_beep, lock_on, warning, pickup, ui_click, ui_buy, ui_sell]}

if __name__ == "__main__":
    for name in sys.argv[1:] or ALL:
        ALL[name]()
