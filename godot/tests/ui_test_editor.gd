extends SceneTree
# 「中を作る」画面のたしかめ（写真はとらない）。ボタンを本当に押して、色分け・課題の札・前の結果・キーボードの動きを見る。セーブは MemoryStorage。
# 使い方：godot --headless --path godot --script res://tests/ui_test_editor.gd
const G = preload("res://scripts/core/game_core.gd")
const Core = preload("res://scripts/core/company_core.gd")
const Sim = preload("res://scripts/dungeon_sim.gd")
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

func cell(x: int, y: int) -> int:
	return y * Core.GRID_W + x

# 入口からの歩数（歩ける所だけ）
func dist_from_entrance(rooms: Array) -> Dictionary:
	var start := rooms.find("entrance")
	var dist := {start: 0}
	var q := [start]
	var k := 0
	while k < q.size():
		var i: int = q[k]
		k += 1
		for n in [i - 1, i + 1, i - Core.GRID_W, i + Core.GRID_W]:
			if n >= 0 and n < rooms.size() and rooms[n] != "" and rooms[n] != "tunnel" and not dist.has(n) and absi(n % Core.GRID_W - i % Core.GRID_W) <= 1:
				dist[n] = dist[i] + 1
				q.append(n)
	return dist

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
	G.state.material = 500

	game.open_rooms(d)
	await process_frame
	var ed = game.overlay
	var grid = ed.grid

	# --- はじめ：入口を持っている。色分けのボタンで表示が切りかわる ---
	check(ed.tool == "entrance" and grid.tool == "entrance", "何も掘っていないときは、入口を持って始まる")
	check(ed.roomsStage() == 0, "はじめの段階は「つくる」")
	check(grid.view_mode == "", "はじめは色分けなし")
	ed.comfort_btn.pressed.emit()
	check(grid.view_mode == "comfort" and ed.view_comfort and ed.legend.text.contains("落ちつく"), "「いごこち」を押すと、いごこちの色分けと色の説明が出る")
	ed.flow_btn.pressed.emit()
	check(grid.view_mode == "flow" and ed.view_flow and not ed.view_comfort and ed.legend.text.contains("よく通る"), "「人の流れ」を押すと、人の流れに切りかわる（いごこちは消える）")
	check(ed.flow_btn.button_pressed and not ed.comfort_btn.button_pressed, "押したボタンだけが へこんでいる")
	ed.flow_btn.pressed.emit()
	check(grid.view_mode == "" and ed.legend.text == "", "もう一度押すと、色分けが消える")

	# --- おてほん：右の「一本道のおてほんを置く」を押す ---
	var simple := find_button(ed.side, "一本道のおてほんを置く")
	check(simple != null and not simple.disabled, "何も掘っていないときは、右に一本道のおてほんのボタンが出る")
	check(ed.trial_btn != null and ed.trial_btn.disabled, "形ができるまで、ためしに営業は押せない")
	if simple != null:
		simple.pressed.emit()
	await process_frame
	check(d.rooms.has("entrance") and d.rooms.has("boss") and d.rooms.has("treasure"), "おてほんで入口・宝箱・ボスが置かれる")
	check(find_button(ed.side, "一本道のおてほんを置く") == null, "掘ったあとは、おてほんのボタンは右から消える")
	check(ed.history.size() == 1 and ed.compare != null, "おてほんも ひと操作として覚える")
	check(ed.trial_btn.disabled, "魔物がいないうちは、ためしに営業は押せない")

	# --- 魔物と宝を入れると、予想と ためしに営業が使える ---
	G.state.maka = 5000
	var slime: String = G.monsterRanks()[0]
	check(G.buyMonsters(slime, 12) and G.deployMonsters(d, slime, 12), "魔物を買って置ける")
	G.placeTreasure(d, "silver", 3)
	ed._refresh()
	check(ed.forecast.ready and not ed.trial_btn.disabled, "魔物を置くと、ためしに営業が押せる")
	check(grid.flow.has("pass") and grid.flow.max > 0, "予想の40人の人の流れが方眼紙にわたる")
	ed.flow_btn.pressed.emit()
	var entrance: int = d.rooms.find("entrance")
	check(grid.flow.pass[entrance] == grid.flow.max, "入口は、いちばん人が通る")
	ed.flow_btn.pressed.emit()
	# 魔物の巣を2つ近くに置くと、点線（チーム）と札（×N）が出る
	var dist := dist_from_entrance(d.rooms)
	var floors: Array = []
	for i in d.rooms.size():
		if d.rooms[i] == "path" and dist.has(i):
			floors.append(i)
	floors.sort_custom(func(a, b): return dist[a] < dist[b] if dist[a] != dist[b] else a < b)
	check(floors.size() >= 4, "おてほんに床が4マス以上ある（%d）" % floors.size())
	ed._pick("lair")
	grid.press(floors[floors.size() - 1])
	grid.press(floors[floors.size() - 2])
	await process_frame
	check(d.rooms[floors[floors.size() - 1]] == "lair" and d.rooms[floors[floors.size() - 2]] == "lair", "方眼紙を押すと魔物の巣が置ける")
	check(grid.links.size() >= 1, "近くの巣どうしは点線でつながる（%d本）" % grid.links.size())
	var total := 0
	for k in grid.posts:
		total += int(grid.posts[k])
	check(grid.posts.size() >= 2 and total == 12, "持ち場の札の数を足すと、置いた魔物の数になる（%d）" % total)

	# --- 押す・なぞる：なぞれるのは 掘る・抜け道・けす だけ ---
	var before_hist: int = ed.history.size()
	# 何もない所を さがす（左上のすみから3マスつづきの岩でない行）
	var row := -1
	for y in range(1, 19):
		var free := true
		for x in range(1, 6):
			var c := cell(x, y)
			if d.rooms[c] != "" or d.rocks.has(c) or d.rocks.has(float(c)):
				free = false
			for n in [c - 1, c + 1, c - Core.GRID_W, c + Core.GRID_W]:
				if d.rooms[n] != "":
					free = false
		if free:
			row = y
			break
	check(row > 0, "ためし掘りできる空いた行がある")
	ed._pick("path")
	grid.press(cell(1, row))
	grid.drag_to(cell(4, row))
	grid.release()
	await process_frame
	var dug := 0
	for x in range(1, 5):
		if d.rooms[cell(x, row)] == "path":
			dug += 1
	check(dug == 4, "「掘る」はなぞると、とちゅうのマスも掘れる（%d/4）" % dug)
	check(ed.history.size() == before_hist + 1, "なぞった1回は、ひと操作として覚える")
	ed._pick("treasure")
	grid.press(cell(1, row))
	grid.drag_to(cell(3, row))
	grid.release()
	await process_frame
	check(d.rooms[cell(1, row)] == "treasure" and d.rooms[cell(2, row)] == "path" and d.rooms[cell(3, row)] == "path", "宝箱はなぞっても、押した1マスだけに置く")
	ed._undo()
	ed._undo()
	check(d.rooms[cell(1, row)] == "" and d.rooms[cell(4, row)] == "", "元にもどすと、掘る前にもどる")

	# --- キーボード：矢印でえらび、Enter で置く ---
	ed._pick("path")
	grid.cursor = cell(1, row)
	ed.key_move(1, 0)
	check(grid.cursor == cell(2, row) and grid.keyboard, "矢印でマスをえらべる")
	ed.key_place()
	check(d.rooms[cell(2, row)] == "path", "Enter でえらんだマスに置ける")
	ed.key_move(-5, 0)
	check(grid.cursor == cell(0, row), "方眼紙の外へは出ない")
	ed._undo()
	check(d.rooms[cell(2, row)] == "", "キーボードで置いた分も元にもどせる")

	# --- ためしに営業 → 課題の札 ---
	# 入口のすぐ近くに、行き止まりの長いわき道を作る（だれも来ない所か、行き止まりの課題が出る）。魔物もふやして倒れやすくする
	ed._pick("path")
	var branch_ok := false
	for y in range(2, 17):
		var free := true
		for x in range(1, 8):
			var c := cell(x, y)
			if d.rooms[c] != "" or d.rocks.has(c) or d.rocks.has(float(c)):
				free = false
		if free and row != y:
			# この行に、歩ける所からつなげる道があるか（上か下のマスが床）
			for x in range(1, 8):
				for n in [cell(x, y) - Core.GRID_W, cell(x, y) + Core.GRID_W]:
					if d.rooms[n] != "" and d.rooms[n] != "tunnel" and dist.has(n):
						branch_ok = true
			if branch_ok:
				grid.press(cell(1, y))
				grid.drag_to(cell(7, y))
				grid.release()
				break
	G.buyMonsters(slime, 20)
	G.deployMonsters(d, slime, mini(20, int(G.dungeonCapacity(d) - G.totalGarrison(d))))
	ed._refresh()
	await process_frame
	check(ed.issues == null and grid.issues.is_empty(), "ためす前は、課題の札はない")
	var trial: Button = ed.trial_btn
	check(trial != null and trial.text.begins_with("ためしに営業") and not trial.disabled, "ためしに営業のボタンがある")
	trial.pressed.emit()
	await process_frame
	check(ed.trial_on and grid.trial_time >= 0 and ed.roomsStage() == 1, "押すと冒険者が歩きはじめ、段階は「ためす」")
	check(ed.issues == null and grid.issues.is_empty(), "歩いている間は、札はまだ立たない")
	check(grid.walkers.size() > 0 and grid.walkers.size() <= 10, "歩くのは10人まで（%d人）" % grid.walkers.size())
	var speed := find_button(ed.top, "はやさ ×1")
	check(speed != null, "はやさのボタンがある")
	if speed != null:
		speed.pressed.emit()
		check(grid.trial_speed == 2.0 and find_button(ed.top, "はやさ ×2") != null, "はやさを押すと×2になる")
	for i in 5:
		await process_frame
	check(ed.legend.text != "", "歩いている間、方眼紙の下に できごとが出る")
	var stop := find_button(ed.top, "結果を見る")
	check(stop != null, "「結果を見る」のボタンがある")
	if stop != null:
		stop.pressed.emit()
	await process_frame
	check(not ed.trial_on and grid.trial_time < 0, "「結果を見る」で歩くのが終わる")
	check(ed.issues != null and not ed.issues.stale and ed.roomsStage() == 2, "終わると課題が出て、段階は「みつける」")
	var list: Array = ed.issues.list if ed.issues != null else []
	check(list.size() > 0 and list.size() <= 4, "課題が1〜4つ見つかる（%d）" % list.size())
	check(grid.issues.size() == list.size() and not grid.issues_stale, "方眼紙に、課題と同じ数の札が立つ")
	check(ed.issue_buttons.size() == list.size(), "右に、課題と同じ数の札がならぶ")
	check(ed.trial_btn != null and ed.trial_btn.text == "もう一度ためす", "ためしたあとは「もう一度ためす」になる")
	for k in list.size():
		var want = ed.issueText(list[k]).tool
		check(want == null or Core.partUnlocked(G.state, want), "課題%dは、まだ使えないパーツをすすめない（%s）" % [k + 1, str(want)])
		ed._pick("boss")
		ed.issue_buttons[k].pressed.emit()
		check(ed.focus == int(list[k].cell) and grid.focus == int(list[k].cell) and grid.cursor == int(list[k].cell), "札%dを押すと、そのマスがえらばれる" % (k + 1))
		check(ed.tool == (want if want != null else "boss") and grid.tool == ed.tool, "札%dを押すと、直すのに向いたパーツを持つ（%s）" % [k + 1, str(want)])

	# --- まだ使えないパーツは、すすめない ---
	check(not Core.partUnlocked(G.state, "torch") and not Core.partUnlocked(G.state, "sign") and not Core.partUnlocked(G.state, "spring"), "はじめは たいまつ・道しるべ・回復の泉を知らない")
	var stressed: Dictionary = ed.issueText({"kind": "stressed", "cell": entrance, "count": 4, "visitors": 40, "by": null})
	check(stressed.tool == "path" and not stressed.hint.contains("たいまつ") and not stressed.hint.contains("休けい所"), "ストレスの課題は、知らないパーツをすすめず「掘る」を持つ")
	var dead: Dictionary = ed.issueText({"kind": "deadEnd", "cell": entrance, "count": 4, "visitors": 40, "by": null})
	check(dead.tool == "path" and not dead.hint.contains("道しるべ"), "行き止まりの課題は、道しるべを知らなければ「掘る」")
	var fallen: Dictionary = ed.issueText({"kind": "defeated", "cell": entrance, "count": 30, "visitors": 40, "by": "lair"})
	check(fallen.tool == null and not fallen.hint.contains("泉") and fallen.title.contains("魔物"), "倒しすぎの課題は、回復の泉を知らなければすすめない")
	G.state.unlocks["light"] = 1
	G.state.unlocks["comfort"] = 1
	check(Core.partUnlocked(G.state, "sign"), "案内を見たことにすると、道しるべが使える")
	check(ed.issueText({"kind": "deadEnd", "cell": entrance, "count": 4, "visitors": 40, "by": null}).tool == "sign", "知っていれば、行き止まりには道しるべをすすめる")
	check(ed.issueText({"kind": "defeated", "cell": entrance, "count": 30, "visitors": 40, "by": "boss"}).tool == "spring", "知っていれば、倒しすぎには回復の泉をすすめる")
	G.state.unlocks.erase("light")
	G.state.unlocks.erase("comfort")

	# --- 形を変えると「前の結果」になる ---
	ed._pick("path")
	var spot := -1
	for y in range(1, 19):
		for x in range(1, 19):
			var c := cell(x, y)
			if spot < 0 and d.rooms[c] == "" and not d.rocks.has(c) and not d.rocks.has(float(c)):
				for n in [c - 1, c + 1, c - Core.GRID_W, c + Core.GRID_W]:
					if d.rooms[n] == "path":
						spot = c
	check(spot >= 0, "掘れる所がある")
	grid.press(spot)
	grid.release()
	await process_frame
	check(d.rooms[spot] == "path", "1マス掘れる")
	check(ed.issues != null and ed.issues.stale and ed.roomsStage() == 3, "形を変えると、課題は「前の結果」になり、段階は「なおす」")
	check(grid.issues_stale and grid.issues.size() == list.size() and ed.focus == -1 and grid.focus == -1, "方眼紙の札は残るが うすくなり、えらんだ印は消える")
	check(ed.compare != null and ed.roomsDelta() != "", "「さっきの形とくらべると」が出る")
	ed.trial_btn.pressed.emit()
	await process_frame
	check(ed.trial_on and ed.issues == null, "もう一度ためすと、前の札は消える")
	grid.press(spot)  # 歩いている間に方眼紙を押すと終わる（置かない）
	await process_frame
	check(not ed.trial_on and ed.issues != null and not ed.issues.stale and d.rooms[spot] == "path", "方眼紙を押すと終わり、新しい結果が出る")

	# --- 住みごこちチェックと、帳簿 ---
	var rows: Array = ed.roomsComfortRows(ed.forecast.stats)
	check(rows.size() == 7 and rows[3][1] == "くらいマス", "住みごこちチェックは7つの行")
	check(not G.state.books.pl.get("other", 0), "中を作っても、合わない分（その他の損益）は出ない")

	# --- 月末の確認中は置けない ---
	G.state.settlement = {"dummy": true}
	ed._refresh()
	var at: Array = d.rooms.duplicate()
	ed._pick("path")
	grid.press(cell(1, row))
	grid.release()
	check(d.rooms == at and grid.locked, "月末の確認中は、方眼紙を押しても変わらない")
	G.state.settlement = null
	ed.closed.emit()
	await process_frame
	check(game.overlay == null, "とじられる")

	if failures:
		printerr("中を作る画面のたしかめ：%d件ちがいました（通った %d）" % [failures, passed])
	else:
		print("中を作る画面のたしかめ：すべて通りました（%d）" % passed)
	quit(1 if failures else 0)
