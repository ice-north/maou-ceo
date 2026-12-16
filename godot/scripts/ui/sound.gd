extends RefCounted
# 効果音とBGM（experience.js の SOUND_NOTES・playSound・buttonSound・startBgm・stopBgm の書き写し）。
# 音のファイルは使わず、同じ高さ・長さ・波の形を起動してから合成する（AudioStreamWAV）。
# 設定はセーブとは別（user://sound.cfg）。音の機械がない所（headless）でも落ちない。ゲームの結果には関わらない。

const SOUND_NOTES := {
	"coin": [[988, .06, "square"], [1319, .12, "square"]],
	"absorb": [[330, .12, "sine"], [494, .12, "sine"], [740, .22, "sine"]],
	"fanfare": [[523, .12, "triangle"], [659, .12, "triangle"], [784, .12, "triangle"], [1047, .36, "triangle"]],
	"hit": [[180, .05, "square"]],
	"soul": [[660, .08, "sine"], [880, .14, "sine"]],
	"pop": [[420, .05, "triangle"], [260, .08, "triangle"]],
	"bell": [[784, .18, "sine"], [1175, .3, "sine"]],
	"click": [[880, .035, "triangle"], [1320, .05, "triangle"]],
	"back": [[660, .035, "triangle"], [440, .06, "triangle"]],
}
const BACK_WORDS := ["×", "閉じる", "とじる", "もどる", "戻る", "やめる"]
const RATE := 44100
# BGM：暗い短調。低いドローンと、まばらなベルの分散和音
const BGM_BEAT := 0.62
const BGM_ROOT := 110.0   # ラ（A2）
const BGM_CHORDS := [[0, 3, 7], [-4, 0, 3], [-7, -4, 0], [-5, -2, 2]]   # ラ短調：i → VI → iv → v
const BGM_STEPS := 128    # くり返しの長さ（和音4つ×2まわり、約79秒。JS はベルのならびがくり返さないが、ここは128拍でくり返す）
const BGM_RATE := 11025   # 1800Hz より上は切るので、低い細かさで足りる（作る時間を短く）
const BGM_MASTER := 0.35
const BGM_CUTOFF := 1800.0
# 操作（G.coreOp）ごとの音。HTML 版で playSound を呼んでいた所と同じ
const ROOM_PAINT_GAP := 300   # 塗っているあいだは、はじめの1回だけ（ミリ秒）

static var settingsPath := "user://sound.cfg"
static var played: Array = []     # 鳴らした音の名前の記録（テスト用。設定が切のときは入らない）
static var threaded := true       # BGM を裏のスレッドで作る（テストでは false）
static var bgmOn := false
static var _enabled = null
static var _streams := {}
static var _bgm_stream: AudioStreamWAV = null
static var _host: Node = null
static var _players: Array = []
static var _bgm_player: AudioStreamPlayer = null
static var _bgm_tween: Tween = null
static var _thread: Thread = null
static var _pending := ""
static var _loud_frame := -1
static var _paint_at := -100000

# ===== 設定（セーブとは別） =====
static func soundEnabled() -> bool:
	if _enabled == null:
		var cfg := ConfigFile.new()
		_enabled = cfg.load(settingsPath) != OK or str(cfg.get_value("sound", "enabled", "on")) != "off"
	return _enabled

static func setSoundEnabled(on: bool) -> void:
	_enabled = on
	var cfg := ConfigFile.new()
	cfg.set_value("sound", "enabled", "on" if on else "off")
	cfg.save(settingsPath)

# 設定を読み直す（テストで置き場所を変えたとき）
static func reloadSettings() -> void:
	_enabled = null

# ===== 波を作る =====
static func wave(type: String, phase: float) -> float:
	var p: float = phase - floor(phase)
	match type:
		"square": return 1.0 if p < 0.5 else -1.0
		"triangle": return 1.0 - 4.0 * absf((p + 0.25) - floor(p + 0.25) - 0.5)
	return sin(TAU * p)

# Web Audio と同じ音の大きさの形：0.0001 から attack 秒で peak へ、そこから len 秒目に 0.0001 へ（どちらも指数）
static func addTone(buf: PackedFloat32Array, rate: int, freq: float, start: float, length: float, type: String, peak: float, attack: float, tail: float, wrap := false) -> void:
	var total := buf.size()
	var i0 := int(round(start * rate))
	var n := int(round((length + tail) * rate))
	var na := maxi(1, int(round(attack * rate)))
	var nd := maxi(1, int(round(length * rate)) - na)
	var up := pow(peak / 0.0001, 1.0 / na)
	var down := pow(0.0001 / peak, 1.0 / nd)
	var g := 0.0001
	var step := freq / rate
	for i in n:
		var idx := i0 + i
		if idx >= total:
			if not wrap:
				break
			idx %= total
		buf[idx] += wave(type, step * i) * g
		if i < na:
			g *= up
		elif i < na + nd:
			g *= down

static func noteSamples(name: String) -> PackedFloat32Array:
	var notes: Array = SOUND_NOTES[name]
	var peak := 0.045 if name == "click" or name == "back" else 0.08
	var t := 0.0
	var end := 0.0
	for nt in notes:
		end = t + nt[1] + 0.02
		t += nt[1] * 0.85
	var buf := PackedFloat32Array()
	buf.resize(int(ceil(end * RATE)) + 1)
	t = 0.0
	for nt in notes:
		addTone(buf, RATE, nt[0], t, nt[1], nt[2], peak, 0.008, 0.02)
		t += nt[1] * 0.85
	return buf

static func toStream(buf: PackedFloat32Array, rate: int, loop := false) -> AudioStreamWAV:
	var bytes := PackedByteArray()
	bytes.resize(buf.size() * 2)
	for i in buf.size():
		bytes.encode_s16(i * 2, clampi(int(round(buf[i] * 32767.0)), -32768, 32767))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = rate
	w.stereo = false
	w.data = bytes
	if loop:
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD
		w.loop_begin = 0
		w.loop_end = buf.size()
	return w

static func soundStream(name: String) -> AudioStreamWAV:
	if not _streams.has(name):
		_streams[name] = toStream(noteSamples(name), RATE)
	return _streams[name]

# ===== BGM の楽譜（bgmBeat）：1拍ぶんの音 [高さHz, 長さ秒, 波, 大きさ, 立ち上がり秒] =====
static func bgmHz(n: float) -> float:
	return BGM_ROOT * pow(2.0, n / 12.0)

static func bgmBeat(step: int) -> Array:
	var chord: Array = BGM_CHORDS[(step / 16) % BGM_CHORDS.size()]
	var out := []
	if step % 16 == 0:
		out.append([bgmHz(chord[0]) / 2, BGM_BEAT * 17, "triangle", .09, 2.2])
		out.append([bgmHz(chord[0] + 7) / 2 * 1.003, BGM_BEAT * 17, "sine", .05, 2.6])
	var h := (((step + 7) * 2654435761) & 0xFFFFFFFF) % 7
	if step % 2 == 0 or h < 2:
		var tone: int = chord[(step >> 1) % 3] + 12 * (1 + (h % 2))
		out.append([bgmHz(tone), 2.4, "sine", .03 if h < 2 else .045, .02])
	return out

static func bgmSamples() -> PackedFloat32Array:
	var total := int(round(BGM_STEPS * BGM_BEAT * BGM_RATE))
	var buf := PackedFloat32Array()
	buf.resize(total)
	for step in BGM_STEPS:
		for t in bgmBeat(step):
			addTone(buf, BGM_RATE, t[0], step * BGM_BEAT, t[1], t[2], t[3], t[4], 0.05, true)
	# 高い音を切る（Web Audio の lowpass 1800Hz、Q は はじめの値の 1dB）。くり返しの つなぎ目のため2まわり通す
	var w0 := TAU * BGM_CUTOFF / BGM_RATE
	var alpha := sin(w0) / (2.0 * pow(10.0, 1.0 / 20.0))
	var cw := cos(w0)
	var a0 := 1.0 + alpha
	var b0 := (1.0 - cw) / 2.0 / a0
	var b1 := (1.0 - cw) / a0
	var a1 := -2.0 * cw / a0
	var a2 := (1.0 - alpha) / a0
	var x1 := 0.0
	var x2 := 0.0
	var y1 := 0.0
	var y2 := 0.0
	var out := PackedFloat32Array()
	out.resize(total)
	for lap in 2:
		var from := total - 2000 if lap == 0 else 0
		for i in range(from, total):
			var x := buf[i]
			var y := b0 * x + b1 * x1 + b0 * x2 - a1 * y1 - a2 * y2
			x2 = x1
			x1 = x
			y2 = y1
			y1 = y
			if lap == 1:
				out[i] = y * BGM_MASTER
	return out

static func bgmStream() -> AudioStreamWAV:
	if _bgm_stream == null:
		_bgm_stream = toStream(bgmSamples(), BGM_RATE, true)
	return _bgm_stream

# ===== 鳴らす =====
static func _tree() -> SceneTree:
	return Engine.get_main_loop() as SceneTree

static func _ready_host() -> Node:
	if _host != null and is_instance_valid(_host):
		return _host
	var tree := _tree()
	if tree == null or tree.root == null:
		return null
	_host = Node.new()
	_host.name = "Sound"
	_players = []
	for i in 4:
		var p := AudioStreamPlayer.new()
		_host.add_child(p)
		_players.append(p)
	_bgm_player = AudioStreamPlayer.new()
	_host.add_child(_bgm_player)
	_host.tree_exiting.connect(_on_exit)
	tree.root.add_child.call_deferred(_host)
	return _host

static func _on_exit() -> void:
	if _thread != null:
		_thread.wait_to_finish()
		_thread = null
	bgmOn = false
	_host = null

static func playSound(name: String) -> void:
	if not soundEnabled() or not SOUND_NOTES.has(name):
		return
	if name != "click" and name != "back":
		_pending = ""
		_loud_frame = Engine.get_process_frames()
	played.append(name)
	if played.size() > 200:
		played = played.slice(-100)
	var host := _ready_host()
	if host == null or not host.is_inside_tree():
		if host != null:
			_play_later.call_deferred(name)
		return
	_play_now(name)

static func _play_later(name: String) -> void:
	if _host != null and is_instance_valid(_host) and _host.is_inside_tree():
		_play_now(name)

static func _play_now(name: String) -> void:
	var pick: AudioStreamPlayer = _players[0]
	for p in _players:
		if not p.playing:
			pick = p
			break
	pick.stream = soundStream(name)
	pick.play()

# ボタンを押した音：ほかの効果音を鳴らすボタンでは鳴らさない（同じ押しで2つ重ねない）
static func buttonSound(button: BaseButton) -> void:
	if not is_instance_valid(button) or str(button.get_meta("sound", "")) == "none":
		return
	if _loud_frame == Engine.get_process_frames():
		return
	var text := ""
	if button is Button:
		text = (button as Button).text.strip_edges()
	_pending = "back" if BACK_WORDS.has(text) or str(button.get_meta("sound", "")) == "back" else "click"
	_flush.call_deferred()

static func _flush() -> void:
	if _pending != "" and _loud_frame != Engine.get_process_frames():
		var name := _pending
		_pending = ""
		playSound(name)
	_pending = ""

# すべてのボタンに耳をつける（画面のファイルを1つずつ直さなくてよいように、木に入ったボタンを見る）と、操作の音
static func install(tree: SceneTree, core = null) -> void:
	if not tree.node_added.is_connected(_on_node_added):
		tree.node_added.connect(_on_node_added)
	if core != null:
		core.opHook = opSound

static func _on_node_added(n: Node) -> void:
	if n is BaseButton and not n.has_meta("sound_hooked"):
		n.set_meta("sound_hooked", true)
		n.pressed.connect(buttonSound.bind(n))

# 操作（G.coreOp）の音：HTML 版で、その操作のあとに playSound を呼んでいた所
static func opSound(fn: String, args: Array, r) -> void:
	if not (r is Dictionary) or not r.get("ok", false):
		return
	match fn:
		"absorbSouls": playSound("absorb")
		"forgePart": playSound("fanfare")
		"takeExam": playSound("fanfare" if r.get("passed", false) else "back")
		"widenEntrance", "templateRooms": playSound("coin")
		"undoRooms": playSound("pop")
		"fillChest":
			if str(args[1]).begins_with("my-"):   # 製作部で作った宝だけ
				playSound("coin")
		"placeRoom":
			var now := Time.get_ticks_msec()
			if now - _paint_at >= ROOM_PAINT_GAP:
				playSound("pop" if str(args[2]) == "" else "coin")
			_paint_at = now

# 巡回観察（patrolStatus）：冒険者が倒れた（soul）・魔物をたおした（pop）・宝を見つけて持ち帰る（coin）。
# 音の出るできごとが1〜2つ進んだら、いちばん新しいものの音（早送りでたくさん進んだときは鳴らさない）
static func patrolEvents(plan: Dictionary) -> Array:
	var events := []
	for a in plan.adventurers:
		for v in a.visits:
			var ev := str(v.get("event", ""))
			if ev == "fall":
				events.append({"t": v.leave, "kind": "defeated"})
			elif ev == "win" and v.get("kills") is Array and v.kills.size() > 0:
				events.append({"t": v.leave, "kind": "monster"})
			elif ev == "loot" and not [null, false, 0, ""].has(a.get("loot")):
				events.append({"t": v.leave, "kind": "loot"})
	events.sort_custom(func(x, y): return x.t < y.t)
	return events

static func patrolTick(view: Node, plan: Dictionary, time: float, paused: bool) -> void:
	if not view.has_meta("sound_list"):
		view.set_meta("sound_list", patrolEvents(plan))
	var done := 0
	var last = null
	for e in view.get_meta("sound_list"):
		if e.t <= time:
			done += 1
			last = e
	var fresh: int = done - int(view.get_meta("sound_events", 0))
	view.set_meta("sound_events", done)
	if fresh > 0 and fresh <= 2 and not paused:
		playSound({"defeated": "soul", "monster": "pop", "loot": "coin"}[last.kind])

# ===== BGM =====
static func startBgm() -> void:
	if bgmOn or not soundEnabled():
		return
	var host := _ready_host()
	if host == null:
		return
	bgmOn = true
	if _bgm_stream != null or not threaded:
		_bgm_play()
	elif _thread == null:
		_thread = Thread.new()
		_thread.start(_bgm_build)

static func _bgm_build() -> void:
	var s := toStream(bgmSamples(), BGM_RATE, true)
	_bgm_done.call_deferred(s)

static func _bgm_done(s: AudioStreamWAV) -> void:
	_bgm_stream = s
	if _thread != null:
		_thread.wait_to_finish()
		_thread = null
	if bgmOn:
		_bgm_play()

static func _bgm_play() -> void:
	if _host == null or not is_instance_valid(_host):
		return
	if not _host.is_inside_tree():
		_bgm_play.call_deferred()
		return
	_bgm_player.stream = bgmStream()
	_bgm_player.volume_db = -70.0
	_bgm_player.play()
	if _bgm_tween != null:
		_bgm_tween.kill()
	_bgm_tween = _host.create_tween()
	_bgm_tween.tween_property(_bgm_player, "volume_db", 0.0, 3.0)   # 0.0001 から3秒かけて（指数＝dB でまっすぐ）

static func stopBgm() -> void:
	if not bgmOn:
		return
	bgmOn = false
	if _host == null or not is_instance_valid(_host) or not _host.is_inside_tree() or not _bgm_player.playing:
		return
	if _bgm_tween != null:
		_bgm_tween.kill()
	_bgm_tween = _host.create_tween()
	_bgm_tween.tween_property(_bgm_player, "volume_db", -70.0, 0.6)
	_bgm_tween.tween_callback(_bgm_player.stop)

static func bgmPlaying() -> bool:
	return bgmOn
