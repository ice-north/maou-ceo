extends SceneTree
# 画面を動かして写真をとる（確認用）。セーブは MemoryStorage に書くので、本物のセーブはさわらない。
#   xvfb-run godot --path godot --script res://tests/ui_shot.gd -- <出力フォルダ>
const G = preload("res://scripts/core/game_core.gd")
const Core = preload("res://scripts/core/company_core.gd")
const Storage = preload("res://scripts/core/company_storage.gd")

const Slack = preload("res://scripts/core/company_slack.gd")
const Fit = preload("res://tests/ui_fit.gd")

var out := "user://"
var faults := 0  # 点検で見つけた数
var app

var change_last := {}
func shot(name: String, frames := 8) -> void:
	for i in frames:
		await process_frame
	root.get_texture().get_image().save_png("%s/%s.png" % [out, name])
	print("shot ", name)
	faults += Fit.check(root, name)
	if app != null and app.get("pad") != null:
		faults += Fit.pad(app.pad, name)

var talk_shots := {}

# 出ている会話をとじる（はじめて見た会話は、最初の行と、全部出したあとの写真をとる）
# ためしのほら穴：始まり・入口で逃げる・光る3か所・奥まで来る・題の文・地図へひらく所
func try_shots(game) -> void:
	var v = game.first_try
	await create_timer(1.0).timeout
	await shot("02d_try_start", 3)
	v.talk.closed.emit()
	v.patrol.time = 4.5
	await shot("02d_try_front", 6)
	v.patrol.time = 99.0
	await shot("02d_try_fail", 30)
	v.talk.closed.emit()
	await shot("02d_try_move", 6)
	v.spots[2].pressed.emit()
	v.patrol.time = 14.0
	await shot("02d_try_deep", 30)
	v.patrol.time = 99.0
	await shot("02d_try_win", 30)
	v.talk.closed.emit()
	await create_timer(2.4).timeout
	await shot("02d_try_card", 3)
	v._end()
	await create_timer(1.6).timeout
	await shot("02d_try_to_map", 3)

func close_talks(game, tag: String) -> void:
	for n in 12:
		if game.talk_view == null:
			return
		var id: String = game.talk_id
		if not talk_shots.has(id):
			talk_shots[id] = true
			await shot("talk_%s_%s" % [tag, id], 6)
			game.talk_view._text.finish()
			game.talk_view.index = mini(2, game.talk_view.lines.size() - 1)
			game.talk_view._show()
			game.talk_view._text.finish()
			await shot("talk_%s_%s_b" % [tag, id], 3)
		game.talk_view.closed.emit()
		if game.first_try != null:
			await try_shots(game)
		if game.map_open != null:
			game.map_open.finish()
		await process_frame
		if id in ["chestDeep", "candle"] and game.overlay != null:  # 会話のあとに開く「中を作る」は、写真の順がくずれるのでとじる
			await shot("talk_%s_%s_c" % [tag, id], 6)
			game.overlay.closed.emit()
			await process_frame
	print("会話 ", talk_shots.keys())

func _init() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size():
		out = args[0]
	G.storage = Storage.MemoryStorage.new()
	app = load("res://scenes/main.tscn").instantiate()
	root.add_child(app)
	await shot("01_title", 20)
	app.screen.leave()
	app.screen.leave()
	for k in 4:
		await create_timer(0.25).timeout
		await shot("01b_title_bats_%d" % k, 0)
	await create_timer(0.8).timeout
	await shot("02_slots", 2)
	G.giveFirstStore = false
	app._on_slot(1)
	var game = app.screen
	var t0 := Time.get_ticks_msec()
	while not game.map.map_ready and Time.get_ticks_msec() - t0 < 60000:
		await process_frame
	await shot("02b_legend", 60)
	for k in 4:
		game.legend.next()
		game.legend.next()
	await shot("02c_legend", 60)
	game.legend.closed.emit()
	print("map ready after %dms" % (Time.get_ticks_msec() - t0))
	await close_talks(game, "a")
	await shot("03_main", 4)
	await close_talks(game, "a")
	game._on_guide()  # 建設をはじめる
	await shot("04_build")
	game._arm_build()
	await shot("04b_build_armed")
	await close_talks(game, "siting")
	# 立地の色と札：ちょうどよい所にカーソルを置く
	var c0: Dictionary = G.state.map.cities[0]
	var good = null
	for r in range(230, 340, 15):
		for a in 24:
			var q := Vector2(c0.x, c0.y) + Vector2.from_angle(a * TAU / 24) * r
			var acc = G.cityAccess(q.x, q.y)
			if good == null and G.isLand({"x": q.x, "y": q.y}) and acc != null and G.siteGrade(acc.d) == "good":
				good = q
	if good != null:
		var gp: Vector2 = good
		var sp: Vector2 = game.map.to_screen(Vector2(gp.x, gp.y * game.map.TILT))
		game.map.hover_world = gp
		game._on_hover(gp, sp)
		game.map.queue_redraw()
	await shot("04c_build_site", 4)
	game.tip.visible = false
	game.map.hover_world = null
	# 街の近くの陸をさがして建てる
	var city: Dictionary = G.state.map.cities[0]
	var built := false
	for r in range(40, 200, 10):
		for a in 16:
			var p := Vector2(city.x, city.y) + Vector2.from_angle(a * TAU / 16) * r
			if G.isLand({"x": p.x, "y": p.y}) and G.cityAccess(p.x, p.y) != null:
				game._on_build_point(p)
				if G.state.dungeons.size():
					built = true
					break
		if built:
			break
	print("built ", built, " material ", G.state.material)
	await shot("05_built", 12)
	await close_talks(game, "b")
	var d: Dictionary = G.state.dungeons[0]
	game.open_rooms(d)
	await shot("06_rooms_empty")
	# 掘るたびに「-1魔貨」：入口から3マス掘ったところ
	var ed0 = game.overlay
	ed0._pick("entrance")
	ed0._stroke_start(); ed0._paint(9 * Core.GRID_W, false); ed0._stroke_end()
	ed0._pick("path")
	ed0._stroke_start()
	for x in range(1, 4):
		ed0._paint(9 * Core.GRID_W + x, false)
		for f in 3:
			await process_frame
	ed0._stroke_end()
	await shot("06b_rooms_dig", 2)
	ed0._undo()
	ed0._undo()
	game.overlay._command("simple")
	await shot("07_rooms_simple")
	game.overlay._trial()
	await shot("08_rooms_trial", 60)
	game.overlay.sim_view._toggle_mode()
	await shot("08a_rooms_trial_2d", 60)
	# 色分け：課題の札・いごこち・人の流れ
	game.overlay.sim_view.closed.emit()
	if game.overlay.issues.size():
		game.overlay._issue_clicked(0)
	await shot("08b_rooms_issues")
	for p in ["guess", "chain", "shape", "danger", "comfort", "taste"]:
		game.overlay._open_page(p)
		await shot("08b_rooms_page_" + p, 3)
	game.overlay._toggle_lens("comfort")
	await shot("08c_rooms_comfort")
	game.overlay._toggle_lens("flow")
	game.overlay._zoom(1)
	game.overlay._zoom(1)
	await shot("08e_rooms_zoom")
	game.overlay._set_cell(game.overlay.fit_cell)
	await shot("08d_rooms_flow")
	game.overlay._toggle_lens("flow")
	# ワナの種類（重り・魔封じ・呪い・二重）を置いて、印と右の欄を見る。写したあと元にもどす
	var keep_t := {"rooms": d.rooms.duplicate(), "kinds": d.trapKinds.duplicate(), "material": G.state.material, "unlocks": G.state.unlocks.duplicate(), "general": G.state.get("general", []).duplicate(), "lic": G.state.people[0].get("licenses", []).duplicate()}
	G.state.unlocks["tricks"] = G.state.turn
	G.state.general = [G.state.people[0].id]
	G.state.people[0].licenses = ["trapper"]
	G.state.material += 40
	var floors: Array = []
	for i in d.rooms.size():
		if d.rooms[i] == "path":
			floors.append(i)
	for k in 4:
		game.overlay._issue_clicked("tkind:" + ["weight", "seal", "curse", "double"][k])
		game.overlay._paint(floors[floors.size() * (k + 1) / 5], false)
	game.overlay._zoom(1)
	game.overlay._zoom(1)
	game.overlay._refresh()
	await shot("08f_rooms_trap_kinds")
	game.overlay._set_cell(game.overlay.fit_cell)
	d.rooms = keep_t.rooms
	d.trapKinds = keep_t.kinds
	G.state.material = keep_t.material
	G.state.unlocks = keep_t.unlocks
	G.state.general = keep_t.general
	G.state.people[0].licenses = keep_t.lic
	game.overlay._pick("path")
	game.overlay.closed.emit()
	G.state.selected = {"type": "dungeon", "id": d.id}
	game.refresh()
	await shot("09_detail")
	game.open_view("stock")
	await shot("09a0_stock_talk")
	G.state.talksSeen.append_array(["stockMonster", "stockChest"])
	game.view.talk.queue_free()
	game.view.talk = null
	await shot("09a_stock_monster")
	G.stockMonsters(d, "slime:lv1", 5)
	game.view._on_tab("chest")
	await shot("09b_stock_chest")
	game.view.closed.emit()
	G.placeTreasure(d, "coins", 2)
	game.refresh()
	await close_talks(game, "c")
	G.openDungeon(d)
	game.refresh()
	await shot("10_ready")
	for i in 5:
		await close_talks(game, "m%d" % i)
		if i == 2:  # 直した直後の見こみ → 月の結果の「中を変えた効き目」→ 店の「先月」のわけ
			game.open_rooms(d)
			var ed = game.overlay
			var spots: Array = Core.mendSpots(d)
			ed._pick("move")
			ed._stroke_start()
			ed.grid.carry = Core.roomsOf(d).find("treasure")
			if spots.size():
				ed._drop_at(spots[0])
			ed._stroke_end()
			while ed.watch.size():
				ed._watch_step()
			await shot("10c_rooms_watch")
			ed.closed.emit()
			await process_frame
		game._on_month()
		if game.report_wait:
			await shot("10b_first_patrol_%d" % i, 40)
			game.skip_tour()
		await process_frame
		await close_talks(game, "s%d" % i)
		if G.state.settlement != null:
			await shot("11_report_%d" % i)
			if i == 2:
				change_last = d.last.duplicate(true)
			G.finishSettlement()
			game.refresh()
			await close_talks(game, "f%d" % i)
			for dd in G.state.dungeons:
				if Core.chestGoods(dd) < 2:
					G.placeTreasure(dd, "coins", 2)
		if G.state.get("eventOpen", false):
			await shot("11_event_%d" % i)
			G.resolveStoryEvent(0)
			game.refresh()
	await shot("12_after")
	d = G.state.dungeons[0]
	# 店の詳細を下までスクロール（メーター・名前・先月の結果・魔導掲示板）
	G.state.selected = {"type": "dungeon", "id": d.id}
	game.refresh(false)
	await process_frame
	var last_now: Dictionary = d.last
	d.last = change_last
	game._set_detail_tab("last")
	await shot("12c_detail_change", 3)
	d.last = last_now
	for t in game.DETAIL_TABS:
		game._set_detail_tab(t[0])
		await shot("12b_detail_%s" % t[0], 3)
	game._set_detail_tab("main")
	G.state.selected = null
	game.refresh(false)
	print("lastWalk ", d.lastWalk.size(), " last ", d.last.get("visitors"))
	game.open_patrol(d, G.forecastMonth(d), "予想")
	await shot("13_patrol_start", 10)
	game.overlay.time = 12.0
	await shot("14_patrol_mid", 4)
	game.overlay._toggle_mode()
	await shot("14b_patrol_iso", 4)
	# ボスの絵（あとから足した12種族はユーザーの絵）。全種族、巡回の実際の大きさで
	var boss_race = game.overlay.input.get("bossRace", "")
	for race in ["インプ", "ハーピー", "ダークエルフ", "ドワーフ", "ウェアウルフ", "ミノタウロス", "魔女", "セイレーン", "ヴァンパイア", "サキュバス", "亡霊騎士", "リッチ", "ゴーレム", "オーク", "ミイラ", "ネクロマンサー", "アルラウネ", "ケットシー", "雪女"]:
		game.overlay.input["bossRace"] = race
		await shot("14c_boss_%s" % race, 2)
	game.overlay._toggle_mode()
	game.overlay.input["bossRace"] = "インプ"
	await shot("14d_boss_imp_top", 2)
	game.overlay._toggle_mode()
	game.overlay.input["bossRace"] = boss_race
	game.overlay._toggle_mode()
	game.overlay.closed.emit()
	game._on_command("research")
	await shot("15_research")
	# 研究を始めた直後（知らせの札と、光る行）・次の研究の予約
	var keep_st: Dictionary = G.state.duplicate(true)
	G.state.tutorial.traded = true
	G.state.settlement = null
	G.state.material = 400
	G.state.turn = maxi(5, int(G.state.turn))
	game.refresh(false)
	game._research("level")
	await shot("15b_research_started", 20)
	game._research("type")
	await shot("15c_research_reserved", 20)
	G.state = keep_st
	game.work_sign.visible = false
	game.refresh(false)
	game._on_command("log")
	await shot("16_log")
	# 社員と会社・部署・製作部・決算書・成績表
	game._open_drawer("")
	G.state.maka += 600
	G.state.material += 200
	game.open_view("admin", "list")
	await shot("17_admin_list")
	game.view.tab = "people"
	game.view.rebuild()
	await shot("18a_admin_recruit")
	G.state.hired.posted = G.state.turn - 1  # 先月 募集を出したことにする
	game.view.rebuild()
	await shot("18_admin_people")
	# あとから足した種族の候補（魔力を上げて、その種族の候補をえらぶ）
	var keep_power = G.state.lord.power
	G.state.lord.power = 3000
	var cpool: Array = Core.candidatePool(G.state)
	for i in cpool.size():
		if not ["大スライム", "ゴブリン", "鬼族", "死霊族", "竜族"].has(cpool[i].race):
			game.view.hire_pick = i
			break
	game.view.rebuild()
	await process_frame
	await shot("18d_admin_resume_new_race")
	G.state.lord.power = keep_power
	game.view.hire_pick = -1
	game.view.tab = "list"
	game.view.resume_id = G.state.people[0].id
	game.view.rebuild()
	await shot("17b_admin_resume")
	game.view.resume_id = null
	game.view.tab = "people"
	game.view.rebuild()
	game.view.act(G.coreOp("hire", [game.view.hire_pick]))
	await process_frame
	game.view.tab = "facilities"
	game.view.rebuild()
	await shot("19_admin_facilities")
	# M&A：まねっこダンジョンを1つ作って、店舗一覧・地図・会話を写す
	if G.state.dungeons.size():
		G.state.dungeons[0].opened = true
		var rt: int = G.state.turn
		G.state.turn = Core.COPY_FROM
		G.spawnCopycat()
		G.state.turn = rt
		if G.state.copycats.size():
			G.state.copycats[0].month = rt
	if G.state.copycats.size():
		game.view.place_id = G.state.copycats[0].id
	game.view.rebuild()
	await process_frame
	await shot("19b_admin_copycat")
	game.view.tab = "goals"
	game.view.rebuild()
	await shot("20_admin_goals")
	game.view.closed.emit()
	if G.state.copycats.size():
		var cc: Dictionary = G.state.copycats[0]
		game.map.zoom(3.0, game.map.to_screen(Vector2(cc.x, game.map.screen_y(cc.y))))
		game.refresh(false)
		await process_frame
		await close_talks(game, "copycat")
		await shot("20b_map_copycat", 10)
	# 外の土地：はじめは雲の下（引いて見る）→ 称号が届いて会話 → 雲が晴れて世界ぜんぶが見える
	game.map.reset_view()
	game.map.zoom(0.65, game.map.size / 2)
	await shot("20c_map_clouds", 6)
	game.map.reset_view()
	G.state.lord.rank = maxi(int(G.state.lord.rank), Core.FRONTIER_RANK)
	G.state.lord.celebrated = G.state.lord.rank
	game.refresh(false)
	await process_frame
	await close_talks(game, "frontier")
	game.refresh(false)
	await shot("20d_map_frontier_fade", 3)
	await create_timer(2.6).timeout
	await shot("20e_map_frontier_open", 4)
	# テスト用の操作パネル：雲でかくす → 雲がもどる → また晴らす
	game._toggle_menu()
	await shot("20f_menu_test", 3)
	game._open_test_panel()
	await shot("20g_test_panel", 3)
	game._test_close_frontier()
	await create_timer(2.6).timeout
	await shot("20h_test_clouds_back", 4)
	game._test_open_frontier()
	game._close_test_panel()
	await create_timer(2.6).timeout
	for k in Core.DEPT_IDS:
		if not G.state.talksSeen.has(Core.DEPTS[k].talk):
			G.state.talksSeen.append(Core.DEPTS[k].talk)
	if not G.state.talksSeen.has("tricks"):
		G.state.talksSeen.append("tricks")
	var idle = null
	for p in G.state.people:
		if Core.assignment(G.state, p.id) == null:
			idle = p
	game.open_view("depts")
	await shot("21_depts")
	game.view.sel = "finance"
	game.view.rebuild()
	await shot("22_depts_finance")
	game.view.pick = "craft"
	game.view.rebuild()
	await shot("23_depts_pick")
	if idle != null:
		game.view._assign(idle.id, "craft")
	await process_frame
	game.view.page = "pr"
	game.view.pick = ""
	game.view.act(G.coreOp("surveyTown", [G.state.turn]))
	await shot("24_pr")
	game.view.closed.emit()
	game.open_view("workshop")
	await shot("25_workshop")
	game.view.tab = "forge"
	game.view.rebuild()
	await shot("26_forge")
	game.view.closed.emit()
	game.open_view("admin", "licenses")
	await shot("27_licenses")
	game.view.closed.emit()
	game.open_view("books")
	await shot("28_books_pl")
	for t in ["bs", "cf", "journal"]:
		game.view.tab = t
		game.view.rebuild()
		await shot("29_books_%s" % t)
	game.view.closed.emit()
	G.state.outcome = "目標達成！（写真のため）"
	game.refresh(false)
	game._on_command("score")
	await shot("30_score")
	# 相場のグラフ：ヴィータの両替所と、魔物の相場（写真のため月をすすめる）
	if game.view != null:
		game.view.closed.emit()
	G.state.outcome = ""
	G.state.turn = 9
	G.state.vita = 240
	if not G.state.talksSeen.has("merchant"):
		G.state.talksSeen.append("merchant")
	game._on_command("market")
	await shot("31_market")
	game._close_modal()
	G.state.selected = {"type": "dungeon", "id": G.state.dungeons[0].id}
	game.refresh(false)
	await close_talks(game, "mk")
	game.refresh(false)
	await process_frame
	game.open_view("stock")
	game.view.charts = true
	game.view.rebuild()
	await shot("32_monster_market")
	game._close_view()
	# 魔導掲示板（ブームの月）
	if not G.state.talksSeen.has("sns"):
		G.state.talksSeen.append("sns")
	G.state.turn = Core.TREND_FROM + 2
	G.state.named.plan = {"id": "balk", "dungeonId": G.state.dungeons[0].id, "month": G.state.turn}
	G.state.named.met = {"pico": {"visits": 2, "friend": 2, "gone": false}, "lulu": {"visits": 1, "friend": 0, "gone": true}, "gald": {"visits": 1, "friend": 1, "gone": true}}
	G.state.incognitoMonth = G.state.turn
	G.state.named.last = {"id": "pico", "dungeonId": G.state.dungeons[0].id, "month": G.state.turn - 1, "result": "satisfied"}
	game.refresh(false)
	game._on_command("sns")
	await shot("32b_sns")
	game.modal_scroll.scroll_vertical = 2000
	await shot("32c_sns_named")
	game._close_modal()
	# 星評価（公開した店。地図の名前と、店の詳細のいちばん上）
	var star_shop: Dictionary = G.state.dungeons[0]
	var opened0: bool = star_shop.opened
	star_shop.opened = true
	G.state.selected = {"type": "dungeon", "id": star_shop.id}
	game.refresh(false)
	await shot("32e_star_review")
	game._set_detail_tab("guests")
	await shot("32d_named_detail")
	# 街の店（店の詳細の落とし物の下）
	if not G.state.talksSeen.has("merchant"):
		G.state.talksSeen.append("merchant")
	G.state.townShop = {"built": true, "stock": 23, "lastSold": 12}
	star_shop.dropPolicy = "shop"
	game.refresh(false)
	await process_frame
	await process_frame
	game._set_detail_tab("shop")
	await shot("32f_town_shop")
	star_shop.dropPolicy = "sell"
	G.state.townShop = Core.emptyTownShop()
	star_shop.opened = opened0
	G.state.selected = null
	G.state.named = Core.emptyNamed()
	game.refresh(false)
	# 新しい会話の場面：ゾルガ（左・5つの顔）、面接の候補（ハーピー・サキュバスは左、魔女は右）、ヴィータの数字が入る会話
	var TalkV = load("res://scripts/ui/talk_view.gd")
	var StoryS = load("res://scripts/story/story.gd")
	G.state.monthReport = [{"vita": 52, "vitaHurt": 40, "vitaKill": 12, "quickLeft": 3}]
	for pick in [["rivalAppear", [1, 6]], ["rivalPass", [1, 2]], ["rivalSpy", [3]], ["rivalOffer", [14]], ["rivalAlone", [5]], ["rankMaou", [1, 2]], ["hiring", [2, 3, 4]], ["merchant", [3, 4]], ["goal", [2]], ["sitingResult", [0]], ["review", [2]]]:
		var tid: String = pick[0]
		var talk: Dictionary = {}
		for tt in StoryS.talks():
			if tt.id == tid:
				talk = tt
		if tid == "rankMaou":
			talk = {"id": "rankMaou", "scene": true}
		var tv = TalkV.new()
		tv.state = G.state
		tv.scene = bool(talk.get("scene", false))
		tv.lines = StoryS.talkLines(talk, G.state) if talk.size() else StoryS.storyLines(tid)
		tv.chapter = StoryS.sceneTitle(tid) if tv.scene else ""
		game.add_child(tv)
		for ix in pick[1]:
			tv.index = mini(int(ix), tv.lines.size() - 1)
			tv._show()
			tv._text.finish()
			await shot("talk_z_%s_%d" % [tid, ix], 4)
		tv.queue_free()
		await process_frame
	G.state.monthReport = []
	# 帳簿の「気になる行」：さがす・えらぶ・答え合わせ
	var sd: Dictionary = G.state.dungeons[0]
	var boss_who: String = G.state.people.filter(func(p): return p.id == sd.bossId)[0].who
	var kind: String = Slack.HABITS[boss_who][0]
	var rows_a := [1062.0, 13.0, 11186.0, 1220.0, 1214.0, 1112.0, 999.0]
	var rows_b := rows_a.duplicate()
	rows_b[Slack.KINDS[kind].row] = 3034.0
	sd.slack.merge({"who": boss_who, "id": kind, "from": G.state.turn, "due": 99}, true)
	Slack.note(G.state, sd, "find", "", boss_who, kind, rows_a, rows_b, 1096, [0, 1121])
	game.open_view("slack")
	await shot("33s_slack_talk", 4)
	game.view.find(game.view.scene("slackLook")[0], -1)
	await shot("33s_slack_find", 4)
	game.view.choose()
	await shot("33s_slack_choose", 4)
	game._close_view()
	Slack.note(G.state, sd, "result", "keep", boss_who, kind, rows_a, rows_b, 1096, [0, 1121])
	game.open_view("slack")
	await shot("33s_slack_result", 4)
	game._close_view()
	G.state.slack = Slack.empty()
	sd.slack = Slack.emptyShop()
	# いちばん厳しい中身：24文字の名前・大きな数・長いお知らせでも、切れたり重なったりしない（docs/spec-ui.md の決まり）
	var hard: Dictionary = G.state.dungeons[0]
	var was := {"name": hard.name, "vita": G.state.vita, "maka": G.state.maka, "gold": G.state.gold, "material": G.state.material}
	hard.name = "とても長い名前の魔王さまのダンジョン第百二十三号"
	G.state.merge({"vita": 1234567, "maka": 12345678, "gold": 9876543, "material": 987654}, true)
	G.state.selected = {"type": "dungeon", "id": hard.id}
	game.refresh(false)
	await shot("33z_hard_detail", 12)
	for id in ["stock", "market", "people", "goals", "sns"]:
		game._on_command(id)
		G.addLog("%sで、とても長いお知らせが出たときに、となりのボタンにかからないかを確かめるための、とても長い長い長いお知らせの文。" % hard.name)
		game.refresh(false)
		await shot("33z_hard_%s" % id, 6)
		game._close_view()
		game._close_modal()
	game.open_rooms(hard)
	await shot("33z_hard_rooms", 10)
	game.overlay.closed.emit()
	await process_frame
	hard.name = was.name
	for k in ["vita", "maka", "gold", "material"]:
		G.state[k] = was[k]
	# メニューの「はじめから」：たしかめの小窓を出して、はじめからにする
	game._toggle_menu()
	await shot("33_menu", 2)
	game._restart()
	await shot("34_restart_confirm", 2)
	var turn_before: int = G.state.turn
	var veil: Control = game.get_child(game.get_child_count() - 1)
	var yes: Button = null
	for b in veil.find_children("*", "Button", true, false):
		if b.text == "初めから":
			yes = b
	yes.pressed.emit()
	await process_frame
	await process_frame
	print("restart: turn ", turn_before, " -> ", G.state.turn, " dungeons ", G.state.dungeons.size())
	await shot("35_restarted", 10)
	# セーブえらび：セーブがある枠には「けす」
	app.show_title()
	app.screen._show_slots()
	await shot("36_slots_saved", 4)
	print("点検の合計 ", faults)
	quit()
