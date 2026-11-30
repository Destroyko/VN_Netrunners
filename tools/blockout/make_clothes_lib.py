"""Заготовка библиотеки одежды: assets/_source/props_library/clothes.blend (30.11.2026).

Одежда для обжитости комнат (футболки, пуловеры, штаны, фартук — отсылка к работе Джейн в кафе,
обувь) делается в отдельном файле, а не в сцене квартиры: симуляция ткани тяжёлая и раздувает файл,
а одна вещь нужна в нескольких местах. Вещи отмечаются как ассеты и ставятся в комнаты из браузера
ассетов (библиотека «VN Props»), как материалы палитры. Порядок работы — docs/art/blender-scenes.md,
«Библиотека одежды».

Скрипт создаёт файл, только если его нет: в готовой библиотеке уже лежит работа разработчика.
Каталоги дописываются всегда (недостающие строки), существующие не трогаются.

    & "C:\\Program Files\\Blender Foundation\\Blender 5.3\\blender.exe" -b --python tools\\blockout\\make_clothes_lib.py
"""

import os
import uuid

import bpy

ROOT = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
LIB = os.path.join(ROOT, "assets", "_source", "props_library")
BLEND = os.path.join(LIB, "clothes.blend")
PALETTE = os.path.join(ROOT, "assets", "_source", "palette_library", "palette_materials.blend")
CATS_FILE = os.path.join(LIB, "blender_assets.cats.txt")
_NS = uuid.UUID("8c1f2d6a-3e4b-4f5a-9b7c-1d2e3f4a5b6c")    # свой, не как у палитры: каталоги не совпадут

# Каталоги браузера ассетов и коллекции файла — одно и то же деление
CATALOGS = ["Одежда", "Одежда/Верх", "Одежда/Низ", "Одежда/Обувь", "Одежда/Аксессуары"]
COLLECTIONS = {"Одежда/Верх": "Одежда · верх", "Одежда/Низ": "Одежда · низ",
               "Одежда/Обувь": "Одежда · обувь", "Одежда/Аксессуары": "Одежда · аксессуары"}
PROXIES = "_опоры (столкновения)"   # пол и копии мебели, на которые ложится ткань; в рендер не идут

README = """Библиотека одежды (VN Props). Названия — как в русском интерфейсе Blender 5.3.

1. Вещь — отдельный объект у начала координат, имя cloth_<что>_<поза>: cloth_tshirt_folded,
   cloth_hoodie_chair, cloth_apron_hook, cloth_jeans_floor. Кладётся в коллекцию своего каталога.
2. Ткань: выкройка → Настройки физики → Ткань; опоры (пол, копия стула) → Настройки физики →
   Столкновение, в коллекции «_опоры (столкновения)». Нужная поза — модификатор «Ткань» → Применить
   (Ctrl+A): в библиотеке статичная модель.
3. Материал — палитра, семейство pal_fabric_* (уже в файле). Две футболки — одна модель в двух цветах.
4. Полигоны: после симуляции модификатор «Упростить» (режим «Свернуть») до 3–8 тыс. треугольников.
5. Правый клик по объекту → «Отметить как ассет», в браузере ассетов перетащить в каталог
   Одежда / Верх (Низ, Обувь, Аксессуары). Сохранить файл.
6. В квартире: браузер ассетов → библиотека VN Props → перетащить вещь в комнату, сменить материал.
Подробно: docs/art/blender-scenes.md, «Библиотека одежды».
"""


def cat_id(path):
    return str(uuid.uuid5(_NS, path))


def write_catalogs():
    lines = []
    if os.path.exists(CATS_FILE):
        with open(CATS_FILE, encoding="utf-8") as fh:
            lines = fh.read().splitlines()
    have = {ln.split(":")[0] for ln in lines if ln and not ln.startswith("#") and ":" in ln}
    if not lines:
        lines = ["# This is an Asset Catalog Definition file for Blender.", "#",
                 "# Empty lines and lines starting with `#` will be ignored.",
                 "# The first non-ignored line should be the version indicator.",
                 '# Other lines are of the format "UUID:catalog/path/for/assets:simple catalog name"',
                 "", "VERSION 1", ""]
    added = 0
    for path in CATALOGS:
        cid = cat_id(path)
        if cid not in have:
            lines.append("%s:%s:%s" % (cid, path, path.replace("/", "-")))
            added += 1
    with open(CATS_FILE, "w", encoding="utf-8", newline="\n") as fh:
        fh.write("\n".join(lines) + "\n")
    return added


def build():
    bpy.ops.wm.read_homefile(use_empty=True)
    sc = bpy.context.scene
    sc.unit_settings.system = "METRIC"
    root = sc.collection
    for name in COLLECTIONS.values():
        root.children.link(bpy.data.collections.new(name))
    prox = bpy.data.collections.new(PROXIES)
    prox.hide_render = True
    root.children.link(prox)

    # пол: на него падают брошенные вещи
    me = bpy.data.meshes.new("proxy_floor")
    me.from_pydata([(-1, -1, 0), (1, -1, 0), (1, 1, 0), (-1, 1, 0)], [], [(0, 1, 2, 3)])
    floor = bpy.data.objects.new("proxy_floor", me)
    prox.objects.link(floor)
    floor.modifiers.new("Collision", "COLLISION")

    # ткани палитры — сразу в файле, с фиктивным пользователем: не пропадут при сохранении
    with bpy.data.libraries.load(PALETTE, link=False) as (src, dst):
        dst.materials = [n for n in src.materials if n.startswith("pal_fabric_")]
    for m in dst.materials:
        if m is not None:
            m.asset_clear()                              # ассеты материалов — в VN Palette, не здесь
            m.use_fake_user = True                       # после asset_clear: он снимает и фиктивного пользователя

    txt = bpy.data.texts.new("README")
    txt.write(README)
    os.makedirs(LIB, exist_ok=True)
    bpy.ops.wm.save_as_mainfile(filepath=BLEND)
    return len([m for m in dst.materials if m])


def main():
    if os.path.exists(BLEND):
        print("[clothes_lib] %s уже есть — файл не трогаю" % BLEND)
        made = 0
    else:
        made = build()
        print("[clothes_lib] создан %s, тканей палитры: %d" % (BLEND, made))
    print("[clothes_lib] каталогов добавлено: %d" % write_catalogs())


main()
