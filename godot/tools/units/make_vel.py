# ヴェルの駒（ボスの絵）を、ヴァンパイアの動くシートから作る。ユーザーの絵（pose_vel）がとどくまでの代わり。
# 髪を紺色にして、2本の角をつける。使い方：python3 make_vel.py（godot/ で動かす）
from PIL import Image, ImageDraw
N = 96
src = Image.open("art/sheet_boss_vampire.png").convert("RGBA")
out = src.copy()
for row in range(3):
    for col in range(7):
        cell = src.crop((col * N, row * N, col * N + N, row * N + N))
        px = cell.load()
        box = cell.getchannel("A").point(lambda a: 255 if a > 120 else 0).getbbox()
        top, head = box[1], box[1] + 36
        # 髪：頭の高さの、暗くて色のない点
        hair = [(x, y) for y in range(top, head) for x in range(N) if px[x, y][3] > 120 and max(px[x, y][:3]) < 95 and max(px[x, y][:3]) - min(px[x, y][:3]) < 26]
        crown = [p for p in hair if p[1] < top + 14]
        x0, x1 = min(p[0] for p in crown), max(p[0] for p in crown)
        for x, y in hair:
            if y > top + 24 or x < x0 - 2 or x > x1 + 2:
                continue
            v = sum(px[x, y][:3]) / 3
            if v > 24:
                px[x, y] = (int(v * 0.8), int(v * 1.0), min(255, int(v * 1.6 + 12)), px[x, y][3])
        mid, half = (x0 + x1) / 2, (x1 - x0) / 2
        big = Image.new("RGBA", (N * 4, N * 4), (0, 0, 0, 0))
        dr = ImageDraw.Draw(big)
        spots = [(-1, 0.55), (1, 0.55)] if row < 2 else [(-1, 0.45), (-1, -0.15)]
        for side, off in spots:
            bx, by = mid + side * half * off, top + 6
            pts = [(bx - 3.2, by + 1), (bx + side * 4.4 - 2.2, by - 5), (bx + side * 3.2, by - 11.5), (bx + side * 5.6 + 1.6, by - 4.5), (bx + 3.2, by + 1.5)]
            p4 = [(a * 4, b * 4) for a, b in pts]
            dr.polygon(p4, fill=(38, 34, 46, 255))
            dr.line(p4 + [p4[0]], fill=(8, 7, 12, 255), width=4)
            dr.line([p4[1], p4[2]], fill=(120, 112, 140, 255), width=3)
        horns = big.resize((N, N), Image.LANCZOS)
        cell.alpha_composite(horns)
        out.paste(cell, (col * N, row * N))
out.save("art/sheet_boss_vel.png")
out.crop((0, 0, N, N)).resize((128, 128), Image.LANCZOS).save("art/unit_boss_vel.png")
