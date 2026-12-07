#!/usr/bin/env python3
"""Generates every sound in the game from scratch: no samples, no recordings, no third-party audio.

Everything here is synthesized from sine waves, noise and envelopes, so the output is wholly
original to this project and free of third-party copyright. Run it again after changing a sound:

    python3 tools/generate_audio.py            # writes assets/audio/{sfx,music,ambience,voice}/
    python3 tools/generate_audio.py squeak     # only the named sounds

Output is 22.05 kHz mono 16-bit WAV. Randomness is seeded per sound, so output is reproducible.
Needs numpy. To replace a sound with a recording, drop a WAV with the same name over it and
stop regenerating that one.
"""

import sys
import wave
import zlib
from pathlib import Path

import numpy as np

RATE = 22050
ROOT = Path(__file__).resolve().parent.parent / "assets" / "audio"

# --- Building blocks -------------------------------------------------------------------------


def t_axis(seconds):
    return np.arange(int(seconds * RATE)) / RATE


def rng_for(name):
    return np.random.default_rng(zlib.crc32(name.encode()))


def sine(freq, seconds, phase=0.0):
    """Sine wave; `freq` may be a number or a per-sample array (for sweeps)."""
    n = int(seconds * RATE)
    f = np.broadcast_to(np.asarray(freq, dtype=float), (n,))
    return np.sin(2 * np.pi * np.cumsum(f) / RATE + phase)


def square(freq, seconds, duty=0.5):
    n = int(seconds * RATE)
    f = np.broadcast_to(np.asarray(freq, dtype=float), (n,))
    ph = np.cumsum(f) / RATE % 1.0
    return np.where(ph < duty, 1.0, -1.0)


def tri(freq, seconds):
    n = int(seconds * RATE)
    f = np.broadcast_to(np.asarray(freq, dtype=float), (n,))
    ph = np.cumsum(f) / RATE % 1.0
    return 4 * np.abs(ph - 0.5) - 1


def noise(seconds, rng):
    return rng.uniform(-1, 1, int(seconds * RATE))


def lowpass(x, cutoff):
    """One-pole low-pass; `cutoff` may be a number or per-sample array (Hz)."""
    c = np.broadcast_to(np.asarray(cutoff, dtype=float), x.shape)
    a = 1 - np.exp(-2 * np.pi * c / RATE)
    y = np.empty_like(x)
    acc = 0.0
    for i in range(len(x)):
        acc += a[i] * (x[i] - acc)
        y[i] = acc
    return y


def highpass(x, cutoff):
    return x - lowpass(x, cutoff)


def bandpass(x, lo, hi):
    return lowpass(highpass(x, lo), hi)


def brown(seconds, rng):
    w = noise(seconds, rng)
    b = np.cumsum(w)
    b = highpass(b, 20)
    return b / (np.max(np.abs(b)) + 1e-9)


def env_adsr(n, a=0.01, d=0.05, s=0.7, r=0.1):
    """Attack/decay/sustain/release envelope over n samples (times in seconds)."""
    a_n, d_n, r_n = int(a * RATE), int(d * RATE), int(r * RATE)
    s_n = max(n - a_n - d_n - r_n, 0)
    e = np.concatenate(
        [
            np.linspace(0, 1, a_n, endpoint=False),
            np.linspace(1, s, d_n, endpoint=False),
            np.full(s_n, s),
            np.linspace(s, 0, r_n),
        ]
    )
    return np.pad(e, (0, max(n - len(e), 0)))[:n]


def env_exp(n, decay, attack=0.003):
    """Fast attack, exponential decay (`decay` = seconds to fall to ~37%)."""
    t = np.arange(n) / RATE
    e = np.exp(-t / decay)
    a_n = max(int(attack * RATE), 1)
    e[:a_n] *= np.linspace(0, 1, a_n)
    return e


def glide(f0, f1, seconds, curve=1.0):
    """Pitch sweep from f0 to f1 (exponential, shaped by `curve`)."""
    x = np.linspace(0, 1, int(seconds * RATE)) ** curve
    return f0 * (f1 / f0) ** x


def bell(freq, seconds, decay=0.6, bright=0.5):
    """Soft bell / chime: inharmonic partials with their own decays."""
    n = int(seconds * RATE)
    out = np.zeros(n)
    for ratio, amp, dec in [(1, 1, 1), (2.0, 0.5 * bright, 0.6), (2.76, 0.3 * bright, 0.4), (5.4, 0.15 * bright, 0.2)]:
        out += amp * sine(freq * ratio, seconds) * env_exp(n, decay * dec)
    return out


def pad(freqs, seconds, attack=0.8, release=1.2, detune=0.003, rng=None):
    """Warm, slowly-swelling chord pad."""
    n = int(seconds * RATE)
    out = np.zeros(n)
    for f in freqs:
        for d in (-detune, 0, detune):
            out += tri(f * (1 + d), seconds) * 0.6 + sine(f * (1 + d) * 2, seconds) * 0.15
    out = lowpass(out, 1800)
    return out * env_adsr(n, a=attack, d=0.2, s=0.85, r=release)


def place(buf, clip, at_seconds, gain=1.0):
    i = int(at_seconds * RATE)
    end = min(i + len(clip), len(buf))
    buf[i:end] += clip[: end - i] * gain
    return buf


def silence(seconds):
    return np.zeros(int(seconds * RATE))


def note(name):
    """'A4' -> Hz. Sharps only ('C#4')."""
    names = ["C", "C#", "D", "D#", "E", "F", "F#", "G", "G#", "A", "A#", "B"]
    pitch, octave = name[:-1], int(name[-1])
    semis = names.index(pitch) + 12 * (octave + 1) - 69
    return 440.0 * 2 ** (semis / 12)


def simple_reverb(x, mix=0.25, rng=None):
    """A few feedback-free echoes, enough to give chimes and pads a room."""
    out = x.copy()
    for delay, g in [(0.031, 0.5), (0.047, 0.4), (0.071, 0.3), (0.113, 0.22), (0.17, 0.15), (0.26, 0.1)]:
        d = int(delay * RATE)
        out[d:] += x[:-d] * g * mix * 2
    return out


def loopable(x, fade=0.5):
    """Crossfades the tail into the head so the clip loops without a click."""
    f = int(fade * RATE)
    head, body, tail = x[:f], x[f:-f] if f else x, x[-f:]
    ramp = np.linspace(0, 1, f)
    blended = tail * (1 - ramp) + head * ramp
    return np.concatenate([blended, body])


# --- Sounds ----------------------------------------------------------------------------------
# Each returns a float array; it is normalized to its peak (dBFS) on export.

SOUNDS = {}


def sound(folder, peak_db=-3.0, loop=False):
    def wrap(fn):
        SOUNDS[fn.__name__] = (folder, fn, peak_db, loop)
        return fn

    return wrap


# Ambience ----------------------------------------------------------------------------------


@sound("ambience", peak_db=-6.0, loop=True)
def room_tone():
    """Quiet exam room: soft air (brown noise) plus a faint fluorescent-light hum."""
    rng = rng_for("room_tone")
    secs = 12.5
    air = lowpass(brown(secs, rng), 400) * 0.8
    t = t_axis(secs)
    hum = (sine(120, secs) * 0.05 + sine(240, secs) * 0.02) * (1 + 0.1 * np.sin(2 * np.pi * 0.2 * t))
    hiss = highpass(noise(secs, rng), 3000) * 0.01
    return loopable(air + hum + hiss, fade=0.5)


@sound("ambience", peak_db=-10.0)
def monitor_beep():
    """Heart-monitor blip, deliberately gentle."""
    n = int(0.12 * RATE)
    return sine(988, 0.12) * env_adsr(n, a=0.005, d=0.02, s=0.6, r=0.06)


# Music & stingers --------------------------------------------------------------------------


@sound("music", peak_db=-8.0, loop=True)
def menu_theme():
    """Calm waiting-room loop: a slow music-box arpeggio over a soft pad (original)."""
    beat = 0.5
    bars = [
        ["D3", "A3", "F#4"], ["B2", "F#3", "D4"], ["G2", "D3", "B3"], ["A2", "E3", "C#4"],
    ]
    melody = [
        "F#5", "A4", "D5", "A4", "E5", "A4", "D5", "C#5",
        "D5", "F#4", "B4", "F#4", "C#5", "F#4", "B4", "A4",
        "B4", "D4", "G4", "D4", "A4", "D4", "G4", "F#4",
        "A4", "C#4", "E4", "C#4", "A4", "E4", "C#5", "E5",
    ]
    total = beat * len(melody)
    out = silence(total + 2.0)
    for i, chord in enumerate(bars):
        place(out, pad([note(n) for n in chord], beat * 8 + 1.2, attack=1.0, release=1.2) * 0.25, i * beat * 8)
    for i, n in enumerate(melody):
        place(out, bell(note(n), 1.6, decay=0.5, bright=0.35) * 0.5, i * beat)
    out = simple_reverb(out, 0.3)
    # Fold the tail (reverb, last pad) back onto the start so the loop is seamless.
    n_total = int(total * RATE)
    tail = out[n_total:]
    out = out[:n_total].copy()
    out[: len(tail)] += tail
    return out


@sound("music", peak_db=-6.0)
def pass_chime():
    """Exam passed: three soft rising chimes."""
    out = silence(2.2)
    for i, n in enumerate(["G5", "B5", "D6"]):
        place(out, bell(note(n), 1.6, decay=0.5, bright=0.4), i * 0.14)
    return simple_reverb(out, 0.3)


@sound("music", peak_db=-5.0)
def exam_complete():
    """All 9 exams passed: a modest, slightly smug little fanfare."""
    out = silence(3.6)
    seq = [("C5", 0.0), ("E5", 0.16), ("G5", 0.32), ("C6", 0.48), ("G5", 0.9), ("C6", 1.05)]
    for n, at in seq:
        place(out, bell(note(n), 2.0, decay=0.6, bright=0.5), at)
    place(out, pad([note("C4"), note("E4"), note("G4")], 2.6, attack=0.2, release=1.4) * 0.35, 0.48)
    return simple_reverb(out, 0.35)


@sound("music", peak_db=-5.0)
def fail_shutdown():
    """'Biological blue screen of death': a calm, warm four-chord swell, as if a computer
    the size of a person were starting up again. Original chords, not any OS's sound."""
    out = silence(5.0)
    chords = [
        (["A#2", "F3", "A#3", "D4"], 0.0),
        (["G2", "D3", "G3", "A#3"], 0.9),
        (["D#2", "A#2", "D#3", "G3"], 1.8),
        (["F2", "C3", "F3", "A3"], 2.7),
    ]
    for chord, at in chords:
        place(out, pad([note(n) for n in chord], 2.2, attack=0.35, release=1.3) * 0.5, at)
    for n, at in [("D5", 0.05), ("A#4", 0.95), ("G4", 1.85), ("A4", 2.75), ("F5", 3.1)]:
        place(out, bell(note(n), 1.8, decay=0.6, bright=0.3) * 0.5, at)
    return simple_reverb(out, 0.4)


@sound("music", peak_db=-4.0)
def fail_reboot():
    """'Cosmic reboot' for the vomit failure: a deep shimmering whoosh rising into a wide,
    glassy chord. Original, built from swept noise and sine clusters."""
    rng = rng_for("fail_reboot")
    secs = 5.5
    n = int(secs * RATE)
    t = t_axis(secs)
    whoosh = lowpass(noise(secs, rng), glide(150, 4000, secs, 0.6)) * env_adsr(n, a=1.6, d=0.4, s=0.3, r=2.5)
    drone = (sine(note("C2"), secs) + 0.6 * sine(note("G2"), secs)) * env_adsr(n, a=1.2, d=0.5, s=0.6, r=2.5)
    shimmer = silence(secs)
    for i, nn in enumerate(["C5", "G5", "D6", "E6", "B6"]):
        shimmer += sine(note(nn) * (1 + 0.002 * np.sin(2 * np.pi * (3 + i) * t)), secs) * 0.3
    shimmer *= np.clip((t - 1.6) / 0.15, 0, 1) * np.exp(-np.clip(t - 1.6, 0, None) / 1.6)
    return simple_reverb(whoosh * 0.6 + drone * 0.5 + shimmer, 0.45)


@sound("music", peak_db=-9.0, loop=True)
def mouth_groove():
    """Plays softly while the depressor is in the mouth: a slinky, deadpan bass-and-snap
    loop (original riff; a wink at deadpan 80s synth-pop without borrowing any of it)."""
    rng = rng_for("mouth_groove")
    bpm = 104
    beat = 60 / bpm
    bars = 2
    total = beat * 4 * bars
    out = silence(total + 1.0)
    riff = [("E2", 0, 0.75), ("E2", 1.0, 0.25), ("G2", 1.5, 0.5), ("E2", 2.5, 0.25), ("B1", 3.0, 0.75),
            ("E2", 4.0, 0.75), ("E2", 5.0, 0.25), ("A2", 5.5, 0.5), ("G2", 6.5, 0.5), ("D2", 7.25, 0.5)]
    for nn, at, length in riff:
        secs = length * beat
        k = int(secs * RATE)
        cut = 300 + 900 * env_exp(k, 0.08)
        b = lowpass(square(note(nn), secs, 0.3), cut) * env_adsr(k, a=0.004, d=0.06, s=0.6, r=0.04)
        place(out, b, at * beat)
    for at in [1, 3, 5, 7]:  # finger snaps on 2 and 4
        k = int(0.08 * RATE)
        snap = bandpass(noise(0.08, rng), 1500, 5000) * env_exp(k, 0.015)
        place(out, snap * 0.6, at * beat)
    for at in np.arange(0, 8, 0.5):  # soft closed hat
        k = int(0.04 * RATE)
        place(out, highpass(noise(0.04, rng), 6000) * env_exp(k, 0.008) * 0.15, at * beat)
    n_total = int(total * RATE)
    tail = out[n_total:]
    out = out[:n_total].copy()
    out[: len(tail)] += tail
    return out


# Sound effects -----------------------------------------------------------------------------


@sound("sfx", peak_db=-6.0)
def ui_click():
    k = int(0.05 * RATE)
    return sine(glide(1800, 1200, 0.05), 0.05) * env_exp(k, 0.01)


@sound("sfx", peak_db=-5.0)
def correct():
    """Small success tick for a step done."""
    out = silence(0.7)
    place(out, bell(note("E6"), 0.6, decay=0.25, bright=0.3), 0)
    place(out, bell(note("A6"), 0.6, decay=0.3, bright=0.3) * 0.8, 0.07)
    return out


@sound("sfx", peak_db=-6.0)
def wrong():
    """A soft, rubbery 'bonk' for mistakes: never harsh."""
    secs = 0.35
    k = int(secs * RATE)
    return lowpass(tri(glide(220, 130, secs, 0.5), secs), 900) * env_exp(k, 0.09)


@sound("sfx", peak_db=-8.0)
def squeak():
    """Rubber-duck squeak (eye poke): a wobbly nasal pitch bend."""
    secs = 0.32
    k = int(secs * RATE)
    t = t_axis(secs)
    f = 900 + 500 * np.sin(np.pi * t / secs) + 40 * np.sin(2 * np.pi * 28 * t)
    raw = square(f, secs, 0.25)
    nasal = bandpass(raw, 700, 3200)
    return nasal * env_adsr(k, a=0.01, d=0.05, s=0.8, r=0.08)


@sound("sfx", peak_db=-4.0)
def boink():
    """Whimsical tuning-fork strike: a springy pitch drop with a metallic ring."""
    secs = 0.9
    k = int(secs * RATE)
    t = t_axis(secs)
    f = 260 + 420 * np.exp(-t / 0.05) + 20 * np.sin(2 * np.pi * 9 * t) * np.exp(-t / 0.3)
    spring = sine(f, secs) * env_exp(k, 0.25)
    ring = bell(880, secs, decay=0.5, bright=0.4) * 0.25
    return spring + ring


@sound("sfx", peak_db=-8.0)
def fork_hum():
    """The fork humming after a good strike (A440, fading)."""
    secs = 3.0
    k = int(secs * RATE)
    t = t_axis(secs)
    return (sine(440, secs) + 0.1 * sine(880, secs)) * env_exp(k, 1.2, attack=0.02) * (1 + 0.05 * np.sin(2 * np.pi * 5 * t))


@sound("sfx", peak_db=-6.0)
def sniff():
    """Two quick inward sniffs."""
    rng = rng_for("sniff")
    out = silence(0.55)
    for at in (0.0, 0.22):
        k = int(0.18 * RATE)
        s = bandpass(noise(0.18, rng), 1200, glide(2500, 5000, 0.18)) * env_adsr(k, a=0.04, d=0.05, s=0.6, r=0.05)
        place(out, s, at)
    return out


@sound("sfx", peak_db=-6.0)
def blech():
    """Patient recoiling from a bad smell: a low, unimpressed 'bleh' (vowel-ish buzz)."""
    secs = 0.45
    k = int(secs * RATE)
    f = glide(180, 120, secs)
    buzz = square(f, secs, 0.2)
    vowel = bandpass(buzz, 400, 1400) + 0.4 * bandpass(buzz, 1800, 2600)
    return vowel * env_adsr(k, a=0.02, d=0.1, s=0.6, r=0.15)


@sound("sfx", peak_db=-6.0)
def whoosh():
    """Moving a tool too fast."""
    rng = rng_for("whoosh")
    secs = 0.4
    k = int(secs * RATE)
    return bandpass(noise(secs, rng), 300, glide(800, 3500, secs)) * env_adsr(k, a=0.12, d=0.05, s=0.7, r=0.2)


@sound("sfx", peak_db=-5.0)
def pin_tink():
    """Sharp end of the neuro-tip: a tiny metallic tink."""
    return bell(2600, 0.4, decay=0.12, bright=0.7)


@sound("sfx", peak_db=-7.0)
def cotton_pat():
    """Soft end: a muffled, fluffy pat."""
    rng = rng_for("cotton_pat")
    k = int(0.15 * RATE)
    return lowpass(noise(0.15, rng), 700) * env_exp(k, 0.03, attack=0.01)


@sound("sfx", peak_db=-7.0)
def squish():
    """Facial muscle twitch: a short wet blip."""
    secs = 0.12
    k = int(secs * RATE)
    return sine(glide(300, 700, secs, 0.5), secs) * env_exp(k, 0.04)


@sound("sfx", peak_db=-3.0)
def chomp():
    """Mouth snapping shut on the depressor: clack + thud."""
    rng = rng_for("chomp")
    out = silence(0.4)
    k = int(0.05 * RATE)
    place(out, bandpass(noise(0.05, rng), 1500, 6000) * env_exp(k, 0.01), 0)
    k = int(0.25 * RATE)
    place(out, sine(glide(140, 60, 0.25), 0.25) * env_exp(k, 0.07), 0.01)
    return out


@sound("sfx", peak_db=-11.0)
def gag():
    """Gag reflex: a throaty 'hurk' (low buzz squeezed through a narrowing filter)."""
    secs = 0.5
    k = int(secs * RATE)
    t = t_axis(secs)
    f = 110 + 60 * np.sin(np.pi * t / secs)
    buzz = square(f, secs, 0.3)
    return lowpass(buzz, 1400 - 1000 * t / secs) * env_adsr(k, a=0.02, d=0.1, s=0.7, r=0.15)


@sound("sfx", peak_db=-3.0)
def pop():
    """Shoulder dislocating: a cartoon cork pop."""
    rng = rng_for("pop")
    secs = 0.25
    k = int(secs * RATE)
    body = sine(glide(500, 1400, 0.06), 0.06) * env_exp(int(0.06 * RATE), 0.02)
    click = highpass(noise(0.01, rng), 2000)
    out = silence(secs)
    place(out, click, 0)
    place(out, body, 0.005)
    return out * np.linspace(1, 0.9, k)


@sound("sfx", peak_db=-9.0)
def strain():
    """Muscles straining: a slow rubbery creak."""
    rng = rng_for("strain")
    secs = 0.7
    k = int(secs * RATE)
    t = t_axis(secs)
    ticks = (np.sin(2 * np.pi * (25 + 10 * t) * t) > 0.95).astype(float)
    creak = bandpass(ticks + 0.2 * noise(secs, rng), 300, 1500)
    return creak * env_adsr(k, a=0.1, d=0.1, s=0.8, r=0.2)


@sound("sfx", peak_db=-6.0)
def slurp():
    """Wet tongue movement."""
    rng = rng_for("slurp")
    secs = 0.35
    k = int(secs * RATE)
    tone = sine(glide(400, 900, secs, 0.5), secs) * 0.5
    wet = bandpass(noise(secs, rng), 800, 3000) * 0.5
    return (tone + wet) * env_adsr(k, a=0.03, d=0.08, s=0.6, r=0.12)


@sound("sfx", peak_db=-6.0)
def spit():
    rng = rng_for("spit")
    secs = 0.25
    k = int(secs * RATE)
    return highpass(noise(secs, rng), 2500) * env_exp(k, 0.05, attack=0.005)


@sound("sfx", peak_db=-5.0)
def gulp():
    """Swallowing (Level 9's failure): a descending glug."""
    secs = 0.45
    k = int(secs * RATE)
    return sine(glide(500, 90, secs, 0.7), secs) * env_exp(k, 0.15)


@sound("sfx", peak_db=-5.0)
def splat():
    """Vomit splatter, kept cartoonish."""
    rng = rng_for("splat")
    secs = 0.6
    k = int(secs * RATE)
    return lowpass(noise(secs, rng), glide(5000, 300, secs)) * env_exp(k, 0.15, attack=0.005)


# Voices ------------------------------------------------------------------------------------
# No words: a soft murmur of vowel-ish syllables plays under each caption.


def murmur(base, seed, syllables=7):
    rng = rng_for(seed)
    out = silence(syllables * 0.16 + 0.2)
    formants = [(700, 1200), (400, 2000), (500, 900), (300, 2300), (600, 1700)]
    for i in range(syllables):
        secs = rng.uniform(0.09, 0.15)
        k = int(secs * RATE)
        f = base * rng.uniform(0.9, 1.15) * glide(1.0, rng.uniform(0.92, 1.05), secs)
        src = square(f, secs, 0.35)
        f1, f2 = formants[rng.integers(len(formants))]
        syl = bandpass(src, f1 * 0.7, f1 * 1.3) + 0.5 * bandpass(src, f2 * 0.8, f2 * 1.2)
        place(out, syl * env_adsr(k, a=0.015, d=0.03, s=0.8, r=0.04), i * 0.16)
    return lowpass(out, 3000)


@sound("voice", peak_db=-10.0)
def murmur_doctor():
    """Low, calm murmur under the doctor's captions."""
    return murmur(110, "murmur_doctor")


@sound("voice", peak_db=-10.0)
def murmur_patient():
    """Slightly higher, politer murmur under the patient's captions."""
    return murmur(190, "murmur_patient")


# --- Export ----------------------------------------------------------------------------------


def write_wav(path, data, peak_db, loop=False):
    if not loop:
        # Tiny fades so one-shots never start or stop with a click.
        fade_in, fade_out = int(0.004 * RATE), int(0.02 * RATE)
        data = data.copy()
        data[:fade_in] *= np.linspace(0, 1, fade_in)
        data[-fade_out:] *= np.linspace(1, 0, fade_out)
    peak = np.max(np.abs(data)) or 1.0
    data = data / peak * (10 ** (peak_db / 20))
    pcm = (np.clip(data, -1, 1) * 32767).astype("<i2")
    path.parent.mkdir(parents=True, exist_ok=True)
    with wave.open(str(path), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(RATE)
        w.writeframes(pcm.tobytes())


def main(names):
    unknown = [n for n in names if n not in SOUNDS]
    if unknown:
        sys.exit("Unknown sound(s): %s. Known: %s" % (", ".join(unknown), ", ".join(sorted(SOUNDS))))
    for name in names or SOUNDS:
        folder, fn, peak_db, loop = SOUNDS[name]
        path = ROOT / folder / (name + ".wav")
        write_wav(path, fn(), peak_db, loop)
        print("wrote", path.relative_to(ROOT.parent.parent))


if __name__ == "__main__":
    main(sys.argv[1:])
