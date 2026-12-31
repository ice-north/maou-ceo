extends RefCounted
# 社員の人物表（ユーザーの決定 2026-12-27：社員は みんな「1人だけの人物」。くわしくは docs/staff-roster.md）。
# 種族の強さ・採用費・来てくれる魔力は core_data.gd の candidates、自己紹介のせりふは story/staff_lines.txt。
#   photo＝証明写真（art/id_<photo>.png。まだ絵がなければ 同じ種族の絵）、likes＝好きな仕事、license＝持っている資格、
#   good・bad＝長所・短所（TRAITS）、mod＝種族の能力値（raceStats）との差

const TRAITS := {
	"charm": {"name": "もてなし上手", "hint": "店番か宿の店主にすると、口コミが上がる"},
	"quick": {"name": "のみこみ早い", "hint": "経験が3割 早くたまる"},
	"finder": {"name": "発見上手", "hint": "探索で、大成功しやすい"},
	"frugal": {"name": "節約上手", "hint": "働くダンジョンの維持費が1割減る"},
	"teach": {"name": "教え上手", "hint": "同じダンジョンの社員が、2割早く育つ"},
	"ready": {"name": "ベテラン", "hint": "初めからLvが高い"},
	"star": {"name": "人気者", "hint": "みりょくが、とても高い"},
	"late_bloom": {"name": "大器", "hint": "Lvが上がると、能力値がよく伸びる"},
	"weak": {"name": "戦い下手", "hint": "ボスにすると弱い"},
	"green": {"name": "初め弱い", "hint": "初めの能力値が低い"},
	"slow": {"name": "育ちにくい", "hint": "経験が3割 たまりにくい"},
	"late": {"name": "おくれやすい", "hint": "探索の帰りが、1か月おくれることがある"},
	"pricey": {"name": "月給が高い", "hint": "月給が1多い"},
}
const READY_LEVEL := 2    # ベテラン：はじめのLvの上乗せ
const GREEN_STAT := -1    # はじめ弱い：能力値ぜんぶ
const QUICK_XP := 1.3
const SLOW_XP := 0.7
const TEACH_XP := 1.2
const WEAK_BOSS := 0.85
const FRUGAL := 0.9
const FINDER := 0.1       # 発見上手：大成功の見こみに足す
const LATE_TENTHS := 3    # おくれやすい：10のうち、この回数おくれる
const CHARM := 0.1        # もてなし上手：来た人のうち、口コミの★が少し上がる人の割合

const ROSTER := {
	"poyon": {"name": "ポヨン", "race": "大スライム", "photo": "slime", "likes": "boss", "license": "", "good": "", "bad": "", "mod": {}, "note": "むじゃきで、人なつっこい"},
	"zerii": {"name": "ゼリィ", "race": "大スライム", "photo": "slime_2", "likes": "pr", "license": "", "good": "charm", "bad": "weak", "mod": {"cha": 1, "str": -1}, "note": "きれい好きすぎる"},
	"pikku": {"name": "ピック", "race": "インプ", "photo": "imp", "likes": "intel", "license": "", "good": "", "bad": "", "mod": {}, "note": "出世したい がんばり屋"},
	"kiki": {"name": "キキ", "race": "インプ", "photo": "imp_2", "likes": "finance", "license": "", "good": "quick", "bad": "green", "mod": {"wis": 2, "agi": 1}, "note": "いたずらの計算が速い"},
	"zukku": {"name": "ズック", "race": "ゴブリン", "photo": "goblin", "likes": "monster", "license": "", "good": "", "bad": "", "mod": {}, "note": "まじめな職人"},
	"nokojii": {"name": "ノコじい", "race": "ゴブリン", "photo": "goblin_2", "likes": "craft", "license": "architect", "good": "frugal", "bad": "slow", "mod": {"dex": 2, "agi": -2}, "note": "ダンジョンひとすじ45年"},
	"sora": {"name": "ソラ", "race": "ハーピー", "photo": "harpy", "likes": "intel", "license": "", "good": "", "bad": "", "mod": {}, "note": "口数が少ない"},
	"haneko": {"name": "ハネコ", "race": "ハーピー", "photo": "harpy_2", "likes": "intel", "license": "", "good": "finder", "bad": "late", "mod": {"wis": -1, "cha": 1}, "note": "すごい方向おんち"},
	"gantsu": {"name": "ガンツ", "race": "ドワーフ", "photo": "dwarf", "likes": "craft", "license": "", "good": "", "bad": "", "mod": {}, "note": "がんこな職人"},
	"buron": {"name": "ブロン", "race": "ドワーフ", "photo": "dwarf_2", "likes": "craft", "license": "trapper", "good": "frugal", "bad": "weak", "mod": {"cha": 2, "str": -1}, "note": "計算のできる鍛冶屋の娘"},
	"garo": {"name": "ガロ", "race": "ウェアウルフ", "photo": "werewolf", "likes": "boss", "license": "", "good": "", "bad": "", "mod": {}, "note": "顔はこわいが、めんどう見がよい"},
	"ruga": {"name": "ルガ", "race": "ウェアウルフ", "photo": "werewolf_2", "likes": "intel", "license": "", "good": "teach", "bad": "slow", "mod": {"wis": 2, "agi": -1}, "note": "においで何でも当てる"},
	"garan": {"name": "ガラン", "race": "鬼族", "photo": "oni", "likes": "boss", "license": "", "good": "", "bad": "", "mod": {}, "note": "花を育てる力持ち"},
	"akane": {"name": "アカネ", "race": "鬼族", "photo": "oni_2", "likes": "boss", "license": "", "good": "ready", "bad": "pricey", "mod": {"cha": 1}, "note": "ゾルガの所をやめてきた"},
	"silva": {"name": "シルヴァ", "race": "ダークエルフ", "photo": "darkelf", "likes": "intel", "license": "trapper", "good": "", "bad": "", "mod": {}, "note": "冷静で、甘い物に弱い"},
	"misuti": {"name": "ミスティ", "race": "ダークエルフ", "photo": "darkelf_2", "likes": "pr", "license": "", "good": "charm", "bad": "weak", "mod": {"cha": 2, "str": -1}, "note": "暗がりがこわい"},
	"bull": {"name": "ブル", "race": "ミノタウロス", "photo": "minotaur", "likes": "boss", "license": "beastkeeper", "good": "", "bad": "", "mod": {}, "note": "迷路では、ぜったい迷わない"},
	"morgan": {"name": "モーガン", "race": "ミノタウロス", "photo": "minotaur_2", "likes": "monster", "license": "", "good": "charm", "bad": "slow", "mod": {"cha": 3, "str": -1}, "note": "おかわりを断れない料理人"},
	"meia": {"name": "メイア", "race": "魔女", "photo": "witch", "likes": "craft", "license": "", "good": "", "bad": "", "mod": {}, "note": "強がりで照れ屋"},
	"obaba": {"name": "オババ", "race": "魔女", "photo": "witch_2", "likes": "craft", "license": "herbalist", "good": "teach", "bad": "pricey", "mod": {"wis": 1, "agi": -1}, "note": "昔話が長い大先輩"},
	"rore": {"name": "ローレ", "race": "セイレーン", "photo": "siren", "likes": "pr", "license": "", "good": "", "bad": "", "mod": {}, "note": "歌が大好き"},
	"nami": {"name": "ナミ", "race": "セイレーン", "photo": "siren_2", "likes": "intel", "license": "", "good": "finder", "bad": "late", "mod": {"agi": 2, "cha": -2}, "note": "泳げない元船乗り"},
	"nero": {"name": "ネロ", "race": "死霊族", "photo": "shiryo", "likes": "finance", "license": "boki3", "good": "", "bad": "", "mod": {}, "note": "いつのまにか後ろにいる"},
	"morute": {"name": "モルテ", "race": "死霊族", "photo": "shiryo_2", "likes": "pr", "license": "", "good": "charm", "bad": "weak", "mod": {"cha": 3, "wis": -2}, "note": "生前より元気な幽霊"},
	"vlad": {"name": "ヴラド", "race": "ヴァンパイア", "photo": "vampire", "likes": "boss", "license": "", "good": "", "bad": "", "mod": {}, "note": "朝に弱い貴族"},
	"nokuta": {"name": "ノクタ", "race": "ヴァンパイア", "photo": "vampire_2", "likes": "pr", "license": "", "good": "star", "bad": "weak", "mod": {"cha": 2, "str": -2}, "note": "血を見ると気絶する"},
	"lilim": {"name": "リリム", "race": "サキュバス", "photo": "succubus", "likes": "monster", "license": "onsen", "good": "", "bad": "", "mod": {}, "note": "聞き上手"},
	"yume": {"name": "ユメ", "race": "サキュバス", "photo": "succubus_2", "likes": "monster", "license": "", "good": "quick", "bad": "late", "mod": {"cha": -1, "wis": 1}, "note": "自分も ねてしまう"},
	"bald": {"name": "バルド", "race": "亡霊騎士", "photo": "ghostknight", "likes": "boss", "license": "", "good": "", "bad": "", "mod": {}, "note": "礼儀正しい、なぞの騎士"},
	"arma": {"name": "アーマ", "race": "亡霊騎士", "photo": "ghostknight_2", "likes": "boss", "license": "", "good": "ready", "bad": "pricey", "mod": {"wis": 1, "str": -1}, "note": "家族4代のよろい"},
	"nox": {"name": "ノクス", "race": "リッチ", "photo": "lich", "likes": "finance", "license": "boki3", "good": "", "bad": "", "mod": {}, "note": "300年の研究者"},
	"eruda": {"name": "エルダ", "race": "リッチ", "photo": "lich_2", "likes": "monster", "license": "boki3", "good": "teach", "bad": "slow", "mod": {"cha": 2, "dex": -2}, "note": "千年の先生"},
	"valg": {"name": "ヴァルグ", "race": "竜族", "photo": "dragon", "likes": "boss", "license": "", "good": "", "bad": "", "mod": {}, "note": "財宝を毎晩数える"},
	"igni": {"name": "イグニ", "race": "竜族", "photo": "dragon_2", "likes": "boss", "license": "", "good": "late_bloom", "bad": "green", "mod": {"str": 2}, "note": "火をふくと、くしゃみになる"},
	"iwao": {"name": "イワオ", "race": "ゴーレム", "photo": "golem", "likes": "boss", "license": "", "good": "", "bad": "", "mod": {}, "note": "命令を文字どおりに守る"},
	"ruby": {"name": "ルビィ", "race": "ゴーレム", "photo": "golem_2", "likes": "pr", "license": "", "good": "ready", "bad": "pricey", "mod": {"cha": 2, "str": -1}, "note": "胸の宝石がじまん"},
	"dongo": {"name": "ドンゴ", "race": "オーク", "photo": "orc", "likes": "monster", "license": "", "good": "", "bad": "", "mod": {}, "note": "顔はこわいが、やさしい整体師"},
	"hana": {"name": "ハナ", "race": "オーク", "photo": "orc_2", "likes": "monster", "license": "", "good": "charm", "bad": "slow", "mod": {"cha": 2, "dex": -1}, "note": "花が好きな、あねご肌"},
	"toto": {"name": "トト", "race": "ミイラ", "photo": "mummy", "likes": "finance", "license": "", "good": "", "bad": "", "mod": {}, "note": "4000年前の王さま"},
	"nefi": {"name": "ネフィ", "race": "ミイラ", "photo": "mummy_2", "likes": "pr", "license": "", "good": "star", "bad": "late", "mod": {"cha": 2, "dex": -1}, "note": "4000年 ねぼうした王女"},
	"yomi": {"name": "ヨミ", "race": "ネクロマンサー", "photo": "necromancer", "likes": "monster", "license": "", "good": "", "bad": "", "mod": {}, "note": "友だちがほしくて術を覚えた"},
	"hakase": {"name": "ハカセ", "race": "ネクロマンサー", "photo": "necromancer_2", "likes": "craft", "license": "", "good": "frugal", "bad": "weak", "mod": {"wis": 1, "str": -1}, "note": "見た目だけは大魔術師"},
	"likorisu": {"name": "リコリス", "race": "アルラウネ", "photo": "alraune", "likes": "craft", "license": "", "good": "quick", "bad": "late", "mod": {"cha": 1}, "note": "花粉症の花の魔族"},
	"nemunoki": {"name": "ネムノキ", "race": "アルラウネ", "photo": "alraune_2", "likes": "monster", "license": "", "good": "frugal", "bad": "slow", "mod": {"str": 2, "agi": -2}, "note": "日なたぼっこが好き"},
	"mike": {"name": "ミケ", "race": "ケットシー", "photo": "catsith", "likes": "pr", "license": "", "good": "charm", "bad": "weak", "mod": {"cha": 1}, "note": "商売上手な三毛猫"},
	"chatora": {"name": "チャトラ", "race": "ケットシー", "photo": "catsith_2", "likes": "intel", "license": "", "good": "finder", "bad": "late", "mod": {"str": 2, "cha": -2}, "note": "旅の猫の剣士"},
	"koyuki": {"name": "コユキ", "race": "雪女", "photo": "yukionna", "likes": "pr", "license": "", "good": "charm", "bad": "green", "mod": {"cha": 1}, "note": "熱いお湯が苦手な温泉好き"},
	"tsurara": {"name": "ツララ", "race": "雪女", "photo": "yukionna_2", "likes": "intel", "license": "", "good": "teach", "bad": "pricey", "mod": {"wis": 2, "cha": -2}, "note": "きびしくて公平な女中頭"},
}
