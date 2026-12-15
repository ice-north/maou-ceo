extends RefCounted
# company-core.js の書き写し（DOMなし・経営の判断）。関数名・状態のキー・文言は JS とそろえる
# （JS と1つずつくらべるテスト tests/core_compare.gd があるので、名前を変えない）。
# 状態は JS と同じ形の Dictionary（セーブの JSON をそのまま読める形）。
# いまは「ダンジョンの中」の部分だけ。のこりは MIGRATION.md の順に足していく。

const D = preload("res://scripts/core/core_data.gd")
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
const BEGINNER_MONTHS = D.BEGINNER_MONTHS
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

static func roomDanger(d: Dictionary) -> Dictionary:
	var st := roomStats(d)
	var f: Dictionary = roomComfort(d).factors
	var parts := [
		{"id": "narrow", "label": "せまい道", "max": 25, "points": int(js_round(minf(1, float(st.narrow) / (st.cells - 1) / NARROW_FULL) * 25)) if st.cells > 1 else 0},
		{"id": "blind", "label": "死角（まがり角）", "max": 20, "points": mini(20, f.corners * 2)},
		{"id": "dark", "label": "暗さ", "max": 20, "points": int(js_round(float(st.dark) / st.cells * 20)) if st.cells else 0},
		{"id": "traps", "label": "ワナ・落とし穴", "max": 20, "points": mini(20, (st.traps + st.pits) * 4)},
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
	if s.material < cost:
		return {"ok": false, "message": "%sには素材%dが必要です。" % [TEMPLATE_NAMES[which], cost]}
	markRemodel(s)
	s.material -= cost
	var g := simpleRooms() if which == "simple" else defaultRooms()
	d.rooms = g.map(func(v): return "path" if v != "" and not partUnlocked(s, v) else v)
	return {"ok": true, "message": "%sを%sの形にした。ここから自分なりに作りかえよう。" % [d.name, TEMPLATE_NAMES[which]]}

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
	if part != "" and roomParts[part].get("only", false):
		for i in g.size():
			if g[i] == part:
				g[i] = "path"
	g[index] = part
	s.material -= cost
	d.rooms = g
	markRemodel(s)
	return {"ok": true, "changed": true, "message": ("%sに%sを置いた。" % [d.name, roomParts[part].name]) if part != "" else ("%sのマスを岩にもどした。" % d.name)}

# 「元にもどす」：ひとつ前の形にもどし、そのとき使った素材を返す
static func undoRooms(s: Dictionary, id, rooms, refund) -> Dictionary:
	var d = find_dungeon(s, id)
	if locked(s) or d == null:
		return {"ok": false, "message": "今はダンジョンの中を変えられません。"}
	if not validRooms(rooms) or not is_int(refund) or refund < 0 or refund > 9999:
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
	return {"ok": true, "message": ("%sをひとつ前の形にもどした（素材%dがもどった）。" % [d.name, refund]) if refund else ("%sをひとつ前の形にもどした。" % d.name)}
