extends SceneTree
# 台本のたしかめ（HTML 版とくらべていた story_compare.gd のかわり）：
#   ・台本 story/story_text.txt と下書き story/scenario_draft.txt に、まちがった行がない
#   ・ゲームが使う場面（はじまりの物語と、会話 Story.talks() のすべて）が台本にある
#   ・台本と下書きに同じ名前の場面がない
#   ・台本エディター（tools/scenario-editor/used-scenes.js）の「ゲームで使用中」の場面の一覧が、story.gd と同じ
#   ・まちがった台本を読ませると、まちがいの文が出る
#   ・ゲームが使うせりふが、会話の枠に3行までで おさまる（全画面の場面も、地図の下の案内も）
# 使い方：godot --headless --path godot --script res://tests/story_test.gd
const Story = preload("res://scripts/story/story.gd")
const Slack = preload("res://scripts/core/company_slack.gd")
const TalkView = preload("res://scripts/ui/talk_view.gd")
const TextView = preload("res://scripts/ui/story_text_view.gd")

var ok := 0
var bad := 0

func check(what: String, pass_: bool, detail := "") -> void:
	if pass_:
		ok += 1
	else:
		bad += 1
		print("だめ：%s %s" % [what, detail])

func read(path: String) -> String:
	var f := FileAccess.open(path, FileAccess.READ)
	return f.get_as_text() if f else ""

func _init() -> void:
	Story.load_story()
	check("台本にまちがいがない", Story.STORY_ERRORS.is_empty(), str(Story.STORY_ERRORS))
	check("台本に場面がある", Story.STORY.size() > 30, str(Story.STORY.size()))
	var used: Array = ["legend", "prologue"]
	for t in Story.talks():
		used.append(t.id)
	for n in Story.notes():
		used.append(n.id)
	used.append_array(Story.SCREEN_TALKS)
	used.append_array(Story.SLACK_TALKS)
	var missing: Array = used.filter(func(id): return not Story.STORY.has(id))
	check("ゲームが使う場面がすべて台本にある", missing.is_empty(), str(missing))
	# 会話と出る条件の一覧（docs/talk-events.md）に、台本の場面がすべてのっている
	var list_doc := FileAccess.get_file_as_string(ProjectSettings.globalize_path("res://").path_join("../docs/talk-events.md"))
	var unlisted: Array = Story.STORY.keys().filter(func(id): return not list_doc.contains("`%s`" % id))
	check("会話の一覧 docs/talk-events.md に、すべての場面がある", unlisted.is_empty(), str(unlisted))
	# 背景・名場面・表情の絵
	var no_bg: Array = Story.BACKGROUNDS.values().filter(func(b): return not ResourceLoader.exists(Story.bgPath(b)))
	check("背景と名場面の絵が全部ある", no_bg.is_empty(), str(no_bg))
	var shown := {}
	for id in used:
		for l in Story.STORY[id].lines if Story.STORY.has(id) else []:
			shown[l.get("bg", "")] = true
	var idle: Array = Story.BACKGROUNDS.values().filter(func(b): return str(b).begins_with("cg_") and not shown.has(b))
	check("名場面の絵が、どれも使われている", idle.is_empty(), str(idle))
	for who in ["goblin", "witch"]:
		for f in Story.CAST[who].faces:
			check("%s の表情 %s の絵がある" % [who, f], ResourceLoader.exists("res://art/%s_%s.png" % [who, f]))
	var no_art: Array = Story.CAST.keys().filter(func(w): return Story.CAST[w].has("art") and not ResourceLoader.exists("res://art/%s_normal.png" % Story.CAST[w].art))
	check("立ち絵のある社員の絵が全部ある", no_art.is_empty(), str(no_art))
	var js := read("res://tools/scenario-editor/story-view.js")
	var no_js: Array = Story.BACKGROUNDS.keys().filter(func(k): return not js.contains('"%s": "%s"' % [k, Story.BACKGROUNDS[k]]))
	check("台本エディターの背景の一覧が、ゲームと同じ", no_js.is_empty(), str(no_js))
	for id in used:
		check("場面 %s に行がある" % id, Story.STORY.has(id) and Story.STORY[id].lines.size() > 0)

	var draft_errors: Array = []
	var draft := Story.parseStory(read("res://story/scenario_draft.txt"), draft_errors)
	check("下書きにまちがいがない", draft_errors.is_empty(), str(draft_errors))
	var both: Array = draft.keys().filter(func(id): return Story.STORY.has(id))
	check("台本と下書きに同じ名前の場面がない", both.is_empty(), str(both))

	# 台本エディターの一覧（tools/scenario-editor/used-scenes.js の ED_USED_IDS）
	var src := read("res://tools/scenario-editor/used-scenes.js")
	check("台本エディターに ED_USED_IDS がある", src.contains("const ED_USED_IDS"))
	var ed_ids: Array = []
	var rx := RegEx.create_from_string("\"(\\w+)\"")
	for m in rx.search_all(src.substr(src.find("["))):
		ed_ids.append(m.get_string(1))
	var gd_ids: Array = used.duplicate()
	ed_ids.sort()
	gd_ids.sort()
	check("台本エディターの「ゲームで使用中」が story.gd と同じ", ed_ids == gd_ids, "\n  エディター %s\n  story.gd   %s" % [ed_ids, gd_ids])

	var errors: Array = []
	Story.parseStory("せりふ：前\n＃1x\n＃ok　見出し\n背景：海\nだれか：こんにちは\nこれは形がちがう\n", errors)
	check("まちがった台本はまちがいの文が出る", errors.size() >= 4, str(errors))

	# せりふが3行まで（talk_view.gd の文字の欄と同じ幅・字の大きさで並べてみる）
	var tv := TextView.new()
	var long: Array = []
	var scenes: Array = [["legend", true], ["prologue", true]]
	for t in Story.talks():
		scenes.append([t.id, t.scene])
	for n in Story.notes():
		scenes.append([n.id, false])
	for id in Story.SCREEN_TALKS:
		scenes.append([id, id in Story.FULL_TALKS])
	for pair in scenes:
		var full: bool = pair[1]
		tv.size = Vector2(884, 140) if full else TalkView.GUIDE - Vector2(72, 88)
		tv.font_size = 25 if full else 22
		var lines: Array = Story.storyLines(pair[0])
		for i in lines.size():
			# ｛店｝などは、いちばん長くなりそうな値を入れてはかる
			tv.text = Story.fillTokens(str(lines[i].text), {"ヴィータ": "12345", "ダメージ": "12345", "上乗せ": "12345", "すぐ帰った": "999", "在庫": "123456", "店": "ヴェルのダンジョン10", "★": "4.5", "町": "アルトリアの港（魔法の町）", "来る人": "いろいろな職業の冒険者"})
			if tv.line_count() > 3:
				long.append("%s の %d 行目（%d行）" % [pair[0], i + 1, tv.line_count()])
			if not full:  # 店の詳細が開いていて、枠が小さいとき
				tv.size = TalkView.GUIDE_ASIDE - Vector2(72, 88)
				tv.font_size = 19
				if tv.line_count() > 3:
					long.append("%s の %d 行目（小さい枠で%d行）" % [pair[0], i + 1, tv.line_count()])
				tv.size = TalkView.GUIDE - Vector2(72, 88)
				tv.font_size = 22
	# 帳簿の「気になる行」（slack_view.gd）：右の せまい欄で3行まで。社員のわけ・ボタンの説明が、くせの数だけ そろっている
	tv.size = Vector2(496, 140)
	tv.font_size = 20
	var big := {"社員": "ネムノキ", "店": "ささやきの地下迷宮", "行名": "落とし物・売店など", "行前": "123,456", "行今": "123,456", "行差": "123,456", "来た前": "1,234", "来た今": "1,234", "1人前": "12.3", "1人今": "12.3", "利益前": "123,456", "利益今": "123,456"}
	for id in Story.SLACK_TALKS:
		for l in Story.storyLines(id):
			tv.text = Story.fillTokens(str(l.text), big)
			check("%s：知らない｛名前｝がない" % id, not tv.text.contains("｛"))
			if tv.line_count() > 3:
				long.append("%s（%d行）%s" % [id, tv.line_count(), tv.text])
	var wrong: Array = []
	var need := {}
	for who in Slack.HABITS:
		for id in Slack.HABITS[who]:
			if id == "":
				continue
			var key := "%s:%s" % [who, id]
			need[key] = true
			var got: Dictionary = Story.ledgerLines().get(key, {})
			for label in ["わけ", "ヴェル"] + ([] if Slack.KINDS[id].good else ["直す", "生かす", "直した", "ほうった", "生かした"]):
				tv.text = got.get(label, "")
				var button: bool = label in ["直す", "生かす"]
				tv.font_size = 16 if button else 20
				if tv.text == "" or tv.line_count() > (1 if button else 3):
					wrong.append("%s %s（%d行）" % [key, label, tv.line_count()])
	check("社員のわけが そろっていて、枠に おさまる", wrong.is_empty(), str(wrong))
	check("くせのない人の わけや、名前の まちがいがない", Story.ledgerLines().keys().all(func(k): return need.has(k)), str(Story.ledgerLines().keys().filter(func(k): return not need.has(k))))
	check("人物表の48人 ぜんぶに、くせがある", Slack.HABITS.size() == Slack.Base.Staff.ROSTER.size() and Slack.HABITS.keys().all(func(w): return Slack.Base.Staff.ROSTER.has(w)))
	# はじまりの語り（opening_view.gd）：話す人がいなくて、大きな字で2行まで
	tv.size = Vector2(1080, 200)
	tv.font_size = 34
	for l in Story.storyLines("legend"):
		tv.text = str(l.text)
		check("語りは、2行までの地の文：%s" % l.text, not l.has("who") and str(l.bg) != "" and tv.line_count() <= 2)
	# 思い出の人物は、思い出の背景（夜のオフィス）でだけ話す
	var past: Array = Story.storyLines("rankMaou").filter(func(l): return Story.CAST.get(l.get("who", ""), {}).get("past", false))
	check("会社員のミルカは、夜のオフィスでだけ話す", past.size() > 0 and past.all(func(l): return l.bg == Story.PAST_BG))
	check("はじまりの物語は43ページまで", Story.storyLines("prologue").size() <= 43, str(Story.storyLines("prologue").size()))
	tv.free()
	check("せりふが会話の枠に3行までで おさまる", long.is_empty(), str(long))
	# ｛名前｝は、すべて数字や名前にかわる（知らない名前を書いていない）
	var left_tok: Array = []
	var vals := Story.talkValues({"monthReport": [{"vita": 40, "vitaHurt": 30, "vitaKill": 10, "quickLeft": 2}], "vita": 40, "dungeons": []})
	for pair in scenes:
		for l in Story.storyLines(pair[0]):
			if Story.fillTokens(str(l.text), vals).contains("｛"):
				left_tok.append(pair[0])
	check("台本の｛名前｝がすべて入れ変わる", left_tok.is_empty(), str(left_tok))
	check("今月のヴィータの数字が入る", Story.fillTokens("｛ヴィータ｝・｛ダメージ｝・｛上乗せ｝", vals) == "40・30・10")
	# 画面と台本で使う字が、ぜんぶフォントにある（ないと、パソコンごとに別のフォントの形になる。tools/font_symbols.py）
	var font: Font = load("res://fonts/ShipporiMinchoB1-Bold.woff2")
	var no_glyph := {}
	for path in _files("res://scripts") + ["res://story/story_text.txt", "res://story/ledger_lines.txt"]:
		var seen_chars := {}
		for l in read(path).split("\n"):
			if l.contains("JS_SPACES") or (path.ends_with(".gd") and l.strip_edges().begins_with("#")):
				continue
			for i in l.length():
				seen_chars[l.unicode_at(i)] = true
		for c in seen_chars:
			if c > 32 and c != 0x200b and not font.has_char(c):
				no_glyph[String.chr(c)] = path.get_file()
	check("使う字が、ぜんぶフォントにある", no_glyph.is_empty(), str(no_glyph))
	print("台本の確かめ：%d 通った、%d だめ（場面 %d・ゲームが使う場面 %d）" % [ok, bad, Story.STORY.size(), used.size()])
	quit(1 if bad > 0 else 0)

func _files(dir: String) -> Array:
	var out: Array = []
	for f in DirAccess.get_files_at(dir):
		if f.get_extension() == "gd":
			out.append(dir + "/" + f)
	for d in DirAccess.get_directories_at(dir):
		out += _files(dir + "/" + d)
	return out
