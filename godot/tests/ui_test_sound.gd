extends SceneTree
# 効果音・BGM・宝のドット絵のたしかめ（headless。音は鳴らした記録と、作った波の数字で見る）。セーブは MemoryStorage、音の設定はテスト用の別ファイル。
# 使い方：godot --headless --path godot --script res://tests/ui_test_sound.gd
const G = preload("res://scripts/core/game_core.gd")
const Core = preload("res://scripts/core/company_core.gd")
const Storage = preload("res://scripts/core/company_storage.gd")
const Sound = preload("res://scripts/ui/sound.gd")
const Pixel = preload("res://scripts/pixel_sprites.gd")
const CFG := "user://test_sound.cfg"

var failures := 0
var passed := 0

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

# 波の数字：長さ（秒）・いちばん大きい所・from〜to 秒の高さ（0をまたぐ回数から）
func pitch(buf: PackedFloat32Array, rate: int, from: float, to: float) -> float:
	var a := int(from * rate)
	var b := mini(int(to * rate), buf.size() - 1)
	var first := -1
	var last := -1
	var n := 0
	for i in range(a + 1, b):
		if buf[i - 1] < 0 and buf[i] >= 0:
			if first < 0:
				first = i
			last = i
			n += 1
	return (n - 1) * float(rate) / (last - first) if n > 1 else 0.0

func peak(buf: PackedFloat32Array) -> float:
	var m := 0.0
	for v in buf:
		m = maxf(m, absf(v))
	return m

func _init() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(CFG))
	Sound.settingsPath = CFG
	Sound.reloadSettings()
	Sound.threaded = false
	G.storage = Storage.MemoryStorage.new()

	# --- 効果音：HTML 版と同じ9つ。長さ・大きさ・高さ ---
	var names := ["coin", "absorb", "fanfare", "hit", "soul", "pop", "bell", "click", "back"]
	check(Sound.SOUND_NOTES.keys() == names, "効果音は HTML 版と同じ9つ")
	for name in names:
		var notes: Array = Sound.SOUND_NOTES[name]
		var buf := Sound.noteSamples(name)
		var want := 0.02
		var t := 0.0
		for nt in notes:
			want = t + nt[1] + 0.02
			t += nt[1] * 0.85
		var top := 0.045 if name in ["click", "back"] else 0.08
		var pk := peak(buf)
		var st := Sound.soundStream(name)
		check(buf.size() > 0 and absf(buf.size() / float(Sound.RATE) - want) < 0.001, "%s の長さ" % name)
		check(pk > top * 0.6 and pk <= top * 2.01, "%s の大きさ（%.3f）" % [name, pk])
		check(st.data.size() == buf.size() * 2 and st.mix_rate == Sound.RATE, "%s が音になる" % name)
		# 最後の音の高さ（ほかの音と重ならない後ろ半分）
		var last: Array = notes[notes.size() - 1]
		var from: float = want - 0.02 - last[1] * 0.7
		var hz: float = pitch(buf, Sound.RATE, from, want - 0.02 - last[1] * 0.15)
		check(absf(hz - last[0]) / last[0] < 0.03, "%s の最後の高さ %sHz（はかると %.0fHz）" % [name, last[0], hz])
		print("  %-8s 長さ %.3f秒  最大 %.3f  最後の高さ %.0fHz（JS %sHz・%s）" % [name, buf.size() / float(Sound.RATE), pk, hz, last[0], last[2]])
	check(absf(Sound.wave("triangle", 0.25) - 1.0) < 1e-9 and absf(Sound.wave("triangle", 0.75) + 1.0) < 1e-9 and Sound.wave("square", 0.1) == 1.0 and Sound.wave("square", 0.6) == -1.0, "波の形")

	# --- BGM の楽譜：JS の bgmBeat と同じ ---
	var b0: Array = Sound.bgmBeat(0)
	check(b0.size() == 3 and absf(b0[0][0] - 55.0) < 1e-9 and b0[0][2] == "triangle" and absf(b0[1][0] - 110.0 * pow(2, 7 / 12.0) / 2 * 1.003) < 1e-9, "BGM のはじめの拍は、低いドローン2つとベル")
	var js_h := [5, 3, 4, 5, 3, 4, 5, 3]   # (imul(step+7,2654435761)>>>0)%7 を node で出した step 0〜7
	var ok_h := true
	for s in 8:
		ok_h = ok_h and (((s + 7) * 2654435761) & 0xFFFFFFFF) % 7 == js_h[s]
	check(ok_h, "BGM のベルのならびは JS と同じ")
	check(Sound.bgmBeat(16)[0][0] == Sound.bgmHz(-4) / 2 and Sound.bgmBeat(48)[0][0] == Sound.bgmHz(-5) / 2, "BGM の和音は i→VI→iv→v")
	var t0 := Time.get_ticks_msec()
	var bgm := Sound.bgmSamples()
	var bpk := peak(bgm)
	print("  BGM  長さ %.2f秒  最大 %.3f  作る時間 %dミリ秒" % [bgm.size() / float(Sound.BGM_RATE), bpk, Time.get_ticks_msec() - t0])
	check(absf(bgm.size() / float(Sound.BGM_RATE) - Sound.BGM_STEPS * Sound.BGM_BEAT) < 0.01, "BGM の長さ")
	check(bpk > 0.01 and bpk < 0.2, "BGM は静か（最大 %.3f）" % bpk)
	check(absf(bgm[0] - bgm[bgm.size() - 1]) < 0.01, "BGM のくり返しの つなぎ目がとばない")
	var st_b := Sound.bgmStream()
	check(st_b.loop_mode == AudioStreamWAV.LOOP_FORWARD and st_b.loop_end == st_b.data.size() / 2, "BGM はくり返す")

	# --- ゲームの中で ---
	var app = load("res://scenes/main.tscn").instantiate()
	root.add_child(app)
	await process_frame
	var start := find_button(app.screen, "はじめる")
	check(start != null, "タイトルに「はじめる」がある")
	Sound.played.clear()
	if start != null:
		start.pressed.emit()
	await process_frame
	await process_frame
	check(Sound.played.is_empty(), "「はじめる」は音を鳴らさない")
	check(not Sound.bgmPlaying(), "タイトルでは BGM は鳴らない")
	app._on_slot(1)
	await process_frame
	check(Sound.played == ["bell"], "セーブをえらぶと bell だけ")
	check(Sound.bgmPlaying(), "セーブをえらぶと BGM が鳴りはじめる")
	var game = app.screen
	await close_talks(game)

	# ボタンを押すと click が1回だけ
	Sound.played.clear()
	var menu_b := find_button(game, "☰")
	menu_b.pressed.emit()
	await process_frame
	await process_frame
	check(Sound.played == ["click"], "ボタンを押すと click が1回だけ（%s）" % str(Sound.played))

	# 効果音を切る：別ファイルに残り、BGM が止まり、セーブには入らない
	var before := var_to_bytes(G.state)
	var tog := find_button(game, "効果音：ON")
	check(tog != null, "☰メニューに「効果音」がある")
	Sound.played.clear()
	tog.pressed.emit()
	await process_frame
	await process_frame
	check(not Sound.soundEnabled() and not Sound.bgmPlaying(), "切ると BGM も止まる")
	check(Sound.played.is_empty(), "切ったあとは何も鳴らない")
	check(find_button(game, "効果音：OFF") != null, "メニューの字が「効果音：OFF」になる")
	var cfg := ConfigFile.new()
	check(cfg.load(CFG) == OK and cfg.get_value("sound", "enabled") == "off", "設定は別のファイルに残る")
	check(var_to_bytes(G.state) == before and not str(G.state).contains("sound"), "設定はセーブに入らない")
	Sound.reloadSettings()
	check(not Sound.soundEnabled(), "読み直しても切のまま")
	find_button(game, "効果音：OFF").pressed.emit()
	await process_frame
	await process_frame
	check(Sound.soundEnabled() and Sound.bgmPlaying(), "入れると BGM がまた鳴る")
	check(Sound.played == ["coin"], "入れたときは coin だけ（click を重ねない。%s）" % str(Sound.played))
	if game.menu != null:
		game._toggle_menu()

	# とじる・もどるは back
	Sound.played.clear()
	var back := Button.new()
	back.text = "とじる"
	game.add_child(back)
	back.pressed.emit()
	await process_frame
	await process_frame
	check(Sound.played == ["back"], "「とじる」は back（%s）" % str(Sound.played))
	back.queue_free()

	# 月を進めると bell だけ（ボタンの click を重ねない）
	Sound.played.clear()
	var month := find_button(game, "１か月進める")
	if month == null:
		game._on_month()
	else:
		month.pressed.emit()
	await process_frame
	await process_frame
	check(Sound.played.has("bell") and not Sound.played.has("click"), "月を進めると bell（%s）" % str(Sound.played))

	# 操作の音（G.coreOp の耳）
	Sound.played.clear()
	Sound.opSound("absorbSouls", ["normal", 1], {"ok": true})
	Sound.opSound("absorbSouls", ["normal", 1], {"ok": false})
	Sound.opSound("takeExam", [], {"ok": true, "passed": false})
	Sound.opSound("fillChest", [1, "silver", 1], {"ok": true})
	Sound.opSound("fillChest", [1, "my-ring-none-black", 1], {"ok": true})
	Sound._paint_at = -100000
	Sound.opSound("placeRoom", [1, 5, "path"], {"ok": true})
	Sound.opSound("placeRoom", [1, 6, "path"], {"ok": true})
	check(Sound.played == ["absorb", "back", "coin", "coin"], "操作の音（%s）" % str(Sound.played))
	check(G.opHook != null, "操作の耳がつながっている")

	# 巡回観察の音
	var holder := Node.new()
	var plan := {"adventurers": [{"loot": "silver", "visits": [{"event": "win", "kills": ["m1"], "leave": 1.0}, {"event": "loot", "leave": 2.0}, {"event": "fall", "leave": 3.0}]}, {"loot": null, "visits": [{"event": "loot", "leave": 2.5}, {"event": "win", "leave": 2.6}]}]}
	Sound.played.clear()
	Sound.patrolTick(holder, plan, 0.5, false)
	Sound.patrolTick(holder, plan, 1.1, false)
	Sound.patrolTick(holder, plan, 2.1, true)
	Sound.patrolTick(holder, plan, 3.1, false)
	check(Sound.played == ["pop", "soul"], "巡回観察：たおした pop・止めている間は鳴らない・倒れた soul（%s）" % str(Sound.played))
	holder.free()

	# --- 宝のドット絵：JS と同じドット ---
	var ids := [["ring", "#c9a24f", "none"], ["sword", "#8a8f9c", "gold"], ["staff", "#7a4a8a", "rainbow"], ["crown", "#c9a24f", "silver"], ["ring", "#2a2a33", "normal"]]
	for shape in Core.craftShapes:
		for soul in Core.craftSouls:
			for color in Core.craftColors:
				var fr: Dictionary = Pixel.treasure(shape, Core.craftColors[color].hex, soul)
				if fr.px.size() != 1024 or fr.px.count(null) > 1000 or Pixel.texture(fr).get_width() != 32:
					check(false, "宝の絵 %s-%s-%s" % [shape, soul, color])
	check(true, "宝の絵が、形・魂・色のすべての組で作れる")
	var js := "const P=require(process.argv[1]);console.log(JSON.stringify(process.argv[2].split(';').map(x=>x.split(',')).map(a=>P.treasure(a[0],a[1],a[2]).px)))"
	var out := []
	var code := OS.execute("node", ["-e", js, ProjectSettings.globalize_path("res://").path_join("../pixel-sprites.js"), ";".join(ids.map(func(a): return ",".join(a)))], out, true)
	if code != 0 or out.is_empty():
		print("  node が動かないので、JS とのドットのくらべは とばしました：", str(out).left(300))
	else:
		var want_px: Array = JSON.parse_string(out[0])
		for i in ids.size():
			var got: Array = Pixel.treasure(ids[i][0], ids[i][1], ids[i][2]).px
			var diff := 0
			for k in 1024:
				if got[k] != want_px[i][k]:
					diff += 1
			check(diff == 0, "宝の絵 %s は JS と同じドット（ちがい %d）" % [str(ids[i]), diff])

	Sound.stopBgm()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(CFG))
	if failures:
		printerr("音と宝の絵のたしかめ：%d件ちがいました（通った %d）" % [failures, passed])
	else:
		print("音と宝の絵のたしかめ：すべて通りました（%d）" % passed)
	quit(1 if failures else 0)
