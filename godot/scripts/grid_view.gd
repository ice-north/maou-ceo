extends Control
# 方眼紙（中を作る画面のまん中）。マスを描き、ドラッグで塗り、「ためしに営業」の冒険者を歩かせる

signal painted  # 形が変わった（ドラッグを離したとき）
signal hovered(cell: int)
signal stroke_started  # ドラッグをはじめた（external のとき）
signal paint_cell(cell: int, erase: bool)  # external のとき：マスを塗る操作を外にまかせる

const GW := 50
var CELL := 32
var external := false  # true なら塗る判定は外（Core.placeRoom）にまかせる
var kind := "cave"
var rocks: Array = []
var cols := 20
var rows := 20
var rooms: Array = []
var comfort: Dictionary = {}
var tool := "path"
var painting := false
var erase := false
var changed := false
var hover := -1

# ためしに営業
var walkers: Array = []  # {steps, back, type, hpMax, outcome, start}
var trial_time := -1.0
const STEP_TIME := 0.32
var log_lines: Array = []

var tex := {}

func _ready() -> void:
	for name in ["room_floor_cave", "room_floor_ruin", "room_floor_tower", "room_wall_cave", "room_wall_ruin", "room_wall_tower", "room_rock_cave", "room_chest_open", "unit_adv_explorer", "unit_adv_treasure", "unit_adv_warrior", "unit_slime", "unit_boss_slime"]:
		tex[name] = load("res://art/%s.png" % name)
	for k in PART_ART:
		tex[PART_ART[k]] = load("res://art/%s.png" % PART_ART[k])
	custom_minimum_size = Vector2(cols * CELL, rows * CELL)
	mouse_filter = Control.MOUSE_FILTER_STOP

const PART_ART := {"entrance": "room_entrance", "treasure": "room_chest", "boss": "room_boss", "lair": "room_lair", "torch": "room_torch", "guard": "room_guard", "trap": "room_trap", "spring": "room_spring",
	"bench": "room_bench", "decor": "room_decor", "sign": "room_sign", "pit": "room_pit", "secret": "room_secret", "key": "room_key", "door": "room_door", "tunnel": "room_tunnel"}

func cell_at(p: Vector2) -> int:
	var x := int(p.x / CELL)
	var y := int(p.y / CELL)
	if p.x < 0 or p.y < 0 or x >= cols or y >= rows:
		return -1
	return y * GW + x

func _draw() -> void:
	var floor_tex: Texture2D = tex.get("room_floor_" + kind, tex.room_floor_cave)
	var wall_tex: Texture2D = tex.get("room_wall_" + kind, tex.room_wall_cave)
	for y in rows:
		for x in cols:
			var i := y * GW + x
			var r := Rect2(x * CELL, y * CELL, CELL, CELL)
			var v: String = rooms[i]
			if v == "":
				# 掘っていない岩。となりが掘ってあれば壁の正面
				var below_open: bool = y + 1 < rows and rooms[i + GW] != ""
				if rocks.has(i) or rocks.has(float(i)):
					draw_texture_rect(tex.room_rock_cave, r, false)
				elif below_open:
					draw_texture_rect_region(wall_tex, r, Rect2((x % 2) * 64, 64, 64, 64))
				else:
					draw_rect(r, Color("#140d1c"))
				continue
			# 床は2マスで絵1枚
			draw_texture_rect_region(floor_tex, r, Rect2((x % 2) * 64, (y % 2) * 64, 64, 64))
			if PART_ART.has(v):
				draw_texture_rect(tex[PART_ART[v]], r.grow(-1), false)
			if comfort.has("lit") and not comfort.lit[i]:
				draw_rect(r, Color(0.02, 0.0, 0.06, 0.45))
	# うすい方眼
	for x in cols + 1:
		draw_line(Vector2(x * CELL, 0), Vector2(x * CELL, rows * CELL), Color(1, 1, 1, 0.05))
	for y in rows + 1:
		draw_line(Vector2(0, y * CELL), Vector2(cols * CELL, y * CELL), Color(1, 1, 1, 0.05))
	if hover >= 0 and trial_time < 0:
		var hx := hover % GW
		var hy := hover / GW
		draw_rect(Rect2(hx * CELL, hy * CELL, CELL, CELL), Color("#f3dca0"), false, 2.0)
	if trial_time >= 0:
		_draw_trial()

func center(c: int) -> Vector2:
	return Vector2((c % GW) * CELL + CELL / 2.0, (c / GW) * CELL + CELL / 2.0)

# 冒険者は記録された1歩ずつを、STEP_TIME 秒ずつ歩く（帰り道もふくむ）
func _walker_state(w: Dictionary, t: float) -> Dictionary:
	var path: Array = w.path
	var k: float = (t - w.start) / STEP_TIME
	if k < 0 or k >= path.size():
		return {}
	var i := int(k)
	var a: Dictionary = path[i]
	var b: Dictionary = path[mini(i + 1, path.size() - 1)]
	var f: float = k - i
	return {"pos": center(a.cell).lerp(center(b.cell), clampf(f * 1.6, 0, 1)), "hp": a.hp, "event": a.event, "dir": center(b.cell) - center(a.cell)}

func _draw_trial() -> void:
	var font := get_theme_default_font()
	# 魔物（巣のまわり）とボス
	for i in rows * GW:
		if i % GW >= cols:
			continue
		if rooms[i] == "lair" or rooms[i] == "guard":
			var bob := sin(trial_time * 3 + i) * 2
			draw_texture_rect(tex.unit_slime, Rect2(center(i) + Vector2(-14, -18 + bob), Vector2(28, 28)), false)
		elif rooms[i] == "boss":
			draw_texture_rect(tex.unit_boss_slime, Rect2(center(i) + Vector2(-18, -26), Vector2(36, 36)), false)
	for w in walkers:
		var s := _walker_state(w, trial_time)
		if s.is_empty():
			continue
		var art: String = {"treasure": "unit_adv_treasure", "fighter": "unit_adv_warrior", "explorer": "unit_adv_explorer"}[w.type]
		var p: Vector2 = s.pos
		var flip: bool = s.dir.x < 0
		var rect := Rect2(p + Vector2(-15, -24), Vector2(30, 30))
		if flip:
			draw_set_transform(Vector2(p.x * 2, 0), 0, Vector2(-1, 1))
		draw_texture_rect(tex[art], rect, false)
		draw_set_transform(Vector2.ZERO)
		# 緑の体力のバー
		var hp_rate := clampf(float(s.hp) / w.hpMax, 0, 1)
		draw_rect(Rect2(p + Vector2(-12, -28), Vector2(24, 4)), Color(0, 0, 0, 0.7))
		draw_rect(Rect2(p + Vector2(-12, -28), Vector2(24 * hp_rate, 4)), Color("#5fd16b") if hp_rate > 0.3 else Color("#e0a040"))
		var bubble: String = {"win": "えいっ", "fall": "うわぁ…", "loot": "宝だ！", "trap": "いたっ", "deadEnd": "行き止まり…", "hide": "？", "empty": "からっぽ…", "heal": "ふぅ"}.get(String(s.event).split(":")[0], "")
		if bubble != "":
			draw_string(font, p + Vector2(-24, -34), bubble, HORIZONTAL_ALIGNMENT_CENTER, 48, 12, Color("#fff4cf"))

func _process(delta: float) -> void:
	if trial_time < 0:
		return
	trial_time += delta
	queue_redraw()
	var end := 0.0
	for w in walkers:
		end = maxf(end, w.start + w.path.size() * STEP_TIME)
	if trial_time > end + 0.6:
		stop_trial()

func start_trial(list: Array) -> void:
	walkers = []
	var n := 0
	for a in list:
		var path: Array = a.steps.duplicate()
		var last: Dictionary = path[path.size() - 1]
		for c in a.back:
			path.append({"cell": c, "event": "walk", "hp": last.hp})
		walkers.append({"path": path, "type": a.type, "hpMax": a.hpMax, "outcome": a.outcome, "start": n * 1.1})
		n += 1
	trial_time = 0.0
	set_process(true)

func stop_trial() -> void:
	trial_time = -1.0
	walkers = []
	queue_redraw()

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.pressed and trial_time >= 0:
			stop_trial()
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
