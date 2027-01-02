extends SceneTree
# コントローラーで遊んでいるときの画面の写真（押すキーの印・方眼紙のキーの説明）。1分ほど。
#   xvfb-run godot --path godot --script res://tests/pad_shot.gd -- <出力フォルダ>
const G = preload("res://scripts/core/game_core.gd")
const Core = preload("res://scripts/core/company_core.gd")
const Storage = preload("res://scripts/core/company_storage.gd")
const Story = preload("res://scripts/story/story.gd")

var out := "user://"
var app

func joy(button: int) -> void:
	for pressed in [true, false]:
		var ev := InputEventJoypadButton.new()
		ev.button_index = button as JoyButton
		ev.pressed = pressed
		app.pad._input(ev)
		await process_frame

func shot(name: String) -> void:
	app.pad._badge_wait = 0.0
	for i in 6:
		await process_frame
	root.get_texture().get_image().save_png("%s/%s.png" % [out, name])
	print("shot ", name)

func _init() -> void:
	_go.call_deferred()

func _go() -> void:
	var args := OS.get_cmdline_user_args()
	out = args[0] if args.size() else out
	G.storage = Storage.MemoryStorage.new()
	app = load("res://scenes/main.tscn").instantiate()
	root.add_child(app)
	await process_frame
	app.screen.leave()
	app.screen.leave()
	await create_timer(0.8).timeout
	G.giveFirstStore = false
	app._on_slot(1)
	var game = app.screen
	while not game.map.map_ready:
		await process_frame
	G.state.introSeen = true
	for t in Story.talks():
		G.state.talksSeen.append(t.id)
	if game.talk_view != null:
		game.talk_view.closed.emit()
		if game.first_try != null:
			game.first_try.closed.emit()
	if game.legend != null:
		game.legend.queue_free()
		game.legend = null
	if game.map_open != null:
		game.map_open.finish()
	await process_frame
	G.state.maka = 900
	G.state.material = 900
	for k in G.state.unlocks:
		G.state.unlocks[k] = 1
	var city: Dictionary = G.state.map.cities[0]
	for r in range(60, 200, 10):
		for a in 16:
			var p := Vector2(city.x, city.y) + Vector2.from_angle(a * TAU / 16) * r
			if G.state.dungeons.is_empty() and G.isLand({"x": p.x, "y": p.y}) and G.cityAccess(p.x, p.y) != null:
				game._on_guide()
				game._arm_build()
				game._on_build_point(p)
	var d: Dictionary = G.state.dungeons[0]
	d.rooms = Core.simpleRooms()
	G.state.tutorial.operated = true
	G.state.talksSeen.append_array(["stockMonster", "stockChest"])
	d.garrison = {"slime:lv1": 8}
	game.refresh(false)
	await joy(JOY_BUTTON_DPAD_RIGHT)
	await shot("p1_map")
	G.state.selected = {"type": "dungeon", "id": d.id}
	game.refresh(false)
	await shot("p2_detail")
	G.state.selected = null
	game.open_view("stock", [d.id, "monster"])
	await shot("p3_stock")
	await joy(JOY_BUTTON_RIGHT_SHOULDER)
	await shot("p3b_stock_r")
	game.open_view("admin", "facilities")
	await shot("p4_facilities")
	game._close_view()
	game.open_rooms(d)
	await process_frame
	var ed = game.overlay
	ed._pick("path")
	app.pad._select(ed.grid)
	ed.grid.cursor = d.rooms.find("treasure")
	await create_timer(1.0).timeout
	await shot("p5_rooms")
	ed._pick("")
	ed.grid.cursor = d.rooms.rfind("path")
	await joy(JOY_BUTTON_X)
	await create_timer(1.0).timeout
	await shot("p6_rooms_erase")
	G.state.turn = 6
	d.chest.coins = 20
	d.opened = true
	ed.pending_issues = G.roomIssues(G.ghostWalk(d, 10, 0), d)
	ed._trial_done()
	await shot("p7_found")
	if ed.talk != null:
		ed._talk_done("improve")
	await shot("p7b_found")
	ed.grid.cursor = -1
	for x in Core.PART_STEPS:
		G.state.unlocks[x.id] = 1
	ed.open_tricks()
	await shot("p8_tricks")
	for k in ["light", "home", "parts", "chain"]:
		ed.sim_view._on_tab(k)
		await shot("p8_tricks_" + k)
	quit()
