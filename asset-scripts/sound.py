"""Deterministic synthesis of PCM effects and phase-continuous loops."""
import math
import wave

import numpy as np


RATE = 44100
TAU = math.tau
FADE = round(.005*RATE)
TARGET = round(32767*10**(-3/20))
LOOPS = {"buzz_loop": 2, "flutter_loop": 1}


def times(seconds):
    return np.arange(round(RATE*seconds), dtype=np.float64)/RATE


def sweep(t, f0, f1, vibrato=0, speed=35):
    duration = len(t)/RATE
    phase = TAU*(f0*t+(f1-f0)*t*t/(2*duration))
    return np.sin(phase + vibrato*np.sin(TAU*speed*t))


def burst(signal, attack=.012, decay=.052):
    t = times(len(signal)/RATE)
    return signal*(1-np.exp(-t/attack))*np.exp(-t/decay)


def noise(t, lo, hi, rng):
    white = rng.normal(0, 1, len(t))
    spectrum = np.fft.rfft(white)
    f = np.fft.rfftfreq(len(t), 1/RATE)
    mask = (1-np.exp(-(f/lo)**4))*np.exp(-(f/hi)**4)
    filtered = np.fft.irfft(spectrum*mask, n=len(t))
    return filtered/np.sqrt(np.mean(filtered**2))


def calls(kind, index):
    if kind == "squeak":
        contours = [[(4010, 7200), (6650, 3820)], [(5440, 7560), (7420, 4700), (4760, 3460)],
                    [(4300, 6310), (6180, 7680), (6870, 3870)]][index]
        spacing, width = .079, .086
    else:
        contours = [[(2830, 5170), (5050, 3690), (3380, 4910), (4710, 2950)],
                    [(3920, 5680), (5340, 3190), (2900, 4680), (4670, 3500), (3890, 5880)],
                    [(3050, 4960), (5010, 5820), (5210, 3140), (4330, 3010)]][index]
        spacing, width = .085, .106
    signal = np.zeros(round((spacing*(len(contours)-1)+width+.018)*RATE))
    for part, (start, end) in enumerate(contours):
        t = times(width)
        trill = sweep(t, start, end, 1.45 if kind == "chirp" else .82, 36+part*9)
        partial = sweep(t, start*1.27, end*1.22, .62, 57)
        note = burst(trill+.22*partial if kind == "chirp" else trill+.075*partial,
                     .008, .034)*np.sin(math.pi*t/(len(t)/RATE))**.75
        offset = round(part*spacing*RATE)
        signal[offset:offset+len(t)] += note*(1-part*.10)
    return signal


def loop(kind, rng):
    t = times(LOOPS[kind])
    if kind == "buzz_loop":
        fm = 3*np.sin(TAU*13*t)+.42*np.sin(TAU*3.5*t)
        body = np.sin(TAU*175*t+fm)+.43*np.sin(TAU*350*t+fm*1.65)
        wings = .11*noise(t, 580, 5900, rng) + .17*np.sin(TAU*701*t+2*fm)
        signal = (body*.62+wings)*(.77-.15*np.cos(TAU*7*t)+.07*np.sin(TAU*16*t))
    else:
        energy = (.5-.5*np.cos(TAU*4*t+.66))**3
        downstroke = (.5-.5*np.cos(TAU*4*t+2.1))**9
        signal = noise(t, 770, 5900, rng)*energy*.45
        signal += noise(t, 130, 920, rng)*downstroke*.43
        signal = np.tanh(signal*1.65)
    # A shared raised-cosine shoulder makes the wrap sample and slope match.
    return signal


def one_shot(kind, index, rng):
    if kind == "splash":
        t = times(.48+index*.06)
        signal = burst(noise(t, 460, 8300, rng), .003, .102)*.65
        for start, f in [(0, 710), (.024, 490), (.061, 940), (.095, 520), (.125, 310)]:
            offset = round((start+index*.003)*RATE)
            bubble = times(.09)
            signal[offset:offset+len(bubble)] += .25*burst(sweep(bubble, f, f*1.65), .007, .021)
        return signal
    if kind == "bell":
        t = times(.67)
        f = 1780+index*240
        modes = [(1, .63, .14), (1.51, .30, .092), (2.15, .22, .061), (2.84, .14, .032)]
        return sum(g*burst(np.sin(TAU*f*r*t)*(.91+.09*np.cos(TAU*13*t)), .0027, d)
                   for r, g, d in modes)
    if kind == "rustle":
        t = times(.31+index*.09)
        signal = burst(noise(t, 860, 7200, rng), .014, .13)
        return np.tanh(signal*(.49+.51*np.sin(TAU*(21+index*6)*t)**2)*2)
    if kind == "bounce":
        t = times(.245)
        f = 120+index*31
        return (burst(sweep(t, f, 65), .0025, .039)
                + .19*burst(noise(t, 130, 680, rng), .002, .023))
    if kind == "catch":
        t = times(.62)
        signal = np.zeros_like(t)
        for start, f in [(0, 659.25), (.089, 880), (.171, 1108.73), (.242, 1318.51)]:
            offset = round(start*RATE)
            local = t[:len(t)-offset]
            tone = np.sin(TAU*f*local)+.28*np.sin(TAU*f*2.01*local)
            signal[offset:] += burst(tone, .009, .088)
        return signal
    t = times(.094)
    return burst(sweep(t, 1580, 520)+.21*noise(t, 850, 4300, rng), .0016, .017)


def write_sound(path):
    name = path.stem
    kind, _, variant = name.partition("_")
    index = int(variant) if variant.isdecimal() else 0
    rng = np.random.default_rng(sum((i+1)*ord(c) for i, c in enumerate(name)))
    if name in LOOPS:
        signal = loop(name, rng)
    elif kind in ("squeak", "chirp"):
        signal = calls(kind, index)
    else:
        signal = one_shot(kind, index, rng)
    if name in LOOPS:
        # Blend cyclic neighbors with 5 ms of wrap context while preserving length.
        weights = .5-.5*np.cos(np.linspace(0, np.pi, FADE))
        wrap = signal.copy()
        wrap[:FADE] = .5*(signal[:FADE]+signal[-FADE:][::-1])
        wrap[-FADE:] = wrap[:FADE][::-1]
        signal[:FADE] = weights*signal[:FADE]+(1-weights)*wrap[:FADE]
        signal[-FADE:] = weights[::-1]*signal[-FADE:]+(1-weights[::-1])*wrap[-FADE:]
    else:
        fade = .5-.5*np.cos(np.linspace(0, np.pi, FADE))
        signal[:FADE] *= fade
        signal[-FADE:] *= fade[::-1]
    pcm = np.rint(signal/np.max(np.abs(signal))*TARGET).astype("<i2")
    with wave.open(str(path), "wb") as stream:
        stream.setparams((1, 2, RATE, 0, "NONE", "not compressed"))
        stream.writeframes(pcm.tobytes())
