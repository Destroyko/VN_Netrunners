import bpy, sys, os, numpy as np
a = sys.argv[sys.argv.index("--") + 1:]
light_dir, albedo_dir, gain, cool, outp = a[0], a[1], float(a[2]), float(a[3]), a[4]
winb = float(a[5]) if len(a) > 5 else 1.0
def load(p):
    im = bpy.data.images.load(p); w, h = im.size
    return np.array(im.pixels[:], dtype=np.float32).reshape(h, w, 4), w, h
al, w, h = load(albedo_dir + "/albedo.exr"); li, _, _ = load(light_dir + "/light.exr")
import os as _o; light = li[..., :3] / float(_o.environ.get("BASE", "0.8"))
# на краю светящегося предмета (экран) деление (кадр − свечение) / цвет даёт отрицательный свет — чёрные
# точки рамкой вокруг картинки: такой пиксель берёт наибольший свет соседей
# отрицательным бывает и один канал при положительных остальных — цветные точки по краю экрана (21.12.2026)
bad_ = light.min(axis=2, keepdims=True) < 0
if bad_.any():
    nb_ = np.max([np.roll(np.roll(light, dy, 0), dx, 1) for dy in (-1, 0, 1) for dx in (-1, 0, 1)], axis=0)
    light = np.where(bad_, np.maximum(nb_, 0), light)
import os
if os.environ.get("WB"):
    # баланс белого света: множители каналов, нормированные по яркости
    wb = np.array([float(v) for v in os.environ["WB"].split(",")], np.float32)
    light = light * (wb / (wb @ np.array([0.2126, 0.7152, 0.0722], np.float32)))
mask = li[..., 3:4] > 0.5
JM = os.environ.get("JANEMODE", "")
if JM and not any(os.path.exists(albedo_dir + f) for f in ("/janemask_h.exr", "/janemask.exr")):
    raise SystemExit("JANEMODE=" + JM + ": нет маски персонажа в " + albedo_dir)   # молча вышел бы вариант Б
if JM:
    # свет на персонаже: B — как есть (Cycles); A — форма из прохода cel, сила и цвет — средние Cycles по персонажу;
    # V — свет Cycles, сведённый к тонам cel: цвет сглажен, яркость ступенями вокруг средней
    if os.path.exists(albedo_dir + "/janemask_h.exr"):
        # маска из рендера персонажа с вырезом вместо остального: учтены прозрачность его текстур и заслоняющее
        jm = np.clip(load(albedo_dir + "/janemask_h.exr")[0][..., 3:4], 0, 1)
    else:
        jm = np.clip(load(albedo_dir + "/janemask.exr")[0][..., :1], 0, 1)
    Y = np.array([0.2126, 0.7152, 0.0722], np.float32)
    def bx(x, r):
        for _ in range(2):
            for ax in (0, 1):
                c = np.cumsum(np.pad(x, [(r + 1, r) if i == ax else (0, 0) for i in range(x.ndim)], mode="edge"), axis=ax)
                x = (np.take(c, range(2 * r + 1, c.shape[ax]), axis=ax) - np.take(c, range(0, c.shape[ax] - 2 * r - 1), axis=ax)) / (2 * r + 1)
        return x
    sw = jm.sum() + 1e-6
    meanc = (light * jm).sum(axis=(0, 1)) / sw          # средний свет на персонаже, цвет и сила
    lum = (light @ Y)[..., None]
    meanl = float((lum * jm).sum() / sw)
    if JM == "S":
        # раздельно, как в аниме-играх: кожа — cel (А), одежда и волосы — объём Cycles со сжатым контрастом
        cel, _, _ = load(albedo_dir + "/cel.exr")
        ratio = (cel[..., :3] @ Y)[..., None] / np.maximum(al[..., :3] @ Y, 0.01)[..., None]
        ratio = ratio / (float((ratio * jm).sum() / sw) + 1e-6)
        tint_ = float(os.environ.get("JTINT", "1"))
        chroma_ = meanc / (float(meanc @ Y) + 1e-6)
        lA = (1 + (chroma_ - 1) * tint_) * meanl * ratio
        lb = bx(lum * jm, 1) / np.maximum(bx(jm, 1), 1e-6)
        lB = (1 + (chroma_ - 1) * tint_) * meanl * np.power(np.clip(lb / meanl, 1e-3, None), float(os.environ.get("JSOFT", "0.5")))
        # кожа — по цвету прохода цветов (проба: тёплый светлый тон); в рабочем — маской материалов SKIN
        c = al[..., :3]
        sk = ((c[..., 0] > 0.45) & (c[..., 1] > 0.3) & (c[..., 0] > c[..., 1] * 1.1) & (c[..., 1] > c[..., 2] * 1.02))[..., None].astype(np.float32)
        sk = bx(sk, 1) * jm
        lj = lA * sk + lB * (1 - sk)
    elif JM == "A":
        cel, _, _ = load(albedo_dir + "/cel.exr")
        alY = (al[..., :3] @ Y)[..., None]
        ratio = (cel[..., :3] @ Y)[..., None] / np.maximum(alY, 0.01)
        # на краю силуэта проходы cel и цветов сглажены по-разному, и деление давало светлую кромку:
        # в полосе по краю — медианный свет, редкие выбросы внутри срезаются
        med = float(np.median(ratio[jm[..., 0] > 0.9]))
        core = (jm > 0.99).astype(np.float32)
        er = int(os.environ.get("JEDGE", "2"))
        for _ in range(er):
            core = np.minimum(core, np.minimum(np.roll(core, 1, 0), np.roll(core, -1, 0)))
            core = np.minimum(core, np.minimum(np.roll(core, 1, 1), np.roll(core, -1, 1)))
        # в полосе берётся меньшее из медианы и своего: у обводки (тёмной в cel, но не в проходе цветов) свой
        # свет почти ноль, а медиана зажигала её светлой кромкой по силуэту (разработчик, 18.12.2026)
        ratio = np.clip(ratio, 0.0, 3.0 * med) * core + np.minimum(ratio, med) * (1 - core)
        if os.environ.get("JCEL"):
            # проба: контраст теней из прохода cel (степень от средней), 1 — как есть
            ratio = np.power(np.clip(ratio / med, 1e-3, None), float(os.environ["JCEL"])) * med
        if os.environ.get("JHAIRF"):
            # тёмные материалы персонажа (волосы) в тени cel уходили почти в ноль, а с JCEL — в квадрат: волосы
            # чёрные как смоль (разработчик, 21.12.2026). Им тень не глубже доли JHAIRF от средней
            dark_ = (alY < float(os.environ.get("JHAIRY", "0.08"))) & (jm > 0.5)
            ratio = np.where(dark_, np.maximum(ratio, float(os.environ["JHAIRF"]) * med), ratio)
        ratio = ratio / (float((ratio * jm).sum() / sw) + 1e-6)
        # оттенок света комнаты на персонаже — долей JTINT от белого, как тон фазы на спрайте (1 — весь, 0 — нейтральный)
        tint_ = float(os.environ.get("JTINT", "1"))
        chroma_ = meanc / (float(meanc @ Y) + 1e-6)
        lj = (1 + (chroma_ - 1) * tint_) * meanl * float(os.environ.get("JGAIN", "1")) * ratio
        jdir = float(os.environ.get("JDIR", "0"))
        if jdir > 0:
            # крупный перепад света Cycles по фигуре: сторона к лампе светлее. Размыт сильно — мелкие тени
            # (на лице, под прядями) не попадают, форма света по-прежнему из cel
            rr = max(2, w // int(os.environ.get("JDIRR", "60")))
            sm_ = bx(lum * core, rr) / np.maximum(bx(core, rr), 1e-6)
            g_ = np.power(np.clip(sm_ / max(meanl, 1e-6), 0.3, 3.0), jdir)
            lj = lj * g_ / (float((g_ * jm).sum() / sw) + 1e-6)
    elif JM == "V":
        k = float(os.environ.get("JK", "6"))
        chroma = bx(light * jm, w // 60) / np.maximum(bx(lum * jm, w // 60), 1e-6)
        t = bx(lum * jm, 1) / np.maximum(bx(jm, 1), 1e-6) / meanl
        def ss(x, a0, a1):
            u = np.clip((x - a0) / (a1 - a0), 0, 1); return u * u * (3 - 2 * u)
        lo, hi = (float(v) for v in os.environ.get("JSTEP", "0.62,1.0").split(","))
        tone = lo + (1 - lo) * ss(t, 0.55, 0.75) + (float(os.environ.get("JHI", "1.35")) - 1) * ss(t, 1.5, 1.9)
        lj = chroma * meanl * tone
    else:
        lj = light
    # свет персонажа — только внутри контура: в полосе обводки пиксель — смесь тёмной обводки и фона,
    # и свет персонажа (ярче фона) давал вокруг силуэта светлый ореол
    wj = jm
    if "core" in dir() and os.environ.get("JSOFT", "0") != "1":
        wj = core
    # JSOFT=1 — край силуэта смешивается по доле покрытия (маска с вырезом сглажена так же, как цвета):
    # жёсткая маска core давала лесенку по силуэту — край получал свет комнаты, середина — свет персонажа
    if os.environ.get("JRIM") == "1":
        # пиксель края — смесь цветов персонажа и фона. Общий свет на всю смесь зажигал светлую стену за тёмными
        # волосами светом персонажа (он ярче угла) — кромка в 1 px. Здесь каждая доля берёт свой свет (22.12.2026)
        # свет фона — от соседей без персонажа: в самом пикселе края деление Cycles / цвет уже смешано и завышено
        # (светлая линия у шеи и между прядями хвоста). Цвет персонажа — по соседям с большим покрытием: у тонких
        # прядей полностью закрытых пикселей нет
        cw_ = wj ** 4
        ja_ = bx(al[..., :3] * cw_, 2) / np.maximum(bx(cw_, 2), 1e-3)
        own_ = np.minimum(ja_ * wj, al[..., :3])
        bw_ = (wj < 0.01).astype(np.float32)
        nb_ = bx(bw_, 2)
        bl_ = np.where(nb_ > 0.01, bx(light * bw_, 2) / np.maximum(nb_, 1e-3), light)
        mix_ = (own_ * lj + (al[..., :3] - own_) * np.minimum(bl_, light)) / np.maximum(al[..., :3], 1e-4)
        rim_ = (wj > 0) & (wj < 0.99) & (bx(cw_, 2) > 0.02)
        light = np.where(rim_, mix_, light * (1 - wj) + lj * wj)
    else:
        light = light * (1 - wj) + lj * wj
    if os.path.exists(albedo_dir + "/wornmask.exr"):
        # вещь в руке с soft_light в позе (телефон): свет Cycles на ней не смягчён, как на персонаже, и плоская
        # стенка выбивалась светлым пятном. Берёт средний свет персонажа рядом с собой (22.12.2026)
        wm_ = np.clip(load(albedo_dir + "/wornmask.exr")[0][..., 3:4], 0, 1)
        rw_ = max(2, w // 60)
        near_w = bx(lj * jm, rw_) / np.maximum(bx(jm, rw_), 1e-3)
        light = light * (1 - wm_) + near_w * wm_
steps = int(a[7]) if len(a) > 7 else 0
if steps > 0:
    # свет ступенями, как у cel: яркость света в логарифме делится на полосы с мягким переходом
    Lm = light.mean(axis=2, keepdims=True) * gain + 1e-6
    t = np.log2(Lm) * steps / 4.0
    f = np.floor(t); fr = t - f
    soft = 0.25
    sm = np.clip((fr - (1 - soft)) / soft, 0, 1); sm = sm * sm * (3 - 2 * sm)
    Lq = 2 ** ((f + sm) * 4.0 / steps)
    light = light * (Lq / Lm)
if os.environ.get("SHLIFT"):
    # щели, куда свет почти не попадает (между персонажем и пледом), — не в чёрное. В отличие от ROOMLIFT
    # освещённые места не светлеют: прибавка быстро гаснет с ростом своего света (22.12.2026)
    lg_ = light.mean(axis=2, keepdims=True) * gain
    light = light + (np.sqrt(lg_ ** 2 + float(os.environ["SHLIFT"]) ** 2) - lg_) / gain
if os.environ.get("ROOMLIFT"):
    # самые тёмные места комнаты (под столом, ящики) — не в чёрное: к свету прибавляется слабый ровный
    # «отсвет», заметный только там, где своего света почти нет (разработчик, 21.12.2026)
    light = light + float(os.environ["ROOMLIFT"]) / gain
res = al[..., :3] * light * gain
ll = np.clip(light.mean(axis=2, keepdims=True) * gain, 0, 1)
tint = np.array([0.82, 0.9, 1.08], np.float32)
res = res * (1 + (tint - 1) * cool * (1 - ll) ** 2)
# вид за окном и тюль в солнечный день — ярче и теплее, как пересвеченное окно
alw = al[..., :3]
if len(a) > 9:
    # вид за окном: смесь прохода цветов с тюлем и без него — вуаль легче
    al2, _, _ = load(a[8] + "/albedo.exr")
    m = float(a[9]); alw = alw * (1 - m) + al2[..., :3] * m
    # окно = где проходы с тюлем и без него различаются (тюль закрывает весь проём)
import os
if os.path.exists(albedo_dir + "/winmask.exr"):
    wmk, _, _ = load(albedo_dir + "/winmask.exr")
    mask = 1.0 - np.clip(wmk[..., :1], 0, 1)   # доля комнаты в пикселе: край окна смешивается плавно
    glowm = wmk[..., 1:2]              # светящиеся абажуры и лента
    framem = np.clip(wmk[..., 2:3], 0, 1)   # рама, подоконник, откос
win = alw * winb * np.array([1.0, 0.97, 0.9], np.float32) if winb != 1.0 else alw
if os.environ.get("WINGRADE"):
    # улица днём: дымка снимается частично — контраст вокруг среднего тона и насыщенность
    con, sat = (float(v) for v in os.environ["WINGRADE"].split(","))
    mid = 0.35
    win = mid * np.power(np.clip(win, 1e-4, None) / mid, con)
    lw = win.mean(axis=2, keepdims=True)
    win = lw + (win - lw) * sat
res = res * mask + win * (1 - mask) if mask.dtype != bool else np.where(mask, res, win)
tm = a[6] if len(a) > 6 else "soft"
if tm.startswith("r"):
    # HDR: расширенный Рейнхард по яркости, белая точка W — свет солнца не выгорает в плоское белое
    W = float(tm[1:] or 8)
    L = res.mean(axis=2, keepdims=True) + 1e-6
    Ld = L * (1 + L / (W * W)) / (1 + L)
    res = res * (Ld / L)
else:
    k = 0.8
    res = np.where(res < k, res, k + (1 - k) * np.tanh((res - k) / (1 - k)))
if os.path.exists(albedo_dir + "/scrmask.exr"):
    # край экрана монитора: пиксель — смесь экрана и рамки, и деление света там давало цветные точки. Полоса у края
    # собирается заново: рамка — средний цвет соседей снаружи полосы, экран — средний цвет его середины (21.12.2026)
    sm_ = np.clip(load(albedo_dir + "/scrmask.exr")[0][..., :1], 0, 1)
    if sm_.max() > 0.5:
        def grow_(m, r):
            o_ = m.copy()
            for dy in range(-r, r + 1):
                for dx in range(-r, r + 1):
                    o_ |= np.roll(np.roll(m, dy, 0), dx, 1)
            return o_
        core_ = sm_[..., 0] > 0.98
        core_ &= ~grow_(~core_, 1)                    # середина экрана, без крайнего пикселя
        near_ = grow_(sm_[..., 0] > 0.02, 2)
        band_ = near_ & ~core_
        out_ = (~near_).astype(np.float32)[..., None]
        # переносится только яркость света соседей (серая), цвет — свой (альбедо): на общем плане рамка монитора
        # 1–2 px, и цвет соседей (стена, жалюзи) делал её «прозрачной» (21.12.2026)
        alm_ = al[..., :3].mean(axis=2, keepdims=True)
        rat_ = res.mean(axis=2, keepdims=True) / np.maximum(alm_, 0.02)
        acc_, cnt_ = rat_ * out_, out_.copy()
        for _ in range(4):                            # среднее соседей снаружи полосы, радиус растёт за проход
            a2_, c2_ = acc_.copy(), cnt_.copy()
            for dy in (-1, 0, 1):
                for dx in (-1, 0, 1):
                    a2_ += np.roll(np.roll(acc_, dy, 0), dx, 1); c2_ += np.roll(np.roll(cnt_, dy, 0), dx, 1)
            acc_, cnt_ = a2_, c2_
        rat3_ = np.repeat(acc_ / np.maximum(cnt_, 1e-6), 3, axis=2)
        # в полосу попадает и стена за монитором. Серый свет делал её каймой вокруг корпуса, а бутылка, стоящая за
        # монитором, оказывалась поверх каймы, будто внутри него (25.12.2026). Рядом есть такая же поверхность
        # (похожий цвет) — свет берётся у неё, вместе с оттенком; нет (сама рамка) — остаётся серый
        own3_ = res / np.maximum(al[..., :3], 0.02)
        sum_, wsum_ = np.zeros_like(res), np.zeros_like(out_)
        for dy in range(-5, 6):
            for dx in range(-5, 6):
                mv_ = lambda x: np.roll(np.roll(x, dy, 0), dx, 1)
                far_ = np.abs(mv_(al[..., :3]) - al[..., :3]).max(axis=2, keepdims=True)
                ww_ = mv_(out_) * np.exp(-far_ / 0.02) * np.exp(-(dx * dx + dy * dy) / 12.0)
                sum_ += mv_(own3_) * ww_; wsum_ += ww_
        like_ = np.clip(wsum_ / 0.3, 0, 1)
        rat3_ = rat3_ * (1 - like_) + sum_ / np.maximum(wsum_, 1e-6) * like_
        frame_ = al[..., :3] * rat3_
        scol_ = np.median(res[core_], axis=0) if core_.any() else np.zeros(3, np.float32)
        fix_ = frame_ * (1 - sm_) + scol_ * sm_
        res = np.where(band_[..., None], fix_, res)
def box(x, rad):
    # три прохода скользящего среднего ≈ гаусс
    for _ in range(3):
        for ax in (0, 1):
            c = np.cumsum(np.pad(x, [(rad + 1, rad) if i == ax else (0, 0) for i in range(x.ndim)], mode="edge"), axis=ax)
            hi = np.take(c, range(2 * rad + 1, c.shape[ax]), axis=ax); lo = np.take(c, range(0, c.shape[ax] - 2 * rad - 1), axis=ax)
            x = (hi - lo) / (2 * rad + 1)
    return x
if "glowm" in globals() and glowm.max() > 0:
    # лампа светится: сердцевина почти белая тёплая, вокруг мягкий ореол
    warm = np.array([float(v) for v in os.environ.get("GLOWCOL", "1.0,0.84,0.6").split(",")], np.float32)
    if os.environ.get("GLOWALB"):
        # цвет свечения — из прохода цветов (абажур торшера светится зелёным сквозь ткань), × GLOWALB
        warm = np.clip(al[..., :3] * float(os.environ["GLOWALB"]), 0, 1)
    warm = np.broadcast_to(warm, res.shape)
    core_ = float(os.environ.get("GLOWCORE", "0.85"))
    res = res * (1 - core_ * glowm) + warm * core_ * glowm
    bloom = float(os.environ.get("BLOOM", "0.5"))
    halo = box(glowm * warm, max(2, w // 240)) * 0.6 + box(glowm * warm, max(4, w // 60)) * 0.4
    res = res + halo * bloom
if "framem" in globals():
    # рама и подоконник у окна выгорают ярче комнаты — приглушаются отдельно (разработчик 16.12.2026)
    res = res * (1 - float(os.environ.get("FRAMEDIM", "0.2")) * framem)
res = np.clip(res, 0, 1)
img = bpy.data.images.new("o", w, h, float_buffer=True)
img.colorspace_settings.name = "Linear Rec.709"
img.pixels[:] = np.concatenate([res, np.ones((h, w, 1), np.float32)], axis=2).ravel()
sc = bpy.context.scene; sc.view_settings.view_transform = "Standard"
sc.render.image_settings.file_format = "PNG"
img.save_render(outp, scene=sc)
