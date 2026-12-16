# Трон Владыки по референсу «трон.jpeg» — модули для throne_hall.py (hall_throne_*).
#
# Что делает его «вылепленным», а не картонным:
# - спинка — рама-арка с толстым кантом, внутри поле из выпуклых каменных плит (ячейки Вороного) с фасками;
#   между плитами — светящиеся щели, и свет «стекает» на кромки плит (частичное свечение в цвете вершин);
# - трещины на камне — светящаяся сердцевина + ореол-градиент по камню, а не плоская наклейка;
# - кость, рога, пальцы, перепонки — сглаженные трубки с рёбрами-кольцами, сужением и острыми кончиками;
# - крылья — кости плеча, запястья и пальцев с суставами, двусторонняя перепонка с провисом, фестонами,
#   рваной кромкой, дырами и светящимися прожилками;
# - сиденье — мягкая алая подушка, мех и ткань свисают складками, мех с бахромой;
# - подлокотники — плиты со сквозным круглым отверстием, когтистые лапы обхватывают край;
# - основание — две ступени из неровных колотых блоков, железные скобы, решётка над светящейся ямой, цепи, кости.
# Начало координат — центр трона на полу помоста, лицом к воротам (−Z). Масштаб THRONE_K — в tk().
import math, random
from mathutils import Vector
from kit import *  # noqa: F401,F403

THRONE_K = 1.3   # трон крупнее — доминирует в конце нефа

# ---------- палитра ----------
ST, ST_HI, ST_LT = C(0x47414f, m=M_STONE), C(0x6a6380, m=M_STONE), C(0x908aa8, m=M_STONE)
ST_DK, ST_BK = C(0x221f29, m=M_STONE), C(0x0e0b12, m=M_STONE)
VEIN, VEIN_HI, VEIN_DK = G(0xff2458), G(0xff8aa8), G(0x900c34)
EMBER = (VEIN_DK[0] * 0.9, VEIN_DK[1] * 0.9, VEIN_DK[2] * 0.9, 0.09)   # отсвет щели на кромке камня (частичное свечение)
BONE, BONE_HI, BONE_DK = C(0xd9c9a2, m=M_BONE), C(0xf2e8cf, m=M_BONE), C(0x5a4836, m=M_BONE)
HORN, HORN_HI = C(0x3a1a20, m=M_BONE), C(0x8c5848, m=M_BONE)
SK, SK_HI, SK_DK = C(0x5a5266, m=M_STONE), C(0x8a8098, m=M_STONE), C(0x1c1922, m=M_STONE)
SKIN, SKIN_HI = C(0x423b4c, m=M_LEATHER), C(0x6e6680, m=M_LEATHER)
TALON, TALON_HI = C(0x2a2530, m=M_BONE), C(0xa89c8a, m=M_BONE)
WB, WB_HI = C(0x37313f, m=M_BONE), C(0x6a6278, m=M_BONE)
MEMB, MEMB_HI, MEMB_DK = C(0x3c2434, m=M_LEATHER), C(0x6a2c48, m=M_LEATHER), C(0x1e1219, m=M_LEATHER)
CLOTH, CLOTH_HI, CLOTH_DK = C(0x8a1630, m=M_CLOTH), C(0xb8283f, m=M_CLOTH), C(0x480818, m=M_CLOTH)
FUR, FUR_HI, FUR_DK = C(0x50382a, m=M_FUR), C(0x86664a, m=M_FUR), C(0x261a12, m=M_FUR)
IRN, IRN_HI = C(0x2a2632, m=M_IRON), C(0x605a70, m=M_IRON)


def tk(mb):
    """Масштаб трона от основания."""
    mb.xform(lambda p: p * THRONE_K)
    return mb


# ====================================================================== помощники
def pc(mb, pts, cols, out=None):
    """Грань с цветом по углам (градиенты: отсвет трещин, складки ткани)."""
    pts = [Vector(p) for p in pts]
    cols = list(cols)
    if out is not None and newell(pts).dot(Vector(out)) < 0:
        pts.reverse(); cols.reverse()
    base = len(mb.v)
    mb.v.extend(pts)
    mb.f.append((list(range(base, base + len(pts))), cols))


def crk(rnd, a, b, nrm, n=4, j=0.05):
    """Ломаная трещина от a до b по поверхности с нормалью nrm."""
    a, b = Vector(a), Vector(b)
    side = (b - a).cross(Vector(nrm))
    side = side.normalized() if side.length > 1e-9 else V(1, 0, 0)
    return [a] + [a.lerp(b, i / n) + side * rnd.uniform(-j, j) for i in range(1, n)] + [b]


def glow_crack(mb, pts, nrm, w=0.024, bw=0.075, base=ST, lift=0.004, core=VEIN, taper=True, emc=None):
    """Светящаяся трещина: сердцевина + ореол по камню (свечение спадает к краю — «трещина изнутри горит»).
    На камне ореол частично светится; на других материалах — только подкрашен алым."""
    nrm = Vector(nrm).normalized()
    pts = [Vector(p) for p in pts]
    n = len(pts)
    if n < 2:
        return
    ec = emc or VEIN_DK          # цвет отсвета (по умолчанию алый)
    if base[3] < 0.43:
        em = (ec[0] * 0.9, ec[1] * 0.9, ec[2] * 0.9, 0.09)
    else:
        em = (base[0] * 0.4 + ec[0] * 0.6, base[1] * 0.4 + ec[1] * 0.6, base[2] * 0.4 + ec[2] * 0.6, base[3])
    L = []
    for i, p in enumerate(pts):
        d = pts[min(i + 1, n - 1)] - pts[max(i - 1, 0)]
        s = d.cross(nrm)
        s = s.normalized() if s.length > 1e-9 else V(1, 0, 0)
        u = i / (n - 1)
        t = (min(1.0, 3.5 * u, 3.5 * (1 - u)) * 0.85 + 0.15) if taper else 1.0
        q = p + nrm * lift
        L.append((q - s * (bw * t), q - s * (w * t / 2), q + s * (w * t / 2), q + s * (bw * t)))
    for i in range(n - 1):
        A, B = L[i], L[i + 1]
        pc(mb, [A[0], B[0], B[1], A[1]], [base, base, em, em], nrm)
        pc(mb, [A[1], B[1], B[2], A[2]], [core] * 4, nrm)
        pc(mb, [A[2], B[2], B[3], A[3]], [em, em, base, base], nrm)


def horn(mb, pts, r0, r1, c0, c1, segs=8, ridge=0.0, groove=0.82, tip=True, cap0=True, ex=0.85):
    """Рог / бивень / кость / палец: сглаженная трубка с сужением, кольцевыми рёбрами (ridge) и острым кончиком."""
    pts = [Vector(p) for p in pts]
    n = len(pts) - 1
    rings, prevU = [], None
    for i in range(n + 1):
        T = (pts[min(i + 1, n)] - pts[max(i - 1, 0)]).normalized()
        if prevU is None:
            ref = V(0, 0, 1) if abs(T.z) < 0.9 else V(1, 0, 0)
            U = T.cross(ref).normalized()
        else:
            U = (prevU - T * prevU.dot(T)).normalized()
        prevU = U
        W = T.cross(U).normalized()
        r = r0 + (r1 - r0) * (i / n) ** ex
        if ridge and 0 < i < n:
            r *= (1 + ridge) if i % 2 == 0 else (1 - ridge * 0.4)
        rings.append([pts[i] + U * (r * math.cos(2 * math.pi * k / segs)) + W * (r * math.sin(2 * math.pi * k / segs)) for k in range(segs)])
    cols = []
    for i in range(n + 1):
        c = cmix(c0, c1, (i / n) ** 1.3)
        if ridge and i % 2 == 1:
            c = kmul(c, groove)
        cols.append(c)
    for k in range(n):
        ctr = (pts[k] + pts[k + 1]) / 2
        for j in range(segs):
            j1 = (j + 1) % segs
            mid = (rings[k][j] + rings[k][j1] + rings[k + 1][j] + rings[k + 1][j1]) / 4
            pc(mb, [rings[k][j], rings[k][j1], rings[k + 1][j1], rings[k + 1][j]], [cols[k], cols[k], cols[k + 1], cols[k + 1]], mid - ctr)
    if cap0:
        pc(mb, rings[0], [cols[0]] * segs, pts[0] - pts[1])
    T = (pts[-1] - pts[-2]).normalized()
    if tip:
        tp = pts[-1] + T * max(r1 * 3.0, 0.012)
        for j in range(segs):
            j1 = (j + 1) % segs
            pc(mb, [rings[-1][j], rings[-1][j1], tp], [cols[-1], cols[-1], c1], (rings[-1][j] + rings[-1][j1]) / 2 - pts[-1] + T * 0.002)
    else:
        pc(mb, rings[-1], [cols[-1]] * segs, T)


def ball(mb, c, r, col, segs=8, rings=5, sy=1.0, colf=None):
    """Шар / сустав / кончик."""
    prof = [(r * math.sin(math.pi * i / rings), -r * sy * math.cos(math.pi * i / rings)) for i in range(rings + 1)]
    lathe(mb, prof, segs, col, c=c, colf=colf)


def soft_box(mb, c, s, r, colf, n=3):
    """Коробка со скруглёнными рёбрами радиуса r (подушка, лапа)."""
    c = Vector(c)
    pts = []
    for sx in (-1, 1):
        for sy in (-1, 1):
            for sz in (-1, 1):
                k = c + V(sx * (s[0] / 2 - r), sy * (s[1] / 2 - r), sz * (s[2] / 2 - r))
                for i in range(n + 1):
                    for j in range(n + 1):
                        a = math.pi / 2 * i / n
                        b = math.pi / 2 * j / n
                        d = V(sx * math.cos(a) * math.cos(b), sy * math.sin(b), sz * math.sin(a) * math.cos(b))
                        pts.append(k + d * r)
    hull(mb, pts, colf)


def rock(mb, rnd, c, s, b, col, hi, jit=0.012, lt=None):
    """Колотый каменный блок: фаски неровные, грани чуть «гуляют». Верх светлее, верхние фаски — блик."""
    hx, hy, hz = s[0] / 2, s[1] / 2, s[2] / 2
    pts = []
    for sx in (-1, 1):
        for sy in (-1, 1):
            for sz in (-1, 1):
                bb = b * rnd.uniform(0.6, 1.5)
                for p in (V(sx * hx, sy * (hy - bb), sz * (hz - bb)), V(sx * (hx - bb), sy * hy, sz * (hz - bb)), V(sx * (hx - bb), sy * (hy - bb), sz * hz)):
                    pts.append(Vector(c) + p + V(rnd.uniform(-jit, jit), rnd.uniform(-jit, jit) * 0.5, rnd.uniform(-jit, jit)))
    k = rnd.uniform(0.86, 1.1)
    lt = lt or ST_LT

    def colf(n):
        if n.y > 0.85:
            return kmul(hi, k)
        if n.y < -0.6:
            return ST_DK
        if max(abs(n.x), abs(n.z)) > 0.9:
            return kmul(col, k)
        return kmul(lt, k) if n.y > 0.25 else kmul(col, k * 1.12)
    hull(mb, pts, colf)


def resample(pts, n):
    """Ломаная → n+1 точка через равные расстояния."""
    pts = [Vector(p) for p in pts]
    L = [0.0]
    for i in range(1, len(pts)):
        L.append(L[-1] + (pts[i] - pts[i - 1]).length)
    out = []
    for k in range(n + 1):
        d = L[-1] * k / n
        i = 0
        while i < len(pts) - 2 and L[i + 1] < d:
            i += 1
        t = (d - L[i]) / max(L[i + 1] - L[i], 1e-9)
        out.append(pts[i].lerp(pts[i + 1], min(1.0, max(0.0, t))))
    return out


def area2(poly):
    return 0.5 * sum(poly[i][0] * poly[(i + 1) % len(poly)][1] - poly[(i + 1) % len(poly)][0] * poly[i][1] for i in range(len(poly)))


def clip_half(poly, s, t):
    """Часть многоугольника, что ближе к s, чем к t (ячейка Вороного)."""
    mx, my = (s[0] + t[0]) / 2, (s[1] + t[1]) / 2
    dx, dy = t[0] - s[0], t[1] - s[1]
    f = lambda p: (p[0] - mx) * dx + (p[1] - my) * dy
    out = []
    for i in range(len(poly)):
        p, q = poly[i], poly[(i + 1) % len(poly)]
        fp, fq = f(p), f(q)
        if fp <= 0:
            out.append(p)
        if (fp <= 0) != (fq <= 0):
            k = fp / (fp - fq)
            out.append((p[0] + (q[0] - p[0]) * k, p[1] + (q[1] - p[1]) * k))
    return out


def voronoi(seeds, bound):
    cells = []
    for i, s in enumerate(seeds):
        c = list(bound)
        for j, t in enumerate(seeds):
            if i != j and len(c) >= 3:
                c = clip_half(c, s, t)
        if len(c) >= 3:
            cells.append(c)
    return cells


def inset2(poly, d):
    """Сдвиг выпуклого многоугольника внутрь на d; точки — в том же порядке. None — если схлопнулся."""
    poly = [p for i, p in enumerate(poly) if (Vector(p) - Vector(poly[i - 1])).length > 1e-5]
    n = len(poly)
    if n < 3:
        return None
    rev = area2(poly) < 0
    P = list(reversed(poly)) if rev else list(poly)
    lines = []
    for i in range(n):
        p = Vector(P[i]); q = Vector(P[(i + 1) % n])
        e = q - p
        nin = Vector((-e.y, e.x)).normalized()
        lines.append((p + nin * d, e))
    res = []
    for i in range(n):
        p1, e1 = lines[i - 1]
        p2, e2 = lines[i]
        den = e1.x * e2.y - e1.y * e2.x
        if abs(den) < 1e-9:
            res.append(p2)
            continue
        t = ((p2.x - p1.x) * e2.y - (p2.y - p1.y) * e2.x) / den
        res.append(p1 + e1 * t)
    res = [(p.x, p.y) for p in res]
    if area2(res) < 0.0004 or area2(res) > area2(P):
        return None
    cx = sum(p[0] for p in P) / n; cy = sum(p[1] for p in P) / n
    rmax = max(math.hypot(p[0] - cx, p[1] - cy) for p in P)
    if any(math.hypot(p[0] - cx, p[1] - cy) > rmax for p in res):
        return None
    return list(reversed(res)) if rev else res


def plates(mb, rnd, cells, P, nrm, gap=0.03, bev=0.024, h=0.055, col=ST, hi=ST_HI, crack_p=0.3, tilt=0.025, lip=None, wallc=None):
    """Выпуклые каменные плиты по ячейкам на плоскости P(x, y, d) (d — высота над основанием вдоль nrm).
    Фаски: верхние — светлые (блик), у щели — отсвет алого; стенки щелей светятся тёмно-алым."""
    nrm = Vector(nrm)
    for cell in cells:
        o = inset2(cell, gap / 2)
        f = inset2(cell, gap / 2 + bev)
        if o is None or f is None or len(o) != len(f):
            continue
        k = rnd.uniform(0.8, 1.12)
        cf, ch = kmul(col, k), kmul(hi, k)
        tx, ty = rnd.uniform(-tilt, tilt), rnd.uniform(-tilt, tilt)
        cx = sum(p[0] for p in f) / len(f); cy = sum(p[1] for p in f) / len(f)
        hh = h * rnd.uniform(0.85, 1.15)
        dz = lambda x, y: hh + (x - cx) * tx + (y - cy) * ty
        top = [P(x, y, dz(x, y)) for x, y in f]
        pc(mb, top, [cf] * len(top), nrm)
        bot = [P(x, y, dz(x, y) - bev) for x, y in o]
        low = [P(x, y, 0.0) for x, y in o]
        m = len(o)
        for i in range(m):
            j = (i + 1) % m
            mx, my = (o[i][0] + o[j][0]) / 2, (o[i][1] + o[j][1]) / 2
            out = P(mx + (mx - cx) * 0.01, my + (my - cy) * 0.01, hh) - P(mx, my, hh)
            up = (my - cy) / max(math.hypot(mx - cx, my - cy), 1e-6)
            c_in = ch if up > 0.3 else cf
            lp = lip or EMBER
            wc = wallc or VEIN_DK
            pc(mb, [bot[i], bot[j], top[j], top[i]], [lp, lp, c_in, c_in], out + nrm * 0.001)
            pc(mb, [low[i], low[j], bot[j], bot[i]], [wc, wc, lp, lp], out)
        if rnd.random() < crack_p and len(f) >= 4:
            a = Vector(f[0]).lerp(Vector(f[1]), 0.5); b = Vector(f[len(f) // 2]).lerp(Vector(f[len(f) // 2 + 1 if len(f) // 2 + 1 < len(f) else 0]), 0.5)
            a = a.lerp(Vector((cx, cy)), 0.15); b = b.lerp(Vector((cx, cy)), 0.15)
            pts2 = [a.lerp(b, t) + Vector((rnd.uniform(-1, 1), rnd.uniform(-1, 1))) * 0.025 * (0 < t < 1) for t in (0, 0.33, 0.66, 1)]
            if lip is None:
                glow_crack(mb, [P(p.x, p.y, dz(p.x, p.y)) for p in pts2], nrm, w=0.014, bw=0.045, base=cf, lift=0.003)


def tuft(mb, root, d, length, w, c0, c1):
    """Клок меха: тонкая пирамидка от корня к кончику."""
    root, d = Vector(root), Vector(d).normalized()
    a = d.cross(V(0, 1, 0) if abs(d.y) < 0.9 else V(1, 0, 0)).normalized() * w
    b = d.cross(a).normalized() * w * 0.6
    tip = root + d * length
    base = [root + a, root + b, root - a, root - b]
    for i in range(4):
        q0, q1 = base[i], base[(i + 1) % 4]
        pc(mb, [q0, q1, tip], [c0, c0, c1], (q0 + q1) / 2 - root)


# ====================================================================== основание
def build_throne_plinth():
    """Две ступени из колотых блоков, железные скобы с заклёпками, руны на подступенке, решётка над светящейся ямой,
    цепи с колец к полу, кости на ступени, светящиеся трещины."""
    mb = MB()
    rnd = random.Random(71)

    def row(x0, x1, y0, y1, z0, z1, n, col, hi):
        xs = [x0] + sorted(rnd.uniform(x0 + (x1 - x0) * (i + 0.3) / n, x0 + (x1 - x0) * (i + 0.7) / n) for i in range(n - 1)) + [x1]
        for i in range(n):
            g = 0.018
            rock(mb, rnd, ((xs[i] + xs[i + 1]) / 2, (y0 + y1) / 2, (z0 + z1) / 2), (xs[i + 1] - xs[i] - g, y1 - y0, z1 - z0 - g), 0.035, col, hi)
    for z0, z1 in ((-1.66, -0.86), (-0.86, 0.26), (0.26, 1.36)):
        row(-2.0, 2.0, 0.0, 0.25, z0, z1, 4, ST, ST_HI)
    for z0, z1 in ((-1.2, -0.3), (-0.3, 1.1)):
        row(-1.6, 1.6, 0.25, 0.5, z0, z1, 3, kmul(ST, 1.05), kmul(ST_HI, 1.05))
    # светящиеся трещины по ступеням (верх и подступенки)
    for a, b in (((-1.85, 0.25, -1.4), (-1.2, 0.25, -1.0)), ((1.15, 0.25, -1.5), (1.75, 0.25, -0.95)), ((-1.75, 0.25, 0.5), (-1.55, 0.25, 1.15)),
                 ((1.6, 0.25, 0.1), (1.85, 0.25, 0.9)), ((-1.35, 0.5, -0.95), (-0.75, 0.5, -0.45)), ((0.85, 0.5, -1.05), (1.35, 0.5, -0.35))):
        glow_crack(mb, crk(rnd, a, b, (0, 1, 0), n=5, j=0.06), (0, 1, 0), w=0.022, bw=0.07, lift=0.006)
    for a, b in (((-1.9, 0.22, -1.672), (-1.7, 0.03, -1.672)), ((1.4, 0.2, -1.672), (1.62, 0.02, -1.672)), ((-0.95, 0.47, -1.212), (-1.1, 0.28, -1.212))):
        glow_crack(mb, crk(rnd, a, b, (0, 0, -1), n=3, j=0.03), (0, 0, -1), w=0.018, bw=0.05, lift=0.003)
    # руны на подступенке нижней ступени: тёмная накладка, светящиеся знаки
    cbox(mb, (0, 0.125, -1.685), (2.3, 0.15, 0.04), 0.012, ST_DK, ST)
    frame = lambda p, x0: V(x0 + p.x * 0.2, 0.065 + p.y * 0.12, -1.708)
    for k, x0 in enumerate((-1.0, -0.62, -0.24, 0.14, 0.52, 0.9)):
        g = GLYPHS[(k * 3) % len(GLYPHS)]
        for a, b in g:
            glow_crack(mb, [frame(Vector(a), x0), frame(Vector(b), x0)], (0, 0, -1), w=0.02, bw=0.045, base=ST_DK, lift=0.0, taper=False)
    # железные скобы с заклёпками: на стыках подступенков и на углах
    def strap(c, s, nrm):
        cbox(mb, c, s, 0.008, IRN, IRN_HI)
        n = Vector(nrm)
        for dy in (-0.07, 0.07):
            ball(mb, Vector(c) + n * (max(s) * 0 + 0.018) + V(0, dy * (s[1] / 0.25), 0), 0.014, IRN_HI, segs=6, rings=3)
    for x in (-1.0, 1.0):
        strap((x, 0.125, -1.675), (0.12, 0.25, 0.03), (0, 0, -1))
    for x in (-1.98, 1.98):
        strap((x, 0.125, -1.66), (0.12, 0.25, 0.04), (0, 0, -1))
        strap((x + (0.01 if x > 0 else -0.01), 0.125, -1.45), (0.04, 0.25, 0.12), (1 if x > 0 else -1, 0, 0))
    for x in (-0.55, 0.55, -1.58, 1.58):
        strap((x, 0.375, -1.215), (0.11, 0.25, 0.03), (0, 0, -1))
    # решётка перед троном: светящаяся яма, железная рама и прутья
    pc(mb, [V(-0.44, 0.503, -1.1), V(0.44, 0.503, -1.1), V(0.44, 0.503, -0.66), V(-0.44, 0.503, -0.66)], [VEIN_DK, VEIN_DK, VEIN, VEIN], (0, 1, 0))
    for z in (-1.12, -0.64):
        cbox(mb, (0, 0.52, z), (0.94, 0.04, 0.05), 0.008, IRN, IRN_HI)
    for x in (-0.46, 0.46):
        cbox(mb, (x, 0.52, -0.88), (0.05, 0.04, 0.5), 0.008, IRN, IRN_HI)
    for i in range(7):
        cbox(mb, (-0.36 + i * 0.12, 0.522, -0.88), (0.025, 0.025, 0.46), 0.004, IRN, IRN_HI)
    for z in (-1.0, -0.88, -0.76):
        cbox(mb, (0, 0.53, z), (0.88, 0.02, 0.022), 0.004, IRN, IRN_HI)
    # цепи: кольца на подступенке верхней ступени — через нижнюю ступень на пол
    for sx in (-1, 1):
        ring_c = V(sx * 0.78, 0.42, -1.235)
        torus(mb, ring_c, V(1, 0, 0), V(0, 1, 0), 0.05, 0.012, IRN_HI, n=10, segs=5)
        pts = [ring_c + V(0, -0.05, 0), V(sx * 0.86, 0.27, -1.33), V(sx * 0.95, 0.262, -1.55), V(sx * 1.02, 0.17, -1.7), V(sx * 1.1, 0.02, -1.86), V(sx * 1.35, 0.015, -2.05)]
        for i in range(len(pts) - 1):
            chain(mb, pts[i], pts[i + 1], 3, IRN_HI, r=0.028, t=0.009)
    # кости на нижней ступени
    def bonef(a, b, r):
        a, b = Vector(a), Vector(b)
        horn(mb, [a, a.lerp(b, 0.5) + V(0, 0.01, 0), b], r, r * 0.9, BONE, BONE_HI, segs=6, tip=False)
        for e in (a, b):
            d = (b - a).normalized()
            s = d.cross(V(0, 1, 0)).normalized()
            ball(mb, e + s * r * 0.9, r * 1.4, BONE_HI, segs=6, rings=4)
            ball(mb, e - s * r * 0.9, r * 1.4, BONE, segs=6, rings=4)
    bonef((-1.35, 0.28, -1.45), (-0.95, 0.28, -1.18), 0.03)
    bonef((1.05, 0.28, -1.4), (1.38, 0.28, -1.12), 0.026)
    horn(mb, curve(V(1.25, 0.27, -1.5), V(1.45, 0.3, -1.42), V(1.55, 0.38, -1.25), n=5), 0.035, 0.006, BONE_DK, BONE_HI, segs=6, ridge=0.12)
    return mb


# ====================================================================== сиденье
def drape(mb, rnd, hw, z_back, z_edge, y_top, hem, cols, nx=12, fold=0.03, nfold=4.5, re=0.05, phase=0.0):
    """Ткань/мех: лежит на сиденье от z_back до переднего края z_edge, перегибается и свисает до hem(u), u ∈ [−1, 1].
    Складки растут книзу; цвет — по гребням/впадинам складок. cols = (тень, основной, блик)."""
    dk, mid, hi = cols
    rows = []
    for k in range(4):
        rows.append(("flat", k / 3))
    for k in range(1, 4):
        rows.append(("edge", k / 3))
    for k in range(1, 6):
        rows.append(("hang", k / 5))

    def P(u, row):
        x = u * hw
        kind, t = row
        if kind == "flat":
            return V(x, y_top, z_back + (z_edge - z_back) * t), 0.0
        if kind == "edge":
            a = t * math.pi / 2
            return V(x, y_top - re + re * math.cos(a), z_edge - re * math.sin(a)), 0.0
        y0 = y_top - re
        yb = hem(u)
        y = y0 + (yb - y0) * t
        f = 0.5 + 0.5 * math.sin(u * math.pi * nfold + phase)
        return V(x * (1 + 0.04 * t), y, z_edge - re - fold * f * t ** 0.8 - 0.01 * t), f * t
    grid = []
    for row in rows:
        line = []
        for i in range(nx + 1):
            u = -1 + 2 * i / nx
            p, f = P(u, row)
            if row[0] == "flat":
                c = cmix(mid, hi, 0.55)
            elif row[0] == "edge":
                c = cmix(mid, hi, 0.75)
            else:
                c = cmix(dk, hi, 0.25 + 0.65 * f) if f > 0.02 else cmix(dk, mid, 0.6)
            line.append((p, c))
        grid.append(line)
    for r in range(len(grid) - 1):
        for i in range(nx):
            q = [grid[r][i], grid[r][i + 1], grid[r + 1][i + 1], grid[r + 1][i]]
            out = V(0, 1, 0) if rows[r][0] == "flat" else (V(0, 0.7, -0.7) if rows[r][0] == "edge" else V(0, 0, -1))
            pc(mb, [p for p, _ in q], [c for _, c in q], out)
    return [p for p, _ in grid[-1]]


def build_throne_seat():
    """Сиденье: каменный короб с костяными рёбрами спереди, мягкая алая подушка, мех и алая ткань свисают складками."""
    mb = MB()
    rnd = random.Random(72)
    rock(mb, rnd, (0, 0.74, -0.18), (1.56, 0.52, 1.24), 0.04, ST, ST_HI, jit=0.006)
    # костяные рёбра на передней стенке: пары наклонных изогнутых костей
    for x in (0.14, 0.38, 0.6):
        for s in (-1, 1):
            a = V(s * x, 0.52, -0.8)
            pts = curve(a, a + V(s * 0.03, 0.18, -0.1), a + V(s * 0.12, 0.42, -0.04), n=6)
            horn(mb, pts, 0.032, 0.012, BONE_DK, BONE_HI, segs=6, ridge=0.14)
    for a, b in (((-0.27, 0.55, -0.81), (-0.25, 0.92, -0.81)), ((0.26, 0.55, -0.81), (0.28, 0.9, -0.81)), ((-0.72, 0.6, -0.81), (-0.5, 0.95, -0.81))):
        glow_crack(mb, crk(rnd, a, b, (0, 0, -1), n=4, j=0.025), (0, 0, -1), w=0.016, bw=0.05, lift=0.003)
    # подушка — мягкая, скруглённая
    soft_box(mb, (0, 1.07, -0.18), (1.38, 0.17, 1.14), 0.06,
             lambda n: CLOTH_HI if n.y > 0.7 else (CLOTH if n.y > -0.3 else CLOTH_DK), n=3)
    # мех под тканью: шире, свисает ниже, с бахромой
    hem_f = lambda u: 0.66 + 0.05 * math.sin(u * 9.0) + 0.04 * abs(u)
    low = drape(mb, rnd, 0.7, -0.05, -0.76, 1.165, hem_f, (FUR_DK, FUR, FUR_HI), nx=14, fold=0.025, nfold=6.5, re=0.05, phase=0.7)
    for i, p in enumerate(low):
        for k in range(2):
            d = V(rnd.uniform(-0.3, 0.3), -1, rnd.uniform(-0.5, -0.1))
            tuft(mb, p + V(rnd.uniform(-0.03, 0.03), 0.02, 0), d, rnd.uniform(0.07, 0.13), 0.022, FUR_DK, FUR_HI)
    for i in range(14):   # клочья меха по бокам подушки
        u = -1 + 2 * i / 13
        p = V(u * 0.72, 1.12, rnd.uniform(-0.6, 0.2))
        if abs(u) > 0.85:
            tuft(mb, p, V(math.copysign(1, u), -0.4, rnd.uniform(-0.3, 0.3)), rnd.uniform(0.08, 0.12), 0.025, FUR_DK, FUR_HI)
    # алая ткань поверх: клином вниз по центру
    hem_c = lambda u: 0.66 + 0.2 * abs(u) ** 1.2 + 0.02 * math.sin(u * 13.0)
    lowc = drape(mb, rnd, 0.52, 0.1, -0.79, 1.185, hem_c, (CLOTH_DK, CLOTH, CLOTH_HI), nx=12, fold=0.035, nfold=4.0, re=0.06)
    for i in range(len(lowc) - 1):    # кайма снизу — тонкий тёмный край
        a, b = lowc[i], lowc[i + 1]
        pc(mb, [a, b, b + V(0, 0.025, 0.003), a + V(0, 0.025, 0.003)], [CLOTH_DK] * 4, (0, 0, -1))
    return mb


# ====================================================================== подлокотники
def holed_block(mb, x0, x1, y0, y1, z0, z1, hy, hz, r, col, n=20):
    """Каменная тумба со сквозным круглым отверстием поперёк (по X)."""
    pc(mb, [V(x0, y0, z0), V(x1, y0, z0), V(x1, y1, z0), V(x0, y1, z0)], [col] * 4, (0, 0, -1))
    pc(mb, [V(x0, y0, z1), V(x1, y0, z1), V(x1, y1, z1), V(x0, y1, z1)], [kmul(col, 0.8)] * 4, (0, 0, 1))
    pc(mb, [V(x0, y1, z0), V(x1, y1, z0), V(x1, y1, z1), V(x0, y1, z1)], [ST_HI] * 4, (0, 1, 0))
    corners = [(y0, z0), (y0, z1), (y1, z0), (y1, z1)]
    ang = lambda yy, zz: math.atan2(yy - hy, zz - hz) % (2 * math.pi)
    for x, sx in ((x0, -1), (x1, 1)):
        circ, rect = [], []
        for k in range(n):
            a = 2 * math.pi * k / n
            dy, dz = math.sin(a), math.cos(a)
            circ.append(V(x, hy + r * dy, hz + r * dz))
            ts = []
            if dy > 1e-6: ts.append((y1 - hy) / dy)
            if dy < -1e-6: ts.append((y0 - hy) / dy)
            if dz > 1e-6: ts.append((z1 - hz) / dz)
            if dz < -1e-6: ts.append((z0 - hz) / dz)
            t = min(ts)
            rect.append(V(x, hy + t * dy, hz + t * dz))
        for k in range(n):
            k1 = (k + 1) % n
            a0, a1 = 2 * math.pi * k / n, 2 * math.pi * (k + 1) / n
            poly = [circ[k], rect[k]]
            for yy, zz in corners:
                ac = ang(yy, zz)
                if a0 < ac < a1:
                    poly.append(V(x, yy, zz))
            poly += [rect[k1], circ[k1]]
            pc(mb, poly, [col] * len(poly), (sx, 0, 0))
        # кант вокруг отверстия
        for k in range(n):
            k1 = (k + 1) % n
            a = circ[k]; b = circ[k1]
            ca = V(x, hy, hz)
            pc(mb, [a, b, b + (b - ca).normalized() * 0.035 + V(sx * 0.012, 0, 0), a + (a - ca).normalized() * 0.035 + V(sx * 0.012, 0, 0)],
               [ST_HI if (a.y > hy) else ST] * 4, (sx, 0, 0))
    xm = (x0 + x1) / 2
    for k in range(n):
        k1 = (k + 1) % n
        a, b = 2 * math.pi * k / n, 2 * math.pi * k1 / n
        for (xa, xb, ca, cb) in ((x0, xm, ST_DK, ST_BK), (xm, x1, ST_BK, ST_DK)):
            p = [V(xa, hy + r * math.sin(a), hz + r * math.cos(a)), V(xa, hy + r * math.sin(b), hz + r * math.cos(b)),
                 V(xb, hy + r * math.sin(b), hz + r * math.cos(b)), V(xb, hy + r * math.sin(a), hz + r * math.cos(a))]
            pc(mb, p, [ca, ca, cb, cb], V(0, -math.sin(a), -math.cos(a)))


def claw(mb, xc, s, y, zf):
    """Когтистая лапа на конце подлокотника: ладонь сверху, четыре пальца переваливают через край, когти вниз; большой палец сбоку."""
    soft_box(mb, (xc, y + 0.07, zf + 0.3), (0.42, 0.15, 0.34), 0.06, lambda n: SKIN_HI if n.y > 0.6 else SKIN, n=2)
    horn(mb, [V(xc, y + 0.06, zf + 0.72), V(xc, y + 0.09, zf + 0.5), V(xc, y + 0.08, zf + 0.34)], 0.1, 0.12, SKIN, SKIN, segs=8, tip=False)
    for f in range(3):
        u = (f - 1.0)
        fx = xc + u * 0.135
        spread = u * 0.05
        path = [V(fx, y + 0.1, zf + 0.3), V(fx + spread * 0.3, y + 0.15, zf + 0.12), V(fx + spread * 0.6, y + 0.11, zf - 0.05),
                V(fx + spread, y - 0.06, zf - 0.13), V(fx + spread, y - 0.22, zf - 0.09)]
        r0 = 0.078 - 0.01 * abs(u)
        horn(mb, path, r0, r0 * 0.72, SKIN, SKIN_HI, segs=9, tip=False, ridge=0.04)
        for j in (1, 2, 3):
            ball(mb, path[j], r0 * 1.15, SKIN_HI, segs=9, rings=5)
        tc = path[-1]
        horn(mb, resample([tc, tc + V(0, -0.1, 0.02), tc + V(0, -0.2, 0.09), tc + V(0, -0.25, 0.19)], 6), r0 * 0.72, 0.004, TALON_HI, BONE_HI, segs=7, cap0=False)
    tb = V(xc + s * 0.2, y + 0.08, zf + 0.25)
    path = [tb, tb + V(s * 0.08, -0.04, -0.14), tb + V(s * 0.09, -0.2, -0.22)]
    horn(mb, path, 0.055, 0.04, SKIN, SKIN_HI, segs=8, tip=False)
    ball(mb, path[1], 0.06, SKIN_HI, segs=8, rings=4)
    tc = path[-1]
    horn(mb, [tc, tc + V(0, -0.1, 0.0), tc + V(-s * 0.02, -0.18, 0.06)], 0.04, 0.004, TALON_HI, BONE_HI, segs=6, cap0=False)
    for f in range(3):   # шипы на костяшках
        b = V(xc + (f - 1) * 0.12, y + 0.16, zf + 0.15)
        horn(mb, [b, b + V(0, 0.05, 0.02), b + V(0, 0.09, 0.06)], 0.022, 0.003, TALON, TALON_HI, segs=5, cap0=False)


def build_throne_arms():
    """Подлокотники: тумбы со сквозным кругом, массивная плита сверху, когтистые лапы, шипы, светящиеся шевроны и трещины."""
    mb = MB()
    rnd = random.Random(73)
    for s in (-1, 1):
        x0, x1 = sorted((s * 0.77, s * 1.21))
        xc = s * 0.99
        holed_block(mb, x0, x1, 0.48, 1.42, -0.9, 0.42, 0.98, -0.24, 0.21, ST)
        # кромки тумбы — светлые «фаски»
        for x in (x0, x1):
            pc(mb, [V(x, 0.5, -0.903), V(x, 1.42, -0.903), V(x + (0.035 if x == x0 else -0.035), 1.42, -0.903), V(x + (0.035 if x == x0 else -0.035), 0.5, -0.903)], [ST_HI] * 4, (0, 0, -1))
        # массивная плита сверху
        rock(mb, rnd, (xc, 1.49, -0.3), (0.56, 0.15, 1.46), 0.04, ST, ST_HI, jit=0.008)
        # шевроны на передней стенке и трещины по бокам
        for k in range(3):
            y = 0.64 + k * 0.21
            glow_crack(mb, [V(xc - 0.13, y + 0.08, -0.9), V(xc, y - 0.03, -0.9), V(xc + 0.13, y + 0.08, -0.9)], (0, 0, -1), w=0.026, bw=0.06, lift=0.004, taper=False)
        xo = x1 if s > 0 else x0
        glow_crack(mb, crk(rnd, (xo, 0.52, 0.32), (xo, 0.86, 0.02), (s, 0, 0), n=5, j=0.04), (s, 0, 0), w=0.02, bw=0.06, lift=0.003)
        glow_crack(mb, crk(rnd, (xo, 1.38, -0.75), (xo, 1.1, -0.55), (s, 0, 0), n=4, j=0.03), (s, 0, 0), w=0.016, bw=0.05, lift=0.003)
        glow_crack(mb, crk(rnd, (xc - 0.1, 1.567, -0.1), (xc + 0.12, 1.567, 0.3), (0, 1, 0), n=4, j=0.03), (0, 1, 0), w=0.016, bw=0.05, lift=0.003)
        # шипы по наружной кромке плиты
        for k in range(4):
            b = V(s * 1.24, 1.5, -0.62 + k * 0.3)
            horn(mb, [b, b + V(s * 0.1, 0.04, 0.0), b + V(s * 0.17, 0.14, 0.05)], 0.05, 0.004, TALON, TALON_HI, segs=6)
        claw(mb, xc, s, 1.565, -1.0)
    return mb


# ====================================================================== спинка
HW, Y0, YS, YA = 0.9, 0.95, 3.45, 4.42       # полуширина, низ, пята арки, вершина
FW = 0.17                                    # ширина рамы
ZF, ZO, ZP, ZB = 0.33, 0.4, 0.445, 0.86      # лицо рамы, внешняя кромка, основание поля, тыл


def back_outline():
    arc = [(a, YS + y) for a, y in arch_pts(2 * HW, YA - YS, 12)]
    return [(-HW, Y0)] + arc + [(HW, Y0)]


def build_throne_back():
    """Спинка: рама-арка с кантом и рунами, поле из выпуклых плит со светящимися щелями (хребет и «ёлочка»),
    боковые стойки из колотых блоков со светящимися шевронами."""
    mb = MB()
    rnd = random.Random(74)
    O = back_outline()
    O1 = inset2(O, 0.035)
    I1 = inset2(O, FW - 0.035)
    I = inset2(O, FW)
    n = len(O)
    cxy = (0.0, (Y0 + YA) / 2)

    def vz(p, z): return V(p[0], p[1], z)
    # блоки рамы: оттенок меняется по сегментам (как отдельные камни арки)
    seg_k = [rnd.uniform(0.85, 1.12) for _ in range(n)]
    blk = [i // 3 for i in range(n)]
    for i in range(n):
        j = (i + 1) % n
        k = seg_k[blk[i]]
        ex, ey = O[j][0] - O[i][0], O[j][1] - O[i][1]
        on = Vector((ey, -ex)).normalized()
        mid = Vector(((O[i][0] + O[j][0]) / 2 - cxy[0], (O[i][1] + O[j][1]) / 2 - cxy[1]))
        if on.dot(mid) < 0:
            on = -on
        out3 = V(on.x, on.y, 0)
        # лицо рамы
        pc(mb, [vz(O1[i], ZF), vz(O1[j], ZF), vz(I1[j], ZF), vz(I1[i], ZF)], [kmul(ST, k)] * 4, (0, 0, -1))
        # внешняя фаска — блик сверху
        c_o = kmul(ST_LT, k) if on.y > 0.3 else kmul(ST_HI, k)
        pc(mb, [vz(O[i], ZO), vz(O[j], ZO), vz(O1[j], ZF), vz(O1[i], ZF)], [c_o] * 4, out3 + V(0, 0, -1))
        # внутренняя фаска к полю — в тени
        pc(mb, [vz(I1[i], ZF), vz(I1[j], ZF), vz(I[j], ZP), vz(I[i], ZP)], [kmul(ST, k), kmul(ST, k), ST_DK, ST_DK], -out3 + V(0, 0, -1))
        # внешняя стенка и тыл
        pc(mb, [vz(O[i], ZO), vz(O[j], ZO), vz(O[j], ZB), vz(O[i], ZB)], [kmul(ST, k * 0.9)] * 4, out3)
    pc(mb, [vz(p, ZB) for p in O], [ST_DK] * n, (0, 0, 1))
    # швы между камнями рамы
    for i in range(0, n, 3):
        strip(mb, [vz(O1[i], ZF), vz(I1[i], ZF)], (0, 0, -1), 0.018, ST_BK, lift=0.002)
    # основание поля — светится (видно в щелях между плитами)
    pc(mb, [vz(p, ZP) for p in I], [VEIN] * len(I), (0, 0, -1))
    # плиты поля: зеркальные пары зёрен → хребет по центру и «ёлочка» щелей
    # зёрна — по «ёлочке» (ряды со сдвигом и наклоном вверх к краям), но с заметным разбросом: плиты разные
    seeds = []
    y = 1.08
    r = 0
    while y < 4.3:
        xs = [0.17, 0.5] if r % 2 == 0 else [0.33, 0.66]
        for x in xs:
            jx, jy = rnd.uniform(-0.09, 0.09), rnd.uniform(-0.12, 0.12)
            xx = max(0.08, x + jx)
            seeds += [(xx, y + jy + 0.28 * xx), (-xx * rnd.uniform(0.9, 1.1), y + rnd.uniform(-0.12, 0.12) + 0.28 * xx)]
        y += rnd.uniform(0.3, 0.42)
        r += 1
    cells = voronoi(seeds, I)
    plates(mb, rnd, cells, lambda x, y, d: V(x, y, ZP - d), (0, 0, -1), gap=0.03, bev=0.03, h=0.075, col=kmul(ST, 1.18), hi=kmul(ST_HI, 1.15), crack_p=0.3, tilt=0.06)
    # руны по раме вверху, по обе стороны от вершины (под черепом) — на тёмной ленте
    na = n - 2
    for side in (-1, 1):
        for k in range(4):
            t = 0.2 + 0.075 * k
            i = int(round((t if side < 0 else 1 - t) * (na - 1))) + 1
            i = max(1, min(n - 2, i))
            a, b = Vector(O1[i]), Vector(I1[i])
            c = (a + b) / 2
            d = Vector(O1[i + 1]) - Vector(O1[i - 1])
            d = d.normalized()
            nn = (a - b).normalized()
            g = GLYPHS[(k * 3 + (side > 0)) % len(GLYPHS)]
            fr = lambda p, c=c, d=d, nn=nn: V(c.x + d.x * (p.x - 0.25) * 0.2 + nn.x * (p.y - 0.5) * 0.15, c.y + d.y * (p.x - 0.25) * 0.2 + nn.y * (p.y - 0.5) * 0.15, ZF - 0.004)
            pc(mb, [fr(Vector((-0.35, -0.2))), fr(Vector((0.85, -0.2))), fr(Vector((0.85, 1.2))), fr(Vector((-0.35, 1.2)))], [ST_DK] * 4, (0, 0, -1))
            for e0, e1 in g:
                glow_crack(mb, [fr(Vector(e0)), fr(Vector(e1))], (0, 0, -1), w=0.016, bw=0.034, base=ST_DK, lift=0.003, taper=False)
    # боковые стойки: колотые блоки, навершие-пирамида, шевроны
    for s in (-1, 1):
        x = s * 1.03
        ys2 = [0.48, 1.3, 2.1, 2.9, 3.62]
        for k in range(len(ys2) - 1):
            rock(mb, rnd, (x, (ys2[k] + ys2[k + 1]) / 2, 0.63), (0.3, ys2[k + 1] - ys2[k] - 0.02, 0.48), 0.035, ST, ST_HI, jit=0.008)
            yc = (ys2[k] + ys2[k + 1]) / 2
            glow_crack(mb, [V(x - 0.09, yc + 0.06, 0.383), V(x, yc - 0.05, 0.383), V(x + 0.09, yc + 0.06, 0.383)], (0, 0, -1), w=0.02, bw=0.05, lift=0.003, taper=False)
        hull(mb, [V(x + dx, 3.62, 0.63 + dz) for dx in (-0.17, 0.17) for dz in (-0.26, 0.26)] + [V(x + s * 0.04, 4.1, 0.63)],
             lambda nn: ST_LT if nn.y > 0.3 else ST_HI)
    return mb


# ====================================================================== череп
SKULL_K = 1.45


def build_throne_skull():
    """Череп демона на вершине спинки: надбровья, скулы, светящиеся глазницы и пасть с клыками, витые рога."""
    mb = _skull()
    c = V(0, YA - 0.02, 0.2)
    mb.xform(lambda p: c + (p - c) * SKULL_K + V(0, 0.05, -0.08))
    return mb


def _skull():
    mb = MB()
    c = V(0, YA - 0.02, 0.2)
    colf = lambda n: SK_HI if n.y > 0.5 else (SK if n.y > -0.35 else SK_DK)
    pts = []
    for j in range(1, 8):
        th = -math.pi / 2 + math.pi * j / 8
        for i in range(12):
            ph = 2 * math.pi * i / 12
            pts.append(c + V(0.27 * math.cos(th) * math.sin(ph), 0.1 + 0.25 * math.sin(th), 0.06 - 0.24 * math.cos(th) * math.cos(ph)))
    hull(mb, pts, colf)                                                          # свод черепа
    hull(mb, [c + V(x, y, z) for x in (-0.25, -0.12, 0.12, 0.25) for y, z in ((0.1, -0.19), (0.17, -0.2), (0.15, -0.13))]
         + [c + V(0, 0.2, -0.22)], colf)                                         # надбровья
    for e in (-1, 1):
        hull(mb, [c + V(e * x, y, z) for x, y, z in ((0.12, -0.02, -0.19), (0.25, 0.0, -0.1), (0.22, -0.11, -0.12), (0.14, -0.12, -0.17), (0.2, 0.04, -0.04))], colf)
    hull(mb, [c + V(x, y, z) for x in (-0.13, 0.13) for y, z in ((0.0, -0.2), (-0.15, -0.21), (-0.15, -0.05), (0.02, -0.05))] + [c + V(0, -0.06, -0.25)], colf)
    # глазницы: тёмные впадины со светящимися злыми глазами и отсветом
    for e in (-1, 1):
        q = c + V(e * 0.1, 0.05, -0.222)
        sock = [q + V(e * 0.085 * math.cos(a), 0.05 * math.sin(a) + e * 0.02 * math.cos(a) * 0 + 0.018 * math.cos(a) * 1, 0) for a in [2 * math.pi * k / 10 for k in range(10)]]
        pc(mb, sock, [SK_DK] * 10, (0, 0, -1))
        eye = [q + V(e * x, y, -0.004) for x, y in ((-0.06, -0.005), (-0.01, -0.025), (0.055, 0.0), (0.03, 0.022), (-0.03, 0.012))]
        pc(mb, eye, [VEIN_HI, VEIN, VEIN, VEIN_HI, VEIN_HI], (0, 0, -1))
        halo = [q + V(e * 0.095 * math.cos(a), 0.06 * math.sin(a) + 0.018 * math.cos(a), -0.002) for a in [2 * math.pi * k / 10 for k in range(10)]]
        for k in range(10):
            k1 = (k + 1) % 10
            pc(mb, [sock[k] + V(0, 0, -0.001), sock[k1] + V(0, 0, -0.001), halo[k1], halo[k]], [EMBER, EMBER, SK, SK], (0, 0, -1))
    # нос
    pc(mb, [c + V(-0.04, -0.035, -0.246), c + V(0.04, -0.035, -0.246), c + V(0, 0.03, -0.236)], [SK_DK] * 3, (0, 0, -1))
    # пасть: свечение, верхние зубы и клыки, нижняя челюсть
    pc(mb, [c + V(-0.11, -0.16, -0.205), c + V(0.11, -0.16, -0.205), c + V(0.09, -0.25, -0.18), c + V(-0.09, -0.25, -0.18)], [VEIN, VEIN, VEIN_DK, VEIN_DK], (0, 0, -1))
    for i in range(7):
        x = -0.09 + i * 0.03
        L = 0.07 if i in (0, 6) else 0.04
        b = c + V(x, -0.15, -0.215)
        horn(mb, [b, b + V(0, -L * 0.5, -0.004), b + V(-x * 0.1, -L, 0.004)], 0.011 if i in (0, 6) else 0.008, 0.002, BONE, BONE_HI, segs=5)
    hull(mb, [c + V(x, y, z) for x in (-0.12, 0.12) for y, z in ((-0.26, -0.18), (-0.33, -0.15), (-0.3, -0.02), (-0.24, -0.04))] + [c + V(0, -0.34, -0.19)], colf)
    for x in (-0.08, 0.08):
        b = c + V(x, -0.265, -0.2)
        horn(mb, [b, b + V(0, 0.04, -0.004), b + V(0, 0.075, 0.004)], 0.012, 0.002, BONE, BONE_HI, segs=5)
    # рога: толстые, витые, вверх и наружу
    for e in (-1, 1):
        a = c + V(e * 0.19, 0.27, 0.06)
        pts = [a, a + V(e * 0.16, 0.06, 0.0), a + V(e * 0.27, 0.22, -0.02), a + V(e * 0.28, 0.42, -0.06), a + V(e * 0.2, 0.6, -0.08), a + V(e * 0.1, 0.72, -0.05)]
        horn(mb, resample(pts, 12), 0.085, 0.01, HORN, HORN_HI, segs=8, ridge=0.08)
    return mb


# ====================================================================== бивни
def build_throne_tusks(side):
    """Ряд костяных бивней вдоль стойки спинки и большой рог-полумесяц над ней (одна сторона)."""
    mb = MB()
    s = side
    for k in range(5):
        y = 0.95 + k * 0.58
        a = V(s * 1.17, y, 0.58)
        L = 0.8 + 0.1 * k
        pts = curve(a, a + V(s * 0.38 * L, 0.1, -0.2 * L), a + V(s * 0.46 * L, 0.72 * L, -0.42 * L), n=10)
        horn(mb, pts, 0.085 + 0.012 * k, 0.012, BONE_DK, BONE_HI, segs=8, ridge=0.07)
    a = V(s * 1.02, 3.95, 0.66)
    pts = curve(a, a + V(s * 1.05, 0.35, 0.08), a + V(s * 0.62, 1.95, -0.2), n=16)
    horn(mb, pts, 0.18, 0.014, BONE_DK, BONE_HI, segs=10, ridge=0.06)
    return mb


# ====================================================================== крылья
def membrane(mb, rnd, A, B, wrist, nt=7, nv=6, scallop=0.2, billow=0.12, holes=1, veins=True, s=1):
    """Перепонка между краями A и B (ломаные от запястья к кончикам): провис назад, фестоны и рваная кромка,
    дыры у края; двусторонняя; светящиеся прожилки спереди."""
    A, B = resample(A, nt), resample(B, nt)
    mid = (A[-1] + B[-1]) / 2
    inward = (wrist - mid).normalized()
    span = (A[-1] - B[-1]).length
    jag = [0.0] + [rnd.uniform(0.0, 0.07) for _ in range(nv - 1)] + [0.0]
    grid, cols = [], []
    for i in range(nt + 1):
        t = i / nt
        row, crow = [], []
        for j in range(nv + 1):
            v = j / nv
            sv = math.sin(math.pi * v)
            p = A[i].lerp(B[i], v)
            p = p + inward * ((scallop * span * sv + jag[j]) * t ** 2.2)
            p = p + V(0, 0, billow * sv * math.sin(math.pi * min(1.0, t * 1.1)))
            row.append(p)
            crow.append(cmix(MEMB_DK, MEMB_HI, max(0.0, min(1.0, sv ** 0.7 * (0.25 + 0.75 * t) - 0.08))))
        grid.append(row); cols.append(crow)
    hole = set()
    for _ in range(holes):
        hole.add((rnd.randint(nt - 3, nt - 2), rnd.randint(1, nv - 2)))
    for i in range(nt):
        for j in range(nv):
            if (i, j) in hole:
                continue
            q = [grid[i][j], grid[i][j + 1], grid[i + 1][j + 1], grid[i + 1][j]]
            cq = [cols[i][j], cols[i][j + 1], cols[i + 1][j + 1], cols[i + 1][j]]
            pc(mb, [p + V(0, 0, -0.007) for p in q], cq, (0, 0, -1))
            pc(mb, [p + V(0, 0, 0.007) for p in q], [kmul(c, 0.7) for c in cq], (0, 0, 1))
    # кромка — тонкий тёмный кант по фестонам
    for j in range(nv):
        a, b = grid[nt][j], grid[nt][j + 1]
        pc(mb, [a + V(0, 0, -0.009), b + V(0, 0, -0.009), b + V(0, 0, 0.009), a + V(0, 0, 0.009)], [MEMB_DK] * 4, (b - a).cross(V(0, 0, 1)) * -s)
    if veins:
        vm = 0.5 + rnd.uniform(-0.08, 0.08)
        path = [grid[i][0].lerp(grid[i][nv], vm) + V(0, 0, -0.011) for i in range(1, nt)]
        for p in path:
            pass
        glow_crack(mb, path, (0, 0, -1), w=0.022, bw=0.06, base=MEMB, lift=0.0)
        k0 = nt // 2
        for dv in (-0.22, 0.22):
            br = [path[k0 - 1]] + [grid[i][0].lerp(grid[i][nv], vm + dv * (i - k0 + 1) / (nt - k0)) + V(0, 0, -0.011) for i in range(k0 + 1, nt)]
            glow_crack(mb, br, (0, 0, -1), w=0.016, bw=0.045, base=MEMB, lift=0.0)


def build_throne_wing(side):
    """Крыло летучей мыши: плечо и предплечье с суставами, коготь запястья, четыре пальца с суставами и коготками,
    четыре перепонки (между пальцами и от последнего пальца к телу)."""
    mb = MB()
    rnd = random.Random(80 + side)
    s = side
    root = V(s * 1.08, 3.35, 0.9)
    elbow = V(s * 1.62, 4.45, 1.02)
    wrist = V(s * 2.08, 5.2, 0.96)
    body = V(s * 1.15, 1.55, 0.92)
    horn(mb, [root, (root + elbow) / 2 + V(s * 0.03, 0.05, 0.03), elbow], 0.085, 0.07, WB, WB_HI, segs=8, tip=False)
    horn(mb, [elbow, (elbow + wrist) / 2 + V(-s * 0.04, 0.04, 0.0), wrist], 0.07, 0.06, WB, WB_HI, segs=8, tip=False)
    for j, r in ((root, 0.1), (elbow, 0.095), (wrist, 0.085)):
        ball(mb, j, r, WB_HI, segs=8, rings=5)
    # коготь запястья — крюк вверх и внутрь
    horn(mb, [wrist + V(0, 0.05, 0), wrist + V(-s * 0.02, 0.22, -0.02), wrist + V(-s * 0.12, 0.36, -0.06), wrist + V(-s * 0.22, 0.4, -0.08)], 0.05, 0.005, WB, BONE_HI, segs=6)
    tips = [V(s * 3.3, 5.05, 0.76), V(s * 3.5, 3.9, 0.72), V(s * 3.1, 2.75, 0.78), V(s * 2.38, 1.9, 0.86)]
    fingers = []
    for k, t in enumerate(tips):
        kn = wrist.lerp(t, 0.48) + V(0, 0.1 - 0.05 * k, 0.07)
        f = [wrist, kn, t]
        horn(mb, resample([wrist, kn], 4), 0.055, 0.04, WB, WB_HI, segs=7, tip=False, cap0=False)
        horn(mb, resample([kn, t], 5), 0.04, 0.012, WB, WB_HI, segs=7, cap0=False)
        ball(mb, kn, 0.052, WB_HI, segs=7, rings=4)
        d = (t - kn).normalized()
        horn(mb, [t, t + d * 0.08 + V(0, -0.03, 0), t + d * 0.12 + V(0, -0.1, -0.02)], 0.018, 0.003, TALON, TALON_HI, segs=5, cap0=False)
        fingers.append(f)
    for k in range(3):
        membrane(mb, rnd, fingers[k], fingers[k + 1], wrist, scallop=0.2, billow=0.1, holes=1 if k != 1 else 2, s=s)
    membrane(mb, rnd, fingers[3], [wrist, elbow, root, body], wrist, scallop=0.12, billow=0.08, holes=1, veins=True, s=s)
    return mb
