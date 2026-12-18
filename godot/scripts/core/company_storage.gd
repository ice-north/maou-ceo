extends RefCounted
# セーブ（company-storage.js の書き写し）。保存形式の version・保存しない項目・バックアップと古いセーブの残し方は JS と同じ。
# ちがいは中身の書き方だけ：JS は JSON の文字、Godot は var_to_bytes の バイト列（Godot の JSON は小数の最後の桁がずれるので、
# 読みなおしても同じ数にもどるバイト列にする。整数と小数の区別も残る）。置き場所は storage（get_item・set_item・remove_item を持つもの）。

const VERSION := 33
# 画面の開閉や操作中の値、正本から作り直せる値は保存しない
const TRANSIENT := ["adminOpen", "marketOpen", "resourcesOpen", "eventOpen", "scoreOpen", "reportOpen", "soulValue"]

# 中身を読む。読めなければ null（エラーの表示はしない）
static func _parse(raw):
	if not (raw is PackedByteArray) or raw.size() < 4:
		return null
	var saved = bytes_to_var(raw)
	return saved

static func decode(raw, validate: Callable):
	var saved = _parse(raw)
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
	if saved.get("version") is int and saved.version < VERSION:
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
	if inspect(previous, validate) == "old" and storage.get_item(key + "-old") == null:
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
