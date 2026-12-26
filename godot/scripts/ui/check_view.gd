extends "res://scripts/ui/dialog_view.gd"
# ミルカの帳簿チェック：終わった月の帳簿から出る三択。問題は Quiz.make、答え合わせは Core.answerCheck
const Quiz = preload("res://scripts/core/company_quiz.gd")
const Rating = preload("res://scripts/core/company_rating.gd")
const Story = preload("res://scripts/story/story.gd")

var picked := -1
var quiz = null
var month: Dictionary = {}

func before_build() -> void:
	if quiz == null and Quiz.ready(G.state):
		quiz = Quiz.make(G.state)
		month = G.state.books.monthly
	title = "ミルカの帳簿チェック" + ("（%sか月目の帳簿）" % Core.js_str(month.turn) if quiz != null else "")

func _say(id: String) -> String:
	return UI.esc(Story.plain(str(Story.storyLines(id)[0].text))).replace("\n", "")

func build(box: VBoxContainer) -> void:
	if quiz == null:
		text(box, "今月の問題は、おわりました。", 17)
		return
	var line := hbox(box, 24)
	var face := TextureRect.new()
	face.texture = UI.tex("face_secretary_normal" if picked < 0 else "face_secretary_smile")
	face.custom_minimum_size = Vector2(150, 170)
	face.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	face.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	face.texture_filter = UI.SMOOTH
	line.add_child(face)
	var side := vbox(line, 900, 10)
	var t := Quiz.totals(month)
	small(side, "売上 %s　　費用 %s　　営業利益 %s　（魔貨）" % [G.bookNumber(t[0]), G.bookNumber(t[1]), G.bookNumber(t[2])], 16, UI.GOLD)
	text(side, "[b]%s[/b]" % UI.esc(quiz.text), 20, 900)
	for i in quiz.options.size():
		var b := btn(side, "%s　%s" % [["ア", "イ", "ウ"][i], quiz.options[i]], _pick.bind(i), 560, 46, 17)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.disabled = picked >= 0
		if picked >= 0 and i == quiz.right:
			b.add_theme_color_override("font_disabled_color", UI.GOOD)
			b.text += "　○" + ("（%s）" % quiz.note if quiz.note != "" else "")
		elif picked == i:
			b.add_theme_color_override("font_disabled_color", Color("#ef7a6a"))
			b.text += "　×"
	if picked < 0:
		hint(box, "正解1つで、次の格付けの点 +1（1年に %dまで）。まちがえても、へる物はない。" % Rating.CHECK_MAX)
		return
	var c := card(box, 1080)
	text(c, "[color=#f3dca0][b]ミルカ[/b][/color]　%s" % _say("checkRight" if picked == quiz.right else "checkMiss"), 17, 1050)
	text(c, _say("check" + quiz.id), 17, 1050)
	small(box, "この期の正解：%d問（格付けの点 +%d）" % [G.state.books.checks, mini(G.state.books.checks, Rating.CHECK_MAX)], 15, UI.GOLD)
	UI.primary(btn(box, "おわる", close, 200, 46, 17))

func _pick(i: int) -> void:
	if picked >= 0 or not Core.answerCheck(G.state, i).ok:
		return
	picked = i
	changed.emit()
	rebuild()
