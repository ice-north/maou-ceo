extends Control
# ゲームの入口：タイトル → セーブえらび → 経営の画面。舞台は 1280×720（1920×1080 でちょうど1.5倍）。

const UI = preload("res://scripts/ui/ui.gd")
const G = preload("res://scripts/core/game_core.gd")
const Title = preload("res://scripts/ui/title_screen.gd")
const Game = preload("res://scripts/ui/game_screen.gd")
const Sound = preload("res://scripts/ui/sound.gd")

var screen: Control = null

func _ready() -> void:
	theme = UI.theme()
	Sound.install(get_tree(), G)
	set_anchors_preset(Control.PRESET_FULL_RECT)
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
	_swap(t)

func _on_slot(slot: int) -> void:
	G.chooseSlot(slot)
	Sound.playSound("bell")
	Sound.startBgm()
	show_game()

func show_game() -> void:
	var g := Game.new()
	g.size = Vector2(1280, 720)
	g.to_title.connect(show_title)
	_swap(g)
