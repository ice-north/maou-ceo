extends Control
# 方眼紙（中を作る画面のまん中）。マスを描き、ドラッグで塗る。作るときは2D、見るときは3D（patrol_view.gd）

signal painted  # 形が変わった（ドラッグを離したとき）
signal hovered(cell: int)
signal stroke_started  # ドラッグをはじめた（external のとき）
signal paint_cell(cell: int, erase: bool)
signal let_go(cell: int)  # ボタンを離した所（「動かす」で置く）
signal zoom_request(step: int, at: Vector2)
signal pan_request(rel: Vector2)
signal pad_used  # ゲームパッドで、方眼紙をえらんだ（pad.gd）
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
var floor_i := 0  # 見せている階（0＝はじめの階、1＝次の階）。ほかの階の物は、窓の外の遠くに描かれるので見えない
func base() -> int:
	return floor_i * Core.GRID_CELLS

# 見せている階での、上からの行
func _row(i: int) -> int:
	return i / GW - floor_i * Core.GRID_H

var rooms: Array = []
# ワナの種類（マスの番号→種類。矢のワナは書かない）。ワナのマスに小さな印をつける
var trap_kinds: Dictionary = {}
var guide_floor := false  # 床の上のマスも光らせる（宝箱を動かす案内）
var guide: Array = []  # 光らせるマス
const TRAP_MARKS := {"poison": ["毒", Color("#6fae2c")], "weight": ["重", Color("#c8683c")], "seal": ["封", Color("#5a78e0")], "curse": ["呪", Color("#9a4cc8")], "double": ["二", Color("#3c9a5a")]}
var rumors: Dictionary = {}  # 街のうわさ（d.rumors）。中を作る画面で、しかけのマスに目の印をつける
var comfort: Dictionary = {}
var tool := "path"
var painting := false
var erase := false
var changed := false
var hover := -1
var carry := -1  # 「動かす」で持ち上げている物のマス

var tex := {}

# 色分けと札（中を作る画面だけ。overlays が true のとき描く）
var overlays := false
var lens := ""  # "" / "comfort"（いごこち）/ "flow"（人の流れ）
var flow := {}  # Sim.flow の結果（人の流れ）
var lost_at := {}  # 帰り道で迷った場所→人数（DungeonSim の lostAt）。人の流れのとき「？人数」の札を出す
var forks := {}  # 分かれ道でえらばれた数（DungeonSim の forks）。人の流れのとき、道の口に矢印と割合を出す
var flow_n := 0  # 予想の人数
var links: Array = []  # Sim.teamLinks
var posts := {}  # Core.postMonsters
var issues: Array = []  # Sim.issues（番号の札）
var issues_stale := false
var focus := -1
var marks: Array = []  # focus のほかに、いっしょに囲むマス（直した所がいくつもあるとき）
var bad := false  # いま指しているマスに、えらんだパーツを置けない（中を作る画面が決める）
var tool_lv := 1  # からくり舞台の届く広さ（ゴブリンのLv）
const PS = preload("res://scripts/pixel_sprites.gd")
const Sim = preload("res://scripts/dungeon_sim.gd")
const Mood = preload("res://scripts/mood_bubble.gd")
const Light = preload("res://scripts/entrance_light.gd")
const Core = preload("res://scripts/core/company_core.gd")
const ROAM_RANGE := 6
const GUARD_RANGE := 3
const FLOW_COLORS := {"satisfied": Color("#38b071"), "pinch": Color("#e09a2e"), "stressed": Color("#b070f0"), "bored": Color("#a8b2c4"), "defeated": Color("#e8503c")}
const ISSUE_COLORS := {"fell": Color("#e8503c"), "empty": Color("#a8b2c4"), "grabbed": Color("#f0c75e"), "lost": Color("#b070f0"), "defeated": Color("#e8503c"), "stressed": Color("#b070f0"), "bored": Color("#a8b2c4"), "deadEnd": Color("#e09a2e"), "trap": Color("#d0a050"), "bossDown": Color("#f0c75e"), "guarded": Color("#f0c75e"), "lonelyChest": Color("#6aa8d8"), "unseen": Color("#6aa8d8")}

func _ready() -> void:
	for name in ["room_floor_cave", "room_floor_ruin", "room_floor_tower", "room_floor_castle", "room_rock_cave", "room_chest_open", "unit_adv_explorer", "unit_adv_treasure", "unit_adv_warrior", "unit_slime", "unit_boss_slime"]:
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
	return base() + y * GW + x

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
const FLOOR_LIGHT := {"cave": Color(1.15, 1.12, 1.08), "ruin": Color(1.15, 1.15, 1.1), "tower": Color(1.6, 1.55, 1.75), "castle": Color(1.5, 1.35, 1.4)}
const MAIN_COLORS := {"entrance": Color("#55e08a"), "treasure": Color("#ffd859"), "boss": Color("#ff6b6b"), "lair": Color("#c87aff"), "trap": Color("#ff9f43"), "backtrap": Color("#6fa8ff"), "ambush": Color("#5fd08a"), "guard": Color("#70c8ff")}
const MAIN_NAMES := {"entrance": "入口", "treasure": "宝箱", "boss": "ボス"}

# 押す前の見本：えらんでいるパーツを うすく重ねる。置けない所は赤い枠とばつ
# うわさの目：場所を知られている しかけ（赤いほど広まっている）。動かしたあとの古いうわさは、灰色の目
const RUMOR_BAD := ["trap", "pit", "backtrap", "ambush", "warp", "mirage", "bell"]
func _rumor_mark(c: int, e: Array) -> void:
	if not RUMOR_BAD.has(e[0]) or not _inside(c) or rooms.size() <= c:
		return
	var r := _cell_rect(c)
	var old: bool = rooms[c] != e[0]
	var col := Color("#9aa0b4") if old else Color("#ffd35a").lerp(Color("#ff5a4a"), clampf((float(e[1]) - 20) / 60, 0, 1))
	var s := CELL * 0.2
	var o := r.position + Vector2(CELL * 0.27, CELL * 0.2)
	var top := PackedVector2Array()
	for k in 9:
		top.append(o + Vector2(lerpf(-s, s, k / 8.0), -sin(PI * k / 8.0) * s * 0.75))
	for k in 9:
		top.append(o + Vector2(lerpf(s, -s, k / 8.0), sin(PI * k / 8.0) * s * 0.75))
	draw_circle(o, s * 1.25, Color(0.06, 0.04, 0.1, 0.85))
	draw_colored_polygon(top, col)
	draw_circle(o, s * 0.42, Color("#1a1026"))

# 分かれ道：道の口へ向かう矢印と、その道をえらんだ割合
func _fork_mark(key: String, e: Dictionary) -> void:
	var z := float(CELL)
	var font := get_theme_default_font()
	var from := center(int(key.get_slice("-", 0)))
	var to := center(int(key.get_slice("-", 1)))
	var share := forkShare(e)
	var dir := (to - from).normalized()
	var side := Vector2(-dir.y, dir.x)
	var s := z * (0.3 + 0.25 * share)
	var o := from.lerp(to, 0.5)
	var col := Color("#8fe0ff").lerp(Color("#fff3a0"), share)
	var tip := PackedVector2Array([o + dir * s, o + side * s * 0.75 - dir * s * 0.5, o - side * s * 0.75 - dir * s * 0.5])
	draw_colored_polygon(tip, Color("#140f18"))
	draw_colored_polygon(PackedVector2Array(Array(tip).map(func(p): return o + (p - o) * 0.78)), col)
	var fs := maxi(10, roundi(z * 0.5))
	var label := "%d%%" % roundi(share * 100)
	var w := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var at := to + dir * (z * 0.15 + absf(dir.x) * w / 2 + absf(dir.y) * fs / 2) + Vector2(-w / 2, fs * 0.36)
	draw_string_outline(font, at, label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 5, Color("#140f18"))
	draw_string(font, at, label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)

static func forkShare(e: Dictionary) -> float:
	var n := 0
	var all := 0
	for t in e:
		n += int(e[t][0])
		all += int(e[t][1])
	return float(n) / maxi(1, all)

func _draw_ghost(r: Rect2) -> void:
	if carry >= 0:
		draw_rect(_cell_rect(carry), Color(0.05, 0.02, 0.16, 0.55))  # 持ち上げた所は、うすく
		draw_rect(_cell_rect(carry), Color("#ffd36e"), false, 2.0)
	if not external or tool != "path":
		var t: Texture2D = tex.get("part_" + (rooms[carry] if carry >= 0 else tool))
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
			var i := base() + y * GW + x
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
	for i in guide:  # ミルカの見本の道（1つめのダンジョンを掘る案内）
		if rooms[i] == "" or guide_floor:
			var gr := Rect2((i % GW) * CELL, (i / GW) * CELL, CELL, CELL)
			draw_rect(gr, Color(1, 0.85, 0.4, 0.26))
			draw_rect(gr.grow(-1.5), Color(1, 0.88, 0.5, 0.75), false, 1.5)
	# うすい方眼
	for x in cols + 1:
		draw_line(Vector2(x * CELL, 0), Vector2(x * CELL, rows * CELL), Color(1, 1, 1, 0.09))
	for y in rows + 1:
		draw_line(Vector2(0, y * CELL), Vector2(cols * CELL, y * CELL), Color(1, 1, 1, 0.09))
	# 床と土の境目
	var ew := maxf(2.0, CELL / 12.0)
	for y in rows:
		for x in cols:
			var i := base() + y * GW + x
			if rooms[i] == "":
				continue
			var p := Vector2(x, y) * CELL
			for e in [[-GW, y > 0, Rect2(p, Vector2(CELL, ew))], [GW, y + 1 < rows, Rect2(p + Vector2(0, CELL - ew), Vector2(CELL, ew))], [-1, x > 0, Rect2(p, Vector2(ew, CELL))], [1, x + 1 < cols, Rect2(p + Vector2(CELL - ew, 0), Vector2(ew, CELL))]]:
				if not e[1] or rooms[i + e[0]] == "":
					draw_rect(e[2], EDGE)
	# 置いた物。大事な物は、色のついた下じきと枠
	for y in rows:
		for x in cols:
			var i := base() + y * GW + x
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
	if floor_i == 0 and ent >= 0 and ent % GW < cols and ent / GW < rows:
		Light.draw(self, rooms, ent, cols, rows, GW, Vector2.ZERO, CELL, 0.0)
	if overlays:
		_draw_overlays()
		for key in rumors:
			_rumor_mark(int(key), rumors[key])
	if hover >= 0:
		_draw_ghost(_cell_rect(hover))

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
		var pos := Vector2((p.cell % GW) * CELL + CELL / 2.0 - w / 2, _row(p.cell) * CELL - k * CELL * 0.9 + CELL * 0.3)
		on.draw_string_outline(font, pos, p.text, HORIZONTAL_ALIGNMENT_CENTER, w, fs, 4, Color(0, 0, 0, 0.8 * a))
		on.draw_string(font, pos, p.text, HORIZONTAL_ALIGNMENT_CENTER, w, fs, Color(1.0, 0.82, 0.45, a))

# カーソルを1マスうごかす（矢印キー・ゲームパッド）。はじめは入口から。はしの外へは出ず、false を返す
func pad_step(dir: Vector2i) -> bool:
	if cursor < 0:
		var e := rooms.find("entrance" if floor_i == 0 else "landing", base())
		cursor = e if e >= 0 and e / Core.GRID_CELLS == floor_i else base()
	else:
		var x := cursor % GW + dir.x
		var y := _row(cursor) + dir.y
		if x < 0 or y < 0 or x >= cols or y >= rows:
			return false
		cursor = base() + y * GW + x
	# 拡大しているとき：窓の外に出たら、方眼紙のほうをずらす
	var board := get_parent() as Control
	var r := _cell_rect(cursor)
	r.position += position
	var by := Vector2.ZERO
	for ax in 2:
		by[ax] = maxf(0.0, -r.position[ax]) - maxf(0.0, r.end[ax] - board.size[ax])
	if by != Vector2.ZERO:
		pan_request.emit(by)
	queue_redraw()
	return true

func pad_rect() -> Rect2:
	if cursor < 0:
		pad_step(Vector2i.ZERO)
	return get_global_transform() * _cell_rect(cursor)

func _cell_rect(i: int) -> Rect2:
	return Rect2((i % GW) * CELL, _row(i) * CELL, CELL, CELL)

func _inside(i: int) -> bool:
	return i >= 0 and i < rooms.size() and i % GW < cols and (i / GW) % Core.GRID_H < rows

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
		for n in _around4(i) + ([Core.stairMate(rooms, i)] if Core.stairMate(rooms, i) >= 0 else []):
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
		if not reach[i] and not (mreach[i] and Core.POST_PARTS.has(rooms[i])):
			draw_rect(_cell_rect(i), Color(1, 0.35, 0.27, 0.35))
	if painting:
		return
	# 巣の魔物がうろつく所（巣から6歩以内）を赤く、見張りが見回る所（3歩以内）を青くうすく
	var lairs: Array = []
	var guards: Array = []
	var lurks: Array = []
	for i in rooms.size():
		if _inside(i) and rooms[i] == "ambush" and mreach[i]:
			lurks.append(i)
		if _inside(i) and rooms[i] == "lair" and mreach[i]:
			lairs.append(i)
		elif _inside(i) and rooms[i] == "guard" and reach[i]:
			guards.append(i)
	# （持ち場のパーツをえらんだとき・持ち場を指しているときだけ。いつも出すと床の色がにごる）
	var beat: bool = tool in ["lair", "guard", "tunnel", "ambush"] or (hover >= 0 and Core.POST_PARTS.has(rooms[hover]))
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
	if lurks.size() and beat:  # 伏兵がとび出す所（3歩以内）は緑
		var dist := _zone(lurks, Sim.LURK_RANGE, func(n: int) -> bool: return rooms[n] != "")
		for i in rooms.size():
			if dist[i] > 0 and reach[i]:
				draw_rect(_cell_rect(i), Color(0.3, 0.95, 0.5, 0.26))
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
	if hover >= 0 and _inside(hover) and rooms[hover] != "" and tool in ["stage", "plaza", "stall"]:
		var far := 4 if tool != "stage" else Sim.STAGE_RANGE + int(tool_lv / 2)
		var near := _zone([hover], far, func(n: int) -> bool: return rooms[n] != "" and rooms[n] != "tunnel")
		var bad: bool = tool != "stage" and (lairs + guards + lurks).any(func(p): return near[p] >= 0)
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
	if lens == "flow":
		for key in forks:
			_fork_mark(key, forks[key])
		for c in lost_at:
			if int(c) / Core.GRID_CELLS != floor_i:
				continue
			var ls := maxi(12, roundi(z * 0.5))
			var lt := "？%d" % int(lost_at[c])
			var lw := font.get_string_size(lt, HORIZONTAL_ALIGNMENT_LEFT, -1, ls).x + 8
			var lr := Rect2(center(int(c)) - Vector2(lw / 2, ls * 0.7), Vector2(lw, ls * 1.4))
			draw_rect(lr, Color(0.2, 0.12, 0.38, 0.92))
			draw_rect(lr, Color("#c9a8ff"), false, 1.0)
			draw_string(font, lr.position + Vector2(0, ls * 1.05), lt, HORIZONTAL_ALIGNMENT_CENTER, lw, ls, Color("#f0e4ff"))
	# 魔物の数の札（×N。0匹は赤）
	if CELL >= 10:
		var fs := maxi(9, roundi(z * 0.42))
		for key in posts:
			var c := int(key)
			if c / Core.GRID_CELLS != floor_i:
				continue
			var n: int = int(posts[key])
			var label := "×%d" % n
			var w := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x + fs * 0.6
			var h := fs * 1.25
			var cx := minf(cols * z - w / 2, (c % GW + 0.85) * z)
			var cy := maxf(h / 2, _row(c) * z + h * 0.1)
			var rr := Rect2(cx - w / 2, cy - h / 2, w, h)
			var box := StyleBoxFlat.new()
			box.bg_color = Color(0.1, 0.063, 0.133, 0.88) if n else Color(0.35, 0.12, 0.12, 0.88)
			box.border_color = Color("#c9a85a") if n else Color("#e8806a")
			box.set_border_width_all(1)
			box.set_corner_radius_all(int(h / 2))
			draw_style_box(box, rr)
			draw_string(font, Vector2(rr.position.x, cy + fs * 0.36), label, HORIZONTAL_ALIGNMENT_CENTER, w, fs, Color("#fff3d8") if n else Color("#ffd0c0"))
	# 入口・宝箱・ボスの名前（マスの下）
	if CELL >= 20:
		var ns := clampi(int(z * 0.4), 11, 16)
		for i in rooms.size():
			if not _inside(i) or not MAIN_NAMES.has(rooms[i]):
				continue
			var nm: String = MAIN_NAMES[rooms[i]]
			var nw := ns * nm.length() + 6.0
			var last_row: bool = _row(i) == rows - 1
			var np := Vector2(clampf(center(i).x - nw / 2, 0, cols * z - nw), _cell_rect(i).position.y - ns - 3 if last_row else _cell_rect(i).end.y)
			draw_rect(Rect2(np, Vector2(nw, ns + 3)), Color(0.07, 0.04, 0.1, 0.85))
			draw_string(font, np + Vector2(0, ns), nm, HORIZONTAL_ALIGNMENT_CENTER, nw, ns, MAIN_COLORS[rooms[i]])
	# 見つかった課題の番号の札（形を変えたら うすく＝前の結果）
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
		for m in marks:
			if m != focus and m / Core.GRID_CELLS == focus / Core.GRID_CELLS:
				draw_dashed_line_rect(_cell_rect(m).grow(1))
	if cursor >= 0:
		draw_rect(_cell_rect(cursor).grow(-1), Color("#fff6e3"), false, 2.0)

func draw_dashed_line_rect(r: Rect2) -> void:
	var gold := Color("#f0c75e")
	var pts := [r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y), r.position]
	for k in 4:
		draw_dashed_line(pts[k], pts[k + 1], gold, 3.0, 4.0)

func center(c: int) -> Vector2:
	return Vector2((c % GW) * CELL + CELL / 2.0, _row(c) * CELL + CELL / 2.0)

func _unit_tag(x: float, y: float, label: String, col: Color) -> void:
	var f := get_theme_default_font()
	var fs := clampi(int(CELL * 0.42), 11, 15)
	draw_string_outline(f, Vector2(x - 40, y), label, HORIZONTAL_ALIGNMENT_CENTER, 80, fs, 4, Color(0, 0, 0, 0.92))
	draw_string(f, Vector2(x - 40, y), label, HORIZONTAL_ALIGNMENT_CENTER, 80, fs, col)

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

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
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
				if external and tool == "move":
					let_go.emit(cell_at(mb.position))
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
		var y := _row(c)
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
