extends SceneTree
# 月の流れ（game_core.gd）を JS とくらべる。tools/month_fixtures.cjs が JS で遊んだ操作を、同じ順に Godot でくり返し、
# 操作ごとの答えと、あとの状態が同じかを確かめる。地図（陸・街・資源・廃墟・地形のしるし）は最初にくらべる。
# 使い方：node godot/tools/month_fixtures.cjs → godot --headless --path godot --script res://tests/month_compare.gd

const Core = preload("res://scripts/core/company_core.gd")
const G = preload("res://scripts/core/game_core.gd")

var failures := 0

func unpack(v):
	if v is Dictionary:
		if v.size() == 1 and v.has("$rle"):
			var out: Array = []
			for pair in v["$rle"]:
				for i in int(pair[1]):
					out.append(pair[0])
			return out
		var d := {}
		for k in v:
			d[k] = unpack(v[k])
		return d
	if v is Array:
		return v.map(func(x): return unpack(x))
	return v

func num(v) -> bool:
	return typeof(v) in [TYPE_INT, TYPE_FLOAT]

# 数は小さな差まで同じ（Godot の JSON の読みは最後の桁がずれることがある）、ない項目と null は同じ
func same(a, b, where: String) -> String:
	if num(a) and num(b):
		return "" if absf(float(a) - float(b)) <= 1e-9 * maxf(1, absf(float(b))) else "%s：Godot %s / JS %s" % [where, a, b]
	if a == null or b == null:
		return "" if a == b else "%s：Godot %s / JS %s" % [where, str(a).left(80), str(b).left(80)]
	if (a is Array or a is PackedInt32Array) and b is Array:
		if a.size() != b.size():
			return "%s：長さ Godot %d / JS %d" % [where, a.size(), b.size()]
		for i in a.size():
			var m := same(a[i], b[i], "%s[%d]" % [where, i])
			if m != "":
				return m
		return ""
	if a is Dictionary and b is Dictionary:
		var ka := {}
		for k in a:
			ka[Core.js_str(k)] = a[k]
		for k in b:
			var m := same(ka.get(k), b[k], "%s.%s" % [where, k])
			if m != "":
				return m
		for k in ka:
			if not b.has(k) and ka[k] != null and k != "map" and k != "view":
				return "%s.%s：Godot だけにある（%s）" % [where, k, str(ka[k]).left(60)]
		return ""
	if typeof(a) == typeof(b):
		return "" if a == b else "%s：Godot %s / JS %s" % [where, str(a).left(80), str(b).left(80)]
	return "%s：かたちがちがう Godot %s / JS %s" % [where, str(a).left(60), str(b).left(60)]

func dungeon_arg(v):
	if v is Dictionary and v.has("$d"):
		return Core.find_dungeon(G.state, v["$d"])
	return v

func run_op(op: Dictionary):
	var args: Array = op.args.map(func(a): return dungeon_arg(a))
	match op.op:
		"core":
			return G.coreOp(op.name, args)
		"set":
			var parts: PackedStringArray = op.name.split(".")
			var o = G.state
			for i in parts.size() - 1:
				o = o[int(parts[i])] if o is Array else o[parts[i]]
			o[parts[parts.size() - 1]] = args[0].duplicate(true) if args[0] is Dictionary or args[0] is Array else args[0]
			return null
		"seen":
			if not G.state.talksSeen.has(op.name):
				G.state.talksSeen.append(op.name)
			return null
		"game":
			match op.name:
				"buildAt": G.buildAt(args[0]); return null
				"buyMonsters": return G.buyMonsters(args[0], args[1])
				"deployMonsters": return G.deployMonsters(args[0], args[1], args[2], args[3] if args.size() > 3 else false)
				"placeTreasure": return G.placeTreasure(args[0], args[1], args[2])
				"openDungeon": return G.openDungeon(args[0])
				"forecastMonth": return G.forecastMonth(args[0])
				"advanceMonth": G.advanceMonth(); return null
				"resolveStoryEvent": return G.resolveStoryEvent(int(args[0]))
				"tradeSoul": return G.tradeSoul(args[0], args[1])
				"finishSettlement": G.finishSettlement(); return null
				"autoSettle": return G.autoSettle()
				"buyMaterials": return G.buyMaterials(args[0])
				"repairDungeon": return G.repairDungeon(args[0])
				"researchMonsters": G.researchMonsters(args[0]); return null
				"requestRescue": return G.requestRescue()
	push_error("知らない操作：%s %s" % [op.op, op.name])
	return null

# JSON の数はすべて小数になるので、整数にもどす（int の数え方をする所があるため）
func ints(v):
	if v is float and v == floor(v) and absf(v) < 1e15:
		return int(v)
	if v is Dictionary:
		for k in v:
			v[k] = ints(v[k])
		return v
	if v is Array:
		for i in v.size():
			v[i] = ints(v[i])
		return v
	return v

func _init() -> void:
	var text := FileAccess.get_file_as_string("res://tests/month_fixtures.json")
	if text == "":
		printerr("tests/month_fixtures.json がありません。先に node godot/tools/month_fixtures.cjs を実行してください")
		quit(1)
		return
	var data: Dictionary = JSON.parse_string(text)
	var total := 0
	for game in data.games:
		var seed := int(game.start.seed)
		var t := Time.get_ticks_msec()
		G.state = G.initialState(seed)
		var ms := Time.get_ticks_msec() - t
		var m := same(G.state.map, unpack(game.start.map), "種%d map" % seed)
		if m != "":
			failures += 1
			printerr(m)
		m = same(G.state, unpack(game.start.state), "種%d はじめ" % seed)
		if m != "":
			failures += 1
			printerr(m)
		var bad_here := 0
		for i in game.ops.size():
			var op: Dictionary = game.ops[i]
			op.args = ints(op.args)
			var result = run_op(op)
			total += 1
			var where := "種%d 操作%d %s %s" % [seed, i, op.op, op.name]
			var r := same(result, unpack(op.result), where + " 答え")
			var s := same(G.state, unpack(op.after), where + " あと")
			for msg in [r, s]:
				if msg != "":
					failures += 1
					bad_here += 1
					printerr(msg)
			if bad_here >= 3:
				printerr("種%d はここまで（ずれが続くので）" % seed)
				break
		print("種%d：地図 %dms、操作 %d" % [seed, ms, game.ops.size()])
	if failures:
		printerr("ちがう所が %d か所ありました" % failures)
		quit(1)
	else:
		print("JS と Godot の月の流れは、すべて同じでした（操作 %d）" % total)
		quit(0)
