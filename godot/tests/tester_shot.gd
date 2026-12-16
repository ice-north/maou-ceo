extends SceneTree
# テスターの画面の写真をとる（確認用）。セーブは MemoryStorage。
#   xvfb-run godot --path godot --script res://tests/tester_shot.gd -- <出力フォルダ>
const G = preload("res://scripts/core/game_core.gd")
const Storage = preload("res://scripts/core/company_storage.gd")
const T = preload("res://scripts/core/tester_core.gd")

var out := "user://"

func shot(name: String, frames := 8) -> void:
	for i in frames:
		await process_frame
	root.get_texture().get_image().save_png("%s/%s.png" % [out, name])
	print("shot ", name)

func _init() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size():
		out = args[0]
	G.storage = Storage.MemoryStorage.new()
	var app = load("res://scenes/main.tscn").instantiate()
	root.add_child(app)
	await shot("tester_00_title", 20)
	app.show_tester()
	var view = app.screen
	await shot("tester_01_empty")
	view.testerClick("edit", "")
	view.overlay._command("loop")
	await shot("tester_02_rooms")
	view.overlay.closed.emit()
	view.testerClick("mon:bat", 1)
	view.testerClick("level", 4)
	view.testerClick("theme", "fighter")
	view.testerClick("visitors", 40)
	view.testerClick("run", "")
	await shot("tester_03_patrol", 120)
	view.overlay.closed.emit()
	view.testerClick("export", "")
	await shot("tester_04_result")
	view.testerClick("kind", "tower")
	await shot("tester_05_ask")
	view.testerButton("askYes").pressed.emit()
	view.testerClick("kind", "ruin")
	await shot("tester_06_ruin")
	view.share.text = "まちがい"
	view.testerClick("import", "")
	await shot("tester_07_bad")
	quit()
