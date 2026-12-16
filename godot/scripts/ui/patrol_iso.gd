extends RefCounted
# 巡回観察の「斜めで見る」（patrol-view.js の isoPoint・isoFit・isoWalls・drawPatrolIso などの書き写し）。
# データ・足取り・魔物の道すじは方眼のまま、表示だけ等角投影にする。描くのは patrol_view.gd の board。
# カメラ cam は {zoom, x, y}（JS と同じ）。画面の大きさ（JS の PATROL_W・PATROL_H）は view で渡す。

const PatrolCore = preload("res://scripts/patrol_core.gd")
const UI = preload("res://scripts/ui/ui.gd")

const ISO_TW := 48.0  # 菱形の幅（拡大1のとき）
const ISO_TH := 24.0  # 菱形の高さ
const ISO_WALL := 0.65  # 壁の高さ（菱形の高さに対する割合。低めにして奥を見やすく）
const ISO_MIN_TILE := 36.0
const ISO_NEAR_TILE := 64.0
# 壁の絵がないときの色と、上の面のふちの色（rim＝手前の明るいふち、line＝奥の暗いふち）
const WALL_FACE_ISO := {
	"cave": {"top": Color("#6e5638"), "rim": Color(0.87, 0.745, 0.55, 0.55), "line": Color(0.08, 0.047, 0.024, 0.7)},
	"ruin": {"top": Color("#6a6256"), "rim": Color(0.84, 0.81, 0.73, 0.5), "line": Color(0.07, 0.055, 0.04, 0.7)},
	"tower": {"top": Color("#5a5268"), "rim": Color(0.78, 0.745, 0.88, 0.5), "line": Color(0.047, 0.03, 0.07, 0.7)}}

# 方眼の座標 → 画面の座標
static func isoPoint(cam: Dictionary, gx: float, gy: float) -> Vector2:
	return Vector2(cam.x + (gx - gy) * ISO_TW / 2 * cam.zoom, cam.y + (gx + gy) * ISO_TH / 2 * cam.zoom)

# 画面の座標 → 方眼の座標（isoPoint の逆）
static func isoGrid(cam: Dictionary, p: Vector2) -> Vector2:
	var a: float = (p.x - cam.x) / (ISO_TW / 2 * cam.zoom)
	var b: float = (p.y - cam.y) / (ISO_TH / 2 * cam.zoom)
	return Vector2((a + b) / 2, (b - a) / 2)

# 壁のブロックを置くマス（掘っていないマスで、床と8方向でとなり合うもの）
static func isoWalls(map: Dictionary) -> Array:
	var dug := {}
	for r in map.rooms:
		if r.kind != "secret":
			dug[Vector2i(r.x, r.y)] = true
	var walls := {}
	for r in map.rooms:
		if r.kind == "secret":
			continue
		for dy in range(-1, 2):
			for dx in range(-1, 2):
				var k := Vector2i(r.x + dx, r.y + dy)
				if not dug.has(k) and not walls.has(k):
					walls[k] = {"x": k.x, "y": k.y}
	return walls.values()

static func isoBounds(map: Dictionary) -> Dictionary:
	var a := 1e9
	var b := -1e9
	var c := 1e9
	var d := -1e9
	for r in map.rooms + isoWalls(map):
		for o in [[0, 0], [1, 0], [0, 1], [1, 1]]:
			var sx: float = (r.x + o[0] - r.y - o[1]) * ISO_TW / 2
			var sy: float = (r.x + o[0] + r.y + o[1]) * ISO_TH / 2
			a = minf(a, sx)
			b = maxf(b, sx)
			c = minf(c, sy)
			d = maxf(d, sy)
	return {"x0": a, "x1": b, "y0": c - ISO_TH * ISO_WALL * 2, "y1": d}

static func isoCenter(cam: Dictionary, view: Vector2, gx: float, gy: float) -> void:
	cam.x = view.x / 2 - (gx - gy) * ISO_TW / 2 * cam.zoom
	cam.y = view.y / 2 - (gx + gy) * ISO_TH / 2 * cam.zoom

# 全体が入る拡大。大きなダンジョンで人物が小さくなりすぎるときは、菱形の幅 ISO_NEAR_TILE で入口から始め、冒険者を追う（whole なら全体を見せる）。
# 返すのは {cam, follow}
static func isoFit(map: Dictionary, view: Vector2, whole := false) -> Dictionary:
	var b := isoBounds(map)
	var fit: float = minf((view.x - 20) / (b.x1 - b.x0), (view.y - 20) / (b.y1 - b.y0))
	var near: bool = not whole and fit * ISO_TW < ISO_MIN_TILE
	var cam := {"zoom": clampf(ISO_NEAR_TILE / ISO_TW if near else fit, 0.2, 2.4), "x": 0.0, "y": 0.0}
	if not near:
		cam.x = view.x / 2 - (b.x0 + b.x1) / 2 * cam.zoom
		cam.y = view.y / 2 - (b.y0 + b.y1) / 2 * cam.zoom
	else:
		var e: Dictionary = map.rooms[0]
		for r in map.rooms:
			if r.kind == "entrance":
				e = r
				break
		isoCenter(cam, view, e.x + 0.5, e.y + 0.5)
	return {"cam": cam, "follow": near}

static func isoZoom(cam: Dictionary, factor: float, at: Vector2) -> void:
	var z: float = clampf(cam.zoom * factor, 0.2, 3.0)
	var k: float = z / cam.zoom
	cam.x = at.x - (at.x - cam.x) * k
	cam.y = at.y - (at.y - cam.y) * k
	cam.zoom = z

# 動く向き（画面の上での動き）から、絵の向きをえらぶ
static func isoFacing(dx: float, dy: float) -> String:
	if absf(dx) < 1e-6 and absf(dy) < 1e-6:
		return "down"
	if absf(dx) > absf(dy) * 2.2:
		return "right" if dx > 0 else "left"
	return "down" if dy > 0 else "up"

# 「追う」：動いている冒険者のまん中へ、カメラを少しずつ寄せる。pts は方眼の座標のならび
static func isoFollow(cam: Dictionary, view: Vector2, pts: Array, dt: float) -> void:
	if pts.is_empty():
		return
	var sum := Vector2.ZERO
	for p in pts:
		sum += p
	sum /= pts.size()
	var goal := cam.duplicate()
	isoCenter(goal, view, sum.x, sum.y)
	var k := minf(1.0, dt * 2.5)
	cam.x += (goal.x - cam.x) * k
	cam.y += (goal.y - cam.y) * k

# 方眼の1マスを菱形にする行列（床と壁の上の面。lift だけ持ち上げる）
static func isoTileMatrix(cam: Dictionary, lift := 0.0) -> Transform2D:
	var hx: float = ISO_TW / 2 * cam.zoom
	var hy: float = ISO_TH / 2 * cam.zoom
	return Transform2D(Vector2(hx, hy), Vector2(-hx, hy), Vector2(cam.x, cam.y - lift))

static func _region(x: int, y: int) -> Rect2:
	return Rect2(posmod(x, 2) * 64, posmod(y, 2) * 64, 64, 64)

# 斜めの絵を描く。v は patrol_view（board・plan・time・tex・input・isoCam・isoWallList・isoWallSet を持つ）
static func drawPatrolIso(v) -> void:
	var board: Control = v.board
	var plan: Dictionary = v.plan
	var map: Dictionary = plan.map
	var cam: Dictionary = v.isoCam
	var t: float = v.time
	var z: float = cam.zoom
	var view: Vector2 = board.size
	var kind: String = v._kind()
	var C: Dictionary = WALL_FACE_ISO.get(kind, WALL_FACE_ISO.cave)
	var floor_t: Texture2D = v.tex.get("room_floor_" + kind)
	var wall_t: Texture2D = v.tex.get("room_wall_" + kind)
	var font: Font = UI.theme().default_font
	board.draw_rect(Rect2(Vector2.ZERO, view), Color("#0d0a12"))
	var m := ISO_TW * z * 1.5
	var H := ISO_TH * ISO_WALL * z
	# 床：作り方の床の絵を、菱形にゆがめて しきつめる（絵がなければ色）
	var shown: Array = []
	for r in map.rooms:
		var q := isoPoint(cam, r.x + 0.5, r.y + 0.5)
		if q.x > -m and q.x < view.x + m and q.y > -m and q.y < view.y + m:
			shown.append(r)
	board.draw_set_transform_matrix(isoTileMatrix(cam))
	var wallSet: Dictionary = v.isoWallSet
	for r in shown:
		var rect := Rect2(r.x, r.y, 1.002, 1.002)
		if r.kind == "secret":
			if wall_t != null:
				board.draw_texture_rect_region(wall_t, rect, _region(r.x, r.y))
			else:
				board.draw_rect(rect, C.top)
		elif floor_t != null:
			board.draw_texture_rect_region(floor_t, rect, _region(r.x, r.y))
		else:
			board.draw_rect(rect, Color("#8a7658") if r.wide else Color("#5e5040"))
		var art = UI.PART_ART.get(r.kind)
		if art != null and r.kind != "treasure" and r.kind != "boss" and v.tex.get(art) != null:
			board.draw_texture_rect(v.tex[art], Rect2(r.x, r.y, 1, 1), false)
		if r.dark:
			board.draw_rect(rect, Color(0.03, 0.04, 0.08, 0.5))
	for r in shown:
		board.draw_rect(Rect2(r.x, r.y, 1, 1), Color(0, 0, 0, 0.18), false, 0.03)
	# 壁ぎわの床に落ちる影（壁に面した辺から、うすく3段）
	for r in shown:
		if r.kind == "secret":
			continue
		for o in [[-1, 0], [0, -1], [1, 0], [0, 1]]:
			if not wallSet.has(Vector2i(r.x + o[0], r.y + o[1])):
				continue
			for k in 3:
				var t0 := k * 0.09
				var col := Color(0.024, 0.016, 0.04, [0.32, 0.18, 0.08][k])
				if o[0] == -1:
					board.draw_rect(Rect2(r.x + t0, r.y, 0.09, 1), col)
				elif o[0] == 1:
					board.draw_rect(Rect2(r.x + 1 - t0 - 0.09, r.y, 0.09, 1), col)
				elif o[1] == -1:
					board.draw_rect(Rect2(r.x, r.y + t0, 1, 0.09), col)
				else:
					board.draw_rect(Rect2(r.x, r.y + 1 - t0 - 0.09, 1, 0.09), col)
	board.draw_set_transform_matrix(Transform2D.IDENTITY)

	# 人物の位置（方眼の座標）。ここから奥→手前の順をきめる
	var items: Array = []  # {d, wall, draw}
	var size := clampf(ISO_TW * z * 0.2, 6, 34)
	var fighting := {}
	var units: Array = []
	var states: Array = []
	for a in plan.adventurers:
		var st: Dictionary = v.isoVisit(a, t)
		states.append(st)
		if not st.is_empty() and st.staying and not st.dead and str(st.event).split(":")[0] in ["win", "fall"] and st.get("opponent") != null:
			fighting[str(st.opponent)] = st
	var total: int = plan.adventurers.size()
	for i in total:
		var a: Dictionary = plan.adventurers[i]
		var st: Dictionary = states[i]
		if st.is_empty():
			continue
		var g: Vector2 = st.pos
		if st.dead:
			# 魂になってのぼる
			var p: float = clampf((t - a.end) / 2.0, 0, 1)
			items.append({"d": g.x + g.y, "wall": false, "draw": func():
				var q := isoPoint(cam, g.x, g.y)
				var c := q + Vector2(((i % 3) - 1) * size, -size - p * 60 * z)
				board.draw_circle(c, maxf(3, size * 0.45) * 1.8, Color(0.79, 0.63, 1.0, 0.25 * (1 - p)))
				board.draw_circle(c, maxf(3, size * 0.45), Color(0.745, 0.55, 1.0, 1 - p))})
			continue
		var ev := str(st.event).split(":")[0]
		var inFight: bool = st.staying and ev in ["win", "fall"]
		var moving: bool = not st.staying
		if inFight:
			g += Vector2(-0.18, 0.12 + (i % 3 - 1) * 0.12)
		elif not moving:
			# 同じマスに重ならないよう、少しずらす（JS の patrolSlot）
			var ang := float(i) / maxf(1, total) * TAU + 0.6
			var rad := 0.26 if total > 1 else 0.0
			g += Vector2(cos(ang) * rad, sin(ang) * rad * 0.8)
		var dir := "right" if inFight else "down"
		if moving:
			var ahead: Dictionary = v.isoVisit(a, t + 0.08)
			if not ahead.is_empty():
				var d0 := isoPoint(cam, ahead.pos.x, ahead.pos.y) - isoPoint(cam, st.pos.x, st.pos.y)
				dir = isoFacing(d0.x, d0.y)
		units.append(g)
		var carrying: bool = st.carrying
		var hp: float = st.hp
		var bubble: String = UI.BUBBLES.get(ev, "") if st.staying else ""
		items.append({"d": g.x + g.y, "wall": false, "draw": func():
			var q := isoPoint(cam, g.x, g.y)
			var hop := -absf(sin(t * 12 + i)) * 3 * z if moving else 0.0
			var x := q.x + (sin(t * 38 + i) * 2 if inFight else 0.0)
			var y := q.y + hop
			_unit(v, UI.ADV_ART.get(a.type, "unit_adv_explorer"), Vector2(x, y), size * 3.6, dir, 1.0)
			if carrying:
				board.draw_circle(Vector2(x - size * 0.8, y - size * 0.6), size * 0.32, Color("#e4b33d"))
				board.draw_arc(Vector2(x - size * 0.8, y - size * 0.6), size * 0.32, 0, TAU, 16, Color("#20382f"), 1.0)
			_hp(board, x, y - size * 3.7, size * 2.2, hp, maxf(3, size * 0.3))
			if bubble != "":
				var fs := int(clampf(size * 0.8, 11, 18))
				board.draw_string_outline(font, Vector2(x - 80, y - size * 4.0), bubble, HORIZONTAL_ALIGNMENT_CENTER, 160, fs, 4, Color("#140c1c"))
				board.draw_string(font, Vector2(x - 80, y - size * 4.0), bubble, HORIZONTAL_ALIGNMENT_CENTER, 160, fs, Color("#fff4cf"))})
	# 魔物
	for k in plan.monsters.size():
		var mon: Dictionary = plan.monsters[k]
		if mon.fallAt != null and t >= mon.fallAt:
			if t < mon.fallAt + 0.8:
				var r0: Dictionary = map.rooms[int(PatrolCore.monsterAt(mon, mon.fallAt).a)]
				var p0: float = (t - mon.fallAt) / 0.8
				items.append({"d": r0.x + r0.y + 1.0, "wall": false, "draw": func():
					var q := isoPoint(cam, r0.x + 0.5, r0.y + 0.5)
					for n in 6:
						var an := n / 6.0 * TAU
						board.draw_circle(q + Vector2(cos(an) * p0 * 24 * z, -size + sin(an) * p0 * 12 * z), 3, Color(1, 1, 1, 1 - p0))})
			continue
		var f = fighting.get(str(mon.id))
		var spot: Dictionary = PatrolCore.monsterAt(mon, t)
		var ra: Dictionary = map.rooms[int(spot.a)]
		var rb: Dictionary = map.rooms[int(spot.b)]
		var ca := Vector2(ra.x + 0.5, ra.y + 0.5)
		var cb := Vector2(rb.x + 0.5, rb.y + 0.5)
		var off := Vector2(((k % 3) - 1) * 0.2, ((int(k / 3) % 2) - 0.5) * 0.16)
		var mg: Vector2 = ca + Vector2(0.16, -0.05) if f != null else ca.lerp(cb, float(spot.p)) + off
		var mdir := "down"
		if f != null:
			mdir = "left"
		elif float(spot.p) > 0 and int(spot.a) != int(spot.b):
			var dd := isoPoint(cam, cb.x, cb.y) - isoPoint(cam, ca.x, ca.y)
			mdir = isoFacing(dd.x, dd.y)
		var mart: String = v.MONSTER_ART.get(str(mon.key).split(":")[0], "unit_slime")
		var mhp: float = PatrolCore.unitHp(plan, mon.id, t)
		var shake: bool = f != null
		items.append({"d": mg.x + mg.y, "wall": false, "draw": func():
			var q := isoPoint(cam, mg.x, mg.y)
			var x := q.x + (sin(t * 40) * 2 if shake else 0.0)
			var y := q.y + sin(t * 4 + k) * size * 0.08
			_unit(v, mart, Vector2(x, y), size * 3.2, mdir, 1.0)
			_hp(board, x, y - size * 3, size * 2, mhp, maxf(3, size * 0.3))
			if shake:
				_spark(board, Vector2(x, y - size * 1.2), t)})
	# ボス
	if plan.boss != null and int(plan.boss.room) >= 0:
		var br: Dictionary = map.rooms[int(plan.boss.room)]
		var bg := Vector2(br.x + 0.5, br.y + 0.5)
		var bf: bool = fighting.has("boss")
		units.append(bg)
		var bhp: float = PatrolCore.unitHp(plan, "boss", t)
		items.append({"d": bg.x + bg.y + 0.01, "wall": false, "draw": func():
			var q := isoPoint(cam, bg.x, bg.y)
			var x := q.x + (sin(t * 35) * 2 if bf else 0.0)
			var y := q.y + sin(t * 2) * 2
			_unit(v, v.BOSS_ART.get(str(v.input.get("bossRace", "slime")), "unit_boss_slime"), Vector2(x, y), size * 4.8, "left" if bf else "down", 1.0)
			_hp(board, x, y - size * 4.7, size * 2.8, bhp, maxf(3, size * 0.32))
			var fs := int(maxf(10, size * 0.8))
			var label := "ボス Lv%s" % str(plan.boss.get("level", ""))
			board.draw_string_outline(font, Vector2(x - 80, y + size * 0.9), label, HORIZONTAL_ALIGNMENT_CENTER, 160, fs, 3, Color("#140c1c"))
			board.draw_string(font, Vector2(x - 80, y + size * 0.9), label, HORIZONTAL_ALIGNMENT_CENTER, 160, fs, Color("#fff3d8"))
			if bf:
				_spark(board, Vector2(x, y - size * 2), t)})
	# 宝箱（立てて置く）とミミック
	var taken: Dictionary = v._taken_chests()
	for room_id in map.get("treasures", []):
		var tr: Dictionary = map.rooms[int(room_id)]
		var open: bool = taken.has(int(tr.cell))
		var mimic = fighting.get("mimic")
		var is_mimic: bool = mimic != null and int(mimic.cell) == int(tr.cell)
		items.append({"d": tr.x + tr.y + 1.0 - 0.02, "wall": false, "draw": func():
			var q := isoPoint(cam, tr.x + 0.65, tr.y + 0.35)
			var w := ISO_TW * z * 0.62
			if is_mimic:
				var sh := sin(t * 35) * 2
				board.draw_rect(Rect2(q.x - w / 2 + sh, q.y - w * 0.6, w, w * 0.6), Color("#b5652e"))
				board.draw_circle(Vector2(q.x - w * 0.18 + sh, q.y - w * 0.45), w * 0.07, Color("#ee3333"))
				board.draw_circle(Vector2(q.x + w * 0.18 + sh, q.y - w * 0.45), w * 0.07, Color("#ee3333"))
				_spark(board, Vector2(q.x, q.y - w * 0.7), t)
				return
			var box: Texture2D = v.tex.get("room_chest_open" if open else "room_chest")
			if box != null:
				board.draw_texture_rect(box, Rect2(q.x - w / 2, q.y - w * 0.85, w, w), false)
			else:
				board.draw_rect(Rect2(q.x - w / 3, q.y - w * 0.4, w * 0.66, w * 0.4), Color("#7a6a45") if open else Color("#e4b33d"))})
	# 壁のブロック：作り方の壁の絵を、上の面（菱形）と左右の面（平行四辺形）にゆがめて貼る。
	# となりも壁の面は描かず（継ぎ目を消す）、絵の位置は方眼の座標にそろえて つなげる。
	# 冒険者やボスより手前（x + y が大きい）で、ななめ前の近くにある壁は うすくする
	var hx := ISO_TW / 2 * z
	var hy := ISO_TH / 2 * z
	for w in v.isoWallList:
		var wx: int = w.x
		var wy: int = w.y
		var wq := isoPoint(cam, wx + 0.5, wy + 0.5)
		if wq.x < -m or wq.x > view.x + m or wq.y < -m or wq.y > view.y + m + H:
			continue
		var see := 1.0
		for u in units:
			var ahead_d: float = wx + 0.5 + wy + 0.5 - (u.x + u.y)
			var side: float = absf((wx + 0.5 - wy - 0.5) - (u.x - u.y))
			if ahead_d > 0 and ahead_d <= 3.2 and side <= 1.6:
				see = 0.3
				break
		var openL: bool = not wallSet.has(Vector2i(wx, wy + 1))
		var openR: bool = not wallSet.has(Vector2i(wx + 1, wy))
		var edgeW: bool = not wallSet.has(Vector2i(wx - 1, wy))
		var edgeN: bool = not wallSet.has(Vector2i(wx, wy - 1))
		items.append({"d": wx + wy + 1.0, "wall": true, "draw": func():
			# 左の面：方眼の x の向きに沿う。右の面：方眼の −y の向き。どちらも上が絵の上
			if openL:
				_face(board, wall_t, C.top, Transform2D(Vector2(hx, hy), Vector2(0, H), isoPoint(cam, wx, wy + 1) - Vector2(0, H)), posmod(wx, 2), 0.44, see)
			if openR:
				_face(board, wall_t, C.top, Transform2D(Vector2(hx, -hy), Vector2(0, H), isoPoint(cam, wx + 1, wy + 1) - Vector2(0, H)), posmod(wy + 1, 2), 0.64, see)
			# 上の面：床と同じゆがめ方で、H だけ持ち上げる
			board.draw_set_transform_matrix(isoTileMatrix(cam, H))
			var rect := Rect2(wx, wy, 1.002, 1.002)
			if wall_t != null:
				board.draw_texture_rect_region(wall_t, rect, _region(wx, wy), Color(1, 1, 1, see))
			else:
				board.draw_rect(rect, Color(C.top, see))
			board.draw_rect(rect, Color(1, 0.925, 0.78, 0.08 * see))
			# ふち：床に面した辺だけ。手前の辺は光が当たって明るく、奥の辺は暗く
			var rim := Color(C.rim, C.rim.a * see)
			var line := Color(C.line, C.line.a * see)
			if openL:
				board.draw_line(Vector2(wx, wy + 1), Vector2(wx + 1, wy + 1), rim, 0.05)
			if openR:
				board.draw_line(Vector2(wx + 1, wy), Vector2(wx + 1, wy + 1), rim, 0.05)
			if edgeW:
				board.draw_line(Vector2(wx, wy), Vector2(wx, wy + 1), line, 0.05)
			if edgeN:
				board.draw_line(Vector2(wx, wy), Vector2(wx + 1, wy), line, 0.05)
			board.draw_set_transform_matrix(Transform2D.IDENTITY)})
	# 奥から手前へ。同じ深さなら壁を先に（Godot の sort はならびを保たないので、元の番号でくらべる）
	for n in items.size():
		items[n].n = n
	items.sort_custom(func(a, b):
		if a.d != b.d:
			return a.d < b.d
		if a.wall != b.wall:
			return a.wall
		return a.n < b.n)
	for it in items:
		it.draw.call()
	# 文字（入口・持ち場の魔物の数）はいちばん上に
	var efs := int(maxf(10, size * 0.8))
	for r in map.rooms:
		if r.kind != "entrance":
			continue
		var q := isoPoint(cam, r.x + 0.5, r.y + 0.5)
		board.draw_string_outline(font, Vector2(q.x - 60, q.y + size * 0.5), "入口", HORIZONTAL_ALIGNMENT_CENTER, 120, efs, 4, Color("#140c1c"))
		board.draw_string(font, Vector2(q.x - 60, q.y + size * 0.5), "入口", HORIZONTAL_ALIGNMENT_CENTER, 120, efs, Color("#fff3d8"))
	for post in plan.get("posts", []):
		if int(post.room) < 0 or int(post.room) >= map.rooms.size():
			continue
		var r: Dictionary = map.rooms[int(post.room)]
		var q := isoPoint(cam, r.x + 0.5, r.y + 0.5)
		var label := "×%d" % int(post.count)
		var pfs := int(clampf(size * 0.7, 9, 14))
		var tw := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, pfs).x + pfs * 0.6
		var th := pfs * 1.35
		var c := Vector2(q.x + ISO_TW * z * 0.3, q.y + th * 0.2)
		var sb := UI.box(Color(0.1, 0.063, 0.133, 0.88), Color("#c9a85a"), 1, int(th / 2))
		board.draw_style_box(sb, Rect2(c.x - tw / 2, c.y - th / 2, tw, th))
		board.draw_string(font, Vector2(c.x - tw / 2, c.y + pfs * 0.36), label, HORIZONTAL_ALIGNMENT_CENTER, tw, pfs, Color("#fff3d8"))

# 壁の横の面（1マスぶん）。xf は「横1・たて1」を面の形にする行列。u は絵のどちら半分か
static func _face(board: Control, wall_t: Texture2D, top: Color, xf: Transform2D, u: int, shade: float, see: float) -> void:
	board.draw_set_transform_matrix(xf)
	var rect := Rect2(0, 0, 1.002, 1.002)
	if wall_t != null:
		board.draw_texture_rect_region(wall_t, rect, Rect2(u * 64, 64, 64, 64), Color(1, 1, 1, see))
	else:
		board.draw_rect(rect, Color(top, see))
	board.draw_rect(rect, Color(0.04, 0.024, 0.055, shade * see))
	board.draw_rect(Rect2(0, 0.78, 1.002, 0.222), Color(0.04, 0.024, 0.055, 0.35 * see))  # 足もとは暗く
	board.draw_rect(Rect2(0, 0, 1.002, 0.22), Color(1, 0.925, 0.78, 0.07 * see))  # 上のほうは少し明るく
	board.draw_set_transform_matrix(Transform2D.IDENTITY)

# 人物を立てて置く（足もとが pos）。絵は1枚なので、左向きは左右を返す
static func _unit(v, name: String, pos: Vector2, w: float, dir: String, alpha: float) -> void:
	var board: Control = v.board
	_ellipse(board, pos + Vector2(0, -w * 0.03), Vector2(w * 0.32, w * 0.1), Color(0, 0, 0, 0.45 * alpha))
	var t: Texture2D = v.tex.get(name)
	if t == null:
		board.draw_circle(pos + Vector2(0, -w * 0.35), w * 0.3, Color(0.8, 0.7, 0.9, alpha))
		return
	var rect := Rect2(pos + Vector2(-w / 2, -w * 0.9), Vector2(w, w))
	if dir == "left":
		board.draw_set_transform(Vector2(pos.x * 2, 0), 0, Vector2(-1, 1))
	board.draw_texture_rect(t, rect, false, Color(1, 1, 1, alpha))
	board.draw_set_transform_matrix(Transform2D.IDENTITY)

static func _ellipse(board: Control, c: Vector2, r: Vector2, col: Color) -> void:
	var pts := PackedVector2Array()
	for n in 16:
		var a := n / 16.0 * TAU
		pts.append(c + Vector2(cos(a) * r.x, sin(a) * r.y))
	board.draw_colored_polygon(pts, col)

# 体力のバー（緑。冒険者・魔物・ボスの頭の上に いつも出す）
static func _hp(board: Control, x: float, y: float, w: float, hp: float, h := 4.0) -> void:
	var rate := clampf(hp, 0, 1)
	board.draw_rect(Rect2(x - w / 2 - 1, y - 1, w + 2, h + 2), Color("#140c1c"))
	board.draw_rect(Rect2(x - w / 2, y, w, h), Color("#2a3a2e"))
	board.draw_rect(Rect2(x - w / 2, y, w * rate, h), Color("#4cc86e"))
	board.draw_rect(Rect2(x - w / 2, y, w * rate, 1), Color(1, 1, 1, 0.35))

static func _spark(board: Control, c: Vector2, t: float) -> void:
	for n in 4:
		var a := t * 9 + (n + 1) * PI / 4
		var d := Vector2(-sin(a), cos(a))
		board.draw_line(c + d * 4, c + d * (10 + sin(t * 30) * 3), Color("#ffd36b"), 2.0)
