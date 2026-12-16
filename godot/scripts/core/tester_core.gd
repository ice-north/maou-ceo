extends RefCounted
# ダンジョンのテスター（dungeon-tester.js の、画面のない部分の書き写し）。
# 物語・経営・セーブをとばして「中を作る」と「1か月うごかす」だけを試せる会社を作る。
# ゲームのセーブには何も書かない（G.saveReady を false にする）。テスト中のダンジョンは TESTER_KEY（セーブとは別）に残す。

const G = preload("res://scripts/core/game_core.gd")
const Core = preload("res://scripts/core/company_core.gd")
const Sim = preload("res://scripts/dungeon_sim.gd")
const M = preload("res://scripts/core/js_math.gd")
const Story = preload("res://scripts/story/story.gd")

const TESTER_KEY := "demon-ceo-dungeon-tester"
const TESTER_RACES := ["大スライム", "ゴブリン", "鬼族", "死霊族", "竜族"]
const TESTER_VISITORS := [0, 10, 20, 40, 80]  # 0＝ゲームと同じ計算
const TESTER_LEVELS := [0, 1, 2, 3, 4, 5, 6, 8, 10]  # 0＝ゲームと同じ計算
const TESTER_ISSUES := {"defeated": "倒れすぎ", "stressed": "ストレスで帰った", "bored": "ものたりなくて帰った", "deadEnd": "行き止まりでがっかり", "trap": "ワナ・落とし穴にかかった", "bossDown": "ボスがたおされた", "unseen": "だれも来なかった"}

static var tester := {"level": 0, "theme": "auto", "visitors": 0, "run": 0, "result": null, "months": 3}

static func testerDungeon() -> Dictionary:
	return G.state.dungeons[0]

static func testerBoss() -> Dictionary:
	return G.state.people[0]

# テスターを始める：会社を作り、前に残したダンジョンがあれば読みこむ
static func testerStart() -> void:
	G.saveReady = false  # ゲームのセーブは使わない
	tester = {"level": 0, "theme": "auto", "visitors": 0, "run": 0, "result": null, "months": 3}
	testerSync()
	testerCompany()
	testerBuild("cave", 1)
	var raw = G._storage().get_item(TESTER_KEY)
	if raw is PackedByteArray and raw.size() >= 4:
		testerImport(bytes_to_var(raw))
	G.prepareCompany()

# テスターを終える：差しかえを元にもどす
static func testerStop() -> void:
	G.testerLevel = 0
	G.testerTheme = "auto"

# えらんだ冒険者のLvとお題を、ゲームの計算にわたす（0・auto はゲームと同じ）
static func testerSync() -> void:
	G.testerLevel = int(tester.level)
	G.testerTheme = str(tester.theme)

# 物語をとばし、すべてのパーツ・資格・しかけを使える会社にする
static func testerCompany() -> void:
	G.state = G.initialState(7)
	var s: Dictionary = G.state
	s.introSeen = true
	for t in Story.talks():
		if not s.talksSeen.has(t.id):
			s.talksSeen.append(t.id)
	for id in Story.RANK_TALKS:
		if not s.talksSeen.has(id):
			s.talksSeen.append(id)
	for st in Core.PART_STEPS:
		s.unlocks[st.id] = 1
	# 資格は1人1つなので、総務部の資格を全部そろえる係を（資格ごとに）置く
	var general: Array = []
	for lic in Core.generalLicenseTops():
		var clerk := {"id": "person-%d" % int(s.nextId), "name": "係", "race": "ゴブリン", "level": 1, "xp": 0, "injury": 0, "absence": 0, "wage": 0,
			"stats": {"str": 5, "wis": 5, "cha": 5, "dex": 5, "agi": 5}, "licenses": [lic], "examTurn": 0, "likes": "boss"}
		s.nextId += 1
		s.people.append(clerk)
		general.append(clerk.id)
	s.general = general
	testerRefill()
	if s.get("tutorial") is Dictionary:
		for k in s.tutorial:
			if s.tutorial[k] is bool:
				s.tutorial[k] = true

# 魔貨と素材は使いほうだい
static func testerRefill() -> void:
	G.state.maka = 99999
	G.state.material = 99999

# 街から行けて、冒険者が来る場所をさがす
static func testerSpot() -> Dictionary:
	var city: Dictionary = G.state.map.cities[0]
	var r := 40
	while r <= 240:
		for a in 12:
			var x: float = G.js_round(city.x + M.js_cos(a / 12.0 * PI * 2) * r)
			var y: float = G.js_round(city.y + M.js_sin(a / 12.0 * PI * 2) * r)
			if G.terrainAt(x, y) != "sea" and G.cityAccess(x, y) != null:
				return {"x": int(x), "y": int(y)}
		r += 20
	return {"x": city.x, "y": city.y}

# 新しいダンジョン（作り方・大きさ）。ボス・魔物・宝は前のままうつす
static func testerBuild(kind: String, size: int) -> void:
	var s: Dictionary = G.state
	var old = s.dungeons[0] if s.dungeons.size() else null
	var spot := testerSpot()
	var ruin = s.map.ruins[0] if kind == "ruin" else null
	var chest: Dictionary
	if old != null:
		chest = old.chest.duplicate()
	else:
		chest = Core.emptyChest()
		chest.coins = 10
		chest.potion = 4
	var d: Dictionary = G.newDungeon({
		"id": "dungeon-test", "name": "テストダンジョン", "x": spot.x, "y": spot.y, "terrain": G.terrainAt(spot.x, spot.y),
		"size": int(ruin.size) if ruin != null else size, "kind": kind, "ruinId": ruin.id if ruin != null else null, "investedMaterials": 0,
		"rooms": Core.ruinRooms() if ruin != null else Core.emptyRooms(),
		"bossId": testerBoss().id, "opened": true, "awareness": 70, "operatingMonths": int(tester.months),
		"garrison": old.garrison.duplicate() if old != null else {"slime:lv1": 10},
		"chest": chest,
	})
	if Core.truthy(Core.dungeonKinds[kind].get("rocks")):
		d.rocks = Core.makeRocks(d)
	s.dungeons = [d]
	tester.result = null

static func testerSave() -> void:
	G._storage().set_item(TESTER_KEY, var_to_bytes(testerExport()))

static func testerExport() -> Dictionary:
	var d := testerDungeon()
	var b := testerBoss()
	var rooms: Array = []
	for i in d.rooms.size():
		if d.rooms[i] != "":
			rooms.append([i, d.rooms[i]])
	return {"kind": d.kind, "size": int(d.size), "rooms": rooms, "rocks": d.rocks.duplicate(), "entranceWide": Core.truthy(d.entranceWide), "garrison": d.garrison.duplicate(), "chest": d.chest.duplicate(),
		"boss": {"race": b.race, "level": int(b.level)}, "forge": G.state.forge.duplicate(), "months": int(tester.months)}

# 文字にして書き出す・文字から読みこむ（JSON）
static func testerExportText() -> String:
	return JSON.stringify(testerExport())

static func testerImportText(text: String) -> bool:
	var json := JSON.new()
	if json.parse(text) != OK:
		return false
	return testerImport(json.data)

# 整数ならその数、ちがえば null（JSON から読んだ数は小数になっているので）
static func _whole(v):
	if v is int:
		return v
	if v is float and is_finite(v) and v == floorf(v) and absf(v) < 9e15:
		return int(v)
	return null

static var _garrison_re := RegEx.create_from_string("^[a-z]+:lv\\d$")

# 書き出した形を読みこむ（まちがっていたら何も変えない）
static func testerImport(data) -> bool:
	if not (data is Dictionary) or not (data.get("kind") is String) or not Core.dungeonKinds.has(data.kind) or not (data.get("rooms") is Array):
		return false
	var size = _whole(data.get("size"))
	if size == null or not Core.dungeonSizes.has(str(size)):
		return false
	var rooms: Array = Core.emptyRooms()
	var cells: Array = []
	for e in data.rooms:
		if not (e is Array) or e.size() != 2:
			return false
		var i = _whole(e[0])
		if i == null or i < 0 or i >= rooms.size() or not (e[1] is String) or not Core.roomParts.has(e[1]):
			return false
		var at: int = i
		rooms[at] = e[1]
		cells.append([at, e[1]])
	var chest: Dictionary = Core.emptyChest()
	if data.get("chest") is Dictionary:
		for k in data.chest:
			var n = _whole(data.chest[k])
			if chest.has(k) and n != null and n >= 0:
				chest[k] = n
	var garrison := {}
	if data.get("garrison") is Dictionary:
		for k in data.garrison:
			var n = _whole(data.garrison[k])
			if k is String and _garrison_re.search(k) != null and n != null and n >= 0:
				garrison[k] = n
	var boss = data.get("boss")
	var b := testerBoss()
	if boss is Dictionary:
		if TESTER_RACES.has(boss.get("race")):
			b.race = boss.race
		var lv = _whole(boss.get("level"))
		if lv != null:
			b.level = clampi(lv, 1, 10)
	b.stats = Core.rollStats(b.race, null)
	var months = _whole(data.get("months"))
	if months != null:
		tester.months = clampi(months, 0, 12)
	testerBuild(data.kind, size)
	var d := testerDungeon()
	if d.kind != "ruin":
		d.rooms = rooms
		if data.get("rocks") is Array:
			var rocks: Array = []
			for r in data.rocks:
				var w = _whole(r)
				var at: int = w if w != null else -1
				if at >= 0 and at < rooms.size() and rooms[at] == "":
					rocks.append(at)
			d.rocks = rocks
	else:
		for e in cells:  # 廃墟は掘ったマスの中身だけ
			if d.rooms[e[0]] != "":
				d.rooms[e[0]] = e[1]
	d.entranceWide = Core.truthy(data.get("entranceWide"))
	d.garrison = garrison
	d.chest = chest
	var forge = data.get("forge")
	if forge is Dictionary:
		for id in G.state.forge:
			var lv = _whole(forge.get(id))
			if lv != null:
				G.state.forge[id] = clampi(lv, 0, Core.FORGE_MAX)
	return true

# 1か月うごかす：ゲームの月の営業と同じ計算で、毎回ちがう日の冒険者を歩かせる。巡回観察にわたす入力を返す（営業できなければ {}）
static func testerRun() -> Dictionary:
	testerSync()
	G.prepareCompany()
	var d := testerDungeon()
	var f: Dictionary = G.forecastMonth(d)
	var level: int = G.adventurerLevel(d)
	var visitors: int = int(tester.visitors) if int(tester.visitors) > 0 else int(f.visitors)
	var stats: Dictionary = Core.roomStats(d)
	# 入口からボスと宝箱までつながっていない形は、人数をえらんでいても歩かせない（JS は歩かせてしまう）
	if visitors <= 0 or not stats.ok:
		var why = stats.get("problem")
		tester.result = {"closed": true, "why": why if Core.truthy(why) else G.forecastBattle(d).warning}
		return {}
	tester.run += 1
	var sim: Dictionary = Sim.run(G.simInput(d, visitors, level, "tester|%d|%d" % [int(tester.run), Time.get_ticks_usec()]))
	var souls: int = sim.counts.defeated
	var report := {"forecast": true, "visitors": visitors, "souls": souls, "escaped": visitors - souls, "bossReached": sim.bossReached, "bossDown": 1 if sim.bossDown else 0,
		"satisfied": sim.counts.satisfied, "pinch": sim.counts.pinch, "stressed": sim.counts.stressed, "bored": sim.counts.bored, "avgLevel": level,
		"treasureTaken": sim.treasureTaken, "taken": sim.taken, "monsterLoss": 0, "walk": Sim.sample(sim)}
	tester.result = {"closed": false, "sim": sim, "report": report, "level": level, "mood": Sim.mood(sim.counts), "issues": Sim.issues(sim, d.rooms), "visitors": visitors}
	return {"title": "テストの巡回：%d回目（冒険者Lv%d・%d人）" % [int(tester.run), level, visitors], "input": G.patrolInput(d, report, report.walk)}
