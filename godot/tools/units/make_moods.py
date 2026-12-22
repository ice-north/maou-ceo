#!/usr/bin/env python3
"""冒険者の気持ちの吹き出しの絵を作る（art/mood_<id>.png、64×64・まわりは透明）。
うれしい気持ちは明るい吹き出し＋右下にハート、いやな気持ちは青むらさきの吹き出し＋右下に汗。

  python3 tools/units/make_moods.py [--out art] [--preview 見本.png]
"""
import argparse, os
from PIL import Image
from make_units import Cv
from make_tiles import flat


def balloon(good):
    cv = Cv()
    edge, fill = ("#c8862c", "#fff6dc") if good else ("#5a4c9c", "#dcdcf6")
    cv.poly(flat(edge), [(8, 3), (56, 3), (61, 8), (61, 44), (56, 49), (39, 49), (32, 60), (25, 49), (8, 49), (3, 44), (3, 8)])
    cv.poly(flat(fill), [(9, 6), (55, 6), (58, 9), (58, 43), (55, 46), (37, 46), (32, 54), (27, 46), (9, 46), (6, 43), (6, 9)], line=False)
    if good:
        for s in (-1, 1):
            cv.blob("#f0507c", 50 + s * 3, 38, 4, 3.8, line=False)
        cv.poly("#f0507c", [(43.6, 39.6), (56.4, 39.6), (50, 47)], line=False)
    else:
        cv.poly("#4a9ce8", [(50, 31), (54.6, 40), (45.4, 40)], line=False); cv.blob("#4a9ce8", 50, 41, 4.8, 4.4, line=False)
        cv.px("#ffffff", 47, 39, 2, 3)
    return cv


def room():
    """新しい部屋：とびらが開いて、光がさす"""
    cv = balloon(True)
    cv.poly("#8a5a34", [(13, 41), (13, 17), (20, 10), (31, 10), (38, 17), (38, 41)])
    cv.poly(flat("#ffe37a"), [(17, 41), (17, 19), (22, 14), (29, 14), (34, 19), (34, 41)], line=False)
    cv.poly("#b87c44", [(17, 41), (17, 19), (22, 14), (24, 16), (24, 41)], line=False)
    for x, y in ((45, 14), (51, 22), (43, 26)):
        cv.px("#e8a020", x, y - 3, 1, 7); cv.px("#e8a020", x - 3, y, 7, 1)
    return cv


def treasure():
    cv = balloon(True)
    cv.poly("#a8642c", [(11, 25), (43, 25), (41, 41), (13, 41)]); cv.blob("#c88440", 27, 24, 16, 11, clip=lambda x, y: y < 25)
    cv.limb("#ffd040", 11, 26, 43, 26, 1.6, line=False); cv.blob("#ffd040", 27, 29, 3.6, 4)
    return cv


def rest():
    """ひと休み：湯気の立つカップ"""
    cv = balloon(True)
    cv.limb("#58a868", 37, 29, 43, 31, 1.8); cv.limb("#58a868", 43, 31, 37, 36, 1.8)
    cv.poly("#68c07c", [(14, 24), (38, 24), (35, 41), (17, 41)]); cv.blob(flat("#8a5030"), 26, 25, 10.6, 2.4, line=False)
    for x in (20, 26, 32):
        cv.limb(flat("#a89880"), x, 20, x + 2, 16, 0.9, line=False); cv.limb(flat("#a89880"), x + 2, 16, x, 12, 0.9, line=False)
    return cv


def dark():
    """暗い：黒いもやの中に、目が2つ"""
    cv = balloon(False)
    for x, y, r in ((18, 28, 9), (28, 20, 11), (38, 26, 9), (28, 32, 12)):
        cv.blob("#2c2444", x, y, r, r * 0.85, line=False)
    for x in (23, 33):
        cv.blob(flat("#ffe37a"), x, 26, 3.4, 4, line=False); cv.px("#1a1220", x, 25, 2, 4)
    return cv


def long():
    """細い道が長い：まがりくねって、どこまでもつづく道"""
    cv = balloon(False)
    p = [(13, 40), (36, 40), (36, 31), (15, 31), (15, 21), (38, 21), (38, 12), (22, 12)]
    for a, b in zip(p, p[1:]):
        cv.limb(flat("#6a4a34"), *a, *b, 2.6, line=False)
    for a, b in zip(p, p[1:]):
        cv.limb(flat("#c89a68"), *a, *b, 1.2, line=False)
    cv.poly("#e0503c", [(13, 12), (23, 5.5), (23, 18.5)], line=False)
    return cv


def deadend():
    """行き止まり：石の壁と、ばってん"""
    cv = balloon(False)
    cv.poly(flat("#6c6678"), [(10, 11), (42, 11), (42, 41), (10, 41)])
    for j, y in enumerate((11, 19, 27, 35)):
        for x in range(10 + (j % 2) * 5, 42, 11):
            cv.poly("#a8a2b4", [(x + 1, y + 1), (min(x + 10, 42), y + 1), (min(x + 10, 42), y + 7), (x + 1, y + 7)], line=False)
    cv.limb("#e0402c", 17, 17, 35, 35, 2.4); cv.limb("#e0402c", 35, 17, 17, 35, 2.4)
    return cv


MOODS = {"room": room, "treasure": treasure, "rest": rest, "dark": dark, "long": long, "deadend": deadend}

if __name__ == "__main__":
    ap = argparse.ArgumentParser()
    ap.add_argument("--out", default=os.path.join(os.path.dirname(__file__), "../../art"))
    ap.add_argument("--preview")
    a = ap.parse_args()
    ims = {k: f().done() for k, f in MOODS.items()}
    if a.preview:
        pv = Image.new("RGBA", (200 * len(ims), 250), (90, 78, 66, 255))
        for i, im in enumerate(ims.values()):
            pv.alpha_composite(im.resize((192, 192), Image.NEAREST), (i * 200, 0)); pv.alpha_composite(im.resize((32, 32), Image.BILINEAR), (i * 200 + 80, 205))
        pv.save(a.preview)
    else:
        for k, im in ims.items():
            im.save(os.path.join(a.out, "mood_%s.png" % k), optimize=True)
