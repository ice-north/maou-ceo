extends Control
# 決算発表会：魔界銀行のリブラが、3つの点を1つずつ発表し、最後に格付けを出す。
# 格付けは CompanyRating が決算書から決める（ここは見せるだけ）。せりふは台本の rating〜。
# 画面をクリックすると、のびている途中のゲージをとばせる。

signal changed
signal closed
signal open_books(index: int)
signal open_policy

const UI = preload("res://scripts/ui/ui.gd")
const Ledger = preload("res://scripts/ui/ledger.gd")  # 月末の報告と同じ、紙の帳簿の見た目
const G = preload("res://scripts/core/game_core.gd")
const Core = preload("res://scripts/core/company_core.gd")
const Rating = preload("res://scripts/core/company_rating.gd")
const Story = preload("res://scripts/story/story.gd")
const FILL_TIME := 1.1       # ゲージがのびる秒
const REST_TIME := 0.5       # つぎの点までの間
const STAMP_TIME := 0.7      # 格付けがうかび上がる秒
const BAR_W := 330.0
const COLORS := {"S": Color("#9a6500"), "A": Color("#2c6433"), "B": Color("#24507f"), "C": Color("#6b5440")}  # はんこの色

var index := 0               # 何番目の決算書か
var report: Dictionary
var rating: Dictionary
var step := 0                # いま発表している点（0〜2）。3＝格付け
var clock := 0.0
var busy := true
var cells: Array = []
var panel: Panel
var result_box: Control
var stamp: Control
var speech: RichTextLabel
var done_btn: Button
var books_btn: Button

func setup(i: int) -> void:
	index = i
	report = G.state.books.reports[i]
	rating = Rating.rate(report)

func rebuild() -> void:
	pass  # 決算書は変わらないので、作り直す物はない

func close() -> void:
	closed.emit()

func _ready() -> void:
	size = Vector2(1280, 720)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.78)
	dim.size = size
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dim)
	panel = UI.panel(self, Rect2(60, 26, 1160, 668), Ledger.new())
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UI.label(panel, "第%s期　決算発表会" % Core.js_str(report.year), Vector2(28, 16), 28, UI.GOLD)
	UI.label(panel, "%s〜%sか月目　売上 %s魔貨・残ったもうけ %s魔貨" % [Core.js_str(report.from), Core.js_str(report.to), G.bookNumber(report.pl.sales), G.bookNumber(report.pl.operating)], Vector2(360, 26), 17, UI.MUTED)
	var frame := Control.new()  # リブラの絵（枠の中だけ）
	frame.position = Vector2(20, 66)
	frame.size = Vector2(290, 440)
	frame.clip_contents = true
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(frame)
	var libra := TextureRect.new()
	libra.texture = UI.tex("bank_officer_normal")
	libra.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	libra.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	libra.size = Vector2(290, 440)
	libra.texture_filter = UI.SMOOTH
	libra.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.add_child(libra)
	for i in 3:
		_card(i)
	var say := UI.panel(panel, Rect2(20, 514, 660, 130), UI.box(Color("#241a34"), UI.LINE, 1, 6))
	say.mouse_filter = Control.MOUSE_FILTER_IGNORE
	speech = UI.rich(say, Rect2(18, 10, 626, 114), 16)
	speech.scroll_active = false
	speech.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_say("リブラ", "ratingOpen", int(report.year) - 1)
	result_box = Control.new()
	result_box.position = Vector2(700, 388)
	result_box.size = Vector2(440, 256)
	result_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	result_box.modulate.a = 0.0
	panel.add_child(result_box)
	_result()
	Ledger.on_paper(panel)

# 前にも同じ結果があれば、年ごとにちがう行（1〜）。はじめてなら 0（決算書は4年ぶんしか のこらないので、回数ではなく年でえらぶ）
func _again(past: Array, key: String) -> int:
	return maxi(1, int(report.year) - 1) if past.any(func(x): return x[key] == rating[key]) else 0

func _say(who: String, id: String, n: int) -> void:
	speech.text = Ledger.ink(_line(who, id, n))

# 同じことが n 回目（0＝はじめて）なら、その回のせりふ（毎年ちがうことを言う。台本の1行が1年ぶん）
func _line(who: String, id: String, n: int) -> String:
	return "[color=#f3dca0][b]%s[/b][/color]　%s" % [who, UI.esc(Story.plain(str(Story.yearLine(id, n).text))).replace("\n", "\n　　　　")]

func _card(i: int) -> void:
	var a: Dictionary = Rating.AXES[i]
	var card := UI.panel(panel, Rect2(326, 66 + i * 106, 814, 98), UI.box(Color("#241a34"), UI.LINE, 1, 6))
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UI.label(card, a.name, Vector2(18, 10), 21, UI.GOLD)
	UI.label(card, "（%s）" % a.term, Vector2(18, 40), 13, UI.MUTED)
	UI.label(card, a.ask, Vector2(250, 12), 16)
	var back := ColorRect.new()
	back.color = Color("#d8c79d")
	back.position = Vector2(250, 54)
	back.size = Vector2(BAR_W, 22)
	back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(back)
	var bar := ColorRect.new()
	bar.color = Color("#b98a2e")
	bar.position = back.position
	bar.size = Vector2(0, 22)
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(bar)
	var value := UI.label(card, "", Vector2(598, 44), 26, UI.TEXT)
	var mark := UI.label(card, "", Vector2(752, 28), 34, UI.GOLD)
	cells.append({"card": card, "bar": bar, "value": value, "mark": mark})

func _result() -> void:
	var col: Color = COLORS[rating.grade]
	stamp = Ledger.Stamp.new()
	stamp.text = rating.grade
	stamp.color = col
	stamp.r = 60.0
	stamp.fs = 70
	stamp.size = Vector2(130, 130)
	stamp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stamp.position = result_box.position
	stamp.visible = false
	panel.add_child(stamp)  # まわりの字がうかぶ前に、先にポンと押す
	var gain := UI.rich(result_box, Rect2(146, 0, 294, 130), 16)
	gain.scroll_active = false
	gain.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var fee: float = Rating.FEE.get(rating.grade, Core.FX.fee)
	var rows := ["[color=#b9aacd]ごほうび[/color]"]
	if Core.truthy(G.state.outcome) and index == G.state.books.reports.size() - 1:
		rows = ["[color=#b9aacd]これが、最後の決算です[/color]"]
	else:
		rows.append("祝い金 [b][color=#f3dca0]+%d魔貨[/color][/b]" % rating.prize if rating.prize else "祝い金は ありません")
		rows.append("来年の両替の手数料 [b]%d%%[/b]%s" % [int(round(fee * 100)), "" if fee == Core.FX.fee else "（ふだん%d%%）" % int(round(Core.FX.fee * 100))])
	if rating.debt:
		rows.append("[color=#ef7a6a]あと払いが残り、1つ下がった[/color]")
	gain.text = "\n".join(rows)
	var past: Array = []
	for i in index + 1:
		var r = Rating.rate(G.state.books.reports[i])
		if r != null:
			past.append("第%s期 %s" % [Core.js_str(G.state.books.reports[i].year), r.grade])
	UI.label(result_box, "　→　".join(past), Vector2(0, 140), 16, UI.MUTED)
	var extra: Array = []
	if rating.policy != null:
		extra.append("方針「%s」%s" % [rating.policy.name, "達成 +%d点" % rating.bonus if rating.policy.ok else "届かず"])
	if rating.checks:
		extra.append("練習の赤丸 +%d点" % rating.checks)
	UI.label(result_box, "　".join(extra), Vector2(0, 168), 16, UI.GOOD if rating.bonus + rating.checks else UI.MUTED)
	var next: bool = index == G.state.books.reports.size() - 1 and Core.policyOpen(G.state)
	books_btn = UI.button(result_box, "決算書を見る", Rect2(0, 200, 210, 50), func(): open_books.emit(index), 17)
	done_btn = UI.primary(UI.button(result_box, "方針を決める" if next else "終わる", Rect2(226, 200, 210, 50), (func(): open_policy.emit()) if next else close, 18))
	books_btn.disabled = true
	done_btn.disabled = true

func _process(dt: float) -> void:
	if not busy:
		return
	clock += dt
	if step < 3:
		var a: Dictionary = rating.axes[step]
		var c: Dictionary = cells[step]
		c.bar.size.x = BAR_W * float(a.score) / 100.0 * (1.0 - pow(1.0 - clampf(clock / FILL_TIME, 0, 1), 3))
		if clock >= FILL_TIME and c.mark.text == "":
			c.value.text = a.text
			c.mark.text = a.mark
			c.bar.color = Color("#4f8f52") if a.score >= 80 else Color("#b98a2e") if a.score >= 50 else Color("#b8382c")
			if a.text.begins_with("-") or a.text.begins_with("▲"):  # マイナスは赤いインク
				c.value.add_theme_color_override("font_color", Ledger.RED)
		if clock >= FILL_TIME + REST_TIME:
			step += 1
			clock = 0.0
	else:
		if result_box.modulate.a == 0.0:
			_verdict()
			stamp.visible = true
			stamp.press()
		result_box.modulate.a = clampf((clock - 0.25) / (STAMP_TIME - 0.25), 0.01, 1.0)
		if clock >= STAMP_TIME:
			busy = false
			books_btn.disabled = false
			done_btn.disabled = false

# 格付けの言葉（リブラ）と、来年のコツ（ミルカ）
func _verdict() -> void:
	var past: Array = G.state.books.reports.slice(0, index).map(func(x): return Rating.rate(x))
	_say("リブラ", "rating" + rating.grade, _again(past, "grade"))
	var tip := "ratingTip" + str(rating.weak).capitalize()
	speech.text += "\n" + Ledger.ink(_line("ミルカ", tip, _again(past, "weak")))

func _gui_input(event: InputEvent) -> void:
	if busy and event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		accept_event()
		skip()

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and event.keycode in [KEY_ESCAPE, KEY_SPACE, KEY_ENTER]:
		get_viewport().set_input_as_handled()
		if busy:
			skip()
		elif event.keycode == KEY_ESCAPE:
			close()

func skip() -> void:
	while busy:
		clock = 99.0
		_process(0.0)
