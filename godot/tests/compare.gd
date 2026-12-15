extends SceneTree
# JS（tools/make_fixtures.cjs が書き出した fixtures.json）と、Godot に書き写したシミュレーションを1歩ずつくらべる。
# 使い方：godot --headless --path godot --script res://tests/compare.gd

const Sim = preload("res://scripts/dungeon_sim.gd")
const Core = preload("res://scripts/core/company_core.gd")

var failures := 0

func near(a, b) -> bool:
	if a == null or b == null:
		return a == b
	if typeof(a) in [TYPE_INT, TYPE_FLOAT] and typeof(b) in [TYPE_INT, TYPE_FLOAT]:
		return absf(float(a) - float(b)) < 1e-9
	return a == b

func fail(name: String, what: String) -> void:
	failures += 1
	if failures <= 12:
		printerr("ちがう: %s / %s" % [name, what])

# JSON の数はすべて小数になるので、整数にそろえる（辞書のキーの順もそろえる）
func ints(v):
	if v is float and v == floor(v):
		return int(v)
	if v is Dictionary:
		var keys: Array = v.keys()
		keys.sort()
		var d := {}
		for k in keys:
			d[k] = ints(v[k])
		return d
	if v is Array:
		return v.map(func(x): return ints(x))
	return v

func _init() -> void:
	var text := FileAccess.get_file_as_string("res://tests/fixtures.json")
	if text == "":
		printerr("tests/fixtures.json がありません。先に node godot/tools/make_fixtures.cjs を実行してください")
		quit(1)
		return
	var data: Dictionary = JSON.parse_string(text)
	var total_steps := 0
	var started := Time.get_ticks_msec()
	for c in data.cases:
		var name: String = c.name
		var dg := {"rooms": c.rooms, "size": 1, "kind": c.kind, "entranceWide": c.wide}
		var comfort := Core.roomComfort(dg)
		for key in ["stress", "lit", "easy", "blind"]:
			for i in comfort[key].size():
				if not near(comfort[key][i], c.comfort[key][i]):
					fail(name, "住みごこち %s のマス%d：Godot %s / JS %s" % [key, i, comfort[key][i], c.comfort[key][i]])
					break
		if not near(comfort.entranceStress, c.comfort.entranceStress) or not near(comfort.joyFactor, c.comfort.joyFactor):
			fail(name, "入口のストレスか楽しさの倍率")
		if Core.roomStats(dg).problem != c.problem:
			fail(name, "営業できない理由：%s / %s" % [Core.roomStats(dg).problem, c.problem])
		var items := {}
		for k in c.chest:
			items[k] = data["items"][k]
		var input := {"rooms": c.rooms, "cols": 20, "rows": 20, "comfort": comfort, "visitors": 40, "level": c.level, "monsterPower": c.monsterPower,
			"bossPower": c.bossPower, "chest": c.chest, "items": items, "forge": c.forge, "seed": c.seed, "dark": c.dark}
		var r := Sim.run(input)
		var expect: Dictionary = c.result
		for k in Sim.OUTCOMES:
			if int(r.counts[k]) != int(expect.counts[k]):
				fail(name, "帰り方 %s：Godot %d / JS %d" % [k, r.counts[k], expect.counts[k]])
		for k in ["avgStress", "wins", "bossDown", "bossReached"]:
			if not near(r[k], expect[k]):
				fail(name, "%s：Godot %s / JS %s" % [k, r[k], expect[k]])
		if int(r.mimicFalls) != int(expect.mimicFalls):
			fail(name, "mimicFalls：Godot %s / JS %s" % [r.mimicFalls, expect.mimicFalls])
		# 巡回観察の足取り・ためしに営業の課題・人の流れ（JSON の数は小数なので、文字にしてくらべる）
		for pair in [["sample", Sim.sample(r)], ["issues", Sim.issues(r, input.rooms)], ["flow", Sim.flow(r)]]:
			if JSON.stringify(ints(pair[1])) != JSON.stringify(ints(expect[pair[0]])):
				fail(name, "%s：Godot %s / JS %s" % [pair[0], JSON.stringify(pair[1]).left(200), JSON.stringify(expect[pair[0]]).left(200)])
		var m := Sim.mood(r.counts)
		if m.score != int(expect.mood.score) or m.label != expect.mood.label or m.cause != expect.mood.cause:
			fail(name, "満足度：Godot %s / JS %s" % [m, expect.mood])
		for ai in expect.adventurers.size():
			var a: Dictionary = r.adventurers[ai]
			var e: Dictionary = expect.adventurers[ai]
			if a.type != e.type or a.level != int(e.level) or a.outcome != e.outcome or a.loot != e.loot:
				fail(name, "冒険者%d：Godot %s Lv%d %s %s / JS %s Lv%d %s %s" % [ai, a.type, a.level, a.outcome, a.loot, e.type, e.level, e.outcome, e.loot])
				break
			if a.steps.size() != e.steps.size():
				fail(name, "冒険者%d の歩数：Godot %d / JS %d" % [ai, a.steps.size(), e.steps.size()])
			for si in mini(a.steps.size(), e.steps.size()):
				var s: Dictionary = a.steps[si]
				var t: Dictionary = e.steps[si]
				var same := true
				for k in ["cell", "event", "hp", "stress", "joy"]:
					same = same and near(s[k], t[k])
				same = same and near(s.get("opponent"), t.get("opponent")) and near(s.get("damage"), t.get("damage"))
				if not same:
					fail(name, "冒険者%d の %d歩目：Godot %s / JS %s" % [ai, si, s, t])
					break
				total_steps += 1
			if a.back.size() != e.back.size() or not a.back.all(func(v): return true) or str(a.back) != str(e.back.map(func(v): return int(v))):
				fail(name, "冒険者%d の帰り道" % ai)
		print("%s：%s" % [name, "OK" if failures == 0 else "ちがいあり"])
	print("くらべた歩数 %d、かかった時間 %dミリ秒" % [total_steps, Time.get_ticks_msec() - started])
	if failures:
		printerr("ちがいが %d 件ありました" % failures)
	else:
		print("JS と Godot の結果は、すべて同じでした")
	quit(1 if failures else 0)
