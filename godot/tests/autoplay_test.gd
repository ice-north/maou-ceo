extends SceneTree
# 自動で遊ばせて、こわれないかを確かめる（画面は出さない）。
#   いくつかの種で、チャレンジの最後の月まで、でたらめな操作（建てる・掘る・魔物・宝・採用・任命・研究・ヴィータの売り買い・噂など）を
#   毎月いくつもして、月を進め、月末を終える。操作のたびに次をたしかめる：
#   ・セーブの検証（validCompany）を通る（通らないと保存できなくなる）
#   ・帳簿の「その他の損益」（合わない分）が0のまま
#   ・魔貨・素材・魔物・ヴィータ・あと払いがマイナスにならない
#   ・同じ種なら、何度やっても同じ結果になる（最後の状態のハッシュがそろう）
# godot --headless --path godot --script res://tests/autoplay_test.gd
const Core = preload("res://scripts/core/company_core.gd")
const G = preload("res://scripts/core/game_core.gd")
const Story = preload("res://scripts/story/story.gd")
const Storage = preload("res://scripts/core/company_storage.gd")

# 種と、チャレンジ（starter＝12か月・master＝24か月）
const SEEDS := [[11, "starter"], [2024, "master"], [777, "master"], [31337, "starter"], [5, "master"]]
const OPS_PER_MONTH := 14

var ok := 0
var bad := 0
var problems: Array = []
var rng := RandomNumberGenerator.new()

func check(pass_: bool, what: String) -> void:
	if pass_:
		ok += 1
	else:
		bad += 1
		if problems.size() < 30:
			problems.append(what)
			printerr("だめ：" + what)

# 正本の状態に問題がないか（op：直前の操作の名前）
func invariants(where: String) -> void:
	var s: Dictionary = G.state
	G.prepareCompany()
	check(G.validCompany(Storage.snapshot(s)), "%s：セーブの検証を通らない" % where)
	var other: float = s.books.pl.get("other", 0)
	check(absf(other) < 0.011, "%s：帳簿の合わない分が出た（%s）" % [where, other])
	check(s.maka >= -1e-9, "%s：魔貨がマイナス（%s）" % [where, s.maka])
	check(s.material >= -1e-9, "%s：素材がマイナス（%s）" % [where, s.material])
	check(s.debt >= -1e-9, "%s：あと払いがマイナス（%s）" % [where, s.debt])
	for k in s.monsters:
		check(s.monsters[k] >= 0, "%s：倉庫の魔物がマイナス（%s）" % [where, k])
	for d in s.dungeons:
		for k in d.garrison:
			check(d.garrison[k] >= 0, "%s：配置の魔物がマイナス（%s）" % [where, k])
		for k in d.chest:
			check(d.chest[k] >= 0, "%s：宝箱の中身がマイナス（%s）" % [where, k])
	check(int(s.vita) >= 0, "%s：ヴィータがマイナス" % where)

# 見られる会話を順に見終える（画面の「とじる」と同じ）
func close_talks() -> void:
	for i in 20:
		var t = Story.settlementTalk(G.state) if G.state.settlement != null else Story.pendingTalk(G.state)
		if t == null:
			return
		Story.finishTalk(G.state, t)
		invariants("会話 %s" % t.id)

func pick(list: Array):
	return list[rng.randi() % list.size()] if list.size() else null

func land_near(x: float, y: float):
	for r in range(60, 400, 15):
		for a in 16:
			var p := {"x": x + cos(a * TAU / 16 + r) * r, "y": y + sin(a * TAU / 16 + r) * r}
			if G.isLand(p) and G.cityAccess(p.x, p.y) != null:
				var free := true
				for f in G.state.dungeons + G.state.mines + G.state.map.cities + G.state.copycats:
					if G.distance(p, f) < 55:
						free = false
				if free:
					return p
	return null

func build() -> void:
	var s: Dictionary = G.state
	s.build.type = "dungeon" if rng.randf() < 0.85 else "mine"
	s.build.kind = pick(["cave", "cave", "tower", "ruin"])
	s.build.size = 1 + rng.randi() % 3
	s.build.armed = true
	var p = null
	if s.build.kind == "ruin" and s.build.type == "dungeon" and s.map.ruins.size():
		var r: Dictionary = pick(s.map.ruins)
		p = {"x": r.x, "y": r.y}
	else:
		var c: Dictionary = pick(s.map.cities)
		p = land_near(c.x, c.y)
	if p != null:
		G.buildAt(p)
	s.build.armed = false

# 店を営業できる形にする（中を作る・ボス・魔物・宝・公開）
func ready_dungeon(d: Dictionary) -> void:
	var s: Dictionary = G.state
	if not Core.roomStats(d).ok and d.kind != "ruin":
		G.coreOp("templateRooms", [d.id, pick(["simple", "loop"])])
	if Core.person(s, d.bossId) == null:
		for p in s.people:
			if Core.assignment(s, p.id) == null:
				G.coreOp("assign", [p.id, d.id, "boss"])
				break
	var keys: Array = G.monsterRanks()
	var key = pick(keys)
	if key != null:
		if s.monsters.get(key, 0) < 4:
			G.buyMonsters(key, 1 + rng.randi() % 6)
		var n := mini(int(s.monsters.get(key, 0)), maxi(0, G.dungeonCapacity(d) - G.totalGarrison(d)))
		if n > 0:
			G.deployMonsters(d, key, 1 + rng.randi() % n)
	if Core.chestGoods(d) < 3:
		G.placeTreasure(d, pick(["coins", "coins", "potion", "sword", "mimic"]), 1 + rng.randi() % 3)
	G.openDungeon(d)

func random_op() -> String:
	var s: Dictionary = G.state
	var d = pick(s.dungeons)
	var roll := rng.randi() % 22
	match roll:
		0:
			if s.dungeons.size() < 4 and rng.randf() < 0.35:
				build()
			return "建てる"
		1, 2, 3:
			if d != null:
				ready_dungeon(d)
			return "店の用意"
		4:
			if d != null and d.kind != "ruin":
				var a := Core.roomArea(d)
				var cell: int = (rng.randi() % a.rows) * Core.GRID_W + rng.randi() % a.cols
				G.coreOp("placeRoom", [d.id, cell, pick(["path", "path", "light", "nest", "trap", "spring", "treasure", "decor", "tunnel", "guard"])])
			return "1マス置く"
		5:
			if d != null:
				G.deployMonsters(d, pick(d.garrison.keys()) if d.garrison.size() else "x", 1 + rng.randi() % 3, true)
			return "魔物をもどす"
		6:
			if not Core.recruitOpen(s) and not Core.recruitPending(s):
				var pr: Dictionary = G.coreOp("postRecruit", [])
				return "募集" if pr.ok else "募集（できず）"
			var r: Dictionary = G.coreOp("hire", [rng.randi() % Core.CANDIDATE_COUNT])
			return "採用" if r.ok else "採用（できず）"
		7:
			var p = pick(s.people)
			if p != null:
				var roles: Array = ["boss", "keeper", "manager", "subBoss"]
				if d != null and rng.randf() < 0.5:
					G.coreOp("assign", [p.id, d.id, pick(roles)])
				else:
					G.coreOp("assign", [p.id, null, pick(Core.DEPT_IDS + ["general", "idle"])])
			return "任命"
		8:
			var p = pick(s.people)
			if p != null:
				G.coreOp("train", [p.id])
			return "育成"
		9:
			G.researchMonsters(pick(["type", "level", "demon", "dept"]))
			return "研究"
		10, 11:
			var have := int(s.vita)
			var vroll := rng.randf()
			if vroll < 0.15:
				G.buyVita(1 + rng.randi() % 30)
			elif have > 0:
				if vroll < 0.6:
					G.sellVita(1 + rng.randi() % have)
				else:
					G.coreOp("absorbVita", [1 + rng.randi() % have])
			return "ヴィータ"
		12:
			if d != null:
				G.coreOp("spreadRumor", [d.id, s.turn])
			G.coreOp("surveyTown", [s.turn])
			return "噂・調査"
		13:
			G.buyMaterials(1 + rng.randi() % 30)
			if d != null:
				G.repairDungeon(d)
			return "素材を買う・修復"
		14:
			G.requestRescue()
			return "お助け便"
		15:
			if d != null:
				G.placeTreasure(d, pick(Core.chestItems.keys()), 1 + rng.randi() % 4)
			return "宝を入れる"
		16:
			if d != null:
				G.coreOp("expand", [d.id, int(d.size) + 1, G.maxDungeonScale()])
				# 階をふやした店は、階段から次の階へ道を掘る（こわれたセーブにならないか）
				if bool(G.coreOp("digBelow", [d.id]).ok):
					var from: int = d.rooms.find("path", (Core.floorsOf(d) - 2) * Core.GRID_CELLS)
					G.coreOp("placeRoom", [d.id, from, "stairs"])
					for k in range(1, 6):
						G.coreOp("placeRoom", [d.id, from + Core.GRID_CELLS + k, pick(["path", "lair", "treasure", "boss"])])
				G.coreOp("widenEntrance", [d.id])
			return "広げる"
		17:
			G.coreOp("forgePart", [pick(["trap", "pit", "secret"])])
			var p = pick(s.people)
			if p != null:
				G.coreOp("takeExam", [p.id, pick(Core.LICENSES.keys())])
			return "きたえる・試験"
		18:
			var c = pick(s.copycats)
			if c != null:
				G.coreOp("buyCopycat", [c.id])
			return "子会社"
		19:
			if d != null and rng.randf() < 0.04:
				G.coreOp("demolish", [d.id, "dungeon"])
			return "解体"
		20:
			if d != null and d.kind != "ruin":
				var before: Array = d.rooms.duplicate()
				var mat: float = s.material
				var maka: float = s.maka
				var r: Dictionary = G.coreOp("templateRooms", [d.id, pick(["simple", "loop"])])
				if r.ok and rng.randf() < 0.5:
					G.coreOp("undoRooms", [d.id, before, int(mat - s.material), int(maka - s.maka)])
			return "おてほんと元にもどす"
		_:
			if d != null:
				G.coreOp("setTrapRate", [d.id, pick(["trap", "pit"]), pick(Core.TRAP_RATES)])
			return "ワナの作動率"
	return ""

func play(seed: int, scenario: String) -> int:
	rng.seed = seed
	G.state = G.initialState(seed)
	G.state.introSeen = true
	G.state.scenarioId = scenario
	G.prepareCompany()
	invariants("はじめ")
	var months: int = {"starter": 12, "growth": 18, "master": 24}[scenario]
	var guard := 0
	while not Core.truthy(G.state.outcome) and G.state.turn <= months and guard < months + 6:
		guard += 1
		close_talks()
		if G.pendingStoryEvent() != null:
			G.openStoryEvent()
			var choice := rng.randi() % 2
			# お金が足りないなどでえらべないときは、もう一つの方（画面でも同じようにえらびなおす）
			if not G.resolveStoryEvent(choice):
				check(G.resolveStoryEvent(1 - choice), "%d月のできごと：どちらもえらべない" % G.state.turn)
			invariants("できごと %d月" % G.state.turn)
		if G.state.dungeons.is_empty():
			build()
			invariants("はじめて建てる")
		for i in OPS_PER_MONTH:
			# お金がないときは、まずヴィータを売る（ふつうの遊び方に近づける）
			var name := ""
			if G.state.maka < 20 and G.marketReady() and G.unsoldVitaCash() > 0:
				G.sellVita(int(G.state.vita))
				name = "ヴィータを売る"
			elif G.state.dungeons.size() and rng.randf() < 0.3:
				ready_dungeon(pick(G.state.dungeons))
				name = "店の用意"
			else:
				name = random_op()
			invariants("%d月 %s" % [G.state.turn, name])
		var t0: int = G.state.turn
		G.advanceMonth()
		if G.state.turn == t0 and OS.get_environment("AUTOPLAY_DEBUG") != "":
			print("月が進まない：turn=%s event=%s eventOpen=%s settlement=%s" % [t0, G.pendingStoryEvent(), G.state.get("eventOpen"), G.state.settlement])
		invariants("%d月の営業" % (G.state.turn - 1))
		close_talks()
		if not G.autoSettle():
			# 売れるヴィータがない・両替所がまだ：そのまま月末を終える
			G.finishSettlement()
		if G.state.settlement != null:
			G.finishSettlement()
		if G.state.settlement != null and OS.get_environment("AUTOPLAY_DEBUG") != "":
			print("月末が終わらない：turn=%s maka=%s debt=%s souls=%s market=%s plan=%s" % [G.state.turn, G.state.maka, G.state.debt, G.unsoldVitaCash(), G.marketReady(), G.shortfallSalePlan()])
		invariants("%d月の月末" % (G.state.turn - 1))
		# セーブして読みなおすと、同じ中身にもどる
		var mem := Storage.MemoryStorage.new()
		Storage.save(mem, "k", G.state, G._validator(), true)
		var back = Storage.load(mem, "k", G._validator())
		check(back != null and hash(back) == hash(Storage.snapshot(G.state)), "%d月：セーブして読みなおすと同じ中身" % (G.state.turn - 1))
		close_talks()
	check(Core.truthy(G.state.outcome) or G.state.turn == months + 1, "種%d：%dか月まで進んだ（%d月・%s）" % [seed, months, G.state.turn, G.state.outcome])
	return hash(Storage.snapshot(G.state))

func _init() -> void:
	var finals := {}
	for sd in SEEDS:
		var seed: int = sd[0]
		var h1 := play(seed, sd[1])
		var summary := "種%d（%s）：%s　魔貨%s 素材%s 店%d 社員%d 魔力%s" % [seed, sd[1], G.state.outcome, Core.js_str(G.state.maka), Core.js_str(G.state.material), G.state.dungeons.size(), G.state.people.size(), Core.js_str(G.state.lord.power)]
		print(summary)
		finals[seed] = h1
	# 同じ種をもう一度：同じ結果になる
	var again := play(SEEDS[1][0], SEEDS[1][1])
	check(again == finals[SEEDS[1][0]], "同じ種で2回遊ぶと、同じ結果になる")
	print("自動プレイのたしかめ：%d 通った、%d だめ" % [ok, bad])
	quit(1 if bad else 0)
