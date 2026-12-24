"""Запасной шрифт для каомодзи: assets/fonts/NotoKaomoji-Regular.ttf.

В IBM Plex нет знаков вроде ￣▽￣. Берём их из семейства Noto (OFL 1.1), оставляем только ходовые для каомодзи
и складываем в один маленький файл. Имя своё: это изменённая сборка.

    python tools/fonts/build_kaomoji.py <папка с исходниками>

Исходники: github.com/google/fonts, ofl/<папка>. Их имена в папке — ключи SOURCES.
"""
import os
import sys
import tempfile

from fontTools import merge, subset
from fontTools.ttLib import TTFont
from fontTools.ttLib.scaleUpem import scale_upem
from fontTools.varLib import instancer

FAMILY = "Noto Kaomoji"
OUT = os.path.join(os.path.dirname(__file__), "..", "..", "assets", "fonts", "NotoKaomoji-Regular.ttf")


def span(a, b):
    return set(range(a, b + 1))


JP = (span(0x3000, 0x303F) | span(0x3041, 0x30FF) | span(0xFF01, 0xFF9F) | span(0xFFE0, 0xFFE6) | span(0x2190, 0x21FF)
      | span(0x2200, 0x22FF) | span(0x2500, 0x25FF) | span(0x2600, 0x266F) | span(0xFE30, 0xFE4F)
      | {ord(c) for c in "益皿彡口工人∀⌒＾´｀¬°ω※‥…"})
# Порядок важен: знак берётся из первого файла, где он есть.
SOURCES = [
    ("jp.ttf", JP),
    ("sans.ttf", {ord(c) for c in "ʔʕʖʘᴥᵔ‿⸝ˊˋ˘˙\u0361\u035c\u0300\u0301"}),
    ("sym2.ttf", {ord(c) for c in "◕◠◡◉◔⚆✖✧✪✿❀➜"}),
    ("math.ttf", {ord(c) for c in "≖⌐"}),
    ("kn.ttf", {ord(c) for c in "ಠಡಥರಸ೧"}),
]


def main(folder):
    seen, parts = set(), []
    with tempfile.TemporaryDirectory() as tmp:
        for name, wanted in SOURCES:
            font = TTFont(os.path.join(folder, name))
            take = (wanted & set(font.getBestCmap())) - seen
            seen |= take
            if "fvar" in font:
                font = instancer.instantiateVariableFont(font, {a.axisTag: a.defaultValue if a.axisTag != "wght" else 400
                                                                for a in font["fvar"].axes})
            opts = subset.Options()
            opts.drop_tables += ["GSUB", "GPOS", "GDEF", "BASE", "vhea", "vmtx", "VORG", "STAT", "MATH", "DSIG"]
            opts.hinting = False
            opts.notdef_outline = True
            cut = subset.Subsetter(opts)
            cut.populate(unicodes=take)
            cut.subset(font)
            scale_upem(font, 1000)
            path = os.path.join(tmp, name)
            font.save(path)
            parts.append(path)
        out = merge.Merger().merge(parts)
        # Высота строки — наибольшая по всей цепочке шрифтов: запасной не должен быть выше IBM Plex,
        # иначе раздвинутся все строки игры.
        out["hhea"].ascent = out["OS/2"].sTypoAscender = out["OS/2"].usWinAscent = 880
        out["hhea"].descent = out["OS/2"].sTypoDescender = -120
        out["OS/2"].usWinDescent = 120
        out["hhea"].lineGap = out["OS/2"].sTypoLineGap = 0
        out["name"].names = []
        for i, value in {0: "Copyright 2014-2021 Adobe (http://www.adobe.com/), with Reserved Font Name 'Source'; "
                            "Copyright 2022 The Noto Project Authors (https://github.com/notofonts)",
                         1: FAMILY, 2: "Regular", 3: FAMILY + " Regular", 4: FAMILY + " Regular", 6: "NotoKaomoji-Regular",
                         13: "This Font Software is licensed under the SIL Open Font License, Version 1.1.",
                         14: "https://openfontlicense.org"}.items():
            out["name"].setName(value, i, 3, 1, 0x409)
        out.save(OUT)
    print(len(seen), "знаков,", os.path.getsize(OUT) // 1024, "КБ")


main(sys.argv[1])
