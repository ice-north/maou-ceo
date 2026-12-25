#!/usr/bin/env python3
# 3D（斜め）のダンジョンの絵を作る道具。床・壁のもようと、立体の置き物（小さな積み木＝ボクセルを斜めから写したドット絵）。
#   python3 godot/tools/iso_art.py   → godot/art/iso_*.png を書き直す（pngquant があれば軽くする）
# 色や形を直したいときは、下の「もよう」「置き物」を直して流す。人の描いた絵にさしかえるなら、同じ名前・同じ大きさで置けばよい。
import math, os, random, shutil, subprocess
import numpy as np
from PIL import Image

ART = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "art")
made = []

def save(img, name):
    path = os.path.join(ART, "iso_%s.png" % name)
    img.save(path)
    made.append(path)

def hexc(s):
    return np.array([int(s[i:i + 2], 16) for i in (1, 3, 5)], float)

def ramp(cols, t):
    """t（0〜1の配列）を、色の段（暗い→明るい）にする。段にするとドット絵らしくなる"""
    c = np.array([hexc(x) for x in cols])
    return c[np.clip((t * len(cols)).astype(int), 0, len(cols) - 1)]

def noise(w, h, step, seed):
    """つなぎ目のない、なめらかなむら"""
    r = np.random.RandomState(seed)
    gx, gy = max(1, w // step), max(1, h // step)
    g = r.rand(gy, gx)
    y, x = np.mgrid[0:h, 0:w]
    fx, fy = x / step, y / step
    x0, y0 = fx.astype(int), fy.astype(int)
    u, v = fx - x0, fy - y0
    u, v = u * u * (3 - 2 * u), v * v * (3 - 2 * v)
    at = lambda yy, xx: g[yy % gy, xx % gx]
    return (at(y0, x0) * (1 - u) + at(y0, x0 + 1) * u) * (1 - v) + (at(y0 + 1, x0) * (1 - u) + at(y0 + 1, x0 + 1) * u) * v

def stones(w, h, pts, sx=1.0, sy=1.0):
    """つなぎ目のない石ならべ。返す：石の番号・ふちまでの近さ・石のまん中からのずれ"""
    y, x = np.mgrid[0:h, 0:w]
    best = np.full((h, w), 1e9); second = best.copy()
    who = np.zeros((h, w), int); dx0 = np.zeros((h, w)); dy0 = dx0.copy()
    for i, (px, py) in enumerate(pts):
        dx = (x - px + w / 2) % w - w / 2
        dy = (y - py + h / 2) % h - h / 2
        d = np.hypot(dx * sx, dy * sy)
        near = d < best
        second = np.where(near, best, np.minimum(second, d))
        who = np.where(near, i, who); dx0 = np.where(near, dx, dx0); dy0 = np.where(near, dy, dy0)
        best = np.minimum(best, d)
    return who, second - best, dx0, dy0

def scatter(w, h, cell, seed, jit=0.8):
    r = random.Random(seed)
    return [((i + .5 + (r.random() - .5) * jit) * cell, (j + .5 + (r.random() - .5) * jit) * cell) for j in range(h // cell) for i in range(w // cell)]

def bricks(w, h, rows, wide, seed, gap=1):
    """つなぎ目のない れんが。返す：番号・ふちまでの近さ・石の中の上下と左右（0〜1）"""
    r = random.Random(seed)
    who = np.zeros((h, w), int); edge = np.zeros((h, w)); v = edge.copy(); u = edge.copy()
    rh = h // rows; n = 0
    for j in range(rows):
        cuts = []; x = r.randrange(wide)
        start = x
        while x < start + w - wide * .6:
            cuts.append(x); x += int(wide * r.uniform(.75, 1.35))
        for k, a in enumerate(cuts):
            b = cuts[k + 1] if k + 1 < len(cuts) else start + w
            for xx in range(a, b):
                X = xx % w
                for yy in range(rh):
                    who[j * rh + yy, X] = n
                    edge[j * rh + yy, X] = min(xx - a, b - 1 - xx, yy, rh - 1 - yy)
                    v[j * rh + yy, X] = yy / rh; u[j * rh + yy, X] = (xx - a) / (b - a)
            n += 1
    return who, edge, u, v

def rnd(n, seed):
    return np.random.RandomState(seed).rand(n)

def out(a, name):
    save(Image.fromarray(np.clip(a, 0, 255).astype("uint8"), "RGB"), name)

# ===== もよう =====
EARTH = ["#3a2a20", "#4a3628", "#5c4431", "#6e533b", "#806246", "#937354"]
ROCK = ["#241a18", "#382923", "#4e3a2e", "#654d3b", "#7d624a", "#977a5c", "#b19470"]
STONE = ["#2c2d28", "#42443b", "#58594c", "#6f6f5e", "#878671", "#a09d85", "#b9b49a"]
MOSS = ["#2f3d22", "#41552a", "#567034", "#6f8b41"]
VIOLET = ["#17122a", "#241c3e", "#332953", "#443769", "#584881", "#6f5d9a", "#8a78b4"]
GOLD = ["#6a4a1c", "#a4762c", "#d8a843", "#f6d77c"]

def paint(base, mask, cols, t):
    base[mask] = ramp(cols, t)[mask]

def floors():
    n = 256
    # 洞くつ：ふみかためた土に、平たい石がうまっている
    g = noise(n, n, 32, 1) * .6 + noise(n, n, 8, 2) * .4
    a = ramp(EARTH[1:], .15 + g * .6)
    who, e, dx, dy = stones(n, n, scatter(n, n, 32, 5), 1, 1)
    k = rnd(who.max() + 1, 9)[who]
    size = 7 + k * 9
    d = np.hypot(dx, dy) + (noise(n, n, 8, 3) - .5) * 6
    st = (k > .42) & (d < size) & (e > 3)
    paint(a, (k > .42) & (np.hypot(dx - 1, dy - 2) + (noise(n, n, 8, 3) - .5) * 6 < size + 1), EARTH, np.full((n, n), .05))
    paint(a, st, EARTH, .62 + k * .2 - (dx + dy) * .013 + (noise(n, n, 4, 4) - .5) * .12)
    peb = np.random.RandomState(4).rand(n, n)
    a[peb > .994] = hexc("#a08260"); a[np.roll(peb > .994, 1, 0)] = hexc("#33251c")
    out(a, "floor_cave")
    # 廃墟：ふぞろいな敷き石と、すきまのコケ
    who, e, dx, dy = stones(n, n, scatter(n, n, 32, 21, .75), 1, 1)
    k = rnd(who.max() + 1, 3)[who]
    t = .36 + k * .16 - (dx + dy) * .004 + (noise(n, n, 8, 5) - .5) * .14
    a = ramp(STONE, t)
    lite = (e < 5) & (dx + dy < 0); a[lite] = ramp(STONE, t + .14)[lite]
    shade = (e < 5) & (dx + dy > 6); a[shade] = ramp(STONE, t - .14)[shade]
    gap = e < 2.4
    paint(a, gap, STONE, np.full((n, n), .16))
    m = noise(n, n, 32, 6) * .7 + noise(n, n, 8, 7) * .3
    paint(a, (m > .56) & (e < 5), MOSS, (m - .5) * 2 + noise(n, n, 4, 8) * .4)
    out(a, "floor_ruin")
    # 塔：みがいた石の大きな板。角に金のかざり
    y, x = np.mgrid[0:n, 0:n]
    c = 64
    i, j = x // c, y // c
    u, v = x % c, y % c
    k = np.random.RandomState(8).rand(4, 4)[j, i]
    t = .38 + k * .12 + ((u + v) % 128 < 9) * .05 - (u + v) * .0007 + (noise(n, n, 16, 9) - .5) * .12
    a = ramp(VIOLET, t)
    ed = np.minimum(np.minimum(u, v), np.minimum(c - 1 - u, c - 1 - v))
    a[ed == 1] = ramp(VIOLET, t + .16)[ed == 1]; a[(ed == 1) & ((u > c - 3) | (v > c - 3))] = ramp(VIOLET, t - .14)[(ed == 1) & ((u > c - 3) | (v > c - 3))]
    a[ed == 0] = hexc("#120d20")
    ring = (ed == 7); a[ring] = ramp(VIOLET, t + .1)[ring]
    corner = np.minimum(u, c - 1 - u) + np.minimum(v, c - 1 - v)
    a[corner < 10] = hexc("#a4762c"); a[corner < 8] = hexc("#d8a843"); a[corner < 5] = hexc("#6a4a1c")
    out(a, "floor_tower")

def walls():
    w, h = 128, 64
    y, x = np.mgrid[0:h, 0:w]
    # 洞くつ：ごつごつした岩のかべ。横に長い岩を重ねる
    who, e, dx, dy = stones(w, h, scatter(w, h, 16, 33, .9), .62, 1)
    k = rnd(who.max() + 1, 4)[who]
    t = .5 + k * .2 - dy * .045 - dx * .012 + (noise(w, h, 8, 34) - .5) * .2
    a = ramp(ROCK, t); a[e < 1.6] = hexc("#1d1413")
    out(a, "face_cave")
    who, e, dx, dy = stones(128, 128, scatter(128, 128, 32, 35, .9))
    k = rnd(who.max() + 1, 6)[who]
    t = .26 + k * .14 - (dx + dy) * .006 + (noise(128, 128, 16, 36) - .5) * .3
    a = ramp(ROCK, t); a[e < 1.5] = hexc("#1d1413")
    out(a, "top_cave")
    # 廃墟：切り石。ところどころ欠けて、上からコケがたれる
    who, e, u, v = bricks(w, h, 4, 28, 41)
    k = rnd(who.max() + 1, 7)[who]
    t = .42 + k * .28 - v * .12 + (noise(w, h, 8, 42) - .5) * .28
    a = ramp(STONE, t)
    a[(e == 1) & (v < .2)] = ramp(STONE, t + .16)[(e == 1) & (v < .2)]
    a[(e == 1) & (v > .7)] = ramp(STONE, t - .16)[(e == 1) & (v > .7)]
    a[e < 1] = hexc("#1f201c")
    drip = 4 + noise(w, 8, 8, 43)[0] * 24
    mo = y < np.where(noise(w, 8, 16, 44)[0] > .45, drip, 2)
    paint(a, mo, MOSS, .25 + noise(w, h, 4, 45) * .7 - y / h * .5)
    out(a, "face_ruin")
    who, e, u, v = bricks(128, 128, 4, 38, 46)
    k = rnd(who.max() + 1, 8)[who]
    t = .3 + k * .14 + (noise(128, 128, 16, 47) - .5) * .25
    a = ramp(STONE, t); a[e < 1] = hexc("#1f201c")
    m = noise(128, 128, 32, 48) * .7 + noise(128, 128, 8, 49) * .3
    paint(a, m > .6, MOSS, (m - .55) * 1.6 + noise(128, 128, 4, 50) * .3)
    out(a, "top_ruin")
    # 塔：ととのった れんが。上に金の帯、足もとに黒い台
    who, e, u, v = bricks(w, h, 8, 20, 51)
    k = rnd(who.max() + 1, 9)[who]
    t = .36 + k * .22 - v * .1
    a = ramp(VIOLET, t)
    a[(e == 1) & (v < .3)] = ramp(VIOLET, t + .14)[(e == 1) & (v < .3)]
    a[e < 1] = hexc("#0f0b1c")
    for yy, c in [(0, "#584881"), (1, "#443769"), (2, "#6a4a1c"), (3, "#d8a843"), (4, "#a4762c"), (5, "#0f0b1c")]:
        a[yy] = hexc(c)
    for cx in range(8, w, 16):  # 帯の かざりびょう
        a[2:5, cx:cx + 2] = hexc("#f6d77c")
    a[56] = hexc("#584881"); a[57:] = hexc("#1b1530"); a[63] = hexc("#0f0b1c")
    out(a, "face_tower")
    yy, xx = np.mgrid[0:128, 0:128]
    ed = np.minimum(np.minimum(xx % 32, yy % 32), np.minimum(31 - xx % 32, 31 - yy % 32))
    k = np.random.RandomState(11).rand(4, 4)[yy // 32, xx // 32]
    t = .2 + k * .12 + (noise(128, 128, 16, 52) - .5) * .12
    a = ramp(VIOLET, t); a[ed == 1] = ramp(VIOLET, t + .12)[ed == 1]; a[ed == 0] = hexc("#0f0b1c")
    out(a, "top_tower")

# ===== 置き物（ボクセル）。1マス＝16×16、高さは自由。x は右下、y は左下、z は上 =====
class Vox:
    def __init__(self, seed=1):
        self.v = {}
        self.r = random.Random(seed)
    def put(self, x, y, z, c, vary=.06):
        k = 1 + (self.r.random() - .5) * 2 * vary
        self.v[(int(x), int(y), int(z))] = tuple(hexc(c) * k)
    def box(self, x0, y0, z0, w, d, h, c, vary=.06):
        for x in range(x0, x0 + w):
            for y in range(y0, y0 + d):
                for z in range(z0, z0 + h):
                    self.put(x, y, z, c, vary)
    def disc(self, cx, cy, z, r0, r1, c, h=1, vary=.1):
        for x in range(16):
            for y in range(16):
                d = math.hypot(x + .5 - cx, y + .5 - cy)
                if r0 <= d < r1:
                    for k in range(h):
                        self.put(x, y, z + k, c, vary)
    def ball(self, cx, cy, cz, r, c, fz=1.0, vary=.06):
        R = int(r + 2)
        for x in range(int(cx) - R, int(cx) + R + 1):
            for y in range(int(cy) - R, int(cy) + R + 1):
                for z in range(int(cz) - R, int(cz) + R + 1):
                    if math.sqrt((x + .5 - cx) ** 2 + (y + .5 - cy) ** 2 + ((z + .5 - cz) / fz) ** 2) < r:
                        self.put(x, y, z, c, vary)
    def draw(self, name, outline=True):
        """画像は幅64（1マス）。いちばん下の菱形の まん中＝（32, 高さ−16）"""
        top = max(k[2] for k in self.v) + 1
        H = 32 + top * 2 + 4
        px = np.zeros((H, 64, 4))
        base = H - 32
        for (x, y, z) in sorted(self.v, key=lambda k: (k[0] + k[1], k[2])):
            c = np.array(self.v[(x, y, z)])
            sx = 32 + (x - y) * 2
            sy = base + (x + y) - z * 2
            up = (x, y, z + 1) not in self.v
            # 上の面・左の面・右の面。となりに高い物があれば すこし暗く
            ao = .82 if (x - 1, y, z + 1) in self.v or (x, y - 1, z + 1) in self.v else 1.0
            foot = .8 + .2 * min(1, z / 5)
            for (ox, oy, k) in [(-2, 1, .78), (-1, 1, .78), (0, 1, .52), (1, 1, .52), (-2, 2, .78), (-1, 2, .78), (0, 2, .52), (1, 2, .52), (-2, 0, 0), (-1, 0, 0), (0, 0, 0), (1, 0, 0), (-1, -1, 0), (0, -1, 0)]:
                if not (0 <= sx + ox < 64 and 0 <= sy + oy < H):
                    continue
                f = 1.16 * ao if k == 0 else k * foot
                if k == 0 and not up:
                    f = .78 if ox < 0 else .52
                px[sy + oy, sx + ox] = (*np.clip(c * f, 0, 255), 255)
        if outline:
            solid = px[..., 3] > 0
            near = np.zeros_like(solid)
            for d, ax in [(1, 0), (-1, 0), (1, 1), (-1, 1)]:
                s = np.roll(solid, d, ax)
                near |= s
            px[near & ~solid] = (22, 14, 20, 255)
        save(Image.fromarray(px.astype("uint8"), "RGBA"), name)

WOOD, WOOD_D, IRON, IRON_L = "#8a5a30", "#5e3a20", "#4a4a58", "#8b8fa3"
ROCKS = ["#7d7468", "#8d8474", "#6b6358", "#9a917f"]

def ring(v, cx, cy, r, h, seed=3, cols=ROCKS):
    """石を まるくならべる"""
    q = random.Random(seed)
    n = int(r * 2.6)
    for i in range(n):
        a = i / n * math.tau
        v.ball(cx + math.cos(a) * r, cy + math.sin(a) * r, h * .5, 1.5 + q.random() * .7, q.choice(cols), .9 + q.random() * .4)

def props():
    # たいまつ：石の台と、火の入ったかご（火は別の絵を、動かして重ねる）
    v = Vox(1)
    v.box(5, 5, 0, 6, 6, 2, "#7a7266"); v.box(6, 6, 2, 4, 4, 1, "#8d8474")
    v.box(7, 7, 3, 2, 2, 11, WOOD_D)
    for z, r in [(13, 1.8), (14, 2.6), (15, 3.2), (16, 3.4)]:
        v.disc(8, 8, z, 0, r, IRON)
    v.disc(8, 8, 17, 2.4, 3.6, IRON_L); v.disc(8, 8, 17, 0, 2.4, "#e06a1e", 1, .25)
    v.draw("torch")
    # 宝箱（しまっている・あいている）。正面は左下（y が大きい方）
    for op in (0, 1):
        v = Vox(2)
        v.box(3, 4, 0, 11, 8, 5, WOOD)
        for x in (3, 13): v.box(x, 4, 0, 1, 8, 5, WOOD_D)
        for x in (5, 11): v.box(x, 11, 0, 1, 1, 5, "#c9962f")
        v.box(3, 11, 4, 11, 1, 1, "#c9962f"); v.box(3, 4, 4, 1, 8, 1, "#c9962f"); v.box(13, 4, 4, 1, 8, 1, "#c9962f")
        if op:
            v.box(4, 5, 4, 9, 6, 1, "#2a1a12")
            for (x, y) in [(5, 6), (8, 8), (10, 6), (11, 9)]: v.put(x, y, 4, "#f2c84b")
            for z in range(5, 12): v.box(3, 3, z, 11, 1, 1, WOOD if z < 11 else "#c9962f")
            for x in (5, 11): v.box(x, 3, 5, 1, 1, 7, "#c9962f")
        else:
            for z, (a, b) in enumerate([(4, 12), (4, 12), (5, 11), (6, 10)]):
                v.box(3, a, 5 + z, 11, b - a, 1, "#9c6838")
                for x in (5, 11): v.box(x, a, 5 + z, 1, b - a, 1, "#e0b04a")
            v.box(7, 12, 3, 3, 1, 4, "#f2c84b"); v.put(8, 12, 4, "#3a2412")
        v.draw("chest_open" if op else "chest")
    # 回復の泉：石の水ばんと、まん中のふき出し口
    for paid in (0, 1):
        v = Vox(3)
        v.disc(8, 8, 0, 0, 6.4, "#3f8fb8", 2)
        v.disc(8, 8, 2, 0, 5.6, "#62c4e8", 1, .16)
        ring(v, 8, 8, 6.3, 3)
        v.box(7, 7, 2, 2, 2, 6, "#9aa3a8"); v.disc(8, 8, 8, 0, 2.6, "#b4bec4"); v.box(7, 7, 9, 2, 2, 1, "#c8f4ff")
        if paid:
            v.box(14, 2, 0, 1, 1, 12, WOOD_D); v.disc(14, 2, 0, 0, 1.6, "#7d7468"); v.box(12, 3, 11, 4, 1, 6, "#e8b93c"); v.box(11, 3, 12, 1, 1, 4, "#e8b93c"); v.box(13, 4, 12, 1, 1, 4, "#8a5f14")
        v.draw("paidspring" if paid else "spring")
    # ベンチ
    v = Vox(4)
    for x in (2, 12): v.box(x, 5, 0, 2, 6, 4, WOOD_D)
    for y in (5, 7, 9): v.box(1, y, 4, 14, 2 if y < 9 else 1, 1, WOOD)
    for x in (2, 12): v.box(x, 4, 4, 2, 1, 7, WOOD_D)
    for z in (6, 9): v.box(1, 4, z, 14, 1, 2, "#a06c3c")
    v.draw("bench")
    # 売店：しまの屋根の屋台。台の上に回復薬と赤い薬
    v = Vox(20)
    for x in (2, 13):
        for y in (4, 13): v.box(x, y, 0, 1, 1, 17 + (13 - y) // 3, WOOD_D)
    v.box(2, 9, 0, 12, 4, 7, WOOD); v.box(1, 8, 7, 14, 6, 1, "#c88a4c")
    for x in (5, 8, 11): v.box(x, 13, 0, 1, 1, 7, WOOD_D)
    for x in range(1, 15):
        c = "#3f9c5c" if (x // 2) % 2 else "#f4ecd8"
        for y in range(3, 15): v.box(x, y, 21 - y // 3, 1, 1, 2, c)
        v.box(x, 15, 15, 1, 1, 2, c)
    for x in (3, 12): v.ball(x, 11, 9.5, 1.8, "#5cc46a", 1.2); v.put(x, 11, 12, "#8ae890")
    v.box(7, 10, 8, 2, 2, 3, "#e85a5a"); v.box(7, 10, 11, 1, 1, 1, "#f0e8d4")
    v.draw("stall")
    # かざり：台にすわる石の魔物（つばさとつの、赤い目）
    v = Vox(5)
    v.box(3, 3, 0, 10, 10, 2, "#5b5968"); v.box(4, 4, 2, 8, 8, 5, "#6e6b7d"); v.box(3, 3, 7, 10, 10, 1, "#827f92")
    v.box(5, 12, 4, 6, 1, 1, "#d8a843")
    v.ball(8, 8, 11.5, 3.5, "#8d8aa0", 1.2); v.ball(8, 9, 17, 2.8, "#9b98ae")
    for x in (6, 9): v.box(x, 11, 8, 1, 2, 3, "#9b98ae"); v.put(x, 11, 17, "#ff4a3a", 0)
    for x, s in ((5, -1), (10, 1)):
        v.box(x, 8, 19, 1, 1, 3, "#c9c4d6")
        for k in range(5): v.box(x + s * (k + 1) if 0 <= x + s * (k + 1) < 16 else x, 6, 11 + k, 1, 1, 7 - k, "#77748a")
    v.draw("decor")
    # 道しるべ
    v = Vox(6)
    ring(v, 8, 8, 2.2, 2, 7); v.box(7, 7, 0, 2, 2, 19, WOOD_D)
    v.box(3, 9, 12, 10, 1, 5, WOOD)
    for k in range(3): v.box(13 + k, 9, 12 + k, 1, 1, 5 - 2 * k, WOOD)
    v.box(4, 10, 14, 8, 1, 1, "#f0d79a"); v.box(10, 10, 13, 1, 1, 3, "#f0d79a")
    v.draw("sign")
    # 魔物の巣：骨と枝のねぐら。まん中が むらさきに光る
    v = Vox(7)
    v.disc(8, 8, 0, 0, 5.4, "#241430"); v.disc(8, 8, 0, 0, 3.2, "#6a2fa0", 1, .2); v.disc(8, 8, 0, 0, 1.6, "#b46cff", 1, .2)
    q = random.Random(9)
    for i in range(70):
        a = q.random() * math.tau; r = 5.6 + q.random() * 1.6
        x, y = 8 + math.cos(a) * r, 8 + math.sin(a) * r
        for k in range(3):
            xx, yy = x - math.sin(a) * k, y + math.cos(a) * k
            if 0 <= xx < 16 and 0 <= yy < 16: v.put(xx, yy, q.randrange(4), q.choice(["#6d4d2c", "#83603a", "#573b22", "#97744a"]))
    for (x, y) in [(3, 11), (12, 12), (13, 4)]:
        v.ball(x, y, 4, 1.8, "#e6dfc8"); v.put(x, y + 1, 4, "#2a1c20", 0); v.put(x + 1, y + 1, 4, "#2a1c20", 0)
    for (x, y) in [(6, 14), (14, 8)]: v.box(x, y, 0, 1, 1, 6, "#e6dfc8")
    v.draw("lair")
    # 見張り：どくろの旗と、立てかけたやり
    v = Vox(8)
    ring(v, 4, 4, 2.0, 2, 5); v.box(3, 3, 0, 2, 2, 30, WOOD_D); v.box(3, 3, 30, 2, 2, 2, "#d8a843")
    for k in range(9): v.box(5 + k, 4, 17 + (k // 3), 1, 1, 12 - (k // 3) * 2, "#a5283a")
    v.box(7, 5, 21, 4, 1, 4, "#f0e8d4"); v.box(8, 5, 20, 2, 1, 1, "#f0e8d4")
    for x in (7, 10): v.put(x, 5, 22, "#3a0f18", 0)
    v.box(12, 2, 0, 1, 1, 18, "#9c6838"); v.box(12, 2, 18, 1, 1, 4, "#c8d0de")
    v.draw("guard")
    # 伏兵の巣：がれきのかげで光る目
    v = Vox(9)
    q = random.Random(4)
    for i in range(16):
        a = q.random() * math.tau; r = q.random() * 5
        v.ball(8 + math.cos(a) * r, 8 + math.sin(a) * r, 1.5, 1.6 + q.random() * 1.2, q.choice(["#5d6a4a", "#6d7a55", "#6b6358", "#4c573d"]), 1.2)
    v.box(6, 12, 1, 5, 2, 3, "#171018")
    for x in (6, 9): v.box(x, 13, 2, 2, 1, 1, "#8dff6a", 0)
    v.draw("ambush")
    # ワナ・帰りのワナ：鉄の台から出たとげ
    for name, plate, spike, rim in [("trap", "#4d4038", "#c9ccd6", "#8a5a30"), ("backtrap", "#33456b", "#bcd4ff", "#5d7bb8")]:
        v = Vox(10)
        v.box(2, 2, 0, 12, 12, 1, rim); v.box(3, 3, 0, 10, 10, 1, plate)
        for x in (4, 7, 10):
            for y in (4, 7, 10):
                v.box(x, y, 1, 2, 2, 2, "#7d8090"); v.box(x, y, 3, 1, 1, 4, spike)
        v.draw(name)
    # 鍵：台の上の金の鍵
    v = Vox(11)
    v.box(5, 5, 0, 6, 6, 1, "#5b5968"); v.box(6, 6, 1, 4, 4, 6, "#6e6b7d"); v.box(5, 5, 7, 6, 6, 1, "#827f92"); v.box(6, 6, 8, 4, 4, 1, "#a5283a")
    for (x, z) in [(6, 17), (7, 18), (8, 18), (9, 17), (9, 16), (8, 15), (7, 15), (6, 16), (7, 14), (7, 13), (7, 12), (7, 11), (7, 10), (8, 10), (9, 10), (8, 12), (9, 12)]:
        v.put(x, 8, z, "#f6cf52")
    v.draw("key")
    # 鍵の扉（x の向きに通る道・y の向きに通る道）
    for ax in (0, 1):
        v = Vox(12)
        def bx(a, d, z, w, t, h, c):  # a：扉の横の向き、d：通る向き
            v.box(*((d, a, z, t, w, h) if ax == 0 else (a, d, z, w, t, h)), c)
        for a in (0, 14): bx(a, 6, 0, 2, 4, 25, "#7d7a70")
        bx(0, 6, 25, 16, 4, 3, "#8d8a7e")
        for k in range(2, 14): bx(k, 7, 0, 1, 2, 25, WOOD if k % 3 else WOOD_D)
        for z in (5, 18): bx(2, 7, z, 12, 2, 2, IRON)
        for z, w in ((11, 4), (12, 4), (13, 4), (14, 2)): bx(8 - w // 2, 9, z, w, 1, 1, "#f2c84b")
        bx(8, 9, 12, 1, 1, 1, "#3a2412")
        v.draw("door_x" if ax == 0 else "door_y")
    # おどかし像：両手をあげた石像。目は赤く光る
    v = Vox(21)
    v.box(4, 4, 0, 8, 8, 3, "#6c6880"); v.box(5, 5, 3, 6, 6, 8, "#9a94b0"); v.box(4, 5, 11, 8, 6, 7, "#aaa4c0")
    for x in (2, 12): v.box(x, 6, 8, 2, 3, 9, "#9a94b0"); v.box(x, 6, 17, 2, 3, 3, "#d8d4e8")
    for x in (4, 10): v.box(x, 7, 18, 2, 2, 4, "#c8c4dc")
    for x in (5, 9): v.box(x, 11, 14, 2, 1, 2, "#ff5040", 0)
    v.box(6, 11, 12, 4, 1, 1, "#2a1838", 0)
    v.draw("scare")
    # よびがね：木のわくにつるした金のかね
    v = Vox(22)
    for x in (1, 14): v.box(x, 7, 0, 1, 2, 24, WOOD_D)
    v.box(1, 7, 24, 14, 2, 2, WOOD)
    for z, r in [(9, 4.6), (10, 4.2), (11, 3.8), (12, 3.6), (13, 3.5), (14, 3.4), (15, 3.3), (16, 3.1), (17, 2.7), (18, 2.0)]:
        v.disc(8, 8, z, 0, r, "#f0c040" if z != 11 else "#c08a20")
    v.box(7, 7, 19, 2, 2, 5, IRON); v.box(7, 7, 6, 2, 2, 3, "#c86a30")
    v.draw("bell")
    # 帰りに消えるあかり：青い鉄のランプ台（火は別の絵を青くして重ねる）
    v = Vox(23)
    v.box(5, 5, 0, 6, 6, 2, "#4c5878"); v.box(6, 6, 2, 4, 4, 1, "#5d6b90")
    v.box(7, 7, 3, 2, 2, 11, "#3a4460")
    for z, r in [(13, 1.8), (14, 2.6), (15, 3.2), (16, 3.4)]: v.disc(8, 8, z, 0, r, "#465278")
    v.disc(8, 8, 17, 2.4, 3.6, "#8fa6d8"); v.disc(8, 8, 17, 0, 2.4, "#2a5ac8", 1, .25)
    v.draw("fadelight")
    # 一方通行の扉（x の向き・y の向きに通る道）：石のわくだけで、向こうが見える。上に緑のしるし
    for ax in (0, 1):
        v = Vox(24)
        def gx(a, d, z, w, t, h, c):
            v.box(*((d, a, z, t, w, h) if ax == 0 else (a, d, z, w, t, h)), c)
        for a in (0, 14): gx(a, 6, 0, 2, 4, 25, "#7d7a70")
        gx(0, 6, 25, 16, 4, 3, "#8d8a7e"); gx(6, 6, 28, 4, 4, 2, "#5ae890")
        gx(2, 7, 0, 1, 2, 23, WOOD); gx(13, 7, 0, 1, 2, 23, WOOD)
        for k in range(3, 13, 2): gx(k, 7, 20, 1, 1, 5, IRON)
        v.draw("gate_x" if ax == 0 else "gate_y")
    # ボスの玉座（ボスのうしろに立つ）
    v = Vox(13)
    v.box(2, 1, 0, 12, 7, 3, "#3c3350"); v.box(3, 2, 3, 10, 5, 4, "#5a2036"); v.box(3, 1, 3, 10, 2, 24, "#4c4165")
    v.box(5, 3, 8, 6, 1, 13, "#a5283a")
    for x in (2, 13): v.box(x, 1, 3, 1, 6, 8, "#6b5c8c"); v.box(x, 1, 20, 1, 2, 11, "#d8a843")
    v.box(6, 1, 27, 4, 2, 3, "#6b5c8c"); v.box(7, 3, 23, 2, 1, 2, "#ff5ad0", 0)
    v.draw("throne")
    # 壁の上の かざり（通れない所だけに置く。パーツと まちがえないように小さく）
    v = Vox(14)
    for (x, y, h) in [(7, 7, 13), (9, 9, 8), (5, 9, 6), (10, 6, 5)]:
        for z in range(h):
            w = max(1, int(3.4 * (1 - z / h)))
            v.box(x, y, z, w, w, 1, "#8a6d55" if z < h * .7 else "#a5876a")
    v.draw("deco_cave0")
    v = Vox(15)
    for (x, y, h, r) in [(8, 8, 7, 3.4), (4, 10, 4, 2.2), (11, 5, 5, 2.4)]:
        v.box(x, y, 0, 1, 1, h, "#d9d0c0"); v.disc(x + .5, y + .5, h, 0, r, "#3fa6a0", 1, .12); v.disc(x + .5, y + .5, h + 1, 0, r * .6, "#7ce8d2", 1, .1)
    v.draw("deco_cave1")
    v = Vox(16)
    v.box(5, 5, 0, 7, 7, 2, "#8a8772")
    for z in range(2, 17):
        for x in range(16):
            for y in range(16):
                if math.hypot(x + .5 - 8.5, y + .5 - 8.5) < 2.9 and z < 16 - (x * 3 + y) % 5: v.put(x, y, z, "#a09d85" if (x + y) % 3 else "#7e7b67")
    v.draw("deco_ruin0")
    v = Vox(17)
    q = random.Random(6)
    for i in range(26):
        v.ball(3 + q.random() * 10, 3 + q.random() * 10, 1 + q.random() * 3, 1.3 + q.random(), q.choice(["#4a6a2e", "#5c8038", "#3c5626", "#739a45"]))
    v.draw("deco_ruin1")
    v = Vox(18)
    v.box(6, 6, 0, 5, 5, 2, "#4c4165")
    for z in range(2, 17):
        w = [2, 3, 4, 4, 5, 5, 5, 4, 4, 3, 3, 2, 2, 1, 1][z - 2]
        v.box(8 - w // 2, 8 - w // 2, z, w, w, 1, "#6fd6ff" if z % 4 else "#c0f2ff")
    v.draw("deco_tower0")
    v = Vox(19)
    v.box(6, 6, 0, 4, 4, 1, "#a4762c"); v.box(7, 7, 1, 2, 2, 9, "#a4762c"); v.disc(8, 8, 10, 0, 3, "#d8a843")
    v.box(7, 7, 11, 2, 2, 5, "#f0e8d4"); v.box(7, 7, 16, 1, 1, 2, "#ffb43a", 0)
    v.draw("deco_tower1")

def flat():
    """床にはる絵（菱形にゆがめて使う、真上からの絵 64×64）"""
    # 落とし穴：ふちの欠けた、深いあな。奥の壁だけ見える
    n = 64
    y, x = np.mgrid[0:n, 0:n]
    j = (noise(n, n, 8, 60) - .5) * 9
    d = np.maximum(np.abs(x - 31.5), np.abs(y - 31.5)) + j
    a = np.zeros((n, n, 4))
    def layer(m, c): a[m] = (*hexc(c), 255)
    layer(d < 29, "#2a1c16"); layer(d < 27, "#8f7352"); layer(d < 25, "#5b4532")
    layer(d < 23, "#08050a")
    deep = (d < 23) & ((x < 31) | (y < 31))
    k = np.minimum(x, y) - 9 + j * .4
    for lim, c in [(15, "#130d10"), (10, "#241812"), (5, "#3a281c")]: layer(deep & (k < lim), c)
    save(Image.fromarray(a.astype("uint8"), "RGBA"), "pit")
    # ボスのじゅうたん
    e = np.minimum(np.minimum(x, y), np.minimum(63 - x, 63 - y))
    a = np.zeros((n, n, 4))
    layer(e >= 0, "#7a1a2c"); layer((x + y) % 8 < 2, "#8c2236"); layer(e < 7, "#d8a843"); layer(e < 5, "#5a1020"); layer(e < 1, "#2a0810")
    r = np.hypot(x - 31.5, y - 31.5)
    layer((r < 17) & (r > 14), "#d8a843"); layer((np.abs(x - 31.5) + np.abs(y - 31.5) < 13), "#d8a843"); layer((np.abs(x - 31.5) + np.abs(y - 31.5) < 9), "#5a1020")
    save(Image.fromarray(a.astype("uint8"), "RGBA"), "carpet")

def flame():
    """火：4コマを横にならべる（1コマ 24×32）"""
    sheet = Image.new("RGBA", (96, 32))
    for f in range(4):
        q = random.Random(70 + f)
        px = np.zeros((32, 24, 4))
        for yy in range(32):
            t = 1 - yy / 31.0
            sway = math.sin(t * 4 + f * math.tau / 4) * 3.2 * t
            w = 8.5 * (1 - t) ** .75 * min(1, .45 + (1 - t) * -1.2 + 1.2) * (1 if t > .12 else .55 + t * 3.7)
            for xx in range(24):
                d = abs(xx + .5 - 12 - sway) + (q.random() - .5) * 1.2
                if d < w: px[yy, xx] = (*hexc("#d8431a"), 235)
                if d < w * .72 and t < .8: px[yy, xx] = (*hexc("#ff8a24"), 255)
                if d < w * .45 and t < .58: px[yy, xx] = (*hexc("#ffc94a"), 255)
                if d < w * .22 and t < .38: px[yy, xx] = (*hexc("#fff4c0"), 255)
        sheet.paste(Image.fromarray(px.astype("uint8"), "RGBA"), (f * 24, 0))
    save(sheet, "flame")

if __name__ == "__main__":
    floors(); walls(); props(); flat(); flame()
    if shutil.which("pngquant"):
        subprocess.run(["pngquant", "--quality=75-95", "--speed", "1", "--strip", "--skip-if-larger", "--force", "--ext", ".png"] + made)
    print("作った絵 %d枚" % len(made))
