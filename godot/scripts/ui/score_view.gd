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
		titles.append("２つのダンジョンのオーナー")
	titles.push_front("称号「%s」" % Core.ranks[s.lord.rank].name)
	var advice := "次は魔物と宝をそろえ、街から道が つながる場所で 営業しよう。" if not st.visitors else "ヴィータを売って、月末の支払いを 先に確かめよう。" if s.debt else "強い宝を置く前に、冒険者の 予想Lvと守りを 比べてみよう。" if st.injuries > 2 else "１つめのダンジョンが安定したら、工場で素材を増やして２つめのダンジョンへ！" if operated < 2 else "宝や魔物の消費を見て、使う量を少しずつ 調整しよう。" if s.cumulativeProfit <= 0 else "次は違う立地や宝で、新しい経営に 挑戦してみよう。"
	return {"score": g.score, "rank": g.rank, "toS": g.toS, "titles": titles, "advice": advice, "breakdown": breakdown}

# 採点の項目（gradeBreakdown の label）→ アイコン
const SCORE_ICONS := {"もうけ": "ui_profit", "ダンジョンの数": "ui_open_shops", "称号": "ui_title", "冒険者の帰し方": "score_balance", "ボスの安全": "score_boss_safe"}

func _init() -> void:
	sheet = true
	title_icon = UI.ICON_COMMANDS.score

func command() -> String:
	return "score"

func before_build() -> void:
	title = "成績表"

# 左＝ランク、右＝点のわけと、つぎのヒント
func build_sheet(area: Control) -> bool:
	var s: Dictionary = G.state
	var g := campaign_grade()
	var hero := UI.panel(area, Rect2(0, 0, LIST_W, SHEET_H), UI.box(Color("#241a35"), UI.DIM_LINE, 1, 8))
	UI.label(hero, "あなたの魔王成績", Vector2(18, 14), 17, UI.MUTED)
	if UI.icon(UI.ICON_GRADES.get(str(g.rank), "")) != null:  # ランクのメダル（ユーザーの絵）
		UI.icon_rect(hero, UI.ICON_GRADES[str(g.rank)], 150, Vector2(85, 44))
	UI.label(hero, str(g.rank), Vector2(18, 200), 60, UI.GOLD, LIST_W - 36).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	UI.label(hero, "%s / 100点" % Core.js_str(g.score), Vector2(18, 282), 22, UI.TEXT, LIST_W - 36).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	UI.label(hero, "最高ランクです！" if g.rank == "S" else str(g.toS), Vector2(18, 318), 15, UI.MUTED, LIST_W - 36).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	UI.label(hero, "・".join(g.titles), Vector2(18, 352), 16, UI.TEXT, LIST_W - 36)
	var p := right_panel(area)
	var v := stack(p, Rect2(18, 14, RIGHT_W - 36, 380), 8)
	if str(s.outcome) != "" and Core.truthy(s.outcome):
		text(v, UI.esc(s.outcome), 17, RIGHT_W - 36)
	for r in g.breakdown:
		var line := hbox(v, 10)
		UI.icon_rect(line, SCORE_ICONS.get(r.label, ""), 30)
		small(line, r.label, 17, UI.GOLD).custom_minimum_size.x = 130
		bar(line, float(r.points), float(r.max), 120)
		small(line, "%s / %s点" % [Core.js_str(r.points), Core.js_str(r.max)], 17).custom_minimum_size.x = 100
		text(line, UI.esc(r.detail), 15, RIGHT_W - 36 - 440)
	text(v, "来た冒険者 [b]%s人[/b]　もうけ [b]%s[/b]　ボスのけが [b]%s回[/b]" % [Core.js_str(s.stats.visitors), Core.js_str(s.cumulativeProfit), Core.js_str(s.stats.injuries)], 16, RIGHT_W - 36)
	text(v, "[color=#f3dca0]これからのヒント[/color]　" + g.advice, 16, RIGHT_W - 36)
	if Core.nextScenario(s) != "":
		UI.primary(btn(footer(p), "今の会社を続ける" if Core.nextScenario(s) == "endless" else "今の会社で次の目標へ", func(): act(G.coreOp("continueScenario", [])), 280, 50, 18))
	return true
