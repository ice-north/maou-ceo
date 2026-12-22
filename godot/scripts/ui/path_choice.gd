extends Control
# 道えらび：育った社員の進む道を、2枚の札から1つえらぶ（やり直しなし）。
# 道えらびの会話をとじたあとと、「社員と会社」の社員名簿から開く。えらぶと chosen、「あとで決める」は closed。

signal chosen(message: String)
signal closed

const UI = preload("res://scripts/ui/ui.gd")
const G = preload("res://scripts/core/game_core.gd")
const Core = preload("res://scripts/core/company_core.gd")
const Resume = preload("res://scripts/ui/resume.gd")

var who := ""
var buttons: Array = []  # 道ごとの「この道を進む」ボタン（テストで押す）
var later: Button

func _ready() -> void:
	size = Vector2(1280, 720)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.72)
	dim.size = size
	add_child(dim)
	var p = Core.storyPerson(G.state, who)
	var data: Dictionary = Core.PATHS[who]
	var panel := UI.panel(self, Rect2(140, 60, 1000, 600))
	UI.label(panel, "%sの進む道" % p.name, Vector2(28, 20), 26, UI.GOLD)
	var top := UI.rich(panel, Rect2(200, 64, 772, 96), 17)
	top.text = "[color=#b9aacd]望み[/color]　%s\n[color=#b9aacd]悩み[/color]　%s\n[color=#ffcf8a]えらべるのは1つだけ。あとから変えられません。月給は%s→%s魔貨に上がります。[/color]" % [data.wish, data.worry, Core.js_str(p.wage), Core.js_str(p.wage + Core.PATH_WAGE)]
	var face := TextureRect.new()
	face.texture = Resume.photo_tex(str(Core.PATHS[who].race))
	face.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	face.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	face.position = Vector2(36, 60)
	face.size = Vector2(140, 104)
	face.texture_filter = UI.SMOOTH
	panel.add_child(face)
	var i := 0
	for id in data.paths:
		var info: Dictionary = data.paths[id]
		var part: Dictionary = Core.roomParts[info.parts[0]]
		var card := UI.panel(panel, Rect2(28 + i * 480, 176, 464, 352), UI.box(Color("#241a34"), UI.LINE, 2, 6))
		UI.label(card, info.name, Vector2(20, 16), 24, UI.GOLD)
		var t := UI.rich(card, Rect2(20, 58, 424, 62), 17)
		t.text = info.become
		var icon := TextureRect.new()
		icon.texture = UI.tex(UI.PART_ART[info.parts[0]])
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.position = Vector2(20, 128)
		icon.size = Vector2(96, 96)
		card.add_child(icon)
		var d := UI.rich(card, Rect2(130, 122, 316, 160), 16)
		d.scroll_active = false
		d.text = "[color=#b9aacd]置けるようになる道具[/color]\n[b]%s[/b]\n%s\n[color=#8fe8ff]%s[/color]" % [String(part.name).trim_suffix(" →"), info.how, info.play]
		buttons.append(UI.primary(UI.button(card, "この道を進む", Rect2(112, 290, 240, 46), _choose.bind(p.id, id), 18)))
		i += 1
	later = UI.button(panel, "あとで決める", Rect2(400, 542, 200, 40), func(): closed.emit(), 16)
	later.set_meta("pad_cancel", true)

func _choose(id, path: String) -> void:
	var r: Dictionary = G.coreOp("choosePath", [id, path])
	if r.ok:
		G.addLog(r.message)
		chosen.emit(r.message)

func _unhandled_key_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		closed.emit()
