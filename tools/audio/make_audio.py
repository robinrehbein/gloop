#!/usr/bin/env python3
"""Erzeugt alle Klaenge und Musikschleifen von Gloop (eigene Kompositionen).

    python3 tools/audio/make_audio.py            alles
    python3 tools/audio/make_audio.py eat space  nur Namen, die so beginnen

Melodien und Effekte liegen im Tonvorrat D E Fis A H, Akkorde ergaenzen nur das G. So passen Effekte zu jeder Musik und Phasen
lassen sich ueberblenden. Danach: godot --headless --path . --import
"""
import math
import multiprocessing
import os
import sys

from dsp import (add, add_wrap, bass, chirp, damped, drop, drum, glass, hz, kalimba, level, marimba,
                 noise, one_pole, pad, pluck, reverb, rng_for, shape, voice, write_wav, zeros)

ROOT = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "assets", "audio"))
SFX_SR = 32000
MUSIC_SR = 22050
SR = SFX_SR
PENTA = (0, 2, 4, 7, 9)  # D E Fis A H


def step(i, base=62):
    """Stufe im gemeinsamen Tonvorrat, 0 = D4."""
    return base + 12 * (i // 5) + PENTA[i % 5]


# Leitmotiv "Tropfen": faellt, federt, bleibt. (Schlag, Stufe, Laenge)
MOTIF_4 = [(0, 3, 1.5), (1.5, 5, 0.5), (2, 4, 1), (3, 2, 1), (4, 1, 0.5), (4.5, 2, 0.5), (5, 3, 3)]
MOTIF_3 = [(0, 3, 1), (1, 5, 0.5), (1.5, 4, 1), (2.5, 2, 0.5), (3, 1, 0.5), (3.5, 2, 0.5), (4, 3, 2)]

# ---------------------------------------------------------------- Effekte


def at(out, t, buf, gain=1.0):
    add(out, buf, t * SR, gain)


def bubbles(out, r, start, span, count, lo, hi, gain):
    for _ in range(count):
        f = lo * (hi / lo) ** r.random()
        at(out, start + span * r.random(), drop(f, 0.05 + 0.07 * r.random(), SR, -0.3, 0.03), gain * r.uniform(0.5, 1.0))


def sfx_click(o, r, v):
    at(o, 0, damped([880, 830, 940, 790][v], [(1, 1, 0.05), (2.7, 0.25, 0.02)], 0.07, SR))
    at(o, 0.004, drop(hz(step([3, 4, 2, 5][v])), 0.09, SR, -0.3, 0.012), 0.8)
    at(o, 0, noise(0.012, SR, r, 2600, 1800, 0.8), 0.25)


def sfx_undo(o, r, v):
    a, b = [(5, 3), (4, 2)][v]
    at(o, 0, drop(hz(step(a)), 0.13, SR, 0.2, 0.02))
    at(o, 0.07, drop(hz(step(b)), 0.2, SR, 0.2, 0.03), 0.9)


def sfx_eat_plant(o, r, v):
    # Ton immer D5: AudioSynth stimmt ihn fuer die Kombo um.
    at(o, 0, noise(0.03, SR, r, 1700 + 250 * v, 900, 0.9), 0.55)
    at(o, 0.028 + 0.004 * v, noise(0.03, SR, r, 1200 + 200 * v, 700, 1.1), 0.4)
    at(o, 0.012, drop(587.33, 0.24, SR, -0.4 + 0.05 * v, 0.022 + 0.003 * v, 0.2))
    at(o, 0.016, kalimba(587.33, 0.3, SR, 0.6), 0.45)


def sfx_eat_meat(o, r, v):
    at(o, 0, noise(0.06, SR, r, 900 + 90 * v, 380, 1.2), 0.9)
    at(o, 0.05, noise(0.05, SR, r, 620 + 70 * v, 300, 1.6), 0.6)
    at(o, 0.01, drop(293.66, 0.26, SR, 0.5 - 0.08 * v, 0.03, 0.55))
    at(o, 0.03, marimba(293.66, 0.28, SR, 0.5), 0.5)
    bubbles(o, r, 0.06, 0.08, 2, 420, 700, 0.3)


def sfx_bite(o, r, v):
    at(o, 0, noise(0.022, SR, r, 2100 - 150 * v, 1100, 0.8, attack=0.002), 1.0)
    at(o, 0.018 + 0.005 * v, noise(0.04, SR, r, 1300 + 120 * v, 500, 1.0), 0.8)
    at(o, 0.006, drum(150 + 9 * v, 0.17, SR, r, 0.1, 1.5), 0.85)
    at(o, 0.03, damped(520 + 40 * v, [(1, 1, 0.05), (2.3, 0.4, 0.03)], 0.07, SR), 0.4)


def sfx_dodge(o, r, v):
    at(o, 0, noise(0.24, SR, r, 420 + 60 * v, 1500 + 150 * v, 1.6, attack=0.07, power=1.2), 1.0)
    at(o, 0.03, chirp(300 + 25 * v, 720 + 50 * v, 0.17, SR, 0.1), 0.32)


def sfx_snap(o, r, v):
    at(o, 0, damped(620 + 50 * v, [(1, 1, 0.05), (2.6, 0.3, 0.025)], 0.07, SR))
    at(o, 0.012, drop(hz(step(5 + v)), 0.13, SR, -0.25, 0.012), 0.8)


def sfx_snap_center(o, r, v):
    at(o, 0, damped(640, [(1, 1, 0.05), (2.6, 0.3, 0.025)], 0.07, SR), 0.7)
    at(o, 0.01, glass(hz(74), 0.4, SR, 0.6), 0.7)
    at(o, 0.07, glass(hz(81), 0.5, SR, 0.5), 0.55)


def sfx_delete(o, r, v):
    at(o, 0, noise(0.26, SR, r, 1500, 300 + 60 * v, 1.4, attack=0.03, power=1.3), 0.9)
    at(o, 0.17, drop(hz([57, 59][v]), 0.22, SR, 0.7, 0.05, 0.5), 0.9)


def sfx_alpha_warning(o, r, v):
    f = [98.0, 92.0][v]
    at(o, 0, voice([f * 1.1, f * 1.4, f], ["u", "o", "u"], 0.95, SR, r, 0.85, 0.02, 5, 0.55, 0.12, 0.09, 0.4, 0.45))
    at(o, 0.02, drum(105, 0.35, SR, r, 0.2), 0.55)
    at(o, 0.34, drum(88, 0.45, SR, r, 0.2), 0.6)
    return 0.3


def sfx_milestone(o, r, v):
    for t, s in ((0, 3), (0.13, 5), (0.24, 7), (0.40, 8), (0.52, 10)):
        at(o, t, glass(hz(step(s)), 1.3, SR, 0.6), 0.5)
        at(o, t, marimba(hz(step(s - 5)), 0.5, SR, 0.7), 0.45)
    for m in (50, 57, 62, 66):
        at(o, 0.38, pad(hz(m), 1.5, SR, r, 0.45, 0.2, 0.7), 0.17)
    at(o, 0.40, voice([hz(66), hz(69)], ["u", "a"], 0.9, SR, r, 1.25, attack=0.08, release=0.5), 0.13)
    return 0.45


def sfx_idle_claim(o, r, v):
    for i, s in enumerate((5, 6, 8, 7, 10)):
        at(o, 0.075 * i, drop(hz(step(s)), 0.3, SR, -0.3, 0.018), 0.6)
        at(o, 0.075 * i + 0.01, glass(hz(step(s)), 0.7, SR, 0.5), 0.35)
    return 0.35


def sfx_dna(o, r, v):
    # Doppelhelix: zwei Tropfenreihen, die sich umeinander winden.
    for i, s in enumerate([(5, 8, 7, 10), (6, 8, 9, 10), (5, 7, 9, 11)][v]):
        at(o, 0.062 * i, drop(hz(step(s)), 0.22, SR, -0.25, 0.014), 0.7)
        at(o, 0.062 * i + 0.03, glass(hz(step(s - 3)), 0.45, SR, 0.5), 0.35)
    return 0.3


def sfx_evolve(o, r, v):
    at(o, 0, noise(1.0, SR, r, 300, 1700, 1.3, attack=0.8, power=0.5), 0.10)
    for i, m in enumerate((50, 57, 62, 66, 69)):
        at(o, 0.1 * i, pad(hz(m), 2.5, SR, r, 0.5, 0.35, 0.5), 0.2)
    for beat, s, ln in MOTIF_4[:3] + [(3, 7, 1), (3.5, 8, 1), (4, 10, 2)]:
        t = 0.35 + beat * 0.21
        at(o, t, glass(hz(step(s)), 1.2, SR, 0.6), 0.42)
        at(o, t, kalimba(hz(step(s - 5)), 0.7, SR), 0.28)
    for m, vow in ((62, "o"), (69, "a")):
        at(o, 0.7, voice([hz(m), hz(m)], ["u", vow, "a"], 1.5, SR, r, 1.05, attack=0.4, release=0.7), 0.11)
    bubbles(o, r, 0.05, 1.0, 12, 500, 1300, 0.10)
    return 0.5


def sfx_superpower(o, r, v):
    at(o, 0, noise(0.6, SR, r, 200, 1300, 1.2, attack=0.45, power=0.4), 0.22)
    at(o, 0, chirp(110, 293.66, 0.55, SR, 0.5, curve=1.5), 0.3)
    at(o, 0.42, drum(110, 0.6, SR, r, 0.35), 0.8)
    for m in (50, 57, 62, 64, 69):
        at(o, 0.36, pad(hz(m), 1.8, SR, r, 0.6, 0.08, 0.8), 0.26)
    for i, s in enumerate((5, 7, 8, 10, 12)):
        at(o, 0.44 + 0.05 * i, glass(hz(step(s)), 1.1, SR, 0.5), 0.24)
    return 0.5


def sfx_build(o, r, v):
    a, b = [(0, 3), (1, 4), (0, 5)][v]
    for t, s in ((0, a), (0.11, b)):
        at(o, t, noise(0.02, SR, r, 1500, 900, 0.9), 0.4)
        at(o, t, marimba(hz(step(s)), 0.4, SR, 1.0), 0.8)
        at(o, t, drum(170, 0.1, SR, r, 0.0, 0.6), 0.35)
    return 0.15


def sfx_laser(o, r, v):
    at(o, 0, chirp(1250 + 90 * v, 330 + 20 * v, 0.24, SR, 0.22, 0.03, 34, 0.55))
    at(o, 0.01, glass(hz(step(5 + v)), 0.4, SR, 0.4), 0.35)
    at(o, 0, noise(0.1, SR, r, 1500, 600, 1.2), 0.3)
    return 0.15


def sfx_electric(o, r, v):
    t = 0.0
    while t < 0.34:
        f = r.uniform(900, 2100)
        at(o, t, noise(0.018, SR, r, f, f * 0.6, 2.2, attack=0.002), r.uniform(0.4, 1.0))
        t += r.uniform(0.012, 0.045)
    at(o, 0, chirp(330 + 25 * v, 220, 0.38, SR, 0.55, 0.07, 41, 0.8), 0.5)
    return 0.12


def sfx_poison(o, r, v):
    at(o, 0, noise(0.42, SR, r, 900 + 90 * v, 420, 1.1, attack=0.05, power=1.4), 0.55)
    bubbles(o, r, 0.02, 0.38, 9, 240, 640, 0.75)


def sfx_splash(o, r, v):
    at(o, 0, noise(0.42, SR, r, 1500 - 100 * v, 380, 0.7, attack=0.008, power=2.4), 1.0)
    at(o, 0.015, drop(210 + 15 * v, 0.22, SR, 0.8, 0.04, 0.5), 0.8)
    bubbles(o, r, 0.09, 0.32, 8, 420, 1150, 0.4)
    return 0.15


def sfx_voice_happy(o, r, v):
    f = [330, 350, 312, 370][v]
    at(o, 0, voice([f, f * 1.35], ["u", "a"], 0.15, SR, r, 1.3, attack=0.02, release=0.06))
    at(o, 0.17, voice([f * 1.2, f * 1.7, f * 1.5], [["i", "a", "a"], ["u", "a", "e"], ["o", "i", "i"], ["a", "e", "i"]][v],
                      0.24, SR, r, 1.3, attack=0.02, release=0.11))


def sfx_voice_curious(o, r, v):
    f = [290, 270, 310][v]
    at(o, 0, voice([f * 1.05, f, f * 1.15, f * 1.75], ["m", "u", "o", ["i", "a", "e"][v]], 0.42, SR, r, 1.25, release=0.1))


def sfx_voice_charm(o, r, v):
    f = [330, 294, 370][v]
    at(o, 0, voice([f, f * 1.25, f * 1.12, f * 1.33, f], ["m", "o", "a", "o", "u"], 0.7, SR, r, 1.2, 0.025, 6.5, release=0.25))


def sfx_voice_celebrate(o, r, v):
    f = [330, 294, 370][v]
    for i, m in enumerate((1.0, 1.25, 1.5)):
        at(o, 0.14 * i, voice([f * m * 0.92, f * m * 1.05], ["i", "a"], 0.13 if i < 2 else 0.42, SR, r, 1.3,
                              0.02, 7, attack=0.015, release=0.06 if i < 2 else 0.22))
    at(o, 0.29, voice([f * 1.24, f * 1.27], ["i", "a"], 0.38, SR, r, 1.1, 0.02, 6, release=0.2), 0.4)


def sfx_voice_angry(o, r, v):
    f = [135, 122, 150][v]
    at(o, 0, voice([f * 1.3, f * 1.55, f], [["o", "a", "u"], ["u", "a", "o"], ["a", "o", "u"]][v], 0.42, SR, r, 1.0,
                   0.03, 9, 0.6, 0.18, 0.03, 0.18, 0.4))


def sfx_voice_sing(o, r, v):
    f = 293.66  # D4, wird auf Leitertoene umgestimmt
    vow = [["u", "a", "a", "o"], ["m", "o", "o", "u"], ["i", "a", "a", "e"], ["o", "a", "o", "o"]][v]
    at(o, 0, voice([f * 0.94, f, f, f, f, f], vow, 0.6, SR, r, 1.2, 0.012, 5.8, attack=0.05, release=0.25))
    at(o, 0.02, glass(f * 2, 0.6, SR, 0.3), 0.10)
    return 0.2


def sfx_hurt(o, r, v):
    # Dumpfer Stoss durch Wasser plus kurzes "uff": kein Knacken wie beim eigenen Biss.
    f = [196, 185, 208, 175][v]
    at(o, 0, drop(165 + 8 * v, 0.24, SR, 0.6, 0.04, 0.6), 1.0)
    at(o, 0.015, voice([f * 1.15, f, f * 0.8], ["o", "u", "m"], 0.2, SR, r, 1.1, 0.0, attack=0.03, release=0.1), 0.45)
    at(o, 0, noise(0.12, SR, r, 420, 240, 0.8, attack=0.012), 0.5)


def sfx_player_down(o, r, v):
    # Vier sinkende Tropfen und ein muedes "ouu", das sich setzt.
    for i, s in enumerate((3, 2, 1, -2)):
        at(o, 0.13 * i, drop(hz(step(s)), 0.32, SR, 0.15, 0.04, 0.3), 0.6 - 0.05 * i)
    at(o, 0.02, voice([330, 294, 247, 185], ["o", "o", "u", "u"], 0.62, SR, r, 1.15, 0.015, 5, attack=0.08, release=0.3), 0.35)
    at(o, 0.36, pad(hz(47), 0.44, SR, r, 0.6, 0.3, 0.6), 0.3)


def sfx_hoof(o, r, v):  # Grosses, freundliches Tier: dumpfer Tritt, heller Hufrand, etwas Erde
    at(o, 0, drum(150 + 9 * v, 0.14, SR, r, 0.08, 1.0), 0.7)
    at(o, 0.004, damped(400 + 30 * v, [(1, 1, 0.075), (2.2, 0.45, 0.04)], 0.09, SR), 1.25)
    at(o, 0.012, noise(0.08, SR, r, 900 - 70 * v, 420, 0.8), 0.45)


def sfx_knock(o, r, v):  # Beil auf Stein: Klack und zwei wegspringende Splitter
    at(o, 0, damped(760 + 70 * v, [(1, 1, 0.07), (1.83, 0.55, 0.045), (3.1, 0.25, 0.02)], 0.1, SR))
    at(o, 0, noise(0.02, SR, r, 2300, 1300, 0.8, attack=0.002), 0.5)
    for k in range(2):
        at(o, 0.09 + 0.05 * k + 0.02 * r.random(), damped(1050 + 160 * r.random(), [(1, 1, 0.03)], 0.04, SR), 0.28)


def sfx_dig(o, r, v):  # Ruebe aus der Erde: Rascheln, dann ein Plopp
    at(o, 0, noise(0.16, SR, r, 620 + 60 * v, 1200, 0.9, attack=0.05, power=1.0), 0.6)
    at(o, 0.13, drop(hz(step(1 + v)), 0.16, SR, -0.45, 0.025, 0.25), 1.0)


def sfx_flap(o, r, v):  # Fluegelschlag: Luft wird nach unten gedrueckt, dann schnappt die Haut nach
    at(o, 0, noise(0.20, SR, r, 780 + 60 * v, 330, 1.0, attack=0.05, power=1.3), 1.0)
    at(o, 0.01, drum(185 + 12 * v, 0.16, SR, r, 0.0, 0.9), 0.55)
    at(o, 0.17, noise(0.13, SR, r, 420, 980 + 80 * v, 1.2, attack=0.04, power=1.4), 0.38)


def sfx_hop(o, r, v):  # Absprung: kleine Feder, etwas Gras
    at(o, 0, chirp(235 + 18 * v, 520 + 30 * v, 0.15, SR, 0.12), 0.8)
    at(o, 0, noise(0.12, SR, r, 620, 1150, 0.9, attack=0.02, power=1.6), 0.4)


def sfx_land(o, r, v):  # Landung: weicher Koerper, dann Gras
    at(o, 0, drum(165 + 10 * v, 0.17, SR, r, 0.05, 1.0), 0.9)
    at(o, 0.004, damped(330 + 22 * v, [(1, 1, 0.06), (2.1, 0.4, 0.03)], 0.08, SR), 0.7)
    at(o, 0.015, noise(0.15, SR, r, 850 - 60 * v, 420, 0.8, attack=0.01, power=1.8), 0.5)


def sfx_step_grass(o, r, v):  # Weiche Sohle, Halme federn nach
    at(o, 0, drum(150 + 9 * v, 0.07, SR, r, 0.0, 0.9), 0.5)
    at(o, 0.004, noise(0.085, SR, r, 760 + 45 * v, 460, 0.8, attack=0.008, power=2.0), 0.75)
    at(o, 0.045, noise(0.07, SR, r, 1150 + 60 * v, 1500, 1.0, attack=0.02, power=1.8), 0.2)


def sfx_step_sand(o, r, v):  # Koernig: der Fuss sinkt ein und schiebt
    at(o, 0, drum(128 + 7 * v, 0.06, SR, r, 0.0, 0.8), 0.35)
    at(o, 0, noise(0.13, SR, r, 980 - 50 * v, 560, 0.9, attack=0.02, power=1.7), 0.6)
    for k in range(7):
        at(o, 0.01 + 0.10 * r.random(), noise(0.014, SR, r, 1500 + 500 * r.random(), 1300, 1.8, attack=0.002), 0.24)


def sfx_step_stone(o, r, v):  # Kralle auf Fels: trockener Tick ueber dumpfem Tritt
    at(o, 0, drum(170 + 11 * v, 0.05, SR, r, 0.0, 0.9), 0.5)
    at(o, 0.002, damped(430 + 32 * v, [(1, 1, 0.030), (1.9, 0.45, 0.016), (3.1, 0.12, 0.008)], 0.06, SR), 0.7)
    at(o, 0.012, noise(0.05, SR, r, 1150, 800, 1.0, attack=0.003), 0.25)


def sfx_step_snow(o, r, v):  # Schnee knirscht: viele kleine Brueche, immer dichter
    for k in range(16):
        q = (k / 16.0) ** 0.8
        at(o, 0.12 * q, noise(0.016, SR, r, 1100 + 500 * r.random() + 40 * v, 1000, 2.2, attack=0.003), 0.3 + 0.4 * q)
    at(o, 0.02, drum(120 + 6 * v, 0.07, SR, r, 0.0, 0.8), 0.35)


def sfx_step_wade(o, r, v):  # Bein durch flaches Wasser: Platsch, dann Tropfen
    at(o, 0, noise(0.17, SR, r, 1250 - 70 * v, 520, 0.8, attack=0.012, power=2.0), 0.7)
    at(o, 0.012, drop(250 + 22 * v, 0.12, SR, 0.7, 0.03, 0.4), 0.55)
    bubbles(o, r, 0.06, 0.13, 4, 520, 1200, 0.32)


def sfx_step_swim(o, r, v):  # Schwimmzug: Wasser schiebt sich an, gluckst weg
    at(o, 0, noise(0.36, SR, r, 420, 900 + 60 * v, 0.9, attack=0.12, power=1.4), 0.7)
    bubbles(o, r, 0.16, 0.20, 6, 300, 760, 0.4)


def sfx_step_giant(o, r, v):  # Riese: der Boden gibt nach, Steinchen huepfen
    at(o, 0, drum(98 + 6 * v, 0.34, SR, r, 0.05, 1.2), 1.0)
    at(o, 0.004, drum(265 + 14 * v, 0.16, SR, r, 0.0, 0.9), 0.95)
    at(o, 0.02, noise(0.26, SR, r, 620, 330, 0.8, attack=0.02, power=1.8), 0.7)
    for k in range(4):
        at(o, 0.10 + 0.16 * r.random(), damped(700 + 500 * r.random(), [(1, 1, 0.02)], 0.03, SR), 0.10)


def sfx_warp(o, r, v):  # Sternensprung: Anlauf, Riss, dann Glas in der Ferne
    at(o, 0, chirp(146.83, 587.33, 0.62, SR, 0.4, curve=2.0), 0.42)
    at(o, 0, noise(0.66, SR, r, 260, 1500, 1.2, attack=0.55, power=0.6), 0.32)
    at(o, 0.60, drum(130, 0.5, SR, r, 0.2), 0.75)
    at(o, 0.60, noise(0.7, SR, r, 1300, 280, 1.0, attack=0.01, power=1.8), 0.40)
    for i, s in enumerate((3, 5, 7, 10) if v == 0 else (2, 5, 8, 9)):
        at(o, 0.68 + 0.09 * i, glass(hz(step(s)), 1.1, SR, 0.5), 0.24)
    for m in (50, 57, 62):
        at(o, 0.60, pad(hz(m), 1.5, SR, r, 0.5, 0.05, 0.9), 0.18)
    return 0.45


def sfx_tone(o, r, v):
    at(o, 0, kalimba(293.66, 0.9, SR, 0.7))
    at(o, 0, pad(293.66, 0.8, SR, r, 0.4, 0.05, 0.8), 0.35)
    return 0.2


# Name: (Funktion, Varianten, Ziel-Lautheit in LUFS momentan)
SFX = {
    "click": (sfx_click, 4, -27), "undo": (sfx_undo, 2, -24), "eat_plant": (sfx_eat_plant, 4, -20),
    "eat_meat": (sfx_eat_meat, 4, -19), "bite": (sfx_bite, 4, -19), "dodge": (sfx_dodge, 3, -22),
    "snap": (sfx_snap, 3, -25), "snap_center": (sfx_snap_center, 1, -21), "delete": (sfx_delete, 2, -22),
    "alpha_warning": (sfx_alpha_warning, 2, -16), "milestone": (sfx_milestone, 1, -16),
    "idle_claim": (sfx_idle_claim, 1, -18), "dna": (sfx_dna, 3, -20), "evolve": (sfx_evolve, 1, -16),
    "superpower": (sfx_superpower, 1, -15), "build": (sfx_build, 3, -20), "laser": (sfx_laser, 3, -20),
    "electric": (sfx_electric, 3, -20), "poison": (sfx_poison, 3, -21), "splash": (sfx_splash, 3, -20),
    "voice_happy": (sfx_voice_happy, 4, -19), "voice_curious": (sfx_voice_curious, 3, -19),
    "voice_charm": (sfx_voice_charm, 3, -19), "voice_celebrate": (sfx_voice_celebrate, 3, -18),
    "voice_angry": (sfx_voice_angry, 3, -18), "voice_sing": (sfx_voice_sing, 4, -19), "tone": (sfx_tone, 1, -20),
    "hurt": (sfx_hurt, 4, -21), "player_down": (sfx_player_down, 1, -17),
    "hoof": (sfx_hoof, 4, -23), "knock": (sfx_knock, 3, -24), "dig": (sfx_dig, 3, -24),
    "flap": (sfx_flap, 4, -22), "hop": (sfx_hop, 3, -24), "land": (sfx_land, 3, -23), "warp": (sfx_warp, 2, -17),
    "step_grass": (sfx_step_grass, 4, -30), "step_sand": (sfx_step_sand, 4, -30), "step_stone": (sfx_step_stone, 4, -32),
    "step_snow": (sfx_step_snow, 4, -30), "step_wade": (sfx_step_wade, 4, -27), "step_swim": (sfx_step_swim, 3, -28),
    "step_giant": (sfx_step_giant, 3, -21),
}


def make_sfx(name, v):
    global SR
    SR = SFX_SR
    fn, count, target = SFX[name]
    buf = []
    wet = fn(buf, rng_for("%s/%d" % (name, v)), v)
    if wet:
        buf = reverb(buf, SR, wet, 1.1, 0.4, 0.55)
    peak = max(abs(x) for x in buf)
    buf = [math.tanh(1.3 * x / peak) for x in buf]  # leichte Saettigung buendelt die Schichten
    buf = one_pole(one_pole(buf, SR, 110.0, True), SR, 7000.0)
    # Unhoerbares Ende abschneiden, dann weich schliessen.
    end = len(buf)
    while end > 1 and abs(buf[end - 1]) < 0.0015:
        end -= 1
    buf = shape(buf[:end], SR, 0.0015, min(0.04, end / SR * 0.25))
    buf = level(buf, SR, target, -2.0, True)
    write_wav(os.path.join(ROOT, "sfx", "%s_%d.wav" % (name, v + 1)), buf, SR)


# ---------------------------------------------------------------- Musik


class Track:
    def __init__(self, name, bpm, beats, bars):
        self.sr = MUSIC_SR
        self.spb = 60.0 / bpm
        self.beats = beats
        self.bars = bars
        self.buf = zeros(int(round(bars * beats * self.spb * self.sr)))
        self.r = rng_for(name)
        self.cache = {}

    def put(self, beat, buf, gain):
        add_wrap(self.buf, buf, round(beat * self.spb * self.sr), gain)

    def note(self, ins, beat, midi, dur, gain, bright=1.0):
        key = (ins.__name__, midi, dur, bright)
        if key not in self.cache:
            self.cache[key] = ins(hz(midi), dur, self.sr, bright)
        self.put(beat, self.cache[key], gain * self.r.uniform(0.88, 1.0))

    def drops(self, beat, midi, gain, dur=0.35):
        key = ("drop", midi, dur)
        if key not in self.cache:
            self.cache[key] = drop(hz(midi), dur, self.sr, -0.3, 0.02)
        self.put(beat, self.cache[key], gain * self.r.uniform(0.7, 1.0))

    def hit(self, beat, f, dur, gain, slap=0.2):
        key = ("drum", f, dur, slap)
        if key not in self.cache:
            self.cache[key] = drum(f, dur, self.sr, self.r, slap)
        self.put(beat, self.cache[key], gain * self.r.uniform(0.8, 1.0))

    def shake(self, beat, gain, f=3000.0, dur=0.07):
        self.put(beat, noise(dur, self.sr, self.r, f, f * 0.8, 1.0, attack=0.015), gain * self.r.uniform(0.6, 1.0))

    def wood(self, beat, f, gain):
        self.put(beat, damped(f, [(1, 1, 0.07), (2.57, 0.35, 0.03)], 0.09, self.sr), gain * self.r.uniform(0.75, 1.0))

    def pads(self, chords, bars_each, gain, bright, overlap=1.45):
        edge = (overlap - 1.0) / overlap  # Ausblenden deckt genau das Einblenden des Folgeakkords
        for i, chord in enumerate(chords):
            ln = bars_each * self.beats
            for m in chord:
                tone = pad(hz(m), ln * overlap * self.spb, self.sr, self.r, bright, edge, edge)
                self.put((i - (overlap - 1.0) * 0.5) * ln, tone, gain * 0.78)

    def choir(self, beat, midi, ln, vowels, gain, size=1.05):
        self.put(beat, voice([hz(midi) * 0.985, hz(midi), hz(midi)], vowels, ln * self.spb, self.sr, self.r, size,
                             0.01, 5.0, 0.0, 0.05, min(0.5, ln * self.spb * 0.3), ln * self.spb * 0.4), gain)

    def water(self, gain, lo, hi, cycles):
        """Wasserbett: Rauschen und Filterfahrt mit ganzen Zyklen, zweiter Durchlauf eingeschwungen."""
        n = len(self.buf)
        src = [self.r.uniform(-1.0, 1.0) for _ in range(n)]
        low = band = g = 0.0
        out = zeros(n)
        for run in range(2):
            for i in range(n):
                if i & 63 == 0:
                    x = 0.5 - 0.5 * math.cos(2 * math.pi * cycles * i / n)
                    g = 2.0 * math.sin(math.pi * lo * (hi / lo) ** x / self.sr)
                low += g * band
                band += g * (src[i] - low - 1.1 * band)
                out[i] = band
        add(self.buf, out, 0, gain)

    def melody(self, notes, start, shift, ins, dur, gain, bright=1.0):
        for beat, s, ln in notes:
            self.note(ins, start + beat, step(s + shift), dur * (0.7 + 0.3 * ln), gain, bright)


def song_menu(a, b):  # D-Dur, Galaxiekern: Glas und Weite
    ch = [(50, 57, 62, 66), (47, 54, 62, 66), (43, 55, 59, 66), (45, 57, 59, 64)]
    a.pads(ch, 2, 0.30, 0.5)
    a.melody(MOTIF_4, 0, 0, glass, 2.2, 0.30, 0.5)
    a.melody(MOTIF_4[4:], 16, 2, glass, 2.4, 0.24, 0.5)
    for beat, s in ((14, 8), (15.5, 7), (28, 5), (29.5, 6), (30.5, 8)):
        a.drops(beat, step(s), 0.2)
    for i, c in enumerate(ch):
        for k in range(16):
            tone = (c[1], c[2], c[3], c[2] + 12)[(k * 3 + i) % 4]
            if k % 8 != 7:
                b.note(kalimba, i * 8 + k * 0.5, tone + 12 * (k % 5 == 2), 0.9, 0.30 if k % 4 else 0.42, 0.7)
        b.note(bass, i * 8, c[0], 3.0, 0.5)
        b.note(bass, i * 8 + 5, c[0] + 7 if i != 2 else 50, 1.6, 0.3)
    b.melody(MOTIF_4, 8, 0, marimba, 1.0, 0.45)
    b.melody(MOTIF_4, 24, 1, marimba, 1.0, 0.45)
    b.choir(16, 69, 6, ["u", "o", "u"], 0.13)


def song_cell(a, b):  # H-Moll-Pentatonik, 3/4: unter Wasser
    ch = [(47, 54, 62, 64), (43, 54, 59, 62), (50, 57, 62, 64), (45, 52, 59, 64)]
    a.pads(ch, 3, 0.30, 0.42)
    a.water(0.05, 260, 800, 4)
    a.melody(MOTIF_3, 0, -1, glass, 1.8, 0.24, 0.3)
    a.melody(MOTIF_3[:4], 18, 1, glass, 1.8, 0.20, 0.3)
    for k in range(26):
        a.drops(a.r.uniform(0, 36), step(a.r.choice((2, 4, 5, 6, 7, 9))), 0.16, 0.28)
    for bar in range(12):
        c = ch[bar // 3]
        for k in range(6):
            if (bar * 5 + k * 2) % 7 != 3:
                b.drops(bar * 3 + k * 0.5, (c[1], c[2], c[3], c[2] + 12)[(k * 3 + bar) % 4] + 12 * (k == 4), 0.42)
        b.note(bass, bar * 3, c[0], 1.3, 0.55)
        b.hit(bar * 3, 82, 0.4, 0.45, 0.05)
        b.hit(bar * 3 + 0.5, 74, 0.35, 0.28, 0.0)
        if bar % 2:
            b.hit(bar * 3 + 2, 110, 0.25, 0.22, 0.05)
    b.melody(MOTIF_3, 12, 2, kalimba, 0.9, 0.42, 0.6)
    b.melody(MOTIF_3, 30, 1, kalimba, 0.9, 0.42, 0.6)


def song_creature(a, b):  # D-Dur-Pentatonik: Insel, Kalimba, Neugier
    ch = [(50, 57, 62, 66), (45, 57, 62, 64), (47, 54, 62, 66), (43, 50, 59, 62), (50, 57, 64, 66), (45, 52, 59, 64)]
    a.pads(ch, 2, 0.24, 0.45)
    a.water(0.022, 500, 1200, 3)
    a.melody(MOTIF_4, 0, 0, kalimba, 1.5, 0.36, 0.6)
    a.melody(MOTIF_4, 24, 1, kalimba, 1.5, 0.32, 0.6)
    a.melody([(0, 5, 1), (1.5, 6, 0.5), (2, 4, 2), (5, 3, 1), (6, 2, 2)], 36, 0, kalimba, 1.5, 0.30, 0.6)
    a.choir(16, 66, 5, ["u", "o", "u"], 0.12)
    a.choir(40, 64, 5, ["u", "a", "u"], 0.11)
    for bar in range(12):
        c = ch[bar // 2]
        t = bar * 4
        for k, beat in enumerate((0, 0.75, 1.5, 2.5, 3.25)):
            if not (bar % 4 == 3 and k == 4):
                b.note(marimba, t + beat, (c[1], c[3], c[2], c[2] + 12, c[3])[(k + bar) % 5] + 12 * (k == 2), 0.6, 0.42)
        b.note(bass, t, c[0], 1.0, 0.5)
        b.note(bass, t + 2.5, c[0], 0.7, 0.35)
        b.hit(t, 98, 0.32, 0.42)
        b.hit(t + 2.5, 98, 0.3, 0.32)
        b.hit(t + 1, 190, 0.14, 0.22)
        b.hit(t + 3, 190, 0.14, 0.25)
        for k in range(8):
            b.shake(t + k * 0.5, 0.13 if k % 2 else 0.07)
        if bar % 2:
            b.wood(t + 3.5, 740, 0.22)
            b.wood(t + 3.75, 620, 0.18)
    b.melody(MOTIF_4, 8, 5, glass, 1.0, 0.16, 0.5)
    b.melody(MOTIF_4, 40, 5, glass, 1.0, 0.16, 0.5)


def song_tribal(a, b):  # E-Farbe des Tonvorrats: Feuer, Trommeln, Rufe
    ch = [(52, 59, 62, 66), (50, 57, 62, 66), (52, 57, 59, 64), (47, 54, 59, 64), (45, 52, 59, 62), (47, 54, 62, 64)]
    a.pads(ch, 2, 0.22, 0.5)
    for bar in range(0, 12, 2):
        a.hit(bar * 4, 88, 0.6, 0.3, 0.08)
        a.hit(bar * 4 + 3, 88, 0.5, 0.18, 0.05)
    for start, shift in ((0, 1), (24, 0)):
        for beat, s, ln in MOTIF_4:
            a.choir(start + beat, step(s + shift) - 12, max(1.0, ln * 1.15), ["o", "a", "o"], 0.26, 0.95)
    a.melody(MOTIF_4, 16, 1, marimba, 0.9, 0.30, 0.6)
    a.melody(MOTIF_4[:4], 40, 2, marimba, 0.9, 0.28, 0.6)
    for bar in range(12):
        t = bar * 4
        c = ch[bar // 2]
        for beat, f, g in ((0, 92, .55), (0.75, 185, .28), (1.5, 140, .38), (2, 92, .42), (2.75, 185, .28), (3, 140, .38), (3.5, 210, .26)):
            b.hit(t + beat, f, 0.34 if f < 100 else 0.2, g, 0.3)
        if bar % 4 == 3:
            for k in range(4):
                b.hit(t + 3 + k * 0.25, 140 + 25 * k, 0.16, 0.3, 0.3)
        for k in range(4):
            b.shake(t + k + 0.5, 0.15, 2600)
        for k, beat in enumerate((0, 0.5, 1.5, 2, 3)):
            b.note(marimba, t + beat, (c[1], c[2], c[3], c[2], c[1])[(k + bar) % 5], 0.45, 0.38)
        b.note(bass, t, c[0], 0.9, 0.4)
    for beat, m in ((14, 69), (15, 71), (38, 71), (39, 69), (46, 66), (47, 69)):
        b.choir(beat, m - 12, 0.9, ["i", "a"], 0.3)


def song_civ(a, b):  # A-Farbe: Uhrwerk, Zupfsaiten, Zuversicht
    ch = [(45, 57, 59, 64), (50, 57, 62, 66), (47, 54, 62, 66), (43, 55, 59, 62), (50, 54, 57, 64), (45, 52, 59, 64)]
    a.pads(ch, 2, 0.22, 0.55)
    a.melody(MOTIF_4, 0, 1, pluck, 1.5, 0.34, 0.7)
    a.melody(MOTIF_4, 16, 0, pluck, 1.5, 0.32, 0.7)
    a.melody(MOTIF_4, 32, 2, glass, 1.6, 0.20, 0.5)
    for bar in range(12):
        t = bar * 4
        c = ch[bar // 2]
        a.wood(t + 1, 880, 0.10)
        a.wood(t + 3, 740, 0.10)
        for k in range(8):
            tone = (c[1], c[3], c[2], c[3])[k % 4] + (12 if (k + bar) % 5 == 0 else 0)
            b.note(pluck, t + k * 0.5, tone, 0.55, 0.34 if k % 2 else 0.44, 0.6)
        for beat, m in ((0, c[0]), (1.5, c[0]), (2, c[0] + 12), (3, c[0] + 7 if bar // 2 != 0 else c[0])):
            b.note(bass, t + beat, m, 0.7, 0.42)
        b.hit(t, 95, 0.28, 0.42, 0.1)
        b.hit(t + 2, 95, 0.28, 0.36, 0.1)
        b.hit(t + 1, 230, 0.12, 0.25, 0.7)
        b.hit(t + 3, 230, 0.12, 0.28, 0.7)
        for k in range(8):
            b.wood(t + k * 0.5, 990 if k % 2 else 740, 0.09)
    b.melody(MOTIF_4, 8, 3, marimba, 0.8, 0.40)
    b.melody(MOTIF_4, 40, 2, marimba, 0.8, 0.40)


def song_space(a, b):  # H-Moll nach D: Leere, Glas, langer Atem
    ch = [(47, 54, 62, 66), (43, 54, 59, 66), (50, 57, 64, 66), (45, 55, 59, 64)]
    a.pads(ch, 2, 0.28, 0.6, 1.6)
    a.choir(4, 66, 8, ["u", "o", "u"], 0.10)
    a.choir(20, 69, 8, ["u", "o", "u"], 0.10)
    a.melody(MOTIF_4, 0, 4, glass, 3.0, 0.20, 0.5)
    a.melody(MOTIF_4, 16, 2, glass, 3.0, 0.20, 0.5)
    for k in range(12):
        a.note(glass, k * 2.6667 + 0.33, step(a.r.choice((5, 7, 8, 9, 10))), 2.0, 0.08, 0.3)
    for i, c in enumerate(ch):
        for k in range(32):
            t = i * 8 + k * 0.25
            if k % 8 in (0, 3, 6):
                b.note(bass, t, c[0], 0.5, 0.5 if k % 8 == 0 else 0.34)
            if k % 2 == 0:
                b.note(kalimba, t, (c[1], c[2], c[3], c[1] + 12, c[2] + 12)[(k // 2 * 2) % 5], 0.6, 0.27, 0.5)
        for beat in (0, 2, 4, 6):
            b.hit(i * 8 + beat, 80, 0.45, 0.42, 0.05)
            b.shake(i * 8 + beat + 1, 0.12, 2400, 0.14)
        b.hit(i * 8 + 7.5, 120, 0.3, 0.3, 0.1)
    b.melody(MOTIF_4, 8, 0, pluck, 1.2, 0.34, 0.6)
    b.melody(MOTIF_4, 24, 1, pluck, 1.2, 0.34, 0.6)


def song_editor(a, b):  # D-Dur, federnd: Werkstatt mit Augenzwinkern
    ch = [(50, 57, 62, 66), (47, 54, 62, 66), (52, 55, 59, 62), (45, 57, 62, 64), (43, 55, 59, 62), (45, 57, 59, 64)]
    a.pads(ch, 2, 0.20, 0.4)
    a.melody(MOTIF_4, 0, 0, marimba, 1.0, 0.40, 0.8)
    a.melody([(0, 2, 1), (1, 3, 0.5), (1.5, 5, 1.5), (3.5, 6, 0.5), (4, 5, 3)], 16, 0, marimba, 1.0, 0.36, 0.8)
    a.melody(MOTIF_4, 32, 1, marimba, 1.0, 0.36, 0.8)
    for beat, s in ((14, 7), (14.5, 8), (15, 6), (30, 8), (31, 7), (45, 5), (45.5, 7), (46, 10)):
        a.drops(beat, step(s), 0.26)
    for bar in range(12):
        t = bar * 4
        c = ch[bar // 2]
        b.note(bass, t, c[0], 0.6, 0.34)
        b.note(bass, t + 2, c[1] if c[1] < 56 else c[1] - 12, 0.6, 0.30)
        for beat in (1, 1.5, 3) if bar % 2 else (1, 3, 3.5):
            for m in c[1:]:
                b.note(pluck, t + beat, m, 0.3, 0.17, 0.5)
        for k in range(4):
            b.wood(t + k + 0.5, (660, 880, 740, 990)[(k + bar) % 4], 0.14)
            b.shake(t + k, 0.07)
        b.drops(t + 2.5, c[2] + 12, 0.28, 0.25)
    b.melody(MOTIF_4, 8, 5, glass, 0.8, 0.20, 0.5)
    b.melody(MOTIF_4, 40, 5, kalimba, 0.8, 0.36, 0.6)


# Name: (Funktion, BPM, Schlaege je Takt, Takte, Hallanteil, Hallzeit)
SONGS = {
    "menu": (song_menu, 60, 4, 8, 0.55, 2.6), "cell": (song_cell, 72, 3, 12, 0.6, 2.4),
    "creature": (song_creature, 86, 4, 12, 0.35, 1.5), "tribal": (song_tribal, 92, 4, 12, 0.32, 1.4),
    "civ": (song_civ, 98, 4, 12, 0.3, 1.3), "space": (song_space, 58, 4, 8, 0.7, 3.2),
    "editor": (song_editor, 90, 4, 12, 0.3, 1.2),
}


def finish_loop(track, wet, decay, target, path):
    buf = reverb(track.buf, MUSIC_SR, wet, decay, 0.4, circular=True)
    buf = one_pole(buf, MUSIC_SR, 45.0, True, True)
    buf = one_pole(buf, MUSIC_SR, 6500.0, False, True)
    knee = 3.2 * math.sqrt(sum(x * x for x in buf) / len(buf))
    buf = [knee * math.tanh(x / knee) for x in buf]  # zaehmt Trommelspitzen, gibt Obertoene
    mean = sum(buf) / len(buf)
    buf = level([x - mean for x in buf], MUSIC_SR, target, -3.0, False)
    write_wav(path, buf, MUSIC_SR, True)


def make_song(name, layer):
    fn, bpm, beats, bars, wet, decay = SONGS[name]
    a = Track(name + "/a", bpm, beats, bars)
    b = Track(name + "/b", bpm, beats, bars)
    fn(a, b)
    # Lautheit beider Ebenen gleich, das Mischverhaeltnis regelt AudioSynth.
    if layer == "a":
        finish_loop(a, wet, decay, -22.0, os.path.join(ROOT, "music", name + "_a.wav"))
    else:
        finish_loop(b, wet * 0.6, decay, -22.0, os.path.join(ROOT, "music", name + "_b.wav"))


def make_ambience():
    t = Track("ambience", 60, 4, 3)
    t.water(0.6, 220, 700, 3)
    t.water(0.25, 500, 1100, 2)
    for _ in range(14):
        t.drops(t.r.uniform(0, 12), t.r.uniform(62, 84), 0.10, 0.12)
    finish_loop(t, 0.3, 1.5, -26.0, os.path.join(ROOT, "music", "ambience_water.wav"))


def ride_land(t):  # Rundlaufender kleiner Motor, darunter Rollen
    beats = 60
    for i in range(beats):
        b = i * 8.0 / beats
        t.hit(b, 104 if i % 4 else 117, 0.10, 0.62 if i % 2 else 0.8, 0.06)
        t.put(b, damped(208 if i % 4 else 234, [(1, 1, 0.09), (2.0, 0.6, 0.06), (3.0, 0.25, 0.04)], 0.1, t.sr), 0.42)
    t.water(0.30, 380, 620, 4)


def ride_sea(t):  # Bugwelle: Rauschen im Takt der Duenung, Tropfen am Rumpf
    t.water(0.75, 280, 760, 4)
    t.water(0.35, 200, 420, 2)
    for i in range(22):
        t.drops(t.r.uniform(0, 8), t.r.uniform(66, 82), 0.13, 0.12)


def ride_air(t):  # Propeller: weicher Quintklang, vom Blattschlag geformt, dazu Fahrtwind
    n = len(t.buf)
    turns = 44
    for ratio, gain in ((1, 0.34), (2, 0.26), (3, 0.16), (4, 0.07)):
        cycles = round(146.83 * ratio * n / t.sr)
        t.buf = [x + gain * math.sin(2 * math.pi * cycles * i / n) * (0.55 + 0.45 * math.cos(2 * math.pi * turns * i / n)) for i, x in enumerate(t.buf)]
    t.water(0.42, 350, 900, 3)


def ride_wind(t):  # Wind um die Ohren, mit zwei ungleich langen Boeen
    t.water(0.8, 210, 560, 3)
    t.water(0.35, 380, 820, 2)


def hum(t, parts, sway):
    """Stehende Toene mit ganzen Schwingungen je Schleife. sway: wie oft jeder Ton in der Schleife atmet."""
    n = len(t.buf)
    for k, (f, gain) in enumerate(parts):
        cycles = round(f * n / t.sr)
        breath = sway + k % 3
        t.buf = [x + gain * math.sin(2 * math.pi * cycles * i / n) * (0.72 + 0.28 * math.cos(2 * math.pi * (breath * i / n + k * 0.31)))
                 for i, x in enumerate(t.buf)]


def ride_drive(t):  # Raumantrieb: warmer Quintklang aus dem Tonvorrat, leise schwebend, darueber Sternenstaub
    hum(t, ((146.83, 0.20), (220.0, 0.24), (293.66, 0.22), (295.2, 0.16), (440.0, 0.13), (587.33, 0.07), (880.0, 0.03)), 3)
    t.water(0.20, 420, 1000, 2)


def ride_hover(t):  # Ueber einem Planeten: derselbe Antrieb gedrosselt, Luft an der Huelle
    hum(t, ((220.0, 0.15), (293.66, 0.17), (295.2, 0.11), (440.0, 0.10), (587.33, 0.05)), 5)
    t.water(0.55, 260, 720, 3)


RIDES = {"ride_drive": ride_drive, "ride_hover": ride_hover, "ride_land": ride_land, "ride_sea": ride_sea, "ride_air": ride_air, "ride_wind": ride_wind}


def make_ride(name):
    t = Track(name, 120, 4, 2)  # 4 Sekunden
    RIDES[name](t)
    finish_loop(t, 0.12, 0.8, -26.0, os.path.join(ROOT, "music", name + ".wav"))


def run(job):
    kind, name, arg = job
    if kind == "sfx":
        make_sfx(name, arg)
    elif kind == "song":
        make_song(name, arg)
    elif kind == "ride":
        make_ride(name)
    else:
        make_ambience()
    return "%s %s" % (name, arg)


def main():
    jobs = [("song", n, layer) for n in SONGS for layer in "ab"] + [("ambience", "ambience", "")]
    jobs += [("ride", n, "") for n in RIDES]
    jobs += [("sfx", n, v) for n, spec in SFX.items() for v in range(spec[1])]
    if len(sys.argv) > 1:
        jobs = [j for j in jobs if j[1].startswith(tuple(sys.argv[1:]))]
    for folder in ("sfx", "music"):
        os.makedirs(os.path.join(ROOT, folder), exist_ok=True)
    with multiprocessing.Pool() as pool:
        for done in pool.imap_unordered(run, jobs):
            print("fertig:", done)


if __name__ == "__main__":
    main()
