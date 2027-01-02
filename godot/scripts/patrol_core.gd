extends RefCounted
# 巡回観察の再生計画（patrol-core.js の書き写し、画面なし）。DungeonSim が実際に歩かせた冒険者の足取り（DungeonSim.sample）を、
# そのまま時間の流れに直す。関数名・入力と答えの形・キーは JS と同じ。tests/month_compare.gd が JS の答えとくらべる。

const Core = preload("res://scripts/core/company_core.gd")

# 1マス歩く・戦う・見る時間（×1の速さで秒）。ゆっくり目で、どこを通ってだれと戦うかを目で追えるように
const MOVE := 0.22
const FLEE_SPEED := 0.6  # ピンチで逃げる人の歩く時間（ふつうの何倍か）
const FIGHT := 1.8
const LOOK := 0.08
const LURK_SHOW := 0.8    # 伏兵がすがたを見せている時間（戦いの前とあと）
const CLASH := 1.0       # すれちがいの打ち合いの長さ
const CLASH_NEAR := 2    # 持ち場から何歩までの通り道で打ち合うか
const CLASH_STEP := 0.2  # 打ち合いに出てくる魔物が、1マスにかけられる時間（これで間に合う魔物だけ）
# 入口から入ってくる間（ユーザー指示 2026-12-24「ある程度 間を空けつつ」）：1人または1組ごとに GAP 秒。人数が多いときは、最後の組が GAP_ALL 秒までに入るように つめる
const GAP := 4.5
const GAP_ALL := 32.0
const MAX_MONSTERS := 10
const POST_OUT := 2     # 1つの持ち場から同時に出ている魔物の数（ユーザー指示：いっぺんに全部は出さない）
const POP_WAIT := 1.0   # やられてから、次の魔物が巣から出てくるまでの時間
# 魔物が1マス歩く時間・立ち止まる割合。うろつく広さは DungeonSim と同じ（巣6歩・見張り3歩）
const M_STEP := 0.6
const M_REST := 0.35
const ROAM_RANGE := 6
const GUARD_RANGE := 3
const BOSS_BEAT := 0.6
# できごとから分かる気持ち（あとは DungeonSim の mood:〜）
const EVENT_MOODS := {"loot": "treasure", "heal": "rest", "rest": "rest", "plaza": "rest", "buy": "rest", "gouged": "rest", "cure": "rest", "deadEnd": "deadend"}
const THINKS := ["shut", "lost", "godown", "nohurt", "notired", "nodull", "wayloot", "wayfight", "waysafe", "waylight", "waydim", "wayrest", "waynarrow", "wayrumor", "waygood", "wary", "tempt", "dare", "oops", "doom", "seekrest", "duped", "cover", "healed", "alone", "rejoin", "mourn", "leadhome"]
const PARTY_LAG := 0.22  # パーティは、前の人から これだけおくれて1列で歩く
const GREED_LONG := 12  # 金貨のしるしが出ている歩数（気分がさめるまで）
const THINK := 0.5  # 考えて立ち止まる秒数
const EVENTS := ["boo", "bell", "fade", "win", "fall", "trap", "hometrap", "lurk", "loot", "empty", "heal", "rest", "decor", "sign", "secret", "locked", "key", "door", "pit", "spot", "call", "hunt", "hide", "chase", "dark", "pray", "pick", "knew", "sticky", "plaza", "buy", "gouged", "cure", "pricey", "scared", "song", "mirage", "warp"]

static func _round(x: float) -> int:
	return int(floor(x + 0.5))

static func _i(v) -> int:
	# JS の x|0（小数は 0 の方へ切る、null は 0）
	if typeof(v) in [TYPE_INT, TYPE_FLOAT]:
		return int(v)
	return 0

static func scaled(total, part, reps) -> int:
	if not Core.truthy(total) or not Core.truthy(reps):
		return 0
	var n := _round(float(reps) * part / total)
	if part > 0:
		n = maxi(1, n)
	if part < total and reps > 1:
		n = mini(reps - 1, n)
	return maxi(0, mini(reps, n))

# プレイヤーが作った方眼紙から、入口とつながるマスだけの図を作る（1マス＝1つの場所）
static func customLayout(grid: Array, cols: int, rows: int, width = 50, lit = null) -> Dictionary:
	var N: int = int(width) if Core.truthy(width) else 50
	var open := func(i: int) -> bool:
		return i >= 0 and i < grid.size() and i % N < cols and int(i / N) % N < rows and grid[i] != "" and grid[i] != "tunnel"
	var near := func(i: int) -> Array:
		return [i - 1 if i % N > 0 else -1, i + 1 if i % N < N - 1 else -1, i - N, i + N, Core.stairMate(grid, i)].filter(open)
	var start := maxi(0, grid.find("entrance"))
	var order: Array = [start]
	var seen := {start: true}
	var k := 0
	while k < order.size():
		for n in near.call(order[k]):
			if not seen.has(n):
				seen[n] = true
				order.append(n)
		k += 1
	var idOf := {}
	for id in order.size():
		idOf[order[id]] = id
	# wide：2×2に広がった床の一部（部屋）。そうでない床は細い通路に見せる
	var block := PackedByteArray()
	block.resize(grid.size())
	for y in grid.size() / N - 1:
		if y % N >= rows - 1:
			continue
		for x in cols - 1:
			var i := y * N + x
			if open.call(i) and open.call(i + 1) and open.call(i + N) and open.call(i + N + 1):
				block[i] = 1
				block[i + 1] = 1
				block[i + N] = 1
				block[i + N + 1] = 1
	var rooms: Array = []
	for id in order.size():
		var cell: int = order[id]
		var dark := false
		if Core.truthy(lit):
			dark = not Core.truthy(lit[cell])
		rooms.append({"id": id, "cell": cell, "x": cell % N, "y": int(cell / N), "kind": grid[cell], "wide": block[cell] == 1, "dark": dark})
	var edges: Array = []
	for cell in order:
		for n in near.call(cell):
			if idOf[n] > idOf[cell]:
				edges.append([idOf[cell], idOf[n]])
	var find := func(kind: String) -> int:
		for r in rooms:
			if r.kind == kind:
				return r.id
		return -1
	var treasures: Array = []
	for r in rooms:
		if r.kind == "treasure":
			treasures.append(r.id)
	return {"cols": cols, "rows": rows, "rooms": rooms, "edges": edges, "idOf": idOf, "entrance": 0, "treasure": find.call("treasure"), "treasures": treasures, "boss": find.call("boss")}

static func _bfs(adj: Array, from: int) -> PackedInt32Array:
	var d := PackedInt32Array()
	d.resize(adj.size())
	d.fill(-1)
	var q: Array = [from]
	d[from] = 0
	var k := 0
	while k < q.size():
		for n in adj[q[k]]:
			if d[n] < 0:
				d[n] = d[q[k]] + 1
				q.append(n)
		k += 1
	return d

# JS の安定な並べかえ（同じ値は元の順）
static func _stable_sort(list: Array, key: Callable) -> Array:
	var tagged: Array = []
	for i in list.size():
		tagged.append([key.call(list[i]), i, list[i]])
	tagged.sort_custom(func(a, b): return a[0] < b[0] or (a[0] == b[0] and a[1] < b[1]))
	return tagged.map(func(t): return t[2])

# input: {rooms, roomCols, roomRows, roomWidth, lit, walk, garrison, monsterTotal, monsterLoss, bossName, bossLevel, bossRace, kind, actual}
static func plan(input: Dictionary) -> Dictionary:
	var map := customLayout(input.rooms, int(input.roomCols), int(input.roomRows), input.get("roomWidth"), input.get("lit"))
	var idOf: Dictionary = map.idOf
	var room := func(cell) -> int: return idOf.get(int(cell), 0)
	var garrison: Array = []
	var g = input.get("garrison")
	if g is Dictionary:
		for key in g:
			if g[key] > 0:
				garrison.append([key, g[key]])
	var stocked := 0
	for e in garrison:
		stocked += int(e[1])
	var totalMonsters: int = maxi(stocked, _i(input.get("monsterTotal"))) if stocked else 0
	var repM := mini(MAX_MONSTERS, totalMonsters)
	var kinds: Array = []
	if repM:
		var left := repM
		for i in garrison.size():
			var n: int = left if i == garrison.size() - 1 else mini(left, maxi(1, _round(float(repM) * garrison[i][1] / stocked)))
			for k in n:
				kinds.append(garrison[i][0])
			left -= n
	# 魔物は魔物の巣と見張りに分かれ、そのまわりをうろつく（巣は ROAM_RANGE 歩・見張りは GUARD_RANGE 歩まで）。巣がなければ床や たいまつの所をうろつく
	var posts: Array = []
	var halls: Array = []
	for r in map.rooms:
		if Core.POST_PARTS.has(r.kind):
			posts.append(r.id)
		if r.kind == "path" or r.kind == "torch":
			halls.append(r.id)
	var homes: Array
	if posts.size():
		homes = posts
	elif halls.size():
		homes = [halls[int(halls.size() / 2)]]
	else:
		homes = [map.boss if map.boss >= 0 else 0]
	var monsters: Array = []
	for i in mini(kinds.size(), repM):
		var h: int = homes[i % homes.size()]
		monsters.append({"id": "m%d" % i, "key": kinds[i], "home": h, "room": h, "fallAt": null, "bornAt": 0.0, "lurk": map.rooms[h].kind == "ambush", "shows": [], "route": []})
	# 持ち場ごとの魔物の数（本当の数。抜け道の先にかくれた持ち場も数に入れる。CompanyCore.postMonsters と同じ分け方）
	var allPosts := monsterPosts(input.rooms, int(input.roomCols), int(input.roomRows), int(input.roomWidth) if Core.truthy(input.get("roomWidth")) else 50)
	var split := splitCount(allPosts, stocked)
	var postCounts: Array = []
	for r in posts:
		var at := allPosts.find(map.rooms[r].cell)
		postCounts.append(split[at] if at >= 0 else 0)
	var adj: Array = []
	for r in map.rooms:
		adj.append([])
	for e in map.edges:
		adj[e[0]].append(e[1])
		adj[e[1]].append(e[0])
	var homeDist := {}
	for h in homes:
		homeDist[h] = _bfs(adj, h)
	var range_of := func(h: int) -> int:
		if not posts.size():
			return 99
		if map.rooms[h].kind == "ambush":
			return 0
		return ROAM_RANGE if map.rooms[h].kind == "lair" else GUARD_RANGE
	var boss = null
	if Core.truthy(input.get("bossName")) and map.boss >= 0:
		boss = {"name": input.bossName, "level": input.bossLevel if Core.truthy(input.get("bossLevel")) else 1, "race": input.bossRace if Core.truthy(input.get("bossRace")) else "", "room": map.boss}
	var actual = input.get("actual")
	var fallBudget := 0
	if actual is Dictionary and Core.truthy(actual.get("visitors")):
		fallBudget = scaled(totalMonsters, mini(totalMonsters, _i(input.get("monsterLoss"))), repM)
	var adventurers: Array = []
	var walk = input.get("walk")
	if not Core.truthy(walk):
		walk = []
	var groups: Array = []  # 何番めに入る組か（パーティは1組）
	for i in walk.size():
		var mate: bool = i > 0 and int(walk[i].get("party", -1)) >= 0 and int(walk[i - 1].get("party", -1)) == int(walk[i].party)
		groups.append(0 if i == 0 else int(groups[i - 1]) + (0 if mate else 1))
	var gap: float = minf(GAP, GAP_ALL / maxi(1, int(groups[-1]))) if groups.size() else GAP
	for i in walk.size():
		var w: Dictionary = walk[i]
		# 同じマスでの「歩く」と「戦う」などは1つの滞在にまとめる
		var visits: Array = []
		var party: int = int(w.get("party", -1))
		var first: int = i
		while party >= 0 and first > 0 and int(walk[first - 1].get("party", -1)) == party:
			first -= 1
		var t: float = int(groups[i]) * gap  # パーティは いっしょに入ってくる
		var moods: Array = []  # 気持ちの吹き出し [{t, id}]
		for st in w.steps:
			var cell := int(st[0])
			var parts: PackedStringArray = String(st[1]).split(":")
			var ev: String = parts[0] if EVENTS.has(parts[0]) else "look"
			var venom: bool = parts.size() > 1 and parts[1] == "venom"
			var numb: bool = parts.size() > 1 and parts[1] == "numb"
			var who = parts[1] if parts.size() > 1 and not venom and not numb else null
			var hp: float = st[2] / 100.0
			var stress: float = st[3] / 100.0
			var last = visits[visits.size() - 1] if visits.size() else null
			# 連携が決まったしるし（chain:追いうち など）は、その場所の滞在に残す
			if parts[0] == "chain":
				if last != null and last.cell == cell and who != null:
					last["chains"] = last.get("chains", []) + [who]
				continue
			# 考えごと（あぶないから帰る・宝につられて進む・休む所へ寄る）：その場所で少し立ち止まる
			if THINKS.has(parts[0]):
				if last != null:
					last["think"] = parts[0]
					if last.cell == cell and parts[0] in ["cover", "healed"]:
						last.hpAfter = hp
					last.leave += THINK
					t = last.leave
				continue
			if parts[0] == "mood":
				if last != null and who != null:
					moods.append({"t": last.arrive, "id": who})
				continue
			if parts[0] == "deadEnd" and last != null:
				moods.append({"t": last.arrive, "id": "deadend"})
			if last != null and last.cell == cell and ev == "look":
				continue
			# 魔物の作戦（仲間を呼ぶ・弱った人をねらう・追いかける）は、つづく戦いのしるしとして残す
			if last != null and last.cell == cell and ["call", "hunt", "chase", "lurk", "bell"].has(last.event):
				if not last.has("notes"):
					last.notes = []
				last.notes.append(last.event)
			if last != null and last.cell == cell:
				last.event = ev
				last.venom = venom
				last.opponent = who
				last.hpAfter = hp
				last.stress = stress
				last.leave = last.arrive + FIGHT
				t = last.leave
				if EVENT_MOODS.has(ev):
					moods.append({"t": last.leave, "id": EVENT_MOODS[ev]})
				continue
			if visits.size():
				t += MOVE
			var stay := LOOK if ev == "look" else FIGHT
			var jump: bool = last != null and absi(int(last.cell) % 50 - cell % 50) + absi(int(last.cell) / 50 - cell / 50) > 1  # 落とし穴・転移の魔法陣：歩かずにとぶ
			visits.append({"cell": cell, "room": room.call(cell), "jump": jump, "arrive": t, "leave": t + stay, "event": ev, "opponent": who, "hpBefore": last.hpAfter if last != null else hp, "hpAfter": hp, "stress": stress, "venom": venom, "numb": numb})
			t += stay
		moods = _stable_sort(moods, func(m): return m.t)
		var deathVisit: int = visits.size() - 1 if w.outcome == "defeated" else -1
		# 欲が出ている間（金貨のしるし）：「まだ、いける」から、こわい目にあうか 帰りはじめるまで
		var greed := 0
		for v in visits:
			if v.get("think", "") in ["tempt", "dare"]:
				greed = GREED_LONG
			elif v.get("think", "") in ["wary", "oops", "doom", "leadhome"] or v.event in ["trap", "pit", "boo", "fall"]:
				greed = 0
			if greed > 0:
				v.greed = true
				greed -= 1
		if w.outcome != "defeated":
			# ピンチで逃げる人は、あわてて速く走る（改善指示3：汗をかき、ふらふら。絵は patrol_view）
			var wary: bool = visits.any(func(v): return v.get("think", "") in ["wary", "doom"])  # 落ち着いて引き返す人は走らない
			var flee: bool = w.outcome == "pinch" and not wary
			var mv: float = MOVE * (FLEE_SPEED if flee else 1.0)
			var lk: float = LOOK * (FLEE_SPEED if flee else 1.0)
			for cell in w.back:
				t += mv
				var lv: Dictionary = visits[visits.size() - 1]
				var bv := {"cell": int(cell), "room": room.call(cell), "arrive": t, "leave": t + lk, "event": "look", "hpBefore": lv.hpAfter, "hpAfter": lv.hpAfter, "stress": lv.stress}
				if flee:
					bv.flee = true
				visits.append(bv)
				t += lk
		adventurers.append({"id": "a%d" % i, "moods": moods, "type": w.type, "job": w.get("job", "normal"), "level": w.level, "regular": w.get("regular", false), "patron": w.get("patron", ""), "party": party, "slot": i - first, "fate": "defeated" if w.outcome == "defeated" else "escaped", "reason": w.outcome, "trait": w.get("trait", "usual"), "loot": w.loot, "visits": visits, "deathVisit": deathVisit, "end": t})
	# 戦いの相手を決める。すれちがいの打ち合いは、来られる魔物がいる分だけ残す（いないものをはずして組み直す）
	var bases := adventurers
	var spots: Array = []
	var serial := 0
	for a in bases:
		var list: Array = _clash_spots(a, homes, homeDist, map) if monsters.size() and a.slot == 0 else []
		for c in list:
			c.append(serial)
			serial += 1
		spots.append(list)
	var encounters: Array = []
	var clashes: Array = []
	while true:
		adventurers = []
		for i in bases.size():
			adventurers.append(_with_clashes(bases[i], spots[i]))
		_march(adventurers)
		_reset_out(monsters, posts.size() > 0)
		var got := _assign(adventurers, monsters, homes, homeDist, map, adj, fallBudget)
		encounters = got.encounters
		clashes = got.clashes
		if got.failed.is_empty():
			break
		for i in spots.size():
			spots[i] = spots[i].filter(func(c): return not got.failed.has(c[2]))
	# 魔物とボスの戦い（体力のバー用）：相手ごとに、いつ戦い、勝ったか・たおれたか
	var fights := {}
	for e in encounters:
		var v: Dictionary = e.v
		var id = "boss" if v.opponent == "boss" else v.opponent
		if not Core.truthy(id) or ["trap", "hometrap", "pit", "mimic"].has(id):
			continue
		var kill: bool = (v.has("kills") and v.kills.has(id)) or (id == "boss" and v.event == "win" and e.a.fate != "defeated" and v.hpAfter >= BOSS_BEAT)
		if not fights.has(id):
			fights[id] = []
		fights[id].append({"arrive": v.arrive, "leave": v.leave, "lost": v.event == "win", "kill": kill})
	for id in fights:
		fights[id] = _stable_sort(fights[id], func(f): return f.arrive)
	var duration := 4.0
	for a in adventurers:
		duration = maxf(duration, a.end)
	duration += 1.2
	# 魔物の歩く道すじ：持ち場のまわりをうろつき、戦いの時刻までに その場所へ歩いて行く
	var fightAt := {}
	for e in encounters:
		var v: Dictionary = e.v
		if Core.truthy(v.opponent) and v.opponent != "boss":
			if not fightAt.has(v.opponent):
				fightAt[v.opponent] = []
			fightAt[v.opponent].append(v)
	for e in clashes:
		if not fightAt.has(e.v.opponent):
			fightAt[e.v.opponent] = []
		fightAt[e.v.opponent].append(e.v)
	# 冒険者がそばにいる時間（部屋ごと）。手のあいた魔物は、ここをよけてうろつく
	var crowd := {}
	for a in adventurers:
		for v in a.visits:
			for n in [v.room] + adj[v.room]:
				if not crowd.has(n):
					crowd[n] = []
				crowd[n].append([v.arrive - MOVE, v.leave + MOVE])
	for m in monsters:
		var list: Array = _stable_sort(fightAt.get(m.id, []), func(v): return v.arrive)
		if m.lurk:
			m.shows = list.map(func(v): return [v.arrive - LURK_SHOW, v.leave + LURK_SHOW])
		m.route = wander(m, list, m.fallAt if m.fallAt != null else duration, adj, homeDist[m.home], range_of.call(m.home), crowd)
	var count := func(k: String) -> int:
		return adventurers.filter(func(a): return a.reason == k).size()
	var posts_out: Array = []
	for i in posts.size():
		posts_out.append({"room": posts[i], "count": postCounts[i]})
	var defeated: int = count.call("defeated")
	return {"map": map, "kind": input.kind if Core.truthy(input.get("kind")) else "cave", "monsters": monsters, "posts": posts_out, "boss": boss, "adventurers": adventurers, "duration": duration, "fights": fights,
		"counts": {"adventurers": adventurers.size(), "defeated": defeated, "escaped": adventurers.size() - defeated, "looters": adventurers.filter(func(a): return Core.truthy(a.loot)).size(), "monsters": repM, "monstersFallen": monsters.filter(func(m): return m.fallAt != null).size(), "satisfied": count.call("satisfied"), "pinch": count.call("pinch"), "stressed": count.call("stressed"), "bored": count.call("bored")},
		"actual": actual if Core.truthy(actual) else {"visitors": 0, "souls": 0, "escaped": 0, "treasureTaken": 0, "monsterLoss": 0}}

# はじめに出ている魔物は、持ち場ごとに POST_OUT 匹まで。のこりは巣の中で待つ（bornAt＝INF）。巣も見張りもないときは みんな出ている
static func _reset_out(monsters: Array, nests: bool) -> void:
	var out := {}
	for m in monsters:
		m.fallAt = null
		out[m.home] = out.get(m.home, 0) + 1
		m.bornAt = 0.0 if not nests or out[m.home] <= POST_OUT else INF

# もう巣から出ていて、やられていない魔物か（時刻 time）
static func monsterOut(m: Dictionary, time: float) -> bool:
	if m.lurk and not m.shows.any(func(s): return time >= s[0] and time <= s[1]):
		return false  # 伏兵は、戦うときだけ すがたを見せる
	return time >= m.bornAt and (m.fallAt == null or time < m.fallAt)

# 1匹やられたら、同じ持ち場で待っている次の魔物が出てくる
static func _pop_next(monsters: Array, home: int, at: float) -> void:
	for m in monsters:
		if m.home == home and m.bornAt == INF:
			m.bornAt = at
			return

# 魔物との戦い：その部屋の魔物を相手にする。月にやられた魔物の割合ぶん、冒険者が勝った戦いで魔物がたおれる
static func _assign(adventurers: Array, monsters: Array, homes: Array, homeDist: Dictionary, map: Dictionary, adj: Array, fallBudget: int) -> Dictionary:
	var encounters: Array = []
	var clashes: Array = []
	for a in adventurers:
		for v in a.visits:
			if v.event == "win" or v.event == "fall":
				encounters.append({"a": a, "v": v})
			elif v.event == "clash":
				clashes.append({"a": a, "v": v})
	encounters = _stable_sort(encounters, func(e): return e.v.arrive)
	var busy := {}
	var foe := {}  # パーティが いま戦っている相手（組とマスごと）
	for e in encounters:
		var v: Dictionary = e.v
		if ["boss", "trap", "hometrap", "mimic", "pit"].has(v.opponent):
			continue
		# 戦うのは、その場所にいちばん近い持ち場（巣と戦ったなら巣、見張りなら見張り）の魔物。いま別の戦いをしていない魔物から
		var want = "lair" if v.opponent == "lair" else "guard" if v.opponent == "guard" else "ambush" if v.opponent == "lurk" else null
		var near := func(h) -> float:
			var dd: int = homeDist[h][v.room]
			return 1e9 if dd < 0 else float(dd)
		var kindHomes: Array = homes.filter(func(h): return want == null or map.rooms[h].kind == want)
		var pool: Array = kindHomes if kindHomes.size() else homes
		var home = pool[0]
		for h in pool:
			if near.call(h) < near.call(home):
				home = h
		var free := func(m) -> bool:
			for span in busy.get(m.id, []):
				if span[0] < v.leave and v.arrive < span[1]:
					return false
			return true
		var alive: Array = monsters.filter(func(m): return m.home == home and m.bornAt <= v.arrive and (m.fallAt == null or m.fallAt > (v.arrive + v.leave) / 2.0))
		# その持ち場の魔物がみんな戦っていたら、近いほかの持ち場の手のあいた魔物が来る
		var others: Array = _stable_sort(monsters.filter(func(m): return m.home != home and not m.lurk and m.bornAt <= v.arrive and m.fallAt == null and free.call(m)), func(m): return near.call(m.home))
		var standing = null
		for m in alive:
			if m.fallAt == null and free.call(m):
				standing = m
				break
		# 仲間が戦っている相手がいれば、いっしょに戦う
		var side := "%d:%d" % [e.a.party, v.cell]
		var mate = foe.get(side) if e.a.party >= 0 else null
		if standing == null and mate != null and mate.until > (v.arrive + v.leave) / 2.0:
			v.opponent = mate.id
			continue
		if standing == null and others.size():
			standing = others[0]
		if standing == null:
			for m in alive:
				if m.fallAt == null:
					standing = m
					break
		var target = standing
		if target == null and alive.size():
			target = alive[0]
		if target == null:
			for m in _stable_sort(monsters, func(x): return x.bornAt if x.bornAt != INF else 1e9):
				if m.fallAt == null:
					target = m
					m.bornAt = minf(m.bornAt, maxf(0.0, v.arrive - POP_WAIT))  # だれも出ていなければ、待っている魔物が急いで出る
					break
		if target != null:
			if not busy.has(target.id):
				busy[target.id] = []
			busy[target.id].append([v.arrive, v.leave, v.room])
		if target != null:
			foe[side] = {"id": target.id, "until": v.leave}
		if v.opponent == "surprise":
			v.surprise = true
		v.opponent = target.id if target != null else "trap"
		if v.event == "win" and standing != null and fallBudget > 0:
			standing.fallAt = v.leave
			v.kills = [standing.id]
			fallBudget -= 1
			_pop_next(monsters, standing.home, v.leave + POP_WAIT)
	# すれちがいの打ち合い：手のあいた魔物のうち、時間までに歩いて来られるもの。いなければ failed（その打ち合いは なしにする）
	var failed: Array = []
	for e in _stable_sort(clashes, func(c): return c.v.arrive):
		var v: Dictionary = e.v
		var dist := _bfs(adj, v.room)
		var can := func(m) -> bool:
			if m.lurk:
				return false
			if m.fallAt != null and m.fallAt < v.leave + 0.1:
				return false
			if m.bornAt > v.arrive - dist[m.home] * CLASH_STEP:
				return false
			if dist[m.home] < 0 or dist[m.home] * CLASH_STEP > v.arrive:
				return false
			for span in busy.get(m.id, []):
				var walk: float = dist[span[2]] * CLASH_STEP + 0.1
				if span[0] < v.leave + walk and v.arrive < span[1] + walk:
					return false
			return true
		var ready: Array = _stable_sort(monsters.filter(can), func(m): return (0 if m.home == v.home else 1000) + dist[m.home])
		if ready.is_empty():
			failed.append(v.clash)
			continue
		v.opponent = ready[0].id
		if not busy.has(v.opponent):
			busy[v.opponent] = []
		busy[v.opponent].append([v.arrive, v.leave, v.room])
	return {"encounters": encounters, "clashes": clashes, "failed": failed}

# パーティの足なみをそろえる：いっしょにいるあいだは、同じマスに着き、同じ時に出る（遅い人に合わせる）。
#   はぐれた人・倒れた人は、そこから先は自分の時間で歩く
static func _march(advs: Array) -> void:
	var teams := {}
	for a in advs:
		if a.party >= 0:
			if not teams.has(a.party):
				teams[a.party] = []
			teams[a.party].append(a)
	for id in teams:
		var team: Array = teams[id]
		var shift: Array = team.map(func(_a): return 0.0)
		var old: Array = team.map(func(a): return a.visits.map(func(v): return v.arrive))
		var tail: Array = team.map(func(a): return a.end - a.visits[a.visits.size() - 1].leave)
		var together: Array = range(team.size())
		var k := 0
		while together.any(func(i): return team[i].visits.size() > k) or k == 0:
			together = together.filter(func(i): return team[i].visits.size() > k)
			var cells: Array = together.map(func(i): return team[i].visits[k].cell)
			together = together.filter(func(i): return cells.count(team[i].visits[k].cell) * 2 > cells.size())
			if together.size() < 2:
				break
			var arrive := 0.0
			var stay := 0.0
			for i in together:
				var v: Dictionary = team[i].visits[k]
				arrive = maxf(arrive, v.arrive + shift[i])
				stay = maxf(stay, v.leave - v.arrive)
			var thought := {}
			for i in together:
				var v: Dictionary = team[i].visits[k]
				shift[i] = arrive + stay - v.leave
				v.arrive = arrive
				v.leave = arrive + stay
				v["done"] = true
				if v.event != "look":
					if thought.has("ev:" + v.event):
						v["mute"] = true
					thought["ev:" + v.event] = true
				if v.has("think"):
					if thought.has(v.think):
						v["echo"] = true  # 同じことを考えた仲間：吹き出しは1つだけ
					thought[v.think] = true
			k += 1
		for i in team.size():
			var a: Dictionary = team[i]
			var lag: float = a.slot * PARTY_LAG
			for v in a.visits:
				if not v.has("done"):
					v.arrive += shift[i]
					v.leave += shift[i]
				v.erase("done")
				v.arrive += lag
				v.leave += lag
			for m in a.moods:
				var at := 0
				for q in old[i].size():
					if old[i][q] <= m.t:
						at = q
				m.t += a.visits[at].arrive - old[i][at]
			a.end = a.visits[a.visits.size() - 1].leave + tail[i]

# すれちがいの打ち合いを足取りに入れる（ユーザー指示 2026-12-22：魔物を素通りしない・横にいる冒険者に魔物が攻撃する）。
# 見せるだけで、体力・勝ち負け・魔物の数は変えない。picks：[visits の番号, 持ち場, 通し番号]
static func _with_clashes(base: Dictionary, picks: Array) -> Dictionary:
	var a: Dictionary = base.duplicate(true)
	for c in picks:
		var v: Dictionary = a.visits[c[0]]
		var more: float = CLASH - (v.leave - v.arrive)
		for m in a.moods:
			if m.t > v.arrive:
				m.t += more
		for k in range(c[0] + 1, a.visits.size()):
			a.visits[k].arrive += more
			a.visits[k].leave += more
		v.leave += more
		v.event = "clash"
		v.home = c[1]
		v.clash = c[2]
		a.end += more
	return a

# 持ち場（巣・見張り）のそばを、戦いも やりすごしもなしに通る所：1人につき、1つの持ち場で1回だけ
static func _clash_spots(a: Dictionary, homes: Array, homeDist: Dictionary, map: Dictionary) -> Array:
	var out: Array = []
	var used := {}
	for h in homes:
		var near: Array = []
		var met := false
		for i in a.visits.size():
			var v: Dictionary = a.visits[i]
			var dd: int = homeDist[h][v.room]
			if dd < 0 or dd > CLASH_NEAR + 1:
				continue
			if ["win", "fall", "hide"].has(v.event) and not ["trap", "hometrap", "pit", "mimic"].has(v.get("opponent")):
				met = true
				break
			if dd <= CLASH_NEAR and i > 0 and i < a.visits.size() - 1 and v.event == "look" and not v.get("flee", false) and not v.get("jump", false) and map.rooms[v.room].kind != "entrance" and not used.has(i):
				near.append([dd, i])
		if met or near.is_empty():
			continue
		var pick: Array = _stable_sort(near, func(n): return n[0])[0]
		used[pick[1]] = true
		out.append([pick[1], h])
	return _stable_sort(out, func(c): return c[0])

# その気持ちになった人の数 {id: 人数}（time まで。1人は1回と数える）
static func moodCounts(p: Dictionary, time := INF) -> Dictionary:
	var out := {}
	for a in p.adventurers:
		var seen := {}
		for m in a.moods:
			if m.t <= time and not seen.has(m.id):
				seen[m.id] = true
				out[m.id] = out.get(m.id, 0) + 1
	return out

# 魔物が入口から行ける（抜け道も通る）魔物の巣と見張りのマス（マスの順）
static func monsterPosts(grid: Array, cols: int, rows: int, N: int) -> Array:
	var start := grid.find("entrance")
	if start < 0:
		return []
	var open := func(i: int) -> bool:
		return i >= 0 and i < grid.size() and i % N < cols and int(i / N) % N < rows and grid[i] != ""
	var seen := PackedByteArray()
	seen.resize(grid.size())
	var q: Array = [start]
	seen[start] = 1
	var k := 0
	while k < q.size():
		var i: int = q[k]
		for n in [i - 1 if i % N > 0 else -1, i + 1 if i % N < N - 1 else -1, i - N, i + N, Core.stairMate(grid, i)]:
			if open.call(n) and not seen[n]:
				seen[n] = 1
				q.append(n)
		k += 1
	var list: Array = []
	for i in grid.size():
		if seen[i] and Core.POST_PARTS.has(grid[i]):
			list.append(i)
	return list

# total 匹を持ち場の数で同じだけに分ける（あまりは前の持ち場から1匹ずつ）
static func splitCount(posts: Array, total: int) -> Array:
	var n := posts.size()
	var out: Array = []
	for i in n:
		out.append(int(total / n) + (1 if i < total % n else 0))
	return out

# 魔物がうろつく道すじ [{t,room}]。となりの2つの間は歩く（同じ場所なら立ち止まる）。
#   持ち場から range 歩以内をうろつき、戦いの時刻までに その場所へ行く。間に合わないときは急いで歩く
class Wander:
	var key: Array = []
	var t := 0.0
	var room := 0
	var prev := -1
	var adj: Array
	var zone: PackedInt32Array
	var range_: int
	var v := 0
	var crowd := {}
	func danger(n: int) -> bool:
		for span in crowd.get(n, []):
			if span[0] < t + M_STEP * 4 and t < span[1]:
				return true
		return false
	func rnd() -> float:
		v = (v + 0x6D2B79F5) & 0xFFFFFFFF
		var x := v
		x = imul(x ^ (x >> 15), x | 1)
		x ^= (x + imul(x ^ (x >> 7), x | 61)) & 0xFFFFFFFF
		return float((x ^ (x >> 14)) & 0xFFFFFFFF) / 4294967296.0
	static func imul(a: int, b: int) -> int:
		a &= 0xFFFFFFFF
		b &= 0xFFFFFFFF
		return ((a & 0xFFFF) * (b & 0xFFFF) + ((((a >> 16) * (b & 0xFFFF) + (a & 0xFFFF) * (b >> 16)) & 0xFFFF) << 16)) & 0xFFFFFFFF
	func ok(n: int) -> bool:
		return zone[n] >= 0 and (zone[n] <= range_ or zone[n] < zone[room])
	func go(next: int, dt: float) -> void:
		key.append({"t": t, "room": room})
		t += dt
		key.append({"t": t, "room": next})
		prev = room
		room = next
	func roam(limit: float, dist: PackedInt32Array, use_dist: bool) -> void:
		while t + M_STEP <= limit:
			var opts: Array = []
			for n in adj[room]:
				if ok(n) and (not use_dist or t + M_STEP + dist[n] * M_STEP <= limit):
					opts.append(n)
			var here := danger(room)
			var safe: Array = opts.filter(func(n): return not danger(n))
			if safe.size():
				opts = safe
			elif not here:
				opts = []
			if not opts.size() or (rnd() < M_REST and not (here and safe.size())):
				t += M_STEP
				continue
			var fwd: Array = opts.filter(func(n): return n != prev)
			var list: Array = fwd if fwd.size() else opts
			go(list[int(floor(rnd() * list.size()))], M_STEP)

static func wander(m: Dictionary, fights: Array, end: float, adj: Array, zone: PackedInt32Array, range_: int, crowd := {}) -> Array:
	var w := Wander.new()
	w.v = Core.hashText(m.id)
	w.adj = adj
	w.zone = zone
	w.range_ = range_
	w.crowd = crowd
	w.room = m.home
	if m.bornAt == INF:
		return []  # さいごまで巣の中
	w.t = m.bornAt
	w.key = [{"t": w.t, "room": m.home}]
	for f in fights:
		if f.arrive >= end:
			break
		var dist := _bfs(adj, f.room)
		if dist[w.room] < 0:
			continue
		w.roam(f.arrive, dist, true)
		var steps: int = dist[w.room]
		var dt: float = maxf(0.12, minf(M_STEP, (f.arrive - w.t) / steps)) if steps else 0.0
		while dist[w.room] > 0:
			var next := -1
			for n in adj[w.room]:
				if dist[n] == dist[w.room] - 1:
					next = n
					break
			w.go(next, dt)
		w.key.append({"t": maxf(w.t, f.arrive), "room": w.room})
		w.t = maxf(w.t, f.leave)
		w.key.append({"t": w.t, "room": w.room})
		w.prev = -1
	w.roam(end, PackedInt32Array(), false)
	w.key.append({"t": maxf(w.t, end), "room": w.room})
	return w.key

# いまの冒険者の場所：a のマスから b のマスへ p の割合まで歩いた所。いなければ {}。
# 通りすぎるだけのマス（look）では止まらず、同じ速さで歩きつづける（ユーザー指示 2026-12-22：1歩ごとに止まるカクカクをなくす）
static func _pass(a: Dictionary, i: int) -> bool:
	return (i > 0 and i < a.visits.size() - 1 and a.visits[i].event == "look") and not a.visits[i].has("think") and a.visits[i].leave - a.visits[i].arrive < LOOK * 2  # 仲間を待つ間は立ち止まる

static func adventurerAt(a: Dictionary, t: float) -> Dictionary:
	var vs: Array = a.visits
	if vs.is_empty() or t < vs[0].arrive or t > a.end + (2.0 if a.fate == "defeated" else 0.0):
		return {}
	for i in vs.size():
		var v: Dictionary = vs[i]
		var mid: float = (v.arrive + v.leave) / 2.0
		var pas := _pass(a, i)
		if t > (mid if pas else v.leave):
			continue
		var prev: Dictionary = vs[i - 1] if i else v
		var from: float = 0.0 if i == 0 else (prev.arrive + prev.leave) / 2.0 if _pass(a, i - 1) else prev.leave
		if t >= (mid if pas else v.arrive):
			return {"a": int(prev.cell), "b": int(v.cell), "p": 1.0, "staying": not pas, "index": i}
		var q := clampf((t - from) / maxf(0.01, (mid if pas else v.arrive) - from), 0, 1)
		if v.get("jump", false):
			q = 0.0 if q < 0.5 else 1.0
		return {"a": int(prev.cell), "b": int(v.cell), "p": q, "staying": false, "index": i}
	var n := vs.size() - 1
	return {"a": int(vs[maxi(0, n - 1)].cell), "b": int(vs[n].cell), "p": 1.0, "staying": true, "index": n}

# いまの魔物の場所：a から b へ p の割合まで歩いた所（a===b なら立ち止まっている）
static func monsterAt(m: Dictionary, time: float) -> Dictionary:
	var r = m.get("route")
	if not (r is Array) or not r.size():
		return {"a": m.room, "b": m.room, "p": 0, "moving": false}
	if time <= r[0].t:
		return {"a": r[0].room, "b": r[0].room, "p": 0, "moving": false}
	var lo := 0
	var hi: int = r.size() - 1
	if time >= r[hi].t:
		return {"a": r[hi].room, "b": r[hi].room, "p": 0, "moving": false}
	while hi - lo > 1:
		var mid := (lo + hi) >> 1
		if r[mid].t <= time:
			lo = mid
		else:
			hi = mid
	var A: Dictionary = r[lo]
	var B: Dictionary = r[hi]
	var p: float = (time - A.t) / (B.t - A.t) if B.t > A.t else 1.0
	return {"a": A.room, "b": B.room, "p": p, "moving": A.room != B.room}

# 魔物・ボスの体力（0〜1）：戦うたびに少しずつへり（負けた戦いは大きく）、たおれる戦いでは0まで。冒険者の体力は足取りの記録の値
static func unitHp(p: Dictionary, id: String, time: float) -> float:
	var hp := 1.0
	var fights = p.get("fights")
	var list: Array = fights.get(id, []) if fights is Dictionary else []
	for f in list:
		if time < f.arrive:
			break
		var q: float = minf(1, (time - f.arrive) / maxf(0.01, f.leave - f.arrive))
		if f.kill:
			hp *= 1 - q
			if q >= 1:
				return 0
			continue
		hp = maxf(0.15, hp - (0.3 if f.lost else 0.12) * q)
	return hp

# 落とし物を落とす所（見せるだけ。金額は月の計算で決まる）：[{t, cell, who（plan.adventurers の番号）, big, item}]
# 生きて帰る人は みんな、帰り道の終わりに小さな銀貨を落とす。ピンチで走って逃げる人（big）は、逃げだしてすぐ、職業の持ち物を落とす
const DROP_ITEMS := {"normal": "iron_sword", "warrior": "iron_sword", "mage": "secret_orb", "priest": "potion", "thief": "silver_coin"}
const DROP_RUN := 3  # 走りだして何歩目で落とすか（道が短ければ、まん中）
static func dropSpots(p: Dictionary) -> Array:
	var out: Array = []
	for i in p.adventurers.size():
		var a: Dictionary = p.adventurers[i]
		if a.fate != "escaped":
			continue
		var run: Array = a.visits.filter(func(v): return v.get("flee", false))
		var big := run.size() > 2
		var v = null
		if big:
			v = run[mini(DROP_RUN, run.size() / 2)]
		elif a.visits.size() > 5:
			v = a.visits[a.visits.size() - 3 - i % 3]
		if v != null:
			out.append({"t": float(v.arrive), "cell": int(v.cell), "who": i, "big": big, "item": DROP_ITEMS.get(a.get("job", "normal"), "iron_sword") if big else "silver_coin"})
	return out

# ヴィータがうかび出る所（見せるだけ）：[{t, who, big, n}]。けがをしたとき（少し）と、倒れたとき（大きい）。
# n はその月の本当の数（total、うち倒した上乗せが kill）を、見えている人に わりふったもの。足すと total になる
const HURT_SHOW := 0.03  # これより小さいけが（毒の1歩など）は、つぎのけがに まとめる
static func vitaSpots(p: Dictionary, total: int, kill: int) -> Array:
	var out: Array = []
	if total <= 0:
		return out
	for i in p.adventurers.size():
		var a: Dictionary = p.adventurers[i]
		var pool := 0.0
		for v in a.visits:
			pool += maxf(0.0, float(v.hpBefore) - float(v.hpAfter))
			if pool >= HURT_SHOW:
				out.append({"t": float(v.leave), "who": i, "big": false, "w": pool, "n": 0})
				pool = 0.0
		if a.fate == "defeated":
			out.append({"t": float(a.end), "who": i, "big": true, "w": 1.0, "n": 0})
	out = _stable_sort(out, func(x): return x.t)
	var bigs: Array = out.filter(func(x): return x.big)
	var smalls: Array = out.filter(func(x): return not x.big)
	var k := clampi(kill, 0, total)
	if bigs.is_empty():
		k = 0
	elif smalls.is_empty():
		k = total
	for g in [[bigs, k], [smalls, total - k]]:
		var sum := 0.0
		for x in g[0]:
			sum += x.w
		var acc := 0.0
		var given := 0
		for x in g[0]:
			acc += x.w
			var upto: int = g[1] if x == g[0][-1] else roundi(g[1] * acc / sum)
			x.n = upto - given
			given = upto
	# 倒れる直前のけがのぶんは、大きい1つに まとめる
	for x in bigs:
		for y in smalls:
			if y.who == x.who and y.t > x.t - 0.5:
				x.n += y.n
				y.n = 0
	return out.filter(func(x): return x.n > 0)
