# Текстура деталей материалов для шейдера окружения (HallKit.lit): 512×512 RGBA, бесшовная.
#   R — камень: крупное зерно, сколы, тонкие трещины по Вороному
#   G — дерево: волокна вдоль X, кольца, сучки
#   B — металл: кованые вмятины и царапины
#   A — волокно: ткань (переплетение) и мех/кожа (штрихи)
# Значение канала — «высота» 0..1 (середина ≈ 0.5): из неё шейдер делает и рельеф (бамп), и пятна цвета.
# python tools/gen_detail.py assets/tex/detail.png
import sys, math
import numpy as np
from PIL import Image, ImageDraw

N = 512
rng = np.random.default_rng(7)


def norm(a):
    a = a - a.min()
    return a / max(1e-9, a.max())


def fbm(beta=2.0, lo=2.0, hi=200.0, aniso=(1.0, 1.0), seed=0):
    """Бесшовный шум со спектром 1/f^beta (через FFT — сам по себе периодичен)."""
    r = np.random.default_rng(seed)
    w = r.standard_normal((N, N))
    F = np.fft.fft2(w)
    fy = np.fft.fftfreq(N)[:, None] * N * aniso[1]
    fx = np.fft.fftfreq(N)[None, :] * N * aniso[0]
    f = np.sqrt(fx * fx + fy * fy)
    f[0, 0] = 1.0
    amp = f ** (-beta / 2.0)
    amp *= (f >= lo) & (f <= hi)
    out = np.real(np.fft.ifft2(F * amp))
    return norm(out)


def voronoi(n_pts, seed=0):
    """Бесшовный Вороной: F1, F2 (в пикселях)."""
    r = np.random.default_rng(seed)
    pts = r.uniform(0, N, (n_pts, 2))
    yy, xx = np.mgrid[0:N, 0:N].astype(np.float32)
    F1 = np.full((N, N), 1e9, np.float32)
    F2 = np.full((N, N), 1e9, np.float32)
    for px, py in pts:
        dx = np.abs(xx - px); dx = np.minimum(dx, N - dx)
        dy = np.abs(yy - py); dy = np.minimum(dy, N - dy)
        d = np.sqrt(dx * dx + dy * dy)
        F2 = np.where(d < F1, F1, np.minimum(F2, d))
        F1 = np.minimum(F1, d)
    return F1, F2


def wrap_lines(draw_fn):
    """Рисует штрихи на холсте 3N×3N и сворачивает в N×N — бесшовно."""
    im = Image.new("L", (N * 3, N * 3), 0)
    d = ImageDraw.Draw(im)
    draw_fn(d)
    a = np.asarray(im, np.float32) / 255.0
    out = np.zeros((N, N), np.float32)
    for i in range(3):
        for j in range(3):
            out = np.maximum(out, a[i * N:(i + 1) * N, j * N:(j + 1) * N])
    return out


# ---------- R: камень ----------
grain = fbm(2.2, 2, 40, seed=1)
fine = fbm(1.6, 12, 64, seed=2)
F1, F2 = voronoi(26, seed=3)
crack = 1.0 - np.clip((F2 - F1) / 3.0, 0, 1)            # тонкие линии на границах ячеек
crack *= fbm(1.5, 2, 20, seed=4) > 0.45                  # трещины не везде
chips = np.clip((fbm(2.2, 4, 60, seed=5) - 0.72) * 6, 0, 1)   # сколы-выбоины
stone = 0.55 + (grain - 0.5) * 0.6 + (fine - 0.5) * 0.12 - crack * 0.5 - chips * 0.3
stone = np.clip(stone, 0, 1)

# ---------- G: дерево ----------
warp = fbm(2.0, 1, 12, seed=11) * 40.0
yy, xx = np.mgrid[0:N, 0:N].astype(np.float32)
rings = 0.5 + 0.5 * np.sin((yy + warp) * (2 * math.pi * 14 / N))
fib = fbm(1.5, 4, 90, aniso=(10.0, 1.0), seed=12)       # волокна вдоль X
knots = np.zeros((N, N), np.float32)
for kx, ky in rng.uniform(0, N, (5, 2)):
    dx = np.abs(xx - kx); dx = np.minimum(dx, N - dx)
    dy = np.abs(yy - ky); dy = np.minimum(dy, N - dy)
    knots = np.maximum(knots, np.clip(1 - np.sqrt((dx / 22) ** 2 + (dy / 9) ** 2), 0, 1))
gaps = (np.abs(((yy + warp * 0.3) % (N / 4)) - 1.0) < 1.6).astype(np.float32)   # стыки досок
wood = 0.5 + (rings - 0.5) * 0.25 + (fib - 0.5) * 0.6 - knots * 0.35 - gaps * 0.5
wood = np.clip(wood, 0, 1)

# ---------- B: металл ----------
M1, M2 = voronoi(60, seed=21)
dents = norm(np.sqrt(M1))                                # чешуя кованых вмятин
def scratches(d):
    r = np.random.default_rng(22)
    for _ in range(140):
        x, y = r.uniform(N, 2 * N, 2)
        a = r.uniform(0, math.pi); L = r.uniform(10, 70)
        d.line([(x, y), (x + math.cos(a) * L, y + math.sin(a) * L)], fill=int(r.uniform(90, 255)), width=1)
scr = wrap_lines(scratches)
metal = 0.5 + (dents - 0.5) * 0.5 + (fbm(1.8, 6, 60, seed=23) - 0.5) * 0.2 - scr * 0.3
metal = np.clip(metal, 0, 1)

# ---------- A: волокно (ткань + мех) ----------
weave = 0.5 + 0.25 * np.sin(xx * (2 * math.pi * 24 / N)) * np.sign(np.sin(yy * (2 * math.pi * 12 / N))) \
            + 0.25 * np.sin(yy * (2 * math.pi * 24 / N)) * np.sign(np.sin(xx * (2 * math.pi * 12 / N)))
strands = fbm(1.3, 6, 100, aniso=(1.0, 10.0), seed=31)  # штрихи вдоль Y (мех, мазки)
fibre = np.clip(0.5 + (weave - 0.5) * 0.35 + (strands - 0.5) * 0.7 + (fbm(2, 2, 16, seed=32) - 0.5) * 0.3, 0, 1)

img = np.stack([stone, wood, metal, fibre], -1)
img = (np.clip(img, 0, 1) * 255 + 0.5).astype(np.uint8)
out = sys.argv[1] if len(sys.argv) > 1 else "detail.png"
Image.fromarray(img, "RGBA").save(out)
for i, n in enumerate("RGBA"):
    print(n, "mean %.2f" % (img[..., i].mean() / 255), "std %.2f" % (img[..., i].std() / 255))
print("written", out)
