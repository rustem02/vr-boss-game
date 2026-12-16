# Виды с утёса — модули для Godot: «Деревня» (ночь, референс «деревня») и «Королевство людей» (день, «королевство_людей»).
# Запуск:
#   blender -b --factory-startup -P tools/blender/vista.py -- assets/vista/vista.glb
# Рядом пишется vista_layout.json — где стоят дома, деревья, ограды, фонари, трубы (дым) и полосы тумана.
#
# Повелитель стоит на скальном уступе (пол y = 0, z ≈ 2…9) и смотрит на −Z, в долину (y = VY).
# В игре ближние дома, деревья, ограды и мосты (до ~70 м) — разрушаемые сетки (одна на вид модуля),
# дальние — статичные мультимеши; земля, горы, город и небо — по одному крупному мешу (1 вызов отрисовки).
import os
import sys
import json
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from kit import *  # noqa: E402,F401,F403

OUT = sys.argv[sys.argv.index("--") + 1] if "--" in sys.argv else "vista.glb"
LAYOUT = os.path.join(os.path.dirname(os.path.abspath(OUT)), "vista_layout.json")

VL_Y = -30.0      # долина деревни (утёс высокий — деревня видна сверху, как на референсе)
KG_Y = -48.0      # долина королевства: смотрим на столицу с высоты, за ней море


# ====================================================================================================
# общие помощники
# ====================================================================================================
def catmull(pts, n=6):
    """Сглаженная ломаная через точки [(x, z)]."""
    P = [V(p[0], 0, p[1]) for p in pts]
    out = []
    for i in range(len(P) - 1):
        p0, p1, p2, p3 = P[max(i - 1, 0)], P[i], P[i + 1], P[min(i + 2, len(P) - 1)]
        for k in range(n):
            t = k / n
            t2, t3 = t * t, t * t * t
            q = 0.5 * ((2 * p1) + (-p0 + p2) * t + (2 * p0 - 5 * p1 + 4 * p2 - p3) * t2 + (-p0 + 3 * p1 - 3 * p2 + p3) * t3)
            out.append((q.x, q.z))
    out.append(tuple(pts[-1]))
    return out


class Line:
    """Ломаная на плоскости XZ: расстояние до неё (река, дорога)."""

    def __init__(self, pts):
        self.p = pts
        xs = [p[0] for p in pts]
        zs = [p[1] for p in pts]
        self.bb = (min(xs), max(xs), min(zs), max(zs))

    def dist(self, x, z, cap=60.0):
        b = self.bb
        dx = max(b[0] - x, 0.0, x - b[1])
        dz = max(b[2] - z, 0.0, z - b[3])
        if dx * dx + dz * dz > cap * cap:
            return cap
        best = 1e18
        p = self.p
        for i in range(len(p) - 1):
            ax, az = p[i]
            ex, ez = p[i + 1][0] - ax, p[i + 1][1] - az
            L2 = ex * ex + ez * ez
            t = 0.0 if L2 < 1e-9 else max(0.0, min(1.0, ((x - ax) * ex + (z - az) * ez) / L2))
            qx, qz = ax + ex * t - x, az + ez * t - z
            d2 = qx * qx + qz * qz
            if d2 < best:
                best = d2
        return min(cap, math.sqrt(best))

    def nearest(self, x, z):
        """Ближайшая точка ломаной и направление в ней."""
        best = (1e18, None, None)
        p = self.p
        for i in range(len(p) - 1):
            ax, az = p[i]
            ex, ez = p[i + 1][0] - ax, p[i + 1][1] - az
            L2 = ex * ex + ez * ez
            t = 0.0 if L2 < 1e-9 else max(0.0, min(1.0, ((x - ax) * ex + (z - az) * ez) / L2))
            qx, qz = ax + ex * t, az + ez * t
            d2 = (qx - x) ** 2 + (qz - z) ** 2
            if d2 < best[0]:
                L = math.sqrt(max(L2, 1e-9))
                best = (d2, (qx, qz), (ex / L, ez / L))
        return best[1], best[2]


def vnoise(x, z, s=1.0):
    """Плавный «шум» из синусов, примерно −1…1."""
    x *= s
    z *= s
    return (math.sin(x * 0.071 + 1.3) * math.sin(z * 0.053 + 0.7) + 0.5 * math.sin(x * 0.163 - z * 0.121 + 2.1)
            + 0.25 * math.sin(x * 0.37 + z * 0.29 + 0.4) + 0.2 * math.sin(z * 0.41 - x * 0.07)) / 1.6


def tri(mb, P, Cs, up=True):
    """Треугольник с цветом в углах; разворачивает его нормалью вверх (up) или как есть."""
    if up and (P[1] - P[0]).cross(P[2] - P[0]).y < 0:
        P = (P[0], P[2], P[1])
        Cs = (Cs[0], Cs[2], Cs[1])
    base = len(mb.v)
    mb.v.extend([Vector(p) for p in P])
    mb.f.append(([base, base + 1, base + 2], list(Cs)))


def quad(mb, a, b, c, d, col, out):
    mb.poly([a, b, c, d], col, out)


def terrain(hf, cf, z0, z1, wf, ncol=100, step0=1.8, grow=0.035, pw=1.5):
    """Земля: ряды по Z (чаще вблизи), в ряду ncol точек на ширину wf(z) (гуще в середине)."""
    rows = []
    z = z0
    while z > z1:
        rows.append(z)
        z -= step0 + max(0.0, -z) * grow
    rows.append(z1)
    us = []
    for i in range(ncol):
        u = 2.0 * i / (ncol - 1) - 1.0
        us.append(math.copysign(abs(u) ** pw, u))
    P, Cc = [], []
    for z in rows:
        W = wf(z)
        rp, rc = [], []
        for u in us:
            x = u * W
            y = hf(x, z)
            rp.append(V(x, y, z))
            rc.append(cf(x, y, z))
        P.append(rp)
        Cc.append(rc)
    mb = MB()
    for j in range(len(rows) - 1):
        for i in range(ncol - 1):
            a, b, c, d = P[j][i], P[j][i + 1], P[j + 1][i + 1], P[j + 1][i]
            ca, cb, cc, cd = Cc[j][i], Cc[j][i + 1], Cc[j + 1][i + 1], Cc[j + 1][i]
            if abs(a.y - c.y) <= abs(b.y - d.y):
                tri(mb, (a, b, c), (ca, cb, cc))
                tri(mb, (a, c, d), (ca, cc, cd))
            else:
                tri(mb, (a, b, d), (ca, cb, cd))
                tri(mb, (b, c, d), (cb, cc, cd))
    return mb


def ridge_range(mb, x0, x1, zc, depth, nx, nz, peaks, base_y, colf, seed, jag=0.12):
    """Горная гряда полосой-сеткой: вершины — сумма «колоколов» peaks [(x, h, w)], поперёк — спад к краям."""
    rnd = random.Random(seed)
    jit = [rnd.uniform(-1, 1) for _ in range(nx + 1)]

    def H(i, x, zf):
        r = 0.0
        for (px, h, w) in peaks:
            t = max(0.0, 1.0 - abs(x - px) / w)
            r = max(r, h * t ** 1.35 * (3.0 - 2.0 * t) * 0.5 + h * 0.5 * t ** 2.2)
        r *= 1.0 + jag * jit[i]
        return r * max(0.0, 1.0 - zf * zf) ** 0.6

    P, Cc = [], []
    for j in range(nz + 1):
        zf = -1.0 + 2.0 * j / nz
        z = zc + zf * depth
        rp, rc = [], []
        for i in range(nx + 1):
            x = x0 + (x1 - x0) * i / nx
            h = H(i, x, zf)
            y = base_y + h
            rp.append(V(x, y, z))
            rc.append(colf(h, x, z))
        P.append(rp)
        Cc.append(rc)
    for j in range(nz):
        for i in range(nx):
            a, b, c, d = P[j][i], P[j][i + 1], P[j + 1][i + 1], P[j + 1][i]
            tri(mb, (a, b, c), (Cc[j][i], Cc[j][i + 1], Cc[j + 1][i + 1]))
            tri(mb, (a, c, d), (Cc[j][i], Cc[j + 1][i + 1], Cc[j + 1][i]))


def sph(az, el, R):
    """Точка купола: az — от −Z по часовой (вправо +X), el — высота над горизонтом (рад)."""
    return V(R * math.cos(el) * math.sin(az), R * math.sin(el), -R * math.cos(el) * math.cos(az))


def sky_dome(colf, R=560.0, n=40, els=(-0.25, -0.02, 0.0, 0.03, 0.07, 0.13, 0.22, 0.36, 0.55, 0.8, 1.2, 1.5708)):
    """Купол неба: цвет colf(az, el) в каждой вершине (градиент рисуется интерполяцией)."""
    mb = MB()
    for j in range(len(els) - 1):
        e0, e1 = els[j], els[j + 1]
        for i in range(n):
            a0 = 2 * math.pi * i / n
            a1 = 2 * math.pi * (i + 1) / n
            p = [sph(a0, e0, R), sph(a1, e0, R), sph(a1, e1, R), sph(a0, e1, R)]
            c = [colf(a0, e0), colf(a1, e0), colf(a1, e1), colf(a0, e1)]
            if e1 >= 1.57:
                tri(mb, (p[0], p[1], p[2]), (c[0], c[1], c[2]), up=False)
                fix_inward(mb)
            else:
                tri(mb, (p[0], p[1], p[2]), (c[0], c[1], c[2]), up=False)
                fix_inward(mb)
                tri(mb, (p[0], p[2], p[3]), (c[0], c[2], c[3]), up=False)
                fix_inward(mb)
    return mb


def fix_inward(mb):
    """Последний треугольник — лицом к центру (небо видно изнутри)."""
    idx, cols = mb.f[-1]
    a, b, c = (mb.v[i] for i in idx)
    n = (b - a).cross(c - a)
    if n.dot((a + b + c) / 3) > 0:
        mb.f[-1] = ([idx[0], idx[2], idx[1]], [cols[0], cols[2], cols[1]])


def fan(mb, center, U, W, r, n, c_in, c_out, toward, wob=None):
    """Круглый «веер» (диск) с цветом от центра к краю: солнце, луна, ореол, клуб облака.
    c_out — цвет края или функция точки края (ореол сливается с градиентом неба)."""
    pts = []
    for k in range(n):
        a = 2 * math.pi * k / n
        rr = r * (wob(a) if wob else 1.0)
        pts.append(center + U * (rr * math.cos(a)) + W * (rr * math.sin(a)))
    co = [c_out(p) if callable(c_out) else c_out for p in pts]
    for k in range(n):
        tri(mb, (center, pts[k], pts[(k + 1) % n]), (c_in, co[k], co[(k + 1) % n]), up=False)
        idx, cols = mb.f[-1]
        a, b, c = (mb.v[i] for i in idx)
        if (b - a).cross(c - a).dot(toward) < 0:
            mb.f[-1] = ([idx[0], idx[2], idx[1]], [cols[0], cols[2], cols[1]])


def basis_at(d):
    """Ортобазис плоскости, перпендикулярной направлению d (для дисков на куполе)."""
    d = Vector(d).normalized()
    U = d.cross(V(0, 1, 0))
    if U.length < 1e-4:
        U = V(1, 0, 0)
    U.normalize()
    W = U.cross(d).normalized()
    return U, W


# ====================================================================================================
# уступ: скала под ногами, каменный край (руки Владыки лежат на нём), скалы по бокам, пещера назад в замок
# ====================================================================================================
def rock_hull(mb, rnd, c, s, cols, n=10, top_flat=None):
    """Глыба: выпуклая оболочка неровных точек вокруг c с полуразмерами s. cols = (верх, бок, низ)."""
    pts = []
    for k in range(max(n, 16)):
        u = rnd.uniform(-1.0, 1.0)
        th = rnd.uniform(0.0, 2 * math.pi)
        r = math.sqrt(max(0.0, 1.0 - u * u))
        k2 = rnd.uniform(0.8, 1.0)
        y = max(u * k2, -0.75)
        if top_flat is not None and y > 0.55:
            y = 0.55 + (y - 0.55) * 0.3
        pts.append(V(c[0] + s[0] * r * math.cos(th) * k2, c[1] + s[1] * y, c[2] + s[2] * r * math.sin(th) * k2))
    hull(mb, pts, lambda nn: cols[0] if nn.y > 0.55 else (cols[1] if nn.y > -0.25 else cols[2]))


def build_ledge(vy, seed, cols, moss=None):
    """Уступ: плоский пол y = 0 (x ±4.2, z 1.8…9.6), каменный край у z ≈ 2, скальные стены по бокам,
    позади — скала с аркой пещеры (z ≈ 9.6), под краем — обрыв до долины."""
    mb = MB()
    rnd = random.Random(seed)
    top, side, low = cols
    # пол уступа
    outline = [(-4.6, 1.6), (-2.0, 1.4), (1.5, 1.5), (4.6, 1.7), (5.2, 5.0), (4.9, 9.8), (-4.9, 9.8), (-5.3, 5.0)]
    mb.poly([V(x, 0.0, z) for (x, z) in outline], top, UP)
    # трещины и пятна на полу (рисунок цветом)
    for k in range(7):
        x = rnd.uniform(-3.6, 3.6)
        z = rnd.uniform(2.6, 9.0)
        pts = crack(rnd, V(x, 0, z), V(x + rnd.uniform(-1.2, 1.2), 0, z + rnd.uniform(-1.2, 1.2)), 4, 0.15)
        strip(mb, pts, UP, 0.05, low, lift=0.008)
    for k in range(5):
        x = rnd.uniform(-3.5, 3.5)
        z = rnd.uniform(3.0, 8.8)
        r = rnd.uniform(0.4, 0.9)
        fan(mb, V(x, 0.007, z), V(1, 0, 0), V(0, 0, 1), r, 8, kmul(top, 0.86), kmul(top, 0.92), UP)
    # край: валуны, на которые можно опереться (верх ≈ 0.95–1.1)
    x = -4.8
    while x < 4.8:
        w = rnd.uniform(0.8, 1.4)
        h = rnd.uniform(0.78, 0.92)
        rock_hull(mb, rnd, (x + w * 0.5, h * 0.5 - 0.45, 1.7 + rnd.uniform(-0.12, 0.12)), (w * 0.66, h * 0.5 + 0.45, 0.62), (top, side, low), 16, top_flat=True)
        x += w * 0.8
    # обрыв под краем: столбы скал до дна долины
    for k in range(22):
        x = -16 + k * 1.55 + rnd.uniform(-0.4, 0.4)
        y0 = vy - 3
        h = -y0 + rnd.uniform(-1.5, 0.2)
        zc = 3.3 + rnd.uniform(-0.5, 0.5) - abs(x) * 0.12   # обрыв уходит под уступ: с края всё летит в долину
        rock_hull(mb, rnd, (x, y0 + h * 0.5, zc), (1.4, h * 0.5, 2.0), (top, side, low), 12)
    # боковые скальные стены (рамка вида)
    for sx in (-1, 1):
        for k in range(7):
            z = 1.0 + k * 1.55
            h = rnd.uniform(1.0, 2.2) + k * 0.45
            w = rnd.uniform(1.2, 1.8)
            xx = sx * (5.9 + w * 0.5 + rnd.uniform(-0.2, 0.3))
            rock_hull(mb, rnd, (xx, h * 0.5 - 0.8, z), (w, h * 0.5 + 0.8, 1.2), (top, side, low), 16)
        # скальные отроги вниз по склону, к долине
        for k in range(10):
            t = k / 9.0
            x = sx * (8 + t * 34 + rnd.uniform(-2, 2))
            z = 3.0 - t * 14 + rnd.uniform(-2, 2)
            yb = vy * min(1.0, 0.35 + t * 0.8) - 2.0
            h = rnd.uniform(5, 9) * (1.0 - t * 0.55)
            rock_hull(mb, rnd, (x, yb + h * 0.5, z), (rnd.uniform(3, 5), h * 0.5 + 2.0, rnd.uniform(3, 5)), (top, side, low), 12)
    # задняя скала с аркой пещеры (проём 2.6 × 3.6 по x = 0)
    for k in range(9):
        x = -6.5 + k * 1.62
        if abs(x) < 2.0:
            continue
        h = rnd.uniform(5.5, 8.5)
        rock_hull(mb, rnd, (x, h * 0.5 - 0.5, 10.6 + rnd.uniform(-0.3, 0.3)), (1.1, h * 0.5 + 0.5, 1.2), (top, side, low), 10)
    rock_hull(mb, rnd, (0, 5.4, 10.7), (2.6, 1.6, 1.3), (top, side, low), 12)
    # тёмное нутро пещеры
    mb.poly([V(-1.6, 0, 10.4), V(1.6, 0, 10.4), V(1.6, 3.9, 10.4), V(-1.6, 3.9, 10.4)], C(0x0a080c), V(0, 0, -1))
    if moss is not None:
        for k in range(10):
            x = rnd.uniform(-4.2, 4.2)
            fan(mb, V(x, 0.012, rnd.uniform(8.6, 9.5)), V(1, 0, 0), V(0, 0, 1), rnd.uniform(0.25, 0.5), 7, moss, kmul(moss, 0.8), UP)
    return mb


# ====================================================================================================
# деревья, ограды, мелочи
# ====================================================================================================
def build_pine(cols=None):
    mb = MB()
    c1, c2, c3 = cols or (C(0x2c4632, m=M_FUR), C(0x3a5a3c, m=M_FUR), C(0x527446, m=M_FUR))
    trunk = C(0x4a3222, m=M_WOOD)
    lathe(mb, [(0.22, 0.0), (0.16, 2.2)], 6, trunk)
    tiers = [(0.8, 3.2, 4.2), (2.8, 2.5, 3.6), (4.6, 1.8, 3.2), (6.2, 1.1, 2.8)]
    for i, (y, r, h) in enumerate(tiers):
        col = [c1, c1, c2, c2][i]
        lathe(mb, [(r, y), (r * 0.55, y + h * 0.45), (0.0, y + h)], 7, col, phase=i * 0.4,
              colf=lambda j, col=col: col if j == 0 else (c2 if col is c1 else c3))
    return mb


def build_oak(cols=None):
    mb = MB()
    lo, mid, hi = cols or (C(0x3c5a2c, m=M_FUR), C(0x4e7034, m=M_FUR), C(0x6a8c42, m=M_FUR))
    trunk = C(0x4e3624, m=M_WOOD)
    tube(mb, [V(0, 0, 0), V(0.1, 1.6, 0), V(0.2, 2.8, 0.1)], 0.3, 0.2, trunk, segs=6)
    rnd = random.Random(5)
    for (cx, cy, cz, r) in [(0, 4.2, 0, 2.6), (1.3, 3.6, 0.6, 1.8), (-1.2, 3.8, -0.4, 1.9), (0.3, 5.4, -0.2, 1.8)]:
        pts = []
        for k in range(16):
            u, v, w = rnd.uniform(-1, 1), rnd.uniform(-0.8, 1), rnd.uniform(-1, 1)
            L = math.sqrt(u * u + v * v + w * w) or 1
            pts.append(V(cx + r * u / L, cy + r * 0.85 * v / L, cz + r * w / L))
        hull(mb, pts, lambda n: hi if n.y > 0.5 else (mid if n.y > -0.2 else lo))
    return mb


def build_pine_lo():
    """Дальняя ель (≈ 30 треугольников): тот же силуэт, два яруса по 5 граней."""
    mb = MB()
    c1, c2, c3 = C(0x2c4632, m=M_FUR), C(0x3a5a3c, m=M_FUR), C(0x527446, m=M_FUR)
    lathe(mb, [(3.2, 0.8), (1.6, 3.6), (0.0, 6.6)], 5, c1, cap0=True, colf=lambda j: c1 if j == 0 else c2)
    lathe(mb, [(2.2, 4.2), (0.0, 10.0)], 5, c2, phase=0.6, cap0=True, colf=lambda j: c3)
    return mb


def build_oak_lo():
    mb = MB()
    lo, hi = C(0x3c5a2c, m=M_FUR), C(0x6a8c42, m=M_FUR)
    lathe(mb, [(0.3, 0.0), (0.2, 2.6)], 4, C(0x4e3624, m=M_WOOD), cap0=False)
    rnd = random.Random(6)
    pts = [V(2.8 * math.cos(a) * rnd.uniform(0.8, 1.0), 4.0 + rnd.uniform(-1.6, 1.8), 2.8 * math.sin(a) * rnd.uniform(0.8, 1.0)) for a in [k * 0.9 for k in range(7)]]
    pts += [V(0, 6.6, 0), V(0, 2.4, 0)]
    hull(mb, pts, lambda n: hi if n.y > 0.4 else lo)
    return mb


def build_rock():
    """Камень, который можно взять на уступе и швырнуть в долину."""
    mb = MB()
    rock_hull(mb, random.Random(17), (0, 0.17, 0), (0.24, 0.17, 0.2), (C(0x6a6668, m=M_STONE), C(0x56525a, m=M_STONE), C(0x3a383e, m=M_STONE)), 12)
    return mb


def build_poplar():
    mb = MB()
    trunk = C(0x5a4230, m=M_WOOD)
    lathe(mb, [(0.18, 0.0), (0.12, 1.5)], 6, trunk)
    lo, hi = C(0x4a7a34, m=M_FUR), C(0x7aa04a, m=M_FUR)
    lathe(mb, [(0.0, 1.0), (1.1, 2.4), (1.4, 4.5), (1.1, 7.0), (0.5, 8.6), (0.0, 9.4)], 7, lo,
          colf=lambda j: hi if j >= 2 else lo)
    return mb


def build_fence():
    """Звено изгороди 3 м вдоль X."""
    mb = MB()
    w, wh, wd = C(0x6a4c32, m=M_WOOD), C(0x8a6a48, m=M_WOOD), C(0x4a3424, m=M_WOOD)
    for x in (-1.45, 1.45):
        cbox(mb, (x, 0.6, 0), (0.14, 1.2, 0.14), 0.02, wd, wh)
    for y in (0.45, 0.92):
        cbox(mb, (0, y, 0.0), (3.0, 0.1, 0.06), 0.015, w, wh)
    tube(mb, [V(-1.38, 0.5, 0.05), V(1.38, 0.88, 0.05)], 0.04, 0.04, wd, segs=4)
    return mb


def build_lamp(glow_col):
    """Фонарь на столбе: основание в 0, фонарь на высоте ≈ 2.55 (смещён на +X на 0.45)."""
    mb = MB()
    wood, wh = C(0x3e2c20, m=M_WOOD), C(0x5a4230, m=M_WOOD)
    iron = C(0x2a2a30, m=M_IRON)
    cbox(mb, (0, 1.4, 0), (0.16, 2.8, 0.16), 0.02, wood, wh)
    cbox(mb, (0.25, 2.78, 0), (0.62, 0.1, 0.1), 0.01, wood, wh)
    cbox(mb, (0.45, 2.45, 0), (0.3, 0.36, 0.3), 0.02, glow_col, glow_col)
    for sx in (-1, 1):
        for sz in (-1, 1):
            cbox(mb, (0.45 + sx * 0.15, 2.45, sz * 0.15), (0.04, 0.4, 0.04), 0.0, iron)
    lathe(mb, [(0.24, 2.64), (0.0, 2.84)], 4, iron, c=(0.45, 0, 0), phase=math.pi / 4)
    return mb


def build_haystack():
    mb = MB()
    s, sh, sd = C(0xc8a858, m=M_STRAW), C(0xe0c478, m=M_STRAW), C(0x9a7c40, m=M_STRAW)
    lathe(mb, [(1.3, 0.0), (1.45, 0.6), (1.25, 1.4), (0.75, 2.1), (0.0, 2.5)], 9, s, colf=lambda j: sd if j == 0 else (s if j < 2 else sh))
    return mb


def build_well():
    mb = MB()
    st, sh = C(0x7a7670, m=M_STONE), C(0x949088, m=M_STONE)
    wood, wh = C(0x5a3e28, m=M_WOOD), C(0x7a5a3a, m=M_WOOD)
    lathe(mb, [(1.0, 0.0), (1.0, 0.85), (0.8, 0.85), (0.8, 0.2)], 10, st, colf=lambda j: sh if j == 1 else st)
    mb.poly([V(0.8 * math.sin(a), 0.3, 0.8 * math.cos(a)) for a in [2 * math.pi * k / 10 for k in range(10)]], C(0x101828), UP)
    for sx in (-1, 1):
        cbox(mb, (sx * 0.85, 1.4, 0), (0.14, 2.2, 0.14), 0.02, wood, wh)
    cbox(mb, (0, 2.3, 0), (1.9, 0.12, 0.12), 0.02, wood, wh)
    for sz in (-1, 1):
        hull(mb, [V(-1.2, 2.45, 0), V(1.2, 2.45, 0), V(-1.2, 2.35, sz * 0.9), V(1.2, 2.35, sz * 0.9),
                  V(-1.2, 2.55, 0), V(1.2, 2.55, 0)], lambda n: C(0x6a4632, m=M_WOOD) if n.y > 0.3 else C(0x4a3020, m=M_WOOD))
    return mb


def build_cart():
    mb = MB()
    wood, wh, wd = C(0x7a5a3a, m=M_WOOD), C(0x9a7a52, m=M_WOOD), C(0x4a3424, m=M_WOOD)
    cbox(mb, (0, 0.85, 0), (1.4, 0.12, 2.4), 0.02, wood, wh)
    for sx in (-1, 1):
        cbox(mb, (sx * 0.66, 1.15, 0), (0.08, 0.5, 2.4), 0.01, wood, wh)
    for sz in (-1, 1):
        cbox(mb, (0, 1.15, sz * 1.16), (1.4, 0.5, 0.08), 0.01, wood, wh)
    for sx in (-1, 1):
        torus(mb, V(sx * 0.82, 0.55, -0.3), V(0, 1, 0), V(0, 0, 1), 0.5, 0.06, wd, n=12, segs=4)
        tube(mb, [V(sx * 0.82, 0.05, -0.3), V(sx * 0.82, 1.05, -0.3)], 0.04, 0.04, wd, segs=4)
        tube(mb, [V(sx * 0.82, 0.55, -0.8), V(sx * 0.82, 0.55, 0.2)], 0.04, 0.04, wd, segs=4)
    tube(mb, [V(-0.3, 0.8, 1.2), V(-0.25, 0.45, 2.6)], 0.05, 0.05, wd, segs=4)
    tube(mb, [V(0.3, 0.8, 1.2), V(0.25, 0.45, 2.6)], 0.05, 0.05, wd, segs=4)
    hull(mb, [V(-0.55, 1.0, -1.0), V(0.55, 1.0, -1.0), V(-0.55, 1.0, 1.0), V(0.55, 1.0, 1.0), V(0, 1.7, 0.2), V(0.2, 1.5, -0.6), V(-0.3, 1.45, 0.7)],
         lambda n: C(0xd0b060, m=M_STRAW) if n.y > 0.3 else C(0xa08840, m=M_STRAW))
    return mb


# ====================================================================================================
# дома: стены (штукатурка, фахверк, камень), крыша (солома, черепица, сланец), окна, дверь, труба
# ====================================================================================================
class HouseStyle:
    def __init__(self, wall, timber=None, plinth=None, roof=None, roof_dk=None, win=None, door=None, chim=None, thatch=False, upper=None):
        self.wall = wall
        self.timber = timber
        self.plinth = plinth
        self.roof = roof
        self.roof_dk = roof_dk
        self.win = win
        self.door = door or C(0x3a2618, m=M_WOOD)
        self.chim = chim or C(0x7a7068, m=M_STONE)
        self.thatch = thatch
        self.upper = upper


def wall_box(mb, x0, x1, y0, y1, z0, z1, col):
    """Стены без пола и потолка."""
    hi = kmul(col, 1.04)
    quad(mb, V(x0, y0, z1), V(x1, y0, z1), V(x1, y1, z1), V(x0, y1, z1), col, V(0, 0, 1))
    quad(mb, V(x1, y0, z0), V(x0, y0, z0), V(x0, y1, z0), V(x1, y1, z0), col, V(0, 0, -1))
    quad(mb, V(x1, y0, z1), V(x1, y0, z0), V(x1, y1, z0), V(x1, y1, z1), hi, V(1, 0, 0))
    quad(mb, V(x0, y0, z0), V(x0, y0, z1), V(x0, y1, z1), V(x0, y1, z0), hi, V(-1, 0, 0))


def face_frame(side, w, d):
    """Плоскость стены: (точка на стене по (u, y), нормаль). side: 'f' (+z), 'b' (−z), 'r' (+x), 'l' (−x)."""
    if side == 'f':
        return (lambda u, y, o=0.0: V(u, y, d / 2 + o)), V(0, 0, 1)
    if side == 'b':
        return (lambda u, y, o=0.0: V(-u, y, -d / 2 - o)), V(0, 0, -1)
    if side == 'r':
        return (lambda u, y, o=0.0: V(w / 2 + o, y, -u)), V(1, 0, 0)
    return (lambda u, y, o=0.0: V(-w / 2 - o, y, u)), V(-1, 0, 0)


def window(mb, F, n, u, y, ww, wh, glass, frame, lift=0.05):
    """Окно: стекло (светится ночью) и тёмная рама крестом, чуть выступает над стеной."""
    a, b, c, d = F(u - ww / 2, y - wh / 2, lift), F(u + ww / 2, y - wh / 2, lift), F(u + ww / 2, y + wh / 2, lift), F(u - ww / 2, y + wh / 2, lift)
    quad(mb, a, b, c, d, glass, n)
    L = lift + 0.02
    fw = 0.09
    strip(mb, [F(u - ww / 2 - fw / 2, y - wh / 2 - fw / 2, 0), F(u + ww / 2 + fw / 2, y - wh / 2 - fw / 2, 0)], n, fw * 1.6, frame, L)
    strip(mb, [F(u - ww / 2 - fw / 2, y + wh / 2 + fw / 2, 0), F(u + ww / 2 + fw / 2, y + wh / 2 + fw / 2, 0)], n, fw, frame, L)
    strip(mb, [F(u - ww / 2 - fw / 2, y - wh / 2, 0), F(u - ww / 2 - fw / 2, y + wh / 2, 0)], n, fw, frame, L)
    strip(mb, [F(u + ww / 2 + fw / 2, y - wh / 2, 0), F(u + ww / 2 + fw / 2, y + wh / 2, 0)], n, fw, frame, L)
    strip(mb, [F(u, y - wh / 2, 0), F(u, y + wh / 2, 0)], n, 0.05, frame, L)
    strip(mb, [F(u - ww / 2, y + wh * 0.1, 0), F(u + ww / 2, y + wh * 0.1, 0)], n, 0.05, frame, L)


def door(mb, F, n, u, dw, dh, col, frame, lift=0.04):
    quad(mb, F(u - dw / 2, 0.02, lift), F(u + dw / 2, 0.02, lift), F(u + dw / 2, dh, lift), F(u - dw / 2, dh, lift), col, n)
    for k in range(1, 3):
        strip(mb, [F(u - dw / 2 + dw * k / 3, 0.05, 0), F(u - dw / 2 + dw * k / 3, dh - 0.05, 0)], n, 0.03, kmul(col, 0.7), lift + 0.01)
    strip(mb, [F(u - dw / 2 - 0.06, 0, 0), F(u - dw / 2 - 0.06, dh + 0.06, 0)], n, 0.12, frame, lift + 0.015)
    strip(mb, [F(u + dw / 2 + 0.06, 0, 0), F(u + dw / 2 + 0.06, dh + 0.06, 0)], n, 0.12, frame, lift + 0.015)
    strip(mb, [F(u - dw / 2 - 0.12, dh + 0.06, 0), F(u + dw / 2 + 0.12, dh + 0.06, 0)], n, 0.14, frame, lift + 0.015)


def timber_face(mb, F, n, span, y0, y1, posts, col, braces=True, lift=0.04):
    """Фахверк на стене: стойки posts (u), обвязка внизу/вверху, раскосы у крайних стоек."""
    for u in posts:
        strip(mb, [F(u, y0, 0), F(u, y1, 0)], n, 0.16, col, lift)
    strip(mb, [F(-span / 2, y0 + 0.08, 0), F(span / 2, y0 + 0.08, 0)], n, 0.18, col, lift)
    strip(mb, [F(-span / 2, y1 - 0.08, 0), F(span / 2, y1 - 0.08, 0)], n, 0.18, col, lift)
    if braces and len(posts) >= 2:
        p0, p1 = posts[0], posts[-1]
        h = (y1 - y0)
        strip(mb, [F(p0, y0 + 0.1, 0), F(p0 + min(1.0, h * 0.45), y0 + h * 0.6, 0)], n, 0.13, col, lift)
        strip(mb, [F(p1, y0 + 0.1, 0), F(p1 - min(1.0, h * 0.45), y0 + h * 0.6, 0)], n, 0.13, col, lift)


def gable(mb, w, d, y0, rh, col, oh=0.0):
    for sx in (-1, 1):
        x = sx * w / 2
        mb.poly([V(x, y0, -d / 2 - oh), V(x, y0, d / 2 + oh), V(x, y0 + rh, 0)], kmul(col, 1.04), V(sx, 0, 0))


def roof(mb, w, d, y0, rh, col, dk, oh=0.5, ohx=0.35, t=0.22, thatch=False):
    """Двускатная крыша, конёк вдоль X: две плиты толщиной t, свесы oh (по скату) и ohx (с торцов)."""
    k = rh / (d / 2)
    ye = y0 - oh * k
    for sz in (-1, 1):
        ze = sz * (d / 2 + oh)
        pts = []
        for x in (-w / 2 - ohx, w / 2 + ohx):
            pts += [V(x, ye, ze), V(x, y0 + rh, 0), V(x, ye - t, ze), V(x, y0 + rh - t, 0)]
        if thatch:
            for x in (-w / 2 - ohx - 0.1, w / 2 + ohx + 0.1):
                pts += [V(x, ye - t * 0.5, ze + sz * 0.12)]
        hull(mb, pts, lambda nn, sz=sz: col if nn.y > 0.25 else dk)
    if thatch:
        tube(mb, [V(-w / 2 - ohx - 0.05, y0 + rh - 0.05, 0), V(w / 2 + ohx + 0.05, y0 + rh - 0.05, 0)], 0.32, 0.32, kmul(col, 0.92), segs=6)
    else:
        cbox(mb, (0, y0 + rh + 0.02, 0), (w + 2 * ohx + 0.1, 0.16, 0.3), 0.03, dk, col)


def chimney(mb, x, z, y0, y1, col, cap=None):
    cbox(mb, (x, (y0 + y1) / 2, z), (0.62, y1 - y0, 0.62), 0.03, col, kmul(col, 1.15))
    cbox(mb, (x, y1 + 0.06, z), (0.78, 0.14, 0.78), 0.02, cap or kmul(col, 0.8), kmul(col, 1.1))
    mb.poly([V(x - 0.22, y1 + 0.135, z - 0.22), V(x + 0.22, y1 + 0.135, z - 0.22), V(x + 0.22, y1 + 0.135, z + 0.22), V(x - 0.22, y1 + 0.135, z + 0.22)], C(0x141010), UP)
    return [x, y1 + 0.2, z]


def house_gabled(st, w, d, hw, rh, wins, doors=(('f', 0.0),), chim=None, posts=None, storey=None, jetty=0.0, oh=0.5):
    """Дом с двускатной крышей (конёк вдоль X, фасад на +Z). wins: [(side, u, y, ww, wh)]. Возвращает (меш, трубы)."""
    mb = MB()
    tops = []
    y_low = storey if storey else hw
    if st.plinth is not None:
        cbox(mb, (0, 0.22, 0), (w + 0.14, 0.44, d + 0.14), 0.03, st.plinth, kmul(st.plinth, 1.15))
    if storey and st.upper is not None:
        wall_box(mb, -w / 2, w / 2, 0, storey, -d / 2, d / 2, st.wall)
        j = jetty
        wall_box(mb, -w / 2 - j, w / 2 + j, storey, hw, -d / 2 - j, d / 2 + j, st.upper)
        # балка выноса
        cbox(mb, (0, storey + 0.08, 0), (w + 2 * j + 0.08, 0.18, d + 2 * j + 0.08), 0.02, st.timber or C(0x3a2618, m=M_WOOD))
    else:
        wall_box(mb, -w / 2, w / 2, 0, hw, -d / 2, d / 2, st.wall)
    gw, gd = (w + 2 * jetty, d + 2 * jetty) if storey else (w, d)
    gable(mb, gw, gd, hw, rh, st.upper if (storey and st.upper is not None) else st.wall)
    if st.timber is not None:
        for side in ('f', 'b'):
            span = gw if storey else w
            F, n = face_frame(side, gw if storey else w, gd if storey else d)
            pp = posts or [-span / 2 + 0.12, span / 2 - 0.12]
            if storey and st.upper is not None:
                timber_face(mb, F, n, span, storey, hw, pp, st.timber)
            else:
                timber_face(mb, F, n, span, 0.0, hw, pp, st.timber)
        for side in ('r', 'l'):
            span = gd if storey else d
            F, n = face_frame(side, gw if storey else w, gd if storey else d)
            y0 = storey if (storey and st.upper is not None) else 0.0
            timber_face(mb, F, n, span, y0, hw, [-span / 2 + 0.12, span / 2 - 0.12], st.timber, braces=True)
            # стропила на щипце
            strip(mb, [F(-span / 2, hw, 0), F(0, hw + rh, 0)], n, 0.16, st.timber, 0.04)
            strip(mb, [F(span / 2, hw, 0), F(0, hw + rh, 0)], n, 0.16, st.timber, 0.04)
            strip(mb, [F(0, hw, 0), F(0, hw + rh, 0)], n, 0.14, st.timber, 0.04)
    for (side, u, y, ww, wh) in wins:
        upper = storey and y > storey
        F, n = face_frame(side, gw if upper else w, gd if upper else d)
        window(mb, F, n, u, y, ww, wh, st.win, st.timber or C(0x3a2618, m=M_WOOD))
    for (side, u) in doors:
        F, n = face_frame(side, w, d)
        door(mb, F, n, u, 1.0, 2.0, st.door, st.timber or kmul(st.wall, 0.7))
    roof(mb, gw, gd, hw, rh, st.roof, st.roof_dk, oh=oh, thatch=st.thatch, t=0.42 if st.thatch else 0.2)
    if chim is not None:
        cx, cz = chim
        k = rh / (gd / 2)
        yr = hw + rh - abs(cz) * k
        tops.append(chimney(mb, cx, cz, yr - 0.6, hw + rh + 1.0, st.chim))
    return mb, tops


# ---------- деревня ----------
NIGHT_WIN = G(0xffc45a)
VL_PLASTER = C(0xd8caa6, m=M_STONE)
VL_PLASTER2 = C(0xcfbe98, m=M_STONE)
VL_TIMBER = C(0x45301f, m=M_WOOD)
VL_THATCH, VL_THATCH_DK = C(0xa88a52, m=M_STRAW), C(0x6e5632, m=M_STRAW)
VL_SLATE, VL_SLATE_DK = C(0x4c546a, m=M_STONE), C(0x2e3442, m=M_STONE)
VL_SHINGLE, VL_SHINGLE_DK = C(0x6e4a36, m=M_WOOD), C(0x46301f, m=M_WOOD)
VL_STONE = C(0x8a8476, m=M_STONE)
VL_PLINTH = C(0x6a665e, m=M_STONE)

CHIMNEYS = {}


def vl_house_a():
    st = HouseStyle(VL_PLASTER, VL_TIMBER, VL_PLINTH, VL_THATCH, VL_THATCH_DK, NIGHT_WIN, thatch=True)
    w, d, hw = 6.0, 4.6, 3.0
    wins = [('f', -1.7, 1.55, 0.8, 0.9), ('f', 1.7, 1.55, 0.8, 0.9), ('b', -1.2, 1.55, 0.8, 0.9), ('b', 1.6, 1.55, 0.8, 0.9),
            ('r', 0.0, 3.6, 0.6, 0.6), ('l', 0.0, 1.6, 0.7, 0.8)]
    mb, tops = house_gabled(st, w, d, hw, 2.7, wins, chim=(2.0, -0.9), posts=[-2.88, -0.9, 0.9, 2.88])
    CHIMNEYS["vl_house_a"] = tops
    return mb


def vl_house_b():
    st = HouseStyle(VL_STONE, VL_TIMBER, VL_PLINTH, VL_SLATE, VL_SLATE_DK, NIGHT_WIN, upper=VL_PLASTER2)
    w, d = 5.4, 4.8
    wins = [('f', -1.4, 1.4, 0.7, 0.9), ('f', 1.4, 1.4, 0.7, 0.9), ('f', -1.5, 3.9, 0.7, 0.85), ('f', 0.0, 3.9, 0.7, 0.85), ('f', 1.5, 3.9, 0.7, 0.85),
            ('b', 0.0, 1.4, 0.7, 0.9), ('b', -1.2, 3.9, 0.7, 0.85), ('b', 1.2, 3.9, 0.7, 0.85), ('r', 0.0, 3.9, 0.7, 0.85), ('l', 0.8, 1.4, 0.6, 0.8)]
    mb, tops = house_gabled(st, w, d, 5.2, 3.3, wins, chim=(-1.8, 0.9), posts=[-2.9, -0.75, 0.75, 2.9], storey=2.7, jetty=0.25)
    CHIMNEYS["vl_house_b"] = tops
    return mb


def vl_house_c():
    st = HouseStyle(VL_PLASTER2, VL_TIMBER, VL_PLINTH, VL_THATCH, VL_THATCH_DK, NIGHT_WIN, thatch=True)
    w, d, hw = 9.0, 4.4, 2.6
    wins = [('f', -3.2, 1.45, 0.75, 0.8), ('f', -1.2, 1.45, 0.75, 0.8), ('f', 2.9, 1.45, 0.75, 0.8), ('b', -2.5, 1.45, 0.75, 0.8), ('b', 2.0, 1.45, 0.75, 0.8),
            ('l', 0.0, 3.2, 0.6, 0.55)]
    mb, tops = house_gabled(st, w, d, hw, 2.5, wins, doors=(('f', 0.9),), chim=(-0.3, 0.0), posts=[-4.38, -2.2, 0.0, 2.0, 4.38])
    # пристройка-дровяник справа
    wood, wh = C(0x5a3e28, m=M_WOOD), C(0x7a5a3a, m=M_WOOD)
    for z in (-1.9, 1.9):
        cbox(mb, (6.3, 1.0, z), (0.16, 2.0, 0.16), 0.02, wood, wh)
    hull(mb, [V(4.5, 2.5, -2.3), V(6.6, 1.9, -2.3), V(4.5, 2.5, 2.3), V(6.6, 1.9, 2.3), V(4.5, 2.3, -2.3), V(6.6, 1.7, -2.3), V(4.5, 2.3, 2.3), V(6.6, 1.7, 2.3)],
         lambda n: VL_SHINGLE if n.y > 0.3 else VL_SHINGLE_DK)
    for k in range(4):
        cbox(mb, (5.4, 0.25 + k * 0.32, 0.0), (1.4, 0.3, 3.2), 0.05, C(0x7a5434, m=M_WOOD), C(0x9a7048, m=M_WOOD))
    CHIMNEYS["vl_house_c"] = tops
    return mb


def vl_house_d():
    st = HouseStyle(VL_PLASTER, VL_TIMBER, VL_PLINTH, VL_SHINGLE, VL_SHINGLE_DK, NIGHT_WIN)
    w, d, hw = 5.0, 4.4, 3.4
    wins = [('f', -1.3, 1.6, 0.7, 0.9), ('f', 1.3, 1.6, 0.7, 0.9), ('b', 0.0, 1.6, 0.7, 0.9), ('r', 0.0, 1.6, 0.6, 0.8), ('l', -0.8, 1.6, 0.6, 0.8), ('r', 0.0, 4.3, 0.5, 0.55)]
    mb, tops = house_gabled(st, w, d, hw, 3.1, wins, chim=(-1.6, -0.6), posts=[-2.38, -0.6, 0.6, 2.38])
    # слуховое окно на фасадном скате
    k = 3.1 / (d / 2)
    yb = hw + 3.1 - 1.1 * k
    wall_box(mb, -0.55, 0.55, yb - 0.6, yb + 0.55, 0.5, 1.6, VL_PLASTER)
    quad(mb, V(-0.3, yb - 0.25, 1.65), V(0.3, yb - 0.25, 1.65), V(0.3, yb + 0.35, 1.65), V(-0.3, yb + 0.35, 1.65), NIGHT_WIN, V(0, 0, 1))
    for sx in (-1, 1):
        hull(mb, [V(0, yb + 1.05, 0.4), V(0, yb + 1.05, 1.85), V(sx * 0.8, yb + 0.45, 0.4), V(sx * 0.8, yb + 0.45, 1.85),
                  V(0, yb + 0.9, 0.4), V(0, yb + 0.9, 1.85), V(sx * 0.8, yb + 0.3, 0.4), V(sx * 0.8, yb + 0.3, 1.85)], lambda n: VL_SHINGLE if n.y > 0.3 else VL_SHINGLE_DK)
    CHIMNEYS["vl_house_d"] = tops
    return mb


def vl_barn():
    plank, ph = C(0x5a3e28, m=M_WOOD), C(0x74543a, m=M_WOOD)
    st = HouseStyle(plank, None, VL_PLINTH, VL_SHINGLE, VL_SHINGLE_DK, NIGHT_WIN)
    w, d, hw = 8.0, 5.6, 3.6
    mb, tops = house_gabled(st, w, d, hw, 3.0, [('r', 0.0, 4.4, 0.6, 0.6)], doors=())
    for side in ('f', 'b', 'r', 'l'):
        F, n = face_frame(side, w, d)
        span = w if side in 'fb' else d
        k = -span / 2 + 0.5
        while k < span / 2:
            strip(mb, [F(k, 0.4, 0), F(k, hw - 0.1, 0)], n, 0.05, kmul(plank, 0.7), 0.02)
            k += 0.5
    F, n = face_frame('f', w, d)
    quad(mb, F(-1.6, 0.0, 0.05), F(1.6, 0.0, 0.05), F(1.6, 2.9, 0.05), F(-1.6, 2.9, 0.05), C(0x3a2818, m=M_WOOD), n)
    strip(mb, [F(-1.6, 0.1, 0), F(1.6, 2.8, 0)], n, 0.18, ph, 0.07)
    strip(mb, [F(1.6, 0.1, 0), F(-1.6, 2.8, 0)], n, 0.18, ph, 0.07)
    strip(mb, [F(0, 0, 0), F(0, 2.9, 0)], n, 0.1, kmul(plank, 0.6), 0.075)
    return mb


def vl_church():
    """Церковь: неф вдоль X (14 × 7), колокольня на +X со шпилем. В игре разворачивается фасадом к зрителю."""
    st = HouseStyle(C(0x9a9484, m=M_STONE), None, VL_PLINTH, VL_SLATE, VL_SLATE_DK, NIGHT_WIN)
    w, d, hw = 14.0, 7.0, 6.0
    wins = []
    for u in (-4.5, -1.5, 1.5):
        wins += [('f', u, 3.4, 0.8, 2.4), ('b', u, 3.4, 0.8, 2.4)]
    mb, _ = house_gabled(st, w, d, hw, 4.6, wins, doors=(), oh=0.4)
    stone, sh, sd = C(0x9a9484, m=M_STONE), C(0xb0aa98, m=M_STONE), C(0x6a665c, m=M_STONE)
    # колокольня
    tx = w / 2 + 2.0
    cbox(mb, (tx, 7.5, 0), (4.4, 15.0, 4.4), 0.06, stone, sh)
    for k, y in enumerate((5.0, 12.4)):
        for side in ('r', 'f', 'b'):
            F, n = face_frame(side, 4.4, 4.4)
            Fw = (lambda u, yy, o=0.0, F=F: F(u, yy, o) + V(tx, 0, 0))
            if k == 0 and side != 'r':
                continue
            window(mb, Fw, n, 0.0, y, 0.8 if k else 0.7, 1.6 if k else 1.2, NIGHT_WIN if k == 0 else C(0x141018), sd)
    # дверь в башне (фасад +X)
    F, n = face_frame('r', 4.4, 4.4)
    Fw = (lambda u, yy, o=0.0: F(u, yy, o) + V(tx, 0, 0))
    door(mb, Fw, n, 0.0, 1.4, 2.6, C(0x3a2416, m=M_WOOD), sd)
    cbox(mb, (tx, 15.2, 0), (4.9, 0.4, 4.9), 0.05, sd, sh)
    lathe(mb, [(3.1, 15.4), (0.0, 24.5)], 8, VL_SLATE, c=(tx, 0, 0), phase=math.pi / 8, colf=lambda j: VL_SLATE)
    tube(mb, [V(tx, 24.4, 0), V(tx, 25.8, 0)], 0.06, 0.06, C(0x8a7a50, m=M_GOLD), segs=4)
    cbox(mb, (tx, 25.4, 0), (0.6, 0.08, 0.08), 0.0, C(0x8a7a50, m=M_GOLD))
    # контрфорсы
    for u in (-6.0, -3.0, 0.0, 3.0):
        for sz in (-1, 1):
            hull(mb, [V(u - 0.35, 0, sz * 3.5), V(u + 0.35, 0, sz * 3.5), V(u - 0.35, 0, sz * 4.6), V(u + 0.35, 0, sz * 4.6),
                      V(u - 0.35, 4.6, sz * 3.5), V(u + 0.35, 4.6, sz * 3.5), V(u - 0.35, 3.6, sz * 4.0), V(u + 0.35, 3.6, sz * 4.0)],
                 lambda n: sh if n.y > 0.4 else stone)
    # апсида (−X)
    lathe(mb, [(3.0, 0.0), (3.0, 5.0)], 10, stone, c=(-w / 2, 0, 0), cap0=False, cap1=False)
    lathe(mb, [(3.3, 5.0), (0.0, 7.4)], 10, VL_SLATE, c=(-w / 2, 0, 0), colf=lambda j: VL_SLATE)
    return mb


def vl_mill():
    """Мельница: дом 6 × 7 у реки, колесо — отдельный модуль у стены −X (в игре вращается)."""
    st = HouseStyle(VL_STONE, VL_TIMBER, VL_PLINTH, VL_SHINGLE, VL_SHINGLE_DK, NIGHT_WIN, upper=VL_PLASTER2)
    w, d = 7.0, 6.0
    wins = [('f', -1.8, 1.5, 0.7, 0.9), ('f', 1.8, 1.5, 0.7, 0.9), ('f', -1.8, 4.1, 0.7, 0.85), ('f', 1.8, 4.1, 0.7, 0.85),
            ('b', 0.0, 4.1, 0.7, 0.85), ('l', -1.5, 4.1, 0.7, 0.85), ('r', 1.2, 1.5, 0.7, 0.9), ('r', -1.2, 4.1, 0.7, 0.85)]
    mb, tops = house_gabled(st, w, d, 5.4, 3.2, wins, doors=(('f', 0.0),), chim=(2.4, -1.0), posts=[-3.62, -1.2, 1.2, 3.62], storey=2.9, jetty=0.2)
    wood, wh, wd = C(0x5a3e28, m=M_WOOD), C(0x7a5a3a, m=M_WOOD), C(0x3e2a1a, m=M_WOOD)
    # жёлоб воды над колесом
    cbox(mb, (-4.4, 4.6, 0.0), (1.4, 0.3, 1.6), 0.03, wood, wh)
    for z in (-0.8, 0.8):
        cbox(mb, (-4.4, 2.3, z), (0.2, 4.6, 0.2), 0.02, wd, wood)
    # ось колеса
    tube(mb, [V(-3.5, 1.6, 0), V(-6.2, 1.6, 0)], 0.16, 0.16, wd, segs=6)
    CHIMNEYS["vl_mill"] = tops
    return mb


def vl_mill_wheel():
    """Водяное колесо: ось вдоль X через начало, радиус 3."""
    mb = MB()
    wood, wh, wd = C(0x5e4228, m=M_WOOD), C(0x7e5e3c, m=M_WOOD), C(0x3e2a1a, m=M_WOOD)
    for x in (-0.55, 0.55):
        torus(mb, V(x, 0, 0), V(0, 1, 0), V(0, 0, 1), 2.9, 0.1, wood, n=20, segs=4)
        torus(mb, V(x, 0, 0), V(0, 1, 0), V(0, 0, 1), 1.0, 0.08, wd, n=12, segs=4)
    for k in range(8):
        a = 2 * math.pi * k / 8
        for x in (-0.55, 0.55):
            tube(mb, [V(x, 0, 0), V(x, 2.9 * math.cos(a), 2.9 * math.sin(a))], 0.07, 0.07, wd, segs=4)
    for k in range(16):
        a = 2 * math.pi * k / 16
        c = V(0, 2.95 * math.cos(a), 2.95 * math.sin(a))
        rot = lambda p, a=a: V(p.x, p.y * math.cos(a) - p.z * math.sin(a), p.y * math.sin(a) + p.z * math.cos(a))
        cbox(mb, tuple(c), (1.3, 0.55, 0.08), 0.01, wood, wh, rot=rot)
    tube(mb, [V(-0.9, 0, 0), V(0.9, 0, 0)], 0.22, 0.22, wd, segs=6)
    return mb


def build_bridge(stone, hi, dk, span=14.0, width=3.4, deck=2.2, spring=-1.6, rise=3.2):
    """Каменный мост вдоль X: арка над руслом, настил y = deck, сходы к земле (y = 0) по краям."""
    mb = MB()
    L = span / 2 + 3.0
    n = 16

    def top_y(x):
        ax = abs(x)
        if ax <= span / 2 - 1.0:
            return deck
        return deck * max(0.0, 1.0 - (ax - (span / 2 - 1.0)) / 4.0)

    def bot_y(x):
        ax = abs(x)
        if ax >= span / 2:
            return -0.6
        t = ax / (span / 2)
        return spring + rise * math.sqrt(max(0.0, 1.0 - t * t))

    xs = [-L + 2 * L * i / (n * 2) for i in range(n * 2 + 1)]
    hz = width / 2
    for i in range(len(xs) - 1):
        x0, x1 = xs[i], xs[i + 1]
        for sz in (-1, 1):
            z = sz * hz
            quad(mb, V(x0, bot_y(x0), z), V(x1, bot_y(x1), z), V(x1, top_y(x1), z), V(x0, top_y(x0), z), stone, V(0, 0, sz))
        quad(mb, V(x0, top_y(x0), -hz), V(x1, top_y(x1), -hz), V(x1, top_y(x1), hz), V(x0, top_y(x0), hz), C(0x7a7260, m=M_STONE), UP)
        if abs((x0 + x1) / 2) < span / 2:
            quad(mb, V(x0, bot_y(x0), hz), V(x1, bot_y(x1), hz), V(x1, bot_y(x1), -hz), V(x0, bot_y(x0), -hz), dk, V(0, -1, 0))
        # парапеты
        for sz in (-1, 1):
            z0, z1 = sz * (hz - 0.3), sz * hz
            y0a, y0b = top_y(x0), top_y(x1)
            h = 0.75
            hull(mb, [V(x0, y0a, z0), V(x1, y0b, z0), V(x0, y0a, z1), V(x1, y0b, z1), V(x0, y0a + h, z0), V(x1, y0b + h, z0), V(x0, y0a + h, z1), V(x1, y0b + h, z1)],
                 lambda nn: hi if nn.y > 0.5 else stone)
    # камни арки (клинчатые) — тёмная обводка по краю свода
    for sz in (-1, 1):
        pts = [V(x, bot_y(x), sz * (hz + 0.03)) for x in [-span / 2 + span * i / 20 for i in range(21)]]
        strip(mb, pts, V(0, 0, sz), 0.35, dk, 0.0)
    return mb


# ====================================================================================================
# «Деревня»: ночь, полумесяц, туман по реке, мельница, церковь за рекой, лес и горы
# ====================================================================================================
VL_RIVER = Line(catmull([(-60, -640), (-15, -480), (38, -345), (66, -240), (62, -168), (44, -118), (30, -78), (26, -40), (33, -14), (52, 3), (80, 16), (120, 22)], 6))
VL_ROADS = [Line(catmull(p, 5)) for p in [
    [(2, -2), (-3, -16), (-8, -32), (-12, -50)],
    [(-12, -50), (0, -44), (14, -40), (26, -40), (38, -40), (46, -48), (44, -60)],
    [(-12, -50), (-26, -70), (-44, -96), (-62, -128), (-92, -172), (-130, -215)],
    [(-12, -50), (-6, -78), (6, -100), (28, -116), (44, -117), (60, -119), (72, -128)],
    [(-12, -50), (-36, -44), (-58, -38), (-80, -36)],
    [(72, -128), (96, -150), (130, -190), (160, -240)],
]]
VL_C = (-12.0, -50.0)


def vl_river_w(z):
    return 9.5 + min(1.0, max(0.0, -z / 400.0)) * 8.0


def vl_h(x, z):
    """Высота земли долины деревни."""
    ex = max(0.0, x - 95.0) + max(0.0, -72.0 - x)
    ez = max(0.0, -150.0 - z)
    e = math.hypot(ex, ez * 0.8)
    hill = smooth(0.0, 110.0, e) * 42.0 + e * 0.04 + vnoise(x, z, 0.6) * min(7.0, e * 0.12)
    if z < -240:
        hill += (math.sin(x * 0.013 + 1.0) * 0.5 + 0.5) * smooth(-240.0, -420.0, z) * 28.0
    # склоны по бокам утёса (рамка вида у самого уступа)
    hill += smooth(34.0, 66.0, abs(x)) * smooth(-34.0, 6.0, z) * (abs(VL_Y) + 4.0) * (0.7 if x > 0 else 1.0)
    d = VL_RIVER.dist(x, z, 120.0)
    w = vl_river_w(z)
    valley = 1.0 - smooth(w * 0.5, w * 0.5 + 28.0 + max(0.0, -z) * 0.12, d)
    h = VL_Y + hill * (1.0 - 0.88 * valley)
    bed = VL_Y - 1.7
    carve = smooth(w * 0.5 - 1.0, w * 0.5 + 3.0, d)
    return bed + (h - bed) * carve


VL_GRASS = (C(0x3c5838, m=M_GROUND), C(0x48643e, m=M_GROUND), C(0x547048, m=M_GROUND))
VL_FOREST = C(0x2e4228, m=M_GROUND)
VL_ROAD = C(0x9a8462, m=M_GROUND)
VL_BANK = C(0x6a5e48, m=M_GROUND)
VL_BED = C(0x262c32, m=M_STONE)
VL_ROCKG = C(0x3c3a42, m=M_STONE)


def vl_col(x, y, z):
    n = 0.5 + 0.5 * vnoise(x * 2.3, z * 2.3)
    c = cmix(VL_GRASS[0], VL_GRASS[2], n) if n > 0.5 else cmix(VL_GRASS[0], VL_GRASS[1], n * 2)
    up = y - VL_Y
    if up > 3.0:
        c = cmix(c, VL_FOREST, smooth(3.0, 14.0, up))
    if abs(x) > 14 and z > -30 and up > 4:
        c = cmix(c, VL_ROCKG, smooth(4.0, 10.0, up) * smooth(-30.0, -6.0, z))
    d = VL_RIVER.dist(x, z, 40.0)
    w = vl_river_w(z)
    if d < w * 0.5 + 3.5:
        c = cmix(VL_BANK, c, smooth(w * 0.5 + 0.5, w * 0.5 + 3.5, d))
    if d < w * 0.5:
        c = VL_BED
    if up < 2.0:
        rd = min(r.dist(x, z, 12.0) for r in VL_ROADS)
        if rd < 3.2:
            c = cmix(VL_ROAD, c, smooth(1.6, 3.2, rd))
    return c


def vl_hw(z):
    """Полуширина земли долины на глубине z (деревья ставятся только внутри)."""
    return 160.0 + max(0.0, -z) * 1.05


def vl_terrain():
    return terrain(vl_h, vl_col, 10.0, -760.0, vl_hw, ncol=112)


def vl_water():
    """Река: лента по руслу (вода на VY − 0.55), в игре — шейдер воды."""
    mb = MB()
    pts = VL_RIVER.p
    y = VL_Y - 0.55
    col = C(0x203050)
    for i in range(len(pts) - 1):
        (ax, az), (bx, bz) = pts[i], pts[i + 1]
        dx, dz = bx - ax, bz - az
        L = math.hypot(dx, dz) or 1
        nx, nz = -dz / L, dx / L
        wa = vl_river_w(az) * 0.5 + 1.8
        wb = vl_river_w(bz) * 0.5 + 1.8
        if i > 0:
            (px, pz) = pts[i - 1]
            ddx, ddz = bx - px, bz - pz
            LL = math.hypot(ddx, ddz) or 1
            pnx, pnz = -ddz / LL, ddx / LL
        else:
            pnx, pnz = nx, nz
        quad(mb, V(ax - pnx * wa, y, az - pnz * wa), V(ax + pnx * wa, y, az + pnz * wa), V(bx + nx * wb, y, bz + nz * wb), V(bx - nx * wb, y, bz - nz * wb), col, UP)
    return mb


def field_patch(mb, hf, cx, cz, w, d, ang, cols, stripes=0.0, lift=0.12, border=None):
    """Поле: прямоугольник по земле (с подъёмом lift), полосами (борозды) шириной stripes или одним цветом."""
    ca, sa = math.cos(ang), math.sin(ang)

    def P(u, v):
        x = cx + u * ca - v * sa
        z = cz + u * sa + v * ca
        return V(x, hf(x, z) + lift, z)
    nu = max(1, int(w / 9.0))
    if stripes > 0:
        nv = max(1, int(d / stripes))
    else:
        nv = max(1, int(d / 9.0))
    for j in range(nv):
        v0 = -d / 2 + d * j / nv
        v1 = -d / 2 + d * (j + 1) / nv
        c = cols[j % len(cols)] if stripes > 0 else cols[0]
        for i in range(nu):
            u0 = -w / 2 + w * i / nu
            u1 = -w / 2 + w * (i + 1) / nu
            quad(mb, P(u0, v0), P(u1, v0), P(u1, v1), P(u0, v1), c, UP)
    if border is not None:
        for (a, b) in [((-w / 2, -d / 2), (w / 2, -d / 2)), ((w / 2, -d / 2), (w / 2, d / 2)), ((w / 2, d / 2), (-w / 2, d / 2)), ((-w / 2, d / 2), (-w / 2, -d / 2))]:
            pa, pb = P(*a), P(*b)
            pa.y += 0.03
            pb.y += 0.03
            strip(mb, [pa, pb], UP, 0.9, border, 0.0)


def vl_fields(layout):
    mb = MB()
    rnd = random.Random(21)
    crops = [
        [C(0x7a5a3a, m=M_GROUND), C(0x5e7a36, m=M_GROUND)],
        [C(0x8a6a42, m=M_GROUND), C(0x6a5034, m=M_GROUND)],
        [C(0xa88e50, m=M_STRAW), C(0x8e7440, m=M_STRAW)],
        [C(0x6e8a40, m=M_GROUND), C(0x5a7434, m=M_GROUND)],
    ]
    # огороды у подножия утёса (слева и по центру), за оградами
    gardens = [(-27.0, -20.0, 14.0, 10.0, 0.1), (9.0, -16.0, 10.0, 8.0, -0.15), (-40.0, -34.0, 12.0, 9.0, 0.25)]
    fence = []
    for (cx, cz, w, d, a) in gardens:
        field_patch(mb, vl_h, cx, cz, w, d, a, rnd.choice(crops[:2]), stripes=0.9, lift=0.06)
        ca, sa = math.cos(a), math.sin(a)
        for (u0, v0, u1, v1) in [(-w / 2, -d / 2, w / 2, -d / 2), (w / 2, -d / 2, w / 2, d / 2), (w / 2, d / 2, -w / 2, d / 2), (-w / 2, d / 2, -w / 2, -d / 2)]:
            L = math.hypot(u1 - u0, v1 - v0)
            nseg = max(1, round(L / 3.0))
            for k in range(nseg):
                t = (k + 0.5) / nseg
                u = u0 + (u1 - u0) * t
                v = v0 + (v1 - v0) * t
                if k == nseg // 2 and v0 == v1 and v0 > 0:
                    continue   # калитка
                x = cx + u * ca - v * sa
                z = cz + u * sa + v * ca
                yaw = -math.atan2(v1 - v0, u1 - u0) - a
                fence.append(["vs_fence", round(x, 2), round(VL_Y, 2), round(z, 2), round(yaw, 3), round(L / nseg / 3.0, 3)])
    layout["items"] += fence
    # поля за деревней и за рекой
    for (cx, cz, w, d, a, kind) in [(-50, -110, 26, 18, 0.5, 2), (-70, -140, 22, 30, 0.45, 0), (-30, -128, 18, 14, 0.2, 3),
                                    (70, -90, 26, 18, -0.3, 2), (86, -110, 18, 20, -0.25, 1), (100, -170, 30, 22, -0.5, 3),
                                    (-110, -190, 30, 26, 0.6, 2), (40, -190, 24, 30, 0.2, 0), (-20, -200, 30, 20, 0.1, 3)]:
        dist = math.hypot(cx, cz)
        field_patch(mb, vl_h, cx, cz, w, d, a, crops[kind], stripes=1.6 if dist < 140 else 0.0, lift=0.12 + dist * 0.0015, border=VL_GRASS[0] if dist < 160 else None)
    return mb


def vl_mountains():
    mb = MB()
    lo, mid, hi = C(0x2a3448), C(0x3e4a62), C(0x5a6680)

    def colf(h, x, z):
        t = smooth(10.0, 150.0, h)
        return cmix(cmix(lo, mid, min(1.0, t * 2)), hi, max(0.0, t * 2 - 1))
    rnd = random.Random(13)
    pk = [(x + rnd.uniform(-20, 20), rnd.uniform(70, 170) * (1.25 if abs(x + 40) < 120 else 1.0), rnd.uniform(70, 120)) for x in range(-680, 700, 85)]
    ridge_range(mb, -760, 760, -560, 70, 110, 6, pk, VL_Y + 10, colf, 3, jag=0.08)
    lo2, mid2 = C(0x1e2a2a), C(0x30403c)
    pk2 = [(x + rnd.uniform(-15, 15), rnd.uniform(30, 75), rnd.uniform(55, 90)) for x in range(-640, 680, 70)]
    ridge_range(mb, -680, 700, -420, 55, 90, 5, pk2, VL_Y + 16, lambda h, x, z: cmix(lo2, mid2, smooth(0.0, 60.0, h)), 4, jag=0.1)
    # дальние пики — бледнее в дымке
    far = C(0x4c5674)
    pk3 = [(x + rnd.uniform(-30, 30), rnd.uniform(140, 240), rnd.uniform(90, 140)) for x in range(-800, 820, 120)]
    ridge_range(mb, -860, 860, -690, 50, 80, 4, pk3, VL_Y + 20, lambda h, x, z: cmix(far, C(0x6c7494), smooth(60.0, 220.0, h)), 5, jag=0.06)
    return mb


def vl_sky():
    zen, mid, hor, pink = C(0x0c0e26), C(0x1e2450), C(0x3e3e70), C(0x7a5a86)

    def colf(az, el):
        a = math.cos(az)            # 1 — впереди (−Z), где догорает закат
        e = max(0.0, el)
        c = cmix(hor, mid, smooth(0.04, 0.35, e))
        c = cmix(c, zen, smooth(0.35, 1.2, e))
        glowk = max(0.0, a) ** 2 * (1.0 - smooth(0.0, 0.22, e))
        c = cmix(c, pink, glowk * 0.75)
        if el < 0:
            c = hor
        return glow(c)
    mb = sky_dome(colf)
    rnd = random.Random(77)
    R = 545.0
    # звёзды
    for k in range(320):
        az = rnd.uniform(0, 2 * math.pi)
        el = math.asin(rnd.uniform(0.12, 1.0) ** 0.7)
        p = sph(az, el, R)
        s = rnd.uniform(0.5, 1.4)
        U, W = basis_at(p)
        c = G(0xdfe6ff, rnd.uniform(0.5, 1.0))
        tri(mb, (p + U * s, p + W * s, p - U * s * 0.6 - W * s * 0.6), (c, c, c), up=False)
        fix_inward(mb)
    # полумесяц и ореол
    md = V(0.24, 0.42, -0.87).normalized()
    mc = md * 520.0
    U, W = basis_at(md)
    skyAt = lambda p: colf(math.atan2(p.x, -p.z), math.asin(max(-1.0, min(1.0, p.normalized().y))))
    fan(mb, mc + md * 4, U, W, 34.0, 28, glow(cmix(colf(math.atan2(md.x, -md.z), math.asin(md.y)), C(0x9aa0d8), 0.35)), skyAt, -md)
    moon = G(0xfff2c8)
    pts_o = [mc + U * (9.0 * math.cos(a)) + W * (9.0 * math.sin(a)) for a in [math.pi * 0.5 + math.pi * k / 12 for k in range(13)]]
    pts_i = [mc + U * (2.8 + 5.8 * math.cos(a)) + W * (9.0 * math.sin(a) * 0.98) for a in [math.pi * 0.5 + math.pi * k / 12 for k in range(13)]]
    for k in range(12):
        tri(mb, (pts_o[k], pts_o[k + 1], pts_i[k + 1]), (moon, moon, moon), up=False)
        fix_inward(mb)
        tri(mb, (pts_o[k], pts_i[k + 1], pts_i[k]), (moon, moon, moon), up=False)
        fix_inward(mb)
    # облака: тёмные ленты у горизонта со светлой кромкой
    for k in range(16):
        az = rnd.uniform(-1.5, 1.5) if k < 11 else rnd.uniform(0, 2 * math.pi)
        el = rnd.uniform(0.06, 0.26)
        d = sph(az, el, 1.0)
        Wv = V(0, 1, 0) - d * d.y
        Wv.normalize()
        Uv = d.cross(Wv).normalized()
        base = d * (R - 8 - k)
        w = rnd.uniform(26, 60)
        lit = max(0.0, d.dot(md)) ** 4
        dark = glow(cmix(C(0x1c2040), C(0x2a2c54), lit))
        rim = glow(cmix(C(0x3a3c6a), C(0x8a8cc0), lit))
        for i in range(rnd.randint(4, 7)):
            c = base + Uv * (rnd.uniform(-1.4, 1.4) * w) + Wv * (rnd.uniform(-0.15, 0.35) * w * 0.3) - d * (i * 1.0)
            rx = w * rnd.uniform(0.45, 0.9)
            ry = rx * rnd.uniform(0.16, 0.3)
            pts = []
            cols = []
            for e in range(14):
                a = 2 * math.pi * e / 14
                pts.append(c + Uv * (rx * math.cos(a)) + Wv * (ry * math.sin(a) * (0.6 if math.sin(a) < 0 else 1.0)))
                cols.append(cmix(dark, rim, max(0.0, math.sin(a)) ** 1.5))
            for e in range(14):
                tri(mb, (c, pts[e], pts[(e + 1) % 14]), (dark, cols[e], cols[(e + 1) % 14]), up=False)
                fix_inward(mb)
    return mb


# ====================================================================================================
# «Королевство людей»: день, город в стенах на холме, собор, замок, море, поля, акведуки
# ====================================================================================================
KG_RIVER_R = Line(catmull([(300, -190), (230, -150), (170, -112), (128, -84), (106, -52), (104, -20), (124, 8), (160, 24)], 6))
KG_RIVER_L = Line(catmull([(-46, -122), (-84, -150), (-118, -192), (-150, -238), (-182, -280), (-200, -330)], 6))
KG_CITY = (0.0, -205.0)
KG_RX, KG_RZ = 108.0, 80.0
KG_HILL = (38.0, -258.0)
KG_GATE = (0.0, KG_CITY[1] + KG_RZ)
KG_ROADS = [Line(catmull(p, 5)) for p in [
    [(2, -2), (-6, -22), (-8, -50), (-4, -90), (0, -124)],
    [(-8, -50), (-40, -62), (-80, -78), (-130, -96), (-200, -120)],
    [(-4, -90), (40, -96), (80, -84), (106, -70), (150, -60), (220, -66)],
    [(0, -124), (0, -160), (14, -210), (30, -245)],
]]


def kg_coast(x):
    return -350.0 + 95.0 * math.exp(-((x + 230.0) / 130.0) ** 2) - 280.0 * smooth(140.0, 380.0, x)


def kg_in_city(x, z, pad=0.0):
    return ((x - KG_CITY[0]) / (KG_RX + pad)) ** 2 + ((z - KG_CITY[1]) / (KG_RZ + pad)) ** 2 < 1.0


def kg_h(x, z):
    s = z - kg_coast(x)
    land = KG_Y + 0.0
    ex = max(0.0, x - 150.0) + max(0.0, -140.0 - x)
    hill = smooth(0.0, 140.0, ex) * 30.0 + vnoise(x, z, 0.5) * min(5.0, ex * 0.06)
    hill += (vnoise(x * 0.6, z * 0.6, 1.0) * 0.5 + 0.5) * 3.0 * smooth(20.0, 80.0, abs(x))
    # береговые обрывы слева
    hill += 26.0 * smooth(-110.0, -260.0, x) * smooth(0.0, 30.0, s) * (1.0 - smooth(-300.0, -200.0, z) * 0.3)
    # холм замка
    dh = math.hypot(x - KG_HILL[0], z - KG_HILL[1])
    hill += 20.0 * (1.0 - smooth(22.0, 70.0, dh))
    # склоны по бокам утёса
    hill += smooth(36.0, 70.0, abs(x)) * smooth(-36.0, 6.0, z) * (abs(KG_Y) + 3.0) * (0.8 if x > 0 else 1.0)
    # реки
    for R in (KG_RIVER_R, KG_RIVER_L):
        d = R.dist(x, z, 60.0)
        valley = 1.0 - smooth(6.0, 30.0, d)
        hill *= 1.0 - 0.8 * valley
    h = land + hill
    for R in (KG_RIVER_R, KG_RIVER_L):
        d = R.dist(x, z, 30.0)
        if d < 9.0:
            bed = KG_Y - 1.8
            h = bed + (h - bed) * smooth(4.0, 8.5, d)
    # море
    if s < 14.0:
        sea = KG_Y - 5.0
        h = sea + (h - sea) * smooth(-10.0, 14.0, s)
    return h


KG_GRASS = (C(0x5e8a3c, m=M_GROUND), C(0x76a048, m=M_GROUND), C(0x92b456, m=M_GROUND))
KG_ROAD = C(0xc8b48a, m=M_GROUND)
KG_SAND = C(0xd8c89a, m=M_GROUND)
KG_SEAF = C(0x3a6a76, m=M_STONE)
KG_CLIFF = C(0x9a9078, m=M_STONE)
KG_COBBLE = C(0x9a8c7a, m=M_STONE)


def kg_col(x, y, z):
    n = 0.5 + 0.5 * vnoise(x * 1.8, z * 1.8)
    c = cmix(KG_GRASS[0], KG_GRASS[2], n)
    s = z - kg_coast(x)
    if s < 6.0:
        c = cmix(KG_SEAF, KG_SAND, smooth(-6.0, 4.0, s))
    elif s < 18.0:
        c = cmix(KG_SAND, c, smooth(6.0, 18.0, s))
    if x < -110 and 4.0 < s < 40.0:
        c = cmix(c, KG_CLIFF, smooth(-110.0, -170.0, x) * (1.0 - smooth(14.0, 40.0, s)))
    if abs(x) > 16 and z > -34 and y - KG_Y > 4:
        c = cmix(c, KG_CLIFF, smooth(4.0, 12.0, y - KG_Y) * smooth(-34.0, -8.0, z))
    if kg_in_city(x, z, -2.0):
        c = KG_COBBLE
    for R in (KG_RIVER_R, KG_RIVER_L):
        d = R.dist(x, z, 20.0)
        if d < 10.0:
            c = cmix(C(0x7a6a50, m=M_GROUND), c, smooth(7.0, 10.0, d))
    if y - KG_Y < 3.0:
        rd = min(r.dist(x, z, 12.0) for r in KG_ROADS)
        if rd < 3.6:
            c = cmix(KG_ROAD, c, smooth(1.8, 3.6, rd))
    return c


def kg_hw(z):
    return 170.0 + max(0.0, -z) * 1.1


def kg_terrain():
    return terrain(kg_h, kg_col, 10.0, -760.0, kg_hw, ncol=112)


def kg_water():
    """Море (большая плоскость до горизонта) и две реки."""
    mb = MB()
    y = KG_Y - 1.0
    col = C(0x2a6a9a)
    for i in range(24):
        x0 = -900 + 1800 * i / 24
        x1 = -900 + 1800 * (i + 1) / 24
        z0 = min(kg_coast(x0), kg_coast(x1)) + 30.0
        quad(mb, V(x0, y, -900), V(x1, y, -900), V(x1, y, z0), V(x0, y, z0), col, UP)
    for R in (KG_RIVER_R, KG_RIVER_L):
        pts = R.p
        for i in range(len(pts) - 1):
            (ax, az), (bx, bz) = pts[i], pts[i + 1]
            dx, dz = bx - ax, bz - az
            L = math.hypot(dx, dz) or 1
            nx, nz = -dz / L, dx / L
            w = 6.5
            quad(mb, V(ax - nx * w, KG_Y - 0.7, az - nz * w), V(ax + nx * w, KG_Y - 0.7, az + nz * w), V(bx + nx * w, KG_Y - 0.7, bz + nz * w), V(bx - nx * w, KG_Y - 0.7, bz - nz * w), col, UP)
    return mb


KG_ROOFS = [C(0xb8583a, m=M_STONE), C(0xa64a30, m=M_STONE), C(0xc8683e, m=M_STONE), C(0x9a4430, m=M_STONE), C(0xb86a48, m=M_STONE)]
KG_WALLS = [C(0xe6dcc4, m=M_STONE), C(0xd8ccb0, m=M_STONE), C(0xeee4d0, m=M_STONE), C(0xcfc2a4, m=M_STONE)]
KG_STONE, KG_STONE_HI, KG_STONE_DK = C(0xc4bcac, m=M_STONE), C(0xdcd6c8, m=M_STONE), C(0x8e8676, m=M_STONE)
KG_BLUE, KG_BLUE_DK = C(0x46587e, m=M_STONE), C(0x2e3a56, m=M_STONE)
KG_SLATE = C(0x4a4e5a, m=M_STONE)


def simple_house(mb, cx, y, cz, w, d, h, rh, yaw, wall, roofc, rnd):
    """Дальний городской дом: коробка + двускатная крыша (без днища и толщины), окна-штрихи."""
    ca, sa = math.cos(yaw), math.sin(yaw)

    def P(u, yy, v):
        return V(cx + u * ca - v * sa, yy, cz + u * sa + v * ca)
    hw, hd = w / 2, d / 2
    y0 = y - 0.5
    y1 = y + h
    nF = V(-sa, 0, ca)
    nR = V(ca, 0, sa)
    quad(mb, P(-hw, y0, hd), P(hw, y0, hd), P(hw, y1, hd), P(-hw, y1, hd), wall, nF)
    quad(mb, P(hw, y0, -hd), P(-hw, y0, -hd), P(-hw, y1, -hd), P(hw, y1, -hd), wall, -nF)
    side = kmul(wall, 0.93)
    quad(mb, P(hw, y0, hd), P(hw, y0, -hd), P(hw, y1, -hd), P(hw, y1, hd), side, nR)
    quad(mb, P(-hw, y0, -hd), P(-hw, y0, hd), P(-hw, y1, hd), P(-hw, y1, -hd), side, -nR)
    mb.poly([P(hw, y1, -hd), P(hw, y1, hd), P(hw, y1 + rh, 0)], side, nR)
    mb.poly([P(-hw, y1, hd), P(-hw, y1, -hd), P(-hw, y1 + rh, 0)], side, -nR)
    o = 0.35
    k = rh / hd
    ye = y1 - o * k
    dk = kmul(roofc, 0.78)
    quad(mb, P(-hw - 0.3, ye, hd + o), P(hw + 0.3, ye, hd + o), P(hw + 0.3, y1 + rh, 0), P(-hw - 0.3, y1 + rh, 0), roofc, V(0, 1, 0) + nF)
    quad(mb, P(hw + 0.3, ye, -hd - o), P(-hw - 0.3, ye, -hd - o), P(-hw - 0.3, y1 + rh, 0), P(hw + 0.3, y1 + rh, 0), dk, V(0, 1, 0) - nF)
    # окна — тёмные штрихи на фасаде
    win = C(0x3a3a46, m=M_STONE)
    nw = max(1, int(w / 1.8))
    for r in range(max(1, int(h / 2.6))):
        yy = y0 + 1.6 + r * 2.6
        if yy + 0.8 > y1:
            break
        for i in range(nw):
            u = -hw + w * (i + 0.5) / nw
            for sgn, nn in ((1, nF), (-1, -nF)):
                a = P(u - 0.3, yy, sgn * (hd + 0.06))
                b = P(u + 0.3, yy, sgn * (hd + 0.06))
                c = P(u + 0.3, yy + 0.9, sgn * (hd + 0.06))
                dd = P(u - 0.3, yy + 0.9, sgn * (hd + 0.06))
                quad(mb, a, b, c, dd, win, nn)


def merlons_ring(mb, pts, y, h, w, gap, t, col, out_dir):
    """Зубцы вдоль ломаной pts на высоте y."""
    for i in range(len(pts) - 1):
        a, b = pts[i], pts[i + 1]
        L = (b - a).length
        if L < 1e-3:
            continue
        T = (b - a) / L
        n = int(L / (w + gap))
        for k in range(n):
            c = a + T * ((k + 0.5) * (w + gap))
            o = out_dir(c)
            nn = o
            pp = [c + T * (w / 2) + nn * 0.0, c - T * (w / 2), c + T * (w / 2) - nn * t, c - T * (w / 2) - nn * t]
            hull(mb, [p + V(0, yy, 0) for p in pp for yy in (y, y + h)], lambda q: kmul(col, 1.12) if q.y > 0.5 else col)


def kg_tower(mb, cx, y, cz, s, h, roof=None, round_=False, crenel=True):
    if round_:
        lathe(mb, [(s * 0.55, y - 1), (s * 0.55, y + h)], 12, KG_STONE, c=(cx, 0, cz), cap0=False)
        if crenel:
            lathe(mb, [(s * 0.62, y + h), (s * 0.62, y + h + 1.2)], 12, KG_STONE_HI, c=(cx, 0, cz), cap0=True)
        if roof is not None:
            lathe(mb, [(s * 0.72, y + h + (1.2 if crenel else 0.0)), (0.0, y + h + s * 1.6)], 12, roof, c=(cx, 0, cz), colf=lambda j: roof)
        return y + h + s * 1.6
    cbox(mb, (cx, y + h / 2 - 0.5, cz), (s, h + 1, s), 0.05, KG_STONE, KG_STONE_HI)
    if crenel:
        for (dx, dz) in [(-1, -1), (1, -1), (-1, 1), (1, 1), (0, -1), (0, 1), (-1, 0), (1, 0)]:
            cbox(mb, (cx + dx * (s / 2 - 0.4), y + h + 0.55, cz + dz * (s / 2 - 0.4)), (0.8, 1.1, 0.8), 0.03, KG_STONE, KG_STONE_HI)
    if roof is not None:
        lathe(mb, [(s * 0.72, y + h + 0.2), (0.0, y + h + s * 1.5)], 4, roof, c=(cx, 0, cz), phase=math.pi / 4, colf=lambda j: roof)
        return y + h + s * 1.5
    return y + h + 1.1


def flag(mb, top, col, size=2.4):
    pole = C(0x4a4038, m=M_WOOD)
    tube(mb, [top, top + V(0, size * 1.4, 0)], 0.08, 0.06, pole, segs=4)
    p = top + V(0, size * 1.35, 0)
    mb.poly([p, p + V(size, -size * 0.18, 0.2), p + V(size * 0.9, -size * 0.5, 0.25), p + V(0, -size * 0.55, 0)], col, V(0, 0, 1))
    mb.poly([p, p + V(0, -size * 0.55, 0), p + V(size * 0.9, -size * 0.5, 0.25), p + V(size, -size * 0.18, 0.2)], kmul(col, 0.85), V(0, 0, -1))


def kg_city(layout):
    mb = MB()
    rnd = random.Random(404)
    cx, cz = KG_CITY
    # внешняя стена с башнями
    N = 64
    ring = []
    for k in range(N + 1):
        a = 2 * math.pi * k / N
        x = cx + KG_RX * math.sin(a)
        z = cz + KG_RZ * math.cos(a)
        ring.append(V(x, kg_h(x, z), z))
    WH = 11.0
    for k in range(N):
        a, b = ring[k], ring[k + 1]
        mid = (a + b) / 2
        if abs(mid.x - KG_GATE[0]) < 7 and mid.z > cz:
            continue   # проём ворот
        o = V(mid.x - cx, 0, mid.z - cz).normalized()
        a0, b0 = a + o * 1.5, b + o * 1.5
        a1, b1 = a - o * 1.5, b - o * 1.5
        yb = min(a.y, b.y) - 2
        quad(mb, V(a0.x, yb, a0.z), V(b0.x, yb, b0.z), V(b0.x, b.y + WH, b0.z), V(a0.x, a.y + WH, a0.z), KG_STONE, o)
        quad(mb, V(b1.x, yb, b1.z), V(a1.x, yb, a1.z), V(a1.x, a.y + WH, a1.z), V(b1.x, b.y + WH, b1.z), KG_STONE_DK, -o)
        quad(mb, V(a0.x, a.y + WH, a0.z), V(b0.x, b.y + WH, b0.z), V(b1.x, b.y + WH, b1.z), V(a1.x, a.y + WH, a1.z), KG_STONE_HI, UP)
        # полоса у подножия
        strip(mb, [V(a0.x, a.y + 0.6, a0.z), V(b0.x, b.y + 0.6, b0.z)], o, 1.2, KG_STONE_DK, 0.06)
        merlons_ring(mb, [V(a0.x, 0, a0.z), V(b0.x, 0, b0.z)], (a.y + b.y) / 2 + WH, 1.1, 1.0, 1.0, 0.7, KG_STONE, lambda c, o=o: o)
    for k in range(0, N, 4):
        p = ring[k]
        if abs(p.x - KG_GATE[0]) < 12 and p.z > cz:
            continue
        rt = (k // 4) % 3 == 0
        top = kg_tower(mb, p.x, p.y, p.z, 7.0, 16.0, KG_BLUE if rt else None, round_=rt)
        if rt and rnd.random() < 0.5:
            flag(mb, V(p.x, top, p.z), C(0xf0f0f0), 2.0)
    # надвратная башня
    gx, gz = KG_GATE
    gy = kg_h(gx, gz)
    for sx in (-1, 1):
        top = kg_tower(mb, gx + sx * 7.5, gy, gz, 8.0, 19.0, KG_BLUE, round_=True)
        flag(mb, V(gx + sx * 7.5, top, gz), C(0xf4f4f8), 2.2)
    cbox(mb, (gx, gy + 9, gz), (9.0, 18.0, 6.0), 0.05, KG_STONE, KG_STONE_HI)
    mb.poly([V(gx - 2.6, gy, gz + 3.05), V(gx + 2.6, gy, gz + 3.05), V(gx + 2.6, gy + 5.0, gz + 3.05), V(gx, gy + 7.2, gz + 3.05), V(gx - 2.6, gy + 5.0, gz + 3.05)], C(0x1c1814), V(0, 0, 1))
    for k in range(5):
        cbox(mb, (gx - 3.6 + k * 1.8, gy + 18.6, gz + 2.6), (1.0, 1.2, 0.8), 0.03, KG_STONE, KG_STONE_HI)
    # внутренняя стена вокруг холма замка
    hx, hz = KG_HILL
    ring2 = []
    for k in range(41):
        a = 2 * math.pi * k / 40
        x = hx + 40.0 * math.sin(a)
        z = hz + 34.0 * math.cos(a)
        ring2.append(V(x, kg_h(x, z), z))
    for k in range(40):
        a, b = ring2[k], ring2[k + 1]
        mid = (a + b) / 2
        o = V(mid.x - hx, 0, mid.z - hz).normalized()
        a0, b0 = a + o * 1.2, b + o * 1.2
        a1, b1 = a - o * 1.2, b - o * 1.2
        yb = min(a.y, b.y) - 3
        quad(mb, V(a0.x, yb, a0.z), V(b0.x, yb, b0.z), V(b0.x, b.y + 8, b0.z), V(a0.x, a.y + 8, a0.z), KG_STONE, o)
        quad(mb, V(a0.x, a.y + 8, a0.z), V(b0.x, b.y + 8, b0.z), V(b1.x, b.y + 8, b1.z), V(a1.x, a.y + 8, a1.z), KG_STONE_HI, UP)
        merlons_ring(mb, [V(a0.x, 0, a0.z), V(b0.x, 0, b0.z)], (a.y + b.y) / 2 + 8, 1.0, 0.9, 0.9, 0.6, KG_STONE, lambda c, o=o: o)
        if k % 5 == 0:
            top = kg_tower(mb, a.x, a.y, a.z, 6.0, 13.0, KG_BLUE, round_=True)
    # замок на вершине
    top_y = kg_h(hx, hz)
    cbox(mb, (hx, top_y + 7, hz), (30.0, 16.0, 22.0), 0.1, KG_STONE_HI, KG_STONE_HI)
    for (dx, dz, s, h) in [(-14, -10, 7, 24), (14, -10, 7, 24), (-14, 10, 7, 20), (14, 10, 7, 20), (0, 13, 8, 22), (-6, -2, 10, 36), (8, -4, 6, 30)]:
        top = kg_tower(mb, hx + dx, top_y, hz + dz, s, h, KG_BLUE, round_=True)
        if rnd.random() < 0.8:
            flag(mb, V(hx + dx, top, hz + dz), C(0xf6f6fa) if rnd.random() < 0.6 else C(0x4a6ab0), 2.6)
    # дворцовые крыши
    for (dx, dz, w, d, h) in [(0, 0, 26, 12, 18), (-4, 8, 16, 8, 14), (6, -8, 14, 8, 15)]:
        simple_house(mb, hx + dx, top_y, hz + dz, w, d, h, 5.0, 0.0, KG_STONE_HI, KG_BLUE, rnd)
    # собор: неф вдоль Z, фасад с двумя башнями к зрителю
    sx_, sz_ = -34.0, -176.0
    sy = kg_h(sx_, sz_)
    cath = C(0xd8d0bc, m=M_STONE)
    cbox(mb, (sx_, sy + 9, sz_ - 16), (14.0, 18.0, 34.0), 0.1, cath, KG_STONE_HI)
    hull(mb, [V(sx_ - 7.4, sy + 18, sz_ + 1), V(sx_ + 7.4, sy + 18, sz_ + 1), V(sx_ - 7.4, sy + 18, sz_ - 33), V(sx_ + 7.4, sy + 18, sz_ - 33),
              V(sx_, sy + 27, sz_ + 1), V(sx_, sy + 27, sz_ - 33)], lambda n: KG_SLATE if n.y > 0.2 else kmul(KG_SLATE, 0.7))
    cbox(mb, (sx_, sy + 8, sz_ - 22), (30.0, 16.0, 10.0), 0.1, cath, KG_STONE_HI)
    hull(mb, [V(sx_ - 15, sy + 16, sz_ - 17), V(sx_ + 15, sy + 16, sz_ - 17), V(sx_ - 15, sy + 16, sz_ - 27), V(sx_ + 15, sy + 16, sz_ - 27),
              V(sx_ - 15, sy + 23, sz_ - 22), V(sx_ + 15, sy + 23, sz_ - 22)], lambda n: KG_SLATE if n.y > 0.2 else kmul(KG_SLATE, 0.7))
    for sxx in (-1, 1):
        tx = sx_ + sxx * 5.5
        cbox(mb, (tx, sy + 17, sz_ + 3), (7.0, 34.0, 7.0), 0.1, cath, KG_STONE_HI)
        for yy in (12.0, 22.0, 29.0):
            quad(mb, V(tx - 1.0, sy + yy, sz_ + 6.56), V(tx + 1.0, sy + yy, sz_ + 6.56), V(tx + 1.0, sy + yy + 4.0, sz_ + 6.56), V(tx - 1.0, sy + yy + 4.0, sz_ + 6.56), C(0x3a3a48, m=M_STONE), V(0, 0, 1))
        lathe(mb, [(4.4, sy + 34), (0.0, sy + 52)], 8, KG_SLATE, c=(tx, 0, sz_ + 3), phase=math.pi / 8, colf=lambda j: KG_SLATE)
        for (ddx, ddz) in [(-3.2, -3.2), (3.2, -3.2), (-3.2, 3.2), (3.2, 3.2)]:
            lathe(mb, [(0.6, sy + 34), (0.0, sy + 39)], 4, KG_STONE_HI, c=(tx + ddx, 0, sz_ + 3 + ddz), colf=lambda j: KG_STONE_HI)
    fan(mb, V(sx_, sy + 20, sz_ + 6.6), V(1, 0, 0), V(0, 1, 0), 2.6, 12, C(0x6a4a8a, m=M_GEM), C(0x3a2a5a, m=M_GEM), V(0, 0, 1))
    mb.poly([V(sx_ - 2.2, sy, sz_ + 6.6), V(sx_ + 2.2, sy, sz_ + 6.6), V(sx_ + 2.2, sy + 6, sz_ + 6.6), V(sx_, sy + 8.5, sz_ + 6.6), V(sx_ - 2.2, sy + 6, sz_ + 6.6)], C(0x2a2018), V(0, 0, 1))
    # вторая церковь справа
    cx2, cz2 = 62.0, -176.0
    cy2 = kg_h(cx2, cz2)
    simple_house(mb, cx2, cy2, cz2, 9.0, 20.0, 11.0, 5.0, 0.0, C(0xd0c8b4, m=M_STONE), KG_SLATE, rnd)
    cbox(mb, (cx2, cy2 + 10, cz2 + 11), (5.0, 22.0, 5.0), 0.05, C(0xd0c8b4, m=M_STONE), KG_STONE_HI)
    lathe(mb, [(3.4, cy2 + 21), (0.0, cy2 + 34)], 8, KG_SLATE, c=(cx2, 0, cz2 + 11), phase=math.pi / 8, colf=lambda j: KG_SLATE)
    # дома: плотно внутри стен, кроме улицы к замку, собора, холма и пустыря у стены
    placed = []
    avenue = KG_ROADS[3]
    for k in range(4000):
        x = cx + rnd.uniform(-KG_RX, KG_RX)
        z = cz + rnd.uniform(-KG_RZ, KG_RZ)
        if not kg_in_city(x, z, -9.0):
            continue
        if math.hypot(x - hx, z - hz) < 44:
            continue
        if abs(x - sx_) < 18 and sz_ - 40 < z < sz_ + 12:
            continue
        if abs(x - cx2) < 9 and cz2 - 14 < z < cz2 + 16:
            continue
        if avenue.dist(x, z, 10.0) < 6.0:
            continue
        w = rnd.uniform(4.5, 7.5)
        d = rnd.uniform(4.5, 7.0)
        if any((x - px) ** 2 + (z - pz) ** 2 < ((w + pw) * 0.52) ** 2 for (px, pz, pw) in placed):
            continue
        placed.append((x, z, w))
        ang = math.atan2(x - cx, z - cz)
        yaw = -ang + rnd.choice([0.0, math.pi / 2]) + rnd.uniform(-0.12, 0.12)
        simple_house(mb, x, kg_h(x, z), z, w, d, rnd.uniform(5.0, 9.5), rnd.uniform(2.2, 3.4), yaw, rnd.choice(KG_WALLS), rnd.choice(KG_ROOFS), rnd)
        if len(placed) > 520:
            break
    print("[vista] city houses:", len(placed))
    # предместья у стен и дома вдоль дорог
    for k in range(1200):
        x = rnd.uniform(-170, 170)
        z = rnd.uniform(-300, -110)
        if kg_in_city(x, z, 6.0) or z < kg_coast(x) + 20:
            continue
        rd = min(r.dist(x, z, 20.0) for r in KG_ROADS)
        if rd > 12 or rd < 5:
            continue
        if any((x - px) ** 2 + (z - pz) ** 2 < 64 for (px, pz, pw) in placed):
            continue
        placed.append((x, z, 5))
        simple_house(mb, x, kg_h(x, z), z, rnd.uniform(4, 6.5), rnd.uniform(4, 6), rnd.uniform(4, 6), rnd.uniform(2.2, 3.0), rnd.uniform(0, math.pi), rnd.choice(KG_WALLS), rnd.choice(KG_ROOFS), rnd)
    # город на побережье слева
    tx_, tz_ = -250.0, -300.0
    for k in range(600):
        x = tx_ + rnd.uniform(-46, 46)
        z = tz_ + rnd.uniform(-34, 34)
        if ((x - tx_) / 46) ** 2 + ((z - tz_) / 34) ** 2 > 1 or z < kg_coast(x) + 8:
            continue
        if any((x - px) ** 2 + (z - pz) ** 2 < 36 for (px, pz, pw) in placed):
            continue
        placed.append((x, z, 5))
        simple_house(mb, x, kg_h(x, z), z, rnd.uniform(4, 7), rnd.uniform(4, 6), rnd.uniform(4.5, 8), rnd.uniform(2.2, 3.2), rnd.uniform(0, math.pi), rnd.choice(KG_WALLS), rnd.choice(KG_ROOFS), rnd)
    ty = kg_h(tx_, tz_)
    cbox(mb, (tx_, ty + 11, tz_), (6, 22, 6), 0.05, C(0xd0c8b4, m=M_STONE), KG_STONE_HI)
    lathe(mb, [(4.0, ty + 22), (0.0, ty + 36)], 8, KG_SLATE, c=(tx_, 0, tz_), phase=math.pi / 8, colf=lambda j: KG_SLATE)
    ring3 = []
    for k in range(33):
        a = 2 * math.pi * k / 32
        x = tx_ + 50 * math.sin(a)
        z = tz_ + 38 * math.cos(a)
        ring3.append(V(x, kg_h(x, z), z))
    for k in range(32):
        a, b = ring3[k], ring3[k + 1]
        if min(a.z - kg_coast(a.x), b.z - kg_coast(b.x)) < 4:
            continue
        mid = (a + b) / 2
        o = V(mid.x - tx_, 0, mid.z - tz_).normalized()
        quad(mb, V(a.x, a.y - 2, a.z), V(b.x, b.y - 2, b.z), V(b.x, b.y + 8, b.z), V(a.x, a.y + 8, a.z), KG_STONE, o)
        quad(mb, V(b.x, b.y - 2, b.z), V(a.x, a.y - 2, a.z), V(a.x, a.y + 8, a.z), V(b.x, b.y + 8, b.z), KG_STONE_DK, -o)
        if k % 4 == 0:
            kg_tower(mb, a.x, a.y, a.z, 5.0, 11.0, KG_BLUE, round_=True)
    # акведук слева и арочные мосты справа
    def arcade(p0, p1, h, n, w=4.0, tiers=1):
        p0 = V(p0[0], 0, p0[1])
        p1 = V(p1[0], 0, p1[1])
        T = (p1 - p0)
        L = T.length
        T.normalize()
        Nn = V(-T.z, 0, T.x)
        top = max(kg_h(p0.x, p0.z), kg_h(p1.x, p1.z)) + h
        span = L / n
        for sgn in (1, -1):
            for i in range(n):
                for kk in range(8):
                    a0 = math.pi * kk / 8
                    a1 = math.pi * (kk + 1) / 8
                    c = p0 + T * (span * (i + 0.5))
                    r = span * 0.38
                    xa = c + T * (-math.cos(a0) * r)
                    xb = c + T * (-math.cos(a1) * r)
                    ya = top - 2.2 - r + math.sin(a0) * r
                    yb = top - 2.2 - r + math.sin(a1) * r
                    quad(mb, V(xa.x, ya, xa.z) + Nn * (sgn * w / 2), V(xb.x, yb, xb.z) + Nn * (sgn * w / 2), V(xb.x, top, xb.z) + Nn * (sgn * w / 2), V(xa.x, top, xa.z) + Nn * (sgn * w / 2), KG_STONE, Nn * sgn)
                q0 = p0 + T * (span * i)
                gy0 = kg_h(q0.x, q0.z) - 2
                pw = span * 0.12
                for (u0, u1) in ((-pw, pw),):
                    a_ = q0 + T * u0
                    b_ = q0 + T * u1
                    yy = top - 2.2 - span * 0.38
                    quad(mb, V(a_.x, gy0, a_.z) + Nn * (sgn * w / 2), V(b_.x, gy0, b_.z) + Nn * (sgn * w / 2), V(b_.x, yy + 0.01, b_.z) + Nn * (sgn * w / 2), V(a_.x, yy + 0.01, a_.z) + Nn * (sgn * w / 2), KG_STONE, Nn * sgn)
        a_ = p0
        b_ = p1
        quad(mb, V(a_.x, top, a_.z) + Nn * (w / 2), V(b_.x, top, b_.z) + Nn * (w / 2), V(b_.x, top, b_.z) - Nn * (w / 2), V(a_.x, top, a_.z) - Nn * (w / 2), KG_STONE_HI, UP)
    arcade((-30, -128), (-128, -160), 16.0, 9)
    arcade((96, -124), (212, -128), 12.0, 10, w=5.0)
    arcade((86, -60), (128, -50), 7.0, 4, w=5.5)
    # сторожевые вышки на полях
    for (x, z) in [(-120, -60), (150, -30), (-190, -170), (200, -200)]:
        y = kg_h(x, z)
        kg_tower(mb, x, y, z, 4.5, 10.0, C(0x8a4a30, m=M_WOOD))
    return mb


def kg_fields(layout):
    mb = MB()
    rnd = random.Random(55)
    pal = [[C(0xd8b048, m=M_STRAW), C(0xc4a040, m=M_STRAW)], [C(0x8ab048, m=M_GROUND), C(0x7aa040, m=M_GROUND)],
           [C(0xa8c060, m=M_GROUND), C(0x98b056, m=M_GROUND)], [C(0x9a7048, m=M_GROUND), C(0x8a6040, m=M_GROUND)],
           [C(0xe2c862, m=M_STRAW), C(0xd0b452, m=M_STRAW)], [C(0x6a9a3e, m=M_GROUND), C(0x5e8c38, m=M_GROUND)]]
    hedge = C(0x3e6a2c, m=M_FUR)
    placed = []
    for k in range(900):
        x = rnd.uniform(-260, 280)
        z = rnd.uniform(-330, -24)
        if abs(x) < 26 and z > -60:
            continue
        if kg_in_city(x, z, 14.0) or z < kg_coast(x) + 22:
            continue
        if math.hypot(x + 250, z + 300) < 60:
            continue
        if min(r.dist(x, z, 20.0) for r in KG_ROADS) < 9:
            continue
        if min(R.dist(x, z, 20.0) for R in (KG_RIVER_R, KG_RIVER_L)) < 12:
            continue
        dist = math.hypot(x, z)
        w = rnd.uniform(18, 34) * (1.0 + dist / 500)
        d = rnd.uniform(14, 28) * (1.0 + dist / 500)
        if any(abs(x - px) < (w + pw) * 0.5 and abs(z - pz) < (d + pd) * 0.5 for (px, pz, pw, pd) in placed):
            continue
        placed.append((x, z, w, d))
        ang = rnd.uniform(-0.15, 0.15)
        field_patch(mb, kg_h, x, z, w * 0.95, d * 0.95, ang, rnd.choice(pal), stripes=2.2 if dist < 120 else 0.0,
                    lift=0.15 + dist * 0.0018, border=hedge if dist < 240 else None)
    print("[vista] kingdom fields:", len(placed))
    return mb


# ---------- дома хутора у подножия утёса (королевство) ----------
DAY_WIN = C(0x343846, m=M_GEM)
KG_TIMBER = C(0x5a3a26, m=M_WOOD)
KG_TILE, KG_TILE_DK = C(0xb8583a, m=M_STONE), C(0x84402a, m=M_STONE)
KG_PLASTER = C(0xeae0c8, m=M_STONE)


def kg_house_a():
    st = HouseStyle(C(0xb0a898, m=M_STONE), KG_TIMBER, C(0x8a8274, m=M_STONE), KG_TILE, KG_TILE_DK, DAY_WIN, upper=KG_PLASTER)
    wins = [('f', -1.5, 1.4, 0.7, 0.9), ('f', 1.5, 1.4, 0.7, 0.9), ('f', -1.5, 3.9, 0.7, 0.85), ('f', 0.0, 3.9, 0.7, 0.85), ('f', 1.5, 3.9, 0.7, 0.85),
            ('b', -1.2, 3.9, 0.7, 0.85), ('b', 1.2, 3.9, 0.7, 0.85), ('r', 0.0, 3.9, 0.7, 0.85), ('l', 0.0, 1.4, 0.6, 0.8)]
    mb, tops = house_gabled(st, 5.6, 5.0, 5.2, 3.0, wins, chim=(1.8, -0.8), posts=[-3.0, -0.8, 0.8, 3.0], storey=2.7, jetty=0.25)
    CHIMNEYS["kg_house_a"] = tops
    return mb


def kg_house_b():
    st = HouseStyle(KG_PLASTER, KG_TIMBER, C(0x8a8274, m=M_STONE), C(0xa64a30, m=M_STONE), C(0x7a3424, m=M_STONE), DAY_WIN)
    wins = [('f', -1.8, 1.5, 0.7, 0.9), ('f', 1.8, 1.5, 0.7, 0.9), ('b', 0.0, 1.5, 0.7, 0.9), ('r', 0.0, 3.6, 0.55, 0.6), ('l', 0.0, 1.5, 0.6, 0.8)]
    mb, tops = house_gabled(st, 6.4, 4.6, 3.0, 2.6, wins, chim=(-2.2, 0.8), posts=[-3.08, -1.0, 1.0, 3.08])
    CHIMNEYS["kg_house_b"] = tops
    return mb


def kg_watchtower():
    """Сторожевая башня у дороги: камень 4.4 × 4.4, деревянная галерея наверху, шатровая крыша и флаг."""
    mb = MB()
    st, sh, sd = C(0xa8a090, m=M_STONE), C(0xc0b8a6, m=M_STONE), C(0x7a7264, m=M_STONE)
    wood, wh = C(0x6a4a30, m=M_WOOD), C(0x8a6a48, m=M_WOOD)
    cbox(mb, (0, 5.0, 0), (4.4, 10.0, 4.4), 0.06, st, sh)
    for side in ('f', 'r', 'l', 'b'):
        F, n = face_frame(side, 4.4, 4.4)
        quad(mb, F(-0.2, 6.0, 0.04), F(0.2, 6.0, 0.04), F(0.2, 7.2, 0.04), F(-0.2, 7.2, 0.04), C(0x1a1612), n)
    F, n = face_frame('f', 4.4, 4.4)
    door(mb, F, n, 0.0, 1.1, 2.1, C(0x4a3020, m=M_WOOD), sd)
    cbox(mb, (0, 10.2, 0), (5.6, 0.3, 5.6), 0.03, wood, wh)
    for sx in (-1, 1):
        for sz in (-1, 1):
            cbox(mb, (sx * 2.6, 11.3, sz * 2.6), (0.22, 2.0, 0.22), 0.02, wood, wh)
    for side in range(4):
        rot = (lambda p, s=side: V(p.x * math.cos(s * math.pi / 2) - p.z * math.sin(s * math.pi / 2), p.y, p.x * math.sin(s * math.pi / 2) + p.z * math.cos(s * math.pi / 2)))
        cbox(mb, tuple(rot(V(0, 10.9, 2.65))), (5.4, 1.1, 0.12), 0.02, wood, wh, rot=lambda p, s=side: V(p.x * math.cos(s * math.pi / 2) - p.z * math.sin(s * math.pi / 2), p.y, p.x * math.sin(s * math.pi / 2) + p.z * math.cos(s * math.pi / 2)))
    lathe(mb, [(4.4, 12.2), (0.0, 15.6)], 4, KG_TILE, phase=math.pi / 4, colf=lambda j: KG_TILE)
    flag(mb, V(0, 15.4, 0), C(0xe8e8f0), 1.4)
    return mb


# ====================================================================================================
# расстановка
# ====================================================================================================
def place_houses(rnd, kinds, hf, region_ok, roads, rivers, n_target, spacing, items, center=None, sigma=40.0, y_flat=None, tries=6000, prob_floor=0.12):
    placed = [(it[1], it[3], 4.0) for it in items if it[0].startswith(('vl_house', 'vl_barn', 'kg_house', 'vl_church', 'vl_mill', 'kg_watch'))]
    n = 0
    for k in range(tries):
        if n >= n_target:
            break
        x, z = region_ok.sample(rnd)
        if not region_ok.ok(x, z):
            continue
        if center is not None:
            dc = math.hypot(x - center[0], z - center[1])
            if rnd.random() > math.exp(-(dc / sigma) ** 2) + prob_floor:
                continue
        rd = min(r.dist(x, z, 20.0) for r in roads) if roads else 99
        if rd < 5.0:
            continue
        if rivers and min(R[0].dist(x, z, 30.0) - R[1](z) * 0.5 for R in rivers) < 6.0:
            continue
        if any((x - px) ** 2 + (z - pz) ** 2 < spacing ** 2 for (px, pz, pr) in placed):
            continue
        kind = rnd.choices([k_[0] for k_ in kinds], [k_[1] for k_ in kinds])[0]
        # фасадом к ближайшей дороге
        yaw = rnd.uniform(0, 2 * math.pi)
        if roads:
            best = min(roads, key=lambda r: r.dist(x, z, 60.0))
            q, _ = best.nearest(x, z)
            if q is not None and rd < 22:
                yaw = math.atan2(q[0] - x, q[1] - z) + rnd.uniform(-0.12, 0.12)
        y = y_flat if y_flat is not None else hf(x, z)
        items.append([kind, round(x, 2), round(y, 2), round(z, 2), round(yaw, 3), 1.0])
        placed.append((x, z, 4.0))
        n += 1
    return n


def along(line, step, off):
    """Точки вдоль ломаной через step м, попеременно слева и справа на off м; yaw — поперёк дороги."""
    out = []
    acc = step * 0.5
    side = 1
    p = line.p
    for i in range(len(p) - 1):
        (ax, az), (bx, bz) = p[i], p[i + 1]
        L = math.hypot(bx - ax, bz - az)
        if L < 1e-6:
            continue
        tx, tz = (bx - ax) / L, (bz - az) / L
        s = 0.0
        while acc <= L - s:
            s += acc
            x, z = ax + tx * s, az + tz * s
            nx, nz = -tz * side, tx * side
            out.append((x + nx * off, z + nz * off, math.atan2(nz, -nx)))
            side = -side
            acc = step
        acc -= (L - s)
    return out


class Box:
    def __init__(self, x0, x1, z0, z1, ok=None):
        self.b = (x0, x1, z0, z1)
        self.f = ok

    def sample(self, rnd):
        return rnd.uniform(self.b[0], self.b[1]), rnd.uniform(self.b[2], self.b[3])

    def ok(self, x, z):
        return self.f(x, z) if self.f else True


def place_trees(rnd, hf, n, box, ok, items, kinds, scale=(0.75, 1.35), spacing=3.2, grid=None):
    cell = {}
    cnt = 0
    for k in range(n * 6):
        if cnt >= n:
            break
        x, z = box.sample(rnd)
        if not ok(x, z):
            continue
        key = (int(x // spacing), int(z // spacing))
        if key in cell:
            continue
        cell[key] = 1
        kind = rnd.choices([k_[0] for k_ in kinds], [k_[1] for k_ in kinds])[0]
        items.append([kind, round(x, 2), round(hf(x, z) - 0.2, 2), round(z, 2), round(rnd.uniform(0, 6.28), 2), round(rnd.uniform(*scale), 2)])
        cnt += 1
    return cnt


def vl_layout():
    L = {"vy": VL_Y, "items": [], "lamps": [], "mist": [], "chimney": {}}
    rnd = random.Random(8)
    items = L["items"]
    # особые постройки
    items.append(["vl_mill", 38.4, VL_Y, -63.0, 0.0, 1.0])
    L["wheel"] = [32.2, VL_Y + 1.6, -63.0]
    items.append(["vl_church", 80.0, VL_Y, -140.0, -math.pi / 2 + 0.15, 1.0])
    items.append(["vl_bridge", 26.0, VL_Y, -40.0, 0.0, 1.0])
    items.append(["vl_bridge", 44.0, VL_Y, -117.0, -0.22, 1.0])
    items.append(["vs_well", VL_C[0] + 3.0, VL_Y, VL_C[1] + 1.0, 0.0, 1.0])
    items.append(["vs_cart", -6.0, VL_Y, -30.0, 0.6, 1.0])
    items.append(["vs_cart", 40.0, VL_Y, -50.0, -1.2, 1.0])
    for (x, z) in [(-36, -26), (-31, -30), (14, -24), (60, -96), (66, -102), (-56, -104), (-44, -118)]:
        items.append(["vs_haystack", x, VL_Y, z, rnd.uniform(0, 6), round(rnd.uniform(0.8, 1.2), 2)])
    # дома деревни
    def ok_core(x, z):
        return z < -9 and z > -150 and -70 < x < 92 and VL_RIVER.dist(x, z, 30.0) > vl_river_w(z) * 0.5 + 6 and vl_h(x, z) - VL_Y < 0.35
    rv = [(VL_RIVER, vl_river_w)]
    kinds = [("vl_house_a", 3), ("vl_house_b", 2), ("vl_house_c", 2), ("vl_house_d", 3), ("vl_barn", 1)]
    place_houses(rnd, kinds, vl_h, Box(-66, 20, -100, -10, ok_core), VL_ROADS, rv, 36, 9.0, items, center=VL_C, sigma=34.0)
    # за рекой у церкви и мельницы
    place_houses(rnd, kinds, vl_h, Box(46, 92, -150, -70, ok_core), VL_ROADS, rv, 9, 9.5, items, center=(70, -118), sigma=26.0)
    # дальние хутора на холмах
    def ok_far(x, z):
        return vl_h(x, z) - VL_Y < 30 and VL_RIVER.dist(x, z, 30.0) > vl_river_w(z) * 0.5 + 8
    for (cx, cz, nn) in [(-120, -230, 5), (110, -260, 5), (-40, -300, 4), (150, -190, 4)]:
        place_houses(rnd, kinds[:4], vl_h, Box(cx - 22, cx + 22, cz - 18, cz + 18, ok_far), VL_ROADS, rv, nn, 9.0, items, prob_floor=1.0)
    # фонари вдоль дорог у деревни и у мостов
    for (ri, step, z_min) in [(0, 11.0, -60), (1, 9.0, -70), (2, 16.0, -80), (3, 16.0, -125)]:
        for (x, z, yaw) in along(VL_ROADS[ri], step, 2.7):
            if z < z_min or z > -6 or VL_RIVER.dist(x, z, 20.0) < vl_river_w(z) * 0.5 + 1.5:
                continue
            if any((it[1] - x) ** 2 + (it[3] - z) ** 2 < 20 for it in items if not it[0].startswith("vs_")):
                continue
            items.append(["vl_lamp", round(x, 2), round(vl_h(x, z), 2), round(z, 2), round(yaw, 3), 1.0])
            L["lamps"].append([round(x, 2), round(z, 2)])
    # деревья
    def ok_tree(x, z):
        if VL_RIVER.dist(x, z, 30.0) < vl_river_w(z) * 0.5 + 2.5:
            return False
        if min(r.dist(x, z, 12.0) for r in VL_ROADS) < 4.0:
            return False
        for it in items:
            if (it[1] - x) ** 2 + (it[3] - z) ** 2 < (7.5 if it[0] in ("vl_church", "vl_mill") else 5.2) ** 2:
                return False
        return True

    def ok_forest(x, z):
        up = vl_h(x, z) - VL_Y
        if up > 60:
            return False
        in_valley = -72 < x < 95 and z > -150
        if in_valley:
            return False
        return ok_tree(x, z)
    place_trees(rnd, vl_h, 900, Box(-330, 330, -430, 0), lambda x, z: ok_forest(x, z) and abs(x) < vl_hw(z) - 4, items, [("vs_pine", 6), ("vs_oak", 1)], spacing=7.0)
    # опушка у подножия утёса и рощи в деревне
    place_trees(rnd, vl_h, 60, Box(-72, -45, -140, -6), lambda x, z: ok_tree(x, z), items, [("vs_pine", 3), ("vs_oak", 1)], spacing=5.0)
    place_trees(rnd, vl_h, 40, Box(-60, 90, -150, -10), lambda x, z: ok_tree(x, z) and rnd.random() < 0.35, items, [("vs_oak", 3), ("vs_pine", 1)], scale=(0.6, 1.0), spacing=8.0)
    # вдоль реки
    for i in range(0, len(VL_RIVER.p), 2):
        x, z = VL_RIVER.p[i]
        if z > -6 or z < -300:
            continue
        for s in (-1, 1):
            q, t = VL_RIVER.nearest(x, z)
            nx, nz = -t[1], t[0]
            off = vl_river_w(z) * 0.5 + rnd.uniform(3.0, 6.0)
            xx, zz = x + nx * off * s, z + nz * off * s
            if rnd.random() < 0.55 and ok_tree(xx, zz):
                items.append([rnd.choice(["vs_oak", "vs_pine"]), round(xx, 2), round(vl_h(xx, zz) - 0.2, 2), round(zz, 2), round(rnd.uniform(0, 6.28), 2), round(rnd.uniform(0.55, 0.95), 2)])
    # туман: над рекой и в низинах
    for i in range(0, len(VL_RIVER.p) - 1, 3):
        x, z = VL_RIVER.p[i]
        if z > 0:
            continue
        x1, z1 = VL_RIVER.p[i + 1]
        yaw = math.atan2(-(z1 - z), x1 - x)
        L["mist"].append([round(x, 1), round(VL_Y + 1.0 + rnd.uniform(0, 1.2), 1), round(z, 1), round(26 + max(0, -z) * 0.12, 1), round(vl_river_w(z) + 6 + max(0, -z) * 0.05, 1), 0.55, round(yaw, 3)])
    for k in range(16):
        x = rnd.uniform(-260, 260)
        z = rnd.uniform(-420, -150)
        L["mist"].append([round(x, 1), round(vl_h(x, z) + rnd.uniform(4, 12), 1), round(z, 1), round(rnd.uniform(60, 110), 1), round(rnd.uniform(30, 60), 1), 0.45])
    for k in range(6):
        x = rnd.uniform(-60, 80)
        z = rnd.uniform(-140, -40)
        L["mist"].append([round(x, 1), round(VL_Y + rnd.uniform(1.5, 3.0), 1), round(z, 1), round(rnd.uniform(30, 50), 1), round(rnd.uniform(16, 24), 1), 0.3])
    return L


def kg_layout():
    L = {"vy": KG_Y, "items": [], "lamps": [], "mist": [], "chimney": {}}
    rnd = random.Random(12)
    items = L["items"]
    items.append(["kg_watchtower", -26.0, KG_Y, -46.0, 0.35, 1.0])

    def ok_ham(x, z):
        return -40 < x < 26 and -60 < z < -14 and kg_h(x, z) - KG_Y < 0.35
    kinds = [("kg_house_a", 1), ("kg_house_b", 1)]
    place_houses(rnd, kinds, kg_h, Box(-34, 22, -56, -14, ok_ham), KG_ROADS, [], 9, 8.5, items, center=(-12, -32), sigma=30.0, prob_floor=0.5)
    items.append(["vs_cart", -2.0, KG_Y, -60.0, 0.1, 1.0])
    items.append(["vs_cart", -6.5, KG_Y, -98.0, -0.05, 1.0])
    for (x, z) in [(14, -26), (18, -32), (-36, -24), (30, -58), (-48, -40)]:
        items.append(["vs_haystack", x, KG_Y, z, rnd.uniform(0, 6), round(rnd.uniform(0.8, 1.2), 2)])
    # ограды вдоль дороги у хутора
    for k in range(7):
        z = -18 - k * 3.0
        items.append(["vs_fence", 3.0, KG_Y, round(z, 2), math.pi / 2, 1.0])
    for k in range(5):
        x = 8.0 + k * 3.0
        items.append(["vs_fence", round(x, 2), KG_Y, -44.0, 0.0, 1.0])

    def ok_tree(x, z):
        if kg_in_city(x, z, 14.0) or z < kg_coast(x) + 16:
            return False
        if min(r.dist(x, z, 12.0) for r in KG_ROADS) < 4.5:
            return False
        if min(R.dist(x, z, 20.0) for R in (KG_RIVER_R, KG_RIVER_L)) < 8:
            return False
        for it in items:
            if (it[1] - x) ** 2 + (it[3] - z) ** 2 < 36:
                return False
        return True
    # рощи и живые изгороди
    for k in range(70):
        cx = rnd.uniform(-260, 280)
        cz = rnd.uniform(-320, -30)
        if not ok_tree(cx, cz):
            continue
        place_trees(rnd, kg_h, rnd.randint(3, 9), Box(cx - 12, cx + 12, cz - 9, cz + 9), ok_tree, items, [("vs_oak", 4), ("vs_poplar", 1)], spacing=4.5)
    # тополя вдоль главной дороги
    for t in range(4, 40, 3):
        p = KG_ROADS[0].p[min(t, len(KG_ROADS[0].p) - 1)]
        for s in (-1, 1):
            x, z = p[0] + s * 5.5, p[1]
            if ok_tree(x, z) and z < -24:
                items.append(["vs_poplar", round(x, 2), round(kg_h(x, z) - 0.2, 2), round(z, 2), 0.0, round(rnd.uniform(0.85, 1.1), 2)])
    # лес на холмах слева и у склонов утёса
    place_trees(rnd, kg_h, 260, Box(-330, -150, -260, 0), lambda x, z: ok_tree(x, z) and kg_h(x, z) - KG_Y > 3 and abs(x) < kg_hw(z) - 4, items, [("vs_pine", 3), ("vs_oak", 2)], spacing=6.5)
    place_trees(rnd, kg_h, 160, Box(150, 340, -200, 0), lambda x, z: ok_tree(x, z) and kg_h(x, z) - KG_Y > 3 and abs(x) < kg_hw(z) - 4, items, [("vs_oak", 3), ("vs_pine", 1)], spacing=6.5)
    place_trees(rnd, kg_h, 60, Box(-60, 60, -36, -6), lambda x, z: ok_tree(x, z) and abs(x) > 24, items, [("vs_oak", 2), ("vs_pine", 1)], spacing=5.0)
    # лёгкая дымка у моря
    for k in range(10):
        x = rnd.uniform(-420, 420)
        z = kg_coast(x) - rnd.uniform(10, 120)
        L["mist"].append([round(x, 1), round(KG_Y + rnd.uniform(4, 14), 1), round(z, 1), round(rnd.uniform(90, 160), 1), round(rnd.uniform(40, 70), 1), 0.3])
    return L


def kg_mountains():
    mb = MB()
    far, hi = C(0x7a96a8), C(0xa8bcc4)
    ridge_range(mb, -900, -300, -520, 60, 40, 4, [(-760, 70, 90), (-560, 90, 80), (-400, 60, 60)], KG_Y - 6, lambda h, x, z: cmix(far, hi, smooth(10, 90, h)), 7)
    g1, g2 = C(0x5a8048), C(0x8aa860)
    ridge_range(mb, 280, 900, -420, 80, 40, 5, [(360, 60, 70), (520, 80, 90), (720, 110, 100)], KG_Y, lambda h, x, z: cmix(g1, g2, smooth(10, 90, h)), 8)
    ridge_range(mb, 200, 800, -640, 60, 40, 4, [(300, 90, 90), (520, 120, 100), (700, 90, 80)], KG_Y, lambda h, x, z: cmix(far, hi, smooth(10, 110, h)), 9)
    return mb


def kg_sky():
    zen, mid, hor, warm = C(0x3a68b0), C(0x7aa8da), C(0xd6e2e6), C(0xffe2a8)
    sun = V(0.5, 0.36, -0.79).normalized()

    def colf(az, el):
        e = max(0.0, el)
        c = cmix(hor, mid, smooth(0.02, 0.3, e))
        c = cmix(c, zen, smooth(0.3, 1.1, e))
        d = sph(az, el, 1.0)
        s = max(0.0, d.dot(sun))
        c = cmix(c, warm, (s ** 6) * 0.85 * (1.0 - smooth(0.2, 0.8, e)) + (s ** 40) * 0.5)
        if el < 0:
            c = hor
        return glow(c)
    mb = sky_dome(colf)
    R = 545.0
    sc = sun * 530.0
    U, W = basis_at(sun)
    skyAt = lambda p: colf(math.atan2(p.x, -p.z), math.asin(max(-1.0, min(1.0, p.normalized().y))))
    fan(mb, sc + sun * 3, U, W, 46.0, 28, glow(C(0xfff2d0)), skyAt, -sun)
    fan(mb, sc, U, W, 9.0, 16, G(0xfffcf2), G(0xfff6dc), -sun)
    rnd = random.Random(31)
    # кучевые облака: плоское сизое основание + шапка клубов (светлый верх, золотая кромка у солнца)
    for k in range(15):
        az = rnd.uniform(-1.9, 1.9)
        el = rnd.uniform(0.05, 0.3)
        d = sph(az, el, 1.0)
        base = d * (R - 20 - k * 1.5)
        Wv = V(0, 1, 0) - d * d.y
        Wv.normalize()
        Uv = d.cross(Wv).normalized()
        sz = rnd.uniform(26, 52) * (1.0 - el * 0.5)
        near_sun = max(0.0, d.dot(sun))
        top = glow(cmix(C(0xffffff), C(0xffeec0), near_sun ** 3))
        bot = glow(cmix(C(0xa8b4cc), C(0xd8b894), near_sun ** 3 * 0.7))
        puffs = [(0.0, -0.05 * sz, sz * 1.9, sz * 0.3)]
        for i in range(rnd.randint(6, 10)):
            x = rnd.uniform(-1.3, 1.3)
            y = (1.0 - (x / 1.5) ** 2) * rnd.uniform(0.2, 0.75)
            r = rnd.uniform(0.38, 0.7) * (1.0 - abs(x) * 0.3)
            puffs.append((x * sz, y * sz, r * sz, r * sz))
        for i, (px, py, rx, ry) in enumerate(puffs):
            c = base + Uv * px + Wv * py - d * (i * 0.8)
            pts = []
            cols = []
            for e in range(16):
                a = 2 * math.pi * e / 16
                sa = math.sin(a)
                pts.append(c + Uv * (rx * math.cos(a)) + Wv * (ry * sa * (0.55 if sa < 0 else 1.0)))
                hgt = (py + ry * sa) / (sz * 1.1)
                cols.append(cmix(bot, top, smooth(-0.1, 0.7, hgt)))
            cc = cmix(bot, top, smooth(-0.1, 0.7, py / (sz * 1.1)) * 0.9)
            for e in range(16):
                tri(mb, (c, pts[e], pts[(e + 1) % 16]), (cc, cols[e], cols[(e + 1) % 16]), up=False)
                fix_inward(mb)
    return mb


# ====================================================================================================
BUILD = [
    ("vs_pine", build_pine, None),
    ("vs_oak", build_oak, None),
    ("vs_poplar", build_poplar, None),
    ("vs_pine_lo", build_pine_lo, None),
    ("vs_oak_lo", build_oak_lo, None),
    ("vs_rock", build_rock, None),
    ("vs_fence", build_fence, None),
    ("vs_haystack", build_haystack, None),
    ("vs_well", build_well, None),
    ("vs_cart", build_cart, None),
    ("vl_lamp", lambda: build_lamp(G(0xffb048)), None),
    ("vl_house_a", vl_house_a, None),
    ("vl_house_b", vl_house_b, None),
    ("vl_house_c", vl_house_c, None),
    ("vl_house_d", vl_house_d, None),
    ("vl_barn", vl_barn, None),
    ("vl_church", vl_church, None),
    ("vl_mill", vl_mill, None),
    ("vl_millrotor", vl_mill_wheel, None),
    ("vl_bridge", lambda: build_bridge(C(0x7e786c, m=M_STONE), C(0x989284, m=M_STONE), C(0x4a463e, m=M_STONE)), None),
    ("vl_ledge", lambda: build_ledge(VL_Y, 3, (C(0x5c585c, m=M_STONE), C(0x46424a, m=M_STONE), C(0x2c2a30, m=M_STONE)), moss=C(0x3a4a34, m=M_FUR)), None),
    ("vl_terrain", vl_terrain, 55),
    ("vl_water", vl_water, None),
    ("vl_mountains", vl_mountains, 50),
    ("vl_sky", vl_sky, None),
    ("kg_house_a", kg_house_a, None),
    ("kg_house_b", kg_house_b, None),
    ("kg_watchtower", kg_watchtower, None),
    ("kg_ledge", lambda: build_ledge(KG_Y, 9, (C(0x6e6864, m=M_STONE), C(0x585250, m=M_STONE), C(0x3a3634, m=M_STONE)), moss=C(0x5a7a3a, m=M_FUR)), None),
    ("kg_terrain", kg_terrain, 55),
    ("kg_water", kg_water, None),
    ("kg_mountains", kg_mountains, 50),
    ("kg_sky", kg_sky, None),
]

if __name__ == "__main__":
    only = os.environ.get("VISTA_ONLY")
    for ob in list(bpy.data.objects):
        bpy.data.objects.remove(ob, do_unlink=True)
    layout = {"village": vl_layout(), "kingdom": kg_layout()}
    extra = [("vl_fields", lambda: vl_fields(layout["village"]), None), ("kg_fields", lambda: kg_fields(layout["kingdom"]), None), ("kg_city", lambda: kg_city(layout["kingdom"]), None)]
    total = 0
    for name, fn, sm in BUILD + extra:
        if only and not name.startswith(tuple(only.split(","))):
            continue
        ob = fn().build(name, sm)
        total += sum(len(p.vertices) - 2 for p in ob.data.polygons)
    print("[vista] total tris: %d" % total)
    for k in ("village", "kingdom"):
        layout[k]["chimney"] = {n: c for n, c in CHIMNEYS.items() if n.startswith("vl_" if k == "village" else "kg_")}
        cnt = {}
        for it in layout[k]["items"]:
            cnt[it[0]] = cnt.get(it[0], 0) + 1
        print("[vista] %s:" % k, cnt)
    os.makedirs(os.path.dirname(os.path.abspath(OUT)), exist_ok=True)
    with open(LAYOUT, "w", encoding="utf-8") as f:
        json.dump(layout, f, ensure_ascii=False, separators=(",", ":"))
    bpy.ops.export_scene.gltf(filepath=OUT, export_format='GLB', export_vertex_color='ACTIVE', export_all_vertex_colors=False,
                              export_normals=True, export_materials='NONE', export_yup=True, export_apply=False, export_tangents=False)
    print("[vista] written", OUT, LAYOUT)
