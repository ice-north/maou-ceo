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
	{"id": "profit", "name": "もうける力", "term": "営業利益率", "ask": "100魔貨 売って、いくら のこった？"},
	{"id": "work", "name": "お金をはたらかせる力", "term": "自己資本利益率", "ask": "元手100魔貨が、1年でいくら かせいだ？"},
	{"id": "cash", "name": "お金のよゆう", "term": "手元流動性", "ask": "いまの魔貨で、何か月 店をまわせる？"},
]

# {grade, score, axes: [{id, value, text, score, mark}], debt, prize, weak}。営業していない期は null
static func rate(r):
	if not (r is Dictionary) or not r.has("pl") or float(r.pl.sales) <= 0:
		return null
	var months := maxi(1, int(r.to) - int(r.from) + 1)
	var margin := float(r.pl.operating) / float(r.pl.sales) * 100.0
	var work := float(r.pl.net) * 12.0 / months / maxf(100.0, float(r.open.equity)) * 100.0
	var spend := -(float(r.pl.cost) + float(r.pl.sga)) / months
	var cash := float(r.close.cash) / maxf(1.0, spend)
	var values := [margin, work, cash]
	var texts := ["%d魔貨" % int(round(margin)), "%d魔貨" % int(round(work)), "%.1fか月" % cash]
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
	var avg := int(round(total / 3.0))
	var at := 0
	while avg < LINES[at][1]:
		at += 1
	var debt := float(r.close.debt) > 0
	if debt:
		at = mini(at + 1, GRADES.size() - 1)   # あと払いが残っていると、1つ下がる
	var grade: String = GRADES[at]
	return {"grade": grade, "score": avg, "axes": axes, "debt": debt, "prize": int(round(maxf(0.0, float(r.pl.operating)) / months * PRIZE[grade])),
		"weak": "debt" if debt else "good" if axes.all(func(a): return a.score >= 80) else AXES[weak].id}

# いまの格付け（前の決算のもの）。まだ決算していなければ ""
static func current(s: Dictionary) -> String:
	var list: Array = s.books.reports if s.get("books") is Dictionary else []
	var r = rate(list[-1]) if list.size() else null
	return r.grade if r != null else ""

# 両替の手数料
static func fee(s: Dictionary, base: float) -> float:
	return FEE.get(current(s), base)
