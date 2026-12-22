#!/usr/bin/env python3
"""冒険者5人・村人の男女・魔物9種の、動くドット絵のシートを作る（art/sheet_<id>.png）。

1コマ64×64、横7コマ＝歩く4・攻撃2（ふりかぶる・うつ）・いたい1、縦3段＝下（正面）・上（うしろ）・右。左は右の反転。
丸・手足・板に光（左上）を当て、色を5段にわけてドット絵にする。乱数は使わないので、何度作っても同じ絵になる。

  python3 tools/units/make_units.py [--out art] [--preview 見本.png] [id ...]
"""
import argparse, math, os
import numpy as np
from PIL import Image

N = 64
LIGHT = np.array([-0.50, -0.62, 0.60])
LIGHT = LIGHT / np.linalg.norm(LIGHT)
OUT = (24, 14, 32)
YY, XX = np.mgrid[0:N, 0:N]
XX = XX + 0.5
YY = YY + 0.5
COLS = ["walk0", "walk1", "walk2", "walk3", "atk0", "atk1", "hurt"]
DIRS = ["down", "up", "right"]


def rgb(h):
    h = h.lstrip("#")
    return np.array([int(h[i:i + 2], 16) for i in (0, 2, 4)], float)


def ramp(h, warm=True):
    """1色から5段（暗い影〜明るい光）。影は青むらさき、光はクリーム色に寄せる"""
    c = rgb(h)
    sh, hi = rgb("#1c1038"), rgb("#fff2cc" if warm else "#e8f6ff")
    mix = lambda a, b, k: a * (1 - k) + b * k
    return [mix(c * 0.50, sh, 0.34), mix(c * 0.76, sh, 0.16), c, mix(c * 1.10, hi, 0.20), mix(c * 1.12, hi, 0.50)]


class Cv:
    def __init__(self):
        self.rgb = np.zeros((N, N, 3))
        self.a = np.zeros((N, N), bool)
        self.soft = np.ones((N, N))
        self.part = np.zeros((N, N), int)
        self.k = 0

    def _put(self, m, tone, mat, line=True):
        if not m.any():
            return
        r = np.array(ramp(mat) if isinstance(mat, str) else mat)
        self.k += 1
        old = self.a.copy()
        self.rgb[m] = np.clip(r[np.clip(tone, 0, 4).astype(int)][m], 0, 255)
        self.a |= m
        self.part[m] = self.k
        if line:  # 前の部品にかぶさるふちは、その部品のいちばん暗い色で線を入れる
            edge = np.zeros((N, N), bool)
            for dy, dx in ((0, 1), (1, 0), (0, -1), (-1, 0)):
                s = np.roll(np.roll(m, dy, 0), dx, 1)
                edge |= m & ~s & np.roll(np.roll(old, dy, 0), dx, 1) if False else np.zeros((N, N), bool)
                n = np.roll(np.roll(~m & old, dy, 0), dx, 1)
                edge |= m & n
            self.rgb[edge] = np.clip(r[0] * 0.9, 0, 255)

    @staticmethod
    def tone(nx, ny, nz, bias=0.0):
        l = nx * LIGHT[0] + ny * LIGHT[1] + nz * LIGHT[2] + bias
        return np.digitize(l, [0.05, 0.36, 0.74, 0.93])

    def blob(self, mat, cx, cy, rx, ry, rot=0.0, bias=0.0, clip=None, line=True):
        c, s = math.cos(rot), math.sin(rot)
        dx, dy = XX - cx, YY - cy
        u, v = (dx * c + dy * s) / rx, (-dx * s + dy * c) / ry
        d = u * u + v * v
        m = d <= 1
        if clip is not None:
            m &= clip(XX, YY)
        nz = np.sqrt(np.clip(1 - d, 0, 1))
        nx, ny = u * c - v * s, u * s + v * c
        self._put(m, self.tone(nx, ny, nz, bias), mat, line)

    def limb(self, mat, x0, y0, x1, y1, r0, r1=None, bias=0.0, line=True):
        r1 = r0 if r1 is None else r1
        vx, vy = x1 - x0, y1 - y0
        L = max(1e-6, vx * vx + vy * vy)
        t = np.clip(((XX - x0) * vx + (YY - y0) * vy) / L, 0, 1)
        r = r0 + (r1 - r0) * t
        dx, dy = (XX - x0 - vx * t) / r, (YY - y0 - vy * t) / r
        d = dx * dx + dy * dy
        self._put(d <= 1, self.tone(dx, dy, np.sqrt(np.clip(1 - d, 0, 1)), bias), mat, line)

    def poly(self, mat, pts, bias=0.0, line=True, bulge=0.5):
        """板。左が明るく右が暗い、ゆるい丸みの光"""
        m = np.zeros((N, N), bool)
        j = len(pts) - 1
        for i in range(len(pts)):
            xi, yi = pts[i]
            xj, yj = pts[j]
            if yi != yj:
                m ^= ((yi > YY) != (yj > YY)) & (XX < (xj - xi) * (YY - yi) / (yj - yi) + xi)
            j = i
        xs, ys = [p[0] for p in pts], [p[1] for p in pts]
        nx = ((XX - min(xs)) / max(1, max(xs) - min(xs)) * 2 - 1) * bulge
        ny = ((YY - min(ys)) / max(1, max(ys) - min(ys)) * 2 - 1) * bulge
        self._put(m, self.tone(nx, ny, np.sqrt(np.clip(1 - nx * nx - ny * ny, 0, 1)), bias), mat, line)

    def px(self, c, x, y, w=1, h=1):
        x, y = int(round(x)), int(round(y))
        x0, y0, x1, y1 = max(0, x), max(0, y), min(N, x + w), min(N, y + h)
        if x1 > x0 and y1 > y0:
            self.rgb[y0:y1, x0:x1] = rgb(c)
            self.a[y0:y1, x0:x1] = True

    def done(self, alpha=1.0, glow=None):
        out = np.zeros((N, N, 4), np.uint8)
        out[..., :3] = np.clip(self.rgb, 0, 255)
        out[..., 3] = np.where(self.a, int(255 * alpha), 0)
        ring = np.zeros((N, N), bool)
        src = np.zeros((N, N, 3))
        for dy, dx in ((0, 1), (1, 0), (0, -1), (-1, 0)):
            s = np.roll(np.roll(self.a, dy, 0), dx, 1)
            if dy == 1: s[0] = False
            if dy == -1: s[-1] = False
            if dx == 1: s[:, 0] = False
            if dx == -1: s[:, -1] = False
            n = s & ~self.a & ~ring
            src[n] = np.roll(np.roll(self.rgb, dy, 0), dx, 1)[n]
            ring |= n
        base = np.array(OUT if glow is None else rgb(glow), float)
        out[ring, :3] = (base * 0.82 + src * 0.18)[ring]
        out[ring, 3] = 255 if glow is None else 190
        return Image.fromarray(out)


# ===== 人の形（冒険者・ゾンビ・ガイコツ） =====
SKIN = "#f2bd90"


def pose_of(col, d):
    """コマごとの、足・手・からだの動き。sw は歩みの前後（-1〜1）"""
    p = {"sw": 0.0, "bob": 0.0, "lean": 0.0, "hurt": False, "atk": -1}
    if col.startswith("walk"):
        k = int(col[4])
        p["sw"] = [0, 1, 0, -1][k]
        p["bob"] = [0, 1, 0, 1][k]
    elif col == "atk0":
        p.update(atk=0, lean=-2.5, sw=-0.5)
    elif col == "atk1":
        p.update(atk=1, lean=4.0, sw=1.0)
    else:
        p.update(hurt=True, lean=-3.5, sw=-0.7, bob=1)
    return p


def eyes(cv, d, hx, hy, hurt, c="#20122c", white=True, iris=None):
    if d == "up":
        return
    xs = [hx - 6, hx + 3] if d == "down" else [hx + 5]
    for k, x in enumerate(xs):
        if hurt:
            cv.px(c, x, hy + 2, 3, 1)
            cv.px(c, x + (1 if k == 0 and d == "down" else 0), hy + 1, 1, 1)
            cv.px(c, x + (1 if k == 0 and d == "down" else 0), hy + 3, 1, 1)
        else:
            cv.px(c, x, hy, 3, 5)
            if iris:
                cv.px(iris, x, hy + 3, 3, 1)
            if white:
                cv.px("#ffffff", x if d == "down" else x + 1, hy, 1, 2)


def human(col, d, s):
    """s：色と、かぶり物・持ち物を描く関数"""
    cv = Cv()
    p = pose_of(col, d)
    side = d == "right"
    lx = p["lean"] if side else 0.0
    by = p["bob"] + (1 if p["atk"] == 0 else 0)
    base = 24 if side and p["atk"] == 1 else 31  # うつコマは、のばした武器が切れないように後ろに立つ
    cx = base + lx * 0.5
    hx, hy = base + lx + (1 if side else 0), 23 + by
    sho = 40 + by
    legs, boots, tunic, sleeve = s["legs"], s["boots"], s["tunic"], s.get("sleeve", s["tunic"])
    skin = s.get("skin", SKIN)
    lw = s.get("limb", 3.4)
    c = {"cv": cv, "p": p, "d": d, "side": side, "hx": hx, "hy": hy, "cx": cx, "sho": sho, "by": by}

    # 武器の手の位置（右向き：前の手。正面：画面の左＝右手）
    if side:
        hand = {-1: (cx + 4 + p["sw"] * 3.5, 50 + by), 0: (cx - 9, 32 + by), 1: (cx + 12, 43 + by)}[p["atk"]]
        far = {-1: (cx + 3 - p["sw"] * 3.5, 50 + by), 0: (cx + 9, 44 + by), 1: (cx - 6, 47 + by)}[p["atk"]]
        shn, shf = (cx - 1, sho), (cx + 3, sho)
    else:
        m = 1 if d == "down" else -1
        hand = {-1: (cx - m * 11, 50 + by + p["sw"] * 1.5), 0: (cx - m * 13, 32 + by), 1: (cx - m * 5, 52 + by)}[p["atk"]]
        far = {-1: (cx + m * 11, 50 + by - p["sw"] * 1.5), 0: (cx + m * 11, 48 + by), 1: (cx + m * 12, 47 + by)}[p["atk"]]
        shn, shf = (cx - m * 7, sho), (cx + m * 7, sho)
    if p["hurt"]:
        hand, far = (hand[0] + (2 if side else -2), 43 + by), (far[0] + (4 if side else 2), 42 + by)
    if s.get("reach") and p["atk"] != 0 and not p["hurt"]:  # 前にのばした手（ゾンビ）
        w2 = p["sw"] * 1.2
        if side:
            hand, far = (cx + 14 + w2, 41 + by), (cx + 13 - w2, 43 + by)
        elif d == "down":
            hand, far = (cx - 8, 46 + by + w2), (cx + 8, 46 + by - w2)
    c.update(hand=hand, far=far)

    if s.get("back"):
        s["back"](c) if d != "up" else None
    if side and s.get("offhand"):
        s["offhand"](c)
    # 奥の腕
    if side:
        cv.limb(sleeve, *shf, *far, lw - 0.4, lw - 0.8, bias=-0.22)
        cv.blob(skin, far[0], far[1], 2.6, 2.6, bias=-0.15)
    # 足
    hip = 50 + by
    if side:
        a = p["sw"] * 5.5
        for q, b in ((-a, -0.2), (a, 0.0)):
            fy = 58 - max(0, -q * 0.35 if p["atk"] < 0 else 0)
            cv.limb(legs, cx, hip, cx + q, fy - 3, lw, lw - 0.4, bias=b)
            cv.blob(boots, cx + q + 1.5, fy, 4.6, 3.0, bias=b)
    else:
        for sgn in (-1, 1):
            up = max(0, p["sw"] * sgn) * 3
            cv.limb(legs, cx + sgn * 4, hip, cx + sgn * 4.4, 56 - up, lw, lw - 0.3)
            cv.blob(boots, cx + sgn * 4.8, 58.4 - up, 4.0, 2.8)
    # からだ
    w = s.get("w", 9.0) * (0.86 if side else 1)
    hem = s.get("hem", 53) + by
    cv.poly(tunic, [(cx - w + 2, 36 + by), (cx + w - 2, 36 + by), (cx + w + s.get("flare", 0.5), hem), (cx - w - s.get("flare", 0.5), hem)], bulge=0.72)
    if s.get("torso"):
        s["torso"](c)
    # 奥の手の持ち物（正面・うしろ）
    if not side:
        cv.limb(sleeve, *shf, *far, lw, lw - 0.5)
        cv.blob(skin, far[0], far[1] + 1, 2.8, 2.8)
        if s.get("offhand"):
            s["offhand"](c)
    # 頭
    if s.get("head"):
        s["head"](c)
    else:
        cv.blob(skin, hx, hy, 12, 11.2, bias=0.2)
        if d != "up":
            eyes(cv, d, hx, hy + 0, p["hurt"])
            bl = "#ee8f7c"
            if side:
                cv.px(bl, hx + 2, hy + 6, 3, 1)
            else:
                cv.px(bl, hx - 9, hy + 5, 3, 2); cv.px(bl, hx + 6, hy + 5, 3, 2)
                cv.px("#a8563f", hx - 1, hy + 7, 3 if not p["hurt"] else 2, 1)
    if s.get("hat"):
        s["hat"](c)
    # 前の腕と武器
    if s.get("weapon") and (d == "up"):
        pass
    cv.limb(sleeve, *shn, *hand, lw, lw - 0.5)
    if s.get("weapon"):
        s["weapon"](c)
    cv.blob(s.get("glove", skin), hand[0], hand[1], 3.0, 3.0)
    if s.get("back") and d == "up":
        s["back"](c)
    return cv.done(1.0)


def swing(c):
    """武器の向き（角度）。0＝右、-90°＝上"""
    a = c["p"]["atk"]
    if c["side"]:
        return {-1: -62, 0: -140, 1: 12}[a]
    return {-1: -112, 0: -100, 1: 62}[a] if c["d"] == "down" else {-1: -68, 0: -80, 1: -118}[a]


def ray(c, r, off=0):
    x, y = c["hand"]
    if c["p"]["atk"] == 1 and c["side"] and r > 18:  # 長いつえの先が、コマからはみ出ないように
        r -= 4
    a = math.radians(swing(c) + off)
    return x + math.cos(a) * r, y + math.sin(a) * r


# --- 旅人：つばの広いぼうし・青緑の服・背負い袋・つえ
def ex_hat(c):
    cv, hx, hy = c["cv"], c["hx"], c["hy"]
    if c["d"] == "up":
        cv.blob("#b87636", hx, hy - 1, 12.4, 11.6)
    elif c["side"]:
        cv.blob("#b87636", hx - 5, hy + 1, 7.4, 9.5, clip=lambda x, y: x < hx - 1)
    else:
        cv.blob("#b87636", hx - 10.4, hy + 1, 2.8, 6); cv.blob("#b87636", hx + 10.4, hy + 1, 2.8, 6)
        cv.poly("#b87636", [(hx - 10, hy - 6), (hx + 10, hy - 6), (hx + 6, hy - 1.5), (hx + 1, hy - 4), (hx - 5, hy - 1)], line=False)
    cv.blob("#7a4a26", hx, hy - 7, 18, 4.6)
    cv.blob("#8f5a30", hx, hy - 12, 10, 8, clip=lambda x, y: y < hy - 7)
    cv.limb("#c8a050", hx - 9, hy - 8.4, hx + 9, hy - 8.4, 1.3)
    cv.limb("#e85a48", hx + 7, hy - 11, hx + 11, hy - 18, 1.6, 0.8)


def ex_back(c):
    cv, cx, by = c["cv"], c["cx"], c["by"]
    if c["side"]:
        cv.blob("#a87840", cx - 9, 44 + by, 6.5, 8.5); cv.limb("#e8d8b0", cx - 12, 35.5 + by, cx - 6, 35.5 + by, 2.6)
    elif c["d"] == "up":
        cv.blob("#a87840", cx, 45 + by, 9.5, 8.5); cv.limb("#e8d8b0", cx - 8, 36 + by, cx + 8, 36 + by, 2.8)
        cv.poly("#8a5c2c", [(cx - 6, 44 + by), (cx + 6, 44 + by), (cx + 5, 50 + by), (cx - 5, 50 + by)])
    else:
        cv.limb("#e8d8b0", cx - 10, 36 + by, cx + 10, 36 + by, 2.8)


def ex_torso(c):
    cv, cx, by = c["cv"], c["cx"], c["by"]
    cv.poly("#6a4020", [(cx - 9, 46 + by), (cx + 9, 46 + by), (cx + 9, 48.6 + by), (cx - 9, 48.6 + by)])
    if c["d"] == "down":
        cv.px("#f0d070", cx - 1, 46 + by, 3, 3)
        cv.poly("#e05a3c", [(cx - 6, 34 + by), (cx + 6, 34 + by), (cx + 1, 41 + by), (cx - 1, 41 + by)])


def ex_weapon(c):
    a, b = ray(c, -8), ray(c, 19)
    c["cv"].limb("#9a6a38", *a, *b, 1.5, 1.7)
    c["cv"].blob("#c89048", *b, 2.6, 2.6)


# --- 戦士：とさかの兜・赤い服に鉄の胸当て・剣と丸い盾
def wa_hat(c):
    cv, hx, hy = c["cv"], c["hx"], c["hy"]
    st = "#aab4c8"
    if c["d"] == "up":
        cv.blob(st, hx, hy - 1, 12.8, 12.2)
        cv.limb("#7c869c", hx - 11, hy + 7, hx + 11, hy + 7, 2)
    elif c["side"]:
        cv.blob(st, hx - 0.5, hy - 1, 12.8, 12.4, clip=lambda x, y: (y < hy - 3) | (x < hx + 1))
        cv.limb("#7c869c", hx - 1, hy - 3, hx + 12, hy - 3, 1.5)
    else:
        cv.blob(st, hx, hy - 1, 13, 12.4, clip=lambda x, y: (y < hy - 3) | (abs(x - hx) > 8.8))
        cv.limb("#7c869c", hx - 12, hy - 3, hx + 12, hy - 3, 1.5)
        cv.limb(st, hx, hy - 3, hx, hy + 3, 1.3)
    if c["side"]:
        cv.poly("#d83a3a", [(hx + 7, hy - 12), (hx + 2, hy - 20), (hx - 8, hy - 20), (hx - 15, hy - 10), (hx - 14, hy - 2), (hx - 10, hy - 9), (hx - 3, hy - 13)])
    else:
        cv.poly("#d83a3a", [(hx - 2.6, hy - 10), (hx - 3.4, hy - 18), (hx, hy - 21), (hx + 3.4, hy - 18), (hx + 2.6, hy - (10 if c["d"] == "down" else -5))])


def wa_torso(c):
    cv, cx, by = c["cv"], c["cx"], c["by"]
    w = 8 if c["side"] else 9
    cv.poly("#9aa6bc", [(cx - w, 36 + by), (cx + w, 36 + by), (cx + w - 1, 46 + by), (cx - w + 1, 46 + by)], bulge=0.9)
    cv.poly("#6a4020", [(cx - w, 46 + by), (cx + w, 46 + by), (cx + w, 48.6 + by), (cx - w, 48.6 + by)])
    if not c["side"]:
        cv.blob("#c4ccda", cx - 9, 38 + by, 4, 3.6); cv.blob("#c4ccda", cx + 9, 38 + by, 4, 3.6)
        cv.px("#f0c850", cx - 1, 46 + by, 3, 3)


def wa_weapon(c):
    cv = c["cv"]
    b = ray(c, 24)
    cv.limb(["#6a7890", "#9aa8c0", "#d0dae8", "#eef4fc", "#ffffff"] and [rgb(x) for x in ("#5c6880", "#98a6be", "#d2dcea", "#f0f6fc", "#ffffff")], *ray(c, 5), *b, 2.5, 1.2)
    g0, g1 = ray(c, 4), ray(c, 4)
    a = math.radians(swing(c) + 90)
    cv.limb("#e0b040", g0[0] - math.cos(a) * 4.5, g0[1] - math.sin(a) * 4.5, g1[0] + math.cos(a) * 4.5, g1[1] + math.sin(a) * 4.5, 1.6)


def wa_shield(c):
    cv = c["cv"]
    x, y = c["far"]
    if c["side"]:
        cv.blob("#3a62c0", x + 2, y - 2, 4.6, 8.4); return
    cv.blob("#d8dfea", x, y - 1, 7.4, 8.6)
    if c["d"] == "down":
        cv.blob("#3a62c0", x, y - 1, 5.6, 6.8); cv.blob("#f0c850", x, y - 1, 2.2, 2.2)


# --- 魔法使い：とんがりぼうし・むらさきのローブ・水晶のつえ
def ma_hat(c):
    cv, hx, hy = c["cv"], c["hx"], c["hy"]
    hair = "#e4dcf4"
    if c["d"] == "up":
        cv.blob(hair, hx, hy, 12.4, 12); cv.poly(hair, [(hx - 11, hy), (hx + 11, hy), (hx + 8, hy + 17), (hx - 8, hy + 17)])
    elif c["side"]:
        cv.blob(hair, hx - 5, hy + 3, 7.6, 11, clip=lambda x, y: x < hx - 0.5)
    else:
        cv.blob(hair, hx - 10.6, hy + 4, 3.2, 9); cv.blob(hair, hx + 10.6, hy + 4, 3.2, 9)
        cv.poly(hair, [(hx - 10, hy - 6), (hx + 10, hy - 6), (hx + 7, hy - 1), (hx + 2, hy - 4), (hx - 3, hy - 1), (hx - 7, hy - 3)], line=False)
    t = 5
    if c["side"]:
        cv.poly("#5b3aa6", [(hx - 10.5, hy - 7), (hx - 7, hy - 14), (hx - 13, hy - 20), (hx - 4, hy - 20), (hx + 4, hy - 14), (hx + 10.5, hy - 7)], bulge=0.8)
    else:
        cv.poly("#5b3aa6", [(hx - 10.5, hy - 7), (hx - 4, hy - 16), (hx + t, hy - 22), (hx + t * 2.2, hy - 20), (hx + t * 1.2, hy - 17), (hx + 5, hy - 13), (hx + 10.5, hy - 7)], bulge=0.8)
    cv.blob("#4a2e90", hx, hy - 6.5, 17.5, 4.2)
    cv.limb("#f0c850", hx - 9.5, hy - 8.6, hx + 9.5, hy - 8.6, 1.3)
    if c["d"] == "down":
        cv.blob("#ffe080", hx - 3, hy - 12.5, 1.7, 1.7)


def ma_torso(c):
    cv, cx, by = c["cv"], c["cx"], c["by"]
    if c["d"] != "up":
        x = cx + (3 if c["side"] else 0)
        cv.poly("#e8d8f8", [(x - 2.4, 38 + by), (x + 2.4, 38 + by), (x + 4, 56 + by), (x - 4, 56 + by)], bias=-0.05)
        cv.blob("#50c8f0", x, 39 + by, 2.3, 2.3)
    cv.limb("#f0c850", cx - 9, 56 + by, cx + 9, 56 + by, 1.1)


def ma_weapon(c):
    cv = c["cv"]
    b = ray(c, 21)
    cv.limb("#8a5a34", *ray(c, -10), *b, 1.6)
    cv.blob("#d8a840", *ray(c, 20), 3.6, 3.6)
    hot = c["p"]["atk"] == 1
    cv.blob("#ff9a3c" if hot else "#58d0f4", *ray(c, 24), 5.4 if hot else 4.2, 5.4 if hot else 4.2, bias=0.15)


# --- 僧侶：白い法衣と青いふち・丸いぼうし・金の輪のつえ
def pr_hat(c):
    cv, hx, hy = c["cv"], c["hx"], c["hy"]
    hair = "#e6b45c"
    if c["d"] == "up":
        cv.blob(hair, hx, hy, 12.4, 12)
    elif c["side"]:
        cv.blob(hair, hx - 5, hy + 1.5, 7.5, 10, clip=lambda x, y: x < hx - 1)
    else:
        cv.blob(hair, hx - 10.4, hy + 2, 2.9, 7.4); cv.blob(hair, hx + 10.4, hy + 2, 2.9, 7.4)
        cv.poly(hair, [(hx - 10, hy - 7), (hx + 10, hy - 7), (hx + 8, hy - 2), (hx + 1, hy - 5), (hx - 7, hy - 1)], line=False)
    cv.blob("#f4f0e8", hx, hy - 9, 12, 9.5, clip=lambda x, y: y < hy - 5)
    cv.limb("#3f74cc", hx - 11.4, hy - 6, hx + 11.4, hy - 6, 1.9)
    if c["d"] != "up":
        x = hx + (6 if c["side"] else 0)
        cv.blob("#f0c850", x, hy - 11.5, 3, 3); cv.px("#fff6c8", x - 1, hy - 13, 2, 2)


def pr_torso(c):
    cv, cx, by = c["cv"], c["cx"], c["by"]
    if c["d"] != "up":
        x = cx + (3 if c["side"] else 0)
        cv.poly("#3f74cc", [(x - 2.6, 37 + by), (x + 2.6, 37 + by), (x + 3.4, 56 + by), (x - 3.4, 56 + by)])
        cv.poly("#f0d060", [(x, 43 + by), (x + 2.6, 46.5 + by), (x, 50 + by), (x - 2.6, 46.5 + by)], line=False)
    cv.limb("#3f74cc", cx - 9.6, 56 + by, cx + 9.6, 56 + by, 1.3)


def pr_weapon(c):
    cv = c["cv"]
    cv.limb("#e0b040", *ray(c, -10), *ray(c, 19), 1.4)
    x, y = ray(c, 23)
    cv.blob("#f4cc50", x, y, 5.6, 5.6)
    cv.blob("#fffbe0" if c["p"]["atk"] == 1 else "#7fd4f4", x, y, 3.0, 3.0, bias=0.2)


# --- シーフ：むらさきのずきん・オレンジの服・背中の宝ぶくろ・短剣
def th_head(c):
    cv, hx, hy, d = c["cv"], c["hx"], c["hy"], c["d"]
    pur = "#5a35a0"
    cv.blob(pur, hx - (1 if c["side"] else 0), hy - 1, 14, 13)
    if d == "down":
        cv.poly(pur, [(hx - 8, hy - 10), (hx + 2, hy - 19), (hx + 8, hy - 17), (hx + 9, hy - 9)], line=False)
        cv.blob("#2c1858", hx, hy + 1.5, 10.6, 9.4)
        cv.blob(SKIN, hx, hy + 2.5, 9.6, 8.2, bias=0.2)
        cv.poly("#5a3420", [(hx - 9, hy - 3), (hx, hy - 6), (hx + 9, hy - 3), (hx + 7, hy + 0.6), (hx + 2, hy - 1.6), (hx - 3, hy + 1), (hx - 7, hy - 0.6)], line=False)
    elif c["side"]:
        cv.poly(pur, [(hx - 13, hy - 6), (hx - 17, hy - 13), (hx - 4, hy - 13)], line=False)
        cv.blob("#2c1858", hx + 5, hy + 1.5, 8.2, 9.2)
        cv.blob(SKIN, hx + 5.6, hy + 2.5, 7.2, 8.2, bias=0.2)
        cv.poly("#5a3420", [(hx, hy - 4), (hx + 11, hy - 4.5), (hx + 11.5, hy - 1), (hx + 6, hy - 2), (hx + 1, hy + 2)], line=False)
    else:
        cv.poly(pur, [(hx - 6, hy - 11), (hx + 1, hy - 19), (hx + 8, hy - 9)], line=False)
    if d != "up":
        eyes(cv, d, hx, hy + 1, c["p"]["hurt"])
    cv.limb("#7a4cc8", hx - 8, hy + 12, hx + 8, hy + 12, 2.8)


def th_back(c):
    cv, cx, by = c["cv"], c["cx"], c["by"]
    x = {"right": cx - 11, "down": cx + 12, "up": cx - 4}[c["d"]]
    y = 48 if c["d"] != "up" else 46
    cv.blob("#c0803c", x, y + by, 7, 7.4); cv.limb("#8a5424", x - 2, y - 7.6 + by, x + 2, y - 7.6 + by, 1.8)
    cv.px("#ffe070", x - 1, y - 1 + by, 3, 3)


def th_torso(c):
    cv, cx, by = c["cv"], c["cx"], c["by"]
    cv.limb("#6a3c1c", cx - 7, 38 + by, cx + 7, 47 + by, 1.3)
    cv.poly("#5a3018", [(cx - 9, 47 + by), (cx + 9, 47 + by), (cx + 9, 49.6 + by), (cx - 9, 49.6 + by)])
    if c["d"] == "down":
        cv.px("#f0d070", cx - 1, 47 + by, 3, 3)


def th_weapon(c):
    st = [rgb(x) for x in ("#5c6880", "#98a6be", "#d2dcea", "#f0f6fc", "#ffffff")]
    c["cv"].limb(st, *ray(c, 4), *ray(c, 14), 2.0, 0.9)
    c["cv"].blob("#8a5a2c", *ray(c, 3), 2.2, 2.2)


# --- ゾンビ：前にのばした手・ぼろの服・はみ出た目
def zo_head(c):
    cv, hx, hy, d = c["cv"], c["hx"], c["hy"] + 1, c["d"]
    g = "#8fc070"
    cv.blob(g, hx, hy, 12, 11)
    hair = "#4a4038"
    if d == "up":
        cv.blob(hair, hx, hy - 2, 12.2, 10.6)
    else:
        cv.blob(hair, hx - (2 if c["side"] else 0), hy - 5, 12.2, 8, clip=lambda x, y: y < hy - 5 + 1.6 * np.sin(x * 1.3))
        if c["side"]:
            cv.blob("#f4f0d0", hx + 6, hy + 1, 3, 3); cv.px("#c02828", hx + 7, hy, 2, 2)
            cv.px("#3a2430", hx + 4, hy + 6, 6, 2); cv.px("#f0f0d8", hx + 6, hy + 6, 1, 1)
        else:
            cv.blob("#f4f0d0", hx - 5, hy, 3.4, 3.4); cv.blob("#f4f0d0", hx + 5, hy + 0.6, 2.6, 2.6)
            cv.px("#c02828", hx - 6, hy - 1, 2, 2); cv.px("#c02828", hx + 4, hy, 2, 2)
            cv.px("#3a2430", hx - 5, hy + 6, 10, 2); cv.px("#f0f0d8", hx - 3, hy + 6, 1, 1); cv.px("#f0f0d8", hx + 2, hy + 7, 1, 1)
            cv.px("#5a8a48", hx + 6, hy - 6, 1, 4); cv.px("#5a8a48", hx + 5, hy - 5, 3, 1)


def zo_torso(c):
    cv, cx, by = c["cv"], c["cx"], c["by"]
    cv.poly("#8fc070", [(cx + 1, 44 + by), (cx + 6, 43 + by), (cx + 5, 49 + by)])
    cv.px("#38405e", cx - 6, 41 + by, 4, 1); cv.px("#38405e", cx - 5, 39 + by, 1, 5)


# --- ガイコツ：骨のからだ・赤い布・さびた剣
def sk_head(c):
    cv, hx, hy, d = c["cv"], c["hx"], c["hy"], c["d"]
    b = "#ece4cc"
    cv.blob(b, hx, hy - 1, 12, 10.6)
    if d == "down":
        cv.poly(b, [(hx - 7, hy + 5), (hx + 7, hy + 5), (hx + 5.6, hy + 12.4), (hx - 5.6, hy + 12.4)], line=False)
        cv.blob("#2a1838", hx - 5, hy, 3.6, 4); cv.blob("#2a1838", hx + 5, hy, 3.6, 4)
        g = "#ff5a4a"
        cv.px(g, hx - 6, hy, 2, 2); cv.px(g, hx + 4, hy, 2, 2)
        cv.px("#4a3448", hx - 1, hy + 5, 2, 2)
        for i in range(-4, 5, 2):
            cv.px("#6a5a60", hx + i, hy + 9, 1, 3)
    elif c["side"]:
        cv.poly(b, [(hx, hy + 5), (hx + 11, hy + 4), (hx + 10, hy + 12), (hx + 2, hy + 12)], line=False)
        cv.blob("#2a1838", hx + 6, hy, 3.6, 4); cv.px("#ff5a4a", hx + 6, hy, 2, 2)
        cv.px("#4a3448", hx + 11, hy + 4, 1, 2)
        for i in (4, 6, 8):
            cv.px("#6a5a60", hx + i, hy + 9, 1, 3)


def sk_torso(c):
    cv, cx, by = c["cv"], c["cx"], c["by"]
    cv.poly([rgb("#1c1230")] * 5, [(cx - 6, 37 + by), (cx + 6, 37 + by), (cx + 5, 49 + by), (cx - 5, 49 + by)])
    for k, y in enumerate((38, 41.4, 44.8)):
        w = 7.4 - k
        cv.limb("#ece4cc", cx - w, y + by, cx + w, y + by, 1.25)
    cv.limb("#ece4cc", cx, 37 + by, cx, 50 + by, 1.4)
    cv.poly("#b03038", [(cx - 7, 48 + by), (cx + 7, 48 + by), (cx + 4, 55 + by), (cx + 1, 52 + by), (cx - 3, 56 + by)])


def sk_weapon(c):
    cv = c["cv"]
    cv.limb([rgb(x) for x in ("#4a3a3a", "#7a6458", "#a89a88", "#ccc2ae", "#ece6d4")], *ray(c, 4), *ray(c, 20), 2.4, 1.4)
    cv.blob("#7a4a28", *ray(c, 3), 2.6, 2.6)


# --- 村人（中を作る画面のシミュレーションで歩く、ふつうの人）：武器は持たない。男は短い茶色の髪とチョッキ、女はおだんごの髪とエプロン
def vm_hat(c):
    cv, hx, hy = c["cv"], c["hx"], c["hy"]
    hair = "#7a4c2c"
    if c["d"] == "up":
        cv.blob(hair, hx, hy - 2, 12.6, 11.4)
    elif c["side"]:
        cv.blob(hair, hx - 5, hy - 1, 7.6, 9, clip=lambda x, y: x < hx - 1)
        cv.blob(hair, hx, hy - 7, 12.2, 6.6)
    else:
        cv.blob(hair, hx - 10.6, hy - 1, 2.6, 5); cv.blob(hair, hx + 10.6, hy - 1, 2.6, 5)
        cv.blob(hair, hx, hy - 8, 12.2, 6.2)
        cv.poly(hair, [(hx - 10, hy - 6), (hx + 10, hy - 6), (hx + 7, hy - 1), (hx + 2, hy - 3.5), (hx - 4, hy - 1.5)], line=False)


def vm_torso(c):
    cv, cx, by = c["cv"], c["cx"], c["by"]
    if c["d"] == "down":
        cv.poly("#f0e6cc", [(cx - 2.6, 36 + by), (cx + 2.6, 36 + by), (cx + 1.8, 47 + by), (cx - 1.8, 47 + by)], line=False)
    cv.poly("#6a4020", [(cx - 9, 47 + by), (cx + 9, 47 + by), (cx + 9, 49.4 + by), (cx - 9, 49.4 + by)])


def vf_hat(c):
    cv, hx, hy = c["cv"], c["hx"], c["hy"]
    hair = "#c8783c"
    cv.blob(hair, hx - (6 if c["side"] else 0), hy - 14.5, 5.2, 4.8)
    if c["d"] == "up":
        cv.blob(hair, hx, hy - 1, 12.8, 12)
        cv.limb("#e8607c", hx - 4, hy - 11.5, hx + 4, hy - 11.5, 1.5)
    elif c["side"]:
        cv.blob(hair, hx - 5, hy + 1, 7.8, 10.5, clip=lambda x, y: x < hx - 1)
        cv.blob(hair, hx, hy - 7, 12.2, 6.4)
    else:
        cv.blob(hair, hx - 10.8, hy + 2, 2.9, 7.6); cv.blob(hair, hx + 10.8, hy + 2, 2.9, 7.6)
        cv.blob(hair, hx, hy - 8, 12.2, 6)
        cv.poly(hair, [(hx - 10, hy - 6), (hx + 10, hy - 6), (hx + 8, hy - 1), (hx, hy - 5), (hx - 8, hy - 1)], line=False)


def vf_torso(c):
    cv, cx, by = c["cv"], c["cx"], c["by"]
    if c["d"] != "up":
        x = cx + (3 if c["side"] else 0)
        cv.poly("#f4eee0", [(x - 4, 42 + by), (x + 4, 42 + by), (x + 5.6, 55 + by), (x - 5.6, 55 + by)])
    cv.limb("#f4eee0", cx - 8, 43 + by, cx + 8, 43 + by, 1.2)


HUMANS = {
    "villager_m": dict(tunic="#5c9450", sleeve="#f0e6cc", legs="#7a6248", boots="#5a3820", hat=vm_hat, torso=vm_torso),
    "villager_f": dict(tunic="#d8688c", sleeve="#f4dccc", legs="#c8a890", boots="#8a4a34", hat=vf_hat, torso=vf_torso, hem=57, flare=2.4),
    "adv_explorer": dict(tunic="#38a0a8", sleeve="#f0e6cc", legs="#a88a58", boots="#5a3820", hat=ex_hat, back=ex_back, torso=ex_torso, weapon=ex_weapon),
    "adv_warrior": dict(tunic="#c83c3c", sleeve="#c83c3c", legs="#5c4a44", boots="#8c96ac", glove="#aab4c8", hat=wa_hat, torso=wa_torso, weapon=wa_weapon, offhand=wa_shield, w=9.6),
    "adv_mage": dict(tunic="#6a44b8", sleeve="#6a44b8", legs="#3c2470", boots="#2e1c50", hat=ma_hat, torso=ma_torso, weapon=ma_weapon, hem=57.5, flare=2.6),
    "adv_priest": dict(tunic="#f0ece4", sleeve="#f0ece4", legs="#c8c0b4", boots="#7a5a3c", hat=pr_hat, torso=pr_torso, weapon=pr_weapon, hem=57.5, flare=2.2),
    "adv_thief": dict(tunic="#d8803c", sleeve="#e8e0d4", legs="#4a3078", boots="#6a3e20", glove="#6a3e20", head=th_head, back=th_back, torso=th_torso, weapon=th_weapon),
    "zombie": dict(skin="#8fc070", tunic="#5a6e9c", legs="#4c4668", boots="#78a85c", head=zo_head, w=8.6, flare=1.2, torso=zo_torso, reach=True),
    "skeleton": dict(skin="#ece4cc", tunic="#ece4cc", sleeve="#ece4cc", legs="#ece4cc", boots="#d8cdb0", limb=2.2, w=6.5, hem=50, head=sk_head, torso=sk_torso, weapon=sk_weapon),
}


# ===== 魔物（人の形でないもの） =====
def phase(col):
    k = {"walk0": 0, "walk1": 1, "walk2": 2, "walk3": 3}.get(col, 0)
    return k, {"atk0": 0, "atk1": 1}.get(col, -1), col == "hurt"


def dark_eyes(cv, xs, y, hurt, c="#14202a", w=3, h=5):
    for x in xs:
        if hurt:
            cv.px(c, x, y + 2, w, 1); cv.px(c, x + 1, y + 1, 1, 3)
        else:
            cv.px(c, x, y, w, h); cv.px("#ffffff", x, y, 1, 2)


def slime(col, d):
    cv = Cv(); k, atk, hurt = phase(col)
    sq = [0, 2.5, 0, -2.5][k]
    if atk == 0: sq = 5
    if atk == 1: sq = -3
    if hurt: sq = 6
    dx = {0: -3, 1: 6}.get(atk, 0) if d == "right" else 0
    rx, ry = 21 + sq * 0.8, 18 - sq
    cx, cy = 32 + dx, 59 - ry
    g = "#46c878"
    lift = 5 if atk == 1 else (2 if k == 3 else 0)
    cy -= lift
    cv.blob(g, cx, cy, rx, ry, clip=lambda x, y: y < cy + ry - 1.5)
    # 中の泡とつや
    lt, dk = rgb("#b8f8c8"), rgb("#2a9a68")
    for x, y, r in ((-14, 4, 2.4), (-9, 10, 1.6), (13, -7, 1.6)):
        cv.blob([dk, dk, lt, lt, lt], cx + x, cy + y, r, r, line=False)
    cv.blob([rgb("#e8fff0")] * 5, cx - rx * 0.42, cy - ry * 0.52, 5, 3, rot=-0.5, line=False)
    cv.px("#ffffff", cx - rx * 0.12, cy - ry * 0.66, 2, 2)
    if d != "up":
        xs = [cx - 9, cx + 5] if d == "down" else [cx + 1, cx + 11]
        dark_eyes(cv, xs, cy - 3, hurt, "#0a2a28", 4, 7)
        if not hurt: cv.px("#ffffff", xs[0], cy - 3, 2, 3); cv.px("#ffffff", xs[1], cy - 3, 2, 3)
        mx = cx - 2 if d == "down" else cx + 6
        if atk == 1: cv.px("#0a2a28", mx, cy + 5, 5, 5); cv.px("#ff8080", mx + 1, cy + 8, 3, 2)
        else: cv.px("#0a2a28", mx, cy + 5, 4, 1); cv.px("#0a2a28", mx + 1, cy + 6, 2, 1)
        cv.px("#ff9ab0", xs[0] - 3, cy + 5, 3, 2); cv.px("#ff9ab0", xs[1] + (4 if d == "down" else 3), cy + 5, 3 if d == "down" else 2, 2)
    return cv.done()


def rat(col, d):
    cv = Cv(); k, atk, hurt = phase(col)
    f, bl, pk = "#8d7f8a", "#c4b6b8", "#f0a0a0"
    st = [0, 1, 0, -1][k]
    if d == "right":
        dx = {0: -4, 1: 7}.get(atk, 0) - (4 if hurt else 0)
        up = 5 if atk == 0 else 0
        for i in range(9):
            t = i / 8
            cv.limb(pk, 14 + dx - t * 11, 50 - math.sin(t * 3.2 + st) * 6, 14 + dx - (t + 0.12) * 11, 50 - math.sin((t + 0.12) * 3.2 + st) * 6, 1.5 - t * 0.5, line=False)
        for x, s in ((18, 1), (36, -1)):
            cv.limb("#e09090", x + dx, 54, x + dx + st * s * 4, 59, 2, bias=-0.1)
        cv.blob(f, 26 + dx, 48 - up * 0.3, 15, 10.5, rot=-0.1 - up * 0.04)
        cv.blob(bl, 27 + dx, 53 - up * 0.3, 11, 5, line=False)
        hx, hy = 43 + dx, 44 - up
        cv.blob(f, hx - 4, hy - 9, 4.6, 5); cv.blob(pk, hx - 4, hy - 9, 2.6, 3, line=False)
        cv.blob(f, hx, hy, 9, 7.6)
        cv.limb(f, hx + 4, hy + 2, hx + 11, hy + 3.4, 4.2, 2.4, line=False)
        cv.blob(f, hx - 8, hy - 7, 4.6, 5); cv.blob(pk, hx - 8, hy - 7, 2.6, 3, line=False)
        cv.blob("#ff8a8a", hx + 13.4, hy + 2.6, 2, 1.8)
        dark_eyes(cv, [hx + 3], hy - 3, hurt, "#a01828" if atk == 1 else "#201020", 3, 4)
        cv.px("#ffffff", hx + 8, hy + 5, 2, 3)
        for x, s in ((21, -1), (40, 1)):
            cv.limb("#e8a0a0", x + dx, 54, x + dx + st * s * 4, 59, 2.1)
    else:
        by = {0: 2, 1: -2}.get(atk, 0)
        if d == "up":
            hy = 34
            cv.blob(f, 25, hy - 6, 5, 5.4); cv.blob(f, 39, hy - 6, 5, 5.4); cv.blob(f, 32, hy, 9, 8)
        cv.limb("#e8a0a0", 23, 54, 22, 59 - max(0, st) * 2, 2.2); cv.limb("#e8a0a0", 41, 54, 42, 59 + min(0, st) * 2, 2.2)
        cv.blob(f, 32, 47, 13, 12)
        if d == "down":
            cv.blob(bl, 32, 51, 8, 7.4, line=False)
            hy = 37 + by
            for s in (-1, 1):
                cv.blob(f, 32 + s * 9, hy - 8, 5.6, 6); cv.blob(pk, 32 + s * 9, hy - 7.6, 3.4, 3.8, line=False)
            cv.blob(f, 32, hy, 11, 9.4); cv.blob(bl, 32, hy + 5, 5.4, 4, line=False)
            dark_eyes(cv, [24.6, 36.6], hy - 3, hurt, "#201020", 3, 4)
            cv.blob("#ff8a8a", 32, hy + 3, 2, 1.7); cv.px("#ffffff", 31, hy + 7, 2, 3)
        else:
            for i in range(8):
                t = i / 7
                cv.limb(pk, 32 + math.sin(t * 5 + st) * 4, 52 + t * 7, 32 + math.sin(t * 5 + 0.6 + st) * 4, 53 + t * 7, 1.6 - t * 0.5, line=False)
    return cv.done()


def bat(col, d):
    cv = Cv(); k, atk, hurt = phase(col)
    flap = [-9, -1, 7, -1][k]
    if atk == 0: flap = -13
    if atk == 1: flap = 9
    if hurt: flap = 5
    cx, cy = 32 + ({0: -3, 1: 6}.get(atk, 0) if d == "right" else 0) - (3 if hurt else 0), 32 + [0, -2, 0, 2][k]
    pu, wing = "#7a4cc0", "#5a2e92"
    for s in ((-1, 1) if d != "right" else (1, -1)):
        far = d == "right" and s == 1
        w = 0.66 if d == "right" else 1
        tip = (cx + s * 28 * w, cy + flap)
        el = (cx + s * 15 * w, cy - 8 + flap * 0.6)
        cv.poly(wing, [(cx + s * 4, cy - 3), el, tip, (cx + s * 24 * w, cy + 8 + flap * 0.7), (cx + s * 18 * w, cy + 5 + flap * 0.4), (cx + s * 13 * w, cy + 11 + flap * 0.3), (cx + s * 8 * w, cy + 6)], bias=-0.2 if far else 0.0, bulge=0.7)
        cv.limb(pu, cx + s * 4, cy - 2, *el, 1.7, line=False); cv.limb(pu, *el, *tip, 1.6, 0.8, line=False)
        cv.limb(pu, *el, cx + s * 18 * w, cy + 5 + flap * 0.4, 0.8, line=False)
    cv.poly(pu, [(cx - 9, cy - 3), (cx - 10, cy - 16), (cx - 2, cy - 8)]); cv.poly(pu, [(cx + 9, cy - 3), (cx + 10, cy - 16), (cx + 2, cy - 8)])
    cv.blob(pu, cx, cy, 11, 10.4)
    if d != "up":
        cv.poly("#e890c0", [(cx - 8, cy - 7), (cx - 8.6, cy - 12), (cx - 5, cy - 8)], line=False); cv.poly("#e890c0", [(cx + 8, cy - 7), (cx + 8.6, cy - 12), (cx + 5, cy - 8)], line=False)
        o = 4 if d == "right" else 0
        for x in (cx - 7 + o, cx + 3 + o):
            if hurt: cv.px("#1a0c28", x, cy, 4, 1); cv.px("#1a0c28", x + 1, cy - 1, 1, 3)
            else: cv.blob("#ffd84a", x + 2, cy - 0.5, 2.8, 3); cv.px("#1a0c28", x + 1, cy - 1, 2, 3)
        m = 4 if atk == 1 else 1
        cv.px("#2a0c28", cx - 3 + o, cy + 5, 7, m); cv.px("#ffffff", cx - 2 + o, cy + 5, 1, 3); cv.px("#ffffff", cx + 2 + o, cy + 5, 1, 3)
    cv.limb("#4a2880", cx - 3, cy + 10, cx - 3, cy + 13, 1.2); cv.limb("#4a2880", cx + 3, cy + 10, cx + 3, cy + 13, 1.2)
    return cv.done()


def snake(col, d):
    cv = Cv(); k, atk, hurt = phase(col)
    g, b = "#62b83c", "#e8e08c"
    w = [0, 1.4, 0, -1.4][k]
    side = d == "right"
    dx = {0: -7, 1: 12}.get(atk, w) if side else w * 0.7
    if hurt: dx = -6
    hy = {0: 22, 1: 34}.get(atk, 24) + (4 if hurt else 0) + abs(w) * 0.6
    cv.limb(g, 14 - w, 57, 6 - w, 52, 3, 1.2)
    cv.blob(g, 31, 54, 20, 6.5); cv.blob(g, 32, 49, 15, 5.6, bias=0.05)
    for x in range(-14, 16, 7):
        cv.blob("#3c8a2c", 31 + x, 53, 2.2, 1.6, line=False)
    hx = 33 + dx
    pts = [(33, 48), (30 - dx * 0.2, 40), (32 + dx * 0.5, 33), (hx, hy + 3)]
    for a, c in zip(pts, pts[1:]):
        cv.limb(g, *a, *c, 5.6, 5.2, line=False)
    if d != "up":
        for t in range(5):
            y = 47 - t * 3.2
            if y > hy + 9: cv.px("#e8e08c", 30 + dx * (47 - y) / 26, y, 5 if not side else 4, 2)
    cv.blob(g, hx + (3 if side else 0), hy, 11 if side else 11.5, 8.4)
    if side:
        cv.limb(g, hx + 4, hy + 2, hx + 13, hy + 3, 5, 3.4, line=False)
        if atk == 1: cv.poly("#902838", [(hx + 6, hy + 4), (hx + 17, hy + 2), (hx + 15, hy + 10), (hx + 7, hy + 8)]); cv.px("#ffffff", hx + 14, hy + 3, 1, 4)
        else: cv.px("#e84858", hx + 16, hy + 4, 4, 1); cv.px("#e84858", hx + 19, hy + 3, 1, 1)
        if hurt: dark_eyes(cv, [hx + 5], hy - 4, True)
        else: cv.blob("#ffdc4a", hx + 6, hy - 2.4, 3, 3); cv.px("#201020", hx + 6, hy - 4, 1, 4)
    elif d == "down":
        for s in (-1, 1):
            if hurt: dark_eyes(cv, [hx + s * 6 - 1], hy - 4, True)
            else: cv.blob("#ffdc4a", hx + s * 6, hy - 2, 3, 3); cv.px("#201020", hx + s * 6 - 1, hy - 4, 1, 4)
        cv.px("#2c6a20", hx - 5, hy + 4, 11, 1); cv.px("#e84858", hx, hy + 5, 1, 4 if k % 2 == 0 else 2); cv.px("#e84858", hx - 1, hy + 9 if k % 2 == 0 else hy + 7, 1, 1); cv.px("#e84858", hx + 1, hy + 9 if k % 2 == 0 else hy + 7, 1, 1)
    else:
        cv.blob("#3c8a2c", hx, hy - 2, 4, 2.6, line=False); cv.blob("#3c8a2c", 32 + dx * .5, 38, 2.6, 2, line=False)
    return cv.done()


def spider(col, d):
    cv = Cv(); k, atk, hurt = phase(col)
    body, leg = "#5a3a6e", "#3c2650"
    st = [0, 1, 0, -1][k]
    dx = {0: -4, 1: 6}.get(atk, 0) if d == "right" else 0
    cx, cy = 32 + dx, 42 + (3 if hurt else 0) - (3 if atk == 0 else 0)
    for s in (-1, 1):
        for i in range(4):
            a = (i - 1.5) * 0.42
            q = st * (1 if (i + (s > 0)) % 2 else -1) * 2
            kx, ky = cx + s * (15 + i % 2 * 2), cy - 12 + i * 5
            fx, fy = cx + s * (25 - (i == 0) * 4 - (i == 3) * 3) + q, 45 + i * 4.6 + abs(q) * -0.8
            if atk >= 0 and i == 0: ky -= 8; fx, fy = cx + s * 17 + (6 if atk == 1 else 0), (18 if atk == 0 else 40)
            cv.limb(leg, cx + s * 6, cy + a * 6, kx, ky, 2.0, line=False); cv.limb(leg, kx, ky, fx, fy, 1.9, 1.1, line=False)
            cv.blob("#e06a9a", kx, ky, 1.7, 1.7, line=False)
    if d == "right":
        cv.blob(body, cx - 8, cy - 2, 13, 11.6); cv.blob("#ff5a8a", cx - 9, cy - 6, 3.4, 4, line=False)
        hx, hy = cx + 8, cy + 4
        cv.blob(body, hx, hy, 8.6, 7.8)
        ey = [(hx + 2, hy - 3, 2.8), (hx + 6, hy - 1, 2)]
    elif d == "down":
        cv.blob(body, cx, cy - 6, 14, 12.4); cv.poly("#ff5a8a", [(cx - 4, cy - 14), (cx + 4, cy - 14), (cx, cy - 9)], line=False)
        hx, hy = cx, cy + 6
        cv.blob(body, hx, hy, 10, 8.4)
        ey = [(hx - 4, hy - 1.6, 3), (hx + 4, hy - 1.6, 3), (hx - 8, hy - 3, 1.6), (hx + 8, hy - 3, 1.6)]
    else:
        cv.blob(body, cx, cy + 9 - 14, 9, 7); cv.blob(body, cx, cy + 3, 14, 12.4)
        cv.poly("#ff5a8a", [(cx - 5, cy - 3), (cx + 5, cy - 3), (cx - 4, cy + 8), (cx + 4, cy + 8)], line=False)
        ey = []; hx, hy = cx, cy
    for x, y, r in ey:
        if hurt: cv.px("#ff6a6a", x - 1, y, 3, 1)
        else: cv.blob("#ff4a4a", x, y, r, r, line=False); cv.px("#ffffff", x - 1, y - 1, 1, 1)
    if ey:
        for x in ((hx - 3, hx + 2) if d == "down" else (hx + 5, hx + 8)):
            cv.limb("#f0e8d0", x, hy + 6, x, hy + 9 + (2 if atk == 1 else 0), 1.1, 0.6)
    return cv.done()


def ghost(col, d):
    cv = Cv(); k, atk, hurt = phase(col)
    b = "#cfdcf8"; cy = 28 + [0, -1.5, 0, 1.5][k]
    dx = {0: -4, 1: 7}.get(atk, 0) if d == "right" else 0
    if hurt: dx -= 4
    cx = 32 + dx
    lag = -dx * 0.6 - (5 if d == "right" else 0)
    hem = [(cx + 15, cy)]
    for i in range(7):
        t = i / 6
        x = cx + 15 - 30 * t
        hem.append((x + lag, 57 + math.sin(i * 1.7 + k * math.pi / 2) * 1.6 - (0 if i % 2 else 6) - abs(t - 0.5) * 4))
    hem += [(cx - 15, cy)]
    cv.poly(b, hem, bulge=0.8)
    cv.blob(b, cx, cy, 15.4, 15, line=False)
    for s in (-1, 1):
        ay = {0: -10, 1: 2}.get(atk, 6 + (k % 2))
        ax = cx + s * 17 + (8 if atk == 1 and d == "right" else 0)
        cv.limb(b, cx + s * 11, cy + 8, ax, cy + ay + 4, 4, 3.2)
    if d != "up":
        o = 5 if d == "right" else 0
        if hurt: dark_eyes(cv, [cx - 7 + o, cx + 4 + o], cy - 4, True, "#28305c", 4)
        else:
            cv.blob([rgb("#28305c")] * 5, cx - 5 + o, cy - 1, 3.2, 4.6, line=False); cv.blob([rgb("#28305c")] * 5, cx + 6 + o, cy - 1, 3.2, 4.6, line=False)
            cv.px("#8ff0ff", cx - 6 + o, cy - 3, 2, 2); cv.px("#8ff0ff", cx + 5 + o, cy - 3, 2, 2)
        r = 4.6 if atk == 1 else 2.2
        cv.blob([rgb("#3c4680")] * 5, cx + 0.5 + o, cy + 8, r, r, line=False)
        cv.px("#f0a8d0", cx - 11 + o, cy + 4, 3, 2); cv.px("#f0a8d0", cx + 9 + o, cy + 4, 3, 2)
    return cv.done(0.9, "#5a78d0")


def gargoyle(col, d):
    cv = Cv(); k, atk, hurt = phase(col)
    g, w = "#8a90a4", "#686e88"
    st = [0, 1, 0, -1][k]
    side = d == "right"
    dx = {0: -4, 1: 5}.get(atk, 0) if side else 0
    if hurt: dx = -4
    cx = 32 + dx * 0.6; by = abs(st)
    fl = {0: -8, 1: 5}.get(atk, st * 2)
    def wing(s, bias=0.0, sc=1.0):
        cv.poly(w, [(cx + s * 5, 40 + by), (cx + s * 14 * sc, 22 + fl), (cx + s * 27 * sc, 18 + fl), (cx + s * 28 * sc, 36 + fl), (cx + s * 22 * sc, 33 + fl * .6), (cx + s * 18 * sc, 43 + fl * .5), (cx + s * 12 * sc, 40), (cx + s * 8, 48 + by)], bias=bias, bulge=0.8)
        cv.limb(g, cx + s * 14 * sc, 22 + fl, cx + s * 27 * sc, 18 + fl, 1.7, line=False); cv.limb(g, cx + s * 14 * sc, 22 + fl, cx + s * 18 * sc, 42 + fl * .5, 0.9, line=False)
    if side: wing(-1, -0.1, 0.9)
    elif d == "down": wing(-1); wing(1)
    for s in (-1, 1):
        q = st * s * (5 if side else 0); up = max(0, st * s) * (0 if side else 3)
        cv.limb(g, cx + s * (2 if side else 6), 50 + by, cx + s * (2 if side else 7) + q, 56 - up, 5, 4.2, bias=-0.15 if side and s < 0 else 0)
        cv.blob(g, cx + s * (2 if side else 7) + q + (2 if side else 0), 58.4 - up, 5.4, 2.9)
    cv.blob(g, cx, 45 + by, 9.6 if side else 11.4, 10)
    if d != "up": cv.blob("#aab0c0", cx + (2 if side else 0), 47 + by, 6.6, 6.6, line=False); [cv.px("#7c8298", cx - 4 + (2 if side else 0), 44 + by + i * 3, 8, 1) for i in range(3)]
    for s in ((-1, 1) if not side else (1,)):
        hx2, hy2 = {-1: (cx + s * 14, 51 + by), 0: (cx + s * 12 - (18 if side else 0), 30), 1: (cx + s * 13 + (6 if side else 0), 44)}[atk]
        cv.limb(g, cx + s * (9 if not side else 0), 40 + by, hx2, hy2, 4.2, 3.8)
        for i in (-2, 0, 2): cv.px("#f0ead0", hx2 + i, hy2 + 3, 1, 2)
    hx, hy = 32 + dx + (3 if side else 0), 25 + by
    horn = "#e0d4b4"
    if side:
        cv.limb(horn, hx - 3, hy - 7, hx - 9, hy - 16, 2.8, 1); cv.blob(g, hx, hy, 11, 10)
        cv.limb(g, hx + 5, hy + 4, hx + 11, hy + 5, 5, 4, line=False); cv.limb(horn, hx + 1, hy - 8, hx - 3, hy - 18, 2.8, 1)
        cv.poly(g, [(hx - 8, hy - 3), (hx - 17, hy - 7), (hx - 9, hy + 4)])
        ex = [hx + 4]
    else:
        for s in (-1, 1):
            cv.poly(g, [(hx + s * 9, hy - 3), (hx + s * 18, hy - 8), (hx + s * 10, hy + 5)]); cv.limb(horn, hx + s * 6, hy - 7, hx + s * 9, hy - 17, 2.9, 1)
        cv.blob(g, hx, hy, 12, 10.4); ex = [hx - 7, hx + 3]
    if d != "up":
        for x in ex:
            if hurt: cv.px("#2a2438", x, hy + 1, 4, 1); cv.px("#2a2438", x + 1, hy, 1, 3)
            else: cv.px("#2a2438", x - 1, hy - 3, 6, 5); cv.px("#ffc83c", x, hy - 1, 4, 3); cv.px("#8a2818", x + 2, hy - 1, 1, 3)
        mx = hx - 5 if not side else hx + 4
        cv.px("#3a2c40", mx, hy + 6, 10, 3 if atk == 1 else 1); cv.px("#fffbe8", mx + 1, hy + 5, 2, 3); cv.px("#fffbe8", mx + 7, hy + 5, 2, 3)
    if d == "up": wing(-1); wing(1)
    # 石のひび
    cv.px("#5c627a", cx + 5, 41 + by, 1, 3); cv.px("#5c627a", cx + 6, 43 + by, 2, 1)
    return cv.done()


MONSTERS = {"slime": slime, "rat": rat, "bat": bat, "snake": snake, "spider": spider, "ghost": ghost, "gargoyle": gargoyle}
IDS = list(HUMANS) + list(MONSTERS)


def cell(i, col, d):
    return human(col, d, HUMANS[i]) if i in HUMANS else MONSTERS[i](col, d)


def sheet(i):
    im = Image.new("RGBA", (N * len(COLS), N * len(DIRS)))
    for y, d in enumerate(DIRS):
        for x, c in enumerate(COLS):
            im.paste(cell(i, c, d), (x * N, y * N))
    return im


if __name__ == "__main__":
    ap = argparse.ArgumentParser()
    ap.add_argument("--out", default=os.path.join(os.path.dirname(__file__), "../../art"))
    ap.add_argument("--preview")
    ap.add_argument("ids", nargs="*")
    a = ap.parse_args()
    ims = {i: sheet(i) for i in (a.ids or IDS)}
    if a.preview:
        w, h = N * 7, N * 3
        n = (len(ims) + 2) // 3
        pv = Image.new("RGBA", (w * 3, h * n), (74, 62, 78, 255))
        for k, im in enumerate(ims.values()):
            pv.alpha_composite(im, (k % 3 * w, k // 3 * h))
        pv.save(a.preview)
    else:
        for i, im in ims.items():
            im.save(os.path.join(a.out, "sheet_%s.png" % i), optimize=True)
