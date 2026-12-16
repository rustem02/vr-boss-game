# Комнаты замка — модульный набор для Godot (WorldMat: цвет и материал в вершинах).
# Запуск:
#   blender -b --factory-startup -P tools/blender/rooms.py -- assets/rooms/rooms.glb
#
# Оболочки (стены из тёсаного камня, пилястры, крестовые своды с нервюрами, пол, витражи, дверь в зал) для
# покоев, кухни и зала трофеев и пять комнат по референсам: казна, кузница в лавовой пещере, темница,
# зал совета и башня Всевидящего ока.
# Координаты — комнаты в Godot: начало — центр пола, дверь в тронный зал — на стене +Z, игрок смотрит на −Z.
import os
import sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from kit import *  # noqa: E402,F401,F403
import throne as TH  # noqa: E402

OUT = sys.argv[sys.argv.index("--") + 1] if "--" in sys.argv else "rooms.glb"

DOOR_HW, DOOR_SPR, DOOR_APEX, DOOR_D = 1.05, 2.45, 3.2, 0.45   # проём двери в зал (портал — в глубине)

IRN, IRN_HI, IRN_DK = C(0x2c2a34, m=M_IRON), C(0x6a6678, m=M_IRON), C(0x16141a, m=M_IRON)
LEAD = C(0x141018, m=M_IRON)
WD, WD_HI, WD_DK = C(0x5a3a24, m=M_WOOD), C(0x7a5434, m=M_WOOD), C(0x2e1c10, m=M_WOOD)
GOLD, GOLD_HI, GOLD_DK = C(0xe8a82a, m=M_GOLD), C(0xffe07a, m=M_GOLD), C(0x8a5a12, m=M_GOLD)
CLOTH_R, CLOTH_RH, CLOTH_RD = C(0x8a1828, m=M_CLOTH), C(0xb82a3c, m=M_CLOTH), C(0x420812, m=M_CLOTH)
FLAME = G(0xffa040)
EMB = G(0xff5a1a)


def pal(h, m=M_STONE):
    c = C(h, m=m)
    return {"b": c, "hi": kmul(c, 1.28), "lt": kmul(c, 1.6), "dk": kmul(c, 0.62), "dd": kmul(c, 0.3)}


# ====================================================================== стены
class Wall:
    """Стена комнаты: a — вдоль стены, y — вверх, d — от стены в комнату."""
    def __init__(self, side, hx=0.0, hz=0.0, base=None, t=None, o=None, half=None):
        self.side = side
        if side == 'G':      # произвольная стена: base — середина низа, t — вдоль, o — в комнату
            self.o, self.t, self.base, self.half = Vector(o).normalized(), Vector(t).normalized(), Vector(base), half
        elif side == 'N':
            self.o, self.t, self.base, self.half = V(0, 0, 1), V(1, 0, 0), V(0, 0, -hz), hx
        elif side == 'S':
            self.o, self.t, self.base, self.half = V(0, 0, -1), V(1, 0, 0), V(0, 0, hz), hx
        elif side == 'W':
            self.o, self.t, self.base, self.half = V(1, 0, 0), V(0, 0, 1), V(-hx, 0, 0), hz
        else:
            self.o, self.t, self.base, self.half = V(-1, 0, 0), V(0, 0, 1), V(hx, 0, 0), hz

    def P(self, a, y, d=0.0):
        return self.base + self.t * a + V(0, y, 0) + self.o * d

    def p2(self):
        return lambda a, y: self.P(a, y)

    def rot(self):
        t, o = self.t, self.o
        return lambda p: t * p.x + V(0, p.y, 0) + o * p.z

    def box(self, mb, a, y, d, sa, sy, sd, col, hi=None, b=0.02):
        cbox(mb, self.P(a, y, d), (sa, sy, sd), b, col, hi, rot=self.rot())


def arch_outline(ac, hw, sill, spr, apex, n=8):
    """Контур стрельчатого проёма [(a, y)] против часовой (для clip_poly)."""
    pts = [(ac + a, spr + y) for a, y in arch_pts(2 * hw, apex - spr, n)]
    out = [(ac - hw, sill)] + pts + [(ac + hw, sill)]
    return list(reversed(out))


def archivolt(mb, W, ac, hw, sill, spr, apex, col, w=0.2, d=0.09, n=10):
    """Обрамление проёма — профиль по стрельчатой арке и откосам, выступает из стены."""
    pts = [(ac - hw, sill)] + [(ac + a, spr + y) for a, y in arch_pts(2 * hw, apex - spr, n)] + [(ac + hw, sill)]
    pts3 = [W.P(a, y, 0.0) for a, y in pts]
    fr = []
    for i in range(len(pts3)):
        A = pts3[max(i - 1, 0)]; B = pts3[min(i + 1, len(pts3) - 1)]
        T = (B - A).normalized()
        U = T.cross(W.o).normalized()        # в плоскости стены, поперёк кромки
        # наружу от проёма
        mid = W.P(ac, (sill + apex) / 2)
        if U.dot(pts3[i] - mid) < 0:
            U = -U
        fr.append((pts3[i], U, W.o))
    prof = [(0.0, -0.01), (w, -0.01), (w, d * 0.6), (w * 0.75, d), (0.0, d)]
    sweep(mb, prof, fr, col, cap0=True, cap1=True)


def glass(mb, W, ac, hw, sill, spr, apex, depth, style, rnd, mull=True):
    """Окно: свинцовая подложка, стёкла по ячейкам (витраж / ночное небо / закат), средник и крестовина."""
    out = arch_outline(ac, hw, sill, spr, apex)
    mb.poly([W.P(a, y, -depth - 0.01) for a, y in out], LEAD, W.o)
    cols = 2 if mull else 1
    cw = 2 * hw / cols
    rows = max(2, int((apex - sill) / 0.42))
    rh = (apex - sill) / rows
    g = 0.022

    def skycol(y):
        t = (y - sill) / max(apex - sill, 1e-6)
        if style == 'night':
            return cmix(G(0x3a2a70), G(0x0a0820), t ** 0.7)
        if style == 'blood':
            return cmix(G(0xe0602a), G(0x3a0a20), t ** 0.8)
        if style == 'dusk':
            return cmix(G(0xc87aa8), G(0x2a2058), t ** 0.8)
        return None
    PAL = [G(0x6a3ad8), G(0x3a50d0), G(0xc0306a), G(0xe0a040), G(0x8a40c0), G(0x40a0c8)]
    for i in range(cols):
        for j in range(rows):
            cell = [(ac - hw + i * cw + g, sill + j * rh + g), (ac - hw + (i + 1) * cw - g, sill + j * rh + g),
                    (ac - hw + (i + 1) * cw - g, sill + (j + 1) * rh - g), (ac - hw + i * cw + g, sill + (j + 1) * rh - g)]
            pts = clip_poly(cell, out)
            if len(pts) < 3:
                continue
            if style == 'stained':
                c = rnd.choice(PAL)
                k = rnd.uniform(0.75, 1.1)
                TH.pc(mb, [W.P(a, y, -depth) for a, y in pts], [kmul(c, k * (0.85 + 0.3 * (y - sill) / (apex - sill))) for a, y in pts], W.o)
            else:
                TH.pc(mb, [W.P(a, y, -depth) for a, y in pts], [skycol(y) for a, y in pts], W.o)
    if style in ('night', 'blood', 'dusk'):
        # звёзды / искры облаков
        n = int(hw * (apex - sill) * (6 if style == 'night' else 2))
        for _ in range(n):
            a = rnd.uniform(ac - hw * 0.9, ac + hw * 0.9)
            y = rnd.uniform(sill + (apex - sill) * 0.25, apex - 0.15)
            if len(clip_poly([(a - 0.01, y - 0.01), (a + 0.01, y - 0.01), (a + 0.01, y + 0.01), (a - 0.01, y + 0.01)], out)) < 3:
                continue
            s = rnd.uniform(0.012, 0.03)
            c = G(0xf0e8ff) if style == 'night' else G(0xffc080)
            mb.poly([W.P(a - s, y, -depth + 0.004), W.P(a, y - s, -depth + 0.004), W.P(a + s, y, -depth + 0.004), W.P(a, y + s, -depth + 0.004)], c, W.o)
    if mull and cols == 2:
        W.box(mb, ac, (sill + spr) / 2 + 0.1, -depth * 0.55, 0.09, spr - sill + 0.2, 0.12, IRN_DK, IRN, b=0.01)


def gate_fill(mb, W, ac, hw, sill, spr, apex, depth, sty, rnd):
    """Проём за решёткой (тьма за ней) или закрытые двустворчатые двери."""
    out = arch_outline(ac, hw, sill, spr, apex)
    top = lambda a: spr + arch_rise(a - ac, 2 * hw, apex - spr)
    if sty == 'gate':
        mb.poly([W.P(a, y, -depth) for a, y in out], C(0x0a080e, m=M_STONE), W.o)
        n = int(2 * hw / 0.19)
        for i in range(1, n):
            a = ac - hw + 2 * hw * i / n
            y1 = top(a)
            W.box(mb, a, (sill + y1) / 2, -depth * 0.45, 0.038, y1 - sill, 0.038, IRN, IRN_HI, b=0.008)
            mb.poly([W.P(a - 0.03, y1 - 0.12, -depth * 0.45 + 0.02), W.P(a + 0.03, y1 - 0.12, -depth * 0.45 + 0.02), W.P(a, y1 + 0.0, -depth * 0.45 + 0.02)], IRN_HI, W.o)
        for y in (sill + 0.35, sill + 1.25, spr - 0.1):
            W.box(mb, ac, y, -depth * 0.45 + 0.03, 2 * hw, 0.07, 0.03, IRN, IRN_HI, b=0.008)
        # кольцо замка
        torus(mb, W.P(ac + 0.1, 1.1, -depth * 0.45 + 0.07), W.t, V(0, 1, 0), 0.07, 0.012, IRN_HI, n=10, segs=4)
    else:
        mb.poly([W.P(a, y, -depth) for a, y in out], WD_DK, W.o)
        d = -depth * 0.7
        n = int(2 * hw / 0.24)
        for i in range(n):
            a0 = ac - hw + 2 * hw * i / n + 0.008; a1 = ac - hw + 2 * hw * (i + 1) / n - 0.008
            cell = [(a0, sill), (a1, sill), (a1, apex + 1), (a0, apex + 1)]
            pts = clip_poly(cell, out)
            if len(pts) >= 3:
                mb.poly([W.P(a, y, d) for a, y in pts], kmul(WD, rnd.uniform(0.78, 1.08)), W.o)
        for y in (0.45, 1.5, spr - 0.05):
            for s in (-1, 1):
                a0, a1 = (ac - hw + 0.05, ac - 0.03) if s < 0 else (ac + 0.03, ac + hw - 0.05)
                W.box(mb, (a0 + a1) / 2, y, d + 0.015, a1 - a0, 0.09, 0.025, IRN, IRN_HI, b=0.006)
                for k in range(4):
                    ball(mb, W.P(a0 + (a1 - a0) * (k + 0.5) / 4, y, d + 0.032), 0.014, IRN_HI, segs=5, rings=3)
        W.box(mb, ac, (sill + apex) / 2, d + 0.01, 0.05, apex - sill - 0.1, 0.03, IRN_DK, b=0.006)
        for s in (-1, 1):
            torus(mb, W.P(ac + s * 0.2, 1.25, d + 0.06), W.t, V(0, 1, 0), 0.08, 0.014, IRN_HI, n=10, segs=4)
            cbox(mb, W.P(ac + s * 0.2, 1.36, d + 0.03), (0.07, 0.07, 0.04), 0.01, IRN, IRN_HI, rot=W.rot())


def plinth_band(mb, W, a0, a1, cuts, col, hi, h=0.42, d=0.07):
    """Цоколь вдоль стены с разрывами cuts [(l, r)]."""
    segs = [(a0, a1)]
    for l, r in cuts:
        nxt = []
        for s0, s1 in segs:
            if r <= s0 or l >= s1:
                nxt.append((s0, s1))
            else:
                if l > s0:
                    nxt.append((s0, l))
                if r < s1:
                    nxt.append((r, s1))
        segs = nxt
    for s0, s1 in segs:
        if s1 - s0 > 0.05:
            W.box(mb, (s0 + s1) / 2, h / 2, d / 2 - 0.01, s1 - s0, h, d + 0.02, col, hi, b=0.025)


def pilaster(mb, W, a, ys, p, w=0.52, d=0.2, base=True):
    W.box(mb, a, ys / 2, d / 2, w, ys, d, p["b"], p["hi"], b=0.03)
    if base:
        W.box(mb, a, 0.21, (d + 0.1) / 2, w + 0.16, 0.42, d + 0.1, p["dk"], p["b"], b=0.04)
    W.box(mb, a, ys - 0.14, (d + 0.12) / 2, w + 0.18, 0.28, d + 0.12, p["hi"], p["lt"], b=0.04)


def corbel(mb, W, a, ys, p):
    """Консоль под нервюрой (где нет пилястры — над дверью)."""
    W.box(mb, a, ys - 0.14, 0.16, 0.5, 0.28, 0.32, p["hi"], p["lt"], b=0.04)
    hull(mb, [W.P(a + s * 0.2, ys - 0.28, d) for s in (-1, 1) for d in (0.0, 0.28)] + [W.P(a + s * 0.12, ys - 0.75, d) for s in (-1, 1) for d in (0.0, 0.06)],
         lambda n: p["b"] if n.y < 0.5 else p["hi"])


# ====================================================================== своды
def rib_frames(pts):
    """Кадры для нервюры: U — вниз (в комнату), W — горизонтально поперёк."""
    fr = []
    n = len(pts)
    for i in range(n):
        T = (pts[min(i + 1, n - 1)] - pts[max(i - 1, 0)]).normalized()
        S = T.cross(UP)
        if S.length < 1e-6:
            S = V(1, 0, 0)
        S.normalize()
        N = S.cross(T).normalized()
        if N.y > 0:
            N = -N
        fr.append((pts[i], N, S))
    return fr


RIB = [(-0.03, -0.085), (0.09, -0.075), (0.16, 0.0), (0.09, 0.075), (-0.03, 0.085)]
RIB_BIG = [(-0.03, -0.13), (0.14, -0.11), (0.24, 0.0), (0.14, 0.11), (-0.03, 0.13)]


def rib_line(mb, pts, col, prof=RIB):
    sweep(mb, prof, rib_frames([Vector(p) for p in pts]), col, cap0=True, cap1=True)


def groin_bay(mb, rnd, x0, x1, z0, z1, ys, H, col, nu=8, nv=6, ribs=True, rib_col=None, edges=(True, True, True, True), boss=None):
    """Крестовый свод над пролётом: четыре цилиндрических лотка встречаются по диагоналям (нервюры)."""
    xc, zc = (x0 + x1) / 2, (z0 + z1) / 2
    Sx, Sz = x1 - x0, z1 - z0
    yA = lambda x: ys + arch_rise(x - xc, Sx, H)
    yB = lambda z: ys + arch_rise(z - zc, Sz, H)
    hc = V(xc, ys, zc)
    tris = [((x0, z0), (x1, z0), 'x'), ((x1, z1), (x0, z1), 'x'), ((x1, z0), (x1, z1), 'z'), ((x0, z1), (x0, z0), 'z')]
    for e0, e1, ax in tris:
        def P(u, v):
            x = e0[0] + (e1[0] - e0[0]) * u
            z = e0[1] + (e1[1] - e0[1]) * u
            x += (xc - x) * v
            z += (zc - z) * v
            return V(x, yA(x) if ax == 'x' else yB(z), z)
        for j in range(nv):
            kr = 0.95 if j % 2 else 1.04
            for i in range(nu):
                v0, v1 = j / nv, (j + 1) / nv
                q = [P(i / nu, v0), P((i + 1) / nu, v0), P((i + 1) / nu, v1), P(i / nu, v1)]
                m = sum(q, Vector()) / 4
                mb.poly(q, kmul(col, kr * rnd.uniform(0.92, 1.05)), hc - m)
    if not ribs:
        return
    rc = rib_col or kmul(col, 1.3)
    N = 10
    for a, b in (((x0, z0), (x1, z1)), ((x1, z0), (x0, z1))):
        pts = []
        for k in range(N + 1):
            t = k / N
            x = a[0] + (b[0] - a[0]) * t; z = a[1] + (b[1] - a[1]) * t
            pts.append(V(x, max(yA(x), yB(z)) - 0.01, z))
        rib_line(mb, pts, rc)
    for k, (on, pts) in enumerate(zip(edges, (
            [V(x0 + Sx * t / N, yA(x0 + Sx * t / N) - 0.01, z0) for t in range(N + 1)],
            [V(x0 + Sx * t / N, yA(x0 + Sx * t / N) - 0.01, z1) for t in range(N + 1)],
            [V(x0, yB(z0 + Sz * t / N) - 0.01, z0 + Sz * t / N) for t in range(N + 1)],
            [V(x1, yB(z0 + Sz * t / N) - 0.01, z0 + Sz * t / N) for t in range(N + 1)]))):
        if on:
            rib_line(mb, pts, rc, RIB_BIG)
    if boss is not None:
        y = ys + H - 0.02
        lathe(mb, [(0.0, y - 0.2), (0.14, y - 0.18), (0.22, y - 0.08), (0.22, y)], 8, kmul(col, 1.4), c=(xc, 0, zc))
        if boss:
            ball(mb, V(xc, y - 0.2, zc), 0.08, boss)


def ball(mb, c, r, col, segs=8, rings=5):
    TH.ball(mb, c, r, col, segs=segs, rings=rings)


def lunettes(mb, W, bays, ys, H, col):
    """Стена над карнизом под щековыми арками свода (по пролётам вдоль стены)."""
    for a0, a1 in bays:
        S = a1 - a0
        pts = [W.P((a0 + a1) / 2 + a, ys + y) for a, y in arch_pts(S, H, 10)]
        mb.poly(pts, col, W.o)


def barrel_vault(mb, rnd, x0, x1, z0, z1, ys, H, col, nu=14, ribs_z=(), rib_col=None):
    """Стрельчатый цилиндрический свод вдоль Z; поперечные арки ribs_z."""
    xc, S = (x0 + x1) / 2, x1 - x0
    y = lambda x: ys + arch_rise(x - xc, S, H)
    zs = sorted(set([z0, z1] + list(ribs_z)))
    for zi in range(len(zs) - 1):
        za, zb = zs[zi], zs[zi + 1]
        nzz = max(1, int((zb - za) / 0.55))
        for j in range(nzz):
            z_a = za + (zb - za) * j / nzz; z_b = za + (zb - za) * (j + 1) / nzz
            for i in range(nu):
                xa = x0 + S * i / nu; xb = x0 + S * (i + 1) / nu
                q = [V(xa, y(xa), z_a), V(xb, y(xb), z_a), V(xb, y(xb), z_b), V(xa, y(xa), z_b)]
                m = sum(q, Vector()) / 4
                kr = 1.04 if (i + j) % 2 else 0.96
                mb.poly(q, kmul(col, kr * rnd.uniform(0.92, 1.05)), V(xc, ys, m.z) - m)
    rc = rib_col or kmul(col, 1.3)
    for z in ribs_z:
        pts = [V(x0 + S * t / 16, y(x0 + S * t / 16) - 0.01, z) for t in range(17)]
        rib_line(mb, pts, rc, RIB_BIG)


# ====================================================================== пол
def slab(mb, x0, x1, z0, z1, col, y=0.0, g=0.025, b=0.035, depth=0.035, sh=(0.8, 0.95, 1.2, 0.95)):
    top = [V(x0 + g + b, y, z0 + g + b), V(x1 - g - b, y, z0 + g + b), V(x1 - g - b, y, z1 - g - b), V(x0 + g + b, y, z1 - g - b)]
    bot = [V(x0 + g, y - depth, z0 + g), V(x1 - g, y - depth, z0 + g), V(x1 - g, y - depth, z1 - g), V(x0 + g, y - depth, z1 - g)]
    mb.poly(top, col, UP)
    for i in range(4):
        j = (i + 1) % 4
        mb.poly([bot[i], bot[j], top[j], top[i]], kmul(col, sh[i]), UP)


def flag_floor(mb, rnd, x0, x1, z0, z1, col, grout, row=(0.7, 1.0), wid=(0.6, 1.2), y=0.0, odd=None):
    mb.poly([V(x0, y - 0.04, z0), V(x1, y - 0.04, z0), V(x1, y - 0.04, z1), V(x0, y - 0.04, z1)], grout, UP)
    z = z0
    while z < z1 - 1e-6:
        zb = min(z1, z + rnd.uniform(*row))
        if z1 - zb < row[0] * 0.5:
            zb = z1
        x = x0
        while x < x1 - 1e-6:
            xb = min(x1, x + rnd.uniform(*wid))
            if x1 - xb < wid[0] * 0.45:
                xb = x1
            c = kmul(col, rnd.uniform(0.8, 1.14))
            if odd is not None and rnd.random() < 0.1:
                c = cmix(c, odd, 0.5)
            slab(mb, x, xb, z, zb, c, y=y)
            x = xb
        z = zb


def plank_floor(mb, rnd, x0, x1, z0, z1, col, w=0.26, y=0.0):
    mb.poly([V(x0, y - 0.03, z0), V(x1, y - 0.03, z0), V(x1, y - 0.03, z1), V(x0, y - 0.03, z1)], WD_DK, UP)
    x = x0
    while x < x1 - 1e-6:
        xb = min(x1, x + w)
        z = z0 - rnd.uniform(0, 1.5)
        while z < z1 - 1e-6:
            zb = z + rnd.uniform(1.4, 2.8)
            za, zbb = max(z, z0), min(zb, z1)
            if zbb - za > 0.08:
                c = kmul(col, rnd.uniform(0.8, 1.15))
                slab(mb, x, xb, za, zbb, c, y=y, g=0.008, b=0.012, depth=0.02, sh=(0.75, 1.0, 1.15, 1.0))
            z = zb
        x = xb


# ====================================================================== оболочка комнаты
def room_shell(R):
    """R: hx, hz, h, ys, pal, floor, vault, bx (границы пролётов по X), bz (по Z), windows, door=True, seed, …
    Окна: (сторона, a, hw, sill, spr, apex, стиль)."""
    rnd = random.Random(R.get("seed", 1))
    hx, hz, h, ys, p = R["hx"], R["hz"], R["h"], R["ys"], R["pal"]
    H = h - ys
    bx, bz = R["bx"], R["bz"]
    mb = MB(ao=R.get("ao"))
    stones = {"base": p["b"], "sw": R.get("sw", 1.05), "sh": R.get("sh", 0.52), "bevel": 0.035, "depth": 0.03, "g": 0.022}
    sides = R.get("sides", "NSWE")
    for side in sides:
        W = Wall(side, hx, hz)
        ops = []
        if side == 'S' and R.get("door", True):
            ops.append((0.0, DOOR_HW, 0.0, DOOR_SPR, DOOR_APEX, 'door'))
        for wsd, a, hw, sill, spr, apex, sty in R.get("windows", []):
            if wsd == side:
                ops.append((a, hw, sill, spr, apex, sty))
        ops.sort(key=lambda o: o[0])
        dep = R.get("reveal_side", {}).get(side, R.get("reveal", 0.42))
        wall_row(mb, W.p2(), W.o, -W.half, W.half, 0.0, ys, [o[:5] for o in ops], p["b"], depth=dep,
                 jamb=p["dk"], back=(R.get("cell_back") if dep > 1.0 and side in "WE" else None), stones=stones, n=8, sill_col=p["hi"])
        for ac, hw, sill, spr, apex, sty in ops:
            if sty != 'cell':
                archivolt(mb, W, ac, hw, sill, spr, apex, p["hi"], w=0.17 if sty != 'door' else 0.24)
            if sty in ('gate', 'door2'):
                gate_fill(mb, W, ac, hw, sill, spr, apex, dep, sty, rnd)
            elif sty not in ('door', 'cell', 'open'):
                glass(mb, W, ac, hw, sill, spr, apex, dep, sty, rnd)
        cuts = [(o[0] - o[1] - 0.2, o[0] + o[1] + 0.2) for o in ops if o[2] < 0.5]
        plinth_band(mb, W, -W.half, W.half, cuts, p["dk"], p["b"])
        bnd = bx if side in "NS" else bz
        if R.get("vault") == "flat":
            continue
        # карниз под сводом
        W.box(mb, 0.0, ys + 0.02, 0.07, 2 * W.half, 0.2, 0.14, p["hi"], p["lt"], b=0.04)
        # пилястры по границам пролётов
        for a in bnd[1:-1]:
            if any(abs(a - o[0]) < o[1] + 0.3 for o in ops):
                corbel(mb, W, a, ys, p)
            elif R.get("pilasters", True):
                pilaster(mb, W, a, ys, p)
            else:
                corbel(mb, W, a, ys, p)
        if R.get("vault", "groin") == "groin":
            lunettes(mb, W, list(zip(bnd[:-1], bnd[1:])), ys, H, kmul(p["b"], 0.9))
        elif R.get("vault") == "barrel" and side in "NS":
            pts = [W.P(a, ys + y) for a, y in arch_pts(2 * hx, H, 14)]
            mb.poly(pts, kmul(p["b"], 0.9), W.o)
    # углы — колонки
    if R.get("corners", True):
        for sx in (-1, 1):
            for sz in (-1, 1):
                cbox(mb, (sx * (hx - 0.13), ys / 2, sz * (hz - 0.13)), (0.3, ys, 0.3), 0.03, p["b"], p["hi"])
    # пол
    fl = R.get("floor", "flags")
    if fl == "flags":
        flag_floor(mb, rnd, -hx, hx, -hz, hz, R.get("floor_col", kmul(p["b"], 0.95)), p["dd"], odd=R.get("floor_odd"))
    elif fl == "planks":
        plank_floor(mb, rnd, -hx, hx, -hz, hz, R.get("floor_col", WD))
    # свод
    vt = R.get("vault", "groin")
    if vt == "groin":
        for i in range(len(bx) - 1):
            for j in range(len(bz) - 1):
                groin_bay(mb, rnd, bx[i], bx[i + 1], bz[j], bz[j + 1], ys, H, kmul(p["b"], 0.92), rib_col=p["hi"], boss=R.get("boss"),
                          edges=(True, j == len(bz) - 2, i == 0, True))
    elif vt == "barrel":
        barrel_vault(mb, rnd, -hx, hx, -hz, hz, ys, H, kmul(p["b"], 0.92), ribs_z=bz[1:-1], rib_col=p["hi"])
    elif vt == "flat":
        beams_ceiling(mb, rnd, hx, hz, h, ys, bz, p)
    return mb


def beams_ceiling(mb, rnd, hx, hz, h, ys, bz, p):
    """Деревянный потолок: доски и тяжёлые балки на каменных консолях."""
    plank_floor_ceiling(mb, rnd, hx, hz, h)
    for z in bz[1:-1]:
        cbox(mb, (0, h - 0.24, z), (2 * hx, 0.34, 0.32), 0.03, WD, WD_HI)
        for s in (-1, 1):
            cbox(mb, (s * (hx - 0.3), h - 0.5, z), (0.6, 0.22, 0.3), 0.03, WD_DK, WD)
            hull(mb, [V(s * hx, h - 0.6, z + dz) for dz in (-0.18, 0.18)] + [V(s * (hx - 0.5), h - 0.6, z + dz) for dz in (-0.18, 0.18)] +
                 [V(s * hx, h - 1.1, z + dz) for dz in (-0.16, 0.16)] + [V(s * (hx - 0.12), h - 1.1, z + dz) for dz in (-0.16, 0.16)],
                 lambda n: p["b"] if n.y < 0.5 else p["hi"])
    # продольные прогоны
    for x in (-hx * 0.5, 0.0, hx * 0.5):
        cbox(mb, (x, h - 0.08, 0), (0.18, 0.16, 2 * hz), 0.02, WD_DK, WD)


def plank_floor_ceiling(mb, rnd, hx, hz, h):
    m2 = MB()
    plank_floor(m2, rnd, -hx, hx, -hz, hz, kmul(WD, 0.7), w=0.3, y=0.0)
    m2.v = [V(p.x, h - p.y, p.z) for p in m2.v]
    m2.f = [(list(reversed(i)), list(reversed(c))) for i, c in m2.f]
    mb.add(m2)


# ====================================================================== общие предметы
def disc(mb, c, n, r, h, top, side, rot=None):
    """Монета / плоский диск: c — центр низа, n — нормаль (ось)."""
    n = Vector(n).normalized()
    U = n.cross(V(0, 0, 1) if abs(n.z) < 0.9 else V(1, 0, 0)).normalized()
    W2 = n.cross(U)
    k = 6
    ring0 = [Vector(c) + (U * math.cos(2 * math.pi * i / k + (rot or 0)) + W2 * math.sin(2 * math.pi * i / k + (rot or 0))) * r for i in range(k)]
    ring1 = [p + n * h for p in ring0]
    mb.poly(ring1, top, n)
    for i in range(k):
        j = (i + 1) % k
        mb.poly([ring0[i], ring0[j], ring1[j], ring1[i]], side, (ring0[i] + ring0[j]) / 2 - Vector(c))


def gem(mb, c, r, col, hi, h=1.6):
    c = Vector(c)
    pts = [c + V(r * math.cos(a), 0, r * math.sin(a)) for a in [2 * math.pi * i / 6 for i in range(6)]]
    top = c + V(0, r * h * 0.6, 0); bot = c - V(0, r * h, 0)
    for i in range(6):
        j = (i + 1) % 6
        mb.poly([pts[i], pts[j], top], hi, (pts[i] + pts[j]) / 2 + V(0, r, 0) - c)
        mb.poly([pts[j], pts[i], bot], col, (pts[i] + pts[j]) / 2 - V(0, r, 0) - c)


def sconce():
    """Настенный факел: кованая скоба и чаша с углями (пламя — частицы в игре). Начало — на стене, смотрит на +Z; огонь — (0, 0.34, 0.32)."""
    mb = MB()
    cbox(mb, (0, 0, 0.03), (0.16, 0.38, 0.06), 0.012, IRN, IRN_HI)
    for y in (-0.13, 0.13):
        ball(mb, V(0, y, 0.065), 0.022, IRN_HI, segs=6, rings=3)
    tube(mb, curve(V(0, -0.1, 0.05), V(0, -0.1, 0.3), V(0, 0.08, 0.32), 6), 0.022, 0.018, IRN, IRN, segs=6)
    lathe(mb, [(0.02, 0.06), (0.06, 0.1), (0.11, 0.2), (0.125, 0.27)], 8, IRN, c=(0, 0, 0.32), cap1=False)
    lathe(mb, [(0.115, 0.265), (0.1, 0.19), (0.05, 0.12)], 8, IRN_DK, c=(0, 0, 0.32), cap1=False, cap0=False)
    lathe(mb, [(0.105, 0.24), (0.06, 0.29), (0.0, 0.3)], 7, EMB, c=(0, 0, 0.32), cap0=True)
    for k in range(6):
        a = 2 * math.pi * k / 6
        p = V(0.125 * math.cos(a), 0.27, 0.32 + 0.125 * math.sin(a))
        tube(mb, [p, p + V(0.03 * math.cos(a), 0.09, 0.03 * math.sin(a))], 0.012, 0.004, IRN, IRN_HI, segs=4)
    return mb


def emblem_skull(mb, P, s, col, dark, nrm=V(0, 0, 1)):
    """Герб: рогатый череп (на ткани знамени). P(u, v) — точка на полотне."""
    n = 14
    head = [P(math.cos(2 * math.pi * i / n) * 0.3 * s, 0.1 * s + math.sin(2 * math.pi * i / n) * 0.27 * s) for i in range(n)]
    mb.poly(head, col, nrm)
    mb.poly([P(-0.17 * s, -0.12 * s), P(0.17 * s, -0.12 * s), P(0.13 * s, -0.34 * s), P(-0.13 * s, -0.34 * s)], col, nrm)
    for sx in (-1, 1):
        eye = [P(sx * 0.12 * s + math.cos(2 * math.pi * i / 8) * 0.075 * s, 0.06 * s + math.sin(2 * math.pi * i / 8) * 0.06 * s, 0.002) for i in range(8)]
        mb.poly(eye, dark, nrm)
        pts = [(sx * (0.22 + 0.1 * t + 0.22 * t * t) * s, (0.28 + 0.4 * t - 0.15 * t ** 3) * s) for t in [i / 6 for i in range(7)]]
        for i in range(6):
            w0 = 0.07 * (1 - i / 6) * s; w1 = 0.07 * (1 - (i + 1) / 6) * s
            (a0, b0), (a1, b1) = pts[i], pts[i + 1]
            mb.poly([P(a0 - w0 * sx * 0.3, b0 - w0), P(a1 - w1 * sx * 0.3, b1 - w1), P(a1 + w1 * sx * 0.3, b1 + w1), P(a0 + w0 * sx * 0.3, b0 + w0)], col, nrm)
    mb.poly([P(-0.04 * s, -0.04 * s, 0.002), P(0.04 * s, -0.04 * s, 0.002), P(0, 0.03 * s, 0.002)], dark, nrm)
    for i in range(4):
        x = -0.1 * s + i * 0.067 * s
        mb.poly([P(x, -0.17 * s, 0.002), P(x + 0.012 * s, -0.17 * s, 0.002), P(x + 0.012 * s, -0.3 * s, 0.002), P(x, -0.3 * s, 0.002)], dark, nrm)


def banner(w=1.1, hgt=2.8, col=CLOTH_R, hi=CLOTH_RH, dk=CLOTH_RD, trim=GOLD, seed=3, emblem=True):
    """Знамя на стене: перекладина, полотно с волной и рваным низом «ласточкин хвост», кайма, герб. Начало — середина перекладины на стене, лицом +Z."""
    rnd = random.Random(seed)
    mb = MB()
    tube(mb, [V(-w / 2 - 0.12, 0, 0.08), V(w / 2 + 0.12, 0, 0.08)], 0.03, 0.03, IRN, IRN, segs=6)
    for sx in (-1, 1):
        ball(mb, V(sx * (w / 2 + 0.15), 0, 0.08), 0.05, GOLD, segs=6, rings=4)
        tube(mb, [V(sx * w * 0.3, 0, 0.0), V(sx * w * 0.3, 0, 0.08)], 0.015, 0.015, IRN, IRN, segs=4)
    nx, ny = 6, 10
    zf = lambda u, v: 0.1 + 0.035 * math.sin(u * 7.0 + 1.3) * (0.3 + v) + 0.02 * v

    def P(u, v, lift=0.0):
        return V(u * w, -v * hgt, zf(u, v) + lift)

    def bottom(u):
        return 1.0 - 0.16 * (1 - abs(u) * 2) + rnd.uniform(-0.015, 0.015)
    bots = [bottom(-0.5 + i / nx) for i in range(nx + 1)]
    for i in range(nx):
        for j in range(ny):
            u0, u1 = -0.5 + i / nx, -0.5 + (i + 1) / nx
            v00, v01 = bots[i] * j / ny, bots[i] * (j + 1) / ny
            v10, v11 = bots[i + 1] * j / ny, bots[i + 1] * (j + 1) / ny
            shade = 0.82 + 0.3 * (0.5 + 0.5 * math.sin((u0 + u1) * 3.5 + 1.3))
            c = kmul(col, shade * (1.0 - 0.25 * (j / ny)))
            TH.pc(mb, [P(u0, v00), P(u1, v10), P(u1, v11), P(u0, v01)], [c] * 4, V(0, 0, 1))
    # кайма
    for u in (-0.5, 0.5):
        pts = [P(u, bots[0 if u < 0 else nx] * t / 10, 0.004) for t in range(11)]
        strip(mb, pts, V(0, 0, 1), 0.07, trim, lift=0.0)
    strip(mb, [P(-0.5, 0.04, 0.004), P(0.5, 0.04, 0.004)], V(0, 0, 1), 0.08, trim, lift=0.0)
    strip(mb, [P(-0.5 + i / nx, bots[i] - 0.03, 0.004) for i in range(nx + 1)], V(0, 0, 1), 0.06, trim, lift=0.0)
    if emblem:
        emblem_skull(mb, lambda u, v, d=0.0: P(u / w, 0.4 - v / hgt, 0.007 + d), w * 0.85, trim, dk)
    return mb


def chain(mb, a, b, n, col, r=0.035, t=0.008):
    """Цепь из n звеньев (облегчённая: звено — шестиугольная петля из трёхгранной трубки)."""
    a, b = Vector(a), Vector(b)
    d = (b - a)
    if d.length < 1e-6:
        return
    T = d.normalized()
    U = T.cross(V(0, 0, 1) if abs(T.z) < 0.9 else V(1, 0, 0)).normalized()
    W2 = T.cross(U).normalized()
    step = d.length / n
    for i in range(n):
        c = a + T * (step * (i + 0.5))
        side = U if i % 2 == 0 else W2
        pts = [c + T * (math.cos(2 * math.pi * k / 6) * step * 0.62) + side * (math.sin(2 * math.pi * k / 6) * r) for k in range(6)]
        tube(mb, pts, t, t, col, col, segs=3, closed=True)


def chain_hang(mb, top, length, ring=True, n=None):
    top = Vector(top)
    n = n or max(3, int(length / 0.09))
    chain(mb, top, top - V(0, length, 0), n, IRN, r=0.035, t=0.009)
    if ring:
        torus(mb, top - V(0, length + 0.09, 0), V(1, 0, 0), V(0, 1, 0), 0.09, 0.014, IRN_HI, n=12, segs=4)


def barrel(rnd=None, r=0.36, h=0.95, col=WD):
    mb = MB()
    prof = [(r * 0.84, 0.0), (r * 0.95, h * 0.18), (r, h * 0.5), (r * 0.95, h * 0.82), (r * 0.84, h)]
    segs = 12

    def colf(j):
        return col
    lathe(mb, prof, segs, col, cap0=True, cap1=False)
    lathe(mb, [(r * 0.8, h - 0.03), (r * 0.8, h - 0.03)], segs, WD_DK)
    mb.poly([V(r * 0.8 * math.sin(2 * math.pi * i / segs), h - 0.04, r * 0.8 * math.cos(2 * math.pi * i / segs)) for i in range(segs)], kmul(col, 0.85), UP)
    for y in (0.12, 0.38, 0.62, 0.88):
        rr = r * (0.87 + 0.13 * math.sin(math.pi * y)) + 0.012
        lathe(mb, [(rr, h * y - 0.03), (rr, h * y + 0.03)], segs, IRN, c=(0, 0, 0), cap0=False, cap1=False)
    return mb


def crate(s=0.7, col=WD, seed=1):
    rnd = random.Random(seed)
    mb = MB()
    cbox(mb, (0, s / 2, 0), (s - 0.04, s - 0.04, s - 0.04), 0.01, kmul(col, 0.8))
    # рамка: рёбра
    e = 0.07
    for x in (-1, 1):
        for z in (-1, 1):
            cbox(mb, (x * (s / 2 - e / 2), s / 2, z * (s / 2 - e / 2)), (e, s, e), 0.012, kmul(col, rnd.uniform(0.85, 1.05)), WD_HI)
    for y in (e / 2, s - e / 2):
        for x in (-1, 1):
            cbox(mb, (x * (s / 2 - e / 2), y, 0), (e, e, s - 2 * e), 0.012, col, WD_HI)
        for z in (-1, 1):
            cbox(mb, (0, y, z * (s / 2 - e / 2)), (s - 2 * e, e, e), 0.012, col, WD_HI)
    # доски граней
    for face in range(4):
        rotf = [lambda p: p, lambda p: V(-p.x, p.y, -p.z), lambda p: V(p.z, p.y, -p.x), lambda p: V(-p.z, p.y, p.x)][face]
        for k in range(3):
            y = e + (s - 2 * e) * (k + 0.5) / 3
            cbox(mb, rotf(V(0, y, s / 2 - 0.02)), ((s - 2 * e), (s - 2 * e) / 3 - 0.012, 0.03), 0.008, kmul(col, rnd.uniform(0.8, 1.1)), WD_HI, rot=rotf)
    top = [V(-(s / 2 - e), s - 0.02, -(s / 2 - e)), V(s / 2 - e, s - 0.02, -(s / 2 - e)), V(s / 2 - e, s - 0.02, s / 2 - e), V(-(s / 2 - e), s - 0.02, s / 2 - e)]
    mb.poly(top, kmul(col, 0.9), UP)
    return mb


def gold_bars(n_rows=3):
    mb = MB()
    L, Wd, Hh = 0.26, 0.1, 0.06
    for r in range(n_rows):
        cnt = n_rows - r + 1
        for i in range(cnt):
            x = (i - (cnt - 1) / 2) * (Wd + 0.02)
            y = r * Hh
            rot = (lambda p: V(p.z, p.y, p.x)) if r % 2 else None
            pts = [V(sx * Wd / 2, 0, sz * L / 2) for sx in (-1, 1) for sz in (-1, 1)] + [V(sx * Wd / 2 * 0.7, Hh, sz * L / 2 * 0.85) for sx in (-1, 1) for sz in (-1, 1)]
            if rot:
                pts = [rot(p) for p in pts]
            base = V(x, y, 0) if not rot else V(0, y, x)
            hull(mb, [p + base for p in pts], lambda n: GOLD_HI if n.y > 0.8 else (GOLD if n.y > -0.5 else GOLD_DK))
    return mb


def sack(seed=1, coins=True):
    rnd = random.Random(seed)
    mb = MB()
    col, hi = C(0x8a6a44, m=M_CLOTH), C(0xb0905e, m=M_CLOTH)
    prof = [(0.0, 0.0), (0.2, 0.01), (0.27, 0.12), (0.28, 0.25), (0.22, 0.38), (0.1, 0.46), (0.075, 0.5), (0.09, 0.56), (0.12, 0.62), (0.0, 0.63)]
    segs = 10
    for j in range(len(prof) - 1):
        (r0, y0), (r1, y1) = prof[j], prof[j + 1]
        for i in range(segs):
            a0 = 2 * math.pi * i / segs; a1 = 2 * math.pi * (i + 1) / segs
            k0 = 1 + 0.08 * math.sin(a0 * 3 + seed); k1 = 1 + 0.08 * math.sin(a1 * 3 + seed)
            pts = [V(r0 * k0 * math.sin(a0), y0, r0 * k0 * math.cos(a0)), V(r0 * k1 * math.sin(a1), y0, r0 * k1 * math.cos(a1)),
                   V(r1 * k1 * math.sin(a1), y1, r1 * k1 * math.cos(a1)), V(r1 * k0 * math.sin(a0), y1, r1 * k0 * math.cos(a0))]
            c = hi if (i % 2 == 0 and 2 < j < 6) else col
            mb.poly(pts, kmul(c, 0.9 + 0.1 * (y1 / 0.63)), V(math.sin((a0 + a1) / 2), 0, math.cos((a0 + a1) / 2)) * (y1 - y0) + V(0, r0 - r1 + 0.001, 0))
    torus(mb, V(0, 0.5, 0), V(1, 0, 0), V(0, 0, 1), 0.085, 0.018, C(0x4a3424, m=M_LEATHER), n=10, segs=4)
    if coins:
        for i in range(5):
            a = rnd.uniform(0, 6.28)
            disc(mb, V(math.sin(a) * rnd.uniform(0.25, 0.42), 0.0, math.cos(a) * rnd.uniform(0.25, 0.42)), V(rnd.uniform(-0.2, 0.2), 1, rnd.uniform(-0.2, 0.2)), 0.035, 0.008, GOLD_HI, GOLD_DK)
    return mb


def coin_heap(mb, rnd, c, R0, H0, n, base=GOLD, seg=14, rings=6, gems=0, flat=False):
    """Куча монет: холм (y = H·(1 − (r/R)^1.7) с волной) и монеты по поверхности, кое-где самоцветы."""
    c = Vector(c)
    wob = [rnd.uniform(0.85, 1.12) for _ in range(seg)]

    def Rr(a):
        f = a / (2 * math.pi) * seg
        i = int(f) % seg; t = f - int(f)
        return R0 * (wob[i] * (1 - t) + wob[(i + 1) % seg] * t)

    def hgt(r, a):
        q = min(1.0, r / Rr(a))
        return H0 * (1 - q ** 1.7) * (1 + 0.06 * math.sin(a * 5 + r * 7))

    def pt(i, j):
        a = 2 * math.pi * i / seg
        r = Rr(a) * (1 - j / rings)
        return c + V(r * math.sin(a), hgt(r, a) if j < rings else H0, r * math.cos(a))
    for j in range(rings):
        for i in range(seg):
            q = [pt(i, j), pt(i + 1, j), pt(i + 1, j + 1), pt(i, j + 1)]
            k = rnd.uniform(0.85, 1.08) * (0.9 + 0.2 * j / rings)
            mb.poly(q, kmul(base, k), (sum(q, Vector()) / 4 - c) + V(0, 0.3 * R0, 0))
    for _ in range(n):
        a = rnd.uniform(0, 2 * math.pi)
        r = Rr(a) * math.sqrt(rnd.uniform(0.0, 0.96))
        y = hgt(r, a)
        e = 0.02
        dy_r = (hgt(r + e, a) - hgt(max(0.0, r - e), a)) / (2 * e)
        nrm = V(-dy_r * math.sin(a), 1, -dy_r * math.cos(a)).normalized()
        nrm = (nrm + V(rnd.uniform(-0.35, 0.35), 0, rnd.uniform(-0.35, 0.35))).normalized()
        disc(mb, c + V(r * math.sin(a), y - 0.004, r * math.cos(a)), nrm, rnd.uniform(0.03, 0.042), 0.008,
             GOLD_HI if rnd.random() < 0.55 else kmul(GOLD, 1.1), GOLD_DK, rot=rnd.uniform(0, 1))
    GEMS = [(C(0xd0204a, m=M_GEM), C(0xff7090, m=M_GEM)), (C(0x2050e0, m=M_GEM), C(0x80b0ff, m=M_GEM)), (C(0x20a050, m=M_GEM), C(0x80f0a0, m=M_GEM)),
            (C(0x8030c0, m=M_GEM), C(0xd090ff, m=M_GEM))]
    for _ in range(gems):
        a = rnd.uniform(0, 2 * math.pi)
        r = Rr(a) * rnd.uniform(0.1, 0.8)
        gc, gh = rnd.choice(GEMS)
        gem(mb, c + V(r * math.sin(a), hgt(r, a) + 0.02, r * math.cos(a)), rnd.uniform(0.035, 0.06), gc, gh)


def gold_pile(seed, R0, H0, n, gems=3):
    rnd = random.Random(seed)
    mb = MB()
    coin_heap(mb, rnd, V(0, 0, 0), R0, H0, n, gems=gems)
    return mb


def chest_body(w=1.0, d=0.62, h=0.56, fill=None, demon=False, seed=1):
    """Сундук: доски, железные уголки и полосы, замок; fill='gold' — монеты горкой над краем. Начало — центр дна."""
    rnd = random.Random(seed)
    mb = MB()
    t = 0.05
    # стенки досками
    for face in range(4):
        rotf = [lambda p: p, lambda p: V(-p.x, p.y, -p.z), lambda p: V(p.z, p.y, -p.x), lambda p: V(-p.z, p.y, p.x)][face]
        L = w if face < 2 else d
        D = d if face < 2 else w
        nb = 3
        for k in range(nb):
            y = h * (k + 0.5) / nb
            cbox(mb, rotf(V(0, y, D / 2 - t / 2)), (L, h / nb - 0.012, t), 0.01, kmul(WD, rnd.uniform(0.82, 1.08)), WD_HI, rot=rotf)
    cbox(mb, (0, 0.03, 0), (w - 0.04, 0.06, d - 0.04), 0.01, WD_DK)
    # железо: уголки, полосы
    for sx in (-1, 1):
        for sz in (-1, 1):
            cbox(mb, (sx * (w / 2 - 0.02), h / 2, sz * (d / 2 - 0.02)), (0.07, h + 0.02, 0.07), 0.012, IRN, IRN_HI)
    for x in (-w * 0.3, w * 0.3):
        cbox(mb, (x, h / 2, d / 2 + 0.004), (0.07, h, 0.016), 0.005, IRN, IRN_HI)
        cbox(mb, (x, h / 2, -d / 2 - 0.004), (0.07, h, 0.016), 0.005, IRN, IRN_HI)
    for y in (0.07, h - 0.05):
        cbox(mb, (0, y, d / 2 + 0.006), (w, 0.05, 0.016), 0.005, IRN, IRN_HI)
    for x in (-w * 0.3, w * 0.3):
        for y in (0.15, h * 0.5, h - 0.15):
            ball(mb, V(x, y, d / 2 + 0.016), 0.014, IRN_HI, segs=5, rings=3)
    if demon:
        # кованая морда демона спереди
        c0 = V(0, h * 0.52, d / 2 + 0.03)
        hull(mb, [c0 + V(sx * 0.13, sy * 0.12, 0.0) for sx in (-1, 1) for sy in (-1, 1)] + [c0 + V(sx * 0.08, sy * 0.1, 0.05) for sx in (-1, 1) for sy in (-1, 1)] +
             [c0 + V(0, -0.17, 0.02)], lambda n: IRN_HI if n.y > 0.4 else IRN)
        for sx in (-1, 1):
            mb.poly([c0 + V(sx * 0.03, 0.04, 0.052), c0 + V(sx * 0.09, 0.06, 0.047), c0 + V(sx * 0.07, 0.01, 0.05)], G(0xff4a2a), V(0, 0, 1))
            TH.horn(mb, [c0 + V(sx * 0.11, 0.08, 0.02), c0 + V(sx * 0.2, 0.15, 0.04), c0 + V(sx * 0.22, 0.25, 0.06)], 0.03, 0.008, IRN, IRN_HI, segs=6)
        for i in range(5):
            x = -0.06 + i * 0.03
            mb.poly([c0 + V(x - 0.01, -0.06, 0.05), c0 + V(x + 0.01, -0.06, 0.05), c0 + V(x, -0.1, 0.05)], C(0xe8dcc0, m=M_BONE), V(0, 0, 1))
    else:
        cbox(mb, (0, h - 0.13, d / 2 + 0.02), (0.13, 0.16, 0.03), 0.01, IRN, IRN_HI)
        mb.poly([V(-0.015, h - 0.1, d / 2 + 0.036), V(0.015, h - 0.1, d / 2 + 0.036), V(0.01, h - 0.17, d / 2 + 0.036), V(-0.01, h - 0.17, d / 2 + 0.036)], IRN_DK, V(0, 0, 1))
    if fill == 'gold':
        mb.poly([V(-w / 2 + t, h - 0.04, -d / 2 + t), V(w / 2 - t, h - 0.04, -d / 2 + t), V(w / 2 - t, h - 0.04, d / 2 - t), V(-w / 2 + t, h - 0.04, d / 2 - t)], GOLD, UP)
        coin_heap(mb, rnd, V(0, h - 0.05, 0), min(w, d) * 0.5, 0.16, int(w * 40), gems=3)
    else:
        mb.poly([V(-w / 2 + t, 0.07, -d / 2 + t), V(w / 2 - t, 0.07, -d / 2 + t), V(w / 2 - t, 0.07, d / 2 - t), V(-w / 2 + t, 0.07, d / 2 - t)], WD_DK, UP)
    return mb


def chest_lid(w=1.0, d=0.62, r=0.2, ang=0.0):
    """Крышка-полуцилиндр. Начало — ось петель (задний верхний край сундука), крышка лежит к +Z; ang — откинута назад (рад)."""
    mb = MB()
    n = 8
    t = 0.045
    pts = [(d / 2 - (d / 2) * math.cos(math.pi * i / n), r * math.sin(math.pi * i / n)) for i in range(n + 1)]   # (z, y)
    for i in range(n):
        (z0, y0), (z1, y1) = pts[i], pts[i + 1]
        nz, ny = (z0 + z1) / 2 - d / 2, (y0 + y1) / 2
        mb.poly([V(-w / 2, y0, z0), V(w / 2, y0, z0), V(w / 2, y1, z1), V(-w / 2, y1, z1)], kmul(WD, 0.9 + 0.1 * (i % 2)), V(0, ny, nz))
        mb.poly([V(-w / 2 + t, y0 * 0.75, z0 * 0.92 + 0.02), V(w / 2 - t, y0 * 0.75, z0 * 0.92 + 0.02), V(w / 2 - t, y1 * 0.75, z1 * 0.92 + 0.02), V(-w / 2 + t, y1 * 0.75, z1 * 0.92 + 0.02)], WD_DK, V(0, -ny, -nz))
    for sx in (-1, 1):
        mb.poly([V(sx * w / 2, y, z) for z, y in pts], WD_DK, V(sx, 0, 0))
    for x in (-w / 2 + 0.03, -w * 0.3, w * 0.3, w / 2 - 0.03):
        prof = [(0.0, -0.035), (0.016, -0.035), (0.016, 0.035), (0.0, 0.035)]
        fr = []
        for i in range(n + 1):
            z, y = pts[i]
            nn = V(0, y, z - d / 2).normalized()
            fr.append((V(x, y, z), nn, V(1, 0, 0)))
        sweep(mb, prof, fr, IRN, cap0=True, cap1=True)
    cbox(mb, (0, r * 0.5, d + 0.01), (0.12, 0.14, 0.03), 0.01, IRN, IRN_HI)
    if ang:
        ca, sa = math.cos(ang), math.sin(ang)
        mb.xform(lambda p: V(p.x, p.y * ca + p.z * sa, -p.y * sa + p.z * ca))
    return mb


def pedestal_rune(h=1.05, w=0.5, glowc=G(0xb060ff), seed=1):
    """Каменный постамент с карнизом и светящимися рунами на гранях."""
    rnd = random.Random(seed)
    mb = MB()
    s0, s1, s2 = C(0x55505e, m=M_STONE), C(0x77708a, m=M_STONE), C(0x3a3542, m=M_STONE)
    cbox(mb, (0, 0.09, 0), (w + 0.18, 0.18, w + 0.18), 0.03, s2, s0)
    cbox(mb, (0, 0.21, 0), (w + 0.08, 0.08, w + 0.08), 0.02, s0, s1)
    cbox(mb, (0, h / 2, 0), (w, h - 0.3, w), 0.025, s0, s1)
    cbox(mb, (0, h - 0.09, 0), (w + 0.14, 0.1, w + 0.14), 0.025, s1, kmul(s1, 1.2))
    cbox(mb, (0, h - 0.02, 0), (w + 0.06, 0.05, w + 0.06), 0.015, s0, s1)
    for face in range(4):
        rotf = [lambda p: p, lambda p: V(-p.x, p.y, -p.z), lambda p: V(p.z, p.y, -p.x), lambda p: V(-p.z, p.y, p.x)][face]
        y0, y1 = 0.36, h - 0.24
        fr = lambda a, b: rotf(V(a, b, w / 2 + 0.004))
        mb.poly([fr(-w * 0.32, y0), fr(w * 0.32, y0), fr(w * 0.32, y1), fr(-w * 0.32, y1)], s2, rotf(V(0, 0, 1)))
        g = TH.GLYPHS[rnd.randrange(len(TH.GLYPHS))] if hasattr(TH, "GLYPHS") else GLYPHS[rnd.randrange(len(GLYPHS))]
        gs = (y1 - y0) * 0.6
        glyph(mb, g, lambda q: fr(-gs * 0.25 + q[0] * gs, y0 + (y1 - y0) * 0.2 + q[1] * gs) + rotf(V(0, 0, 0.003)), 0.03, glowc, rotf(V(0, 0, 1)))
    return mb


def crystal(h=0.5, r=0.12, c0=G(0x4030a0), c1=G(0xc090ff)):
    """Парящий кристалл: вытянутый октаэдр со светящимися гранями (градиент)."""
    mb = MB()
    n = 6
    mid = [V(r * math.cos(2 * math.pi * i / n), 0, r * math.sin(2 * math.pi * i / n)) for i in range(n)]
    top, bot = V(0, h * 0.62, 0), V(0, -h * 0.38, 0)
    for i in range(n):
        j = (i + 1) % n
        k = 0.75 + 0.4 * ((i % 3) / 2)
        TH.pc(mb, [mid[i], mid[j], top], [kmul(c0, k), kmul(c0, k), c1], (mid[i] + mid[j]) / 2 + V(0, 0.1, 0))
        TH.pc(mb, [mid[j], mid[i], bot], [kmul(c0, k * 0.8), kmul(c0, k * 0.8), kmul(c0, 0.5)], (mid[i] + mid[j]) / 2 - V(0, 0.1, 0))
    return mb


def sword_glow():
    """Меч остриём вниз над постаментом: клинок светится голубым, гарда и рукоять — сталь и золото. Начало — острие."""
    mb = MB()
    L = 0.85
    bc, bh = G(0x4a7aff), G(0xd0e4ff)
    for sx in (-1, 1):
        TH.pc(mb, [V(0, 0, 0), V(sx * 0.045, 0.12, 0), V(sx * 0.045, L, 0), V(0, L, 0.012)], [bh, bc, bc, bh], V(0, 0, 1))
        TH.pc(mb, [V(0, 0, 0), V(0, L, -0.012), V(sx * 0.045, L, 0), V(sx * 0.045, 0.12, 0)], [bh, bh, bc, bc], V(0, 0, -1))
    cbox(mb, (0, L + 0.03, 0), (0.3, 0.05, 0.06), 0.015, GOLD, GOLD_HI)
    for sx in (-1, 1):
        TH.horn(mb, [V(sx * 0.15, L + 0.03, 0), V(sx * 0.22, L + 0.09, 0), V(sx * 0.24, L + 0.16, 0)], 0.022, 0.006, GOLD, GOLD_HI, segs=5)
    tube(mb, [V(0, L + 0.05, 0), V(0, L + 0.25, 0)], 0.022, 0.022, C(0x3a1e2a, m=M_LEATHER), C(0x3a1e2a, m=M_LEATHER), segs=6, bands=True)
    ball(mb, V(0, L + 0.28, 0), 0.04, GOLD, segs=6, rings=4)
    mb.poly([V(-0.012, L + 0.06, 0.031), V(0.012, L + 0.06, 0.031), V(0.0, L + 0.0, 0.031)], G(0x80c0ff), V(0, 0, 1))
    return mb


def book_glow(glowc=G(0xb060ff)):
    """Закрытый фолиант с золотыми уголками и светящейся руной на обложке. Начало — центр низа."""
    mb = MB()
    w, d, h = 0.38, 0.28, 0.08
    cv = C(0x5a1a28, m=M_LEATHER)
    cbox(mb, (0, h / 2, 0), (w, h, d), 0.012, cv, kmul(cv, 1.3))
    cbox(mb, (0.012, h / 2, 0), (w - 0.02, h - 0.02, d - 0.03), 0.004, C(0xe8dcbc, m=M_PAPER))
    for sx in (-1, 1):
        for sz in (-1, 1):
            hull(mb, [V(sx * w / 2, y, sz * d / 2) for y in (0, h)] + [V(sx * (w / 2 - 0.05), y, sz * d / 2) for y in (0, h)] + [V(sx * w / 2, y, sz * (d / 2 - 0.05)) for y in (0, h)],
                 lambda n: GOLD_HI if n.y > 0.5 else GOLD)
    glyph(mb, GLYPHS[6], lambda q: V(-0.06 + q[0] * 0.24, h + 0.003, 0.08 - q[1] * 0.16), 0.02, glowc, UP)
    lathe(mb, [(0.06, h + 0.001), (0.065, h + 0.004)], 10, GOLD)
    return mb


def fire_bowl(glowc=EMB, stone=True):
    """Чаша-жаровня на низкой ножке с углями (пламя — частицы). Огонь — (0, 0.85, 0)."""
    mb = MB()
    s0 = C(0x4a4452, m=M_STONE) if stone else IRN
    s1 = C(0x6a6478, m=M_STONE) if stone else IRN_HI
    lathe(mb, [(0.3, 0.0), (0.3, 0.08), (0.14, 0.14), (0.1, 0.45), (0.16, 0.52), (0.4, 0.66), (0.46, 0.8), (0.44, 0.82)], 10, s0, cap1=False,
          colf=lambda j: s1 if j in (4, 5) else s0)
    lathe(mb, [(0.42, 0.8), (0.34, 0.7), (0.18, 0.6)], 10, kmul(s0, 0.6), cap0=False, cap1=True)
    lathe(mb, [(0.38, 0.74), (0.22, 0.8), (0.0, 0.83)], 9, glowc)
    for k in range(10):
        a = 2 * math.pi * (k + 0.5) / 10
        cbox(mb, (0.44 * math.sin(a), 0.7, 0.44 * math.cos(a)), (0.05, 0.1, 0.05), 0.01, s1, rot=lambda p, a=a: V(p.x * math.cos(a) + p.z * math.sin(a), p.y, -p.x * math.sin(a) + p.z * math.cos(a)))
    return mb


def fire_basket():
    """Огненная корзина на треноге (зал совета): кованые прутья, угли. Огонь — (0, 1.25, 0)."""
    mb = MB()
    for k in range(3):
        a = 2 * math.pi * k / 3
        tube(mb, curve(V(0.42 * math.sin(a), 0.0, 0.42 * math.cos(a)), V(0.3 * math.sin(a), 0.55, 0.3 * math.cos(a)), V(0.22 * math.sin(a), 0.95, 0.22 * math.cos(a)), 5), 0.025, 0.02, IRN, IRN)
        ball(mb, V(0.42 * math.sin(a), 0.02, 0.42 * math.cos(a)), 0.04, IRN_HI, segs=6, rings=3)
    torus(mb, V(0, 0.95, 0), V(1, 0, 0), V(0, 0, 1), 0.22, 0.02, IRN, n=12, segs=4)
    torus(mb, V(0, 1.3, 0), V(1, 0, 0), V(0, 0, 1), 0.36, 0.02, IRN, n=14, segs=4)
    for k in range(12):
        a = 2 * math.pi * k / 12
        tube(mb, curve(V(0.22 * math.sin(a), 0.95, 0.22 * math.cos(a)), V(0.32 * math.sin(a), 1.05, 0.32 * math.cos(a)), V(0.38 * math.sin(a), 1.38, 0.38 * math.cos(a)), 4), 0.013, 0.01, IRN, IRN_HI, segs=4)
    lathe(mb, [(0.2, 0.98), (0.3, 1.12), (0.16, 1.22), (0.0, 1.25)], 8, EMB)
    return mb


def desk():
    """Конторка казначея: столешница, тумбы с ящиками. Начало — центр низа, лицом +Z; столешница на 0.9."""
    mb = MB()
    w, d = 2.0, 0.9
    cbox(mb, (0, 0.87, 0), (w, 0.06, d), 0.015, WD_HI, kmul(WD_HI, 1.15))
    for sx in (-1, 1):
        cbox(mb, (sx * (w / 2 - 0.3), 0.42, 0), (0.56, 0.84, d - 0.08), 0.02, WD, WD_HI)
        for k in range(3):
            y = 0.16 + k * 0.25
            cbox(mb, (sx * (w / 2 - 0.3), y + 0.1, d / 2 - 0.035), (0.48, 0.2, 0.03), 0.01, kmul(WD, 1.1), WD_HI)
            cbox(mb, (sx * (w / 2 - 0.3), y + 0.1, d / 2 - 0.01), (0.1, 0.025, 0.025), 0.006, GOLD, GOLD_HI)
    cbox(mb, (0, 0.75, -d / 2 + 0.05), (w - 1.1, 0.2, 0.04), 0.01, WD_DK)
    return mb


def cushion():
    mb = MB()
    TH.soft_box(mb, V(0, 0.09, 0), (0.6, 0.18, 0.6), 0.07, lambda n: CLOTH_RH if n.y > 0.6 else CLOTH_R)
    for sx in (-1, 1):
        for sz in (-1, 1):
            TH.tuft(mb, V(sx * 0.28, 0.12, sz * 0.28), V(sx, -0.6, sz).normalized(), 0.1, 0.03, GOLD, GOLD_HI)
    return mb


def frame(w=1.5, h=1.85):
    """Золочёная рама портрета (холст — в игре). Начало — центр, лицом +Z."""
    mb = MB()
    b = 0.12
    for (x, y, sx, sy) in ((0, h / 2 + b / 2, w + 2 * b, b), (0, -h / 2 - b / 2, w + 2 * b, b), (-w / 2 - b / 2, 0, b, h), (w / 2 + b / 2, 0, b, h)):
        cbox(mb, (x, y, 0.03), (sx, sy, 0.06), 0.025, GOLD, GOLD_HI)
    for sx in (-1, 1):
        for sy in (-1, 1):
            ball(mb, V(sx * (w / 2 + b / 2), sy * (h / 2 + b / 2), 0.07), 0.05, GOLD_HI, segs=6, rings=4)
    hull(mb, [V(x, h / 2 + b, z) for x in (-0.18, 0.18) for z in (0.0, 0.08)] + [V(0, h / 2 + b + 0.22, z) for z in (0.0, 0.08)], lambda n: GOLD_HI if n.y > 0.3 else GOLD)
    return mb


# ====================================================================== казна
GOLD_ROOM = dict(id="gold", hx=7.0, hz=6.0, h=7.0, ys=4.3, bx=[-7.0, -2.333, 2.333, 7.0], bz=[-6.0, 0.0, 6.0], pal=pal(0x5c5560), seed=21,
                 floor_col=C(0x5e5856, m=M_STONE), reveal=0.6, boss=G(0xffc040),
                 windows=[('N', -4.667, 1.25, 0.0, 2.5, 3.65, 'door2'), ('N', 0.0, 1.25, 0.0, 2.5, 3.65, 'gate'), ('N', 4.667, 1.25, 0.0, 2.5, 3.65, 'gate')])


def build_gold_shell():
    R = GOLD_ROOM
    mb = room_shell(R)
    # цепи под сводом: висят с замковых камней и провисают между ними
    for x in (-4.667, 0.0, 4.667):
        for z in (-3.0, 3.0):
            chain_hang(mb, V(x, R["h"] - 0.24, z), 1.1 + 0.6 * ((x + z) % 2 == 0), ring=True)
    for z in (-3.0, 3.0):
        pts = [V(-4.667 + 9.333 * t / 12, R["h"] - 0.5 - 1.1 * math.sin(math.pi * t / 12), z) for t in range(13)]
        for i in range(12):
            chain(mb, pts[i], pts[i + 1], 3, IRN, r=0.035, t=0.009)
    return mb


def build_mimic_body():
    mb = chest_body(1.0, 0.65, 0.6, fill=None, seed=7)
    # зубы по переднему краю, язык и щёлочки глаз
    for i in range(9):
        x = -0.4 + i * 0.1
        mb.poly([V(x - 0.03, 0.58, 0.29), V(x + 0.03, 0.58, 0.29), V(x, 0.48, 0.29)], C(0xf2ead6, m=M_BONE), V(0, 0, 1))
        mb.poly([V(x - 0.03, 0.58, 0.29), V(x, 0.48, 0.29), V(x + 0.03, 0.58, 0.29)], C(0xf2ead6, m=M_BONE), V(0, 0, -1))
    TH.soft_box(mb, V(0, 0.52, 0.02), (0.36, 0.08, 0.46), 0.035, lambda n: C(0xd04060, m=M_LEATHER) if n.y > 0.5 else C(0x902040, m=M_LEATHER))
    for sx in (-1, 1):
        mb.poly([V(sx * 0.12, 0.34, 0.336), V(sx * 0.3, 0.38, 0.336), V(sx * 0.27, 0.31, 0.336)], G(0xffd040), V(0, 0, 1))
    return mb


def build_mimic_lid():
    mb = chest_lid(1.0, 0.65, 0.2)
    for i in range(9):
        x = -0.4 + i * 0.1
        mb.poly([V(x - 0.03, 0.0, 0.6), V(x + 0.03, 0.0, 0.6), V(x, -0.09, 0.6)], C(0xf2ead6, m=M_BONE), V(0, 0, 1))
        mb.poly([V(x - 0.03, 0.0, 0.6), V(x, -0.09, 0.6), V(x + 0.03, 0.0, 0.6)], C(0xf2ead6, m=M_BONE), V(0, 0, -1))
    return mb


# ====================================================================== кузница: лавовая пещера
FORGE = dict(id="forge", hx=7.0, hz=6.0, h=7.5)
BAS, BAS_HI, BAS_LT, BAS_DK = C(0x3e3438, m=M_STONE), C(0x5e4c4c, m=M_STONE), C(0x7a625a, m=M_STONE), C(0x1e1818, m=M_STONE)
LAVA = (1.0, 0.24, 0.03, 0.01)                 # альфа 0.01 — лава (текучая корка в WorldMat)
LAVA_HI = (1.0, 0.55, 0.12, 0.01)
LAVA_EMB = (0.6, 0.12, 0.02, 0.09)             # кромка у лавы: частичное свечение
RIVER_X = -4.3                                 # берег лавовой реки (река — x < RIVER_X)


def rock_wall(mb, rnd, a0, a1, P, y0, y1, lean=0.6, rows=None, size=(0.9, 1.6), depth=0.9, col=BAS, hi=BAS_HI):
    """Стена пещеры из глыб: ряды колотых камней, к верху наклоняются внутрь (lean — сдвиг на высоте y1).
    P(a, y, d) — точка у стены (d — в пещеру)."""
    y = y0
    while y < y1 - 1e-6:
        hh = rnd.uniform(size[0], size[1])
        yt = min(y1, y + hh)
        a = a0 - rnd.uniform(0.0, 0.8)
        while a < a1:
            w = rnd.uniform(size[0], size[1] * 1.3)
            am = a + w / 2
            ym = (y + yt) / 2
            d = lean * (ym - y0) / max(y1 - y0, 1e-6) + rnd.uniform(-0.12, 0.12)
            c = P(am, ym, d - depth * 0.35)
            s = (w * 1.08, (yt - y) * 1.1, depth)
            k = rnd.uniform(0.75, 1.15)
            TH.rock(mb, rnd, V(0, 0, 0), s, 0.12, kmul(col, k), kmul(hi, k), jit=0.07, lt=kmul(BAS_LT, k))
            # повернуть последний камень по стене: перенос вершин (последние 24 точки hull)
            a += w * rnd.uniform(0.85, 0.98)
            _place_last(mb, c, P)
        y = yt


_mark = [0]


def _place_last(mb, c, P):
    """Сдвиг вершин, добавленных после прошлой метки, в точку c с поворотом по стене (оси P)."""
    t = (P(1.0, 0.0, 0.0) - P(0.0, 0.0, 0.0)).normalized()
    o = (P(0.0, 0.0, 1.0) - P(0.0, 0.0, 0.0)).normalized()
    for i in range(_mark[0], len(mb.v)):
        p = mb.v[i]
        mb.v[i] = c + t * p.x + V(0, p.y, 0) + o * p.z
    _mark[0] = len(mb.v)


def build_forge_cave():
    """Стены пещеры (кроме стены с дверью), свод, цепи, сталактиты."""
    rnd = random.Random(31)
    R = FORGE
    hx, hz, h = R["hx"], R["hz"], R["h"]
    mb = MB(ao=lambda p: 0.55 + 0.45 * smooth(0.0, 3.0, p.y))
    _mark[0] = 0
    sides = [
        (lambda a, y, d: V(a, y, -hz - 0.3 + d), -hx - 1.0, hx + 1.0),           # N
        (lambda a, y, d: V(-hx - 0.3 + d, y, -a), -hz - 0.5, hz + 0.5),         # W
        (lambda a, y, d: V(hx + 0.3 - d, y, a), -hz - 0.5, hz + 0.5),           # E
    ]
    for P, a0, a1 in sides:
        rock_wall(mb, rnd, a0, a1, P, -0.6, h - 0.6, lean=1.1)
    _mark[0] = len(mb.v)
    # над дверной стеной — тоже глыбы (выше кладки)
    rock_wall(mb, rnd, -hx - 0.5, hx + 0.5, lambda a, y, d: V(-a, y, hz + 0.3 - d), 4.4, h - 0.6, lean=0.8)
    # свод пещеры
    nx, nz = 14, 12
    seed = [[rnd.uniform(-0.35, 0.35) for _ in range(nz + 1)] for _ in range(nx + 1)]

    def Pc(i, j):
        x = -hx - 1.2 + (2 * hx + 2.4) * i / nx
        z = -hz - 1.2 + (2 * hz + 2.4) * j / nz
        e = max(abs(x) / (hx + 1.2), abs(z) / (hz + 1.2))
        return V(x, h - 0.1 - 1.9 * e ** 2.4 + seed[i][j], z)
    for i in range(nx):
        for j in range(nz):
            q = [Pc(i, j), Pc(i + 1, j), Pc(i + 1, j + 1), Pc(i, j + 1)]
            mb.poly(q, kmul(BAS, rnd.uniform(0.7, 1.0)), V(0, -1, 0))
    for _ in range(14):
        x = rnd.uniform(-hx + 0.8, hx - 0.8); z = rnd.uniform(-hz + 0.8, hz - 0.8)
        if x < RIVER_X + 0.5 and rnd.random() < 0.5:
            continue
        e = max(abs(x) / (hx + 1.2), abs(z) / (hz + 1.2))
        y = h - 0.1 - 1.9 * e ** 2.4
        L = rnd.uniform(0.35, 1.0)
        TH.horn(mb, [V(x, y + 0.1, z), V(x + rnd.uniform(-0.05, 0.05), y - L * 0.5, z), V(x, y - L, z)], rnd.uniform(0.12, 0.22), 0.02, BAS, BAS_HI, segs=6)
    # цепи: провисают под сводом, с крюками
    for (a, b) in ((V(-5.5, 6.2, -4.5), V(3.0, 6.6, -5.0)), (V(-2.0, 6.7, 2.0), V(5.8, 6.1, -2.0)), (V(-5.0, 6.0, 3.5), V(-1.0, 6.8, -1.5))):
        pts = [a.lerp(b, t / 10) - V(0, 1.3 * math.sin(math.pi * t / 10), 0) for t in range(11)]
        for i in range(10):
            chain(mb, pts[i], pts[i + 1], 3, IRN, r=0.04, t=0.011)
    for x, z, L in ((-1.5, -2.5, 2.2), (1.2, 1.0, 1.6), (3.5, -3.0, 2.6)):
        e = max(abs(x) / (hx + 1.2), abs(z) / (hz + 1.2))
        top = V(x, h - 0.1 - 1.9 * e ** 2.4, z)
        chain(mb, top, top - V(0, L, 0), int(L / 0.1), IRN, r=0.035, t=0.01)
        tube(mb, curve(top - V(0, L, 0), top - V(0, L + 0.25, 0), top - V(-0.12, L + 0.2, 0), 5), 0.018, 0.01, IRN_HI, IRN_HI, segs=5)
    return mb


def build_forge_floor():
    """Пол из базальтовых плит, светящиеся трещины к лаве, берег реки из глыб."""
    rnd = random.Random(33)
    R = FORGE
    hx, hz = R["hx"], R["hz"]
    mb = MB(ao=lambda p: 0.7 + 0.3 * smooth(-0.3, 0.1, p.y))
    flag_floor(mb, rnd, RIVER_X, hx + 0.4, -hz - 0.4, hz + 0.4, BAS, BAS_DK, row=(0.8, 1.3), wid=(0.7, 1.4))
    for _ in range(16):
        z0 = rnd.uniform(-hz + 0.5, hz - 0.5)
        x0 = RIVER_X + 0.05
        L = rnd.uniform(1.0, 3.2)
        a = rnd.uniform(-0.6, 0.6)
        pts = TH.crk(rnd, V(x0, 0.002, z0), V(x0 + L * math.cos(a), 0.002, z0 + L * math.sin(a)), UP, n=6, j=0.15)
        TH.glow_crack(mb, pts, UP, w=0.03, bw=0.09, base=BAS, core=G(0xff7a20), emc=G(0xa02a08), lift=0.003)
    # берег: глыбы вдоль реки, стенка к лаве
    _mark[0] = len(mb.v)
    z = -hz - 0.5
    while z < hz + 0.5:
        w = rnd.uniform(0.6, 1.2)
        hgt = rnd.uniform(0.25, 0.55)
        k = rnd.uniform(0.8, 1.1)
        TH.rock(mb, rnd, V(0, 0, 0), (w * 1.05, hgt + 0.5, rnd.uniform(0.5, 0.8)), 0.08, kmul(BAS, k), kmul(BAS_HI, k), jit=0.05, lt=BAS_LT)
        _place_last(mb, V(RIVER_X - 0.05, hgt / 2 - 0.25, z + w / 2), lambda a, y, d: V(d, y, a))
        z += w * 0.9
    return mb


def build_forge_lava():
    """Лавовая река вдоль левой стены и лавопад из расщелины в дальнем углу."""
    rnd = random.Random(35)
    R = FORGE
    hx, hz = R["hx"], R["hz"]
    mb = MB()
    nz = 16
    for j in range(nz):
        z0 = -hz - 0.6 + (2 * hz + 1.2) * j / nz
        z1 = -hz - 0.6 + (2 * hz + 1.2) * (j + 1) / nz
        for i in range(4):
            x0 = -hx - 0.6 + (RIVER_X + 0.1 + hx + 0.6) * i / 4
            x1 = -hx - 0.6 + (RIVER_X + 0.1 + hx + 0.6) * (i + 1) / 4
            y = -0.32 + 0.02 * math.sin(z0 * 2 + i)
            c0 = LAVA_HI if (i == 1 and j % 3 == 0) else LAVA
            mb.poly([V(x0, y, z0), V(x1, y, z0), V(x1, y, z1), V(x0, y, z1)], c0, UP)
    # плавучие корки
    for _ in range(9):
        x = rnd.uniform(-hx + 0.2, RIVER_X - 0.4); z = rnd.uniform(-hz, hz)
        n = 6
        r = rnd.uniform(0.15, 0.4)
        pts = [V(x + r * rnd.uniform(0.7, 1.2) * math.cos(2 * math.pi * k / n), -0.29, z + r * rnd.uniform(0.7, 1.2) * math.sin(2 * math.pi * k / n)) for k in range(n)]
        mb.poly(pts, BAS_DK, UP)
        for k in range(n):
            q = pts[(k + 1) % n]
            mb.poly([pts[k], q, q - V(0, 0.04, 0), pts[k] - V(0, 0.04, 0)], LAVA_EMB, V(pts[k].x + q.x - 2 * x, 0, pts[k].z + q.z - 2 * z))
    # лавопад: из расщелины в дальнем левом углу
    x0, z0 = -5.6, -hz - 0.1
    top, bot = 6.0, -0.3
    for k in range(12):
        y0 = top + (bot - top) * k / 12; y1 = top + (bot - top) * (k + 1) / 12
        bulge = lambda y: 0.15 + 0.5 * (1 - (y - bot) / (top - bot)) ** 0.5 * 0.0 + 0.35 * ((top - y) / (top - bot)) ** 1.5
        w0 = 0.35 + 0.25 * (k / 12); w1 = 0.35 + 0.25 * ((k + 1) / 12)
        d0, d1 = bulge(y0), bulge(y1)
        c = LAVA_HI if k % 3 == 1 else LAVA
        mb.poly([V(x0 - w0, y0, z0 + d0), V(x0 + w0, y0, z0 + d0), V(x0 + w1, y1, z0 + d1), V(x0 - w1, y1, z0 + d1)], c, V(0, 0, 1))
    # расщелина вокруг истока
    TH.glow_crack(mb, [V(x0 - 0.6, top + 0.9, z0 + 0.25), V(x0 - 0.2, top + 0.3, z0 + 0.3), V(x0, top, z0 + 0.3), V(x0 + 0.3, top + 0.5, z0 + 0.3), V(x0 + 0.5, top + 1.2, z0 + 0.25)],
                  V(0, 0, 1), w=0.12, bw=0.3, base=BAS, core=G(0xff8a20), emc=G(0xa02a08), lift=0.01)
    return mb


def open_box(mb, x0, x1, y0, y1, z0, z1, col, hi, front=False):
    """Каменный корпус без передней грани (её даёт стенка с проёмом)."""
    mb.poly([V(x0, y0, z0), V(x1, y0, z0), V(x1, y1, z0), V(x0, y1, z0)], col, V(0, 0, -1))
    mb.poly([V(x0, y0, z0), V(x0, y1, z0), V(x0, y1, z1), V(x0, y0, z1)], col, V(-1, 0, 0))
    mb.poly([V(x1, y0, z0), V(x1, y1, z0), V(x1, y1, z1), V(x1, y0, z1)], col, V(1, 0, 0))
    mb.poly([V(x0, y1, z0), V(x1, y1, z0), V(x1, y1, z1), V(x0, y1, z1)], hi, UP)


def furnace(w=2.2, h=1.5, d=1.6, top=7.4, seed=41, mouth=(0.55, 0.3, 0.8, 1.25)):
    """Горн: каменный корпус с арочным устьем (внутри — огонь), железный колпак и труба до свода. Начало — центр низа, устье на +Z."""
    rnd = random.Random(seed)
    mb = MB()
    S0, S1, S2 = C(0x4a4248, m=M_STONE), C(0x6a5e62, m=M_STONE), C(0x2a2428, m=M_STONE)
    Wf = Wall('G', base=V(0, 0, d / 2), t=V(1, 0, 0), o=V(0, 0, 1), half=w / 2)
    mhw, msill, mspr, mapex = mouth
    fire_back = G(0xffa040)
    wall_row(mb, Wf.p2(), Wf.o, -w / 2, w / 2, 0.0, h, [(0.0, mhw, msill, mspr, mapex)], S0, depth=d * 0.6,
             jamb=(0.9, 0.3, 0.06, 0.09), back=fire_back, stones={"base": S0, "sw": 0.5, "sh": 0.3, "bevel": 0.03, "depth": 0.025, "g": 0.02}, n=8,
             sill_col=EMB)
    archivolt(mb, Wf, 0.0, mhw, msill, mspr, mapex, S1, w=0.14, d=0.08)
    open_box(mb, -w / 2, w / 2, 0.0, h, -d / 2, d / 2 - 0.01, S0, S1)
    # угли на поду
    for k in range(10):
        x = rnd.uniform(-mhw * 0.8, mhw * 0.8); z = d / 2 - rnd.uniform(0.15, d * 0.55)
        gem(mb, V(x, msill + 0.04, z), rnd.uniform(0.05, 0.09), EMB, G(0xffc060), h=0.7)
    # кладка по бокам
    for sx in (-1, 1):
        y = 0.0
        while y < h - 0.01:
            hh = rnd.uniform(0.26, 0.34)
            cbox(mb, (sx * (w / 2 + 0.01), y + hh / 2, rnd.uniform(-0.2, 0.2)), (0.04, hh - 0.03, d * 0.45), 0.01, kmul(S0, rnd.uniform(0.85, 1.1)), S1)
            y += hh
    cbox(mb, (0, h + 0.06, 0), (w + 0.16, 0.12, d + 0.16), 0.03, S1, kmul(S1, 1.2))
    # колпак и труба
    tw0, td0 = w * 0.92, d * 0.92
    tw1, td1 = w * 0.42, d * 0.5
    yh = h + 0.12
    yh2 = yh + 0.9
    rings = [(yh, tw0, td0), (yh2, tw1 * 1.15, td1 * 1.15)]
    nk = max(3, int((top - yh2) / 0.45))
    for k in range(nk + 1):
        rings.append((yh2 + (top - yh2) * k / nk, tw1 * (1.0 - 0.1 * k / nk), td1 * (1.0 - 0.1 * k / nk)))
    for k in range(len(rings) - 1):
        (ya, wa, da), (yb, wb, db) = rings[k], rings[k + 1]
        col = IRN if k == 0 else kmul(S0, 0.95 if k % 2 else 1.05)
        z0 = -d / 2 + 0.05
        ca = V(0, ya, z0 + da / 2); cb = V(0, yb, z0 + db / 2)
        for (ux, uz) in ((1, 0), (0, 1), (-1, 0), (0, -1)):
            if ux:
                pa = [ca + V(ux * wa / 2, 0, -da / 2), ca + V(ux * wa / 2, 0, da / 2)]
                pb = [cb + V(ux * wb / 2, 0, -db / 2), cb + V(ux * wb / 2, 0, db / 2)]
            else:
                pa = [ca + V(-wa / 2, 0, uz * da / 2), ca + V(wa / 2, 0, uz * da / 2)]
                pb = [cb + V(-wb / 2, 0, uz * db / 2), cb + V(wb / 2, 0, uz * db / 2)]
            mb.poly([pa[0], pa[1], pb[1], pb[0]], col, V(ux, 0.1, uz))
        if k >= 2 and k % 3 == 0:
            cbox(mb, (0, ya, z0 + da / 2), (wa + 0.06, 0.1, da + 0.06), 0.015, IRN, IRN_HI)
    return mb


def bellows():
    """Кузнечные меха на козлах: две доски-клина, кожаные складки, медный нос, ручка."""
    mb = MB()
    L, Wd = 1.1, 0.55
    for y, k in ((0.55, 1.0), (0.85, 1.1)):
        hull(mb, [V(-Wd / 2, y, -L / 2), V(Wd / 2, y, -L / 2), V(-0.12, y, L / 2), V(0.12, y, L / 2)] +
             [V(-Wd / 2, y + 0.05, -L / 2), V(Wd / 2, y + 0.05, -L / 2), V(-0.12, y + 0.05, L / 2), V(0.12, y + 0.05, L / 2)],
             lambda n: kmul(WD_HI, k) if n.y > 0.5 else kmul(WD, k))
    lea = C(0x5a3424, m=M_LEATHER)
    for f in range(4):
        y0 = 0.6 + f * 0.065; y1 = y0 + 0.065
        out = 0.06 if f % 2 == 0 else 0.0
        for (a, b) in ((V(-Wd / 2, 0, -L / 2), V(Wd / 2, 0, -L / 2)), (V(Wd / 2, 0, -L / 2), V(0.12, 0, L / 2)), (V(-0.12, 0, L / 2), V(-Wd / 2, 0, -L / 2))):
            nrm = (b - a).cross(UP).normalized()
            mb.poly([a + V(0, y0, 0) + nrm * (0.06 - out), b + V(0, y0, 0) + nrm * (0.06 - out), b + V(0, y1, 0) + nrm * out, a + V(0, y1, 0) + nrm * out],
                    kmul(lea, 0.8 + 0.3 * (f % 2)), nrm)
    tube(mb, [V(0, 0.68, L / 2 - 0.05), V(0, 0.66, L / 2 + 0.3)], 0.06, 0.03, C(0xb06a30, m=M_GOLD), C(0xd08a40, m=M_GOLD), segs=7)
    tube(mb, [V(0, 0.92, -L / 2 + 0.05), V(0, 1.2, -L / 2 - 0.35)], 0.025, 0.025, WD, WD, segs=5)
    for sx in (-1, 1):
        for sz in (-1, 1):
            cbox(mb, (sx * 0.22, 0.27, sz * 0.4), (0.07, 0.55, 0.07), 0.01, WD_DK, WD)
    cbox(mb, (0, 0.5, 0), (0.55, 0.06, 0.9), 0.01, WD, WD_HI)
    return mb


def armor_rack():
    """Стойка с доспехами (воронёная сталь): кирасы, шлемы, наплечники. Начало — центр низа, лицом +Z."""
    mb = MB()
    st, sh = C(0x3a3a46, m=M_IRON), C(0x8a8aa0, m=M_IRON)
    cbox(mb, (0, 1.85, 0), (2.4, 0.1, 0.12), 0.015, WD, WD_HI)
    cbox(mb, (0, 0.06, 0), (2.4, 0.12, 0.5), 0.015, WD_DK, WD)
    for sx in (-1.15, 1.15):
        cbox(mb, (sx, 0.95, 0), (0.1, 1.9, 0.1), 0.015, WD, WD_HI)
    for i, x in enumerate((-0.7, 0.0, 0.7)):
        cbox(mb, (x, 0.75, 0), (0.06, 1.1, 0.06), 0.01, WD_DK)
        c = V(x, 1.25, 0.02)
        hull(mb, [c + V(sx * 0.24, y, z) for sx in (-1, 1) for y, z in ((-0.3, 0.05), (0.18, 0.1))] + [c + V(sx * 0.14, -0.38, 0.0) for sx in (-1, 1)] +
             [c + V(0, -0.05, 0.18), c + V(0, 0.15, 0.14)] + [c + V(sx * 0.22, y, -0.08) for sx in (-1, 1) for y in (-0.3, 0.18)],
             lambda n: sh if n.y > 0.55 else st)
        for sx in (-1, 1):
            TH.ball(mb, c + V(sx * 0.27, 0.14, 0.0), 0.12, st, segs=7, rings=4, sy=0.7)
            TH.horn(mb, [c + V(sx * 0.3, 0.22, 0.0), c + V(sx * 0.36, 0.34, 0.0)], 0.03, 0.008, sh, sh, segs=5)
        if i != 1:
            lathe(mb, [(0.0, 0.0), (0.15, 0.02), (0.16, 0.16), (0.12, 0.27), (0.0, 0.3)], 8, st, c=(x, 1.56, 0.0),
                  colf=lambda j: sh if j >= 2 else st)
            mb.poly([V(x - 0.1, 1.65, 0.152), V(x + 0.1, 1.65, 0.152), V(x + 0.1, 1.68, 0.15), V(x - 0.1, 1.68, 0.15)], C(0x0a0a10, m=M_IRON), V(0, 0, 1))
    return mb


def weapon_board(L=3.4):
    """Настенная доска с колышками для оружия (вдоль Z). Начало — центр, лицом +X."""
    mb = MB()
    cbox(mb, (0.04, 0, 0), (0.08, 0.28, L), 0.02, WD, WD_HI)
    cbox(mb, (0.04, -0.75, 0), (0.08, 0.16, L), 0.02, WD, WD_HI)
    for i in range(8):
        z = -L / 2 + 0.25 + i * (L - 0.5) / 7
        tube(mb, [V(0.08, 0.04, z), V(0.24, 0.08, z)], 0.02, 0.02, WD_DK, WD_DK, segs=5)
        for y in (0.0, -0.75):
            ball(mb, V(0.09, y + 0.06, z), 0.018, IRN_HI, segs=5, rings=3)
    return mb


def grind_base():
    mb = MB()
    for sx in (-1, 1):
        cbox(mb, (sx * 0.32, 0.5, 0), (0.08, 1.0, 0.5), 0.012, WD, WD_HI)
    cbox(mb, (0, 0.28, 0), (0.75, 0.06, 0.46), 0.01, WD_DK, WD)
    lathe(mb, [(0.0, 0.32), (0.3, 0.32), (0.34, 0.5), (0.31, 0.5), (0.27, 0.36)], 10, WD, c=(0, 0, 0))
    cbox(mb, (0.55, 0.35, 0.18), (0.4, 0.06, 0.08), 0.01, WD, WD_HI)
    return mb


def grind_wheel():
    """Точильный круг: ось — X, начало — центр."""
    mb = MB()
    sc, sh = C(0x8a8290, m=M_STONE), C(0xb0a8b8, m=M_STONE)
    n = 18
    for i in range(n):
        a0 = 2 * math.pi * i / n; a1 = 2 * math.pi * (i + 1) / n
        p0 = V(0, 0.42 * math.cos(a0), 0.42 * math.sin(a0)); p1 = V(0, 0.42 * math.cos(a1), 0.42 * math.sin(a1))
        for sx in (-1, 1):
            mb.poly([V(sx * 0.07, 0, 0), p0 + V(sx * 0.07, 0, 0), p1 + V(sx * 0.07, 0, 0)], sc if i % 2 else kmul(sc, 0.92), V(sx, 0, 0))
        mb.poly([p0 + V(-0.07, 0, 0), p1 + V(-0.07, 0, 0), p1 + V(0.07, 0, 0), p0 + V(0.07, 0, 0)], sh, (p0 + p1) / 2)
    tube(mb, [V(-0.42, 0, 0), V(0.42, 0, 0)], 0.03, 0.03, IRN, IRN, segs=6)
    tube(mb, [V(0.42, 0, 0), V(0.42, 0.0, 0.25), V(0.52, 0.0, 0.25)], 0.018, 0.018, IRN, IRN, segs=5)
    return mb


def quench():
    mb = barrel(r=0.42, h=0.75)
    n = 12
    mb.poly([V(0.36 * math.sin(2 * math.pi * i / n), 0.66, 0.36 * math.cos(2 * math.pi * i / n)) for i in range(n)], C(0x1a2a3a, m=M_GEM), UP)
    return mb


# ====================================================================== темница
CELL_HW, CELL_SPR, CELL_APEX, CELL_D = 1.15, 2.0, 2.6, 2.4
CELLAR = dict(id="cellar", hx=3.0, hz=9.0, h=5.4, ys=3.3, bx=[-3.0, 3.0], bz=[-9.0, -6.0, -3.0, 0.0, 3.0, 6.0, 9.0], pal=pal(0x4e5260), seed=51,
              vault="barrel", floor_col=C(0x50545e, m=M_STONE), floor_odd=C(0x2e3a40, m=M_STONE), reveal=0.45,
              reveal_side={'W': CELL_D, 'E': CELL_D, 'N': 2.2}, cell_back=C(0x2a2c34, m=M_STONE), sw=0.8, sh=0.42,
              windows=[('W', -4.5, CELL_HW, 0.0, CELL_SPR, CELL_APEX, 'cell'), ('W', 1.5, CELL_HW, 0.0, CELL_SPR, CELL_APEX, 'cell'),
                       ('E', -4.5, CELL_HW, 0.0, CELL_SPR, CELL_APEX, 'cell'), ('E', 1.5, CELL_HW, 0.0, CELL_SPR, CELL_APEX, 'cell'),
                       ('N', 0.0, 1.3, 0.0, 2.3, 3.1, 'gate')])


def shackles(mb, W, a, y, n=2):
    """Цепи с кандалами на стене."""
    for k in range(n):
        aa = a + (k - (n - 1) / 2) * 0.55
        top = W.P(aa, y, 0.04)
        cbox(mb, top, (0.12, 0.12, 0.05), 0.01, IRN, IRN_HI, rot=W.rot())
        mid = W.P(aa + 0.05, y - 0.55, 0.1)
        chain(mb, top, mid, 6, IRN, r=0.03, t=0.008)
        torus(mb, mid - V(0, 0.08, 0), W.t, V(0, 1, 0), 0.08, 0.02, IRN_HI, n=10, segs=4)


def build_cellar_shell():
    R = CELLAR
    rnd = random.Random(53)
    mb = room_shell(R)
    hx = R["hx"]
    # солома и кости в камерах, кандалы на задних стенах камер
    for sx in (-1, 1):
        for zc in (-4.5, 1.5):
            for _ in range(10):
                x = sx * (hx + rnd.uniform(0.6, CELL_D - 0.2)); z = zc + rnd.uniform(-0.9, 0.9)
                a = rnd.uniform(0, 3.14)
                d = V(math.cos(a), 0, math.sin(a)) * rnd.uniform(0.15, 0.3)
                mb.poly([V(x, 0.01, z) - d + V(0, 0, 0.02), V(x, 0.01, z) + d + V(0, 0, 0.02), V(x, 0.01, z) + d - V(0, 0, 0.02), V(x, 0.01, z) - d - V(0, 0, 0.02)],
                        C(0xa08a4a, m=M_STRAW), UP)
            Wb = Wall('G', base=V(sx * (hx + CELL_D - 0.01), 0, zc), t=V(0, 0, 1), o=V(-sx, 0, 0), half=1.0)
            shackles(mb, Wb, 0.0, 1.9, 2)
    # кандалы и цепи на стенах коридора
    for side in "WE":
        W = Wall(side, R["hx"], R["hz"])
        for a in (-1.5, 4.5, 7.5):
            shackles(mb, W, a, 2.3, 2)
    # цепи с кольцами со свода
    for z in (-7.5, -1.5, 4.5):
        chain_hang(mb, V(0, R["h"] - 0.15, z), 1.0, ring=True)
    # лужи (тёмные, «мокрые» плиты)
    for (x, z, r) in ((-1.2, -2.2, 0.6), (1.4, 5.2, 0.5), (0.4, -7.0, 0.7)):
        n = 10
        mb.poly([V(x + r * math.cos(2 * math.pi * k / n) * (1 + 0.2 * math.sin(k * 2.1)), 0.004, z + r * 0.7 * math.sin(2 * math.pi * k / n)) for k in range(n)],
                C(0x1c242c, m=M_GEM), UP)
    return mb


def cell_bars():
    """Решётка камеры (ломается — пленник свободен). Начало — середина низа проёма, лицом +Z."""
    mb = MB()
    W = Wall('G', base=V(0, 0, 0), t=V(1, 0, 0), o=V(0, 0, 1), half=CELL_HW)
    top = lambda a: CELL_SPR + arch_rise(a, 2 * CELL_HW, CELL_APEX - CELL_SPR)
    n = 11
    for i in range(1, n):
        a = -CELL_HW + 2 * CELL_HW * i / n
        y1 = top(a)
        tube(mb, [V(a, 0.0, 0.0), V(a, y1, 0.0)], 0.022, 0.022, IRN, IRN, segs=5, bands=False)
    for y in (0.25, 1.15, 1.95):
        cbox(mb, (0, y, 0.0), (2 * CELL_HW - 0.04, 0.07, 0.06), 0.01, IRN, IRN_HI)
    pts = [V(a, CELL_SPR + yy, 0.0) for a, yy in arch_pts(2 * CELL_HW, CELL_APEX - CELL_SPR, 10)]
    for i in range(len(pts) - 1):
        cbox(mb, (pts[i] + pts[i + 1]) / 2, ((pts[i + 1] - pts[i]).length + 0.03, 0.07, 0.06), 0.01, IRN, IRN_HI,
             rot=(lambda d: (lambda p: V(p.x * d.x - p.y * d.y, p.x * d.y + p.y * d.x, p.z)))((pts[i + 1] - pts[i]).normalized()))
    for sx in (-1, 1):
        cbox(mb, (sx * (CELL_HW - 0.03), CELL_SPR / 2, 0.0), (0.06, CELL_SPR, 0.07), 0.01, IRN, IRN_HI)
    cbox(mb, (0.45, 1.05, 0.05), (0.18, 0.24, 0.06), 0.012, IRN, IRN_HI)
    mb.poly([V(0.44, 1.08, 0.082), V(0.46, 1.08, 0.082), V(0.46, 1.0, 0.082), V(0.44, 1.0, 0.082)], IRN_DK, V(0, 0, 1))
    return mb


def hang_cage(L=1.3, skull=True):
    """Подвесная клетка на цепи. Начало — точка крепления к своду."""
    mb = MB()
    chain(mb, V(0, 0, 0), V(0, -L, 0), int(L / 0.1), IRN, r=0.035, t=0.01)
    top = -L - 0.1
    r, hh = 0.42, 1.1
    torus(mb, V(0, top, 0), V(1, 0, 0), V(0, 0, 1), 0.06, 0.015, IRN_HI, n=8, segs=4)
    n = 12
    for k in range(n):
        a = 2 * math.pi * k / n
        pts = [V(r * 0.15 * math.sin(a), top - 0.02, r * 0.15 * math.cos(a)), V(r * 0.85 * math.sin(a), top - 0.18, r * 0.85 * math.cos(a)),
               V(r * math.sin(a), top - 0.4, r * math.cos(a)), V(r * math.sin(a), top - hh, r * math.cos(a)), V(r * 0.7 * math.sin(a), top - hh - 0.12, r * 0.7 * math.cos(a))]
        tube(mb, pts, 0.016, 0.016, IRN, IRN, segs=4, cap0=False, cap1=False)
    for y in (top - 0.4, top - 0.8, top - hh):
        torus(mb, V(0, y, 0), V(1, 0, 0), V(0, 0, 1), r, 0.02, IRN, n=n, segs=4)
    mb.poly([V(r * 0.7 * math.sin(2 * math.pi * k / n), top - hh - 0.12, r * 0.7 * math.cos(2 * math.pi * k / n)) for k in range(n)], IRN_DK, V(0, -1, 0))
    mb.poly([V(r * 0.7 * math.sin(2 * math.pi * k / n), top - hh - 0.1, r * 0.7 * math.cos(2 * math.pi * k / n)) for k in range(n)], IRN, UP)
    if skull:
        bone = C(0xd8ccae, m=M_BONE)
        TH.ball(mb, V(0.1, top - hh - 0.0, 0.05), 0.11, bone, segs=8, rings=5, sy=0.9)
        for sx in (-1, 1):
            TH.ball(mb, V(0.1 + sx * 0.04, top - hh + 0.01, 0.14), 0.025, C(0x1a1414, m=M_BONE), segs=5, rings=3)
        tube(mb, [V(-0.2, top - hh - 0.07, -0.1), V(0.15, top - hh - 0.08, -0.2)], 0.02, 0.018, bone, bone, segs=5)
    return mb


def ball_chain():
    """Ядро на цепи: чугунный шар, цепь по полу к раскрытому кандалу."""
    mb = MB()
    TH.ball(mb, V(0, 0.19, 0), 0.19, IRN, segs=12, rings=8, colf=lambda j: IRN_HI if j >= 6 else (IRN if j >= 2 else IRN_DK))
    torus(mb, V(0, 0.4, 0), V(1, 0, 0), V(0, 1, 0), 0.05, 0.014, IRN_HI, n=8, segs=4)
    chain(mb, V(0, 0.36, -0.04), V(0.08, 0.03, -0.45), 5, IRN_HI, r=0.035, t=0.009)
    chain(mb, V(0.08, 0.03, -0.45), V(-0.05, 0.03, -1.05), 7, IRN_HI, r=0.035, t=0.009)
    # кандал — разомкнутое кольцо с заклёпкой
    for k in range(7):
        a0, a1 = 0.5 + k * 0.72, 0.5 + (k + 1) * 0.72
        tube(mb, [V(-0.05 + 0.1 * math.cos(a0), 0.03, -1.16 + 0.1 * math.sin(a0)), V(-0.05 + 0.1 * math.cos(a1), 0.03, -1.16 + 0.1 * math.sin(a1))], 0.022, 0.022, IRN, segs=4)
    TH.ball(mb, V(0.04, 0.035, -1.1), 0.03, IRN_HI, segs=6, rings=3)
    return mb


def hand_torch():
    """Ручной факел тюремщика: рукоять, обмотка; верх обмотки (y ≈ 0.6) тлеет — пламя даёт шейдер частиц."""
    mb = MB()
    lathe(mb, [(0.022, -0.18), (0.026, 0.0), (0.03, 0.42)], 7, WD, colf=lambda j: WD_DK if j == 0 else WD)
    for k in range(3):
        torus(mb, V(0, 0.05 + k * 0.14, 0), V(1, 0, 0), V(0, 0, 1), 0.03, 0.008, IRN, n=7, segs=3)
    lathe(mb, [(0.03, 0.42), (0.055, 0.46), (0.06, 0.55), (0.045, 0.6), (0.0, 0.61)], 8, C(0x4a3a2a, m=M_CLOTH),
          colf=lambda j: C(0x4a3a2a, m=M_CLOTH) if j < 2 else G(0xff7a2a))
    return mb


def gold_bar():
    """Один слиток — в лапах гоблина-счетовода."""
    mb = MB()
    L, Wd, Hh = 0.26, 0.1, 0.06
    hull(mb, [V(sx * Wd / 2, -Hh / 2, sz * L / 2) for sx in (-1, 1) for sz in (-1, 1)] + [V(sx * Wd / 2 * 0.7, Hh / 2, sz * L / 2 * 0.85) for sx in (-1, 1) for sz in (-1, 1)],
         lambda n: GOLD_HI if n.y > 0.8 else (GOLD if n.y > -0.5 else GOLD_DK))
    return mb


def abacus():
    """Счёты казначея: рамка, пять спиц, костяшки золотые и красные."""
    mb = MB()
    w, h = 0.38, 0.24
    for sx in (-1, 1):
        cbox(mb, (sx * w / 2, h / 2, 0), (0.025, h, 0.05), 0.006, WD_DK, WD)
    for y in (0.012, h - 0.012):
        cbox(mb, (0, y, 0), (w + 0.025, 0.024, 0.05), 0.006, WD_DK, WD_HI)
    rnd = random.Random(5)
    for r in range(5):
        y = 0.045 + r * 0.04
        tube(mb, [V(-w / 2, y, 0), V(w / 2, y, 0)], 0.004, 0.004, IRN_HI, segs=4)
        k = rnd.randint(2, 5)
        for i in range(7):
            x = -w / 2 + 0.035 + i * 0.03 + (0.1 if i >= k else 0.0)
            if x > w / 2 - 0.025:
                break
            lathe(mb, [(0.0, -0.012), (0.017, -0.006), (0.017, 0.006), (0.0, 0.012)], 6, GOLD if i < k else C(0x9a2a2a, m=M_WOOD), c=(x, y, 0))
    # подставка-ножки: счёты стоят наклонно на конторке
    return mb


def coin_stacks():
    mb = MB()
    rnd = random.Random(9)
    for (x, z) in [(0, 0), (0.12, 0.03), (0.05, 0.12), (-0.11, 0.06), (-0.04, -0.12), (0.13, -0.1)]:
        hgt = rnd.uniform(0.04, 0.22)
        lathe(mb, [(0.0, 0.0), (0.045, 0.0), (0.045, hgt), (0.0, hgt)], 10, GOLD, c=(x, 0, z), colf=lambda j: GOLD_DK if j == 0 else (GOLD if j == 1 else GOLD_HI))
    return mb


def floor_cage():
    """Клетка на полу темницы 1.3 × 1.3 × 1.9: прутья, обвязка, дверца с замком, цепь к своду."""
    mb = MB()
    a, H = 0.65, 1.9
    for y in (0.06, 1.0, H):
        for (p0, p1) in [((-a, -a), (a, -a)), ((a, -a), (a, a)), ((a, a), (-a, a)), ((-a, a), (-a, -a))]:
            tube(mb, [V(p0[0], y, p0[1]), V(p1[0], y, p1[1])], 0.028, 0.028, IRN_HI if y != 1.0 else IRN, segs=4)
    for side in range(4):
        for i in range(9):
            t = -a + (i + 0.5) * (2 * a / 9)
            x, z = [(t, -a), (a, t), (-t, a), (-a, -t)][side]
            tube(mb, [V(x, 0.06, z), V(x, H, z)], 0.016, 0.016, IRN, segs=4, cap0=False, cap1=False)
    for sx in (-1, 1):
        for sz in (-1, 1):
            cbox(mb, (sx * a, H / 2, sz * a), (0.07, H + 0.06, 0.07), 0.01, IRN_DK, IRN_HI)
    hull(mb, [V(sx * a, H, sz * a) for sx in (-1, 1) for sz in (-1, 1)] + [V(sx * a * 0.2, H + 0.22, sz * a * 0.2) for sx in (-1, 1) for sz in (-1, 1)], lambda n: IRN_DK if n.y < 0.3 else IRN)
    torus(mb, V(0, H + 0.27, 0), V(1, 0, 0), V(0, 1, 0), 0.07, 0.018, IRN_HI, n=8, segs=4)
    chain(mb, V(0, H + 0.33, 0), V(0, H + 1.5, 0), 9, IRN_HI, r=0.04, t=0.01)
    cbox(mb, (0.15, 1.0, a + 0.04), (0.11, 0.13, 0.05), 0.01, IRN_DK, C(0x9a8a5a, m=M_IRON))
    cbox(mb, (0, 0.04, 0), (2 * a, 0.03, 2 * a), 0.005, WD_DK, WD)
    return mb


SUC_SKIN, SUC_DK, SUC_BONE = C(0x5a1a4e, m=M_LEATHER), C(0x2c0c26, m=M_LEATHER), C(0x24121e, m=M_BONE)


def succ_wing(side):
    """Крыло суккуба (перепонка между «пальцами»). Начало — точка у лопатки, крыло уходит в сторону side·X и назад (−Z)."""
    mb = MB()
    s = side
    P = lambda x, y, z: V(s * x, y, z)
    root, elbow, wrist = P(0, 0, 0), P(0.3, 0.26, -0.12), P(0.58, 0.48, -0.2)
    tips = [P(0.92, 0.34, -0.26), P(0.86, -0.02, -0.24), P(0.62, -0.24, -0.18)]
    low = P(0.07, -0.4, -0.07)
    mids = [wrist.lerp(tips[0].lerp(tips[1], 0.5), 0.72), wrist.lerp(tips[1].lerp(tips[2], 0.5), 0.74), root.lerp(tips[2].lerp(low, 0.5), 0.78)]
    tris = [(wrist, tips[0], mids[0]), (wrist, mids[0], tips[1]), (wrist, tips[1], mids[1]), (wrist, mids[1], tips[2]),
            (root, elbow, wrist), (root, wrist, tips[2]), (root, tips[2], mids[2]), (root, mids[2], low)]
    for t in tris:
        n = (t[1] - t[0]).cross(t[2] - t[0])
        mb.poly(t, SUC_SKIN, n)
        mb.poly(t, SUC_DK, -n)
    tube(mb, [root, elbow, wrist], 0.03, 0.018, SUC_BONE, SUC_BONE, segs=5)
    for t in tips:
        tube(mb, [wrist, t], 0.014, 0.005, SUC_BONE, SUC_BONE, segs=4)
    spike = wrist + P(0.04, 0.12, 0.0)
    tube(mb, [wrist, spike], 0.018, 0.002, SUC_BONE, SUC_BONE, segs=4)
    return mb


def succ_horns():
    """Рога суккуба: начало — макушка; изогнуты назад и вверх."""
    mb = MB()
    for s in (-1, 1):
        pts = [V(s * 0.055, -0.01, 0.03), V(s * 0.085, 0.07, 0.0), V(s * 0.1, 0.13, -0.07), V(s * 0.085, 0.15, -0.15), V(s * 0.06, 0.13, -0.2)]
        tube(mb, pts, 0.026, 0.003, C(0x2a1a2a, m=M_BONE), C(0x6a4a6a, m=M_BONE), segs=6, bands=True)
    return mb


def succ_tail():
    """Хвост с наконечником-«пикой». Начало — крестец."""
    mb = MB()
    pts = [V(0, 0, 0), V(0, -0.12, -0.16), V(0.06, -0.38, -0.3), V(0.12, -0.62, -0.26), V(0.06, -0.8, -0.14)]
    tube(mb, pts, 0.024, 0.01, SUC_SKIN, SUC_SKIN, segs=6)
    e = pts[-1]
    d = (pts[-1] - pts[-2]).normalized()
    side = d.cross(V(1, 0, 0)).normalized()
    hull(mb, [e - d * 0.01, e + d * 0.12, e + d * 0.03 + side * 0.06, e + d * 0.03 - side * 0.06, e + d * 0.04 + V(0.012, 0, 0), e + d * 0.04 - V(0.012, 0, 0)],
         lambda n: SUC_DK)
    return mb


def lectern():
    mb = MB()
    cbox(mb, (0, 0.05, 0), (0.5, 0.1, 0.45), 0.015, WD_DK, WD)
    lathe(mb, [(0.08, 0.1), (0.06, 0.3), (0.09, 0.5), (0.06, 0.8), (0.1, 0.9)], 8, WD)
    hull(mb, [V(sx * 0.3, 0.9 + (0.0 if sz < 0 else 0.18), sz * 0.22) for sx in (-1, 1) for sz in (-1, 1)] +
         [V(sx * 0.3, 0.86 + (0.0 if sz < 0 else 0.18), sz * 0.22) for sx in (-1, 1) for sz in (-1, 1)], lambda n: WD_HI if n.y > 0.5 else WD)
    return mb


# ====================================================================== зал совета
COUNCIL = dict(id="council", hx=7.0, hz=7.0, h=10.0, ys=6.0, bx=[-7.0, -2.333, 2.333, 7.0], bz=[-7.0, 0.0, 7.0], pal=pal(0x4c4c5a), seed=61,
               floor_col=C(0x4a4a54, m=M_STONE), reveal=0.55, boss=G(0xff3a5a), sw=1.15, sh=0.55,
               windows=[('N', -4.667, 0.85, 1.7, 4.5, 5.7, 'blood'), ('N', 0.0, 1.05, 1.7, 4.4, 5.75, 'blood'), ('N', 4.667, 0.85, 1.7, 4.5, 5.7, 'blood'),
                        ('W', -3.5, 0.85, 1.7, 4.5, 5.7, 'blood'), ('W', 3.5, 0.85, 1.7, 4.5, 5.7, 'blood'),
                        ('E', -3.5, 0.85, 1.7, 4.5, 5.7, 'blood'), ('E', 3.5, 0.85, 1.7, 4.5, 5.7, 'blood')])
TABLE_C = V(0.0, 0.0, -0.6)


def build_council_shell():
    R = COUNCIL
    rnd = random.Random(63)
    mb = room_shell(R)
    # круг рун в полу вокруг стола
    rr0, rr1 = 2.25, 2.85
    n = 40
    dark = C(0x2e2c36, m=M_STONE)
    for k in range(n):
        a0 = 2 * math.pi * k / n; a1 = 2 * math.pi * (k + 1) / n
        P = lambda r, a: TABLE_C + V(r * math.sin(a), 0.006, r * math.cos(a))
        mb.poly([P(rr0, a0), P(rr1, a0), P(rr1, a1), P(rr0, a1)], dark, UP)
    for r in (rr0, rr1):
        strip(mb, [TABLE_C + V(r * math.sin(2 * math.pi * k / 48), 0.01, r * math.cos(2 * math.pi * k / 48)) for k in range(49)], UP, 0.035, G(0x9a1830), lift=0.0)
    m = 18
    for k in range(m):
        a = 2 * math.pi * (k + 0.5) / m
        c = TABLE_C + V((rr0 + rr1) / 2 * math.sin(a), 0.012, (rr0 + rr1) / 2 * math.cos(a))
        t = V(math.cos(a), 0, -math.sin(a)); u = V(math.sin(a), 0, math.cos(a))
        g = GLYPHS[rnd.randrange(len(GLYPHS))]
        glyph(mb, g, lambda q, c=c, t=t, u=u: c + t * ((q[0] - 0.25) * 0.36) + u * ((q[1] - 0.5) * -0.36), 0.03, G(0xc02040), UP)
    return mb


# ====================================================================== башня Всевидящего ока
EYE_R, EYE_H, EYE_YS = 6.5, 10.5, 6.0
EYE_P = pal(0x5a5c6e)
EYE_OPEN = (1.3, 0.0, 4.1, 5.5)       # hw, sill, spring, apex — арки на небо


def eye_walls():
    """Восьмигранная башня: 7 открытых арок с балюстрадой на ночное небо и дверь в зал (сторона +Z)."""
    rnd = random.Random(71)
    p = EYE_P
    mb = MB()
    half = EYE_R * math.tan(math.pi / 8)
    stones = {"base": p["b"], "sw": 1.0, "sh": 0.5, "bevel": 0.035, "depth": 0.03, "g": 0.022}
    hw, sill, spr, apex = EYE_OPEN
    for k in range(8):
        a = 2 * math.pi * k / 8                  # 0 — к двери (+Z)
        o = V(-math.sin(a), 0, -math.cos(a))
        base = V(math.sin(a), 0, math.cos(a)) * EYE_R
        t = V(math.cos(a), 0, -math.sin(a))
        W = Wall('G', base=base, t=t, o=o, half=half)
        if k == 0:
            ops = [(0.0, DOOR_HW, 0.0, DOOR_SPR, DOOR_APEX)]
            dep = 0.45
        else:
            ops = [(0.0, hw, sill, spr, apex)]
            dep = 0.7
        wall_row(mb, W.p2(), W.o, -half, half, 0.0, EYE_YS, ops, p["b"], depth=dep, jamb=p["dk"], back=None, stones=stones, n=8, sill_col=p["hi"])
        archivolt(mb, W, *ops[0], p["hi"], w=0.2)
        W.box(mb, 0.0, EYE_YS + 0.02, 0.07, 2 * half, 0.2, 0.14, p["hi"], p["lt"], b=0.04)
        if k != 0:
            # балюстрада в арке: плинт, балясины, перила
            d = -dep * 0.55
            W.box(mb, 0.0, 0.08, d, 2 * hw, 0.16, 0.34, p["dk"], p["b"], b=0.02)
            W.box(mb, 0.0, 1.02, d, 2 * hw + 0.04, 0.12, 0.36, p["hi"], p["lt"], b=0.03)
            nb = 9
            for i in range(nb):
                aa = -hw + 2 * hw * (i + 0.5) / nb
                c = W.P(aa, 0.0, d)
                lathe(mb, [(0.06, 0.16), (0.09, 0.24), (0.055, 0.4), (0.1, 0.62), (0.05, 0.9), (0.07, 0.96)], 7, p["b"], c=c,
                      colf=lambda j: p["hi"] if j == 3 else p["b"])
            # пол балкона за аркой (уступ)
            mb.poly([W.P(-hw, 0.0, -dep), W.P(hw, 0.0, -dep), W.P(hw, 0.0, -dep - 1.0), W.P(-hw, 0.0, -dep - 1.0)], p["dk"], UP)
        # плинт стены
        cuts = [(-hw - 0.15, hw + 0.15)] if k == 0 else []
        if k == 0:
            cuts = [(-DOOR_HW - 0.2, DOOR_HW + 0.2)]
        else:
            cuts = [(-hw - 0.05, hw + 0.05)]
        plinth_band(mb, W, -half, half, cuts, p["dk"], p["b"])
    # колонны на углах
    for k in range(8):
        a = 2 * math.pi * (k + 0.5) / 8
        r = EYE_R / math.cos(math.pi / 8) - 0.28
        c = V(r * math.sin(a), 0, r * math.cos(a))
        lathe(mb, [(0.36, 0.0), (0.36, 0.3), (0.28, 0.42), (0.24, 0.5), (0.24, EYE_YS - 0.45), (0.3, EYE_YS - 0.3), (0.4, EYE_YS - 0.15), (0.4, EYE_YS + 0.1)], 10, p["b"], c=c,
              colf=lambda j: p["hi"] if j in (0, 5, 6) else p["b"])
    # купол: 8 лотков и нервюры
    corners = []
    for k in range(8):
        a = 2 * math.pi * (k + 0.5) / 8
        r = EYE_R / math.cos(math.pi / 8)
        corners.append(V(r * math.sin(a), EYE_YS, r * math.cos(a)))
    H = EYE_H - EYE_YS
    nv = 8
    dome = lambda p0, v: V(p0.x * math.cos(v * math.pi / 2), EYE_YS + H * math.sin(v * math.pi / 2), p0.z * math.cos(v * math.pi / 2))
    for k in range(8):
        c0, c1 = corners[k - 1], corners[k]
        nu = 6
        for j in range(nv):
            for i in range(nu):
                q = [dome(c0.lerp(c1, i / nu), j / nv), dome(c0.lerp(c1, (i + 1) / nu), j / nv), dome(c0.lerp(c1, (i + 1) / nu), (j + 1) / nv), dome(c0.lerp(c1, i / nu), (j + 1) / nv)]
                m = sum(q, Vector()) / 4
                kr = (1.03 if j % 2 else 0.95) * rnd.uniform(0.92, 1.05)
                # звёздная роспись купола: тёмно-синие лотки
                col = cmix(kmul(p["b"], 0.9), C(0x2a2c52, m=M_STONE), 0.35 + 0.4 * j / nv)
                mb.poly(q, kmul(col, kr), V(0, EYE_YS, 0) - m)
        for j in range(3):
            pass
    for k in range(8):
        pts = [dome(corners[k], t / 14) for t in range(15)]
        rib_line(mb, [q - V(0, 0.0, 0) for q in pts], p["hi"], RIB_BIG)
    # звёзды на куполе (светящиеся точки)
    for _ in range(70):
        k = rnd.randrange(8)
        c0, c1 = corners[k - 1], corners[k]
        v = rnd.uniform(0.25, 0.92); u = rnd.uniform(0.1, 0.9)
        q = dome(c0.lerp(c1, u), v)
        n = (V(0, EYE_YS, 0) - q).normalized()
        s = rnd.uniform(0.02, 0.05)
        tt = n.cross(UP).normalized(); bb = n.cross(tt)
        q = q + n * 0.02
        mb.poly([q + tt * s, q + bb * s, q - tt * s, q - bb * s], G(0xfff0c0) if rnd.random() < 0.3 else G(0xc8c0ff), n)
    lathe(mb, [(0.0, EYE_H - 0.35), (0.45, EYE_H - 0.3), (0.55, EYE_H - 0.15), (0.55, EYE_H)], 10, p["hi"])
    TH.ball(mb, V(0, EYE_H - 0.42, 0), 0.16, G(0xc080ff), segs=8, rings=5)
    return mb


def eye_floor():
    """Пол башни: кольца плит вокруг купели."""
    rnd = random.Random(73)
    p = EYE_P
    mb = MB(ao=lambda q: 0.75 + 0.25 * smooth(EYE_R, EYE_R - 1.5, math.hypot(q.x, q.z)) * smooth(2.4, 3.2, math.hypot(q.x, q.z)))
    rings = [2.45, 3.2, 4.0, 4.9, 5.8, 6.7, 7.3]
    for i in range(len(rings) - 1):
        r0, r1 = rings[i], rings[i + 1]
        n = int(2 * math.pi * (r0 + r1) / 2 / rnd.uniform(0.9, 1.2))
        ph = rnd.uniform(0, 1)
        for k in range(n):
            a0 = 2 * math.pi * (k + ph) / n; a1 = 2 * math.pi * (k + 1 + ph) / n
            g = 0.025
            sub = 3
            c = kmul(p["b"], rnd.uniform(0.82, 1.1) * (1.08 if i % 2 else 0.95))
            top = []
            for e in range(sub + 1):
                a = a0 + (a1 - a0) * e / sub
                top.append(V((r0 + g) * math.sin(a), 0.0, (r0 + g) * math.cos(a)))
            for e in range(sub, -1, -1):
                a = a0 + (a1 - a0) * e / sub
                top.append(V((r1 - g) * math.sin(a), 0.0, (r1 - g) * math.cos(a)))
            # стянуть угловые точки (шов)
            cc = sum(top, Vector()) / len(top)
            top = [q + (cc - q).normalized() * 0.02 for q in top]
            mb.poly(top, c, UP)
    mb.poly([V(9.0 * math.sin(2 * math.pi * k / 16), -0.04, 9.0 * math.cos(2 * math.pi * k / 16)) for k in range(16)], p["dd"], UP)
    return mb


def eye_pool():
    """Купель: резной каменный бортик, внутренняя стенка и тёмное дно (деревня — отдельно, вода — в игре)."""
    rnd = random.Random(75)
    p = EYE_P
    mb = MB()
    R0, R1 = 2.12, 2.55
    prof = [(R1 + 0.08, 0.0), (R1 + 0.08, 0.12), (R1, 0.2), (R1, 0.62), (R1 + 0.06, 0.68), (R1 + 0.06, 0.8), (R1 - 0.05, 0.86), (R0 + 0.06, 0.86), (R0, 0.8), (R0, -0.62)]
    n = 48
    for j in range(len(prof) - 1):
        (ra, ya), (rb, yb) = prof[j], prof[j + 1]
        for k in range(n):
            a0 = 2 * math.pi * k / n; a1 = 2 * math.pi * (k + 1) / n
            q = [V(ra * math.sin(a0), ya, ra * math.cos(a0)), V(ra * math.sin(a1), ya, ra * math.cos(a1)), V(rb * math.sin(a1), yb, rb * math.cos(a1)), V(rb * math.sin(a0), yb, rb * math.cos(a0))]
            mid = (a0 + a1) / 2
            rad = V(math.sin(mid), 0, math.cos(mid))
            out = rad * (yb - ya) - V(0, rb - ra, 0)
            if j >= 8:
                out = -rad
            c = p["hi"] if j in (5, 6) else (p["dk"] if j >= 8 else p["b"])
            mb.poly(q, kmul(c, 0.95 + 0.08 * ((k // 4) % 2)), out)
    # резные филёнки на бортике
    for k in range(16):
        a = 2 * math.pi * (k + 0.5) / 16
        rad = V(math.sin(a), 0, math.cos(a)); tt = V(math.cos(a), 0, -math.sin(a))
        c = rad * (R1 + 0.004) + V(0, 0.41, 0)
        w, hh = 0.32, 0.15
        mb.poly([c - tt * w + V(0, -hh, 0), c + tt * w + V(0, -hh, 0), c + tt * w + V(0, hh, 0), c - tt * w + V(0, hh, 0)], p["dk"], rad)
        for s in (-1, 1):
            pts = [c + tt * (s * w * 0.7 * math.cos(t * math.pi)) + V(0, hh * 0.6 * math.sin(t * math.pi * 2), 0) + rad * 0.004 for t in [i / 8 for i in range(9)]]
            strip(mb, pts, rad, 0.025, p["lt"], lift=0.0)
    n2 = 24
    mb.poly([V(R0 * math.sin(2 * math.pi * k / n2), -0.6, R0 * math.cos(2 * math.pi * k / n2)) for k in range(n2)], C(0x10141c, m=M_STONE), UP)
    return mb


def eye_village():
    """Деревня в глубине купели (масштаб ~1:30): фахверковые дома, сосны, изгороди, дорога, факелы."""
    rnd = random.Random(77)
    mb = MB()
    y0 = -0.58
    grass, grass2 = C(0x2c4a2a, m=M_GROUND), C(0x3a5a32, m=M_GROUND)
    road = C(0x6a5a44, m=M_GROUND)
    n = 24
    for i in range(4):
        r0, r1 = 2.08 * i / 4, 2.08 * (i + 1) / 4
        for k in range(n):
            a0 = 2 * math.pi * k / n; a1 = 2 * math.pi * (k + 1) / n
            hf = lambda r, a: y0 + 0.09 * smooth(1.3, 2.08, r) * (1 + 0.5 * math.sin(a * 3))
            q = [V(r0 * math.sin(a0), hf(r0, a0), r0 * math.cos(a0)), V(r0 * math.sin(a1), hf(r0, a1), r0 * math.cos(a1)),
                 V(r1 * math.sin(a1), hf(r1, a1), r1 * math.cos(a1)), V(r1 * math.sin(a0), hf(r1, a0), r1 * math.cos(a0))]
            mb.poly(q, kmul(grass if (k + i) % 3 else grass2, rnd.uniform(0.85, 1.1)), UP)
    # дорога: изгиб через деревню
    pts = curve(V(-1.9, y0 + 0.005, 0.8), V(0.0, y0 + 0.005, -0.6), V(1.8, y0 + 0.005, 0.9), 12)
    strip(mb, pts, UP, 0.28, road, lift=0.004)
    pts2 = curve(V(0.0, y0 + 0.005, -0.4), V(-0.2, y0 + 0.005, -1.2), V(0.3, y0 + 0.005, -2.0), 8)
    strip(mb, pts2, UP, 0.2, road, lift=0.004)
    wall_c, beam_c, roof_c, roof2 = C(0xd8ccb0, m=M_PAPER), C(0x3a2618, m=M_WOOD), C(0x8a6a3a, m=M_STRAW), C(0x6a4a3a, m=M_WOOD)
    houses = [(-1.1, 0.1, 0.4), (-0.3, 0.75, -0.2), (0.6, 0.15, 0.25), (1.2, -0.55, -0.5), (-0.9, -0.85, 0.9), (0.3, -1.25, 0.1), (1.3, 0.95, 0.6)]
    for (x, z, rot) in houses:
        w, d, h = rnd.uniform(0.28, 0.4), rnd.uniform(0.22, 0.3), rnd.uniform(0.16, 0.22)
        ca, sa = math.cos(rot), math.sin(rot)
        R = lambda p, x=x, z=z, ca=ca, sa=sa: V(x + p.x * ca + p.z * sa, y0 + p.y, z - p.x * sa + p.z * ca)
        rot_f = lambda p, ca=ca, sa=sa: V(p.x * ca + p.z * sa, p.y, -p.x * sa + p.z * ca)
        cbox(mb, R(V(0, h / 2, 0)), (w, h, d), 0.004, wall_c, kmul(wall_c, 1.05), rot=rot_f)
        # балки фахверка
        for sgn in (-1, 1):
            for u in (-0.5, 0.0, 0.5):
                cbox(mb, R(V(u * (w - 0.02), h / 2, sgn * (d / 2 + 0.003))), (0.014, h, 0.006), 0.0, beam_c, rot=rot_f)
            cbox(mb, R(V(0, h * 0.55, sgn * (d / 2 + 0.003))), (w, 0.012, 0.006), 0.0, beam_c, rot=rot_f)
            # окна светятся
            for u in (-0.25, 0.25):
                mb.poly([R(V(u * w - 0.025, h * 0.25, sgn * (d / 2 + 0.006))), R(V(u * w + 0.025, h * 0.25, sgn * (d / 2 + 0.006))),
                         R(V(u * w + 0.025, h * 0.42, sgn * (d / 2 + 0.006))), R(V(u * w - 0.025, h * 0.42, sgn * (d / 2 + 0.006)))], G(0xffb050), rot_f(V(0, 0, sgn)))
        # крыша
        rh = h * 0.9
        a = [R(V(sx * (w / 2 + 0.03), h, sz * (d / 2 + 0.04))) for sx in (-1, 1) for sz in (-1, 1)]
        ridge = [R(V(sx * (w / 2 + 0.03), h + rh, 0)) for sx in (-1, 1)]
        rc = roof_c if rnd.random() < 0.6 else roof2
        mb.poly([a[0], a[2], ridge[1], ridge[0]], rc, rot_f(V(0, 1, -1)))
        mb.poly([a[1], ridge[0], ridge[1], a[3]], kmul(rc, 1.15), rot_f(V(0, 1, 1)))
        for sx, i0, i1 in ((-1, 0, 1), (1, 2, 3)):
            mb.poly([R(V(sx * (w / 2 - 0.0), h, -d / 2)), R(V(sx * (w / 2 - 0.0), h, d / 2)), R(V(sx * (w / 2 - 0.0), h + rh * 0.95, 0))], wall_c, rot_f(V(sx, 0, 0)))
        # труба
        cbox(mb, R(V(w * 0.25, h + rh * 0.8, d * 0.15)), (0.04, 0.12, 0.04), 0.004, C(0x6a5a5a, m=M_STONE), rot=rot_f)
    # сосны
    for _ in range(26):
        a = rnd.uniform(0, 2 * math.pi)
        r = rnd.uniform(1.35, 2.0) if rnd.random() < 0.8 else rnd.uniform(0.4, 1.3)
        x, z = r * math.sin(a), r * math.cos(a)
        if any(math.hypot(x - hx, z - hz) < 0.3 for hx, hz, _ in houses):
            continue
        y = y0 + 0.09 * smooth(1.3, 2.08, r) * (1 + 0.5 * math.sin(a * 3))
        hh = rnd.uniform(0.3, 0.55)
        tc = C(0x1e3a2a, m=M_GROUND)
        for t in range(3):
            lathe(mb, [(0.0, y + hh * (0.25 + t * 0.22)), (hh * (0.32 - t * 0.07), y + hh * (0.25 + t * 0.22)), (0.0, y + hh * (0.55 + t * 0.22))], 6,
                  kmul(tc, 0.9 + t * 0.12), c=(x, 0, z))
        cbox(mb, (x, y + hh * 0.13, z), (0.03, hh * 0.26, 0.03), 0.0, beam_c)
    # изгороди и факелы
    for (a0, a1, r) in ((0.3, 1.2, 1.55), (3.4, 4.3, 1.4)):
        for k in range(8):
            a = a0 + (a1 - a0) * k / 7
            p = V(r * math.sin(a), y0, r * math.cos(a))
            cbox(mb, p + V(0, 0.04, 0), (0.012, 0.08, 0.012), 0.0, beam_c)
        pts = [V(r * math.sin(a0 + (a1 - a0) * k / 7), y0 + 0.055, r * math.cos(a0 + (a1 - a0) * k / 7)) for k in range(8)]
        for i in range(7):
            tube(mb, [pts[i], pts[i + 1]], 0.006, 0.006, beam_c, beam_c, segs=3)
    for (x, z) in ((-0.55, 0.45), (0.3, -0.35), (1.0, 0.55), (-0.15, -1.0)):
        cbox(mb, (x, y0 + 0.07, z), (0.012, 0.14, 0.012), 0.0, beam_c)
        gem(mb, V(x, y0 + 0.16, z), 0.022, G(0xffa040), G(0xffe0a0), h=1.2)
    return mb


def eye_runes():
    """Кольцо парящих рун вокруг купели (двусторонние). Начало — центр купели; руны на r = 3.0, y = 1.35."""
    rnd = random.Random(79)
    mb = MB()
    n = 22
    for k in range(n):
        a = 2 * math.pi * k / n
        c = V(3.0 * math.sin(a), 1.35 + 0.12 * math.sin(a * 3), 3.0 * math.cos(a))
        t = V(math.cos(a), 0, -math.sin(a))
        u = V(math.sin(a), 0, math.cos(a))
        g = GLYPHS[rnd.randrange(len(GLYPHS))]
        s = rnd.uniform(0.3, 0.38)
        col = G(0xd890ff) if k % 3 else G(0xf0c0ff)
        glyph(mb, g, lambda q, c=c, t=t, s=s: c + t * ((q[0] - 0.25) * s) + V(0, (q[1] - 0.5) * s, 0), 0.032, col, u)
        glyph(mb, g, lambda q, c=c, t=t, s=s, u=u: c + t * ((q[0] - 0.25) * s) + V(0, (q[1] - 0.5) * s, 0) - u * 0.004, 0.032, col, -u)
    return mb


def eye_sky():
    """Ночное небо за арками башни: цилиндр со звёздами, дальние горы, луна (всё — свечение)."""
    rnd = random.Random(81)
    mb = MB()
    Rs = 38.0
    n = 32
    ys = [-30.0, -4.0, 4.0, 14.0, 26.0, 40.0]
    cols = [G(0x05040c), G(0x0c0a1e), G(0x2a2050), G(0x1a1640), G(0x0e0c26), G(0x07061a)]
    for j in range(len(ys) - 1):
        for k in range(n):
            a0 = 2 * math.pi * k / n; a1 = 2 * math.pi * (k + 1) / n
            q = [V(Rs * math.sin(a0), ys[j], Rs * math.cos(a0)), V(Rs * math.sin(a1), ys[j], Rs * math.cos(a1)), V(Rs * math.sin(a1), ys[j + 1], Rs * math.cos(a1)), V(Rs * math.sin(a0), ys[j + 1], Rs * math.cos(a0))]
            TH.pc(mb, q, [cols[j], cols[j], cols[j + 1], cols[j + 1]], -(q[0] + q[1]) / 2)
    mb.poly([V(Rs * math.sin(2 * math.pi * k / n), 40.0, Rs * math.cos(2 * math.pi * k / n)) for k in range(n)], cols[-1], V(0, -1, 0))
    # горы — тёмный силуэт
    m = 64
    prev = None
    for k in range(m + 1):
        a = 2 * math.pi * k / m
        hgt = -2.0 + 4.0 * abs(math.sin(a * 3.1)) * (0.5 + 0.5 * math.sin(a * 7.3 + 1)) + rnd.uniform(0, 1.0)
        top = V((Rs - 2) * math.sin(a), hgt, (Rs - 2) * math.cos(a)); bot = V((Rs - 2) * math.sin(a), -20.0, (Rs - 2) * math.cos(a))
        if prev:
            TH.pc(mb, [prev[1], bot, top, prev[0]], [G(0x06050c), G(0x06050c), G(0x141030), G(0x141030)], -(top + prev[0]) / 2)
        prev = (top, bot)
    for _ in range(420):
        a = rnd.uniform(0, 2 * math.pi)
        y = rnd.uniform(2.0, 34.0)
        p = V((Rs - 0.5) * math.sin(a), y, (Rs - 0.5) * math.cos(a))
        nn = -V(math.sin(a), 0, math.cos(a))
        t = V(math.cos(a), 0, -math.sin(a))
        s = rnd.uniform(0.05, 0.16)
        c = G(0xffffff) if rnd.random() < 0.2 else (G(0xc8c0ff) if rnd.random() < 0.6 else G(0xffe0b0))
        mb.poly([p + t * s, p + V(0, s, 0), p - t * s, p - V(0, s, 0)], kmul(c, rnd.uniform(0.5, 1.0)), nn)
    # луна и туманность
    a = 2.6
    c = V((Rs - 1) * math.sin(a), 18.0, (Rs - 1) * math.cos(a))
    t = V(math.cos(a), 0, -math.sin(a))
    nn = -V(math.sin(a), 0, math.cos(a))
    k = 20
    TH.pc(mb, [c + (t * math.cos(2 * math.pi * i / k) + UP * math.sin(2 * math.pi * i / k)) * 2.6 for i in range(k)], [G(0xf0e8ff)] * k, nn)
    for _ in range(26):
        q = V((Rs - 0.8) * math.sin(a + rnd.uniform(-1.4, 1.4)), rnd.uniform(10, 28), 0)
        aa = math.atan2(q.x, 1e-9) if False else rnd.uniform(-1.4, 1.4) + a
        q = V((Rs - 0.8) * math.sin(aa), rnd.uniform(12, 28), (Rs - 0.8) * math.cos(aa))
        tt = V(math.cos(aa), 0, -math.sin(aa)); n2 = -V(math.sin(aa), 0, math.cos(aa))
        s = rnd.uniform(1.5, 4.0)
        TH.pc(mb, [q + tt * s, q + UP * s * 0.5, q - tt * s, q - UP * s * 0.5], [G(0x2a1a50), G(0x4a2a80), G(0x2a1a50), G(0x201440)], n2)
    return mb


def armillary():
    """Армиллярная сфера на постаменте: латунные кольца, ось, светящееся ядро."""
    mb = MB()
    br, brh = C(0xb08040, m=M_GOLD), C(0xe0b870, m=M_GOLD)
    s0 = EYE_P["b"]
    lathe(mb, [(0.0, 0.0), (0.32, 0.0), (0.32, 0.1), (0.2, 0.18), (0.12, 0.3), (0.1, 0.8), (0.16, 0.88), (0.22, 0.95), (0.0, 0.95)], 10, s0, colf=lambda j: EYE_P["hi"] if j in (1, 6) else s0)
    c = V(0, 1.35, 0)
    tube(mb, [V(0, 0.95, 0), c + V(0.0, -0.36, 0)], 0.025, 0.025, br, br, segs=6)
    torus(mb, c, V(1, 0, 0), V(0, 1, 0), 0.38, 0.018, brh, n=24, segs=5)
    torus(mb, c, V(1, 0, 0), V(0, 0, 1), 0.36, 0.016, br, n=24, segs=5)
    torus(mb, c, V(0, 0, 1), V(0.3, 0.95, 0).normalized(), 0.33, 0.014, brh, n=24, segs=5)
    torus(mb, c, V(1, 0, 0), V(0, 0.45, 0.89).normalized(), 0.3, 0.014, br, n=24, segs=5)
    tube(mb, [c + V(-0.12, -0.42, 0), c + V(0.12, 0.42, 0)], 0.01, 0.01, br, br, segs=4)
    TH.ball(mb, c, 0.09, G(0xb070ff), segs=8, rings=5)
    return mb


# ====================================================================== покои, кухня, зал трофеев
BED = dict(id="bed", hx=5.0, hz=5.0, h=6.2, ys=3.9, bx=[-5.0, 0.0, 5.0], bz=[-5.0, 0.0, 5.0], pal=pal(0x5a4e6a), seed=11,
           floor="planks", floor_col=C(0x4e3024, m=M_WOOD), boss=G(0xb060ff),
           windows=[('W', -2.5, 0.55, 1.15, 2.85, 3.6, 'night'), ('E', 2.5, 0.55, 1.15, 2.85, 3.6, 'night')])
KITCHEN = dict(id="kitchen", hx=5.0, hz=5.0, h=4.9, ys=4.9, bx=[-5.0, 5.0], bz=[-5.0, -2.5, 0.0, 2.5, 5.0], pal=pal(0x60564c), seed=13,
               vault="flat", pilasters=False, floor_col=C(0x5c524a, m=M_STONE), sw=0.9, sh=0.45,
               windows=[('E', 2.6, 0.45, 1.4, 2.6, 3.15, 'dusk')])
TROPHY = dict(id="trophy", hx=6.0, hz=5.0, h=6.6, ys=4.2, bx=[-6.0, 0.0, 6.0], bz=[-5.0, 0.0, 5.0], pal=pal(0x544a62), seed=15, boss=G(0xffc040),
              floor_col=C(0x56505c, m=M_STONE), windows=[('N', 3.4, 0.55, 1.6, 3.2, 3.95, 'stained')])


def build_trophy_shell():
    mb = room_shell(TROPHY)
    # ковровая дорожка к статуе
    rnd = random.Random(17)
    for k in range(10):
        z0 = 4.6 - k * 0.72; z1 = z0 - 0.7
        mb.poly([V(-0.8, 0.006, z1), V(0.8, 0.006, z1), V(0.8, 0.006, z0), V(-0.8, 0.006, z0)], kmul(CLOTH_R, rnd.uniform(0.9, 1.05)), UP)
    for sx in (-1, 1):
        strip(mb, [V(sx * 0.72, 0.008, 4.6), V(sx * 0.72, 0.008, -2.6)], UP, 0.06, GOLD, lift=0.0)
    return mb


def bed_frame():
    """Кровать с балдахином: тёмное дерево, витые столбы, рогатое изголовье. Начало — центр низа, изголовье к −Z."""
    mb = MB()
    dw, dwh, dwd = C(0x2e1a26, m=M_WOOD), C(0x4a2c3c, m=M_WOOD), C(0x180c14, m=M_WOOD)
    W, L = 2.4, 3.0
    cbox(mb, (0, 0.28, 0), (W, 0.36, L), 0.04, dw, dwh)
    for sx in (-1, 1):
        for sz in (-1, 1):
            x, z = sx * (W / 2 - 0.05), sz * (L / 2 - 0.05)
            lathe(mb, [(0.1, 0.0), (0.1, 0.5), (0.07, 0.6), (0.09, 0.8), (0.055, 1.0), (0.055, 2.75), (0.09, 2.85), (0.06, 3.0), (0.0, 3.12)], 8, dw, c=(x, 0, z),
                  colf=lambda j: dwh if j in (1, 3, 6) else dw)
    for sz in (-1, 1):
        cbox(mb, (0, 2.95, sz * (L / 2 - 0.05)), (W, 0.12, 0.1), 0.02, dw, dwh)
    for sx in (-1, 1):
        cbox(mb, (sx * (W / 2 - 0.05), 2.95, 0), (0.1, 0.12, L), 0.02, dw, dwh)
    # изголовье с рогами и аркой
    Wh = Wall('G', base=V(0, 0, -L / 2 + 0.02), t=V(1, 0, 0), o=V(0, 0, 1), half=W / 2)
    cbox(mb, (0, 1.05, -L / 2 + 0.04), (W - 0.12, 1.3, 0.08), 0.02, dw, dwh)
    pts = [V(a, 1.7 + y, -L / 2 + 0.04) for a, y in arch_pts(W - 0.12, 0.6, 8)]
    mb.poly([V(-W / 2 + 0.06, 1.7, -L / 2 + 0.081)] + [p + V(0, 0, 0.041) for p in pts] + [V(W / 2 - 0.06, 1.7, -L / 2 + 0.081)], dw, V(0, 0, 1))
    mb.poly([V(-W / 2 + 0.06, 1.7, -L / 2 - 0.001)] + [p - V(0, 0, 0.041) for p in pts] + [V(W / 2 - 0.06, 1.7, -L / 2 - 0.001)], dw, V(0, 0, -1))
    for i in range(len(pts) - 1):
        a, b = pts[i], pts[i + 1]
        mb.poly([a + V(0, 0, 0.041), b + V(0, 0, 0.041), b - V(0, 0, 0.041), a - V(0, 0, 0.041)], dwh, (a + b) / 2 - V(0, 1.7, -L / 2 + 0.04))
    TH.glow_crack(mb, [V(-0.5, 1.25, -L / 2 + 0.081), V(-0.2, 1.5, -L / 2 + 0.081), V(0, 1.35, -L / 2 + 0.081), V(0.2, 1.5, -L / 2 + 0.081), V(0.5, 1.25, -L / 2 + 0.081)],
                  V(0, 0, 1), w=0.03, bw=0.06, base=dw, core=G(0xb060ff), emc=G(0x5a2090))
    for sx in (-1, 1):
        TH.horn(mb, [V(sx * 0.6, 2.05, -L / 2 + 0.05), V(sx * 0.95, 2.4, -L / 2 + 0.1), V(sx * 1.05, 2.85, -L / 2 + 0.05), V(sx * 0.9, 3.1, -L / 2)], 0.09, 0.015,
                 C(0x3a1a20, m=M_BONE), C(0xd8c8a0, m=M_BONE), segs=8, ridge=0.08)
    # балдахин: ткань по верху и драпировки у изголовья
    vel, velh = C(0x3c0a5a, m=M_CLOTH), C(0x5a1a80, m=M_CLOTH)
    mb.poly([V(-W / 2, 3.0, -L / 2), V(W / 2, 3.0, -L / 2), V(W / 2, 3.0, L / 2), V(-W / 2, 3.0, L / 2)], vel, V(0, -1, 0))
    for sz in (-1, 1):
        for i in range(8):
            x0 = -W / 2 + W * i / 8; x1 = -W / 2 + W * (i + 1) / 8
            d0 = 0.28 + 0.06 * (i % 2)
            mb.poly([V(x0, 3.0, sz * L / 2), V(x1, 3.0, sz * L / 2), V(x1, 3.0 - d0, sz * (L / 2 + 0.02)), V(x0, 3.0 - d0, sz * (L / 2 + 0.02))], velh if i % 2 else vel, V(0, 0, sz))
    for sx in (-1, 1):
        for i in range(10):
            z0 = -L / 2 + L * i / 10; z1 = -L / 2 + L * (i + 1) / 10
            d0 = 0.28 + 0.06 * (i % 2)
            mb.poly([V(sx * W / 2, 3.0, z0), V(sx * W / 2, 3.0, z1), V(sx * (W / 2 + 0.02), 3.0 - d0, z1), V(sx * (W / 2 + 0.02), 3.0 - d0, z0)], velh if i % 2 else vel, V(sx, 0, 0))
        # подвязанные шторы у изголовья
        for k in range(5):
            u0, u1 = k / 5, (k + 1) / 5
            y0, y1 = 2.95 - 2.6 * u0, 2.95 - 2.6 * u1
            bw0 = 0.16 + 0.22 * abs(math.sin(math.pi * u0)) ** 0.5 * (0.4 if 0.45 < u0 < 0.65 else 1.0)
            bw1 = 0.16 + 0.22 * abs(math.sin(math.pi * u1)) ** 0.5 * (0.4 if 0.45 < u1 < 0.65 else 1.0)
            x = sx * (W / 2 + 0.03)
            mb.poly([V(x, y0, -L / 2 + 0.05), V(x, y0, -L / 2 + 0.05 + bw0), V(x, y1, -L / 2 + 0.05 + bw1), V(x, y1, -L / 2 + 0.05)], velh if k % 2 else vel, V(sx, 0, 0))
        torus(mb, V(sx * (W / 2 + 0.05), 1.55, -L / 2 + 0.15), V(0, 0, 1), V(0, 1, 0), 0.1, 0.02, GOLD, n=10, segs=4)
    return mb


def bed_linen():
    """Матрас, покрывало с золотой каймой, подушки. Начало — центр низа кровати."""
    mb = MB()
    W, L = 2.3, 2.9
    sh, shh = C(0x5a1a8a, m=M_CLOTH), C(0x7a2ab0, m=M_CLOTH)
    TH.soft_box(mb, V(0, 0.6, 0.0), (W, 0.24, L), 0.06, lambda n: shh if n.y > 0.6 else sh)
    for x in (-0.6, 0.6):
        TH.soft_box(mb, V(x, 0.82, -L / 2 + 0.35), (0.85, 0.2, 0.45), 0.08, lambda n: C(0xe8d8f0, m=M_CLOTH) if n.y > 0.5 else C(0xc0b0d0, m=M_CLOTH))
    TH.soft_box(mb, V(0, 0.76, 0.35), (W + 0.06, 0.08, L * 0.62), 0.035, lambda n: C(0x2a0840, m=M_CLOTH) if n.y > 0.5 else C(0x1a0428, m=M_CLOTH))
    for sx in (-1, 1):
        strip(mb, [V(sx * (W / 2 - 0.1), 0.805, 0.35 - L * 0.3), V(sx * (W / 2 - 0.1), 0.805, 0.35 + L * 0.3)], UP, 0.05, GOLD, lift=0.0)
    return mb


def wardrobe():
    """Гардероб: стрельчатые филёнки, кованые петли, рога на карнизе. Начало — центр низа, лицом +Z (в игре — к −X)."""
    mb = MB()
    dw, dwh = C(0x2a1a22, m=M_WOOD), C(0x46303a, m=M_WOOD)
    w, h, d = 1.4, 2.8, 0.8
    cbox(mb, (0, h / 2, 0), (w, h, d), 0.03, dw, dwh)
    cbox(mb, (0, h + 0.08, 0), (w + 0.14, 0.16, d + 0.12), 0.04, dwh, kmul(dwh, 1.2))
    cbox(mb, (0, 0.06, 0), (w + 0.08, 0.12, d + 0.06), 0.03, dwh)
    Wf = Wall('G', base=V(0, 0, d / 2), t=V(1, 0, 0), o=V(0, 0, 1), half=w / 2)
    for sx in (-1, 1):
        ac = sx * w / 4
        out = arch_outline(ac, w / 4 - 0.08, 0.3, 1.9, 2.4)
        mb.poly([Wf.P(a, y, 0.004) for a, y in out], kmul(dw, 0.75), V(0, 0, 1))
        archivolt(mb, Wf, ac, w / 4 - 0.08, 0.3, 1.9, 2.4, dwh, w=0.05, d=0.025)
        for y in (0.55, 2.0):
            cbox(mb, Wf.P(sx * (w / 2 - 0.04), y, 0.02), (0.16, 0.05, 0.02), 0.006, IRN, IRN_HI)
        torus(mb, Wf.P(sx * 0.07, 1.3, 0.04), V(1, 0, 0), V(0, 1, 0), 0.04, 0.009, GOLD, n=8, segs=4)
    cbox(mb, Wf.P(0, h / 2, 0.006), (0.02, h - 0.2, 0.012), 0.0, kmul(dw, 0.6))
    for sx in (-1, 1):
        TH.horn(mb, [V(sx * 0.5, h + 0.16, 0), V(sx * 0.72, h + 0.4, 0), V(sx * 0.78, h + 0.62, 0)], 0.07, 0.012, C(0x3a1a20, m=M_BONE), C(0xd8c8a0, m=M_BONE), segs=7, ridge=0.08)
    return mb


def nightstand():
    mb = MB()
    dw, dwh = C(0x2e1a26, m=M_WOOD), C(0x4a2c3c, m=M_WOOD)
    cbox(mb, (0, 0.3, 0), (0.56, 0.56, 0.46), 0.02, dw, dwh)
    cbox(mb, (0, 0.6, 0), (0.62, 0.05, 0.52), 0.015, dwh, kmul(dwh, 1.2))
    cbox(mb, (0, 0.4, 0.235), (0.46, 0.18, 0.02), 0.008, kmul(dw, 1.15), dwh)
    ball(mb, V(0, 0.4, 0.255), 0.02, GOLD, segs=6, rings=3)
    lathe(mb, [(0.06, 0.625), (0.08, 0.63), (0.03, 0.66), (0.03, 0.7), (0.07, 0.72), (0.0, 0.72)], 8, GOLD)
    lathe(mb, [(0.0, 0.72), (0.04, 0.72), (0.04, 0.9), (0.0, 0.9)], 8, C(0xf0e8d0, m=M_BONE))
    return mb


def rug(r=1.4):
    """Круглый ковёр с орнаментом и бахромой."""
    mb = MB()
    n = 32
    c0, c1, c2 = C(0x3a0a5a, m=M_CLOTH), C(0x6a1a8a, m=M_CLOTH), GOLD
    for i, (ra, rb, c) in enumerate(((0.0, r * 0.3, c1), (r * 0.3, r * 0.36, c2), (r * 0.36, r * 0.82, c0), (r * 0.82, r * 0.88, c2), (r * 0.88, r, c1))):
        for k in range(n):
            a0 = 2 * math.pi * k / n; a1 = 2 * math.pi * (k + 1) / n
            cc = c if c != c0 else (c0 if k % 4 else kmul(c1, 0.9))
            if ra == 0.0:
                mb.poly([V(0, 0.012, 0), V(rb * math.sin(a0), 0.012, rb * math.cos(a0)), V(rb * math.sin(a1), 0.012, rb * math.cos(a1))], cc, UP)
            else:
                mb.poly([V(ra * math.sin(a0), 0.012, ra * math.cos(a0)), V(rb * math.sin(a0), 0.012, rb * math.cos(a0)), V(rb * math.sin(a1), 0.012, rb * math.cos(a1)), V(ra * math.sin(a1), 0.012, ra * math.cos(a1))], cc, UP)
    for k in range(64):
        a = 2 * math.pi * k / 64
        p = V(r * math.sin(a), 0.01, r * math.cos(a)); q = V((r + 0.06) * math.sin(a), 0.006, (r + 0.06) * math.cos(a))
        strip(mb, [p, q], UP, 0.018, C(0xd8c090, m=M_CLOTH), lift=0.0)
    return mb


def hearth():
    """Кухонный очаг у задней стены: арка с огнём, колпак-дымоход до потолка, вертел. Начало — центр низа у стены, лицом +Z."""
    rnd = random.Random(19)
    mb = MB()
    S0, S1 = C(0x5e554e, m=M_STONE), C(0x7e746a, m=M_STONE)
    w, d, h = 2.6, 0.9, 1.6
    Wf = Wall('G', base=V(0, 0, d), t=V(1, 0, 0), o=V(0, 0, 1), half=w / 2)
    wall_row(mb, Wf.p2(), Wf.o, -w / 2, w / 2, 0.0, h, [(0.0, 0.85, 0.15, 0.95, 1.35)], S0, depth=d * 0.85, jamb=(0.5, 0.2, 0.08, 0.09), back=G(0xff9030),
             stones={"base": S0, "sw": 0.55, "sh": 0.32, "bevel": 0.03, "depth": 0.025, "g": 0.02}, n=8, sill_col=EMB)
    archivolt(mb, Wf, 0.0, 0.85, 0.15, 0.95, 1.35, S1, w=0.14, d=0.08)
    open_box(mb, -w / 2, w / 2, 0.0, h, 0.0, d - 0.01, S0, S1)
    cbox(mb, (0, h + 0.07, d / 2 + 0.05), (w + 0.2, 0.14, d + 0.2), 0.03, S1, kmul(S1, 1.2))
    # дымоход до потолка
    hull(mb, [V(sx * (w / 2), h + 0.14, z) for sx in (-1, 1) for z in (0.0, d + 0.05)] + [V(sx * 0.6, KITCHEN["h"], z) for sx in (-1, 1) for z in (0.0, 0.55)],
         lambda n: S1 if n.y > 0.3 else S0)
    for k in range(10):
        gem(mb, V(rnd.uniform(-0.6, 0.6), 0.2, d - rnd.uniform(0.15, 0.6)), rnd.uniform(0.06, 0.1), EMB, G(0xffc060), h=0.7)
    for sx in (-1, 1):
        cbox(mb, (sx * 0.6, 0.55, d - 0.3), (0.05, 0.8, 0.05), 0.01, IRN, IRN_HI)
    tube(mb, [V(-0.7, 0.92, d - 0.3), V(0.75, 0.92, d - 0.3), V(0.75, 0.92, d - 0.1)], 0.02, 0.02, IRN, IRN_HI, segs=5)
    # котелки и сковороды на крюках
    for x in (-1.0, 1.0):
        lathe(mb, [(0.0, 1.95), (0.13, 1.95), (0.16, 2.05), (0.15, 2.2)], 8, IRN, c=(x, 0, d + 0.12), cap1=False)
        tube(mb, [V(x - 0.15, 2.2, d + 0.12), V(x, 2.4, d + 0.12), V(x + 0.15, 2.2, d + 0.12)], 0.008, 0.008, IRN_HI, IRN_HI, segs=4)
    return mb


def kitchen_table():
    mb = MB()
    cbox(mb, (0, 0.82, 0), (1.7, 0.08, 1.05), 0.02, WD_HI, kmul(WD_HI, 1.12))
    for k in range(5):
        cbox(mb, (-0.68 + k * 0.34, 0.865, 0), (0.33, 0.01, 1.03), 0.0, kmul(WD_HI, 0.95 + 0.06 * (k % 2)))
    for sx in (-1, 1):
        for sz in (-1, 1):
            lathe(mb, [(0.06, 0.0), (0.05, 0.2), (0.07, 0.35), (0.045, 0.6), (0.06, 0.78)], 7, WD, c=(sx * 0.72, 0, sz * 0.42))
    cbox(mb, (0, 0.22, 0), (1.4, 0.06, 0.06), 0.01, WD_DK)
    return mb


def chair():
    """Тяжёлый стул с высокой спинкой (на одного). Начало — центр низа, спинка к +Z."""
    mb = MB()
    cbox(mb, (0, 0.47, 0), (0.56, 0.07, 0.56), 0.02, WD, WD_HI)
    for sx in (-1, 1):
        for sz in (-1, 1):
            cbox(mb, (sx * 0.24, 0.23, sz * 0.24), (0.06, 0.46, 0.06), 0.01, WD_DK, WD)
        cbox(mb, (sx * 0.24, 0.95, 0.25), (0.07, 0.95, 0.06), 0.01, WD_DK, WD)
        TH.horn(mb, [V(sx * 0.24, 1.42, 0.25), V(sx * 0.3, 1.58, 0.25), V(sx * 0.28, 1.7, 0.25)], 0.035, 0.008, C(0xd8c8a0, m=M_BONE), C(0xf0e8d0, m=M_BONE), segs=5)
    cbox(mb, (0, 1.05, 0.27), (0.46, 0.7, 0.04), 0.01, WD, WD_HI)
    TH.soft_box(mb, V(0, 0.54, 0), (0.5, 0.07, 0.5), 0.03, lambda n: CLOTH_RH if n.y > 0.5 else CLOTH_R)
    return mb


def shelf(L=2.6):
    """Настенная полка на консолях (вдоль Z). Начало — центр, у стены (лицом −X)."""
    mb = MB()
    cbox(mb, (-0.2, 0, 0), (0.4, 0.06, L), 0.012, WD, WD_HI)
    for z in (-L / 2 + 0.2, L / 2 - 0.2):
        hull(mb, [V(0, -0.03, z + dz) for dz in (-0.03, 0.03)] + [V(-0.35, -0.03, z + dz) for dz in (-0.03, 0.03)] + [V(0, -0.35, z + dz) for dz in (-0.03, 0.03)],
             lambda n: WD_DK)
    return mb


def statue_parts():
    """Статуя Повелителя: постамент, тело в плаще с мечом, голова с рогами. Начало — центр низа постамента."""
    rnd = random.Random(23)
    sm, sh, sd = C(0x6a6478, m=M_STONE), C(0x8e88a0, m=M_STONE), C(0x3c3848, m=M_STONE)
    ped = MB()
    cbox(ped, (0, 0.12, 0), (1.8, 0.24, 1.8), 0.04, sd, sm)
    cbox(ped, (0, 0.5, 0), (1.55, 0.6, 1.55), 0.03, sm, sh)
    cbox(ped, (0, 0.84, 0), (1.7, 0.1, 1.7), 0.03, sh, kmul(sh, 1.15))
    glyph(ped, GLYPHS[4], lambda q: V(-0.15 + q[0] * 0.6, 0.28 + q[1] * 0.42, 0.776), 0.04, G(0xb060ff), V(0, 0, 1))
    body = MB()
    y0 = 0.9
    prof = [(0.62, y0), (0.6, y0 + 0.3), (0.5, y0 + 0.9), (0.42, y0 + 1.4), (0.46, y0 + 1.75), (0.5, y0 + 1.9), (0.22, y0 + 2.05), (0.0, y0 + 2.08)]
    lathe(body, prof, 12, sm, colf=lambda j: sh if j in (4, 5) else sm)
    for k in range(7):
        a = math.pi * (0.55 + k * 0.13)
        p0 = V(0.6 * math.sin(a), y0 + 0.02, 0.6 * math.cos(a)); p1 = V(0.44 * math.sin(a), y0 + 1.6, 0.44 * math.cos(a))
        strip(body, [p0, p1], V(math.sin(a), 0.1, math.cos(a)), 0.035, sd, lift=0.01)
    for sx in (-1, 1):
        TH.ball(body, V(sx * 0.5, y0 + 1.85, 0.0), 0.2, sh, segs=8, rings=5, sy=0.8)
        TH.horn(body, [V(sx * 0.55, y0 + 2.0, 0.0), V(sx * 0.68, y0 + 2.2, 0.0)], 0.06, 0.012, sh, sh, segs=5)
    # руки на мече перед собой
    for sx in (-1, 1):
        tube(body, [V(sx * 0.48, y0 + 1.75, 0.05), V(sx * 0.42, y0 + 1.3, 0.3), V(sx * 0.12, y0 + 1.15, 0.5)], 0.11, 0.08, sm, sm, segs=7)
    TH.ball(body, V(0, y0 + 1.15, 0.52), 0.13, sm, segs=7, rings=4)
    cbox(body, (0, y0 + 0.4, 0.62), (0.1, 1.5, 0.04), 0.012, sh, kmul(sh, 1.2))
    cbox(body, (0, y0 + 1.2, 0.6), (0.5, 0.07, 0.1), 0.02, sh, kmul(sh, 1.2))
    tube(body, [V(0, y0 + 1.24, 0.56), V(0, y0 + 1.5, 0.56)], 0.035, 0.03, sd, sd, segs=6)
    head = MB()
    hy = y0 + 2.36
    TH.ball(head, V(0, hy, 0.02), 0.27, sm, segs=10, rings=6, sy=1.12)
    cbox(head, (0, hy - 0.05, 0.2), (0.26, 0.16, 0.12), 0.04, sm, sh)
    for sx in (-1, 1):
        head.poly([V(sx * 0.06, hy + 0.04, 0.27), V(sx * 0.17, hy + 0.07, 0.24), V(sx * 0.15, hy + 0.0, 0.25)], G(0xc060ff), V(0, 0, 1))
        TH.horn(head, [V(sx * 0.18, hy + 0.18, 0.0), V(sx * 0.42, hy + 0.42, -0.05), V(sx * 0.48, hy + 0.75, -0.12), V(sx * 0.36, hy + 0.95, -0.12)], 0.08, 0.012, sd, sh, segs=7, ridge=0.07)
    return ped, body, head


FORGE_DOOR = dict(id="forge_door", hx=7.0, hz=6.0, h=7.5, ys=4.4, bx=[-7.0, 7.0], bz=[-6.0, 6.0], pal=pal(0x4a4046), seed=37, sides="S",
                  vault="none", floor="none", pilasters=False, corners=False, sw=0.8, sh=0.45)


def _statue(i):
    return lambda: statue_parts()[i]


BUILD = [
    # общие
    ("rm_sconce", sconce, None),
    ("rm_banner", lambda: banner(), None),
    ("rm_banner_skull", lambda: banner(w=1.25, hgt=3.1, col=C(0x6a0c1c, m=M_CLOTH), hi=C(0x8a1a2a, m=M_CLOTH), dk=C(0x2a040a, m=M_CLOTH), seed=9), None),
    ("rm_barrel", lambda: barrel(), None),
    ("rm_crate", lambda: crate(), None),
    ("rm_gold_bars", gold_bars, None),
    ("rm_sack", lambda: sack(3), 60),
    ("rm_crystal", crystal, None),
    ("rm_fire_bowl", lambda: fire_bowl(), None),
    ("rm_fire_basket", fire_basket, None),
    # казна
    ("rm_gold_shell", build_gold_shell, None),
    ("rm_gold_pile_a", lambda: gold_pile(1, 1.9, 1.1, 170, 6), None),
    ("rm_gold_pile_b", lambda: gold_pile(2, 1.3, 0.7, 90, 4), None),
    ("rm_gold_pile_c", lambda: gold_pile(3, 0.7, 0.3, 40, 2), None),
    ("rm_chest_demon", lambda: chest_body(1.3, 0.8, 0.7, fill='gold', demon=True, seed=5), None),
    ("rm_chest_demon_lid", lambda: chest_lid(1.3, 0.8, 0.26, ang=1.95), None),
    ("rm_chest_gold", lambda: chest_body(0.95, 0.6, 0.5, fill='gold', seed=6), None),
    ("rm_chest_lid", lambda: chest_lid(0.95, 0.6, 0.19, ang=1.85), None),
    ("rm_mimic_body", build_mimic_body, None),
    ("rm_mimic_lid", build_mimic_lid, None),
    ("rm_pedestal_rune", pedestal_rune, None),
    ("rm_sword_glow", sword_glow, None),
    ("rm_book_glow", book_glow, None),
    ("rm_desk", desk, None),
    ("rm_cushion", cushion, 60),
    ("rm_frame", frame, None),
    # кузница
    ("rm_forge_door", lambda: room_shell(FORGE_DOOR), None),
    ("rm_forge_cave", build_forge_cave, None),
    ("rm_forge_floor", build_forge_floor, None),
    ("rm_forge_lava", build_forge_lava, None),
    ("rm_furnace", lambda: furnace(), None),
    ("rm_furnace_small", lambda: furnace(1.5, 1.1, 1.2, 7.2, 43, (0.38, 0.2, 0.55, 0.85)), None),
    ("rm_bellows", bellows, None),
    ("rm_armor_rack", armor_rack, None),
    ("rm_weapon_board", weapon_board, None),
    ("rm_grind_base", grind_base, None),
    ("rm_grind_stone", grind_wheel, None),
    ("rm_quench", quench, None),
    # темница
    ("rm_cellar_shell", build_cellar_shell, None),
    ("rm_cell_bars", cell_bars, None),
    ("rm_hang_cage", lambda: hang_cage(1.3, True), None),
    ("rm_hang_cage_e", lambda: hang_cage(0.9, False), None),
    ("rm_lectern", lectern, None),
    ("rm_ball_chain", ball_chain, None),
    ("rm_hand_torch", hand_torch, None),
    ("rm_floor_cage", floor_cage, None),
    # казна: счетоводы
    ("rm_gold_bar", gold_bar, None),
    ("rm_abacus", abacus, None),
    ("rm_coin_stacks", coin_stacks, None),
    # генерал-суккуб
    ("rm_succ_wing_l", lambda: succ_wing(-1), None),
    ("rm_succ_wing_r", lambda: succ_wing(1), None),
    ("rm_succ_horns", succ_horns, None),
    ("rm_succ_tail", succ_tail, None),
    # зал совета
    ("rm_council_shell", build_council_shell, None),
    # башня Ока
    ("rm_eye_walls", eye_walls, None),
    ("rm_eye_floor", eye_floor, None),
    ("rm_eye_pool", eye_pool, None),
    ("rm_eye_village", eye_village, None),
    ("rm_eye_runes", eye_runes, None),
    ("rm_eye_sky", eye_sky, None),
    ("rm_armillary", armillary, None),
    # покои
    ("rm_bed_shell", lambda: room_shell(BED), None),
    ("rm_bed_frame", bed_frame, None),
    ("rm_bed_linen", bed_linen, 50),
    ("rm_wardrobe", wardrobe, None),
    ("rm_nightstand", nightstand, None),
    ("rm_rug", rug, None),
    # кухня
    ("rm_kitchen_shell", lambda: room_shell(KITCHEN), None),
    ("rm_hearth", hearth, None),
    ("rm_kitchen_table", kitchen_table, None),
    ("rm_chair", chair, None),
    ("rm_shelf", shelf, None),
    # зал трофеев
    ("rm_trophy_shell", build_trophy_shell, None),
    ("rm_statue_ped", _statue(0), None),
    ("rm_statue_body", _statue(1), 45),
    ("rm_statue_head", _statue(2), 45),
]

if __name__ == "__main__":
    for ob in list(bpy.data.objects):      # куб и прочее из сцены по умолчанию
        bpy.data.objects.remove(ob, do_unlink=True)
    only = os.environ.get("ROOMS_ONLY", "")
    total = 0
    for name, fn, sm in BUILD:
        if only and not any(k in name for k in only.split(",")):
            continue
        ob = fn().build(name, sm)
        total += sum(len(p.vertices) - 2 for p in ob.data.polygons)
    print("[hall] total tris: %d" % total)
    os.makedirs(os.path.dirname(os.path.abspath(OUT)), exist_ok=True)
    bpy.ops.export_scene.gltf(filepath=OUT, export_format='GLB', export_vertex_color='ACTIVE', export_all_vertex_colors=False,
                              export_normals=True, export_materials='NONE', export_yup=True, export_apply=False, export_tangents=False)
    print("[hall] written", OUT)
