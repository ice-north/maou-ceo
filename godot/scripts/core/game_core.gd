extends RefCounted
# 地図・魔物・月の流れ（game.js・experience.js・management.js の、画面をのぞいた部分の書き写し）。
# JS と同じく、ゲームの状態は1つ（GameCore.state）。関数名・状態の形・キーは JS と同じ。
# 画面を描く（render）・音・保存は、ここでは何もしない（画面を移すときにつなぐ）。
# tests/month_compare.gd が、JS で何か月も遊んだ記録を同じ順にくり返して、同じ状態になるかを確かめる。

const Rating = preload("res://scripts/core/company_rating.gd")
const Slack = preload("res://scripts/core/company_slack.gd")
const Core = preload("res://scripts/core/company_core.gd")
const Sim = preload("res://scripts/dungeon_sim.gd")
const WG = preload("res://scripts/core/world_gen.gd")
const M = preload("res://scripts/core/js_math.gd")

const WORLD_W := 5600
const WORLD_H := 3600
const CITY_COUNT := 12
const CITY_GAP := 240
const LAND_CELL := 8
const TRAVEL_STEP := 32
const RUIN_NAMES := ["古い砦", "忘れられた塔", "石の神殿", "朽ちた城", "霧の祭壇", "沈んだ神殿", "黒い城門"]
const TERRAIN := {
	"plains": {"name": "平地", "cost": 1.8, "visitors": 1.12, "danger": 1.2},
	"forest": {"name": "森", "cost": 0.92, "visitors": 0.86, "danger": 0.9},
	"mountain": {"name": "山地", "cost": 0.62, "visitors": 0.64, "danger": 0.72},
	"swamp": {"name": "湿地", "cost": 1.08, "visitors": 0.58, "danger": 0.76},
	"coast": {"name": "海岸", "cost": 1.15, "visitors": 0.95, "danger": 0.95},
}
# 雑魚の魔物（配置する消耗品）。研究「種類研究」で上から順にふえる
const MONSTERS := [
	{"id": "slime", "name": "スライム", "cost": 2, "power": 1},
	{"id": "rat", "name": "大ネズミ", "cost": 3, "power": 1.1},
	{"id": "bat", "name": "コウモリ", "cost": 4, "power": 1.25},
	{"id": "snake", "name": "ヘビ", "cost": 5, "power": 1.55},
	{"id": "spider", "name": "大グモ", "cost": 7, "power": 1.8},
	{"id": "zombie", "name": "ゾンビ", "cost": 9, "power": 2.1},
	{"id": "skeleton", "name": "スケルトン", "cost": 12, "power": 2.8},
	{"id": "ghost", "name": "ゴースト", "cost": 16, "power": 3.3},
	{"id": "gargoyle", "name": "ガーゴイル", "cost": 22, "power": 4.2},
]
const MAX_MONSTER_LEVEL := 5
# 街の名前の候補（ユーザー指示：種類をふやす）。種から まぜて、前から街の数だけ使う（cityNames）
const NAMES := ["アルディア", "ベリン", "カルミア", "ドルセン", "エルウッド", "ファルク", "グレンナ", "ハーヴィク", "イストラ", "ジュノ", "カルテン", "リス", "モルディア", "ネヴィス", "オルタ", "ヴァレン", "セリア", "ラグナ",
	"ローゼン", "ミストラ", "ザイラス", "フェルン", "オーベル", "フィオラ", "トリスタ", "ゼフィル", "ノルデン", "クレスタ", "ヘイム", "ルミナ", "アステル", "ガラード",
	"エスカ", "ヴィント", "マーレ", "ティルナ", "コルヴァ", "ラザン", "ウィンデル", "ペルカ", "ソルム", "ガルナ", "エリオン", "サルヴァ", "メリダ", "オルネ", "キルシュ", "ダリア"]

# 街の名前を種で まぜる（地図の形の乱数とは別の流れなので、名前をふやしても地図は変わらない）
static func cityNames(seed: int) -> Array:
	var rng := mulberry32(seed ^ 0x5bd1e995)
	var out: Array = NAMES.duplicate()
	for i in range(out.size() - 1, 0, -1):
		var j := int(floor(_rand(rng) * (i + 1)))
		var t = out[i]
		out[i] = out[j]
		out[j] = t
	return out

static var state: Dictionary = {}
# 月の精算のあいだだけ使う：月はじめに決めた代わりのボス（店のid→standIn）と、今月けがをした人のid
static var _month_covers := {}
static var _hurt_now := {}

# 代わりのボス。月の精算中は月はじめに決めたものを使う（前の店の精算で けがが治っても入れかわらない）
static func coverFor(d: Dictionary):
	if _month_covers.has(d.id):
		return _month_covers[d.id]
	return Core.standIn(state, d)

# ===== 小さな道具 =====
static func js_round(x: float) -> float:
	return floor(x + 0.5)

static func js_str(v) -> String:
	return Core.js_str(v)

static func mulberry32(seed: int) -> Callable:
	var r := WG.Rand.new(seed)
	return func() -> float: return r.next()

static func distance(a, b) -> float:
	return M.js_hypot(float(a.x) - float(b.x), float(a.y) - float(b.y))

static func pointInPolygon(point, polygon: Array) -> bool:
	var inside := false
	var px: float = point.x
	var py: float = point.y
	var j := polygon.size() - 1
	for i in polygon.size():
		var xi: float = polygon[i].x
		var yi: float = polygon[i].y
		var xj: float = polygon[j].x
		var yj: float = polygon[j].y
		if (yi > py) != (yj > py) and px < ((xj - xi) * (py - yi)) / (yj - yi) + xi:
			inside = not inside
		j = i
	return inside

static func polygonArea(points: Array) -> float:
	return absf(WG.area(points))

static func _rand(rng: Callable) -> float:
	return rng.call()

# 陸地の中で、ふちから離れた点をえらぶ（rng は乱数）
static func randomPointOn(land: Array, rng: Callable, test: Callable, tries := 300):
	var x0 := INF
	var x1 := -INF
	var y0 := INF
	var y1 := -INF
	for p in land:
		x0 = minf(x0, p.x)
		x1 = maxf(x1, p.x)
		y0 = minf(y0, p.y)
		y1 = maxf(y1, p.y)
	for t in tries:
		var px := js_round(x0 + _rand(rng) * (x1 - x0))
		var py := js_round(y0 + _rand(rng) * (y1 - y0))
		var p := {"x": px, "y": py}
		if pointInPolygon(p, land) and test.call(p):
			return p
	return null

# 最初の土地（はじめから見えている、世界のまん中）。外の土地は雲の下で、openFrontier で開く
const HOME_CITIES := 8
const OUTER_CITIES := 14
const HOME_RESOURCES := 20
const OUTER_RESOURCES := 28
const HOME_RUINS := 3
const OUTER_RUINS := 4

static func homeRect() -> Rect2:
	return WG.home(WORLD_W, WORLD_H)

static func inHome(p) -> bool:
	return homeRect().has_point(Vector2(p.x, p.y))

# 建てたり移したりしてよい所（外の土地は、開くまで雲の下）
static func inOpenLand(p) -> bool:
	return p != null and (Core.truthy(state.map.get("open")) or inHome(p))

# テスト用：外の土地を、また雲の下にもどす（openFrontier の逆）。外の土地に店・鉱山・まねっこがあるときは、もどさない。
# その月は雲のまま。次の月をしめたとき、称号が届いていれば もう一度 会話 frontier から開く
static func closeFrontier() -> Dictionary:
	var m: Dictionary = state.map
	if not Core.truthy(m.get("open")):
		return {"ok": false, "message": "外の土地は、もう雲の下です。"}
	if (state.dungeons + state.mines + state.farms + state.pharmacies + state.copycats).any(func(f): return not inHome(f)):
		return {"ok": false, "message": "外の土地に ダンジョン・鉱山・まねっこダンジョンが あるので、雲でかくせません。"}
	var outer := func(x) -> bool: return Core.truthy(x.get("outer"))
	var home := func(x) -> bool: return not Core.truthy(x.get("outer"))
	m.outer = {"cities": m.cities.filter(outer), "resources": m.resources.filter(outer), "ruins": m.ruins.filter(outer)}
	m.cities = m.cities.filter(home)
	m.resources = m.resources.filter(home)
	m.ruins = m.ruins.filter(home)
	m.open = false
	return {"ok": true, "message": "外の土地を、雲でかくしました。"}

# ===== 新しい世界を、タイトルのあいだに裏で作っておく =====
# 世界づくりは数秒かかり、「新しく始める」を押してから作ると画面が止まる。
# 陸の方眼など 共有の表も使うので、作っている間は ほかの所で地図の計算をしない（はじめに joinWorld を呼ぶ）
static var _world_thread: Thread = null
static var _world := {}  # できあがった世界 {seed, map, travel}。1回使ったら空にする

static func randomSeed() -> int:
	return int(Time.get_unix_time_from_system() * 1000) % 1000000

static func prepareWorld() -> void:
	if _world_thread != null or not _world.is_empty():
		return
	_world_thread = Thread.new()
	_world_thread.start(_make_world.bind(randomSeed()))

static func _make_world(seed: int) -> Dictionary:
	var map := generateMap(seed)
	if WG.stop:
		return {}
	return {"seed": seed, "map": map, "travel": _build_travel(map)}

static func worldBusy() -> bool:
	return _world_thread != null and _world_thread.is_alive()

static func joinWorld() -> void:
	if _world_thread != null:
		_world = _world_thread.wait_to_finish()
		_world_thread = null

# つづきから遊ぶとき：作りかけの世界は すてる
static func dropWorld() -> void:
	WG.stop = true
	joinWorld()
	WG.stop = false

# 新しいゲームの種。作っておいた世界があれば、その種
static func newSeed() -> int:
	joinWorld()
	return _world.seed if not _world.is_empty() else randomSeed()

static func _take_map(seed: int) -> Dictionary:
	joinWorld()
	if _world.is_empty() or _world.seed != seed:
		return generateMap(seed)
	var map: Dictionary = _world.map
	_travel_map = map
	_travel = _world.travel
	_world = {}
	return map

static func generateMap(seed: int) -> Dictionary:
	var rng := mulberry32(seed)
	WG.use_shape(seed, WG.SHAPE)
	var lands := WG.lands(seed, WORLD_W, WORLD_H)
	if WG.stop:
		return {}
	var hr := homeRect()
	var hx := hr.position.x
	var hy := hr.position.y
	var terrain := func(p) -> String: return terrainAt(p.x, p.y, lands, seed)
	var in_home := func(p) -> bool: return hr.has_point(Vector2(p.x, p.y))
	# 街を置けるのは、山と湿地のほか、それぞれの土地のふちから少し内がわ
	var city := func(p) -> bool:
		if ["mountain", "swamp"].has(terrain.call(p)):
			return false
		if in_home.call(p):
			return p.x > hx + 90 and p.x < hx + WG.HOME_W - 140 and p.y > hy + 80 and p.y < hy + WG.HOME_H - 80
		return p.x > 90 and p.x < WORLD_W - 140 and p.y > 80 and p.y < WORLD_H - 80
	var cities: Array = []
	var names := cityNames(seed)
	var add_city := func(p, capital: bool, outer: bool) -> void:
		var size: float = 95 + js_round(_rand(rng) * 18) if capital else 35 + js_round(_rand(rng) * 44)
		var c := {"id": "city-%d" % (cities.size() + 1), "name": names[cities.size()], "x": js_round(p.x), "y": js_round(p.y), "size": size, "capital": capital}
		if outer:
			c.outer = true
		cities.append(c)
	var spaced := func(gap: float) -> Callable:
		return func(p) -> bool:
			if not city.call(p):
				return false
			for c in cities:
				if distance(c, p) < gap:
					return false
			return true
	var big_all: Array = lands.filter(func(land): return polygonArea(land) > 30000)
	# 土地ごとに街を置く：最初の土地は首都2つ、外の土地も首都2つ
	for outer in [false, true]:
		var big: Array = big_all.filter(func(land): return in_home.call(land[0]) != outer)
		var capitals := 2
		var goal := cities.size() + (OUTER_CITIES if outer else HOME_CITIES)
		var inland := func(p) -> bool:
			if not (spaced.call(220).call(p) and seaDistance(p.x, p.y, lands) > 90):
				return false
			return outer or (p.x > hx + 220 and p.x < hx + WG.HOME_W - 320)
		# 首都は大きい土地に1つずつ。土地が首都の数より少ない（最初の土地は陸つづき）ときは、いちばん大きい土地に はなして置く
		for k in (capitals if not big.is_empty() else 0):
			var land: Array = big[mini(k, big.size() - 1)]
			var p = randomPointOn(land, rng, inland)
			if p == null:
				p = randomPointOn(land, rng, spaced.call(220))
			if p != null:
				add_city.call(p, true, outer)
		for land in big.slice(capitals):
			var p = randomPointOn(land, rng, spaced.call(220))
			if p != null:
				add_city.call(p, false, outer)
		# 最初の土地は陸つづきなので、もとの大陸（world_gen の大陸の丸）ごとに、まん中あたりに街を1つは置く（首都のない所に）
		if not outer and not big.is_empty():
			for b in WG.plan(seed, WORLD_W, WORLD_H).blobs.filter(func(x): return x.get("home", false) and x.weight >= 1):
				var near_b := func(q) -> bool: return M.js_hypot(q.x - b.x, q.y - b.y) < minf(b.rx, b.ry) * 0.7
				if cities.any(func(c): return not c.get("outer", false) and near_b.call(c)):
					continue
				var land: Array = big[0]
				for l in big:
					if pointInPolygon({"x": b.x, "y": b.y}, l):
						land = l
				var p = randomPointOn(land, rng, func(q): return near_b.call(q) and spaced.call(220).call(q))
				if p != null:
					add_city.call(p, false, outer)
		var weights: Array = big.map(func(l): return polygonArea(l))
		var total := 0.0
		for w in weights:
			total += w
		var attempts := 0
		while not big.is_empty() and cities.size() < goal and attempts < 600:
			var pick: float = _rand(rng) * total
			var land: Array = big[0]
			for i in big.size():
				pick -= weights[i]
				if pick <= 0:
					land = big[i]
					break
			var p = randomPointOn(land, rng, spaced.call(CITY_GAP), 20)
			if p != null:
				add_city.call(p, false, outer)
			attempts += 1

	var resources: Array = []
	for outer in [false, true]:
		var goal := resources.size() + (OUTER_RESOURCES if outer else HOME_RESOURCES)
		var attempts := 0
		while resources.size() < goal and attempts < 1400:
			attempts += 1
			var p := {"x": 60 + _rand(rng) * (WORLD_W - 120), "y": 60 + _rand(rng) * (WORLD_H - 120)}
			if not outer:
				p = {"x": hx + 60 + _rand(rng) * (WG.HOME_W - 120), "y": hy + 60 + _rand(rng) * (WG.HOME_H - 120)}
			if in_home.call(p) == outer or not isLand(p, lands):
				continue
			if resources.any(func(r): return distance(r, p) < 70) or cities.any(func(c): return distance(c, p) < 40):
				continue
			var id := "resource-%d" % (resources.size() + 1)
			var kind := "ore" if terrain.call(p) == "mountain" or _rand(rng) > 0.42 else "mana"
			var res := {"id": id, "x": js_round(p.x), "y": js_round(p.y), "type": kind, "power": 12 + js_round(_rand(rng) * 28)}
			if outer:
				res.outer = true
			resources.append(res)

	# 廃墟：昔の砦や塔。街のある陸地に数か所だけ
	var ruins: Array = []
	var city_lands: Array = lands.filter(func(land): return cities.any(func(c): return pointInPolygon(c, land)))
	for outer in [false, true]:
		var goal := ruins.size() + (OUTER_RUINS if outer else HOME_RUINS)
		var attempts := 0
		while ruins.size() < goal and attempts < 1400:
			attempts += 1
			var p := {"x": 80 + _rand(rng) * (WORLD_W - 160), "y": 80 + _rand(rng) * (WORLD_H - 160)}
			if not outer:
				p = {"x": hx + 80 + _rand(rng) * (WG.HOME_W - 160), "y": hy + 80 + _rand(rng) * (WG.HOME_H - 160)}
			if in_home.call(p) == outer or not city_lands.any(func(land): return pointInPolygon(p, land)) or seaDistance(p.x, p.y, lands) < 40:
				continue
			var near := INF
			for c in cities:
				near = minf(near, distance(c, p))
			if near < 80 or near > 220:
				continue
			if ruins.any(func(r): return distance(r, p) < 260) or resources.any(func(r): return distance(r, p) < 40):
				continue
			var ruin := {"id": "ruin-%d" % (ruins.size() + 1), "name": RUIN_NAMES[ruins.size()], "x": js_round(p.x), "y": js_round(p.y), "size": 2 if _rand(rng) < 0.35 else 1}
			if outer:
				ruin.outer = true
			ruins.append(ruin)

	# 地形のしるし
	var marks: Array = []
	var busy: Array = cities + resources + ruins
	var chances := {"mountain": 0.55, "forest": 0.75, "swamp": 0.3, "coast": 0.08, "plains": 0.12}
	var gy := 24
	while gy < WORLD_H and not WG.stop:
		var gx := 24
		while gx < WORLD_W:
			var p := {"x": gx + (_rand(rng) - 0.5) * 20, "y": gy + (_rand(rng) - 0.5) * 20}
			gx += 26
			if not isLand(p, lands):
				continue
			var t: String = terrain.call(p)
			if _rand(rng) > chances[t]:
				continue
			if busy.any(func(b): return distance(b, p) < 34):
				continue
			var rocky := (t == "plains" or t == "forest") and WG.ridge(p.x, p.y, seed) > 0.62
			var kind := "mountain" if rocky else "forest" if t == "plains" else t
			var scale: float
			if rocky:
				scale = 0.42 + _rand(rng) * 0.18
			elif kind == "mountain":
				scale = 0.8 + WG.ridge(p.x, p.y, seed) * 0.8 + _rand(rng) * 0.25
			else:
				scale = 0.65 + _rand(rng) * 0.5
			marks.append({"x": js_round(p.x), "y": js_round(p.y), "terrain": kind, "scale": js_round(scale * 100) / 100})
		gy += 26
	# 外の土地の街・資源・廃墟は、開くまで outer にしまっておく（地図にも出ず、客も来ない）
	var shown := func(x) -> bool: return not Core.truthy(x.get("outer"))
	var hidden := func(x) -> bool: return Core.truthy(x.get("outer"))
	return {"seed": seed, "shape": WG.SHAPE, "lands": lands, "cities": cities.filter(shown), "resources": resources.filter(shown), "terrainMarks": marks, "ruins": ruins.filter(shown),
		"open": false, "outer": {"cities": cities.filter(hidden), "resources": resources.filter(hidden), "ruins": ruins.filter(hidden)}}

# まだダンジョンにしていない廃墟のうち、点の近くにあるもの
static func ruinNear(point, range_ := 50.0):
	if point == null:
		return null
	var used := {}
	for d in state.dungeons:
		used[d.ruinId] = true
	var best = null
	var best_d := INF
	for r in state.map.ruins:
		if used.has(r.id):
			continue
		var dd := distance(r, point)
		if dd <= range_ and dd < best_d:
			best = r
			best_d = dd
	return best

# 陸かどうかを速く答えるための方眼（陸の配列ごとに作って覚えておく）
static var _raster_lands: Array = []
static var _raster := {}
static func landRaster(lands: Array) -> Dictionary:
	if is_same(lands, _raster_lands) and not _raster.is_empty():
		return _raster
	var cols := int(ceil(float(WORLD_W) / LAND_CELL)) + 1
	var rows := int(ceil(float(WORLD_H) / LAND_CELL)) + 1
	var cell := PackedInt32Array()
	cell.resize(cols * rows)
	cell.fill(0)
	for k in lands.size():
		var land: Array = lands[k]
		for r in rows:
			var y := (r + 0.5) * LAND_CELL
			var xs: Array = []
			var j := land.size() - 1
			for i in land.size():
				var a: Dictionary = land[i]
				var b: Dictionary = land[j]
				if (a.y > y) != (b.y > y):
					xs.append(a.x + ((y - a.y) * (b.x - a.x)) / (b.y - a.y))
				j = i
			xs.sort()
			var n := 0
			while n + 1 < xs.size():
				var c := maxi(0, int(ceil(xs[n] / LAND_CELL - 0.5)))
				while c < cols and (c + 0.5) * LAND_CELL < xs[n + 1]:
					cell[r * cols + c] = k + 1
					c += 1
				n += 2
	# 海岸のマス（-1）には、どの陸の海岸か（owner：陸の番号+1、2つ以上の陸が近いときは -1）も残す。
	# あとで点をくわしく調べるとき、その陸の形だけを見ればよい
	var owner := PackedInt32Array()
	owner.resize(cols * rows)
	owner.fill(0)
	for k in lands.size():
		var land: Array = lands[k]
		var j: int = land.size() - 1
		for i in land.size():
			var a: Dictionary = land[j]
			var b: Dictionary = land[i]
			var steps := maxi(1, int(ceil(distance(a, b) / 2)))
			for s in steps + 1:
				var c := int(floor((a.x + ((b.x - a.x) * s) / steps) / LAND_CELL))
				var r := int(floor((a.y + ((b.y - a.y) * s) / steps) / LAND_CELL))
				for dr in [-1, 0, 1]:
					for dc in [-1, 0, 1]:
						var rr: int = r + dr
						var cc: int = c + dc
						if rr >= 0 and rr < rows and cc >= 0 and cc < cols:
							cell[rr * cols + cc] = -1
							var o := owner[rr * cols + cc]
							owner[rr * cols + cc] = k + 1 if o == 0 or o == k + 1 else -1
			j = i
	# 海までのきょり（マスの中心から。chamfer 法）
	var dist := PackedFloat32Array()
	dist.resize(cols * rows)
	for i in dist.size():
		dist[i] = 0.0 if cell[i] == 0 else (LAND_CELL / 2.0 if cell[i] < 0 else 1e9)
	var D := float(LAND_CELL)
	var DD := LAND_CELL * sqrt(2.0)
	for r in rows:
		for c in cols:
			var i := r * cols + c
			if c > 0:
				dist[i] = minf(dist[i], dist[i - 1] + D)
			if r > 0:
				dist[i] = minf(dist[i], dist[i - cols] + D)
				if c > 0:
					dist[i] = minf(dist[i], dist[i - cols - 1] + DD)
				if c < cols - 1:
					dist[i] = minf(dist[i], dist[i - cols + 1] + DD)
	for r in range(rows - 1, -1, -1):
		for c in range(cols - 1, -1, -1):
			var i := r * cols + c
			if c < cols - 1:
				dist[i] = minf(dist[i], dist[i + 1] + D)
			if r < rows - 1:
				dist[i] = minf(dist[i], dist[i + cols] + D)
				if c < cols - 1:
					dist[i] = minf(dist[i], dist[i + cols + 1] + DD)
				if c > 0:
					dist[i] = minf(dist[i], dist[i + cols - 1] + DD)
	_raster_lands = lands
	_raster = {"cols": cols, "rows": rows, "cell": cell, "dist": dist, "owner": owner}
	return _raster

static func _lands(lands):
	return state.map.lands if lands == null else lands

# 点がのっている陸の番号（海なら -1）
static func landIndexAt(point, lands = null) -> int:
	lands = _lands(lands)
	var px: float = point.x
	var py: float = point.y
	if not (px >= 0 and py >= 0 and px < WORLD_W and py < WORLD_H):
		for k in lands.size():
			if pointInPolygon(point, lands[k]):
				return k
		return -1
	var raster := landRaster(lands)
	var idx: int = int(floor(py / LAND_CELL)) * raster.cols + int(floor(px / LAND_CELL))
	var v: int = raster.cell[idx]
	if v >= 0:
		return v - 1
	var o: int = raster.owner[idx]
	if o > 0:
		return o - 1 if pointInPolygon(point, lands[o - 1]) else -1
	for k in lands.size():
		if pointInPolygon(point, lands[k]):
			return k
	return -1

static func isLand(point, lands = null) -> bool:
	return landIndexAt(point, lands) >= 0

# 海までのおよそのきょり
static func seaDistance(x: float, y: float, lands = null) -> float:
	var raster := landRaster(_lands(lands))
	var c := clampi(int(floor(x / LAND_CELL)), 0, raster.cols - 1)
	var r := clampi(int(floor(y / LAND_CELL)), 0, raster.rows - 1)
	return raster.dist[r * raster.cols + c]

static func terrainAt(x: float, y: float, lands = null, seed = null) -> String:
	lands = _lands(lands)
	var sd: int = state.seed if seed == null else seed
	if not isLand({"x": x, "y": y}, lands):
		return "sea"
	if seaDistance(x, y, lands) < 32:
		return "coast"
	return WG.landTerrain(x, y, sd, WORLD_W, WORLD_H)

const POP_FACTOR := {"plains": 1.12, "coast": 0.96, "forest": 0.56, "mountain": 0.24, "swamp": 0.3, "sea": 0}
static func populationAt(x: float, y: float) -> float:
	if not isLand({"x": x, "y": y}):
		return 0
	var value := 0.0
	for city in state.map.cities:
		var d := M.js_hypot(city.x - x, city.y - y)
		value += city.size * M.js_exp(-(d * d) / (2 * 145 * 145))
	return js_round(value * POP_FACTOR[terrainAt(x, y)])

static func nearestCity(x: float, y: float):
	var best = null
	for city in state.map.cities:
		var d := M.js_hypot(city.x - x, city.y - y)
		if best == null or d < best.d:
			best = {"city": city, "d": d}
	return best

# ===== 街から陸の道（32マスの方眼をたどる） =====
static var _travel_map = null
static var _travel := {}
static func landSegment(a, b, lands = null) -> bool:
	var steps := maxi(1, int(ceil(distance(a, b) / 6)))
	for i in steps + 1:
		if not isLand({"x": a.x + (b.x - a.x) * i / steps, "y": a.y + (b.y - a.y) * i / steps}, lands):
			return false
	return true

static func travelGrid() -> Dictionary:
	if _travel_map != null and is_same(_travel_map, state.map):
		# 外の土地が開いて街がふえたら、街からの道を作り直す
		if _travel.get("cityCount", -1) != state.map.cities.size():
			_travel.cityNodes = null
			_travel.routes = {}
			_travel.cityCount = state.map.cities.size()
		return _travel
	_travel_map = state.map
	_travel = _build_travel(state.map)
	return _travel

static func _build_travel(map: Dictionary) -> Dictionary:
	var width := int(ceil(float(WORLD_W) / TRAVEL_STEP))
	var height := int(ceil(float(WORLD_H) / TRAVEL_STEP))
	var points: Array = []
	for i in width * height:
		points.append({"x": (i % width) * TRAVEL_STEP + 16, "y": (i / width) * TRAVEL_STEP + 16})
	var land: Array = []
	for p in points:
		land.append(p.x < WORLD_W and p.y < WORLD_H and isLand(p, map.lands))
	var edges: Array = []
	for i in points.size():
		var list: Array = []
		if land[i]:
			for n in [-1, 1, -width, width]:
				var j: int = i + n
				if j >= 0 and j < points.size() and land[j] and distance(points[i], points[j]) <= TRAVEL_STEP + 1 and landSegment(points[i], points[j], map.lands):
					list.append(j)
		edges.append(list)
	return {"width": width, "height": height, "points": points, "land": land, "edges": edges, "trees": {}, "routes": {}, "cityNodes": null, "cityCount": map.cities.size()}

static func attachToGrid(point, grid: Dictionary) -> int:
	var col := int(floor(point.x / TRAVEL_STEP))
	var row := int(floor(point.y / TRAVEL_STEP))
	var candidates: Array = []
	for dy in range(-2, 3):
		for dx in range(-2, 3):
			var x := col + dx
			var y := row + dy
			var i: int = y * grid.width + x
			if x >= 0 and x < grid.width and y >= 0 and y < grid.height and grid.land[i]:
				candidates.append(i)
	var dist := {}
	for i in candidates:
		dist[i] = distance(point, grid.points[i])
	# JS の sort はならびを保つので、同じきょりなら前の順のまま
	var order: Array = range(candidates.size())
	order.sort_custom(func(a, b):
		var da: float = dist[candidates[a]]
		var db: float = dist[candidates[b]]
		return da < db if da != db else a < b)
	for k in order:
		if landSegment(point, grid.points[candidates[k]]):
			return candidates[k]
	return -1

static func cityAccess(x: float, y: float):
	var target := {"x": x, "y": y}
	if not isLand(target):
		return null
	var grid := travelGrid()
	var goal := attachToGrid(target, grid)
	if goal < 0:
		return null
	var key := "%s|%s" % [js_str(x), js_str(y)]
	if grid.routes.has(key):
		return grid.routes[key]
	if not grid.trees.has(goal):
		var parent := PackedInt32Array()
		parent.resize(grid.points.size())
		parent.fill(-1)
		parent[goal] = goal
		var queue := [goal]
		var cursor := 0
		while cursor < queue.size():
			for nx in grid.edges[queue[cursor]]:
				if parent[nx] < 0:
					parent[nx] = queue[cursor]
					queue.append(nx)
			cursor += 1
		if grid.trees.size() >= 64:
			grid.trees.clear()
		grid.trees[goal] = parent
	var parent: PackedInt32Array = grid.trees[goal]
	var best = null
	if grid.cityNodes == null:
		grid.cityNodes = state.map.cities.map(func(c): return {"city": c, "start": attachToGrid(c, grid)})
	for node in grid.cityNodes:
		var start: int = node.start
		if start < 0 or parent[start] < 0:
			continue
		var raw: Array = [{"x": node.city.x, "y": node.city.y}]
		var i := start
		while true:
			raw.append(grid.points[i])
			if i == goal:
				break
			i = parent[i]
		raw.append(target)
		var points: Array = [raw[0]]
		var a := 0
		while a < raw.size() - 1:
			var b := raw.size() - 1
			while b > a + 1 and not landSegment(raw[a], raw[b]):
				b -= 1
			points.append(raw[b])
			a = b
		var d := 0.0
		for k in range(1, points.size()):
			d += distance(points[k - 1], points[k])
		if best == null or d < best.d:
			best = {"city": node.city, "d": d, "points": points}
	if grid.routes.size() >= 512:
		grid.routes.clear()
	grid.routes[key] = best
	return best

# ===== 立地の目安（建てる場所をえらぶとき） =====
# 街からの道のり d（cityAccess の d）で、場所のよさを5つに分ける。
#   145 より近い：討伐される危険が高い／220 より近い：人間の警戒が毎月ふえる（threatInfo の near）
#   340 まで：お客が来て、警戒もふえない／480 まで：お客が少なめ（dungeonDemand の access）／それより遠い・道がない：ほとんど来ない
const SITE_NEAR := 145.0
const SITE_WATCH := 220.0
const SITE_GOOD := 340.0
const SITE_FAR := 480.0
static func siteGrade(d) -> String:
	if d == null:
		return "none"
	var v: float = d
	if v < SITE_NEAR:
		return "near"
	if v < SITE_WATCH:
		return "watch"
	if v <= SITE_GOOD:
		return "good"
	if v <= SITE_FAR:
		return "far"
	return "none"

static func siteGradeText(grade: String, has_road: bool) -> String:
	match grade:
		"near":
			return "× 街に近すぎ：人間の警戒が毎月増え、討伐隊が来やすい"
		"watch":
			return "△ 少し近い：人間の警戒が毎月少し増える"
		"good":
			return "◎ ちょうどよい：冒険者が来て、人間に目をつけられにくい"
		"far":
			return "△ 遠い：冒険者が少なめ"
	return "× 遠すぎ：冒険者がほとんど来ない" if has_road else "× 街から陸の道がない：冒険者が来ない"

# 地図に色で出すための、道の網の点ごとの「いちばん近い街までの道のり」（ななめにも進む。cityAccess より少し粗い目安）。
# 地図と街の数が同じあいだは作り直さない（保存しない）
static var _site_field_map = null
static var _site_field: Dictionary = {}
static func siteField() -> Dictionary:
	var grid := travelGrid()
	if _site_field_map != null and is_same(_site_field_map, state.map) and _site_field.get("cityCount", -1) == state.map.cities.size():
		return _site_field
	var n: int = grid.points.size()
	var w: int = grid.width
	var dist := PackedFloat64Array()
	dist.resize(n)
	dist.fill(INF)
	var heap: Array = []  # [道のり, 点] の小さい順の山
	var push := func(item: Array) -> void:
		heap.append(item)
		var i := heap.size() - 1
		while i > 0:
			var up := (i - 1) / 2
			if heap[up][0] < item[0] or (heap[up][0] == item[0] and heap[up][1] <= item[1]):
				break
			heap[i] = heap[up]
			i = up
		heap[i] = item
	var pop := func() -> Array:
		var top: Array = heap[0]
		var last: Array = heap.pop_back()
		if heap.size() > 0:
			var i := 0
			while true:
				var l := i * 2 + 1
				if l >= heap.size():
					break
				var c := l
				if l + 1 < heap.size() and (heap[l + 1][0] < heap[l][0] or (heap[l + 1][0] == heap[l][0] and heap[l + 1][1] < heap[l][1])):
					c = l + 1
				if last[0] < heap[c][0] or (last[0] == heap[c][0] and last[1] <= heap[c][1]):
					break
				heap[i] = heap[c]
				i = c
			heap[i] = last
		return top
	for c in state.map.cities:
		var start := attachToGrid(c, grid)
		if start < 0:
			continue
		var d0: float = distance(c, grid.points[start])
		if d0 < dist[start]:
			dist[start] = d0
			push.call([d0, start])
	var diag := TRAVEL_STEP * sqrt(2.0)
	while heap.size() > 0:
		var top: Array = pop.call()
		var here: int = top[1]
		var dh: float = top[0]
		if dh > dist[here]:
			continue
		var next: Array = []
		for j in grid.edges[here]:
			next.append([j, float(TRAVEL_STEP)])
		# ななめ：となりの2つを通って行けるときだけ
		for a in grid.edges[here]:
			for b in grid.edges[a]:
				if b != here and absi(b % w - here % w) == 1 and absi(b / w - here / w) == 1:
					next.append([b, diag])
		for e in next:
			var to: int = e[0]
			var nd: float = dh + float(e[1])
			if nd < dist[to]:
				dist[to] = nd
				push.call([nd, to])
	# 網の上の道のりは、cityAccess（まっすぐ行ける所は近道する）より 20 ほど長く出るので、その分を引く
	for i in n:
		if not is_inf(dist[i]):
			dist[i] = maxf(0, dist[i] - 20)
	_site_field_map = state.map
	_site_field = {"width": w, "height": grid.height, "dist": dist, "cityCount": state.map.cities.size()}
	return _site_field

# ===== 街の種類と客層（数字は仮。tools/siting-report.md で測る） =====
# 種類は地図から決まる（セーブしない）。首都＝城下町、海ぞい＝港町、山の近く＝鉱山の町。
# 残りの街から、最初の土地と外の土地それぞれに 魔法の町・神殿の町を1つずつ。ほかは村。
# jobs＝職業ごとのなりやすさの倍率、chance＝職業がつく見こみの倍率
const CITY_KINDS := {
	"castle": {"name": "城下町", "jobs": {"warrior": 3.0}, "chance": 1.0, "more": "戦士", "art": "town", "about": ["石の城門と、よろい屋のならぶ街。\n朝から けいこの 声がひびく。", "武具職人と 兵士の街。\n酒場では、力じまんが たえない。"]},
	"port": {"name": "港町", "jobs": {"thief": 3.0}, "chance": 1.0, "more": "シーフ", "art": "night", "about": ["入り江に明かりがともる 港の町。\n船乗りは、宝のうわさに 耳がはやい。", "夜も船が出入りする 港の町。\n身軽で、ぬけめのない 人が多い。"]},
	"magic": {"name": "魔法の町", "jobs": {"mage": 3.0}, "chance": 1.0, "more": "魔法使い", "art": "forest", "about": ["森の奥、青い灯の先にある 町。\n古い本と、薬草のにおいがする。", "魔法使いたちが 静かにくらす町。\n夜の森に、呪文の灯が うかぶ。"]},
	"temple": {"name": "神殿の町", "jobs": {"priest": 3.0}, "chance": 1.0, "more": "僧侶", "art": "ruins", "about": ["古い祭だんを 守りつづける町。\n旅の無事を いのる人が集まる。", "天井から光がさす 神殿の町。\nけが人の手当てなら、ここが一番。"]},
	"mine": {"name": "鉱山の町", "jobs": {"warrior": 2.0}, "chance": 0.75, "more": "戦士とノーマル", "art": "cave", "about": ["水晶の光る 坑道のそばの町。\n力じまんの 鉱夫がくらす。"]},
	"village": {"name": "村", "jobs": {}, "chance": 0.5, "more": "ノーマル", "art": "town", "about": ["旅人が ひと休みしていく村。\nだれとでも、すぐ仲よくなる。", "畑仕事のあとに、冒険の話をする村。\n初めて剣を持つ 若者も多い。"]},
}
const PORT_SEA := 50.0
const MINE_RADIUS := 150.0
const MINE_SHARE := 0.25
static var _kind_map = null
# 測る道具（tools/siting_report.gd --no-bias）でくらべるときだけ true
static var cityBiasOff := false
static var _kinds: Dictionary = {}

# 街の id → 種類
static func cityKinds() -> Dictionary:
	if _kind_map != null and is_same(_kind_map, state.map) and _kinds.get("_count", -1) == state.map.cities.size():
		return _kinds
	var out := {"_count": state.map.cities.size()}
	var lands = state.map.get("lands")
	var free := {false: [], true: []}
	var spare := {false: [], true: []}
	for i in state.map.cities.size():
		var c: Dictionary = state.map.cities[i]
		var outer := bool(c.get("outer", false))
		var kind := ""
		if c.get("capital"):
			kind = "castle"
		elif seaDistance(c.x, c.y, lands) < PORT_SEA:
			kind = "port"
		else:
			var hills := 0
			for k in 16:
				var a := k * TAU / 16
				var t := terrainAt(c.x + M.js_cos(a) * MINE_RADIUS, c.y + M.js_sin(a) * MINE_RADIUS, lands)
				if t == "mountain":
					hills += 1
			if hills >= int(ceil(16 * MINE_SHARE)):
				kind = "mine"
		out[str(c.id)] = kind if kind != "" else "village"
		if kind == "":
			free[outer].append(i)
		elif kind != "castle":
			spare[outer].append(i)
	# 魔法の町と神殿の町：残りの街から種と順番で決める（足りなければ港町・鉱山の町から）
	var rng := mulberry32(int(state.seed) ^ 0x5bd1e995)
	for outer in [false, true]:
		var pool: Array = []
		for list in [free[outer], spare[outer]]:
			var keyed: Array = list.map(func(i): return [_rand(rng), i])
			keyed.sort_custom(func(a, b): return a[0] < b[0] if a[0] != b[0] else a[1] < b[1])
			pool.append_array(keyed.map(func(e): return e[1]))
		for k in mini(2, pool.size()):
			out[str(state.map.cities[pool[k]].id)] = "magic" if k == 0 else "temple"
	_kind_map = state.map
	_kinds = out
	return out

static func cityKind(city) -> String:
	if city == null:
		return ""
	return str(cityKinds().get(str(city.id), "village"))

# 街の紹介（2行）。同じ種類の街でも、街ごとに決まった文
static func cityAbout(city) -> String:
	if Core.truthy(city.get("capital")):
		return "王さまの城がある、いちばん大きな街。\n腕ききがそろい、見回りもきびしい。"
	var list: Array = CITY_KINDS[cityKind(city)].about
	return list[Core.hashText(str(city.id)) % list.size()]

static func cityKindName(city) -> String:
	var k := cityKind(city)
	return str(CITY_KINDS[k].name) if CITY_KINDS.has(k) else ""

# 「客層：○○が多い」（街がなければ空）
static func crowdText(city) -> String:
	var k := cityKind(city)
	if not CITY_KINDS.has(k):
		return ""
	return "冒険者：%sが多い" % CITY_KINDS[k].more

# シミュレーションへわたす、立地の客層
static func jobBias(d: Dictionary) -> Dictionary:
	if cityBiasOff:
		return {}
	var route = cityAccess(d.x, d.y)
	if route == null:
		return {}
	var k := cityKind(route.city)
	if not CITY_KINDS.has(k):
		return {}
	return {"jobs": CITY_KINDS[k].jobs, "chance": CITY_KINDS[k].chance, "kind": k}

# ===== 土地ごとの むずかしさ（ユーザーの決定 2026-12-26：外の土地は一気に開いて、むずかしさが分かるように。数は仮） =====
# 外の土地の陸（海で切れたひとつづき）ごとに、種でむずかしさが決まる（セーブしない）。どの種でも「ふつう」から「超むずかしい」までがそろう。
# level＝来る冒険者のLvに足す、people＝客の数と上限の倍率（むずかしい土地ほど、客が強くて多い）
const LAND_RANKS := [
	{"name": "やさしい", "level": 0, "people": 1.0, "color": Color("#9be08a")},
	{"name": "ふつう", "level": 1, "people": 1.05, "color": Color("#ffe08a")},
	{"name": "難しい", "level": 2, "people": 1.1, "color": Color("#ffb060")},
	{"name": "超難しい", "level": 3, "people": 1.2, "color": Color("#ff8d80")},
]
const HOME_LAND := {"name": "最初の土地", "rank": 0, "cities": []}
static var _land_map = null
static var _land_count := -1
static var _land_of: Dictionary = {}

# 街の id → 土地 {name, rank, cities}（雲の下の街もふくむ。最初の土地の街はふくまない）
static func cityLands() -> Dictionary:
	var m: Dictionary = state.map
	var count: int = m.cities.size() + m.outer.cities.size()
	if _land_map != null and is_same(_land_map, m) and _land_count == count:
		return _land_of
	var groups := {}
	for c in (m.cities + m.outer.cities).filter(func(x): return Core.truthy(x.get("outer"))):
		var key: String = str(c.id)  # 海岸線のきわで どの陸にも入らない街は、ひとりで1つの土地
		for i in m.lands.size():
			if pointInPolygon(c, m.lands[i]):
				key = "land%d" % i
				break
		if not groups.has(key):
			groups[key] = []
		groups[key].append(c)
	var rows: Array = groups.keys().map(func(k): return [Core.hashText("land|%s|%s" % [js_str(state.seed), k]), k])
	rows.sort()
	_land_of = {}
	for i in rows.size():
		var list: Array = groups[rows[i][1]]
		var top: Dictionary = list[0]
		for c in list:
			if c.size > top.size:
				top = c
		var land := {"name": "%s地方" % top.name, "rank": 1 + i * 3 / rows.size(), "cities": list}
		for c in list:
			_land_of[str(c.id)] = land
	_land_map = m
	_land_count = count
	return _land_of

static func landOf(city) -> Dictionary:
	return cityLands().get(str(city.id), HOME_LAND) if city != null else HOME_LAND

static func landRank(city) -> Dictionary:
	return LAND_RANKS[landOf(city).rank]

# 「むずかしい（客Lv+2・お客+10%）」
static func landText(city) -> String:
	var r := landRank(city)
	return str(r.name) + ("（冒険者のLv+%d・人数+%d%%）" % [r.level, int(js_round((r.people - 1) * 100))] if r.level > 0 else "")

# ===== 魔物 =====
static func monsterKey(monster: Dictionary, level := 1) -> String:
	return "%s:lv%d" % [monster.id, level]

static func parseMonsterKey(key: String) -> Dictionary:
	var parts := key.split(":lv")
	var monster: Dictionary = MONSTERS[0]
	for m in MONSTERS:
		if m.id == parts[0]:
			monster = m
			break
	return {"monster": monster, "level": int(parts[1]) if parts.size() > 1 and parts[1] != "" else 1}

static func monsterLabel(key: String) -> String:
	var p := parseMonsterKey(key)
	return "%sLv%d" % [p.monster.name, p.level]

static func monsterPower(key: String) -> float:
	var p := parseMonsterKey(key)
	return p.monster.power * (1 + (p.level - 1) * 0.72)

static func monsterCost(key: String) -> int:
	var p := parseMonsterKey(key)
	return int(ceil(p.monster.cost * (1 + (p.level - 1) * 0.85)))

static func price_fn() -> Callable:
	return func(k): return monsterCost(k)

static func monsterRanks() -> Array:
	var types: int = state.research.monsterTypes if state.get("research") else 1
	var max_level: int = state.research.monsterLevel if state.get("research") else 1
	return monsterRanksOf(types, max_level)

static func monsterRanksOf(types: int, max_level: int) -> Array:
	var ranks: Array = []
	for level in range(1, max_level + 1):
		for m in MONSTERS.slice(0, types):
			ranks.append(monsterKey(m, level))
	return ranks

static func totalMonsterStock() -> float:
	var n := 0.0
	for k in state.monsters:
		n += state.monsters[k]
	return n

static func totalGarrison(dungeon: Dictionary) -> float:
	var n := 0.0
	for k in dungeon.garrison:
		n += dungeon.garrison[k]
	return n

static func maxDungeonScale() -> int:
	return Core.maxScale(state)

# ===== 新しいゲーム・新しいダンジョン =====
static func initialState(seed: int) -> Dictionary:
	var company := {
		"seed": seed, "nextId": 1, "turn": 1, "maka": 160, "material": 260,
		"monsters": {monsterKey(MONSTERS[0], 1): 12},
		"research": {"monsterTypes": 1, "monsterLevel": 1, "dept": 0},
		"dungeons": [], "mines": [], "farms": [], "pharmacies": [],
		"map": _take_map(seed),
		"build": {"type": "dungeon", "kind": "cave", "size": 1, "armed": false, "relocateId": null},
		"view": {"x": 0, "y": 0, "scale": 1, "dragging": false, "moved": false},
		"selected": null,
		"log": ["会社を始めました。"],
		"cumulativeProfit": 0, "cashSales": 0, "debt": 0, "cashOpening": 160, "cashSalesOpening": 0,
		"outcome": "", "monthReport": [], "settlement": null, "rescueUsed": false,
		"tutorial": {"built": false, "deployed": false, "treasure": false, "traded": false, "operated": false, "rooms": false},
		"eventHistory": [], "monthEffect": null,
		"stats": {"visitors": 0, "souls": 0, "escaped": 0, "losses": 0, "loot": 0, "raids": 0, "injuries": 0, "profitableMonths": 0},
	}
	var s := Core.newCompany(company)
	s.slack = Slack.empty()
	Core.newBooks(s, price_fn())
	return s

# ダンジョンの全項目（保存される正本）
static func newDungeon(fields: Dictionary) -> Dictionary:
	var d := {
		"garrison": {}, "bossId": null, "subBossId": null, "managerId": null, "clerkId": null, "hostId": null, "inn": Core.emptyInn(), "tonic": "", "stallPrice": "normal",
		"chest": Core.emptyChest(), "retreat": "safe", "dropPolicy": "sell", "integrity": 3, "operatingMonths": 0,
		"rating": Core.REVIEW_START, "scores": [], "threat": 0, "awareness": 45, "buzz": Core.emptyBuzz(), "golem": {"turn": 0, "n": 0}, "kind": "cave", "ruinId": null, "rooms": Core.emptyRooms(), "rocks": [], "entranceWide": false, "trapRate": Core.emptyTrapRate(), "trapKinds": {}, "ranRooms": {}, "opened": false, "slack": Slack.emptyShop(), "lastWalk": [], "rumors": {}, "patrons": [], "patronMap": {}, "patronNews": [],
		"reviews": [], "story": {"visitors": 0, "souls": 0, "escaped": 0, "loot": 0, "months": 0},
		"last": {"visitors": 0, "souls": 0, "avgLevel": 0, "revenue": 0, "cost": 0, "profit": 0, "margin": 0, "raidLoss": 0, "bossReached": 0, "bossDown": 0, "upkeep": 0, "taken": Core.emptyChest()},
	}
	d.merge(fields, true)
	return d

static func buildCostAt(x: float, y: float) -> int:
	var terrain := terrainAt(x, y)
	if state.build.type == "mine":
		return int(js_round(42 * (0.75 if terrain == "mountain" else 1.1)))
	if state.build.type == "farm":
		return Core.FARM.cost
	if state.build.type == "pharmacy":
		return Core.PHARMACY.cost
	if state.build.kind == "castle" and state.build.relocateId == null:
		return 0  # 建てかえのときに払ってある
	if state.build.kind == "ruin":
		var ruin = ruinNear({"x": x, "y": y})
		return Core.constructionCost(terrain, ruin.size if ruin != null else 1, "ruin")
	return Core.constructionCost(terrain, state.build.size, state.build.kind)

static func dungeonCapacity(dungeon: Dictionary) -> int:
	return Core.capacity(dungeon)

const MINE_RATE := 0.85  # 採掘は店の手伝い。もうけの中心はダンジョン（前は1）
static func miningPreview(x: float, y: float) -> Dictionary:
	var terrain := terrainAt(x, y)
	var nearest = null
	for r in state.map.resources:
		var d := distance({"x": x, "y": y}, r)
		if nearest == null or d < nearest.distance:
			nearest = {"resource": r, "distance": d}
	var bonus: bool = nearest != null and nearest.distance < 95
	return {"yield": js_round((nearest.resource.power if bonus else 8) * (1.35 if terrain == "mountain" else 0.95) * MINE_RATE), "bonus": bonus}

static func dungeonDemand(x: float, y: float, terrain: String, lure: float, rating: float, near) -> float:
	if near == null:
		return 0
	var access := clampf(1 - maxf(0, near.d - 140) / 430, 0.05, 1)
	return (12 + populationAt(x, y) * 0.25 + lure * 0.45) * access * TERRAIN[terrain].visitors * (rating / 3) * Core.townFactor(state, near.city.id) * landRank(near.city).people

# 今月 その店に来たい客の数（中の作りの効き目と、入れる上限の前）
static func visitDemand(d: Dictionary, near) -> float:
	return dungeonDemand(d.x, d.y, d.terrain, Core.chestLure(d), d.rating, near) * Core.sizePull(d) * _effect_visitors() * Core.deptEffect(state, "pr").visitors * Core.awarenessFactor(d) * Core.rivalFactor(state, d) * Core.copyFactor(state, d) * Core.trendVisit(state, d) * Core.rankVisitFactor(state) * Slack.want(d)

# 建てる場所の見こみ：安い宝（古びた銀貨）で開いたときに来る人数とLv、いちばんいい宝（秘宝）のときのLv。街につながらない所は null
static func siteEstimate(x: float, y: float, kind: String, size: int):
	var near = cityAccess(x, y)
	if near == null:
		return null
	var d := newDungeon({"id": "site", "name": "", "x": x, "y": y, "terrain": terrainAt(x, y), "kind": kind, "size": size})
	d.chest.coins = 10
	return {"visitors": mini(Core.visitorCap(d, capUp(d)), int(js_round(visitDemand(d, near)))), "level": guestLevelWith(d, Core.chestItems.coins.lure), "best": guestLevelWith(d, Core.chestItems.relic.lure)}

# 店の客の上限にかける倍率：本社の段と、いちばん近い街のにぎわい
static func capUp(d: Dictionary) -> float:
	var near = cityAccess(d.x, d.y)
	return Core.castleFactor(state) * Slack.cap(d) * (Core.townFactor(state, near.city.id) * landRank(near.city).people if near != null else 1.0)

static func addLog(text: String) -> void:
	state.log.push_front(text)
	state.log = state.log.slice(0, 8)

# 画面を描く前に、保存しない値を作り直す（JS の render の中の prepareCompany）
static func render() -> void:
	prepareCompany()

static func prepareCompany() -> void:
	Core.derive(state)
	syncVita()

# ===== 建てる =====
static func _original_build_at(point) -> void:
	if state.build.type == "dungeon" and Core.firstBuild(state):
		state.build.kind = Core.FIRST_BUILD.kind
		state.build.size = Core.FIRST_BUILD.size
	if point == null or not isLand(point):
		addLog("海上には建設できません。陸地を選んでください。")
		return
	if state.build.type == "farm" and Core.farmProblem(state) != "":
		addLog(Core.farmProblem(state) + "。")
		return
	if state.build.type == "pharmacy" and Core.pharmacyProblem(state) != "":
		addLog(Core.pharmacyProblem(state) + "。")
		return
	if state.build.type == "dungeon" and state.build.kind == "castle" and not Core.maouSite(state):
		addLog("魔王城は、本社を 建てかえると 1つだけ 建てられます。")
		return
	var cost := buildCostAt(point.x, point.y)
	if state.material < cost:
		addLog("素材が足りません。必要素材%d / 所持%s" % [cost, js_str(state.material)])
		return
	state.material -= cost
	var terrain := terrainAt(point.x, point.y)
	var ruin = ruinNear(point, 1) if state.build.type == "dungeon" and state.build.kind == "ruin" else null
	if state.build.type == "mine":
		var mine := {"id": "mine-%d" % state.nextId, "investedMaterials": cost, "name": "素材の工場%d" % (state.mines.size() + 1), "x": point.x, "y": point.y, "terrain": terrain, "yield": miningPreview(point.x, point.y).yield, "total": 0}
		state.nextId += 1
		state.mines.append(mine)
		state.selected = {"type": "mine", "id": mine.id}
		addLog("%sを建設。月産素材%s。" % [mine.name, js_str(mine.yield)])
	elif state.build.type == "farm":
		var farm := {"id": "farm-%d" % state.nextId, "investedMaterials": cost, "name": "魔物飼育場", "x": point.x, "y": point.y, "terrain": terrain, "breed": null, "grown": 0, "total": 0, "last": Core.emptyFarmLast()}
		state.nextId += 1
		state.farms.append(farm)
		state.selected = {"type": "farm", "id": farm.id}
		addLog("%sを建設。育てる魔物を選ぼう。" % farm.name)
	elif state.build.type == "pharmacy":
		var shop := {"id": "pharmacy-%d" % state.nextId, "investedMaterials": cost, "name": "魔導薬局", "x": point.x, "y": point.y, "terrain": terrain}
		state.nextId += 1
		state.pharmacies.append(shop)
		state.selected = {"type": "pharmacy", "id": shop.id}
		addLog("魔導薬局を建設。売店の薬の仕入れが 安くなり、どの店番でも 解毒薬を売れます。")
	else:
		var boss_id = null
		if state.dungeons.is_empty():
			for p in state.people:
				if Core.assignment(state, p.id) == null:
					boss_id = p.id
					break
		var fields := {
			"id": "dungeon-%d" % state.nextId, "investedMaterials": cost, "name": "第%dダンジョン" % (state.dungeons.size() + 1),
			"x": point.x, "y": point.y, "terrain": terrain,
			"size": ruin.size if ruin != null else state.build.size,
			"kind": "ruin" if ruin != null else state.build.kind,
			"ruinId": ruin.id if ruin != null else null,
		}
		state.nextId += 1
		if ruin != null:
			fields.merge({"name": "%sダンジョン" % ruin.name, "rooms": Core.ruinRooms(), "awareness": Core.RUIN_AWARENESS}, true)
		elif fields.kind == "castle":
			fields.merge({"name": "魔王城", "size": Core.MAX_SIZE, "rooms": Core.defaultRooms(), "awareness": Core.RUIN_AWARENESS, "operatingMonths": Core.BEGINNER_MONTHS}, true)  # 開店したての弱い客の月はない
		elif state.dungeons.is_empty():
			fields.merge({"rooms": Core.simpleRooms()}, true)
		fields.bossId = boss_id
		var dungeon := newDungeon(fields)
		if Core.dungeonKinds[dungeon.kind].get("rocks"):
			dungeon.rocks = Core.makeRocks(dungeon)
		state.dungeons.append(dungeon)
		state.selected = {"type": "dungeon", "id": dungeon.id}
		state.build.kind = "cave" if dungeon.kind == "castle" else state.build.kind
		if ruin != null:
			addLog("%sを直して ダンジョンにした。中の形は昔のまま 残っています。魔物と宝を置いて「公開する」を押せば営業できます。" % ruin.name)
		else:
			addLog("%s（%s）を建設。中を整えて、魔物と宝を置き「公開する」を押すと営業を 始められます。" % [dungeon.name, Core.dungeonKinds[dungeon.kind].name] if not Core.is_maou(dungeon) else "魔王城が建った！ 中を作って、強い魔物と宝を置き、ヴェルをボスにして「公開する」を押そう。")
	state.build.armed = false

# 4.1 最初の建設で比較する立地3候補（街に近い・ちょうどよい・遠い）と近い街の客層
static func recommendedBuildSites() -> Array:
	if state == null or not (state.get("map") is Dictionary) or state.map.cities.is_empty():
		return []
	var specs := [
		{"id": "near", "label": "街に近い", "desc": "冒険者は多い。警戒も上がりやすい", "grade": "near", "r0": 70, "r1": 160},
		{"id": "good", "label": "ちょうどよい", "desc": "冒険者と警戒の釣り合いがよい", "grade": "good", "r0": 180, "r1": 340},
		{"id": "far", "label": "遠い", "desc": "来る人は少ない。強い冒険者が来やすい", "grade": "far", "r0": 350, "r1": 520},
	]
	var out: Array = []
	for sp in specs:
		var best = null
		var best_score := -1e9
		var best_city = null
		for c in state.map.cities:
			if not inOpenLand(c):
				continue
			for r in range(int(sp.r0), int(sp.r1), 25):
				for a in 16:
					var p := {"x": float(c.x) + cos(a * TAU / 16.0) * r, "y": float(c.y) + sin(a * TAU / 16.0) * r}
					if not isLand(p) or not inOpenLand(p):
						continue
					var acc = cityAccess(p.x, p.y)
					if acc == null or siteGrade(acc.d) != sp.grade:
						continue
					var score := populationAt(p.x, p.y)
					if score > best_score:
						best_score = score
						best = Vector2(p.x, p.y)
						best_city = acc.city
			if best != null:
				break
		if best != null:
			var ck := str(best_city.get("kind", "village")) if best_city is Dictionary else "village"
			var cname := str(best_city.get("name", "街")) if best_city is Dictionary else "街"
			var job_hint: String = str({"castle": "戦士が多い", "port": "シーフが多い", "magic": "魔法使いが多い", "temple": "僧侶が多い", "village": "ノーマルが多い", "mine": "素材が安い"}.get(ck, "バランス型"))
			out.append({"id": sp.id, "label": sp.label, "desc": sp.desc, "pos": best, "city": cname, "jobHint": job_hint})
	return out

static func recommendedBuildPoint():
	for s in recommendedBuildSites():
		if s.id == "good":
			return s.pos
	var all := recommendedBuildSites()
	return all[0].pos if all.size() else null

static func _build_at(p) -> void:
	prepareCompany()
	if Core.truthy(state.outcome) or state.settlement != null or not state.build.armed:
		return
	if state.build.relocateId != null:
		var d = Core.find_dungeon(state, state.build.relocateId)
		if d == null or p == null or not isLand(p):
			addLog("移転先は陸地を選ぼう。")
			return
		if not inOpenLand(p):
			addLog("雲の向こうの土地には、まだ行けません。")
			return
		var blocked := false
		for f in state.dungeons + state.mines + state.farms + state.pharmacies + state.map.cities + state.copycats:
			if f.id != d.id and distance(f, p) < 55:
				blocked = true
		var loc := {"x": p.x, "y": p.y, "terrain": terrainAt(p.x, p.y), "reachable": cityAccess(p.x, p.y) != null, "blocked": blocked}
		var result := Core.relocate(state, d.id, loc)
		addLog(result.message)
		if result.ok:
			state.build.armed = false
			state.build.relocateId = null
			state.selected = {"type": "dungeon", "id": d.id}
		return
	if state.build.type == "dungeon" and state.build.kind == "ruin" and not Core.firstBuild(state):
		var ruin = ruinNear(p)
		if ruin == null:
			addLog("廃墟を使うときは、地図の光っている廃墟を選ぼう。")
			return
		p = {"x": ruin.x, "y": ruin.y}
	if p != null and not inOpenLand(p):
		addLog("雲の向こうの土地には、まだ行けません。")
		return
	if p != null and isLand(p) and state.build.type == "dungeon" and cityAccess(p.x, p.y) == null:
		addLog("街からの道が 見つかりません。別の陸地を選ぼう。")
		return
	if p != null:
		for f in state.dungeons + state.mines + state.farms + state.pharmacies + state.map.cities + state.copycats + Core.workSites(state):
			if distance(p, f) < 55:
				addLog("施設や街から 55以上 離してください。")
				return
	var before: int = state.dungeons.size()
	_original_build_at(p)
	prepareCompany()
	if state.dungeons.size() > before:
		state.tutorial.built = true

static func buildAt(p) -> void:
	var b: Dictionary = state.build
	if p != null and b.armed and b.relocateId == null and b.type != "mine" and not worksNow() and not (b.type == "dungeon" and (Core.firstBuild(state) or b.kind == "castle")):
		var r := startWork("buildAt", [p.x, p.y, b.type, b.kind, int(b.size)])
		addLog(r.message)
		if r.ok:
			b.armed = false
		return
	_build_now(p)

static func _build_now(p) -> void:
	booked_call("move", func(): _build_at(p), "newFacility")

# はじめてのダンジョン：地図に光る場所（3か所まで）から、遊ぶ人がえらぶ（ユーザー指示 2026-12-29）。
# どこも「◎ ちょうどよい」はなれなので、どれをえらんでも はじめの店で失敗しない。ちがうのは、近い街（客層）・人の多さ・土地。
# 先頭は、いちばん客が来そうな所。計算は種ごとに1回だけ
static var giveFirstStore := true  # 説明書の写真とテストで、ふつうの建設の流れを見るときだけ false
static var _first_sites := {"map": null, "list": []}
const FIRST_SITES := 3
const FIRST_SITE_GAP := 270.0  # 光る場所どうしのはなれ（札がかさならない）
const FIRST_SITE_WANT := 0.7  # いちばん客が来そうな所の、何割までなら光らせるか
const FIRST_SITE_REACH := 80.0  # このはなれまで押せば、その光る場所をえらんだことにする
static func firstSites() -> Array:
	if _first_sites.map != null and is_same(_first_sites.map, state.map):
		return _first_sites.list
	_first_sites = {"map": state.map, "list": _good_sites([], 6.0)}
	return _first_sites.list

# 2つめからの場所えらび：緑（ちょうどよい）の中で、冒険者が多く来る所を 3つまで光らせる（2026-12-31）。
# 緑の半分は 月に10人ほどしか来ない所で、すすめたとおりに建てると 赤字になっていた。ほかの所にも、いつもどおり建てられる
const SITE_THIN := 16  # 見こみが これより少ない所は、維持費と給料に とどきにくい（洞くつ・小で測った目安）。光らせず、札に「静かすぎる」と出す
const NEXT_SITE_GAP := 170.0  # 自分の建物からの はなれ
static var _next_sites := {"key": "", "map": null, "list": []}
static func nextSites() -> Array:
	var b: Dictionary = state.build
	if not Core.truthy(b.get("armed")) or b.get("type") != "dungeon" or not ["cave", "tower"].has(b.get("kind")) or state.dungeons.is_empty():
		return []
	var mine: Array = (state.dungeons + state.mines + state.farms + state.pharmacies + state.copycats).filter(func(f): return b.get("relocateId") == null or f.id != b.relocateId)
	var key := "%s|%d|%s%d|%s" % [Core.truthy(state.map.get("open")), int(state.turn), b.kind, int(b.size), ",".join(mine.map(func(f): return str(f.id)))]
	if _next_sites.key != key or not is_same(_next_sites.map, state.map):
		_next_sites = {"key": key, "map": state.map, "list": _good_sites(mine, 6.0).filter(func(q): return siteEstimate(q.pos.x, q.pos.y, b.kind, int(b.size)).visitors >= SITE_THIN)}
	return _next_sites.list

static func nextSiteAt(p):
	return _site_at(nextSites(), p)

static func _good_sites(taken: Array, lure: float) -> Array:
	var spots: Array = []
	for c in state.map.cities:
		for rad in [230, 270, 310]:
			for a in 12:
				var ang := a / 12.0 * TAU
				var p := {"x": float(js_round(c.x + M.js_cos(ang) * rad)), "y": float(js_round(c.y + M.js_sin(ang) * rad))}
				if isLand(p) and inOpenLand(p) and state.map.cities.all(func(f): return distance(f, p) >= SITE_WATCH) and taken.all(func(f): return distance(f, p) >= NEXT_SITE_GAP):
					spots.append({"p": p, "pop": populationAt(p.x, p.y), "i": spots.size()})
	spots.sort_custom(func(a, b): return a.pop > b.pop if a.pop != b.pop else a.i < b.i)
	var good: Array = []
	for q in spots:
		if good.size() >= 30:
			break
		var near = cityAccess(q.p.x, q.p.y)
		if near == null or siteGrade(near.d) != "good":
			continue
		var land := terrainAt(q.p.x, q.p.y)
		good.append({"pos": q.p, "city": near.city, "terrain": land, "want": dungeonDemand(q.p.x, q.p.y, land, lure, 3, near), "i": good.size()})
	good.sort_custom(func(a, b): return a.want > b.want if a.want != b.want else a.i < b.i)
	var out: Array = []
	for pass_no in 3:  # 先に、近い街の種類（客層）が ちがう所。客がだいぶ少ない所は、ほかにないときだけ
		var fresh: bool = pass_no == 0
		for q in good:
			if out.size() >= FIRST_SITES or (pass_no < 2 and q.want < good[0].want * FIRST_SITE_WANT):
				break
			if out.any(func(o): return distance(o.pos, q.pos) < FIRST_SITE_GAP or (fresh and cityKind(o.city) == cityKind(q.city))):
				continue
			out.append(q)
	return out

# はじめの店の場所を、いま えらぶところか（物語のあと、まだ1店も建てたことがない）
static func firstPicking() -> bool:
	return giveFirstStore and state != null and Core.truthy(state.introSeen) and state.dungeons.is_empty() and not state.tutorial.built and not Core.truthy(state.outcome) and firstSites().size() > 0

# 押した所にいちばん近い、光る場所（遠ければ null）
static func firstSiteAt(p):
	return _site_at(firstSites(), p)

static func _site_at(sites: Array, p):
	var best = null
	for q in sites:
		if distance(q.pos, p) <= FIRST_SITE_REACH and (best == null or distance(q.pos, p) < distance(best.pos, p)):
			best = q
	return best

# えらんだ場所（なければ、いちばん客が来そうな所）に、ふつうの建設費で洞くつを建てる。道は はじめから少し掘ってある
# lesson：中は入口だけで、ボスもまだいない（中を作る画面で、ミルカと掘る。Core.lessonStep）
static func firstStore(point = null, lesson := false) -> bool:
	if not giveFirstStore or state.dungeons.size() or firstSites().is_empty():
		return false
	var site = firstSites()[0] if point == null else firstSiteAt(point)
	if site == null:
		return false
	state.build.merge({"type": "dungeon", "kind": "cave", "size": 1, "armed": true, "relocateId": null}, true)
	buildAt(site.pos)
	state.build.armed = false
	state.selected = null
	if state.dungeons.is_empty():
		return false
	var d: Dictionary = state.dungeons[0]
	d.rooms = Core.starterRooms()
	d.rocks = Core.makeRocks(d).filter(func(i): return d.rooms[i] == "")
	if lesson:
		var way := Core.entranceOf(d.rooms)
		d.rooms = Core.emptyRooms()
		d.rooms[way] = "entrance"
		d.bossId = null
	addLog("%sの近くに、1つめのダンジョンを 建てた。" % site.city.name)
	return true

# 会話 firstBoss のあと：手のあいている社員（ポヨン）が、1つめのダンジョンのボスになる
static func firstBoss() -> void:
	if state.dungeons.size() != 1 or state.dungeons[0].bossId != null:
		return
	for p in state.people:
		if Core.assignment(state, p.id) == null:
			state.dungeons[0].bossId = p.id
			return

# 宝箱が手前にある（いちばん近い宝箱までの道が、ボスまでの3分の2より短い）
static func chestShallow(d: Dictionary) -> bool:
	var st := Core.roomStats(d)
	return st.ok and st.treasureDist >= 0 and st.bossDist > 0 and st.treasureDist * 3 < st.bossDist * 2

# はじめて中を直す案内（会話 chestDeep のあと、4か月目まで）が続いているか。形から決まるので、保存はしない
static func mendOn(d: Dictionary) -> bool:
	return state.talksSeen.has("chestDeep") and state.turn <= 4 and d.opened and not Core.truthy(state.outcome) and chestShallow(d) and Core.mendSpots(d).size() > 0

# ===== 研究 =====
static func monsterTypeResearchCost() -> int:
	return 45 + state.research.monsterTypes * 35

static func monsterLevelResearchCost() -> int:
	return 30 + state.research.monsterLevel * 25

static func _research_monsters(kind: String) -> void:
	if Core.truthy(state.outcome) or state.settlement != null:
		return
	if kind == "dept":
		var r := Core.researchDept(state)
		addLog(r.message)
		return
	if kind == "type":
		var cost := monsterTypeResearchCost()
		if state.research.monsterTypes >= MONSTERS.size() or state.material < cost:
			return
		state.material -= cost
		var unlocked: Dictionary = MONSTERS[state.research.monsterTypes]
		state.research.monsterTypes += 1
		addLog("新しい魔物の研究が終わった。%sLv1を 仕入れられるようになりました。" % unlocked.name)
		return
	if kind == "level":
		var cost := monsterLevelResearchCost()
		if state.research.monsterLevel >= MAX_MONSTER_LEVEL or state.material < cost:
			return
		state.material -= cost
		state.research.monsterLevel += 1
		addLog("魔物のレベルの研究が終わった。Lv%dの魔物を 仕入れられるようになりました。" % state.research.monsterLevel)

static func researchMonsters(kind: String) -> void:
	var r := startWork("research", [kind])
	if not worksNow() or not r.ok:
		addLog(r.message)

static func _research_now(kind: String) -> void:
	booked_call("research", func(): _research_monsters(kind))

# ===== 冒険者・できごと（experience.js） =====
const STORY_EVENTS := [
	{"id": "merchant", "title": "宝の行商人がやってきた", "text": "古びた銀貨を３個、６魔貨で 売ってくれるそうです。", "choices": ["６魔貨で買う", "今回は見送る"]},
	{"id": "festival", "title": "街で冒険ブーム！", "text": "チラシをまくと、次の１か月は 来訪者が 25%増えます。魔物と宝の消費も 増えるかもしれません。", "choices": ["５魔貨でチラシをまく", "いつもどおり営業する"]},
	{"id": "veteran", "title": "強い冒険者が出発した", "text": "迎え入れると、次の１か月は 冒険者の予想Lvが ２上がります。目立たず 営業するなら強者は 避けられますが、来訪者が半分になります。", "choices": ["挑戦を受ける", "来訪者を半分にして目立たず営業する"]},
	{"id": "lostChild", "title": "迷子の子どもがやってきた", "text": "森で迷った 人間の子どもが、ダンジョンに まよいこんだ。こわがらせずに帰せば、いい噂に なるかもしれない。", "choices": ["出口まで送ってあげる（知名度+10）", "宝を１個おみやげに持たせる（知名度+20、宝−1）"]},
	{"id": "oldMap", "title": "先代魔王の古い地図", "text": "先代の魔王が残した、ぼろぼろの地図を 見つけた。まだ力が少し 残っているようだ。", "choices": ["地図の力を取り込む（魔力+8）", "素材にかえる（素材+40）"]},
	{"id": "rival", "title": "ライバル魔物があらわれた！", "text": "近くの洞窟の魔物が「次の魔王はおれだ！」と言いふらしている。負けていられない。", "choices": ["負けじと噂を流す（10魔貨・全ダンジョンの知名度+8）", "気にせず経営に集中する"]},
	{"id": "bargain", "title": "素材の大安売り", "text": "人間の商人が、あまった素材を 安く売っている。", "choices": ["20魔貨で素材を40買う", "今回は見送る"]},
]

static func storyEventOrder(seed: int) -> Array:
	var order: Array = range(STORY_EVENTS.size())
	var random := mulberry32((seed if seed else 1) * 31 + 7)
	for i in range(order.size() - 1, 0, -1):
		var j := int(floor(_rand(random) * (i + 1)))
		var t = order[i]
		order[i] = order[j]
		order[j] = t
	return order

# 次に来る冒険者のLv（宝の魅力・首都・イベント）
# テスターでえらんだ冒険者のLv（0＝ゲームと同じ計算。テスターの中だけ）
static var testerLevel := 0

static func adventurerLevel(d: Dictionary) -> int:
	if testerLevel > 0:
		return testerLevel
	var level := _guest_level(d)
	var months: int = int(d.get("operatingMonths", 0)) if d.get("operatingMonths") else 0
	return mini(level, months + 1) if months < Core.BEGINNER_MONTHS else level

# 初心者の時期の上限をかけない、本当のLv
static func _guest_level(d: Dictionary) -> int:
	return guestLevelWith(d, Core.chestLure(d))

# その店に、魅力が lure の宝を置いたときに来る客のLv
static func guestLevelWith(d: Dictionary, lure: float) -> int:
	var route = cityAccess(d.x, d.y)
	var effect = state.get("monthEffect")
	var ev_level: float = effect.level if effect is Dictionary and effect.get("level") else 0
	return maxi(1, int(js_round(Core.lureLevel(lure) + (1 if route != null and route.city.capital else 0) + (1 if route != null and Core.townLevel(state, route.city.id) == 2 else 0) + (landRank(route.city).level if route != null else 0) + ev_level + Core.deptEffect(state, "pr").level + Core.roomDanger(d).levelBonus + (Core.LORD_LURE if Core.throneHere(state, d) else 0) + (Core.MAOU_LEVEL if Core.is_maou(d) else 0))))

# 魔物が客のLvに合っているか：weak＝力が落ちる、over＝強すぎて客が奥へ行く前に逃げる、fit＝ちょうどいい。
# 相手にできるLvが客のLvの1〜3倍のとき、ヴィータがいちばん取れて費用も安い（測った数は docs/spec-dungeon.md）
const MONSTER_OVER := 3.0
static func monsterFit(key: String, level: int) -> String:
	var reach := Core.monsterReach(monsterPower(key))
	return "weak" if reach < level else "over" if reach > level * MONSTER_OVER else "fit"

# 店に置いてある、客には強すぎる魔物
static func overMonsters(d: Dictionary) -> Array:
	if not Core.chestGoods(d):
		return []
	var level := testerLevel if testerLevel > 0 else _guest_level(d)
	return d.garrison.keys().filter(func(k): return d.garrison[k] > 0 and monsterFit(k, level) == "over")

# 守りの見通し（仕入れの画面・注意・自動プレイ）：この宝で来る客のLvと、要る守り・いまの守り・力が足りない魔物。
# 初心者の時期（開店から3か月は客が弱い）は、そのあとのLvで見る（soon＝あと何か月で来るか）
static func defenceOutlook(d: Dictionary) -> Dictionary:
	var level := testerLevel if testerLevel > 0 else _guest_level(d)
	var months: int = int(d.get("operatingMonths", 0)) if d.get("operatingMonths") else 0
	var weak: Array = []
	for key in d.garrison:
		if d.garrison[key] > 0 and Core.monsterReach(monsterPower(key)) < level:
			weak.append(key)
	var have: float = dungeonPowers(d, level).total
	return {"level": level, "need": level * 3, "have": have, "ok": have >= level * 3, "weak": weak, "soon": mini(level - months - 1, Core.BEGINNER_MONTHS - months) if months < Core.BEGINNER_MONTHS and level > months + 1 else 0}

# 強い魔物ほど やられにくい：1÷魔物1匹の強さの平均（スライムLv1＝1倍が上。ユーザーの決定 2026-12-24）
static func toughFactor(d: Dictionary) -> float:
	var n := 0.0
	var sum := 0.0
	for k in d.garrison:
		n += d.garrison[k]
		sum += d.garrison[k] * monsterPower(k)
	return minf(1.0, n / sum) if sum > 0 else 1.0

# 魔物全体の強さ（魔物の巣に分かれて住む）とボスの強さ
static func dungeonPowers(d: Dictionary, level) -> Dictionary:
	var effects := Core.monsterEffects(d, level, MONSTERS, func(k): return monsterPower(k))
	var sub := Core.subBossPower(state, d)
	var boss := Core.bossPower(Core.person(state, d.bossId))
	# ボスがけがで休んでいる月は、代わりの魔族の強さで戦う（サブボスが上がったら、サブボスのぶんはなくなる）
	var cover = coverFor(d)
	if cover != null:
		boss = cover.power
		if cover.sub:
			sub = 0.0
	var monster: float = effects.power * Core.rankPowerFactor(state) * Core.deptEffect(state, "monster").power * Core.tonicPower(d) + sub
	return {"monster": monster, "sub": sub, "boss": boss, "total": monster + boss * 2, "effects": effects}

# DungeonSim に渡す入力
static func simInput(d: Dictionary, visitors, level, seed) -> Dictionary:
	var area := Core.roomArea(d)
	var p := dungeonPowers(d, level)
	return {"rooms": Core.roomsOf(d), "cols": area.cols, "rows": area.rows, "comfort": Core.roomComfort(d), "visitors": visitors, "level": level, "monsterPower": p.monster, "subPower": p.sub, "monsterCount": totalGarrison(d), "bossPower": p.boss, "chest": Core.chestServings(d.chest), "items": Core.chestItemsFor(d.chest), "forge": state.forge, "trapRate": {"trap": Core.trapChance(d, "trap"), "pit": Core.trapChance(d, "pit")}, "trapKinds": trapKindInput(d), "toolLv": Core.toolLevels(state), "seed": seed, "dark": false, "mix": Core.monthTheme(state).get("mix"), "jobBias": jobBias(d),
		"undead": float(p.effects.undead) * float(p.effects.power) / maxf(0.001, p.monster), "ghost": float(p.effects.ghost) * float(p.effects.power) / maxf(0.001, p.monster),
		"foe": foeInput(p), "rumors": d.get("rumors", {}), "regulars": regularShare(d), "patrons": Core.patronInput(d), "stall": Core.stallInput(state, d), "bossLives": Core.MAOU_LIVES if Core.is_maou(d) and Core.throneHere(state, d) else 1}

# 常連の割合：先月 満足して帰った人の割合の半分まで
const REGULAR_RATE := 0.5
const REGULAR_MAX := 0.4
static func regularShare(d: Dictionary) -> float:
	var last: Dictionary = d.get("last", {})
	var n := int(last.get("visitors", 0))
	return minf(REGULAR_MAX, REGULAR_RATE * float(last.get("satisfied", 0)) / n) if n > 0 else 0.0

# 中を変えた効き目：先月の形といまの形を、同じ客（人数・Lv・持ち物・運）に歩かせて、ボスの部屋まで来た人の割合をくらべる。
# 月の計算には使わない（見せるだけ）。REACH_SHOW より小さい差は、ゆれと見分けられないので出さない。階をふやした月は、道がまるごと変わるのでくらべない
const REACH_GUESTS := 16
const REACH_RUNS := 12
static func reachChange(d: Dictionary, level: int) -> Dictionary:
	var now: Array = Core.roomsOf(d)
	if d.ranRooms.is_empty() or d.ranRooms == Core.packRooms(now):
		return {}
	var was: Array = Core.unpackRooms(d.ranRooms, now.size())
	if was.count("stairs") != now.count("stairs"):
		return {}
	var sa := shapeScore(d, was, level)
	var sb := shapeScore(d, now, level)
	var a := closeScore(sa)
	var b := closeScore(sb)
	var diff := scoreDiff(sa, sb)
	var out := {"reachWas": a.reach, "reachNow": b.reach} if diff.any(func(x): return x.id == "reach") else {}
	if diff.size():
		changeCause(d, was, now, level, sa, sb, diff)
		out["change"] = {"was": a, "now": b, "diff": diff}
	return out

# 形1つの点数：同じ客を REACH_RUNS 回に分けて歩かせた、足し算のとちゅう（closeScore で点数にする）
# 点数：{"reach": ボスの部屋まで来た人の%, "vita": 1回のヴィータ, "down": 倒れた人の%, "score": 満足度}
static func shapeScore(d: Dictionary, rooms: Array, level: int, runs := REACH_RUNS) -> Dictionary:
	var input := simInput(shapeShop(d, rooms), REACH_GUESTS, maxi(1, level), "")
	var sum := {}
	for k in runs:
		input.seed = "reach%d" % k
		addScore(sum, rooms, Sim.run(input))
	return sum

static func shapeShop(d: Dictionary, rooms: Array) -> Dictionary:
	var shop := d.duplicate()
	shop.merge({"rooms": rooms, "rumors": {}, "patrons": [], "last": {}}, true)  # うわさと常連は、形のちがいではないので入れない
	return shop

static func addScore(sum: Dictionary, rooms: Array, sim: Dictionary) -> void:
	var one := {}
	_add_sim(one, rooms, sim)
	_add_sim(sum, rooms, sim)
	sum.get_or_add("runs", []).append(closeScore(one))

static func _add_sim(sum: Dictionary, rooms: Array, sim: Dictionary) -> void:
	var side := Core.bossSide(rooms)
	sum["n"] = int(sum.get("n", 0)) + int(sim.visitors)
	sum["deep"] = int(sum.get("deep", 0)) + sim.adventurers.filter(func(a): return a.steps.any(func(q): return side.has(int(q.cell)))).size()
	var v := Core.vitaFromSim(sim)
	sum["vita"] = float(sum.get("vita", 0.0)) + v.hurt + v.kill
	for o in sim.counts:
		sum[o] = int(sum.get(o, 0)) + int(sim.counts[o])

static func closeScore(sum: Dictionary) -> Dictionary:
	var n := maxi(1, int(sum.get("n", 0)))
	return {"reach": int(js_round(100.0 * sum.get("deep", 0) / n)), "vita": js_round(1000.0 * sum.get("vita", 0.0) / n) / 1000.0, "down": int(js_round(100.0 * sum.get("defeated", 0) / n)), "score": Sim.mood(sum).score}

# 2つの形（shapeScore）で、はっきり変わったものを、大きい順に：[{"id", "good": よくなったか, "size": めやすの何倍か}]
# 冒険者の動きは、同じ形でも 月ごとに大きくゆれる。1回ごとの差のばらつきとくらべて、ゆれでは めったに出ない差（SURE 倍）だけを言う
const SCORE_GAP := {"reach": 10.0, "down": 5.0, "score": 6.0}  # これより小さい差は、たしかでも言わない
const VITA_GAP := 1.25  # ヴィータは何倍か
const SURE := {"reach": 2.0, "vita": 2.5, "down": 2.5, "score": 2.5}
static func scoreDiff(sa: Dictionary, sb: Dictionary) -> Array:
	var a := closeScore(sa)
	var b := closeScore(sb)
	var n := mini(sa.runs.size(), sb.runs.size())
	var out: Array = []
	for id in ["vita", "reach", "down", "score"]:
		var gaps := range(n).map(func(k): return float(sb.runs[k][id]) - float(sa.runs[k][id]))
		var mean: float = gaps.reduce(func(x, y): return x + y, 0.0) / n
		var spread: float = sqrt(gaps.reduce(func(x, y): return x + (y - mean) * (y - mean), 0.0) / maxi(1, n - 1) / n)
		if absf(mean) < SURE[id] * spread or is_zero_approx(mean):
			continue
		var size: float = absf(float(b[id]) - float(a[id])) / SCORE_GAP[id] if id != "vita" else minf(4.0, (maxf(a.vita, b.vita) / maxf(0.001, minf(a.vita, b.vita)) - 1) / (VITA_GAP - 1))
		if id == "down" and maxi(a.down, b.down) <= Core.sweetZone.high * 100 or id == "score" and mini(a.score, b.score) >= 70:
			continue  # どちらも ちょうどいい範囲なら、言わない
		if size >= 1:
			out.append({"id": id, "good": (b[id] > a[id]) == (id != "down"), "size": size})
	out.sort_custom(func(x, y): return x.size > y.size if x.size != y.size else x.id < y.id)
	return out

# 変わった数を、短い言葉で。vita：その月にとれたヴィータ（月の結果。なければ「約○倍」で言う）
static func scoreWords(id: String, a: Dictionary, b: Dictionary, vita := -1) -> String:
	match id:
		"vita":
			if vita > 0:
				var gap := int(js_round(vita * (1 - float(a.vita) / maxf(0.001, b.vita))))
				return "ヴィータ %s%d" % ["+" if gap > 0 else "", gap]
			return "ヴィータ 約%.1f倍" % (b.vita / maxf(0.001, a.vita)) if a.vita > 0.001 and b.vita / a.vita < 5 else "ヴィータが とれるようになる" if b.vita > a.vita else "ヴィータが へる"
		"reach": return "奥まで来る人 %d%%→%d%%" % [a.reach, b.reach]
		"down": return "倒れる人 %d%%→%d%%" % [a.down, b.down]
	return "満足度 %d→%d" % [a.score, b.score]

# どの直しが効いたか（diff の1つずつに、わけになった直し "what" とそのマス "cells" を書く。決まらなければ "" と []）：
# その直しだけを前にもどして、もう一度歩かせる。変わった分の半分以上が消えたら、それがわけ。くらべるのは、さわったマスの多い順に CAUSE_MAX 個まで
const CAUSE_MAX := 3
const CAUSE_RUNS := 6  # くらべるのは、はじめの この回数だけ（月の計算を 待たせない）
static func changeCause(d: Dictionary, was: Array, now: Array, level: int, sa: Dictionary, sb: Dictionary, diff: Array) -> void:
	var list := Core.roomChanges(was, now)
	for x in diff:
		x.merge({"what": list[0].text if list.size() == 1 else "", "cells": list[0].cells if list.size() == 1 else []})
	if list.size() <= 1:
		return
	var order := range(list.size())
	order.sort_custom(func(x, y): return list[x].back.size() > list[y].back.size() if list[x].back.size() != list[y].back.size() else x < y)
	var most := {}
	for k in order.slice(0, CAUSE_MAX):
		var rooms: Array = now.duplicate()
		for i in list[k].back:
			rooms[i] = list[k].back[i]
		if not Core.roomStats(shapeShop(d, rooms)).ok:
			continue
		var sc := shapeScore(d, rooms, level, CAUSE_RUNS)
		for x in diff:
			var total := _runs_mean(sb, x.id) - _runs_mean(sa, x.id)
			if is_zero_approx(total):
				continue
			var part := (_runs_mean(sb, x.id) - _runs_mean(sc, x.id)) / total
			if part >= float(most.get(x.id, 0.5)):
				most[x.id] = part
				x.what = list[k].text
				x.cells = list[k].cells

static func _runs_mean(sum: Dictionary, id: String) -> float:
	return sum.runs.slice(0, CAUSE_RUNS).reduce(func(x, y): return x + float(y[id]), 0.0) / CAUSE_RUNS

# 月の結果の「直したこと → 変わったこと」：[{"what": 直したこと（決まらなければ ""）, "words": [[変わった数, よくなったか]…]}]。2つの数まで
# 絵で人数を見せる月（pic）は、奥まで来た人の数を くり返さない（わけだけを書く）
static func changeLine(r: Dictionary, pic := false) -> Array:
	var ch = r.get("change")
	if not (ch is Dictionary):
		return []
	var out: Array = []
	for x in ch.diff.slice(0, 2):
		if out.is_empty() or out[-1].what != x.what:
			out.append({"what": x.what, "words": []})
		if not (pic and x.id == "reach"):
			out[-1].words.append([scoreWords(x.id, ch.was, ch.now, int(r.get("vita", 0))), x.good])
	return out.filter(func(x): return x.words.size() > 0 or (pic and x.what != ""))

# 報告に絵で出す店（いちばん大きく変わった1つ。なければ -1）
static func reachTop(reports: Array) -> int:
	var top := -1
	var best := 0
	for i in reports.size():
		var gap := absi(int(reports[i].get("reachNow", 0)) - int(reports[i].get("reachWas", 0)))
		if gap > best:
			best = gap
			top = i
	return top

# いまある しかけのうち、街に場所を知られているもの：{all: しかけの数, known: [マス…]（広まり RUMOR_LOUD 以上）, old: 動かしたのに まだ信じられている所の数}
const RUMOR_LOUD := 50
static func rumorState(d: Dictionary) -> Dictionary:
	var rumors: Dictionary = d.get("rumors", {})
	var out := {"all": 0, "known": [], "old": 0}
	for i in d.rooms.size():
		if Sim.RUMOR_BAD.has(d.rooms[i]):
			out.all += 1
	for key in rumors:
		if not Sim.RUMOR_BAD.has(rumors[key][0]):
			continue
		if d.rooms[int(key)] != rumors[key][0]:
			out.old += 1
		elif int(rumors[key][1]) >= RUMOR_LOUD:
			out.known.append(int(key))
	return out

# ワナの種類を、マスごとの ききめにしてわたす（矢のワナのマスは書かない）
static func trapKindInput(d: Dictionary) -> Dictionary:
	var out := {}
	var kinds := Core.trapKindsOf(d)
	for key in kinds:
		var k: Dictionary = Core.TRAP_KINDS[kinds[key]]
		out[key] = {"job": k.job, "hit": k.hit, "other": k.other, "noSpot": k.get("noSpot", false), "weaken": k.get("weaken", 1.0), "venom": k.get("venom", 0), "numb": k.get("numb", 0)}
	return out

# 職業ごとの苦手な魔物の割合を、シミュレーションの魔物の力に合わせる
static func foeInput(p: Dictionary) -> Dictionary:
	var out := {}
	var foe: Dictionary = p.effects.get("foe", {})
	for k in foe:
		out[k] = float(foe[k]) * float(p.effects.power) / maxf(0.001, p.monster)
	return out

# 中を作る画面の「シミュレーション」（ユーザー指示 2026-12-22：魔物なしで、半透明の一般人の動きを見るだけ）。
# 魔物・ボス・ワナ・落とし穴のマスは ただの床、宝箱には銀貨が入っているものとして、ふつうの人 n 人を歩かせる。だれも倒れない。
# 道がボスまでつながっていなくても、入口から1マスでも掘ってあれば歩ける。round を変えると、ちがう人が来る。状態は変えない
const GHOST_EMPTY := ["bell", "lair", "guard", "ambush", "boss", "trap", "backtrap", "pit"]

static func canGhostWalk(d: Dictionary) -> bool:
	return Core.roomStats(d).cells > 1

static func ghostWalk(d: Dictionary, n: int, round := 0) -> Dictionary:
	var bare: Dictionary = d.duplicate()
	bare.rooms = Core.roomsOf(d).map(func(v): return "path" if GHOST_EMPTY.has(v) else v)
	var area := Core.roomArea(bare)
	var chest := {"coins": n * maxi(1, bare.rooms.count("treasure"))}
	return Sim.run({"rooms": bare.rooms, "cols": area.cols, "rows": area.rows, "comfort": Core.roomComfort(bare), "visitors": n, "level": adventurerLevel(d), "monsterPower": 0, "bossPower": 0,
		"chest": chest, "items": Core.chestItemsFor(chest), "toolLv": Core.toolLevels(state), "seed": "ghost|%s|%s|%d" % [d.id, js_str(state.turn), round], "dark": false, "mix": Core.monthTheme(state).get("mix"), "job": "normal", "citizen": true})

# シミュレーションで気づいた所：動線のことだけ（つかれて帰った・行き止まり・だれも来ない所と宝箱）と、ボスに勝たないと取れない宝箱
static func ghostIssues(sim: Dictionary, d: Dictionary) -> Array:
	var rooms := Core.roomsOf(d)
	var out: Array = Sim.guardedChests(rooms).map(func(c): return {"kind": "guarded", "cell": c, "count": 0, "visitors": sim.visitors, "by": null})
	out += Sim.issues(sim, rooms, 99).filter(func(it): return it.kind in ["stressed", "deadEnd", "unseen", "lonelyChest"])
	return out.slice(0, 4)

# 魔物ありの予想（forecastBattle の sim。もう計算してあるもの）から、人が止まった所：
#   fell 倒れた ／ empty 宝を取らずに引き返した ／ grabbed 宝を取って、奥へ行かずに帰った ／ lost 道に迷った。
# 1つの帰り方につき1か所（まわり SPOT_NEAR マスまでを まとめて数え、いちばん多い所）。全体の SPOT_RATE より少なければ言わない
const SPOT_NEAR := 2
const SPOT_RATE := 0.1
static func tripSpots(sim: Dictionary, d: Dictionary) -> Array:
	var rooms := Core.roomsOf(d)
	var n: int = sim.adventurers.size()
	if not n:
		return []
	var side := Core.bossSide(rooms)
	var at := {"fell": {}, "empty": {}, "grabbed": {}, "lost": {}}
	var why := {}  # 宝を取らずに引き返したわけ：帰り方 → 人数
	for a in sim.adventurers:
		var kind := "fell"
		var cell := int(a.steps[a.steps.size() - 1].cell)
		if a.outcome != "defeated":
			if a.steps.any(func(q): return side.has(int(q.cell))):
				continue  # 奥まで来た人
			kind = "empty" if a.loot == "" else "grabbed"
			cell = int(a.steps[a.turn].cell)
			if kind == "empty":
				why[a.outcome] = int(why.get(a.outcome, 0)) + 1
		at[kind][cell] = int(at[kind].get(cell, 0)) + 1
	for c in sim.lostAt:
		at.lost[int(c)] = int(sim.lostAt[c])
	var many: bool = float(sim.counts.defeated) / n > Core.sweetZone.high
	var out: Array = []
	for kind in ["fell", "empty", "grabbed", "lost"]:
		var spot := crowdSpot(at[kind], rooms)
		if spot.count >= maxi(2, ceili(n * SPOT_RATE)):
			out.append({"kind": kind, "cell": spot.cell, "count": spot.count, "visitors": n, "by": why if kind == "empty" else null, "ok": kind == "lost" or kind == "fell" and not many})
	return out

# マス→人数 から、人がいちばん集まっている所：{cell, count}（まわりのマスの人も数える。だれもいなければ cell -1）
static func crowdSpot(tally: Dictionary, rooms: Array) -> Dictionary:
	var out := {"cell": -1, "count": 0}
	var own := 0
	for c in tally:
		if not Core.walkable(rooms[c]):
			continue
		var sum := 0
		for k in tally:
			if int(k) / Core.GRID_CELLS == int(c) / Core.GRID_CELLS and absi(int(k) % Core.GRID_W - int(c) % Core.GRID_W) + absi(int(k) / Core.GRID_W - int(c) / Core.GRID_W) <= SPOT_NEAR:
				sum += int(tally[k])
		if sum > out.count or sum == out.count and int(tally[c]) > own:
			out = {"cell": int(c), "count": sum}
			own = int(tally[c])
	return out

# 「気づき」に出す所：直したい所（人が止まった所 → 動線）を先に、知っておくとよい所（ok）をあとに。ISSUE_MAX か所まで
const ISSUE_MAX := 5
static func roomIssues(sim: Dictionary, d: Dictionary) -> Array:
	var spots: Array = []
	if Core.roomStats(d).ok and totalGarrison(d) and Core.chestGoods(d):
		spots = tripSpots(forecastBattle(d).sim, d)
	return (spots.filter(func(x): return not x.ok) + ghostIssues(sim, d) + spots.filter(func(x): return x.ok)).slice(0, ISSUE_MAX)

const FORECAST_VISITORS := 40
# 予想は重い（冒険者を何十人も歩かせる）ので、同じ状態なら前の答えを使う。
# かぎは 状態ぜんぶ・その店・テスターの差しかえ の hash（どれかが少しでも変われば計算しなおす）。答えは写しをわたす
static var _forecast_cache := {}
static func _forecast_key(kind: String, d: Dictionary) -> int:
	return hash([kind, state, d, testerLevel, Core.testerTheme])

static func _forecast_memo(kind: String, d: Dictionary, f: Callable) -> Dictionary:
	var k := _forecast_key(kind, d)
	if _forecast_cache.has(k):
		return _forecast_cache[k].duplicate(true)
	var r: Dictionary = f.call()
	if _forecast_cache.size() >= 64:
		_forecast_cache.clear()
	_forecast_cache[k] = r.duplicate(true)
	return r

static func forecastBattle(d: Dictionary) -> Dictionary:
	return _forecast_memo("battle", d, func(): return _forecastBattle(d))

static func _forecastBattle(d: Dictionary) -> Dictionary:
	var level := adventurerLevel(d)
	var p := dungeonPowers(d, level)
	var rooms := Core.roomStats(d)
	var sim := Sim.run(simInput(d, FORECAST_VISITORS, level, "forecast|%s|%s" % [d.id, js_str(state.turn)]))
	var mood := Sim.mood(sim.counts)
	var shares := {}
	for k in Sim.OUTCOMES:
		shares[k] = float(sim.counts[k]) / FORECAST_VISITORS
	var pressure := level * 10
	var warning := ""
	if not rooms.ok:
		warning = "ダンジョンの中：%s" % rooms.problem
	elif not totalGarrison(d):
		warning = "魔物を置くと営業できます"
	elif not Core.chestGoods(d):
		warning = "宝箱に宝を入れると冒険者が来ます"
	elif d.chest.mimic > Core.chestGoods(d):
		warning = "ミミックが多すぎ！ だまされた冒険者のストレスがたまり、ヴィータより 口コミが下がりそう"
	elif mood.cause == "defeated":
		warning = "倒しすぎ注意！ 生きて帰る人が減ると、満足度と口コミが下がります"
	elif level * 3 > p.total:
		warning = "冒険者が強すぎて、ボスがけがをしそう。%s" % ("もっと強い魔物に入れかえよう" if defenceOutlook(d).weak.size() else "魔物を増やそう")
	elif mood.cause == "stressed" and mood.score < 70:
		warning = "せまい・くらい 道でストレスが たまっています。細い道を 2マス幅に 広げる・%s入口を 広げよう" % ("たいまつ・" if Core.partUnlocked(state, "torch") else "")
	elif mood.cause == "bored" and mood.score < 70 and Core.chestLure(d) < 9:
		warning = "宝箱の中身が地味で、ものたりないようです。装備や霊薬を 入れてみよう"
	elif mood.cause == "bored" and mood.score < 70:
		warning = "見る所や 手ごたえが少なく、ものたりないようです。%s部屋を足そう" % ("魔物の巣や" if Core.partUnlocked(state, "lair") else "宝箱や")
	elif mood.score >= 70:
		warning = "ちょうどいい！ 戦って、楽しんで、ほどよく帰ってくれそうです"
	else:
		warning = "もう少し。帰り方のバランスを 見てみよう"
	return {"level": level, "power": p.total, "pressure": pressure, "rate": shares.defeated, "counts": sim.counts, "shares": shares, "mood": mood, "satisfaction": mood.score, "warning": warning, "sim": sim}

# 中を作る画面の「いちばん効く次の一手」（改善指示1-5）：いまの形と予想から、直すとよく効くものを1つだけえらぶ。
# {"title": 大きく出す一文, "why": なぜ効くか, "part": 向いたパーツ（なければ ""）}
# 目当てがかなわない人が多い好み（来た人が WISH_MIN 人以上で、かなった人が WISH_LOW 未満のうち、いちばん低いもの）。なければ ""
const WISH_MIN := 4
const WISH_LOW := 0.35
const WISH_ADVICE := {
	"treasure": ["宝探しの人が、宝を手に 入れられずに 帰っています。", "宝箱が見える所を 通るようにするか、宝の数を増やしましょう。", "treasure"],
	"fighter": ["腕だめしの人が、魔物と戦えずに 帰っています。", "道の途中に、弱めの魔物の巣を 足しましょう。", "lair"],
	"explorer": ["探検ずきの人が、見て回れずに 帰っています。", "手前の魔物を減らすか、休む所を足して、奥まで 歩けるようにしましょう。", "path"]}
static func wishMissed(sim: Dictionary) -> String:
	var worst := ""
	var low := WISH_LOW
	for t in sim.wishes:
		var w: Array = sim.wishes[t]
		if int(w[0]) >= WISH_MIN and float(w[1]) / w[0] < low:
			low = float(w[1]) / w[0]
			worst = t
	return worst

const NEST_FULL := 6  # 1つの持ち場に これより多くいたら、控えがあまっている
static func nextMove(d: Dictionary) -> Dictionary:
	var st := Core.roomStats(d)
	if not st.ok:
		return {"title": "まず道をつなごう", "why": st.problem, "part": "path"}
	if not totalGarrison(d):
		return {"title": "魔物を置こう", "why": "魔物がいないと 営業できません。魔物の巣を奥に置き、魔物を入れよう。", "part": "lair"}
	if not Core.chestGoods(d):
		return {"title": "宝箱に宝を入れよう", "why": "宝を目ざして 冒険者が来ます。", "part": ""}
	if st.treasureDist >= 0 and st.bossDist > 0 and st.treasureDist * 3 < st.bossDist:
		return {"title": "宝物が入口に近すぎます。奥に移すと引き込めます", "why": "宝を取った冒険者は 満足して すぐ帰ります。奥に置くと、深く入って戦い、帰り道で疲れます。", "part": "treasure"}
	var f := forecastBattle(d)
	var kind := Core.thrillKind(float(f.rate))
	var vis: int = maxi(1, int(f.sim.visitors))
	var early_share := float(int(f.sim.get("earlyFled", 0)) + int(f.sim.get("sour", 0))) / float(vis)
	var pinch_share := float(f.sim.counts.pinch) / float(vis)
	if kind == "scary":
		return {"title": "倒れすぎています。魔物を1つ減らすか、帰り道を広げましょう。", "why": "こわいダンジョンは 口コミが下がり、街の警戒も上がります。倒す割合は8〜18%が目安です。", "part": "lair"}
	if early_share >= 0.2:
		return {"title": "入口で逃げています。強い魔物を奥へ 移しましょう。", "why": "入口付近が きついと 奥まで進まず、ヴィータも 口コミも落ちます。", "part": "lair"}
	if int(f.sim.treasureTaken) == 0 and f.mood.score < 75:
		return {"title": "宝まで届いていません。道の途中に 宝箱か部屋を 足しましょう。", "why": "途中に目印がないと、宝に届く前に 引き返します。", "part": "treasure"}
	var miss := wishMissed(f.sim)
	if miss != "":
		return {"title": WISH_ADVICE[miss][0], "why": WISH_ADVICE[miss][1], "part": WISH_ADVICE[miss][2]}
	var talk := rumorState(d)
	if talk.known.size() and talk.known.size() * 2 >= talk.all:
		return {"title": "しかけの場所を、街で知られています。動かしましょう。", "why": "生きて帰った人が 話しています。動かすと、うわさを 信じた人が 油断してかかります。", "part": String(d.rooms[talk.known[0]])}
	if f.mood.cause == "stressed" and f.mood.score < 70:
		return {"title": "せまい・くらい 道で疲れています。道を2マス幅に 広げましょう。" if not Core.partUnlocked(state, "torch") else "せまい・くらい 道で疲れています。道を広げるか、たいまつを置きましょう。", "why": "ストレスで 帰る人が減ると、奥まで進んでくれます。", "part": "torch"}
	if f.mood.cause == "bored" and f.mood.score < 70:
		return {"title": "変化のない道が長いです。部屋か、かざりを足しましょう。" if Core.partUnlocked(state, "decor") else "変化のない道が長いです。道の途中に 宝箱か部屋を 足しましょう。", "why": "変化のない道が長いと、途中で帰って 口コミが 下がります。", "part": "decor" if Core.partUnlocked(state, "decor") else "treasure"}
	if kind == "dull" or (pinch_share < 0.08 and float(f.rate) < 0.08):
		return {"title": "元気なまま帰しています。帰りのワナで、もう一押ししましょう。" if Core.partUnlocked(state, "backtrap") else "帰り道が安全すぎます。伏兵の巣で、もう一押ししましょう。" if Core.partUnlocked(state, "ambush") else "帰り道が安全すぎます。奥の帰り道に 魔物を 足しましょう。", "why": "帰りに ピンチになると 落とし物を落とし、8〜18%倒れると 口コミも伸びます。", "part": "backtrap" if Core.partUnlocked(state, "backtrap") else "ambush" if Core.partUnlocked(state, "ambush") else "lair"}
	var posts: int = st.lairs + st.guards + st.ambushes
	if int(f.sim.emptied) > 0:
		return {"title": "とちゅうで魔物が いなくなる 巣があります。魔物を増やしましょう。", "why": "1つの巣から 出るのは2匹まで。残りは控えで、やられると次が出ます。", "part": ""}
	if posts > 0 and totalGarrison(d) / posts > NEST_FULL and float(f.rate) < 0.12:
		return {"title": "控えの魔物が あまっています。奥に巣を増やしましょう。", "why": "1つの巣から 出るのは2匹まで。巣を増やすと、いちどに戦う 魔物が増えます。", "part": "lair"}
	var r := Core.roomRating(d)
	var gap = null
	for part in r.parts:
		if gap == null or float(part.max) - float(part.points) > float(gap.max) - float(gap.points):
			gap = part
	var tips: Array = r.tips.filter(func(t): return not Core.roomParts.keys().any(func(id): return not Core.partUnlocked(state, id) and String(t).contains(Core.roomParts[id].name)))
	if gap != null and float(gap.max) - float(gap.points) >= 5 and tips.size():
		return {"title": String(tips[0]), "why": "「%s」の点が いちばん のびしろがあります（%s/%s）。" % [gap.label, js_str(gap.points), js_str(gap.max)], "part": ""}
	return {"title": "いい形です！ シミュレーションで、人の流れを見よう", "why": "大きな直しは要りません。", "part": ""}

static func recordExperience(d: Dictionary, report: Dictionary) -> void:
	var stats: Dictionary = state.stats
	stats.visitors += report.visitors
	# 会社の「倒れた人」は、仲間に連れ帰られた人をのぞく（倒れた人の数 report.souls は、倒す割合に使う）
	stats.souls += report.souls - int(report.get("rescued", 0))
	stats.escaped += report.escaped
	var taken = report.get("treasureTaken")
	if taken == null:
		taken = report.treasureLoss
	stats.losses += report.monsterLoss
	stats.loot += taken
	stats.raids += report.raidLoss
	if report.raidLoss or report.bossDown or String(report.reason).contains("ボス負傷"):
		stats.injuries += 1
	d.story.visitors += report.visitors
	d.story.souls += report.souls
	d.story.escaped += report.escaped
	d.story.loot += taken
	if report.visitors:
		d.story.months += 1
	if not report.escaped:
		return
	var alive := maxf(1, report.escaped)
	var share := func(k: String) -> float: return float(report.get(k, 0) if report.get(k) else 0) / alive
	var stars := 4
	var text := "仲間は倒れたけど、宝を見つけて帰ってこられた！"
	var kill_rate: float = float(report.souls) / maxf(1, report.visitors)
	if kill_rate > 0.72:
		stars = 1
		text = "難しすぎる！ 仲間がたくさん 倒れてしまった。"
	elif share.call("stressed") > 0.35:
		stars = 2
		text = "道がせまくて暗くて、つかれた……。もっと 歩きやすいといいのに。"
	elif share.call("bored") > 0.4:
		stars = 2
		text = "見る所が少なくて、ものたりなかった。"
	elif not taken:
		stars = 3
		text = "宝を探したけど、持ち帰れなかった。でも冒険は楽しかった。"
	elif share.call("pinch") > 0.45:
		stars = 4
		text = "危なかった！ ぎりぎりで 逃げ帰ったけど、ドキドキした。"
	elif report.avgLevel >= 10:
		stars = 5
		text = "手ごわい魔物と勝負！ 苦労したぶん、宝がうれしい。"
	elif share.call("satisfied") > 0.55:
		stars = 5
		text = "ほどよく戦えて 宝も見つかった。また来たい！"
	# いい宝を持ち帰った人は、自慢の口コミを書く。ミミックにだまされた人はこわかったと書く
	var best = null
	var rt = report.get("taken")
	if rt is Dictionary:
		for k in rt:
			var info = Core.itemInfo(k)
			if rt[k] > 0 and info != null and info.get("fame", 0) >= 1 and (best == null or info.fame > Core.itemInfo(best).fame):
				best = k
	if best != null and stars >= 2 and kill_rate <= 0.72:
		var item = Core.itemInfo(best)
		stars = maxi(stars, 5 if item.fame >= 3 else 4)
		text = "めずらしい「%s」を手に入れた！ どこにも 売っていない宝だ。" % item.name if item.get("crafted") else "%sを手に入れた！ みんなに自慢しよう。" % item.name
	elif report.get("mimics", 0) > 0 and stars >= 3:
		stars = 3
		text = "宝箱だと思ったら ミミックだった！ びっくりしたけど、話のたねになった。"
	d.reviews.push_front({"month": state.turn, "level": report.avgLevel, "stars": stars, "text": text})
	d.reviews = d.reviews.slice(0, 8)

static func pendingStoryEvent():
	if Core.truthy(state.outcome) or state.settlement != null or int(state.turn) % 3 != 2 or state.turn > Core.MAX_MONTHS:
		return null
	for e in state.eventHistory:
		if e.month == state.turn:
			return null
	var order := storyEventOrder(state.seed)
	return STORY_EVENTS[order[int(floor(state.turn / 3.0)) % order.size()]]

static func openStoryEvent() -> bool:
	if pendingStoryEvent() == null:
		return false
	state.eventOpen = true
	render()
	return true

static func _awareness(d: Dictionary) -> float:
	var a = d.get("awareness")
	return 70.0 if a == null else float(a)

static func _resolve_story_event(index: int) -> bool:
	var event = pendingStoryEvent()
	if event == null or not [0, 1].has(index):
		return false
	var quiet = null
	for d in state.dungeons:
		if quiet == null or _awareness(d) < _awareness(quiet):
			quiet = d
	if event.id == "lostChild":
		if quiet == null:
			addLog("まだダンジョンが ないので、子どもを街まで 送り届けた。")
		elif index == 1:
			var dd = null
			for d in state.dungeons:
				if Core.chestGoods(d) > 0:
					dd = d
					break
			if dd == null:
				addLog("おみやげにする 宝がありません。出口まで送ってあげよう。")
				return false
			Core.takeFromChest(dd, 1)
			dd.awareness = minf(100, _awareness(dd) + 20)
		else:
			quiet.awareness = minf(100, _awareness(quiet) + 10)
	if event.id == "oldMap":
		if index == 0:
			state.lord.power += 8
			Core.updateRank(state)
		else:
			state.material += 40
	if event.id == "rival" and index == 0:
		if state.maka < 10:
			addLog("お金が足りないので、もう一つの 選択肢を選ぼう。")
			return false
		state.maka -= 10
		for d in state.dungeons:
			Core.addBuzz(d, "rumor", 8)
	if event.id == "bargain" and index == 0:
		if state.maka < 20:
			addLog("お金が足りないので、もう一つの 選択肢を選ぼう。")
			return false
		state.maka -= 20
		state.material += 40
	if index == 0 and ["merchant", "festival"].has(event.id):
		var cost := 6 if event.id == "merchant" else 5
		if state.maka < cost:
			addLog("お金が足りないので、もう一つの 選択肢を選ぼう。")
			return false
		if event.id == "merchant":
			if state.dungeons.is_empty():
				addLog("銀貨を入れられる ダンジョンが ありません。今回は見送ろう。")
				return false
			state.dungeons[0].chest.coins += 3
		state.maka -= cost
	if event.id == "festival" and index == 0:
		state.monthEffect = {"visitors": 1.25, "level": 0}
	elif event.id == "veteran":
		state.monthEffect = {"visitors": 0.5 if index == 1 else 1, "level": 2 if index == 0 else 0}
	else:
		state.monthEffect = null
	state.eventHistory.append({"month": state.turn, "id": event.id, "choice": index})
	state.eventOpen = false
	addLog("%s：%s" % [event.title, event.choices[index]])
	return true

# 帳簿の「気になる行」で えらんだ（直すお金は その場で払う）
static func chooseSlack(how: String) -> Dictionary:
	return booked_call("event", func(): return Slack.choose(state, how))

static func resolveStoryEvent(index: int) -> bool:
	return booked_call("event", func(): return _resolve_story_event(index))

# ===== お金・ヴィータ（management.js） =====
static func vitaMonth() -> int:
	return state.settlement.month if state.settlement != null else state.turn

# 1ヴィータの売りねだん（財務部の目利きをふくむ）
static func vitaPrice(month = null) -> float:
	return Core.vitaRate(state.seed, vitaMonth() if month == null else month)

# 会社にとっての1ヴィータのねだん（経理部の目利きをふくむ）。売るときも買うときも同じ値を使う（同じ月の行き来で得をしない）
static func _vita_worth() -> float:
	return vitaPrice() * Core.deptEffect(state, "finance").soul

static func goldPrice(month = null) -> float:
	return Core.goldRate(state.seed, vitaMonth() if month == null else month)

static func vitaCash(count) -> int:
	return Core.saleCash(count, _vita_worth())

static func unsoldVitaCash() -> float:
	return vitaCash(int(state.vita))

# 両替の手数料（決算発表会の格付けがよいと安い）
static func fxFee() -> float:
	return Rating.fee(state, Core.FX.fee)

# 3つのお金の両替の画面が開くか（会話 fx を見たか、ゴールドが入る商売をはじめた）
static func fxOpen() -> bool:
	return marketReady() and (state.talksSeen.has("fx") or state.gold > 0 or state.townShop.built or state.dungeons.any(func(d): return Core.hasInn(d)))

# かえられる組み合わせ（ユーザー指示 2027-01-01）：ヴィータは人間からしか とれないので、お金でヴィータは買えない
const FX_WAYS := [["vita", "maka"], ["vita", "gold"], ["maka", "gold"], ["gold", "maka"]]

# from を n だけ to にかえると、いくつになるか（手数料をひいて切りすて。ヴィータを魔貨に売るときだけ手数料なし）
static func fxQuote(from: String, to: String, n: int) -> int:
	if not FX_WAYS.has([from, to]) or n < 1:
		return 0
	if from == "vita" and to == "maka":
		return vitaCash(n)
	var worth := {"maka": 1.0, "vita": _vita_worth(), "gold": goldPrice()}
	return int(floor(n * float(worth[from]) * (1.0 - fxFee()) / float(worth[to]) + 1e-9))

# いま from をかえられる いちばん多い数（持っている分）
static func fxMax(from: String) -> int:
	return int(floor(float(state[from])))

# 両替する。答え：{"ok", "message"}
static func exchange(from: String, to: String, n: int) -> Dictionary:
	if Core.truthy(state.outcome) or not FX_WAYS.has([from, to]):
		return {"ok": false, "message": "両替できません。"}
	if from == "maka" and state.settlement != null:
		return {"ok": false, "message": "月末の確認のあいだは、魔貨で買えません。"}
	if n < 1 or n > fxMax(from):
		return {"ok": false, "message": "その数は両替できません。"}
	var got := fxQuote(from, to, n)
	if got < 1:
		return {"ok": false, "message": "その数は両替できません。"}
	var line := "%s%sを%s%sにかえた。" % [js_str(n), Core.FX_NAMES[from], js_str(got), Core.FX_NAMES[to]]
	var ok := false
	if from == "vita" and to == "maka":
		ok = sellVita(n)
	elif from == "gold" and to == "maka":
		ok = exchangeGold(n).ok
	else:
		booked_call("goldFx" if from == "maka" else "swapFx", func():
			state[from] -= n
			state[to] += got
			syncVita())
		ok = true
	return {"ok": ok, "message": line}

# いまの波のニュース（ヴィータ・ゴールド）：今月はじまったものだけ
static func fxNewsNow() -> Array:
	var out: Array = []
	for cur in ["vita", "gold"] if fxOpen() else ["vita"]:
		var n = Core.fxNews(cur, state.seed, vitaMonth())
		if n != null:
			out.append(n)
	return out

static func syncVita() -> void:
	state.vitaValue = int(js_round(float(state.vita) * Core.VITA.base))

# 魔導掲示板が見られるか（ミルカの全画面の会話 sns を見たあと）
static func dungeonById(id):
	for d in state.dungeons:
		if d.id == id:
			return d
	return null

# ネームド冒険者の 魔導掲示板の書きこみ（今月の予定・先月の結果）
static func namedPosts() -> Array:
	var out: Array = []
	var plan = state.named.plan
	if plan != null:
		var n = Core.namedInfo(plan.id)
		var d = dungeonById(plan.dungeonId)
		if n != null and d != null:
			out.append({"user": n.name, "text": "今月は %sに行ってみる！　%s" % [d.name, "%sのダンジョンは大好きなんだ" % Core.dungeonKinds[n.kind].name if d.kind == n.kind else "どんな所かな"], "likes": 30, "named": true})
	var last = state.named.last
	if last != null and last.month == state.turn - 1:
		var n = Core.namedInfo(last.id)
		var d = dungeonById(last.dungeonId)
		var place: String = d.name if d != null else "あのダンジョン"
		var text := ""
		var user: String = n.name
		match last.result:
			"defeated":
				user = Core.SNS_USERS[0]
				text = "%sが帰ってこない……。%sは こわい所らしい" % [n.name, place]
			"satisfied", "pinch":
				text = "%s、最高だった！　みんなも行ってみて" % place
			"bored":
				text = "%s、ちょっと ものたりなかったな" % place
			"stressed":
				text = "%s、道がせまくて つかれた……" % place
			_:
				text = "%sに行ったら、お休みだった" % place
		out.append({"user": user, "text": text, "likes": 60 if last.result in ["defeated", "satisfied", "pinch"] else 15, "named": true})
	return out

# しかけの場所のうわさ（いちばん広まっている店を1つ）
static func rumorPosts() -> Array:
	var best = null
	var top := RUMOR_LOUD - 1
	for d in state.dungeons:
		for c in rumorState(d).known:
			if int(d.rumors[str(c)][1]) > top:
				top = int(d.rumors[str(c)][1])
				best = [d, c]
	if best == null:
		return []
	return [{"user": Core.SNS_USERS[1], "text": "%sの%s、もう場所覚えちゃった。次は ひっかからないよ" % [best[0].name, Core.roomParts[best[0].rooms[best[1]]].name], "likes": top}]

static func snsReady() -> bool:
	return state.talksSeen.has("sns")

# はやりの効き目を、やさしい言葉で（数字と理由）
static func trendEffectText(t: Dictionary) -> String:
	if t.is_empty():
		return ""
	var name := trendName(t)
	if t.kind == "dungeon":
		return "%sのダンジョンは 来る人 ×%s" % [name, Core.js_str(t.visit)]
	var buyable := false
	for m in MONSTERS.slice(0, marketKinds()):
		if m.id == t.target:
			buyable = true
	return "%sの仕入れ値 ×%s ／ %sを置いているダンジョンは 来る人 ×%s%s" % [name, Core.js_str(t.price), name, Core.js_str(t.visit), "" if buyable else "（%sは まだ買えない。研究で種類を増やそう）" % name]

# ミルカの 魔導掲示板の報告（いまのはやり・宣伝部の兆し・調査部の見通し）
static func snsReport() -> Array:
	var k := Core.trendKnown(state)
	var now: Dictionary = k.now
	var out: Array = []
	var name := trendName(now)
	if now.is_empty():
		out.append("今は大きなはやりは 見当たりません。" if not k.hidden else "魔導掲示板は、いつもどおりに見えます。")
	elif now.phase == "sign":
		out.append("宣伝部より ：%sの書きこみが、少し増えています。はやりの「兆し」かもしれません。今のうちに 準備すると 得をするかも。" % name)
	elif now.phase == "rumor":
		out.append("%sの「噂」が広がっています。このまま広がると、ブームに なるかもしれません。" % name)
	elif now.phase == "boom":
		out.append("空前の%sブームです！　%s。" % [name, trendEffectText(now)])
	else:
		out.append("%sブームが終わりました。値段も人気も 下がっています。持ちすぎに気をつけて。%s。" % [name, trendEffectText(now)])
	if now.has("phase") and now.phase in ["sign", "rumor"]:
		out.append("今の効き目：%s。" % trendEffectText(now))
	var plan = state.named.plan
	if plan != null:
		var n = Core.namedInfo(plan.id)
		var d = dungeonById(plan.dungeonId)
		if n != null and d != null:
			out.append("ネームド冒険者の%s（Lv%d・%s）が、今月 %sに来るようです。倒せばヴィータ%s。でも口コミが落ちます。満足させて帰せば、魔導掲示板で 宣伝してくれます。" % [n.name, n.level, "%s・%s" % [Sim.JOBS[n.job].short, Sim.TYPES[n.type].name], d.name, js_str(n.vita)])
	if k.intel or k.sneak:
		var nx: Dictionary = k.next
		out.append("%s：来月は %s。" % ["調査部の見通し" if k.intel else "お忍びで聞いた話", "大きなはやりはなさそう" if nx.is_empty() else "%sが「%s」" % [trendName(nx), nx.name]])
	if k.sneak:
		out.append("お忍びで 聞いた話：来月の ヴィータの値段は %s。" % vitaOutlook())
	elif not k.pr and not k.intel:
		out.append("宣伝部に 担当がいると 小さな兆しに、調査部に 担当がいると 来月の見通しに 気づけます。")
	elif not k.pr:
		out.append("宣伝部に担当がいると、小さな兆しにも 気づけます。")
	elif not k.intel:
		out.append("調査部に担当がいると、来月の見通しも 分かります。")
	return out

# 来月のヴィータのねだん（今月とくらべて）：上がりそう・下がりそう・あまり変わらない
static func vitaOutlook() -> String:
	var r := Core.vitaRate(state.seed, state.turn + 1) / maxf(0.001, Core.vitaRate(state.seed, state.turn))
	return "上がりそう（今売らずに待つ手もある）" if r > 1.02 else "下がりそう（売るなら今月）" if r < 0.98 else "あまり変わらなさそう"

static func marketReady() -> bool:
	return state.talksSeen.has("merchant")

# 魔貨を受け取る（あと払いがあれば先に払う）
static func receiveCash(cash: float) -> float:
	var payment := minf(cash, state.debt)
	state.debt -= payment
	state.maka += cash - payment
	state.cashSales += cash
	return payment

static func _sell_vita(count) -> bool:
	if Core.truthy(state.outcome) or not Core.is_int(count) or count < 1 or count > int(state.vita):
		return false
	var cash := vitaCash(count)
	state.vita -= count
	state.saleDraft["vita"] = 0
	var payment := receiveCash(cash)
	state.tutorial.traded = true
	syncVita()
	addLog("ヴィータを%s売って%s魔貨。あと払いを %s魔貨清算しました。" % [js_str(count), js_str(cash), js_str(payment)])
	return true

# ゴールド amount 枚を魔貨に
static func exchangeGold(amount: int) -> Dictionary:
	return booked_call("goldFx", func(): return _exchange_gold(amount))

static func _exchange_gold(amount: int) -> Dictionary:
	if Core.truthy(state.outcome) or amount < 1 or state.gold < amount:
		return {"ok": false, "message": "両替できません。"}
	var got := fxQuote("gold", "maka", amount)
	if got < 1:
		return {"ok": false, "message": "その枚数では 1魔貨にもなりません。"}
	state.gold -= amount
	receiveCash(got)
	return {"ok": true, "message": "%sゴールドを %s魔貨にかえた（手数料%d%%）。" % [js_str(amount), js_str(got), int(fxFee() * 100)]}

static func sellVita(count) -> bool:
	return booked_call("fx", func(): return _sell_vita(count))

# 月の報告の「常連の冒険者」：d.lastWalk でいちばんLvの高い人の帰り方（management.js の regularHTML）
const REGULAR_FATE := {"satisfied": "満足して帰った。「また来るよ」", "pinch": "ぎりぎりで逃げ帰った。「スリル満点だったな」", "stressed": "へとへとで帰った。「次はもっと 明るくしてくれ」", "bored": "ものたりなそうに帰った。「もう少し 見どころがほしいな」", "defeated": "……今月は、帰ってこなかった"}
const OUTCOME_SHORT := {"satisfied": "満足", "pinch": "ピンチ", "stressed": "ストレス", "bored": "ものたりない", "defeated": "倒れた"}
static func regularText(d, report: Dictionary) -> String:
	if d == null or not report.get("visitors", 0) or not (d.get("lastWalk") is Array) or not d.lastWalk.size():
		return ""
	var pool: Array = d.lastWalk.filter(func(w): return w.get("regular", false))
	var name := "常連の冒険者" if pool.size() else "いちばん強い冒険者"
	if pool.is_empty():
		pool = d.lastWalk
	var r: Dictionary = pool[0]
	for w in pool:
		if w.level > r.level:
			r = w
	return name + "（%s・Lv%s）は、%s" % [Sim.TYPES[r.type].name, js_str(r.level), REGULAR_FATE.get(r.outcome, "帰っていった")]

# 常連の知らせのうち、いちばん大事な1つ
static func patronTopNews(d: Dictionary) -> String:
	for word in ["もう来ない", "行ってしまった", "初めて", "常連になった"]:
		for t in d.patronNews:
			if t.contains(word):
				return t
	return d.patronNews[0] if d.patronNews.size() else ""

# 赤字のわけ（management.js の lossAdvice）
static func lossAdvice(r) -> String:
	if not (r is Dictionary) or r.get("profit", 0) >= 0 or not r.get("visitors", 0) or r.get("monsterCost") == null:
		return ""
	var items := [
		{"name": "やられた魔物の買い直し", "value": r.monsterCost, "tip": "冒険者に魔物が たくさんやられています。強い魔物を少し混ぜるか、宝を安くして 冒険者のLvを 下げよう"},
		{"name": "持ち帰られた宝", "value": r.treasureCost, "tip": "宝がたくさん 持ち出されています。安い宝にするか、魔物を足して 倒す割合を 少し上げよう"},
		{"name": "維持費・給料", "value": r.upkeep, "tip": "ダンジョンの維持費や給料が、今の冒険者の数には重めです。噂を流して冒険者を増やそう"},
	]
	# 大きい順（同じなら元の順。JS の安定ソート）
	var order := [0, 1, 2]
	order.sort_custom(func(a, b): return items[a].value > items[b].value if items[a].value != items[b].value else a < b)
	var top: Dictionary = items[order[0]]
	var few: bool = float(r.souls) / r.visitors < Core.sweetZone.low
	return "赤字のわけ：いちばん 大きい費用は「%s」（%s魔貨）。%s" % [top.name, js_str(top.value), "奥まで進む人が少なく、ヴィータが足りません。宝箱を奥に 置いて引きこみ、戦わせよう" if few else top.tip]

# 店の詳細「先月」の「なぜこうなった？」：結果・わけ・つぎの一手を、大事な順に WHY_MAX こまで。
# 数字は先月の記録（d.last・d.lastWalk）から。「お客」のわけだけは、いまの来やすさから（保存しない。ゲームの動きは変えない）
# {"tone": "bad"・"good", "icon", "result", "why", "fix", "go": "rooms"・"monster"・"chest"・"people"・"pr"・"town"・"shop"・"voice"・"", "cell": 場所（なければ -1）, "part": 向いたパーツ}
const WHY_MAX := 2
# 買える魔物の中に、いま置いている魔物より強いものがあるか（なければ研究をすすめる）
static func maouStronger(d: Dictionary) -> bool:
	var best := 0.0
	for k in monsterRanks():
		best = maxf(best, monsterPower(k))
	return not d.garrison.keys().any(func(k): return monsterPower(k) >= best)

static func resultWhy(d: Dictionary) -> Array:
	var last: Dictionary = d.last if d.get("last") is Dictionary else {}
	if not Core.truthy(last.get("reason")):
		return []  # まだ1か月も営業していない
	var cards: Array = []
	var add := func(weight: float, tone: String, icon: String, result: String, why: String, fix: String, go := "", cell := -1, part := "") -> void:
		cards.append({"weight": weight, "tone": tone, "icon": icon, "result": result, "why": why, "fix": fix, "go": go, "cell": cell, "part": part})
	var n := int(last.get("visitors", 0))
	if not n:
		var stop := _why_closed(d)
		add.call(100, "bad", "ui_awareness", "冒険者 0人", stop[0], stop[1], stop[2])
		return cards
	var text := String(last.reason)
	var dead := int(last.get("souls", 0))
	# ボスのけが・討伐隊・店がこわれた
	if last.get("raidLoss", 0):
		add.call(110, "bad", "ui_raid", "討伐隊が来た", "人間の警戒が高かった", "倒す人を減らす", "town")
	elif last.get("bossDown", 0) and Core.is_maou(d) and d.bossId == Core.LORD_ID:
		add.call(110, "bad", "ui_raid", "ヴェルが3回 負けた", "冒険者Lv%sが、元気なまま玉座まで来た" % js_str(last.get("avgLevel", 1)), "いちばん強い魔物に入れかえる" if maouStronger(d) else "研究で、もっと強い魔物をよぶ", "monster" if maouStronger(d) else "research")
	elif last.get("bossDown", 0) or text.contains("冒険者が強すぎて"):
		# わけは、仕入れの画面の「守り」（defenceOutlook）と 同じ見方で言う。守りが足りているのに負けたら、元気なままボスまで来ている（BOSS_BEAT_HP）
		var o := defenceOutlook(d)
		var lv := js_str(last.get("avgLevel", 1))
		if o.weak.size():
			add.call(110, "bad", "ui_raid", "ボスが負けた", "冒険者Lv%sに、魔物が弱い" % lv, "強い魔物に入れかえる", "monster")
		elif not o.ok:
			add.call(110, "bad", "ui_raid", "ボスが負けた", "冒険者Lv%sに、守りが足りない" % lv, "魔物を足す", "monster")
		else:
			add.call(110, "bad", "ui_raid", "ボスが負けた", "冒険者Lv%sが、元気なまま来た" % lv, "ボスの手前で戦わせる", "rooms", Core.roomsOf(d).find("boss"), "lair")
	# 満足度
	var score := int(last.get("satisfaction", 0))
	var counts := {"defeated": dead}
	counts.merge(outcomeCounts(last))
	var mood := Sim.mood(counts)
	var res := "満足度 %d" % score
	var need := Core.patronNeed(d)
	if score >= 70:
		var happy := int(last.get("satisfied", 0) + last.get("pinch", 0))
		if need:
			add.call(30, "good", "ui_satisfaction", res, "%d人が楽しんだ。でも常連は あきぎみ" % happy, "置き場所を あと%dか所 変える" % need, "rooms")
		else:
			add.call(30, "good", "ui_satisfaction", res, "%d人が楽しんで帰った" % happy, "この形を続ける")
	elif mood.cause == "defeated":
		add.call(90, "bad", "ui_satisfaction", res, "%d人中 %d人も倒れた。「こわい」と言われる" % [n, dead], "魔物を減らすか、奥へ（1割くらいが いちばん）", "rooms", whySpot(d, "defeated"))
		if Core.roomsOf(d).has("backtrap"):
			cards[-1].fix = "帰りのワナを減らす"
		elif Core.partUnlocked(state, "spring") and not Core.roomsOf(d).has("spring"):
			cards[-1].fix = "回復の泉を足すか、魔物を減らす"
	elif mood.cause == "stressed":
		add.call(90, "bad", "ui_satisfaction", res, "せまい・くらい道で%d人がつかれた" % int(last.get("stressed", 0)), "道を2マス幅に広げる", "rooms", whySpot(d, "stressed"), "path")
	elif mood.cause == "bored" and Core.chestLure(d) < 9:
		add.call(90, "bad", "ui_satisfaction", res, "宝が地味で、%d人が「たいくつ」" % int(last.get("bored", 0)), "いい宝を入れる" if defenceOutlook(d).ok else "見る所（かざりなど）を足す", "chest" if defenceOutlook(d).ok else "rooms")  # 守りが足りないうちは、宝を上げない
	elif mood.cause == "bored":
		add.call(90, "bad", "ui_satisfaction", res, "見る所が少なく、%d人が「たいくつ」" % int(last.get("bored", 0)), "宝箱や部屋を足す", "rooms", whySpot(d, "bored"), "treasure")
	else:
		add.call(50, "bad", "ui_satisfaction", res, "ぎりぎりで逃げた人が多い", "魔物を少しへらす", "rooms", whySpot(d, "pinch"))
	# もうけ：赤字なら、置き方のわけを先に（lossCauses。2つまで）、なければ いちばん大きい費用
	var profit = last.get("profit", 0)
	var pres := "もうけ %s%s" % ["+" if profit > 0 else "", js_str(profit)]
	var place := placeCauses(d)
	if profit < 0:
		var big := _big_cost(d)
		if big.wait:
			add.call(96, "bad", "ui_profit", pres, big.why, big.fix)
		else:
			cards.assign(cards.filter(func(c): return c.icon != "ui_satisfaction"))  # 同じ配列のまま（add が持っている）。 倒れすぎ・ものたりない は、赤字のわけの中で言う
			var causes: Array = place.slice(0, 2)
			if causes.size() < 2:
				causes.append(big)
			for i in causes.size():
				var x: Dictionary = causes[i]
				add.call(96 if i == 0 else 94, "bad", "ui_profit" if i == 0 else x.icon, pres if i == 0 else x.result, x.why if i > 0 or x.id == "cost" else "%s。%s" % [x.result, x.why], x.fix, x.go, x.cell, x.part)
	else:
		add.call(25, "good", "ui_profit", pres, "ヴィータ%s・落とし物%sゴールド" % [js_str(last.get("vita", 0)), js_str(last.get("drops", 0))], "この調子")
		# 黒字の月も、入口で逃げた・宝が手前・無傷で帰った は言う。はじめの4か月は「宝が手前」をいちばん先に
		for x in place:
			if x.id in ["rush", "shallow", "easy"]:
				add.call(97 if x.id == "shallow" and state.turn <= FIRST_LESSONS else {"rush": 70, "shallow": 65, "easy": 60}[x.id], "bad", x.icon, x.result, x.why, x.fix, x.go, x.cell, x.part)
				break
	# お客の数
	var v := visitWhy(d)
	add.call(40 if v.bad else 20, "bad" if v.bad else "good", "ui_awareness", "冒険者 %d人" % n, v.why, v.fix, v.go)
	# 中を変えた月：いちばん変わった数と、そのわけになった直し（reachChange で測ったもの）
	var ch: Dictionary = last.get("change", {}) if last.get("change") is Dictionary else {}
	var diff: Array = ch.get("diff", [])
	if diff.size() and String(diff[0].what) != "":
		var top: Dictionary = diff[0]
		add.call(95 if not top.good else 60, "good" if top.good else "bad", {"vita": "soul_normal", "reach": "ui_awareness", "down": "ui_raid", "score": "ui_satisfaction"}[top.id], scoreWords(top.id, ch.was, ch.now, int(last.get("vita", 0))), top.what, "" if top.good else "前の形に もどすのも手", "rooms", int(top.cells[0]) if top.cells.size() else -1)
		cards[-1]["cells"] = top.cells.map(func(i): return int(i))
		cards[-1]["change"] = true
		for x in diff.slice(1):  # 同じ直しで、奥まで来る人も はっきり変わっていれば そえる
			if x.id == "reach" and x.what == top.what:
				cards[-1].why += "（%s）" % scoreWords("reach", ch.was, ch.now)
	var idx: Array = range(cards.size())
	idx.sort_custom(func(a, b): return cards[a].weight > cards[b].weight if cards[a].weight != cards[b].weight else a < b)
	var out: Array = idx.slice(0, WHY_MAX).map(func(i): return cards[i])
	# 直す所がある月に「この形をつづける」と並べない（言うことが食いちがう）。良かったことだけを書く
	if out.any(func(c): return c.tone == "bad"):
		for c in out:
			if c.tone == "good":
				c.fix = ""
	return out

const FIRST_LESSONS := 4  # はじめの 宝の置き場所の案内（mendOn）が出る月まで

# することがない月の「試すと効きそうなこと」を1つ（なければ {}）。早見表（docs/manual/tricks.md）で測って効いた部品のうち、
# もう使えて、まだ置いていない物。倒れすぎ・つかれすぎのダンジョンには すすめない。cell は、先月 帰る人がいちばん多く通った床
const TRY_PARTS := [
	["backtrap", "帰る人は、ワナに油断する", "帰りのワナを1つ置く"],
	["ambush", "帰り道で、だれにも会わない", "帰り道に、伏兵の巣を1つ置く"],
	["bell", "弱い魔物は、1匹ずつ負ける", "よびがねで、魔物を集める"],
]
static func tryIdea(d: Dictionary) -> Dictionary:
	var last: Dictionary = d.last if d.get("last") is Dictionary else {}
	var n := int(last.get("visitors", 0))
	if n < 3 or float(last.get("souls", 0)) / n > Core.sweetZone.high or int(last.get("stressed", 0)) * 3 >= n:
		return {}
	var rooms := Core.roomsOf(d)
	for x in TRY_PARTS:
		if rooms.has(x[0]) or not Core.partUnlocked(state, x[0]) or x[0] == "bell" and not defenceOutlook(d).weak.size():
			continue
		var tally := {}
		var best := -1
		var start := rooms.find("entrance")
		for a in (d.lastWalk if d.get("lastWalk") is Array else []):
			for c in a.back:
				c = int(c)
				if c >= rooms.size() or rooms[c] != "path" or nearEntrance({"rooms": rooms}, c) and start >= 0:
					continue
				tally[c] = int(tally.get(c, 0)) + 1
				if best < 0 or tally[c] > tally[best]:
					best = c
		if best >= 0:
			return {"why": x[1], "fix": x[2], "go": "rooms", "cell": best, "part": x[0], "result": "ためしてみよう"}
	return {}

# 先月の「置き方のわけ」：重いものから [{id, icon, result, why, fix, go, cell, part}]。どれも先月の記録（d.last・d.lastWalk）と、いまの形から
#   rush 入口で逃げた ／ deadly 倒れすぎ ／ shallow 宝が手前 ／ easy 無傷で帰った・魔物が弱い ／ tired つかれた ／ dull たいくつ
static func placeCauses(d: Dictionary) -> Array:
	var last: Dictionary = d.last
	var n := int(last.get("visitors", 0))
	var out: Array = []
	if n <= 0:
		return out
	var rooms := Core.roomsOf(d)
	var add := func(id: String, icon: String, result: String, why: String, fix: String, go: String, cell := -1, part := "") -> void:
		out.append({"id": id, "icon": icon, "result": result, "why": why, "fix": fix, "go": go, "cell": cell, "part": part})
	var dead := int(last.get("souls", 0))
	if String(last.get("reason", "")).contains("入口の近くで いきなり"):
		add.call("rush", "return_escaped", "入口で逃げた", "入ってすぐ おそわれた", "強い魔物は奥に置く", "rooms", rooms.find("entrance"))
	if n >= 3 and float(dead) / n > Core.sweetZone.high:
		var cell := whySpot(d, "defeated")
		if nearEntrance(d, cell) and not out.size():
			add.call("deadly", "ui_raid", "入口で倒しすぎ", "%d人中 %d人も倒れて、口コミが下がる" % [n, dead], "魔物を奥に置く", "rooms", cell)
		else:
			add.call("deadly", "ui_raid", "倒しすぎ", "%d人も倒れて、口コミが下がる。1割くらいが いちばん" % dead, "魔物を減らす", "rooms", cell)
	var deep := deepShare(d)
	if chestShallow(d) and deep >= 0 and (deep <= 0.5 or deep < 0.9 and state.turn <= FIRST_LESSONS):
		var miss := roundi((1.0 - deep) * 10)
		add.call("shallow", "ui_awareness", "宝が手前", "%sが、奥まで来ずに帰った" % ("ほとんどの人" if miss >= 9 else "約%d割の人" % miss), "宝を奥に動かす", "rooms", rooms.find("treasure"), "treasure")
	var quick := int(last.get("quickLeft", 0))
	if quick * 3 >= n and n >= 3:
		if defenceOutlook(d).weak.size():
			add.call("easy", "soul_normal", "魔物が弱い", "%d人が無傷で帰った" % quick, "強い魔物に入れかえる", "monster")
		else:
			add.call("easy", "soul_normal", "ヴィータが少ない", "%d人が無傷で帰った" % quick, "奥でこわがらせる", "rooms", rooms.find("boss"), "lair")
	if int(last.get("stressed", 0)) * 3 >= n and n >= 3:
		add.call("tired", "ui_satisfaction", "つかれる道", "せまい・くらい道で %d人がつかれた" % int(last.stressed), "道を2マス幅に広げる", "rooms", whySpot(d, "stressed"), "path")
	if int(last.get("bored", 0)) * 3 >= n and n >= 3:
		add.call("dull", "ui_satisfaction", "たいくつ", "見る所が少なく、%d人がすぐ帰った" % int(last.bored), "宝箱や部屋を足す", "rooms", whySpot(d, "bored"), "treasure")
	return out

# 先月の巡回の記録（8人まで）のうち、奥（ボスの部屋）まで来た人の割合。記録がなければ -1
static func deepShare(d: Dictionary) -> float:
	var walk: Array = d.lastWalk if d.get("lastWalk") is Array else []
	if walk.is_empty():
		return -1.0
	var side := Core.bossSide(Core.roomsOf(d))
	return float(walk.filter(func(a): return a.steps.any(func(q): return side.has(int(q[0])))).size()) / walk.size()

# 入口から、魔物の巣を置いてよい近さ（5マス）より手前か
static func nearEntrance(d: Dictionary, cell: int) -> bool:
	var rooms := Core.roomsOf(d)
	var start := rooms.find("entrance")
	return cell >= 0 and start >= 0 and Sim._bfs_near(rooms, start, 5)[cell] >= 0

# 先月いちばん重かった費用と、そのへらし方。wait：いい宝のうわさを待っている（直さずに待つ）
static func _big_cost(d: Dictionary) -> Dictionary:
	var last: Dictionary = d.last
	var known: bool = float(d.awareness) >= 70  # もう知られている：宣伝しても、あまり増えない
	var lure: bool = Core.chestLure(d) > Core.itemInfo("coins").lure
	var items := [
		["魔物の買い直し", Core.or0(last.get("monsterCost")), "安い魔物にするか、宝を安く", "monster", "ui_raid"],
		["持ち帰られた宝", Core.or0(last.get("treasureCost")), "宝を安くする" if lure else "宝を奥に置いて、戦う冒険者を増やす" if chestShallow(d) else "魔物を増やしてヴィータを集める", "chest" if lure else "rooms" if chestShallow(d) else "monster", "ui_satisfaction"],
		["維持費・給料", Core.or0(last.get("upkeep")), "強い魔物と いい宝に 上げる" if known else "宣伝で冒険者を増やす" if deptOpen("pr") else "満足度を上げて冒険者を増やす", "monster" if known else "pr" if deptOpen("pr") else "", "ui_money"]]
	var top: Array = items[0]
	for it in items:
		if it[1] > top[1]:
			top = it
	if top[3] == "chest" and strongComing(d):  # いい宝のうわさは、おくれて届く。いま宝を下げると、届く前にやめてしまう
		return {"wait": true, "why": "強い冒険者は、まだ来ていない", "fix": "宝はそのままで 待つ"}
	return {"wait": false, "id": "cost", "icon": top[4], "result": "費用 %s" % js_str(top[1]), "why": "%s %s魔貨が重い" % [top[0], js_str(top[1])], "fix": top[2], "go": top[3], "cell": -1, "part": ""}

# お休みだったわけ：[わけ, つぎの一手, 行き先]
static func _why_closed(d: Dictionary) -> Array:
	if not d.integrity:
		return ["建物がこわれている", "修理する", "shop"]
	if cityAccess(d.x, d.y) == null:
		return ["街から陸の道がない", "ダンジョンを移す", "facilities"]
	if Core.person(state, d.bossId) == null:
		return ["ボスがいない", "社員をボスにする", "people"]
	if not Core.roomStats(d).ok:
		return ["中の道がつながっていない", "道をつなぐ", "rooms"]
	if not totalGarrison(d):
		return ["魔物がいない", "魔物を置く", "monster"]
	if not Core.chestGoods(d):
		return ["宝箱がからっぽ", "宝を入れる", "chest"]
	if not d.opened:
		return ["まだ公開していない", "「公開する」を押す", "main"]
	return ["先月は お休みか、だれも来なかった", "今は準備OK", ""]

# お客が多い・少ないわけ：来る人の倍率のうち、いちばん足を引っぱるもの（なければ いちばん効いているもの）
static func visitWhy(d: Dictionary) -> Dictionary:
	var near = cityAccess(d.x, d.y)
	var pr := deptOpen("pr")
	var list := [
		[Core.awarenessFactor(d), "まだダンジョンが知られていない", "ダンジョンがよく知られている", "宣伝する" if pr else "満足させて口コミを広める", "pr" if pr else "voice"],
		[float(d.rating) / 3.0, "口コミ★%.1fが低い" % d.rating, "口コミ★%.1fが高い" % d.rating, "満足度を上げる", "voice"],
		# 「◎ ちょうどよい」はなれまでは、わけに出さない（場所の札と食いちがわないように）
		[clampf(1 - maxf(0, (near.d if near != null else 800.0) - 140) / 430, 0.05, 1) if near == null or near.d > SITE_GOOD else 1.0, "街から遠い", "", "次のダンジョンは街の近くに", ""],
		[Core.rivalFactor(state, d), "ライバルに冒険者をとられた", "ライバルより人気", "満足度で勝つ", "town"],
		[Core.copyFactor(state, d), "まねっこに冒険者をとられた", "", "まねっこを買う", "town"],
		[Core.trendVisit(state, d), "はやりが終わった", "はやりに乗った", "次の はやりを見る", "guests"],
		[float(Core.roomComfort(d).visitorFactor), "入口がせまい", "", "入口を広げる", "rooms"],
		[float(Core.roomRating(d).visitorFactor), "道の形がいまひとつ", "道の形が人気", "回れる道や宝箱を足す", "rooms"],
		[float(Core.roomDanger(d).visitorFactor), "難しくて初心者が来ない", "", "このままなら強い人が来る", ""],
	]
	var low: Array = list[0]
	var high: Array = list[0]
	for it in list:
		if it[0] < low[0]:
			low = it
		if it[0] > high[0] and it[2] != "":
			high = it
	if low[0] < 0.9 or high[0] <= 1.0:
		return {"bad": true, "why": low[1], "fix": low[3], "go": low[4]}
	return {"bad": false, "why": high[2], "fix": "この調子", "go": ""}

# 先月の巡回の記録（帰り方の割合を保った8人まで）から、その帰り方がいちばん多かったマス。いまは歩けないマスなら -1
static func whySpot(d: Dictionary, outcome: String) -> int:
	var tally := {}
	var best := -1
	for a in (d.lastWalk if d.get("lastWalk") is Array else []):
		if a.outcome != outcome:
			continue
		var cell := int(a.steps[a.steps.size() - 1][0])
		if not Core.walkable(Core.roomsOf(d)[cell]):
			continue
		tally[cell] = tally.get(cell, 0) + 1
		if best < 0 or tally[cell] > tally[best]:
			best = cell
	return best

# ダンジョンの二つ名（experience.js の dungeonIdentity）
static func dungeonIdentity(d: Dictionary) -> String:
	if not d.story.months:
		return "これから育つ、新しいダンジョン"
	var rate: float = float(d.story.souls) / maxf(1, d.story.visitors)
	if rate > 0.65:
		return "命がけの難関ダンジョン"
	if float(d.story.loot) / maxf(1, d.story.visitors) >= 0.5:  # 来た人の半分より多くが、宝を持ち帰った
		return "お宝でうわさのダンジョン"
	if d.rating >= 3.5 and d.last.get("avgLevel", 0) <= 5:
		return "初心者に人気のダンジョン"
	if d.rating >= 3.8:
		return "口コミで人気のダンジョン"
	return "冒険者が腕を試すダンジョン"

# 名前をつける（management.js の rename）
const NAME_MAX := 24
static func nameOk(name: String) -> bool:
	name = name.strip_edges()
	return name != "" and name.length() <= NAME_MAX and not ["<", ">", "\"", "&"].any(func(c): return name.contains(c))

# まだ はじめの名前（第1ダンジョン）のままか：公開するときに、看板の名前をたずねる
static func unnamed(d: Dictionary) -> bool:
	return Core.re_test("^第\\d+ダンジョン$", str(d.name))

# 名前の案（いちばん近い街と、つくりの種類から）。ほかの店と同じ名前は出さない
const NAME_HEADS := ["はじまりの", "まよいの", "ひみつの", "ささやきの", "ねむらない", "ほしふる", "帰りたくない", "残業なしの"]
const NAME_TAILS := {"cave": "洞くつ", "tower": "塔", "ruin": "迷宮", "castle": "魔王城"}
static func nameIdeas(d: Dictionary) -> Array:
	var tail: String = NAME_TAILS.get(d.kind, "ダンジョン")
	var out: Array = []
	var near = null
	for c in state.map.cities:
		if near == null or Vector2(c.x - d.x, c.y - d.y).length() < Vector2(near.x - d.x, near.y - d.y).length():
			near = c
	if near != null:
		out.append("%sの%s" % [near.name, tail])
	var from := posmod(hash(str(d.id)) + int(state.seed), NAME_HEADS.size())
	for i in NAME_HEADS.size():
		out.append(NAME_HEADS[(from + i) % NAME_HEADS.size()] + tail)
	return out.filter(func(n): return not state.dungeons.any(func(o): return o.name == n))

static func renameDungeon(d: Dictionary, name: String) -> bool:
	name = name.strip_edges()
	if not nameOk(name):
		addLog("名前は１〜24文字で、文字と数字を 使ってください。")
		return false
	d.name = name
	addLog("%sという名前にしました。" % name)
	return true

# まねっこダンジョンができる（月のはじめ）。評判のいちばんいい公開中の店（まだまねされていない）のそばの陸に。
# 置ける場所がなければ、その月はできない
const COPY_NAMES := ["まねっこ洞くつ", "そっくり迷宮", "にせもの塔"]
static func spawnCopycat() -> void:
	var s: Dictionary = state
	var t: int = s.turn
	if t < Core.COPY_FROM or (t - Core.COPY_FROM) % Core.COPY_EVERY != 0 or s.copycats.size() >= Core.COPY_MAX:
		return
	var best = null
	for d in s.dungeons:
		if not d.opened or s.copycats.any(func(c): return c.from == d.id):
			continue
		if best == null or d.rating > best.rating:
			best = d
	if best == null:
		return
	var k := Core.hashText(str(best.id)) % 1000
	var start := int(floor(Core.hash01(s.seed, t, 6100 + k) * 12))
	var spot = null
	for i in 24:
		var ang := float((start + i) % 12) / 12.0 * TAU
		var r := 80.0 + 30.0 * float(i / 12)
		var p := {"x": best.x + r * M.js_cos(ang), "y": best.y + r * M.js_sin(ang)}
		if p.x <= 20 or p.y <= 20 or p.x >= WORLD_W - 20 or p.y >= WORLD_H - 20 or not isLand(p) or not inOpenLand(p):
			continue
		var near := false
		for f in s.dungeons + s.mines + s.farms + s.pharmacies + s.map.cities + s.map.ruins + s.copycats + rivalLairSpots() + Core.workSites(s):
			if distance(p, f) < (90 if s.map.cities.has(f) or s.map.ruins.has(f) else 70):
				near = true
				break
		if not near:
			spot = p
			break
	if spot == null:
		return
	var n: int = s.copycats.size()
	var size: int = int(best.size)
	var profit := int(js_round(4 + size * 3 + Core.hash01(s.seed, t, 6200 + k) * 4))
	var assets := int(js_round(Core.constructionCost(terrainAt(spot.x, spot.y), size, best.kind) * 0.6))
	s.copycats.append({"id": "copy-%d" % (n + 1), "name": COPY_NAMES[n % COPY_NAMES.size()], "x": spot.x, "y": spot.y, "kind": best.kind, "size": size, "from": best.id,
		"month": t, "owned": false, "bought": 0, "profit": profit, "upkeep": int(js_round(3 + size * 2)), "assets": assets, "goodwill": profit * Core.GOODWILL_MONTHS, "goodwillLeft": 0.0, "lastIncome": 0})
	addLog("%sのそばに、まねをした 他社のダンジョン「%s」ができた。冒険者を取られています（ダンジョン一覧で買える）。" % [best.name, COPY_NAMES[n % COPY_NAMES.size()]])

# 店の詳細の一行：まねっこに客を取られているか、子会社か
static func copyNoteText(d: Dictionary) -> String:
	for c in state.copycats:
		if c.from == d.id:
			if c.owned:
				return "子会社の「%s」は、このダンジョンの まねをしていたダンジョン。今は仲間です（先月のもうけ%d魔貨）" % [c.name, c.lastIncome]
			return "まねっこの「%s」に冒険者を取られている（来る人×%.2f）。ダンジョン一覧で%d魔貨で買うと、子会社になって 取られなくなる" % [c.name, Core.COPY_STEAL, Core.copyPrice(c)]
	return ""

# ゾルガのねぐらの地図の置き場所（game.js の rivalLairSpots）。街のそばの陸で、ダンジョンやほかのねぐらとはなす
const RIVAL_OFFSETS := [[70, 46], [-70, 46], [70, -40], [-70, -40], [0, 70], [0, -66], [100, 0], [-100, 0]]
static func rivalLairSpots() -> Array:
	if not state.talksSeen.has("rivalAppear"):
		return []
	var spots: Array = []
	for l in Core.rival(state).lairs:
		for o in RIVAL_OFFSETS:
			var p := {"x": l.x + o[0], "y": l.y + o[1]}
			if p.x <= 20 or p.y <= 20 or p.x >= WORLD_W - 20 or p.y >= WORLD_H - 20 or not isLand(p):
				continue
			var near := false
			for d in state.dungeons + spots:
				if Vector2(d.x - p.x, d.y - p.y).length() < 90:
					near = true
					break
			if near:
				continue
			var spot: Dictionary = l.duplicate()
			spot.x = p.x
			spot.y = p.y
			spots.append(spot)
			break
	return spots

static func companyCashReport() -> Dictionary:
	var income: float = state.cashSales - state.cashSalesOpening
	return {"opening": state.cashOpening, "income": income, "spent": state.cashOpening + income - state.maka, "closing": state.maka, "change": state.maka - state.cashOpening}

static var booksCloseMonth = null
static var booksMonthEnd := 0  # 精算が終わった月（0＝なし）。booked_call の終わりに、その月の帳簿をまとめる
static func _finish_settlement() -> void:
	if state.settlement == null or Core.truthy(state.outcome):
		return
	var after_payment := maxf(0, state.debt - state.maka)
	var soul_cash := unsoldVitaCash() + fxQuote("gold", "maka", int(state.gold))
	if soul_cash > 0 and marketReady() and after_payment > 0 and (after_payment >= 40 or (state.settlement.month == Core.LIMIT_MONTHS and not Core.maouNow(state))):
		state.marketOpen = true
		state.reportOpen = false
		addLog("まだ売れるヴィータ（またはゴールド）があるよ。先に魔貨にかえて、あと払いを減らそう。")
		render()
		return
	var payment := minf(state.maka, state.debt)
	state.maka -= payment
	state.debt -= payment
	var month: int = state.settlement.month
	var cash := companyCashReport()
	var report := {"month": month}
	report.merge(cash)
	state.lastCashReport = report
	booksMonthEnd = month
	if Core.closingMonth(state, month):
		booksCloseMonth = month
	state.cashOpening = state.maka
	state.cashSalesOpening = state.cashSales
	if state.debt >= 40:
		state.outcome = "経営破綻：あと払いが 40魔貨に 達しました。"
	else:
		# 目標は、達成した月にすぐクリア。めやすの月をすぎても続き、10年（LIMIT_MONTHS）でおしまい
		var goal := Core.goals(state)
		if Core.maouNow(state):  # 魔王になったら区切らない。最終話 → クリアのセーブ → そのまま続く
			if month >= Core.MAX_MONTHS:
				state.outcome = "おしまい：会社ができて 100年が たちました。"
		elif goal.won:
			state.outcome = "目標達成！「%s」を %sでクリアしました。" % [goal.config.name, Core.yearsText(month)]
		elif month >= Core.LIMIT_MONTHS:
			state.outcome = "チャレンジ終了：10年が たちました。「%s」の目標を確かめ、次に挑戦しよう。" % goal.config.name
	if Core.monthsToClose(month) == 3:
		addLog("魔界銀行：決算発表会まで、あと3か月です。")
	state.settlement = null
	state.marketOpen = false
	state.reportOpen = false
	if Core.truthy(state.outcome):
		state.scoreOpen = true
	elif marketReady():
		for n in fxNewsNow():
			addLog("ニュース：%s（%sは%s）" % [n.text, Core.FX_NAMES[n.cur], "上がりそう" if n.up else "下がりそう"])
	render()

static func finishSettlement() -> void:
	booked_call("settle", func(): _finish_settlement())

# cash 魔貨を作るのに いるゴールド（足りなければ全部）
static func goldFor(cash: float) -> int:
	var lo := 1
	var hi := int(state.gold)
	while lo < hi:
		var mid := (lo + hi) / 2
		if fxQuote("gold", "maka", mid) >= cash:
			hi = mid
		else:
			lo = mid + 1
	return hi

# 手元にのこしたい魔貨：先月の費用（魔物の買い直し・持ち帰られた宝・維持費と給料）の3か月ぶん。案内だけに使う
# 公開前・建設中のダンジョンがあれば、掘る・魔物を買う分も足す
const CASH_MONTHS := 3
const CASH_NEW_STORE := 60
static func cashNeed() -> int:
	var n := Core.fixedCosts(state)
	var fresh: bool = Core.workPending(state, "buildAt") or (state.tutorial.operated and state.dungeons.any(func(d): return not d.opened and int(d.operatingMonths) == 0))
	for d in state.dungeons:
		if d.get("last") is Dictionary:
			n += Core.or0(d.last.get("monsterCost")) + Core.or0(d.last.get("treasureCost"))
	return int(ceil(n * CASH_MONTHS)) + (CASH_NEW_STORE if fresh else 0)

static func shortfallSalePlan() -> Dictionary:
	var remaining := maxf(0, state.debt - state.maka)
	var plan: Array = []
	var have := int(state.vita)
	if remaining > 0 and have > 0 and vitaPrice() > 0:
		var count := mini(have, int(ceil(remaining / vitaPrice())))
		while count < have and vitaCash(count) < remaining:
			count += 1
		plan.append({"id": "vita", "count": count})
		remaining = maxf(0, remaining - vitaCash(count))
	return {"plan": plan, "remaining": remaining}

static func _auto_settle() -> bool:
	if state.settlement == null or Core.truthy(state.outcome) or not marketReady():
		return false
	# 先にゴールドを、足りない分だけ魔貨にかえる
	var lack := maxf(0, state.debt - state.maka)
	if lack > 0 and state.gold > 0:
		_exchange_gold(goldFor(lack))
	var result := shortfallSalePlan()
	for s in result.plan:
		sellVita(s.count)
	state.marketOpen = false
	if maxf(0, state.debt - state.maka) > 0 and unsoldVitaCash() > 0:
		return false
	finishSettlement()
	return state.settlement == null

static func autoSettle() -> bool:
	return booked_call("fx", func(): return _auto_settle())

static func _buy_materials(count) -> bool:
	if Core.truthy(state.outcome) or state.settlement != null or not Core.is_int(count) or count < 1 or count > 999:
		return false
	if state.maka < count:
		addLog("素材を買うお金が 足りません。")
		return false
	state.maka -= count
	state.material += count
	addLog("素材を%s個買いました。%s魔貨使いました。" % [js_str(count), js_str(count)])
	return true

static func buyMaterials(count) -> bool:
	return booked_call("materialBuy", func(): return _buy_materials(count))

static func _request_rescue() -> bool:
	if Core.truthy(state.outcome) or state.settlement != null or state.rescueUsed or state.mines.size() or state.material >= 32:
		return false
	state.rescueUsed = true
	state.material += 50
	var key := monsterKey(MONSTERS[0], 1)
	state.monsters[key] = state.monsters.get(key, 0) + 5
	addLog("魔界からお助け便！ 素材50個と スライム５匹を もらいました。１回だけ使えます。")
	return true

static func requestRescue() -> bool:
	return booked_call("gift", func(): return _request_rescue())

# 公開する前のチェック（中を作る → ボス → 魔物 → 宝）
static func openChecklist(d: Dictionary) -> Array:
	return [
		{"label": "中を作る（入口からボスと宝箱まで道がつながる）", "ok": Core.roomStats(d).ok},
		{"label": "ボスがいる", "ok": Core.person(state, d.bossId) != null},
		{"label": "魔物を置く", "ok": totalGarrison(d) > 0},
		{"label": "宝箱に宝を入れる", "ok": Core.chestGoods(d) > 0},
		{"label": "街から道がつながっている", "ok": cityAccess(d.x, d.y) != null},
	]

# 1つめのダンジョンを、ミルカと掘りおわってから公開するまで（魔物 → 宝 → 公開を、ひと続きにする。ユーザー指示 2027-01-01）。
# このあいだは月を進めない。ただし、お金か素材がなくて そろえられないときは、とじこめない
static func setupOn() -> bool:
	if state.dungeons.size() != 1 or not state.talksSeen.has("firstBoss") or Core.truthy(state.outcome) or state.settlement != null:
		return false
	var d: Dictionary = state.dungeons[0]
	if d.opened or int(d.operatingMonths) > 0 or not Core.roomStats(d).ok or Core.person(state, d.bossId) == null or cityAccess(d.x, d.y) == null:
		return false
	if not totalGarrison(d) and not totalMonsterStock() and state.maka < monsterBuyPrice("slime:lv1"):
		return false
	return Core.chestGoods(d) > 0 or state.material >= Core.chestItems.coins.cost

static func openDungeon(d) -> bool:
	if d == null or d.opened or Core.truthy(state.outcome) or state.settlement != null:
		return false
	for c in openChecklist(d):
		if not c.ok:
			addLog("%sはまだ公開できません：%s" % [d.name, c.label])
			return false
	d.opened = true
	addLog("%sを公開しました！ 来月から冒険者が やって来ます。" % d.name)
	return true

# はやりの名前（魔物の名前・ダンジョンの作り方の名前）と、魔導掲示板の文
static func trendName(t: Dictionary) -> String:
	if t.is_empty():
		return ""
	if t.kind == "dungeon":
		return Core.dungeonKinds[t.target].name
	for m in MONSTERS:
		if m.id == t.target:
			return m.name
	return "魔物"

static func snsText(post: Dictionary) -> String:
	if not post.get("trend", false):
		return post.text
	var name := trendName({"kind": post.kind, "target": post.target})
	return String(post.text).replace("{m}", name).replace("{k}", name)

# 魔物の相場と仕入れ値
static func marketKinds() -> int:
	return state.research.monsterTypes if state.get("research") else 1

static func monsterMarket(key: String, month = null) -> float:
	return Core.monsterMarket(state.seed, state.turn if month == null else month, parseMonsterKey(key).monster.id, marketKinds())

static func monsterBuyPrice(key: String, month = null) -> int:
	return maxi(1, int(ceil(monsterCost(key) * Core.deptEffect(state, "monster").buy * monsterMarket(key, month) - 1e-9)))

static func _buy_monsters(key: String, quantity) -> bool:
	if Core.truthy(state.outcome) or state.settlement != null:
		return false
	if not monsterRanks().has(key) or not Core.is_int(quantity) or quantity < 1 or quantity > 999:
		return false
	var cost: int = monsterBuyPrice(key) * int(quantity)
	if state.maka < cost:
		addLog("魔貨不足。必要%d。" % cost)
		return false
	state.maka -= cost
	state.monsters[key] = state.monsters.get(key, 0) + quantity
	Core.bookMonsterBuy(state, key, cost)
	addLog("仕入（%s）%d / 魔貨 %d。在庫+%s。" % [monsterLabel(key), cost, cost, js_str(quantity)])
	return true

# 飼育場で育てる魔物をえらぶ（null＝休み）。研究で買えるようになった魔物の Lv1 だけ
static func farmPlan(f: Dictionary, key: String) -> Dictionary:
	return Core.farmPlan(state, f, key, price_fn())

static func setFarm(id: String, key) -> bool:
	if key != null and not monsterRanksOf(state.research.monsterTypes, 1).has(key):
		return false
	var r: Dictionary = Core.setFarm(state, id, key)
	addLog(r.message)
	return r.ok

static func buyMonsters(key: String, quantity) -> bool:
	return booked_call("monsterBuy", func(): return _buy_monsters(key, quantity))

static func _deploy_monsters(d, key: String, quantity, withdraw := false) -> bool:
	if Core.truthy(state.outcome) or state.settlement != null or d == null or not monsterRanks().has(key) or not Core.is_int(quantity) or quantity < 1 or quantity > 999:
		return false
	var available = d.garrison.get(key, 0) if withdraw else state.monsters.get(key, 0)
	if quantity > available or (not withdraw and totalGarrison(d) + quantity > dungeonCapacity(d)):
		addLog("数量が在庫または 配置上限を 超えています。")
		return false
	var delta = -quantity if withdraw else quantity
	state.monsters[key] = state.monsters.get(key, 0) - delta
	d.garrison[key] = d.garrison.get(key, 0) + delta
	if not withdraw:
		Core.paidBack(d, "lost_" + key, quantity)
		state.tutorial.deployed = true
	addLog("%s: %s %s匹を%s。" % [d.name, monsterLabel(key), js_str(quantity), "回収" if withdraw else "配置"])
	return true

static func deployMonsters(d, key: String, quantity, withdraw := false) -> bool:
	return booked_call("deploy", func(): return _deploy_monsters(d, key, quantity, withdraw))

# 仕入れ（買うと置くを1回で）：手持ちを先に使い、足りないぶんだけ買って、その店に置く
static func stockCost(key: String, quantity: int) -> int:
	return maxi(0, quantity - int(state.monsters.get(key, 0))) * monsterBuyPrice(key)

static func stockMonsters(d, key: String, quantity: int) -> bool:
	if d == null or not monsterRanks().has(key) or quantity < 1 or totalGarrison(d) + quantity > dungeonCapacity(d) or state.maka < stockCost(key, quantity):
		return false
	var need := quantity - int(state.monsters.get(key, 0))
	if need > 0 and not buyMonsters(key, need):
		return false
	return deployMonsters(d, key, quantity)

# 先月 へった分を まとめて入れ直す（2026-12-31：毎月、店ごとに同じ買い物をくり返していた）。
# へった数は d.last の「lost_魔物」「used_宝」（数）。手で足した分は、そこから引いてある
static func restockPlan(skip := []) -> Dictionary:  # skip＝今は入れ直さないダンジョンの id
	var out := {"rows": [], "monsters": 0, "goods": 0, "maka": 0, "material": 0.0, "ok": false}
	if state.settlement != null or Core.truthy(state.outcome):
		return out
	var spare: Dictionary = state.monsters.duplicate()
	for d in state.dungeons:
		if not d.opened or not (d.get("last") is Dictionary) or skip.has(d.id):
			continue
		var room := dungeonCapacity(d) - totalGarrison(d)
		for k in d.last:
			var key := str(k)
			if key.begins_with("lost_"):
				key = key.trim_prefix("lost_")
				var n := mini(room, int(d.last[k]))
				if n <= 0 or not monsterRanks().has(key):
					continue
				room -= n
				var have := mini(n, int(spare.get(key, 0)))
				spare[key] = int(spare.get(key, 0)) - have
				out.maka += (n - have) * monsterBuyPrice(key)
				out.monsters += n
				out.rows.append({"id": d.id, "monster": key, "n": n})
			elif key.begins_with("used_"):
				key = key.trim_prefix("used_")
				if int(d.last[k]) <= 0 or not Core.chestItems.has(key):
					continue
				out.material += Core.chestItems[key].cost * int(d.last[k])
				out.goods += int(d.last[k])
				out.rows.append({"id": d.id, "item": key, "n": int(d.last[k])})
	out.ok = out.rows.size() > 0 and state.maka >= out.maka and state.material >= out.material
	return out

# 弱い魔物の入れかえ：弱い魔物を手持ちにもどし、（先月へった分もふくめて）同じ数だけ、来る冒険者に合う いちばん安い魔物を置く。
# key が "" なら、合う魔物がまだ買えない（研究が先）
static func swapPlan(d: Dictionary, level := 0) -> Dictionary:
	var out := {"n": 0, "from": "", "key": "", "maka": 0, "ok": false, "level": level if level > 0 else int(defenceOutlook(d).level)}
	var last: Dictionary = d.last if d.get("last") is Dictionary else {}
	var strong := 0
	for k in d.garrison:
		if d.garrison[k] <= 0:
			continue
		if monsterFit(k, out.level) == "weak":
			out.n += int(d.garrison[k]) + int(last.get("lost_" + str(k), 0))
			out.from = k
		else:
			strong += int(d.garrison[k])
	out.n = mini(out.n, dungeonCapacity(d) - strong)
	for k in monsterRanks():
		if monsterFit(k, out.level) == "fit" and (out.key == "" or monsterBuyPrice(k) < monsterBuyPrice(out.key)):
			out.key = k
	if out.n > 0 and out.key != "":
		out.maka = stockCost(out.key, out.n)
		out.ok = state.settlement == null and not Core.truthy(state.outcome) and state.maka >= out.maka
	return out

static func swapWeak(d: Dictionary, level := 0) -> bool:
	var plan := swapPlan(d, level)
	if not plan.ok:
		return false
	for k in d.garrison.keys():
		if d.garrison[k] > 0 and monsterFit(k, plan.level) == "weak":
			if not deployMonsters(d, k, int(d.garrison[k]), true):
				return false
			Core.paidBack(d, "lost_" + str(k), 999)  # 弱い魔物は、もう入れ直さない
	return stockMonsters(d, plan.key, plan.n)

# いい宝に替えられるか：もうかっているダンジョンに、いま買える魔物で守れる いちばんいい宝を1つ（UPGRADE_STEP Lvまで）。
# 鉄の剣から上だけ（霊薬は、銀貨と ほとんど変わらない）。魔物を替えずに宝だけ替えると赤字になる（測った数は docs/treasure-ladder-plan.md）
const UPGRADE_STEP := 4
const UPGRADE_PROFIT := 20  # 先月のもうけが これより少ないダンジョンは、宝を替えても もうからない
static func upgradePlan(d: Dictionary) -> Dictionary:
	var out := {"item": "", "level": 0, "n": 0, "swap": {}, "ok": false}
	var last: Dictionary = d.last if d.get("last") is Dictionary else {}
	if not d.opened or int(Core.or0(d.operatingMonths)) < Core.BEGINNER_MONTHS or Core.is_maou(d) or not Core.chestGoods(d) or last.get("bossDown", 0) or float(last.get("profit", 0)) < UPGRADE_PROFIT:
		return out
	var now := _guest_level(d)
	for id in ["sword", "blade", "relic"]:
		var level := guestLevelWith(d, Core.chestItems[id].lure)
		if level <= now or level > now + UPGRADE_STEP:
			continue
		var swap := swapPlan(d, level)
		if swap.key != "" and (swap.n == 0 or swap.ok):
			out.item = id
			out.level = level
			out.swap = swap
	if out.item == "":
		return out
	for k in last:
		if str(k).begins_with("used_"):
			out.n += int(last[k])
	out.n = maxi(3, out.n)
	out.ok = state.material >= (Core.chestItems[out.item].cost * out.n + treasureUse()) * 2  # 来月も 入れ直せるだけの素材がある（途中で宝がきれると、もうけが へる）
	return out

# 先月、全部のダンジョンで へった宝の素材
static func treasureUse() -> float:
	var n := 0.0
	for d in state.dungeons:
		if d.get("last") is Dictionary:
			n += float(Core.or0(d.last.get("treasureCost")))
	return n

# 入れた宝に合う冒険者が、まだ来ていない（公開してすぐは初心者だけ・宝を上げたばかり）
static func strongComing(d: Dictionary) -> bool:
	var last: Dictionary = d.last if d.get("last") is Dictionary else {}
	return int(last.get("visitors", 0)) > 0 and _guest_level(d) - int(last.get("avgLevel", 0)) >= 2

static func restockAll(skip := []) -> bool:
	var plan := restockPlan(skip)
	if not plan.ok:
		return false
	for r in plan.rows:
		var d = Core.find_dungeon(state, r.id)
		if r.has("monster"):
			stockMonsters(d, r.monster, r.n)
		else:
			placeTreasure(d, r.item, r.n)
	return true

static func placeTreasure(d, id: String, quantity) -> bool:
	if d == null:
		return false
	var result: Dictionary = coreOp("fillChest", [d.id, id, quantity])
	addLog(result.message)
	if result.ok:
		state.tutorial.treasure = true
	return result.ok

static func repairDungeon(d) -> bool:
	return booked_call("repair", func():
		if d == null or Core.locked(state) or d.integrity >= 3 or state.material < 20:
			return false
		state.material -= 20
		d.integrity = 3
		addLog("施設を修復しました。")
		return true)

static func outcomeCounts(c: Dictionary) -> Dictionary:
	return {"satisfied": c.satisfied, "pinch": c.pinch, "stressed": c.stressed, "bored": c.bored}

# 来月、宝箱を開けに来る人の数と、足りない宝の個数（[開ける人, 足りない個数]）
static func chestNeed(d: Dictionary) -> Array:
	var have := int(Core.chestGoods(d))
	var x := d
	if have <= 0:  # からっぽなら、銀貨を1つ入れたつもりで数える（宝がないと営業できず、予想が出ない）
		x = d.duplicate()
		x.chest = d.chest.duplicate()
		x.chest.coins = 1
	var f := forecastMonth(x)
	var want := int(f.treasureTaken) + int(f.chestShort)
	var short := int(f.chestShort) if have > 0 else want
	return [want, int(ceil(short / float(Core.CHEST_SERVE)))]

# 月の営業と同じ式で、乱数を使わずに来月を予想する（巡回観察の「のぞく」）
static func forecastMonth(d: Dictionary) -> Dictionary:
	return _forecast_memo("month", d, func(): return _forecastMonth(d))

static func _forecastMonth(d: Dictionary) -> Dictionary:
	var near = cityAccess(d.x, d.y)
	var boss: Dictionary = d.bossState
	var garrison := totalGarrison(d)
	var has_boss := Core.person(state, d.bossId) != null
	var rooms := Core.roomStats(d)
	var open: bool = near != null and has_boss and d.integrity > 0 and garrison > 0 and Core.chestGoods(d) > 0 and rooms.ok
	var visitors := 0
	if open:
		visitors = mini(Core.visitorCap(d, capUp(d)), int(js_round(visitDemand(d, near) * Core.roomComfort(d).visitorFactor * Core.roomRating(d).visitorFactor * Core.roomDanger(d).visitorFactor)))
	var level := adventurerLevel(d)
	var p := dungeonPowers(d, level)
	var sim := Sim.run(simInput(d, visitors, level, "preview|%s|%s" % [d.id, js_str(state.turn)]))
	var souls: int = sim.counts.defeated
	var escaped := visitors - souls
	var r := {"forecast": true, "visitors": visitors, "souls": souls, "escaped": escaped, "bossReached": sim.bossReached, "bossDown": 1 if sim.bossDown else 0, "chestShort": sim.chestShort}
	r.merge(outcomeCounts(sim.counts))
	var loss := 0
	if visitors:
		loss = maxi(1, int(js_round(escaped * level / (12 + p.total / 8) * p.effects.lossFactor * toughFactor(d) * Core.deptEffect(state, "monster").loss)))
	r.merge({"drops": js_round(Core.dropCash(d, Core.escapeDrops(sim.counts, level, int(sim.get("calm", 0))) * Core.deptEffect(state, "finance").drops)), "fees": js_round(float(sim.get("springFees", 0.0))), "avgLevel": level, "treasureTaken": sim.treasureTaken, "taken": sim.taken, "mimics": sim.mimicsBeaten + sim.mimicFalls, "monsterLoss": minf(garrison, loss), "monstersLeft": garrison - minf(garrison, loss), "goodsLeft": Core.goodsServings(sim.chestLeft), "walk": Sim.sample(sim)})
	# 予想のヴィータと収支（ヴィータはふつうの月のねだんで数える。費用は維持費・給料・やられる魔物・持ち出される宝）
	var vm := Core.vitaFromSim(sim) if open else {"hurt": 0.0, "kill": 0.0}
	var vita := int(js_round((float(vm.hurt) + float(vm.kill)) * Slack.vita(state, d)))
	var monster_cost := 0.0
	if garrison > 0:
		for key in d.garrison:
			monster_cost += float(d.garrison[key]) / garrison * monsterCost(key)
	r.vita = vita
	var stall := Core.stallMonth(state, d, sim)
	r.inn = Core.innMonth(state, d, sim)
	r.revenue = vita * Core.VITA.base + float(r.drops) + float(r.fees) + stall.sales + r.inn.gold
	var loss_cost := float(r.monsterLoss) * monster_cost * (1 - (Core.NECRO_RAISE if Core.raceHelper(state, d, "ネクロマンサー") != null else 0.0))
	var loot_cost: float = Core.chestCost(Core.chestUsed(d.chest, sim.chestLeft)) * (1 - (Core.MUMMY_GUARD if Core.raceHelper(state, d, "ミイラ") != null else 0.0))
	var spent := Slack.waste(state, d, vita * Core.VITA.base)
	r.expense = monthUpkeep(d, near.d if near != null else 800.0) + loss_cost * (1.0 - Slack.saves(d, "care")) + loot_cost * (1.0 - Slack.saves(d, "guard")) + stall.cost + spent.gift + spent.rough + spent.spend
	return r

# 店の1か月の維持費・運搬費と給料（建物がこわれていれば0）
static func monthUpkeep(d: Dictionary, distance_to_city: float) -> float:
	if d.integrity <= 0:
		return 0.0
	var logistics := ceilf(maxf(0, distance_to_city - 220) / 100)
	var torch_oil := maxf(0.0, float(Core.torchCount(d) - 2)) * 0.5
	var base_upkeep: float = 2 + d.size * 2 + logistics + torch_oil + Core.innUpkeep(d)
	if Core.staffHas(state, d, "frugal"):
		base_upkeep *= Core.Staff.FRUGAL
	return ceil((ceil(base_upkeep * Core.managerUpkeep(state, d) * Core.deptEffect(state, "finance").upkeep) + Core.salary(state, d)) * (1.0 - Slack.saves(d, "tidy")))

static func _effect_visitors() -> float:
	var e = state.get("monthEffect")
	return float(e.visitors) if e is Dictionary and e.get("visitors") else 1.0

const BOSS_DOWN_MONTHS := 2

# ===== 人間の警戒と討伐隊 =====
# 討伐隊の来やすさ（月はじめの警戒と土地のあぶなさで決まる）
static func raidChance(d: Dictionary) -> float:
	return clampf((float(d.get("threat", 0)) - 12) / 110.0 * float(TERRAIN.get(d.terrain, {}).get("danger", 1)), 0, 0.8)

# 討伐隊は前の月に予告してから来る：今月 営業したら来るかどうか。種・月・店と、月はじめの警戒で決まるので、
# 月を進める前に画面で分かり、そのとおりに来る（保存しない）。公開していない店には来ない
static func raidComing(d: Dictionary) -> bool:
	if not Core.truthy(d.get("opened")):
		return false
	var chance := raidChance(d)
	if chance <= 0:
		return false
	var rng := mulberry32((int(state.seed) * 31 + int(state.turn) * 7919 + hash(str(d.id))) & 0xFFFFFFFF)
	return _rand(rng) < chance

# 人間の警戒のわけ（店の詳細で見せる）。警戒は毎月 前の7割にへり、街の近さと倒した人の数で上がる
#   near＝街に近いので毎月ふえる分、kills＝先月 倒した人でふえた分（どちらも 目くらましの魔物・調査部の効き目をかけたあと）
static func threatInfo(d: Dictionary) -> Dictionary:
	var near = cityAccess(d.x, d.y)
	var dist: float = near.d if near != null else 800.0
	var heat: float = dungeonPowers(d, maxi(1, adventurerLevel(d))).effects.heatFactor
	var intel: float = Core.deptEffect(state, "intel").threat
	var last: Dictionary = d.get("last") if d.get("last") is Dictionary else {}
	var kills := float(last.get("souls", 0))
	return {"threat": float(d.get("threat", 0)), "near": clampf((220 - dist) / 150, 0, 1.5) * 15 * heat * intel, "kills": kills, "killHeat": kills * 0.65 * heat * intel,
		"heat": heat, "intel": intel, "chance": raidChance(d), "coming": raidComing(d)}
static var lastSims := {}
static var _month_work := {}  # 今月の店のようす（社員の経験に使う。保存しない）
static var _slack_new: Array = []   # 今月 始まるかもしれない くせ（Slack.plan）
static var _slack_wait = null  # 先月えらんだ物の、答え合わせ待ち
# 帳簿の「気になる行」を、来月のはじめに見せる物として残す：答え合わせ → 今月始まった物 → ほうっておいた物
static func _slack_note(d: Dictionary, was: Array, begun: bool, limit: int, turned: Array) -> void:
	var now := Slack.rows(d.last)
	var w = _slack_wait
	if w != null and w.d == d.id:
		if now[0] > 0:
			Slack.note(state, d, "result", w.how, w.who, w.id, w.now, now, limit, [w.out[1], turned[1]])
	elif begun:
		Slack.note(state, d, "find", "", d.slack.who, d.slack.id, was, now, limit, turned)
	elif _slack_wait == null and state.slack.case == null and Slack.due(state, d) and was[0] > 0 and now[0] > 0:
		Slack.note(state, d, "again", "", d.slack.who, d.slack.id, was, now, limit, turned)
static func operatingMonth(d: Dictionary, random: Callable) -> Dictionary:
	var boss: Dictionary = d.bossState
	# 帳簿の「気になる行」：先月の行と、今月 このダンジョンで始まるかもしれない くせ（company_slack.gd）
	var was := Slack.rows(d.last)
	var out_was := int(Core.or0(d.last.get("turned")))
	var begun := false
	var near = cityAccess(d.x, d.y)
	var distance_to_city: float = near.d if near != null else 800.0
	var garrison := totalGarrison(d)
	# ボスがけがの月も店は閉めない。ボスは休み、代わりの魔族がボスを務める（standIn）
	var injured: bool = boss.injury > 0
	var cover = coverFor(d) if injured else null
	# 討伐隊は前の月に予告してから来る（raidComing。月はじめの警戒で決まる）
	var raid_notice := raidComing(d)
	var has_boss := Core.person(state, d.bossId) != null
	var rooms := Core.roomStats(d)
	var open: bool = d.opened and near != null and has_boss and d.integrity > 0 and garrison > 0 and Core.chestGoods(d) > 0 and rooms.ok
	var demand: float = visitDemand(d, near)
	var visitors := 0
	var limit := Core.visitorCap(d, capUp(d))
	var wanted := 0
	if open:
		wanted = int(js_round(demand * Core.roomComfort(d).visitorFactor * Core.roomRating(d).visitorFactor * Core.roomDanger(d).visitorFactor * (0.9 + _rand(random) * 0.2)))
		visitors = mini(limit, wanted)
	var level := adventurerLevel(d) if visitors else 0
	var powers := dungeonPowers(d, maxi(1, level))
	var effects: Dictionary = powers.effects
	var power: float = powers.total
	var sim := Sim.run(simInput(d, visitors, maxi(1, level), int(floor(_rand(random) * 4294967296))))
	var reach := reachChange(d, level) if visitors else {}  # 宝や魔物がへる前に、同じ持ち物でくらべる
	if visitors:
		d.ranRooms = Core.packRooms(Core.roomsOf(d))
	# 点検の道具（tools/siting_report.gd）が見る、店ごとの今月の冒険者の内訳（保存しない。ゲームの動きは変えない）
	lastSims[str(d.id)] = {"byJob": sim.byJob, "byType": sim.byType, "levels": sim.adventurers.map(func(a): return a.level), "visitors": sim.visitors}
	var killed: int = sim.counts.defeated
	var escaped := visitors - killed
	# 宝：treasure_taken は持ち帰った人の数、taken・loot は へった宝の個数（1個で CHEST_SERVE 人分）
	var taken := Core.chestUsed(d.chest, sim.chestLeft)
	var treasure_taken: int = sim.treasureTaken
	for k in taken:
		d.chest[k] = int(Core.or0(d.chest[k])) - int(taken[k])
	# ミイラのわざ：持ち出される宝を取りかえす（ミミックは宝ではないので かぞえない）
	var saved_loot := {}
	if Core.raceHelper(state, d, "ミイラ") != null:
		var goods := taken.duplicate()
		goods.erase("mimic")
		saved_loot = Core.savedItems(state, d, goods, Core.MUMMY_GUARD, "mummy")
	for k in saved_loot:
		d.chest[k] = int(d.chest[k]) + saved_loot[k]
		taken[k] = int(taken[k]) - saved_loot[k]
	var guard_rate := Slack.saves(d, "guard")
	if guard_rate:
		var goods := taken.duplicate()
		goods.erase("mimic")
		var kept := Core.savedItems(state, d, goods, guard_rate, "guard")
		for k in kept:
			d.chest[k] = int(d.chest[k]) + kept[k]
			taken[k] = int(taken[k]) - kept[k]
	var mimic_cost: float = Core.or0(taken.get("mimic")) * Core.chestItems.mimic.cost
	if taken.has("mimic"):
		taken.mimic = 0
	var loot := 0
	for k in taken:
		loot += int(taken[k])
	var stolen_cost := 0.0
	var keeper := Core.deptEffect(state, "monster")
	var losses := 0.0
	if visitors:
		losses = minf(garrison, maxi(1, int(js_round(float(escaped * level) / (12 + power / 8) * effects.lossFactor * keeper.loss * toughFactor(d)))))
	var remaining := losses
	var consumed_cost := 0.0
	var lost_keys := {}
	for key in d.garrison.keys():
		var count = d.garrison[key]
		var lost := minf(count, remaining)
		d.garrison[key] -= lost
		if lost:
			lost_keys[key] = lost
		consumed_cost += lost * monsterCost(key)
		remaining -= lost
	# ネクロマンサーのわざ：やられた魔物の一部が、同じ種類のまま もどる
	var raised := {}
	if losses and Core.raceHelper(state, d, "ネクロマンサー") != null:
		raised = Core.savedItems(state, d, lost_keys, Core.NECRO_RAISE, "necro")
	for key in raised:
		d.garrison[key] += raised[key]
		lost_keys[key] -= raised[key]
		consumed_cost -= raised[key] * monsterCost(key)
	var care_rate := Slack.saves(d, "care")
	if care_rate:
		var kept := Core.savedItems(state, d, lost_keys, care_rate, "care")
		for key in kept:
			d.garrison[key] += kept[key]
			lost_keys[key] -= kept[key]
			consumed_cost -= kept[key] * monsterCost(key)
	# 魔物管理部：やられた魔物を、倉庫の手持ちから自動でうめる
	var refilled := 0
	if keeper.refill > 0:
		for key in lost_keys:
			var n := minf(state.monsters.get(key, 0), floor(lost_keys[key] * keeper.refill + 1e-9))
			if n > 0:
				state.monsters[key] -= n
				d.garrison[key] += n
				lost_keys[key] -= n
				refilled += int(n)
	var proximity := clampf((220 - distance_to_city) / 150, 0, 1.5)
	var threat_now: float = d.threat if d.get("threat") else 0.0
	d.threat = clampf((threat_now * 0.7 + (proximity * 15 + killed * 0.65) * effects.heatFactor) * Core.deptEffect(state, "intel").threat, 0, 100)
	_rand(random) # むかしはここで討伐隊を決めていた。乱数の並びを変えないために1つ使う
	var raid: bool = open and raid_notice
	var overwhelmed := visitors > 0 and level * 3 > power
	var reason: Array = []
	if effects.lossFactor < 1:
		reason.append("ねばり強い魔物（ゾンビ・ゴースト）がいて、やられる魔物が減った")
	if losses and keeper.loss < 1:
		reason.append("魔物管理部のおかげで、やられる魔物が減った")
	if losses and keeper.loss > 1:
		reason.append("魔物管理部のきびしい訓練で魔物は強いが、やられる魔物が増えた")
	if raised:
		reason.append("%sの術で、やられた魔物が%d匹 起き上がった" % [Core.raceHelper(state, d, "ネクロマンサー").name, raised.values().reduce(func(a, b): return a + b, 0)])
	if saved_loot:
		reason.append("%sが、持ち出される宝を%d個 取りかえした" % [Core.raceHelper(state, d, "ミイラ").name, saved_loot.values().reduce(func(a, b): return a + b, 0)])
	if refilled:
		reason.append("魔物管理部のおかげで、やられた魔物を手持ちから%d匹うめた" % refilled)
	elif losses and keeper.refill > 0:
		reason.append("魔物管理部が魔物をうめようとしたが、手持ちの魔物がいなかった")
	if effects.heatFactor < 1:
		reason.append("目くらましの魔物（コウモリ・ゴースト）がいて、街に目をつけられにくくなった")
	# 休んでいるボスの療養は、営業のあと1か月すすむ（代わりの強さは営業の前に決めた）
	if injured:
		boss.injury -= 1
	if raid or overwhelmed:
		# けがをするのは、その月にボスを務めた魔族（臨時の代役はけがの記録なし）
		var hurt = cover.person if injured and cover != null else boss if not injured else null
		if hurt != null:
			hurt.injury = maxi(int(hurt.injury), 1 if d.retreat == "safe" else Core.shopRest(state, d, hurt.id, 2))
			_hurt_now[hurt.id] = true
		var tg := totalGarrison(d)
		var risk_loss := minf(tg, ceil(tg * (0.15 if d.retreat == "safe" else 0.4)))
		var left := risk_loss
		for key in d.garrison.keys():
			var lost := minf(left, d.garrison[key])
			d.garrison[key] -= lost
			consumed_cost += lost * monsterCost(key)
			left -= lost
		var who := "ボス" if not injured else "代わりの%s" % cover.name if cover != null else "代わりのボス"
		reason.append(("予告どおり 人間の討伐隊がせめてきて、%sがけがをした" if raid else "冒険者が強すぎて、%sがけがをした") % who)
		if d.retreat == "safe":
			var stolen := int(ceil(Core.chestGoods(d) / 2))
			var stolen_items := Core.takeFromChest(d, stolen)
			stolen_cost = Core.chestCost(stolen_items)
			loot += stolen
			d.integrity = maxi(0, d.integrity - 1)
			reason.append("早めに逃げて ボスを守った。でも宝を%d個とられ、建物が少しこわれた" % stolen)
		else:
			reason.append("最後まで戦って、宝と建物を守った")
	var months_open: int = int(d.operatingMonths) if d.get("operatingMonths") else 0
	var boss_down: bool = sim.bossDown and months_open >= Core.BEGINNER_MONTHS
	if boss_down:
		var downed = boss if not injured else cover.person if cover != null else null
		if downed != null:
			downed.injury = maxi(int(downed.injury), Core.shopRest(state, d, downed.id, BOSS_DOWN_MONTHS))
			_hurt_now[downed.id] = true
		reason.append("冒険者がボスを倒した！ %sがけがをして、%dか月 休む（ダンジョンは代わりの魔族が開ける）" % ["ボス" if not injured else "代わりの" + String(cover.name) if cover != null else "代わりのボス", Core.restMonths(state, BOSS_DOWN_MONTHS)])
	elif sim.bossDown:
		reason.append("強い冒険者にボスが倒されかけた！ 公開したばかりなので、なんとか持ちこたえた")
	if open and not injured and boss.get("id") == Core.LORD_ID:
		boss.months += 1
		if Core.is_maou(d) and visitors > 0 and not boss.injury:
			boss.guard += 1
			reason.append("ヴェルが、魔王城を1か月守りきった！%s" % ("（%d回 立ち上がった）" % sim.bossFalls if sim.bossFalls else ""))
	# 休んだ月をかぞえる（店は代わりが開けるので、建物はいたまない）
	if injured:
		boss.absence += 1
	else:
		boss.absence = 0
	if not has_boss:
		d.bosslessMonths = (int(d.bosslessMonths) if d.get("bosslessMonths") else 0) + 1
		if d.bosslessMonths >= 2:
			d.integrity = maxi(0, d.integrity - 1)
	else:
		d.bosslessMonths = 0
	# 社員は月末にまとめて育つ（growMonth）。ここでは、店のようすと、ボスを務めた人を記録する
	var fighter = (boss if not injured else cover.person if cover != null else null) if has_boss else null
	_month_work[d.id] = {"open": open, "level": level, "hurt": raid or overwhelmed or boss_down, "safe": int(sim.counts.satisfied) + int(sim.counts.pinch), "fighter": fighter.id if fighter != null else null}
	if visitors > 0:
		d.operatingMonths = months_open + 1
	var upkeep := monthUpkeep(d, distance_to_city)
	var revenue := 0.0
	# ヴィータ（持ち主の決定 2026-12-21）：ダメージを受けて帰った人・ピンチで逃げた人からも、奥まで進んだ人ほど多くとれる。
	# 倒れた人からは、その場で上乗せがとれる。仲間に助けられた人は上乗せなし、奥で倒れた人は1.5倍。入口ですぐ帰った人からは とれない
	var carry: Dictionary = sim.get("carry", {})
	var rescued := int(carry.get("rescued", 0))
	var vm := Core.vitaFromSim(sim)
	var vita_kill: float = vm.kill
	var quick_left: int = vm.quick
	var vita_hurt: float = vm.hurt
	var vita_got := int(js_round((vita_hurt + vita_kill) * Slack.vita(state, d))) if open else 0
	# 社員の くせが始まる月：ほかの行に まぎれない候補を、先に決まった順に1つ
	var first := 0.0  # くせで 初めの月に よけいに出たお金
	if open and not raid and not overwhelmed:
		var plain := [float(visitors), float(level), vita_got * Core.VITA.base, was[3], Core.chestCost(taken) + mimic_cost, consumed_cost, upkeep]
		for c in _slack_new:
			if c.d != d.id or not Slack.clear(c.id, was, plain):
				continue
			begun = true
			var more := Slack.first(plain[Slack.KINDS[c.id].row], plain[2])
			Slack.begin(state, d, c, Slack.NAP if c.id == "nap" else 0.0 if Slack.KINDS[c.id].good else more / plain[2])
			match c.id:
				"guard":
					var goods := taken.duplicate()
					goods.erase("mimic")
					var kept := Core.savedItems(state, d, goods, Slack.GOOD_FIRST, "guard")
					for k in kept:
						d.chest[k] = int(d.chest[k]) + kept[k]
						taken[k] = int(taken[k]) - kept[k]
						loot -= int(kept[k])
				"care":
					var kept := Core.savedItems(state, d, lost_keys, Slack.GOOD_FIRST, "care")
					for key in kept:
						d.garrison[key] += kept[key]
						lost_keys[key] -= kept[key]
						consumed_cost -= kept[key] * monsterCost(key)
				"tidy": upkeep = ceil(upkeep * (1.0 - Slack.GOOD_FIRST))
				"nap": vita_got = int(js_round(vita_got * (1.0 - Slack.NAP_FIRST)))
				_: first = more
			_slack_new = []
			break
	var paid := minf(state.maka, upkeep)
	state.maka -= paid
	state.debt += upkeep - paid
	var vita_kill_i := mini(vita_got, int(js_round(vita_kill))) if open else 0
	state.vita += vita_got
	revenue = vita_got * Core.VITA.base
	revenue = js_round(revenue)
	var dropped := js_round(Core.escapeDrops(sim.counts, level, int(sim.get("calm", 0))) * Core.deptEffect(state, "finance").drops) if open else 0.0
	# 落とし物の扱い（改善指示3）：売る＝現金／宝箱にもどす＝次の冒険者のえさ／街に返す＝知名度が上がり警戒が下がる
	var drop_use := Core.useDrops(d, dropped, state.get("townShop"))
	# 有料の回復泉の料金（改善指示5）も、その場の現金（帳簿は落とし物と同じ）
	var fees: float = js_round(float(sim.get("springFees", 0.0))) if open else 0.0
	# そのうち、ふれあい広場のおみやげの代金（社員の道の道具）
	var tips: float = minf(fees, js_round(int(sim.tools.plaza) * Sim.PLAZA_TIP)) if open else 0.0
	var drops := int(js_round(drop_use.cash))  # 落とし物は人間の物なので、売るとゴールドが入る（ユーザー指示 2026-12-29）
	state.gold = int(state.gold) + drops
	if fees:
		receiveCash(fees)
	# 売店の回復薬：売上と仕入れ（売れた分だけ仕入れる）。お金はその場で動く
	var stall := Core.stallMonth(state, d, sim) if open else {"sales": 0.0, "cost": 0.0, "cureSales": 0.0, "cureCost": 0.0}
	if stall.sales - stall.cost:
		receiveCash(stall.sales - stall.cost)
	reason.append_array(stallReasons(d, sim, stall) if visitors else [])
	# 生還者の宿：宿代はゴールドで入る（手元の魔貨はふえない）
	var inn := Core.innMonth(state, d, sim if open else {})
	state.gold = int(state.gold) + inn.gold
	reason.append_array(innReasons(d, inn) if visitors else [])
	if visitors and d.tonic != "":
		reason.append("強壮薬で、魔物が元気いっぱいだった（来月はつかれる）" if d.tonic == "on" else "強壮薬のつかれで、魔物が弱かった")
	if fees - tips > 0:
		reason.append("有料の回復泉で%s魔貨の料金が入った" % js_str(fees - tips))
	if tips > 0:
		reason.append("ふれあい広場のおみやげが%s魔貨売れた" % js_str(tips))
	if open and int(sim.get("photos", 0)):
		reason.append("出口の記念撮影で%d人が写真をとり、口コミが上がった" % int(sim.photos))
	if drop_use.goods and d.dropPolicy == "shop":
		reason.append("落とし物を%s" % drop_use.text)
	elif drop_use.goods:
		reason.append("落とし物を宝箱にもどした（%s）" % drop_use.text)
	elif drop_use.returned:
		reason.append("落とし物を街に返した（知名度＋%s・警戒−%s）" % [js_str(drop_use.aware), js_str(drop_use.calm)])
	var mood := Sim.mood(sim.counts)
	var satisfied: int = mood.score if visitors else 0
	# いい宝を持ち帰った人が自慢して、評判と知名度が上がる
	var fame := Core.chestFame(taken)
	# 来た人の口コミ（直近50人の平均が評価）。倒しすぎの「こわい」口コミは宣伝部の広報でへる
	var guard: float = Core.deptEffect(state, "pr").guard
	var rating_before: float = d.rating
	var scary := 0
	if visitors:
		var month_reviews := Core.monthReviews(sim.counts, treasure_taken, guard, str(d.id), int(state.turn), int(sim.get("earlyFled", 0)) + int(sim.get("sour", 0)), int(sim.stall.gouged) + inn.gouged, int(sim.get("photos", 0)) + int(sim.stall.kind) * Core.STALL_TALK + inn.relaxed + (int(Core.js_round(visitors * Core.Staff.CHARM)) if ["clerk", "host"].any(func(r): return Core.hasTrait(Core.person(state, d.get(r + "Id")), "charm")) else 0))
		scary = month_reviews.size() - int(sim.counts.satisfied + sim.counts.pinch + sim.counts.bored + sim.counts.stressed)
		Core.addReviews(d, month_reviews)
	Core.updateAwareness(d, visitors, escaped, satisfied)
	if fame:
		Core.addBuzz(d, "fame", minf(12, fame))
	if visitors:
		reason.push_front("満足度%d（%s）" % [satisfied, mood.label])
		match Core.thrillKind(float(killed) / visitors):
			"dull": reason.append("だれも倒れない安全すぎるダンジョンで、「つまらない」と口コミが広まりにくい")
			"thrill": reason.append("倒れる人が少しいる「危ないけど面白いダンジョン」として、口コミがよく広まった")
			"scary": reason.append("倒れる人が多く「こわいダンジョン」として、口コミが広まりにくい")
		if vita_got > 0:
			reason.append("ヴィータ%s（ダメージを受けて帰った人から%s・倒した人の上乗せ%s）" % [js_str(vita_got), js_str(vita_got - vita_kill_i), js_str(vita_kill_i)])
		if float(vm.warn) < 1.0:
			reason.append("倒しすぎて人間が警戒し、お守りでヴィータを守った（とれる量が%d%%減った）" % int(js_round((1.0 - float(vm.warn)) * 100)))
		if quick_left * 3 >= visitors and visitors >= 3:
			reason.append("%d人はダメージを受けずに帰り、ヴィータはとれなかった（奥で戦わせると集まる）" % quick_left)
		if int(sim.get("earlyFled", 0)) > 0:
			reason.append("入口の近くで いきなり 襲われた%d人が 逃げ出した（ヴィータはとれず、口コミが悪い。強い魔物は奥に置こう）" % int(sim.earlyFled))
		if rescued:
			reason.append("倒れた%d人は、仲間が連れ帰った（上乗せは とれない）" % rescued)
		if int(sim.counts.pinch) > 0 and drops > 0:
			reason.append("ピンチで逃げた%d人が、あわてて装備やお金を落としていった" % int(sim.counts.pinch))
	if not rooms.ok:
		reason.append("ダンジョンの中の道がつながっていないので、お休み（%s）" % rooms.problem)
	if visitors:
		var chain_txt: Array = []
		for k in Sim.CHAIN_IDS:
			if int(sim.chains[k]) > 0:
				chain_txt.append("%s%d人" % [Core.CHAIN_INFO[k].name, int(sim.chains[k])])
		if chain_txt.size():
			reason.append("連携が決まった：" + "・".join(chain_txt))
		if int(sim.wary) > 0:
			reason.append("%d人が「これ以上は危ない」と考えて引き返した%s" % [int(sim.wary), "（うち%d人は 楽しむ前だったので 口コミが悪い。入口の近くの魔物を 減らそう）" % int(sim.sour) if int(sim.sour) else ""])
		if int(sim.parties) > 0:
			var team_txt: Array = []
			for k in [["covers", "戦士がかばう"], ["healed", "僧侶が仲間を回復"], ["parted", "仲間からはぐれる"]]:
				if int(sim[k[0]]) > 0:
					team_txt.append("%s%d回" % [k[1], int(sim[k[0]])])
			reason.append("3人組のパーティが%d組来た%s" % [int(sim.parties), "（%s）" % "・".join(team_txt) if team_txt.size() else ""])
		var miss := wishMissed(sim)
		if miss != "":
			reason.append(WISH_ADVICE[miss][0] + WISH_ADVICE[miss][1])
		var ways := Core.wayText(sim.wayWhy)
		if ways != "":
			reason.append("分かれ道で、%sを選んだ" % ways)
		if int(sim.lost) > 0:
			reason.append("帰り道で%d人が迷った%s" % [int(sim.lost), "（%d回、巣の魔物に出くわした）" % int(sim.lostFights) if int(sim.lostFights) else ""])
		if int(sim.knew) > 0:
			reason.append("うわさで場所を知っていて、しかけを%d回よけられた（場所を変えると、また きくよ）" % int(sim.knew))
		if int(sim.duped) > 0:
			reason.append("古いうわさを信じた%d人が油断して、ワナにかかった" % int(sim.duped))
		if int(sim.greed) > 0:
			reason.append("欲が出た%d人が、危ないのに奥へ進んだ%s" % [int(sim.greed), "（%d人は、そのあとピンチになるか倒れた）" % int(sim.fooled) if int(sim.fooled) else ""])
		if int(sim.homeTraps) + int(sim.homeFights) > 0:
			reason.append("帰り道のしかけが%d回きまった%s" % [int(sim.homeTraps) + int(sim.homeFights), "（%d人が倒れた）" % int(sim.homeFalls) if int(sim.homeFalls) else ""])
		var g: Dictionary = sim.gims
		var tricks: Array = [["boo", "おどかし像に%d人がおどろいた"], ["bell", "よびがねで%d人の所へ魔物が集まった"], ["fade", "あかりが消えて%d人があわてた"]].filter(func(e): return int(g[e[0]]) > 0).map(func(e): return e[1] % int(g[e[0]]))
		if tricks.size():
			reason.append("・".join(tricks))
		if int(sim.chestShort) > 0:
			reason.append("宝が売り切れて、%d人が からっぽの宝箱を見た（全員分あると、口コミが上がる）" % int(sim.chestShort))
		if int(sim.emptied) > 0:
			reason.append("魔物がいなくなった巣が%dか所あった（控えの魔物を増やそう）" % int(sim.emptied))
		if int(sim.againstWind) > 0:
			reason.append("風の道や一方通行の扉のせいで帰り道がなく、%d人が風にさからって つかれて帰った（ぐるっと回れる道にしよう）" % int(sim.againstWind))
	if visitors and float(sim.counts.stressed) / maxi(1, escaped) > 0.3:
		reason.append("せまい・くらい道でストレスがたまり、とちゅうで帰る人が多かった")
	if visitors and float(sim.counts.bored) / maxi(1, escaped) > 0.35:
		reason.append("宝箱の中身が地味で、ものたりなくて帰る人が多かった" if Core.chestLure(d) < 9 and sim.treasureTaken else "見る所が少なく、ものたりなくて帰る人が多かった")
	if fame:
		reason.append("%sを持ち帰った冒険者が自慢して、知名度が上がった" % Core.chestText(taken))
	if sim.mimicsBeaten + sim.mimicFalls:
		reason.append("ミミックが%d回おそいかかった%s" % [sim.mimicsBeaten + sim.mimicFalls, "（%d人が倒れた）" % sim.mimicFalls if sim.mimicFalls else ""])
	if not d.opened:
		reason.append("まだ公開していないので、冒険者は来ません。準備ができたら「公開する」を押そう")
	if not garrison:
		reason.append("魔物がいないので、お休み")
	if not has_boss:
		reason.append("ボスが不在で休業。社員名簿から任命しよう")
	if near == null:
		reason.append("街から陸の道がつながらず、冒険者が来られません")
	if not Core.chestGoods(d):
		reason.append("宝箱がからっぽ。宝を入れよう")
	if injured and not open:
		reason.append("ボスの%sはけがで休養中（%s）" % [boss.name, "あと%dか月" % int(boss.injury) if boss.injury > 0 else "来月から復帰"])
	elif injured and cover != null:
		reason.append("ボスの%sはけがで休養中（%s）。%sが代わりに ボスを務めた%s" % [boss.name, "あと%dか月" % int(boss.injury) if boss.injury > 0 else "来月から復帰", "非番の%s" % cover.name if cover.person != null and not cover.sub else "サブボスの%s" % cover.name if cover.sub else "臨時の代役", "（代役は弱いので、非番の魔族を雇っておくと安心）" if cover.person == null else ""])
	if raid_notice and not raid:
		reason.append("討伐隊は来るはずだったが、ダンジョンを開けていなかったので来なかった")
	if distance_to_city > 380:
		reason.append("街から遠いので、冒険者が少なく、運ぶお金も多くかかる")
	if visitors and scary > 0:
		reason.append("倒しすぎて「こわいダンジョン」の口コミが%d件ついた%s" % [scary, "（宣伝部の広報のおかげで、%d%%減った）" % int(js_round(guard * 100)) if guard else ""])
	if visitors and absf(d.rating - rating_before) >= 0.1:
		reason.append("口コミ ★%.1f → ★%.1f（直近%d人の平均）" % [rating_before, d.rating, d.scores.size()])
	if state.debt:
		reason.append("あと払いが残っている")
	if not d.integrity:
		reason.append("建物がこわれた。修理しよう")
	var treasure_cost: float = Core.chestCost(taken) + stolen_cost + mimic_cost
	# 社員の くせで よけいに出たお金（宝・魔物・維持費の どの行に出るかは、くせで決まる）
	var spent := Slack.waste(state, d, revenue)
	if first:
		spent[d.slack.id] = first
	var spent_all: float = spent.gift + spent.rough + spent.spend
	if spent_all:
		treasure_cost += spent.gift
		consumed_cost += spent.rough
		upkeep += spent.spend
		var now_paid := minf(state.maka, spent_all)
		state.maka -= now_paid
		state.debt += spent_all - now_paid
	if open:
		reason.append_array(Slack.reasons(d, spent, begun))
	var cost: float = consumed_cost + treasure_cost + upkeep + stall.cost
	# 宝箱・街の棚にまわした落とし物も、その月のかせぎ（帳簿の「掘り出し物」と同じ）。棚が売れたときは もうけ分だけが足される
	var income: float = revenue + drops + fees + drop_use.goods + stall.sales + inn.gold
	d.last = {"visitors": visitors, "escaped": escaped, "souls": killed, "rescued": rescued, "avgLevel": level, "revenue": revenue, "vita": vita_got, "vitaKill": vita_kill_i, "vitaHurt": vita_got - vita_kill_i, "quickLeft": quick_left, "drops": drops, "fees": fees, "cost": cost, "profit": income - cost,
		"margin": js_round((income - cost) / income * 100) if income else 0.0, "upkeep": upkeep, "monsterCost": consumed_cost, "treasureCost": treasure_cost, "monsterLoss": garrison - totalGarrison(d),
		"monstersLeft": totalGarrison(d), "goodsLeft": Core.goodsServings(sim.chestLeft),  # 営業が終わったときの残り（宝は人数分）。巡回の左上に出す
		"treasureLoss": loot, "treasureTaken": treasure_taken, "taken": taken, "mimics": sim.mimicsBeaten + sim.mimicFalls, "fame": fame, "raidLoss": 1 if raid else 0, "bossReached": sim.bossReached, "bossDown": 1 if boss_down else 0, "satisfaction": satisfied, "turned": maxi(0, wanted - limit)}
	d.last.merge(outcomeCounts(sim.counts))
	d.last.merge({"stallSold": int(sim.stall.sold), "stallSales": stall.sales, "stallCost": stall.cost, "stallCures": int(sim.stall.cures), "innGuests": inn.guests, "innGold": inn.gold})
	# 連携が決まった人数と、社員の道の道具を通った人数（月の報告・社員のひとこと）
	for k in sim.chains:
		d.last["chain_" + k] = int(sim.chains[k])
	for k in sim.tools:
		d.last["tool_" + k] = int(sim.tools[k])
	d.last.merge({"awareness": d.awareness, "refilled": refilled, "rareValue": drop_use.goods, "reason": _cap_text(" / ".join(reason)) if reason.size() else "冒険者と魔物の強さがちょうどいい"})
	d.last.merge(reach)
	_slack_note(d, was, begun, limit, [out_was, d.last.turned])
	for k in lost_keys:
		d.last["lost_" + str(k)] = int(lost_keys[k])
	for k in taken:
		if Core.chestItems.has(k) and int(taken[k]) > 0:
			d.last["used_" + str(k)] = int(taken[k])
	d.lastWalk = Sim.sample(sim)
	if visitors:
		d.rumors = Sim.spreadRumor(d.rumors, Core.roomsOf(d), sim.told)
	d.patronNews = Core.patronMonth(state, d, sim)
	var report := {"name": d.name}
	report.merge(d.last)
	recordExperience(d, report)
	return report

# 宿の今月のようす（月の報告のわけ）
static func innReasons(d: Dictionary, inn: Dictionary) -> Array:
	if not Core.hasInn(d):
		return []
	if Core.innHost(state, d).is_empty():
		return ["生還者の宿は店主がいなくて、休みだった（社員名簿で宿の店主を任命しよう）"]
	if not inn.guests:
		return ["生還者の宿には、だれも泊まらなかった（けがをして帰る人がいると泊まる）"]
	var out := ["生還者の宿に、けがをした%d人が泊まった（宿代%dゴールド）%s" % [inn.guests, inn.gold, "。高い宿代で、口コミが下がった" if inn.gouged else "。「いい湯だった」と口コミが上がった" if inn.relaxed else ""]]
	if inn.full:
		out.append("宿が満室で、%d人が泊まれなかった" % inn.full)
	return out

# 売店の今月のようす（月の報告のわけ）
static func stallReasons(d: Dictionary, sim: Dictionary, stall: Dictionary) -> Array:
	if not Core.hasStall(d):
		return []
	if Core.stallInput(state, d).is_empty():
		return ["売店は店番がいなくて、しまっていた（社員名簿で店番を任命しよう）"]
	var out: Array = []
	var st: Dictionary = sim.stall
	if st.sold:
		out.append("売店で回復薬が%d個売れた（売上%s・仕入れ%s魔貨）%s" % [int(st.sold), js_str(stall.sales - stall.cureSales), js_str(stall.cost - stall.cureCost), "。足もとを見られた 人の口コミが 下がった" if st.gouged else "。「親切なダンジョンだ」と口コミが上がった" if st.kind else ""])
	if st.cures:
		out.append("解毒薬が%d個売れた（売上%s・仕入れ%s魔貨）" % [int(st.cures), js_str(stall.cureSales), js_str(stall.cureCost)])
	elif sim.get("poisoned", 0) and Core.stallInput(state, d).get("cure", 0.0) <= 0:
		out.append("毒にかかった人が %d人いた。魔導薬局を建てるか、店番が「%s」なら、解毒薬を売れた" % [int(sim.poisoned), Core.LICENSES.herbalist.name])
	if st.soldOut:
		out.append("回復薬が売り切れて、%d人が買えなかった（値段を上げると、本当に困っている人に届く）" % int(st.soldOut))
	if st.refused * 2 > st.sold and st.refused >= 3:
		out.append("売店で%d人が「高すぎる」とあきらめた（値段を下げるか、もっと弱る所に売店を置こう）" % int(st.refused))
	if st.scared:
		out.append("売店のそばに魔物がいて、%d人がこわくて買い物できなかった（巣から4歩はなそう）" % int(st.scared))
	if out.is_empty():
		out.append("売店には、弱った人が来なかった（元気な冒険者は 回復薬を買わない。魔物やワナの あとに置こう）")
	return out

# 冒険者の評価：直近50人の口コミの平均 d.rating（小数第1位まで）と、絵の星（整数）、よい所・わるい所の短い理由（保存しない）。
# 公開前は星0。理由は先月の結果（満足度・帰り方・持ち帰った宝）と、いまの形・宝箱から。それぞれ多くて3つ
const STAR_REASONS_MAX := 3
static func starReview(d: Dictionary) -> Dictionary:
	if not Core.truthy(d.get("opened")):
		return {"stars": 0, "rating": float(d.rating), "count": d.scores.size(), "good": [], "bad": ["まだ公開していない"]}
	var good: Array = []
	var bad: Array = []
	var last: Dictionary = d.last
	var visitors := int(last.get("visitors", 0))
	if not d.integrity:
		bad.append("こわれていて入れない")
	var rooms := Core.roomStats(d)
	if not rooms.ok:
		bad.append("中の道がつながっていない（お休み）")
	if visitors:
		var counts := {"defeated": int(last.get("souls", 0)), "satisfied": int(last.get("satisfied", 0)), "pinch": int(last.get("pinch", 0)), "stressed": int(last.get("stressed", 0)), "bored": int(last.get("bored", 0))}
		var mood := Sim.mood(counts)
		var escaped := maxi(1, int(last.get("escaped", visitors - counts.defeated)))
		if mood.score >= 70:
			good.append("先月の満足度%d：楽しんで帰る人が多い" % mood.score)
		if mood.cause == "defeated" and float(counts.defeated) / visitors > Sim.KILL_LINE:
			bad.append("倒される人が多く、こわいダンジョンと思われている")
		if float(counts.stressed) / escaped > 0.3:
			bad.append("せまい・くらい道で つかれて帰る人が多い")
		if float(counts.bored) / escaped > 0.35:
			bad.append("見る所が少なく、ものたりない")
		if Core.or0(last.get("fame", 0)) > 0:
			good.append("持ち帰った宝を自慢してくれている")
	else:
		bad.append("先月は冒険者が来なかった" if d.scores.size() else "まだ冒険者が来ていない（口コミがない）")
	if rooms.ok:
		var rr := Core.roomRating(d)
		if rr.stars >= 4:
			good.append("道の形がいい（形の評価★%d）" % rr.stars)
		elif rr.stars <= 2:
			bad.append("道の形がいまひとつ（形の評価★%d）" % rr.stars)
	var lure := Core.chestLure(d)
	if lure >= 12:
		good.append("宝箱の中身が豪華")
	elif Core.chestGoods(d) and lure < 8:
		bad.append("宝箱の中身が地味")
	return {"stars": starCount(d), "rating": float(d.rating), "count": d.scores.size(), "good": good.slice(0, STAR_REASONS_MAX), "bad": bad.slice(0, STAR_REASONS_MAX)}

# 星の数だけ（地図に毎回描くので、形の計算をしない軽い方）
static func starCount(d: Dictionary) -> int:
	return clampi(int(js_round(d.rating)), 1, 5) if Core.truthy(d.get("opened")) else 0

static func starText(n: int) -> String:
	return "★".repeat(n) + "☆".repeat(5 - n)

# ネームド冒険者：その月に来る予定の人が、店の中を1人で歩いた結果で決まる（月の営業のあと）
const NAMED_RESULT_TEXT := {"defeated": "倒れて、ヴィータになった", "satisfied": "満足して帰った", "pinch": "ピンチを切りぬけて、楽しそうに帰った", "bored": "ものたりなくて帰った", "stressed": "つかれて とちゅうで帰った", "closed": "ダンジョンがお休みで、入れずに帰った"}
static func resolveNamed() -> void:
	var plan = state.named.plan
	state.named.plan = null
	if plan == null:
		return
	var n = Core.namedInfo(plan.id)
	var idx := -1
	for i in state.dungeons.size():
		if state.dungeons[i].id == plan.dungeonId:
			idx = i
	if n == null or idx < 0:
		return
	var d: Dictionary = state.dungeons[idx]
	var rep: Dictionary = state.monthReport[idx]
	var result := "closed"
	if rep.visitors > 0:
		var input := simInput(d, 1, n.level, "named|%s|%s" % [n.id, js_str(state.turn)])
		input.patrons = []
		input.mix = {"treasure": 0.0, "fighter": 0.0, "explorer": 0.0}
		input.mix[n.type] = 1.0
		input.job = n.job
		var sim := Sim.run(input)
		for k in ["defeated", "satisfied", "pinch", "stressed", "bored"]:
			if int(sim.counts.get(k, 0)) > 0:
				result = k
				break
	var fx := Core.applyNamed(state, d, n.id, result)
	var text := namedResultText(n, result, fx)
	rep.reason = _cap_text("%s / %s" % [text, rep.reason])
	d.last.reason = rep.reason
	addLog("%sで、%s" % [d.name, text])

static func namedResultText(n: Dictionary, result: String, fx: Dictionary) -> String:
	var t := "ネームド冒険者の%s（Lv%d）が%s" % [n.name, n.level, NAMED_RESULT_TEXT[result]]
	if result == "defeated":
		return t + "。ヴィータが %s手に入ったが、うわさが広まって 口コミ%s・知名度%s" % [js_str(n.vita), js_str(fx.rating), js_str(fx.awareness)]
	if result in ["satisfied", "pinch"]:
		return t + "。魔導掲示板で 宣伝してくれた（口コミ+%s・知名度+%s）" % [js_str(fx.rating), js_str(fx.awareness)]
	if result == "closed":
		return t
	return t + "。魔導掲示板に 少しわるい口コミ（知名度%s）" % js_str(fx.awareness)

static func _sum_profit() -> float:
	var n := 0.0
	for r in state.monthReport:
		n += r.profit
	return n

static func advanceMonth() -> void:
	prepareCompany()
	if Core.truthy(state.outcome):
		return
	if state.settlement != null:
		state.marketOpen = false
		state.reportOpen = true
		render()
		return
	if openStoryEvent():
		return
	if state.exam != null:  # 試験の途中で月を進めたときは、そのまま結果を出す
		addLog(Core.finishExam(state).message)
	var random := mulberry32(int(state.seed) + int(state.turn) * 7919)
	var books_before := Core.bookSnap(state, price_fn())
	var souls_before: float = Core.balanceSheet(state, price_fn()).souls
	var reports: Array = []
	state.works.news = []
	var buzz := {}
	for d in state.dungeons:
		buzz[d.id] = Core.buzzDue(d)
	_hurt_now = {}
	_month_covers = {}
	_month_work = {}
	_slack_wait = Slack.waiting(state)
	_slack_new = Slack.plan(state)
	for d in state.dungeons:
		_month_covers[d.id] = Core.standIn(state, d)
	for d in state.dungeons:
		reports.append(operatingMonth(d, random))
	for d in state.dungeons:
		if buzz.has(d.id):
			Core.buzzSpread(d, buzz[d.id])
	_month_covers = {}
	Core.tonicMonth(state)
	state.monthReport = reports
	resolveNamed()
	# 部の担当の月給（会社全体の費用）と、宣伝部の毎月の宣伝
	var craft_pay := Core.deptWage(state)
	var pr_auto: float = Core.deptEffect(state, "pr").auto
	if pr_auto:
		for d in state.dungeons:
			if d.opened:
				d.awareness = minf(100, _awareness(d) + pr_auto)
	var hunts := Core.roleSynergy(state)
	if hunts.size():
		for d in state.dungeons:
			if hunts.has(d.id):
				d.awareness = minf(100, _awareness(d) + Core.ROLE_SYNERGY)
		addLog("やさしいダンジョンで腕を 上げた冒険者が、本気のダンジョンをめざしている（本気のダンジョンの知名度＋%s）。" % js_str(Core.ROLE_SYNERGY))
	if craft_pay:
		var paid := minf(state.maka, craft_pay)
		state.maka -= paid
		state.debt += craft_pay - paid
		state.cumulativeProfit -= craft_pay
	# 社員が育つ。月給が上がるのは、今月の給料を払ったあと（来月の分から）
	Core.growMonth(state, _month_work)
	var active := {}
	for d in state.dungeons:
		active[d.bossId] = true
	for p in state.people + ([state.throne] if state.get("throne") != null else []):
		if not active.has(p.id) and p.injury > 0 and not _hurt_now.has(p.id):
			p.injury -= 1
	_hurt_now = {}
	if _sum_profit() > 0:
		state.stats.profitableMonths += 1
	state.monthEffect = null
	state.cumulativeProfit += _sum_profit()
	for mine in state.mines:
		state.material += mine.yield
		mine.total += mine.yield
	# 子会社：もうけを受けとり、のれんを償却する
	var subs := Core.subsidiaryMonth(state, int(state.turn))
	if subs.income:
		receiveCash(subs.income)
	for line in subs.lines:
		addLog(line)
	state.cumulativeProfit += subs.income - subs.amort
	# 街の店：棚の回収品が売れる（改善指示7）
	var shop := Core.townShopMonth(state)
	for line in shop.lines:
		addLog(line)
	state.cumulativeProfit += shop.gain
	# 魔物飼育場：エサをやり、育った魔物が手持ちに入る（今月の営業のあとなので、店に置けるのは来月から）
	var farm := Core.farmMonth(state, price_fn())
	for line in farm.lines:
		addLog(line)
	# 社員の探索と、町のにぎわい
	var trip_before: Dictionary = Core.bookSnap(state, price_fn())
	for line in Core.tripMonth(state, MONSTERS.slice(0, int(state.research.monsterTypes))):
		addLog(line)
	var trip_gain: float = Core.bookSnap(state, price_fn()).equity - trip_before.equity
	var liked: Array = []
	for r in state.dungeons.filter(func(d): return d.opened and Core.or0(d.last.get("visitors")) > 0 and float(d.rating) >= Core.TOWN_STAR):
		var route = cityAccess(r.x, r.y)
		if route != null:
			liked.append(route.city)
	state.townNews = Core.townMonth(state, liked)
	for line in state.townNews:
		addLog(line)
	bookMonth(books_before, souls_before, craft_pay, subs, shop, farm, trip_gain)
	if not state.tutorial.operated:
		state.tutorial.operated = state.monthReport.any(func(r): return r.visitors > 0)
	syncVita()
	var completed: int = state.turn
	state.turn += 1
	Core.planNamed(state)
	spawnCopycat()
	state.settlement = {"month": completed}
	if Core.recruitOpen(state):
		addLog("社員の募集に、%d人の応募がありました。「社員」の画面で会えます（今月だけ）。" % Core.candidatePool(state).size())
	# テストで雲にもどした月のあとは、称号が届いていれば もう一度 会話 frontier から開く
	if not Core.truthy(state.map.get("open")):
		state.talksSeen.erase("frontier")
	state.marketOpen = false
	state.reportOpen = true
	state.selected = null
	# 累計の利益（cumulativeProfit）と同じく、部の担当の月給・子会社の配当・のれん償却もふくめる
	var sub_net: float = subs.income - subs.amort
	var notes: Array = []
	if craft_pay:
		notes.append("部の担当の月給%s魔貨" % js_str(craft_pay))
	if subs.income or subs.amort:
		notes.append("子会社の配当%s魔貨・のれん償却%s魔貨" % [js_str(subs.income), js_str(subs.amort)])
	if shop.gain:
		notes.append("街の店のもうけ%s魔貨" % js_str(shop.gain))
	addLog("%dか月目の結果：もうけ%s。%s" % [completed, js_str(_sum_profit() - craft_pay + sub_net + shop.gain), "（%sをふくむ）" % "・".join(notes) if notes.size() else ""])
	render()

# ===== 決算の記帳（management.js の booked・bookMonth、books-view.js の closeYear） =====
static var bookDepth := 0
# fn を呼び、前とあとの純資産の差を勘定に記帳する。capex：建てた・掘った分を建物のねうちに足す（"newFacility" か、ダンジョンのid）
static func booked_call(account: String, fn: Callable, capex = null) -> Variant:
	if bookDepth or not state.get("books"):
		return fn.call()
	bookDepth += 1
	var before := Core.bookSnap(state, price_fn())
	var ids := {}
	for f in state.dungeons + state.mines + state.farms + state.pharmacies:
		ids[f.id] = true
	var result = fn.call()
	bookDepth -= 1
	var alive := {}
	for f in state.dungeons + state.mines + state.farms + state.pharmacies:
		alive[f.id] = true
	var b: Dictionary = state.books
	for id in b.buildings.keys():
		if not alive.has(id):
			b.buildings.erase(id)
	var target = null
	if capex == "newFacility":
		for f in state.dungeons + state.mines + state.farms + state.pharmacies:
			if not ids.has(f.id):
				target = f.id
				break
	elif capex != null:
		target = capex
	if target != null and alive.has(target):
		var spent: float = before.equity - Core.bookSnap(state, price_fn()).equity
		if spent:
			b.buildings[target] = maxf(0, b.buildings.get(target, 0) + spent)
		if spent > 0:
			b.invest += spent
	Core.postBooks(state, "capex" if target != null else account, before, Core.bookSnap(state, price_fn()))
	var ended := booksMonthEnd  # 祝い金の booked_call が中で走るので、先に0にもどす
	booksMonthEnd = 0
	if ended > 0:
		Core.closeMonthBooks(state, ended, price_fn())
	if booksCloseMonth != null:
		var month: int = booksCloseMonth
		booksCloseMonth = null
		closeYear(month)
	if ended > 0:
		Core.markMonth(state, price_fn())
		worksMonth()
	return result

# 部ができているか（depts-view.js の deptOpen・game.js の deptOpenAny）
static func deptOpen(dept: String) -> bool:
	return state.talksSeen.has(Core.DEPTS[dept].talk)

static func deptOpenAny() -> bool:
	return Core.DEPT_IDS.any(deptOpen)

# CompanyCore の、お金や持ち物が動く操作（JS では management.js が booked で包んでいる）
const CORE_BOOKED := {"buyCopycat": "subsidiary", "hire": "hire", "postRecruit": "hire", "train": "train", "spreadRumor": "ad", "surveyTown": "ad", "goIncognito": "ad", "openTownShop": "shopOpen", "buildInn": "innOpen", "buildSpa": "innOpen", "buildHerbBath": "innOpen", "giveTonic": "tonic", "startTrip": "trip", "buildCastle": "castle", "shopToChest": "chest", "demolish": "disposal", "absorbVita": "absorb", "fillChest": "chest", "relocate": "move", "forgePart": "research", "beginExam": "train", "takeExam": "train"}
const CORE_ROOMS := ["lessonRooms", "placeRoom", "moveRoom", "templateRooms", "undoRooms", "resetRooms", "mendRooms", "widenEntrance", "expand", "digBelow"]
static func coreOp(fn: String, args: Array) -> Variant:
	if Core.WORK_OPS.has(fn):
		return startWork(fn, args)
	return _core_now(fn, args)

static func _core_now(fn: String, args: Array) -> Variant:
	var s: Script = Core
	var call_args: Array = [state] + args
	if CORE_BOOKED.has(fn):
		return booked_call(CORE_BOOKED[fn], func(): return s.callv(fn, call_args))
	if CORE_ROOMS.has(fn):
		return booked_call("capex", func(): return s.callv(fn, call_args), args[0])
	return s.callv(fn, call_args)

# ===== 数か月かかる仕事（company_works.gd） =====
static var worksFast := false  # テストで、すぐにできあがる流れを見るときだけ true
# すぐにできあがる時期か（はじめの3か月）
static func worksNow() -> bool:
	return worksFast or int(state.turn) < Core.WORKS_FROM

# 仕事を いますぐ動かす。答え＝{ok, message}
static func _work_do(op: String, args: Array) -> Dictionary:
	if op == "buildAt":
		var keep: Dictionary = state.build
		var picked = state.selected
		var count := func(): return state.dungeons.size() + state.farms.size() + state.pharmacies.size()
		var before: int = count.call()
		state.build = {"type": args[2], "kind": args[3], "size": args[4], "armed": true, "relocateId": null}
		_build_now({"x": args[0], "y": args[1]})
		state.build = keep
		state.selected = picked
		return {"ok": count.call() > before, "message": state.log[0]}
	if op == "research":
		var was: Dictionary = state.research.duplicate()
		_research_now(args[0])
		var ok: bool = was != state.research
		return {"ok": ok, "message": state.log[0] if ok else "素材が足りないか、もう研究することが ありません。"}
	return _core_now(op, args)

# 会社のうつしの上で ためす（決まりは本物と同じ）。rich＝お金の足りなさは見ない。after＝先に進んでいる仕事ができたあとで
# 答え＝{ok, message, paid, args}
static func _work_try(op: String, args: Array, rich: bool, after = null) -> Dictionary:
	var real: Dictionary = state
	var books = real.books
	var map = real.map
	real.books = null
	real.map = null
	state = real.duplicate(true)
	real.books = books
	real.map = map
	state.map = map  # 地図は大きく、仕事では変わらないので、写さない
	if rich or after != null:
		for k in Core.PAID_KEYS:
			state[k] += 1000000
	if after != null:
		state.works[Core.WORK_OPS[after.op].lane].now = null
		_work_do(after.op, after.args)
		if after.op == "beginExam":  # 受かったあとの つづきの資格も、予約できる
			state.exam = null
			var p = Core.person(state, after.args[0])
			if p != null and not p.licenses.has(after.args[1]):
				p.licenses.append(after.args[1])
	if rich:
		state.trip = null
		for p in state.people:
			p.examTurn = 0
			p.injury = 0
	var before := {}
	for k in Core.PAID_KEYS:
		before[k] = state[k]
	var out := _work_do(op, args)
	out.paid = {}
	for k in Core.PAID_KEYS:
		out.paid[k] = before[k] - state[k]
	out.args = args.duplicate()
	if out.ok and op == "buildAt":  # 廃墟は、建物の場所に合わせる
		var list: Array = {"farm": state.farms, "pharmacy": state.pharmacies}.get(args[2], state.dungeons)
		out.args[0] = list[-1].x
		out.args[1] = list[-1].y
	state = real
	return out

# 仕事を始める。列がうまっていたら、次の1つとして予約する。はじめの3か月は、すぐにできあがる
static func startWork(op: String, args: Array) -> Dictionary:
	if state.settlement != null or Core.truthy(state.outcome):
		return {"ok": false, "message": "月末を終えてから 始めよう。"}
	if worksNow():
		return _work_do(op, args)
	var L: Dictionary = state.works[Core.WORK_OPS[op].lane]
	var now = Core.workNow(state, Core.WORK_OPS[op].lane)
	if now == null:
		var t := _work_try(op, args, false)
		if t.ok:
			return _work_begin(op, t)
	if L.next != null:
		return {"ok": false, "message": "%sは、もう「%s」を予約しています。" % [Core.WORK_LANES[Core.WORK_OPS[op].lane].name, L.next.title]}
	var t := _work_try(op, args, true, L.now)
	if not t.ok:
		return {"ok": false, "message": t.message}
	L.next = {"op": op, "args": t.args, "title": Core.workTitle(state, op, t.args), "months": Core.workMonths(state, op, t.args)}
	return {"ok": true, "message": "「%s」を予約した。%s、月の初めに始まります。" % [L.next.title, "今の仕事が終わったら" if now != null else "お金や素材がそろったら"]}

static func _work_begin(op: String, t: Dictionary) -> Dictionary:
	var W: Dictionary = Core.WORK_OPS[op]
	if op == "startTrip":
		return _core_now(op, t.args)
	var months := Core.workMonths(state, op, t.args)
	var job := {"op": op, "args": t.args, "title": Core.workTitle(state, op, t.args), "months": months, "end": int(state.turn) + months, "paid": t.paid}
	booked_call(W.book, func():
		for k in Core.PAID_KEYS:
			state[k] -= job.paid[k]
		state.works[W.lane].now = job
		prepareCompany())
	return {"ok": true, "message": "「%s」を始めた。%dか月かかります。" % [job.title, months]}

# 同じ仕事が進んでいる・予約してあるとき、そのことを言う文。なければ空
static func workSame(op: String, args: Array) -> String:
	var lane: String = Core.WORK_OPS[op].lane
	var head := args.slice(0, 1) if op == "expand" else args
	var now = Core.workNow(state, lane)
	if now != null and now.op == op and now.args.slice(0, head.size()) == head:
		return "%s あと%dか月" % [{"build": "工事中", "study": "研究中", "people": "講習中"}[lane], now.left]
	var next = state.works[lane].next
	return "予約ずみ" if next != null and next.op == op and next.args.slice(0, head.size()) == head else ""

# 画面のボタンの字：かかる月数、または「予約」をつける
static func workLabel(op: String, args: Array, text: String) -> String:
	if worksNow():
		return text
	var on := workSame(op, args)
	if on != "":
		return on
	if Core.workNow(state, Core.WORK_OPS[op].lane) != null:
		return "予約：" + text
	return "%s・%dか月" % [text, Core.workMonths(state, op, args)]

# ボタンを押せないか。列がうまっているときは、お金が足りなくても予約できる（予約は1つ）
static func workOff(op: String, off: bool, args = null) -> bool:
	if args != null and workSame(op, args) != "":
		return true
	var lane: String = Core.WORK_OPS[op].lane
	if state.settlement != null or Core.truthy(state.outcome):
		return true
	if worksNow() or Core.workNow(state, lane) == null:
		return off
	return state.works[lane].next != null

# 終わると どうなるか（1行）。state を読むだけ（workIdeas は ためしに state を入れかえるので、描き直しのたびには呼べない）
static func workGain(op: String, args: Array) -> String:
	var s: Dictionary = state
	match op:
		"buildAt": return {"farm": "ヴィータをエサに、魔物が毎月増える", "pharmacy": "売店の薬の仕入れが、半分の値段になる"}.get(args[2], "売上の柱が1本増える")
		"buildCastle":
			var c = Core.nextCastle(s)
			return "" if c == null else c.name + "に建てかえて、会社ぜんぶを強くする"
		"buildInn": return "けがをした冒険者が泊まり、ゴールドを落とす"
		"buildSpa": return "泊まる冒険者が増え、宿代も上がる"
		"buildHerbBath": return "重いけがの冒険者が、高い宿代をはらう"
		"expand": return "来たい人が増え、部屋も魔物も多く置ける"
		"digBelow": return "道が長くなり、深くもぐる冒険者からヴィータが増える"
		"forgePart":
			var lv := int(s.forge[args[0]])
			return "" if lv >= Core.FORGE_MAX else "%s：%s" % [Core.forgeParts[args[0]].name, Core.forgeParts[args[0]].steps[lv]]
		"startTrip": return "素材やゴールドを 持ち帰る。大発見もある"
		"beginExam":
			var p = Core.person(s, args[0])
			return "" if p == null else "合格%s%%。%s" % [js_str(Core.examChance(p, args[1])), Core.LICENSES[args[1]].hint]
		"research":
			match args[0]:
				"type": return "" if s.research.monsterTypes >= MONSTERS.size() else "「%s」を仕入れられるようになる" % MONSTERS[s.research.monsterTypes].name
				"level": return "Lv%dの魔物を仕入れられるようになる" % (int(s.research.monsterLevel) + 1)
				"dept": return "どの部の担当も、Lvが1上がったのと同じ働きをする"
	return ""

# つぎにできること（列ごとに3つまで）。[{op, args, title, why, months, cost, ready, go}]。go＝べつの画面でえらぶもの
static func workIdeas(lane: String) -> Array:
	var s: Dictionary = state
	var list: Array = []
	match lane:
		"build":
			var short: bool = s.dungeons.size() < Core.goals(s).config.stores
			if short and not Core.workPending(s, "buildAt"):
				list.append(["buildAt", [0, 0, "dungeon", "cave", 1], workGain("buildAt", [0, 0, "dungeon"]), "build"])
			if Core.nextCastle(s) != null and Core.castleReady(s) and int(s.lord.rank) >= int(Core.nextCastle(s).rank):
				list.append(["buildCastle", [], workGain("buildCastle", []), ""])
			for d in s.dungeons:
				if d.opened:
					list.append(["buildInn", [d.id], workGain("buildInn", []), ""])
					list.append(["buildSpa", [d.id], workGain("buildSpa", []), ""])
					list.append(["buildHerbBath", [d.id], workGain("buildHerbBath", []), ""])
			for d in s.dungeons:
				if int(d.size) < Core.MAX_SIZE:
					list.append(["expand", [d.id, int(d.size) + 1], workGain("expand", []), ""])
				list.append(["digBelow", [d.id], workGain("digBelow", []), ""])
			if Core.farmProblem(s) == "" and s.farms.is_empty():
				list.append(["buildAt", [0, 0, "farm", "cave", 1], workGain("buildAt", [0, 0, "farm"]), "farm"])
			if Core.pharmacyProblem(s) == "" and s.pharmacies.is_empty():
				list.append(["buildAt", [0, 0, "pharmacy", "cave", 1], workGain("buildAt", [0, 0, "pharmacy"]), "pharmacy"])
			if not short and not Core.workPending(s, "buildAt"):
				list.append(["buildAt", [0, 0, "dungeon", "cave", 1], workGain("buildAt", [0, 0, "dungeon"]), "build"])
		"study":
			if s.research.monsterTypes < MONSTERS.size():
				list.append(["research", ["type"], workGain("research", ["type"]), ""])
			if s.research.monsterLevel < MAX_MONSTER_LEVEL:
				list.append(["research", ["level"], workGain("research", ["level"]), ""])
			for id in Core.forgeParts:
				if int(s.forge[id]) < Core.FORGE_MAX:
					list.append(["forgePart", [id], workGain("forgePart", [id]), ""])
			list.append(["research", ["dept"], workGain("research", ["dept"]), ""])
		"people":
			if Core.tripOpen(s) and s.trip == null:
				list.append(["startTrip", ["rock", []], workGain("startTrip", []), "trip"])
			var takes: Array = []
			for id in Core.LICENSES:
				if s.people.any(func(p): return Core.hasLicense(p, id)):
					continue
				var best = null
				for p in s.people:
					if (not Core.LICENSES[id].has("needs") or Core.hasLicense(p, Core.LICENSES[id].needs)) and not Core.truthy(p.injury) and not Core.tripAway(s, p.id) and (best == null or Core.examChance(p, id) > Core.examChance(best, id)):
						best = p
				if best != null:
					takes.append([Core.examChance(best, id), ["beginExam", [best.id, id], workGain("beginExam", [best.id, id]), ""], takes.size()])
			takes.sort_custom(func(a, b): return a[0] > b[0] if a[0] != b[0] else a[2] < b[2])
			for t in takes:
				list.append(t[1])
	var out: Array = []
	for l in list:
		var idea := {"op": l[0], "args": l[1], "title": Core.workTitle(s, l[0], l[1]), "why": l[2], "months": Core.workMonths(s, l[0], l[1]), "cost": "", "ready": true, "go": l[3]}
		if l[3] == "trip":
			idea.title = "探索に出す"
		if l[3] == "":
			var t := _work_try(l[0], l[1], true, s.works[lane].now)
			if not t.ok:
				continue
			var parts: Array = []
			for k in [["maka", "魔貨"], ["material", "素材"], ["gold", "ゴールド"], ["vita", "ヴィータ"]]:
				if t.paid[k[0]] > 0:
					parts.append("%s%s" % [k[1], js_str(t.paid[k[0]])])
					idea.ready = idea.ready and s[k[0]] >= t.paid[k[0]]
			idea.cost = "・".join(parts)
		out.append(idea)
		if out.size() >= 6:
			break
	var ready := out.filter(func(i): return i.ready)
	return (ready + out.filter(func(i): return not i.ready)).slice(0, 3)

static func cancelWork(lane: String, reserved: bool) -> void:
	if state.settlement != null:
		return
	var L: Dictionary = state.works[lane]
	if reserved:
		L.next = null
	elif L.now != null:
		var job: Dictionary = L.now
		_work_refund(job, func(): return {"ok": true})
		addLog("「%s」をやめた。はらった分は もどってきました。" % job.title)

# 先にはらった分をもどしてから、本物の動きを走らせる（はらうのは1回だけ）
static func _work_refund(job: Dictionary, then: Callable) -> Dictionary:
	var W: Dictionary = Core.WORK_OPS[job.op]
	var target = "newFacility" if job.op == "buildAt" else job.args[0] if W.get("asset", false) else null
	return booked_call(W.book, func():
		state.works[W.lane].now = null
		for k in Core.PAID_KEYS:
			state[k] += job.paid[k]
		return then.call(), target)

# 月末のあと：できあがった仕事を動かし、予約していた仕事を始める
static func worksMonth() -> void:
	if Core.truthy(state.outcome):
		return
	var news: Array = state.works.news
	for lane in Core.WORK_LANES:
		var L: Dictionary = state.works[lane]
		var job = L.now
		if job != null and int(state.turn) >= int(job.end):
			var p = Core.person(state, job.args[0]) if job.op == "beginExam" else null
			if p != null and Core.truthy(p.injury):  # けがの間は、講習をお休み
				job.end = int(state.turn) + 1
				job.months = mini(5, int(job.months) + 1)
				continue
			var r := _work_refund(job, func(): return _work_do(job.op, job.args))
			var text: String = "講習が終わった。試験の発表です！" if job.op == "beginExam" and r.ok else r.message if r.ok else "%s（はらった分は もどってきました）" % r.message
			news.append({"lane": lane, "title": job.title, "text": text.left(200), "ok": bool(r.ok)})
			addLog("%s：%s" % [job.title, text])
		elif lane == "people" and state.tripLast != null and int(state.tripLast.turn) == int(state.turn) - 1:
			news.append({"lane": lane, "title": "探索から帰ってきた", "text": str(state.tripLast.text).left(200), "ok": true})
		if L.next != null and Core.workNow(state, lane) == null and state.exam == null:
			var ready: Dictionary = L.next
			L.next = null  # 予約した場所の印が、自分のじゃまをしないように 先に外す
			var t := _work_try(ready.op, ready.args, false)
			if t.ok:
				_work_begin(ready.op, t)
				addLog("予約していた「%s」が始まった。" % ready.title)
			elif _work_try(ready.op, ready.args, true).ok:  # お金がたまるまで待つ
				L.next = ready
			else:
				addLog("予約していた「%s」は、始められなくなった。%s" % [ready.title, t.message])
	render()

# 月の営業：ヴィータの獲得・落とし物・素材の産出・魔物の消耗・宝の持ち出し・維持費・減価償却に分けて記帳
static func bookMonth(before: Dictionary, souls_before: float, craft_pay := 0.0, subs := {}, shop := {}, farm := {}, trip := 0.0) -> void:
	var b: Dictionary = state.books
	var add := func(k: String, v: float) -> void:
		if v:
			b.pl[k] = b.pl.get(k, 0) + v
	var sum := func(k: String) -> float:
		var n := 0.0
		for r in state.monthReport:
			n += r.get(k, 0) if r.get(k) else 0
		return n
	var mine := 0.0
	for m in state.mines:
		mine += m.yield
	var feed: float = float(farm.get("feed", 0)) * Core.VITA.base
	var lines := {"soulGain": Core.balanceSheet(state, price_fn()).souls - souls_before + feed, "farmFeed": -feed, "farmGain": float(farm.get("worth", 0.0)), "trip": trip, "drops": sum.call("drops"), "fees": sum.call("fees"), "mine": mine, "stallSales": sum.call("stallSales"), "stallCost": -sum.call("stallCost"), "innSales": sum.call("innGold"),
		"monsterUse": -sum.call("monsterCost"), "treasureUse": -sum.call("treasureCost"), "rareFind": sum.call("rareValue"), "dividend": float(subs.get("income", 0)), "goodwill": -float(subs.get("amort", 0.0)), "upkeep": -sum.call("upkeep") - craft_pay, "shopSales": float(shop.get("gain", 0.0))}
	var depreciation := Core.depreciate(state)
	var after := Core.bookSnap(state, price_fn())
	var known := 0.0
	for k in lines:
		add.call(k, lines[k])
		known += lines[k]
	add.call("other", js_round((after.equity - before.equity - known + depreciation) * 100) / 100)
	var cash: float = after.cash - before.cash
	var debt: float = after.debt - before.debt
	var fees: float = lines.fees  # 落とし物はゴールドなので、現金の動きには入らない
	if fees:
		b.cf.fees = b.cf.get("fees", 0) + fees
	# 売店：売上から仕入れを引いた お金
	var stall: float = lines.stallSales + lines.stallCost
	if stall:
		b.cf.stallSales = b.cf.get("stallSales", 0) + stall
	var dividend: float = lines.dividend
	if dividend:
		b.cf.dividend = b.cf.get("dividend", 0) + dividend
	if cash - debt - fees - dividend - stall:
		b.cf.upkeep = b.cf.get("upkeep", 0) + cash - debt - fees - dividend - stall
	if debt:
		b.cf.borrow = b.cf.get("borrow", 0) + debt

static func bookNumber(v: float) -> String:
	var n := int(js_round(v))
	var digits := str(absi(n))
	var out := ""
	while digits.length() > 3:
		out = "," + digits.substr(digits.length() - 3) + out
		digits = digits.substr(0, digits.length() - 3)
	out = digits + out
	return "▲" + out if n < 0 else out

static func closeYear(month: int) -> Dictionary:
	var report := Core.closeBooks(state, month, price_fn())
	addLog("第%s期の決算をしました（%s〜%sか月目）。当期純利益 %s魔貨。" % [js_str(report.year), js_str(report.from), js_str(report.to), bookNumber(report.pl.net)])
	# 決算発表会の祝い金（次の期の収入）。ゲームが終わる決算では出ない
	var rated = Rating.rate(report)
	if rated != null and rated.prize > 0 and not Core.truthy(state.outcome):
		booked_call("prize", func(): receiveCash(rated.prize))
		addLog("魔界銀行の格付けは「%s」。祝い金 %d魔貨をもらいました。" % [rated.grade, rated.prize])
	return report

# ===== セーブの検証（management.js の validCompany・experience.js の validExperience） =====
static func _vnum(n, lo := 0.0, hi := 1e9) -> bool:
	return typeof(n) in [TYPE_INT, TYPE_FLOAT] and is_finite(float(n)) and n >= lo and n <= hi

static func _vint(n, lo := 0.0, hi := 1e9) -> bool:
	return Core.is_int(n) and _vnum(n, lo, hi)

static func _vtext(v) -> bool:
	return v is String and v.length() <= 500 and not ("<" in v or ">" in v)

static func _vpoint(p) -> bool:
	return p is Dictionary and _vnum(p.get("x"), 0, WORLD_W) and _vnum(p.get("y"), 0, WORLD_H)

static func _vlist(v, check: Callable, mx := 10000) -> bool:
	return v is Array and v.size() <= mx and v.all(check)

static var _counts_re := RegEx.create_from_string("^[A-Za-z0-9_]+:lv[1-5]$")
static func _vcounts(v) -> bool:
	if not (v is Dictionary):
		return false
	for key in v:
		if not (key is String) or _counts_re.search(key) == null or not _vint(v[key]):
			return false
		if not MONSTERS.any(func(m): return key.begins_with(m.id + ":lv")):
			return false
	return true

# d.last・月の報告の数の欄：reason（と name）は文字、taken は宝の中身、ほかは数
# 月の結果の文は500字まで（セーブの検証と同じ）。こえたら後ろを「…」にする
static func _cap_text(t: String) -> String:
	return t if t.length() <= 500 else t.substr(0, 499) + "…"

# 中を変えた効き目の記録（reachChange）：前と今の点数と、変わった数ごとのわけ
static func _vchange(c) -> bool:
	if not (c is Dictionary) or c.size() != 3:
		return false
	for k in ["was", "now"]:
		if not (c.get(k) is Dictionary) or c[k].size() != 4 or not ["reach", "vita", "down", "score"].all(func(id): return _vnum(c[k].get(id))):
			return false
	return _vlist(c.get("diff"), func(x): return x is Dictionary and x.size() == 5 and x.get("id") in ["reach", "vita", "down", "score"] and x.get("good") is bool and _vnum(x.get("size")) and _vtext(x.get("what")) and _vlist(x.get("cells"), func(i): return _vint(i, 0, Core.GRID_CELLS * Core.FLOOR_MAX - 1)), 4) and c.diff.size() > 0

static func _vreport(r: Dictionary, texts: Array) -> bool:
	for k in r:
		var v = r[k]
		if texts.has(k):
			if not _vtext(v):
				return false
		elif k == "taken":
			if not Core.validChest(v):
				return false
		elif k == "change":
			if not _vchange(v):
				return false
		elif not _vnum(v, -1e9):
			return false
	return true

static func validCompany(s) -> bool:
	if not (s is Dictionary) or not _vint(s.get("seed")) or not _vint(s.get("turn"), 1, Core.MAX_MONTHS + 1) or not _vint(s.get("maka")) or not _vint(s.get("material")) or not _vcounts(s.get("monsters")):
		return false
	var r = s.get("research")
	if not (r is Dictionary) or not _vint(r.get("monsterTypes"), 1, MONSTERS.size()) or not _vint(r.get("monsterLevel"), 1, MAX_MONSTER_LEVEL) or not _vint(r.get("dept"), 0, Core.DEPT_RESEARCH_MAX) or r.size() != 3:
		return false
	var b = s.get("build")
	if not (b is Dictionary) or not ["dungeon", "mine", "farm", "pharmacy"].has(b.get("type")) or not Core.dungeonKinds.has(b.get("kind")) or not _vint(b.get("size"), 1, Core.MAX_SIZE) or b.size() != 5:
		return false
	var v = s.get("view")
	if not (v is Dictionary) or not _vnum(v.get("x"), -1e7, 1e7) or not _vnum(v.get("y"), -1e7, 1e7) or not _vnum(v.get("scale"), 0.65, 3.2):
		return false
	var map = s.get("map")
	if not (map is Dictionary) or not _vlist(map.get("lands"), func(p): return _vlist(p, func(q): return _vpoint(q), 1000) and p.size() >= 3, 100) or map.lands.is_empty():
		return false
	if not _vint(map.get("shape"), 1, WG.SHAPE):
		return false
	var city_ok := func(c): return _vpoint(c) and _vtext(c.get("id")) and _vtext(c.get("name")) and _vnum(c.get("size"))
	var resource_ok := func(x): return _vpoint(x) and ["ore", "mana"].has(x.get("type")) and _vnum(x.get("power"))
	var ruin_ok := func(x): return _vpoint(x) and x.get("id") is String and Core.re_test("^ruin-\\d+$", x.id) and _vtext(x.get("name")) and _vint(x.get("size"), 1, Core.MAX_SIZE)
	if not _vlist(map.get("cities"), city_ok, 100) or not _vlist(map.get("resources"), resource_ok, 1000) or not _vlist(map.get("ruins"), ruin_ok, 10):
		return false
	if not _vlist(map.get("terrainMarks"), func(m): return _vpoint(m) and TERRAIN.has(m.get("terrain")) and _vnum(m.get("scale"), 0.1, 10)):
		return false
	# 外の土地：開いたか（open）と、開くまでしまっておく街・資源・廃墟（outer）。開いたあとの outer は空
	var outer = map.get("outer")
	if not (map.get("open") is bool) or not (outer is Dictionary) or outer.size() != 3:
		return false
	if not _vlist(outer.get("cities"), city_ok, 100) or not _vlist(outer.get("resources"), resource_ok, 1000) or not _vlist(outer.get("ruins"), ruin_ok, 10):
		return false
	if map.open and not (outer.cities.is_empty() and outer.resources.is_empty() and outer.ruins.is_empty()):
		return false
	var map_ids := {}
	for x in map.cities + map.resources + map.ruins + outer.cities + outer.resources + outer.ruins:
		if x.get("id") is String:
			if map_ids.has(x.id):
				return false
			map_ids[x.id] = true
	var ruin_ids: Array = []
	if s.get("dungeons") is Array:
		for d in s.dungeons:
			if d is Dictionary and Core.truthy(d.get("ruinId")):
				ruin_ids.append(d.ruinId)
	var seen := {}
	for id in ruin_ids:
		if seen.has(id) or not map.ruins.any(func(x): return x.id == id):
			return false
		seen[id] = true
	var facility := func(d) -> bool:
		return _vpoint(d) and _vtext(d.get("id")) and _vtext(d.get("name")) and TERRAIN.has(d.get("terrain"))
	var dungeon_ok := func(d) -> bool:
		if not facility.call(d) or not _vint(d.get("size"), 1, Core.MAX_SIZE) or d.has("floors") or not _vcounts(d.get("garrison")) or not _vnum(d.get("rating"), 1, 5) or not _vnum(d.get("threat"), 0, 100):
			return false
		if not Core.truthy(d.get("last")) or not (d.last is Dictionary) or not _vreport(d.last, ["reason"]):
			return false
		# 評価は直近50人の口コミ（★1〜5）の平均
		if not Core.validTrapRate(d.get("trapRate")) or not Core.validTrapKinds(d.get("trapKinds")) or not Core.validRanRooms(d.get("ranRooms")):
			return false
		var rv = d.get("scores")
		if not (rv is Array) or rv.size() > Core.REVIEW_MAX or not rv.all(func(v): return _vnum(v, 1, 5)) or absf(float(d.rating) - Core.reviewAverage(rv)) > 0.001:
			return false
		return _vint(d.get("integrity"), 0, 3) and Core.validBuzz(d.get("buzz")) and Core.validGolem(s, d.get("golem")) and Core.STALL_PRICES.has(d.get("stallPrice")) and ["safe", "hold"].has(d.get("retreat")) and Core.DROP_POLICIES.has(d.get("dropPolicy")) and (d.get("dropPolicy") != "shop" or (s.get("townShop") is Dictionary and s.townShop.get("built") == true)) and _vint(d.get("operatingMonths")) and Sim.valid_walk(d.get("lastWalk")) and Sim.validRumors(d.get("rumors")) and Core.validPatrons(d)
	if not _vlist(s.get("dungeons"), dungeon_ok):
		return false
	if not _vlist(s.get("mines"), func(m): return facility.call(m) and _vint(m.get("yield")) and _vint(m.get("total"))):
		return false
	var breeds := monsterRanksOf(MONSTERS.size(), 1)
	if not _vlist(s.get("farms"), func(f): return facility.call(f) and Core.validFarm(f, breeds)):
		return false
	if not _vlist(s.get("pharmacies"), facility):
		return false
	if not _vlist(s.get("log"), func(t): return _vtext(t), 100):
		return false
	if not _vlist(s.get("monthReport"), func(x): return x is Dictionary and _vtext(x.get("name")) and _vreport(x, ["name", "reason"])):
		return false
	if not s.has("settlement"):
		return false
	var st = s.settlement
	if st != null and (not (st is Dictionary) or not _vint(st.get("month"), 1, Core.MAX_MONTHS) or s.turn != st.month + 1):
		return false
	var tu = s.get("tutorial")
	if not (tu is Dictionary) or not ["built", "deployed", "treasure", "traded", "operated", "rooms"].all(func(k): return tu.get(k) is bool):
		return false
	if not _vtext(s.get("outcome")) or not (s.get("rescueUsed") is bool):
		return false
	if not ["cashOpening", "cashSalesOpening", "debt", "cashSales"].all(func(k): return _vint(s.get(k))) or s.cashSalesOpening > s.cashSales or not _vnum(s.get("cumulativeProfit"), -1e9):
		return false
	if not Core.validBooks(s.get("books")):
		return false
	if not (s.get("saleDraft") is Dictionary):
		return false
	for id in s.saleDraft:
		if not _vtext(id) or not _vint(s.saleDraft[id]):
			return false
	var lc = s.get("lastCashReport")
	if Core.truthy(lc) and (not (lc is Dictionary) or not _vint(lc.get("month"), 1, Core.MAX_MONTHS) or not ["opening", "income", "spent", "closing"].all(func(k): return _vint(lc.get(k))) or not _vnum(lc.get("change"), -1e9)):
		return false
	return validExperience(s) and Core.valid(s) and Slack.valid(s)

static func validExperience(s: Dictionary) -> bool:
	var integer := func(n) -> bool: return _vint(n, 0, 1e9)
	var stats = s.get("stats")
	if not (stats is Dictionary) or not ["visitors", "souls", "escaped", "losses", "loot", "raids", "injuries", "profitableMonths"].all(func(k): return integer.call(stats.get(k))):
		return false
	var h = s.get("eventHistory")
	if not (h is Array) or h.size() > Core.MAX_MONTHS / 2:
		return false
	for e in h:
		if not (e is Dictionary) or not integer.call(e.get("month")) or e.month > Core.MAX_MONTHS or not STORY_EVENTS.any(func(t): return t.id == e.get("id")) or not Core.has_val([0, 1], e.get("choice")):
			return false
	if not s.has("monthEffect"):
		return false
	var me = s.monthEffect
	if me != null and (not (me is Dictionary) or not _vnum(me.get("visitors"), 0.5, 1.25) or not Core.has_val([0, 2], me.get("level"))):
		return false
	for d in s.dungeons:
		var story = d.get("story")
		if not (story is Dictionary) or not ["visitors", "souls", "escaped", "loot", "months"].all(func(k): return integer.call(story.get(k))):
			return false
		var reviews = d.get("reviews")
		if not (reviews is Array) or reviews.size() > 8:
			return false
		for rv in reviews:
			if not (rv is Dictionary) or not integer.call(rv.get("month")) or not integer.call(rv.get("level")) or not Core.is_int(rv.get("stars")) or rv.stars < 1 or rv.stars > 5:
				return false
			var t = rv.get("text")
			if not (t is String) or t.length() > 200 or "<" in t or ">" in t:
				return false
	return true

# ===== セーブ枠（management.js の persistCompany・savedStatus・slotSummary・chooseSlot・deleteSlot・loadCompany） =====
const Storage = preload("res://scripts/core/company_storage.gd")
const SAVE_KEY := "demon-ceo-management-v1"
const SAVE_SLOTS := [1, 2, 3]
static var storage = null
static var saveSlot := 1
# タイトル→セーブえらびで枠をえらぶまで保存しない
static var saveReady := false

static func _storage():
	if storage == null:
		storage = Storage.FileStorage.new()
	return storage

static func _validator() -> Callable:
	return func(s): return validCompany(s)

static func slotKey(slot := -1) -> String:
	if slot < 0:
		slot = saveSlot
	return SAVE_KEY if slot == 1 else "%s-slot%d" % [SAVE_KEY, slot]

static func persistCompany(manual := false) -> bool:
	if not saveReady:
		return false
	var ok = Storage.save(_storage(), slotKey() + ("-manual" if manual else ""), state, _validator(), manual)
	if ok == null:
		addLog("保存できませんでした。保存先を 確認してください。")
	elif manual:
		addLog("手動セーブしました。")
	return ok != null

# セーブの状態：empty / old（前の版）/ broken / ok
static func savedStatus(manual := false, slot := -1) -> String:
	return Storage.inspect(_storage().get_item(slotKey(slot) + ("-manual" if manual else "")), _validator())

# セーブ枠の見出し（タイトルのセーブえらびで使う）
static func slotSummary(slot: int) -> Dictionary:
	var status := savedStatus(false, slot)
	if status != "ok":
		return {"slot": slot, "status": status}
	var saved = Storage.load(_storage(), slotKey(slot), _validator())
	var rank = Core.ranks[saved.lord.rank].name if saved.lord.rank < Core.ranks.size() else ""
	return {"slot": slot, "status": status, "turn": saved.turn, "maka": saved.maka, "power": saved.lord.power, "stores": saved.dungeons.size(), "outcome": saved.outcome, "rank": rank, "cleared": saved.scenarioId == "endless"}

# 枠をえらぶ：セーブがあれば読み込み、なければ新しいゲーム（はじめの物語から）
static func chooseSlot(slot: int, seed := -1):
	if not SAVE_SLOTS.has(slot):
		return false
	var saved := savedStatus(false, slot) == "ok"
	if saved:
		dropWorld()
	else:
		joinWorld()
	saveSlot = slot
	if saved and loadCompany():
		saveReady = true
		return "loaded"
	state = initialState(seed if seed >= 0 else newSeed())
	prepareCompany()
	saveReady = true
	persistCompany()
	return "new"

static func deleteSlot(slot: int) -> void:
	if not SAVE_SLOTS.has(slot):
		return
	for end in ["", "-backup", "-manual", "-manual-backup"]:
		_storage().remove_item(slotKey(slot) + end)

static func loadCompany(manual := false, backup := false) -> bool:
	var key := slotKey() + ("-manual" if manual else "") + ("-backup" if backup else "")
	var candidate = Storage.load(_storage(), key, _validator())
	if candidate == null:
		return false
	candidate.build.armed = false
	candidate.build.relocateId = null
	candidate.view.dragging = false
	candidate.view.moved = false
	candidate.selected = null
	candidate.marketOpen = false
	candidate.resourcesOpen = false
	candidate.eventOpen = false
	candidate.scoreOpen = false
	candidate.adminOpen = false
	candidate.reportOpen = Core.truthy(candidate.settlement)
	state = candidate
	WG.use_shape(int(state.seed), int(state.map.shape))
	prepareCompany()
	syncVita()
	return true

# ===== 巡回観察の入力（patrol-view.js の patrolInput）。report は d.last か forecastMonth(d) の答え =====
static func patrolInput(d: Dictionary, report: Dictionary, walk = null) -> Dictionary:
	var garrison: Dictionary = (d.get("garrison") if d.get("garrison") is Dictionary else {}).duplicate()
	var current := 0
	for k in garrison:
		current += int(garrison[k])
	var loss = report.get("monsterLoss")
	if not current and Core.truthy(loss):
		garrison["slime:lv1"] = loss
	var monsterTotal: int = maxi(1, current + (0 if Core.truthy(report.get("forecast")) else int(Core.or0(loss))))
	var boss = d.bossState if Core.truthy(d.get("bossId")) else null
	var area := Core.roomArea(d)
	var taken = report.get("treasureTaken")
	if taken == null:
		taken = report.get("treasureLoss")
	if taken == null:
		taken = 0
	var w = walk if Core.truthy(walk) else report.get("walk")
	return {"rooms": Core.roomsOf(d), "roomCols": area.cols, "roomRows": area.rows, "roomWidth": Core.GRID_W, "lit": Core.roomComfort(d).lit, "walk": w if Core.truthy(w) else [],
		"garrison": garrison, "monsterTotal": monsterTotal, "monsterLoss": Core.or0(loss), "rocks": d.get("rocks", []), "trapKinds": Core.trapKindsOf(d), "bossName": boss.name if boss != null else null, "bossLevel": boss.level if boss != null else null, "bossRace": boss.race if boss != null else null, "clerkRace": "" if Core.stallInput(state, d).is_empty() else str(Core.person(state, d.clerkId).race), "kind": d.kind,
		"monstersLeft": report.get("monstersLeft", current), "goodsLeft": report.get("goodsLeft", Core.goodsServings(Core.chestServings(d.chest))),
		"report": report,  # 巡回の「結果」の行と、うかび出るヴィータの数
		"actual": {"visitors": report.get("visitors"), "souls": report.get("souls"), "escaped": Core.or0(report.get("escaped")), "treasureTaken": taken, "monsterLoss": Core.or0(loss), "satisfied": Core.or0(report.get("satisfied")), "pinch": Core.or0(report.get("pinch")), "stressed": Core.or0(report.get("stressed")), "bored": Core.or0(report.get("bored"))}}
