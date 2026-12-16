extends SceneTree
# 画面の操作のたしかめ（写真はとらない）。ボタンを本当に押して、状態と帳簿が正しく動くかを見る。セーブは MemoryStorage。
# 使い方：godot --headless --path godot --script res://tests/ui_test.gd
const G = preload("res://scripts/core/game_core.gd")
const Core = preload("res://scripts/core/company_core.gd")
const Storage = preload("res://scripts/core/company_storage.gd")

var failures := 0
var passed := 0

func check(ok: bool, what: String) -> void:
	if ok:
		passed += 1
	else:
		failures += 1
		printerr("ちがう：" + what)

# 文字が text で始まるボタンをさがす（子・孫まで）
func find_button(node: Node, text: String) -> Button:
	for c in node.get_children():
		if c is Button and (c as Button).text.begins_with(text):
			return c
		var b := find_button(c, text)
		if b != null:
			return b
	return null

func close_talks(game) -> void:
	for n in 20:
		if game.talk_view == null:
			return
		game.talk_view.closed.emit()
		await process_frame

func _init() -> void:
	G.storage = Storage.MemoryStorage.new()
	var app = load("res://scenes/main.tscn").instantiate()
	root.add_child(app)
	await process_frame
	app._on_slot(1)
	var game = app.screen
	await close_talks(game)

	# 建てる
	game._on_guide()
	game._arm_build()
	var city: Dictionary = G.state.map.cities[0]
	for r in range(40, 200, 10):
		for a in 16:
			var p := Vector2(city.x, city.y) + Vector2.from_angle(a * TAU / 16) * r
			if not G.state.dungeons.size() and G.isLand({"x": p.x, "y": p.y}) and G.cityAccess(p.x, p.y) != null:
				game._on_build_point(p)
	check(G.state.dungeons.size() == 1, "ダンジョンを建てられる")
	await close_talks(game)
	var d: Dictionary = G.state.dungeons[0]

	# 建設の小窓：大きさのボタンを押すと、えらんだ大きさになる
	G.state.demons.training = 4
	G.state.build.type = "dungeon"
	game._open_drawer("build")
	game.refresh(false)
	var mid := find_button(game.drawer, "中 ")
	check(mid != null and not mid.disabled, "研究のあとは「中」をえらべる")
	if mid != null:
		mid.pressed.emit()
		check(int(G.state.build.size) == 2, "「中」を押すと大きさが中になる")
		var big := find_button(game.drawer, "大 ")
		big.pressed.emit()
		check(int(G.state.build.size) == 3, "「大」を押すと大きさが大になる")
	# 長い文は小窓の幅で折り返す
	for c in game.drawer.get_children():
		if c is Label and (c as Label).text.begins_with("3 地図で"):
			await process_frame
			check(c.size.x <= 388 and (c as Label).get_line_count() == 2, "長い見出しは小窓の幅で折り返す（幅%d・%d行）" % [c.size.x, (c as Label).get_line_count()])
	G.state.demons.training = 0
	game._open_drawer("")
	game.refresh(false)

	# 中を作る：開いたら案内は終わり。掘る・おてほん・元にもどすは建物への投資として記帳する
	check(not G.state.tutorial.rooms, "開く前は、中を作る案内がまだ")
	game.open_rooms(d)
	await process_frame
	var ed = game.overlay
	check(G.state.tutorial.rooms, "中を作る画面を開くと、案内は終わる")
	var built: float = G.state.books.buildings.get(d.id, 0)
	var mat: float = G.state.material
	ed._command("simple")
	var spent: float = mat - G.state.material
	check(spent == Core.SIMPLE_TEMPLATE_COST, "おてほんで素材を使う")
	check(G.state.books.buildings.get(d.id, 0) == built + spent, "おてほんの素材は建物のねうちに足す")
	check(not G.state.books.pl.get("other", 0), "合わない分（その他の損益）は出ない")
	# ドラッグで1マス掘って たいまつ…ではなく宝箱を置く（素材がいるパーツ）
	var cost: float = Core.roomParts.treasure.cost
	var cell := -1
	for i in d.rooms.size():
		if d.rooms[i] == "path":
			cell = i
			break
	built = G.state.books.buildings.get(d.id, 0)
	mat = G.state.material
	ed._pick("treasure")
	ed._stroke_start()
	ed._paint(cell, false)
	ed._stroke_end()
	check(d.rooms[cell] == "treasure", "宝箱を置ける")
	check(G.state.books.buildings.get(d.id, 0) == built + (mat - G.state.material), "置いたパーツの素材は建物のねうちに足す（素材%s）" % cost)
	ed._undo()
	check(d.rooms[cell] == "path" and G.state.material == mat, "元にもどすと形と素材がもどる")
	check(G.state.books.buildings.get(d.id, 0) == built, "元にもどすと建物のねうちももどる")
	check(not G.state.books.pl.get("other", 0), "中を作っても、合わない分は出ない")
	ed.closed.emit()
	await process_frame

	# 詳細：描き直してもスクロールの位置はそのまま
	G.state.selected = {"type": "dungeon", "id": d.id}
	game.refresh(false)
	await process_frame
	await process_frame
	game.detail_scroll.scroll_vertical = 200
	var at: int = game.detail_scroll.scroll_vertical
	game.refresh(false)
	await process_frame
	await process_frame
	check(at > 0 and game.detail_scroll.scroll_vertical == at, "詳細を描き直してもスクロールはそのまま（%d → %d）" % [at, game.detail_scroll.scroll_vertical])

	# できごと：選択肢を押しても月は進まない。小窓がとじ、もう一度「１か月進める」で進む
	G.state.selected = null
	var guard := 0
	while G.pendingStoryEvent() == null and guard < 12 and not Core.truthy(G.state.outcome):
		guard += 1
		game._on_month()
		if G.state.settlement != null:
			G.finishSettlement()
		game.refresh(false)
		await close_talks(game)
	if G.pendingStoryEvent() != null:
		var turn: int = G.state.turn
		game._on_month()
		check(G.state.get("eventOpen", false) and G.state.turn == turn, "できごとのある月は、先に小窓が出る")
		var close_b := find_button(game.modal, "とじる")
		check(close_b != null, "できごとの小窓は とじられる")
		if close_b != null:
			close_b.pressed.emit()
			check(not G.state.get("eventOpen", false) and G.pendingStoryEvent() != null and G.state.turn == turn, "とじても できごとは残り、月は進まない")
			game._on_month()
		var ev: Dictionary = G.pendingStoryEvent()
		var choice := find_button(game.modal, ev.choices[1])
		check(choice != null, "選択肢のボタンがある")
		if choice != null:
			choice.pressed.emit()
			if G.pendingStoryEvent() != null:
				find_button(game.modal, ev.choices[0]).pressed.emit()
			check(G.pendingStoryEvent() == null and not G.state.get("eventOpen", false), "えらぶと できごとが終わり、小窓がとじる")
			check(G.state.turn == turn and G.state.settlement == null, "えらんでも月は進まない")
			game._on_month()
			check(G.state.turn == turn + 1 or G.state.settlement != null, "もう一度「１か月進める」で月が進む")
	else:
		check(false, "できごとが出る月まで進められなかった")

	# 地図の道：陸でつながる街どうしは、道でもつながる（距離を32ビットで持つと、道が1本しか引けなかった）
	var roads: Array = game.map._roads()
	var grid: Dictionary = G.travelGrid()
	var cities: Array = G.state.map.cities
	var group := {}
	for c in cities:
		group[c.id] = c.id
	var top_of := func(k):
		while group[k] != k:
			k = group[k]
		return k
	for r in roads:
		var ends: Array = [r.points[0], r.points[r.points.size() - 1]]
		var ids: Array = ends.map(func(p): return cities.filter(func(c): return absf(c.x - p.x) < 0.5 and absf(c.y - p.y) < 0.5).map(func(c): return c.id))
		if ids[0].size() and ids[1].size():
			group[top_of.call(ids[0][0])] = top_of.call(ids[1][0])
	var reach := func(a: int) -> Dictionary:
		var seen := {a: true}
		var queue := [a]
		while queue.size():
			for j in grid.edges[queue.pop_back()]:
				if not seen.has(j):
					seen[j] = true
					queue.append(j)
		return seen
	var road_ok := true
	for i in cities.size():
		var ai := G.attachToGrid(cities[i], grid)
		if ai < 0:
			continue
		var seen: Dictionary = reach.call(ai)
		for j in range(i + 1, cities.size()):
			var bj := G.attachToGrid(cities[j], grid)
			if bj >= 0 and seen.has(bj) and top_of.call(cities[i].id) != top_of.call(cities[j].id):
				road_ok = false
	check(roads.size() > 1 and road_ok, "陸でつながる街は、道でもつながる（道%d本）" % roads.size())

	# 成績表：人数が整数でも「活かさず殺さず」の点が出る（整数どうしの割り算で0点になっていた）
	var gs: Dictionary = G.state.duplicate(true)
	gs.stats = {"visitors": 10, "escaped": 6, "injuries": 0}
	var balance = Core.gradeBreakdown(gs).filter(func(r): return r.label == "活かさず殺さず")[0]
	check(balance.points == 20, "倒す割合40%%なら「活かさず殺さず」は満点（%s点）" % balance.points)

	# ライバルのねぐら：物語で知らされてから地図に出る
	var known: bool = G.state.talksSeen.has("rivalAppear")
	G.state.talksSeen.erase("rivalAppear")
	check(game.map.rival_lair_spots().is_empty(), "知らされる前は、ゾルガのねぐらを地図に出さない")
	G.state.talksSeen.append("rivalAppear")
	check(game.map.rival_lair_spots().size() >= 1, "知らされたあとは、ゾルガのねぐらを地図に出す")
	if not known:
		G.state.talksSeen.erase("rivalAppear")

	# 店の詳細：店の役割を出す
	G.state.selected = {"type": "dungeon", "id": d.id}
	game.refresh(false)
	await process_frame
	var role_shown := false
	for t in game.detail.find_children("*", "RichTextLabel", true, false):
		if (t as RichTextLabel).get_parsed_text().begins_with("店の役割："):
			role_shown = true
	check(role_shown, "店の詳細に「店の役割」が出る")
	G.state.selected = null

	if failures:
		printerr("画面のたしかめ：%d件ちがいました（通った %d）" % [failures, passed])
	else:
		print("画面のたしかめ：すべて通りました（%d）" % passed)
	quit(1 if failures else 0)
