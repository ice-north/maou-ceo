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
const ROAM_RANGE := 6
const GUARD_RANGE := 3
const FLOW_COLORS := {"satisfied": Color("#38b071"), "pinch": Color("#e09a2e"), "stressed": Color("#b070f0"), "bored": Color("#a8b2c4"), "defeated": Color("#e8503c")}
const ISSUE_COLORS := {"defeated": Color("#e8503c"), "stressed": Color("#b070f0"), "bored": Color("#a8b2c4"), "deadEnd": Color("#e09a2e"), "trap": Color("#d0a050"), "bossDown": Color("#f0c75e"), "unseen": Color("#6aa8d8")}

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
	if overlays:
		_draw_overlays()
	if hover >= 0 and trial_time < 0:
		var hx := hover % GW
		var hy := hover / GW
		draw_rect(Rect2(hx * CELL, hy * CELL, CELL, CELL), Color("#f3dca0"), false, 2.0)
	if trial_time >= 0:
		_draw_trial()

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
	if lairs.size():
		var dist := _zone(lairs, ROAM_RANGE, func(n: int) -> bool: return rooms[n] != "")
		for i in rooms.size():
			if dist[i] > 0 and reach[i]:
				draw_rect(_cell_rect(i), Color(1, 0.51, 0.35, 0.10))
	if guards.size():
		var dist := _zone(guards, GUARD_RANGE, func(n: int) -> bool: return rooms[n] != "" and (reach[n] or rooms[n] == "tunnel"))
		for i in rooms.size():
			if dist[i] > 0 and reach[i]:
				draw_rect(_cell_rect(i), Color(0.43, 0.67, 1, 0.16))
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

func draw_dashed_line_rect(r: Rect2) -> void:
	var gold := Color("#f0c75e")
	var pts := [r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y), r.position]
	for k in 4:
		draw_dashed_line(pts[k], pts[k + 1], gold, 3.0, 4.0)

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
