extends Control
# 経営画面の上に重なる大きな小窓の土台（HTML 版の .companyModal / .companyDialog）。
# 暗い幕・板・見出し・とじる・タブ・スクロールする中身。中身は build(box) で作り、状態が変わるたびに rebuild() で作り直す。
# 操作は act()：結果の message を記録に出し、changed を送る（地図の画面が描き直してセーブし、この小窓も作り直す）。

signal changed
signal closed

const UI = preload("res://scripts/ui/ui.gd")
const G = preload("res://scripts/core/game_core.gd")
const Core = preload("res://scripts/core/company_core.gd")

const PANEL_RECT := Rect2(60, 26, 1160, 668)
const BODY_W := 1090.0

var title := ""
var tabs: Array = []      # [[id, 名前, 押せるか], ...]
var tab := ""
var panel: Panel
var _content: Control
var _scroll: ScrollContainer
var _confirm: Control = null
var _log_at_open = null

func _ready() -> void:
	size = Vector2(1280, 720)
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.6)
	dim.size = size
	add_child(dim)
	panel = UI.panel(self, PANEL_RECT)
	_content = Control.new()
	_content.size = PANEL_RECT.size
	panel.add_child(_content)
	_log_at_open = G.state.log[0] if G.state.log.size() else null
	rebuild()

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		if _confirm != null:
			_close_confirm()
		else:
			close()

func close() -> void:
	closed.emit()

# いまの状態で中身を作り直す（スクロールの位置はそのまま）
func rebuild() -> void:
	if _content == null:
		return
	var keep := 0
	if _scroll != null:
		keep = _scroll.scroll_vertical
	UI.clear(_content)
	_close_confirm()
	before_build()
	UI.label(_content, title, Vector2(20, 14), 22, UI.GOLD)
	UI.button(_content, "とじる", Rect2(PANEL_RECT.size.x - 100, 12, 84, 34), close, 18).set_meta("pad_cancel", true)  # ゲームパッドの B で押す所（pad.gd）
	# いちばん新しいお知らせ（地図の画面のお知らせの代わりに、見出しの横に出す）
	if G.state.log.size() and G.state.log[0] != _log_at_open:
		var tx := 44 + UI.theme().default_font.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, 22).x
		var note := UI.label(_content, G.state.log[0], Vector2(tx, 20), 15, UI.GOOD)
		note.size = Vector2(PANEL_RECT.size.x - 120 - tx, 24)
		note.clip_text = true
		note.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	var top := 58.0
	if tabs.size():
		var x := 20.0
		for t in tabs:
			var w := UI.theme().default_font.get_string_size(t[1], HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x + 34
			var b := UI.button(_content, t[1], Rect2(x, top, w, 38), _on_tab.bind(t[0]), 16)
			b.toggle_mode = true
			b.button_pressed = tab == t[0]
			b.disabled = t.size() > 2 and not t[2]
			x += w + 6
		top += 50
	_scroll = ScrollContainer.new()
	_scroll.position = Vector2(20, top)
	_scroll.size = Vector2(PANEL_RECT.size.x - 32, PANEL_RECT.size.y - top - 14)
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_content.add_child(_scroll)
	var box := VBoxContainer.new()
	box.custom_minimum_size = Vector2(BODY_W, 0)
	box.add_theme_constant_override("separation", 10)
	_scroll.add_child(box)
	build(box)
	_scroll.set_deferred("scroll_vertical", keep)

func _on_tab(id: String) -> void:
	tab = id
	_scroll = null
	rebuild()

# 子が書きかえる
func before_build() -> void:
	pass

func build(_box: VBoxContainer) -> void:
	pass

# ===== 操作 =====
func locked() -> bool:
	return Core.truthy(G.state.outcome) or G.state.settlement != null

func act(result) -> void:
	if result is Dictionary and result.has("message") and str(result.message) != "":
		G.addLog(result.message)
	changed.emit()

# 確かめる（HTML 版の window.confirm）
func ask(text: String, on_yes: Callable) -> void:
	_close_confirm()
	_confirm = ColorRect.new()
	(_confirm as ColorRect).color = Color(0, 0, 0, 0.5)
	_confirm.size = PANEL_RECT.size
	_content.add_child(_confirm)
	var p := UI.panel(_confirm, Rect2(PANEL_RECT.size.x / 2 - 300, 200, 600, 230))
	UI.label(p, text, Vector2(24, 22), 17, UI.TEXT, 552)
	UI.button(p, "やめる", Rect2(330, 160, 120, 46), _close_confirm, 17)
	UI.primary(UI.button(p, "はい", Rect2(460, 160, 120, 46), func(): _close_confirm(); on_yes.call(), 17))

func _close_confirm() -> void:
	if _confirm != null:
		_confirm.queue_free()
		_confirm = null

# ===== 部品 =====
func text(box: Control, bb: String, size := 15, width := 0.0) -> RichTextLabel:
	var t := RichTextLabel.new()
	t.bbcode_enabled = true
	t.texture_filter = UI.SMOOTH  # アイコンをなめらかに
	UI.hook_tips(t)  # アイコンにマウスを乗せると説明
	t.fit_content = true
	t.scroll_active = false
	t.custom_minimum_size = Vector2(width if width > 0 else BODY_W, 0)
	t.add_theme_font_size_override("normal_font_size", size)
	t.add_theme_font_size_override("bold_font_size", size)
	t.text = bb
	box.add_child(t)
	return t

func hint(box: Control, s: String, width := 0.0) -> RichTextLabel:
	return text(box, "[color=#b9aacd]%s[/color]" % s, 14, width)

func heading(box: Control, s: String, size := 18) -> Label:
	var l := Label.new()
	l.text = s
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", UI.GOLD)
	box.add_child(l)
	return l

func row(box: Control, sep := 6) -> HFlowContainer:
	var r := HFlowContainer.new()
	r.add_theme_constant_override("h_separation", sep)
	r.add_theme_constant_override("v_separation", sep)
	box.add_child(r)
	return r

func hbox(box: Control, sep := 10) -> HBoxContainer:
	var r := HBoxContainer.new()
	r.add_theme_constant_override("separation", sep)
	box.add_child(r)
	return r

func vbox(box: Control, width := 0.0, sep := 4) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", sep)
	if width > 0:
		v.custom_minimum_size = Vector2(width, 0)
	box.add_child(v)
	return v

func btn(parent: Control, s: String, on_press: Callable, w := 0, h := 38, size := 15) -> Button:
	var b := Button.new()
	b.text = s
	b.custom_minimum_size = Vector2(w, h)
	b.add_theme_font_size_override("font_size", size)
	b.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	b.pressed.connect(on_press)
	parent.add_child(b)
	return b

func choice(parent: Control, s: String, on: bool, on_press: Callable, w := 0, h := 38, size := 14) -> Button:
	var b := btn(parent, s, on_press, w, h, size)
	b.toggle_mode = true
	b.button_pressed = on
	return b

# 札（ふちどりの箱）。中に VBox を返す
func card(box: Control, width := 0.0, dim := false) -> VBoxContainer:
	var p := PanelContainer.new()
	var sb := UI.box(Color("#1a1226") if not dim else Color("#151020"), Color("#5a4870") if not dim else Color("#3a2e48"), 1, 6)
	sb.content_margin_left = 14
	sb.content_margin_right = 14
	sb.content_margin_top = 10
	sb.content_margin_bottom = 10
	p.add_theme_stylebox_override("panel", sb)
	if width > 0:
		p.custom_minimum_size = Vector2(width, 0)
	box.add_child(p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	p.add_child(v)
	return v

# 横の棒（能力値・認知度など）
func bar(parent: Control, value: float, max_v: float, w := 80.0, color := Color("#d6b26a")) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(w, 12)
	c.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var bg := ColorRect.new()
	bg.color = Color(0, 0, 0, 0.45)
	bg.size = Vector2(w, 10)
	bg.position = Vector2(0, 1)
	c.add_child(bg)
	var fg := ColorRect.new()
	fg.color = color
	fg.size = Vector2(w * clampf(value / maxf(0.001, max_v), 0, 1), 10)
	fg.position = Vector2(0, 1)
	c.add_child(fg)
	parent.add_child(c)
	return c

func small(parent: Control, s: String, size := 14, color := UI.TEXT) -> Label:
	var l := Label.new()
	l.text = s
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	parent.add_child(l)
	return l

# 能力値の行（ちから・かしこさ…の棒と数）
func stats_line(parent: Control, p: Dictionary) -> void:
	var r := row(parent, 8)
	for k in Core.STAT_IDS:
		var cell := hbox(r, 3)
		cell.tooltip_text = Core.STATS[k].hint
		UI.icon_rect(cell, UI.ICON_STATS.get(k, ""), 16)
		small(cell, Core.STATS[k].name, 12, UI.MUTED)
		var v: int = Core.statOf(p, k)
		bar(cell, v, 10, 24)
		small(cell, str(v), 14)

static func esc(s) -> String:
	return UI.esc(s)

# 社員の今の仕事
func job_text(p: Dictionary) -> String:
	var roles := {"boss": "ボス", "subBoss": "サブボス", "manager": "管理官", "keeper": "宝箱補充係"}
	var job = Core.assignment(G.state, p.id)
	if job == null:
		return "待機中"
	if job.role == "general":
		return "総務部"
	if job.get("dungeon") == null:
		return "%sの担当" % Core.DEPTS[job.role].name
	return "%sの%s" % [job.dungeon.name, roles[job.role]]

func license_names(p: Dictionary) -> String:
	var names: Array = p.get("licenses", []).map(func(id): return Core.LICENSES[id].name)
	return "・".join(names)
