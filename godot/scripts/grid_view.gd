extends Control
# 方眼紙（中を作る画面のまん中）。マスを描き、ドラッグで塗り、「ためしに営業」の冒険者を歩かせる

signal painted  # 形が変わった（ドラッグを離したとき）
signal hovered(cell: int)
signal stroke_started  # ドラッグをはじめた（external のとき）
signal paint_cell(cell: int, erase: bool)
signal zoom_request(step: int, at: Vector2)
signal pan_request(rel: Vector2)
var panning := false
var cursor := -1  # 矢印キーでえらんでいるマス  # external のとき：マスを塗る操作を外にまかせる

const UI = preload("res://scripts/ui/ui.gd")

const GW := 50
var CELL := 32
var external := false  # true なら塗る判定は外（Core.placeRoom）にまかせる
var kind := "cave"
var rocks: Array = []
var cols := 20
var rows := 20
var rooms: Array = []
# ワナの種類（マスの番号→種類。毒矢は書かない）。ワナのマスに小さな印をつける
var trap_kinds: Dictionary = {}
const TRAP_MARKS := {"weight": ["重", Color("#c8683c")], "seal": ["封", Color("#5a78e0")], "curse": ["呪", Color("#9a4cc8")], "double": ["二", Color("#3c9a5a")]}
var comfort: Dictionary = {}
var tool := "path"
var painting := false
var erase := false
var changed := false
var hover := -1

# ためしに営業（PatrolCore.plan の再生。魔物は持ち場のまわりをうろつき、戦う時刻にその場所へ歩いて行く）
signal trial_log(text: String)
signal trial_done
var trial_plan := {}
var trial_events: Array = []
var trial_time := -1.0
var trial_face := {}
var trial_prev := {}
var trial_mface := {}
var trial_shown := ""

var tex := {}

# 色分けと札（中を作る画面だけ。overlays が true のとき描く）
var overlays := false
var lens := ""  # "" / "comfort"（いごこち）/ "flow"（人の流れ）
var flow := {}  # Sim.flow の結果（人の流れ）
var flow_n := 0  # 予想の人数
var links: Array = []  # Sim.teamLinks
var posts := {}  # Core.postMonsters
var issues: Array = []  # Sim.issues（番号の札）
var issues_stale := false
var focus := -1
var bad := false  # いま指しているマスに、えらんだパーツを置けない（中を作る画面が決める）
var tool_lv := 1  # からくり舞台の届く広さ（ゴブリンのLv）
const PS = preload("res://scripts/pixel_sprites.gd")
const PatrolCore = preload("res://scripts/patrol_core.gd")
const Sim = preload("res://scripts/dungeon_sim.gd")
const FM = preload("res://scripts/fight_motion.gd")
const Mood = preload("res://scripts/mood_bubble.gd")
const Light = preload("res://scripts/entrance_light.gd")
const Core = preload("res://scripts/core/company_core.gd")
const ROAM_RANGE := 6
const GUARD_RANGE := 3
const FLOW_COLORS := {"satisfied": Color("#38b071"), "pinch": Color("#e09a2e"), "stressed": Color("#b070f0"), "bored": Color("#a8b2c4"), "defeated": Color("#e8503c")}
const ISSUE_COLORS := {"defeated": Color("#e8503c"), "stressed": Color("#b070f0"), "bored": Color("#a8b2c4"), "deadEnd": Color("#e09a2e"), "trap": Color("#d0a050"), "bossDown": Color("#f0c75e"), "guarded": Color("#f0c75e"), "lonelyChest": Color("#6aa8d8"), "unseen": Color("#6aa8d8")}

func _ready() -> void:
	for name in ["room_floor_cave", "room_floor_ruin", "room_floor_tower", "room_rock_cave", "room_chest_open", "unit_adv_explorer", "unit_adv_treasure", "unit_adv_warrior", "unit_slime", "unit_boss_slime"]:
		tex[name] = load("res://art/%s.png" % name)
	for k in UI.PART_ART:
		tex["part_" + k] = load("res://art/%s.png" % UI.plan_art(k))
	tex.part_path = load("res://art/plan_dig.png")
	tex.part_ = UI.icon("tool_erase")
	for k in UI.ICON_TRAPS:
		tex["icon_" + k] = UI.icon(UI.ICON_TRAPS[k])
	custom_minimum_size = Vector2(cols * CELL, rows * CELL)
	mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(fx_layer)
	fx_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fx_layer.draw.connect(_draw_fx)
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST


func cell_at(p: Vector2) -> int:
	var x := int(p.x / CELL)
	var y := int(p.y / CELL)
	if p.x < 0 or p.y < 0 or x >= cols or y >= rows:
		return -1
	return y * GW + x

# ワナの種類の印：右上に色つきの丸と1文字
# ワナの種類の印：マスの右上に、種類のアイコン（ユーザーの絵）。絵がなければ色の丸と1文字
func _trap_mark(r: Rect2, mark: Array, kind := "") -> void:
	var t: Texture2D = tex.get("icon_" + kind)
	var rad := maxf(4.0, CELL * 0.22)
	var c := r.position + Vector2(r.size.x - rad - 1, rad + 1)
	if t != null:
		var sz := maxf(10.0, CELL * 0.62)
		var ic := Rect2(r.position + Vector2(r.size.x - sz, 0), Vector2(sz, sz))
		draw_circle(ic.get_center(), sz * 0.5, Color(0.08, 0.04, 0.12, 0.7))
		draw_arc(ic.get_center(), sz * 0.5, 0, TAU, 16, mark[1], 1.5)
		draw_texture_rect(t, ic.grow(-1), false)
		return
	draw_circle(c, rad, mark[1])
	draw_arc(c, rad, 0, TAU, 16, Color(1, 1, 1, 0.85), 1.0)
	if CELL >= 16:
		var f: Font = UI.font if UI.font != null else get_theme_default_font()
		var fs := int(rad * 1.4)
		var w := f.get_string_size(mark[0], HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		draw_string(f, c + Vector2(-w / 2, fs * 0.36), mark[0], HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color.WHITE)

const EARTH := Color("#33241f")
const ROCK_MARK := Color(0.05, 0.04, 0.08, 0.55)
const EDGE := Color("#f0dcae")
const FLOOR_LIGHT := {"cave": Color(1.15, 1.12, 1.08), "ruin": Color(1.15, 1.15, 1.1), "tower": Color(1.6, 1.55, 1.75)}
const MAIN_COLORS := {"entrance": Color("#55e08a"), "treasure": Color("#ffd859"), "boss": Color("#ff6b6b"), "lair": Color("#c87aff"), "trap": Color("#ff9f43"), "guard": Color("#70c8ff")}
const MAIN_NAMES := {"entrance": "入口", "treasure": "宝箱", "boss": "ボス"}

# 押す前の見本：えらんでいるパーツを うすく重ねる。置けない所は赤い枠とばつ
func _draw_ghost(r: Rect2) -> void:
	if not external or tool != "path":
		var t: Texture2D = tex.get("part_" + tool)
		if t != null and not bad:
			draw_texture_rect(t, r.grow(-CELL * 0.07), false, Color(1, 1, 1, 0.7))
	elif not bad and rooms[hover] == "":
		draw_rect(r, Color(1.0, 0.9, 0.65, 0.35))
	draw_rect(r, Color("#ff5a4a") if bad else Color("#fff0b0"), false, 3.0)
	if bad:
		draw_line(r.position, r.end, Color("#ff5a4a"), 2.5)
		draw_line(Vector2(r.end.x, r.position.y), Vector2(r.position.x, r.end.y), Color("#ff5a4a"), 2.5)

func _draw() -> void:
	# 図面の見せ方（ユーザー指示 2026-12-22：もっとわかりやすく、壁の正面は出さない）：
	#   こげ茶＝土（掘れる）、灰色にななめ線＝かたい岩（掘れない）、明るい所＝掘った床。床と土の境目に明るい線
	var floor_tex: Texture2D = tex.get("room_floor_" + kind, tex.room_floor_cave)
	draw_rect(Rect2(0, 0, cols * CELL, rows * CELL), EARTH)
	for y in rows:
		for x in cols:
			var i := y * GW + x
			var r := Rect2(x * CELL, y * CELL, CELL, CELL)
			var v: String = rooms[i]
			if v == "":
				if rocks.has(i) or rocks.has(float(i)):
					draw_texture_rect(tex.room_rock_cave, r, false, Color(0.82, 0.84, 0.95))
					draw_line(r.position + Vector2(CELL * 0.25, CELL * 0.25), r.end - Vector2(CELL * 0.25, CELL * 0.25), ROCK_MARK, maxf(1.0, CELL / 14.0))
					draw_line(r.position + Vector2(CELL * 0.75, CELL * 0.25), r.position + Vector2(CELL * 0.25, CELL * 0.75), ROCK_MARK, maxf(1.0, CELL / 14.0))
				continue
			# 床は2マスで絵1枚
			draw_texture_rect_region(floor_tex, r, Rect2((x % 2) * 64, (y % 2) * 64, 64, 64), FLOOR_LIGHT.get(kind, Color.WHITE))
			if comfort.has("lit") and not comfort.lit[i]:
				draw_rect(r, Color(0.05, 0.02, 0.16, 0.5))
	# うすい方眼
	for x in cols + 1:
		draw_line(Vector2(x * CELL, 0), Vector2(x * CELL, rows * CELL), Color(1, 1, 1, 0.09))
	for y in rows + 1:
		draw_line(Vector2(0, y * CELL), Vector2(cols * CELL, y * CELL), Color(1, 1, 1, 0.09))
	# 床と土の境目
	var ew := maxf(2.0, CELL / 12.0)
	for y in rows:
		for x in cols:
			var i := y * GW + x
			if rooms[i] == "":
				continue
			var p := Vector2(x, y) * CELL
			for e in [[-GW, y > 0, Rect2(p, Vector2(CELL, ew))], [GW, y + 1 < rows, Rect2(p + Vector2(0, CELL - ew), Vector2(CELL, ew))], [-1, x > 0, Rect2(p, Vector2(ew, CELL))], [1, x + 1 < cols, Rect2(p + Vector2(CELL - ew, 0), Vector2(ew, CELL))]]:
				if not e[1] or rooms[i + e[0]] == "":
					draw_rect(e[2], EDGE)
	# 置いた物。大事な物は、色のついた下じきと枠
	for y in rows:
		for x in cols:
			var i := y * GW + x
			var v: String = rooms[i]
			if v == "" or v == "path":
				continue
			var r := Rect2(x * CELL, y * CELL, CELL, CELL)
			if MAIN_COLORS.has(v):
				var mc: Color = MAIN_COLORS[v]
				draw_rect(r.grow(-1), Color(mc.r * 0.35, mc.g * 0.35, mc.b * 0.35, 0.85))
				draw_rect(r.grow(-1), mc, false, 2.0)
			if tex.has("part_" + v):
				draw_texture_rect(tex["part_" + v], r.grow(-CELL * 0.07), false)
			if v == "trap" and trap_kinds.has(str(i)) and TRAP_MARKS.has(trap_kinds[str(i)]):
				_trap_mark(r, TRAP_MARKS[trap_kinds[str(i)]], trap_kinds[str(i)])
	# 入口の外から差しこむ光
	var ent := rooms.find("entrance")
	if ent >= 0 and ent % GW < cols and ent / GW < rows:
		Light.draw(self, rooms, ent, cols, rows, GW, Vector2.ZERO, CELL, maxf(trial_time, 0.0))
	if overlays:
		_draw_overlays()
	if hover >= 0 and trial_time < 0:
		_draw_ghost(_cell_rect(hover))
	if trial_time >= 0:
		_draw_trial()

# 掘ったマスの上に出る「-1魔貨」の小さな文字（上へうかんで消える）
const POP_TIME := 0.9
var pops: Array = []  # {cell, text, t}

func pop_text(c: int, text: String) -> void:
	pops = [{"cell": c, "text": text, "t": 0.0}]  # 出すのは1つだけ（となりの字と重ならないように）
	set_process(true)
	fx_layer.queue_redraw()

# 掘る手ごたえ（ユーザー指示 2026-12-22）：dig＝つるはしと飛びちる土・土けむり、fill＝土がもどる、put＝置いた光、rock＝かたい岩に当たった火花。
# 見せるだけ。上に重ねた fx_layer にだけ描くので、方眼紙ぜんぶは描き直さない
const FX_TIME := {"dig": 0.55, "fill": 0.4, "put": 0.45, "rock": 0.35}
const FX_MAX := 24
var fx: Array = []  # {cell, kind, t}
var fx_layer := Control.new()

func add_fx(c: int, kind: String) -> void:
	fx = fx.filter(func(e): return e.cell != c)
	fx.append({"cell": c, "kind": kind, "t": 0.0})
	if fx.size() > FX_MAX:
		fx.pop_front()
	set_process(true)
	fx_layer.queue_redraw()

# かけらの向き・速さのばらつき（0〜1）。マスと番号で決まる
static func _fx_rnd(c: int, k: int) -> float:
	return fposmod(sin(c * 12.9898 + k * 78.233) * 43758.5453, 1.0)

func _draw_fx() -> void:
	var z := float(CELL)
	for e in fx:
		var p: float = e.t / FX_TIME[e.kind]
		var c := center(e.cell)
		var r := _cell_rect(e.cell)
		match e.kind:
			"dig":
				# 土のふたが4つに割れて、外へとびながら消える
				if p < 0.6:
					var q := p / 0.6
					for k in 4:
						var dir := Vector2(-1 if k % 2 == 0 else 1, -1 if k < 2 else 1)
						var half := z * 0.5 * (1.0 - q * 0.6)
						var at := c + dir * z * (0.25 + 0.4 * q) + Vector2(0, z * 0.5 * q * q)
						fx_layer.draw_rect(Rect2(at - Vector2(half, half) / 2, Vector2(half, half)), Color(0.36, 0.25, 0.2, 1.0 - q))
				_fx_bits(fx_layer, e.cell, c, z, p, 9, [Color("#8a6040"), Color("#6a4630"), Color("#c89a68")], 1.0)
				_fx_dust(fx_layer, e.cell, c + Vector2(0, z * 0.2), z, p, Color(0.85, 0.72, 0.55))
			"fill":
				_fx_dust(fx_layer, e.cell, c, z, p, Color(0.55, 0.42, 0.34))
				_fx_bits(fx_layer, e.cell, c, z, p, 5, [Color("#6a4630"), Color("#8a6040")], 0.6)
			"put":
				fx_layer.draw_rect(r.grow(z * 0.3 * p), Color(1, 0.92, 0.6, 1.0 - p), false, maxf(2, z * 0.1 * (1.0 - p)))
				for k in 6:
					var a := TAU * k / 6.0 + 0.5
					var s := maxf(2, z * 0.13) * (1.0 - p)
					var at := c + Vector2(cos(a), sin(a)) * z * (0.5 + 0.5 * p)
					fx_layer.draw_rect(Rect2(at - Vector2(s, s * 0.3), Vector2(s * 2, s * 0.6)), Color(1, 0.95, 0.7))
					fx_layer.draw_rect(Rect2(at - Vector2(s * 0.3, s), Vector2(s * 0.6, s * 2)), Color(1, 0.95, 0.7))
			"rock":
				_fx_bits(fx_layer, e.cell, c, z, p, 7, [Color("#fff0a0"), Color("#ffb040"), Color("#c8d0dc")], 1.3)
	# つるはしは、いちばん新しい1つだけ（ドラッグで掘っているあいだ、手もとについてくる）
	for k in range(fx.size() - 1, -1, -1):
		var e: Dictionary = fx[k]
		if e.kind in ["dig", "rock"]:
			var q := clampf(e.t / 0.12, 0, 1)
			var a := 1.0 - clampf((e.t - 0.22) / 0.13, 0, 1)
			var turn := lerpf(0.5, -0.45, q * q) if e.kind == "dig" else lerpf(0.5, -0.2, q * q) + 0.35 * clampf((e.t - 0.12) / 0.1, 0, 1)
			var sz := maxf(26.0, z * 1.15)
			if a > 0:
				fx_layer.draw_set_transform(center(e.cell) + Vector2(sz * 0.55, sz * 0.2), -turn, Vector2(-1, 1))
				fx_layer.draw_texture_rect(tex.part_path, Rect2(-sz * 0.2, -sz * 0.9, sz, sz), false, Color(1, 1, 1, a))
				fx_layer.draw_set_transform(Vector2.ZERO, 0, Vector2.ONE)
			break
	_draw_pops(fx_layer)

# 飛びちるかけら：上へはねて、落ちる
static func _fx_bits(on: CanvasItem, cell: int, c: Vector2, z: float, p: float, n: int, colors: Array, power: float) -> void:
	for k in n:
		var a := -PI * (0.08 + 0.84 * _fx_rnd(cell, k))
		var v := z * (0.9 + 0.9 * _fx_rnd(cell, k + 20)) * power
		var at := c + Vector2(cos(a), sin(a)) * v * p + Vector2(0, z * 1.5 * p * p)
		var s := maxf(2, z * (0.09 + 0.1 * _fx_rnd(cell, k + 40)))
		var col: Color = colors[k % colors.size()]
		col.a = clampf(2.0 - p * 2.0, 0, 1)
		on.draw_rect(Rect2((at - Vector2(s, s) / 2).round(), Vector2(s, s)), col)

static func _fx_dust(on: CanvasItem, cell: int, c: Vector2, z: float, p: float, col: Color) -> void:
	for k in 5:
		var a := TAU * (k + _fx_rnd(cell, k + 60)) / 5.0
		on.draw_circle(c + Vector2(cos(a), sin(a) * 0.6) * z * (0.2 + 0.5 * p), z * (0.14 + 0.16 * p), Color(col.r, col.g, col.b, 0.5 * (1.0 - p)))

func _draw_pops(on: CanvasItem) -> void:
	if pops.is_empty():
		return
	var font := get_theme_default_font()
	var fs := clampi(int(CELL * 0.5), 11, 18)
	for p in pops:
		var k: float = p.t / POP_TIME
		var a := clampf(1.4 - k * 1.4, 0, 1)
		var w := float(CELL) * 3
		var pos := Vector2((p.cell % GW) * CELL + CELL / 2.0 - w / 2, (p.cell / GW) * CELL - k * CELL * 0.9 + CELL * 0.3)
		on.draw_string_outline(font, pos, p.text, HORIZONTAL_ALIGNMENT_CENTER, w, fs, 4, Color(0, 0, 0, 0.8 * a))
		on.draw_string(font, pos, p.text, HORIZONTAL_ALIGNMENT_CENTER, w, fs, Color(1.0, 0.82, 0.45, a))

# まわり8マスが歩けるか（隠し扉は壁に見えるので壁あつかい）。roomsOpenAround
static func open_around(rooms: Array, cols: int, rows: int, i: int) -> Dictionary:
	var col := i % GW
	var row := i / GW
	var ok := func(dx: int, dy: int) -> bool:
		var c := col + dx
		var r := row + dy
		if c < 0 or c >= cols or r < 0 or r >= rows:
			return false
		var p: String = rooms[r * GW + c]
		return Core.walkable(p) and p != "secret"
	return {"up": ok.call(0, -1), "down": ok.call(0, 1), "left": ok.call(-1, 0), "right": ok.call(1, 0), "ul": ok.call(-1, -1), "ur": ok.call(1, -1), "dl": ok.call(-1, 1), "dr": ok.call(1, 1)}

static func narrow_walls(ci: CanvasItem, r: Rect2, open: Dictionary) -> void:
	var z := r.size.x
	var pad := maxf(1, z * 0.22)
	var c := Color("#140d1c")
	var x := r.position.x
	var y := r.position.y
	if not open.up: ci.draw_rect(Rect2(x, y, z, pad), c)
	if not open.down: ci.draw_rect(Rect2(x, y + z - pad, z, pad), c)
	if not open.left: ci.draw_rect(Rect2(x, y, pad, z), c)
	if not open.right: ci.draw_rect(Rect2(x + z - pad, y, pad, z), c)
	for p in [Vector2(x, y), Vector2(x + z - pad, y), Vector2(x, y + z - pad), Vector2(x + z - pad, y + z - pad)]:
		ci.draw_rect(Rect2(p, Vector2(pad, pad)), c)

# 盛り土（9スライスの絵 art/room_bank_<作り方>.png、縦4段×横3列）。1マスを4つに分け、たて・よこ・ななめで4分の1ずつえらぶ（drawBankSlices）
static func draw_bank(ci: CanvasItem, r: Rect2, open: Dictionary, narrow: bool, img: Texture2D) -> void:
	if img == null:
		return
	var pw := img.get_width() / 3.0
	var ph := img.get_height() / 4.0
	var z := r.size.x
	var pad := maxf(1, z * 0.22) if narrow else 0.0
	var x := r.position.x
	var y := r.position.y
	var cx := x + z / 2
	var cy := y + z / 2
	for q in [[-1, -1, "up", "left", "ul"], [1, -1, "up", "right", "ur"], [-1, 1, "down", "left", "dl"], [1, 1, "down", "right", "dr"]]:
		var sx: int = q[0]
		var sy: int = q[1]
		var V: bool = not open[q[2]]
		var H: bool = not open[q[3]]
		var col := 0
		var row := 0
		if V and H:
			col = 0 if sx < 0 else 2
			row = 0 if sy < 0 else 2
		elif V:
			col = 1
			row = 0 if sy < 0 else 2
		elif H:
			col = 0 if sx < 0 else 2
			row = 1
		elif narrow or not open[q[4]]:
			col = 0
			row = 3
		else:
			continue
		var x0: float = (x + (pad if H else 0.0)) if sx < 0 else cx
		var x1: float = cx if sx < 0 else x + z - (pad if H else 0.0)
		var y0: float = (y + (pad if V else 0.0)) if sy < 0 else cy
		var y1: float = cy if sy < 0 else y + z - (pad if V else 0.0)
		ci.draw_texture_rect_region(img, Rect2(x0, y0, x1 - x0, y1 - y0), Rect2(col * pw + (0.0 if sx < 0 else pw / 2), row * ph + (0.0 if sy < 0 else ph / 2), pw / 2, ph / 2))

func _cell_rect(i: int) -> Rect2:
	return Rect2((i % GW) * CELL, (i / GW) * CELL, CELL, CELL)

func _inside(i: int) -> bool:
	return i >= 0 and i < rooms.size() and i % GW < cols and i / GW < rows

# 入口からつながっているマス（monster：抜け道も通る）
func _reach(monster: bool) -> PackedByteArray:
	var reach := PackedByteArray()
	reach.resize(rooms.size())
	var start := rooms.find("entrance")
	if start < 0:
		return reach
	reach[start] = 1
	var q: Array = [start]
	var k := 0
	while k < q.size():
		var i: int = q[k]
		k += 1
		for n in _around4(i):
			if rooms[n] != "" and (monster or rooms[n] != "tunnel") and not reach[n]:
				reach[n] = 1
				q.append(n)
	return reach

func _around4(i: int) -> Array:
	var out: Array = []
	var x := i % GW
	for n in [i - 1 if x > 0 else -1, i + 1 if x < GW - 1 else -1, i - GW, i + GW]:
		if _inside(n):
			out.append(n)
	return out

# starts から range 歩以内（through：通れるマスか）
func _zone(starts: Array, limit: int, through: Callable) -> PackedInt32Array:
	var dist := PackedInt32Array()
	dist.resize(rooms.size())
	dist.fill(-1)
	var q: Array = starts.duplicate()
	for i in starts:
		dist[i] = 0
	var k := 0
	while k < q.size():
		var i: int = q[k]
		k += 1
		if dist[i] >= limit:
			continue
		for n in _around4(i):
			if dist[n] < 0 and through.call(n):
				dist[n] = dist[i] + 1
				q.append(n)
	return dist

func _draw_overlays() -> void:
	var font := get_theme_default_font()
	var reach := _reach(false)
	var mreach := _reach(true)
	var z := float(CELL)
	# 入口からつながっていない所は赤（抜け道の先の巣・見張りはのぞく）
	for i in rooms.size():
		if not _inside(i) or rooms[i] == "" or rooms[i] == "tunnel":
			continue
		if not reach[i] and not (mreach[i] and (rooms[i] == "lair" or rooms[i] == "guard")):
			draw_rect(_cell_rect(i), Color(1, 0.35, 0.27, 0.35))
	if painting:
		return
	# 巣の魔物がうろつく所（巣から6歩以内）を赤く、見張りが見回る所（3歩以内）を青くうすく
	var lairs: Array = []
	var guards: Array = []
	for i in rooms.size():
		if _inside(i) and rooms[i] == "lair" and mreach[i]:
			lairs.append(i)
		elif _inside(i) and rooms[i] == "guard" and reach[i]:
			guards.append(i)
	# （持ち場のパーツをえらんだとき・持ち場を指しているときだけ。いつも出すと床の色がにごる）
	var beat: bool = tool in ["lair", "guard", "tunnel"] or (hover >= 0 and rooms[hover] in ["lair", "guard"])
	if lairs.size() and beat:
		var dist := _zone(lairs, ROAM_RANGE, func(n: int) -> bool: return rooms[n] != "")
		for i in rooms.size():
			if dist[i] > 0 and reach[i]:
				draw_rect(_cell_rect(i), Color(1, 0.3, 0.2, 0.28))
	if guards.size() and beat:
		var dist := _zone(guards, GUARD_RANGE, func(n: int) -> bool: return rooms[n] != "" and (reach[n] or rooms[n] == "tunnel"))
		for i in rooms.size():
			if dist[i] > 0 and reach[i]:
				draw_rect(_cell_rect(i), Color(0.3, 0.6, 1, 0.3))
	# いごこち：1歩のストレスが少ない所は緑、多い所は赤。広い通路に白い点、死角に黄色い▲
	if lens == "comfort" and comfort.has("stress"):
		for i in rooms.size():
			if not _inside(i) or rooms[i] == "" or rooms[i] == "entrance":
				continue
			var v = comfort.stress[i]
			if v == null:
				continue
			var r := minf(1.0, float(v) / 0.7)
			draw_rect(_cell_rect(i), Color8(roundi(60 + 190 * r), roundi(200 - 140 * r), 80, 115))
			var c := center(i)
			if comfort.blind[i] and CELL >= 10:
				var r2 := z * 0.22
				draw_colored_polygon(PackedVector2Array([c + Vector2(0, -r2), c + Vector2(r2, r2 * 0.8), c + Vector2(-r2, r2 * 0.8)]), Color("#ffd35a"))
			if comfort.easy[i] and CELL >= 10:
				draw_circle(c, maxf(1.5, z * 0.08), Color(1, 1, 1, 0.8))
	# 魔物のチーム：助け合う巣・見張りを点線で
	for l in links:
		draw_dashed_line(center(int(l[0])), center(int(l[1])), Color(0.63, 0.86, 0.55, 0.85), maxf(1.5, z / 8), maxf(3, z / 4))
	# 転移の魔法陣：2つを紫の点線で。1つだけなら動かないので「あと1つ」
	var pads: Array = []
	for i in rooms.size():
		if _inside(i) and rooms[i] == "warp" and reach[i]:
			pads.append(i)
	if pads.size() == 2:
		draw_dashed_line(center(pads[0]), center(pads[1]), Color(0.78, 0.5, 1.0, 0.9), maxf(1.5, z / 10), maxf(4, z / 3))
	elif pads.size() == 1:
		_unit_tag(center(pads[0]).x, center(pads[0]).y - z * 0.6, "あと1つ", Color("#d0a0ff"))
	# えらんでいるパーツの届く所：からくり舞台は聞こえる所、ふれあい広場は魔物がいてほしくない所
	if hover >= 0 and _inside(hover) and rooms[hover] != "" and tool in ["stage", "plaza"]:
		var far := 4 if tool == "plaza" else Sim.STAGE_RANGE + int(tool_lv / 2)
		var near := _zone([hover], far, func(n: int) -> bool: return rooms[n] != "" and rooms[n] != "tunnel")
		var bad: bool = tool == "plaza" and (lairs + guards).any(func(p): return near[p] >= 0)
		for i in rooms.size():
			if near[i] >= 0:
				draw_rect(_cell_rect(i), Color(1, 0.35, 0.3, 0.28) if bad else Color(0.5, 0.95, 0.75, 0.24))
	# 人の流れ：よく通る所ほど赤く、帰った所に印
	if lens == "flow" and flow.has("pass") and int(flow.max) > 0:
		for i in rooms.size():
			var p: int = flow.pass[i]
			if p <= 0 or not _inside(i):
				continue
			var r := float(p) / float(flow.max)
			draw_rect(_cell_rect(i), Color(1, (220 - 170 * r) / 255.0, 60 / 255.0, 0.18 + 0.5 * r))
		var ends := {}
		for e in flow.ends:
			var m: Dictionary = ends.get(int(e.cell), {})
			m[e.outcome] = m.get(e.outcome, 0) + 1
			ends[int(e.cell)] = m
		for cell in ends:
			var best := ""
			var count := 0
			for k in ends[cell]:
				if ends[cell][k] > count:
					best = k
					count = ends[cell][k]
			var rad := maxf(2, z * (0.18 + 0.3 * minf(1, count / (maxf(1, flow_n) * 0.15))))
			draw_circle(center(cell), rad, FLOW_COLORS.get(best, Color.WHITE))
			draw_arc(center(cell), rad, 0, TAU, 20, Color("#140f18"), 1.0)
	# 魔物の数の札（×N。0匹は赤）
	if CELL >= 10:
		var fs := maxi(9, roundi(z * 0.42))
		for key in posts:
			var c := int(key)
			var n: int = int(posts[key])
			var label := "×%d" % n
			var w := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x + fs * 0.6
			var h := fs * 1.25
			var cx := minf(cols * z - w / 2, (c % GW + 0.85) * z)
			var cy := maxf(h / 2, (c / GW) * z + h * 0.1)
			var rr := Rect2(cx - w / 2, cy - h / 2, w, h)
			var box := StyleBoxFlat.new()
			box.bg_color = Color(0.1, 0.063, 0.133, 0.88) if n else Color(0.35, 0.12, 0.12, 0.88)
			box.border_color = Color("#c9a85a") if n else Color("#e8806a")
			box.set_border_width_all(1)
			box.set_corner_radius_all(int(h / 2))
			draw_style_box(box, rr)
			draw_string(font, Vector2(rr.position.x, cy + fs * 0.36), label, HORIZONTAL_ALIGNMENT_CENTER, w, fs, Color("#fff3d8") if n else Color("#ffd0c0"))
	# 入口・宝箱・ボスの名前（マスの下。ためしに営業のあいだは人が見えるように消す）
	if CELL >= 20 and trial_time < 0:
		var ns := clampi(int(z * 0.4), 11, 16)
		for i in rooms.size():
			if not _inside(i) or not MAIN_NAMES.has(rooms[i]):
				continue
			var nm: String = MAIN_NAMES[rooms[i]]
			var nw := ns * nm.length() + 6.0
			var last_row: bool = i / GW == rows - 1
			var np := Vector2(clampf(center(i).x - nw / 2, 0, cols * z - nw), _cell_rect(i).position.y - ns - 3 if last_row else _cell_rect(i).end.y)
			draw_rect(Rect2(np, Vector2(nw, ns + 3)), Color(0.07, 0.04, 0.1, 0.85))
			draw_string(font, np + Vector2(0, ns), nm, HORIZONTAL_ALIGNMENT_CENTER, nw, ns, MAIN_COLORS[rooms[i]])
	# 見つかった課題の番号の札（形を変えたら うすく＝前の結果）
	if trial_time < 0:
		var r := maxf(7, z * 0.42)
		var a := 0.45 if issues_stale else 1.0
		for k in issues.size():
			var it: Dictionary = issues[k]
			var c := center(int(it.cell)) + Vector2(0, -r * 0.6)
			draw_rect(Rect2(c.x - 1, c.y, 2, r * 1.4), Color(0.1, 0.07, 0.125, a))
			var col: Color = ISSUE_COLORS.get(it.kind, Color("#d0a050"))
			col.a = a
			draw_circle(c, r, col)
			draw_arc(c, r, 0, TAU, 24, Color(0.1, 0.07, 0.125, a), 2.0)
			var fs2 := roundi(r * 1.2)
			draw_string(font, Vector2(c.x - r, c.y + fs2 * 0.36), str(k + 1), HORIZONTAL_ALIGNMENT_CENTER, r * 2, fs2, Color(1, 0.97, 0.91, a))
	if focus >= 0:
		draw_dashed_line_rect(_cell_rect(focus).grow(3))
	if cursor >= 0:
		draw_rect(_cell_rect(cursor).grow(-1), Color("#fff6e3"), false, 2.0)

func draw_dashed_line_rect(r: Rect2) -> void:
	var gold := Color("#f0c75e")
	var pts := [r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y), r.position]
	for k in 4:
		draw_dashed_line(pts[k], pts[k + 1], gold, 3.0, 4.0)

func center(c: int) -> Vector2:
	return Vector2((c % GW) * CELL + CELL / 2.0, (c / GW) * CELL + CELL / 2.0)

func _room_pos(room) -> Vector2:
	return center(int(trial_plan.map.rooms[int(room)].cell))

# patrolPosition：とまっている（visit）か、つぎのマスへ歩いている（moving）か
func _trial_pos(a: Dictionary, t: float) -> Dictionary:
	var v: Array = a.visits
	if v.is_empty() or t < v[0].arrive:
		return {}
	for k in v.size():
		if t <= v[k].leave:
			return {"room": v[k].room, "visit": v[k], "moving": false, "p": _room_pos(v[k].room)}
		if k + 1 < v.size() and t < v[k + 1].arrive:
			var f: float = (t - v[k].leave) / (v[k + 1].arrive - v[k].leave)
			if v[k + 1].get("jump", false):
				f = 0.0 if f < 0.5 else 1.0
			return {"moving": true, "p": _room_pos(v[k].room).lerp(_room_pos(v[k + 1].room), f)}
	return {}

const EMOTES := {
	"surprise": ["..#..", "..#..", "..#..", "..#..", ".....", "..#.."],
	"heart": [".#.#.", "#####", "#####", ".###.", "..#.."],
	"note": ["..##.", "..#.#", "..#..", ".##..", ".##.."],
	"angry": ["#.#.#", ".###.", "##.##", ".###.", "#.#.#"],
	"dots": [".....", ".....", "#.#.#", ".....", "....."],
}
const EMOTE_COLORS := {"surprise": "#e8503c", "heart": "#e86890", "note": "#3a8a5a", "angry": "#e8503c", "dots": "#5a5060"}

func _emote(id: String, x: float, y: float, px: float) -> void:
	var rows: Array = EMOTES[id]
	var w := 7 * px
	var h := (rows.size() + 2) * px
	var left := roundf(x - w / 2)
	var top := roundf(y - h)
	draw_rect(Rect2(left - px, top - px, w + 2 * px, h + 2 * px), Color("#1a1220"))
	draw_rect(Rect2(left, top, w, h), Color("#f8f4e8"))
	draw_rect(Rect2(left + 3 * px, top + h, px, px), Color("#f8f4e8"))
	for j in rows.size():
		for i in 5:
			if rows[j][i] == "#":
				draw_rect(Rect2(left + (i + 1) * px, top + (j + 1) * px, px, px), Color(EMOTE_COLORS[id]))

# 体力のバー（緑）
func _hp_bar(x: float, y: float, w: float, hp: float, px: float) -> void:
	var h := maxf(2, px * 2)
	var left := roundf(x - w / 2)
	var top := roundf(y)
	var fill := roundf(w * clampf(hp, 0, 1))
	draw_rect(Rect2(left - 1, top - 1, roundf(w) + 2, h + 2), Color("#140c1c"))
	draw_rect(Rect2(left, top, roundf(w), h), Color("#2a3a2e"))
	draw_rect(Rect2(left, top, fill, h), Color("#4cc86e"))
	draw_rect(Rect2(left, top, fill, maxf(1, px * 0.5)), Color(1, 1, 1, 0.35))

func _shadow(x: float, y: float, size: float, ring := Color(0, 0, 0, 0)) -> void:
	draw_set_transform(Vector2(x, y), 0, Vector2(1, 0.36))
	draw_circle(Vector2.ZERO, size * 0.34, Color(0, 0, 0, 0.42))
	if ring.a > 0.01:
		draw_arc(Vector2.ZERO, size * 0.36, 0, TAU, 18, ring, 2.0)
	draw_set_transform(Vector2.ZERO)

func _unit_tag(x: float, y: float, label: String, col: Color) -> void:
	var f := get_theme_default_font()
	var fs := clampi(int(CELL * 0.42), 11, 15)
	draw_string_outline(f, Vector2(x - 40, y), label, HORIZONTAL_ALIGNMENT_CENTER, 80, fs, 4, Color(0, 0, 0, 0.92))
	draw_string(f, Vector2(x - 40, y), label, HORIZONTAL_ALIGNMENT_CENTER, 80, fs, col)

func _ps(id: String, dir: String, f: int, x: float, foot: float, size: float, alpha := 1.0, mod := Color(1, 1, 1)) -> void:
	var t := PS.texture(id, dir, f)
	if t != null:
		draw_texture_rect(t, Rect2(roundf(x) - size / 2, roundf(foot) - size * 31 / 32, size, size), false, Color(mod.r, mod.g, mod.b, alpha))

func _spark(x: float, y: float, time: float, px: float) -> void:
	var k := int(floor(time * 12)) % 2
	var sz := px * (3 if k else 2)
	var c := Color("#f8f0a0") if k else Color("#f0c75e")
	draw_rect(Rect2(x - px / 2, y - sz * 2, px, sz * 4), c)
	draw_rect(Rect2(x - sz * 2, y - px / 2, sz * 4, px), c)
	for d in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
		draw_rect(Rect2(x + d.x * sz, y + d.y * sz, px, px), c)

func _puff(x: float, y: float, p: float, z: float) -> void:
	var sz := maxf(2, z * 0.12)
	for i in 6:
		var an := i / 6.0 * PI * 2
		draw_rect(Rect2(x + cos(an) * p * z * 0.8 - sz / 2, y + sin(an) * p * z * 0.6 - sz / 2, sz, sz), Color(0.94, 0.925, 0.88, 1 - p))

func _soul(x: float, y: float, alpha: float, px: float) -> void:
	var rows := ["..#..", ".###.", "#####", "#####", ".###."]
	for j in 5:
		for i in 5:
			if rows[j][i] == "#":
				draw_rect(Rect2(x + (i - 2.5) * px * 1.5, y + (j - 2.5) * px * 1.5, px * 1.5, px * 1.5), Color(0.79, 0.63, 1, maxf(0, alpha)))

var trial_speed := 1.0
var trial_paused := false

# drawRoomsUnits の書き写し
func _draw_trial() -> void:
	var plan := trial_plan
	var time := trial_time
	var z := float(CELL)
	var size := maxf(18, z * 1.65)
	var px := maxf(1, roundf(size / 16))
	var units: Array = []  # [y, Callable]
	var fighting := {}
	for a in plan.adventurers:
		var pos := _trial_pos(a, time)
		if not pos.is_empty() and not pos.moving and (pos.visit.event == "win" or pos.visit.event == "fall"):
			fighting[str(pos.visit.get("opponent", ""))] = {"a": a, "v": pos.visit}
	for k in plan.monsters.size():
		var m: Dictionary = plan.monsters[k]
		if m.fallAt != null and time >= m.fallAt:
			if time < m.fallAt + 0.8:
				var at := _room_pos(PatrolCore.monsterAt(m, m.fallAt).a)
				var pp: float = (time - m.fallAt) / 0.8
				units.append([at.y, func(): _puff(at.x, at.y, pp, z)])
			continue
		var f = fighting.get(m.id)
		var spot := PatrolCore.monsterAt(m, time)
		var ra := _room_pos(spot.a)
		var rb := _room_pos(spot.b)
		var off: float = ((k % 3) - 1) * z * 0.22
		var off_y: float = ((int(k / 3) % 2) - 0.5) * z * 0.18
		var mp: Dictionary = FM.pose(f.v, "foe", time) if f != null else {}
		var x: float = ra.x + mp.dx * z + FM.shake(mp, time, px) if f != null else ra.x + (rb.x - ra.x) * spot.p + off
		var y: float = ra.y + z * 0.2 if f != null else ra.y + (rb.y - ra.y) * spot.p + z * 0.25 + off_y
		var key_id := str(m.key).split(":lv")[0]
		var id := key_id if PS.IDS.has(key_id) else "slime"
		var moving: bool = spot.get("moving", false)
		var dir := "left" if f != null else (PS.facing(rb.x - ra.x, rb.y - ra.y, "down") if moving else str(trial_mface.get(m.id, "down")))
		trial_mface[m.id] = dir
		var hp := PatrolCore.unitHp(plan, m.id, time)
		var lift := -size * 0.25 if id == "bat" else 0.0
		var fr := int(mp.get("frame", 0))
		if fr == 0:
			fr = int(floor(time * (7 if moving else 3) + k)) % 4
		units.append([y, func():
			_shadow(x, y, size, Color(0.82, 0.45, 0.95, 0.72))
			_ps(id, dir, fr, x, y + lift, size, 1.0, FM.modulate(mp) if f != null else Color(1, 1, 1))
			_hp_bar(x, y + lift - size * 0.85, size * 0.6, hp, px)
			if f != null:
				FM.draw_attack(self, Vector2(x, y + lift), size, -1, mp, FM.FOE_STYLE.get(id, ""))
				FM.draw_impact(self, Vector2(x, y + lift - size * 0.5), size, mp)])
	if plan.boss != null and int(plan.boss.room) >= 0:
		var r := _room_pos(plan.boss.room)
		var f = fighting.get("boss")
		var id: String = PS.BOSS.get(plan.boss.race, "boss_slime")
		var big := size * 1.45
		var bp: Dictionary = FM.pose(f.v, "foe", time) if f != null else {}
		var x: float = r.x + (bp.dx * z + FM.shake(bp, time, px) if f != null else 0.0)
		var y: float = r.y + z * 0.35
		var hp := PatrolCore.unitHp(plan, "boss", time)
		var fr := int(floor(time * 1.5)) % 2
		units.append([y, func():
			_shadow(x, y, big, Color(1.0, 0.82, 0.35, 0.85))
			_ps(id, "left" if f != null else "down", fr, x, y, big, 1.0, FM.modulate(bp) if f != null else Color(1, 1, 1))
			_hp_bar(x, y - big * 0.9, big * 0.6, hp, px)
			if f != null:
				FM.draw_slash(self, Vector2(x, y), big, -1, bp)
				FM.draw_impact(self, Vector2(x, y - big * 0.5), big, bp)])
	var n_adv: int = plan.adventurers.size()
	for i in n_adv:
		var a: Dictionary = plan.adventurers[i]
		var pos := _trial_pos(a, time)
		if pos.is_empty():
			if a.fate == "defeated" and time > a.end and time < a.end + 1.8:
				var r := _room_pos(a.visits[a.visits.size() - 1].room)
				var q: float = (time - a.end) / 1.8
				units.append([1e9, func():
					_soul(r.x, r.y - q * z * 1.6, 1 - q, px)
					_unit_tag(r.x, r.y - q * z * 1.6 - 10, "倒れた", Color("#ef7a6a"))])
			continue
		var x: float = pos.p.x
		var y: float = pos.p.y + z * 0.3
		var in_fight: bool = not pos.moving and (pos.visit.event == "win" or pos.visit.event == "fall")
		var ap: Dictionary = FM.adv_pose(pos.visit, time) if not pos.moving else {}
		if not ap.is_empty():
			x += ap.dx * z + FM.shake(ap, time, px)
		elif not pos.moving:
			var c := _room_pos(pos.room)
			var an := float(i) / maxf(1, n_adv) * PI * 2 + 0.6
			var rr := z * 0.22 if n_adv > 1 else 0.0
			x = c.x + cos(an) * rr
			y = c.y + sin(an) * rr * 0.8 + z * 0.3
		var prev = trial_prev.get(a.id)
		trial_prev[a.id] = Vector2(x, y)
		var dir := "right" if in_fight else (PS.facing(x - prev.x, y - prev.y, str(trial_face.get(a.id, "down"))) if prev != null else "down")
		trial_face[a.id] = dir
		var fr := int(floor(time * 9 + i)) % 4 if pos.moving else int(ap.get("frame", 0))
		var v = pos.get("visit")
		if v == null:
			for q in a.visits:
				if q.leave <= time:
					v = q
			if v == null:
				v = a.visits[0]
		var pr: float = 1.0 if pos.moving else minf(1, (time - v.arrive) / maxf(0.01, v.leave - v.arrive))
		var hp: float = v.hpBefore + (v.hpAfter - v.hpBefore) * pr
		var look_k := -1
		for q in a.visits.size():
			if a.visits[q].event == "look" and a.visits[q].leave >= a.end - 0.5:
				look_k = q
				break
		var home: bool = pos.moving and a.fate != "defeated" and a.visits.find(v) > look_k
		var ev := str(v.event)
		var emote := ""
		var tag := ""
		var tag_col := Color("#ffe37a")
		if not pos.moving and ev == "fall":
			tag = "倒れた"; tag_col = Color("#ef7a6a")
		elif not pos.moving and ev == "loot":
			emote = "note"; tag = "宝！"; tag_col = Color("#ffd859")
		elif hp < 0.38:
			tag = "ピンチ" if not home else "逃げる！"; tag_col = Color("#ffb060")
		elif home:
			tag = "帰還" if a.get("reason") == "satisfied" else "逃げる"; tag_col = Color("#7fd38a") if a.get("reason") == "satisfied" else Color("#d0b0ff")
		if not pos.moving and ev in ["trap", "pit", "locked", "secret", "dark"]: emote = "surprise"
		elif not pos.moving and ev == "win" and Core.truthy(v.get("surprise")): emote = "surprise"
		elif not pos.moving and ev in ["sticky", "mirage", "warp", "scared"]: emote = "surprise"
		elif not pos.moving and ev in ["heal", "rest", "pray", "plaza"]: emote = "heart"
		elif not pos.moving and ev == "song": emote = "note"
		elif float(v.get("stress", 0)) >= 0.8: emote = "angry"
		elif home and a.get("reason") == "satisfied": emote = "note"
		elif home and a.get("reason") == "bored": emote = "dots"
		if not pos.moving and v.has("chains"):  # 連携が決まった：名前を大きく見せる
			tag = Core.CHAIN_INFO[v.chains[0]].name + "！"; tag_col = Color("#8fe8ff")
		var hop := absf(sin(time * 10 + i)) * px if pos.moving else 0.0
		var mood := Mood.at(a, time)
		var art: String = PS.ADVENTURER.get(a.get("job", "normal"), "adv_explorer")
		units.append([y, func():
			_shadow(x, y, size, Color(0.55, 0.92, 1.0, 0.85))
			_ps(art, dir, fr, x, y - hop, size, 1.0, FM.modulate(ap) if not ap.is_empty() else Color(1, 1, 1))
			if not pos.moving and FM.RISE.has(ev):
				FM.draw_rise(self, Vector2(x, y), size, time, FM.RISE[ev])
			_hp_bar(x, y - size - 4, size * 0.7, hp, px)
			if tag != "":
				_unit_tag(x, y - size - 10, tag, tag_col)
			if not ap.is_empty():
				FM.draw_attack(self, Vector2(x, y), size, 1, ap, str(a.get("job", "")))
				FM.draw_impact(self, Vector2(x, y - size * 0.5), size, ap)
			if not mood.is_empty():  # 札（ピンチなど）が出ているときは、その上に出す
				Mood.draw(self, Vector2(x, y - size - (6 if tag == "" else 26)), size * 0.95, mood)
			elif emote != "":
				_emote(emote, x + size * 0.35, y - size - 7 - px * 2, maxf(1, roundf(px * 0.8)))])
	units.sort_custom(func(p1, p2): return p1[0] < p2[0])
	for u in units:
		u[1].call()
	# いまのできごと（いちばん新しいもの）
	var text := "冒険者がやってきた！"
	for e in trial_events:
		if e.t <= time:
			text = e.text
	if text != trial_shown:
		trial_shown = text
		trial_log.emit(text)

func _process(delta: float) -> void:
	if not pops.is_empty():
		for p in pops:
			p.t += delta
		pops = pops.filter(func(p): return p.t < POP_TIME)
		fx_layer.queue_redraw()
	if not fx.is_empty():
		for e in fx:
			e.t += delta
		fx = fx.filter(func(e): return e.t < FX_TIME[e.kind])
		fx_layer.queue_redraw()
	if trial_time < 0:
		return
	if not trial_paused:
		trial_time = minf(trial_plan.duration, trial_time + minf(0.1, delta) * trial_speed)
	queue_redraw()
	if trial_time >= trial_plan.duration:
		stop_trial(true)

func start_trial(plan: Dictionary, events: Array) -> void:
	trial_plan = plan
	trial_events = events
	trial_face = {}
	trial_prev = {}
	trial_mface = {}
	trial_shown = ""
	trial_time = 0.0
	set_process(true)

# show：最後まで見た（または途中で押した）ら trial_done
func stop_trial(show := false) -> void:
	var was := trial_time >= 0
	trial_time = -1.0
	trial_plan = {}
	queue_redraw()
	if was and show:
		trial_done.emit()

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.pressed and trial_time >= 0:
			stop_trial(true)
			accept_event()
			return
		# ホイールで拡大・縮小、まん中ボタンのドラッグでうごかす
		if mb.pressed and mb.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			zoom_request.emit(1 if mb.button_index == MOUSE_BUTTON_WHEEL_UP else -1, mb.position)
			accept_event()
			return
		if mb.button_index == MOUSE_BUTTON_MIDDLE:
			panning = mb.pressed
			accept_event()
			return
		if mb.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
			if mb.pressed:
				painting = true
				erase = mb.button_index == MOUSE_BUTTON_RIGHT
				changed = false
				if external:
					stroke_started.emit()
				else:
					get_parent().call("remember")
				_paint(cell_at(mb.position))
			else:
				painting = false
				if changed:
					painted.emit()
			accept_event()
	elif event is InputEventMouseMotion:
		if panning:
			pan_request.emit((event as InputEventMouseMotion).relative)
			return
		var c := cell_at((event as InputEventMouseMotion).position)
		if c != hover:
			hover = c
			hovered.emit(c)
			queue_redraw()
		if painting:
			_paint(c)

func _paint(c: int) -> void:
	if c < 0:
		return
	if external:
		paint_cell.emit(c, erase)
		return
	var v := "" if erase or tool == "erase" else tool
	if v == "entrance":
		var x := c % GW
		var y := c / GW
		if not (x == 0 or y == 0 or x == cols - 1 or y == rows - 1):
			return
	if rooms[c] == v:
		return
	# 入口とボスは1つだけ。置き直すと前の場所は床になる
	if v == "entrance" or v == "boss":
		var old := rooms.find(v)
		if old >= 0:
			rooms[old] = "path"
	# 入口は消せない（置き直す）
	if rooms[c] == "entrance" and v != "entrance":
		return
	rooms[c] = v
	changed = true
	queue_redraw()
