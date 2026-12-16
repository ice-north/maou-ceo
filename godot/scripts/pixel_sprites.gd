extends RefCounted
# ドット絵（pixel-sprites.js の書き写し。いまは自作の宝 treasure だけ）。32×32ドットの方眼に形を置き、finish が光とかげ・ふちどりをつける。
# 1枚 = {w:32, h:32, px:[色の文字列 "#rrggbb" か null]}。JS と同じドットになる（tests/ui_test_sound.gd でくらべる）。

const S := 32
const OUT := "#1a1220"
const EYE := "#1a1220"
const WHITE := "#f8f8f0"
const GEMS := {"none": "#7d7686", "normal": "#8fb0c8", "silver": "#dfe3ee", "gold": "#e2b64a", "rainbow": "#c27ad6"}

static var memo := {}
static var textures := {}

static func js_round(x: float) -> int:
	return int(floor(x + 0.5))

static func blank() -> Dictionary:
	var px := []
	px.resize(S * S)
	px.fill(null)
	return {"w": S, "h": S, "px": px}

static func put(b: Dictionary, x: float, y: float, c) -> void:
	var xi := js_round(x)
	var yi := js_round(y)
	if xi >= 0 and yi >= 0 and xi < S and yi < S:
		b.px[yi * S + xi] = c

static func rect(b: Dictionary, x: float, y: float, w: int, h: int, c) -> void:
	for j in h:
		for i in w:
			put(b, x + i, y + j, c)

static func oval(b: Dictionary, cx: float, cy: float, rx: float, ry: float, c, clip := S) -> void:
	for y in S:
		if y > clip:
			break
		for x in S:
			var dx := (x + 0.5 - cx) / rx
			var dy := (y + 0.5 - cy) / ry
			if dx * dx + dy * dy <= 1:
				put(b, x, y, c)

static func tri(b: Dictionary, ax: float, ay: float, bx: float, by: float, cx: float, cy: float, c) -> void:
	for y in S:
		for x in S:
			var px := x + 0.5
			var py := y + 0.5
			var d1 := (px - bx) * (ay - by) - (ax - bx) * (py - by)
			var d2 := (px - cx) * (by - cy) - (bx - cx) * (py - cy)
			var d3 := (px - ax) * (cy - ay) - (cx - ax) * (py - ay)
			if not ((d1 < 0 or d2 < 0 or d3 < 0) and (d1 > 0 or d2 > 0 or d3 > 0)):
				put(b, x, y, c)

static func hex(r: int, g: int, bl: int) -> String:
	return "#%02x%02x%02x" % [r, g, bl]

static func shade(color: String, k: float) -> String:
	var n := color.substr(1).hex_to_int()
	var f := func(v: int) -> int: return clampi(js_round(v * k), 0, 255)
	return hex(f.call((n >> 16) & 255), f.call((n >> 8) & 255), f.call(n & 255))

static func mix(color: String, to: String, k: float) -> String:
	var a := color.substr(1).hex_to_int()
	var b := to.substr(1).hex_to_int()
	var f := func(sh: int) -> int: return js_round(((a >> sh) & 255) * (1 - k) + ((b >> sh) & 255) * k)
	return hex(f.call(16), f.call(8), f.call(0))

# 仕上げ（左上から光が当たる）：色のまとまりごとに左上を明るく・右下を暗く。ふちどりは右下が濃く左上がやわらかい
static func finish(b: Dictionary) -> Dictionary:
	var p: Array = b.px
	var at := func(x: int, y: int): return p[y * S + x] if x >= 0 and y >= 0 and x < S and y < S else null
	var next := p.duplicate()
	var count := {}
	for c in p:
		if c != null:
			count[c] = count.get(c, 0) + 1
	var tiny := func(c) -> bool: return c == EYE or c == WHITE or count.get(c, 0) < 8
	for y in S:
		for x in S:
			var c = p[y * S + x]
			if c == null or tiny.call(c):
				continue
			var same := func(dx: int, dy: int) -> bool:
				var n = at.call(x + dx, y + dy)
				return n == c or (n != null and tiny.call(n))
			var empty := func(dx: int, dy: int) -> bool: return at.call(x + dx, y + dy) == null
			if not same.call(1, 0) or not same.call(0, 1):
				next[y * S + x] = mix(shade(c, 0.7), "#2a1838", 0.18)
			elif not same.call(-1, 0) or not same.call(0, -1):
				next[y * S + x] = mix(c, "#fff6dc", 0.24)
			elif empty.call(2, 0) or empty.call(0, 2):
				next[y * S + x] = shade(c, 0.87)
	var out := next.duplicate()
	for y in S:
		for x in S:
			if next[y * S + x] != null:
				continue
			var right = at.call(x + 1, y)
			var down = at.call(x, y + 1)
			var left = at.call(x - 1, y)
			var up = at.call(x, y - 1)
			if right == null and down == null and left == null and up == null:
				continue
			out[y * S + x] = OUT if left != null or up != null else mix(shade(right if right != null else down, 0.42), OUT, 0.35)
	b.px = out
	return b

# 自作の宝（製作部）：形（ring・sword・staff・crown）、本体の色、こめた魂の宝石の色。向きはない1枚
static func treasure(shape: String, metal: String, soul: String) -> Dictionary:
	var key := "treasure|%s|%s|%s" % [shape, metal, soul]
	if memo.has(key):
		return memo[key]
	var b := blank()
	var gem: String = GEMS.get(soul, GEMS.none)
	var dark := shade(metal, 0.72)
	var steel := "#b9bcc8"
	var wood := "#6e4d33"
	var jewel := func(cx: float, cy: float, r: float) -> void:
		oval(b, cx, cy, r, r, gem)
		if r >= 2.5:
			put(b, cx - 1, cy - 1, WHITE)
		if soul == "rainbow":
			put(b, cx + 1, cy, "#6fc0d8")
			put(b, cx, cy + 1, "#e0c060")
			put(b, cx - 1, cy + 1, "#d86a6a")
	if shape == "ring":
		oval(b, 16, 20, 10, 8, metal)
		oval(b, 16, 20, 6.5, 4.6, null)
		rect(b, 12, 9, 8, 4, dark)
		tri(b, 11, 9, 21, 9, 16, 4, metal)
		jewel.call(16, 9, 3.6)
	elif shape == "sword":
		for i in 17:
			rect(b, 9 + i, 21 - i, 3, 3, steel)
		put(b, 26, 4, steel)
		put(b, 27, 3, steel)
		for i in 15:
			put(b, 11 + i, 21 - i, "#e6e8ef")
		for i in range(-4, 5):
			rect(b, 9 + i, 19 + i, 2, 2, metal)
		rect(b, 5, 24, 4, 4, wood)
		rect(b, 3, 26, 3, 3, wood)
		jewel.call(4, 28, 2.6)
	elif shape == "staff":
		for i in 20:
			rect(b, 8 + js_round(i * 0.55), 29 - i, 3, 2, wood)
		oval(b, 20, 9, 6.5, 6.5, metal)
		oval(b, 20, 9, 4.2, 4.2, null)
		rect(b, 17, 13, 6, 3, dark)
		jewel.call(20, 9, 4)
	else:
		rect(b, 5, 18, 22, 7, metal)
		rect(b, 5, 24, 22, 2, dark)
		tri(b, 5, 19, 11, 19, 6, 8, metal)
		tri(b, 12, 19, 20, 19, 16, 5, metal)
		tri(b, 21, 19, 27, 19, 26, 8, metal)
		oval(b, 6, 8, 1.8, 1.8, gem)
		oval(b, 26, 8, 1.8, 1.8, gem)
		oval(b, 16, 5, 2, 2, gem)
		jewel.call(16, 21, 3)
		oval(b, 9, 21, 1.6, 1.6, gem)
		oval(b, 23, 21, 1.6, 1.6, gem)
	var out := finish(b)
	memo[key] = out
	return out

# 1枚を絵にする（ぼかさずに拡大して出す）
static func texture(fr: Dictionary) -> ImageTexture:
	if textures.has(fr):
		return textures[fr]
	var img := Image.create(S, S, false, Image.FORMAT_RGBA8)
	for i in S * S:
		var c = fr.px[i]
		if c != null:
			img.set_pixel(i % S, i / S, Color(c))
	var t := ImageTexture.create_from_image(img)
	textures[fr] = t
	return t
