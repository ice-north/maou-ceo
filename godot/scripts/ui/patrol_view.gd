extends Control
# 巡回観察（patrol-view.js の真上から見る形の書き写し）。patrol_core.gd の plan で、記録された足取りと魔物の道すじを再生する。
# 冒険者・魔物・ボスの頭の上に緑の体力のバー、できごとの吹き出し。速さ×1・×2、一時停止、はじめから。
# 「斜めで見る」（patrolMode＝"iso"）は表示だけ等角投影にする（patrol_iso.gd）。セーブには書かない。ふだんは真上。

signal closed

const UI = preload("res://scripts/ui/ui.gd")
const Core = preload("res://scripts/core/company_core.gd")
const PatrolCore = preload("res://scripts/patrol_core.gd")
const Iso = preload("res://scripts/ui/patrol_iso.gd")
const Sound = preload("res://scripts/ui/sound.gd")

var input := {}
var title := ""
var plan := {}
var time := 0.0
var speed := 1.0
var paused := false
var board: Control
var status: Label
var tex := {}
var cell := 24.0
var origin := Vector2.ZERO
var bbox := Rect2i()
var patrolMode := "flat"  # "flat"＝真上・"iso"＝斜め。開く前に外からえらべる
var isoCam := {"zoom": 1.0, "x": 0.0, "y": 0.0}
var isoFollowOn := false  # 冒険者を追う（JS の s.follow）
var isoWallList: Array = []
var isoWallSet := {}
var isoButtons: Array = []  # 斜めのときだけ出すボタン
var viewButton: Button
var followButton: Button
var _isoGrid := false  # true のあいだ、center は方眼の座標を返す
var _drag := false
var _touches := {}
var _pinch := 0.0

const BOSS_ART := {"slime": "unit_boss_slime", "goblin": "unit_boss_goblin", "oni": "unit_boss_oni", "shiryo": "unit_boss_undead", "dragon": "unit_boss_dragon"}
const MONSTER_ART := {"slime": "unit_slime", "bat": "unit_bat", "snake": "unit_snake", "zombie": "unit_zombie", "skeleton": "unit_skeleton"}

func _ready() -> void:
	plan = PatrolCore.plan(input)
	var bg := ColorRect.new()
	bg.color = Color(0, 0, 0, 0.7)
	bg.size = size
	add_child(bg)
	var p := UI.panel(self, Rect2(40, 16, 1200, 688))
	UI.label(p, title, Vector2(18, 12), 20, UI.GOLD)
	UI.button(p, "とじる", Rect2(1090, 10, 96, 36), func(): closed.emit(), 16)
	var tools := [["はじめから", func(): time = 0.0], ["一時停止", func(): paused = not paused], ["×1", func(): speed = 1.0], ["×2", func(): speed = 2.0], ["×4", func(): speed = 4.0]]
	for i in tools.size():
		UI.button(p, tools[i][0], Rect2(560 + i * 104, 10, 98, 36), tools[i][1], 15)
	board = Control.new()
	board.position = Vector2(16, 56)
	board.size = Vector2(1168, 580)
	board.clip_contents = true
	board.draw.connect(_draw_board)
	p.add_child(board)
	status = UI.label(p, "", Vector2(18, 644), 15, UI.MUTED, 1160)
	for k in UI.PART_ART:
		tex[UI.PART_ART[k]] = UI.tex(UI.PART_ART[k])
	for n in ["room_chest_open", "room_floor_" + _kind(), "room_wall_" + _kind(), "unit_slime"]:
		tex[n] = UI.tex(n)
	for dict in [UI.ADV_ART, BOSS_ART, MONSTER_ART]:
		for k in dict:
			tex[dict[k]] = UI.tex(dict[k])
	_fit()
	# 斜めの表示：切りかえと、カメラのボタン（斜めのときだけ出す）
	isoWallList = Iso.isoWalls(plan.map)
	for w in isoWallList:
		isoWallSet[Vector2i(w.x, w.y)] = true
	viewButton = UI.button(p, "斜めで見る", Rect2(1052, 64, 124, 34), isoToggleView, 15)
	var cams := [["＋", func(): isoZoomBy(1.25)], ["−", func(): isoZoomBy(0.8)], ["全体", isoShowAll], ["追う", isoToggleFollow]]
	for i in cams.size():
		var b := UI.button(p, cams[i][0], Rect2([1052, 1116, 1052, 1104][i], 104 + int(i / 2) * 40, [60, 60, 48, 72][i], 34), cams[i][1], 14)
		isoButtons.append(b)
	followButton = isoButtons[3]
	board.gui_input.connect(isoBoardInput)
	isoApplyFit(false)
	isoSyncButtons()

func isoApplyFit(whole: bool) -> void:
	var f := Iso.isoFit(plan.map, board.size, whole)
	isoCam = f.cam
	isoFollowOn = f.follow

func isoToggleView() -> void:
	patrolMode = "flat" if patrolMode == "iso" else "iso"
	if patrolMode == "iso":
		isoApplyFit(false)
	isoSyncButtons()

func isoZoomBy(factor: float) -> void:
	Iso.isoZoom(isoCam, factor, board.size / 2)

func isoShowAll() -> void:
	isoApplyFit(true)
	isoSyncButtons()

func isoToggleFollow() -> void:
	isoFollowOn = not isoFollowOn
	isoSyncButtons()

func isoSyncButtons() -> void:
	var iso := patrolMode == "iso"
	viewButton.text = "真上で見る" if iso else "斜めで見る"
	for b in isoButtons:
		b.visible = iso
	followButton.text = "追う中" if isoFollowOn else "追う"

# ドラッグ・ホイール・ピンチ（指もふくむ）でカメラを動かす
func isoBoardInput(event: InputEvent) -> void:
	if patrolMode != "iso":
		return
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			Iso.isoZoom(isoCam, 1.15, mb.position)
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			Iso.isoZoom(isoCam, 1 / 1.15, mb.position)
		elif mb.button_index == MOUSE_BUTTON_LEFT:
			_drag = mb.pressed
			if mb.pressed:
				isoFollowOn = false
				isoSyncButtons()
	elif event is InputEventMouseMotion and _drag and _touches.size() < 2:
		isoCam.x += (event as InputEventMouseMotion).relative.x
		isoCam.y += (event as InputEventMouseMotion).relative.y
	elif event is InputEventScreenTouch:
		var st := event as InputEventScreenTouch
		if st.pressed:
			_touches[st.index] = st.position
		else:
			_touches.erase(st.index)
		_pinch = 0.0
		if _touches.size() == 2:
			var ps: Array = _touches.values()
			_pinch = (ps[0] as Vector2).distance_to(ps[1])
	elif event is InputEventScreenDrag:
		var sd := event as InputEventScreenDrag
		_touches[sd.index] = sd.position
		if _touches.size() == 2:
			var ps: Array = _touches.values()
			var dist: float = (ps[0] as Vector2).distance_to(ps[1])
			if _pinch > 0:
				Iso.isoZoom(isoCam, dist / _pinch, ((ps[0] as Vector2) + ps[1]) / 2)
			_pinch = dist
	elif event is InputEventMagnifyGesture:
		Iso.isoZoom(isoCam, (event as InputEventMagnifyGesture).factor, (event as InputEventMagnifyGesture).position)

# 冒険者の、いまの場所を方眼の座標で（斜めの表示用。_visit_at と同じ決まり）。opponent・cell・carrying も返す
func isoVisit(a: Dictionary, t: float) -> Dictionary:
	_isoGrid = true
	var v := _visit_at(a, t)
	_isoGrid = false
	if v.is_empty():
		return v
	var cur = null
	var carrying := false
	for q in a.visits:
		if q.arrive <= t:
			cur = q
			if Core.truthy(a.loot) and q.leave <= t and str(q.event).begins_with("loot"):
				carrying = true
	v.opponent = cur.get("opponent") if cur != null and v.staying else null
	v.cell = int(cur.cell) if cur != null else -1
	v.carrying = carrying
	if v.dead:
		v.dead = t > a.end
	return v

# いま歩いている冒険者の場所（方眼の座標）。「追う」で使う
func isoAdventurerPoints() -> Array:
	var pts: Array = []
	for a in plan.adventurers:
		var v := isoVisit(a, time)
		if not v.is_empty() and not v.dead:
			pts.append(v.pos)
	return pts

func _kind() -> String:
	return str(input.get("kind", "cave"))

# 掘った範囲だけを拡大して描く
func _fit() -> void:
	var rooms: Array = input.rooms
	var lo := Vector2i(999, 999)
	var hi := Vector2i(-1, -1)
	for y in int(input.roomRows):
		for x in int(input.roomCols):
			if rooms[y * Core.GRID_W + x] != "":
				lo = Vector2i(mini(lo.x, x), mini(lo.y, y))
				hi = Vector2i(maxi(hi.x, x), maxi(hi.y, y))
	if hi.x < 0:
		lo = Vector2i.ZERO
		hi = Vector2i(int(input.roomCols) - 1, int(input.roomRows) - 1)
	lo -= Vector2i.ONE
	hi += Vector2i.ONE
	bbox = Rect2i(lo, hi - lo + Vector2i.ONE)
	cell = minf(minf(board.size.x / bbox.size.x, board.size.y / bbox.size.y), 56.0)
	origin = (board.size - Vector2(bbox.size) * cell) / 2.0 - Vector2(lo) * cell

func center(c: int) -> Vector2:
	if _isoGrid:
		return Vector2((c % Core.GRID_W) + 0.5, (c / Core.GRID_W) + 0.5)
	return origin + Vector2((c % Core.GRID_W) + 0.5, (c / Core.GRID_W) + 0.5) * cell

func _room_center(room_id) -> Vector2:
	return center(int(plan.map.rooms[int(room_id)].cell))

func _process(delta: float) -> void:
	if not paused:
		time += delta * speed
		if time > plan.duration:
			time = plan.duration
	if patrolMode == "iso" and isoFollowOn:
		Iso.isoFollow(isoCam, board.size, isoAdventurerPoints(), delta)
	Sound.patrolTick(self, plan, time, paused)
	board.queue_redraw()
	var c: Dictionary = plan.counts
	status.text = "%.0f / %.0f 秒　冒険者 %d人（倒れた %d・帰った %d・宝を持ち帰った %d）　魔物 %d匹（たおれた %d）" % [time, plan.duration, c.adventurers, c.defeated, c.escaped, c.looters, c.monsters, c.monstersFallen]

func _unhandled_key_input(event: InputEvent) -> void:
	var k := event as InputEventKey
	if k != null and k.pressed and k.keycode == KEY_ESCAPE:
		closed.emit()

func _draw_board() -> void:
	if patrolMode == "iso":
		Iso.drawPatrolIso(self)
		return
	var rooms: Array = input.rooms
	var lit = input.get("lit")
	var floor_t: Texture2D = tex.get("room_floor_" + _kind())
	var wall_t: Texture2D = tex.get("room_wall_" + _kind())
	var taken := _taken_chests()
	for y in range(bbox.position.y, bbox.end.y):
		for x in range(bbox.position.x, bbox.end.x):
			if x < 0 or y < 0 or x >= int(input.roomCols) or y >= int(input.roomRows):
				continue
			var i := y * Core.GRID_W + x
			var r := Rect2(origin + Vector2(x, y) * cell, Vector2(cell, cell))
			var v: String = rooms[i]
			if v == "" or v == "tunnel":
				var below: bool = y + 1 < int(input.roomRows) and rooms[i + Core.GRID_W] != ""
				if below and wall_t != null:
					board.draw_texture_rect_region(wall_t, r, Rect2((x % 2) * 64, 64, 64, 64))
				else:
					board.draw_rect(r, Color("#140d1c"))
				if v == "tunnel" and tex.get("room_tunnel"):
					board.draw_texture_rect(tex.room_tunnel, r, false, Color(1, 1, 1, 0.5))
				continue
			if floor_t != null:
				board.draw_texture_rect_region(floor_t, r, Rect2((x % 2) * 64, (y % 2) * 64, 64, 64))
			var art = UI.PART_ART.get(v)
			if v == "treasure" and taken.has(i):
				art = "room_chest_open"
			if art != null and v != "boss" and tex.get(art) != null:
				board.draw_texture_rect(tex[art], r.grow(-1), false)
			if lit is Array and not lit[i]:
				board.draw_rect(r, Color(0.02, 0.0, 0.06, 0.45))
	var font := UI.theme().default_font
	var s := cell / 32.0
	# 魔物
	for m in plan.monsters:
		if m.fallAt != null and time > m.fallAt + 0.6:
			continue
		var at := PatrolCore.monsterAt(m, time)
		var pos := _room_center(at.a).lerp(_room_center(at.b), at.p)
		var art: String = MONSTER_ART.get(str(m.key).split(":")[0], "unit_slime")
		var bob := sin(time * 4 + float(m.id.hash() % 7)) * 2 * s
		var a := 1.0 if m.fallAt == null or time < m.fallAt else 0.4
		_sprite(art, pos + Vector2(0, bob), 26 * s, false, a)
		_hp(pos, PatrolCore.unitHp(plan, m.id, time), s)
	# ボス
	if plan.boss != null and int(plan.boss.room) >= 0:
		var pos := _room_center(plan.boss.room)
		_sprite(BOSS_ART.get(str(input.get("bossRace", "slime")), "unit_boss_slime"), pos, 36 * s, false, 1.0)
		_hp(pos + Vector2(0, -6 * s), PatrolCore.unitHp(plan, "boss", time), s)
	# 冒険者
	for a in plan.adventurers:
		var v := _visit_at(a, time)
		if v.is_empty():
			continue
		var pos: Vector2 = v.pos
		var gone: bool = v.dead
		_sprite(UI.ADV_ART.get(a.type, "unit_adv_explorer"), pos, 28 * s, v.flip, 0.35 if gone else 1.0)
		_hp(pos, v.hp, s)
		var bubble: String = UI.BUBBLES.get(str(v.event).split(":")[0], "")
		if str(v.event).begins_with("loot"):
			bubble = "宝だ！"
		if bubble != "" and v.staying:
			board.draw_string(font, pos + Vector2(-60, -24 * s - 6), bubble, HORIZONTAL_ALIGNMENT_CENTER, 120, int(maxf(11, 13 * s)), Color("#fff4cf"))

func _taken_chests() -> Dictionary:
	var out := {}
	for a in plan.adventurers:
		if not Core.truthy(a.loot):
			continue
		for v in a.visits:
			if v.arrive <= time and str(v.event).begins_with("loot"):
				out[int(v.cell)] = true
	return out

# 冒険者の、いまの場所（visits の arrive と leave のあいだは止まり、次のマスへ MOVE 秒で歩く）
func _visit_at(a: Dictionary, t: float) -> Dictionary:
	var vs: Array = a.visits
	if vs.is_empty() or t < vs[0].arrive:
		return {}
	var end_t: float = a.end + (2.0 if a.fate == "defeated" else 0.0)
	if t > end_t:
		return {}
	for i in vs.size():
		var v: Dictionary = vs[i]
		if t <= v.leave:
			if t >= v.arrive:
				var hp: float = v.hpBefore + (v.hpAfter - v.hpBefore) * clampf((t - v.arrive) / maxf(0.01, v.leave - v.arrive), 0, 1)
				return {"pos": center(int(v.cell)), "hp": hp, "event": v.event, "flip": false, "staying": true, "dead": a.deathVisit == i and t >= v.leave}
			var prev: Dictionary = vs[i - 1]
			var q: float = clampf((t - prev.leave) / maxf(0.01, v.arrive - prev.leave), 0, 1)
			var from := center(int(prev.cell))
			var to := center(int(v.cell))
			return {"pos": from.lerp(to, q), "hp": prev.hpAfter, "event": "", "flip": to.x < from.x, "staying": false, "dead": false}
	var last: Dictionary = vs[vs.size() - 1]
	return {"pos": center(int(last.cell)), "hp": last.hpAfter, "event": last.event, "flip": false, "staying": true, "dead": a.fate == "defeated"}

func _sprite(name: String, pos: Vector2, w: float, flip: bool, alpha: float) -> void:
	var t: Texture2D = tex.get(name)
	var rect := Rect2(pos + Vector2(-w / 2, -w * 0.8), Vector2(w, w))
	if t == null:
		board.draw_circle(pos, w * 0.3, Color(0.8, 0.7, 0.9, alpha))
		return
	if flip:
		board.draw_set_transform(Vector2(pos.x * 2, 0), 0, Vector2(-1, 1))
	board.draw_texture_rect(t, rect, false, Color(1, 1, 1, alpha))
	board.draw_set_transform(Vector2.ZERO)

func _hp(pos: Vector2, rate: float, s: float) -> void:
	var w := 24 * s
	var top := pos + Vector2(-w / 2, -30 * s)
	board.draw_rect(Rect2(top, Vector2(w, 4)), Color(0, 0, 0, 0.7))
	board.draw_rect(Rect2(top, Vector2(w * clampf(rate, 0, 1), 4)), Color("#5fd16b") if rate > 0.3 else Color("#e0a040"))
