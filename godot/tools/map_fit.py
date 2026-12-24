#!/usr/bin/env python3
"""地図にのせる絵（512×512の透明PNG）を、余白を切って、足もとと大きさを前からある絵にそろえる（384×384）。
使い方： python3 godot/tools/map_fit.py godot/art/map_town_port.png …（もう そろえた絵は、そのまま）"""
import sys
from PIL import Image
for f in sys.argv[1:]:
    im = Image.open(f).convert("RGBA")
    if im.size == (384, 384):
        continue
    im = im.crop(im.getchannel("A").point(lambda v: 255 if v > 40 else 0).getbbox())
    k = min(354 / im.width, 360 / im.height)
    im = im.convert("RGBa").resize((round(im.width * k), round(im.height * k)), Image.LANCZOS).convert("RGBA")
    out = Image.new("RGBA", (384, 384))
    out.paste(im, ((384 - im.width) // 2, 374 - im.height), im)
    out.save(f, optimize=True)
