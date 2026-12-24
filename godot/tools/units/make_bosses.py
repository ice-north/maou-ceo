#!/usr/bin/env python3
"""ボスの動くシート art/sheet_boss_<種族>.png を、ユーザーのポーズ表（tools/units/poses/pose_<種族>.png）から作る。
ポーズ表は、左から 正面・うしろ・右向きで歩く・右向きで攻撃・右向きでいたがる。
シートは 1コマ96×96、横7コマ＝歩く4・攻撃2（ふりかぶる・うつ）・いたい1、縦3段＝下（正面）・上（うしろ）・右。左は右の反転。
冒険者（64×64）と同じ細かさのドットにするので、画面では 1.5倍の大きさで描く（patrol_view.gd の BOSS_SIZE）。
使い方： python3 godot/tools/units/make_bosses.py   （numpy・scipy・Pillow が要る）"""
import glob, os
import numpy as np
from PIL import Image
from scipy import ndimage

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "..", "..", "art")
CELL, FOOT, TALL = 96, 92, 82

def split(img):
    """5つのポーズに分ける。大きな体5つを見つけ、はなれた小さな物（火花・汗）は近い体につける"""
    a = np.array(img)
    lab, n = ndimage.label(a[..., 3] > 60, structure=np.ones((3, 3)))
    size = ndimage.sum(np.ones_like(lab), lab, range(1, n + 1))
    big = sorted(np.argsort(size)[-5:] + 1, key=lambda i: ndimage.center_of_mass(lab == i)[1])
    boxes = [ndimage.find_objects((lab == i).astype(int))[0] for i in big]
    owner = np.zeros(n + 1, int) - 1
    for i, obj in enumerate(ndimage.find_objects(lab), 1):
        if i in big:
            owner[i] = big.index(i)
        else:
            cx = (obj[1].start + obj[1].stop) / 2
            owner[i] = min(range(5), key=lambda k: max(boxes[k][1].start - cx, cx - boxes[k][1].stop, 0) * 10 + abs((boxes[k][1].start + boxes[k][1].stop) / 2 - cx) * 0.01)
    out = []
    for k in range(5):
        b = a.copy()
        b[owner[lab] != k] = 0
        im = Image.fromarray(b)
        out.append(im.crop(im.getbbox()))
    return out

def foot_x(im):
    """足もと（下から12%）のまん中"""
    a = np.array(im)[..., 3] > 60
    cols = np.where(a[int(a.shape[0] * 0.88):].any(0))[0]
    return (cols[0] + cols[-1]) / 2

def pose(im, k, dx=0.0, sx=1.0, sy=1.0, up=0.0):
    """1コマ。足もとをそろえて置く。コマからはみ出す分だけ横へずらす"""
    w, h = max(1, round(im.width * k * sx)), max(1, round(im.height * k * sy))
    s = im.convert("RGBa").resize((w, h), Image.LANCZOS).convert("RGBA")
    x = round(CELL / 2 - foot_x(im) * k * sx + dx)
    x = max(1, min(x, CELL - 1 - w)) if w <= CELL - 2 else (CELL - w) // 2
    c = Image.new("RGBA", (CELL, CELL))
    c.paste(s, (x, round(FOOT - h - up)), s)
    return c

def pixelate(sheet):
    """ふちをくっきりさせ、色をへらして、冒険者のドット絵とそろえる"""
    a = np.array(sheet)
    solid = a[..., 3] >= 110
    rgb = Image.fromarray(a[..., :3]).quantize(96, method=Image.MEDIANCUT, dither=Image.NONE).convert("RGB")
    out = np.dstack([np.array(rgb), np.where(solid, 255, 0).astype(np.uint8)])
    out[~solid] = 0
    return Image.fromarray(out)

def main():
    for f in sorted(glob.glob(os.path.join(HERE, "poses", "pose_*.png"))):
        name = os.path.basename(f)[5:-4]
        front, back, walk, hit, hurt = split(Image.open(f).convert("RGBA"))
        k = min(TALL / max(front.height, walk.height), (CELL - 2) / max(front.width, walk.width, hurt.width), 0.74 * CELL / walk.width if walk.width > walk.height else 9, (CELL - 2) / hit.width / 0.85)
        kh = min(k, (CELL - 2) / hit.width)  # 火や水が横に長い攻撃は、コマに入る大きさに
        step = [(0, 1.0, 1.0, 0), (1, 0.99, 1.015, 1.5), (0, 1.0, 1.0, 0), (-1, 0.99, 1.015, 1.5)]
        rows = []
        for im in (front, back, walk):
            cells = [pose(im, k, *s) for s in step]
            side = back if im is back else walk
            cells.append(pose(side, k, -4, 1.04, 0.95))  # ふりかぶる：しずみこんで引く
            cells.append(pose(back, k, 3, 0.97, 1.03, 2) if im is back else pose(hit, kh))
            cells.append(pose(back, k, -3, 1.06, 0.92) if im is back else pose(hurt, k))
            rows.append(cells)
        sheet = Image.new("RGBA", (CELL * 7, CELL * 3))
        for r, cells in enumerate(rows):
            for c, cell in enumerate(cells):
                sheet.paste(cell, (c * CELL, r * CELL))
        pixelate(sheet).save(os.path.join(OUT, "sheet_boss_%s.png" % name), optimize=True)

main()
