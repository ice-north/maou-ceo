extends SceneTree
# 宝箱くらべ：同じダンジョンで、宝箱と中の宝の数だけを変えて、宝を手に入れた人・からっぽだった人を数える
#   godot --headless --path godot --script res://tools/chest_compare.gd
const Core = preload("res://scripts/core/company_core.gd")
const Sim = preload("res://scripts/dungeon_sim.gd")
const Layout = preload("res://tools/layout_compare.gd")
const VISITORS := 60
const SEEDS := 8

func _init() -> void:
	print("| 宝箱の数 | 中の宝 | 宝箱まで来た人 | 宝を手に入れた | からっぽだった | 宝の費用 | ヴィータ | 死亡率 | 満足して帰った |")
	print("|---|---|---|---|---|---|---|---|---|")
	for boxes in [1, 2]:
		for stock in [10, 30, 100]:
			var n := {"seen": 0, "got": 0, "empty": 0, "cost": 0.0, "vita": 0.0, "dead": 0, "happy": 0}
			for k in SEEDS:
				var g: Array = Layout.layouts(1000)["奥引き込み"].duplicate()
				if boxes == 1:
					g[12 * Core.GRID_W + 13] = "path"
				var ch := {"coins": stock / 2, "potion": stock - stock / 2}  # 中の宝は人数分の数（ゲームでは1個で10人分）
				var sim: Dictionary = Sim.run({"rooms": g, "cols": 20, "rows": 20, "comfort": Core.roomComfort({"kind": "cave", "size": 3, "rooms": g, "entranceWide": false}), "visitors": VISITORS, "level": 4,
					"monsterPower": 30.0, "monsterCount": 24, "bossPower": 5.0, "chest": ch, "items": Core.chestItemsFor(ch), "forge": {}, "seed": "chest%d" % k, "dark": false, "mix": null})
				for a in sim.adventurers:
					var ev: Array = a.steps.map(func(st): return st.event)
					var got: bool = ev.has("loot")
					n.got += 1 if got else 0
					n.empty += 1 if ev.has("empty") and not got else 0
					n.seen += 1 if got or ev.has("empty") else 0
					n.dead += 1 if a.outcome == "defeated" else 0
					n.happy += 1 if a.outcome == "satisfied" else 0
				n.cost += Core.chestCost(sim.taken)
				var vm := Core.vitaFromSim(sim)
				n.vita += float(vm.hurt) + float(vm.kill)
			var m := float(SEEDS)
			print("| %d | %d | %.1f | %.1f | %.1f | %.0f | %.0f | %.0f%% | %.1f |" % [boxes, stock, n.seen / m, n.got / m, n.empty / m, n.cost / m, n.vita / m, 100.0 * n.dead / m / VISITORS, n.happy / m])
	quit()
