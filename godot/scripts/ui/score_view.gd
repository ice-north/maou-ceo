extends "res://scripts/ui/dialog_view.gd"
# 成績表（experience.js の campaignGrade・gradeHTML の書き写し）。チャレンジが終わると、下のコマンドに「成績表」が出る。

static func campaign_grade() -> Dictionary:
	var s: Dictionary = G.state
	var st: Dictionary = s.stats
	var operated: int = s.dungeons.filter(func(d): return d.operatingMonths > 0 and d.integrity > 0).size()
	var breakdown: Array = Core.gradeBreakdown(s)
	var g: Dictionary = Core.gradeRank(breakdown)
	var titles: Array = []
	if s.cumulativeProfit > 0:
		titles.append("もうけ上手")
	if s.dungeons.any(func(d): return d.rating >= 4):
		titles.append("人気ダンジョンの魔王")
	if not st.injuries and st.visitors:
		titles.append("ボスを大切にした魔王")
	if s.talksSeen.has("rivalAppear") and s.lord.rank > Core.rival(s).rank:
		titles.append("ゾルガに勝った魔王")
	if st.loot >= 20:
		titles.append("お宝たっぷりの魔王")
	if operated >= 2:
		titles.append("２店舗のオーナー")
	titles.push_front("称号「%s」" % Core.ranks[s.lord.rank].name)
	var advice := "次は魔物と宝をそろえ、街から道がつながる場所で営業しよう。" if not st.visitors else "ヴィータを売って、月末の支払いを先に確かめよう。" if s.debt else "強い宝を置く前に、冒険者の予想Lvと守りを比べてみよう。" if st.injuries > 2 else "１店舗目が安定したら、工場で素材を増やして２店舗目へ！" if operated < 2 else "宝や魔物の消費を見て、使う量を少しずつ調整しよう。" if s.cumulativeProfit <= 0 else "次は違う立地や宝で、新しい経営に挑戦してみよう。"
	return {"score": g.score, "rank": g.rank, "toS": g.toS, "titles": titles, "advice": advice, "breakdown": breakdown}

# 採点の項目（gradeBreakdown の label）→ アイコン
const SCORE_ICONS := {"もうけ": "ui_profit", "営業した店舗": "ui_open_shops", "称号": "ui_title", "客の帰し方": "score_balance", "ボスの安全": "score_boss_safe"}

func before_build() -> void:
	title = "今回の成績表"

func build(box: VBoxContainer) -> void:
	var s: Dictionary = G.state
	var g := campaign_grade()
	var hero := hbox(box, 24)
	var c := card(hero, 300)
	small(c, "あなたの魔王成績", 15, UI.MUTED)
	var grade_row := hbox(c, 12)
	if UI.icon(UI.ICON_GRADES.get(str(g.rank), "")) != null:  # ランクのメダル（ユーザーの絵）
		UI.icon_rect(grade_row, UI.ICON_GRADES[str(g.rank)], 88)
	small(grade_row, str(g.rank), 64, UI.GOLD)
	small(c, "%s / 100点" % Core.js_str(g.score), 20)
	var side := vbox(hero, 760, 8)
	text(side, UI.esc(s.outcome), 17, 760)
	text(side, "最高ランクです！" if g.rank == "S" else UI.esc(g.toS), 15, 760)
	text(side, "称号・ごほうび：" + "・".join(g.titles), 15, 760)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 12)
	box.add_child(grid)
	for r in g.breakdown:
		var k := card(grid, 545)
		var kh := hbox(k, 8)
		UI.icon_rect(kh, SCORE_ICONS.get(r.label, ""), 26)
		small(kh, "%s %s/%s点" % [r.label, Core.js_str(r.points), Core.js_str(r.max)], 16, UI.GOLD)
		text(k, UI.esc(r.detail), 14, 515)
	text(box, "来た冒険者 [b]%s人[/b]　合計のもうけ [b]%s[/b]　ボスのけが [b]%s回[/b]" % [Core.js_str(s.stats.visitors), Core.js_str(s.cumulativeProfit), Core.js_str(s.stats.injuries)], 16)
	heading(box, "次のチャレンジへ")
	text(box, g.advice)
	if str(s.outcome).contains("目標達成") and s.scenarioId != "master":
		UI.primary(btn(box, "今の会社で発展チャレンジへ", func(): act(G.coreOp("continueScenario", [])), 0, 46))
