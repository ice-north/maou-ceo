extends RefCounted
# 帳簿の「気になる行」（ユーザー指示 2026-12-31「先月との数字の違いを見つけて、理由を教えてくれるイベント」）。
# 社員が ミルカの知らない所で始めた「いい加減」や「工夫」が、ダンジョンの帳簿の1つの行に出る。見つけて わけを聞き、直す・目をつぶる・生かす をえらぶ。
# お金の計算は game_core.gd の operatingMonth がここを呼ぶ。せりふは story/ledger_lines.txt、画面は scripts/ui/slack_view.gd。
#
# 状態：s.slack = {next：つぎに始まってよい月, case：いま見せる物（なければ null）, told：{"人物:くせ": 始めた月}}
#       d.slack = {who, id：いま続いている くせ, from：始まった月, due：つぎに話す月, keep：生かした くせ, by：それをしている社員}
#       case.stage = find（行をさがす）/ again（ほうっておいた物が大きくなった）/ result（えらんだ次の月の答え合わせ）
const Base = preload("res://scripts/core/company_base.gd")

const FROM := 13            # 2年目から
const GAP := 2              # 1つ えらんでから、つぎが始まるまで（月。種と月で +0〜1）
const AGAIN := 5            # 目をつぶったあと、また話になるまで
const GOOD_FOR := 12        # よい工夫が続く月数（ずっと続くと、そのダンジョンでは つぎが始まらない）
const REST := 18            # 同じ人が 同じことをするのは、この月数がたってから
const MIN_GUESTS := 12      # 人が少ない月は、数字がゆれて見つけられない
const FIX_BASE := 20.0      # 直すお金：これ＋かせぎの FIX_RATE
const FIX_RATE := 0.1
# ほうっておくむだ（かせぎの割合）：はじめの月の大きさ rate から、毎月 GROW ずつ、GROW_MAX まで ふえる
const START := 0.08
const GROW := 0.01
const GROW_MAX := 0.05
const ROWS := ["visitors", "avgLevel", "revenue", "other", "treasureCost", "monsterCost", "upkeep"]
# row：帳簿のどの行に出るか（ROWS の番号）。good：よい工夫（ほめて続けてもらう）
const KINDS := {
	"gift": {"row": 4, "good": false},   # 宝をあげすぎる
	"rough": {"row": 5, "good": false},  # 魔物に無理をさせる
	"spend": {"row": 6, "good": false},  # 建物にお金をかけすぎる
	"nap": {"row": 2, "good": false},    # 目をはなして、ヴィータをとりそこねる
	"guard": {"row": 4, "good": true},   # 宝が へりにくい
	"care": {"row": 5, "good": true},    # 魔物が やられにくい
	"tidy": {"row": 6, "good": true},    # 維持費が 少ない
}
# 生かしたときの効き目。want＝来たい人、cap＝入れる人数、vita＝ヴィータ、cost＝かせぎの何割が費用になるか
const KEEP := {
	"gift": {"want": 1.15, "cap": 1.0, "vita": 1.0, "cost": 0.08},
	"rough": {"want": 0.92, "cap": 1.0, "vita": 1.15, "cost": 0.05},
	"spend": {"want": 1.0, "cap": 1.12, "vita": 1.0, "cost": 0.06},
	"nap": {"want": 1.12, "cap": 1.0, "vita": 0.92, "cost": 0.0},
}
const GOOD_FIRST := 0.6     # よい工夫で へる割合。はじめの月は はっきり、つぎの月からは GOOD_KEEP
const GOOD_KEEP := 0.35
const NAP_FIRST := 0.3      # とりそこねる割合。はじめの月は はっきり、つぎの月からは NAP から ふえる
const NAP := 0.15
# 人物表の id → [いい加減なくせ, よい工夫（なければ ""）]。せりふのある物だけ
const HABITS := {
	"poyon": ["gift", "guard"], "zerii": ["spend", ""], "pikku": ["rough", "tidy"], "kiki": ["gift", ""], "zukku": ["spend", "care"], "nokojii": ["spend", ""],
	"sora": ["nap", "guard"], "haneko": ["gift", ""], "gantsu": ["spend", "tidy"], "buron": ["gift", ""], "garo": ["rough", "care"], "ruga": ["rough", ""],
	"garan": ["spend", "care"], "akane": ["nap", ""], "silva": ["nap", "tidy"], "misuti": ["spend", ""], "bull": ["nap", "care"], "morgan": ["rough", ""],
	"meia": ["gift", "care"], "obaba": ["nap", ""], "rore": ["nap", "guard"], "nami": ["spend", ""], "nero": ["gift", "tidy"], "morute": ["nap", ""],
	"vlad": ["spend", "guard"], "nokuta": ["nap", ""], "lilim": ["nap", "care"], "yume": ["nap", ""], "bald": ["gift", "guard"], "arma": ["spend", ""],
	"nox": ["rough", "tidy"], "eruda": ["rough", ""], "valg": ["spend", "guard"], "igni": ["spend", ""], "iwao": ["gift", "guard"], "ruby": ["spend", ""],
	"dongo": ["nap", "care"], "hana": ["spend", ""], "toto": ["gift", "tidy"], "nefi": ["nap", ""], "yomi": ["rough", "care"], "hakase": ["rough", ""],
	"likorisu": ["rough", ""], "nemunoki": ["nap", ""], "mike": ["gift", "tidy"], "chatora": ["gift", ""], "koyuki": ["spend", "care"], "tsurara": ["rough", ""],
}

static func empty() -> Dictionary:
	return {"next": FROM, "case": null, "told": {}}
static func emptyShop() -> Dictionary:
	return {"who": "", "id": "", "from": 0, "due": 0, "rate": 0.0, "keep": "", "by": ""}

static func _staff(s: Dictionary, d: Dictionary) -> Array:  # そのダンジョンで はたらく、くせのある社員（人物表の id）
	var ids := ["boss", "subBoss", "manager", "clerk", "host"].map(func(r): return d.get(r + "Id"))
	return s.people.filter(func(p): return ids.has(p.id) and HABITS.has(p.get("who", ""))).map(func(p): return p.who)

static func rows(last: Dictionary) -> Array:
	var v := func(k: String) -> float: return Base.js_round(float(Base.or0(last.get(k))))
	var out := ["visitors", "avgLevel", "revenue"].map(v)
	var cost := ["treasureCost", "monsterCost", "upkeep"].map(v)
	out.append(v.call("profit") + cost[0] + cost[1] + cost[2] - out[2])
	return out + cost
static func profit(r: Array) -> float:
	return r[2] + r[3] - r[4] - r[5] - r[6]

# ===== 効き目（いつも かかる。始まったばかりの月は、下の begin が決める） =====
static func _keep(d: Dictionary, k: String) -> float:
	return float(KEEP[d.slack.keep][k]) if KEEP.has(d.slack.keep) else 0.0 if k == "cost" else 1.0
static func want(d: Dictionary) -> float:
	return _keep(d, "want")
static func cap(d: Dictionary) -> float:
	return _keep(d, "cap")
static func _share(s: Dictionary, d: Dictionary) -> float:
	return float(d.slack.rate) + minf(GROW_MAX, GROW * maxi(0, int(s.turn) - int(d.slack.from)))
static func vita(s: Dictionary, d: Dictionary) -> float:
	return _keep(d, "vita") * (1.0 - _share(s, d) if d.slack.id == "nap" else 1.0)
# 生かした くせの費用（予想にも使う）と、ほうっておいている むだ。{"gift","rough","spend"} の魔貨
static func waste(s: Dictionary, d: Dictionary, revenue: float) -> Dictionary:
	var out := {"gift": 0.0, "rough": 0.0, "spend": 0.0}
	if out.has(d.slack.keep):
		out[d.slack.keep] += Base.js_round(revenue * _keep(d, "cost"))
	if out.has(d.slack.id):
		out[d.slack.id] += Base.js_round(revenue * _share(s, d))
	return out
static func saves(d: Dictionary, id: String) -> float:
	return GOOD_KEEP if d.slack.id == id else 0.0

# ===== 始まり =====
# 月のはじめ：社員が かわった・いなくなった くせを終える。今月 新しく始まるかもしれない候補を、えらぶ順に [{d, who, id}]（帳簿で はっきり目につく物が 1つだけ始まる）
static func plan(s: Dictionary) -> Array:
	for d in s.dungeons:
		var here := _staff(s, d)
		if d.slack.id != "" and (not here.has(d.slack.who) or KINDS[d.slack.id].good and int(s.turn) - int(d.slack.from) >= GOOD_FOR):
			d.slack.merge({"who": "", "id": "", "from": 0, "due": 0, "rate": 0.0}, true)
		if d.slack.keep != "" and not here.has(d.slack.by):
			d.slack.merge({"keep": "", "by": ""}, true)
	s.slack.case = null  # 見ないまま月を進めたら、目をつぶったのと同じ（つぎに話す月は、始めたときに決めてある）
	if int(s.turn) < int(s.slack.next) or s.dungeons.any(func(d): return due(s, d)):
		return []
	var list: Array = []
	for d in s.dungeons:
		if not d.opened or d.slack.id != "":
			continue
		for who in _staff(s, d):
			for id in HABITS[who]:
				if id != "" and d.slack.keep != id and int(s.slack.told.get(who + ":" + id, -REST)) + REST <= int(s.turn):
					list.append({"d": d.id, "who": who, "id": id})
	# よい工夫は 3回に1回くらい。社員や月で決まり、やり直しても同じ
	var good: bool = Base.hash01(int(s.seed), int(s.turn), 911) < 0.34
	var out: Array = []
	for i in s.dungeons.size():
		for want_good in [good, not good]:
			var here := list.filter(func(c): return c.d == s.dungeons[i].id and KINDS[c.id].good == want_good)
			var from_: int = 0 if here.is_empty() else int(Base.hash01(int(s.seed), int(s.turn), 920 + i) * here.size())
			for k in here.size():
				out.append(here[(from_ + k) % here.size()])
	return out

# 目をつぶった くせが、また話になる月か
static func due(s: Dictionary, d: Dictionary) -> bool:
	return d.slack.id != "" and not KINDS[d.slack.id].good and int(d.slack.due) <= int(s.turn)

# 営業のあと：今月 始めたら、その行が いちばん おかしく見えるか（ほかの行のほうが 大きく動いた月は、見つけようがないので始めない）。
# was＝先月の行、now＝くせのない今月の行
static func clear(id: String, was: Array, now: Array) -> bool:
	if was[0] < MIN_GUESTS or now[0] < MIN_GUESTS or was[2] < 40 or now[2] < 40 or now[0] > was[0] * 1.25 or now[0] < was[0] * 0.8:
		return false
	var row: int = KINDS[id].row
	var after := now.duplicate()
	if id == "nap":
		after[2] = now[2] * (1.0 - NAP_FIRST)
	elif KINDS[id].good:
		if now[row] < 7:
			return false
		after[row] = now[row] * (1.0 - GOOD_FIRST)
	else:
		if now[row] > now[2] * 0.33:
			return false
		after[row] = now[row] + first(now[row], now[2])
	# もともと その行が動いていた月は、くせのせいか分からない
	if id != "nap" and stir(row, was, now) > 0.25:
		return false
	# 悪いくせは ふえて（ヴィータは へって）、よい工夫は へって見えること
	if (after[row] > was[row]) != (not KINDS[id].good and id != "nap"):
		return false
	var mine := stir(row, was, after)
	return mine >= 0.2 and [2, 4, 5, 6].all(func(r): return r == row or stir(r, was, after) < mine * 0.7)
# 行の動きの大きさ（ヴィータは1人あたりで見る。5魔貨より小さな動きは目立たない）
static func stir(row: int, was: Array, now: Array) -> float:
	var w: float = was[row]
	var n: float = now[row]
	if row == 2:
		w *= now[0] / was[0]
	return 0.0 if absf(n - w) < 5 else absf(n - w) / maxf(1.0, maxf(w, n))
# はじめの月に、かならず目につく大きさ
static func first(natural: float, revenue: float) -> float:
	return Base.js_round(maxf(8.0, maxf(natural * 0.9, revenue * START)))

static func begin(s: Dictionary, d: Dictionary, c: Dictionary, rate := 0.0) -> void:
	d.slack.merge({"who": c.who, "id": c.id, "from": s.turn, "due": 0 if KINDS[c.id].good else int(s.turn) + AGAIN, "rate": rate}, true)
	s.slack.told[c.who + ":" + c.id] = s.turn
	_next(s)
static func _next(s: Dictionary) -> void:
	s.slack.next = int(s.turn) + GAP + int(Base.hash01(int(s.seed), int(s.turn), 913) * 2)

# 今月の数字を見せる物を作る。limit＝入れる人数、out＝入れなかった人 [先月, 今月]
static func note(s: Dictionary, d: Dictionary, stage: String, how: String, who: String, id: String, was: Array, now: Array, limit: int, out: Array) -> void:
	s.slack.case = {"stage": stage, "how": how, "d": d.id, "who": who, "id": id, "was": was, "now": now, "cap": limit, "out": out, "month": s.turn}

# 月の報告の「わけ」に出す文（まだ見つけていない月は出さない）
static func reasons(d: Dictionary, spent: Dictionary, fresh: bool) -> Array:
	var out: Array = []
	if d.slack.keep != "":
		var k: Dictionary = KEEP[d.slack.keep]
		var parts: Array = []
		for e in [["want", "来たい人"], ["cap", "入れる人数"], ["vita", "ヴィータ"]]:
			if k[e[0]] != 1.0:
				parts.append("%s%s%d%%" % [e[1], "＋" if k[e[0]] > 1.0 else "−", roundi(absf(k[e[0]] - 1.0) * 100)])
		out.append("%sの やり方を 生かしている（%s）" % [Base.Staff.ROSTER[d.slack.by].name, "・".join(parts)])
	if d.slack.id != "" and not fresh:
		var who: String = Base.Staff.ROSTER[d.slack.who].name
		match d.slack.id:
			"gift": out.append("%sが 宝を 多く 配っている（%d魔貨）" % [who, spent.gift])
			"rough": out.append("%sが 魔物に 無理を させている（%d魔貨）" % [who, spent.rough])
			"spend": out.append("%sが 建物に お金を かけすぎている（%d魔貨）" % [who, spent.spend])
			"nap": out.append("%sが 目をはなして、ヴィータを とりそこねている" % who)
			"guard": out.append("%sの工夫で、宝の 持ち出しが 減った" % who)
			"care": out.append("%sの工夫で、やられる魔物が 減った" % who)
			"tidy": out.append("%sの工夫で、維持費が 減った" % who)
	return out

# ===== えらぶ =====
static func shop(s: Dictionary):
	var c = s.slack.case
	if c == null:
		return null
	for d in s.dungeons:
		if d.id == c.d:
			return d
	return null
# いま見せられるか（ダンジョンや社員が なくなっていたら、話はなかったことにする）
static func ready(s: Dictionary) -> bool:
	if s.slack.case == null or s.settlement != null:
		return false
	if s.slack.case.stage == "wait":
		return false
	var d = shop(s)
	if d == null or not _staff(s, d).has(s.slack.case.who) or s.slack.case.stage != "result" and d.slack.id != s.slack.case.id:
		s.slack.case = null
		return false
	return true
static func fixCost(s: Dictionary) -> int:
	return int(Base.js_round(FIX_BASE + FIX_RATE * float(s.slack.case.now[2])))
# how：fix 直す・leave 目をつぶる・keep 生かす・ok（よい工夫・答え合わせを見おわった）
static func choose(s: Dictionary, how: String) -> Dictionary:
	var c = s.slack.case
	var d = shop(s)
	if c == null or d == null or c.stage == "wait":
		return {"ok": false, "message": ""}
	if c.stage == "result" or KINDS[c.id].good:
		if how != "ok":
			return {"ok": false, "message": ""}
		s.slack.case = null
		return {"ok": true, "message": ""}
	if not ["fix", "leave", "keep"].has(how):
		return {"ok": false, "message": ""}
	if how == "fix":
		var cost := fixCost(s)
		if s.maka < cost:
			return {"ok": false, "message": "お金が 足りません。"}
		s.maka -= cost
		s.cumulativeProfit -= cost
	if how == "leave":
		d.slack.due = int(s.turn) + AGAIN
	else:
		if how == "keep":
			d.slack.merge({"keep": c.id, "by": c.who}, true)
		d.slack.merge({"who": "", "id": "", "from": 0, "due": 0, "rate": 0.0}, true)
	_next(s)
	# つぎの月の答え合わせに使う（case は、つぎの月末に note で作り直す）
	c.stage = "wait"
	c.how = how
	return {"ok": true, "message": ""}
static func waiting(s: Dictionary):  # えらんだ物の、答え合わせ待ち（plan で case を消す前に取り出す）
	var c = s.slack.case
	return c if c != null and c.stage == "wait" else null

# ===== セーブの確かめ =====
static func _n(v) -> bool:
	return typeof(v) in [TYPE_INT, TYPE_FLOAT] and is_finite(float(v))
static func validShop(s: Dictionary, d) -> bool:
	var q = d.get("slack")
	if not (q is Dictionary) or q.size() != 7 or not _n(q.get("rate")) or q.rate < 0 or q.rate > 1 or not ["who", "id", "keep", "by"].all(func(k): return q.get(k) is String) or not ["from", "due"].all(func(k): return Base.is_int(q.get(k)) and q[k] >= 0):
		return false
	if q.from > s.turn or (q.id == "") != (q.who == "") or (q.keep == "") != (q.by == ""):
		return false
	return (q.id == "" or KINDS.has(q.id) and HABITS.has(q.who)) and (q.keep == "" or KEEP.has(q.keep) and HABITS.has(q.by))
static func valid(s: Dictionary) -> bool:
	var q = s.get("slack")
	if not (q is Dictionary) or q.size() != 3 or not Base.is_int(q.get("next")) or q.next < 0 or q.next > s.turn + 100 or not (q.get("told") is Dictionary):
		return false
	for k in q.told:
		var p: PackedStringArray = str(k).split(":")
		if p.size() != 2 or not HABITS.has(p[0]) or not HABITS[p[0]].has(p[1]) or not Base.is_int(q.told[k]) or q.told[k] < 0 or q.told[k] > s.turn:
			return false
	if not s.dungeons.all(func(d): return validShop(s, d)):
		return false
	var c = q.get("case")
	if c == null:
		return q.has("case")
	if not (c is Dictionary) or c.size() != 10 or not ["find", "again", "result", "wait"].has(c.get("stage")) or not ["", "fix", "leave", "keep"].has(c.get("how")) or not (c.get("d") is String):
		return false
	if not KINDS.has(c.get("id")) or not HABITS.has(c.get("who")) or not Base.is_int(c.get("cap")) or not Base.is_int(c.get("month")) or c.month < 1 or c.month > s.turn:
		return false
	return c.get("was") is Array and c.get("now") is Array and c.get("out") is Array and c.was.size() == ROWS.size() and c.now.size() == ROWS.size() and c.out.size() == 2 and (c.was + c.now + c.out).all(func(v): return _n(v))
