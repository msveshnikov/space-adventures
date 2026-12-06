"""Procedural sound effects and ambient music (numpy -> 16-bit WAV, 44.1 kHz mono). No downloaded assets.

Run: python blender/scripts/make_audio.py  -> assets/audio/*.wav
"""
import os
import wave
import numpy as np

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
OUT = os.path.join(ROOT, "assets", "audio")
SR = 44100
rng = np.random.default_rng(3)


def t_(sec):
    return np.arange(int(SR * sec)) / SR


def env(n, a=0.005, d=0.2, s=0.0, r=0.1, sus_t=0.0):
    t = np.arange(n) / SR
    e = np.zeros(n)
    e[t < a] = t[t < a] / a
    m = (t >= a) & (t < a + d)
    e[m] = 1 - (1 - s) * (t[m] - a) / d
    m2 = (t >= a + d) & (t < a + d + sus_t)
    e[m2] = s
    m3 = t >= a + d + sus_t
    e[m3] = s * np.exp(-(t[m3] - a - d - sus_t) / max(r, 1e-3))
    return e


def noise(n):
    return rng.uniform(-1, 1, n)


def lowpass(x, cutoff):
    a = np.exp(-2 * np.pi * cutoff / SR)
    y = np.zeros_like(x)
    acc = 0.0
    for i in range(len(x)):
        acc = (1 - a) * x[i] + a * acc
        y[i] = acc
    return y


def lp_fast(x, k):
    """moving-average low-pass (fast, for long buffers)"""
    c = np.cumsum(np.concatenate([[0], x]))
    y = (c[k:] - c[:-k]) / k
    return np.concatenate([y, np.full(k - 1, y[-1])])


def sweep(f0, f1, sec, shape="sin"):
    t = t_(sec)
    f = f0 * (f1 / f0) ** (t / sec)
    ph = 2 * np.pi * np.cumsum(f) / SR
    if shape == "saw":
        return 2 * ((ph / (2 * np.pi)) % 1) - 1
    if shape == "sq":
        return np.sign(np.sin(ph))
    return np.sin(ph)


def save(name, x, gain=0.9):
    x = np.asarray(x, np.float64)
    x = x / (np.max(np.abs(x)) + 1e-9) * gain
    os.makedirs(OUT, exist_ok=True)
    with wave.open(os.path.join(OUT, name + ".wav"), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes((x * 32767).astype(np.int16).tobytes())
    print("saved", name, round(len(x) / SR, 2), "s")


def loop_fade(x, fade=0.05):
    """make a seamless loop by crossfading the tail into the head"""
    n = int(SR * fade)
    head, tail = x[:n].copy(), x[-n:]
    w = np.linspace(0, 1, n)
    x = x[:-n].copy()
    x[:n] = head * w + tail * (1 - w)
    return x


def lasers():
    """Layered laser shots instead of a bare saw sweep: a click transient, a detuned FM "zap" falling in pitch through
    a closing filter, a sub thump for weight, light saturation and a short metallic room tail."""
    r = np.random.default_rng(11)

    def shot(f0, f1, sec, bright, sub_f, fm_ratio, fm_index, tail):
        n = int(SR * sec)
        t = np.arange(n) / SR
        k = t / sec
        f = f0 * (f1 / f0) ** (k ** 0.6)                       # fast drop first, then glide
        body = np.zeros(n)
        for det, amp in ((1.0, 1.0), (1.007, 0.7), (0.993, 0.7), (2.003, 0.25)):
            ph = 2 * np.pi * np.cumsum(f * det) / SR
            mod = fm_index * np.exp(-t * 18) * np.sin(ph * fm_ratio)
            body += amp * np.sin(ph + mod)
        # time-varying one-pole low-pass: bright attack, darker tail
        cut = bright * np.exp(-t * 14) + 900
        a = np.exp(-2 * np.pi * cut / SR)
        y = np.zeros(n)
        acc = 0.0
        for i in range(n):
            acc = (1 - a[i]) * body[i] + a[i] * acc
            y[i] = acc
        body = y * env(n, 0.002, sec * 0.9, 0.0, 0.05)
        click = r.uniform(-1, 1, n) * np.exp(-t * 600)
        click = click - lowpass(click, 2500)                    # high-passed snap
        sub = np.sin(2 * np.pi * np.cumsum(sub_f * (0.45 ** k)) / SR) * np.exp(-t * 28)
        x = body * 1.0 + click * 0.5 + sub * 0.8
        x = np.tanh(x * 1.25) / np.tanh(1.25)
        # short room: a decaying noise impulse response, convolved
        ir_n = int(SR * tail)
        ir = r.uniform(-1, 1, ir_n) * np.exp(-np.arange(ir_n) / SR * 22)
        ir = lowpass(ir, 5000)
        wet = np.convolve(x, ir)[:n + ir_n]
        wet = np.pad(wet, (0, n + ir_n - len(wet)))
        wet = wet / (np.max(np.abs(wet)) + 1e-9)
        out = np.concatenate([x, np.zeros(ir_n)]) + 0.22 * wet
        fade = np.ones_like(out)
        fade[-2000:] = np.linspace(1, 0, 2000)
        return out * fade

    save("laser", lowpass(shot(2600, 260, 0.26, 9000, 150, 1.5, 2.2, 0.25), 7500), 0.9)
    save("laser_enemy", lowpass(shot(1500, 170, 0.3, 5000, 110, 0.5, 3.0, 0.3), 5000), 0.75)


def sfx():
    lasers()
    n = len(t_(0.9))
    save("missile", lowpass(noise(n), 2500) * env(n, 0.02, 0.3, 0.5, 0.4, 0.2) + 0.4 * sweep(300, 900, 0.9) * env(n, 0.01, 0.8))
    n = len(t_(2.2))
    boom = lowpass(noise(n), 900) * env(n, 0.003, 0.15, 0.6, 0.9, 0.1) + 0.8 * sweep(90, 30, 2.2) * env(n, 0.002, 1.2)
    save("explosion", boom)
    n = len(t_(0.8))
    save("explosion_small", lowpass(noise(n), 1500) * env(n, 0.002, 0.1, 0.4, 0.3))
    n = len(t_(0.35))
    save("shield_hit", (sweep(900, 400, 0.35) * 0.6 + lowpass(noise(n), 3000) * 0.5) * env(n, 0.002, 0.3))
    n = len(t_(0.4))
    save("hull_hit", (lowpass(noise(n), 700) + 0.7 * sweep(160, 70, 0.4, "sq")) * env(n, 0.001, 0.35))
    save("lock_beep", np.sin(2 * np.pi * 1320 * t_(0.06)) * env(len(t_(0.06)), 0.002, 0.05), 0.5)
    tl = t_(0.5)
    save("lock_on", np.sin(2 * np.pi * np.where(tl < 0.25, 1320, 1760) * tl) * env(len(tl), 0.002, 0.45, 0.6, 0.05, 0.3), 0.55)
    ta = t_(0.6)
    save("alarm", np.sign(np.sin(2 * np.pi * 620 * ta)) * (np.sin(2 * np.pi * 3 * ta) > 0) * env(len(ta), 0.01, 0.5, 0.8, 0.05, 0.4), 0.4)
    save("ui_click", np.sin(2 * np.pi * 900 * t_(0.04)) * env(len(t_(0.04)), 0.001, 0.035), 0.5)
    save("ui_buy", np.concatenate([np.sin(2 * np.pi * 880 * t_(0.06)), np.sin(2 * np.pi * 1320 * t_(0.09))]) * env(len(t_(0.15)), 0.002, 0.14), 0.5)
    save("ui_sell", np.concatenate([np.sin(2 * np.pi * 1320 * t_(0.06)), np.sin(2 * np.pi * 1760 * t_(0.12))]) * env(len(t_(0.18)), 0.002, 0.17), 0.5)
    dock()
    n = len(t_(1.5))
    save("undock", lowpass(noise(n), 600) * env(n, 0.3, 0.6, 0.3, 0.4) + 0.4 * sweep(80, 200, 1.5) * env(n, 0.2, 1.2), 0.8)
    n = len(t_(4.0))
    ch = sweep(80, 900, 4.0, "saw") * np.linspace(0.2, 1, n) + 0.3 * lowpass(noise(n), 2000) * np.linspace(0, 1, n)
    save("jump_charge", lowpass(ch, 3000) * env(n, 0.3, 3.6, 1.0, 0.1), 0.75)
    n = len(t_(2.5))
    save("jump", (lowpass(noise(n), 5000) + 0.8 * sweep(1500, 60, 2.5)) * env(n, 0.005, 2.4), 0.9)
    n = len(t_(1.0))
    save("cruise_on", sweep(200, 1200, 1.0) * env(n, 0.05, 0.9) + 0.3 * lowpass(noise(n), 3000) * env(n, 0.3, 0.7))
    save("pickup", np.concatenate([np.sin(2 * np.pi * f * t_(0.07)) for f in (660, 880, 1320)]) * env(len(t_(0.21)), 0.002, 0.2), 0.5)
    save("warning", np.sin(2 * np.pi * 440 * t_(0.25)) * env(len(t_(0.25)), 0.005, 0.2), 0.5)
    # loops
    tl = t_(4.0)
    hum = (0.5 * np.sin(2 * np.pi * 55 * tl) + 0.3 * np.sin(2 * np.pi * 110.5 * tl) + 0.15 * np.sin(2 * np.pi * 220.3 * tl)
           + 0.35 * lp_fast(noise(len(tl)), 40))
    save("engine_loop", loop_fade(hum), 0.6)
    whoosh = lp_fast(noise(len(tl)), 6) * (0.7 + 0.3 * np.sin(2 * np.pi * 0.5 * tl)) + 0.2 * np.sin(2 * np.pi * 180 * tl)
    save("cruise_loop", loop_fade(whoosh), 0.6)


def dock():
    """Welcome home: a soft clamp thud, air hissing into the lock, then a warm rising C-major chime over a pad."""
    sec = 3.2
    t = t_(sec)
    n = len(t)
    x = np.zeros(n)
    # clamps: a gentle low thump, no grit
    m = len(t_(0.35))
    x[:m] += 0.55 * np.sin(2 * np.pi * 75 * t[:m]) * np.exp(-t[:m] / 0.08)
    x[:m] += 0.12 * lowpass(noise(m), 900) * np.exp(-t[:m] / 0.04)
    # pressurising hiss, quiet and soft-edged
    hs = int(SR * 0.15)
    hn = len(t_(1.1))
    x[hs:hs + hn] += 0.06 * lowpass(noise(hn), 2500) * np.sin(np.linspace(0, np.pi, hn)) ** 2

    def bell(f, length):
        tb = t_(length)
        partials = np.sin(2 * np.pi * f * tb) + 0.25 * np.sin(2 * np.pi * 2 * f * tb) + 0.08 * np.sin(2 * np.pi * 3.01 * f * tb)
        return partials * np.minimum(tb / 0.006, 1) * np.exp(-tb / 0.9)

    for k, f in enumerate((523.25, 659.25, 783.99, 1046.5)):
        st = int(SR * (0.4 + 0.17 * k))
        b = bell(f, sec - 0.4 - 0.17 * k) * (0.32 if k < 3 else 0.26)
        x[st:st + len(b)] += b[:n - st]
    # soft pad under the chime
    ps = int(SR * 0.45)
    pt = t[:n - ps]
    padx = sum(np.sin(2 * np.pi * f * pt) + 0.3 * np.sin(2 * np.pi * f * 1.003 * pt) for f in (261.63, 329.63, 392.0))
    x[ps:] += 0.05 * padx * np.sin(np.linspace(0, np.pi, len(pt))) ** 1.5
    x *= np.minimum(1, (sec - t) / 0.3)   # fade the tail out
    save("dock", x, 0.7)


def atmosphere():
    """0.2.36, landing on planets: the roar of atmospheric entry (plasma rumble swelling then dying away) and a soft
    wind loop for flight inside an atmosphere (its volume follows the speed)."""
    r = np.random.default_rng(21)
    sec = 4.5
    t = t_(sec)
    n = len(t)
    shape = np.minimum(t / 0.8, 1) ** 1.5 * np.exp(-np.maximum(t - 1.4, 0) / 1.2)
    rumble = lp_fast(r.uniform(-1, 1, n), 60) * 3.0 + 0.6 * np.sin(2 * np.pi * 38 * t) * lp_fast(r.uniform(0.3, 1, n), 2000)
    roar = lp_fast(r.uniform(-1, 1, n), 9) * (0.6 + 0.4 * lp_fast(r.uniform(0, 1, n), 4000))
    crackle = (r.random(n) < 0.002) * r.uniform(-1, 1, n)
    crackle = lp_fast(crackle, 3) * 4.0
    save("atmo_entry", np.tanh((rumble + roar * 0.8 + crackle * shape) * 1.6) * shape, 0.85)
    tl = t_(6.0)
    gust = 0.6 + 0.4 * np.sin(2 * np.pi * tl / 6.0) ** 2
    wind = lp_fast(r.uniform(-1, 1, len(tl)), 14) * gust + 0.4 * lp_fast(r.uniform(-1, 1, len(tl)), 40)
    save("wind_loop", loop_fade(wind, 0.4), 0.5)


def pad(freqs, sec, detune=0.3, bright=0.3):
    t = t_(sec)
    x = np.zeros_like(t)
    for f in freqs:
        for d in (-detune, 0, detune):
            ph = 2 * np.pi * (f + d) * t
            x += np.sin(ph) + bright * np.sin(2 * ph) * 0.5
    return x


def music():
    # menu / flight: slow ambient pads over a minor progression, gentle arpeggio
    bpm_sec = 4.0
    prog = [(110.0, 130.81, 164.81), (87.31, 110.0, 130.81), (98.0, 123.47, 146.83), (82.41, 103.83, 123.47)]
    for name, arp, bright, bars in (("music_menu", False, 0.2, 2), ("music_flight", True, 0.35, 2)):
        parts = []
        for rep in range(bars):
            for ch in prog:
                n = len(t_(bpm_sec * 2))
                p = pad(ch, bpm_sec * 2, 0.25, bright) * env(n, 1.5, 1.0, 0.8, 1.5, 4.5)
                if arp:
                    a = np.zeros(n)
                    step = int(SR * 0.25)
                    notes = [ch[0] * 2, ch[1] * 2, ch[2] * 2, ch[1] * 4]
                    for k in range(n // step):
                        f = notes[k % 4]
                        seg = np.sin(2 * np.pi * f * t_(0.25)) * env(step, 0.005, 0.22)
                        a[k * step:(k + 1) * step] += seg[:step] * 0.25
                    p = p + a * 6
                parts.append(p)
        x = np.concatenate(parts)
        x = x + 0.15 * lp_fast(noise(len(x)), 200)
        save(name, loop_fade(x, 1.0), 0.55)
    # combat: driving pulse in A minor
    sec = 32.0
    t = t_(sec)
    bass_notes = [55.0, 55.0, 65.41, 49.0]
    bass = np.zeros_like(t)
    beat = int(SR * 0.25)
    for k in range(len(t) // beat):
        f = bass_notes[(k // 16) % 4]
        seg = np.sign(np.sin(2 * np.pi * f * t_(0.25))) * env(beat, 0.003, 0.2)
        bass[k * beat:(k + 1) * beat] = seg[:beat]
    kick = np.zeros_like(t)
    for k in range(len(t) // (beat * 2)):
        n = int(SR * 0.2)
        seg = np.sin(2 * np.pi * np.linspace(120, 40, n) * t_(0.2)) * env(n, 0.001, 0.18)
        kick[k * beat * 2:k * beat * 2 + n] += seg
    hat = np.zeros_like(t)
    for k in range(len(t) // beat):
        n = int(SR * 0.05)
        hat[k * beat + beat // 2:k * beat + beat // 2 + n] += noise(n) * env(n, 0.001, 0.04) * 0.3
    padx = pad((220.0, 261.63, 329.63), sec, 0.4, 0.4) * 0.12
    x = lowpass(bass, 600) * 0.6 + kick * 0.9 + hat + padx
    save("music_combat", loop_fade(x, 0.5), 0.6)


if __name__ == "__main__":
    import sys
    if sys.argv[1:] == ["lasers"]:
        lasers()
        raise SystemExit
    if sys.argv[1:] == ["atmosphere"]:
        atmosphere()
        raise SystemExit
    if sys.argv[1:] == ["dock"]:
        dock()
        raise SystemExit
    sfx()
    music()
    print("DONE")
