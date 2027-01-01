extends RefCounted
# セーブ（company-storage.js の書き写し）。保存形式の version・保存しない項目・バックアップと古いセーブの残し方は JS と同じ。
# ちがいは中身の書き方だけ：JS は JSON の文字、Godot は var_to_bytes の バイト列（Godot の JSON は小数の最後の桁がずれるので、
# 読みなおしても同じ数にもどるバイト列にする。整数と小数の区別も残る）。置き場所は storage（get_item・set_item・remove_item を持つもの）。

const Staff = preload("res://scripts/core/staff_roster.gd")
const Slack = preload("res://scripts/core/company_slack.gd")
const VERSION := 70
# 画面の開閉や操作中の値、正本から作り直せる値は保存しない
const TRANSIENT := ["adminOpen", "marketOpen", "resourcesOpen", "eventOpen", "scoreOpen", "reportOpen", "vitaValue"]

# 中身を読む。読めなければ null（エラーの表示はしない）
static func _parse(raw):
	if not (raw is PackedByteArray) or raw.size() < 4:
		return null
	var saved = bytes_to_var(raw)
	return saved

# 版41（持ち主の決定 2026-12-21）：魂の区分けをやめてヴィータに。版40のセーブは読むときに置きかえる（持ち主の指示）。
#   魂1つ → 普通10・銀30・金120・虹1000ヴィータ。魔力は10倍（1ヴィータ＝魔力1。称号の魔力も10倍にした）
const SOUL_TO_VITA := {"normal": 10, "silver": 30, "gold": 120, "rainbow": 1000}
static func migrate(saved):
	if not (saved is Dictionary) or not (saved.get("version") is int) or saved.version != 40 or not (saved.get("state") is Dictionary):
		return saved
	var s: Dictionary = saved.state.duplicate(true)
	var lots = s.get("soulLots")
	if not (lots is Array):
		return saved
	var vita := 0
	for lot in lots:
		if not (lot is Dictionary) or not SOUL_TO_VITA.has(lot.get("id")) or not (lot.get("count") is int):
			return saved
		vita += int(SOUL_TO_VITA[lot.id]) * int(lot.count)
	s.erase("soulLots")
	s.vita = vita
	s.saleDraft = {}
	var lord = s.get("lord")
	if lord is Dictionary and typeof(lord.get("power")) in [TYPE_INT, TYPE_FLOAT]:
		lord.power = lord.power * 10
	return {"version": 41, "state": s}

# 版42（社員の道）：社員に「えらんだ道」と「物語を見た月」がふえた。版40・41のセーブは、まだえらんでいない社員として引きつぐ
static func migrate42(saved):
	if not (saved is Dictionary) or not (saved.get("version") is int) or saved.version != 41 or not (saved.get("state") is Dictionary) or not (saved.state.get("people") is Array):
		return saved
	var s: Dictionary = saved.state.duplicate(true)
	for p in s.people:
		if not (p is Dictionary):
			return saved
		p.path = ""
		p.storyTurn = 0
	return {"version": 42, "state": s}

# 版43（うわさ）：店ごとに、街に知られた しかけの場所 rumors がふえた。前のセーブは、まだうわさのない店として引きつぐ
static func migrate43(saved):
	if not (saved is Dictionary) or not (saved.get("version") is int) or saved.version != 42 or not (saved.get("state") is Dictionary) or not (saved.state.get("dungeons") is Array):
		return saved
	var s: Dictionary = saved.state.duplicate(true)
	for d in s.dungeons:
		if not (d is Dictionary):
			return saved
		d.rumors = {}
	return {"version": 43, "state": s}

# 版44（売店）：店ごとに、店番 clerkId と薬草のねだん stallPrice がふえた。前のセーブは、店番のいない店として引きつぐ
static func migrate44(saved):
	if not (saved is Dictionary) or not (saved.get("version") is int) or saved.version != 43 or not (saved.get("state") is Dictionary) or not (saved.state.get("dungeons") is Array):
		return saved
	var s: Dictionary = saved.state.duplicate(true)
	for d in s.dungeons:
		if not (d is Dictionary):
			return saved
		d.clerkId = null
		d.stallPrice = "normal"
	return {"version": 44, "state": s}

# 版45（会話は1か月に2場面まで）：その月に見た会話 talkLog がふえた。前のセーブは、今月はまだ見ていないとして引きつぐ
static func migrate45(saved):
	if not (saved is Dictionary) or not (saved.get("version") is int) or saved.version != 44 or not (saved.get("state") is Dictionary):
		return saved
	var s: Dictionary = saved.state.duplicate(true)
	s.talkLog = {"turn": 0, "ids": []}
	return {"version": 45, "state": s}

# 版46（階をふやす）：店の方眼紙 d.rooms が、階の数ぶんの長さになった。前のセーブは、どの店も1つの階のままで引きつぐ
static func migrate46(saved):
	if not (saved is Dictionary) or not (saved.get("version") is int) or saved.version != 45 or not (saved.get("state") is Dictionary):
		return saved
	return {"version": 46, "state": saved.state}

# 版47（階は4つまで）：階段の出口が、階段とは別のパーツ landing になった
static func migrate47(saved):
	if not (saved is Dictionary) or not (saved.get("version") is int) or saved.version != 46 or not (saved.get("state") is Dictionary) or not (saved.state.get("dungeons") is Array):
		return saved
	var s: Dictionary = saved.state.duplicate(true)
	for d in s.dungeons:
		if not (d is Dictionary) or not (d.get("rooms") is Array):
			return saved
		for i in range(2500, d.rooms.size()):
			if d.rooms[i] is String and d.rooms[i] == "stairs":
				d.rooms[i] = "landing"
	return {"version": 47, "state": s}

# 版48（育つ常連）：店ごとに、名前のある常連 patrons・見なれた作り patronMap・今月の知らせ patronNews がふえた。前のセーブは、まだ常連のいない店として引きつぐ
static func migrate48(saved):
	if not (saved is Dictionary) or not (saved.get("version") is int) or saved.version != 47 or not (saved.get("state") is Dictionary) or not (saved.state.get("dungeons") is Array):
		return saved
	var s: Dictionary = saved.state.duplicate(true)
	for d in s.dungeons:
		if not (d is Dictionary):
			return saved
		d.patrons = []
		d.patronMap = {}
		d.patronNews = []
	return {"version": 48, "state": s}

# 版49（生還者の宿）：店ごとに、宿 inn と店主 hostId がふえた。前のセーブは、まだ宿のない店として引きつぐ
static func migrate49(saved):
	if not (saved is Dictionary) or not (saved.get("version") is int) or saved.version != 48 or not (saved.get("state") is Dictionary) or not (saved.state.get("dungeons") is Array):
		return saved
	var s: Dictionary = saved.state.duplicate(true)
	for d in s.dungeons:
		if not (d is Dictionary):
			return saved
		d.inn = {"built": false, "price": "normal"}
		d.hostId = null
	return {"version": 49, "state": s}

# 版50（3つのお金）：今月 買ったヴィータの数 fx がふえた。前のセーブは、まだ買っていないとして引きつぐ
static func migrate50(saved):
	if not (saved is Dictionary) or not (saved.get("version") is int) or saved.version != 49 or not (saved.get("state") is Dictionary):
		return saved
	var s: Dictionary = saved.state.duplicate(true)
	s.fx = {"turn": 0, "vita": 0}
	return {"version": 50, "state": s}

# 版51（本社）：本社の段階 castle がふえた。前のセーブは、小屋として引きつぐ
static func migrate51(saved):
	if not (saved is Dictionary) or not (saved.get("version") is int) or saved.version != 50 or not (saved.get("state") is Dictionary):
		return saved
	var s: Dictionary = saved.state.duplicate(true)
	s.castle = 0
	return {"version": 51, "state": s}

# 版52（社員の成長）：研修を受けた月 trainTurn と、先月の経験 gain がふえた。Lvと経験は引きつぐ
static func migrate52(saved):
	if not (saved is Dictionary) or not (saved.get("version") is int) or saved.version != 51 or not (saved.get("state") is Dictionary):
		return saved
	var s: Dictionary = saved.state.duplicate(true)
	if s.get("people") is Array:
		for p in s.people:
			if p is Dictionary:
				p.trainTurn = 0
				p.gain = {"xp": 0, "up": 0, "why": ""}
	return {"version": 52, "state": s}

# 版53（三番勝負と経歴）：受けている試験 exam、落ちた回数 tries、役職ごとの月の数 career がふえた。資格はいくつでも持てる
static func migrate53(saved):
	if not (saved is Dictionary) or not (saved.get("version") is int) or saved.version != 52 or not (saved.get("state") is Dictionary):
		return saved
	var s: Dictionary = saved.state.duplicate(true)
	s.exam = null
	if s.get("people") is Array:
		for p in s.people:
			if p is Dictionary:
				p.tries = {}
				p.career = {}
	return {"version": 53, "state": s}

# 版54（できることがふえる資格）：数字だけの資格をなくし、広さの研究を「迷宮建築士」にまとめた。
#   おばけ接客検定 → 登録薬草販売者。広さの研究をしていた会社は、総務部のはじめの人（いなければ はじめの社員）が、その分の迷宮建築士を持つ
const LICENSES_54 := ["trapper", "architect", "architect1", "poisonB", "poisonA", "seal", "beastkeeper", "herbalist", "boki3", "boki2", "boki1"]
static func migrate54(saved):
	if not (saved is Dictionary) or not (saved.get("version") is int) or saved.version != 53 or not (saved.get("state") is Dictionary):
		return saved
	var s: Dictionary = saved.state.duplicate(true)
	if not (s.get("people") is Array):
		return saved
	for p in s.people:
		if not (p is Dictionary) or not (p.get("licenses") is Array):
			continue
		var keep: Array = []
		for id in p.licenses:
			var to = "herbalist" if id in ["service1", "service2"] else id
			if LICENSES_54.has(to) and not keep.has(to):
				keep.append(to)
		p.licenses = keep
		if p.get("tries") is Dictionary:
			for id in p.tries.keys():
				if not LICENSES_54.has(id):
					p.tries.erase(id)
	if s.get("exam") is Dictionary and not LICENSES_54.has(s.exam.get("license")):
		s.exam = null
	var training: int = int(s.demons.get("training", 0)) if s.get("demons") is Dictionary else 0
	s.erase("demons")
	var heads: Array = s.people.filter(func(p): return p is Dictionary and s.get("general") is Array and s.general.has(p.get("id")))
	if heads.is_empty():
		heads = s.people
	if training >= 2 and heads.size() and heads[0] is Dictionary and heads[0].get("licenses") is Array:
		for id in ["architect", "architect1"].slice(0, 2 if training >= 4 else 1):
			if not heads[0].licenses.has(id):
				heads[0].licenses.append(id)
	return {"version": 54, "state": s}

# 版55（魔物飼育場）：飼育場の一覧 farms がふえた。前のセーブは、まだ建てていない会社として引きつぐ
static func migrate55(saved):
	if not (saved is Dictionary) or not (saved.get("version") is int) or saved.version != 54 or not (saved.get("state") is Dictionary):
		return saved
	var s: Dictionary = saved.state.duplicate(true)
	s.farms = []
	return {"version": 55, "state": s}

# 版56（魔導薬局と温泉）：薬局の一覧 pharmacies と、宿の温泉 inn.spa がふえた。前のセーブは、どちらもない会社として引きつぐ
static func migrate56(saved):
	if not (saved is Dictionary) or not (saved.get("version") is int) or saved.version != 55 or not (saved.get("state") is Dictionary):
		return saved
	var s: Dictionary = saved.state.duplicate(true)
	s.pharmacies = []
	if s.get("dungeons") is Array:
		for d in s.dungeons:
			if d is Dictionary and d.get("inn") is Dictionary:
				d.inn.spa = false
	return {"version": 56, "state": s}

# 版57（強壮薬と薬湯）：店ごとの tonic と、宿の薬湯 inn.herb がふえた。前のセーブは、どちらもなしで引きつぐ
static func migrate57(saved):
	if not (saved is Dictionary) or not (saved.get("version") is int) or saved.version != 56 or not (saved.get("state") is Dictionary):
		return saved
	var s: Dictionary = saved.state.duplicate(true)
	if s.get("dungeons") is Array:
		for d in s.dungeons:
			if d is Dictionary:
				d.tonic = ""
				if d.get("inn") is Dictionary:
					d.inn.herb = false
	return {"version": 57, "state": s}

# 版58（社員の探索と町のにぎわい）：trip・tripLast・finds と、towns・townNews がふえた。前のセーブは、まだ何もない会社として引きつぐ
static func migrate58(saved):
	if not (saved is Dictionary) or not (saved.get("version") is int) or saved.version != 57 or not (saved.get("state") is Dictionary):
		return saved
	var s: Dictionary = saved.state.duplicate(true)
	s.trip = null
	s.tripLast = null
	s.finds = []
	s.towns = {}
	s.townNews = []
	return {"version": 58, "state": s}

# 版59（社員は みんな1人だけの人物）：社員に who（人物表の id）がつき、hired.taken は その月に雇った人の who になった。
# 前のセーブの社員は、その種族の1人目にする（名前と能力値はそのまま）。同じ種族の2人目からは、人物表にない人（""）として のこす
static func migrate59(saved):
	if not (saved is Dictionary) or not (saved.get("version") is int) or saved.version != 58 or not (saved.get("state") is Dictionary) or not (saved.state.get("people") is Array) or not (saved.state.get("hired") is Dictionary):
		return saved
	var s: Dictionary = saved.state.duplicate(true)
	var used := {}
	for p in s.people:
		p.who = ""
		for id in Staff.ROSTER:
			if Staff.ROSTER[id].race == p.get("race"):
				if not used.has(id):
					p.who = id
					used[id] = true
				break
	s.hired.taken = []
	return {"version": 59, "state": s}

# 版60（称号を6つから10に）：前の称号は、同じ名前（または言いかえた名前）の称号に置きかえる。下がる人はいない
const RANK_MOVED := [0, 2, 3, 6, 8, 9]
static func migrate60(saved):
	if not (saved is Dictionary) or not (saved.get("version") is int) or saved.version != 59 or not (saved.get("state") is Dictionary) or not (saved.state.get("lord") is Dictionary):
		return saved
	var s: Dictionary = saved.state.duplicate(true)
	for key in ["rank", "celebrated"]:
		if not (s.lord.get(key) is int) or s.lord[key] < 0 or s.lord[key] >= RANK_MOVED.size():
			return saved
		s.lord[key] = RANK_MOVED[s.lord[key]]
	return {"version": 60, "state": s}

# 版61（城）：玉座の間 throne がふえた。前のセーブに城はないので、null
static func migrate61(saved):
	if not (saved is Dictionary) or not (saved.get("version") is int) or saved.version != 60 or not (saved.get("state") is Dictionary):
		return saved
	var s: Dictionary = saved.state.duplicate(true)
	s.throne = null
	return {"version": 61, "state": s}

# 版62（魔王城）：玉座の間に、魔王城を守りきった月 guard がふえた
static func migrate62(saved):
	if not (saved is Dictionary) or not (saved.get("version") is int) or saved.version != 61 or not (saved.get("state") is Dictionary):
		return saved
	var s: Dictionary = saved.state.duplicate(true)
	if s.get("throne") is Dictionary:
		s.throne.guard = 0
	return {"version": 62, "state": s}

# 版63（来年の方針と、ミルカの帳簿チェック）：帳簿に 方針・正解の数・月ごとの控えがふえた
static func migrate63(saved):
	if not (saved is Dictionary) or not (saved.get("version") is int) or saved.version != 62 or not (saved.get("state") is Dictionary):
		return saved
	var s: Dictionary = saved.state.duplicate(true)
	if s.get("books") is Dictionary:
		s.books.merge({"policy": null, "checks": 0, "checked": 0, "mark": null, "monthly": null})
		if s.books.get("reports") is Array:
			for r in s.books.reports:
				if r is Dictionary:
					r.merge({"policy": null, "checks": 0})
	return {"version": 63, "state": s}

# 版64：数か月かかる仕事（s.works）と、うわさの広がり（d.buzz）
static func migrate64(saved):
	if not (saved is Dictionary) or not (saved.get("version") is int) or saved.version != 63 or not (saved.get("state") is Dictionary):
		return saved
	var s: Dictionary = saved.state.duplicate(true)
	var lane := func(): return {"now": null, "next": null}
	s.merge({"works": {"build": lane.call(), "study": lane.call(), "people": lane.call(), "news": []}})
	if s.get("dungeons") is Array:
		for d in s.dungeons:
			if d is Dictionary:
				d.merge({"buzz": {"waves": [], "last": {}}})
	return {"version": 64, "state": s}

# 64→65：ゴーレムが ただで掘った数
static func migrate65(saved):
	if not (saved is Dictionary) or not (saved.get("version") is int) or saved.version != 64 or not (saved.get("state") is Dictionary):
		return saved
	var s: Dictionary = saved.state.duplicate(true)
	if s.get("dungeons") is Array:
		for d in s.dungeons:
			if d is Dictionary:
				d.merge({"golem": {"turn": 0, "n": 0}})
	return {"version": 65, "state": s}

# 65→66：先月 営業した形（中を変えた効き目をくらべる）。前のセーブは、まだくらべる形がないとして引きつぐ
static func migrate66(saved):
	if not (saved is Dictionary) or not (saved.get("version") is int) or saved.version != 65 or not (saved.get("state") is Dictionary):
		return saved
	var s: Dictionary = saved.state.duplicate(true)
	if s.get("dungeons") is Array:
		for d in s.dungeons:
			if d is Dictionary:
				d.merge({"ranRooms": {}})
	return {"version": 66, "state": s}

# 66→67：世界の形の作り方の番号。前のセーブは1（前の作り方のまま動かす）
static func migrate67(saved):
	if not (saved is Dictionary) or not (saved.get("version") is int) or saved.version != 66 or not (saved.get("state") is Dictionary):
		return saved
	var s: Dictionary = saved.state.duplicate(true)
	if s.get("map") is Dictionary:
		s.map.merge({"shape": 1})
	return {"version": 67, "state": s}

# 67→68：帳簿の「気になる行」（会社とダンジョンの slack）。前のセーブは、まだ何も起きていないとして引きつぐ
static func migrate68(saved):
	if not (saved is Dictionary) or not (saved.get("version") is int) or saved.version != 67 or not (saved.get("state") is Dictionary):
		return saved
	var s: Dictionary = saved.state.duplicate(true)
	s.merge({"slack": Slack.empty()})
	if s.get("dungeons") is Array:
		for d in s.dungeons:
			if d is Dictionary:
				d.merge({"slack": Slack.emptyShop()})
	return {"version": 68, "state": s}

# 68→69：お金でヴィータを買えなくした（今月 買った数の記録 fx をすてる）。ヴィータ変換器をなくした（置いてあった所は 床にもどす。工事の図面の中も）
static func migrate69(saved):
	if not (saved is Dictionary) or not (saved.get("version") is int) or saved.version != 68 or not (saved.get("state") is Dictionary):
		return saved
	var s: Dictionary = saved.state.duplicate(true)
	s.erase("fx")
	_no_converter(s)
	return {"version": 69, "state": s}

static func _no_converter(box) -> void:
	for k in box if box is Dictionary else box.size():
		if box[k] is Dictionary or box[k] is Array:
			_no_converter(box[k])
		elif box[k] is String and box[k] == "converter":
			box[k] = "path"

# 69→70：月の記録に「どの直しが効いたか」（last.change）がのることがある。前の記録にはないだけなので、そのまま読める
static func migrate70(saved):
	if not (saved is Dictionary) or not (saved.get("version") is int) or saved.version != 69 or not (saved.get("state") is Dictionary):
		return saved
	return {"version": 70, "state": saved.state}

static func decode(raw, validate: Callable):
	var saved = migrate70(migrate69(migrate68(migrate67(migrate66(migrate65(migrate64(migrate63(migrate62(migrate61(migrate60(migrate59(migrate58(migrate57(migrate56(migrate55(migrate54(migrate53(migrate52(migrate51(migrate50(migrate49(migrate48(migrate47(migrate46(migrate45(migrate44(migrate43(migrate42(migrate(_parse(raw)))))))))))))))))))))))))))))))
	if saved is Dictionary and saved.get("version") is int and saved.version == VERSION and saved.get("state") is Dictionary and validate.call(saved.state):
		return saved
	return null

# 読めない理由：empty（なし）/ old（古い形式）/ broken（こわれている）/ ok
static func inspect(raw, validate: Callable) -> String:
	if raw == null:
		return "empty"
	var saved = _parse(raw)
	if not (saved is Dictionary):
		return "broken"
	if saved.get("version") is int and saved.version < VERSION and decode(raw, validate) == null:
		return "old"
	return "ok" if decode(raw, validate) != null else "broken"

static func snapshot(state: Dictionary) -> Dictionary:
	var clean: Dictionary = state.duplicate(true)
	clean.build.armed = false
	clean.build.relocateId = null
	clean.view.dragging = false
	clean.view.moved = false
	clean.view.erase("start")
	clean.selected = null
	for key in TRANSIENT:
		clean.erase(key)
	for d in clean.dungeons:
		d.erase("bossState")
	return clean

static func encode(clean: Dictionary) -> PackedByteArray:
	return var_to_bytes({"version": VERSION, "state": clean})

# 保存する。前と同じなら false。状態が正しくなければ保存せずにエラー（JS の throw のかわりに null を返す）
static func save(storage, key: String, state: Dictionary, validate: Callable, manual: bool):
	var clean := snapshot(state)
	if not validate.call(clean):
		return null
	var raw := encode(clean)
	var previous = storage.get_item(key)
	if previous is PackedByteArray and previous == raw:
		return false
	# 古い形式のセーブは一度だけ別の場所に残す（上書きで消さない）
	var prev_parsed = _parse(previous) if previous != null else null
	if prev_parsed is Dictionary and prev_parsed.get("version") is int and prev_parsed.version < VERSION and storage.get_item(key + "-old") == null:
		storage.set_item(key + "-old", previous)
	var valid = decode(previous, validate)
	if valid != null and (manual or valid.state.turn != state.turn):
		storage.set_item(key + "-backup", previous)
	storage.set_item(key, raw)
	return true

static func load(storage, key: String, validate: Callable):
	var saved = decode(storage.get_item(key), validate)
	return saved.state if saved != null else null

# 置き場所：メモリーの中（テスト用）
class MemoryStorage:
	var items := {}
	func get_item(key: String):
		return items.get(key)
	func set_item(key: String, value) -> void:
		items[key] = value
	func remove_item(key: String) -> void:
		items.erase(key)

# 置き場所：user:// のファイル（1つのキー＝1つのファイル）
class FileStorage:
	var dir := "user://saves"
	func _init(path := "user://saves") -> void:
		dir = path
	func _path(key: String) -> String:
		return "%s/%s.sav" % [dir, key.validate_filename()]
	func get_item(key: String):
		var p := _path(key)
		if not FileAccess.file_exists(p):
			return null
		return FileAccess.get_file_as_bytes(p)
	func set_item(key: String, value) -> void:
		DirAccess.make_dir_recursive_absolute(dir)
		# いったん別のファイルに書いてから置きかえる（書くとちゅうで止まっても前のセーブがこわれない）
		var tmp := _path(key) + ".tmp"
		var f := FileAccess.open(tmp, FileAccess.WRITE)
		if f == null:
			push_error("保存できませんでした：%s" % key)
			return
		f.store_buffer(value)
		f.close()
		DirAccess.rename_absolute(tmp, _path(key))
	func remove_item(key: String) -> void:
		var p := _path(key)
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(p)
