"""Suno tracks -> seamless looping game music (assets/audio/music_*.ogg).

Sources live in concept/music/ (Godot ignores that folder). For each track: decode, trim the silent tail,
crossfade the last C seconds into the first C seconds (equal power) so the loop point is inaudible,
match loudness to TARGET_LUFS, encode Ogg Vorbis. Needs ffmpeg and numpy.

    python blender/scripts/make_music.py
"""
import os
import re
import subprocess
import tempfile

import numpy as np

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
SRC = os.path.join(ROOT, "concept", "music")
OUT = os.path.join(ROOT, "assets", "audio")
RATE = 44100
TARGET_LUFS = -20.0
# game name -> (source file, crossfade seconds)
TRACKS = {
    "music_menu": ("title_warmth_in_the_void.mp3", 6.0),
    "music_flight": ("flight_orbiting_hope.mp3", 6.0),
    "music_combat": ("combat_space_adventures.mp3", 2.5),
    # second tracks (Suno, 2026-12-03, same prompts); the game picks one of each pair at random
    "music_menu_2": ("title_2.mp3", 6.0),
    "music_flight_2": ("flight_2.mp3", 6.0),
    "music_combat_2": ("combat_2.mp3", 2.5),
}


def decode(path):
    raw = subprocess.run(["ffmpeg", "-v", "error", "-i", path, "-f", "f32le", "-ac", "2", "-ar", str(RATE), "-"],
                         capture_output=True, check=True).stdout
    return np.frombuffer(raw, dtype=np.float32).reshape(-1, 2).copy()


def trim_tail(a, db=-45.0):
    thr = 10 ** (db / 20)
    loud = np.where(np.abs(a).max(axis=1) > thr)[0]
    return a[: loud[-1] + 1] if len(loud) else a


def loop(a, sec):
    c = int(sec * RATE)
    t = np.linspace(0, np.pi / 2, c, dtype=np.float32)[:, None]
    head, tail = a[:c], a[-c:]
    mixed = head * np.sin(t) + tail * np.cos(t)
    out = np.concatenate([mixed, a[c:-c]])
    e = int(0.003 * RATE)                  # 3 ms edge ramps: Vorbis smears the first/last samples -> no click
    ramp = np.linspace(0, 1, e, dtype=np.float32)[:, None]
    out[:e] *= ramp
    out[-e:] *= ramp[::-1]
    return out


def lufs(path):
    log = subprocess.run(["ffmpeg", "-hide_banner", "-i", path, "-af", "ebur128", "-f", "null", "-"],
                         capture_output=True, text=True).stderr
    return float(re.findall(r"I:\s+(-?[\d.]+) LUFS", log)[-1])


def main():
    for name, (src, xf) in TRACKS.items():
        if not os.path.exists(os.path.join(SRC, src)):
            print(f"{name}: no {src} in concept/music, skipped")
            continue
        a = loop(trim_tail(decode(os.path.join(SRC, src))), xf)
        with tempfile.TemporaryDirectory() as td:
            raw = os.path.join(td, "x.f32")
            a.astype(np.float32).tofile(raw)
            wav = os.path.join(td, "x.wav")
            subprocess.run(["ffmpeg", "-v", "error", "-y", "-f", "f32le", "-ac", "2", "-ar", str(RATE), "-i", raw, wav],
                           check=True)
            gain = TARGET_LUFS - lufs(wav)
            out = os.path.join(OUT, name + ".ogg")
            subprocess.run(["ffmpeg", "-v", "error", "-y", "-i", wav, "-af", f"volume={gain:.2f}dB",
                            "-c:a", "libvorbis", "-q:a", "4", out], check=True)
        print(f"{name}: {len(a) / RATE:.1f} s, gain {gain:+.1f} dB -> {os.path.relpath(out, ROOT)}")


if __name__ == "__main__":
    main()
