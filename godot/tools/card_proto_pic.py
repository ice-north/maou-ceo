# 勘定科目の札の試作の絵（tools/card-proto.png）を作る。card_proto.gd の --board で書いた方眼を読む。
#   python3 godot/tools/card_proto_pic.py /tmp/cards.json tools/card-proto.png
import json, sys
from PIL import Image, ImageDraw, ImageFont
b = json.load(open(sys.argv[1])); out = sys.argv[2]
W = b["w"]; g = b["rows"]; cards = b["plan"]["cards"]; names = b["names"]
font = ImageFont.truetype('/home/claude/maou-ceo/godot/fonts/ShipporiMinchoB1-Bold.woff2', 22)
small = ImageFont.truetype('/home/claude/maou-ceo/godot/fonts/ShipporiMinchoB1-Bold.woff2', 15)
xs = [i % W for i, v in enumerate(g) if v]; ys = [i // W for i, v in enumerate(g) if v]
x0, x1, y0, y1 = min(xs)-1, max(xs)+1, min(ys)-1, max(ys)+1
C = 40; pad = 20; legend_w = 330
img = Image.new("RGB", ((x1-x0+1)*C + pad*2 + legend_w, (y1-y0+1)*C + pad*2 + 50), "#160f20")
d = ImageDraw.Draw(img)
d.text((pad, 10), "勘定科目の札の試作：「考えて3枚」の置き方（色のついたマスが札の効く範囲、3歩まで）", font=small, fill="#f3dca0")
col = {"path": "#3a2d4a", "entrance": "#5a8a5a", "boss": "#8a3a3a", "treasure": "#b8902a", "lair": "#6a3a7a", "converter": "#4a6a8a", "decor": "#4a5a7a", "bench": "#5a6a5a"}
lab = {"entrance": "入", "boss": "ボ", "treasure": "宝", "lair": "巣", "converter": "変", "decor": "飾", "bench": "休"}
cardcol = {"staff": (230, 90, 90), "supply": (230, 160, 70), "stock": (230, 210, 80), "guest": (90, 190, 230), "debt": (160, 160, 160)}
# 効く範囲（歩数3まで、床の上で幅優先）
nb = lambda i: [j for j in (i-1, i+1, i-W, i+W) if 0 <= j < len(g) and g[j]]
zone = {}
for k, kind in cards.items():
    k = int(k); dist = {k: 0}; q = [k]
    while q:
        c = q.pop(0)
        if dist[c] >= 3: continue
        for n in nb(c):
            if n not in dist: dist[n] = dist[c]+1; q.append(n)
    for c in dist: zone.setdefault(c, []).append(kind)
oy = 40
for i, v in enumerate(g):
    if not v: continue
    x, y = i % W - x0, i // W - y0
    r = (pad + x*C, oy + y*C, pad + x*C + C - 2, oy + y*C + C - 2)
    fill = col.get(v, "#3a2d4a")
    if i in zone:
        cc = cardcol[zone[i][0]]; base = tuple(int(fill[j:j+2], 16) for j in (1, 3, 5))
        fill = tuple(int(base[j]*0.55 + cc[j]*0.45) for j in range(3))
    d.rectangle(r, fill=fill)
    if v in lab: d.text((r[0]+9, r[1]+6), lab[v], font=font, fill="#f0e6d0")
for k, kind in cards.items():
    k = int(k); x, y = k % W - x0, k // W - y0
    r = (pad + x*C - 4, oy + y*C - 4, pad + x*C + C + 2, oy + y*C + C + 2)
    d.rounded_rectangle(r, 6, fill=cardcol[kind], outline="#ffffff", width=2)
    d.text((r[0]+12, r[1]+10), names[kind][0], font=font, fill="#1a1020")
lx = pad + (x1-x0+1)*C + 20; ly = oy
items = [("staff", "従業員：近くの魔物が強い"), ("supply", "消耗品：近くの魔物が少し強い"), ("stock", "在庫：宝が見えて楽しい"), ("guest", "客：立ち止まってひと休み"), ("debt", "負債：維持費↓ 警戒↑")]
for kind, t in items:
    d.rounded_rectangle((lx, ly, lx+30, ly+30), 5, fill=cardcol[kind], outline="#ffffff")
    d.text((lx+6, ly+3), names[kind][0], font=font, fill="#1a1020")
    d.text((lx+40, ly+6), t, font=small, fill="#e8dcc0")
    ly += 44
ly += 10
for t in ["入：入口　ボ：ボス　宝：宝箱", "巣：魔物の巣　変：魂変換器", "飾：かざり　休：休けい所"]:
    d.text((lx, ly), t, font=small, fill="#b9aacd"); ly += 24
img.save(out)
