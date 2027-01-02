extends SceneTree
# 画面の操作のたしかめ（写真はとらない）。ボタンを本当に押して、状態と帳簿が正しく動くかを見る。セーブは MemoryStorage。
# 使い方：godot --headless --path godot --script res://tests/ui_test.gd
const Slack = preload("res://scripts/core/company_slack.gd")
const G = preload("res://scripts/core/game_core.gd")
const Core = preload("res://scripts/core/company_core.gd")
const Storage = preload("res://scripts/core/company_storage.gd")
const Story = preload("res://scripts/story/story.gd")
const UI = preload("res://scripts/ui/ui.gd")
const TalkView = preload("res://scripts/ui/talk_view.gd")
const ReportBoard = preload("res://scripts/ui/report_board.gd")
const PatrolViewScene = preload("res://scripts/ui/patrol_view.gd")
const Ledger = preload("res://scripts/ui/ledger.gd")

var failures := 0
var passed := 0

func check(ok: bool, what: String) -> void:
	if OS.get_environment("UI_TEST_TRACE") != "":
		print("…", what)
	if ok:
		passed += 1
	else:
		failures += 1
		printerr("ちがう：" + what)

# 文字が text で始まるボタンをさがす（子・孫まで）
# 1行の文字（Label）をさがす
func find_label(node: Node, text: String) -> bool:
	return node != null and node.find_children("*", "Label", true, false).any(func(c): return c.text.contains(text))

func find_text(node: Node, text: String) -> bool:
	if node == null:
		return false
	for c in node.find_children("*", "RichTextLabel", true, false):
		if (c as RichTextLabel).get_parsed_text().contains(text):
			return true
	return false

# 店の詳細のどのタブも、中身があって右へはみ出さない（高さは、文字の高さが本物の画面とちがうので tests/detail_fit.gd で見る）
func check_detail_fits(game, when: String) -> void:
	var keep: String = game.detail_tab
	var over: Array = []
	for t in game.DETAIL_TABS:
		game._set_detail_tab(t[0])
		await process_frame
		await process_frame
		var c: Control = game.detail_scroll.get_child(0)
		if c.get_child_count() == 0 or c.size.x > game.DETAIL_W + 2:
			over.append("%s %d" % [t[1], c.size.x])
	check(over.is_empty(), "店の詳細のどのタブも、中身があって右へはみ出さない（%s）%s" % [when, str(over)])
	game._set_detail_tab(keep)

# RichTextLabel と Label の両方から文字をさがす
# 数や名前を入れそこねた文（%s・%d など）が画面に残っていないか
func broken_text(node: Node) -> String:
	for n in node.find_children("*", "", true, false):
		var t := str(n.text) if (n is Button or n is Label or n is RichTextLabel) else ""
		if t.contains("%s") or t.contains("%d") or t.contains("%."):
			return t
	return ""

func find_any(node: Node, text: String) -> bool:
	if find_text(node, text):
		return true
	for c in node.find_children("*", "Label", true, false):
		if (c as Label).text.contains(text):
			return true
	return false

func find_button(node: Node, text: String) -> Button:
	for c in node.get_children():
		if c is Button and (c as Button).text.begins_with(text):
			return c
		var b := find_button(c, text)
		if b != null:
			return b
	return null

# 数か月かかる仕事：帯・えらぶ画面・予約・できあがり・しずかな月・うわさの棒
func works_checks(game: Control) -> void:
	G.worksFast = false
	var s: Dictionary = G.state
	var keep := s.duplicate(true)
	game._close_view()
	game._open_drawer("")
	s.settlement = null
	s.reportOpen = false
	s.outcome = ""
	s.exam = null
	s.trip = null
	s.selected = null
	s.turn = maxi(int(s.turn), 14)
	s.material = 2000
	s.maka = 2000
	s.debt = 0
	s.works = Core.emptyWorks()
	s.research.monsterTypes = 1
	s.research.monsterLevel = 1
	game.refresh(false)
	await process_frame
	check(game.works_panel.visible, "地図の左に「進行中」の帯が出る")
	game.works_panel.get_child(0).pressed.emit()
	await process_frame
	check(game.view != null and game.view.title == "進行中の仕事", "帯を押すと、仕事の画面が開く")
	var start := find_button(game.view, "始める")
	check(start != null and not start.disabled, "候補に「始める」がある")
	game.view._pick({"op": "research", "args": ["type"], "go": ""})
	await process_frame
	check(s.works.study.now != null and s.research.monsterTypes == 1, "研究が始まる（まだできない）")
	var on_sign := func(t: String) -> bool: return game.work_sign.visible and game.work_sign.find_children("*", "Label", true, false).any(func(l): return l.text.contains(t))
	check(on_sign.call("研究を始めた") and on_sign.call("新しい魔物") and on_sign.call("%dか月目に できる" % (int(s.turn) + 2)), "始めると、何を始めて いつできるかが出る")
	var book := find_button(game.view, "予約する")
	check(book != null, "うまっている列は「予約する」になる")
	if book != null:
		book.pressed.emit()
		await process_frame
		check(["build", "study", "people"].any(func(l): return s.works[l].next != null), "押すと、次の予約が入る")
		find_button(game.view, "予約をやめる").pressed.emit()
		await process_frame
		check(s.works.study.next == null, "予約をやめられる")
	find_button(game.view, "やめる").pressed.emit()
	await process_frame
	check(game.view._confirm != null and s.works.study.now != null, "進んでいる仕事は、確かめてからやめる")
	game.view._close_confirm()
	s.turn += 2
	G.worksMonth()
	game.view.close()
	await process_frame
	check(s.works.news.is_empty(), "とじると、知らせは消える")
	s.works.news = [{"lane": "study", "title": "新しい魔物", "text": "できた", "ok": true}]
	s.talkLog = {"turn": int(s.turn), "ids": ["a", "b", "c", "d"]}
	game._check_works()
	await process_frame
	await process_frame
	check(s.research.monsterTypes == 2 and (Story.pendingTalk(s) != null or game.view != null and game.view.title.begins_with("できあがり")), "できた月は、お祝いと次を選ぶ画面が開く")
	if game.view != null:
		game.view.close()
	await process_frame
	check(s.works.news.is_empty() or game.view == null and Story.pendingTalk(s) != null, "とじると、知らせは消える")
	# 研究の小窓：押した行が「研究中」で残る。ほかの行は予約になる
	s.works = Core.emptyWorks()
	s.settlement = null
	s.tutorial.traded = true
	s.talkLog = {"turn": int(s.turn), "ids": ["a", "b", "c", "d"]}
	game.work_sign.visible = false
	game.refresh(false)
	game._open_drawer("research")
	var row_of := func(t: String): return game.drawer.find_children("*", "Button", true, false).filter(func(b): return b.tooltip_text.begins_with(t))[0]
	var says := func(b: Button, t: String) -> bool: return b.find_children("*", "Label", true, false).any(func(l): return l.text.contains(t))
	row_of.call("魔物のレベル").pressed.emit()
	await process_frame
	check(s.works.study.now != null and says.call(row_of.call("魔物のレベル"), "研究中　あと2か月") and not row_of.call("魔物のレベル").disabled, "始めた研究は、その行に「研究中」と残る")
	check(game.works_panel.visible and not game.works_panel.get_rect().intersects(game.drawer.get_rect()), "小窓を開いていても、「進行中」の帯が となりに見える")
	check(G.workLabel("research", ["level"], "x") == "研究中 あと2か月" and G.workOff("research", false, ["level"]), "同じ仕事のボタンは、進行中と出る")
	row_of.call("新しい魔物").pressed.emit()
	await process_frame
	check(on_sign.call("次の仕事に 予約した") and says.call(row_of.call("新しい魔物"), "予約ずみ"), "次の研究は、予約したと出る")
	game._open_drawer("")
	s.works = Core.emptyWorks()
	# うわさの棒
	s.works.news = []
	var d: Dictionary = s.dungeons[0]
	d.buzz = Core.emptyBuzz()
	Core.addBuzz(d, "rumor", 20)
	s.selected = {"type": "dungeon", "id": d.id}
	game.detail_tab = "guests"
	game.refresh(false)
	await process_frame
	check(find_text(game.detail, "うわさの広がり"), "店の「お客」に、うわさの広がりが出る")
	# しずかな月の短い結果 → くわしく
	s.selected = null
	var rep: Dictionary = d.last.duplicate(true)
	rep.merge({"name": d.name, "visitors": 5, "profit": 20, "vita": 3, "escaped": 5, "reason": ""}, true)
	s.monthReport = [rep]
	game.quiet_turn = int(s.turn)
	game.refresh(false)
	await process_frame
	check(game.quiet != null and game.quiet.visible, "しずかな月は、短い結果が出る")
	# ほかの画面を開いているあいだは、札が前に出ない（確かめるボタンをかくさない）。案内のボタンは、開いている画面を先にとじる
	game.open_view("admin", "list")
	await process_frame
	check(game.quiet == null or not game.quiet.visible, "ほかの画面を開くと、しずかな月の札は かくれる")
	game._on_guide()
	await process_frame
	check(not (game.view != null and game.drawer != null), "案内のボタンで、前の画面と 建設の板が重ならない")
	game._close_view()
	game._open_drawer("")
	s.selected = null
	game.quiet_turn = int(s.turn)
	game.refresh(false)
	await process_frame
	# 公開しているダンジョンがないまま「１か月進める」：先に確かめる
	var was_open: Array = s.dungeons.map(func(x): return x.opened)
	for x in s.dungeons:
		x.opened = false
	game.empty_ok = -1
	var turn0 := int(s.turn)
	game._on_month()
	await process_frame
	check(int(s.turn) == turn0 and s.settlement == null and find_label(game, "まだ ダンジョンを公開していません。"), "公開前に月を進めようとすると、確かめる")
	find_button(game, "やめる").pressed.emit()
	await process_frame
	for i in s.dungeons.size():
		s.dungeons[i].opened = was_open[i]
	# お金の守り：支払い3か月ぶんより少なければ、取り込むより先に 売る
	check(G.cashNeed() >= int(Core.fixedCosts(s)) * 3, "のこしたい魔貨は、支払いの3か月ぶんより多い")
	# お金が余っている月は、研究をすすめる。足りない素材は、要る分の袋を えらんでおく
	var purse := [s.maka, s.material, s.tutorial.operated]
	s.tutorial.operated = true
	s.maka = 5000
	s.material = 0
	var traded0 = s.tutorial.traded
	s.tutorial.traded = true
	check(game._study_task().get("action") == "resources", "お金が余っていて素材がなければ、素材のお店をすすめる")
	s.material = G.monsterLevelResearchCost() + 1000
	check(game._study_task().get("action") == "research", "素材が足りれば、研究をすすめる")
	s.tutorial.traded = false
	check(game._study_task().is_empty(), "ヴィータを一度も売っていない月は、まだできない研究を すすめない")
	s.tutorial.traded = traded0
	s.material = 0
	s.maka = 1
	check(game._study_task().is_empty(), "お金も素材も少なければ、研究をすすめない")
	_guide_tips(game)
	# 先月へった分は、「入れ直す」の1回でもどる
	var rd: Dictionary = s.dungeons[0]
	var rkey: String = G.monsterRanks()[0]
	var rkeep := [rd.opened, rd.garrison.duplicate(), rd.last.duplicate(true), int(s.turn), s.monsters.duplicate()]
	rd.opened = true
	rd.garrison = {rkey: 1}
	rd.last["lost_" + rkey] = 2
	s.turn = maxi(int(s.turn), game.RESTOCK_FROM)
	s.maka = 5000
	check(G.restockPlan().ok and game.nextCompanyTask().action == "restock", "へった分があれば、まとめて入れ直すのを すすめる")
	game._on_guide()
	check(int(rd.garrison[rkey]) == 3, "まとめて入れ直すと、へった分がもどる")
	rd.opened = rkeep[0]
	rd.garrison = rkeep[1]
	rd.last = rkeep[2]
	s.turn = rkeep[3]
	s.monsters = rkeep[4]
	s.maka = purse[0]
	s.material = purse[1]
	s.tutorial.operated = purse[2]
	# 名前のある冒険者の結果は、月の結果に出る
	var why0 = rep.get("reason")
	rep.reason = "ネームド冒険者のテスト（Lv9）が倒れて、ヴィータになった / ほか"
	check(game._named_lines(s) == ["テスト（Lv9）が倒れて、ヴィータになった"], "名前のある冒険者の結果が、月の結果に出る")
	rep.reason = why0
	if game.quiet != null:
		find_button(game.quiet, "くわしく").pressed.emit()
		await process_frame
		check(game.modal_key == "report", "「くわしく」で、いつもの結果が開く")
		game._close_modal()
	# 中を変えた効き目：前といまを、人の絵で並べる。変わらない月は出ない
	var Reach = load("res://scripts/ui/reach_row.gd")
	var reach_rows := func(): return game.find_children("*", "Control", true, false).filter(func(n): return n.get_script() == Reach)
	check(reach_rows.call().is_empty(), "中を変えていない月は、効き目の絵が出ない")
	rep.merge({"reachWas": 47, "reachNow": 71})
	s.reportOpen = true
	game.refresh(false)
	await process_frame
	var shown_reach: Array = reach_rows.call()
	check(shown_reach.size() == 1 and shown_reach[0].was == 5 and shown_reach[0].now == 7, "中を変えた月は、10人のうち何人かを前といまで見せる")
	rep.change = {"was": {"reach": 47, "vita": 1.0, "down": 10, "score": 60}, "now": {"reach": 71, "vita": 2.0, "down": 10, "score": 60}, "diff": [{"id": "vita", "good": true, "size": 3.0, "what": "帰りのワナを足した", "cells": [5]}, {"id": "reach", "good": true, "size": 2.4, "what": "宝箱を奥へ動かした", "cells": [9]}]}
	game.refresh(false)
	await process_frame
	check(find_text(game.modal, "帰りのワナを足した") and find_text(game.modal, "宝箱を奥へ動かした"), "どの直しが どの数に効いたかが、月の結果に出る")
	rep.erase("change")
	game._close_modal()
	# 効き目の動き：上の表のあとで、ふえた人だけが1人ずつ色づく
	var rows_like = load("res://scripts/ui/report_board.gd").new()
	rows_like.finished = false
	var rr: Control = Reach.new(47, 71)
	rr.after = rows_like
	root.add_child(rr)
	check(rr.lit == 5, "初めは、前と同じ人数")
	rr._process(0.05)
	check(rr.t == 0.0, "上の表を書き終わるまで待つ")
	rows_like.finished = true
	for i in 60:
		rr._process(0.05)
	check(rr.lit == 7 and rr.t < 0, "書き終わると、今の人数になって止まる")
	var seen_row: Control = Reach.new(71, 47)
	root.add_child(seen_row)
	check(seen_row.lit == 5 and not seen_row.is_processing(), "もう見た月は、動かない")
	for n in [rr, seen_row, rows_like]:
		n.free()
	# 店ができる・ひらく
	var opened_was: bool = d.opened
	game.map.rising.clear()  # 前のたしかめで建てた店の動きが、まだ残っていることがある
	game.map.openings.clear()
	game.map.stores_seen = null
	game.map._watch_stores(0.05)
	check(game.map.rising.is_empty() and game.map.openings.is_empty(), "ロードした店は動かない")
	game.map.stores_seen = {d.id: false}
	d.opened = true
	game.map._watch_stores(0.05)
	check(game.map.openings.has(d.id), "公開すると、開店の看板が出る")
	for i in 80:
		game.map._watch_stores(0.05)
	check(game.map.openings.is_empty(), "看板は、しばらくで消える")
	game.map.stores_seen = {}
	game.map._watch_stores(0.05)
	check(game.map.rising.has(d.id), "新しい店は、下から組み上がる")
	game.map.rising.clear()
	d.opened = opened_was
	game.map._watch_stores(0.05)
	game.map.openings.clear()
	# 称号アップの札：終わると（押しても）会話が出る
	var tv = load("res://scripts/ui/talk_view.gd").new()
	tv.state = s
	tv.scene = true
	tv.rank_up = 1
	tv.lines = Story.talkLines(Story.talks().filter(func(x): return x.id == "rankRumor")[0], s)
	game.add_child(tv)
	check(tv.rank_card != null and not tv._box.visible, "称号が上がった場面は、札から始まる")
	tv.rank_card.finish()
	check(tv.rank_card == null and tv._box.visible and tv.index == 0, "札のあとで、初めの文が出る")
	tv.free()
	await process_frame
	# 月を進めたあとの見まわり：客が来た店を順に見せ、全員が帰ると成績が出る
	var walk_was = d.lastWalk
	var turn_was: int = int(s.turn)
	var line: Array = range(d.rooms.size()).filter(func(i): return d.rooms[i] != "").slice(0, 10)
	var home: Array = line.duplicate()
	home.reverse()
	check(line.size() == 10, "落とし物の場面：歩ける床がある")
	var run := {"type": PatrolViewScene.Sim.TYPES.keys()[0], "job": "warrior", "trait": "usual", "level": 1, "outcome": "satisfied", "loot": null, "steps": line.map(func(c): return [c, "look", 100 - 6 * line.find(c), 0]), "back": home.slice(1)}
	d.lastWalk = [run]
	s.monthReport[0].merge({"vita": 9, "vitaKill": 2, "drops": 7}, true)
	s.settlement = {"month": 4}
	run.outcome = "pinch"
	d.lastWalk = [run]
	var people_was = s.monthReport[0].get("visitors", 0)
	s.monthReport[0].visitors = 0
	check(not game._month_tour(0) and not game.report_wait, "客が来なかった月は、見まわりは出ない")
	s.monthReport[0].visitors = maxi(1, int(people_was))
	check(game._month_tour(0) and game.overlay is PatrolViewScene and game.report_wait, "客が来た店の動きが開く")
	var pv = game.overlay
	check(pv.first and not pv.star.is_empty() and pv.time < 0.5 and pv.card == null, "見まわりは、はじめから見せる")
	check(pv.events.any(func(e): return "を落としていった" in e.text and e.t == pv.star.t), "できごとの文にも出る")
	pv.speed = 1.0
	pv.time = pv.star.t
	check(pv._scene_pace() < 1.0, "落とす瞬間だけ、ゆっくり")
	await process_frame
	pv.speed = 2.0
	check(pv._scene_pace() == 1.0, "「速い」なら、ゆっくりにしない")
	pv._toggle_mode()
	await process_frame
	check(pv.vitas.size() > 1 and pv.vita_all == 9, "けがをした所から、ヴィータがうかぶ")
	pv.time = 0.0
	check(pv._vita_shown() == 0, "ヴィータの数は0から")
	var t0: Dictionary = pv.tally()
	pv.time = pv.plan.duration
	var t1: Dictionary = pv.tally()
	var tr: Dictionary = pv.input.report
	check(t0.home + t0.down + t0.lost + t0.took == 0 and t1.home == int(tr.escaped) and t1.down == int(tr.souls) and t1.came == t1.home + t1.down, "左上の数：冒険者は0から始まり、月の記録で終わる（%s）" % [t1])
	check(t1.lost == int(tr.monsterLoss) and t1.took == int(tr.treasureTaken) and t0.monsters == t1.monsters + t1.lost and t0.goods == t1.goods + t1.took, "左上の数：魔物と宝は、減った分だけ残りが減る")
	pv.time = pv.vitas[0].t + pv.VITA_RISE + pv.VITA_FLY + 0.01
	check(pv._vita_shown() >= pv.vitas[0].n, "届いたら、数が増える")
	pv.time = pv.plan.duration
	pv.paused = false
	await process_frame
	await process_frame
	check(pv._vita_shown() == 9 and pv.card != null and find_label(pv.card, "%sの成績" % d.name), "全員が帰ると、その店の成績が出る")
	find_button(pv.card, "もう一度見る").pressed.emit()
	await process_frame
	await process_frame
	check(pv.card == null and pv.time < 1.0, "「もう一度見る」で、はじめから見なおせる")
	find_button(pv, "最速").pressed.emit()
	check(PatrolViewScene.last_speed == pv.speed and pv.speed > 2.0, "選んだ速さは、次の店でも同じ")
	pv.speed = 1.0
	# 2つの店：成績のあと、次の店へ。「全部とばす」で、のこりを見ないで月末へ
	game.tour = [0]
	game.overlay.closed.emit()
	await process_frame
	check(game.overlay is PatrolViewScene and game.overlay != pv and game.overlay.first and game.tour.is_empty(), "とじると、次の店の動きに移る")
	game.tour = [0]
	await create_timer(0.6).timeout
	check(UI.AudioMgr._bgm_name == "patrol" and UI.AudioMgr._bgm_player.playing, "冒険者が探索しているときの曲が鳴る")
	find_button(game.overlay, "全部とばす").pressed.emit()
	await process_frame
	check(game.overlay == null and game.tour.is_empty() and not game.report_wait and s.settlement != null, "「全部とばす」で、見まわりが終わる")
	s.settlement = null
	s.reportOpen = false
	game.report_wait = false
	game._close_overlay()
	s.monthReport[0].visitors = people_was
	d.lastWalk = walk_was
	s.turn = turn_was
	game.quiet_turn = -1
	game._close_view()
	for k in keep:
		s[k] = keep[k]
	game.refresh(false)
	await process_frame

# ためしのほら穴：A だけで、話 → 見る → 巣を動かす → 見る → 題の文 → 地図
func try_play(app, game) -> void:
	var v = game.first_try
	if v == null:
		return
	var before := JSON.stringify(G.state)
	check(v.talk != null and v.lair < 0, "ためし：巣を置く前に、話から始まる")
	var steps: Array = []
	for n in 3000:
		if not is_instance_valid(v) or game.first_try == null:
			break
		if steps.is_empty() or steps[-1] != v.step:
			steps.append(v.step)
		if v.step in ["front", "deep"]:
			v.patrol.time = maxf(v.patrol.time, v.patrol.plan.duration - 0.2)  # 見ている時間は、とばす
			await process_frame
		elif v.step == "move":
			await process_frame
			await process_frame
			check(v.spots.size() == 3 and v.spots.has(app.pad.selected), "ためし：パッドで、光る所がえらばれている")
			await joy(app, JOY_BUTTON_DPAD_LEFT)
			check(v.spots.has(app.pad.selected), "ためし：十字キーで、ほかの光る所へ動く")
			await joy(app, JOY_BUTTON_A)
			check(v.lair in v.Try.DEEP, "ためし：A で巣が奥へ動く")
		elif v.step == "card":
			v._end()
		else:
			await joy(app, JOY_BUTTON_A)
	check(steps == ["start", "front", "fail", "move", "deep", "win", "card"], "ためし：流れの順（%s）" % str(steps))
	check(before == JSON.stringify(G.state) or G.state.introSeen, "ためし：会社の状態は動かない")

func close_talks(game) -> void:
	if game.legend != null:
		game.legend.closed.emit()
	for n in 20:
		if game.talk_view == null:
			return
		game.talk_view.closed.emit()
		if game.first_try != null:  # ためしのほら穴は、じぶんの番（try_play）で押す
			game.first_try.closed.emit()
		if game.map_open != null:  # 物語から地図へ ひらく動きは、待たない
			game.map_open.finish()
		await process_frame

# 1つめのダンジョンを、ミルカの案内で掘る：道 → 宝箱 → 魔物の巣 → ボスの会話 → ボスの部屋 → 地図
func first_dig(game) -> void:
	var e = game.overlay
	check(e != null and e.step == "dig" and e.talk != null, "建てたら、中を掘る画面と ミルカの説明が出る")
	if e == null:
		return
	var d: Dictionary = G.state.dungeons[0]
	check(d.bossId == null and d.rooms.filter(func(v): return v != "").size() == 1, "はじめは、入口だけ")
	e.talk.get_child(0).closed.emit()
	await process_frame
	var had: float = G.state.maka
	var put := func(part: String, cells: Array):
		e._pick(part)
		e._stroke_start()
		for c in cells:
			e._paint(c, false)
		e._stroke_end()
	check(e.grid.guide.size() > 20 and find_button(e, "ボス") == null and find_button(e, "宝箱") == null, "道の見本が光り、まだ使わないパーツは出ない")
	put.call("path", [Core._at(1, 9), Core._at(2, 9)])
	check(e.step == "dig", "短い道では、まだ次へ進まない")
	e._undo()
	put.call("path", e.grid.guide.duplicate())
	check(e.step == "chest" and G.state.maka == had, "道が奥までのびると宝箱へ。はじめの分は、お金がかからない")
	put.call("treasure", [Core._at(5, 6)])
	check(e.step == "lair" and e.talk != null and not G.state.talksSeen.has("whyChest"), "はじめて宝箱を置くと、「なぜ 宝箱が」の話が出る")
	e.talk.get_child(0).closed.emit()
	await process_frame
	check(e.step == "lair" and e.talk == null and G.state.talksSeen.has("whyChest"), "話のあとは、魔物の巣へ")
	put.call("lair", [Core._at(9, 12)])
	check(e.step == "talk" and e.talk != null and d.bossId == null, "巣を置くと、ボスの会話が出る")
	check(G.validCompany(G.state), "とちゅうの形でも、セーブできる")
	e.talk.get_child(0).closed.emit()
	await process_frame
	check(e.step == "boss" and Core.person(G.state, d.bossId).name == "ポヨン" and find_button(e, "ボス") != null, "会話のあと、ポヨンがボスになり、部屋を置く")
	put.call("boss", [Core._at(14, 9)])
	check(e.step == "" and e.talk != null and Core.roomStats(d).ok and Core.freeDigs(G.state, d) == 0, "ボスの部屋を置くと、中が できあがる")
	e.talk.get_child(0).closed.emit()
	await process_frame
	var v = game.view
	check(game.overlay == null and v != null and v.command() == "stock" and v.tab == "monster" and game.month_btn.disabled, "中ができたら、そのまま魔物の仕入れへ。月はまだ進められない")
	await process_frame
	check(v.talk != null and v.mark.visible and v.mark.get_global_rect().encloses(game._status_chip("魔貨")) and game._status_chip("魔貨").has_area(), "「魔貨で買う」と話すあいだ、上の魔貨が赤く囲まれる")
	v.talk.get_child(0)._go_next()
	v.talk.get_child(0)._go_next()
	check(not v.mark.visible, "話が進むと、囲みは消える")
	v.talk.get_child(0).closed.emit()
	await process_frame
	var kept := [G.state.maka, G.state.books.duplicate(true), G.state.monsters.duplicate(), G.state.material]
	v.buy_btn.pressed.emit()
	await process_frame
	await process_frame
	check(G.totalGarrison(d) == 5 and v.tab == "chest" and v.talk != null, "魔物を置くと、ひとりでに宝箱のページへ移る")
	check(v.mark.visible and v.mark.get_global_rect().encloses(game._status_chip("素材")) and game._status_chip("素材").has_area(), "「素材で作る」と話すあいだ、上の素材が赤く囲まれる")
	v.talk.get_child(0).closed.emit()
	await process_frame
	game.refresh()
	check(game.month_btn.disabled and game.guide_btn.text == "宝を入れる", "宝を入れて公開するまでは、月を進められない（%s）" % game.guide_btn.text)
	d.garrison = {}
	G.state.maka = 0
	G.state.monsters = {}
	check(not G.setupOn(), "魔物を買うお金がないときは、とじこめない")
	G.state.maka = kept[0]
	G.state.monsters = kept[2].duplicate()
	G.state.material = 0
	check(not G.setupOn(), "宝を作る素材がないときは、とじこめない")
	G.state.books = kept[1]
	G.state.monsters = kept[2]
	G.state.material = kept[3]
	G.state.talksSeen = G.state.talksSeen.filter(func(t): return not t in ["stockMonster", "stockChest"])
	game._close_view()
	game.refresh()
	await close_talks(game)

# ゲームパッドのボタンを押して、はなす（pad.gd にじかにわたす）
# タイトルの「はじめる」はコウモリの大群が画面をうめてからセーブえらびへ進むので、出てくるまで待つ
func wait_button(app, text: String, frames := 600) -> void:
	for n in frames:
		if find_button(app.screen, text) != null:
			return
		await process_frame

func joy(app, button: int) -> void:
	for pressed in [true, false]:
		var ev := InputEventJoypadButton.new()
		ev.button_index = button as JoyButton
		ev.pressed = pressed
		app.pad._input(ev)
	await process_frame
	await process_frame

func key(app, code: int) -> void:
	for pressed in [true, false]:
		var ev := InputEventKey.new()
		ev.keycode = code as Key
		ev.physical_keycode = code as Key
		ev.pressed = pressed
		app.get_viewport().push_input(ev, true)
	await process_frame
	await process_frame

# 中を作る画面が出ているあいだは、矢印キーを方眼紙のカーソルにまかせる
func pad_key_checks(app) -> void:
	app.show_tester()
	await process_frame
	await process_frame
	check(not app.pad._keys_owned(), "パッド：テスターの一覧ではキーをパッドが受け持つ")
	app.screen._open_rooms()
	await process_frame
	await process_frame
	check(app.pad._keys_owned(), "パッド：中を作る画面ではキーを画面にまかせる")
	var r = app.screen.overlay
	var before: int = r.grid.cursor
	for pressed in [true, false]:
		var k := InputEventKey.new()
		k.keycode = KEY_RIGHT
		k.pressed = pressed
		Input.parse_input_event(k)
		await process_frame
	await process_frame
	check(r.grid.cursor != before and r.grid.cursor >= 0, "パッド：矢印キーで方眼紙のカーソルが動く（%d→%d）" % [before, r.grid.cursor])

func stick(app, axis: int, value: float) -> void:
	var ev := InputEventJoypadMotion.new()
	ev.axis = axis as JoyAxis
	ev.axis_value = value
	app.pad._input(ev)

func pad_text(app) -> String:
	var n = app.pad.selected
	return str(n.text) if n != null and is_instance_valid(n) and "text" in n else ""

# ゲームパッドだけで：タイトル → セーブえらび → 会話 → 経営の画面 → 小窓 → 中を作る
func pad_checks(app) -> void:
	var pad = app.pad
	app.show_title()
	await process_frame
	await joy(app, JOY_BUTTON_A)
	check(pad._lit_rect() == pad.selected.get_global_rect(), "パッド：えらんだボタンが光る")
	check(pad.mode == pad.Mode.FOCUS and pad_text(app) == "始める", "パッド：最初のひと押しで「始める」を選ぶ（%s）" % pad_text(app))
	await joy(app, JOY_BUTTON_A)
	await wait_button(app, "もどる")
	await process_frame
	await process_frame
	check(find_button(app.screen, "セーブ") == null and find_button(app.screen, "もどる") != null, "パッド：A でセーブ選びへ")
	check(pad_text(app) in ["続ける", "新しく始める"], "パッド：セーブ選びで枠のボタンを選んでいる（%s）" % pad_text(app))
	var first = pad.selected
	await joy(app, JOY_BUTTON_DPAD_DOWN)
	check(pad.selected != first and pad_text(app) in ["続ける", "新しく始める"], "パッド：下で次の枠へ")
	await joy(app, JOY_BUTTON_B)
	check(find_button(app.screen, "始める") != null, "パッド：B でタイトルにもどる")
	await joy(app, JOY_BUTTON_A)
	await wait_button(app, "もどる")
	await process_frame
	await process_frame
	await joy(app, JOY_BUTTON_DPAD_DOWN)
	await joy(app, JOY_BUTTON_DPAD_DOWN)
	await joy(app, JOY_BUTTON_A)
	G.giveFirstStore = false
	for n in 600:  # 暗転と、世界ができるのを待つ
		if app.screen.has_method("refresh"):
			break
		await process_frame
	var game = app.screen
	check(game.has_method("refresh") and G.state.turn == 1, "パッド：3つ目の枠で新しいゲームが始まる")
	if not game.has_method("refresh"):
		return
	# はじまりの語り：背景と文字だけ。A で進み、読みおわると物語へ
	check(game.legend != null and game.talk_view == null, "ニューゲームは、語りの画面から始まる")
	if not game.legend.started:
		check(UI.AudioMgr._bgm_name != "vel" and game.legend._text.text == "", "はじめは、暗いまま 曲も文字もない")
	await create_timer(game.legend.DARK + 0.4).timeout
	check(UI.AudioMgr._bgm_name == "vel" and UI.AudioMgr._bgm_player.playing and not game.legend.started, "間を置いて、文字より先に 曲が鳴りはじめる")
	await create_timer(game.legend.SOUND_LEAD).timeout
	check(game.legend.started and game.legend._text.text != "", "そのあと、文字が始まる")
	check(game.legend._text.done() and game.legend._text.modulate.a < 1.0 and game.legend.finish() and game.legend._text.modulate.a == 1.0 and not game.legend.finish(), "語りは、文がまるごと浮かび上がる。押すと出しきる")
	check(game.legend._text.voice == 0.0 and TalkView.VOICE[""] == 0.0, "語りと地の文では、文字の音は鳴らない")
	var typer: Control = game.legend._text
	typer.voice = 1.0
	typer.text = "あ、い……"
	typer._process(0.001)
	check(typer._type_at > 0.0 and UI.AudioMgr._type_player != null and UI.AudioMgr._type_player.stream != null, "文字が出るときに、音が鳴る")
	var typed_at: float = typer._type_at
	typer._time = 1000.0
	check(typer.done() and typer._type_at == typed_at, "出しおわったら、鳴らない")
	typer.voice = 0.0
	game.legend._show()
	for n in 60:
		if game.legend == null:
			break
		await joy(app, JOY_BUTTON_A)
	check(game.legend == null and not G.state.introSeen, "パッド：A だけで 語りを読み終えられる")
	# はじまりの物語：A で進む
	check(game.talk_view != null and game.talk_view.scene, "パッド：はじまりの物語が出る")
	if game.talk_view != null:
		var at: int = game.talk_view.index
		await joy(app, JOY_BUTTON_A)
		await joy(app, JOY_BUTTON_A)
		check(game.talk_view != null and game.talk_view.index > at, "パッド：A で会話が進む")
		check(pad.selected == game.talk_view._box and pad.selected.has_meta("pad_plain"), "パッド：会話の枠には、選んでいる金のわくを重ねない")
		for n in 400:
			if game.talk_view == null or not game.talk_view.scene:
				break
			await joy(app, JOY_BUTTON_A)
		check(game.first_try != null and not G.state.introSeen, "パッド：A だけで はじまりの物語を読み終え、ためしのほら穴へ")
		await try_play(app, game)
		check(G.state.introSeen and game.first_try == null, "ためしのほら穴が終わると、会社が始まる")
		# 物語 → 地図：暗くなって、地図がひらいてから、次の会話が出る
		check(game.map_open != null and game.talk_view != null and not game.talk_view.visible, "物語のあとは、地図がひらくまで 次の会話を出さない")
		for n in 900:
			if game.map_open == null:
				break
			await process_frame
			OS.delay_msec(5)
		check(game.map_open == null and game.talk_view != null and game.talk_view.visible, "地図がひらくと、次の会話が出る")
		game.talk_view.lines[game.talk_view.index].face = "explain"
		game.talk_view._show()
		check(game.talk_view._bust_art.texture == game.talk_view.portrait("secretary", "normal"), "地図の会話のミルカは、手が枠で切れない絵を使う")
	await close_talks(game)
	await process_frame
	await process_frame
	check(pad.selected == game.guide_btn, "パッド：経営の画面では「次にやること」のボタンを選ぶ（%s）" % pad_text(app))
	# 押せる物は、どれも手前にあって かくれていない
	var names: Array = pad.targets().map(func(t): return pad._text_of(t.n))
	check(names.has("☰") and names.has("１か月進める") and names.has("建設"), "パッド：上の帯と下のコマンドに届く")
	# 押すキーの印：ボタンの角に出る。X で「１か月進める」をえらぶ（押すのは A なので、月は進まない）
	pad._find_badges()
	check(pad._badges.any(func(b): return b.key == "X" and b.n == game.month_btn), "パッド：「１か月進める」に X の印が出る")
	var turn0: int = G.state.turn
	await joy(app, JOY_BUTTON_X)
	check(pad.selected == game.month_btn and G.state.turn == turn0, "パッド：X で「１か月進める」をえらぶだけ。月は進まない")
	check(pad.maker_of("Nintendo Switch Pro Controller") == "nintendo" and pad.maker_of("DualSense Wireless Controller") == "sony" and pad.maker_of("Xbox Series X Controller") == "", "コントローラーの種類で、印の字を変える")
	pad._select(game.guide_btn)
	# 小窓：開くと小窓の中だけをえらべる。B でとじる
	game.open_view("score")
	await process_frame
	await process_frame
	check(game.view != null and game.view.is_ancestor_of(pad.selected), "パッド：小窓を開くと、小窓の中を選ぶ")
	names = pad.targets().map(func(t): return str(t.n.get("text")))
	check(names.has("とじる") and names.has("建設"), "パッド：メニューの画面を開いたまま、下のメニューにも届く")
	game.open_view("books")
	await process_frame
	await process_frame
	names = pad.targets().map(func(t): return str(t.n.get("text")))
	check(not names.has("１か月進める") and names.has("とじる"), "パッド：小窓の後ろのボタンは 選べない")
	# L・R：となりの見出しへ。はしから はしへも回る
	pad._find_badges()
	check(["L", "R", "B"].all(func(k): return pad._badges.any(func(b): return b.key == k)), "パッド：見出しに L・R、とじるに B の印が出る")
	await joy(app, JOY_BUTTON_RIGHT_SHOULDER)
	check(game.view.tab == "bs", "パッド：R で となりの見出しへ（%s）" % game.view.tab)
	await joy(app, JOY_BUTTON_LEFT_SHOULDER)
	await joy(app, JOY_BUTTON_LEFT_SHOULDER)
	check(game.view.tab == "notes" and game.view.is_ancestor_of(pad.selected), "パッド：L で、はじめの見出しから おわりへ回る（%s）" % game.view.tab)
	await joy(app, JOY_BUTTON_B)
	check(game.view == null, "パッド：B で小窓がとじる")
	check(pad.selected == game.guide_btn, "パッド：小窓をとじたら「次にやること」にもどる（後ろの「１か月進める」をえらばない。%s）" % pad_text(app))
	# ☰メニュー：＋で開き、B でとじる
	await joy(app, JOY_BUTTON_START)
	check(game.menu != null, "パッド：＋でメニューが開く")
	await joy(app, JOY_BUTTON_B)
	check(game.menu == null, "パッド：B でメニューがとじる")
	# 建設の小窓：A で開き、B でとじる
	await joy(app, JOY_BUTTON_A)
	check(game.drawer != null, "パッド：「次にやること」を A で押すと建設の小窓が開く（選んでいる：%s・会話 %s）" % [pad_text(app), game.talk_id])
	await joy(app, JOY_BUTTON_B)
	check(game.drawer == null, "パッド：B で建設の小窓がとじる")
	# 左スティック：十字キーと同じように えらぶ。矢印のカーソルは出ない（ユーザー指示 2026-12-28）
	stick(app, JOY_AXIS_LEFT_X, 1.0)
	for n in 3:
		await process_frame
	stick(app, JOY_AXIS_LEFT_X, 0.0)
	await process_frame
	check(pad.mode == pad.Mode.FOCUS and pad.selected != null and pad.selected != game.guide_btn, "パッド：左スティックで となりへうつる（%s）" % pad_text(app))
	# 建てる場所をえらぶときだけ、矢印が出る
	game._on_guide()
	game._arm_build()
	await process_frame
	await process_frame
	if game.talk_view != null:
		check(pad.mode == pad.Mode.FOCUS, "パッド：場所選びの会話が出ている間は、矢印を出さない")
	await close_talks(game)
	for n in 3:
		await process_frame
	check(pad.mode == pad.Mode.POINTER, "パッド：場所選びでは、矢印が 一人でに出る")
	var at0: Vector2 = pad.pointer
	stick(app, JOY_AXIS_LEFT_X, 1.0)
	for n in 6:
		await process_frame
	stick(app, JOY_AXIS_LEFT_X, 0.0)
	check(pad.pointer.x > at0.x, "パッド：左スティックで 矢印が動く")
	pad.pointer = at0
	await joy(app, JOY_BUTTON_A)
	for n in 3:
		await process_frame
	check(G.state.dungeons.size() == 1 and pad.mode == pad.Mode.FOCUS, "パッド：初めに矢印が出た所で A を押すと建ち、矢印が消える（店 %d）" % G.state.dungeons.size())
	await close_talks(game)
	game._open_drawer("")
	G.state.selected = null
	game.refresh(false)
	await process_frame
	# 地図の店：えらんで A を押すと詳細が開き、その中へうつる。B でとじる
	if G.state.dungeons.size() == 1:
		var pin: Control = null
		for t in pad.targets():
			if pad._text_of(t.n) == str(G.state.dungeons[0].name) and t.n.has_meta("pad_point"):
				pin = t.n
		check(pin != null, "パッド：地図の店を 選べる")
		if pin != null:
			pad._select(pin)
			await joy(app, JOY_BUTTON_A)
			await process_frame
			check(not game.tip.visible, "パッド：店を選んだあと、地図のふきだしが残らない")
			check(game.detail != null and game.detail.is_ancestor_of(pad.selected), "パッド：店を A で押すと、詳細の中を選ぶ（%s）" % pad_text(app))
			await joy(app, JOY_BUTTON_B)
			check(game.detail == null, "パッド：B で詳細がとじる")
	# 建設の小窓：押すたびに作り直されても、えらんだ所は動かず、左右で となりへ（地図へは とばない。ユーザー指摘 2027-01-01）
	var seen_keep: Array = G.state.talksSeen.duplicate()
	var op_keep: bool = G.state.tutorial.operated
	G.state.talksSeen.append_array(["stockMonster", "stockChest"])
	G.state.tutorial.operated = true
	game._open_drawer("build")
	await process_frame
	for t in pad.targets():
		if pad._text_of(t.n) == "素材を掘る工場":
			pad._select(t.n)
	for side in 2:
		await joy(app, JOY_BUTTON_A)
		await joy(app, JOY_BUTTON_DPAD_LEFT if side == 0 else JOY_BUTTON_DPAD_RIGHT)
		check(game.drawer.is_ancestor_of(pad.selected) and pad_text(app) == ["ダンジョン", "素材を掘る工場"][side], "パッド：建設の小窓で、押したあとも 左右で となりへ（%s）" % pad_text(app))
	await joy(app, JOY_BUTTON_DPAD_RIGHT)
	check(game.drawer.is_ancestor_of(pad.selected), "パッド：建設の小窓から、左右では 地図へ出ない（%s）" % pad_text(app))
	G.state.build.type = "dungeon"
	game._open_drawer("")
	game.refresh(false)
	await process_frame
	# 下のメニュー：決定しても えらんだまま。左右で となりへ、上で中へ、中から下で もどる
	pad._select(game.commands.stock)
	await joy(app, JOY_BUTTON_A)
	check(game.view != null and pad.selected == game.commands.stock, "パッド：下のメニューで決定しても、メニューをえらんだまま（%s）" % pad_text(app))
	await joy(app, JOY_BUTTON_DPAD_LEFT)
	check(pad.selected.has_meta("pad_menu") and pad.selected != game.commands.stock, "パッド：そのまま左右で となりのメニューへ（%s）" % pad_text(app))
	await joy(app, JOY_BUTTON_DPAD_UP)
	check(game.view.is_ancestor_of(pad.selected), "パッド：上で 開いている画面の中へ（%s）" % pad_text(app))
	for n in 12:
		if pad.selected.has_meta("pad_menu"):
			break
		await joy(app, JOY_BUTTON_DPAD_DOWN)
	check(pad.selected == game.commands.stock, "パッド：下で、いま開いているメニューへもどる（%s）" % pad_text(app))
	await joy(app, JOY_BUTTON_B)
	check(game.view == null, "パッド：B でメニューの画面がとじる")
	G.state.talksSeen = seen_keep
	G.state.tutorial.operated = op_keep
	game.refresh(false)
	await process_frame

	# 中を作る：十字キーでマスをえらんで掘れる。Y で元にもどす、B でとじる
	app.show_title()
	app._on_slot(1)
	game = app.screen
	await close_talks(game)
	var d: Dictionary = G.state.dungeons[0]
	# 前のたしかめで月末の確認中のままなら、ここだけ外す（中を変えられるように。このあと何も確かめない）
	G.state.settlement = null
	G.state.outcome = null
	G.coreOp("resetRooms", [d.id])
	game.open_view("admin", "facilities")
	await process_frame
	var go_rooms := find_button(game.view, "中を作る")
	check(go_rooms != null, "「ダンジョン」の画面に「中を作る」がある")
	if go_rooms != null:
		go_rooms.pressed.emit()
	check(game.view == null and game.overlay != null and game.overlay.dungeon_id == d.id, "「ダンジョン」の画面から、中を作る画面へ行ける")
	if game.overlay == null:
		game.open_rooms(d)
	await process_frame
	await process_frame
	var ed = game.overlay
	var grid: Control = ed.grid
	var area := Core.roomArea(d)
	ed._pick("entrance")
	pad._set_mode(pad.Mode.FOCUS)
	await process_frame
	check(pad.selected == grid, "パッド：中を作る画面では、初めに方眼紙を選ぶ")
	grid.cursor = (area.rows - 1) * Core.GRID_W + 2
	await joy(app, JOY_BUTTON_DPAD_RIGHT)
	check(grid.cursor % Core.GRID_W == 3, "パッド：十字キーで1マス動く")
	var before: Array = d.rooms.duplicate()
	await joy(app, JOY_BUTTON_A)
	check(d.rooms != before, "パッド：マスを選んで A で置ける（%s）" % ed.hint.text)
	await joy(app, JOY_BUTTON_Y)
	check(d.rooms == before, "パッド：Y で元にもどす")
	# 手を止めると、そのマスで押せるキーの説明が出る。マウス用の言葉は出ない
	check(pad.by_pad and ed.undo_btn.text == "元にもどす", "パッド：元にもどすに、キーボードの名前を書かない")
	ed._pick("")
	check(ed.card_text.text.contains("Xでけせる") and not ed.card_text.text.contains("右クリック"), "パッド：けす説明が、パッドのボタンの名前になる（%s）" % ed.card_text.text)
	ed._pick("path")
	grid.cursor = Core.roomsOf(d).find("entrance")
	if grid.cursor >= 0:
		check(ed._pad_keys().any(func(k): return k[0] == "X"), "パッド：置いた物の上では、X でけすと出る")
	grid.cursor = d.rocks[0] if d.rocks.size() else 0
	check(d.rocks.is_empty() or ed._pad_keys().is_empty(), "パッド：岩の上では、押せるキーを出さない（%s）" % [ed._pad_keys()])
	# A を押したまま うごかすと、続けて掘れる
	ed._pick("path")
	var free := -1
	for c in range(0, area.rows * Core.GRID_W):
		var line := range(c, c + 3)
		if c % Core.GRID_W + 3 < area.cols and line.all(func(i): return d.rooms[i] == "" and not d.rocks.has(i) and not d.rocks.has(float(i))):
			free = c
			break
	check(free >= 0, "パッド：掘る場所がある")
	grid.cursor = free
	check(ed._pad_keys() == [["A", "掘る"]], "パッド：土の上では、A で掘ると出る（%s）" % [ed._pad_keys()])
	pad._select(grid)
	grid.cursor = free
	for pressed in [true, false]:
		var hold := InputEventJoypadButton.new()
		hold.button_index = JOY_BUTTON_A
		hold.pressed = pressed
		app.pad._input(hold)
		if pressed:
			await joy(app, JOY_BUTTON_DPAD_RIGHT)
			await joy(app, JOY_BUTTON_DPAD_RIGHT)
	check(range(free, free + 3).all(func(i): return d.rooms[i] == "path"), "パッド：A を押したまま 動かすと、3マス続けて掘れる")
	await joy(app, JOY_BUTTON_X)
	check(d.rooms[free + 2] == "", "パッド：X で けす")
	await joy(app, JOY_BUTTON_RIGHT_SHOULDER)
	check(ed.right_panel.is_ancestor_of(pad.selected), "パッド：R で 右の欄へとぶ")
	await joy(app, JOY_BUTTON_LEFT_SHOULDER)
	check(ed.left.is_ancestor_of(pad.selected) and pad.selected.button_pressed, "パッド：L で 左の、いまのパーツへとぶ")
	await joy(app, JOY_BUTTON_LEFT_SHOULDER)
	check(pad.selected == grid, "パッド：もう一度 L で 方眼紙へもどる")
	pad._set_mode(pad.Mode.MOUSE)
	await key(app, KEY_L)
	check(ed.left.is_ancestor_of(pad.selected), "キーボード：L で 左の欄へとぶ")
	var tool0: String = ed.tool
	await key(app, KEY_DOWN)
	await key(app, KEY_ENTER)
	check(ed.tool != tool0 and pad.selected == grid, "キーボード：矢印と Enter でパーツをえらぶと、方眼紙へもどる（%s）" % ed.tool)
	await key(app, KEY_R)
	check(ed.right_panel.is_ancestor_of(pad.selected), "キーボード：R で 右の欄へとぶ")
	await key(app, KEY_R)
	check(pad.selected == grid, "キーボード：もう一度 R で もどる")
	# 右の欄のページ
	pad._select(ed.page_btns.found)
	await joy(app, JOY_BUTTON_A)
	check(ed.page == "found", "パッド：右の欄のページを A でえらべる")
	await joy(app, JOY_BUTTON_B)
	check(game.overlay == null, "パッド：B で中を作る画面がとじる")

func _init() -> void:
	G.worksFast = true  # 数か月かかる仕事は works_checks で見る。ほかは、すぐにできあがる流れで見る
	# テストのとちゅうでスクリプトがまちがうと、終わらずに止まってしまう。時間切れで「だめ」として終える
	create_timer(240).timeout.connect(func():
		printerr("画面の確かめ：時間切れ（とちゅうで止まった。上の SCRIPT ERROR を見る）")
		quit(1))
	G.storage = Storage.MemoryStorage.new()
	var app = load("res://scenes/main.tscn").instantiate()
	root.add_child(app)
	await process_frame
	root.size = Vector2i(1280, 720)  # 画面なしでは窓が 64×64 になり、字の高さが 2倍くらいに計算される
	await process_frame
	check(UI.AudioMgr._bgm_name == "title" and UI.AudioMgr._bgm_player.playing, "タイトルで、曲が鳴る")
	check(UI.AudioMgr._rising and UI.AudioMgr._fade < 0.9, "曲は、だんだん大きくなる（いま %s）" % UI.AudioMgr._fade)
	app.screen.t = app.screen.PULSE / 2
	app.screen._process(0.0)
	check(app.screen.start_btn.modulate.a < 0.5, "「始める」が、じんわり うすくなる")
	# セーブえらびの左上「テスター」で、ダンジョンのテスターが開く（開発中だけのボタン）
	app.screen._show_slots()
	var tb := find_button(app.screen, "テスター")
	check(UI.AudioMgr._bgm_name == "slots" and UI.AudioMgr._bgm_player.stream is AudioStreamMP3 and UI.AudioMgr._bgm_player.stream.loop, "セーブえらびで、曲がくり返し鳴る")
	check(tb != null, "セーブ選びに テスターの入口がある")
	if tb != null:
		tb.pressed.emit()
		await process_frame
		check(app.screen.get_script() == load("res://scripts/ui/tester_screen.gd"), "テスターの入口を押すと テスターが開く")
		find_button(app.screen, "タイトルへ").pressed.emit()
		await process_frame
		app.screen._show_slots()
		find_button(app.screen, "うわさの試作").pressed.emit()
		await process_frame
		check(app.screen.get_script() == load("res://scripts/ui/rumor_lab_view.gd"), "うわさの試作の入口を押すと 試作が開く")
		find_button(app.screen, "やめる").pressed.emit()
		await process_frame
	app._on_slot(1)
	# 地図を裏で描いている最中に「初めから」：落ちずに、別の世界の新しい画面になる
	var first_game = app.screen
	await process_frame
	var first_seed = G.state.seed
	first_game._toggle_menu()
	first_game._restart()
	await process_frame  # とじたメニューの同じ名前のボタンが消えるのを待つ
	find_button(first_game, "初めから").pressed.emit()
	for n in 6:
		await process_frame
	check(app.screen != first_game and G.state.seed != first_seed and G.state.turn == 1, "「初めから」で、別の世界の新しいゲームになる")
	var game = app.screen
	await close_talks(game)

	# はじまりの物語のあと、地図の光る所から1店目の場所をえらぶ
	check(G.firstPicking() and G.state.dungeons.is_empty() and G.state.build.armed and game.talk_view == null and G.state.talksSeen.has("firstSite"), "はじまりの物語のあと、場所の説明を聞いて、1店目の場所を選ぶ")
	check(Story.talkLines({"id": "firstSite"}, G.state).size() <= 2, "場所えらびの前の話は、短い")
	check(game.drawer == null and game.guide_paper.visible and game.guide_text.text.contains("光っている所") and not game.guide_btn.visible and game.month_btn.disabled, "場所を選ぶまで、月は進めない")
	check(G.firstSites().size() >= 2 and game.map._first_spot() == Vector2(G.firstSites()[0].pos.x, G.firstSites()[0].pos.y), "選べる所が2つより多く光る")
	game._on_build_point(Vector2(50, 50))
	check(G.state.dungeons.is_empty() and G.state.build.armed, "光っていない所には建たない")
	var spot: Dictionary = G.firstSites()[1].pos
	check(game._site_text(Vector2(spot.x + 10, spot.y)).contains("の近く"), "光る所を指すと、近くの町と客が分かる")
	game._on_build_point(Vector2(spot.x + 10, spot.y))
	check(G.state.dungeons.size() == 1 and G.state.dungeons[0].x == spot.x and G.state.selected == null, "選んだ所に、1店目ができる")
	await process_frame
	check(game.talk_id == "built", "建つと、ミルカの案内が出る（%s）" % game.talk_id)
	check(Story.talkLines({"id": "built"}, G.state).any(func(l): return l.text.contains(G.cityAccess(spot.x, spot.y).city.name)), "建ったあと、えらんだ所の町の話をする")
	check(game.month_btn.disabled, "中ができるまで、月は進めない")
	await close_talks(game)
	await first_dig(game)
	check(game.month_btn.disabled, "公開するまで、月は進められない")
	game._guide_say("ヴィータを取り込んで魔力を150にすると「うわさの魔族」に近づくよ")
	check(not game.guide_text.text.contains("うわ\n") and game.guide_text.text.contains("「うわさの魔族」") and game.guide_text.text.count("\n") == 1, "「次にやること」は、ことばの途中で折らない（%s）" % game.guide_text.text)
	var src := FileAccess.get_file_as_string("res://scripts/ui/game_screen.gd")
	var rx := RegEx.create_from_string("\"text\": .*\"label\": \"([^\"]+)\"")
	var long: Array = rx.search_all(src).map(func(m): return m.get_string(1)).filter(func(l): return game._wide(l, 14) > game.GUIDE_BTN)
	check(long.is_empty(), "「次にやること」のボタンの字は、ぜんぶ入る（%s）" % [long])
	for m in RegEx.create_from_string("\"text\": \"([^\"]+)\"").search_all(src):
		game._guide_say(m.get_string(1).c_unescape().replace("%s", "はじまりの洞くつ").replace("%d", "12"))
		check(game.guide_text.text.count("\n") <= 2, "案内の文は3行まで（%s）" % game.guide_text.text)
	game.refresh(false)
	check(game.guide_btn.text == "魔物を置く", "初めの「次にやること」は、魔物を置く（%s）" % game.guide_btn.text)
	# はじめの月：見まわりが先に出て、成績のあと月末の報告が開く
	var d1: Dictionary = G.state.dungeons[0]
	G.buyMonsters("slime:lv1", 5)
	G.deployMonsters(d1, "slime:lv1", 5)
	G.coreOp("fillChest", [d1.id, "coins", 6])  # 客の多い地図でも、1か月でからにならない数
	game.refresh()
	await close_talks(game)
	check(game.guide_btn.text == "公開する", "準備ができたら「公開する」（%s）" % game.guide_btn.text)
	game._on_guide()
	await process_frame
	# 看板に名前を書いてから公開する（ユーザー指示 2026-12-30）
	var sign = game.overlay
	check(sign != null and sign.edit.text == d1.name and not d1.opened, "はじめて公開するときは、看板に名前を書く")
	find_button(sign, "やめる").pressed.emit()
	await process_frame
	check(game.overlay == null and not d1.opened and G.unnamed(d1), "「やめる」なら、公開しない")
	game._on_guide()
	await process_frame
	sign = game.overlay
	sign.edit.text = "  "
	find_button(sign, "この名前で公開する").pressed.emit()
	check(game.overlay == sign and not d1.opened and sign._warn.text != "", "空の名前では公開しない")
	find_button(sign, "名前の案").pressed.emit()
	var idea: String = sign.edit.text
	check(idea.length() > 0 and G.nameIdeas(d1).has(idea) and G.nameIdeas(d1).all(func(n): return G.nameOk(n) and n.length() <= 14), "名前の案を出せる（%s）" % str(G.nameIdeas(d1)))
	find_button(sign, "この名前で公開する").pressed.emit()
	await process_frame
	check(not game.month_btn.disabled, "公開したら、月を進められる")
	check(d1.opened and d1.name == idea and not G.unnamed(d1) and game.overlay == null, "付けた名前で公開する")
	await close_talks(game)
	game._on_month()
	await process_frame
	check(game.overlay != null and game.modal_key == "" and G.state.settlement != null, "1か月目は、報告の前に巡回が出る")
	find_button(game.overlay, "結果まで進める").pressed.emit()
	await process_frame
	await process_frame
	var see := find_button(game.overlay, "月末へ")
	check(see != null, "成績に「月末へ」がある")
	if see != null:
		see.pressed.emit()
		await process_frame
		check(game.overlay == null and game.modal_key == "report", "「月末へ」で、月末の報告が開く")
	find_button(game, "月末を終える").pressed.emit()
	await process_frame
	check(game.talk_view != null and game.talk_id == "firstGuests", "そのあと第1話が出る（%s）" % game.talk_id)
	await close_talks(game)
	# はじめて中を直す：話すと中を作る画面が開き、手前の宝箱 → 奥の床 の順に光る
	var fix = game.overlay
	check(fix != null and fix.get("mend") == true and fix.tool == "move" and fix.grid.guide == Core.mendChests(d1) and fix.grid.guide.size() == 1, "成功のあと、宝箱を動かす案内で 中を作る画面が開く")
	fix._move_press(fix.grid.guide[0])
	check(fix.grid.guide.size() > 3 and fix.grid.guide.all(func(i): return d1.rooms[i] == "path"), "宝箱を持つと、置く所が光る")
	fix._move_press(fix.grid.carry)
	fix.held = false
	find_button(fix, "自分で 好きに直す").pressed.emit()
	check(not fix.mend and fix.info.visible and fix.grid.guide.is_empty(), "案内をしまえる")
	fix.closed.emit()
	await process_frame
	check(game.guide_text.text.contains("宝箱を、奥の") and game.guide_btn.text == "中を作る", "「次にやること」が、宝を奥へ動かすことをすすめる（%s）" % game.guide_text.text)
	var shape_was: Array = d1.rooms.duplicate()
	game._on_guide()
	await process_frame
	find_button(game.overlay, "ミルカに まかせる").pressed.emit()
	await process_frame
	check(not G.chestShallow(d1) and not game.overlay.mend and game.overlay.talk != null, "おまかせで宝箱が奥へ動き、しめくくりの会話が出る")
	game.overlay.talk.get_child(0).closed.emit()
	await process_frame
	check(game.overlay == null and not game.guide_text.text.contains("宝箱を、奥の"), "直しおわると、地図にもどる")
	d1.rooms = shape_was
	game.refresh()
	# 決算書の「豆知識」：読める題を押すと、中身が出る
	game.open_view("books")
	game.view._on_tab("notes")
	await process_frame
	var note := find_button(game.view, "魔物は在庫")
	check(note != null and not note.disabled and find_button(game.view, "？？？").disabled, "豆知識は、条件がそろった題だけ読める")
	note.pressed.emit()
	await process_frame
	check(find_any(game.view, "魔物消耗費"), "題を押すと、豆知識が読める")
	game._close_view()
	# 決算発表会：決算書がふえたら開く → クリックでとばす → 決算書へ → もう一度 → おわる
	var keep_books: Dictionary = G.state.books.duplicate(true)
	var keep_cash: Dictionary = {"maka": G.state.maka, "cashSales": G.state.cashSales, "log": G.state.log.duplicate()}
	G.state.books.pl = {"soulGain": 1200.0, "upkeep": -300.0}
	G.closeYear(12)
	game.refresh(false)
	await process_frame
	await process_frame
	check(game.view != null and game.view.has_method("skip") and game.view.busy and game.view.done_btn.disabled, "決算をしたら、決算発表会が開く")
	game.view.skip()
	check(not game.view.busy and game.view.cells.all(func(c): return c.mark.text != "" and c.value.text != "") and game.view.speech.text.contains("リブラ"), "3つの点と格付けが出る")
	find_button(game.view, "決算書を見る").pressed.emit()
	await process_frame
	check(find_any(game.view, "売上総利益") and find_button(game.view, "格付け") != null, "発表会から決算書へ行ける")
	for k in ["pl", "bs", "cf", "journal"]:  # 紙の帳簿の見た目。中身が よこに はみ出さない
		game.view._on_tab(k)
		await process_frame
		await process_frame
		var bw: float = game.view._scroll.get_child(0).size.x
		check(game.view.panel.get_theme_stylebox("panel") is Ledger and bw <= game.view._scroll.size.x, "決算書（%s）は帳簿の紙で、よこに おさまる（%d）" % [k, bw])
	game.view._on_tab("pl")
	await process_frame
	find_button(game.view, "格付け").pressed.emit()
	await process_frame
	game.view.skip()
	G.state.books.from = G.state.turn
	await _rating_lines(game)
	game.open_view("rating", G.state.books.reports.size() - 1)
	await process_frame
	game.view.skip()
	find_button(game.view, "方針を決める").pressed.emit()
	await process_frame
	check(find_any(game.view, "ためる年") and game.policy_btn.visible, "発表会のあと、今年の方針を選ぶ画面へ行ける")
	find_button(game.view, "「ためる年」").pressed.emit()
	await process_frame
	check(game.view == null and G.state.books.policy.id == "cash" and not game.policy_btn.visible and true, "方針を決めると、地図にもどる")
	game.open_view("admin", "goals")
	await process_frame
	check(find_any(game.view, "ためる年") and find_any(game.view, "営業したダンジョン"), "目標の画面に、目標と方針の進みぐあいが出る")
	game._close_view()
	game.open_view("rating", G.state.books.reports.size() - 1)
	await process_frame
	game.view.skip()
	find_button(game.view, "終わる").pressed.emit()
	await process_frame
	check(game.view == null, "「終わる」で地図にもどる")
	# 立ち絵：話していない人も息をする。「すくなめ」なら止まった絵
	var breath_view: Control = load("res://scripts/ui/talk_view.gd").new()
	breath_view.state = G.state
	breath_view.scene = true
	breath_view.lines = [{"who": "secretary", "text": "はい。", "bg": "office"}, {"who": "lord", "text": "うむ。"}, {"who": "bank_officer", "text": "ええ。"}]
	game.add_child(breath_view)
	await create_timer(0.5).timeout
	var power := func(side: String): return breath_view._actors[side].material.get_shader_parameter("power")
	check(power.call("right") == 1.0, "話しているミルカは、息をする")
	breath_view._go_next()
	await create_timer(0.5).timeout
	check(breath_view.index == 1 and power.call("left") == 1.0 and power.call("right") == 1.0, "ヴェルが話している間も、ミルカは息をする")
	breath_view.index = 2
	breath_view._show()
	check(breath_view._actors.right.material == null, "表にない人物は、止まった絵のまま")
	game.motion.reduced = true
	breath_view.index = 1
	breath_view._show()
	check(breath_view._actors.left.material == null, "「すくなめ」なら、立ち絵も止まる")
	breath_view.lines = [{"who": "nero", "text": "はい。"}, {"who": "secretary", "text": "ひゃあ。"}]
	breath_view.index = 0
	breath_view._show()
	check(breath_view._actors.right.modulate.a < 1.0, "霊体のネロは、後ろがすける")
	breath_view.index = 1
	breath_view._show()
	check(breath_view._actors.right.modulate.a == 1.0, "次に話す人は、すけない")
	game.motion.reduced = false
	breath_view.queue_free()
	# 動き：お金は前の数から数え、月末は夜になってから 結果が出る。「すくなめ」なら すぐ
	var mo: Control = game.motion
	var mo_from: float = G.state.maka
	mo._shown.maka = mo_from
	G.state.maka = mo_from + 120
	game.refresh(false)
	check(mo._count.has("maka") and mo._labels.maka.label.text == Core.js_str(mo_from), "増えたお金は、前の数から数え始める")
	mo._process(0.1)
	check(find_any(mo.bar, "+120"), "増えた分が「+120」と出る")
	mo._process(1.0)
	check(not mo._count.has("maka") and mo._labels.maka.label.text == Core.js_str(mo_from + 120), "数え終わると、今の数になる")
	mo._last_turn = 5
	mo._was_closing = false
	check(mo.month(6, true, false), "月末に入ると、日がくれる")
	var win := Control.new()
	game.add_child(win)
	mo.reveal_after(win)
	check(win.modulate.a == 0.0 and mo.veil != null, "結果は、夜になるまで待つ")
	mo.skip()
	check(mo.veil == null and mo.sky == mo.NIGHT and not mo.busy(), "クリックで、待ち時間をとばせる")
	mo.month(6, false, false)
	check(mo.busy(), "月末を終えると、朝になる")
	mo.reduced = true
	check(not mo.month(7, true, false) and mo.sky == mo.NIGHT and not mo.busy(), "「動き：すくなめ」なら、待たない")
	mo.month(int(G.state.turn), false, false)
	check(game.map.modulate == Color.WHITE, "昼の地図は、もとの色")
	# 街道を歩く冒険者：先月の数を見せる
	var long_road := PackedVector2Array([Vector2.ZERO, Vector2(4000, 0)])
	var walk_of := func(last: Dictionary): return game.map._walk_path({"id": "walk", "last": last}, long_road)
	check(walk_of.call({"visitors": 0}) == null, "先月だれも来なかった店へは、だれも歩かない")
	var busy: Dictionary = walk_of.call({"visitors": 40, "escaped": 30, "treasureTaken": 10})
	var calm: Dictionary = walk_of.call({"visitors": 8, "escaped": 0, "treasureTaken": 0})
	check(busy.go == 4 and calm.go == 1, "はやる店ほど、たくさん歩く")
	check(busy.home == 3 and busy.rich == 1 and calm.home == 0, "帰りに歩くのは、生きて帰った割合。宝の光は、持ち帰った割合")
	G.state.maka = mo_from
	game.refresh(false)
	check(not mo._count.has("maka"), "「すくなめ」なら、数はすぐ変わる")
	mo.reduced = false
	win.queue_free()
	# 動き：月が進むと、工事・研究・人の目もりがのびる。できあがりは、うまってから お祝いへ
	var wst: Dictionary = G.state
	var wk_keep := [wst.works, wst.turn, wst.trip, G.state.settlement, wst.talkLog]
	var wk: Control = game.works_panel
	wst.works = Core.emptyWorks()
	wst.trip = null
	wst.settlement = null
	wst.turn = maxi(int(wst.turn), 14)
	wst.works.study.now = {"op": "research", "args": ["type"], "title": "ためしの研究", "months": 2, "end": int(wst.turn) + 2}
	wk.visible = true
	wk.show_state()
	check(wk._moves.is_empty(), "始めた月は、目もりは動かない")
	wst.turn += 1
	wk.show_state()
	check(wk._moves.has("study") and not wk.finishing() and wk._moves.study.label.text == "あと2か月", "月が進むと、目もりがのび始める")
	wk.sig = 0
	wk.show_state()
	check(wk._moves.study.label.text == "あと2か月", "とちゅうで描き直しても、字は先に変わらない")
	wk.paused = true
	wk._process(0.05)
	check(wk._moves.study.job.fill == 0.0, "地図が見えていない間は、待つ")
	wk.paused = false
	for i in 9:
		wk._process(0.05)
	check(wk._moves.study.job.fill == 1.0 and wk._moves.study.label.text == "あと1か月", "のびきると、残りの月が変わる")
	for i in 9:
		wk._process(0.05)
	check(wk._moves.is_empty(), "動きは1秒以内に終わる")
	wst.works.study.now = null
	wst.works.news = [{"lane": "study", "title": "ためしの研究", "text": "できた", "ok": true}]
	wk.show_state()
	check(wk.finishing(), "できあがった仕事は、最後の目もりがうまる")
	wk.hold()
	wk.skip()
	check(wk.veil == null and not wk.finishing(), "クリックで、とばせる")
	wst.works.news = []
	wst.works.study.now = {"op": "research", "args": ["type"], "title": "ためしの研究", "months": 2, "end": int(wst.turn) + 2}
	wk.show_state()
	wst.turn += 1
	mo.reduced = true
	wk.show_state()
	check(wk._moves.is_empty(), "「すくなめ」なら、すぐ変わる")
	mo.reduced = false
	wst.works = wk_keep[0]
	wst.turn = wk_keep[1]
	wst.trip = wk_keep[2]
	wst.settlement = wk_keep[3]
	wst.talkLog = wk_keep[4]
	game.refresh(false)
	# 帳簿チェック：地図のボタン → 答える → 解説 → おわる
	var seen_check: Array = G.state.talksSeen.duplicate()
	if not G.state.talksSeen.has("bookCheck"):
		G.state.talksSeen.append("bookCheck")
	G.state.books.checked = 0
	G.state.books.monthly = {"turn": 5, "lines": {"soulGain": 300.0, "monsterUse": -100.0, "upkeep": -40.0}, "net": 160.0, "cash": 20.0, "parts": {"souls": 140.0, "stock": 0.0, "build": 0.0, "gold": 0.0, "subs": 0.0, "debt": 0.0, "absorb": 0.0}}
	game.refresh(false)
	check(game.check_btn.visible, "帳簿チェックのボタンが出る")
	game.check_btn.pressed.emit()
	await process_frame
	var right_mark: String = ["ア", "イ", "ウ"][game.view.quiz.right]
	find_button(game.view, right_mark).pressed.emit()
	await process_frame
	check(G.state.books.checks == 1 and find_any(game.view, "ヴェル") and find_any(game.view, "発表会まで あと") and game.view.find_children("*", "Control", true, false).any(func(n): return n.has_method("press")) and not game.check_btn.visible, "答えると解説が出て、今月ぶんは終わる")
	find_button(game.view, "帳簿をとじる").pressed.emit()
	await process_frame
	check(game.view == null, "帳簿チェックをとじる")
	# 順番（2026-12-30）：明かりの話のあと「たいまつ」を持って中を作る画面へ・練習の話のあと1問目へ・はじめての札で直し方の話
	var cave: Array = G.state.dungeons.filter(func(x): return x.opened and x.kind == "cave")
	check(cave.size() > 0, "明かりの話を確かめる洞くつがある")
	if cave.size():
		var keep_un: Dictionary = G.state.unlocks.duplicate()
		G.state.unlocks.erase("light")
		G.state.talksSeen.erase("candle")
		check(not Core.partKnown(G.state, "torch"), "説明の前は、たいまつを置けない")
		game._on_talk_closed({"id": "candle", "kind": "guide", "unlock": "light"})
		await process_frame
		check(Core.partKnown(G.state, "torch") and game.overlay != null and game.overlay.get("tool") == "torch" and not game.overlay.mend, "明かりの話のあと、たいまつを持って中を作る画面が開く")
		var led = game.overlay
		G.state.talksSeen.erase("improve")
		if G.state.introSeen:
			led.pending_issues = G.ghostIssues(G.ghostWalk(led.d(), 10, 0), led.d())
			led._trial_done()
			check((led.talk != null) == (led.issues.size() > 0), "札が立ったら、その場で直し方の話が出る（札 %d）" % led.issues.size())
			if led.talk != null:
				led._talk_done("improve")
		check(led.talk == null, "話をとじると、方眼紙にもどる")
		led.closed.emit()
		await process_frame
		G.state.unlocks = keep_un
	G.state.books.checked = 0
	G.state.talksSeen.erase("bookCheck")
	game._on_talk_closed({"id": "bookCheck", "kind": "event", "free": true})
	await process_frame
	check(game.view != null and game.view.get("quiz") != null and not int(G.state.talkLog.turn) == -1, "練習の話のあと、そのまま1問目が開く")
	game._close_view()
	G.state.talksSeen = seen_check
	G.state.books = keep_books
	for k in keep_cash:
		G.state[k] = keep_cash[k]
	game.refresh(false)

	# 最終話のあと：クリアのセーブ → タイトル → 続ける → ミルカの説明 → 同じ会社の地図（ユーザー指示 2026-12-30）
	app.show_title()
	G.chooseSlot(3, 0)
	G.state.introSeen = true
	G.firstStore()
	app.show_game()
	game = app.screen
	G.state.lord.rank = 9
	G.state.lord.power = 25000
	G.state.lord.celebrated = 8
	G.state.scenarioId = "master"
	var clear_slot: int = G.saveSlot
	var clear_stores: int = G.state.dungeons.size()
	game._on_talk_closed({"id": "rankMaou", "kind": "event", "scene": true, "rank": 9})
	await process_frame
	check(game.overlay != null and find_button(game.overlay, "セーブする") != null and find_button(game.overlay, "タイトルへ") == null and game.talk_view == null, "最終話を見おわると、クリアのセーブが出る")
	find_button(game.overlay, "セーブする").pressed.emit()
	await process_frame
	check(G.savedStatus() == "ok" and G.savedStatus(true) == "ok" and G.slotSummary(clear_slot).get("cleared", false), "クリアした会社をセーブできる（%s）" % G.savedStatus())
	check(find_button(game.overlay, "このまま続ける") != null, "そのまま続けることもできる")
	find_button(game.overlay, "タイトルへ").pressed.emit()
	await process_frame
	check(app.screen != game, "タイトルへもどる")
	app._on_slot(clear_slot)
	game = app.screen
	await process_frame
	check(game.talk_id == "afterMaou" and game.talk_view.scene, "続きを始めると、ミルカの説明から（%s）" % game.talk_id)
	game.talk_view.closed.emit()
	await process_frame
	check(game.talk_id != "afterMaou" and G.state.dungeons.size() == clear_stores and G.state.outcome == "" and not G.state.scenarioId == "master", "同じ会社の続きを遊べる")
	game.open_view("admin", "goals")
	await process_frame
	check(find_any(game.view, "魔王の会社") and find_any(game.view, "魔王になってからの 合計"), "目標の画面は、いまの数だけを見せる")
	game._close_view()
	G.deleteSlot(clear_slot)  # あとのパッドの確かめが、からの枠を使う

	# 自分で建てる流れ（1店目がないとき・2店目の前も同じ）は、新しいゲームでたしかめる
	G.giveFirstStore = false
	app.show_title()
	G.chooseSlot(2, 0)
	app.show_game()
	game = app.screen
	await close_talks(game)

	# 建てる
	game._on_guide()
	find_button(game, "場所を選ぶ").pressed.emit()
	check(G.state.build.armed and game.drawer.size.y < 150, "場所を選ぶ間は 建設の小窓が小さな帯になる（地図をかくさない）")
	await process_frame
	check(game.talk_view == null, "えらび方の会話は、2店目で出る")
	check(game.map._site_overlay_wanted() and game.map._site_texture() != null, "場所を選ぶあいだ、地図に立地の色が出る")
	var c0: Dictionary = G.state.map.cities[0]
	check(game._site_text(Vector2(c0.x, c0.y)).begins_with("× 街に近すぎ"), "街のすぐそばの札には「× 街に近すぎ」と出る")
	check(game._site_text(Vector2(c0.x, c0.y)).contains("）　冒険者："), "場所の札に、つながる街の種類と客層が出る")
	find_button(game, "建設をやめる").pressed.emit()
	check(not G.state.build.armed and game.drawer_name == "build" and find_button(game, "場所を選ぶ") != null, "建設をやめると 建設の小窓にもどる")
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

	# 建設の小窓：大きさのボタンを押すと、えらんだ大きさになる
	var keep_pp := [G.state.people[0].licenses, G.state.general]
	G.state.people[0].licenses = ["architect", "architect1"]
	G.state.general = [G.state.people[0].id]
	G.state.build.type = "dungeon"
	game._open_drawer("build")
	game.refresh(false)
	var mid := find_button(game.drawer, "中 ")
	check(mid != null and not mid.disabled, "迷宮建築士がいると「中」を選べる")
	if mid != null:
		mid.pressed.emit()
		check(int(G.state.build.size) == 2, "「中」を押すと大きさが中になる")
		var big := find_button(game.drawer, "大 ")
		big.pressed.emit()
		check(int(G.state.build.size) == 3, "「大」を押すと大きさが大になる")
	# 長い文は小窓の幅で折り返す
	for c in game.drawer.get_children():
		if c is Label and (c as Label).text.begins_with("3 地図で"):
			await process_frame
			check(c.size.x <= 388 and (c as Label).get_line_count() == 2, "長い見出しは小窓の幅で折り返す（幅%d・%d行）" % [c.size.x, (c as Label).get_line_count()])
	G.state.people[0].licenses = keep_pp[0]
	G.state.general = keep_pp[1]
	game._open_drawer("")
	game.refresh(false)

	# 仕入れ：1回押すだけで、買って店に置く。宝も入れて、そのまま公開できる
	var stock_keep := {}
	for k in ["maka", "material", "monsters", "books", "tutorial"]:
		stock_keep[k] = G.state[k].duplicate(true) if G.state[k] is Dictionary else G.state[k]
	var stock_keep_d := {"garrison": d.garrison.duplicate(), "chest": d.chest.duplicate()}
	G.state.maka = 100
	G.state.material = 100
	G.state.selected = {"type": "dungeon", "id": d.id}
	game.refresh(false)
	await process_frame
	check(game.commands.stock.visible, "下に「仕入れ」のコマンドがある")
	await check_detail_fits(game, "公開前")
	find_button(game.detail, "魔物を買って置く").pressed.emit()
	await process_frame
	var stock_v = game.view
	await process_frame
	check(stock_v.talk != null, "はじめて魔物のページを開くと、ミルカが買い方を話す")
	check(not game.guide_face.visible, "仕入れの会話の間は、左下のミルカをしまう")
	stock_v.talk.get_child(0).closed.emit()
	await process_frame
	check(stock_v.talk == null and G.state.talksSeen.has("stockMonster"), "聞きおわると、もう出ない")
	check(stock_v != null and stock_v.tab == "monster" and find_any(stock_v, "１ 魔物を選ぶ"), "詳細の「魔物を買って置く」で仕入れが開く")
	G.state.monsters[stock_v.monster] = 2
	stock_v.rebuild()
	await process_frame
	check(stock_v.mq == 5 and game.guide_face.visible and game.guide_face.position.y >= 608, "会話がおわると、左下のミルカは 帯の中に全部入る")
	find_button(stock_v, "＋5").pressed.emit()
	await process_frame
	find_button(stock_v, "＋1").pressed.emit()
	await process_frame
	check(stock_v.mq == 11, "数えらび：＋5・＋1は、いまの数に足す（%d）" % stock_v.mq)
	find_button(stock_v, "−5").pressed.emit()
	await process_frame
	find_button(stock_v, "−1").pressed.emit()
	await process_frame
	check(stock_v.mq == 5, "数えらび：−5・−1は、いまの数から引く（%d）" % stock_v.mq)
	var stock_price: int = G.monsterBuyPrice(stock_v.monster)
	var stock_kind: String = stock_v.monster
	stock_v.buy_btn.pressed.emit()
	await process_frame
	check(int(d.garrison.get(stock_kind, 0)) == 5 and int(G.state.monsters[stock_kind]) == 0 and G.state.maka == 100 - 3 * stock_price, "1回で5匹置ける（手持ち2匹を先に使い、3匹だけ買う）")
	G.state.maka = 0
	stock_v.rebuild()
	await process_frame
	check(stock_v.buy_btn.disabled and stock_v.buy_btn.text.contains("魔貨が足りません"), "お金がないと押せず、わけがボタンに出る")
	find_button(stock_v, "次：宝箱に宝を入れる").pressed.emit()
	await process_frame
	check(stock_v.tab == "chest", "「つぎ」で宝箱へ進む")
	await process_frame
	check(stock_v.talk != null, "はじめて宝箱のページを開くと、ミルカが宝の入れ方を話す")
	if stock_v.talk != null:
		stock_v.talk.get_child(0).closed.emit()
	stock_v.buy_btn.pressed.emit()
	await process_frame
	check(int(d.chest.coins) == int(Core.or0(stock_keep_d.chest.get("coins"))) + 3 and G.state.material < 100, "素材で宝を作って宝箱に入れる")
	var chest_need: Array = G.chestNeed(d)
	check(chest_need[0] > 0 and find_any(stock_v, "宝箱を開ける人") and (chest_need[1] <= 1 or chest_need[1] >= int(G.state.material / Core.chestItems[stock_v.item].cost) or find_button(stock_v, "全員分 %d個" % chest_need[1]) != null), "来月 宝箱を開ける人の数と、足りない数のボタンが出る（%s）" % [chest_need])
	var chest_keep: Dictionary = d.chest
	d.chest = Core.emptyChest()
	check(G.chestNeed(d)[0] > 0 and G.chestNeed(d)[1] == int(ceil(G.chestNeed(d)[0] / 10.0)), "宝箱がからっぽでも、要る数が分かる")
	d.chest = chest_keep
	check(find_button(stock_v, "準備ができた") != null or find_any(stock_v, "あとは："), "そろうと公開へ進める")
	check(not G.state.books.pl.get("other", 0), "仕入れても、合わない分は出ない")
	find_button(stock_v, "とじる").pressed.emit()
	await process_frame
	check(game.view == null, "仕入れをとじられる")
	for k in stock_keep:
		G.state[k] = stock_keep[k]
	d.garrison = stock_keep_d.garrison
	d.chest = stock_keep_d.chest
	G.state.selected = null
	game.refresh(false)
	await process_frame

	# 中を作る：開いたら案内は終わり。掘る・おてほん・元にもどすは建物への投資として記帳する
	check(not G.state.tutorial.rooms, "開く前は、中を作る案内がまだ")
	game.open_rooms(d)
	await process_frame
	var ed = game.overlay
	check(G.state.tutorial.rooms, "中を作る画面を開くと、案内は終わる")
	check(Core.roomStats(d).ok, "最初のダンジョンは最初から半分できている（入口・部屋・宝・巣・ボスあり）")
	var built: float = G.state.books.buildings.get(d.id, 0)
	var mat: float = G.state.material
	var maka0: float = G.state.maka
	var dig_need: int = Core.digCount(d.rooms, Core.defaultRooms()) * Core.DIG_COST
	ed._command("loop")
	var spent: float = mat - G.state.material
	check(spent >= 0, "おてほんで素材を使う")
	check(dig_need > 0 and maka0 - G.state.maka == dig_need, "おてほんは掘ったマスの数だけ魔貨を使う（%d魔貨）" % dig_need)
	check(G.state.books.buildings.get(d.id, 0) == built + spent + dig_need, "おてほんの素材と掘ったお金は建物のねうちに足す")
	check(not G.state.books.pl.get("other", 0), "合わない分（その他の損益）は出ない")
	# ドラッグで1マス掘って たいまつ…ではなく宝箱を置く（素材がいるパーツ）
	var cost: float = Core.roomParts.treasure.cost
	var cell := -1
	for i in d.rooms.size():
		if d.rooms[i] == "path":
			cell = i
			break
	built = G.state.books.buildings.get(d.id, 0)
	mat = G.state.material
	ed._pick("wind_r")
	var w0: String = ed.tool
	ed._pick(ed.tool)
	check(w0 == "wind_r" and ed.tool == "wind_d" and ed.grid.tool == "wind_d", "風の道は、もう一度押すと向きが変わる")
	ed._pick("gate_r")
	var g0: String = ed.tool
	ed._pick(ed.tool)
	check(g0 == "gate_r" and ed.tool == "gate_d" and ed.wind == "wind_d", "一方通行の扉も、もう一度押すと向きが変わる（風の道の向きは そのまま）")
	ed._pick("gate_u")
	ed._pick("treasure")
	ed._stroke_start()
	ed._paint(cell, false)
	ed._stroke_end()
	check(d.rooms[cell] == "treasure", "宝箱を置ける")
	check(G.state.books.buildings.get(d.id, 0) == built + (mat - G.state.material), "置いたパーツの素材は建物のねうちに足す（素材%s）" % cost)
	ed._undo()
	check(d.rooms[cell] == "path" and G.state.material == mat, "元にもどすと形と素材がもどる")
	# 壁を1マス掘ると1魔貨。方眼紙に「-1魔貨」が出て、元にもどすとお金ももどる。お金がないと掘れない
	var wall := -1
	for i in d.rooms.size():
		if d.rooms[i] == "" and i % Core.GRID_W > 0 and i % Core.GRID_W < 19 and i / Core.GRID_W < 19 and d.rooms[i - 1] == "path" and not d.rocks.has(i) and not d.rocks.has(float(i)):
			wall = i
			break
	var maka1: float = G.state.maka
	built = G.state.books.buildings.get(d.id, 0)
	ed._pick("path")
	ed._stroke_start()
	ed._paint(wall, false)
	ed._stroke_end()
	check(wall >= 0 and d.rooms[wall] == "path" and maka1 - G.state.maka == Core.DIG_COST, "壁を1マス掘ると%d魔貨" % Core.DIG_COST)
	check(ed.grid.pops.size() > 0 and String(ed.grid.pops[-1].text) == "-%d魔貨" % Core.DIG_COST, "方眼紙に「-%d魔貨」が出る" % Core.DIG_COST)
	check(ed.grid.fx.any(func(e): return e.cell == wall and e.kind == "dig"), "掘ったマスに、土が飛びちる")
	ed._paint(int(d.rocks[0]), false)
	check(ed.grid.fx[-1].kind == "rock" and d.rooms[int(d.rocks[0])] == "", "かたい岩に当たると、火花だけ出て掘れない")
	await create_timer(0.8).timeout
	check(ed.grid.fx.is_empty(), "掘る手ごたえは、すぐ消える")
	var money0: float = G.state.maka
	var row: Array = range(d.rooms.size()).filter(func(i): return Core.placeProblem(G.state, d.id, i, "path") == "" and d.rooms[i] == "").slice(0, 3)
	ed._stroke_start()
	for c in row:
		ed._paint(c, false)
	ed._stroke_end()
	check(ed.grid.pops.size() == 1 and ed.grid.pops[0].text == "-%d魔貨" % int(money0 - G.state.maka) and money0 - G.state.maka == 3 * Core.DIG_COST, "続けて掘ると、使ったお金がまとめて1つ出る")
	ed._undo()
	check(G.state.books.buildings.get(d.id, 0) == built + Core.DIG_COST, "掘ったお金は建物のねうちに足す")
	ed._undo()
	check(d.rooms[wall] == "" and G.state.maka == maka1, "元にもどすと掘ったお金ももどる")
	# 階をふやす：ボタンで作る → 階段を持つ → 階を切りかえて次の階を掘る
	var plain := {"size": d.size, "rooms": d.rooms.duplicate(), "rocks": d.rocks.duplicate(), "material": G.state.material, "invested": d.investedMaterials, "worth": G.state.books.buildings.get(d.id, 0)}
	check(not ed.floor_btns[0].visible, "1つの階の店には、階のボタンは出ない")
	var keep_arch := [G.state.people[0].licenses, G.state.general]
	G.state.people[0].licenses = ["architect", "architect1"]
	G.state.general = [G.state.people[0].id]
	d.size = 2
	G.state.material += 500
	ed.tab = ed.TAB_CMDS
	ed._tools()
	var more: Array = ed.left.find_children("*", "Button", true, false).filter(func(b): return b.text.begins_with("階を増やす"))
	check(more.size() == 1, "中の店には「階を増やす」ボタンが出る")
	if more.size():
		more[0].pressed.emit()
	check(Core.floorsOf(d) == 2 and ed.tool == "stairs" and ed.floor_btns[1].visible, "階を増やすと、階段を持って、階のボタンが出る")
	ed.floor_btns[1].pressed.emit()
	check(ed.grid.floor_i == 1 and ed.grid.cell_at(Vector2(1, 1)) == Core.GRID_CELLS, "次の階を見せて、そのマスを指せる")
	ed._command("below")
	ed._command("below")
	check(Core.floorsOf(d) == 4 and ed.grid.floor_i == 2 and ed.floor_btns.all(func(b): return b.visible) and Core.belowQuote(d) == null, "4つの階まで作れて、ボタンも4つ並ぶ")
	G.state.people[0].licenses = keep_arch[0]
	G.state.general = keep_arch[1]
	ed.floor_btns[3].pressed.emit()
	check(ed.grid.cell_at(Vector2(1, 1)) == Core.GRID_CELLS * 3, "4つ目の階のマスを指せる")
	ed.floor_btns[0].pressed.emit()
	d.size = plain.size; d.rooms = plain.rooms; d.rocks = plain.rocks; d.investedMaterials = plain.invested
	G.state.material = plain.material
	G.state.books.buildings[d.id] = plain.worth
	ed._pick("path")
	ed._refresh()
	G.state.maka = 0
	ed._stroke_start()
	ed._paint(wall, false)
	ed._stroke_end()
	check(d.rooms[wall] == "" and ed.hint.text.contains("魔貨"), "お金がないと掘れない（%s）" % ed.hint.text)
	G.state.maka = maka1
	check(not G.state.books.pl.get("other", 0), "掘ったあとも合わない分は出ない")
	check(G.state.books.buildings.get(d.id, 0) == built, "元にもどすと建物のねうちももどる")
	check(not G.state.books.pl.get("other", 0), "中を作っても、合わない分は出ない")
	# いちばん効く次の一手を1つ大きく出し、点数の棒は「点数のうちわけを見る」で開く
	ed._refresh()
	# 「すること」を言うのは1つだけ：ミルカが話している間は「次の一手」を出さず、ためしたあとは「次の一手」が出る
	check(ed.move_box.text.contains("ミルカ") != ed.move_box.text.contains("次の一手"), "ミルカの案内と「次の一手」は、どちらか1つだけ出る")
	var was_tried: bool = ed.tried
	ed.tried = true
	ed._refresh()
	check(ed.move_box.text.contains("次の一手") and not ed.move_box.text.contains("ミルカ"), "ためしたあとは「次の一手」が出る")
	ed.tried = was_tried
	ed._refresh()
	check(ed.page == "guess" and not ed.info.text.contains("せまい道"), "右の欄は、予想のページから")
	var tab_at: Array = ed.page_btns.values().map(func(b): return b.position)
	for p in ed.PAGES:
		if ed.page_btns[p[0]].visible:
			ed.page_btns[p[0]].pressed.emit()
			await process_frame
			await process_frame
			check(ed.page == p[0] and ed.info.text != "" and ed.page_btns.values().map(func(b): return b.position) == tab_at, "右の欄の「%s」が開き、ボタンは動かない" % p[1])
			if p[0] != "comfort":
				check(ed.info.get_content_height() <= ed.info.size.y, "「%s」は、動かさずに全部読める（%d / %d）" % [p[1], ed.info.get_content_height(), ed.info.size.y])
	ed._open_page("guess")
	# 「動かす」：宝箱を押したまま動かして、床の上で離す（もどす で元どおり）
	ed._pick("move")
	var mv_from: int = d.rooms.find("treasure")
	var mv_to: int = d.rooms.find("path")
	var mv_keep: Array = d.rooms.duplicate()
	var mv_press := func(c: int, down: bool):
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.pressed = down
		e.position = ed.grid.center(c)
		ed.grid._gui_input(e)
	mv_press.call(mv_from, true)
	check(ed.grid.carry == mv_from, "「動かす」で押すと、宝箱を持ち上げる")
	mv_press.call(mv_to, false)
	check(d.rooms[mv_to] == "treasure" and d.rooms[mv_from] == "path" and ed.grid.carry == -1, "床の上で離すと、そこへうつる")
	ed._undo()
	check(d.rooms == mv_keep, "「もどす」で、動かす前にもどる")
	mv_press.call(mv_from, true)
	mv_press.call(mv_from, false)
	mv_press.call(mv_to, true)
	mv_press.call(mv_to, false)
	check(d.rooms[mv_to] == "treasure", "押して、もう一度押しても動かせる（パッド）")
	ed._undo()
	# ワナの種類：右の欄でえらぶとワナを持ち、置くとその種類になる。置いたワナの上に置くと種類だけ かわる
	var keep_unlocks: Dictionary = G.state.unlocks.duplicate()
	var keep_general: Array = G.state.get("general", []).duplicate()
	var keep_lic: Array = G.state.people[0].get("licenses", []).duplicate()
	G.state.unlocks["tricks"] = G.state.turn
	G.state.general = [G.state.people[0].id]
	G.state.people[0].licenses = ["trapper"]
	ed._pick("trap")
	check(ed.info.text.contains("ワナの種類") and ed.info.text.contains("[url=tkind:weight]"), "中を作る画面の右の欄に、ワナの種類が出る")
	ed._issue_clicked("tkind:weight")
	check(ed.tool == "trap" and ed.trap_kind == "weight" and ed.hint.text.contains("重りの床"), "ワナの種類を選ぶと、そのワナを持つ（%s）" % ed.hint.text)
	var floor_at: int = d.rooms.find("path")
	G.state.material += 20
	ed._stroke_start()
	ed._paint(floor_at, false)
	ed._stroke_end()
	check(d.rooms[floor_at] == "trap" and Core.trapKindAt(d, floor_at) == "weight" and ed.grid.trap_kinds.get(str(floor_at)) == "weight", "置いたワナは重りの床になり、方眼紙に印が出る")
	ed._issue_clicked("tkind:double")
	ed._stroke_start()
	ed._paint(floor_at, false)
	ed._stroke_end()
	check(Core.trapKindAt(d, floor_at) == "double", "置いたワナの上に置くと、種類だけ 変わる")
	ed._undo()
	check(Core.trapKindAt(d, floor_at) == "weight", "元にもどすと、ワナの種類ももどる")
	ed._undo()
	check(d.rooms[floor_at] == "path" and d.trapKinds.is_empty(), "もう一度もどすと、ワナを置く前にもどる")
	# 帰りのワナ・伏兵の巣：しかけ・魔物の欄のボタンでえらんで置ける。体力の線は、直す前の線とくらべられる
	G.state.unlocks["monsters"] = G.state.turn
	G.state.unlocks["comfort"] = G.state.turn
	for part in ["backtrap", "ambush", "scare", "bell", "fadelight"]:
		ed._pick(part)
		check(ed.tool == part and ed.left.get_children().any(func(b): return b is Button and b.toggle_mode and b.button_pressed and b.text in [Core.roomParts[part].get("short", ""), Core.roomParts[part].name]), "%sのボタンが えらばれている" % part)
		ed._stroke_start()
		ed._paint(floor_at, false)
		ed._stroke_end()
		check(d.rooms[floor_at] == part, "%sを置ける" % part)
		if G.totalGarrison(d) > 0 and Core.roomStats(d).ok:
			check(ed.hp_line.visible and ed.hp_line.curve.avg.size() == 32 and ed.hp_line.old.has("avg") and ed.info.position.y > ed.hp_line.position.y + ed.hp_line.size.y, "体力の線が、直す前の線といっしょに出る")
	for k in 3:
		ed._undo()
	check(Core.postMonsters(d).has(floor_at), "伏兵の巣にも魔物が分かれて入る")
	ed._undo()
	ed._undo()
	check(d.rooms[floor_at] == "path", "元にもどすと床にもどる")
	# お約束のわけ：回復の泉・道しるべを はじめて自分で置いたときだけ、短い話が出る
	for w in [["spring", "whySpring"], ["sign", "whySign"]]:
		for k in 2:
			ed._pick(w[0])
			ed._stroke_start()
			ed._paint(floor_at, false)
			ed._stroke_end()
			check(d.rooms[floor_at] == w[0] and (ed.talk != null) == (k == 0), "%sを置いた%d回目：話は はじめだけ" % [w[0], k + 1])
			if ed.talk != null:
				ed.talk.get_child(0).closed.emit()
				await process_frame
			check(ed.talk == null and G.state.talksSeen.has(w[1]), "%sの話を とじられる" % w[0])
			ed._undo()
	# 直した直後の見こみ：手が止まると、直したことと 変わりそうな数が 上の札に出る。元にもどした時は出ない
	var kept_in := [d.garrison, d.chest]
	d.garrison = {"slime:lv1": 5}
	d.chest = d.chest.duplicate()
	d.chest.coins = 5
	check(Core.roomStats(d).ok, "見こみを確かめられる形になっている")
	ed._pick("bell")
	ed._stroke_start()
	ed._paint(floor_at, false)
	ed._stroke_end()
	check(ed.watch.size() > 0 and ed.watch.text == "よびがねを足した", "直すと、前の形とくらべ始める（%s）" % [ed.watch.get("text")])
	while ed.watch.size():
		ed._watch_step()
	check(ed.card_text.text.contains("よびがねを足した"), "くらべ終わると、直したことが札に出る（%s）" % ed.card_text.text)
	ed._undo()
	check(ed.watch.is_empty() and not ed.card_text.text.contains("足した"), "元にもどすと、いつもの説明にもどる")
	d.garrison = kept_in[0]
	d.chest = kept_in[1]
	# 人の流れ：分かれ道に矢印と割合が出て、道の口を指すと、だれがえらんだか分かる
	var fork_rooms: Array = d.rooms.duplicate()
	ed.forecast = {"result": {"forks": {"10-11": {"treasure": [8, 10], "fighter": [1, 4]}}}}
	ed.lens = "flow"
	ed._hover(11)
	check(ed.legend.text.contains("宝探し80%") and ed.legend.text.contains("腕だめし25%"), "分かれ道の口を指すと、好みごとの割合が出る（%s）" % ed.legend.text)
	ed._hover(12)
	check(ed.legend.text == ed.FLOW_LEGEND, "ほかの所では、いつもの説明にもどる")
	check(is_equal_approx(ed.grid.forkShare({"treasure": [8, 10], "fighter": [1, 4]}), 9.0 / 14), "矢印の割合は、みんなの合計")
	ed.lens = ""
	ed._sync_lens()
	ed._refresh()
	check(d.rooms == fork_rooms, "見ただけでは形は変わらない")
	G.state.unlocks = keep_unlocks
	G.state.general = keep_general
	G.state.people[0].licenses = keep_lic
	ed._pick("path")
	ed._refresh()
	# 図面：指したマスに置けるかどうかを、押す前に見せる。えらんだパーツの説明がカードに出る
	ed._pick("path")
	check(ed.card_text.text.contains("掘る") and ed.card_text.text.contains("魔貨"), "選んだパーツの名前と値段がカードに出る")
	var rock := int(d.rocks[0])
	var shape: Array = d.rooms.duplicate()
	ed._hover(rock)
	check(ed.grid.bad and ed.hint.text.contains("岩"), "かたい岩を指すと、置けないと分かる（%s）" % ed.hint.text)
	ed._hover(wall)
	check(not ed.grid.bad and ed.hint.text.contains("掘る"), "土を指すと、掘れると分かる（%s）" % ed.hint.text)
	ed._pick("entrance")
	ed._hover(wall)
	check(ed.grid.bad and ed.hint.text.contains("外側"), "入口は外側にしか置けないと分かる（%s）" % ed.hint.text)
	check(d.rooms == shape, "指しただけでは形は変わらない")
	ed._hover(-1)
	check(not ed.grid.bad and ed.hint.text.contains("土（掘れる）"), "方眼紙の外では、色の見方が出る")
	for id in Core.roomParts:
		if id != "path":
			check(ed.grid.tex.get("part_" + id) != null, "図面のしるしの絵がある：" + id)
	ed._pick("path")
	# パーツが全部そろっても、左の欄からはみ出さず、どのタブのボタンも押せる
	var keep_all: Dictionary = G.state.unlocks.duplicate()
	for st in Core.PART_STEPS:
		G.state.unlocks[st.id] = G.state.turn
	ed._tools()
	check(ed.tabbed, "パーツが多いと、種類のタブに分かれる")
	for name in ["置く", "魔物", "いごこち", "しかけ", "おてほん"]:
		var tab_btn := find_button(ed.left, name)
		check(tab_btn != null, "タブがある：" + name)
		if tab_btn != null:
			tab_btn.pressed.emit()
			await process_frame
			check(ed.tab == name and find_button(ed.left, "掘る") != null, "タブ「%s」が開き、「掘る」はいつもある" % name)
			for b in ed.left.get_children():
				if b is Button and (b.position.y + b.size.y > ed.left.size.y or b.position.x + b.size.x > ed.left.size.x):
					check(false, "左の欄からはみ出すボタン：" + b.text)
	ed._pick("bench")
	check(ed.tab == "いごこち" or not Core.partUnlocked(G.state, "bench"), "パーツを持つと、そのタブが開く")
	G.state.unlocks = keep_all
	ed._pick("path")
	# シミュレーション：魔物なしで、半透明の一般人の動きを見る。ボスのいない掘りかけの形でも見られる
	var full: Array = d.rooms.duplicate()
	d.rooms = d.rooms.map(func(v): return "path" if v == "boss" else v)
	ed._refresh()
	check(not Core.roomStats(d).ok and not ed.trial_btn.disabled, "掘りかけでも、シミュレーションのボタンが押せる")
	ed.trial_btn.pressed.emit()
	await process_frame
	check(ed.sim_view != null and ed.sim_view.mode == "iso", "シミュレーションは3Dで開く")
	find_button(ed.sim_view, "2Dで見る").pressed.emit()
	await process_frame
	check(ed.sim_view.mode == "flat" and find_button(ed.sim_view, "3Dで見る") != null, "2Dに切りかえられる")
	find_button(ed.sim_view, "3Dで見る").pressed.emit()
	check(ed.sim_view.mode == "iso", "3Dにもどせる")
	find_button(ed.sim_view, "とじる").pressed.emit()
	await process_frame
	check(ed.sim_view == null and ed.tried, "「とじる」で作る画面にもどる")
	d.rooms = full
	ed._refresh()
	ed.trial_btn.pressed.emit()
	await process_frame
	var tp: Dictionary = ed.sim_view.plan
	check(tp.adventurers.size() == ed.TRIAL_WALKERS and tp.monsters.is_empty() and tp.boss == null, "10人が歩き、魔物もボスも出ない")
	for id in ed.sim_view.VILLAGERS:
		check(ed.sim_view.PS.texture(id, "down", 0) != null, "村人の絵がある：" + id)
	find_button(ed.sim_view, "気づいた所を見る").pressed.emit()
	await process_frame
	check(not ed.moods.is_empty() and ed.page == "found" and ed.info.text.contains("歩いた人の気持ち"), "シミュレーションのあと、気づいた所と、歩いた人の気持ちが出る")
	check(ed.trial_btn.text == "もう一度シミュレーション" and not ed.trial_btn.disabled, "もう一度見られる")
	ed.closed.emit()
	await process_frame

	# 詳細：タブを押すと中身が変わり、描き直してもタブはそのまま
	G.state.selected = {"type": "dungeon", "id": d.id}
	game.refresh(false)
	await process_frame
	find_button(game.detail, "守り").pressed.emit()
	game.refresh()
	await process_frame
	check(game.detail_tab == "guard" and find_button(game.detail, "早めに逃げる") != null, "詳細を描き直しても、選んだタブのまま")
	game._set_detail_tab("main")
	check(game.guide_text.get_parent().get_children().filter(func(n): return n is Label).all(func(l): return l.get_theme_color("font_shadow_color").a == 0.0), "明るい紙の上の「次にやること」に、黒い影がつかない（二重に見えない）")
	# 見出しの「名前を変える」：書いて「決める」で変わる。空のままでは変わらない。「やめる」で元のまま
	var name0: String = d.name
	find_button(game.detail, "名前を変える").pressed.emit()
	var edits: Array = game.detail.get_children().filter(func(n): return n is LineEdit)
	check(edits.size() == 1 and edits[0].text == name0, "「名前を変える」を押すと、見出しで名前を書ける")
	edits[0].text = "はじまりの洞くつ"
	find_button(game.detail, "決める").pressed.emit()
	await process_frame
	check(d.name == "はじまりの洞くつ" and find_any(game.detail, "はじまりの洞くつ") and find_button(game.detail, "名前を変える") != null, "「決める」でダンジョンの名前が変わる")
	find_button(game.detail, "名前を変える").pressed.emit()
	edits = game.detail.get_children().filter(func(n): return n is LineEdit)
	edits[0].text = "  "
	find_button(game.detail, "決める").pressed.emit()
	await process_frame
	check(d.name == "はじまりの洞くつ" and find_button(game.detail, "やめる") != null, "空の名前には変わらず、書く所が出たまま")
	find_button(game.detail, "やめる").pressed.emit()
	await process_frame
	check(d.name == "はじまりの洞くつ" and find_button(game.detail, "名前を変える") != null, "「やめる」で元の名前のまま")
	G.renameDungeon(d, name0)
	game.refresh(false)
	# なぜこうなった？：結果とわけが出て、「場所を見る」で そのマスへ行ける
	var last0: Dictionary = d.last
	var walk0 = d.lastWalk
	var hot: int = Core.roomsOf(d).find("boss")
	d.last = last0.duplicate(true)
	d.last.merge({"visitors": 18, "souls": 9, "escaped": 9, "satisfied": 2, "pinch": 3, "stressed": 2, "bored": 2, "profit": -12, "margin": 0, "satisfaction": 23, "vita": 9, "vitaHurt": 5, "vitaKill": 4, "revenue": 2, "drops": 12, "cost": 28, "upkeep": 6, "monsterCost": 16, "treasureCost": 6, "monsterLoss": 6, "quickLeft": 0, "avgLevel": 3, "reason": "満足度23"}, true)
	d.lastWalk = [{"outcome": "defeated", "steps": [[hot, "fall:boss", 0, 10]]}]
	var cards: Array = G.resultWhy(d)
	check(cards.size() == G.WHY_MAX and cards[0].result == "もうけ -12" and cards[0].why.contains("9人も倒れて、口コミが下がる") and cards[0].cell == hot, "赤字のわけは、まず置き方（倒しすぎと、その場所）（%s）" % [cards[0]])
	check(not cards.any(func(c): return c.result.begins_with("満足度")), "赤字の月は、同じ「倒しすぎ」を満足度でくり返さない（%s）" % [cards])
	game._set_detail_tab("last")
	check(find_text(game.detail, "なぜこうなった？") and find_text(game.detail, "9人も倒れて"), "「先月」に、結果とわけが出る")
	find_button(game.detail, "くわしい数字").pressed.emit()
	check(find_text(game.detail, "ヴィータのねうち") and find_button(game.detail, "わけを見る") != null, "「くわしい数字」で お金の計算に切り変わる")
	find_button(game.detail, "わけを見る").pressed.emit()
	find_button(game.detail, "ここを直す").pressed.emit()
	await process_frame
	check(game.overlay != null and game.overlay.grid.focus == hot and game.overlay.hint.text.contains("9人も倒れて"), "「ここを直す」で、中を作る画面のそのマスへ行く")
	game.overlay.closed.emit()
	await process_frame
	d.last = {"visitors": 0, "reason": "魔物がいないので、お休み"}
	var closed_card: Dictionary = G.resultWhy(d)[0]
	check(closed_card.result == "冒険者 0人" and closed_card.fix != "", "お客が0人の月も、わけと次の一手が出る（%s）" % [closed_card])
	await _second_store_guide(game)
	await _slack_screen(game)
	await _cause_screens(game, d)
	var picked = G.state.selected
	game._why_go(d, {"go": "rooms", "cell": 5, "cells": [5, 9], "part": null, "result": "ヴィータ +14", "why": "帰りのワナを2つ足した", "fix": ""})
	await process_frame
	check(game.overlay.grid.focus == 5 and game.overlay.grid.marks == [5, 9], "「場所を見る」で、効いた直しのマスを全部 囲む")
	game.overlay.closed.emit()
	await process_frame
	game._why_go(d, {"go": "research", "cell": -1})
	await process_frame
	check(game.drawer != null and game.drawer_name == "research", "「直しに行く」で、研究が開く")
	game._open_drawer("")
	G.state.selected = picked
	game.refresh(false)
	d.last = last0
	d.lastWalk = walk0
	game._set_detail_tab("main")

	# 魔導掲示板：会話 sns を見たらコマンドが出て、押すと小窓が開く
	game.commands.sns.visible = false
	check(not G.snsReady(), "会話の前は 魔導掲示板は見られない")
	G.state.talksSeen.append("sns")
	game.refresh(false)
	check(game.commands.sns.visible, "会話のあと「魔導掲示板」のコマンドが出る")
	game.commands.sns.pressed.emit()
	await process_frame
	check(game.modal_key == "sns" and find_button(game.modal, "とじる") != null, "「魔導掲示板」を押すと小窓が開く")
	# お忍びで街へ：押すとお金がへり、今月はもう行けない（ボタンが「今月は街へ行った」になる）
	var sneak_b := find_button(game.modal, "お忍びで街へ")
	check(sneak_b != null, "魔導掲示板に「お忍びで街へ」がある")
	if sneak_b != null:
		G.state.maka = maxf(G.state.maka, 50)
		var maka_before: float = G.state.maka
		sneak_b.pressed.emit()
		await process_frame
		check(G.state.incognitoMonth == G.state.turn and G.state.maka == maka_before - Core.INCOGNITO.cost, "お忍びで街へ行くと、変装のお金が減る")
		var went_b := find_button(game.modal, "今月は街へ行った")
		check(went_b != null and went_b.disabled, "同じ月にもう一度は行けない")
		check(G.snsReport().any(func(l): return l.begins_with("お忍びで聞いた話")), "ミルカの報告に、お忍びで聞いた話が出る")
	find_button(game.modal, "とじる").pressed.emit()
	await process_frame
	check(game.modal_key == "" and not game.sns_open, "とじると小窓が消える")

	# できごと：選択肢を押しても月は進まない。小窓がとじ、もう一度「１か月進める」で進む
	G.state.selected = null
	var guard := 0
	while G.pendingStoryEvent() == null and guard < 12 and not Core.truthy(G.state.outcome):
		guard += 1
		run_month(game)
		if G.state.settlement != null:
			G.finishSettlement()
		game.refresh(false)
		await close_talks(game)
	if G.pendingStoryEvent() != null:
		var turn: int = G.state.turn
		run_month(game)
		check(G.state.get("eventOpen", false) and G.state.turn == turn, "できごとのある月は、先に小窓が出る")
		var close_b := find_button(game.modal, "とじる")
		check(close_b != null, "できごとの小窓は とじられる")
		check(close_b.get_parent().size.y < 400, "できごとは、中身に合った大きさの紙で出る")
		if close_b != null:
			close_b.pressed.emit()
			check(not G.state.get("eventOpen", false) and G.pendingStoryEvent() != null and G.state.turn == turn, "とじても できごとは残り、月は進まない")
			run_month(game)
		var ev: Dictionary = G.pendingStoryEvent()
		var choice := find_button(game.modal, ev.choices[1])
		check(choice != null, "選択肢のボタンがある")
		if choice != null:
			choice.pressed.emit()
			if G.pendingStoryEvent() != null:
				find_button(game.modal, ev.choices[0]).pressed.emit()
			check(G.pendingStoryEvent() == null and not G.state.get("eventOpen", false), "選ぶと できごとが終わり、小窓がとじる")
			check(G.state.turn == turn and G.state.settlement == null, "選んでも月は進まない")
			run_month(game)
			check(G.state.turn == turn + 1 or G.state.settlement != null, "もう一度「１か月進める」で月が進む")
	else:
		check(false, "できごとが出る月まで進められなかった")

	# 建設の場所えらびの途中で月を進めても、小窓は残らない
	if G.state.settlement == null and not Core.truthy(G.state.outcome):
		G.state.build.merge({"type": "dungeon", "kind": "cave", "size": 1, "armed": true, "relocateId": null}, true)
		game._open_drawer("build")
		check(game.drawer != null, "場所えらびの帯が出ている")
		run_month(game)
		check(game.drawer == null and not G.state.build.armed, "月を進めると、建設の帯は かたづく")
	# 月の結果：まず 現金・もうけ・ヴィータ の3つ。くわしい内訳は「くわしい内訳を見る」で開く
	if G.state.settlement == null and not Core.truthy(G.state.outcome):
		run_month(game)
	if G.state.settlement != null:
		G.state.marketOpen = false
		G.state.reportOpen = true
		game.report_detail = false
		game.refresh(false)
		await process_frame
		check(not find_any(game, "黒字です。") and not find_any(game, "支払いの準備OK"), "月の結果で、カードと同じことを くり返さない")
		check(game.modal.get_child(0).get_theme_stylebox("panel") is Ledger, "月の結果は、帳簿の紙の見た目")
		var rows: Control = game.modal.find_children("*", "Control", true, false).filter(func(n): return n is ReportBoard)[0]
		check(rows.tiles.map(func(t): return t.title) == ["ヴィータ", "口コミ", "現金"], "月の結果は、ヴィータ・口コミ・現金を先に出す")
		var money_ok: bool = is_equal_approx(ReportBoard.total(rows.incomes) - ReportBoard.total(rows.costs), rows.profit) and rows.incomes.all(func(p): return p[1] >= -0.01) and rows.costs.all(func(p): return p[1] >= -0.01)
		check(money_ok, "入ったお金 − 使ったお金 ＝ もうけ（%s %s %s）" % [rows.incomes, rows.costs, rows.profit])
		rows.skip()
		check(rows.stamp == null or rows.stamp.visible, "数え終わったら、黒字・赤字のはんこが押される")
		check(not find_any(game, "会社全体の魔貨の増減"), "くわしい内訳は、初めはとじている")
		var db := find_button(game, "くわしい内訳を見る")
		check(db != null, "「くわしい内訳を見る」がある")
		if db != null:
			db.pressed.emit()
			await process_frame
			check(find_any(game, "会社全体の魔貨の増減"), "押すと、お金の出入りのくわしい内訳が出る")
		game.report_detail = false
		game.refresh(false)
		await process_frame
		var fin := find_button(game.modal, "月末を終える")
		check(fin != null and not game.modal_scroll.is_ancestor_of(fin), "「月末を終える」は、スクロールしなくても見える所にある")
		check(find_any(game.modal, G.state.monthReport[0].name) and not find_any(game.modal, "人事："), "店ごとの 結果と わけが出る（決まり文句は出さない）")
	# 廃墟えらび：候補の廃墟だけが光り、建物の絵を指せば えらべる
	var keep_build: Dictionary = G.state.build.duplicate(true)
	G.state.build.merge({"type": "dungeon", "kind": "ruin", "size": 1, "armed": true, "relocateId": null}, true)
	var spots: Array = game.map._ruin_sites()
	check(game.map.ruin_picking() and spots.size() > 0 and spots.all(func(q): return G.ruinNear(q.pos) != null and G.inOpenLand(q.pos)), "廃墟えらびでは、使っていない廃墟だけが光る（%dか所）" % spots.size())
	check(spots.all(func(q): return game.map.ruin_at(Vector2(q.pos.x, q.pos.y)).id == q.ruin.id and game.map.ruin_at(Vector2(q.pos.x, q.pos.y - 40.0)).id == q.ruin.id), "廃墟の足もとでも 建物の絵でも、その廃墟をえらべる")
	check(game._site_text(Vector2(-5000, -5000)) == "光っている廃墟を 選びましょう", "廃墟でない所を指すと、光る廃墟をえらぶように言う")
	G.state.build = keep_build
	check(not game.map.ruin_picking(), "えらび終わると、光らない")
	# 街：風景の絵・紹介2行・数は3つだけ。どの種類の街にも紹介がある
	check(G.CITY_KINDS.keys().all(func(k): return G.CITY_KINDS[k].about.size() > 0 and G.CITY_KINDS[k].about.all(func(x): return x.count("\n") == 1) and game.CITY_ART.has(k) and ResourceLoader.exists("res://art/bg_%s.png" % G.CITY_KINDS[k].art)), "どの種類の街にも、絵と2行の紹介がある")
	var keep_city = G.state.selected
	var city0: Dictionary = G.state.map.cities[0]
	G.state.selected = {"type": "city", "id": city0.id}
	game.refresh(false)
	await process_frame
	check(find_any(game.detail, G.cityAbout(city0).split("\n")[0]) and find_any(game.detail, "来る冒険者") and not find_any(game.detail, "人口圧"), "街を押すと、紹介と 来る冒険者が出る")
	check(game.detail.find_children("*", "TextureRect", true, false).any(func(n): return n.texture != null and n.size.x > 400), "街の風景の絵が出る")
	G.state.selected = keep_city
	game.refresh(false)
	# 知名度の呼び名
	check(Core.fameName({"awareness": 0}) == "ほぼ無名" and Core.fameName({"awareness": 45}) == "町のうわさ" and Core.fameName({"awareness": 100}) == "だれもが知る", "知名度には、段ごとの呼び名がある")
	# 店の詳細が開いているあいだの案内は、詳細のボタンをかくさない
	var tv = load("res://scripts/ui/talk_view.gd").new()
	tv.scene = false
	tv.state = G.state
	tv.lines = [{"who": "secretary", "face": "normal", "text": "てすと"}]
	game.add_child(tv)
	check(tv._text.font_size == 22 and tv._box.get_global_rect().end.y <= 720 and tv._box.get_global_rect().position.x >= 0, "地図の下の会話は、大きな字で、画面におさまる")
	check([tv._close, tv._back, tv._next].all(func(b): return b.position.x >= 36 and b.position.x + b.size.x <= tv._box.size.x - 36 and b.position.y + b.size.y <= tv._box.size.y - 24 and b.position.y >= tv._text.position.y + tv._text.size.y), "会話のボタンは、文や すみの飾りに重ならない（%s）" % [[tv._box.size, tv._text.get_rect(), tv._close.get_rect(), tv._back.get_rect(), tv._next.get_rect()]])
	tv.set_aside(true)
	var glyph_at: Array = tv._text._chars.map(func(c): return c.pos)
	tv._text._layout()
	check(glyph_at == tv._text._chars.map(func(c): return c.pos), "会話の枠を寄せると、字の間隔も新しい大きさに合う")
	var free_right: float = 1262.0 - game.DETAIL_W - 36.0
	check(tv._box.get_global_rect().end.x <= free_right and tv._bust.get_global_rect().end.x <= free_right, "案内の枠と人物が、店の詳細に重ならない")
	# 地の文（話す人がいない行）でも、終わりまで描ける（写真も人物も残らず、枠の位置も合う）
	tv.lines = [{"who": "nokojii", "face": "normal", "text": "てすと"}, {"who": "", "text": "てすと"}]
	tv._show()
	var had_photo: bool = tv._photo.visible
	tv.index = 1
	tv._show()
	check(had_photo and not tv._photo.visible and tv._bust_art.texture == null, "地の文では、前に話した人の写真が残らない")
	tv.free()
	# 長い画面：棒は出さず、ドラッグで動く。下に続きがあるときだけ「つづき」が出る
	# 資格のページ：2つの組と、どの資格の札も開ける
	var seen_lic: Array = G.state.talksSeen.duplicate()
	G.state.talksSeen.append("tricks")
	game.open_view("admin", "licenses")
	for g in game.view.LICENSE_GROUPS:
		var gb: Button = find_button(game.view, g[1])
		check(gb != null, "資格の組「%s」のボタンがある" % g[1])
		gb.pressed.emit()
		await process_frame
		for id in Core.LICENSE_IDS.filter(func(i): return game.view.license_group(i) == g[0]):
			game.view.license_id = id
			game.view.rebuild()
			await process_frame
			check(find_any(game.view, Core.LICENSES[id].hint) and game.view.license_id == id, "資格「%s」の札が開く" % Core.LICENSES[id].name)
	# 探索のページ：行き先と人をえらんで、出かける
	G.state.talksSeen.append("explore")
	var keep_trip := {"people": G.state.people.duplicate(), "maka": G.state.maka, "general": G.state.general, "log": G.state.log.duplicate(), "selected": G.state.selected, "books": G.state.books.duplicate(true), "settlement": G.state.settlement, "outcome": G.state.outcome}
	G.state.settlement = null  # 月末の精算をまっているあいだは出かけられない
	G.state.outcome = null
	var hiker := Core.makePerson(G.state, {"name": "たび", "race": "ゴブリン", "likes": "boss"})
	G.state.people.append(hiker)
	G.state.maka = 500
	game.open_view("admin", "trip")
	await process_frame
	check(find_button(game.view, "探索に出す").disabled, "人を選ぶまで、探索には出せない")
	for place in Core.TRIP_IDS:
		find_button(game.view, Core.TRIP_PLACES[place].name).pressed.emit()
		await process_frame
		check(game.view.trip_place == place, "行き先「%s」を選べる" % Core.TRIP_PLACES[place].name)
	find_button(game.view, "たび").pressed.emit()
	await process_frame
	check(game.view.trip_who == [hiker.id] and find_any(game.view, "見こみ"), "行く人を選ぶと、見こみが出る")
	find_button(game.view, "探索に出す").pressed.emit()
	await process_frame
	check(G.state.trip != null and G.state.trip.place == "ruin" and find_any(game.view, "探索中"), "探索に出ると、探索中の札になる")
	G.state.trip = null
	G.state.people = keep_trip.people
	for k in ["maka", "general", "log", "selected", "books", "settlement", "outcome"]:
		G.state[k] = keep_trip[k]
	game.open_view("admin", "licenses")
	for i in 4:
		await process_frame
	var ds = game.view._scroll
	check(ds.vertical_scroll_mode == ScrollContainer.SCROLL_MODE_SHOW_NEVER and ds.has_more() and ds._mark.visible, "長い画面は、棒のかわりに「続き」が出る")
	var at: Vector2 = ds.get_global_rect().position + Vector2(ds.size.x - 30, 300)
	for step in [[0, true], [-40, null], [-120, null], [-120, false]]:
		var iv: InputEventMouse
		if step[1] == null:
			iv = InputEventMouseMotion.new()
			iv.button_mask = MOUSE_BUTTON_MASK_LEFT
		else:
			var hover := InputEventMouseMotion.new()
			hover.position = at + Vector2(0, step[0])
			hover.global_position = hover.position
			root.push_input(hover, true)
			iv = InputEventMouseButton.new()
			iv.button_index = MOUSE_BUTTON_LEFT
			iv.pressed = step[1]
		iv.position = at + Vector2(0, step[0])
		iv.global_position = iv.position
		root.push_input(iv, true)
	var bar: VScrollBar = ds.get_v_scroll_bar()
	check(ds.scroll_vertical > 0 and ds.scroll_vertical == mini(120, int(bar.max_value - bar.page)), "長い画面は、ドラッグで動く（%d）" % ds.scroll_vertical)
	game._close_view()
	G.state.talksSeen = seen_lic
	# 下のメニュー：開いている画面のボタンが光り、ほかのボタンで そのままうつり、もう一度押すと地図へもどる
	var keep_settle = G.state.settlement
	G.state.settlement = null
	G.state.reportOpen = false
	game.refresh(false)
	for id in ["stock", "resources", "goals", "sns"]:
		game._on_command(id)
		await process_frame
		check(game.view_command == id and (game.view != null) != (game.modal != null), "メニューの「%s」が、1枚だけ開く" % id)
	game._on_command("sns")
	await process_frame
	check(game.view == null and game.modal == null and game.view_command == "", "同じボタンをもう一度押すと、地図へもどる")
	G.state.settlement = keep_settle
	game.refresh(false)
	# 店の役職：社員名簿で任命する
	if G.state.settlement != null:
		G.finishSettlement()
	var kshop = G.state.dungeons[0] if G.state.dungeons.size() else null
	if kshop != null:
		G.state.maka += 300
		G.state.cashOpening += 300  # 月のお金の報告が合うように
		# 募集：はじめは応募者がいない。「募集を出す」で採用費をはらい、次の月に応募者が来る
		game.open_view("admin", "people")
		await process_frame
		check(not Core.recruitOpen(G.state) and find_any(game.view, "新しいダンジョンには、ボスになる社員が") and find_any(game.view, "3人が 面接に来る"), "募集を出す前は、応募者がいない")
		check(not G.coreOp("hire", [0]).ok, "応募者がいないと採用できない")
		var maka_r: float = G.state.maka
		var fee_r := Core.recruitFee(G.state)
		find_button(game.view, "募集を出す").pressed.emit()
		await process_frame
		check(Core.recruitPending(G.state) and G.state.maka == maka_r - fee_r and find_any(game.view, "来月、3人が 面接に来ます"), "「募集を出す」を押すと、採用費をはらい、来月 応募者が来る")
		check(find_button(game.view, "来月の募集は 出しました").disabled, "同じ月に2回は募集を出せない")
		G.state.hired.posted = G.state.turn - 1  # 月が進んだことにする（応募者が来ている月）
		game.view.rebuild()
		await process_frame
		check(Core.recruitOpen(G.state) and find_any(game.view, "志望の動機・本人希望記入欄"), "次の月には、応募者が出る")
		var hired: Dictionary = {}
		for i in Core.CANDIDATE_COUNT:
			var hr: Dictionary = G.coreOp("hire", [i])
			if hr.ok:
				hired = hr.person
				break
		check(not hired.is_empty(), "店番にする社員を採用できる")
		if not hired.is_empty():
			game.open_view("admin", "list")
			await process_frame
			var av = game.view
			av.resume_id = hired.id
			av.rebuild()
			await process_frame
			find_button(av, kshop.name).pressed.emit()
			await process_frame
			check(find_button(av, "宝箱補充係") == null, "宝箱補充係は、もうない")
			find_button(av, "店番").pressed.emit()
			await process_frame
			find_button(av, "任命する").pressed.emit()
			await process_frame
			# 売店：店番に任命して、店のタブで回復薬のねだんをえらぶ
			check(kshop.clerkId == hired.id and Core.assignment(G.state, hired.id).role == "clerk", "店番に任命できる")
			var keep_sel = G.state.selected
			var keep_tab: String = game.detail_tab
			var keep_floor: int = kshop.rooms.find("path")
			kshop.rooms[keep_floor] = "stall"
			G.state.selected = {"type": "dungeon", "id": kshop.id}
			game.detail_tab = "shop"
			game.refresh(false)
			await process_frame
			check(find_text(game.detail, "売店の回復薬") and find_text(game.detail, hired.name), "店のタブに、売店と店番が出る")
			var rip := find_button(game.detail, "ボッタクリ 6魔貨")
			check(rip != null, "回復薬の値段のボタンがある")
			if rip != null:
				rip.pressed.emit()
				await process_frame
			check(kshop.stallPrice == "rip" and G.validCompany(G.state), "「ボッタクリ」を押すと、値段が変わる")
			kshop.rooms[keep_floor] = "path"
			kshop.stallPrice = "normal"
			# 生還者の宿：建てて、店主を任命し、宿代をえらぶ。宿代はゴールドで入り、魔貨はふえない
			var keep_maka = G.state.maka
			var keep_opened: bool = kshop.opened
			if not G.state.talksSeen.has("inn"):
				G.state.talksSeen.append("inn")
			G.state.maka = 500
			kshop.opened = true
			check(not G.coreOp("assign", [hired.id, kshop.id, "host"]).ok, "宿がないうちは、店主を任命できない")
			game.refresh(false)
			await process_frame
			var ib := find_button(game.detail, "宿を建てる（%s魔貨）" % Core.js_str(Core.INN.cost))
			check(ib != null and not ib.disabled, "宿を建てるボタンがある")
			if ib != null:
				ib.pressed.emit()
				await process_frame
			check(kshop.inn.built and G.state.maka == 500 - Core.INN.cost, "宿を建てると、お金が減る")
			G.coreOp("assign", [hired.id, kshop.id, "host"])
			game.refresh(false)
			await process_frame
			var inn_rip := find_button(game.detail, "宿代 ボッタクリ")
			check(kshop.hostId == hired.id and inn_rip != null and find_text(game.detail, "生還者の宿"), "店主と宿代が、店のタブに出る")
			if inn_rip != null:
				inn_rip.pressed.emit()
				await process_frame
			check(kshop.inn.price == "rip" and G.validCompany(G.state), "「ボッタクリ」を押すと、宿代が変わる")
			# 温泉：総務部に温泉鑑定士がいると、宿に作れる
			var spa_text := "温泉 %s" % Core.js_str(Core.SPA.cost)
			var spa_b := find_button(game.detail, spa_text)
			check(spa_b != null and spa_b.disabled, "資格がないと、温泉のボタンは押せない")
			var keep_spa := {"licenses": G.state.people[0].licenses, "general": G.state.general}
			G.state.people[0].licenses = ["onsen"]
			G.state.general = [G.state.people[0].id]
			game.refresh(false)
			await process_frame
			spa_b = find_button(game.detail, spa_text)
			check(spa_b != null and not spa_b.disabled, "温泉鑑定士がいると、温泉のボタンを押せる")
			if spa_b != null:
				spa_b.pressed.emit()
				await process_frame
			check(kshop.inn.spa and find_button(game.detail, spa_text) == null, "押すと、宿に温泉ができる")
			G.state.people[0].licenses = ["onsen", "herbalist"]
			game.refresh(false)
			await process_frame
			var bath_b := find_button(game.detail, "薬湯 %s" % Core.js_str(Core.HERB_BATH.cost))
			check(bath_b != null and not bath_b.disabled, "魔導薬師もいると、薬湯のボタンを押せる")
			if bath_b != null:
				bath_b.pressed.emit()
				await process_frame
			check(kshop.inn.herb and find_text(game.detail, "薬湯つき"), "押すと、温泉が薬湯になる")
			G.state.people[0].licenses = keep_spa.licenses
			G.state.general = keep_spa.general
			kshop.inn = Core.emptyInn()
			kshop.hostId = null
			kshop.opened = keep_opened
			G.state.maka = keep_maka
			G.state.selected = keep_sel
			game.detail_tab = keep_tab
			G.coreOp("assign", [hired.id, kshop.id, "manager"])
			# 履歴書：採用の候補（えらんだ人）と、社員リストの各社員
			var no_photo: Array = []
			for c in Core.candidates:
				if preload("res://scripts/ui/resume.gd").photo_tex(c.race) == null:
					no_photo.append(c.race)
			check(no_photo.is_empty(), "どの種族にも履歴書の写真がある（ない：%s）" % ",".join(no_photo))
			# アイコン：表にのせた絵が全部ある。上の帯・下のボタンにアイコンが出ている
			var no_icon: Array = []
			for table in [UI.ICON_JOBS, UI.ICON_TYPES, UI.ICON_TRAPS, UI.ICON_OUTCOMES, UI.ICON_CHEST, UI.ICON_STATS, UI.ICON_DEPTS, UI.ICON_LICENSES, UI.ICON_CITIES, UI.ICON_KINDS, UI.ICON_COMMANDS, {"vita": UI.ICON_VITA}, UI.ICON_MONSTERS, UI.ICON_RESEARCH, UI.ICON_ROLES, UI.ICON_TRENDS, UI.ICON_GRADES]:
				for k in table:
					if UI.icon(table[k]) == null:
						no_icon.append(table[k])
			for nm in ["ui_month", "ui_money", "ui_gold", "ui_materials", "ui_monsters", "ui_title", "ui_goal", "ui_open_shops", "ui_profit", "ui_rival", "ui_star", "ui_star_small",
				"rank_1", "rank_2", "rank_3", "rank_4", "rank_5", "rank_6", "ui_theme", "ui_raid", "ui_copycat", "ui_subsidiary", "ui_awareness", "ui_satisfaction",
				"ui_named", "ui_agree", "score_balance", "score_boss_safe", "tool_erase", "tool_move", "view_all", "view_flow", "view_comfort", "check_ok", "check_warn", "forge_pit",
				"btn_next_month", "btn_menu", "btn_zoom_in", "btn_zoom_out", "btn_fit"] + UI.ICON_PDCA:
				if UI.icon(nm) == null:
					no_icon.append(nm)
			check(no_icon.is_empty(), "アイコンの絵が全部ある（ない：%s）" % ",".join(no_icon))
			# ボスの絵：どの種族にも、コードで描く絵かユーザーの絵がある。シーフも自分の絵
			var PSX = preload("res://scripts/pixel_sprites.gd")
			var no_boss: Array = []
			for c in Core.candidates:
				var bid: String = PSX.BOSS.get(c.race, "")
				if PSX.texture(bid, "down", 0) == null or PSX.texture(bid, "left", 0) == null:
					no_boss.append(c.race)
			check(no_boss.is_empty(), "どの種族にもボスのドット絵がある（ない：%s）" % ",".join(no_boss))
			# 動くシート：冒険者と魔物は、歩く4・攻撃2・いたい1 のコマがそれぞれちがう絵
			var flat_ids: Array = []
			for sid in PSX.ADVENTURER.values() + ["slime", "rat", "bat", "snake", "spider", "zombie", "skeleton", "ghost", "gargoyle"]:
				if not PSX.has_sheet(sid) or PSX.texture(sid, "right", 5).get_image().get_data() == PSX.texture(sid, "right", 0).get_image().get_data() or PSX.texture(sid, "right", 6).get_image().get_data() == PSX.texture(sid, "right", 5).get_image().get_data():
					flat_ids.append(sid)
			for race in Core.candidates.map(func(c): return c.race):
				var bsheet: String = PatrolViewScene.BOSS_ART.get(PatrolViewScene.RACE_KEYS.get(race, ""), "").trim_prefix("unit_")
				if not PSX.has_sheet(bsheet) or PSX.texture(bsheet, "left", 5).get_size() != Vector2(PSX.BOSS_SHEET, PSX.BOSS_SHEET) or PSX.texture(bsheet, "right", 5).get_image().get_data() == PSX.texture(bsheet, "right", 0).get_image().get_data():
					flat_ids.append(race)
			check(flat_ids.is_empty(), "ボス・冒険者と魔物に、動くシートがある（ない：%s）" % ",".join(flat_ids))
			# 地図の絵：小さく縮めてもカクカクしない読みこみになっている、町の種類ごとの絵が出る
			var rough: Array = game.map.art.keys().filter(func(n): return str(n).begins_with("map_") and not (game.map.art[n] as Texture2D).get_image().has_mipmaps())
			check(rough.is_empty(), "地図の絵が、なめらかに縮む（だめ：%s）" % ",".join(rough))
			for c in G.state.map.cities:
				var ck: String = G.cityKind(c)
				check(game.map.cityArt(c) == ("map_town_" + ck if ck in ["port", "mine", "magic", "temple"] else "map_capital" if ck == "castle" else "map_town"), "町の種類の絵が出る：" + ck)
			var no_part: Array = Core.roomParts.keys().filter(func(id): return UI.PART_ART.has(id) and UI.tex(UI.PART_ART[id]) == null)
			check(no_part.is_empty(), "置けるパーツの絵が全部ある（ない：%s）" % ",".join(no_part))
			# 道えらび：ボタンを押すと道が決まり、道具が置けるようになる
			var po2 = Core.storyPerson(G.state, "slime")
			var keep_p: Dictionary = po2.duplicate()
			po2.level = 3
			po2.path = ""
			var added: Array = ["slimeWish", "slimeWorry", "slimePath"].filter(func(id): return not G.state.talksSeen.has(id))
			G.state.talksSeen.append_array(added)
			av.resume_id = po2.id
			av.show_resume = false
			av.rebuild()
			await process_frame
			var open_b = find_button(av, "進む道を選ぶ")
			check(open_b != null, "社員名簿に「進む道を選ぶ」が出る")
			if open_b != null:
				open_b.pressed.emit()
				await process_frame
				var pc = av.get_children().filter(func(n): return n.get_script() == load("res://scripts/ui/path_choice.gd"))
				check(pc.size() == 1 and pc[0].buttons.size() == 2, "道が2つ並ぶ")
				pc[0].later.pressed.emit()
				await process_frame
				check(po2.path == "", "「あとで決める」なら、まだ決まらない")
				av._open_path("slime")
				await process_frame
				pc = av.get_children().filter(func(n): return n.get_script() == load("res://scripts/ui/path_choice.gd"))
				pc[0].buttons[1].pressed.emit()
				await process_frame
				check(po2.path == "host" and Core.partKnown(G.state, "plaza") and find_any(av, "ダンジョンの看板役"), "選んだ道が決まり、名簿に出る")
			po2.path = keep_p.path
			po2.level = keep_p.level
			po2.storyTurn = keep_p.storyTurn
			for id in added:
				G.state.talksSeen.erase(id)
			av.rebuild()
			await process_frame
			check(PSX.ADVENTURER.thief == "adv_thief" and PSX.texture("adv_thief") != null, "シーフの冒険者は自分の絵")
			check(game.commands.build.icon != null and game.commands.people.icon != null, "下のボタンにアイコンがある")
			var was_visible := {}
			for id in game.commands:
				was_visible[id] = game.commands[id].visible
				game.commands[id].visible = true
			game._layout_commands()
			var overlap := false
			var prev_end := 0.0
			for id in game.commands:
				var cb: Button = game.commands[id]
				overlap = overlap or cb.position.x < prev_end or cb.position.x + cb.size.x > 1280.0
				prev_end = cb.position.x + cb.size.x
			check(not overlap, "下のボタンが全部出ても重ならず、帯からはみ出さない")
			for id in game.commands:
				game.commands[id].visible = was_visible[id]
			game._layout_commands()
			check(game.status_box.find_children("*", "TextureRect", true, false).size() >= 5, "上の帯の箱にアイコンがある")
			check(game.status_box.get_children().all(func(c): return c.size.x == game.month_btn.size.x), "上の帯の箱は、どれも同じ幅")
			# 名簿：左に名前、右に仕事。「履歴書を見る」で、右が履歴書にかわる
			av.resume_id = null
			av.rebuild()
			await process_frame
			find_button(av, "履歴書を見る").pressed.emit()
			await process_frame
			check(find_any(av, "履　歴　書") and find_any(av, "学歴・職歴") and av.resume_id == G.state.people[0].id, "社員リストを開くと、右に最初の社員の履歴書が出る")
			check(find_button(av, "仕事を決める") != null, "履歴書から、仕事を決める画面にもどれる")
			if G.state.people.size() >= 2:
				var p2: Dictionary = G.state.people[1]
				var nb := find_button(av, "%s　Lv" % p2.name)
				check(nb != null, "社員リストの左に、2人目の名前のボタンがある")
				if nb != null:
					nb.pressed.emit()
					await process_frame
					check(av.resume_id == p2.id and find_any(av, "履　歴　書"), "名前を押すと、右の履歴書がその社員に変わる")
			av.closed.emit()
			await process_frame
			G.state.selected = {"type": "dungeon", "id": kshop.id}
			game.detail_tab = "guard"
			game.refresh(false)
			# 落とし物の扱い（売る・宝箱にもどす・街に返す）をボタンでえらぶ
			for pol in [["宝箱にもどす", "chest"], ["街に返す", "return"], ["売る", "sell"]]:
				var pb := find_button(game.detail, pol[0])
				check(pb != null, "店の詳細に落とし物の「%s」ボタンがある" % pol[0])
				if pb != null:
					pb.pressed.emit()
					await process_frame
					check(kshop.dropPolicy == pol[1], "「%s」を押すと落とし物の扱いが変わる" % pol[0])
			var pc0: int = int(kshop.chest.potion)
			var use_c := Core.useDrops({"dropPolicy": "chest", "chest": kshop.chest}, 15.0)
			check(int(kshop.chest.potion) == pc0 + 2 and use_c.goods == 15.0 and use_c.cash == 0.0, "宝箱にもどすと、落とし物15魔貨ぶんが霊薬2つ・銀貨1枚になる")
			var dr := {"dropPolicy": "return", "awareness": 10.0, "threat": 20.0}
			var use_r := Core.useDrops(dr, 20.0)
			check(use_r.cash == 0.0 and dr.awareness > 10.0 and dr.threat < 20.0, "街に返すと現金は入らず、知名度が上がり警戒が下がる")
			# 街の店：店が2つになるか13か月目から「人間の街に店を開く」が押せる
			if not G.state.talksSeen.has("merchant"):
				G.state.talksSeen.append("merchant")
			var keep_turn_shop: int = int(G.state.turn)
			G.state.turn = maxi(keep_turn_shop, 13)
			G.state.maka = maxf(G.state.maka, 100)
			game.refresh(false)
			await check_detail_fits(game, "街の店を開く前")
			game._set_detail_tab("shop")
			var ob := find_button(game.detail, "人間の街に店を開く")
			check(ob != null and find_button(game.detail, "街の店で売る") == null, "街の店を開く前は「人間の街に店を開く」だけが出る")
			if ob != null:
				ob.pressed.emit()
				await process_frame
				check(G.state.townShop.built, "「人間の街に店を開く」を押すと街の店が開く")
				await check_detail_fits(game, "街の店を開いたあと")
				game._set_detail_tab("guard")
				var sb := find_button(game.detail, "街の店で売る")
				check(sb != null, "店を開くと「街の店で売る」が選べる")
				if sb != null:
					sb.pressed.emit()
					await process_frame
					check(kshop.dropPolicy == "shop", "「街の店で売る」を押すと落とし物の扱いが変わる")
				G.state.townShop.stock = 20
				game.detail_tab = "shop"
				game.refresh(false)
				var cb := find_button(game.detail, "売れ残りをこのダンジョンの宝箱へ")
				var pot0: int = int(kshop.chest.get("potion", 0))
				check(cb != null and not cb.disabled, "棚に品物があると「売れ残りをこのダンジョンの宝箱へ」が押せる")
				if cb != null:
					cb.pressed.emit()
					await process_frame
					check(int(kshop.chest.potion) > pot0 and G.state.townShop.stock < 20, "押すと売れ残りが宝箱の霊薬になる")
				# ヴィータの両替所：10売る → 確認 → 確定で現金、10取り込む → 魔力
				# （3つのお金が開く前の形。開いたあとは「売る」の札がなく、両替の札にまとまる）
				var fx_keep := [G.state.gold, G.state.townShop.built, G.state.talksSeen.has("fx"), G.state.dungeons.map(func(x): return x.inn.built)]
				G.state.gold = 0
				G.state.townShop.built = false
				G.state.talksSeen.erase("fx")
				for x in G.state.dungeons:
					x.inn.built = false
				check(not G.fxOpen(), "3つのお金は、まだ開いていない")
				G.state.vita = 40
				G.state.marketOpen = true
				game.refresh(false)
				await process_frame
				var vs: Button = find_button(game.modal, "10売る") if game.modal != null else null
				check(vs != null and not vs.disabled, "両替所に「10売る」が出る")
				check(find_text(game.modal, "売る") and find_text(game.modal, "取り込む") and not find_text(game.modal, "あと払い"), "売る・取り込むの札が出て、ふつうの月に あと払い0は書かない")
				if vs != null:
					var cash0: float = G.state.maka + G.state.debt
					var expect_v: int = G.vitaCash(10)
					vs.pressed.emit()
					await process_frame
					check(G.state.vita == 40, "押しただけでは売らない（確認が出る）")
					var ok_b: Button = find_button(game.modal, "この内容で確定する")
					if ok_b != null:
						ok_b.pressed.emit()
						await process_frame
					check(G.state.vita == 30 and absf(G.state.maka + G.state.debt - cash0 - expect_v) < 0.001, "確定するとヴィータ10が現金%d魔貨になる" % expect_v)
				var va: Button = find_button(game.modal, "10取り込む") if game.modal != null else null
				if va != null:
					var pw0: float = G.state.lord.power
					va.pressed.emit()
					await process_frame
					var ok_a: Button = find_button(game.modal, "この内容で確定する")
					if ok_a != null:
						ok_a.pressed.emit()
						await process_frame
					check(G.state.vita == 20 and G.state.lord.power == pw0 + 10, "取り込むとヴェルの魔力が10増える")
				G.state.marketOpen = false
				G.state.vita = 0
				G.state.gold = fx_keep[0]
				G.state.townShop.built = fx_keep[1]
				if fx_keep[2]:
					G.state.talksSeen.append("fx")
				for x in G.state.dungeons.size():
					G.state.dungeons[x].inn.built = fx_keep[3][x]
				# 3つのお金の両替：向きと数をえらんで、かえる
				G.state.gold = 30
				G.state.maka = 500
				G.state.debt = 0
				G.state.marketOpen = true
				game.fx_from = "maka"
				game.fx_to = "gold"
				game.refresh(false)
				await process_frame
				check(find_button(game.modal, "10売る") == null and find_button(game.modal, "ヴィータ → 魔貨") != null, "「売る」は、両替の札にまとまる")
				check(find_text(game.modal, "お金の両替") and find_text(game.modal, "10ゴールド"), "両替所に、3つのお金とグラフが出る")
				for press in ["ゴールド → 魔貨", "100", "半分"]:
					var pb: Button = find_button(game.modal, press)
					check(pb != null, "「%s」のボタンがある" % press)
					if pb != null:
						pb.pressed.emit()
						await process_frame
				check(find_button(game.modal, "→ ヴィータ") == null and game.modal.find_children("*", "Button", true, false).all(func(n): return not n.text.ends_with("→ ヴィータ")), "ヴィータにかえるボタンはない")
				check(game.fx_from == "gold" and game.fx_to == "maka", "ゴールドを魔貨に、が選べる")
				var expect: int = G.fxQuote("gold", "maka", 15)
				var gb: Button = find_button(game.modal, "ゴールド 15 → 魔貨 %d" % expect)
				check(gb != null and not gb.disabled and expect > 0, "結果を見てから押せる")
				if gb != null:
					gb.pressed.emit()
					await process_frame
					check(G.state.gold == 15 and absf(G.state.maka - 500 - expect) < 0.001, "押すとゴールドが魔貨になる（%d魔貨）" % expect)
				check(G.exchange("maka", "gold", 100).ok and G.state.gold > 0 and G.validCompany(G.state), "魔貨でゴールドを買える")
				G.state.marketOpen = false
				G.state.gold = 0
				# 三番勝負：試験の画面で3つの勝負を見て、合格発表まで行く。応援のボタンも押す
				var taker: Dictionary = G.state.people[0]
				var keep_taker: Dictionary = taker.duplicate(true)
				var keep_seen: Array = G.state.talksSeen.duplicate()
				if not G.state.talksSeen.has("tricks"):
					G.state.talksSeen.append("tricks")
				var cheered := false
				var results := {}
				for t in 24:
					taker.merge({"licenses": [], "tries": {}, "injury": 0, "examTurn": 0}, true)
					G.state.maka = 500
					G.state.turn = keep_turn_shop + t
					game.open_view("admin", "licenses")
					await process_frame
					game.view._begin_exam(taker.id, "boki3")
					var show_: Control = game.view.exam_show
					check(show_ != null and G.state.exam != null, "試験の画面が開く") if t == 0 else null
					for i in 3:
						show_.go.pressed.emit()
						show_.skip()
						if show_.cheer.visible and not cheered:
							show_.cheer.pressed.emit()
							show_.skip()
							cheered = G.state.exam.cheer == i and not show_.cheer.visible
					show_.go.pressed.emit()
					show_.skip()
					var got: bool = show_.result.passed
					if not results.has(got):
						check(show_.board.any(func(l): return l.get_meta("mine")) == got and find_any(show_, "あった！" if got else "ない……"), "合格発表：%s" % ("自分の番号がある" if got else "自分の番号がない"))
					results[got] = true
					show_.go.pressed.emit()
					await process_frame
					check(game.view.exam_show == null and G.state.exam == null and taker.licenses.has("boki3") == got, "結果を見て、もとの画面にもどる") if results.size() == 1 else null
					game._close_view()
					if results.size() == 2 and cheered:
						break
				check(results.size() == 2 and cheered, "合格・不合格・応援の、どれも見られる")
				G.state.turn = keep_turn_shop
				taker.merge(keep_taker, true)
				taker.licenses = keep_taker.licenses
				G.state.talksSeen = keep_seen
				await process_frame
				# 社員の成長：研修は月1回。月の報告に「成長」の行が出る
				var learner: Dictionary = G.state.people[0]
				var keep_learner: Dictionary = learner.duplicate(true)
				learner.merge({"level": 1, "xp": 0, "trainTurn": 0, "gain": {"xp": 16, "up": 1, "why": "ボスを務めた"}}, true)
				G.state.maka = 500
				game.open_view("admin")
				game.view.tab = "list"
				game.view.resume_id = learner.id
				game.view.rebuild()
				await process_frame
				check(find_any(game.view, "先月の経験 +16（ボスを務めた）"), "社員名簿に、先月の経験とわけが出る")
				check(game._raise_lines(G.state).size() == 1 and game._raise_lines(G.state)[0].contains(learner.name), "月の報告に「成長」の行が出る")
				var study: Button = find_button(game.view, "研修 12魔貨")
				check(study != null and not study.disabled, "「研修」のボタンが押せる")
				if study != null:
					study.pressed.emit()
					await process_frame
					check(learner.level == 2 and G.state.maka == 488 and G.validCompany(G.state), "研修でLv1がLv2になる")
					var study2: Button = find_button(game.view, "今月は研修ずみ")
					check(study2 != null and study2.disabled, "同じ月に2回は受けられない")
				game._close_view()
				await process_frame
				learner.merge(keep_learner, true)
				# 魔物飼育場：建設の小窓でえらび、地図に建てて、育てる魔物をえらぶ
				var keep_farm := {"material": G.state.material, "general": G.state.general, "licenses": G.state.people[0].licenses, "build": G.state.build.duplicate(true), "selected": G.state.selected}
				G.state.general = []
				G.state.material = 300
				var keep_op: bool = G.state.tutorial.operated
				G.state.tutorial.operated = true
				game._open_drawer("build")
				await process_frame
				var fb: Button = find_button(game.drawer, "魔物飼育場")
				check(fb != null and not fb.disabled, "建設の小窓に「魔物飼育場」がある（%s・%s・%s）" % [fb, G.state.tutorial.operated, G.state.outcome])
				if fb != null:
					fb.pressed.emit()
					await process_frame
					game._open_drawer("build")
					await process_frame
					check(find_button(game.drawer, "場所を選ぶ").disabled and find_any(game.drawer, "魔獣飼養管理士"), "資格がないと、足りない資格が出て進めない")
					G.state.people[0].licenses = ["beastkeeper"]
					G.state.general = [G.state.people[0].id]
					game._open_drawer("build")
					await process_frame
					find_button(game.drawer, "場所を選ぶ").pressed.emit()
					await process_frame
					var others_f: Array = G.state.dungeons + G.state.mines + G.state.map.cities + G.state.copycats
					var ftown: Dictionary = G.state.map.cities[0]
					for fr in range(100, 500, 30):
						for fk in 16:
							var fp := {"x": float(roundi(ftown.x + cos(fk * TAU / 16) * fr)), "y": float(roundi(ftown.y + sin(fk * TAU / 16) * fr))}
							if G.state.farms.is_empty() and G.isLand(fp) and G.inOpenLand(fp) and others_f.all(func(q): return G.distance(q, fp) >= 60):
								game._on_build_point(Vector2(fp.x, fp.y))
					await process_frame
					check(G.state.farms.size() == 1 and find_any(game.detail, "育てる魔物"), "地図に建つと、詳細で育てる魔物を選べる")
					if G.state.farms.size():
						var slime_b: Button = null
						for q in game.detail.find_children("*", "Button", true, false):
							if q.text.begins_with("スライム"):
								slime_b = q
						check(slime_b != null, "スライムのボタンがある")
						if slime_b != null:
							slime_b.pressed.emit()
							await process_frame
							check(G.state.farms[0].breed == "slime:lv1" and find_any(game.detail, "を育てています"), "押すと、スライムを育て始める")
						find_button(game.detail, "休ませる").pressed.emit()
						await process_frame
						check(G.state.farms[0].breed == null, "「休ませる」で止まる")
				# 魔導薬局：同じように、えらんで地図に建てる
				G.state.people[0].licenses = ["herbalist"]
				G.state.general = [G.state.people[0].id]
				G.state.build.armed = false
				game._open_drawer("build")
				await process_frame
				find_button(game.drawer, "魔導薬局").pressed.emit()
				await process_frame
				game._open_drawer("build")
				await process_frame
				find_button(game.drawer, "場所を選ぶ").pressed.emit()
				await process_frame
				var others_p: Array = G.state.dungeons + G.state.mines + G.state.farms + G.state.map.cities + G.state.copycats
				var ptown: Dictionary = G.state.map.cities[0]
				for pr in range(100, 500, 30):
					for pk in 16:
						var pp := {"x": float(roundi(ptown.x + cos(pk * TAU / 16) * pr)), "y": float(roundi(ptown.y + sin(pk * TAU / 16) * pr))}
						if G.state.pharmacies.is_empty() and G.isLand(pp) and G.inOpenLand(pp) and others_p.all(func(q): return G.distance(q, pp) >= 60):
							game._on_build_point(Vector2(pp.x, pp.y))
				await process_frame
				check(G.state.pharmacies.size() == 1 and find_any(game.detail, "半分の値段"), "魔導薬局が地図に建ち、詳細にきき目が出る")
				var td: Dictionary = G.state.dungeons[0]
				var keep_t := {"opened": td.opened, "maka": G.state.maka}
				td.opened = true
				G.state.maka = 300
				G.state.people[0].licenses = ["trapper", "poisonB", "herbalist"]
				game.refresh(false)
				await process_frame
				var tb2 := find_button(game.detail, "強壮薬 %d魔貨" % Core.tonicCost(td))
				check(tb2 != null and not tb2.disabled, "薬局の詳細に、強壮薬のボタンがある")
				if tb2 != null:
					tb2.pressed.emit()
					await process_frame
				check(td.tonic == "on" and find_button(game.detail, "今月は元気") != null, "押すと、その店の魔物が強壮薬を飲む")
				td.tonic = ""
				td.opened = keep_t.opened
				G.state.maka = keep_t.maka
				G.state.pharmacies = []
				G.state.tutorial.operated = keep_op
				G.state.farms = []
				G.state.books.buildings = Dictionary(G.state.books.buildings)
				for bk in G.state.books.buildings.keys():
					if str(bk).begins_with("farm") or str(bk).begins_with("pharmacy"):
						G.state.books.buildings.erase(bk)
				G.state.material = keep_farm.material
				G.state.general = keep_farm.general
				G.state.people[0].licenses = keep_farm.licenses
				G.state.build = keep_farm.build
				G.state.selected = keep_farm.selected
				game._open_drawer("")
				game.refresh(false)
				await process_frame
				# 本社：相談の会話のあと、部署の画面から屋敷に建てかえる
				var keep_rank: int = G.state.lord.rank
				G.state.talksSeen.append("manorPlan")
				G.state.lord.rank = 3
				G.state.maka = 700
				game.open_view("depts")
				await process_frame
				game.view.sel = "castle"
				game.view.rebuild()
				await process_frame
				var hq: Button = find_button(game.view, "屋敷に建てかえる")
				check(hq != null and not hq.disabled, "「屋敷に建てかえる」のボタンが押せる")
				if hq != null:
					hq.pressed.emit()
					await process_frame
					check(G.state.castle == 1 and G.state.maka == 200 and G.validCompany(G.state), "押すと500魔貨で屋敷になる")
					check(find_any(game.view, "今：屋敷") and find_button(game.view, "建てかえる") == null, "屋敷になると、画面が変わる")
					# 城：相談の会話のあと建てて、玉座の間でヴェルをボスにする
					var keep_gold: int = G.state.gold
					var keep_boss = G.state.dungeons[0].bossId
					G.state.talksSeen.append("castlePlan")
					G.state.lord.rank = 6
					G.state.maka = 1200
					G.state.gold = 100
					game.view.rebuild()
					await process_frame
					check(find_button(game.view, "城に建てかえる").disabled, "ゴールドが足りないと、城のボタンは押せない")
					G.state.gold = 400
					game.view.rebuild()
					await process_frame
					find_button(game.view, "城に建てかえる").pressed.emit()
					await process_frame
					check(G.state.castle == 2 and G.state.maka == 200 and G.state.gold == 0 and G.validCompany(G.state), "1000魔貨と400ゴールドで城になる")
					find_button(game.view, "%s（今：" % G.state.dungeons[0].name).pressed.emit()
					await process_frame
					var yes: Button = find_button(game.view, "はい")
					if yes != null:
						yes.pressed.emit()
						await process_frame
					check(G.state.dungeons[0].bossId == Core.LORD_ID and find_button(game.view, "%s（今：ヴェル" % G.state.dungeons[0].name) != null, "玉座の間で、ヴェルを店のボスにできる")
					find_button(game.view, "休む").pressed.emit()
					await process_frame
					yes = find_button(game.view, "はい")
					if yes != null:
						yes.pressed.emit()
						await process_frame
					check(G.state.dungeons[0].bossId == null, "「休む」で、席をはなれる")
					# 魔王城：建てかえて、地図で場所をえらぶところまで
					G.state.talksSeen.append("maouPlan")
					G.state.lord.rank = 8
					G.state.maka = 2500
					G.state.gold = 1500
					game.view.rebuild()
					await process_frame
					find_button(game.view, "魔王城に建てかえる").pressed.emit()
					await process_frame
					check(G.state.castle == 3 and G.state.maka == 0 and G.state.gold == 0, "2500魔貨と1500ゴールドで魔王城になる")
					find_button(game.view, "魔王城の場所を選ぶ").pressed.emit()
					await process_frame
					check(game.view == null and G.state.build.armed and G.state.build.kind == "castle", "地図で、魔王城の場所を選べる")
					find_button(game.drawer, "建設をやめる").pressed.emit()
					await process_frame
					check(not G.state.build.armed and G.state.build.kind == "cave", "場所選びは、やめられる")
					G.state.talksSeen.erase("maouPlan")
					G.state.throne = null
					G.state.gold = keep_gold
					G.state.dungeons[0].bossId = keep_boss
					Core.derive(G.state)
					G.state.talksSeen.erase("castlePlan")
				game._close_view()
				await process_frame
				G.state.castle = 0
				G.state.talksSeen.erase("manorPlan")
				G.state.lord.rank = keep_rank
				G.state.turn = keep_turn_shop
				game.refresh(false)
				kshop.dropPolicy = "sell"
				G.state.townShop = Core.emptyTownShop()
			G.state.selected = null
			var other0: float = G.state.books.pl.get("other", 0)
			run_month(game)
			check(G.state.books.pl.get("other", 0) == other0, "社員が役につく月も、帳簿の合わない分は出ない")
			if G.state.settlement != null:
				G.finishSettlement()

	# M&A：まねっこダンジョンができると冒険者を取られ、店舗一覧で買うと子会社になる。帳簿は合う
	if G.state.settlement != null:
		G.finishSettlement()
	var mshop = G.state.dungeons[0] if G.state.dungeons.size() else null
	if mshop != null:
		mshop.opened = true
		var real_turn: int = G.state.turn
		G.state.turn = Core.COPY_FROM
		G.spawnCopycat()
		G.state.turn = real_turn
		check(G.state.copycats.size() == 1, "評判のいい店のそばに、まねっこダンジョンができる")
		if G.state.copycats.size() == 1:
			var cc: Dictionary = G.state.copycats[0]
			cc.month = real_turn
			G.state.talksSeen.append("copycat")
			check(cc.from == mshop.id and Core.copyFactor(G.state, mshop) < 1.0 and G.distance(cc, mshop) >= 55, "まねされた店は冒険者を取られる")
			check(G.validCompany(G.state), "まねっこがいても正しい状態")
			G.state.selected = {"type": "dungeon", "id": mshop.id}
			game.detail_tab = "town"
			game.refresh(false)
			check(find_text(game.detail, "まねっこ「%s」　来る人×" % cc.name), "店の詳細に、まねっこに取られていると出る")
			G.state.selected = null
			var price := Core.copyPrice(cc)
			G.state.maka += price
			G.state.cashOpening += price
			game.open_view("admin", "facilities")
			await process_frame
			check(broken_text(game.view) == "", "店舗一覧に、こわれた文がない（%s）" % broken_text(game.view).c_escape())
			check(find_button(game.view, "中（30×30）") != null, "広げると来たい人が増えることを、ボタンに出す")
			await process_frame
			var fv = game.view
			fv.place_id = cc.id
			fv.rebuild()
			await process_frame
			check(find_any(fv, "のれん") and find_any(fv, "買う値段 %d魔貨" % price), "店舗一覧に、純資産・のれん・買う値段が出る")
			var buy := find_button(fv, "子会社にする")
			check(buy != null and not buy.disabled, "「子会社にする」を押せる")
			var eq0: float = Core.bookSnap(G.state, G.price_fn()).equity
			var other_b: float = G.state.books.pl.get("other", 0)
			if buy != null:
				buy.pressed.emit()
				await process_frame
				var yes := find_button(fv, "はい")
				if yes != null:
					yes.pressed.emit()
			check(cc.owned and Core.copyFactor(G.state, mshop) == 1.0, "買うと子会社になり、冒険者を取られなくなる")
			check(absf(Core.bookSnap(G.state, G.price_fn()).equity - eq0) < 0.01 and G.state.books.pl.get("other", 0) == other_b and G.state.books.cf.get("subsidiary", 0) == -price, "買っても純資産は変わらず、投資のお金の動きに出る")
			fv.closed.emit()
			await process_frame
			cc.month = real_turn - 1  # 前の月に買ったことにして、この月末にもうけが届くかを見る
			cc.bought = real_turn - 1
			var div0: float = G.state.books.pl.get("dividend", 0)
			var gw0: float = G.state.books.pl.get("goodwill", 0)
			var oth0: float = G.state.books.pl.get("other", 0)
			run_month(game)
			check(G.state.books.pl.get("dividend", 0) > div0 and G.state.books.pl.get("goodwill", 0) < gw0, "次の月、子会社のもうけ（受取配当金）と のれん償却が帳簿に出る")
			check(G.state.books.pl.get("other", 0) == oth0, "子会社がある月も、帳簿の合わない分は出ない")
			var month_log := ""
			for line in G.state.log:
				if String(line).contains("か月目の結果"):
					month_log = line
					break
			check(month_log.contains("子会社の配当"), "月末のログの もうけに、子会社の配当とのれん償却をふくむと書く（%s）" % month_log)
			check(G.validCompany(G.state), "子会社のあとも正しい状態")
			if G.state.settlement != null:
				G.finishSettlement()
			if G.pendingStoryEvent() != null:
				G.resolveStoryEvent(0)

	# ネームド冒険者：予定の月を営業すると、結果が記録され、帳簿の「その他」は出ない
	if G.state.settlement != null:
		G.finishSettlement()
	G.state.monthEffect = null
	var shop = G.state.dungeons[0] if G.state.dungeons.size() else null
	if shop != null:
		shop.opened = true  # 写真の流れでは公開していないので、ためしのために公開する
	if shop != null and G.pendingStoryEvent() == null:
		G.state.named.plan = {"id": "pico", "dungeonId": shop.id, "month": G.state.turn}
		G.state.selected = {"type": "dungeon", "id": shop.id}
		game.refresh(false)
		var keep_rv: Array = shop.reviews.duplicate(true)
		var keep_threat = shop.threat
		shop.reviews = []
		for k in 8:
			shop.reviews.append({"month": 12, "level": 8, "stars": 1 + k % 5, "text": "宝箱の中身がよくて、魔物との戦いも どきどきした。帰り道が少し 長くてつかれたけれど、また来たい。"})
		shop.threat = 90.0
		var keep_last: Dictionary = shop.last
		shop.last = keep_last.duplicate(true)
		shop.last.merge({"visitors": 18, "souls": 9, "escaped": 9, "profit": -12, "satisfaction": 23, "vita": 9, "revenue": 2, "drops": 12, "cost": 28, "upkeep": 6, "reason": " / ".join(["満足度23", "倒しすぎて人間が警戒し、お守りでヴィータを守った（とれる量が8%減った）", "入口の近くで いきなり 襲われた1人が 逃げ出した（ヴィータはとれず、口コミが悪い。強い魔物は奥に置こう）", "倒れた2人は、仲間が連れ帰った（上乗せは とれない）", "ピンチで逃げた4人が、あわてて装備やお金を落としていった", "せまい・くらい道でストレスがたまり、とちゅうで帰る人が多かった"])}, true)
		await check_detail_fits(game, "ネームド・警戒・口コミがそろった店")
		shop.reviews = keep_rv
		shop.threat = keep_threat
		shop.last = keep_last
		game.detail_tab = "guests"
		game.refresh(false)
		check(find_text(game.detail, "宝探しのピコが来る"), "店の詳細に、今月来るネームド冒険者が出る")
		# 育つ常連：お客のタブに名前と気持ち、まとめに知らせ
		var keep_pat := [shop.patrons, shop.patronMap]
		shop.patronMap = Core.patronLook(shop.rooms)
		shop.patrons = [{"name": "ジャック", "type": "fighter", "job": "warrior", "trait": "brave", "level": 8, "visits": 6, "deep": 0, "tired": 5, "cold": 0}, {"name": "カール", "type": "explorer", "job": "mage", "trait": "usual", "level": 5, "visits": 3, "deep": 0, "tired": 3, "cold": 1}]
		game.refresh(false)
		check(find_text(game.detail, "ジャック") and find_text(game.detail, "あきてきた") and find_text(game.detail, "もう来ない") and find_text(game.detail, "あと3か所"), "お客のタブに、育つ常連の名前と気持ちが出る")
		await check_detail_fits(game, "ネームドと常連がいる店")
		game.detail_tab = "main"
		game.refresh(false)
		check(find_text(game.detail, "常連がはなれそう"), "まとめに、常連がはなれそうな知らせが出る")
		game.detail_tab = "guests"
		shop.patrons = keep_pat[0]
		shop.patronMap = keep_pat[1]
		game.refresh(false)
		G.state.selected = null
		var month: int = G.state.turn
		var other_before: float = G.state.books.pl.get("other", 0)
		run_month(game)
		check(G.state.named.last != null and G.state.named.last.id == "pico" and G.state.named.last.month == month, "ネームド冒険者の結果が記録される（%s）" % [G.state.named.last])
		check(G.state.named.plan == null or G.state.named.plan.month == G.state.turn, "予定は使い終わる")
		check(G.state.books.pl.get("other", 0) == other_before, "ネームド冒険者が来ても、帳簿の合わない分は出ない")
		check(G.validCompany(G.state), "ネームド冒険者のあとも正しい状態")
		if G.state.settlement != null:
			G.finishSettlement()
		game.refresh(false)
		# 星評価：公開した店は人気★を整数の星にし、理由つきで詳細と地図の名前に出る。公開前は星なし
		var rv: Dictionary = G.starReview(shop)
		check(rv.stars == clampi(int(G.js_round(shop.rating)), 1, 5) and rv.stars == G.starCount(shop), "絵の星は評価を整数にしたもの（%d）" % rv.stars)
		if shop.scores.is_empty():  # この流れでは店がお休みのことがある。口コミを足して見る
			Core.addReviews(shop, [5.0, 4.2, 2.6])
			rv = G.starReview(shop)
		check(shop.rating == Core.reviewAverage(shop.scores) and shop.scores.size() > 0 and shop.scores.size() <= Core.REVIEW_MAX, "評価は直近%d人の口コミの平均（★%.1f・%d人）" % [Core.REVIEW_MAX, shop.rating, shop.scores.size()])
		check(rv.good.size() <= G.STAR_REASONS_MAX and rv.bad.size() <= G.STAR_REASONS_MAX and rv.good.size() + rv.bad.size() > 0, "星評価に理由がつく（%s / %s）" % [rv.good, rv.bad])
		G.state.selected = {"type": "dungeon", "id": shop.id}
		game.detail_tab = "voice"
		game.refresh(false)
		check(find_text(game.detail, "冒険者の口コミ") and find_text(game.detail, G.starText(rv.stars)) and find_text(game.detail, "%.1f" % shop.rating) and find_text(game.detail, "直近%d人の平均" % shop.scores.size()), "店の詳細の「口コミ」に、評価（小数第1位・直近の人数）が出る")
		G.state.selected = null
		var rating0: float = shop.rating
		shop.rating = 1.0
		check(G.starCount(shop) == 1, "人気が下がると星も1つになる")
		shop.rating = 5.0
		check(G.starCount(shop) == 5, "星は5つまで")
		shop.opened = false
		check(G.starCount(shop) == 0 and G.starReview(shop).bad.has("まだ公開していない"), "公開前は星がつかない")
		shop.opened = true
		shop.rating = rating0
		game.refresh(false)
	else:
		check(false, "ネームド冒険者をためす店がなかった")

	# テスト用の操作パネル（☰メニューの「テスト用」）：雲が晴れる・雲でかくす
	if game.menu == null:
		game._toggle_menu()
	var test_btn: Button = find_button(game.menu, "テスト用")
	check(test_btn != null, "☰メニューに「テスト用」がある")
	if test_btn != null:
		test_btn.pressed.emit()
		await process_frame
		check(game.menu == null and game.test_panel != null and find_any(game.test_panel, "テスト用の操作"), "「テスト用」でテスト用の操作パネルが開く")
		var was_open: bool = Core.truthy(G.state.map.open)
		if was_open:
			find_button(game.test_panel, "雲でかくす（外の土地をとじる）").pressed.emit()
			await process_frame
		var clear_btn: Button = find_button(game.test_panel, "雲が晴れる（外の土地を開く）")
		check(G.state.map.open == false and clear_btn != null and not clear_btn.disabled and find_button(game.test_panel, "雲でかくす（外の土地をとじる）").disabled, "雲の下のときは「雲が晴れる」だけ押せる")
		var home_n: int = G.state.map.cities.size()
		clear_btn.pressed.emit()
		await process_frame
		check(G.state.map.open == true and G.state.map.cities.size() > home_n and G.state.map.outer.cities.is_empty() and G.state.talksSeen.has("frontier"), "「雲が晴れる」で外の土地が開く（街 %d → %d）" % [home_n, G.state.map.cities.size()])
		check(game.test_panel != null and find_any(game.test_panel, "開いている") and find_button(game.test_panel, "雲が晴れる（外の土地を開く）").disabled, "開いたあとはパネルの表示が変わる")
		find_button(game.test_panel, "雲でかくす（外の土地をとじる）").pressed.emit()
		await process_frame
		check(G.state.map.open == false and G.state.map.cities.size() == home_n and G.validCompany(G.state), "「雲でかくす」で外の土地が雲の下にもどる")
		var again = Story.pendingTalk(G.state)
		check(again == null or again.id != "frontier", "雲でかくしたすぐあとに、会話でまた開いてしまわない")
		find_button(game.test_panel, "とじる").pressed.emit()
		await process_frame
		check(game.test_panel == null, "「とじる」でテスト用の操作パネルがとじる")
		if was_open:
			Core.openFrontier(G.state)
		game.refresh(false)

	await works_checks(app.screen)
	await pad_checks(app)
	await pad_key_checks(app)

	if failures:
		printerr("画面の確かめ：%d件ちがいました（通った %d）" % [failures, passed])
	else:
		print("画面の確かめ：すべて通りました（%d）" % passed)
	quit(1 if failures else 0)

# 2店目の案内：社員をやとう話の前は言わない → 話のあとは、まず社員 → 手のあいた社員がいたら店
# 決算発表会：毎年ちがうことを言う。どの行も、枠におさまる
func _rating_lines(game) -> void:
	var keep: Dictionary = G.state
	G.state = keep.duplicate(true)
	var base: Dictionary = G.state.books.reports[-1]
	var seen: Array = []
	for y in range(1, 11):
		var r: Dictionary = base.duplicate(true)
		r.year = y
		G.state.books.reports.append(r)
		if G.state.books.reports.size() > 4 or y == 1:
			G.state.books.reports = G.state.books.reports.slice(-4) if y > 1 else [r]
		game.open_view("rating", G.state.books.reports.size() - 1)
		await process_frame
		var v = game.view
		seen.append(v.speech.text)
		v.skip()
		seen.append(v.speech.text)
		await process_frame
		check(v.speech.get_content_height() <= v.speech.size.y, "%d年目の発表のことばが、枠におさまる（%d）" % [y, v.speech.get_content_height()])
		game._close_view()
	for i in range(2, seen.size()):
		check(seen[i] != seen[i - 2], "発表会は、前の年と ちがうことを言う（%d）" % i)
	G.state = keep
	var worst := 0.0
	var tips: Array = ["Profit", "Work", "Cash", "Debt", "Good"]
	var rich := RichTextLabel.new()
	rich.bbcode_enabled = true
	rich.size = Vector2(626, 114)
	rich.add_theme_font_size_override("normal_font_size", 16)
	game.add_child(rich)
	const Show = preload("res://scripts/ui/rating_show.gd")
	var sh = Show.new()
	for grade in ["S", "A", "B", "C"]:
		for i in 6:
			for tip in tips:
				rich.text = sh._line("リブラ", "rating" + grade, i) + "\n" + sh._line("ミルカ", "ratingTip" + tip, i % 3)
				worst = maxf(worst, rich.get_content_height())
	check(worst <= 114, "格付けと来年のコツの、どの組み合わせも おさまる（%d）" % worst)
	sh.free()
	rich.queue_free()

# 案内（2026-12-31の直し）：お金の2つの線・弱い魔物の入れかえ・いい宝・面接と手のあいた社員。会社の写しで試して、もとにもどす
func _guide_tips(game) -> void:
	var keep: Dictionary = G.state
	var tips: Dictionary = game.guide_tips
	G.state = keep.duplicate(true)
	game.guide_tips = {}
	var s: Dictionary = G.state
	s.tutorial.operated = true
	s.tutorial.traded = true
	if not s.talksSeen.has("merchant"):
		s.talksSeen.append("merchant")
	s.vita = 50
	s.maka = G.cashNeed() * 0.8
	check(game._money_task().get("text", "").contains("3か月ぶん"), "お金の案内は、何か月ぶんの支払いかを言う")
	check(s.maka * game.CASH_FULL >= G.cashNeed() * game.CASH_LOW, "3か月ぶんを少し下回っただけでは、両替をすすめない")
	# 弱い魔物・いい宝
	var d: Dictionary = s.dungeons[0]
	s.turn = 20
	s.maka = 90000.0
	s.material = 9000.0
	s.research.monsterLevel = 3
	d.opened = true
	d.operatingMonths = 12
	d.garrison = {"slime:lv1": 10}
	for k in d.chest.keys():
		d.chest[k] = 0
	d.chest.coins = 5
	d.last = {"visitors": 40, "profit": 50, "avgLevel": 3, "bossDown": 0, "satisfied": 15, "pinch": 1, "stressed": 1, "bored": 1, "escaped": 18, "souls": 2, "used_coins": 3, "lost_slime:lv1": 2, "reason": "満足度80"}
	var up := G.upgradePlan(d)
	check(up.ok and up.item != "" and up.swap.n == 12, "もうかっているダンジョンに、守れる いい宝をすすめる（%s）" % [up])
	var t: Dictionary = game._better_task(d)
	check(t.get("action") == "swap" and t.has("level"), "いい宝の前に、先に魔物の入れかえをすすめる")
	check(G.swapWeak(d, t.level) and G.totalGarrison(d) == 12 and int(d.garrison["slime:lv1"]) == 0 and int(d.last["lost_slime:lv1"]) == 0, "入れかえると、同じ数の強い魔物になり、弱い魔物は もう入れ直さない")
	t = game._better_task(d)
	check(t.get("page") == "chest" and t.item == up.item, "魔物がそろったら、宝をすすめる")
	G.placeTreasure(d, t.item, t.n)
	check(int(d.last.used_coins) == 0, "いい宝に替えたら、もとの宝は もう入れ直さない")
	game.guide_tips["chest" + str(d.id)] = 20
	check(game._better_task(d).get("page", "") != "chest", "1度すすめた宝の話は、しばらくしない")
	d.last.profit = 5
	check(not G.upgradePlan(d).ok, "もうけが少ないダンジョンには、いい宝をすすめない")
	# 守りが足りているのに ボスが負けた月：「守りが足りない」と言わない
	d.last.merge({"bossDown": 1, "avgLevel": 3}, true)
	d.garrison = {"slime:lv3": 30}
	check(G.defenceOutlook(d).ok, "守りは足りている")
	var c: Dictionary = G.resultWhy(d)[0]
	check(c.result == "ボスが負けた" and not c.why.contains("足りない") and c.go == "rooms", "守りが足りていれば、「守りが足りない」と言わない（%s）" % [c])
	# 強い冒険者が来るのを待つ月：宝を下げさせない
	for k in d.chest.keys():
		d.chest[k] = 0
	d.chest.relic = 5
	d.last = {"visitors": 20, "profit": -30, "avgLevel": 2, "treasureCost": 40, "monsterCost": 3, "upkeep": 9, "satisfaction": 80, "satisfied": 15, "pinch": 1, "stressed": 1, "bored": 1, "escaped": 18, "souls": 2, "reason": "満足度80"}
	d.awareness = 80
	var wait: Array = G.resultWhy(d).filter(func(x): return x.result.begins_with("もうけ"))
	check(wait.size() == 1 and wait[0].fix.contains("待つ") and wait[0].go == "", "強い冒険者が まだ来ていない月は、「待つ」と言う（%s）" % [wait])
	# 毎月の補充：7か月目から、ひとりでに。「自分で」にすると しない
	d.garrison = {"slime:lv3": 5}
	d.last["lost_slime:lv3"] = 2
	s.turn = game.AUTO_FROM - 1
	game._auto_restock(true)
	check(int(d.garrison["slime:lv3"]) == 5, "6か月目までは、自分で入れ直す")
	s.turn = 20
	game.auto_restock = false
	game._auto_restock(true)
	check(int(d.garrison["slime:lv3"]) == 5, "「自分で」のときは、ミルカは入れ直さない")
	game.auto_restock = true
	game._auto_restock(true)
	check(int(d.garrison["slime:lv3"]) == 7 and String(s.log[0]).contains("入れ直しました"), "7か月目からは、へった分を ミルカが入れ直して、知らせる")
	var paid: float = s.maka
	game._auto_restock(true)
	check(s.maka == paid, "同じ月に、2回は入れ直さない")
	# することがない月の話：1か月に1つだけ
	game.guide_tips = {}
	var idea: Dictionary = game._idea_task(false)
	check(idea.has("idea") and idea.has("tip"), "することがない月は、会社をよくする話を1つする（%s）" % [idea.get("text", "")])
	game.guide_tips["idea"] = 20
	check(game._idea_task(false).is_empty(), "会社をよくする話は、1か月に1つまで")
	# 両替は、足りない分に とどく数を えらんでおく
	s.gold = 0
	s.vita = 5000
	s.maka = 0
	game._fx_preset()
	var n: int = {"10": 10, "100": 100, "half": 2500, "all": 5000}[game.fx_amount]
	check(game.fx_from == "vita" and G.fxQuote("vita", "maka", n) >= mini(G.cashNeed(), G.fxQuote("vita", "maka", 5000)), "両替は、支払い3か月ぶんに とどく数を えらんでおく")
	# 面接・手のあいた社員は、1度押したら くり返さない
	s.hired.posted = int(s.turn) - 1
	t = game._tip_task(false)
	check(t.get("tip") == "visit", "面接の人たちが来た月は、知らせる")
	game.guide_tips.visit = int(s.turn)
	check(game._tip_task(false).get("tip") != "visit", "1度見たら、同じ月に くり返さない")
	G.state = keep
	game.guide_tips = tips

# 帳簿の「気になる行」：ひとりでに開き、ちがう行 → 気になる行 → 3つのえらび方 → 答え合わせ
func _slack_screen(game) -> void:
	var keep: Dictionary = G.state
	game._close_view()
	for how in ["fix", "leave", "keep"]:
		var s: Dictionary = keep.duplicate(true)
		G.state = s
		var d: Dictionary = s.dungeons[0]
		s.maka = 5000
		s.settlement = null
		var who: String = s.people.filter(func(p): return p.id == d.bossId)[0].who
		var id: String = Slack.HABITS[who][0]
		var row: int = Slack.KINDS[id].row
		var was := [60.0, 3.0, 180.0, 20.0, 14.0, 12.0, 9.0]
		var now := was.duplicate()
		now[row] = 40.0
		d.slack.merge({"who": who, "id": id, "from": s.turn, "due": int(s.turn) + 5}, true)
		Slack.note(s, d, "find", "", who, id, was, now, 96, [0, 0])
		game.open_view("slack")
		await process_frame
		var v = game.view
		check(v != null and v.step == "talk", "気になる行の画面が開く")
		for k in 5:
			if v.step == "talk":
				find_button(v, "つぎへ").pressed.emit()
				await process_frame
		check(v.step == "find", "話のあと、行をさがす")
		for i in 8:
			if i != row:
				var b: Array = v.find_children("*", "Button", true, false).filter(func(x): return x.has_meta("row") and x.get_meta("row") == i and not x.is_queued_for_deletion())
				b[0].pressed.emit()
				await process_frame
				check(v.step == "find" and s.maka == 5000, "ちがう行は、わけを聞いて またさがす")
		v.find_children("*", "Button", true, false).filter(func(x): return x.has_meta("row") and x.get_meta("row") == row and not x.is_queued_for_deletion())[0].pressed.emit()
		await process_frame
		for k in 6:
			if v.step == "talk":
				find_button(v, "つぎへ").pressed.emit()
				await process_frame
		check(v.step == "choose", "見つけると、3つから えらぶ")
		v.find_children("*", "Button", true, false).filter(func(x): return x.has_meta("how") and x.get_meta("how") == how and not x.is_queued_for_deletion())[0].pressed.emit()
		await process_frame
		check((s.maka < 5000) == (how == "fix") and s.slack.case.how == how, "%s を えらべる" % how)
		for k in 4:
			if game.view != null:
				find_button(v, "つぎへ").pressed.emit()
				await process_frame
		check(game.view == null, "話しおわると、とじる")
		Slack.note(s, d, "result", how, who, id, now, was, 96, [0, 0])
		game.open_view("slack")
		await process_frame
		for k in 5:
			if game.view != null:
				find_button(game.view, "つぎへ").pressed.emit()
				await process_frame
		check(game.view == null and s.slack.case == null, "答え合わせを見て、おわる")
	G.state = keep
	await process_frame

# 早見表「しくみ」・見出しがふえる月・月の結果の「ここを直す」（B・C改善指示書 2027-01-01）
func _cause_screens(game, d: Dictionary) -> void:
	var s: Dictionary = G.state
	var keep := {"turn": s.turn, "last": d.last, "report": s.monthReport, "settlement": s.settlement, "debt": s.debt, "open": s.get("reportOpen", false)}
	for x in [[1, ["guess", "shape"], ["comfort", "chain", "danger"]], [2, ["comfort"], ["chain", "danger"]], [4, ["comfort", "chain", "danger"], []]]:
		s.turn = x[0]
		game.open_rooms(d)
		await process_frame
		var ed = game.overlay
		check(x[1].all(func(k): return ed.page_btns[k].visible) and not x[2].any(func(k): return ed.page_btns[k].visible), "%dか月目の見出し（%s）" % [x[0], ed.page_btns.keys().filter(func(k): return ed.page_btns[k].visible)])
		if x[0] > 1:
			check(ed.hint.text.contains("増えた"), "見出しが増えた月は、何ができるかを言う（%s）" % ed.hint.text)
			ed._page_news()
			ed.hint.text = ""
			ed._page_news()
			check(ed.hint.text == "", "言うのは1回だけ")
		ed.closed.emit()
		await process_frame
	s.turn = maxi(6, keep.turn)
	game.open_rooms(d)
	await process_frame
	var lit_was = s.unlocks.get("light")
	s.unlocks.light = 1
	find_button(game.overlay, "しくみを見る").pressed.emit()
	await process_frame
	var tv = game.overlay.sim_view
	check(tv != null and find_text(tv, "通路を2マス幅にする"), "「しくみを見る」で早見表が開く")
	find_button(tv, "明るさ").pressed.emit()
	await process_frame
	check(find_text(tv, "明るくする"), "早見表のページをめくれる")
	if lit_was == null:
		s.unlocks.erase("light")
	else:
		s.unlocks.light = lit_was
	find_button(tv, "とじる").pressed.emit()
	await process_frame
	check(game.overlay.sim_view == null and game.overlay.is_in_group("pad_own_keys"), "早見表をとじると、方眼紙にもどる")
	game.overlay.closed.emit()
	await process_frame
	# 月の結果から：月末を終えて、そのマスへ
	d.last = {"visitors": 18, "souls": 9, "escaped": 9, "satisfied": 2, "pinch": 3, "stressed": 2, "bored": 2, "profit": -12, "margin": 0, "satisfaction": 23, "vita": 9, "vitaHurt": 5, "vitaKill": 4, "revenue": 2, "drops": 12, "cost": 28, "upkeep": 6, "monsterCost": 16, "treasureCost": 6, "monsterLoss": 6, "treasureLoss": 0, "quickLeft": 0, "avgLevel": 3, "reason": "満足度23"}
	s.monthReport = [d.last.merged({"name": d.name})]
	s.settlement = null
	s.reportOpen = true
	game.refresh(false)
	await process_frame
	check(find_button(game.modal, "しくみを見る") != null, "月の結果から、早見表を開ける")
	var c: Dictionary = G.resultWhy(d)[0]
	var b := find_button(game.modal, "ここを直す")
	check((b != null) == game._can_report_fix(c) and b != null, "月の結果の わけの札に「ここを直す」がある")
	if b != null:
		b.pressed.emit()
		await process_frame
		check(game.overlay != null and game.overlay.get("grid") != null and game.overlay.grid.focus == c.cell and game.modal_key != "report", "「ここを直す」で、そのマスが光る")
		game.overlay.closed.emit()
		await process_frame
	d.last = keep.last
	s.turn = keep.turn
	s.monthReport = keep.report
	s.settlement = keep.settlement
	s.reportOpen = keep.open
	game.refresh(false)
	await process_frame

func _second_store_guide(game) -> void:
	var keep: Dictionary = G.state
	var s: Dictionary = keep.duplicate(true)
	G.state = s
	s.dungeons = s.dungeons.slice(0, 1)
	s.people = s.people.filter(func(p): return p.id == s.dungeons[0].bossId)
	s.talksSeen = s.talksSeen.filter(func(t): return t != "hiring" and t != "secondStore" and t != "strongGuests" and t != "chestDeep")
	s.tutorial.operated = true
	s.tutorial.rooms = true
	s.tutorial.traded = true
	s.debt = 0
	s.material = 999.0
	s.maka = 999.0
	s.build.armed = false
	s.settlement = null
	s.hired = null
	var d: Dictionary = s.dungeons[0]
	d.integrity = 100
	d.opened = true
	d.operatingMonths = 3
	d.awareness = 90
	d.chest = Core.emptyChest()
	d.chest.coins = 9
	d.garrison = {"slime:1": 30}
	check(not str(game.nextCompanyTask().text).contains("2つめのダンジョン"), "社員をやとう話の前は、2店目をすすめない（%s）" % game.nextCompanyTask().text)
	s.talksSeen.append("hiring")
	var t1: Dictionary = game.nextCompanyTask()
	check(s.people.size() == 1 and str(t1.text).begins_with("2つめのダンジョンには、ボスがもう1人 要ります") and t1.action == "people", "2店目の前に、ボスになる社員を探す（%s）" % t1.text)
	var extra: Dictionary = s.people[0].duplicate(true)
	extra.id = "person-guide"
	s.people.append(extra)
	var t2: Dictionary = game.nextCompanyTask()
	check(str(t2.text).contains("2つめのダンジョンを建てよう"), "手のあいた社員がいたら、2店目をすすめる（%s）" % t2.text)
	G.state = keep
	await process_frame

# 1か月進める。見まわりは、ぜんぶとばす
func run_month(game) -> void:
	game.empty_ok = int(G.state.turn)  # 公開前の確かめは empty_checks で見る
	game._on_month()
	if game.report_wait:
		game.skip_tour()
