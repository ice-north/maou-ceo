extends SceneTree
# うわさの試作：中身の決まりと、画面を1年ぶん押し通す。-- <写真のフォルダー> で写真も残す
const L = preload("res://scripts/rumor_lab.gd")
const View = preload("res://scripts/ui/rumor_lab_view.gd")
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
	c.tales = {"loot": {"heat": 1, "cell": L.slot_cells()[6], "item": "coins", "n": 1}}
	L._talk(c, {"fooled": 0, "taken": 0, "rooms": L.rooms(c)}, {}, {}, [0, 0])
	ok("話す人がいないと消える", c.tales.is_empty())
	# うそだと言われたら、宝の話は しばらく出ない
	L._talk(c, {"fooled": 5, "taken": 2, "rooms": L.rooms(c)}, {}, {}, [0, 0])
	ok("がせ", c.bust == 2 and not c.tales.has("loot"))
	# 道の話のあとで しかけをふやすと、うそになる
	c.tales = {"road": {"heat": 3, "side": 0, "slots": c.slots.duplicate(), "n": 9}}
	ok("まだ本当", not L.road_lie(c))
	c.slots[4] = "trap"
	ok("ちがう道なら本当のまま", not L.road_lie(c))
	c.slots[1] = "trap"
	ok("うそになる", L.road_lie(c))
	ok("開店前は ただ", L.change_cost(L.fresh(1), c) == 0)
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
	press(v, "ワナ")
	ok("道具をえらぶ", v.tool == "trap")
	var click := InputEventMouseButton.new()
	click.pressed = true
	click.button_index = MOUSE_BUTTON_LEFT
	click.position = v.at(L.slot_cells()[4]) + Vector2(10, 10)
	v._gui_input(click)
	ok("押して置ける", v.s.slots[4] == "trap")
	v.s.item = "relic"
	v.s.foe = "gargoyle"
	v.s.slots = ["path", "treasure", "ambush", "path", "spring", "lair", "path", "spring", "path"]
	for m in 12:
		if m == 3:
			v.s.slots[0] = "trap"
			v.s.item = "coins"
			v._show()
			await shot("4_lie")
		ok("店を開ける %d" % m, press(v, "店を開ける") and v.phase == "walk")
		if m == 3:
			v.clock = 9.0
			v.top.queue_redraw()
			await shot("5_walk")
		ok("とばす", press(v, "とばす") and v.phase == "inn")
		for q in v.voices():
			ok("せりふは3行まで", q.text.split("\n").size() <= 3)
		if m in [0, 1, 3]:
			await shot("%d_inn%d" % [6 + m, m])
		if m == 1:
			press(v, "帳簿を見る")
			await shot("7_book")
		ok("次へ", press(v, "次の月へ" if m < 11 else "1年を ふり返る"))
	ok("ふり返り", v.phase == "end" and v.s.log.size() == 12)
	await shot("9_end")
	ok("もう一度", press(v, "もう一度 はじめから") and v.s.month == 1 and v.phase == "make")
	print("rumor_lab_test ", bad)
	quit(1 if bad else 0)
