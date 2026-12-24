"""Варианты звуков главы 1 на выбор (docs/art/sound-list.md). Номер звука — из списка, буква — вариант.

Всё считается с нуля, без чужих записей. Запуск: python tools/audio/sfx_samples.py [номер…]
Результат — tools/out/sfx/*.wav. Только стандартная библиотека. В игру отсюда ничего не попадает.
"""
import array
import math
import random
import sys
import wave
from pathlib import Path

SR = 44100
OUT = Path(__file__).resolve().parents[1] / "out" / "sfx"
TAU = 2 * math.pi


# --- Кирпичи -----------------------------------------------------------------

def silence(seconds):
    return array.array("d", bytes(8 * int(seconds * SR)))


def mix(out, x, at=0.0, gain=1.0):
    first = int(at * SR)
    if first + len(x) > len(out):
        out.extend([0.0] * (first + len(x) - len(out)))
    for i, v in enumerate(x):
        out[first + i] += v * gain
    return out


def noise(seconds, rng):
    return array.array("d", (rng.uniform(-1, 1) for _ in range(int(seconds * SR))))


def lowpass(x, cut):
    k = 1 - math.exp(-TAU * cut / SR)
    y = z = 0.0
    out = array.array("d")
    for v in x:
        y += k * (v - y)
        z += k * (y - z)
        out.append(z)
    return out


def highpass(x, cut):
    low = lowpass(x, cut)
    return array.array("d", (a - b for a, b in zip(x, low)))


def band(x, f, q):
    """Полоса вокруг f: резонанс корпуса, двери, трубы."""
    w = TAU * f / SR
    alpha = math.sin(w) / (2 * q)
    a0 = 1 + alpha
    b0, a1, a2 = alpha / a0, -2 * math.cos(w) / a0, (1 - alpha) / a0
    x1 = x2 = y1 = y2 = 0.0
    out = array.array("d")
    for v in x:
        y = b0 * (v - x2) - a1 * y1 - a2 * y2
        x2, x1, y2, y1 = x1, v, y1, y
        out.append(y)
    return out


def shape(x, env):
    return array.array("d", (v * env(i / SR) for i, v in enumerate(x)))


def unit(x):
    top = max(map(abs, x)) or 1.0
    return array.array("d", (v / top for v in x))


def hit(modes, seconds, attack=0.001):
    """Удар: сумма затухающих мод [(частота, громкость, затухание)]."""
    out = silence(seconds)
    for f, loud, fade in modes:
        for i in range(len(out)):
            t = i / SR
            out[i] += loud * min(1.0, t / attack) * math.exp(-t / fade) * math.sin(TAU * f * t)
    return out


def note(f, seconds, fade, partials=((1, 1.0),), attack=0.006):
    return hit([(f * k, g, fade / (1 + 0.5 * (k - 1))) for k, g in partials], seconds, attack)


def room(x, wet=0.18, size=1.0):
    """Маленькая комната: несколько ранних отражений, чтобы звук не висел в пустоте."""
    out = array.array("d", x)
    out.extend([0.0] * int(0.2 * SR))
    damp = lowpass(x, 3000)
    for ms, g in ((11, 0.8), (19, 0.65), (31, 0.5), (47, 0.36), (71, 0.24), (103, 0.15)):
        mix(out, damp, ms * size / 1000, g * wet)
    return out


def click(f, rng, fade=0.004, grit=0.5):
    n = shape(noise(0.03, rng), lambda t: math.exp(-t / fade))
    return unit(mix(hit([(f, 1.0, fade)], 0.03, 0.0005), n, 0, grit))


def loop(x, cross):
    """Склейка фона по кругу: хвост вплывает в начало."""
    n = int(cross * SR)
    body = array.array("d", x[:len(x) - n])
    for i in range(n):
        p = i / n
        body[i] = body[i] * math.sqrt(p) + x[len(x) - n + i] * math.sqrt(1 - p)
    return body


def midi(n):
    return 440.0 * 2 ** ((n - 69) / 12)


def melody(notes, fade, partials, attack=0.006, tail=0.9):
    """[(момент, нота)] с одним тембром."""
    out = silence(0.05)
    for at, n in notes:
        mix(out, note(midi(n), tail, fade, partials, attack), at)
    return out


SOFT = ((1, 1.0), (2, 0.18), (3, 0.05))
GLASS = ((1, 1.0), (2.76, 0.25), (5.4, 0.08))
WOOD = ((1, 1.0), (4, 0.3))
PLUCK = ((1, 1.0), (2, 0.5), (3, 0.25), (4, 0.12))


# --- 2. Клавиши ----------------------------------------------------------------

def keys(rng, low, fade, dull, up):
    """Образец — набранная строка: у каждой клавиши чуть свой тон, пробел ниже, ввод громче."""
    out = silence(0.1)
    t = 0.1
    for ch in "connect 10.0.4.17\n":
        f = low * rng.uniform(0.88, 1.14) * (0.65 if ch in " \n" else 1.0)
        loud = rng.uniform(0.7, 1.0) * (1.3 if ch == "\n" else 1.0)
        press = unit(mix(click(f, rng, fade, 0.8), hit([(f * 0.23, 0.6, fade * 2.5)], 0.05)))
        mix(out, press, t, loud)
        mix(out, click(f * 1.5, rng, fade * 0.6, 0.7), t + rng.uniform(0.06, 0.085), loud * up)
        t += rng.uniform(0.1, 0.17) + (0.12 if ch in " t" else 0.0)
    return room(lowpass(out, dull), 0.1, 0.5)


# --- 3, 4, 5. Компьютер ----------------------------------------------------------

def fan(seconds, rng, speed, air=700, motor=0.0, base=52.0):
    """Вентилятор: шум воздуха и гул мотора; speed(t) от 0 до 1 — обороты."""
    n = lowpass(noise(seconds, rng), air)
    low = band(noise(seconds, rng), 118, 3)
    n, low = unit(n), unit(low)
    out = array.array("d")
    phase = 0.0
    for i in range(len(n)):
        t = i / SR
        s = speed(t)
        phase += TAU * base * (0.15 + 0.85 * s) / SR
        hum = math.sin(phase) + 0.5 * math.sin(2 * phase) + 0.22 * math.sin(4.02 * phase)
        out.append(s * s * (0.55 * n[i] + 0.35 * low[i]) + s * motor * hum)
    return out


def switch(rng, f=900):
    out = mix(click(f, rng, 0.005, 0.8), hit([(170, 0.7, 0.018)], 0.09))
    return mix(out, click(f * 1.35, rng, 0.003, 0.7), 0.075, 0.45)


def pc_start(rng, motor, disk):
    up = lambda t: 0.0 if t < 0.25 else (1 - math.exp(-(t - 0.25) / 0.75)) * (1 + 0.25 * math.exp(-((t - 1.5) / 0.5) ** 2))
    out = fan(3.4, rng, up, 900, motor, 58)
    out = shape(out, lambda t: 0.5 * min(1.0, max(0.0, (3.4 - t) / 0.7)))
    mix(out, room(switch(rng)), 0.05, 0.85)
    for _ in range(disk):
        mix(out, click(rng.uniform(420, 620), rng, 0.006, 0.4), rng.uniform(1.1, 2.7), rng.uniform(0.06, 0.16))
    return out


def pc_stop(rng, motor, knock):
    down = lambda t: math.exp(-max(0.0, t - 0.1) / 0.55)
    out = shape(fan(2.2, rng, down, 800, motor, 58), lambda t: 0.5 * min(1.0, (2.2 - t) / 0.5, t / 0.02))
    if knock:
        mix(out, room(switch(rng, 700)), 0.06, 0.7)
    return out


def hum(rng, air, motor, base):
    slow = rng.uniform(0, TAU)
    wobble = lambda t: 0.97 + 0.03 * math.sin(TAU * 0.21 * t + slow)
    return loop(fan(13.0, rng, wobble, air, motor, base), 1.0)


# --- 6, 8. Сигналы -----------------------------------------------------------------

def beep(f, seconds, square):
    out = array.array("d")
    for i in range(int(seconds * SR)):
        t = i / SR
        env = min(1.0, t / 0.004, (seconds - t) / 0.012)
        w = TAU * f * t
        out.append(env * (math.sin(w) + square * (math.sin(3 * w) / 3 + math.sin(5 * w) / 5)))
    return room(lowpass(out, 5000), 0.12)


def error(kind):
    if kind == "thud":
        return room(lowpass(hit([(196, 1, 0.09), (147, 0.8, 0.12), (392, 0.2, 0.04)], 0.5, 0.004), 1200))
    if kind == "two":
        return room(lowpass(melody([(0, 55), (0.13, 50)], 0.11, PLUCK, 0.004, 0.5), 1300))
    return room(lowpass(mix(beep(155, 0.2, 0.9), beep(164, 0.2, 0.7)), 900))


# --- 9. Папка ------------------------------------------------------------------------

def folder(kind, rng):
    if kind == "tuk":
        return room(lowpass(hit([(410, 1, 0.014), (640, 0.4, 0.008)], 0.1, 0.0015), 2000), 0.15, 0.6)
    if kind == "rustle":
        n = highpass(lowpass(noise(0.14, rng), 4200), 900)
        return unit(shape(n, lambda t: math.sin(math.pi * min(1, t / 0.14)) ** 2 * (0.6 + 0.4 * math.sin(TAU * 38 * t))))
    out = array.array("d")
    phase = 0.0
    for i in range(int(0.09 * SR)):
        t = i / SR
        phase += TAU * (330 + 420 * min(1, t / 0.05)) / SR
        out.append(min(1, t / 0.004) * math.exp(-t / 0.022) * math.sin(phase))
    return room(out, 0.12, 0.5)


# --- 13. Звонок ------------------------------------------------------------------------

def ring(notes, partials, fade, period):
    out = silence(2 * period)
    for start in (0.0, period):
        mix(out, melody(notes, fade, partials, 0.004, 0.7), start + 0.05)
        for buzz in (0.0, 0.55):
            for i in range(int(0.4 * SR)):
                t = i / SR
                env = min(1.0, t / 0.03, (0.4 - t) / 0.04)
                v = math.sin(TAU * 158 * t) + 0.5 * math.sin(TAU * 316 * t)
                out[int((start + 0.05 + buzz) * SR) + i] += 0.16 * env * v
    return lowpass(out, 6500)


# --- 14, 15, 16. Вещи --------------------------------------------------------------------

def knock(rng, f, gaps, dull):
    out = silence(0.05)
    t = 0.05
    for i, gap in enumerate(gaps):
        k = rng.uniform(0.95, 1.05)
        body = hit([(f * k, 1, 0.05), (f * 1.62 * k, 0.6, 0.032), (f * 2.7 * k, 0.35, 0.018), (f * 4.9, 0.15, 0.008)], 0.3)
        mix(body, shape(noise(0.02, rng), lambda s: math.exp(-s / 0.003)), 0, 0.35)
        mix(out, body, t, (0.85, 1.0, 0.9)[i % 3])
        t += gap
    return room(lowpass(out, dull), 0.35, 1.4)


def door(rng, heavy):
    out = silence(0.1)
    for at, f, g in ((0.0, 1500, 0.3), (0.06, 1050, 0.4), (0.13, 1900, 0.2)):
        mix(out, click(f, rng, 0.005, 0.4), at, g)
    swing = shape(lowpass(noise(0.4, rng), 500), lambda t: math.sin(math.pi * min(1, t / 0.4)))
    mix(out, unit(swing), 0.15, 0.09)
    shut = hit([(82 * heavy, 1, 0.07), (150 * heavy, 0.7, 0.05), (310, 0.3, 0.025)], 0.35)
    mix(out, unit(shut), 0.52, 0.85)
    mix(out, click(1250, rng, 0.006, 0.6), 0.535, 0.4)
    return room(lowpass(out, 3800), 0.3, 1.2)


def usb(rng, f, second):
    out = silence(0.05)
    scrape = shape(highpass(noise(0.07, rng), 2500), lambda t: t / 0.07)
    mix(out, unit(scrape), 0.0, 0.15)
    mix(out, click(f, rng, 0.004, 0.6), 0.075, 1.0)
    mix(out, hit([(f * 0.28, 0.5, 0.012)], 0.06), 0.075)
    if second:
        mix(out, click(f * 1.4, rng, 0.003, 0.5), 0.12, 0.5)
    return room(lowpass(out, 6000), 0.15, 0.5)


# --- 17. Тревога --------------------------------------------------------------------------

def alarm(kind):
    """Образец — три импульса, как три вспышки рамки."""
    out = silence(0.05)
    for n in range(3):
        if kind == "pulse":
            one = hit([(62, 1, 0.22), (124, 0.5, 0.14), (186, 0.2, 0.08)], 0.7, 0.012)
        elif kind == "horn":
            one = lowpass(shape(beep(116, 0.42, 1.0), lambda t: math.sin(math.pi * min(1, t / 0.5))), 700)
        else:
            one = mix(hit([(55, 1, 0.12)], 0.5, 0.005), hit([(58, 0.8, 0.16)], 0.5, 0.005), 0.17)
        mix(out, unit(one), 0.05 + n * 1.0)
    return out


# --- 19, 21. Фон ----------------------------------------------------------------------------

def night(rng, cars, crickets):
    seconds = 17.0
    out = unit(lowpass(noise(seconds, rng), 160))
    out = array.array("d", (0.35 * v for v in out))
    for at, width, loud in cars:
        car = unit(lowpass(noise(seconds, rng), 420))
        mix(out, shape(car, lambda t: math.exp(-((t - at) / width) ** 2)), 0, loud)
    if crickets:
        for i in range(len(out)):
            t = i / SR
            chirp = max(0.0, math.sin(TAU * 0.9 * t)) ** 6 * max(0.0, math.sin(TAU * 27 * t))
            out[i] += 0.018 * chirp * math.sin(TAU * 4100 * t)
    return loop(out, 1.5)


def ward(rng, f, seconds_between):
    count = 8
    out = silence(count * seconds_between)
    hiss = lowpass(noise(count * seconds_between + 1.0, rng), 350)
    mix(out, loop(unit(hiss), 1.0), 0, 0.16)
    for n in range(count):
        blip = lowpass(shape(note(f, 0.13, 9.0, SOFT, 0.008), lambda t: min(1.0, (0.13 - t) / 0.03)), 2600)
        mix(out, blip, 0.2 + n * seconds_between, 0.5)
    return out


# --- Список: номер → [(буква, пик, звук)] ------------------------------------------------------

def variants():
    r = lambda n: random.Random(n)
    return {
        "02": [("a", 0.22, lambda: keys(r(1), 1500, 0.0045, 2600, 0.25)),
               ("b", 0.24, lambda: keys(r(2), 2300, 0.0035, 5200, 0.4)),
               ("c", 0.26, lambda: keys(r(3), 1050, 0.008, 3600, 0.55))],
        "03": [("a", 0.45, lambda: pc_start(r(4), 0.05, 0)),
               ("b", 0.45, lambda: pc_start(r(5), 0.22, 0)),
               ("c", 0.45, lambda: pc_start(r(6), 0.12, 16))],
        "04": [("a", 0.12, lambda: hum(r(7), 420, 0.02, 52)),
               ("b", 0.12, lambda: hum(r(8), 700, 0.12, 60)),
               ("c", 0.12, lambda: hum(r(9), 230, 0.2, 48))],
        "05": [("a", 0.38, lambda: pc_stop(r(10), 0.05, False)),
               ("b", 0.38, lambda: pc_stop(r(11), 0.2, True))],
        "06": [("a", 0.16, lambda: beep(880, 0.12, 0.3)),
               ("b", 0.14, lambda: beep(1040, 0.16, 0.9)),
               ("c", 0.18, lambda: beep(660, 0.1, 0.0))],
        "07": [("a", 0.3, lambda: room(melody([(0, 67), (0.16, 72), (0.34, 76)], 0.5, SOFT, 0.02, 1.8), 0.25, 1.5)),
               ("b", 0.3, lambda: room(melody([(0, 72), (0.2, 79)], 0.45, GLASS, 0.006, 1.7), 0.25, 1.5)),
               ("c", 0.3, lambda: room(melody([(0, 62), (0.14, 69), (0.28, 66)], 0.55, PLUCK, 0.01, 1.8), 0.25, 1.5))],
        "08": [("a", 0.36, lambda: error("thud")), ("b", 0.32, lambda: error("two")), ("c", 0.26, lambda: error("buzz"))],
        "09": [("a", 0.24, lambda: folder("tuk", r(12))), ("b", 0.15, lambda: folder("rustle", r(13))),
               ("c", 0.2, lambda: folder("pop", r(14)))],
        "10": [("a", 0.28, lambda: room(melody([(0, 76), (0.1, 81)], 0.16, SOFT))),
               ("b", 0.28, lambda: room(melody([(0, 72), (0.11, 79)], 0.12, WOOD, 0.002))),
               ("c", 0.26, lambda: room(melody([(0, 79), (0.085, 84)], 0.22, GLASS, 0.003)))],
        "11": [("a", 0.26, lambda: room(melody([(0, 69)], 0.4, SOFT, 0.015, 1.4), 0.25, 1.4)),
               ("b", 0.26, lambda: room(melody([(0, 74)], 0.35, GLASS, 0.004, 1.4), 0.25, 1.4)),
               ("c", 0.26, lambda: room(melody([(0, 64), (0.0, 71)], 0.3, PLUCK, 0.006, 1.2), 0.25, 1.4))],
        "13": [("a", 0.36, lambda: ring([(0, 76), (0.16, 79), (0.32, 83), (0.56, 79), (0.72, 76)], SOFT, 0.16, 2.0)),
               ("b", 0.36, lambda: ring([(0, 72), (0.2, 76), (0.4, 79), (0.6, 76), (0.8, 81), (1.0, 79)], WOOD, 0.14, 2.2)),
               ("c", 0.34, lambda: ring([(0, 81), (0.12, 81), (0.36, 76), (0.6, 78), (0.72, 78)], GLASS, 0.2, 2.0))],
        "14": [("a", 0.5, lambda: knock(r(15), 175, (0.24, 0.24, 0), 1900)),
               ("b", 0.5, lambda: knock(r(16), 240, (0.19, 0.2, 0), 3200)),
               ("c", 0.42, lambda: knock(r(17), 140, (0.3, 0.27, 0), 1200))],
        "15": [("a", 0.38, lambda: door(r(18), 1.0)), ("b", 0.38, lambda: door(r(19), 1.45))],
        "16": [("a", 0.3, lambda: usb(r(20), 1700, True)), ("b", 0.3, lambda: usb(r(21), 1150, False))],
        "17": [("a", 0.5, lambda: alarm("pulse")), ("b", 0.4, lambda: alarm("horn")), ("c", 0.5, lambda: alarm("heart"))],
        "19": [("a", 0.12, lambda: night(r(22), ((5, 1.8, 0.3), (11.5, 2.2, 0.22)), False)),
               ("b", 0.12, lambda: night(r(23), ((7, 2.4, 0.22),), True))],
        "21": [("a", 0.16, lambda: ward(r(24), 760, 1.25)), ("b", 0.16, lambda: ward(r(25), 980, 1.05))],
    }


def save(name, x, peak):
    pcm = array.array("h", (int(32767 * peak * v) for v in unit(x)))
    with wave.open(str(OUT / name), "wb") as f:
        f.setnchannels(1)
        f.setsampwidth(2)
        f.setframerate(SR)
        f.writeframes(pcm.tobytes())
    print(name, "%.2f с" % (len(pcm) / SR))


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    for number, items in variants().items():
        if sys.argv[1:] and number not in sys.argv[1:]:
            continue
        for letter, peak, make in items:
            save("%s%s.wav" % (number, letter), make(), peak)


if __name__ == "__main__":
    main()
