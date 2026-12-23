"""Пропорции персонажа из экспорта VRoid: проверка по канону (`docs/art/characters-in-scenes.md`, «Канон пропорций»).

    & "C:\\Program Files\\Blender Foundation\\Blender 5.3\\5.3\\python\\bin\\python.exe" tools\\art\\vrm_proportions.py <файл.vrm> [<файл.vrm> ...]

Blender не запускается: VRM — это glTF (GLB), скрипт читает кости и вершины прямо из файла. Нужен только numpy,
поэтому запуск встроенным Python Blender. Замер идёт по модели в покое (T-поза), в метрах сцены.

Что меряется:
- рост — макушка по коже головы (без волос и шапки) над самой нижней точкой модели; в обуви сюда входит каблук,
  его отдельно показывает высота кости стопы;
- голова — от подбородка (нижняя точка кожи лица по средней линии) до макушки; «рост в головах» — главный признак
  стиля, канон `HEADS`;
- ширина лица — по коже лица;
- плечи, грудь, талия, бёдра — ширина сечения на высоте костей (рука, верх груди, поясница, бедро) по телу вместе
  с одеждой, без волос: VRoid вырезает кожу под одеждой, поэтому одетые модели сравниваются только по одежде
  (облегающая прибавляет около сантиметра);
- ноги — высота паха (кость бедра) от роста.

Ничего не пишет и не меняет.
"""

import json
import struct
import sys

import numpy as np

# Канон стиля: рост в головах (подбородок → макушка). Джейн — 7,6; взрослые ближе к верхней границе.
HEADS = (7.5, 7.8)


def load_glb(path: str) -> tuple[dict, bytes]:
    data = open(path, "rb").read()
    jlen = struct.unpack("<I", data[12:16])[0]
    doc = json.loads(data[20:20 + jlen])
    off = 20 + jlen
    blen = struct.unpack("<I", data[off:off + 4])[0]
    return doc, data[off + 8:off + 8 + blen]


def positions(doc: dict, binary: bytes, index: int) -> np.ndarray:
    acc = doc["accessors"][index]
    view = doc["bufferViews"][acc["bufferView"]]
    start = view.get("byteOffset", 0) + acc.get("byteOffset", 0)
    return np.frombuffer(binary, dtype=np.float32, count=acc["count"] * 3, offset=start).reshape(-1, 3)


def quat_matrix(q: list) -> np.ndarray:
    x, y, z, w = q
    return np.array([
        [1 - 2 * (y * y + z * z), 2 * (x * y - z * w), 2 * (x * z + y * w)],
        [2 * (x * y + z * w), 1 - 2 * (x * x + z * z), 2 * (y * z - x * w)],
        [2 * (x * z - y * w), 2 * (y * z + x * w), 1 - 2 * (x * x + y * y)],
    ])


def bone_positions(doc: dict) -> dict:
    nodes = doc["nodes"]
    parent = {c: i for i, n in enumerate(nodes) for c in n.get("children", [])}
    cache: dict = {}

    def world(i: int) -> np.ndarray:
        if i not in cache:
            n = nodes[i]
            m = np.eye(4)
            if "matrix" in n:
                m = np.array(n["matrix"]).reshape(4, 4).T
            else:
                m[:3, :3] = quat_matrix(n.get("rotation", [0, 0, 0, 1])) * np.array(n.get("scale", [1, 1, 1]))
                m[:3, 3] = n.get("translation", [0, 0, 0])
            cache[i] = world(parent[i]) @ m if i in parent else m
        return cache[i]

    return {n.get("name"): world(i)[:3, 3] for i, n in enumerate(nodes)}


def meshes_by_material(doc: dict, binary: bytes) -> dict:
    out: dict = {}
    for n in doc["nodes"]:
        if "mesh" not in n:
            continue
        for prim in doc["meshes"][n["mesh"]]["primitives"]:
            name = doc["materials"][prim["material"]]["name"] if "material" in prim else ""
            out.setdefault(name, []).append(positions(doc, binary, prim["attributes"]["POSITION"]))
    return {k: np.vstack(v) for k, v in out.items()}


def pick(groups: dict, *keys: str) -> np.ndarray:
    parts = [v for k, v in groups.items() if any(key in k for key in keys)]
    return np.vstack(parts) if parts else np.zeros((0, 3))


def section(verts: np.ndarray, y: float) -> float:
    # узкий срез по высоте; |x| < 0,25 отсекает руки в T-позе
    s = verts[(np.abs(verts[:, 1] - y) < 0.01) & (np.abs(verts[:, 0]) < 0.25)]
    return float(s[:, 0].max() - s[:, 0].min()) if len(s) else float("nan")


def measure(path: str) -> dict:
    doc, binary = load_glb(path)
    bones = bone_positions(doc)
    groups = meshes_by_material(doc, binary)
    face = pick(groups, "Face_00_SKIN")
    head_skin = np.vstack([face, pick(groups, "Body_00_SKIN")])
    head_skin = head_skin[(np.abs(head_skin[:, 0]) < 0.05) & (head_skin[:, 1] > bones["J_Bip_C_Neck"][1])]
    torso = np.vstack([v for k, v in groups.items() if "HAIR" not in k and "Face" not in k and "EYE" not in k])
    floor = float(np.vstack(list(groups.values()))[:, 1].min())
    top = float(head_skin[:, 1].max())
    chin = float(face[np.abs(face[:, 0]) < 0.01][:, 1].min())
    height = top - floor
    head = top - chin
    return {
        "рост, см": height * 100,
        "голова, см": head * 100,
        "рост в головах": height / head,
        "ширина лица, см": float(face[:, 0].max() - face[:, 0].min()) * 100,
        "плечи, см": section(torso, bones["J_Bip_L_UpperArm"][1]) * 100,
        "грудь, см": section(torso, bones["J_Bip_C_UpperChest"][1]) * 100,
        "талия, см": section(torso, bones["J_Bip_C_Spine"][1]) * 100,
        "бёдра, см": section(torso, bones["J_Bip_L_UpperLeg"][1]) * 100,
        "ноги (пах / рост)": (bones["J_Bip_L_UpperLeg"][1] - floor) / height,
        "кость стопы над полом, см": (bones["J_Bip_L_Foot"][1] - floor) * 100,
    }


def main(paths: list[str]) -> None:
    sys.stdout.reconfigure(encoding="utf-8")  # консоль Windows иначе пишет кириллицу в cp1251
    if not paths:
        print(__doc__)
        return
    rows = [(p.replace("\\", "/").split("/")[-1], measure(p)) for p in paths]
    keys = list(rows[0][1])
    width = max(len(k) for k in keys) + 2
    print("".ljust(width) + "".join(name[:22].rjust(24) for name, _ in rows))
    for k in keys:
        print(k.ljust(width) + "".join(f"{m[k]:24.2f}" for _, m in rows))
    for name, m in rows:
        h = m["рост в головах"]
        if not HEADS[0] <= h <= HEADS[1]:
            print(f"{name}: рост в головах {h:.2f} — вне канона {HEADS[0]}–{HEADS[1]}")


if __name__ == "__main__":
    main(sys.argv[1:])
