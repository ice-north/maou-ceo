extends "res://scripts/ui/dialog_view.gd"
# 早見表「しくみ」（B・C改善指示書 C-3）：どうすると、何が起きるか。中身は scripts/core/tricks.gd。見るだけで、会社は変わらない
const Tricks = preload("res://scripts/core/tricks.gd")
const ROW_H := 68.0

func _init() -> void:
	title = "しくみ：どうすると、何が起きる？"
	tab = "shape"

func before_build() -> void:
	tabs = Tricks.PAGES.map(func(p): return [p[0], p[1], Tricks.rows(G.state, p[0]).size() > 0])

func build(box: VBoxContainer) -> void:
	box.add_theme_constant_override("separation", 6)
	if Tricks.NOTES.has(tab):
		UI.label(_line(box, 26), Tricks.NOTES[tab], Vector2(12, 0), 16, UI.MUTED)
	for x in Tricks.rows(G.state, tab):
		var row := _line(box, ROW_H)
		var back := UI.panel(row, Rect2(0, 0, BODY_W, ROW_H), UI.box(Color("#241933"), UI.DIM_LINE, 0, 4))
		UI.icon_rect(back, "", 44, Vector2(12, 12)).texture = UI.tex(UI.plan_art(x[0]))
		var what := UI.rich(back, Rect2(72, 0, 356, ROW_H), 18)
		what.scroll_active = false
		what.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		what.text = "[color=#f3dca0]%s[/color]" % x[1]
		var both := UI.rich(back, Rect2(440, 0, BODY_W - 452, ROW_H), 16)
		both.scroll_active = false
		both.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		var lines := []
		if x[2] != "":
			lines.append("[color=#7fd38a]効く[/color]　" + x[2])
		if x[3] != "":
			lines.append("[color=#ffb08a]注意[/color]　" + x[3])
		both.text = "\n".join(lines)

func _line(box: VBoxContainer, h: float) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(BODY_W, h)
	box.add_child(c)
	return c
