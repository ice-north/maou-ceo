extends SceneTree
# 気持ちの吹き出しの写真（確認用）。吹き出しが いちばん多く出ている時刻と、種類ごとの時刻で止めて撮る。セーブは MemoryStorage。
#   xvfb-run godot --path godot --script res://tests/mood_shot.gd -- <出力フォルダ>
const G = preload("res://scripts/core/game_core.gd")
const Core = preload("res://scripts/core/company_core.gd")
const Storage = preload("res://scripts/core/company_storage.gd")
const Story = preload("res://scripts/story/story.gd")
const Mood = preload("res://scripts/mood_bubble.gd")

var out := "user://"

func shot(name: String) -> void:
	for i in 6:
		await process_frame
	root.get_texture().get_image().save_png("%s/%s.png" % [out, name])
	print("shot ", name)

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
	# 部屋・行き止まり・長くて暗い細道・泉・宝が ひととおりある形
	var g: Array = Core.emptyRooms()
	for e in [[0, 9, 1, 1, "entrance"], [1, 9, 4, 1, "path"], [5, 7, 4, 4, "path"], [6, 6, 1, 1, "torch"], [9, 9, 9, 1, "path"], [17, 3, 1, 6, "path"], [9, 3, 8, 1, "path"], [5, 2, 4, 3, "path"], [5, 2, 1, 1, "treasure"], [7, 1, 1, 1, "torch"],
			[12, 10, 1, 4, "path"], [7, 11, 1, 4, "path"], [4, 15, 4, 3, "path"], [4, 17, 1, 1, "spring"], [6, 14, 1, 1, "torch"], [8, 16, 5, 1, "path"], [12, 14, 1, 2, "path"], [15, 10, 1, 4, "path"], [14, 13, 3, 3, "path"], [15, 15, 1, 1, "boss"], [2, 10, 1, 4, "path"], [8, 7, 1, 1, "lair"]]:
		for y in range(e[1], e[1] + e[3]):
			for x in range(e[0], e[0] + e[2]):
				g[y * Core.GRID_W + x] = e[4]
	d.rooms = g
	d.bossId = s.people[0].id
	d.garrison = {"slime:lv1": 2}
	d.chest.coins = 20
	game.open_rooms(d)
	var ed = game.overlay
	ed._trial()
	var plan: Dictionary = ed.grid.trial_plan
	if plan.is_empty():
		print("だめ：ためしに営業が始まらない")
		quit(1)
		return
	print("moods ", ed.moods, " duration ", plan.duration)
	ed.grid.trial_paused = true
	var times := {}
	var best := 0
	for k in int(plan.duration * 4):
		var t := k / 4.0
		var n := 0
		for a in plan.adventurers:
			var m := Mood.at(a, t)
			if not m.is_empty() and m[1] >= 1.0:
				n += 1
				times[m[0]] = t
		if n > best:
			best = n
			times["many"] = t
	for id in times:
		ed.grid.trial_time = times[id]
		await shot("m_%s" % id)
	ed._open_iso()
	var v = ed.iso_view
	v.set_process(false)
	for m in ["iso", "top"]:
		v.mode = m
		v._fit() if v.has_method("_fit") else null
		for id in ["many", "treasure", "dark"]:
			if times.has(id):
				v.time = times[id]
				v.board.queue_redraw()
				await shot("m_%s_%s" % [m, id])
	v.closed.emit()
	ed.info.scroll_to_line(0)
	await shot("m_result")
	quit()
