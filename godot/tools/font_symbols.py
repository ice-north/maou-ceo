#!/usr/bin/env python3
"""ゲームで使うフォントを作る：元のフォント（しっぽり明朝 B1 Bold）から使う字だけをぬき出し、
元にない記号（◁ ▷ ▶ ◀ ☰ ✓ ｜ ─）を描き足す。足りない字があると、パソコンの別のフォントに
置きかわって、形がそろわない（2026-12-30）。

使い方： python3 tools/font_symbols.py 元のフォント.ttf [足したい字…]
"""
import sys
from fontTools import subset
from fontTools.pens.ttGlyphPen import TTGlyphPen
from fontTools.ttLib import TTFont

OUT = "fonts/ShipporiMinchoB1-Bold.woff2"
SHAPES = {
    "▶": [[(200, 750), (850, 380), (200, 10)]],
    "◀": [[(800, 750), (800, 10), (150, 380)]],
    "▷": [[(200, 750), (850, 380), (200, 10)], [(255, 105), (738, 380), (255, 655)]],
    "◁": [[(800, 750), (800, 10), (150, 380)], [(745, 655), (262, 380), (745, 105)]],
    "☰": [[(120, y + 80), (880, y + 80), (880, y), (120, y)] for y in (590, 340, 90)],
    "✓": [[(130, 400), (210, 450), (400, 210), (800, 740), (870, 690), (410, 60), (375, 60)]],
    "｜": [[(470, 880), (530, 880), (530, -120), (470, -120)]],
    "─": [[(0, 410), (1000, 410), (1000, 350), (0, 350)]],
}

keep = set(TTFont(OUT).getBestCmap()) | set(map(ord, "".join(sys.argv[2:]) + "ⅠⅡⅢⅣ"))
opt = subset.Options()
opt.layout_features = ["*"]
font = TTFont(sys.argv[1])
sub = subset.Subsetter(opt)
sub.populate(unicodes=keep)
sub.subset(font)
order = font.getGlyphOrder()
for ch, parts in SHAPES.items():
    name = "sym%04X" % ord(ch)
    pen = TTGlyphPen(None)
    for part in parts:
        pen.moveTo(part[0])
        for p in part[1:]:
            pen.lineTo(p)
        pen.closePath()
    font["glyf"][name] = pen.glyph()
    font["hmtx"][name] = (1000, min(p[0] for part in parts for p in part))
    if "vmtx" in font:
        font["vmtx"][name] = (1000, 880 - max(p[1] for part in parts for p in part))
    for t in font["cmap"].tables:
        if t.isUnicode():
            t.cmap[ord(ch)] = name
font.flavor = "woff2"
font.save(OUT)
have = set(TTFont(OUT).getBestCmap())
print("字の数", len(have), "・元のフォントにない字", "".join(chr(c) for c in keep - have))
