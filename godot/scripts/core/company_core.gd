extends "res://scripts/core/company_works.gd"
# company-core.js の書き写し（DOMなし・経営の判断）。関数名・状態のキー・文言は JS とそろえる。
# 状態は JS と同じ形の Dictionary（セーブの JSON をそのまま読める形）。
# 大きくなったので6つのファイルに分けた（2026-12-18）。いちばん上の段がこのファイルで、ほかのファイルは Core = preload("…/company_core.gd") だけを使う。
#   company_base.gd（表の名前・小さな道具）→ company_rooms.gd（大きさ・パーツ・方眼紙・形の評価）
#   → company_staff.gd（社員・部署・資格）→ company_economy.gd（ヴィータ・相場・流行り・ネームド・口コミ・宝・製作）
#   → company_growth.gd（広げる・称号・ライバル・満足度・噂・チャレンジ・M&A）→ company_core.gd（新しい会社・帳簿・セーブの検証）
# 上の段の関数を下の段から呼ぶとエラーになるので、新しい関数は それを使う段か、それより上の段に置く。

static func newCompany(s: Dictionary) -> Dictionary:
	s.people = []
	s.people.append(makePerson(s, {"name": "ポヨン", "race": "大スライム", "likes": "boss"}))
	s.hired = {"turn": 0, "taken": [], "posted": 0}
	s.lord = {"power": 0, "rank": 0, "celebrated": 0}
	s.scenarioId = "starter"
	s.scenarioProfitStart = 0
	s.vita = 0
	s.saleDraft = {}
	s.introSeen = false
	s.talksSeen = []
	s.talkLog = {"turn": 0, "ids": []}
	s.unlocks = {"start": 1}
	s.crafted = []
	s.forge = emptyForge()
	s.depts = emptyDepts()
	s.general = []
	s.remodeled = false
	s.surveyMonth = 0
	s.incognitoMonth = 0
	s.named = emptyNamed()
	s.townShop = emptyTownShop()
	s.gold = 0
	s.fx = emptyFx()
	s.castle = 0
	s.throne = null
	s.exam = null
	s.copycats = []
	s.trip = null
	s.tripLast = null
	s.finds = []
	s.towns = {}
	s.townNews = []
	s.works = emptyWorks()
	return s

# ===================================================================
# ===== ここから：帳簿（決算） =====
# ===================================================================
static func _garrison_value(m, price: Callable) -> float:
	var n := 0.0
	if m is Dictionary:
		for k in m:
			n += price.call(k) * m[k]
	return n

# 持ち物のねうち。price(key)：魔物1匹の仕入れのねだん（monsterCost）
static func balanceSheet(s: Dictionary, price: Callable) -> Dictionary:
	# ヴィータの在庫は、ふつうの月のねだん（VITA.base）でかぞえる（月の相場とのちがいは、売った月の為替差損益）
	var souls: float = float(s.get("vita", 0)) * VITA.base
	var monsters := _garrison_value(s.get("monsters"), price)
	var chest := 0.0
	for d in s.dungeons:
		monsters += _garrison_value(d.get("garrison"), price)
		chest += chestCost(d.get("chest"))
	# 街の店の棚の回収品も商品
	var shop = s.get("townShop")
	if shop is Dictionary:
		chest += float(shop.get("stock", 0))
	var buildings := 0.0
	var b = s.get("books")
	if b is Dictionary and b.get("buildings") is Dictionary:
		for k in b.buildings:
			buildings += b.buildings[k]
	buildings += workAssets(s)
	var a := {"cash": s.maka, "gold": float(s.get("gold", 0)), "souls": souls, "material": s.material, "monsters": monsters, "chest": chest, "buildings": buildings, "subs": subsidiaryValue(s)}
	var assets := 0.0
	for k in a:
		assets += a[k]
	var equity: float = assets - s.debt
	a.merge({"assets": assets, "debt": s.debt, "liabilities": s.debt, "equity": equity, "capital": b.capital if truthy(b) else equity, "retained": equity - b.capital if truthy(b) else 0.0})
	return a

const Rating = preload("res://scripts/core/company_rating.gd")
const Quiz = preload("res://scripts/core/company_quiz.gd")
const BS_KEYS := ["cash", "gold", "souls", "material", "monsters", "chest", "buildings", "subs", "assets", "debt", "equity", "capital", "retained"]
static func bsSnapshot(bs: Dictionary) -> Dictionary:
	var o := {}
	for k in BS_KEYS:
		o[k] = bs.get(k)
	return o

static func newBooks(s: Dictionary, price: Callable) -> Dictionary:
	var turn = s.get("turn")
	var b := {"capital": 0, "from": turn if truthy(turn) else 1, "year": 1, "pl": {}, "cf": {}, "buys": {}, "absorb": 0, "invest": 0, "buildings": {}, "open": null, "cashOpen": 0, "reports": [], "policy": null, "checks": 0, "checked": 0, "mark": null, "monthly": null}
	s.books = b
	b.capital = balanceSheet(s, price).equity
	b.open = bsSnapshot(balanceSheet(s, price))
	b.cashOpen = s.maka
	markMonth(s, price)
	return b

static func bookSnap(s: Dictionary, price: Callable) -> Dictionary:
	var bs := balanceSheet(s, price)
	return {"equity": bs.equity, "cash": s.maka, "debt": s.debt}

static func _add(o: Dictionary, k: String, v: float) -> void:
	if absf(v) > 1e-9:
		o[k] = or0(o.get(k)) + v

static func postBooks(s: Dictionary, account, before: Dictionary, after: Dictionary) -> void:
	var b = s.get("books")
	var acc = bookAccounts.get(account)
	if not truthy(b) or acc == null:
		return
	var d_eq: float = after.equity - before.equity
	var d_cash: float = after.cash - before.cash
	var d_debt: float = after.debt - before.debt
	if account == "absorb":
		b.absorb += -d_eq
	else:
		_add(b.pl, account if acc.pl != null else "monsterDeal" if account == "monsterBuy" else "other", d_eq)
	_add(b.cf, account, d_cash - d_debt)
	_add(b.cf, "borrow", d_debt)

static func bookMonsterBuy(s: Dictionary, key, cash) -> void:
	var b = s.get("books")
	var id: String = js_str(key).split(":lv")[0]
	if not truthy(b) or not (typeof(cash) in [TYPE_INT, TYPE_FLOAT] and cash > 0) or not re_test("^[a-z]{1,20}$", id):
		return
	b.buys[id] = or0(b.buys.get(id)) + cash

static func depreciate(s: Dictionary) -> float:
	var b: Dictionary = s.books
	var total := 0.0
	for id in b.buildings.keys():
		var v: float = b.buildings[id]
		var d := minf(v, maxf(0, js_round(v * DEPRECIATION * 100) / 100))
		b.buildings[id] = v - d
		total += d
	if total:
		b.pl.depreciation = or0(b.pl.get("depreciation")) - total
	return total

static func bookStatements(open: Dictionary, close: Dictionary, pl: Dictionary, cf: Dictionary, absorb, cashOpen, cashClose) -> Dictionary:
	var lines := {}
	for k in pl:
		if k != "other":
			lines[k] = js_round(pl[k])
	var net: float = js_round(close.equity) - js_round(open.equity) + js_round(absorb)
	var sum_lines := 0.0
	for k in lines:
		sum_lines += lines[k]
	lines.other = net - sum_lines
	if not lines.other:
		lines.erase("other")
	var sum := func(sec):
		var n := 0.0
		for k in lines:
			if bookAccounts[k].pl == sec:
				n += lines[k]
		return n
	var sales: float = sum.call("sales")
	var cost: float = sum.call("cost")
	var gross := sales + cost
	var sga: float = sum.call("sga")
	var operating := gross + sga
	var other: float = sum.call("other")
	var cfl := {}
	for k in cf:
		if k != "borrow":
			cfl[k] = js_round(cf[k])
	var borrow := js_round(or0(cf.get("borrow")))
	var cash_change: float = cashClose - cashOpen
	var cf_sum := func(sec):
		var n := 0.0
		for k in cfl:
			if bookAccounts[k].cf == sec:
				n += cfl[k]
		return n
	var op: float = cf_sum.call("op")
	var inv: float = cf_sum.call("inv")
	var diff := cash_change - (op + inv + borrow)
	if diff:
		cfl.settle = or0(cfl.get("settle")) + diff
		op += diff
	for k in cfl.keys():
		if not cfl[k]:
			cfl.erase(k)
	return {"pl": {"lines": lines, "sales": sales, "cost": cost, "gross": gross, "sga": sga, "operating": operating, "other": other, "net": net}, "cf": {"lines": cfl, "op": op, "inv": inv, "fin": borrow, "change": cash_change, "open": cashOpen, "close": cashClose}, "absorb": js_round(absorb)}

static func closeBooks(s: Dictionary, month, price: Callable) -> Dictionary:
	var b: Dictionary = s.books
	var close := bsSnapshot(balanceSheet(s, price))
	var st := bookStatements(b.open, close, b.pl, b.cf, b.absorb, b.cashOpen, s.maka)
	var report := {"year": b.year, "from": b.from, "to": month, "open": b.open, "close": close, "invest": js_round(b.invest), "buys": b.buys.duplicate(), "policy": b.policy, "checks": b.checks}
	report.merge(st)
	b.reports.append(report)
	if b.reports.size() > 4:
		b.reports.pop_front()
	b.year += 1
	b.from = month + 1
	b.pl = {}
	b.cf = {}
	b.buys = {}
	b.absorb = 0
	b.invest = 0
	b.open = close
	b.cashOpen = s.maka
	b.policy = null
	b.checks = 0
	return report

# 来年の方針をえらべるか：決算のあと3か月まで、1つだけ
static func policyOpen(s: Dictionary) -> bool:
	var b: Dictionary = s.books
	return not truthy(s.outcome) and b.policy == null and b.reports.size() > 0 and int(s.turn) - int(b.from) < 3 and Rating.rate(b.reports[-1]) != null

static func setPolicy(s: Dictionary, id) -> Dictionary:
	if not policyOpen(s) or not Rating.POLICY_IDS.has(id):
		return {"ok": false, "message": "いまは方針を決められません。"}
	s.books.policy = {"id": id, "goal": Rating.policyGoal(id, s.books.reports[-1])}
	return {"ok": true, "message": "今年の方針を「%s」に決めました。" % Rating.POLICIES[id].name}

# ===== 1か月ぶんの帳簿（ミルカの帳簿チェックの問題のもと） =====
# mark：月のはじめの控え。monthly：終わった月のまとめ（net − cash は、parts の合計と同じになる）
static func markMonth(s: Dictionary, price: Callable) -> void:
	var b: Dictionary = s.books
	b.mark = {"bs": bsSnapshot(balanceSheet(s, price)), "pl": b.pl.duplicate(), "absorb": b.absorb}

static func closeMonthBooks(s: Dictionary, month: int, price: Callable) -> void:
	var b: Dictionary = s.books
	if b.mark == null:
		b.monthly = null
		return
	var a: Dictionary = b.mark.bs
	var z := bsSnapshot(balanceSheet(s, price))
	var lines := {}
	for k in b.pl:
		var v := js_round(float(b.pl[k]) - or0(b.mark.pl.get(k)))
		if v:
			lines[k] = v
	var up := func(k: String) -> float: return float(z[k]) - float(a[k])
	var absorbed: float = float(b.absorb) - float(b.mark.absorb)
	b.monthly = {"turn": month, "lines": lines, "net": js_round(up.call("equity") + absorbed), "cash": js_round(up.call("cash")), "parts": {
		"souls": js_round(up.call("souls")), "stock": js_round(up.call("monsters") + up.call("chest")), "build": js_round(up.call("material") + up.call("buildings")),
		"gold": js_round(up.call("gold")), "subs": js_round(up.call("subs")), "debt": js_round(-up.call("debt")), "absorb": js_round(absorbed)}}

const MONTH_PARTS := ["souls", "stock", "build", "gold", "subs", "debt", "absorb"]
static func _validMonthBooks(b: Dictionary) -> bool:
	if not is_int(b.get("checks")) or b.checks < 0 or b.checks > BOOK_YEAR or not is_int(b.get("checked")) or b.checked < 0 or not Rating.validPolicy(b.get("policy")) or not b.has("policy") or not b.has("mark") or not b.has("monthly"):
		return false
	var known := func(k): return bookAccounts.has(k)
	if b.mark != null and (not (b.mark is Dictionary) or not _snap(b.mark.get("bs")) or not _map(b.mark.get("pl"), known) or not _num(b.mark.get("absorb"))):
		return false
	if b.monthly == null:
		return true
	var m = b.monthly
	return m is Dictionary and is_int(m.get("turn")) and m.turn >= 1 and _map(m.get("lines"), known) and _num(m.get("net")) and _num(m.get("cash")) and _map(m.get("parts"), func(k): return MONTH_PARTS.has(k)) and m.parts.size() == MONTH_PARTS.size()

# ミルカの帳簿チェックに答える（終わった月ごとに1回）。まちがえても、へる物はない
static func answerCheck(s: Dictionary, pick: int) -> Dictionary:
	var q = Quiz.make(s) if Quiz.ready(s) else null
	if q == null or pick < 0 or pick >= q.options.size():
		return {"ok": false, "right": false, "message": ""}
	var right: bool = pick == q.right
	s.books.checked = s.books.monthly.turn
	if right:
		s.books.checks = mini(BOOK_YEAR, s.books.checks + 1)
	return {"ok": true, "right": right, "message": ""}

# いまの期の途中の決算書（まだ締めない）
static func interimReport(s: Dictionary, price: Callable) -> Dictionary:
	var b: Dictionary = s.books
	var snap := bsSnapshot(balanceSheet(s, price))
	var r := {"year": b.year, "from": b.from, "to": maxi(int(b.from), int(s.turn) - 1), "open": b.open, "close": snap, "invest": js_round(b.invest), "buys": b.buys.duplicate(), "policy": b.policy, "checks": b.checks, "interim": true}
	r.merge(bookStatements(b.open, snap, b.pl, b.cf, b.absorb, b.cashOpen, s.maka))
	return r

# 決算まで あと何か月か（決算の月は0）
static func monthsToClose(turn: int) -> int:
	return (BOOK_YEAR - turn % BOOK_YEAR) % BOOK_YEAR

static func closingMonth(s: Dictionary, month) -> bool:
	return int(month) % BOOK_YEAR == 0 or month == LIMIT_MONTHS

static func _num(v) -> bool:
	return _finite(v) and absf(v) <= 1e9

static func _map(o, keys: Callable) -> bool:
	if not (o is Dictionary):
		return false
	for k in o:
		if (keys.is_valid() and not keys.call(k)) or not _num(o[k]):
			return false
	return true

static func _snap(o) -> bool:
	if not (o is Dictionary):
		return false
	for k in BS_KEYS:
		if not _num(o.get(k)):
			return false
	return true

static func validBooks(b) -> bool:
	if not (b is Dictionary) or not _num(b.get("capital")) or not is_int(b.get("from")) or b.from < 1 or not is_int(b.get("year")) or b.year < 1 or not _num(b.get("absorb")) or not _num(b.get("invest")) or not _num(b.get("cashOpen")):
		return false
	var low := func(k): return re_test("^[a-z]{1,20}$", k)
	if not _map(b.get("pl"), func(k): return bookAccounts.has(k)) or not _map(b.get("cf"), func(k): return k == "borrow" or bookAccounts.has(k)) or not _map(b.get("buys"), low):
		return false
	for k in b.buys:
		if not (b.buys[k] > 0):
			return false
	if not _map(b.get("buildings"), func(k): return re_test("^[\\w-]{1,40}$", k)):
		return false
	for k in b.buildings:
		if not (b.buildings[k] >= 0):
			return false
	if not _snap(b.get("open")) or not _validMonthBooks(b):
		return false
	if not (b.get("reports") is Array) or b.reports.size() > 4:
		return false
	for r in b.reports:
		if not (r is Dictionary) or not _map(r.get("buys"), low) or not is_int(r.get("year")) or not is_int(r.get("from")) or not is_int(r.get("to")) or r.from > r.to or not _snap(r.get("open")) or not _snap(r.get("close")) or not _num(r.get("absorb")) or not _num(r.get("invest")) or not r.has("policy") or not Rating.validPolicy(r.policy) or not is_int(r.get("checks")) or r.checks < 0 or r.checks > BOOK_YEAR:
			return false
		if not (r.get("pl") is Dictionary) or not _map(r.pl.get("lines"), func(k): return bookAccounts.has(k)):
			return false
		for k in ["sales", "cost", "gross", "sga", "operating", "other", "net"]:
			if not _num(r.pl.get(k)):
				return false
		if not (r.get("cf") is Dictionary) or not _map(r.cf.get("lines"), func(k): return bookAccounts.has(k)):
			return false
		for k in ["op", "inv", "fin", "change", "open", "close"]:
			if not _num(r.cf.get(k)):
				return false
	return true

# ===================================================================
# ===== 検証（セーブを読むとき。全項目が必須） =====
# ===================================================================
static func validUnlocks(u) -> bool:
	if not (u is Dictionary) or u.get("start") != 1:
		return false
	for k in u:
		if not PART_STEPS.any(func(p): return p.id == k) or not is_int(u[k]) or u[k] < 1 or u[k] > 10000:
			return false
	return true

static func _n(v) -> bool:
	return is_int(v) and v >= 0 and v <= 1e9

static func _id(v) -> bool:
	return v == null or v is String

static func validPersonExtras(p: Dictionary, turn) -> bool:
	if not (p.get("who") is String) or p.who != "" and (not ROSTER.has(p.who) or ROSTER[p.who].race != p.get("race")):
		return false
	var st = p.get("stats")
	if not (st is Dictionary) or st.size() != STAT_IDS.size():
		return false
	for k in STAT_IDS:
		if not is_int(st.get(k)) or st[k] < 1 or st[k] > 10:
			return false
	var lic = p.get("licenses")
	if not (lic is Array) or not _unique(lic):
		return false
	for id in lic:
		if not LICENSE_IDS.has(id):
			return false
	if not (p.get("path") is String) or not is_int(p.get("storyTurn")) or p.storyTurn < 0 or p.storyTurn > (turn if is_int(turn) else 1e9):
		return false
	if not validGrowth(p, turn) or p.path != "" and pathInfo(p).is_empty():
		return false
	return is_int(p.get("examTurn")) and p.examTurn >= 0 and p.examTurn <= (turn if is_int(turn) else 1e9) and LIKE_IDS.has(p.get("likes"))

static func _unique(a: Array) -> bool:
	var seen := {}
	for v in a:
		var k = js_str(v) if typeof(v) in [TYPE_INT, TYPE_FLOAT] else v
		if seen.has(k):
			return false
		seen[k] = true
	return true

static func _valid_dungeon(d) -> bool:
	if not (d is Dictionary) or not dungeonSizes.has(js_str(d.get("size"))) or not dungeonKinds.has(d.get("kind")) or not validRocks(d):
		return false
	if d.kind == "ruin":
		if not (d.get("ruinId") is String) or not re_test("^ruin-\\d+$", d.ruinId):
			return false
	elif d.get("ruinId") != null or not d.has("ruinId"):
		return false
	if not validRooms(d.get("rooms")) or not insideArea(d) or not validChest(d.get("chest")) or not (d.get("entranceWide") is bool) or not (d.get("opened") is bool):
		return false
	if not _finite(d.get("awareness")) or d.awareness < 0 or d.awareness > 100:
		return false
	if d.has("rumorMonth") and not _n(d.rumorMonth):
		return false
	for r in ROLES:
		if not d.has(r + "Id") or not _id(d[r + "Id"]):
			return false
	return validInn(d) and TONIC_STATES.has(d.get("tonic")) and _n(d.get("investedMaterials"))

static func valid(s: Dictionary) -> bool:
	if not scenarios.has(s.get("scenarioId")) or not _finite(s.get("scenarioProfitStart")) or not validVita(s.get("vita")) or not _n(s.get("nextId")):
		return false
	var l = s.get("lord")
	if not (l is Dictionary and _n(l.get("power")) and is_int(l.get("rank")) and l.rank >= 0 and l.rank < ranks.size() and is_int(l.get("celebrated")) and l.celebrated >= 0 and l.celebrated <= l.rank):
		return false
	var t = s.get("talksSeen")
	if not (s.get("introSeen") is bool) or not (t is Array) or t.size() > 400 or not _unique(t):
		return false
	for x in t:
		if not (x is String) or not re_test("^[A-Za-z]{1,24}$", x):
			return false
	# その月に見た会話（1か月に2場面まで。story.gd の TALKS_A_MONTH）
	var tl = s.get("talkLog")
	if not (tl is Dictionary) or not is_int(tl.get("turn")) or tl.turn < 0 or tl.turn > s.turn or not (tl.get("ids") is Array) or tl.ids.size() > 60 or not tl.ids.all(func(x): return t.has(x)):
		return false
	if not (s.get("remodeled") is bool) or not is_int(s.get("surveyMonth")) or s.surveyMonth < 0 or s.surveyMonth > s.turn or not is_int(s.get("incognitoMonth")) or s.incognitoMonth < 0 or s.incognitoMonth > s.turn or not validUnlocks(s.get("unlocks")) or not validForge(s.get("forge")):
		return false
	if not (s.get("dungeons") is Array) or not validNamed(s) or not validTownShop(s.get("townShop")) or not is_int(s.get("gold")) or s.gold < 0 or s.gold > 1000000000 or not validFx(s) or not validCastle(s) or not validThrone(s) or not validExam(s) or not validCopycats(s):
		return false
	var c = s.get("crafted")
	if not (c is Array) or c.size() > 8 or not _unique(c) or not c.all(func(id): return craftItem(id) != null) or not (s.get("saleDraft") is Dictionary):
		return false
	var h = s.get("hired")
	# posted：募集を出した月（0＝出していない）。応募者が来るのは その次の月
	if not (h is Dictionary) or h.size() != 3 or not is_int(h.get("posted")) or h.posted < 0 or h.posted > s.turn or not is_int(h.get("turn")) or h.turn < 0 or h.turn > s.turn or not (h.get("taken") is Array) or h.taken.size() > CANDIDATE_COUNT or not _unique(h.taken) or not h.taken.all(func(id): return ROSTER.has(id)):
		return false
	if not _unique(s.people.map(func(p): return p.get("who")).filter(func(w): return w is String and w != "")):
		return false
	if not (s.get("dungeons") is Array) or not (s.get("mines") is Array) or not (s.get("farms") is Array) or s.farms.size() > FARM.max or not (s.get("pharmacies") is Array) or s.pharmacies.size() > PHARMACY.max:
		return false
	if not s.dungeons.all(func(d): return _valid_dungeon(d)):
		return false
	if not (s.mines + s.farms + s.pharmacies).all(func(m): return _n(m.get("investedMaterials"))):
		return false
	var people = s.get("people")
	if not (people is Array) or people.size() > 500:
		return false
	for p in people:
		if not (p.get("id") is String) or not re_test("^person-\\d+$", p.id) or not (p.get("name") is String) or p.name.length() > 50 or re_test("[<>\"&]", p.name) or not (p.get("race") is String) or re_test("[<>\"&]", p.race):
			return false
		if not (_n(p.get("level")) and p.level >= 1 and _n(p.get("xp")) and _n(p.get("injury")) and _n(p.get("absence")) and _n(p.get("wage")) and validPersonExtras(p, s.turn)):
			return false
	var ids := {}
	for p in people:
		ids[p.id] = true
	if ids.size() != people.size():
		return false
	var maou: int = s.dungeons.filter(is_maou).size()
	if maou > 1 or maou and s.castle < MAOU_CASTLE:
		return false
	var used := {}
	for d in s.dungeons:
		for r in ROLES:
			var v = d[r + "Id"]
			if v != null:
				if not (ids.has(v) or r == "boss" and v is String and v == LORD_ID and s.throne != null) or used.has(v):
					return false
				used[v] = true
	var depts = s.get("depts")
	if not (depts is Dictionary) or depts.size() != DEPT_IDS.size():
		return false
	for k in DEPT_IDS:
		if not depts.has(k):
			return false
		var v = depts[k]
		if v != null:
			if not ids.has(v) or used.has(v):
				return false
			used[v] = true
	var g = s.get("general")
	if not (g is Array) or g.size() > GENERAL_SEATS or (g.size() and not generalOpen(s)):
		return false
	for v in g:
		if not (v is String) or not ids.has(v) or used.has(v):
			return false
		used[v] = true
	if not validTrip(s) or not validTowns(s) or not validWorks(s):
		return false
	return true
