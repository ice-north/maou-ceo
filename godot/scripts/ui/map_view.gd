extends Control
# 世界地図（game.js の renderMap の書き写し）。ななめ上から見下ろす形：地面は縦を TILT 倍につぶし、
# 山・木・街・施設は足もとの位置に立てて、奥から手前の順に描く。保存する座標は真上から見た世界座標のまま。
# 押す・ドラッグで動かす・ホイールで拡大縮小。押した所は picked（施設）か clicked_point（建設の場所）で知らせる。

signal picked(kind: String, id: String)
signal clicked_point(point: Vector2)
signal hovered_point(point, screen: Vector2)

const G = preload("res://scripts/core/game_core.gd")
const Core = preload("res://scripts/core/company_core.gd")
const WG = preload("res://scripts/core/world_gen.gd")
const M = preload("res://scripts/core/js_math.gd")
const UI = preload("res://scripts/ui/ui.gd")
const PS = preload("res://scripts/pixel_sprites.gd")
const Motion = preload("res://scripts/ui/motion.gd")

const TILT := 0.62
const CLIFF := 12.0
const STEP := 8
const SEA_OUTSIDE := Color8(16, 40, 60)

var cloud_tex: Texture2D
var cloud_fade := 0.0   # 外の土地が開いたとき、雲がうすれて消えるまで（1→0）
var shown_open = null   # 前に描いたときに外の土地が開いていたか（開いた瞬間を知るため）
var cache_map = null
var sea_tex: Texture2D
var land_tex: Texture2D
var land_tris: Array = []  # [points, uvs]（陸ごとに三角形に分けた頂点）
var cliff_polys: Array = []
var rivers: Array = []
var roads: Array = []
var life := {}
var sea_fx: Control   # うずしおと船だけを毎フレーム描き直す薄い層（地図ぜんぶは描き直さない）
var site_fx: Control  # 建てる場所の印（1つめの光る3か所・カーソルの印）。マウスを動かしても、地図は描き直さない
var open_fx: Control  # 開店の看板（名札より手前）
var top_fx: Control   # 名札と画面のふちの影（船や歩く人より手前）。地図を描き直すときだけ描く
var anim_t := 0.0
var population: Array = []
var population_key := ""
var art := {}
var dragging := false
var drag_from := Vector2.ZERO
var view_from := Vector2.ZERO
var moved := false
var hover_world = null

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	add_to_group("pad_points")
	mouse_exited.connect(func(): hovered_point.emit(null, Vector2.ZERO))  # 地図の外へ出たら、ふきだしを消す
	clip_contents = true
	texture_filter = UI.SMOOTH  # 小さく縮めてもカクカクしない（絵の .import の mipmaps/generate=true と組）
	site_fx = SiteFx.new()
	site_fx.map = self
	site_fx.mouse_filter = Control.MOUSE_FILTER_IGNORE
	site_fx.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(site_fx)
	sea_fx = SeaFx.new()
	sea_fx.map = self
	sea_fx.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sea_fx.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(sea_fx)
	top_fx = TopFx.new()
	top_fx.map = self
	top_fx.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_fx.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(top_fx)
	open_fx = OpenFx.new()
	open_fx.map = self
	open_fx.mouse_filter = Control.MOUSE_FILTER_IGNORE
	open_fx.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(open_fx)
	for n in ["map_mountain1", "map_mountain2", "map_mountain3", "map_tree1", "map_tree2", "map_tree3", "map_town", "map_capital", "map_cave", "map_tower", "map_ruin_dungeon", "map_ruin", "map_mine", "map_ore", "map_mana", "map_serpent", "map_compass"]:
		art[n] = UI.tex(n)
	# あとから足した絵（町の種類・ゾルガのねぐら・育ったダンジョン）。まだない絵は、いつもの絵で出す
	for n in ["map_maou", "map_farm", "map_pharmacy", "map_zolga", "map_town_port", "map_town_mine", "map_town_magic", "map_town_temple", "map_cave2", "map_cave3", "map_tower2", "map_tower3", "map_ruin_dungeon2", "map_ruin_dungeon3"]:
		if ResourceLoader.exists("res://art/%s.png" % n):
			art[n] = UI.tex(n)

const DUNGEON_ART := {"cave": "map_cave", "tower": "map_tower", "ruin": "map_ruin_dungeon", "castle": "map_maou"}

const OLD_ART := ["map_town", "map_capital", "map_cave", "map_tower", "map_ruin_dungeon"]  # 暗い絵なので、明るくして出す
const NEW_TINT := Color(1.12, 1.1, 1.06)

# 街と店のまわりは、木と山をどける（うもれて見えなくならないように。見た目だけ）
const CLEAR_BACK := 40.0
const CLEAR_SIDE := 44.0
const CLEAR_FRONT := 22.0
func _crowded(m: Dictionary) -> bool:
	for list in [G.state.map.cities, G.state.dungeons]:
		for p in list:
			var dy: float = (m.y - p.y) * TILT
			if absf(m.x - p.x) < CLEAR_SIDE and dy > -CLEAR_BACK * 0.4 and dy < CLEAR_FRONT:
				return true
	return false

# 街と店の後ろの、うすい明かり（まわりの景色から うき立たせる）
static var _halo: GradientTexture2D
func _landmark_glow(at: Vector2, r: float) -> void:
	if _halo == null:
		var gr := Gradient.new()
		gr.offsets = PackedFloat32Array([0.0, 0.45, 1.0])
		gr.colors = PackedColorArray([Color(1, 0.93, 0.72, 0.62), Color(1, 0.9, 0.65, 0.3), Color(1, 0.88, 0.6, 0)])
		_halo = GradientTexture2D.new()
		_halo.gradient = gr
		_halo.fill = GradientTexture2D.FILL_RADIAL
		_halo.fill_from = Vector2(0.5, 0.5)
		_halo.fill_to = Vector2(1, 0.5)
		_halo.width = 128
		_halo.height = 128
	draw_texture_rect(_halo, Rect2(at.x - r * 1.25, at.y - r * 1.25, r * 2.5, r * 1.9), false)

# 山・木・湿地を、奥から手前の順に並べておく。千こ近くあるので、店の数か場所が変わったときだけ作り直す
var marks: Array = []   # [奥ゆき, 絵, 描く四角]
var swamps: Array = []  # 湿地のしるしの場所
var _marks_map = null
var _marks_key := ""
func _sort_marks() -> void:
	var key := str(G.state.dungeons.map(func(d): return [d.x, d.y]))
	if is_same(_marks_map, G.state.map) and _marks_key == key:
		return
	_marks_map = G.state.map
	_marks_key = key
	marks = []
	swamps = []
	for m in G.state.map.terrainMarks:
		var g := screen_y(m.y)
		if m.terrain == "swamp":
			swamps.append(Vector2(m.x, g))
		if (m.terrain != "mountain" and m.terrain != "forest") or _crowded(m):
			continue
		var s: float = m.scale
		var high: bool = m.terrain == "mountain"
		var t: Texture2D = art[_mountain_art(m) if high else _tree_art(m)]
		marks.append([float(m.y), t, _sprite_rect(t, m.x, g + 3 * s, 36 * s, 36 * s) if high else _sprite_rect(t, m.x, g + 1, 28 * s, 28 * s)])
	marks.sort_custom(func(a, b): return a[0] < b[0])

const TOWN_HOUSES := [Vector2(-54, 8), Vector2(54, 10), Vector2(-26, 27), Vector2(30, 28)]  # 家のならぶ所（奥から手前）
# 町の絵：種類ごとの絵があれば それ、なければ いつもの町
func cityArt(city: Dictionary) -> String:
	if Core.truthy(city.get("capital")):
		return "map_capital"
	var n := "map_town_" + G.cityKind(city)
	return n if art.has(n) else "map_town"

# ダンジョンの絵：広げるか、下の階を掘ると りっぱになる（見た目だけ。大きさと階の数の、多いほう。3段階）
func dungeonArt(d: Dictionary) -> String:
	var base: String = DUNGEON_ART[d.kind]
	for stage in range(mini(3, maxi(int(d.size), Core.floorsOf(d))), 1, -1):
		if art.has(base + str(stage)):
			return base + str(stage)
	return base

class SeaFx extends Control:
	var map
	func _process(delta: float) -> void:
		map._sea_tick(delta)
	func _draw() -> void:
		map._draw_sea_fx()

class SiteFx extends Control:
	var map
	func _draw() -> void:
		map._draw_site_fx(self)

class OpenFx extends Control:
	var map
	func _draw() -> void:
		if map.map_ready and map.openings.size():
			draw_set_transform_matrix(map._view_matrix())
			map._draw_openings(self)

class TopFx extends Control:
	var map
	func _draw() -> void:
		map._draw_top()

# 名札の層：ふちをうすく暗くして（まん中へ目が行く）、その上に名札
static var _vignette: GradientTexture2D
func _draw_top() -> void:
	if G.state.is_empty() or not map_ready:
		return
	if _vignette == null:
		var gr := Gradient.new()
		gr.offsets = PackedFloat32Array([0.0, 0.55, 1.0])
		gr.colors = PackedColorArray([Color(0.06, 0.02, 0.12, 0), Color(0.06, 0.02, 0.12, 0), Color(0.05, 0.02, 0.1, 0.62)])
		_vignette = GradientTexture2D.new()
		_vignette.gradient = gr
		_vignette.fill = GradientTexture2D.FILL_RADIAL
		_vignette.fill_from = Vector2(0.5, 0.5)
		_vignette.fill_to = Vector2(1.08, 0.5)
	top_fx.draw_texture_rect(_vignette, Rect2(Vector2.ZERO, size), false)
	top_fx.draw_set_transform_matrix(_view_matrix())
	if not (G.state.build.armed and G.state.build.type == "dungeon" and G.state.dungeons.is_empty()) and not ruin_picking() and G.nextSites().is_empty():  # はじめの場所・光の柱・廃墟えらびは、候補の印だけを見せる
		_draw_labels(top_fx)
		_draw_buzz_tags(top_fx)

func screen_y(y: float) -> float:
	return y * TILT

# 見せる広さ：外の土地が開くまでは最初の土地だけ、開いたら世界ぜんぶ（世界座標、真上から見た形）
func view_rect() -> Rect2:
	return Rect2(0, 0, G.WORLD_W, G.WORLD_H) if _is_open() else G.homeRect().grow(CLOUD_SEEN)

func _is_open() -> bool:
	return Core.truthy(G.state.map.get("open"))

# 地図は画面いっぱいに描き、上下の帯が重なる。帯にかくれない所（はじめの見え方・拡大のまん中に使う）
var pad_top := 0.0
var pad_bottom := 0.0
var covers: Array = []  # 地図の上にのっているボタンや小窓（画面での位置）
func _seen() -> Rect2:
	return Rect2(0, pad_top, size.x, size.y - pad_top - pad_bottom)

func center() -> Vector2:
	return _seen().get_center()

# 店のくわしい板を開いたとき、その店が板のうしろにかくれないように地図をよせる（セーブする view は動かさない）
var shift := Vector2.ZERO
var _shift_to := Vector2.ZERO
var _shift_tween: Tween
func show_beside(p, right: float) -> void:
	var to := Vector2.ZERO
	if p != null:
		var at := to_screen(Vector2(p.x, screen_y(p.y))) - shift
		var free := Rect2(150, pad_top + 110, right - 430, size.y - pad_top - pad_bottom - 170)
		to = Vector2(clampf(at.x, free.position.x, free.end.x), clampf(at.y, free.position.y, free.end.y)) - at
	if to.is_equal_approx(_shift_to):
		return
	_shift_to = to
	if _shift_tween != null:
		_shift_tween.kill()
	_shift_tween = create_tween()
	_shift_tween.tween_method(func(v: Vector2) -> void: shift = v; queue_redraw(), shift, to, 0.3).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)

# 見せる広さを窓に合わせる倍率と、まん中に置くずれ（SVG の viewBox と同じ）
func fit() -> float:
	var r := view_rect()
	return minf(size.x / r.size.x, _seen().size.y / roundf(r.size.y * TILT + CLIFF + 30))

func fit_offset() -> Vector2:
	var f := fit()
	var r := view_rect()
	var h := roundf(r.size.y * TILT + CLIFF + 30)
	return Vector2((size.x - r.size.x * f) / 2, _seen().position.y + (_seen().size.y - h * f) / 2) - Vector2(r.position.x, r.position.y * TILT) * f + shift

# 地図の上の点（x, ななめの y）→ 画面
func to_screen(p: Vector2) -> Vector2:
	var v: Dictionary = G.state.view
	return fit_offset() + fit() * (Vector2(v.x, v.y) + p * float(v.scale))

func to_map(s: Vector2) -> Vector2:
	var v: Dictionary = G.state.view
	return ((s - fit_offset()) / fit() - Vector2(v.x, v.y)) / float(v.scale)

func world_at(s: Vector2) -> Vector2:
	var m := to_map(s)
	return Vector2(m.x, m.y / TILT)

# ===== 地図ごとに一度だけ作るもの =====
# 海と地面の絵・川・道・海の上のものは地図の種だけで決まる。作るのに時間がかかる（GDScript で 10秒ほど）ので、
# 裏のスレッドで作り、できたら user://map_cache に残して次からはすぐ読む。できるまでは陸を一色で描く。
var map_ready := false
var _thread: Thread = null
const CACHE_VERSION := 11

func _cache_path() -> String:
	return "user://map_cache/map-%d-%d-v%d.bin" % [int(G.state.map.get("seed", G.state.seed)), G.state.map.lands.size(), CACHE_VERSION]

func _prepare() -> void:
	if is_same(cache_map, G.state.map):
		if _thread != null and not _thread.is_alive():
			_finish(_thread.wait_to_finish())
			_thread = null
		return
	if _thread != null:
		_thread.wait_to_finish()
		_thread = null
	cache_map = G.state.map
	map_ready = false
	land_tris = []
	cliff_polys = []
	for land in G.state.map.lands:
		var pts := PackedVector2Array()
		var uvs := PackedVector2Array()
		for p in land:
			pts.append(Vector2(p.x, screen_y(p.y)))
			uvs.append(Vector2(p.x / G.WORLD_W, p.y / G.WORLD_H))
		var idx := Geometry2D.triangulate_polygon(pts)
		land_tris.append([pts, uvs, idx])
		var cliff := PackedVector2Array()
		for p in pts:
			cliff.append(p + Vector2(0, CLIFF))
		cliff_polys.append([cliff, Geometry2D.triangulate_polygon(cliff)])
	var path := _cache_path()
	if FileAccess.file_exists(path):
		var f := FileAccess.open(path, FileAccess.READ)
		var data = f.get_var(false) if f != null else null
		if data is Dictionary and data.get("version") == CACHE_VERSION:
			var sea := Image.new()
			var land := Image.new()
			var cloud := Image.new()
			if sea.load_png_from_buffer(data.sea) == OK and land.load_png_from_buffer(data.land) == OK and cloud.load_png_from_buffer(data.get("cloud", PackedByteArray())) == OK:
				data.sea = sea
				data.land = land
				data.cloud = cloud
				_finish(data, false)
				return
	# スレッドで使う前に、G の覚えておく表（陸の方眼・旅の方眼）をここで作っておく
	G.isLand({"x": 0, "y": 0})
	G.travelGrid()
	_thread = Thread.new()
	_thread.start(_build)
	set_process(true)

# 行を分けて、いくつかのスレッドで同時に計算する（part は「はじめの行・おわりの行」を受けて、その分の結果を返す）。
# 返すのは、上の行からの順にならべた結果
static func _by_rows(rows: int, part: Callable) -> Array:
	var n := clampi(OS.get_processor_count() - 1, 1, 6)
	var threads: Array = []
	for i in range(1, n):
		var th := Thread.new()
		th.start(part.bind(rows * i / n, rows * (i + 1) / n))
		threads.append(th)
	var out: Array = [part.call(0, rows / n)]
	for th in threads:
		out.append(th.wait_to_finish())
	return out

func _build() -> Dictionary:
	var t := Time.get_ticks_msec()
	var shore := _shore_field()
	var seed: int = int(G.state.map.get("seed", G.state.seed))
	var out := {"version": CACHE_VERSION, "sea": _sea_image(shore), "land": _terrain_image(shore.land)}
	out.rivers = WG.rivers(seed, G.WORLD_W, G.WORLD_H, func(p): return G.isLand({"x": p.x, "y": p.y})).map(func(r): return _smooth(r, 2))
	out.roads = _roads()
	out.life = _sea_life(shore)
	out.cloud = _cloud_image(shore)
	out.ms = Time.get_ticks_msec() - t
	return out

func _finish(data: Dictionary, save := true) -> void:
	sea_tex = ImageTexture.create_from_image(data.sea)
	land_tex = ImageTexture.create_from_image(data.land)
	cloud_tex = ImageTexture.create_from_image(data.cloud)
	rivers = data.rivers
	roads = data.roads
	life = data.life
	map_ready = true
	if save:
		print("地図の準備 %dms" % data.get("ms", 0))
		DirAccess.make_dir_recursive_absolute("user://map_cache")
		var f := FileAccess.open(_cache_path(), FileAccess.WRITE)
		if f != null:
			var copy := data.duplicate()
			copy.sea = (data.sea as Image).save_png_to_buffer()
			copy.land = (data.land as Image).save_png_to_buffer()
			copy.cloud = (data.cloud as Image).save_png_to_buffer()
			f.store_var(copy, false)
	set_process(false)
	queue_redraw()

# うずしおと船はゆっくり動くので、1秒に SEA_FPS 回だけ描き直す（毎コマ描き直すと、地図ぜんぶを描き直すことになって重い）。
# 小窓や全画面の画面が地図をかくしている間（fx_paused）は止める
const SEA_FPS := 12.0
const CLOUD_FADE_TIME := 2.0
var fx_paused := false
var _sea_wait := 0.0
func _sea_tick(delta: float) -> void:
	if fx_paused or not is_visible_in_tree():
		return
	if cloud_fade > 0:
		cloud_fade = maxf(0, cloud_fade - delta / CLOUD_FADE_TIME)
		queue_redraw()
	_watch_stores(delta)
	if not Motion.reduced:  # 「動き：すくなめ」：船も冒険者も、その場で止まる
		anim_t += delta
	if (G.firstPicking() or ruin_picking() or G.nextSites().size()) and not Motion.reduced:  # 場所えらびの光は、毎コマなめらかに（海の12コマだと かくかくする）
		site_fx.queue_redraw()
	_sea_wait -= delta
	if _sea_wait > 0:
		return
	_sea_wait = 1.0 / SEA_FPS
	if map_ready and not life.is_empty():
		sea_fx.queue_redraw()
	if _new_store() != null and not Motion.reduced:  # 光る所の明るさが、ゆっくり変わる
		site_fx.queue_redraw()

func _process(_delta: float) -> void:
	if _thread != null and not _thread.is_alive():
		_prepare()
	elif not fx_paused and Engine.get_process_frames() % 15 == 0:
		queue_redraw()  # 「地図を描いています」の点の動き

func _exit_tree() -> void:
	wait_paint()

# 裏で地図を描いている間は G.state を読んでいる。state を入れかえる前に、かならず呼ぶ（呼ばないと落ちる）
func wait_paint() -> void:
	if _thread != null:
		_thread.wait_to_finish()
		_thread = null

func _smooth(points: Array, rounds := 2) -> Array:
	var pts := points
	for n in rounds:
		var out: Array = [pts[0]]
		for i in pts.size() - 1:
			var a: Vector2 = pts[i]
			var b: Vector2 = pts[i + 1]
			out.append(a * 0.75 + b * 0.25)
			out.append(a * 0.25 + b * 0.75)
		out.append(pts[pts.size() - 1])
		pts = out
	return pts

# 方眼（STEP）のマスのまん中が陸か（1が陸）。dy は たてのずらし。
# 何十万回も見るので、陸の方眼の表は はじめに取り出し、海岸のマスだけ くわしく調べる
func _land_mask(cols: int, rows: int, dy: float) -> PackedByteArray:
	var raster: Dictionary = G.landRaster(G.state.map.lands)
	var cell: PackedInt32Array = raster.cell
	var width: int = raster.cols
	var out := PackedByteArray()
	out.resize(cols * rows)
	for r in rows:
		var y := (r + 0.5) * STEP + dy
		if y < 0 or y >= G.WORLD_H:
			continue
		var line := int(y / G.LAND_CELL) * width
		for c in cols:
			var x := (c + 0.5) * STEP
			if x >= G.WORLD_W:
				break
			var v := cell[line + int(x / G.LAND_CELL)]
			if v > 0 or (v < 0 and G.isLand({"x": x, "y": y})):
				out[r * cols + c] = 1
	return out

# 陸までのきょり（海のマスごと。8pxの方眼、chamfer 法）
func _shore_field() -> Dictionary:
	var cols := int(ceil(G.WORLD_W / float(STEP)))
	var rows := int(ceil(G.WORLD_H / float(STEP)))
	var dist := PackedFloat32Array()
	var drop := CLIFF / TILT
	dist.resize(cols * rows)
	var land := _land_mask(cols, rows, 0)
	var below := _land_mask(cols, rows, -drop)
	for i in cols * rows:
		dist[i] = 0.0 if land[i] or below[i] else 1e9
	return {"cols": cols, "rows": rows, "land": land, "dist": _spread(dist, cols, rows, STEP)}

# 0の点からのきょりを、方眼ぜんぶにうめる
func _spread(dist: PackedFloat32Array, cols: int, rows: int, step: float) -> PackedFloat32Array:
	var D := step
	var DD := step * sqrt(2.0)
	# 2回なぞって、となりのマスからのきょりで うめる（4つのとなりを、配列を作らずに直接見る。広い地図でも速いように）
	for pass_i in 2:
		var dr := 1 if pass_i == 0 else -1
		for k in rows:
			var r := k if pass_i == 0 else rows - 1 - k
			var r2 := r - dr
			var row_ok := r2 >= 0 and r2 < rows
			for m in cols:
				var c := m if pass_i == 0 else cols - 1 - m
				var i: int = r * cols + c
				var best := dist[i]
				var c2 := c - dr
				var c3 := c + dr
				if c2 >= 0 and c2 < cols:
					best = minf(best, dist[r * cols + c2] + D)
				if row_ok:
					best = minf(best, dist[r2 * cols + c] + D)
					if c2 >= 0 and c2 < cols:
						best = minf(best, dist[r2 * cols + c2] + DD)
					if c3 >= 0 and c3 < cols:
						best = minf(best, dist[r2 * cols + c3] + DD)
				dist[i] = best
	return dist

func _shore_at(shore: Dictionary, x: float, y: float) -> float:
	var r := clampi(int(floor(y / STEP)), 0, shore.rows - 1)
	var c := clampi(int(floor(x / STEP)), 0, shore.cols - 1)
	return shore.dist[r * shore.cols + c]

func _sea_image(shore: Dictionary) -> Image:
	# 海はなめらかなので、陸の方眼の半分の細かさで作り、絵を引きのばす
	var cols: int = (int(shore.cols) + 1) / 2
	var rows: int = (int(shore.rows) + 1) / 2
	var seed: int = int(G.state.map.get("seed", G.state.seed))
	var img := Image.create(cols, rows, false, Image.FORMAT_RGB8)
	var stops := [[0, Color8(112, 198, 192)], [16, Color8(70, 168, 180)], [48, Color8(44, 128, 160)], [110, Color8(30, 92, 134)], [210, Color8(22, 68, 110)], [340, SEA_OUTSIDE]]
	var draw := func(from: int, to: int) -> Image:
		var strip := Image.create(cols, maxi(1, to - from), false, Image.FORMAT_RGB8)
		for r in range(from, to):
			for c in cols:
				var d: float = shore.dist[mini(r * 2, shore.rows - 1) * shore.cols + mini(c * 2, shore.cols - 1)]
				if d == 0:
					strip.set_pixel(c, r - from, Color8(78, 116, 112))
					continue
				var x := (c + 0.5) * STEP * 2
				var y := (r + 0.5) * STEP * 2
				# 岸から遠い深い海は、いちばん深い色に決まっているので、高さをはからない（外の土地のぶん広いので速くする）
				var depth := 1e9
				if d < 366:
					var floor_e := WG.elevation(x, y, seed, G.WORLD_W, G.WORLD_H)
					depth = maxf(0, d * (1 + maxf(0, -floor_e) * 0.6) + WG.fbm(x / 90, y / 90, seed + 91, 3) * 26)
				var color: Color = stops[stops.size() - 1][1]
				for k in stops.size():
					if stops[k][0] > depth:
						color = stops[0][1] if k == 0 else (stops[k - 1][1] as Color).lerp(stops[k][1], (depth - stops[k - 1][0]) / float(stops[k][0] - stops[k - 1][0]))
						break
				var shimmer := 1 + WG.fbm(x / 26, y / 18, seed + 97, 2) * 0.07
				var edge := clampf(minf(minf(x, y), minf(G.WORLD_W - x, G.WORLD_H - y)) / 140, 0, 1)
				var lit := Color(color.r * shimmer, color.g * shimmer, color.b * shimmer)
				strip.set_pixel(c, r - from, SEA_OUTSIDE.lerp(lit, edge * edge * (3 - 2 * edge)))
		return strip
	var top := 0
	for strip in _by_rows(rows, draw):
		if top < rows:
			img.blit_rect(strip, Rect2i(0, 0, cols, strip.get_height()), Vector2i(0, top))
		top += strip.get_height()
	return img

# 地面の色（平地・森・山・湿地・砂浜）と光の当たり方
func _terrain_image(land: PackedByteArray) -> Image:
	var cols := int(ceil(G.WORLD_W / float(STEP)))
	var rows := int(ceil(G.WORLD_H / float(STEP)))
	var seed: int = int(G.state.map.get("seed", G.state.seed))
	var img := Image.create(cols, rows, false, Image.FORMAT_RGB8)
	# 高さは2マスおきに計算して、あいだは線でつなぐ（陰影と色分けに使うだけなので）
	var W := cols + 2
	var cw := (cols + 4) / 2 + 1
	var ch := (rows + 4) / 2 + 1
	var coarse := PackedFloat32Array()
	var raster: Dictionary = G.landRaster(G.state.map.lands)
	for part in _by_rows(ch, func(from: int, to: int) -> PackedFloat32Array:
		var mask := land  # 外の変数は1つずつ手元に取り出す（スレッドどうしの取り合いで遅くなる）
		var out := PackedFloat32Array()
		out.resize(cw * (to - from))
		for r in range(from, to):
			for c in cw:
				var cx := (c * 2 - 1 + 0.5) * STEP
				var cy := (r * 2 - 1 + 0.5) * STEP
				# 陸から遠い海は色をぬらないので、高さをはからない
				var near_land := false
				var gc := c * 2 - 1
				var gr := r * 2 - 1
				for k in 5:  # まん中と、ななめ4つ（3マス＝24先）
					var lc := gc + (0 if k == 0 else -3 if k % 2 else 3)
					var lr := gr + (0 if k == 0 else -3 if k < 3 else 3)
					if lc >= 0 and lr >= 0 and lc < cols and lr < rows and mask[lr * cols + lc]:
						near_land = true
						break
				out[(r - from) * cw + c] = WG.elevation(cx, cy, seed, G.WORLD_W, G.WORLD_H) if near_land else -0.6
		return out):
		coarse.append_array(part)
	var elev := PackedFloat32Array()
	elev.resize(W * (rows + 2))
	for r in rows + 2:
		for c in W:
			var fx := c / 2.0
			var fy := r / 2.0
			var x0 := mini(int(fx), cw - 2)
			var y0 := mini(int(fy), ch - 2)
			var tx := fx - x0
			var ty := fy - y0
			var top := lerpf(coarse[y0 * cw + x0], coarse[y0 * cw + x0 + 1], tx)
			var bottom := lerpf(coarse[(y0 + 1) * cw + x0], coarse[(y0 + 1) * cw + x0 + 1], tx)
			elev[r * W + c] = lerpf(top, bottom, ty)
	var colors := {"plains": [124, 148, 82], "forest": [58, 96, 60], "mountain": [134, 122, 100], "swamp": [80, 100, 78], "coast": [138, 150, 94]}
	# 地形の色だけ先にぬって、さかいをぼかす（ます目の かくかくを消す）。光と影は そのあとでかける
	var shades := PackedFloat32Array()
	var paint := PackedByteArray()
	for part in _by_rows(rows, func(from: int, to: int) -> Array:
		var mask := land
		var high := elev
		var sea_dist: PackedFloat32Array = raster.dist
		var sea_cols: int = raster.cols
		var tone := PackedFloat32Array()
		tone.resize(cols * (to - from))
		tone.fill(1.0)
		var rgb := PackedByteArray()
		rgb.resize(cols * (to - from) * 3)
		for r in range(from, to):
			for c in cols:
				var x := (c + 0.5) * STEP
				var y := (r + 0.5) * STEP
				var i := (r - from) * cols + c
				var col: Array = [170, 156, 118]
				if mask[r * cols + c]:
					var sea := sea_dist[int(y / G.LAND_CELL) * sea_cols + int(x / G.LAND_CELL)]
					if sea >= 11:
						col = colors.coast if sea < 32 else colors[WG.classify(high[(r + 1) * W + c + 1], x, y, seed)]
					var shade := (high[r * W + c] - high[(r + 2) * W + c + 2]) * 9
					tone[i] = clampf(1 + shade + WG.fbm(x / 40, y / 40, seed + 71, 2) * 0.06, 0.7, 1.3)
				rgb[i * 3] = col[0]
				rgb[i * 3 + 1] = col[1]
				rgb[i * 3 + 2] = col[2]
		return [tone, rgb]):
		shades.append_array(part[0])
		paint.append_array(part[1])
	img = Image.create_from_data(cols, rows, false, Image.FORMAT_RGB8, paint)
	img.resize(cols / 3, rows / 3, Image.INTERPOLATE_BILINEAR)
	img.resize(cols, rows, Image.INTERPOLATE_CUBIC)
	for r in rows:
		for c in cols:
			var k := shades[r * cols + c]
			if k != 1.0:
				var q := img.get_pixel(c, r)
				img.set_pixel(c, r, Color(minf(1, q.r * k), minf(1, q.g * k), minf(1, q.b * k)))
	return img

# 地面のざらざら（くり返しの絵を うすく重ねる。1回だけ作る）
static var _grain: Texture2D
static func grain() -> Texture2D:
	if _grain == null:
		var n := FastNoiseLite.new()
		n.seed = 7
		n.frequency = 0.045
		n.fractal_octaves = 4
		var src := n.get_seamless_image(256, 256)
		var img := Image.create(256, 256, false, Image.FORMAT_RGBA8)
		for y in 256:
			for x in 256:
				var v := src.get_pixel(x, y).r - 0.5
				img.set_pixel(x, y, Color(1, 0.97, 0.8, clampf(v * 0.55, 0, 0.3)) if v > 0 else Color(0.07, 0.1, 0.05, clampf(-v * 0.75, 0, 0.4)))
		_grain = ImageTexture.create_from_image(img)
	return _grain

# 街どうしを結ぶ道：歩きやすい所を通る（山・湿地はさける）。全部の街がつながる最小の道＋近い街どうし
func _roads() -> Array:
	var grid: Dictionary = G.travelGrid()
	var n: int = grid.points.size()
	var step_cost := {"plains": 1.0, "coast": 1.15, "forest": 1.7, "swamp": 3.2, "mountain": 5.0, "sea": 99.0}
	var cost := PackedFloat32Array()
	cost.resize(n)
	for i in n:
		var p = grid.points[i]
		cost[i] = step_cost[G.terrainAt(p.x, p.y)] if grid.land[i] else 99.0
	var nodes: Array = []
	# 外の土地の街どうしの道も先に作っておく（雲の下にあり、開くと見える。海をこえる道はできない）
	for city in G.state.map.cities + G.state.map.outer.cities:
		var s: int = G.attachToGrid(city, grid)
		if s >= 0:
			nodes.append({"city": city, "start": s})
	var trees: Array = []
	for node in nodes:
		trees.append(_search(grid, cost, node.start))
	var pairs: Array = []
	for i in nodes.size():
		for j in range(i + 1, nodes.size()):
			var d: float = trees[i].best[nodes[j].start]
			if d < 1e30:
				pairs.append({"i": i, "j": j, "d": d})
	pairs.sort_custom(func(a, b): return a.d < b.d)
	var group: Array = range(nodes.size())
	var root := func(i: int) -> int:
		while group[i] != i:
			i = group[i]
		return i
	var chosen: Array = []
	for p in pairs:
		var a: int = root.call(p.i)
		var b: int = root.call(p.j)
		if a != b:
			group[a] = b
			chosen.append(p)
		elif p.d < 9:
			chosen.append(p)
	var out: Array = []
	for p in chosen:
		var i: int = p.i
		var j: int = p.j
		var raw: Array = [Vector2(nodes[j].city.x, nodes[j].city.y)]
		var k: int = nodes[j].start
		while k >= 0:
			raw.append(Vector2(grid.points[k].x, grid.points[k].y))
			if k == nodes[i].start:
				break
			k = trees[i].parent[k]
		raw.append(Vector2(nodes[i].city.x, nodes[i].city.y))
		out.append({"main": Core.truthy(nodes[i].city.get("capital")) or Core.truthy(nodes[j].city.get("capital")), "points": _smooth(raw, 3)})
	return out

func _search(grid: Dictionary, cost: PackedFloat32Array, start: int) -> Dictionary:
	var n: int = grid.points.size()
	var best := PackedFloat64Array()  # 32bitだと比べるときの丸めで、同じ所を何度も通りなおして止まらない種があった
	best.resize(n)
	best.fill(1e38)
	var parent := PackedInt32Array()
	parent.resize(n)
	parent.fill(-1)
	best[start] = 0
	var heap: Array = [[0.0, start]]
	while heap.size():
		var top: Array = heap[0]
		var last: Array = heap.pop_back()
		if heap.size():
			heap[0] = last
			var h := 0
			while true:
				var l := h * 2 + 1
				var r := l + 1
				var m := h
				if l < heap.size() and heap[l][0] < heap[m][0]:
					m = l
				if r < heap.size() and heap[r][0] < heap[m][0]:
					m = r
				if m == h:
					break
				var tmp = heap[h]
				heap[h] = heap[m]
				heap[m] = tmp
				h = m
		var d: float = top[0]
		var i: int = top[1]
		if d > best[i]:
			continue
		for j in grid.edges[i]:
			var nd := d + (cost[i] + cost[j]) / 2
			if nd < best[j]:
				best[j] = nd
				parent[j] = i
				heap.append([nd, j])
				var h2 := heap.size() - 1
				while h2 > 0:
					var up := (h2 - 1) / 2
					if heap[up][0] <= heap[h2][0]:
						break
					var tmp2 = heap[h2]
					heap[h2] = heap[up]
					heap[up] = tmp2
					h2 = up
	return {"best": best, "parent": parent}

# 海の上のもの（波のしるし・海の大へび・方位のマーク）
func _sea_life(shore: Dictionary) -> Dictionary:
	var seed: int = int(G.state.map.get("seed", G.state.seed))
	var rng: Callable = G.mulberry32((seed ^ 0x5ea5ea) & 0xFFFFFFFF)
	var open: Array = []
	var y := 60
	while y < G.WORLD_H - 50:
		var x := 50
		while x < G.WORLD_W - 50:
			var px: float = x + (rng.call() - 0.5) * 30
			var py: float = y + (rng.call() - 0.5) * 30
			var rim := minf(minf(px, py), minf(G.WORLD_W - px, G.WORLD_H - py))
			# 大へび・コンパス・うずしお・船は、はじめから見える最初の土地の海に置く（ふちからのきょりも最初の土地で測る）
			var home := G.inHome({"x": px, "y": py})
			if home:
				rim = WG.home_margin(px, py, G.WORLD_W, G.WORLD_H)
			var sd := _shore_at(shore, px, py)
			if sd > 46 and (not home or sd < CLOUD_COAST - 110):  # 最初の土地の海では、雲にかからない所だけ
				open.append({"x": px, "y": py, "d": minf(sd, rim * 1.2), "rim": rim, "home": home})
			x += 46
		y += 46
	var taken: Array = []
	var free := func(p: Dictionary, gap: float) -> bool:
		for q in taken:
			if Vector2(p.x - q.x, p.y - q.y).length() <= gap:
				return false
		return true
	var deep: Array = open.filter(func(p): return p.home and p.rim > 160)
	deep.sort_custom(func(a, b): return a.d > b.d)
	var serpent = deep[0] if deep.size() else null
	if serpent != null:
		taken.append(serpent)
	var cands: Array = open.filter(func(p): return p.home and p.rim > 170 and free.call(p, 380))
	cands.sort_custom(func(a, b): return a.d > b.d)
	var compass = cands[0] if cands.size() else null
	if compass != null:
		taken.append(compass)
	# 11: うずしおは置かない
	var whirl = null
	# 船は、海辺の街の沖に（3そうまで）
	var ships: Array = []
	for city in G.state.map.cities:
		if ships.size() >= 3 or G.seaDistance(city.x, city.y) > 60:
			continue
		var spots: Array = open.filter(func(p): return p.home and p.d > 46 and p.d < 110 and free.call(p, 160))
		var best = null
		var bd := INF
		for p in spots:
			var dd := Vector2(p.x - city.x, p.y - city.y).length()
			if dd < bd:
				bd = dd
				best = p
		if best != null and bd < 260:
			taken.append(best)
			ships.append({"x": best.x, "y": best.y, "flip": best.x < city.x})
	# 波のしるし（JS と同じ順に乱数を使う：先にえらんでから大きさ）
	var picked: Array = open.filter(func(p): return p.d > 60 and rng.call() < 0.22 and free.call(p, 60)).slice(0, 140)
	var waves: Array = []
	for i in picked.size():
		waves.append({"x": picked[i].x, "y": picked[i].y, "size": 0.8 + rng.call() * 0.6, "delay": fmod(i * 0.37, 5.0)})
	return {"serpent": serpent, "compass": compass, "whirl": whirl, "ships": ships, "waves": waves}

# ===== 描く =====
func _draw() -> void:
	if G.state.is_empty() or not G.state.has("map"):
		return
	_prepare()
	_check_open()
	draw_rect(Rect2(Vector2.ZERO, size), CLOUD_BASE.lerp(SEA_OUTSIDE, 1 - _cloud_alpha()))
	var v: Dictionary = G.state.view
	var k := fit() * float(v.scale)
	draw_set_transform(fit_offset() + fit() * Vector2(v.x, v.y), 0, Vector2(k, k))
	if not map_ready:
		_draw_plain(k)
		return
	# 海（縦をつぶす）
	draw_texture_rect(sea_tex, Rect2(0, 0, G.WORLD_W, G.WORLD_H * TILT), false)
	_draw_compass()
	# 岸の白い波（陸の面とがけの下）
	for dy in [0.0, CLIFF]:
		for land in land_tris:
			var pts: PackedVector2Array = land[0].duplicate()
			for i in pts.size():
				pts[i].y += dy
			pts.append(pts[0])
			draw_polyline(pts, Color(0.95, 0.98, 1, 0.05), 30.0, true)
			draw_polyline(pts, Color(0.95, 0.98, 1, 0.1), 14, true)
			draw_polyline(pts, Color(0.95, 0.98, 1, 0.3), 5, true)
	for w in life.waves:
		var x: float = w.x
		var yy := screen_y(w.y)
		var s: float = w.size
		draw_arc(Vector2(x - 7 * s, yy), 7 * s, PI * 1.1, PI * 1.9, 6, Color(0.85, 0.95, 1, 0.35), 1.4)
		draw_arc(Vector2(x + 7 * s, yy), 7 * s, PI * 1.1, PI * 1.9, 6, Color(0.85, 0.95, 1, 0.35), 1.4)
	# がけ → 陸（地面の色の絵を陸の形で切りぬく）
	for c in cliff_polys:
		_tris(c[0], c[1], Color("#3e3226"))
	for c in cliff_polys:
		var outline: PackedVector2Array = c[0].duplicate()
		outline.append(outline[0])
		draw_polyline(outline, Color("#211a12"), 2.0 / k)
	for land in land_tris:
		_tris(land[0], land[2], Color.WHITE, land[1])
		var guv := PackedVector2Array()
		for p in land[0]:
			guv.append(p / 420.0)
		RenderingServer.canvas_item_set_default_texture_repeat(get_canvas_item(), RenderingServer.CANVAS_ITEM_TEXTURE_REPEAT_ENABLED)
		_tris(land[0], land[2], Color.WHITE, guv, grain())
	# 地面に寝ているもの：湿地・海辺のしるし、川、道、冒険者の道
	_sort_marks()
	for at in swamps:
		draw_arc(at, 10, PI * 1.15, PI * 1.85, 8, Color(0.3, 0.42, 0.36, 0.7), 1.6)
	for river in rivers:
		var pts := PackedVector2Array()
		for p in river:
			pts.append(Vector2(p.x, screen_y(p.y)))
		if pts.size() > 1:
			draw_polyline(pts, Color("#4f93b8"), 2.6, true)
	for road in roads:
		var pts := PackedVector2Array()
		for p in road.points:
			pts.append(Vector2(p.x, screen_y(p.y)))
		draw_polyline(pts, Color(0.27, 0.2, 0.09, 0.55), 5.6 if road.main else 4.6, true)
	_draw_site_overlay()
	for road in roads:
		var pts := PackedVector2Array()
		for p in road.points:
			pts.append(Vector2(p.x, screen_y(p.y)))
		if road.main:
			draw_polyline(pts, Color("#f0dba2"), 3.4, true)
		else:
			_dashed(pts, Color("#e2c98d"), 2.4)
	_draw_population()
	_draw_routes()
	if life.serpent != null:
		_sprite("map_serpent", life.serpent.x - 20, screen_y(life.serpent.y) + 6, 136, 68)
	# 立っているもの（奥から手前の順）
	var items: Array = []
	for r in G.state.map.resources:
		items.append({"y": r.y, "kind": "res", "it": r})
	for c in G.state.map.cities:
		items.append({"y": c.y, "kind": "city", "it": c})
	for r in G.state.map.ruins:
		if not G.state.dungeons.any(func(d): return d.get("ruinId") == r.id):
			items.append({"y": r.y, "kind": "ruin", "it": r})
	for m in G.state.mines:
		items.append({"y": m.y, "kind": "mine", "it": m})
	for f in G.state.farms:
		items.append({"y": f.y, "kind": "farm", "it": f})
	for f in G.state.pharmacies:
		items.append({"y": f.y, "kind": "pharmacy", "it": f})
	for d in G.state.dungeons:
		items.append({"y": d.y, "kind": "dungeon", "it": d})
	for l in G.rivalLairSpots():
		items.append({"y": l.y, "kind": "lair", "it": l})
	for c in G.state.copycats:
		items.append({"y": c.y, "kind": "copy", "it": c})
	items.sort_custom(func(a, b): return a.y < b.y)
	var sel = G.state.get("selected")
	var far := clampf(0.42 / k, 1.0, 1.8)  # 世界ぜんぶを見るときは、街と店の絵を大きめに（小さすぎて見分けられない）
	var fresh = _new_store()
	var next_mark := 0  # 山と木は並べずみ。ほかの物の順番がくるまでに、奥にある分を描く
	for item in items:
		while next_mark < marks.size() and marks[next_mark][0] <= item.y:
			draw_texture_rect(marks[next_mark][1], marks[next_mark][2], false)
			next_mark += 1
		var it: Dictionary = item.it
		var x: float = it.x
		var g := screen_y(it.y)
		if item.kind in ["city", "dungeon", "lair", "copy"]:
			_landmark_glow(Vector2(x, g), 46.0 * (far if item.kind in ["city", "dungeon"] else 1.0))
		match item.kind:
			"res":
				_sprite("map_ore" if it.type == "ore" else "map_mana", x, g + 3, 36)
			"city":
				var cart := cityArt(it)
				var lv := Core.townLevel(G.state, it.id)  # 育った町は、まわりに家がふえて明るくなる
				if lv > 0:
					_landmark_glow(Vector2(x, g), (62.0 + 16 * lv) * far)
				_sprite(cart, x, g + 6, (112 if Core.truthy(it.get("capital")) else 84) * far * (1 + 0.06 * lv), -1.0, Color(1.35, 1.27, 1.12) if cart in OLD_ART else NEW_TINT)
				for q in TOWN_HOUSES.slice(0, lv * 2):
					_sprite("map_town", x + q.x * far, g + q.y * far, 52 * far, -1.0, Color(1.35, 1.27, 1.12))
			"ruin":
				_sprite("map_ruin", x, g + 5, 64)
			"mine":
				_sprite("map_mine", x, g + 4, 48)
			"farm":
				_sprite("map_farm", x, g + 6, 84 * far)
			"pharmacy":
				_sprite("map_pharmacy", x, g + 6, 84 * far)
			"lair":
				# ライバルのゾルガのねぐら（赤黒い洞くつと名前）
				if art.has("map_zolga"):
					_sprite("map_zolga", x, g + 5, 72)
				else:
					_sprite("map_cave", x, g + 5, 60, -1.0, Color(0.85, 0.42, 0.36))
				var f: Font = UI.font if UI.font != null else get_theme_default_font()
				var nm: String = Core.RIVAL.name
				var tw := f.get_string_size(nm, HORIZONTAL_ALIGNMENT_LEFT, -1, 18).x
				draw_string_outline(f, Vector2(x - tw / 2, g - 50), nm, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, 5, Color(0.12, 0.04, 0.05, 0.9))
				draw_string(f, Vector2(x - tw / 2, g - 50), nm, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color("#f0b0a0"))
			"copy":
				# まねっこダンジョン（他社は灰色がかった絵、子会社は金色の名札）
				_sprite(DUNGEON_ART[it.kind], x, g + 5, 60, -1.0, Color(1, 0.92, 0.7) if it.owned else Color(0.62, 0.66, 0.72))
				var cf: Font = UI.font if UI.font != null else get_theme_default_font()
				var cn: String = ("子会社 " if it.owned else "他社 ") + it.name
				var cw := cf.get_string_size(cn, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x
				draw_string_outline(cf, Vector2(x - cw / 2, g + 24), cn, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, 5, Color(0.06, 0.05, 0.1, 0.9))
				draw_string(cf, Vector2(x - cw / 2, g + 24), cn, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color("#f3dca0") if it.owned else Color("#c8cdd8"))
			"dungeon":
				var on: bool = sel is Dictionary and sel.get("id") == it.id
				var dart := dungeonArt(it)
				var dw := (150 if it.kind == "castle" else 112 if it.kind == "tower" else 100) * far
				if is_same(it, fresh):
					var hw := dw * 1.9
					draw_texture_rect(_warm(), Rect2(x - hw / 2, g - dw * 0.36 - hw / 2, hw, hw), false)
				else:
					_ground_ellipse(Vector2(x, g), 30, Color(1, 0.82, 0.45, 0.4 if on else 0.18))
				var up := clampf(rising.get(it.id, RISE) / RISE, 0, 1)
				_sprite(dart, x, g + 6, dw, -1.0, Color(1.3, 1.2, 1.3) if dart in OLD_ART else NEW_TINT, 1.0 - pow(1.0 - up, 2))
				if up < 1:  # 土けむり
					for j in 9:
						var q := fposmod(up * 2.2 + j * 0.37, 1.0)
						draw_circle(Vector2(x + (j - 4) * dw * 0.11, g + 2 - q * dw * 0.16), dw * (0.05 + 0.06 * q), Color(0.78, 0.68, 0.55, 0.6 * (1 - q) * minf(1.0, (1 - up) * 4)))
	while next_mark < marks.size():
		draw_texture_rect(marks[next_mark][1], marks[next_mark][2], false)
		next_mark += 1
	_draw_clouds()
	_draw_cloud_sign(k)
	_draw_trip()
	_draw_works()
	top_fx.queue_redraw()
	site_fx.queue_redraw()
	# 4.1 & 7 最初のダンジョン建設中は、立地3候補（◎ちょうどよい・△少し近い・○遠い）を見失わない大きさで光らせる
	if not G.firstPicking() and G.state.build.armed and G.state.build.type == "dungeon" and G.state.dungeons.is_empty():
		var pulse := 0.55 + 0.35 * sin(Time.get_ticks_msec() * 0.005)
		var rf := UI.theme().default_font
		var cols_map := {"near": Color("#ff8a65"), "good": Color("#7fe3a0"), "far": Color("#d8d0e6")}
		var tags_map := {"near": "△少し近い", "good": "◎ちょうどよい", "far": "○遠い"}
		var inv := 1.0 / maxf(0.2, k)  # 画面での大きさをそろえる（引いて見ても読める）
		var sites: Array = G.recommendedBuildSites()
		for site in sites:  # 光の輪を先に全部（となりの札にかからない）
			var gc: Color = cols_map.get(site.id, Color("#ffe37a"))
			var gp := Vector2(site.pos.x, screen_y(site.pos.y))
			_ground_light(self, gp, 74.0 * inv, Color(gc, pulse))
		for site in sites:
			var c: Color = cols_map.get(site.id, Color("#ffe37a"))
			var tag: String = tags_map.get(site.id, site.label)
			var rp := Vector2(site.pos.x, screen_y(site.pos.y))
			var fs := int(round(16.0 * inv))
			var bw := 132.0 * inv
			var bh := 26.0 * inv
			var br := Rect2(rp.x - bw * 0.5, rp.y - 38.0 * inv - bh, bw, bh)
			draw_rect(br, Color(0.1, 0.06, 0.16, 0.9), true)
			draw_rect(br, c, false, maxf(1.5, 2.0 * inv))
			draw_string(rf, Vector2(br.position.x, br.position.y + bh * 0.74), tag, HORIZONTAL_ALIGNMENT_CENTER, bw, fs, c)
	draw_set_transform(Vector2.ZERO)

# 建てる場所の印の層：光る3か所か、カーソルの所の丸
func _draw_site_fx(ci: Control) -> void:
	if G.state.is_empty() or not map_ready:
		return
	ci.draw_set_transform_matrix(_view_matrix())
	var fresh = _new_store()
	if fresh != null:
		_draw_arrow(ci, fresh)
	if not G.state.build.armed:
		return
	if G.firstPicking():
		_draw_first_sites(ci, fit() * float(G.state.view.scale))
	elif ruin_picking():
		var at = ruin_at(hover_world) if hover_world != null else null
		var sites := _ruin_sites()
		var near: Array = sites.filter(func(q): return at != null and q.ruin.id == at.id)
		_draw_sites(ci, fit() * float(G.state.view.scale), sites, near[0] if near.size() else null)
	elif G.nextSites().size():
		_draw_sites(ci, fit() * float(G.state.view.scale), G.nextSites(), G.nextSiteAt({"x": hover_world.x, "y": hover_world.y}) if hover_world != null else null, false)
	elif hover_world != null:
		var hw: Vector2 = hover_world
		var ok: bool = G.isLand({"x": hw.x, "y": hw.y}) and G.inOpenLand({"x": hw.x, "y": hw.y})
		_ground_ellipse(Vector2(hw.x, screen_y(hw.y)), 26, Color(1, 0.85, 0.4, 0.5) if ok else Color(1, 0.3, 0.3, 0.4), ci)

# 1つめのダンジョンを建ててから公開するまで：その上に、大きな矢印を出す。建物の後ろは ほんのり光る（_draw。輪は建物に重なるので使わない。ユーザー指示 2026-12-29）
func _new_store():
	var ds: Array = G.state.dungeons
	return ds[0] if ds.size() == 1 and not ds[0].opened and ds[0].operatingMonths == 0 else null

func _draw_arrow(ci: Control, d: Dictionary) -> void:
	var inv := 1.0 / maxf(0.2, fit() * float(G.state.view.scale))  # 画面での大きさをそろえる
	var wave := 0.5 if Motion.reduced else 0.5 + 0.5 * sin(Time.get_ticks_msec() * 0.005)
	var tip := Vector2(d.x, screen_y(d.y)) - Vector2(0, (64.0 + 12.0 * wave) * inv)
	var shape := PackedVector2Array()
	for p in [Vector2(0, 0), Vector2(-26, -28), Vector2(-11, -28), Vector2(-11, -62), Vector2(11, -62), Vector2(11, -28), Vector2(26, -28)]:
		shape.append(tip + p * inv)
	ci.draw_colored_polygon(shape, Color("#ffd86a"))
	shape.append(shape[0])
	ci.draw_polyline(shape, Color("#3a2208"), 3.0 * inv, true)

# 廃墟をダンジョンにする場所えらび：まだ使っていない廃墟だけを光らせる（ユーザー指示 2026-12-30）
func ruin_picking() -> bool:
	var b: Dictionary = G.state.build
	return Core.truthy(b.get("armed")) and b.get("type") == "dungeon" and b.get("kind") == "ruin" and b.get("relocateId") == null

func free_ruins() -> Array:
	return G.state.map.ruins.filter(func(r): return not G.state.dungeons.any(func(d): return d.get("ruinId") == r.id))

func _ruin_sites() -> Array:
	var out: Array = []
	for r in free_ruins():
		var near = G.cityAccess(r.x, r.y)
		if G.inOpenLand(r):
			out.append({"pos": {"x": r.x, "y": r.y}, "ruin": r, "city": near.city if near != null else null, "i": out.size()})
	return out

# 指した所の廃墟（建物の絵のどこを押してもえらべる）
func ruin_at(w: Vector2):
	var inv := 1.0 / maxf(0.2, fit() * float(G.state.view.scale))
	var best = null
	var best_d := maxf(46.0, 44.0 * inv)
	for q in _ruin_sites():
		var far := Vector2(q.pos.x - w.x, screen_y(q.pos.y) - 22.0 - screen_y(w.y)).length()
		if far < best_d:
			best_d = far
			best = q.ruin
	return best

# はじめの店：えらべる3か所を、光の柱と札で見せる（ユーザー指示 2026-12-29）。指している所は明るく
func _draw_first_sites(ci: Control, k: float) -> void:
	var on = G.firstSiteAt({"x": hover_world.x, "y": hover_world.y}) if hover_world != null else null
	var sites: Array = G.firstSites()
	_draw_sites(ci, k, sites, on)

# 候補の光と札。廃墟の候補は、建物の絵も 光の上に描き直す
func _draw_sites(ci: Control, k: float, sites: Array, on, dim := true) -> void:
	var now := 0.0 if Motion.reduced else Time.get_ticks_msec() * 0.001
	var pulse := 0.9 if Motion.reduced else 0.87 + 0.13 * sin(now * 1.8)
	var inv := 1.0 / maxf(0.2, k)  # 画面での大きさをそろえる
	var f: Font = UI.theme().default_font
	var gold := Color("#ffe08a")
	if dim:
		ci.draw_rect(Rect2(-G.WORLD_W, -G.WORLD_H, G.WORLD_W * 3, G.WORLD_H * 3), Color(0.03, 0.02, 0.1, 0.5), true)  # まわりを暗くして、光を目立たせる
	for q in sites:
		var hot := on != null and is_same(on, q)
		var a := 1.0 if hot else pulse * 0.85
		var at := Vector2(q.pos.x, screen_y(q.pos.y))
		_ground_light(ci, at, 96.0 * inv, Color(1, 0.76, 0.32, 0.75 * a))
		_ground_light(ci, at, 40.0 * inv, Color(1, 0.96, 0.8, a))
		_draw_beam(ci, at, 62.0 * inv, 190.0 * inv, Color(1, 0.8, 0.4, 0.6 * a))
		_draw_beam(ci, at, 24.0 * inv, 160.0 * inv, Color(1, 0.96, 0.82, 0.8 * a))
		for i in 7:  # 光のつぶが、ゆっくりのぼって消える
			var go := fposmod(now * 0.16 + i / 7.0 + q.i * 0.37, 1.0)
			var x := sin(i * 2.4 + q.i) * 22.0 + sin(now * 0.8 + i * 1.7) * 3.0
			var s := (3.4 + i % 3) * inv
			ci.draw_texture_rect(_soft_dot(), Rect2(at + Vector2(x * inv - s, -go * 130.0 * inv - s), Vector2(s, s) * 2.0), false, Color(1, 0.95, 0.75, sin(go * PI) * a))
		if q.has("ruin"):
			var pic: Texture2D = UI.tex("map_ruin")
			var pw := maxf(64.0, 58.0 * inv)
			var ph := pw * pic.get_height() / pic.get_width()
			ci.draw_texture_rect(pic, Rect2(at.x - pw / 2, at.y + pw * 0.08 - ph, pw, ph), false, Color(1.5, 1.4, 1.25) if hot else Color(1.25, 1.2, 1.1))
	var boxes := {}  # 札は、ぜんぶの光の上に。かさなる札は、左右へ半分ずつずらす
	var order: Array = sites.duplicate()
	order.sort_custom(func(p, r): return p.pos.x < r.pos.x or (p.pos.x == r.pos.x and p.i < r.i))
	for q in order:
		boxes[q.i] = Rect2(q.pos.x - 82.0 * inv, screen_y(q.pos.y) + 20.0 * inv, 164.0 * inv, 50.0 * inv)
	for turn in 4:
		for n in order.size():
			for m in range(n + 1, order.size()):
				var left: Rect2 = boxes[order[n].i]
				var right: Rect2 = boxes[order[m].i]
				if not left.grow(3.0 * inv).intersects(right.grow(3.0 * inv)):
					continue
				var push := (left.end.x + 6.5 * inv - right.position.x) / 2.0
				boxes[order[n].i] = Rect2(left.position - Vector2(push, 0), left.size)
				boxes[order[m].i] = Rect2(right.position + Vector2(push, 0), right.size)
	for q in order:
		var hot := on != null and is_same(on, q)
		var box: Rect2 = boxes[q.i]
		ci.draw_rect(box, Color(0.1, 0.06, 0.16, 0.92), true)
		ci.draw_rect(box, gold if hot else Color(gold, 0.55), false, maxf(1.0, (2.5 if hot else 1.5) * inv))
		ci.draw_string(f, box.position + Vector2(0, 20.0 * inv), q.ruin.name if q.has("ruin") else "%s（%s）" % [q.city.name, G.cityKindName(q.city)], HORIZONTAL_ALIGNMENT_CENTER, box.size.x, int(15.0 * inv), gold)
		ci.draw_string(f, box.position + Vector2(0, 41.0 * inv), ("街から道がない" if q.city == null else G.crowdText(q.city).trim_prefix("冒険者：")), HORIZONTAL_ALIGNMENT_CENTER, box.size.x, int(14.0 * inv), Color("#f2ead8"))

# 来月までに広まる うわさの数を、店の上に出す
func _draw_buzz_tags(ci: Control) -> void:
	var f: Font = UI.theme().default_font
	for d in G.state.dungeons:
		var t = _buzz_tag(d)
		if t != null:
			var at := Vector2(t.box.position.x, t.box.end.y - t.fs * 0.25)
			ci.draw_string_outline(f, at, t.text, HORIZONTAL_ALIGNMENT_LEFT, -1, t.fs, int(t.fs * 0.3), Color(0.1, 0.06, 0.02, 0.92))
			ci.draw_string(f, at, t.text, HORIZONTAL_ALIGNMENT_LEFT, -1, t.fs, Color("#ffd36e"))

func _buzz_tag(d: Dictionary):
	var n := Core.buzzSum(Core.buzzAhead(d)[0])
	if n < 4:
		return null
	var k := fit() * float(G.state.view.scale)
	var fs := int(maxf(20.0, 16.0 / k))
	var text := "うわさ +%d" % n
	var w: float = UI.theme().default_font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	return {"text": text, "fs": fs, "box": Rect2(d.x - w / 2, screen_y(d.y) - 74 * clampf(0.42 / k, 1.0, 1.8) - fs, w, fs * 1.25)}

# 工事中の印：建てている場所には やぐら、店の工事には 名札だけ
func _draw_works() -> void:
	var j = Core.workNow(G.state, "build")
	if j == null:
		return
	var f: Font = UI.theme().default_font
	var fs := int(maxf(18.0, 15.0 / (fit() * float(G.state.view.scale))))
	var text := "工事中 あと%dか月" % j.left
	var p := Vector2.ZERO
	if j.op == "buildAt":
		p = Vector2(j.args[0], screen_y(j.args[1]))
		_ground_ellipse(p, 34, Color(0.42, 0.3, 0.18, 0.85))
		var wood := Color("#c99a5a")
		var dark := Color("#5a3a1c")
		var done := 1.0 - float(j.left) / (float(j.months) + 1.0)
		var h := 26.0 + 40.0 * done  # 月がたつほど高くなる
		for q in [[-24.0, 0.0], [24.0, 0.0], [-14.0, -9.0], [14.0, -9.0]]:
			draw_line(p + Vector2(q[0], q[1]), p + Vector2(q[0], q[1] - h), dark, 6)
			draw_line(p + Vector2(q[0], q[1]), p + Vector2(q[0], q[1] - h), wood, 3.5)
		var y := 14.0
		while y <= h:
			draw_line(p + Vector2(-28, -y), p + Vector2(28, -y), dark, 5.5)
			draw_line(p + Vector2(-28, -y), p + Vector2(28, -y), wood, 3)
			y += 18.0
		draw_line(p + Vector2(-24, 0), p + Vector2(24, -h), wood, 2.5)
		text = "%s　%s" % [j.title, text]
	else:
		var d = Core.find_dungeon(G.state, j.args[0]) if j.args.size() else null
		if d == null:
			return
		p = Vector2(d.x, screen_y(d.y)) + Vector2(0, fs * 0.6)
	var w := f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var r := Rect2(p.x - w / 2 - 10, p.y + 10, w + 20, fs * 1.45)
	draw_rect(r, Color(0.2, 0.12, 0.05, 0.9))
	draw_rect(r, Color("#e8b45a"), false, 2)
	draw_string(f, Vector2(p.x - w / 2, r.position.y + fs * 1.08), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color("#ffe0a0"))

# 探索中の社員のいる所に、旗と「探索中」
func _draw_trip() -> void:
	if G.state.get("trip") == null:
		return
	var at := Core.tripSpot(G.state, G.state.trip.place)
	var p := Vector2(at.x + 26, screen_y(at.y) + 6)
	_ground_ellipse(p, 16, Color(0.45, 0.78, 1, 0.55))
	draw_line(p, p - Vector2(0, 40), Color("#e8dcc0"), 3)
	draw_colored_polygon(PackedVector2Array([p - Vector2(0, 40), p + Vector2(24, -33), p - Vector2(0, 25)]), Color("#4aa0e8"))
	var f: Font = UI.theme().default_font
	draw_string_outline(f, p + Vector2(-60, 20), "探索中", HORIZONTAL_ALIGNMENT_CENTER, 120, 16, 5, Color(0.06, 0.05, 0.1, 0.9))
	draw_string(f, p + Vector2(-60, 20), "探索中", HORIZONTAL_ALIGNMENT_CENTER, 120, 16, Color("#bfe2ff"))

# ===== 立地の色（ダンジョンを建てる場所をえらぶあいだだけ） =====
# 道の網の点ごとに G.siteGrade で色をつけた小さな絵を、陸の形で切りぬいて重ねる（なめらかに見えるよう、線形でのばす）。
# 街の数・外の土地の開き・地図が変わったときだけ作り直す（毎コマは作らない）
# 地面の色（荒れ地の赤・草原の緑）にまぎれないよう、あざやかで濃いめにする。遠め（far）は色をつけない
const SITE_COLORS := {"near": Color(1.0, 0.12, 0.2, 0.55), "watch": Color(1.0, 0.25, 0.35, 0.3), "good": Color(0.2, 1.0, 0.75, 0.62)}
var site_tex: Texture2D = null
var site_key := ""
var site_uvs: Array = []

func _site_overlay_wanted() -> bool:
	var b: Dictionary = G.state.build
	return Core.truthy(b.get("armed")) and b.get("type") == "dungeon" and b.get("kind") != "ruin" and not G.firstPicking()

func _site_texture() -> Texture2D:
	var key := "%s|%d|%d|%s" % [str(G.state.map.get("seed", G.state.seed)), G.state.map.lands.size(), G.state.map.cities.size(), str(_is_open())]
	if site_tex != null and key == site_key:
		return site_tex
	var f: Dictionary = G.siteField()
	var grid: Dictionary = G.travelGrid()
	var w: int = f.width
	var h: int = f.height
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var known := PackedByteArray()
	known.resize(w * h)
	for i in w * h:
		if not grid.land[i] or not G.inOpenLand(grid.points[i]):
			continue
		var d: float = f.dist[i]
		var grade := G.siteGrade(null if is_inf(d) else d)
		if SITE_COLORS.has(grade):
			img.set_pixel(i % w, i / w, SITE_COLORS[grade])
			known[i] = 1
	# 色のない点は、となりの色を すき通らせて入れる（線形でのばしたとき、ふちが黒ずまないように）
	for i in w * h:
		if known[i]:
			continue
		for n in [-1, 1, -w, w]:
			var j: int = i + n
			if j >= 0 and j < w * h and known[j]:
				var c := img.get_pixel(j % w, j / w)
				img.set_pixel(i % w, i / w, Color(c.r, c.g, c.b, 0))
				break
	site_tex = ImageTexture.create_from_image(img)
	site_key = key
	# 陸の形の点を、この絵の中の位置にする（絵は網の大きさ ＝ 幅 w×TRAVEL_STEP、高さ h×TRAVEL_STEP）
	site_uvs = []
	for land in G.state.map.lands:
		var uvs := PackedVector2Array()
		for p in land:
			uvs.append(Vector2(p.x / (w * G.TRAVEL_STEP), p.y / (h * G.TRAVEL_STEP)))
		site_uvs.append(uvs)
	return site_tex

func _draw_site_overlay() -> void:
	if not _site_overlay_wanted():
		return
	var tex := _site_texture()
	for i in mini(land_tris.size(), site_uvs.size()):
		_tris(land_tris[i][0], land_tris[i][2], Color.WHITE, site_uvs[i], tex)

# ===== 雲（外の土地をかくす） =====
const CLOUD_BASE := Color8(70, 72, 94)
const CLOUD_LIGHT := Color8(158, 158, 182)
const CLOUD_SEEN := 110.0  # 雲の下のあいだ、最初の土地のまわりに雲をどれだけ見せるか
const CLOUD_CELL := 16  # 雲の絵の1点が、世界の何マスぶんか

# 雲の絵：世界ぜんぶの大きさ（ななめにつぶした形）。最初の土地の中はすけ、ふちはもくもくとぼかす
const CLOUD_COAST := 340.0  # 最初の土地の海は、岸からこのきょりまで見える（雲のふちを島の形にそわせる。四角い窓に見えないように）
func _cloud_image(shore: Dictionary) -> Image:
	var seed: int = int(G.state.map.get("seed", G.state.seed))
	var cols := int(ceil(G.WORLD_W / float(CLOUD_CELL))) + 1
	var rows := int(ceil(G.WORLD_H / float(CLOUD_CELL))) + 1
	var img := Image.create(cols, rows, false, Image.FORMAT_RGBA8)
	var hr: Rect2 = G.homeRect()
	# 最初の土地の岸だけからのきょり（外の土地の岸を入れると、雲の下の陸の形がすける）
	var near := PackedFloat32Array()
	near.resize(cols * rows)
	for r in rows:
		for c in cols:
			var p := Vector2(c, r) * CLOUD_CELL
			near[r * cols + c] = 0.0 if hr.has_point(p) and _shore_at(shore, p.x, p.y) <= 0 else 1e9
	near = _spread(near, cols, rows, CLOUD_CELL)
	for r in rows:
		for c in cols:
			var x := c * float(CLOUD_CELL)
			var y := r * float(CLOUD_CELL)
			var m := WG.home_margin(x, y, G.WORLD_W, G.WORLD_H)
			var out := maxf(-m if hr.has_point(Vector2(x, y)) else m, near[r * cols + c] - CLOUD_COAST)  # 枠の内と外で同じ数え方（線が残らないように）
			var puff := WG.fbm(x / 120, y / 120, seed + 131, 3)
			var a := clampf((out + 40 + puff * 70) / 110, 0, 1)
			if a <= 0:
				img.set_pixel(c, r, Color(CLOUD_BASE, 0))
				continue
			var light := clampf(0.5 + WG.fbm(x / 70, y / 50, seed + 137, 3) * 0.9, 0, 1)
			var col := CLOUD_BASE.lerp(CLOUD_LIGHT, light * light)
			# ふちの近くは、雲の影で少し暗く
			col = col.darkened(0.25 * (1 - a))
			img.set_pixel(c, r, Color(col, a * a * (3 - 2 * a)))
	return img

# 雲のこさ：開いている間は0、雲の下は1。開いた・とじた直後は CLOUD_FADE_TIME かけて うつりかわる
func _cloud_alpha() -> float:
	return cloud_fade if _is_open() else 1.0 - cloud_fade

func _draw_clouds() -> void:
	var alpha := _cloud_alpha()
	if cloud_tex == null or alpha <= 0:
		return
	draw_texture_rect(cloud_tex, Rect2(0, 0, G.WORLD_W, G.WORLD_H * TILT), false, Color(1, 1, 1, alpha))

# 雲の上の札：何をすれば雲が晴れるか（はじめての客が来てから）
func _draw_cloud_sign(k: float) -> void:
	if _is_open() or not G.state.talksSeen.has("firstGuests"):
		return
	var f: Font = UI.font if UI.font != null else get_theme_default_font()
	var text := "称号「%s」になると、雲が晴れる" % Core.ranks[Core.FRONTIER_RANK].name
	var h := 17.0 / maxf(0.2, k)
	var w := f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, int(h)).x
	var hr: Rect2 = G.homeRect()
	var at := Vector2(hr.get_center().x - w / 2, (hr.end.y + CLOUD_SEEN * 0.5) * TILT)
	var seen := _view_matrix() * Rect2(at.x - h * 0.9, at.y - h * 1.1, w + h * 1.8, h * 1.6)
	if covers.any(func(r): return r.intersects(seen)):  # 小窓の下で、文がとちゅうで切れるなら出さない
		return
	_plate(self, Rect2(at.x - h * 0.9, at.y - h * 1.1, w + h * 1.8, h * 1.6), 0)
	draw_string(f, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, int(h), UI.GOLD)

# 外の土地が開いた瞬間：雲をうすれさせ、世界ぜんぶが見えるように引く（テスト用の操作でとじたときは、雲がもどってくる）
func _check_open() -> void:
	var now := _is_open()
	if shown_open != null and now != shown_open:
		cloud_fade = 1.0
		G.state.view.x = 0
		G.state.view.y = 0
		G.state.view.scale = 1
	shown_open = now

# 地図の絵ができるまで：陸を一色で描き、「地図を描いています」
func _draw_plain(k: float) -> void:
	if not _is_open():
		var hr: Rect2 = G.homeRect()
		draw_rect(Rect2(hr.position.x, hr.position.y * TILT, hr.size.x, hr.size.y * TILT), Color8(22, 68, 110))
	for i in land_tris.size():
		if _is_open() or G.inHome(G.state.map.lands[i][0]):
			_tris(cliff_polys[i][0], cliff_polys[i][1], Color("#3e3226"))
			_tris(land_tris[i][0], land_tris[i][2], Color("#5d6a45"))
	draw_set_transform(Vector2.ZERO)
	var dots := ".".repeat(int(Time.get_ticks_msec() / 400) % 4)
	draw_string(UI.theme().default_font, Vector2(0, size.y / 2), "地図を描いています" + dots, HORIZONTAL_ALIGNMENT_CENTER, size.x, 22, UI.GOLD)

func _tris(pts: PackedVector2Array, idx: PackedInt32Array, color: Color, uvs := PackedVector2Array(), tex: Texture2D = null) -> void:
	if idx.is_empty():
		return
	var tp := PackedVector2Array()
	var tu := PackedVector2Array()
	for i in idx:
		tp.append(pts[i])
		if uvs.size():
			tu.append(uvs[i])
	var cols := PackedColorArray()
	cols.resize(tp.size())
	cols.fill(color)
	RenderingServer.canvas_item_add_triangle_array(get_canvas_item(), PackedInt32Array(range(tp.size())), tp, cols, tu, PackedInt32Array(), PackedFloat32Array(), (tex if tex != null else land_tex).get_rid() if uvs.size() else RID())

func _dashed(pts: PackedVector2Array, color: Color, width: float) -> void:
	var on := true
	var left := 9.0
	for i in pts.size() - 1:
		var a := pts[i]
		var b := pts[i + 1]
		var len := a.distance_to(b)
		var t := 0.0
		while t < len:
			var seg := minf(left, len - t)
			if on:
				draw_line(a.lerp(b, t / len), a.lerp(b, (t + seg) / len), color, width)
			t += seg
			left -= seg
			if left <= 0:
				on = not on
				left = 9.0 if on else 3.0

func _ground_ellipse(c: Vector2, r: float, color: Color, ci: Control = self) -> void:
	var pts := PackedVector2Array()
	for i in 24:
		var a := i / 24.0 * TAU
		pts.append(c + Vector2(cos(a) * r, sin(a) * r * TILT))
	ci.draw_colored_polygon(pts, color)

# 足もと（foot）が絵の下のはしの真ん中になる四角。w×h の箱に、絵の形をたもって下ぞろえ
func _sprite_rect(t: Texture2D, x: float, foot: float, w: float, h: float) -> Rect2:
	var ts := t.get_size()
	var k := minf(w / ts.x, h / ts.y)
	return Rect2(x - ts.x * k / 2, foot - h * 0.985 + h - ts.y * k, ts.x * k, ts.y * k)

# 地図の絵：足もと（foot）が絵の下のはしの真ん中。w×h の箱に、絵の形をたもって下ぞろえ
func _sprite(name: String, x: float, foot: float, w: float, h := -1.0, tint := Color.WHITE, shown := 1.0) -> void:
	var t: Texture2D = art.get(name)
	if t == null:
		return
	if h < 0:
		h = w
	var ts := t.get_size()
	var box := _sprite_rect(t, x, foot, w, h)
	if shown < 1.0:  # 下から shown の割合だけ（組み上がる途中）
		draw_texture_rect_region(t, Rect2(box.position.x, box.position.y + box.size.y * (1 - shown), box.size.x, box.size.y * shown), Rect2(0, ts.y * (1 - shown), ts.x, ts.y * shown), tint)
		return
	draw_texture_rect(t, box, false, tint)

static func _pick(m: Dictionary, n: int) -> int:
	return absi(int(G.js_round(m.x * 7 + m.y * 13))) % n

func _mountain_art(m: Dictionary) -> String:
	return "map_mountain1" if m.scale >= 1.45 else ["map_mountain1", "map_mountain2", "map_mountain3", "map_mountain2"][_pick(m, 4)]

func _tree_art(m: Dictionary) -> String:
	return ["map_tree1", "map_tree1", "map_tree2", "map_tree1", "map_tree2", "map_tree3"][_pick(m, 6)]

func _draw_compass() -> void:
	var c = life.get("compass")
	if c == null:
		return
	var R := 54.0
	var center := Vector2(c.x, screen_y(c.y))
	draw_set_transform_matrix(_view_matrix() * Transform2D(0, Vector2(1, TILT), 0, center))
	draw_circle(Vector2.ZERO, R, Color(0.08, 0.14, 0.22, 0.42))
	draw_arc(Vector2.ZERO, R, 0, TAU, 48, Color(0.92, 0.80, 0.52, 0.85), 2.0, true)
	draw_arc(Vector2.ZERO, R * 0.78, 0, TAU, 48, Color(0.85, 0.72, 0.45, 0.35), 1.0, true)
	# 東西南北のシンプルな線と針
	draw_line(Vector2(-R * 0.88, 0), Vector2(R * 0.88, 0), Color(0.9, 0.8, 0.55, 0.75), 1.5, true)
	draw_line(Vector2(0, -R * 0.88), Vector2(0, R * 0.88), Color(0.9, 0.8, 0.55, 0.75), 1.5, true)
	# 北を指す赤い針・南を指す淡い針
	draw_colored_polygon(PackedVector2Array([Vector2(0, -R * 0.85), Vector2(7, 0), Vector2(-7, 0)]), Color("#d65c4a"))
	draw_colored_polygon(PackedVector2Array([Vector2(0, R * 0.85), Vector2(7, 0), Vector2(-7, 0)]), Color("#d8c89c"))
	draw_circle(Vector2.ZERO, 4.0, Color("#f3dca0"))
	draw_set_transform_matrix(_view_matrix())
	var f: Font = UI.font if UI.font != null else get_theme_default_font()
	for e in [["N", 0, -1, Color("#ff8a75")], ["E", 1, 0, Color("#f3dca0")], ["S", 0, 1, Color("#f3dca0")], ["W", -1, 0, Color("#f3dca0")]]:
		var p := Vector2(c.x + e[1] * (R + 18), screen_y(c.y + e[2] * (R + 18)) + 6)
		draw_string_outline(f, p - Vector2(12, 0), e[0], HORIZONTAL_ALIGNMENT_CENTER, 24, 17, 3, Color(0, 0, 0, 0.85))
		draw_string(f, p - Vector2(12, 0), e[0], HORIZONTAL_ALIGNMENT_CENTER, 24, 17, e[3])

# 街道を行き来する冒険者（月の計算とは関係ない。先月の数を見せるだけ）：公開中の店へ、先月の客5人につき1人が歩く。
# 帰りに歩くのは、生きて帰った割合だけ。宝を持ち帰った人は、金の光を持つ。だれも来なかった店には、だれも歩かない
var walk_paths: Array = []  # [{pts, lens（ここまでの長さ）, id, go, home, rich}]（地図を描き直すたびに作る）
const WALK_ART := ["adv_explorer", "adv_warrior", "adv_mage", "adv_thief", "adv_priest"]
const WALK_SPEED := 30.0
const WALK_PER := 10.0  # 歩く1人が、客の何人ぶんか
const WALK_MAX := 5     # 多くても まばらに（行列に見えないように。ユーザー指示 2026-12-29）
const WALK_EDGE := 34.0 # 街と店の絵にかくれる所は歩かない（端で うすくなる）

# 歩く人の大きさ（世界の長さ）。引いて見ても、画面で26ドットより小さくしない
func _walk_size() -> float:
	return maxf(40.0, 26.0 / (fit() * float(G.state.view.scale)))

func _walk_path(d: Dictionary, pts: PackedVector2Array):
	var n := Core.or0(d.last.get("visitors"))
	var lens := PackedFloat32Array([0.0])
	for i in range(1, pts.size()):
		lens.append(lens[i - 1] + pts[i].distance_to(pts[i - 1]))
	if n <= 0 or lens[-1] < 1:
		return null
	var back := clampf(Core.or0(d.last.get("escaped")) / n, 0, 1)
	var room := maxi(1, int(lens[-1] / (_walk_size() * 1.6)))  # 短い道に、つめこまない
	var go := mini(clampi(ceili(n / WALK_PER), 1, WALK_MAX), room)
	var home := roundi(go * back)
	return {"pts": pts, "lens": lens, "id": str(d.id), "go": go, "home": home, "rich": mini(home, ceili(go * clampf(Core.or0(d.last.get("treasureTaken")) / n, 0, 1)))}

func _draw_walkers(ci: Control) -> void:
	var w := _walk_size()
	for p in walk_paths:
		var total: float = p.lens[-1]
		var edge := minf(WALK_EDGE * clampf(0.42 / (fit() * float(G.state.view.scale)), 1.0, 1.8), total * 0.28)
		var span := total - edge * 2
		var seed_n := absi(hash(p.id))
		for way in 2:  # 帰る人（奥の側）→ 行く人（手前の側）
			var home := way == 0
			var n: int = p.home if home else p.go
			for i in n:
				# 1人ずつ、速さも、次に出てくるまでの間も ちがう（同じ間かくで ならばないように）
				var r1 := fposmod(sin((i + 1) * 12.9 + way * 4.7 + seed_n % 97) * 437.5, 1.0)
				var walk := span / (WALK_SPEED * (0.85 + 0.3 * r1))
				var turn := walk + 4.0 + 9.0 * fposmod(r1 * 7.3, 1.0)
				var u := fposmod(anim_t + fposmod(i * 0.618 + way * 0.37 + r1 * 0.2, 1.0) * turn, turn) / walk
				if u >= 1.0:  # いまは出てこない
					continue
				var at := edge + (1.0 - u if home else u) * span
				var k := clampi(p.lens.bsearch(at), 1, p.pts.size() - 1)
				var a: Vector2 = p.pts[k - 1]
				var b: Vector2 = p.pts[k]
				var pos := a.lerp(b, clampf((at - p.lens[k - 1]) / maxf(0.01, p.lens[k] - p.lens[k - 1]), 0, 1)) + Vector2(0, w * (-0.2 if home else 0.16))
				var dir := (a - b) if home else (b - a)
				var alpha := clampf(minf(u, 1.0 - u) * span / 12.0, 0, 1)
				ci.draw_circle(pos, w * 0.17, Color(0, 0, 0, 0.35 * alpha))
				var step := int(anim_t * 6.0 + i * 1.7) % 4
				ci.draw_texture_rect(PS.texture(WALK_ART[(seed_n + i * 2 + way) % WALK_ART.size()], PS.facing(dir.x, dir.y), step), Rect2(pos - Vector2(w / 2, w * 0.86), Vector2(w, w)), false, Color(1.15, 1.15, 1.15, alpha))
				if home and i < p.rich:
					ci.draw_circle(pos + Vector2(w * 0.2, -w * 0.3), w * 0.13, Color(1, 0.8, 0.3, 0.35 * alpha))
					ci.draw_circle(pos + Vector2(w * 0.2, -w * 0.3), w * 0.07, Color(1, 0.88, 0.45, alpha))

# ===== 店ができる・ひらく（ユーザー指示 2026-12-27）。地図が見えるまで待ってから動く =====
const RISE := 0.9          # 建物が下から組み上がる秒
const OPEN_TIME := 3.4     # 「開店」の看板と、はじめの客
var stores_seen = null     # {店のid: 公開しているか}。null＝まだ見ていない（ロードした店は動かさない）
var rising := {}           # {店のid: 組み上がりはじめてからの秒}
var openings := {}         # {店のid: 公開してからの秒}
var route_pts := {}        # {店のid: 街からの道}

func raise_store(id) -> void:
	if not Motion.reduced:
		rising[id] = 0.0

func _watch_stores(delta: float) -> void:
	if not map_ready:
		return
	for box in [[rising, RISE], [openings, OPEN_TIME]]:
		for id in box[0].keys():
			box[0][id] += minf(delta, 0.05)
			if box[0][id] >= box[1]:
				box[0].erase(id)
				queue_redraw()
				open_fx.queue_redraw()
	var was = stores_seen
	stores_seen = {}
	for d in G.state.dungeons:
		stores_seen[d.id] = d.opened
		if was == null or Motion.reduced:
			continue
		if not was.has(d.id):
			raise_store(d.id)
		elif d.opened and not was[d.id]:
			openings[d.id] = 0.0
	if rising.size():
		queue_redraw()
	if openings.size():
		open_fx.queue_redraw()

func _draw_openings(ci: Control) -> void:
	var big := clampf(0.75 / (fit() * float(G.state.view.scale)), 1.0, 2.2)
	for d in G.state.dungeons:
		if not openings.has(d.id):
			continue
		var t: float = openings[d.id]
		var at := Vector2(d.x, screen_y(d.y))
		var k := clampf(t / 0.7, 0, 1)
		if k < 1:  # 光の輪が1つひろがる
			var ring := PackedVector2Array()
			for a in 41:
				ring.append(at + Vector2(cos(a / 40.0 * TAU), sin(a / 40.0 * TAU) * TILT) * (24 + 90 * big * sqrt(k)))
			ci.draw_polyline(ring, Color(1, 0.86, 0.48, 1 - k), 5 * big, true)
		var fade := clampf((OPEN_TIME - t) / 0.4, 0, 1)
		var drop := 0.0  # 看板が上から落ちて、2回はねる
		for h in [[0.0, 0.28, 60.0], [0.28, 0.5, 14.0], [0.5, 0.62, 4.0]]:
			if t >= h[0] and t < h[1]:
				var u: float = (t - h[0]) / (h[1] - h[0])
				drop = h[2] * (1 - u * u) if h[0] == 0.0 else h[2] * 4 * u * (1 - u)
		var c := at + Vector2(0, -96 - 38 * big - drop * big)
		var s := Vector2(92, 40) * big
		ci.draw_rect(Rect2(c - s / 2 + Vector2(3, 4) * big, s), Color(0, 0, 0, 0.4 * fade))
		ci.draw_rect(Rect2(c - s / 2, s), Color(Color("#7a4a22"), fade))
		ci.draw_rect(Rect2(c - s / 2, s).grow(-3 * big), Color(Color("#f3dca0"), fade))
		var f: Font = UI.font if UI.font != null else get_theme_default_font()
		var fs := int(26 * big)
		ci.draw_string(f, c + Vector2(-s.x / 2, fs * 0.36), "公開", HORIZONTAL_ALIGNMENT_CENTER, s.x, fs, Color(Color("#5a2c10"), fade))
		# はじめの客が、店の近くの道を歩いてくる
		var pts: PackedVector2Array = route_pts.get(d.id, PackedVector2Array())
		if t > 0.5 and pts.size() > 1:
			var w := _walk_size()
			var go := (1.0 - clampf((t - 0.5) / (OPEN_TIME - 0.7), 0, 1)) * 130.0 * big + 16
			var i := pts.size() - 1
			while i > 1 and go > pts[i].distance_to(pts[i - 1]):
				go -= pts[i].distance_to(pts[i - 1])
				i -= 1
			var dir := pts[i] - pts[i - 1]
			var pos := pts[i] - dir.normalized() * minf(go, dir.length())
			ci.draw_circle(pos, w * 0.17, Color(0, 0, 0, 0.35 * fade))
			ci.draw_texture_rect(PS.texture(WALK_ART[0], PS.facing(dir.x, dir.y), int(t * 6) % 4), Rect2(pos - Vector2(w / 2, w * 0.86), Vector2(w, w)), false, Color(1.15, 1.15, 1.15, minf(1.0, (t - 0.5) * 4) * fade))

# ふちが なめらかに消える、白い丸い光（色は描くときにつける）
static var _soft_dot_tex: ImageTexture
static func _soft_dot() -> ImageTexture:
	if _soft_dot_tex == null:
		_soft_dot_tex = _soft_tex(96, 96, func(x: float, y: float) -> float:
			var d := minf(1.0, sqrt(x * x + y * y))
			return pow(1.0 - d * d, 2.0))
	return _soft_dot_tex

# 上と左右へ なめらかに消える、光の柱（足もとは丸くとける）
static var _beam_tex: ImageTexture
static func _beam() -> ImageTexture:
	if _beam_tex == null:
		_beam_tex = _soft_tex(64, 192, func(x: float, y: float) -> float:
			var up := (1.0 - y) / 2.0  # 0＝足もと、1＝上のはし
			var side := pow(maxf(0.0, 1.0 - x * x), 2.5)
			return side * pow(1.0 - up, 1.6) * smoothstep(0.0, 0.1 + 0.02 * (1.0 - side), up))
	return _beam_tex

static func _soft_tex(w: int, h: int, alpha: Callable) -> ImageTexture:
	var im := Image.create(w, h, false, Image.FORMAT_RGBA8)
	for y in h:
		for x in w:
			im.set_pixel(x, y, Color(1, 1, 1, clampf(alpha.call((x + 0.5) / w * 2.0 - 1.0, (y + 0.5) / h * 2.0 - 1.0), 0.0, 1.0)))
	return ImageTexture.create_from_image(im)

func _ground_light(ci: Control, at: Vector2, r: float, color: Color) -> void:  # 地面にねかせた光
	ci.draw_texture_rect(_soft_dot(), Rect2(at - Vector2(r, r * TILT), Vector2(r, r * TILT) * 2.0), false, color)

func _draw_beam(ci: Control, at: Vector2, w: float, h: float, color: Color) -> void:  # 足もと（at）から立つ光
	ci.draw_texture_rect(_beam(), Rect2(at - Vector2(w, h * 0.95), Vector2(w * 2.0, h)), false, color)

# 1つめの店の後ろの、ほんのりした光
static var _warm_tex: GradientTexture2D
static func _warm() -> GradientTexture2D:
	if _warm_tex == null:
		var gr := Gradient.new()
		gr.set_color(0, Color(1, 0.98, 0.82, 1.0))
		gr.set_color(1, Color(1, 0.8, 0.35, 0))
		gr.add_point(0.45, Color(1, 0.92, 0.6, 0.85))
		_warm_tex = GradientTexture2D.new()
		_warm_tex.gradient = gr
		_warm_tex.width = 128
		_warm_tex.height = 128
		_warm_tex.fill = GradientTexture2D.FILL_RADIAL
		_warm_tex.fill_from = Vector2(0.5, 0.5)
		_warm_tex.fill_to = Vector2(1, 0.5)
	return _warm_tex

# 公開中の店の口の、ゆっくり明るくなる紫の光
static var _glow: GradientTexture2D
func _draw_glow(ci: Control) -> void:
	if _glow == null:
		var gr := Gradient.new()
		gr.set_color(0, Color(0.78, 0.45, 1, 0.85))
		gr.set_color(1, Color(0.6, 0.2, 1, 0))
		_glow = GradientTexture2D.new()
		_glow.gradient = gr
		_glow.fill = GradientTexture2D.FILL_RADIAL
		_glow.fill_from = Vector2(0.5, 0.5)
		_glow.fill_to = Vector2(1, 0.5)
	for d in G.state.dungeons:
		if d.opened:
			var s := 24.0 + 4.0 * sin(anim_t * 1.7 + d.x)
			ci.draw_texture_rect(_glow, Rect2(d.x - s, screen_y(d.y) - 22 - s * 0.8, s * 2, s * 1.6), false, Color(1, 1, 1, 0.5 + 0.16 * sin(anim_t * 1.7 + d.x)))

# うわさの波：店のまわりに広がる輪。始まったばかりは小さく、次の月は大きく広がる（色は種類ごと）
const BUZZ_REACH := [150.0, 90.0]  # のこり1か月・2か月の波の広さ
func _draw_buzz(ci: Control) -> void:
	var big := maxf(1.0, 0.75 / (fit() * float(G.state.view.scale)))  # 引いて見ても、輪が見える大きさ
	for d in G.state.dungeons:
		var seen := {}
		for w in d.buzz.waves:
			var n := 0
			for v in w.left:
				n += int(v)
			var key := "%s%d" % [w.kind, w.left.size()]
			if n <= 0 or seen.has(key):
				continue
			seen[key] = true
			var reach: float = BUZZ_REACH[w.left.size() - 1] * big
			var c := Color(Core.BUZZ_KINDS[w.kind].color)
			var strong := clampf(n / 14.0, 0.25, 1.0)
			for i in 2:
				var u := fposmod(anim_t / 3.2 + i * 0.5 + float(Core.BUZZ_KINDS.keys().find(w.kind)) * 0.13, 1.0)
				var r := 26.0 + (reach - 26.0) * u
				var pts := PackedVector2Array()
				for a in 41:
					var t := a / 40.0 * TAU
					pts.append(Vector2(d.x + cos(t) * r, screen_y(d.y) + sin(t) * r * TILT))
				ci.draw_polyline(pts, Color(c, (1.0 - u) * 0.95 * strong), 3.5 * big, true)

# うずしお（ゆっくり回る）と、海辺の街の沖の船（ゆれる）。game.js の renderSeaLife
func _draw_sea_fx() -> void:
	var ci: Control = sea_fx
	if not map_ready or life.is_empty():
		return
	ci.draw_set_transform_matrix(_view_matrix())
	_draw_glow(ci)
	_draw_buzz(ci)
	_draw_walkers(ci)
	var w = life.get("whirl")
	if w != null:
		var c := Vector2(w.x, screen_y(w.y))
		ci.draw_set_transform_matrix(_view_matrix() * Transform2D(0, Vector2(1, TILT), 0, c))
		ci.draw_circle(Vector2.ZERO, 34, Color(0.055, 0.2, 0.33, 0.5))
		var spin := -anim_t / 9.0 * TAU
		for a in [0.0, 120.0, 240.0]:
			var pts := PackedVector2Array()
			var rot := deg_to_rad(a) + spin
			for i in 13:
				var u := i / 12.0
				# M0 0 C8 -4 14 -14 8 -22 C2 -30 -14 -30 -24 -20 のおおよそ
				var p: Vector2
				if u <= 0.5:
					p = _bez(Vector2(0, 0), Vector2(8, -4), Vector2(14, -14), Vector2(8, -22), u * 2)
				else:
					p = _bez(Vector2(8, -22), Vector2(2, -30), Vector2(-14, -30), Vector2(-24, -20), u * 2 - 1)
				pts.append(p.rotated(rot))
			ci.draw_polyline(pts, Color(0.75, 0.9, 1, 0.6), 3.0, true)
		ci.draw_set_transform_matrix(_view_matrix())
	for ship in life.get("ships", []):
		var bob := sin(anim_t * TAU / 3.6 + ship.x) * 1.5
		var o := Vector2(ship.x, screen_y(ship.y) + bob)
		var sx := -1.0 if ship.flip else 1.0
		var tf := func(pts: Array) -> PackedVector2Array:
			var out := PackedVector2Array()
			for p in pts:
				out.append(o + Vector2(p.x * sx, p.y))
			return out
		ci.draw_set_transform_matrix(_view_matrix() * Transform2D(0, Vector2(1, 0.18), 0, o + Vector2(6 * sx, 2)))
		ci.draw_circle(Vector2.ZERO, 22, Color(0.91, 0.97, 1, 0.35))
		ci.draw_set_transform_matrix(_view_matrix())
		ci.draw_colored_polygon(tf.call([Vector2(-16, -4), Vector2(16, -4), Vector2(11, 4), Vector2(-12, 4)]), Color("#7a4a26"))
		ci.draw_polyline(tf.call([Vector2(-16, -4), Vector2(16, -4), Vector2(11, 4), Vector2(-12, 4), Vector2(-16, -4)]), Color("#3c2210"), 1.5)
		ci.draw_line(o + Vector2(0, -4), o + Vector2(0, -30), Color("#3c2210"), 2)
		var sail := []
		var back := []
		for i in 9:
			var u := i / 8.0
			sail.append(_bez(Vector2(1, -28), Vector2(14, -18) , Vector2(14, -18), Vector2(2, -8), u))
			back.append(_bez(Vector2(-1, -26), Vector2(-11, -18), Vector2(-11, -18), Vector2(-1, -10), u))
		ci.draw_colored_polygon(tf.call(back), Color("#e2d6bc"))
		ci.draw_colored_polygon(tf.call(sail), Color("#f5ecd8"))
		ci.draw_colored_polygon(tf.call([Vector2(0, -30), Vector2(8, -28), Vector2(0, -26)]), Color("#d8463a"))

static func _bez(a: Vector2, b: Vector2, c: Vector2, d: Vector2, u: float) -> Vector2:
	var v := 1.0 - u
	return a * v * v * v + b * 3 * v * v * u + c * 3 * v * u * u + d * u * u * u

func _view_matrix() -> Transform2D:
	var v: Dictionary = G.state.view
	var k := fit() * float(v.scale)
	return Transform2D(0, Vector2(k, k), 0, fit_offset() + fit() * Vector2(v.x, v.y))

# 人の多さ（game.js の renderPopulationLayer）：街のまわりを赤くうすく
func _draw_population() -> void:
	var key := _cache_path() + str(G.state.map.cities.size())
	if population_key != key:
		population_key = key
		population = [PackedInt32Array(), PackedVector2Array(), PackedColorArray()]
		var y := 45
		while y < G.WORLD_H:
			var x := 45
			while x < G.WORLD_W:
				var v := G.populationAt(x, y)
				if v >= 6:
					_add_crowd(Vector2(x, screen_y(y)), clampf(v * 1.25, 15, 88), 0.22 if v > 70 else 0.11 if v > 28 else 0.06)
				x += 42
			y += 42
	if population[0].size():
		RenderingServer.canvas_item_add_triangle_array(get_canvas_item(), population[0], population[1], population[2])

# 人の多い所の、うすい赤の丸を1つ足す（ぜんぶまとめて1回で描く）
func _add_crowd(at: Vector2, r: float, a: float) -> void:
	var first: int = population[1].size()
	var c := Color(0.62, 0.16, 0.08, a * 0.16)
	for i in 32:
		population[1].append(at + Vector2(cos(i / 32.0 * TAU) * r, sin(i / 32.0 * TAU) * r * TILT))
		population[2].append(c)
		if i > 1:
			population[0].append_array(PackedInt32Array([first, first + i - 1, first + i]))

# 冒険者が歩く道（街からダンジョンまで、来る人が多いと太い）
func _draw_routes() -> void:
	walk_paths = []
	route_pts = {}
	for d in G.state.dungeons:
		var near = G.cityAccess(d.x, d.y)
		if near == null:
			continue
		var pts := PackedVector2Array()
		for p in near.points:
			pts.append(Vector2(p.x, screen_y(p.y)))
		route_pts[d.id] = pts
		var v: float = d.last.get("visitors", 0)
		if d.opened and pts.size() > 1:
			var walk = _walk_path(d, pts)
			if walk != null:
				walk_paths.append(walk)
		var w := 3.0 if v > 24 else 2.0 if v > 10 else 1.3
		draw_polyline(pts, Color("#ffd17a"), w, true)
		if pts.size() > 1:
			var tip := pts[pts.size() - 1]
			var dir := (tip - pts[pts.size() - 2]).normalized()
			draw_colored_polygon(PackedVector2Array([tip, tip - dir * 12 + dir.orthogonal() * 5, tip - dir * 12 - dir.orthogonal() * 5]), Color("#ffd17a"))

# 名前のふだ：ほかの名前や建物と重ならない置き場所を、近い順にためしてえらぶ
func _draw_labels(ci: Control) -> void:
	var boxes: Array = []
	var placed: Array = []
	for c in G.state.map.cities:
		var cw := 46.0 if Core.truthy(c.get("capital")) else 34.0
		boxes.append(Rect2(c.x - cw, screen_y(c.y) - cw * 1.4, cw * 2, cw * 1.4 + 8))
	for d in G.state.dungeons:
		boxes.append(Rect2(d.x - 38, screen_y(d.y) - 72, 76, 80))
		var tag = _buzz_tag(d)
		if tag != null:
			boxes.append(tag.box)
	for ship in life.get("ships", []):
		boxes.append(Rect2(ship.x - 24, screen_y(ship.y) - 34, 48, 44))
	for r in covers:  # 左のボタンや小窓の下には、名前を置かない
		boxes.append(_view_matrix().affine_inverse() * r)
	for m in G.state.mines:
		boxes.append(Rect2(m.x - 14, screen_y(m.y) - 27, 28, 32))
	for f in G.state.farms + G.state.pharmacies:
		boxes.append(Rect2(f.x - 30, screen_y(f.y) - 40, 60, 46))
	for r in G.state.map.resources:
		boxes.append(Rect2(r.x - 12, screen_y(r.y) - 23, 24, 26))
	var ruins := free_ruins()
	for r in ruins:
		boxes.append(Rect2(r.x - 32, screen_y(r.y) - 52, 64, 57))
	var items: Array = []
	for c in G.state.map.cities:
		if cloud_fade > 0 and Core.truthy(c.get("outer")):  # 雲が晴れきってから、外の街の名前を出す
			continue
		var cap := Core.truthy(c.get("capital"))
		items.append({"text": c.name, "x": c.x, "y": screen_y(c.y), "size": 36 if cap else 30, "color": Color("#ffe08a") if cap else Color("#fff4ce"), "rank": 0 if cap else 1, "gap": 58 if cap else 44, "top": 68 if cap else 50})
	for r in ruins if fit() * float(G.state.view.scale) > 0.42 else []:  # 引いて見るときは、廃墟の名前を出さない（名札でうまるため）
		items.append({"text": "%s（廃墟）" % r.name, "x": r.x, "y": screen_y(r.y), "size": 22, "color": Color("#f4ecd8"), "rank": 2, "gap": 26, "top": 36})
	for d in G.state.dungeons:
		var stars: int = G.starCount(d)
		items.append({"text": d.name + ("　★%.1f" % d.rating if stars else ""), "x": d.x, "y": screen_y(d.y), "size": 22, "color": Color("#ffe39a"), "rank": 3, "gap": 42, "top": 74, "profit": int(G.js_round(float(d.last.get("profit", 0)))) if d.last.get("visitors", 0) else null})
	# 土地の名札：名前と むずかしさ（外の土地が開いてから）
	if _is_open() and cloud_fade <= 0:
		var seen_lands: Array = []
		for c in G.state.map.cities:
			var land: Dictionary = G.landOf(c)
			if seen_lands.has(land.name):
				continue
			seen_lands.append(land.name)
			var mid := Vector2.ZERO
			var list: Array = land.cities if land.cities.size() else G.state.map.cities.filter(func(x): return not Core.truthy(x.get("outer")))
			for q in list:
				mid += Vector2(q.x, screen_y(q.y)) / list.size()
			items.append({"text": "%s　%s" % [land.name, G.LAND_RANKS[land.rank].name], "x": mid.x, "y": mid.y, "size": 40, "color": G.LAND_RANKS[land.rank].color, "rank": 4, "gap": 0, "top": 30})
	# 自分の店の名札を いちばん先に置く（主役。ほかの名前がよける）
	items.sort_custom(func(a, b): return (a.rank + 4) % 7 < (b.rank + 4) % 7)
	# 地図を引いて見ても読めるよう、画面での字の大きさに下限をつける
	var zoom := fit() * float(G.state.view.scale)
	for item in items:
		item.size = maxf(item.size, [19.0, 17.0, 14.0, 16.0, 19.0][item.rank] / zoom)
	var f: Font = UI.font if UI.font != null else get_theme_default_font()
	var shown := _view_matrix().affine_inverse() * Rect2(0, pad_top + 8, size.x, size.y - pad_top - pad_bottom - 16)  # いま見えている所。はみ出る置き場所は、なるべくえらばない
	for item in items:
		var h: float = item.size
		var tw: float = f.get_string_size(item.text, HORIZONTAL_ALIGNMENT_LEFT, -1, int(h)).x
		var w := tw
		if item.get("profit") != null:  # 先月のもうけ
			item.more = "先月%+d" % item.profit
			item.more_x = tw + h * 0.7
			w = item.more_x + f.get_string_size(item.more, HORIZONTAL_ALIGNMENT_LEFT, -1, int(h)).x
		var g: float = item.gap
		var x: float = item.x
		var y: float = item.y
		var spots := [["start", x + g, y - 4], ["end", x - g, y - 4], ["middle", x, y + h + 4], ["middle", x, y - item.top - 4],
			["start", x + g - 4, y - item.top + 4], ["start", x + g - 4, y + h], ["end", x - g + 4, y - item.top + 4], ["end", x - g + 4, y + h],
			["start", x + g + 18, y + h * 1.6], ["end", x - g - 18, y - item.top - h * 0.6],
			["middle", x, y + h * 2.6], ["middle", x, y - item.top - h * 1.7], ["end", x - g - 18, y + h * 2.2], ["start", x + g + 18, y - item.top - h * 1.2]]
		var best = null
		for i in spots.size():
			var s: Array = spots[i]
			var x0: float = s[1] if s[0] == "start" else s[1] - w if s[0] == "end" else s[1] - w / 2
			var b := Rect2(x0 - h * 0.6, s[2] - h * 1.05, w + h * 1.2, h * 1.5)
			var cost := i * 12.0
			if shown.has_point(Vector2(x, y)):
				cost += (b.get_area() - _overlap(b, shown)) * 6
			for p in placed:
				cost += _overlap(b, p) * 6
			for p in boxes:
				cost += _overlap(b, p) * 5
			if best == null or cost < best.cost:
				best = {"cost": cost, "x0": x0, "y": s[2], "b": b}
		# 廃墟の名前は、どこに置いても ほかの名札に重なるなら出さない（店の名前を かくさない）
		if item.rank == 2 and placed.any(func(p): return _overlap(best.b, p) > 0):
			continue
		placed.append(best.b)
		item.pos = Vector2(best.x0, best.y)
		# 山や道の上でも読めるように、うすい板をしく（板は先に全部。となりの名前をかくさない）
		_plate(ci, Rect2(best.x0 - h * 0.55, best.y - h * 0.98, w + h * 1.1, h * 1.32), item.rank)
	for item in items:
		if not item.has("pos"):
			continue
		var h: float = item.size
		ci.draw_string_outline(f, item.pos, item.text, HORIZONTAL_ALIGNMENT_LEFT, -1, int(h), int(h * 0.2) + 2, Color(0.07, 0.06, 0.05, 0.88))
		ci.draw_string(f, item.pos, item.text, HORIZONTAL_ALIGNMENT_LEFT, -1, int(h), item.color)
		if item.has("more"):
			ci.draw_string(f, item.pos + Vector2(item.more_x, 0), item.more, HORIZONTAL_ALIGNMENT_LEFT, -1, int(h), UI.GOOD if item.profit >= 0 else UI.BAD)

# 名札の板：両はしがとがったリボン。店（rank 3）は紫に金のふち、街と廃墟はうすい黒
func _plate(ci: Control, r: Rect2, rank: int) -> void:
	var e := r.size.y * 0.32
	var a := r.position
	var b := r.end
	var pts := PackedVector2Array([a + Vector2(e, 0), Vector2(b.x - e, a.y), Vector2(b.x, a.y + r.size.y / 2), Vector2(b.x - e, b.y), Vector2(a.x + e, b.y), Vector2(a.x, a.y + r.size.y / 2)])
	var shop := rank == 3
	var up := Color(0.3, 0.17, 0.42, 0.95) if shop else Color(0.1, 0.08, 0.14, 0.62)
	var low := Color(0.12, 0.06, 0.2, 0.95) if shop else Color(0.05, 0.04, 0.08, 0.74)
	ci.draw_polygon(pts, PackedColorArray([up, up, up.lerp(low, 0.5), low, low, up.lerp(low, 0.5)]))
	pts.append(pts[0])
	ci.draw_polyline(pts, UI.LINE if shop else Color(0.84, 0.7, 0.42, 0.7 if rank == 0 or rank == 4 else 0.32), r.size.y * (0.06 if shop else 0.04), true)

static func _overlap(a: Rect2, b: Rect2) -> float:
	var r := a.intersection(b)
	return r.get_area() if a.intersects(b) else 0.0

# ===== さわる =====
func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			zoom(1.15, mb.position)
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			zoom(1 / 1.15, mb.position)
		elif mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				dragging = true
				moved = false
				drag_from = mb.position
				view_from = Vector2(G.state.view.x, G.state.view.y)
			else:
				dragging = false
				if not moved:
					_click(mb.position)
		accept_event()
	elif event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		if dragging and not G.state.build.armed:
			var d := (mm.position - drag_from) / fit()
			if d.length() * fit() > 4:
				moved = true
			if moved:
				G.state.view.x = view_from.x + d.x
				G.state.view.y = view_from.y + d.y
				queue_redraw()
		var w := world_at(mm.position)
		hover_world = w
		hovered_point.emit(w, mm.position)
		if G.state.build.armed:
			site_fx.queue_redraw()

func zoom(factor: float, at: Vector2) -> void:
	var v: Dictionary = G.state.view
	var anchor := (at - fit_offset()) / fit()
	var old: float = v.scale
	var next := clampf(old * factor, 0.65, 3.2)
	v.x = anchor.x - (anchor.x - v.x) / old * next
	v.y = anchor.y - (anchor.y - v.y) / old * next
	v.scale = next
	queue_redraw()

func reset_view() -> void:
	G.state.view.x = 0
	G.state.view.y = 0
	G.state.view.scale = 1
	queue_redraw()

# 地図の上の押せる所（店・工場・飼育場・薬局・街）
func _spots() -> Array:
	var list: Array = []
	for d in G.state.dungeons:
		list.append({"type": "dungeon", "id": d.id, "name": d.name, "x": d.x, "y": screen_y(d.y) - 15})
	for m in G.state.mines:
		list.append({"type": "mine", "id": m.id, "name": "素材を掘る工場", "x": m.x, "y": screen_y(m.y) - 10})
	for f in G.state.farms:
		list.append({"type": "farm", "id": f.id, "name": "魔物飼育場", "x": f.x, "y": screen_y(f.y) - 14})
	for f in G.state.pharmacies:
		list.append({"type": "pharmacy", "id": f.id, "name": "魔導薬局", "x": f.x, "y": screen_y(f.y) - 14})
	for c in G.state.map.cities:
		list.append({"type": "city", "id": c.id, "name": c.name, "x": c.x, "y": screen_y(c.y) - 8})
	return list

# ===== ゲームパッド（pad.gd。グループ pad_points） =====
# 店や街の上に、見えない「えらぶ所」を置く（マウスには当たらない）
var _pins := {}
func pad_sync() -> void:
	var live := {}
	if not G.state.build.armed:
		for it in _spots():
			var p := to_screen(Vector2(it.x, it.y))
			if not Rect2(Vector2.ZERO, size).has_point(p):
				continue
			var key := "%s:%s" % [it.type, it.id]
			live[key] = true
			if not _pins.has(key):
				var c := Control.new()
				c.mouse_filter = Control.MOUSE_FILTER_IGNORE
				c.size = Vector2(52, 52)
				c.set_meta("pad_point", true)
				c.set_meta("pad_click", true)
				_pins[key] = c
				add_child(c)
			_pins[key].set_meta("pad_text", it.name)
			_pins[key].position = p - Vector2(26, 26)
	for key in _pins.keys():
		if not live.has(key):
			_pins[key].queue_free()
			_pins.erase(key)

func _first_spot() -> Vector2:
	var p: Dictionary = G.firstSites()[0].pos
	return Vector2(p.x, p.y)

func pad_siting() -> bool:
	return Core.truthy(G.state.build.armed)

# 矢印のカーソルが はじめに出る所：廃墟なら廃墟、ほかは「ちょうどよい」所
func pad_start() -> Vector2:
	var at := size / 2
	var ruin: bool = G.state.build.type == "dungeon" and G.state.build.kind == "ruin" and not G.state.map.ruins.is_empty()
	var good = Vector2(G.state.map.ruins[0].x, G.state.map.ruins[0].y) if ruin else _first_spot() if G.firstPicking() else G.nextSites()[0].pos if G.nextSites().size() else G.recommendedBuildPoint()
	if good != null:
		at = to_screen(Vector2(good.x, screen_y(good.y)))
	return global_position + at.clamp(Vector2(40, 40), size - Vector2(40, 40))

# クリックした所にいちばん近い施設・街（見た目の位置どうしでくらべる）
func _click(s: Vector2) -> void:
	var w := world_at(s)
	if G.state.build.armed:
		clicked_point.emit(w)
		return
	var px := w.x
	var py := screen_y(w.y)
	var best = null
	var list := _spots()
	for it in list:
		var d := Vector2(it.x - px, it.y - py).length()
		if best == null or d < best.d:
			best = {"type": it.type, "id": it.id, "d": d}
	var px_per_world := fit() * float(G.state.view.scale)
	if best != null and best.d <= maxf(48, 22 / px_per_world):
		picked.emit(best.type, best.id)
	else:
		picked.emit("", "")
