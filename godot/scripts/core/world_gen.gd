extends RefCounted
# 世界地図の地形づくり（world-gen.js の書き写し、DOMなし）。種(seed)から高さと湿り気の場を作り、
# 陸の形（海岸線）・地形を決める。同じ種なら JS と同じ地図になる（tests/month_compare.gd で確かめる）。
# 川（rivers）は絵を描くときだけ使うので、画面を移すときに書き写す。

const STEP := 12 # 海岸線をとる方眼の細かさ
const M := preload("res://scripts/core/js_math.gd")

static func imul(a: int, b: int) -> int:
	a &= 0xFFFFFFFF
	b &= 0xFFFFFFFF
	var al := a & 0xFFFF
	var ah := a >> 16
	var bl := b & 0xFFFF
	var bh := b >> 16
	return (al * bl + (((ah * bl + al * bh) & 0xFFFF) << 16)) & 0xFFFFFFFF

static func js_hypot(a: float, b: float) -> float:
	return M.js_hypot(a, b)

static func js_round(x: float) -> float:
	return floor(x + 0.5)

static func hash3(ix: int, iy: int, seed: int) -> float:
	var h := imul(ix, 374761393) ^ imul(iy, 668265263) ^ imul(seed, 1442695041)
	h = imul(h ^ (h >> 13), 1274126177)
	return float((h ^ (h >> 16)) & 0xFFFFFFFF) / 4294967296.0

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

static func fbm(x: float, y: float, seed: int, octaves := 5) -> float:
	var sum := 0.0
	var amp := 0.5
	var freq := 1.0
	var norm := 0.0
	for i in octaves:
		sum += valueNoise(x * freq, y * freq, seed + i * 101) * amp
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

# 大陸の中心と大きさ。大陸5つ（大きいもの2つ）と島
static var plans := {}
static var _last_plan_key := ""
static var _last_plan: Dictionary
static func plan(seed: int, W: int, H: int) -> Dictionary:
	var key := "%d|%d|%d" % [seed, W, H]
	if key == _last_plan_key:
		return _last_plan
	if plans.has(key):
		_last_plan_key = key
		_last_plan = plans[key]
		return _last_plan
	var r := Rand.new(seed ^ 0x5bd1e995)
	var blobs: Array = []
	var sizes := [[560, 380], [500, 340], [400, 280], [360, 250], [300, 220]]
	for sz in sizes:
		var rx: float = sz[0]
		var ry: float = sz[1]
		var best = null
		for t in 40:
			var cx: float = 300 + r.next() * (W - 600)
			var cy: float = 260 + r.next() * (H - 520)
			var gap := INF
			for b in blobs:
				gap = minf(gap, js_hypot((b.x - cx) / (b.rx + rx), (b.y - cy) / (b.ry + ry)))
			if best == null or gap > best.gap:
				best = {"x": cx, "y": cy, "gap": gap}
		var k := 0.85 + r.next() * 0.3
		blobs.append({"x": best.x, "y": best.y, "rx": rx * k, "ry": ry * k, "angle": r.next() * PI, "weight": 1.0})
	for i in 12:
		var rx2: float = 45 + r.next() * 70
		var bx: float = 120 + r.next() * (W - 240)
		var by: float = 110 + r.next() * (H - 220)
		var ry2: float = rx2 * (0.6 + r.next() * 0.4)
		blobs.append({"x": bx, "y": by, "rx": rx2, "ry": ry2, "angle": r.next() * PI, "weight": 0.75})
	# 速く読むために、角度の cos・sin を先に計算しておく（同じ値になる）
	for b in blobs:
		b.c = M.js_cos(b.angle)
		b.s = M.js_sin(b.angle)
	var p := {"blobs": blobs, "seed": seed}
	plans[key] = p
	if plans.size() > 8:
		plans.erase(plans.keys()[0])
	_last_plan_key = key
	_last_plan = p
	return p

# 高さ：0より上が陸。ふちに近いほど海になる
static func elevation(x: float, y: float, seed: int, W: int, H: int) -> float:
	var p := plan(seed, W, H)
	var wx := x + fbm(x / 260, y / 260, seed + 11, 3) * 110
	var wy := y + fbm(x / 260 + 40, y / 260 + 40, seed + 17, 3) * 110
	var first := -1.0
	var second := -1.0
	var isle := -1.0
	for b in p.blobs:
		var c: float = b.c
		var s: float = b.s
		var dx: float = wx - b.x
		var dy: float = wy - b.y
		var u: float = (dx * c + dy * s) / b.rx
		var v: float = (-dx * s + dy * c) / b.ry
		var m: float = (1 - js_hypot(u, v)) * b.weight
		if b.weight < 1:
			isle = maxf(isle, m)
		elif m > first:
			second = first
			first = m
		elif m > second:
			second = m
	var mask := maxf(first - maxf(0, second + 0.3) * 2.2, isle)
	var detail := fbm(x / 150, y / 150, seed + 3, 5)
	var margin := minf(minf(x, y), minf(W - x, H - y))
	var edge := minf(1, maxf(0, (margin - 30) / 110))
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

# 陸の形（多角形の配列）。湖（穴）と小さすぎる島は除く
static func lands(seed: int, W: int, H: int) -> Array:
	var cols := W / STEP + 1
	var rows := H / STEP + 1
	var values := PackedFloat32Array()
	values.resize(cols * rows)
	for j in rows:
		for i in cols:
			var edge := i == 0 or j == 0 or i == cols - 1 or j == rows - 1
			var v := -1.0 if edge else elevation(i * STEP, j * STEP, seed, W, H)
			values[j * cols + i] = -1e-6 if absf(v) < 1e-6 else v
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
