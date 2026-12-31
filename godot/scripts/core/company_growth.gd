extends "res://scripts/core/company_economy.gd"
# 経営の判断（5段目）：ダンジョンを広げる・動かす・こわす・称号・ライバル・今月のお題・満足度・知名度・噂・チャレンジと成績・M&A。

# ----- ダンジョンを広げる・動かす・こわす -----
static func expand(s: Dictionary, id, size) -> Dictionary:
	var d = find_dungeon(s, id)
	var limit := maxScale(s)
	var cost = expansionQuote(d, size, limit) if d != null else null
	if locked(s) or d == null or cost == null or s.material < cost:
		return {"ok": false, "message": "総務部の迷宮建築士と、必要な素材を 確認してください。"}
	s.material -= cost
	d.investedMaterials += cost
	var old_size = d.size
	d.size = size
	if dungeonKinds[d.kind].get("rocks", false):
		var all: Array = d.rocks.duplicate()
		all.append_array(makeRocks(d, old_size))
		for f in range(1, floorsOf(d)):
			all.append_array(makeRocks(d, old_size, f).filter(func(i): return d.rooms[i] == ""))
		all.sort_custom(func(a, b): return a < b)
		d.rocks = all
	var info := size_info(size)
	return {"ok": true, "message": "%sを%s（%s×%sマス）に広げました。中の形・社員・魔物・宝は そのままです。" % [d.name, info.name, js_str(info.cells), js_str(info.cells)]}

static func _finite(v) -> bool:
	return typeof(v) in [TYPE_INT, TYPE_FLOAT] and is_finite(v)

# 移転先の広さの上限（game_core.gd の WORLD_W・WORLD_H と同じ。世界を広げたら合わせる）
const RELOCATE_W := 5600
const RELOCATE_H := 3600

static func relocate(s: Dictionary, id, location: Dictionary) -> Dictionary:
	var d = find_dungeon(s, id)
	if d != null and d.kind == "ruin":
		return {"ok": false, "message": "廃墟は動かせません。"}
	if locked(s) or d == null or not truthy(location.get("reachable")) or truthy(location.get("blocked")) or not _finite(location.get("x")) or not _finite(location.get("y")) or location.x < 0 or location.x > RELOCATE_W or location.y < 0 or location.y > RELOCATE_H or not ["plains", "forest", "mountain", "swamp", "coast"].has(location.get("terrain")):
		return {"ok": false, "message": "街から道がつながる、他の施設から 離れた陸地を 選ぼう。"}
	var cost = relocationQuote(d, location.terrain)
	if s.material < cost:
		return {"ok": false, "message": "移転には 素材%sが必要です。" % js_str(cost)}
	s.material -= cost
	d.x = location.x
	d.y = location.y
	d.terrain = location.terrain
	d.investedMaterials += cost
	d.threat = 0
	var g: Dictionary = d.get("garrison", {})
	var total := 0.0
	for k in g:
		total += g[k]
	var overflow := maxf(0, total - capacity(d))
	for key in g:
		var returned := minf(g[key], overflow)
		g[key] -= returned
		s.monsters[key] = or0(s.monsters.get(key)) + returned
		overflow -= returned
	return {"ok": true, "message": "%sを移転しました。社員・宝を引き継ぎ、入りきらない 魔物は手持ちへ 戻りました。" % d.name}

static func demolitionQuote(d: Dictionary) -> float:
	return floor(or0(d.get("investedMaterials")) / 2) + (chestCost(d.chest) if truthy(d.get("chest")) else 0.0)

static func demolish(s: Dictionary, id, type) -> Dictionary:
	var list: Array = s.mines if type == "mine" else s.farms if type == "farm" else s.pharmacies if type == "pharmacy" else s.dungeons
	var index := -1
	for i in list.size():
		if list[i].id == id:
			index = i
			break
	if locked(s) or index < 0:
		return {"ok": false, "message": "今は解体できません。"}
	var d: Dictionary = list[index]
	var refund := demolitionQuote(d)
	if not ["mine", "farm", "pharmacy"].has(type):
		var g: Dictionary = d.get("garrison", {})
		for key in g:
			s.monsters[key] = or0(s.monsters.get(key)) + g[key]
	list.remove_at(index)
	s.material += refund
	return {"ok": true, "message": "%sを解体。素材%sを回収し%sました。" % [d.name, js_str(refund), "" if ["mine", "farm", "pharmacy"].has(type) else "、社員と魔物は戻り"]}

# ----- 称号・ライバル・今月のお題 -----
const THEME_ORDER := ["usual", "treasure", "fighter", "explorer", "usual"]
# テスターでえらんだお題（""＝ゲームと同じ。テスターの中だけ）
static var testerTheme := ""

static func monthTheme(s: Dictionary, turn = null) -> Dictionary:
	if testerTheme != "":
		var t := {"id": testerTheme}
		t.merge(MONTH_THEMES[testerTheme])
		return t
	if turn == null:
		turn = s.get("turn")
	var id: String = "usual" if turn <= 2 else THEME_ORDER[hashText("theme|%s|%s" % [js_str(s.get("seed")), js_str(turn)]) % THEME_ORDER.size()]
	var out := {"id": id}
	out.merge(MONTH_THEMES[id])
	return out

static func _dist(ax, ay, bx, by) -> float:
	var dx := float(ax) - float(bx)
	var dy := float(ay) - float(by)
	return JsMath.js_hypot(dx, dy)

const RIVAL_RANK_MAX := 8  # ゾルガは「魔王候補」で止まる
static func rival(s: Dictionary) -> Dictionary:
	var turn = s.get("turn")
	var t := maxf(0, (or0(turn) if truthy(turn) else 1.0) - 1)
	var k := 3.4 + (hashText("rival|%s" % js_str(s.get("seed"))) % 1000) / 1000.0 * 0.5
	var power := js_round(k * JsMath.js_pow_pos(t, 1.45) * 10.0)  # ヴィータ1つ＝魔力1（v41で魔力の目盛りを10倍にした）
	var rank := 0
	for i in RIVAL_RANK_MAX + 1:  # 魔王になれるのは主人公だけ（ユーザーの決定 2026-12-25）
		if power >= ranks[i].power:
			rank = i
	var tier := (rank + 1) / 2  # 称号2つで1段（ねぐらの数と、客の取り合いの強さ）
	var m = s.get("map")
	# ゾルガのねぐらは最初の土地の街のそばだけ（外の土地が開いても動かない）
	var cities: Array = (m.get("cities", []) if m is Dictionary else []).filter(func(c): return not truthy(c.get("outer")))
	var key := func(c): return hashText("%s|%s" % [js_str(s.get("seed")), js_str(c.id)])
	cities.sort_custom(func(a, b): return key.call(a) < key.call(b))
	cities = cities.slice(0, mini(4, 1 + tier))
	return {"name": RIVAL.name, "power": power, "rank": rank, "rankName": ranks[rank].name, "mood": RIVAL.mood[tier], "lairs": cities.map(func(c): return {"id": c.id, "city": c.name, "x": c.x, "y": c.y})}

static func rivalLair(s: Dictionary, d: Dictionary):
	for l in rival(s).lairs:
		if _dist(l.x, l.y, d.x, d.y) < RIVAL.range:
			return l
	return null

static func rivalFactor(s: Dictionary, d: Dictionary) -> float:
	var r := rival(s)
	if rivalLair(s, d) == null:
		return 1
	var last = d.get("last")
	if not (last is Dictionary) or not truthy(last.get("visitors")) or not _finite(last.get("satisfaction")):
		return RIVAL.fresh
	return RIVAL.win if last.satisfaction >= r.mood else RIVAL.lose

static func rankPowerFactor(s: Dictionary) -> float:
	return 1 + 0.06 * lordStep(s)

# ヴィータを取り込む：1ヴィータで魔力が1上がる（称号は、取り込んだヴィータの合計＝魔力で上がる）
static func absorbVita(s: Dictionary, count) -> Dictionary:
	if truthy(s.get("outcome")) or not is_int(count) or count < 1 or count > int(s.get("vita", 0)):
		return {"ok": false, "message": "取り込む量を確かめよう。"}
	s.vita -= count
	_sale_zero(s)
	s.lord.power += count
	var before = s.lord.rank
	updateRank(s)
	return {"ok": true, "power": count, "rankUp": s.lord.rank > before, "message": "ヴィータを%s取り込み、魔力が%s上がった。" % [js_str(count), js_str(count)]}

# ----- 満足度・知名度・噂 -----
# 客の帰し方の点（改善指示1-2：死亡率1割前後が満点。安全すぎても、倒しすぎても下がる）
const curve := [[0, 30], [0.05, 80], [0.08, 100], [0.18, 100], [0.3, 70], [0.5, 25], [0.8, 0]]
const DROP_BASE_RATE := 0.39  # 落とし物はサブの収入（ユーザー指示 2026-12-23：メインはヴィータの回収）。前は0.60
static func escapeDrop(escaped, level) -> float:
	return maxf(0, floor(or0(escaped))) * (1 + floor(maxf(0, or0(level)) / 6)) * DROP_BASE_RATE

# 逃げた冒険者の落とし物（改善指示1-2）：だれでも少し落とし、本気で襲われてピンチで逃げた人は、
# あわてて剣や防具・お金まで落としていく（PINCH_DROP＋Lv/3）。倒せばヴィータが多い、逃がしても落とし物、のちがい
const PINCH_DROP := 1
const PINCH_RATE := 0.65  # ピンチの上乗せも、同じ割合でへらす
# calm：あぶなくなる前に自分で引き返した人（ピンチに数えるが、あわてないので落とし物は ふつうの人と同じ）
static func escapeDrops(counts: Dictionary, level, calm := 0) -> float:
	var escaped := 0
	for k in ["satisfied", "pinch", "stressed", "bored"]:
		escaped += int(or0(counts.get(k)))
	var lv := maxf(0, or0(level))
	return escapeDrop(escaped, lv) + maxf(0.0, floor(or0(counts.get("pinch"))) - calm) * (PINCH_DROP + floor(lv / 3)) * PINCH_RATE

# 口コミの広がり（改善指示1-2）：倒れる人の割合で、生きて帰った人の口コミの広がりが変わる。
# 安全すぎる（3%未満）とつまらない店、1割前後（5〜20%）は「危ないけど面白い」、倒しすぎ（35%こえ）は「こわい店」で広まりにくい
const THRILL := {"dull": 0.6, "thrill": 1.5, "usual": 1.0, "scary": 0.5}
static func thrillKind(kill: float) -> String:
	return "dull" if kill < 0.03 else "thrill" if kill <= 0.2 else "usual" if kill <= 0.35 else "scary"


static func satisfactionCurve(r: float) -> float:
	if r >= curve[curve.size() - 1][0]:
		return 0
	for i in range(1, curve.size()):
		var a: float = curve[i - 1][0]
		var va: float = curve[i - 1][1]
		var b: float = curve[i][0]
		var vb: float = curve[i][1]
		if r <= b:
			return va + (vb - va) * (r - a) / (b - a)
	return 0

static func _aw(d: Dictionary) -> float:
	var a = d.get("awareness")
	return float(a) if a != null else 70.0

# 知名度の呼び名（0〜100。高いほど、近くの街から来る人がふえる）
const FAME := [[0, "ほぼ無名"], [25, "町のうわさ"], [50, "よく知られている"], [75, "有名"], [95, "だれもが知る"]]
static func fameName(d: Dictionary) -> String:
	return FAME.filter(func(f): return _aw(d) >= f[0])[-1][1]

static func awarenessFactor(d: Dictionary) -> float:
	return 0.55 + clamp_(_aw(d), 0, 100) / 100 * 0.65

# うわさを3か月かけて広める（中身は company_works.gd。つながりの順で、ここからは名前で呼ぶ）
static func _buzz(d: Dictionary, kind: String, total) -> Array:
	return load("res://scripts/core/company_works.gd").addBuzz(d, kind, total)

static func updateAwareness(d: Dictionary, visitors, escaped, sat) -> void:
	var word: float = sat / 100.0 * minf(10, escaped) if truthy(escaped) else 0.0
	if truthy(visitors):
		word *= THRILL[thrillKind(1.0 - float(or0(escaped)) / float(visitors))]
	d.awareness = js_round(clamp_(_aw(d) - (2 if truthy(visitors) else 4), 0, 100))
	_buzz(d, "word", word)

static func spreadRumor(s: Dictionary, id, turn) -> Dictionary:
	var d = find_dungeon(s, id)
	if locked(s) or d == null:
		return {"ok": false, "message": "今は噂を流せません。"}
	if not s.talksSeen.has(DEPTS.pr.talk):
		return {"ok": false, "message": "宣伝部ができると、噂を流せます。"}
	if d.get("rumorMonth") == turn:
		return {"ok": false, "message": "今月はもう噂を 流しました。"}
	if s.maka < rumor.cost:
		return {"ok": false, "message": "噂を流すには %s魔貨が必要です。" % js_str(rumor.cost)}
	if _aw(d) >= 100:
		return {"ok": false, "message": "もう十分に 知られています。"}
	s.maka -= rumor.cost
	var p := _buzz(d, "rumor", rumor.gain * deptEffect(s, "pr").rumor)
	d.rumorMonth = turn
	return {"ok": true, "message": "%sの噂を街に流した。知名度は 今月+%d → 来月+%d → 再来月+%d と広がっていく。" % [d.name, p[0], p[1], p[2]]}

static func surveyTown(s: Dictionary, turn) -> Dictionary:
	if locked(s):
		return {"ok": false, "message": "今は調査できません。"}
	if not s.talksSeen.has(DEPTS.pr.talk):
		return {"ok": false, "message": "宣伝部ができると、街の人を調査できます。"}
	if s.surveyMonth == turn:
		return {"ok": false, "message": "今月は もう街の人を 調査しました。"}
	if s.maka < survey.cost:
		return {"ok": false, "message": "調査には %s魔貨が必要です。" % js_str(survey.cost)}
	s.maka -= survey.cost
	s.surveyMonth = turn
	for d in s.dungeons:
		if truthy(d.get("opened")):
			_buzz(d, "survey", survey.gain)
	return {"ok": true, "message": "街の人に話を聞いた。ダンジョンの名前も、少しずつ広まっていく。"}

# お忍び：魔王が人間の街へこっそり出かけ、噂・はやり・ヴィータのねだんを自分の耳で聞く（月に1回）。
# その月は はやりの兆しと来月の見通しがわかる（trendKnown）。ただ、見つかることがある（種と月で決まる）。
# 見つかると「魔王が街に来た！」と さわぎになり、公開中の店の警戒が上がる
const INCOGNITO := {"cost": 8, "found": 0.25, "threat": 8}

static func incognitoFound(s: Dictionary, turn) -> bool:
	return hash01(s.seed, turn, 1600) < INCOGNITO.found

static func goIncognito(s: Dictionary, turn) -> Dictionary:
	if locked(s):
		return {"ok": false, "message": "今は出かけられません。"}
	if s.incognitoMonth == turn:
		return {"ok": false, "message": "今月はもう街へ 行きました。"}
	if s.maka < INCOGNITO.cost:
		return {"ok": false, "message": "変装の用意に %s魔貨が必要です。" % js_str(INCOGNITO.cost)}
	s.maka -= INCOGNITO.cost
	s.incognitoMonth = turn
	if not incognitoFound(s, turn):
		return {"ok": true, "message": "だれにも気づかれずに、街の噂を聞いてきた。魔導掲示板に、はやりの兆しと 来月の見通しが 出ています。"}
	for d in s.dungeons:
		if truthy(d.get("opened")):
			d.threat = clampf(float(d.threat) + INCOGNITO.threat, 0, 100)
	return {"ok": true, "message": "噂は聞けたが、帰りぎわに 見つかってしまった！　「魔王が街に来た」と さわぎになり、公開中のダンジョンの警戒が %s上がった。" % js_str(INCOGNITO.threat)}

static func roleSynergy(s: Dictionary) -> Array:
	var open: Array = s.dungeons.filter(func(d): return truthy(d.get("opened")) and or0(d.get("integrity")) > 0)
	var easy := false
	for d in open:
		var last = d.get("last")
		if storeRole(d).id == "easy" and last is Dictionary and or0(last.get("visitors")) > 0 and (float(last.satisfaction) if last.get("satisfaction") != null else 0.0) >= 70:
			easy = true
	if not easy:
		return []
	return open.filter(func(d): return storeRole(d).id == "hunt").map(func(d): return d.id)

# ----- チャレンジと成績 -----
static func scenario(s: Dictionary) -> Dictionary:
	return scenarios.get(s.get("scenarioId"), scenarios.starter)

static func _stores(s: Dictionary) -> int:
	return s.dungeons.filter(func(d): return or0(d.get("integrity")) > 0 and or0(d.get("operatingMonths")) > 0).size()

static func goals(s: Dictionary) -> Dictionary:
	var config := scenario(s)
	var stores := _stores(s)
	var profit: float = s.cumulativeProfit - or0(s.get("scenarioProfitStart"))
	var l = s.get("lord")
	var rank: bool = (or0(l.get("rank")) if l is Dictionary else 0.0) >= config.rank
	return {"config": config, "stores": stores, "profit": profit, "rank": rank, "won": config.id != "endless" and stores >= config.stores and profit >= config.profit and rank and s.debt == 0}

# 期限を「◯年目」で言う（12か月 → 1年目）
static func yearsText(months: int) -> String:
	return "%d年目" % int(ceil(months / 12.0))

# 目標を達成したあとに進める、次の目標（まだ・最後のときは ""）
static func nextScenario(s: Dictionary) -> String:
	var outcome = s.get("outcome")
	if not (outcome is String and outcome.contains("目標達成")):
		return ""
	return {"starter": "growth", "growth": "master", "master": "endless"}.get(s.scenarioId, "")

static func continueScenario(s: Dictionary) -> Dictionary:
	var nxt := nextScenario(s)
	if nxt == "" or truthy(s.get("settlement")):
		return {"ok": false, "message": "目標を達成すると 次のチャレンジへ 進めます。"}
	s.scenarioId = nxt
	s.scenarioProfitStart = s.cumulativeProfit
	s.outcome = ""
	s.scoreOpen = false
	return {"ok": true, "message": "%sへ！ 今の会社を引き継ぎます。" % scenarios[nxt].name}

# 魔王になった会社か（称号は下がらない）。期限も、目標達成の区切りも、もうない
static func maouNow(s: Dictionary) -> bool:
	return s.scenarioId == "endless" or int(s.lord.rank) >= ranks.size() - 1

# 最終話を見おわったあと：同じ会社のまま、期限のない「魔王の会社」へ（ユーザー指示 2026-12-30）
static func startEndless(s: Dictionary) -> void:
	s.scenarioId = "endless"
	s.scenarioProfitStart = s.cumulativeProfit
	if not str(s.get("outcome")).begins_with("経営破綻"):
		s.outcome = ""
		s.scoreOpen = false

static func gradeBreakdown(s: Dictionary) -> Array:
	var stats: Dictionary = s.stats
	var config := scenario(s)
	var profit := maxf(0, s.cumulativeProfit - or0(s.get("scenarioProfitStart")))
	var full := maxf(300, config.profit * 1.5)
	var stores := _stores(s)
	var l = s.get("lord")
	var rank := int(or0(l.get("rank")) if l is Dictionary else 0.0)
	var kill_share: float = 1 - stats.escaped / stats.visitors if truthy(stats.visitors) else 0.0
	var balance: float = js_round(20 * satisfactionCurve(kill_share) / 100) if truthy(stats.visitors) else 0.0
	return [{"label": "もうけ", "points": clamp_(js_round(30 * profit / full), 0, 30), "max": 30, "detail": "今回のもうけ %s（%sで満点）" % [js_str(profit), js_str(full)]},
		{"label": "ダンジョンの数", "points": clamp_(js_round(20.0 * stores / config.stores), 0, 20), "max": 20, "detail": "営業したダンジョン %d / 目標%s" % [stores, js_str(config.stores)]},
		{"label": "称号", "points": clamp_(js_round(20.0 * rankStep(rank) / maxf(1, rankStep(config.rank))), 0, 20), "max": 20, "detail": "今の称号「%s」／目標「%s」" % [ranks[rank].name, ranks[int(config.rank)].name]},
		{"label": "冒険者の帰し方", "points": balance, "max": 20, "detail": "%s人中%s人を倒し、%s人が生きて帰った（倒す割合8〜18%%で満点）" % [js_str(stats.visitors), js_str(stats.visitors - stats.escaped), js_str(stats.escaped)]},
		{"label": "ボスの安全", "points": maxf(0, 10 - 2 * stats.injuries) if stats.visitors > 0 else 0.0, "max": 10, "detail": "ボスのけが %s回（1回ごとに−2点）" % js_str(stats.injuries)}]

static func gradeRank(breakdown: Array) -> Dictionary:
	var score := 0.0
	var balance := 0.0
	for r in breakdown:
		score += r.points
		if r.label == "冒険者の帰し方":
			balance = r.points
	var rank := "S" if score >= GRADE_S.score and balance >= GRADE_S.balance else "A" if score >= 65 else "B" if score >= 45 else "C"
	var to_s := ""
	if rank != "S":
		to_s = ("Sランクまであと%s点" % js_str(GRADE_S.score - score)) if score < GRADE_S.score else ("Sランクには「冒険者の帰し方」%s点以上がいる" % js_str(GRADE_S.balance))
	return {"score": score, "rank": rank, "toS": to_s}

# ===================================================================
# ===== M&A：まねっこダンジョン（他社）を買って子会社にする =====
# ===================================================================
# COPY_FROM か月目から COPY_EVERY か月ごとに、評判のいい店のそばに まねっこダンジョンが1つできる（最大 COPY_MAX）。
# 買っていない まねっこは、まねした店の冒険者を取る（COPY_STEAL）。買うと子会社になり、毎月もうけ（配当）を送ってくる。
# 買う値段 ＝ 純資産（建物などのねうち）＋ のれん（かせぐ力のねだん ＝ 月のもうけ × GOODWILL_MONTHS）。
# のれんは GOODWILL_AMORT か月で少しずつ費用にする（のれん償却）。
const COPY_FROM := 13
const COPY_EVERY := 5
const COPY_MAX := 3
const COPY_STEAL := 0.88
const COPY_STEAL_MIN := 0.7
const GOODWILL_MONTHS := 8
const GOODWILL_AMORT := 20

static func copyPrice(c: Dictionary) -> int:
	return int(c.assets + c.goodwill)

static func copycat(s: Dictionary, id):
	for c in s.get("copycats", []):
		if c.id == id:
			return c
	return null

# 子会社のねうち（貸借対照表の「子会社株式」）＝ 純資産 ＋ のこっている のれん
static func subsidiaryValue(s: Dictionary) -> float:
	var v := 0.0
	for c in (s.get("copycats") if s.get("copycats") is Array else []):
		if c.owned:
			v += c.assets + c.goodwillLeft
	return v

# 買っていない まねっこに冒険者を取られる倍率（月次と予想の両方）
static func copyFactor(s: Dictionary, d: Dictionary) -> float:
	var f := 1.0
	for c in (s.get("copycats") if s.get("copycats") is Array else []):
		if not c.owned and c.from == d.id:
			f *= COPY_STEAL
	return maxf(COPY_STEAL_MIN, f)

static func buyCopycat(s: Dictionary, id) -> Dictionary:
	var c = copycat(s, id)
	if locked(s) or c == null:
		return {"ok": false, "message": "今は買えません。"}
	if c.owned:
		return {"ok": false, "message": "%sは、もう子会社です。" % c.name}
	var price := copyPrice(c)
	if s.maka < price:
		return {"ok": false, "message": "%sを買うには %d魔貨いります（あと%s魔貨）。" % [c.name, price, js_str(price - s.maka)]}
	s.maka -= price
	c.owned = true
	c.bought = s.turn
	c.goodwillLeft = float(c.goodwill)
	c.lastIncome = 0
	return {"ok": true, "message": "%sを%d魔貨で買い、子会社にした（のれん%d魔貨）。来月から、もうけを送ってきます。" % [c.name, price, c.goodwill]}

# 子会社の今月のもうけ（種と月で 0.7〜1.3 倍にゆれる）
static func copyIncome(s: Dictionary, c: Dictionary, month: int) -> int:
	var k := hashText(str(c.id)) % 1000
	return maxi(0, int(js_round(c.profit * (0.7 + 0.6 * hash01(s.seed, month, 6000 + k)))))

# 月末：子会社のもうけを受けとり、のれんを償却する。{income, amort, lines}（お金は呼ぶ側で受けとる）
static func subsidiaryMonth(s: Dictionary, month: int) -> Dictionary:
	var out := {"income": 0, "amort": 0.0, "lines": []}
	for c in s.copycats:
		if not c.owned or c.bought >= month:
			continue
		var inc := copyIncome(s, c, month)
		var am := minf(c.goodwillLeft, js_round(c.goodwill * 100.0 / GOODWILL_AMORT) / 100.0)
		c.goodwillLeft = js_round((c.goodwillLeft - am) * 100) / 100.0
		c.lastIncome = inc
		out.income += inc
		out.amort += am
		out.lines.append("子会社の%sから、もうけ%d魔貨が届いた" % [c.name, inc])
	return out

static func validCopycats(s: Dictionary) -> bool:
	var list = s.get("copycats")
	if not (list is Array) or list.size() > COPY_MAX:
		return false
	var ids := {}
	for c in list:
		if not (c is Dictionary) or c.size() != 16:
			return false
		if not (c.get("id") is String) or not re_test("^copy-\\d+$", c.id) or ids.has(c.id) or not (c.get("name") is String) or c.name.length() > 30 or re_test("[<>\"&]", c.name):
			return false
		ids[c.id] = true
		if not _finite(c.get("x")) or not _finite(c.get("y")) or not dungeonKinds.has(c.get("kind")) or not (c.get("from") is String) or not (c.get("owned") is bool):
			return false
		for k in ["month", "bought", "profit", "upkeep", "assets", "goodwill", "lastIncome"]:
			if not is_int(c.get(k)) or c[k] < 0 or c[k] > 100000:
				return false
		if not is_int(c.get("size")) or c.size < 1 or c.size > MAX_SIZE or c.month > s.turn or c.bought > s.turn:
			return false
		if not _finite(c.get("goodwillLeft")) or c.goodwillLeft < 0 or c.goodwillLeft > c.goodwill:
			return false
		if not c.owned and (c.bought != 0 or c.goodwillLeft != 0):
			return false
		if c.owned and c.bought < c.month:
			return false
	return true
