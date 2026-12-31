extends RefCounted
# ミルカの帳簿チェック（2026-12-26）：終わった月の帳簿（books.monthly）から、三択の問題を1つ作る。
# 問題は月とセーブの種で決まり、開き直しても同じ。答え合わせの記録は Core.answerCheck。解説の文は台本の check〜。
const Base = preload("res://scripts/core/company_base.gd")
const D = preload("res://scripts/core/core_data.gd")

# もうけと魔貨の動きが、ちがうわけ。[もうけのほうが多い, 魔貨のほうが多い]
const GAPS := {
	"souls": ["ヴィータを売らずに持っている", "持っていたヴィータを売った"],
	"stock": ["魔物や宝を買って、まだ残っている", "前に買った魔物や宝を使った"],
	"build": ["工事や素材に魔貨を使った", "建物が古くなった・素材を使った"],
	"gold": ["ゴールドを、まだ両替していない", "ゴールドを魔貨に両替した"],
	"subs": ["子会社を買った", "子会社の値打ちが減った"],
	"debt": ["あと払いを返した", "あと払いにして、まだ払っていない"],
	"absorb": ["ヴィータを取り込んだ", ""],
}
# いつも答えが同じ問題。needs：その月の帳簿に、この勘定があるときだけ出す
const CONCEPTS := [
	{"id": "Use", "needs": "monsterUse", "text": "買った魔物が「費用」になるのは、いつ？", "options": ["倒れたとき", "買ったとき", "ダンジョンに置いたとき"]},
	{"id": "Vita", "needs": "soulGain", "text": "ヴィータが「売上」になるのは、いつ？", "options": ["冒険者からとったとき", "両替所で売ったとき", "決算のとき"]},
	{"id": "Dep", "needs": "depreciation", "text": "「減価償却費」の魔貨は、いつ出ていった？", "options": ["建てたとき", "毎月少しずつ", "これから出ていく"]},
]

static func _signed(v: float) -> String:
	return ("+" if v > 0 else "") + Base.js_str(v)

# その月の [売上, 費用, 営業利益]
static func totals(m: Dictionary) -> Array:
	var sales := 0.0
	var cost := 0.0
	for k in m.lines:
		var pl = D.bookAccounts[k].pl
		if pl == "sales":
			sales += m.lines[k]
		elif pl == "cost" or pl == "sga":
			cost -= m.lines[k]
	return [sales, cost, sales - cost]

static func ready(s: Dictionary) -> bool:
	var b: Dictionary = s.books
	return b.monthly != null and int(b.checked) < int(b.monthly.turn) and s.settlement == null and not Base.truthy(s.outcome) and make(s) != null

# {id（解説の台本）, text, options, right（正しい答えの番号）, note（正しい答えの数字）}。作れない月は null
static func make(s: Dictionary):
	var m = s.books.monthly
	if m == null:
		return null
	var list: Array = []
	for q in [_gap(m), _cost(m), _margin(m)]:
		if q != null:
			list.append(q)
	var facts := CONCEPTS.filter(func(c): return m.lines.has(c.needs))
	if facts.size():
		var c: Dictionary = facts[int(m.turn / 4) % facts.size()]
		list.append({"id": c.id, "text": c.text, "options": c.options.duplicate(), "note": ""})
	if list.is_empty():
		return null
	var q: Dictionary = list[int(m.turn) % list.size()]
	# 正しい答えは options の先頭。順番をまぜる（月ごとに決まる）
	var right: String = q.options[0]
	var order := range(q.options.size())
	order.sort_custom(func(a, b):
		var x := Base.hash01(m.turn, a, 77)
		var y := Base.hash01(m.turn, b, 77)
		return x < y or (x == y and a < b))
	q.options = order.map(func(i): return q.options[i])
	q.right = q.options.find(right)
	return q

# もうけと、魔貨の動きのちがい。いちばん大きいわけが、ほかの答えの5倍以上のときだけ
static func _gap(m: Dictionary):
	var diff: float = m.net - m.cash
	if absf(diff) < 10:
		return null
	var way := 1.0 if diff > 0 else -1.0
	var col := 0 if diff > 0 else 1
	var keys: Array = GAPS.keys().filter(func(k): return GAPS[k][col] != "")
	var top := ""
	for k in keys:
		if top == "" or m.parts[k] * way > m.parts[top] * way:
			top = k
	var worth: float = m.parts[top] * way
	var others := keys.filter(func(k): return k != top and k != "subs" and m.parts[k] * way * 5.0 <= worth)
	if worth <= 0 or others.size() < 2:
		return null
	var at := int(m.turn) % others.size()
	return {"id": "Gap", "text": "建物や研究の分も入れた もうけは %s魔貨。手元の魔貨の動きは %s魔貨。ちがいの、いちばんの わけは？" % [_signed(m.net), _signed(m.cash)],
		"options": [GAPS[top][col], GAPS[others[at]][col], GAPS[others[(at + 1) % others.size()]][col]], "note": "%s魔貨ぶん" % Base.js_str(worth)}

# いちばん大きい費用
static func _cost(m: Dictionary):
	var keys: Array = m.lines.keys().filter(func(k): return m.lines[k] < 0 and (D.bookAccounts[k].pl == "cost" or D.bookAccounts[k].pl == "sga"))
	keys.sort_custom(func(a, b): return m.lines[a] < m.lines[b] or (m.lines[a] == m.lines[b] and str(a) < str(b)))
	if keys.size() < 3 or m.lines[keys[0]] > m.lines[keys[1]] * 1.1:
		return null
	return {"id": "Cost", "text": "先月、いちばん大きかった費用は どれ？", "options": keys.slice(0, 3).map(func(k): return D.bookAccounts[k].name), "note": "%s魔貨" % Base.js_str(-m.lines[keys[0]])}

# 営業利益率
static func _margin(m: Dictionary):
	var t := totals(m)
	if t[0] < 20:
		return null
	var v := int(round(t[2] / t[0] * 100.0))
	if v < 5 or v > 95:
		return null
	var flip := 100 - v   # 費用のほうの割合（まちがえやすい答え）
	if absi(flip - v) < 8:
		flip = v + 25
	var third := 5 * int(round((v + flip) / 10.0))
	if absi(third - v) < 8 or absi(third - flip) < 8:
		third = v - 15 if v > 25 else maxi(v, flip) + 15
	return {"id": "Margin", "text": "先月は、100魔貨 売るごとに 何魔貨 残った？（営業利益率）", "options": ["約%d魔貨" % v, "約%d魔貨" % flip, "約%d魔貨" % third], "note": "%s ÷ %s" % [Base.js_str(t[2]), Base.js_str(t[0])]}
