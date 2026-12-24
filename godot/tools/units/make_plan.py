#!/usr/bin/env python3
"""中を作る画面の、図面のしるしの絵を作る（art/plan_<id>.png、64×64・まわりは透明）。小さく出しても何か分かるように、形は大きく、色は明るく。

  python3 tools/units/make_plan.py [--out art] [--preview 見本.png]
"""
import argparse, math, os
from PIL import Image
from make_units import Cv
from make_tiles import flat


def dig():
    """つるはし"""
    cv = Cv()
    cv.limb("#b87c44", 14, 54, 42, 20, 3.6)
    p = [(12, 20), (24, 11), (38, 12), (50, 22), (56, 38)]
    for a, b in zip(p, p[1:]):
        cv.limb("#c8d4e4", *a, *b, 4.2, line=False)
    cv.blob("#8a98b0", 42, 18, 6, 6)
    return cv


def entrance():
    """石の門と、入る向きの矢じるし"""
    cv = Cv()
    cv.poly("#b8b4c4", [(8, 58), (8, 22), (20, 8), (44, 8), (56, 22), (56, 58)])
    cv.poly(flat("#241838"), [(17, 58), (17, 26), (25, 17), (39, 17), (47, 26), (47, 58)])
    cv.poly("#5ae890", [(27, 54), (27, 40), (20, 40), (32, 25), (44, 40), (37, 40), (37, 54)], bias=0.2)
    return cv


def treasure():
    cv = Cv()
    cv.poly("#b8662c", [(7, 32), (57, 32), (55, 56), (9, 56)]); cv.blob("#d88a40", 32, 31, 25, 19, clip=lambda x, y: y < 32)
    for x in (17, 47):
        cv.limb("#ffd040", x, 17, x, 55, 2.4)
    cv.limb("#ffd040", 7, 33, 57, 33, 2.6); cv.blob("#fff0a0", 32, 36, 6, 7); cv.px("#5a3010", 31, 35, 3, 5)
    return cv


def boss():
    """王冠をのせた魔王の顔"""
    cv = Cv()
    cv.poly("#f0e0c0", [(12, 34), (4, 16), (20, 26)]); cv.poly("#f0e0c0", [(52, 34), (60, 16), (44, 26)])
    cv.blob("#c83858", 32, 40, 21, 19)
    cv.poly("#ffd040", [(16, 28), (14, 7), (24, 16), (32, 4), (40, 16), (50, 7), (48, 28)])
    for s in (-1, 1):
        cv.poly(flat("#fff4a0"), [(32 + s * 4, 42), (32 + s * 14, 35), (32 + s * 13, 44)])
    cv.poly(flat("#3a1020"), [(21, 48), (43, 48), (38, 54), (26, 54)]); cv.px("#ffffff", 25, 48, 3, 4); cv.px("#ffffff", 37, 48, 3, 4)
    return cv


def lair():
    """魔物のすむ穴。中に目"""
    cv = Cv()
    cv.blob("#9a6ad0", 32, 38, 29, 25, clip=lambda x, y: y < 58); cv.blob(flat("#1c1030"), 32, 43, 20, 18, clip=lambda x, y: y < 58)
    for x in (24, 40):
        cv.blob(flat("#ffe050"), x, 42, 5, 6, line=False); cv.px("#1c1030", x - 1, 39, 2, 7)
    cv.poly("#ffffff", [(26, 53), (31, 53), (28.5, 58)], line=False); cv.poly("#ffffff", [(33, 53), (38, 53), (35.5, 58)], line=False)
    return cv


def guard():
    """たてと、やり"""
    cv = Cv()
    cv.limb("#b87c44", 52, 60, 52, 18, 2.2); cv.poly("#dce8f4", [(52, 3), (58, 16), (52, 22), (46, 16)])
    cv.poly("#4a90e0", [(6, 14), (44, 14), (43, 36), (25, 58), (7, 36)], bulge=0.3)
    cv.poly("#e8f2ff", [(21, 20), (29, 20), (29, 29), (37, 29), (37, 36), (29, 36), (29, 47), (25, 51), (21, 47), (21, 36), (13, 36), (13, 29), (21, 29)], line=False)
    return cv


def trap():
    """とがった針の床"""
    cv = Cv()
    cv.poly("#8a4838", [(5, 46), (59, 46), (55, 59), (9, 59)])
    for x in (14, 26, 38, 50):
        cv.poly("#e4ecf4", [(x - 6, 50), (x + 6, 50), (x, 16 if x in (26, 38) else 24)])
        cv.poly("#e84838", [(x - 2.2, 28 if x in (26, 38) else 35), (x + 2.2, 28 if x in (26, 38) else 35), (x, 16 if x in (26, 38) else 24)], line=False)
    return cv


def pit():
    """落とし穴：まっくらな穴と、下むきの矢じるし"""
    cv = Cv()
    cv.blob("#c89a60", 32, 36, 29, 24); cv.blob(flat("#140a20"), 32, 37, 22, 17)
    cv.poly("#ffa040", [(27, 10), (37, 10), (37, 32), (46, 32), (32, 48), (18, 32), (27, 32)], bias=0.15)
    return cv


def secret():
    """かくし扉：石の壁に ？"""
    cv = Cv()
    cv.poly("#a49cb0", [(8, 8), (56, 8), (56, 57), (8, 57)])
    for y in (20, 32, 44):
        cv.limb(flat("#6c6480"), 9, y, 55, y, 0.9, line=False)
    q = "#ffe37a"
    p = [(23, 22), (27, 15), (37, 15), (41, 22), (39, 29), (32, 34), (32, 41)]
    for a, b in zip(p, p[1:]):
        cv.limb(q, *a, *b, 3.4)
    cv.blob(q, 32, 50, 3.8, 3.8)
    return cv


def door():
    """鍵のかかった扉"""
    cv = Cv()
    cv.poly("#b8b4c4", [(9, 59), (9, 18), (22, 6), (42, 6), (55, 18), (55, 59)])
    cv.poly("#b8662c", [(15, 59), (15, 22), (25, 12), (39, 12), (49, 22), (49, 59)])
    cv.poly("#ffd040", [(21, 31), (43, 31), (43, 49), (21, 49)]); cv.blob(flat("#4a2810"), 32, 37, 4, 4); cv.px("#4a2810", 30, 39, 4, 7)
    return cv


def torch():
    cv = Cv()
    cv.limb("#a06a3c", 32, 58, 32, 36, 4.6); cv.poly("#8a98b0", [(22, 32), (42, 32), (38, 41), (26, 41)])
    cv.poly("#ff7a28", [(18, 26), (22, 14), (27, 18), (33, 2), (40, 15), (44, 12), (47, 25), (41, 34), (24, 34)], bias=0.1)
    cv.poly(flat("#ffe050"), [(25, 27), (29, 20), (33, 13), (38, 22), (39, 29), (35, 33), (28, 33)], line=False)
    return cv


def bench():
    cv = Cv()
    for x in (14, 50):
        cv.limb("#7a4c28", x, 38, x, 56, 3)
    cv.poly("#d89850", [(6, 16), (58, 16), (58, 26), (6, 26)]); cv.poly("#e8b068", [(3, 34), (61, 34), (61, 44), (3, 44)])
    for x in (16, 48):
        cv.limb("#7a4c28", x, 16, x, 34, 2.2)
    return cv


def sign():
    cv = Cv()
    cv.limb("#8a5a34", 30, 59, 30, 14, 3.4)
    cv.poly("#e8b068", [(8, 12), (44, 12), (58, 23), (44, 34), (8, 34)])
    cv.poly(flat("#7a4420"), [(16, 21), (34, 21), (34, 17), (45, 23), (34, 29), (34, 25), (16, 25)], line=False)
    return cv


def decor():
    """台にのった金の像"""
    cv = Cv()
    cv.poly("#a49cb0", [(14, 48), (50, 48), (54, 59), (10, 59)])
    for s in (-1, 1):
        cv.poly("#e8b838", [(32 + s * 8, 34), (32 + s * 27, 12), (32 + s * 25, 36), (32 + s * 12, 44)])
        cv.poly("#fff0a0", [(32 + s * 3, 13), (32 + s * 11, 4), (32 + s * 10, 17)])
    cv.blob("#ffd040", 32, 38, 12, 14, clip=lambda x, y: y < 49); cv.blob("#ffd040", 32, 19, 10, 9)
    cv.px("#5a3010", 27, 17, 3, 4); cv.px("#5a3010", 34, 17, 3, 4)
    return cv


def stairs():
    cv = Cv()
    for k in range(4):
        cv.poly(["#e0dcec", "#b4aec4", "#8a849c", "#625c78"][k], [(6 + k * 13, 12 + k * 11), (58, 12 + k * 11), (58, 23 + k * 11), (6 + k * 13, 23 + k * 11)])
    cv.poly("#5ae890", [(10, 34), (18, 34), (18, 46), (24, 46), (14, 58), (4, 46), (10, 46)])
    return cv


def scare():
    """おどかし像：目が光って「わっ」と手をあげる石像"""
    cv = Cv()
    cv.poly("#8a84a0", [(16, 50), (48, 50), (52, 60), (12, 60)])
    for s in (-1, 1):
        cv.limb("#aaa4c0", 32 + s * 11, 36, 32 + s * 23, 20, 4.4)
        for k in (-1, 0, 1):
            cv.limb("#e8e4f4", 32 + s * 23, 19, 32 + s * (24 + k * 5), 9, 1.6)
        cv.poly("#aaa4c0", [(32 + s * 5, 14), (32 + s * 14, 2), (32 + s * 13, 18)])
    cv.blob("#aaa4c0", 32, 40, 13, 13, clip=lambda x, y: y < 51); cv.blob("#b8b2cc", 32, 24, 14, 12)
    for s in (-1, 1):
        cv.blob(flat("#ff5040"), 32 + s * 6, 21, 3.8, 3.8, line=False); cv.px("#fff0a0", 31 + s * 6, 20, 2, 2)
    cv.blob(flat("#2a1838"), 32, 30, 6, 3.6, line=False)
    return cv


def bell():
    """よびがね：金のかねと、音の波"""
    cv = Cv()
    cv.limb("#8a5a34", 12, 7, 52, 7, 3.4)
    cv.poly("#ffd040", [(26, 11), (38, 11), (43, 22), (45, 38), (52, 47), (12, 47), (19, 38), (21, 22)], bulge=0.3)
    cv.limb(flat("#b87818"), 17, 41, 47, 41, 1.6, line=False)
    cv.blob("#e87838", 32, 52, 6, 5.4)
    for s in (-1, 1):
        for a, b in (((54, 20), (58, 28)), ((58, 28), (55, 36))):
            cv.limb(flat("#fff4c0"), 32 + s * (a[0] - 32), a[1], 32 + s * (b[0] - 32), b[1], 1.8)
    return cv


def fadelight():
    """帰りに消えるあかり：青い火と、消えていくけむり"""
    cv = Cv()
    cv.limb("#6c6480", 24, 58, 24, 36, 4.6); cv.poly("#8a98b0", [(14, 32), (34, 32), (30, 41), (18, 41)])
    cv.poly("#4a90ff", [(10, 26), (14, 14), (19, 18), (25, 2), (32, 15), (36, 12), (39, 25), (33, 34), (16, 34)], bias=0.1)
    cv.poly(flat("#c8f0ff"), [(17, 27), (21, 20), (25, 13), (30, 22), (31, 29), (27, 33), (20, 33)], line=False)
    cv.poly("#5ae890", [(38, 46), (47, 38), (47, 43), (59, 43), (59, 50), (47, 50), (47, 55)])
    return cv


def gate():
    """一方通行の扉（右向き）：石の柱のあいだの、緑の矢じるし"""
    cv = Cv()
    for y in (3, 47):
        cv.poly("#b8b4c4", [(22, y), (42, y), (42, y + 14), (22, y + 14)])
    cv.poly("#b8662c", [(27, 17), (37, 17), (37, 47), (27, 47)])
    cv.poly("#5ae890", [(4, 26), (34, 26), (34, 15), (61, 32), (34, 49), (34, 38), (4, 38)], bias=0.1)
    return cv


PLAN = {f.__name__: f for f in (dig, entrance, treasure, boss, lair, guard, trap, pit, secret, door, torch, bench, sign, decor, stairs, scare, bell, fadelight, gate)}

if __name__ == "__main__":
    ap = argparse.ArgumentParser()
    ap.add_argument("--out", default=os.path.join(os.path.dirname(__file__), "../../art"))
    ap.add_argument("--preview")
    a = ap.parse_args()
    ims = {k: f().done() for k, f in PLAN.items()}
    g = ims.pop("gate")
    ims.update({"gate_r": g, "gate_l": g.transpose(Image.FLIP_LEFT_RIGHT), "gate_d": g.transpose(Image.ROTATE_270), "gate_u": g.transpose(Image.ROTATE_90)})
    if a.preview:
        pv = Image.new("RGBA", (134 * 8, 180 * 3), (150, 120, 90, 255))
        for i, im in enumerate(ims.values()):
            pv.alpha_composite(im.resize((128, 128), Image.NEAREST), (i % 8 * 134, i // 8 * 180)); pv.alpha_composite(im.resize((30, 30), Image.BILINEAR), (i % 8 * 134 + 50, i // 8 * 180 + 138))
        pv.save(a.preview)
    else:
        for k, im in ims.items():
            im.save(os.path.join(a.out, "plan_%s.png" % k), optimize=True)
