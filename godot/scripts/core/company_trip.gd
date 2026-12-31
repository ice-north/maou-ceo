extends "res://scripts/core/company_growth.gd"
# 経営の判断（6段目）：社員の探索と、町のにぎわい（ユーザーの決定 2026-12-26）。数はどれも仮。

# ===== 社員の探索 =====
# 手のあいた社員・ボスのほかの役職の社員を1〜2人、外へ送る（1度に1組）。行っているあいだ席は空き、帰ると、空いたままなら同じ席にもどる。
# 会話 explore を見ると使える。結果は 種・出た月・行き先 で決まる。失敗は「手ぶら」か「軽いけが（1か月）」まで。
#   stat＝役立つ能力値、months＝かかる月、gain＝持ち帰る物のねうち（魔貨。称号1つごとに2割ふえる）、find＝大成功で1回だけ見つかる発見
const TRIP_PLACES := {
	"rock": {"name": "岩山", "stat": "str", "months": 1, "gain": 16, "find": "vein", "goods": "素材", "terrain": "mountain", "art": "map_mountain1"},
	"forest": {"name": "深い森", "stat": "agi", "months": 1, "gain": 16, "find": "nest", "goods": "野生の魔物", "terrain": "forest", "art": "map_tree1"},
	"town": {"name": "人間の町", "stat": "cha", "months": 1, "gain": 10, "find": "tavern", "goods": "ゴールドと、来月の応募者", "terrain": "", "art": "map_town"},
	"ruin": {"name": "古い遺跡", "stat": "wis", "months": 2, "gain": 34, "find": "trap", "goods": "ゴールド", "terrain": "", "art": "map_ruin"},
}
const TRIP_IDS := ["rock", "forest", "town", "ruin"]
const TRIP_FINDS := {
	"vein": {"name": "鉱脈の地図", "effect": "毎月 素材+6"},
	"nest": {"name": "けもの道の地図", "effect": "毎月 スライムが2匹 ついて来る"},
	"tavern": {"name": "顔なじみの酒場", "effect": "毎月 どのダンジョンも知名度+1"},
	"trap": {"name": "古代のワナの図面", "effect": "シーフにも見ぬけない「古代のワナ」を置ける"},
}
const TRIP_WHO := 2
const TRIP_FEE := 3  # 手当：1人1か月。ほかに、行っている月の月給も先にはらう
const FIND_ORE := 6
const FIND_SLIMES := 2

static func _distinct(a: Array) -> bool:
	return a.all(func(x): return a.count(x) == 1)

static func tripOpen(s: Dictionary) -> bool:
	return s.talksSeen.has("explore")

static func tripCost(s: Dictionary, place: String, who: Array) -> int:
	var n := 0.0
	for id in who:
		n += TRIP_FEE + float(person(s, id).wage)
	return int(js_round(n * TRIP_PLACES[place].months))

# 向き：いちばん得意な人の能力値＋もう1人の半分
static func tripSkill(s: Dictionary, place: String, who: Array) -> float:
	var v: Array = who.map(func(id): return statOf(person(s, id), TRIP_PLACES[place].stat))
	v.sort()
	return 0.0 if v.is_empty() else float(v[-1]) + (float(v[0]) * 0.5 if v.size() > 1 else 0.0)

# 見こみ {great, miss}（0〜1。のこりが「成功」）
static func tripOdds(s: Dictionary, place: String, who: Array) -> Dictionary:
	var k := tripSkill(s, place, who)
	return {"great": clampf(0.06 * (k - 5), 0.03, 0.4) + (Staff.FINDER if _tripTrait(s, who, "finder") else 0.0), "miss": clampf(0.35 - 0.05 * (k - 4), 0.05, 0.4)}

static func _tripTrait(s: Dictionary, who: Array, id: String) -> bool:
	return who.any(func(q): return hasTrait(person(s, q), id))

static func tripGain(s: Dictionary, place: String) -> int:
	return int(js_round(TRIP_PLACES[place].gain * (1 + 0.2 * lordStep(s))))

# 行き先の場所（地図の印と名前）：1号店にいちばん近い 山・森・街・まだ使っていない遺跡
static func tripSpot(s: Dictionary, place: String) -> Dictionary:
	var P: Dictionary = TRIP_PLACES[place]
	var m: Dictionary = s.map
	var home = s.dungeons[0] if s.dungeons.size() else {"x": 0.0, "y": 0.0}
	var list: Array = m.get("cities", []) if place == "town" else m.get("ruins", []) if place == "ruin" else m.get("terrainMarks", []).filter(func(t): return t.terrain == P.terrain)
	if place == "ruin":
		list = list.filter(func(r): return not s.dungeons.any(func(d): return d.ruinId == r.id))
	var best = null
	for q in list:
		if best == null or _dist(q.x, q.y, home.x, home.y) < _dist(best.x, best.y, home.x, home.y):
			best = q
	if best == null:
		return {"name": P.name, "x": home.x, "y": home.y}
	return {"name": best.get("name", P.name), "x": best.x, "y": best.y}

# 行けないわけ（行けるなら ""）
static func tripBlock(s: Dictionary, p) -> String:
	if p == null:
		return "社員を選んでください"
	if truthy(p.get("injury")):
		return "けがでお休み"
	var job = assignment(s, p.id)
	if job != null and job.role == "boss":
		return "ボスはダンジョンをはなれられない"
	return ""

static func startTrip(s: Dictionary, place, who: Array) -> Dictionary:
	if locked(s) or not tripOpen(s) or not TRIP_PLACES.has(place):
		return {"ok": false, "message": "今は探索に出られません。"}
	if s.trip != null:
		return {"ok": false, "message": "もう探索に出ています。帰ってきてから、次の人を送ろう。"}
	if who.is_empty() or who.size() > TRIP_WHO or not _distinct(who):
		return {"ok": false, "message": "探索に行く社員を、1人か 2人選んでください。"}
	for id in who:
		var why := tripBlock(s, person(s, id))
		if why != "":
			return {"ok": false, "message": "%s。" % why}
	var cost := tripCost(s, place, who)
	if s.maka < cost:
		return {"ok": false, "message": "探索のしたくには %s魔貨が必要です。" % js_str(cost)}
	s.maka -= cost
	var back := {}
	for id in who:
		var job = assignment(s, id)
		back[id] = null if job == null else [job.dungeon.id if job.dungeon != null else "", job.role]
		if job != null:
			assign(s, id, null, null)
	s.trip = {"place": place, "who": who.duplicate(), "left": int(TRIP_PLACES[place].months), "start": s.turn, "back": back}
	return {"ok": true, "message": "%sが、%sへ探索に出かけた（%s魔貨）。%dか月で帰ります。" % [tripNames(s, who), TRIP_PLACES[place].name, js_str(cost), TRIP_PLACES[place].months]}

static func tripNames(s: Dictionary, who: Array) -> String:
	return "と".join(who.map(func(id): return person(s, id).name))

# 月末：帰ってくる月なら結果を出す。見つけた物の 毎月の分も ここで入る。答え＝記録に出す文
static func tripMonth(s: Dictionary, beasts: Array) -> Array:
	var lines: Array = []
	if s.finds.has("vein"):
		s.material += FIND_ORE
	if s.finds.has("nest"):
		s.monsters["slime:lv1"] = int(s.monsters.get("slime:lv1", 0)) + FIND_SLIMES
	if s.finds.has("tavern"):
		for d in s.dungeons:
			if d.opened:
				d.awareness = minf(100, _aw(d) + 1)
	var t = s.trip
	if t == null:
		return lines
	t.left -= 1
	if t.left > 0:
		return lines
	if int(s.turn) - int(t.start) + 1 == int(TRIP_PLACES[t.place].months) and _tripTrait(s, t.who, "late") and hashText("late|%s|%s" % [js_str(s.seed), js_str(t.start)]) % 10 < Staff.LATE_TENTHS:
		t.left = 1
		return ["%sから手紙：「道草をしています。1か月おくれます」" % tripNames(s, t.who)]
	var P: Dictionary = TRIP_PLACES[t.place]
	var odds := tripOdds(s, t.place, t.who)
	var key := "trip|%s|%s|%s" % [js_str(s.seed), js_str(t.start), t.place]
	var roll := float(hashText(key) % 1000) / 1000.0
	var grade: String = "great" if roll < odds.great else "good" if roll < 1 - odds.miss else "empty" if hashText(key + "|hurt") % 2 == 0 else "hurt"
	var names := tripNames(s, t.who)
	var where: String = tripSpot(s, t.place).name
	var text := ""
	if grade in ["great", "good"]:
		var first: bool = grade == "great" and not s.finds.has(P.find)
		var n := tripGain(s, t.place) * (2 if grade == "great" and not first else 1)
		text = "%sが%sから帰ってきた。%sを持ち帰った！" % [names, where, _tripGoods(s, t, n, beasts)]
		if first:
			s.finds.append(P.find)
			text += "大発見「%s」（%s）" % [TRIP_FINDS[P.find].name, TRIP_FINDS[P.find].effect]
	elif grade == "empty":
		text = "%sが%sから帰ってきた。今回は手ぶらだったが、道は覚えた。" % [names, where]
	else:
		var hurt = person(s, t.who[0])
		hurt.injury = maxi(int(hurt.injury), 1)
		text = "%sが%sから帰ってきた。%sが足をくじいて、1か月お休みする。" % [names, where, hurt.name]
	s.trip = null
	for id in t.who:
		var b = t.back[id]
		if b != null and _seatFree(s, b[0], b[1]):
			assign(s, id, b[0], b[1])
	s.tripLast = {"turn": s.turn, "place": t.place, "grade": grade, "who": t.who, "text": text}
	lines.append(text)
	return lines

# beasts＝いま仕入れられる魔物（game_core の MONSTERS）
static func _tripGoods(s: Dictionary, t: Dictionary, n: int, beasts: Array) -> String:
	match t.place:
		"rock":
			s.material += n
			return "素材%d個" % n
		"forest":
			var m: Dictionary = beasts[hashText("beast|%s|%s" % [js_str(s.seed), js_str(t.start)]) % beasts.size()]
			var count := maxi(1, int(js_round(n / float(m.cost))))
			var k: String = m.id + ":lv1"
			s.monsters[k] = int(s.monsters.get(k, 0)) + count
			return "%s%d匹" % [m.name, count]
		"town":
			s.gold += n
			if not recruitPending(s):
				s.hired.posted = s.turn
			return "%dゴールドと、来月の応募者" % n
	s.gold += n
	return "%dゴールド分の古い財宝" % n

static func _seatFree(s: Dictionary, dungeonId, role: String) -> bool:
	if truthy(dungeonId):
		var d = find_dungeon(s, dungeonId)
		return d != null and d.get(role + "Id") == null
	if role == "general":
		return s.general.size() < GENERAL_SEATS
	return s.depts.get(role) == null

static func validTrip(s: Dictionary) -> bool:
	var f = s.get("finds")
	if not (f is Array) or not _distinct(f) or not f.all(func(x): return TRIP_FINDS.has(x)):
		return false
	var l = s.get("tripLast")
	if not s.has("tripLast") or not s.has("trip"):
		return false
	if l != null and not (l is Dictionary and l.size() == 5 and is_int(l.get("turn")) and l.turn >= 1 and l.turn < s.turn + 1 and TRIP_PLACES.has(l.get("place")) and l.get("grade") in ["great", "good", "empty", "hurt"] and _tripWho(s, l.get("who")) and l.get("text") is String and l.text.length() <= 300 and not re_test("[<>]", l.text)):
		return false
	var t = s.trip
	if t == null:
		return true
	if not (t is Dictionary) or t.size() != 5 or not TRIP_PLACES.has(t.get("place")) or not _tripWho(s, t.get("who")) or not is_int(t.get("left")) or t.left < 1 or t.left > TRIP_PLACES[t.place].months or not is_int(t.get("start")) or t.start < 1 or t.start > s.turn:
		return false
	var b = t.get("back")
	if not (b is Dictionary) or b.size() != t.who.size() or not t.who.all(func(id): return b.has(id)):
		return false
	for v in b.values():
		if v != null and not (v is Array and v.size() == 2 and v[0] is String and v[1] is String and (ROLES.has(v[1]) if v[0] != "" else (DEPT_IDS + ["general"]).has(v[1]))):
			return false
	# 探索中の社員は、ほかの席にいない
	return t.who.all(func(id): return not s.general.has(id) and not s.depts.values().has(id) and not s.dungeons.any(func(d): return ROLES.any(func(r): return d[r + "Id"] == id)))

static func _tripWho(s: Dictionary, who) -> bool:
	return who is Array and who.size() >= 1 and who.size() <= TRIP_WHO and _distinct(who) and who.all(func(id): return id is String and person(s, id) != null)

# ===== 町のにぎわい =====
# 評判のよい店（★ TOWN_STAR 以上で客が来た）が近くにある月ごとに、その街の点が1つ上がる（1つの街に月 TOWN_MONTH まで）。
# TOWN_AT の点で「にぎわう町」「大にぎわいの町」になる。客と店の上限が TOWN_UP 倍、いちばん上では 冒険者のLv+1。へることはない
# 保存は s.towns＝{街のid: 点}（version 58）
const TOWN_STAR := 4.0
const TOWN_MONTH := 1
const TOWN_AT := [0, 10, 36]
const TOWN_UP := [1.0, 1.04, 1.08]
const TOWN_NAMES := ["ふつうの町", "にぎわう町", "大にぎわいの町"]
const TOWN_MAX := 99

static func townLevel(s: Dictionary, id) -> int:
	var n := int(s.towns.get(id, 0))
	return 2 if n >= TOWN_AT[2] else 1 if n >= TOWN_AT[1] else 0

static func townFactor(s: Dictionary, id) -> float:
	return TOWN_UP[townLevel(s, id)]

# good＝その月に評判のよかった店の、いちばん近い街（{id, name} の列）。答え＝育った街の文
static func townMonth(s: Dictionary, good: Array) -> Array:
	var lines: Array = []
	var added := {}
	for c in good:
		if int(added.get(c.id, 0)) >= TOWN_MONTH:
			continue
		added[c.id] = int(added.get(c.id, 0)) + 1
		var before := townLevel(s, c.id)
		s.towns[c.id] = mini(TOWN_MAX, int(s.towns.get(c.id, 0)) + 1)
		if townLevel(s, c.id) > before:
			lines.append("%sが「%s」に育った！ 冒険者が%d%%増える%s。" % [c.name, TOWN_NAMES[townLevel(s, c.id)], int(js_round((townFactor(s, c.id) - 1) * 100)), "。強い冒険者も 来るようになる" if townLevel(s, c.id) == 2 else ""])
	return lines

static func validTowns(s: Dictionary) -> bool:
	var t = s.get("towns")
	var n = s.get("townNews")  # その月に育った街の文（月の結果に出す）
	if not (n is Array) or n.size() > 20 or not n.all(func(x): return x is String and x.length() <= 200 and not re_test("[<>]", x)):
		return false
	return t is Dictionary and t.size() <= 100 and t.keys().all(func(k): return k is String and re_test("^city-\\d+$", k) and is_int(t[k]) and t[k] >= 1 and t[k] <= TOWN_MAX)
