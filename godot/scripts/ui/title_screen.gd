extends Control
# タイトル（ロゴと「はじめる」）とセーブえらび（3つの枠）。背景は洞くつの絵を暗くして、青いヴィータの火がのぼる。

signal chosen(slot: int)
signal rumor_lab  # セーブえらびの左上「うわさの試作」（開発中だけ）
signal tester  # セーブえらびの左上「テスター」（開発中だけ）

const UI = preload("res://scripts/ui/ui.gd")
const G = preload("res://scripts/core/game_core.gd")
const Motion = preload("res://scripts/ui/motion.gd")
const Core = preload("res://scripts/core/company_core.gd")

var bg: TextureRect
var wisps: Array = []
var t := 0.0
var layer: Control
var leaving := false
var start_btn: Button = null
const DARKEN := 0.8  # 枠をえらんでから、まっ暗になるまでの秒
const PULSE := 2.8  # 「始める」が、じんわり暗くなって もどるまでの秒（ユーザー指示 2026-12-30）

func _ready() -> void:
	bg = TextureRect.new()
	bg.texture = UI.tex("title_bg")
	bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	bg.size = Vector2(1280, 720)
	bg.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	add_child(bg)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for i in 26:
		wisps.append({"x": rng.randf() * 1280, "y": rng.randf() * 720, "s": 0.4 + rng.randf(), "r": 2 + rng.randf() * 4})
	layer = Control.new()
	layer.size = Vector2(1280, 720)
	add_child(layer)
	_show_title()

func _process(delta: float) -> void:
	t += delta
	for w in wisps:
		w.y -= w.s * 22 * delta
		if w.y < -20:
			w.y = 740
	if is_instance_valid(start_btn):
		start_btn.modulate.a = 1.0 if leaving or Motion.reduced or start_btn.is_hovered() else 0.7 + 0.3 * cos(t * TAU / PULSE)
	queue_redraw()

func _draw() -> void:
	for w in wisps:
		var a: float = 0.35 + 0.25 * sin(t * 2 + w.x)
		draw_circle(Vector2(w.x + sin(t + w.y * 0.02) * 8, w.y), w.r * 2.4, Color(0.3, 0.6, 1, a * 0.25))
		draw_circle(Vector2(w.x + sin(t + w.y * 0.02) * 8, w.y), w.r, Color(0.6, 0.85, 1, a))

func _show_title() -> void:
	_title_song.call_deferred()  # 起動したすぐは、まだ音のノードを足せない
	bg.modulate = Color.WHITE
	UI.clear(layer)
	var logo := TextureRect.new()
	logo.texture = UI.tex("title_logo")
	logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	logo.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	# ロゴと「始める」を1つのまとまりにして、画面のまん中に置く（絵の外がわ 65 ほどは、やわらかい影のための余白）
	logo.position = Vector2(120, 47)
	logo.size = Vector2(1040, 547)
	layer.add_child(logo)
	if logo.texture == null:
		UI.label(layer, "魔王CEOのダンジョンカンパニー", Vector2(300, 240), 48, UI.GOLD)
	var b := UI.button(layer, "始める", Rect2(530, 550, 220, 52), leave, 22)
	start_btn = b
	t = 0.0
	b.add_theme_stylebox_override("normal", _start_style(Color(0.05, 0.04, 0.07, 0.86), Color("#a88a52"), 1))
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	for n in ["hover", "pressed"]:
		b.add_theme_stylebox_override(n, _start_style(Color(0.24, 0.17, 0.16, 0.94), Color("#a88a52"), 1))
	for n in ["font_color", "font_hover_color", "font_focus_color", "font_pressed_color"]:
		b.add_theme_color_override(n, Color("#f0dca8"))
	b.grab_focus()

# 「はじめる」：コウモリの大群が画面をうめて黒くなり、セーブえらびへ（二度押しは止める）
func leave() -> void:
	if leaving:
		return
	leaving = true
	UI.AudioMgr.fade_bgm(self, 1.1)  # コウモリが画面をうめる間に、曲も消える
	var veil: Control = preload("res://scripts/ui/title_bats.gd").new()
	veil.done.connect(func() -> void:
		leaving = false
		_show_slots())
	add_child(veil)

# タイトルの曲（ユーザー指示 2026-12-30）
func _title_song() -> void:
	if is_inside_tree():
		UI.AudioMgr.change_bgm(self, "title")

func _show_slots() -> void:
	UI.AudioMgr.play_bgm(self, "slots")  # セーブえらびの曲（ユーザー指示 2026-12-30）。遊びはじめると、ヴェルの曲にかわる
	bg.modulate = Color(0.34, 0.31, 0.42)  # セーブえらびでは、字が読めるように暗くする
	UI.clear(layer)
	UI.label(layer, "セーブを選ぶ", Vector2(540, 70), 28, UI.GOLD)
	var going: bool = G.SAVE_SLOTS.any(func(n): return G.slotSummary(n).status == "ok")
	var lit := false
	for i in G.SAVE_SLOTS.size():
		var slot: int = G.SAVE_SLOTS[i]
		var sum: Dictionary = G.slotSummary(slot)
		var r := Rect2(200, 140 + i * 160, 880, 140)
		var card := UI.panel(layer, r, _card_style())
		UI.label(card, "セーブ %d" % slot, Vector2(24, 18), 22, UI.GOLD)
		var text := ""
		match sum.status:
			"ok":
				text = "%sか月目　魔貨 %s　ダンジョン %s　%s" % [Core.js_str(sum.turn), Core.js_str(sum.maka), Core.js_str(sum.stores), sum.rank]
				if sum.get("cleared", false) and not str(sum.outcome).begins_with("経営破綻"):
					text += "\nクリアずみ"
				elif Core.truthy(sum.get("outcome")):
					text += "\n目標達成" if str(sum.outcome).contains("目標達成") else "\nおしまい"
			"empty":
				text = "まだ何もありません。新しく始めます。"
			"old":
				text = "前の版のセーブです。新しく始めてください（前のセーブは 別の場所に 残します）。"
			_:
				text = "読めないセーブです。新しく始めてください。"
		UI.label(card, text, Vector2(24, 58), 18, UI.TEXT, 620)
		var label := "続ける" if sum.status == "ok" else "新しく始める"
		var b := UI.button(card, label, Rect2(700, 44, 150, 52), _choose.bind(slot), 18)
		if sum.status == "ok" or (i == 0 and not going):  # 金は1つだけ：続きがあれば「続ける」、なければ いちばん上
			if not lit:
				UI.primary(b)
			lit = true
		if sum.status == "ok":
			# けす（experience.js の slotDelete）：たしかめてから枠を空にする
			UI.button(card, "けす", Rect2(610, 50, 76, 40), func():
				UI.confirm(self, "セーブ%dをけしますか？\nもとにもどせません。" % slot, "けす", func():
					G.deleteSlot(slot)
					_show_slots()), 15)
		if i == 0:
			b.grab_focus()
	UI.button(layer, "もどる", Rect2(40, 650, 120, 44), _show_title)
	# ダンジョンのテスターの入口（ユーザー指示：セーブの画面の左上）。開発中（Godot のエディターで動かすとき）だけ出し、書き出したゲームには出さない
	if OS.has_feature("editor"):
		UI.button(layer, "テスター", Rect2(40, 24, 140, 44), func(): UI.AudioMgr.fade_if(self, "slots"); tester.emit(), 18)
		UI.button(layer, "うわさの試作", Rect2(192, 24, 170, 44), func(): UI.AudioMgr.fade_if(self, "slots"); rumor_lab.emit(), 18)

# 「始める」：ロゴの板と同じ、黒い金属と金のふち。うしろに、ロゴと同じやわらかい影
func _start_style(fill: Color, line: Color, w: int) -> StyleBoxFlat:
	var sb := UI.box(fill, line, w, 3)
	sb.shadow_color = Color(0.02, 0.01, 0.05, 0.55)
	sb.shadow_size = 16
	return sb

func _card_style() -> StyleBoxFlat:
	var sb := UI.box(Color(0.09, 0.06, 0.1, 0.92), Color("#a88a52"), 2, 6)
	sb.shadow_color = Color(0, 0, 0, 0.6)
	sb.shadow_size = 10
	return sb

# 裏で作っている世界が まだなら、できるまで ひとこと出して待つ（画面は止めない）
func _choose(slot: int) -> void:
	if leaving:
		return
	leaving = true
	# 暗転（ユーザー指示 2026-12-30）：曲も いっしょに消える。明けるのは、つづきからなら app.gd、新しいゲームなら語りの画面
	UI.AudioMgr.fade_bgm(self, DARKEN)
	var dark := ColorRect.new()
	dark.color = Color(0, 0, 0, 0)
	dark.size = Vector2(1280, 720)
	dark.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(dark)
	var tw := create_tween()
	tw.tween_property(dark, "color:a", 1.0, DARKEN)
	await tw.finished
	UI.clear(layer)
	move_child(layer, -1)
	if G.worldBusy() and G.savedStatus(false, slot) != "ok":
		UI.label(layer, "世界を 作っています…", Vector2(0, 340), 24, UI.GOLD, 1280).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		while G.worldBusy():
			await get_tree().process_frame
	chosen.emit(slot)
