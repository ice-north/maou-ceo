extends "res://scripts/core/company_staff.gd"
const DungeonSim = preload("res://scripts/dungeon_sim.gd")
# 経営の判断（4段目）：ヴィータ・相場・流行り・ネームド冒険者・評価と口コミ・宝箱・宝箱補充係・製作部・しかけ・魔物の力。



# 落とし物の扱い（改善指示3、店ごと d.dropPolicy）
const DROP_POLICIES := {"sell": {"name": "売る", "hint": "人間の行商人に売る。ゴールドが入る"}, "chest": {"name": "宝箱にもどす", "hint": "霊薬や銀貨にして宝箱へ。次の冒険者のえさになる（ゴールドは入らない）"}, "return": {"name": "街に返す", "hint": "持ち主に返す。ゴールドは入らないが、認知度が上がり、人間の警戒が下がる"}, "shop": {"name": "街の店で売る", "hint": "街の店の棚へ。毎月少しずつ、ふつうより高く売れる（売れすぎると 目立って 警戒が上がる）"}}

# 街の店（改善指示7）：人間の街に魔王軍とばれない小さな店を開き、落とし物（回収品）を売る。お金は魔貨のまま（ゴールドは まだない）。
#   開店に cost 魔貨。落とし物の扱い「街の店で売る」にした店の落とし物は、棚（stock、魔貨ぶん）にならぶ（帳簿では商品）。
#   毎月、棚の sell の割合（上限 cap）が markup 倍で売れて魔貨になる。1か月に loud をこえて売れると目立ち、
#   こえた1魔貨ごとに公開中の店の警戒 +heat（上限 heatMax）。売れ残りは「宝箱にもどす」で店の宝箱へ（霊薬と銀貨）。
const TOWN_SHOP := {"cost": 40, "sell": 0.5, "cap": 200, "markup": 1.2, "loud": 80, "heat": 0.1, "heatMax": 5.0}

# 3つのお金（ユーザー指示 2026-12-25「ドル円ユーロみたいな関係。レートは常に変動」「波に乗って攻略するのも醍醐味」）
#   魔貨（魔族のお金）・ヴィータ（人間の生命力）・ゴールド（人間のお金）。どの向きにもかえられる。
#   ヴィータとゴールドは、それぞれ「数か月つづく波」で上がり下がりする。種と月だけで決まり、保存しない。
#   波：wave か月に1つ（±1か月）の折り返し点の高さ（−1〜1）を直線でむすび、amp をかけて exp にする（いつもの約0.8〜1.26倍、月に約4%動く）。noise は月ごとの小さなゆれ。
#   折り返し点の月に、次の波の向きを知らせるニュースが出る（動きが newsMin より大きい波だけ）。lie の割合で、うわさははずれる。
#   手数料 fee：両替のたびにひく。店で集めたヴィータを魔貨に売るときだけは、かからない（もうけの本すじ）。
#   vitaCap：1か月に買えるヴィータの上限（お金で魔力を買いすぎて、魔王が早まらないように）
const FX := {"wave": 5, "amp": 0.3, "noise": 0.015, "newsMin": 0.1, "lie": 0.2, "fee": 0.05, "vitaCap": 100, "from": 12}
const FX_SALT := {"vita": 3100, "gold": 3200}
const FX_NAMES := {"maka": "魔貨", "vita": "ヴィータ", "gold": "ゴールド"}
const FX_NEWS := {
	"vita": {"up": ["勇者の噂で、ヴィータを求める魔族が増えている", "魔界の祭りが近く、ヴィータがよく売れそう", "錬金術師たちが、ヴィータを買い集めている", "魔王城から、ヴィータの大きな注文"],
		"down": ["討伐隊の動きをおそれ、ヴィータを買う魔族が減っている", "商人たちが、ヴィータを売り始めた", "聖なる祭りがはじまり、ヴィータの人気が落ちそう", "ヴィータの買いだめブームに、かげり"]},
	"gold": {"up": ["人間の国が、めぐみの大豊作", "人間の国で、新しい金山が見つかった", "平和の約束がむすばれ、人間の街がにぎわっている", "人間の王さまの結婚で、お祝いの買い物がふえそう"],
		"down": ["人間の国で、不作のうわさ", "人間の王さまが、お金をつくりすぎている", "人間の港に嵐。船が出せない", "人間の貴族たちが、借金で大さわぎ"]}}

# k ばんめの折り返し点：[月, 高さ −1〜1]。はじめの点（0か月目）は、いつものねだん
static func _fxKnot(cur: String, seed, k: int) -> Array:
	if k <= 0:
		return [k * int(FX.wave), 0.0]
	var salt: int = FX_SALT[cur]
	return [k * int(FX.wave) + int(floor(hash01(seed, k, salt) * 3)) - 1, hash01(seed, k, salt + 1) * 2 - 1]

# month をふくむ波：[はじまりの点, おわりの点]
static func _fxWave(cur: String, seed, month: int) -> Array:
	var k := int(floor(float(month) / FX.wave)) + 1
	while int(_fxKnot(cur, seed, k)[0]) > month:
		k -= 1
	return [_fxKnot(cur, seed, k), _fxKnot(cur, seed, k + 1), k]

# いつものねだんの何倍か
static func fxLevel(cur: String, seed, month) -> float:
	var m := int(month)
	var w := _fxWave(cur, seed, m)
	var t: float = float(m - int(w[0][0])) / float(int(w[1][0]) - int(w[0][0]))
	return JsMath.js_exp(FX.amp * (w[0][1] + (w[1][1] - w[0][1]) * t) + (hash01(seed, m, int(FX_SALT[cur]) + 2) * 2 - 1) * FX.noise)

# month に出たニュース（波のはじまりの月だけ）。{"month","cur","up","text"}。up はニュースの言う向き（はずれることもある）
static func fxNews(cur: String, seed, month):
	if not is_int(month) or month < SOUL_NEWS_FROM:
		return null
	var w := _fxWave(cur, seed, int(month))
	if int(w[0][0]) != int(month) or absf(w[1][1] - w[0][1]) * FX.amp <= FX.newsMin:
		return null
	var k: int = w[2]
	var salt: int = FX_SALT[cur]
	var up: bool = (w[1][1] > w[0][1]) != (hash01(seed, k, salt + 3) < FX.lie)
	var texts: Array = FX_NEWS[cur]["up" if up else "down"]
	return {"month": int(month), "cur": cur, "up": up, "text": String(texts[mini(texts.size() - 1, int(floor(hash01(seed, k, salt + 4) * texts.size())))])}

# いまの波で出たニュース（なければ null）
static func fxLastNews(cur: String, seed, month):
	return fxNews(cur, seed, int(_fxWave(cur, seed, int(month))[0][0]))

# 1ゴールド＝何魔貨
static func goldRate(seed, month) -> float:
	return js_round(fxLevel("gold", seed, month) * 100) / 100.0

static func emptyFx() -> Dictionary:
	return {"turn": 0, "vita": 0}

# 今月 買ったヴィータの記録 s.fx
static func validFx(s: Dictionary) -> bool:
	var x = s.get("fx")
	return x is Dictionary and x.size() == 2 and is_int(x.get("turn")) and x.turn >= 0 and x.turn <= s.turn and is_int(x.get("vita")) and x.vita >= 0 and x.vita <= FX.vitaCap

# 今月、あと何ヴィータ買えるか
static func vitaBuyLeft(s: Dictionary) -> int:
	return int(FX.vitaCap) - (int(s.fx.vita) if int(s.fx.turn) == int(s.turn) else 0)

static func emptyTownShop() -> Dictionary:
	return {"built": false, "stock": 0, "lastSold": 0}

static func validTownShop(t) -> bool:
	return t is Dictionary and t.size() == 3 and t.get("built") is bool and is_int(t.get("stock")) and t.stock >= 0 and t.stock <= 1000000 and is_int(t.get("lastSold")) and t.lastSold >= 0 and t.lastSold <= 1000000 and (t.built or (t.stock == 0 and t.lastSold == 0))

static func openTownShop(s: Dictionary) -> Dictionary:
	if locked(s):
		return {"ok": false, "message": "今は店を開けません。"}
	if s.townShop.built:
		return {"ok": false, "message": "街の店は もう開いています。"}
	if s.maka < TOWN_SHOP.cost:
		return {"ok": false, "message": "街の店を開くには %s魔貨が必要です。" % js_str(TOWN_SHOP.cost)}
	s.maka -= TOWN_SHOP.cost
	s.townShop.built = true
	return {"ok": true, "message": "人間の街に、小さな店を開いた。店の「逃げた冒険者の落とし物」で「街の店で売る」を選ぶと、棚に並びます。"}

# 月の売り上げ（月の営業のあと）。答え：{"cash": 入った魔貨, "gain": もうけ分（売った額−棚のねうち）, "heat": 上がった警戒, "lines": ログ}
static func townShopMonth(s: Dictionary) -> Dictionary:
	var out := {"gold": 0, "gain": 0.0, "heat": 0.0, "lines": []}
	var t: Dictionary = s.townShop
	t.lastSold = 0
	if not t.built or t.stock <= 0:
		return out
	var n := mini(int(t.stock), maxi(1, mini(int(TOWN_SHOP.cap), int(ceil(t.stock * TOWN_SHOP.sell)))))
	t.stock -= n
	t.lastSold = n
	# 人間の客はゴールドではらう（帳簿は1ゴールド＝1魔貨でかぞえる）
	out.gold = int(js_round(n * TOWN_SHOP.markup))
	s.gold = int(s.gold) + out.gold
	out.gain = float(out.gold - n)
	if n > TOWN_SHOP.loud:
		out.heat = minf(TOWN_SHOP.heatMax, js_round((n - TOWN_SHOP.loud) * TOWN_SHOP.heat))
		for d in s.dungeons:
			if truthy(d.get("opened")):
				d.threat = clampf(float(d.threat) + out.heat, 0, 100)
	out.lines.append("街の店で回収品が %sゴールドで 売れた（棚のこり %s魔貨ぶん）。%s" % [js_str(out.gold), js_str(t.stock), "繁盛しすぎて目立ち、公開中の店の警戒が %s上がった。" % js_str(out.heat) if out.heat else ""])
	return out

# 売れ残りを店の宝箱へ（霊薬と銀貨にする。はんぱは棚に残る）
static func shopToChest(s: Dictionary, id) -> Dictionary:
	if locked(s):
		return {"ok": false, "message": "今は動かせません。"}
	var d = null
	for e in s.dungeons:
		if e.id == id:
			d = e
	if d == null or not s.townShop.built or s.townShop.stock <= 0:
		return {"ok": false, "message": "棚に回収品がありません。"}
	var left := int(s.townShop.stock)
	# 宝箱は1種類9999個まで（入らない分は棚に残る）
	var potions := mini(int(floor(left / float(chestItems.potion.cost))), 9999 - int(d.chest.get("potion", 0)))
	left -= potions * int(chestItems.potion.cost)
	var coins := mini(int(floor(left / float(chestItems.coins.cost))), 9999 - int(d.chest.get("coins", 0)))
	left -= coins * int(chestItems.coins.cost)
	if potions + coins == 0:
		return {"ok": false, "message": "棚の回収品が少なすぎて、宝にできません。"}
	d.chest.potion = int(d.chest.get("potion", 0)) + potions
	d.chest.coins = int(d.chest.get("coins", 0)) + coins
	s.townShop.stock = left
	return {"ok": true, "message": "売れ残りを %sの宝箱にもどした（霊薬%d個・銀貨%d枚）。" % [d.name, potions, coins]}
const DROP_RETURN_AWARE := 0.25  # 返した落とし物1魔貨ぶんにつき認知度（上限 DROP_RETURN_AWARE_MAX）
const DROP_RETURN_AWARE_MAX := 8.0
const DROP_RETURN_CALM := 0.15   # 1魔貨ぶんにつき警戒が下がる（上限 DROP_RETURN_CALM_MAX）
const DROP_RETURN_CALM_MAX := 6.0

# 予想用：落とし物のうち現金になる分（店の扱いしだい。中身は変えない）
static func dropCash(d: Dictionary, value: float) -> float:
	match String(d.get("dropPolicy", "sell")):
		"return":
			return 0.0
		"chest":
			return fmod(fmod(value, float(chestItems.potion.cost)), float(chestItems.coins.cost))
		"shop":
			return 0.0
	return value

static func useDrops(d: Dictionary, value: float, shop = null) -> Dictionary:
	var out := {"cash": 0.0, "goods": 0.0, "returned": 0.0, "aware": 0.0, "calm": 0.0, "text": ""}
	var policy: String = d.get("dropPolicy", "sell")
	if value <= 0:
		return out
	if policy == "shop" and shop is Dictionary and shop.get("built", false):
		# 街の店の棚へ（はんぱは現金）
		var whole := int(floor(value))
		shop.stock = int(shop.stock) + whole
		out.goods = whole
		out.cash = value - whole
		out.text = "街の店の棚へ %dゴールドぶん" % whole
	elif policy == "chest":
		var left := value
		# 宝箱は1種類9999個まで（入らない分は現金）
		var potions := mini(int(floor(left / float(chestItems.potion.cost))), 9999 - int(d.chest.get("potion", 0)))
		left -= potions * float(chestItems.potion.cost)
		var coins := mini(int(floor(left / float(chestItems.coins.cost))), 9999 - int(d.chest.get("coins", 0)))
		left -= coins * float(chestItems.coins.cost)
		d.chest.potion = int(d.chest.get("potion", 0)) + potions
		d.chest.coins = int(d.chest.get("coins", 0)) + coins
		out.goods = value - left
		out.cash = left
		out.text = "霊薬%d個・銀貨%d枚" % [potions, coins]
	elif policy == "return":
		out.returned = value
		out.aware = minf(DROP_RETURN_AWARE_MAX, js_round(value * DROP_RETURN_AWARE))
		out.calm = minf(DROP_RETURN_CALM_MAX, js_round(value * DROP_RETURN_CALM))
		d.awareness = minf(100, float(or0(d.get("awareness"))) + out.aware)
		d.threat = maxf(0, float(or0(d.get("threat"))) - out.calm)
	else:
		out.cash = value
	return out

# ===== ヴィータ（人間の生命力。持ち主の決定 2026-12-21） =====
# 1つの数で持つ（区分はない）。強い人・奥まで進んだ人・こわい思いをした人ほど多く落とし、倒すとさらに多い。
# 入口のそばですぐ帰った人からは とれない。

# ひと月のヴィータの相場（1ヴィータが何魔貨か）。波は上の FX（3つのお金）
static func vitaRate(seed, month) -> float:
	return js_round(VITA.base * fxLevel("vita", seed, month) * 1000) / 1000.0

# 1人の冒険者が落とすヴィータ（小数。店ごとに合計してから まるめる）
#   a：シミュレーションの1人ぶん（level・outcome・hpMax・low（いちばん減った体力）・lowAt（そのとき歩いていたマスの数）・cells・stepCount・earlyFled）
#   入口のそば（early マス以内）で帰った人は0。奥で（lowAt が深いほど）、長くいて（stepCount）、体力が減った人ほど多い（濃い）。
#   ダメージを受けなかった人からは とれない。倒れた人は「体力が0まで減った」ぶんに、倒したぶん（kill）が上乗せ
#   （上乗せはヴィータ変換器へ運べたときだけ。vitaFromSim を見る）
#   配置くらべ（tools/layout-compare.md）で、奥引き込みが適当配置より2割以上高く、死亡率15%前後がいちばん得になるように決めた
const VITA_RULE := {"early": 6, "deep": 30, "stay": 80, "staySpan": 0.3, "survive": 1.15, "hurtBase": 0.6, "kill": 1.15, "warnFrom": 0.18, "warnSlope": 2.0, "warnFloor": 0.4, "floor": 0.6}
# 行ったいちばん深い階でヴィータがふえる：次の階から1つごとに +floor（1・1.6・2.2・2.8倍。ユーザーの決定 2026-12-24）
static func vitaFloor(a: Dictionary) -> float:
	var f := 0
	for q in a.get("steps", []):
		f = maxi(f, int(q.cell) / GRID_CELLS)
	return 1.0 + VITA_RULE.floor * f

static func vitaRich(a: Dictionary) -> float:
	if bool(a.get("earlyFled", false)) or int(a.get("cells", 0)) <= VITA_RULE.early:
		return 0.0
	var deep := clampf(float(int(a.get("lowAt", 0)) - VITA_RULE.early) / VITA_RULE.deep, 0, 1)
	var stay := clampf(float(a.get("stepCount", 0)) / VITA_RULE.stay, 0, 1)
	return vitaFloor(a) * deep * (1 - VITA_RULE.staySpan + VITA_RULE.staySpan * stay)

static func vitaFear(a: Dictionary) -> float:
	var rich := vitaRich(a)
	if rich <= 0:
		return 0.0
	var hurt := 1.0 if a.get("outcome") == "defeated" else clampf(1.0 - float(a.get("low", 1)) / maxf(1, float(a.get("hpMax", 1))), 0, 1)
	if hurt <= 0:
		return 0.0
	return vitaLevel(float(a.get("level", 1))) * VITA_RULE.survive * rich * (VITA_RULE.hurtBase + hurt)

# 客のLvとヴィータ：Lv4からは、1つ上がるごとに8%ずつ上乗せ（強い客を守りきるほど もうかる。ユーザーの決定 2026-12-24）
static func vitaLevel(l: float) -> float:
	return maxf(1, l) * (1 + 0.08 * maxf(0, l - 3))

static func vitaKill(a: Dictionary) -> float:
	return vitaLevel(float(a.get("level", 1))) * VITA_RULE.kill * vitaRich(a)

# 倒しすぎの警戒：その月に倒れた人の割合が warnFrom（18%）をこえると、人間が警戒してお守りでヴィータを守る（とれる量が減る）
static func vitaWarn(kill_rate: float) -> float:
	if kill_rate <= VITA_RULE.warnFrom:
		return 1.0
	return maxf(VITA_RULE.warnFloor, 1.0 - (kill_rate - VITA_RULE.warnFrom) * VITA_RULE.warnSlope)

# ひと月の店のヴィータ（シミュレーションの答えから）：hurt＝ダメージで集まったぶん・kill＝倒して上乗せしたぶん・quick＝ダメージなし／すぐ帰って0だった人・warn＝警戒の倍率
#   倒れた人は担架でヴィータ変換器へ。仲間に助けられた人（rescued）は上乗せなし、遠くまで運んだ人（decayed）は半分、奥のそばで倒れた人（upgraded）は1.5倍
static func vitaFromSim(sim: Dictionary) -> Dictionary:
	var carry: Dictionary = sim.get("carry", {})
	var killed := int(sim.counts.defeated)
	var rescued := int(carry.get("rescued", 0))
	var decayed := int(carry.get("decayed", 0))
	var upgraded := int(carry.get("upgraded", 0))
	var hurt := 0.0
	var kill_sum := 0.0
	var quick := 0
	var n := 0
	for a in sim.adventurers:
		n += 1
		var fear := vitaFear(a)
		hurt += fear
		if a.outcome == "defeated":
			kill_sum += vitaKill(a)
		elif fear <= 0:
			quick += 1
	var kill := 0.0
	if killed > 0:
		var carried_n := maxi(0, killed - rescued)
		kill = kill_sum / killed * maxf(0.0, carried_n + 0.5 * mini(upgraded, carried_n) - 0.5 * mini(decayed, carried_n))
	var warn := vitaWarn(float(killed) / n) if n > 0 else 1.0
	return {"hurt": hurt * warn, "kill": kill * warn, "quick": quick, "warn": warn}

static func emptyVita() -> int:
	return 0

static func validVita(v) -> bool:
	return is_int(v) and v >= 0 and v <= 1000000000

const monsterNewsTexts := {"up": ["人間の街で{m}狩りの大会。{m}が品うすに", "長雨で {m}の巣が 水びたし。数が減った", "魔界の貴族が{m}を買い集めている", "{m}のえさが不作で、育つ数が少ない"], "down": ["{m}が大量発生！　あちこちの洞くつにあふれている", "{m}の新しい巣がいくつも見つかった", "豊作で {m}のえさが たっぷり。よく育った", "となりの国の魔王が{m}を売りに出した"]}

static func _kind_count(count) -> int:
	var f: float = floor(float(count)) if typeof(count) in [TYPE_INT, TYPE_FLOAT] else 0.0
	return maxi(1, mini(MARKET_KINDS.size(), int(f) if f != 0 and not is_nan(f) else 1))

static func monsterNews(seed, month, count):
	if not is_int(month) or month < MONSTER_NEWS_FROM:
		return null
	var n := _kind_count(count)
	var h := func(k): return hash01(seed, month, 300 + k)
	var id: String = MARKET_KINDS[mini(n - 1, int(floor(h.call(1) * n)))]
	var up: bool = h.call(2) < 0.5
	var size := js_round((0.15 + h.call(3) * 0.15) * 100) / 100.0
	var texts: Array = monsterNewsTexts["up" if up else "down"]
	return {"month": month, "id": id, "up": up, "size": size, "text": texts[mini(texts.size() - 1, int(floor(h.call(4) * texts.size())))]}

static func monsterNewsFactor(seed, month, id, count) -> float:
	var f := 1.0
	var now = monsterNews(seed, month, count)
	var prev = monsterNews(seed, month - 1, count)
	if now != null and now.id == id:
		f *= 1 + (1 if now.up else -1) * now.size
	if prev != null and prev.id == id:
		f *= 1 + (1 if prev.up else -1) * prev.size / 2
	return f

# ----- 流行り（人間の街の はやりすたり）と魔導掲示板 -----
# 種と月だけで決まり、保存しない。5か月目から6か月で1めぐり：兆し → 噂 → ブーム（2か月）→ 終わり → しずか。
# ねらわれるのは魔物1種類（仕入れ値と、その魔物を置いた店の来る人が動く）か、ダンジョンの作り方1つ（その作り方の店の来る人が動く）。
const TREND_FROM := 5
const TREND_CYCLE := ["sign", "rumor", "boom", "boom", "end", "calm"]
const TREND_PHASES := {
	"sign": {"name": "兆し", "price": 1.05, "visit": 1.0, "posts": 1},
	"rumor": {"name": "噂", "price": 1.15, "visit": 1.1, "posts": 3},
	"boom": {"name": "ブーム", "price": 1.45, "visit": 1.35, "posts": 6},
	"end": {"name": "終わり", "price": 0.7, "visit": 0.85, "posts": 2},
}
const TREND_KINDS := ["cave", "tower", "ruin"]

static func trend(seed, month) -> Dictionary:
	if not is_int(month) or month < TREND_FROM:
		return {}
	var c := int(month - TREND_FROM) / TREND_CYCLE.size()
	var phase: String = TREND_CYCLE[int(month - TREND_FROM) % TREND_CYCLE.size()]
	if phase == "calm":
		return {}
	var h := func(k): return hash01(seed, c, 700 + k)
	var out := {"cycle": c, "phase": phase, "month": month, "start": TREND_FROM + c * TREND_CYCLE.size()}
	if h.call(1) < 0.3:
		out.kind = "dungeon"
		out.target = TREND_KINDS[mini(2, int(floor(h.call(2) * 3)))]
	else:
		# はじめのうちは安い魔物、めぐるたびに強い魔物も はやる
		var n := mini(MARKET_KINDS.size(), 3 + 2 * c)
		out.kind = "monster"
		out.target = MARKET_KINDS[mini(n - 1, int(floor(h.call(2) * n)))]
	out.merge(TREND_PHASES[phase])
	return out

# はやりの魔物の仕入れ値の倍率
static func trendPrice(seed, month, id) -> float:
	var t := trend(seed, month)
	return float(t.price) if t.get("kind") == "monster" and t.target == id else 1.0

static func hasMonster(d: Dictionary, id: String) -> bool:
	var g = d.get("garrison")
	if not (g is Dictionary):
		return false
	for k in g:
		if String(k).split(":lv")[0] == id and int(g[k]) > 0:
			return true
	return false

# はやりで来る人の倍率（はやりの魔物を置いている店・はやりの作り方の店だけ）
static func trendVisit(s: Dictionary, d: Dictionary, month = null) -> float:
	var t := trend(s.get("seed"), s.get("turn") if month == null else month)
	if t.is_empty():
		return 1.0
	if t.kind == "dungeon":
		return float(t.visit) if d.get("kind") == t.target else 1.0
	return float(t.visit) if hasMonster(d, t.target) else 1.0

# いまのはやりを、プレイヤーがどこまで知っているか。
#   だれでも：噂・ブーム・終わり（魔導掲示板にたくさん出る）
#   宣伝部の担当がいる：兆しの段階で気づく（ミルカが知らせる）
#   調査部の担当がいる：来月どうなるかの見通し
#   お忍びで街へ行った月：兆しも来月の見通しも（担当がいなくても）
static func trendKnown(s: Dictionary) -> Dictionary:
	var t := trend(s.get("seed"), s.get("turn"))
	var watch_pr: bool = deptHead(s, "pr") != null
	var watch_intel: bool = deptHead(s, "intel") != null
	# お忍び（その月に魔王が自分で街へ行った）：兆しにも気づき、来月の見通しもわかる
	var sneak: bool = s.get("incognitoMonth") == s.get("turn")
	var known: Dictionary = {} if t.is_empty() or (t.phase == "sign" and not watch_pr and not sneak) else t
	var next := trend(s.get("seed"), int(s.get("turn")) + 1) if watch_intel or sneak else {}
	return {"now": known, "next": next, "pr": watch_pr, "intel": watch_intel, "sneak": sneak, "hidden": not t.is_empty() and known.is_empty()}

const SNS_USERS := ["ゆうしゃ見習いのトム", "まほう使いミナ", "たびの剣士ロウ", "宝探しのピコ", "ぼうけん好きのサラ", "かけだしのケン", "ベテランのガルド", "吟遊詩人ルル", "めがねの学者ノア", "うで自慢のバルク", "地図屋のエマ", "回復薬つみのリリ"]
const SNS_TREND_POSTS := {
	"monster": {
		"sign": ["{m}って、よく見るとかわいくない？", "{m}から、めずらしい物が出たかも……"],
		"rumor": ["{m}のレアドロップ、本当に出たらしい！", "{m}がいる洞くつ、どこ？　探してます", "友だちが{m}をたおして自慢してくる"],
		"boom": ["空前の{m}ブーム！　{m}がいるダンジョンに行列", "{m}たおした！　今日も3人で行ってきた", "{m}のいる店、満員で入れなかった……", "{m}グッズ、街で売り切れ", "{m}に会いたくて、となり町から来ました", "{m}のレアドロップ、ついに出た！！"],
		"end": ["{m}、もう飽きたかな", "{m}ブーム、終わったね"],
	},
	"dungeon": {
		"sign": ["{k}のダンジョンって、なんかいいよね", "{k}、ちょっと気になってる"],
		"rumor": ["これからは{k}の時代らしいよ", "{k}のダンジョンが、おしゃれって評判", "{k}めぐり、始めました"],
		"boom": ["{k}以外のダンジョンは古い！", "{k}めぐり、今週3つ目！", "{k}のダンジョン、どこも人でいっぱい", "{k}こそ本物のぼうけん", "{k}の絵はがきが、はやってる", "{k}に行かない人、いる？"],
		"end": ["{k}、ちょっと見飽きたかも", "{k}ブームも、そろそろ終わりかな"],
	},
}
const SNS_PLAIN_POSTS := ["今日は薬草つみ。平和な一日", "新しい剣を買った！", "宿屋のシチュー、おいしかった", "雨で ぼうけんは お休み", "魔王の うわさ、こわいね……", "ギルドで仲間を探してます", "初めてダンジョンに入った！　どきどき", "霊薬、もっと安くならないかな", "地図を新しく買った", "ゾルガっていう魔族、強いらしい", "宝箱から銀貨が出た", "スライムにまけた……くやしい"]

# 魔導掲示板の書きこみ（その月）。trend：はやりの書きこみか。「同感」の数でもり上がりが分かる
static func snsPosts(seed, month) -> Array:
	var out: Array = []
	var t := trend(seed, month)
	var n := 0 if t.is_empty() else int(t.posts)
	var h := func(k): return hash01(seed, month, 900 + k)
	if n > 0:
		var pool: Array = SNS_TREND_POSTS[t.kind][t.phase]
		for i in n:
			var likes := int(floor((3 + h.call(i * 3) * 9) * (1 if t.phase == "sign" else 4 if t.phase == "rumor" else 20 if t.phase == "boom" else 3)))
			out.append({"user": SNS_USERS[int(floor(h.call(i * 3 + 1) * SNS_USERS.size())) % SNS_USERS.size()], "text": pool[i % pool.size()], "likes": likes, "trend": true, "kind": t.kind, "target": t.target})
	var plain := 6 - mini(4, n / 2)
	for i in plain:
		var k := 200 + i * 3
		out.append({"user": SNS_USERS[int(floor(h.call(k) * SNS_USERS.size())) % SNS_USERS.size()], "text": SNS_PLAIN_POSTS[int(floor(h.call(k + 1) * SNS_PLAIN_POSTS.size())) % SNS_PLAIN_POSTS.size()], "likes": int(floor(2 + h.call(k + 2) * 14)), "trend": false})
	# ならびは、種と月で決まるまぜかた（同じ値でも順がゆれないよう番号でくらべる）
	var keyed: Array = []
	for i in out.size():
		keyed.append([hash01(seed, month, 1200 + i), i])
	keyed.sort_custom(func(a, b): return a[0] < b[0] or (a[0] == b[0] and a[1] < b[1]))
	return keyed.map(func(e): return out[e[1]])

# ----- ネームド冒険者（名前のある冒険者） -----
# たまに1人、どこかの店に来る（その月のはじめに決まり、魔導掲示板と店の詳細で分かる）。中の形を歩いた結果で決まる：
#   倒す → たくさんのヴィータ。でも口コミが落ちる（評価と認知度が下がる）。その人はもう来ない
#   満足して帰る → 魔導掲示板で宣伝してくれる（認知度・評価が上がる）。なかよしの度合いが上がる
#   ものたりない・ストレスで帰る → 少しわるい口コミ
const NAMED_FROM := 6
const NAMED := [
	{"id": "pico", "name": "宝探しのピコ", "level": 4, "job": "thief", "type": "treasure", "kind": "cave", "vita": 30, "fans": 1.0, "personality": "ちゃっかり者。宝の話になると 目がかがやく"},
	{"id": "lulu", "name": "吟遊詩人ルル", "level": 5, "job": "priest", "type": "explorer", "kind": "tower", "vita": 30, "fans": 1.6, "personality": "歌でうわさを 広める人気者。きれいな所が好き"},
	{"id": "emma", "name": "地図屋のエマ", "level": 6, "job": "normal", "type": "explorer", "kind": "ruin", "vita": 120, "fans": 1.2, "personality": "まだだれも描いていない道を探している"},
	{"id": "balk", "name": "うで自慢のバルク", "level": 7, "job": "warrior", "type": "fighter", "kind": "cave", "vita": 120, "fans": 1.0, "personality": "負けずぎらい。強い魔物ほど燃える"},
	{"id": "noa", "name": "めがねの学者ノア", "level": 8, "job": "mage", "type": "explorer", "kind": "ruin", "vita": 120, "fans": 1.3, "personality": "しかけを見ると、しらべずにいられない"},
	{"id": "gald", "name": "ベテランのガルド", "level": 10, "job": "warrior", "type": "fighter", "kind": "tower", "vita": 1000, "fans": 1.5, "personality": "若い冒険者のあこがれ。かれの話はみんなが聞く"},
	# あとつぎ（heirOf）：親が倒れて伝説になったあとにだけ来る。親より1つ強く、仲間のかたきを取りに来る
	{"id": "miko", "name": "ピコの妹分ミコ", "level": 5, "job": "thief", "type": "treasure", "kind": "cave", "vita": 30, "fans": 1.2, "heirOf": "pico", "personality": "ピコの地図を受けついだ。宝探しの腕はピコゆずり"},
	{"id": "ganto", "name": "バルクの弟子ガント", "level": 8, "job": "warrior", "type": "fighter", "kind": "cave", "vita": 120, "fans": 1.1, "heirOf": "balk", "personality": "師匠バルクを こえるのが夢。強い魔物を 見ると止まらない"},
	{"id": "sera", "name": "ガルドの娘セラ", "level": 10, "job": "priest", "type": "explorer", "kind": "tower", "vita": 1000, "fans": 1.6, "heirOf": "gald", "personality": "父ガルドの話を 聞いて育った。みんなを守る僧侶"},
]
const NAMED_FRIEND := ["初めて", "顔なじみ", "常連", "大ファン"]
# reviews：口コミの数（ネームドの口コミはファンが多いので、何人ぶんにもなる）と、そのときの★
const NAMED_GAIN := {"awareness": 12, "reviews": 2, "score": 5.0}
const NAMED_LOSS := {"awareness": -12, "reviews": 4, "score": 1.0}
const NAMED_MEH := {"awareness": -4, "reviews": 1, "score": 2.6}

static func emptyNamed() -> Dictionary:
	return {"met": {}, "plan": null, "last": null}

static func namedInfo(id):
	for n in NAMED:
		if n.id == id:
			return n
	return null

# 倒れて伝説になった人の あとつぎ（いなければ null）
static func namedHeir(id: String):
	for n in NAMED:
		if n.get("heirOf") == id:
			return n
	return null

static func isNamedName(name) -> bool:
	return NAMED.any(func(n): return n.name == name)

static func namedMet(s: Dictionary, id: String) -> Dictionary:
	var m = s.named.met.get(id)
	return m if m is Dictionary else {"visits": 0, "friend": 0, "gone": false}

# その月に来るネームド冒険者を決める（月のはじめ。種と月と、いまの店で決まる）
static func planNamed(s: Dictionary) -> void:
	s.named.plan = null
	var month: int = s.turn
	if month < NAMED_FROM or hash01(s.seed, month, 1500) >= 0.5:
		return
	var shops: Array = s.dungeons.filter(func(d): return d.opened)
	if shops.is_empty():
		return
	var pool: Array = NAMED.filter(func(n): return not namedMet(s, n.id).gone and n.level <= 3 + month / 2 and (not n.has("heirOf") or namedMet(s, n.heirOf).gone))
	if pool.is_empty():
		return
	var n: Dictionary = pool[int(floor(hash01(s.seed, month, 1501) * pool.size())) % pool.size()]
	var fav: Array = shops.filter(func(d): return d.kind == n.kind)
	var pick: Array = fav if fav.size() else shops
	var d: Dictionary = pick[int(floor(hash01(s.seed, month, 1502) * pick.size())) % pick.size()]
	s.named.plan = {"id": n.id, "dungeonId": d.id, "month": month}

# 歩いた結果から、口コミと なかよし度を決める。result：defeated・satisfied・pinch・bored・stressed・closed
static func applyNamed(s: Dictionary, d: Dictionary, id: String, result: String) -> Dictionary:
	var n = namedInfo(id)
	var m := namedMet(s, id)
	m = m.duplicate()
	var fx: Dictionary = {}
	var add := 0
	var score := 0.0
	if result == "defeated":
		fx = {"awareness": NAMED_LOSS.awareness}
		add = NAMED_LOSS.reviews
		score = NAMED_LOSS.score
		m.gone = true
		s.vita = int(s.get("vita", 0)) + int(n.vita)
	elif result in ["satisfied", "pinch"]:
		var boost: float = n.fans * (1.0 + 0.25 * m.friend)
		fx = {"awareness": js_round(NAMED_GAIN.awareness * boost)}
		add = int(js_round(NAMED_GAIN.reviews * boost))
		score = NAMED_GAIN.score
		m.friend = mini(NAMED_FRIEND.size() - 1, m.friend + 1)
	elif result == "closed":
		fx = {"awareness": 0}
	else:
		fx = {"awareness": NAMED_MEH.awareness}
		add = NAMED_MEH.reviews
		score = NAMED_MEH.score
	if result != "closed":
		m.visits += 1
	d.awareness = clampf(float(d.awareness) + fx.awareness, 0, 100)
	var before := float(d.rating)
	var list: Array = []
	for i in add:
		list.append(score)
	addReviews(d, list)
	fx.rating = js_round((float(d.rating) - before) * 10) / 10.0
	fx.reviews = add
	s.named.met[id] = m
	s.named.last = {"id": id, "dungeonId": d.id, "month": s.turn, "result": result}
	return fx

static func validNamed(s: Dictionary) -> bool:
	var nm = s.get("named")
	if not (nm is Dictionary) or nm.size() != 3 or not (nm.get("met") is Dictionary):
		return false
	for id in nm.met:
		var m = nm.met[id]
		if namedInfo(id) == null or not (m is Dictionary) or m.size() != 3 or not is_int(m.get("visits")) or m.visits < 0 or not is_int(m.get("friend")) or m.friend < 0 or m.friend >= NAMED_FRIEND.size() or not (m.get("gone") is bool):
			return false
	var p = nm.get("plan")
	if p != null and (not (p is Dictionary) or p.size() != 3 or namedInfo(p.get("id")) == null or not (p.get("dungeonId") is String) or not is_int(p.get("month")) or p.month != s.turn):
		return false
	var l = nm.get("last")
	if l != null and (not (l is Dictionary) or l.size() != 4 or namedInfo(l.get("id")) == null or not (l.get("dungeonId") is String) or not is_int(l.get("month")) or l.month > s.turn or not ["defeated", "satisfied", "pinch", "bored", "stressed", "closed"].has(l.get("result"))):
		return false
	return true

# ----- 育つ常連（ユーザー指示 2026-12-24） -----
# 満足して帰った客の1人に名前がつき、毎月その店へ来る（来る人数の中に入る。店ごとに3人まで）。d.patrons ＝
#   [{name, type, job, trait, level, visits 来た回数, deep いちばん深く行った階（0から）, tired 同じ作りのまま来た月, cold つづけて楽しめなかった月}]
#   手ごたえがあった（けがをした）か、はじめての階へ行けた → Lvが1上がる ／ 楽しめない月が2回つづく → もう来ない ／ 倒れる → いなくなる
#   d.patronMap ＝ 常連が見なれた置き場所。PATRON_FRESH か所以上変えると、また新しく感じる
const PATRON_FRESH := 3
const PATRON_COLD := 2
const PATRON_LEVEL_MAX := 20
const PATRON_HURT := 0.85  # 体力がこの割合より減ったら「手ごたえあり」
const PATRON_JOIN := 0.5
const PATRON_LOOK := ["lair", "guard", "spring", "secret", "pit", "key", "door", "trap", "backtrap", "ambush", "paidspring", "photo", "boss", "treasure", "sticky", "plaza", "stage", "mirage", "warp", "scare", "bell", "gate_r", "gate_l", "gate_u", "gate_d", "fadelight"]
const PATRON_NAMES := ["ロッテ", "ハンス", "ティナ", "ジャック", "モニカ", "オットー", "ニーナ", "カール", "リーザ", "ダン", "フィオ", "グレン", "アンナ", "ベン", "クララ", "ヨハン", "ミーナ", "テオ", "エルザ", "ルッツ", "パウラ", "ニコ", "イーダ", "マルク"]

static func patronLook(rooms: Array) -> Dictionary:
	var out := {}
	for i in rooms.size():
		if PATRON_LOOK.has(rooms[i]):
			out[str(i)] = rooms[i]
	return out

# 常連が見なれた作りから、いくつ変わったか（ふえた所・べつの物になった所）
static func patronChanged(d: Dictionary) -> int:
	var now := patronLook(d.rooms)
	return now.keys().filter(func(k): return d.patronMap.get(k, "") != now[k]).size()

# いま来たら、同じ作りに何か月あきているか
static func patronTired(d: Dictionary, p: Dictionary) -> int:
	return 0 if patronChanged(d) >= PATRON_FRESH else int(p.tired)

static func patronInput(d: Dictionary) -> Array:
	return d.get("patrons", []).map(func(p): return {"name": p.name, "type": p.type, "job": p.job, "trait": p.trait, "level": p.level, "tired": patronTired(d, p), "deep": p.deep})

# 月の営業のあと：常連の帰り方で育てる・見送る。新しい常連をきめる。知らせの文を返す
static func patronMonth(s: Dictionary, d: Dictionary, sim: Dictionary) -> Array:
	var news: Array = []
	if not sim.adventurers.size():
		return news
	var fresh := patronChanged(d) >= PATRON_FRESH
	if fresh or d.patronMap.is_empty():
		d.patronMap = patronLook(d.rooms)
	var stay: Array = []
	for p in d.patrons:
		var found: Array = sim.adventurers.filter(func(a): return a.get("patron", "") == p.name)
		if found.is_empty():
			stay.append(p)
			continue
		var a: Dictionary = found[0]
		var floor_i := 0
		for st in a.steps:
			floor_i = maxi(floor_i, int(st.cell) / GRID_CELLS)
		p.visits = int(p.visits) + 1
		p.tired = 0 if fresh else mini(99, int(p.tired) + 1)
		if a.outcome == "defeated":
			if a.get("rescued", false):
				news.append("常連の%s（Lv%d）が倒れたが、仲間に助けられた" % [p.name, p.level])
				stay.append(p)
			else:
				news.append("常連の%s（Lv%d）が倒れた。もう来ない" % [p.name, p.level])
			continue
		if not a.outcome in ["satisfied", "pinch"]:
			p.cold = int(p.cold) + 1
			if p.cold >= PATRON_COLD:
				news.append("常連の%s（Lv%d）が「%s」と、よその店へ行ってしまった" % [p.name, p.level, "もう見あきたな" if a.outcome == "bored" else "ここは つかれるよ"])
				continue
			news.append("常連の%sが%s。次もこうなら、もう来ない" % [p.name, "あきてきた" if a.outcome == "bored" else "つかれて帰った"])
			stay.append(p)
			continue
		p.cold = 0
		var deeper := floor_i > int(p.deep)
		if deeper:
			p.deep = floor_i
			p.tired = 0
		var up: bool = int(p.level) < PATRON_LEVEL_MAX and (deeper or float(a.low) < float(a.hpMax) * PATRON_HURT)
		if up:
			p.level = int(p.level) + 1
		if deeper:
			news.append("常連の%sが、初めて%sへ行った！（Lv%d）" % [p.name, floorName(d, floor_i), p.level])
		elif up:
			news.append("常連の%sがLv%dになった" % [p.name, p.level])
		stay.append(p)
	d.patrons = stay
	if stay.size() < DungeonSim.PATRON_MAX and int(d.operatingMonths) > BEGINNER_MONTHS and hash01(s.seed, s.turn, 1600 + hashText(str(d.id)) % 97) < PATRON_JOIN:
		var best = null
		for a in sim.adventurers:
			if a.outcome == "satisfied" and not a.has("patron") and (best == null or a.level > best.level):
				best = a
		var used: Array = []
		for x in s.dungeons:
			used.append_array(x.patrons.map(func(p): return p.name))
		var names: Array = PATRON_NAMES.filter(func(n): return not used.has(n))
		if best != null and names.size():
			var name: String = names[int(floor(hash01(s.seed, s.turn, 1700 + hashText(str(d.id)) % 97) * names.size())) % names.size()]
			var deep := 0
			for st in best.steps:
				deep = maxi(deep, int(st.cell) / GRID_CELLS)
			d.patrons.append({"name": name, "type": best.type, "job": best.job, "trait": best.trait, "level": int(best.level), "visits": 1, "deep": deep, "tired": 0, "cold": 0})
			news.append("%s（Lv%d）が この店を気に入って、常連になった！" % [name, best.level])
	return news

# 常連の今の気持ち：{text, tone good/warn/bad}
static func patronMood(d: Dictionary, p: Dictionary) -> Dictionary:
	if int(p.cold) > 0:
		return {"text": "次も楽しめないと、もう来ない", "tone": "bad"}
	if patronTired(d, p) > DungeonSim.PATRON_FREE:
		return {"text": "同じ作りに あきてきた", "tone": "warn"}
	if int(p.deep) < floorsOf(d) - 1:
		return {"text": "もっと奥の階へ行きたい", "tone": "good"}
	return {"text": "この店が気に入っている", "tone": "good"}

# あきてきた常連がいるとき、あといくつ置き場所を変えると新しく感じるか（いなければ0）
static func patronNeed(d: Dictionary) -> int:
	if not d.patrons.any(func(p): return int(p.cold) > 0 or patronTired(d, p) > DungeonSim.PATRON_FREE):
		return 0
	return maxi(0, PATRON_FRESH - patronChanged(d))

static func validPatrons(d: Dictionary) -> bool:
	var list = d.get("patrons")
	var look = d.get("patronMap")
	var news = d.get("patronNews")
	if not (list is Array) or list.size() > DungeonSim.PATRON_MAX or not (look is Dictionary) or not (news is Array) or news.size() > DungeonSim.PATRON_MAX + 1:
		return false
	for t in news:
		if not (t is String) or t.length() > 80:
			return false
	for k in look:
		if not (k is String) or not k.is_valid_int() or str(int(k)) != k or int(k) < 0 or int(k) >= GRID_CELLS * FLOOR_MAX or not PATRON_LOOK.has(look[k]):
			return false
	var seen := {}
	for p in list:
		if not (p is Dictionary) or p.size() != 9 or not PATRON_NAMES.has(p.get("name")) or seen.has(p.name) or not DungeonSim.TYPES.has(p.get("type")) or not DungeonSim.JOBS.has(p.get("job")) or not DungeonSim.TRAITS.has(p.get("trait")):
			return false
		seen[p.name] = true
		for k in [["level", 1, 99], ["visits", 1, 100000], ["deep", 0, FLOOR_MAX - 1], ["tired", 0, 99], ["cold", 0, PATRON_COLD - 1]]:
			if not is_int(p.get(k[0])) or p[k[0]] < k[1] or p[k[0]] > k[2]:
				return false
	return true

static func monsterMarket(seed, month, id, count = 9) -> float:
	if month < MONSTER_MARKET_FROM:
		return 1
	var i := hashText(str(id)) % 997
	var wave := 0.62 * JsMath.js_sin(float(month) * (0.55 + (i % 7) * 0.09) + (int(seed) % 991) * 0.017 + i * 0.9) + 0.38 * (hash01(seed, month, i + 7) * 2 - 1)
	# 相場・ニュース・はやりが重なっても、いつもの0.45〜2倍の中におさめる
	return js_round(clampf((1 + 0.3 * wave) * monsterNewsFactor(seed, month, id, count) * trendPrice(seed, month, id), 0.45, 2.0) * 100) / 100.0

static func saleCash(count, rate) -> int:
	return int(floor(count * rate + 1e-9))

# ===== 宝箱の中身 =====
const CRAFT_SHAPES := ["ring", "sword", "staff", "crown"]
const CRAFT_SOUL_IDS := ["none", "normal", "silver", "gold", "rainbow"]
const CRAFT_COLOR_IDS := ["red", "blue", "black", "white", "gold"]

static func craftId(shape, soul, color):
	var id := "my-%s-%s-%s" % [js_str(shape), js_str(soul), js_str(color)]
	return id if craftItem(id) != null else null

static var craftMemo := {}
static func craftItem(id):
	if not (id is String):
		return null
	var m: PackedStringArray = id.split("-")
	if m.size() != 4 or m[0] != "my" or not CRAFT_SHAPES.has(m[1]) or not CRAFT_SOUL_IDS.has(m[2]) or not CRAFT_COLOR_IDS.has(m[3]):
		return null
	if craftMemo.has(id):
		return craftMemo[id]
	var shape := m[1]
	var soul := m[2]
	var color := m[3]
	var f: Dictionary = craftShapes[shape]
	var p: Dictionary = craftSouls[soul]
	var tier: int = int(VITA_TIER.get(soul, 0))
	var item := {"name": "%s%s%s" % [craftColors[color].name, p.word, f.name], "kind": "自作の宝", "crafted": true, "shape": shape, "soul": soul, "color": color,
		"material": f.cost, "cost": f.cost + tier * VITA.base, "lure": js_round(f.lure * p.power), "joy": js_round(f.joy * p.power), "fame": js_round(f.fame * p.power), "heal": f.get("heal", 0),
		"hint": "%s%s" % [f.hint, ("。%sをこめて、ふつうの%sの%s倍の力" % [p.name, f.name, js_str(p.power)]) if tier else ""]}
	item.make_read_only()
	craftMemo[id] = item
	return item

static func itemInfo(id):
	if chestItems.has(id):
		return chestItems[id]
	return craftItem(id)

static func chestItemsFor(c) -> Dictionary:
	var out := {}
	for k in (c if c is Dictionary else {}):
		out[k] = itemInfo(k)
	return out

static func chestKeys(c) -> Array:
	var out: Array = []
	for k in (c if c is Dictionary else {}):
		if itemInfo(k) != null:
			out.append(k)
	return out

static func emptyChest() -> Dictionary:
	var out := {}
	for k in CHEST_IDS:
		out[k] = 0
	return out

static func validChest(c) -> bool:
	if not (c is Dictionary) or c.size() > CHEST_IDS.size() + 24:
		return false
	for k in CHEST_IDS:
		if not c.has(k):
			return false
	for k in c:
		if itemInfo(k) == null or not is_int(c[k]) or c[k] < 0 or c[k] > 9999:
			return false
	return true

static func chestCount(d: Dictionary) -> float:
	var n := 0.0
	for k in chestKeys(d.get("chest")):
		n += or0(d.chest[k])
	return n

static func chestGoods(d: Dictionary) -> float:
	var n := 0.0
	for k in chestKeys(d.get("chest")):
		if not itemInfo(k).get("mimic", false):
			n += or0(d.chest[k])
	return n

# 宝1個で CHEST_SERVE 人分（ユーザー指示 2026-12-23：冒険者それぞれに宝箱を用意する）。冒険者を歩かせるときは人数分にふやし、月末に使った個数へもどす
const CHEST_SERVE := 10
static func chestServings(chest: Dictionary) -> Dictionary:
	var out := {}
	for k in chest:
		out[k] = int(or0(chest[k])) * CHEST_SERVE
	return out

# 使った個数（left：のこった人数分）。1人でも開けた宝は1個ぶんなくなる
static func chestUsed(chest: Dictionary, left: Dictionary) -> Dictionary:
	var out := {}
	for k in chest:
		out[k] = int(or0(chest[k])) - int(floor(or0(left.get(k)) / float(CHEST_SERVE)))
	return out

static func chestLure(d: Dictionary) -> float:
	var goods := chestGoods(d)
	if not goods:
		return 0
	var n := 0.0
	for k in chestKeys(d.chest):
		if not itemInfo(k).get("mimic", false):
			n += itemInfo(k).lure * or0(d.chest[k])
	return n / goods

# 宝の魅力 → 来る冒険者のLv（ユーザー指示 2026-12-24：宝のランクが上がると冒険者のランクも上がる）。
# 銀貨2・霊薬3・鉄の剣5・魔剣7・秘宝11。安い宝ほど、はっきり弱い客になる
static func lureLevel(lure: float) -> float:
	return maxf(1.0, minf(2 + lure / 3, 2 + (lure - 6) * 0.75))

# 魔物1匹が相手にできる冒険者のLv。これより強い客には、力が（相手にできるLv ÷ 客のLv）倍に落ちる（MONSTER_WEAK まで）
const MONSTER_REACH := 4.0
const MONSTER_WEAK := 0.4
static func monsterReach(power: float) -> int:
	return maxi(1, int(floor(power * MONSTER_REACH + 0.001)))

static func reachFactor(power: float, level) -> float:
	return clampf(float(monsterReach(power)) / maxf(1.0, float(level)), MONSTER_WEAK, 1.0)

static func chestCost(taken) -> float:
	var n := 0.0
	for k in chestKeys(taken):
		n += itemInfo(k).cost * or0(taken[k])
	return n

static func chestFame(taken) -> float:
	var n := 0.0
	for k in chestKeys(taken):
		n += itemInfo(k).fame * or0(taken[k])
	return n

static func chestText(c, empty := "からっぽ") -> String:
	var parts: Array = []
	for k in chestKeys(c):
		if c[k] > 0:
			parts.append("%s%s" % [itemInfo(k).name, js_str(c[k])])
	return "・".join(parts) if parts.size() else empty

static func _sale_zero(s: Dictionary) -> void:
	if truthy(s.get("saleDraft")):
		s.saleDraft["vita"] = 0

# 宝1つにこめるヴィータ
static func craftVita(t) -> int:
	return int(VITA_TIER.get(t.get("soul", "none"), 0)) if t is Dictionary and t.get("crafted", false) else 0

static func fillChest(s: Dictionary, id, item, quantity) -> Dictionary:
	var d = find_dungeon(s, id)
	var t = itemInfo(item)
	if locked(s) or d == null:
		return {"ok": false, "message": "今は宝を入れられません。"}
	if t == null or not is_int(quantity) or quantity < 1 or quantity > 999:
		return {"ok": false, "message": "宝の種類か数が おかしいです。"}
	var crafted: bool = t.get("crafted", false)
	if crafted:
		var can := canCraft(s, t.shape, t.soul)
		if not can.ok:
			return can
	var material: float = t.material if crafted else t.cost
	var need_vita: int = craftVita(t) * quantity
	if s.material < material * quantity:
		return {"ok": false, "message": "宝の製作素材が 足りません。"}
	if need_vita > int(s.get("vita", 0)):
		return {"ok": false, "message": "ヴィータが足りません（あと%s）。" % js_str(need_vita - int(s.get("vita", 0)))}
	for k in d.chest.keys():
		if k != item and not truthy(d.chest[k]) and not chestItems.has(k):
			d.chest.erase(k)
	if not d.chest.has(item) and d.chest.size() >= CHEST_IDS.size() + 24:
		return {"ok": false, "message": "宝箱に 入れる種類が 多すぎます。"}
	if or0(d.chest.get(item)) + quantity > 9999:
		return {"ok": false, "message": "宝箱がいっぱいです。"}
	s.material -= material * quantity
	if need_vita:
		s.vita -= need_vita
		_sale_zero(s)
	d.chest[item] = or0(d.chest.get(item)) + quantity
	if crafted and not s.crafted.has(item):
		s.crafted.push_front(item)
		s.crafted.resize(mini(s.crafted.size(), 8))
	var head = craftHead(s) if crafted else null
	var wage_before: float = or0(head.wage) if head != null else 0.0
	var up: bool = crafted and craftGrow(s, quantity)
	var raised := "月給は%s魔貨に 上がります。" % js_str(head.wage) if up and head.wage > wage_before else ""
	# JS では宝を作らないとき levelUp がない（undefined）
	return {"ok": true, "levelUp": up if crafted else null, "message": "%sの宝箱に %sを%s個入れた。%s" % [d.name, ("自作の宝「%s」" % t.name) if crafted else t.name, js_str(quantity), ("%sの腕が上がった（Lv%s）！%s" % [head.name, js_str(head.level), raised]) if up else ""]}

static func takeFromChest(d: Dictionary, n) -> Dictionary:
	var taken := emptyChest()
	for i in int(n):
		var best = null
		for k in chestKeys(d.chest):
			if not itemInfo(k).get("mimic", false) and d.chest[k] > 0 and (best == null or d.chest[k] > d.chest[best]):
				best = k
		if best == null:
			break
		d.chest[best] -= 1
		taken[best] = or0(taken.get(best)) + 1
	return taken

# ===== 製作部 =====

static func craftHead(s: Dictionary):
	return deptHead(s, "craft")

static func craftLevel(s: Dictionary) -> int:
	var p = craftHead(s)
	return maxi(1, int(p.level) + statBonus(p, "dex")) if p != null else 0

static func _who(field: String, value) -> String:
	var who: Array = []
	for r in craftSkills:
		if craftSkills[r][field].has(value):
			who.append(r)
	return "・".join(who)

static func canCraft(s: Dictionary, shape, soul) -> Dictionary:
	var p = craftHead(s)
	if p == null:
		return {"ok": false, "message": "製作部に 担当の魔族を 任命しよう。"}
	var k := craftSkill(p.race)
	if not k.shapes.has(shape):
		return {"ok": false, "message": "%s（%s）は%sを作れません。%sなら作れます。" % [p.name, p.race, craftShapes.get(shape, {}).get("name", "その形"), _who("shapes", shape)]}
	var lv := craftLevel(s)
	if lv < CRAFT_SOUL_LEVELS[soul]:
		return {"ok": false, "message": "%sをこめるには、担当の腕前が Lv%sになる 必要があります（今Lv%s。Lvと きようさで上がる）。" % [craftSouls[soul].name, js_str(CRAFT_SOUL_LEVELS[soul]), js_str(lv)]}
	return {"ok": true}

static func canForge(s: Dictionary, part) -> Dictionary:
	var p = craftHead(s)
	if p == null:
		return {"ok": false, "message": "製作部に 担当の魔族を 任命しよう。"}
	if not craftSkill(p.race).forge.has(part):
		return {"ok": false, "message": "%s（%s）は%sをきたえられません。%sならきたえられます。" % [p.name, p.race, forgeParts[part].name, _who("forge", part)]}
	return {"ok": true}

# 作った数だけ、担当に経験が入る（毎月の働きの経験とはべつ）
static func craftGrow(s: Dictionary, n) -> bool:
	var p = craftHead(s)
	return p != null and addXp(s, p, n) > 0

# ===== しかけをきたえる =====
static func emptyForge() -> Dictionary:
	return {"trap": 0, "pit": 0, "secret": 0}

static func validForge(f) -> bool:
	if not (f is Dictionary) or f.size() != 3:
		return false
	for k in forgeParts:
		if not is_int(f.get(k)) or f[k] < 0 or f[k] > FORGE_MAX:
			return false
	return true

static func forgeQuote(s: Dictionary, part):
	var lv = s.get("forge", {}).get(part) if s.get("forge") is Dictionary else null
	if forgeParts.has(part) and typeof(lv) in [TYPE_INT, TYPE_FLOAT] and lv < FORGE_MAX:
		return forgeCosts[int(lv)]
	return null

static func forgePart(s: Dictionary, part) -> Dictionary:
	var cost = forgeQuote(s, part)
	var info = forgeParts.get(part)
	if locked(s):
		return {"ok": false, "message": "月末を終えてから きたえよう。"}
	if info == null:
		return {"ok": false, "message": "きたえるしかけを選ぼう。"}
	if not partUnlocked(s, part):
		return {"ok": false, "message": "%sを置けるようになってから、きたえられます。" % info.name}
	var can := canForge(s, part)
	if not can.ok:
		return can
	if s.forge[part] < FORGE_MAX and s.forge[part] >= forgeLicenseMax(s, part):
		var need = forgeLicenseNeed(part, s.forge[part] + 1)
		return {"ok": false, "message": "%sを%s段目に きたえるには、総務部に「%s」を持つ魔族が必要です。" % [info.name, js_str(s.forge[part] + 1), LICENSES[need].name]}
	if cost == null:
		return {"ok": false, "message": "%sはもう いちばん強いです。" % info.name}
	if s.material < cost.material or int(s.get("vita", 0)) < cost.vita:
		return {"ok": false, "message": "素材%sと ヴィータ%sが 必要です。" % [js_str(cost.material), js_str(cost.vita)]}
	s.material -= cost.material
	s.vita -= int(cost.vita)
	_sale_zero(s)
	s.forge[part] += 1
	return {"ok": true, "message": "%sをきたえた（段階%s）：%s。" % [info.name, js_str(s.forge[part]), info.steps[int(s.forge[part]) - 1]]}


# ----- ダンジョンの評価（直近50人の口コミの平均、ユーザー指示） -----
# 生きて帰った冒険者が1人1つ、帰り方で口コミの★をつける（満足5・ピンチ4.2・ものたりない2.6・ストレス1）。
# 宝を持ち帰った人は+0.5（5まで）。倒しすぎ（倒れた人が35%をこえた分）は、仲間が「こわい店」と★1をつける（宣伝部の広報でへる）。
# d.scores に直近 REVIEW_MAX 人ぶんの★を持ち、d.rating はその平均（小数第1位まで）。まだだれも来ていなければ REVIEW_START
const REVIEW_MAX := 50
const REVIEW_START := 3.0
const REVIEW_SCORE := {"satisfied": 5.0, "pinch": 4.2, "bored": 2.6, "stressed": 1.0}
const REVIEW_SCARY := 1.0
const REVIEW_TREASURE := 0.5
const REVIEW_KILL_LINE := 0.22

static func reviewAverage(list: Array) -> float:
	if list.is_empty():
		return REVIEW_START
	var sum := 0.0
	for v in list:
		sum += float(v)
	return js_round(sum / list.size() * 10) / 10.0

# その月の口コミ（ならびは店と月で決まるまぜかた。50人をこえる月も、帰り方の割合がかたよらない）
# early：入口の近くで いきなり襲われて逃げた人の数（ピンチのうち。★REVIEW_EARLY）
const REVIEW_EARLY := 2.0
const REVIEW_SEEN := 3.0  # 仲間が運ばれていくのを見た
const REVIEW_PHOTO := 0.5  # 出口の記念撮影
static func monthReviews(counts: Dictionary, treasure: int, guard: float, key: String, month: int, early := 0, seen := 0, photo := 0) -> Array:
	var out: Array = []
	var bumped := 0
	var startled := 0
	# 宝を持ち帰った人：★が低い人から順に+0.5（満足の人は5のまま）
	var order := ["stressed", "bored", "pinch", "satisfied"]
	for k in order:
		for i in int(counts.get(k, 0)):
			var v: float = REVIEW_SCORE[k]
			if k == "pinch" and startled < early:
				startled += 1
				v = REVIEW_EARLY
			elif bumped < treasure:
				bumped += 1
				v = minf(5.0, v + REVIEW_TREASURE)
			out.append(v)
	# 記念撮影をした人は★+REVIEW_PHOTO（★の低い人から。改善指示5）
	var snapped := 0
	for i in out.size():
		if snapped >= photo:
			break
		if out[i] < 5.0:
			out[i] = minf(5.0, out[i] + REVIEW_PHOTO)
			snapped += 1
	# 仲間が担架で運ばれていくのを見た人の口コミ（改善指示3）：★の高い人から REVIEW_SEEN まで下がる
	var lowered := 0
	for i in range(out.size() - 1, -1, -1):
		if lowered >= seen:
			break
		if out[i] > REVIEW_SEEN:
			out[i] = REVIEW_SEEN
			lowered += 1
	var defeated := int(counts.get("defeated", 0))
	var visitors := defeated + out.size()
	if visitors > 0:
		var excess := float(defeated) - REVIEW_KILL_LINE * visitors
		if excess > 0:
			for i in int(js_round(excess * (1.0 - clamp_(guard, 0, GUARD_MAX)))):
				out.append(REVIEW_SCARY)
	var seed := hashText(key)
	var keyed: Array = []
	for i in out.size():
		keyed.append([hash01(seed, month, 3100 + i), i])
	keyed.sort_custom(func(a, b): return a[0] < b[0] or (a[0] == b[0] and a[1] < b[1]))
	return keyed.map(func(e): return out[e[1]])

static func addReviews(d: Dictionary, list: Array) -> void:
	var all: Array = d.scores + list
	d.scores = all.slice(maxi(0, all.size() - REVIEW_MAX))
	d.rating = reviewAverage(d.scores)

# 口コミを足したら評価がいくつになるか（予想）
static func reviewPreview(d: Dictionary, list: Array) -> float:
	var all: Array = d.scores + list
	return reviewAverage(all.slice(maxi(0, all.size() - REVIEW_MAX)))



# 売店（ユーザー指示 2026-12-23）：店番（clerkId）が、ダンジョンの中で回復薬を売る。ねだんは店ごとに d.stallPrice。
#   だれがいくらで買うかは DungeonSim（体力が減った人ほど高くても買う）。仕入れの数は店番のすばやさ、売る力はかわいさ（cha）とLv
const STALL_PRICES := {"fair": {"name": "良心的", "price": 1.0, "hint": "少しのけがでも買う。口コミが上がるが、もうけは少なく、売り切れやすい"},
	"normal": {"name": "ふつう", "price": 3.0, "hint": "体力が7割くらいまでへった人が買う"},
	"rip": {"name": "ボッタクリ", "price": 6.0, "hint": "体力が 半分くらいまで へった人が、しぶしぶ買う。口コミが下がる"}}
const HERB_COST := 0.5
const CURE_COST := 1.0  # 解毒薬1つの仕入れ（ねだんは回復薬と同じ）
# 魔導薬局（ユーザーの決定 2026-12-27：地図に建てる）：会社に1つ。売店の薬の仕入れが PHARMACY.buy 倍になり、どの店番でも解毒薬を売れる。
#   魔導薬師が総務部にいると建てられる（いなくなっても、建てた薬局は動く）。保存は s.pharmacies（版56）
const PHARMACY := {"cost": 30, "max": 1, "buy": 0.5}
const STALL_TALK := 2  # 親切な店のうわさ：良心的なねだんで買った人1人につき、この人数の口コミが上がる
static func hasStall(d: Dictionary) -> bool:
	return roomsOf(d).has("stall")

static func stallInput(s: Dictionary, d: Dictionary) -> Dictionary:
	var p = person(s, d.get("clerkId"))
	if p == null or truthy(p.get("injury")) or not hasStall(d):
		return {}
	return {"price": STALL_PRICES[d.get("stallPrice", "normal")].price, "stock": int(8 + 2 * statOf(p, "agi") + 2 * p.level),
		"skill": js_round((1.0 + 0.06 * (statOf(p, "cha") - 5) + 0.03 * (p.level - 1)) * 100) / 100.0,
		"cure": STALL_PRICES[d.get("stallPrice", "normal")].price if sellsCure(s, p) else 0.0}

# 解毒薬を売れるか（会社に魔導薬局があるか、店番が魔導薬師）
static func sellsCure(s: Dictionary, p) -> bool:
	return hasPharmacy(s) or hasLicense(p, "herbalist")

static func hasPharmacy(s: Dictionary) -> bool:
	return not s.get("pharmacies", []).is_empty()

# 魔導薬局を建てられないわけ（建てられるなら ""）
static func pharmacyProblem(s: Dictionary) -> String:
	if s.pharmacies.size() >= PHARMACY.max:
		return "魔導薬局は、会社に1つだけです"
	if not generalLicensed(s, "herbalist"):
		return "総務部に「%s」がいると建てられます" % LICENSES.herbalist.name
	return ""

# 1か月の売上と仕入れ（魔貨、整数）
static func stallMonth(s: Dictionary, d: Dictionary, sim: Dictionary) -> Dictionary:
	var n := int(sim.get("stall", {}).get("sold", 0))
	var price: float = STALL_PRICES[d.get("stallPrice", "normal")].price
	var cures := int(sim.get("stall", {}).get("cures", 0))
	var cure_sales := js_round(cures * price)
	var buy: float = PHARMACY.buy if hasPharmacy(s) else 1.0
	var cure_cost := ceilf(cures * CURE_COST * buy)
	return {"sales": js_round(n * price) + cure_sales, "cost": ceilf(n * HERB_COST * buy) + cure_cost, "cureSales": cure_sales, "cureCost": cure_cost}

# 生還者の宿（副業。ユーザー指示 2026-12-25「逃げられても儲かる仕組み」「儲けは人間のお金で入る」）：ダンジョンのそばに1軒。
#   倒れずに、けがをして（体力が INN_HURT より下で）帰った人が泊まる。けがが重いほど高い。宿代はゴールドで入る（両替所で魔貨にかえる）。
#   店主（hostId）がいないと休み。泊まれる人数は店主のすばやさ、宿代は店主のみりょく（cha）とLvで上がる。保存は店ごとの d.inn＝{built, price} と hostId。
const INN := {"cost": 40, "upkeep": 1}
# 強壮薬（ユーザーの決定 2026-12-27）：薬局で作り、店ごとに魔物へ飲ませる。今月は魔物が TONIC.on 倍、来月は TONIC.tired 倍の強さ（つかれている月は飲めない）。
#   魔導薬局があり、総務部に魔導薬師と危険呪物取扱者がいると作れる。保存は d.tonic＝""・"on"・"tired"（版57）
const TONIC := {"cost": 8, "size": 6, "on": 1.25, "tired": 0.8}
const TONIC_STATES := ["", "on", "tired"]

static func tonicCost(d: Dictionary) -> int:
	return int(TONIC.cost + TONIC.size * d.size)

static func tonicPower(d: Dictionary) -> float:
	return TONIC.on if d.get("tonic", "") == "on" else TONIC.tired if d.get("tonic", "") == "tired" else 1.0

# 強壮薬を作れないわけ（作れるなら ""）
static func tonicProblem(s: Dictionary) -> String:
	if not hasPharmacy(s):
		return "魔導薬局がいります"
	if not ["herbalist", "poisonB"].all(func(id): return generalLicensed(s, id)):
		return "総務部に%sがいると作れます" % licenseNames(["herbalist", "poisonB"])
	return ""

static func giveTonic(s: Dictionary, id) -> Dictionary:
	var d = find_dungeon(s, id)
	if locked(s) or d == null or not d.opened or d.tonic != "":
		return {"ok": false, "message": "今は強壮薬を 飲ませられません。"}
	var why := tonicProblem(s)
	if why != "":
		return {"ok": false, "message": why + "。"}
	if s.maka < tonicCost(d):
		return {"ok": false, "message": "強壮薬には %s魔貨が必要です。" % js_str(tonicCost(d))}
	s.maka -= tonicCost(d)
	d.tonic = "on"
	return {"ok": true, "message": "%sの魔物が 強壮薬を飲んだ。今月は強いけれど、来月はつかれて 弱くなります。" % d.name}

# 月末：飲んだ店は つかれ、つかれた店は もとにもどる
static func tonicMonth(s: Dictionary) -> void:
	for d in s.dungeons:
		d.tonic = "tired" if d.tonic == "on" else ""

const INN_HURT := 0.7
# 温泉（ユーザーの決定 2026-12-27）：宿につける。もっと軽いけが（体力が SPA.hurt より下）の人も泊まり、宿代が SPA.fee 倍。ふつうの宿代なら泊まった人の口コミが上がる。
#   温泉鑑定士が総務部にいると作れる（いなくなっても、作った温泉はのこる）。保存は d.inn.spa（版56）
const SPA := {"cost": 40, "upkeep": 1, "hurt": 0.85, "fee": 1.25}
const INN_WARDS := [{"id": "heavy", "name": "重いけが", "below": 0.3, "fee": 1.0}, {"id": "mid", "name": "けが", "below": 0.5, "fee": 0.6}, {"id": "light", "name": "軽いけが", "below": INN_HURT, "fee": 0.3}]
const INN_PRICES := {"normal": {"name": "ふつう", "mul": 1.0, "hint": "けがをして 帰った人が泊まる。けがが重いほど、宿代が高い"},
	"rip": {"name": "ボッタクリ", "mul": 1.8, "hint": "宿代は1.8倍。軽いけがの人は泊まらず、泊まった人の 口コミが下がる"}}

static func emptyInn() -> Dictionary:
	return {"built": false, "price": "normal", "spa": false, "herb": false}

static func validInn(d: Dictionary) -> bool:
	var n = d.get("inn")
	return n is Dictionary and n.size() == 4 and n.get("built") is bool and n.get("spa") is bool and (n.built or not n.spa) and n.get("herb") is bool and (n.spa or not n.herb) and INN_PRICES.has(n.get("price")) and (n.built or d.get("hostId") == null)

static func hasInn(d: Dictionary) -> bool:
	return d.get("inn") is Dictionary and d.inn.built

# ----- 魔物飼育場（ユーザーの決定 2026-12-26：地図の上に、ダンジョンとは別に建てる。買うかわりに魔物を育てる） -----
#   魔獣飼養管理士が総務部にいると建てられる（いなくなっても、建てた飼育場は動く）。毎月ヴィータをエサにして、育ちきると手持ちに入る。
#   あくまで補助（ユーザーの決定 2026-12-26「これで全部まかなえるということのない感じ」）：会社に1つ、育つのは Lv1 だけ、数も少しだけ。
#   強い魔物ほど時間がかかる。すきな土地（FARM_HOME）で育てると多く育つ。
#   ねだんは相場（仕入れ値）でなく、いつものねだん price（G.monsterCost）で数える。保存は s.farms（版55）
const FARM := {"cost": 30, "max": 1, "value": 7.0, "feed": 0.5, "fit": 1.3, "care": 0.3}
const FARM_HOME := {"plains": ["rat", "skeleton"], "forest": ["snake", "spider"], "mountain": ["bat", "gargoyle"], "swamp": ["slime", "zombie"], "coast": ["slime", "ghost"]}

static func farmLicense() -> String:
	for id in LICENSE_IDS:
		if truthy(LICENSES[id].get("farm")):
			return id
	return ""

# 飼育場を建てられないわけ（建てられるなら ""）
static func farmProblem(s: Dictionary) -> String:
	if s.farms.size() >= FARM.max:
		return "魔物飼育場は、会社に1つだけです"
	if not generalLicensed(s, farmLicense()):
		return "総務部に「%s」がいると建てられます" % LICENSES[farmLicense()].name
	return ""

static func farmMonths(cost: float) -> int:
	return 2 if cost <= 5 else 3 if cost <= 16 else 4

# 1回に育つ数・かかる月・毎月のエサ（ヴィータ）
static func farmPlan(s: Dictionary, f: Dictionary, key: String, price: Callable) -> Dictionary:
	var cost: float = price.call(key)
	var months := farmMonths(cost)
	var worth: float = FARM.value
	var fit: bool = FARM_HOME.get(f.terrain, []).has(key.split(":")[0])
	var care: float = 1 + FARM.care * float(deptEffect(s, "monster").refill)
	var n := maxi(1, int(js_round(worth * months / cost * (FARM.fit if fit else 1.0) * care)))
	return {"months": months, "count": n, "feed": int(ceil(worth * FARM.feed / VITA.base)), "fit": fit}

static func emptyFarmLast() -> Dictionary:
	return {"key": null, "count": 0, "hungry": false}

# 育てる魔物をえらぶ（null＝休み）。変えると、はじめから育て直す
static func setFarm(s: Dictionary, id, key) -> Dictionary:
	for f in s.farms:
		if f.id == id:
			if locked(s):
				return {"ok": false, "message": "今は変えられません。"}
			if f.breed != key:
				f.breed = key
				f.grown = 0
			return {"ok": true, "message": "%sは、%s。" % [f.name, "お休み" if key == null else "今月の月末から育ち始めます"]}
	return {"ok": false, "message": "飼育場が見つかりません。"}

# 月末：エサをやり、育ちきったら手持ちに入れる。エサが足りない月は育たない（へりはしない）
static func farmMonth(s: Dictionary, price: Callable) -> Dictionary:
	var out := {"feed": 0, "worth": 0.0, "lines": []}
	for f in s.farms:
		f.last = emptyFarmLast()
		if f.breed == null:
			continue
		var plan := farmPlan(s, f, f.breed, price)
		if int(s.vita) < plan.feed:
			f.last.hungry = true
			out.lines.append("%sのエサ（ヴィータ%d）が足りず、今月は育たなかった。" % [f.name, plan.feed])
			continue
		s.vita -= plan.feed
		out.feed += plan.feed
		f.grown += 1
		if f.grown < plan.months:
			continue
		f.grown = 0
		f.total += plan.count
		f.last = {"key": f.breed, "count": plan.count, "hungry": false}
		s.monsters[f.breed] = or0(s.monsters.get(f.breed)) + plan.count
		out.worth += plan.count * float(price.call(f.breed))
	return out

static func validFarm(f, ranks: Array) -> bool:
	var l = f.get("last")
	return (f.get("breed") == null or ranks.has(f.breed)) and f.has("breed") and is_int(f.get("grown")) and f.grown >= 0 and f.grown < 4 and is_int(f.get("total")) and f.total >= 0 \
		and l is Dictionary and l.size() == 3 and l.get("hungry") is bool and is_int(l.get("count")) and l.count >= 0 and l.has("key") and (l.key == null or ranks.has(l.key))

# 宿を建てられるようになったか（会話 inn を見た）
static func innKnown(s: Dictionary) -> bool:
	return s.talksSeen.has("inn")

static func buildInn(s: Dictionary, id) -> Dictionary:
	var d = find_dungeon(s, id)
	if locked(s) or d == null or not innKnown(s):
		return {"ok": false, "message": "今は宿を建てられません。"}
	if d.inn.built:
		return {"ok": false, "message": "この店の宿は もう建っています。"}
	if not d.opened:
		return {"ok": false, "message": "先にダンジョンを 公開しよう。"}
	if s.maka < INN.cost:
		return {"ok": false, "message": "宿を建てるには %s魔貨が必要です。" % js_str(INN.cost)}
	s.maka -= INN.cost
	d.inn.built = true
	return {"ok": true, "message": "%sのそばに「生還者の宿」を建てた。店主を任命すると、けがをして 帰った客が 泊まります。" % d.name}

# 温泉を作れないわけ（作れるなら ""）
static func spaProblem(s: Dictionary, d: Dictionary) -> String:
	if d.inn.spa:
		return "この宿には もう温泉があります"
	if not generalLicensed(s, "onsen"):
		return "総務部に「%s」がいると作れます" % LICENSES.onsen.name
	if s.maka < SPA.cost:
		return "温泉を作るには%s魔貨が必要です" % js_str(SPA.cost)
	return ""

static func buildSpa(s: Dictionary, id) -> Dictionary:
	var d = find_dungeon(s, id)
	if locked(s) or d == null or not hasInn(d):
		return {"ok": false, "message": "今は温泉を作れません。"}
	var why := spaProblem(s, d)
	if why != "":
		return {"ok": false, "message": why + "。"}
	s.maka -= SPA.cost
	d.inn.spa = true
	return {"ok": true, "message": "%sの宿に、温泉がわいた。もっと軽いけがの 客も泊まり、宿代も上がります。" % d.name}

# 薬湯（ユーザーの決定 2026-12-27）：温泉に薬を入れる。重いけがの人の宿代が HERB_BATH.heavy 倍。魔導薬師と温泉鑑定士が総務部にいると作れる。保存は d.inn.herb（版57）
const HERB_BATH := {"cost": 30, "heavy": 1.5}
static func herbBathProblem(s: Dictionary, d: Dictionary) -> String:
	if not d.inn.spa or d.inn.herb:
		return "この宿には作れません"
	if not ["herbalist", "onsen"].all(func(id): return generalLicensed(s, id)):
		return "総務部に%sがいると作れます" % licenseNames(["herbalist", "onsen"])
	if s.maka < HERB_BATH.cost:
		return "薬湯を作るには%s魔貨が必要です" % js_str(HERB_BATH.cost)
	return ""

static func buildHerbBath(s: Dictionary, id) -> Dictionary:
	var d = find_dungeon(s, id)
	if locked(s) or d == null or not hasInn(d):
		return {"ok": false, "message": "今は薬湯を作れません。"}
	var why := herbBathProblem(s, d)
	if why != "":
		return {"ok": false, "message": why + "。"}
	s.maka -= HERB_BATH.cost
	d.inn.herb = true
	return {"ok": true, "message": "%sの温泉が、薬湯になった。重いけがの客が、高い宿代で泊まります。" % d.name}

static func innUpkeep(d: Dictionary) -> int:
	return (INN.upkeep + (SPA.upkeep if d.inn.spa else 0)) if hasInn(d) else 0

# 宿の受け入れ（店主がいない・けがなら空）：beds＝1か月に泊まれる人数、skill＝宿代の倍率
static func innHost(s: Dictionary, d: Dictionary) -> Dictionary:
	var p = person(s, d.get("hostId"))
	if not hasInn(d) or p == null or truthy(p.get("injury")):
		return {}
	return {"beds": int(8 + 2 * statOf(p, "agi") + 2 * p.level), "skill": js_round((1.0 + 0.06 * (statOf(p, "cha") - 5) + 0.03 * (p.level - 1)) * 100) / 100.0}

# 1か月の泊まり客と宿代（ゴールド、整数）。けがの重い人から先に泊まる
static func innMonth(s: Dictionary, d: Dictionary, sim: Dictionary) -> Dictionary:
	var out := {"guests": 0, "gold": 0, "full": 0, "gouged": 0, "relaxed": 0, "heavy": 0, "mid": 0, "light": 0}
	var host := innHost(s, d)
	if host.is_empty():
		return out
	for a in sim.get("adventurers", []):
		if a.outcome == "defeated" or a.steps.is_empty():
			continue
		var left: float = float(a.steps[-1].hp) / float(a.hpMax)
		for w in INN_WARDS:
			if left < (SPA.hurt if d.inn.spa and w.id == "light" else w.below):
				out[w.id] += 1
				break
	var rip: bool = d.inn.price == "rip"
	if rip:
		out.light = 0
	var beds: int = host.beds
	var sum := 0.0
	for w in INN_WARDS:
		var n := mini(beds, out[w.id])
		out.full += out[w.id] - n
		out[w.id] = n
		beds -= n
		out.guests += n
		sum += n * w.fee * (HERB_BATH.heavy if d.inn.herb and w.id == "heavy" else 1.0)
	out.gold = int(js_round(sum * host.skill * INN_PRICES[d.inn.price].mul * (SPA.fee if d.inn.spa else 1.0)))
	out.gouged = out.guests if rip else 0
	out.relaxed = out.guests if d.inn.spa and not rip else 0
	return out

# 宝箱補充係（店の役職。プレイヤーが任命する）：月の営業のあと、持ち帰られた宝を素材でつめなおす。
# rate＝つめなおす割合（すばやさ・Lv）、rare＝冒険者の落とした掘り出し物（魔剣か秘宝）を見つける見こみ（きようさ・Lv）
const KEEPER_RATE_MIN := 0.3
const KEEPER_RARE_MAX := 0.25
static func keeperEffect(s: Dictionary, d: Dictionary) -> Dictionary:
	var p = person(s, d.get("keeperId"))
	if p == null or truthy(p.get("injury")):
		return {"rate": 0.0, "rare": 0.0, "name": ""}
	var rate := clamp_(0.4 + 0.1 * (statOf(p, "agi") - 5) + 0.03 * p.level, KEEPER_RATE_MIN, 1.0)
	var rare := clamp_(0.06 + 0.03 * (statOf(p, "dex") - 5) + 0.01 * p.level, 0.02, KEEPER_RARE_MAX)
	return {"rate": js_round(rate * 100) / 100.0, "rare": js_round(rare * 100) / 100.0, "name": p.name}

# taken：この月に持ち帰られた宝。自作の宝とミミックはつめなおさない（自作は製作部で作る）。素材が足りない分はつめない
# dropped：ピンチで逃げた冒険者の数。あわてて落としていった装備（霊薬・鉄の剣）を、係が KEEPER_PICKUP×rate の割合でひろって宝箱にもどす（改善指示3。次の冒険者の餌になる）
const KEEPER_PICKUP := 0.25
static func keeperRefill(s: Dictionary, d: Dictionary, taken: Dictionary, visitors: int, dropped := 0) -> Dictionary:
	var fx := keeperEffect(s, d)
	var out := {"refilled": emptyChest(), "count": 0, "material": 0.0, "short": 0, "rare": "", "rareValue": 0.0, "picked": 0}
	if fx.rate <= 0:
		return out
	for item in CHEST_IDS:
		if item == "mimic":
			continue
		var want := int(js_round(or0(taken.get(item)) * fx.rate))
		var cost: float = chestItems[item].cost
		var n := mini(want, int(floor(s.material / cost)))
		n = mini(n, 9999 - int(or0(d.chest.get(item))))
		if n > 0:
			s.material -= cost * n
			d.chest[item] = or0(d.chest.get(item)) + n
			out.refilled[item] = n
			out.count += n
			out.material += cost * n
		out.short += maxi(0, want - n)
	var key := hashText(str(d.id))
	var pick := int(floor(dropped * fx.rate * KEEPER_PICKUP + 1e-9))
	for i in pick:
		var gear: String = "sword" if hash01(s.seed, s.turn, 5300 + key % 1000 + i) < 0.3 else "potion"
		if or0(d.chest.get(gear)) < 9999:
			d.chest[gear] = or0(d.chest.get(gear)) + 1
			out.picked += 1
			out.rareValue += float(chestItems[gear].cost)
	if visitors > 0 and hash01(s.seed, s.turn, 5100 + key % 1000) < fx.rare:
		var item: String = "blade" if hash01(s.seed, s.turn, 5200 + key % 1000) < 0.7 else "relic"
		if or0(d.chest.get(item)) < 9999:
			d.chest[item] = or0(d.chest.get(item)) + 1
			out.rare = item
			out.rareValue += float(chestItems[item].cost)
	return out

# 職業ごとの苦手な魔物（その職業の相手のときだけ力が上がる。上がり方は DungeonSim.FOE_POWER。数は仮）
const MONSTER_FOE := {"slime": "warrior", "bat": "mage", "spider": "priest", "gargoyle": "thief"}
const FOE_WHY := {"slime": "剣がききにくい", "bat": "すばやく、呪文のじゃまをする", "spider": "糸で動けず、いのれない", "gargoyle": "石の体に短剣がきかない"}
const JOB_NAMES := {"warrior": "戦士", "mage": "魔法使い", "priest": "僧侶", "thief": "シーフ"}

# 魔物の説明に足す「○○に強い」（苦手な職業がなければ空）
static func monsterFoeText(id: String) -> String:
	if not MONSTER_FOE.has(id):
		return ""
	return "%sに強い：%s" % [JOB_NAMES[MONSTER_FOE[id]], FOE_WHY[id]]

static func monsterEffects(d: Dictionary, level, _definitions, powerOf: Callable) -> Dictionary:
	var power := 0.0
	var foe := {}
	var total := 0.0
	var bats := 0.0
	var zombies := 0.0
	var g: Dictionary = d.get("garrison", {}) if d.get("garrison") is Dictionary else {}
	var count := 0.0
	var undead := 0.0
	var ghost := 0.0
	for k in g:
		count += g[k]
	for key in g:
		var n: float = g[key]
		var id: String = key.split(":lv")[0]
		var bonus := 1.4 if id == "snake" and level >= 7 else 1.25 if id == "skeleton" and count >= 16 else 1.2 if id == "rat" and count >= 24 else 1.3 if id == "spider" and level <= 4 else 1.0
		var one: float = powerOf.call(key)
		var pw: float = one * n * bonus * reachFactor(one, level)
		power += pw
		if id == "zombie" or id == "skeleton" or id == "ghost":
			undead += pw
		if id == "ghost":
			ghost += pw
		if MONSTER_FOE.has(id):
			foe[MONSTER_FOE[id]] = float(foe.get(MONSTER_FOE[id], 0.0)) + pw
		total += n
		if id == "bat": bats += n
		if id == "zombie": zombies += n
		if id == "ghost":
			bats += n / 2
			zombies += n / 2
	# undead・ghost：魔物の力のうち、ゾンビ・スケルトン・ゴースト／ゴーストの割合（僧侶・魔法使いが強い相手。DungeonSim の job_ward）
	return {"power": power, "lossFactor": 1 - 0.35 * zombies / maxf(1, total), "heatFactor": 1 - 0.35 * bats / maxf(1, total), "undead": undead / power if power > 0 else 0.0, "ghost": ghost / power if power > 0 else 0.0, "foe": foeShares(foe, power)}

# foe：職業ごとに、魔物の力のうち その職業の苦手な魔物の割合
static func foeShares(foe: Dictionary, power: float) -> Dictionary:
	var out := {}
	for k in foe:
		out[k] = float(foe[k]) / power if power > 0 else 0.0
	return out
