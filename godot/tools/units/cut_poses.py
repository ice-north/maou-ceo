#!/usr/bin/env python3
"""白い背景のポーズ表から背景を抜いて、tools/units/poses/ に置く（第5弾の7種族）。このあと make_bosses.py を流す。
使い方： python3 godot/tools/units/cut_poses.py <元の絵のフォルダー> golem orc …"""
import os, sys
import numpy as np
from PIL import Image
from scipy import ndimage as N

HERE = os.path.dirname(os.path.abspath(__file__))
PLAIN = ["golem", "orc", "alraune"]  # 体に白い所がないので、すきまの白を ゆるく見る
SLIT = {"alraune": (2066, 2078, 270, 350)}  # となりのポーズにふれている所を切る（x0, x1, y0, y1）

for k in sys.argv[2:]:
    a = np.array(Image.open(os.path.join(sys.argv[1], "pose_%s.png" % k)).convert("RGB")).astype(float)
    m = a.min(2)
    lab, n = N.label(m >= 240)
    edge = set(np.unique(np.r_[lab[0], lab[-1], lab[:, 0], lab[:, -1]])) - {0}
    ids = np.arange(1, n + 1)
    size, mean, sd = N.sum(lab > 0, lab, ids), N.mean(m, lab, ids), N.standard_deviation(m, lab, ids)
    # 腕や髪の間の、とじたすきま（背景と同じ平らな白）も抜く。白い毛や雪は むらがあるので残る
    gaps = {int(i) for i, s, u, d in zip(ids, size, mean, sd) if s > 60 and u > 249 and d < 3.6 or k in PLAIN and s > 90 and u > 246}
    bg = np.isin(lab, list(edge | gaps))
    if k in SLIT:
        x0, x1, y0, y1 = SLIT[k]
        bg[y0:y1, x0:x1] = True
    e = (N.distance_transform_edt(~bg) <= 3) & ~bg  # ふちの白いにじみを、うすくする
    al = np.where(bg, 0.0, 1.0)
    al[e] = np.clip((250 - m[e]) / 70, 0, 1)
    rgb = np.where(e[..., None], np.clip((a - 255 * (1 - al[..., None])) / np.maximum(al, 0.05)[..., None], 0, 255), a)
    Image.fromarray(np.dstack([rgb, al * 255]).astype("uint8"), "RGBA").save(os.path.join(HERE, "poses", "pose_%s.png" % k))
