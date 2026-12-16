# Предметы замка Владыки — набор для Godot (референсы «предметы», «предметы_2», «настольная_карта»).
# Запуск:
#   blender -b --factory-startup -P tools/blender/props.py -- assets/props/props.glb
# Каждый предмет — объект prop_*, начало координат — низ по центру (если не сказано иначе), «лицо» — к −Z.
# Цвет в вершинах; альфа 0 — светится (угли, руны, глаза, магия).
import os
import sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from kit import *  # noqa: E402,F401,F403

OUT = sys.argv[sys.argv.index("--") + 1] if "--" in sys.argv else "props.glb"

IRON, IRON_HI, IRON_DK = C(0x34303c, m=M_IRON), C(0x56506a, m=M_IRON), C(0x1c1a22, m=M_IRON)
STEEL, STEEL_HI = C(0x6a6878, m=M_IRON), C(0x9a98ac, m=M_IRON)
BRZ, BRZ_HI = C(0x9a7440, m=M_GOLD), C(0xd0a860, m=M_GOLD)
GOLDC, GOLD_HI = C(0xc8963a, m=M_GOLD), C(0xf0cc70, m=M_GOLD)
WOOD, WOOD_HI, WOOD_DK = C(0x5a3a22, m=M_WOOD), C(0x7a5232, m=M_WOOD), C(0x3a2414, m=M_WOOD)
LEATH, LEATH_HI, LEATH_DK = C(0x6a4428, m=M_LEATHER), C(0x8a5c38, m=M_LEATHER), C(0x40281a, m=M_LEATHER)
BONE, BONE_HI, BONE_DK = C(0xcdb994, m=M_BONE), C(0xeadfc4, m=M_BONE), C(0x8a7658, m=M_BONE)
STN, STN_HI, STN_DK = C(0x5a5866, m=M_STONE), C(0x7c7a8a, m=M_STONE), C(0x34323c, m=M_STONE)
PAPER = C(0xe0cfa4, m=M_PAPER)
RED_GEM, PURP_GEM = C(0xd02040, m=M_GEM), C(0x8a40e0, m=M_GEM)
G_PURP, G_PURP_HI = G(0xa040ff), G(0xe0b0ff)
G_ORNG, G_ORNG_HI = G(0xff6a10), G(0xffd060)
G_RED = G(0xff2a50)
G_TEAL = G(0x40e0c0)


def gem(mb, c, r, col, hi=None, h=None):
    """Огранённый камень."""
    c = Vector(c)
    h = h or r * 1.4
    pts = [c + V(0, h * 0.5, 0), c - V(0, h * 0.6, 0)] + [c + V(r * math.sin(2 * math.pi * k / 6), 0.0, r * 0.7 * math.cos(2 * math.pi * k / 6)) for k in range(6)]
    hull(mb, pts, lambda n: (hi or kmul(col, 1.5)) if n.y > 0.3 else col)


def spike(mb, base, tip, r, col, n=5):
    base, tip = Vector(base), Vector(tip)
    T = (tip - base).normalized()
    U = T.cross(V(0, 0, 1) if abs(T.z) < 0.9 else V(1, 0, 0)).normalized()
    W = T.cross(U)
    hull(mb, circle_pts(base, U, W, r, n) + [tip], col)


# ======================================================================
#                         ТРОННЫЙ ЗАЛ: КУБОК, ГОНГ
# ======================================================================
def build_chalice():
    """Кубок душ: чёрное железо, костяные лозы, алые камни, светящаяся фиолетовая жидкость."""
    mb = MB()
    prof = [(0.11, 0.0), (0.12, 0.02), (0.07, 0.05), (0.03, 0.09), (0.045, 0.12), (0.028, 0.15), (0.06, 0.19), (0.11, 0.25), (0.125, 0.31), (0.115, 0.315), (0.1, 0.26), (0.0, 0.25)]
    lathe(mb, prof, 12, IRON, colf=lambda j: {1: IRON_HI, 4: BRZ, 7: IRON_HI, 8: STEEL_HI, 9: IRON_DK, 10: G_PURP}.get(j, IRON))
    mb.poly([V(0.1 * math.sin(a), 0.285, 0.1 * math.cos(a)) for a in [2 * math.pi * k / 12 for k in range(12)]], G_PURP_HI, UP)
    for k in range(4):
        a = 2 * math.pi * k / 4 + 0.4
        pts = [V((0.035 + 0.09 * t) * math.sin(a + t * 1.6), 0.1 + 0.2 * t, (0.035 + 0.09 * t) * math.cos(a + t * 1.6)) for t in [i / 6 for i in range(7)]]
        tube(mb, pts, 0.009, 0.006, BONE_DK, BONE_HI, segs=4)
        gem(mb, (0.118 * math.sin(a + 0.8), 0.24, 0.118 * math.cos(a + 0.8)), 0.022, RED_GEM)
    # ручка
    tube(mb, curve(V(0.11, 0.27, 0), V(0.2, 0.25, 0), V(0.07, 0.16, 0), n=5), 0.012, 0.01, IRON_HI, IRON, segs=5)
    return mb


def build_gong():
    """Гонг созыва: деревянная рама с шипами, железный диск с шипами по ободу, цепи."""
    mb = MB()
    for s in (-1, 1):
        cbox(mb, (s * 0.85, 1.05, 0), (0.14, 2.1, 0.14), 0.02, WOOD, WOOD_HI)
        cbox(mb, (s * 0.85, 0.05, 0), (0.24, 0.1, 0.7), 0.02, WOOD_DK, WOOD)
        cbox(mb, (s * 0.85, 0.35, 0.18), (0.1, 0.1, 0.4), 0.015, WOOD, WOOD_HI, rot=lambda p: Matrix_rot_x(p, 0.7))
        cbox(mb, (s * 0.85, 0.35, -0.18), (0.1, 0.1, 0.4), 0.015, WOOD, WOOD_HI, rot=lambda p: Matrix_rot_x(p, -0.7))
        cbox(mb, (s * 0.85, 1.95, 0), (0.2, 0.12, 0.2), 0.015, IRON, IRON_HI)
        spike(mb, (s * 0.85, 2.1, 0), (s * 0.85, 2.38, 0), 0.06, IRON_HI)
    cbox(mb, (0, 2.02, 0), (2.0, 0.16, 0.18), 0.02, WOOD, WOOD_HI)
    for x in (-0.5, 0.0, 0.5):
        spike(mb, (x, 2.1, 0), (x, 2.3, 0), 0.04, IRON_HI)
    # диск
    c = V(0, 1.1, 0)
    lathe_disc = MB()
    lathe(lathe_disc, [(0.0, -0.03), (0.6, -0.03), (0.66, 0.0), (0.6, 0.04), (0.2, 0.05), (0.12, 0.09), (0.0, 0.1)], 18, IRON,
          colf=lambda j: {1: IRON_HI, 2: STEEL, 4: IRON_HI, 5: STEEL_HI}.get(j, IRON))
    lathe(lathe_disc, [(0.0, 0.03), (0.6, 0.03), (0.0, 0.03)], 18, IRON_DK, cap0=False, cap1=False) if False else None
    lathe_disc.xform(lambda p: V(p.x, c.y + p.z, -p.y))   # поворот −90° вокруг X: ось диска — к −Z
    mb.v += lathe_disc.v
    off = len(mb.v) - len(lathe_disc.v)
    mb.f += [([i + off for i in f], cols) for f, cols in lathe_disc.f]
    for k in range(12):
        a = 2 * math.pi * k / 12
        d = V(math.sin(a), math.cos(a), 0)
        spike(mb, c + d * 0.62, c + d * 0.82, 0.05, IRON_HI)
    for k in range(6):
        a = 2 * math.pi * k / 6 + 0.3
        p = c + V(0.38 * math.sin(a), 0.38 * math.cos(a), -0.05)
        spike(mb, p, p + V(0, 0, -0.1), 0.03, STEEL_HI, n=4)
    for s in (-1, 1):
        chain(mb, V(s * 0.45, 1.95, 0), V(s * 0.42, 1.62, 0), 4, IRON_HI)
    return mb


def build_gong_mallet():
    mb = MB()
    tube(mb, [V(0, 0, 0), V(0, 0.55, 0)], 0.025, 0.022, WOOD, WOOD_HI, segs=6)
    cbox(mb, (0, 0.62, 0), (0.24, 0.12, 0.12), 0.02, IRON, IRON_HI)
    for s in (-1, 1):
        lathe(mb, [(0.0, 0.0), (0.07, 0.02), (0.07, 0.06), (0.0, 0.07)], 6, LEATH, c=(s * 0.12, 0.62, 0)) if False else \
            cbox(mb, (s * 0.15, 0.62, 0), (0.08, 0.16, 0.16), 0.03, LEATH, LEATH_HI)
    return mb


def Matrix_rot_x(p, a):
    return V(p.x, p.y * math.cos(a) - p.z * math.sin(a), p.y * math.sin(a) + p.z * math.cos(a))


def Matrix_rot_z(p, a):
    return V(p.x * math.cos(a) - p.y * math.sin(a), p.x * math.sin(a) + p.y * math.cos(a), p.z)


def build_pedestal():
    """Низкая каменная тумба (под кубок, корону, меч)."""
    mb = MB()
    cbox(mb, (0, 0.06, 0), (0.62, 0.12, 0.62), 0.03, STN_DK, STN)
    lathe(mb, [(0.22, 0.12), (0.18, 0.2), (0.16, 0.8), (0.2, 0.86), (0.26, 0.92)], 8, STN, phase=math.pi / 8, cap0=False,
          colf=lambda j: STN_HI if j in (1, 3) else STN)
    cbox(mb, (0, 0.95, 0), (0.6, 0.08, 0.6), 0.025, STN, STN_HI)
    for k in range(4):
        a = 2 * math.pi * k / 4 + math.pi / 4
        strip(mb, [V(0.165 * math.sin(a), 0.3, 0.165 * math.cos(a)), V(0.165 * math.sin(a), 0.7, 0.165 * math.cos(a))],
              (math.sin(a), 0, math.cos(a)), 0.02, G_PURP, lift=0.004)
    return mb


# ======================================================================
#                     РЕЛИКВИИ: МЕЧ, ЗЕРКАЛО, КОРОНА, ШЛЕМ, МЕШОЧЕК
# ======================================================================
def build_greatsword():
    """Двуручный проклятый меч: остриём вниз (y = 0), рукоять вверх. Фиолетовые руны вдоль клинка, алый глаз в гарде."""
    mb = MB()
    L, W, T = 1.25, 0.13, 0.03
    # клинок: шестигранное сечение, зубчатая кромка у основания
    half = [(0.0, 0.0), (0.05, 0.12), (W, 0.32), (W * 0.92, 0.7), (W * 1.08, 0.78), (W * 0.95, 0.86), (W * 1.15, 1.02), (W * 1.0, 1.1), (W * 1.2, 1.2), (0.06, L)]
    outline = half + [(-x, y) for x, y in reversed(half)][1:-1]
    front = [V(x, y, 0) for x, y in outline]
    ridge_f = [V(0, y, -T) for y in (0.0, L)]
    for i in range(len(half) - 1):
        for s in (-1, 1):
            a = V(s * half[i][0], half[i][1], 0); b = V(s * half[i + 1][0], half[i + 1][1], 0)
            ra = V(0, half[i][1], -T * min(1.0, half[i][1] / 0.1 + 0.2)); rb = V(0, half[i + 1][1], -T)
            ba = V(0, half[i][1], T * min(1.0, half[i][1] / 0.1 + 0.2)); bb = V(0, half[i + 1][1], T)
            col = STEEL_HI if i % 2 == 0 else STEEL
            f1 = [a, b, rb, ra] if s > 0 else [ra, rb, b, a]
            f2 = [ba, bb, b, a] if s > 0 else [a, b, bb, ba]
            mb.poly(f1, col, V(s * 0.3, 0, -1))
            mb.poly(f2, kmul(col, 0.85), V(s * 0.3, 0, 1))
    mb.poly([V(-0.06, L, 0), V(0.06, L, 0), V(0, L, -T)], STEEL, UP)
    mb.poly([V(0.06, L, 0), V(-0.06, L, 0), V(0, L, T)], STEEL, UP)
    # руны (обе стороны)
    rnd = random.Random(5)
    for zs in (-1, 1):
        z = zs * (T + 0.002)
        pts = [V(rnd.uniform(-0.012, 0.012), 0.1 + i * 0.11, z) for i in range(11)]
        strip(mb, pts, (0, 0, zs), 0.016, G_PURP, lift=0.0)
        for k in range(5):
            y = 0.25 + k * 0.2
            for s in (-1, 1):
                strip(mb, [V(0, y, z), V(s * 0.045, y + 0.05, z), V(s * 0.03, y + 0.1, z)], (0, 0, zs), 0.012, G_PURP_HI, lift=0.0)
    # гарда с рогами и алым глазом
    g = V(0, L + 0.04, 0)
    cbox(mb, g, (0.34, 0.08, 0.09), 0.02, IRON, IRON_HI)
    hull(mb, [g + V(dx, dy, dz) for dx in (-0.09, 0.09) for dy in (-0.1, 0.1) for dz in (-0.06, 0.06)], IRON_HI)
    for s in (-1, 1):
        tube(mb, curve(g + V(s * 0.15, 0, 0), g + V(s * 0.32, 0.02, 0), g + V(s * 0.3, 0.2, 0), n=6), 0.035, 0.006, IRON, IRON_HI, segs=5)
        tube(mb, curve(g + V(s * 0.12, -0.03, 0), g + V(s * 0.22, -0.12, 0), g + V(s * 0.18, -0.22, 0), n=4), 0.025, 0.005, IRON, IRON_HI, segs=5)
    for zs in (-1, 1):
        gem(mb, g + V(0, 0, zs * 0.065), 0.04, G_RED, G(0xff8090))
    # рукоять в коже с обмоткой, навершие-шип
    grip = [g + V(0, 0.05 + 0.33 * t, 0) for t in [i / 8 for i in range(9)]]
    tube(mb, grip, 0.03, 0.03, LEATH_DK, LEATH, segs=6, bands=True)
    p = g + V(0, 0.42, 0)
    lathe(mb, [(0.0, 0.0), (0.05, 0.02), (0.055, 0.06), (0.035, 0.1), (0.0, 0.22)], 6, IRON, c=p, colf=lambda j: IRON_HI if j == 1 else IRON)
    for k in range(4):
        a = 2 * math.pi * k / 4
        spike(mb, p + V(0.05 * math.sin(a), 0.05, 0.05 * math.cos(a)), p + V(0.1 * math.sin(a), 0.08, 0.1 * math.cos(a)), 0.015, IRON_HI, n=4)
    chain(mb, g + V(0.1, 0.0, 0.05), g + V(0.16, -0.32, 0.08), 5, IRON_HI, r=0.022, t=0.006)
    return mb


def build_sword_stone():
    """Каменный постамент, в который воткнут меч."""
    mb = MB()
    rnd = random.Random(9)
    pts = []
    for k in range(9):
        a = 2 * math.pi * k / 9
        r = rnd.uniform(0.36, 0.46)
        pts += [V(r * math.sin(a), 0.0, r * math.cos(a)), V(r * 0.8 * math.sin(a + 0.2), rnd.uniform(0.32, 0.42), r * 0.8 * math.cos(a + 0.2))]
    hull(mb, pts, lambda n: STN_HI if n.y > 0.6 else (STN if n.y > -0.5 else STN_DK))
    for k in range(3):
        a = 2 * math.pi * k / 3 + 0.5
        strip(mb, crack(rnd, (0.03 * math.sin(a), 0.4, 0.03 * math.cos(a)), (0.3 * math.sin(a), 0.33, 0.3 * math.cos(a)), n=3, j=0.03), (0, 1, 0), 0.02, G_PURP, lift=0.008)
    return mb


def build_mirror():
    """Зеркало одержимости: овальная тёмная рама с рогами и костяными лозами, в стекле — фиолетовый водоворот.
    Висит на стене: стекло смотрит на −Z, центр — в начале координат."""
    mb = MB()
    RX, RY = 0.48, 0.66
    n = 24
    ring_pts = [V(RX * math.sin(2 * math.pi * k / n), RY * math.cos(2 * math.pi * k / n), 0) for k in range(n)]
    tube(mb, ring_pts, 0.07, 0.07, IRON, IRON, segs=6, closed=True)
    # стекло: тёмный овал и светящаяся спираль
    mb.poly([V(p.x * 0.97, p.y * 0.97, -0.01) for p in reversed(ring_pts)], C(0x140c22), V(0, 0, -1))
    mb.poly([V(p.x * 0.97, p.y * 0.97, 0.03) for p in ring_pts], IRON_DK, V(0, 0, 1))
    for arm in range(3):
        pts = []
        for i in range(22):
            t = i / 21
            a = arm * 2 * math.pi / 3 + t * 4.2
            r = 0.04 + 0.4 * t
            pts.append(V(r * math.sin(a) * RX / 0.48, r * math.cos(a) * RY / 0.48 * 0.98, -0.014))
        strip(mb, pts, (0, 0, -1), 0.05, G(0x6a30c0) if arm else G(0x9050e0), lift=0.0)
        strip(mb, pts[:12], (0, 0, -1), 0.02, G_PURP_HI, lift=0.003)
    mb.poly([V(0.05 * math.sin(a), 0.05 * math.cos(a), -0.02) for a in [-2 * math.pi * k / 8 for k in range(8)]], G(0xf0d8ff), V(0, 0, -1))
    # рога сверху и костяные лозы по раме
    for s in (-1, 1):
        b = V(s * 0.22, RY - 0.02, 0)
        tube(mb, curve(b, b + V(s * 0.35, 0.18, 0), b + V(s * 0.22, 0.5, -0.05), n=8), 0.06, 0.008, C(0x3a2a2a), C(0xa08068), segs=6)
        b2 = V(s * 0.12, RY + 0.02, 0)
        tube(mb, curve(b2, b2 + V(s * 0.05, 0.15, 0), b2 + V(-s * 0.05, 0.28, -0.03), n=5), 0.03, 0.005, C(0x3a2a2a), C(0xa08068), segs=5)
        vine = [V(s * (RX + 0.07) * math.sin(t), (RY + 0.07) * math.cos(t), -0.05) for t in [0.5 + i * 0.25 for i in range(10)]]
        tube(mb, vine, 0.018, 0.012, BONE_DK, BONE, segs=4)
        for k in (2, 5, 8):
            gem(mb, vine[k] + V(0, 0, -0.02), 0.025, RED_GEM)
    # ручка-хвост снизу
    tube(mb, curve(V(0, -RY - 0.05, 0), V(0.05, -RY - 0.3, -0.02), V(-0.02, -RY - 0.55, 0), n=6), 0.045, 0.03, IRON, IRON_HI, segs=6)
    spike(mb, V(-0.02, -RY - 0.55, 0), V(-0.03, -RY - 0.7, 0), 0.04, IRON_HI)
    gem(mb, V(0, -RY - 0.06, -0.05), 0.035, RED_GEM)
    return mb


def crown_ring(mb, r, y0, h, n, col, hi, gemc):
    lathe(mb, [(r, y0), (r * 1.04, y0 + 0.02), (r * 1.04, y0 + h), (r, y0 + h + 0.01), (r * 0.94, y0 + h), (r * 0.94, y0), (r, y0)], 14, col,
          cap0=False, cap1=False, colf=lambda j: hi if j in (1, 3) else col)
    for k in range(n):
        a = 2 * math.pi * k / n
        tall = 0.16 if k % 2 == 0 else 0.1
        d = V(math.sin(a), 0, math.cos(a))
        t = V(math.cos(a), 0, -math.sin(a))
        base = d * r * 1.02 + V(0, y0 + h, 0)
        hull(mb, [base + t * 0.035, base - t * 0.035, base + t * 0.03 - d * 0.03, base - t * 0.03 - d * 0.03, base + V(0, tall, 0) + d * 0.01], hi)
        if k % 2 == 0:
            gem(mb, d * r * 1.06 + V(0, y0 + h * 0.5, 0), 0.022, gemc)


def build_crown():
    """Корона Владыки: тёмная сталь, шипы чередуются, фиолетовые камни."""
    mb = MB()
    crown_ring(mb, 0.13, 0.0, 0.07, 10, IRON, STEEL, PURP_GEM)
    return mb


def build_helm():
    """Шлем Владыки: купол, личина с прорезью, нащёчники, корона шипов."""
    mb = MB()
    lathe(mb, [(0.165, 0.0), (0.175, 0.12), (0.17, 0.24), (0.14, 0.31), (0.08, 0.35), (0.0, 0.36)], 12, IRON, cap0=False,
          colf=lambda j: STEEL if j in (1, 3) else IRON)
    # личина
    hull(mb, [V(-0.14, 0.02, -0.12), V(0.14, 0.02, -0.12), V(-0.15, 0.24, -0.1), V(0.15, 0.24, -0.1), V(0, 0.25, -0.2), V(0, 0.0, -0.21), V(-0.08, -0.06, -0.14), V(0.08, -0.06, -0.14)], IRON_HI)
    mb.poly([V(-0.11, 0.15, -0.19), V(0.11, 0.15, -0.19), V(0.1, 0.12, -0.2), V(-0.1, 0.12, -0.2)], C(0x08060c), V(0, 0, -1))
    mb.poly([V(-0.018, 0.13, -0.205), V(0.018, 0.13, -0.205), V(0.014, 0.02, -0.21), V(-0.014, 0.02, -0.21)], C(0x08060c), V(0, 0, -1))
    for s in (-1, 1):
        hull(mb, [V(s * 0.17, 0.2, 0.05), V(s * 0.17, 0.2, -0.1), V(s * 0.19, -0.05, -0.08), V(s * 0.17, -0.08, 0.05), V(s * 0.12, -0.08, -0.12)], IRON)
    crown_ring(mb, 0.16, 0.26, 0.05, 12, IRON, STEEL_HI, PURP_GEM)
    return mb


def build_helm_stand():
    """Стойка под доспех: крестовина на ножке."""
    mb = MB()
    cbox(mb, (0, 0.04, 0), (0.5, 0.08, 0.5), 0.02, WOOD_DK, WOOD)
    tube(mb, [V(0, 0.08, 0), V(0, 1.45, 0)], 0.04, 0.035, WOOD, WOOD_HI, segs=6)
    cbox(mb, (0, 1.25, 0), (0.62, 0.08, 0.08), 0.02, WOOD, WOOD_HI)
    lathe(mb, [(0.0, 0.0), (0.12, 0.02), (0.12, 0.05), (0.0, 0.07)], 8, LEATH, c=(0, 1.42, 0))
    return mb


def build_pouch():
    """Кожаный мешочек с кристаллами, ключами и алым камнем на шнурке."""
    mb = MB()
    pts = []
    for k in range(10):
        a = 2 * math.pi * k / 10
        for y, r in ((0.0, 0.08), (0.06, 0.15), (0.16, 0.16), (0.24, 0.13)):
            pts.append(V(r * 1.15 * math.sin(a), y, r * 0.8 * math.cos(a)))
    hull(mb, pts, lambda n: LEATH_HI if n.y > 0.5 else (LEATH if n.y > -0.3 else LEATH_DK))
    # клапан с пряжкой
    hull(mb, [V(-0.14, 0.25, -0.1), V(0.14, 0.25, -0.1), V(-0.12, 0.12, -0.14), V(0.12, 0.12, -0.14), V(-0.13, 0.25, 0.0), V(0.13, 0.25, 0.0)], LEATH_DK)
    cbox(mb, (0, 0.14, -0.145), (0.06, 0.05, 0.01), 0.005, BRZ, BRZ_HI)
    # кристаллы
    for k, (x, z, h, tilt) in enumerate(((-0.05, 0.02, 0.2, -0.3), (0.03, 0.0, 0.26, 0.15), (0.08, 0.04, 0.17, 0.4))):
        b = V(x, 0.2, z)
        tip = b + V(math.sin(tilt) * h, math.cos(tilt) * h, 0)
        spike(mb, b, tip, 0.035, G(0x8a50f0) if k != 1 else G(0xb080ff), n=5)
    # ключи на кольце
    torus(mb, V(0.19, 0.12, -0.04), V(0, 1, 0), V(0, 0, 1), 0.04, 0.006, BRZ, n=10, segs=4)
    for k in range(2):
        a = 0.4 + k * 0.6
        b = V(0.2 + 0.03 * k, 0.08, -0.04)
        tube(mb, [b, b + V(0.02 + 0.03 * k, -0.12, 0)], 0.007, 0.007, BRZ, BRZ_HI, segs=4)
        cbox(mb, b + V(0.025 + 0.03 * k, -0.11, 0), (0.03, 0.015, 0.006), 0.003, BRZ, BRZ_HI)
    gem(mb, V(-0.18, 0.07, -0.05), 0.03, RED_GEM)
    tube(mb, [V(-0.12, 0.22, -0.05), V(-0.18, 0.12, -0.05)], 0.004, 0.004, LEATH_DK, segs=3)
    return mb


# ======================================================================
#                         КУЗНИЦА: НАКОВАЛЬНЯ, МОЛОТ, КЛЕЩИ
# ======================================================================
def build_anvil():
    """Наковальня порчи: тёмное железо, светящиеся рыжие руны и трещины."""
    mb = MB()
    rnd = random.Random(21)
    hull(mb, [V(sx * 0.36, 0.0, sz * 0.26) for sx in (-1, 1) for sz in (-1, 1)] + [V(sx * 0.2, 0.16, sz * 0.14) for sx in (-1, 1) for sz in (-1, 1)], IRON_DK)
    hull(mb, [V(sx * 0.18, 0.14, sz * 0.13) for sx in (-1, 1) for sz in (-1, 1)] + [V(sx * 0.15, 0.48, sz * 0.11) for sx in (-1, 1) for sz in (-1, 1)], IRON)
    top = [V(-0.32, 0.48, -0.16), V(0.32, 0.48, -0.16), V(0.32, 0.48, 0.16), V(-0.32, 0.48, 0.16)]
    hull(mb, top + [V(x, 0.72, z) for x, z in ((-0.36, -0.17), (0.36, -0.17), (0.36, 0.17), (-0.36, 0.17))], lambda n: STEEL_HI if n.y > 0.7 else IRON)
    # рог
    hull(mb, [V(-0.36, 0.72, -0.12), V(-0.36, 0.72, 0.12), V(-0.36, 0.55, 0.0), V(-0.72, 0.68, 0.0), V(-0.36, 0.64, 0.0)], lambda n: STEEL if n.y > 0.5 else IRON)
    # хвост
    hull(mb, [V(0.36, 0.72, -0.12), V(0.36, 0.72, 0.12), V(0.36, 0.6, -0.1), V(0.36, 0.6, 0.1), V(0.5, 0.72, 0.0), V(0.5, 0.66, 0.0)], IRON)
    # руны на боках (знак-«корона» как на референсе)
    for zs in (-1, 1):
        z = zs * 0.172
        pts = [V(-0.18, 0.53, z), V(-0.1, 0.66, z), V(-0.04, 0.56, z), V(0.0, 0.68, z), V(0.04, 0.56, z), V(0.1, 0.66, z), V(0.18, 0.53, z)]
        strip(mb, pts, (0, 0, zs), 0.022, G_ORNG, lift=0.0)
        strip(mb, [V(-0.12, 0.52, z), V(0.12, 0.52, z)], (0, 0, zs), 0.018, G_ORNG_HI, lift=0.0)
        zz = zs * 0.135
        strip(mb, [V(-0.06, 0.2, zz), V(0, 0.32, zz), V(0.06, 0.2, zz)], (0, 0, zs), 0.02, G_ORNG, lift=0.004)
    for a, b in (((-0.3, 0.721, -0.1), (-0.05, 0.721, 0.04)), ((0.1, 0.721, 0.14), (0.3, 0.721, -0.05))):
        strip(mb, crack(rnd, a, b, n=4, j=0.03), (0, 1, 0), 0.018, G_ORNG, lift=0.002)
    return mb


def build_forge_hammer():
    """Шипастый молот: рукоять в обмотке, головка с шипами и алым камнем. Лежит вдоль X."""
    mb = MB()
    tube(mb, [V(-0.32, 0, 0), V(0.28, 0, 0)], 0.022, 0.026, WOOD_DK, WOOD, segs=6, bands=True)
    lathe(mb, [(0.0, 0.0), (0.03, 0.01), (0.035, 0.04), (0.0, 0.05)], 6, IRON_HI, c=(-0.36, 0, 0)) if False else \
        spike(mb, V(-0.32, 0, 0), V(-0.4, 0, 0), 0.03, IRON_HI)
    h = V(0.33, 0, 0)
    cbox(mb, h, (0.12, 0.13, 0.26), 0.02, IRON, IRON_HI)
    for s in (-1, 1):
        cbox(mb, h + V(0, 0, s * 0.14), (0.14, 0.15, 0.04), 0.01, IRON_HI, STEEL)
        spike(mb, h + V(0, 0.06, s * 0.08), h + V(0, 0.16, s * 0.1), 0.025, STEEL_HI, n=4)
        spike(mb, h + V(0, -0.06, s * 0.08), h + V(0, -0.16, s * 0.1), 0.025, STEEL_HI, n=4)
        spike(mb, h + V(s * 0.06, 0, 0), h + V(s * 0.13, 0, 0), 0.02, STEEL_HI, n=4) if s > 0 else None
    gem(mb, h + V(0, 0, -0.165), 0.03, G_RED)
    return mb


def build_tongs():
    """Костяные клещи с раскалённой заготовкой клинка. Лежат вдоль X."""
    mb = MB()
    for s in (-1, 1):
        pts = [V(-0.3, 0, s * 0.05), V(-0.05, 0.0, s * 0.012), V(0.05, 0.0, -s * 0.012), V(0.14, 0.0, -s * 0.03)]
        tube(mb, pts, 0.014, 0.01, BONE_DK, BONE_HI, segs=5)
        for k in range(3):
            p = V(-0.25 + k * 0.08, 0, s * (0.045 - k * 0.01))
            spike(mb, p, p + V(0.0, 0.03, s * 0.03), 0.01, BONE, n=4)
    torus(mb, V(0, 0, 0), V(0, 0, 1), V(1, 0, 0), 0.018, 0.008, BRZ, n=8, segs=4)
    # заготовка
    hull(mb, [V(0.12, -0.008, -0.02), V(0.12, 0.008, -0.02), V(0.12, -0.008, 0.02), V(0.12, 0.008, 0.02), V(0.42, 0.0, 0.0), V(0.38, 0.004, 0.03), V(0.38, -0.004, 0.03)],
         lambda n: G_ORNG_HI if n.y > 0.3 else G_ORNG)
    return mb


# ======================================================================
#                ПОДВАЛ: КОТЁЛ ДУШ, КЛЕТКА, КОЛЕСО, ЖАРОВНЯ, КЛЕЙМО, КЛЮЧИ
# ======================================================================
def build_crucible():
    """Котёл извлечения душ: на когтистых лапах, руны по борту, фиолетовое пламя, перегонный колпак и цепи."""
    mb = MB()
    prof = [(0.0, 0.22), (0.3, 0.24), (0.5, 0.36), (0.58, 0.55), (0.56, 0.76), (0.5, 0.86), (0.53, 0.9), (0.53, 0.94), (0.47, 0.94), (0.44, 0.84), (0.0, 0.8)]
    lathe(mb, prof, 14, IRON, colf=lambda j: {2: IRON_HI, 5: IRON_HI, 6: STEEL, 7: IRON_DK, 8: C(0x3a1858)}.get(j, IRON))
    mb.poly([V(0.44 * math.sin(a), 0.845, 0.44 * math.cos(a)) for a in [2 * math.pi * k / 14 for k in range(14)]], G(0x7a30d0), UP)
    # лапы
    for k in range(3):
        a = 2 * math.pi * k / 3 + math.pi / 3
        d = V(math.sin(a), 0, math.cos(a))
        tube(mb, curve(d * 0.38 + V(0, 0.4, 0), d * 0.55 + V(0, 0.2, 0), d * 0.5 + V(0, 0.0, 0), n=4), 0.07, 0.05, IRON, IRON_HI, segs=5)
        for e in (-1, 0, 1):
            t = V(math.cos(a), 0, -math.sin(a))
            spike(mb, d * 0.5 + V(0, 0.03, 0), d * 0.62 + t * (0.06 * e) + V(0, 0.0, 0), 0.025, IRON_HI, n=4)
    # руны-ромбы по борту
    for k in range(10):
        a = 2 * math.pi * k / 10
        d = V(math.sin(a), 0, math.cos(a)); t = V(math.cos(a), 0, -math.sin(a))
        c = d * 0.585 + V(0, 0.62, 0)
        mb.poly([c + V(0, 0.05, 0), c - t * 0.03, c - V(0, 0.05, 0), c + t * 0.03], G_PURP, d)
    # кольца-ручки
    for s in (-1, 1):
        torus(mb, V(s * 0.6, 0.8, 0), V(0, 1, 0), V(0, 0, 1), 0.09, 0.014, IRON_HI, n=10, segs=4)
    # пламя
    rnd = random.Random(3)
    for k in range(7):
        a = 2 * math.pi * k / 7
        b = V(0.25 * math.sin(a), 0.85, 0.25 * math.cos(a))
        spike(mb, b, b + V(rnd.uniform(-0.05, 0.05), rnd.uniform(0.3, 0.55), rnd.uniform(-0.05, 0.05)), 0.09, G_PURP if k % 2 else G(0xc070ff), n=5)
    spike(mb, V(0, 0.85, 0), V(0, 1.5, 0), 0.16, G(0xd8a0ff), n=6)
    # перегонный колпак на цепях и трубка к колбе
    lathe(mb, [(0.0, 1.95), (0.08, 1.9), (0.14, 1.72), (0.3, 1.55), (0.32, 1.5), (0.0, 1.5)], 10, IRON, cap1=False, colf=lambda j: IRON_HI if j == 3 else IRON)
    for k in range(3):
        a = 2 * math.pi * k / 3
        chain(mb, V(0.3 * math.sin(a), 1.52, 0.3 * math.cos(a)), V(0.5 * math.sin(a), 0.92, 0.5 * math.cos(a)), 6, IRON_HI, r=0.03, t=0.007)
    tube(mb, curve(V(0.0, 1.95, 0), V(0.4, 2.15, 0), V(0.75, 1.35, 0), n=8), 0.025, 0.018, BRZ, BRZ_HI, segs=5)
    # колба на штативе
    cbox(mb, (0.82, 0.55, 0), (0.06, 1.1, 0.06), 0.01, IRON, IRON_HI)
    cbox(mb, (0.82, 0.03, 0), (0.3, 0.06, 0.3), 0.01, IRON_DK, IRON)
    lathe(mb, [(0.0, 1.05), (0.12, 1.08), (0.16, 1.18), (0.12, 1.28), (0.03, 1.32), (0.03, 1.4)], 10, C(0xb8a8d8), c=(0.75, 0, 0), cap1=False,
          colf=lambda j: G(0x9a50f0) if j < 2 else C(0xc8b8e8))
    chain(mb, V(-0.6, 0.85, 0), V(-0.75, 0.05, 0.1), 7, IRON_HI, r=0.035, t=0.008)
    return mb


def build_flask(kind):
    """Склянка с зельем: kind 0 — фиолетовое, 1 — бирюзовое. Пробка."""
    mb = MB()
    liq = G(0x9a50f0) if kind == 0 else G_TEAL
    glass = C(0xc0b4dc) if kind == 0 else C(0xb4dcd4)
    prof = [(0.0, 0.0), (0.06, 0.005), (0.075, 0.06), (0.06, 0.12), (0.025, 0.15), (0.025, 0.2)] if kind == 0 else \
        [(0.0, 0.0), (0.09, 0.005), (0.1, 0.07), (0.075, 0.13), (0.03, 0.17), (0.03, 0.22)]
    lathe(mb, prof, 10, glass, cap1=False, colf=lambda j: liq if j < 2 else glass)
    lathe(mb, [(0.0, prof[-1][1] - 0.02), (0.03, prof[-1][1] - 0.02), (0.033, prof[-1][1] + 0.04), (0.0, prof[-1][1] + 0.05)], 6, WOOD, cap0=False)
    return mb


def build_cage():
    """Подвесная клетка: прутья по кругу, купол, шипы по низу, ворот-рукоять, цепь вверх."""
    mb = MB()
    R, H = 0.6, 1.7
    for k in range(14):
        a = 2 * math.pi * k / 14
        d = V(math.sin(a), 0, math.cos(a))
        tube(mb, [d * R + V(0, 0.12, 0), d * R + V(0, H, 0), d * (R * 0.55) + V(0, H + 0.35, 0), V(0, H + 0.45, 0)], 0.018, 0.018, IRON, IRON_HI, segs=4, cap1=False)
        if k % 2 == 0:
            spike(mb, d * R + V(0, 0.12, 0), d * (R + 0.04) + V(0, -0.12, 0), 0.03, IRON_HI, n=4)
    for y in (0.12, 0.9, H):
        torus(mb, V(0, y, 0), V(1, 0, 0), V(0, 0, 1), R, 0.03, IRON_HI if y != 0.9 else IRON, n=16, segs=4)
    lathe(mb, [(0.0, 0.1), (R, 0.1), (R, 0.14), (0.0, 0.14)], 14, IRON_DK) if False else \
        lathe(mb, [(R * 0.98, 0.1), (R * 0.98, 0.14)], 14, IRON_DK, cap0=True, cap1=True)
    torus(mb, V(0, H + 0.55, 0), V(1, 0, 0), V(0, 1, 0), 0.08, 0.02, IRON_HI, n=10, segs=4)
    chain(mb, V(0, H + 0.62, 0), V(0, H + 1.4, 0), 6, IRON_HI, r=0.04, t=0.01)
    # ворот
    tube(mb, [V(R, 0.95, 0), V(R + 0.2, 0.95, 0)], 0.025, 0.025, IRON, segs=5)
    tube(mb, [V(R + 0.2, 0.95, 0), V(R + 0.2, 0.75, 0.0), V(R + 0.3, 0.75, 0.0)], 0.018, 0.018, IRON_HI, segs=4)
    return mb


def build_wheel():
    """Колесо дознания на А-образной раме. Колесо вращается вокруг оси X; рама — отдельно (prop_wheel_frame)."""
    mb = MB()
    R = 0.78
    torus(mb, V(0, 0, 0), V(0, 1, 0), V(0, 0, 1), R, 0.05, IRON, n=20, segs=5)
    torus(mb, V(0, 0, 0), V(0, 1, 0), V(0, 0, 1), 0.16, 0.04, IRON_HI, n=10, segs=4)
    for k in range(8):
        a = 2 * math.pi * k / 8
        d = V(0, math.cos(a), math.sin(a))
        tube(mb, [d * 0.16, d * R], 0.03, 0.025, WOOD, WOOD_HI, segs=4)
        spike(mb, d * (R + 0.03), d * (R + 0.2), 0.04, STEEL_HI, n=4)
        if k % 2 == 0:
            tube(mb, [d * (R + 0.02), d * (R + 0.02) + V(0.18, 0, 0)], 0.02, 0.02, WOOD_HI, segs=4)
    lathe(mb, [(0.0, -0.12), (0.08, -0.12), (0.08, 0.12), (0.0, 0.12)], 8, IRON_DK) if False else \
        tube(mb, [V(-0.16, 0, 0), V(0.16, 0, 0)], 0.07, 0.07, IRON_DK, segs=8)
    return mb


def build_wheel_frame():
    mb = MB()
    for s in (-1, 1):
        x = s * 0.22
        for e in (-1, 1):
            tube(mb, [V(x, 0.0, e * 0.55), V(x, 1.18, 0)], 0.05, 0.045, WOOD, WOOD_HI, segs=5)
        cbox(mb, (x, 0.04, 0), (0.12, 0.08, 1.3), 0.015, WOOD_DK, WOOD)
        cbox(mb, (x, 0.5, 0), (0.08, 0.07, 0.75), 0.015, WOOD, WOOD_HI)
        cbox(mb, (x, 1.18, 0), (0.12, 0.14, 0.14), 0.02, IRON, IRON_HI)
    return mb


def build_coal_brazier():
    """Жаровня с углями: чаша на трёх ногах, руны по борту, угли светятся."""
    mb = MB()
    prof = [(0.0, 0.42), (0.18, 0.43), (0.32, 0.52), (0.38, 0.66), (0.4, 0.7), (0.35, 0.7), (0.0, 0.6)]
    lathe(mb, prof, 12, IRON, colf=lambda j: {2: IRON_HI, 3: STEEL, 4: IRON_DK, 5: G_ORNG}.get(j, IRON))
    for k in range(3):
        a = 2 * math.pi * k / 3
        d = V(math.sin(a), 0, math.cos(a))
        tube(mb, curve(d * 0.2 + V(0, 0.45, 0), d * 0.42 + V(0, 0.25, 0), d * 0.36 + V(0, 0.0, 0), n=4), 0.035, 0.03, IRON, IRON_HI, segs=5)
    for k in range(8):
        a = 2 * math.pi * k / 8
        d = V(math.sin(a), 0, math.cos(a)); t = V(math.cos(a), 0, -math.sin(a))
        c = d * 0.355 + V(0, 0.6, 0)
        mb.poly([c + V(0, 0.035, 0) + d * 0.005, c - t * 0.025 + d * 0.01, c - V(0, 0.035, 0) + d * 0.015, c + t * 0.025 + d * 0.01], G_ORNG, d)
    rnd = random.Random(8)
    for k in range(9):
        a = 2 * math.pi * k / 9
        r = 0.18 if k % 3 else 0.06
        c = V(r * math.sin(a), 0.66, r * math.cos(a))
        hull(mb, [c + V(rnd.uniform(-0.07, 0.07), rnd.uniform(0, 0.06), rnd.uniform(-0.07, 0.07)) for _ in range(6)] + [c + V(0, 0.08, 0)],
             lambda n: G_ORNG_HI if n.y > 0.5 else G_ORNG)
    return mb


def build_branding_iron():
    """Клеймо покорности: длинный прут, рукоять в коже, кольцо с цепью; на конце — раскалённый шипастый знак. Вдоль X."""
    mb = MB()
    tube(mb, [V(-0.45, 0, 0), V(0.38, 0, 0)], 0.016, 0.016, IRON, IRON_HI, segs=5)
    tube(mb, [V(-0.45, 0, 0), V(-0.15, 0, 0)], 0.03, 0.03, LEATH_DK, LEATH, segs=6, bands=True)
    torus(mb, V(-0.5, 0, 0), V(1, 0, 0), V(0, 1, 0), 0.04, 0.01, IRON_HI, n=10, segs=4)
    chain(mb, V(-0.54, 0, 0), V(-0.62, -0.25, 0.05), 4, IRON_HI, r=0.022, t=0.006)
    # знак: «корона» шипов, раскалён
    c = V(0.44, 0, 0)
    for k in range(5):
        a = -0.9 + k * 0.45
        d = V(0, math.cos(a), math.sin(a))
        spike(mb, c + d * 0.02, c + d * (0.12 if k % 2 == 0 else 0.08), 0.022, G_ORNG_HI if k == 2 else G_ORNG, n=4)
    hull(mb, [c + V(dx, dy, dz) for dx in (-0.02, 0.02) for dy in (-0.05, 0.03) for dz in (-0.07, 0.07)], G_ORNG)
    return mb


def build_keys():
    """Связка ключей на кольце (висит: кольцо сверху)."""
    mb = MB()
    torus(mb, V(0, 0.0, 0), V(1, 0, 0), V(0, 1, 0), 0.05, 0.007, BRZ, n=12, segs=4)
    for k, (dx, ln) in enumerate(((-0.025, 0.16), (0.0, 0.2), (0.03, 0.14))):
        top = V(dx, -0.05, 0.003 * k)
        torus(mb, top + V(0, -0.02, 0), V(1, 0, 0), V(0, 1, 0), 0.018, 0.005, BRZ_HI, n=8, segs=3)
        tube(mb, [top + V(0, -0.04, 0), top + V(0, -0.04 - ln, 0)], 0.006, 0.006, BRZ, BRZ_HI, segs=4)
        cbox(mb, top + V(0.012, -0.04 - ln + 0.015, 0), (0.025, 0.012, 0.005), 0.002, BRZ, BRZ_HI)
        cbox(mb, top + V(0.01, -0.04 - ln + 0.04, 0), (0.02, 0.01, 0.005), 0.002, BRZ, BRZ_HI)
    return mb


# ======================================================================
#              СОВЕТ: РОГ, КНИГА, ПЕРО, СТОЛ-КАРТА И ЕГО ПРЕДМЕТЫ
# ======================================================================
def build_war_horn():
    """Боевой рог: изогнутый бивень, железные обручи с черепами, кожаный ремень. Вдоль X, раструб к +X."""
    mb = MB()
    pts = curve(V(-0.42, 0.1, 0), V(-0.1, -0.12, 0), V(0.4, 0.05, 0), n=12)
    tube(mb, pts, 0.025, 0.14, BONE_DK, BONE_HI, segs=10, bands=False, cap1=False)
    mb.poly(list(reversed(circle_pts(pts[-1], V(0, 1, 0), V(0, 0, 1), 0.12, 10))), C(0x2a1e14), V(1, 0, 0))
    for k, i in enumerate((4, 7, 10)):
        p = pts[i]
        T = (pts[i + 1] - pts[i - 1]).normalized()
        r = 0.025 + (0.14 - 0.025) * (i / 12) ** 0.9 + 0.012
        U = T.cross(V(0, 0, 1)).normalized(); W = T.cross(U)
        torus(mb, p, U, W, r, 0.018, IRON, n=12, segs=4)
        sk = p + U * (r + 0.03)
        hull(mb, [sk + V(dx, dy, dz) for dx in (-0.03, 0.03) for dy in (-0.025, 0.035) for dz in (-0.03, 0.03)], BONE_HI)
        mb.poly([sk + V(-0.02, 0.01, -0.032), sk + V(-0.005, 0.01, -0.032), sk + V(-0.012, 0.025, -0.032)], C(0x101010), V(0, 0, -1))
        mb.poly([sk + V(0.005, 0.01, -0.032), sk + V(0.02, 0.01, -0.032), sk + V(0.012, 0.025, -0.032)], C(0x101010), V(0, 0, -1))
    strap = curve(pts[3] + V(0, -0.03, 0), V(0.0, -0.45, 0.02), pts[10] + V(0, -0.1, 0), n=8)
    tube(mb, strap, 0.012, 0.012, LEATH, LEATH_HI, segs=4)
    return mb


def build_ledger():
    """Книга бесславия: кожаный переплёт с мордой демона, железные уголки, страницы, закладка."""
    mb = MB()
    W_, D_, H_ = 0.5, 0.66, 0.13
    cbox(mb, (0, H_ / 2, 0), (W_ - 0.03, H_ - 0.04, D_ - 0.03), 0.01, PAPER, C(0xf0e4c4))
    cbox(mb, (0, 0.012, 0), (W_, 0.024, D_), 0.008, LEATH, LEATH_HI)
    cbox(mb, (0, H_ - 0.012, 0), (W_, 0.024, D_), 0.008, LEATH, LEATH_HI)
    cbox(mb, (-W_ / 2 + 0.012, H_ / 2, 0), (0.03, H_, D_), 0.01, LEATH_DK, LEATH)
    # морда демона на обложке
    c = V(0.02, H_, -0.02)
    hull(mb, [c + V(dx, 0, dz) for dx, dz in ((-0.1, -0.1), (0.1, -0.1), (0.12, 0.05), (-0.12, 0.05), (0, 0.14), (0, -0.16))] + [c + V(0, 0.025, 0)], LEATH_HI)
    for s in (-1, 1):
        tube(mb, curve(c + V(s * 0.08, 0.01, 0.06), c + V(s * 0.16, 0.015, 0.1), c + V(s * 0.14, 0.012, 0.2), n=4), 0.015, 0.004, LEATH_DK, LEATH, segs=4)
        mb.poly([c + V(s * 0.03, 0.028, -0.01), c + V(s * 0.07, 0.028, -0.01), c + V(s * 0.05, 0.028, 0.02)] if s < 0 else
                [c + V(s * 0.07, 0.028, -0.01), c + V(s * 0.03, 0.028, -0.01), c + V(s * 0.05, 0.028, 0.02)], C(0x200a0a), UP)
    # уголки
    for sx in (-1, 1):
        for sz in (-1, 1):
            hull(mb, [V(sx * W_ / 2 + dx, y, sz * D_ / 2 + dz) for y in (0.0, H_) for dx, dz in ((0, 0), (-sx * 0.08, 0), (0, -sz * 0.08))], IRON_HI)
    # закладка
    mb.poly([V(0.1, 0.06, D_ / 2 + 0.002), V(0.14, 0.06, D_ / 2 + 0.002), V(0.14, -0.08, D_ / 2 + 0.1), V(0.1, -0.08, D_ / 2 + 0.1)], C(0x6a2a9a), V(0, 0, 1))
    return mb


def build_quill_ink():
    """Чернильница (тёмное стекло с фиолетовой руной) и чёрное перо с фиолетовыми прожилками."""
    mb = MB()
    lathe(mb, [(0.0, 0.0), (0.07, 0.0), (0.08, 0.03), (0.07, 0.08), (0.035, 0.1), (0.035, 0.12), (0.03, 0.125)], 10, C(0x1c1426), cap1=False,
          colf=lambda j: C(0x2c2236) if j == 2 else C(0x1c1426))
    mb.poly([V(0.03 * math.sin(a), 0.122, 0.03 * math.cos(a)) for a in [2 * math.pi * k / 8 for k in range(8)]], C(0x08040c), UP)
    for k in range(3):
        a = 2 * math.pi * k / 3
        d = V(math.sin(a), 0, math.cos(a)); t = V(math.cos(a), 0, -math.sin(a))
        c = d * 0.081 + V(0, 0.045, 0)
        strip(mb, [c - t * 0.015 + V(0, 0.015, 0), c, c + t * 0.015 + V(0, 0.015, 0)], d, 0.008, G_PURP, lift=0.002)
    # перо
    base = V(0, 0.06, 0)
    tip = V(0.12, 0.5, 0.05)
    tube(mb, [base, tip], 0.005, 0.003, C(0x1a1a1a), segs=4)
    d = (tip - base).normalized()
    side = d.cross(V(0, 0, 1)).normalized()
    for i in range(10):
        t = 0.25 + i * 0.075
        p = base.lerp(tip, t)
        w = 0.05 * math.sin(math.pi * (t - 0.2) / 0.8)
        for s in (-1, 1):
            q = p + side * (s * w) + d * 0.04
            mb.poly([p, q, p + d * 0.07] if s > 0 else [p + d * 0.07, q, p], C(0x1e1a26) if i % 2 else C(0x2e2838), V(0, 0, -1))
            mb.poly([p + d * 0.07, q, p] if s > 0 else [p, q, p + d * 0.07], C(0x16121c), V(0, 0, 1))
        if i % 3 == 1:
            strip(mb, [p, p + side * 0.035 + d * 0.03], (0, 0, -1), 0.006, G_PURP, lift=0.003)
    return mb


def build_war_table():
    """Круглый каменный стол совета: толстый обод с рунами и железными скобами, тумба с жаровнями в нишах.
    Верх стола — y 1.0; карту кладёт игра (court.gd)."""
    mb = MB()
    rnd = random.Random(31)
    R0, R1, TOP = 1.25, 1.62, 1.0
    # столешница внутри обода (под карту)
    lathe(mb, [(0.0, TOP - 0.02), (R0, TOP - 0.02)], 24, STN_DK, cap0=False, cap1=False) if False else \
        mb.poly([V(R0 * math.sin(a), TOP - 0.015, R0 * math.cos(a)) for a in [-2 * math.pi * k / 24 for k in range(24)]], C(0x3a3440), UP)
    # обод: 12 каменных сегментов с рунами
    nseg = 12
    for k in range(nseg):
        a0 = 2 * math.pi * k / nseg + 0.01; a1 = 2 * math.pi * (k + 1) / nseg - 0.01
        pts = []
        for a in (a0, a1):
            for r in (R0, R1):
                for y in (TOP - 0.26, TOP + 0.06):
                    pts.append(V(r * math.sin(a), y, r * math.cos(a)))
        am = (a0 + a1) / 2
        pts.append(V((R0 + R1) / 2 * math.sin(am), TOP + 0.08, (R0 + R1) / 2 * math.cos(am)))
        kk = rnd.uniform(0.9, 1.08)
        hull(mb, pts, lambda n, kk=kk: kmul(STN_HI, kk) if n.y > 0.6 else (kmul(STN, kk) if n.y > -0.6 else STN_DK))
        # руны: сверху и на внешнем боку
        for j in range(2):
            a = a0 + (a1 - a0) * (0.3 + 0.4 * j)
            d = V(math.sin(a), 0, math.cos(a)); t = V(math.cos(a), 0, -math.sin(a))
            cc = d * ((R0 + R1) / 2) + V(0, TOP + 0.075, 0)
            glyph(mb, GLYPHS[(k * 2 + j) % len(GLYPHS)], lambda p, cc=cc, d=d, t=t: cc + t * ((p.x - 0.25) * 0.16) - d * ((p.y - 0.5) * 0.16), 0.018, C(0x24222a), UP)
            co = d * (R1 + 0.004) + V(0, TOP - 0.1, 0)
            glyph(mb, GLYPHS[(k * 3 + j) % len(GLYPHS)], lambda p, co=co, t=t: co + t * ((p.x - 0.25) * 0.14) + V(0, (p.y - 0.5) * 0.14, 0), 0.016, C(0x26242c), d)
    # железные скобы
    for k in range(8):
        a = 2 * math.pi * k / 8 + math.pi / 8
        d = V(math.sin(a), 0, math.cos(a)); t = V(math.cos(a), 0, -math.sin(a))
        c = d * ((R0 + R1) / 2)
        hull(mb, [c + t * e * 0.08 + d * r + V(0, y, 0) for e in (-1, 1) for r in (-0.21, 0.21) for y in (TOP + 0.05, TOP + 0.09)], IRON)
        hull(mb, [d * (R1 + 0.02) + t * e * 0.08 + V(0, y, 0) for e in (-1, 1) for y in (TOP - 0.24, TOP + 0.09)] + [d * (R1 - 0.01) + t * e * 0.08 + V(0, y, 0) for e in (-1, 1) for y in (TOP - 0.24, TOP + 0.09)], IRON_HI)
        gem(mb, d * (R1 + 0.04) + V(0, TOP - 0.05, 0), 0.025, IRON_HI) if False else None
    # тумба
    lathe(mb, [(0.95, 0.0), (0.95, 0.14), (0.78, 0.18), (0.7, 0.7), (0.85, TOP - 0.26)], 12, STN, phase=math.pi / 12, cap1=False,
          colf=lambda j: STN_HI if j in (1, 3) else STN)
    cbox(mb, (0, 0.07, 0), (2.1, 0.14, 1.2), 0.03, STN_DK, STN) if False else None
    # ниши с жаровнями (две — к игроку, как на референсе)
    for a in (-0.55, 0.55):
        d = V(math.sin(a), 0, -math.cos(a))
        t = V(math.cos(a), 0, math.sin(a))
        c = d * 0.72 + V(0, 0.42, 0)
        mb.poly([c - t * 0.2 - V(0, 0.2, 0) + d * 0.02, c + t * 0.2 - V(0, 0.2, 0) + d * 0.02, c + t * 0.2 + V(0, 0.16, 0) + d * 0.02, c + V(0, 0.28, 0) + d * 0.02,
                 c - t * 0.2 + V(0, 0.16, 0) + d * 0.02], C(0x120e16), d)
        bowl = c + d * 0.08 - V(0, 0.1, 0)
        for e in (-1, 1):
            tube(mb, [bowl + t * (e * 0.1), bowl + t * (e * 0.12) + V(0, 0.14, 0) + d * 0.04], 0.012, 0.012, IRON_HI, segs=4)
        for e in range(5):
            spike(mb, bowl + t * ((e - 2) * 0.04) + V(0, 0.05, 0), bowl + t * ((e - 2) * 0.05) + V(0, 0.18 + 0.04 * (e % 2), 0) + d * 0.02, 0.03,
                  G_ORNG if e % 2 else G(0xff9a30), n=4)
    return mb


def build_cmd_dagger():
    """Кинжал приказа: втыкается в карту. Остриём вниз (y = 0), черепок-навершие, алые руны."""
    mb = MB()
    L = 0.34
    half = [(0.0, 0.0), (0.03, 0.08), (0.04, 0.2), (0.032, L)]
    for i in range(len(half) - 1):
        for s in (-1, 1):
            a = V(s * half[i][0], half[i][1], 0); b = V(s * half[i + 1][0], half[i + 1][1], 0)
            for zs in (-1, 1):
                ra = V(0, half[i][1], zs * 0.008); rb = V(0, half[i + 1][1], zs * 0.008)
                f = [a, b, rb, ra]
                if (s > 0) != (zs < 0):
                    f = list(reversed(f))
                mb.poly(f, C(0x2a2032) if zs < 0 else C(0x221a2a), V(s * 0.3, 0, zs))
    for zs in (-1, 1):
        strip(mb, [V(0, 0.05, zs * 0.0085), V(0.01, 0.12, zs * 0.0085), V(-0.01, 0.2, zs * 0.0085), V(0, 0.3, zs * 0.0085)], (0, 0, zs), 0.008, G_RED, lift=0.0)
    g = V(0, L, 0)
    for s in (-1, 1):
        tube(mb, curve(g, g + V(s * 0.08, 0.0, 0), g + V(s * 0.09, 0.06, 0), n=4), 0.012, 0.003, IRON, IRON_HI, segs=4)
    tube(mb, [g + V(0, 0.0, 0), g + V(0, 0.1, 0)], 0.012, 0.012, C(0x4a1a2a), C(0x6a2a3a), segs=5, bands=True)
    sk = g + V(0, 0.13, 0)
    hull(mb, [sk + V(dx, dy, dz) for dx in (-0.025, 0.025) for dy in (-0.02, 0.025) for dz in (-0.022, 0.022)], BONE_HI)
    for e in (-1, 1):
        mb.poly([sk + V(e * 0.014 - 0.006, 0.0, -0.023), sk + V(e * 0.014 + 0.006, 0.0, -0.023), sk + V(e * 0.014, 0.01, -0.023)], G_RED, V(0, 0, -1))
    return mb


def figure(kind):
    """Фигурка на подставке (около 0.12 м): 0 — скелет, 1 — гоблин, 2 — орк, 3 — тролль, 4 — рыцарь-герой."""
    mb = MB()
    base_col = (C(0x3a3440), C(0x5a4030), C(0x5a4030), C(0x3a3440), C(0x7a6a50))[kind]
    lathe(mb, [(0.0, 0.0), (0.03, 0.0), (0.032, 0.012), (0.0, 0.012)], 10, base_col)
    body, head, sz = {
        0: (C(0xd8d0c0), C(0xe8e0d0), 1.0),
        1: (C(0x6a8a3a), C(0x7aa04a), 0.85),
        2: (C(0x4a6a3a), C(0x5a7a44), 1.15),
        3: (C(0x5a6a5a), C(0x6a7a68), 1.3),
        4: (C(0x9aa0b8), C(0xe8c8a0), 1.05),
    }[kind]
    k = sz
    lathe(mb, [(0.0, 0.012), (0.02 * k, 0.014), (0.022 * k, 0.05 * k), (0.016 * k, 0.075 * k), (0.0, 0.08 * k)], 6, body,
          colf=lambda j: kmul(body, 0.8) if j == 0 else body)
    gem(mb, (0, 0.092 * k, 0), 0.016 * k, head, kmul(head, 1.2), h=0.03 * k)
    if kind in (1, 3):
        for s in (-1, 1):
            spike(mb, V(s * 0.012 * k, 0.095 * k, 0), V(s * 0.03 * k, 0.1 * k, 0), 0.005 * k, head, n=3)
    # оружие
    wcol = C(0xb0b0c0) if kind != 3 else WOOD
    tube(mb, [V(0.022 * k, 0.03 * k, -0.005), V(0.03 * k, 0.11 * k, -0.01)], 0.003 * k, 0.003 * k, wcol, segs=3)
    if kind == 4:
        cbox(mb, (-0.022 * k, 0.05 * k, -0.01), (0.006, 0.04 * k, 0.03 * k), 0.002, C(0x3050a0), C(0xd0b060))
    if kind == 2:
        cbox(mb, (0.03 * k, 0.11 * k, -0.01), (0.025 * k, 0.02 * k, 0.005), 0.002, STEEL, STEEL_HI)
    return mb


def build_hourglass():
    """Песочные часы с черепом наверху: бронзовые стойки, стеклянные колбы с фиолетовым песком."""
    mb = MB()
    for y in (0.0, 0.26):
        lathe(mb, [(0.0, y), (0.09, y), (0.095, y + 0.015), (0.09, y + 0.03), (0.0, y + 0.03)], 8, BRZ, colf=lambda j: BRZ_HI if j == 1 else BRZ)
    for k in range(3):
        a = 2 * math.pi * k / 3
        tube(mb, [V(0.075 * math.sin(a), 0.03, 0.075 * math.cos(a)), V(0.075 * math.sin(a), 0.26, 0.075 * math.cos(a))], 0.008, 0.008, BRZ, BRZ_HI, segs=4)
    lathe(mb, [(0.0, 0.03), (0.05, 0.035), (0.055, 0.08), (0.012, 0.145), (0.055, 0.21), (0.05, 0.255), (0.0, 0.26)], 10, C(0xc0b8d8),
          colf=lambda j: G(0x9a50f0) if j < 2 else (C(0xd0c8e4) if j < 4 else (G(0x9a50f0) if j == 4 else C(0xd0c8e4))))
    sk = V(0, 0.33, 0)
    hull(mb, [sk + V(dx, dy, dz) for dx in (-0.045, 0.045) for dy in (-0.03, 0.04) for dz in (-0.04, 0.04)], BRZ_HI)
    for s in (-1, 1):
        tube(mb, curve(sk + V(s * 0.04, 0.02, 0), sk + V(s * 0.09, 0.04, 0), sk + V(s * 0.08, 0.1, 0), n=4), 0.012, 0.003, BRZ, BRZ_HI, segs=4)
        mb.poly([sk + V(s * 0.02 - 0.01, 0.0, -0.041), sk + V(s * 0.02 + 0.01, 0.0, -0.041), sk + V(s * 0.02, 0.015, -0.041)], C(0x201008), V(0, 0, -1))
    return mb


def build_compass():
    """Компас: золотой корпус с кольцом, стрелка красно-синяя."""
    mb = MB()
    lathe(mb, [(0.0, 0.0), (0.07, 0.0), (0.075, 0.015), (0.07, 0.025), (0.06, 0.022), (0.0, 0.02)], 14, GOLDC, colf=lambda j: GOLD_HI if j in (1, 2) else (C(0xe8e0c8) if j == 4 else GOLDC))
    torus(mb, V(0, 0.012, -0.095), V(1, 0, 0), V(0, 1, 0), 0.022, 0.006, GOLD_HI, n=8, segs=4)
    mb.poly([V(0, 0.024, -0.055), V(0.008, 0.024, 0), V(-0.008, 0.024, 0)], C(0xc02020), UP)
    mb.poly([V(0, 0.024, 0.055), V(-0.008, 0.024, 0), V(0.008, 0.024, 0)], C(0x2040a0), UP)
    return mb


def build_seal(kind):
    """Печать: 0 — тёмная (железо), 1 — зелёная. Ручка-шар, шейка, рабочий торец с гербом."""
    mb = MB()
    col, hi = (IRON, IRON_HI) if kind == 0 else (C(0x1e5a3a), C(0x3a8a5a))
    lathe(mb, [(0.0, 0.0), (0.045, 0.0), (0.05, 0.01), (0.045, 0.03), (0.02, 0.05), (0.016, 0.1), (0.03, 0.12), (0.032, 0.14), (0.0, 0.16)], 10, col,
          colf=lambda j: hi if j in (1, 6) else col)
    glyph(mb, GLYPHS[2 + kind], lambda p: V((p.x - 0.25) * 0.05, -0.001, (p.y - 0.5) * 0.05), 0.007, hi, V(0, -1, 0))
    return mb


# ======================================================================
BUILD = [
    ("prop_chalice", build_chalice, None),
    ("prop_gong", build_gong, None),
    ("prop_gong_mallet", build_gong_mallet, None),
    ("prop_pedestal", build_pedestal, None),
    ("prop_greatsword", build_greatsword, None),
    ("prop_sword_stone", build_sword_stone, None),
    ("prop_mirror", build_mirror, None),
    ("prop_crown", build_crown, None),
    ("prop_helm", build_helm, None),
    ("prop_helm_stand", build_helm_stand, None),
    ("prop_pouch", build_pouch, None),
    ("prop_anvil", build_anvil, None),
    ("prop_forge_hammer", build_forge_hammer, None),
    ("prop_tongs", build_tongs, None),
    ("prop_crucible", build_crucible, None),
    ("prop_flask_0", lambda: build_flask(0), None),
    ("prop_flask_1", lambda: build_flask(1), None),
    ("prop_cage", build_cage, None),
    ("prop_rack_disc", build_wheel, None),
    ("prop_wheel_frame", build_wheel_frame, None),
    ("prop_coal_brazier", build_coal_brazier, None),
    ("prop_branding_iron", build_branding_iron, None),
    ("prop_keys", build_keys, None),
    ("prop_war_horn", build_war_horn, None),
    ("prop_ledger", build_ledger, None),
    ("prop_quill_ink", build_quill_ink, None),
    ("prop_war_table", build_war_table, None),
    ("prop_cmd_dagger", build_cmd_dagger, None),
    ("prop_fig_skeleton", lambda: figure(0), None),
    ("prop_fig_goblin", lambda: figure(1), None),
    ("prop_fig_orc", lambda: figure(2), None),
    ("prop_fig_troll", lambda: figure(3), None),
    ("prop_fig_knight", lambda: figure(4), None),
    ("prop_hourglass", build_hourglass, None),
    ("prop_compass", build_compass, None),
    ("prop_seal_dark", lambda: build_seal(0), None),
    ("prop_seal_green", lambda: build_seal(1), None),
]

if __name__ == "__main__":
    total = 0
    for name, fn, sm in BUILD:
        ob = fn().build(name, sm)
        total += sum(len(p.vertices) - 2 for p in ob.data.polygons)
    print("[hall] total tris: %d" % total)
    os.makedirs(os.path.dirname(os.path.abspath(OUT)), exist_ok=True)
    bpy.ops.export_scene.gltf(filepath=OUT, export_format='GLB', export_vertex_color='ACTIVE', export_all_vertex_colors=False,
                              export_normals=True, export_materials='NONE', export_yup=True, export_apply=False, export_tangents=False)
    print("[hall] written", OUT)
