extends SceneTree
# 「中を作る」画面の写真をとる（確認用）。セーブは MemoryStorage に書くので、本物のセーブはさわらない。
#   xvfb-run -a godot --path godot --script res://tests/ui_shot_editor.gd -- <出力フォルダ>
const G = preload("res://scripts/core/game_core.gd")
const Core = preload("res://scripts/core/company_core.gd")
const Storage = preload("res://scripts/core/company_storage.gd")

var out := "user://"

func shot(name: String, frames := 6) -> void:
	for i in frames:
		await process_frame
	root.get_texture().get_image().save_png("%s/%s.png" % [out, name])
	print("shot ", name)

func close_talks(game) -> void:
	for n in 20:
		if game.talk_view == null:
			return
		game.talk_view.closed.emit()
		await process_frame

func cell(x: int, y: int) -> int:
	return y * Core.GRID_W + x

func _init() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size():
		out = args[0]
	G.storage = Storage.MemoryStorage.new()
	var app = load("res://scenes/main.tscn").instantiate()
	root.add_child(app)
	await process_frame
	app._on_slot(1)
	var game = app.screen
	await close_talks(game)
	game._on_guide()
	game._arm_build()
	var city: Dictionary = G.state.map.cities[0]
	for r in range(40, 200, 10):
		for a in 16:
			var p := Vector2(city.x, city.y) + Vector2.from_angle(a * TAU / 16) * r
			if not G.state.dungeons.size() and G.isLand({"x": p.x, "y": p.y}) and G.cityAccess(p.x, p.y) != null:
				game._on_build_point(p)
	await close_talks(game)
	var d: Dictionary = G.state.dungeons[0]
	G.state.material = 900
	G.state.maka = 9000
	game.open_rooms(d)
	await shot("e01_empty")
	var ed = game.overlay
	ed._command("loop")
	await shot("e02_loop_no_monsters")
	# すべてのパーツを知っていることにして、いろいろ置く
	for step in Core.PART_STEPS:
		G.state.unlocks[step.id] = 1
	var key: String = G.monsterRanks()[0]
	G.buyMonsters(key, 14)
	G.deployMonsters(d, key, 14)
	G.placeTreasure(d, "silver", 3)
	var floors: Array = []
	for i in d.rooms.size():
		if d.rooms[i] == "path":
			floors.append(i)
	var put := {"lair": [floors.size() / 2, floors.size() / 2 + 3], "torch": [2, floors.size() / 3], "guard": [floors.size() - 4], "bench": [5], "decor": [8], "spring": [floors.size() - 8], "sign": [11]}
	for part in put:
		ed._pick(part)
		for k in put[part]:
			ed.grid.press(floors[clampi(k, 0, floors.size() - 1)])
	# 行き止まりの長いわき道（課題が出やすい）
	ed._pick("path")
	var done := false
	for f in floors:
		for dir in [1, -1, Core.GRID_W, -Core.GRID_W]:
			var ok := not done
			for k in range(1, 8):
				var c: int = f + dir * k
				if c < 0 or c >= d.rooms.size() or c % Core.GRID_W < 1 or c % Core.GRID_W > 18 or c / Core.GRID_W < 1 or c / Core.GRID_W > 18 or d.rooms[c] != "" or d.rocks.has(c) or d.rocks.has(float(c)):
					ok = false
				elif k > 1:
					for side in [1, -1, Core.GRID_W, -Core.GRID_W]:
						if side != dir and side != -dir and d.rooms[c + side] != "":
							ok = false
			if ok:
				ed.grid.press(f + dir)
				ed.grid.drag_to(f + dir * 7)
				ed.grid.release()
				done = true
	print("わき道 ", done)
	G.buyMonsters(key, 16)
	G.deployMonsters(d, key, 16)
	ed._refresh()
	await shot("e03_parts")
	ed.comfort_btn.pressed.emit()
	await shot("e04_comfort")
	ed.flow_btn.pressed.emit()
	await shot("e05_flow")
	ed.flow_btn.pressed.emit()
	ed.trial_btn.pressed.emit()
	await shot("e06_trial", 150)
	ed.grid.stop_trial(true)
	await shot("e07_issues")
	if ed.issue_buttons.size():
		ed.issue_buttons[0].pressed.emit()
	await shot("e08_issue_focus")
	ed._pick("path")
	for c in d.rooms.size():
		if d.rooms[c] == "" and c % Core.GRID_W > 0 and c % Core.GRID_W < 19 and c / Core.GRID_W > 0 and c / Core.GRID_W < 19 and d.rooms[c + 1] == "path" and not d.rocks.has(c) and not d.rocks.has(float(c)):
			ed.grid.press(c)
			ed.grid.release()
			break
	await shot("e09_stale")
	ed.grid.move_cursor(0, 0)
	await shot("e10_keyboard")
	ed.closed.emit()
	await process_frame
	# 塔と廃墟の見た目（絵だけ見る。形はそのまま）
	for kind in ["tower", "ruin"]:
		d.kind = kind
		d.rocks = []
		game.open_rooms(d)
		await shot("e11_" + kind)
		game.overlay.closed.emit()
		await process_frame
	# 大きいダンジョン（40×40）でも枠に収まるか
	d.kind = "cave"
	d.size = 3
	game.open_rooms(d)
	game.overlay.comfort_btn.pressed.emit()
	await shot("e12_large")
	game.overlay.closed.emit()
	await process_frame
	quit()
