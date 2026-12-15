extends SceneTree
# pixel-sprites.js と scripts/pixel_sprites.gd のドット絵が同じかをくらべる（先に node godot/tools/sprite_fixtures.cjs）
const PS = preload("res://scripts/pixel_sprites.gd")

func _init() -> void:
	var data = JSON.parse_string(FileAccess.get_file_as_string("res://tests/sprite_fixtures.json"))
	var bad := 0
	var n := 0
	for key in data.frames:
		var p: PackedStringArray = key.split("|")
		var got := PS.frame(p[0], p[1], int(p[2]))
		n += 1
		if not _same(got, data.frames[key], key):
			bad += 1
	for key in data.treasures:
		var p: PackedStringArray = key.split("|")
		n += 1
		if not _same(PS.treasure(p[0], p[1], p[2]), data.treasures[key], key):
			bad += 1
	print("くらべた絵 %d、ちがった絵 %d" % [n, bad])
	print("JS と Godot のドット絵は、すべて同じでした" if bad == 0 else "ちがいがあります")
	quit(1 if bad else 0)

func _same(got: PackedStringArray, want: Array, key: String) -> bool:
	for i in want.size():
		if got[i] != want[i]:
			print("%s：%d番（%d, %d）が %s ではなく %s" % [key, i, i % 32, i / 32, want[i], got[i]])
			return false
	return true
