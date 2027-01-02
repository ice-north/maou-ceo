extends SceneTree
# 斜めの画面の見た目を、仕上げ なし（old）・あり（new）で ならべて撮る。数字は変えない。
# xvfb-run -a -s "-screen 0 1280x720x24" godot --audio-driver Dummy --path godot --resolution 1280x720 --script res://tools/iso_look.gd -- 出力のフォルダー
const T = preload("res://scripts/core/first_try.gd")
const Core = preload("res://scripts/core/company_core.gd")
const Sim = preload("res://scripts/dungeon_sim.gd")
const W := Core.GRID_W
func rich(kind: String) -> Dictionary:
	var g := Core.emptyRooms()
	g[9 * W] = "entrance"
	for r in [[1, 9, 3, 9], [4, 7, 8, 11], [9, 9, 11, 9], [12, 6, 17, 11], [6, 12, 6, 14], [6, 15, 11, 18], [12, 16, 14, 16], [15, 14, 19, 18]]:
		for y in range(r[1], r[3] + 1):
			for x in range(r[0], r[2] + 1):
				g[y * W + x] = "path"
	for e in [[5, 7, "torch"], [8, 7, "torch"], [13, 6, "torch"], [17, 6, "torch"], [6, 15, "torch"], [10, 15, "torch"], [15, 14, "torch"], [19, 14, "torch"], [15, 8, "spring"], [13, 10, "lair"], [8, 17, "lair"], [17, 16, "boss"], [18, 17, "treasure"], [16, 10, "treasure"], [10, 17, "bench"], [5, 10, "decor"]]:
		g[e[1] * W + e[0]] = e[2]
	var d := {"kind": kind, "size": 3, "rooms": g, "entranceWide": false}
	var a := Core.roomArea(d)
	var r := Sim.run({"rooms": d.rooms, "cols": a.cols, "rows": a.rows, "comfort": Core.roomComfort(d), "visitors": 20, "level": 4, "monsterPower": 30.0, "monsterCount": 8, "bossPower": 40.0, "chest": {"coins": 20}, "items": Core.chestItemsFor({"coins": 1}), "forge": {}, "seed": "look1", "dark": false, "mix": null})
	var v = Core.vitaFromSim(r)
	return {"rooms": d.rooms, "roomCols": a.cols, "roomRows": a.rows, "roomWidth": W, "lit": Core.roomComfort(d).lit, "walk": Sim.sample(r, 8), "garrison": {"slime:lv1": 4, "skeleton:lv1": 4}, "monsterTotal": 8, "monsterLoss": 0, "rocks": [], "trapKinds": {}, "bossName": "ヴェル", "bossLevel": 5, "bossRace": "魔王の一族", "clerkRace": "", "kind": kind, "monstersLeft": 8, "goodsLeft": 10, "report": {"vita": 20, "vitaKill": 5, "visitors": 20},
		"actual": {"visitors": 20, "souls": 1, "escaped": 19, "treasureTaken": 5, "monsterLoss": 0, "satisfied": 8, "pinch": 3, "stressed": 0, "bored": 0}}
func _init() -> void:
	var out: String = OS.get_cmdline_user_args()[0] + "/"
	await process_frame
	root.size = Vector2i(1280, 720)
	var PV = load("res://scripts/ui/patrol_view.gd")
	for on in [false, true]:
		PV.fancy = on
		for kind in ["cave", "ruin", "tower", "castle"]:
			var v = PV.new()
			v.size = Vector2(1280, 720)
			v.input = rich(kind)
			v.title = kind
			v.paused = true
			root.add_child(v)
			for e in [["a", 16.0, 2.6, Vector2(7, 9)], ["b", 30.0, 2.6, Vector2(15, 9)], ["c", 30.0, 1.0, Vector2(9, 11)]] if kind == "cave" else [["b", 30.0, 2.6, Vector2(15, 9)]]:
				v.time = e[1]
				v.look_at_cell(e[3].x, e[3].y, e[2])
				if e[0] == "c": v._fit_iso(true)
				var t0 := Time.get_ticks_msec()
				for i in 4: await process_frame
				root.get_viewport().get_texture().get_image().save_png(out + "%s_%s_%s.png" % [kind, e[0], "new" if on else "old"])
				print(kind, e[0], on, " ", Time.get_ticks_msec() - t0)
			v.queue_free()
			await process_frame
	quit()
