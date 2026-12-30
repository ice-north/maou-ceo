extends RefCounted
# 効果音とBGMの管理（段階7.1）。音量設定（0% / 50% / 100%）をメニューから変更できる。
# 音源は godot/audio/ の中。WAV は自作のプログラムで合成した音、bgm_title.mp3・bgm_slots.mp3・bgm_vel.mp3・bgm_patrol.mp3 はユーザーが用意した曲（docs/ai-disclosure.md）。

static var bgm_vol := 0.5
static var se_vol := 0.7
static var _bgm_player: AudioStreamPlayer = null
static var _se_player: AudioStreamPlayer = null
static var _type_player: AudioStreamPlayer = null  # 文字を出す音（ほかの効果音を切らないように、べつに持つ）
static var _bgm_name := ""
static var _cache := {}
static var _fade := 1.0  # 1＝ふつう、0＝聞こえない
static var _fade_tween: Tween = null
static var _rising := false  # だんだん大きくしている途中（_fade_tween が動いている）
static var _left := {}  # 曲の名前 → 止めた所の秒（もどったとき、つづきから鳴らす）
const GAIN := {"vel": 1.6, "slots": 0.75, "title": 0.75, "patrol": 0.55}  # もとの音の大きさがちがう曲を、ほかの曲と同じ大きさに

const RISE := 1.0  # 曲は、無音から この秒数で大きくする（ユーザー指示 2026-12-30「音楽をフェードイン」）
const RISE_LONG := {"title": 3.0}

static func _load_wav(name: String) -> AudioStream:
	if _cache.has(name):
		return _cache[name]
	var path := "res://audio/%s.wav" % name
	var stream: AudioStream = null
	if ResourceLoader.exists(path):
		stream = load(path)
	if stream == null:
		var abs_path := ProjectSettings.globalize_path(path)
		if FileAccess.file_exists(abs_path):
			stream = AudioStreamWAV.load_from_file(abs_path)
	if stream == null and ResourceLoader.exists("res://audio/%s.mp3" % name):
		stream = load("res://audio/%s.mp3" % name)
	if stream is AudioStreamMP3:
		(stream as AudioStreamMP3).loop = name.begins_with("bgm_")
	if stream is AudioStreamWAV and name.begins_with("bgm_"):
		(stream as AudioStreamWAV).loop_mode = AudioStreamWAV.LOOP_FORWARD
		(stream as AudioStreamWAV).loop_end = int((stream as AudioStreamWAV).data.size() / 2)
	_cache[name] = stream
	return stream

static func _ensure(host: Node) -> void:
	if host == null or not is_instance_valid(host):
		return
	var tree := host.get_tree()
	if tree == null or tree.root == null:
		return
	if _bgm_player == null or not is_instance_valid(_bgm_player):
		_bgm_player = AudioStreamPlayer.new()
		_bgm_player.name = "MaouBGM"
		tree.root.add_child(_bgm_player)
	if _se_player == null or not is_instance_valid(_se_player):
		_se_player = AudioStreamPlayer.new()
		_se_player.name = "MaouSE"
		tree.root.add_child(_se_player)
	if _type_player == null or not is_instance_valid(_type_player):
		_type_player = AudioStreamPlayer.new()
		_type_player.name = "MaouType"
		_type_player.max_polyphony = 3
		tree.root.add_child(_type_player)
	_apply_volumes()

static func _apply_volumes() -> void:
	if _bgm_player != null and is_instance_valid(_bgm_player):
		_bgm_player.volume_db = -80.0 if bgm_vol * _fade <= 0.001 else linear_to_db(bgm_vol * 0.45 * float(GAIN.get(_bgm_name, 1.0)) * _fade)
	if _se_player != null and is_instance_valid(_se_player):
		_se_player.volume_db = -80.0 if se_vol <= 0.001 else linear_to_db(se_vol * 0.75)
	if _type_player != null and is_instance_valid(_type_player):
		_type_player.volume_db = -80.0 if se_vol <= 0.001 else linear_to_db(se_vol * 0.3)

# rise：大きくするのにかける秒（0なら、曲ごとの決まり）。top：つづきからでなく、頭から
static func play_bgm(host: Node, name: String, rise := 0.0, top := false) -> void:
	_ensure(host)
	if _bgm_player == null or not is_instance_valid(_bgm_player):
		return
	if _bgm_name == name and _bgm_player.playing and (_fade_tween == null or _rising):
		return
	var s := _load_wav("bgm_" + name)
	if s == null:
		return
	if _fade_tween != null:
		_fade_tween.kill()
		_fade_tween = null
	_fade = 0.0
	if _bgm_name != "" and _bgm_player.playing:
		_left[_bgm_name] = _bgm_player.get_playback_position()
	if top:
		_left.erase(name)
	_bgm_name = name
	_bgm_player.stream = s
	_apply_volumes()
	if bgm_vol > 0.001:
		_bgm_player.play(float(_left.get(name, 0.0)) if name == "vel" else 0.0)
	_rising = true
	_fade_tween = _bgm_player.create_tween()
	_fade_tween.tween_method(func(v: float): _fade = v; _apply_volumes(), 0.0, 1.0, rise if rise > 0.0 else float(RISE_LONG.get(name, RISE)))
	_fade_tween.tween_callback(func(): _fade_tween = null; _rising = false)

# その曲が鳴っているときだけ、小さくして止める
static func fade_if(host: Node, name: String, sec := 0.8) -> void:
	if _bgm_name == name:
		fade_bgm(host, sec)

# ほかの曲が鳴っていたら、小さくしてから次の曲へ
static func change_bgm(host: Node, name: String, sec := 0.6) -> void:
	if _bgm_player != null and is_instance_valid(_bgm_player) and _bgm_player.playing and _bgm_name != name:
		if name != "title":  # 遊んでいる間は、もどったとき つづきから鳴らす（タイトルからは、はじめから）
			_left[_bgm_name] = _bgm_player.get_playback_position()
		fade_bgm(host, sec, name)
	else:
		play_bgm(host, name)

# いまの曲を だんだん小さくして止める。next があれば、そのあとに鳴らす
static func fade_bgm(host: Node, sec := 1.5, next := "") -> void:
	_ensure(host)
	if _bgm_player == null or not is_instance_valid(_bgm_player):
		return
	if _fade_tween != null:
		_fade_tween.kill()
	_rising = false
	_fade_tween = _bgm_player.create_tween()
	_fade_tween.tween_method(func(v: float): _fade = v; _apply_volumes(), _fade, 0.0, sec)
	_fade_tween.tween_callback(func():
		_fade_tween = null
		_fade = 1.0
		_bgm_player.stop()
		_bgm_name = ""
		if next != "":
			play_bgm(_bgm_player, next))

static func play_se(host: Node, name: String) -> void:
	_ensure(host)
	if _se_player == null or not is_instance_valid(_se_player) or se_vol <= 0.001:
		return
	var s := _load_wav("se_" + name)
	if s == null:
		return
	_se_player.stream = s
	_apply_volumes()
	_se_player.play()

# 会話の文字が出る音「ポ」1つ（ユーザー指示 2026-12-29）。pitch＝声の高さ（人物ごと）
static func play_type(host: Node, pitch: float) -> void:
	_ensure(host)
	if _type_player == null or not is_instance_valid(_type_player) or se_vol <= 0.001:
		return
	_type_player.stream = _load_wav("se_type")
	_type_player.pitch_scale = pitch
	_type_player.play()

static func cycle_bgm(host: Node) -> void:
	bgm_vol = 0.0 if bgm_vol >= 0.9 else (1.0 if bgm_vol >= 0.4 else 0.5)
	_ensure(host)
	if _bgm_player != null and is_instance_valid(_bgm_player):
		if bgm_vol <= 0.001:
			_bgm_player.stop()
		elif not _bgm_player.playing and _bgm_name != "":
			_bgm_player.play()

static func cycle_se(host: Node) -> void:
	se_vol = 0.0 if se_vol >= 0.9 else (1.0 if se_vol >= 0.4 else 0.5)
	_ensure(host)
	if se_vol > 0.001:
		play_se(host, "button")

static func label_vol(v: float) -> String:
	return "OFF" if v <= 0.001 else ("中" if v < 0.9 else "大")
