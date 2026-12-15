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

	if failures:
		printerr("画面のたしかめ：%d件ちがいました（通った %d）" % [failures, passed])
	else:
		print("画面のたしかめ：すべて通りました（%d）" % passed)
	quit(1 if failures else 0)
