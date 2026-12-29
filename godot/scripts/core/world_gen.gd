extends RefCounted
# 世界地図の地形づくり（world-gen.js の書き写し、DOMなし）。種(seed)から高さと湿り気の場を作り、
# 陸の形（海岸線）・地形を決める。同じ種なら JS と同じ地図になる（tests/month_compare.gd で確かめる）。
# 川（rivers）は絵を描くときだけ使うので、画面を移すときに書き写す。

const STEP := 12 # 海岸線をとる方眼の細かさ
const M := preload("res://scripts/core/js_math.gd")

static func imul(a: int, b: int) -> int:
	# 32ビットのかけ算の下32ビット（Math.imul と同じ）。どの途中の値も 2^48 をこえない
	a &= 0xFFFFFFFF
	b &= 0xFFFFFFFF
	return (a * (b & 0xFFFF) + (((a * (b >> 16)) & 0xFFFF) << 16)) & 0xFFFFFFFF

static func js_hypot(a: float, b: float) -> float:
	return M.js_hypot(a, b)

static func js_round(x: float) -> float:
	return floor(x + 0.5)

static func hash3(ix: int, iy: int, seed: int) -> float:
	# imul(ix, 374761393) ^ imul(iy, 668265263) ^ imul(seed, 1442695041) を、関数を呼ばずに書いたもの（たくさん呼ばれるので速くする）
	var a := ix & 0xFFFFFFFF
	var b := iy & 0xFFFFFFFF
	var c := seed & 0xFFFFFFFF
	var h := ((a * 0x67b1 + (((a * 0x1656) & 0xFFFF) << 16)) ^ (b * 0xeb2f + (((b * 0x27d4) & 0xFFFF) << 16)) ^ (c * 0xc781 + (((c * 0x55fd) & 0xFFFF) << 16))) & 0xFFFFFFFF
	h = h ^ (h >> 13)
	h = (h * 0x9f61 + (((h * 0x4bf1) & 0xFFFF) << 16)) & 0xFFFFFFFF  # imul(h, 1274126177)
	return float(h ^ (h >> 16)) / 4294967296.0

static func valueNoise(x: float, y: float, seed: int) -> float:
	var fx0 := floorf(x)
	var fy0 := floorf(y)
	var ix := int(fx0)
	var iy := int(fy0)
	var fx := x - fx0
	var fy := y - fy0
	var u := fx * fx * (3 - 2 * fx)
	var v := fy * fy * (3 - 2 * fy)
	var a := hash3(ix, iy, seed)
	var b := hash3(ix + 1, iy, seed)
	var c := hash3(ix, iy + 1, seed)
	var d := hash3(ix + 1, iy + 1, seed)
	return (a + (b - a) * u + (c - a) * v + (a - b - c + d) * u * v) * 2 - 1

# valueNoise を octaves 回 重ねる。世界づくりと地図の絵で何百万回も通るので、valueNoise と hash3 を呼ばずに中に書く（答えは同じ）
static func fbm(x: float, y: float, seed: int, octaves := 5) -> float:
	var sum := 0.0
	var amp := 0.5
	var freq := 1.0
	var norm := 0.0
	var h := 0
	for i in octaves:
		var px := x * freq
		var py := y * freq
		var fx := floorf(px)
		var fy := floorf(py)
		var ix := int(fx)
		var iy := int(fy)
		fx = px - fx
		fy = py - fy
		var u := fx * fx * (3 - 2 * fx)
		var v := fy * fy * (3 - 2 * fy)
		var k := ix & 0xFFFFFFFF
		var xa := (k * 0x67b1 + (((k * 0x1656) & 0xFFFF) << 16)) & 0xFFFFFFFF
		k = (ix + 1) & 0xFFFFFFFF
		var xb := (k * 0x67b1 + (((k * 0x1656) & 0xFFFF) << 16)) & 0xFFFFFFFF
		k = iy & 0xFFFFFFFF
		var ya := (k * 0xeb2f + (((k * 0x27d4) & 0xFFFF) << 16)) & 0xFFFFFFFF
		k = (iy + 1) & 0xFFFFFFFF
		var yb := (k * 0xeb2f + (((k * 0x27d4) & 0xFFFF) << 16)) & 0xFFFFFFFF
		k = (seed + i * 101) & 0xFFFFFFFF
		var sc := (k * 0xc781 + (((k * 0x55fd) & 0xFFFF) << 16)) & 0xFFFFFFFF
		h = xa ^ ya ^ sc
		h ^= h >> 13
		h = (h * 0x9f61 + (((h * 0x4bf1) & 0xFFFF) << 16)) & 0xFFFFFFFF
		var a := float(h ^ (h >> 16)) / 4294967296.0
		h = xb ^ ya ^ sc
		h ^= h >> 13
		h = (h * 0x9f61 + (((h * 0x4bf1) & 0xFFFF) << 16)) & 0xFFFFFFFF
		var b := float(h ^ (h >> 16)) / 4294967296.0
		h = xa ^ yb ^ sc
		h ^= h >> 13
		h = (h * 0x9f61 + (((h * 0x4bf1) & 0xFFFF) << 16)) & 0xFFFFFFFF
		var c := float(h ^ (h >> 16)) / 4294967296.0
		h = xb ^ yb ^ sc
		h ^= h >> 13
		h = (h * 0x9f61 + (((h * 0x4bf1) & 0xFFFF) << 16)) & 0xFFFFFFFF
		var d := float(h ^ (h >> 16)) / 4294967296.0
		sum += ((a + (b - a) * u + (c - a) * v + (a - b - c + d) * u * v) * 2 - 1) * amp
		norm += amp
		amp *= 0.5
		freq *= 2.03
	return sum / norm

# mulberry32（JS の rng と同じ）
class Rand:
	var value: int
	func _init(seed: int) -> void:
		value = seed & 0xFFFFFFFF
	func next() -> float:
		value = (value + 0x6D2B79F5) & 0xFFFFFFFF
		var t := value
		t = mul(t ^ (t >> 15), t | 1)
		t = (t ^ ((t + mul(t ^ (t >> 7), t | 61)) & 0xFFFFFFFF)) & 0xFFFFFFFF
		return float((t ^ (t >> 14)) & 0xFFFFFFFF) / 4294967296.0
	static func mul(a: int, b: int) -> int:
		a &= 0xFFFFFFFF
		b &= 0xFFFFFFFF
		return ((a & 0xFFFF) * (b & 0xFFFF) + ((((a >> 16) * (b & 0xFFFF) + (a & 0xFFFF) * (b >> 16)) & 0xFFFF) << 16)) & 0xFFFFFFFF

# 世界は外がわに広い。まん中の「最初の土地」（HOME_W×HOME_H。むかしの地図と同じ大きさ）だけが、はじめは見えている。
# まわりの「外の土地」は雲の下にあり、売上が届くと開く（game_core.gd の openFrontier）。
# 最初の土地と外の土地のあいだは、かならず海（elevation の moat）。
const HOME_W := 2400
const HOME_H := 1400

static func home(W: int, H: int) -> Rect2:
	return Rect2((W - HOME_W) / 2, (H - HOME_H) / 2, HOME_W, HOME_H)

# 点から最初の土地のふちまでのきょり（内でも外でも正）
static func home_margin(x: float, y: float, W: int, H: int) -> float:
	var r := home(W, H)
	var x0 := r.position.x
	var y0 := r.position.y
	var x1 := r.end.x
	var y1 := r.end.y
	if x >= x0 and x <= x1 and y >= y0 and y <= y1:
		return minf(minf(x - x0, x1 - x), minf(y - y0, y1 - y))
	var dx := maxf(maxf(x0 - x, 0), x - x1)
	var dy := maxf(maxf(y0 - y, 0), y - y1)
	return js_hypot(dx, dy)

# 大陸の中心と大きさ。最初の土地に大陸3つと島5つ、外の土地に大陸6つと島14（外の大陸は最初の土地の大陸より大きい。ユーザー指示：外の世界のほうを広く）
const HOME_SIZES := [[560, 380], [460, 320], [340, 240]]
const OUTER_SIZES := [[680, 440], [640, 420], [600, 400], [560, 380], [520, 360], [480, 330]]
const HOME_ISLES := 5
# 最初の土地の大陸どうしの近さ（きょり÷半径の和。1で ふちがふれる。小さいほど深く重なる）
const HOME_TOUCH := 0.78
const OUTER_ISLES := 14
# 最初の土地の大陸を、枠のまん中へ寄せる。枠の近くにできると、海岸が枠の線でまっすぐ切れて、島が四角く見える（ユーザー指示 2026-12-28）
const HOME_INSET := 150.0  # 枠から、大陸のふちまであける広さ
static func _center_home(blobs: Array, hr: Rect2) -> void:
	var lo := Vector2(INF, INF)
	var hi := -lo
	var half: Array = []  # 大陸ごとの、よことたての半分の長さ（かたむきも入れて）
	for b in blobs:
		var c := M.js_cos(b.angle)
		var s := M.js_sin(b.angle)
		var h := Vector2(js_hypot(b.rx * c, b.ry * s), js_hypot(b.rx * s, b.ry * c))
		half.append(h)
		lo = Vector2(minf(lo.x, b.x - h.x), minf(lo.y, b.y - h.y))
		hi = Vector2(maxf(hi.x, b.x + h.x), maxf(hi.y, b.y + h.y))
	var mid := hr.get_center()
	var room := hr.size / 2 - Vector2(HOME_INSET, HOME_INSET)
	for i in blobs.size():
		var b: Dictionary = blobs[i]
		var rx := maxf(0.0, room.x - half[i].x)
		var ry := maxf(0.0, room.y - half[i].y)
		b.x = mid.x + clampf(b.x - (lo.x + hi.x) / 2, -rx, rx)
		b.y = mid.y + clampf(b.y - (lo.y + hi.y) / 2, -ry, ry)

# 世界の形の作り方の番号（state.map.shape）。1＝2026-12-27 まで（枠の近くにも大陸ができた）、2＝まん中へ寄せる。
# 前のセーブは島の形を中に持っているので、山や森も前の作り方のまま計算する（そろえないと、街が沼や海に入る）
const SHAPE := 2
static var old_shapes := {}  # 作り方が1の種
static func use_shape(seed: int, shape: int) -> void:
	if (shape == 1) == old_shapes.has(seed):
		return
	if shape == 1:
		old_shapes[seed] = true
	else:
		old_shapes.erase(seed)
	plans = {}
	_last_plan_key = ""
	_last_w = -1

static var plans := {}
static var _last_plan_key := ""
static var _last_plan: Dictionary
static var _last_seed := 0
static var _last_w := -1
static var _last_h := -1
static func plan(seed: int, W: int, H: int) -> Dictionary:
	# 同じ種・大きさが続くときは、文字を作らずに すぐ返す（高さを何十万回もはかるので）
	if seed == _last_seed and W == _last_w and H == _last_h:
		return _last_plan
	var key := "%d|%d|%d" % [seed, W, H]
	if key == _last_plan_key:
		_last_seed = seed
		_last_w = W
		_last_h = H
		return _last_plan
	if plans.has(key):
		_last_plan_key = key
		_last_plan = plans[key]
		_last_seed = seed
		_last_w = W
		_last_h = H
		return _last_plan
	var r := Rand.new(seed ^ 0x5bd1e995)
	var hr := home(W, H)
	var hx := hr.position.x
	var hy := hr.position.y
	var blobs: Array = []
	var old := old_shapes.has(seed)
	var place := func(sz: Array, outer: bool) -> void:
		var rx: float = sz[0]
		var ry: float = sz[1]
		var best = null
		for t in 40:
			var cx: float
			var cy: float
			if outer:
				cx = 260 + r.next() * (W - 520)
				cy = 220 + r.next() * (H - 440)
				# 外の土地の大陸は、まん中が最初の土地と世界のふちから十分はなれた所だけ
				if hr.has_point(Vector2(cx, cy)) or home_margin(cx, cy, W, H) < ry * 0.95 + 40 or minf(minf(cx, cy), minf(W - cx, H - cy)) < ry * 0.95 + 60:
					continue
			else:
				cx = hx + 300 + r.next() * (HOME_W - 600)
				cy = hy + 260 + r.next() * (HOME_H - 520)
			var gap := INF
			for b in blobs:
				gap = minf(gap, js_hypot((b.x - cx) / (b.rx + rx), (b.y - cy) / (b.ry + ry)))
			if not outer and not blobs.is_empty():
				# 最初の土地の大陸は、前の大陸に重なるように置く（陸つづきにする。ユーザー指示）。HOME_TOUCH に近いほどよい
				var score := -absf(gap - HOME_TOUCH)
				if best == null or score > best.score:
					best = {"x": cx, "y": cy, "gap": gap, "score": score}
				continue
			if best == null or gap > best.gap:
				best = {"x": cx, "y": cy, "gap": gap}
		if best == null:
			return
		var k := 0.85 + r.next() * 0.3
		var angle := r.next() * PI
		if outer:
			# 外の土地の大陸は、細い海の帯に沿って長くのびる向き（左右の帯ではたて、上下の帯ではよこ）
			var side := absf(best.x - hr.get_center().x) / hr.size.x > absf(best.y - hr.get_center().y) / hr.size.y
			angle = (PI / 2 if side else 0.0) + (angle - PI / 2) * 0.2
		elif not old:
			angle = (angle - PI / 2) * 0.5  # 最初の土地は横長なので、大陸も横向きに近く（たてに長いと、枠に切られる）
		blobs.append({"x": best.x, "y": best.y, "rx": rx * k, "ry": ry * k, "angle": angle, "weight": 1.0, "home": not outer})
	for sz in HOME_SIZES:
		place.call(sz, false)
	if not old:
		_center_home(blobs, hr)
	for sz in OUTER_SIZES:
		place.call(sz, true)
	var isle := func(outer: bool) -> void:
		for t in 60:
			var rx2: float = 45 + r.next() * 70
			var bx: float
			var by: float
			if outer:
				bx = 140 + r.next() * (W - 280)
				by = 130 + r.next() * (H - 260)
				if hr.has_point(Vector2(bx, by)) or home_margin(bx, by, W, H) < rx2 + 60:
					continue
			else:
				# 最初の土地の島は、大陸のふちにくっつけて岬にする（陸つづき）
				var homes: Array = blobs.filter(func(b): return b.get("home", false))
				var hb: Dictionary = homes[int(r.next() * homes.size()) % homes.size()]
				var a := r.next() * TAU
				bx = hb.x + M.js_cos(a) * hb.rx * 0.85
				by = hb.y + M.js_sin(a) * hb.ry * 0.85
				if not (Rect2(hx + 120, hy + 110, HOME_W - 240, HOME_H - 220) if old else hr.grow(-(rx2 + 90))).has_point(Vector2(bx, by)):
					continue
			var ry2: float = rx2 * (0.6 + r.next() * 0.4)
			blobs.append({"x": bx, "y": by, "rx": rx2, "ry": ry2, "angle": r.next() * PI, "weight": 0.75})
			return
	for i in HOME_ISLES:
		isle.call(false)
	for i in OUTER_ISLES:
		isle.call(true)
	# 速く読むために、角度の cos・sin と、いちばん長い半径を先に計算しておく（同じ値になる）
	for b in blobs:
		b.c = M.js_cos(b.angle)
		b.s = M.js_sin(b.angle)
		b.rmax = maxf(b.rx, b.ry)
	var p := {"blobs": blobs, "seed": seed}
	plans[key] = p
	if plans.size() > 8:
		plans.erase(plans.keys()[0])
	_last_plan_key = key
	_last_plan = p
	_last_seed = seed
	_last_w = W
	_last_h = H
	return p

# ゆがみ（wx, wy）で点が動くのは、いちばん遠くて WARP_MAX まで
const WARP_MAX := 160.0
# 何十万回も呼ぶので、きょりは js_hypot でなく sqrt で出す（sqrt はどの機械でも同じ答え）。
# 高さ：0より上が陸。世界のふちと、最初の土地のふちに近いほど海になる。
# exact が false のときは、どの大陸・島からも遠い深い海を、ゆがみや細かいでこぼこを計算せずに「海」と返す
# （その点のとなりも かならず海なので、海岸線は exact と同じになる。lands だけが使う）
static func elevation(x: float, y: float, seed: int, W: int, H: int, exact := true) -> float:
	var p := plan(seed, W, H)
	var margin := minf(minf(x, y), minf(W - x, H - y))
	var edge := minf(1, maxf(0, (margin - 30) / 110))
	# 最初の土地のふち：まっすぐな海岸にならないよう、きょりを少しゆらす
	var hm := home_margin(x, y, W, H)
	if hm < 200:
		hm += fbm(x / 90, y / 90, seed + 61, 2) * 40
	edge = minf(edge, minf(1, maxf(0, (hm - 30) / 110)))
	if not exact:
		if edge <= 0:
			return -0.6
		var top := -INF
		for b in p.blobs:
			var bx: float = x - b.x
			var by: float = y - b.y
			var bound: float = (1 - (sqrt(bx * bx + by * by) - WARP_MAX) / b.rmax) * b.weight
			top = maxf(top, bound)
		if top < -0.65:
			return (top * 0.95 - 0.28) * edge - (1 - edge) * 0.6
	var wx := x + fbm(x / 260, y / 260, seed + 11, 3) * 110
	var wy := y + fbm(x / 260 + 40, y / 260 + 40, seed + 17, 3) * 110
	var first := -1.0
	var second := -1.0
	var isle := -1.0
	var first_home := false
	var second_home := false
	for b in p.blobs:
		var dx: float = wx - b.x
		var dy: float = wy - b.y
		# m は (1 - きょり/いちばん長い半径)×weight より大きくならない。結果を変えられない遠い大陸・島は、計算をとばす（同じ値になる）
		var t: float = isle if b.weight < 1 else (second if second >= -0.3 else minf(first, -0.3))
		var reach: float = b.rmax * (1 - t / b.weight)
		if reach > 0 and dx * dx + dy * dy > reach * reach:
			continue
		var c: float = b.c
		var s: float = b.s
		var u: float = (dx * c + dy * s) / b.rx
		var v: float = (-dx * s + dy * c) / b.ry
		var m: float = (1 - sqrt(u * u + v * v)) * b.weight
		if b.weight < 1:
			isle = maxf(isle, m)
		elif m > first:
			second = first
			second_home = first_home
			first = m
			first_home = b.get("home", false)
		elif m > second:
			second = m
			second_home = b.get("home", false)
	# 大陸どうしのあいだは海の帯になる。最初の土地の大陸どうしは、帯を作らず陸つづき
	var mask := maxf(first - (0.0 if first_home and second_home else maxf(0, second + 0.3) * 2.2), isle)
	var detail := fbm(x / 150, y / 150, seed + 3, 5)
	return (mask * 0.95 + detail * 0.32 + 0.04) * edge - (1 - edge) * 0.6

# 山なみ（尾根のような細長い高まり）
static func ridge(x: float, y: float, seed: int) -> float:
	var n := 1 - absf(fbm(x / 230, y / 230, seed + 29, 4))
	return n * n

static func moisture(x: float, y: float, seed: int) -> float:
	return fbm(x / 210, y / 210, seed + 47, 4)

# 陸の上の地形：海辺は別に決める。山・湿地・森・平地
static func landTerrain(x: float, y: float, seed: int, W: int, H: int) -> String:
	return classify(elevation(x, y, seed, W, H), x, y, seed)

static func classify(e: float, x: float, y: float, seed: int) -> String:
	var r := ridge(x, y, seed)
	var m := moisture(x, y, seed)
	if r * 0.75 + e * 0.55 > 0.93:
		return "mountain"
	if e < 0.34 and m > 0.06:
		return "swamp"
	if m > -0.06 + e * 0.15:
		return "forest"
	return "plains"

# 方眼の高さ → 海岸線（つながった輪）。marching squares で、陸を同じ側に見て回る
static func contours(values: PackedFloat32Array, cols: int, rows: int, step: int) -> Array:
	var segs := {}
	for j in rows - 1:
		for i in cols - 1:
			var corners := [[i, j], [i + 1, j], [i + 1, j + 1], [i, j + 1]]
			var land := []
			var n_land := 0
			for c in corners:
				var l: bool = values[c[1] * cols + c[0]] > 0
				land.append(l)
				if l:
					n_land += 1
			if n_land == 4 or n_land == 0:
				continue
			var keys := ["h%d,%d" % [i, j], "v%d,%d" % [i + 1, j], "h%d,%d" % [i, j + 1], "v%d,%d" % [i, j]]
			var cross: Array = []
			for k in 4:
				var n := (k + 1) % 4
				if land[k] != land[n]:
					var a: float = values[corners[k][1] * cols + corners[k][0]]
					var b: float = values[corners[n][1] * cols + corners[n][0]]
					var t := a / (a - b)
					cross.append({"key": keys[k], "x": (corners[k][0] + (corners[n][0] - corners[k][0]) * t) * step, "y": (corners[k][1] + (corners[n][1] - corners[k][1]) * t) * step, "enter": not land[k]})
			var pairs: Array
			if cross.size() == 2:
				pairs = [[cross[0], cross[1]] if cross[0].enter else [cross[1], cross[0]]]
			else:
				var center: bool = (float(values[j * cols + i]) + values[j * cols + i + 1] + values[(j + 1) * cols + i + 1] + values[(j + 1) * cols + i]) / 4 > 0
				var c0: Dictionary = cross[0]
				var c1: Dictionary = cross[1]
				var c2: Dictionary = cross[2]
				var c3: Dictionary = cross[3]
				pairs = [[c0, c3], [c2, c1]] if center == c0.enter else [[c0, c1], [c2, c3]]
				for q in pairs.size():
					if not pairs[q][0].enter:
						pairs[q] = [pairs[q][1], pairs[q][0]]
			for pr in pairs:
				segs[pr[0].key] = {"from": pr[0], "to": pr[1].key}
	var loops: Array = []
	while segs.size():
		var key = segs.keys()[0]
		var loop: Array = []
		while segs.has(key):
			var s: Dictionary = segs[key]
			segs.erase(key)
			loop.append({"x": s.from.x, "y": s.from.y})
			key = s.to
		if loop.size() >= 3:
			loops.append(loop)
	return loops

static func area(poly: Array) -> float:
	var a := 0.0
	var j := poly.size() - 1
	for i in poly.size():
		a += (poly[j].x * poly[i].y - poly[i].x * poly[j].y)
		j = i
	return a / 2

static func _dp(pts: Array, eps: float) -> Array:
	if pts.size() < 3:
		return pts
	var a: Dictionary = pts[0]
	var b: Dictionary = pts[pts.size() - 1]
	var len := js_hypot(b.x - a.x, b.y - a.y)
	if len == 0.0:
		len = 1.0
	var idx := 0
	var mx := 0.0
	for i in range(1, pts.size() - 1):
		var d := absf((b.x - a.x) * (a.y - pts[i].y) - (a.x - pts[i].x) * (b.y - a.y)) / len
		if d > mx:
			mx = d
			idx = i
	if mx <= eps:
		return [a, b]
	var left := _dp(pts.slice(0, idx + 1), eps)
	return left.slice(0, left.size() - 1) + _dp(pts.slice(idx), eps)

static func simplify(points: Array, eps: float) -> Array:
	# 輪を2つに分けて Douglas-Peucker
	var p0: Dictionary = points[0]
	var far := 0
	for i in points.size():
		if js_hypot(points[i].x - p0.x, points[i].y - p0.y) > js_hypot(points[far].x - p0.x, points[far].y - p0.y):
			far = i
	var first := _dp(points.slice(0, far + 1), eps)
	var second := _dp(points.slice(far) + [p0], eps)
	return first.slice(0, first.size() - 1) + second.slice(0, second.size() - 1)

static var stop := false  # 裏の世界づくりをやめる合図（つづきから遊ぶときに待たせない）
# 陸の形（多角形の配列）。湖（穴）と小さすぎる島は除く
static func lands(seed: int, W: int, H: int) -> Array:
	var cols := W / STEP + 1
	var rows := H / STEP + 1
	var values := PackedFloat32Array()
	values.resize(cols * rows)
	# 速くするため、まず4つおきの点（48ごと）だけ高さをはかり、次に2つおき（24ごと）、最後にぜんぶ（12ごと）とこまかくする。
	# あいだの点は、まわりの4点がどれも海岸から遠い（同じ側で、0から near 以上はなれている）ときだけ平均でうめ、
	# 海岸に近い所だけ はかる。種が同じなら、いつも同じ形になる
	var done := PackedByteArray()
	done.resize(cols * rows)
	var at := func(i: int, j: int) -> void:
		var k := j * cols + i
		if done[k]:
			return
		done[k] = 1
		if i == 0 or j == 0 or i == cols - 1 or j == rows - 1:
			values[k] = -1.0
			return
		var v := elevation(i * STEP, j * STEP, seed, W, H, false)
		values[k] = -1e-6 if absf(v) < 1e-6 else v
	for j in range(0, rows, 4):
		if stop:
			return []
		for i in range(0, cols, 4):
			at.call(i, j)
	for level in [[2, 0.45], [1, 0.22]]:
		var st: int = level[0]
		var near: float = level[1]
		var big := st * 2
		for j in range(0, rows, st):
			if stop:
				return []
			for i in range(0, cols, st):
				if done[j * cols + i]:
					continue
				var i0 := i - (i % big)
				var j0 := j - (j % big)
				var i1 := i0 + big
				var j1 := j0 + big
				if i1 > (cols - 1) - ((cols - 1) % big) or j1 > (rows - 1) - ((rows - 1) % big):
					at.call(i, j)
					continue
				var a := values[j0 * cols + i0]
				var b := values[j0 * cols + i1]
				var c := values[j1 * cols + i0]
				var d := values[j1 * cols + i1]
				var lo := minf(minf(a, b), minf(c, d))
				var hi := maxf(maxf(a, b), maxf(c, d))
				if (lo > near or hi < -near) and i > 0 and j > 0 and i < cols - 1 and j < rows - 1:
					done[j * cols + i] = 1
					values[j * cols + i] = (a + b + c + d) / 4
				else:
					at.call(i, j)
	for j in rows:
		var row := j * cols
		for i in cols:
			if not done[row + i]:
				at.call(i, j)
	if stop:
		return []
	var loops := contours(values, cols, rows, STEP)
	if loops.is_empty():
		return []
	var areas: Array = loops.map(func(l): return area(l))
	var big := 0
	for i in loops.size():
		if absf(areas[i]) > absf(areas[big]):
			big = i
	var sign := signf(areas[big])
	var keep: Array = []
	for i in loops.size():
		if signf(areas[i]) == sign and absf(areas[i]) > 2600:
			keep.append(i)
	keep.sort_custom(func(a, b):
		var aa: float = absf(areas[a])
		var ab: float = absf(areas[b])
		return aa > ab if aa != ab else a < b)
	var out: Array = []
	for i in keep.slice(0, 60):
		var l: Array = loops[i]
		var eps := 2.5
		var pts := simplify(l, eps)
		while pts.size() > 900:
			eps *= 1.5
			pts = simplify(l, eps)
		if pts.size() >= 3:
			out.append(pts.map(func(p): return {"x": js_round(p.x * 10) / 10, "y": js_round(p.y * 10) / 10}))
	return out

# 川（地図を描くときだけ使う。高い所から低い方へ、海か ほかの川に着くまで）
static func rivers(seed: int, W: int, H: int, is_land: Callable) -> Array:
	var r := Rand.new(seed ^ 0x2545f491)
	var result: Array = []
	var starts: Array = []
	var t := 0
	while t < 900 and starts.size() < 60:
		var p := Vector2(80 + r.next() * (W - 160), 80 + r.next() * (H - 160))
		t += 1
		if not is_land.call(p):
			continue
		var e := elevation(p.x, p.y, seed, W, H) + ridge(p.x, p.y, seed) * 0.35
		if e > 0.62:
			starts.append(p)
	var near := func(a: Vector2, list: Array, d: float) -> bool:
		for riv in list:
			for q in riv:
				if js_hypot(q.x - a.x, q.y - a.y) < d:
					return true
		return false
	for s in starts:
		if result.size() >= 14 or near.call(s, result, 110):
			continue
		var path: Array = [s]
		var p: Vector2 = s
		var ok := false
		var prev_angle = null
		for k in 220:
			var here := elevation(p.x, p.y, seed, W, H)
			var best = null
			for a in 16:
				var ang := (a / 16.0) * PI * 2
				if prev_angle != null and M.js_cos(ang - prev_angle) < 0.2:
					continue
				var q := Vector2(p.x + M.js_cos(ang) * 14, p.y + M.js_sin(ang) * 14)
				var e := elevation(q.x, q.y, seed, W, H)
				if best == null or e < best.e:
					best = {"q": q, "e": e, "ang": ang}
			if best == null or best.e > here + 0.02:
				break
			p = best.q
			prev_angle = best.ang
			if not is_land.call(p) or near.call(p, result, 12):
				path.append(p)
				ok = true
				break
			path.append(p)
		if ok and path.size() >= 7:
			result.append(path.map(func(q): return Vector2(js_round(q.x), js_round(q.y))))
	return result
