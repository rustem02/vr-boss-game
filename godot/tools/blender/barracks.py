# Казармы Владыки — модульный набор для Godot (референс «казарма»).
# Запуск:
#   blender -b --factory-startup -P tools/blender/barracks.py -- assets/barracks/barracks.glb
#
# Вид — с балкона Владыки (шипастая железная ограда) на плац: слева трёхэтажное здание казарм с деревянными
# галереями и зелёными фонарями, впереди — надвратная башня с решёткой и крепостная стена с зубцами и требушетами,
# справа — навесы, кузня и псарня с клетками адских гончих; в центре — мишени, чучела, стойки с оружием, костры.
# Координаты — комнаты в Godot: начало — центр «коробки» комнаты на уровне балкона (y = 0), игрок смотрит на −Z.
# Плац ниже балкона: y = Y0. Модули ставятся без поворота, если не сказано иное.
import os
import sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from kit import *  # noqa: E402,F401,F403

OUT = sys.argv[sys.argv.index("--") + 1] if "--" in sys.argv else "barracks.glb"

Y0 = -5.5                      # плац
BX0, BX1, BZ0, BZ1 = -8.5, 8.5, 12.6, 17.0   # балкон: x, z (передняя кромка — BZ0)
RAIL_Z = BZ0 + 0.25
RAIL_L = (BX1 - BX0 - 0.4) / 5       # звено ограды между тумбами (5 звеньев — посередине нет тумбы)
FAR_Z = -20.0                  # крепостная стена с воротами
EAST_X = 18.0                  # правая стена
BAR_X = -10.5                  # фасад казарм (смотрит на +X)
GATE_HW = 2.6                  # проём ворот
TOWER_X = 5.4                  # надвратные башни (центр по X)

SK, SK_HI, SK_LT, SK_DK, SK_DD = C(0x50525e, m=M_STONE), C(0x6c6e7c, m=M_STONE), C(0x868898, m=M_STONE), C(0x33343c, m=M_STONE), C(0x1c1c22, m=M_STONE)
MUD, MUD_HI, MUD_DK = C(0x5e5246, m=M_GROUND), C(0x6e6050, m=M_GROUND), C(0x4a4036, m=M_GROUND)
COB, COB_HI = C(0x6c6a72, m=M_STONE), C(0x84828c, m=M_STONE)
WOOD, WOOD_HI, WOOD_DK = C(0x5a3c24, m=M_WOOD), C(0x76523a, m=M_WOOD), C(0x3a2616, m=M_WOOD)
IRON, IRON_HI = C(0x2e2c34, m=M_IRON), C(0x4c4a56, m=M_IRON)
STRAW, STRAW_HI = C(0xc8a258, m=M_STRAW), C(0xe2c278, m=M_STRAW)
CLOTH_R, CLOTH_R2 = C(0x8a2a2a), C(0x6a1e1e)
G_GREEN, G_ORNG, G_ORNG_HI = G(0x50ff70), G(0xff7a20), G(0xffd070)
ROCK, ROCK_HI, ROCK_DK = C(0x3c3e4c, m=M_STONE), C(0x535666, m=M_STONE), C(0x272832, m=M_STONE)


def merlons(mb, axis, fixed, a0, a1, y, out, h=0.8, w=0.7, gap=0.55, t=0.55, col=SK, hi=SK_HI):
    """Зубцы на стене: axis 'x' — стена вдоль X (z = fixed), 'z' — вдоль Z (x = fixed)."""
    a = a0 + gap * 0.5
    while a + w <= a1 - gap * 0.3 + 1e-6:
        c = (a + w / 2)
        if axis == 'x':
            cbox(mb, (c, y + h / 2, fixed), (w, h, t), 0.05, col, hi)
        else:
            cbox(mb, (fixed, y + h / 2, c), (t, h, w), 0.05, col, hi)
        a += w + gap


def thick_wall(mb, axis, fixed, a0, a1, y0, y1, t, out, seed=1, base=SK, sw=1.3, sh=0.62, crenel=True, back=False):
    """Стена толщиной t: кладка с обеих сторон, верх с зубцами. out — сторона «к плацу» (+1/−1 по нормали оси)."""
    if axis == 'x':
        P1, P2 = plane_z(fixed + out * t / 2), plane_z(fixed - out * t / 2)
        o1, o2 = V(0, 0, out), V(0, 0, -out)
    else:
        P1, P2 = plane_x(fixed + out * t / 2), plane_x(fixed - out * t / 2)
        o1, o2 = V(out, 0, 0), V(-out, 0, 0)
    ashlar(mb, P1, o1, a0, a1, y0, y1, base=base, sw=sw, sh=sh, seed=seed, bevel=0.0)
    if back:
        ashlar(mb, P2, o2, a0, a1, y0, y1, base=kmul(base, 0.85), sw=sw * 1.2, sh=sh * 1.2, seed=seed + 1)
    if axis == 'x':
        cbox(mb, ((a0 + a1) / 2, y1 + 0.1, fixed), (a1 - a0, 0.2, t + 0.1), 0.04, SK_HI, SK_LT)
        if crenel:
            merlons(mb, 'x', fixed + out * (t / 2 - 0.28), a0, a1, y1 + 0.2, out)
    else:
        cbox(mb, (fixed, y1 + 0.1, (a0 + a1) / 2), (t + 0.1, 0.2, a1 - a0), 0.04, SK_HI, SK_LT)
        if crenel:
            merlons(mb, 'z', fixed + out * (t / 2 - 0.28), a0, a1, y1 + 0.2, out)


# ======================================================================
#                                ЗЕМЛЯ
# ======================================================================
def build_ground():
    """Плац: грязь с лужами, мощёная дорога от ворот к казармам, булыжные пятна."""
    mb = MB(ao=lambda p: 1.0 - 0.22 * smooth(0.0, 1.6, max(BAR_X + 1.6 - p.x, p.x - EAST_X + 2.6, FAR_Z + 2.6 - p.z, 0.0)))
    rnd = random.Random(41)
    x0, x1, z0, z1 = BAR_X - 1, EAST_X + 1, FAR_Z - 1, BZ0 + 0.5
    # грязь — плавные разводы (цвет по вершинам, без «шахматки»)
    def mud(p):
        t = 0.5 + 0.28 * math.sin(p.x * 0.55 + 1.3) * math.sin(p.z * 0.42 - 0.7) + 0.22 * math.sin(p.x * 0.23 - p.z * 0.31 + 2.0)
        return cmix(MUD_DK, MUD_HI, max(0.0, min(1.0, t)))
    n, m = 24, 18
    for i in range(n):
        for j in range(m):
            a0 = x0 + (x1 - x0) * i / n; a1 = x0 + (x1 - x0) * (i + 1) / n
            b0 = z0 + (z1 - z0) * j / m; b1 = z0 + (z1 - z0) * (j + 1) / m
            mb.poly([V(a0, Y0, b0), V(a1, Y0, b0), V(a1, Y0, b1), V(a0, Y0, b1)], mud, UP)
    # дорога: булыжник
    def cobble(cx, cz, w, d, k=1.0):
        pts = []
        for e in range(6):
            a = 2 * math.pi * e / 6 + rnd.uniform(-0.3, 0.3)
            r = rnd.uniform(0.8, 1.0)
            pts.append(V(cx + math.cos(a) * w * 0.5 * r, Y0 + 0.02, cz + math.sin(a) * d * 0.5 * r))
        mb.poly(pts, kmul(COB_HI if rnd.random() < 0.5 else COB, k), UP)
    z = FAR_Z + 0.4
    while z < BZ0 - 0.2:
        hw = 2.4 + 0.5 * smooth(0.0, 12.0, z)          # дорога шире к балкону
        x = -hw + rnd.uniform(0, 0.3)
        while x < hw:
            w = rnd.uniform(0.38, 0.55)
            if rnd.random() < 0.93:
                cobble(x + w / 2, z, w * 0.92, 0.42, rnd.uniform(0.8, 1.12))
            x += w
        z += 0.46
    # булыжные пятна на плацу
    # ветка к арке казарм
    x = BAR_X + 0.4
    while x < -2.4:
        z = -2.6 + rnd.uniform(0, 0.2)
        while z < -0.4:
            d = rnd.uniform(0.38, 0.5)
            cobble(x + 0.22, z + d / 2, 0.42, d * 0.92, rnd.uniform(0.8, 1.1))
            z += d
        x += 0.46
    for _ in range(80):
        cx = rnd.uniform(BAR_X + 1, EAST_X - 1.5); cz = rnd.uniform(FAR_Z + 1.5, 11)
        if abs(cx) < 3.2:
            continue
        cobble(cx, cz, rnd.uniform(0.3, 0.6), rnd.uniform(0.3, 0.5), rnd.uniform(0.7, 1.0))
    # лужи
    for cx, cz, r in ((-6, -9, 1.3), (6.5, -3, 1.0), (-4, 6.5, 0.8), (4.5, -15, 1.1), (11, 2, 0.8), (1.5, 4, 0.7)):
        pts = [V(cx + r * math.cos(2 * math.pi * k / 10) * rnd.uniform(0.7, 1.1), Y0 + 0.012, cz + r * 0.7 * math.sin(2 * math.pi * k / 10) * rnd.uniform(0.7, 1.1)) for k in range(10)]
        mb.poly(pts, C(0x2c3040), UP)
        mb.poly([p.lerp(V(cx, Y0 + 0.014, cz), 0.6) + V(0.15, 0.001, -0.1) for p in pts], C(0x4a5068), UP)
    return mb


# ======================================================================
#                          БАЛКОН ВЛАДЫКИ
# ======================================================================
def build_balcony():
    """Балкон: плиты пола, фасад под балконом (с аркой входа в казармы снизу), боковые парапеты, задняя стена с порталом."""
    mb = MB(ao=lambda p: 0.72 + 0.28 * smooth(Y0, Y0 + 2.5, p.y))
    rnd = random.Random(42)
    # пол — плиты (плоские, тёмные швы снизу)
    mb.poly([V(BX0 - 0.6, -0.012, BZ0), V(BX1 + 0.6, -0.012, BZ0), V(BX1 + 0.6, -0.012, BZ1), V(BX0 - 0.6, -0.012, BZ1)], SK_DD, UP)
    z = BZ0
    while z < BZ1 - 1e-6:
        z1 = min(BZ1, z + rnd.uniform(0.8, 1.1))
        x = BX0 - 0.6
        while x < BX1 + 0.6 - 1e-6:
            x1 = min(BX1 + 0.6, x + rnd.uniform(0.9, 1.4))
            col = kmul(SK_HI, rnd.uniform(0.8, 1.0))
            g = 0.025
            mb.poly([V(x + g, 0.0, z + g), V(x1 - g, 0.0, z + g), V(x1 - g, 0.0, z1 - g), V(x + g, 0.0, z1 - g)], col, UP)
            x = x1
        z = z1
    # кромка балкона с консолями
    cbox(mb, (0, -0.22, BZ0 - 0.08), (BX1 - BX0 + 0.4, 0.3, 0.5), 0.05, SK_HI, SK_LT)
    for x in [BX0 + 0.6 + i * 1.6 for i in range(11)]:
        hull(mb, [V(x + dx, -0.38, BZ0 + 0.1) for dx in (-0.22, 0.22)] + [V(x + dx, -0.38, BZ0 - 0.3) for dx in (-0.22, 0.22)] +
             [V(x + dx, -1.3, BZ0 + 0.1) for dx in (-0.16, 0.16)], SK)
    # фасад под балконом (к плацу) — от плаца до балкона, с аркой входа
    wall_row(mb, plane_z(BZ0 + 0.1), V(0, 0, -1), BAR_X, EAST_X - 1.0, Y0, -0.37, [(0.0, 1.6, Y0, Y0 + 2.6, Y0 + 3.6)], SK,
             depth=0.6, jamb=SK_DK, stones=dict(base=SK, sw=1.4, sh=0.65, bevel=0.0), sill_col=SK_HI)
    mb.poly([V(-1.6, Y0, BZ0 + 0.7), V(1.6, Y0, BZ0 + 0.7), V(1.6, Y0 + 3.6, BZ0 + 0.7), V(-1.6, Y0 + 3.6, BZ0 + 0.7)], SK_DD, V(0, 0, -1))
    # фасад донжона выше балкона — по бокам от лоджии, с бойницами
    for a0, a1, sd in ((BAR_X, -BX1 - 1.1, 46), (BX1 + 1.1, EAST_X - 1.0, 47)):
        cx = (a0 + a1) / 2
        wall_row(mb, plane_z(BZ0 + 0.1), V(0, 0, -1), a0, a1, -0.37, 6.5, [(cx, 0.32, 1.6, 2.9, 3.3)], SK, depth=0.4, jamb=SK_DK,
                 stones=dict(base=kmul(SK, 0.97), sw=1.3, sh=0.6, bevel=0.0), sill_col=SK_HI)
        mb.poly([V(cx - 0.32, 1.6, BZ0 + 0.5), V(cx + 0.32, 1.6, BZ0 + 0.5), V(cx + 0.32, 3.3, BZ0 + 0.5), V(cx - 0.32, 3.3, BZ0 + 0.5)], SK_DD, V(0, 0, -1))
        cbox(mb, (cx, 6.6, BZ0 + 0.3), (a1 - a0 + 0.2, 0.2, 0.8), 0.04, SK_HI, SK_LT)
        merlons(mb, 'x', BZ0 + 0.2, a0, a1, 6.7, -1)
    cbox(mb, (BAR_X + 5.0, -0.25, BZ0 + 0.0), (10.0, 0.25, 0.4), 0.04, SK_HI, SK_LT)
    # стены-крылья лоджии: кладка внутрь, торец к плацу, зубцы сверху
    for s in (-1, 1):
        xi = s * (BX1 + 0.5)
        ashlar(mb, plane_x(xi), V(-s, 0, 0), BZ0, BZ1, -0.1, 6.5, base=kmul(SK, 0.95), sw=1.2, sh=0.6, seed=48 + s, bevel=0.03)
        cbox(mb, (s * (BX1 + 0.83), 3.2, (BZ0 + BZ1) / 2), (0.6, 6.8, BZ1 - BZ0), 0.05, SK, SK_HI)
        cbox(mb, (s * (BX1 + 0.8), 6.6, (BZ0 + BZ1) / 2), (0.8, 0.2, BZ1 - BZ0 + 0.3), 0.04, SK_HI, SK_LT)
        merlons(mb, 'z', s * (BX1 + 0.6), BZ0, BZ1, 6.7, -s, t=0.45)
        # факел-держатель с зелёным огнём на торце
        lathe(mb, [(0.0, -0.18), (0.1, -0.12), (0.12, 0.08), (0.06, 0.16), (0.0, 0.2)], 6, IRON, c=(s * (BX1 + 0.2), 2.4, BZ0 + 0.5),
              colf=lambda j: G_GREEN if j in (1, 2) else IRON_HI)
    # задняя стена с порталом назад в тронный зал
    wall_row(mb, plane_z(BZ1), V(0, 0, -1), BX0 - 0.6, BX1 + 0.6, -0.1, 6.5, [(0.0, 1.2, 0.0, 2.6, 3.6)], SK,
             depth=0.5, jamb=SK_DK, stones=dict(base=SK, sw=1.3, sh=0.6, bevel=0.0), sill_col=SK_HI)
    cbox(mb, (0, 6.6, BZ1 + 0.2), (BX1 - BX0 + 1.4, 0.2, 0.8), 0.04, SK_HI, SK_LT)
    merlons(mb, 'x', BZ1 + 0.1, BX0 - 0.6, BX1 + 0.6, 6.7, -1)
    return mb


def build_railing():
    """Шипастая железная ограда по кромке балкона: столбы-тумбы, перила, прутья с остриями."""
    mb = MB()
    z = 0.0
    L = RAIL_L
    posts = [-L / 2, L / 2]
    for x in posts:
        cbox(mb, (x, 0.5, z), (0.3, 1.0, 0.3), 0.03, IRON, IRON_HI)
        cbox(mb, (x, 1.03, z), (0.36, 0.07, 0.36), 0.02, IRON_HI, IRON_HI)
        hull(mb, [V(x + dx, 1.06, z + dz) for dx in (-0.08, 0.08) for dz in (-0.08, 0.08)] + [V(x, 1.42, z)], IRON_HI)
    for k in range(len(posts) - 1):
        a, b = posts[k] + 0.15, posts[k + 1] - 0.15
        for y in (0.12, 0.9):
            cbox(mb, ((a + b) / 2, y, z), (b - a, 0.06, 0.06), 0.012, IRON, IRON_HI)
        n = int((b - a) / 0.24)
        for i in range(n + 1):
            x = a + (b - a) * i / n
            cbox(mb, (x, 0.55, z), (0.032, 0.9, 0.032), 0.006, IRON, IRON_HI)
            hull(mb, [V(x + dx, 0.92, z + dz) for dx in (-0.032, 0.032) for dz in (-0.032, 0.032)] + [V(x, 1.1, z)], IRON_HI)
            if i % 3 == 1:
                hull(mb, [V(x - 0.05, 0.9, z), V(x + 0.05, 0.9, z), V(x, 0.95, z - 0.02), V(x, 0.95, z + 0.02), V(x, 0.84, z - 0.16)], IRON)
    return mb


# ======================================================================
#                             ЗДАНИЕ КАЗАРМ
# ======================================================================
def build_barracks():
    """Трёхэтажное здание слева (фасад x = BAR_X, к +X): арочные двери, окна с решётками, деревянные галереи, зелёные фонари."""
    mb = MB(ao=lambda p: 0.7 + 0.3 * smooth(Y0, Y0 + 2.5, p.y))
    out = V(1, 0, 0)
    z0, z1 = FAR_Z + 1.1, BZ0 + 0.1
    P = plane_x(BAR_X)
    doors = [(-11.0, 1.1, Y0, Y0 + 2.2, Y0 + 3.0), (-1.5, 1.5, Y0, Y0 + 2.4, Y0 + 3.4)]
    wins1 = [(z, 0.45, Y0 + 1.2, Y0 + 2.4, Y0 + 2.75) for z in (-15.0, -7.0, -4.0, 2.5, 6.0, 9.5)]
    wall_row(mb, P, out, z0, z1, Y0, Y0 + 3.6, sorted(doors + wins1), SK, depth=0.5, jamb=SK_DK,
             stones=dict(base=SK, sw=1.3, sh=0.6, bevel=0.0), sill_col=SK_HI)
    wins2 = [(z, 0.5, Y0 + 4.5, Y0 + 5.7, Y0 + 6.1) for z in (-14.5, -10.5, -6.5, -2.5, 1.5, 5.5, 9.5)]
    wall_row(mb, P, out, z0, z1, Y0 + 3.6, Y0 + 7.0, wins2, SK, depth=0.45, jamb=SK_DK,
             stones=dict(base=kmul(SK, 0.96), sw=1.3, sh=0.6, bevel=0.0), sill_col=SK_HI)
    wins3 = [(z, 0.45, Y0 + 7.8, Y0 + 8.9, Y0 + 9.3) for z in (-13.0, -8.0, -3.0, 2.0, 7.0)]
    wall_row(mb, P, out, z0, z1, Y0 + 7.0, Y0 + 10.2, wins3, SK, depth=0.45, jamb=SK_DK,
             stones=dict(base=kmul(SK, 0.92), sw=1.3, sh=0.6, bevel=0.0), sill_col=SK_HI)
    # тёмные проёмы и решётки окон
    for zc, hw, s0, s1, ap in doors + wins1 + wins2 + wins3:
        d = 0.5
        mb.poly([V(BAR_X - d, s0, zc - hw), V(BAR_X - d, s0, zc + hw), V(BAR_X - d, ap, zc + hw), V(BAR_X - d, ap, zc - hw)], SK_DD, out)
        if s0 > Y0 + 0.5:
            for k in range(3):
                zz = zc - hw + 2 * hw * (k + 1) / 4
                cbox(mb, (BAR_X - 0.2, (s0 + s1) / 2, zz), (0.04, s1 - s0, 0.04), 0.008, IRON, IRON_HI)
    # двери — доски
    for zc, hw, s0, s1, ap in doors:
        for k in range(4):
            zz = zc - hw + 2 * hw * (k + 0.5) / 4
            cbox(mb, (BAR_X - 0.42, (s0 + s1) / 2, zz), (0.08, s1 - s0, 2 * hw / 4 - 0.03), 0.01, WOOD if k % 2 else WOOD_HI, WOOD_HI)
        cbox(mb, (BAR_X - 0.36, s0 + 0.6, zc), (0.06, 0.08, 2 * hw), 0.01, IRON, IRON_HI)
        cbox(mb, (BAR_X - 0.36, s1 - 0.4, zc), (0.06, 0.08, 2 * hw), 0.01, IRON, IRON_HI)
    # пояса между этажами, верх с зубцами
    for y in (Y0 + 3.6, Y0 + 7.0):
        cbox(mb, (BAR_X + 0.12, y, (z0 + z1) / 2), (0.3, 0.2, z1 - z0), 0.03, SK_HI, SK_LT)
    cbox(mb, (BAR_X - 1.5, Y0 + 10.3, (z0 + z1) / 2), (3.4, 0.2, z1 - z0), 0.04, SK_HI, SK_LT)
    merlons(mb, 'z', BAR_X + 0.0, z0, z1, Y0 + 10.4, 1)
    # деревянная галерея на уровне второго этажа: настил, столбы, перила
    gy = Y0 + 3.75
    cbox(mb, (BAR_X + 0.9, gy, (z0 + 0.5 + z1 - 0.5) / 2), (1.8, 0.12, z1 - z0 - 1.0), 0.02, WOOD, WOOD_HI)
    zz = z0 + 0.6
    while zz < z1 - 0.5:
        cbox(mb, (BAR_X + 1.72, (Y0 + gy) / 2, zz), (0.16, gy - Y0, 0.16), 0.02, WOOD_DK, WOOD)
        cbox(mb, (BAR_X + 1.72, gy + 0.5, zz), (0.1, 1.0, 0.1), 0.015, WOOD, WOOD_HI)
        hull(mb, [V(BAR_X + 1.72, gy - 0.1, zz), V(BAR_X + 1.72, gy - 0.6, zz + 0.05), V(BAR_X + 0.6, gy - 0.1, zz), V(BAR_X + 1.72, gy - 0.6, zz - 0.05)], WOOD_DK)
        zz += 2.4
    cbox(mb, (BAR_X + 1.72, gy + 1.0, (z0 + z1) / 2), (0.1, 0.1, z1 - z0 - 1.0), 0.015, WOOD_HI, WOOD_HI)
    cbox(mb, (BAR_X + 1.72, gy + 0.55, (z0 + z1) / 2), (0.06, 0.06, z1 - z0 - 1.0), 0.01, WOOD, WOOD_HI)
    # верхняя галерея (третий этаж) — короче, над дальней половиной
    gy2 = Y0 + 7.15
    za, zb = z0 + 0.5, -4.0
    cbox(mb, (BAR_X + 0.7, gy2, (za + zb) / 2), (1.4, 0.12, zb - za), 0.02, WOOD, WOOD_HI)
    zz = za + 0.1
    while zz < zb:
        cbox(mb, (BAR_X + 1.32, gy2 + 0.5, zz), (0.1, 1.0, 0.1), 0.015, WOOD, WOOD_HI)
        hull(mb, [V(BAR_X + 1.32, gy2 - 0.1, zz), V(BAR_X, gy2 - 1.0, zz + 0.05), V(BAR_X, gy2 - 0.1, zz), V(BAR_X, gy2 - 1.0, zz - 0.05)], WOOD_DK)
        zz += 2.0
    cbox(mb, (BAR_X + 1.32, gy2 + 1.0, (za + zb) / 2), (0.1, 0.1, zb - za), 0.015, WOOD_HI, WOOD_HI)
    # навес над галереей
    for k in range(int((z1 - z0) / 1.2)):
        za = z0 + 0.3 + k * 1.2
        hull(mb, [V(BAR_X, Y0 + 6.6, za), V(BAR_X, Y0 + 6.6, za + 1.18), V(BAR_X + 2.0, Y0 + 5.9, za), V(BAR_X + 2.0, Y0 + 5.9, za + 1.18),
                  V(BAR_X, Y0 + 6.7, za), V(BAR_X + 2.0, Y0 + 6.0, za + 1.18)], WOOD if k % 2 else WOOD_HI)
    # фонари с зелёным огнём у дверей и между окнами
    for zc in (-12.4, -9.6, -3.3, 0.3, 4.0, 8.0):
        for y in (Y0 + 2.6,):
            cbox(mb, (BAR_X + 0.12, y, zc), (0.1, 0.1, 0.06), 0.01, IRON, IRON_HI)
            lathe(mb, [(0.0, -0.18), (0.1, -0.12), (0.12, 0.08), (0.06, 0.16), (0.0, 0.2)], 6, IRON, c=(BAR_X + 0.32, y, zc),
                  colf=lambda j: G_GREEN if j in (1, 2) else IRON_HI)
    return mb


# ======================================================================
#                    КРЕПОСТНЫЕ СТЕНЫ, БАШНИ, ВОРОТА
# ======================================================================
def build_far_wall():
    """Стена с воротами (z = FAR_Z): две части по бокам от надвратных башен."""
    mb = MB(ao=lambda p: 0.7 + 0.3 * smooth(Y0, Y0 + 3.0, p.y))
    for a0, a1, sd in ((BAR_X - 4.0, -TOWER_X - 2.4, 61), (TOWER_X + 2.4, EAST_X + 1, 62)):
        thick_wall(mb, 'x', FAR_Z, a0, a1, Y0, Y0 + 8.0, 2.2, 1, seed=sd)
    # контрфорсы
    for x in (-8.5, 11.0, 15.5):
        hull(mb, [V(x + dx, Y0, FAR_Z + 1.1) for dx in (-0.6, 0.6)] + [V(x + dx, Y0, FAR_Z + 2.4) for dx in (-0.5, 0.5)] +
             [V(x + dx, Y0 + 4.5, FAR_Z + 1.1) for dx in (-0.5, 0.5)], SK)
    return mb


def build_gatehouse():
    """Надвратные башни с проходом и решёткой, флагштоки."""
    mb = MB(ao=lambda p: 0.7 + 0.3 * smooth(Y0, Y0 + 3.0, p.y))
    H = Y0 + 14.0
    for s in (-1, 1):
        x = s * TOWER_X
        tw = 4.8
        for face, P, o, a0, a1 in (
                ('f', plane_z(FAR_Z + tw / 2), V(0, 0, 1), x - tw / 2, x + tw / 2),
                ('s', plane_x(x + s * tw / 2), V(s, 0, 0), FAR_Z - tw / 2, FAR_Z + tw / 2),
                ('i', plane_x(x - s * tw / 2), V(-s, 0, 0), FAR_Z - tw / 2, FAR_Z + tw / 2)):
            if face == 'f':
                wins = [(x, 0.35, Y0 + 7.5, Y0 + 8.6, Y0 + 9.0), (x, 0.35, Y0 + 10.6, Y0 + 11.7, Y0 + 12.1)]
                wall_row(mb, P, o, a0, a1, Y0, H, wins, SK, depth=0.4, jamb=SK_DK, stones=dict(base=SK, sw=1.2, sh=0.6, bevel=0.0), sill_col=SK_HI)
                for zc, hw, s0, s1, ap in wins:
                    mb.poly([V(zc - hw, s0, FAR_Z + tw / 2 - 0.4), V(zc + hw, s0, FAR_Z + tw / 2 - 0.4), V(zc + hw, ap, FAR_Z + tw / 2 - 0.4), V(zc - hw, ap, FAR_Z + tw / 2 - 0.4)], SK_DD, o)
            else:
                ashlar(mb, P, o, a0, a1, Y0, H, base=SK, sw=1.2, sh=0.6, seed=72 + s, bevel=0.0)
        # машикули и зубцы
        cbox(mb, (x, H + 0.15, FAR_Z), (tw + 0.6, 0.3, tw + 0.6), 0.05, SK_HI, SK_LT)
        for k in range(5):
            hull(mb, [V(x - tw / 2 + 0.5 + k * 0.95 + dx, H - 0.6, FAR_Z + tw / 2) for dx in (-0.15, 0.15)] + [V(x - tw / 2 + 0.5 + k * 0.95 + dx, H, FAR_Z + tw / 2 + 0.3) for dx in (-0.15, 0.15)] +
                 [V(x - tw / 2 + 0.5 + k * 0.95 + dx, H, FAR_Z + tw / 2) for dx in (-0.15, 0.15)], SK)
        for a0, a1, axis, fixed, out in ((x - tw / 2 - 0.3, x + tw / 2 + 0.3, 'x', FAR_Z + tw / 2 + 0.02, 1),
                                         (FAR_Z - tw / 2 - 0.3, FAR_Z + tw / 2 + 0.3, 'z', x + s * (tw / 2 + 0.02), s),
                                         (FAR_Z - tw / 2 - 0.3, FAR_Z + tw / 2 + 0.3, 'z', x - s * (tw / 2 + 0.02), -s)):
            merlons(mb, axis, fixed, a0, a1, H + 0.3, out, h=0.9, w=0.75, gap=0.5, t=0.5)
        # флагшток
        cbox(mb, (x, H + 2.2, FAR_Z), (0.12, 4.0, 0.12), 0.02, WOOD_DK, WOOD)
        mb.poly([V(x, H + 4.0, FAR_Z), V(x + s * 1.6, H + 3.7, FAR_Z + 0.1), V(x + s * 1.3, H + 3.3, FAR_Z + 0.05), V(x + s * 1.7, H + 2.9, FAR_Z), V(x, H + 3.0, FAR_Z)], CLOTH_R, V(0, 0, 1))
        mb.poly([V(x, H + 3.0, FAR_Z - 0.01), V(x + s * 1.7, H + 2.9, FAR_Z - 0.01), V(x + s * 1.3, H + 3.3, FAR_Z - 0.06), V(x + s * 1.6, H + 3.7, FAR_Z - 0.11), V(x, H + 4.0, FAR_Z - 0.01)], CLOTH_R2, V(0, 0, -1))
    # стена над проходом с аркой
    span = TOWER_X - 2.4
    wall_row(mb, plane_z(FAR_Z + 1.1), V(0, 0, 1), -span, span, Y0, Y0 + 9.0, [(0.0, GATE_HW, Y0, Y0 + 4.2, Y0 + 5.8)], SK,
             depth=2.2, jamb=SK_DK, stones=dict(base=SK, sw=1.2, sh=0.6, bevel=0.0), sill_col=SK_HI)
    cbox(mb, (0, Y0 + 9.1, FAR_Z), (2 * span, 0.2, 2.4), 0.04, SK_HI, SK_LT)
    merlons(mb, 'x', FAR_Z + 0.9, -span, span, Y0 + 9.2, 1)
    # тёмный проход
    mb.poly([V(-GATE_HW, Y0, FAR_Z - 1.0), V(GATE_HW, Y0, FAR_Z - 1.0), V(GATE_HW, Y0 + 5.8, FAR_Z - 1.0), V(-GATE_HW, Y0 + 5.8, FAR_Z - 1.0)], C(0x14141a), V(0, 0, 1))
    # решётка, приподнятая
    for k in range(9):
        x = -GATE_HW + 0.3 + k * (2 * GATE_HW - 0.6) / 8
        cbox(mb, (x, Y0 + 3.6, FAR_Z + 0.2), (0.09, 3.6, 0.09), 0.015, IRON, IRON_HI)
        hull(mb, [V(x + dx, Y0 + 1.8, FAR_Z + 0.2 + dz) for dx in (-0.05, 0.05) for dz in (-0.05, 0.05)] + [V(x, Y0 + 1.45, FAR_Z + 0.2)], IRON_HI)
    for y in (Y0 + 2.2, Y0 + 3.1, Y0 + 4.0, Y0 + 4.9):
        cbox(mb, (0, y, FAR_Z + 0.25), (2 * GATE_HW - 0.4, 0.08, 0.08), 0.015, IRON, IRON_HI)
    # цепи от решётки к стене
    for s in (-1, 1):
        chain(mb, V(s * (GATE_HW - 0.4), Y0 + 5.4, FAR_Z + 0.3), V(s * (GATE_HW + 0.6), Y0 + 8.2, FAR_Z + 1.2), 12, IRON_HI, r=0.05, t=0.012)
    return mb


def build_east_wall():
    """Правая стена (x = EAST_X) с зубцами и угловая круглая башня."""
    mb = MB(ao=lambda p: 0.7 + 0.3 * smooth(Y0, Y0 + 3.0, p.y))
    thick_wall(mb, 'z', EAST_X, FAR_Z + 1.0, BZ0, Y0, Y0 + 6.5, 2.0, -1, seed=81)
    return mb


def build_round_tower():
    """Круглая угловая башня (начало — центр основания на уровне плаца)."""
    mb = MB(ao=lambda p: 0.7 + 0.3 * smooth(0.0, 3.0, p.y))
    R, H = 3.0, 13.0
    n = 16
    for j in range(int(H / 0.65)):
        y0, y1 = j * 0.65, (j + 1) * 0.65
        ph = (j % 2) * math.pi / n
        for i in range(n):
            a0 = 2 * math.pi * i / n + ph; a1 = 2 * math.pi * (i + 1) / n + ph
            k = 0.88 + 0.2 * ((i * 7 + j * 3) % 5) / 4
            g = 0.012
            pts = [V(R * math.sin(a0 + g), y0 + g, R * math.cos(a0 + g)), V(R * math.sin(a1 - g), y0 + g, R * math.cos(a1 - g)),
                   V(R * math.sin(a1 - g), y1 - g, R * math.cos(a1 - g)), V(R * math.sin(a0 + g), y1 - g, R * math.cos(a0 + g))]
            mb.poly(pts, kmul(SK, k), V(math.sin((a0 + a1) / 2), 0, math.cos((a0 + a1) / 2)))
    lathe(mb, [(R, H), (R + 0.4, H + 0.3), (R + 0.4, H + 0.6), (0.0, H + 0.6)], n, SK_HI, colf=lambda j: SK_LT if j == 1 else SK_HI)
    for i in range(10):
        a = 2 * math.pi * i / 10
        c = V((R + 0.15) * math.sin(a), H + 1.05, (R + 0.15) * math.cos(a))
        t = V(math.cos(a), 0, -math.sin(a)); d = V(math.sin(a), 0, math.cos(a))
        hull(mb, [c + t * e * 0.42 + d * f * 0.25 + V(0, y, 0) for e in (-1, 1) for f in (-1, 1) for y in (-0.45, 0.45)], SK)
    for k in range(3):
        a = 2 * math.pi * k / 3 + 0.6
        y = 6.0 + k * 2.2
        d = V(math.sin(a), 0, math.cos(a)); t = V(math.cos(a), 0, -math.sin(a))
        c = d * (R + 0.01) + V(0, y, 0)
        mb.poly([c - t * 0.2, c + t * 0.2, c + t * 0.2 + V(0, 0.9, 0), c + V(0, 1.15, 0), c - t * 0.2 + V(0, 0.9, 0)], SK_DD, d)
    # огонь на вершине (сигнальный костёр)
    for k in range(5):
        a = 2 * math.pi * k / 5
        b = V(0.4 * math.sin(a), H + 0.6, 0.4 * math.cos(a))
        hull(mb, [b + V(dx, 0, dz) for dx in (-0.2, 0.2) for dz in (-0.2, 0.2)] + [b + V(0, 0.9 + 0.3 * (k % 2), 0)], G_ORNG if k % 2 else G_ORNG_HI)
    return mb


def build_trebuchet():
    """Требушет на стене: рама, коромысло с противовесом, праща (начало — центр основания)."""
    mb = MB()
    for s in (-1, 1):
        x = s * 0.7
        for e in (-1, 1):
            tube(mb, [V(x, 0, e * 1.6), V(x, 3.2, 0)], 0.1, 0.09, WOOD, WOOD_HI, segs=4)
        cbox(mb, (x, 0.1, 0), (0.22, 0.2, 3.6), 0.03, WOOD_DK, WOOD)
        cbox(mb, (x, 1.4, 0), (0.15, 0.15, 2.4), 0.02, WOOD, WOOD_HI)
    tube(mb, [V(-0.85, 3.2, 0), V(0.85, 3.2, 0)], 0.08, 0.08, IRON, segs=6)
    arm = [V(0, 3.2, 0) + V(0, math.sin(0.9) * t, -math.cos(0.9) * t) for t in (-1.4, 4.2)]
    tube(mb, arm, 0.12, 0.07, WOOD_HI, WOOD, segs=4)
    cw = arm[0] + V(0, -0.7, 0)
    cbox(mb, cw, (1.0, 0.9, 0.9), 0.06, WOOD_DK, IRON_HI)
    chain(mb, arm[1], arm[1] + V(0, -1.4, 0.4), 6, IRON_HI, r=0.05, t=0.012)
    return mb


# ======================================================================
#                        НАВЕСЫ, КУЗНЯ, ПСАРНЯ
# ======================================================================
def build_stall():
    """Деревянный навес-лавка: 4 столба, скат из досок, прилавок (начало — центр, фасад к −X)."""
    mb = MB()
    W_, D_ = 5.0, 3.2
    for x in (-D_ / 2, D_ / 2):
        for z in (-W_ / 2, W_ / 2):
            h = 2.9 if x < 0 else 3.5
            cbox(mb, (x, h / 2, z), (0.18, h, 0.18), 0.02, WOOD_DK, WOOD)
    for k in range(12):
        z = -W_ / 2 - 0.2 + k * (W_ + 0.4) / 12
        hull(mb, [V(-D_ / 2 - 0.5, 2.85, z), V(-D_ / 2 - 0.5, 2.85, z + (W_ + 0.4) / 12 - 0.02), V(D_ / 2 + 0.2, 3.55, z), V(D_ / 2 + 0.2, 3.55, z + (W_ + 0.4) / 12 - 0.02),
                  V(-D_ / 2 - 0.5, 2.95, z), V(D_ / 2 + 0.2, 3.65, z + (W_ + 0.4) / 12 - 0.02)], WOOD_HI if k % 2 else WOOD)
    cbox(mb, (-D_ / 2 + 0.3, 0.9, 0), (0.6, 0.1, W_ - 0.4), 0.02, WOOD_HI, WOOD_HI)
    cbox(mb, (-D_ / 2 + 0.3, 0.45, 0), (0.5, 0.9, W_ - 0.5), 0.02, WOOD, WOOD_HI)
    # ткань-полог
    for k in range(5):
        z = -W_ / 2 + k * W_ / 5
        mb.poly([V(-D_ / 2 - 0.5, 2.85, z), V(-D_ / 2 - 0.5, 2.85, z + W_ / 5), V(-D_ / 2 - 0.5, 2.45 + (0.1 if k % 2 else 0), z + W_ / 5 - 0.1), V(-D_ / 2 - 0.5, 2.5, z + 0.1)],
                CLOTH_R if k % 2 else CLOTH_R2, V(-1, 0, 0))
    # бочки и ящики под навесом
    for z in (-1.6, -0.8, 1.4):
        lathe(mb, [(0.3, 0.0), (0.36, 0.2), (0.38, 0.45), (0.36, 0.7), (0.3, 0.9)], 10, WOOD, c=(0.6, 0, z), colf=lambda j: IRON_HI if j in (0, 3) else WOOD)
    cbox(mb, (0.8, 0.35, 0.4), (0.7, 0.7, 0.7), 0.03, WOOD_HI, WOOD)
    cbox(mb, (0.85, 1.0, 0.5), (0.5, 0.5, 0.5), 0.03, WOOD, WOOD_HI)
    return mb


def build_forge():
    """Кузня легиона: каменный горн с трубой и раскалёнными углями, мехи, навес (начало — центр основания)."""
    mb = MB(ao=lambda p: 0.75 + 0.25 * smooth(0.0, 1.5, p.y))
    cbox(mb, (0, 0.5, 0), (2.0, 1.0, 1.6), 0.06, SK, SK_HI)
    cbox(mb, (0, 1.02, 0), (1.7, 0.08, 1.3), 0.02, G_ORNG, G_ORNG)
    rnd = random.Random(7)
    for k in range(10):
        c = V(rnd.uniform(-0.7, 0.7), 1.06, rnd.uniform(-0.5, 0.5))
        hull(mb, [c + V(rnd.uniform(-0.12, 0.12), rnd.uniform(0, 0.08), rnd.uniform(-0.12, 0.12)) for _ in range(5)] + [c + V(0, 0.1, 0)], G_ORNG_HI if k % 3 == 0 else G_ORNG)
    # задняя стенка и труба
    cbox(mb, (0, 1.6, 0.75), (2.0, 1.2, 0.3), 0.04, SK, SK_HI)
    hull(mb, [V(dx, 2.2, dz) for dx in (-1.0, 1.0) for dz in (-0.5, 0.9)] + [V(dx, 3.0, dz) for dx in (-0.45, 0.45) for dz in (0.1, 0.8)], SK)
    cbox(mb, (0, 4.6, 0.45), (0.9, 3.2, 0.7), 0.05, SK, SK_HI)
    cbox(mb, (0, 6.25, 0.45), (1.1, 0.2, 0.9), 0.03, SK_HI, SK_LT)
    # мехи
    hull(mb, [V(1.1, 0.6, dz) for dz in (-0.3, 0.3)] + [V(1.7, 0.75, dz) for dz in (-0.35, 0.35)] + [V(1.7, 0.45, dz) for dz in (-0.35, 0.35)], C(0x6a4428))
    cbox(mb, (1.72, 0.6, 0), (0.06, 0.4, 0.8), 0.01, WOOD, WOOD_HI)
    # навес
    for x in (-1.4, 1.4):
        cbox(mb, (x, 1.5, -1.6), (0.16, 3.0, 0.16), 0.02, WOOD_DK, WOOD)
    hull(mb, [V(-1.6, 3.0, -1.9), V(1.6, 3.0, -1.9), V(-1.6, 3.6, 0.6), V(1.6, 3.6, 0.6), V(-1.6, 3.1, -1.9), V(1.6, 3.7, 0.6)], WOOD)
    return mb


def build_cauldron_fire():
    """Котёл на треноге над костром (каша легиона)."""
    mb = MB()
    for k in range(3):
        a = 2 * math.pi * k / 3
        tube(mb, [V(0.9 * math.sin(a), 0, 0.9 * math.cos(a)), V(0, 2.0, 0)], 0.05, 0.04, WOOD_DK, WOOD, segs=4)
    chain(mb, V(0, 1.95, 0), V(0, 1.25, 0), 4, IRON_HI, r=0.04, t=0.01)
    lathe(mb, [(0.0, 0.55), (0.3, 0.6), (0.48, 0.8), (0.5, 1.0), (0.44, 1.2), (0.46, 1.24), (0.4, 1.24), (0.0, 1.15)], 12, IRON,
          colf=lambda j: {2: IRON_HI, 4: IRON_HI, 5: C(0x6a7a3a), 6: C(0x7a8a44)}.get(j, IRON))
    rnd = random.Random(12)
    for k in range(6):
        a = 2 * math.pi * k / 6
        tube(mb, [V(0.55 * math.sin(a), 0.08, 0.55 * math.cos(a)), V(0.1 * math.sin(a + 0.5), 0.25, 0.1 * math.cos(a + 0.5))], 0.07, 0.06, WOOD_DK, WOOD, segs=5)
    for k in range(6):
        b = V(rnd.uniform(-0.25, 0.25), 0.2, rnd.uniform(-0.25, 0.25))
        hull(mb, [b + V(dx, 0, dz) for dx in (-0.12, 0.12) for dz in (-0.12, 0.12)] + [b + V(0, 0.45 + rnd.uniform(0, 0.2), 0)], G_ORNG if k % 2 else G_ORNG_HI)
    return mb


def build_fence():
    """Звено железной ограды псарни (вдоль X, длина 2.0) с каменной тумбой на конце x = +1."""
    mb = MB()
    cbox(mb, (1.0, 0.65, 0), (0.4, 1.3, 0.4), 0.04, SK, SK_HI)
    hull(mb, [V(1.0 + dx, 1.3, dz) for dx in (-0.22, 0.22) for dz in (-0.22, 0.22)] + [V(1.0, 1.55, 0)], SK_HI)
    for y in (0.15, 1.05):
        cbox(mb, (0.0, y, 0), (1.6, 0.06, 0.06), 0.012, IRON, IRON_HI)
    for k in range(8):
        x = -0.8 + k * 1.6 / 7
        cbox(mb, (x, 0.65, 0), (0.035, 1.25, 0.035), 0.008, IRON, IRON_HI)
        hull(mb, [V(x + dx, 1.27, dz) for dx in (-0.04, 0.04) for dz in (-0.04, 0.04)] + [V(x, 1.45, 0)], IRON_HI)
    return mb


def build_kennel_cage():
    """Клетка псарни: решётчатый ящик на каменном основании, засов, шипы сверху."""
    mb = MB()
    W_, D_, H = 2.4, 2.0, 2.0
    cbox(mb, (0, 0.1, 0), (W_ + 0.2, 0.2, D_ + 0.2), 0.03, SK_DK, SK)
    for (x0, z0, x1, z1) in ((-W_ / 2, -D_ / 2, W_ / 2, -D_ / 2), (W_ / 2, -D_ / 2, W_ / 2, D_ / 2), (W_ / 2, D_ / 2, -W_ / 2, D_ / 2), (-W_ / 2, D_ / 2, -W_ / 2, -D_ / 2)):
        L = math.hypot(x1 - x0, z1 - z0)
        n = int(L / 0.2)
        for k in range(n):
            t = k / n
            x = x0 + (x1 - x0) * t; z = z0 + (z1 - z0) * t
            cbox(mb, (x, 0.2 + H / 2, z), (0.04, H, 0.04), 0.008, IRON, IRON_HI)
        for y in (0.25, 0.2 + H):
            cbox(mb, ((x0 + x1) / 2, y, (z0 + z1) / 2), (abs(x1 - x0) + 0.06, 0.07, abs(z1 - z0) + 0.06), 0.012, IRON_HI, IRON_HI)
    for k in range(5):
        cbox(mb, (-W_ / 2 + k * W_ / 4, 0.2 + H, 0), (0.05, 0.05, D_), 0.008, IRON, IRON_HI)
    for k in range(6):
        x = -W_ / 2 + 0.2 + k * (W_ - 0.4) / 5
        hull(mb, [V(x + dx, 0.24 + H, -D_ / 2 + dz) for dx in (-0.04, 0.04) for dz in (-0.04, 0.04)] + [V(x, 0.5 + H, -D_ / 2)], IRON_HI)
    cbox(mb, (W_ / 2 + 0.05, 1.1, -0.3), (0.06, 0.12, 0.5), 0.01, IRON_HI, C(0x8a8898))
    return mb


# ======================================================================
#                      ПЛАЦ: МИШЕНИ, ЧУЧЕЛА, СТОЙКИ, КОСТРЫ
# ======================================================================
def build_target():
    """Мишень для лучников: соломенный круг с кольцами на треноге (лицо к +X)."""
    mb = MB()
    for e in (-1, 1):
        tube(mb, [V(-0.1, 0, e * 0.5), V(0.1, 1.55, 0)], 0.04, 0.035, WOOD_DK, WOOD, segs=4)
    tube(mb, [V(-0.7, 0, 0), V(0.0, 1.3, 0)], 0.04, 0.035, WOOD_DK, WOOD, segs=4)
    c = V(0.12, 1.25, 0)
    cols = [STRAW, C(0xe8e0d0), C(0xb02828), C(0xe8e0d0), C(0xb02828)]
    rs = [0.6, 0.48, 0.36, 0.24, 0.12]
    for k, r in enumerate(rs):
        pts = circle_pts(c + V(0.086 + 0.004 * k, 0, 0), V(0, 1, 0), V(0, 0, 1), r, 16)
        mb.poly(pts, cols[k], V(1, 0, 0))
    lathe_disc = MB()
    lathe(lathe_disc, [(0.0, -0.08), (0.6, -0.08), (0.62, 0.0), (0.6, 0.08), (0.0, 0.08)], 16, STRAW, colf=lambda j: STRAW_HI if j == 1 else STRAW)
    lathe_disc.xform(lambda p: V(c.x + p.y, c.y + p.x, c.z + p.z))   # ось диска — X (зеркальная перестановка — нормали ниже переориентированы)
    for f, cols_ in lathe_disc.f:
        pts = [lathe_disc.v[i] for i in f]
        cen = sum(pts, Vector()) / len(pts)
        mb.poly(pts, cols_[0], cen - c)
    return mb


def build_dummy():
    """Тренировочное чучело: столб, соломенное тело, перекладина-руки, голова-мешок с ведром."""
    mb = MB()
    cbox(mb, (0, 0.06, 0), (0.6, 0.12, 0.6), 0.02, WOOD_DK, WOOD)
    tube(mb, [V(0, 0.1, 0), V(0, 1.9, 0)], 0.06, 0.05, WOOD, WOOD_HI, segs=6)
    lathe(mb, [(0.0, 0.7), (0.22, 0.75), (0.28, 1.0), (0.26, 1.35), (0.2, 1.5), (0.0, 1.55)], 8, STRAW, colf=lambda j: STRAW_HI if j % 2 else STRAW)
    for y in (0.9, 1.2):
        lathe(mb, [(0.285, y - 0.03), (0.29, y), (0.285, y + 0.03)], 8, C(0x6a4a2a), cap0=False, cap1=False)
    tube(mb, [V(-0.65, 1.38, 0), V(0.65, 1.38, 0)], 0.05, 0.05, WOOD, WOOD_HI, segs=5)
    for s in (-1, 1):
        lathe(mb, [(0.0, -0.1), (0.09, -0.08), (0.1, 0.05), (0.0, 0.1)], 6, STRAW, c=(s * 0.68, 1.38, 0))
    lathe(mb, [(0.0, 1.55), (0.15, 1.58), (0.18, 1.72), (0.14, 1.86), (0.0, 1.9)], 8, C(0xb89a68))
    lathe(mb, [(0.15, 1.82), (0.19, 1.86), (0.17, 2.05), (0.0, 2.06)], 8, IRON, colf=lambda j: IRON_HI if j == 1 else IRON)
    mb.poly([V(-0.09, 1.74, -0.19), V(-0.02, 1.74, -0.19), V(-0.055, 1.8, -0.19)], C(0x201010), V(0, 0, -1))
    mb.poly([V(0.02, 1.74, -0.19), V(0.09, 1.74, -0.19), V(0.055, 1.8, -0.19)], C(0x201010), V(0, 0, -1))
    return mb


def build_rack_spears():
    """Стойка с копьями и алебардами (вдоль Z, длина 2.4)."""
    mb = MB()
    for z in (-1.1, 1.1):
        cbox(mb, (0, 0.8, z), (0.12, 1.6, 0.12), 0.02, WOOD_DK, WOOD)
        cbox(mb, (0, 0.06, z), (0.6, 0.12, 0.16), 0.02, WOOD_DK, WOOD)
    cbox(mb, (0, 1.5, 0), (0.1, 0.1, 2.36), 0.02, WOOD, WOOD_HI)
    cbox(mb, (0, 0.35, 0), (0.3, 0.08, 2.3), 0.02, WOOD, WOOD_HI)
    for k in range(7):
        z = -0.95 + k * 0.32
        tilt = 0.08 * (k % 2 - 0.5)
        b = V(0.05, 0.35, z); t = V(0.05 + tilt, 2.6, z)
        tube(mb, [b, t], 0.022, 0.02, WOOD_HI if k % 2 else WOOD, segs=4)
        if k % 3 == 2:
            hull(mb, [t + V(0, -0.1, dz) for dz in (-0.03, 0.03)] + [t + V(0.18, -0.15, 0), t + V(-0.05, -0.3, 0), t + V(0, 0.3, 0)], C(0x9a98ac))
        else:
            hull(mb, [t + V(dx, 0, dz) for dx in (-0.035, 0.035) for dz in (-0.02, 0.02)] + [t + V(0, 0.32, 0)], C(0x9a98ac))
    return mb


def build_rack_weapons():
    """Стойка с мечами и топорами (вдоль Z, длина 1.8): лезвия вверх."""
    mb = MB()
    for z in (-0.85, 0.85):
        cbox(mb, (0, 0.55, z), (0.1, 1.1, 0.1), 0.02, WOOD_DK, WOOD)
    cbox(mb, (0, 0.05, 0), (0.5, 0.1, 1.9), 0.02, WOOD_DK, WOOD)
    cbox(mb, (0, 0.95, 0), (0.12, 0.08, 1.8), 0.02, WOOD, WOOD_HI)
    for k in range(5):
        z = -0.7 + k * 0.35
        if k % 2 == 0:
            cbox(mb, (0, 0.55, z), (0.02, 0.9, 0.07), 0.008, C(0x9a98ac), C(0xc8c8d8))
            cbox(mb, (0, 1.03, z), (0.05, 0.04, 0.2), 0.01, IRON, IRON_HI)
            tube(mb, [V(0, 1.05, z), V(0, 1.25, z)], 0.018, 0.018, C(0x4a2a1a), segs=4)
        else:
            tube(mb, [V(0, 0.1, z), V(0, 1.3, z)], 0.022, 0.02, WOOD, WOOD_HI, segs=4)
            hull(mb, [V(-0.01, 1.05, z - 0.02), V(-0.01, 1.3, z - 0.02), V(0.01, 1.05, z - 0.02), V(0.01, 1.3, z - 0.02), V(0, 0.98, z - 0.26), V(0, 1.38, z - 0.26)], C(0x9a98ac))
    return mb


def build_firepit():
    """Кострище: кольцо камней, поленья, горящие угли."""
    mb = MB()
    rnd = random.Random(19)
    for k in range(10):
        a = 2 * math.pi * k / 10
        c = V(0.75 * math.sin(a), 0.0, 0.75 * math.cos(a))
        hull(mb, [c + V(rnd.uniform(-0.18, 0.18), 0, rnd.uniform(-0.18, 0.18)) for _ in range(5)] + [c + V(0, rnd.uniform(0.18, 0.28), 0)],
             lambda n: SK_HI if n.y > 0.5 else SK)
    for k in range(5):
        a = 2 * math.pi * k / 5 + 0.3
        tube(mb, [V(0.55 * math.sin(a), 0.06, 0.55 * math.cos(a)), V(0.05 * math.sin(a + 1), 0.35, 0.05 * math.cos(a + 1))], 0.08, 0.06, WOOD_DK, WOOD, segs=5)
    for k in range(7):
        b = V(rnd.uniform(-0.3, 0.3), 0.08, rnd.uniform(-0.3, 0.3))
        hull(mb, [b + V(dx, 0, dz) for dx in (-0.14, 0.14) for dz in (-0.14, 0.14)] + [b + V(0, 0.55 + rnd.uniform(0, 0.35), 0)], G_ORNG if k % 2 else G_ORNG_HI)
    return mb


def build_barricade():
    """Рогатка: два скрещённых бревна с заострёнными кольями (вдоль X, длина 2.4)."""
    mb = MB()
    tube(mb, [V(-1.2, 0.45, 0), V(1.2, 0.45, 0)], 0.09, 0.09, WOOD_DK, WOOD, segs=6)
    for k in range(5):
        x = -1.0 + k * 0.5
        for e in (-1, 1):
            a = V(x, 0.45, 0)
            tip = a + V(0, 0.75, e * 0.75)
            base = a - (tip - a) * 0.4
            tube(mb, [base, tip], 0.06, 0.02, WOOD, C(0xd0b890), segs=5, cap1=True)
    return mb


def build_canopy():
    """Шатёр с красной крышей над столом (у казарм)."""
    mb = MB()
    for x in (-1.5, 1.5):
        for z in (-1.2, 1.2):
            cbox(mb, (x, 1.25, z), (0.12, 2.5, 0.12), 0.02, WOOD_DK, WOOD)
    for k in range(8):
        a0 = k / 8; a1 = (k + 1) / 8
        for s in (-1, 1):
            mb.poly([V(-1.8 + 3.6 * a0, 2.5, s * 1.5), V(-1.8 + 3.6 * a1, 2.5, s * 1.5), V(-1.8 + 3.6 * a1, 3.3, 0), V(-1.8 + 3.6 * a0, 3.3, 0)],
                    CLOTH_R if k % 2 else CLOTH_R2, V(0, 0.6, s))
            mb.poly([V(-1.8 + 3.6 * a0, 3.3, 0), V(-1.8 + 3.6 * a1, 3.3, 0), V(-1.8 + 3.6 * a1, 2.5, s * 1.5), V(-1.8 + 3.6 * a0, 2.5, s * 1.5)],
                    kmul(CLOTH_R2, 0.7), V(0, -0.6, -s))
        for s in (-1, 1):
            z = s * 1.5
            mb.poly([V(-1.8 + 3.6 * a0, 2.5, z), V(-1.8 + 3.6 * a1, 2.5, z), V(-1.8 + 3.6 * (a0 + a1) / 2, 2.2, z)], CLOTH_R2, V(0, 0, s))
    cbox(mb, (0, 0.8, 0), (2.4, 0.1, 1.2), 0.02, WOOD_HI, WOOD_HI)
    for x in (-1.0, 1.0):
        for z in (-0.45, 0.45):
            cbox(mb, (x, 0.4, z), (0.08, 0.8, 0.08), 0.01, WOOD_DK, WOOD)
    return mb


def build_woodpile():
    """Поленница у стены."""
    mb = MB()
    for row in range(4):
        for k in range(7 - row):
            z = -1.2 + (k + row * 0.5) * 0.4
            tube(mb, [V(-0.5, 0.2 + row * 0.34, z), V(0.5, 0.2 + row * 0.34, z)], 0.17, 0.17, WOOD, WOOD_HI, segs=6)
    return mb


# ======================================================================
#                         ФОН: СКАЛЫ, ГОРЫ, НЕБО
# ======================================================================
def jag(mb, rnd, cx, cz, w, d, h, col, hi, dk):
    pts = []
    for k in range(9):
        a = 2 * math.pi * k / 9
        pts.append(V(cx + math.cos(a) * w * rnd.uniform(0.7, 1.0), Y0 - 1.0, cz + math.sin(a) * d * rnd.uniform(0.7, 1.0)))
    for k in range(5):
        a = 2 * math.pi * k / 5 + 0.3
        pts.append(V(cx + math.cos(a) * w * 0.45, Y0 + h * rnd.uniform(0.55, 0.85), cz + math.sin(a) * d * 0.45))
    pts.append(V(cx + rnd.uniform(-w, w) * 0.2, Y0 + h, cz + rnd.uniform(-d, d) * 0.2))
    hull(mb, pts, lambda n: hi if n.y > 0.55 else (col if n.y > -0.2 else dk))


def build_cliffs():
    """Скалы за стенами: горная гряда за воротами, утёс за казармами, хребты по бокам."""
    mb = MB()
    rnd = random.Random(91)
    for k in range(14):
        x = -70 + k * 11 + rnd.uniform(-3, 3)
        jag(mb, rnd, x, FAR_Z - 26 - rnd.uniform(0, 14), rnd.uniform(9, 14), rnd.uniform(7, 10), rnd.uniform(16, 32), ROCK, ROCK_HI, ROCK_DK)
    for k in range(6):
        z = -26 + k * 8
        jag(mb, rnd, -21 - rnd.uniform(0, 5), z, rnd.uniform(6, 8), rnd.uniform(6, 8), rnd.uniform(22, 34), ROCK, ROCK_HI, ROCK_DK)
        jag(mb, rnd, 30 + rnd.uniform(0, 8), z, rnd.uniform(7, 10), rnd.uniform(7, 9), rnd.uniform(10, 18), ROCK, ROCK_HI, ROCK_DK)
    # дальние вершины — бледнее (дымка)
    for k in range(9):
        x = -90 + k * 22 + rnd.uniform(-5, 5)
        jag(mb, rnd, x, FAR_Z - 70 - rnd.uniform(0, 15), rnd.uniform(14, 20), rnd.uniform(10, 14), rnd.uniform(30, 48), C(0x4a4c60), C(0x5e6078), C(0x3a3c4c))
    return mb


def build_sky():
    """Купол неба: грозовой градиент (светится — без затенения), тёмные тучи, багровые отсветы у горизонта."""
    mb = MB()
    R = 160.0
    rings = [(0.0, R * 0.995), (0.08, R * 0.96), (0.2, R * 0.86), (0.38, R * 0.7), (0.6, R * 0.45), (0.85, R * 0.18), (1.0, 0.0)]
    n = 24
    cols = [G(0x6a4a5a), G(0x5a4a64), G(0x48405a), G(0x3a364e), G(0x2e2c42), G(0x262438), G(0x222034)]
    for j in range(len(rings) - 1):
        (t0, r0), (t1, r1) = rings[j], rings[j + 1]
        y0 = Y0 - 10 + R * 0.55 * t0 ** 0.8; y1 = Y0 - 10 + R * 0.55 * t1 ** 0.8
        for i in range(n):
            a0 = 2 * math.pi * i / n; a1 = 2 * math.pi * (i + 1) / n
            pts = [V(r0 * math.sin(a0), y0, r0 * math.cos(a0)), V(r0 * math.sin(a1), y0, r0 * math.cos(a1)),
                   V(r1 * math.sin(a1), y1, r1 * math.cos(a1)), V(r1 * math.sin(a0), y0 if r1 == 0 else y1, r1 * math.cos(a0))]
            if r1 == 0:
                pts = pts[:3]
            mb.poly(pts, cols[j], -(sum(pts, Vector()) / len(pts)))
    rnd = random.Random(99)
    for k in range(26):
        a = rnd.uniform(-1.9, 1.9) + math.pi
        r = rnd.uniform(95, 110)
        c = V(r * math.sin(a), rnd.uniform(4, 24), r * math.cos(a))
        t = V(math.cos(a), 0, -math.sin(a))
        w = rnd.uniform(14, 30); h = rnd.uniform(4, 9)
        col = G(0x2a2638) if rnd.random() < 0.6 else G(0x3a3248)
        pts = [c + t * (w * math.cos(2 * math.pi * e / 8)) + V(0, h * math.sin(2 * math.pi * e / 8) * (0.6 if e > 4 else 1.0), 0) for e in range(8)]
        mb.poly(pts, col, -c)
    return mb


def build_castle():
    """Всё неподвижное каменное одним мешем (1 вызов отрисовки + контур): балкон, казармы, стены, надвратные башни."""
    mb = MB()
    for f in (build_balcony, build_barracks, build_far_wall, build_gatehouse, build_east_wall):
        mb.add(f())
    return mb


BUILD = [
    ("bk_ground", build_ground, None),
    ("bk_castle", build_castle, None),
    ("bk_railing", build_railing, None),
    ("bk_round_tower", build_round_tower, None),
    ("bk_trebuchet", build_trebuchet, None),
    ("bk_stall", build_stall, None),
    ("bk_forge", build_forge, None),
    ("bk_cauldron_fire", build_cauldron_fire, None),
    ("bk_fence", build_fence, None),
    ("bk_kennel_cage", build_kennel_cage, None),
    ("bk_target", build_target, None),
    ("bk_dummy", build_dummy, None),
    ("bk_rack_spears", build_rack_spears, None),
    ("bk_rack_weapons", build_rack_weapons, None),
    ("bk_firepit", build_firepit, None),
    ("bk_barricade", build_barricade, None),
    ("bk_canopy", build_canopy, None),
    ("bk_woodpile", build_woodpile, None),
    ("bk_cliffs", build_cliffs, None),
    ("bk_sky", build_sky, None),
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
