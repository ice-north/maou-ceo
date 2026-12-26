# 人間のお金（ゴールド）のアイコン：王冠の金貨。魔貨（角のある銅色のコイン）と見分けがつくよう、明るい黄色にする
import sys
from PIL import Image, ImageDraw
K = 8
def ellipse(d, cx, cy, rx, ry, c): d.ellipse([(cx-rx)*K, (cy-ry)*K, (cx+rx)*K, (cy+ry)*K], fill=c)
im = Image.new("RGBA", (64*K, 64*K), (0, 0, 0, 0)); d = ImageDraw.Draw(im)
ellipse(d, 32, 34, 28, 28, "#2a1806")          # ふち（影）
ellipse(d, 32, 34, 26, 26, "#a86a10")          # 厚み
ellipse(d, 32, 31, 26, 26, "#2a1806")
ellipse(d, 32, 31, 24.5, 24.5, "#ffe27a")      # 上の面
ellipse(d, 33, 32.5, 23.5, 23.5, "#f0b429")
ellipse(d, 32, 31, 19.5, 19.5, "#c98712")      # 内がわの輪
ellipse(d, 32.5, 32, 18.5, 18.5, "#f7c948")
def crown(dx, dy, c):
    p = [(20,40),(18,24),(26,31),(32,19),(38,31),(46,24),(44,40)]
    d.polygon([((x+dx)*K, (y+dy)*K) for x, y in p], fill=c)
    for x, y in [(18,23),(32,18),(46,23)]: ellipse(d, x+dx, y+dy, 2.4, 2.4, c)
crown(0.8, 1.2, "#fff0ac"); crown(0, 0, "#7a4508")
d.rectangle([21*K, 36*K, 43*K, 37.5*K], fill="#f7c948")
im.resize((64, 64), Image.LANCZOS).save(sys.argv[1])
