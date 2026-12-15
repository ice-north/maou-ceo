extends SceneTree
# 画面の写真をとる（試作の確認用）：godot --path godot-trial --script res://tests/shot.gd -- <出力.png> [trial]
func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var out: String = args[0] if args.size() else "user://shot.png"
	var main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	for i in 10:
		await process_frame
	if args.size() > 1 and args[1] == "trial":
		main._trial()
		for i in 150:
			await process_frame
	elif args.size() > 1 and args[1] == "loop":
		main._command("loop")
		for i in 5:
			await process_frame
	root.get_texture().get_image().save_png(out)
	quit()
