"""Oyunların arka plan ve doku görsellerini üretir (assets/ klasörüne).

Hepsi koddan çizilir; dışarıdan hiçbir görsel kullanılmaz. Yeniden üretmek için:
    python3 araclar/dokular.py
Masa ölçüleri billiards.gd / hockey.gd / penalty.gd içindeki sabitlerle aynıdır.
"""
import math
import os

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

W, H = 720, 1280
OUT = os.path.join(os.path.dirname(__file__), "..", "assets")
os.makedirs(OUT, exist_ok=True)
rng = np.random.default_rng(7)


def noise(w, h, scale, amp):
    """Yumuşak değer gürültüsü (0 merkezli)."""
    small = rng.standard_normal((max(2, h // scale), max(2, w // scale)))
    img = Image.fromarray(((small - small.min()) / (np.ptp(small) + 1e-9) * 255).astype(np.uint8))
    img = img.resize((w, h), Image.BICUBIC)
    return (np.asarray(img, dtype=np.float32) / 255.0 - 0.5) * 2 * amp


def save(arr, name):
    Image.fromarray(np.clip(arr, 0, 255).astype(np.uint8)).save(os.path.join(OUT, name), optimize=True)


def vignette(w, h, strength):
    y, x = np.mgrid[0:h, 0:w].astype(np.float32)
    d = np.sqrt(((x - w / 2) / (w / 2)) ** 2 + ((y - h / 2) / (h / 2)) ** 2)
    return 1.0 - strength * np.clip(d - 0.35, 0, 1.2)


# ------------------------------------------------------------------ bilardo masası
def bilardo():
    X0, X1, Y0, Y1, RAIL = 135, 585, 190, 1090, 30
    MIDY = (Y0 + Y1) / 2
    img = np.zeros((H, W, 3), np.float32)
    img[:] = (14, 26, 20)

    # ahşap kenar: damarlı koyu ceviz
    ox0, oy0, ox1, oy1 = X0 - RAIL - 8, Y0 - RAIL - 8, X1 + RAIL + 8, Y1 + RAIL + 8
    y, x = np.mgrid[0:H, 0:W].astype(np.float32)
    grain = np.sin((x * 0.05 + noise(W, H, 80, 2.0)) * 3.0 + y * 0.004) * 0.5 + 0.5
    grain2 = np.sin((y * 0.05 + noise(W, H, 80, 2.0)) * 3.0 + x * 0.004) * 0.5 + 0.5
    vertical = (x < X0 - 4) | (x > X1 + 4)
    g = np.where(vertical, grain2, grain)
    wood = np.stack([92 + 38 * g, 52 + 22 * g, 24 + 10 * g], -1)
    m = (x >= ox0) & (x < ox1) & (y >= oy0) & (y < oy1)
    img[m] = wood[m]
    # kenarın iç tarafında parlak kenar ve gölge
    edge = (x >= ox0) & (x < ox1) & (y >= oy0) & (y < oy1)
    img[edge & ((x < ox0 + 3) | (x > ox1 - 4) | (y < oy0 + 3) | (y > oy1 - 4))] *= 0.55

    # bant (yeşil lastik) ve çuha
    cush = (x >= X0 - 9) & (x < X1 + 9) & (y >= Y0 - 9) & (y < Y1 + 9)
    img[cush] = (16, 92, 50)
    felt = (x >= X0) & (x < X1) & (y >= Y0) & (y < Y1)
    fn = noise(W, H, 3, 7.0) + noise(W, H, 60, 10.0)
    light = vignette(W, H, 0.55)
    base = np.stack([30 + fn, 128 + fn * 1.6, 72 + fn], -1) * light[..., None]
    img[felt] = base[felt]
    # çuhanın bant dibindeki gölgesi
    d_edge = np.minimum.reduce([x - X0, X1 - x, y - Y0, Y1 - y])
    sh = np.clip(1 - d_edge / 14.0, 0, 1) * 0.35
    img[felt] *= (1 - sh[felt])[..., None]

    pil = Image.fromarray(np.clip(img, 0, 255).astype(np.uint8))
    d = ImageDraw.Draw(pil)
    # sedef elmaslar
    for i in (1, 2, 3):
        xx = X0 + (X1 - X0) * i / 4
        for yy in (Y0 - RAIL / 2 - 4, Y1 + RAIL / 2 + 4):
            d.polygon([(xx, yy - 5), (xx + 4, yy), (xx, yy + 5), (xx - 4, yy)], fill=(236, 226, 196))
    for i in range(1, 8):
        if i == 4:
            continue
        yy = Y0 + (Y1 - Y0) * i / 8
        for xx in (X0 - RAIL / 2 - 4, X1 + RAIL / 2 + 4):
            d.polygon([(xx - 5, yy), (xx, yy - 4), (xx + 5, yy), (xx, yy + 4)], fill=(236, 226, 196))
    # ceplerin metal ağızları ve derinliği
    pockets = [(X0 - 6, Y0 - 6), (X1 + 6, Y0 - 6), (X0 - 12, MIDY), (X1 + 12, MIDY), (X0 - 6, Y1 + 6), (X1 + 6, Y1 + 6)]
    for px, py in pockets:
        d.ellipse([px - 31, py - 31, px + 31, py + 31], fill=(150, 130, 70))
        d.ellipse([px - 28, py - 28, px + 28, py + 28], fill=(60, 48, 24))
        for r, c in ((25, 18), (21, 10), (15, 4)):
            d.ellipse([px - r, py - r, px + r, py + r], fill=(c, c, c))
    # baş çizgisi işareti ve ayak noktası
    d.ellipse([360 - 3, Y0 + 225 - 3, 360 + 3, Y0 + 225 + 3], fill=(220, 235, 225))
    pil = pil.filter(ImageFilter.SMOOTH_MORE) if False else pil
    pil.save(os.path.join(OUT, "bilardo_masa.png"), optimize=True)


# ------------------------------------------------------------------ top gölgelendirme
def top_golge():
    """Topların üstüne çizilen küre ışığı: kenarı karartır, sol üstte parlama."""
    S = 128
    y, x = np.mgrid[0:S, 0:S].astype(np.float32)
    cx = cy = (S - 1) / 2
    r = np.sqrt((x - cx) ** 2 + (y - cy) ** 2) / (S / 2)
    inside = r <= 1.0
    # ışık yönü sol üst
    nx = (x - cx) / (S / 2)
    ny = (y - cy) / (S / 2)
    nz = np.sqrt(np.clip(1 - nx ** 2 - ny ** 2, 0, 1))
    lx, ly, lz = -0.45, -0.55, 0.7
    ln = math.sqrt(lx * lx + ly * ly + lz * lz)
    diff = np.clip((nx * lx + ny * ly + nz * lz) / ln, 0, 1)
    dark = (1 - (0.35 + 0.65 * diff)) * 255  # siyah katman alfası
    spec = np.clip((diff - 0.93) / 0.07, 0, 1) ** 2
    rgba = np.zeros((S, S, 4), np.float32)
    # koyuluk ve parlamayı tek katmanda: renk beyaz/siyah karışımı
    a_dark = dark * 0.85
    a_spec = spec * 230
    alpha = np.maximum(a_dark, a_spec)
    col = np.where(a_spec > a_dark, 255, 0)
    rgba[..., 0] = col
    rgba[..., 1] = col
    rgba[..., 2] = col
    rgba[..., 3] = np.where(inside, alpha, 0)
    # kenar yumuşatma
    edge = np.clip((1.0 - r) * S / 2, 0, 1)
    rgba[..., 3] *= edge
    save(rgba, "top_golge.png")


# ------------------------------------------------------------------ hokey masası
def hokey():
    L, RT, TOP, BOT = 36, 684, 60, 1220
    MID = (TOP + BOT) / 2
    GOAL_W = 230
    y, x = np.mgrid[0:H, 0:W].astype(np.float32)
    img = np.zeros((H, W, 3), np.float32)
    # arka: koyu lacivert, hafif ışık
    img[:] = (10, 16, 32)
    glow = np.exp(-(((x - 360) / 500) ** 2 + ((y - 640) / 800) ** 2))
    img += (glow * 25)[..., None] * np.array([0.4, 0.7, 1.0])
    # metal kenar
    rail = (x >= L - 18) & (x < RT + 18) & (y >= TOP - 18) & (y < BOT + 18)
    sheen = 0.5 + 0.5 * np.sin(y * 0.01 + x * 0.004)
    img[rail] = (np.stack([40 + 50 * sheen, 70 + 60 * sheen, 110 + 70 * sheen], -1))[rail]
    # yüzey: parlak beyaz-mavi, ortaya doğru ışık
    surf = (x >= L) & (x < RT) & (y >= TOP) & (y < BOT)
    light = vignette(W, H, 0.25)
    n = noise(W, H, 50, 4.0)
    s = np.stack([228 + n, 238 + n, 250 + n * 0.5], -1) * light[..., None]
    # yansıma şeridi
    s += (np.exp(-((x - y * 0.35 - 150) / 90) ** 2) * 18)[..., None]
    img[surf] = s[surf]
    pil = Image.fromarray(np.clip(img, 0, 255).astype(np.uint8))
    d = ImageDraw.Draw(pil)
    # hava delikleri
    for yy in range(TOP + 22, BOT - 10, 30):
        for xx in range(L + 22 + ((yy // 30) % 2) * 15, RT - 10, 30):
            d.ellipse([xx - 1.4, yy - 1.4, xx + 1.4, yy + 1.4], fill=(178, 196, 214))
    blue = (58, 123, 213)
    red = (224, 49, 49)
    d.line([(L, MID), (RT, MID)], fill=red, width=6)
    d.ellipse([360 - 110, MID - 110, 360 + 110, MID + 110], outline=blue, width=5)
    d.ellipse([360 - 10, MID - 10, 360 + 10, MID + 10], fill=blue)
    for gy, a0, a1 in ((TOP, 0, 180), (BOT, 180, 360)):
        rr = GOAL_W / 2 + 40
        d.arc([360 - rr, gy - rr, 360 + rr, gy + rr], a0, a1, fill=blue, width=5)
    for ly in (TOP + 290, BOT - 290):
        d.line([(L, ly), (RT, ly)], fill=blue, width=3)
    # kale ağızları
    d.rectangle([360 - GOAL_W / 2, TOP - 18, 360 + GOAL_W / 2, TOP], fill=(6, 10, 20))
    d.rectangle([360 - GOAL_W / 2, BOT, 360 + GOAL_W / 2, BOT + 18], fill=(6, 10, 20))
    pil.save(os.path.join(OUT, "hokey_masa.png"), optimize=True)


# ------------------------------------------------------------------ penaltı sahası
def penalti():
    GROUND = 560
    y, x = np.mgrid[0:H, 0:W].astype(np.float32)
    img = np.zeros((H, W, 3), np.float32)
    # gece göğü ve tribün
    sky = np.stack([18 + y * 0.02, 24 + y * 0.03, 44 + y * 0.05], -1)
    img[:] = sky
    pil = Image.fromarray(np.clip(img, 0, 255).astype(np.uint8))
    d = ImageDraw.Draw(pil)
    # tribün basamakları ve seyirciler
    for row in range(9):
        yy = 120 + row * 18
        d.rectangle([0, yy, W, yy + 18], fill=(30 + row * 3, 36 + row * 3, 52 + row * 3))
        for k in range(40):
            xx = (k * 19 + row * 7) % (W + 20) - 10
            hue = rng.random()
            c = tuple(int(v) for v in np.array([0.9, 0.5, 0.3]) * 0 + np.array(
                [[230, 60, 60], [60, 120, 230], [240, 200, 60], [240, 240, 240], [60, 180, 90]][int(hue * 5)]) * (0.55 + 0.03 * row))
            d.ellipse([xx - 6, yy + 1, xx + 6, yy + 13], fill=c)
            d.ellipse([xx - 3, yy - 5, xx + 3, yy + 2], fill=(200, 160, 120))
    # reklam panosu
    d.rectangle([0, 282, W, 300], fill=(20, 60, 130))
    for k in range(0, W, 120):
        d.rectangle([k + 10, 286, k + 100, 296], fill=(240, 240, 240))
    # projektör ışığı
    arr = np.asarray(pil, dtype=np.float32)
    for lx in (60, 660):
        arr += (np.exp(-(((x - lx) / 120) ** 2 + ((y - 40) / 90) ** 2)) * 140)[..., None]
    # çim: biçilmiş şeritler perspektifte
    grass = (y >= 300)
    persp = (y - 260) / (H - 260)
    stripe = (np.floor((y - 300) / (40 + persp * 140)) % 2)
    n = noise(W, H, 4, 6.0) + noise(W, H, 80, 8.0)
    g = np.stack([40 + n + stripe * 10, 128 + n * 1.5 + stripe * 18, 58 + n + stripe * 8], -1)
    g *= (0.75 + 0.35 * persp)[..., None]
    arr[grass] = g[grass]
    pil = Image.fromarray(np.clip(arr, 0, 255).astype(np.uint8))
    d = ImageDraw.Draw(pil)
    white = (238, 242, 238)
    d.line([(0, GROUND), (W, GROUND)], fill=white, width=4)
    # ceza sahası (perspektif)
    d.line([(60, GROUND), (-30, 930)], fill=white, width=5)
    d.line([(660, GROUND), (750, 930)], fill=white, width=5)
    d.line([(-30, 930), (750, 930)], fill=white, width=5)
    d.line([(230, GROUND), (205, 650)], fill=white, width=4)
    d.line([(490, GROUND), (515, 650)], fill=white, width=4)
    d.line([(205, 650), (515, 650)], fill=white, width=4)
    d.ellipse([360 - 7, 1040 - 5, 360 + 7, 1040 + 5], fill=white)
    # yay
    d.arc([200, 860, 520, 1010], 20, 160, fill=white, width=5)
    pil.save(os.path.join(OUT, "penalti_saha.png"), optimize=True)


# ------------------------------------------------------------------ menü arka planı
def menu():
    y, x = np.mgrid[0:H, 0:W].astype(np.float32)
    base = np.stack([12 + y * 0.008, 20 + y * 0.012, 30 + y * 0.02], -1)
    for cx, cy, col in ((120, 200, (40, 160, 90)), (620, 640, (40, 90, 200)), (180, 1150, (200, 60, 60))):
        base += (np.exp(-(((x - cx) / 260) ** 2 + ((y - cy) / 260) ** 2)) * 0.55)[..., None] * np.array(col)
    base += noise(W, H, 3, 3.0)[..., None]
    save(base, "menu_arka.png")


if __name__ == "__main__":
    bilardo()
    top_golge()
    hokey()
    penalti()
    menu()
    print("dokular üretildi:", sorted(os.listdir(OUT)))
