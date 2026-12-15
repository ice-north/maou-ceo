extends RefCounted
# 住みごこち（company-core.js の roomComfort をそのまま書き写したもの）と、営業できるかの判定（roomStats の problem だけ）

const GRID_W := 50
const GRID_CELLS := 2500
const ROOM_STRESS := 0.06
const WIDE_REST := 0.25
const CRAMPED_STRESS := 0.15
const CORNER_STRESS := 0.1
const NOISE_STRESS := 0.1
const WATER_REST := 0.2
const DECOR_REST := 0.1
const NEAR_RANGE := 2
const DARK_STRESS := 0.3
const LIT_REST := 0.15
const LIGHT_RANGE := 3
const NARROW_ENTRANCE_STRESS := 6
const LUXURY_JOY := 1.4

# パーツ：stress＝1歩ごとのストレス、room＝広い所として数える
const PARTS := {
	"path": {"name": "床", "stress": 0.35},
	"torch": {"name": "たいまつ", "stress": 0.1, "room": true},
	"lair": {"name": "魔物の巣", "stress": 0.2, "room": true},
	"spring": {"name": "回復の泉", "stress": 0.0, "room": true},
	"secret": {"name": "隠し扉", "stress": 0.35},
	"pit": {"name": "落とし穴", "stress": 0.35},
	"key": {"name": "鍵", "stress": 0.06, "room": true},
	"door": {"name": "鍵の扉", "stress": 0.3},
	"guard": {"name": "見張り", "stress": 0.2, "room": true},
	"bench": {"name": "休けい所", "stress": 0.0, "room": true},
	"decor": {"name": "かざり", "stress": 0.0, "room": true},
	"sign": {"name": "道しるべ", "stress": 0.2},
	"tunnel": {"name": "魔物の抜け道", "stress": 0.0},
	"trap": {"name": "ワナ", "stress": 2.0},
	"boss": {"name": "ボス", "stress": 0.3, "room": true},
	"treasure": {"name": "宝箱", "stress": 0.1, "room": true},
	"entrance": {"name": "入口", "stress": 0.0},
}
const KINDS := {"cave": {}, "tower": {"lit": true, "luxury": true}, "ruin": {}}

static func js_round(x: float) -> float:
	return floor(x + 0.5)

static func walkable(v: String) -> bool:
	return v != "" and v != "tunnel"

static func comfort(g: Array, cols: int, rows: int, kind: String, entrance_wide := false) -> Dictionary:
	var inside := func(i: int) -> bool: return i % GRID_W < cols and i / GRID_W < rows
	var lit: Array = []
	lit.resize(GRID_CELLS)
	lit.fill(false)
	if KINDS[kind].get("lit", false):
		lit.fill(true)
	else:
		for i in GRID_CELLS:
			if (g[i] == "torch" or g[i] == "entrance") and inside.call(i):
				_spread(lit, i, LIGHT_RANGE, cols, rows)
	var open := func(i: int) -> bool: return i >= 0 and i < GRID_CELLS and inside.call(i) and walkable(g[i])
	# 2×2 に広がった床
	var block := PackedByteArray()
	block.resize(GRID_CELLS)
	for y in range(0, rows - 1):
		for x in range(0, cols - 1):
			var i := y * GRID_W + x
			if open.call(i) and open.call(i + 1) and open.call(i + GRID_W) and open.call(i + GRID_W + 1):
				block[i] = 1
				block[i + 1] = 1
				block[i + GRID_W] = 1
				block[i + GRID_W + 1] = 1
	var noisy := _around(g, ["lair", "guard"], cols, rows)
	var water := _around(g, ["spring"], cols, rows)
	var decor := _around(g, ["decor"], cols, rows)
	var easy: Array = []
	easy.resize(GRID_CELLS)
	easy.fill(false)
	var blind: Array = []
	blind.resize(GRID_CELLS)
	blind.fill(false)
	var factors := {"wide": 0, "thin": 0, "cramped": 0, "corners": 0, "noisy": 0, "calm": 0}
	var stress: Array = []
	stress.resize(GRID_CELLS)
	for i in GRID_CELLS:
		var v: String = g[i]
		if not inside.call(i) or not walkable(v):
			stress[i] = null
			continue
		if v == "entrance":
			stress[i] = 0.0
			continue
		var wide_floor: bool = v == "path" and block[i] == 1
		var part: Dictionary = PARTS[v]
		var is_room: bool = part.get("room", false)
		var s: float = (ROOM_STRESS if wide_floor else float(part.stress)) + ((-LIT_REST if is_room or wide_floor else 0.0) if lit[i] else DARK_STRESS)
		var thin: bool = not is_room and v != "entrance"
		if thin:
			factors.thin += 1
			if block[i]:
				if not wide_floor:
					s -= WIDE_REST
				easy[i] = true
				factors.wide += 1
			elif _corner(i, open, cols):
				s += CORNER_STRESS
				factors.corners += 1
				blind[i] = true
		elif not block[i] and (v == "torch" or v == "treasure"):
			s += CRAMPED_STRESS
			factors.cramped += 1
		if noisy[i] and v != "lair" and v != "guard":
			s += NOISE_STRESS
			factors.noisy += 1
		if (water[i] and v != "spring") or (decor[i] and v != "decor"):
			s -= (WATER_REST if water[i] else 0.0) + (DECOR_REST if decor[i] else 0.0)
			factors.calm += 1
		stress[i] = js_round(s * 100) / 100
	return {"stress": stress, "lit": lit, "easy": easy, "blind": blind, "factors": factors,
		"entranceStress": 0.0 if entrance_wide else float(NARROW_ENTRANCE_STRESS),
		"joyFactor": LUXURY_JOY if KINDS[kind].get("luxury", false) else 1.0}

static func _spread(m: Array, i: int, range_: int, cols: int, rows: int) -> void:
	var x0 := i % GRID_W
	var y0 := i / GRID_W
	for y in range(y0 - range_, y0 + range_ + 1):
		for x in range(x0 - range_, x0 + range_ + 1):
			if x >= 0 and y >= 0 and x < cols and y < rows and absi(x - x0) + absi(y - y0) <= range_:
				m[y * GRID_W + x] = true

static func _around(g: Array, parts: Array, cols: int, rows: int) -> PackedByteArray:
	var m := PackedByteArray()
	m.resize(GRID_CELLS)
	for i in GRID_CELLS:
		if not parts.has(g[i]) or not (i % GRID_W < cols and i / GRID_W < rows):
			continue
		var x0 := i % GRID_W
		var y0 := i / GRID_W
		for y in range(y0 - NEAR_RANGE, y0 + NEAR_RANGE + 1):
			for x in range(x0 - NEAR_RANGE, x0 + NEAR_RANGE + 1):
				if x >= 0 and y >= 0 and x < cols and y < rows and absi(x - x0) + absi(y - y0) <= NEAR_RANGE:
					m[y * GRID_W + x] = 1
	return m

static func _corner(i: int, open: Callable, cols: int) -> bool:
	var x := i % GRID_W
	var l: bool = x > 0 and open.call(i - 1)
	var r: bool = x + 1 < cols and open.call(i + 1)
	var u: bool = open.call(i - GRID_W)
	var dn: bool = open.call(i + GRID_W)
	var n := int(l) + int(r) + int(u) + int(dn)
	return (l or r) and (u or dn) and n == 2

# 営業できない理由（なければ ""）。roomStats の problem と同じ順でしらべる
static func problem(g: Array, cols: int, rows: int) -> String:
	var open := func(i: int) -> bool: return i % GRID_W < cols and i / GRID_W < rows and walkable(g[i])
	var entrance := g.find("entrance")
	var in_area: bool = entrance >= 0 and open.call(entrance)
	var dist := PackedInt32Array()
	dist.resize(GRID_CELLS)
	dist.fill(-1)
	if in_area:
		var q: Array = [entrance]
		dist[entrance] = 0
		var k := 0
		while k < q.size():
			var c: int = q[k]
			var x := c % GRID_W
			for n in [c - 1 if x > 0 else -1, c + 1 if x < GRID_W - 1 else -1, c - GRID_W, c + GRID_W]:
				if n >= 0 and n < GRID_CELLS and open.call(n) and dist[n] < 0:
					dist[n] = dist[c] + 1
					q.append(n)
			k += 1
	var boss := -1
	var any_chest := false
	var chest_reach := false
	for i in GRID_CELLS:
		if g[i] == "boss" and boss < 0 and open.call(i):
			boss = i
		if g[i] == "treasure" and open.call(i):
			any_chest = true
			if dist[i] >= 0:
				chest_reach = true
	if not in_area:
		return "入口を置こう（使える広さのふち）"
	if boss < 0:
		return "ボスを置こう"
	if not any_chest:
		return "宝箱を置こう"
	if dist[boss] < 0:
		return "入口からボスまで道をつなげよう"
	if not chest_reach:
		return "入口から宝箱まで道をつなげよう"
	return ""
