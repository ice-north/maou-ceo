extends "res://scripts/ui/dialog_view.gd"
# 発表会の練習（帳簿チェック）：先月の帳簿から出る三択。問題は Quiz.make、答え合わせは Core.answerCheck。
# 流れ（ユーザー指示 2026-12-30「唐突に始まり、終わる」を直した）：
#   ミルカの前おき（なぜ この問題か）→ 問題 → 練習帳に赤丸（はんこ）→ 解説 → ヴェルのひとこと → 発表会まで あと何か月
const Quiz = preload("res://scripts/core/company_quiz.gd")
const Rating = preload("res://scripts/core/company_rating.gd")
const Story = preload("res://scripts/story/story.gd")
const Ledger = preload("res://scripts/ui/ledger.gd")
const TEXT_X := 292.0
const TEXT_W := 820.0

var picked := -1
var quiz = null
var month: Dictionary = {}

func before_build() -> void:
	if quiz == null and Quiz.ready(G.state):
		quiz = Quiz.make(G.state)
		month = G.state.books.monthly
	title = "発表会の練習"

# 紙の帳簿の見た目（ledger.gd）
func rebuild() -> void:
	super()
	if _content != null:
		panel.add_theme_stylebox_override("panel", Ledger.new())
		Ledger.on_paper(_content)
		if quiz != null:
			_book()

func _say(id: String, turn := 0) -> String:
	var lines := Story.storyLines(id)
	return UI.esc(Story.plain(str(lines[turn % lines.size()].text))).replace("\n", "")

func build(box: VBoxContainer) -> void:
	if quiz == null:
		text(box, "今月の練習は、終わりました。", 17)
		return
	var line := hbox(box, 24)
	_milka(line)
	var side := vbox(line, TEXT_W, 10)
	var done := picked >= 0
	var hit: bool = picked == quiz.right
	text(side, "[color=#f3dca0][b]ミルカ[/b][/color]　%s" % (_say("ask" + quiz.id) if not done else _say("checkRight" if hit else "checkMiss")), 18, TEXT_W)
	text(side, "[b]%s[/b]" % UI.esc(quiz.text), 21, TEXT_W)
	var t := Quiz.totals(month)
	small(side, "%sか月目の帳簿　　売上 %s　　費用 %s　　営業利益 %s" % [Core.js_str(month.turn), G.bookNumber(t[0]), G.bookNumber(t[1]), G.bookNumber(t[2])], 15, UI.MUTED)
	for i in quiz.options.size():
		var b := btn(side, "%s　%s" % [["ア", "イ", "ウ"][i], quiz.options[i]], _pick.bind(i), 560, 44, 17)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.disabled = done
		if done and i == quiz.right:
			b.set_meta("mark", Ledger.GREEN)
			b.text += "　○" + ("（%s）" % quiz.note if quiz.note != "" else "")
		elif picked == i:
			b.set_meta("mark", Ledger.RED)
			b.text += "　×"
	if done:
		text(side, _say("check" + quiz.id), 17, TEXT_W)
		if hit and int(G.state.books.checks) == Rating.CHECK_MAX:
			text(side, "[color=#f3dca0][b]ミルカ[/b][/color]　%s" % _say("checkFull"), 17, TEXT_W)
		else:
			text(side, "[color=#f3dca0][b]ヴェル[/b][/color]　%s" % _say("checkEndRight" if hit else "checkEndMiss", int(month.turn)), 17, TEXT_W)

func _milka(line: Control) -> void:
	var hold := Control.new()
	hold.custom_minimum_size = Vector2(TEXT_X - 44, 400)
	hold.clip_contents = true
	line.add_child(hold)
	var pic := TextureRect.new()
	pic.texture = load("res://art/secretary_%s.png" % ("explain" if picked < 0 else "smile" if picked == quiz.right else "explain"))
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	pic.texture_filter = UI.SMOOTH
	pic.position = Vector2(-96, 0)
	pic.size = Vector2(440, 660)
	hold.add_child(pic)

# 下の「練習帳」：赤丸のらん5つ。正解すると、その場で はんこがおりる
func _book() -> void:
	for b in _content.find_children("*", "Button", true, false):
		if b.has_meta("mark"):
			b.add_theme_color_override("font_disabled_color", b.get_meta("mark"))
	var y := 556.0
	var line := ColorRect.new()
	line.color = Ledger.RULE
	line.position = Vector2(30, y - 12)
	line.size = Vector2(1096, 1)
	_content.add_child(line)
	UI.label(_content, "練習帳", Vector2(36, y + 8), 18, Ledger.HEAD).add_theme_color_override("font_shadow_color", Color.TRANSPARENT)
	UI.label(_content, "赤丸1つで、発表会の点 +1", Vector2(36, y + 36), 14, Ledger.SUB).add_theme_color_override("font_shadow_color", Color.TRANSPARENT)
	var have := mini(int(G.state.books.checks), Rating.CHECK_MAX)
	for i in Rating.CHECK_MAX:
		var slot := Panel.new()
		slot.position = Vector2(TEXT_X + i * 80, y)
		slot.size = Vector2(68, 68)
		slot.add_theme_stylebox_override("panel", UI.box(Ledger.LIGHT, Ledger.RULE, 1, 34))
		_content.add_child(slot)
		if i < have:
			var s := Ledger.Stamp.new()
			s.text = "正解"
			s.color = Ledger.RED
			s.r = 28
			s.fs = 18
			s.size = slot.size
			slot.add_child(s)
			if picked >= 0 and picked == quiz.right and i == int(G.state.books.checks) - 1:
				s.press()
	var left := Core.monthsToClose(int(G.state.turn))
	UI.label(_content, "発表会は 今月の終わり" if left == 0 else "発表会まで あと%dか月" % left, Vector2(TEXT_X + 424, y + 20), 17, Ledger.INK).add_theme_color_override("font_shadow_color", Color.TRANSPARENT)
	if picked >= 0:
		UI.primary(UI.button(_content, "帳簿をとじる", Rect2(934, y + 10, 190, 48), close, 17)).set_meta("pad_default", true)

func _pick(i: int) -> void:
	if picked >= 0 or not Core.answerCheck(G.state, i).ok:
		return
	picked = i
	changed.emit()
	rebuild()
