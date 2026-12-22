"""Образцы «псевдоголоса» для диалогов (docs/art/sound-list.md, «Голос в диалогах»).

Звук считается с нуля, без чужих записей: гласная — импульсы голоса через резонаторы, согласная — шум.
Темп — как в игре: 40 букв в секунду. Запуск: python tools/audio/voice_samples.py
Результат — tools/out/voice/*.wav. Только стандартная библиотека.
"""
import array
import math
import random
import wave
from pathlib import Path

SR = 44100
CPS = 40.0
OUT = Path(__file__).resolve().parents[1] / "out" / "voice"
GAME = Path(__file__).resolve().parents[2] / "assets" / "audio"
FRAME = SR // 500  # ход управления: 2 мс

JANE = "Слушай, а давай я тебе свою флешку дам? У меня на ней последняя версия."
HERO = "Как-то неудобно. Я только заселился, а ты мне уже подарки делаешь."
THOUGHT = "А вот и моя комната."

# Резонансы гласных; йотированные приходят от «и».
VOWELS = {"а": (720, 1250, 2550), "о": (480, 880, 2500), "у": (330, 720, 2350), "э": (500, 1800, 2550),
          "и": (290, 2200, 2950), "ы": (330, 1550, 2450)}
IOTATED = {"я": "а", "ё": "о", "ю": "у", "е": "э"}
HISS = {"с": 6500, "з": 6000, "ц": 6500, "ш": 3300, "щ": 4200, "ж": 3000, "ч": 4000, "ф": 5000, "х": 1900}
STOPS = "птккбдг"
# Высота голоса, Гц; масштаб резонансов (короче горло — выше); высота «писка» для варианта 1.
VOICES = {"jane": (225.0, 1.17, 470.0), "hero": (122.0, 1.0, 235.0)}


def sentences_end(text, i):
    """Каким знаком кончается фраза, в которой стоит буква i, и сколько до него букв."""
    for j in range(i, len(text)):
        if text[j] in ".?!,":
            return text[j], j - i
    return ".", len(text) - i


def syllables(text, gap):
    """Слоги: момент гласной, не чаще одного за `gap` секунд — иначе речь превращается в дробь."""
    res, last = [], -1.0
    low = text.lower()
    for i, ch in enumerate(low):
        if ch not in VOWELS and ch not in IOTATED:
            continue
        t = i / CPS
        if t - last < gap and res:
            continue
        cons = low[i - 1] if i and low[i - 1].isalpha() else ""
        res.append({"t": t, "i": i, "ch": ch, "cons": cons})
        last = t
    for n, s in enumerate(res):
        nxt = res[n + 1] if n + 1 < len(res) else None
        between = low[s["i"]:nxt["i"]] if nxt else "."
        s["next"] = nxt["t"] if nxt else s["t"] + 0.17
        s["stop"] = any(c in ".?!," for c in between)
        s["mark"] = sentences_end(low, s["i"])[0]
    return res


def smooth(track, ms):
    k = 1.0 - math.exp(-(FRAME / SR) / (ms / 1000.0))
    y, out = track[0], []
    for v in track:
        y += k * (v - y)
        out.append(y)
    return out


def speak(text, who, rng, mumble=False):
    base, scale, _ = VOICES[who]
    syl = syllables(text, 0.15 if mumble else 0.12)
    frames = int((len(text) / CPS + 0.3) * SR / FRAME)
    f0, amp, hiss, hf = ([base] * frames, [0.0] * frames, [0.0] * frames, [4000.0] * frames)
    form = [[500.0] * frames, [1500.0] * frames, [2500.0] * frames]
    fr = lambda t: max(0, min(frames - 1, int(t * SR / FRAME)))
    start_of_phrase = 0.0
    for s in syl:
        length = min(s["next"] - s["t"], 0.2)
        voiced = length * (0.6 if s["stop"] else 0.97 if mumble else 0.72)
        # Фраза чуть сползает вниз, конец точки ниже, конец вопроса взлетает.
        fall = -1.3 * (s["t"] - start_of_phrase)
        a = fall + rng.uniform(-1.6, 1.6)
        b = a + rng.uniform(-0.8, 0.8)
        if s["stop"]:
            a, b = {"?": (a + 2.0, a + 7.0), ",": (a, a + 1.5)}.get(s["mark"], (a - 1.0, a - 3.5))
            start_of_phrase = s["next"]
        ch = s["ch"]
        target = VOWELS[IOTATED.get(ch, ch)]
        onset = VOWELS["и"] if ch in IOTATED else (
            (260, 1100, 2300) if s["cons"] in "мнбпв" and s["cons"] else (300, 1700, 2600))
        loud = rng.uniform(0.8, 1.0)
        first, last = fr(s["t"]), fr(s["t"] + voiced)
        for k in range(first, fr(s["next"] if not s["stop"] else s["t"] + voiced) + 1):
            p = min(1.0, (k - first) / max(1, last - first))
            f0[k] = base * 2 ** ((a + (b - a) * p) / 12)
            glide = min(1.0, p / 0.3)
            for n in range(3):
                form[n][k] = (onset[n] + (target[n] - onset[n]) * glide) * scale
            amp[k] = loud if k <= last else (0.35 if mumble else 0.0)
        if s["cons"] in HISS and s["cons"] and not mumble:
            for k in range(fr(s["t"] - 0.035), first + 2):
                hiss[k], hf[k] = 0.5, HISS[s["cons"]]
        elif s["cons"] in STOPS and s["cons"] and not mumble:
            for k in range(fr(s["t"] - 0.008), first + 1):
                hiss[k], hf[k] = 0.45, 2400
    amp, hiss = smooth(amp, 7), smooth(hiss, 4)
    form = [smooth(t, 9) for t in form]
    f0 = smooth(f0, 12)

    out = array.array("d", bytes(8 * frames * FRAME))
    noise = array.array("d", out)
    bw = (90, 110, 170, 260)
    st = [[0.0, 0.0] for _ in range(4)]
    n1 = n2 = 0.0
    phase = 0.0
    prev = 0.0
    for k in range(frames):
        coef = []
        for n in range(4):
            f = form[n][k] if n < 3 else 3600.0 * scale
            r = math.exp(-math.pi * bw[n] / SR)
            c, b = -r * r, 2 * r * math.cos(2 * math.pi * min(f, SR * 0.45) / SR)
            coef.append((1 - b - c, b, c))
        nr = math.exp(-math.pi * 1800 / SR)
        nb, nc = 2 * nr * math.cos(2 * math.pi * hf[k] / SR), -nr * nr
        step = f0[k] / SR
        for q in range(FRAME):
            phase += step
            if phase >= 1.0:
                phase -= 1.0
            # Голосовой импульс (Розенберг): открытие, закрытие, пауза; резонаторам нужна производная.
            if phase < 0.4:
                g = 0.5 * (1 - math.cos(math.pi * phase / 0.4))
            elif phase < 0.6:
                g = math.cos(math.pi * (phase - 0.4) / 0.4)
            else:
                g = 0.0
            x = (g - prev) * 6.0 + rng.uniform(-1, 1) * 0.012 * g
            prev = g
            x *= amp[k]
            for n in range(4):
                a, b, c = coef[n]
                y = a * x + b * st[n][0] + c * st[n][1]
                st[n][1], st[n][0] = st[n][0], y
                x = y
            w = rng.uniform(-1, 1) * hiss[k]
            v = w + nb * n1 + nc * n2
            n2, n1 = n1, v
            out[k * FRAME + q] = x
            noise[k * FRAME + q] = v
    if mumble:
        return lowpass(out, 1500 if who == "jane" else 1100)
    # Согласные — заметная доля от голоса, иначе остаются одни гласные.
    share = 0.3 * max(map(abs, out)) / (max(map(abs, noise)) or 1.0)
    return array.array("d", (a + b * share for a, b in zip(out, noise)))


def beeps(text, who, rng):
    """Вариант 1: короткая нота на каждую третью букву, знаки и пробелы молчат."""
    _, _, tone = VOICES[who]
    out = array.array("d", bytes(8 * int((len(text) / CPS + 0.3) * SR)))
    count = 0
    for i, ch in enumerate(text):
        if not ch.isalpha():
            continue
        count += 1
        if count % 3 != 1:
            continue
        mark, left = sentences_end(text, i)
        shift = rng.choice((-2, -1, 0, 0, 1, 2))
        if left < 5:
            shift += {"?": 5, ",": 1}.get(mark, -3)
        f = tone * 2 ** (shift / 12)
        begin, size = int(i / CPS * SR), int(0.055 * SR)
        for q in range(size):
            p = q / size
            env = min(1.0, q / (0.004 * SR)) * (1 - p) ** 1.5
            w = 2 * math.pi * f * q / SR
            out[begin + q] += env * (math.sin(w) + 0.35 * math.sin(2 * w) + 0.18 * math.sin(3 * w))
    return out


def taps(text, who, rng):
    """Без голоса: мягкий глухой стук на каждую четвёртую букву, у всех одинаковый."""
    out = array.array("d", bytes(8 * int((len(text) / CPS + 0.3) * SR)))
    letters = [i for i, ch in enumerate(text) if ch.isalpha()][::4]
    for i in letters:
        f, loud = 330 * 2 ** (rng.uniform(-1.5, 1.5) / 12), rng.uniform(0.75, 1.0)
        begin = int(i / CPS * SR)
        for q, v in enumerate(tap(f, rng)):
            out[begin + q] += loud * v
    return lowpass(out, 1400)


def tap(f, rng, seconds=0.04):
    out = array.array("d")
    for q in range(int(seconds * SR)):
        t = q / SR
        env = min(1.0, t / 0.003) * math.exp(-t / 0.009)
        out.append(env * (math.sin(2 * math.pi * f * t) + 0.25 * rng.uniform(-1, 1)))
    return out


def ui_click():
    """Щелчок интерфейса: суше и вдвое с лишним выше стука, в два касания — «тк-тик», как кнопка мыши."""
    rng = random.Random(11)
    out = array.array("d", bytes(8 * int(0.09 * SR)))
    for begin, f, loud, fade in ((0.0, 820, 1.0, 0.0055), (0.03, 1230, 0.55, 0.0045)):
        first = int(begin * SR)
        for q in range(len(out) - first):
            t = q / SR
            env = min(1.0, t / 0.0012) * math.exp(-t / fade)
            out[first + q] += loud * env * (math.sin(2 * math.pi * f * t) + 0.35 * rng.uniform(-1, 1))
    return lowpass(out, 4200)


def save_game_tap():
    """Один стук для игры (DialogueTypingSound): высоту и громкость меняет уже игра."""
    # Пик 0,26 — как у образца, который выбрал разработчик.
    save_game("sfx_text_tick.wav", lowpass(tap(330, random.Random(7), 0.07), 1400), 0.26)


def save_game(name, x, peak):
    GAME.mkdir(parents=True, exist_ok=True)
    top = max(map(abs, x))
    pcm = array.array("h", (int(32767 * peak * v / top) for v in x))
    with wave.open(str(GAME / name), "wb") as f:
        f.setnchannels(1)
        f.setsampwidth(2)
        f.setframerate(SR)
        f.writeframes(pcm.tobytes())


def lowpass(x, cut):
    k = 1 - math.exp(-2 * math.pi * cut / SR)
    y = z = 0.0
    out = array.array("d")
    for v in x:
        y += k * (v - y)
        z += k * (y - z)
        out.append(z)
    return out


def level(x, target):
    """Одинаковая громкость у всех: по среднему уровню звучащих мест."""
    top = max(abs(v) for v in x)
    loud = [v * v for v in x if abs(v) > top * 0.02]
    rms = math.sqrt(sum(loud) / len(loud))
    return array.array("d", (v * target / rms for v in x))


def save(name, parts):
    pcm = array.array("h", bytes(2 * int(0.25 * SR)))
    peak = 0.0
    for part in parts:
        for v in part:
            peak = max(peak, abs(v))
            pcm.append(int(32000 * math.tanh(v)))
        pcm.extend([0] * int(0.55 * SR))
    with wave.open(str(OUT / name), "wb") as f:
        f.setnchannels(1)
        f.setsampwidth(2)
        f.setframerate(SR)
        f.writeframes(pcm.tobytes())
    print(name, "%.1f с" % (len(pcm) / SR), "пик %.2f" % peak)


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    save_game_tap()
    # Разработчик, 22.12.2026: щелчок на 15% тише первого варианта (был пик 0,3).
    save_game("sfx_ui_click.wav", ui_click(), 0.3 * 0.85)
    kinds = {
        "voice_1_beeps.wav": beeps,
        "voice_2_syllables.wav": speak,
        "voice_3_mumble.wav": lambda t, w, r: speak(t, w, r, True),
        "voice_4_soft_taps.wav": taps,
    }
    for name, make in kinds.items():
        rng = random.Random(7)
        gain = 0.45 if make is taps else 1.0
        save(name, [
            level(make(JANE, "jane", rng), 0.16 * gain),
            level(make(HERO, "hero", rng), 0.16 * gain),
            # Мысль: тот же голос, глуше и тише.
            level(lowpass(make(THOUGHT, "hero", rng), 900), 0.07 * gain),
        ])


if __name__ == "__main__":
    main()
