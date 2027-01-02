extends Control
# 巡回観察（もとは patrol-view.js）。3D（斜め）で始まり、2D（真上）にも切りかえられる。patrol_core.gd の plan で、記録された足取りと魔物の道すじを再生する。
# 冒険者・魔物・ボスの頭の上に緑の体力のバー、できごとの吹き出し。速さ×1・×2、一時停止、はじめから。

signal closed
signal skipped  # 見まわりを、のこりの店もまとめてとばす

const UI = preload("res://scripts/ui/ui.gd")
const Mood = preload("res://scripts/mood_bubble.gd")
const Core = preload("res://scripts/core/company_core.gd")
const G = preload("res://scripts/core/game_core.gd")
const Sim = preload("res://scripts/dungeon_sim.gd")
const PatrolCore = preload("res://scripts/patrol_core.gd")
const Motion = preload("res://scripts/ui/motion.gd")
const Ledger = preload("res://scripts/ui/ledger.gd")

var input := {}
var title := ""
# 月を進めたあとの見まわり（ユーザー指示 2026-12-29）：全員が帰ると、その店の成績を出す。とじると次の店か、月末へ
var first := false
var store := {}  # 成績を出す店
var more := 0  # このあとに見せる店の数
var card: Control = null
static var last_speed := 1.0  # えらんだ速さは、次の店・次の月でも同じ
var plan := {}
var time := 0.0
var speed := 1.0:
	set(v):
		speed = v
		if first:
			last_speed = v
var paused := false
var board: Control
# 仕上げ（にじみ・色・ぼかし。shaders/iso_finish.gdshader）は board の上にかける。文字・体力の線・吹き出しは、そのまた上の words に描く
const FINISH = preload("res://shaders/iso_finish.gdshader")
static var fancy := true  # 仕上げ・石のでこぼこ・のびる影（false＝前の見た目。くらべる用）
var finish: ColorRect
var words: Control
var pen: Control  # いま文字を描いている所（ふだんは board、_draw_words のあいだは words）
var _notes: Array = []
var sheet: GridView  # 2Dの下じき：中を作る画面と同じ図面
var status: Label
var log_label: Label
var events: Array = []
var shown_log := -1
var tex := {}
var cell := 24.0
var origin := Vector2.ZERO
var bbox := Rect2i()

const BOSS_ART := {"slime": "unit_boss_slime", "goblin": "unit_boss_goblin", "oni": "unit_boss_oni", "shiryo": "unit_boss_undead", "dragon": "unit_boss_dragon",
	"imp": "unit_boss_imp", "harpy": "unit_boss_harpy", "darkelf": "unit_boss_darkelf", "dwarf": "unit_boss_dwarf", "werewolf": "unit_boss_werewolf", "minotaur": "unit_boss_minotaur",
	"witch": "unit_boss_witch", "siren": "unit_boss_siren", "vampire": "unit_boss_vampire", "succubus": "unit_boss_succubus", "ghostknight": "unit_boss_ghostknight", "lich": "unit_boss_lich",
	"golem": "unit_boss_golem", "orc": "unit_boss_orc", "mummy": "unit_boss_mummy", "necromancer": "unit_boss_necromancer", "alraune": "unit_boss_alraune", "catsith": "unit_boss_catsith", "yukionna": "unit_boss_yukionna", "vel": "unit_boss_vel"}
const MONSTER_ART := {"slime": "unit_slime", "bat": "unit_bat", "snake": "unit_snake", "zombie": "unit_zombie", "skeleton": "unit_skeleton"}
const BOSS_SIZE := 1.5  # ボスの絵は1コマ96（冒険者は64）。同じ細かさのドットに見える大きさ
const PS = preload("res://scripts/pixel_sprites.gd")
const Light = preload("res://scripts/entrance_light.gd")
const GridView = preload("res://scripts/grid_view.gd")
const FM = preload("res://scripts/fight_motion.gd")
const RACE_KEYS := {"大スライム": "slime", "ゴブリン": "goblin", "鬼族": "oni", "死霊族": "shiryo", "竜族": "dragon",
	# あとから足した種族は、ユーザーが描いた絵
	"インプ": "imp", "ハーピー": "harpy", "ダークエルフ": "darkelf", "ドワーフ": "dwarf", "ウェアウルフ": "werewolf", "ミノタウロス": "minotaur",
	"魔女": "witch", "セイレーン": "siren", "ヴァンパイア": "vampire", "サキュバス": "succubus", "亡霊騎士": "ghostknight", "リッチ": "lich",
	"ゴーレム": "golem", "オーク": "orc", "ミイラ": "mummy", "ネクロマンサー": "necromancer", "アルラウネ": "alraune", "ケットシー": "catsith", "雪女": "yukionna", "魔王の一族": "vel"}

# ===== 斜め（等角投影）=====（patrol-view.js の drawPatrolIso の書き写し）
# データ・足取り・魔物の道すじは方眼のまま、表示だけ斜めにする。セーブには書かない
const ISO_TW := 48.0
const ISO_TH := 24.0
const ISO_MIN_TILE := 54.0
const ISO_NEAR_TILE := 84.0
# 人物と魔物の大きさは、通路のはばの半分くらい（ユーザー指示 2026-12-26。ダンジョンを広く、動線を見やすく）
const UNIT_SIZE := 0.125  # 斜めの表示。1マスの横はばに対して（絵の横はばは この3.6倍）
const GHOST_SIZE := 0.165  # テスト市民は半とうめいなので、少し大きく
const FLAT_UNIT := 17.0  # 上から見る表示の絵の横はば（1マス32）
# 床に立てる置き物：絵・奥へのずらし（マス。人物が手前を通れるように）・描く順のずれ。絵は tools/iso_art.py が作る
const Ground = preload("res://scripts/ui/iso_ground.gd")
const PROPS := {"torch": ["iso_torch", 0.3, -0.35], "spring": ["iso_spring", 0.12, -0.4], "paidspring": ["iso_paidspring", 0.12, -0.4], "stall": ["iso_stall", 0.2, -0.4], "bench": ["iso_bench", 0.24, -0.4], "decor": ["iso_decor", 0.24, -0.35],
	"sign": ["iso_sign", 0.28, -0.4], "lair": ["iso_lair", 0.0, -0.8], "guard": ["iso_guard", 0.0, -0.8], "ambush": ["iso_ambush", 0.2, -0.6], "trap": ["iso_trap", 0.0, -0.8], "backtrap": ["iso_backtrap", 0.0, -0.8],
	"key": ["iso_key", 0.2, -0.4], "door": ["iso_door_x", 0.0, 0.0], "boss": ["iso_throne", 0.34, -0.7],
	"scare": ["iso_scare", 0.24, -0.35], "bell": ["iso_bell", 0.22, -0.4], "fadelight": ["iso_fadelight", 0.3, -0.35],
	"gate_r": ["iso_gate_x", 0.0, 0.0], "gate_l": ["iso_gate_x", 0.0, 0.0], "gate_u": ["iso_gate_y", 0.0, 0.0], "gate_d": ["iso_gate_y", 0.0, 0.0]}
# まっすぐ前から見た絵のまま立てる物
const STANDS := {"photo": "room_photo", "stage": "room_stage", "mirage": "iso_chest"}
const FLAT_PROPS := ["lair", "guard", "trap", "backtrap", "door", "gate_r", "gate_l", "gate_u", "gate_d"]  # 床に近い物・壁になる物は、影をのばさない
const DUST := 14  # 入口の光にうかぶ ほこりの数
# 作るときは2D、見るときは3Dが基本（ユーザー指示 2026-12-22）。開くたびに3Dで始まり、ボタンで2Dにも切りかえられる
var mode := "iso"  # "iso"＝3D（斜め）・"flat"＝2D（真上）
# 中を作る画面のシミュレーション：魔物なしで、半透明の村人が歩くだけ（体力のバー・戦い・できごとの文は出さない）
var ghost := false
# ためしのほら穴（first_try_view.gd）：枠・ボタン・数の表を出さず、画面いっぱいに 全体を見せる。右上のヴィータだけ、0でも出す
var stage := false
const STAGE_TALL := 560.0  # 全体を見せるときは、会話の枠があく 上のほうに おさめる
const LUGGAGE := [["iron_sword", Vector2(0.2, -0.45)], ["silver_coin", Vector2(-0.22, -0.28)], ["potion", Vector2(0.12, -0.14)]]
signal watched  # stage：みんな帰った
var _told := false
const VILLAGERS := ["villager_m", "villager_f"]
const GHOST_TINT := Color(1.15, 1.18, 1.25)
const GHOST_ALPHA := 0.75
const SWIPE_NEAR := 1.3  # 魔物が、横を通る冒険者に気づくはなれ（マス）
var step_phase := 0.0  # 歩くコマのずれ（人ごと）
var cam := {"x": 0.0, "y": 0.0, "zoom": 1.0}
var follow := true
var walls: Array = []
var ground: Node2D  # 床・壁・明かり（動かない所。iso_ground.gd）
var backdrop: ColorRect
var glow: Control  # 火や入口の、足し算の光
var glow_tex: Texture2D
var gate_gap: Array = []  # 光の扉の向こう（壁を作らないマス）
var view_btn: Button
var cam_btns: Array = []
var follow_btn: Button
var drag_at = null


func _ready() -> void:
	plan = PatrolCore.plan(input)
	gims = gim_spots(plan)
	drops = PatrolCore.dropSpots(plan)
	for w in drops:
		if w.big and (star.is_empty() or w.t < star.t):
			star = w
	var rep: Dictionary = input.get("report", {})
	vita_all = 0 if ghost else int(rep.get("vita", 0))
	vitas = PatrolCore.vitaSpots(plan, vita_all, int(rep.get("vitaKill", 0)))
	if vitas.size():
		plan.duration += VITA_RISE + VITA_FLY - 1.0  # 最後の1つが とどくまで
	drop_all = 0 if ghost or drops.is_empty() else int(rep.get("drops", 0))
	if drop_all > 0:
		gather_at = plan.duration
		plan.duration += GATHER + 0.5
	if first:
		speed = last_speed
	_side_by_side()
	var bg := ColorRect.new()
	bg.color = Ground.VOID if stage else Color(0, 0, 0, 0.7)
	bg.size = size
	add_child(bg)
	var p: Control
	var bar: Control
	if stage:
		p = Control.new()
		p.size = size
		p.mouse_filter = MOUSE_FILTER_IGNORE
		add_child(p)
		bar = Control.new()
		bar.visible = false
		p.add_child(bar)
	else:
		p = UI.panel(self, Rect2(40, 16, 1200, 688))
		bar = p
	var place := Rect2(Vector2.ZERO, size) if stage else Rect2(16, 56, 1168, 520)
	UI.label(bar, title, Vector2(18, 12), 20, UI.GOLD)
	var close_b := UI.button(bar, "全部とばす" if first else "とじる", Rect2(1090, 10, 96, 36), func(): (skipped if first else closed).emit(), 14 if first else 16)
	close_b.tooltip_text = "のこりのダンジョンも見ないで、月末へ進みます" if first else ""
	var tools := [
		["一時停止", func(): paused = not paused, 92],
		["遅い", func(): speed = 0.6; paused = false, 68],
		["普通", func(): speed = 1.0; paused = false, 68],
		["速い", func(): speed = 2.0; paused = false, 68],
		["最速", func(): speed = 5.0; paused = false, 68],
		["気づいた所を見る", func(): closed.emit(), 146] if ghost else ["結果まで進める", func(): time = plan.duration; paused = false, 146],
		["初めから", func(): time = 0.0; paused = false; shown_log = -1, 96],
	]
	var tx := 416.0
	for i in tools.size():
		var tb := UI.button(bar, tools[i][0], Rect2(tx, 10, tools[i][2], 36), tools[i][1], 14)
		if i == 5:
			UI.primary(tb).set_meta("on_top", true)
			tb.set_meta("pad_default", first)
		tx += tools[i][2] + 6
	# 2Dは、作る画面と同じ図面の上を人が歩く（壁の正面は出さない）
	var under := Control.new()
	under.position = place.position
	under.size = place.size
	under.clip_contents = true
	under.mouse_filter = MOUSE_FILTER_IGNORE
	p.add_child(under)
	sheet = GridView.new()
	sheet.external = true
	sheet.kind = _kind()
	sheet.cols = int(input.roomCols)
	sheet.rows = int(input.roomRows)
	sheet.rooms = input.rooms
	sheet.rocks = input.get("rocks", [])
	sheet.trap_kinds = input.get("trapKinds", {})
	sheet.comfort = {"lit": input.lit} if input.get("lit") is Array else {}
	under.add_child(sheet)
	sheet.mouse_filter = MOUSE_FILTER_IGNORE
	backdrop = ColorRect.new()
	backdrop.color = Ground.VOID
	backdrop.size = under.size
	backdrop.mouse_filter = MOUSE_FILTER_IGNORE
	under.add_child(backdrop)
	ground = Ground.new()
	under.add_child(ground)
	glow = Control.new()
	glow.size = under.size
	glow.mouse_filter = MOUSE_FILTER_IGNORE
	var add := CanvasItemMaterial.new()
	add.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	glow.material = add
	glow.draw.connect(_draw_glow)
	under.add_child(glow)
	var ramp := Gradient.new()
	ramp.offsets = PackedFloat32Array([0.0, 0.35, 1.0])
	ramp.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0.38), Color(1, 1, 1, 0)])
	var soft := GradientTexture2D.new()
	soft.gradient = ramp
	soft.fill = GradientTexture2D.FILL_RADIAL
	soft.fill_from = Vector2(0.5, 0.5)
	soft.fill_to = Vector2(1.0, 0.5)
	soft.width = 128
	soft.height = 128
	glow_tex = soft
	board = Control.new()
	board.position = place.position
	board.size = place.size
	board.clip_contents = true
	board.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	board.draw.connect(_draw_board)
	p.add_child(board)
	pen = board
	finish = ColorRect.new()
	finish.position = place.position
	finish.size = place.size
	finish.mouse_filter = MOUSE_FILTER_IGNORE
	var fm := ShaderMaterial.new()
	fm.shader = FINISH
	finish.material = fm
	p.add_child(finish)
	words = Control.new()
	words.position = place.position
	words.size = place.size
	words.clip_contents = true
	words.mouse_filter = MOUSE_FILTER_IGNORE
	words.texture_filter = board.texture_filter
	words.draw.connect(_draw_words)
	p.add_child(words)
	status = UI.label(bar, "", Vector2(18, 646), 14, UI.MUTED, 660)
	log_label = UI.label(bar, "", Vector2(18, 580), 14, UI.TEXT, 1160)
	log_label.size = Vector2(1160, 60)
	log_label.clip_text = true
	events = patrol_events(plan)
	view_btn = UI.button(bar, "", Rect2(690, 640, 124, 36), _toggle_mode, 14)
	cam_btns = [UI.button(bar, "＋", Rect2(820, 640, 44, 36), func(): _zoom(1.25), 16), UI.button(bar, "−", Rect2(868, 640, 44, 36), func(): _zoom(0.8), 16),
		UI.button(bar, "全体", Rect2(916, 640, 70, 36), func(): _fit_iso(true); _sync_buttons(), 14)]
	follow_btn = UI.button(bar, "", Rect2(990, 640, 190, 36), func(): follow = not follow; _sync_buttons(), 14)
	cam_btns.append(follow_btn)
	floor_btn = UI.button(bar, "", Rect2(820, 640, 166, 36), _toggle_floor, 14)
	board.gui_input.connect(_board_input)
	for k in UI.PART_ART:
		tex[UI.PART_ART[k]] = UI.tex(UI.PART_ART[k])
	for n in ["room_chest_open", "iso_chest", "iso_chest_open", "iso_door_y", "iso_flame", "unit_slime"]:
		tex[n] = UI.tex(n)
	for dict in [UI.ADV_ART, BOSS_ART, MONSTER_ART]:
		for k in dict:
			tex[dict[k]] = UI.tex(dict[k])
	tex["vita"] = UI.icon(UI.ICON_VITA)
	for n in ["ui_awareness", "ui_monsters", "btn_stock", "ui_gold"]:  # 左上の数の絵（描くたびに読むと白くなる）
		tex[n] = UI.icon(n)
	for k in DROP_NAMES:
		tex["drop_" + k] = UI.icon("treasure_" + k)
	for k in PROPS:
		tex[PROPS[k][0]] = UI.tex(PROPS[k][0])
	_fit()
	walls = _iso_walls()
	_open_gate()
	ground.setup(_kind(), plan.map.rooms, gate_gap)
	ground.set_fancy(fancy)
	for d in ground.deco:
		tex[d[1]] = UI.tex(d[1])
	_fit_iso(ghost or stage)  # シミュレーションは、人の流れが分かるように全体から
	_sync_buttons()

# 光の扉の向こうには壁を作らない（扉の所と両どなり。となりが床なら、その床の壁は残す。ユーザー指示 2026-12-22）
func _open_gate() -> void:
	var ent: int = (input.rooms as Array).find("entrance")
	var out := Vector2i(Light.outward(ent, int(input.roomCols), int(input.roomRows), Core.GRID_W))
	if out == Vector2i.ZERO:
		return
	var e := Vector2i(ent % Core.GRID_W, ent / Core.GRID_W)
	var floors := {}
	for r in plan.map.rooms:
		floors[Vector2i(r.x, r.y)] = true
	for k in [-1, 0, 1]:
		var side: Vector2i = Vector2i(absi(out.y), absi(out.x)) * int(k)
		if k == 0 or not floors.has(e + side):
			walls.erase(e + out + side)
			for far in range(1, Ground.FADE + 2):
				gate_gap.append(e + out * far + side)

# 階が2つより多いとき、3Dでは左右2つずつにならべる（shifts：その階のマスを、方眼の上でどれだけずらすか）
#   1つ目 2つ目
#   3つ目 4つ目
const FLOOR_GAP := 7  # 階と階のあいだ（方眼のマス）
var shifts: Array = [Vector2i.ZERO]
var flat_floor := 0  # 2Dで見せている階
var floor_btn: Button

func _side_by_side() -> void:
	var n := int(input.rooms.size()) / Core.GRID_CELLS
	var span: Array = []  # 階ごとの x−y（画面の左右）と x+y（画面の上下）の はば
	for f in n:
		span.append([999, -999, 999, -999])
	for r in plan.map.rooms:
		var s: Array = span[int(r.cell) / Core.GRID_CELLS]
		var y := int(r.y) % Core.GRID_H
		s[0] = mini(s[0], r.x - y); s[1] = maxi(s[1], r.x - y); s[2] = mini(s[2], r.x + y); s[3] = maxi(s[3], r.x + y)
	while span.size() > 1 and span[-1][1] < span[-1][0]:  # まだ道のつながっていない階は出さない
		span.pop_back()
	n = span.size()
	var put: Array = [Vector2i.ZERO]  # 階ごとの、x−y と x+y をずらす数
	var left_edge: int = span[0][1]
	if n > 2:  # 3つ目は1つ目の下（左右のまん中をそろえる）
		var a := roundi((span[0][0] + span[0][1] - span[2][0] - span[2][1]) / 2.0)
		put.append(Vector2i.ZERO)
		put.append(Vector2i(a, 0))
		left_edge = maxi(left_edge, span[2][1] + a)
	else:
		put.append(Vector2i.ZERO)
	for f in range(1, n, 2):  # 2つ目と4つ目は右の列
		if f >= put.size():
			put.append(Vector2i.ZERO)
		put[f] = Vector2i(2 * ceili((left_edge - span[f][0] + FLOOR_GAP) / 2.0), 0)
	if n > 1:
		put[1].y = 2 * roundi((span[0][2] + span[0][3] - span[1][2] - span[1][3]) / 4.0)
	var low := maxi(span[0][3], span[1][3] + put[1].y if n > 1 else -999)
	for f in range(2, n):
		put[f].y = low - span[f][2] + FLOOR_GAP + 3
	shifts = []
	for f in n:
		var a: int = put[f].x
		var b: int = put[f].y + (posmod(put[f].x + put[f].y, 2))  # 足して2で割れる数にそろえる
		shifts.append(Vector2i((a + b) / 2, (b - a) / 2 - Core.GRID_H * f))
	for r in plan.map.rooms:
		r.x += shifts[int(r.cell) / Core.GRID_CELLS].x
		r.y += shifts[int(r.cell) / Core.GRID_CELLS].y

func _toggle_floor() -> void:
	flat_floor = (flat_floor + 1) % shifts.size()
	_fit()
	sheet.queue_redraw()
	_sync_buttons()

func _toggle_mode() -> void:
	mode = "flat" if mode == "iso" else "iso"
	_sync_buttons()

func _sync_buttons() -> void:
	var iso := mode == "iso"
	sheet.visible = not iso
	for n in [backdrop, ground, glow]:
		n.visible = iso
	finish.visible = iso and fancy
	view_btn.text = "2Dで見る" if iso else "3Dで見る"
	for b in cam_btns:
		b.visible = iso
	floor_btn.visible = not iso and shifts.size() > 1
	floor_btn.text = "%sを見る" % Core.floorName({"kind": _kind()}, (flat_floor + 1) % shifts.size())
	follow_btn.text = "追うのをやめる" if follow else ("人を追う" if ghost else "冒険者を追う")

func _kind() -> String:
	return str(input.get("kind", "cave"))

# 掘った範囲だけを拡大して描く
func _fit() -> void:
	var rooms: Array = input.rooms
	var lo := Vector2i(999, 999)
	var hi := Vector2i(-1, -1)
	for y in int(input.roomRows):
		for x in int(input.roomCols):
			if rooms[(y + flat_floor * Core.GRID_H) * Core.GRID_W + x] != "":
				lo = Vector2i(mini(lo.x, x), mini(lo.y, y))
				hi = Vector2i(maxi(hi.x, x), maxi(hi.y, y))
	if hi.x < 0:
		lo = Vector2i.ZERO
		hi = Vector2i(int(input.roomCols) - 1, int(input.roomRows) - 1)
	lo -= Vector2i.ONE
	hi += Vector2i.ONE
	bbox = Rect2i(lo, hi - lo + Vector2i.ONE)
	cell = minf(minf(board.size.x / bbox.size.x, board.size.y / bbox.size.y), 56.0)
	cell = floorf(cell)
	origin = ((board.size - Vector2(bbox.size) * cell) / 2.0 - Vector2(lo) * cell).round()
	sheet.CELL = int(cell)
	sheet.floor_i = flat_floor
	sheet.position = origin
	sheet.size = Vector2(sheet.cols, sheet.rows) * cell

func center(c: int) -> Vector2:
	return origin + Vector2((c % Core.GRID_W) + 0.5, (c / Core.GRID_W) - flat_floor * Core.GRID_H + 0.5) * cell

func _room_center(room_id) -> Vector2:
	return center(int(plan.map.rooms[int(room_id)].cell))

func _process(delta: float) -> void:
	if not paused:
		time += delta * speed * _scene_pace()
		if time > plan.duration:
			time = plan.duration
	if mode == "iso" and follow:
		_iso_follow(delta)
	board.queue_redraw()
	words.queue_redraw()
	if mode == "iso":
		ground.flicker(time)
		ground.position = Vector2(cam.x, cam.y)
		ground.scale = Vector2(cam.zoom, cam.zoom)
		glow.queue_redraw()
	if ghost:
		status.text = "%.0f / %.0f 秒　%d人" % [time, plan.duration, plan.adventurers.size()]
		log_label.text = "みんな見終わりました。「気づいた所を見る」で、直すとよい所に 札が立ちます。" if time >= plan.duration else "魔物がいないときの、ふつうの人の動きです。吹き出しは、その人の気持ちです。"
		return
	# いままでのできごと：新しい3つ（数は、左上の _draw_tally）
	var done: Array = events.filter(func(e): return e.t <= time)
	status.text = "%.0f / %.0f 秒" % [time, plan.duration]
	if stage:
		if time >= plan.duration and not _told:
			_told = true
			watched.emit()
		return
	if time >= plan.duration and plan.duration > 0:
		if first:
			_result_card()
			return
		log_label.text = "みんな帰りました。次の手を決めるため、「とじる」で戻れます。"
		return
	if card != null:  # 「はじめから」で見なおす
		card.queue_free()
		card = null
	if done.size() != shown_log:
		shown_log = done.size()
		var lines: Array = []
		for k in range(done.size() - 1, maxi(-1, done.size() - 4), -1):
			lines.append("・" + str(done[k].text))
		log_label.text = "\n".join(lines) if lines.size() else "冒険者を待っています…"

const LEAVE := {"satisfied": "満足して帰っていった（いい口コミを書いてくれそう）", "pinch": "ピンチになって逃げ帰った", "stressed": "せまくて暗い道にうんざりして帰った", "bored": "見る所がなくて、ものたりなそうに帰った"}

# 巡回のできごと（patrol-view.js の patrolEvents）。{t, text, kind, count}
static func patrol_events(p: Dictionary) -> Array:
	var events: Array = []
	var lost := {}  # ピンチで逃げる人の落とし物（人の番号 → 落とす所）
	for w in PatrolCore.dropSpots(p):
		if w.big:
			lost[p.adventurers[w.who].id] = w
	var name := func(id) -> String:
		var sid := str(id)
		if sid == "boss": return "ボス%s" % p.boss.name if p.boss != null else "ボス"
		if sid == "trap": return "わな"
		if sid == "pit": return "落とし穴"
		if sid == "hometrap": return "帰りのワナ"
		if sid == "guard": return "見張りの魔物"
		if sid == "mimic": return "ミミック"
		for m in p.monsters:
			if m.id == sid:
				return G.monsterLabel(m.key)
		return "魔物"
	for a in p.adventurers:
		# 職業のある人は職業、ノーマルの人は好み（宝さがし など）で呼ぶ
		var job := str(a.get("job", "normal"))
		var tr := str(a.get("trait", "usual"))
		var label := ("常連の" if a.get("regular", false) else "") + "%s%sLv%s" % ["" if tr == "usual" or not Sim.TRAITS.has(tr) else Sim.TRAITS[tr].name + "な", Sim.JOBS[job].short if job != "normal" and Sim.JOBS.has(job) else Sim.TYPES[a.type].name if Sim.TYPES.has(a.type) else "冒険者", Core.js_str(a.level)]
		if str(a.get("patron", "")) != "":
			label = "常連の%s（Lv%s）" % [a.patron, Core.js_str(a.level)]
		var vs: Array = a.visits
		for k in vs.size():
			var v: Dictionary = vs[k]
			var ev := str(v.event)
			var opp := str(v.get("opponent", ""))
			var fight := ev == "win" or ev == "fall"
			if k == 0 and a.party < 0: events.append({"t": v.arrive, "text": "%sが入口からやってきた" % label})
			if k == 0 and a.party >= 0 and a.slot == 0: events.append({"t": v.arrive, "text": "%d人組のパーティが入口からやってきた" % p.adventurers.filter(func(x): return x.party == a.party).size()})
			if Core.truthy(v.get("surprise")) and fight: events.append({"t": v.arrive, "text": "まがり角の物かげから、魔物が%sに不意打ち！" % label})
			var notes = v.get("notes")
			for note in (notes if notes is Array else []):
				if note == "chase": events.append({"t": v.arrive, "text": "宝を持って帰る%sを、見張りの魔物が追いかけてきた！" % label})
				if note == "bell": events.append({"t": v.arrive, "text": "%sが よびがねを鳴らした！ 近くの魔物が集まってくる" % label})
				if note == "lurk": events.append({"t": v.arrive, "text": "帰り道の%sに、かくれていた伏兵がとび出した！" % label})
				if note == "hunt": events.append({"t": v.arrive, "text": "弱った%sを、見張りの魔物がねらってきた！" % label})
				if note == "call": events.append({"t": v.arrive, "text": "魔物たちが抜け道を通って、ボスを守りに来た！" if opp == "boss" else "魔物が仲間を呼んだ！ 近くの魔物が助けに来た"})
			match str(v.get("think", "")) if not v.get("echo", false) else "":
				"wayloot": events.append({"t": v.leave, "text": "分かれ道で、%sは宝が見える方の道を選んだ" % label})
				"wayfight": events.append({"t": v.leave, "text": "分かれ道で、%sは戦える相手がいる道を選んだ" % label})
				"waysafe": events.append({"t": v.leave, "text": "分かれ道で、%sは魔物のいない道を選んだ" % label})
				"waylight": events.append({"t": v.leave, "text": "分かれ道で、%sは明るい方の道を選んだ" % label})
				"waydim": events.append({"t": v.leave, "text": "分かれ道で、%sは暗い方の道を選んだ" % label})
				"wayrest": events.append({"t": v.leave, "text": "分かれ道で、%sは休めそうな道を選んだ" % label})
				"waynarrow": events.append({"t": v.leave, "text": "分かれ道で、%sは細い道の先が気になって、そちらを選んだ" % label})
				"wayrumor": events.append({"t": v.leave, "text": "分かれ道で、%sはうわさのワナをさけて、別の道を選んだ" % label})
				"waygood": events.append({"t": v.leave, "text": "%s「この道で正解！」　探していた物が見つかった" % label})
				"wary": events.append({"t": v.leave, "text": "%s「これ以上は危ない。帰ろう」" % label})
				"dare": events.append({"t": v.leave, "text": "%s「まだ、いける！」　欲が出て、奥へ進んだ" % label})
				"oops": events.append({"t": v.leave, "text": "%s「体力が ない！？」　やっと気づいて、逃げ出した" % label})
				"doom": events.append({"t": v.leave, "text": "%s「もう、だめだ…」　まだ元気なのに、帰ってしまった" % label})
				"tempt": events.append({"t": v.leave, "text": "%sは、危ないと思いながらも宝につられて進んだ" % label})
				"shut": events.append({"t": v.leave, "text": "%sが一方通行の 扉を通った。もう もどれない" % label})
				"lost": events.append({"t": v.leave, "text": "帰り道で、%sが道に迷った！" % label})
				"seekrest": events.append({"t": v.leave, "text": "%sは、見えている休む所へ寄ることにした" % label})
				"duped": events.append({"t": v.leave, "text": "%s「うわさと ちがう！」　油断して、うわさにないワナに かかった" % label})
				"godown": events.append({"t": v.leave, "text": "%s「まだまだ行ける！」　階段で次の階へ" % label})
				"nohurt": events.append({"t": v.leave, "text": "%sは階段の前で、けがを見て次の階をあきらめた" % label})
				"notired": events.append({"t": v.leave, "text": "%sは つかれていて、次の階へは進まなかった" % label})
				"nodull": events.append({"t": v.leave, "text": "%s「この先も同じかな」　次の階へは進まなかった" % label})
				"cover": events.append({"t": v.leave, "text": "%sが、仲間をかばった！" % label})
				"healed": events.append({"t": v.leave, "text": "%sが、仲間の僧侶に回復してもらった" % label})
				"alone": events.append({"t": v.leave, "text": "%sが仲間とはぐれて、心細そうだ" % label})
				"rejoin": events.append({"t": v.leave, "text": "%sが仲間とまた会えた" % label})
				"mourn": events.append({"t": v.leave, "text": "仲間が倒れて、%sはひるんでいる" % label})
				"leadhome": events.append({"t": v.leave, "text": "リーダーの%s「みんな、帰ろう」" % label})
			for c in v.get("chains", []):
				events.append({"t": v.arrive, "text": "連携「%s」が決まった！（%s）" % [Core.CHAIN_INFO[c].name, Core.CHAIN_INFO[c].how]})
			var kills = v.get("kills")
			var nk: int = kills.size() if kills is Array else 0
			match ev:
				"hide": events.append({"t": v.leave, "text": "%sが強すぎて、魔物はかくれてやりすごした" % label})
				"win": events.append({"t": v.leave, "text": ("%sが%sをたおした" if nk else "%sが%sと戦って先へ進んだ") % [label, name.call(opp)], "kind": "monster" if nk else null, "count": nk})
				"clash": events.append({"t": v.leave, "text": "%sが、おそってきた%sをふりはらって進んだ" % [label, name.call(opp)]})
				"fall": events.append({"t": v.leave, "text": "%sが%sにやられて倒れた！ヴィータになる" % [label, name.call(opp)], "kind": "defeated"})
				"secret": events.append({"t": v.leave, "text": "%sが隠し扉を見つけた！" % label})
				"locked": events.append({"t": v.leave, "text": "%sは鍵のかかった 扉を見つけた。鍵を探そう" % label})
				"key": events.append({"t": v.leave, "text": "%sが鍵を手に入れた" % label})
				"door": events.append({"t": v.leave, "text": "%sが鍵で扉を開けた" % label})
				"pit": events.append({"t": v.leave, "text": "%sが落とし穴に落ちて、入口まで もどされた！" % label})
				"spot": events.append({"t": v.leave, "text": "%sが%sを見ぬいた" % [label, "ミミック" if opp == "mimic" else "まぼろし" if opp == "mirage" else "落とし穴" if opp == "pit" else "ワナ"]})
				"knew": events.append({"t": v.leave, "text": "%sは うわさで知っていて、%sをよけた" % [label, {"trap": "ワナ", "pit": "落とし穴", "hometrap": "帰りのワナ", "lurk": "伏兵", "warp": "魔法陣", "mirage": "まぼろし", "bell": "よびがね"}.get(opp, "しかけ")]})
				"boo": events.append({"t": v.leave, "text": "おどかし像が急に動いた！ %sがとび上がった" % label})
				"bell": events.append({"t": v.leave, "text": "%sが よびがねを鳴らした！ 近くの魔物が集まってくる" % label})
				"fade": events.append({"t": v.leave, "text": "帰り道のあかりが消えて、%sがあわてている" % label})
				"sticky": events.append({"t": v.leave, "text": "%sの足が、ねばねば床にくっついた！" % label})
				"plaza": events.append({"t": v.leave, "text": "%sが、ふれあい広場で笑っている" % label})
				"buy": events.append({"t": v.leave, "text": "%sが売店で回復薬を買って、元気になった" % label})
				"gouged": events.append({"t": v.leave, "text": "%s「高い！ でも、背に腹はかえられない…」売店の回復薬を買った" % label})
				"cure": events.append({"t": v.leave, "text": "%sが売店で解毒薬を買って、毒がなおった" % label})
				"pricey": events.append({"t": v.leave, "text": "%sは回復薬の値段を見て、あきらめた" % label})
				"scared": events.append({"t": v.leave, "text": "%sは魔物の気配がこわくて、広場で楽しめなかった" % label})
				"song": events.append({"t": v.leave, "text": "%sが、からくり舞台で足を止めた" % label})
				"mirage": events.append({"t": v.leave, "text": "宝箱が、けむりになって消えた！ %sがぽかんとしている" % label})
				"warp": events.append({"t": v.leave, "text": "魔法陣が光って、%sが遠くへとばされた！" % label})
				"rest": events.append({"t": v.leave, "text": "%sが休けい所でひと息ついた" % label})
				"pray": events.append({"t": v.leave, "text": "%sが いのって、体力をとりもどした" % label})
				"pick": events.append({"t": v.leave, "text": "%sが鍵なしで扉をこじあけた！" % label})
				"decor": events.append({"t": v.leave, "text": "%sがかざりを見て「すごい！」" % label})
				"sign": events.append({"t": v.leave, "text": "%sが道しるべを読んだ" % label})
				"dark": events.append({"t": v.leave, "text": "%s「暗くて何も見えないや……」" % label})
				"heal": events.append({"t": v.leave, "text": "%sが回復の泉でひと休みした" % label})
				"trap": events.append({"t": v.leave, "text": ("%sが毒のワナにかかった！ 歩くたびに体力が減る" if v.get("venom", false) else "%sがしびれ薬のワナにかかった！ 足が動かない" if v.get("numb", false) else "%sがワナにかかった！") % label})
				"hometrap": events.append({"t": v.leave, "text": "帰り道で、%sが帰りのワナにかかった！" % label})
				"loot":
					var info = Core.itemInfo(opp)
					events.append({"t": v.leave, "text": "%sが宝箱から%sを見つけた！" % [label, info.name if info is Dictionary else "宝"], "kind": "loot" if Core.truthy(a.get("loot")) else null})
				"empty": events.append({"t": v.leave, "text": "%sが宝箱を開けたら、からっぽだった" % label})
			if opp == "mimic" and fight: events.append({"t": v.arrive, "text": "宝箱がミミックだった！ %sがびっくり" % label})
		if lost.has(a.id): events.append({"t": lost[a.id].t, "text": "%sが あわてて逃げながら、%sを落としていった！" % [label, DROP_NAMES[lost[a.id].item]]})
		if a.fate == "escaped": events.append({"t": a.end, "text": "%sが%s" % [label, "無理をせずに引き返した" if a.visits.any(func(v): return v.get("think", "") in ["wary", "doom"]) else LEAVE.get(a.reason, "帰った")], "kind": "escaped"})
	# 時刻の順（同じ時刻は元の順のまま）
	for i in events.size():
		events[i].i = i
	events.sort_custom(func(x, y): return x.t < y.t or (x.t == y.t and x.i < y.i))
	return events

func _unhandled_key_input(event: InputEvent) -> void:
	if stage:
		return
	var k := event as InputEventKey
	if k != null and k.pressed and k.keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()  # 下の画面（中を作る）までとじないように
		if first and time < plan.duration:  # 見まわり：まず結果まで進み、もう一度で次へ
			time = plan.duration
			paused = false
			return
		closed.emit()

# 全員が帰ったあとの、この店の成績（帳簿の紙）。数字は月末の報告と同じ記録
func _result_card() -> void:
	if card != null:
		return
	log_label.text = ""
	var r: Dictionary = input.get("report", {})
	card = UI.panel(self, Rect2(330, 178, 620, 346), Ledger.new())
	UI.label(card, "%sの成績" % store.get("name", ""), Vector2(32, 24), 22, UI.GOLD, 556)
	var profit := float(r.get("profit", 0))
	var cells := [["冒険者", "%d人" % int(r.get("visitors", 0))], ["ヴィータ", "+%d" % int(r.get("vita", 0))],
		["もうけ", "%s%s魔貨" % ["+" if profit > 0 else "", Core.js_str(r.get("profit", 0))]], ["口コミ", "★%.1f" % float(store.get("rating", 0))]]
	for i in cells.size():
		var x := 32 + i * 142
		UI.label(card, cells[i][0], Vector2(x, 70), 14, UI.MUTED, 136)
		UI.label(card, cells[i][1], Vector2(x, 90), 24, UI.BAD if i == 2 and profit < 0 else UI.TEXT, 140)
	UI.label(card, "帰った人 %d人　倒れた人 %d人" % [int(r.get("escaped", 0)), int(r.get("souls", 0))], Vector2(32, 134), 15, UI.TEXT, 556)
	var rule := ColorRect.new()
	rule.color = Ledger.RULE
	rule.position = Vector2(32, 168)
	rule.size = Vector2(556, 1)
	card.add_child(rule)
	var why: Array = G.resultWhy(store) if store.size() else []
	if why.size():
		var c: Dictionary = why[0]
		UI.icon_rect(card, c.icon, 40, Vector2(32, 184))
		UI.label(card, "%s：%s" % [c.result, c.why], Vector2(84, 182), 16, UI.TEXT, 504)
		UI.label(card, "→ %s" % c.fix, Vector2(84, 212), 16, UI.GOLD, 504)
	UI.button(card, "もう一度見る", Rect2(32, 276, 150, 42), func(): time = 0.0; paused = false; shown_log = -1, 15)
	var go := UI.button(card, "次のダンジョンへ" if more > 0 else "月末へ", Rect2(348, 270, 240, 48), func(): closed.emit(), 18)
	Ledger.on_paper(card)
	UI.primary(go).set_meta("pad_default", true)
	go.set_meta("on_top", true)
	if not Motion.reduced:
		card.modulate.a = 0.0
		create_tween().tween_property(card, "modulate:a", 1.0, 0.25)

func _draw_board() -> void:
	_notes = []
	if mode == "iso":
		_draw_iso()
	else:
		_draw_flat()
	_over(_draw_tally)

# 仕上げの上に描く物（あとで _draw_words がまとめて描く）
func _over(f: Callable) -> void:
	_notes.append(f)

# 3Dで board を描いているあいだなら、words へ回して true
func _later(f: Callable) -> bool:
	if mode != "iso" or pen != board:
		return false
	_over(f)
	return true

# 人物の上に のせる文字と吹き出し
func _word(at: Vector2, text: String, fs: int, color: Color, edge := 4, align := HORIZONTAL_ALIGNMENT_LEFT, wide := -1.0) -> void:
	if _later(_word.bind(at, text, fs, color, edge, align, wide)):
		return
	var font := UI.theme().default_font
	pen.draw_string_outline(font, at, text, align, wide, fs, edge, Color("#140c1c"))
	pen.draw_string(font, at, text, align, wide, fs, color)

func _feel(tip: Vector2, size_px: float, mood: Array) -> void:
	if not _later(_feel.bind(tip, size_px, mood)):
		Mood.draw(pen, tip, size_px, mood)

func _draw_words() -> void:
	pen = words
	for f in _notes:
		f.call()
	pen = board

func _draw_flat() -> void:
	# 下じきの図面（sheet）の上に、開いた宝箱と人物だけを描く
	for i in _taken_chests():
		var r := Rect2(origin + Vector2(i % Core.GRID_W, i / Core.GRID_W - flat_floor * Core.GRID_H) * cell, Vector2(cell, cell)).grow(-cell * 0.07)
		board.draw_rect(r, GridView.EARTH)
		board.draw_texture_rect(tex.room_chest_open, r, false)
	var font := UI.theme().default_font
	var s := cell / 32.0
	var fighting := _fighting()
	var idle := _idle_monsters(fighting)
	var walkers: Array = []
	for a in plan.adventurers:
		var v := _visit_at(a, time, gcell)
		if not v.is_empty() and not v.dead and not (v.staying and FM.is_fight(v.visit)):
			walkers.append(v.pos)
	# 魔物
	for k in plan.monsters.size():
		var m: Dictionary = plan.monsters[k]
		if time < m.bornAt or (m.lurk and not PatrolCore.monsterOut(m, time) and m.fallAt == null) or (m.fallAt != null and time > m.fallAt + 0.6):
			continue
		var at := PatrolCore.monsterAt(m, time)
		var pos := _room_center(at.a).lerp(_room_center(at.b), at.p)
		var art := _monster_art(m.key)
		var bob := sin(time * 4 + float(m.id.hash() % 7)) * 2 * s
		var a := 1.0 if m.fallAt == null or time < m.fallAt else 0.4
		var mdir := PS.facing(_room_center(at.b).x - _room_center(at.a).x, _room_center(at.b).y - _room_center(at.a).y) if at.p > 0 and at.a != at.b else "down"
		var f = fighting.get(m.id)
		var mp: Dictionary = FM.pose(f, "foe", time) if f != null else {}
		if f != null:
			pos = center(int(f.cell)) + Vector2(mp.dx * cell + FM.shake(mp, time, s), 0)
			mdir = "left"
		var g := _groom(at.a).lerp(_groom(at.b), at.p)
		var sw := _swipe(g, walkers, k) if f == null else {}
		var side := 1.0
		if not sw.is_empty():
			side = 1.0 if sw.to.x >= g.x else -1.0
			mdir = "right" if side > 0 else "left"
			pos += (sw.to - g) * sw.lunge * 0.3 * cell
		step_phase = k * 0.9
		_sprite(art, pos + Vector2(0, bob), FLAT_UNIT * s, false, a, mdir, FM.modulate(mp) if f != null else Color(1, 1, 1), int(mp.get("frame", 0)) if f != null else int(sw.get("frame", 0)))
		if not sw.is_empty():
			FM.draw_attack(board, pos, FLAT_UNIT * s, side, sw, FM.FOE_STYLE.get(art.trim_prefix("unit_"), ""))
		_hp(pos, PatrolCore.unitHp(plan, m.id, time), s)
		if f != null:
			FM.draw_attack(board, pos, FLAT_UNIT * s, -1, mp, FM.FOE_STYLE.get(art.trim_prefix("unit_"), ""))
			FM.draw_impact(board, pos + Vector2(0, -8 * s), FLAT_UNIT * s, mp)
	# ボス
	if plan.boss != null and int(plan.boss.room) >= 0:
		var pos := _room_center(plan.boss.room)
		var f = fighting.get("boss")
		var bp: Dictionary = FM.pose(f, "foe", time) if f != null else {}
		if f != null:
			pos += Vector2(bp.dx * cell + FM.shake(bp, time, s), 0)
		_sprite(_boss_art(), pos, FLAT_UNIT * 1.2 * BOSS_SIZE * s, false, 1.0, "left" if f != null else "", FM.modulate(bp) if f != null else Color(1, 1, 1), int(bp.get("frame", 0)))
		_hp(pos + Vector2(0, -6 * s), PatrolCore.unitHp(plan, "boss", time), s)
		if f != null:
			FM.draw_slash(board, pos, 36 * s, -1, bp)
			FM.draw_impact(board, pos + Vector2(0, -18 * s), 36 * s, bp)
	if not ghost:
		for w in drops:
			if time >= w.t and time < gather_at and int(w.cell) / Core.GRID_CELLS == flat_floor:
				_draw_drop(w, center(int(w.cell)), FLAT_UNIT * 1.4 * s)
				_drop_label(w, center(int(w.cell)), FLAT_UNIT * 1.4 * s)
	# 冒険者
	for a in plan.adventurers:
		var v := _visit_at(a, time)
		if v.is_empty():
			continue
		var pos: Vector2 = v.pos
		if ghost:
			_sprite(_villager(a), pos, FLAT_UNIT * 1.5 * s, v.flip, GHOST_ALPHA, PS.facing(v.to.x - v.from.x, v.to.y - v.from.y) if v.has("from") else "down", GHOST_TINT, 0, not v.staying)
			_feel(pos + Vector2(0, -36 * s), maxf(32, 32 * s), Mood.at(a, time))
			continue
		if a.party >= 0:
			pos += TEAM_FLAT[a.slot % 3] * cell
		var gone: bool = v.dead
		var dir := PS.facing(v.to.x - v.from.x, v.to.y - v.from.y) if v.has("from") else "down"
		var ap: Dictionary = FM.adv_pose(v.visit, time) if v.staying and not gone else {}
		if not ap.is_empty():
			pos += Vector2(ap.dx * cell + FM.shake(ap, time, s), 0)
			if FM.is_fight(v.visit) and not FM.hurt_only(v.visit):
				dir = "right"
		var fleeing: bool = not gone and v.visit is Dictionary and v.visit.get("flee", false)
		if fleeing:
			pos.x += sin(time * 22 + a.id.hash() % 5) * 2.5 * s  # ふらふら
		var cut := _swipe(_visit_at(a, time, gcell).pos, idle, int(a.id.substr(1)), 0.4) if not v.staying else {}
		if cut.get("lunge", 0.0) > 0:
			dir = "right" if cut.to.x >= _visit_at(a, time, gcell).pos.x else "left"
		_sprite(UI.ADV_ART.get(a.get("job", "normal"), "unit_adv_explorer"), pos, FLAT_UNIT * s, v.flip, 0.35 if gone else 1.0, dir, FM.modulate(ap) if not ap.is_empty() else SWEAT_TINT if fleeing else Color(1, 1, 1), 6 if gone else 5 if cut.get("lunge", 0.0) > 0.3 else int(ap.get("frame", 0)), not v.staying)
		if not cut.is_empty():
			FM.draw_attack(board, pos, FLAT_UNIT * s, 1.0 if dir == "right" else -1.0, cut, str(a.get("job", "")))
		if v.staying and FM.RISE.has(str(v.event)):
			FM.draw_rise(board, pos, FLAT_UNIT * s, time, FM.RISE[str(v.event)])
		_hp(pos, v.hp, s, _sick(v))
		if not gone:
			_lv_tag(pos + Vector2(-FLAT_UNIT * 0.5 * s, -FLAT_UNIT * 0.5 * s), a, 10 * s)
		if fleeing:
			_sweat(pos + Vector2(0, -FLAT_UNIT * 0.62 * s), FLAT_UNIT * 1.2 * s)
		elif _greedy(a):
			_greed(pos + Vector2(FLAT_UNIT * 0.62 * s, -FLAT_UNIT * 0.3 * s), maxf(16, FLAT_UNIT * 0.5 * s))
		if not ap.is_empty():
			FM.draw_attack(board, pos, FLAT_UNIT * s, 1, ap, str(a.get("job", "")))
			FM.draw_impact(board, pos + Vector2(0, -8 * s), FLAT_UNIT * s, ap)
		var bubble: String = UI.BUBBLES.get(str(v.event).split(":")[0], "") if not v.visit.get("mute", false) else ""
		if str(v.event).begins_with("loot"):
			bubble = "宝だ！"
		var think := _think_bubble(v)
		if think != "":
			bubble = think
		if v.has("visit") and v.visit.get("notes", []).has("bell") and time < float(v.visit.arrive) + 0.9:  # 鳴らしてから、魔物が来る
			bubble = UI.BUBBLES.bell
		var chain := _chain_bubble(v)
		if chain != "":
			bubble = chain
		if bubble != "" and v.staying:
			_say(pos + Vector2(0, -19 * s - 5), bubble, int(maxf(11, 13 * s)), chain != "")
		elif not gone:
			_feel(pos + Vector2(0, -20 * s), maxf(26, 22 * s), Mood.at(a, time))

# 頭の上のひとこと（まん中ぞろえ。長くても切れない）
	_draw_vita(func(w): return _vita_from(w, center, func(q): return q), FLAT_UNIT * 1.4 * s)
	_draw_gather(func(w): return center(int(w.cell)), FLAT_UNIT * 1.4 * s)

func _say(at: Vector2, text: String, fs: int, chain: bool) -> void:
	if _later(_say.bind(at, text, fs, chain)):
		return
	var font := UI.theme().default_font
	var from := at - Vector2(font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x / 2, 0)
	pen.draw_string_outline(font, from, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 4, Color("#140c1c"))
	pen.draw_string(font, from, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color("#8fe8ff") if chain else Color("#fff4cf"))

func _villager(a: Dictionary) -> String:
	return VILLAGERS[int(str(a.id).substr(1)) % VILLAGERS.size()]

# 連携が決まった場所にいるあいだの、ふきだし（「追いうち！」など）
# 考えごと（帰るか進むか）の吹き出し：その場所を出る前の THINK 秒
func _think_bubble(v: Dictionary) -> String:
	if not v.staying or not v.has("visit") or not v.visit.has("think") or v.visit.get("echo", false) or time < float(v.visit.leave) - PatrolCore.THINK:
		return ""
	return UI.BUBBLES[v.visit.think]

func _chain_bubble(v: Dictionary) -> String:
	if not v.get("staying", false) or not (v.get("visit") is Dictionary) or not v.visit.has("chains"):
		return ""
	return Core.CHAIN_INFO[v.visit.chains[0]].name + "！"

# ===== 山場：ピンチで逃げる人が、落とし物を落とす瞬間（ユーザー指示 2026-12-27） =====
const DROP_NAMES := {"iron_sword": "剣", "secret_orb": "秘宝の玉", "potion": "霊薬", "silver_coin": "銀貨のふくろ"}
const SCENE_BEFORE := 1.0  # 落とす何秒前から、ゆっくりにするか（巡回の時計で）
const SCENE_AFTER := 0.8
const SCENE_PACE := 0.35   # 落とす直前
const POP_PACE := 0.8      # 落としたあと（ポンとはねる所は、もたつかせない）
const DROP_FALL := 0.75    # ポンととび出して、床に落ちつくまで
const HOPS := [[0.0, 0.42, 1.15], [0.42, 0.64, 0.32], [0.64, 0.75, 0.1]]  # はね方 [始まり, 終わり, 高さ]
const OOPS := 0.8           # 落とした人のひとこと
const DROP_SAY := 1.6      # 名前を出している秒
var drops: Array = []      # PatrolCore.dropSpots
var star := {}             # いちばん先の「ピンチの落とし物」。ここだけ ゆっくり見せる

func _in_scene() -> bool:
	return not star.is_empty() and not ghost and not Motion.reduced and time >= star.t - SCENE_BEFORE and time <= star.t + SCENE_AFTER

# 「速い」をえらんだ人には、ゆっくりにしない
func _scene_pace() -> float:
	if not _in_scene() or speed > 1.0:
		return 1.0
	return SCENE_PACE if time < star.t else POP_PACE

# 落とし物1つ。at＝床の場所、unit＝人の絵の横はば
func _draw_drop(w: Dictionary, at: Vector2, unit: float) -> void:
	var dt: float = time - w.t
	var up := 0.0
	for h in HOPS:
		if dt >= h[0] and dt < h[1] and not Motion.reduced:
			var k: float = (dt - h[0]) / (h[1] - h[0])
			up = 4.0 * k * (1.0 - k) * h[2] * unit * (1.0 if w.big else 0.6)
	if dt < 0.35 and not Motion.reduced:  # とび出した所の、ポンという けむり
		var q: float = dt / 0.35
		for j in 7:
			var an := j / 7.0 * PI * 2
			board.draw_circle(at + Vector2(cos(an), sin(an) * 0.6) * unit * (0.15 + 0.45 * q) - Vector2(0, unit * 0.25), unit * 0.11 * (1.0 - q) * (1.0 if w.big else 0.6), Color(1, 0.96, 0.84, 0.9 * (1.0 - q)))
	var t: Texture2D = tex.get("drop_" + w.item)
	var s: float = unit * (0.95 if w.big else 0.4)
	board.draw_set_transform(at, 0, Vector2(1, 0.4))
	board.draw_circle(Vector2.ZERO, s * 0.42, Color(0, 0, 0, 0.4))
	board.draw_set_transform(Vector2.ZERO)
	if t != null:
		var r := Rect2(at + Vector2(-s / 2, -s * 0.8 - up), Vector2(s, s))
		if w.big:  # 床にまぎれないように ふちどる。落ちてすぐは金の光
			var shine := clampf((DROP_FALL + DROP_SAY - dt) / 0.4, 0, 1)
			if shine > 0:
				board.draw_texture_rect(glow_tex, r.grow(s * 0.45), false, Color(1, 0.78, 0.35, 0.75 * shine))
			for o in [Vector2(-1.5, 0), Vector2(1.5, 0), Vector2(0, -1.5), Vector2(0, 1.5)]:
				board.draw_texture_rect(t, Rect2(r.position + o, r.size), false, Color(0, 0, 0, 0.8))
		board.draw_texture_rect(t, r, false, Color(1.35, 1.35, 1.35) if w.big else Color.WHITE)
	if w.big and dt > DROP_FALL and dt < DROP_FALL + 0.6:  # 落ちた所で、1度だけ光る
		var p: float = (dt - DROP_FALL) / 0.6
		for j in 6:
			var an := j / 6.0 * PI * 2 + 0.3
			var dir := Vector2(cos(an), sin(an) * 0.6)
			board.draw_line(at + dir * s * (0.5 + p * 0.5) - Vector2(0, s * 0.4), at + dir * s * (0.65 + p * 0.7) - Vector2(0, s * 0.4), Color(1, 0.88, 0.5, 1 - p), 2.0)

# ===== 左上の数：冒険者・魔物・宝物を1行ずつ（ユーザー指示 2026-12-30） =====
# 画面を歩くのは代表の8人までなので、できごとの進みぐあいに合わせて ふやし、最後に月の本当の数になる
func _so_far(kind: String, total: int) -> int:
	if time >= plan.duration:
		return total
	var now := 0
	var all := 0
	for e in events:
		if e.get("kind") == kind:
			var n := maxi(1, int(e.get("count", 1)))
			all += n
			if e.t <= time:
				now += n
	return 0 if all == 0 else int(round(float(total) * now / all))

func tally() -> Dictionary:
	var rep: Dictionary = input.get("report", {})
	var c: Dictionary = plan.counts
	var esc := int(rep.get("escaped", c.escaped))
	var fell := int(rep.get("souls", c.defeated))
	var home := _so_far("escaped", esc)
	var down := _so_far("defeated", fell)
	var inside: int = plan.adventurers.filter(func(a): return a.visits.size() and a.visits[0].arrive <= time).size()
	var came := int(round(float(esc + fell) * inside / maxi(1, plan.adventurers.size())))
	var lost := _so_far("monster", int(Core.or0(input.get("monsterLoss"))))
	var took := _so_far("loot", int(rep.get("treasureTaken", c.looters)))
	return {"came": maxi(came, home + down), "home": home, "down": down,
		"monsters": int(input.get("monstersLeft", 0)) + int(Core.or0(input.get("monsterLoss"))) - lost, "lost": lost,
		"goods": int(input.get("goodsLeft", 0)) + int(rep.get("treasureTaken", c.looters)) - took, "took": took}

const TALLY_H := 30.0
func _draw_tally() -> void:
	if ghost or stage or card != null:  # 成績の紙が出たら、同じ数を ならべない
		return
	var n := tally()
	var rows := [["ui_awareness", "冒険者", [["来た", "%d人" % n.came], ["帰った", "%d人" % n.home], ["倒れた", "%d人" % n.down]]],
		["ui_monsters", "魔物", [["残り", "%d匹" % n.monsters], ["やられた", "%d匹" % n.lost]]],
		["btn_stock", "宝物", [["残り", "%d人分" % n.goods], ["取られた", "%d人分" % n.took]]]]
	var font := UI.theme().default_font
	var box := Rect2(10, 10, 398, TALLY_H * rows.size() + 8)
	pen.draw_style_box(UI.box(Color(0.08, 0.05, 0.12, 0.9), Color("#c9a85a"), 1, 6), box)
	for i in rows.size():
		var y := box.position.y + 4 + TALLY_H * i
		if i:
			pen.draw_line(Vector2(box.position.x + 10, y), Vector2(box.end.x - 10, y), Color(0.79, 0.66, 0.35, 0.3), 1.0)
		var pic: Texture2D = tex.get(rows[i][0])
		if pic != null:
			pen.draw_texture_rect(pic, Rect2(box.position.x + 10, y + 4, 22, 22), false)
		pen.draw_string(font, Vector2(box.position.x + 38, y + 21), rows[i][1], HORIZONTAL_ALIGNMENT_LEFT, -1, 14, UI.GOLD)
		for j in rows[i][2].size():
			var x: float = box.position.x + [98.0, 194.0, 298.0][j]
			var cell: Array = rows[i][2][j]
			pen.draw_string(font, Vector2(x, y + 21), cell[0], HORIZONTAL_ALIGNMENT_LEFT, -1, 13, UI.MUTED)
			x += font.get_string_size(cell[0], HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x + 6
			pen.draw_string(font, Vector2(x, y + 21), cell[1], HORIZONTAL_ALIGNMENT_LEFT, -1, 16, UI.TEXT)

# ===== ヴィータ：けがをした所から少し、倒れた所から大きく うかび、右上の数に すいこまれる（ユーザー指示 2026-12-27） =====
const VITA_RISE := 0.9     # ふわっと うかぶ秒
const VITA_FLY := 0.7      # 数へ すいこまれる秒
var vitas: Array = []      # PatrolCore.vitaSpots
var vita_all := 0          # この月の本当の数。見終わると、ここまでふえる

# ===== 落とし物の回収：最後の客が帰ったあと、床の落とし物が右上の数へ あつまる（ユーザー指示 2026-12-29。見せるだけで、お金は月末の計算のまま） =====
const GATHER := 1.1
var drop_all := 0      # この月に、落とし物を売って入ったゴールド
var gather_at := INF

func _gathered(w: Dictionary) -> float:  # 0＝床にある　1＝あつめおわった
	return 0.0 if drop_all <= 0 else clampf((time - gather_at - 0.3 * float(int(w.who) % 4) / 4.0) / (GATHER - 0.3), 0, 1)

func _drop_box() -> Rect2:
	return Rect2(board.size.x - 242, 56 if vitas.size() else 10, 232, 40)

func _draw_gather(at: Callable, unit: float) -> void:
	if _later(_draw_gather.bind(at, unit)):
		return
	if drop_all <= 0 or time < gather_at:
		return
	var box := _drop_box()
	var goal := box.position + Vector2(22, 20)
	var done := time >= gather_at + GATHER or Motion.reduced
	if not Motion.reduced:
		for w in drops:
			var k := _gathered(w)
			var t: Texture2D = tex.get("drop_" + w.item)
			if k >= 1 or t == null:
				continue
			var from: Vector2 = at.call(w)
			var pos := from.lerp(goal, k * k) - Vector2(0, sin(k * PI) * unit * 1.2)
			var s := lerpf(unit * (0.95 if w.big else 0.4), 24.0, k * k)
			pen.draw_texture_rect(glow_tex, Rect2(pos - Vector2(s, s), Vector2(s, s) * 2), false, Color(1, 0.78, 0.35, 0.6))
			pen.draw_texture_rect(t, Rect2(pos - Vector2(s, s) / 2, Vector2(s, s)), false)
	var font := UI.theme().default_font
	pen.draw_style_box(UI.box(Color(0.08, 0.05, 0.12, 0.9), UI.GOLD if done else Color("#c9a85a"), 2 if done else 1, 6), box)
	var coin: Texture2D = tex.get("ui_gold")
	if coin != null:
		pen.draw_texture_rect(coin, Rect2(goal - Vector2(13, 13), Vector2(26, 26)), false)
	pen.draw_string(font, box.position + Vector2(40, 26), "落とし物", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, UI.MUTED)
	if done:
		pen.draw_string(font, box.position + Vector2(96, 28), "+%dゴールド" % drop_all, HORIZONTAL_ALIGNMENT_RIGHT, 128, 18, UI.GOLD)

func _vita_box() -> Rect2:
	return Rect2(board.size.x - (320 if stage else 172), 24 if stage else 10, 162, 40)

# うかび出た時の、その人の場所（うかんでからは人を追わない）
func _vita_from(w: Dictionary, to_pos: Callable, to_screen: Callable) -> Vector2:
	var a: Dictionary = plan.adventurers[w.who]
	var v := _visit_at(a, minf(w.t, a.end), to_pos)
	return to_screen.call(v.pos if not v.is_empty() else to_pos.call(int(a.visits[-1].cell)))

func _vita_shown() -> int:
	if time >= plan.duration:
		return vita_all
	var n := 0
	for w in vitas:
		if time >= w.t + (0.0 if Motion.reduced else VITA_RISE + VITA_FLY):
			n += int(w.n)
	return n

# at：人の番号 → いまの画面の場所（足もと）。unit＝人の絵の横はば
func _draw_vita(at: Callable, unit: float) -> void:
	if _later(_draw_vita.bind(at, unit)):
		return
	if vitas.is_empty() and not stage:
		return
	var box := _vita_box()
	var goal := box.position + Vector2(22, 20)
	var t: Texture2D = tex.get("vita")
	var hit := 0.0
	for w in vitas:
		var dt: float = time - w.t
		var late: float = dt - VITA_RISE - VITA_FLY
		if late >= 0 and late < 0.25:
			hit = maxf(hit, 1.0 - late / 0.25)
		if dt < 0 or late >= 0 or Motion.reduced or t == null:
			continue
		var s: float = clampf(unit * (0.9 if w.big else 0.42), 14, 60)
		var from: Vector2 = at.call(w) - Vector2(0, unit * 0.6)
		var up := clampf(dt / VITA_RISE, 0, 1)
		var pos := from + Vector2(sin(dt * 5.0 + w.who) * unit * 0.12, -unit * 0.9 * (1.0 - (1.0 - up) * (1.0 - up)))
		var fly := clampf((dt - VITA_RISE) / VITA_FLY, 0, 1)
		pos = pos.lerp(goal, fly * fly)
		s = lerpf(s, 22.0, fly * fly)
		pen.draw_texture_rect(glow_tex, Rect2(pos - Vector2(s, s), Vector2(s, s) * 2), false, Color(0.45, 0.75, 1.0, 0.7 * minf(1.0, dt * 5)))
		pen.draw_texture_rect(t, Rect2(pos - Vector2(s, s) / 2, Vector2(s, s)), false, Color(1, 1, 1, minf(1.0, dt * 5)))
	var font := UI.theme().default_font
	pen.draw_style_box(UI.box(Color(0.08, 0.05, 0.12, 0.9), Color("#c9a85a").lerp(Color("#bfe6ff"), hit), 1, 6), box)
	if t != null:
		pen.draw_texture_rect(t, Rect2(goal - Vector2(13, 13), Vector2(26, 26)), false)
	pen.draw_string(font, box.position + Vector2(40, 26), "ヴィータ", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, UI.MUTED)
	pen.draw_string(font, box.position + Vector2(96, 28), str(_vita_shown()), HORIZONTAL_ALIGNMENT_RIGHT, 56, 20, UI.TEXT.lerp(Color("#bfe6ff"), hit))

func _drop_label(w: Dictionary, at: Vector2, unit: float) -> void:
	if _later(_drop_label.bind(w, at, unit)):
		return
	if w.big and time >= w.t + DROP_FALL and time < w.t + DROP_FALL + DROP_SAY:
		var fs := int(maxf(13, unit * 0.24))
		var text := "落とし物：" + str(DROP_NAMES[w.item])
		var font := UI.theme().default_font
		var from := at + Vector2(-font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x / 2, fs * 1.4)
		pen.draw_string_outline(font, from, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 5, Color("#140c1c"))
		pen.draw_string(font, from, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, UI.GOLD)

# あわてて逃げる人の汗：頭の左右から、大きなしずくが はねる（小さくて気づきにくかった。ユーザー指示 2026-12-29）
# p＝頭のまん中、unit＝人の絵の横はば
const SWEAT_TINT := Color(0.8, 0.92, 1.15)  # 顔が青ざめる
# 欲が出ている人：頭の横で、金貨がくるくる回る（ユーザーの案 2027-01-02）。逃げるときは汗に変わる
func _greedy(a: Dictionary) -> bool:
	var on := false
	for v in a.visits:
		if time < float(v.arrive):
			break
		on = v.get("greed", false) and not (v.get("think", "") in ["tempt", "dare"] and time < float(v.leave) - PatrolCore.THINK)
	return on

func _greed(p: Vector2, unit: float) -> void:
	var turn := cos(time * 5.0)
	var w := unit * maxf(0.4, absf(turn))
	var tint := Color(1, 1, 1) if absf(turn) > 0.5 else Color(0.85, 0.75, 0.6)
	board.draw_circle(p, unit * 0.72, Color(1.0, 0.8, 0.25, 0.22))
	board.draw_texture_rect(tex.get("ui_gold"), Rect2(p - Vector2(w, unit) / 2, Vector2(w, unit)), false, tint)

func _sweat(p: Vector2, unit: float) -> void:
	for k in 6:
		var side := -1.0 if k % 2 == 0 else 1.0
		var ph := fmod(time * 1.7 + k / 6.0, 1.0)
		var up := 0.34 * sin(ph * PI) - 0.12 * ph
		var q := p + Vector2(side * unit * (0.2 + 0.36 * ph), -unit * (up + 0.05 * (k / 2)))
		var r := unit * 0.085 * (1.0 - 0.35 * ph)
		var a := 1.0 - ph * ph
		var tail := Vector2(-side * 0.8, -1.5) * r if ph < 0.5 else Vector2(-side * 0.5, -2.0) * r
		for w in [[1.45, Color(0.05, 0.12, 0.3, a)], [1.0, Color(0.45, 0.82, 1.0, a)]]:
			var n: Vector2 = tail.normalized().orthogonal() * r * 0.8 * w[0]
			board.draw_colored_polygon(PackedVector2Array([q + n, q + tail * w[0], q - n]), w[1])
			board.draw_circle(q, r * w[0], w[1])
		board.draw_circle(q + Vector2(-r, -r) * 0.25, r * 0.35, Color(1, 1, 1, a))

# いま開いている宝箱。1人ずつ開けられるので、開けた人が はなれると また閉まる
const CHEST_SHUT := 0.5  # はなれてから閉まるまでの秒
func _taken_chests() -> Dictionary:
	var out := {}
	for a in plan.adventurers:
		if not Core.truthy(a.loot):
			continue
		for v in a.visits:
			if v.arrive <= time and time < v.leave + CHEST_SHUT and str(v.event).begins_with("loot"):
				out[int(v.cell)] = true
	return out

# パーティのならび方：1人が前、2人が斜めうしろ（3Dは方眼の向き、2Dは画面の向き）
const TEAM_ISO := [Vector2.ZERO, Vector2(-0.55, 0.0), Vector2(0.0, 0.55)]
const TEAM_FLAT := [Vector2.ZERO, Vector2(-0.45, -0.3), Vector2(-0.45, 0.3)]

# 冒険者の、いまの場所（PatrolCore.adventurerAt を画面の座標に）
func _visit_at(a: Dictionary, t: float, to_pos := Callable()) -> Dictionary:
	var at := to_pos if to_pos.is_valid() else center
	var w := PatrolCore.adventurerAt(a, t)
	if w.is_empty():
		return {}
	var vs: Array = a.visits
	var v: Dictionary = vs[w.index]
	var from: Vector2 = at.call(w.a)
	var to: Vector2 = at.call(w.b)
	var out := {"pos": from.lerp(to, w.p), "flip": to.x < from.x, "staying": w.staying, "dead": false, "index": w.index}
	if w.a != w.b:  # 止まっているあいだも、来た向きのまま
		out["from"] = from
		out["to"] = to
	if w.staying:
		out.merge({"hp": v.hpBefore + (v.hpAfter - v.hpBefore) * clampf((t - v.arrive) / maxf(0.01, v.leave - v.arrive), 0, 1), "event": v.event, "visit": v})
		out.dead = a.deathVisit == w.index and t >= v.leave
	else:
		var prev: Dictionary = vs[maxi(0, w.index - 1)]
		out.merge({"hp": prev.hpAfter, "event": "", "visit": prev})
	return out

# いま戦っていない魔物の場所（方眼）
func _idle_monsters(fighting: Dictionary) -> Array:
	var out: Array = []
	for m in plan.monsters:
		if fighting.has(m.id) or not PatrolCore.monsterOut(m, time):
			continue
		var at := PatrolCore.monsterAt(m, time)
		out.append(_groom(at.a).lerp(_groom(at.b), at.p))
	return out

# 手のあいた魔物が、すぐ横を通る冒険者へ つっかかる向きと強さ（見せるだけ）。gs：いま歩いている冒険者の場所（方眼）
func _swipe(g: Vector2, gs: Array, k: int, late := 0.0) -> Dictionary:
	var best := SWIPE_NEAR
	var to := Vector2.ZERO
	for q in gs:
		var dd: float = g.distance_to(q)
		if dd < best:
			best = dd
			to = q
	if best >= SWIPE_NEAR:
		return {}
	var x := fmod(time + k * 0.27 + late, 0.8)
	var l: float = FM._lunge(x) * clampf((SWIPE_NEAR - best) / 0.4, 0, 1)
	return {"to": to, "lunge": l, "slash": l > 0.45, "frame": 5 if l > 0.3 else 4 if x > 0.62 else 0}

func _sprite(name: String, pos: Vector2, w: float, flip: bool, alpha: float, dir := "", mod := Color(1, 1, 1), act := 0, walk := true) -> void:
	var rect := Rect2(pos + Vector2(-w / 2, -w * 0.8), Vector2(w, w))
	# ドット絵（PixelSprites）。足もとにかげ、歩く2コマ、向き（left は横の反転）
	var id := name.trim_prefix("unit_")
	if PS.IDS.has(id) or PS.ART.has(id) or PS.has_sheet(id):
		var d := dir if dir != "" else ("left" if flip else "down")
		if mode == "iso" and fancy:
			_cast(PS.texture(id, d, act), pos, w, alpha)
			var lit: Color = ground.glow_on(cell_at(pos))
			mod = Color(mod.r * lit.r, mod.g * lit.g, mod.b * lit.b)
		var f := act if act > 0 else 0 if not walk else int(floor(time * (3 if id.begins_with("boss_") else 7 if PS.has_sheet(id) else 4) + step_phase)) % (4 if PS.has_sheet(id) else 2)
		board.draw_set_transform(pos + Vector2(0, w * 0.17), 0, Vector2(1, 0.32))
		board.draw_circle(Vector2.ZERO, w * (0.24 if mode == "iso" and fancy else 0.32), Color(0, 0, 0, 0.45 * alpha))
		board.draw_set_transform(Vector2.ZERO)
		board.draw_texture_rect(PS.texture(id, d, f), rect, false, Color(mod.r, mod.g, mod.b, alpha))
		return
	var t: Texture2D = tex.get(name)
	if t == null:
		board.draw_circle(pos, w * 0.3, Color(0.8, 0.7, 0.9, alpha))
		return
	if flip:
		board.draw_set_transform(Vector2(pos.x * 2, 0), 0, Vector2(-1, 1))
	board.draw_texture_rect(t, rect, false, Color(mod.r, mod.g, mod.b, alpha))
	board.draw_set_transform(Vector2.ZERO)

# 画面の点 → 方眼の場所
func cell_at(p: Vector2) -> Vector2:
	var a: float = (p.x - cam.x) / (ISO_TW / 2 * cam.zoom)
	var b: float = (p.y - cam.y) / (ISO_TH / 2 * cam.zoom)
	return Vector2((a + b) / 2, (b - a) / 2)

# いちばん近い火の、反対がわへのびる影
func _cast(t: Texture2D, pos: Vector2, w: float, alpha: float) -> void:
	var s: Vector3 = ground.shadow_at((pos - Vector2(cam.x, cam.y)) / cam.zoom)
	if s.z < 0.05:
		return
	var feet := pos + Vector2(0, w * 0.17)
	board.draw_set_transform_matrix(Transform2D(Vector2(1, 0), -Vector2(s.x, s.y), feet))
	board.draw_texture_rect(t, Rect2(-w / 2, -w * 0.97, w, w), false, Color(0, 0, 0, 0.5 * s.z * alpha))
	board.draw_set_transform_matrix(Transform2D.IDENTITY)

# いま戦っている相手（魔物の id か "boss"）→ その冒険者の visit
func _fighting() -> Dictionary:
	var out := {}
	for a in plan.adventurers:
		var v := _visit_at(a, time)
		if not v.is_empty() and v.staying and not v.dead and FM.is_fight(v.visit) and time <= float(v.visit.leave):
			out[str(v.visit.get("opponent", ""))] = v.visit
	return out

# 毒にかかっている人（体力の棒をむらさきに）
static func _sick(v: Dictionary) -> bool:
	var at = v.get("visit")
	return at is Dictionary and bool(at.get("venom", false))

func _hp(pos: Vector2, rate: float, s: float, sick := false) -> void:
	var w := 15 * s
	var top := pos + Vector2(-w / 2, -19 * s)
	pen.draw_rect(Rect2(top, Vector2(w, 4)), Color(0, 0, 0, 0.7))
	pen.draw_rect(Rect2(top, Vector2(w * clampf(rate, 0, 1), 4)), Color("#b45fe0") if sick else Color("#5fd16b") if rate > 0.3 else Color("#e0a040"))

func _boss_art() -> String:
	return _staff_art("bossRace")

# 社員の絵（bossRace＝ボス、clerkRace＝売店の店番）
func _staff_art(key: String) -> String:
	var race := str(input.get(key, ""))
	return BOSS_ART.get(RACE_KEYS.get(race, race), "unit_boss_slime")

func _monster_art(key) -> String:
	var id := str(key).split(":")[0]
	return "unit_" + id if PS.IDS.has(id) else MONSTER_ART.get(id, "unit_slime")

# ===== 斜めの表示 =====
func gcell(c: int) -> Vector2:
	return Vector2((c % Core.GRID_W) + 0.5, (c / Core.GRID_W) + 0.5) + Vector2(shifts[c / Core.GRID_CELLS] if c / Core.GRID_CELLS < shifts.size() else Vector2i(0, -Core.GRID_H * (c / Core.GRID_CELLS)))

func _groom(room_id) -> Vector2:
	return gcell(int(plan.map.rooms[int(room_id)].cell))

# 方眼の座標 → 画面の座標
func iso_point(gx: float, gy: float) -> Vector2:
	var z: float = cam.zoom
	return Vector2(cam.x + (gx - gy) * ISO_TW / 2 * z, cam.y + (gx + gy) * ISO_TH / 2 * z)

# 壁のブロックを置くマス（掘っていないマスで、床と8方向でとなり合うもの）。キーは Vector2i
func _iso_walls() -> Array:
	var dug := {}
	for r in plan.map.rooms:
		dug[Vector2i(r.x, r.y)] = true
	var out := {}
	for c in dug:
		for dy in range(-1, 2):
			for dx in range(-1, 2):
				if not dug.has(c + Vector2i(dx, dy)):
					out[c + Vector2i(dx, dy)] = true
	return out.keys()

func _iso_bounds() -> Rect2:
	var a := 1e9
	var b := -1e9
	var c := 1e9
	var d := -1e9
	var pts: Array = []
	for r in plan.map.rooms:
		pts.append(Vector2i(r.x, r.y))
	pts.append_array(walls)
	for p in pts:
		for o in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1)]:
			var sx := float(p.x + o.x - p.y - o.y) * ISO_TW / 2
			var sy := float(p.x + o.x + p.y + o.y) * ISO_TH / 2
			a = minf(a, sx)
			b = maxf(b, sx)
			c = minf(c, sy)
			d = maxf(d, sy)
	c -= Ground.TALL
	for r in plan.map.rooms:  # 光の扉と「入口」の字の上まで入れる
		if r.kind == "entrance":
			c = minf(c, (r.x + r.y) * ISO_TH / 2 - ISO_TW * 1.55)
	return Rect2(a, c, b - a, d - c)

# 全体が入る拡大。大きなダンジョンで人物が小さくなりすぎるときは、入口から始めて冒険者を追う（whole なら全体）
func _fit_iso(whole := false) -> void:
	var W := board.size.x
	var H := STAGE_TALL if stage else board.size.y
	var b := _iso_bounds()
	var fit := minf((W - 20) / b.size.x, (H - 20) / b.size.y)
	var near := not whole
	cam = {"zoom": clampf(ISO_NEAR_TILE / ISO_TW if near else fit, 0.2, 2.4), "x": 0.0, "y": 0.0}
	follow = near
	if not near:
		cam.x = W / 2 - (b.position.x + b.size.x / 2) * cam.zoom
		cam.y = H / 2 - (b.position.y + b.size.y / 2) * cam.zoom
	else:
		var e = plan.map.rooms[0]
		for r in plan.map.rooms:
			if r.kind == "entrance":
				e = r
				break
		_iso_center(cam, e.x + 0.5, e.y + 0.5)

# stage：マス (gx, gy) をまん中に、z 倍で見せる（chase なら、冒険者を追う）
func look_at_cell(gx: float, gy: float, z: float, chase := false) -> void:
	cam.zoom = z
	_iso_center(cam, gx, gy)
	follow = chase

func _iso_center(c: Dictionary, gx: float, gy: float) -> void:
	c.x = board.size.x / 2 - (gx - gy) * ISO_TW / 2 * c.zoom
	c.y = board.size.y / 2 - (gx + gy) * ISO_TH / 2 * c.zoom

func _zoom(factor: float, at = null) -> void:
	var p: Vector2 = at if at != null else board.size / 2
	var z := clampf(cam.zoom * factor, 0.2, 3.0)
	var k: float = z / cam.zoom
	cam.x = p.x - (p.x - cam.x) * k
	cam.y = p.y - (p.y - cam.y) * k
	cam.zoom = z

# 「追う」：動いている冒険者のまん中へ、カメラを少しずつ寄せる
func _iso_follow(dt: float) -> void:
	var sum := Vector2.ZERO
	var n := 0
	for a in ([plan.adventurers[star.who]] if _in_scene() else plan.adventurers):
		var v := _visit_at(a, time, gcell)
		if v.is_empty() or v.dead:
			continue
		sum += v.pos
		n += 1
	if not n:
		return
	var goal := cam.duplicate()
	_iso_center(goal, sum.x / n, sum.y / n)
	var k := minf(1.0, dt * 2.5)
	cam.x += (goal.x - cam.x) * k
	cam.y += (goal.y - cam.y) * k

# ドラッグで動かす・ホイールとピンチで拡大
func _board_input(e: InputEvent) -> void:
	if mode != "iso":
		return
	if e is InputEventMouseButton:
		if e.button_index == MOUSE_BUTTON_WHEEL_UP and e.pressed:
			_zoom(1.15, e.position)
		elif e.button_index == MOUSE_BUTTON_WHEEL_DOWN and e.pressed:
			_zoom(1 / 1.15, e.position)
		elif e.button_index == MOUSE_BUTTON_LEFT:
			drag_at = e.position if e.pressed else null
			if e.pressed and follow:
				follow = false
				_sync_buttons()
	elif e is InputEventMouseMotion and drag_at != null:
		cam.x += e.position.x - drag_at.x
		cam.y += e.position.y - drag_at.y
		drag_at = e.position
	elif e is InputEventMagnifyGesture:
		_zoom(e.factor, e.position)
	elif e is InputEventPanGesture:
		cam.x -= e.delta.x * 8
		cam.y -= e.delta.y * 8

func _iso_tile_matrix(lift := 0.0) -> void:
	var z: float = cam.zoom
	board.draw_set_transform_matrix(Transform2D(Vector2(ISO_TW / 2 * z, ISO_TH / 2 * z), Vector2(-ISO_TW / 2 * z, ISO_TH / 2 * z), Vector2(cam.x, cam.y - lift)))

func _offscreen(q: Vector2, m: float, extra := 0.0) -> bool:
	return q.x < -m or q.x > board.size.x + m or q.y < -m or q.y > board.size.y + m + extra

func _draw_iso() -> void:
	var z: float = cam.zoom
	var unit := ISO_TW * z / 64.0
	var m := ISO_TW * z * 1.5
	_iso_tile_matrix()
	# 入口の外から差しこむ光（床の上。壁はあとで上に重なる）
	Light.draw(board, input.rooms, (input.rooms as Array).find("entrance"), int(input.roomCols), int(input.roomRows), Core.GRID_W, Vector2.ZERO, 1.0, time)
	board.draw_set_transform(Vector2.ZERO)
	# 人物・宝箱・壁を、奥（x + y が小さい）から手前の順に描く
	var size := clampf(ISO_TW * z * (GHOST_SIZE if ghost else UNIT_SIZE), 5, 34)
	var items: Array = []
	var units: Array = []
	var fighting := {}
	var advs: Array = plan.adventurers
	var states: Array = []
	for a in advs:
		var v := _visit_at(a, time, gcell)
		states.append(v)
		if not v.is_empty() and v.staying and not v.dead and FM.is_fight(v.visit):
			fighting[str(v.visit.get("opponent", ""))] = v
	var walkers: Array = []
	var idle := _idle_monsters(fighting)
	var span := ISO_TW * z * 0.9  # 向かい合うはなれを、画面のピクセルに
	var font := UI.theme().default_font
	for i in advs.size():
		var a: Dictionary = advs[i]
		var v: Dictionary = states[i]
		if v.is_empty():
			continue
		var g: Vector2 = v.pos
		if v.dead:  # 倒れた冒険者は うすくなって消え、ヴィータがうかぶ（_draw_vita）
			var p := clampf((time - a.end) / 0.8, 0, 1)
			items.append([g.x + g.y, false, func():
				_sprite(UI.ADV_ART.get(a.get("job", "normal"), "unit_adv_explorer"), iso_point(g.x, g.y), size * 3.6, false, 1.0 - p, "down", Color(1, 1, 1), 6, false)])
			continue
		var in_fight: bool = v.staying and FM.is_fight(v.visit)
		var ap: Dictionary = FM.adv_pose(v.visit, time) if v.staying else {}
		var moving: bool = not v.staying
		# 人ごとに少しだけ横にずれて歩く（歩いても止まっても同じ。戦うときだけ まん中へ）
		var ang := float(i) / maxf(1, advs.size()) * PI * 2 + 0.6
		var rr := (0.16 if advs.size() > 1 else 0.0) * (1.0 - (FM.near(v.visit, time) if v.staying else 0.0))
		g += Vector2(cos(ang), sin(ang)) * rr
		if in_fight and a.party >= 0:
			g += TEAM_ISO[a.slot % 3]
		if not in_fight:
			walkers.append(g)
		# 歩きながら、横から来た魔物へ ひとふり（見せるだけ）
		var cut := _swipe(g, idle, i, 0.4) if not in_fight and not ghost and moving else {}
		var cut_side := 1.0
		units.append(g)
		var flip := false
		var dir := "down"
		if v.has("from"):
			var dv: Vector2 = iso_point(v.to.x, v.to.y) - iso_point(v.from.x, v.from.y)
			flip = dv.x < 0
			dir = PS.facing(dv.x, dv.y)
		if in_fight and not FM.hurt_only(v.visit):
			dir = "right"
		var carrying: bool = Core.truthy(a.loot) and a.visits.any(func(x): return str(x.event).begins_with("loot") and x.leave <= time)
		var bubble: String = UI.BUBBLES.get(str(v.event).split(":")[0], "") if v.staying and not v.visit.get("mute", false) else ""
		var think := _think_bubble(v)
		if think != "":
			bubble = think
		if v.has("visit") and v.visit.get("notes", []).has("bell") and time < float(v.visit.arrive) + 0.9:  # 鳴らしてから、魔物が来る
			bubble = UI.BUBBLES.bell
		var chain := _chain_bubble(v)
		if chain != "":
			bubble = chain
		var hp: float = v.hp
		var mood := Mood.at(a, time)
		var stress: float = float(v.visit.get("stress", 0)) if v.has("visit") else 0.0
		if not cut.is_empty() and cut.lunge > 0:
			cut_side = 1.0 if (iso_point(cut.to.x, cut.to.y) - iso_point(g.x, g.y)).x >= 0 else -1.0
			dir = "right" if cut_side > 0 else "left"
			flip = cut_side < 0
		if ghost:
			items.append([g.x + g.y, false, func():
				var pos := iso_point(g.x, g.y) + Vector2(0, -absf(sin(time * 11 + i)) * 2 * z if moving else 0.0)
				step_phase = i * 1.3
				_sprite(_villager(a), pos, size * 3.6, flip, GHOST_ALPHA, dir, GHOST_TINT, 0, moving)
				_feel(pos + Vector2(0, -size * 3.1), maxf(28, size * 3.0), mood)])
			continue
		items.append([g.x + g.y, false, func():
			var q := iso_point(g.x, g.y)
			var hop := -absf(sin(time * 11 + i)) * 2 * z if moving else 0.0
			var fleeing: bool = v.has("visit") and v.visit.get("flee", false)
			var pos := q + Vector2((ap.dx * span + FM.shake(ap, time, z)) if not ap.is_empty() else sin(time * 22 + i) * 1.5 * z if fleeing else 0.0, hop)
			step_phase = i * 1.3
			_sprite(UI.ADV_ART.get(a.get("job", "normal"), "unit_adv_explorer"), pos, size * 3.6, flip, 1.0, dir, FM.modulate(ap) if not ap.is_empty() else SWEAT_TINT if fleeing else Color(1, 1, 1), int(ap.get("frame", 0)) if not ap.is_empty() else 5 if cut.get("lunge", 0.0) > 0.3 else 0, moving)
			if not cut.is_empty():
				FM.draw_attack(board, pos, size * 3.6, cut_side, cut, str(a.get("job", "")))
			if not moving and FM.RISE.has(str(v.event)):
				FM.draw_rise(board, pos, size * 3.2, time, FM.RISE[str(v.event)])
			if not ap.is_empty():
				FM.draw_attack(board, pos, size * 3.6, 1, ap, str(a.get("job", "")))
				FM.draw_impact(board, pos + Vector2(0, -size * 1.6), size * 3.6, ap)
			if carrying:
				board.draw_circle(pos + Vector2(-size * 0.8, -size * 0.6), size * 0.32, Color("#e4b33d"))
			_hp_bar(pos.x, pos.y - size * 3.3, size * 2.2, hp, maxf(3, size * 0.3), _sick(v))
			_lv_tag(Vector2(pos.x - size * 1.1, pos.y - size * 3.15), a, size * 0.75)
			if fleeing:
				_sweat(pos + Vector2(0, -size * 2.5), size * 3.6)
			elif _greedy(a):
				_greed(pos + Vector2(size * 1.55, -size * 2.2), maxf(18, size * 1.3))
			if str(a.get("patron", "")) != "":  # 常連は、足もとに名前
				var fs := int(maxf(12, size * 0.7))
				var at := pos + Vector2(-font.get_string_size(a.patron, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x / 2, fs + 2)
				_word(at, a.patron, fs, Color("#ffd98a"), 4)
			if bubble == "":
				_feel(pos + Vector2(0, -size * 3.7), maxf(28, size * 3.0), mood)
			if stress > 0.6:
				_word(pos + Vector2(size * 0.7, -size * 2.6), "！", int(maxf(10, size * 0.9)), Color("#ff6a5a"), 3)
			if bubble != "":
				_say(pos + Vector2(0, -size * 3.6 - 8), bubble, int(maxf(11, size * 0.75)), chain != "")])
	# 魔物
	for k in plan.monsters.size():
		var mo: Dictionary = plan.monsters[k]
		if time < mo.bornAt or (mo.lurk and mo.fallAt == null and not PatrolCore.monsterOut(mo, time)):
			continue
		if mo.bornAt > 0 and time < mo.bornAt + 0.6:  # 巣から次の魔物が出てくる：むらさきの けむり
			var nest: Vector2 = _groom(mo.home)
			var pp: float = (time - mo.bornAt) / 0.6
			items.append([nest.x + nest.y + 0.01, false, func():
				var q := iso_point(nest.x, nest.y)
				for j in 7:
					var an := j / 7.0 * PI * 2
					board.draw_circle(q + Vector2(cos(an) * (6 + pp * 18) * z, -size * 0.6 + sin(an) * (3 + pp * 9) * z), (1 - pp) * 7 * z, Color(0.72, 0.5, 0.95, 0.8 * (1 - pp)))])
		if mo.fallAt != null and time >= mo.fallAt:
			if time < mo.fallAt + 0.8:  # やられた魔物は白い粒になって消える
				var r: Vector2 = _groom(PatrolCore.monsterAt(mo, mo.fallAt).a)
				var p: float = (time - mo.fallAt) / 0.8
				items.append([r.x + r.y, false, func():
					var q := iso_point(r.x, r.y)
					for j in 6:
						var an := j / 6.0 * PI * 2
						board.draw_circle(q + Vector2(cos(an) * p * 24 * z, -size + sin(an) * p * 12 * z), 3, Color(1, 1, 1, 1 - p))])
			continue
		var f = fighting.get(mo.id)
		var spot := PatrolCore.monsterAt(mo, time)
		var ga := _groom(spot.a)
		var gb := _groom(spot.b)
		var off: float = ((k % 3) - 1) * 0.2
		var off_y: float = ((int(k / 3) % 2) - 0.5) * 0.16
		var mp: Dictionary = FM.pose(f.visit, "foe", time) if f != null else {}
		var g := ga.lerp(gb, spot.p) + Vector2(off, off_y)
		if f != null:
			g = g.lerp(gcell(int(f.visit.cell)), FM.near(f.visit, time))
		var flip: bool = f != null or (spot.p > 0 and spot.a != spot.b and (iso_point(gb.x, gb.y) - iso_point(ga.x, ga.y)).x < 0)
		var mdir := "left" if f != null else (PS.facing((iso_point(gb.x, gb.y) - iso_point(ga.x, ga.y)).x, (iso_point(gb.x, gb.y) - iso_point(ga.x, ga.y)).y) if spot.p > 0 and spot.a != spot.b else "down")
		var art := _monster_art(mo.key)
		var sw := _swipe(g, walkers, k) if f == null else {}
		var side := 1.0
		if not sw.is_empty():
			side = 1.0 if (iso_point(sw.to.x, sw.to.y) - iso_point(g.x, g.y)).x >= 0 else -1.0
			mdir = "right" if side > 0 else "left"
			flip = side < 0
			g = g.lerp(sw.to, sw.lunge * 0.3)
		var hp := PatrolCore.unitHp(plan, mo.id, time)
		items.append([g.x + g.y, false, func():
			var q := iso_point(g.x, g.y)
			var pos := q + Vector2((mp.dx * span + FM.shake(mp, time, z)) if f != null else 0.0, sin(time * 4 + k) * size * 0.08)
			step_phase = k * 0.9
			_sprite(art, pos, size * 3.6, flip, 1.0, mdir, FM.modulate(mp) if f != null else Color(1, 1, 1), int(mp.get("frame", 0)) if f != null else int(sw.get("frame", 0)))
			if not sw.is_empty():
				FM.draw_attack(board, pos, size * 3.6, side, sw, FM.FOE_STYLE.get(art.trim_prefix("unit_"), ""))
			_hp_bar(pos.x, pos.y - size * 2.9, size * 2, hp, maxf(3, size * 0.3))
			if f != null:
				FM.draw_attack(board, pos, size * 3.6, -1, mp, FM.FOE_STYLE.get(art.trim_prefix("unit_"), ""))
				FM.draw_impact(board, pos + Vector2(0, -size * 1.4), size * 3.6, mp)])
	# ボス
	if plan.boss != null and int(plan.boss.room) >= 0:
		var g := _groom(plan.boss.room)
		var f = fighting.get("boss")
		var bp: Dictionary = FM.pose(f.visit, "foe", time) if f != null else {}
		units.append(g)
		var hp := PatrolCore.unitHp(plan, "boss", time)
		items.append([g.x + g.y + 0.01, false, func():
			var q := iso_point(g.x, g.y)
			var pos := q + Vector2((bp.dx * span + FM.shake(bp, time, z)) if f != null else 0.0, sin(time * 2) * 2)
			_sprite(_boss_art(), pos, size * 3.6 * BOSS_SIZE, f != null, 1.0, "left" if f != null else "", FM.modulate(bp) if f != null else Color(1, 1, 1), int(bp.get("frame", 0)))
			if f != null:
				FM.draw_slash(board, pos, size * 4.8, -1, bp)
				FM.draw_impact(board, pos + Vector2(0, -size * 2), size * 4.8, bp)
			_hp_bar(pos.x, pos.y - size * 4.2, size * 2.8, hp, maxf(3, size * 0.32))
			var label := "ボス Lv%s" % Core.js_str(plan.boss.level)
			var fs := int(maxf(12, size * 0.8))
			_word(pos + Vector2(-60, size * 1.3 + fs), label, fs, Color("#fff3d8"), 4, HORIZONTAL_ALIGNMENT_CENTER, 120)
			pass])
	# 落とし物（床に残る）
	if not ghost:
		for w in drops:
			if time >= w.t and time < gather_at:
				var g := gcell(int(w.cell))
				items.append([g.x + g.y - 0.3, false, func(): _draw_drop(w, iso_point(g.x, g.y), size * 3.6)])
	# 宝箱（立てて置く）とミミック
	var opened := _taken_chests()
	for room in plan.map.get("treasures", []):
		var g := _groom(room)
		var open := opened.has(int(plan.map.rooms[room].cell))
		var mimic = fighting.get("mimic")
		var is_mimic: bool = mimic != null and mimic.visit.room == room
		items.append([g.x + g.y - 0.4, false, func():
			var q := iso_point(g.x - 0.12, g.y - 0.12)
			var w := ISO_TW * z * 0.62
			if is_mimic:
				var sh := sin(time * 35) * 2
				board.draw_rect(Rect2(q.x - w / 2 + sh, q.y - w * 0.6, w, w * 0.6), Color("#b5652e"))
				board.draw_circle(Vector2(q.x - w * 0.18 + sh, q.y - w * 0.45), w * 0.07, Color("#e33"))
				board.draw_circle(Vector2(q.x + w * 0.18 + sh, q.y - w * 0.45), w * 0.07, Color("#e33"))
				_spark(Vector2(q.x, q.y - w * 0.7))
				return
			if stage:  # ためしのほら穴の宝は、箱ではなく、7人が落としていった荷物の山
				for k in LUGGAGE.size():
					var pic: Texture2D = tex.get("drop_" + LUGGAGE[k][0])
					if pic != null:
						board.draw_texture_rect(pic, Rect2(q + LUGGAGE[k][1] * w - Vector2(w, w) * 0.29, Vector2(w, w) * 0.58), false)
				return
			_prop({"x": g.x - 0.5, "y": g.y - 0.5, "kind": "treasure"}, "iso_chest_open" if open else "iso_chest", 0.12, unit)])
	# 入口の光の扉（外がわの辺に立つ）。扉の向こうの壁は _open_gate で はずしてある
	var ent: int = (input.rooms as Array).find("entrance")
	var out := Light.outward(ent, int(input.roomCols), int(input.roomRows), Core.GRID_W)
	if out != Vector2.ZERO:
		var front := out.x + out.y > 0
		items.append([ent % Core.GRID_W + ent / Core.GRID_W + (1.6 if front else 0.2), true, func(): Light.draw_gate(board, iso_point, ent, out, Core.GRID_W, _gate_tall(), time)])
	# 置き物と、壁の上のかざり
	for r in plan.map.rooms:
		var q := iso_point(r.x + 0.5, r.y + 0.5)
		if _offscreen(q, m * 1.5):
			continue
		if PROPS.has(r.kind):
			var pr: Array = PROPS[r.kind]
			var pic: String = pr[0]
			if r.kind == "door" and ground.floors.has(Vector2i(r.x, r.y - 1)) and ground.floors.has(Vector2i(r.x, r.y + 1)):
				pic = "iso_door_y"
			var room: Dictionary = r
			items.append([r.x + r.y + 1 + pr[2], false, func():
				_prop(room, pic, float(pr[1]), unit)
				if room.kind == "stall" and str(input.get("clerkRace", "")) != "":  # 店番は、売店の右の手前に立つ（うしろだと屋根でかくれる）
					_sprite(_staff_art("clerkRace"), iso_point(room.x + 0.95, room.y + 0.35) + Vector2(0, sin(time * 2 + 1) * 1.5), size * 3.6, false, 1.0)])
		elif STANDS.has(r.kind):
			var pic: String = STANDS[r.kind]
			var room: Dictionary = r
			items.append([r.x + r.y + 0.6, false, func():
				if pic.begins_with("iso_"):
					_prop(room, pic, 0.1, unit)
				else:
					var at := iso_point(room.x + 0.3, room.y + 0.3)
					var w := ISO_TW * z * 0.62
					var t: Texture2D = tex.get(pic)
					if t != null:
						board.draw_texture_rect(t, Rect2(at.x - w / 2, at.y - w * 0.8, w, w), false, ground.tint(room.x + 0.5, room.y + 0.5))])
	for d in ground.deco:
		var c: Vector2i = d[0]
		var q := iso_point(c.x + 0.5, c.y + 0.5) - Vector2(0, Ground.TALL * z)
		if _offscreen(q, m):
			continue
		var pic: String = d[1]
		items.append([-1000.0 + c.x + c.y, true, func():  # いちばん奥（人物より先に描く）
			var t: Texture2D = tex.get(pic)
			if t != null:
				board.draw_texture_rect(t, Rect2(q.x - 32 * unit, q.y - (t.get_height() - 16) * unit, 64 * unit, t.get_height() * unit), false, ground._vtop(c.x, c.y) * 1.5)])
	items.sort_custom(func(a, b): return a[0] < b[0] or (a[0] == b[0] and a[1] and not b[1]))
	for it in items:
		it[2].call()
	# 文字（落とし物・入口・持ち場の魔物の数）はいちばん上に
	if not ghost:
		for w in drops:
			var g := gcell(int(w.cell))
			_drop_label(w, iso_point(g.x, g.y), size * 3.6)
		if not star.is_empty() and time >= star.t and time < star.t + OOPS:
			var v: Dictionary = states[int(star.who)]
			if not v.is_empty():
				_say(iso_point(v.pos.x, v.pos.y) + Vector2(0, -size * 4.6), "あっ、しまった！", int(maxf(14, size)), false)
	var named := false
	for r in plan.map.rooms:
		if r.kind != "entrance" and not (ghost and r.kind == "boss"):
			continue
		if r.kind == "entrance":  # 広い入口（2マス）でも、名前は1つ
			if named:
				continue
			named = true
		var label := "入口" if r.kind == "entrance" else "ボスの場所"
		var q := iso_point(r.x + 0.5, r.y + 0.5)
		if r.kind == "entrance" and out != Vector2.ZERO:  # 光の扉の上に
			q = iso_point(r.x + 0.5 + out.x * 0.5, r.y + 0.5 + out.y * 0.5) - Vector2(0, _gate_tall() * 1.2 + size * 0.7)
		var fs := int(maxf(12, size * 0.8))
		_word(q + Vector2(-60, size * 0.5), label, fs, Color("#fff3d8"), 5, HORIZONTAL_ALIGNMENT_CENTER, 120)
	_draw_vita(func(w): return _vita_from(w, func(c): return gcell(c), func(g): return iso_point(g.x, g.y)), size * 3.6)
	_draw_gather(func(w):
		var g := gcell(int(w.cell))
		return iso_point(g.x, g.y), size * 3.6)
	if shifts.size() > 1:  # 階の名前は、それぞれの階のいちばん奥の上に
		for f in shifts.size():
			var top := Vector2(0, 1e9)
			for r in plan.map.rooms:
				if int(r.cell) / Core.GRID_CELLS == f and iso_point(r.x, r.y).y < top.y:
					top = iso_point(r.x, r.y)
			var fs := int(clampf(ISO_TW * z * 0.42, 13, 22))
			var at := top + Vector2(-80, -Ground.TALL * z - fs * 0.6)
			_word(at, Core.floorName({"kind": _kind()}, f), fs, Color("#f3dca0"), 6, HORIZONTAL_ALIGNMENT_CENTER, 160)
	for post in ([] if ghost else plan.get("posts", [])):
		var g := _groom(post.room)
		var q := iso_point(g.x, g.y)
		var label := "×%s" % Core.js_str(post.count)
		var fs := int(clampf(size * 1.1, 10, 14))
		var tw := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x + fs * 0.6
		var th := fs * 1.25
		var c := Vector2(q.x + ISO_TW * z * 0.22, q.y + ISO_TH * z * 0.5)
		var box := StyleBoxFlat.new()
		box.bg_color = Color(26 / 255.0, 16 / 255.0, 34 / 255.0, 0.88)
		box.border_color = Color("#c9a85a")
		box.set_border_width_all(1)
		box.set_corner_radius_all(int(th / 2))
		_over(func():
			pen.draw_style_box(box, Rect2(c.x - tw / 2, c.y - th / 2, tw, th))
			pen.draw_string(font, Vector2(c.x - tw / 2, c.y + fs * 0.36), label, HORIZONTAL_ALIGNMENT_CENTER, tw, fs, Color("#fff3d8")))

# 光の扉の高さ（人が通れる大きさ）
func _gate_tall() -> float:
	return ISO_TW * cam.zoom * 0.95

# 置き物を1つ立てる（いちばん下の菱形のまん中が、マスのまん中から back だけ奥）。たいまつは火も
func _prop(r: Dictionary, pic: String, back: float, unit: float) -> void:
	var t: Texture2D = tex.get(pic)
	if t == null:
		return
	var q := iso_point(r.x + 0.5 - back, r.y + 0.5 - back)
	if r.kind in ["scare", "bell"] and _gim_on(r, "boo" if r.kind == "scare" else "bell", 0.9, 1):  # おどろかす像はとび上がり、かねはゆれる
		q += Vector2(sin(time * 34) * 3, -absf(sin(time * 9)) * 7 if r.kind == "scare" else 0.0) * unit
	if fancy and not r.kind in FLAT_PROPS:  # 置き物の影（火は自分が光るので、影なし）
		var s: Vector3 = ground.shadow_at((q - Vector2(cam.x, cam.y)) / cam.zoom) if not r.kind in ["torch", "fadelight"] else Vector3.ZERO
		if s.z > 0.05:
			board.draw_set_transform_matrix(Transform2D(Vector2(1, 0), -Vector2(s.x, s.y) * 0.8, q))
			board.draw_texture_rect(t, Rect2(-32 * unit, -(t.get_height() - 14) * unit, 64 * unit, t.get_height() * unit), false, Color(0, 0, 0, 0.45 * s.z))
			board.draw_set_transform_matrix(Transform2D.IDENTITY)
	board.draw_texture_rect(t, Rect2(q.x - 32 * unit, q.y - (t.get_height() - 16) * unit, 64 * unit, t.get_height() * unit), false, ground.tint(r.x + 0.5, r.y + 0.5))
	if r.kind == "torch" or (r.kind == "fadelight" and not _gim_on(r, "fade", FADE_DARK, 5)):
		var f := int(time * 9 + r.x * 1.7 + r.y) % 4
		var fire: Texture2D = tex.get("iso_flame")
		if fire != null:
			board.draw_texture_rect_region(fire, Rect2(q.x - 12 * unit, q.y - 64 * unit, 24 * unit, 32 * unit), Rect2(f * 24, 0, 24, 32), Color(1, 1, 1) if r.kind == "torch" else Color(0.35, 0.75, 1.9))

# かんたんなしかけが動いた時刻と場所（open のとき1回だけ集める）
const FADE_DARK := 5.0  # あかりが消えている秒数
var gims: Array = []  # [できごと, x, y, 時刻]
static func gim_spots(p: Dictionary) -> Array:
	var out: Array = []
	for a in p.adventurers:
		for v in a.visits:
			for e in [v.event] + v.get("notes", []):
				if e in ["boo", "bell", "fade"]:
					out.append([e, int(v.cell) % Core.GRID_W, int(v.cell) / Core.GRID_W, float(v.arrive)])
	return out

func _gim_on(r: Dictionary, what: String, secs: float, near: int) -> bool:
	for g in gims:
		if g[0] == what and time >= g[3] and time <= g[3] + secs and absi(g[1] - r.x) + absi(g[2] - r.y) <= near:
			return true
	return false

# 足し算の光：たいまつの火のまわり（ゆらぐ）・泉・巣・入口。床の上、人物の下
func _draw_glow() -> void:
	if mode != "iso":
		return
	var z: float = cam.zoom
	for r in plan.map.rooms:
		if r.kind == "fadelight" and _gim_on(r, "fade", FADE_DARK, 5):
			continue
		var look: Array = {"fadelight": [Color(0.25, 0.5, 1.0), 0.30, 2.4, 30.0], "torch": [Color(1.0, 0.52, 0.16), 0.34, 2.6, 30.0], "spring": [Color(0.25, 0.75, 1.0), 0.20, 1.5, 6.0], "paidspring": [Color(0.25, 0.75, 1.0), 0.20, 1.5, 6.0],
			"lair": [Color(0.55, 0.2, 1.0), 0.20, 1.3, 2.0], "entrance": [Color(1.0, 0.86, 0.5), 0.26, 3.0, 16.0], "boss": [Color(1.0, 0.2, 0.45), 0.13, 2.4, 10.0]}.get(r.kind, [])
		if look.is_empty():
			continue
		var q := iso_point(r.x + 0.5, r.y + 0.5) - Vector2(0, look[3] * z)
		var w: float = look[2] * ISO_TW * z
		if _offscreen(q, w):
			continue
		var beat := 0.88 + 0.12 * sin(time * (9.0 if r.kind == "torch" else 1.6) + r.x * 2.1 + r.y)
		glow.draw_texture_rect(glow_tex, Rect2(q.x - w / 2, q.y - w * 0.36, w, w * 0.72), false, Color(look[0], look[1] * beat))
		if r.kind == "torch":  # 火の粉
			for k in 3:
				var ph := fmod(time * 0.55 + k * 0.33 + r.x * 0.17, 1.0)
				var at := iso_point(r.x + 0.2, r.y + 0.2) - Vector2(sin(ph * 7 + k * 2) * 5, 40 + ph * 34) * z
				glow.draw_rect(Rect2(at, Vector2.ONE * maxf(1.5, 1.6 * z)), Color(1.0, 0.6, 0.2, 0.9 * (1 - ph)))
		elif r.kind == "entrance":  # 光にうかぶ ほこり
			for k in DUST:
				var ph := fmod(time * 0.06 + k * 0.618, 1.0)
				var side := fmod(k * 0.37, 1.0) * 1.6 - 0.8
				var at := q + Vector2(side * 26 + sin(time * 0.5 + k) * 6, 24 - ph * 50) * z
				glow.draw_rect(Rect2(at, Vector2.ONE * maxf(1.0, 1.2 * z)), Color(1.0, 0.92, 0.7, 0.55 * sin(ph * PI)))

# 冒険者のLv：体力の線の左（ユーザー指示 2026-12-29）。to＝字の右はしの まん中
func _lv_tag(to: Vector2, a: Dictionary, high: float) -> void:
	if _later(_lv_tag.bind(to, a, high)):
		return
	if stage:
		return
	var font := UI.theme().default_font
	var fs := int(clampf(high, 12, 20))
	var text := "Lv%s" % Core.js_str(a.level)
	var at := to + Vector2(-font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x - 3, fs * 0.36)
	pen.draw_string_outline(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 4, Color("#140c1c"))
	pen.draw_string(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color("#f4ecd8"))

func _hp_bar(cx: float, top: float, w: float, rate: float, h: float, sick := false) -> void:
	if _later(_hp_bar.bind(cx, top, w, rate, h, sick)):
		return
	pen.draw_rect(Rect2(cx - w / 2, top, w, h), Color(0, 0, 0, 0.7))
	pen.draw_rect(Rect2(cx - w / 2, top, w * clampf(rate, 0, 1), h), Color("#b45fe0") if sick else Color("#5fd16b") if rate > 0.3 else Color("#e0a040"))

func _spark(p: Vector2) -> void:
	for j in 5:
		var an := time * 9 + j * 1.26
		board.draw_line(p, p + Vector2(cos(an), sin(an)) * 8, Color(1, 0.9, 0.5, 0.85), 2)
