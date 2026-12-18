#!/usr/bin/env python3
"""Generates every sound effect and music track in res://audio/.

All sounds are synthesized here from scratch (oscillators, noise, envelopes,
a small sequencer for the music), so they are original and free of any
copyright. Re-run after changing something:

    python3 tools/generate_audio.py            # everything
    python3 tools/generate_audio.py explosion  # only sounds whose name contains "explosion"

Sound effects are written as 16-bit mono WAV to audio/sfx/, music as Ogg
Vorbis to audio/music/ (needs ffmpeg). Godot imports them on the next editor
start, or with `godot --headless --import`.

The names must match Audio.SOUNDS / Audio.MUSIC in autoload/audio.gd.
"""

import math
import os
import random
import struct
import subprocess
import sys
import tempfile
import wave

SR = 44100
ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "audio")
SFX_DIR = os.path.join(ROOT, "sfx")
MUSIC_DIR = os.path.join(ROOT, "music")


# =============================================================================
# BUILDING BLOCKS
# =============================================================================

def n_samples(seconds):
    return max(1, int(seconds * SR))


def _value(v, t):
    """v is a number or a function of time (seconds) -> number."""
    return v(t) if callable(v) else v


def osc(freq, dur, wave_type="sine", duty=0.5, vibrato=0.0, vib_rate=6.0, seed=0):
    """An oscillator. freq may be a function of time for sweeps."""
    rng = random.Random(seed)
    out = []
    phase = 0.0
    noise_val = 0.0
    for i in range(n_samples(dur)):
        t = i / SR
        f = _value(freq, t)
        if vibrato:
            f *= 1.0 + vibrato * math.sin(2 * math.pi * vib_rate * t)
        prev = phase
        phase = (phase + f / SR) % 1.0
        if wave_type == "sine":
            s = math.sin(2 * math.pi * phase)
        elif wave_type == "square":
            s = 1.0 if phase < duty else -1.0
        elif wave_type == "saw":
            s = 2.0 * phase - 1.0
        elif wave_type == "tri":
            s = 4.0 * abs(phase - 0.5) - 1.0
        elif wave_type == "noise":  # pitched noise: new random value each cycle
            if phase < prev:
                noise_val = rng.uniform(-1, 1)
            s = noise_val
        else:
            raise ValueError(wave_type)
        out.append(s)
    return out


def noise(dur, seed=0):
    rng = random.Random(seed)
    return [rng.uniform(-1, 1) for _ in range(n_samples(dur))]


def env(sig, attack=0.005, decay=None, release=0.01, curve=1.0):
    """Attack ramp, then either an exponential decay (time constant `decay`)
    or a flat sustain, and a short release at the very end (no clicks)."""
    n = len(sig)
    a = n_samples(attack)
    r = n_samples(release)
    out = []
    for i, s in enumerate(sig):
        t = i / SR
        g = 1.0
        if i < a:
            g = i / a
        elif decay:
            g = math.exp(-(t - attack) / decay)
        if i > n - r:
            g *= (n - i) / r
        out.append(s * (g ** curve))
    return out


def shape(sig, fn):
    """Multiplies by an arbitrary gain function of time."""
    return [s * fn(i / SR) for i, s in enumerate(sig)]


def lowpass(sig, cutoff):
    """One-pole low-pass. cutoff (Hz) may be a function of time."""
    out = []
    y = 0.0
    for i, s in enumerate(sig):
        c = _value(cutoff, i / SR)
        a = 1.0 - math.exp(-2 * math.pi * c / SR)
        y += a * (s - y)
        out.append(y)
    return out


def highpass(sig, cutoff):
    low = lowpass(sig, cutoff)
    return [s - l for s, l in zip(sig, low)]


def bandpass(sig, low_hz, high_hz):
    return lowpass(highpass(sig, low_hz), high_hz)


def gain(sig, g):
    return [s * g for s in sig]


def mix(*parts):
    """parts: (signal, start_seconds) or (signal, start_seconds, gain)."""
    length = 0
    for p in parts:
        length = max(length, n_samples(p[1]) + len(p[0]))
    out = [0.0] * length
    for p in parts:
        sig, start = p[0], n_samples(p[1]) if p[1] > 0 else 0
        g = p[2] if len(p) > 2 else 1.0
        for i, s in enumerate(sig):
            out[start + i] += s * g
    return out


def soft_clip(sig, drive=1.0):
    return [math.tanh(s * drive) for s in sig]


def normalize(sig, peak=0.9):
    m = max((abs(s) for s in sig), default=0.0)
    return sig if m == 0 else [s * peak / m for s in sig]


def sweep(f0, f1, dur, curve="exp"):
    """Frequency going from f0 to f1 over dur seconds."""
    if curve == "exp":
        return lambda t: f0 * (f1 / f0) ** min(t / dur, 1.0)
    return lambda t: f0 + (f1 - f0) * min(t / dur, 1.0)


def note(name):
    """'A4' / 'C#5' / 'Bb3' -> frequency."""
    names = {"C": 0, "D": 2, "E": 4, "F": 5, "G": 7, "A": 9, "B": 11}
    semis = names[name[0]]
    rest = name[1:]
    if rest[0] == "#":
        semis += 1
        rest = rest[1:]
    elif rest[0] == "b":
        semis -= 1
        rest = rest[1:]
    midi = 12 * (int(rest) + 1) + semis
    return midi_freq(midi)


def midi_freq(midi):
    return 440.0 * 2 ** ((midi - 69) / 12)


def tone(freq, dur, wave_type="square", duty=0.5, decay=None, attack=0.004, vibrato=0.0):
    return env(osc(freq, dur, wave_type, duty, vibrato), attack=attack, decay=decay)


def blip_seq(notes, step, dur=None, wave_type="square", duty=0.5, decay=0.08, vol=1.0):
    """Short notes one after another (arpeggios, jingles)."""
    parts = []
    for i, n in enumerate(notes):
        if n is None:
            continue
        f = note(n) if isinstance(n, str) else n
        parts.append((tone(f, dur or step * 1.5, wave_type, duty, decay), i * step, vol))
    return mix(*parts)


def write_wav(path, sig, rate=SR):
    with wave.open(path, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(rate)
        w.writeframes(b"".join(struct.pack("<h", int(max(-1.0, min(1.0, s)) * 32767)) for s in sig))


# =============================================================================
# SOUND EFFECTS
# =============================================================================
# Each function returns one signal. Lists of seeds make variations
# (name_1.wav, name_2.wav, ...), picked at random by the game.

# --- Round start -------------------------------------------------------------

def countdown_tick():
    body = mix((tone(note("A5"), 0.22, "square", 0.25, decay=0.07), 0, 0.5),
               (tone(note("A5"), 0.22, "sine", decay=0.09), 0, 0.8))
    return normalize(body, 0.75)


def countdown_go():
    # The same beep an octave up, held, with a bright chord under it.
    lead = env(osc(note("A6"), 0.7, "square", 0.25, vibrato=0.006), attack=0.005, decay=0.35)
    chord = mix((tone(note("A5"), 0.7, "sine", decay=0.3), 0),
                (tone(note("C#6"), 0.7, "sine", decay=0.3), 0),
                (tone(note("E6"), 0.7, "sine", decay=0.3), 0))
    return normalize(mix((lead, 0, 0.45), (chord, 0, 0.5)), 0.85)


# --- Bombs -------------------------------------------------------------------

def bomb_place(seed):
    rng = random.Random(seed)
    f = 170 * rng.uniform(0.9, 1.1)
    thud = env(osc(sweep(f, 55, 0.12), 0.16, "sine"), attack=0.002, decay=0.05)
    click = env(lowpass(noise(0.03, seed), 3000), attack=0.001, decay=0.008)
    return normalize(mix((thud, 0), (click, 0, 0.5)), 0.7)


def bomb_kick():
    body = env(osc(sweep(260, 90, 0.08), 0.14, "sine"), attack=0.001, decay=0.045)
    smack = env(bandpass(noise(0.06, 3), 400, 4000), attack=0.001, decay=0.015)
    slide = shape(bandpass(noise(0.25, 4), 300, 1200), lambda t: 0.25 * math.exp(-t / 0.08))
    return normalize(soft_clip(mix((body, 0), (smack, 0, 0.8), (slide, 0.02)), 1.5), 0.85)


def bomb_stop():
    knock = env(osc(sweep(420, 260, 0.05), 0.1, "sine"), attack=0.001, decay=0.025)
    wood = env(bandpass(noise(0.05, 7), 600, 2500), attack=0.001, decay=0.01)
    return normalize(mix((knock, 0), (wood, 0, 0.6)), 0.6)


def bomb_throw():
    dur = 0.32
    swish = shape(noise(dur, 11), lambda t: math.sin(math.pi * t / dur) ** 2)
    swish = lowpass(highpass(swish, sweep(500, 1600, dur)), sweep(1500, 4500, dur))
    grunt = env(osc(sweep(200, 140, 0.08), 0.1, "tri"), attack=0.002, decay=0.03)
    return normalize(mix((swish, 0), (grunt, 0, 0.35)), 0.75)


def bomb_deflect():
    # A sharp "bat hit": hard transient, metallic ring, then a quick whoosh.
    crack = env(highpass(noise(0.04, 21), 1500), attack=0.0005, decay=0.006)
    thump = env(osc(sweep(400, 120, 0.05), 0.08, "sine"), attack=0.0005, decay=0.02)
    ring = mix((tone(1320, 0.35, "sine", decay=0.1), 0),
               (tone(1980, 0.35, "sine", decay=0.07), 0, 0.6),
               (tone(2770, 0.3, "sine", decay=0.05), 0, 0.4))
    dur = 0.22
    whoosh = shape(noise(dur, 22), lambda t: math.sin(math.pi * t / dur))
    whoosh = lowpass(highpass(whoosh, sweep(900, 2500, dur)), 6000)
    return normalize(mix((crack, 0), (thump, 0, 0.9), (ring, 0.002, 0.5), (whoosh, 0.03, 0.35)), 0.9)


def bomb_bounce():
    return normalize(env(osc(sweep(700, 1050, 0.05), 0.1, "tri"), attack=0.002, decay=0.03), 0.5)


def bomb_land():
    thud = env(osc(sweep(140, 45, 0.15), 0.22, "sine"), attack=0.002, decay=0.07)
    dust = env(lowpass(noise(0.12, 31), 1800), attack=0.002, decay=0.03)
    return normalize(soft_clip(mix((thud, 0), (dust, 0, 0.6)), 1.3), 0.8)


def fall_whistle(f0, f1, dur, seed):
    whistle = osc(sweep(f0, f1, dur), dur, "sine", vibrato=0.01, vib_rate=9)
    whistle = shape(whistle, lambda t: min(t / 0.03, 1.0) * (1 - t / dur) ** 1.5)
    air = shape(bandpass(noise(dur, seed), 800, 3000), lambda t: 0.15 * (1 - t / dur))
    return normalize(mix((whistle, 0), (air, 0)), 0.6)


def bomb_fall():
    return fall_whistle(1600, 500, 0.6, 41)


def explosion(seed):
    rng = random.Random(seed)
    dur = 1.1
    rumble = lowpass(noise(dur, seed), lambda t: 200 + 3500 * math.exp(-t / 0.08))
    rumble = shape(rumble, lambda t: min(t / 0.004, 1.0) * math.exp(-t / 0.28))
    sub = env(osc(sweep(90 * rng.uniform(0.9, 1.1), 28, 0.5), dur, "sine"), attack=0.002, decay=0.22)
    crack = env(highpass(noise(0.08, seed + 1), 2000), attack=0.0005, decay=0.012)
    debris = shape(bandpass(noise(dur, seed + 2), 1500, 5000),
                   lambda t: 0.12 * math.exp(-t / 0.35))
    out = mix((rumble, 0, 1.0), (sub, 0, 0.9), (crack, 0, 0.5), (debris, 0.05, 0.6))
    return normalize(soft_clip(out, 2.2), 0.95)


def explosion_chain(seed):
    """Layered over a chain reaction: deeper, longer and rolling, like thunder.
    The game plays it louder and lower the more bombs join the chain."""
    rng = random.Random(seed)
    dur = 1.9
    sub = env(osc(sweep(70 * rng.uniform(0.9, 1.1), 20, 0.9), dur, "sine"), attack=0.003, decay=0.45)
    rumble = lowpass(noise(dur, seed), lambda t: 120 + 1800 * math.exp(-t / 0.15))
    rumble = shape(rumble, lambda t: min(t / 0.01, 1.0) * math.exp(-t / 0.55))
    # Rolling: a few more bursts as the blast carries on.
    rolls = []
    for i in range(3):
        start = 0.09 + i * rng.uniform(0.08, 0.14)
        burst = lowpass(noise(0.7, seed + 10 + i), lambda t: 150 + 1200 * math.exp(-t / 0.1))
        rolls.append((shape(burst, lambda t: min(t / 0.005, 1.0) * math.exp(-t / 0.22)), start, 0.6 - i * 0.12))
    out = mix((sub, 0, 1.0), (rumble, 0, 0.9), *rolls)
    return normalize(soft_clip(out, 2.5), 0.95)


# --- Sudden death -------------------------------------------------------------

def sudden_death():
    """An alarm: two rising siren wails over a low drone, then a hit."""
    dur = 1.6
    wail = osc(lambda t: 520 + 380 * abs(math.sin(math.pi * t / 0.75)), dur, "saw")
    wail = lowpass(wail, 2600)
    wail = shape(wail, lambda t: min(t / 0.03, 1.0) * (1 - t / dur) ** 0.6)
    drone = env(osc(55, dur, "square", duty=0.3), attack=0.01, decay=0.9)
    hit = env(osc(sweep(160, 40, 0.3), 0.4, "sine"), attack=0.002, decay=0.12)
    return normalize(soft_clip(mix((wail, 0, 0.6), (lowpass(drone, 600), 0, 0.35), (hit, 0, 0.9)), 1.4), 0.85)


def sky_target():
    """A crosshair locks on: two quick high pings."""
    return normalize(mix((tone(1760, 0.07, "sine", decay=0.03), 0), (tone(2350, 0.08, "sine", decay=0.04), 0.07)), 0.35)


def sky_whistle():
    """A bomb dropping out of the sky - a long, falling whistle."""
    return fall_whistle(2200, 700, 0.6, 61)


def missile_whoosh():
    """A missile screaming in: rising roar of noise with a hard edge."""
    dur = 0.4
    roar = bandpass(noise(dur, 71), 400, 4000)
    roar = shape(roar, lambda t: (t / dur) ** 1.5)
    scream = osc(sweep(900, 1500, dur), dur, "saw")
    scream = shape(lowpass(scream, 3000), lambda t: 0.3 * (t / dur) ** 2)
    return normalize(mix((roar, 0), (scream, 0)), 0.7)


def void_hop():
    """The void's bomb landing and springing off again: a rubbery boing."""
    boing = osc(sweep(180, 420, 0.25), 0.3, "sine", vibrato=0.04, vib_rate=28)
    boing = env(boing, attack=0.003, decay=0.12)
    thud = env(osc(sweep(120, 50, 0.08), 0.1, "sine"), attack=0.001, decay=0.03)
    return normalize(mix((boing, 0, 0.8), (thud, 0, 0.7)), 0.6)


def void_crumble():
    """A tile breaking away: crunchy rubble falling off into the deep."""
    rng = random.Random(81)
    dur = 0.7
    parts = []
    for i in range(7):
        start = rng.uniform(0.0, 0.25)
        grit = env(bandpass(noise(0.08, 90 + i), 600, 3500), attack=0.001, decay=0.02)
        parts.append((grit, start, rng.uniform(0.3, 0.7)))
    fall = shape(lowpass(noise(dur, 99), lambda t: 900 * (1 - t / dur) + 80),
                 lambda t: min(t / 0.02, 1.0) * (1 - t / dur) ** 2)
    return normalize(mix((fall, 0, 0.8), *parts), 0.6)


def bomb_launch():
    """A launcher firing: a deep thump and a rushing whoosh upwards."""
    thump = env(osc(sweep(110, 40, 0.18), 0.25, "sine"), attack=0.002, decay=0.08)
    rush = bandpass(noise(0.45, 121), 500, 3500)
    rush = shape(rush, lambda t: min(t / 0.03, 1.0) * (1 - t / 0.45) ** 1.5)
    rise = osc(sweep(250, 900, 0.4), 0.45, "tri")
    rise = shape(rise, lambda t: 0.25 * (1 - t / 0.45))
    return normalize(soft_clip(mix((thump, 0, 1.0), (rush, 0.01, 0.6), (rise, 0.01, 0.5)), 1.3), 0.8)


def teleport():
    """Through a warp or teleporter: a shimmering upward sweep."""
    dur = 0.35
    sweep_up = osc(sweep(300, 1800, dur), dur, "sine", vibrato=0.05, vib_rate=30)
    sweep_up = shape(sweep_up, lambda t: min(t / 0.01, 1.0) * (1 - t / dur))
    shimmer = shape(highpass(noise(dur, 111), 4000), lambda t: 0.25 * math.sin(math.pi * t / dur))
    return normalize(mix((sweep_up, 0, 0.8), (shimmer, 0, 0.5)), 0.6)


# --- Arena -------------------------------------------------------------------

def block_break(seed):
    rng = random.Random(seed)
    parts = [(env(osc(sweep(220, 80, 0.12), 0.15, "sine"), attack=0.001, decay=0.04), 0, 0.6)]
    # Crumbling: a spray of small cracks and bits.
    for _ in range(14):
        start = rng.uniform(0, 0.22) ** 1.5
        grain = env(bandpass(noise(0.05, rng.randrange(10000)), rng.uniform(400, 1200), rng.uniform(2500, 6000)),
                    attack=0.0005, decay=rng.uniform(0.006, 0.02))
        parts.append((grain, start, rng.uniform(0.3, 0.8)))
    return normalize(mix(*parts), 0.65)


def powerup_burn():
    dur = 0.35
    sizzle = shape(highpass(noise(dur, 51), 3000), lambda t: math.exp(-t / 0.12))
    pop = env(osc(sweep(900, 300, 0.06), 0.08, "square", 0.3), attack=0.001, decay=0.02)
    return normalize(mix((sizzle, 0, 0.7), (pop, 0, 0.4)), 0.55)


# --- Items: picked up with a mechanical clack and a chirp; used with their own sound --

def _item_pickup(notes, seed):
    # A clack (it's in hand) and a short techy chirp - its notes its own.
    clack = shape(bandpass(noise(0.05, seed), 1500, 6000), lambda t: math.exp(-t / 0.012))
    chirp = blip_seq(notes, 0.05, wave_type="square", duty=0.25, decay=0.05)
    return normalize(mix((clack, 0, 0.7), (lowpass(chirp, 6000), 0.03, 0.5)), 0.75)


def pickup_item_mega_bomb():
    return _item_pickup(['C5', 'G5', 'C6'], 140)


def pickup_item_laser():
    return _item_pickup(['E5', 'B5', 'E6'], 141)


def pickup_item_orbital():
    return _item_pickup(['G5', 'D6', 'G6'], 142)


def pickup_item_panic():
    return _item_pickup(['C6', 'C6', 'C6'], 143)


def pickup_item_teleport():
    return _item_pickup(['A5', 'E6', 'A6'], 144)


def pickup_item_remote_bomb():
    return _item_pickup(['D5', 'A5', 'D6'], 145)


def pickup_item_mine():
    return _item_pickup(['F5', 'C6'], 146)


def pickup_item_swap():
    return _item_pickup(['C5', 'G5', 'C5', 'G5'], 147)


def pickup_item_shockwave():
    return _item_pickup(['C5', 'C6'], 148)


def pickup_item_curse_grenade():
    return _item_pickup(['E5', 'D#5', 'E5'], 149)


def pickup_item_decoy():
    return _item_pickup(['G5', 'G5', 'D6'], 150)


def pickup_item_portal():
    return _item_pickup(['A5', 'C6', 'E6', 'A6'], 151)


def pickup_item_smoke():
    return _item_pickup(['D5', 'F5'], 152)


def pickup_item_void_bomb():
    return _item_pickup(["C5", "F#5", "C5"], 153)


def big_explosion():
    # A bomb with max fire: a deeper boom that rolls on.
    boom = env(osc(sweep(110, 32, 0.9), 1.1, "sine"), attack=0.003, decay=0.5)
    crash = shape(lowpass(noise(1.2, 170), sweep(5000, 600, 1.2)), lambda t: math.exp(-t / 0.35))
    roll = shape(lowpass(noise(1.4, 171), 250), lambda t: math.sin(math.pi * min(t / 1.4, 1)) * 0.8)
    return normalize(mix((boom, 0, 1.0), (crash, 0, 0.7), (roll, 0.1, 0.6)), 0.9)


def mega_explosion():
    # The mega bomb: the biggest boom there is - a crack, a crushing sub-bass
    # drop, a wall of noise, debris crackling down for a long while after.
    crack = shape(highpass(noise(0.15, 172), 1500), lambda t: math.exp(-t / 0.03))
    sub = env(osc(sweep(80, 18, 2.2), 2.6, "sine"), attack=0.004, decay=1.2)
    body = env(osc(sweep(160, 40, 1.0), 1.3, "saw"), attack=0.004, decay=0.5)
    wall = shape(lowpass(noise(2.6, 173), sweep(8000, 300, 2.6)), lambda t: math.exp(-t / 0.7))
    debris = shape(bandpass(noise(2.4, 174), 1500, 5000),
                   lambda t: (math.sin(t * 230) > 0.6) * math.exp(-t / 0.8) * min(t / 0.3, 1))
    return normalize(soft_clip(mix((crack, 0, 0.9), (sub, 0, 1.0), (lowpass(body, 900), 0, 0.6),
                                   (wall, 0, 0.9), (debris, 0.25, 0.35)), 1.6), 0.98)


def void_bomb():
    # The void: a rush of air sucked in, rising, then a hollow thud as it
    # snaps shut - and a ringing nothing.
    dur = 0.6
    suck = shape(bandpass(noise(dur, 175), 300, 4000), lambda t: (t / dur) ** 2)
    rise = env(osc(sweep(80, 600, dur), dur, "sine"), attack=0.3, decay=None)
    thud = env(osc(sweep(90, 30, 0.3), 0.4, "sine"), attack=0.002, decay=0.2)
    ring = env(osc(note("F#5"), 0.9, "sine", vibrato=0.01, vib_rate=5), attack=0.01, decay=0.6)
    return normalize(mix((suck, 0, 0.7), (rise, 0, 0.3), (thud, dur, 1.0), (ring, dur, 0.25)), 0.85)


def panic_alarm():
    # A quick two-tone alarm.
    return normalize(blip_seq(["A5", "D5", "A5", "D5"], 0.08, dur=0.09, wave_type="square", duty=0.5, decay=None), 0.55)


def remote_beep():
    # Beep-beep-boop: detonate.
    return normalize(blip_seq(["E6", "E6", "C6"], 0.07, wave_type="square", duty=0.3, decay=0.04), 0.5)


def mine_click():
    # A sharp metallic click underfoot.
    click = shape(bandpass(noise(0.04, 176), 2000, 8000), lambda t: math.exp(-t / 0.006))
    ting = tone(note("A6"), 0.08, "tri", decay=0.03)
    return normalize(mix((click, 0, 0.9), (ting, 0, 0.4)), 0.7)


def item_aim():
    # A targeting beep-beep.
    return normalize(blip_seq(["A6", None, "A6"], 0.06, wave_type="square", duty=0.5, decay=0.03), 0.5)


def mine_place():
    # A heavy clunk and a click: armed.
    clunk = env(osc(sweep(180, 90, 0.1), 0.15, "square", 0.4), attack=0.002, decay=0.08)
    click = tone(note("E6"), 0.03, "square", 0.3, decay=0.01)
    return normalize(mix((lowpass(clunk, 1500), 0, 0.8), (click, 0.12, 0.5)), 0.7)


def decoy_poof():
    # A soft puff of smoke.
    poof = shape(lowpass(noise(0.35, 160), sweep(3000, 500, 0.35)), lambda t: min(t / 0.01, 1) * math.exp(-t / 0.09))
    return normalize(poof, 0.6)


def smoke_bomb():
    # A pop and a long hiss of smoke pouring out.
    pop = env(osc(sweep(400, 120, 0.06), 0.08, "sine"), attack=0.001, decay=0.05)
    hiss = shape(highpass(noise(1.0, 161), 1500), lambda t: min(t / 0.05, 1) * math.exp(-t / 0.4))
    return normalize(mix((pop, 0, 0.8), (hiss, 0.03, 0.5)), 0.7)


def shockwave():
    # A deep "whoomph" pushing out.
    whoomph = env(osc(sweep(140, 45, 0.3), 0.4, "sine"), attack=0.003, decay=0.2)
    air = shape(lowpass(noise(0.4, 162), sweep(2500, 300, 0.4)), lambda t: math.exp(-t / 0.12))
    return normalize(mix((whoomph, 0, 1.0), (air, 0, 0.5)), 0.8)


def swap_ray():
    # A warbling zap there and back.
    zap = env(osc(lambda t: 900 + 600 * math.sin(t * 60), 0.3, "square", 0.3), attack=0.002, decay=0.2)
    return normalize(lowpass(zap, 5000), 0.6)


def orbital_lock():
    # Locked on: a rising beep, then a distant rumble.
    beeps = blip_seq(["C6", "E6", "G6"], 0.07, wave_type="square", duty=0.5, decay=0.04)
    rumble = shape(lowpass(noise(0.8, 163), 300), lambda t: math.sin(math.pi * min(t / 0.8, 1)) * 0.6)
    return normalize(mix((beeps, 0, 0.5), (rumble, 0.15, 0.6)), 0.7)


def portal_place():
    # A swirling "vwoom" opening up.
    vwoom = env(osc(sweep(150, 700, 0.35), 0.4, "sine", vibrato=0.06, vib_rate=14), attack=0.02, decay=0.25)
    return normalize(mix((vwoom, 0, 0.8), (_sparkle(164, 0.2), 0, 0.3)), 0.65)


# --- Sudden death: the snail, tag, lasers --------------------------------------

def snail_appear():
    # A wet, squelchy "blorp" and a slow slide.
    blorp = env(osc(sweep(120, 380, 0.25), 0.3, "sine", vibrato=0.08, vib_rate=18), attack=0.01, decay=0.2)
    squelch = shape(lowpass(noise(0.4, 131), 900), lambda t: math.sin(math.pi * min(t / 0.4, 1)) * 0.6)
    return normalize(mix((blorp, 0, 0.8), (squelch, 0.05, 0.5)), 0.75)


def snail_eat():
    # A big slurp.
    slurp = env(osc(sweep(500, 90, 0.35), 0.4, "square", 0.3, vibrato=0.1, vib_rate=25), attack=0.005, decay=0.25)
    gulp = env(osc(sweep(160, 70, 0.12), 0.15, "sine"), attack=0.002, decay=0.08)
    return normalize(mix((lowpass(slurp, 2500), 0, 0.7), (gulp, 0.32, 0.8)), 0.8)


def tag_switch():
    # "Tag!" - a quick two-note slap.
    slap = shape(bandpass(noise(0.05, 132), 800, 5000), lambda t: math.exp(-t / 0.015))
    notes = blip_seq(["A5", "D6"], 0.06, wave_type="square", duty=0.25, decay=0.06)
    return normalize(mix((slap, 0, 0.7), (notes, 0.01, 0.5)), 0.7)


def tag_end():
    # Time's up: a buzzer.
    buzz = env(osc(note("C3"), 0.7, "saw"), attack=0.01, decay=0.5)
    buzz2 = env(osc(note("C#3"), 0.7, "saw"), attack=0.01, decay=0.5)
    return normalize(lowpass(mix((buzz, 0, 0.5), (buzz2, 0, 0.5)), 1500), 0.8)


def laser_charge():
    # Charging up: a rising whine with a shimmer.
    whine = env(osc(sweep(200, 1800, 1.2), 1.3, "saw"), attack=0.3, decay=0.6)
    return normalize(mix((lowpass(whine, 3500), 0, 0.6), (_sparkle(133, 0.9), 0, 0.3)), 0.6)


def laser_fire():
    # The beam strikes: a sizzling crack and a deep hum.
    crack = shape(highpass(noise(0.3, 134), 2000), lambda t: math.exp(-t / 0.06))
    hum = env(osc(80, 0.8, "saw"), attack=0.005, decay=0.5)
    zap = env(osc(sweep(3000, 300, 0.2), 0.25, "square", 0.3), attack=0.001, decay=0.1)
    return normalize(mix((crack, 0, 0.6), (lowpass(hum, 600), 0, 0.6), (lowpass(zap, 5000), 0, 0.4)), 0.85)


def gas_ignite():
    # Gas going up: a sucking "fwoomp", then a roar of flame rolling out.
    suck = shape(lowpass(noise(0.12, 170), sweep(400, 2500, 0.12)), lambda t: min(t / 0.1, 1) * 0.6)
    fwoomp = env(osc(sweep(70, 160, 0.2), 0.3, "sine"), attack=0.01, decay=0.2)
    roar = shape(lowpass(noise(1.2, 171), lambda t: 900 + 2500 * math.exp(-t / 0.3)),
                 lambda t: min(t / 0.05, 1) * math.exp(-t / 0.45))
    crackle = shape(highpass(noise(1.0, 172), 3000), lambda t: 0.25 * math.exp(-t / 0.4) * (1 if int(t * 60) % 3 else 0.2))
    return normalize(soft_clip(mix((suck, 0, 0.5), (fwoomp, 0.1, 0.9), (roar, 0.1, 1.0), (crackle, 0.15, 0.5)), 1.6), 0.9)


def storm_charge():
    # Static building up: a crackling buzz, rising.
    buzz = env(osc(sweep(90, 180, 0.9), 0.9, "saw"), attack=0.4, decay=0.4)
    crackle = shape(highpass(noise(0.9, 173), 2500),
                    lambda t: 0.5 * min(t / 0.6, 1) * (1 if int(t * 45) % 4 == 0 else 0.15))
    return normalize(mix((lowpass(buzz, 1200), 0, 0.5), (crackle, 0, 0.6)), 0.5)


def storm_strike():
    # Lightning: a sharp crack, then thunder rolling away.
    crack = env(highpass(noise(0.12, 174), 1800), attack=0.0005, decay=0.03)
    snap = env(osc(sweep(2500, 200, 0.05), 0.06, "square", 0.3), attack=0.0005, decay=0.03)
    thunder = shape(lowpass(noise(1.6, 175), lambda t: 150 + 1500 * math.exp(-t / 0.15)),
                    lambda t: min(t / 0.02, 1) * math.exp(-t / 0.6) * (0.7 + 0.3 * math.sin(t * 9)))
    return normalize(soft_clip(mix((crack, 0, 0.9), (snap, 0, 0.5), (thunder, 0.02, 1.0)), 1.8), 0.95)


def spawner_hatch():
    # A steel hatch sliding: a short grinding slide ending in a clank.
    slide = env(bandpass(noise(0.22, 179), 400, 1800), attack=0.02, decay=0.1)
    clank = env(osc(sweep(900, 600, 0.05), 0.08, "square", 0.3), attack=0.0005, decay=0.03)
    ring = env(osc(1320, 0.2, "sine"), attack=0.0005, decay=0.08)
    return normalize(mix((slide, 0, 0.5), (clank, 0.18, 0.6), (ring, 0.18, 0.15)), 0.45)


def spawner_arm():
    # Arming: a mechanical ratchet and a rising whine.
    ticks = [(env(highpass(noise(0.015, 180 + i), 2000), attack=0.0005, decay=0.006), i * 0.045, 0.5) for i in range(4)]
    whine = env(osc(sweep(400, 900, 0.25), 0.28, "tri"), attack=0.05, decay=0.1)
    return normalize(mix((whine, 0.05, 0.4), *ticks), 0.4)


def bridge_creak():
    # Old planks giving: a low wooden groan, then splintering ticks.
    groan = env(osc(lambda t: 70 + 25 * math.sin(t * 7) + 30 * t, 0.6, "saw"), attack=0.05, decay=0.25)
    rng = random.Random(176)
    ticks = []
    for i in range(6):
        tick = env(bandpass(noise(0.03, 177 + i), 1200, 4500), attack=0.0005, decay=0.01)
        ticks.append((tick, 0.1 + i * 0.07 + rng.uniform(0, 0.04), rng.uniform(0.3, 0.6)))
    return normalize(mix((lowpass(groan, 500), 0, 0.7), *ticks), 0.55)


def bridge_phase_out():
    # A timed bridge winking out: a falling hum that thins away.
    hum = env(osc(sweep(520, 140, 0.35), 0.35, "sine"), attack=0.005, decay=0.25)
    fizz = env(highpass(noise(0.3, 178), 3500), attack=0.01, decay=0.15)
    return normalize(mix((hum, 0, 0.8), (fizz, 0, 0.25)), 0.45)


def vent_puff():
    # Gas hissing out of a grate: a soft breathy whoosh with a low burble.
    hiss = env(bandpass(noise(0.4, 230), 600, 2600), attack=0.03, decay=0.22)
    burble = env(lowpass(noise(0.3, 231), 260), attack=0.02, decay=0.15)
    return normalize(mix((hiss, 0, 0.6), (burble, 0, 0.5)), 0.35)


def vent_place():
    # A grate dropped into the floor: a metallic clank and a first hiss.
    clank = env(osc(sweep(700, 420, 0.06), 0.12, "square", 0.3), attack=0.0005, decay=0.04)
    ring = env(osc(980, 0.3, "sine"), attack=0.0005, decay=0.12)
    hiss = env(bandpass(noise(0.35, 232), 700, 2800), attack=0.05, decay=0.2)
    return normalize(mix((clank, 0, 0.6), (ring, 0, 0.2), (hiss, 0.08, 0.4)), 0.5)


def button_press():
    # A floor button pushed in: a firm click and a tiny thunk.
    click = env(osc(sweep(2200, 1200, 0.02), 0.03, "square", 0.3), attack=0.0005, decay=0.01)
    thunk = env(osc(sweep(220, 120, 0.06), 0.08, "sine"), attack=0.001, decay=0.04)
    return normalize(mix((click, 0, 0.5), (thunk, 0.01, 0.8)), 0.45)


def gate_open():
    # Bars sliding down into the floor: a falling grind and a settling clunk.
    grind = env(bandpass(noise(0.3, 233), sweep(1400, 500, 0.3), 1200), attack=0.02, decay=0.12)
    clunk = env(osc(sweep(260, 140, 0.08), 0.12, "square", 0.25), attack=0.001, decay=0.05)
    return normalize(mix((grind, 0, 0.6), (lowpass(clunk, 1500), 0.24, 0.6)), 0.5)


def gate_shut():
    # ...and rising back up: a rising grind and a hard clang.
    grind = env(bandpass(noise(0.3, 234), sweep(500, 1400, 0.3), 1200), attack=0.02, decay=0.12)
    clang = env(osc(sweep(900, 650, 0.05), 0.2, "square", 0.3), attack=0.0005, decay=0.07)
    ring = env(osc(1240, 0.3, "sine"), attack=0.0005, decay=0.12)
    return normalize(mix((grind, 0, 0.6), (clang, 0.24, 0.5), (ring, 0.24, 0.15)), 0.5)


def bridge_phase_in():
    # ...and coming back: a rising hum that settles with a soft click.
    hum = env(osc(sweep(160, 560, 0.3), 0.3, "sine"), attack=0.12, decay=0.12)
    click = env(osc(sweep(1400, 700, 0.03), 0.04, "square", 0.3), attack=0.0005, decay=0.015)
    return normalize(mix((hum, 0, 0.8), (click, 0.26, 0.35)), 0.45)


# --- Power-ups: bright and rising, each with its own character ---------------

def _sparkle(seed, start=0.0):
    rng = random.Random(seed)
    parts = []
    for i in range(6):
        f = midi_freq(rng.choice([84, 88, 91, 96, 100]))
        parts.append((tone(f, 0.12, "sine", decay=0.03), start + i * 0.035, 0.25))
    return mix(*parts)


def pickup_extra_bomb():
    # Two "pops" and a chime: one more bomb.
    pops = mix((tone(note("C5"), 0.1, "square", 0.5, decay=0.03), 0),
               (tone(note("G5"), 0.14, "square", 0.5, decay=0.05), 0.08))
    return normalize(mix((pops, 0, 0.5), (_sparkle(61, 0.14), 0)), 0.8)


def pickup_fire_range():
    # Rising arpeggio with a burst of flame noise under it.
    arp = blip_seq(["C5", "E5", "G5", "C6", "E6"], 0.045, wave_type="saw", decay=0.06)
    flame = shape(bandpass(noise(0.35, 62), 600, 3000), lambda t: math.sin(math.pi * min(t / 0.35, 1)) * 0.5)
    return normalize(mix((lowpass(arp, 5000), 0, 0.6), (flame, 0, 0.5)), 0.8)


def pickup_speed():
    # A quick "zip" upwards.
    zip_ = env(osc(sweep(300, 2400, 0.18), 0.22, "square", 0.25), attack=0.002, decay=0.12)
    return normalize(mix((lowpass(zip_, 6000), 0, 0.6), (_sparkle(63, 0.12), 0)), 0.8)


def pickup_kick():
    # A boot thump and a two-note "ta-da".
    thump = env(osc(sweep(220, 70, 0.08), 0.12, "sine"), attack=0.001, decay=0.04)
    tada = blip_seq(["G5", "C6"], 0.08, wave_type="square", duty=0.25, decay=0.1)
    return normalize(mix((thump, 0, 0.9), (tada, 0.06, 0.45)), 0.8)


def pickup_throw():
    # Whoosh up and over, landing on a chime.
    dur = 0.25
    whoosh = shape(noise(dur, 64), lambda t: math.sin(math.pi * t / dur))
    whoosh = lowpass(highpass(whoosh, sweep(400, 2000, dur)), 5000)
    chime = blip_seq(["E5", "A5", "E6"], 0.06, wave_type="tri", decay=0.12)
    return normalize(mix((whoosh, 0, 0.6), (chime, 0.1, 0.8)), 0.8)


def pickup_radar():
    # A sonar ping and its echo, then a rising "found you" blip.
    ping = env(osc(note("E6"), 0.5, "sine"), attack=0.002, decay=0.18)
    echo = env(osc(note("E6"), 0.4, "sine"), attack=0.002, decay=0.12)
    blips = blip_seq(["B5", "E6"], 0.06, wave_type="tri", decay=0.08)
    return normalize(mix((ping, 0, 0.7), (echo, 0.22, 0.3), (blips, 0.3, 0.5)), 0.8)


# The blessings' power-up versions: a plain pickup's sparkle, with the
# blessing's sound under it - short, and without its shimmer.
def pickup_pierce():
    shing = env(osc(sweep(2000, 5000, 0.15), 0.35, "saw"), attack=0.001, decay=0.15)
    return normalize(mix((_sparkle(201), 0, 0.8), (lowpass(shing, 8000), 0.05, 0.4)), 0.8)


def pickup_superbomb():
    charge = env(osc(sweep(200, 1600, 0.3), 0.35, "saw"), attack=0.03, decay=0.2)
    thud = tone(note("C3"), 0.2, "sine", 0.8, decay=0.08)
    return normalize(mix((_sparkle(202), 0, 0.7), (lowpass(charge, 3000), 0.0, 0.4), (thud, 0.3, 0.7)), 0.8)


def pickup_max_fire():
    roar = shape(bandpass(noise(0.4, 203), 300, 2500), lambda t: math.sin(math.pi * min(t / 0.4, 1)) * 0.7)
    arp = blip_seq(["C5", "G5", "C6", "G6"], 0.04, wave_type="saw", decay=0.05)
    return normalize(mix((lowpass(arp, 5000), 0, 0.6), (roar, 0.02, 0.5)), 0.8)


def pickup_life():
    # A warm heartbeat, then a bright rising "one up" run.
    beat = mix((tone(note("C3"), 0.12, "sine", 0.9, decay=0.05), 0),
               (tone(note("C3"), 0.12, "sine", 0.7, decay=0.05), 0.14))
    run = blip_seq(["C5", "E5", "G5", "C6", "E6", "G6"], 0.05, wave_type="square", decay=0.05)
    return normalize(mix((beat, 0, 0.7), (lowpass(run, 6000), 0.22, 0.5), (_sparkle(204), 0.4)), 0.8)


def player_respawn():
    # A shimmer sweeping up into a soft "pop" - back in.
    rise = env(osc(sweep(300, 1400, 0.35), 0.4, "tri"), attack=0.2, decay=0.1)
    pop = tone(note("G5"), 0.15, "sine", 0.8, decay=0.05)
    return normalize(mix((lowpass(rise, 4000), 0, 0.6), (pop, 0.33, 0.7), (_sparkle(205, 0.3), 0)), 0.8)


def launch_pad():
    # A big springy "boing" and a rush of air.
    boing = env(osc(sweep(120, 520, 0.3), 0.35, "sine"), attack=0.002, decay=0.2)
    wobble = shape(osc(sweep(300, 700, 0.3), 0.35, "tri"), lambda t: 0.5 + 0.5 * math.sin(t * 60))
    rush = shape(highpass(noise(0.4, 206), 1500), lambda t: math.sin(math.pi * min(t / 0.4, 1)) * 0.5)
    return normalize(mix((boing, 0, 0.8), (env(wobble, 0.005, 0.2), 0, 0.3), (rush, 0.05, 0.5)), 0.8)


def player_flung():
    # A rising, wobbly "waaah!" - up and away.
    voice = osc(sweep(330, 660, 0.6), 0.65, "square")
    vibrato = shape(voice, lambda t: 0.6 + 0.4 * math.sin(t * 45))
    return normalize(lowpass(env(vibrato, 0.03, 0.25), 2200), 0.6)


def player_land():
    # A soft thump and a scuff.
    thump = tone(note("A1"), 0.18, "sine", 0.9, decay=0.06)
    scuff = shape(bandpass(noise(0.1, 207), 400, 1800), lambda t: math.exp(-t / 0.03))
    return normalize(mix((thump, 0, 0.9), (scuff, 0, 0.4)), 0.8)


def airdrop_incoming():
    # A distant plane droning past, and a "pop" as the parachute opens.
    dur = 1.0
    drone = shape(mix((osc(110, dur, "saw"), 0, 0.5), (osc(113, dur, "saw"), 0, 0.5)),
                  lambda t: math.sin(math.pi * t / dur) * 0.6)
    pop = shape(bandpass(noise(0.12, 208), 300, 1500), lambda t: math.exp(-t / 0.04))
    return normalize(mix((lowpass(drone, 700), 0, 0.6), (pop, 0.75, 0.6)), 0.7)


def airdrop_land():
    # A crate's thump on the ground and the canopy rustling down.
    thump = tone(note("D2"), 0.2, "sine", 0.9, decay=0.07)
    knock = shape(bandpass(noise(0.08, 209), 500, 2000), lambda t: math.exp(-t / 0.02))
    rustle = shape(highpass(noise(0.35, 210), 2500), lambda t: math.sin(math.pi * min(t / 0.35, 1)) * 0.25)
    return normalize(mix((thump, 0, 0.8), (knock, 0, 0.5), (rustle, 0.05, 0.4)), 0.8)


def pickup_item_supply_drop():
    return _item_pickup(['G5', 'D6', 'G6'], 211)


def pickup_item_gas_vent():
    return _item_pickup(['E5', 'B5', 'E6'], 235)


def supply_flare():
    # A flare fizzing up into the sky, and a radio's double beep.
    dur = 0.6
    fizz = shape(bandpass(noise(dur, 212), sweep(800, 3000, dur), 4000), lambda t: math.exp(-t / 0.4) * 0.8)
    beeps = mix((tone(note("A5"), 0.07, "square", 0.4, decay=0.03), 0), (tone(note("A5"), 0.07, "square", 0.4, decay=0.03), 0.12))
    return normalize(mix((fizz, 0, 0.6), (lowpass(beeps, 5000), 0.3, 0.5)), 0.8)


def pickup_clone():
    # The same little tune twice, the second an echo a step higher.
    tune = blip_seq(["C5", "E5", "G5"], 0.05, wave_type="square", decay=0.05)
    echo = blip_seq(["D5", "F#5", "A5"], 0.05, wave_type="square", decay=0.05)
    return normalize(mix((lowpass(tune, 5000), 0, 0.6), (lowpass(echo, 5000), 0.17, 0.45), (_sparkle(213), 0.3)), 0.8)


def clone_pop():
    # A wobbly "bloop" splitting in two.
    a = env(osc(sweep(400, 900, 0.18), 0.2, "sine"), attack=0.002, decay=0.1)
    b = env(osc(sweep(420, 1100, 0.18), 0.2, "sine"), attack=0.002, decay=0.1)
    return normalize(mix((a, 0, 0.6), (b, 0.06, 0.5)), 0.8)


# --- Curses: all share a low, dissonant drone, then show what they do --------

def _curse_drone(dur, seed):
    a = osc(note("C3"), dur, "saw")
    b = osc(note("C#3"), dur, "saw")  # a minor second apart: it beats and grinds
    drone = lowpass([x + y for x, y in zip(a, b)], 700)
    return shape(drone, lambda t: min(t / 0.03, 1.0) * math.exp(-t / (dur * 0.45)) * 0.35)


def pickup_curse_speed():
    # A frantic trill that keeps speeding up and climbing: out of control.
    parts = []
    t = 0.0
    step = 0.07
    i = 0
    while t < 0.75:
        f = midi_freq(72 + (i % 2) * 1 + i * 0.6)  # semitone trill, drifting up
        parts.append((tone(f, step * 1.3, "square", 0.5, decay=step * 0.6), t, 0.32))
        t += step
        step = max(0.018, step * 0.86)
        i += 1
    return normalize(mix((_curse_drone(0.9, 71), 0), *parts), 0.8)


def pickup_curse_invert():
    # A woozy phrase that goes down when you'd expect up, with wobbly pitch:
    # everything turned around.
    dur = 0.85
    wobble = osc(lambda t: note("E5") * 2 ** (-(t / dur) * 1.0) * (1 + 0.04 * math.sin(2 * math.pi * 5 * t)),
                 dur, "tri")
    wobble = shape(wobble, lambda t: min(t / 0.02, 1.0) * (1 - t / dur))
    flip = blip_seq(["B4", "F4", "B3"], 0.12, wave_type="square", duty=0.25, decay=0.08)  # tritones down
    return normalize(mix((_curse_drone(dur, 72), 0), (wobble, 0, 0.45), (flip, 0.05, 0.3)), 0.8)


def pickup_curse_bombs():
    # A clock ticking faster and faster, then a low "uh-oh".
    parts = []
    t = 0.0
    step = 0.11
    while t < 0.55:
        tick = env(highpass(noise(0.02, int(t * 1000)), 2500), attack=0.0005, decay=0.004)
        parts.append((mix((tick, 0), (tone(2000, 0.03, "sine", decay=0.008), 0, 0.4)), t, 0.7))
        t += step
        step = max(0.03, step * 0.8)
    uh_oh = mix((tone(note("E4"), 0.18, "square", 0.3, decay=0.12), 0),
                (tone(note("Bb3"), 0.35, "square", 0.3, decay=0.2), 0.16))
    return normalize(mix((_curse_drone(1.0, 73), 0), *parts, (lowpass(uh_oh, 2500), 0.55, 0.4)), 0.8)


def pickup_curse_blind():
    # The lights going out: a falling hum that's muffled more and more.
    dur = 0.9
    hum = osc(sweep(note("A4"), note("A2"), dur), dur, "saw")
    hum = shape(lowpass(hum, sweep(4000, 200, dur)), lambda t: min(t / 0.02, 1.0) * (1 - t / dur))
    click = env(highpass(noise(0.02, 91), 1500), attack=0.0005, decay=0.005)
    return normalize(mix((_curse_drone(dur, 74), 0), (hum, 0, 0.5), (click, 0.0, 0.6)), 0.8)


def pickup_curse_emp():
    # A zap, then everything powering down.
    zap = shape(bandpass(noise(0.25, 92), 1500, 6000),
                lambda t: math.exp(-t / 0.05) * (0.6 + 0.4 * math.sin(2 * math.pi * 60 * t)))
    down = shape(osc(sweep(900, 60, 0.7), 0.7, "square", 0.3), lambda t: min(t / 0.01, 1.0) * (1 - t / 0.7))
    return normalize(mix((_curse_drone(0.95, 75), 0), (zap, 0, 0.8), (lowpass(down, 3000), 0.08, 0.35)), 0.8)


def pickup_curse_sluggish():
    # A slow, sagging "wah-wahh" that drags along.
    dur = 1.0
    wah = osc(lambda t: note("D4") * 2 ** (-(t / dur) * 0.7), dur, "saw")
    wah = shape(lowpass(wah, lambda t: 300 + 1600 * abs(math.sin(math.pi * t * 2.2))), lambda t: min(t / 0.04, 1.0) * (1 - t / dur))
    return normalize(mix((_curse_drone(dur, 76), 0), (wah, 0, 0.55)), 0.8)


def pickup_curse_slippery():
    # A squeaky skid sliding off sideways.
    dur = 0.7
    squeak = osc(lambda t: 1400 + 500 * math.sin(2 * math.pi * 9 * t) - 600 * t / dur, dur, "tri")
    squeak = shape(squeak, lambda t: min(t / 0.01, 1.0) * (1 - t / dur))
    hiss = shape(highpass(noise(dur, 93), 3000), lambda t: 0.25 * (1 - t / dur))
    return normalize(mix((_curse_drone(0.85, 77), 0), (squeak, 0, 0.35), (hiss, 0, 0.5)), 0.8)


def pickup_curse_autorun():
    # Quick running footsteps that don't stop.
    parts = []
    for i in range(9):
        step = env(lowpass(noise(0.04, 94 + i), 900), attack=0.001, decay=0.015)
        parts.append((step, i * 0.075, 0.6 if i % 2 else 0.8))
    run = blip_seq(["C5", "D5", "E5", "F5", "G5", "A5"], 0.07, wave_type="square", duty=0.25, decay=0.05)
    return normalize(mix((_curse_drone(0.85, 78), 0), *parts, (run, 0.05, 0.25)), 0.8)


def pickup_curse_slow_reload():
    # A clock ticking slower and slower.
    parts = []
    t = 0.0
    step = 0.08
    while t < 0.8:
        tick = env(highpass(noise(0.02, int(t * 1000) + 5), 2500), attack=0.0005, decay=0.004)
        parts.append((mix((tick, 0), (tone(1500, 0.03, "sine", decay=0.01), 0, 0.4)), t, 0.7))
        t += step
        step *= 1.45
    return normalize(mix((_curse_drone(1.0, 79), 0), *parts), 0.8)


def pickup_curse_leaky():
    # Drips: things falling out one by one.
    parts = []
    for i, f in enumerate([1200, 950, 1350, 800]):
        drip = env(osc(sweep(f, f * 2.2, 0.06), 0.08, "sine"), attack=0.001, decay=0.025)
        parts.append((drip, 0.05 + i * 0.17, 0.6))
    return normalize(mix((_curse_drone(0.85, 80), 0), *parts), 0.8)


def pickup_curse_paranoia():
    # Whispers and a sudden sting: was that a bomb?
    dur = 0.9
    whisper = shape(bandpass(noise(dur, 95), 2500, 7000),
                    lambda t: 0.3 * abs(math.sin(2 * math.pi * 3.5 * t)) * (1 - t / dur))
    sting = blip_seq(["F#5", "C6"], 0.04, wave_type="square", duty=0.2, decay=0.1)
    return normalize(mix((_curse_drone(dur, 81), 0), (whisper, 0, 0.8), (sting, 0.35, 0.35)), 0.8)


def curse_leak():
    # A little pop: something squeezed out of a pocket.
    pop = env(osc(sweep(300, 900, 0.05), 0.09, "sine"), attack=0.001, decay=0.03)
    puff = env(lowpass(noise(0.05, 96), 2500), attack=0.001, decay=0.012)
    return normalize(mix((pop, 0), (puff, 0, 0.4)), 0.7)


def curse_end():
    # A soft "poof" and a little release upwards: free again.
    poof = shape(lowpass(noise(0.3, 81), sweep(3000, 400, 0.3)), lambda t: min(t / 0.01, 1) * math.exp(-t / 0.08))
    up = blip_seq(["G4", "C5"], 0.07, wave_type="tri", decay=0.08)
    return normalize(mix((poof, 0, 0.7), (up, 0.04, 0.5)), 0.6)


# --- Blessings: a warm golden shimmer, then what each one does ----------------

def _blessing_shimmer(seed, start=0.0):
    # A rising major chord in soft bells, with sparkles on top.
    bells = blip_seq(["C5", "E5", "G5", "C6"], 0.05, dur=0.5, wave_type="sine", decay=0.25)
    return mix((bells, start, 0.6), (_sparkle(seed, start + 0.12), 0, 0.8))


def pickup_bless_chomp():
    # Shimmer, then a quick "wakka" of a mouth snapping.
    wakka = mix(*[(env(osc(sweep(f0, f1, 0.07), 0.08, "square", 0.3), attack=0.002, decay=0.05), i * 0.09, 0.5)
                  for i, (f0, f1) in enumerate([(400, 700), (700, 400), (400, 700)])])
    return normalize(mix((_blessing_shimmer(91), 0), (lowpass(wakka, 3500), 0.2)), 0.8)


def pickup_bless_ghost():
    # Shimmer fading into a hollow "oooo" that wobbles.
    ooo = env(osc(note("A4"), 0.6, "sine", vibrato=0.04, vib_rate=5.0), attack=0.1, decay=0.35)
    return normalize(mix((_blessing_shimmer(92), 0), (ooo, 0.15, 0.6)), 0.8)


def pickup_bless_max_fire():
    # Shimmer over a big rising roar of flame.
    roar = shape(bandpass(noise(0.6, 93), 300, 2500), lambda t: math.sin(math.pi * min(t / 0.6, 1)) * 0.8)
    rise = env(osc(sweep(150, 600, 0.5), 0.55, "saw"), attack=0.02, decay=0.3)
    return normalize(mix((_blessing_shimmer(93), 0), (roar, 0.05, 0.6), (lowpass(rise, 2000), 0.05, 0.3)), 0.8)


def pickup_bless_frenzy():
    # Shimmer, then a rapid patter of bomb "pops".
    pops = mix(*[(tone(note(n), 0.05, "square", 0.5, decay=0.02), i * 0.04, 0.4)
                 for i, n in enumerate(["C5", "D5", "E5", "G5", "A5", "C6", "D6", "E6"])])
    return normalize(mix((_blessing_shimmer(94), 0), (pops, 0.15)), 0.8)


def pickup_bless_pierce():
    # Shimmer and a sharp "shing" cutting straight through.
    shing = env(osc(sweep(2000, 5000, 0.15), 0.4, "saw"), attack=0.001, decay=0.2)
    return normalize(mix((_blessing_shimmer(95), 0), (lowpass(shing, 8000), 0.1, 0.35)), 0.8)


def pickup_bless_lucky():
    # Shimmer and a jingle of coins.
    coins = mix(*[(tone(midi_freq(m), 0.15, "sine", decay=0.06), 0.05 * i, 0.4)
                  for i, m in enumerate([88, 95, 91, 100, 96])])
    return normalize(mix((_blessing_shimmer(96), 0), (coins, 0.12)), 0.8)


def pickup_bless_juggernaut():
    # A heavy stomp under the shimmer.
    stomp = env(osc(sweep(160, 45, 0.18), 0.25, "sine"), attack=0.001, decay=0.12)
    crunch = shape(lowpass(noise(0.15, 97), 1500), lambda t: math.exp(-t / 0.04))
    return normalize(mix((_blessing_shimmer(97), 0.05), (stomp, 0, 1.0), (crunch, 0, 0.5)), 0.8)


def pickup_bless_time_stop():
    # Shimmer, a clock ticking twice, then everything sinking to a halt.
    ticks = mix((tone(note("E6"), 0.03, "square", 0.3, decay=0.01), 0.1, 0.5),
                (tone(note("B5"), 0.03, "square", 0.3, decay=0.01), 0.3, 0.5))
    halt = env(osc(sweep(800, 120, 0.5), 0.55, "tri"), attack=0.01, decay=0.3)
    return normalize(mix((_blessing_shimmer(98), 0), (ticks, 0), (halt, 0.35, 0.4)), 0.8)


def pickup_bless_blink():
    # Shimmer and two quick "bloops" jumping up.
    bloop = lambda f0, f1: env(osc(sweep(f0, f1, 0.08), 0.1, "sine"), attack=0.002, decay=0.06)
    return normalize(mix((_blessing_shimmer(99), 0), (bloop(500, 1500), 0.12, 0.6), (bloop(800, 2400), 0.24, 0.6)), 0.8)


def pickup_bless_force_field():
    # Shimmer over a field humming up to full power.
    hum = env(mix((osc(sweep(80, 160, 0.5), 0.55, "saw"), 0, 0.5), (osc(sweep(120, 240, 0.5), 0.55, "square"), 0, 0.2)),
              attack=0.2, decay=0.3)
    return normalize(mix((_blessing_shimmer(124), 0), (lowpass(hum, 1500), 0.05, 0.45)), 0.8)


def force_field_repel():
    # A springy electric "boing" flinging something away.
    boing = env(osc(sweep(900, 250, 0.2), 0.25, "sine"), attack=0.002, decay=0.12)
    zap = shape(bandpass(noise(0.12, 125), 2000, 6000), lambda t: math.exp(-t / 0.03))
    return normalize(mix((boing, 0, 0.7), (zap, 0, 0.4)), 0.8)


def pickup_bless_magnet():
    # Shimmer over a humming pull that swells.
    hum = env(osc(sweep(110, 220, 0.5), 0.55, "saw"), attack=0.15, decay=0.3)
    return normalize(mix((_blessing_shimmer(100), 0), (lowpass(hum, 900), 0.05, 0.5)), 0.8)


def pickup_bless_sapper():
    # Shimmer, a snip and the hiss of a fuse going out.
    snip = shape(highpass(noise(0.04, 101), 3000), lambda t: math.exp(-t / 0.01))
    hiss = shape(highpass(noise(0.35, 102), 2500), lambda t: math.exp(-t / 0.1))
    return normalize(mix((_blessing_shimmer(101), 0), (snip, 0.15, 0.8), (hiss, 0.18, 0.4)), 0.8)


# --- Blessings at work: footsteps and hums while one lasts ------------------------

def juggernaut_step():
    # A heavy, low thud with a rumble of grit: the ground shakes.
    thud = env(osc(sweep(110, 40, 0.2), 0.3, "sine"), attack=0.002, decay=0.14)
    rumble = shape(lowpass(noise(0.3, 111), 400), lambda t: math.exp(-t / 0.1))
    return normalize(mix((thud, 0, 1.0), (rumble, 0, 0.6)), 0.75)


def fire_step():
    # A soft "whumph" of flame catching underfoot.
    whumph = shape(bandpass(noise(0.25, 112), 300, 1800), lambda t: math.sin(math.pi * min(t / 0.25, 1)) ** 2)
    crackle = shape(highpass(noise(0.2, 113), 3000), lambda t: (math.sin(t * 160) > 0.7) * math.exp(-t / 0.08))
    return normalize(mix((whumph, 0, 0.8), (crackle, 0.03, 0.3)), 0.5)


def chomp_step():
    # A quick little "wakka" as the jaws snap.
    return normalize(lowpass(env(osc(sweep(350, 650, 0.06), 0.08, "square", 0.3), attack=0.002, decay=0.04), 3000), 0.4)


def time_stop_tick():
    # A clock's tick, a little hollow.
    tick = tone(note("E6"), 0.03, "square", 0.3, decay=0.008)
    body = env(osc(note("E4"), 0.06, "sine"), attack=0.001, decay=0.02)
    return normalize(mix((tick, 0, 0.6), (body, 0, 0.4)), 0.4)


def magnet_hum():
    # An electric hum that swells and fades.
    dur = 1.0
    hum = mix((osc(100, dur, "saw"), 0, 0.5), (osc(200.5, dur, "sine"), 0, 0.4))
    return normalize(shape(lowpass(hum, 700), lambda t: math.sin(math.pi * t / dur)), 0.35)


def lucky_chime():
    # A tiny two-note twinkle.
    return normalize(blip_seq(["E7", "B7"], 0.07, dur=0.25, wave_type="sine", decay=0.1), 0.35)


def ghost_moan():
    # A hollow, wavering "oooOOooo".
    dur = 1.1
    moan = osc(lambda t: note("D4") * (1.0 + 0.06 * math.sin(math.pi * t / dur)), dur, "sine", vibrato=0.03, vib_rate=4.0)
    return normalize(shape(lowpass(moan, 1500), lambda t: math.sin(math.pi * t / dur) ** 1.5), 0.4)


def drill_whirr():
    # A drill spinning up and down.
    dur = 0.6
    whirr = osc(sweep(250, 420, dur * 0.5), dur, "square", 0.3)
    return normalize(shape(lowpass(whirr, 2200), lambda t: math.sin(math.pi * t / dur)), 0.3)


def pickup_bless_superbomb():
    # Shimmer over a charging whine that crackles at the top.
    charge = env(osc(sweep(200, 1600, 0.45), 0.5, "saw"), attack=0.05, decay=0.3)
    zap = shape(highpass(noise(0.15, 121), 3000), lambda t: (math.sin(t * 400) > 0.5) * math.exp(-t / 0.05))
    return normalize(mix((_blessing_shimmer(120), 0), (lowpass(charge, 3000), 0.05, 0.35), (zap, 0.45, 0.5)), 0.8)


def superbomb_blast():
    # A deep, crushing boom with stone cracking apart under it.
    boom = env(osc(sweep(90, 28, 0.8), 1.0, "sine"), attack=0.005, decay=0.45)
    rubble = shape(lowpass(noise(1.0, 122), 1500), lambda t: math.exp(-t / 0.3))
    crack = shape(bandpass(noise(0.3, 123), 1500, 6000), lambda t: math.exp(-t / 0.06))
    return normalize(mix((boom, 0, 1.0), (rubble, 0, 0.6), (crack, 0.02, 0.5)), 0.85)


def blessing_end():
    # The shimmer falling away: a soft descending chime.
    down = blip_seq(["C6", "G5", "E5", "C5"], 0.06, dur=0.3, wave_type="sine", decay=0.15)
    return normalize(down, 0.55)


def chomp():
    # A quick bite: a snap with a crunchy edge.
    snap = env(osc(sweep(600, 150, 0.08), 0.1, "square", 0.4), attack=0.001, decay=0.06)
    crunch = shape(bandpass(noise(0.1, 103), 800, 4000), lambda t: math.exp(-t / 0.03))
    return normalize(mix((lowpass(snap, 4000), 0, 0.8), (crunch, 0.01, 0.6)), 0.8)


def bomb_defuse():
    # The fuse fizzling out with a sad little drop.
    hiss = shape(highpass(noise(0.4, 104), 2000), lambda t: math.exp(-t / 0.12))
    drop = env(osc(sweep(700, 250, 0.25), 0.3, "tri"), attack=0.01, decay=0.15)
    return normalize(mix((hiss, 0, 0.6), (drop, 0.08, 0.5)), 0.7)


# --- Players -----------------------------------------------------------------

def player_death():
    # A falling "wah" with a wobble, after a hit.
    dur = 0.7
    wah = osc(sweep(700, 110, dur), dur, "saw", vibrato=0.05, vib_rate=11)
    wah = lowpass(wah, lambda t: 3500 * math.exp(-t / 0.4) + 300)
    wah = shape(wah, lambda t: min(t / 0.01, 1) * (1 - t / dur) ** 1.2)
    hit = env(lowpass(noise(0.1, 91), 2500), attack=0.001, decay=0.025)
    return normalize(soft_clip(mix((hit, 0, 0.8), (wah, 0.02, 0.7)), 1.4), 0.85)


def player_dust():
    """A burnt body crumbling to dust and blowing away: a soft, fine
    crumble, then a gust of wind that carries it off."""
    rng = random.Random(95)
    parts = []
    for _ in range(40):  # fine grains, thinning out
        start = rng.uniform(0, 0.55) ** 1.3
        grain = env(bandpass(noise(0.03, rng.randrange(10000)), 2000, 7000), attack=0.0005,
                    decay=rng.uniform(0.003, 0.01))
        parts.append((grain, start, rng.uniform(0.15, 0.45) * (1 - start)))
    dur = 1.1
    gust = shape(noise(dur, 96), lambda t: math.sin(math.pi * min(t / dur, 1.0)) ** 1.5)
    gust = lowpass(highpass(gust, sweep(300, 900, dur)), sweep(2500, 900, dur))
    settle = env(lowpass(noise(0.2, 97), 900), attack=0.002, decay=0.05)
    return normalize(mix((settle, 0, 0.5), (gust, 0.05, 0.8), *parts), 0.6)


def player_ghost():
    """A ghost floating up: an airy, wobbling "wooo" that rises and fades."""
    dur = 1.5
    woo = osc(lambda t: 420 * 2 ** (0.9 * t / dur) * (1 + 0.035 * math.sin(2 * math.pi * 5.5 * t)), dur, "sine")
    octave = osc(lambda t: 840 * 2 ** (0.9 * t / dur) * (1 + 0.035 * math.sin(2 * math.pi * 5.5 * t + 1)), dur, "tri")
    air = bandpass(noise(dur, 98), 1200, 4000)
    swell = lambda t: math.sin(math.pi * min(t / dur, 1.0)) ** 1.2
    return normalize(mix((shape(woo, swell), 0, 0.7), (shape(octave, swell), 0, 0.15),
                         (shape(air, lambda t: 0.12 * swell(t)), 0)), 0.55)


def player_shatter():
    """Cracking, then the pieces breaking apart and clattering away."""
    rng = random.Random(99)
    crack = env(highpass(noise(0.06, 100), 2500), attack=0.0005, decay=0.01)
    snap = env(osc(sweep(1800, 600, 0.04), 0.06, "square", 0.3), attack=0.0005, decay=0.015)
    parts = [(crack, 0.0, 0.8), (snap, 0.0, 0.4), (crack, 0.11, 1.0)]
    for _ in range(12):  # pieces clattering, ceramic-like
        f = rng.uniform(1500, 4200)
        clink = mix((tone(f, 0.12, "sine", decay=0.03), 0), (tone(f * 1.51, 0.08, "sine", decay=0.02), 0, 0.5))
        parts.append((clink, 0.12 + rng.uniform(0, 0.5) ** 1.4, rng.uniform(0.15, 0.4)))
    burst = env(bandpass(noise(0.25, 101), 500, 5000), attack=0.001, decay=0.06)
    return normalize(mix((burst, 0.11, 0.6), *parts), 0.75)


def player_melt():
    """A sizzle and slow, sinking bubbles - gloop."""
    rng = random.Random(102)
    dur = 1.6
    sizzle = shape(highpass(noise(dur, 103), 3500), lambda t: 0.35 * math.exp(-t / 0.5))
    parts = [(sizzle, 0)]
    t0 = 0.05
    for i in range(7):  # bubbles, getting lower and further apart
        f0 = 700 * (0.85 ** i) * rng.uniform(0.9, 1.1)
        bubble = env(osc(sweep(f0, f0 * 1.8, 0.05), 0.07, "sine"), attack=0.003, decay=0.025)
        parts.append((bubble, t0, 0.5))
        t0 += 0.1 + i * 0.03
    sink = env(osc(sweep(300, 90, 0.6), 0.7, "tri"), attack=0.02, decay=0.25)
    return normalize(mix((lowpass(sink, 1200), 0.1, 0.4), *parts), 0.6)


def player_blast_off():
    """Launched into the sky: a rising whoosh, then a twinkle far away."""
    dur = 1.0
    whoosh = shape(noise(dur, 104), lambda t: min(t / 0.03, 1.0) * (1 - t / dur) ** 1.5)
    whoosh = lowpass(highpass(whoosh, sweep(300, 1500, dur)), sweep(2000, 7000, dur))
    rise = env(osc(sweep(200, 1600, dur), dur, "saw"), attack=0.01, decay=0.4)
    twinkle = mix((tone(note("E7"), 0.35, "sine", decay=0.1), 0),
                  (tone(note("B7"), 0.3, "sine", decay=0.08), 0.05, 0.6))
    return normalize(mix((whoosh, 0, 0.8), (lowpass(rise, 3000), 0, 0.2), (twinkle, 1.0, 0.45)), 0.65)


def player_launch():
    """Knocked off the screen: a "bonk", then a "waaah" that drops in pitch
    and fades as it flies away (like a Doppler shift)."""
    bonk = mix((env(osc(sweep(500, 140, 0.08), 0.15, "sine"), attack=0.001, decay=0.04), 0),
               (env(bandpass(noise(0.05, 105), 800, 4000), attack=0.0005, decay=0.012), 0, 0.7))
    dur = 1.4
    pitch = lambda t: 520 * 2 ** (-1.3 * t / dur) * (1 + 0.04 * math.sin(2 * math.pi * 9 * t))
    away = lambda t: min(t / 0.03, 1.0) * (1 - t / dur) ** 2
    waah = shape(lowpass(osc(pitch, dur, "saw"), lambda t: 3500 - 2800 * t / dur), away)
    whoosh = shape(lowpass(highpass(noise(dur, 106), 600), 3000), lambda t: 0.4 * away(t))
    return normalize(mix((bonk, 0, 0.9), (waah, 0.04, 0.5), (whoosh, 0.02)), 0.7)


def gore_burst():
    """A wet, squelchy burst, then splats landing all around."""
    rng = random.Random(110)
    thump = env(osc(sweep(160, 45, 0.12), 0.25, "sine"), attack=0.001, decay=0.07)
    squelch = lowpass(noise(0.4, 111), lambda t: 300 + 2500 * math.exp(-t / 0.05))
    squelch = shape(squelch, lambda t: min(t / 0.003, 1.0) * math.exp(-t / 0.09))
    gloop = env(osc(sweep(420, 140, 0.1), 0.14, "sine", vibrato=0.08, vib_rate=40), attack=0.002, decay=0.04)
    parts = [(thump, 0, 1.0), (squelch, 0, 0.9), (gloop, 0.01, 0.5)]
    for _ in range(9):  # splats landing
        start = 0.12 + rng.uniform(0, 0.45) ** 1.2
        splat = lowpass(noise(0.08, rng.randrange(9999)), lambda t: 200 + 1800 * math.exp(-t / 0.015))
        splat = shape(splat, lambda t: min(t / 0.002, 1.0) * math.exp(-t / 0.025))
        parts.append((splat, start, rng.uniform(0.25, 0.6) * (1 - start)))
    return normalize(soft_clip(mix(*parts), 1.6), 0.85)


def gore_family():
    """Family-friendly burst: a "pop", a rising sparkly arpeggio and glitter."""
    rng = random.Random(112)
    pop = env(osc(sweep(300, 900, 0.05), 0.08, "sine"), attack=0.001, decay=0.025)
    arp = blip_seq(["C6", "E6", "G6", "C7", "E7"], 0.05, wave_type="tri", decay=0.1)
    parts = [(pop, 0, 0.8), (arp, 0.04, 0.5)]
    for _ in range(14):  # glitter: tiny high pings
        f = midi_freq(rng.choice([96, 100, 103, 108]))
        parts.append((tone(f, 0.08, "sine", decay=0.02), 0.08 + rng.uniform(0, 0.6), rng.uniform(0.1, 0.25)))
    return normalize(mix(*parts), 0.6)


def player_fall():
    """Matches FallEffect: 0.1 s slide, 0.35 s teetering on the edge (flailing
    about 6 times a second), then a 0.75 s plunge that speeds up and fades
    into the dark."""
    teeter_start, fall_start, end = 0.1, 0.45, 1.2

    # Teetering: a strained, trembling squeal that wobbles with the flailing,
    # with feet scrabbling at the edge.
    teeter_dur = fall_start - 0.02
    squeal = osc(lambda t: 950 * (1 + 0.15 * t) * (1 + 0.07 * math.sin(2 * math.pi * 15 * t)),
                 teeter_dur, "saw")
    squeal = bandpass(squeal, 700, 3500)
    squeal = shape(squeal, lambda t: min(t / 0.03, 1.0) * (0.55 + 0.45 * math.sin(2 * math.pi * 6.4 * t)))
    scrabble = []
    for i in range(5):
        scuff = env(bandpass(noise(0.05, 920 + i), 1200, 5000), attack=0.001, decay=0.012)
        scrabble.append((scuff, teeter_start + i * 0.075, 0.5))

    # The plunge: whistle and a panicked "aaah", both dropping faster and
    # faster (like the animation) with a wild, widening vibrato.
    fall_dur = end - fall_start
    def drop(f0, f1):
        return lambda t: f0 * (f1 / f0) ** ((t / fall_dur) ** 2)
    def wild(base):
        return lambda t: base(t) * (1 + (0.03 + 0.06 * t / fall_dur) * math.sin(2 * math.pi * 13 * t))
    whistle = osc(wild(drop(1500, 180)), fall_dur, "sine")
    scream = osc(wild(drop(620, 110)), fall_dur, "saw")
    scream = bandpass(scream, 500, 2200)
    # Fading away down the hole: quieter and duller towards the end.
    away = lambda t: min(t / 0.01, 1.0) * (1 - t / fall_dur) ** 1.3
    whistle = shape(lowpass(whistle, lambda t: 6000 - 4800 * t / fall_dur), away)
    scream = shape(lowpass(scream, lambda t: 3500 - 2700 * t / fall_dur), away)
    # A gasp right as they tip over.
    gasp = shape(bandpass(noise(0.12, 930), 900, 4000), lambda t: math.sin(math.pi * t / 0.12))

    return normalize(soft_clip(mix(
        (squeal, 0.02, 0.35), *scrabble,
        (gasp, fall_start - 0.06, 0.5),
        (whistle, fall_start, 0.6), (scream, fall_start, 0.55),
    ), 1.3), 0.85)


# --- Round results -----------------------------------------------------------

def _chord(notes, dur, wave_type="square", duty=0.25, decay=0.4, vol=0.25):
    return mix(*[(tone(note(n), dur, wave_type, duty, decay), 0, vol) for n in notes])


def round_win():
    melody = blip_seq(["C5", "E5", "G5", "C6"], 0.11, wave_type="square", duty=0.25, decay=0.12)
    bass = blip_seq(["C3", None, "G3", None], 0.11, wave_type="tri", decay=0.15)
    final = _chord(["C5", "E5", "G5", "C6"], 0.9, decay=0.35)
    return normalize(mix((melody, 0, 0.5), (bass, 0, 0.6), (final, 0.44), (tone(note("C3"), 0.9, "tri", decay=0.4), 0.44, 0.6)), 0.85)


def round_draw():
    # Two even notes and an unresolved (suspended) chord: nobody won.
    melody = blip_seq(["G4", "G4", None, "D5"], 0.13, wave_type="square", duty=0.25, decay=0.1)
    final = _chord(["G4", "C5", "D5"], 0.9, decay=0.35)
    return normalize(mix((melody, 0, 0.5), (final, 0.4), (tone(note("G2"), 0.9, "tri", decay=0.4), 0.4, 0.6)), 0.8)


def match_win():
    # A fanfare: triplet pickup, a climb, and a big held chord.
    step = 0.1
    mel = ["G4", "G4", "G4", "C5", None, "G4", "C5", "E5", "G5", None, "E5", "G5"]
    melody = blip_seq(mel, step, wave_type="square", duty=0.25, decay=0.14)
    bass = blip_seq(["C3", None, None, "C3", None, "G2", "C3", None, "E3", None, "G3", None], step, wave_type="tri", decay=0.2)
    drums = mix(*[(env(lowpass(noise(0.08, i), 1500), attack=0.001, decay=0.03), i * step * 2, 0.4) for i in range(6)])
    final = _chord(["C5", "E5", "G5", "C6", "E6"], 1.6, decay=0.6, vol=0.22)
    shimmer = osc(note("C6"), 1.6, "sine", vibrato=0.008)
    shimmer = shape(shimmer, lambda t: 0.25 * math.exp(-t / 0.7))
    roll = shape(lowpass(noise(0.4, 99), 2500), lambda t: 0.3 * (t / 0.4))
    end = len(mel) * step
    return normalize(mix((melody, 0, 0.5), (bass, 0, 0.6), (drums, 0), (roll, end - 0.4),
                         (final, end), (shimmer, end), (tone(note("C3"), 1.6, "tri", decay=0.6), end, 0.6)), 0.9)


# --- Menus and pause ---------------------------------------------------------

def ui_move():
    return normalize(env(osc(1400, 0.035, "square", 0.25), attack=0.001, decay=0.01), 0.25)


def ui_confirm():
    return normalize(blip_seq([note("E5") * 1.0, note("B5")], 0.05, wave_type="square", duty=0.25, decay=0.04), 0.4)


def ui_back():
    return normalize(blip_seq([note("B5"), note("E5")], 0.05, wave_type="square", duty=0.25, decay=0.04), 0.35)


def ui_toggle():
    click = env(osc(sweep(1800, 900, 0.02), 0.04, "square", 0.5), attack=0.0005, decay=0.008)
    return normalize(click, 0.35)


def ui_slider():
    return normalize(env(osc(2200, 0.02, "sine"), attack=0.0005, decay=0.006), 0.3)


def ui_error():
    buzz = mix((tone(note("E3"), 0.09, "square", 0.5, decay=0.06), 0),
               (tone(note("E3"), 0.14, "square", 0.5, decay=0.08), 0.12))
    return normalize(lowpass(buzz, 2000), 0.45)


def ui_join():
    return normalize(blip_seq(["C5", "E5", "G5"], 0.05, wave_type="square", duty=0.25, decay=0.05), 0.45)


def ui_leave():
    return normalize(blip_seq(["G5", "E5", "C5"], 0.05, wave_type="square", duty=0.25, decay=0.05), 0.4)


def pause_open():
    return normalize(mix((blip_seq(["E5", "C5"], 0.07, wave_type="tri", decay=0.08), 0),
                         (lowpass(noise(0.15, 5), sweep(4000, 500, 0.15)), 0, 0.08)), 0.45)


def pause_close():
    return normalize(blip_seq(["C5", "E5"], 0.07, wave_type="tri", decay=0.08), 0.45)


def editor_paint():
    return normalize(env(osc(sweep(900, 500, 0.02), 0.04, "sine"), attack=0.0005, decay=0.01), 0.3)


# name -> function, or (function, [seeds]) for variations.
SFX = {
    "countdown_tick": countdown_tick,
    "countdown_go": countdown_go,
    "bomb_place": (bomb_place, [1, 2, 3]),
    "bomb_kick": bomb_kick,
    "bomb_stop": bomb_stop,
    "bomb_throw": bomb_throw,
    "bomb_deflect": bomb_deflect,
    "bomb_bounce": bomb_bounce,
    "bomb_land": bomb_land,
    "bomb_fall": bomb_fall,
    "explosion": (explosion, [101, 202, 303]),
    "explosion_chain": (explosion_chain, [404, 505]),
    "block_break": (block_break, [11, 12, 13]),
    "sudden_death": sudden_death,
    "sky_target": sky_target,
    "sky_whistle": sky_whistle,
    "missile_whoosh": missile_whoosh,
    "void_hop": void_hop,
    "void_crumble": void_crumble,
    "teleport": teleport,
    "bomb_launch": bomb_launch,
    "pickup_item_mega_bomb": pickup_item_mega_bomb,
    "pickup_item_laser": pickup_item_laser,
    "pickup_item_orbital": pickup_item_orbital,
    "pickup_item_panic": pickup_item_panic,
    "pickup_item_teleport": pickup_item_teleport,
    "pickup_item_remote_bomb": pickup_item_remote_bomb,
    "pickup_item_mine": pickup_item_mine,
    "pickup_item_swap": pickup_item_swap,
    "pickup_item_shockwave": pickup_item_shockwave,
    "pickup_item_curse_grenade": pickup_item_curse_grenade,
    "pickup_item_decoy": pickup_item_decoy,
    "pickup_item_portal": pickup_item_portal,
    "pickup_item_smoke": pickup_item_smoke,
    "pickup_item_void_bomb": pickup_item_void_bomb,
    "big_explosion": big_explosion,
    "mega_explosion": mega_explosion,
    "void_bomb": void_bomb,
    "panic_alarm": panic_alarm,
    "remote_beep": remote_beep,
    "mine_click": mine_click,
    "item_aim": item_aim,
    "mine_place": mine_place,
    "decoy_poof": decoy_poof,
    "smoke_bomb": smoke_bomb,
    "shockwave": shockwave,
    "swap_ray": swap_ray,
    "orbital_lock": orbital_lock,
    "portal_place": portal_place,
    "snail_appear": snail_appear,
    "snail_eat": snail_eat,
    "tag_switch": tag_switch,
    "tag_end": tag_end,
    "laser_charge": laser_charge,
    "laser_fire": laser_fire,
    "gas_ignite": gas_ignite,
    "storm_charge": storm_charge,
    "bridge_creak": bridge_creak,
    "spawner_hatch": spawner_hatch,
    "spawner_arm": spawner_arm,
    "bridge_phase_out": bridge_phase_out,
    "bridge_phase_in": bridge_phase_in,
    "vent_puff": vent_puff,
    "vent_place": vent_place,
    "button_press": button_press,
    "gate_open": gate_open,
    "gate_shut": gate_shut,
    "storm_strike": storm_strike,
    "powerup_burn": powerup_burn,
    "pickup_extra_bomb": pickup_extra_bomb,
    "pickup_fire_range": pickup_fire_range,
    "pickup_speed": pickup_speed,
    "pickup_kick": pickup_kick,
    "pickup_throw": pickup_throw,
    "pickup_radar": pickup_radar,
    "pickup_pierce": pickup_pierce,
    "pickup_superbomb": pickup_superbomb,
    "pickup_max_fire": pickup_max_fire,
    "pickup_life": pickup_life,
    "player_respawn": player_respawn,
    "launch_pad": launch_pad,
    "player_flung": player_flung,
    "player_land": player_land,
    "airdrop_incoming": airdrop_incoming,
    "airdrop_land": airdrop_land,
    "pickup_item_supply_drop": pickup_item_supply_drop,
    "supply_flare": supply_flare,
    "pickup_item_gas_vent": pickup_item_gas_vent,
    "pickup_clone": pickup_clone,
    "clone_pop": clone_pop,
    "pickup_curse_speed": pickup_curse_speed,
    "pickup_curse_invert": pickup_curse_invert,
    "pickup_curse_bombs": pickup_curse_bombs,
    "pickup_curse_blind": pickup_curse_blind,
    "pickup_curse_emp": pickup_curse_emp,
    "pickup_curse_sluggish": pickup_curse_sluggish,
    "pickup_curse_slippery": pickup_curse_slippery,
    "pickup_curse_autorun": pickup_curse_autorun,
    "pickup_curse_slow_reload": pickup_curse_slow_reload,
    "pickup_curse_leaky": pickup_curse_leaky,
    "pickup_curse_paranoia": pickup_curse_paranoia,
    "curse_leak": curse_leak,
    "curse_end": curse_end,
    "pickup_bless_chomp": pickup_bless_chomp,
    "pickup_bless_ghost": pickup_bless_ghost,
    "pickup_bless_max_fire": pickup_bless_max_fire,
    "pickup_bless_frenzy": pickup_bless_frenzy,
    "pickup_bless_pierce": pickup_bless_pierce,
    "pickup_bless_lucky": pickup_bless_lucky,
    "pickup_bless_juggernaut": pickup_bless_juggernaut,
    "pickup_bless_time_stop": pickup_bless_time_stop,
    "pickup_bless_blink": pickup_bless_blink,
    "pickup_bless_magnet": pickup_bless_magnet,
    "pickup_bless_sapper": pickup_bless_sapper,
    "pickup_bless_force_field": pickup_bless_force_field,
    "force_field_repel": force_field_repel,
    "blessing_end": blessing_end,
    "pickup_bless_superbomb": pickup_bless_superbomb,
    "superbomb_blast": superbomb_blast,
    "juggernaut_step": juggernaut_step,
    "fire_step": fire_step,
    "chomp_step": chomp_step,
    "time_stop_tick": time_stop_tick,
    "magnet_hum": magnet_hum,
    "lucky_chime": lucky_chime,
    "ghost_moan": ghost_moan,
    "drill_whirr": drill_whirr,
    "chomp": chomp,
    "bomb_defuse": bomb_defuse,
    "player_death": player_death,
    "player_fall": player_fall,
    "player_dust": player_dust,
    "player_ghost": player_ghost,
    "player_shatter": player_shatter,
    "player_melt": player_melt,
    "player_blast_off": player_blast_off,
    "player_launch": player_launch,
    "gore_burst": gore_burst,
    "gore_family": gore_family,
    "round_win": round_win,
    "round_draw": round_draw,
    "match_win": match_win,
    "ui_move": ui_move,
    "ui_confirm": ui_confirm,
    "ui_back": ui_back,
    "ui_toggle": ui_toggle,
    "ui_slider": ui_slider,
    "ui_error": ui_error,
    "ui_join": ui_join,
    "ui_leave": ui_leave,
    "pause_open": pause_open,
    "pause_close": pause_close,
    "editor_paint": editor_paint,
}


# =============================================================================
# MUSIC
# =============================================================================
# A tiny chiptune sequencer: a song is a chord progression plus a few
# instrument patterns on a 16th-note grid. Notes that ring past the end wrap
# around to the start, so the track loops seamlessly.

MUSIC_SR = 32000

CHORDS = {  # root + chord tones as semitones above the root
    "maj": [0, 4, 7], "min": [0, 3, 7],
}


def _parse_chord(name):
    """'Am' -> (57, [0, 3, 7]) with the root in octave 3."""
    root = name[0]
    rest = name[1:]
    if rest.startswith("#") or rest.startswith("b"):
        root += rest[0]
        rest = rest[1:]
    quality = "min" if rest == "m" else "maj"
    midi = round(12 * math.log2(note(root + "3") / 440.0) + 69)
    return midi, CHORDS[quality]


class Song:
    def __init__(self, bpm, bars, sr=MUSIC_SR):
        self.sr = sr
        self.step = 60.0 / bpm / 4  # a 16th note
        self.length = int(round(bars * 16 * self.step * sr))
        self.buf = [0.0] * self.length

    def add(self, sig, step_index, vol=1.0):
        start = int(round(step_index * self.step * self.sr))
        n = self.length
        for i, s in enumerate(sig):
            self.buf[(start + i) % n] += s * vol


def _render(fn, sr):
    """Runs a synth function at the music sample rate."""
    global SR
    saved = SR
    SR = sr
    try:
        return fn()
    finally:
        SR = saved


def _kick():
    return env(osc(sweep(150, 45, 0.09), 0.2, "sine"), attack=0.001, decay=0.06)


def _snare(seed=0):
    return mix((env(bandpass(noise(0.18, seed), 900, 7000), attack=0.001, decay=0.05), 0, 0.8),
               (env(osc(sweep(260, 180, 0.04), 0.08, "tri"), attack=0.001, decay=0.03), 0, 0.5))


def _hat(seed=0, open_=False):
    return env(highpass(noise(0.12 if open_ else 0.04, seed), 7000), attack=0.0005, decay=0.04 if open_ else 0.01)


def _melody(rng, chords, scale_root, scale, rhythm_bank, low, high):
    """A phrase over `chords` (one per bar): returns [(step, midi, length)]."""
    notes = []
    prev = None
    for bar, chord in enumerate(chords):
        root, tones = _parse_chord(chord)
        chord_pcs = {(root + t) % 12 for t in tones}
        rhythm = rng.choice(rhythm_bank)
        for k, (pos, length) in enumerate(rhythm):
            strong = pos % 4 == 0
            candidates = [m for m in range(low, high + 1)
                          if (m - scale_root) % 12 in scale and (not strong or m % 12 in chord_pcs)]
            if prev is None:
                choice = rng.choice([m for m in candidates if m % 12 == root % 12] or candidates)
            else:
                near = sorted(candidates, key=lambda m: abs(m - prev) + rng.random() * 3)
                choice = near[0] if rng.random() < 0.55 else rng.choice(near[:4])
            notes.append((bar * 16 + pos, choice, length))
            prev = choice
    return notes


MAJOR = {0, 2, 4, 5, 7, 9, 11}
MINOR = {0, 2, 3, 5, 7, 8, 10}


def make_song(bpm, progression, scale_root, scale, seed, style):
    """progression: 4 chords, played 4 times (16 bars) as A A' B A."""
    rng = random.Random(seed)
    sr = MUSIC_SR
    song = Song(bpm, 16, sr)
    step = song.step
    bars = progression * 4

    calm = style == "calm"
    rhythms = [
        [(0, 4), (4, 2), (6, 2), (8, 4), (12, 4)],
        [(0, 3), (3, 3), (6, 2), (8, 6), (14, 2)],
        [(0, 2), (2, 2), (4, 4), (10, 2), (12, 4)],
        [(0, 6), (6, 2), (8, 2), (10, 2), (12, 4)],
    ] if not calm else [
        [(0, 6), (6, 2), (8, 8)],
        [(0, 4), (4, 4), (8, 6), (14, 2)],
        [(0, 8), (8, 4), (12, 4)],
    ]
    phrase_a = _melody(rng, progression, scale_root, scale, rhythms, scale_root + 12, scale_root + 26)
    phrase_b = _melody(rng, progression, scale_root, scale, rhythms, scale_root + 14, scale_root + 29)
    melody = []
    for start_bar, phrase in [(0, phrase_a), (4, phrase_a), (8, phrase_b), (12, phrase_a)]:
        for s, m, length in phrase:
            melody.append((start_bar * 16 + s, m, length))
    # A' ends differently: hold the root for the last bar of the second phrase.
    melody = [n for n in melody if not (7 * 16 <= n[0] < 8 * 16)]
    melody.append((7 * 16, scale_root + 12, 14))
    # And the very end leads back to the start.
    melody = [n for n in melody if not (15 * 16 + 8 <= n[0] < 16 * 16)]
    melody.append((15 * 16 + 8, scale_root + 19, 4))
    melody.append((15 * 16 + 12, scale_root + 14, 4))

    cache = {}

    def cached(key, fn):
        if key not in cache:
            cache[key] = _render(fn, sr)
        return cache[key]

    # Lead
    lead_wave, lead_duty, lead_vol = ("tri", 0.5, 0.32) if calm else ("square", 0.25, 0.16)
    for s, m, length in melody:
        dur = length * step
        sig = cached(("lead", m, length), lambda m=m, dur=dur: env(
            osc(midi_freq(m), dur + 0.05, lead_wave, lead_duty, vibrato=0.004, vib_rate=5.5),
            attack=0.006, decay=max(dur * 0.9, 0.12), release=0.03))
        song.add(sig, s, lead_vol)
        if not calm:  # a quiet echo, an 8th later
            song.add(sig, s + 3, lead_vol * 0.3)

    # Bass and arpeggio
    for bar, chord in enumerate(bars):
        root, tones = _parse_chord(chord)
        bass_root = root - 12
        if calm:
            pattern = [(0, bass_root, 6), (6, bass_root + 7, 2), (8, bass_root, 6), (14, bass_root + 12, 2)]
        else:
            pattern = [(i * 2, bass_root + (12 if i % 2 else 0), 2) for i in range(8)]
        for pos, m, length in pattern:
            dur = length * step
            sig = cached(("bass", m, length), lambda m=m, dur=dur: lowpass(env(
                osc(midi_freq(m), dur, "tri" if calm else "square", 0.5), attack=0.003,
                decay=dur * 0.8, release=0.02), 1800))
            song.add(sig, bar * 16 + pos, 0.35 if calm else 0.2)

        arp_notes = [root + 12 + t for t in tones] + [root + 24]
        arp_every = 2 if calm else 1
        for i in range(0, 16, arp_every):
            m = arp_notes[(i // arp_every) % len(arp_notes)]
            sig = cached(("arp", m), lambda m=m: env(
                osc(midi_freq(m), step * 1.2, "square", 0.125), attack=0.002, decay=step * 0.5))
            song.add(sig, bar * 16 + i, 0.05 if calm else 0.06)

        # Drums
        if calm:
            for pos in (0, 8):
                song.add(cached("kick", _kick), bar * 16 + pos, 0.35)
            for pos in range(2, 16, 4):
                song.add(cached(("hat", pos), lambda pos=pos: _hat(pos)), bar * 16 + pos, 0.1)
        else:
            for pos in (0, 6, 8, 10) if bar % 4 == 3 else (0, 8, 10):
                song.add(cached("kick", _kick), bar * 16 + pos, 0.55)
            for pos in (4, 12):
                song.add(cached(("snare", pos), lambda pos=pos: _snare(pos)), bar * 16 + pos, 0.32)
            for pos in range(0, 16, 2):
                song.add(cached(("hat", pos % 4), lambda pos=pos: _hat(pos, open_=pos % 4 == 2)),
                         bar * 16 + pos, 0.07 if pos % 4 == 0 else 0.1)
            if bar % 4 == 3:  # fill into the next phrase
                for pos in (13, 14, 15):
                    song.add(cached(("snare", pos), lambda pos=pos: _snare(pos)), bar * 16 + pos, 0.22)

    return normalize(soft_clip(song.buf, 1.2), 0.8)


MUSIC = {
    "menu": lambda: make_song(100, ["C", "Am", "F", "G"], 60, MAJOR, 7, "calm"),
    "battle_1": lambda: make_song(140, ["Am", "F", "C", "G"], 57, MINOR, 3, "battle"),
    "battle_2": lambda: make_song(152, ["Dm", "Bb", "C", "A"], 62, MINOR, 12, "battle"),
}


def write_ogg(path, sig, rate):
    with tempfile.NamedTemporaryFile(suffix=".wav", delete=False) as tmp:
        tmp_path = tmp.name
    try:
        write_wav(tmp_path, sig, rate)
        subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", tmp_path,
                        "-c:a", "libvorbis", "-q:a", "5", path], check=True)
    finally:
        os.remove(tmp_path)


# =============================================================================

def main():
    only = sys.argv[1] if len(sys.argv) > 1 else ""
    os.makedirs(SFX_DIR, exist_ok=True)
    os.makedirs(MUSIC_DIR, exist_ok=True)

    for name, spec in SFX.items():
        if only not in name:
            continue
        if isinstance(spec, tuple):
            fn, seeds = spec
            for i, seed in enumerate(seeds, 1):
                write_wav(os.path.join(SFX_DIR, "%s_%d.wav" % (name, i)), fn(seed))
        else:
            write_wav(os.path.join(SFX_DIR, name + ".wav"), spec())
        print("sfx   ", name)

    for name, fn in MUSIC.items():
        if only not in name:
            continue
        write_ogg(os.path.join(MUSIC_DIR, name + ".ogg"), fn(), MUSIC_SR)
        print("music ", name)


if __name__ == "__main__":
    main()
