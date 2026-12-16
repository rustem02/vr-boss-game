# Тронный зал Владыки — модульный набор для Godot.
# Запуск (без интерфейса Blender):
#   blender -b --factory-startup -P tools/blender/throne_hall.py -- assets/hall/throne_hall.glb
#
# Зал — готический неф с боковыми нефами (по референсу): два ряда пучковых колонн, стрельчатая аркада,
# трифорий и окна наверху, нервюрные своды; в боковых нефах — высокие окна-ланцеты с витражами и двери в комнаты;
# в конце нефа — лестница с резными парапетами к помосту с троном, напротив — портал ворот с тройным окном.
#
# Координаты — как в Godot: X вправо, Y вверх, Z к трону (+Z), ворота на −Z.
# Модули правой стороны (x > 0) строятся в мировой ориентации, левые — их зеркало (суффикс _L):
# в Godot они ставятся только сдвигом, без поворота.
# Цвет — в вершинах (аниме-стиль: плоские тона, светлые фаски, «запечённая» тень снизу), текстур нет:
# такие меши режет и колет Destruct, и обломки сохраняют окраску.
import bpy, bmesh, math, random, sys
from mathutils import Vector

OUT = sys.argv[sys.argv.index("--") + 1] if "--" in sys.argv else "throne_hall.glb"
random.seed(1666)

# ---------- размеры зала (те же в src/world.gd) ----------
BAY = 5.0                         # шаг колонн
PIER_X = 6.5                      # линия колонн нефа
PIER_Z = (-10.0, -5.0, 0.0, 5.0, 10.0)
Z_GATE, Z_END = -15.0, 15.0       # торцевые стены (внутренние грани)
AISLE_X = 11.5                    # стены боковых нефов (внутренняя грань)
WALL_T = 0.9                      # толщина стены нефа над аркадой
NAVE_X = PIER_X - WALL_T / 2      # 6.05 — грань стены нефа
PIER_R = 0.82                     # радиус пучка колонн
CAP_Y = 6.3                       # низ капители
SPRING = 6.9                      # пята аркады и сводов боковых нефов
ARC_HW, ARC_H, ARC_D = 1.7, 2.6, 0.7       # аркада: полупролёт в свету, подъём, глубина кольца
TRI_Y0, TRI_Y1 = 10.5, 12.3                # трифорий
CL_HW, CL_SILL, CL_SPRING, CL_APEX = 0.85, 12.6, 14.3, 15.4   # окна верхнего яруса
NV_SPRING, NV_H, NV_WALL_H = 15.0, 6.3, 3.2                  # свод нефа: пята, подъём, щековая арка
NV_TOP = NV_SPRING + NV_H                                    # 21.3
AW_HW, AW_SILL, AW_SPRING, AW_APEX = 0.85, 4.6, 7.0, 8.6     # окна боковых нефов
AV_H = 2.6                                                   # подъём свода бокового нефа
AV_TOP = SPRING + AV_H                                       # 9.5
AV_X0, AV_X1 = 0.3, 4.55        # свод бокового нефа: от стены до стены нефа (в координатах пролёта, внутрь зала)
RESP_HW = 0.45                  # полуширина пилястры стены бокового нефа
LOW_TOP = AW_SILL - 0.2         # верх нижней кладки бокового нефа (4.4)
DOOR_HW, DOOR_TOP = 1.45, 3.9   # проём двери в комнату
STAIR_Z0, STAIR_N, STAIR_T, STAIR_R = 6.4, 6, 0.4, 0.14
DAIS_Z0 = STAIR_Z0 + STAIR_N * STAIR_T     # 8.8
DAIS_Y = STAIR_N * STAIR_R                 # 0.84
DAIS_HX, STAIR_HX = 5.3, 4.4
BAL_X0, BAL_X1 = 4.4, 4.8                  # парапеты лестницы
BAL_Z0, BAL_Z1 = 6.0, 10.4
PATH_HX, BAND_W = 2.6, 0.45                # дорога к трону и рунные полосы по бокам
GATE_HW, GATE_SPRING, GATE_APEX = 2.5, 5.0, 8.0
UPPER = [(-2.7, 0.7, 11.0, 14.6, 16.2), (0.0, 0.95, 10.6, 15.6, 17.6), (2.7, 0.7, 11.0, 14.6, 16.2)]  # тройное окно торцов


# ---------- цвет ----------
import os
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from kit import *  # noqa: E402,F401,F403

ALL_PIERS = [(s * PIER_X, z) for s in (-1, 1) for z in PIER_Z + (Z_GATE, Z_END)]


def rect_dist(px, pz, x0, x1, z0, z1):
    return math.hypot(max(x0 - px, 0.0, px - x1), max(z0 - pz, 0.0, pz - z1))


def floor_ao(p):
    k = 1.0
    k *= 1.0 - 0.3 * smooth(AISLE_X - 1.6, AISLE_X, abs(p.x))
    k *= 1.0 - 0.25 * smooth(Z_GATE + 1.6, Z_GATE, p.z)
    k *= 1.0 - 0.2 * smooth(Z_END - 1.6, Z_END, p.z)
    if abs(p.x) > PIER_X + 0.3:
        k *= 0.86
    d = min(math.hypot(p.x - x, p.z - z) for x, z in ALL_PIERS)
    k *= 0.56 + 0.44 * smooth(PIER_R + 0.05, PIER_R + 1.4, d)
    d2 = min(rect_dist(p.x, p.z, -BAL_X1, BAL_X1, BAL_Z0, Z_END), rect_dist(p.x, p.z, -DAIS_HX, DAIS_HX, DAIS_Z0, Z_END))
    k *= 0.78 + 0.22 * smooth(0.0, 0.9, d2)
    return k


def slab(mb, x0, x1, z0, z1, col, y=0.0, g=0.03, b=0.04, depth=0.035, sh=(0.8, 0.95, 1.2, 0.95)):
    """Плита пола: лицо на высоте y, фаски к затирке. sh — тона фасок: к −z, +x, +z, −x."""
    top = [V(x0 + g + b, y, z0 + g + b), V(x1 - g - b, y, z0 + g + b), V(x1 - g - b, y, z1 - g - b), V(x0 + g + b, y, z1 - g - b)]
    bot = [V(x0 + g, y - depth, z0 + g), V(x1 - g, y - depth, z0 + g), V(x1 - g, y - depth, z1 - g), V(x0 + g, y - depth, z1 - g)]
    mb.poly(top, col, UP)
    for i in range(4):
        j = (i + 1) % 4
        mb.poly([bot[i], bot[j], top[j], top[i]], kmul(col, sh[i]), UP)


def build_floor():
    mb = MB(ao=floor_ao)
    rnd = random.Random(11)
    e = 0.6
    mb.poly([V(-AISLE_X - e, -0.04, Z_GATE - e), V(AISLE_X + e, -0.04, Z_GATE - e),
             V(AISLE_X + e, -0.04, Z_END + e), V(-AISLE_X - e, -0.04, Z_END + e)], ST_DD, UP)

    def fill(x0, x1, z0, z1):
        x = x0
        while x < x1 - 1e-6:
            b = min(x1, x + rnd.uniform(0.6, 1.15))
            if x1 - b < 0.35:
                b = x1
            col = kmul(FLOOR, rnd.uniform(0.8, 1.14))
            r = rnd.random()
            if r < 0.08:
                col = cmix(col, C(0x434a5e), 0.55)     # тёмный, сырой камень
            elif r < 0.12:
                col = cmix(col, C(0x6e6a6a), 0.5)      # тёплый, стёртый
            slab(mb, x, b, z0, z1, col, g=0.025, b=0.035)
            x = b
    outer = PATH_HX + BAND_W
    n1 = 30
    for i in range(n1):
        z0 = Z_GATE + (STAIR_Z0 - Z_GATE) * i / n1
        z1 = Z_GATE + (STAIR_Z0 - Z_GATE) * (i + 1) / n1
        fill(-AISLE_X, -outer, z0, z1)
        fill(outer, AISLE_X, z0, z1)
    n2 = 12
    for i in range(n2):
        z0 = STAIR_Z0 + (Z_END - STAIR_Z0) * i / n2
        z1 = STAIR_Z0 + (Z_END - STAIR_Z0) * (i + 1) / n2
        inner = BAL_X1 if z0 < DAIS_Z0 else DAIS_HX
        fill(-AISLE_X, -inner, z0, z1)
        fill(inner, AISLE_X, z0, z1)
    # дорога к трону — крупные светлые плиты
    nP = 24
    for i in range(nP):
        z0 = Z_GATE + (STAIR_Z0 - Z_GATE) * i / nP
        z1 = Z_GATE + (STAIR_Z0 - Z_GATE) * (i + 1) / nP
        cuts = [-PATH_HX, -0.65, 0.65, PATH_HX] if i % 2 == 0 else [-PATH_HX, -1.3, 0.0, 1.3, PATH_HX]
        for k in range(len(cuts) - 1):
            slab(mb, cuts[k], cuts[k + 1], z0, z1, kmul(PATH, rnd.uniform(0.9, 1.1)), b=0.05)
    # рунные полосы вдоль дороги — длинные тёмные камни (руны светятся поверх, hall_floor_runes)
    nb = 13
    for s in (-1, 1):
        xa, xb = sorted((s * PATH_HX, s * outer))
        for i in range(nb):
            z0 = Z_GATE + (STAIR_Z0 - Z_GATE) * i / nb
            z1 = Z_GATE + (STAIR_Z0 - Z_GATE) * (i + 1) / nb
            slab(mb, xa, xb, z0, z1, kmul(BAND, rnd.uniform(0.95, 1.05)), b=0.03)
    return mb


GLYPHS = [
    [((0, 0), (0, 1)), ((0, 0.6), (0.5, 1)), ((0, 0.3), (0.5, 0.7))],
    [((0, 0), (0, 1)), ((0, 1), (0.5, 0.5)), ((0.5, 0.5), (0, 0.3))],
    [((0.25, 0), (0.25, 1)), ((0, 0.75), (0.5, 0.25))],
    [((0, 0), (0.25, 1)), ((0.25, 1), (0.5, 0)), ((0.1, 0.45), (0.4, 0.45))],
    [((0, 0), (0, 1)), ((0.5, 0), (0.5, 1)), ((0, 1), (0.5, 0))],
    [((0.25, 0), (0.25, 1)), ((0, 0.5), (0.25, 1)), ((0.5, 0.5), (0.25, 1))],
    [((0, 0.5), (0.25, 1)), ((0.25, 1), (0.5, 0.5)), ((0.5, 0.5), (0.25, 0)), ((0.25, 0), (0, 0.5))],
    [((0, 0), (0, 1)), ((0, 0.5), (0.5, 1)), ((0, 0.5), (0.5, 0))],
]


def glyph(mb, g, frame, w, col, up):
    for a, b in g:
        a = Vector(a); b = Vector(b)
        d = b - a
        if d.length < 1e-6:
            continue
        nrm = Vector((-d.y, d.x)).normalized() * w / 2
        mb.poly([frame(p) for p in (a - nrm, b - nrm, b + nrm, a + nrm)], col, up)


def build_floor_runes():
    """Светящиеся руны (без освещения): полосы вдоль дороги, полоса у верха лестницы, подступёнки."""
    mb = MB()
    i = 0
    for s in (-1, 1):
        cx = s * (PATH_HX + BAND_W / 2)
        zc = Z_GATE + 0.5
        while zc < STAIR_Z0 - 0.3:
            def fr(p, zc=zc, cx=cx):
                return V(cx + (p.x - 0.25) * 0.3, 0.004, zc - (p.y - 0.5) * 0.32)
            glyph(mb, GLYPHS[(i * 5 + i // 3) % len(GLYPHS)], fr, 0.045, C(0x8a5ad8), UP)
            zc += 0.5
            i += 1
    # полоса рун на помосте за верхней ступенью
    x = -3.0
    while x <= 3.0 + 1e-6:
        def fr(p, x=x):
            return V(x + (p.x - 0.25) * 0.3, DAIS_Y + 0.004, DAIS_Z0 + 0.42 + (p.y - 0.5) * 0.32)
        glyph(mb, GLYPHS[(i * 3) % len(GLYPHS)], fr, 0.045, C(0xc890ff), UP)
        x += 0.4
        i += 1
    # подступёнки
    for k in range(1, STAIR_N + 1):
        z = STAIR_Z0 + (k - 1) * STAIR_T - 0.004
        y0 = (k - 1) * STAIR_R
        x = -3.1
        while x <= 3.1 + 1e-6:
            def fr(p, x=x, y0=y0, z=z):
                return V(x + (p.x - 0.25) * 0.16, y0 + 0.025 + p.y * 0.08, z)
            glyph(mb, GLYPHS[(i * 7) % len(GLYPHS)], fr, 0.02, C(0xd9a0ff), V(0, 0, -1))
            x += 0.31
            i += 1
    return mb


# ======================================================================
#                       ЛЕСТНИЦА, ПОМОСТ, ПАРАПЕТЫ
# ======================================================================
def build_dais():
    mb = MB(ao=lambda p: 0.7 + 0.3 * smooth(-0.1, DAIS_Y + 0.2, p.y))
    rnd = random.Random(21)
    for k in range(1, STAIR_N + 1):
        z0 = STAIR_Z0 + (k - 1) * STAIR_T
        y0, y1 = (k - 1) * STAIR_R, k * STAIR_R
        mb.poly([V(-STAIR_HX, y0, z0), V(STAIR_HX, y0, z0), V(STAIR_HX, y1 - 0.035, z0), V(-STAIR_HX, y1 - 0.035, z0)],
                kmul(ST_DK, 1.2), V(0, 0, -1))
        cuts = [-STAIR_HX]
        while cuts[-1] < STAIR_HX - 1e-6:
            b = min(STAIR_HX, cuts[-1] + rnd.uniform(1.2, 1.9))
            if STAIR_HX - b < 0.5:
                b = STAIR_HX
            cuts.append(b)
        for j in range(len(cuts) - 1):
            slab(mb, cuts[j], cuts[j + 1], z0, z0 + STAIR_T, kmul(ST_MD, rnd.uniform(0.9, 1.1)), y=y1,
                 g=0.012, b=0.03, depth=0.035, sh=(1.3, 0.95, 0.8, 0.95))
    # боковины лестницы (за парапетами)
    prof = [(STAIR_Z0, 0.0)]
    for k in range(1, STAIR_N + 1):
        z0 = STAIR_Z0 + (k - 1) * STAIR_T
        prof += [(z0, k * STAIR_R), (z0 + STAIR_T, k * STAIR_R)]
    prof += [(DAIS_Z0, 0.0)]
    for s in (-1, 1):
        mb.poly([V(s * STAIR_HX, y, z) for z, y in prof], ST_DK, V(s, 0, 0))
    # тело помоста: бока к боковым нефам и фасад по сторонам лестницы
    top = DAIS_Y - 0.12
    for s in (-1, 1):
        ashlar(mb, plane_x(s * DAIS_HX), V(s, 0, 0), DAIS_Z0, Z_END, 0.0, top, base=ST_MD, sw=1.3, sh=0.36,
               seed=3 + s, bevel=0.03)
        xa, xb = sorted((s * BAL_X0, s * DAIS_HX))
        ashlar(mb, plane_z(DAIS_Z0), V(0, 0, -1), xa, xb, 0.0, top, base=ST_MD, sw=0.9, sh=0.36, seed=7 + s, bevel=0.03)
        # карниз по краю
        cbox(mb, (s * (DAIS_HX + 0.03), DAIS_Y - 0.06, (DAIS_Z0 + Z_END) / 2), (0.14, 0.12, Z_END - DAIS_Z0 + 0.14), 0.03, ST_HI, ST_LT)
        cbox(mb, (s * (BAL_X0 + DAIS_HX) / 2 + s * 0.03, DAIS_Y - 0.06, DAIS_Z0 - 0.03), (DAIS_HX - BAL_X0 + 0.06, 0.12, 0.14), 0.03, ST_HI, ST_LT)
    # верх помоста: тёмная полоса рун за лестницей, дальше — плиты в шахматку
    zb = DAIS_Z0 + 0.84
    slab(mb, -STAIR_HX, STAIR_HX, DAIS_Z0, zb, BAND, y=DAIS_Y, b=0.03)
    for s in (-1, 1):
        xa, xb = sorted((s * STAIR_HX, s * DAIS_HX))
        slab(mb, xa, xb, DAIS_Z0, zb, kmul(ST_MD, 0.95), y=DAIS_Y)
    nx, nz = 8, 5
    for i in range(nx):
        for j in range(nz):
            x0 = -DAIS_HX + 2 * DAIS_HX * i / nx
            x1 = -DAIS_HX + 2 * DAIS_HX * (i + 1) / nx
            z0 = zb + (Z_END - zb) * j / nz
            z1 = zb + (Z_END - zb) * (j + 1) / nz
            col = ST_MD if (i + j) % 2 == 0 else kmul(ST_DK, 1.25)
            slab(mb, x0, x1, z0, z1, kmul(col, rnd.uniform(0.93, 1.07)), y=DAIS_Y)
    return mb


def rail_y(z):
    """Верх наклонного парапета вдоль лестницы."""
    return 1.0 + (STAIR_R / STAIR_T) * (z - STAIR_Z0)


def carved(mb, P, out, l, r, b, t, top_l=None, top_r=None):
    """Резная панель: светлая рамка, тёмное углубление, ромб-руна в центре. Верх может быть наклонным."""
    tl = top_l if top_l is not None else t
    tr = top_r if top_r is not None else t
    out = Vector(out)
    e1, e2 = 0.004, 0.008
    mb.poly([P(l, b) + out * e1, P(r, b) + out * e1, P(r, tr) + out * e1, P(l, tl) + out * e1], ST_HI, out)
    d = 0.07
    mb.poly([P(l + d, b + d) + out * e2, P(r - d, b + d) + out * e2, P(r - d, tr - d) + out * e2, P(l + d, tl - d) + out * e2], ST_DK, out)
    cx = (l + r) / 2
    cy = (b + (tl + tr) / 2) / 2
    w = min(r - l, (tl + tr) / 2 - b) * 0.28
    mb.poly([P(cx, cy - w) + out * 0.012, P(cx + w * 0.7, cy) + out * 0.012, P(cx, cy + w) + out * 0.012, P(cx - w * 0.7, cy) + out * 0.012], ST_MD, out)
    w2 = w * 0.4
    mb.poly([P(cx, cy - w2) + out * 0.016, P(cx + w2 * 0.7, cy) + out * 0.016, P(cx, cy + w2) + out * 0.016, P(cx - w2 * 0.7, cy) + out * 0.016], C(0x6a3aa0), out)


def build_balustrade():
    """Правый парапет лестницы (x > 0): нижняя тумба, наклонный парапет, прямой участок на помосте, верхняя тумба."""
    mb = MB(ao=lambda p: 0.66 + 0.34 * smooth(0.0, 1.3, p.y))
    xc = (BAL_X0 + BAL_X1) / 2
    hw = (BAL_X1 - BAL_X0) / 2
    # нижняя тумба
    nz0, nz1 = BAL_Z0, BAL_Z0 + 0.62
    cbox(mb, (xc, 0.62, (nz0 + nz1) / 2), (0.6, 1.24, nz1 - nz0), 0.04, ST, ST_HI)
    cbox(mb, (xc, 0.08, (nz0 + nz1) / 2), (0.7, 0.16, nz1 - nz0 + 0.1), 0.03, ST_DK, ST)
    cbox(mb, (xc, 1.3, (nz0 + nz1) / 2), (0.72, 0.12, nz1 - nz0 + 0.12), 0.03, ST_HI, ST_LT)
    hull(mb, [V(xc + dx, 1.36, (nz0 + nz1) / 2 + dz) for dx in (-0.24, 0.24) for dz in (-0.24, 0.24)] + [V(xc, 1.62, (nz0 + nz1) / 2)], ST_HI)
    for (P, out, l, r) in ((plane_z(nz0), V(0, 0, -1), xc - 0.3, xc + 0.3), (plane_x(xc + 0.3), V(1, 0, 0), nz0, nz1), (plane_x(xc - 0.3), V(-1, 0, 0), nz0, nz1)):
        carved(mb, P, out, l + 0.06, r - 0.06, 0.3, 1.1)
    # наклонный парапет
    zA, zB = nz1, DAIS_Z0 - 0.2
    yA, yB = rail_y(zA), rail_y(zB)
    extrude_x(mb, [(zA, 0.0), (zB, 0.0), (zB, yB), (zA, yA)], BAL_X0, BAL_X1, ST)
    extrude_x(mb, [(zA, yA - 0.03), (zB, yB - 0.03), (zB, yB + 0.1), (zA, yA + 0.1)], BAL_X0 - 0.07, BAL_X1 + 0.07, ST_HI,
              colf=lambda i: ST_LT if i == 2 else ST_HI)
    for xf, o in ((BAL_X1, V(1, 0, 0)), (BAL_X0, V(-1, 0, 0))):
        za, zb = zA + 0.12, zB - 0.12
        carved(mb, plane_x(xf), o, za, zb, 0.32, None, rail_y(za) - 0.2, rail_y(zb) - 0.2)
    # прямой участок на помосте
    zC = BAL_Z1 - 0.62
    yC = DAIS_Y + 1.0
    extrude_x(mb, [(zB, 0.0), (zC, 0.0), (zC, yC), (zB, yC)], BAL_X0, BAL_X1, ST)
    extrude_x(mb, [(zB, yC - 0.03), (zC, yC - 0.03), (zC, yC + 0.1), (zB, yC + 0.1)], BAL_X0 - 0.07, BAL_X1 + 0.07, ST_HI,
              colf=lambda i: ST_LT if i == 2 else ST_HI)
    for xf, o in ((BAL_X1, V(1, 0, 0)), (BAL_X0, V(-1, 0, 0))):
        carved(mb, plane_x(xf), o, zB + 0.1, zC - 0.1, DAIS_Y + 0.18, yC - 0.18)
    # верхняя тумба с навершием
    tz0, tz1 = zC, BAL_Z1
    tzc = (tz0 + tz1) / 2
    cbox(mb, (xc, 1.02, tzc), (0.6, 2.04, tz1 - tz0), 0.04, ST, ST_HI)
    cbox(mb, (xc, 2.1, tzc), (0.72, 0.12, tz1 - tz0 + 0.12), 0.03, ST_HI, ST_LT)
    hull(mb, [V(xc + dx, 2.16, tzc + dz) for dx in (-0.24, 0.24) for dz in (-0.24, 0.24)] + [V(xc, 2.42, tzc)], ST_HI)
    hull(mb, [V(xc, 2.42, tzc), V(xc, 2.9, tzc)] + [V(xc + 0.12 * math.sin(a), 2.62, tzc + 0.12 * math.cos(a)) for a in (0.0, 2.1, 4.2)],
         lambda n: C(0xb070ff) if n.y > 0 else C(0x6a2aa0))
    for (P, out, l, r) in ((plane_x(xc + 0.3), V(1, 0, 0), tz0, tz1), (plane_x(xc - 0.3), V(-1, 0, 0), tz0, tz1),
                           (plane_z(tz1), V(0, 0, 1), xc - 0.3, xc + 0.3)):
        carved(mb, P, out, l + 0.06, r - 0.06, DAIS_Y + 0.2, 1.9)
    carved(mb, plane_z(tz0), V(0, 0, -1), xc - 0.24, xc + 0.24, yC + 0.12, 1.9)
    return mb


# ======================================================================
#                         КОЛОННЫ И АРКАДА
# ======================================================================
PIER_H = CAP_Y - 0.55


def build_pier_base():
    mb = MB(ao=lambda p: 0.66 + 0.34 * smooth(0, 0.5, p.y))
    prof = [(0.98, 0.0), (0.98, 0.3), (0.9, 0.36), (0.84, 0.36), (0.84, 0.45), (0.74, 0.5), (0.7, 0.55)]
    lathe(mb, prof, 8, ST, phase=math.pi / 8, colf=lambda j: ST_HI if j in (1, 4) else (ST_MD if j == 0 else ST))
    return mb


def build_pier_shaft():
    """Пучок колонн: ядро + 4 толстых и 4 тонких вала, кольцо-перевязь."""
    mb = MB(ao=lambda p: 0.58 + 0.42 * smooth(0.0, 2.4, p.y + 0.55))
    h = PIER_H
    lathe(mb, [(0.6, 0.0), (0.6, h)], 8, ST, phase=math.pi / 8)
    for k in range(4):
        a = k * math.pi / 2
        lathe(mb, [(0.22, 0.0), (0.22, h)], 8, ST_HI, c=(0.6 * math.sin(a), 0, 0.6 * math.cos(a)))
        a2 = a + math.pi / 4
        lathe(mb, [(0.12, 0.0), (0.12, h)], 6, ST_MD, c=(0.64 * math.sin(a2), 0, 0.64 * math.cos(a2)))
    ym = h * 0.52
    lathe(mb, [(0.86, ym - 0.08), (0.92, ym), (0.86, ym + 0.08)], 8, ST_HI, phase=math.pi / 8)
    return mb


def build_pier_cap():
    mb = MB(ao=lambda p: 0.8 + 0.2 * smooth(0, 0.6, p.y))
    prof = [(0.66, 0.0), (0.7, 0.06), (0.7, 0.12), (0.8, 0.22), (0.95, 0.4), (1.02, 0.44), (1.02, 0.6)]
    lathe(mb, prof, 8, ST, phase=math.pi / 8, colf=lambda j: {1: ST_HI, 3: ST_DK, 4: ST_MD, 5: ST_HI}.get(j, ST))
    return mb


ARC_PROF = [(0.0, -0.3), (0.13, -0.45), (ARC_D, -0.45), (ARC_D, 0.45), (0.13, 0.45), (0.0, 0.3)]


def arcade_pts():
    return [V(0, y, a) for a, y in arch_pts(2 * ARC_HW, ARC_H, 10)]


def build_arcade():
    """Стрельчатая арка между колоннами: пролёт вдоль Z (пяты на капителях), толщина по X, пята — y = 0."""
    mb = MB()

    def cf(k, j):
        b = ST if k % 2 == 0 else ST_MD
        return {0: ST_HI, 4: ST_HI, 5: kmul(ST_HI, 0.92), 2: ST_DK}.get(j, b)
    rib(mb, arcade_pts(), V(-1, 0, 0), ARC_PROF, None, colf=cf, cap0=True, cap1=True)
    cbox(mb, (0, ARC_H + 0.42, 0), (0.98, 0.8, 0.44), 0.05, ST_HI, ST_LT)
    return mb


def arcade_extrados():
    pts = arcade_pts()
    n = len(pts)
    res = []
    for i in range(n):
        T = (pts[min(i + 1, n - 1)] - pts[max(i - 1, 0)]).normalized()
        U = V(-1, 0, 0).cross(T).normalized()
        q = pts[i] + U * ARC_D
        res.append((q.z, q.y))
    return res


# ======================================================================
#                 СТЕНА НЕФА НАД АРКАДОЙ (трифорий, окна)
# ======================================================================
RIB_T = [(0.0, -0.26), (0.0, 0.26), (-0.22, 0.22), (-0.42, 0.09), (-0.42, -0.09), (-0.22, -0.22)]
RIB_D = [(0.0, -0.2), (0.0, 0.2), (-0.18, 0.17), (-0.34, 0.07), (-0.34, -0.07), (-0.18, -0.17)]
RIB_W = [(0.0, 0.0), (0.0, 0.3), (-0.2, 0.26), (-0.3, 0.12), (-0.3, 0.0)]        # щековая: v — от стены
TRACE = [(0.0, -0.06), (0.1, -0.06), (0.1, 0.06), (0.0, 0.06)]


def rib_cf(k, j):
    return ST_HI if j in (2, 5) else (ST_DK if j == 0 else ST)


def tracery(mb, x, sill, hw, spring, apex, sub_h, eye_y, eye_r):
    """Ажур окна в плоскости x: средник, две малые арки, «око» над ними."""
    cbox(mb, (x, (sill + spring + sub_h * 0.6) / 2, 0), (0.12, spring + sub_h * 0.6 - sill, 0.13), 0.03, ST_MD, ST_HI)
    for ac in (-hw / 2, hw / 2):
        pts = [V(x, spring + y, ac + a) for a, y in arch_pts(hw, sub_h, 5)]
        rib(mb, pts, V(-1, 0, 0), TRACE, ST_MD)
    ring(mb, V(x, eye_y, 0), V(0, 0, 1), V(0, 1, 0), V(1, 0, 0), eye_r, TRACE, ST_MD)


def build_nave_wall():
    """Стена нефа справа (ось — линия колонн x = 0), пролёт z ∈ [−2.5, 2.5]; неф — в −x."""
    mb = MB(ao=lambda p: 0.98 - 0.4 * smooth(SPRING, NV_TOP - 2.0, p.y))
    F = -WALL_T / 2
    Pn, On = plane_x(F), V(-1, 0, 0)
    ext = arcade_extrados()
    k = len(ext) // 2
    for P, O in ((Pn, On), (plane_x(-F), V(1, 0, 0))):
        left = [(-BAY / 2, SPRING), (ext[0][0], SPRING)] + [(a, SPRING + y) for a, y in ext[1:k + 1]] + [(0.0, TRI_Y0), (-BAY / 2, TRI_Y0)]
        right = [(0.0, SPRING + ext[k][1])] + [(a, SPRING + y) for a, y in ext[k + 1:-1]] + [(ext[-1][0], SPRING), (BAY / 2, SPRING), (BAY / 2, TRI_Y0), (0.0, TRI_Y0)]
        mb.poly([P(a, y) for a, y in left], ST, O)
        mb.poly([P(a, y) for a, y in right], ST, O)

    def course(y, d=0.17):
        prof = [(F, y - 0.1), (F - d, y - 0.02), (F - d, y + 0.06), (F - 0.05, y + 0.12), (F, y + 0.12)]
        fr = [(V(0, 0, z), V(1, 0, 0), V(0, 1, 0)) for z in (-BAY / 2, BAY / 2)]
        sweep(mb, prof, fr, ST_HI, cap0=False, cap1=False, colf=lambda kk, j: ST_LT if j == 2 else (ST_HI if j == 1 else ST_MD))
    # трифорий: глухая аркада
    course(TRI_Y0)
    ty0, ty1 = TRI_Y0 + 0.12, TRI_Y1 - 0.1
    tri = [(a, 0.55, ty0, ty0 + 0.8, ty0 + 1.35) for a in (-1.6, 0.0, 1.6)]
    wall_row(mb, Pn, On, -BAY / 2, BAY / 2, ty0, ty1, tri, ST_MD, depth=0.28, jamb=ST_DK, back=ST_DD)
    for a in (-0.8, 0.8, -2.35, 2.35):
        lathe(mb, [(0.07, ty0), (0.07, ty0 + 0.8)], 6, ST_HI, c=(F - 0.08, 0, a))
        lathe(mb, [(0.08, ty0 + 0.72), (0.13, ty0 + 0.86)], 6, ST_LT, c=(F - 0.08, 0, a))
    course(TRI_Y1)
    # верхний ярус: окно под щековой аркой
    cy0 = TRI_Y1 + 0.12
    mb.poly([Pn(-BAY / 2, cy0), Pn(BAY / 2, cy0), Pn(BAY / 2, CL_SILL), Pn(-BAY / 2, CL_SILL)], ST, On)
    fpts = [(a, NV_SPRING + y) for a, y in arch_pts(BAY, NV_WALL_H, 10)]
    win = [(a, CL_SPRING + y) for a, y in arch_pts(2 * CL_HW, CL_APEX - CL_SPRING, 8)]
    left = [(-BAY / 2, CL_SILL), (-CL_HW, CL_SILL)] + win[:9] + [fpts[10]] + list(reversed(fpts[:10]))
    mb.poly([Pn(a, y) for a, y in left], ST, On)
    mb.poly([Pn(-a, y) for a, y in left], ST, On)
    reveal(mb, Pn, On, [(-CL_HW, CL_SILL)] + win + [(CL_HW, CL_SILL)], (0.0, (CL_SILL + CL_APEX) / 2), WALL_T, ST_DK, ST_HI)
    tracery(mb, 0.0, CL_SILL, CL_HW, CL_SPRING, CL_APEX, 0.55, CL_SPRING + 0.78, 0.17)
    # щековая нервюра
    rib(mb, [V(F, y, a) for a, y in fpts], V(-1, 0, 0), RIB_W, None, colf=rib_cf)
    # вал свода на колонне (край пролёта z = −2.5) с капителью
    sx = F - 0.1
    lathe(mb, [(0.2, SPRING), (0.2, NV_SPRING - 0.32)], 8, ST_HI, c=(sx, 0, -BAY / 2), cap0=False)
    lathe(mb, [(0.22, NV_SPRING - 0.34), (0.32, NV_SPRING - 0.12), (0.36, NV_SPRING - 0.05), (0.36, NV_SPRING)], 8, ST_LT, c=(sx, 0, -BAY / 2))
    return mb


# ======================================================================
#                                 СВОДЫ
# ======================================================================
def web(A, B, O, y_edge, y_spring, y_top, diag, nu=8, nt=6, thick=0.32, seed=0, base=None):
    """Распалубка свода: треугольник в плане A-B-O. Ребро A-B — арка y_edge(u), рёбра к O — диагональные нервюры diag(t).
    Нижняя поверхность смотрит в зал; thick > 0 — с толщиной (для разрушения)."""
    rnd = random.Random(seed)
    mb = MB()
    base = base or WEB

    def pos(u, t):
        q = A.lerp(B, u).lerp(O, t)
        lin = y_spring + (y_top - y_spring) * t
        y = y_edge(u) * (1 - t) + y_top * t + (diag(t) - lin) * (2 * u - 1) ** 2
        return V(q.x, y, q.z)
    G = [[pos(i / nu, j / nt) for j in range(nt + 1)] for i in range(nu + 1)]
    below = V(O.x, y_spring - 4.0, O.z)
    for i in range(nu):
        for j in range(nt):
            q = [G[i][j], G[i + 1][j], G[i + 1][j + 1], G[i][j + 1]]
            col = kmul(base, rnd.uniform(0.86, 1.12) * (0.94 if j % 2 else 1.0) * (0.95 - 0.3 * (j + 0.5) / nt))
            qc = sum(q, Vector()) / 4
            mb.poly(q, col, below - qc)
            if thick > 0:
                mb.poly([p + V(0, thick, 0) for p in q], ST_DD, qc - below)
    if thick > 0:
        cen = (A + B + O) / 3
        up = V(0, thick, 0)
        edges = [(G[i][0], G[i + 1][0]) for i in range(nu)] + [(G[0][j], G[0][j + 1]) for j in range(nt)] + [(G[nu][j], G[nu][j + 1]) for j in range(nt)]
        for a, b in edges:
            m = (a + b) / 2
            hint = V(m.x - cen.x, 0, m.z - cen.z)
            mb.poly([a, b, b + up, a + up], ST_DK, hint)
    return mb


NV_DIAG = math.hypot(2 * NAVE_X, BAY)
AV_W = AV_X1 - AV_X0
AV_DIAG = math.hypot(AV_W, BAY)


def nv_diag(t):
    return NV_SPRING + arch_rise(t * NV_DIAG / 2 - NV_DIAG / 2, NV_DIAG, NV_H)


def build_web_side():
    """Боковая распалубка свода нефа (у стены x = +4.8), координаты пролёта (центр — 0)."""
    return web(V(NAVE_X, 0, -BAY / 2), V(NAVE_X, 0, BAY / 2), V(0, 0, 0),
               lambda u: NV_SPRING + arch_rise(-BAY / 2 + BAY * u, BAY, NV_WALL_H), NV_SPRING, NV_TOP, nv_diag, seed=31)


def build_web_tr():
    """Поперечная распалубка свода нефа (у поперечной арки z = −2.5)."""
    return web(V(-NAVE_X, 0, -BAY / 2), V(NAVE_X, 0, -BAY / 2), V(0, 0, 0),
               lambda u: NV_SPRING + arch_rise(-NAVE_X + 2 * NAVE_X * u, 2 * NAVE_X, NV_H), NV_SPRING, NV_TOP, nv_diag, nu=10, seed=32)


def build_nave_ribs():
    """Нервюры одного пролёта свода нефа: поперечная арка (z = −2.5), две диагонали, коньковая, замок."""
    mb = MB(ao=lambda p: 0.72 - 0.12 * smooth(NV_SPRING, NV_TOP, p.y))
    rib(mb, [V(a, NV_SPRING + y, -BAY / 2) for a, y in arch_pts(2 * NAVE_X, NV_H, 14)], V(0, 0, 1), RIB_T, None, colf=rib_cf)
    for sgn in (1, -1):
        A = V(-NAVE_X, 0, -sgn * BAY / 2)
        B = V(NAVE_X, 0, sgn * BAY / 2)
        d = (B - A).normalized()
        pts = []
        for a, y in arch_pts(NV_DIAG, NV_H, 12):
            q = A + d * (a + NV_DIAG / 2)
            pts.append(V(q.x, NV_SPRING + y, q.z))
        rib(mb, pts, d.cross(UP), RIB_D, None, colf=rib_cf)
    fr = [(V(0, NV_TOP, z), V(0, 1, 0), V(1, 0, 0)) for z in (-BAY / 2, BAY / 2)]
    sweep(mb, RIB_D, fr, ST, cap0=False, cap1=False, colf=rib_cf)
    boss(mb, V(0, NV_TOP, 0), 0.55)
    return mb


def boss(mb, c, r):
    lathe(mb, [(0.0, -r * 1.15), (r * 0.5, -r * 1.05), (r * 0.84, -r * 0.66), (r, -r * 0.22), (r, 0.08)], 8, ST_HI,
          c=tuple(c), colf=lambda j: {0: C(0xc8963a), 1: C(0x5a1670), 2: C(0xb08a3a)}.get(j, ST_HI))


def build_tr_ribs_end():
    """Поперечные арки у стены трона (z = +15): неф и оба боковых нефа (у ворот их дают модули пролётов)."""
    mb = MB(ao=lambda p: 0.95 - 0.3 * smooth(SPRING, NV_TOP, p.y))
    rib(mb, [V(a, NV_SPRING + y, Z_END) for a, y in arch_pts(2 * NAVE_X, NV_H, 14)], V(0, 0, 1), RIB_T, None, colf=rib_cf)
    for s in (-1, 1):
        pts = [V(s * (AISLE_X - AV_X0 - (a + AV_W / 2)), SPRING + y, Z_END) for a, y in arch_pts(AV_W, AV_H, 10)]
        rib(mb, pts, V(0, 0, -s), RIB_T, None, colf=rib_cf)
        sx = s * (NAVE_X + 0.1)
        lathe(mb, [(0.2, SPRING), (0.2, NV_SPRING - 0.32)], 8, ST_HI, c=(sx, 0, Z_END), cap0=False)
        lathe(mb, [(0.22, NV_SPRING - 0.34), (0.32, NV_SPRING - 0.12), (0.36, NV_SPRING - 0.05), (0.36, NV_SPRING)], 8, ST_LT, c=(sx, 0, Z_END))
        # пилястра стены бокового нефа в углу
        cbox(mb, (s * (AISLE_X - 0.17), (SPRING - 0.45) / 2, Z_END), (0.36, SPRING - 0.45, 2 * RESP_HW), 0.05, ST, ST_HI)
        cbox(mb, (s * (AISLE_X - 0.22), SPRING - 0.2, Z_END), (0.5, 0.4, 2 * RESP_HW + 0.12), 0.05, ST_HI, ST_LT)
    return mb


# ======================================================================
#                            БОКОВОЙ НЕФ: ПРОЛЁТ
# ======================================================================
def build_aisle_bay():
    """Пролёт правого бокового нефа: начало — грань стены (x = 0), зал — в −x, пролёт z ∈ [−2.5, 2.5].
    Пилястра на краю z = −2.5, окно-ланцет с ажуром, люнет под щековой аркой, свод до стены нефа (x = −4.55).
    Нижняя кладка (цоколь + разрушаемые блоки) и стенка с дверью — отдельные модули."""
    mb = MB(ao=lambda p: (0.64 + 0.36 * smooth(0.0, 3.0, p.y)) * (1.0 - 0.3 * smooth(6.5, AV_TOP, p.y)))
    P, O = plane_x(0.0), V(-1, 0, 0)
    zr = -BAY / 2
    # пилястра
    cbox(mb, (-0.17, (SPRING - 0.45) / 2, zr), (0.36, SPRING - 0.45, 2 * RESP_HW), 0.05, ST, ST_HI)
    cbox(mb, (-0.25, 0.25, zr), (0.52, 0.5, 2 * RESP_HW + 0.16), 0.05, ST_DK, ST)
    lathe(mb, [(0.18, 0.5), (0.18, SPRING - 0.45)], 8, ST_HI, c=(-0.42, 0, zr), cap0=False, cap1=False)
    lathe(mb, [(0.2, SPRING - 0.47), (0.3, SPRING - 0.25), (0.34, SPRING - 0.1), (0.34, SPRING)], 8, ST_LT, c=(-0.42, 0, zr))
    cbox(mb, (-0.22, SPRING - 0.2, zr), (0.5, 0.4, 2 * RESP_HW + 0.12), 0.05, ST_HI, ST_LT)
    # подоконник, откосы, обрамление
    cbox(mb, (-0.12, AW_SILL - 0.1, 0), (0.44, 0.2, 2 * AW_HW + 0.7), 0.04, ST_HI, ST_LT)
    win = [(a, AW_SPRING + y) for a, y in arch_pts(2 * AW_HW, AW_APEX - AW_SPRING, 8)]
    opening = [(-AW_HW, AW_SILL)] + win + [(AW_HW, AW_SILL)]
    reveal(mb, P, O, opening, (0.0, (AW_SILL + AW_APEX) / 2), 0.6, ST_DK, ST_HI)
    frame = [V(0, y, a) for a, y in opening]
    rib(mb, frame, V(-1, 0, 0), [(0.0, 0.0), (0.24, 0.0), (0.24, 0.06), (0.14, 0.13), (0.0, 0.13)], None,
        colf=lambda kk, j: ST_LT if j == 2 else (ST_HI if j == 3 else ST_MD))
    for s in (-1, 1):
        mb.poly([P(s * AW_HW, AW_SILL), P(s * 1.1, AW_SILL), P(s * 1.1, AW_SPRING), P(s * AW_HW, AW_SPRING)], ST, O)
    tracery(mb, 0.25, AW_SILL, AW_HW, AW_SPRING, AW_APEX, 0.7, AW_SPRING + 0.95, 0.24)
    # люнет под щековой аркой
    wr = [(a, SPRING + y) for a, y in arch_pts(BAY, AV_H, 10)]
    left = [(-BAY / 2, SPRING), (-2.05, SPRING), (-2.05, AW_SPRING), (-1.1, AW_SPRING)] + win[:9] + [(0.0, AV_TOP)] + list(reversed(wr[:10]))
    mb.poly([P(a, y) for a, y in left], ST, O)
    mb.poly([P(-a, y) for a, y in left], ST, O)
    rib(mb, [V(0, y, a) for a, y in wr], V(-1, 0, 0), RIB_W, None, colf=rib_cf)
    # свод бокового нефа
    xa, xb = -AV_X0, -AV_X1
    xo = (xa + xb) / 2

    def av_diag(t):
        return SPRING + arch_rise(t * AV_DIAG / 2 - AV_DIAG / 2, AV_DIAG, AV_H)
    Aw, Bw = V(xa, 0, -BAY / 2), V(xa, 0, BAY / 2)
    Ap, Bp = V(xb, 0, -BAY / 2), V(xb, 0, BAY / 2)
    Oc = V(xo, 0, 0)
    webs = [
        web(Aw, Bw, Oc, lambda u: SPRING + arch_rise(-BAY / 2 + BAY * u, BAY, AV_H), SPRING, AV_TOP, av_diag, thick=0, seed=41),
        web(Ap, Bp, Oc, lambda u: SPRING + (arch_rise(-BAY / 2 + BAY * u, 2 * ARC_HW, ARC_H) if abs(-BAY / 2 + BAY * u) < ARC_HW else 0.0),
            SPRING, AV_TOP, av_diag, thick=0, seed=42),
        web(Aw, Ap, Oc, lambda u: SPRING + arch_rise(-AV_W / 2 + AV_W * u, AV_W, AV_H), SPRING, AV_TOP, av_diag, nu=6, thick=0, seed=43),
        web(Bw, Bp, Oc, lambda u: SPRING + arch_rise(-AV_W / 2 + AV_W * u, AV_W, AV_H), SPRING, AV_TOP, av_diag, nu=6, thick=0, seed=44),
    ]
    for w in webs:
        mb.add(w)
    rib(mb, [V(xa - (a + AV_W / 2), SPRING + y, zr) for a, y in arch_pts(AV_W, AV_H, 10)], V(0, 0, -1), RIB_T, None, colf=rib_cf)
    for (p0, p1) in ((Aw, Bp), (Bw, Ap)):
        d = (p1 - p0).normalized()
        pts = []
        for a, y in arch_pts(AV_DIAG, AV_H, 10):
            q = p0 + d * (a + AV_DIAG / 2)
            pts.append(V(q.x, SPRING + y, q.z))
        rib(mb, pts, d.cross(UP), RIB_D, None, colf=rib_cf)
    boss(mb, V(xo, AV_TOP, 0), 0.38)
    return mb


def build_plinth():
    """Цоколь под разрушаемыми блоками в пролёте без двери."""
    mb = MB(ao=lambda p: 0.75 + 0.25 * smooth(0.0, 0.44, p.y))
    cbox(mb, (-0.1, 0.22, 0), (0.2, 0.44, BAY - 2 * RESP_HW), 0.04, ST_DK, ST)
    return mb


def build_aisle_door():
    """Нижняя стенка пролёта с проёмом двери в комнату (саму дверь ставит castle.gd)."""
    mb = MB(ao=lambda p: 0.7 + 0.3 * smooth(0.0, 2.5, p.y))
    P, O = plane_x(0.0), V(-1, 0, 0)
    w = 2.05
    st = dict(base=ST_MD, sw=0.9, sh=0.46, bevel=0.03)
    ashlar(mb, P, O, -w, -DOOR_HW, 0.44, LOW_TOP, seed=51, **st)
    ashlar(mb, P, O, DOOR_HW, w, 0.44, LOW_TOP, seed=52, **st)
    ashlar(mb, P, O, -DOOR_HW, DOOR_HW, DOOR_TOP, LOW_TOP, seed=53, **st)
    reveal(mb, P, O, [(-DOOR_HW, 0.0), (-DOOR_HW, DOOR_TOP), (DOOR_HW, DOOR_TOP), (DOOR_HW, 0.0)], (0.0, DOOR_TOP / 2), 0.6, ST_DK, None)
    for s in (-1, 1):
        cbox(mb, (-0.1, 0.22, s * (DOOR_HW + w) / 2), (0.2, 0.44, w - DOOR_HW), 0.04, ST_DK, ST)
    return mb


# ======================================================================
#                  ВИТРАЖИ И КЛАДКА (разрушаемые сетки)
# ======================================================================
def build_glass(hw, hs, ha, med_y, med_r, eye_y=None, seed=0):
    """Витраж-ланцет: ромбическая решётка цветного стекла со свинцовыми перемычками, медальон с оком Владыки.
    Плоскость z = 0 (лицом в +z), начало — середина подоконника; hs — до пяты арки, ha — подъём арки."""
    rnd = random.Random(seed)
    mb = MB()
    LEAD = C(0x120e16)
    outline = [(-hw, 0.0)] + [(a, hs + y) for a, y in arch_pts(2 * hw, ha, 10)] + [(hw, 0.0)]
    area = sum(outline[i][0] * outline[(i + 1) % len(outline)][1] - outline[(i + 1) % len(outline)][0] * outline[i][1] for i in range(len(outline)))
    clip = outline if area > 0 else list(reversed(outline))
    blue, blue_d, violet, crimson, gold, teal = C(0x26368c), C(0x1a2466), C(0x4c2696), C(0x8c1838), C(0xc08a34), C(0x226c88)
    top = hs + ha
    dw, dh = min(0.4, hw * 0.48), 0.55

    def cell_color(cx, cy, i, j):
        d = math.hypot(cx, (cy - med_y) * 0.85)
        if d < med_r * 0.38:
            return gold
        if d < med_r:
            return crimson
        if eye_y is not None and math.hypot(cx, cy - eye_y) < 0.32:
            return gold if (i + j) % 2 == 0 else violet
        if cy > top - ha * 0.8:
            return gold if (i + j) % 3 == 0 else violet
        if cy < 0.5:
            return blue_d
        return (blue, violet, blue, teal, blue_d)[(i * 7 + j * 3) % 5]
    for j in range(-1, int(top / dh) + 2):
        for i in range(-6, 7):
            cx = i * 2 * dw + (dw if j % 2 else 0.0)
            cy = j * dh
            cell = clip_poly([(cx, cy - dh), (cx + dw, cy), (cx, cy + dh), (cx - dw, cy)], clip)
            if len(cell) < 3:
                continue
            ar = abs(sum(cell[q][0] * cell[(q + 1) % len(cell)][1] - cell[(q + 1) % len(cell)][0] * cell[q][1] for q in range(len(cell)))) / 2
            if ar < 0.01:
                continue
            mx = sum(p[0] for p in cell) / len(cell)
            my = sum(p[1] for p in cell) / len(cell)
            c = kmul(cell_color(mx, my, i, j), 0.85 + rnd.random() * 0.3)
            inner = []
            for x, y in cell:
                d = Vector((mx - x, my - y))
                L = d.length
                k = min(0.05, L * 0.45) / max(L, 1e-6)
                inner.append((x + d.x * k, y + d.y * k))
            mb.poly([V(x, y, 0.0) for x, y in inner], c, V(0, 0, 1))
            for q in range(len(cell)):
                r = (q + 1) % len(cell)
                mb.poly([V(cell[q][0], cell[q][1], 0.0), V(cell[r][0], cell[r][1], 0.0),
                         V(inner[r][0], inner[r][1], 0.0), V(inner[q][0], inner[q][1], 0.0)], LEAD, V(0, 0, 1))
    n = 20
    for q in range(n):
        a0, a1 = 2 * math.pi * q / n, 2 * math.pi * (q + 1) / n
        p0 = (math.cos(a0) * med_r, med_y + math.sin(a0) * med_r / 0.85)
        p1 = (math.cos(a1) * med_r, med_y + math.sin(a1) * med_r / 0.85)
        o0 = (p0[0] * 1.08, med_y + (p0[1] - med_y) * 1.08)
        o1 = (p1[0] * 1.08, med_y + (p1[1] - med_y) * 1.08)
        mb.poly([V(p0[0], p0[1], 0.004), V(p1[0], p1[1], 0.004), V(o1[0], o1[1], 0.004), V(o0[0], o0[1], 0.004)], LEAD, V(0, 0, 1))
    s = med_r / 0.78
    mb.poly([V(x * s, med_y + y * s, 0.006) for x, y in ((0.0, -0.2), (0.07, 0.0), (0.0, 0.2), (-0.07, 0.0))], C(0x1a0820), V(0, 0, 1))
    mb.poly([V(x, y, -0.05) for x, y in outline], C(0x1e1630), V(0, 0, -1))
    m = len(outline)
    for i in range(m):
        j = (i + 1) % m
        a, b = outline[i], outline[j]
        mb.poly([V(a[0], a[1], 0.0), V(b[0], b[1], 0.0), V(b[0], b[1], -0.05), V(a[0], a[1], -0.05)], LEAD,
                V((a[0] + b[0]) / 2, (a[1] + b[1]) / 2 - top / 2, 0))
    return mb


def build_block(w, h, d=0.6, splits=((0.0,), (0.0,)), base=0x5a5f6e):
    """Блок кладки для разрушаемой сетки: лицевая грань (+Z) — 2 ряда камней с V-швами."""
    mb = MB()
    hw, hh, hd = w / 2, h / 2, d / 2
    zf = hd - 0.04
    rows = [(-hh, 0.0), (0.0, hh)]
    for ri, (y0, y1) in enumerate(rows):
        cuts = [-hw] + [s * hw for s in splits[ri]] + [hw]
        for k in range(len(cuts) - 1):
            x0, x1 = cuts[k], cuts[k + 1]
            col = kmul(C(base), 0.84 + random.random() * 0.26)
            b = 0.045
            outer = [V(x0, y0, zf), V(x1, y0, zf), V(x1, y1, zf), V(x0, y1, zf)]
            inner = [V(x0 + b, y0 + b, hd), V(x1 - b, y0 + b, hd), V(x1 - b, y1 - b, hd), V(x0 + b, y1 - b, hd)]
            mb.poly(inner, col, V(0, 0, 1))
            for i in range(4):
                j = (i + 1) % 4
                c = kmul(col, 1.2) if i == 2 else kmul(col, 0.78)
                mid = (outer[i] + outer[j]) / 2
                mb.poly([outer[i], outer[j], inner[j], inner[i]], c, mid - V((x0 + x1) / 2, (y0 + y1) / 2, 0) + V(0, 0, 0.05))
    dk = ST_DK
    corners = [V(-hw, -hh, -hd), V(hw, -hh, -hd), V(hw, hh, -hd), V(-hw, hh, -hd)]
    mb.poly(corners, dk, V(0, 0, -1))
    fr = [V(-hw, -hh, zf), V(hw, -hh, zf), V(hw, hh, zf), V(-hw, hh, zf)]
    for i in range(4):
        j = (i + 1) % 4
        mid = (corners[i] + corners[j]) / 2
        mb.poly([corners[i], corners[j], fr[j], fr[i]], dk, V(mid.x, mid.y, 0))
    return mb


# ======================================================================
#                              ТОРЦЕВЫЕ СТЕНЫ
# ======================================================================
def gable(mb, z, out):
    """Верхний ярус торца нефа: тройное окно-ланцет, карниз."""
    P = plane_z(z)
    wall_row(mb, P, out, -NAVE_X, NAVE_X, 9.6, NV_TOP + 0.4, UPPER, ST, depth=0.7, jamb=ST_DK,
             stones=dict(base=ST_MD, sw=1.4, sh=0.7), sill_col=ST_HI)
    fr = [(V(x, 9.6, z), V(0, 1, 0), out) for x in (-NAVE_X, NAVE_X)]
    sweep(mb, [(-0.12, 0.0), (0.04, 0.0), (0.12, 0.16), (0.12, 0.24), (-0.12, 0.24)], fr, ST_HI, cap0=False, cap1=False,
          colf=lambda k, j: ST_LT if j == 2 else ST_HI)


def build_entrance():
    """Стена ворот (z = −15): портал под тройным окном. Сами ворота — hall_gate_*."""
    mb = MB(ao=lambda p: (0.66 + 0.34 * smooth(0.0, 3.0, p.y)) * (1.0 - 0.38 * smooth(7.0, NV_TOP, p.y)))
    out = V(0, 0, 1)
    P = plane_z(Z_GATE)
    wall_row(mb, P, out, -AISLE_X, AISLE_X, 0.0, 9.6, [(0.0, GATE_HW, 0.0, GATE_SPRING, GATE_APEX)], ST,
             stones=dict(base=ST_MD, sw=1.25, sh=0.62, bevel=0.03))
    gable(mb, Z_GATE, out)
    return mb


def build_end():
    """Стена за троном (z = +15): сплошная кладка и тройное окно."""
    mb = MB(ao=lambda p: (0.66 + 0.34 * smooth(0.0, 3.0, p.y)) * (1.0 - 0.38 * smooth(7.0, NV_TOP, p.y)))
    out = V(0, 0, -1)
    ashlar(mb, plane_z(Z_END), out, -AISLE_X, AISLE_X, 0.0, 9.6, base=ST_MD, sw=1.25, sh=0.62, seed=61, bevel=0.03)
    gable(mb, Z_END, out)
    return mb


# ======================================================================
#                     ЖАРОВНИ, ФАКЕЛЫ, ТРОН, ВОРОТА, ЗНАМЁНА
# ======================================================================
IRON, IRON_HI, BRONZE = C(0x2e2a36), C(0x4e4a5e), C(0x9a7440)


def build_brazier_stand():
    """Три гнутые лапы и кольцо — подставка низкого котла."""
    mb = MB()
    sq = [(-0.05, -0.05), (0.05, -0.05), (0.05, 0.05), (-0.05, 0.05)]
    for k in range(3):
        a = 2 * math.pi * k / 3 + math.pi / 6
        rad = V(math.sin(a), 0, math.cos(a)); tan = V(math.cos(a), 0, -math.sin(a))
        fr = []
        for i in range(6):
            t = i / 5
            r = 0.5 - 0.16 * t + 0.08 * math.sin(t * math.pi)
            y = 0.03 + 0.45 * t
            fr.append((rad * r + V(0, y, 0), tan, rad))
        sweep(mb, sq, fr, IRON, colf=lambda kk, j: IRON_HI if j == 3 else IRON)
        foot = rad * 0.52
        hull(mb, [foot + tan * 0.09, foot - tan * 0.09, foot + rad * 0.12, foot - rad * 0.06, foot + V(0, 0.11, 0) - rad * 0.02], BRONZE)
    lathe(mb, [(0.34, 0.42), (0.4, 0.46), (0.4, 0.5), (0.34, 0.52)], 8, IRON_HI, phase=math.pi / 8)
    return mb


def build_brazier_bowl():
    """Низкий чугунный котёл с бронзовым ободом и тлеющими углями (фиолетовое пламя — частицы)."""
    mb = MB()
    EMBER = C(0x9a3ae0)
    prof = [(0.12, 0.0), (0.36, 0.04), (0.52, 0.16), (0.6, 0.3), (0.62, 0.42), (0.64, 0.47), (0.55, 0.47), (0.52, 0.36), (0.3, 0.27), (0.0, 0.25)]
    lathe(mb, prof, 10, IRON, phase=math.pi / 10,
          colf=lambda j: {2: IRON_HI, 4: BRONZE, 5: C(0xc8963a), 6: C(0x3a1a50), 7: C(0x5a2080), 8: EMBER}.get(j, IRON))
    for k in range(10):
        a = 2 * math.pi * k / 10
        rad = V(math.sin(a), 0, math.cos(a)); tan = V(math.cos(a), 0, -math.sin(a))
        b = rad * 0.6 + V(0, 0.3, 0)
        hull(mb, [b + tan * 0.05, b - tan * 0.05, b + V(0, 0.06, 0), b - V(0, 0.06, 0), b + rad * 0.07], BRONZE if k % 2 == 0 else IRON_HI)
    # угли горкой
    for k in range(7):
        a = 2 * math.pi * k / 7
        c = V(0.28 * math.sin(a), 0.3, 0.28 * math.cos(a))
        hull(mb, [c + V(dx, dy, dz) for dx, dy, dz in ((0.08, 0, 0), (-0.08, 0, 0), (0, 0, 0.08), (0, 0, -0.08), (0, 0.09, 0))],
             lambda n: C(0xe0a0ff) if n.y > 0.5 else EMBER)
    return mb


def build_torch():
    """Настенный факел: кронштейн из стены (+z), чаша, древко. Пламя — hall_torch_flame."""
    mb = MB()
    cbox(mb, (0, 0.0, 0.06), (0.22, 0.34, 0.12), 0.02, IRON, IRON_HI)
    sq = [(-0.03, -0.03), (0.03, -0.03), (0.03, 0.03), (-0.03, 0.03)]
    fr = [(V(0, -0.1 + 0.12 * t * t, 0.1 + 0.34 * t), V(0, 1, 0), V(1, 0, 0)) for t in (0.0, 0.35, 0.7, 1.0)]
    sweep(mb, sq, fr, IRON, colf=lambda k, j: IRON_HI if j == 1 else IRON)
    lathe(mb, [(0.05, -0.26), (0.06, 0.06), (0.05, 0.08)], 6, C(0x4e2e1c), c=(0, 0.02, 0.44))
    lathe(mb, [(0.06, 0.0), (0.12, 0.1), (0.13, 0.18), (0.1, 0.18), (0.06, 0.06)], 8, IRON_HI, c=(0, 0.02, 0.44), cap1=False,
          colf=lambda j: BRONZE if j == 2 else IRON_HI)
    return mb


def build_torch_flame():
    mb = MB()
    lathe(mb, [(0.0, 0.0), (0.11, 0.08), (0.12, 0.17), (0.08, 0.3), (0.0, 0.46)], 6, C(0xffa040),
          colf=lambda j: (C(0xffe080), C(0xffb040), C(0xff8030), C(0xff5020))[j])
    return mb


# ---------- трон Владыки (по референсу «трон»): тёмный камень с алыми светящимися трещинами,
# ступенчатое основание с решёткой и цепями, мех и алая ткань на сиденье, когтистые подлокотники,
# высокая спинка-арка с рунами, череп демона с рогами, костяные бивни и перепончатые крылья.
# Начало координат — центр трона на полу помоста, лицом к воротам (−Z).
TS, TS_HI, TS_LT, TS_DK = C(0x46424e), C(0x67626f), C(0x827c8c), C(0x29272f)
THRONE_K = 1.3   # трон крупнее — доминирует в конце нефа
VEIN, VEIN_HI = G(0xff2050), G(0xff7890)
BONE, BONE_HI, BONE_DK = C(0xcdb994), C(0xe8dcc0), C(0x7d6a52)
CLOTH, CLOTH_HI, CLOTH_DK = C(0x7c1628), C(0xa0263a), C(0x4e0c18)
FUR, FUR_HI, FUR_DK = C(0x4e3626), C(0x6e5038), C(0x2c1e16)
CLAW, CLAW_HI = C(0x2a2630), C(0x4a4554)
MEMB, MEMB_HI = C(0x3e2632), C(0x5c3446)
IRN, IRN_HI = C(0x2e2a36), C(0x4e4a5e)


def tcol(n, base=TS, hi=TS_HI, top=None):
    """Цвет грани камня трона: верх светлее, бока — база, низ темнее."""
    if n.y > 0.7:
        return top or hi
    if n.y < -0.7:
        return TS_DK
    return base






def blocks_box(mb, rnd, x0, x1, y0, y1, z0, z1, nx, col=TS, hi=TS_HI, b=0.03, g=0.012):
    """Ряд каменных блоков (ступень основания)."""
    xs = [x0] + sorted(rnd.uniform(x0 + (x1 - x0) * (i + 0.25) / nx, x0 + (x1 - x0) * (i + 0.75) / nx) for i in range(nx - 1)) + [x1]
    for i in range(len(xs) - 1):
        k = rnd.uniform(0.86, 1.1)
        cbox(mb, ((xs[i] + xs[i + 1]) / 2, (y0 + y1) / 2, (z0 + z1) / 2),
             (xs[i + 1] - xs[i] - g, y1 - y0, z1 - z0), b, kmul(col, k), kmul(hi, k))


def tk(mb):
    """Масштаб трона (THRONE_K) от основания."""
    mb.xform(lambda p: p * THRONE_K)
    return mb


def build_throne_plinth():
    """Двухступенчатое основание: каменные блоки, железные скобы, руны на подступенке, решётка, цепи и кости."""
    mb = MB()
    rnd = random.Random(71)
    # нижняя ступень — три ряда блоков (перед, середина, зад)
    for z0, z1 in ((-1.55, -0.75), (-0.75, 0.25), (0.25, 1.25)):
        blocks_box(mb, rnd, -1.95, 1.95, 0.0, 0.22, z0, z1, 4)
    for z0, z1 in ((-1.1, -0.2), (-0.2, 1.05)):
        blocks_box(mb, rnd, -1.55, 1.55, 0.22, 0.44, z0, z1, 3, col=kmul(TS, 1.05), hi=kmul(TS_HI, 1.05))
    # железные скобы на углах и стыках
    for x in (-1.95, -0.65, 0.65, 1.95):
        cbox(mb, (x, 0.11, -1.56), (0.14, 0.24, 0.04), 0.01, IRN, IRN_HI)
    for x in (-1.55, 1.55):
        cbox(mb, (x, 0.33, -1.11), (0.12, 0.24, 0.04), 0.01, IRN, IRN_HI)
        for zz in (-0.4, 0.5):
            cbox(mb, (x + (0.01 if x > 0 else -0.01), 0.33, zz), (0.04, 0.24, 0.12), 0.01, IRN, IRN_HI)
    # руны на подступенке нижней ступени — светятся
    frame = lambda p, x0: V(x0 + p.x * 0.16, 0.045 + p.y * 0.13, -1.562)
    for k, x0 in enumerate((-1.45, -1.12, -0.79, 0.43, 0.76, 1.09)):
        glyph(mb, GLYPHS[(k * 3) % len(GLYPHS)], lambda p, x0=x0: frame(p, x0), 0.022, VEIN, V(0, 0, -1))
    # трещины по верху ступеней
    for a, b in (((-1.8, 0.221, -1.3), (-1.2, 0.221, -1.0)), ((1.1, 0.221, -1.45), (1.7, 0.221, -0.9)), ((-1.3, 0.441, -0.9), (-0.7, 0.441, -0.4)),
                 ((0.9, 0.441, -1.0), (1.3, 0.441, -0.3)), ((-1.75, 0.221, 0.4), (-1.6, 0.221, 1.0))):
        strip(mb, crack(rnd, a, b), (0, 1, 0), 0.025, VEIN)
    # решётка в нижней ступени перед троном
    cbox(mb, (0, 0.2, -1.18), (0.9, 0.04, 0.5), 0.01, TS_DD if False else C(0x14121a), C(0x14121a))
    for i in range(7):
        x = -0.4 + i * 0.8 / 6
        cbox(mb, (x, 0.225, -1.18), (0.03, 0.03, 0.5), 0.005, IRN, IRN_HI)
    for zz in (-1.36, -1.18, -1.0):
        cbox(mb, (0, 0.235, zz), (0.86, 0.025, 0.03), 0.005, IRN, IRN_HI)
    cbox(mb, (0, 0.226, -1.18), (0.96, 0.02, 0.56), 0.005, IRN_HI, IRN_HI) if False else None
    # цепи от скоб к полу
    for sx in (-1, 1):
        x = sx * 0.62
        p = V(x, 0.18, -1.57)
        for k in range(6):
            q = p + V(sx * 0.05 * k * 0.4, -0.03 if k < 3 else 0.0, -0.07)
            q.y = max(0.02, 0.18 - k * 0.035)
            vert = k % 2 == 0
            s = (0.025, 0.07, 0.012) if vert else (0.012, 0.025, 0.07)
            cbox(mb, (q.x, q.y, q.z), (s[0], s[1], s[2]) if vert else (0.07, s[1], s[0]), 0.004, IRN_HI, C(0x6a6478))
            p = q
    # кости на ступени
    for c, ang in (((-0.95, 0.24, -1.3), 0.6), ((1.2, 0.24, -1.25), -0.9)):
        d = V(math.cos(ang), 0, math.sin(ang)) * 0.22
        c = Vector(c)
        lathe(mb, [(0.0, -0.24), (0.035, -0.22), (0.022, -0.15), (0.02, 0.15), (0.035, 0.22), (0.0, 0.24)], 5, BONE) if False else None
        hull(mb, [c - d + V(0, 0, 0.03), c - d - V(0, 0, 0.03), c + d + V(0, 0, 0.03), c + d - V(0, 0, 0.03), c + V(0, 0.035, 0)], BONE)
        for e in (-1, 1):
            q = c + d * e * 1.05
            hull(mb, [q + V(dx, dy, dz) for dx, dy, dz in ((0.04, 0, 0.04), (-0.04, 0, 0.04), (0.04, 0, -0.04), (-0.04, 0, -0.04), (0, 0.05, 0))], BONE_HI)
    return mb


def build_throne_seat():
    """Сиденье: каменный короб с костяными рёбрами спереди, алая ткань и мех внахлёст."""
    mb = MB()
    rnd = random.Random(72)
    cbox(mb, (0, 0.72, -0.15), (1.5, 0.56, 1.2), 0.04, TS, TS_HI)
    # костяные рёбра на передней стенке (дугами)
    for i in range(6):
        x = -0.55 + i * 0.22
        pts = [V(x + 0.05 * math.sin(t * 2.6) * (1 if x < 0 else -1), 0.5 + 0.38 * t, -0.765 - 0.04 * math.sin(t * math.pi)) for t in (0, 0.3, 0.6, 1.0)]
        rib(mb, pts, V(1, 0, 0), [(-0.025, -0.02), (0.025, -0.02), (0.02, 0.02), (-0.02, 0.02)], BONE, colf=lambda k, j: BONE_HI if j == 2 else BONE)
    strip(mb, [V(-0.7, 0.5, -0.752), V(-0.62, 0.62, -0.752), V(-0.7, 0.74, -0.752)], (0, 0, -1), 0.02, VEIN)
    strip(mb, [V(0.7, 0.5, -0.752), V(0.62, 0.62, -0.752), V(0.7, 0.74, -0.752)], (0, 0, -1), 0.02, VEIN)
    # подушка — алая ткань
    cbox(mb, (0, 1.06, -0.12), (1.36, 0.12, 1.08), 0.05, CLOTH, CLOTH_HI)
    # мех и ткань свисают через передний край зубчатой кромкой
    def drape(z, y_top, y_low, w, col, colh, seed):
        r = random.Random(seed)
        n = 9
        top = [V(-w + 2 * w * i / n, y_top, z) for i in range(n + 1)]
        low = [V(-w + 2 * w * i / n, y_low + r.uniform(-0.05, 0.05) - (0.06 if i % 2 else 0), z - 0.01) for i in range(n + 1)]
        for i in range(n):
            mb.poly([top[i], top[i + 1], low[i + 1], low[i]], col if i % 3 else colh, V(0, 0, -1))
    drape(-0.775, 1.07, 0.74, 0.62, FUR, FUR_HI, 5)
    drape(-0.79, 1.07, 0.86, 0.5, CLOTH, CLOTH_HI, 6)
    hull(mb, [V(-0.62, 1.12, -0.7), V(0.62, 1.12, -0.7), V(-0.62, 1.0, -0.79), V(0.62, 1.0, -0.79), V(-0.6, 1.08, -0.6), V(0.6, 1.08, -0.6)], FUR)
    # клочья меха по краю подушки
    for i in range(8):
        x = -0.6 + i * 0.17
        c = V(x, 1.1, -0.72 + rnd.uniform(-0.02, 0.02))
        hull(mb, [c + V(-0.07, 0, 0), c + V(0.07, 0, 0), c + V(0, 0.05, 0.05), c + V(0, -0.02, -0.08)], FUR_DK if i % 2 else FUR_HI)
    return mb


def build_throne_arms():
    """Подлокотники: каменные тумбы со сквозным кругом, накладка, когтистая лапа на конце, шипы и светящиеся шевроны."""
    mb = MB()
    rnd = random.Random(73)
    for s in (-1, 1):
        x = s * 0.97
        cbox(mb, (x, 0.95, -0.2), (0.42, 1.02, 1.3), 0.04, TS, TS_HI)
        cbox(mb, (x, 1.5, -0.24), (0.52, 0.1, 1.42), 0.03, TS_HI, TS_LT)
        # «сквозной» круг сбоку — тёмная впадина с ободом
        for side in (-1, 1):
            xs = x + side * 0.212
            ring(mb, V(xs, 1.02, -0.2), V(0, 0, 1), V(0, 1, 0), V(side, 0, 0), 0.22, [(0.0, 0.0), (0.03, -0.01), (0.06, 0.0)], TS_HI, n=12) if False else None
            pts = [V(xs + side * 0.004, 1.02 + 0.21 * math.sin(a), -0.2 + 0.21 * math.cos(a)) for a in [2 * math.pi * k / 12 for k in range(12)]]
            mb.poly(pts if side > 0 else list(reversed(pts)), C(0x120f16), V(side, 0, 0))
            strip(mb, pts + [pts[0]], (side, 0, 0), 0.03, TS_LT, lift=0.008)
        # светящиеся шевроны на передней и наружной стенке
        for k in range(3):
            y = 0.62 + k * 0.2
            strip(mb, [V(x - 0.13, y + 0.07, -0.856), V(x, y - 0.03, -0.856), V(x + 0.13, y + 0.07, -0.856)], (0, 0, -1), 0.022, VEIN)
            zz = 0.12 + k * 0.0
        strip(mb, crack(rnd, (x + s * 0.212, 0.5, 0.3), (x + s * 0.212, 0.78, 0.05)), (s, 0, 0), 0.02, VEIN)
        # шипы по наружной кромке
        for k in range(4):
            z = -0.75 + k * 0.38
            b = V(x + s * 0.26, 1.42, z)
            hull(mb, [b + V(0, 0.05, 0.05), b + V(0, 0.05, -0.05), b + V(0, -0.06, 0.05), b + V(0, -0.06, -0.05), b + V(s * 0.17, 0.08, 0)], CLAW_HI)
        # когтистая лапа, обхватившая конец подлокотника
        knuckle = V(x, 1.6, -0.92)
        hull(mb, [knuckle + V(dx, dy, dz) for dx in (-0.2, 0.2) for dy in (-0.06, 0.07) for dz in (-0.05, 0.12)], CLAW)
        for f in range(4):
            fx = x - 0.16 + f * 0.107
            pts = [V(fx, 1.62, -0.96), V(fx, 1.6, -1.05), V(fx, 1.45, -1.08), V(fx, 1.28, -1.02), V(fx, 1.16, -0.93)]
            n = len(pts)
            fr = []
            for i in range(n):
                a = pts[max(i - 1, 0)]; b = pts[min(i + 1, n - 1)]
                T = (b - a).normalized()
                U = V(1, 0, 0).cross(T).normalized()
                r = 0.045 * (1 - i / n) + 0.008
                fr.append((pts[i], U * (r / 0.05), V(1, 0, 0) * (r / 0.05)))
            sweep(mb, [(-0.05, 0.0), (0.0, -0.05), (0.05, 0.0), (0.0, 0.05)], fr, CLAW, cap1=True,
                  colf=lambda k, j: CLAW_HI if j in (0, 3) else (C(0xd8ccb4) if k >= n - 3 else CLAW))
        # большой палец сбоку
        pts = [V(x + s * 0.2, 1.55, -0.85), V(x + s * 0.26, 1.45, -0.95), V(x + s * 0.24, 1.3, -1.0)]
        fr = [(pts[i], V(0, 0, 1) * (0.9 - 0.3 * i), V(1, 0, 0) * (0.9 - 0.3 * i)) for i in range(3)]
        sweep(mb, [(-0.04, 0.0), (0.0, -0.04), (0.04, 0.0), (0.0, 0.04)], fr, CLAW)
    return mb


def build_throne_back():
    """Спинка: каменная арка с рамой, руны по дуге, растрескавшиеся плиты с алыми жилами; боковые стойки."""
    mb = MB()
    rnd = random.Random(74)
    HW, Y0, YS, YA = 0.86, 1.0, 3.45, 4.25
    arc = [(a, YS + y) for a, y in arch_pts(2 * HW, YA - YS, 8)]
    outline = [(-HW, Y0)] + arc + [(HW, Y0)]

    def ext(o, z0, z1, col, side_col, back_col=None):
        front = [V(x, y, z0) for x, y in o]
        back = [V(x, y, z1) for x, y in o]
        mb.poly(front, col, V(0, 0, -1))
        mb.poly(list(reversed(back)), back_col or side_col, V(0, 0, 1))
        cx = sum(p.x for p in front) / len(front); cy = sum(p.y for p in front) / len(front)
        for i in range(len(o)):
            j = (i + 1) % len(o)
            mid = (front[i] + front[j]) / 2
            mb.poly([front[i], front[j], back[j], back[i]], side_col, V(mid.x - cx, mid.y - cy, 0))
    ext(outline, 0.42, 0.82, TS, TS_HI, TS_DK)

    def inset(o, d):
        cx = 0.0; cy = (Y0 + YA) / 2 - 0.35
        res = []
        for x, y in o:
            v = Vector((cx - x, cy - y)).normalized()
            res.append((x + v.x * d, y + v.y * d))
        return res
    # рама (светлый кант) и внутреннее поле
    o1 = inset(outline, 0.16)
    ext(o1, 0.36, 0.42, TS_HI, TS_LT)
    o2 = inset(outline, 0.24)
    # плиты поля: сетка с неровными швами
    ys = [Y0 + 0.08, 1.6, 2.15, 2.7, 3.2, 3.62]
    for r in range(len(ys) - 1):
        nx = 2 if r % 2 == 0 else 3
        xs = [-HW + 0.24] + [(-HW + 0.24) + (2 * HW - 0.48) * (i + 1) / nx + rnd.uniform(-0.05, 0.05) for i in range(nx - 1)] + [HW - 0.24]
        for i in range(nx):
            k = rnd.uniform(0.82, 1.08)
            y1 = ys[r + 1] - 0.025
            if r == len(ys) - 2:
                pts = [(x, y) for x, y in o2 if y >= ys[r]]
                if pts:
                    pass
            mb.poly([V(xs[i] + 0.012, ys[r] + 0.012, 0.358), V(xs[i + 1] - 0.012, ys[r] + 0.012, 0.358),
                     V(xs[i + 1] - 0.012, y1, 0.358), V(xs[i] + 0.012, y1, 0.358)], kmul(C(0x34313b), k), V(0, 0, -1))
    # острие арки над плитами
    top = [(x, y) for x, y in o2 if y >= 3.62]
    if len(top) >= 3:
        mb.poly([V(x, y, 0.358) for x, y in [(-HW + 0.24, 3.62)] + top + [(HW - 0.24, 3.62)]], C(0x2e2b34), V(0, 0, -1))
    # алые жилы: хребет по центру и «ёлочка» ветвей
    Z = 0.352
    spine = crack(rnd, (0, 1.1, Z), (0, 3.9, Z), n=9, j=0.03)
    strip(mb, spine, (0, 0, -1), 0.045, VEIN, lift=0.0)
    for k in range(7):
        y = 1.35 + k * 0.36
        for s in (-1, 1):
            a = (0.0, y, Z)
            b = (s * (0.38 + 0.08 * (k % 2)), y + 0.32, Z)
            pts = crack(rnd, a, b, n=3, j=0.025)
            strip(mb, pts, (0, 0, -1), 0.03, VEIN, lift=0.0)
            c2 = (s * 0.56, y + 0.16, Z)
            strip(mb, crack(rnd, pts[2], c2, n=2, j=0.02), (0, 0, -1), 0.018, VEIN_HI, lift=0.0)
    # руны по дуге рамы
    for k in range(10):
        t = 0.08 + 0.84 * k / 9
        i = int(t * (len(arc) - 1))
        p0 = Vector((arc[i][0], arc[i][1])); p1 = Vector((arc[min(i + 1, len(arc) - 1)][0], arc[min(i + 1, len(arc) - 1)][1]))
        d = (p1 - p0).normalized() if (p1 - p0).length > 1e-6 else Vector((1, 0))
        nrm2 = Vector((-d.y, d.x))
        if nrm2.y > 0:
            nrm2 = -nrm2
        c = p0 + nrm2 * 0.08
        g = GLYPHS[(k * 5) % len(GLYPHS)]
        fr = lambda p, c=c, d=d, nrm2=nrm2: V(c.x + d.x * (p.x - 0.25) * 0.14 - nrm2.x * (p.y - 0.5) * 0.11, c.y + d.y * (p.x - 0.25) * 0.14 - nrm2.y * (p.y - 0.5) * 0.11, 0.354)
        glyph(mb, g, fr, 0.018, VEIN_HI, V(0, 0, -1))
    # боковые стойки со ступенчатыми навершиями
    for s in (-1, 1):
        x = s * 1.0
        cbox(mb, (x, 2.0, 0.62), (0.26, 3.1, 0.5), 0.04, TS, TS_HI)
        for k in range(3):
            y = 1.2 + k * 0.85
            strip(mb, [V(x - 0.09, y, 0.366), V(x, y + 0.12, 0.366), V(x + 0.09, y, 0.366)], (0, 0, -1), 0.02, VEIN)
        hull(mb, [V(x + dx, 3.55, 0.62 + dz) for dx in (-0.15, 0.15) for dz in (-0.27, 0.27)] + [V(x + s * 0.05, 4.05, 0.62)], TS_HI)
    return mb


def horn_tube(mb, pts, r0, r1, c0, c1, segs=6, rings_hi=True):
    """Изогнутый рог/бивень: трубка по точкам pts, радиус от r0 к r1, цвет от c0 к c1."""
    n = len(pts) - 1
    rings = []
    for i in range(n + 1):
        T = (pts[min(i + 1, n)] - pts[max(i - 1, 0)]).normalized()
        ref = V(0, 0, 1) if abs(T.z) < 0.9 else V(1, 0, 0)
        U = T.cross(ref).normalized()
        W = T.cross(U).normalized()
        r = r0 + (r1 - r0) * (i / n) ** 0.9
        rings.append([pts[i] + U * (r * math.cos(2 * math.pi * k / segs)) + W * (r * math.sin(2 * math.pi * k / segs)) for k in range(segs)])
    for k in range(n):
        c = cmix(c0, c1, (k / n) ** 1.4)
        if rings_hi and k % 2 == 1:
            c = kmul(c, 1.15)
        for j in range(segs):
            j1 = (j + 1) % segs
            mid = (rings[k][j] + rings[k][j1]) / 2
            mb.poly([rings[k][j], rings[k][j1], rings[k + 1][j1], rings[k + 1][j]], c, mid - pts[k])
    mb.poly(rings[0], c0, -(pts[1] - pts[0]))
    mb.poly(rings[-1], c1, pts[-1] - pts[-2])




def build_throne_tusks(side):
    """Ряд костяных бивней вдоль стойки спинки и большой рог над ней (одна сторона, s = side)."""
    mb = MB()
    s = side
    for k in range(4):
        y = 1.3 + k * 0.62
        a = V(s * 1.12, y, 0.6)
        pts = curve(a, a + V(s * 0.45, 0.2, -0.05), a + V(s * 0.5, 0.75 + 0.05 * k, -0.25), n=7)
        horn_tube(mb, pts, 0.1, 0.012, BONE_DK, BONE_HI)
    a = V(s * 1.0, 3.9, 0.62)
    pts = curve(a, a + V(s * 0.95, 0.45, 0.05), a + V(s * 0.55, 1.75, -0.35), n=12)
    horn_tube(mb, pts, 0.16, 0.016, BONE_DK, BONE_HI)
    return mb


def build_throne_skull():
    """Череп демона на вершине спинки: светящиеся глаза и пасть, витые рога."""
    mb = MB()
    c = V(0, 4.2, 0.2)
    SK, SK_HI, SK_DK = C(0x34303a), C(0x4c4756), C(0x1c1a20)
    pts = []
    for k in range(10):
        a = 2 * math.pi * k / 10
        for y, r in ((0.05, 0.2), (0.2, 0.24), (0.36, 0.2), (0.45, 0.1)):
            pts.append(c + V(r * math.sin(a), y, r * 0.85 * math.cos(a)))
    hull(mb, pts, lambda n: SK_HI if n.y > 0.45 else (SK if n.y > -0.4 else SK_DK))
    # скулы и челюсть
    hull(mb, [c + V(dx, dy, dz) for dx, dy, dz in ((-0.2, 0.05, -0.12), (0.2, 0.05, -0.12), (-0.16, -0.14, -0.18), (0.16, -0.14, -0.18),
                                                  (-0.1, -0.24, -0.15), (0.1, -0.24, -0.15), (-0.15, 0.0, 0.08), (0.15, 0.0, 0.08), (0, -0.26, 0.0))],
         lambda n: SK if n.z > -0.5 else SK_HI)
    # глазницы и пасть — светятся
    for e in (-1, 1):
        q = c + V(e * 0.085, 0.15, -0.205)
        mb.poly([q + V(-0.06, -0.025 + 0.02 * e * 0, 0), q + V(0.06, -0.04 * e * 0 - 0.03, 0), q + V(0.05 * e, 0.035, 0.0)] if e > 0 else
                [q + V(-0.06, -0.03, 0), q + V(0.06, -0.025, 0), q + V(-0.05, 0.035, 0)], VEIN_HI, V(0, 0, -1))
    mb.poly([c + V(-0.09, -0.15, -0.19), c + V(0.09, -0.15, -0.19), c + V(0.06, -0.08, -0.215), c + V(-0.06, -0.08, -0.215)], VEIN, V(0, 0, -1))
    for i in range(5):
        x = -0.08 + i * 0.04
        hull(mb, [c + V(x - 0.012, -0.08, -0.22), c + V(x + 0.012, -0.08, -0.22), c + V(x, -0.12, -0.225), c + V(x, -0.08, -0.2)], BONE_HI)
    # нос
    mb.poly([c + V(-0.03, 0.02, -0.215), c + V(0.03, 0.02, -0.215), c + V(0, 0.08, -0.218)], SK_DK, V(0, 0, -1))
    # рога
    for e in (-1, 1):
        a = c + V(e * 0.18, 0.32, 0.0)
        pts = curve(a, a + V(e * 0.4, 0.15, 0.05), a + V(e * 0.32, 0.62, -0.12), n=8)
        horn_tube(mb, pts, 0.075, 0.01, C(0x3a2226), C(0x8a5a4a))
    return mb


def build_throne_wing(side):
    """Перепончатое крыло: кость-«плечо», запястье, четыре пальца и перепонка с фестонами (двусторонняя)."""
    mb = MB()
    s = side
    root = V(s * 1.05, 3.55, 0.78)
    wrist = V(s * 1.85, 4.85, 0.82)
    tips = [V(s * 3.0, 5.55, 0.55), V(s * 3.35, 4.45, 0.5), V(s * 3.05, 3.2, 0.55), V(s * 2.4, 2.25, 0.65)]
    WB, WB_HI = C(0x3a3440), C(0x5a5266)
    horn_tube(mb, curve(root, (root + wrist) / 2 + V(0, 0.2, 0.05), wrist, n=5), 0.08, 0.06, WB, WB_HI, rings_hi=False)
    hull(mb, [wrist + V(dx, dy, dz) for dx in (-0.09, 0.09) for dy in (-0.09, 0.09) for dz in (-0.07, 0.07)] + [wrist + V(s * 0.05, 0.28, 0.0)], WB_HI)
    # коготь на запястье
    horn_tube(mb, curve(wrist + V(0, 0.08, 0), wrist + V(s * -0.05, 0.3, 0), wrist + V(s * -0.2, 0.42, -0.05), n=4), 0.04, 0.006, WB, C(0xd8ccb4), segs=5)
    for k, t in enumerate(tips):
        mid = (wrist + t) / 2 + V(0, 0.12 - 0.08 * k, -0.05)
        horn_tube(mb, curve(wrist, mid, t, n=6), 0.05, 0.012, WB, WB_HI, segs=5, rings_hi=False)
    # перепонка: между пальцами и от последнего пальца к корню, кромка — фестоны внутрь
    chain = [tips[0], tips[1], tips[2], tips[3], root + V(s * 0.1, -0.5, 0.0)]
    for k in range(len(chain) - 1):
        a, b = chain[k], chain[k + 1]
        m = (a + b) / 2
        inward = (wrist - m).normalized() * (0.28 if k < 3 else 0.2)
        e1, e2 = a.lerp(b, 0.33) + inward * 0.8, a.lerp(b, 0.66) + inward * 0.8
        poly = [wrist, a, e1, m + inward, e2, b]
        for p_ in poly:
            pass
        cfront = MEMB if k % 2 == 0 else MEMB_HI
        n_front = V(0, 0, -1)
        front = [p + V(0, 0, -0.012) for p in poly]
        back = [p + V(0, 0, 0.012) for p in reversed(poly)]
        if s < 0:
            front, back = back, front
        mb.poly(front, cfront, n_front)
        mb.poly(back, kmul(cfront, 0.8), V(0, 0, 1))
        # алые прожилки по перепонке
        strip(mb, [wrist.lerp(m + inward, 0.25), wrist.lerp(m + inward, 0.85)], (0, 0, -1), 0.025, VEIN, lift=0.02)
    return mb


GATE_S, GATE_H = 2 * GATE_HW, GATE_APEX - GATE_SPRING


def build_gate_frame():
    mb = MB(ao=lambda p: 0.66 + 0.34 * smooth(0, 2.2, p.y))
    S_, HI, DK = ST_MD, ST_LT, ST_DK
    for s in (-1, 1):
        cbox(mb, (s * 3.05, GATE_SPRING / 2, -0.05), (1.1, GATE_SPRING, 1.5), 0.08, S_, HI)
        cbox(mb, (s * 3.05, 0.3, 0.0), (1.4, 0.6, 1.8), 0.08, DK, S_)
        lathe(mb, [(0.2, 0.6), (0.2, GATE_SPRING - 0.2)], 8, ST_HI, c=(s * 2.72, 0, 0.78), cap0=False)
        lathe(mb, [(0.26, GATE_SPRING - 0.25), (0.34, GATE_SPRING - 0.05), (0.34, GATE_SPRING + 0.08)], 8, HI, c=(s * 2.72, 0, 0.78))
        cbox(mb, (s * 3.05, GATE_SPRING + 2.4, -0.05), (0.7, 4.8, 0.9), 0.05, S_, HI)
        hull(mb, [V(s * 3.05 + dx, GATE_SPRING + 4.8, -0.05 + dz) for dx in (-0.4, 0.4) for dz in (-0.5, 0.5)] + [V(s * 3.05, GATE_SPRING + 6.4, -0.05)], HI)
    prof = [(0.0, -0.75), (0.0, 0.35), (0.22, 0.75), (1.15, 0.75), (1.15, -0.75)]
    pts = [V(a, GATE_SPRING + y, 0) for a, y in arch_pts(GATE_S, GATE_H, 10)]
    rib(mb, pts, V(0, 0, 1), prof, None, colf=lambda k, j: HI if j in (1, 2) else (S_ if k % 2 == 0 else ST))
    # тёмный тоннель за створками
    for s in (-1, 1):
        mb.poly([V(s * GATE_HW, 0, -0.75), V(s * GATE_HW, 0, -3.5), V(s * GATE_HW, GATE_SPRING, -3.5), V(s * GATE_HW, GATE_SPRING, -0.75)], DK, V(-s, 0, 0))
    return mb


def build_gate_door(side):
    """Створка. Петля в x = 0; для левой (side=−1) створка тянется в +X."""
    mb = MB(ao=lambda p: 0.72 + 0.28 * smooth(0, 1.5, p.y))
    WOOD, WOOD_D = C(0x4e2e1c), C(0x2e1a10)
    arc = [(a, GATE_SPRING + y) for a, y in arch_pts(GATE_S, GATE_H, 10)]
    half = [(x, y) for x, y in arc if x <= 1e-6]
    outline = [(-GATE_HW, 0.0), (0.0, 0.0)] + list(reversed(half))
    outline = [(x + GATE_HW, y) for x, y in outline]
    planks = 5
    w = GATE_HW / planks
    area = sum(outline[i][0] * outline[(i + 1) % len(outline)][1] - outline[(i + 1) % len(outline)][0] * outline[i][1] for i in range(len(outline)))
    clip = outline if area > 0 else list(reversed(outline))
    for k in range(planks):
        x0, x1 = k * w, (k + 1) * w
        cell = clip_poly([(x0, -1), (x1, -1), (x1, 10), (x0, 10)], clip)
        if len(cell) < 3:
            continue
        col = kmul(WOOD, 0.85 + random.random() * 0.3)
        cx = sum(p[0] for p in cell) / len(cell); cy = sum(p[1] for p in cell) / len(cell)
        inner = []
        for x, y in cell:
            inner.append((x + (0.035 if x < cx else -0.035), y + (0.035 if y < cy else -0.035)))
        mb.poly([V(x, y, 0.12) for x, y in inner], col, V(0, 0, 1))
        for i in range(len(cell)):
            j = (i + 1) % len(cell)
            mb.poly([V(cell[i][0], cell[i][1], 0.09), V(cell[j][0], cell[j][1], 0.09), V(inner[j][0], inner[j][1], 0.12), V(inner[i][0], inner[i][1], 0.12)], WOOD_D, V(0, 0, 1))
    mb.poly([V(x, y, -0.12) for x, y in outline], WOOD_D, V(0, 0, -1))
    n = len(outline)
    cx = sum(p[0] for p in outline) / n; cy = sum(p[1] for p in outline) / n
    for i in range(n):
        j = (i + 1) % n
        a, b = outline[i], outline[j]
        mb.poly([V(a[0], a[1], 0.09), V(b[0], b[1], 0.09), V(b[0], b[1], -0.12), V(a[0], a[1], -0.12)], WOOD_D,
                V((a[0] + b[0]) / 2 - cx, (a[1] + b[1]) / 2 - cy, 0))
    for y in (0.9, 2.6, 4.3):
        cbox(mb, (1.2, y, 0.15), (2.3, 0.18, 0.06), 0.02, IRON, IRON_HI)
        for k in range(5):
            sx = 0.25 + k * 0.48
            hull(mb, [V(sx + dx, y + dy, 0.18) for dx in (-0.05, 0.05) for dy in (-0.05, 0.05)] + [V(sx, y, 0.27)], IRON_HI)
    frs = []
    for i in range(9):
        a = 2 * math.pi * i / 8
        U = V(math.cos(a), math.sin(a), 0)
        frs.append((V(2.2, 2.0, 0.2) + U * 0.16, U, V(0, 0, 1)))
    sweep(mb, [(-0.025, -0.025), (0.025, -0.025), (0.025, 0.025), (-0.025, 0.025)], frs, BRONZE, cap0=False, cap1=False)
    if side > 0:
        mb.xform(lambda p: V(-p.x, p.y, p.z))
        mb.f = [(list(reversed(i)), list(reversed(c))) for i, c in mb.f]
    return mb


def build_gate_skull():
    mb = MB()
    BONE = C(0xe8e0d0)
    lathe(mb, [(0.0, -0.42), (0.28, -0.36), (0.42, -0.1), (0.44, 0.12), (0.36, 0.34), (0.2, 0.46), (0.0, 0.5)], 8, BONE, phase=math.pi / 8)
    cbox(mb, (0, -0.48, 0.1), (0.46, 0.2, 0.36), 0.04, C(0xd0c8b8), BONE)
    for s in (-1, 1):
        mb.poly([V(s * 0.17 + dx, 0.02 + dy, 0.43) for dx, dy in ((-0.1, -0.07), (0.1, -0.07), (0.08, 0.08), (-0.08, 0.08))], C(0x24002e), V(0, 0, 1))
        mb.poly([V(s * 0.17 + dx, 0.02 + dy, 0.44) for dx, dy in ((-0.035, -0.02), (0.035, -0.02), (0.0, 0.04))], C(0xd080ff), V(0, 0, 1))
        fr = []
        for i in range(6):
            t = i / 5
            fr.append((V(s * (0.32 + 0.45 * t), 0.3 + 0.55 * t * t, -0.05 * t), V(0, 0, 1), 0.12 * (1 - t) + 0.01))
        rings = [[P + V(0, r * math.cos(2 * math.pi * k / 5), 0) + W * (r * math.sin(2 * math.pi * k / 5)) for k in range(5)] for (P, W, r) in fr]
        for k in range(5):
            for j in range(5):
                j1 = (j + 1) % 5
                mid = (rings[k][j] + rings[k][j1]) / 2
                mb.poly([rings[k][j], rings[k][j1], rings[k + 1][j1], rings[k + 1][j]], cmix(C(0x3a2a30), BONE, k / 5), mid - fr[k][0])
        mb.poly(rings[0], C(0x3a2a30), V(-s, 0, 0))
    mb.poly([V(dx, -0.12 + dy, 0.44) for dx, dy in ((-0.06, -0.05), (0.06, -0.05), (0.0, 0.06))], C(0x24002e), V(0, 0, 1))
    return mb


def build_banner():
    """Рваное знамя: точка подвеса — середина верха (0,0,0), висит вниз, лицом в +Z. Красное поле, золотой герб."""
    mb = MB()
    rnd = random.Random(77)
    RED, RED_D, GOLD_, PURP = C(0x8a1428), C(0x4a0816), C(0xd0a040), C(0xb050ff)
    w, h1 = 0.6, -3.1
    bottom = []
    nb = 9
    for i in range(nb + 1):
        x = w - 2 * w * i / nb
        deep = (i % 2 == 1)
        bottom.append((x, h1 - (rnd.uniform(0.45, 0.8) if deep else rnd.uniform(0.05, 0.25))))
    outline = [(-w, -0.1), (w, -0.1), (w, -1.9), (w - 0.07, -2.05), (w, -2.2)] + bottom + [(-w, -2.6), (-w + 0.06, -2.72), (-w, -2.85)]
    t = 0.02
    mb.poly([V(x, y, -t) for x, y in outline], RED_D, V(0, 0, -1))
    mb.poly([V(x, y, t) for x, y in outline], RED, V(0, 0, 1))
    n = len(outline)
    for i in range(n):
        j = (i + 1) % n
        a, b = outline[i], outline[j]
        mb.poly([V(a[0], a[1], t), V(b[0], b[1], t), V(b[0], b[1], -t), V(a[0], a[1], -t)], RED_D,
                V((a[0] + b[0]) / 2, (a[1] + b[1]) / 2 + 1.6, 0))
    z = t + 0.003
    # золотая кайма сверху и по бокам, полоса над лохмотьями
    for (x0, x1, y0, y1) in ((-w, w, -0.24, -0.1), (-w + 0.04, -w + 0.12, -2.5, -0.24), (w - 0.12, w - 0.04, -1.85, -0.24), (-w + 0.04, w - 0.04, -2.95, -2.84)):
        mb.poly([V(x0, y0, z), V(x1, y0, z), V(x1, y1, z), V(x0, y1, z)], GOLD_, V(0, 0, 1))
    # герб: рогатая голова с оком
    z2 = z + 0.003
    for s in (-1, 1):
        horn = [(s * 0.12, -1.45), (s * 0.3, -1.3), (s * 0.44, -1.0), (s * 0.48, -0.6), (s * 0.36, -0.9), (s * 0.22, -1.15), (s * 0.08, -1.32)]
        mb.poly([V(x, y, z2) for x, y in horn], GOLD_, V(0, 0, 1))
    head = [(0.27 * math.sin(2 * math.pi * k / 10), -1.75 + 0.3 * math.cos(2 * math.pi * k / 10)) for k in range(10)]
    mb.poly([V(x, y, z2) for x, y in head], GOLD_, V(0, 0, 1))
    mb.poly([V(x, y, z2 + 0.003) for x, y in ((0.0, -1.58), (0.14, -1.74), (0.0, -1.9), (-0.14, -1.74))], PURP, V(0, 0, 1))
    mb.poly([V(x, y, z2) for x, y in ((-0.1, -2.02), (0.1, -2.02), (0.0, -2.5))], GOLD_, V(0, 0, 1))
    # перекладина
    frs = [(V(-0.78, 0.0, 0.0), V(0, 1, 0), V(0, 0, 1)), (V(0.78, 0.0, 0.0), V(0, 1, 0), V(0, 0, 1))]
    sq = [(0.05 * math.cos(2 * math.pi * k / 6), 0.05 * math.sin(2 * math.pi * k / 6)) for k in range(6)]
    sweep(mb, sq, frs, IRON)
    for s in (-1, 1):
        lathe(mb, [(0.0, -0.08), (0.08, -0.02), (0.08, 0.02), (0.0, 0.08)], 6, GOLD_, c=(s * 0.82, 0, 0), cap0=False, cap1=False)
    return mb


# ======================================================================
for ob in list(bpy.data.objects):
    bpy.data.objects.remove(ob)

MIRROR = {"hall_aisle_bay", "hall_aisle_door", "hall_plinth", "hall_nave_wall", "hall_web_side", "hall_balustrade"}
BUILD = [
    ("hall_floor", build_floor, None),
    ("hall_floor_runes", build_floor_runes, None),
    ("hall_dais", build_dais, None),
    ("hall_balustrade", build_balustrade, None),
    ("hall_pier_base", build_pier_base, None),
    ("hall_pier_shaft", build_pier_shaft, 50),
    ("hall_pier_cap", build_pier_cap, None),
    ("hall_arcade", build_arcade, None),
    ("hall_nave_wall", build_nave_wall, 50),
    ("hall_nave_ribs", build_nave_ribs, 50),
    ("hall_web_side", build_web_side, 40),
    ("hall_web_tr", build_web_tr, 40),
    ("hall_tr_ribs_end", build_tr_ribs_end, 50),
    ("hall_aisle_bay", build_aisle_bay, 50),
    ("hall_aisle_door", build_aisle_door, None),
    ("hall_plinth", build_plinth, None),
    ("hall_glass_aisle", lambda: build_glass(AW_HW, AW_SPRING - AW_SILL, AW_APEX - AW_SPRING, 1.35, 0.5, eye_y=AW_SPRING + 0.95 - AW_SILL, seed=1), None),
    ("hall_glass_high", lambda: build_glass(CL_HW, CL_SPRING - CL_SILL, CL_APEX - CL_SPRING, 1.0, 0.42, seed=2), None),
    ("hall_glass_tall", lambda: build_glass(UPPER[1][1], UPPER[1][3] - UPPER[1][2], UPPER[1][4] - UPPER[1][3], 3.2, 0.62, seed=3), None),
    ("hall_glass_side", lambda: build_glass(UPPER[0][1], UPPER[0][3] - UPPER[0][2], UPPER[0][4] - UPPER[0][3], 2.4, 0.44, seed=4), None),
    ("hall_block", lambda: build_block(2 * 2.05 / 3, (LOW_TOP - 0.44) / 3, splits=((-0.25,), (0.35,))), None),
    ("hall_block_side", lambda: build_block(2.05 - 1.1, (AW_SPRING - LOW_TOP) / 2, splits=((0.1,), (-0.3,)), base=0x5c6170), None),
    ("hall_entrance", build_entrance, None),
    ("hall_end", build_end, None),
    ("hall_brazier_stand", build_brazier_stand, None),
    ("hall_brazier_bowl", build_brazier_bowl, None),
    ("hall_torch", build_torch, None),
    ("hall_torch_flame", build_torch_flame, None),
    ("hall_throne_plinth", lambda: tk(build_throne_plinth()), None),
    ("hall_throne_seat", lambda: tk(build_throne_seat()), None),
    ("hall_throne_back", lambda: tk(build_throne_back()), None),
    ("hall_throne_arms", lambda: tk(build_throne_arms()), None),
    ("hall_throne_tusks_L", lambda: tk(build_throne_tusks(-1)), 70),
    ("hall_throne_tusks_R", lambda: tk(build_throne_tusks(1)), 70),
    ("hall_throne_skull", lambda: tk(build_throne_skull()), None),
    ("hall_throne_wing_L", lambda: tk(build_throne_wing(-1)), None),
    ("hall_throne_wing_R", lambda: tk(build_throne_wing(1)), None),
    ("hall_gate_frame", build_gate_frame, 50),
    ("hall_gate_door_L", lambda: build_gate_door(-1), None),
    ("hall_gate_door_R", lambda: build_gate_door(1), None),
    ("hall_gate_skull", build_gate_skull, 60),
    ("hall_banner", build_banner, None),
]
total = 0
for name, fn, sm in BUILD:
    mb = fn()
    if name in MIRROR:
        for nm, m in ((name + "_R", mb), (name + "_L", mb.mirrored())):
            ob = m.build(nm, sm)
            total += sum(len(p.vertices) - 2 for p in ob.data.polygons)
    else:
        ob = mb.build(name, sm)
        total += sum(len(p.vertices) - 2 for p in ob.data.polygons)
print("[hall] total tris (по одному экземпляру): %d" % total)

bpy.ops.export_scene.gltf(filepath=OUT, export_format='GLB', export_vertex_color='ACTIVE', export_all_vertex_colors=False,
                          export_normals=True, export_materials='NONE', export_yup=True, export_apply=False,
                          export_tangents=False)
print("[hall] written", OUT)
