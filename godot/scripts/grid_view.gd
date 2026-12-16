extends Control
# 方眼紙（中を作る画面のまん中。rooms-view.js の drawRoomsCanvas の書き写し）。
# マスを描き、ドラッグで塗り、「ためしに営業」の冒険者を歩かせる。塗る判定は外（Core.placeRoom）にまかせる。
# 重ねて見せるもの：いごこち・人の流れの色分け、魔物のチームの点線、巣のうろつく所、持ち場の札「×N」、課題の番号の札。

signal painted  # 形が変わった（ドラッグを離したとき）
signal hovered(cell: int)
signal stroke_started  # 押した（ドラッグのはじまり）
signal paint_cell(cell: int, erase: bool)  # マスを塗る操作を外にまかせる
signal trial_stopped(show: bool)  # ためしに営業が終わった（show：最後まで見た・方眼紙を押した）

const UI = preload("res://scripts/ui/ui.gd")
const Sim = preload("res://scripts/dungeon_sim.gd")

const GW := 50
const PAINT_TOOLS := ["path", "tunnel", ""]  # ドラッグでまとめて塗れるもの。ほかは押した1マスだけ
const FLOW_COLORS := {"satisfied": Color("#38b071"), "pinch": Color("#e09a2e"), "stressed": Color("#b070f0"), "bored": Color("#a8b2c4"), "defeated": Color("#e8503c")}
const ISSUE_COLORS := {"defeated": Color("#e8503c"), "stressed": Color("#b070f0"), "bored": Color("#a8b2c4"), "deadEnd": Color("#e09a2e"), "trap": Color("#d0a050"), "bossDown": Color("#f0c75e"), "unseen": Color("#6aa8d8")}
const WALL_FACE := {
	"cave": {"face": Color("#4a3c30"), "line": Color("#2a2018"), "rim": Color("#8a7458"), "fleck": Color("#6e5c48")},
	"ruin": {"face": Color("#4e4840"), "line": Color("#26221e"), "rim": Color("#958a78"), "fleck": Color("#6a6258")},
	"tower": {"face": Color("#4a4458"), "line": Color("#221e2c"), "rim": Color("#8e86a2"), "fleck": Color("#5e5870")},
}
const DARK := Color(6 / 255.0, 6 / 255.0, 16 / 255.0, 0.42)
const GUARD_WALK := 3

var CELL := 32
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
var locked := false  # 月末の確認中は置けない

# 重ねて見せるもの（中を作る画面が入れる）
var view_mode := ""  # ""・"flow"（人の流れ）・"comfort"（いごこち）
var flow: Dictionary = {}  # Sim.flow の答え（なければ空）
var flow_visitors := 0
var links: Array = []  # Sim.teamLinks
var posts: Dictionary = {}  # Core.postMonsters
var issues: Array = []
var issues_stale := false
var focus := -1  # 課題の札から飛んだマス
var cursor := 0  # キーボードでえらんでいるマス
var keyboard := false

# ためしに営業
var walkers: Array = []  # {path, type, hpMax, outcome, start}
var trial_time := -1.0
var trial_speed := 1.0
const STEP_TIME := 0.32
var units: Control

var tex := {}
var _last := -1  # ドラッグで最後に塗ったマス
var _rock := {}

func _ready() -> void:
	for name in ["room_floor_cave", "room_floor_ruin", "room_floor_tower", "room_wall_cave", "room_wall_ruin", "room_wall_tower", "room_rock_cave", "room_bank_cave", "room_bank_ruin", "room_bank_tower", "room_chest_open", "unit_adv_explorer", "unit_adv_treasure", "unit_adv_warrior", "unit_slime", "unit_boss_slime"]:
		tex[name] = UI.tex(name)
	for k in UI.PART_ART:
		tex[UI.PART_ART[k]] = UI.tex(UI.PART_ART[k])
	custom_minimum_size = Vector2(cols * CELL, rows * CELL)
	mouse_filter = Control.MOUSE_FILTER_STOP
	# 歩く冒険者は上の透明な板に描く（毎コマ描き直すのは こちらだけ）
	units = Control.new()
	units.mouse_filter = Control.MOUSE_FILTER_IGNORE
	units.size = Vector2(cols * CELL, rows * CELL)
	units.draw.connect(_draw_trial)
	add_child(units)
	set_process(false)

func cell_at(p: Vector2) -> int:
	var x := int(p.x / CELL)
	var y := int(p.y / CELL)
	if p.x < 0 or p.y < 0 or x >= cols or y >= rows:
		return -1
	return y * GW + x

func cell_rect(i: int) -> Rect2:
	return Rect2((i % GW) * CELL, (i / GW) * CELL, CELL, CELL)

func center(c: int) -> Vector2:
	return Vector2((c % GW) * CELL + CELL / 2.0, (c / GW) * CELL + CELL / 2.0)

func _inside(i: int) -> bool:
	return i >= 0 and i < rooms.size() and i % GW < cols and i / GW < rows

static func walkable(v: String) -> bool:
	return v != "" and v != "tunnel"

# まわり8マスが歩けるか（隠し扉は壁に見えるので壁あつかい）
func open_around(i: int) -> Dictionary:
	var col := i % GW
	var row := i / GW
	var total_rows := rooms.size() / GW
	var ok := func(dx: int, dy: int) -> bool:
		var c := col + dx
		var r := row + dy
		if c < 0 or c >= GW or r < 0 or r >= total_rows:
			return false
		var p: String = rooms[r * GW + c]
		return walkable(p) and p != "secret"
	return {"up": ok.call(0, -1), "down": ok.call(0, 1), "left": ok.call(-1, 0), "right": ok.call(1, 0), "ul": ok.call(-1, -1), "ur": ok.call(1, -1), "dl": ok.call(-1, 1), "dr": ok.call(1, 1)}

# 入口からつながっているマス（with_tunnel：魔物が行ける所。抜け道もふくむ）
func reach_from_entrance(with_tunnel: bool) -> PackedByteArray:
	var reach := PackedByteArray()
	reach.resize(rooms.size())
	var start := rooms.find("entrance")
	if start < 0:
		return reach
	var q: Array = [start]
	reach[start] = 1
	var k := 0
	while k < q.size():
		var i: int = q[k]
		k += 1
		for n in _near(i):
			if rooms[n] != "" and (with_tunnel or rooms[n] != "tunnel") and not reach[n]:
				reach[n] = 1
				q.append(n)
	return reach

func _near(i: int) -> Array:
	var x := i % GW
	var out: Array = []
	for n in [i - 1 if x > 0 else -1, i + 1 if x < GW - 1 else -1, i - GW, i + GW]:
		if n >= 0 and n < rooms.size():
			out.append(n)
	return out

# sources から limit 歩以内のマス（ok：通れるマスか）。答えは歩数（とどかない所は -1）
func _spread(sources: Array, limit: int, ok: Callable) -> PackedInt32Array:
	var dist := PackedInt32Array()
	dist.resize(rooms.size())
	dist.fill(-1)
	var q: Array = sources.duplicate()
	for i in sources:
		dist[i] = 0
	var k := 0
	while k < q.size():
		var i: int = q[k]
		k += 1
		if dist[i] >= limit:
			continue
		for n in _near(i):
			if dist[n] < 0 and ok.call(n):
				dist[n] = dist[i] + 1
				q.append(n)
	return dist

# 床・壁の絵は2マスで1枚。マスの中の一部だけを、絵の同じ場所から切り出して描く（つなぎ目が合う）
func _tile(t: Texture2D, r: Rect2, fallback: Color, mod := Color.WHITE) -> void:
	if t == null:
		draw_rect(r, fallback)
		return
	var period := CELL * 2.0
	var tw := float(t.get_width())
	var th := float(t.get_height())
	draw_texture_rect_region(t, r, Rect2(fposmod(r.position.x, period) / period * tw, fposmod(r.position.y, period) / period * th, r.size.x / period * tw, r.size.y / period * th), mod)

static func bank_noise(t: float) -> float:
	return 0.55 * sin(t * 2.3) + 0.3 * sin(t * 5.1 + 1.1) + 0.15 * sin(t * 11.3 + 2.3)

func _draw() -> void:
	var z := float(CELL)
	var w := cols * z
	var h := rows * z
	var floor_tex: Texture2D = tex.get("room_floor_" + kind, tex.get("room_floor_cave"))
	var wall_tex: Texture2D = tex.get("room_wall_" + kind, tex.get("room_wall_cave"))
	var wall_mod := Color(0.34, 0.33, 0.33) if kind == "tower" else Color(0.5, 0.49, 0.49)  # 壁は絵を暗くして しきつめる
	var wall_back := Color("#0b0908")
	var reach := reach_from_entrance(false)
	var monster_reach := reach_from_entrance(true)
	_rock = {}
	for i in rocks:
		_rock[int(i)] = true
	# 壁と方眼の線（10マスごとに少し太く）
	for y in rows:
		for x in cols:
			_tile(wall_tex, Rect2(x * z, y * z, z, z), wall_back, wall_mod)
	for step in [1, 10]:
		var line := Color(1, 0.94, 0.86, 0.07 if step == 1 else 0.16)
		for x in range(0, cols + 1, step):
			draw_line(Vector2(x * z + 0.5, 0), Vector2(x * z + 0.5, h), line)
		for y in range(0, rows + 1, step):
			draw_line(Vector2(0, y * z + 0.5), Vector2(w, y * z + 0.5), line)
	# 洞くつのかたい岩（掘れない）
	for i in _rock:
		if _inside(i):
			if tex.get("room_rock_cave") != null:
				draw_texture_rect(tex.room_rock_cave, cell_rect(i), false)
			else:
				draw_rect(cell_rect(i), Color("#5d5650"))
	# 入口を置くときは、置けるふちを光らせる
	if tool == "entrance" and trial_time < 0:
		var lw := maxf(2, z / 4)
		draw_rect(Rect2(lw / 2, lw / 2, w - lw, h - lw), Color(240 / 255.0, 199 / 255.0, 94 / 255.0, 0.7), false, lw)
	var pad := maxf(1, z * 0.22)
	var has_lit: bool = comfort.has("lit")
	for y in rows:
		for x in cols:
			var i := y * GW + x
			var part: String = rooms[i]
			if part == "":
				continue
			var r := Rect2(x * z, y * z, z, z)
			if part == "tunnel":
				_draw_tunnel(i, r)
				continue
			if part == "secret":
				_tile(wall_tex, r, Color("#5a4c3c"))
			else:
				_tile(floor_tex, r, Color("#6a5a46"))
			# 1マス幅の床（2×2に広がっていない）は細い通路に見せる。広がった床は部屋
			var narrow: bool = (part == "path" or part == "sign") and comfort.has("easy") and not comfort.easy[i]
			if narrow:
				# となりに床がない側を壁でふさぐ
				if y == 0 or not walkable(rooms[i - GW]):
					_tile(wall_tex, Rect2(r.position.x, r.position.y, z, pad), wall_back, wall_mod)
				if i + GW >= rooms.size() or not walkable(rooms[i + GW]):
					_tile(wall_tex, Rect2(r.position.x, r.end.y - pad, z, pad), wall_back, wall_mod)
				if x == 0 or not walkable(rooms[i - 1]):
					_tile(wall_tex, Rect2(r.position.x, r.position.y, pad, z), wall_back, wall_mod)
				if x == GW - 1 or not walkable(rooms[i + 1]):
					_tile(wall_tex, Rect2(r.end.x - pad, r.position.y, pad, z), wall_back, wall_mod)
				for corner in [r.position, Vector2(r.end.x - pad, r.position.y), Vector2(r.position.x, r.end.y - pad), r.end - Vector2(pad, pad)]:
					_tile(wall_tex, Rect2(corner, Vector2(pad, pad)), wall_back, wall_mod)
			var dim: bool = part != "entrance" and has_lit and not comfort.lit[i]
			# 上が壁なら壁の正面を立て、壁に面したふちに盛り土（掘った所が一段低く見える）
			if part != "secret":
				var open := open_around(i)
				_draw_wall_face(r, open, narrow, wall_tex, dim)
				_draw_bank(r, open, narrow)
			var art = UI.PART_ART.get(part)
			if art != null and tex.get(art) != null:
				draw_texture_rect(tex[art], r, false)
			if dim:
				draw_rect(r, DARK)
			# 入口からつながっていない所は赤く（抜け道の先の巣・見張りは つながっている）
			if not reach[i] and not (monster_reach[i] and (part == "lair" or part == "guard")):
				draw_rect(r, Color(1, 90 / 255.0, 70 / 255.0, 0.35))
	var quiet := not painting  # なぞっている間は、重ねる物を描かない
	# 巣の魔物がうろつく所（巣から6歩以内）を赤くうすく見せる
	if quiet:
		var lairs: Array = []
		var guards: Array = []
		for i in rooms.size():
			if rooms[i] == "lair" and monster_reach[i]:
				lairs.append(i)
			elif rooms[i] == "guard" and reach[i]:
				guards.append(i)
		if lairs.size():
			var dist := _spread(lairs, Sim.ROAM_RANGE, func(n: int) -> bool: return rooms[n] != "")
			for i in rooms.size():
				if dist[i] > 0 and reach[i]:
					draw_rect(cell_rect(i), Color(1, 130 / 255.0, 90 / 255.0, 0.10))
		# 見張りの魔物が見回る所（見張りから3歩以内）を青くうすく見せる
		if guards.size():
			var dist := _spread(guards, GUARD_WALK, func(n: int) -> bool: return rooms[n] != "" and (reach[n] == 1 or rooms[n] == "tunnel"))
			for i in rooms.size():
				if dist[i] > 0 and reach[i]:
					draw_rect(cell_rect(i), Color(110 / 255.0, 170 / 255.0, 1, 0.16))
	# いごこち：1歩ごとのストレスが少ない所は緑、多い所は赤。広い通路には白い点、死角には▲
	if view_mode == "comfort" and quiet and comfort.has("stress"):
		for i in rooms.size():
			var v = comfort.stress[i]
			if v == null or rooms[i] == "" or rooms[i] == "entrance" or not _inside(i):
				continue
			draw_rect(cell_rect(i), comfort_color(float(v)))
			var c := center(i)
			if comfort.blind[i]:
				var r2 := z * 0.22
				draw_colored_polygon(PackedVector2Array([c + Vector2(0, -r2), c + Vector2(r2, r2 * 0.8), c + Vector2(-r2, r2 * 0.8)]), Color("#ffd35a"))
			if comfort.easy[i]:
				draw_circle(c, maxf(1.5, z * 0.08), Color(1, 1, 1, 0.8))
	# 魔物のチーム：近く（4歩以内）で助け合う巣・見張りを点線でつなぐ
	if links.size() and quiet:
		for pair in links:
			draw_dashed_line(center(int(pair[0])), center(int(pair[1])), Color(160 / 255.0, 220 / 255.0, 140 / 255.0, 0.85), maxf(1.5, z / 8), z / 4)
	# 魔物の数：魔物の巣と見張りに、そこにいる魔物の数の札
	if quiet:
		_draw_posts()
	# 人の流れ：よく通る所ほど赤く、引き返した・倒れた所に印
	if view_mode == "flow" and quiet and flow.has("pass") and flow.max > 0:
		for i in rooms.size():
			if not flow.pass[i] or not _inside(i):
				continue
			draw_rect(cell_rect(i), flow_color(float(flow.pass[i]) / flow.max))
		var ends := {}
		for e in flow.ends:
			if not ends.has(e.cell):
				ends[e.cell] = {}
			ends[e.cell][e.outcome] = ends[e.cell].get(e.outcome, 0) + 1
		for cell in ends:
			var top := ""
			var count := 0
			for k in ends[cell]:  # いちばん多い帰り方（同じ数なら先に出たもの）
				if ends[cell][k] > count:
					count = ends[cell][k]
					top = k
			var rad := maxf(2, z * (0.18 + 0.3 * minf(1, count / (maxf(1, flow_visitors) * 0.15))))
			draw_circle(center(int(cell)), rad, FLOW_COLORS[top])
			draw_arc(center(int(cell)), rad, 0, TAU, 20, Color("#140f18"), 1.0)
	# 見つかった課題の札（番号）と、札から飛んだマスの印
	if issues.size() and trial_time < 0:
		var font := get_theme_default_font()
		var r := maxf(7, z * 0.42)
		var alpha := 0.45 if issues_stale else 1.0
		for k in issues.size():
			var c := center(int(issues[k].cell)) + Vector2(0, -r * 0.6)
			draw_rect(Rect2(c.x - 1, c.y, 2, r * 1.4), Color(Color("#1a1220"), alpha))
			draw_circle(c, r, Color(ISSUE_COLORS[issues[k].kind], alpha))
			draw_arc(c, r, 0, TAU, 24, Color(Color("#1a1220"), alpha), 2.0)
			var fs := int(round(r * 1.2))
			draw_string(font, c + Vector2(-r, fs * 0.36), str(k + 1), HORIZONTAL_ALIGNMENT_CENTER, r * 2, fs, Color(Color("#fff8e8"), alpha))
	if focus >= 0:
		_dashed_rect(cell_rect(focus).grow(3), Color("#f0c75e"), 3.0)
	if keyboard:
		draw_rect(cell_rect(cursor).grow(-1), Color("#fff6e3"), false, 2.0)
	elif hover >= 0 and trial_time < 0:
		draw_rect(cell_rect(hover), Color("#f3dca0"), false, 2.0)

static func comfort_color(v: float) -> Color:
	var r := minf(1, v / 0.7)
	return Color((60 + 190 * r) / 255.0, (200 - 140 * r) / 255.0, 80 / 255.0, 0.45)

static func flow_color(r: float) -> Color:
	return Color(1, (220 - 170 * r) / 255.0, 60 / 255.0, 0.18 + 0.5 * r)

func _dashed_rect(r: Rect2, color: Color, width: float) -> void:
	var p := [r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]
	for k in 4:
		draw_dashed_line(p[k], p[(k + 1) % 4], color, width, 4.0)

# 魔物の抜け道：岩の中の細い紫のすじ（冒険者には壁）
func _draw_tunnel(i: int, r: Rect2) -> void:
	var z := float(CELL)
	var t := maxf(1, z * 0.16)
	var x := i % GW
	var c := Color("#9a5ce0")
	var glow := Color(176 / 255.0, 112 / 255.0, 1, 0.22)
	var bars: Array = [Rect2(r.position + Vector2((z - t) / 2, (z - t) / 2), Vector2(t, t))]
	if x > 0 and rooms[i - 1] == "tunnel":
		bars.append(Rect2(r.position.x, r.position.y + (z - t) / 2, z / 2, t))
	if x < GW - 1 and rooms[i + 1] == "tunnel":
		bars.append(Rect2(r.position.x + z / 2, r.position.y + (z - t) / 2, z / 2, t))
	if i >= GW and rooms[i - GW] == "tunnel":
		bars.append(Rect2(r.position.x + (z - t) / 2, r.position.y, t, z / 2))
	if i + GW < rooms.size() and rooms[i + GW] == "tunnel":
		bars.append(Rect2(r.position.x + (z - t) / 2, r.position.y + z / 2, t, z / 2))
	for b in bars:
		draw_rect(b.grow(t * 0.9), glow)
	for b in bars:
		draw_rect(b, c)

# 壁の正面（ななめ上から見たときに見える、床のすぐ上の立ち上がり）。上のマスに向かって描く
func _draw_wall_face(r: Rect2, open: Dictionary, narrow: bool, wall_tex: Texture2D, dim: bool) -> void:
	if open.up:
		return
	var z := float(CELL)
	var c: Dictionary = WALL_FACE.get(kind, WALL_FACE.cave)
	var pad := maxf(1, z * 0.22) if narrow else 0.0
	var fh := z * 0.5
	var x0: float = r.position.x + (0.0 if open.left else pad)
	var x1: float = r.end.x - (0.0 if open.right else pad)
	var bottom := r.position.y + pad
	var top := bottom - fh
	var fw := x1 - x0
	if fw <= 0 or top < 0:
		return
	var face := Rect2(x0, top, fw, fh)
	_tile(wall_tex, face, c.face)
	draw_rect(face, Color(c.face, 0.72))
	var lw := maxf(1, z / 24)
	var gx := r.position.x / z
	var gy := r.position.y / z
	if kind == "cave":
		# でこぼこの地層のすじと、明るい石つぶ
		for band in [[0.38, 0.0], [0.7, 3.1]]:
			var pts := PackedVector2Array()
			for t in 7:
				var px := x0 + fw * t / 6.0
				pts.append(Vector2(px, top + fh * band[0] + fh * 0.08 * bank_noise((px / z) * 1.7 + band[1] + gy * 5)))
			draw_polyline(pts, c.line, lw)
		for k in 3:
			var u := (bank_noise(gx * 3.1 + k * 1.7 + gy) + 1) / 2
			var v := (bank_noise(gx * 2.3 + k * 2.9 + gy * 1.3) + 1) / 2
			draw_rect(Rect2(x0 + (fw - lw * 2) * u, top + fh * (0.2 + 0.6 * v), lw * 2, lw * 1.5), c.fleck)
	else:
		# れんが：3段、1段ごとに半分ずらす。廃墟はところどころ欠けている
		var bh := fh / 3
		var bw := z / 2
		for row in range(1, 3):
			draw_rect(Rect2(x0, top + row * bh - lw / 2, fw, lw), c.line)
		for row in 3:
			var off := (row % 2) * bw / 2 + (int(round(gy)) % 2) * bw / 4
			var bx := r.position.x - bw + off
			while bx < r.end.x:
				if bx >= x0 and bx + lw <= x1:
					draw_rect(Rect2(bx, top + row * bh, lw, bh), c.line)
				var rim := Rect2(bx + lw, top + row * bh + lw / 2, bw - lw, lw).intersection(face)
				if rim.size.x > 0:
					draw_rect(rim, Color(c.rim, 0.28))
				if kind == "ruin" and bank_noise(bx / z * 4.7 + row * 2.3 + gy * 3.3) > 0.62:
					var chip := Rect2(bx + bw * 0.2, top + row * bh + bh * 0.25, bw * 0.55, bh * 0.6).intersection(face)
					if chip.size.x > 0:
						draw_rect(chip, Color(c.line, 0.85))
				bx += bw
	# 上ほど明るく、下ほど暗く（床ぎわのかげ）
	var mid := top + fh * 0.55
	draw_polygon(PackedVector2Array([Vector2(x0, top), Vector2(x1, top), Vector2(x1, mid), Vector2(x0, mid)]), PackedColorArray([Color(1, 0.925, 0.78, 0.10), Color(1, 0.925, 0.78, 0.10), Color(0, 0, 0, 0), Color(0, 0, 0, 0)]))
	draw_polygon(PackedVector2Array([Vector2(x0, mid), Vector2(x1, mid), Vector2(x1, bottom), Vector2(x0, bottom)]), PackedColorArray([Color(0, 0, 0, 0), Color(0, 0, 0, 0), Color(0, 0, 0, 0.5), Color(0, 0, 0, 0.5)]))
	# 上のふち（壁の上面との角）は明るい線
	var rim_h := maxf(1, lw * 1.4)
	draw_rect(Rect2(x0, top, fw, rim_h), c.rim)
	draw_rect(Rect2(x0, top + rim_h, fw, lw * 0.8), Color(0, 0, 0, 0.45))
	# 正面がとぎれる所は、角のかげ
	var end_w := maxf(1, z * 0.08)
	if not (open.left and not open.ul):
		draw_rect(Rect2(x0, top, end_w, fh), Color(0, 0, 0, 0.4))
	if not (open.right and not open.ur):
		draw_rect(Rect2(x1 - end_w, top, end_w, fh), Color(0, 0, 0, 0.4))
	if dim:
		draw_rect(face, DARK)

# 盛り土（9スライスの絵 art/room_bank_<作り方>.png。1マスを4つに分け、たて・よこ・ななめで4分の1ずつえらぶ）
func _draw_bank(r: Rect2, open: Dictionary, narrow: bool) -> void:
	var img: Texture2D = tex.get("room_bank_" + kind, tex.get("room_bank_cave"))
	if img == null:
		return
	var z := float(CELL)
	var pw := img.get_width() / 3.0
	var ph := img.get_height() / 4.0
	var pad := maxf(1, z * 0.22) if narrow else 0.0
	var c := r.get_center()
	for q in [[-1, -1, "up", "left", "ul"], [1, -1, "up", "right", "ur"], [-1, 1, "down", "left", "dl"], [1, 1, "down", "right", "dr"]]:
		var sx: int = q[0]
		var sy: int = q[1]
		var wall_v: bool = not open[q[2]]
		var wall_h: bool = not open[q[3]]
		var col := 0
		var row := 0
		if wall_v and wall_h:
			col = 0 if sx < 0 else 2
			row = 0 if sy < 0 else 2
		elif wall_v:
			col = 1
			row = 0 if sy < 0 else 2
		elif wall_h:
			col = 0 if sx < 0 else 2
			row = 1
		elif narrow or not open[q[4]]:  # 細い通路は角の柱がいつも壁
			col = 0
			row = 3
		else:
			continue
		var x0: float = (r.position.x + (pad if wall_h else 0.0)) if sx < 0 else c.x
		var x1: float = c.x if sx < 0 else (r.end.x - (pad if wall_h else 0.0))
		var y0: float = (r.position.y + (pad if wall_v else 0.0)) if sy < 0 else c.y
		var y1: float = c.y if sy < 0 else (r.end.y - (pad if wall_v else 0.0))
		draw_texture_rect_region(img, Rect2(x0, y0, x1 - x0, y1 - y0), Rect2(col * pw + (0.0 if sx < 0 else pw / 2), row * ph + (0.0 if sy < 0 else ph / 2), pw / 2, ph / 2))

# 持ち場の札「×N」（0匹の持ち場は赤い札）
func _draw_posts() -> void:
	if posts.is_empty():
		return
	var font := get_theme_default_font()
	var z := float(CELL)
	var fs := maxi(9, int(round(z * 0.42)))
	for cell in posts:
		var c := int(cell)
		var n := int(posts[cell])
		var text := "×%d" % n
		var tw := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x + fs * 0.6
		var th := fs * 1.25
		var cx := minf(cols * z - tw / 2, (c % GW + 0.85) * z)
		var cy := maxf(th / 2, (c / GW) * z + th * 0.1)
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(26 / 255.0, 16 / 255.0, 34 / 255.0, 0.88) if n else Color(90 / 255.0, 30 / 255.0, 30 / 255.0, 0.88)
		sb.border_color = Color("#c9a85a") if n else Color("#e8806a")
		sb.set_border_width_all(1)
		sb.set_corner_radius_all(int(th / 2))
		draw_style_box(sb, Rect2(cx - tw / 2, cy - th / 2, tw, th))
		draw_string(font, Vector2(cx - tw / 2, cy + fs * 0.36), text, HORIZONTAL_ALIGNMENT_CENTER, tw, fs, Color("#fff3d8") if n else Color("#ffd0c0"))

# ===== ためしに営業 =====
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
	if trial_time < 0:
		return
	var font := get_theme_default_font()
	var s := maxf(14, CELL * 0.95)
	# 魔物（巣・見張り）とボス
	for i in rows * GW:
		if i % GW >= cols:
			continue
		if rooms[i] == "lair" or rooms[i] == "guard":
			var bob := sin(trial_time * 3 + i) * 2
			units.draw_texture_rect(tex.unit_slime, Rect2(center(i) + Vector2(-s / 2, -s * 0.65 + bob), Vector2(s, s)), false)
		elif rooms[i] == "boss":
			units.draw_texture_rect(tex.unit_boss_slime, Rect2(center(i) + Vector2(-s * 0.65, -s * 0.9), Vector2(s * 1.3, s * 1.3)), false)
	for w in walkers:
		var st := _walker_state(w, trial_time)
		if st.is_empty():
			continue
		var art: String = UI.ADV_ART[w.type]
		var p: Vector2 = st.pos
		var flip: bool = st.dir.x < 0
		var rect := Rect2(p + Vector2(-s / 2, -s * 0.8), Vector2(s, s))
		if flip:
			units.draw_set_transform(Vector2(p.x * 2, 0), 0, Vector2(-1, 1))
		units.draw_texture_rect(tex[art], rect, false)
		units.draw_set_transform(Vector2.ZERO)
		# 緑の体力のバー
		var hp_rate := clampf(float(st.hp) / w.hpMax, 0, 1)
		units.draw_rect(Rect2(p + Vector2(-12, -s * 0.8 - 5), Vector2(24, 4)), Color(0, 0, 0, 0.7))
		units.draw_rect(Rect2(p + Vector2(-12, -s * 0.8 - 5), Vector2(24 * hp_rate, 4)), Color("#5fd16b") if hp_rate > 0.3 else Color("#e0a040"))
		var bubble: String = UI.BUBBLES.get(String(st.event).split(":")[0], "")
		if bubble != "":
			units.draw_string(font, p + Vector2(-90, -s * 0.8 - 10), bubble, HORIZONTAL_ALIGNMENT_CENTER, 180, 12, Color("#fff4cf"))

# いまのできごと（いちばん新しい吹き出し）。方眼紙の下に出す
func trial_log() -> String:
	var text := "冒険者がやってきた！"
	var latest := -1.0
	for w in walkers:
		var k := int((trial_time - w.start) / STEP_TIME)
		for i in range(mini(k, w.path.size() - 1), -1, -1):
			var bubble: String = UI.BUBBLES.get(String(w.path[i].event).split(":")[0], "")
			if bubble != "":
				var at: float = w.start + i * STEP_TIME
				if at > latest:
					latest = at
					text = "%s「%s」" % [Sim.TYPES[w.type].name, bubble]
				break
	return text

func trial_end() -> float:
	var end := 0.0
	for w in walkers:
		end = maxf(end, w.start + w.path.size() * STEP_TIME)
	return end + 0.6

func _process(delta: float) -> void:
	if trial_time < 0:
		return
	trial_time += minf(0.1, delta) * trial_speed
	units.queue_redraw()
	if trial_time > trial_end():
		stop_trial(true)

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
	queue_redraw()

# show：最後まで見た（または方眼紙を押した）なら、課題の札を立てる
func stop_trial(show := false) -> void:
	var was := trial_time >= 0
	trial_time = -1.0
	walkers = []
	set_process(false)
	units.queue_redraw()
	queue_redraw()
	if was:
		trial_stopped.emit(show)

# ===== 押す・なぞる =====
# a から b まで、上下左右だけで進むマスの列（a は入れない）。速くなぞっても道がとぎれない
static func line_cells(a: int, b: int) -> Array:
	var list: Array = []
	var x := a % GW
	var y := a / GW
	var bx := b % GW
	var by := b / GW
	while x != bx or y != by:
		if absi(bx - x) >= absi(by - y):
			x += signi(bx - x)
		else:
			y += signi(by - y)
		list.append(y * GW + x)
	return list

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
			if mb.pressed:
				press(cell_at(mb.position), mb.button_index == MOUSE_BUTTON_RIGHT)
			elif painting:
				release()
			accept_event()
	elif event is InputEventMouseMotion:
		drag_to(cell_at((event as InputEventMouseMotion).position))

# 押した：1マス置く。なぞれるパーツ（掘る・抜け道・けす）は、はなすまで つづけて置ける
func press(c: int, right := false) -> void:
	keyboard = false
	# 歩いている間に押したら、ためしに営業を終える（置かない）
	if trial_time >= 0:
		stop_trial(true)
		return
	if c < 0 or locked:
		return
	cursor = c
	erase = right
	changed = false
	painting = erase or PAINT_TOOLS.has(tool)
	_last = c
	stroke_started.emit()
	paint_cell.emit(c, erase)
	if not painting:
		release()

func drag_to(c: int) -> void:
	if c != hover:
		hover = c
		hovered.emit(c)
		queue_redraw()
	if not painting or c < 0 or c == _last:
		return
	for cell in line_cells(_last, c):
		if not painting:
			return
		paint_cell.emit(cell, erase)
	_last = c

func release() -> void:
	painting = false
	painted.emit()
	queue_redraw()

# キーボード：矢印でマスをえらぶ
func move_cursor(dx: int, dy: int) -> void:
	var x := clampi(cursor % GW + dx, 0, cols - 1)
	var y := clampi(cursor / GW + dy, 0, rows - 1)
	cursor = y * GW + x
	keyboard = true
	queue_redraw()
