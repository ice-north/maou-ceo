extends RefCounted
# 決算発表会の格付け（魔界銀行、2026-12-26）。決算書の数字だけから毎回計算し、保存しない。
# r：決算書（closeBooks の report）か、今期の途中（interimReport）。1年に満たない期は、12か月ぶんに直す。

const LINES := [["S", 90], ["A", 70], ["B", 45], ["C", 0]]   # 3つの点の平均がこれ以上
const GRADES := ["S", "A", "B", "C"]
const FULL_MARGIN := 45.0    # 営業利益率がこれで100点（%）
const FULL_WORK := 400.0     # 元手100が1年で生んだもうけが、これで100点
const FULL_CASH := 6.0       # 手元の魔貨で、費用の何か月ぶん払えると100点か
const PRIZE := {"S": 1.0, "A": 0.5, "B": 0.25, "C": 0.0}      # 祝い金：1か月の平均の営業利益の何倍か
const FEE := {"S": 0.03, "A": 0.04}                            # 次の決算までの両替の手数料（ほかは FX.fee）
const AXES := [
	{"id": "profit", "name": "もうける力", "term": "営業利益率", "ask": "100魔貨 売って、いくら 残った？"},
	{"id": "work", "name": "お金を働かせる力", "term": "自己資本利益率", "ask": "元手100魔貨が、1年でいくら かせいだ？"},
	{"id": "cash", "name": "お金のよゆう", "term": "手元流動性", "ask": "今の魔貨で、何か月 ダンジョンをまわせる？"},
]

# 来年の方針：発表会のあと1つえらぶ。次の決算で目標にとどいていれば、点に BONUS を足す。とどかなくても罰はない
const BONUS := 10
const CHECK_MAX := 5         # 帳簿チェックの正解1回で+1点、これまで
const POLICY_IDS := ["profit", "cash", "grow"]
const POLICIES := {
	"profit": {"name": "もうける年", "lead": "むだな費用を減らす", "goal": "100魔貨 売って、%d魔貨 のこす", "icon": "ui_profit"},
	"cash": {"name": "ためる年", "lead": "こまった月のために、魔貨を残す", "goal": "決算の日に、%dか月ぶんの魔貨を持つ", "icon": "ui_money"},
	"grow": {"name": "広げる年", "lead": "ダンジョンや冒険者を増やす", "goal": "1年の売上を %d魔貨にする", "icon": "ui_open_shops"},
}

# 前の決算書から決める目標（えらんだときに、数を決めておく）
static func policyGoal(id: String, last: Dictionary) -> int:
	var r = rate(last)
	match id:
		"profit":
			return clampi(int(round(r.axes[0].value)) + 3, 25, 45)
		"cash":
			return clampi(int(ceil(r.axes[2].value + 1.0)), 4, 8)
		_:
			# 2年目は店がふえてのびやすいので、2倍
			return int(ceil(float(last.pl.sales) * (2.0 if int(last.year) == 1 else 1.5) / 10.0)) * 10

# 決算書（途中も）で、方針がどこまで進んだか。方針がなければ null
static func policyState(report: Dictionary):
	var p = report.get("policy")
	if p == null:
		return null
	var m := _measures(report)
	var now: float = m[0] if p.id == "profit" else m[2] if p.id == "cash" else float(report.pl.sales)
	return {"id": p.id, "name": POLICIES[p.id].name, "goal": p.goal, "now": now, "ok": now >= float(p.goal),
		"text": "まだ売上なし（目標 %d魔貨）" % p.goal if p.id == "profit" and float(report.pl.sales) < 1 else "%s/%d%s" % ["%.1f" % maxf(0.0, now) if p.id == "cash" else str(int(round(now))), p.goal, "か月" if p.id == "cash" else "魔貨"]}

static func validPolicy(p) -> bool:
	return p == null or (p is Dictionary and p.size() == 2 and POLICY_IDS.has(p.get("id")) and p.get("goal") is int and p.goal > 0 and p.goal <= 1000000000)

# [営業利益率%, 元手100のもうけ, 手元の魔貨が費用の何か月ぶんか]
static func _measures(r: Dictionary) -> Array:
	var months := maxi(1, int(r.to) - int(r.from) + 1)
	var spend := -(float(r.pl.cost) + float(r.pl.sga)) / months
	return [float(r.pl.operating) / maxf(1.0, float(r.pl.sales)) * 100.0, float(r.pl.net) * 12.0 / months / maxf(100.0, float(r.open.equity)) * 100.0, float(r.close.cash) / maxf(1.0, spend)]

# {grade, score, axes: [{id, value, text, score, mark}], debt, prize, weak}。営業していない期は null
static func rate(r):
	if not (r is Dictionary) or not r.has("pl") or float(r.pl.sales) <= 0:
		return null
	var months := maxi(1, int(r.to) - int(r.from) + 1)
	var values := _measures(r)
	var texts := ["%d魔貨" % int(round(values[0])), "%d魔貨" % int(round(values[1])), "%.1fか月" % values[2]]
	var fulls := [FULL_MARGIN, FULL_WORK, FULL_CASH]
	var axes: Array = []
	var total := 0.0
	var weak := 0
	for i in 3:
		var score := int(round(clampf(values[i] / fulls[i] * 100.0, 0.0, 100.0)))
		axes.append({"id": AXES[i].id, "value": values[i], "text": texts[i], "score": score, "mark": "◎" if score >= 80 else "○" if score >= 50 else "△"})
		total += score
		if score < axes[weak].score:
			weak = i
	var plan = policyState(r)
	var bonus := (BONUS if plan != null and plan.ok else 0)
	var checks := mini(int(r.get("checks", 0)), CHECK_MAX)
	var avg := mini(100, int(round(total / 3.0)) + bonus + checks)
	var at := 0
	while avg < LINES[at][1]:
		at += 1
	var debt := float(r.close.debt) > 0
	if debt:
		at = mini(at + 1, GRADES.size() - 1)   # あと払いが残っていると、1つ下がる
	var grade: String = GRADES[at]
	return {"grade": grade, "score": avg, "policy": plan, "bonus": bonus, "checks": checks, "axes": axes, "debt": debt, "prize": int(round(maxf(0.0, float(r.pl.operating)) / months * PRIZE[grade])),
		"weak": "debt" if debt else "good" if axes.all(func(a): return a.score >= 80) else AXES[weak].id}

# いまの格付け（前の決算のもの）。まだ決算していなければ ""
static func current(s: Dictionary) -> String:
	var list: Array = s.books.reports if s.get("books") is Dictionary else []
	var r = rate(list[-1]) if list.size() else null
	return r.grade if r != null else ""

# 両替の手数料
static func fee(s: Dictionary, base: float) -> float:
	return FEE.get(current(s), base)
