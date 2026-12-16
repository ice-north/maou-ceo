extends SceneTree
# company-core.js と Godot の company_core.gd を、関数ごとにくらべる。
# tools/core_fixtures.cjs が書いた「引数・答え・呼んだあとの引数」を読み、同じ関数を同じ引数で呼ぶ。
# 使い方：godot --headless --path godot --script res://tests/core_compare.gd

const Core = preload("res://scripts/core/company_core.gd")

var failures := 0
# bossState は社員への参照（保存しない）。JSON に書くと参照が切れるので、derive・assign のときだけくらべる
var skip_boss_state := false
var by_fn := {}

# {"$rle":[[値,数],...]} をもとの配列にもどす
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
	# JSON の数はすべて小数になる。本物のゲームでは整数のことが多いので、整数にもどしてくらべる（int どうしの割り算のまちがいを見つける）
	if v is float and v == floor(v) and absf(v) < 1e15:
		return int(v)
	return v

# 関数の引数（tools/core_fixtures.cjs の FNS と同じ）
var FNS := {
	"price": func(k): return 3 if String(k).begins_with("slime") else 5 + String(k).length(),
	"power": func(k): return String(k).length() / 3.0,
	"rand": func(): return 0.37,
}

func is_fn(v) -> bool:
	return v is Dictionary and v.size() == 1 and v.has("$fn")

func num(v) -> bool:
	return typeof(v) in [TYPE_INT, TYPE_FLOAT]

# JS の答えとくらべる。数は小さな差まで同じ、ない項目と null は同じ、辞書のキーは文字にそろえる
func same(a, b, where: String) -> String:
	if num(a) and num(b):
		return "" if absf(float(a) - float(b)) < 1e-9 else "%s：Godot %s / JS %s" % [where, a, b]
	if a == null or b == null:
		return "" if a == b else "%s：Godot %s / JS %s" % [where, str(a).left(80), str(b).left(80)]
	if (a is Array or a is PackedInt32Array or a is PackedByteArray) and b is Array:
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
			if skip_boss_state and k == "bossState":
				continue
			var m := same(ka.get(k), b[k], "%s.%s" % [where, k])
			if m != "":
				return m
		for k in ka:
			if not b.has(k) and ka[k] != null and not (skip_boss_state and k == "bossState"):
				return "%s.%s：Godot だけにある（%s）" % [where, k, str(ka[k]).left(60)]
		return ""
	if typeof(a) == typeof(b):
		return "" if a == b else "%s：Godot %s / JS %s" % [where, str(a).left(80), str(b).left(80)]
	return "%s：かたちがちがう Godot %s / JS %s" % [where, str(a).left(60), str(b).left(60)]

func _init() -> void:
	var text := FileAccess.get_file_as_string("res://tests/core_fixtures.json")
	if text == "":
		printerr("tests/core_fixtures.json がありません。先に node godot/tools/core_fixtures.cjs を実行してください")
		quit(1)
		return
	var data: Dictionary = JSON.parse_string(text)
	var script: Script = Core
	var started := Time.get_ticks_msec()
	var n := 0
	for raw in data.cases:
		var c: Dictionary = unpack(raw)
		var fn: String = c.fn
		var stat: Dictionary = by_fn.get(fn, {"ok": 0, "ng": 0})
		by_fn[fn] = stat
		if not script.has_method(fn):
			stat.ng += 1
			failures += 1
			continue
		var args: Array = c.args.duplicate(true).map(func(a): return FNS[a["$fn"]] if is_fn(a) else a)
		var result = script.callv(fn, args)
		args = args.map(func(a): return null if a is Callable else a)
		skip_boss_state = fn != "derive" and fn != "assign"
		var msg := same(result, c.result, "%s の答え" % fn)
		if msg == "":
			msg = same(args, c.after, "%s のあとの引数" % fn)
		n += 1
		if msg == "":
			stat.ok += 1
		else:
			stat.ng += 1
			failures += 1
			if failures <= 15:
				printerr("ちがう %d件目（%s）：%s" % [n, fn, msg])
	for fn in by_fn:
		print("%-20s OK %4d  NG %d%s" % [fn, by_fn[fn].ok, by_fn[fn].ng, "" if script.has_method(fn) else "（まだ書き写していない）"])
	print("%d件、%dミリ秒" % [n, Time.get_ticks_msec() - started])
	print("ちがいが %d 件ありました" % failures if failures else "JS と Godot の答えは、すべて同じでした")
	quit(1 if failures else 0)
