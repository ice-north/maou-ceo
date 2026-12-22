extends SceneTree
# 社員3人の道と、ふえた道具の画面の写真（確認用）。セーブは MemoryStorage。
#   xvfb-run godot --path godot --script res://tests/story3_shot.gd -- <出力フォルダ>
const G = preload("res://scripts/core/game_core.gd")
const Core = preload("res://scripts/core/company_core.gd")
const Storage = preload("res://scripts/core/company_storage.gd")
const Story = preload("res://scripts/story/story.gd")

var out := "user://"

func shot(name: String, frames := 8) -> void:
	for i in frames:
		await process_frame
	root.get_texture().get_image().save_png("%s/%s.png" % [out, name])
	print("shot ", name)

func put(d: Dictionary, x: int, y: int, part: String) -> void:
	d.rooms[y * Core.GRID_W + x] = part

func _init() -> void:
	_go.call_deferred()

func _go() -> void:
	out = OS.get_cmdline_user_args()[0]
	G.storage = Storage.MemoryStorage.new()
	var app = load("res://scenes/main.tscn").instantiate()
	root.add_child(app)
	await process_frame
	app.screen.leave()
	app.screen.leave()
	await create_timer(0.8).timeout
	app._on_slot(1)
	var game = app.screen
	while not game.map.map_ready:
		await process_frame
	var s: Dictionary = G.state
	s.introSeen = true
	for t in Story.talks():
		s.talksSeen.append(t.id)
	for k in s.unlocks:
		s.unlocks[k] = 1
	s.maka = 9000
	s.material = 900
	var city: Dictionary = s.map.cities[0]
	for r in range(60, 200, 10):
		for a in 16:
			var p := Vector2(city.x, city.y) + Vector2.from_angle(a * TAU / 16) * r
			if s.dungeons.is_empty() and G.isLand({"x": p.x, "y": p.y}) and G.cityAccess(p.x, p.y) != null:
				game._on_guide()
				game._arm_build()
				game._on_build_point(p)
	var d: Dictionary = s.dungeons[0]
	# 道えらび（ポヨン・ゴブリン・魔女）
	for race in ["ゴブリン", "魔女"]:
		s.people.append(Core.makePerson(s, {"name": {"ゴブリン": "ズック", "魔女": "メイア"}[race], "race": race, "level": 4, "wage": 5}))
	for who in Core.PATH_IDS:
		Core.storyPerson(s, who).level = 4
		game.open_path_choice(who)
		await shot("p_%s" % who)
		game._close_overlay()
	game.open_view("admin", "people")
	await shot("p_admin")
	game.view._scroll.scroll_vertical = 700
	await shot("p_admin2")
	game.open_view("admin", "licenses")
	await shot("p_license")
	game._close_view() if game.has_method("_close_view") else game.view.closed.emit()
	for w in [["slime", "guard"], ["goblin", "wind"], ["witch", "trick"]]:
		G.coreOp("choosePath", [Core.storyPerson(s, w[0]).id, w[1]])
	# ゴブリンと魔女の会話（1行おき）
	for tid in ["goblinMeet", "goblinWish", "goblinWorry", "goblinPath", "goblinWind", "goblinShow", "witchMeet"]:
		var tv = load("res://scripts/ui/talk_view.gd").new()
		tv.state = s
		tv.scene = not (tid.ends_with("Meet") or tid.ends_with("Wish"))
		tv.lines = load("res://scripts/story/story.gd").talkLines({"id": tid, "scene": tv.scene}, s)
		game.add_child(tv)
		for ix in range(1, tv.lines.size(), 2):
			tv.index = ix
			tv._show()
			tv._text.finish()
			await shot("t_%s_%d" % [tid, ix], 3)
		tv.queue_free()
	# 道具をならべたダンジョン
	d.rooms = Core.defaultRooms()
	d.bossId = Core.storyPerson(s, "slime").id
	for e in [[4, 11, "plaza"], [8, 5, "wind_r"], [8, 13, "wind_l"], [10, 14, "sticky"], [13, 7, "trap"], [12, 9, "mirage"], [7, 8, "stage"], [9, 5, "bench"]]:
		put(d, e[0], e[1], e[2])
	for k in ["slime", "rat", "bat", "snake", "spider", "zombie", "skeleton", "ghost", "gargoyle"]:
		d.garrison[k + ":lv1"] = 2
	d.chest.coins = 6
	d.chest.potion = 3
	game.open_rooms(d)
	await shot("e_rooms")
	var ed = game.overlay
	ed._pick("wind_r")
	ed._pick("wind_r")
	await shot("e_wind")
	ed._pick("stage")
	ed.info.scroll_to_line(16)
	await shot("e_chain")
	ed._trial()
	for i in 6:
		await shot("e_trial%d" % i, 70)
	ed._open_iso()
	for i in 3:
		await shot("e_iso%d" % i, 80)
	if ed.iso_view != null:
		ed.iso_view.closed.emit()
	ed.closed.emit()
	# 月末のひとこと（ボスが育って、月給が上がる月）
	s.lord.power = 5000
	Core.person(s, d.bossId).xp = 47
	d.opened = true
	s.turn = 9
	game.refresh()
	game._on_month()
	await shot("r_report", 20)
	quit()
