extends SceneTree
# はじめの授業「宝を奥へ」の効き目を測る（docs/contest-plan.md の、企画書に使う数）。
#   godot --headless --path godot --script res://tools/first_lesson.gd -- --from 0 --seeds 5
#   （地図づくりに時間がかかるので、--from 0・5・10・15 の4つに分けて同時に流し、■ の数を足す）
# 1. 案内どおりに2か月進め、1か月目（宝が手前）より 2か月目が上がった世界の数（奥へ動かした・動かさない）
# 2. 同じ客40人×8回で、手前と奥をくらべた平均
const Core = preload("res://scripts/core/company_core.gd")
const G = preload("res://scripts/core/game_core.gd")
const Sim = preload("res://scripts/dungeon_sim.gd")
const Story = preload("res://scripts/story/story.gd")
const DEEP_X := 12  # ここから右が、奥のボスの部屋

var fresh := {}  # いまの種の、はじめの状態（地図は1回だけ作る）
func _setup(seed_n: int) -> Dictionary:
	if fresh.get("seed") != seed_n:
		fresh = {"seed": seed_n, "state": G.initialState(seed_n)}
	G.state = fresh.state.duplicate(true)
	G.state.introSeen = true
	if not G.firstStore():
		return {}
	var d: Dictionary = G.state.dungeons[0]
	G.buyMonsters("slime:lv1", 5)
	G.deployMonsters(d, "slime:lv1", 5)
	G.coreOp("fillChest", [d.id, "coins", 3])
	return d

func _move(d: Dictionary) -> bool:
	return G.coreOp("placeRoom", [d.id, 5 + 6 * Core.GRID_W, "path"]).ok and G.coreOp("placeRoom", [d.id, 13 + 8 * Core.GRID_W, "treasure"]).ok

func _talks() -> void:
	for i in 12:
		var t = Story.settlementTalk(G.state) if G.state.settlement != null else Story.pendingTalk(G.state)
		if t == null:
			return
		Story.finishTalk(G.state, t)

func _month(d: Dictionary) -> Dictionary:
	G.advanceMonth()
	if G.pendingStoryEvent() != null:
		if not G.resolveStoryEvent(1):
			G.resolveStoryEvent(0)
		G.state.eventOpen = false
		G.advanceMonth()
	var r: Dictionary = G.state.monthReport[0]
	var w: Array = d.lastWalk if d.lastWalk is Array else []
	var deep := w.filter(func(v): return v.steps.any(func(q): return int(q[0]) % Core.GRID_W >= DEEP_X)).size()
	var out := {"n": int(r.visitors), "vita": int(r.get("vita", 0)), "deep": 100.0 * deep / maxi(1, w.size()), "profit": float(r.profit)}
	_talks()
	if int(G.state.vita) > 0 and G.marketReady():
		G.sellVita(int(G.state.vita))
	G.autoSettle()
	G.finishSettlement()
	_talks()
	return out

func _init() -> void:
	var a := OS.get_cmdline_user_args()
	var seeds := int(a[a.find("--seeds") + 1]) if a.has("--seeds") else 5
	var from := int(a[a.find("--from") + 1]) if a.has("--from") else 0
	G.saveReady = false
	create_timer(110).timeout.connect(func(): quit(1))
	var up := {true: [0, 0, 0], false: [0, 0, 0]}
	var fix := {}
	for i in range(from, from + seeds):
		var sd := 1000 + i * 77
		var line := "種%d" % sd
		for moved in [true, false]:
			var d := _setup(sd)
			if d.is_empty():
				print("  最初の洞くつの場所が見つからない"); quit(1); return
			G.openDungeon(d)
			_talks()
			var m1 := _month(d)
			if moved:
				assert(_move(d))
			var lack: int = 5 - int(G.totalGarrison(d))
			if lack > 0 and G.buyMonsters("slime:lv1", lack):
				G.deployMonsters(d, "slime:lv1", lack)
			if Core.chestGoods(d) < 3:
				G.coreOp("fillChest", [d.id, "coins", 3 - int(Core.chestGoods(d))])
			var m2 := _month(d)
			up[moved][0] += int(m2.deep > m1.deep)
			up[moved][1] += int(m2.vita > m1.vita)
			up[moved][2] += int(m2.vita >= m1.vita * 1.5)
			line += "  %s 客%d→%d 奥%d%%→%d%% ヴィータ%d→%d もうけ%d→%d" % ["奥へ" if moved else "そのまま", m1.n, m2.n, m1.deep, m2.deep, m1.vita, m2.vita, m1.profit, m2.profit]
		print(line)
		if i % 5 < 2:
			for moved in [false, true]:
				var d := _setup(sd)
				if moved:
					assert(_move(d))
				for lv in [1, 2]:
					var f: Array = fix.get([moved, lv], [0, 0.0, 0])
					for k in 8:
						var sim: Dictionary = Sim.run(G.simInput(d, 40, lv, "L%d%d" % [sd, k]))
						var v := Core.vitaFromSim(sim)
						f[0] += sim.adventurers.filter(func(p): return p.steps.any(func(q): return int(q.cell) % Core.GRID_W >= DEEP_X)).size()
						f[1] += float(v.hurt) + float(v.kill)
						f[2] += 40
					fix[[moved, lv]] = f
	for moved in up:
		print("■ %s：1か月目より 奥まで来た人がふえた %d/%d　ヴィータがふえた %d/%d　ヴィータが1.5倍以上 %d/%d" % ["宝を奥へ動かした" if moved else "動かさない", up[moved][0], seeds, up[moved][1], seeds, up[moved][2], seeds])
	for k in fix:
		print("■ 同じ客でくらべる Lv%d %s：奥まで来た %d%%　ヴィータ %.1f（40人あたり）" % [k[1], "奥" if k[0] else "手前", roundi(100.0 * fix[k][0] / fix[k][2]), fix[k][1] * 40 / fix[k][2]])
	quit()
