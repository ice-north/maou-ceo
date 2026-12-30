extends Control
# ゲームの入口：タイトル → セーブえらび → 経営の画面。舞台は 1280×720（1920×1080 でちょうど1.5倍）。

const UI = preload("res://scripts/ui/ui.gd")
const G = preload("res://scripts/core/game_core.gd")
const Title = preload("res://scripts/ui/title_screen.gd")
const Game = preload("res://scripts/ui/game_screen.gd")
const RumorLab = preload("res://scripts/ui/rumor_lab_view.gd")
const Tester = preload("res://scripts/ui/tester_screen.gd")
const Pad = preload("res://scripts/ui/pad.gd")

# 起動の引数 --tester（godot --path godot -- --tester）か、scenes/tester.tscn で開くとテスター
@export var tester_mode := false
@export var rumor_mode := false  # scenes/rumor_lab.tscn：うわさの試作

var screen: Control = null
var pad: CanvasLayer = null  # ゲームパッド・キーボードの操作（pad.gd。どの画面でも同じに動く）

func _ready() -> void:
	theme = UI.theme()
	set_anchors_preset(Control.PRESET_FULL_RECT)
	pad = Pad.new()
	add_child(pad)
	if tester_mode or OS.get_cmdline_user_args().has("--tester") or OS.get_cmdline_args().has("--tester"):
		show_tester()
	elif rumor_mode:
		show_rumor_lab()
	else:
		show_title()

func _swap(next: Control) -> void:
	if screen != null:
		remove_child(screen)
		screen.queue_free()
	screen = next
	add_child(screen)

func show_title() -> void:
	var t := Title.new()
	t.size = Vector2(1280, 720)
	t.chosen.connect(_on_slot)
	t.tester.connect(show_tester)
	t.rumor_lab.connect(show_rumor_lab)
	_swap(t)
	G.prepareWorld()  # 新しく始めるときに待たせないよう、世界を裏で作りはじめる（前の画面の地図が描きおわってから）

func _exit_tree() -> void:
	G.dropWorld()

func _on_slot(slot: int) -> void:
	G.chooseSlot(slot)
	show_game()
	if G.state.introSeen:  # つづきから：まっ暗から、ゆっくり明ける
		var dark := ColorRect.new()
		dark.color = Color.BLACK
		dark.size = Vector2(1280, 720)
		dark.z_index = 100
		dark.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(dark)
		var tw := create_tween()
		tw.tween_interval(0.4)
		tw.tween_property(dark, "color:a", 0.0, 0.8)
		tw.tween_callback(dark.queue_free)

func show_game() -> void:
	G.joinWorld()
	var g := Game.new()
	g.size = Vector2(1280, 720)
	g.to_title.connect(show_title)
	g.restarted.connect(show_game)
	_swap(g)

# うわさの試作（1つの店を12か月。ゲームのセーブとは つながっていない）
func show_rumor_lab() -> void:
	var t := RumorLab.new()
	t.to_title.connect(show_title)
	_swap(t)

# ダンジョンのテスター（物語・経営・セーブをとばす）
func show_tester() -> void:
	G.joinWorld()
	var t := Tester.new()
	t.size = Vector2(1280, 720)
	t.to_title.connect(show_title)
	_swap(t)
