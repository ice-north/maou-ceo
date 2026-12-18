extends RefCounted
# company-core.js の書き写し（DOMなし・経営の判断）。関数名・状態のキー・文言は JS とそろえる
# （JS と1つずつくらべるテスト tests/core_compare.gd があるので、名前を変えない）。
# 状態は JS と同じ形の Dictionary（セーブの JSON をそのまま読める形）。
# company-core.js の関数はすべて書き写した（MIGRATION.md の段階1）。

const D = preload("res://scripts/core/core_data.gd")
const JsMath = preload("res://scripts/core/js_math.gd")
# 表は core_data.gd（company-core.js から自動で作る）
const dungeonSizes = D.dungeonSizes
const FIRST_BUILD = D.FIRST_BUILD
const MAX_SIZE = D.MAX_SIZE
const dungeonKinds = D.dungeonKinds
const LUXURY_JOY = D.LUXURY_JOY
const RUIN_AWARENESS = D.RUIN_AWARENESS
const roomParts = D.roomParts
const PART_STEPS = D.PART_STEPS
const LICENSES = D.LICENSES
const LICENSE_IDS = D.LICENSE_IDS
const DANGER_STEPS = D.DANGER_STEPS
const STORE_ROLES = D.STORE_ROLES
const ROLE_SYNERGY = D.ROLE_SYNERGY
const SPRING_NEAR = D.SPRING_NEAR
const ENTRANCE_COST = D.ENTRANCE_COST
const TEMPLATE_COST = D.TEMPLATE_COST
const SIMPLE_TEMPLATE_COST = D.SIMPLE_TEMPLATE_COST
const DIG_COST = 1  # 壁を1マス掘るお金（魔貨）。建物への投資になり、毎月へっていく（減価償却）
const BEGINNER_MONTHS = D.BEGINNER_MONTHS
const MONSTER_MARKET_FROM = D.MONSTER_MARKET_FROM
const MONSTER_NEWS_FROM = D.MONSTER_NEWS_FROM
const MARKET_KINDS = D.MARKET_KINDS
const SOUL_NEWS_FROM = D.SOUL_NEWS_FROM
const LIKE_IDS = D.LIKE_IDS
const JOB_STAT = D.JOB_STAT
const CANDIDATE_COUNT = D.CANDIDATE_COUNT
const GUARD_MAX = D.GUARD_MAX
const BOOKS_SALE = D.BOOKS_SALE
const SECRETARY = D.SECRETARY
const STATS = D.STATS
const STAT_IDS = D.STAT_IDS
const raceStats = D.raceStats
const DEPT_STAT = D.DEPT_STAT
const GENERAL_SEATS = D.GENERAL_SEATS
const MONTH_THEMES = D.MONTH_THEMES
const DEPT_RESEARCH_MAX = D.DEPT_RESEARCH_MAX
const GRADE_S = D.GRADE_S
const RIVAL = D.RIVAL
const survey = D.survey
const DEPTS = D.DEPTS
const DEPT_IDS = D.DEPT_IDS
const deptSkills = D.deptSkills
const craftSkills = D.craftSkills
const CRAFT_SOUL_LEVELS = D.CRAFT_SOUL_LEVELS
const craftShapes = D.craftShapes
const craftSouls = D.craftSouls
const craftColors = D.craftColors
const FORGE_MAX = D.FORGE_MAX
const forgeParts = D.forgeParts
const forgeCosts = D.forgeCosts
const bookAccounts = D.bookAccounts
const BOOK_YEAR = D.BOOK_YEAR
const DEPRECIATION = D.DEPRECIATION
const levelCaps = D.levelCaps
const chestItems = D.chestItems
const CHEST_IDS = D.CHEST_IDS
const ranks = D.ranks
const soulPower = D.soulPower
const rumor = D.rumor
const sweetZone = D.sweetZone
const soulTypes = D.soulTypes
const candidates = D.candidates
const scenarios = D.scenarios
const monsterRoles = D.monsterRoles
const GRID_W := 50
const GRID_H := 50
const GRID_CELLS := GRID_W * GRID_H

# ===== 小さな道具（JS と同じ答えにするため） =====
static func js_round(x: float) -> float:
	return floor(x + 0.5)

static func clamp_(n: float, lo: float, hi: float) -> float:
	return maxf(lo, minf(hi, n))

# JS の String(数) と同じ文字にする（1.0 は "1"）
static func js_str(v) -> String:
	if typeof(v) == TYPE_FLOAT and v == floor(v) and absf(v) < 1e15:
		return str(int(v))
	return str(v)

static func imul(a: int, b: int) -> int:
	a &= 0xFFFFFFFF
	b &= 0xFFFFFFFF
	return ((a & 0xFFFF) * (b & 0xFFFF) + ((((a >> 16) * (b & 0xFFFF) + (a & 0xFFFF) * (b >> 16)) & 0xFFFF) << 16)) & 0xFFFFFFFF

static func hashText(text: String) -> int:
	var h := 2166136261
	for i in text.length():
		h ^= text.unicode_at(i) & 0xFFFF
		h = imul(h, 16777619)
	return h & 0xFFFFFFFF

# JS の「真っぽい」と同じ：null・""・0・false はうそ、ほかは本当（空の配列・辞書も本当）
static func truthy(v) -> bool:
	match typeof(v):
		TYPE_NIL: return false
		TYPE_BOOL: return v
		TYPE_INT, TYPE_FLOAT: return v != 0
		TYPE_STRING, TYPE_STRING_NAME: return v != ""
	return true

static func is_int(v) -> bool:
	return (typeof(v) == TYPE_INT) or (typeof(v) == TYPE_FLOAT and v == floor(v) and absf(v) <= 9007199254740991.0)

static func locked(s: Dictionary) -> bool:
	return truthy(s.get("outcome")) or truthy(s.get("settlement"))

static func person(s: Dictionary, id):
	for p in s.people:
		if p.id == id:
			return p
	return null

static func find_dungeon(s: Dictionary, id):
	for d in s.dungeons:
		if d.id == id:
			return d
	return null

# ===== ダンジョンの大きさと作り方 =====
static func size_info(size) -> Dictionary:
	return dungeonSizes.get(js_str(size), {})

static func firstBuild(s: Dictionary) -> bool:
	return s.dungeons.size() == 0

static func capacity(d: Dictionary) -> int:
	return int(floor(size_info(d.size).capacity * (0.8 if d.get("terrain") == "mountain" else 1.0)))

static func constructionCost(terrain: String, size, kind := "cave") -> int:
	var factors: Dictionary = dungeonKinds.get(kind, dungeonKinds.cave).factors
	return int(js_round(size_info(size).base * float(factors.get(terrain, 1))))

static func expansionQuote(d: Dictionary, size, limit):
	if d.kind == "ruin" or not is_int(size) or size <= d.size or size > mini(MAX_SIZE, int(limit)):
		return null
	return maxi(20, constructionCost(d.terrain, size, d.kind) - constructionCost(d.terrain, d.size, d.kind))

static func relocationQuote(d: Dictionary, terrain: String):
	if d.kind == "ruin":
		return null
	return maxi(10, int(ceil(constructionCost(d.terrain, d.size, d.kind) * 0.15))) + maxi(0, constructionCost(terrain, d.size, d.kind) - constructionCost(d.terrain, d.size, d.kind))

# かたい岩（洞くつ）：ダンジョンのidと大きさから決まる。おてほんのマスには出ない。広げたときは、ふえた所にだけ
static func makeRocks(d: Dictionary, old_size = 0) -> Array:
	var n: int = size_info(d.size).cells
	var old: int = size_info(old_size).cells if old_size else 0
	var loop := defaultRooms()
	var simple := simpleRooms()
	var template: Array = []
	for i in GRID_CELLS:
		template.append(loop[i] if loop[i] != "" else simple[i])
	var rocks := {}
	var v := hashText("%s|%s" % [js_str(d.id), js_str(d.size)])
	var blobs := int(js_round((n * n - old * old) / 60.0))
	# GDScript のラムダは外の数の変数を書きかえられないので、乱数は配列に入れて持ち回る
	var state := [v]
	var next_r := func() -> float:
		state[0] = (imul(state[0] ^ (state[0] >> 15), 2246822507) + 0x6D2B79F5) & 0xFFFFFFFF
		return float(state[0]) / 4294967296.0
	for b in blobs:
		var cx := int(floor(next_r.call() * n))
		var cy := int(floor(next_r.call() * n))
		var r := 1 + int(floor(next_r.call() * 2))
		for y in range(cy - r, cy + r + 1):
			for x in range(cx - r, cx + r + 1):
				if absi(x - cx) + absi(y - cy) <= r and x >= 0 and y >= 0 and x < n and y < n and (x >= old or y >= old) and template[y * GRID_W + x] == "" and next_r.call() < 0.85:
					rocks[y * GRID_W + x] = true
	var out: Array = rocks.keys()
	out.sort()
	return out

static func validRocks(d: Dictionary) -> bool:
	var a := roomArea(d)
	if not (d.get("rocks") is Array) or d.rocks.size() > GRID_CELLS:
		return false
	for i in d.rocks.size():
		var c = d.rocks[i]
		if not is_int(c) or c < 0 or int(c) % GRID_W >= a.cols or int(c) / GRID_W >= a.rows or (i > 0 and c <= d.rocks[i - 1]) or d.rooms[int(c)] != "":
			return false
	return dungeonKinds.get(d.kind, {}).get("rocks", false) or d.rocks.size() == 0

# ===== パーツ =====
# stress：1歩ごとのストレス。room：広い床（部屋）として数える
# ===== 資格（パーツに要る分だけ。試験などはあとで） =====
static func hasLicense(p, id: String) -> bool:
	if p == null or not (p.get("licenses") is Array):
		return false
	for held in p.licenses:
		var at = held
		var i := 0
		while truthy(at) and i < 10:
			if at == id:
				return true
			at = LICENSES.get(at, {}).get("needs")
			i += 1
	return false

static func generalMembers(s: Dictionary) -> Array:
	var out: Array = []
	for id in s.get("general", []):
		var p = person(s, id)
		if p != null:
			out.append(p)
	return out

static func generalLicensed(s: Dictionary, id: String) -> bool:
	for p in generalMembers(s):
		if hasLicense(p, id):
			return true
	return false

static func partLicense(part: String):
	for id in LICENSE_IDS:
		if LICENSES[id].get("parts", []).has(part):
			return id
	return null

static func partKnown(s: Dictionary, part: String) -> bool:
	if part == "":
		return true
	for step in PART_STEPS:
		if step.parts.has(part):
			return truthy(s.unlocks.get(step.id))
	return false

static func partUnlocked(s: Dictionary, part: String) -> bool:
	if not partKnown(s, part):
		return false
	var lic = partLicense(part)
	return lic == null or generalLicensed(s, lic)

# ===== 外の土地（最初は雲の下。1か月の売上が FRONTIER_SALES に届くと、会話 frontier のあとで開く）=====
const FRONTIER_SALES := 120

# 先月の売上（店ごとの魂の獲得高 d.last.revenue の合計。帳簿の「魂の獲得高」と同じもの）
static func monthSales(s: Dictionary) -> float:
	var n := 0.0
	for d in s.get("dungeons", []):
		n += float(or0(d.get("last", {}).get("revenue")))
	return n

static func frontierReady(s: Dictionary) -> bool:
	return not truthy(s.map.get("open")) and monthSales(s) >= FRONTIER_SALES

# 外の土地を開く：しまっておいた街・資源・廃墟を地図に出す（2回目は何もしない）
static func openFrontier(s: Dictionary) -> bool:
	var m: Dictionary = s.map
	if truthy(m.get("open")):
		return false
	m.cities.append_array(m.outer.cities)
	m.resources.append_array(m.outer.resources)
	m.ruins.append_array(m.outer.ruins)
	m.outer = {"cities": [], "resources": [], "ruins": []}
	m.open = true
	return true

static func unlockStep(s: Dictionary, id: String) -> bool:
	var ok := false
	for p in PART_STEPS:
		if p.id == id:
			ok = true
	if not ok or truthy(s.unlocks.get(id)):
		return false
	s.unlocks[id] = s.turn
	return true

static func darkDungeon(s: Dictionary, d: Dictionary) -> bool:
	return not partUnlocked(s, "torch") and d.kind != "tower"

static func stepReady(s: Dictionary, prev: String) -> bool:
	if not truthy(s.unlocks.get(prev)) or not (s.turn > s.unlocks[prev]):
		return false
	for d in s.dungeons:
		if d.opened and d.last.visitors > 0:
			return true
	return false

# ===== 方眼紙 =====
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
const NARROW_ENTRANCE_VISITORS := 0.9

static func roomArea(d: Dictionary) -> Dictionary:
	var n: int = size_info(d.get("size")).get("cells", GRID_W)
	return {"cols": n, "rows": n}

static func emptyRooms() -> Array:
	var g: Array = []
	g.resize(GRID_CELLS)
	g.fill("")
	return g

static func _fill(g: Array, x0: int, y0: int, x1: int, y1: int, v: String) -> void:
	for y in range(y0, y1 + 1):
		for x in range(x0, x1 + 1):
			g[y * GRID_W + x] = v

static func _at(x: int, y: int) -> int:
	return y * GRID_W + x

# おてほん：入口→通路→魔物の巣と宝箱の部屋→上と下の2本の通路（バイパス）→ボスの部屋。下の通路のわきに宝箱の小部屋
static func defaultRooms() -> Array:
	var g := emptyRooms()
	g[_at(0, 9)] = "entrance"
	_fill(g, 1, 9, 3, 9, "path"); _fill(g, 4, 8, 7, 11, "path"); g[_at(5, 8)] = "torch"; g[_at(6, 10)] = "lair"; g[_at(4, 11)] = "treasure"
	_fill(g, 6, 5, 6, 7, "path"); _fill(g, 6, 5, 13, 5, "path"); _fill(g, 13, 5, 13, 7, "path"); _fill(g, 5, 12, 5, 13, "path"); _fill(g, 5, 13, 13, 13, "path"); _fill(g, 13, 11, 13, 13, "path")
	_fill(g, 12, 8, 14, 10, "path"); g[_at(12, 8)] = "torch"; g[_at(14, 9)] = "boss"; _fill(g, 10, 14, 10, 14, "path"); _fill(g, 9, 15, 11, 17, "path"); g[_at(10, 15)] = "torch"; g[_at(11, 17)] = "treasure"
	return g

# はじめての一本道：部屋は2つだけ
static func simpleRooms() -> Array:
	var g := emptyRooms()
	g[_at(0, 9)] = "entrance"
	_fill(g, 1, 9, 4, 9, "path"); _fill(g, 5, 8, 7, 10, "path"); g[_at(6, 8)] = "torch"; g[_at(5, 10)] = "lair"; g[_at(7, 10)] = "treasure"
	_fill(g, 8, 9, 11, 9, "path"); _fill(g, 12, 8, 14, 10, "path"); g[_at(12, 8)] = "torch"; g[_at(14, 9)] = "boss"
	return g

# 廃墟の中：おてほんに、くずれた行き止まりの通路と小部屋がつく
static func ruinRooms() -> Array:
	var g := defaultRooms()
	_fill(g, 1, 2, 1, 8, "path"); _fill(g, 1, 2, 4, 2, "path"); _fill(g, 16, 4, 18, 6, "path"); _fill(g, 14, 5, 15, 5, "path"); _fill(g, 14, 13, 16, 13, "path"); _fill(g, 16, 14, 16, 16, "path")
	g[_at(17, 5)] = "treasure"; g[_at(4, 2)] = "decor"; g[_at(16, 16)] = "decor"
	for p in [[1, 5], [10, 5], [10, 13]]:
		g[_at(p[0], p[1])] = "torch"
	return g

static func layoutCost(g: Array) -> int:
	var n := 0
	for v in g:
		if v != "":
			n += roomParts[v].cost
	return n

static func roomsOf(d: Dictionary) -> Array:
	return d.rooms

static func insideArea(d: Dictionary) -> bool:
	var a := roomArea(d)
	for i in GRID_CELLS:
		if d.rooms[i] != "" and not (i % GRID_W < a.cols and i / GRID_W < a.rows):
			return false
	return true

static func walkable(v: String) -> bool:
	return v != "" and v != "tunnel"

static func entranceOf(g: Array) -> int:
	return g.find("entrance")

static func onEdge(i: int, cols: int, rows: int) -> bool:
	var x := i % GRID_W
	var y := i / GRID_W
	return x < cols and y < rows and (x == 0 or y == 0 or x == cols - 1 or y == rows - 1)

static func validRooms(g) -> bool:
	if not (g is Array) or g.size() != GRID_CELLS:
		return false
	var entrances := 0
	var bosses := 0
	for v in g:
		if not (v is String) or (v != "" and not roomParts.has(v)):
			return false
		if v == "entrance":
			entrances += 1
		elif v == "boss":
			bosses += 1
	return entrances <= 1 and bosses <= 1

static func gridNear(i: int, open: Callable) -> Array:
	var x := i % GRID_W
	var list: Array = []
	if x > 0:
		list.append(i - 1)
	if x < GRID_W - 1:
		list.append(i + 1)
	if i >= GRID_W:
		list.append(i - GRID_W)
	if i < GRID_CELLS - GRID_W:
		list.append(i + GRID_W)
	return list.filter(open)

# 持ち場（魔物の巣・見張り）ごとの魔物の数 {マス:数}
static func postMonsters(d: Dictionary) -> Dictionary:
	var g := roomsOf(d)
	var a := roomArea(d)
	var open := func(i: int) -> bool: return i >= 0 and i < GRID_CELLS and i % GRID_W < a.cols and i / GRID_W < a.rows and g[i] != ""
	var start := entranceOf(g)
	var out := {}
	if start < 0 or not open.call(start):
		return out
	var seen := PackedByteArray()
	seen.resize(GRID_CELLS)
	var q: Array = [start]
	seen[start] = 1
	var k := 0
	while k < q.size():
		for n in gridNear(q[k], open):
			if not seen[n]:
				seen[n] = 1
				q.append(n)
		k += 1
	var posts: Array = []
	for i in GRID_CELLS:
		if seen[i] and (g[i] == "lair" or g[i] == "guard"):
			posts.append(i)
	var total := 0
	for v in d.get("garrison", {}).values():
		total += int(v)
	var n := posts.size()
	for i in n:
		out[posts[i]] = total / n + (1 if i < total % n else 0)
	return out

# 入口からの道のり（マス数）とつながりを調べる
static func roomStats(d: Dictionary) -> Dictionary:
	var g := roomsOf(d)
	var a := roomArea(d)
	var cols: int = a.cols
	var rows: int = a.rows
	var open := func(i: int) -> bool: return i % GRID_W < cols and i / GRID_W < rows and walkable(g[i])
	var entrance := entranceOf(g)
	var in_area: bool = entrance >= 0 and open.call(entrance)
	var dist := PackedInt32Array()
	dist.resize(g.size())
	dist.fill(-1)
	var queue: Array = [entrance] if in_area else []
	if in_area:
		dist[entrance] = 0
	var k := 0
	while k < queue.size():
		for n in gridNear(queue[k], open):
			if dist[n] < 0:
				dist[n] = dist[queue[k]] + 1
				queue.append(n)
		k += 1
	var reach: Array = queue
	var count := func(kind: String) -> int: return reach.filter(func(i): return g[i] == kind).size()
	var boss := -1
	for i in g.size():
		if g[i] == "boss" and open.call(i):
			boss = i
			break
	var boss_dist: int = dist[boss] if boss >= 0 else -1
	var chest_cells: Array = reach.filter(func(i): return g[i] == "treasure")
	var any_chest := false
	for i in g.size():
		if g[i] == "treasure" and open.call(i):
			any_chest = true
			break
	var treasure := -1
	for c in chest_cells:
		if treasure < 0 or dist[c] < dist[treasure]:
			treasure = c
	var treasure_dist: int = dist[treasure] if treasure >= 0 else -1
	var comfort := roomComfort(d)
	var is_room := func(i: int) -> bool: return truthy(roomParts[g[i]].get("room", false)) or (comfort.easy[i] and g[i] == "path")
	var branches: int = reach.filter(func(i): return g[i] == "path" and not comfort.easy[i] and gridNear(i, open).size() >= 3).size()
	# 部屋の数：となりあう広い所のかたまり
	var seen := {}
	var rooms_count := 0
	for i in reach:
		if seen.has(i) or not is_room.call(i):
			continue
		rooms_count += 1
		var q: Array = [i]
		seen[i] = true
		var kk := 0
		while kk < q.size():
			for n in gridNear(q[kk], open):
				if not seen.has(n) and is_room.call(n):
					seen[n] = true
					q.append(n)
			kk += 1
	# 鍵の扉があるなら、扉を通らずに行ける所に鍵がいる
	var doors: int = count.call("door")
	var keys: int = count.call("key")
	var key_ok := true
	if doors and in_area:
		var seen_k := {entrance: true}
		var qk: Array = [entrance]
		var kk := 0
		while kk < qk.size():
			for n in gridNear(qk[kk], open):
				if not seen_k.has(n) and g[n] != "door":
					seen_k[n] = true
					qk.append(n)
			kk += 1
		key_ok = seen_k.keys().any(func(i): return g[i] == "key")
	var problem := ""
	if not in_area:
		problem = "入口を置こう（使える広さのふち）"
	elif boss < 0:
		problem = "ボスを置こう"
	elif not any_chest:
		problem = "宝箱を置こう"
	elif boss_dist < 0:
		problem = "入口からボスまで道をつなげよう"
	elif treasure_dist < 0:
		problem = "入口から宝箱まで道をつなげよう"
	elif not key_ok:
		problem = "鍵の扉より入口側に、鍵を置こう"
	var walk: Array = reach.filter(func(i): return i != entrance)
	var dark: int = walk.filter(func(i): return not comfort.lit[i]).size()
	var narrow: int = walk.filter(func(i): return g[i] == "path" and not comfort.easy[i]).size()
	var stress_sum := 0.0
	for i in walk:
		stress_sum += comfort.stress[i]
	var stress_per_step: float = js_round(stress_sum / walk.size() * 10) / 10 if walk.size() else 0.0
	var tunnels := 0
	for v in g:
		if v == "tunnel":
			tunnels += 1
	return {"ok": problem == "", "problem": problem, "cols": cols, "rows": rows, "entrance": entrance, "boss": boss, "treasure": treasure, "chests": chest_cells.size(), "bossDist": boss_dist, "treasureDist": treasure_dist,
		"lairs": count.call("lair"), "traps": count.call("trap"), "guards": count.call("guard"), "secrets": count.call("secret"), "pits": count.call("pit"), "tunnels": tunnels, "benches": count.call("bench"), "decors": count.call("decor"), "signs": count.call("sign"),
		"doors": doors, "keys": keys, "branches": branches, "rooms": rooms_count, "cells": reach.size(), "dark": dark, "narrow": narrow, "stressPerStep": stress_per_step, "entranceWide": truthy(d.get("entranceWide", false))}

# マスごとのストレスと明るさ。入口とたいまつのまわり3マスが明るい
static func roomComfort(d: Dictionary) -> Dictionary:
	var g := roomsOf(d)
	var a := roomArea(d)
	var cols: int = a.cols
	var rows: int = a.rows
	var inside := func(i: int) -> bool: return i % GRID_W < cols and i / GRID_W < rows
	var lit: Array = []
	lit.resize(GRID_CELLS)
	lit.fill(false)
	var kind: Dictionary = dungeonKinds.get(d.get("kind", ""), {})
	if kind.get("lit", false):
		lit.fill(true)
	else:
		for i in GRID_CELLS:
			if (g[i] == "torch" or g[i] == "entrance") and inside.call(i):
				_spread(lit, i, LIGHT_RANGE, cols, rows, true)
	var open := func(i: int) -> bool: return i >= 0 and i < GRID_CELLS and inside.call(i) and walkable(g[i])
	var block := PackedByteArray()
	block.resize(GRID_CELLS)
	for y in range(0, rows - 1):
		for x in range(0, cols - 1):
			var i := y * GRID_W + x
			if open.call(i) and open.call(i + 1) and open.call(i + GRID_W) and open.call(i + GRID_W + 1):
				block[i] = 1; block[i + 1] = 1; block[i + GRID_W] = 1; block[i + GRID_W + 1] = 1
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
			stress[i] = 0
			continue
		var wide_floor: bool = v == "path" and block[i] == 1
		var part: Dictionary = roomParts[v]
		var is_room: bool = part.get("room", false)
		var s: float = (ROOM_STRESS if wide_floor else float(part.stress)) + ((-LIT_REST if is_room or wide_floor else 0.0) if lit[i] else DARK_STRESS)
		if not is_room and v != "entrance":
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
	var wide: bool = d.get("entranceWide", false)
	return {"stress": stress, "lit": lit, "easy": easy, "blind": blind, "factors": factors,
		"entranceStress": 0 if wide else NARROW_ENTRANCE_STRESS, "visitorFactor": 1 if wide else NARROW_ENTRANCE_VISITORS,
		"joyFactor": LUXURY_JOY if kind.get("luxury", false) else 1}

static func _spread(m, i: int, range_: int, cols: int, rows: int, value) -> void:
	var x0 := i % GRID_W
	var y0 := i / GRID_W
	for y in range(y0 - range_, y0 + range_ + 1):
		for x in range(x0 - range_, x0 + range_ + 1):
			if x >= 0 and y >= 0 and x < cols and y < rows and absi(x - x0) + absi(y - y0) <= range_:
				m[y * GRID_W + x] = value

static func _around(g: Array, parts: Array, cols: int, rows: int) -> PackedByteArray:
	var m := PackedByteArray()
	m.resize(GRID_CELLS)
	for i in GRID_CELLS:
		if parts.has(g[i]) and i % GRID_W < cols and i / GRID_W < rows:
			_spread(m, i, NEAR_RANGE, cols, rows, 1)
	return m

static func _corner(i: int, open: Callable, cols: int) -> bool:
	var x := i % GRID_W
	var l: bool = x > 0 and open.call(i - 1)
	var r: bool = x + 1 < cols and open.call(i + 1)
	var u: bool = open.call(i - GRID_W)
	var dn: bool = open.call(i + GRID_W)
	return (l or r) and (u or dn) and int(l) + int(r) + int(u) + int(dn) == 2

# むずかしさ（0〜100点）
const DANGER_VISITORS := 0.07
const NARROW_FULL := 0.5

# ----- ワナ・落とし穴の作動率（ユーザー指示：変えられるように） -----
# d.trapRate＝{trap: n, pit: n}。見ぬかれなかったとき「n回に1回」うごく（1＝毎回）。店ごとに中を作る画面で変える。
# 低くすると やさしく（ケガ・倒れる人がへる）、むずかしさの点もへる
const TRAP_RATES := [1, 2, 3, 5]
const TRAP_RATE_PARTS := ["trap", "pit"]

static func emptyTrapRate() -> Dictionary:
	return {"trap": 1, "pit": 1}

static func trapChance(d: Dictionary, part: String) -> float:
	var tr = d.get("trapRate")
	if not (tr is Dictionary):
		return 1.0
	return 1.0 / maxf(1.0, float(tr.get(part, 1)))

static func trapRateText(n: int) -> String:
	return "毎回" if n <= 1 else "%d回に1回" % n

static func validTrapRate(tr) -> bool:
	if not (tr is Dictionary) or tr.size() != TRAP_RATE_PARTS.size():
		return false
	for k in TRAP_RATE_PARTS:
		if not tr.has(k) or not is_int(tr[k]) or not TRAP_RATES.has(int(tr[k])):
			return false
	return true

# 作動率を変える（お金はかからない。月末の確認中・チャレンジのあとはできない）
static func setTrapRate(s: Dictionary, id, part: String, n: int) -> bool:
	var d = find_dungeon(s, id)
	if d == null or truthy(s.get("outcome")) or s.get("settlement") != null or not TRAP_RATE_PARTS.has(part) or not TRAP_RATES.has(n):
		return false
	d.trapRate[part] = n
	return true

static func roomDanger(d: Dictionary) -> Dictionary:
	var st := roomStats(d)
	var f: Dictionary = roomComfort(d).factors
	var parts := [
		{"id": "narrow", "label": "せまい道", "max": 25, "points": int(js_round(minf(1, float(st.narrow) / (st.cells - 1) / NARROW_FULL) * 25)) if st.cells > 1 else 0},
		{"id": "blind", "label": "死角（まがり角）", "max": 20, "points": mini(20, f.corners * 2)},
		{"id": "dark", "label": "暗さ", "max": 20, "points": int(js_round(float(st.dark) / st.cells * 20)) if st.cells else 0},
		{"id": "traps", "label": "ワナ・落とし穴", "max": 20, "points": mini(20, int(js_round((st.traps * trapChance(d, "trap") + st.pits * trapChance(d, "pit")) * 4)))},
		{"id": "monsters", "label": "魔物の巣・見張り", "max": 15, "points": mini(15, (st.lairs + st.guards) * 3)},
	]
	var score := 0
	for p in parts:
		score += p.points
	var level_bonus := 0
	for v in DANGER_STEPS:
		if score >= v:
			level_bonus += 1
	var label := "とてもむずかしい" if score >= DANGER_STEPS[1] else "むずかしい" if score >= DANGER_STEPS[0] else "ふつう" if score >= 35 else "やさしい"
	return {"score": score, "parts": parts, "levelBonus": level_bonus, "label": label, "visitorFactor": js_round((1 - DANGER_VISITORS * level_bonus) * 100) / 100}


static func storeRole(d: Dictionary) -> Dictionary:
	var sc: int = roomDanger(d).score
	var id := "hunt" if sc >= DANGER_STEPS[0] else "easy" if sc < 35 else "usual"
	var out := {"id": id}
	out.merge(STORE_ROLES[id])
	return out

# ボス前の回復ポイント

static func bossCare(d: Dictionary) -> Dictionary:
	var g := roomsOf(d)
	var a := roomArea(d)
	var open := func(i: int) -> bool: return i >= 0 and i < GRID_CELLS and i % GRID_W < a.cols and i / GRID_W < a.rows and walkable(g[i])
	var from := func(start: int) -> PackedInt32Array:
		var dist := PackedInt32Array()
		dist.resize(GRID_CELLS)
		dist.fill(-1)
		if start < 0 or not open.call(start):
			return dist
		var q: Array = [start]
		dist[start] = 0
		var k := 0
		while k < q.size():
			for n in gridNear(q[k], open):
				if dist[n] < 0:
					dist[n] = dist[q[k]] + 1
					q.append(n)
			k += 1
		return dist
	var boss := g.find("boss")
	var from_entrance: PackedInt32Array = from.call(entranceOf(g))
	var from_boss: PackedInt32Array = from.call(boss)
	if boss < 0 or from_entrance[boss] < 0:
		return {"ok": false, "spring": -1, "dist": -1}
	var best := -1
	for i in GRID_CELLS:
		if g[i] == "spring" and from_entrance[i] >= 0 and from_entrance[i] < from_entrance[boss] and from_boss[i] > 0 and from_boss[i] <= SPRING_NEAR:
			if best < 0 or from_boss[i] < from_boss[best]:
				best = i
	return {"ok": best >= 0, "spring": best, "dist": from_boss[best] if best >= 0 else -1}

# ダンジョンの形の評価（0〜100点・星1〜5）
const RATING_TARGET := {"1": {"loops": 2, "chests": 3, "corridor": 12}, "2": {"loops": 3, "chests": 5, "corridor": 16}, "3": {"loops": 4, "chests": 6, "corridor": 20}}
const BIG_ROOM := 64

static func roomRating(d: Dictionary) -> Dictionary:
	var stats := roomStats(d)
	var g := roomsOf(d)
	var t: Dictionary = RATING_TARGET.get(js_str(d.size), RATING_TARGET["3"])
	if not stats.ok:
		return {"score": 0, "stars": 0, "parts": [], "tips": [stats.problem], "loops": 0, "chests": stats.chests, "visitorFactor": 1}
	var a := roomArea(d)
	var cols: int = a.cols
	var rows: int = a.rows
	var open := func(i: int) -> bool: return i >= 0 and i < GRID_CELLS and i % GRID_W < cols and i / GRID_W < rows and walkable(g[i])
	var reach: Array = []
	var seen := PackedByteArray()
	seen.resize(GRID_CELLS + GRID_W + 1)
	var q: Array = [stats.entrance]
	seen[stats.entrance] = 1
	var k := 0
	while k < q.size():
		reach.append(q[k])
		for n in gridNear(q[k], open):
			if not seen[n]:
				seen[n] = 1
				q.append(n)
		k += 1
	var parent := PackedInt32Array()
	parent.resize(GRID_CELLS)
	for i in GRID_CELLS:
		parent[i] = i
	var find_set := func(i: int) -> int:
		while parent[i] != i:
			parent[i] = parent[parent[i]]
			i = parent[i]
		return i
	var join := func(x: int, y: int) -> void:
		x = find_set.call(x)
		y = find_set.call(y)
		if x != y:
			parent[x] = y
	var easy: Array = roomComfort(d).easy
	var is_room := func(i: int) -> bool: return truthy(roomParts[g[i]].get("room", false)) or (easy[i] and g[i] == "path")
	for i in reach:
		var x: int = i % GRID_W
		if x + 1 < cols and seen[i + 1] and is_room.call(i) and is_room.call(i + 1):
			join.call(i, i + 1)
		if seen[i + GRID_W] and is_room.call(i) and is_room.call(i + GRID_W):
			join.call(i, i + GRID_W)
		if x + 1 < cols and seen[i + 1] and seen[i + GRID_W] and seen[i + GRID_W + 1]:
			join.call(i, i + 1); join.call(i, i + GRID_W); join.call(i, i + GRID_W + 1)
	var nodes := {}
	for i in reach:
		nodes[find_set.call(i)] = true
	var edges := {}
	for i in reach:
		for n in [i + 1, i + GRID_W]:
			if seen[n] and (n != i + 1 or i % GRID_W + 1 < cols):
				var x: int = find_set.call(i)
				var y: int = find_set.call(n)
				if x != y:
					edges["%d-%d" % [mini(x, y), maxi(x, y)]] = true
	var loops := maxi(0, edges.size() - nodes.size() + 1)
	var size_of := {}
	for i in reach:
		var r: int = find_set.call(i)
		size_of[r] = size_of.get(r, 0) + 1
	var biggest := 0
	for i in reach:
		if is_room.call(i):
			biggest = maxi(biggest, size_of[find_set.call(i)])
	var narrow_cells: Array = reach.filter(func(i): return not is_room.call(i) and g[i] != "entrance" and size_of[find_set.call(i)] == 1)
	var narrow_set := {}
	for i in narrow_cells:
		narrow_set[i] = true
	var done := {}
	var longest := 0
	for i in narrow_cells:
		if done.has(i):
			continue
		var n := 0
		var st: Array = [i]
		done[i] = true
		while st.size():
			var c: int = st.pop_back()
			n += 1
			for m in gridNear(c, open):
				if not done.has(m) and narrow_set.has(m):
					done[m] = true
					st.append(m)
		longest = maxi(longest, n)
	var walk: Array = reach.filter(func(i): return i != stats.entrance)
	var room_share: float = float(walk.filter(is_room).size()) / walk.size() if walk.size() else 0.0
	var lit: float = float(walk.size() - stats.dark) / walk.size() if walk.size() else 0.0
	var share_score: float = room_share / 0.3 if room_share < 0.3 else (clamp_((1 - room_share) / 0.25, 0, 1) if room_share > 0.75 else 1.0)
	var care := bossCare(d)
	var parts := [
		{"key": "loops", "label": "バイパス", "points": int(js_round(20 * clamp_(float(loops) / t.loops, 0, 1))), "max": 20, "detail": "ぐるっと回れる道 %d本（%d本で満点）" % [loops, t.loops]},
		{"key": "chests", "label": "宝箱", "points": int(js_round(15 * clamp_(float(stats.chests) / t.chests, 0, 1))), "max": 15, "detail": "宝箱 %d個（%d個で満点）" % [stats.chests, t.chests]},
		{"key": "light", "label": "明るさ", "points": int(js_round(20 * lit)), "max": 20, "detail": "明るいマス %d%%" % int(js_round(lit * 100))},
		{"key": "balance", "label": "細い道と広い所", "points": int(js_round((10 * share_score + 10 * clamp_(1 - float(longest - t.corridor) / t.corridor, 0, 1) + 10 * clamp_(1 - float(biggest - BIG_ROOM) / BIG_ROOM, 0, 1)) * 25 / 30)), "max": 25,
			"detail": "広い所 %d%%・いちばん長い細い道 %dマス・いちばん広い部屋 %dマス" % [int(js_round(room_share * 100)), longest, biggest]},
		{"key": "care", "label": "ボス前の回復", "points": 20 if care.ok else 0, "max": 20, "detail": ("ボスの%dマス手前に回復の泉がある" % care.dist) if care.ok else ("ボスの手前%dマス以内に回復の泉がない" % SPRING_NEAR)},
	]
	var score := 0
	for p in parts:
		score += p.points
	var stars := 5 if score >= 90 else 4 if score >= 75 else 3 if score >= 55 else 2 if score >= 35 else 1
	var tips: Array = []
	if not care.ok:
		tips.append("ボスの部屋の手前に回復の泉を置くと、評価が大きく上がる")
	if loops < t.loops:
		tips.append("バイパス（ぐるっと回れる道）をもう少しふやそう" if loops else "ぐるっと回れる道（バイパス）を作ると評価アップ")
	if stats.chests < t.chests:
		tips.append("宝箱をふやすと評価アップ")
	if lit < 0.7:
		tips.append("たいまつで明るくしよう")
	if room_share < 0.3:
		tips.append("細い道ばかり。床を2マス幅に広げて部屋を作ろう")
	if room_share > 0.75:
		tips.append("広い所ばかり。1マス幅の細い道でつなごう")
	if longest > t.corridor:
		tips.append("長すぎる細い道がある（%dマス）。とちゅうを2マス幅に広げて部屋を作ろう" % longest)
	if biggest > BIG_ROOM:
		tips.append("広すぎる部屋がある（%dマス）。分けよう" % biggest)
	return {"score": score, "stars": stars, "parts": parts, "tips": tips, "care": care, "loops": loops, "chests": stats.chests, "longest": longest, "biggest": biggest, "lit": lit, "roomShare": room_share, "visitorFactor": js_round((0.8 + 0.4 * score / 100.0) * 100) / 100}

# ===== 方眼紙を変える操作（状態 s を書きかえ、{ok, message} を返す） =====
static func widenEntrance(s: Dictionary, id) -> Dictionary:
	var d = find_dungeon(s, id)
	if locked(s) or d == null:
		return {"ok": false, "message": "今は入口を広げられません。"}
	if truthy(d.entranceWide):
		return {"ok": false, "message": "入口はもう広くなっています。"}
	if s.material < ENTRANCE_COST:
		return {"ok": false, "message": "入口を広げるには素材%dが必要です。" % ENTRANCE_COST}
	s.material -= ENTRANCE_COST
	d.entranceWide = true
	return {"ok": true, "message": "%sの入口を広げた。入りやすくなり、来る人が少し増えます。" % d.name}

static func resetRooms(s: Dictionary, id) -> Dictionary:
	var d = find_dungeon(s, id)
	if locked(s) or d == null:
		return {"ok": false, "message": "今はダンジョンの中を変えられません。"}
	if d.kind == "ruin":
		return {"ok": false, "message": "廃墟の形は変えられません。"}
	d.rooms = emptyRooms()
	return {"ok": true, "message": "%sの中を真っ黒な方眼紙にもどした。" % d.name}


const TEMPLATE_NAMES := {"simple": "一本道のおてほん", "loop": "バイパスつきおてほん"}

static func templateRooms(s: Dictionary, id, which := "loop") -> Dictionary:
	var d = find_dungeon(s, id)
	if locked(s) or d == null or not TEMPLATE_NAMES.has(which):
		return {"ok": false, "message": "今はダンジョンの中を変えられません。"}
	if d.kind == "ruin":
		return {"ok": false, "message": "廃墟の形は変えられません。"}
	var cost := SIMPLE_TEMPLATE_COST if which == "simple" else TEMPLATE_COST
	var g := simpleRooms() if which == "simple" else defaultRooms()
	var dig := digCount(d.rooms, g) * DIG_COST
	if s.material < cost:
		return {"ok": false, "message": "%sには素材%dが必要です。" % [TEMPLATE_NAMES[which], cost]}
	if s.maka < dig:
		return {"ok": false, "message": "%sには、掘るお金が%d魔貨いります（1マス%d魔貨）。" % [TEMPLATE_NAMES[which], dig, DIG_COST]}
	markRemodel(s)
	s.material -= cost
	s.maka -= dig
	d.rooms = g.map(func(v): return "path" if v != "" and not partUnlocked(s, v) else v)
	return {"ok": true, "dig": dig, "message": "%sを%sの形にした（掘るのに%d魔貨）。ここから自分なりに作りかえよう。" % [d.name, TEMPLATE_NAMES[which], dig]}

# 新しく掘るマスの数（壁だった所に何かを置く数）
static func digCount(old: Array, new: Array) -> int:
	var n := 0
	for i in mini(old.size(), new.size()):
		if old[i] == "" and new[i] != "":
			n += 1
	return n

static func markRemodel(s: Dictionary) -> void:
	if s.talksSeen.has("merchant"):
		s.remodeled = true


# 1マスにパーツを置く（""で岩にもどす）。ボスと入口は1つだけなので、置き直すと前の場所は床になる
static func placeRoom(s: Dictionary, id, index, part: String) -> Dictionary:
	var d = find_dungeon(s, id)
	if locked(s) or d == null:
		return {"ok": false, "message": "今はダンジョンの中を変えられません。"}
	var a := roomArea(d)
	if not is_int(index) or index < 0 or index >= GRID_CELLS or int(index) % GRID_W >= a.cols or int(index) / GRID_W >= a.rows:
		return {"ok": false, "message": "そこはまだ掘れません。ダンジョンを大きくすると使えます。"}
	index = int(index)
	if part != "" and not roomParts.has(part):
		return {"ok": false, "message": "そのパーツはありません。"}
	if not partUnlocked(s, part):
		return {"ok": false, "message": "%sは、まだ使えません。" % roomParts[part].name}
	var g: Array = roomsOf(d).duplicate()
	if g[index] == part:
		return {"ok": true, "changed": false, "message": ""}
	if d.rocks.has(index) or d.rocks.has(float(index)):
		return {"ok": false, "message": "かたい岩があって掘れません。よけて掘ろう。"}
	if d.kind == "ruin" and (g[index] == "" or part == ""):
		return {"ok": false, "message": "廃墟の壁はこわせず、新しく掘ることもできません。床の上の内装だけ変えられます。"}
	if g[index] == "entrance":
		return {"ok": false, "message": "入口は消せません。別のふちに入口を置くと、そこへ動きます。"}
	if part == "entrance" and not onEdge(index, a.cols, a.rows):
		return {"ok": false, "message": "入口は、使える広さのいちばん外側のマスに置こう。"}
	var cost: int = roomParts[part].cost if part != "" else 0
	if s.material < cost:
		return {"ok": false, "message": "%sには素材%dが必要です。" % [roomParts[part].name, cost]}
	var dig: int = DIG_COST if g[index] == "" and part != "" else 0
	if s.maka < dig:
		return {"ok": false, "message": "掘るには、1マス%d魔貨いります。お金が足りません。" % DIG_COST}
	if part != "" and roomParts[part].get("only", false):
		for i in g.size():
			if g[i] == part:
				g[i] = "path"
	g[index] = part
	s.material -= cost
	s.maka -= dig
	d.rooms = g
	markRemodel(s)
	return {"ok": true, "changed": true, "dig": dig, "message": ("%sに%sを置いた。" % [d.name, roomParts[part].name]) if part != "" else ("%sのマスを岩にもどした。" % d.name)}

# 「元にもどす」：ひとつ前の形にもどし、そのとき使った素材を返す
static func undoRooms(s: Dictionary, id, rooms, refund, money = 0) -> Dictionary:
	var d = find_dungeon(s, id)
	if locked(s) or d == null:
		return {"ok": false, "message": "今はダンジョンの中を変えられません。"}
	if not validRooms(rooms) or not is_int(refund) or refund < 0 or refund > 9999 or not is_int(money) or money < 0 or money > digCount(rooms, d.rooms) * DIG_COST:
		return {"ok": false, "message": "もどせませんでした。"}
	var trial: Dictionary = d.duplicate()
	trial.rooms = rooms
	if not insideArea(trial) or d.rocks.any(func(i): return rooms[int(i)] != ""):
		return {"ok": false, "message": "もどせませんでした。"}
	if d.kind == "ruin":
		for i in GRID_CELLS:
			if (rooms[i] != "") != (d.rooms[i] != ""):
				return {"ok": false, "message": "もどせませんでした。"}
	d.rooms = rooms.duplicate()
	s.material += int(refund)
	s.maka += int(money)
	var back: Array = []
	if refund:
		back.append("素材%d" % refund)
	if money:
		back.append("%d魔貨" % money)
	return {"ok": true, "message": ("%sをひとつ前の形にもどした（%sがもどった）。" % [d.name, "と".join(back)]) if back else ("%sをひとつ前の形にもどした。" % d.name)}

# ===================================================================
# ===== ここから：経済（魂・相場・宝・製作・しかけ） =====
# ===================================================================
# 数の配列に、その数が入っているか（Godot の has は 1 と 1.0 を別とみなすので）
static func has_val(arr: Array, v) -> bool:
	for x in arr:
		if typeof(x) == typeof(v) or (typeof(x) in [TYPE_INT, TYPE_FLOAT] and typeof(v) in [TYPE_INT, TYPE_FLOAT]):
			if x == v:
				return true
	return false

static func js_num(v) -> float:
	return float(v) if typeof(v) in [TYPE_INT, TYPE_FLOAT] else 0.0

# JS の (v||0)
static func or0(v) -> float:
	return float(v) if typeof(v) in [TYPE_INT, TYPE_FLOAT] and not is_nan(v) else 0.0

static func hash01(a, b, c) -> float:
	var h := imul(int(a), 374761393) ^ imul(int(b), 668265263) ^ imul(int(c), 1274126177)
	h = imul(h ^ (h >> 13), 1274126177)
	h ^= h >> 16
	return float(h & 0xFFFFFFFF) / 4294967296.0

static func soulType(id):
	for t in soulTypes:
		if t.id == id:
			return t
	return null

static func _soul_index(id) -> int:
	for i in soulTypes.size():
		if soulTypes[i].id == id:
			return i
	return -1

static func soulRate(seed, month, id) -> float:
	var index := _soul_index(id)
	if index < 0:
		return 0
	var t: Dictionary = soulTypes[index]
	var wave := 0.55 * JsMath.js_sin(float(month) * (0.9 + index * 0.37) + (int(seed) % 997) * 0.013 + index * 1.9) + 0.45 * (hash01(seed, month, index + 1) * 2 - 1)
	return js_round(t.base * (1 + t.swing * wave) * soulNewsFactor(seed, month, id) * 10) / 10.0

const soulNewsTexts := {"up": ["勇者の噂で、{q}の魂が高騰", "魔界の祭りで、{q}の魂がよく売れる", "錬金術師が買い集めて、{q}の魂が上がった", "魔王城の注文で、{q}の魂が品うす"], "down": ["討伐隊の動きで、{q}の魂が下落", "商人がいっせいに売って、{q}の魂がだぶついた", "聖なる祭りで、{q}の魂を買う人がへった", "うわさがはずれて、{q}の魂が値下がり"]}

static func soulNews(seed, month):
	if not is_int(month) or month < SOUL_NEWS_FROM:
		return null
	var h := func(k): return hash01(seed, month, 100 + k)
	var t: Dictionary = soulTypes[mini(soulTypes.size() - 1, int(floor(h.call(1) * soulTypes.size())))]
	var up: bool = h.call(2) < 0.5
	var size := js_round((0.1 + h.call(3) * 0.1) * 100) / 100.0
	var texts: Array = soulNewsTexts["up" if up else "down"]
	return {"month": month, "id": t.id, "quality": t.quality, "up": up, "size": size, "text": String(texts[mini(texts.size() - 1, int(floor(h.call(4) * texts.size())))]).replace("{q}", t.quality)}

static func soulNewsFactor(seed, month, id) -> float:
	var f := 1.0
	var now = soulNews(seed, month)
	var prev = soulNews(seed, month - 1)
	if now != null and now.id == id:
		f *= 1 + (1 if now.up else -1) * now.size
	if prev != null and prev.id == id:
		f *= 1 + (1 if prev.up else -1) * prev.size / 2
	return f

const monsterNewsTexts := {"up": ["人間の街で{m}狩りの大会。{m}が品うすに", "長雨で{m}の巣が水びたし。数がへった", "魔界の貴族が{m}を買い集めている", "{m}のえさが不作で、育つ数が少ない"], "down": ["{m}が大量発生！　あちこちの洞くつにあふれている", "{m}の新しい巣がいくつも見つかった", "豊作で{m}のえさがたっぷり。よく育った", "となりの国の魔王が{m}を売りに出した"]}

static func _kind_count(count) -> int:
	var f: float = floor(float(count)) if typeof(count) in [TYPE_INT, TYPE_FLOAT] else 0.0
	return maxi(1, mini(MARKET_KINDS.size(), int(f) if f != 0 and not is_nan(f) else 1))

static func monsterNews(seed, month, count):
	if not is_int(month) or month < MONSTER_NEWS_FROM:
		return null
	var n := _kind_count(count)
	var h := func(k): return hash01(seed, month, 300 + k)
	var id: String = MARKET_KINDS[mini(n - 1, int(floor(h.call(1) * n)))]
	var up: bool = h.call(2) < 0.5
	var size := js_round((0.15 + h.call(3) * 0.15) * 100) / 100.0
	var texts: Array = monsterNewsTexts["up" if up else "down"]
	return {"month": month, "id": id, "up": up, "size": size, "text": texts[mini(texts.size() - 1, int(floor(h.call(4) * texts.size())))]}

static func monsterNewsFactor(seed, month, id, count) -> float:
	var f := 1.0
	var now = monsterNews(seed, month, count)
	var prev = monsterNews(seed, month - 1, count)
	if now != null and now.id == id:
		f *= 1 + (1 if now.up else -1) * now.size
	if prev != null and prev.id == id:
		f *= 1 + (1 if prev.up else -1) * prev.size / 2
	return f

# ----- 流行り（人間の街の はやりすたり）と魔導掲示板 -----
# 種と月だけで決まり、保存しない。5か月目から6か月で1めぐり：兆し → 噂 → ブーム（2か月）→ 終わり → しずか。
# ねらわれるのは魔物1種類（仕入れ値と、その魔物を置いた店の来る人が動く）か、ダンジョンの作り方1つ（その作り方の店の来る人が動く）。
const TREND_FROM := 5
const TREND_CYCLE := ["sign", "rumor", "boom", "boom", "end", "calm"]
const TREND_PHASES := {
	"sign": {"name": "兆し", "price": 1.05, "visit": 1.0, "posts": 1},
	"rumor": {"name": "噂", "price": 1.15, "visit": 1.1, "posts": 3},
	"boom": {"name": "ブーム", "price": 1.45, "visit": 1.35, "posts": 6},
	"end": {"name": "終わり", "price": 0.7, "visit": 0.85, "posts": 2},
}
const TREND_KINDS := ["cave", "tower", "ruin"]

static func trend(seed, month) -> Dictionary:
	if not is_int(month) or month < TREND_FROM:
		return {}
	var c := int(month - TREND_FROM) / TREND_CYCLE.size()
	var phase: String = TREND_CYCLE[int(month - TREND_FROM) % TREND_CYCLE.size()]
	if phase == "calm":
		return {}
	var h := func(k): return hash01(seed, c, 700 + k)
	var out := {"cycle": c, "phase": phase, "month": month, "start": TREND_FROM + c * TREND_CYCLE.size()}
	if h.call(1) < 0.3:
		out.kind = "dungeon"
		out.target = TREND_KINDS[mini(2, int(floor(h.call(2) * 3)))]
	else:
		# はじめのうちは安い魔物、めぐるたびに強い魔物も はやる
		var n := mini(MARKET_KINDS.size(), 3 + 2 * c)
		out.kind = "monster"
		out.target = MARKET_KINDS[mini(n - 1, int(floor(h.call(2) * n)))]
	out.merge(TREND_PHASES[phase])
	return out

# はやりの魔物の仕入れ値の倍率
static func trendPrice(seed, month, id) -> float:
	var t := trend(seed, month)
	return float(t.price) if t.get("kind") == "monster" and t.target == id else 1.0

static func hasMonster(d: Dictionary, id: String) -> bool:
	var g = d.get("garrison")
	if not (g is Dictionary):
		return false
	for k in g:
		if String(k).split(":lv")[0] == id and int(g[k]) > 0:
			return true
	return false

# はやりで来る人の倍率（はやりの魔物を置いている店・はやりの作り方の店だけ）
static func trendVisit(s: Dictionary, d: Dictionary, month = null) -> float:
	var t := trend(s.get("seed"), s.get("turn") if month == null else month)
	if t.is_empty():
		return 1.0
	if t.kind == "dungeon":
		return float(t.visit) if d.get("kind") == t.target else 1.0
	return float(t.visit) if hasMonster(d, t.target) else 1.0

# いまのはやりを、プレイヤーがどこまで知っているか。
#   だれでも：噂・ブーム・終わり（魔導掲示板にたくさん出る）
#   宣伝部の担当がいる：兆しの段階で気づく（ミルカが知らせる）
#   調査部の担当がいる：来月どうなるかの見通し
static func trendKnown(s: Dictionary) -> Dictionary:
	var t := trend(s.get("seed"), s.get("turn"))
	var watch_pr: bool = deptHead(s, "pr") != null
	var watch_intel: bool = deptHead(s, "intel") != null
	var known: Dictionary = {} if t.is_empty() or (t.phase == "sign" and not watch_pr) else t
	var next := trend(s.get("seed"), int(s.get("turn")) + 1) if watch_intel else {}
	return {"now": known, "next": next, "pr": watch_pr, "intel": watch_intel, "hidden": not t.is_empty() and known.is_empty()}

const SNS_USERS := ["ゆうしゃ見習いのトム", "まほう使いミナ", "たびの剣士ロウ", "宝さがしのピコ", "ぼうけん好きのサラ", "かけだしのケン", "ベテランのガルド", "吟遊詩人ルル", "めがねの学者ノア", "うで自慢のバルク", "地図屋のエマ", "薬草つみのリリ"]
const SNS_TREND_POSTS := {
	"monster": {
		"sign": ["{m}って、よく見るとかわいくない？", "{m}から、めずらしい物が出たかも……"],
		"rumor": ["{m}のレアドロップ、本当に出たらしい！", "{m}がいる洞くつ、どこ？　さがしてます", "友だちが{m}をたおして自慢してくる"],
		"boom": ["空前の{m}ブーム！　{m}がいるダンジョンに行列", "{m}たおした！　今日も3人で行ってきた", "{m}のいる店、満員で入れなかった……", "{m}グッズ、街で売り切れ", "{m}に会いたくて、となり町から来ました", "{m}のレアドロップ、ついに出た！！"],
		"end": ["{m}、もう飽きたかな", "{m}ブーム、終わったね"],
	},
	"dungeon": {
		"sign": ["{k}のダンジョンって、なんかいいよね", "{k}、ちょっと気になってる"],
		"rumor": ["これからは{k}の時代らしいよ", "{k}のダンジョンが、おしゃれって評判", "{k}めぐり、はじめました"],
		"boom": ["{k}以外のダンジョンは古い！", "{k}めぐり、今週3つ目！", "{k}のダンジョン、どこも人でいっぱい", "{k}こそ本物のぼうけん", "{k}の絵はがきが、はやってる", "{k}に行かない人、いる？"],
		"end": ["{k}、ちょっと見飽きたかも", "{k}ブームも、そろそろ終わりかな"],
	},
}
const SNS_PLAIN_POSTS := ["きょうは薬草つみ。平和な一日", "新しい剣を買った！", "宿屋のシチュー、おいしかった", "雨で ぼうけんは お休み", "魔王の うわさ、こわいね……", "ギルドで仲間をさがしてます", "はじめてダンジョンに入った！　どきどき", "回復薬、もっと安くならないかな", "地図を新しく買った", "ゾルガっていう魔族、強いらしい", "宝箱から銀貨が出た", "スライムにまけた……くやしい"]

# 魔導掲示板の書きこみ（その月）。trend：はやりの書きこみか。「同感」の数でもり上がりが分かる
static func snsPosts(seed, month) -> Array:
	var out: Array = []
	var t := trend(seed, month)
	var n := 0 if t.is_empty() else int(t.posts)
	var h := func(k): return hash01(seed, month, 900 + k)
	if n > 0:
		var pool: Array = SNS_TREND_POSTS[t.kind][t.phase]
		for i in n:
			var likes := int(floor((3 + h.call(i * 3) * 9) * (1 if t.phase == "sign" else 4 if t.phase == "rumor" else 20 if t.phase == "boom" else 3)))
			out.append({"user": SNS_USERS[int(floor(h.call(i * 3 + 1) * SNS_USERS.size())) % SNS_USERS.size()], "text": pool[i % pool.size()], "likes": likes, "trend": true, "kind": t.kind, "target": t.target})
	var plain := 6 - mini(4, n / 2)
	for i in plain:
		var k := 200 + i * 3
		out.append({"user": SNS_USERS[int(floor(h.call(k) * SNS_USERS.size())) % SNS_USERS.size()], "text": SNS_PLAIN_POSTS[int(floor(h.call(k + 1) * SNS_PLAIN_POSTS.size())) % SNS_PLAIN_POSTS.size()], "likes": int(floor(2 + h.call(k + 2) * 14)), "trend": false})
	# ならびは、種と月で決まるまぜかた（同じ値でも順がゆれないよう番号でくらべる）
	var keyed: Array = []
	for i in out.size():
		keyed.append([hash01(seed, month, 1200 + i), i])
	keyed.sort_custom(func(a, b): return a[0] < b[0] or (a[0] == b[0] and a[1] < b[1]))
	return keyed.map(func(e): return out[e[1]])

# ----- ネームド冒険者（名前のある冒険者） -----
# たまに1人、どこかの店に来る（その月のはじめに決まり、魔導掲示板と店の詳細で分かる）。中の形を歩いた結果で決まる：
#   倒す → いい魂が1つ。でも口コミが落ちる（評価と認知度が下がる）。その人はもう来ない
#   満足して帰る → 魔導掲示板で宣伝してくれる（認知度・評価が上がる）。なかよしの度合いが上がる
#   ものたりない・ストレスで帰る → 少しわるい口コミ
const NAMED_FROM := 6
const NAMED := [
	{"id": "pico", "name": "宝さがしのピコ", "level": 4, "job": "thief", "type": "treasure", "kind": "cave", "soul": "silver", "fans": 1.0, "personality": "ちゃっかり者。宝の話になると目がかがやく"},
	{"id": "lulu", "name": "吟遊詩人ルル", "level": 5, "job": "priest", "type": "explorer", "kind": "tower", "soul": "silver", "fans": 1.6, "personality": "歌でうわさを広める人気者。きれいな所が好き"},
	{"id": "emma", "name": "地図屋のエマ", "level": 6, "job": "normal", "type": "explorer", "kind": "ruin", "soul": "gold", "fans": 1.2, "personality": "まだだれも描いていない道をさがしている"},
	{"id": "balk", "name": "うで自慢のバルク", "level": 7, "job": "warrior", "type": "fighter", "kind": "cave", "soul": "gold", "fans": 1.0, "personality": "負けずぎらい。強い魔物ほど燃える"},
	{"id": "noa", "name": "めがねの学者ノア", "level": 8, "job": "mage", "type": "explorer", "kind": "ruin", "soul": "gold", "fans": 1.3, "personality": "しかけを見ると、しらべずにいられない"},
	{"id": "gald", "name": "ベテランのガルド", "level": 10, "job": "warrior", "type": "fighter", "kind": "tower", "soul": "rainbow", "fans": 1.5, "personality": "若い冒険者のあこがれ。かれの話はみんなが聞く"},
]
const NAMED_FRIEND := ["はじめて", "顔なじみ", "常連", "大ファン"]
# reviews：口コミの数（ネームドの口コミはファンが多いので、何人ぶんにもなる）と、そのときの★
const NAMED_GAIN := {"awareness": 12, "reviews": 2, "score": 5.0}
const NAMED_LOSS := {"awareness": -12, "reviews": 4, "score": 1.0}
const NAMED_MEH := {"awareness": -4, "reviews": 1, "score": 2.6}

static func emptyNamed() -> Dictionary:
	return {"met": {}, "plan": null, "last": null}

static func namedInfo(id):
	for n in NAMED:
		if n.id == id:
			return n
	return null

static func isNamedName(name) -> bool:
	return NAMED.any(func(n): return n.name == name)

static func namedMet(s: Dictionary, id: String) -> Dictionary:
	var m = s.named.met.get(id)
	return m if m is Dictionary else {"visits": 0, "friend": 0, "gone": false}

# その月に来るネームド冒険者を決める（月のはじめ。種と月と、いまの店で決まる）
static func planNamed(s: Dictionary) -> void:
	s.named.plan = null
	var month: int = s.turn
	if month < NAMED_FROM or hash01(s.seed, month, 1500) >= 0.5:
		return
	var shops: Array = s.dungeons.filter(func(d): return d.opened)
	if shops.is_empty():
		return
	var pool: Array = NAMED.filter(func(n): return not namedMet(s, n.id).gone and n.level <= 3 + month / 2)
	if pool.is_empty():
		return
	var n: Dictionary = pool[int(floor(hash01(s.seed, month, 1501) * pool.size())) % pool.size()]
	var fav: Array = shops.filter(func(d): return d.kind == n.kind)
	var pick: Array = fav if fav.size() else shops
	var d: Dictionary = pick[int(floor(hash01(s.seed, month, 1502) * pick.size())) % pick.size()]
	s.named.plan = {"id": n.id, "dungeonId": d.id, "month": month}

# 歩いた結果から、口コミと なかよし度を決める。result：defeated・satisfied・pinch・bored・stressed・closed
static func applyNamed(s: Dictionary, d: Dictionary, id: String, result: String) -> Dictionary:
	var n = namedInfo(id)
	var m := namedMet(s, id)
	m = m.duplicate()
	var fx: Dictionary = {}
	var add := 0
	var score := 0.0
	if result == "defeated":
		fx = {"awareness": NAMED_LOSS.awareness}
		add = NAMED_LOSS.reviews
		score = NAMED_LOSS.score
		m.gone = true
		var lot = _lot(s, n.soul)
		if lot != null:
			lot.count += 1
	elif result in ["satisfied", "pinch"]:
		var boost: float = n.fans * (1.0 + 0.25 * m.friend)
		fx = {"awareness": js_round(NAMED_GAIN.awareness * boost)}
		add = int(js_round(NAMED_GAIN.reviews * boost))
		score = NAMED_GAIN.score
		m.friend = mini(NAMED_FRIEND.size() - 1, m.friend + 1)
	elif result == "closed":
		fx = {"awareness": 0}
	else:
		fx = {"awareness": NAMED_MEH.awareness}
		add = NAMED_MEH.reviews
		score = NAMED_MEH.score
	if result != "closed":
		m.visits += 1
	d.awareness = clampf(float(d.awareness) + fx.awareness, 0, 100)
	var before := float(d.rating)
	var list: Array = []
	for i in add:
		list.append(score)
	addReviews(d, list)
	fx.rating = js_round((float(d.rating) - before) * 10) / 10.0
	fx.reviews = add
	s.named.met[id] = m
	s.named.last = {"id": id, "dungeonId": d.id, "month": s.turn, "result": result}
	return fx

static func validNamed(s: Dictionary) -> bool:
	var nm = s.get("named")
	if not (nm is Dictionary) or nm.size() != 3 or not (nm.get("met") is Dictionary):
		return false
	for id in nm.met:
		var m = nm.met[id]
		if namedInfo(id) == null or not (m is Dictionary) or m.size() != 3 or not is_int(m.get("visits")) or m.visits < 0 or not is_int(m.get("friend")) or m.friend < 0 or m.friend >= NAMED_FRIEND.size() or not (m.get("gone") is bool):
			return false
	var p = nm.get("plan")
	if p != null and (not (p is Dictionary) or p.size() != 3 or namedInfo(p.get("id")) == null or not (p.get("dungeonId") is String) or not is_int(p.get("month")) or p.month != s.turn):
		return false
	var l = nm.get("last")
	if l != null and (not (l is Dictionary) or l.size() != 4 or namedInfo(l.get("id")) == null or not (l.get("dungeonId") is String) or not is_int(l.get("month")) or l.month > s.turn or not ["defeated", "satisfied", "pinch", "bored", "stressed", "closed"].has(l.get("result"))):
		return false
	return true

static func monsterMarket(seed, month, id, count = 9) -> float:
	if month < MONSTER_MARKET_FROM:
		return 1
	var i := hashText(str(id)) % 997
	var wave := 0.62 * JsMath.js_sin(float(month) * (0.55 + (i % 7) * 0.09) + (int(seed) % 991) * 0.017 + i * 0.9) + 0.38 * (hash01(seed, month, i + 7) * 2 - 1)
	# 相場・ニュース・はやりが重なっても、いつもの0.45〜2倍の中におさめる
	return js_round(clampf((1 + 0.3 * wave) * monsterNewsFactor(seed, month, id, count) * trendPrice(seed, month, id), 0.45, 2.0) * 100) / 100.0

static func soulRates(seed, month) -> Dictionary:
	var out := {}
	for t in soulTypes:
		out[t.id] = soulRate(seed, month, t.id)
	return out

static func soulChances(level) -> Dictionary:
	var n := maxf(0, level - 2)
	var rainbow := minf(0.1, 0.003 * n)
	var gold := minf(0.3, 0.015 * n)
	var silver := minf(0.45, 0.04 * n)
	return {"rainbow": rainbow, "gold": gold, "silver": silver, "normal": 1 - rainbow - gold - silver}

static func rollSoul(level, random: Callable) -> String:
	var c := soulChances(level)
	var x: float = random.call()
	if x < c.rainbow: return "rainbow"
	if x < c.rainbow + c.gold: return "gold"
	if x < c.rainbow + c.gold + c.silver: return "silver"
	return "normal"

static func saleCash(count, rate) -> int:
	return int(floor(count * rate + 1e-9))

static func soulValue(lots) -> int:
	var sum := 0.0
	for lot in (lots if lots is Array else []):
		var t = soulType(lot.id)
		sum += lot.count * (t.base if t != null else 0)
	return int(js_round(sum))

static func emptySouls() -> Array:
	return soulTypes.map(func(t): return {"id": t.id, "quality": t.quality, "count": 0})

static func validSouls(lots) -> bool:
	if not (lots is Array) or lots.size() != soulTypes.size():
		return false
	for i in lots.size():
		var lot = lots[i]
		if not (lot is Dictionary) or lot.size() != 3 or lot.get("id") != soulTypes[i].id or lot.get("quality") != soulTypes[i].quality or not is_int(lot.get("count")) or lot.count < 0 or lot.count > 1e9:
			return false
	return true

# ===== 宝箱の中身 =====
const CRAFT_SHAPES := ["ring", "sword", "staff", "crown"]
const CRAFT_SOUL_IDS := ["none", "normal", "silver", "gold", "rainbow"]
const CRAFT_COLOR_IDS := ["red", "blue", "black", "white", "gold"]

static func craftId(shape, soul, color):
	var id := "my-%s-%s-%s" % [js_str(shape), js_str(soul), js_str(color)]
	return id if craftItem(id) != null else null

static var craftMemo := {}
static func craftItem(id):
	if not (id is String):
		return null
	var m: PackedStringArray = id.split("-")
	if m.size() != 4 or m[0] != "my" or not CRAFT_SHAPES.has(m[1]) or not CRAFT_SOUL_IDS.has(m[2]) or not CRAFT_COLOR_IDS.has(m[3]):
		return null
	if craftMemo.has(id):
		return craftMemo[id]
	var shape := m[1]
	var soul := m[2]
	var color := m[3]
	var f: Dictionary = craftShapes[shape]
	var p: Dictionary = craftSouls[soul]
	var t = soulType(soul)
	var item := {"name": "%s%s%s" % [craftColors[color].name, p.word, f.name], "kind": "自作の宝", "crafted": true, "shape": shape, "soul": soul, "color": color,
		"material": f.cost, "cost": f.cost + (t.base if t != null else 0), "lure": js_round(f.lure * p.power), "joy": js_round(f.joy * p.power), "fame": js_round(f.fame * p.power), "heal": f.get("heal", 0),
		"hint": "%s%s" % [f.hint, ("。%sをこめて、ふつうの%sの%s倍の力" % [p.name, f.name, js_str(p.power)]) if t != null else ""]}
	item.make_read_only()
	craftMemo[id] = item
	return item

static func itemInfo(id):
	if chestItems.has(id):
		return chestItems[id]
	return craftItem(id)

static func chestItemsFor(c) -> Dictionary:
	var out := {}
	for k in (c if c is Dictionary else {}):
		out[k] = itemInfo(k)
	return out

static func chestKeys(c) -> Array:
	var out: Array = []
	for k in (c if c is Dictionary else {}):
		if itemInfo(k) != null:
			out.append(k)
	return out

static func emptyChest() -> Dictionary:
	var out := {}
	for k in CHEST_IDS:
		out[k] = 0
	return out

static func validChest(c) -> bool:
	if not (c is Dictionary) or c.size() > CHEST_IDS.size() + 24:
		return false
	for k in CHEST_IDS:
		if not c.has(k):
			return false
	for k in c:
		if itemInfo(k) == null or not is_int(c[k]) or c[k] < 0 or c[k] > 9999:
			return false
	return true

static func chestCount(d: Dictionary) -> float:
	var n := 0.0
	for k in chestKeys(d.get("chest")):
		n += or0(d.chest[k])
	return n

static func chestGoods(d: Dictionary) -> float:
	var n := 0.0
	for k in chestKeys(d.get("chest")):
		if not itemInfo(k).get("mimic", false):
			n += or0(d.chest[k])
	return n

static func chestLure(d: Dictionary) -> float:
	var goods := chestGoods(d)
	if not goods:
		return 0
	var n := 0.0
	for k in chestKeys(d.chest):
		if not itemInfo(k).get("mimic", false):
			n += itemInfo(k).lure * or0(d.chest[k])
	return n / goods

static func chestCost(taken) -> float:
	var n := 0.0
	for k in chestKeys(taken):
		n += itemInfo(k).cost * or0(taken[k])
	return n

static func chestFame(taken) -> float:
	var n := 0.0
	for k in chestKeys(taken):
		n += itemInfo(k).fame * or0(taken[k])
	return n

static func chestText(c, empty := "からっぽ") -> String:
	var parts: Array = []
	for k in chestKeys(c):
		if c[k] > 0:
			parts.append("%s%s" % [itemInfo(k).name, js_str(c[k])])
	return "・".join(parts) if parts.size() else empty

static func _sale_zero(s: Dictionary, id) -> void:
	if truthy(s.get("saleDraft")):
		s.saleDraft[id] = 0

static func _lot(s: Dictionary, id):
	for l in s.get("soulLots", []):
		if l.id == id:
			return l
	return null

static func fillChest(s: Dictionary, id, item, quantity) -> Dictionary:
	var d = find_dungeon(s, id)
	var t = itemInfo(item)
	if locked(s) or d == null:
		return {"ok": false, "message": "今は宝を入れられません。"}
	if t == null or not is_int(quantity) or quantity < 1 or quantity > 999:
		return {"ok": false, "message": "宝の種類か数がおかしいです。"}
	var crafted: bool = t.get("crafted", false)
	if crafted:
		var can := canCraft(s, t.shape, t.soul)
		if not can.ok:
			return can
	var material: float = t.material if crafted else t.cost
	var lot = _lot(s, t.soul) if crafted and t.soul != "none" else null
	if s.material < material * quantity:
		return {"ok": false, "message": "宝の製作素材が足りません。"}
	if lot != null and lot.count < quantity:
		return {"ok": false, "message": "%sが足りません（あと%s個）。" % [craftSouls[t.soul].name, js_str(quantity - lot.count)]}
	for k in d.chest.keys():
		if k != item and not truthy(d.chest[k]) and not chestItems.has(k):
			d.chest.erase(k)
	if not d.chest.has(item) and d.chest.size() >= CHEST_IDS.size() + 24:
		return {"ok": false, "message": "宝箱に入れる種類が多すぎます。"}
	if or0(d.chest.get(item)) + quantity > 9999:
		return {"ok": false, "message": "宝箱がいっぱいです。"}
	s.material -= material * quantity
	if lot != null:
		lot.count -= quantity
		_sale_zero(s, lot.id)
	d.chest[item] = or0(d.chest.get(item)) + quantity
	if crafted and not s.crafted.has(item):
		s.crafted.push_front(item)
		s.crafted.resize(mini(s.crafted.size(), 8))
	var head = craftHead(s) if crafted else null
	var up: bool = crafted and craftGrow(s, quantity)
	# JS では宝を作らないとき levelUp がない（undefined）
	return {"ok": true, "levelUp": up if crafted else null, "message": "%sの宝箱に%sを%s個入れた。%s" % [d.name, ("自作の宝「%s」" % t.name) if crafted else t.name, js_str(quantity), ("%sの腕が上がった（Lv%s）！" % [head.name, js_str(head.level)]) if up else ""]}

static func takeFromChest(d: Dictionary, n) -> Dictionary:
	var taken := emptyChest()
	for i in int(n):
		var best = null
		for k in chestKeys(d.chest):
			if not itemInfo(k).get("mimic", false) and d.chest[k] > 0 and (best == null or d.chest[k] > d.chest[best]):
				best = k
		if best == null:
			break
		d.chest[best] -= 1
		taken[best] = or0(taken.get(best)) + 1
	return taken

# ===== 製作部 =====
const NO_SKILL := {"name": "見ならい", "shapes": ["ring"], "forge": [], "hint": "小さな指輪なら作れる"}

static func craftSkill(race) -> Dictionary:
	return craftSkills.get(race, NO_SKILL)

static func craftHead(s: Dictionary):
	return deptHead(s, "craft")

static func craftLevel(s: Dictionary) -> int:
	var p = craftHead(s)
	return maxi(1, int(p.level) + statBonus(p, "dex")) if p != null else 0

static func _who(field: String, value) -> String:
	var who: Array = []
	for r in craftSkills:
		if craftSkills[r][field].has(value):
			who.append(r)
	return "・".join(who)

static func canCraft(s: Dictionary, shape, soul) -> Dictionary:
	var p = craftHead(s)
	if p == null:
		return {"ok": false, "message": "製作部に担当の魔族を任命しよう。"}
	var k := craftSkill(p.race)
	if not k.shapes.has(shape):
		return {"ok": false, "message": "%s（%s）は%sを作れません。%sなら作れます。" % [p.name, p.race, craftShapes.get(shape, {}).get("name", "その形"), _who("shapes", shape)]}
	var lv := craftLevel(s)
	if lv < CRAFT_SOUL_LEVELS[soul]:
		return {"ok": false, "message": "%sをこめるには、担当の腕前がLv%sになる必要があります（いまLv%s。Lvと きようさで上がる）。" % [craftSouls[soul].name, js_str(CRAFT_SOUL_LEVELS[soul]), js_str(lv)]}
	return {"ok": true}

static func canForge(s: Dictionary, part) -> Dictionary:
	var p = craftHead(s)
	if p == null:
		return {"ok": false, "message": "製作部に担当の魔族を任命しよう。"}
	if not craftSkill(p.race).forge.has(part):
		return {"ok": false, "message": "%s（%s）は%sをきたえられません。%sならきたえられます。" % [p.name, p.race, forgeParts[part].name, _who("forge", part)]}
	return {"ok": true}

static func _lord_power(s: Dictionary) -> float:
	var l = s.get("lord")
	return or0(l.get("power")) if l is Dictionary else 0.0

static func craftGrow(s: Dictionary, n) -> bool:
	var p = craftHead(s)
	var cap := levelCap(_lord_power(s))
	if p == null or p.level >= cap:
		return false
	p.xp += n
	var up := false
	while p.xp >= p.level * 12 and p.level < cap:
		p.xp -= p.level * 12
		p.level += 1
		up = true
	return up

# ===== しかけをきたえる =====
static func emptyForge() -> Dictionary:
	return {"trap": 0, "pit": 0, "secret": 0}

static func validForge(f) -> bool:
	if not (f is Dictionary) or f.size() != 3:
		return false
	for k in forgeParts:
		if not is_int(f.get(k)) or f[k] < 0 or f[k] > FORGE_MAX:
			return false
	return true

static func forgeQuote(s: Dictionary, part):
	var lv = s.get("forge", {}).get(part) if s.get("forge") is Dictionary else null
	if forgeParts.has(part) and typeof(lv) in [TYPE_INT, TYPE_FLOAT] and lv < FORGE_MAX:
		return forgeCosts[int(lv)]
	return null

static func forgePart(s: Dictionary, part) -> Dictionary:
	var cost = forgeQuote(s, part)
	var info = forgeParts.get(part)
	if locked(s):
		return {"ok": false, "message": "月末を終えてからきたえよう。"}
	if info == null:
		return {"ok": false, "message": "きたえるしかけをえらぼう。"}
	if not partUnlocked(s, part):
		return {"ok": false, "message": "%sを置けるようになってから、きたえられます。" % info.name}
	var can := canForge(s, part)
	if not can.ok:
		return can
	if s.forge[part] < FORGE_MAX and s.forge[part] >= forgeLicenseMax(s, part):
		var need = forgeLicenseNeed(part, s.forge[part] + 1)
		return {"ok": false, "message": "%sを%s段目にきたえるには、総務部に「%s」を持つ魔族が必要です。" % [info.name, js_str(s.forge[part] + 1), LICENSES[need].name]}
	if cost == null:
		return {"ok": false, "message": "%sはもう いちばん強いです。" % info.name}
	var lot = _lot(s, cost.soul)
	if s.material < cost.material or lot == null or lot.count < cost.souls:
		return {"ok": false, "message": "素材%sと%s%s個が必要です。" % [js_str(cost.material), craftSouls[cost.soul].name, js_str(cost.souls)]}
	s.material -= cost.material
	lot.count -= cost.souls
	_sale_zero(s, lot.id)
	s.forge[part] += 1
	return {"ok": true, "message": "%sをきたえた（段階%s）：%s。" % [info.name, js_str(s.forge[part]), info.steps[int(s.forge[part]) - 1]]}

# ===================================================================
# ===== ここから：会社（社員・部署・資格・称号・ライバル・チャレンジ） =====
# ===================================================================
static func levelCap(power) -> int:
	var cap: int = levelCaps[0].level
	for c in levelCaps:
		if power >= c.power:
			cap = c.level
	return cap

static func nextLevelCap(power):
	for c in levelCaps:
		if c.power > power:
			return c
	return null

# ----- 部署 -----
static func emptyDepts() -> Dictionary:
	var out := {}
	for k in DEPT_IDS:
		out[k] = null
	return out

static func deptHead(s: Dictionary, dept):
	var depts = s.get("depts")
	var id = depts.get(dept) if depts is Dictionary else null
	return person(s, id) if truthy(id) else null

static func deptWage(s: Dictionary) -> float:
	var n := 0.0
	for k in DEPT_IDS:
		var p = deptHead(s, k)
		n += or0(p.get("wage")) if p != null else 0.0
	for id in s.get("general", []):
		var p = person(s, id)
		n += or0(p.get("wage")) if p != null else 0.0
	return n

static func likeName(id) -> String:
	if id == "boss":
		return "ボス"
	return DEPTS.get(id, {}).get("name", "")

static func likesJob(p, job) -> bool:
	return p != null and p.get("likes") == job

const NO_DEPT_SKILL := {"name": "見ならい", "hint": "とくに得意はない"}
static func deptSkill(dept, race) -> Dictionary:
	if dept == "craft":
		return craftSkill(race)
	return deptSkills.get(dept, {}).get(race, NO_DEPT_SKILL)

static func _r(v: float, k: float) -> float:
	return js_round(v * k) / k

# あとから足した種族の部の働き（deptSkills の名前と同じ中身）。
# 宣伝部・経理部・調査部は [もと, Lvごと] の値に置きかえる（"exact" は先読み・予報を正確に）。魔物管理部は足し算（あとで上限・下限にとめる）
const RACE_PERKS := {
	"pr": {"インプ": {"rumor": [1.3, 0]}, "ハーピー": {"visitors": [1.05, 0.01]}, "セイレーン": {"visitors": [1.08, 0.01]}, "サキュバス": {"visitors": [1.06, 0.01], "rumor": [1.5, 0]}},
	"finance": {"ドワーフ": {"upkeep": [0.93, -0.01]}, "魔女": {"exact": true}, "ヴァンパイア": {"soul": [1.04, 0.01]}, "リッチ": {"soul": [1.04, 0.01], "exact": true}},
	"intel": {"ハーピー": {"threat": [0.9, -0.01]}, "ウェアウルフ": {"threat": [0.88, -0.01]}, "ダークエルフ": {"threat": [0.84, -0.01], "exact": true}, "亡霊騎士": {"threat": [0.86, -0.01]}},
	"monster": {"インプ": {"buy": -0.05}, "ウェアウルフ": {"power": 0.04, "refill": 0.1}, "ミノタウロス": {"power": 0.08, "loss": 0.1}, "亡霊騎士": {"refill": 0.2}, "ヴァンパイア": {"power": 0.05}},
}
static func _race_perk(e: Dictionary, dept: String, race, lv: float) -> void:
	var perk: Dictionary = RACE_PERKS.get(dept, {}).get(race, {})
	for k in perk:
		if k == "exact":
			if dept == "finance": e.foresight = "exact"
			if dept == "intel": e.forecast = "exact"
		elif dept == "monster":
			e[k] = e[k] + perk[k]
		else:
			e[k] = _r(perk[k][0] + perk[k][1] * lv, 1000)

static func deptEffect(s: Dictionary, dept) -> Dictionary:
	var p = deptHead(s, dept)
	var research = s.get("research")
	var lv := 0.0
	if p != null:
		lv = maxf(0, or0(p.get("level")) + (or0(research.get("dept")) if research is Dictionary else 0.0) + statBonus(p, DEPT_STAT.get(dept, "")) + (1 if likesJob(p, dept) else 0))
	var race = p.get("race") if p != null else null
	if dept == "pr":
		var e := {"auto": 0, "visitors": 1, "level": 0, "rumor": 1, "guard": 0}
		if p == null:
			return e
		e.auto = 1 + ceil(lv / 2)
		e.guard = _r(clamp_(0.2 + 0.05 * lv, 0.2, GUARD_MAX), 100)
		if race == "大スライム": e.auto += 2
		if race == "ゴブリン" or race == "竜族": e.visitors = 1.06 + 0.01 * lv
		if race == "鬼族" or race == "竜族": e.rumor = 1.5
		if race == "死霊族":
			e.level = 1
			e.visitors = 0.95
		_race_perk(e, "pr", race, lv)
		return e
	if dept == "finance":
		var e := {"foresight": null, "upkeep": 1, "drops": 1, "soul": 1, "books": 0}
		if p == null:
			return e
		e.foresight = "exact" if lv >= 3 or race == "大スライム" else "trend"
		if race == "大スライム": e.upkeep = 0.98
		if race == "ゴブリン": e.upkeep = 0.92 - 0.01 * lv
		if race == "竜族": e.upkeep = 0.95 - 0.01 * lv
		if race == "鬼族": e.drops = 1.15 + 0.02 * lv
		if race == "死霊族" or race == "竜族": e.soul = 1.03 + 0.01 * lv
		_race_perk(e, "finance", race, lv)
		e.books = licenseBooks(p)
		if e.books:
			e.foresight = "exact"
			e.soul = _r(e.soul * (1 + BOOKS_SALE[e.books]), 1000)
			if e.books >= 3:
				e.upkeep = _r(e.upkeep * 0.95, 1000)
		return e
	if dept == "intel":
		var e := {"threat": 1, "forecast": null, "news": false}
		if p == null:
			return e
		e.forecast = "exact" if lv >= 3 or race == "死霊族" or race == "竜族" else "rough"
		e.news = true
		e.threat = {"大スライム": 0.95, "ゴブリン": 0.9 - 0.01 * lv, "鬼族": 0.88 - 0.01 * lv, "死霊族": 0.82 - 0.01 * lv, "竜族": 0.8 - 0.01 * lv}.get(race, 0.97)
		_race_perk(e, "intel", race, lv)
		return e
	if dept == "monster":
		var e := {"refill": 0, "buy": 1, "power": 1, "loss": 1, "keeper": false}
		if p == null:
			return e
		var st := maxf(0, statBonus(p, "str"))
		var cha := maxf(0, statBonus(p, "cha"))
		e.keeper = hasLicense(p, "beastkeeper")
		e.refill = 0.3 + 0.08 * lv + (0.2 if race == "死霊族" or race == "竜族" else 0.0) + (0.15 if e.keeper else 0.0)
		e.buy = 0.95 - 0.02 * lv - (0.08 if race == "ゴブリン" else 0.0) - (0.05 if e.keeper else 0.0) + 0.05 * cha
		e.power = 1 + 0.04 * st + (0.08 if race == "鬼族" else 0.05 if race == "竜族" else 0.0)
		e.loss = 1 + 0.1 * st - 0.1 * cha - (0.1 if race == "大スライム" else 0.0) + (0.1 if race == "鬼族" else 0.0)
		_race_perk(e, "monster", race, lv)
		e.refill = _r(clamp_(e.refill, 0, 1), 100)
		e.buy = _r(clamp_(e.buy, 0.7, 1.15), 100)
		e.power = _r(clamp_(e.power, 1, 1.3), 100)
		e.loss = _r(clamp_(e.loss, 0.6, 1.4), 100)
		return e
	return {}

static func deptResearchCost(s: Dictionary) -> float:
	return 60 + 40 * or0(s.research.get("dept"))

static func _dept_any_open(s: Dictionary) -> bool:
	for k in DEPT_IDS:
		if s.talksSeen.has(DEPTS[k].talk):
			return true
	return false

static func researchDept(s: Dictionary) -> Dictionary:
	if locked(s):
		return {"ok": false, "message": "今は研究できません。"}
	if not _dept_any_open(s):
		return {"ok": false, "message": "部ができると、部署の研修ができます。"}
	if or0(s.research.get("dept")) >= DEPT_RESEARCH_MAX:
		return {"ok": false, "message": "部署の研修はもう完了しています。"}
	var cost := deptResearchCost(s)
	if s.maka < cost:
		return {"ok": false, "message": "部署の研修には%s魔貨が必要です。" % js_str(cost)}
	s.maka -= cost
	s.research.dept = or0(s.research.get("dept")) + 1
	return {"ok": true, "message": "部署の研修をした。どの部の担当も、Lvが%s上がったのと同じ働きをする。" % js_str(s.research.dept)}

# ----- 能力値 -----
const PLAIN_STATS := {"str": 4, "wis": 4, "cha": 4, "dex": 4, "agi": 4}
static func rollStats(race, key) -> Dictionary:
	var b: Dictionary = raceStats.get(race, PLAIN_STATS)
	var out := {}
	for k in STAT_IDS:
		out[k] = clamp_(b[k] + (0 if key == null else hashText("%s|%s" % [js_str(key), k]) % 3 - 1), 1, 10)
	return out

static func candidateStats(s: Dictionary, index):
	var pool := candidatePool(s)
	if not is_int(index) or index < 0 or index >= pool.size():
		return null
	return pool[int(index)].stats

const candidateNames := {"大スライム": ["プルン", "モチ", "ポテ", "ぷにお", "ゼリィ", "タプン", "ムニ"], "ゴブリン": ["ギル", "ゴブ太", "ラッカ", "チビ", "ズック", "ノコ", "ピコ"], "鬼族": ["ガラン", "ゴウキ", "アカネ", "テツ", "オボロ", "ライ", "ザンバ"], "死霊族": ["ネロ", "シェイド", "モルテ", "カゲ", "リッチ", "ユーレ", "ボーン"], "竜族": ["ヴァルグ", "イグニ", "ドラコ", "ザフィル", "ルビア", "ゴルド", "シグル"],
	"インプ": ["ピック", "チッチ", "ポコ", "イタズ", "キキ", "モモ", "ププ"], "ハーピー": ["ピイ", "フェザ", "ソラ", "ハネコ", "ツバサ", "ピルル", "カゼミ"],
	"ドワーフ": ["ガンツ", "ボルド", "ドルフ", "ハンマ", "グリム", "テツオ", "ブロン"], "ウェアウルフ": ["ガロ", "ウルフ", "キバ", "ルガ", "フェン", "ハウル", "ロボ"],
	"ダークエルフ": ["シルヴァ", "ノワ", "リーフ", "エルザ", "カゲハ", "ミスティ", "ユエ"], "ミノタウロス": ["ブル", "モーガン", "ツノダ", "タウロ", "ゴズ", "バッファ", "ドン"],
	"魔女": ["ベラ", "マギー", "ヘクセ", "ルーナ", "グリマ", "オババ", "ミント"], "セイレーン": ["ローレ", "マリン", "シエラ", "ウタ", "パール", "ナミ", "コーラ"],
	"ヴァンパイア": ["カーミラ", "ヴラド", "ノクタ", "ブラッド", "ルージュ", "クロム", "アゼル"], "サキュバス": ["リリム", "ミルル", "ラブラ", "ユメ", "ナイト", "ローズ", "キャンディ"],
	"亡霊騎士": ["バルド", "ナイトレス", "アーマ", "ゴスト", "シルバ", "ランス", "ヘルム"], "リッチ": ["ノクス", "モルド", "アーク", "ネクロ", "ソウル", "ゼノ", "エルダ"]}

static func candidatePool(s: Dictionary) -> Array:
	var power := _lord_power(s)
	var open: Array = candidates.filter(func(c): return power >= c.power)
	var tag := "cand|%s|%s|" % [js_str(s.get("seed")), js_str(s.get("turn"))]
	var h := func(k: String) -> int: return hashText(tag + k)
	var kinds := ["ace", "licensed", "plain"]
	var shift: int = h.call("kind") % 3
	var firsts: Array = LICENSE_IDS.filter(func(id): return not LICENSES[id].has("needs"))
	var out: Array = []
	for i in CANDIDATE_COUNT:
		var base: Dictionary = open[mini(open.size() - 1, int(floor(open.size() * float(h.call("race%d" % i) % 1000) / 1000.0)))]
		var kind: String = kinds[(i + shift) % 3]
		var stats := rollStats(base.race, "hire|%s|%s|%d" % [js_str(s.get("seed")), js_str(s.get("turn")), i])
		var names: Array = candidateNames.get(base.race, ["ナナシ"])
		var top: String = STAT_IDS[0]
		for k in STAT_IDS:
			if stats[k] > stats[top]:
				top = k
		var likes
		var license = null
		var wage = base.wage
		var cost = base.cost
		if kind == "ace":
			var talent: String = STAT_IDS[h.call("talent%d" % i) % STAT_IDS.size()]
			stats[talent] = clamp_(stats[talent] + 2, 1, 10)
			var other: Array = LIKE_IDS.filter(func(j): return JOB_STAT[j] != talent)
			likes = other[h.call("like%d" % i) % other.size()]
			cost = js_round(base.cost * 1.2)
		elif kind == "licensed":
			license = firsts[h.call("lic%d" % i) % firsts.size()]
			likes = LIKE_IDS[h.call("like%d" % i) % LIKE_IDS.size()]
			wage = base.wage + 1
			cost = js_round(base.cost * 1.5)
		else:
			var fit: Array = LIKE_IDS.filter(func(j): return JOB_STAT[j] == top)
			likes = fit[h.call("like%d" % i) % fit.size()] if fit.size() else "boss"
			cost = js_round(base.cost * 0.8)
		out.append({"name": names[h.call("name%d" % i) % names.size()], "race": base.race, "level": base.level, "cost": cost, "wage": wage, "power": base.power, "stats": stats, "likes": likes, "license": license, "kind": kind})
	return out

static func statOf(p, k) -> float:
	if p == null or not truthy(p.get("stats")):
		return 5
	var lv = p.get("level")
	return clamp_(float(p.stats.get(k, NAN)) + floor((or0(lv) - 1 if truthy(lv) else 0.0) / 3), 1, 10)

static func statBonus(p, k) -> int:
	return int(floor((statOf(p, k) - 5) / 2))

# ----- 資格 -----
static func generalOpen(s: Dictionary) -> bool:
	var t = s.get("talksSeen")
	return t is Array and t.has("tricks")

static func generalLicenseTops() -> Array:
	return LICENSE_IDS.filter(func(id):
		if LICENSES[id].has("place"):
			return false
		for o in LICENSE_IDS:
			if LICENSES[o].get("needs") == id:
				return false
		return true)

static func licensePlace(id) -> String:
	var place = LICENSES.get(id, {}).get("place")
	return DEPTS[place].name if truthy(place) else "総務部"

static func licenseBooks(p) -> int:
	var n := 0
	for id in LICENSE_IDS:
		if LICENSES[id].has("books") and hasLicense(p, id):
			n = maxi(n, int(LICENSES[id].books))
	return n

static func examEligible(p, id) -> bool:
	var L = LICENSES.get(id)
	if p == null or L == null or hasLicense(p, id):
		return false
	if L.has("needs") and not hasLicense(p, L.needs):
		return false
	return p.licenses.size() == 0 or p.licenses[0] == L.get("needs")

static func forgeLicensed(part) -> bool:
	for id in LICENSE_IDS:
		if LICENSES[id].has("forge") and LICENSES[id].forge.parts.has(part):
			return true
	return false

static func forgeLicenseMax(s: Dictionary, part) -> int:
	if not forgeLicensed(part):
		return FORGE_MAX
	var m := 0
	for id in LICENSE_IDS:
		if LICENSES[id].has("forge") and LICENSES[id].forge.parts.has(part) and generalLicensed(s, id):
			m = maxi(m, int(LICENSES[id].forge.level))
	return m

static func forgeLicenseNeed(part, level):
	var best = null
	for id in LICENSE_IDS:
		var L: Dictionary = LICENSES[id]
		if L.has("forge") and L.forge.parts.has(part) and L.forge.level >= level and (best == null or L.forge.level < LICENSES[best].forge.level):
			best = id
	return best

static func licenseProblems() -> Array:
	var out: Array = []
	for id in LICENSE_IDS:
		var L: Dictionary = LICENSES[id]
		if not truthy(L.get("name")) or not truthy(L.get("hint")): out.append("%s：name と hint が要る" % id)
		if not STATS.has(L.get("stat")): out.append("%s：stat が能力値ではない" % id)
		if not is_int(L.get("need")) or L.need < 1 or L.need > 10: out.append("%s：need は1〜10" % id)
		if not is_int(L.get("fee")) or L.fee < 0: out.append("%s：fee は0以上" % id)
		if truthy(L.get("needs")) and (not LICENSES.has(L.needs) or L.needs == id): out.append("%s：needs の資格がない" % id)
		for part in L.get("parts", []):
			if not roomParts.has(part): out.append("%s：パーツ %s がない" % [id, part])
			elif partLicense(part) != id: out.append("%s：パーツ %s はほかの資格にもある" % [id, part])
		if L.has("forge"):
			var fp = L.forge.get("parts")
			if not (fp is Array) or fp.size() == 0 or fp.any(func(part): return not forgeParts.has(part)): out.append("%s：forge.parts はきたえられるしかけ" % id)
			if not is_int(L.forge.get("level")) or L.forge.level < 1 or L.forge.level > FORGE_MAX: out.append("%s：forge.level は1〜%d" % [id, FORGE_MAX])
		if L.has("place") and not DEPTS.has(L.place): out.append("%s：place が部署ではない" % id)
		if L.has("books") and (not is_int(L.books) or L.books < 1 or L.books > BOOKS_SALE.size() - 1 or L.get("place") != "finance"): out.append("%s：books は1〜%dで、place は finance" % [id, BOOKS_SALE.size() - 1])
		if not L.get("parts", []).size() and not L.has("forge") and not truthy(L.get("books")): out.append("%s：できること（parts か forge か books）がない" % id)
		if truthy(L.get("place")) and (L.has("parts") or L.has("forge")): out.append("%s：parts と forge は総務部の資格だけ" % id)
	for id in LICENSE_IDS:
		var seen := {}
		var at = id
		while LICENSES.has(at) and truthy(LICENSES[at].get("needs")):
			if seen.has(at):
				out.append("%s：needs が輪になっている" % id)
				break
			seen[at] = true
			at = LICENSES[at].needs
	return out

static func examChance(p, id) -> float:
	var L = LICENSES.get(id)
	if p == null or L == null:
		return 0
	return clamp_(js_round((0.6 + 0.1 * (statOf(p, L.stat) - L.need)) * 100), 10, 95)

static func licenseReady(s: Dictionary) -> bool:
	return generalOpen(s)

static func canExam(s: Dictionary, p, id) -> Dictionary:
	var L = LICENSES.get(id)
	if p == null or L == null:
		return {"ok": false, "message": "資格をえらんでください。"}
	if not licenseReady(s):
		return {"ok": false, "message": "総務部ができると、資格の試験を受けられます。"}
	if hasLicense(p, id):
		return {"ok": false, "message": "%sは%sをもう持っています。" % [p.name, L.name]}
	if L.has("needs") and not hasLicense(p, L.needs):
		return {"ok": false, "message": "%sは、%sを持っていると受けられます。" % [L.name, LICENSES[L.needs].name]}
	if not examEligible(p, id):
		return {"ok": false, "message": "資格は1人1つまで。%sはもう%sを持っています。" % [p.name, LICENSES[p.licenses[0]].name]}
	if p.get("examTurn") == s.turn:
		return {"ok": false, "message": "%sは今月もう試験を受けました。来月また受けられます。" % p.name}
	if truthy(p.get("injury")):
		return {"ok": false, "message": "%sはけがでお休み中です。" % p.name}
	if s.maka < L.fee:
		return {"ok": false, "message": "受験料%s魔貨が足りません。" % js_str(L.fee)}
	return {"ok": true}

static func takeExam(s: Dictionary, pid, id) -> Dictionary:
	if locked(s):
		return {"ok": false, "message": "月末を終えてから試験を受けよう。"}
	var p = person(s, pid)
	var c := canExam(s, p, id)
	if not c.ok:
		return c
	var L: Dictionary = LICENSES[id]
	var chance := examChance(p, id)
	s.maka -= L.fee
	p.examTurn = s.turn
	var roll := hashText("exam|%s|%s|%s|%s" % [js_str(s.seed), js_str(s.turn), p.id, id]) % 100
	if roll < chance:
		p.licenses = [id]
		var hint: String = L.hint
		if hint.ends_with("。"):
			hint = hint.left(hint.length() - 1)
		return {"ok": true, "passed": true, "message": "%sが%sに合格しました！ %sにいると、%s。" % [p.name, L.name, licensePlace(id), hint]}
	return {"ok": true, "passed": false, "message": "%sは%sに落ちてしまった……（合格の見こみ%s%%）。来月また受けられます。" % [p.name, L.name, js_str(chance)]}

# ----- 社員 -----
static func makePerson(s: Dictionary, spec: Dictionary) -> Dictionary:
	var id := "person-%s" % js_str(s.nextId)
	s.nextId += 1
	var level = spec.get("level")
	var wage = spec.get("wage")
	return {"id": id, "name": spec.name, "race": spec.get("race") if truthy(spec.get("race")) else "魔族", "level": level if truthy(level) else 1, "xp": or0(spec.get("xp")), "injury": or0(spec.get("injury")), "absence": or0(spec.get("absence")), "wage": wage if truthy(wage) else 1,
		"stats": spec.stats if truthy(spec.get("stats")) else rollStats(spec.get("race"), null), "licenses": [spec.license] if truthy(spec.get("license")) else [], "examTurn": 0, "likes": spec.likes if LIKE_IDS.has(spec.get("likes")) else "boss"}

const ROLES := ["boss", "subBoss", "manager", "keeper"]
static func assignment(s: Dictionary, id):
	for d in s.dungeons:
		for role in ROLES:
			if d.get(role + "Id") == id:
				return {"dungeon": d, "role": role}
	if truthy(id) and s.get("depts") is Dictionary:
		for k in DEPT_IDS:
			if s.depts.get(k) == id:
				return {"dungeon": null, "role": k}
	if truthy(id) and s.get("general") is Array and s.general.has(id):
		return {"dungeon": null, "role": "general"}
	return null

static func newCompany(s: Dictionary) -> Dictionary:
	s.people = []
	s.people.append(makePerson(s, {"name": "ポヨン", "race": "大スライム", "likes": "boss"}))
	s.hired = {"turn": 0, "taken": []}
	s.lord = {"power": 0, "rank": 0, "celebrated": 0}
	s.scenarioId = "starter"
	s.scenarioProfitStart = 0
	s.soulLots = emptySouls()
	s.saleDraft = {}
	s.introSeen = false
	s.talksSeen = []
	s.unlocks = {"start": 1}
	s.crafted = []
	s.forge = emptyForge()
	s.depts = emptyDepts()
	s.general = []
	s.remodeled = false
	s.surveyMonth = 0
	s.named = emptyNamed()
	s.copycats = []
	return s

static func derive(s: Dictionary) -> void:
	for d in s.dungeons:
		var p = person(s, d.get("bossId"))
		d.bossState = p if p != null else {"name": "ボス不在", "level": 1, "xp": 0, "injury": 0, "absence": 0}
	updateRank(s)

static func hireTaken(s: Dictionary, index) -> bool:
	var h = s.get("hired")
	return h is Dictionary and h.get("turn") == s.turn and has_val(h.taken, index)

static func hire(s: Dictionary, index) -> Dictionary:
	if locked(s):
		return {"ok": false, "message": "月末を終えてから採用しよう。"}
	var pool := candidatePool(s)
	var spec = pool[int(index)] if is_int(index) and index >= 0 and index < pool.size() else null
	if spec == null:
		return {"ok": false, "message": "採用候補をえらんでください。"}
	if hireTaken(s, index):
		return {"ok": false, "message": "%sはもう入社しました。来月また新しい候補が来ます。" % spec.name}
	if _lord_power(s) < spec.power:
		return {"ok": false, "message": "%sは、魔力が%sになると来てくれます（いま魔力%s）。魂を取り込んで魔力を上げよう。" % [spec.race, js_str(spec.power), js_str(_lord_power(s))]}
	if s.maka < spec.cost:
		return {"ok": false, "message": "採用するお金が足りません。"}
	var name: String = spec.name
	for q in s.people:
		if q.name == spec.name:
			name = spec.name + js_str(s.nextId)
			break
	var sp: Dictionary = spec.duplicate()
	sp.name = name
	var p := makePerson(s, sp)
	s.maka -= spec.cost
	s.people.append(p)
	if s.hired.turn != s.turn:
		s.hired = {"turn": s.turn, "taken": []}
	s.hired.taken.append(index)
	return {"ok": true, "person": p, "message": "%sが入社しました。まだ待機中です（好きな仕事：%s）。" % [p.name, likeName(p.likes)]}

static func assign(s: Dictionary, id, dungeonId, role) -> Dictionary:
	if locked(s) or person(s, id) == null:
		return {"ok": false, "message": "今は任命できません。"}
	var target: Variant = find_dungeon(s, dungeonId) if truthy(dungeonId) else null
	var dept = role if not truthy(dungeonId) and DEPT_IDS.has(role) else null
	var general: bool = not truthy(dungeonId) and role == "general"
	if general and not generalOpen(s):
		return {"ok": false, "message": "総務部はまだありません。"}
	if general and not s.general.has(id) and s.general.size() >= GENERAL_SEATS:
		return {"ok": false, "message": "総務部の席は%dつまでです。だれかを待機にもどそう。" % GENERAL_SEATS}
	if general and s.general.has(id):
		return {"ok": true, "message": "すでに総務部にいます。"}
	if truthy(dungeonId) and (target == null or not ROLES.has(role)):
		return {"ok": false, "message": "任命先を確認してください。"}
	for d in s.dungeons:
		for r in ROLES:
			if d.get(r + "Id") == id:
				d[r + "Id"] = null
	for k in DEPT_IDS:
		if s.depts.get(k) == id:
			s.depts[k] = null
	s.general = s.general.filter(func(g): return g != id)
	if target != null:
		target[role + "Id"] = id
	if dept != null:
		s.depts[dept] = id
	if general:
		s.general.append(id)
	derive(s)
	var nm: String = person(s, id).name
	var msg: String
	if target != null: msg = "%sを%sに任命しました。前任者は待機しています。" % [nm, target.name]
	elif dept != null: msg = "%sを%sの担当に任命しました。前の担当は待機しています。" % [nm, DEPTS[dept].name]
	elif general: msg = "%sを総務部に入れました。" % nm
	else: msg = "%sは待機になりました。" % nm
	return {"ok": true, "message": msg}

static func train(s: Dictionary, id) -> Dictionary:
	var p = person(s, id)
	var cost: float = 8 + p.level * 4 if p != null else 0.0
	var cap := levelCap(_lord_power(s))
	var nxt = nextLevelCap(_lord_power(s))
	if p != null and p.level >= cap and cap < 10:
		return {"ok": false, "message": "いまの魔力ではLv%dまでしか育てられません。魔力%sでLv%sまで育てられます。" % [cap, js_str(nxt.power), js_str(nxt.level)]}
	if locked(s) or p == null or p.level >= 10 or s.maka < cost:
		return {"ok": false, "message": "育成の費用かレベル上限を確認してください。"}
	s.maka -= cost
	p.level += 1
	p.xp = 0
	return {"ok": true, "message": "%sがLv%sになりました。" % [p.name, js_str(p.level)]}

static func salary(s: Dictionary, d: Dictionary) -> float:
	var n := 0.0
	for r in ROLES:
		var p = person(s, d.get(r + "Id"))
		n += or0(p.get("wage")) if p != null else 0.0
	return n

static func subBossPower(s: Dictionary, d: Dictionary) -> float:
	var p = person(s, d.get("subBossId"))
	return maxf(1, 6 + p.level * 3 + (statOf(p, "str") - 5)) if p != null and not truthy(p.get("injury")) else 0.0

static func bossPower(p) -> float:
	return maxf(1, p.level + (statOf(p, "str") - 5) * 0.2 + (0.5 if likesJob(p, "boss") else 0.0)) if p != null else 0.0

static func managerUpkeep(s: Dictionary, d: Dictionary) -> float:
	var p = person(s, d.get("managerId"))
	return clamp_(0.7 - 0.02 * (statOf(p, "wis") - 5), 0.55, 0.8) if p != null else 1.0

# 宝箱補充係（店の役職。プレイヤーが任命する）：月の営業のあと、持ち帰られた宝を素材でつめなおす。
# rate＝つめなおす割合（すばやさ・Lv）、rare＝冒険者の落とした掘り出し物（魔剣か秘宝）を見つける見こみ（きようさ・Lv）
const KEEPER_RATE_MIN := 0.3
const KEEPER_RARE_MAX := 0.25
static func keeperEffect(s: Dictionary, d: Dictionary) -> Dictionary:
	var p = person(s, d.get("keeperId"))
	if p == null or truthy(p.get("injury")):
		return {"rate": 0.0, "rare": 0.0, "name": ""}
	var rate := clamp_(0.4 + 0.1 * (statOf(p, "agi") - 5) + 0.03 * p.level, KEEPER_RATE_MIN, 1.0)
	var rare := clamp_(0.06 + 0.03 * (statOf(p, "dex") - 5) + 0.01 * p.level, 0.02, KEEPER_RARE_MAX)
	return {"rate": js_round(rate * 100) / 100.0, "rare": js_round(rare * 100) / 100.0, "name": p.name}

# taken：この月に持ち帰られた宝。自作の宝とミミックはつめなおさない（自作は製作部で作る）。素材が足りない分はつめない
static func keeperRefill(s: Dictionary, d: Dictionary, taken: Dictionary, visitors: int) -> Dictionary:
	var fx := keeperEffect(s, d)
	var out := {"refilled": emptyChest(), "count": 0, "material": 0.0, "short": 0, "rare": "", "rareValue": 0.0}
	if fx.rate <= 0:
		return out
	for item in CHEST_IDS:
		if item == "mimic":
			continue
		var want := int(js_round(or0(taken.get(item)) * fx.rate))
		var cost: float = chestItems[item].cost
		var n := mini(want, int(floor(s.material / cost)))
		n = mini(n, 9999 - int(or0(d.chest.get(item))))
		if n > 0:
			s.material -= cost * n
			d.chest[item] = or0(d.chest.get(item)) + n
			out.refilled[item] = n
			out.count += n
			out.material += cost * n
		out.short += maxi(0, want - n)
	var key := hashText(str(d.id))
	if visitors > 0 and hash01(s.seed, s.turn, 5100 + key % 1000) < fx.rare:
		var item: String = "blade" if hash01(s.seed, s.turn, 5200 + key % 1000) < 0.7 else "relic"
		if or0(d.chest.get(item)) < 9999:
			d.chest[item] = or0(d.chest.get(item)) + 1
			out.rare = item
			out.rareValue = float(chestItems[item].cost)
	return out

static func monsterEffects(d: Dictionary, level, _definitions, powerOf: Callable) -> Dictionary:
	var power := 0.0
	var total := 0.0
	var bats := 0.0
	var zombies := 0.0
	var g: Dictionary = d.get("garrison", {}) if d.get("garrison") is Dictionary else {}
	var count := 0.0
	var undead := 0.0
	var ghost := 0.0
	for k in g:
		count += g[k]
	for key in g:
		var n: float = g[key]
		var id: String = key.split(":lv")[0]
		var bonus := 1.4 if id == "snake" and level >= 7 else 1.25 if id == "skeleton" and count >= 16 else 1.2 if id == "rat" and count >= 24 else 1.3 if id == "spider" and level <= 4 else 1.0
		var pw: float = powerOf.call(key) * n * bonus
		power += pw
		if id == "zombie" or id == "skeleton" or id == "ghost":
			undead += pw
		if id == "ghost":
			ghost += pw
		total += n
		if id == "bat": bats += n
		if id == "zombie": zombies += n
		if id == "ghost":
			bats += n / 2
			zombies += n / 2
	# undead・ghost：魔物の力のうち、ゾンビ・スケルトン・ゴースト／ゴーストの割合（僧侶・魔法使いが強い相手。DungeonSim の job_ward）
	return {"power": power, "lossFactor": 1 - 0.35 * zombies / maxf(1, total), "heatFactor": 1 - 0.35 * bats / maxf(1, total), "undead": undead / power if power > 0 else 0.0, "ghost": ghost / power if power > 0 else 0.0}

# ----- ダンジョンを広げる・動かす・こわす -----
static func expand(s: Dictionary, id, size, limit) -> Dictionary:
	var d = find_dungeon(s, id)
	var cost = expansionQuote(d, size, limit) if d != null else null
	if locked(s) or d == null or cost == null or s.material < cost:
		return {"ok": false, "message": "研究の上限と必要な素材を確認してください。"}
	s.material -= cost
	d.investedMaterials += cost
	var old_size = d.size
	d.size = size
	if dungeonKinds[d.kind].get("rocks", false):
		var all: Array = d.rocks.duplicate()
		all.append_array(makeRocks(d, old_size))
		all.sort_custom(func(a, b): return a < b)
		d.rocks = all
	var info := size_info(size)
	return {"ok": true, "message": "%sを%s（%s×%sマス）に広げました。中の形・社員・魔物・宝はそのままです。" % [d.name, info.name, js_str(info.cells), js_str(info.cells)]}

static func _finite(v) -> bool:
	return typeof(v) in [TYPE_INT, TYPE_FLOAT] and is_finite(v)

static func relocate(s: Dictionary, id, location: Dictionary) -> Dictionary:
	var d = find_dungeon(s, id)
	if d != null and d.kind == "ruin":
		return {"ok": false, "message": "廃墟は動かせません。"}
	if locked(s) or d == null or not truthy(location.get("reachable")) or truthy(location.get("blocked")) or not _finite(location.get("x")) or not _finite(location.get("y")) or location.x < 0 or location.x > 2400 or location.y < 0 or location.y > 1400 or not ["plains", "forest", "mountain", "swamp", "coast"].has(location.get("terrain")):
		return {"ok": false, "message": "街から道がつながる、他の施設から離れた陸地をえらぼう。"}
	var cost = relocationQuote(d, location.terrain)
	if s.material < cost:
		return {"ok": false, "message": "移転には素材%sが必要です。" % js_str(cost)}
	s.material -= cost
	d.x = location.x
	d.y = location.y
	d.terrain = location.terrain
	d.investedMaterials += cost
	d.threat = 0
	var g: Dictionary = d.get("garrison", {})
	var total := 0.0
	for k in g:
		total += g[k]
	var overflow := maxf(0, total - capacity(d))
	for key in g:
		var returned := minf(g[key], overflow)
		g[key] -= returned
		s.monsters[key] = or0(s.monsters.get(key)) + returned
		overflow -= returned
	return {"ok": true, "message": "%sを移転しました。社員・宝を引き継ぎ、入りきらない魔物は手持ちへ戻りました。" % d.name}

static func demolitionQuote(d: Dictionary) -> float:
	return floor(or0(d.get("investedMaterials")) / 2) + (chestCost(d.chest) if truthy(d.get("chest")) else 0.0)

static func demolish(s: Dictionary, id, type) -> Dictionary:
	var list: Array = s.mines if type == "mine" else s.dungeons
	var index := -1
	for i in list.size():
		if list[i].id == id:
			index = i
			break
	if locked(s) or index < 0:
		return {"ok": false, "message": "今は解体できません。"}
	var d: Dictionary = list[index]
	var refund := demolitionQuote(d)
	if type != "mine":
		var g: Dictionary = d.get("garrison", {})
		for key in g:
			s.monsters[key] = or0(s.monsters.get(key)) + g[key]
	list.remove_at(index)
	s.material += refund
	return {"ok": true, "message": "%sを解体。素材%sを回収し、社員と魔物は戻りました。" % [d.name, js_str(refund)]}

# ----- 称号・ライバル・今月のお題 -----
static func followers(s: Dictionary) -> float:
	var n := 0.0
	for p in s.people:
		if assignment(s, p.id) != null:
			n += 10
	for d in s.dungeons:
		var g = d.get("garrison")
		if g is Dictionary:
			for k in g:
				n += g[k]
	return n

static func rankFor(power, count) -> int:
	var r := 0
	for i in ranks.size():
		if power >= ranks[i].power and count >= ranks[i].followers:
			r = i
	return r

const THEME_ORDER := ["usual", "treasure", "fighter", "explorer", "usual"]
# テスターでえらんだお題（""＝ゲームと同じ。テスターの中だけ）
static var testerTheme := ""

static func monthTheme(s: Dictionary, turn = null) -> Dictionary:
	if testerTheme != "":
		var t := {"id": testerTheme}
		t.merge(MONTH_THEMES[testerTheme])
		return t
	if turn == null:
		turn = s.get("turn")
	var id: String = "usual" if turn <= 2 else THEME_ORDER[hashText("theme|%s|%s" % [js_str(s.get("seed")), js_str(turn)]) % THEME_ORDER.size()]
	var out := {"id": id}
	out.merge(MONTH_THEMES[id])
	return out

static func _dist(ax, ay, bx, by) -> float:
	var dx := float(ax) - float(bx)
	var dy := float(ay) - float(by)
	return JsMath.js_hypot(dx, dy)

static func rival(s: Dictionary) -> Dictionary:
	var turn = s.get("turn")
	var t := maxf(0, (or0(turn) if truthy(turn) else 1.0) - 1)
	var k := 3.4 + (hashText("rival|%s" % js_str(s.get("seed"))) % 1000) / 1000.0 * 0.5
	var power := js_round(k * JsMath.js_pow_pos(t, 1.45))
	var rank := 0
	for i in ranks.size():
		if power >= ranks[i].power:
			rank = i
	var m = s.get("map")
	# ゾルガのねぐらは最初の土地の街のそばだけ（外の土地が開いても動かない）
	var cities: Array = (m.get("cities", []) if m is Dictionary else []).filter(func(c): return not truthy(c.get("outer")))
	var key := func(c): return hashText("%s|%s" % [js_str(s.get("seed")), js_str(c.id)])
	cities.sort_custom(func(a, b): return key.call(a) < key.call(b))
	cities = cities.slice(0, mini(4, 1 + rank))
	return {"name": RIVAL.name, "power": power, "rank": rank, "rankName": ranks[rank].name, "mood": RIVAL.mood[rank], "lairs": cities.map(func(c): return {"id": c.id, "city": c.name, "x": c.x, "y": c.y})}

static func rivalLair(s: Dictionary, d: Dictionary):
	for l in rival(s).lairs:
		if _dist(l.x, l.y, d.x, d.y) < RIVAL.range:
			return l
	return null

static func rivalFactor(s: Dictionary, d: Dictionary) -> float:
	var r := rival(s)
	if rivalLair(s, d) == null:
		return 1
	var last = d.get("last")
	if not (last is Dictionary) or not truthy(last.get("visitors")) or not _finite(last.get("satisfaction")):
		return RIVAL.fresh
	return RIVAL.win if last.satisfaction >= r.mood else RIVAL.lose

static func updateRank(s: Dictionary) -> int:
	s.lord.rank = maxi(int(s.lord.rank), rankFor(s.lord.power, followers(s)))
	return s.lord.rank

static func rankPowerFactor(s: Dictionary) -> float:
	var l = s.get("lord")
	return 1 + 0.06 * (or0(l.get("rank")) if l is Dictionary else 0.0)

static func absorbSouls(s: Dictionary, id, count) -> Dictionary:
	var lot = _lot(s, id)
	if truthy(s.get("outcome")) or lot == null or not is_int(count) or count < 1 or count > lot.count:
		return {"ok": false, "message": "取り込む数をたしかめよう。"}
	lot.count -= count
	_sale_zero(s, id)
	s.lord.power += soulPower[id] * count
	var before = s.lord.rank
	updateRank(s)
	return {"ok": true, "power": soulPower[id] * count, "rankUp": s.lord.rank > before, "message": "%sの魂を%s個取り込み、魔力が%s上がった。" % [lot.quality, js_str(count), js_str(soulPower[id] * count)]}

# ----- 満足度・認知度・噂 -----
const curve := [[0, 30], [0.25, 70], [0.35, 100], [0.45, 100], [0.55, 70], [0.75, 25], [0.96, 0]]
static func escapeDrop(escaped, level) -> float:
	return maxf(0, floor(or0(escaped))) * (1 + floor(maxf(0, or0(level)) / 6))

static func satisfactionCurve(r: float) -> float:
	if r >= curve[curve.size() - 1][0]:
		return 0
	for i in range(1, curve.size()):
		var a: float = curve[i - 1][0]
		var va: float = curve[i - 1][1]
		var b: float = curve[i][0]
		var vb: float = curve[i][1]
		if r <= b:
			return va + (vb - va) * (r - a) / (b - a)
	return 0

# ----- ダンジョンの評価（直近50人の口コミの平均、ユーザー指示） -----
# 生きて帰った冒険者が1人1つ、帰り方で口コミの★をつける（満足5・ピンチ4.2・ものたりない2.6・ストレス1）。
# 宝を持ち帰った人は+0.5（5まで）。倒しすぎ（倒れた人が55%をこえた分）は、仲間が「こわい店」と★1をつける（宣伝部の広報でへる）。
# d.scores に直近 REVIEW_MAX 人ぶんの★を持ち、d.rating はその平均（小数第1位まで）。まだだれも来ていなければ REVIEW_START
const REVIEW_MAX := 50
const REVIEW_START := 3.0
const REVIEW_SCORE := {"satisfied": 5.0, "pinch": 4.2, "bored": 2.6, "stressed": 1.0}
const REVIEW_SCARY := 1.0
const REVIEW_TREASURE := 0.5
const REVIEW_KILL_LINE := 0.55

static func reviewAverage(list: Array) -> float:
	if list.is_empty():
		return REVIEW_START
	var sum := 0.0
	for v in list:
		sum += float(v)
	return js_round(sum / list.size() * 10) / 10.0

# その月の口コミ（ならびは店と月で決まるまぜかた。50人をこえる月も、帰り方の割合がかたよらない）
static func monthReviews(counts: Dictionary, treasure: int, guard: float, key: String, month: int) -> Array:
	var out: Array = []
	var bumped := 0
	# 宝を持ち帰った人：★が低い人から順に+0.5（満足の人は5のまま）
	var order := ["stressed", "bored", "pinch", "satisfied"]
	for k in order:
		for i in int(counts.get(k, 0)):
			var v: float = REVIEW_SCORE[k]
			if bumped < treasure:
				bumped += 1
				v = minf(5.0, v + REVIEW_TREASURE)
			out.append(v)
	var defeated := int(counts.get("defeated", 0))
	var visitors := defeated + out.size()
	if visitors > 0:
		var excess := float(defeated) - REVIEW_KILL_LINE * visitors
		if excess > 0:
			for i in int(js_round(excess * (1.0 - clamp_(guard, 0, GUARD_MAX)))):
				out.append(REVIEW_SCARY)
	var seed := hashText(key)
	var keyed: Array = []
	for i in out.size():
		keyed.append([hash01(seed, month, 3100 + i), i])
	keyed.sort_custom(func(a, b): return a[0] < b[0] or (a[0] == b[0] and a[1] < b[1]))
	return keyed.map(func(e): return out[e[1]])

static func addReviews(d: Dictionary, list: Array) -> void:
	var all: Array = d.scores + list
	d.scores = all.slice(maxi(0, all.size() - REVIEW_MAX))
	d.rating = reviewAverage(d.scores)

# 口コミを足したら評価がいくつになるか（予想）
static func reviewPreview(d: Dictionary, list: Array) -> float:
	var all: Array = d.scores + list
	return reviewAverage(all.slice(maxi(0, all.size() - REVIEW_MAX)))


static func _aw(d: Dictionary) -> float:
	var a = d.get("awareness")
	return float(a) if a != null else 70.0

static func awarenessFactor(d: Dictionary) -> float:
	return 0.55 + clamp_(_aw(d), 0, 100) / 100 * 0.65

static func updateAwareness(d: Dictionary, visitors, escaped, sat) -> void:
	var word: float = sat / 100.0 * minf(10, escaped) if truthy(escaped) else 0.0
	d.awareness = js_round(clamp_(_aw(d) + word - (2 if truthy(visitors) else 4), 0, 100))

static func spreadRumor(s: Dictionary, id, turn) -> Dictionary:
	var d = find_dungeon(s, id)
	if locked(s) or d == null:
		return {"ok": false, "message": "今は噂を流せません。"}
	if not s.talksSeen.has(DEPTS.pr.talk):
		return {"ok": false, "message": "宣伝部ができると、噂を流せます。"}
	if d.get("rumorMonth") == turn:
		return {"ok": false, "message": "今月はもう噂を流しました。"}
	if s.maka < rumor.cost:
		return {"ok": false, "message": "噂を流すには%s魔貨が必要です。" % js_str(rumor.cost)}
	if _aw(d) >= 100:
		return {"ok": false, "message": "もう十分に知られています。"}
	s.maka -= rumor.cost
	d.awareness = minf(100, _aw(d) + js_round(rumor.gain * deptEffect(s, "pr").rumor))
	d.rumorMonth = turn
	return {"ok": true, "message": "%sの噂を街に流した。認知度が%sになった。" % [d.name, js_str(d.awareness)]}

static func surveyTown(s: Dictionary, turn) -> Dictionary:
	if locked(s):
		return {"ok": false, "message": "今は調査できません。"}
	if not s.talksSeen.has(DEPTS.pr.talk):
		return {"ok": false, "message": "宣伝部ができると、街の人を調査できます。"}
	if s.surveyMonth == turn:
		return {"ok": false, "message": "今月はもう街の人を調査しました。"}
	if s.maka < survey.cost:
		return {"ok": false, "message": "調査には%s魔貨が必要です。" % js_str(survey.cost)}
	s.maka -= survey.cost
	s.surveyMonth = turn
	for d in s.dungeons:
		if truthy(d.get("opened")):
			d.awareness = minf(100, d.awareness + survey.gain)
	return {"ok": true, "message": "街の人に話を聞いた。ダンジョンの名前も少し広まった。"}

static func roleSynergy(s: Dictionary) -> Array:
	var open: Array = s.dungeons.filter(func(d): return truthy(d.get("opened")) and or0(d.get("integrity")) > 0)
	var easy := false
	for d in open:
		var last = d.get("last")
		if storeRole(d).id == "easy" and last is Dictionary and or0(last.get("visitors")) > 0 and (float(last.satisfaction) if last.get("satisfaction") != null else 0.0) >= 70:
			easy = true
	if not easy:
		return []
	return open.filter(func(d): return storeRole(d).id == "hunt").map(func(d): return d.id)

# ----- チャレンジと成績 -----
static func scenario(s: Dictionary) -> Dictionary:
	return scenarios.get(s.get("scenarioId"), scenarios.starter)

static func _stores(s: Dictionary) -> int:
	return s.dungeons.filter(func(d): return or0(d.get("integrity")) > 0 and or0(d.get("operatingMonths")) > 0).size()

static func goals(s: Dictionary) -> Dictionary:
	var config := scenario(s)
	var stores := _stores(s)
	var profit: float = s.cumulativeProfit - or0(s.get("scenarioProfitStart"))
	var l = s.get("lord")
	var rank: bool = (or0(l.get("rank")) if l is Dictionary else 0.0) >= config.rank
	return {"config": config, "stores": stores, "profit": profit, "rank": rank, "won": stores >= config.stores and profit >= config.profit and rank and s.debt == 0}

static func continueScenario(s: Dictionary) -> Dictionary:
	var nxt = "growth" if s.scenarioId == "starter" else "master" if s.scenarioId == "growth" else null
	var outcome = s.get("outcome")
	if nxt == null or not (outcome is String and outcome.contains("目標達成")) or truthy(s.get("settlement")):
		return {"ok": false, "message": "目標を達成すると次のチャレンジへ進めます。"}
	s.scenarioId = nxt
	s.scenarioProfitStart = s.cumulativeProfit
	s.outcome = ""
	s.scoreOpen = false
	return {"ok": true, "message": "%sへ！ 今の会社を引き継ぎます。" % scenarios[nxt].name}

static func gradeBreakdown(s: Dictionary) -> Array:
	var stats: Dictionary = s.stats
	var config := scenario(s)
	var profit := maxf(0, s.cumulativeProfit - or0(s.get("scenarioProfitStart")))
	var full := maxf(300, config.profit * 1.5)
	var stores := _stores(s)
	var l = s.get("lord")
	var rank := int(or0(l.get("rank")) if l is Dictionary else 0.0)
	var kill_share: float = 1 - stats.escaped / stats.visitors if truthy(stats.visitors) else 0.0
	var balance: float = js_round(20 * satisfactionCurve(kill_share) / 100) if truthy(stats.visitors) else 0.0
	return [{"label": "もうけ", "points": clamp_(js_round(30 * profit / full), 0, 30), "max": 30, "detail": "今回のもうけ %s（%sで満点）" % [js_str(profit), js_str(full)]},
		{"label": "営業した店舗", "points": clamp_(js_round(20.0 * stores / config.stores), 0, 20), "max": 20, "detail": "営業した店舗 %d / 目標%s" % [stores, js_str(config.stores)]},
		{"label": "称号", "points": clamp_(js_round(20.0 * rank / maxf(1, config.rank)), 0, 20), "max": 20, "detail": "いまの称号「%s」／目標「%s」" % [ranks[rank].name, ranks[int(config.rank)].name]},
		{"label": "活かさず殺さず", "points": balance, "max": 20, "detail": "%s人中%s人を倒し、%s人が生きて帰った（倒す割合25〜55%%で満点）" % [js_str(stats.visitors), js_str(stats.visitors - stats.escaped), js_str(stats.escaped)]},
		{"label": "ボスの安全", "points": maxf(0, 10 - 2 * stats.injuries) if stats.visitors > 0 else 0.0, "max": 10, "detail": "ボスのけが %s回（1回ごとに−2点）" % js_str(stats.injuries)}]

static func gradeRank(breakdown: Array) -> Dictionary:
	var score := 0.0
	var balance := 0.0
	for r in breakdown:
		score += r.points
		if r.label == "活かさず殺さず":
			balance = r.points
	var rank := "S" if score >= GRADE_S.score and balance >= GRADE_S.balance else "A" if score >= 65 else "B" if score >= 45 else "C"
	var to_s := ""
	if rank != "S":
		to_s = ("Sランクまであと%s点" % js_str(GRADE_S.score - score)) if score < GRADE_S.score else ("Sランクには「活かさず殺さず」%s点以上がいる" % js_str(GRADE_S.balance))
	return {"score": score, "rank": rank, "toS": to_s}

# ===================================================================
# ===== ここから：帳簿（決算） =====
# ===================================================================
static var _re_cache := {}
static func re_test(pattern: String, text) -> bool:
	if not (text is String):
		text = js_str(text)
	var r: RegEx = _re_cache.get(pattern)
	if r == null:
		r = RegEx.new()
		r.compile(pattern)
		_re_cache[pattern] = r
	return r.search(text) != null

static func _garrison_value(m, price: Callable) -> float:
	var n := 0.0
	if m is Dictionary:
		for k in m:
			n += price.call(k) * m[k]
	return n

# 持ち物のねうち。price(key)：魔物1匹の仕入れのねだん（monsterCost）
static func balanceSheet(s: Dictionary, price: Callable) -> Dictionary:
	var souls := 0.0
	for l in (s.get("soulLots") if s.get("soulLots") is Array else []):
		souls += soulType(l.id).base * l.count
	var monsters := _garrison_value(s.get("monsters"), price)
	var chest := 0.0
	for d in s.dungeons:
		monsters += _garrison_value(d.get("garrison"), price)
		chest += chestCost(d.get("chest"))
	var buildings := 0.0
	var b = s.get("books")
	if b is Dictionary and b.get("buildings") is Dictionary:
		for k in b.buildings:
			buildings += b.buildings[k]
	var a := {"cash": s.maka, "souls": souls, "material": s.material, "monsters": monsters, "chest": chest, "buildings": buildings, "subs": subsidiaryValue(s)}
	var assets := 0.0
	for k in a:
		assets += a[k]
	var equity: float = assets - s.debt
	a.merge({"assets": assets, "debt": s.debt, "liabilities": s.debt, "equity": equity, "capital": b.capital if truthy(b) else equity, "retained": equity - b.capital if truthy(b) else 0.0})
	return a

const BS_KEYS := ["cash", "souls", "material", "monsters", "chest", "buildings", "subs", "assets", "debt", "equity", "capital", "retained"]
static func bsSnapshot(bs: Dictionary) -> Dictionary:
	var o := {}
	for k in BS_KEYS:
		o[k] = bs.get(k)
	return o

static func newBooks(s: Dictionary, price: Callable) -> Dictionary:
	var turn = s.get("turn")
	var b := {"capital": 0, "from": turn if truthy(turn) else 1, "year": 1, "pl": {}, "cf": {}, "buys": {}, "absorb": 0, "invest": 0, "buildings": {}, "open": null, "cashOpen": 0, "reports": []}
	s.books = b
	b.capital = balanceSheet(s, price).equity
	b.open = bsSnapshot(balanceSheet(s, price))
	b.cashOpen = s.maka
	return b

static func bookSnap(s: Dictionary, price: Callable) -> Dictionary:
	var bs := balanceSheet(s, price)
	return {"equity": bs.equity, "cash": s.maka, "debt": s.debt}

static func _add(o: Dictionary, k: String, v: float) -> void:
	if absf(v) > 1e-9:
		o[k] = or0(o.get(k)) + v

static func postBooks(s: Dictionary, account, before: Dictionary, after: Dictionary) -> void:
	var b = s.get("books")
	var acc = bookAccounts.get(account)
	if not truthy(b) or acc == null:
		return
	var d_eq: float = after.equity - before.equity
	var d_cash: float = after.cash - before.cash
	var d_debt: float = after.debt - before.debt
	if account == "absorb":
		b.absorb += -d_eq
	else:
		_add(b.pl, account if acc.pl != null else "monsterDeal" if account == "monsterBuy" else "other", d_eq)
	_add(b.cf, account, d_cash - d_debt)
	_add(b.cf, "borrow", d_debt)

static func bookMonsterBuy(s: Dictionary, key, cash) -> void:
	var b = s.get("books")
	var id: String = js_str(key).split(":lv")[0]
	if not truthy(b) or not (typeof(cash) in [TYPE_INT, TYPE_FLOAT] and cash > 0) or not re_test("^[a-z]{1,20}$", id):
		return
	b.buys[id] = or0(b.buys.get(id)) + cash

static func depreciate(s: Dictionary) -> float:
	var b: Dictionary = s.books
	var total := 0.0
	for id in b.buildings.keys():
		var v: float = b.buildings[id]
		var d := minf(v, maxf(0, js_round(v * DEPRECIATION * 100) / 100))
		b.buildings[id] = v - d
		total += d
	if total:
		b.pl.depreciation = or0(b.pl.get("depreciation")) - total
	return total

static func bookStatements(open: Dictionary, close: Dictionary, pl: Dictionary, cf: Dictionary, absorb, cashOpen, cashClose) -> Dictionary:
	var lines := {}
	for k in pl:
		if k != "other":
			lines[k] = js_round(pl[k])
	var net: float = js_round(close.equity) - js_round(open.equity) + js_round(absorb)
	var sum_lines := 0.0
	for k in lines:
		sum_lines += lines[k]
	lines.other = net - sum_lines
	if not lines.other:
		lines.erase("other")
	var sum := func(sec):
		var n := 0.0
		for k in lines:
			if bookAccounts[k].pl == sec:
				n += lines[k]
		return n
	var sales: float = sum.call("sales")
	var cost: float = sum.call("cost")
	var gross := sales + cost
	var sga: float = sum.call("sga")
	var operating := gross + sga
	var other: float = sum.call("other")
	var cfl := {}
	for k in cf:
		if k != "borrow":
			cfl[k] = js_round(cf[k])
	var borrow := js_round(or0(cf.get("borrow")))
	var cash_change: float = cashClose - cashOpen
	var cf_sum := func(sec):
		var n := 0.0
		for k in cfl:
			if bookAccounts[k].cf == sec:
				n += cfl[k]
		return n
	var op: float = cf_sum.call("op")
	var inv: float = cf_sum.call("inv")
	var diff := cash_change - (op + inv + borrow)
	if diff:
		cfl.settle = or0(cfl.get("settle")) + diff
		op += diff
	for k in cfl.keys():
		if not cfl[k]:
			cfl.erase(k)
	return {"pl": {"lines": lines, "sales": sales, "cost": cost, "gross": gross, "sga": sga, "operating": operating, "other": other, "net": net}, "cf": {"lines": cfl, "op": op, "inv": inv, "fin": borrow, "change": cash_change, "open": cashOpen, "close": cashClose}, "absorb": js_round(absorb)}

static func closeBooks(s: Dictionary, month, price: Callable) -> Dictionary:
	var b: Dictionary = s.books
	var close := bsSnapshot(balanceSheet(s, price))
	var st := bookStatements(b.open, close, b.pl, b.cf, b.absorb, b.cashOpen, s.maka)
	var report := {"year": b.year, "from": b.from, "to": month, "open": b.open, "close": close, "invest": js_round(b.invest), "buys": b.buys.duplicate()}
	report.merge(st)
	b.reports.append(report)
	if b.reports.size() > 4:
		b.reports.pop_front()
	b.year += 1
	b.from = month + 1
	b.pl = {}
	b.cf = {}
	b.buys = {}
	b.absorb = 0
	b.invest = 0
	b.open = close
	b.cashOpen = s.maka
	return report

static func closingMonth(s: Dictionary, month) -> bool:
	return int(month) % BOOK_YEAR == 0 or month == scenario(s).months

static func _num(v) -> bool:
	return _finite(v) and absf(v) <= 1e9

static func _map(o, keys: Callable) -> bool:
	if not (o is Dictionary):
		return false
	for k in o:
		if (keys.is_valid() and not keys.call(k)) or not _num(o[k]):
			return false
	return true

static func _snap(o) -> bool:
	if not (o is Dictionary):
		return false
	for k in BS_KEYS:
		if not _num(o.get(k)):
			return false
	return true

static func validBooks(b) -> bool:
	if not (b is Dictionary) or not _num(b.get("capital")) or not is_int(b.get("from")) or b.from < 1 or not is_int(b.get("year")) or b.year < 1 or not _num(b.get("absorb")) or not _num(b.get("invest")) or not _num(b.get("cashOpen")):
		return false
	var low := func(k): return re_test("^[a-z]{1,20}$", k)
	if not _map(b.get("pl"), func(k): return bookAccounts.has(k)) or not _map(b.get("cf"), func(k): return k == "borrow" or bookAccounts.has(k)) or not _map(b.get("buys"), low):
		return false
	for k in b.buys:
		if not (b.buys[k] > 0):
			return false
	if not _map(b.get("buildings"), func(k): return re_test("^[\\w-]{1,40}$", k)):
		return false
	for k in b.buildings:
		if not (b.buildings[k] >= 0):
			return false
	if not _snap(b.get("open")):
		return false
	if not (b.get("reports") is Array) or b.reports.size() > 4:
		return false
	for r in b.reports:
		if not (r is Dictionary) or not _map(r.get("buys"), low) or not is_int(r.get("year")) or not is_int(r.get("from")) or not is_int(r.get("to")) or r.from > r.to or not _snap(r.get("open")) or not _snap(r.get("close")) or not _num(r.get("absorb")) or not _num(r.get("invest")):
			return false
		if not (r.get("pl") is Dictionary) or not _map(r.pl.get("lines"), func(k): return bookAccounts.has(k)):
			return false
		for k in ["sales", "cost", "gross", "sga", "operating", "other", "net"]:
			if not _num(r.pl.get(k)):
				return false
		if not (r.get("cf") is Dictionary) or not _map(r.cf.get("lines"), func(k): return bookAccounts.has(k)):
			return false
		for k in ["op", "inv", "fin", "change", "open", "close"]:
			if not _num(r.cf.get(k)):
				return false
	return true

# ===================================================================
# ===== 検証（セーブを読むとき。全項目が必須） =====
# ===================================================================
static func validUnlocks(u) -> bool:
	if not (u is Dictionary) or u.get("start") != 1:
		return false
	for k in u:
		if not PART_STEPS.any(func(p): return p.id == k) or not is_int(u[k]) or u[k] < 1 or u[k] > 10000:
			return false
	return true

static func _n(v) -> bool:
	return is_int(v) and v >= 0 and v <= 1e9

static func _id(v) -> bool:
	return v == null or v is String

static func validPersonExtras(p: Dictionary, turn) -> bool:
	var st = p.get("stats")
	if not (st is Dictionary) or st.size() != STAT_IDS.size():
		return false
	for k in STAT_IDS:
		if not is_int(st.get(k)) or st[k] < 1 or st[k] > 10:
			return false
	var lic = p.get("licenses")
	if not (lic is Array) or lic.size() > 1:
		return false
	for id in lic:
		if not LICENSE_IDS.has(id):
			return false
	return is_int(p.get("examTurn")) and p.examTurn >= 0 and p.examTurn <= (turn if is_int(turn) else 1e9) and LIKE_IDS.has(p.get("likes"))

static func _unique(a: Array) -> bool:
	var seen := {}
	for v in a:
		var k = js_str(v) if typeof(v) in [TYPE_INT, TYPE_FLOAT] else v
		if seen.has(k):
			return false
		seen[k] = true
	return true

static func _valid_dungeon(d) -> bool:
	if not (d is Dictionary) or not dungeonSizes.has(js_str(d.get("size"))) or not dungeonKinds.has(d.get("kind")) or not validRocks(d):
		return false
	if d.kind == "ruin":
		if not (d.get("ruinId") is String) or not re_test("^ruin-\\d+$", d.ruinId):
			return false
	elif d.get("ruinId") != null or not d.has("ruinId"):
		return false
	if not validRooms(d.get("rooms")) or not insideArea(d) or not validChest(d.get("chest")) or not (d.get("entranceWide") is bool) or not (d.get("opened") is bool):
		return false
	if not _finite(d.get("awareness")) or d.awareness < 0 or d.awareness > 100:
		return false
	if d.has("rumorMonth") and not _n(d.rumorMonth):
		return false
	for r in ROLES:
		if not d.has(r + "Id") or not _id(d[r + "Id"]):
			return false
	return _n(d.get("investedMaterials"))

static func valid(s: Dictionary) -> bool:
	if not scenarios.has(s.get("scenarioId")) or not _finite(s.get("scenarioProfitStart")) or not validSouls(s.get("soulLots")) or not _n(s.get("nextId")):
		return false
	var l = s.get("lord")
	if not (l is Dictionary and _n(l.get("power")) and is_int(l.get("rank")) and l.rank >= 0 and l.rank < ranks.size() and is_int(l.get("celebrated")) and l.celebrated >= 0 and l.celebrated <= l.rank):
		return false
	var t = s.get("talksSeen")
	if not (s.get("introSeen") is bool) or not (t is Array) or t.size() > 60 or not _unique(t):
		return false
	for x in t:
		if not (x is String) or not re_test("^[A-Za-z]{1,24}$", x):
			return false
	if not (s.get("remodeled") is bool) or not is_int(s.get("surveyMonth")) or s.surveyMonth < 0 or s.surveyMonth > s.turn or not validUnlocks(s.get("unlocks")) or not validForge(s.get("forge")):
		return false
	if not (s.get("dungeons") is Array) or not validNamed(s) or not validCopycats(s):
		return false
	var c = s.get("crafted")
	if not (c is Array) or c.size() > 8 or not _unique(c) or not c.all(func(id): return craftItem(id) != null) or not (s.get("saleDraft") is Dictionary):
		return false
	var h = s.get("hired")
	if not (h is Dictionary) or h.size() != 2 or not is_int(h.get("turn")) or h.turn < 0 or h.turn > s.turn or not (h.get("taken") is Array) or h.taken.size() > CANDIDATE_COUNT or not _unique(h.taken) or not h.taken.all(func(i): return is_int(i) and i >= 0 and i < CANDIDATE_COUNT):
		return false
	if not (s.get("dungeons") is Array) or not (s.get("mines") is Array):
		return false
	if not s.dungeons.all(func(d): return _valid_dungeon(d)):
		return false
	if not s.mines.all(func(m): return _n(m.get("investedMaterials"))):
		return false
	var people = s.get("people")
	if not (people is Array) or people.size() > 500:
		return false
	for p in people:
		if not (p.get("id") is String) or not re_test("^person-\\d+$", p.id) or not (p.get("name") is String) or p.name.length() > 50 or re_test("[<>\"&]", p.name) or not (p.get("race") is String) or re_test("[<>\"&]", p.race):
			return false
		if not (_n(p.get("level")) and p.level >= 1 and _n(p.get("xp")) and _n(p.get("injury")) and _n(p.get("absence")) and _n(p.get("wage")) and validPersonExtras(p, s.turn)):
			return false
	var ids := {}
	for p in people:
		ids[p.id] = true
	if ids.size() != people.size():
		return false
	var used := {}
	for d in s.dungeons:
		for r in ROLES:
			var v = d[r + "Id"]
			if v != null:
				if not ids.has(v) or used.has(v):
					return false
				used[v] = true
	var depts = s.get("depts")
	if not (depts is Dictionary) or depts.size() != DEPT_IDS.size():
		return false
	for k in DEPT_IDS:
		if not depts.has(k):
			return false
		var v = depts[k]
		if v != null:
			if not ids.has(v) or used.has(v):
				return false
			used[v] = true
	var g = s.get("general")
	if not (g is Array) or g.size() > GENERAL_SEATS or (g.size() and not generalOpen(s)):
		return false
	for v in g:
		if not (v is String) or not ids.has(v) or used.has(v):
			return false
		used[v] = true
	return true


# ===================================================================
# ===== M&A：まねっこダンジョン（他社）を買って子会社にする =====
# ===================================================================
# COPY_FROM か月目から COPY_EVERY か月ごとに、評判のいい店のそばに まねっこダンジョンが1つできる（最大 COPY_MAX）。
# 買っていない まねっこは、まねした店の冒険者を取る（COPY_STEAL）。買うと子会社になり、毎月もうけ（配当）を送ってくる。
# 買う値段 ＝ 純資産（建物などのねうち）＋ のれん（かせぐ力のねだん ＝ 月のもうけ × GOODWILL_MONTHS）。
# のれんは GOODWILL_AMORT か月で少しずつ費用にする（のれん償却）。
const COPY_FROM := 9
const COPY_EVERY := 5
const COPY_MAX := 3
const COPY_STEAL := 0.88
const COPY_STEAL_MIN := 0.7
const GOODWILL_MONTHS := 8
const GOODWILL_AMORT := 20

static func copyPrice(c: Dictionary) -> int:
	return int(c.assets + c.goodwill)

static func copycat(s: Dictionary, id):
	for c in s.get("copycats", []):
		if c.id == id:
			return c
	return null

# 子会社のねうち（貸借対照表の「子会社株式」）＝ 純資産 ＋ のこっている のれん
static func subsidiaryValue(s: Dictionary) -> float:
	var v := 0.0
	for c in (s.get("copycats") if s.get("copycats") is Array else []):
		if c.owned:
			v += c.assets + c.goodwillLeft
	return v

# 買っていない まねっこに冒険者を取られる倍率（月次と予想の両方）
static func copyFactor(s: Dictionary, d: Dictionary) -> float:
	var f := 1.0
	for c in (s.get("copycats") if s.get("copycats") is Array else []):
		if not c.owned and c.from == d.id:
			f *= COPY_STEAL
	return maxf(COPY_STEAL_MIN, f)

static func buyCopycat(s: Dictionary, id) -> Dictionary:
	var c = copycat(s, id)
	if locked(s) or c == null:
		return {"ok": false, "message": "今は買えません。"}
	if c.owned:
		return {"ok": false, "message": "%sは、もう子会社です。" % c.name}
	var price := copyPrice(c)
	if s.maka < price:
		return {"ok": false, "message": "%sを買うには%d魔貨いります（あと%s魔貨）。" % [c.name, price, js_str(price - s.maka)]}
	s.maka -= price
	c.owned = true
	c.bought = s.turn
	c.goodwillLeft = float(c.goodwill)
	c.lastIncome = 0
	return {"ok": true, "message": "%sを%d魔貨で買い、子会社にした（のれん%d魔貨）。来月から、もうけを送ってきます。" % [c.name, price, c.goodwill]}

# 子会社の今月のもうけ（種と月で 0.7〜1.3 倍にゆれる）
static func copyIncome(s: Dictionary, c: Dictionary, month: int) -> int:
	var k := hashText(str(c.id)) % 1000
	return maxi(0, int(js_round(c.profit * (0.7 + 0.6 * hash01(s.seed, month, 6000 + k)))))

# 月末：子会社のもうけを受けとり、のれんを償却する。{income, amort, lines}（お金は呼ぶ側で受けとる）
static func subsidiaryMonth(s: Dictionary, month: int) -> Dictionary:
	var out := {"income": 0, "amort": 0.0, "lines": []}
	for c in s.copycats:
		if not c.owned or c.bought >= month:
			continue
		var inc := copyIncome(s, c, month)
		var am := minf(c.goodwillLeft, js_round(c.goodwill * 100.0 / GOODWILL_AMORT) / 100.0)
		c.goodwillLeft = js_round((c.goodwillLeft - am) * 100) / 100.0
		c.lastIncome = inc
		out.income += inc
		out.amort += am
		out.lines.append("子会社の%sから、もうけ%d魔貨が届いた" % [c.name, inc])
	return out

static func validCopycats(s: Dictionary) -> bool:
	var list = s.get("copycats")
	if not (list is Array) or list.size() > COPY_MAX:
		return false
	var ids := {}
	for c in list:
		if not (c is Dictionary) or c.size() != 16:
			return false
		if not (c.get("id") is String) or not re_test("^copy-\\d+$", c.id) or ids.has(c.id) or not (c.get("name") is String) or c.name.length() > 30 or re_test("[<>\"&]", c.name):
			return false
		ids[c.id] = true
		if not _finite(c.get("x")) or not _finite(c.get("y")) or not dungeonKinds.has(c.get("kind")) or not (c.get("from") is String) or not (c.get("owned") is bool):
			return false
		for k in ["month", "bought", "profit", "upkeep", "assets", "goodwill", "lastIncome"]:
			if not is_int(c.get(k)) or c[k] < 0 or c[k] > 100000:
				return false
		if not is_int(c.get("size")) or c.size < 1 or c.size > MAX_SIZE or c.month > s.turn or c.bought > s.turn:
			return false
		if not _finite(c.get("goodwillLeft")) or c.goodwillLeft < 0 or c.goodwillLeft > c.goodwill:
			return false
		if not c.owned and (c.bought != 0 or c.goodwillLeft != 0):
			return false
		if c.owned and c.bought < c.month:
			return false
	return true
