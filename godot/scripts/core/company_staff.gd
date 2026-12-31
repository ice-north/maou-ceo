extends "res://scripts/core/company_rooms.gd"
# 経営の判断（3段目）：社員（部署・能力値・資格・採用・任命・育成・給料）。

static func levelCap(power) -> int:
	var cap: int = levelCaps[0].level
	for c in levelCaps:
		if power >= c.power:
			cap = c.level
	return cap

static func nextLevelCap(power):
	for c in levelCaps:
		if c.power > power:
			return c
	return null

# ----- 部署 -----
static func emptyDepts() -> Dictionary:
	var out := {}
	for k in DEPT_IDS:
		out[k] = null
	return out

static func deptHead(s: Dictionary, dept):
	var depts = s.get("depts")
	var id = depts.get(dept) if depts is Dictionary else null
	return person(s, id) if truthy(id) else null

# 来月も かならず出ていくお金（めやす）：店の維持費・給料（先月の分。公開前の店も）と、部署の担当の給料。
# 黒字でも手元の魔貨がこれより少ないと、来月の支払いが足りなくなる（改善指示6「黒字でも現金がない」）
static func fixedCosts(s: Dictionary) -> float:
	var n := deptWage(s)
	for d in s.get("dungeons", []):
		var last = d.get("last")
		# 維持費は公開前の店にもかかる（こわれた店 integrity 0 にはかからない）
		if or0(d.get("integrity")) > 0 and last is Dictionary:
			n += or0(last.get("upkeep"))
	return n

static func deptWage(s: Dictionary) -> float:
	var n := 0.0
	for k in DEPT_IDS:
		var p = deptHead(s, k)
		n += or0(p.get("wage")) if p != null else 0.0
	for id in s.get("general", []):
		var p = person(s, id)
		n += or0(p.get("wage")) if p != null else 0.0
	return n

static func likeName(id) -> String:
	if id == "boss":
		return "ボス"
	return DEPTS.get(id, {}).get("name", "")

static func likesJob(p, job) -> bool:
	return p != null and p.get("likes") == job

const NO_DEPT_SKILL := {"name": "見ならい", "hint": "とくに得意はない"}
static func deptSkill(dept, race) -> Dictionary:
	if dept == "craft":
		return craftSkill(race)
	return deptSkills.get(dept, {}).get(race, NO_DEPT_SKILL)

static func _r(v: float, k: float) -> float:
	return js_round(v * k) / k

# あとから足した種族の部の働き（deptSkills の名前と同じ中身）。
# 宣伝部・経理部・調査部は [もと, Lvごと] の値に置きかえる（"exact" は先読み・予報を正確に）。魔物管理部は足し算（あとで上限・下限にとめる）
const RACE_PERKS := {
	"pr": {"インプ": {"rumor": [1.3, 0]}, "ハーピー": {"visitors": [1.05, 0.01]}, "セイレーン": {"visitors": [1.08, 0.01]}, "サキュバス": {"visitors": [1.06, 0.01], "rumor": [1.5, 0]}, "ケットシー": {"visitors": [1.05, 0.01]}, "雪女": {"visitors": [1.05, 0.01]}, "アルラウネ": {"rumor": [1.3, 0]}},
	"finance": {"ドワーフ": {"upkeep": [0.93, -0.01]}, "魔女": {"exact": true}, "ヴァンパイア": {"soul": [1.04, 0.01]}, "リッチ": {"soul": [1.04, 0.01], "exact": true}, "ケットシー": {"soul": [1.03, 0.01]}, "ゴーレム": {"upkeep": [0.95, -0.01]}, "ミイラ": {"soul": [1.03, 0.01]}},
	"intel": {"ハーピー": {"threat": [0.9, -0.01]}, "ウェアウルフ": {"threat": [0.88, -0.01]}, "ダークエルフ": {"threat": [0.84, -0.01], "exact": true}, "亡霊騎士": {"threat": [0.86, -0.01]}, "雪女": {"threat": [0.9, -0.01]}, "ネクロマンサー": {"threat": [0.87, -0.01]}},
	"monster": {"インプ": {"buy": -0.05}, "ウェアウルフ": {"power": 0.04, "refill": 0.1}, "ミノタウロス": {"power": 0.08, "loss": 0.1}, "亡霊騎士": {"refill": 0.2}, "ヴァンパイア": {"power": 0.05}, "ゴーレム": {"loss": -0.08}, "オーク": {"power": 0.04, "refill": 0.1}, "アルラウネ": {"loss": -0.08}, "ネクロマンサー": {"refill": 0.2}},
}
static func _race_perk(e: Dictionary, dept: String, race, lv: float) -> void:
	var perk: Dictionary = RACE_PERKS.get(dept, {}).get(race, {})
	for k in perk:
		if k == "exact":
			if dept == "finance": e.foresight = "exact"
			if dept == "intel": e.forecast = "exact"
		elif dept == "monster":
			e[k] = e[k] + perk[k]
		else:
			e[k] = _r(perk[k][0] + perk[k][1] * lv, 1000)

static func deptEffect(s: Dictionary, dept) -> Dictionary:
	var p = deptHead(s, dept)
	var research = s.get("research")
	var lv := 0.0
	if p != null:
		lv = maxf(0, or0(p.get("level")) + (or0(research.get("dept")) if research is Dictionary else 0.0) + statBonus(p, DEPT_STAT.get(dept, "")) + (1 if likesJob(p, dept) else 0))
	var race = p.get("race") if p != null else null
	if dept == "pr":
		var e := {"auto": 0, "visitors": 1, "level": 0, "rumor": 1, "guard": 0}
		if p == null:
			return e
		e.auto = 1 + ceil(lv / 2)
		e.guard = _r(clamp_(0.2 + 0.05 * lv, 0.2, GUARD_MAX), 100)
		if race == "大スライム": e.auto += 2
		if race == "ゴブリン" or race == "竜族": e.visitors = 1.06 + 0.01 * lv
		if race == "鬼族" or race == "竜族": e.rumor = 1.5
		if race == "死霊族":
			e.level = 1
			e.visitors = 0.95
		_race_perk(e, "pr", race, lv)
		return e
	if dept == "finance":
		var e := {"foresight": null, "upkeep": 1, "drops": 1, "soul": 1, "books": 0}
		if p == null:
			return e
		e.foresight = "exact" if lv >= 3 or race == "大スライム" else "trend"
		if race == "大スライム": e.upkeep = 0.98
		if race == "ゴブリン": e.upkeep = 0.92 - 0.01 * lv
		if race == "竜族": e.upkeep = 0.95 - 0.01 * lv
		if race == "鬼族": e.drops = 1.15 + 0.02 * lv
		if race == "死霊族" or race == "竜族": e.soul = 1.03 + 0.01 * lv
		_race_perk(e, "finance", race, lv)
		e.books = licenseBooks(p)
		if e.books:
			e.foresight = "exact"
			e.soul = _r(e.soul * (1 + BOOKS_SALE[e.books]), 1000)
			if e.books >= 3:
				e.upkeep = _r(e.upkeep * 0.95, 1000)
		return e
	if dept == "intel":
		var e := {"threat": 1, "forecast": null, "news": false}
		if p == null:
			return e
		e.forecast = "exact" if lv >= 3 or race == "死霊族" or race == "竜族" else "rough"
		e.news = true
		e.threat = {"大スライム": 0.95, "ゴブリン": 0.9 - 0.01 * lv, "鬼族": 0.88 - 0.01 * lv, "死霊族": 0.82 - 0.01 * lv, "竜族": 0.8 - 0.01 * lv}.get(race, 0.97)
		_race_perk(e, "intel", race, lv)
		return e
	if dept == "monster":
		var e := {"refill": 0, "buy": 1, "power": 1, "loss": 1, "keeper": false}
		if p == null:
			return e
		var st := maxf(0, statBonus(p, "str"))
		var cha := maxf(0, statBonus(p, "cha"))
		e.keeper = hasLicense(p, "beastkeeper")
		e.refill = 0.3 + 0.08 * lv + (0.2 if race == "死霊族" or race == "竜族" else 0.0) + (0.15 if e.keeper else 0.0)
		e.buy = 0.95 - 0.02 * lv - (0.08 if race == "ゴブリン" else 0.0) - (0.05 if e.keeper else 0.0) + 0.05 * cha
		e.power = 1 + 0.04 * st + (0.08 if race == "鬼族" else 0.05 if race == "竜族" else 0.0)
		e.loss = 1 + 0.1 * st - 0.1 * cha - (0.1 if race == "大スライム" else 0.0) + (0.1 if race == "鬼族" else 0.0)
		_race_perk(e, "monster", race, lv)
		e.refill = _r(clamp_(e.refill, 0, 1), 100)
		e.buy = _r(clamp_(e.buy, 0.7, 1.15), 100)
		e.power = _r(clamp_(e.power, 1, 1.3), 100)
		e.loss = _r(clamp_(e.loss, 0.6, 1.4), 100)
		return e
	return {}

static func deptResearchCost(s: Dictionary) -> float:
	return 60 + 40 * or0(s.research.get("dept"))

static func _dept_any_open(s: Dictionary) -> bool:
	for k in DEPT_IDS:
		if s.talksSeen.has(DEPTS[k].talk):
			return true
	return false

static func researchDept(s: Dictionary) -> Dictionary:
	if locked(s):
		return {"ok": false, "message": "今は研究できません。"}
	if not _dept_any_open(s):
		return {"ok": false, "message": "部ができると、部署の研修ができます。"}
	if or0(s.research.get("dept")) >= DEPT_RESEARCH_MAX:
		return {"ok": false, "message": "部署の研修は もう完了しています。"}
	var cost := deptResearchCost(s)
	if s.maka < cost:
		return {"ok": false, "message": "部署の研修には %s魔貨が必要です。" % js_str(cost)}
	s.maka -= cost
	s.research.dept = or0(s.research.get("dept")) + 1
	return {"ok": true, "message": "部署の研修をした。どの部の担当も、Lvが %s上がったのと 同じ働きをする。" % js_str(s.research.dept)}

# ----- 能力値 -----
const PLAIN_STATS := {"str": 4, "wis": 4, "cha": 4, "dex": 4, "agi": 4}
static func rollStats(race, key) -> Dictionary:
	var b: Dictionary = raceStats.get(race, PLAIN_STATS)
	var out := {}
	for k in STAT_IDS:
		out[k] = clamp_(b[k] + (0 if key == null else hashText("%s|%s" % [js_str(key), k]) % 3 - 1), 1, 10)
	return out

# ----- 人物表（staff_roster.gd） -----
static func hasTrait(p, id: String) -> bool:
	var r: Dictionary = ROSTER.get(p.get("who", ""), {}) if p != null else {}
	return r.get("good") == id or r.get("bad") == id

# その店の役職のだれかが 長所・短所 id を持っているか
static func staffHas(s: Dictionary, d: Dictionary, id: String) -> bool:
	return ROLES.any(func(r): return hasTrait(person(s, d.get(r + "Id")), id))

# 種族のわざ：その店で役についているだけで効く（ユーザーの決定 2026-12-26。けがで休んでいる間は効かない）
const RACE_HELP := {
	"ゴーレム": "ダンジョンにいると、毎月10マスまで ただで掘れる",
	"オーク": "ダンジョンの仲間のけがが、1か月早くなおる",
	"ミイラ": "ダンジョンの宝を、持ち帰られにくい（2割減る）",
	"ネクロマンサー": "ダンジョンでやられた魔物の2割が、次の月にもどる",
}
const GOLEM_DIG := 10
const MUMMY_GUARD := 0.2
const NECRO_RAISE := 0.2

# その店の役職の中で、わざが使える種族 race の人（いなければ null）。except＝かぞえない人
static func raceHelper(s: Dictionary, d: Dictionary, race: String, except = null):
	for r in ROLES:
		var id = d.get(r + "Id")
		if id == null or id == except:
			continue
		var p = person(s, id)
		if p != null and p.get("race") == race and not truthy(p.get("injury")):
			return p
	return null

# へった物 items（種類→数）のうち、割合 rate だけ取りもどす数。はしたは種と月で決める。たくさんへった種類から
static func savedItems(s: Dictionary, d: Dictionary, items: Dictionary, rate: float, tag: String) -> Dictionary:
	var left := {}
	var total := 0
	for k in items:
		if int(items[k]) > 0:
			left[k] = int(items[k])
			total += int(items[k])
	var n := int(floor(total * rate + float(hashText("%s|%s|%s|%s" % [tag, js_str(s.seed), js_str(s.turn), d.id]) % 1000) / 1000.0))
	var out := {}
	for i in mini(n, total):
		var best = null
		for k in left:
			if left[k] > 0 and (best == null or left[k] > left[best]):
				best = k
		left[best] -= 1
		out[best] = int(out.get(best, 0)) + 1
	return out

# けがで休む月数。同じ店に元気なオークがいると、1か月早くなおる（1か月は休む）
static func shopRest(s: Dictionary, d: Dictionary, id, months: int) -> int:
	return maxi(1, restMonths(s, months) - (1 if raceHelper(s, d, "オーク", id) != null else 0))

static func rosterStats(who: String) -> Dictionary:
	var r: Dictionary = ROSTER[who]
	var out := {}
	for k in STAT_IDS:
		out[k] = clamp_(raceStats[r.race][k] + int(r.mod.get(k, 0)) + (Staff.GREEN_STAT if r.bad == "green" else 0), 1, 10)
	return out

# 応募者としての1人（種族のねだん・Lv に、資格と長所・短所の分を足す）
static func applicant(who: String, kind := "roster") -> Dictionary:
	var r: Dictionary = ROSTER[who]
	var base: Dictionary = candidates.filter(func(c): return c.race == r.race)[0]
	var ready: bool = r.good == "ready"
	var level: int = int(base.level) + (Staff.READY_LEVEL if ready else 0)
	var mul := (1.5 if r.license != "" else 1.0) * (1.2 if ready else 1.0) * (0.8 if r.bad == "green" else 1.0)
	return {"who": who, "name": r.name, "race": r.race, "level": level, "cost": js_round(base.cost * mul), "wage": levelWage(level) + (1 if r.license != "" else 0) + (1 if r.bad == "pricey" else 0),
		"power": base.power, "stats": rosterStats(who), "likes": r.likes, "license": r.license if r.license != "" else null, "kind": kind}

# 今月 応募に来られる人の並び（種・月・人で決まる）
static func _applyOrder(s: Dictionary, ids: Array, turn: int) -> Array:
	var rows: Array = ids.map(func(id): return [hashText("cand|%s|%s|%s" % [js_str(s.get("seed")), js_str(turn), id]), id])
	rows.sort()
	return rows.map(func(r): return r[1])

# 応募に来る人数：「エリート魔族」からは4人（魔界の新聞にのったため）
const FAMOUS_RANK := 5
static func candidateCount(s: Dictionary) -> int:
	return CANDIDATE_COUNT + (1 if int(s.lord.rank) >= FAMOUS_RANK else 0)

# 今月の応募者（多くて candidateCount 人）：魔力がとどいていて、まだ社員でない人から。先月来られた人は、ほかの人がいれば あとに回す。
# 今月 雇った人は「入社ずみ」と出るよう、その月のあいだは残す（s.hired.taken＝その月に雇った人の who）
static func candidatePool(s: Dictionary) -> Array:
	var h = s.get("hired")
	var taken: Array = h.taken if h is Dictionary and h.get("turn") == s.turn else []
	var here: Array = s.people.map(func(p): return p.who).filter(func(id): return not taken.has(id))
	var power := _lord_power(s)
	var story: Array = PATHS.values().map(func(q): return q.person)
	var ids: Array = ROSTER.keys().filter(func(id): return not here.has(id) and not story.has(id) and applicant(id).power <= power)
	var order: Array = []
	for t in range(int(s.turn) - 6, int(s.turn) + 1):  # 数か月前から順に出して、先月来た人を あとに回す
		var before: Array = order.slice(0, CANDIDATE_COUNT)
		order = _applyOrder(s, ids, t)
		order = order.filter(func(id): return not before.has(id)) + order.filter(func(id): return before.has(id))
	var out: Array = []
	for who in ["goblin", "witch"]:
		if s.talksSeen.has(who + "Meet") and not here.has(PATHS[who].person):
			out.append(storyApplicant(who))
	for id in order:
		if out.size() < candidateCount(s):
			out.append(applicant(id))
	return out

static func statOf(p, k) -> float:
	if p == null or not truthy(p.get("stats")):
		return 5
	var lv = p.get("level")
	return clamp_(float(p.stats.get(k, NAN)) + floor((or0(lv) - 1 if truthy(lv) else 0.0) / (2 if hasTrait(p, "late_bloom") else 3)), 1, 10)

static func statBonus(p, k) -> int:
	return int(floor((statOf(p, k) - 5) / 2))

# ----- 資格 -----
static func generalOpen(s: Dictionary) -> bool:
	var t = s.get("talksSeen")
	return t is Array and t.has("tricks")

static func generalLicenseTops() -> Array:
	return LICENSE_IDS.filter(func(id):
		if LICENSES[id].has("place"):
			return false
		for o in LICENSE_IDS:
			if LICENSES[o].get("needs") == id:
				return false
		return true)

static func licensePlace(id) -> String:
	var place = LICENSES.get(id, {}).get("place")
	return careerName(place) if truthy(place) else "総務部"

# 「総務部にいると」「店番をすると」：資格がきく所
static func licenseWhen(id) -> String:
	return "%sをすると" % licensePlace(id) if ROLES.has(LICENSES.get(id, {}).get("place")) else "%sにいると" % licensePlace(id)

static func licenseBooks(p) -> int:
	var n := 0
	for id in LICENSE_IDS:
		if LICENSES[id].has("books") and hasLicense(p, id):
			n = maxi(n, int(LICENSES[id].books))
	return n

static func examEligible(p, id) -> bool:
	var L = LICENSES.get(id)
	if p == null or L == null or hasLicense(p, id):
		return false
	if L.has("needs") and not hasLicense(p, L.needs):
		return false
	return true

# 見せる資格（上の級を持っていたら、下の級は出さない）
static func topLicenses(p) -> Array:
	var held: Array = p.get("licenses", [])
	return held.filter(func(id): return not held.any(func(o): return o != id and hasLicense({"licenses": [o]}, id)))

static func forgeLicensed(part) -> bool:
	for id in LICENSE_IDS:
		if LICENSES[id].has("forge") and LICENSES[id].forge.parts.has(part):
			return true
	return false

static func forgeLicenseMax(s: Dictionary, part) -> int:
	if not forgeLicensed(part):
		return FORGE_MAX
	var m := 0
	for id in LICENSE_IDS:
		if LICENSES[id].has("forge") and LICENSES[id].forge.parts.has(part) and generalLicensed(s, id):
			m = maxi(m, int(LICENSES[id].forge.level))
	return m

static func forgeLicenseNeed(part, level):
	var best = null
	for id in LICENSE_IDS:
		var L: Dictionary = LICENSES[id]
		if L.has("forge") and L.forge.parts.has(part) and L.forge.level >= level and (best == null or L.forge.level < LICENSES[best].forge.level):
			best = id
	return best

static func licenseProblems() -> Array:
	var out: Array = []
	for id in LICENSE_IDS:
		var L: Dictionary = LICENSES[id]
		if not truthy(L.get("name")) or not truthy(L.get("hint")): out.append("%s：name と hint が要る" % id)
		if not STATS.has(L.get("stat")): out.append("%s：stat が能力値ではない" % id)
		if not is_int(L.get("need")) or L.need < 1 or L.need > 10: out.append("%s：need は1〜10" % id)
		if not is_int(L.get("fee")) or L.fee < 0: out.append("%s：fee は0以上" % id)
		if truthy(L.get("needs")) and (not LICENSES.has(L.needs) or L.needs == id): out.append("%s：needs の資格がない" % id)
		for part in L.get("parts", []):
			if not roomParts.has(part): out.append("%s：パーツ %s がない" % [id, part])
			elif partLicense(part) != id: out.append("%s：パーツ %s はほかの資格にもある" % [id, part])
		if L.has("forge"):
			var fp = L.forge.get("parts")
			if not (fp is Array) or fp.size() == 0 or fp.any(func(part): return not forgeParts.has(part)): out.append("%s：forge.parts はきたえられるしかけ" % id)
			if not is_int(L.forge.get("level")) or L.forge.level < 1 or L.forge.level > FORGE_MAX: out.append("%s：forge.level は1〜%d" % [id, FORGE_MAX])
		if L.has("place") and not DEPTS.has(L.place) and not ROLES.has(L.place): out.append("%s：place が部署でも役職でもない" % id)
		for k in L.get("kinds", []):
			if not TRAP_KINDS.has(k): out.append("%s：ワナの種類 %s がない" % [id, k])
			elif trapKindLicense(k) != id: out.append("%s：ワナの種類 %s はほかの資格にもある" % [id, k])
		if not truthy(L.get("yomi")): out.append("%s：読みがな yomi が要る" % id)
		if L.has("books") and (not is_int(L.books) or L.books < 1 or L.books > BOOKS_SALE.size() - 1 or L.get("place") != "finance"): out.append("%s：books は1〜%dで、place は finance" % [id, BOOKS_SALE.size() - 1])
		if not L.get("parts", []).size() and not L.has("forge") and not truthy(L.get("books")) and not L.has("kinds") and not L.has("size") and not L.has("cure") and not L.has("spa"): out.append("%s：できること（parts・kinds・size・forge・books・cure・spa のどれか）がない" % id)
		if truthy(L.get("place")) and (L.has("parts") or L.has("forge") or L.has("kinds") or L.has("size")): out.append("%s：ダンジョンの資格は総務部だけ" % id)
	for id in LICENSE_IDS:
		var seen := {}
		var at = id
		while LICENSES.has(at) and truthy(LICENSES[at].get("needs")):
			if seen.has(at):
				out.append("%s：needs が輪になっている" % id)
				break
			seen[at] = true
			at = LICENSES[at].needs
	return out

# ===== 魔界資格試験「三番勝負」（ユーザーの決定 2026-12-26） =====
# 筆記（かしこさ）・実技（資格の能力値）・面接（みりょく）。2つ以上○で合格。×が出たとき、ヴェルの応援で1回だけやり直せる。
# 点は 種・月・人・資格・勝負 で決まる（同じ月のやり直しで変わらない）。s.exam＝いま受けている試験（なければ null）
const EXAM_ROUNDS := [{"id": "paper", "name": "筆記", "stat": "wis"}, {"id": "skill", "name": "実技", "stat": ""}, {"id": "talk", "name": "面接", "stat": "cha"}]
const EXAM_LINE := 60        # 合格の線（ゲージの100のうち）
const EXAM_PASS := 2         # ○がこの数で合格
const EXAM_BASE := 45.0      # 能力値が「要る値」ちょうどのときに、1つの勝負に勝つ見こみ（％）
const EXAM_STAT := 10.0      # 能力値1つの差
const EXAM_RETRY := 5.0      # 同じ資格に落ちた回数で上がる
const EXAM_RETRY_MAX := 25.0
const EXAM_XP := {true: 12, false: 6}  # 受かっても落ちても、経験になる

static func examStat(id, i: int) -> String:
	return EXAM_ROUNDS[i].stat if EXAM_ROUNDS[i].stat != "" else str(LICENSES[id].stat)

# 1つの勝負に勝つ見こみ（％）
static func roundChance(p, id, i: int) -> float:
	var again: float = minf(EXAM_RETRY_MAX, EXAM_RETRY * int(p.get("tries", {}).get(id, 0)))
	return clamp_(js_round(EXAM_BASE + EXAM_STAT * (statOf(p, examStat(id, i)) - LICENSES[id].need) + again), 10, 95)

# 合格の見こみ（％）：はじめの×で応援を使ったとき
static func examChance(p, id) -> float:
	if p == null or not LICENSES.has(id):
		return 0
	var c: Array = [0, 1, 2].map(func(i): return roundChance(p, id, i) / 100.0)
	var total := 0.0
	for bits in 8:
		var prob := 1.0
		var wins := 0
		var first := -1
		for i in 3:
			var win: bool = (bits >> i) & 1
			prob *= c[i] if win else 1 - c[i]
			wins += int(win)
			if not win and first < 0:
				first = i
		total += prob * (1.0 if wins >= EXAM_PASS else c[first] if wins == EXAM_PASS - 1 else 0.0)
	return js_round(total * 100)

static func validExam(s: Dictionary) -> bool:
	var e = s.get("exam")
	if e == null:
		return s.has("exam")
	return e is Dictionary and e.size() == 3 and person(s, e.get("person")) != null and LICENSE_IDS.has(e.get("license")) and is_int(e.get("cheer")) and e.cheer >= -1 and e.cheer < EXAM_ROUNDS.size()

# 勝負1つの結果：{score（0〜100）, win, cheered}
static func examRound(s: Dictionary, i: int) -> Dictionary:
	var e: Dictionary = s.exam
	var chance := roundChance(person(s, e.person), e.license, i)
	var score := _examScore(s, i, 0, chance)
	if e.cheer == i:
		score = maxi(score, _examScore(s, i, 1, chance))
	return {"score": score, "win": score >= EXAM_LINE, "cheered": e.cheer == i}

# ふった目が見こみより小さければ、合格の線をこえる。目の大きさで、点のゆとりが決まる
static func _examScore(s: Dictionary, i: int, again: int, chance: float) -> int:
	var roll := hashText("exam3|%s|%s|%s|%s|%d|%d" % [js_str(s.seed), js_str(s.turn), s.exam.person, s.exam.license, i, again]) % 100
	if roll < chance:
		return EXAM_LINE + int((chance - roll) / chance * (100 - EXAM_LINE))
	return EXAM_LINE - 1 - int((roll - chance) / (100 - chance) * (EXAM_LINE - 12))

static func licenseReady(s: Dictionary) -> bool:
	return generalOpen(s)

static func canExam(s: Dictionary, p, id) -> Dictionary:
	var L = LICENSES.get(id)
	if p == null or L == null:
		return {"ok": false, "message": "資格を選んでください。"}
	if not licenseReady(s):
		return {"ok": false, "message": "総務部ができると、資格の試験を 受けられます。"}
	if hasLicense(p, id):
		return {"ok": false, "message": "%sは%sを もう持っています。" % [p.name, L.name]}
	if L.has("needs") and not hasLicense(p, L.needs):
		return {"ok": false, "message": "%sは、%sを持っていると 受けられます。" % [L.name, LICENSES[L.needs].name]}
	if p.get("examTurn") == s.turn:
		return {"ok": false, "message": "%sは今月もう試験を 受けました。来月また受けられます。" % p.name}
	if tripAway(s, p.id):
		return {"ok": false, "message": "%sは探索に出ています。" % p.name}
	if truthy(p.get("injury")):
		return {"ok": false, "message": "%sはけがでお休み中です。" % p.name}
	if s.maka < L.fee:
		return {"ok": false, "message": "受験料%s魔貨が 足りません。" % js_str(L.fee)}
	return {"ok": true}

# 受験料を払って、試験を始める（結果は finishExam で決まる）
static func beginExam(s: Dictionary, pid, id) -> Dictionary:
	if locked(s):
		return {"ok": false, "message": "月末を終えてから 試験を受けよう。"}
	if s.exam != null:
		return {"ok": false, "message": "今、べつの試験を 受けています。"}
	var p = person(s, pid)
	var c := canExam(s, p, id)
	if not c.ok:
		return c
	s.maka -= LICENSES[id].fee
	p.examTurn = s.turn
	s.exam = {"person": p.id, "license": id, "cheer": -1}
	return {"ok": true, "message": ""}

# ヴェルの応援：×だった勝負を、1回だけやり直す
static func cheerExam(s: Dictionary, i: int) -> Dictionary:
	if s.exam == null or s.exam.cheer >= 0 or i < 0 or i >= EXAM_ROUNDS.size() or examRound(s, i).win:
		return {"ok": false, "message": "今は応援できません。"}
	s.exam.cheer = i
	return {"ok": true, "message": ""}

static func finishExam(s: Dictionary) -> Dictionary:
	if s.exam == null:
		return {"ok": false, "message": "試験を受けていません。"}
	var id: String = s.exam.license
	var p: Dictionary = person(s, s.exam.person)
	var wins := 0
	for i in EXAM_ROUNDS.size():
		wins += int(examRound(s, i).win)
	var passed := wins >= EXAM_PASS
	s.exam = null
	var L: Dictionary = LICENSES[id]
	var up := addXp(s, p, EXAM_XP[passed])
	var grown := "経験+%d%s。" % [EXAM_XP[passed], "でLv%sに育った" % js_str(p.level) if up else ""]
	if not passed:
		p.tries[id] = int(p.tries.get(id, 0)) + 1
		return {"ok": true, "passed": false, "wins": wins, "message": "%sは%sに落ちてしまった……。%s次は、少し受かりやすくなります。" % [p.name, L.name, grown]}
	p.tries.erase(id)
	var raised := addWage(p, 1) if p.licenses.is_empty() else ""
	p.licenses.append(id)
	return {"ok": true, "passed": true, "wins": wins, "message": "%sが%sに合格しました！ %s、%s。%s%s" % [p.name, L.name, licenseWhen(id), str(L.hint).trim_suffix("。"), grown, raised]}

# 画面なしで最後まで受ける（はじめの×で応援を使う。自動プレイ・テスト用）
static func takeExam(s: Dictionary, pid, id) -> Dictionary:
	var r := beginExam(s, pid, id)
	if not r.ok:
		return r
	for i in EXAM_ROUNDS.size():
		if not examRound(s, i).win:
			cheerExam(s, i)
			break
	return finishExam(s)

# ----- 社員 -----
static func makePerson(s: Dictionary, spec: Dictionary) -> Dictionary:
	var id := "person-%s" % js_str(s.nextId)
	s.nextId += 1
	var level = spec.get("level")
	var wage = spec.get("wage")
	var who: String = str(spec.get("who", ""))
	if who == "":  # 名前だけで作るとき（最初の社員・テスト）は、人物表の同じ名前の人にする
		for k in ROSTER:
			if ROSTER[k].name == spec.name and ROSTER[k].race == spec.get("race"):
				who = k
	return {"id": id, "who": who, "name": spec.name, "race": spec.get("race") if truthy(spec.get("race")) else "魔族", "level": level if truthy(level) else 1, "xp": or0(spec.get("xp")), "injury": or0(spec.get("injury")), "absence": or0(spec.get("absence")), "wage": wage if truthy(wage) else 1,
		"stats": spec.stats if truthy(spec.get("stats")) else rollStats(spec.get("race"), null), "licenses": [spec.license] if truthy(spec.get("license")) else [], "examTurn": 0, "likes": spec.likes if LIKE_IDS.has(spec.get("likes")) else "boss", "path": "", "storyTurn": int(or0(s.get("turn"))), "trainTurn": 0, "gain": emptyGain(), "tries": {}, "career": {}}

const ROLES := ["boss", "subBoss", "manager", "clerk", "host"]
const ROLE_NAMES := {"boss": "ボス", "subBoss": "サブボス", "manager": "管理官", "clerk": "店番", "host": "宿の店主"}
# 探索に出ているか（company_trip.gd）
static func tripAway(s: Dictionary, id) -> bool:
	return s.get("trip") is Dictionary and s.trip.who.has(id)

static func assignment(s: Dictionary, id):
	for d in s.dungeons:
		for role in ROLES:
			if d.get(role + "Id") == id:
				return {"dungeon": d, "role": role}
	if truthy(id) and s.get("depts") is Dictionary:
		for k in DEPT_IDS:
			if s.depts.get(k) == id:
				return {"dungeon": null, "role": k}
	if truthy(id) and s.get("general") is Array and s.general.has(id):
		return {"dungeon": null, "role": "general"}
	if tripAway(s, id):
		return {"dungeon": null, "role": "trip"}
	return null

# ----- 社員の道（PATHS は company_rooms.gd） -----
# 道をえらべるか：悩みの会話（<who>Worry）を見て、Lvがとどいていて、まだえらんでいない
static func pathReady(s: Dictionary, p) -> bool:
	var who := pathWho(s, p)
	return who != "" and p.path == "" and int(p.level) >= int(PATHS[who].level) and s.talksSeen.has(who + "Worry")

static func choosePath(s: Dictionary, id, path) -> Dictionary:
	var p = person(s, id)
	if locked(s):
		return {"ok": false, "message": "月末を終えてから 選ぼう。"}
	if not pathReady(s, p):
		return {"ok": false, "message": "まだ道を選べません。"}
	var info = PATHS[pathWho(s, p)].paths.get(path)
	if info == null:
		return {"ok": false, "message": "その道はありません。"}
	p.path = str(path)
	var raised := addWage(p, PATH_WAGE)
	p.storyTurn = s.turn
	var part: Dictionary = roomParts[info.parts[0]]
	return {"ok": true, "part": info.parts[0], "message": "%sは「%s」の道を歩き始めた。ダンジョンに「%s」を置けるようになった！%s" % [p.name, info.name, String(part.name).trim_suffix(" →"), raised]}

# 紹介の応募（ゴブリン・魔女。男女1名ずつ＝ユーザー指示）：会話 <who>Meet のあと、その人がまだ社員でなければ、募集の応募者に かならず来る（魔力の条件なし）
const STORY_COST := 0.5  # 紹介なので、採用費は半分（ユーザー指示。早い時期の重さをへらす）
static func storyApplicant(who: String) -> Dictionary:
	var c := applicant(PATHS[who].person, "story")
	c.cost = js_round(c.cost * STORY_COST)
	c.power = 0
	return c

# ----- 募集（ユーザー指示：社員は募集してから応募が来る） -----
# 「募集を出す」と RECRUIT_FEE 魔貨（採用費）。次の月に応募者（candidatePool の3人）が来て、その月のあいだだけ採用できる
const RECRUIT_FEE := 3
# 「うわさの魔族」からは、募集のお金がいらない
const RUMOR_RANK := 1
static func recruitFee(s: Dictionary) -> int:
	return 0 if int(s.lord.rank) >= RUMOR_RANK else RECRUIT_FEE

static func recruitOpen(s: Dictionary) -> bool:
	var h = s.get("hired")
	return h is Dictionary and int(h.get("posted", 0)) > 0 and s.turn == int(h.posted) + 1

static func recruitPending(s: Dictionary) -> bool:
	var h = s.get("hired")
	return h is Dictionary and int(h.get("posted", 0)) == s.turn

static func postRecruit(s: Dictionary) -> Dictionary:
	if locked(s):
		return {"ok": false, "message": "月末を終えてから 募集を出そう。"}
	if recruitPending(s):
		return {"ok": false, "message": "今月はもう募集を 出しました。来月、応募者が来ます。"}
	var fee := recruitFee(s)
	if s.maka < fee:
		return {"ok": false, "message": "募集を出すには %s魔貨いります。" % js_str(fee)}
	s.maka -= fee
	s.hired.posted = s.turn
	return {"ok": true, "message": "社員の募集を出しました（%s）。来月、応募者がやって来ます。" % ("%s魔貨" % js_str(fee) if fee else "ただ")}

static func hireTaken(s: Dictionary, index) -> bool:
	var h = s.get("hired")
	var pool := candidatePool(s)
	return h is Dictionary and h.get("turn") == s.turn and is_int(index) and index >= 0 and index < pool.size() and h.taken.has(pool[int(index)].who)

static func hire(s: Dictionary, index) -> Dictionary:
	if locked(s):
		return {"ok": false, "message": "月末を終えてから 採用しよう。"}
	if not recruitOpen(s):
		return {"ok": false, "message": "応募者がいません。まず募集を出すと、次の月に応募者が来ます。"}
	var pool := candidatePool(s)
	var spec = pool[int(index)] if is_int(index) and index >= 0 and index < pool.size() else null
	if spec == null:
		return {"ok": false, "message": "採用候補を 選んでください。"}
	if hireTaken(s, index):
		return {"ok": false, "message": "%sはもう入社しました。来月また新しい 候補が来ます。" % spec.name}
	if _lord_power(s) < spec.power:
		return {"ok": false, "message": "%sは、魔力が%sになると 来てくれます（今魔力%s）。ヴィータを 取り込んで 魔力を上げよう。" % [spec.race, js_str(spec.power), js_str(_lord_power(s))]}
	if s.maka < spec.cost:
		return {"ok": false, "message": "採用するお金が 足りません。"}
	var name: String = spec.name
	for q in s.people:
		if q.name == spec.name:
			name = spec.name + js_str(s.nextId)
			break
	var sp: Dictionary = spec.duplicate()
	sp.name = name
	var p := makePerson(s, sp)
	s.maka -= spec.cost
	s.people.append(p)
	if s.hired.turn != s.turn:
		s.hired = {"turn": s.turn, "taken": [], "posted": int(s.hired.get("posted", 0))}
	s.hired.taken.append(spec.who)
	return {"ok": true, "person": p, "message": "%sが入社しました。まだ待機中です（好きな仕事：%s）。" % [p.name, likeName(p.likes)]}

static func assign(s: Dictionary, id, dungeonId, role) -> Dictionary:
	if locked(s) or person(s, id) == null:
		return {"ok": false, "message": "今は任命できません。"}
	if id is String and id == LORD_ID and truthy(role) and (role != "boss" or not truthy(dungeonId)):
		return {"ok": false, "message": "ヴェルが つける役職は、ボスだけです。"}
	if tripAway(s, id):
		return {"ok": false, "message": "%sは探索に出ています。帰ってきてから 任命しよう。" % person(s, id).name}
	var target: Variant = find_dungeon(s, dungeonId) if truthy(dungeonId) else null
	var dept = role if not truthy(dungeonId) and DEPT_IDS.has(role) else null
	var general: bool = not truthy(dungeonId) and role == "general"
	if general and not generalOpen(s):
		return {"ok": false, "message": "総務部はまだありません。"}
	if general and not s.general.has(id) and s.general.size() >= GENERAL_SEATS:
		return {"ok": false, "message": "総務部の席は %dつまでです。だれかを待機にもどそう。" % GENERAL_SEATS}
	if general and s.general.has(id):
		return {"ok": true, "message": "すでに総務部にいます。"}
	if truthy(dungeonId) and (target == null or not ROLES.has(role)):
		return {"ok": false, "message": "任命先を 確認してください。"}
	if target != null and role == "host" and not (target.get("inn") is Dictionary and target.inn.built):
		return {"ok": false, "message": "先に、そのダンジョンの そばに宿を 建てよう。"}
	for d in s.dungeons:
		for r in ROLES:
			if d.get(r + "Id") == id:
				d[r + "Id"] = null
	for k in DEPT_IDS:
		if s.depts.get(k) == id:
			s.depts[k] = null
	s.general = s.general.filter(func(g): return g != id)
	var had := false  # 前の人がいたか
	if target != null:
		had = target.get(role + "Id") != null
		target[role + "Id"] = id
	if dept != null:
		had = s.depts.get(dept) != null
		s.depts[dept] = id
	if general:
		s.general.append(id)
	derive(s)
	var nm: String = person(s, id).name
	var msg: String
	if target != null: msg = "%sを%sに任命しました。%s" % [nm, target.name, "前任者は待機しています。" if had else ""]
	elif dept != null: msg = "%sを%sの担当に 任命しました。%s" % [nm, DEPTS[dept].name, "前の担当は 待機しています。" if had else ""]
	elif general: msg = "%sを総務部に入れました。" % nm
	else: msg = "%sは待機になりました。" % nm
	return {"ok": true, "message": msg}

# ----- 月給が上がる決まり（ユーザー指示 2026-12-22）：育つほど人件費も上がる -----
# Lv3・5・7・9で+1（採用候補の月給と同じ上がり方）、はじめての資格で+1（級が上がっても ふえない）、道をえらぶと+1
const PATH_WAGE := 1

static func levelWage(level) -> int:
	return int((int(level) + 1) / 2.0)

# つぎのLvで上がる月給（上がらないなら 0）
static func nextRaise(p: Dictionary) -> int:
	return levelWage(int(p.level) + 1) - levelWage(p.level) if p.level < 10 else 0

static func addWage(p: Dictionary, n: int) -> String:
	if n <= 0:
		return ""
	p.wage += n
	return "月給は%s魔貨に 上がります。" % js_str(p.wage)

# Lvを1つ上げたあとに よぶ
static func raiseForLevel(p: Dictionary) -> String:
	return addWage(p, levelWage(p.level) - levelWage(int(p.level) - 1))

# ===== 社員の成長（ユーザーの決定 2026-12-25） =====
# 勝ち負けではなく「1か月 働いたこと」で育つ。弱い魔族も、向いた仕事・見習い（サブボス）・負けた経験で追いつける。
# 経験が Lv×12 たまると Lvが上がる（主人公の魔力で決まる上限まで。上限のあいだは、1つ分までためておける）
const XP_PER_LEVEL := 12
const WORK_XP := 10          # 店の役職・部の担当・総務部：1か月 働いた分
const BOSS_XP := 6           # ボスを務めた分の上乗せ
const TOUGH_XP := 2          # ボス：冒険者の平均Lvが自分より高い分（Lv1つにつき）
const TOUGH_XP_MAX := 10
const LOSS_XP := 6           # くやしい経験：倒されかけて けがをした月（けがで休む月は0なので、わざと負けても得にならない）
const SAFE_XP_PER := 10      # 上手に帰した客が この人数で+1
const SAFE_XP_MAX := 3
const APPRENTICE_XP := 3     # 見習い（サブボス）：ボスのLvが自分より高い分（Lv1つにつき）
const APPRENTICE_XP_MAX := 9
const CATCH_UP := 0.1        # 会社でいちばん高いLvとの差1つにつき、入る経験が1割ふえる
const CATCH_UP_MAX := 0.5
const TRAIN_XP := 12         # 研修：1人につき月1回

# 経歴：役職ごとに、何か月 働いたか（幹部への道の土台。p.career）
static var CAREER_IDS: Array = ROLES + DEPT_IDS + ["general", "trip"]

static func careerName(role: String) -> String:
	return ROLE_NAMES[role] if ROLE_NAMES.has(role) else "総務部" if role == "general" else "探索" if role == "trip" else str(DEPTS[role].name)

# 長く働いた順に [役職, 月の数]
static func careerList(p: Dictionary) -> Array:
	var out: Array = CAREER_IDS.filter(func(k): return p.career.has(k)).map(func(k): return [k, int(p.career[k])])
	var order := {}
	for i in out.size():
		order[out[i][0]] = i
	out.sort_custom(func(a, b): return a[1] > b[1] if a[1] != b[1] else order[a[0]] < order[b[0]])
	return out

static func emptyGain() -> Dictionary:
	return {"xp": 0, "up": 0, "why": ""}

static func validGrowth(p: Dictionary, turn) -> bool:
	var g = p.get("gain")
	for k in ["tries", "career"]:
		if not (p.get(k) is Dictionary) or p[k].keys().any(func(id): return not (LICENSE_IDS if k == "tries" else CAREER_IDS).has(id) or not is_int(p[k][id]) or p[k][id] < 1):
			return false
	return is_int(p.get("trainTurn")) and p.trainTurn >= 0 and p.trainTurn <= (turn if is_int(turn) else 1e9) \
		and g is Dictionary and is_int(g.get("xp")) and g.xp >= 0 and is_int(g.get("up")) and g.up >= 0 and g.get("why") is String

static func xpNeed(p: Dictionary) -> int:
	return int(p.level) * XP_PER_LEVEL

# 経験を足して、上がったLvの数を返す（月給も上がる）
static func addXp(s: Dictionary, p: Dictionary, n) -> int:
	var cap := levelCap(_lord_power(s))
	if p.level >= 10:
		p.xp = 0
		return 0
	p.xp += n
	var up := 0
	while p.level < cap and p.xp >= xpNeed(p):
		p.xp -= xpNeed(p)
		p.level += 1
		raiseForLevel(p)
		up += 1
	p.xp = 0 if p.level >= 10 else mini(int(p.xp), xpNeed(p))
	return up

# その月の働きで入る経験。work＝店ごとの記録 {店のid: {open, level（冒険者の平均Lv）, hurt, safe, fighter（ボスを務めた社員のid）}}
static func workXp(s: Dictionary, p: Dictionary, work: Dictionary) -> Dictionary:
	var n := 0.0
	var role := ""
	var why: Array = []
	for id in work:
		var w: Dictionary = work[id]
		if not w.open or w.fighter != p.id:
			continue
		n = WORK_XP + BOSS_XP
		role = "boss"
		why.append("ボスを務めた")
		var tough := clampf((float(w.level) - p.level) * TOUGH_XP, 0, TOUGH_XP_MAX)
		if tough >= 1:
			n += tough
			why.append("強い冒険者と戦った")
		if w.hurt:
			n += LOSS_XP
			why.append("くやしい経験")
		n += mini(SAFE_XP_MAX, int(int(w.safe) / SAFE_XP_PER))
	if why.is_empty() and not truthy(p.get("injury")):
		var job = assignment(s, p.id)
		if job != null and job.role != "boss" and (job.dungeon == null or work.get(job.dungeon.id, {}).get("open", false)):
			n = WORK_XP
			role = job.role
			why.append("見習いをした" if job.role == "subBoss" else "探索した" if role == "trip" else "働いた")
			var boss = person(s, job.dungeon.bossId) if job.role == "subBoss" else null
			if boss != null:
				n += clampf((boss.level - p.level) * APPRENTICE_XP, 0, APPRENTICE_XP_MAX)
	if n > 0:
		var top: float = p.level
		for q in s.people:
			top = maxf(top, q.level)
		if top > p.level:
			n *= 1 + minf(CATCH_UP_MAX, (top - p.level) * CATCH_UP)
			why.append("先輩を追いかけた")
	if n > 0:
		n *= Staff.QUICK_XP if hasTrait(p, "quick") else Staff.SLOW_XP if hasTrait(p, "slow") else 1.0
		var at = assignment(s, p.id)
		if at != null and at.dungeon != null and ROLES.any(func(r): return at.dungeon.get(r + "Id") != p.id and hasTrait(person(s, at.dungeon.get(r + "Id")), "teach")):
			n *= Staff.TEACH_XP
			why.append("教わった")
	return {"xp": int(js_round(n)), "why": "・".join(why), "role": role}

# 月末：全員の経験をまとめて出してから足す（先に上がった人で、あとの人の計算が変わらないように）
static func growMonth(s: Dictionary, work: Dictionary) -> void:
	var gains: Array = s.people.map(func(p): return workXp(s, p, work))
	for i in s.people.size():
		var p: Dictionary = s.people[i]
		p.gain = {"xp": gains[i].xp, "why": gains[i].why, "up": addXp(s, p, gains[i].xp)}
		if gains[i].role != "":
			p.career[gains[i].role] = int(p.career.get(gains[i].role, 0)) + 1

static func trainCost(p: Dictionary) -> int:
	return 8 + int(p.level) * 4

static func train(s: Dictionary, id) -> Dictionary:
	var p = person(s, id)
	var cap := levelCap(_lord_power(s))
	var nxt = nextLevelCap(_lord_power(s))
	if p != null and p.level >= cap and cap < 10:
		return {"ok": false, "message": "今の魔力では Lv%dまでしか 育てられません。魔力%sで Lv%sまで 育てられます。" % [cap, js_str(nxt.power), js_str(nxt.level)]}
	if p != null and tripAway(s, p.id):
		return {"ok": false, "message": "%sは探索に出ています。" % p.name}
	if p != null and p.trainTurn == s.turn:
		return {"ok": false, "message": "%sは今月もう研修を 受けました。" % p.name}
	if locked(s) or p == null or p.id == LORD_ID or p.level >= 10 or s.maka < trainCost(p):
		return {"ok": false, "message": "研修の費用か レベル上限を 確認してください。"}
	s.maka -= trainCost(p)
	p.trainTurn = s.turn
	var wage: float = p.wage
	if addXp(s, p, TRAIN_XP):
		return {"ok": true, "message": "%sが研修で Lv%sになりました。%s" % [p.name, js_str(p.level), "月給は%s魔貨に 上がります。" % js_str(p.wage) if p.wage > wage else ""]}
	return {"ok": true, "message": "%sが研修を受けました（経験+%d。あと%dでLv%d）。" % [p.name, TRAIN_XP, xpNeed(p) - int(p.xp), int(p.level) + 1]}

static func salary(s: Dictionary, d: Dictionary) -> float:
	var n := 0.0
	for r in ROLES:
		var p = person(s, d.get(r + "Id"))
		n += or0(p.get("wage")) if p != null else 0.0
	return n

static func subBossPower(s: Dictionary, d: Dictionary) -> float:
	var p = person(s, d.get("subBossId"))
	return maxf(1, 6 + p.level * 3 + (statOf(p, "str") - 5)) if p != null and not truthy(p.get("injury")) else 0.0

static func bossPower(p) -> float:
	return maxf(1, (p.level + (statOf(p, "str") - 5) * 0.2 + (0.5 if likesJob(p, "boss") else 0.0)) * (Staff.WEAK_BOSS if hasTrait(p, "weak") else 1.0)) if p != null else 0.0

# ボスの交代：ボスがけがで休むあいだ、店は閉めず、代わりの魔族がボスを務める（労務への配慮。休むのも仕事）。
# 代わり：非番の魔族（店の役職も部の担当もない元気な社員と、まだ公開していない店のボス）の いちばん強い人 → その店のサブボス → だれもいなければ臨時の代役（弱い）。
# 店の順に決めるので、1人が2つの店をかけもちしない。保存しない（毎回 社員の状態から出す）。
# 答え：{"person": 社員かnull, "name", "power", "sub": サブボスが上がったか}。ボスが元気・いないときは null
const STAND_IN_POWER := 1.0
static func standIn(s: Dictionary, d: Dictionary):
	var taken := {}
	for e in s.dungeons:
		var boss = person(s, e.get("bossId"))
		if boss == null or not truthy(boss.get("injury")) or not truthy(e.get("opened")):
			continue
		var best = null
		for p in s.people:
			if taken.has(p.id) or truthy(p.get("injury")) or not _off_duty(s, p.id):
				continue
			if best == null or bossPower(p) > bossPower(best):
				best = p
		var cover := {"person": null, "name": "臨時の代役", "power": STAND_IN_POWER, "sub": false}
		var sub = person(s, e.get("subBossId"))
		if best != null:
			cover = {"person": best, "name": best.name, "power": bossPower(best), "sub": false}
		elif sub != null and not truthy(sub.get("injury")) and not taken.has(sub.id):
			cover = {"person": sub, "name": sub.name, "power": bossPower(sub), "sub": true}
		if cover.person != null:
			taken[cover.person.id] = true
		if e.id == d.id:
			return cover
	return null

# 非番：どの役職にもついていないか、まだ公開していない店のボス
static func _off_duty(s: Dictionary, id) -> bool:
	var a = assignment(s, id)
	return a == null or (a.role == "boss" and a.dungeon != null and not truthy(a.dungeon.get("opened")))

static func managerUpkeep(s: Dictionary, d: Dictionary) -> float:
	var p = person(s, d.get("managerId"))
	return clamp_(0.7 - 0.02 * (statOf(p, "wis") - 5), 0.55, 0.8) if p != null else 1.0


# 種族ごとの製作の得意（製作部・しかけ）
const NO_SKILL := {"name": "見ならい", "shapes": ["ring"], "forge": [], "hint": "小さな指輪なら作れる"}

static func craftSkill(race) -> Dictionary:
	return craftSkills.get(race, NO_SKILL)

# ----- 配下の数と称号（任命で変わるので、社員の段に置く） -----
static func followers(s: Dictionary) -> float:
	var n := 0.0
	for p in s.people:
		if assignment(s, p.id) != null:
			n += 10
	for d in s.dungeons:
		var g = d.get("garrison")
		if g is Dictionary:
			for k in g:
				n += g[k]
	return n

# 称号の条件（改善指示1-3）：魔力と配下のほかに、上の称号は 店の評判（公開中の店の★の平均）・会社のもうけ（累計）・
# 倒れる割合のちょうどよさ（会社の累計。倒しすぎも、まったく倒さないのもだめ）がいる。倒す数だけでは上がらない
const RANK_TERMS := {3: {"rating": 3.2}, 4: {"rating": 3.3}, 5: {"rating": 3.4, "profit": 150}, 6: {"rating": 3.4, "profit": 220}, 7: {"rating": 3.5, "profit": 300, "kill": [0.03, 0.3]},
	8: {"rating": 3.6, "profit": 400, "kill": [0.03, 0.3]}, 9: {"rating": 3.8, "profit": 500, "kill": [0.03, 0.3], "guard": 1}}

static func companyRating(s: Dictionary) -> float:
	var open: Array = s.dungeons.filter(func(d): return truthy(d.get("opened")))
	if open.is_empty():
		return 0.0
	var sum := 0.0
	for d in open:
		sum += float(d.rating)
	return js_round(sum / open.size() * 10) / 10.0

static func companyKillShare(s: Dictionary) -> float:
	var st = s.get("stats")
	return float(st.souls) / float(st.visitors) if st is Dictionary and or0(st.get("visitors")) > 0 else 0.0

# 称号 i の条件ひとつずつ：{label, ok, now, need}（画面の「あと何が足りないか」にも使う）
static func rankNeeds(s: Dictionary, i: int) -> Array:
	var r: Dictionary = ranks[i]
	var power := _lord_power(s)
	var count := followers(s)
	var out: Array = [{"id": "power", "label": "魔力", "ok": power >= r.power, "now": js_str(power), "need": js_str(r.power)},
		{"id": "followers", "label": "配下", "ok": count >= r.followers, "now": js_str(count), "need": js_str(r.followers)}]
	var t: Dictionary = RANK_TERMS.get(i, {})
	if t.has("rating"):
		var rt := companyRating(s)
		out.append({"id": "rating", "label": "ダンジョンの口コミ", "ok": rt >= t.rating, "now": "★%.1f" % rt, "need": "★%.1f" % t.rating})
	if t.has("profit"):
		var p := float(or0(s.get("cumulativeProfit")))
		out.append({"id": "profit", "label": "会社のもうけ", "ok": p >= t.profit, "now": js_str(p), "need": js_str(t.profit)})
	if t.has("kill"):
		var k := companyKillShare(s)
		out.append({"id": "kill", "label": "倒れる割合", "ok": k >= t.kill[0] and k <= t.kill[1], "now": "%d%%" % int(js_round(k * 100)), "need": "%d〜%d%%" % [int(js_round(t.kill[0] * 100)), int(js_round(t.kill[1] * 100))]})
	if t.has("guard"):
		var g := int(s.throne.guard) if s.get("throne") != null else 0
		out.append({"id": "guard", "label": "魔王城", "ok": g >= t.guard, "now": "守りきった" if g >= t.guard else "まだ守りきっていない" if castleLevel(s) >= MAOU_CASTLE else "まだない", "need": "ヴェルがボスで1か月守りきる"})
	return out

static func rankFor(s: Dictionary) -> int:
	var r := 0
	for i in ranks.size():
		if rankNeeds(s, i).all(func(n): return n.ok):
			r = i
	return r

# 称号ひとつ上がるごとに、名が知れて客が少しふえる（改善指示1-3：取り込んで育つと、店にも効く）
const RANK_VISIT := 0.05
# 称号の効き目の大きさ（0〜5）：称号を6つから10にふやしたとき（2026-12-26）、最後の合計が変わらないよう、1つを半分ずつに分けた
static func rankStep(rank) -> float:
	return (int(rank) + 1) / 2.0 if int(rank) > 0 else 0.0

static func lordStep(s: Dictionary) -> float:
	var l = s.get("lord")
	return rankStep(or0(l.get("rank"))) if l is Dictionary else 0.0

static func rankVisitFactor(s: Dictionary) -> float:
	return (1 + RANK_VISIT * lordStep(s)) * castleFactor(s)

# ===== 本社（小屋 → 屋敷 → …）。s.castle＝いまの段階 =====
static func castleKnown(s: Dictionary) -> bool:
	return s.talksSeen.has("manorPlan") or castleLevel(s) > 0

static func castleLevel(s: Dictionary) -> int:
	return int(or0(s.get("castle")))

static func validCastle(s: Dictionary) -> bool:
	return is_int(s.get("castle")) and s.castle >= 0 and s.castle < CASTLES.size()

static func castleFactor(s: Dictionary) -> float:
	return 1.0 + float(CASTLES[castleLevel(s)].up)

# けがで休む月（屋敷に社員の部屋があると短い。いちばん短くて1か月）
static func restMonths(s: Dictionary, months: int) -> int:
	return maxi(1, months - int(CASTLES[castleLevel(s)].rest))

# つぎの段階を建てられるようになる会話を見たか
static func castleReady(s: Dictionary) -> bool:
	var c = nextCastle(s)
	return c != null and s.talksSeen.has(c.talk)

# ----- 玉座の間（ユーザーの決定 2026-12-25、実装 2026-12-26）：城ができると、ヴェルを1つの店のボスに置ける -----
# Lvは称号で決まる（育たない・研修もない）。月給は0。客を強くする（LORD_LURE）。けがの休みは社員と同じ。
const THRONE_CASTLE := 2
const MAOU_CASTLE := 3   # 魔王城の段階。場所は、建てかえたあとに地図でえらぶ
# 魔王城の場所をえらべるか（建てかえずみで、まだ地図にない）
static func maouSite(s: Dictionary) -> bool:
	return castleLevel(s) >= MAOU_CASTLE and not s.dungeons.any(is_maou)

const THRONE_LEVEL := 3  # 称号の番号に足すと、ヴェルのLv（魔将9・大魔将10・魔王候補11・魔王12）
const LORD_LURE := 1  # ヴェルがボスの店は、客のLvがこれだけ上がる
static func throneLevel(s: Dictionary) -> int:
	return int(s.lord.rank) + THRONE_LEVEL

static func newThrone(s: Dictionary) -> Dictionary:
	return {"id": LORD_ID, "who": "", "name": "ヴェル", "race": "魔王の一族", "level": throneLevel(s), "xp": 0, "injury": 0, "absence": 0, "wage": 0, "likes": "boss", "licenses": [],
		"stats": {"str": 9, "wis": 6, "cha": 6, "dex": 6, "agi": 6}, "months": 0, "guard": 0}

# ヴェルがボスとして出ている店か（けがで休む月は、うわさも止まる）
static func throneHere(s: Dictionary, d: Dictionary) -> bool:
	return d.get("bossId") is String and d.bossId == LORD_ID and s.get("throne") != null and not truthy(s.throne.injury)

static func validThrone(s: Dictionary) -> bool:
	if not s.has("throne"):
		return false
	var t = s.throne
	if s.castle < THRONE_CASTLE or t == null:
		return s.castle < THRONE_CASTLE and t == null
	if not (t is Dictionary) or not is_int(t.get("injury")) or t.injury < 0 or t.injury > 12 or not is_int(t.get("absence")) or t.absence < 0 or not is_int(t.get("months")) or t.months < 0 or not is_int(t.get("guard")) or t.guard < 0 or t.guard > t.months:
		return false
	var want := newThrone(s)
	for k in ["injury", "absence", "months", "guard"]:
		want[k] = t[k]
	return t == want

# つぎの段階（なければ null）
static func nextCastle(s: Dictionary):
	var n := castleLevel(s) + 1
	return CASTLES[n] if n < CASTLES.size() else null

static func buildCastle(s: Dictionary) -> Dictionary:
	var c = nextCastle(s)
	if locked(s) or c == null or not castleReady(s):
		return {"ok": false, "message": "今は本社を 建てかえられません。"}
	if int(s.lord.rank) < int(c.rank):
		return {"ok": false, "message": "%sを建てるには、称号「%s」が必要です。" % [c.name, ranks[c.rank].name]}
	if s.maka < c.maka:
		return {"ok": false, "message": "%sを建てるには %s魔貨が必要です。" % [c.name, js_str(c.maka)]}
	if or0(s.get("gold")) < c.gold:
		return {"ok": false, "message": "%sを建てるには %sゴールドが 必要です。両替所で用意しよう。" % [c.name, js_str(c.gold)]}
	s.maka -= c.maka
	if c.gold:
		s.gold = int(s.gold) - int(c.gold)
	s.castle = castleLevel(s) + 1
	if s.castle == THRONE_CASTLE:
		s.throne = newThrone(s)
	return {"ok": true, "message": "本社を「%s」に建てかえた！" % c.name}

# ヴィータを取り込むと何が近づくか（両替所で見せる）：次に雇える種族・ボスのLvの上限・次の称号
static func growthPreview(s: Dictionary) -> Array:
	var power := _lord_power(s)
	var out: Array = []
	var race = null
	for c in candidates:
		if c.power > power and (race == null or c.power < race.power):
			race = c
	if race != null:
		out.append("魔力%sで「%s」を雇える" % [js_str(race.power), race.race])
	var cap = nextLevelCap(power)
	if cap != null:
		out.append("魔力%sでボスのLvの上限が%sに" % [js_str(cap.power), js_str(cap.level)])
	var n := int(s.lord.rank) + 1
	if n < ranks.size() and ranks[n].power > power:
		out.append("魔力%sで称号「%s」に近づく" % [js_str(ranks[n].power), ranks[n].name])
	return out

static func updateRank(s: Dictionary) -> int:
	s.lord.rank = maxi(int(s.lord.rank), rankFor(s))
	if s.get("throne") != null:
		s.throne.level = throneLevel(s)
	return s.lord.rank

static func derive(s: Dictionary) -> void:
	updateRank(s)
	for d in s.dungeons:
		var p = person(s, d.get("bossId"))
		d.bossState = p if p != null else {"name": "ボス不在", "level": 1, "xp": 0, "injury": 0, "absence": 0}
