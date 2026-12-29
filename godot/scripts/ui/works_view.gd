extends "res://scripts/ui/dialog_view.gd"
# 進行中の仕事（工事・研究・人の3つの列）。できあがった月は、上にお祝いを出し、その場で次をえらべる。
# 決まりは company_works.gd、動かすのは G.startWork・G.cancelWork
signal go(where: String)

const LANE_ICONS := {"build": "research_build", "study": "research_kinds", "people": "btn_employees"}
const COL_W := 348.0

func before_build() -> void:
	title = "できあがり！ 次は何をする？" if G.state.works.news.size() else "進行中の仕事"

func build(box: VBoxContainer) -> void:
	var s: Dictionary = G.state
	for n in s.works.news:
		var c := card(box)
		var line := hbox(c, 14)
		UI.icon_rect(line, LANE_ICONS[n.lane], 44)
		var v := vbox(line, 960, 2)
		text(v, "[color=%s][b]%s[/b][/color]" % ["#ffe08a" if n.ok else "#ff9a8a", UI.esc(n.title) + ("" if n.ok or n.title == "探索から帰ってきた" else "　中止")], 20, 960)
		text(v, UI.esc(n.text), 15, 960)
	var cols := hbox(box, 14)
	for lane in Core.WORK_LANES:
		_lane(vbox(cols, COL_W, 8), lane)
	hint(box, "1つの列で 進められるのは、1つだけ。次の1つを 予約しておくと、終わった月に そのまま始まります。")

func _lane(col: VBoxContainer, lane: String) -> void:
	var s: Dictionary = G.state
	var now = Core.workNow(s, lane)
	var next = s.works[lane].next
	var head := hbox(col, 8)
	UI.icon_rect(head, LANE_ICONS[lane], 30)
	heading(head, Core.WORK_LANES[lane].name, 20)
	var c := card(col, COL_W, now == null)
	if now == null:
		text(c, "[color=#b9aacd]%s[/color]" % Core.WORK_LANES[lane].idle, 16, COL_W - 30)
	else:
		text(c, "[b]%s[/b]" % UI.esc(now.title), 16, COL_W - 30)
		var l := hbox(c, 8)
		l.add_child(pips(now, 130))
		small(l, "あと%dか月" % now.left, 17, UI.GOLD)
		if now.op != "startTrip":
			btn(l, "やめる", func(): ask("「%s」をやめますか？ はらった分は もどってきますが、進んだ月はなくなります。" % now.title, func(): G.cancelWork(lane, false); act({"ok": true, "message": G.state.log[0]})), 76, 28, 13).disabled = locked()
	if next != null:
		var n := card(col, COL_W, true)
		text(n, "[color=#f3dca0]次の予約[/color]　%s（%dか月）" % [UI.esc(next.title), next.months], 15, COL_W - 30)
		btn(n, "予約をやめる", func(): G.cancelWork(lane, true); act({"ok": true, "message": "予約をやめました。"}), 130, 30, 13).disabled = locked()
		return
	small(col, "次の候補" if now != null else "始められること", 15, UI.GOLD)
	var ideas := G.workIdeas(lane)
	if ideas.is_empty():
		hint(col, "今始められることは、ありません。", COL_W)
	for i in ideas:
		var k := hbox(card(col, COL_W), 8)
		var v := vbox(k, COL_W - 134, 2)
		_cut(v, i.title, 15, UI.TEXT)
		var why := small(v, i.why, 14, UI.MUTED)  # 2行まで
		why.custom_minimum_size = Vector2(COL_W - 134, 42)
		why.add_theme_constant_override("line_spacing", -2)
		why.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY
		why.max_lines_visible = 2
		why.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		_cut(v, "%s　%s" % ["1〜2か月" if i.go == "trip" else "%dか月" % i.months, i.cost], 14, UI.GOLD if i.ready else UI.BAD)
		var label: String = "選ぶ" if i.go != "" else "予約する" if now != null else "始める" if i.ready else "たまったら\n始める"
		var b := btn(k, label, _pick.bind(i), 96, 48, 14)
		b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		b.disabled = locked()
		if i.ready and now == null:
			UI.primary(b)

# 1行だけの字（長いときは切る。全部は説明に出す）
func _cut(v: VBoxContainer, t: String, fs: int, color: Color) -> Label:
	var l := small(v, t, fs, color)
	l.custom_minimum_size.x = COL_W - 134
	l.clip_text = true
	l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	l.mouse_filter = Control.MOUSE_FILTER_STOP
	return l

func _pick(i: Dictionary) -> void:
	if i.go != "":
		go.emit(i.go)
		return
	act(G.startWork(i.op, i.args))

# 月の目盛り：進んだ月は金、のこりは暗い
static func pips(job: Dictionary, w: float, h := 12.0) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(w, h + 8)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.draw.connect(func():
		var n := int(job.months)
		var one := (w - 4.0 * (n - 1)) / n
		for i in n:
			var r := Rect2(i * (one + 4), 4, one, h)
			c.draw_rect(r, Color(0, 0, 0, 0.45))
			var k := clampf(job.get("fill", n - int(job.left)) - i, 0, 1)  # fill＝帯の動きで、のびている途中（works_panel.gd）
			if k > 0:
				var lit: float = job.get("flash", 0.0) if i >= int(job.get("from", 0)) else 0.0
				c.draw_rect(Rect2(r.position, Vector2(one * k, h)), UI.GOLD.lerp(Color.WHITE, lit * 0.8))
			c.draw_rect(r, UI.LINE, false, 1.0))
	return c
