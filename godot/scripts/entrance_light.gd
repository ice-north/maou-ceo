extends RefCounted
# 入口の外の光：外から差しこむ光の筋。入口のマスの外がわの辺から、ダンジョンの中へ広がって消える。
# 中を作る画面（grid_view.gd）と巡回観察（patrol_view.gd：真上・斜め）が同じ形で描く。
# 光は掘った床のマスの上だけに描く（岩や壁にはみ出さない）。1マスを SUB×SUB に分け、すみの明るさで ぼかす。
# 斜めの表示では、床の菱形にゆがめる変換をかけたまま、1マス=1で描く。

const LENGTH := 3.6  # 何マス先まで光がとどくか
const WARM := Color(1.0, 0.92, 0.68)
const PEAK := 0.6   # いちばん明るい所の濃さ
const SUB := 4
const STREAKS := 5.0 # 光の筋の数（角度でくり返す）

# 入口のマスから見た「外」の向き。入口は使える広さのふちにある（onEdge）。ふちでなければ ZERO
static func outward(i: int, cols: int, rows: int, gw: int) -> Vector2:
	if i < 0:
		return Vector2.ZERO
	var x := i % gw
	var y := i / gw
	if y == 0:
		return Vector2(0, -1)
	if y == rows - 1:
		return Vector2(0, 1)
	if x == 0:
		return Vector2(-1, 0)
	if x == cols - 1:
		return Vector2(1, 0)
	return Vector2.ZERO

# 方眼の点 p（マスの単位）の明るさ 0〜1。mouth は外につながる辺のまん中、inward は中への向き
static func level(p: Vector2, mouth: Vector2, inward: Vector2, t: float) -> float:
	var d := p - mouth
	var f := d.dot(inward)
	if f < -0.01 or f > LENGTH:
		return 0.0
	var side := Vector2(-inward.y, inward.x)
	var l := d.dot(side)
	var half := 0.5 + f * 0.42
	var across := 1.0 - absf(l) / half
	if across <= 0.0:
		return 0.0
	var along := 1.0 - f / LENGTH
	var angle := l / (f + 0.8)
	var streak := 0.62 + 0.38 * pow(cos(angle * STREAKS * PI / 2.0 + sin(t * 0.9) * 0.25), 2)
	return pow(along, 1.3) * minf(1.0, across * 1.6) * streak

static func _floor(v: String) -> bool:
	return v != "" and v != "secret" and v != "tunnel"

# rooms：方眼（GRID_W 幅）、ent：入口のマス、base：(0,0) のマスの左上、unit：1マスの大きさ（描く座標で）、t：時間（筋がゆっくりゆらぐ）
static func draw(ci: CanvasItem, rooms: Array, ent: int, cols: int, rows: int, gw: int, base: Vector2, unit: float, t := 0.0) -> void:
	var out := outward(ent, cols, rows, gw)
	if out == Vector2.ZERO:
		return
	var ex := ent % gw
	var ey := ent / gw
	var inward := -out
	var mouth := Vector2(ex + 0.5, ey + 0.5) + out * 0.5
	var reach := int(ceil(LENGTH)) + 1
	for y in range(ey - reach, ey + reach + 1):
		for x in range(ex - reach, ex + reach + 1):
			if x < 0 or y < 0 or x >= cols or y >= rows or not _floor(rooms[y * gw + x]):
				continue
			var step := 1.0 / SUB
			for sy in SUB:
				for sx in SUB:
					var p0 := Vector2(x + sx * step, y + sy * step)
					var corners := [p0, p0 + Vector2(step, 0), p0 + Vector2(step, step), p0 + Vector2(0, step)]
					var cols4 := PackedColorArray()
					var lit := false
					for c in corners:
						var a := level(c, mouth, inward, t) * PEAK
						lit = lit or a > 0.004
						cols4.append(Color(WARM, a))
					if not lit:
						continue
					var pts := PackedVector2Array()
					for c in corners:
						pts.append(base + c * unit)
					ci.draw_polygon(pts, cols4)
	# 外につながる口は明るく光る
	var side := Vector2(-out.y, out.x)
	var m := base + mouth * unit
	var p0 := m + side * 0.5 * unit
	var p1 := m - side * 0.5 * unit
	var q := inward * 0.18 * unit
	var bright := Color(1, 0.98, 0.88, 0.85)
	ci.draw_polygon(PackedVector2Array([p0, p1, p1 + q, p0 + q]), PackedColorArray([bright, bright, Color(WARM, 0.0), Color(WARM, 0.0)]))

# ===== 光の扉（3Dの入口。ユーザー指示 2026-12-23：中から外を見たように、光の扉があるように） =====
# 入口の外がわの辺に立つ石のアーチと、その向こうのまぶしい外の光。at は方眼の座標→画面の座標、tall は高さ（ピクセル）
const GATE_STONE := Color("#8d7a5c")
const GATE_DARK := Color("#3a2f24")

# アーチの形：u は辺にそって 0〜1、v は高さ 0〜1。w は半分のはば、h は高さ
static func _arch(w: float, h: float) -> Array:
	var pts: Array = [Vector2(0.5 - w, 0.0), Vector2(0.5 - w, h * 0.55)]
	for k in range(1, 12):
		var a := PI - PI * k / 12.0
		pts.append(Vector2(0.5 + cos(a) * w, h * 0.55 + sin(a) * h * 0.45))
	pts.append_array([Vector2(0.5 + w, h * 0.55), Vector2(0.5 + w, 0.0)])
	return pts

static func draw_gate(ci: CanvasItem, at: Callable, ent: int, out: Vector2, gw: int, tall: float, t: float) -> void:
	var mid := Vector2(ent % gw + 0.5, ent / gw + 0.5) + out * 0.5
	var side := Vector2(absf(out.y), absf(out.x))
	var pt := func(p: Vector2, inward := 0.0) -> Vector2:
		var g: Vector2 = mid + side * (p.x - 0.5) - out * inward
		return at.call(g.x, g.y) - Vector2(0, p.y * tall)
	var shape := func(w: float, h: float) -> PackedVector2Array:
		var o := PackedVector2Array()
		for p in _arch(w, h):
			o.append(pt.call(p))
		return o
	var front := out.x + out.y > 0  # 手前のふちの入口は、うしろがわから見える（中の人がすけて見えるように うすく）
	var pulse := 0.92 + 0.08 * sin(t * 1.3)
	# まわりに にじむ光
	for k in 12:
		ci.draw_colored_polygon(shape.call(0.54 + k * 0.03, 1.10 + k * 0.035), Color(WARM, 0.035 * pulse))
	# 石のわく（あつみ・明るいふち）
	ci.draw_colored_polygon(shape.call(0.53, 1.09), GATE_DARK)
	ci.draw_colored_polygon(shape.call(0.49, 1.04), GATE_STONE)
	ci.draw_colored_polygon(shape.call(0.39, 0.91), GATE_DARK)
	# 向こうの光：まん中は白く、ふちは あたたかい色
	var hole: PackedVector2Array = shape.call(0.36, 0.88)
	var core: Vector2 = pt.call(Vector2(0.5, 0.36))
	var n := hole.size()
	var a := 0.75 if front else 1.0
	for i in n:
		var edge := Color(1.0, 0.86, 0.5, a)
		ci.draw_polygon(PackedVector2Array([core, hole[i], hole[(i + 1) % n]]), PackedColorArray([Color(1, 1, 0.97, a), edge, edge]))
	# 扉から床へ差しこむ光の幕
	if not front:
		for k in 3:
			var u0 := 0.18 + k * 0.23
			var u1 := u0 + 0.18
			var lit := 0.34 * (0.8 + 0.2 * sin(t * 0.9 + k * 1.7))
			ci.draw_polygon(PackedVector2Array([pt.call(Vector2(u0, 0.7)), pt.call(Vector2(u1, 0.7)), pt.call(Vector2(u1 + (k - 1) * 0.25, 0.0), 2.1), pt.call(Vector2(u0 + (k - 1) * 0.25, 0.0), 2.1)]),
				PackedColorArray([Color(1, 0.97, 0.82, lit), Color(1, 0.97, 0.82, lit), Color(WARM, 0.0), Color(WARM, 0.0)]))
