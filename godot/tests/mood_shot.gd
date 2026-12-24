extends SceneTree
# 気持ちの吹き出しの写真（確認用）。吹き出しが いちばん多く出ている時刻と、種類ごとの時刻で止めて撮る。セーブは MemoryStorage。
#   xvfb-run godot --path godot --script res://tests/mood_shot.gd -- <出力フォルダ> [plan：図面だけ]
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
	# 掘る手ごたえ：ドラッグで4マス掘ったところ（いま掘ったマス〜少し前のマス）・置いた光・岩の火花
	ed._stroke_start()
	for x in [11, 12, 13, 14]:
		ed._paint(5 * Core.GRID_W + x, false)
	ed._pick("treasure")
	ed._paint(4 * Core.GRID_W + 17, false)
	ed._pick("path")
	ed._stroke_end()
	ed.grid.set_process(false)
	var frames := [0.02, 0.07, 0.13, 0.2, 0.3, 0.42]
	for n in frames.size():
		var t: float = frames[n]
		ed.grid.fx = [{"cell": 9 * Core.GRID_W + 10 - Core.GRID_W, "kind": "rock", "t": t * 0.8}, {"cell": 4 * Core.GRID_W + 17, "kind": "put", "t": t}]
		for k in 4:
			ed.grid.fx.append({"cell": 5 * Core.GRID_W + 11 + k, "kind": "dig", "t": t + (3 - k) * 0.08})
		ed.grid.fx = ed.grid.fx.filter(func(e): return e.t < ed.grid.FX_TIME[e.kind])
		ed.grid.fx_layer.queue_redraw()
		await shot("f_%d" % n)
	ed.grid.fx = []
	ed.grid.set_process(true)
	ed._undo()
	# 図面：そのまま・掘れる所・置けない所・巣をえらんだとき・色分け
	await shot("d_plan")
	for h in [["path", 13, 4, "dig"], ["treasure", 10, 9, "put"], ["torch", 10, 11, "bad"], ["lair", 11, 9, "lair"], ["trap", 11, 9, "trap"]]:
		ed._pick(h[0])
		var c: int = h[2] * Core.GRID_W + h[1]
		if h[3] == "bad":
			c = int(d.rocks[0]) if d.rocks.size() else c
		ed.grid.hover = c
		ed._hover(c)
		ed.grid.queue_redraw()
		await shot("d_" + h[3])
	ed.grid.hover = -1
	ed._pick("path")
	ed._toggle_lens("comfort")
	await shot("d_comfort")
	ed._toggle_lens("comfort")
	for kd in ["tower", "ruin"]:
		d.kind = kd
		ed.grid.kind = kd
		ed._refresh()
		await shot("d_" + kd)
	d.kind = "cave"
	ed.grid.kind = "cave"
	ed._refresh()
	# 使えるパーツがそろって、いろいろ置いた形（左の欄は3列）
	var keep: Array = d.rooms.duplicate()
	for who in [["ゴブリン", "ズック", "goblin", "show"], ["魔女", "メイア", "witch", "trick"]]:
		s.people.append(Core.makePerson(s, {"name": who[1], "race": who[0], "level": 4, "wage": 5}))
		G.coreOp("choosePath", [Core.storyPerson(s, who[2]).id, who[3]])
	for st in Core.PART_STEPS:
		s.unlocks[st.id] = 1
	var nth := 0
	var spots: Array = range(d.rooms.size()).filter(func(i): return d.rooms[i] == "path" and i % 2 == 0)
	for part in Core.roomParts:
		if not part in ["path", "entrance", "boss", "treasure", "lair", "torch"] and nth * 3 < spots.size():
			d.rooms[spots[nth * 3]] = part
			nth += 1
	ed._pick("stage")
	await shot("d_all")
	ed._set_tab("いごこち")
	await shot("d_tab_comfort")
	ed._set_tab("おてほん")
	await shot("d_tab_cmds")
	d.rooms = keep
	if OS.get_cmdline_user_args().has("plan"):  # 図面だけ
		quit()
		return
	ed._refresh()
	ed._trial()
	var v = ed.sim_view
	if v == null:
		print("だめ：シミュレーションが始まらない")
		quit(1)
		return
	v.set_process(false)
	var best := 0
	var many := 0.0
	for k in int(v.plan.duration * 4):
		var n: int = v.plan.adventurers.filter(func(a): return not Mood.at(a, k / 4.0).is_empty()).size()
		if n > best:
			best = n
			many = k / 4.0
	for m in ["iso", "flat"]:
		if v.mode != m:
			v._toggle_mode()
		for t in [["early", 5.0], ["many", many]]:
			v.time = t[1]
			v._process(0.0)
			await shot("s_%s_%s" % [m, t[0]])
	v.closed.emit()
	# 巡回観察（魔物あり）も、3Dと2D
	var pv = load("res://scripts/ui/patrol_view.gd").new()
	pv.input = G.patrolInput(d, G.forecastMonth(d))
	pv.title = "巡回"
	pv.size = ed.size
	ed.add_child(pv)
	pv.set_process(false)
	for m in ["iso", "flat"]:
		if pv.mode != m:
			pv._toggle_mode()
		pv.time = 14.0
		pv._process(0.0)
		await shot("p_" + m)
	pv.queue_free()
	ed.info.scroll_to_line(0)
	await shot("m_result")
	quit()
