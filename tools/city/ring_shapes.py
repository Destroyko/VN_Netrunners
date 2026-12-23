"""Работа с контуром дома: чистка, сдвиг стен, ниши и вырезанные углы. Контур — точки против часовой, метры."""
import math


def area(ring):
    return sum(a[0] * b[1] - b[0] * a[1] for a, b in zip(ring, ring[1:] + ring[:1])) / 2


def ccw(ring):
    return ring if area(ring) > 0 else ring[::-1]


def edges(ring):
    """(начало, конец, длина, направление вдоль стены, наружу) для каждой стены."""
    out = []
    for a, b in zip(ring, ring[1:] + ring[:1]):
        size = math.dist(a, b)
        along = ((b[0] - a[0]) / size, (b[1] - a[1]) / size)
        out.append((a, b, size, along, (along[1], -along[0])))
    return out


def clean(ring, least=4.0):
    """Убирает мелкие изломы данных: они дают стены уже одного окна."""
    ring = list(ring)
    while len(ring) > 4:
        n = len(ring)
        # Потеря площади при удалении вершины; начинаем с самой незаметной.
        cost = [abs(area([ring[i - 1], ring[i], ring[(i + 1) % n]])) for i in range(n)]
        i = min(range(n), key=cost.__getitem__)
        if cost[i] > least * least / 2:
            break
        ring.pop(i)
    return ring


def offset(ring, d):
    """Сдвигает все стены наружу (d > 0) или внутрь. None, если контур при этом вывернулся."""
    e, out = edges(ring), []
    for i, p in enumerate(ring):
        (_, _, _, _, n1), (_, _, _, _, n2) = e[i - 1], e[i]
        k = 1 + n1[0] * n2[0] + n1[1] * n2[1]
        if k < 0.15:
            return None
        out.append((p[0] + (n1[0] + n2[0]) * d / k, p[1] + (n1[1] + n2[1]) * d / k))
    for (a, b, *_), (p, q) in zip(e, zip(out, out[1:] + out[:1])):
        if (b[0] - a[0]) * (q[0] - p[0]) + (b[1] - a[1]) * (q[1] - p[1]) <= 4:
            return None
    return out if area(out) > 60 else None


def inset(ring, d):
    """Сдвиг внутрь; узкому дому достаётся меньший отступ, а не пропажа этажей."""
    for k in (1, 0.6, 0.3):
        found = offset(ring, -d * k)
        if found:
            return found
    return None


def notch(ring, wide=0.22, deep=4.0, least=26):
    """Вертикальная ниша посередине длинных стен: делит широкий фасад на два тела."""
    out = []
    for a, b, size, u, n in edges(ring):
        out.append(a)
        if size < least:
            continue
        w = max(5.0, size * wide)
        for t, inside in ((size / 2 - w / 2, 0), (size / 2 - w / 2, 1), (size / 2 + w / 2, 1), (size / 2 + w / 2, 0)):
            out.append((a[0] + u[0] * t - n[0] * deep * inside, a[1] + u[1] * t - n[1] * deep * inside))
    return out


def corners(ring, size=5.0, least=18):
    """Входящие углы вместо острых: ребро башни превращается в три."""
    e, out = edges(ring), []
    for i, p in enumerate(ring):
        (_, _, l1, u1, _), (_, _, l2, u2, _) = e[i - 1], e[i]
        turn = u1[0] * u2[1] - u1[1] * u2[0]
        if turn < 0.8 or min(l1, l2) < least:
            out.append(p)
            continue
        a, b = (p[0] - u1[0] * size, p[1] - u1[1] * size), (p[0] + u2[0] * size, p[1] + u2[1] * size)
        out += [a, (a[0] + u2[0] * size, a[1] + u2[1] * size), b]
    return out


def chamfer(ring, size=6.0, least=18):
    """Срезанные углы."""
    e, out = edges(ring), []
    for i, p in enumerate(ring):
        (_, _, l1, u1, _), (_, _, l2, u2, _) = e[i - 1], e[i]
        if u1[0] * u2[1] - u1[1] * u2[0] < 0.8 or min(l1, l2) < least:
            out.append(p)
            continue
        out += [(p[0] - u1[0] * size, p[1] - u1[1] * size), (p[0] + u2[0] * size, p[1] + u2[1] * size)]
    return out


def middle(ring):
    k = [(a[0] * b[1] - b[0] * a[1], a, b) for a, b in zip(ring, ring[1:] + ring[:1])]
    s = sum(c for c, *_ in k) * 3
    return sum((a[0] + b[0]) * c for c, a, b in k) / s, sum((a[1] + b[1]) * c for c, a, b in k) / s


def inside(p, ring):
    hit = False
    for (ax, ay), (bx, by) in zip(ring, ring[1:] + ring[:1]):
        if (ay > p[1]) != (by > p[1]) and p[0] < (bx - ax) * (p[1] - ay) / (by - ay) + ax:
            hit = not hit
    return hit
