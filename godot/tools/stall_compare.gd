extends SceneTree
# 売店くらべ：同じダンジョン（配置くらべの「奥引き込み」に、道のとちゅうのワナ2つを足した形）で、売店の場所・回復薬のねだん・店番だけを変えて、
#   売れた数・売店のもうけ・ヴィータ・口コミ・月収をくらべる。種で決まるので、何度回しても同じ結果。
#   godot --headless --path godot --script res://tools/stall_compare.gd -- --out ../tools/stall-compare.md
const Core = preload("res://scripts/core/company_core.gd")
const Sim = preload("res://scripts/dungeon_sim.gd")
const Layout = preload("res://tools/layout_compare.gd")
const SEEDS := 8
const VISITORS := 90
const SPOTS := {"なし": [], "入口のそば": [[5, 8]], "ワナのあと（下の道）": [[8, 13]], "ワナのあと（上の道）": [[10, 5]], "巣のそば": [[13, 9]]}
const CLERKS := {"ふつうの店番": [18, 1.0], "かわいくて すばやい店番": [28, 1.35], "ぶあいそうな店番": [14, 0.8]}

func run_all(spot: String, price: String, clerk: Array, extra := []) -> Dictionary:
	var g: Array = Layout.layouts(1000)["奥引き込み"].duplicate()
	for e in [[6, 5, "trap"], [6, 13, "trap"], [7, 13, "trap"]] + extra + SPOTS[spot].map(func(p): return [p[0], p[1], "stall"]):
		g[e[1] * 50 + e[0]] = e[2]
	var d := {"kind": "cave", "size": 3, "rooms": g, "entranceWide": false, "stallPrice": price}
	var chest := {"coins": 8, "potion": 4, "sword": 3}
	var s := {"sold": 0.0, "stall": 0.0, "vita": 0.0, "star": 0.0, "nrev": 0.0, "dead": 0.0, "total": 0.0, "refused": 0.0, "soldOut": 0.0, "scared": 0.0}
	for k in SEEDS:
		var sim := Sim.run({"rooms": g, "cols": 20, "rows": 20, "comfort": Core.roomComfort(d), "visitors": VISITORS, "level": 4, "monsterPower": 30.0, "monsterCount": 24, "bossPower": 5.0,
			"chest": chest, "items": Core.chestItemsFor(chest), "forge": {}, "seed": "stall|%d" % k, "dark": false, "mix": null, "stall": {"price": Core.STALL_PRICES[price].price, "stock": clerk[0], "skill": clerk[1]}})
		var vm := Core.vitaFromSim(sim)
		var m := Core.stallMonth({"pharmacies": []}, d, sim)
		var vita := float(vm.hurt) + float(vm.kill)
		s.vita += vita
		s.stall += m.sales - m.cost
		for f in ["sold", "refused", "soldOut", "scared"]:
			s[f] += sim.stall[f]
		s.dead += float(sim.counts.defeated) / VISITORS
		s.total += vita * Core.VITA.base + m.sales - m.cost + Core.escapeDrops(sim.counts, 4, int(sim.calm)) - Core.chestCost(sim.taken)
		for v in Core.monthReviews(sim.counts, int(sim.treasureTaken), 0.0, "s", k, int(sim.earlyFled) + int(sim.sour), int(sim.carry.seen) + int(sim.stall.gouged), int(sim.photos) + int(sim.stall.kind) * Core.STALL_TALK):
			s.star += float(v)
			s.nrev += 1
	for k in s:
		if k not in ["star", "nrev"]:
			s[k] /= SEEDS
	s.star /= s.nrev
	return s

func line(n: String, s: Dictionary) -> String:
	return "| %s | %.1f | %.1f | %.1f | %.1f | %.1f | %d | %d%% | %.2f | %d |" % [n, s.sold, s.refused, s.soldOut, s.scared, s.stall, int(round(s.vita)), int(round(s.dead * 100)), s.star, int(round(s.total * s.star / 3.0))]

func _init() -> void:
	var out_path := "user://stall-compare.md"
	var args := OS.get_cmdline_user_args()
	if args.size() > 1 and args[0] == "--out":
		out_path = args[1]
	var md := PackedStringArray(["# 売店くらべ（同じダンジョンで、売店の場所・ねだん・店番だけを変える）", "",
		"`godot/tools/stall_compare.gd` で作った報告。冒険者Lv4 を%d人ずつ %d回歩かせた平均（1回＝1か月ぶん）。月収は、ヴィータ＋売店のもうけ＋落とし物−持ち出された宝に、評判（★÷3）をかけたもの。店番の給料は入れていない。" % [VISITORS, SEEDS], ""])
	var head := "| %s | 売れた | 高くてやめた | 売り切れ | こわくて買えない | 売店のもうけ | ヴィータ | 死亡率 | ★ | 月収 |"
	var bar := "|---|---|---|---|---|---|---|---|---|---|"
	var n0: Array = CLERKS["ふつうの店番"]
	md.append_array(["## 場所とねだん（ふつうの店番）", "", head % "場所・ねだん", bar, line("売店なし", run_all("なし", "normal", n0))])
	for spot in SPOTS.keys().slice(1):
		for price in Core.STALL_PRICES:
			md.append(line("%s・%s" % [spot, Core.STALL_PRICES[price].name], run_all(spot, price, n0)))
	md.append_array(["", "## 店番（ワナのあと）", "", head % "店番・ねだん", bar])
	for c in CLERKS:
		for price in Core.STALL_PRICES:
			md.append(line("%s・%s" % [c, Core.STALL_PRICES[price].name], run_all("ワナのあと（下の道）", price, CLERKS[c])))
	md.append_array(["", "## ただの回復の泉が近くにあると（ワナのあと）", "", head % "ねだん", bar])
	for price in Core.STALL_PRICES:
		md.append(line(Core.STALL_PRICES[price].name, run_all("ワナのあと（下の道）", price, n0, [[7, 5, "spring"], [10, 14, "spring"]])))
	var f := FileAccess.open(out_path, FileAccess.WRITE)
	f.store_string("\n".join(md) + "\n")
	print("\n".join(md))
	quit()
