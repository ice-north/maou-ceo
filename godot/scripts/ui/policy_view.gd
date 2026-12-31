extends "res://scripts/ui/dialog_view.gd"
# 来年の方針：決算発表会のあと、3つから1つえらぶ（あとからでも、3か月まで）。決めるのは Core.setPolicy
const Rating = preload("res://scripts/core/company_rating.gd")
const Story = preload("res://scripts/story/story.gd")

func _init() -> void:
	rect = Rect2(60, 140, 1160, 420)  # 中身の大きさに合わせる

func before_build() -> void:
	title = "今年の方針を決める"

func build(box: VBoxContainer) -> void:
	text(box, "ミルカ：" + UI.esc(Story.plain(str(Story.yearLine("policyAsk", int(G.state.books.reports[-1].year) - 1 if G.state.books.reports.size() else 0).text))).replace("\n", ""), 17)
	if not Core.policyOpen(G.state):
		return
	var last: Dictionary = G.state.books.reports[-1]
	var rated = Rating.rate(last)
	var before := {"profit": "前の年は %s" % rated.axes[0].text, "cash": "前の年は %s" % rated.axes[2].text, "grow": "前の年は %s魔貨" % G.bookNumber(last.pl.sales)}
	var line := hbox(box, 16)
	for id in Rating.POLICY_IDS:
		var p: Dictionary = Rating.POLICIES[id]
		var c := card(line, 350)
		heading(c, p.name, 24)
		small(c, p.lead, 16)
		small(c, "目標", 14, UI.GOLD)
		text(c, "[b]%s[/b]" % (p.goal % Rating.policyGoal(id, last)), 17, 318)
		small(c, before[id], 14, UI.MUTED)
		small(c, "届けば、格付けの点 +%d" % Rating.BONUS, 15, UI.GOOD)
		btn(c, "「%s」にする" % p.name, _pick.bind(id), 318, 46, 17)  # 同じ重さの3つなので、金にしない
	hint(box, "選べるのは、年の初めの3か月だけ。進みぐあいは、「目標」で見られる。")

func _pick(id: String) -> void:
	var r := Core.setPolicy(G.state, id)
	act(r)
	if r.ok:
		close()
