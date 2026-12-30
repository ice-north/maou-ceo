extends RefCounted
# 経営の判断（company_core.gd）のいちばん下の段：表の名前と、小さな道具（JS と同じ答えにするため）。
# company_core.gd は 次の順に extends でつながる（下の段の関数は上の段からそのまま呼べる。外からは Core.関数名 で呼ぶ）：
#   company_base.gd → company_rooms.gd → company_staff.gd → company_economy.gd → company_growth.gd → company_trip.gd → company_core.gd
# 上の段の関数を下の段から呼ぶとエラーになるので、新しい関数は それを使う段か、それより上の段に置く。

const D = preload("res://scripts/core/core_data.gd")
const Staff = preload("res://scripts/core/staff_roster.gd")
const ROSTER = Staff.ROSTER
const TRAITS = Staff.TRAITS
const JsMath = preload("res://scripts/core/js_math.gd")
# 表は core_data.gd（company-core.js から自動で作る）
const dungeonSizes = D.dungeonSizes
const FIRST_BUILD = D.FIRST_BUILD
const MAX_SIZE = D.MAX_SIZE
const dungeonKinds = D.dungeonKinds
const LUXURY_JOY = D.LUXURY_JOY
const RUIN_AWARENESS = D.RUIN_AWARENESS
const roomParts = D.roomParts
const PART_STEPS = D.PART_STEPS
const LICENSES = D.LICENSES
const LICENSE_IDS = D.LICENSE_IDS
const DANGER_STEPS = D.DANGER_STEPS
const STORE_ROLES = D.STORE_ROLES
const ROLE_SYNERGY = D.ROLE_SYNERGY
const SPRING_NEAR = D.SPRING_NEAR
const ENTRANCE_COST = D.ENTRANCE_COST
const TEMPLATE_COST = D.TEMPLATE_COST
const SIMPLE_TEMPLATE_COST = D.SIMPLE_TEMPLATE_COST
const DIG_COST = 1  # 壁を1マス掘るお金（魔貨）。建物への投資になり、毎月へっていく（減価償却）
const BEGINNER_MONTHS = D.BEGINNER_MONTHS
const MONSTER_MARKET_FROM = D.MONSTER_MARKET_FROM
const MONSTER_NEWS_FROM = D.MONSTER_NEWS_FROM
const MARKET_KINDS = D.MARKET_KINDS
const SOUL_NEWS_FROM = D.SOUL_NEWS_FROM
const LIKE_IDS = D.LIKE_IDS
const JOB_STAT = D.JOB_STAT
const CANDIDATE_COUNT = D.CANDIDATE_COUNT
const GUARD_MAX = D.GUARD_MAX
const BOOKS_SALE = D.BOOKS_SALE
const SECRETARY = D.SECRETARY
const STATS = D.STATS
const STAT_IDS = D.STAT_IDS
const raceStats = D.raceStats
const DEPT_STAT = D.DEPT_STAT
const GENERAL_SEATS = D.GENERAL_SEATS
const MONTH_THEMES = D.MONTH_THEMES
const DEPT_RESEARCH_MAX = D.DEPT_RESEARCH_MAX
const GRADE_S = D.GRADE_S
const RIVAL = D.RIVAL
const survey = D.survey
const DEPTS = D.DEPTS
const DEPT_IDS = D.DEPT_IDS
const deptSkills = D.deptSkills
const craftSkills = D.craftSkills
const CRAFT_SOUL_LEVELS = D.CRAFT_SOUL_LEVELS
const craftShapes = D.craftShapes
const craftSouls = D.craftSouls
const craftColors = D.craftColors
const FORGE_MAX = D.FORGE_MAX
const forgeParts = D.forgeParts
const forgeCosts = D.forgeCosts
const bookAccounts = D.bookAccounts
const BOOK_YEAR = D.BOOK_YEAR
const LIMIT_MONTHS = D.LIMIT_MONTHS
const MAX_MONTHS = D.MAX_MONTHS
const DEPRECIATION = D.DEPRECIATION
const levelCaps = D.levelCaps
const chestItems = D.chestItems
const CHEST_IDS = D.CHEST_IDS
const ranks = D.ranks
const CASTLES = D.CASTLES
const VITA = D.VITA
const VITA_TIER = D.VITA_TIER
const rumor = D.rumor
const sweetZone = D.sweetZone
const candidates = D.candidates
const scenarios = D.scenarios
const monsterRoles = D.monsterRoles
const GRID_W := 50
const GRID_H := 50
const GRID_CELLS := GRID_W * GRID_H

# ===== 小さな道具（JS と同じ答えにするため） =====
static func js_round(x: float) -> float:
	return floor(x + 0.5)

static func clamp_(n: float, lo: float, hi: float) -> float:
	return maxf(lo, minf(hi, n))

# JS の String(数) と同じ文字にする（1.0 は "1"）
static func js_str(v) -> String:
	if typeof(v) == TYPE_FLOAT and v == floor(v) and absf(v) < 1e15:
		return str(int(v))
	return str(v)

static func imul(a: int, b: int) -> int:
	a &= 0xFFFFFFFF
	b &= 0xFFFFFFFF
	return ((a & 0xFFFF) * (b & 0xFFFF) + ((((a >> 16) * (b & 0xFFFF) + (a & 0xFFFF) * (b >> 16)) & 0xFFFF) << 16)) & 0xFFFFFFFF

static func hashText(text: String) -> int:
	var h := 2166136261
	for i in text.length():
		h ^= text.unicode_at(i) & 0xFFFF
		h = imul(h, 16777619)
	return h & 0xFFFFFFFF

# JS の「真っぽい」と同じ：null・""・0・false はうそ、ほかは本当（空の配列・辞書も本当）
static func truthy(v) -> bool:
	match typeof(v):
		TYPE_NIL: return false
		TYPE_BOOL: return v
		TYPE_INT, TYPE_FLOAT: return v != 0
		TYPE_STRING, TYPE_STRING_NAME: return v != ""
	return true

static func is_int(v) -> bool:
	return (typeof(v) == TYPE_INT) or (typeof(v) == TYPE_FLOAT and v == floor(v) and absf(v) <= 9007199254740991.0)

static func locked(s: Dictionary) -> bool:
	return truthy(s.get("outcome")) or truthy(s.get("settlement"))

# ヴェルは社員名簿（people）に入れない。城の「玉座の間」ができると s.throne に入り、ボスにだけ置ける（company_staff.gd の newThrone）
const LORD_ID := "vel"

static func person(s: Dictionary, id):
	if id is String and id == LORD_ID:
		return s.get("throne")
	for p in s.people:
		if p.id == id:
			return p
	return null

static func find_dungeon(s: Dictionary, id):
	for d in s.dungeons:
		if d.id == id:
			return d
	return null

# 数の配列に、その数が入っているか（Godot の has は 1 と 1.0 を別とみなすので）
static func has_val(arr: Array, v) -> bool:
	for x in arr:
		if typeof(x) == typeof(v) or (typeof(x) in [TYPE_INT, TYPE_FLOAT] and typeof(v) in [TYPE_INT, TYPE_FLOAT]):
			if x == v:
				return true
	return false

static func js_num(v) -> float:
	return float(v) if typeof(v) in [TYPE_INT, TYPE_FLOAT] else 0.0

# JS の (v||0)
static func or0(v) -> float:
	return float(v) if typeof(v) in [TYPE_INT, TYPE_FLOAT] and not is_nan(v) else 0.0

static func hash01(a, b, c) -> float:
	var h := imul(int(a), 374761393) ^ imul(int(b), 668265263) ^ imul(int(c), 1274126177)
	h = imul(h ^ (h >> 13), 1274126177)
	h ^= h >> 16
	return float(h & 0xFFFFFFFF) / 4294967296.0

static func _lord_power(s: Dictionary) -> float:
	var l = s.get("lord")
	return or0(l.get("power")) if l is Dictionary else 0.0

static var _re_cache := {}
static func re_test(pattern: String, text) -> bool:
	if not (text is String):
		text = js_str(text)
	var r: RegEx = _re_cache.get(pattern)
	if r == null:
		r = RegEx.new()
		r.compile(pattern)
		_re_cache[pattern] = r
	return r.search(text) != null
