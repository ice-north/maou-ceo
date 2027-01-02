extends SceneTree
# 最初の30分の道具：はじめて遊ぶ人が案内どおりに進めたとき、何か月目に・どの会話が・何ページ出て、
# 冒険者に何が起きるかを数える（ゲームの数字は変えない）。10秒ほど。
#   godot --headless --path . --script res://tools/first30.gd -- --seeds 8 --months 9
# 読む時間のめやす：1分に400字（小中学生が声に出さずに読む速さのめやす。人で測った数ではない）＋1ページ0.7秒。
const Core = preload("res://scripts/core/company_core.gd")
const G = preload("res://scripts/core/game_core.gd")
const Story = preload("res://scripts/story/story.gd")
const Patrol = preload("res://scripts/patrol_core.gd")
const CPM := 400.0

var log_on := true
var a_shallow := false  # --shallow：宝を手前のままにする（くらべる用）
var total := {"pages": 0, "chars": 0}

func read(id: String, title: String, lines: Array) -> void:
	var chars := 0
	for l in lines:
		chars += Story.plain(String(l.text)).replace("\n", "").length()
	total.pages += lines.size()
	total.chars += chars
	if log_on:
		print("    会話 %-14s %2dページ %4d字 %3d秒  %s" % [id, lines.size(), chars, secs(lines.size(), chars), title])

func secs(pages: int, chars: int) -> int:
	return roundi(chars / CPM * 60 + pages * 0.7)

func talks(unarmed := true) -> void:
	for i in 12:
		var t = Story.settlementTalk(G.state) if G.state.settlement != null else (Story.pendingTalk(G.state) if unarmed else Story.armedTalk(G.state))
		if t == null:
			return
		read(t.id, "【全画面】" if t.scene else "", Story.talkLines(t, G.state))
		Story.finishTalk(G.state, t)

# 右のおく（ボスの部屋）まで来た人の割合
func deep_rate(d: Dictionary) -> int:
	var w: Array = d.lastWalk if d.lastWalk is Array else []
	var n := 0
	for v in w:
		if v.steps.any(func(q): return int(q[0]) % Core.GRID_W >= 12):
			n += 1
	return roundi(100.0 * n / maxi(1, w.size()))

func plan_secs(d: Dictionary, rep: Dictionary, walk) -> Dictionary:
	return Patrol.plan(G.patrolInput(d, rep, walk))

func play(seed: int, months: int) -> void:
	G.state = G.initialState(seed)
	total = {"pages": 0, "chars": 0}
	if log_on:
		print("■ 種%d\n  はじまり" % seed)
	read("legend", "【語り】", Story.storyLines("legend"))
	read("prologue", "【全画面】", Story.storyLines("prologue"))
	for id in ["tryStart", "tryFail", "tryWin", "tryCard"]:
		read(id, "【ためしのほら穴】", Story.storyLines(id))
	G.state.introSeen = true
	var t0 := Time.get_ticks_msec()
	if not G.firstStore():
		print("  ！最初の洞くつの場所が見つからない")
		return
	var d: Dictionary = G.state.dungeons[0]
	var near = G.cityAccess(d.x, d.y)
	print("  最初の洞くつ：街から%d（%s） 魔貨%d 素材%d 場所探し%dms" % [near.d, G.siteGrade(near.d), G.state.maka, G.state.material, Time.get_ticks_msec() - t0])
	talks()
	G.buyMonsters("slime:lv1", 5)
	G.deployMonsters(d, "slime:lv1", 5)
	G.coreOp("fillChest", [d.id, "coins", 3])
	talks()
	print("  公開：%s　ここまで %dページ %d字" % [G.openDungeon(d), total.pages, total.chars])
	talks()
	for m in range(1, months + 1):
		var before := total.duplicate()
		G.advanceMonth()
		if G.state.get("eventOpen") or G.pendingStoryEvent() != null:
			print("    できごと（2択）：%s" % G.pendingStoryEvent().get("title", ""))
			if not G.resolveStoryEvent(1):
				G.resolveStoryEvent(0)
			G.state.eventOpen = false
			G.advanceMonth()
		if G.state.settlement == null:
			print("  進められない"); return
		var r: Dictionary = G.state.monthReport[0]
		print("  %dか月目：来た%d 倒れた%d ヴィータ%d もうけ%d 魔貨%d ★%.1f 宝%s 奥%d%% 巡回%d秒 | %s" % [m, r.visitors, r.get("souls", 0), r.get("vita", 0), r.profit, G.state.maka, d.rating, str(r.get("treasureTaken", 0)), deep_rate(d), plan_secs(d, r, d.lastWalk).duration, String(r.get("reason", "")).left(110)])
		talks()
		if int(G.state.vita) > 0 and G.marketReady():
			G.sellVita(int(G.state.vita))
		G.finishSettlement()
		if G.state.settlement != null:
			G.autoSettle()
		if G.state.settlement != null:
			G.finishSettlement()
		talks()
		# 案内どおりの手入れ：新しいパーツが開いたら置き直し、魔物と宝を足す
		if m == 1 and not a_shallow:
			print("      宝を奥へ動かす：%s" % G.coreOp("placeRoom", [d.id, 5 + 6 * Core.GRID_W, "path"]).message)
			print("      　　　　　　　　%s" % G.coreOp("placeRoom", [d.id, 13 + 8 * Core.GRID_W, "treasure"]).message)
		if d.integrity < 50:
			G.repairDungeon(d)
		var need: int = 5 - int(G.totalGarrison(d))
		if need > 0 and G.buyMonsters("slime:lv1", need):
			G.deployMonsters(d, "slime:lv1", need)
		if Core.chestGoods(d) < 3:
			G.coreOp("fillChest", [d.id, "coins", 3 - int(Core.chestGoods(d))])
		talks()
		print("      この月の会話 %dページ %d字（%d秒）" % [total.pages - before.pages, total.chars - before.chars, secs(total.pages - before.pages, total.chars - before.chars)])
	print("  合計 %dページ %d字 %.1f分" % [total.pages, total.chars, secs(total.pages, total.chars) / 60.0])

func _init() -> void:
	var a := OS.get_cmdline_user_args()
	var seeds := int(a[a.find("--seeds") + 1]) if a.has("--seeds") else 1
	var months := int(a[a.find("--months") + 1]) if a.has("--months") else 9
	G.saveReady = false
	a_shallow = a.has("--shallow")
	create_timer(100).timeout.connect(func(): quit(1))
	for s in seeds:
		log_on = s == 0
		play(1000 + s * 77, months)
	quit()
