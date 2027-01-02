extends SceneTree
# 説明書（docs/manual/）の絵を、決まった操作から撮る。人が手で撮らない。
#   godot/tools/doc_shots.sh            ← ふつうはこれを流す（Godot を入れ、撮り、絵を軽くする）
#   godot --path godot --resolution 1920x1080 --script res://tools/doc_shot.gd -- <screens.tsv> <marks.tsv> <絵のフォルダー> [--sheet <コマ>]
# screens.tsv：1行＝「操作をしてから1枚撮る」。上から順に、ひとつながりのプレイで流す（前の行の続きから）。
#   列：ファイル名（空なら撮らずに操作だけ）・操作（空白で区切った下の言葉）・待つコマ・切り抜き（x,y,w,h。空なら全体）・倍率
#   座標はすべて 1280×720 の舞台の上の値。倍率は舞台の1ピクセルを何ピクセルにするか（1920×1080で撮るので 1.5 まで細かい）。
# marks.tsv：ファイル名・番号・x・y・w・h（舞台の座標）。撮るときに赤い枠と番号を描いてから写す。「-」なら使わない。
# PV（宣伝の動画）の録画は、これを広げた pv_shot.gd が使う（godot/tools/pv.sh）。
# --sheet N：撮る場面をさがすためのモード。N コマごとに小さく撮って、16枚ずつ一覧（sheet_01.png …）にする。
#   左上の「#番号 さいごの操作」で、どの操作のあとかが分かる。
# セーブは MemoryStorage に書くので、本物のセーブはさわらない。
const G = preload("res://scripts/core/game_core.gd")
const Core = preload("res://scripts/core/company_core.gd")
const Storage = preload("res://scripts/core/company_storage.gd")
const STAGE := Vector2(1280, 720)
const RED := Color("#e0202a")

var app
var out_dir := ""
var marks := {}  # ファイル名 → [[番号, Rect2], …]
var sheet_every := 0
var sheet_count := 0
var sheet_frame := 0
var sheet_img: Image = null
var sheet_index := 0
var sheet_label: Label = null
var sheet_log: PackedStringArray = []
var last_token := "（初め）"
var rec_dir := ""  # 動きを撮っている間だけ（GIF のコマを出すフォルダー）
var rec_next := 0  # 次のコマを撮る時刻（ミリ秒。1秒に REC_FPS コマ）
var rec_crop := Rect2()
var rec_scale := 1.0
var rec_count := 0
var press_label: Label = null  # GIF の隅に描く「いま押しているボタン」
var press_until := 0  # 札を消す時刻（押した瞬間だけ見せる）
const REC_FPS := 10
const PRESS_MS := 1500
var failed := false

func game():
	return app.screen

func d0() -> Dictionary:
	return G.state.dungeons[0]

func frames(n: int) -> void:
	for i in n:
		await process_frame

func fail(msg: String) -> void:
	push_error("doc_shot: " + msg)
	failed = true

func read_tsv(path: String) -> Array:
	var rows := []
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		fail("ひらけません: " + path)
		return rows
	var first := true
	while not f.eof_reached():
		var line := f.get_line()
		if line.strip_edges() == "" or line.begins_with("#"):
			continue
		if first:  # 1行目は見出し
			first = false
			continue
		rows.append(line.split("\t"))
	return rows

func col(row: PackedStringArray, i: int) -> String:
	return row[i].strip_edges() if row.size() > i else ""

func rect_of(s: String) -> Rect2:
	var p := s.split(",")
	if p.size() != 4:
		return Rect2(Vector2.ZERO, STAGE)
	return Rect2(float(p[0]), float(p[1]), float(p[2]), float(p[3]))

# ---- 操作 ----

func close_first_patrol() -> void:
	if game().report_wait and game().overlay != null:
		game().skip_tour()

func close_talks() -> void:
	if game().legend != null:
		game().legend.closed.emit()
	for n in 16:
		var g = game()
		if g.talk_view == null:
			return
		var id: String = g.talk_id
		g.talk_view.closed.emit()
		if g.first_try != null:
			g.first_try.closed.emit()
		if g.map_open != null:
			g.map_open.finish()
		await process_frame
		if id in ["chestDeep", "candle"] and g.overlay != null:  # 会話のあとに開く「中を作る」はとじて、次の写真へ
			g.overlay.closed.emit()
			await process_frame

func build_near_city() -> void:
	var city: Dictionary = G.state.map.cities[0]
	for r in range(40, 200, 10):
		for a in 16:
			var p := Vector2(city.x, city.y) + Vector2.from_angle(a * TAU / 16) * r
			if G.isLand({"x": p.x, "y": p.y}) and G.cityAccess(p.x, p.y) != null:
				game()._on_build_point(p)
				if G.state.dungeons.size():
					return
	fail("ダンジョンを建てる場所が見つかりません")

func scroll_detail(y: int) -> void:
	await process_frame
	for c in game().detail.get_children():
		if c is ScrollContainer:
			c.scroll_vertical = y

func run_token(tok: String) -> void:
	last_token = tok
	var p := tok.split(":")
	var head := p[0]
	var arg := p[1] if p.size() > 1 else ""
	match head:
		"wait":  # コマを待つ
			await frames(int(arg))
		"sec":  # 秒を待つ
			await create_timer(float(arg)).timeout
		"title_leave":  # タイトルの「はじめる」（コウモリ）→ セーブえらび
			app.screen.leave()
			app.screen.leave()
		"newgame_first":  # 種 arg の新しいゲームを、ふつうの始まり（ミルカの見つけた洞くつ）で始める
			await run_token("newgame:" + arg)
			G.giveFirstStore = true
		"pick_site":  # 1つめのダンジョンの場所：いちばん客が来そうな、光る所を押す
			var q: Dictionary = G.firstSites()[0].pos
			game()._on_build_point(Vector2(q.x, q.y))
		"lesson_done":  # 1つめのダンジョンを、ミルカにまかせて掘り、ボスの部屋を置く
			var le = game().overlay
			le._lesson_auto()
			for k in 2:  # 「なぜ 宝箱が」→ ボスの話
				le.talk.get_child(0).closed.emit()
				await process_frame
			le._pick("boss")
			le._stroke_start(); le._paint(9 * Core.GRID_W + 14, false); le._stroke_end()
			le.talk.get_child(0).closed.emit()
			await process_frame
		"lesson_talk_done":  # 掘る前の説明をとじる
			game().overlay.talk.get_child(0).closed.emit()
		"report_open":  # はじめの2か月に自動で出る巡回をとじて、月末の報告を開く
			close_first_patrol()
		"month_patrol":  # 1か月進めて、自動で出る巡回を見せたまま
			game()._on_month()
		"newgame":  # セーブ1に、種 arg の新しいゲームを始めて、地図ができるまで待つ（種を決めると毎回同じ地図・同じ結果）
			G.giveFirstStore = false  # 自分で建てる流れを写す（1店目が もうある形は newgame_first）
			G.storage = Storage.MemoryStorage.new()  # 2回目の newgame でも、続きでなく新しいゲームにする（遊ぶ人のセーブには さわらない）
			G.chooseSlot(1, int(arg))
			app.show_game()
			var t0 := Time.get_ticks_msec()
			while not game().map.map_ready and Time.get_ticks_msec() - t0 < 60000:
				await process_frame
		"legend_line":  # はじまりの語りの、arg 番目の文を出しきる
			game().legend.index = int(arg)
			game().legend._show()
			game().legend.finish()
		"legend_done":  # はじまりの語りを読みおえる（すぐあとに、はじまりの物語が出る）
			game().legend.closed.emit()
		"talk_finish":  # 出ている会話の行を、全部出しきる
			if game().talk_view != null:
				game().talk_view._text.finish()
		"talk_next":  # 会話を次の行へ
			if game().talk_view != null:
				var tv = game().talk_view
				tv.index = mini(tv.index + 1, tv.lines.size() - 1)
				tv._show()
				tv._text.finish()
		"talk_line":  # 会話の arg 番目の行を出す
			game().talk_view.index = int(arg)
			game().talk_view._show()
		"talks_story":  # いま出ている会話を1つだけ閉じる
			game().talk_view.closed.emit()
			if game().first_try != null:
				game().first_try.closed.emit()
			if game().map_open != null:
				game().map_open.finish()
		"talks":  # 出ている会話をみんな閉じる
			await close_talks()
		"guide":  # 下の「つぎにやること」のボタン
			game()._on_guide()
		"arm":  # 建設の「場所をえらぶ」
			game()._arm_build()
		"build":  # 最初の街の近くに建てる
			build_near_city()
		"path_choice":  # 道えらびの小窓（arg は slime・goblin・witch）
			game()._close_view()
			game().open_path_choice(arg)
		"rooms":  # 中を作る画面をひらく
			for t in ["stockMonster", "stockChest"]:  # 仕入れの説明は、写真に かぶせない
				if not G.state.talksSeen.has(t):
					G.state.talksSeen.append(t)
			game().open_rooms(d0())
		"part":  # パーツを持つ
			game().overlay._pick(arg)
		"dig":  # 入口から右へ arg マス掘る（入口は9行目の左はし）
			var ed = game().overlay
			ed._pick("entrance")
			ed._stroke_start(); ed._paint(9 * Core.GRID_W, false); ed._stroke_end()
			ed._pick("path")
			ed._stroke_start()
			for x in range(1, int(arg) + 1):
				ed._paint(9 * Core.GRID_W + x, false)
				await frames(2)
			ed._stroke_end()
		"guarded":  # ボスのうしろに1マス掘って、宝箱を置く（気づいた所の札を見せるため。「元にもどす」2回でもどる）
			var ed2 = game().overlay
			for part in ["path", "treasure"]:
				ed2._pick(part)
				ed2._stroke_start()
				ed2._paint(9 * Core.GRID_W + 15, false)
				ed2._stroke_end()
		"fork", "lost":  # 分かれ道の見本の形にする（左に宝、右に魔物の巣、上にボス。lost は入口を遠くして、帰りに迷う形）。いちばん最後の写真だけに使う
			var g: Array = Core.emptyRooms()
			for corner in [[2, 10], [9, 10], [16, 10], [9, 2]]:
				for k in 9:
					g[(corner[1] + k / 3) * Core.GRID_W + corner[0] + k % 3] = "path"
			for x in [5, 6, 7, 8, 12, 13, 14, 15]:
				g[11 * Core.GRID_W + x] = "path"
			for y in range(5, 10):
				g[y * Core.GRID_W + 10] = "path"
			var put := {[10, 13]: "entrance", [3, 11]: "treasure", [17, 11]: "lair", [10, 3]: "boss", [9, 3]: "torch"}
			if tok == "lost":
				put.erase([10, 13])
				for at in range(13, 19):
					put[[10, at]] = "path"
				for at in range(4, 10):
					put[[at, 18]] = "path"
				put[[3, 18]] = "entrance"
			for at in put:
				g[at[1] * Core.GRID_W + at[0]] = put[at]
			d0().rooms = g
			d0().rocks = []
			game().overlay._refresh()
		"undo":
			game().overlay._undo()
		"sample":  # おてほん（simple・bypass）
			game().overlay._command(arg)
		"trial":  # シミュレーション
			game().overlay._trial()
		"trial_mode":  # シミュレーションの 3D ⇔ 2D
			game().overlay.sim_view._toggle_mode()
		"trial_time":
			game().overlay.sim_view.time = float(arg)
		"trial_stop":  # シミュレーションを終わらせて、気づいた所の札を出す
			game().overlay.sim_view.closed.emit()
		"issue":  # 右の課題の札を押す
			if game().overlay.issues.size() > int(arg):
				game().overlay._issue_clicked(int(arg))
		"lens":  # 色分け（comfort・flow）
			game().overlay._toggle_lens(arg)
		"close":  # 中を作る・巡回観察をとじる
			game().overlay.closed.emit()
		"select":  # 1つめの店をえらんで詳細を出す
			G.state.selected = {"type": "dungeon", "id": d0().id}
			game().refresh()
		"unselect":
			G.state.selected = null
			game().refresh(false)
		"scroll":  # 店の詳細をスクロール
			await scroll_detail(int(arg))
		"stock":  # 魔物（スライム5）と宝箱（銀貨2）を用意する
			G.buyMonsters("slime:lv1", 5)
			G.deployMonsters(d0(), "slime:lv1", 5)
			G.placeTreasure(d0(), "coins", 2)
			game().refresh()
		"open_shop":  # 公開する
			G.openDungeon(d0())
			game().refresh()
		"month":  # １か月進める
			game()._on_month()
			close_first_patrol()
		"settle":  # 月末の精算をおわらせる
			if G.state.settlement != null:
				G.finishSettlement()
				game().refresh()
		"refill":  # 宝箱をたす
			for dd in G.state.dungeons:
				if Core.chestGoods(dd) < 2:
					G.placeTreasure(dd, "coins", 2)
		"event_pick":  # できごとの1つめをえらぶ
			if G.state.get("eventOpen", false):
				G.resolveStoryEvent(0)
				game().refresh()
		"patrol":  # 来月の予想を巡回観察で見る
			game().open_patrol(d0(), G.forecastMonth(d0()), "予想")
		"patrol_time":
			game().overlay.time = float(arg)
		"patrol_mode":  # 3D ⇔ 2D
			game().overlay._toggle_mode()
		"cmd":  # 下のコマンド（research・log・market・sns・score …）
			game()._on_command(arg)
		"modal_close":
			game()._close_modal()
		"drawer_close":
			game()._open_drawer("")
		"money":  # 写真のために魔貨と素材をふやす
			G.state.maka += int(arg)
			G.state.material += int(arg) / 3
			game().refresh(false)
		"view":  # 大きな小窓（admin・depts・workshop・books）。admin は view:admin:people のようにページも
			game().open_view(arg, p[2] if p.size() > 2 else null)
		"tab":  # 小窓のページ
			game().view.tab = arg
			game().view.rebuild()
		"view_close":
			if game().view != null:
				game().view.closed.emit()
		"seen":  # 会話を見たことにする（写真のじゃまにならないように）
			if not G.state.talksSeen.has(arg):
				G.state.talksSeen.append(arg)
		"menu":
			game()._toggle_menu()
		"press":  # 隅に「押した：arg」を1.5秒だけ出す（GIF 用。その瞬間に押したボタンを見せる）
			press_label.text = "押した：" + arg
			press_label.visible = true
			press_until = Time.get_ticks_msec() + PRESS_MS
		"rec":  # 動きを撮りはじめる rec:<名前.gif>:<x,y,w,h>:<倍率>（1秒に10コマ）
			rec_dir = "%s/.rec_%s" % [out_dir, arg.get_basename()]
			DirAccess.make_dir_recursive_absolute(rec_dir)
			rec_crop = rect_of(p[2] if p.size() > 2 else "")
			rec_scale = float(p[3]) if p.size() > 3 else 1.0
			rec_next = 0
			rec_count = 0
		"rec_stop":
			print("撮った ", rec_dir.get_file().trim_prefix(".rec_"), ".gif のコマ ", rec_count)
			rec_dir = ""
		_:
			fail("知らない操作: " + tok)

# ---- 写す ----

func draw_marks(name: String) -> CanvasLayer:
	if not marks.has(name):
		return null
	var layer := CanvasLayer.new()
	layer.layer = 120
	root.add_child(layer)
	for m in marks[name]:
		var r: Rect2 = m[1]
		var box := Panel.new()
		box.position = r.position
		box.size = r.size
		box.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0, 0, 0, 0)
		sb.border_color = RED
		sb.set_border_width_all(3)
		sb.set_corner_radius_all(4)
		box.add_theme_stylebox_override("panel", sb)
		layer.add_child(box)
		var tag := Label.new()
		tag.text = str(m[0])
		tag.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		tag.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		tag.size = Vector2(26, 26)
		tag.position = r.position + Vector2(-9, -9)
		tag.add_theme_font_size_override("font_size", 17)
		tag.add_theme_color_override("font_color", Color.WHITE)
		var tb := StyleBoxFlat.new()
		tb.bg_color = RED
		tb.set_corner_radius_all(13)
		tag.add_theme_stylebox_override("normal", tb)
		layer.add_child(tag)
	return layer

func grab(crop: Rect2, scale: float) -> Image:
	var img := root.get_texture().get_image()
	var k := float(img.get_width()) / STAGE.x
	var r := Rect2i(int(crop.position.x * k), int(crop.position.y * k), int(crop.size.x * k), int(crop.size.y * k))
	img = img.get_region(r)
	img.resize(int(crop.size.x * scale), int(crop.size.y * scale), Image.INTERPOLATE_LANCZOS)
	return img

func take(name: String, crop: Rect2, scale: float) -> void:
	var layer := draw_marks(name)
	await frames(3)
	var img := grab(crop, scale)
	if layer != null:
		layer.queue_free()
	img.save_png("%s/%s" % [out_dir, name])
	print("撮った ", name)

# 「押した」の札は、撮っている範囲の左下の隅に置く
func _place_press() -> void:
	if press_label.visible and Time.get_ticks_msec() > press_until:
		press_label.visible = false
	if press_label.visible:
		var area := rec_crop if rec_dir != "" else Rect2(Vector2.ZERO, STAGE)
		press_label.position = area.position + Vector2(8, area.size.y - press_label.size.y - 8)

func _rec_tick() -> void:
	if rec_dir == "":
		return
	var now := Time.get_ticks_msec()
	if now < rec_next:
		return
	rec_next = maxi(rec_next + 1000 / REC_FPS, now)
	grab(rec_crop, rec_scale).save_png("%s/%04d.png" % [rec_dir, rec_count])
	rec_count += 1

# 一覧のモード：N コマごとに小さく撮って、16枚ずつ1枚にならべる
func _sheet_tick() -> void:
	if sheet_label == null:
		return
	sheet_frame += 1
	sheet_label.text = "#%d %s" % [sheet_count, last_token]
	if sheet_frame % sheet_every != 0:
		return
	var img := root.get_texture().get_image()
	img.resize(320, 180, Image.INTERPOLATE_BILINEAR)
	if sheet_img == null:
		sheet_img = Image.create(1280, 720, false, img.get_format())
	var cell := sheet_count % 16
	sheet_img.blit_rect(img, Rect2i(0, 0, 320, 180), Vector2i((cell % 4) * 320, (cell / 4) * 180))
	sheet_log.append("#%d  一覧%02d の %d 枚目  %s" % [sheet_count, sheet_index + 1, cell + 1, last_token])
	sheet_count += 1
	if cell == 15:
		flush_sheet()

func flush_sheet() -> void:
	if sheet_img == null:
		return
	sheet_index += 1
	sheet_img.save_png("%s/sheet_%02d.png" % [out_dir, sheet_index])
	sheet_img = null

func _init() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() < 3:
		push_error("使い方: -- <screens.tsv> <marks.tsv> <絵のフォルダー> [--sheet <コマ>]")
		quit(1)
		return
	out_dir = args[2]
	DirAccess.make_dir_recursive_absolute(out_dir)
	if args.size() >= 5 and args[3] == "--sheet":
		sheet_every = maxi(1, int(args[4]))
	for m in (read_tsv(args[1]) if args[1] != "-" else []):  # 「-」なら赤い枠は描かない（PV の録画で使う）
		var name := col(m, 0)
		if not marks.has(name):
			marks[name] = []
		marks[name].append([col(m, 1), Rect2(float(col(m, 2)), float(col(m, 3)), float(col(m, 4)), float(col(m, 5)))])
	var rows := read_tsv(args[0])
	OS.low_processor_usage_mode = false  # 動きを撮るので、毎コマ描く（ゲームは変わった所だけ描く設定）
	G.storage = Storage.MemoryStorage.new()
	app = load("res://scenes/main.tscn").instantiate()
	root.add_child(app)
	var plyr := CanvasLayer.new()
	plyr.layer = 122
	root.add_child(plyr)
	press_label = Label.new()
	press_label.visible = false
	press_label.add_theme_font_size_override("font_size", 20)
	press_label.add_theme_color_override("font_color", Color.WHITE)
	var pb := StyleBoxFlat.new()
	pb.bg_color = Color(0.85, 0.1, 0.15, 0.92)
	pb.set_corner_radius_all(6)
	pb.content_margin_left = 10
	pb.content_margin_right = 10
	pb.content_margin_top = 4
	pb.content_margin_bottom = 4
	press_label.add_theme_stylebox_override("normal", pb)
	plyr.add_child(press_label)
	process_frame.connect(_place_press)
	process_frame.connect(_rec_tick)
	if sheet_every > 0:
		var layer := CanvasLayer.new()
		layer.layer = 121
		root.add_child(layer)
		sheet_label = Label.new()
		sheet_label.position = Vector2(4, 4)
		sheet_label.add_theme_font_size_override("font_size", 40)
		sheet_label.add_theme_color_override("font_color", Color.YELLOW)
		sheet_label.add_theme_color_override("font_outline_color", Color.BLACK)
		sheet_label.add_theme_constant_override("outline_size", 8)
		layer.add_child(sheet_label)
		process_frame.connect(_sheet_tick)
	await frames(20)
	for row in rows:
		var name := col(row, 0)
		for tok in col(row, 1).split(" ", false):
			await run_token(tok)
			await process_frame
		var wait := int(col(row, 2)) if col(row, 2) != "" else 8
		await frames(wait)
		if name != "" and sheet_every == 0:
			var sc := float(col(row, 4)) if col(row, 4) != "" else 1.0
			await take(name, rect_of(col(row, 3)), sc)
		if failed:
			break
	if sheet_every > 0:
		flush_sheet()
		var f := FileAccess.open(out_dir + "/sheet.txt", FileAccess.WRITE)
		f.store_string("\n".join(sheet_log) + "\n")
	quit(1 if failed else 0)
