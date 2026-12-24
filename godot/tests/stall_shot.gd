extends SceneTree
# 売店の画面の写真（中を作る・店の詳細・巡回・月のけっか。確認用）。セーブは MemoryStorage。
#   xvfb-run godot --path godot --script res://tests/stall_shot.gd -- <出力フォルダ>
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
	G.giveFirstStore = false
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
	d.rooms = Core.defaultRooms()
	for e in [[4, 11, "path"], [8, 5, "trap"], [6, 13, "trap"], [7, 13, "trap"], [8, 13, "stall"], [9, 5, "bench"]]:
		put(d, e[0], e[1], e[2])
	d.bossId = Core.storyPerson(s, "slime").id
	d.clerkId = Core.storyPerson(s, "goblin").id
	d.stallPrice = "normal"
	for k in ["slime", "rat", "bat", "snake", "spider", "skeleton"]:
		d.garrison[k + ":lv1"] = 2
	d.chest.coins = 9
	d.opened = true
	game.open_rooms(d)
	var ed = game.overlay
	ed._pick("stall")
	await shot("e_stall")
	ed.closed.emit()
	s.turn = 9
	s.selected = {"type": "dungeon", "id": d.id}
	game.detail_tab = "shop"
	game.refresh()
	await shot("d_shop")
	var f: Dictionary = G.forecastMonth(d)
	print("予想：来る人%d 収入%s 支出%s" % [f.visitors, f.revenue, f.expense])
	game.open_patrol(d, f, "売店のあるダンジョン")
	game.overlay.time = 14.0
	for i in 3:
		game.overlay._zoom_by(1.25) if game.overlay.has_method("_zoom_by") else null
	await shot("p_clerk", 60)
	game.overlay.closed.emit()
	game._on_month()
	if game.report_wait:
		game.overlay.closed.emit()
	print(d.last.reason)
	print("売れた%s 売上%s 仕入れ%s その他の損益%s" % [d.last.stallSold, d.last.stallSales, d.last.stallCost, s.books.pl.get("other", 0)])
	await shot("r_report", 30)
	quit()
