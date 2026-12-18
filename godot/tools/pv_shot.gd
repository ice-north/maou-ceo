extends "res://tools/doc_shot.gd"
# PV（宣伝の動画）の場面を、決まった操作から録画する。人が手で撮らない。
#   godot/tools/pv.sh            ← ふつうはこれを流す（Godot を入れ、録画し、mp4 にまとめる）
#   godot --path godot --resolution 1920x1080 --fixed-fps 30 --script res://tools/pv_shot.gd -- <shots.tsv> - <フォルダー> [--sheet <コマ>]
# 表（docs/pv/shots.tsv）は説明書の screens.tsv と同じ形で、操作の言葉も doc_shot.gd のものがみんな使える。
# ここで足す言葉（座標は 1280×720 の舞台の上の値）：
#   clip:<名前>          録画をはじめる（1コマずつ 1920×1080 の jpg にする。--fixed-fps 30 なので 1秒＝30コマ）
#   clip_end             録画をおえる（場面と場面のつなぎは pv.sh がフェードでつなぐ）
#   cam:<x,y,w,h>        写す範囲（16:9 にそろえる。空なら全体）
#   pan:<x,y,w,h>:<秒>   写す範囲を、いまの範囲から なめらかに動かす（待たない。sec: と組み合わせる）
#   caption:<文>         下に字幕を出す（「／」で改行。caption: だけなら消す）
#   card:<文>            画面いっぱいの文字の札（「／」で改行）。card_off で消す
#   talk_line:<番号>     出ている会話を その行へ（文字は1字ずつ出る。番号は 0 から）
# 字幕と札は、写す範囲を動かしても大きさが変わらないように、あとから絵の上に重ねる。
# 時間は --fixed-fps で決まるので、重い場面でも動画の速さはかわらない。

const OUT_SIZE := Vector2i(1920, 1080)
const FADE := 0.35

var clip_name := ""
var cam := Rect2(Vector2.ZERO, STAGE)
var cam_from := Rect2(Vector2.ZERO, STAGE)
var cam_to := Rect2(Vector2.ZERO, STAGE)
var cam_t := 1.0
var cam_len := 0.0
var over: SubViewport = null  # 字幕と札（1920×1080、すきとおった背景）
var cap_box: PanelContainer = null
var cap_label: Label = null
var card_back: ColorRect = null
var card_label: Label = null
var over_alpha := 0.0  # 重ねる物がいま見えているか（見えていなければ重ねない）

func fit169(r: Rect2) -> Rect2:
	# 16:9 にそろえる（まん中はそのまま、たりない向きを広げる）。舞台からはみ出さない
	var c := r.get_center()
	var w := r.size.x
	var h := r.size.y
	if w / h > 16.0 / 9.0:
		h = w * 9.0 / 16.0
	else:
		w = h * 16.0 / 9.0
	w = minf(w, STAGE.x)
	h = minf(h, STAGE.y)
	var x := clampf(c.x - w / 2, 0, STAGE.x - w)
	var y := clampf(c.y - h / 2, 0, STAGE.y - h)
	return Rect2(x, y, w, h)

func _make_overlay() -> void:
	var font: Font = load("res://fonts/ShipporiMinchoB1-Bold.woff2")
	over = SubViewport.new()
	over.size = OUT_SIZE
	over.transparent_bg = true
	over.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(over)
	var top := Control.new()
	top.size = Vector2(OUT_SIZE)
	over.add_child(top)
	card_back = ColorRect.new()
	card_back.color = Color("#0d0814")
	card_back.size = Vector2(OUT_SIZE)
	card_back.modulate.a = 0
	top.add_child(card_back)
	card_label = Label.new()
	card_label.size = Vector2(OUT_SIZE)
	card_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	card_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	card_label.add_theme_font_override("font", font)
	card_label.add_theme_font_size_override("font_size", 76)
	card_label.add_theme_constant_override("line_spacing", 22)
	card_label.add_theme_color_override("font_color", Color("#f3dca0"))
	card_back.add_child(card_label)
	cap_box = PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.05, 0.02, 0.09, 0.78)
	sb.border_color = Color("#d6b26a")
	sb.border_width_top = 2
	sb.border_width_bottom = 2
	sb.content_margin_left = 60
	sb.content_margin_right = 60
	sb.content_margin_top = 18
	sb.content_margin_bottom = 22
	cap_box.add_theme_stylebox_override("panel", sb)
	cap_box.modulate.a = 0
	top.add_child(cap_box)
	cap_label = Label.new()
	cap_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cap_label.add_theme_font_override("font", font)
	cap_label.add_theme_font_size_override("font_size", 54)
	cap_label.add_theme_constant_override("line_spacing", 8)
	cap_label.add_theme_color_override("font_color", Color.WHITE)
	cap_label.add_theme_color_override("font_outline_color", Color.BLACK)
	cap_label.add_theme_constant_override("outline_size", 10)
	cap_box.add_child(cap_label)

func _fade(node: CanvasItem, to: float) -> void:
	var tw := create_tween()
	tw.tween_property(node, "modulate:a", to, FADE)

func _set_caption(text: String) -> void:
	if text == "":
		_fade(cap_box, 0)
		return
	cap_label.text = text.replace("／", "\n")
	await process_frame
	cap_box.reset_size()
	cap_box.position = Vector2((OUT_SIZE.x - cap_box.size.x) / 2, OUT_SIZE.y - cap_box.size.y - 70)
	_fade(cap_box, 1)

func run_token(tok: String) -> void:
	var p := tok.split(":")
	var head := p[0]
	var arg := p[1] if p.size() > 1 else ""
	match head:
		"clip":
			last_token = tok
			clip_name = arg
			rec_dir = "%s/.clip_%s" % [out_dir, arg]
			DirAccess.make_dir_recursive_absolute(rec_dir)
			rec_count = 0
		"clip_end":
			last_token = tok
			print("クリップ ", clip_name, " ", rec_count)
			rec_dir = ""
		"cam":
			last_token = tok
			cam = fit169(rect_of(arg)) if arg != "" else Rect2(Vector2.ZERO, STAGE)
			cam_t = 1.0
		"pan":
			last_token = tok
			cam_from = cam
			cam_to = fit169(rect_of(arg)) if arg != "" else Rect2(Vector2.ZERO, STAGE)
			cam_len = maxf(0.05, float(p[2]) if p.size() > 2 else 2.0)
			cam_t = 0.0
		"caption":
			last_token = tok
			await _set_caption(tok.substr(8))
		"card":
			last_token = tok
			card_label.text = tok.substr(5).replace("／", "\n")
			_fade(card_back, 1)
		"card_off":
			last_token = tok
			_fade(card_back, 0)
		"talk_line":
			last_token = tok
			if game().talk_view != null:
				var tv = game().talk_view
				tv.index = clampi(int(arg), 0, tv.lines.size() - 1)
				tv._show()
		_:
			await super(tok)

func _cam_tick(delta: float) -> void:
	if cam_t >= 1.0:
		return
	cam_t = minf(1.0, cam_t + delta / cam_len)
	var k := smoothstep(0.0, 1.0, cam_t)
	cam = Rect2(cam_from.position.lerp(cam_to.position, k), cam_from.size.lerp(cam_to.size, k))

# 録画のあいだは、1コマごとに写す（時間は --fixed-fps で決まる）
func _rec_tick() -> void:
	_cam_tick(1.0 / 30.0)
	if rec_dir == "" or over == null:
		return
	var img := root.get_texture().get_image()
	var k := float(img.get_width()) / STAGE.x
	var r := Rect2i(int(cam.position.x * k), int(cam.position.y * k), int(cam.size.x * k), int(cam.size.y * k))
	if r.size != Vector2i(img.get_width(), img.get_height()):
		img = img.get_region(r)
	if img.get_size() != OUT_SIZE:
		img.resize(OUT_SIZE.x, OUT_SIZE.y, Image.INTERPOLATE_BILINEAR)
	if cap_box.modulate.a > 0.01 or card_back.modulate.a > 0.01:
		var top := over.get_texture().get_image()
		img.convert(Image.FORMAT_RGBA8)
		top.convert(Image.FORMAT_RGBA8)
		img.blend_rect(top, Rect2i(Vector2i.ZERO, OUT_SIZE), Vector2i.ZERO)
	img.save_jpg("%s/%05d.jpg" % [rec_dir, rec_count], 0.93)
	rec_count += 1

func _initialize() -> void:
	_make_overlay()
