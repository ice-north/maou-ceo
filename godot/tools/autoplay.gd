extends SceneTree
# 自動プレイでバランスを点検する道具（ゲームの数字は変えない）。画面なしで、いくつかの「遊び方」で
# たくさんの種（世界）を24か月まで遊ばせ、破産・詰み・お金・称号・倒す割合・評価・もうけの内訳を数える。
# HTML 版の tools/autoplay.cjs を Godot に書き写したもの。乱数はゲームと同じ（種と月で決まる）ので、何度回しても同じ結果。
#
# ふつうは godot/tools/autoplay.sh で回す（4つ同時に動かして、最後に報告を作る）。1つずつ動かすとき（godot/ で）：
#   godot --headless --path . --script res://tools/autoplay.gd -- --seeds 30 --part 0 --parts 4 --json /tmp/a0.json
#   （--slack wise・fix・keep・leave・off：帳簿の「気になる行」の えらび方。--slacklog：1つずつ出す）
#   godot --headless --path . --script res://tools/autoplay.gd -- --report /tmp/a0.json,/tmp/a1.json --out ../tools/autoplay-report.md
# そのほか：--only <遊び方の名前>（1つだけ）・--months 24・--verbose（1ゲームずつ出す）
const Rating = preload("res://scripts/core/company_rating.gd")
const Core = preload("res://scripts/core/company_core.gd")
const G = preload("res://scripts/core/game_core.gd")
const Slack = preload("res://scripts/core/company_slack.gd")
const Story = preload("res://scripts/story/story.gd")
const Sim = preload("res://scripts/dungeon_sim.gd")

# ---------------------------------------------------------------------------
# 遊び方。数字は「どうふるまうか」だけで、ゲームの数字ではない。
#   fill      … 定員のうち魔物でうめる割合（fixed なら匹数）
#   strong    … 買える中でいちばん強い魔物（false ならいちばん安い）
#   treasure  … 宝箱に入れる宝と、箱に置いておきたい数
#   absorb    … 手に入れたヴィータのうち、売らずに取り込む割合（前の魂の版では銀・金・虹をほぼ全部取り込んでいたので、ねうちで同じくらいの6割）
#   stores    … 建てるダンジョンの数の上限
#   kinds     … 2つ目から建てる作り方
#   mines     … 鉱山の数
#   reserve   … 手元に残したい魔貨
#   rumor     … 宣伝部ができたら毎月 噂を流す・街の調査をする
#   trap      … ワナ・落とし穴の作動率（n回に1回）
#   copy      … まねっこダンジョンを買って子会社にする
#   idle      … 最初のダンジョンを公開したら、あとは月を進めて精算するだけ
#   aim       … 倒れる人の割合（予想）をこの はばに入れるよう、毎月 魔物の数を合わせる（null なら fill のまま）
#   deep      … おてほんの入口近くの宝箱をなくし、宝は奥の箱だけにする（奥へ引き込む）
# ---------------------------------------------------------------------------
const BASE := {"fill": 0.5, "fixed": 0, "strong": false, "treasure": ["coins", 3], "absorb": 0.6, "stores": 4, "kinds": ["cave"], "mines": 1, "farm": 0, "pharmacy": false, "spa": false, "herbbath": false, "tonic": false, "trip": false,
	"reserve": 25, "rumor": false, "trap": 1, "copy": false, "idle": false, "prHire": false, "aim": null, "deep": false, "grow": false, "stall": "", "inn": false, "fx": "", "full": false, "climb": false}
const STRATEGIES := [
	{"id": "バランス型", "note": "ほどほどに魔物と宝を置き、ヴィータは売って少し取り込む。増えたら2つ目・3つ目を建てる。噂も流す", "rumor": true, "copy": true},
	{"id": "倒しまくる型", "note": "定員いっぱいまで いちばん強い魔物を置き、ワナは毎回動く", "fill": 1.0, "strong": true, "reserve": 10, "rumor": true},
	{"id": "やさしい店型", "note": "魔物は3匹だけ、宝は霊薬、ワナは5回に1回。倒さず満足させる", "fixed": 3, "treasure": ["potion", 3], "trap": 5, "rumor": true},
	{"id": "宝重視型", "note": "いい宝（鉄の剣）を多めに入れる。2つ目から廃墟か塔", "treasure": ["sword", 3], "kinds": ["ruin", "tower"], "rumor": true},
	{"id": "魔物重視型", "note": "安い魔物を定員いっぱいまで置く", "fill": 1.0, "rumor": true},
	{"id": "宣伝重視型", "note": "宣伝部に担当を置き、毎月どの店にも噂を流し、街の調査もする", "rumor": true, "prHire": true, "reserve": 15},
	{"id": "ヴィータを売る型", "note": "ヴィータは全部売る。取り込まない", "absorb": 0.0, "rumor": true},
	{"id": "ヴィータを取り込む型", "note": "ヴィータはほとんど売らず、取り込んで魔力（称号）を上げる", "absorb": 0.9, "rumor": true},
	{"id": "奥引き込み型", "note": "宝箱は奥だけにして奥へ引き込み、倒れる人が1割前後（予想6〜16%）になるよう毎月 魔物の数を合わせる", "aim": [0.06, 0.16], "deep": true, "rumor": true, "copy": true},
	{"id": "広げる型", "note": "奥引き込み型と同じ作りで、2つ目の店より先に、最初の店を中・大へ広げる", "aim": [0.06, 0.16], "deep": true, "rumor": true, "grow": true},
	{"id": "宝をきらさない型", "note": "奥引き込み型と同じ作りで、来月 宝箱を開ける人の数だけ、毎月 銀貨を入れる（足りない素材は買う）", "aim": [0.06, 0.16], "deep": true, "rumor": true, "full": true},
	{"id": "宝と魔物を強くする型", "note": "奥引き込み型と同じ作りで、強い魔物を研究し、その魔物で守れる中でいちばんいい宝を入れる", "aim": [0.06, 0.16], "deep": true, "rumor": true, "climb": true},
	{"id": "売店型", "note": "奥引き込み型と同じ作りで、売店を置いて店番をつける（回復薬はふつうの値段）", "aim": [0.06, 0.16], "deep": true, "rumor": true, "stall": "normal"},
	{"id": "ボッタクリ売店型", "note": "売店型の、回復薬がボッタクリの値段", "aim": [0.06, 0.16], "deep": true, "rumor": true, "stall": "rip"},
	{"id": "飼育場型", "note": "バランス型と同じで、魔獣飼養管理士をとって魔物飼育場を建て、いちばん多く使う種類の魔物を育てる", "rumor": true, "copy": true, "farm": 1},
	{"id": "宿屋型", "note": "奥引き込み型と同じ作りで、どの店にも生還者の宿を建てて店主をつける", "aim": [0.06, 0.16], "deep": true, "rumor": true, "inn": true},
	{"id": "温泉型", "note": "宿屋型と同じで、温泉鑑定士をとって、どの宿にも温泉を作る", "aim": [0.06, 0.16], "deep": true, "rumor": true, "inn": true, "spa": true},
	{"id": "探索型", "note": "バランス型と同じで、1人多く雇い、手のあいた社員をいつも探索に出す", "aim": [0.06, 0.16], "deep": true, "rumor": true, "trip": true},
	{"id": "薬湯型", "note": "温泉型と同じで、魔導薬師もとって、温泉を薬湯にする", "aim": [0.06, 0.16], "deep": true, "rumor": true, "inn": true, "spa": true, "herbbath": true},
	{"id": "強壮薬型", "note": "薬局型と同じで、危険呪物取扱者もとって、飲める月はいつも強壮薬を飲ませる", "aim": [0.06, 0.16], "deep": true, "rumor": true, "stall": "normal", "pharmacy": true, "tonic": true},
	{"id": "薬局型", "note": "売店型と同じで、魔導薬師をとって魔導薬局を建てる", "aim": [0.06, 0.16], "deep": true, "rumor": true, "stall": "normal", "pharmacy": true},
	{"id": "波乗り型", "note": "奥引き込み型と同じ作りで、200魔貨をこえたお金を、上がりそうなニュースの出たゴールドにかえ、波が終わったらもどす", "aim": [0.06, 0.16], "deep": true, "rumor": true, "fx": "ride"},
	{"id": "魔力買い型", "note": "奥引き込み型と同じ作りで、毎月 買えるだけヴィータを買って取り込む", "aim": [0.06, 0.16], "deep": true, "rumor": true, "fx": "absorb"},
	{"id": "放置に近い型", "note": "最初のダンジョンを開けたら、あとは月を進めて精算するだけ", "idle": true},
]
const GOAL_IDS := ["starter", "growth", "master"]
static var RANK_NAMES: Array = Core.ranks.map(func(r): return r.name)

var args := {}
var cf_last := {}
var months_max := 24
var verbose := false
var drop_policy := ""  # --drop chest など：すべての店の落とし物の扱いをそろえる（くらべる用）

func _init() -> void:
	var raw := OS.get_cmdline_user_args()
	var i := 0
	while i < raw.size():
		var a: String = raw[i]
		if a.begins_with("--"):
			if i + 1 < raw.size() and not String(raw[i + 1]).begins_with("--"):
				args[a.substr(2)] = raw[i + 1]
				i += 1
			else:
				args[a.substr(2)] = true
		i += 1
	months_max = int(args.get("months", 24))
	drop_policy = String(args.get("drop", ""))
	verbose = args.has("verbose")
	if args.has("report"):
		var all: Array = []
		for p in String(args.report).split(","):
			var f := FileAccess.open(p, FileAccess.READ)
			if f == null:
				printerr("読めない：", p)
				continue
			all.append_array(bytes_to_var(f.get_buffer(f.get_length())))
		var md := report(all, int(args.get("seeds", 0)))
		var out := String(args.get("out", "autoplay-report.md"))
		var w := FileAccess.open(out, FileAccess.WRITE)
		w.store_string(md)
		print("%s に書きました（%dゲーム）" % [out, all.size()])
		quit(0)
		return
	var seed_count := int(args.get("seeds", 30))
	var part := int(args.get("part", 0))
	var parts := int(args.get("parts", 1))
	var results: Array = []
	var t0 := Time.get_ticks_msec()
	for k in seed_count:
		if k % parts != part:
			continue
		var seed := 1000 + k * 7919
		var base := G.initialState(seed)
		for st0 in STRATEGIES:
			if args.has("only") and st0.id != args.only:
				continue
			var st := BASE.duplicate(true)
			st.merge(st0, true)
			var r := play(seed, st, base)
			results.append(r)
			if verbose:
				print("%s 種%d：%dか月 魔貨%d 魔力%d 店%d 称号%d%s %s%s 次の称号に足りない：%s" % [st.id, seed, r.months.size(), int(r.final.get("maka", 0)), int(r.final.get("power", 0)), int(r.final.get("stores", 0)), int(r.final.get("rank", 0)), "（魔王%dか月目）" % r.maou if r.maou else "", "".join([12, 18, 24].map(func(m): return "-" if not r.milestones.has(m) else ("○" if r.milestones[m].won else "×"))), " 破産%d" % r.bankrupt if r.bankrupt else "",
					" ".join(Core.rankNeeds(G.state, mini(Core.ranks.size() - 1, int(G.state.lord.rank) + 1)).filter(func(n): return not n.ok).map(func(n): return "%s%s/%s" % [n.label, n.now, n.need]))])
		print("種%d 終わり（%d秒）" % [seed, (Time.get_ticks_msec() - t0) / 1000])
	var path := String(args.get("json", "user://autoplay.bin"))
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_buffer(var_to_bytes(results))
	print("%dゲームを %s に書きました（%d秒）" % [results.size(), path, (Time.get_ticks_msec() - t0) / 1000])
	quit(0)

# ---------------------------------------------------------------------------
# 1ゲーム
# ---------------------------------------------------------------------------
var st := {}
var layout_step := {}
var aim_target := {}

func S() -> Dictionary:
	return G.state

func play(seed: int, strategy: Dictionary, base: Dictionary) -> Dictionary:
	st = strategy
	layout_step = {}
	cf_last = {}
	aim_target = {}
	G.state = base.duplicate(true)
	G.saveReady = false
	G.state.introSeen = true
	var months: Array = []
	var events: Array = []
	var milestones := {}
	var bankrupt := 0
	var cf := {}
	var rows: Array = []
	var pl := {}  # 24か月ぶんの損益の勘定ごとの合計
	var maou := 0
	var frontier := 0  # 外の土地が開いた月
	var zero_streak := 0
	var stuck := 0
	var note := func(m: int, text: String) -> void: events.append("%dか月目：%s" % [m, text])

	var first = build("dungeon", "cave", 1)
	if first == null:
		return {"seed": seed, "strategy": st.id, "months": [], "events": ["最初のダンジョンを建てる場所がない"], "milestones": {}, "bankrupt": 0, "stuck": 1, "final": {}, "pl": {}, "maou": 0, "frontier": 0, "ratings": []}
	talks()
	prepare_and_open(first)
	if not first.opened:
		note.call(0, "最初のダンジョンを公開できなかった")
	for m in range(1, months_max + 1):
		var pl_before: Dictionary = S().books.pl.duplicate()
		var cf_before: Dictionary = cf_last
		var want := {}
		for d in S().dungeons:
			want[d.id] = [wanted(d), Core.visitorCap(d, Core.castleFactor(S()))]
		var year_before: int = S().books.year
		G.advanceMonth()
		if S().get("eventOpen") or G.pendingStoryEvent() != null:
			if not G.resolveStoryEvent(1):
				G.resolveStoryEvent(0)
			S().eventOpen = false
			G.advanceMonth()
		if S().settlement == null:
			note.call(m, "月を進められなかった")
			break
		var rep: Array = S().monthReport.duplicate(true)
		talks()
		handle_souls()
		G.finishSettlement()
		if S().settlement != null:
			G.autoSettle()
		if S().settlement != null:
			G.finishSettlement()
		var s := S()
		var cf_now: Dictionary = s.books.cf.duplicate()
		var mcf := {}
		if int(s.books.year) != year_before and s.books.reports.size():
			var cl: Dictionary = s.books.reports[s.books.reports.size() - 1].cf.lines
			for k in cl:
				mcf[k] = float(cl[k]) - float(cf_before.get(k, 0))
			for k in cf_now:
				mcf[k] = mcf.get(k, 0.0) + float(cf_now[k])
		else:
			for k in cf_now:
				mcf[k] = float(cf_now[k]) - float(cf_before.get(k, 0))
		cf_last = cf_now
		for d in s.dungeons:
			if d.opened and int(d.last.visitors) > 0:
				# 1つの店の1か月の記録（報告の「1つの店の1か月」）
				rows.append({"m": m, "id": d.id, "size": d.size, "want": want.get(d.id, [0, 0])[0], "cap": want.get(d.id, [0, 0])[1], "vis": int(d.last.visitors), "lv": d.last.avgLevel, "rate": d.rating, "vita": d.last.get("vita", 0), "hurt": d.last.get("vitaHurt", 0), "drops": d.last.get("drops", 0), "cost": d.last.cost, "profit": d.last.profit, "upkeep": d.last.upkeep, "innGuests": d.last.get("innGuests", 0), "innGold": d.last.get("innGold", 0), "host": d.hostId != null})
		# 損益の勘定（決算で 0 にもどったら、閉じた期の分を足す）
		var pl_now: Dictionary = s.books.pl
		if int(s.books.year) != year_before and s.books.reports.size():
			var closed: Dictionary = s.books.reports[s.books.reports.size() - 1].pl.lines
			for k in closed:
				pl[k] = pl.get(k, 0.0) + float(closed[k]) - float(pl_before.get(k, 0))
			for k in pl_now:
				pl[k] = pl.get(k, 0.0) + float(pl_now[k])
		else:
			for k in pl_now:
				pl[k] = pl.get(k, 0.0) + float(pl_now[k]) - float(pl_before.get(k, 0))
		var opened: Array = s.dungeons.filter(func(d): return d.opened)
		var visitors := 0
		var souls := 0
		var profit := -Core.deptWage(s)
		var zero := 0
		var reasons: Array = []
		var raids := 0
		var covered := 0
		for i in rep.size():
			var r: Dictionary = rep[i]
			raids += int(r.get("raidLoss", 0))
			if String(r.get("reason", "")).contains("代わりにボスを務めた"):
				covered += 1
			visitors += int(r.visitors)
			souls += int(r.souls)
			profit += float(r.profit)
			if i < s.dungeons.size() and s.dungeons[i].opened and int(r.visitors) == 0:
				zero += 1
				reasons.append(String(r.get("reason", "")))
		var ratings: Array = opened.map(func(d): return float(d.rating))
		if args.has("trace"):
			print("%dか月目 魔貨%d 来た%d 倒れた%d %s" % [m, int(s.maka), visitors, souls, " | ".join(rep.map(func(r): return String(r.get("reason", "")).left(160)))])
		# 飼育場：今月やられた魔物のねうちと、育った魔物のねうち（何割をまかなえるか）
		var used := 0.0
		for r in s.monthReport:
			used += float(r.get("monsterCost", 0))
		var bred := 0.0
		for f in s.farms:
			if f.last.key != null:
				bred += f.last.count * G.monsterCost(f.last.key)
		months.append({"plan": s.books.policy, "met": Rating.policyState(s.books.reports[-1]) if s.books.reports.size() else null, "grade": Rating.current(s), "works": Core.WORK_LANES.keys().filter(func(l): return Core.workNow(s, l) != null).size(), "soon": Core.WORK_LANES.keys().filter(func(l): return Core.workNow(s, l) != null and Core.workNow(s, l).left == 1).size(), "done": s.works.news.size(), "castle": int(s.castle), "guard": int(s.throne.guard) if s.throne != null else 0, "used": used, "bred": bred, "cf": mcf, "material": float(s.material), "m": m, "maka": float(s.maka), "debt": float(s.debt), "visitors": visitors, "souls": souls, "profit": profit, "stores": opened.size(),
			"rank": int(s.lord.rank), "power": float(s.lord.power), "zero": zero, "reasons": reasons, "raids": raids, "covered": covered, "worth": float(Core.balanceSheet(s, G.price_fn()).get("equity", 0)), "ratings": ratings,
			"shops": rep.map(func(r): return float(r.profit)),
			"famous": [s.named.last.id, s.named.last.result] if s.named.last != null and int(s.named.last.month) == m else null,  # その月に来た有名人と結果
			"sales": Core.monthSales(s)})
		if Core.truthy(s.map.open) and not frontier:
			frontier = m
		if s.lord.rank >= Core.ranks.size() - 1 and not maou:
			maou = m
			if verbose:
				print("  魔王になった月 %d：配下%d 魔力%d ★%.2f もうけ%d" % [m, int(Core.followers(s)), int(Core._lord_power(s)), Core.companyRating(s), int(s.cumulativeProfit)])
		if opened.size() and visitors == 0:
			zero_streak += 1
		else:
			zero_streak = 0
		if zero_streak == 3:
			note.call(m, "3か月続けて、どの店にもだれも来ない")
			if not stuck:
				stuck = m
		if Core.truthy(s.outcome):
			var goal := Core.goals(s)
			if String(s.outcome).begins_with("経営破綻"):
				bankrupt = m
				note.call(m, s.outcome)
				break
			milestones[String(goal.config.id)] = milestone(s, goal, m)
			if not Core.continueScenario(s).ok:
				break
		if Core.maouNow(s) and String(Core.scenario(s).id) == "master":  # 魔王になったら最終話。そのあとは期限なしなので、ここで終わる
			milestones["master"] = milestone(s, Core.goals(s), m)
			break
		if m >= months_max:
			break
		talks()
		if Core.truthy(s.map.open) and not frontier:
			frontier = m
		if st.idle:
			continue
		month_start(m)
		play_fx()
	var s := S()
	var opened2: Array = s.dungeons.filter(func(d): return d.opened)
	if not milestones.has(String(Core.scenario(s).id)):
		milestones[String(Core.scenario(s).id)] = milestone(s, Core.goals(s), 0)
	var r := {"seed": seed, "strategy": st.id, "months": months, "events": events, "milestones": milestones, "bankrupt": bankrupt, "stuck": stuck, "maou": maou, "frontier": frontier, "pl": pl,
		"rows": rows, "ratings": opened2.map(func(d): return float(d.rating)),
		"final": {"maka": float(s.maka), "debt": float(s.debt), "stores": opened2.size(), "rank": int(s.lord.rank), "power": float(s.lord.power), "people": s.people.size(),
			"worth": float(Core.balanceSheet(s, G.price_fn()).get("equity", 0)), "copycats": s.copycats.size(), "subs": s.copycats.filter(func(c): return c.get("owned", false)).size(),
			"named": s.named.met.size(), "visitors": float(s.stats.visitors), "escaped": float(s.stats.escaped)}}
	return r

# 上限（定員×2）をかける前に、来たがっている人の数（game_core.gd の operatingMonth と同じ式。月ごとの運はのぞく）
func wanted(d: Dictionary) -> int:
	var near = G.cityAccess(d.x, d.y)
	if near == null:
		return 0
	return int(G.dungeonDemand(d.x, d.y, d.terrain, Core.chestLure(d), d.rating, near) * Core.sizePull(d) * G._effect_visitors() * Core.deptEffect(G.state, "pr").visitors * Core.awarenessFactor(d) * Core.rivalFactor(G.state, d) * Core.copyFactor(G.state, d) * Core.trendVisit(G.state, d) * Core.rankVisitFactor(G.state) * Core.roomComfort(d).visitorFactor * Core.roomRating(d).visitorFactor * Core.roomDanger(d).visitorFactor)

# 会話（物語の案内）を見終える：パーツの段階が開き、部署ができる
func talks() -> void:
	var s := S()
	for i in 12:
		var t = Story.settlementTalk(s) if s.settlement != null else Story.pendingTalk(s)
		if t == null:
			return
		if args.has("talks"):
			print("会話 %d %s %s %d" % [int(s.turn), t.id, t.kind, int(s.seed)])
		Story.finishTalk(s, t)

# 建てる場所：街から道がつながり、街から115以上はなれ、ほかの施設からはなれた所のうち、人がいちばん来そうな所
func best_site(type: String, kind: String, size: int):
	var s := S()
	s.build = {"type": type, "kind": kind, "size": size, "armed": true, "relocateId": null}
	var best = null
	if kind == "ruin":
		for r in s.map.ruins:
			if s.dungeons.any(func(d): return d.ruinId == r.id):
				continue
			var near = G.cityAccess(r.x, r.y)
			if near == null:
				continue
			var score := G.dungeonDemand(r.x, r.y, G.terrainAt(r.x, r.y), 6, 3, near)
			if best == null or score > best.score:
				best = {"p": {"x": r.x, "y": r.y}, "cost": G.buildCostAt(r.x, r.y), "score": score}
		return best
	if args.has("site") and type == "dungeon":  # --site light＝光の柱の所、--site mid＝緑（ちょうどよい）の まん中くらいの所
		var lit := G.firstSites() if s.dungeons.is_empty() else G.nextSites()
		if args.site == "mid" and s.dungeons.size():
			lit = mid_sites()
		if lit.size():
			return {"p": lit[0].pos, "cost": G.buildCostAt(lit[0].pos.x, lit[0].pos.y), "score": 0.0}
	var others: Array = s.dungeons + s.mines + s.farms + s.pharmacies + s.copycats
	for c in sites():
		var p: Dictionary = c.p
		if others.any(func(f): return G.distance(f, p) < 60):
			continue
		var cost := G.buildCostAt(p.x, p.y)
		var score: float = c.mine * 10 - cost if type == "mine" else (1.0 if Core.FARM_HOME[G.terrainAt(p.x, p.y)].has(farm_key().split(":")[0]) else 0.0) if type == "farm" else c.demand - cost / 20.0
		if best == null or score > best.score:
			best = {"p": p, "cost": cost, "score": score}
	return best

# 緑の所を、来る人の数でならべた まん中（すすめられた色だけを見て えらんだ人）
func mid_sites() -> Array:
	var s := S()
	var out: Array = []
	for x in range(0, int(G.WORLD_W), 60):
		for y in range(0, int(G.WORLD_H), 60):
			var p := {"x": float(x), "y": float(y)}
			if not G.isLand(p) or not G.inOpenLand(p) or (s.dungeons + s.mines).any(func(f): return G.distance(f, p) < 100):
				continue
			var near = G.cityAccess(p.x, p.y)
			if near != null and G.siteGrade(near.d) == "good":
				out.append({"pos": p, "want": G.dungeonDemand(p.x, p.y, G.terrainAt(p.x, p.y), 6, 3, near)})
	out.sort_custom(func(a, b): return a.want > b.want)
	return out.slice(out.size() / 2, out.size() / 2 + 1)

# 建てられそうな場所の候補（街のまわり。種ごとに1回だけ計算する：道のさがし方が重いため）
var _sites := {}
func sites() -> Array:
	var s := S()
	var key := "%d|%d" % [s.seed, s.map.cities.size()]  # 外の土地が開いて街がふえたら、もう一度さがす
	if _sites.has(key):
		return _sites[key]
	var out: Array = []
	for c in s.map.cities:
		for rad in [120, 150, 185, 220]:
			for a in 16:
				var ang := a / 16.0 * TAU
				var p := {"x": float(G.js_round(c.x + cos(ang) * rad)), "y": float(G.js_round(c.y + sin(ang) * rad))}
				if p.x < 0 or p.y < 0 or p.x > G.WORLD_W or p.y > G.WORLD_H or not G.isLand(p) or not G.inOpenLand(p):
					continue
				var near = G.cityAccess(p.x, p.y)
				if near == null or near.d < 115:
					continue
				if s.map.cities.any(func(f): return G.distance(f, p) < 100):
					continue
				out.append({"p": p, "demand": G.dungeonDemand(p.x, p.y, G.terrainAt(p.x, p.y), 6, 3, near), "mine": float(G.miningPreview(p.x, p.y).yield)})
	_sites = {key: out}
	return out

func build(type: String, kind: String, size: int):
	var s := S()
	var site = best_site(type, kind, size)
	if site == null or s.material < site.cost:
		return null
	s.build = {"type": type, "kind": kind, "size": size, "armed": true, "relocateId": null}
	var before: int = s.dungeons.size() + s.mines.size() + s.farms.size() + s.pharmacies.size()
	var lane = null if type == "mine" else s.works.build.now  # 数か月かかる工事は、できた月に中を整える
	if type != "mine" and (lane != null or s.works.build.next != null):
		s.build.armed = false
		return null
	G.buildAt(site.p)
	if s.dungeons.size() + s.mines.size() + s.farms.size() + s.pharmacies.size() == before:
		s.build.armed = false
		return null
	return s.farms[s.farms.size() - 1] if type == "farm" else s.pharmacies[0] if type == "pharmacy" else s.mines[s.mines.size() - 1] if type == "mine" else s.dungeons[s.dungeons.size() - 1]

# 目標1つの結果。at＝達成した月（0＝まだ）
func milestone(s: Dictionary, goal: Dictionary, at: int) -> Dictionary:
	return {"won": goal.won, "at": at if goal.won else 0, "stores": goal.stores, "profit": goal.profit, "rank": int(s.lord.rank), "needRank": int(goal.config.rank), "needStores": int(goal.config.stores), "needProfit": float(goal.config.profit), "debt": float(s.debt), "power": float(s.lord.power), "followers": Core.followers(s)}

func strongest_key(d: Dictionary) -> String:
	var ranks := G.monsterRanks()
	if not st.strong and not Core.is_maou(d):
		# この店の客を相手にできる、いちばん安い魔物。いなければ いちばん強い魔物
		var lv: int = G.defenceOutlook(d).level
		var fit := ranks.filter(func(k): return Core.monsterReach(G.monsterPower(k)) >= lv)
		if fit.size():
			fit.sort_custom(func(a, b): return G.monsterCost(a) < G.monsterCost(b) if G.monsterCost(a) != G.monsterCost(b) else ranks.find(a) < ranks.find(b))
			return fit[0]
	var best: String = ranks[0]
	for k in ranks:
		if G.monsterPower(k) > G.monsterPower(best):
			best = k
	return best

# 魔物を目標の数までうめる（倉庫 → 足りなければ買う）
func restock(d: Dictionary) -> void:
	var s := S()
	var cap := G.dungeonCapacity(d)
	var target := mini(cap, int(st.fixed)) if st.fixed else maxi(4, int(G.js_round(cap * float(st.fill))))
	if st.aim != null:
		# 予想の倒れる割合を見て、目標の数を2匹ずつ上げ下げする
		var t: int = int(aim_target.get(d.id, maxi(4, int(G.js_round(cap * 0.4)))))
		if int(G.totalGarrison(d)) > 0 and Core.chestGoods(d) > 0:
			var rate: float = float(G.forecastBattle(d).rate)
			if rate < float(st.aim[0]):
				t += 2
			elif rate > float(st.aim[1]):
				t -= 2
		t = clampi(t, 2, cap)
		aim_target[d.id] = t
		target = t
	var need := target - int(G.totalGarrison(d))
	if need <= 0:
		return
	for key in s.monsters.keys():
		if need <= 0:
			break
		var k := mini(int(s.monsters[key]), need)
		if k > 0 and G.deployMonsters(d, key, k):
			need -= k
	if need <= 0:
		return
	var key := strongest_key(d)
	var price := G.monsterBuyPrice(key)
	var buy := mini(need, int(floor(maxf(0, s.maka - st.reserve) / maxf(1, price))))
	if buy > 0 and G.buyMonsters(key, buy):
		G.deployMonsters(d, key, buy)

# いま店が ほしがっている魔物（いちばん客の強い店の）
func farm_key() -> String:
	var s := S()
	var best: Dictionary = s.dungeons[0]
	for d in s.dungeons:
		if d.opened and float(d.last.avgLevel) > float(best.last.avgLevel):
			best = d
	return strongest_key(best).split(":")[0] + ":lv1"

func have_now(d: Dictionary) -> int:
	return int(Core.chestGoods(d))

# いまの いちばん強い魔物が相手にできる中で、いちばんいい宝
func best_treasure(d: Dictionary) -> String:
	var reach := 1
	for k in G.monsterRanks():
		reach = maxi(reach, Core.monsterReach(G.monsterPower(k)))
	var extra: int = G.defenceOutlook(d).level - int(G.js_round(Core.lureLevel(Core.chestLure(d)))) if Core.chestGoods(d) else 1
	var out := "coins"
	for id in ["sword", "blade", "relic"]:
		if int(G.js_round(Core.lureLevel(Core.chestItems[id].lure))) + extra <= reach:
			out = id
	return out

func refill_chest(d: Dictionary) -> void:
	var s := S()
	var item: String = best_treasure(d) if st.climb else st.treasure[0]
	var want: int = st.treasure[1]
	if st.full and d.opened:
		want = maxi(want, have_now(d) + int(G.chestNeed(d)[1]))
	var have := int(Core.chestGoods(d))
	if have >= want:
		return
	var cost: float = Core.itemInfo(item).cost
	if st.full and s.material < cost * (want - have) + 20:
		G.buyMaterials(int(minf(cost * (want - have) + 20 - s.material, maxf(0, s.maka - st.reserve))))
	var n := mini(want - have, int(floor(s.material / cost)))
	if n <= 0 and item != "coins":
		n = mini(want - have, int(floor(s.material / 3.0)))
		if n > 0:
			G.coreOp("fillChest", [d.id, "coins", n])
		return
	if n > 0:
		G.coreOp("fillChest", [d.id, item, n])

# 中の形：パーツが開いたら、おてほん（バイパスつき）を置き直す
func relayout(d: Dictionary) -> void:
	var s := S()
	if d.kind == "ruin":
		return
	var key := Core.PART_STEPS.filter(func(p): return s.unlocks.has(p.id)).size()
	if layout_step.get(d.id) == key:
		return
	var which := "loop" if s.material >= Core.TEMPLATE_COST + 10 else "simple"
	if Core.truthy(G.coreOp("templateRooms", [d.id, which]).get("ok")):
		layout_step[d.id] = key
		deepen(d)

# ヴィータ変換器が置けるようになったら、ボスのそばの床に1つ置く（倒れる人はボスの近くが多い）。st.noConverter なら置かない
func place_converter(d: Dictionary) -> void:
	var s := S()
	if st.get("noConverter", false) or d.kind == "ruin" or not Core.partUnlocked(s, "converter") or d.rooms.has("converter") or s.material < 12:
		return
	var boss: int = d.rooms.find("boss")
	if boss < 0:
		return
	var best := -1
	var best_d := 1 << 30
	var bx := boss % Core.GRID_W
	var by := boss / Core.GRID_W
	for i in d.rooms.size():
		if d.rooms[i] != "path":
			continue
		var dd: int = absi(i % Core.GRID_W - bx) + absi(i / Core.GRID_W - by)
		var open_n := 0
		for o in [-1, 1, -Core.GRID_W, Core.GRID_W]:
			var n: int = i + o
			if n >= 0 and n < d.rooms.size() and d.rooms[n] != "" and d.rooms[n] != "tunnel":
				open_n += 1
		dd += 0 if open_n <= 1 else 4  # 行き止まり（冒険者が通らない所）を先に
		if dd >= 2 and dd < best_d:
			best_d = dd
			best = i
	if best >= 0:
		var before: Dictionary = Core.roomStats(d)
		var old: String = d.rooms[best]
		G.coreOp("placeRoom", [d.id, best, "converter"])
		if before.ok and not Core.roomStats(d).ok:
			G.coreOp("placeRoom", [d.id, best, old])

# 宿屋型：宿を建てて、店主を任命する
func place_inn(d: Dictionary) -> void:
	var s := S()
	if not st.inn or not d.opened or not Core.innKnown(s):
		return
	if not d.inn.built and s.maka >= Core.INN.cost + 30 + st.reserve:
		G.coreOp("buildInn", [d.id])
	if st.spa and d.inn.built and s.maka >= Core.SPA.cost + 100 + st.reserve and Core.spaProblem(s, d) == "":
		G.coreOp("buildSpa", [d.id])
	if st.herbbath and d.inn.spa and s.maka >= Core.HERB_BATH.cost + 100 + st.reserve and Core.herbBathProblem(s, d) == "":
		G.coreOp("buildHerbBath", [d.id])
	if d.inn.built and d.hostId == null:
		var p = idle_person()
		if p == null and s.maka > 60 + st.reserve:
			p = hire_one(s.maka - st.reserve - 30)
		if p != null:
			Core.assign(s, p.id, d.id, "host")

# 売店型：店番を任命し、よく売れそうな床に売店を置く（候補12か所を歩かせてくらべる）
func place_stall(d: Dictionary) -> void:
	var s := S()
	if st.stall == "" or not d.opened or not Core.partUnlocked(s, "stall"):
		return
	d.stallPrice = st.stall
	if d.clerkId == null:
		var p = idle_person()
		if p == null and s.maka > 60 + st.reserve:
			p = hire_one(s.maka - st.reserve - 30)
		if p == null:
			return
		Core.assign(s, p.id, d.id, "clerk")
	if Core.hasStall(d) or s.material < 16:
		return
	var floors: Array = range(d.rooms.size()).filter(func(i): return d.rooms[i] == "path")
	var best := -1
	var top := 0
	for k in 12:
		var trial: Dictionary = d.duplicate()
		trial.rooms = d.rooms.duplicate()
		var i: int = floors[int(floors.size() * (k + 0.5) / 12)]
		trial.rooms[i] = "stall"
		var sold := int(Sim.run(G.simInput(trial, 40, G.adventurerLevel(d), "stall")).stall.sold)
		if sold > top:
			top = sold
			best = i
	if best >= 0:
		G.coreOp("placeRoom", [d.id, best, "stall"])

# 奥引き込み型：入口近くの宝箱（おてほんの左の部屋）を、かざり（なければ床）にかえる
func deepen(d: Dictionary) -> void:
	if not st.deep:
		return
	var cell := Core._at(4, 11)
	if d.rooms[cell] == "treasure":
		var part := "decor" if Core.partUnlocked(S(), "decor") and S().material >= 10 else "path"
		G.coreOp("placeRoom", [d.id, cell, part])

# ボスがいないダンジョンに、待機中の社員か、雇える中でいちばんよい魔族を任命する
func hire_one(max_cost: float):
	var s := S()
	# 応募者がいなければ募集を出す（来月、応募者が来る）
	if not Core.recruitOpen(s):
		if not Core.recruitPending(s):
			G.coreOp("postRecruit", [])
		return null
	var pool := Core.candidatePool(s)
	var order: Array = []
	for i in pool.size():
		if not Core.hireTaken(s, i) and pool[i].cost <= max_cost:
			order.append(i)
	order.sort_custom(func(a, b): return pool[a].level > pool[b].level if pool[a].level != pool[b].level else (pool[a].cost < pool[b].cost if pool[a].cost != pool[b].cost else a < b))
	for i in order:
		var r = G.coreOp("hire", [i])
		if r.ok:
			return r.person
	return null

func idle_person():
	var s := S()
	for p in s.people:
		if Core.assignment(s, p.id) == null and not s.general.has(p.id) and not s.depts.values().has(p.id) and not p.injury:
			return p
	return null

func hire_boss(d: Dictionary) -> bool:
	var s := S()
	if d.bossId != null and Core.person(s, d.bossId) != null:
		return true
	var p = idle_person()
	if p == null:
		p = hire_one(s.maka - st.reserve / 2.0)
	if p == null:
		return false
	Core.assign(s, p.id, d.id, "boss")
	return d.bossId != null

func prepare_and_open(d: Dictionary) -> bool:
	var s := S()
	if d.kind != "ruin" and not Core.roomStats(d).ok:
		var which := "loop" if s.material >= Core.TEMPLATE_COST and s.turn > 1 else "simple"
		G.coreOp("templateRooms", [d.id, which])
		deepen(d)
	if not hire_boss(d):
		return false
	restock(d)
	refill_chest(d)
	set_traps(d)
	return G.openDungeon(d)

func set_traps(d: Dictionary) -> void:
	if int(st.trap) != 1:
		for part in ["trap", "pit"]:
			if d.trapRate.get(part) != int(st.trap):
				Core.setTrapRate(S(), d.id, part, int(st.trap))

# ヴィータ：取り込む割合ぶんは取り込み、残りは売る（両替所が開いてから）
func handle_souls() -> void:
	var s := S()
	var have := int(s.vita)
	if have > 0:
		var keep := 0 if st.idle else mini(have, int(floor(have * float(st.absorb))))
		if keep > 0:
			G.coreOp("absorbVita", [keep])
		if int(s.vita) > 0 and G.marketReady():
			G.sellVita(int(s.vita))
	# ゴールド（街の店の売り上げ）：毎月 全部を魔貨にかえる（レートを待つと、手元の魔貨が足りない月が出て損をした）
	if s.gold > 0 and (st.fx != "ride" or not gold_rising() or s.debt > s.maka):
		G.exchangeGold(int(s.gold))

# 上がりそうなニュースの波が、まだ続いていそうか（月の動きも見る。先のレートは見ない）
func gold_rising() -> bool:
	var m: int = G.vitaMonth()
	var n = Core.fxLastNews("gold", S().seed, m)
	return n != null and n.up and (int(n.month) == m or G.goldPrice(m) >= G.goldPrice(m - 1) * 0.97)

# 波乗り型・魔力買い型：月のはじめの買い物のあと、のこったお金で両替する
func play_fx() -> void:
	var s := S()
	if st.fx == "" or not G.fxOpen():
		return
	if st.fx == "ride" and gold_rising() and G.goldPrice() < 1.08 and s.maka > 210:
		G.exchange("maka", "gold", int(s.maka) - 200)
	elif st.fx == "absorb" and s.maka > 100:
		var n := mini(int(s.maka) - 90, G.fxMax("maka", "vita"))
		if G.fxQuote("maka", "vita", n) > 0 and G.exchange("maka", "vita", n).ok:
			G.coreOp("absorbVita", [int(s.vita)])

# 月のはじめの準備
# 帳簿の「気になる行」の えらび方。--slack wise（ふだん。入れる人数に空きがあるかで えらぶ）・fix・keep・leave・off（起きない）
func pick_slack() -> void:
	var how := String(args.get("slack", "wise"))
	if how == "off":
		S().slack.next = int(S().turn) + 5
		return
	if not Slack.ready(S()):
		return
	var c: Dictionary = S().slack.case
	if args.has("slacklog"):
		print("気になる行 %d月 %s %s %s → %s（%s/%s 外%s）" % [S().turn, c.stage, c.id, c.was, c.now, c.now[0], c.cap, c.out])
	if c.stage == "result" or Slack.KINDS[c.id].good:
		G.chooseSlack("ok")
		return
	if how == "wise":
		var full: bool = c.now[0] >= c.cap * 0.95
		how = "keep" if (full and c.out[1] >= c.cap * 0.08 if c.id == "spend" else full and c.out[1] >= c.cap * 0.05 if c.id == "rough" else c.now[0] <= c.cap * 0.9) else "fix"
	if not G.chooseSlack(how).ok:
		G.chooseSlack("leave")

func month_start(m: int) -> void:
	pick_slack()
	exam_result()
	# 来年の方針：年ごとに順番にえらぶ（目標の数の点検用）
	if Core.policyOpen(G.state):
		Core.setPolicy(G.state, Rating.POLICY_IDS[int(G.state.books.year) % 3])
	var s := S()
	# --drop shop：ヴィータを売れるようになり、お金に余裕ができたら街の店を開く
	if drop_policy == "shop" and not s.townShop.built and G.marketReady() and s.maka >= Core.TOWN_SHOP.cost + 60:
		G.coreOp("openTownShop", [])
	for d in s.dungeons:
		relayout(d)
		place_converter(d)
		place_stall(d)
		place_inn(d)
		if drop_policy != "" and Core.DROP_POLICIES.has(drop_policy) and (drop_policy != "shop" or s.townShop.built):
			d.dropPolicy = drop_policy
		if not d.opened:
			prepare_and_open(d)
			continue
		hire_boss(d)
		if d.integrity < 3 and s.material >= 20:
			G.repairDungeon(d)
		restock(d)
		refill_chest(d)
		set_traps(d)
	# 宣伝部ができたら、噂・調査
	if st.rumor and G.deptOpen("pr"):
		for d in s.dungeons:
			if d.opened and s.maka > st.reserve + 10:
				G.coreOp("spreadRumor", [d.id, s.turn])
		if s.maka > st.reserve + 10:
			G.coreOp("surveyTown", [s.turn])
	# 本社：余ったお金で建てかえる
	var house = Core.nextCastle(s)
	if house != null and s.lord.rank >= house.rank and s.maka >= house.maka + 150:
		var short := int(house.gold) - int(s.gold)
		if short > 0 and s.maka >= house.maka + 150 + short * G.goldPrice() * 1.1:
			G.exchange("maka", "gold", int(ceil(short * G.goldPrice() * 1.1)))
		G.coreOp("buildCastle", [])
	# 玉座の間：いちばん強い宝の店（客がいちばん強い店）のボスになる
	if s.throne != null and not args.has("nothrone"):
		var seat = null
		if Core.maouSite(s):
			var maou = build("dungeon", "castle", 3)
			if maou != null and verbose:
				print("  %dか月目 魔王城を建てた" % int(s.turn))
		for d in s.dungeons:
			if Core.is_maou(d):
				seat = d
				if d.bossId != Core.LORD_ID and not s.throne.injury:
					Core.assign(s, Core.LORD_ID, d.id, "boss")
				if not d.opened:
					prepare_and_open(d)
				break
			if d.opened and (seat == null or Core.chestLure(d) > Core.chestLure(seat)):
				seat = d
		if seat != null and Core.assignment(s, Core.LORD_ID) == null and not s.throne.injury:
			Core.assign(s, Core.LORD_ID, seat.id, "boss")
	# 研究：魔物の種類（素材）・建設（魔貨）
	if s.material >= G.monsterTypeResearchCost() + 60 and s.research.monsterTypes < 4 + (3 if m > 12 else 0):
		G.researchMonsters("type")
	if st.climb and s.material >= G.monsterLevelResearchCost() + 40:
		G.researchMonsters("level")
	architects(st)
	# 広げる：お金と素材に余裕ができたら、総務部の迷宮建築士で店を大きくする
	if st.grow:
		for d in s.dungeons:
			var quote = Core.expansionQuote(d, d.size + 1, G.maxDungeonScale())
			if d.opened and quote != null and s.material >= quote + 40:
				G.coreOp("expand", [d.id, d.size + 1])
	# 部の担当：宣伝部・経理部・魔物管理部ができていたら、安い魔族を雇って任命する（宣伝重視は宣伝部を先に・余裕がなくても）
	for dept in ["pr", "finance", "monster"]:
		if not G.deptOpen(dept) or s.depts.get(dept) != null:
			continue
		var floor_maka: float = 40.0 if (st.prHire and dept == "pr") else 60.0 + st.reserve
		if s.maka < floor_maka:
			continue
		var p = idle_person()
		if p == null:
			p = hire_one(s.maka - st.reserve - 30)
		if p != null:
			Core.assign(s, p.id, null, dept)
	# M&A：まねっこを買えるだけのお金があれば子会社にする
	if st.copy:
		for c in s.copycats:
			if not c.get("owned", false) and s.maka >= Core.copyPrice(c) + 100 + st.reserve:
				G.coreOp("buyCopycat", [c.id])
	# 鉱山
	if s.mines.size() < st.mines and m >= 2 and s.maka > st.reserve:
		var mine = build("mine", "cave", 1)
		if mine != null and verbose:
			print("  %dか月目：鉱山（月に素材%s）" % [m, mine.yield])
	if st.pharmacy and s.dungeons.size() >= 2 and Core.pharmacyProblem(s) == "":
		build("pharmacy", "cave", 1)
	if st.tonic and Core.tonicProblem(s) == "":
		for d in s.dungeons:
			if d.opened and d.tonic == "" and s.maka >= Core.tonicCost(d) + 60 + st.reserve:
				G.coreOp("giveTonic", [d.id])
	if st.trip and Core.tripOpen(s) and s.trip == null:
		var idle: Array = s.people.filter(func(p): return Core.assignment(s, p.id) == null and not Core.truthy(p.injury))
		if idle.is_empty() and s.dungeons.size() >= 2:
			var hand = hire_one(s.maka - st.reserve - 60)
			if hand != null:
				idle = [hand]
		if idle.size():
			var goal_place := ""
			for place in Core.TRIP_IDS:
				if goal_place == "" or Core.tripSkill(s, place, [idle[0].id]) + (2 if not s.finds.has(Core.TRIP_PLACES[place].find) else 0) > Core.tripSkill(s, goal_place, [idle[0].id]) + (2 if not s.finds.has(Core.TRIP_PLACES[goal_place].find) else 0):
					goal_place = place
			if s.maka >= Core.tripCost(s, goal_place, [idle[0].id]) + 40 + st.reserve:
				G.coreOp("startTrip", [goal_place, [idle[0].id]])
	# 飼育場：建てて、いちばん多く使う魔物を育てる
	if st.farm:
		if s.farms.size() < st.farm and s.dungeons.size() >= 2 and Core.farmProblem(s) == "":
			build("farm", "cave", 1)
		for f in s.farms:
			if f.grown == 0 and f.breed != farm_key():
				G.setFarm(f.id, farm_key())
	# 2つ目から：魔貨と素材に余裕があれば建てる
	var goal := mini(int(st.stores), int(Core.scenario(s).stores))
	var want_more: bool = s.dungeons.size() < goal and (not st.grow or s.dungeons[0].size > 1) and s.dungeons.all(func(d): return d.opened and d.last.visitors > 0) and m >= 4
	if want_more and s.maka >= 40 + st.reserve:
		var kinds: Array = st.kinds
		var kind: String = kinds[s.dungeons.size() % kinds.size()]
		var size := G.maxDungeonScale()
		if s.material < 150 and s.maka > 150 + st.reserve:
			G.buyMaterials(int(minf(150, s.maka - 100 - st.reserve)))
		var d = build("dungeon", kind, size)
		if d == null and kind != "cave":
			d = build("dungeon", "cave", 1)
		if d != null:
			prepare_and_open(d)
	# 素材が少なくなったら買う
	if s.material < 30 and s.maka > 60 + st.reserve:
		G.buyMaterials(30)

# 総務部に1人置いて、迷宮建築士の試験を受けさせる（店を広げるため）。二級のあと、広げる遊び方なら一級も
# 講習に出す（4か月目から、発表は終わった月）。すぐ始まったら、その場で結果まで
func take_exam(pid, id: String) -> void:
	if not Core.workPending(S(), "beginExam") and bool(G.coreOp("beginExam", [pid, id]).ok):
		exam_result()

func exam_result() -> void:
	if S().exam == null:
		return
	for i in Core.EXAM_ROUNDS.size():
		if not Core.examRound(S(), i).win:
			G.coreOp("cheerExam", [i])
			break
	G.coreOp("finishExam", [])

func architects(st: Dictionary) -> void:
	var s := S()
	if not Core.generalOpen(s):
		return
	if s.general.is_empty():
		var p = idle_person()
		if p == null and s.maka > 70 + st.reserve:
			p = hire_one(s.maka - st.reserve - 30)
		if p == null:
			return
		Core.assign(s, p.id, null, "general")
	var goals := ["architect", "architect1"].slice(0, 2 if st.grow else 1)
	if st.farm:
		goals.append("beastkeeper")
	if st.pharmacy:
		goals.append("herbalist")
	if st.spa:
		goals.append("onsen")
	if st.herbbath:
		goals.append("herbalist")
	if st.tonic:
		goals.append_array(["trapper", "poisonB"])
	for id in goals:
		if Core.generalLicensed(s, id):
			continue
		for pid in s.general:
			if s.maka >= Core.LICENSES[id].fee + st.reserve + 35 and bool(Core.canExam(s, Core.person(s, pid), id).ok):
				take_exam(pid, id)
				return
		return

# ---------------------------------------------------------------------------
# 報告
# ---------------------------------------------------------------------------
static func pct(a: float, b: float) -> String:
	return "-" if b == 0 else "%d%%" % int(G.js_round(a / b * 100))

static func med(xs: Array) -> float:
	if xs.is_empty():
		return 0.0
	var a := xs.duplicate()
	a.sort()
	return a[a.size() / 2]

static func rng(xs: Array) -> String:
	if xs.is_empty():
		return "-"
	return "%d（%d〜%d）" % [int(G.js_round(med(xs))), int(G.js_round(xs.min())), int(G.js_round(xs.max()))]

static func num(x: float) -> String:
	return str(int(G.js_round(x)))

func report(all: Array, seeds: int) -> String:
	var md: Array = []
	var by := {}
	for r in all:
		if not by.has(r.strategy):
			by[r.strategy] = []
		by[r.strategy].append(r)
	var n_seeds := 0
	for k in by:
		n_seeds = maxi(n_seeds, by[k].size())
	md.append("# 自動プレイの結果（Godot 版、%dの種 × %dの遊び方、%dか月）" % [n_seeds, by.size(), months_max])
	md.append("")
	md.append("`godot/tools/autoplay.sh` で作った報告（ゲームの数字は変えていない。種と月で決まるので、何度回しても同じ結果）。")
	md.append("")
	md.append("遊び方：")
	for s0 in STRATEGIES:
		if by.has(s0.id):
			md.append("- **%s**：%s" % [s0.id, s0.note])
	md.append("")
	md.append("## まとめ")
	md.append("")
	md.append("| 遊び方 | 破産 | 詰み（3か月だれも来ない） | 終わりの魔貨 中央（最小〜最大） | 終わりの純資産 中央（最小〜最大） | 店の数 中央 | 赤字の月 | 倒す割合 | 店の評価★ 中央（最小〜最大） | 1か月の最高もうけ | ボスのけがでお休み | ボスが休んで代わりが入った | 討伐隊が来た |")
	md.append("|---|---|---|---|---|---|---|---|---|---|---|---|---|")
	for s0 in STRATEGIES:
		if not by.has(s0.id):
			continue
		var rs: Array = by[s0.id]
		var n := rs.size()
		var ms: Array = []
		for r in rs:
			ms.append_array(r.months)
		var vis := 0.0
		var sou := 0.0
		for m in ms:
			vis += m.visitors
			sou += m.souls
		var ratings: Array = []
		for r in rs:
			ratings.append_array(r.ratings)
		var store_months := 0
		var injured := 0
		var covered := 0
		var raids := 0
		var best_profit := -1e9
		for m in ms:
			store_months += int(m.stores)
			best_profit = maxf(best_profit, float(m.profit))
			raids += int(m.get("raids", 0))
			covered += int(m.get("covered", 0))
			for reason in m.reasons:
				if String(reason).contains("ボスがけがを治していて"):
					injured += 1
		var rating_text := "-" if ratings.is_empty() else "%.1f（%.1f〜%.1f）" % [med(ratings), ratings.min(), ratings.max()]
		md.append("| %s | %s | %s | %s | %s | %s | %s | %s | %s | %s | %s | %s | %s |" % [s0.id, pct(rs.filter(func(r): return r.bankrupt).size(), n), pct(rs.filter(func(r): return r.stuck).size(), n),
			rng(rs.map(func(r): return r.final.get("maka", 0.0))), rng(rs.map(func(r): return r.final.get("worth", 0.0))), num(med(rs.map(func(r): return float(r.final.get("stores", 0))))),
			pct(ms.filter(func(m): return m.profit < 0).size(), ms.size()), pct(sou, vis),
			rating_text, num(best_profit), pct(injured, store_months), pct(covered, store_months), pct(raids, store_months)])
	md.append("")
	md.append("- 破産：あと払いが40魔貨に達して「経営破綻」で終わったゲームの割合。詰み：店を開けているのに、3か月続けて どの店にもだれも来なかったゲームの割合。")
	md.append("- 倒す割合：来た冒険者のうち、倒れた人の割合（冒険者の死亡率）。評価★：24か月目に公開しているすべての店の評価（直近50人の口コミの平均）。ボスのけがでお休み：公開中の店×月のうち、ボスのけがで店を閉めた割合。ボスが休んで代わりが入った：ボスはけがで休み、ほかの魔族が代わりに店を開けた割合。討伐隊が来た：討伐隊がせめてきた割合（どれも公開中の店×月のうち）。")
	md.append("")
	# 称号
	md.append("## 称号とチャレンジの目標")
	md.append("")
	md.append("| 遊び方 | %s | 終わりの称号（下から順に10の称号の人数） | 魔王に届いた | 魔王になった月 中央（最小〜最大） |" % " | ".join(GOAL_IDS.map(func(k): return "「%s」を達成・月" % Core.scenarios[k].name)))
	md.append("|---|---|---|---|---|---|---|")
	for s0 in STRATEGIES:
		if not by.has(s0.id):
			continue
		var rs: Array = by[s0.id]
		var n := rs.size()
		var cell := func(k: String) -> String:
			var at: Array = rs.filter(func(r): return r.milestones.has(k) and r.milestones[k].won).map(func(r): return float(r.milestones[k].at))
			return "%s・%s" % [pct(at.size(), n), rng(at)]
		var counts: Array = Core.ranks.map(func(_r): return 0)
		for r in rs:
			counts[clampi(int(r.final.get("rank", 0)), 0, Core.ranks.size() - 1)] += 1
		var maou: Array = rs.filter(func(r): return r.maou).map(func(r): return float(r.maou))
		md.append("| %s | %s | %s | %s | %s |" % [s0.id, " | ".join(GOAL_IDS.map(cell)), "・".join(counts.map(func(c): return str(c))), pct(maou.size(), n), rng(maou)])
	md.append("")
	md.append("- 目標は、達成した月にすぐ次へ進む。月は中央（最小〜最大）。")
	md.append("")
	# 外の土地
	md.append("## 外の土地が開いた月（称号「%s」になった月）" % Core.ranks[Core.FRONTIER_RANK].name)
	md.append("")
	md.append("| 遊び方 | 開いた | 開いた月 中央（最小〜最大） | 月の売上 6か月目 | 12か月目 | 24か月目 |")
	md.append("|---|---|---|---|---|---|")
	for s0 in STRATEGIES:
		if not by.has(s0.id):
			continue
		var rs: Array = by[s0.id]
		var opened_at: Array = rs.filter(func(r): return r.get("frontier", 0)).map(func(r): return float(r.frontier))
		var sales_at := func(k: int) -> String:
			var v: Array = []
			for r in rs:
				for mm in r.months:
					if int(mm.m) == k:
						v.append(float(mm.get("sales", 0.0)))
			return "-" if v.is_empty() else num(med(v))
		md.append("| %s | %s | %s | %s | %s | %s |" % [s0.id, pct(opened_at.size(), rs.size()), rng(opened_at), sales_at.call(6), sales_at.call(12), sales_at.call(24)])
	md.append("")
	md.append("- 月の売上：その月の店のヴィータの獲得高（ふつうの月の値段で魔貨に直したもの）の合計（中央）。外の土地が開くと、新しい街・資源・廃墟が地図に出る。")
	md.append("")
	# 届かなかった理由
	md.append("## 目標に届かなかった理由（ゲームの数、重なりあり）")
	md.append("")
	md.append("| 遊び方 | 目標 | 届かなかった | 店の数 | もうけ | 称号 | あと払い |")
	md.append("|---|---|---|---|---|---|---|")
	for s0 in STRATEGIES:
		if not by.has(s0.id):
			continue
		for k in GOAL_IDS:
			var o := {"n": 0, "stores": 0, "profit": 0, "rank": 0, "debt": 0}
			for r in by[s0.id]:
				if not r.milestones.has(k) or r.milestones[k].won:
					continue
				var mm: Dictionary = r.milestones[k]
				o.n += 1
				if mm.stores < mm.needStores:
					o.stores += 1
				if mm.profit < mm.needProfit:
					o.profit += 1
				if mm.rank < mm.needRank:
					o.rank += 1
				if mm.debt > 0:
					o.debt += 1
			if o.n:
				md.append("| %s | %s | %d | %d | %d | %d | %d |" % [s0.id, Core.scenarios[k].name, o.n, o.stores, o.profit, o.rank, o.debt])
	md.append("")
	# もうけの内訳
	md.append("## もうけの内訳（ぜんぶの月の合計、1ゲームの平均。魔貨）")
	md.append("")
	var keys: Array = []
	for r in all:
		for k in r.pl:
			if not keys.has(k) and absf(float(r.pl[k])) > 0.001:
				keys.append(k)
	var acc: Dictionary = Core.bookAccounts
	var ordered: Array = acc.keys().filter(func(k): return keys.has(k) and acc[k].pl != null)
	md.append("| 勘定 | " + " | ".join(STRATEGIES.filter(func(s0): return by.has(s0.id)).map(func(s0): return s0.id)) + " |")
	md.append("|---|" + "---|".repeat(by.size()))
	for k in ordered:
		var row: Array = []
		for s0 in STRATEGIES:
			if not by.has(s0.id):
				continue
			var sum := 0.0
			for r in by[s0.id]:
				sum += float(r.pl.get(k, 0))
			row.append(num(sum / by[s0.id].size()))
		md.append("| %s | %s |" % [acc[k].name, " | ".join(row)])
	md.append("")
	md.append("- 帳簿（決算書）の勘定ごとの24か月の合計。＋がもうけ、−が損。ヴィータの獲得高はヴィータをふつうの月の値段で数えたもの、為替差損益は売ったときの値段との差。")
	md.append("")
	# 1つの店の1か月（4か月目から）：客の上限に当たっているか、客1人がいくらになるか
	md.append("## 1つの店の1か月（4か月目から、お客が来た月の平均）")
	md.append("")
	md.append("| 遊び方 | 来たがった人 | 上限の人数 | 来た人 | 上限に当たった月 | ★ | ヴィータ | 落とし物 | 費用 | もうけ |")
	md.append("|---|---|---|---|---|---|---|---|---|---|")
	for s0 in STRATEGIES:
		var rows: Array = []
		for r in by.get(s0.id, []):
			rows.append_array(r.get("rows", []).filter(func(x): return int(x.m) >= 4))
		if rows.is_empty():
			continue
		var mean := func(k: String) -> String:
			var t := 0.0
			for x in rows:
				t += float(x[k])
			return "%.1f" % (t / rows.size())
		md.append("| %s | %s | %s | %s | %s | %s | %s | %s | %s | %s |" % [s0.id, mean.call("want"), mean.call("cap"), mean.call("vis"), pct(rows.filter(func(x): return x.vis >= x.cap * 0.97).size(), rows.size()), mean.call("rate"), mean.call("vita"), mean.call("drops"), mean.call("cost"), mean.call("profit")])
	md.append("")
	md.append("- 来たがった人：月の初めの状態で計算した、上限をかける前の人数（月ごとの運はのぞく）。上限＝魔物の定員×3（小で96人）。")
	md.append("")
	# だれも来なかった店の理由
	md.append("## だれも来なかった店の理由（店×月の数、全部の遊び方）")
	md.append("")
	var why := {}
	for r in all:
		for m in r.months:
			for reason in m.reasons:
				for part in String(reason).split(" / "):
					if not part.begins_with("ネームド") and Core.re_test("お休み|休業|公開していない|来られません|からっぽ|こわれた|けが|いない", part):
						why[part] = why.get(part, 0) + 1
	var wk: Array = why.keys()
	wk.sort_custom(func(a, b): return why[a] > why[b] if why[a] != why[b] else a < b)
	for k in wk.slice(0, 8):
		md.append("- %s：%d" % [k, why[k]])
	if wk.is_empty():
		md.append("- （なし）")
	md.append("")
	# 月ごとの平均（バランス型）
	for sid in ["バランス型"]:
		if not by.has(sid):
			continue
		var rs: Array = by[sid]
		md.append("## 「%s」の月ごとの平均" % sid)
		md.append("")
		md.append("| 月 | 魔貨 | あと払い | 純資産 | 来た人 | 倒れた人 | もうけ | 店 | 称号 |")
		md.append("|---|---|---|---|---|---|---|---|---|")
		for m in range(1, months_max + 1):
			var ms: Array = rs.map(func(r): return r.months[m - 1] if r.months.size() >= m else null).filter(func(x): return x != null)
			if ms.is_empty():
				continue
			var avg := func(k: String) -> String:
				var t := 0.0
				for x in ms:
					t += float(x[k])
				return "%.1f" % (t / ms.size())
			md.append("| %d | %s | %s | %s | %s | %s | %s | %s | %s |" % [m, avg.call("maka"), avg.call("debt"), avg.call("worth"), avg.call("visitors"), avg.call("souls"), avg.call("profit"), avg.call("stores"), avg.call("rank")])
		md.append("")
	# できごと（破産・詰みの例）
	var ex: Array = []
	for r in all:
		if r.bankrupt or r.stuck:
			ex.append("- %s 種%d：%s" % [r.strategy, r.seed, "、".join(r.events.slice(0, 3))])
	if ex.size():
		md.append("## 破産・詰みの例（最大10件）")
		md.append("")
		md.append_array(ex.slice(0, 10))
		md.append("")
	return "\n".join(md) + "\n"
