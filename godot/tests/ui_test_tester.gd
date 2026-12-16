extends SceneTree
# ダンジョンのテスターのたしかめ。ボタンを本当に押して、状態が変わること・ゲームのセーブに書かないこと・
# 書き出し→読みこみで同じになること・まちがった文字では何も変わらないことを見る。セーブは MemoryStorage。
# 使い方：godot --headless --path godot --script res://tests/ui_test_tester.gd
const G = preload("res://scripts/core/game_core.gd")
const Core = preload("res://scripts/core/company_core.gd")
const Storage = preload("res://scripts/core/company_storage.gd")
const T = preload("res://scripts/core/tester_core.gd")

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

# テスターの板のボタンを本当に押す
func press(view, name: String, v = null) -> bool:
	var b: Button = view.testerButton(name, v)
	if b == null or b.disabled:
		return false
	b.pressed.emit()
	return true

func game_keys() -> Array:
	return G.storage.items.keys().filter(func(k): return k != T.TESTER_KEY)

func _init() -> void:
	G.storage = Storage.MemoryStorage.new()
	var app = load("res://scenes/main.tscn").instantiate()
	root.add_child(app)
	await process_frame

	# ふつうに始めたときは、テスターは動かない
	check(G.testerLevel == 0 and G.testerTheme == "auto", "ふつうのときは、Lvとお題の差しかえがない")
	check(not G.storage.items.has(T.TESTER_KEY), "ふつうのときは、テスターの置き場に何も書かない")

	# タイトルの小さなボタンから入る
	var entry := find_button(app.screen, "ダンジョンのテスター")
	check(entry != null, "タイトルに「ダンジョンのテスター」のボタンがある")
	if entry == null:
		quit(1)
		return
	entry.pressed.emit()
	await process_frame
	var view = app.screen
	check(view.has_method("testerRender"), "押すとテスターの板が出る")
	var s: Dictionary = G.state
	var d: Dictionary = T.testerDungeon()
	check(not G.saveReady, "テスターのあいだは、ゲームのセーブをしない")
	check(s.dungeons.size() == 1 and d.kind == "cave" and int(d.size) == 1 and d.opened, "洞くつの小のテストダンジョンから始まる")
	check(s.maka == 99999 and s.material == 99999, "魔貨と素材は使いほうだい")
	var all_parts := true
	for id in Core.roomParts:
		if not Core.partUnlocked(s, id):
			all_parts = false
			printerr("  使えないパーツ：" + id)
	check(all_parts, "すべてのパーツを使える（案内と資格）")
	check(G.cityAccess(d.x, d.y) != null, "街から行ける場所にある")

	# ボス・魔物・宝箱・しかけ・月
	check(press(view, "race", "竜族") and T.testerBoss().race == "竜族", "ボスの種族をえらべる")
	var lv: int = T.testerBoss().level
	check(press(view, "bossLv", 1) and T.testerBoss().level == lv + 1, "ボスのLvを上げられる")
	check(press(view, "mon:bat", 1) and T.testerDungeon().garrison.get("bat:lv1") == 5, "魔物を5匹ふやせる")
	check(press(view, "mon:bat", -1) and not T.testerDungeon().garrison.has("bat:lv1"), "魔物を0にすると消える")
	var relic: int = T.testerDungeon().chest.relic
	check(press(view, "chest:relic", 1) and T.testerDungeon().chest.relic == relic + 1, "宝箱の中身をふやせる")
	check(press(view, "forge:trap", 1) and G.state.forge.trap == 1, "しかけをきたえられる")
	for i in 5:
		press(view, "forge:trap", 1)
	check(G.state.forge.trap == Core.FORGE_MAX, "しかけのきたえは最大で止まる")
	check(press(view, "months", -1) and T.tester.months == 2 and T.testerDungeon().operatingMonths == 2, "開店して何か月目を変えられる")

	# 冒険者のLv・お題・人数
	var base_level: int = G.adventurerLevel(T.testerDungeon())
	check(press(view, "level", 8) and G.adventurerLevel(T.testerDungeon()) == 8, "冒険者のLvをえらぶと、そのLvになる")
	check(press(view, "level", 0) and G.adventurerLevel(T.testerDungeon()) == base_level, "「ゲームと同じ」でもとの計算にもどる")
	check(press(view, "theme", "treasure") and G.testerMonthTheme().id == "treasure" and G.simInput(T.testerDungeon(), 10, 1, "x").mix == Core.MONTH_THEMES.treasure.mix, "お題をえらぶと、冒険者の割合が変わる")
	check(press(view, "visitors", 20) and T.tester.visitors == 20, "来る人数をえらべる")
	check(view.testerButton("visitors", 20).has_meta("on"), "えらんだボタンに しるしがつく")

	# まだ掘っていないと営業できない
	check(press(view, "run") and T.tester.result != null and T.tester.result.closed and view.overlay == null, "掘っていないと「営業できません」と出て、巡回は開かない")

	# 中を作る：本物の中を作る画面が開き、おてほんを置ける。とじても素材はへらない
	check(press(view, "edit") and view.overlay != null and view.overlay.has_method("_command"), "「中を作る」で、中を作る画面が開く")
	view.overlay._command("loop")
	await process_frame
	check(Core.roomStats(T.testerDungeon()).ok, "おてほんを置くと営業できる形になる")
	var tricky := find_button(view.overlay.left, "ワナ")
	check(tricky != null and not tricky.disabled, "中を作る画面で、資格の要るパーツ（ワナ）も押せる")
	view.overlay.closed.emit()
	await process_frame
	check(view.overlay == null and G.state.material == 99999 and G.state.maka == 99999, "とじると板にもどり、素材と魔貨はへっていない")

	# 1か月うごかす：巡回観察が開く
	check(press(view, "run") and view.overlay != null and view.overlay.has_method("_draw_board"), "「1か月うごかす」で巡回観察が開く")
	var r = T.tester.result
	check(r != null and not r.closed and r.visitors == 20 and r.report.visitors == 20 and r.sim.adventurers.size() == 20, "えらんだ人数（20人）で歩く")
	check(r != null and r.report.souls + r.report.escaped == 20, "倒れた人と帰った人で、来た人数になる")
	check(T.tester.run == 1, "回数を数える")
	for i in 3:
		await process_frame
	view.overlay.closed.emit()
	await process_frame
	check(view.overlay == null, "巡回観察をとじると板にもどる")
	check(find_button(view, "もう一度") != null, "結果の所に、もう一度見るボタンがある")

	# 作り方を変える：掘ってあると、聞いてから
	check(press(view, "kind", "tower") and view.ask_box != null and T.testerDungeon().kind == "cave", "掘ってあると、作り方を変える前に聞く")
	check(press(view, "askNo") and view.ask_box == null and T.testerDungeon().kind == "cave" and Core.roomStats(T.testerDungeon()).ok, "「やめる」なら何も変わらない")

	# 書き出し → 変える → 読みこみ で同じになる
	check(press(view, "export") and view.share.text.begins_with("{"), "「書き出す」で文字が出る")
	var text: String = view.share.text
	var before := T.testerExport()
	check(JSON.stringify(before) == text, "書き出した文字は、いまの形と同じ")
	press(view, "kind", "tower")
	check(press(view, "askYes") and T.testerDungeon().kind == "tower" and not T.testerDungeon().rooms.any(func(v): return v != ""), "「まっさらにする」で塔になり、中はまっさら")
	check(T.testerDungeon().rocks.is_empty(), "塔には岩がない")
	check(T.testerDungeon().chest.relic == relic + 1 and T.testerBoss().race == "竜族", "作り方を変えても、ボスと宝はそのまま")
	press(view, "race", "鬼族")
	press(view, "chest:relic", -1)
	press(view, "forge:trap", -1)
	press(view, "months", 1)
	view.share.text = text
	check(press(view, "import"), "「読みこむ」を押せる")
	check(JSON.stringify(T.testerExport()) == text, "書き出し→読みこみで、同じ形にもどる")
	check(T.testerDungeon().kind == "cave" and T.testerBoss().race == "竜族" and T.tester.months == 2, "作り方・ボス・月ももどる")

	# まちがった文字では何も変わらない
	var state_before := var_to_bytes(G.state)
	var tester_before := JSON.stringify(T.tester.months)
	var bads := ["", "こんにちは", "{", "[]", "{\"kind\":\"cave\"}", "{\"kind\":\"castle\",\"size\":1,\"rooms\":[]}", "{\"kind\":\"cave\",\"size\":9,\"rooms\":[]}",
		"{\"kind\":\"cave\",\"size\":1,\"rooms\":[[5,\"dragon\"]]}", "{\"kind\":\"cave\",\"size\":1,\"rooms\":[[-1,\"path\"]]}", "{\"kind\":\"cave\",\"size\":1,\"rooms\":[[99999,\"path\"]]}",
		"{\"kind\":\"cave\",\"size\":1,\"rooms\":[[1.5,\"path\"]]}", "{\"kind\":\"cave\",\"size\":1,\"rooms\":[\"path\"]}", "{\"kind\":\"cave\",\"size\":1,\"rooms\":\"path\"}", "{\"kind\":\"cave\",\"size\":1.5,\"rooms\":[]}"]
	var bad_ok := true
	for bad in bads:
		view.share.text = bad
		press(view, "import")
		if var_to_bytes(G.state) != state_before or JSON.stringify(T.tester.months) != tester_before:
			bad_ok = false
			printerr("  変わってしまった：" + bad)
	check(bad_ok, "まちがった文字を読みこんでも、何も変わらない（%d通り）" % bads.size())
	check(view.note.begins_with("読みこめません"), "読みこめないと、そう伝える")
	# 数や名前がおかしい所は、読みこんでもそこだけ使わない
	view.share.text = "{\"kind\":\"cave\",\"size\":1,\"rooms\":[[0,\"entrance\"]],\"chest\":{\"coins\":-3,\"relic\":2,\"zzz\":5},\"garrison\":{\"slime:lv1\":7,\"BAD\":3},\"boss\":{\"race\":\"人間\",\"level\":99},\"forge\":{\"trap\":50},\"months\":99}"
	press(view, "import")
	var dd := T.testerDungeon()
	check(dd.rooms[0] == "entrance" and dd.chest.coins == 0 and dd.chest.relic == 2 and not dd.chest.has("zzz") and dd.garrison == {"slime:lv1": 7}, "おかしな数・名前は使わない")
	check(T.testerBoss().race == "竜族" and T.testerBoss().level == 10 and G.state.forge.trap == Core.FORGE_MAX and T.tester.months == 12, "Lv・きたえ・月は、はんいの中におさめる")

	# 廃墟：大きさは決まっていて、形は読みこんでも掘ったマスの中身だけ
	view.share.text = text
	press(view, "import")
	press(view, "kind", "ruin")
	press(view, "askYes")
	var ruin := T.testerDungeon()
	check(ruin.kind == "ruin" and ruin.ruinId == G.state.map.ruins[0].id and int(ruin.size) == int(G.state.map.ruins[0].size), "廃墟にすると、地図の廃墟の大きさになる")
	check(view.testerButton("size") == null, "廃墟では大きさをえらべない")
	check(Core.roomStats(ruin).ok, "廃墟は、はじめから営業できる形")

	# テスターの置き場にだけ残り、ゲームのセーブには書かない
	check(G.storage.items.has(T.TESTER_KEY), "テスト中のダンジョンは、テスターの置き場に残る")
	check(game_keys().is_empty(), "ゲームのセーブには何も書かない（%s）" % str(game_keys()))
	var ruin_text := T.testerExportText()

	# タイトルにもどって、もう一度入ると、前のダンジョンがもどる
	check(press(view, "title"), "「タイトルへ」を押せる")
	await process_frame
	check(not app.screen.has_method("testerRender") and G.testerLevel == 0 and G.testerTheme == "auto", "タイトルにもどると、Lvとお題の差しかえが外れる")
	app.show_tester()
	await process_frame
	check(T.testerExportText() == ruin_text, "もう一度入ると、前のテストダンジョンがもどる")

	# そのあとゲームを始めても、ふつうに始まる
	app._on_slot(1)
	await process_frame
	check(G.saveReady and G.state.dungeons.is_empty() and G.state.maka == 100 and G.state.talksSeen.is_empty(), "テスターのあとでゲームを始めると、新しいゲームがふつうに始まる")
	check(game_keys().size() > 0, "ゲームを始めると、ゲームのセーブが書かれる")

	if failures:
		printerr("テスターのたしかめ：%d件ちがいました（通った %d）" % [failures, passed])
	else:
		print("テスターのたしかめ：すべて通りました（%d）" % passed)
	quit(1 if failures else 0)
