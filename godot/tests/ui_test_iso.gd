extends SceneTree
# 巡回観察の「斜めで見る」のたしかめ。ボタンを本当に押して、表示の切りかえ・カメラ・再生を見る。セーブは MemoryStorage。
# 使い方：godot --headless --path godot --script res://tests/ui_test_iso.gd
# 写真もとるとき：xvfb-run -a godot --path godot --script res://tests/ui_test_iso.gd -- <出力フォルダー>
const G = preload("res://scripts/core/game_core.gd")
const Core = preload("res://scripts/core/company_core.gd")
const Storage = preload("res://scripts/core/company_storage.gd")
const Iso = preload("res://scripts/ui/patrol_iso.gd")

var failures := 0
var passed := 0
var out := ""

func check(ok: bool, what: String) -> void:
	if ok:
		passed += 1
	else:
		failures += 1
		printerr("ちがう：" + what)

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

func shot(name: String, frames := 6) -> void:
	for i in frames:
		await process_frame
	if out != "":
		root.get_texture().get_image().save_png("%s/%s.png" % [out, name])
		print("shot ", name)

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
	check(G.state.dungeons.size() == 1, "ダンジョンを建てられる")
	await close_talks(game)
	var d: Dictionary = G.state.dungeons[0]
	game.open_rooms(d)
	await process_frame
	game.overlay._command("simple")
	game.overlay.closed.emit()
	await process_frame
	G.buyMonsters("slime:lv1", 5)
	G.deployMonsters(d, "slime:lv1", 5)
	G.placeTreasure(d, "coins", 2)

	# 方眼 → 画面 → 方眼で、もとにもどる
	var cam := {"zoom": 1.7, "x": 123.0, "y": -45.0}
	var ok := true
	for g in [Vector2(0, 0), Vector2(3.5, 7.25), Vector2(19, 2), Vector2(-4, 11.5)]:
		var back: Vector2 = Iso.isoGrid(cam, Iso.isoPoint(cam, g.x, g.y))
		ok = ok and back.distance_to(g) < 1e-6
	check(ok, "isoPoint の行きと帰りが合う")
	check(Iso.isoPoint(cam, 1, 0).x > Iso.isoPoint(cam, 0, 0).x and Iso.isoPoint(cam, 0, 1).x < Iso.isoPoint(cam, 0, 0).x and Iso.isoPoint(cam, 1, 1).y > Iso.isoPoint(cam, 0, 0).y, "右のマスは右下へ、下のマスは左下へ")
	check(Iso.isoFacing(0, 0) == "down" and Iso.isoFacing(5, 1) == "right" and Iso.isoFacing(-5, 1) == "left" and Iso.isoFacing(1, -1) == "up" and Iso.isoFacing(1, 1) == "down", "動く向きから絵の向きをえらぶ")

	# 開く：ふだんは真上。切りかえのボタンで斜めに、もう一度で真上に
	game.open_patrol(d, G.forecastMonth(d), "予想")
	await process_frame
	var pv = game.overlay
	check(pv.patrolMode == "flat", "ふだんは真上で開く")
	var view_b := find_button(pv, "斜めで見る")
	check(view_b != null, "「斜めで見る」のボタンがある")
	check(find_button(pv, "全体") != null and not find_button(pv, "全体").visible, "真上のときは、カメラのボタンを出さない")
	await shot("iso_00_flat")
	view_b.pressed.emit()
	check(pv.patrolMode == "iso" and view_b.text == "真上で見る", "押すと斜めになり、ボタンは「真上で見る」になる")
	check(find_button(pv, "全体").visible and find_button(pv, "＋").visible and find_button(pv, "追う").visible, "斜めのときは、カメラのボタンが出る")
	check(pv.isoWallList.size() > 0, "掘ったマスのまわりに壁のブロックがある")
	var dug_wall := false
	for w in pv.isoWallList:
		if d.rooms[int(w.y) * Core.GRID_W + int(w.x)] != "" and d.rooms[int(w.y) * Core.GRID_W + int(w.x)] != "tunnel" and w.x >= 0 and w.y >= 0:
			dug_wall = true
	check(not dug_wall, "掘ったマスには壁を置かない")
	# 小さなダンジョンは全体が入る
	var all_in := true
	for r in pv.plan.map.rooms:
		var q: Vector2 = Iso.isoPoint(pv.isoCam, r.x + 0.5, r.y + 0.5)
		all_in = all_in and Rect2(Vector2.ZERO, pv.board.size).has_point(q)
	check(all_in and not pv.isoFollowOn, "小さなダンジョンは全体が入り、追わない")
	# 拡大・縮小
	var z0: float = pv.isoCam.zoom
	find_button(pv, "＋").pressed.emit()
	check(pv.isoCam.zoom > z0, "＋で拡大")
	find_button(pv, "−").pressed.emit()
	check(absf(pv.isoCam.zoom - z0) < 1e-6, "−でもどる")
	var wheel := InputEventMouseButton.new()
	wheel.button_index = MOUSE_BUTTON_WHEEL_UP
	wheel.pressed = true
	wheel.position = Vector2(300, 200)
	var before: Vector2 = Iso.isoGrid(pv.isoCam, wheel.position)
	pv.isoBoardInput(wheel)
	check(pv.isoCam.zoom > z0 and Iso.isoGrid(pv.isoCam, wheel.position).distance_to(before) < 1e-6, "ホイールで、マウスの所を中心に拡大")
	# 追う・全体・ドラッグ
	find_button(pv, "追う").pressed.emit()
	check(pv.isoFollowOn, "「追う」で冒険者を追う")
	pv.time = 6.0
	var cam0: Dictionary = pv.isoCam.duplicate()
	for i in 20:
		await process_frame
	if pv.isoAdventurerPoints().size():
		check(pv.isoCam.x != cam0.x or pv.isoCam.y != cam0.y, "追っているあいだ、カメラが動く")
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	pv.isoBoardInput(press)
	check(not pv.isoFollowOn, "ドラッグを始めると、追うのをやめる")
	var move := InputEventMouseMotion.new()
	move.relative = Vector2(30, -12)
	cam0 = pv.isoCam.duplicate()
	pv.isoBoardInput(move)
	check(absf(pv.isoCam.x - cam0.x - 30) < 1e-6 and absf(pv.isoCam.y - cam0.y + 12) < 1e-6, "ドラッグでカメラが動く")
	press.pressed = false
	pv.isoBoardInput(press)
	find_button(pv, "全体").pressed.emit()
	check(absf(pv.isoCam.zoom - z0) < 1e-6 and not pv.isoFollowOn, "「全体」で全体が入る大きさにもどる")
	# 斜めのまま最後まで再生できる（とちゅうの時刻をひとつずつ描く）
	await shot("iso_01_cave_start")
	var steps := 40
	for i in steps + 1:
		pv.time = pv.plan.duration * i / steps
		pv.paused = true
		await process_frame
		if i == steps / 3:
			await shot("iso_02_cave_mid", 2)
	check(pv.time == pv.plan.duration, "斜めでも最後まで再生できる")
	await shot("iso_03_cave_end", 2)
	find_button(pv, "真上で見る").pressed.emit()
	check(pv.patrolMode == "flat" and not find_button(pv, "全体").visible, "「真上で見る」でもどる")
	pv.closed.emit()
	await process_frame

	# 外から、はじめのモードをえらべる（テスターは斜めで開く）。塔・廃墟・大きなダンジョンでも描ける
	var Patrol = load("res://scripts/ui/patrol_view.gd")
	for kind in ["tower", "ruin", "big"]:
		var d2: Dictionary = d.duplicate(true)
		if kind == "ruin":
			d2.kind = "ruin"
			d2.rooms = Core.ruinRooms()
		elif kind == "tower":
			d2.kind = "tower"
			d2.rooms = Core.defaultRooms()
		else:
			d2.size = 3
			d2.rooms = Core.defaultRooms()
			var e: int = d2.rooms.find("entrance")
			# 右下のすみまで長い通路をのばす（全体を入れると小さくなりすぎる形）
			var far := 0
			for i in d2.rooms.size():
				if d2.rooms[i] != "":
					far = maxi(far, i)
			var fx := far % Core.GRID_W
			var fy := far / Core.GRID_W
			for x in range(fx, 39):
				d2.rooms[fy * Core.GRID_W + x] = "path" if d2.rooms[fy * Core.GRID_W + x] == "" else d2.rooms[fy * Core.GRID_W + x]
			for y in range(fy, 39):
				d2.rooms[y * Core.GRID_W + 38] = "path"
			check(e >= 0, "おてほんに入口がある")
		var p = Patrol.new()
		p.input = G.patrolInput(d2, G.forecastMonth(d2), null)
		p.title = "斜めのたしかめ：" + kind
		p.size = Vector2(1280, 720)
		p.patrolMode = "iso"
		game.add_child(p)
		await process_frame
		check(p.patrolMode == "iso" and find_button(p, "真上で見る") != null, "%s：はじめから斜めで開ける" % kind)
		if kind == "big":
			check(p.isoFollowOn and absf(p.isoCam.zoom - Iso.ISO_NEAR_TILE / Iso.ISO_TW) < 1e-6, "大きなダンジョンは、入口のそばを大きく見せて冒険者を追う")
			var en: Dictionary = p.plan.map.rooms[0]
			check(Iso.isoPoint(p.isoCam, en.x + 0.5, en.y + 0.5).distance_to(p.board.size / 2) < 1.0, "はじめは入口がまん中")
		p.paused = true
		for i in 13:
			p.time = p.plan.duration * i / 12
			await process_frame
			if i == 4:
				await shot("iso_10_%s_mid" % kind, 2)
		if kind == "big":
			find_button(p, "全体").pressed.emit()
			await shot("iso_11_big_whole", 2)
		p.queue_free()
		await process_frame

	if failures:
		printerr("斜めの巡回観察のたしかめ：%d件ちがいました（通った %d）" % [failures, passed])
	else:
		print("斜めの巡回観察のたしかめ：すべて通りました（%d）" % passed)
	quit(1 if failures else 0)
