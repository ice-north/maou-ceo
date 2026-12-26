# 魔王城の絵を、いまある絵の色をかえて作る（ユーザーの絵がとどくまでの代わり）。使い方：godot/ で python3 tools/units/make_castle.py
from PIL import Image
def recolor(src, dst, fn):
    im = Image.open("art/%s.png" % src).convert("RGBA")
    px = im.load()
    for y in range(im.height):
        for x in range(im.width):
            r, g, b, a = px[x, y]
            if a:
                px[x, y] = fn((r + g + b) / 3 / 255, r, g, b, x / im.width, y / im.height) + (a,)
    im.save("art/%s.png" % dst)
def c(v): return max(0, min(255, int(v)))
def city(v, r, g, b, x, y):  # 首都 → 黒紫の石に、紫の明かり
    k = v ** 1.15
    if v < 0.11 and y < 0.8: return (c(70 + 60 * (1 - y)), 20, c(110 + 60 * (1 - y)))
    return (c(k * 215 + 16), c(k * 160 + 10), c(k * 250 + 26))
def stone(v, r, g, b, x, y):  # 塔の床と壁 → 赤い石。金のかざりは残す
    if r > 150 and r > b * 1.5: return (r, g, b)
    return (c(v * 330 + 14), c(v * 105 + 6), c(v * 135 + 14))
recolor("map_capital", "map_maou", city)
for n in ["room_floor", "iso_floor", "iso_face", "iso_top"]:
    recolor(n + "_tower", n + "_castle", stone)
for k in "01":  # 部屋のすみの かざりは、塔と同じ
    Image.open("art/iso_deco_tower%s.png" % k).save("art/iso_deco_castle%s.png" % k)
