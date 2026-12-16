# Общие помощники для модульных наборов Blender -> Godot (тронный зал, предметы, казарма).
# Координаты — как в Godot: X вправо, Y вверх, Z «к зрителю»; MB.build переводит в оси Blender.
# Цвет — в вершинах (FLOAT_COLOR, по углам). Альфа цвета = 0 — грань «светится» (в Godot её не гасит свет: HallKit.lit()).
import bpy, bmesh, math, random, sys
from mathutils import Vector

# Материал грани (для шейдера WorldMat в игре): кодируется в альфе цвета вершины, a = 0.40 + 0.05·id.
# Без материала (m=None) — альфа 1: в игре берётся материал по умолчанию (камень; у обломков — по типу Destruct).
M_STONE, M_WOOD, M_IRON, M_CLOTH, M_BONE, M_LEATHER, M_FUR, M_GEM, M_GROUND, M_GOLD, M_PAPER, M_STRAW = range(12)


def C(h, k=1.0, m=None):
    def f(c):
        c /= 255.0
        return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4
    return (f((h >> 16) & 255) * k, f((h >> 8) & 255) * k, f(h & 255) * k, 1.0 if m is None else 0.40 + 0.05 * m)


def mat(c, m):
    """Тот же цвет с другим материалом."""
    return (c[0], c[1], c[2], 0.40 + 0.05 * m)


def kmul(c, k):
    return (c[0] * k, c[1] * k, c[2] * k, c[3] if len(c) > 3 else 1.0)


def cmix(a, b, t):
    """Смешение цветов; материал (альфа) — не смешивается, берётся у ближнего."""
    return (a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t, a[2] + (b[2] - a[2]) * t, a[3] if t < 0.5 else b[3])


def G(h, k=1.0):
    """Светящийся цвет: альфа 0 — в игре грань не затеняется (руны, трещины, глаза, угли)."""
    c = C(h, k)
    return (c[0], c[1], c[2], 0.0)


def glow(c):
    return (c[0], c[1], c[2], 0.0)


def smooth(e0, e1, x):
    t = max(0.0, min(1.0, (x - e0) / (e1 - e0)))
    return t * t * (3 - 2 * t)


# холодный серо-синий камень, как на референсе
ST = C(0x5f6474, m=M_STONE)
ST_HI = C(0x7f8598, m=M_STONE)
ST_LT = C(0x9aa0b4, m=M_STONE)
ST_MD = C(0x6b7082, m=M_STONE)
ST_DK = C(0x3d414e, m=M_STONE)
ST_DD = C(0x23252e, m=M_STONE)
FLOOR = C(0x585b66, m=M_STONE)
PATH = C(0x6a6e7b, m=M_STONE)
BAND = C(0x474b58, m=M_STONE)
WEB = C(0x464a58, m=M_STONE)


V = lambda x, y, z: Vector((x, y, z))
UP = V(0, 1, 0)


def newell(pts):
    n = Vector((0, 0, 0))
    for i in range(len(pts)):
        a = pts[i]; b = pts[(i + 1) % len(pts)]
        n.x += (a.y - b.y) * (a.z + b.z)
        n.y += (a.z - b.z) * (a.x + b.x)
        n.z += (a.x - b.x) * (a.y + b.y)
    return n


# ---------- сборщик меша ----------
class MB:
    def __init__(self, ao=None):
        self.v = []
        self.f = []
        self.ao = ao      # ao(p) -> множитель яркости (тень снизу, у колонн и т.п.)

    def poly(self, pts, col, out=None):
        pts = [Vector(p) for p in pts]
        clean = []
        for p in pts:
            if not clean or (p - clean[-1]).length > 1e-6:
                clean.append(p)
        if len(clean) > 2 and (clean[0] - clean[-1]).length < 1e-6:
            clean.pop()
        if len(clean) < 3:
            return
        pts = clean
        if out is not None and newell(pts).dot(Vector(out)) < 0:
            pts.reverse()
        base = len(self.v)
        cols = []
        for p in pts:
            c = col(p) if callable(col) else col
            if self.ao:
                c = kmul(c, self.ao(p))
            cols.append(c)
        self.v.extend(pts)
        self.f.append((list(range(base, base + len(pts))), cols))

    def add(self, other):
        base = len(self.v)
        self.v.extend(other.v)
        for idx, cols in other.f:
            self.f.append(([i + base for i in idx], cols))

    def xform(self, fn):
        self.v = [fn(p) for p in self.v]
        return self

    def mirrored(self):
        """Зеркало по X (левая сторона зала) с разворотом граней."""
        m = MB()
        m.v = [V(-p.x, p.y, p.z) for p in self.v]
        m.f = [(list(reversed(i)), list(reversed(c))) for i, c in self.f]
        return m

    def build(self, name, smooth_deg=None):
        me = bpy.data.meshes.new(name)
        me.from_pydata([(p.x, -p.z, p.y) for p in self.v], [], [i for i, _ in self.f])
        attr = me.color_attributes.new("Color", 'FLOAT_COLOR', 'CORNER')
        for poly, (_, cols) in zip(me.polygons, self.f):
            for k, li in enumerate(poly.loop_indices):
                attr.data[li].color = cols[k]
        me.color_attributes.active_color = attr
        me.color_attributes.render_color_index = 0
        bm = bmesh.new()
        bm.from_mesh(me)
        bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-4)
        bm.to_mesh(me)
        bm.free()
        if smooth_deg is None:
            me.shade_flat()
        else:
            me.shade_smooth()
            me.set_sharp_from_angle(angle=math.radians(smooth_deg))
        me.validate(clean_customdata=False)
        ob = bpy.data.objects.new(name, me)
        bpy.context.scene.collection.objects.link(ob)
        print("[hall] %-24s %6d tris" % (name, sum(len(p.vertices) - 2 for p in me.polygons)))
        return ob


# ---------- примитивы ----------
def hull(mb, pts, colf):
    """Выпуклая оболочка точек. colf(нормаль) -> цвет грани."""
    bm = bmesh.new()
    vs = [bm.verts.new(p) for p in pts]
    bmesh.ops.convex_hull(bm, input=vs)
    bm.normal_update()
    for f in list(bm.faces):
        n = f.normal.copy()
        mb.poly([v.co.copy() for v in f.verts], colf(n) if callable(colf) else colf, n)
    bm.free()


def cbox(mb, c, s, b, col, hi=None, rot=None):
    """Коробка с фасками b. c — центр, s — полные размеры. Фаски светлее (hi) — «блик на ребре»."""
    hx, hy, hz = s[0] / 2, s[1] / 2, s[2] / 2
    pts = []
    for sx in (-1, 1):
        for sy in (-1, 1):
            for sz in (-1, 1):
                pts.append(V(sx * hx, sy * (hy - b), sz * (hz - b)))
                pts.append(V(sx * (hx - b), sy * hy, sz * (hz - b)))
                pts.append(V(sx * (hx - b), sy * (hy - b), sz * hz))
    if rot:
        pts = [rot(p) for p in pts]
    pts = [p + Vector(c) for p in pts]
    hic = hi if hi is not None else kmul(col, 1.22)

    def colf(n):
        ax = max(abs(n.x), abs(n.y), abs(n.z))
        return col if ax > 0.97 else hic
    if rot:
        def colf(n):  # noqa: F811
            return col if any(abs(n.dot(rot(V(*a)).normalized())) > 0.97 for a in ((1, 0, 0), (0, 1, 0), (0, 0, 1))) else hic
    hull(mb, pts, colf)


def lathe(mb, prof, segs, col, c=(0, 0, 0), phase=0.0, cap0=True, cap1=True, colf=None):
    """Тело вращения вокруг Y. prof: [(r, y)] снизу вверх."""
    c = Vector(c)
    ang = [phase + 2 * math.pi * i / segs for i in range(segs)]

    def P(r, y, a):
        return c + V(r * math.sin(a), y, r * math.cos(a))
    for j in range(len(prof) - 1):
        (r0, y0), (r1, y1) = prof[j], prof[j + 1]
        dr, dy = r1 - r0, y1 - y0
        cj = colf(j) if colf else col
        for i in range(segs):
            a0, a1 = ang[i], ang[(i + 1) % segs]
            am = (a0 + a1) / 2 if i < segs - 1 else a0 + math.pi / segs
            rad = V(math.sin(am), 0, math.cos(am))
            hint = rad * dy + V(0, -dr, 0)
            pts = [P(r0, y0, a0), P(r0, y0, a1), P(r1, y1, a1), P(r1, y1, a0)]
            if r0 < 1e-6:
                pts = [P(0, y0, 0), P(r1, y1, a1), P(r1, y1, a0)]
            elif r1 < 1e-6:
                pts = [P(r0, y0, a0), P(r0, y0, a1), P(0, y1, 0)]
            mb.poly(pts, cj, hint)
    if cap0 and prof[0][0] > 1e-6:
        mb.poly([P(prof[0][0], prof[0][1], a) for a in ang], colf(0) if colf else col, V(0, -1, 0))
    if cap1 and prof[-1][0] > 1e-6:
        mb.poly([P(prof[-1][0], prof[-1][1], a) for a in ang], colf(len(prof) - 2) if colf else col, V(0, 1, 0))


def sweep(mb, prof, frames, col, cap0=True, cap1=True, colf=None):
    """Протяжка замкнутого профиля [(u, v)] по кадрам [(P, U, W)]: точка = P + U*u + W*v."""
    n = len(prof)
    pu = sum(p[0] for p in prof) / n
    pv = sum(p[1] for p in prof) / n
    rings = [[P + U * u + W * v for (u, v) in prof] for (P, U, W) in frames]
    for k in range(len(rings) - 1):
        P, U, W = frames[k]
        for j in range(n):
            j1 = (j + 1) % n
            um = (prof[j][0] + prof[j1][0]) / 2 - pu
            vm = (prof[j][1] + prof[j1][1]) / 2 - pv
            mb.poly([rings[k][j], rings[k][j1], rings[k + 1][j1], rings[k + 1][j]],
                    colf(k, j) if colf else col, U * um + W * vm)
    if cap0:
        t = sum(rings[1], Vector()) / n - sum(rings[0], Vector()) / n
        mb.poly(rings[0], colf(0, 0) if colf else col, -t)
    if cap1:
        t = sum(rings[-1], Vector()) / n - sum(rings[-2], Vector()) / n
        mb.poly(rings[-1], colf(len(rings) - 2, 0) if colf else col, t)


def arch_rise(a, S, H):
    """Подъём арки (над пятой) на расстоянии a от середины: стрельчатая при H ≥ S/2, иначе лучковая."""
    h = S / 2.0
    a = min(abs(a), h)
    if H >= h - 1e-9:
        R = (h * h + H * H) / S
        xc = h - R
        return math.sqrt(max(0.0, R * R - (a - xc) ** 2))
    R = (h * h + H * H) / (2 * H)
    return (H - R) + math.sqrt(max(0.0, R * R - a * a))


def arch_pts(S, H, n):
    """Интрадос арки [(a, подъём)] от левой пяты через вершину к правой; 2n+1 точек, вершина — индекс n."""
    h = S / 2.0
    right = []
    if H >= h - 1e-9:
        R = (h * h + H * H) / S
        xc = h - R
        a1 = math.atan2(H, -xc)
        for i in range(n + 1):
            t = a1 * i / n
            right.append((xc + R * math.cos(t), R * math.sin(t)))
    else:
        R = (h * h + H * H) / (2 * H)
        cy = H - R
        a0 = math.atan2(-cy, h)
        for i in range(n + 1):
            t = a0 + (math.pi / 2 - a0) * i / n
            right.append((R * math.cos(t), cy + R * math.sin(t)))
    right[0] = (h, 0.0)
    right[-1] = (0.0, H)
    left = [(-x, y) for x, y in right]
    return left + list(reversed(right))[1:]


def rib(mb, pts, side, prof, col, colf=None, cap0=False, cap1=False):
    """Протяжка профиля вдоль ломаной pts (нервюра, арка). side — поперёк (v); U = side × T — «наружу» от проёма."""
    n = len(pts)
    fr = []
    for i in range(n):
        a = pts[max(i - 1, 0)]; b = pts[min(i + 1, n - 1)]
        T = (b - a).normalized()
        U = side.cross(T).normalized()
        fr.append((pts[i], U, side))
    sweep(mb, prof, fr, col, cap0, cap1, colf)


def plane_x(x0):
    """Стена лицом по оси X: a — вдоль Z."""
    return lambda a, y: V(x0, y, a)


def plane_z(z0):
    """Стена лицом по оси Z: a — вдоль X."""
    return lambda a, y: V(a, y, z0)


def stone(mb, P, out, l, r, b, t, col, g=0.025, bevel=0.0, depth=0.03):
    """Камень кладки на грани стены: лицо в плоскости, фаски уходят к затирке на глубину depth."""
    if bevel <= 0:
        mb.poly([P(l + g, b + g), P(r - g, b + g), P(r - g, t - g), P(l + g, t - g)], col, out)
        return
    o0 = [P(l + g, b + g) - out * depth, P(r - g, b + g) - out * depth, P(r - g, t - g) - out * depth, P(l + g, t - g) - out * depth]
    i0 = [P(l + g + bevel, b + g + bevel), P(r - g - bevel, b + g + bevel), P(r - g - bevel, t - g - bevel), P(l + g + bevel, t - g - bevel)]
    mb.poly(i0, col, out)
    shades = (0.72, 0.9, 1.24, 0.9)   # низ, правая, верх, левая фаска
    for i in range(4):
        j = (i + 1) % 4
        mb.poly([o0[i], o0[j], i0[j], i0[i]], kmul(col, shades[i]), out)


def ashlar(mb, P, out, a0, a1, y0, y1, base=None, sw=1.2, sh=0.6, seed=1, bevel=0.0, depth=0.03, g=0.025):
    """Кладка прямоугольника: ряды камней вразбежку, у каждого камня свой тон, тёмная затирка в швах."""
    if a1 - a0 < 1e-6 or y1 - y0 < 1e-6:
        return
    rnd = random.Random(seed)
    out = Vector(out)
    base = base or ST
    mb.poly([P(a0, y0) - out * depth, P(a1, y0) - out * depth, P(a1, y1) - out * depth, P(a0, y1) - out * depth], ST_DD, out)
    y = y0
    row = 0
    while y < y1 - 1e-6:
        yt = min(y1, y + sh)
        if y1 - yt < sh * 0.35:
            yt = y1
        a = a0 - (rnd.uniform(0.2, 0.8) * sw if row % 2 else 0.0)
        while a < a1 - 1e-6:
            b = min(a1, a + sw * rnd.uniform(0.7, 1.3))
            if a1 - b < sw * 0.3:
                b = a1
            l = max(a0, a)
            if b - l > 0.06:
                stone(mb, P, out, l, b, y, yt, kmul(base, rnd.uniform(0.84, 1.12)), g, bevel, depth)
            a = b
        y = yt
        row += 1


def reveal(mb, P, out, outline, center, depth, col, sill_col=None, back=None):
    """Откосы проёма: контур outline (замкнутый, [(a, y)]) уходит в толщу стены на depth; последний отрезок — низ."""
    out = Vector(out)
    n = len(outline)
    for i in range(n):
        p, q = outline[i], outline[(i + 1) % n]
        m = ((p[0] + q[0]) / 2, (p[1] + q[1]) / 2)
        hint = P(*center) - P(*m)
        c = sill_col if (sill_col is not None and i == n - 1) else col
        mb.poly([P(*p), P(*q), P(*q) - out * depth, P(*p) - out * depth], c, hint)
    if back is not None:
        mb.poly([P(a, y) - out * depth for a, y in outline], back, out)


def wall_row(mb, P, out, a0, a1, y0, y1, openings, col, depth=0.0, jamb=None, back=None, stones=None, n=8, sill_col=None):
    """Полоса стены [a0, a1] × [y0, y1] со стрельчатыми проёмами (ac, hw, sill, spring, apex) по возрастанию ac.
    Между проёмами — прямоугольники (кладка, если stones), над проёмом — две половины с вырезом по арке."""
    out = Vector(out)

    def rect(l, r, b, t, k):
        if r - l > 1e-6 and t - b > 1e-6:
            if stones:
                ashlar(mb, P, out, l, r, b, t, seed=k, **stones)
            else:
                mb.poly([P(l, b), P(r, b), P(r, t), P(l, t)], col, out)
    cur = a0
    for k, (ac, hw, sill, spr, apex) in enumerate(openings):
        l, r = ac - hw, ac + hw
        rect(cur, l, y0, y1, 10 + k)
        rect(l, r, y0, sill, 20 + k)
        pts = [(ac + a, spr + y) for a, y in arch_pts(2 * hw, apex - spr, n)]
        mb.poly([P(a, y) for a, y in pts[:n + 1] + [(ac, y1), (l, y1)]], col, out)
        mb.poly([P(a, y) for a, y in pts[n:] + [(r, y1), (ac, y1)]], col, out)
        if depth > 0:
            outline = [(l, sill)] + pts + [(r, sill)]
            reveal(mb, P, out, outline, (ac, (sill + apex) / 2), depth, jamb or kmul(col, 0.7),
                   sill_col if sill_col is not None else kmul(col, 1.1), back)
        cur = r
    rect(cur, a1, y0, y1, 99)


def extrude_x(mb, pts, x0, x1, col, colf=None):
    """Многоугольник [(z, y)] выдавлен по X от x0 до x1."""
    a = [V(x0, y, z) for z, y in pts]
    b = [V(x1, y, z) for z, y in pts]
    mb.poly(a, col, V(-1, 0, 0))
    mb.poly(b, col, V(1, 0, 0))
    cz = sum(z for z, y in pts) / len(pts)
    cy = sum(y for z, y in pts) / len(pts)
    n = len(pts)
    for i in range(n):
        j = (i + 1) % n
        (z0, y0), (z1, y1) = pts[i], pts[j]
        mb.poly([a[i], a[j], b[j], b[i]], colf(i) if colf else col, V(0, (y0 + y1) / 2 - cy, (z0 + z1) / 2 - cz))


def clip_poly(subject, clip):
    """Sutherland–Hodgman: subject режется выпуклым clip (против часовой)."""
    def inside(p, a, b):
        return (b[0] - a[0]) * (p[1] - a[1]) - (b[1] - a[1]) * (p[0] - a[0]) >= -1e-9

    def inter(p, q, a, b):
        x1, y1 = p; x2, y2 = q; x3, y3 = a; x4, y4 = b
        den = (x1 - x2) * (y3 - y4) - (y1 - y2) * (x3 - x4)
        if abs(den) < 1e-12:
            return q
        t = ((x1 - x3) * (y3 - y4) - (y1 - y3) * (x3 - x4)) / den
        return (x1 + t * (x2 - x1), y1 + t * (y2 - y1))
    out = subject
    for i in range(len(clip)):
        a, b = clip[i], clip[(i + 1) % len(clip)]
        inp = out
        out = []
        if not inp:
            break
        s = inp[-1]
        for e in inp:
            if inside(e, a, b):
                if not inside(s, a, b):
                    out.append(inter(s, e, a, b))
                out.append(e)
            elif inside(s, a, b):
                out.append(inter(s, e, a, b))
            s = e
    return out


def ring(mb, c, axis_u, axis_v, normal, r, prof, col, n=16):
    """Кольцо (окошко-«око») радиуса r в плоскости (axis_u, axis_v)."""
    frs = []
    for i in range(n + 1):
        a = 2 * math.pi * i / n
        U = axis_u * math.cos(a) + axis_v * math.sin(a)
        frs.append((c + U * r, U, normal))
    sweep(mb, prof, frs, col, cap0=False, cap1=False)


# ======================================================================
#                                  ПОЛ
# ======================================================================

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



# ---------- трубки, рога, цепи, светящиеся линии ----------
def strip(mb, pts, nrm, w, col, lift=0.006):
    """Плоская линия (трещина, руна, жила) по поверхности: ломаная pts, нормаль поверхности nrm."""
    nrm = Vector(nrm).normalized()
    for i in range(len(pts) - 1):
        a, b = Vector(pts[i]) + nrm * lift, Vector(pts[i + 1]) + nrm * lift
        d = (b - a)
        if d.length < 1e-6:
            continue
        s = d.cross(nrm).normalized() * (w / 2)
        mb.poly([a - s, b - s, b + s, a + s], col, nrm)


def crack(rnd, a, b, n=4, j=0.06):
    """Ломаная с изломами от a до b."""
    a, b = Vector(a), Vector(b)
    pts = [a]
    d = b - a
    side = Vector((-d.y, d.x, 0)).normalized() if abs(d.z) < 0.9 * d.length else Vector((1, 0, 0))
    for i in range(1, n):
        pts.append(a.lerp(b, i / n) + side * rnd.uniform(-j, j))
    pts.append(b)
    return pts


def curve(p0, p1, p2, n=10):
    """Квадратичная кривая Безье: n+1 точка."""
    p0, p1, p2 = Vector(p0), Vector(p1), Vector(p2)
    return [p0 * (1 - t) ** 2 + p1 * 2 * t * (1 - t) + p2 * t * t for t in [i / n for i in range(n + 1)]]


def tube(mb, pts, r0, r1, c0, c1=None, segs=6, bands=False, cap0=True, cap1=True, closed=False):
    """Трубка по ломаной pts: радиус от r0 к r1, цвет от c0 к c1 (рог, бивень, прут, рукоять)."""
    c1 = c1 or c0
    pts = [Vector(p) for p in pts]
    n = len(pts) - 1
    rings = []
    prevU = None
    for i in range(n + 1):
        if closed:
            T = (pts[(i + 1) % (n + 1)] - pts[(i - 1) % (n + 1)]).normalized()
        else:
            T = (pts[min(i + 1, n)] - pts[max(i - 1, 0)]).normalized()
        if prevU is None:
            ref = V(0, 0, 1) if abs(T.z) < 0.9 else V(1, 0, 0)
            U = T.cross(ref).normalized()
        else:
            U = (prevU - T * prevU.dot(T)).normalized()
        prevU = U
        W = T.cross(U).normalized()
        r = r0 + (r1 - r0) * (i / max(n, 1)) ** 0.9
        rings.append([pts[i] + U * (r * math.cos(2 * math.pi * k / segs)) + W * (r * math.sin(2 * math.pi * k / segs)) for k in range(segs)])
    rng = range(n + 1) if closed else range(n)
    for k in rng:
        k1 = (k + 1) % (n + 1)
        c = cmix(c0, c1, (k / max(n, 1)) ** 1.4)
        if bands and k % 2 == 1:
            c = kmul(c, 1.15)
        for j in range(segs):
            j1 = (j + 1) % segs
            mid = (rings[k][j] + rings[k][j1]) / 2
            mb.poly([rings[k][j], rings[k][j1], rings[k1][j1], rings[k1][j]], c, mid - pts[k])
    if not closed:
        if cap0:
            mb.poly(rings[0], c0, -(pts[1] - pts[0]))
        if cap1:
            mb.poly(rings[-1], c1, pts[-1] - pts[-2])


def circle_pts(c, U, W, R, n):
    c = Vector(c); U = Vector(U); W = Vector(W)
    return [c + U * (R * math.cos(2 * math.pi * k / n)) + W * (R * math.sin(2 * math.pi * k / n)) for k in range(n)]


def torus(mb, c, U, W, R, r, col, n=12, segs=5):
    """Кольцо (тор) в плоскости U-W с центром c."""
    tube(mb, circle_pts(c, U, W, R, n), r, r, col, col, segs=segs, closed=True)


def chain(mb, a, b, n, col, r=0.035, t=0.008):
    """Цепь из n звеньев от a до b (звенья чередуются плоскостями)."""
    a, b = Vector(a), Vector(b)
    d = (b - a)
    T = d.normalized()
    U = T.cross(V(0, 0, 1) if abs(T.z) < 0.9 else V(1, 0, 0)).normalized()
    W = T.cross(U).normalized()
    step = d.length / n
    for i in range(n):
        c = a + T * (step * (i + 0.5))
        side = U if i % 2 == 0 else W
        pts = []
        for k in range(8):
            ang = 2 * math.pi * k / 8
            pts.append(c + T * (math.cos(ang) * step * 0.62) + side * (math.sin(ang) * r))
        tube(mb, pts, t, t, col, col, segs=4, closed=True)
