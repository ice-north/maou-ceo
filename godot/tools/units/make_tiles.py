#!/usr/bin/env python3
"""社員の技（道えらびでふえる道具）のマスの絵を作る（art/room_<id>.png、64×64ドットを2倍にした128×128・まわりは透明）。

  python3 tools/units/make_tiles.py [--out art] [--preview 見本.png]
"""
import argparse, math, os
import numpy as np
from PIL import Image
from make_units import Cv, N, rgb


def flat(c):
    return [rgb(c)] * 5


def sticky():
    cv = Cv(); g = "#46c878"
    for x, y, a, b in ((30, 34, 24, 18), (14, 22, 9, 7), (50, 46, 10, 8), (48, 19, 8, 6), (16, 50, 8, 6)):
        cv.blob(g, x, y, a, b, bias=0.12, line=False)
    for x, y, r in ((22, 28, 4.4), (39, 38, 5.4), (28, 43, 3), (43, 25, 2.6)):
        cv.blob("#2f9c62", x, y, r, r * 0.8, line=False); cv.px("#d8ffe4", x - r * .4, y - r * .5, 2, 1)
    cv.blob(flat("#e4fff0"), 19, 23, 5, 2.4, rot=-0.4, line=False)
    return cv


def plaza():
    cv = Cv()
    cv.blob("#7a5a3c", 32, 36, 28, 21); cv.blob("#f0c8d4", 32, 35, 25.4, 18.4, bias=0.1); cv.blob("#f8e6c8", 32, 35, 19, 13, bias=0.1)
    for i in range(10):
        a = i * math.pi / 5
        cv.blob("#ff8ab0" if i % 2 else "#ffd860", 32 + math.cos(a) * 25, 36 + math.sin(a) * 18, 3, 2.8, line=False)
    cv.blob("#46c878", 32, 32, 12.4, 10.4, clip=lambda x, y: y < 41)
    cv.px("#0a2a28", 26, 30, 3, 5); cv.px("#0a2a28", 35, 30, 3, 5); cv.px("#ffffff", 26, 30, 1, 2); cv.px("#ffffff", 35, 30, 1, 2)
    cv.px("#0a2a28", 30, 36, 4, 1); cv.px("#ff9ab0", 23, 35, 2, 2); cv.px("#ff9ab0", 39, 35, 2, 2)
    for s in (-1, 1):
        cv.blob("#ff5a86", 32 + s * 3, 14, 4.4, 4, line=False)
    cv.poly("#ff5a86", [(25, 15), (39, 15), (32, 23)], line=False)
    return cv


def wind():
    cv = Cv()
    cv.poly("#2c6a78", [(6, 20), (36, 20), (36, 8), (60, 32), (36, 56), (36, 44), (6, 44)], bulge=0.3)
    cv.poly("#7fe4f0", [(9, 23), (39, 23), (39, 15), (55.6, 32), (39, 49), (39, 41), (9, 41)], bias=0.1, bulge=0.35)
    w = flat("#ffffff")
    for y, x0, x1 in ((28, 14, 34), (32, 20, 44), (36, 12, 30)):
        cv.limb(w, x0, y, x1, y, 0.9, line=False)
    for x, y in ((34, 28), (30, 36)):
        cv.limb(w, x, y, x + 3, y - 2, 0.9, line=False)
    return cv


def stage():
    cv = Cv()
    cv.poly("#8a5a34", [(6, 40), (58, 40), (54, 56), (10, 56)]); cv.poly("#c88a4c", [(10, 32), (54, 32), (58, 42), (6, 42)], bias=0.15)
    for x in (20, 32, 44):
        cv.px("#8a5a34", x, 33, 1, 9)
    cv.poly("#c83c50", [(8, 8), (56, 8), (56, 17), (48, 21), (40, 17), (32, 21), (24, 17), (16, 21), (8, 17)])
    cv.poly("#a82c44", [(8, 14), (17, 17), (13, 33), (8, 35)]); cv.poly("#a82c44", [(56, 14), (47, 17), (51, 33), (56, 35)])
    cv.limb("#f0c850", 9, 8, 55, 8, 1.8)
    n = "#ffe070"
    cv.limb(n, 36, 20, 36, 32, 1.3); cv.limb(n, 36, 20, 42, 23, 1.6); cv.blob(n, 33, 32, 4, 3, rot=-0.3)
    for x in (14, 26, 38, 50):
        cv.blob("#fff0a0", x, 49, 2, 2)
    return cv


def mirage():
    cv = Cv()
    for x, y, r in ((14, 46, 9), (50, 46, 9), (24, 52, 9), (41, 52, 9)):
        cv.blob("#9a78e0", x, y, r, r * 0.66, bias=0.1, line=False)
    cv.poly("#6a50c0", [(14, 30), (50, 30), (48, 50), (16, 50)]); cv.blob("#8a70e0", 32, 28, 18.6, 10, clip=lambda x, y: y < 31)
    g = "#a8f0ff"
    cv.limb(g, 13.6, 31, 50.4, 31, 1.6); cv.limb(g, 22, 20.6, 22, 49, 1.2); cv.limb(g, 42, 20.6, 42, 49, 1.2); cv.blob(g, 32, 33, 3.4, 4)
    q = "#fff2a0"
    cv.limb(q, 28, 9, 31, 6, 1.6); cv.limb(q, 31, 6, 35, 8, 1.6); cv.limb(q, 35, 8, 32, 12, 1.6); cv.px(q, 31, 15, 3, 3)
    for x, y in ((9, 18), (55, 22), (52, 9)):
        cv.px("#ffffff", x, y - 2, 1, 5); cv.px("#ffffff", x - 2, y, 5, 1)
    return cv


def stall():
    cv = Cv()
    for x in (11, 53):
        cv.limb("#7a4e2c", x, 18, x, 56, 2)
    cv.poly("#8a5a34", [(8, 40), (56, 40), (54, 58), (10, 58)]); cv.poly("#c88a4c", [(5, 35), (59, 35), (57, 42), (7, 42)], bias=0.15)
    for x in (22, 32, 42):
        cv.px("#6a4226", x, 44, 1, 13)
    for i in range(6):  # しまの屋根
        cv.poly("#f4ecd8" if i % 2 else "#3f9c5c", [(10 + i * 7.4, 6), (17.4 + i * 7.4, 6), (13.4 + i * 9, 21), (4.4 + i * 9, 21)], line=False)
        cv.blob("#f4ecd8" if i % 2 else "#3f9c5c", 8.9 + i * 9, 21, 4.5, 3.4, line=False)
    for x, c in ((17, "#5cc46a"), (47, "#5cc46a")):  # 回復薬のたば
        cv.blob(c, x - 3, 30, 3.4, 5, rot=-0.5); cv.blob(c, x + 3, 30, 3.4, 5, rot=0.5); cv.blob("#8ae890", x, 28, 3.2, 5.6)
    cv.blob("#e85a5a", 32, 31, 5, 5); cv.px("#f0e8d4", 30, 22, 4, 4); cv.px("#ffffff", 29, 28, 2, 2)  # 霊薬のびん
    cv.blob("#f2c84b", 32, 50, 5, 5)
    return cv


def warp():
    cv = Cv()
    cv.blob("#5a2ca0", 32, 32, 27, 25); cv.blob(flat("#24104a"), 32, 32, 24, 22, line=False)
    e = flat("#d08cff")
    for i in range(48):
        a = i * math.pi / 24
        for r in (21, 12):
            cv.blob(e, 32 + math.cos(a) * r, 32 + math.sin(a) * r * .92, 1.1, 1.1, line=False)
    p = [(32 + math.cos(-math.pi / 2 + i * 4 * math.pi / 5) * 20.5, 32 + math.sin(-math.pi / 2 + i * 4 * math.pi / 5) * 19) for i in range(6)]
    for a, b in zip(p, p[1:]):
        cv.limb(e, *a, *b, 0.9, line=False)
    cv.blob("#f4d8ff", 32, 32, 6, 5.6, bias=0.3, line=False); cv.px("#ffffff", 30, 29, 3, 3)
    return cv


def image(cv):
    return cv.done().resize((128, 128), Image.NEAREST)


def gate():
    """一方通行の扉の床：緑の矢じるし（3Dでは、この上に扉が立つ）"""
    cv = Cv()
    cv.poly("#2c7a4c", [(6, 22), (34, 22), (34, 10), (60, 32), (34, 54), (34, 42), (6, 42)], bulge=0.3)
    cv.poly("#7ff0a8", [(9, 25), (37, 25), (37, 16), (55.6, 32), (37, 48), (37, 39), (9, 39)], bias=0.1, bulge=0.35)
    return cv


def tiles():
    w = image(wind()); g = image(gate())
    return {"sticky": image(sticky()), "plaza": image(plaza()), "stage": image(stage()), "mirage": image(mirage()), "warp": image(warp()), "stall": image(stall()),
            "gate_r": g, "gate_l": g.transpose(Image.FLIP_LEFT_RIGHT), "gate_d": g.transpose(Image.ROTATE_270), "gate_u": g.transpose(Image.ROTATE_90),
            "wind_r": w, "wind_l": w.transpose(Image.FLIP_LEFT_RIGHT), "wind_d": w.transpose(Image.ROTATE_270), "wind_u": w.transpose(Image.ROTATE_90)}


if __name__ == "__main__":
    ap = argparse.ArgumentParser()
    ap.add_argument("--out", default=os.path.join(os.path.dirname(__file__), "../../art"))
    ap.add_argument("--preview")
    a = ap.parse_args()
    ts = tiles()
    if a.preview:
        pv = Image.new("RGBA", (136 * len(ts), 180), (90, 78, 66, 255))
        for k, im in enumerate(ts.values()):
            pv.alpha_composite(im, (k * 136, 0)); pv.alpha_composite(im.resize((32, 32), Image.BILINEAR), (k * 136 + 40, 138))
        pv.save(a.preview)
    else:
        for i, im in ts.items():
            im.save(os.path.join(a.out, "room_%s.png" % i), optimize=True)
