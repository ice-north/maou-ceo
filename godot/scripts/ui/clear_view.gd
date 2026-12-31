extends Control
# 最終話のあとの画面：クリアした会社をセーブする（ユーザー指示 2026-12-30「エンディングを最後まで見ると、データをセーブでき、再び始めると、ミルカの説明から入る」）。
# セーブするまでは「セーブする」だけを出し、できたら「タイトルへ」と「このまま続ける」にかわる。

signal to_title
signal closed

const UI = preload("res://scripts/ui/ui.gd")
const G = preload("res://scripts/core/game_core.gd")
const Core = preload("res://scripts/core/company_core.gd")

const LEFT := 930.0
const WIDE := 320.0

var saved := false
var _foot: Control

func _ready() -> void:
	size = Vector2(1280, 720)
	z_index = 50
	mouse_filter = Control.MOUSE_FILTER_STOP
	var art := TextureRect.new()
	art.texture = load("res://art/cg_maou.png")
	art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	art.size = size
	art.texture_filter = UI.SMOOTH
	art.modulate = Color(0.62, 0.58, 0.68)
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(art)
	# 文字とボタンは、右の窓のほうへ寄せる（人物の顔に重ねない）。うしろだけ、ふわっと暗く
	var g := Gradient.new()
	g.set_color(0, Color(0.02, 0.01, 0.05, 0))
	g.set_color(1, Color(0.02, 0.01, 0.05, 0.8))
	var gt := GradientTexture2D.new()
	gt.gradient = g
	var shade := TextureRect.new()
	shade.texture = gt
	shade.stretch_mode = TextureRect.STRETCH_SCALE
	shade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	shade.position = Vector2(760, 0)
	shade.size = Vector2(520, 720)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(shade)
	var s: Dictionary = G.state
	_center("魔王誕生", 110, 56, UI.GOLD)
	_center("%s・%dか月目" % [Core.yearsText(int(s.turn)), int(s.turn)], 200, 22, UI.TEXT)
	_center("ダンジョン %d　来た冒険者 %s人" % [s.dungeons.size(), Core.js_str(s.stats.visitors)], 236, 20, UI.TEXT)
	_foot = Control.new()
	_foot.size = size
	_foot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_foot)
	_build()

func _center(t: String, y: float, fs: int, color: Color, parent: Control = self) -> void:
	UI.label(parent, t, Vector2(LEFT, y), fs, color, WIDE).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

func _build() -> void:
	UI.clear(_foot)
	if not saved:
		_center("会社は、このあとも続きます。", 420, 18, UI.TEXT, _foot)
		UI.primary(UI.button(_foot, "セーブする", Rect2(LEFT + 30, 470, 260, 60), _save, 22)).grab_focus()
		return
	_center("セーブ%dに 保存しました。" % G.saveSlot, 420, 20, UI.TEXT, _foot)
	UI.primary(UI.button(_foot, "タイトルへ", Rect2(LEFT + 30, 470, 260, 60), func(): to_title.emit(), 22)).grab_focus()
	UI.button(_foot, "このまま続ける", Rect2(LEFT + 30, 546, 260, 60), func(): closed.emit(), 22)

func _save() -> void:
	saved = G.persistCompany() and G.persistCompany(true)
	if not saved:
		_build()
		_center("保存できませんでした。\nもう一度 押してください。", 546, 18, UI.BAD, _foot)
		return
	_build()
