extends SceneTree
# 台本の読み方を JS とくらべる：場面・行・まちがいの文・せりふの文節の区切り。
#   node godot/tools/export_story.cjs → godot --headless --path godot --script res://tests/story_compare.gd
const Story = preload("res://scripts/story/story.gd")

var bad := 0

func check(where: String, a, b) -> void:
	if str(a) != str(b):
		bad += 1
		if bad <= 20:
			print("ちがう：%s\n  Godot %s\n  JS    %s" % [where, str(a).left(300), str(b).left(300)])

func strip(lines: Array) -> Array:
	return lines.map(func(l): return {"who": l.get("who"), "face": l.get("face"), "text": l.text, "bg": l.bg})

func _init() -> void:
	var f := FileAccess.open("res://tests/story_fixtures.json", FileAccess.READ)
	var fx: Dictionary = JSON.parse_string(f.get_as_text())
	Story.load_story()
	check("まちがい", Story.STORY_ERRORS, fx.errors)
	check("場面の名前", Story.STORY.keys(), fx.scenes.keys())
	var lines := 0
	for id in fx.scenes:
		var js: Dictionary = fx.scenes[id]
		var gd = Story.STORY.get(id)
		if gd == null:
			check("場面 " + id, null, "ある")
			continue
		check("見出し " + id, gd.title, js.title)
		check("行の数 " + id, gd.lines.size(), js.lines.size())
		for i in mini(gd.lines.size(), js.lines.size()):
			var a: Dictionary = gd.lines[i]
			var b: Dictionary = js.lines[i]
			check("%s %d行" % [id, i], [a.get("who"), a.get("face"), a.text, a.bg], [b.who, b.face, b.text, b.bg])
			var ph: Array = Story.phrases(a.text).map(func(p): return p if p is String else "".join(p))
			check("%s %d行の文節" % [id, i], ph, b.phrases)
			lines += 1
	var errors: Array = []
	var scenes := Story.parseStory(fx.bad.source, errors)
	check("まちがった台本のまちがい", errors, fx.bad.errors)
	for id in fx.bad.scenes:
		check("まちがった台本 " + id, [scenes[id].title, strip(scenes[id].lines)], [fx.bad.scenes[id].title, fx.bad.scenes[id].lines])
	print("台本：%d場面・%d行をくらべた" % [fx.scenes.size(), lines])
	print("JS と Godot の台本の読み方は、すべて同じでした" if bad == 0 else "ちがいが %d か所あります" % bad)
	quit(1 if bad else 0)
