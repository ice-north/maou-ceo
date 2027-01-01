extends "res://scripts/core/company_base.gd"
const Flow = preload("res://scripts/dungeon_sim.gd")  # 一方通行の向き（Flow.ONEWAY・Flow.GATES）
# 経営の判断（2段目）：ダンジョンの大きさと作り方・パーツと資格・外の土地・方眼紙・形の評価とむずかしさ・方眼紙を変える操作。

# ===== ダンジョンの大きさと作り方 =====
static func size_info(size) -> Dictionary:
	return dungeonSizes.get(js_str(size), {})

static func firstBuild(s: Dictionary) -> bool:
	return s.dungeons.size() == 0

static func capacity(d: Dictionary) -> int:
	return int(floor(size_info(d.size).capacity * (0.8 if d.get("terrain") == "mountain" else 1.0)))

# 1か月に入れるお客の上限（魔物の定員×VISIT_PER_CAP。小96・中192・大288人）
const VISIT_PER_CAP := 3
# up：本社の建てかえでふえる分（castleFactor）
static func visitorCap(d: Dictionary, up := 1.0) -> int:
	return int(js_round(capacity(d) * VISIT_PER_CAP * up * (MAOU_PULL if is_maou(d) else 1.0)))

# 大きいダンジョンほど遠くまで名が知れて、来たい人がふえる（小1・中1.35・大1.7倍）
static func sizePull(d: Dictionary) -> float:
	return float(size_info(d.size).pull) * (MAOU_PULL if is_maou(d) else 1.0)

# 魔王城（種類 castle、2026-12-26）：いちばん強い客が、遠くからも来る。会社に1つ
const MAOU_PULL := 1.25   # 来たい人と、入れる上限
const MAOU_LEVEL := 2     # 客のLvに足す
const MAOU_LIVES := 3     # ヴェルは自分の城では2回まで立ち上がり、ひと月に3人に負けたら けがをする
static func is_maou(d: Dictionary) -> bool:
	return d.get("kind") is String and d.kind == "castle"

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
# floor_i：何番目の階か（0＝はじめの階）
static func makeRocks(d: Dictionary, old_size = 0, floor_i := 0) -> Array:
	var n: int = size_info(d.size).cells
	var old: int = size_info(old_size).cells if old_size else 0
	var loop := defaultRooms()
	var simple := simpleRooms()
	var template: Array = []
	for i in GRID_CELLS:
		template.append(loop[i] if loop[i] != "" else simple[i])
	var rocks := {}
	var v := hashText("%s|%s%s" % [js_str(d.id), js_str(d.size), ["", "|below"][floor_i] if floor_i < 2 else "|below%d" % floor_i])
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
	return out.map(func(i): return i + GRID_CELLS * floor_i) if floor_i else out

static func validRocks(d: Dictionary) -> bool:
	var a := roomArea(d)
	if not (d.get("rocks") is Array) or d.rocks.size() > d.rooms.size():
		return false
	for i in d.rocks.size():
		var c = d.rocks[i]
		if not is_int(c) or c < 0 or int(c) >= d.rooms.size() or int(c) % GRID_W >= a.cols or (int(c) / GRID_W) % GRID_H >= a.rows or (i > 0 and c <= d.rocks[i - 1]) or d.rooms[int(c)] != "":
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

# 建てられる大きさの上限：総務部の「迷宮建築士」で決まる（資格なしは小。ユーザーの決定 2026-12-26）
static func maxScale(s: Dictionary) -> int:
	var n := 1
	for id in LICENSE_IDS:
		if LICENSES[id].has("size") and generalLicensed(s, id):
			n = maxi(n, int(LICENSES[id].size))
	return mini(MAX_SIZE, n)

# その大きさに要る資格（小は null）
static func sizeLicense(size: int):
	for id in LICENSE_IDS:
		if int(LICENSES[id].get("size", 0)) == size:
			return id
	return null

# 階をふやすのに要る資格
static func floorLicense() -> String:
	for id in LICENSE_IDS:
		if truthy(LICENSES[id].get("floors")):
			return id
	return ""

# ワナの種類に要る資格（わな設置免許だけでよい種類は null）
static func trapKindLicense(kind: String):
	for id in LICENSE_IDS:
		if LICENSES[id].get("kinds", []).has(kind):
			return id
	return null

# その種類に要る資格の全部（しびれ薬は、魔導薬師と危険呪物取扱者の2つ。2人で1つずつ持っていてもよい）
static func trapKindNeeds(kind: String) -> Array:
	var id = trapKindLicense(kind)
	return TRAP_KINDS[kind].get("needs", [] if id == null else [id])

static func trapKindOpen(s: Dictionary, kind: String) -> bool:
	var f = TRAP_KINDS[kind].get("find")  # 探索の発見で置けるワナ（company_trip.gd の TRIP_FINDS）
	return s.get("finds", []).has(f) if f != null else trapKindNeeds(kind).all(func(id): return generalLicensed(s, id))

# 「総務部に…がいると置けます」など、まだ置けないわけ
static func trapKindWhy(kind: String) -> String:
	return "古い遺跡の探索で図面を見つけると" if TRAP_KINDS[kind].has("find") else "総務部に%sがいると" % licenseNames(trapKindNeeds(kind))

# 「魔導薬師」と「危険呪物取扱者 乙種」
static func licenseNames(ids: Array) -> String:
	return "と".join(ids.map(func(id): return "「%s」" % LICENSES[id].name))

static func partLicense(part: String):
	for id in LICENSE_IDS:
		if LICENSES[id].get("parts", []).has(part):
			return id
	return null

# 連携（置く順番の工夫）の名前と作り方。ききめは dungeon_sim.gd の CHAIN_*
const CHAIN_INFO := {
	"stagger": {"name": "追いうち", "how": "ワナ・落とし穴 → 魔物", "effect": "魔物が強くなる"},
	"relax": {"name": "ゆだん", "how": "休む所 → 魔物", "effect": "魔物が少し強くなる"},
	"spoils": {"name": "勝ちとった宝", "how": "魔物 → 宝箱", "effect": "とても楽しい"},
	"relief": {"name": "命びろい", "how": "けが → 休む所", "effect": "楽しくて、ほっとする"},
}

# ----- 社員の道（試作：ポヨン・ハーピー・魔女の3人）-----
# 望みと悩みの会話のあと、Lvが PATHS の level になると、2つの道から1つをえらぶ（やり直しなし）。
# えらんだ道で、ダンジョンに置ける道具（part）が1つふえる。道具は その社員のLvが上がるほど よくきく（simInput の toolLv）
# 冒険者の気持ちの吹き出し（mood_bubble.gd）。good＝うれしい、false＝いや
const MOODS := {
	"room": {"name": "新しい部屋", "good": true}, "treasure": {"name": "宝", "good": true}, "rest": {"name": "ひと休み", "good": true},
	"dark": {"name": "暗い", "good": false}, "long": {"name": "長い細道", "good": false}, "deadend": {"name": "行き止まり", "good": false},
}

const PATHS := {
	"slime": {"race": "大スライム", "person": "poyon", "level": 3, "wish": "ダンジョンのみんなの役に立ちたい", "worry": "冒険者に、少しもこわがってもらえない", "paths": {
		"guard": {"name": "守りのボス", "become": "冒険者を逃がさない、たのもしいボスをめざす", "parts": ["sticky"], "how": "ふんだ冒険者の足がくっつき、近くの魔物とかならず戦う", "play": "魔物とかならず戦わせる道が作れる"},
		"host": {"name": "ダンジョンの看板役", "become": "冒険者に会いに来てもらえる、ダンジョンの顔をめざす", "parts": ["plaza"], "how": "冒険者が楽しみ、おみやげも買う。魔物が近いと、こわくて楽しめない", "play": "魔物のいない所で、冒険者をほっとさせられる"}}},
	"goblin": {"race": "ゴブリン", "person": "zukku", "level": 3, "wish": "作ったものを、だれかに使ってもらいたい", "worry": "直しても、だれも気づいてくれない", "paths": {
		"wind": {"name": "通り道の職人", "become": "目立たない所で、冒険者を正しい道へみちびく", "parts": ["wind_r", "wind_l", "wind_u", "wind_d"], "how": "送風機の風の 向きにだけ 進める道。帰り道を ふさがないように", "play": "一方通行の道で、行きと帰りを分けられる"},
		"show": {"name": "からくり舞台の職人", "become": "みんなが足を止める、目立つものを作る", "parts": ["stage"], "how": "音楽が聞こえた冒険者は、宝より先に舞台へ向かう", "play": "冒険者を、通ってほしい方へ呼びよせられる"}}},
	"witch": {"race": "魔女", "person": "meia", "level": 4, "wish": "一人前の魔女だとみとめられたい", "worry": "正しい魔法より、いたずらの魔法のほうが得意", "paths": {
		"trick": {"name": "まぼろしの魔女", "become": "得意ないたずらを、ダンジョンのしかけにする", "parts": ["mirage"], "how": "冒険者が宝箱と 思って寄ってくる。さわると、けむりになる", "play": "にせの宝箱で、冒険者を奥へさそえる"},
		"gate": {"name": "転移の魔女", "become": "難しい転移の魔法を、しあげる", "parts": ["warp"], "how": "2つ置くとつながる。入った人を、もう1つへとばす", "play": "冒険者を遠くへとばし、帰り道を長くできる"}}},
}
const PATH_IDS := ["slime", "goblin", "witch"]

# その人が3人のうちのだれか（同じ種族のほかの人は、物語の人にならない）
static func pathWho(s: Dictionary, p) -> String:
	if p == null:
		return ""
	for who in PATH_IDS:
		if p.get("who") == PATHS[who].person:
			return who
	return ""

static func storyPerson(s: Dictionary, who: String):
	for p in s.people:
		if p.get("who") == PATHS[who].person:
			return p
	return null

static func pathInfo(p) -> Dictionary:
	if p == null or not truthy(p.get("path")):
		return {}
	for who in PATH_IDS:
		if PATHS[who].race == p.race:
			return PATHS[who].paths.get(p.path, {})
	return {}

# パーツ part を使えるようにしている社員（いなければ null）
static func pathPerson(s: Dictionary, part: String):
	for p in s.get("people", []):
		if pathInfo(p).get("parts", []).has(part):
			return p
	return null

# 道具ごとの、その社員のLv
static func toolLevels(s: Dictionary) -> Dictionary:
	var out := {}
	for p in s.people:
		for part in pathInfo(p).get("parts", []):
			out[part] = maxi(int(out.get(part, 1)), int(p.level))
	return out

static func partKnown(s: Dictionary, part: String) -> bool:
	if part == "":
		return true
	if part == "stairs":
		return s.get("dungeons", []).any(func(d): return floorsOf(d) > 1)
	for step in PART_STEPS:
		if step.parts.has(part):
			return truthy(s.unlocks.get(step.id))
	return pathPerson(s, part) != null

static func partUnlocked(s: Dictionary, part: String) -> bool:
	if not partKnown(s, part):
		return false
	var lic = partLicense(part)
	return lic == null or generalLicensed(s, lic)

# ===== 外の土地（最初は雲の下。称号が「魔界の開拓者」になると、会話 frontier のあとで開く＝ユーザーの決定 2026-12-26）=====
const FRONTIER_RANK := 4

# 先月の売上（店ごとのヴィータの獲得高 d.last.revenue の合計。自動プレイの記録に使う）
static func monthSales(s: Dictionary) -> float:
	var n := 0.0
	for d in s.get("dungeons", []):
		n += float(or0(d.get("last", {}).get("revenue")))
	return n

static func frontierReady(s: Dictionary) -> bool:
	return not truthy(s.map.get("open")) and int(s.lord.rank) >= FRONTIER_RANK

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

static func emptyRooms(floors := 1) -> Array:
	var g: Array = []
	g.resize(GRID_CELLS * floors)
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

# はじめの洞くつ（ミルカが見つけた1店目）：入口の近くの小部屋に宝箱、まん中の下に魔物の巣、右のおくにボス。
# 宝をボスの部屋へ動かすと、奥まで来る人が 24%→70% ほど、ヴィータが2倍ほどになる形（はじめの授業。2026-12-24 に測った）
static func starterRooms() -> Array:
	var g := emptyRooms()
	g[_at(0, 9)] = "entrance"
	_fill(g, 1, 9, 4, 9, "path"); _fill(g, 4, 6, 6, 8, "path"); g[_at(4, 6)] = "torch"; g[_at(5, 6)] = "treasure"
	_fill(g, 5, 9, 8, 9, "path"); _fill(g, 8, 10, 10, 12, "path"); g[_at(8, 10)] = "torch"; g[_at(9, 12)] = "lair"
	_fill(g, 9, 9, 11, 9, "path"); _fill(g, 12, 8, 14, 10, "path"); g[_at(12, 8)] = "torch"; g[_at(14, 9)] = "boss"
	return g

# ===== 1つめのダンジョンを、ミルカと掘る（ユーザー指示 2026-12-29）=====
# いまの段：dig（道）→ chest（宝箱）→ lair（魔物の巣）→ talk（ボスの会話 firstBoss）→ boss（ボスの部屋）→ ""（おわり）。
# 保存はしない。店の形・ボスがいるか・会話を見たか から決まるので、とちゅうで やめても続きから始まる。
# はじめから中ができている店（ボスつきで建つ。テストや自動プレイ）では、いつも ""
const LESSON_FREE := 60  # このマス数までは、掘るお金がかからない
const LESSON_LONG := 10  # 入口からこの歩数までのびたら、道はできた
static func lessonStep(s: Dictionary, d) -> String:
	var seen: Array = s.get("talksSeen", [])
	if d == null or not seen.has("built") or s.dungeons.size() != 1 or d.opened or int(d.operatingMonths) > 0 or truthy(s.outcome):
		return ""
	if seen.has("firstBoss"):
		return "" if d.bossId == null or roomStats(d).ok else "boss"
	if d.bossId != null:
		return ""
	var g := roomsOf(d)
	var far := 0
	var dist := {}
	var queue: Array = []
	if entranceOf(g) >= 0:
		queue = [entranceOf(g)]
		dist[queue[0]] = 0
	var a := roomArea(d)
	var open := func(i: int) -> bool: return i < g.size() and i % GRID_W < a.cols and (i / GRID_W) % GRID_H < a.rows and walkable(g[i])
	var k := 0
	while k < queue.size():
		for n in gridNear(queue[k], open):
			if not dist.has(n):
				dist[n] = dist[queue[k]] + 1
				far = maxi(far, dist[n])
				queue.append(n)
		k += 1
	if far < LESSON_LONG:
		return "dig"
	if not queue.any(func(i): return g[i] == "treasure"):
		return "chest"
	if not queue.any(func(i): return g[i] == "lair"):
		return "lair"
	return "talk"

# 1つめのダンジョンを掘りおわるまで（建ってすぐの会話 built のあいだも）は、月を進めない
static func lessonOn(s: Dictionary) -> bool:
	if s.dungeons.size() != 1:
		return false
	var d: Dictionary = s.dungeons[0]
	return lessonStep(s, d) != "" or (d.bossId == null and not d.opened and int(s.turn) == 1 and not s.talksSeen.has("built"))

# はじめの見本のうち、まだ掘っていないマス（方眼紙で光らせる）
static func lessonGuide(d: Dictionary) -> Array:
	var want := starterRooms()
	return range(GRID_CELLS).filter(func(i): return want[i] != "" and d.rooms[i] == "")

# 「おまかせ」：見本の形に掘る（ボスの部屋だけは、自分で決める）
static func lessonRooms(s: Dictionary, id) -> Dictionary:
	var d = find_dungeon(s, id)
	if not lessonStep(s, d) in ["dig", "chest", "lair"]:
		return {"ok": false, "message": "今は使えません。"}
	var g := starterRooms()
	g[g.find("boss")] = "path"
	d.rocks = d.rocks.filter(func(i): return g[int(i)] == "")
	d.rooms = g
	return {"ok": true, "message": "ミルカが 道を掘って、宝箱と 魔物の巣を 置きました。"}

# ===== はじめて中を直す（ユーザー指示 2026-12-30。G.mendOn のあいだ）=====
# 宝箱を動かすとよい所：入口からボスまでの道の3分の2より奥で、何もない床。奥の順
static func mendSpots(d: Dictionary) -> Array:
	var g := roomsOf(d)
	var from := entranceOf(g)
	var boss := g.find("boss")
	if from < 0 or boss < 0:
		return []
	var open := func(i: int) -> bool: return i < GRID_CELLS and walkable(g[i])
	var dist := {from: 0}
	var queue: Array = [from]
	var k := 0
	while k < queue.size():
		for n in gridNear(queue[k], open):
			if not dist.has(n):
				dist[n] = dist[queue[k]] + 1
				queue.append(n)
		k += 1
	var out: Array = queue.filter(func(i): return g[i] == "path" and dist[i] * 3 >= int(dist.get(boss, 0)) * 2)
	out.reverse()
	return out

# 手前にあって、動かすとよい宝箱
static func mendChests(d: Dictionary) -> Array:
	var g := roomsOf(d)
	var trial: Dictionary = d.duplicate()
	return range(mini(g.size(), GRID_CELLS)).filter(func(i):
		if g[i] != "treasure":
			return false
		trial.rooms = g.duplicate()
		for j in trial.rooms.size():
			if trial.rooms[j] == "treasure" and j != i:
				trial.rooms[j] = "path"
		var st := roomStats(trial)
		return st.treasureDist >= 0 and st.treasureDist * 3 < st.bossDist * 2)

# 「おまかせ」：手前の宝箱を、奥から順に置く
static func mendRooms(s: Dictionary, id) -> Dictionary:
	var d = find_dungeon(s, id)
	var n := 0
	if d != null:
		for c in mendChests(d):
			var spots := mendSpots(d)
			if spots.is_empty() or not moveRoom(s, id, c, spots[0]).ok:
				break
			n += 1
	return {"ok": n > 0, "message": "宝箱を 奥へ動かした。" if n else "今は動かせません。"}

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

# ===== 次の階（ユーザー指示 2026-12-24。ぜんぶで4つの階まで）=====
# 方眼紙 d.rooms の うしろに、階の数だけ足していく（番号 GRID_CELLS×階〜）。階段 stairs と、次の階の同じ場所の出口 landing が「となり」になる。
const FLOOR_MAX := 4
const BELOW_COST := 0.7  # 素材：いまの大きさを建てる額の、この割合
const BELOW_SIZE := 2  # この大きさ（中）から掘れる

static func floorsOf(d: Dictionary) -> int:
	return int(d.rooms.size()) / GRID_CELLS

# 階段なら次の階の出口、出口なら前の階の階段のマス（なければ -1）
static func stairMate(g: Array, i: int) -> int:
	if g.size() <= GRID_CELLS or i < 0:
		return -1
	if g[i] == "stairs" and i + GRID_CELLS < g.size() and g[i + GRID_CELLS] == "landing":
		return i + GRID_CELLS
	if g[i] == "landing" and i >= GRID_CELLS and g[i - GRID_CELLS] == "stairs":
		return i - GRID_CELLS
	return -1

# その階の階段のマス（なければ -1）
static func stairsOn(g: Array, floor_i: int) -> int:
	var i := g.find("stairs", floor_i * GRID_CELLS)
	return i if i >= 0 and i / GRID_CELLS == floor_i else -1

# 塔は上へ、ほかは下へのびる
static func floorName(d: Dictionary, floor_i: int) -> String:
	return "%s%d階" % ["" if d.kind in ["tower", "castle"] else "地下", floor_i + 1]

# 下の階を掘るのに要る素材（掘れないときは null）
static func belowQuote(d: Dictionary):
	if d.kind == "ruin" or int(d.size) < BELOW_SIZE or floorsOf(d) >= FLOOR_MAX:
		return null
	return maxi(20, int(js_round(constructionCost(d.terrain, d.size, d.kind) * BELOW_COST)))

static func digBelow(s: Dictionary, id) -> Dictionary:
	var d = find_dungeon(s, id)
	var cost = belowQuote(d) if d != null else null
	if locked(s) or d == null or cost == null:
		return {"ok": false, "message": "今は階を増やせません。"}
	if not generalLicensed(s, floorLicense()):
		return {"ok": false, "message": "階を増やすには、総務部に「%s」が要ります。" % LICENSES[floorLicense()].name}
	if s.material < cost:
		return {"ok": false, "message": "階を増やすには 素材%dが必要です。" % cost}
	s.material -= cost
	d.investedMaterials += cost
	var deep := floorsOf(d)  # これからできる階
	# （1つの階だけのころに置いた、つながらない階段は床にもどす）
	d.rooms = roomsOf(d).map(func(v): return "path" if v == "stairs" and deep == 1 else v) + emptyRooms()
	if dungeonKinds[d.kind].get("rocks", false):
		d.rocks = d.rocks + makeRocks(d, 0, deep)
	markRemodel(s)
	return {"ok": true, "message": "%sに%sができた。%sに階段を置こう。" % [d.name, floorName(d, deep), floorName(d, deep - 1)]}

static func insideArea(d: Dictionary) -> bool:
	var a := roomArea(d)
	for i in d.rooms.size():
		if d.rooms[i] != "" and not (i % GRID_W < a.cols and (i / GRID_W) % GRID_H < a.rows):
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
	if not (g is Array) or g.is_empty() or g.size() % GRID_CELLS != 0 or g.size() > GRID_CELLS * FLOOR_MAX:
		return false
	var entrances := 0
	var bosses := 0
	# 次の階から先に入口はない。階段は1つの階に1つで、かならず次の階の同じ場所の出口と組になる
	if g.find("entrance", GRID_CELLS) >= 0:
		return false
	var stairs_at := {}
	for i in g.size():
		if g[i] is String and g[i] == "stairs":
			if stairs_at.has(i / GRID_CELLS):
				return false
			stairs_at[i / GRID_CELLS] = true
		if g[i] is String and g[i] in ["stairs", "landing"] and stairMate(g, i) < 0 and not (g.size() == GRID_CELLS and g[i] == "stairs"):
			return false
	for v in g:
		if not (v is String) or (v != "" and not roomParts.has(v)):
			return false
		if v == "entrance":
			entrances += 1
		elif v == "boss":
			bosses += 1
	return entrances <= 1 and bosses <= 1

# mate：階段のま上・ま下のマス（stairMate。なければ -1）
static func gridNear(i: int, open: Callable, mate := -1) -> Array:
	var x := i % GRID_W
	var list: Array = []
	if x > 0:
		list.append(i - 1)
	if x < GRID_W - 1:
		list.append(i + 1)
	if i >= GRID_W:
		list.append(i - GRID_W)
	list.append(i + GRID_W)
	if mate >= 0:
		list.append(mate)
	return list.filter(open)

# 持ち場（魔物の巣・見張り）ごとの魔物の数 {マス:数}
# 魔物が分かれて入る持ち場
const POST_PARTS := ["lair", "guard", "ambush"]

static func postMonsters(d: Dictionary) -> Dictionary:
	var g := roomsOf(d)
	var a := roomArea(d)
	var open := func(i: int) -> bool: return i >= 0 and i < g.size() and i % GRID_W < a.cols and (i / GRID_W) % GRID_H < a.rows and g[i] != ""
	var start := entranceOf(g)
	var out := {}
	if start < 0 or not open.call(start):
		return out
	var seen := PackedByteArray()
	seen.resize(g.size())
	var q: Array = [start]
	seen[start] = 1
	var k := 0
	while k < q.size():
		for n in gridNear(q[k], open, stairMate(g, q[k])):
			if not seen[n]:
				seen[n] = 1
				q.append(n)
		k += 1
	var posts: Array = []
	for i in g.size():
		if seen[i] and POST_PARTS.has(g[i]):
			posts.append(i)
	var total := 0
	for v in d.get("garrison", {}).values():
		total += int(v)
	var n := posts.size()
	for i in n:
		out[posts[i]] = total / n + (1 if i < total % n else 0)
	return out

# 入口からの道のり（マス数）とつながりを調べる
# ===== 中を変えた効き目（docs/contest-plan.md の、最初の5分）=====
# 先月 営業した形 d.ranRooms（何か置いてあるマスだけ：{"マス": パーツ}）。まだ営業していない店は空
static func packRooms(g: Array) -> Dictionary:
	var out := {}
	for i in g.size():
		if g[i] != "":
			out[str(i)] = g[i]
	return out

static func unpackRooms(p: Dictionary, size: int) -> Array:
	var g: Array = []
	g.resize(size)
	g.fill("")
	for k in p:
		if int(k) < size:
			g[int(k)] = p[k]
	return g

static func validRanRooms(p) -> bool:
	return p is Dictionary and p.keys().all(func(k): return k is String and k.is_valid_int() and int(k) >= 0 and int(k) < GRID_CELLS * FLOOR_MAX and str(int(k)) == k and p[k] is String and p[k] != "" and roomParts.has(p[k]))

# 2つの形のちがいを「直したこと」に分ける（パーツごとに1つ、掘った・うめたで1つ）：[{"text": "宝箱を奥へ動かした", "part", "cells": [いまの場所], "back": {マス: 前のパーツ}}]
# back は、その直しだけを前にもどすときのマス。新しく掘った所に置いたパーツは、床にもどす（道は切らない）
static func roomChanges(was: Array, now: Array) -> Array:
	var gone := {}  # パーツ → なくなったマス
	var come := {}  # パーツ → ふえたマス
	var dug: Array = []
	var filled: Array = []
	for i in now.size():
		if was[i] == now[i]:
			continue
		if was[i] == "" and now[i] != "":
			dug.append(i)
		elif was[i] != "" and now[i] == "":
			filled.append(i)
		if not was[i] in ["", "path"]:
			gone.get_or_add(was[i], []).append(i)
		if not now[i] in ["", "path"]:
			come.get_or_add(now[i], []).append(i)
	var out: Array = []
	for part in roomParts:  # 順番は、いつもパーツの表の順
		if part == "path" or not (gone.has(part) or come.has(part)):
			continue
		var a: Array = gone.get(part, [])
		var b: Array = come.get(part, [])
		var back := {}
		for i in b:
			back[i] = was[i] if was[i] != "" else "path"
		for i in a:
			back[i] = part
		var name: String = String(roomParts[part].name).get_slice(" ", 0)
		var text := ""
		if a.size() and b.size() >= a.size():
			var gap := _mean_steps(now, b) - _mean_steps(was, a)
			text = "%sを%s" % [name, "奥へ動かした" if gap >= 2 else "手前へ動かした" if gap <= -2 else "動かした"]
		elif b.size() > a.size():
			text = "%sを%s足した" % [name, "%dつ" % b.size() if b.size() > 1 and b.size() < 10 else ""]
		else:
			text = "%sをへらした" % name
		out.append({"text": text, "part": part, "cells": b if b.size() else a, "back": back})
	# 掘っただけ・うめただけのマス（パーツを置いた所は、上にふくめる）
	var plain := dug.filter(func(i): return now[i] == "path") + filled.filter(func(i): return was[i] == "path")
	if plain.size():
		var back := {}
		for i in plain:
			back[i] = was[i]
		out.append({"text": "道の形を変えた" if dug.size() and filled.size() else "道を掘った" if dug.size() else "道をうめた", "part": "path", "cells": plain, "back": back})
	return out

# 入口からの歩数の平均（行けないマスは数えない）
static func _mean_steps(g: Array, cells: Array) -> float:
	var open := func(i: int) -> bool: return walkable(g[i])
	var from := entranceOf(g)
	if from < 0:
		return 0.0
	var far := {from: 0}
	var queue: Array = [from]
	var k := 0
	while k < queue.size():
		for n in gridNear(queue[k], open, stairMate(g, queue[k])):
			if not far.has(n):
				far[n] = far[queue[k]] + 1
				queue.append(n)
		k += 1
	var sum := 0.0
	var count := 0
	for i in cells:
		if far.has(i):
			sum += far[i]
			count += 1
	return sum / count if count else 0.0

# ボスの部屋：ボスから歩いて BOSS_SIDE 歩までのマス
const BOSS_SIDE := 2
static func bossSide(g: Array) -> Dictionary:
	var boss := g.find("boss")
	if boss < 0:
		return {}
	var open := func(i: int) -> bool: return walkable(g[i])
	var near := {boss: 0}
	var queue: Array = [boss]
	while queue.size():
		var i: int = queue.pop_front()
		if near[i] >= BOSS_SIDE:
			continue
		for n in gridNear(i, open):
			if n / GRID_CELLS == i / GRID_CELLS and not near.has(n):
				near[n] = near[i] + 1
				queue.append(n)
	return near

static func roomStats(d: Dictionary) -> Dictionary:
	var g := roomsOf(d)
	var a := roomArea(d)
	var cols: int = a.cols
	var rows: int = a.rows
	var open := func(i: int) -> bool: return i < g.size() and i % GRID_W < cols and (i / GRID_W) % GRID_H < rows and walkable(g[i])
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
		for n in gridNear(queue[k], open, stairMate(g, queue[k])):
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
			for n in gridNear(qk[kk], open, stairMate(g, qk[kk])):
				if not seen_k.has(n) and g[n] != "door":
					seen_k[n] = true
					qk.append(n)
			kk += 1
		key_ok = seen_k.keys().any(func(i): return g[i] == "key")
	var problem := ""
	if not in_area:
		problem = "入口を、いちばん外がわの マスに置こう"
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
		"lairs": count.call("lair"), "traps": count.call("trap"), "backtraps": count.call("backtrap"), "ambushes": count.call("ambush"), "guards": count.call("guard"), "secrets": count.call("secret"), "pits": count.call("pit"), "tunnels": tunnels, "benches": count.call("bench"), "decors": count.call("decor"), "signs": count.call("sign"),
		"doors": doors, "keys": keys, "branches": branches, "rooms": rooms_count, "cells": reach.size(), "dark": dark, "narrow": narrow, "stressPerStep": stress_per_step, "entranceWide": truthy(d.get("entranceWide", false))}

# 分かれ道でえらばれた理由（DungeonSim の wayWhy）を、多い順に2つまで「宝が見える道を20回・明るい道を8回」と書く（1人が何度もえらぶので、人数ではなく回数）
const WAY_NAMES := {"loot": "宝が見える道", "fight": "魔物のいる道", "safe": "魔物のいない道", "light": "明るい道", "dim": "暗い道", "rest": "休める道", "narrow": "細い道", "rumor": "ワナのうわさがない道"}
static func wayText(why: Dictionary) -> String:
	var ids: Array = WAY_NAMES.keys().filter(func(k): return int(why.get(k, 0)) > 0)
	var order: Array = WAY_NAMES.keys()
	ids.sort_custom(func(a, b): return why[a] > why[b] if why[a] != why[b] else order.find(a) < order.find(b))
	return "・".join(ids.slice(0, 2).map(func(k): return "%sを%d回" % [WAY_NAMES[k], why[k]]))

# マスごとのストレスと明るさ。入口とたいまつのまわり3マスが明るい
static func roomComfort(d: Dictionary) -> Dictionary:
	var g := roomsOf(d)
	var a := roomArea(d)
	var cols: int = a.cols
	var rows: int = a.rows
	var inside := func(i: int) -> bool: return i % GRID_W < cols and (i / GRID_W) % GRID_H < rows
	var lit: Array = []
	lit.resize(g.size())
	lit.fill(false)
	var kind: Dictionary = dungeonKinds.get(d.get("kind", ""), {})
	if kind.get("lit", false):
		lit.fill(true)
	else:
		for i in g.size():
			if (g[i] in ["torch", "entrance", "fadelight"]) and inside.call(i):
				_spread(lit, i, LIGHT_RANGE, cols, rows, true)
	# 帰りに消えるあかり：ほかの火がとどかない所は、帰りに暗くなる（塔の魔法のあかりも消える）
	var fade: Array = []
	if g.has("fadelight"):
		fade.resize(g.size())
		fade.fill(false)
		for part in ["fadelight", "torch", "entrance"]:
			for i in g.size():
				if g[i] == part and inside.call(i):
					_spread(fade, i, LIGHT_RANGE, cols, rows, part == "fadelight")
	var open := func(i: int) -> bool: return i >= 0 and i < g.size() and inside.call(i) and walkable(g[i])
	var block := PackedByteArray()
	block.resize(g.size())
	for y in range(0, g.size() / GRID_W):
		for x in range(0, cols - 1):
			var i := y * GRID_W + x
			if y % GRID_H < rows - 1 and open.call(i) and open.call(i + 1) and open.call(i + GRID_W) and open.call(i + GRID_W + 1):
				block[i] = 1; block[i + 1] = 1; block[i + GRID_W] = 1; block[i + GRID_W + 1] = 1
	var noisy := _around(g, ["lair", "guard"], cols, rows)
	var water := _around(g, ["spring"], cols, rows)
	var decor := _around(g, ["decor"], cols, rows)
	var easy: Array = []
	easy.resize(g.size())
	easy.fill(false)
	var blind: Array = []
	blind.resize(g.size())
	blind.fill(false)
	var factors := {"wide": 0, "thin": 0, "cramped": 0, "corners": 0, "noisy": 0, "calm": 0}
	var stress: Array = []
	stress.resize(g.size())
	for i in g.size():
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
		elif not block[i] and (v in ["torch", "treasure", "fadelight"]):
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
	return {"stress": stress, "lit": lit, "fade": fade, "easy": easy, "blind": blind, "factors": factors,
		"entranceStress": 0 if wide else NARROW_ENTRANCE_STRESS, "visitorFactor": 1 if wide else NARROW_ENTRANCE_VISITORS,
		"joyFactor": LUXURY_JOY if kind.get("luxury", false) else 1}

static func _spread(m, i: int, range_: int, cols: int, rows: int, value) -> void:
	var x0 := i % GRID_W
	var y0 := i / GRID_W
	var top := y0 / GRID_H * GRID_H  # この階のいちばん上の行
	for y in range(y0 - range_, y0 + range_ + 1):
		for x in range(x0 - range_, x0 + range_ + 1):
			if x >= 0 and y >= top and x < cols and y < top + rows and absi(x - x0) + absi(y - y0) <= range_:
				m[y * GRID_W + x] = value

static func _around(g: Array, parts: Array, cols: int, rows: int) -> PackedByteArray:
	var m := PackedByteArray()
	m.resize(g.size())
	for i in g.size():
		if parts.has(g[i]) and i % GRID_W < cols and (i / GRID_W) % GRID_H < rows:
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

# ----- ワナの種類（職業をねらうワナ。ユーザー指示。数は仮） -----
# d.trapKinds＝{"マスの番号": 種類}。書いてないワナは矢のワナ（みんなに同じ）。ワナでないマスの記録は使わない。
# job＝ねらう職業、hit＝その職業へのきず、other＝ほかの人へのきず、noSpot＝その職業の「見ぬく力」がきかない
# venom＝毒の歩数（DungeonSim の VENOM_*。僧侶には きかない）
# numb＝しびれる歩数（DungeonSim の NUMB_FIGHT）。needs＝要る資格が2つ以上のとき（LICENSES の kinds のかわり）
# weaken＝かかったその職業の強さ（pressure）に、そのあとずっと掛ける（1回だけ）。魔封じは、けがで逃げ帰らせず、戦いで倒れやすくする
const TRAP_KINDS := {
	"arrow": {"name": "矢のワナ", "job": "", "hit": 1.0, "other": 1.0, "hint": "だれにでも同じように きく"},
	"poison": {"name": "毒のワナ", "job": "", "hit": 0.5, "other": 0.5, "venom": 30, "hint": "きずは半分。そのあと30歩、歩くたびに体力が減る。毒だけでは倒れない。長い道の手前に"},
	"numb": {"name": "しびれ薬", "job": "", "hit": 0.5, "other": 0.5, "numb": 6, "needs": ["herbalist", "poisonB"], "hint": "きずは半分。6歩のあいだ足がしびれ、近くの 魔物とかならず戦い、いつもより弱い。巣の手前に"},
	"ancient": {"name": "古代のワナ", "job": "", "hit": 1.2, "other": 1.2, "noSpot": true, "find": "trap", "hint": "だれにでもよくきき、シーフにも見ぬけない。古い遺跡の探索で図面を見つけると置ける"},
	"weight": {"name": "重りの床", "job": "warrior", "hit": 2.0, "other": 0.6, "hint": "重いよろいの戦士に よくきく"},
	"seal": {"name": "魔封じの床", "job": "mage", "hit": 1.0, "other": 0.6, "weaken": 0.6, "hint": "魔法使いの呪文を封じ、そのあとの戦いで弱くする"},
	"curse": {"name": "呪いの札", "job": "priest", "hit": 2.0, "other": 0.6, "hint": "僧侶に よくきく"},
	"double": {"name": "二重のワナ", "job": "thief", "hit": 1.5, "other": 0.8, "noSpot": true, "hint": "シーフにも見ぬかれにくく、よくきく"},
}
const TRAP_BASE := "arrow"  # 記録に書かない、ふつうのワナ
const TRAP_KIND_IDS := ["arrow", "weight", "double", "poison", "seal", "curse", "numb", "ancient"]

static func trapKindAt(d: Dictionary, index: int) -> String:
	var k = d.get("trapKinds", {}).get(str(index)) if d.get("trapKinds") is Dictionary else null
	return str(k) if TRAP_KINDS.has(k) and d.rooms[index] == "trap" else TRAP_BASE

# シミュレーションへわたす形（ワナのマスで、矢のワナでないものだけ）
static func trapKindsOf(d: Dictionary) -> Dictionary:
	var out := {}
	var tk = d.get("trapKinds")
	if not (tk is Dictionary):
		return out
	for key in tk:
		var i := int(key)
		if str(i) == str(key) and i >= 0 and i < d.rooms.size() and d.rooms[i] == "trap" and TRAP_KINDS.has(tk[key]) and tk[key] != TRAP_BASE:
			out[str(i)] = tk[key]
	return out

static func validTrapKinds(tk) -> bool:
	if not (tk is Dictionary) or tk.size() > GRID_CELLS * FLOOR_MAX:
		return false
	for key in tk:
		if not (key is String) or not key.is_valid_int() or str(int(key)) != key or int(key) < 0 or int(key) >= GRID_CELLS * FLOOR_MAX or not TRAP_KINDS.has(tk[key]) or tk[key] == TRAP_BASE:
			return false
	return true

# ワナの記録を、ワナのあるマスだけにする（置きかえ・うめる・おてほんのあと）
static func pruneTrapKinds(d: Dictionary) -> void:
	d.trapKinds = trapKindsOf(d)

static func roomDanger(d: Dictionary) -> Dictionary:
	var st := roomStats(d)
	var f: Dictionary = roomComfort(d).factors
	var parts := [
		{"id": "narrow", "label": "せまい道", "max": 25, "points": int(js_round(minf(1, float(st.narrow) / (st.cells - 1) / NARROW_FULL) * 25)) if st.cells > 1 else 0},
		{"id": "blind", "label": "死角（まがり角）", "max": 20, "points": mini(20, f.corners * 2)},
		{"id": "dark", "label": "暗さ", "max": 20, "points": int(js_round(float(st.dark) / st.cells * 20)) if st.cells else 0},
		{"id": "traps", "label": "ワナ・落とし穴", "max": 20, "points": mini(20, int(js_round(((st.traps + st.backtraps) * trapChance(d, "trap") + st.pits * trapChance(d, "pit")) * 4)))},
		{"id": "monsters", "label": "魔物の巣・見張り", "max": 15, "points": mini(15, (st.lairs + st.guards + st.ambushes) * 3)},
	]
	var score := 0
	for p in parts:
		score += p.points
	var level_bonus := 0
	for v in DANGER_STEPS:
		if score >= v:
			level_bonus += 1
	var label := "とても難しい" if score >= DANGER_STEPS[1] else "難しい" if score >= DANGER_STEPS[0] else "ふつう" if score >= 35 else "やさしい"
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
	var open := func(i: int) -> bool: return i >= 0 and i < g.size() and i % GRID_W < a.cols and (i / GRID_W) % GRID_H < a.rows and walkable(g[i])
	var from := func(start: int) -> PackedInt32Array:
		var dist := PackedInt32Array()
		dist.resize(g.size())
		dist.fill(-1)
		if start < 0 or not open.call(start):
			return dist
		var q: Array = [start]
		dist[start] = 0
		var k := 0
		while k < q.size():
			for n in gridNear(q[k], open, stairMate(g, q[k])):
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
	for i in g.size():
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
	var open := func(i: int) -> bool: return i >= 0 and i < g.size() and i % GRID_W < cols and (i / GRID_W) % GRID_H < rows and walkable(g[i])
	var reach: Array = []
	var seen := PackedByteArray()
	seen.resize(g.size() + GRID_W + 1)
	var q: Array = [stats.entrance]
	seen[stats.entrance] = 1
	var k := 0
	while k < q.size():
		reach.append(q[k])
		for n in gridNear(q[k], open, stairMate(g, q[k])):
			if not seen[n]:
				seen[n] = 1
				q.append(n)
		k += 1
	var parent := PackedInt32Array()
	parent.resize(g.size())
	for i in g.size():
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
	for f in g.size() / GRID_CELLS - 1:
		var landing := stairMate(g, stairsOn(g, f))
		if landing >= 0 and seen[landing]:
			edges["stairs%d" % f] = true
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
		tips.append("ボスの部屋の手前に回復の泉を置くと、形の評価が大きく上がる")
	if loops < t.loops:
		tips.append("バイパス（ぐるっと回れる道）をもう少し増やそう" if loops else "ぐるっと回れる道（バイパス）を作ると 形の評価アップ")
	if stats.chests < t.chests:
		tips.append("宝箱を増やすと 形の評価アップ")
	if lit < 0.7:
		tips.append("たいまつで明るくしよう")
	if room_share < 0.3:
		tips.append("細い道ばかり。床を2マス幅に 広げて 部屋を作ろう")
	if room_share > 0.75:
		tips.append("広い所ばかり。1マス幅の細い 道でつなごう")
	if longest > t.corridor:
		tips.append("長すぎる細い道がある（%dマス）。とちゅうを2マス幅に 広げて 部屋を作ろう" % longest)
	if biggest > BIG_ROOM:
		tips.append("広すぎる部屋がある（%dマス）。分けよう" % biggest)
	return {"score": score, "stars": stars, "parts": parts, "tips": tips, "care": care, "loops": loops, "chests": stats.chests, "longest": longest, "biggest": biggest, "lit": lit, "roomShare": room_share, "visitorFactor": js_round((0.8 + 0.4 * score / 100.0) * 100) / 100}

# ===== 方眼紙を変える操作（状態 s を書きかえ、{ok, message} を返す） =====
static func widenEntrance(s: Dictionary, id) -> Dictionary:
	var d = find_dungeon(s, id)
	if locked(s) or d == null:
		return {"ok": false, "message": "今は入口を 広げられません。"}
	if truthy(d.entranceWide):
		return {"ok": false, "message": "入口はもう 広くなっています。"}
	if s.material < ENTRANCE_COST:
		return {"ok": false, "message": "入口を広げるには 素材%dが必要です。" % ENTRANCE_COST}
	s.material -= ENTRANCE_COST
	d.entranceWide = true
	return {"ok": true, "message": "%sの入口を広げた。入りやすくなり、来る人が少し増えます。" % d.name}

static func resetRooms(s: Dictionary, id) -> Dictionary:
	var d = find_dungeon(s, id)
	if locked(s) or d == null:
		return {"ok": false, "message": "今はダンジョンの中を 変えられません。"}
	if d.kind == "ruin":
		return {"ok": false, "message": "廃墟の形は 変えられません。"}
	d.rooms = emptyRooms(floorsOf(d))
	d.trapKinds = {}
	return {"ok": true, "message": "%sの中を真っ黒な 方眼紙にもどした。" % d.name}


const TEMPLATE_NAMES := {"simple": "一本道のおてほん", "loop": "バイパスつきおてほん"}

static func templateRooms(s: Dictionary, id, which := "loop") -> Dictionary:
	var d = find_dungeon(s, id)
	if locked(s) or d == null or not TEMPLATE_NAMES.has(which):
		return {"ok": false, "message": "今はダンジョンの中を 変えられません。"}
	if d.kind == "ruin":
		return {"ok": false, "message": "廃墟の形は 変えられません。"}
	var cost := SIMPLE_TEMPLATE_COST if which == "simple" else TEMPLATE_COST
	var g := simpleRooms() if which == "simple" else defaultRooms()
	var cells := digCount(d.rooms, g)
	var free := mini(cells, freeDigs(s, d))
	var dig := (cells - free) * DIG_COST
	if s.material < cost:
		return {"ok": false, "message": "%sには素材%dが必要です。" % [TEMPLATE_NAMES[which], cost]}
	if s.maka < dig:
		return {"ok": false, "message": "%sには、掘るお金が %d魔貨いります（1マス%d魔貨）。" % [TEMPLATE_NAMES[which], dig, DIG_COST]}
	markRemodel(s)
	s.material -= cost
	s.maka -= dig
	_useDigs(s, d, free)
	# おてほんは はじめの階だけ。次の階から先はそのまま（ボスは はじめの階へ。はじめの階の階段がなくなるので、その出口は床になる）
	var lower: Array = roomsOf(d).slice(GRID_CELLS).map(func(v): return "path" if v == "boss" else v)
	if lower.has("landing"):
		lower[lower.find("landing")] = "path" if lower.find("landing") < GRID_CELLS else "landing"
	d.rooms = g.map(func(v): return "path" if v != "" and not partUnlocked(s, v) else v) + lower
	d.trapKinds = {}
	return {"ok": true, "dig": dig, "message": "%sを%sの形にした（%d魔貨）。宝箱は、あとで奥へ動かそう" % [d.name, TEMPLATE_NAMES[which], dig]}

# ゴーレムのいる店で、今月 あと何マス ただで掘れるか（d.golem＝{turn, n}：その月に ただで掘った数）
static func freeDigs(s: Dictionary, d: Dictionary) -> int:
	if lessonStep(s, d) != "":
		return maxi(0, LESSON_FREE - d.rooms.filter(func(v): return v != "").size())
	var h = load("res://scripts/core/company_staff.gd")
	if h.raceHelper(s, d, "ゴーレム") == null:
		return 0
	return maxi(0, int(h.GOLEM_DIG) - (int(d.golem.n) if int(d.golem.turn) == int(s.turn) else 0))

static func _useDigs(s: Dictionary, d: Dictionary, n: int) -> void:
	if lessonStep(s, d) != "":
		return
	if n == 0 or n < 0 and int(d.golem.turn) != int(s.turn):
		return
	d.golem = {"turn": int(s.turn), "n": maxi(0, (int(d.golem.n) if int(d.golem.turn) == int(s.turn) else 0) + n)}

static func validGolem(s: Dictionary, g) -> bool:
	return g is Dictionary and g.size() == 2 and is_int(g.get("turn")) and g.turn >= 0 and g.turn <= s.turn and is_int(g.get("n")) and g.n >= 0 and g.n <= 10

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


static func torchLimit(d: Dictionary) -> int:
	var sz := int(d.get("size", 1))
	return 8 if sz <= 1 else (14 if sz == 2 else 20)

static func torchCount(d: Dictionary) -> int:
	var n := 0
	for v in roomsOf(d):
		if v == "torch" or v == "fadelight":
			n += 1
	return n

# 1マスにパーツを置く（""で岩にもどす）。ボスと入口は1つだけなので、置き直すと前の場所は床になる
# kind：ワナを置くときの種類（TRAP_KINDS。同じマスのワナに置くと、種類だけ かわる・素材はいらない）
# そこに置けないわけ（置けるなら空の文）。形は変えない。中を作る画面は、押す前にこれで見せる
static func placeProblem(s: Dictionary, id, index, part: String, kind := TRAP_BASE) -> String:
	var d = find_dungeon(s, id)
	if locked(s) or d == null:
		return "今はダンジョンの中を 変えられません。"
	var a := roomArea(d)
	if not is_int(index) or index < 0 or index >= d.rooms.size() or int(index) % GRID_W >= a.cols or (int(index) / GRID_W) % GRID_H >= a.rows:
		return "そこはまだ掘れません。ダンジョンを 大きくすると 使えます。"
	index = int(index)
	if part != "" and not roomParts.has(part):
		return "そのパーツはありません。"
	if part == "landing":
		return "階段の出口は、階段を置くと しぜんにできます。"
	if not partUnlocked(s, part):
		return "%sは、まだ使えません。" % roomParts[part].name
	if not TRAP_KINDS.has(kind):
		return "そのワナの 種類はありません。"
	var g: Array = roomsOf(d)
	if part == "trap" and not trapKindOpen(s, kind) and not (g[index] == "trap" and trapKindAt(d, index) == kind):
		return "%sは、%s置けます。" % [TRAP_KINDS[kind].name, trapKindWhy(kind)]
	if g[index] == part:
		return ""
	if part == "stairs" and floorsOf(d) < 2:
		return "階段は、階を増やすと置けます。"
	var here: int = index / GRID_CELLS
	if g[index] == "landing":
		return "ここは階段の出口。%sの階段を動かすと、いっしょに動きます。" % floorName(d, here - 1)
	if part == "stairs" and here == floorsOf(d) - 1:
		return "ここは最後の階。階段は%sに置こう。" % floorName(d, here - 1)
	if part == "stairs" and g[index + GRID_CELLS] in ["boss", "stairs"]:
		return "%sの同じ場所に %sがあります。よけて置こう。" % [floorName(d, here + 1), "ボスの部屋" if g[index + GRID_CELLS] == "boss" else "次の階段"]
	if part in ["torch", "fadelight"] and not (g[index] in ["torch", "fadelight"]) and torchCount(d) >= torchLimit(d):
		return "あかりは 最大%d本までです（油代がかさみ、魔物やワナも 避けられやすくなります）。" % torchLimit(d)
	if part != "" and roomParts[part].has("limit") and g.count(part) >= int(roomParts[part].limit):
		return "%sは、1つのダンジョンに%dつまでです。" % [roomParts[part].name, int(roomParts[part].limit)]
	if d.rocks.has(index) or d.rocks.has(float(index)):
		return "かたい岩が あって掘れません。よけて掘ろう。"
	if d.kind == "ruin" and (g[index] == "" or part == ""):
		return "廃墟の壁はこわせず、新しく掘ることも できません。床の上の内装だけ 変えられます。"
	if g[index] == "entrance":
		return "入口は消せません。別のふちに入口を置くと、そこへ動きます。"
	if part == "entrance" and not onEdge(index, a.cols, a.rows):
		return "入口は、使える広さの いちばん外側の マスに置こう。"
	var gone := homeProblem(g, index, part)
	if gone != "":
		return gone
	var cost: int = roomParts[part].cost if part != "" else 0
	if s.material < cost:
		return "%sには素材%dが必要です。" % [roomParts[part].name, cost]
	if g[index] == "" and part != "" and s.maka < DIG_COST and freeDigs(s, d) <= 0:
		return "掘るには、1マス%d魔貨いります。お金が足りません。" % DIG_COST
	return ""

# 一方通行の扉のある形で、入口から行けるのに入口へもどれないマスの数（隠し扉・鍵の扉は、通れない人もいるので、ない場合も見る）
static func strandedCells(g: Array) -> int:
	var worst := 0
	for shut in [[], ["secret", "door"]]:
		var ok := func(i: int) -> bool: return i >= 0 and i < g.size() and walkable(g[i]) and not shut.has(g[i])
		var seen: Array = [{}, {}]  # 入口から行けるマス・入口へもどれるマス
		var start := entranceOf(g)
		if start < 0:
			return 0
		for back in 2:
			var q: Array = [start]
			seen[back][start] = true
			var k := 0
			while k < q.size():
				var c: int = q[k]
				k += 1
				for n in gridNear(c, ok, stairMate(g, c)):
					var a: int = n if back else c  # a から b へ歩く
					var b: int = c if back else n
					if not seen[back].has(n) and Flow.ONEWAY.get(g[a], 0) != a - b and Flow.ONEWAY.get(g[b], 0) != a - b:
						seen[back][n] = true
						q.append(n)
		worst = maxi(worst, seen[0].keys().filter(func(c): return not seen[1].has(c)).size())
	return worst

# 一方通行の扉のせいで、入った人が帰れなくなる置き方なら、そのわけ
static func homeProblem(g: Array, index: int, part: String) -> String:
	var gates: Array = Flow.GATES.keys()
	if not gates.has(part) and not g.any(func(v): return gates.has(v)):
		return ""
	var after := g.duplicate()
	if part == "entrance" and entranceOf(g) >= 0:
		after[entranceOf(g)] = "path"
	after[index] = part
	var bad := strandedCells(after)
	if bad == 0 or bad <= strandedCells(g):
		return ""
	if gates.has(part):
		return "ここに置くと、入った人が帰れません。先に、奥から 入口へもどる 別の道を掘ろう。"
	return "一方通行の扉があるので、ここを変えると、入った人が 帰れなくなります。"

static func placeRoom(s: Dictionary, id, index, part: String, kind := TRAP_BASE) -> Dictionary:
	var problem := placeProblem(s, id, index, part, kind)
	if problem != "":
		return {"ok": false, "message": problem}
	var d: Dictionary = find_dungeon(s, id)
	index = int(index)
	var g: Array = roomsOf(d).duplicate()
	if g[index] == part and part == "trap" and trapKindAt(d, index) != kind:
		_set_trap_kind(d, index, kind)
		markRemodel(s)
		return {"ok": true, "changed": true, "dig": 0, "message": "%sのワナを%sにした。" % [d.name, TRAP_KINDS[kind].name]}
	if g[index] == part:
		return {"ok": true, "changed": false, "message": ""}
	var cost: int = roomParts[part].cost if part != "" else 0
	var free := 1 if g[index] == "" and part != "" and freeDigs(s, d) > 0 else 0
	var dig: int = DIG_COST if g[index] == "" and part != "" and not free else 0
	# 階段は1つの階に1つ。なくす・動かすと、次の階の出口も床にもどる
	for i in ([index, stairsOn(g, index / GRID_CELLS)] if part == "stairs" else [index]):
		if stairMate(g, i) > i:
			g[i + GRID_CELLS] = "path"
			g[i] = "path"
	if part != "" and part != "stairs" and roomParts[part].get("only", false):
		for i in g.size():
			if g[i] == part:
				g[i] = "path"
	g[index] = part
	if part == "stairs":
		g[index + GRID_CELLS] = "landing"
		d.rocks = d.rocks.filter(func(i): return int(i) != index + GRID_CELLS)
	s.material -= cost
	s.maka -= dig
	_useDigs(s, d, free)
	d.rooms = g
	pruneTrapKinds(d)
	if part == "trap":
		_set_trap_kind(d, index, kind)
	markRemodel(s)
	return {"ok": true, "changed": true, "dig": dig, "message": ("%sに%sを置いた。" % [d.name, roomParts[part].name]) if part != "" else ("%sのマスを岩にもどした。" % d.name)}

# 置いた物を、べつの床へ動かす（ただ。ユーザー指示 2026-12-29）。入口と階段は、置き直すと動くので ここでは動かさない
static func canMove(d: Dictionary, from) -> bool:
	return is_int(from) and from >= 0 and from < d.rooms.size() and not (d.rooms[int(from)] in ["", "path", "entrance", "stairs", "landing"])

static func moveProblem(s: Dictionary, id, from, to) -> String:
	var d = find_dungeon(s, id)
	if locked(s) or d == null:
		return "今はダンジョンの中を 変えられません。"
	if not canMove(d, from):
		return "動かしたい物を 押してください。"
	if not is_int(to) or to < 0 or to >= d.rooms.size() or d.rooms[int(to)] != "path":
		return "何もない床の上に 動かせます。"
	return ""

static func moveRoom(s: Dictionary, id, from, to) -> Dictionary:
	var problem := moveProblem(s, id, from, to)
	if problem != "":
		return {"ok": false, "message": problem}
	var d: Dictionary = find_dungeon(s, id)
	var g: Array = roomsOf(d).duplicate()
	var part: String = g[int(from)]
	var kind := trapKindAt(d, int(from))
	g[int(to)] = part
	g[int(from)] = "path"
	d.rooms = g
	pruneTrapKinds(d)
	if part == "trap":
		_set_trap_kind(d, int(to), kind)
	markRemodel(s)
	return {"ok": true, "message": "%sを動かした。" % roomParts[part].name}

static func _set_trap_kind(d: Dictionary, index: int, kind: String) -> void:
	if not (d.get("trapKinds") is Dictionary):
		d.trapKinds = {}
	if kind == TRAP_BASE:
		d.trapKinds.erase(str(index))
	else:
		d.trapKinds[str(index)] = kind

# 「元にもどす」：ひとつ前の形にもどし、そのとき使った素材を返す（kinds：そのときのワナの種類）
static func undoRooms(s: Dictionary, id, rooms, refund, money = 0, kinds = null) -> Dictionary:
	var d = find_dungeon(s, id)
	if locked(s) or d == null:
		return {"ok": false, "message": "今はダンジョンの中を 変えられません。"}
	if (kinds != null and not validTrapKinds(kinds)) or not validRooms(rooms) or rooms.size() != d.rooms.size() or not is_int(refund) or refund < 0 or refund > 9999 or not is_int(money) or money < 0 or money > digCount(rooms, d.rooms) * DIG_COST:
		return {"ok": false, "message": "もどせませんでした。"}
	var trial: Dictionary = d.duplicate()
	trial.rooms = rooms
	if not insideArea(trial) or d.rocks.any(func(i): return rooms[int(i)] != ""):
		return {"ok": false, "message": "もどせませんでした。"}
	if d.kind == "ruin":
		for i in rooms.size():
			if (rooms[i] != "") != (d.rooms[i] != ""):
				return {"ok": false, "message": "もどせませんでした。"}
	_useDigs(s, d, int(money) / DIG_COST - digCount(rooms, d.rooms))  # ただで掘った分も、もとにもどす
	d.rooms = rooms.duplicate()
	if kinds != null:
		d.trapKinds = kinds.duplicate()
	pruneTrapKinds(d)
	s.material += int(refund)
	s.maka += int(money)
	var back: Array = []
	if refund:
		back.append("素材%d" % refund)
	if money:
		back.append("%d魔貨" % money)
	return {"ok": true, "message": ("%sをひとつ前の 形にもどした（%sがもどった）。" % [d.name, "と".join(back)]) if back else ("%sをひとつ前の 形にもどした。" % d.name)}
