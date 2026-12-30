extends RefCounted
# うわさの試作（ユーザー指示 2026-12-30「うわさの試作を作って」）。本体のゲーム・セーブとは つながっていない。
# 1つの店を12か月。生きて帰った人の話だけが うわさになり、次の月に来る人・強さ・通る道が変わる。
# 冒険者の歩き方は本物（dungeon_sim.gd）。ここの数は、試作のための仮の数
const Sim = preload("res://scripts/dungeon_sim.gd")
const Core = preload("res://scripts/core/company_core.gd")
const W := 50
const COLS := 18
const ROWS := 13
const MONTHS := 12
const START := 200

# 上の道と下の道が、奥の部屋で出会う。番号の所だけ 中身を変えられる
const MAP := [
	"..................",
	".........###......",
	"....###0##1##2###.",
	"....#....###....#.",
	"....#..........###",
	"...###.........###",
	"E##8##.........#6#",
	"...###.........#7#",
	"....#..........###",
	"....#....###....#.",
	"....###3##4##5###.",
	".........###......",
	".................."]
const PARTS := ["path", "treasure", "lair", "trap", "ambush", "spring"]
const PART_NAMES := {"path": "なにもなし", "treasure": "宝箱", "lair": "魔物", "trap": "ワナ", "ambush": "待ちぶせ", "spring": "泉"}
const PART_COST := {"path": 0, "treasure": 0, "lair": 0, "trap": 3, "ambush": 4, "spring": 4}  # 月ごと
const CHANGE := 12  # 1か所 作り変えるごと
const RENT := 24
const VITA_RATE := 2.6  # ヴィータ → 魔貨
const ITEMS := ["coins", "sword", "relic"]
const ITEM_NAMES := {"coins": "銀貨", "sword": "魔法の剣", "relic": "秘宝"}
const ITEM_COST := {"coins": 2, "sword": 9, "relic": 60}   # 1つ持ち帰られるごと
const CHEST_MAX := 20  # 宝箱に入れておける数。毎月、この数にもどす
const ITEM_TALK := {"coins": 1, "sword": 2, "relic": 4}    # 1つ持ち帰ると、何人ぶんの話になるか
const ITEM_LEVEL := {"coins": 3, "sword": 7, "relic": 10}  # その話を聞いて来る人の強さ
const FOES := ["slime", "zombie", "gargoyle"]
const FOE_NAMES := {"slime": "スライム", "zombie": "ゾンビ", "gargoyle": "ガーゴイル"}
const FOE_POWER := {"slime": 11.0, "zombie": 24.0, "gargoyle": 44.0}
const FOE_COST := {"slime": 4, "zombie": 11, "gargoyle": 24}
const FOE_CALL := {"slime": 4, "zombie": 7, "gargoyle": 10}  # 怖い話を聞いて来る 腕だめしの強さ
const LOCALS := 14
const LOOT_CALL := [0, 5, 10, 16]
const FEAR_CALL := [0, 3, 6, 9]
const KNOWN := 0.45   # 道の話を聞いた人には、前からいる魔物が 弱くなる
const SHOCK := 1.35   # 話とちがう所の魔物は、強くなる
# うわさの種類（同じ大きさなら、この順）。良い話＝人がふえる、悪い話＝人がへる
const KINDS := ["loot", "lie", "fear", "road", "spring", "dull"]
const GOOD := {"loot": true, "road": true, "spring": true, "fear": false, "dull": false, "lie": false}
const TOP := 5
const FAME_TALK := 0.45
const FAME_FADE := 3
const ARTICLE_FAME := 45
const ARTICLE_SAME := 3  # しかけが同じまま、これだけの月 つづくと書かれる
const READERS := 0.85  # 記事が出ているとき、読んでから来る人
const BAD := ["trap", "ambush", "lair"]

static func fresh(seed := 1) -> Dictionary:
	return {"seed": seed, "month": 1, "money": START, "slots": ["path", "path", "path", "path", "path", "path", "treasure", "lair", "path"], "chest": {"coins": 10, "sword": 0, "relic": 0}, "foe": "slime",
		"tales": {}, "fame": 10, "article": {}, "same": 0, "seen": [], "log": []}

static func slot_cells() -> Array:
	var out: Array = []
	out.resize(9)
	for y in ROWS:
		for x in COLS:
			if MAP[y][x].is_valid_int():
				out[int(MAP[y][x])] = y * W + x
	return out

static func rooms(s: Dictionary) -> Array:
	var g: Array = []
	g.resize(Sim.CELLS)
	g.fill("")
	for y in ROWS:
		for x in COLS:
			var c: String = MAP[y][x]
			if c == "E":
				g[y * W + x] = "entrance"
			elif c != ".":
				g[y * W + x] = s.slots[int(c)] if c.is_valid_int() else "path"
	return g

# 0＝上の道・1＝下の道・-1＝どちらでもない
static func side(c: int) -> int:
	var x := c % W
	var y := c / W
	if x < 4 or x > 16 or (x > 14 and y > 3 and y < 9):
		return -1
	return 0 if y < 5 else 1 if y > 7 else -1

static func upkeep(s: Dictionary) -> int:
	var n := RENT
	for p in s.slots:
		n += PART_COST[p] + (FOE_COST[s.foe] if p == "lair" else 0) + (FOE_COST[s.foe] / 2 if p == "ambush" else 0)
	return n

static func change_cost(was: Dictionary, s: Dictionary) -> int:
	if s.month == 1:
		return 0  # 開店前の1回目は ただ
	var n := 0
	for i in 9:
		n += CHANGE if was.slots[i] != s.slots[i] else 0
	return n

# 来月 来る人（1人ずつ、どのうわさを聞いたか）
static func guests(s: Dictionary) -> Array:
	var rng := Sim.Rng.new(Sim.hash_text("rumor|%d|%d" % [s.seed, s.month]))
	var t: Dictionary = s.tales
	var loot: int = t.loot.heat if t.has("loot") else 0
	var fear: int = t.fear.heat if t.has("fear") else 0
	var road: int = t.road.heat if t.has("road") else 0
	var heat := func(id: String) -> int: return t[id].heat if t.has(id) else 0
	var near: float = LOCALS * (0.8 + 0.9 * s.fame / 100.0) * (1 - 0.14 * fear) * (1 - 0.12 * heat.call("dull")) * (1 - 0.1 * heat.call("lie"))
	var out: Array = []
	for i in int(round(near)) + road * 2 + heat.call("spring") * 2:
		out.append({"why": "near", "type": "treasure" if rng.next() < 0.4 else "explorer" if rng.next() < 0.6 else "fighter", "level": 2 + int(rng.next() * 3), "trait": "coward" if rng.next() < 0.15 else "usual"})
	for i in LOOT_CALL[loot]:
		var strong := rng.next() < 0.7
		out.append({"why": "loot" if strong else "rash", "type": "treasure", "level": maxi(1, ITEM_LEVEL[t.loot.item] - 1 + int(rng.next() * 3)) if strong else 2, "trait": "greedy" if rng.next() < 0.4 else "usual", "chest": t.loot.cell})
	for i in FEAR_CALL[fear]:
		out.append({"why": "fear", "type": "fighter", "level": FOE_CALL[t.fear.foe] - 1 + int(rng.next() * 3), "trait": "brave"})
	var stale: bool = not s.article.is_empty() and range(9).any(func(k): return s.slots[k] in BAD and s.slots[k] != s.article.slots[k])
	# 道の話：信じた人は その道へ行き、安心しきっている。怖い話：腕だめしは向かい、ほかの人はさける
	var mouths := [3 * W + 4, 9 * W + 4]
	var lie := road_lie(s)
	var cells := slot_cells()
	for g in out:
		g.ways = {mouths[0]: 0.0, mouths[1]: 0.0}
		g.told = ""
		if fear and side(t.fear.cell) >= 0 and rng.next() < 0.3 + 0.2 * fear:
			g.ways[mouths[side(t.fear.cell)]] += 2.0 if g.type == "fighter" else -2.0
			g.told = "fear"
		if road and g.type != "explorer" and g.told == "" and rng.next() < 0.35 + 0.2 * road:
			g.ways[mouths[t.road.side]] += 2.6
			g.told = "road"
			g.sure = lie
			_learn(g, s, t.road.slots, cells)
		if not s.article.is_empty() and rng.next() < READERS:
			g.read = true
			g.sure = stale
			_learn(g, s, s.article.slots, cells)
	for i in range(out.size() - 1, 0, -1):
		var j := int(rng.next() * (i + 1))
		var x = out[i]
		out[i] = out[j]
		out[j] = x
	return out

# 話や記事で 知っている所と、話とちがう所
static func _learn(g: Dictionary, s: Dictionary, slots: Array, cells: Array) -> void:
	g.known = []
	g.mul = {}
	for k in 9:
		if s.slots[k] in BAD:
			var same: bool = s.slots[k] == slots[k]
			g.mul[cells[k]] = KNOWN if same else SHOCK
			if same:
				g.known.append(cells[k])

# 「この道は安全」の話が、うそになったか（話が出たあとで、その道に危ない物をふやした）
static func road_lie(s: Dictionary) -> bool:
	if not s.tales.has("road"):
		return false
	for i in 9:
		if s.slots[i] in BAD and s.slots[i] != s.tales.road.slots[i] and (i > 5 or i / 3 == s.tales.road.side):
			return true
	return false

# 宝箱に入っている いちばん良い物（からなら -1）
static func best_in(s: Dictionary) -> int:
	var n := -1
	for k in ITEMS:
		n = value(k) if s.chest[k] > 0 else n
	return n

static func chest_count(s: Dictionary) -> int:
	return s.chest.coins + s.chest.sword + s.chest.relic

static func value(id: String) -> int:
	return ITEMS.find(id)

# 1人が落とすヴィータ（魔貨にして）。追いつめるほど大きくふえる
static func worth(a: Dictionary) -> float:
	var rich := Core.vitaRich(a)
	var dead: bool = a.outcome == "defeated"
	var hurt := 1.0 if dead else clampf(1.0 - float(a.low) / maxf(1, float(a.hpMax)), 0, 1)
	return Core.vitaLevel(float(a.level)) * rich * (0.12 + 1.5 * pow(hurt, 1.6) + (0.5 if dead else 0.0)) * VITA_RATE

# 1か月うごかす。was＝作り変える前（お金の計算）。s を進めて、結果を返す
static func play(s: Dictionary, was: Dictionary) -> Dictionary:
	var gs := guests(s)
	var g := rooms(s)
	var lairs: int = s.slots.count("lair")
	var stock := {}
	var goods := {}
	for k in ITEMS:
		if s.chest[k] > 0:  # くじ引き：入っている1つ1つが同じ確率。引かれた物は なくなる
			stock[k] = int(s.chest[k])
			goods[k] = {"name": ITEM_NAMES[k], "lure": 6, "joy": [2, 5, 9][value(k)], "cost": 0, "fame": 0}
	var sim: Dictionary = Sim.run({"rooms": g, "cols": COLS, "rows": ROWS, "comfort": Core.roomComfort({"kind": "cave", "size": 3, "rooms": g}), "visitors": gs.size(), "level": 3,
		"monsterPower": FOE_POWER[s.foe] * maxf(1, lairs + 0.5 * s.slots.count("ambush")), "bossPower": 0.0, "chest": stock, "items": goods,
		"forge": {}, "seed": "rumor|%d|%d" % [s.seed, s.month], "dark": false, "mix": null, "toolLv": {}, "guests": gs})
	var home := 0
	var vita := 0.0
	var taken := 0
	var got_n := {"coins": 0, "sword": 0, "relic": 0}
	var fooled := 0
	var where := {}
	var scared := {}
	var happy := [0, 0]
	var healed := 0
	var dull := 0
	var list: Array = []
	var cells := slot_cells()
	for i in sim.adventurers.size():
		var a: Dictionary = sim.adventurers[i]
		var q: Dictionary = gs[i]
		vita += worth(a)
		var e := {"id": i, "why": q.why, "told": q.told, "read": q.get("read", false), "type": a.type, "job": a.job, "trait": a.trait, "level": a.level, "outcome": a.outcome, "loot": a.loot, "side": -1, "fooled": false, "hurt": 1.0 - float(a.low) / float(a.hpMax), "cell": -1, "steps": a.steps, "back": a.back}
		var best := INF
		var got := -1
		for st in a.steps:
			if e.side < 0:
				e.side = side(int(st.cell))
			if float(st.hp) < best:
				best = float(st.hp)
				e.cell = int(st.cell)
			if st.event == "loot":
				got = int(st.cell)
			if st.event == "heal":
				e.healed = true
			if st.event == "duped":
				e.duped = true
		list.append(e)
		if a.outcome == "defeated":
			continue
		home += 1
		if a.loot != "":
			taken += 1
			got_n[a.loot] += 1
			where[got] = where.get(got, 0) + 1
		var hoped := int(q.get("chest", -1))
		if hoped >= 0 and s.tales.has("loot") and ((a.loot != "" and best_in(s) < value(s.tales.loot.item)) or (a.loot == "" and g[hoped] != "treasure" and a.steps.any(func(st): return int(st.cell) == hoped))):
			e.fooled = true
			fooled += 1
		healed += 1 if e.has("healed") else 0
		if a.outcome == "bored" or (a.loot == "" and e.hurt < 0.15):
			dull += 1
		if e.hurt >= 0.5:
			var near := -1
			for c in cells:
				if g[c] in BAD and (near < 0 or _far(c, e.cell) < _far(near, e.cell)):
					near = c
			if near >= 0:
				e.cell = near
				scared[near] = scared.get(near, 0) + 1
		elif e.side >= 0 and a.outcome in ["satisfied", "pinch"]:
			happy[e.side] += 1
	var down: int = gs.size() - home
	var warn := maxf(0.4, 1.0 - maxf(0.0, float(down) / maxi(1, gs.size()) - 0.3) * 1.6)
	var pay := upkeep(s)
	var fix := change_cost(was, s)
	var gain := int(round(vita * warn))
	var lost := 0
	for k in ITEMS:
		lost += got_n[k] * ITEM_COST[k]
	var r := {"month": s.month, "come": gs.size(), "home": home, "down": down, "taken": taken, "got": got_n, "fooled": fooled, "vita": gain, "pay": pay, "fix": fix, "lost": lost, "profit": gain - pay - fix - lost, "list": list, "rooms": g, "before": s.tales.duplicate(true), "article": s.article.duplicate(true), "fame": s.fame, "rate": 0, "lie": road_lie(s), "warn": warn}
	s.money += r.profit
	r.rate = int(round(100.0 * r.profit / maxi(1, gain)))
	_talk(s, r, {"where": where, "scared": scared, "happy": happy, "healed": healed, "dull": dull})
	r.after = s.tales.duplicate(true)
	s.log.append({"month": s.month, "come": r.come, "home": home, "down": down, "profit": r.profit, "rate": r.rate, "tales": r.after, "article": not r.article.is_empty()})
	s.month += 1
	return r

static func _far(a: int, b: int) -> int:
	return absi(a % W - b % W) + absi(a / W - b / W)

static func _heat(n: int, steps: Array) -> int:
	return steps.filter(func(k): return n >= k).size()

static func _top(d: Dictionary) -> int:
	var best := -1
	for c in d:
		if best < 0 or d[c] > d[best]:
			best = c
	return best

# 前の月の話と くらべて、大きいほうを残す。話す人がいなければ、1つずつ冷めて消える
static func _keep(t: Dictionary, old: Dictionary, id: String, heat: int, fresh_: Dictionary) -> void:
	var was: int = old[id].heat - 1 if old.has(id) else 0
	if heat > 0 and heat >= was:
		t[id] = fresh_.merged({"heat": heat})
	elif was > 0:
		t[id] = old[id].merged({"heat": was, "n": 0}, true)

# 帰った人の話 → 来月のうわさ。大きいほうから TOP 個だけ残る。told＝{where, scared, happy, healed, dull}
static func _talk(s: Dictionary, r: Dictionary, told: Dictionary) -> void:
	var old: Dictionary = s.tales
	var t := {}
	var busted: bool = r.fooled >= 3 and r.fooled * 2 >= r.taken
	_keep(t, old, "lie", 3 if busted else 0, {"n": r.fooled})
	if not t.has("lie"):  # うそだと言われている間は、宝の話は 信じてもらえない
		# いちばん良い当たりの名前で広まる。大きさは、持ち帰った人みんなの話の合計
		var talk := 0
		var prize := ""
		for k in ITEMS:
			talk += r.got[k] * ITEM_TALK[k]
			prize = k if r.got[k] > 0 else prize
		_keep(t, old, "loot", _heat(talk, [1, 4, 8]), {"cell": _top(told.where), "item": prize, "n": r.taken})
	var c := _top(told.scared)
	var n: int = told.scared.get(c, 0)
	_keep(t, old, "fear", _heat(n, [2, 5, 9]), {"cell": c, "foe": s.foe, "part": r.rooms[c] if c >= 0 else "", "n": n})
	var sd := 0 if told.happy[0] >= told.happy[1] else 1
	var many: int = told.happy[sd] if told.happy[sd] > told.happy[1 - sd] else 0
	_keep(t, old, "road", _heat(many, [3, 7, 12]), {"side": sd, "slots": s.slots.duplicate(), "n": many})
	_keep(t, old, "spring", _heat(told.healed, [3, 8, 14]), {"n": told.healed})
	_keep(t, old, "dull", _heat(told.dull, [3, 6, 10]), {"n": told.dull})
	var ids: Array = t.keys()
	ids.sort_custom(func(a, b): return KINDS.find(a) < KINDS.find(b) if t[a].heat == t[b].heat and t[a].n == t[b].n else t[a].n > t[b].n if t[a].heat == t[b].heat else t[a].heat > t[b].heat)
	s.tales = {}
	for id in ids.slice(0, TOP):
		s.tales[id] = t[id]
	# 知名度：帰った人の数だけ上がり、ほうっておくと忘れられる
	s.fame = clampi(s.fame + int(round(r.home * FAME_TALK)) - FAME_FADE, 0, 100)
	var now: Array = s.slots.map(func(p): return p if p in BAD else "")
	s.same = s.same + 1 if now == s.seen else 1
	s.seen = now
	# 攻略記事：知名度が高い店が、同じ しかけのままだと書かれる。書かれた しかけを半分 変えれば、古くなって消える
	if not s.article.is_empty() and _stale(s) * 2 >= s.article.cells.size():
		s.article = {}
	elif s.article.is_empty() and s.fame >= ARTICLE_FAME and s.same >= ARTICLE_SAME:
		var w := range(9).filter(func(k): return s.slots[k] in BAD)
		if w.size():
			s.article = {"slots": s.slots.duplicate(), "cells": w}

# 記事に書かれた しかけのうち、もう変わっている数
static func _stale(s: Dictionary) -> int:
	return s.article.cells.filter(func(k): return s.slots[k] != s.article.slots[k]).size()
