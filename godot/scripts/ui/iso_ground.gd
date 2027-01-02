extends Node2D
# 3D（斜め）の見た目の、動かない所：床・壁・まわりの岩・明かり（patrol_view.gd が使う）。
# 1回だけ組み立てて描き、カメラはこのノードの位置と大きさを変えるだけ（毎コマ描き直さない）。
# 壁は、うしろに床があるものだけ低くする（人物をかくさない）。床の明るさは、中を作る画面の「明るい・暗い」と同じ。
const TW := 48.0
const TH := 24.0
const TALL := 34.0  # 奥の壁の高さ（人物と同じくらい）
const LOW := 10.0   # 手前の壁の高さ
const FADE := 5     # まわりの岩が、ここまでで やみに消える（マス）
const INK := Color(0.045, 0.035, 0.065)
const VOID := Color(0.010, 0.008, 0.016)  # 岩が消えていく先（いちばん奥の色）
# dark：たいまつの届かない所　lit：届く所
const MOOD := {"cave": {"dark": Color(0.60, 0.55, 0.68), "lit": Color(0.92, 0.85, 0.82), "rim": Color(0.98, 0.78, 0.52, 0.55)},
	"ruin": {"dark": Color(0.46, 0.53, 0.60), "lit": Color(0.84, 0.86, 0.80), "rim": Color(0.88, 0.92, 0.72, 0.5)},
	"tower": {"dark": Color(0.48, 0.44, 0.66), "lit": Color(0.92, 0.86, 0.98), "rim": Color(1.0, 0.82, 0.45, 0.6)},
	"castle": {"dark": Color(0.60, 0.40, 0.52), "lit": Color(1.0, 0.84, 0.84), "rim": Color(1.0, 0.62, 0.40, 0.65)}}
# 光る物：とどく歩数・色（床の明るさに足す）
const GLOWS := {"torch": [4.4, Color(0.62, 0.36, 0.12)], "fadelight": [4.0, Color(0.14, 0.30, 0.62)], "entrance": [4.6, Color(0.50, 0.44, 0.26)], "spring": [2.6, Color(0.05, 0.26, 0.36)], "paidspring": [2.6, Color(0.05, 0.26, 0.36)], "stall": [2.8, Color(0.36, 0.24, 0.10)],
	"lair": [2.0, Color(0.20, 0.03, 0.32)], "boss": [3.2, Color(0.34, 0.05, 0.16)], "warp": [2.2, Color(0.28, 0.08, 0.40)], "stage": [2.8, Color(0.36, 0.24, 0.10)], "plaza": [2.6, Color(0.30, 0.12, 0.20)]}
# 床にはる絵（立てない物）
const DECALS := {"pit": "iso_pit", "boss": "iso_carpet", "stairs": "room_stairs", "landing": "room_stairs", "tunnel": "room_tunnel", "secret": "room_secret", "sticky": "room_sticky", "warp": "room_warp", "plaza": "room_plaza",
	"wind_r": "room_wind_r", "wind_l": "room_wind_l", "wind_u": "room_wind_u", "wind_d": "room_wind_d",
	"gate_r": "room_gate_r", "gate_l": "room_gate_l", "gate_u": "room_gate_u", "gate_d": "room_gate_d"}

var kind := "cave"
var rooms: Array = []  # PatrolCore の map.rooms
var no_wall := {}      # 光の扉のところ（壁を作らない）
var floors := {}       # Vector2i → 部屋（床のマス）
var light := {}        # Vector2i → 明るさ（Color。1 をこえることもある）
var deco: Array = []   # 壁の上のかざり [マス, 絵]
var _solid := {}       # Vector2i → 壁の高さ
var _far := {}         # Vector2i → 床からのはなれ（1〜FADE）
var _pt := PackedVector2Array()
var _co := PackedColorArray()
var _uv := PackedVector2Array()
var _ix := PackedInt32Array()
var _held := {}        # 床にはった絵（手ばなすと白くなるので持っておく）
static var _atlas := {}

const FLOOR_AT := Rect2(0, 0, 256, 256)
const TOP_AT := Rect2(256, 0, 128, 128)
const FACE_AT := Rect2(256, 128, 128, 64)
const WHITE_AT := Rect2(264, 200, 8, 8)

# 床・上の面・横の面を1枚にまとめる（1回で描ける）
static func atlas(k: String) -> Texture2D:
	if not _atlas.has(k):
		var img := Image.create(384, 256, false, Image.FORMAT_RGBA8)
		for e in [["floor", FLOOR_AT], ["top", TOP_AT], ["face", FACE_AT]]:
			var part: Image = (load("res://art/iso_%s_%s.png" % [e[0], k]) as Texture2D).get_image()
			if part.is_compressed():
				part.decompress()
			part.convert(Image.FORMAT_RGBA8)
			img.blit_rect(part, Rect2i(0, 0, part.get_width(), part.get_height()), Vector2i(e[1].position))
		img.fill_rect(Rect2i(256, 192, 32, 32), Color.WHITE)
		_atlas[k] = ImageTexture.create_from_image(img)
	return _atlas[k]

static func point(x: float, y: float, up := 0.0) -> Vector2:
	return Vector2((x - y) * TW / 2, (x + y) * TH / 2 - up)

func setup(k: String, list: Array, open_side: Array) -> void:
	kind = k if MOOD.has(k) else "cave"
	rooms = list
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	for c in open_side:
		no_wall[c] = true
	for r in rooms:
		floors[Vector2i(r.x, r.y)] = r
	_shine()
	_mass()
	_lamps()
	queue_redraw()

# 床のマスの明るさ：明るい・暗いに、光る物からの光を足す（壁の向こうへは もれない。歩いてとどく道のりで弱まる）
func _shine() -> void:
	var m: Dictionary = MOOD[kind]
	for c in floors:
		light[c] = m.dark if floors[c].dark else m.lit
	for c in floors:
		var g = GLOWS.get(floors[c].kind)
		if g == null:
			continue
		var far := {c: 0.0}
		var q: Array = [c]
		var k := 0
		while k < q.size():
			var at: Vector2i = q[k]
			k += 1
			for dy in range(-1, 2):
				for dx in range(-1, 2):
					var n := at + Vector2i(dx, dy)
					if n == at or not floors.has(n) or (dx and dy and not (floors.has(at + Vector2i(dx, 0)) and floors.has(at + Vector2i(0, dy)))):
						continue
					var d: float = far[at] + (1.414 if dx and dy else 1.0)
					if d < float(g[0]) and d < far.get(n, 1e9) - 0.001:
						far[n] = d
						q.append(n)
		for n in far:
			var s := 1.0 - float(far[n]) / float(g[0])
			var add: Color = g[1] * (s * s * (3 - 2 * s))
			light[n] = light[n] + add

# 床のまわりの岩：床からのはなれと、高さ
func _mass() -> void:
	var edge: Array = floors.keys()
	for d in range(1, FADE + 1):
		var next: Array = []
		for c in edge:
			for dy in range(-1, 2):
				for dx in range(-1, 2):
					var n: Vector2i = c + Vector2i(dx, dy)
					if not floors.has(n) and not _far.has(n) and not no_wall.has(n):
						_far[n] = d
						next.append(n)
		edge = next
	for c in _far:
		var hides := false
		for o in [Vector2i(-1, 0), Vector2i(0, -1), Vector2i(-1, -1), Vector2i(-2, -1), Vector2i(-1, -2), Vector2i(-2, -2)]:
			if floors.has(c + o):
				hides = true
				break
		_solid[c] = LOW if hides else TALL
	# 光の扉のまわりは、扉をかくさない高さに
	for g in no_wall:
		for o in [Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1)]:
			if _solid.has(g + o) and not floors.has(g + o):
				_solid[g + o] = LOW
	for c in _far:
		var h := absi((c.x * 73856093) ^ (c.y * 19349663))
		if _solid[c] == TALL and _far[c] <= 2 and h % 100 < (16 if _far[c] == 1 else 9):
			deco.append([c, "iso_deco_%s%d" % [kind, 0 if h / 100 % 3 else 1]])
	deco.sort_custom(func(a, b): return a[0].x + a[0].y < b[0].x + b[0].y or (a[0].x + a[0].y == b[0].x + b[0].y and a[0].x < b[0].x))

# 方眼の点の明るさ：まわりの床のマスの平均（なめらかにつながる）
func _vlight(x: int, y: int) -> Color:
	var sum := Color(0, 0, 0, 0)
	var n := 0
	for o in [Vector2i(0, 0), Vector2i(-1, 0), Vector2i(0, -1), Vector2i(-1, -1)]:
		var c: Vector2i = Vector2i(x, y) + o
		if light.has(c):
			sum += light[c]
			n += 1
	if n == 0:
		return Color(0, 0, 0, 1)
	sum /= n
	sum.a = 1.0
	return sum

# 岩の上の面の点の明るさ：床に近いほど明るく、はなれるほど やみに消える
func _vtop(x: int, y: int) -> Color:
	var d := FADE + 1
	for o in [Vector2i(0, 0), Vector2i(-1, 0), Vector2i(0, -1), Vector2i(-1, -1)]:
		var c: Vector2i = Vector2i(x, y) + o
		d = mini(d, 0 if floors.has(c) else int(_far.get(c, FADE + 1)))
	var k := maxf(0, 1.0 - float(d) / FADE)
	var base: Color = MOOD[kind].dark * 1.15
	if d == 0:
		base = base.lerp(_vlight(x, y), 0.6)
	var out := INK.lerp(base, k * k)
	out.a = 1.0
	return out

func _quad(p: Array, c: Array, uv: Rect2) -> void:
	var n := _pt.size()
	var a := Vector2(384, 256)
	var r := uv.grow(-0.04)
	_pt.append_array([p[0], p[1], p[2], p[3]])
	_co.append_array([c[0], c[1], c[2], c[3]])
	_uv.append_array([r.position / a, Vector2(r.end.x, r.position.y) / a, r.end / a, Vector2(r.position.x, r.end.y) / a])
	_ix.append_array([n, n + 1, n + 2, n, n + 2, n + 3])

func _flush() -> void:
	if _ix.size():
		RenderingServer.canvas_item_add_triangle_array(get_canvas_item(), _ix, _pt, _co, _uv, PackedInt32Array(), PackedFloat32Array(), atlas(kind).get_rid())
	_pt = PackedVector2Array()
	_co = PackedColorArray()
	_uv = PackedVector2Array()
	_ix = PackedInt32Array()

func _shade(c: Color, k: float) -> Color:
	return Color(c.r * k, c.g * k, c.b * k, c.a)

func _draw() -> void:
	# 床
	for c in floors:
		var x: int = c.x
		var y: int = c.y
		_quad([point(x, y), point(x + 1, y), point(x + 1, y + 1), point(x, y + 1)], [_vlight(x, y), _vlight(x + 1, y), _vlight(x + 1, y + 1), _vlight(x, y + 1)], Rect2(posmod(x, 4) * 64, posmod(y, 4) * 64, 64, 64))
	_flush()
	for c in floors:
		var name = DECALS.get(floors[c].kind)
		if name != null and ResourceLoader.exists("res://art/%s.png" % name):
			draw_set_transform_matrix(Transform2D(Vector2(TW / 2, TH / 2), Vector2(-TW / 2, TH / 2), Vector2.ZERO))
			var l: Color = light[c]
			if not _held.has(name):
				_held[name] = load("res://art/%s.png" % name)
			draw_texture_rect(_held[name], Rect2(c.x, c.y, 1, 1), false, Color(minf(1.2, l.r + 0.1), minf(1.2, l.g + 0.1), minf(1.2, l.b + 0.1)))
	draw_set_transform(Vector2.ZERO)
	# 壁の足もとの影：奥の壁の下は濃く、手前の壁のきわは うすく
	var ink := Color(0.02, 0.01, 0.04, 0.62)
	var none := Color(0.02, 0.01, 0.04, 0.0)
	for c in floors:
		var x: int = c.x
		var y: int = c.y
		if _solid.has(c + Vector2i(-1, 0)):
			_quad([point(x, y), point(x + 0.42, y), point(x + 0.42, y + 1), point(x, y + 1)], [ink, none, none, ink], WHITE_AT)
		if _solid.has(c + Vector2i(0, -1)):
			_quad([point(x, y), point(x + 1, y), point(x + 1, y + 0.42), point(x, y + 0.42)], [ink, ink, none, none], WHITE_AT)
	# 壁：奥から手前へ。横の面 → 上の面 → ふち
	var order: Array = _solid.keys()
	order.sort_custom(func(a, b): return a.x + a.y < b.x + b.y or (a.x + a.y == b.x + b.y and a.x < b.x))
	var rim: Color = MOOD[kind].rim
	for c in order:
		_block(c, rim)
	_flush()

func _block(c: Vector2i, rim: Color) -> void:
	var x := c.x
	var y := c.y
	var h: float = _solid[c]
	var u := posmod(x, 2) * 64
	var left := c + Vector2i(0, 1)
	var right := c + Vector2i(1, 0)
	for side in 2:
		var to: Vector2i = left if side == 0 else right
		var foot := 0.0
		if floors.has(to):
			foot = 0.0
		elif _solid.has(to):
			foot = _solid[to]
		elif not no_wall.has(to):
			continue
		if foot >= h:
			continue
		var a := Vector2(x, y + 1) if side == 0 else Vector2(x + 1, y + 1)
		var b := Vector2(x + 1, y + 1) if side == 0 else Vector2(x + 1, y)
		var k := 1.12 if side == 0 else 0.74
		var la: Color
		var lb: Color
		if floors.has(to):
			la = _shade(_vlight(int(a.x), int(a.y)), k)
			lb = _shade(_vlight(int(b.x), int(b.y)), k)
		else:
			la = _shade(_vtop(int(a.x), int(a.y)), k)
			lb = _shade(_vtop(int(b.x), int(b.y)), k)
		var uu := u if side == 0 else posmod(-y - 1, 2) * 64
		_quad([point(a.x, a.y, h), point(b.x, b.y, h), point(b.x, b.y, foot), point(a.x, a.y, foot)], [la, lb, _shade(lb, 0.55), _shade(la, 0.55)], Rect2(FACE_AT.position + Vector2(uu, 0), Vector2(64, 64.0 * (h - foot) / TALL)))
	_quad([point(x, y, h), point(x + 1, y, h), point(x + 1, y + 1, h), point(x, y + 1, h)], [_vtop(x, y), _vtop(x + 1, y), _vtop(x + 1, y + 1), _vtop(x, y + 1)], Rect2(TOP_AT.position + Vector2(u, posmod(y, 2) * 64), Vector2(64, 64)))
	# 床に面したふちは、明かりを受けて光る
	if floors.has(left):
		var l := _vlight(x, y + 1).lerp(_vlight(x + 1, y + 1), 0.5)
		var cc := Color(rim.r * l.r, rim.g * l.g, rim.b * l.b, rim.a)
		_quad([point(x, y + 0.93, h), point(x + 1, y + 0.93, h), point(x + 1, y + 1, h), point(x, y + 1, h)], [cc, cc, cc, cc], WHITE_AT)
	if floors.has(right):
		var l := _vlight(x + 1, y).lerp(_vlight(x + 1, y + 1), 0.5)
		var cc := Color(rim.r * l.r, rim.g * l.g, rim.b * l.b, rim.a * 0.8)
		_quad([point(x + 0.93, y, h), point(x + 1, y, h), point(x + 1, y + 1, h), point(x + 0.93, y + 1, h)], [cc, cc, cc, cc], WHITE_AT)
	for d in [Vector2i(-1, 0), Vector2i(0, -1)]:  # 手前の低い壁の、床がわのふち
		if floors.has(c + d):
			var p0 := Vector2(x, y)
			var p1 := Vector2(x, y + 1) if d.x else Vector2(x + 1, y)
			var l2 := _vlight(int(p0.x), int(p0.y)).lerp(_vlight(int(p1.x), int(p1.y)), 0.5)
			var c2 := Color(rim.r * l2.r, rim.g * l2.g, rim.b * l2.b, rim.a * 0.6)
			var inn := Vector2(0.06, 0) if d.x else Vector2(0, 0.06)
			_quad([point(p0.x, p0.y, h), point(p1.x, p1.y, h), point(p1.x + inn.x, p1.y + inn.y, h), point(p0.x + inn.x, p0.y + inn.y, h)], [c2, c2, c2, c2], WHITE_AT)

# 人物・置き物にかける明るさ（暗い所でも見えるように、ひかえめに）
func tint(gx: float, gy: float) -> Color:
	var l: Color = light.get(Vector2i(int(floor(gx)), int(floor(gy))), Color.WHITE)
	return Color(lerpf(1.0, minf(1.15, l.r), 0.55), lerpf(1.0, minf(1.15, l.g), 0.55), lerpf(1.0, minf(1.15, l.b), 0.55))

# ===== 火の向き（shaders/iso_ground.gdshader）：石の角を光らせ、人物の影をのばす =====
const SHADER := preload("res://shaders/iso_ground.gdshader")
const LAMP_MAX := 24
const LAMPS := {"torch": [30.0, 150.0, 1.0], "fadelight": [26.0, 130.0, 0.9], "entrance": [18.0, 170.0, 0.9], "stall": [16.0, 90.0, 0.6], "stage": [16.0, 90.0, 0.6], "spring": [4.0, 80.0, 0.6], "paidspring": [4.0, 80.0, 0.6], "lair": [2.0, 64.0, 0.55], "boss": [14.0, 100.0, 0.7], "warp": [2.0, 64.0, 0.6]}  # 火の高さ・とどく はなれ・強さ
var lamps: Array = []  # {at（足もと）, pos（火）, far, power, color, fire, seed}

func _lamps() -> void:
	for c in floors:
		var k: String = floors[c].kind
		if not LAMPS.has(k):
			continue
		var l: Array = LAMPS[k]
		var foot := point(c.x + 0.25, c.y + 0.25) if k == "torch" or k == "fadelight" else point(c.x + 0.5, c.y + 0.5)
		lamps.append({"at": foot, "pos": foot - Vector2(0, l[0]), "far": l[1], "power": l[2], "color": GLOWS[k][1], "fire": k == "torch", "seed": c.x * 2.1 + c.y})

func set_fancy(on: bool) -> void:
	if not on:
		material = null
		return
	var m := ShaderMaterial.new()
	m.shader = SHADER
	material = m
	flicker(0.0)

# 火のゆらぎ。画面のまん中に近い 24こまで
func flicker(time: float) -> void:
	var m := material as ShaderMaterial
	if m == null:
		return
	var near := lamps
	if lamps.size() > LAMP_MAX:
		var mid := (Vector2(640, 300) - position) / maxf(scale.x, 0.01)
		near = lamps.duplicate()
		near.sort_custom(func(a, b): return a.at.distance_squared_to(mid) < b.at.distance_squared_to(mid))
	var at := PackedVector4Array()
	var co := PackedVector3Array()
	for i in LAMP_MAX:
		if i >= near.size():
			at.append(Vector4(0, 0, 1, 0))
			co.append(Vector3.ZERO)
			continue
		var l: Dictionary = near[i]
		var beat := 0.9 + 0.07 * sin(time * 9.0 + l.seed) + 0.05 * sin(time * 15.7 + l.seed * 2.3) if l.fire else 1.0
		at.append(Vector4(l.pos.x, l.pos.y, l.far, l.power * beat))
		co.append(Vector3(l.color.r, l.color.g, l.color.b))
	m.set_shader_parameter("clock", time)
	m.set_shader_parameter("count", mini(near.size(), LAMP_MAX))
	m.set_shader_parameter("lamp", at)
	m.set_shader_parameter("lamp_color", co)

# 足もとの明るさ（マスのあいだは なめらかに）
func glow_on(g: Vector2) -> Color:
	var x := int(floor(g.x))
	var y := int(floor(g.y))
	var f := g - Vector2(x, y)
	var l := _vlight(x, y).lerp(_vlight(x + 1, y), f.x).lerp(_vlight(x, y + 1).lerp(_vlight(x + 1, y + 1), f.x), f.y)
	return Color(lerpf(1.0, clampf(l.r, 0.5, 1.25), 0.5), lerpf(1.0, clampf(l.g, 0.5, 1.2), 0.5), lerpf(1.0, clampf(l.b, 0.5, 1.15), 0.5))

# p（ground の中の足もと）の影：x・y＝影の先の向き（人物の高さの何倍か）、z＝こさ
func shadow_at(p: Vector2) -> Vector3:
	var push := Vector2.ZERO
	var best := 0.0
	for l in lamps:
		var d: Vector2 = (p - l.at) * Vector2(1, 2)
		var a := clampf(1.0 - d.length() / (l.far * 1.15), 0, 1) * float(l.power)
		if a <= 0:
			continue
		push += d.normalized() * a
		best = maxf(best, a)
	if push.length() < 0.01:
		return Vector3.ZERO
	var dir := push.normalized() * Vector2(1, 0.5)
	if absf(dir.y) < 0.16:
		dir.y = 0.16 if dir.y >= 0 else -0.16
	return Vector3(dir.x, dir.y, smoothstep(0.0, 0.45, best) * minf(1.0, push.length() / maxf(best, 0.01))) * Vector3(0.95, 0.95, 1)
