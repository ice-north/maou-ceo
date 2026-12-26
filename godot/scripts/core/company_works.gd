extends "res://scripts/core/company_trip.gd"
# 数か月かかる仕事（ユーザーの決定 2026-12-26）：工事・研究・人の3つの列と、うわさの広がり。
# 列で同時に進められるのは1つ。次の1つを予約できる。中身を動かすのは game_core.gd の startWork・worksMonth。
# 保存は s.works（版64）：{"build"・"study"・"people": {"now": 仕事か null, "next": 予約か null}, "news": [できた知らせ]}

const WORK_LANES := {
	"build": {"name": "工事", "idle": "あいています"},
	"study": {"name": "研究", "idle": "あいています"},
	"people": {"name": "人", "idle": "講習や探索に出せます"},
}
const WORKS_FROM := 4  # この月から、月数がかかる（はじめの3か月は、すぐにできあがる）
# op＝仕事の名前。asset＝できるまでのお金を「工事中の建物」として持ち物にかぞえる
const WORK_OPS := {
	"buildAt": {"lane": "build", "book": "capex", "asset": true},
	"expand": {"lane": "build", "book": "capex", "asset": true},
	"digBelow": {"lane": "build", "book": "capex", "asset": true},
	"buildInn": {"lane": "build", "book": "innOpen"},
	"buildSpa": {"lane": "build", "book": "innOpen"},
	"buildHerbBath": {"lane": "build", "book": "innOpen"},
	"buildCastle": {"lane": "build", "book": "castle"},
	"research": {"lane": "study", "book": "research"},
	"forgePart": {"lane": "study", "book": "research"},
	"beginExam": {"lane": "people", "book": "train"},
	"startTrip": {"lane": "people", "book": "trip"},
}
const PAID_KEYS := ["maka", "material", "vita", "gold"]

static func emptyWorks() -> Dictionary:
	return {"build": {"now": null, "next": null}, "study": {"now": null, "next": null}, "people": {"now": null, "next": null}, "news": []}

# かかる月数（ユーザーの決定の表）
static func workMonths(s: Dictionary, op: String, args: Array) -> int:
	match op:
		"buildAt": return 2 if args[2] == "dungeon" else 1
		"expand", "digBelow", "forgePart": return 2
		"buildCastle": return [3, 4, 5][clampi(castleLevel(s), 0, 2)]
		"research": return 1 if args[0] == "dept" else 2
		"beginExam": return 2 if LICENSES[args[1]].has("needs") else 1
		"startTrip": return int(TRIP_PLACES[args[0]].months)
	return 1

static func workTitle(s: Dictionary, op: String, args: Array) -> String:
	var d = find_dungeon(s, args[0]) if op in ["expand", "digBelow", "buildInn", "buildSpa", "buildHerbBath"] else null
	var at: String = d.name if d != null else ""
	match op:
		"buildAt": return {"farm": "魔物飼育場", "pharmacy": "魔導薬局"}.get(args[2], "%d店目" % (s.dungeons.size() + 1))
		"expand": return "%sを広げる" % at
		"digBelow": return "%sの下の階" % at
		"buildInn": return "%sの宿" % at
		"buildSpa": return "%sの温泉" % at
		"buildHerbBath": return "%sの薬湯" % at
		"buildCastle":
			var c = nextCastle(s)
			return "本社：%s" % c.name if c != null else "本社"
		"research": return {"type": "新しい魔物", "level": "魔物のレベル", "dept": "部署の研修"}[args[0]]
		"forgePart": return "しかけ：%s" % forgeParts[args[0]].name
		"beginExam":
			var p = person(s, args[0])
			return "%sの講習：%s" % [p.name if p != null else "社員", LICENSES[args[1]].name]
		"startTrip": return "探索：%s" % TRIP_PLACES[args[0]].name
	return op

# 列で いま進んでいる仕事（探索は s.trip から作る）。なければ null
static func workNow(s: Dictionary, lane: String):
	var now = s.works[lane].now
	if now == null and lane == "people" and s.trip != null:
		var total := int(TRIP_PLACES[s.trip.place].months)
		return {"op": "startTrip", "args": [s.trip.place, s.trip.who], "title": "探索：%s" % TRIP_PLACES[s.trip.place].name, "months": maxi(total, int(s.trip.left)), "left": int(s.trip.left)}
	if now == null:
		return null
	var out: Dictionary = now.duplicate()
	out.left = clampi(int(now.end) - int(s.turn), 1, int(now.months))
	return out

# 進んでいる・予約した同じ仕事があるか（args の先頭 n 個でくらべる）
static func workPending(s: Dictionary, op: String, head := []) -> bool:
	for lane in WORK_LANES:
		for j in [s.works[lane].now, s.works[lane].next]:
			if j != null and j.op == op and j.args.slice(0, head.size()) == head:
				return true
	return false

# 工事中の場所（地図の印と、ほかの建物を近くに建てないため）
static func workSites(s: Dictionary) -> Array:
	var out: Array = []
	for j in [s.works.build.now, s.works.build.next]:
		if j != null and j.op == "buildAt":
			out.append({"x": j.args[0], "y": j.args[1], "type": j.args[2], "kind": j.args[3], "reserved": j == s.works.build.next})
	return out

# 工事中の建物のねうち（貸借対照表の建物に足す）
static func workAssets(s: Dictionary) -> float:
	var n := 0.0
	var w = s.get("works")
	if w is Dictionary:
		for lane in WORK_LANES:
			var j = w[lane].now
			if j != null and WORK_OPS[j.op].get("asset", false):
				n += j.paid.maka + j.paid.material + j.paid.gold
	return n

static func _validJob(s: Dictionary, lane: String, j, running: bool) -> bool:
	if j == null:
		return true
	if not (j is Dictionary) or not WORK_OPS.has(j.get("op")) or WORK_OPS[j.op].lane != lane or not (j.get("title") is String) or j.title == "" or j.title.length() > 60 or not is_int(j.get("months")) or j.months < 1 or j.months > 5:
		return false
	var a = j.get("args")
	if not (a is Array) or not _validArgs(j.op, a):
		return false
	if not running:
		return j.size() == 4
	var paid = j.get("paid")
	return j.size() == 6 and j.op != "startTrip" and is_int(j.get("end")) and j.end >= 1 and j.end <= int(s.turn) + 5 and paid is Dictionary and paid.size() == PAID_KEYS.size() and PAID_KEYS.all(func(k): return typeof(paid.get(k)) in [TYPE_INT, TYPE_FLOAT] and is_finite(paid[k]) and paid[k] >= 0)

static func _validArgs(op: String, a: Array) -> bool:
	match op:
		"buildAt": return a.size() == 5 and [a[0], a[1]].all(func(v): return typeof(v) in [TYPE_INT, TYPE_FLOAT] and is_finite(v)) and a[2] in ["dungeon", "farm", "pharmacy"] and dungeonKinds.has(a[3]) and is_int(a[4]) and a[4] >= 1 and a[4] <= MAX_SIZE
		"expand": return a.size() == 2 and a[0] is String and is_int(a[1]) and a[1] >= 1 and a[1] <= MAX_SIZE
		"digBelow", "buildInn", "buildSpa", "buildHerbBath": return a.size() == 1 and a[0] is String
		"buildCastle": return a.is_empty()
		"research": return a.size() == 1 and a[0] in ["type", "level", "dept"]
		"forgePart": return a.size() == 1 and forgeParts.has(a[0])
		"beginExam": return a.size() == 2 and a[0] is String and LICENSES.has(a[1])
		"startTrip": return a.size() == 2 and TRIP_PLACES.has(a[0]) and a[1] is Array and a[1].size() >= 1 and a[1].size() <= TRIP_WHO and a[1].all(func(x): return x is String)
	return false

static func validWorks(s: Dictionary) -> bool:
	var w = s.get("works")
	if not (w is Dictionary) or w.size() != WORK_LANES.size() + 1:
		return false
	for lane in WORK_LANES:
		var l = w.get(lane)
		if not (l is Dictionary) or l.size() != 2 or not l.has("now") or not l.has("next") or not _validJob(s, lane, l.now, true) or not _validJob(s, lane, l.next, false):
			return false
	if s.trip != null and w.people.now != null:
		return false
	var n = w.get("news")
	return n is Array and n.size() <= 6 and n.all(func(x): return x is Dictionary and x.size() == 4 and WORK_LANES.has(x.get("lane")) and x.get("title") is String and x.get("text") is String and x.text.length() <= 200 and x.get("ok") is bool)

# ===== うわさの広がり =====
# 広告（噂を流す・街の人の調査）と口コミは、一度に広まらず、3か月かけて町へ広がる。ふえる合計は同じ。
# 保存は d.buzz（版64）：{"waves": [{"kind", "left": [来月の分, 再来月の分]}], "last": {種類: 先月に広まった分}}
const BUZZ_SHAPE := [0.25, 0.45]  # はじめ・2か月目（のこりが3か月目）
const BUZZ_KINDS := {
	"rumor": {"name": "噂", "color": "#ffd36e"},
	"survey": {"name": "街の聞きこみ", "color": "#c59bff"},
	"word": {"name": "口コミ", "color": "#7fd38a"},
	"fame": {"name": "宝のじまん話", "color": "#7cc4ff"},
}

static func emptyBuzz() -> Dictionary:
	return {"waves": [], "last": {}}

# 3か月に分ける
static func buzzParts(total) -> Array:
	var n := int(js_round(total))
	var a := int(js_round(n * BUZZ_SHAPE[0]))
	var b := int(js_round(n * BUZZ_SHAPE[1]))
	return [a, b, n - a - b]

static func addBuzz(d: Dictionary, kind: String, total) -> Array:
	var p := buzzParts(total)
	if p[0] + p[1] + p[2] <= 0:
		return p
	d.awareness = minf(100, _aw(d) + p[0])
	d.buzz.last[kind] = int(d.buzz.last.get(kind, 0)) + p[0]
	d.buzz.waves.append({"kind": kind, "left": [p[1], p[2]]})
	return p

# これから広まる分（種類ごとの [来月, 再来月]）
static func buzzAhead(d: Dictionary) -> Array:
	var out := [{}, {}]
	for w in d.buzz.waves:
		for i in w.left.size():
			out[i][w.kind] = int(out[i].get(w.kind, 0)) + int(w.left[i])
	return out

static func buzzSum(m: Dictionary) -> int:
	var n := 0
	for k in m:
		n += int(m[k])
	return n

# 月のはじめに、今月広まる分を取り出しておく（営業のあとで buzzSpread に渡す）
static func buzzDue(d: Dictionary) -> Dictionary:
	var due: Dictionary = buzzAhead(d)[0]
	for w in d.buzz.waves:
		w.left.pop_front()
	d.buzz.waves = d.buzz.waves.filter(func(w): return not w.left.is_empty())
	d.buzz.last = {}
	return due

static func buzzSpread(d: Dictionary, due: Dictionary) -> void:
	for k in due:
		if due[k]:
			d.buzz.last[k] = int(d.buzz.last.get(k, 0)) + int(due[k])
	d.awareness = minf(100, _aw(d) + buzzSum(due))

static func validBuzz(b) -> bool:
	if not (b is Dictionary) or b.size() != 2 or not (b.get("waves") is Array) or b.waves.size() > 40 or not (b.get("last") is Dictionary):
		return false
	if not b.last.keys().all(func(k): return BUZZ_KINDS.has(k) and is_int(b.last[k]) and b.last[k] >= 0):
		return false
	return b.waves.all(func(w): return w is Dictionary and w.size() == 2 and BUZZ_KINDS.has(w.get("kind")) and w.get("left") is Array and w.left.size() >= 1 and w.left.size() <= 2 and w.left.all(func(v): return is_int(v) and v >= 0 and v <= 100))
