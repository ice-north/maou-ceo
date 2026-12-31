extends SceneTree
# うわさの試作：中身の決まりと、画面を1年ぶん押し通す。-- <写真のフォルダー> で写真も残す
const L = preload("res://scripts/rumor_lab.gd")
const View = preload("res://scripts/ui/rumor_lab_view.gd")
const NONE := {"coins": 0, "sword": 0, "relic": 0}
var bad := 0
func ok(name: String, x: bool) -> void:
	if not x:
		bad += 1
		print("ちがう: ", name)

func _init() -> void:
	go.call_deferred()

func press(v: Control, text: String) -> bool:
	for b in v.layer.get_children():
		if b is Button and b.text == text:
			b.pressed.emit()
			return true
	return false

func shot(name: String) -> void:
	var a := OS.get_cmdline_user_args()
	if a.is_empty():
		return
	for i in 4:
		await process_frame
	root.get_texture().get_image().save_png(a[0] + "/rumor_" + name + ".png")

func go() -> void:
	# 同じ種・同じ店なら、同じ結果
	var a := L.fresh(3)
	var b := L.fresh(3)
	ok("同じ種で同じ月", L.play(a, a.duplicate(true)).profit == L.play(b, b.duplicate(true)).profit and a.tales == b.tales)
	ok("月は1つ進む", a.month == 2 and a.log.size() == 1)
	# 宝が持ち帰られると うわさになり、来る人がふえる
	ok("宝の話が出る", a.tales.has("loot") and L.guests(a).size() > L.guests(L.fresh(3)).size())
	# だれも帰らなければ、うわさは冷めて消える
	var c := L.fresh(1)
	var none := {"where": {}, "scared": {}, "happy": [0, 0], "healed": 0, "dull": 0}
	c.tales = {"loot": {"heat": 1, "cell": L.slot_cells()[6], "item": "coins", "n": 1}}
	L._talk(c, {"fooled": 0, "taken": 0, "got": NONE, "home": 0, "rooms": L.rooms(c)}, none)
	ok("話す人がいないと消える", c.tales.is_empty() and c.fame == 7)
	# うそだと言われたら、宝の話は しばらく出ない
	L._talk(c, {"fooled": 5, "taken": 2, "got": NONE, "home": 7, "rooms": L.rooms(c)}, none)
	ok("がせ", c.tales.has("lie") and not c.tales.has("loot"))
	# うわさは5つまで。大きい順
	L._talk(c, {"fooled": 5, "taken": 4, "got": NONE, "home": 30, "rooms": L.rooms(c)}, {"where": {}, "scared": {L.slot_cells()[7]: 9}, "happy": [12, 0], "healed": 3, "dull": 6})
	ok("5つまで・大きい順", c.tales.size() == 5 and c.tales.values()[0].heat == 3 and c.tales.values()[4].heat == 1)
	# 知名度が高く、しかけが3か月 同じなら攻略記事。半分変えれば消える
	c = L.fresh(1)
	c.slots = ["lair", "path", "path", "trap", "path", "path", "treasure", "path", "path"]
	c.fame = 80
	for m in 3:
		ok("3か月目に出る %d" % m, c.article.is_empty())
		L._talk(c, {"fooled": 0, "taken": 0, "got": NONE, "home": 20, "rooms": L.rooms(c)}, none)
	ok("攻略記事", c.article.cells == [0, 3])
	ok("記事を読んでくる", L.guests(c).filter(func(g): return g.get("read", false) and g.known.size() == 2).size() > 5)
	c.slots[0] = "path"
	c.slots[1] = "lair"
	ok("新しい所は 強くなる", L.guests(c).any(func(g): return g.get("sure", false) and g.mul[L.slot_cells()[1]] == L.SHOCK))
	L._talk(c, {"fooled": 0, "taken": 0, "got": NONE, "home": 20, "rooms": L.rooms(c)}, none)
	ok("記事が古くなる", c.article.is_empty())
	# くじ引き：銀貨9・剣1なら、はじめに引く人の10人に1人が剣。引かれた分だけ減る
	var first := {"coins": 0, "sword": 0}
	var sold := true
	for q_n in 240:
		var e := L.fresh(q_n + 1)
		e.chest = {"coins": 9, "sword": 1, "relic": 0}
		e.slots = ["path", "path", "path", "path", "path", "path", "path", "path", "treasure"]
		var q: Dictionary = L.play(e, e.duplicate(true))
		sold = sold and q.taken <= 10 and q.got.sword <= 1
		var got: Array = q.list.filter(func(x): return x.loot != "")
		if got.size():
			first[got[0].loot] += 1
	var rate: float = 100.0 * first.sword / (first.coins + first.sword)
	print("はじめの人が剣を引く割合 %.1f％（%d回）" % [rate, first.coins + first.sword])
	ok("どの1つも10％", rate > 5 and rate < 15)
	ok("入れた数より多くは出ない", sold)
	c = L.fresh(1)
	# 道の話のあとで しかけをふやすと、うそになる
	c.tales = {"road": {"heat": 3, "side": 0, "slots": c.slots.duplicate(), "n": 9}}
	ok("まだ本当", not L.road_lie(c))
	c.slots[4] = "trap"
	ok("ちがう道なら本当のまま", not L.road_lie(c))
	c.slots[1] = "trap"
	ok("うそになる", L.road_lie(c))
	ok("開ける前は ただ", L.change_cost(L.fresh(1), c) == 0)
	c.month = 2
	ok("作り変えの代金", L.change_cost(L.fresh(1), c) == L.CHANGE * 2)
	# 画面：1年ぶん
	var v := View.new()
	root.add_child(v)
	await process_frame
	await shot("1_make")
	v.put(1, "lair")
	v.put(4, "trap")
	v.put(4, "trap")
	ok("同じ物をもう一度で消える", v.s.slots[4] == "path" and v.s.slots[1] == "lair")
	ok("もとにもどす", press(v, "もとにもどす") and v.s.slots[1] == "path")
	v.add_chest("sword", 1)
	v.add_chest("relic", -1)
	ok("宝を足す・0より減らない", v.s.chest == {"coins": 10, "sword": 1, "relic": 0})
	for q_n in 30:
		v.add_chest("coins", 1)
	ok("20個まで", L.chest_count(v.s) == L.CHEST_MAX)
	press(v, "もとにもどす")
	ok("宝も もとにもどる", v.s.chest.coins == 10 and v.s.chest.sword == 0)
	press(v, "ワナ")
	ok("道具をえらぶ", v.tool == "trap")
	var click := InputEventMouseButton.new()
	click.pressed = true
	click.button_index = MOUSE_BUTTON_LEFT
	click.position = v.at(L.slot_cells()[4]) + Vector2(10, 10)
	v._gui_input(click)
	ok("押して置ける", v.s.slots[4] == "trap")
	v.s.chest = {"coins": 5, "sword": 0, "relic": 2}
	v.s.foe = "gargoyle"
	v.s.slots = ["path", "treasure", "ambush", "path", "spring", "lair", "path", "spring", "path"]
	for m in 12:
		if m == 3:
			v.s.slots[0] = "trap"
			v.s.chest = {"coins": 9, "sword": 1, "relic": 0}
			v._show()
			await shot("4_lie")
		if m == 7:
			v.s.fame = 90
			v.s.article = {"slots": v.s.slots.duplicate(), "cells": [0, 2, 5]}
			v._show()
			await shot("8_article")
		ok("ダンジョンを開ける %d" % m, press(v, "ダンジョンを開ける") and v.phase == "walk")
		if m == 3:
			v.clock = 9.0
			v.top.queue_redraw()
			await shot("5_walk")
		ok("とばす", press(v, "とばす") and v.phase == "inn")
		for q in v.voices():
			ok("せりふは3行まで", q.text.split("\n").size() <= 3)
		if m in [0, 1, 3, 7]:
			await shot("inn%d" % m)
		if m == 1:
			press(v, "帳簿を見る")
			await shot("7_book")
		ok("次へ", press(v, "次の月へ" if m < 11 else "1年を ふり返る"))
	ok("ふり返り", v.phase == "end" and v.s.log.size() == 12)
	await shot("9_end")
	ok("もう一度", press(v, "もう一度 はじめから") and v.s.month == 1 and v.phase == "make")
	print("rumor_lab_test ", bad)
	quit(1 if bad else 0)
