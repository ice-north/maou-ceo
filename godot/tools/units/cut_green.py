#!/usr/bin/env python3
"""緑一色の背景で描いた絵から、背景を抜く（第6弾の立ち絵・ヴェルのポーズ・魔王城）。
使い方： python3 godot/tools/units/cut_green.py <元の絵> <出す絵> [--keep]   --keep＝体に緑がある絵（こけ・リボン）"""
import sys
import numpy as np
from PIL import Image
from scipy import ndimage as N

a = np.array(Image.open(sys.argv[1]).convert("RGB")).astype(float)
keep = "--keep" in sys.argv
edge = np.concatenate([a[:4].reshape(-1, 3), a[:, :4].reshape(-1, 3), a[:, -4:].reshape(-1, 3)])
bg = np.median(edge, 0)
green = a[..., 1] - np.maximum(a[..., 0], a[..., 2])
full = bg[1] - max(bg[0], bg[2])
near = np.abs(a - bg).max(2) < 48
lab, n = N.label(near)
size = N.sum(near, lab, range(1, n + 1))
back = np.isin(lab, 1 + np.where(size > (400 if keep else 40))[0])  # 腕や髪の間のすきまも抜く
al = 1 - np.clip((green / full - 0.08) / 0.8, 0, 1)
band = N.distance_transform_edt(~back) <= (4 if keep else 9999)
al = np.where(back, 0, np.where(band, al, 1))
rgb = a.copy()
soft = band & (al > 0) & (al < 1)
rgb[soft] = np.clip((a[soft] - bg * (1 - al[soft][:, None])) / np.maximum(al[soft][:, None], 0.15), 0, 255)
spill = band & (rgb[..., 1] > np.maximum(rgb[..., 0], rgb[..., 2]))
rgb[..., 1][spill] = np.maximum(rgb[..., 0], rgb[..., 2])[spill]  # ふちに うつった緑を消す
al[al < 0.06] = 0
rgb[al == 0] = 0
Image.fromarray(np.dstack([rgb, al * 255]).round().astype("uint8"), "RGBA").save(sys.argv[2])
