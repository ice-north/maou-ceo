extends SceneTree
# ダンジョンのテスターのたしかめ：セーブを書かない・書き出し→読みこみで同じ・まちがった形は何も変えない・
# 1か月うごかす・Lvとお題の差しかえはテスターの中だけ。引数にフォルダーをわたすと写真もとる（xvfb-run で）。
# godot --headless --path godot --script res://tests/tester_test.gd

const G = preload("res://scripts/core/game_core.gd")
const Core = preload("res://scripts/core/company_core.gd")
const UI = preload("res://scripts/ui/ui.gd")
const Tester = preload("res://scripts/ui/tester_screen.gd")

var passed := 0
var failed := 0

func check(ok: bool, name: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		print("NG ", name)

func shot(dir: String, name: String) -> void:
	if dir == "":
		return
	for i in 8:
		await process_frame
	get_root().get_texture().get_image().save_png("%s/%s.png" % [dir, name])
	print("shot ", name)

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var dir: String = args[0] if args.size() else ""
	if FileAccess.file_exists(Tester.TESTER_PATH):
		DirAccess.remove_absolute(Tester.TESTER_PATH)
	get_root().size = Vector2i(1280, 720)
	var holder := Control.new()
	holder.theme = UI.theme()
	holder.size = Vector2(1280, 720)
	get_root().add_child(holder)
	var t := Tester.new()
	t.size = Vector2(1280, 720)
	holder.add_child(t)
	await process_frame
	check(not G.saveReady, "テスターはセーブしない")
	check(G.state.dungeons.size() == 1 and G.state.dungeons[0].kind == "cave", "洞くつのダンジョンができる")
	check(Core.partUnlocked(G.state, "trap") and Core.partUnlocked(G.state, "secret") and Core.partUnlocked(G.state, "tunnel"), "すべてのパーツが使える")
	await shot(dir, "t1_tester")
	# おてほんを置いて、宝としかけを変える
	var d: Dictionary = t.dungeon()
	G.coreOp("templateRooms", [d.id, "loop"])
	d.chest.sword = 3
	G.state.forge.trap = 2
	t.months = 5
	t._changed()
	var before := JSON.stringify(t.export_data())
	# まちがった形は読まず、何も変えない
	check(not t.import_data({"kind": "cave", "size": 9, "rooms": []}), "大きさがちがう形は読まない")
	check(not t.import_data({"kind": "cave", "size": 1, "rooms": [[99999, "path"]]}), "外のマスは読まない")
	check(not t.import_data({"kind": "cave", "size": 1, "rooms": [[3, "dragon"]]}), "知らないパーツは読まない")
	check(not t.import_data(null), "空は読まない")
	check(JSON.stringify(t.export_data()) == before, "まちがった形で何も変わらない")
	# 書き出し→読みこみで同じ
	var data = JSON.parse_string(before)
	t.build("tower", 2)
	check(t.import_data(data), "書き出した形を読める")
	check(JSON.stringify(t.export_data()) == before, "書き出し→読みこみで同じ")
	check(t.months == 5 and G.state.forge.trap == 2 and t.dungeon().chest.sword == 3, "月・きたえ・宝ももどる")
	# 保存したファイルから読みなおせる
	t.save()
	check(JSON.stringify(t._load_saved()) == JSON.stringify(JSON.parse_string(before)), "テストのダンジョンを残せる")
	# Lvとお題の差しかえ
	t.level = 6
	t.theme_id = "fighter"
	t._changed()
	check(G.adventurerLevel(t.dungeon()) == 6, "冒険者のLvをえらべる")
	check(Core.monthTheme(G.state).id == "fighter", "お題をえらべる")
	await shot(dir, "t2_tester_set")
	# 1か月うごかす
	t.visitors = 20
	t.run()
	check(t.result != null and not t.result.get("closed", false) and t.result.visitors == 20, "1か月うごかせる")
	check(t.overlay != null, "巡回観察が開く")
	check(t.overlay.mode == "iso", "テスターの巡回は斜め")
	t.overlay.time = 14.0
	await shot(dir, "t3_tester_patrol")
	t.overlay._toggle_mode()
	check(t.overlay.mode == "flat", "真上に切りかえられる")
	await shot(dir, "t3b_tester_patrol_flat")
	t.overlay._toggle_mode()
	t.overlay._fit_iso(true)
	await shot(dir, "t3c_tester_patrol_whole")
	t._close_overlay()
	# 廃墟と塔でも斜めで見られる
	var keep := JSON.stringify(t.export_data())
	for k in ["ruin", "tower"]:
		t.build(k, 3)
		if k == "tower":
			G.coreOp("templateRooms", [t.dungeon().id, "loop"])
		t._changed()
		t.run()
		check(t.overlay != null and t.overlay.walls.size() > 0, "%sの巡回を斜めで見られる" % k)
		t.overlay.time = 12.0
		await shot(dir, "t3d_patrol_%s" % k)
		t._close_overlay()
	t.import_data(JSON.parse_string(keep))
	t._changed()
	t.run()
	t._close_overlay()
	t.render()
	await shot(dir, "t4_tester_result")
	t._open_rooms()
	await shot(dir, "t5_tester_rooms")
	t._close_overlay()
	t.export_data()
	t.share_text = JSON.stringify(t.export_data())
	t.render()
	await shot(dir, "t6_tester_share")
	holder.queue_free()
	await process_frame
	check(G.testerLevel == 0 and Core.testerTheme == "", "とじるとLvとお題がもどる")
	DirAccess.remove_absolute(Tester.TESTER_PATH)
	print("tester_test: %d passed, %d failed" % [passed, failed])
	quit(1 if failed else 0)
