extends RefCounted
const JsMath = preload("res://scripts/core/js_math.gd")
# 冒険者が1人ずつダンジョンを歩くシミュレーション（dungeon-sim.js をそのまま書き写したもの）。
# 同じ入力・同じ種なら、JS と同じ足取り・同じ結果になる（tests/compare.gd で確かめる）。
# 使い方：var Sim = preload("res://scripts/dungeon_sim.gd"); var result = Sim.run(input)

const W := 50
const H := 50
const CELLS := W * H
const FLOOR_MAX := 4  # 階の数の上限（CompanyCore.FLOOR_MAX と同じ）
const MAX_STEPS := 800
const HP_BASE := 20
const HP_PER_LEVEL := 6
const PINCH := 0.3
# 気分で見まちがえる（ユーザー指示 2027-01-02「冒険者にも間違えてほしい」）：いい気分だと、あぶなさが小さく・体力が多く感じて進みすぎる（欲）。こわい気分だと逆。
#   1歩ごとに さめる。運でなく、直前のできごとで決まる（乱数は使わない）。input.noMood：見まちがえない（くらべる用）。測った数は docs/depth-check.md
const MOOD_WIN := 0.15    # 勝った
const MOOD_SHOCK := 0.45  # 1回の戦いで 体力がこれより多くへったら、勝っても こわくなる
const MOOD_HURT := -0.1
const MOOD_LOOT := 0.2
const MOOD_TRAP := -0.2
const MOOD_BOO := -0.1
const MOOD_SIGHT := 0.12  # 宝箱が見えている間（体力の見まちがいだけ）
const MOOD_CAP := 0.25
const MOOD_FADE := 0.02
const MOOD_DARE := 2.0    # 気分0.25で、あぶなさが半分に見える
const MOOD_TIRED := 0.8   # これより元気な人が進むのは、無理ではない
const MOOD_UP := {"usual": 1.0, "coward": 0.5, "greedy": 1.5, "brave": 1.5}
const MOOD_DOWN := {"usual": 1.0, "coward": 1.5, "greedy": 0.5, "brave": 0.5}
const STRESS_BASE := 26
const JOY_BASE := 10
const DAMAGE := 0.54
const BOSS_MULTIPLIER := 25
const BOSS_BASE := 3
const BOSS_BEAT_HP := 0.6
const AMBUSH_CHANCE := 0.1
const TRAP_DAMAGE := 0.12
const MIMIC_POWER := 0.6
const MIMIC_STRESS := 8
const JOY_NEW_PATH := 0.08
const JOY_NEW_ROOM := 0.22
const JOY_WIN_MAX := 5
const DEAD_END_STRESS := 2
const EMPTY_CHEST_STRESS := 3
const SPRING_HEAL := 0.5
const SPRING_REST := 4
const SPRING_JOY := 1
const SECRET_JOY := 2.5
const PIT_DAMAGE := 0.08
const PIT_STRESS := 5
const KEY_JOY := 0.5
const DOOR_JOY := 1.5
const GUARD_RANGE := 3
const GUARD_MEET := 0.3
const ROAM_RANGE := 6
const ROAM_MEET := 0.14
const LAIR_MEET := 0.6
# 持ち場の魔物（ユーザー指示 2026-12-23）：1つの持ち場からいちどに戦うのは POST_OUT 匹まで。のこりは控えで、やられたら次が出る。
#   戦いの力 ＝ 1匹の力 × 出ている数 × POST_FORCE。控えもいなくなった持ち場は、もう戦えない
#   戦うたびに見こみで POST_LOSS 匹へる（POST_LOSS_BASE 人より多く来る月は、そのぶん うすめる）
#   巣の魔物とは、新しいマスを REMEET 歩くと また出くわす
const POST_OUT := 2
const POST_FORCE := 2.6
const POST_LOSS := 0.12
const POST_LOSS_BASE := 20.0
const REMEET := 5
# 帰り道のしかけ（ユーザーの案 2026-12-23）：帰りのワナは帰る人にだけ動く。伏兵の巣は行きはかくれ、帰る人が LURK_RANGE 歩いないを通るとおそう
#   帰りのワナは のこりの体力の割合でけずるので、それだけで倒れることはない。2回目からは用心されて、ききめが HOME_TRAP_WARY 倍ずつ弱まる
# 冒険者の損得かんじょう（ユーザー指示 2026-12-23「独自の判断で、リスクとリターンを考えながら行動する」）
#   あぶなさ＝次の戦いで倒れる見こみ（いままでに受けたダメージの平均と、見えている魔物の強さから見つもる。見えている巣が多いほど高い）
#   がまん＝(RISK_BASE＋まだ楽しみたい分 RISK_JOY＋見えている宝 RISK_CHEST )×度胸。あぶなさが がまんをこえたら帰る
const RISK_BASE := 0.02
const RISK_JOY := 0.04
const RISK_CHEST := 0.15
const LOOT_SEEN := 1.4  # 宝さがしは、宝を取っても、探検ずきの目当ての この倍のマスを見るまでは「奥にもっとあるかも」と進む（取った人がすぐ帰ると、宝を入れるほど損になるため。2026-12-24）
const RISK_WISH := 0.03  # 目当てがまだ かなっていない
const RISK_RUMOR := 0.03  # 「宝があるらしい」とうわさで知っている（宝好きほど。まだ見えていなくても奥へ進む）
# 目当て（好みごと）：宝さがし＝宝を手に入れる・腕だめし＝魔物に勝つ・探検ずき＝中を広く見て回る。かなうまで満足して帰らない
const WISH_WINS := 2
const WISH_CELLS := 40
const WISH_SHARE := 0.55  # 小さなダンジョンでは、床の この割合を見れば よい
const WISH_PLENTY := 2.5  # 目当てがなくても、満足の線の この倍も楽しければ満足
const RISK_SIGHT := 2.0  # まだ けがをしていない人は、見ただけでは なかなか帰らない（がまんが この倍）
const RISK_POSTS := 3  # この先で会うと見つもる魔物の数の上限
const RISK_CAREFUL := 0.5  # あぶなさが がまんの この割合をこえたら、見えている巣をよけ、休む所へ寄る
const RISK_SOUR := 0.5  # 満足の線の この割合も楽しめないうちに引き返した人は、口コミが悪い
const REST_HP := 0.8  # 体力がこれより多い人は、休む所へ寄らない
const RISK_REST := 10  # 休む所へ寄り道する歩数
const NERVE := {"usual": 1.0, "coward": 0.4, "greedy": 1.0, "brave": 2.5}
const HOME_TRAP_BITE := 0.4
const HOME_TRAP_WARY := 0.6
const LURK_RANGE := 3
const LURK_MEET := 0.3
const LURK_POWER := 0.6  # 伏兵は おどかして にげる（弱った人を みんな倒してしまわないように）
const SPOT_JOY := 0.3
const BENCH_REST := 3
const BENCH_HEAL := 0.1
const DECOR_JOY := 1.2
const SIGN_CALM := 0.5
const EASY_SPOT := 0.2
const EASY_FIGHT := 0.85
const EASY_MEET := 0.5
const EASY_AMBUSH := 0.4
const BLIND_CHANCE := 0.12
const SURPRISE := 1.25
const ALLY_RANGE := 4
const ALLY_BOOST := 0.25
const ALLY_MAX := 0.5
const HUNT_HP := 0.5
const HUNT_MEET := 2
const HIDE_RATIO := 0.12
const CHASE_CHANCE := 0.5
const VIEW := 6
# 道だけが長いと不満（改善指示2）：楽しいこと（部屋・宝・魔物・泉・かざり・道しるべ…）がないまま
# DULL_LIMIT 歩をこえると、1歩ごとに DULL_STRESS ずつストレスがたまる。楽しいことがあると0にもどる
const DULL_LIMIT := 12
const DULL_STRESS := 0.5
# 帰り道（改善指示2）：重い宝（値の高い宝）を持つほど足がおそく、帰り道の見張りに追いつかれやすい
const LOAD_CHASE := 0.5
# 入口のすぐ近く（歩いたマスが EARLY_CELLS 以下）で倒されそうになった冒険者は、出口が近いので逃げ出す（改善指示2）。
# ヴィータはとれないが、あわてて落とし物をし、「いきなり襲われた」と口コミは悪い
const EARLY_CELLS := 6
const VIEW_DARK := 2
# 気持ちの吹き出し（見せるだけで、計算は変えない）：細い道から新しい部屋に出た／暗い所が続いた／楽しいことがない道が続いた
#   MOOD_ROOM_GAP 歩以上 部屋の外を歩いてから部屋に入ると room。MOOD_DARK_RUN 歩 暗い所が続くと dark。DULL_LIMIT をこえると long
const MOOD_ROOM_GAP := 3
const MOOD_DARK_RUN := 3

# 冒険者のタイプ（お客さんの好み）
const TYPES := {
	"treasure": {"name": "宝探し", "wish": "loot", "share": 0.4, "lure": 0.7, "seekLair": 0.0, "newJoy": 1.0, "winJoy": 0.8, "lootJoy": 3.0, "brave": 0.05, "deadEnd": 1.0, "find": 0.2, "spotTrap": 0.1, "spotMimic": 0.35},
	"fighter": {"name": "腕だめし", "wish": "win", "share": 0.25, "lure": 0.3, "seekLair": 0.6, "newJoy": 0.7, "winJoy": 1.6, "lootJoy": 0.8, "brave": 0.25, "deadEnd": 1.0, "find": 0.1, "spotTrap": 0.05, "spotMimic": 0.1},
	"explorer": {"name": "探検ずき", "wish": "see", "share": 0.35, "lure": 0.3, "seekLair": 0.0, "newJoy": 1.8, "winJoy": 0.8, "lootJoy": 1.0, "brave": 0.08, "deadEnd": 2.5, "find": 0.45, "spotTrap": 0.4, "spotMimic": 0.1},
}
const TYPE_IDS := ["treasure", "fighter", "explorer"]

# 冒険者の職業（ユーザーの案。好み＝なぜ来るか とは別の「何ができるか」）。数は仮。
#   hp・atk：体力と強さの倍率（atk は戦いのダメージを へらす＝pressure に掛ける）
#   spot：ワナ・落とし穴を見ぬく力に足す　mimic：ミミックを見ぬく力に足す　find：隠し扉を見つける力に足す
#   darkView：暗い所でも見通せるマス（VIEW_DARK のかわり）　undead・ghost：ゾンビ・スケルトン・ゴースト／ゴーストの力を へらす割合
#   pray：ピンチのとき1回だけ体力を もどす割合　calm：ストレスで帰るまでの がまんに足す
#   lockpick：鍵がなくても鍵の扉を あけられる　escape：宝を持って帰るとき、見張りに追いかけられる確率の倍率
#   spotTrap が下がる戦士は、見ぬく力に掛ける（trapMul）
const JOBS := {
	"normal": {"name": "ノーマル冒険者", "short": "冒険者", "hp": 1.0, "atk": 1.0, "spot": 0.0, "trapMul": 1.0, "mimic": 0.0, "find": 0.0, "darkView": VIEW_DARK, "undead": 0.0, "ghost": 0.0, "pray": 0.0, "calm": 0, "lockpick": false, "escape": 1.0},
	"warrior": {"name": "戦士", "short": "戦士", "hp": 1.3, "atk": 1.25, "spot": 0.0, "trapMul": 0.5, "mimic": 0.0, "find": 0.0, "darkView": VIEW_DARK, "undead": 0.0, "ghost": 0.0, "pray": 0.0, "calm": 0, "lockpick": false, "escape": 1.0},
	"mage": {"name": "魔法使い", "short": "魔法使い", "hp": 0.75, "atk": 1.35, "spot": 0.0, "trapMul": 1.0, "mimic": 0.0, "find": 0.1, "darkView": 5, "undead": 0.0, "ghost": 0.4, "pray": 0.0, "calm": 0, "lockpick": false, "escape": 1.0},
	"priest": {"name": "僧侶", "short": "僧侶", "hp": 1.0, "atk": 0.9, "spot": 0.0, "trapMul": 1.0, "mimic": 0.0, "find": 0.0, "darkView": VIEW_DARK, "undead": 0.35, "ghost": 0.0, "pray": 0.4, "calm": 5, "lockpick": false, "escape": 1.0},
	"thief": {"name": "シーフ", "short": "シーフ", "hp": 0.9, "atk": 0.95, "spot": 0.35, "trapMul": 1.0, "mimic": 0.4, "find": 0.4, "darkView": VIEW_DARK, "undead": 0.0, "ghost": 0.0, "pray": 0.0, "calm": 0, "lockpick": true, "escape": 0.4},
}
const JOB_IDS := ["normal", "warrior", "mage", "priest", "thief"]
# Lvが上がるほど職業がつく（Lv1はみんなノーマル。Lv2で22.5%・Lv3で45%…最大85%）
const JOB_PER_LEVEL := 0.225
const JOB_MAX := 0.85
# 苦手な魔物（company_economy.gd の MONSTER_FOE）の力の上のせ。数は仮
const FOE_POWER := 0.4
# 毒のワナ（資格「危険呪物取扱者 乙種」。数は仮）：1歩ごとに体力のもとの VENOM_BITE がへる。体力が VENOM_FLOOR の割合より下へは へらない（毒だけでは倒れない）
#   いやしの泉・有料の泉・解毒薬（店番が魔導薬師の売店。input.stall.cure＝ねだん）でなおる。僧侶は自分でなおすので かからない
const VENOM_BITE := 0.008
const VENOM_FLOOR := 0.1
const CURE_WILL := 5.5  # 毒にかかりたての人が、解毒薬に出してもよい額（魔貨）。のこりの歩数でへる
# 矢のワナ（種類が書いてないマス）
# しびれ薬のワナ（ユーザーの決定 2026-12-27）：かかると tk.numb 歩、ねばねば床と同じで かならず魔物に会い、かくれてもらえない。その間の魔物は NUMB_FIGHT 倍つよい（ボスはのぞく）
const NUMB_FIGHT := 1.5
const TRAP_PLAIN := {"job": "", "hit": 1.0, "other": 1.0, "noSpot": false, "weaken": 1.0}
# 職業がつくとき、好みごとの なりやすさ（戦士・魔法使い・僧侶・シーフ）
const JOB_WEIGHTS := {
	"treasure": {"warrior": 1.0, "mage": 1.0, "priest": 1.0, "thief": 3.0},
	"fighter": {"warrior": 3.0, "mage": 2.0, "priest": 1.0, "thief": 1.0},
	"explorer": {"warrior": 1.0, "mage": 2.0, "priest": 2.0, "thief": 1.5},
}

const OUTCOMES := ["satisfied", "pinch", "stressed", "bored", "defeated"]
const LABELS := {"satisfied": "満足して帰った", "pinch": "ピンチで逃げ帰った", "stressed": "ストレスで帰った", "bored": "ものたりなくて帰った", "defeated": "倒れた（魂になった）"}
const NO_FIGHT := ["boss", "treasure", "trap", "pit", "key", "door", "bench", "decor", "sign", "stairs", "landing", "paidspring", "photo", "stall", "plaza", "stage", "mirage", "warp"]
# 勘定科目の札（試作。改善指示6）：input.cards＝{"マスの番号": 札の種類}。本体のゲームはまだ使わない（godot/tools/card_proto.gd だけ）。
#   札から CARD_RADIUS 歩までのマスに効く。staff 従業員＝魔物が強い／supply 消耗品＝魔物が少し強い（補充が速い）／
#   stock 在庫＝宝が見えて楽しい／guest 客＝立ち止まってひと休み／debt 負債＝歩き方には効かない（維持費と警戒は道具の側で）
const CARD_RADIUS := 3
const CARD_STAFF := 1.3
const CARD_SUPPLY := 1.1
const CARD_STOCK_JOY := 1.0
const CARD_GUEST_REST := 1.5
# 奥で倒れた人のヴィータ（配置くらべの案3）：入口から DEEP_SOUL_STEPS 歩より奥で倒れた人は、
#   DEEP_SOUL_UP の見こみで上乗せが1.5倍（宝を目ざして奥まで来た人は、ヴィータが濃い）
# 下の階へ下りるか：体力の割合（度胸で割る）・ストレスの割合・上の階で楽しめた割合。下では、目標のこの割合だけ もっと楽しみたい
const DOWN_HP := 0.6
const DOWN_STRESS := 0.65
const DOWN_JOY := 0.4
const DOWN_MORE := 0.4
const DOWN_NO := ["hurt", "tired", "dull", "lost"]
const DEEP_SOUL_STEPS := 15
const DEEP_SOUL_UP := 0.3
# 連携（置く順番の工夫）：冒険者が「何のあとに何に会うか」で、ききめが変わる。1人につき、同じ連携は1回ずつ。
#   CHAIN_STEPS 歩いないに つづけて起きたときだけ
#   stagger 追いうち＝ワナ・落とし穴のあとの戦い（魔物が強い）／relax ゆだん＝休んだあとの戦い（魔物が強い）／
#   spoils 勝ちとった宝＝戦いに勝ったあとの宝（楽しい）／relief 命びろい＝体力が減ってから着いた休む所（楽しい・ほっとする）
const CHAIN_STEPS := 6
const CHAIN_IDS := ["stagger", "relax", "spoils", "relief"]
const CHAIN_STAGGER := 1.25
const CHAIN_RELAX := 1.2
const CHAIN_SPOILS_JOY := 2.0
const CHAIN_RELIEF_HP := 0.65
const CHAIN_RELIEF_JOY := 1.5
const CHAIN_RELIEF_REST := 2.0
# 社員の道でふえる道具（CompanyStaff.PATHS）。input.toolLv＝{道具: その社員のLv}（なければ1）。育てるほど よくきく
#   sticky ねばねば床：ふんでから STICKY 歩は足がくっつき、持ち場の近くなら かならず魔物に会い、かくれてもらえない
#   plaza ふれあい広場：楽しくてほっとする。おみやげも売れる。PLAZA_QUIET 歩いないに巣・見張りがあると、こわくて楽しめない
#   wind_* 風の道：風の向きにだけ進める（逆からは入れない）。帰り道がなくなると、風にさからって帰り、ストレスで帰ったことになる
#   stage からくり舞台：聞こえる所まで来た人は、まず舞台へ向かう
#   mirage まぼろしの宝箱：宝に見えて人をよぶ。着くと消えてがっかり（シーフなどは見ぬく）
#   warp 転移の魔法陣：2つで1組。はじめてふむと もう1つへとぶ（1人1回）。帰りは歩く
const STICKY_STEPS := 4
const STICKY_STRESS := 1.0
const PLAZA_JOY := 2.0
const PLAZA_REST := 2.0
const PLAZA_TIP := 0.2  # 楽しめた1人が買う、おみやげの代金（魔貨）
const PLAZA_QUIET := 4
const PLAZA_SCARE := 3.0
const STAGE_RANGE := 6
const STAGE_PULL := 0.85
const STAGE_JOY := 1.5
const MIRAGE_STRESS := 2.0
const WARP_STRESS := 1.5
const WIND_REST := 0.2
const WINDS := {"wind_r": 1, "wind_l": -1, "wind_d": W, "wind_u": -W}
# かんたんなしかけ（ユーザー指示 2026-12-24）。どれも1マス置くだけで動く
#   scare おどかし像：そばを通ると急に動く（1人1回ずつ）。けがはしない。勇敢な人ほど楽しみ、臆病な人はこわがる。
#     戦いやワナのすぐあと（SCARE_CALM 歩いない）は気が立っていて おどろかない。2つめは半分、3つめからは なれてしまう。おどろいた人は、すぐ先のワナに気づきにくい
#   bell よびがね：行きにふむと鳴って、BELL_RANGE 歩いない（魔物の抜け道も通る）の いちばん近い持ち場の魔物が来る。ほかの持ち場も加わる（BELL_MAX か所まで）。
#   gate_* 一方通行の扉：矢じるしの向きにだけ通れる（通りぬけると閉まる）。帰りは別の道になる。帰り道がなくなる所には置けない（CompanyCore.placeProblem）
#   fadelight 帰りに消えるあかり：行きは たいまつと同じ。帰りは消えて（comfort.fade のマス）、そこの分かれ道で迷いやすい
const SCARE_JOY := {"brave": 2.0, "coward": 0.0, "usual": 1.2, "greedy": 1.2}
const SCARE_STRESS := {"brave": 0.0, "coward": 2.0, "usual": 0.5, "greedy": 0.5}
const SCARE_CALM := 4
const SCARE_DAZE := 6  # おどろいてから これだけ歩くあいだは、足もとのワナ・落とし穴に気づきにくい
const SCARE_SPOT := 0.2  # そのときの、ワナを見ぬく力の倍率
const BELL_RANGE := 8
const BELL_MAX := 3
const BELL_JOIN := 0.3  # 加わる持ち場1つごとに、これだけ強くなる
const BELL_STRESS := 0.5
const GATE_STRESS := 0.5
const FADE_STRESS := 1.0
const LOST_FADE := 0.12  # 明るかった分かれ道が、帰りは暗い
const GATES := {"gate_r": 1, "gate_l": -1, "gate_d": W, "gate_u": -W}
const ONEWAY := {"wind_r": 1, "wind_l": -1, "wind_d": W, "wind_u": -W, "gate_r": 1, "gate_l": -1, "gate_d": W, "gate_u": -W}
const HALL_PARTS := ["path", "sticky", "wind_r", "wind_l", "wind_u", "wind_d", "gate_r", "gate_l", "gate_u", "gate_d", "scare", "bell"]  # 部屋ではなく、道として数える
const TOOL_PARTS := ["sticky", "plaza", "wind_r", "wind_l", "wind_u", "wind_d", "stage", "mirage", "warp"]
# 性格（改善指示4）：逃げる体力の線と、ふるまいが変わる。種と人で決まり、乱数の順は変えない
#   臆病＝早めに逃げる・ストレスに弱い／欲張り＝宝のためにねばる／勇敢＝ボスに挑み、ぎりぎりまで戦う
const TRAITS := {"usual": {"name": "ふつう", "pinch": 0.3, "calm": 0, "goal": 0, "brave": false},
	"coward": {"name": "臆病", "pinch": 0.45, "calm": -1, "goal": 0, "brave": false},
	"greedy": {"name": "欲張り", "pinch": 0.2, "calm": 0, "goal": 2, "brave": false},
	"brave": {"name": "勇敢", "pinch": 0.22, "calm": 1, "goal": 0, "brave": true}}
const TRAIT_WEIGHTS := [["usual", 0.5], ["coward", 0.2], ["greedy", 0.15], ["brave", 0.15]]
# 分かれ道（ユーザー指示 2026-12-24）：1マス幅の道が2つ以上のびる部屋・十字路では、入口からのぞいて見える物で道をえらぶ。
#   見えるのは道の口から WAY_LOOK 歩まで。点の高い道ほど えらばれやすい（いつも同じ道ではない）
const WAY_LOOK := 7
const WAY_LONG := 4  # これより長い1マス幅の道は「細い道」
const WAY_SHARP := 1.3
const WAY_TELL := 0.35  # えらんだ道のよい所が、これだけ目立つと口に出す
const WAY_JOY := 2.0  # 「宝がありそう」「戦えそう」「休めそう」とえらんだ道で、そのとおりになったときの楽しさ
const WAY_THINGS := ["loot", "fight", "light", "rest", "narrow", "rumor"]
const WAY_LIKES := {"treasure": {"loot": 2.0, "fight": -0.6, "light": 0.8, "rest": 0.4, "narrow": -0.6, "rumor": -1.5},
	"fighter": {"loot": 0.4, "fight": 1.8, "light": 0.6, "rest": 0.2, "narrow": -0.6, "rumor": -1.0},
	"explorer": {"loot": 0.6, "fight": -0.4, "light": 0.4, "rest": 0.4, "narrow": 0.9, "rumor": -1.5}}
const WAY_TRAIT := {"coward": {"fight": -1.6, "light": 0.8, "rest": 0.4}, "greedy": {"loot": 1.2}, "brave": {"fight": 1.2, "light": -0.4}}
const WAY_JOB := {"warrior": {"fight": 0.5}, "mage": {"light": -0.7}, "priest": {"light": 0.4, "rest": 0.5}, "thief": {"light": -0.7, "narrow": 0.8}}
const WAY_HURT := {"fight": -2.0, "rest": 2.0}  # 弱っているとき
# 帰り道と迷子（ユーザー指示 2026-12-24）：冒険者がおぼえているのは、自分（と仲間）が歩いた道と見た所だけ。
#   帰りは、おぼえている道だけで出口へ向かう（知らない近道は使わない）。分かれ道では、どちらから来たかを忘れてちがう道へ入ることがある。
#   常連は前にも来ているので、道をぜんぶ知っている。input.noLost：前の歩き方（だれも迷わない。くらべる用）
const LOST_BASE := 0.10  # 帰りの分かれ道1つで迷う見こみ
const LOST_MORE := 0.05  # 道が1本ふえるごとに
const LOST_DARK := 0.18  # その場所が暗い
const LOST_WEAK := 0.08  # 弱っていて あせっている
const LOST_TURNS := 0.02  # ここまでの帰り道の曲がり角1つごとに（5つまで）
const LOST_CAP := 0.5
const LOST_TIMES := 3  # 1人が迷うのは3回まで
const LOST_WALK := 10  # ちがう道を これだけ歩くと気づく（行き止まりか次の部屋でも気づく）
const LOST_FEEL := 40  # 道がわからないとき、手さぐりで歩く長さの目安（こえたら出口が見つかる）
const LOST_STRESS := 4.0
const LOST_SIGN := 0.2  # 看板を見た人・分かれ道に看板があるとき
const LOST_REGULAR := 0.2
const LOST_TYPE := {"treasure": 1.2, "fighter": 1.2, "explorer": 0.4}  # 探検ずきは道をよくおぼえている
const LOST_MEET := 0.5  # 迷いこんだ先の巣の魔物に見つかる
const WAY_REST := ["spring", "paidspring", "stall", "bench", "decor", "plaza"]

# パーティ（改善指示4）：3人ずつの組のうち PARTY_RATE がパーティ。倒れた仲間を、生きている仲間が運び出そうとする。
#   その組に生きて帰る仲間がいると、PARTY_SAVE の見こみで連れ帰る（倒した上乗せなし）
const PARTY_SIZE := 3
const PARTY_RATE := 0.5
const PARTY_SAVE := 0.15
# パーティの動き（ユーザー指示 2026-12-23「仲間で行動するパーティ」）：Lvのいちばん高い人がリーダー。みんなで同じ道を歩き、同じ魔物と戦い、いっしょに帰る
# うわさと常連（ユーザー指示 2026-12-24）：生きて帰った人が、見たしかけ・宝の場所を街で話す。聞いた人はしかけをよけ、宝へまっすぐ向かう。
#   しかけを動かすと、古いうわさを信じた人は油断して、動かした先のワナにかかりやすい。倒れた人からは広まらない
const RUMOR_PARTS := ["trap", "pit", "backtrap", "ambush", "warp", "mirage", "bell", "treasure", "secret"]
const RUMOR_BAD := ["trap", "pit", "backtrap", "ambush", "warp", "mirage", "bell"]  # 知られると こまる しかけ
const RUMOR_PER := 2  # 話す人1人につき、ひと月に広まる％
const RUMOR_STEP := 25  # ひと月に広まる上限
const RUMOR_FADE := 10  # だれも見なかった月に うすれる％
const RUMOR_OLD := 25  # しかけがなくなった場所のうわさが、ひと月に うすれる％
const RUMOR_NEWCOMER := 0.4  # はじめての人が聞いている見こみ（常連はうわさの％のまま）
# 育つ常連（ユーザー指示 2026-12-24）：input.patrons ＝ [{name, type, job, trait, level, tired, deep}]。3人1組の はじめの人として来る（組なら先頭になりやすい）。
#   次の階があると、早めに下りに行く（前に行った階 deep までの階段は おぼえている）。同じ作りにあきる（tired）ほど、満足しにくい
const PATRON_MAX := 3
const PATRON_FREE := 2  # あきるまでの月（この月数までは、同じ作りでも平気）
const PATRON_TIRED := 1  # そのあと1か月ごとに、満足に要る楽しさがこれだけふえる
const PATRON_DOWN_HP := 0.7  # 次の階を目ざすとき、下りるのに要る体力の倍率
const DUPED_SPOT := 0.2  # 古いうわさを信じて油断した人の、ワナを見ぬく力の倍率
const TELL := ["trap", "spot:trap", "knew:trap", "pit", "spot:pit", "knew:pit", "hometrap", "knew:hometrap", "lurk", "knew:lurk", "warp", "knew:warp", "mirage", "spot:mirage", "knew:mirage", "bell", "knew:bell", "loot", "empty"]
const TEAM_HELP := 0.15  # 仲間1人につき、これだけ戦いに強くなる（広い所）
const TEAM_NARROW := 0.3  # せまい道では、力を合わせにくい（TEAM_HELP の この倍）
const TEAM_COVER := 0.4  # 戦士がかばうと、ダメージの この割合を引き受ける（戦士の体力が COVER_HP より多いとき）
const COVER_HP := 0.4
const TEAM_HEAL_HP := 0.5  # 僧侶は、体力がこれより少ない仲間を回復する（ひと月の冒険で TEAM_HEALS 回まで）
const TEAM_HEALS := 2
const TEAM_TRAP := 0.5  # 先頭がワナにかかったとき、うしろの人もかかる見こみ
const ALONE_NERVE := 0.7  # はぐれると心細くて、度胸がこの倍になる
const MOURN_NERVE := 0.6  # 仲間が倒れると、度胸がこの倍になる
const MOURN_STRESS := 2.0
const STUBBORN_HP := 0.15  # 欲張り・勇敢なリーダーは、仲間の体力がこれを切るまで帰らない
# しかけ（改善指示5）
#   有料の回復泉：体力が PAID_SPRING_HP より少ない人だけ、PAID_SPRING_FEE 魔貨を払って体力を PAID_SPRING_HEAL もどす（1人1回）
#   記念撮影スポット：生きて帰る人が帰り道でとなりを通ると、写真をとって口コミが上がる（会社の monthReviews の photo）
const PAID_SPRING_HP := 0.6
const PAID_SPRING_FEE := 2.0
const PAID_SPRING_HEAL := 0.6
# 売店（ユーザー指示 2026-12-23「需要と供給なので、体力が減っていれば回復薬などはボッタクリでも売れる」）
#   input.stall：{price: 回復薬1つのねだん, stock: 今月の仕入れの数, skill: 店番の売る力}。店番がいなければ空（だれも買えない）
#   回復薬に出してもよい額＝STALL_WILL×(減った体力の割合の STALL_CURVE 乗)×性格×職業×店番。ねだん以上なら買い、体力を STALL_HEAL もどす（1人1つ）。行きは売店のマスに来たとき、帰りはとなりを通ったとき
#   近くに ただの回復の泉を見つけている人は、高い回復薬を買わない（STALL_RIVAL）。巣や見張りのそば（PLAZA_QUIET 歩いない）では、こわくて買い物ができない
const STALL_WILL := 22.0
const STALL_CURVE := 1.7
const STALL_HEAL := 0.4
const STALL_RIVAL := 0.6
const STALL_EXIT := 8  # 帰り道で、出口までこの歩数より近ければ、もう高い回復薬はいらない（ねうちが、のこりの歩数の割合にへる）
const STALL_TRAIT := {"coward": 1.3, "greedy": 0.75}
const STALL_PRIEST := 0.6  # 僧侶は自分でなおせる
const STALL_GOUGE := 5.0  # このねだん以上は「足もとを見られた」と口コミが下がる
const STALL_KIND := 1.0  # このねだん以下は「親切な店」と口コミが上がる

# JS の Math.round と同じ丸め（0.5 は上へ）
static func js_round(x: float) -> float:
	return floor(x + 0.5)

# JS の rng（mulberry32）と同じ乱数。32ビットの計算を 64ビットの int でまねる
class Rng:
	var v: int
	func _init(seed: int) -> void:
		v = seed & 0xFFFFFFFF
	static func imul(a: int, b: int) -> int:
		a &= 0xFFFFFFFF
		b &= 0xFFFFFFFF
		var al := a & 0xFFFF
		var ah := a >> 16
		var bl := b & 0xFFFF
		var bh := b >> 16
		return (al * bl + (((ah * bl + al * bh) & 0xFFFF) << 16)) & 0xFFFFFFFF
	func next() -> float:
		v = (v + 0x6D2B79F5) & 0xFFFFFFFF
		var t := v
		t = imul(t ^ (t >> 15), t | 1)
		t = (t ^ ((t + imul(t ^ (t >> 7), t | 61)) & 0xFFFFFFFF)) & 0xFFFFFFFF
		return float((t ^ (t >> 14)) & 0xFFFFFFFF) / 4294967296.0

static func hash_text(text: String) -> int:
	var h := 2166136261
	for i in text.length():
		h ^= text.unicode_at(i) & 0xFFFF
		h = Rng.imul(h, 16777619)
	return h & 0xFFFFFFFF

# ===== 方眼紙の下ごしらえ（JS の grid） =====
class Grid:
	var cells_n := CELLS  # マスの数（階の数ぶん）
	var stairs := PackedInt32Array()  # 階ごとの、次の階への階段（出口は そこ + CELLS。なければ -1）
	var linked := {}  # つながった階段と出口：マス → 相手のマス
	var g: Array
	var cols: int
	var rows: int
	var open_cell: PackedByteArray
	var monster_open: PackedByteArray
	var nb: Array = []
	var floor_n := 0  # 入口から行けるマスの数
	var floor_nb: Array = []  # 風の向きを考えない となり（風の道がなければ nb と同じ）
	var has_wind := false
	var stages := {}  # からくり舞台のマス → そこまでの歩数（マスごと）
	var mirages: Array = []
	var warp := {}  # 転移の魔法陣：マス → とぶ先
	var quiet := {}  # ふれあい広場のマス → 近くに巣・見張りがないか
	var mnb: Array = []
	var entrance := -1
	var boss := -1
	var treasures: Array = []
	var lairs: Array = []
	var guards: Array = []
	var lurks: Array = []  # 伏兵の巣
	var lurk_zone := PackedInt32Array()
	var stock := {}  # 持ち場 → はじめの魔物の数（input.monsterCount があるとき。CompanyCore.postMonsters と同じ分け方）
	var guard_zone := PackedInt32Array()
	var roam_zone := PackedInt32Array()
	var allies := {}
	var links: Array = []
	var boss_team: Array = []
	# ボスの部屋：ボスのマスと、そのとなり（入口はのぞく）。ボスに挑まない人は入らない。
	# 挑む人は入るとボスが立ちはだかる（ボスの横をすり抜けて、うしろの宝箱だけ取れないように）
	var boss_zone := {}
	# 分かれ道：マス→部屋（十字路）の番号（1マス幅の道は -1）、番号→{道の口のマス: のぞいて見えるマス（近い順）}
	var node_of := PackedInt32Array()
	var ways: Array = []
	var sign_nodes := {}  # 看板（道しるべ）がある部屋の番号

	# 階段なら次の階の出口、出口なら前の階の階段のマス（なければ -1。CompanyCore.stairMate と同じ）
	static func mate_of(rooms: Array, i: int) -> int:
		if rooms.size() <= CELLS or i < 0:
			return -1
		if rooms[i] == "stairs" and i + CELLS < rooms.size() and rooms[i + CELLS] == "landing":
			return i + CELLS
		if rooms[i] == "landing" and i >= CELLS and rooms[i - CELLS] == "stairs":
			return i - CELLS
		return -1

	# easy＝ひらけたマス（CompanyCore.roomComfort）。1マス幅の道でつながった部屋どうしを見つける
	func find_ways(easy: Array) -> void:
		node_of.resize(cells_n)
		node_of.fill(-1)
		var hall := PackedByteArray()
		hall.resize(cells_n)
		for i in cells_n:
			var wide: bool = easy.size() > i and easy[i] != null and easy[i]
			hall[i] = 1 if open_cell[i] and not wide and i != entrance and i != boss and not is_stairs(i) and floor_nb[i].size() <= 2 else 0
		for i in cells_n:
			if not open_cell[i] or hall[i] or node_of[i] >= 0:
				continue
			var id := ways.size()
			var q: Array = [i]
			node_of[i] = id
			var k := 0
			while k < q.size():
				for n in floor_nb[q[k]]:
					if not hall[n] and node_of[n] < 0 and same_floor(n, q[k]):
						node_of[n] = id
						q.append(n)
				k += 1
			ways.append({})
		for i in cells_n:
			if node_of[i] < 0:
				continue
			if g[i] == "sign":
				sign_nodes[node_of[i]] = true
			for m in nb[i]:
				if hall[m] and not ways[node_of[i]].has(m) and same_floor(m, i):
					var sight := _peek(m, node_of[i])
					# 1マスのくぼみは道ではない
					if sight.cells.size() > 1 or g[m] != "path":
						sight["from"] = i
						ways[node_of[i]][m] = sight

	# 道の口からのぞいて見えるマス（もとの部屋・隠し扉・鍵の扉・ボスの先は見えない）と、部屋に出るまでの長さ
	func _peek(mouth: int, home: int) -> Dictionary:
		var far := {mouth: 1}
		var q: Array = [mouth]
		var k := 0
		var long := 0
		while k < q.size():
			var c: int = q[k]
			k += 1
			if node_of[c] < 0:
				long = maxi(long, far[c])
			if far[c] >= WAY_LOOK or g[c] in ["secret", "door", "boss"]:
				continue
			for n in nb[c]:
				if not far.has(n) and node_of[n] != home and same_floor(n, c):
					far[n] = far[c] + 1
					q.append(n)
		return {"cells": q, "long": long}

	func _init(input: Dictionary) -> void:
		g = input.rooms
		cells_n = g.size()
		cols = int(input.cols)
		rows = int(input.rows)
		open_cell.resize(cells_n)
		monster_open.resize(cells_n)
		for i in cells_n:
			var inside: bool = i % W < cols and (i / W) % H < rows
			open_cell[i] = 1 if inside and g[i] != "" and g[i] != "tunnel" else 0
			monster_open[i] = 1 if inside and g[i] != "" else 0
		for i in cells_n:
			nb.append(_around(i, open_cell) if open_cell[i] else PackedInt32Array())
			mnb.append(_around(i, monster_open) if monster_open[i] else PackedInt32Array())
		# 階段：上の階の階段と、ま下の下り口は「となり」（人は歩く。魔物はうろつく階を出ない）
		stairs.resize(cells_n / CELLS)
		stairs.fill(-1)
		for f in stairs.size() - 1:
			var up := g.find("stairs", f * CELLS)
			if up < 0 or up / CELLS != f or mate_of(g, up) < 0 or not (open_cell[up] and open_cell[up + CELLS]):
				continue
			stairs[f] = up
			linked[up] = up + CELLS
			linked[up + CELLS] = up
			nb[up] = nb[up] + PackedInt32Array([up + CELLS])
			nb[up + CELLS] = nb[up + CELLS] + PackedInt32Array([up])
		floor_nb = nb
		for w in ONEWAY:
			has_wind = has_wind or g.has(w)
		if has_wind:
			nb = []
			for i in cells_n:
				var ways := PackedInt32Array()
				for n in floor_nb[i]:
					if ONEWAY.get(g[i], 0) != i - n and ONEWAY.get(g[n], 0) != i - n:
						ways.append(n)
				nb.append(ways)
		entrance = g.find("entrance")
		var from_entrance := dist_from(entrance)
		var reach: Array = []
		for i in cells_n:
			if from_entrance[i] >= 0:
				reach.append(i)
		floor_n = reach.size()
		for i in reach:
			if g[i] == "treasure":
				treasures.append(i)
		# 魔物は抜け道も通って、入口から行ける巣・見張りを持ち場にする
		var mreach := PackedByteArray()
		mreach.resize(cells_n)
		if entrance >= 0 and is_open(entrance):
			var q: Array = [entrance]
			mreach[entrance] = 1
			var k := 0
			while k < q.size():
				for n in _with_stairs(q[k]):
					if not mreach[n]:
						mreach[n] = 1
						q.append(n)
				k += 1
		for i in cells_n:
			if mreach[i]:
				if g[i] == "lair":
					lairs.append(i)
				elif g[i] == "guard":
					guards.append(i)
				elif g[i] == "ambush":
					lurks.append(i)
		var fighters: Array = lairs + guards + lurks
		if input.get("monsterCount") != null and fighters.size():
			var order: Array = fighters.duplicate()
			order.sort()
			var total := int(input.monsterCount)
			for k in order.size():
				stock[order[k]] = int(total / order.size()) + (1 if k < total % order.size() else 0)
		var pads: Array = []
		for i in reach:
			match g[i]:
				"stage": stages[i] = dist_to(i)
				"mirage": mirages.append(i)
				"warp": pads.append(i)
				"plaza", "stall":
					var near := {i: 0}
					var pq: Array = [i]
					var pk := 0
					var calm := true
					while pk < pq.size():
						var c: int = pq[pk]
						pk += 1
						if fighters.has(c):
							calm = false
							break
						if near[c] < PLAZA_QUIET:
							for n in mnb[c]:
								if not near.has(n):
									near[n] = near[c] + 1
									pq.append(n)
					quiet[i] = calm
		if pads.size() == 2:
			warp = {pads[0]: pads[1], pads[1]: pads[0]}
		roam_zone = _zone(lairs, ROAM_RANGE)
		guard_zone = _zone(guards, GUARD_RANGE)
		lurk_zone = _zone(lurks, LURK_RANGE)
		for f in fighters:
			var n := 0
			for c in _team_dist(f).keys():
				if c != f and fighters.has(c):
					n += 1
					if f < c:
						links.append([f, c])
			allies[f] = n
		var b: int = g.find("boss")
		if b >= 0 and from_entrance[b] >= 0:
			for c in _team_dist(b).keys():
				if fighters.has(c):
					boss_team.append(c)
		if b >= 0:
			for c in boss_team:
				links.append([mini(b, c), maxi(b, c)])
		boss = b if b >= 0 and from_entrance[b] >= 0 else -1
		if boss >= 0:
			boss_zone[boss] = true
			for c in nb[boss]:
				if c != entrance:
					boss_zone[c] = true

	# よびがねが聞こえる持ち場（近い順）
	func near_posts(from: int, range_: int) -> Array:
		var d := {from: 0}
		var q: Array = [from]
		var out: Array = []
		var k := 0
		while k < q.size():
			var c: int = q[k]
			k += 1
			if lairs.has(c) or guards.has(c):
				out.append(c)
			if d[c] < range_:
				for n in mnb[c]:
					if not d.has(n):
						d[n] = d[c] + 1
						q.append(n)
		return out

	func is_stairs(i: int) -> bool:
		return linked.has(i)

	func same_floor(a: int, b: int) -> bool:
		return a / CELLS == b / CELLS

	# 魔物の通り道に、階段の先を足したもの（持ち場にとどくか）
	func _with_stairs(i: int) -> PackedInt32Array:
		if not is_stairs(i):
			return mnb[i]
		return mnb[i] + PackedInt32Array([linked[i]])

	func is_open(i: int) -> bool:
		return i >= 0 and i < cells_n and open_cell[i] == 1

	func _around(i: int, mask: PackedByteArray) -> PackedInt32Array:
		var out := PackedInt32Array()
		for m in [i - 1 if i % W > 0 else -1, i + 1 if i % W < W - 1 else -1, i - W, i + W]:
			if m >= 0 and m < cells_n and mask[m]:
				out.append(m)
		return out

	# いちばん近い持ち場から range 歩以内のマス（魔物は抜け道も通る）
	func _zone(sources: Array, range_: int) -> PackedInt32Array:
		var zone := PackedInt32Array()
		zone.resize(cells_n)
		zone.fill(-1)
		if sources.is_empty():
			return zone
		var d := PackedInt32Array()
		d.resize(cells_n)
		d.fill(-1)
		var q: Array = sources.duplicate()
		for i in sources:
			d[i] = 0
			zone[i] = i
		var k := 0
		while k < q.size():
			var c: int = q[k]
			k += 1
			if d[c] >= range_:
				continue
			for n in mnb[c]:
				if d[n] < 0:
					d[n] = d[c] + 1
					zone[n] = zone[c]
					q.append(n)
		return zone

	# 仲間の距離（抜け道は歩数に数えない）。JS の Map と同じ順でキーを持つ
	func _team_dist(from: int) -> Dictionary:
		var d := {from: 0}
		var q: Array = [from]
		var k := 0
		while k < q.size():
			var c: int = q[k]
			var dc: int = d[c]
			if dc < ALLY_RANGE:
				for m in mnb[c]:
					var dm: int = dc + (0 if g[m] == "tunnel" else 1)
					if dm <= ALLY_RANGE and (not d.has(m) or dm < d[m]):
						d[m] = dm
						if g[m] == "tunnel":
							q.insert(k + 1, m)
						else:
							q.append(m)
			k += 1
		return d

	# どのマスからでも、to まで歩く歩数（風の向きも考える。とどかないマスは -1）
	func dist_to(to: int) -> PackedInt32Array:
		if not has_wind:
			return dist_from(to)
		var back: Array = []
		for i in cells_n:
			back.append([])
		for i in cells_n:
			for n in nb[i]:
				back[n].append(i)
		var dist := PackedInt32Array()
		dist.resize(cells_n)
		dist.fill(-1)
		dist[to] = 0
		var q: Array = [to]
		var k := 0
		while k < q.size():
			for n in back[q[k]]:
				if dist[n] < 0:
					dist[n] = dist[q[k]] + 1
					q.append(n)
			k += 1
		return dist

	# 風にさからって、床をまっすぐ帰る道（帰り道がないとき）
	func push_back(from: int, to: int) -> Array:
		var keep := nb
		nb = floor_nb
		var r := route(from, to)
		nb = keep
		return r

	func dist_from(from: int) -> PackedInt32Array:
		var dist := PackedInt32Array()
		dist.resize(cells_n)
		dist.fill(-1)
		if from < 0:
			return dist
		var q: Array = [from]
		dist[from] = 0
		var k := 0
		while k < q.size():
			for n in nb[q[k]]:
				if dist[n] < 0:
					dist[n] = dist[q[k]] + 1
					q.append(n)
			k += 1
		return dist

	# from から goal に合う一番近いマスまでの道（from は入れない）。なければ null
	func path_to(from: int, goal: Callable, avoid := -1, blocked := Callable()) -> Variant:
		var prev := PackedInt32Array()
		prev.resize(cells_n)
		prev.fill(-2)
		var q: Array = [from]
		prev[from] = -1
		var k := 0
		var check_blocked := blocked.is_valid()
		while k < q.size():
			var c: int = q[k]
			if c != from and goal.call(c):
				var p: Array = []
				var i := c
				while i != from:
					p.append(i)
					i = prev[i]
				p.reverse()
				return p
			for n in nb[c]:
				if prev[n] == -2 and n != avoid and not (check_blocked and blocked.call(n)):
					prev[n] = c
					q.append(n)
			k += 1
		return null

	func route(from: int, to: int, blocked := Callable()) -> Array:
		if from == to:
			return [from]
		var p: Variant = path_to(from, func(c): return c == to, -1, blocked)
		return [from] + p if p != null else []

# ===== 1人の冒険者（JS の walkOne）。JS のクロージャの変数はメンバーにする =====
const REST_PARTS := ["spring", "bench", "paidspring", "stall"]

class Walker:
	var map: Grid
	var input: Dictionary
	var rng: Rng
	var shared: Dictionary
	var like: Dictionary
	var job: Dictionary = JOBS.normal
	var job_key := "normal"
	var venom := 0  # 毒ののこりの歩数
	var venom_all := 0  # かかった毒の歩数（解毒薬のねうちのもと）
	var weakened := false  # 魔封じの床にかかった（強さが下がった）
	var job_seed := 0
	var prayed := false
	var forge := {"trap": 0.0, "pit": 0.0, "secret": 0.0}
	var trap_rate := {"trap": 1.0, "pit": 1.0}  # 見ぬかれなかったワナ・落とし穴がうごく確率（1＝毎回。1のときは乱数を使わない）
	var easy: Array
	var blind: Array
	var lit: Array
	var cell := -1
	var hp := 0.0
	var hp_max := 0
	var hit_base := 0.0  # ダメージの もとになる体力（職業の体力の倍率を掛ける前。体力の多い職業ほど ダメージが相対的に小さい）
	var stress := 0.0
	var joy := 0.0
	var pressure := 0
	var steps: Array = []
	var visited := {}
	var early_fled := false
	var fled_now := false
	var pinch_line := PINCH
	var trait_id := "usual"
	var card_zones := {}  # 札の種類 → {マス: true}（試作。ふだんは空）
	var card_seen := {}
	var paid_spring := false  # いまの戦いで入口から逃げ出した（勝ったことにしない）
	var shopped := ""  # 売店：kind・buy・gouged（買った）／no（買えなかった）
	var found := {}
	var has_key := false
	var brave := false
	var walked_n := 0  # 歩いた回数（連携は歩数でかぞえる）
	var chain_at := {}  # きっかけ（hurt・rest・won）→ そのときの walked_n
	var chained := {}
	var sticky_left := 0
	var numb_left := 0  # しびれている のこりの歩数
	var stage_will := {}
	var warped := false
	var against_wind := false
	var known_chests := {}
	var known_posts := {}
	var known_rests := {}
	var met_posts := {}  # 戦った持ち場
	var hit_sum := 0.0  # 魔物とワナから受けたダメージ（合計・回数）
	var hit_n := 0
	var nerve := 1.0
	var tempted := false
	var rest_goal := -1
	var got_loot := false
	var chest_missed := false  # 宝が売り切れていて取れなかった（1人1回かぞえる）
	var win_n := 0
	var wish_cells := WISH_CELLS
	var way_pick := {}  # 部屋の番号 → えらんだ道の口
	var way_nodes := {}
	var way_why := ""
	var way_hope := ""  # えらんだ道で楽しみにしている物（loot・fight・rest）
	var way_rng: Rng = null

	# 目当てがかなったか
	func wish_done() -> bool:
		if input.get("citizen", false):  # シミュレーションの市民は、目当てもなく、こわがらない（動線を見るため）
			return true
		if like.wish == "loot":
			return got_loot
		if like.wish == "win":
			return win_n >= (1 if level_n <= 2 else WISH_WINS)
		return visited.size() >= wish_cells

	func content(goal: float) -> bool:
		# 宝さがしは、宝を取っても、ひととおり見て回るまでは「奥にもっとあるかも」と進む
		var seen: bool = like.wish != "loot" or visited.size() >= wish_cells * LOOT_SEEN or bool(input.get("citizen", false))
		return joy >= goal and ((wish_done() and seen) or joy >= goal * WISH_PLENTY)

	# もう見る所がなくなって帰るとき：宝さがしは、手に入らなくても 宝箱を見つけていれば まずまず満足
	func content_end(goal: float) -> bool:
		return content(goal) or (joy >= goal and like.wish == "loot" and known_chests.size() > 0)

	var level_n := 1
	var posts := 0

	func r() -> float:
		return rng.next()

	# 職業をきめる。冒険者ごとの別の乱数（種と番号から）を使うので、ふだんの歩き方の乱数はずれない
	static func pick_trait(seed: int, id: int) -> String:
		var tr := Rng.new(seed ^ Rng.imul(id + 7, 0x85EBCA6B))
		var x := tr.next()
		for w in TRAIT_WEIGHTS:
			x -= float(w[1])
			if x < 0:
				return w[0]
		return "usual"

	static func in_party(seed: int, id: int) -> bool:
		var pr := Rng.new(seed ^ Rng.imul(int(id / PARTY_SIZE) + 11, 0xC2B2AE35))
		return pr.next() < PARTY_RATE

	# bias（立地の客層）：{"jobs": {職業: 倍率}, "chance": 職業がつく見こみの倍率}
	static func pick_job(type: String, level: int, seed: int, id: int, bias: Dictionary = {}) -> String:
		var jr := Rng.new(seed ^ Rng.imul(id + 1, 0x9E3779B1))
		var chance := minf(JOB_MAX, (level - 1) * JOB_PER_LEVEL) * float(bias.get("chance", 1.0))
		if jr.next() >= chance:
			return "normal"
		var w: Dictionary = JOB_WEIGHTS.get(type, JOB_WEIGHTS.explorer)
		var mul: Dictionary = bias.get("jobs", {})
		var total := 0.0
		for k in ["warrior", "mage", "priest", "thief"]:
			total += float(w[k]) * float(mul.get(k, 1.0))
		var x := jr.next() * total
		for k in ["warrior", "mage", "priest", "thief"]:
			x -= float(w[k]) * float(mul.get(k, 1.0))
			if x < 0:
				return k
		return "thief"

	static func js_round(x: float) -> float:
		return floor(x + 0.5)

	# 毒：1歩ぶん
	func sicken() -> void:
		if venom <= 0:
			return
		venom -= 1
		hp = maxf(minf(hp, js_round(hp_max * VENOM_FLOOR * 10) / 10), js_round((hp - hit_base * VENOM_BITE) * 10) / 10)

	func step(event: String, extra := {}) -> void:
		if TELL.has(event) or map.g[cell] == "secret":
			told[int(extra.get("post", cell))] = true
		if event.begins_with("knew:"):
			shared.knew += 1
		var s := {"cell": cell, "event": event, "hp": hp, "stress": stress, "joy": joy}
		if venom > 0:
			s.venom = true
		s.merge(extra)
		steps.append(s)
		if way_hope != "" and ((way_hope == "loot" and event == "loot") or (way_hope == "fight" and event == "win") or (way_hope == "rest" and event in ["heal", "rest", "decor", "plaza", "buy", "gouged", "cure"])):
			way_hope = ""
			joy += WAY_JOY
			step("waygood")

	# 道具のききめ：その道の社員のLv（1〜10）
	func tool_lv(id: String) -> int:
		var t = input.get("toolLv")
		return clampi(int(t.get(id, 1)), 1, 10) if t is Dictionary else 1

	# きっかけ from から CHAIN_STEPS 歩いないなら、連携 id が決まる（1人1回）
	func chain(id: String, from: String) -> bool:
		if chained.has(id) or not chain_at.has(from) or walked_n - int(chain_at[from]) > CHAIN_STEPS:
			return false
		chained[id] = true
		step("chain:" + id)
		return true

	# 体力が減ってから、休む所に着いた（回復の前に よぶ）
	func relief() -> void:
		if hp < hp_max * CHAIN_RELIEF_HP and not chained.has("relief"):
			chained["relief"] = true
			joy += CHAIN_RELIEF_JOY
			stress = maxf(0, stress - CHAIN_RELIEF_REST)
			step("chain:relief")
		chain_at["rest"] = walked_n

	func is_easy(i: int) -> bool:
		return bool(easy[i]) if easy.size() > i and easy[i] != null else false

	func blocked(i: int) -> bool:
		return (map.g[i] == "secret" and not found.has(i)) or (map.g[i] == "door" and not has_key and not can_pick())

	var boss_alive := false

	# ボスに挑まない人は、ボスの部屋（ボスとそのとなり）に入らない
	func shunned(i: int) -> bool:
		return boss_alive and not brave and not shared.bossDown and map.boss_zone.has(i)

	func barred(i: int) -> bool:
		return blocked(i) or shunned(i) or (i / CELLS > down_lock and cell / CELLS <= down_lock)

	# ===== 次の階（ユーザー指示 2026-12-24）=====
	# 階段まで来た人（組ならリーダー）が、進むかどうかを1つの階で1回だけ決める。
	#   けが（いちばん弱った仲間の体力）→ つかれ（ストレス）→ その階が楽しかったか、の順に見る
	var saw_stairs := {}  # 階段を見つけた階
	var down := {}  # 階 → 決めたこと："go" 進んだ / "hurt"・"tired"・"dull" やめた / "lost" 行けなかった
	var down_lock := 99  # この階より先へは行かないと決めた階

	func down_choice() -> String:
		var all: Array = mates if mates.size() else [self]
		var eager: bool = all.any(func(m): return m.aims_down())
		for m in all:
			if m.hp < m.hp_max * clampf(DOWN_HP / nerve * (PATRON_DOWN_HP if eager else 1.0), 0.35, 0.9):
				return "hurt"
			if m.stress >= m.stress_limit * DOWN_STRESS:
				return "tired"
		if joy < (goal * DOWN_JOY if cell < CELLS else deep_goal) and trait_id != "brave" and not eager:
			return "dull"
		return "go"

	func set_down(v: String) -> void:
		var f := cell / CELLS
		for m in (mates if mates.size() else [self]):
			m.down[f] = v
			if v in DOWN_NO:
				m.down_lock = mini(m.down_lock, f)
			else:
				m.deep_goal = m.joy + m.goal * DOWN_MORE
			var count: Dictionary = m.shared.downs[f]
			count[v] = count.get(v, 0) + 1

	# この階を楽しみおわっても、見えた階段の先が気になる人は、帰らずに進みに行く
	func below_calls() -> bool:
		var f := cell / CELLS
		return map.stairs[f] >= 0 and not down.has(f) and saw_stairs.has(f) and down_choice() == "go"

	# 満足して帰ってよいか（次の階へ来た人は、そこでも楽しんでから）
	func done_here() -> bool:
		return not below_calls() and (cell < CELLS or joy >= deep_goal)

	var deep_goal := 0.0

	var memo := {}  # 見たことのあるマス（帰り道は、ここと歩いたマスだけで考える）
	var lost := 0  # 帰り道で迷った回数

	func look() -> void:
		var x0 := cell % W
		var y0 := cell / W
		var range_ := 1 if input.dark else (int(best(func(m): return float(m.job.darkView))) if dim(cell) else VIEW)
		for dir in [[1, 0], [-1, 0], [0, 1], [0, -1], [1, 1], [1, -1], [-1, 1], [-1, -1]]:
			var dx: int = dir[0]
			var dy: int = dir[1]
			var x := x0
			var y := y0
			for k in range(1, range_ + 1):
				var px := x
				var py := y
				x += dx
				y += dy
				if x < 0 or y < 0 or x >= W or y * W >= map.cells_n:
					break
				var i := y * W + x
				if not map.is_open(i) or (map.g[i] == "secret" and not found.has(i)):
					break
				memo[i] = true
				# ななめは、かどの両がわが壁なら見えない
				if dx and dy and not map.is_open(py * W + x) and not map.is_open(y * W + px):
					break
				if i == map.stairs[cell / CELLS]:
					saw_stairs[cell / CELLS] = true
				if map.g[i] == "treasure" or map.g[i] == "mirage":
					known_chests[i] = true
				elif map.g[i] == "lair" or map.g[i] == "guard":
					known_posts[i] = true
				elif REST_PARTS.has(map.g[i]):
					known_rests[i] = true
				if map.g[i] == "door" and not has_key and not can_pick():
					break

	func seek(set: Dictionary) -> Variant:
		for i in set.keys():
			if not visited.has(i) and not shunned(i):
				var p: Variant = map.path_to(cell, func(c): return set.has(c) and not visited.has(c), -1, barred)
				return p if p != null and p.size() else null
		return null

	# 度胸：性格と、その人ごとのばらつき（月の乱数の順は変えない）
	static func pick_nerve(seed: int, id: int, trait_: String) -> float:
		return float(NERVE[trait_]) * (0.7 + 0.6 * Rng.new(seed ^ Rng.imul(id + 3, 0x27D4EB2F)).next())

	# 見えていて、まだ戦っていない持ち場（魔物がいるもの）
	func threats() -> Array:
		return known_posts.keys().filter(func(c): return not met_posts.has(c) and not post_empty(c))

	# あぶなさ（0〜1）：次に会う魔物たちに倒される見こみ。まだ何も受けていなければ、見た目の強さだけで決める
	func risk() -> float:
		var seen := threats()
		var guess := 0.0
		if float(input.monsterPower) > 0:
			for c in seen:
				guess = maxf(guess, hit_base * post_power(c) / (maxi(1, pressure) * team_mul()) * DAMAGE)
		var mean := hit_sum / hit_n if hit_n else 0.0
		if hit_n and guess > 0:
			mean = (mean + guess) / 2
		elif not hit_n:
			mean = guess
		if mean <= 0:
			return 0.0
		var safe: float = 1.0 - JsMath.js_exp(-hp / mean)
		var all := 1.0
		for i in clampi(seen.size(), 1, RISK_POSTS):
			all *= safe
		return 1.0 - all

	func chest_in_sight(carried: String) -> bool:
		return carried == "" and shared.chestLeft > 0 and known_chests.keys().any(func(c): return not visited.has(c) and not shunned(c))

	# がまんできる あぶなさ
	func patience(goal: float, carried: String, chest: bool) -> float:
		var t := RISK_BASE + RISK_JOY * clampf(1 - joy / maxf(1.0, goal), 0, 1)
		if not wish_done():
			t += RISK_WISH
		if chest:
			t += RISK_CHEST * (0.5 + like.lure) * (2.5 if trait_id == "greedy" else 1.0)
		elif carried == "" and shared.chestLeft > 0:
			t += RISK_RUMOR * (0.5 + like.lure) * (2.0 if trait_id == "greedy" else 1.0)
		return t * nerve * (RISK_SIGHT if hp >= hp_max else 1.0)

	var mood := 0.0
	var dared := false   # 「まだ、いける」と思って進んだ
	var doomed := false  # 元気なのに「もう、だめだ」と帰った
	func feel(v: float) -> void:
		if not input.get("noMood", false) and not input.get("citizen", false):
			mood = clampf(mood + v * float((MOOD_UP if v > 0 else MOOD_DOWN)[trait_id]), -MOOD_CAP, MOOD_CAP)

	func mood_now() -> float:
		if not input.get("noMood", false) and chest_in_sight(carried):
			return mood + MOOD_SIGHT * float(MOOD_UP[trait_id])
		return mood

	func dare() -> void:
		if not dared and lead == null and hp < hp_max * MOOD_TIRED:
			dared = true
			step("dare")

	# ピンチだと思うか。組について行く人は、見まちがえない（リーダーが決める）
	func feels_pinch() -> bool:
		var real := hp < hp_max * pinch_line
		if early_fled or lead != null:
			return real
		var felt := hp + hp_max * mood_now() < hp_max * pinch_line
		if real and dared and felt:
			step("oops")
		elif felt and not real:
			doomed = true
			wary = true
			step("doom")
		return felt

	func note_hit(damage: float) -> void:
		hit_sum += damage
		hit_n += 1

	# 帰るかどうか。true＝あぶないので帰る
	func give_up(goal: float, carried: String) -> bool:
		if input.get("citizen", false):
			return false
		var real := risk()
		var danger := real * clampf(1.0 - MOOD_DARE * mood, 0.3, 1.6)  # 気分で見まちがえる（宝が見えている分は、がまんのほうに入っている）
		var limit := patience(goal, carried, chest_in_sight(carried))
		if danger <= limit and real > limit:
			dare()
		if danger <= patience(goal, carried, false):
			return false
		if danger <= limit:
			if not tempted:
				tempted = true
				step("tempt")
			return false
		if hp < hp_max and rest_way() != null:
			return false
		doomed = real <= limit
		step("doom" if doomed else "wary")
		return true

	# 弱っていて、近くに見えている休む所があれば、そこへの道
	func rest_way() -> Variant:
		if known_rests.is_empty():
			return null
		var p: Variant = map.path_to(cell, func(c): return known_rests.has(c) and not visited.has(c) and (map.g[c] != "paidspring" or hp < hp_max * PAID_SPRING_HP) and (map.g[c] != "stall" or can_buy(c) or can_cure(c)), -1, barred)
		return p if p != null and p.size() and p.size() <= RISK_REST else null

	# 回復薬1つに出してもよい額（魔貨）。体力が減っているほど、高くても ほしい
	func herb_worth() -> float:
		var v := STALL_WILL * pow(maxf(0.0, 1.0 - hp / hp_max), STALL_CURVE) * float(STALL_TRAIT.get(trait_id, 1.0)) * float(input.stall.get("skill", 1.0))
		if job_key == "priest":
			v *= STALL_PRIEST
		if known_rests.keys().any(func(c): return map.g[c] == "spring"):
			v *= STALL_RIVAL
		return v

	# 解毒薬を買うか（回復薬とは別。元気でも買う）
	func can_cure(c: int, home := STALL_EXIT) -> bool:
		var price := float(input.get("stall", {}).get("cure", 0.0))
		if venom <= 0 or price <= 0 or not map.quiet.get(c, false) or shared.stall.sold + shared.stall.cures >= int(input.stall.stock):
			return false
		return CURE_WILL * minf(1.0, float(venom) / maxf(1.0, venom_all)) * float(STALL_TRAIT.get(trait_id, 1.0)) * float(input.stall.get("skill", 1.0)) * minf(1.0, float(home) / STALL_EXIT) >= price

	func can_buy(c: int, home := STALL_EXIT) -> bool:
		return not input.get("stall", {}).is_empty() and shopped in ["", "no"] and map.quiet.get(c, false) and shared.stall.sold + shared.stall.cures < int(input.stall.stock) and herb_worth() * minf(1.0, float(home) / STALL_EXIT) >= float(input.stall.price)

	# 売店 c に来た：買うか、あきらめるか（home＝出口までの歩数。行きは気にしない）
	func visit_stall(c: int, home := STALL_EXIT) -> void:
		if can_cure(c, home):
			venom = 0
			shared.stall.cures += 1
			step("cure")
		if input.get("stall", {}).is_empty() or not (shopped in ["", "no"]) or hp >= hp_max:
			return
		if can_buy(c, home):
			var price := float(input.stall.price)
			relief()
			shared.stall.sold += 1
			hp = js_round(minf(hp_max, hp + hp_max * STALL_HEAL) * 10) / 10
			dull = 0
			shopped = "gouged" if price >= STALL_GOUGE else "kind" if price <= STALL_KIND else "buy"
			step("gouged" if shopped == "gouged" else "buy")
		elif shopped == "":
			shopped = "no"
			if not map.quiet.get(c, false):
				shared.stall.scared += 1
			elif shared.stall.sold + shared.stall.cures >= int(input.stall.stock):
				shared.stall.soldOut += 1
			else:
				shared.stall.refused += 1
				step("pricey")

	# おどかし像：となりか その場所を、しずかに歩いているときだけ おどろく
	var startled := {}  # もう見た像
	func startle() -> void:
		if not map.g.has("scare") or steps[steps.size() - 1].event != "walk":
			return
		var fights: int = maxi(int(chain_at.get("won", -99)), int(chain_at.get("hurt", -99)))
		for c in Array(map.floor_nb[cell]) + [cell]:
			if map.g[c] != "scare" or startled.has(c):
				continue
			startled[c] = true
			var rate: float = [1.0, 0.5, 0.0][mini(2, startled.size() - 1)]
			if rate <= 0 or walked_n - fights <= SCARE_CALM:
				continue
			joy += float(SCARE_JOY[trait_id]) * rate
			stress += float(SCARE_STRESS[trait_id]) * rate
			chain_at["boo"] = walked_n
			step("boo")
			feel(MOOD_BOO)
			return

	# よびがね：近くの持ち場の魔物が集まってくる。倒れたら false
	func ring_bell() -> bool:
		if lead == null:
			step("bell")
		stress += BELL_STRESS
		if monster_power <= 0 or (lead != null and not lead.met_now):
			return true
		var come: Array = map.near_posts(cell, BELL_RANGE).filter(func(p): return not post_empty(p))
		if come.is_empty():
			return true
		var post: int = come[0]
		for p in come.slice(0, BELL_MAX):
			if map.g[p] == "guard":
				met_guards[p] = true
			else:
				fought[p] = visited.size()
		return post_fight(post, post_power(post) * (1 + BELL_JOIN * (mini(BELL_MAX, come.size()) - 1)), str(map.g[post]))

	# 札（試作）：従業員・消耗品の近くの魔物は強い
	func card_power(c: int) -> float:
		if card_zones.is_empty():
			return 1.0
		return (CARD_STAFF if card_zones.get("staff", {}).has(c) else 1.0) * (CARD_SUPPLY if card_zones.get("supply", {}).has(c) else 1.0)

	# 魔物1匹の力（サブボスの力はのぞく）。monsterCount がなければ、どの持ち場も ちょうど昔の強さ（全部の力÷持ち場の数）になる数とみなす
	func one_power() -> float:
		return maxf(0.0, float(input.monsterPower) - float(input.get("subPower", 0.0))) / maxf(1.0, float(input.get("monsterCount", POST_OUT * POST_FORCE * maxi(1, posts))))

	func post_left(c: int) -> float:
		return float(shared.left.get(c, map.stock.get(c, POST_OUT * POST_FORCE)))

	# 控えもふくめて、もう戦える魔物がいない
	func post_empty(c: int) -> bool:
		return post_left(c) < 0.5 and float(input.get("subPower", 0.0)) <= 0

	func post_power(c: int) -> float:
		if not posts:
			return 0.0
		var team := one_power() * minf(POST_OUT, post_left(c)) * POST_FORCE + float(input.get("subPower", 0.0)) / posts
		return team * (1 + minf(ALLY_MAX, ALLY_BOOST * map.allies.get(c, 0))) * job_ward()

	# ワナの種類（input.trapKinds：マスの番号→{job, hit, other, noSpot}。書いてないマスは矢のワナ＝みんな1倍）
	func trap_kind(c: int) -> Dictionary:
		var tk = input.get("trapKinds")
		return tk.get(str(c), TRAP_PLAIN) if tk is Dictionary else TRAP_PLAIN

	func trap_hit(c: int) -> float:
		var k := trap_kind(c)
		return float(k.hit) if str(k.job) == job_key else float(k.other)

	# 僧侶はゾンビ・スケルトン・ゴーストに、魔法使いはゴーストに強い（魔物の力のうち、その魔物の分を へらす）
	# 苦手な魔物（input.foe：職業ごとの割合）の分は FOE_POWER だけ強くなる
	func job_ward() -> float:
		var foe: Dictionary = input.get("foe", {}) if input.get("foe") is Dictionary else {}
		return 1 - float(job.undead) * float(input.get("undead", 0.0)) - float(job.ghost) * float(input.get("ghost", 0.0)) + FOE_POWER * float(foe.get(job_key, 0.0))

	func post_fight(post: int, power: float, opponent: String) -> bool:
		if sticky_left <= 0 and power * (EASY_FIGHT if is_easy(cell) else 1.0) < pressure * HIDE_RATIO:
			step("hide")
			return true
		met_now = true
		met_posts[post] = true
		if map.allies.get(post, 0):
			step("call")
		if not fight(power * float(guest.get("mul", {}).get(post, 1.0)), opponent):
			return false
		if fled_now:
			return true
		var before := post_left(post)
		shared.left[post] = maxf(0.0, before - POST_LOSS * minf(1.0, POST_LOSS_BASE / maxf(1.0, float(input.visitors))))
		if before >= 0.5 and post_left(post) < 0.5:
			shared.emptied += 1
		return true

	func fight(power: float, opponent: String) -> bool:
		if is_easy(cell):
			power *= EASY_FIGHT
		fled_now = false
		met_now = met_now or opponent in ["lair", "guard", "surprise", "ambush"]
		if numb_left > 0 and opponent != "boss":
			power *= NUMB_FIGHT
		if opponent != "boss" and opponent != "mimic":
			if chain("stagger", "hurt"):
				power *= CHAIN_STAGGER
			elif chain("relax", "rest"):
				power *= CHAIN_RELAX
		var depth_mul := 1.0 + minf(0.5, maxf(0.0, float(visited.size() - EARLY_CELLS)) * 0.04)
		var fatigue_mul := 1.0 + minf(0.3, maxf(0.0, stress) / float(STRESS_BASE) * 0.3)
		var damage: float = js_round(hit_base * power / (maxi(1, pressure) * team_mul()) * DAMAGE * depth_mul * fatigue_mul * -log(1 - r() * 0.999) * 10) / 10
		# 戦士が仲間をかばう
		if job_key != "warrior":
			for m in mates:
				if m != self and m.job_key == "warrior" and m.hp > m.hp_max * COVER_HP and damage > 0:
					var part: float = minf(js_round(damage * TEAM_COVER * 10) / 10, m.hp - 1.0)
					damage = js_round((damage - part) * 10) / 10
					m.hp = js_round((m.hp - part) * 10) / 10
					m.covered += part
					shared.covers += 1
					break
		if damage >= hp * 0.75 and opponent != "boss" and visited.size() <= EARLY_CELLS and not early_fled:
			early_fled = true
			fled_now = true
			shared.earlyFled += 1
			hp = minf(hp, maxf(1.0, hp_max * pinch_line - 1.0))
			step("win", {"opponent": opponent, "damage": damage})
			return true
		if opponent != "boss":
			note_hit(damage)
		if damage >= hp:
			hp = 0
			step("fall", {"opponent": opponent, "damage": damage})
			return false
		hp = js_round((hp - damage) * 10) / 10
		joy += maxf(0.5, minf(JOY_WIN_MAX, damage / hit_base * 25)) * like.winJoy
		shared.wins += 1
		win_n += 1
		step("win", {"opponent": opponent, "damage": damage})
		feel(MOOD_WIN if damage < hp_max * MOOD_SHOCK else MOOD_HURT)
		chain_at["won"] = walked_n
		return true

	# パーティ：mates＝いっしょにいる仲間（自分もふくむ。1人なら空）、lead＝ついて行くリーダー（自分がリーダーか1人なら null）
	var mates: Array = []
	var lead: Walker = null
	var party := -1
	var number := 0
	var trod := -1  # この1歩でふんだマス（落とし穴や魔法陣で とばされる前）
	var met_now := false  # この1歩で魔物と戦った
	var boss_now := false
	var trap_seen := -1
	var heals := 0
	var covered := 0.0  # この1歩で、仲間をかばって受けたダメージ
	var grouped := false  # 仲間といっしょにいる
	var friends: Array = []  # はぐれたときの仲間（まだ中にいれば、さがして歩く）
	var parted := false  # いま はぐれている
	var was_parted := false

	func team_mul() -> float:
		return 1.0 + TEAM_HELP * maxi(0, mates.size() - 1) * (1.0 if is_easy(cell) else TEAM_NARROW)

	# 組でいちばん得意な人の力（1人なら自分）
	func best(f: Callable) -> float:
		var top: float = f.call(self)
		for m in mates:
			top = maxf(top, f.call(m))
		return top

	func spot_here() -> float:
		var k := trap_kind(cell)
		return (like.spotTrap + (0.0 if k.get("noSpot", false) and str(k.job) in ["", job_key] else float(job.spot))) * float(job.trapMul)

	var regular := false  # 常連（前にも来て、満足した人）
	var patron := {}  # 名前のある育つ常連（ふつうの客は空）

	# 常連は、次の階があれば早めに下りに行く（まだ見ていない階も、気に入った奥の階も）
	func aims_down() -> bool:
		return patron.size() > 0 and map.stairs[cell / CELLS] >= 0

	var guest := {}  # うわさの試作：{type, level, trait, ways:{道の口のマス: えらびやすさ}, chest: 宝があると信じているマス, sure: 安全だと信じているか, known: [知っている しかけのマス], mul: {マス: そこの魔物の強さの倍率}}
	var heard := {}  # うわさで場所を知っている しかけ
	var duped := false  # 古いうわさを信じている
	var told := {}  # 生きて帰ったら街で話す場所

	# 街のうわさを聞いてくる（この人だけの乱数。月の乱数の順は変えない）
	func hear_rumor(id: int) -> void:
		if int(guest.get("chest", -1)) >= 0:
			known_chests[int(guest.chest)] = true
		duped = duped or bool(guest.get("sure", false))
		for c in guest.get("known", []):
			heard[c] = true
		var rumors: Dictionary = input.get("rumors", {})
		if input.get("citizen", false):
			return
		var hr := Rng.new(job_seed ^ Rng.imul(id + 5, 0x165667B1))
		regular = hr.next() < float(input.get("regulars", 0.0)) or patron.size() > 0
		for key in rumors:
			var c := int(key)
			var part: String = rumors[key][0]
			if hr.next() >= float(rumors[key][1]) / 100.0 * (1.0 if regular else RUMOR_NEWCOMER):
				continue
			if map.g[c] != part or not map.is_open(c):
				duped = duped or RUMOR_BAD.has(part)
			elif part == "treasure":
				known_chests[c] = true
			elif part == "secret":
				found[c] = true
			else:
				heard[c] = true

	# うわさで知っているか（仲間のだれかが知っていればよい）
	func knows(c: int) -> bool:
		return heard.has(c) or mates.any(func(m): return m.heard.has(c))

	func off_guard() -> float:
		return (DUPED_SPOT if duped else 1.0) * (SCARE_SPOT if not homeward and walked_n - int(chain_at.get("boo", -99)) <= SCARE_DAZE else 1.0)

	# うわさとちがう所のワナにかかった：ここからは気をつける
	func betrayed() -> void:
		if duped:
			duped = false
			shared.duped += 1
			if outcome != "defeated":
				step("duped")

	# 分かれ道で、どの道へ行くか（部屋ごとに きめておき、入ったら次をえらぶ）。えらぶ道が2つなければ -1
	func choose_way() -> int:
		var node: int = map.node_of[cell] if map.node_of.size() else -1
		if node < 0 or map.ways[node].size() < 2:
			return -1
		var open: Array = map.ways[node].keys().filter(func(m): return not visited.has(m) and not barred(m))
		if open.size() < 2:
			return -1
		if way_pick.has(node) and open.has(way_pick[node]):
			return way_pick[node]
		if way_rng == null:
			way_rng = Rng.new(job_seed ^ Rng.imul(number + 9, 0x2545F491))
		var see: Array = open.map(func(m): return way_sight(map.ways[node][m]))
		var top := -INF
		var score: Array = see.map(func(v):
			var sum := 0.0
			for t in WAY_THINGS:
				sum += float(v[t]) * way_like(t)
			return sum)
		if guest.has("ways"):
			for k in open.size():
				score[k] += float(guest.ways.get(open[k], 0.0))
		for x in score:
			top = maxf(top, x)
		var w: Array = score.map(func(x): return JsMath.js_exp((x - top) * WAY_SHARP))
		var x := way_rng.next() * float(w.reduce(func(a, b): return a + b, 0.0))
		var at := 0
		for k in w.size():
			at = k
			x -= float(w[k])
			if x < 0:
				break
		way_pick[node] = open[at]
		# いちばんの理由：ほかの道とくらべて、いちばん点の差になったもの
		way_why = ""
		var most := WAY_TELL
		for t in WAY_THINGS:
			var avg := 0.0
			for k in see.size():
				avg += float(see[k][t]) / see.size()
			var gain := (float(see[at][t]) - avg) * way_like(t)
			if gain > most:
				most = gain
				way_why = "safe" if t == "fight" and way_like(t) < 0 else "dim" if t == "light" and way_like(t) < 0 else t
		# だれがどの道をえらんだか（画面の割合に使う。その部屋で はじめにえらんだ道だけ数える）
		var first := not way_nodes.has(node)
		way_nodes[node] = true
		for k in (open.size() if first else 0):
			var key := "%d-%d" % [int(map.ways[node][open[k]].from), int(open[k])]
			if not shared.forks.has(key):
				shared.forks[key] = {}
			for m in (mates if mates.size() else [self]):
				var e: Array = shared.forks[key].get(m.type, [0, 0])
				shared.forks[key][m.type] = [e[0] + (1 if k == at else 0), e[1] + 1]
		return open[at]

	func way_like(t: String) -> float:
		var v := float(WAY_LIKES[type][t]) + float(WAY_TRAIT.get(trait_id, {}).get(t, 0.0)) + float(WAY_JOB.get(job_key, {}).get(t, 0.0))
		return v + (float(WAY_HURT.get(t, 0.0)) if weak(REST_HP) else 0.0)

	func way_sight(way: Dictionary) -> Dictionary:
		var out := {"loot": 0.0, "fight": 0.0, "light": 0.0, "rest": 0.0, "narrow": 1.0 if int(way.long) >= WAY_LONG else 0.0, "rumor": 0.0}
		for c in way.cells:
			var part: String = map.g[c]
			if lit.size() > c and lit[c]:
				out.light += 1.0 / way.cells.size()
			if (part == "treasure" or part == "mirage") and not visited.has(c):
				out.loot = 1.0
			elif (part == "lair" or part == "guard") and not met_posts.has(c):
				out.fight = 1.0
			elif part in WAY_REST and (part != "stall" or can_buy(c) or can_cure(c)):
				out.rest = 1.0
			if RUMOR_BAD.has(part) and knows(c):
				out.rumor = 1.0
		return out

	func lost_friend() -> Walker:
		for m in friends:
			if m.outcome == "":
				return m
		return null

	func can_pick() -> bool:
		return bool(job.lockpick) or mates.any(func(m): return m.job.lockpick)

	# 魔物と出くわすか。ついて行く人は、リーダーが戦ったら いっしょに戦う
	func meet(chance: float) -> bool:
		return lead.met_now if lead != null else r() < chance

	func weak(ratio: float) -> bool:
		return hp < hp_max * ratio or mates.any(func(m): return m.hp < m.hp_max * ratio)

	# 1人の歩きの とちゅうの状態（setup で作り、turn で1歩ずつ進め、finish でまとめる）
	var stress_map: Array
	var joy_factor: float
	var dark: bool
	var type: String
	var level: int
	var job_id: String
	var stress_limit: int
	var goal: int
	var outcome: String
	var carried: String
	var dull: int
	var dull_joy: float
	var moods: Array
	var since_room: int
	var dark_run: int
	var saw_chest: bool
	var fought: Dictionary
	var dead_ends: Dictionary
	var plan: Array
	var tried: Dictionary
	var known_pits: Dictionary
	var met_guards: Dictionary
	var saw_door: bool
	var saw_sign: bool
	var dark_room: bool
	var lure: float
	var seek_lair: float
	var wary: bool
	var monster_power: float
	var boss_power: float
	var barred_c: Callable
	var fade: Array  # 帰りに あかりが消えるマス（置いていなければ空）
	var homeward := false  # 帰り道を考えているところ

	func dim(c: int) -> bool:
		return (lit.size() > c and lit[c] == false) or (homeward and fade.size() > c and fade[c])

	func walk(id: int) -> Dictionary:
		setup(id)
		for n in MAX_STEPS:
			if outcome != "":
				break
			turn()
		return finish(id)

	func setup(id: int) -> void:
		number = id
		var f = input.get("forge")
		if f is Dictionary:
			for k in f:
				forge[k] = float(f[k])
		var tr = input.get("trapRate")
		if tr is Dictionary:
			for k in tr:
				trap_rate[k] = clampf(float(tr[k]), 0, 1)
		var comfort: Dictionary = input.comfort
		easy = comfort.get("easy", [])
		blind = comfort.get("blind", [])
		lit = comfort.get("lit", [])
		fade = comfort.get("fade", [])
		stress_map = comfort.stress
		joy_factor = float(comfort.get("joyFactor", 1.0))
		dark = bool(input.get("dark", false))
		type = _pick_type()
		like = TYPES[type]
		level = int(maxf(1, js_round(float(input.level) + int(r() * 3) - 1)))
		job_id = str(input.job) if JOBS.has(str(input.get("job", ""))) else pick_job(type, level, job_seed, id, input.get("jobBias", {}))
		if patron.size():
			type = patron.type
			like = TYPES[type]
			level = int(patron.level)
			job_id = patron.job
		# うわさの試作（rumor_lab.gd）：聞いたうわさが ちがう人を、1人ずつ渡せる。渡さなければ 何も変わらない
		if id < input.get("guests", []).size():
			guest = input.guests[id]
			type = guest.type
			like = TYPES[type]
			level = int(guest.level)
			job_id = str(guest.get("job", job_id))
		job = JOBS[job_id]
		job_key = job_id
		trait_id = patron.trait if patron.size() else str(guest.trait) if guest.get("trait", "") != "" else pick_trait(job_seed, id)
		var tinfo: Dictionary = TRAITS[trait_id]
		pinch_line = float(tinfo.pinch)
		nerve = pick_nerve(job_seed, id, trait_id)
		level_n = level
		wish_cells = mini(WISH_CELLS, int(ceil(map.floor_n * WISH_SHARE)))
		hit_base = HP_BASE + level * HP_PER_LEVEL
		hp_max = int(js_round(hit_base * float(job.hp)))
		# 初心者（Lv1〜3）は小さなダンジョンでも楽しめる
		stress_limit = STRESS_BASE + level + int(job.calm) + int(tinfo.calm)
		goal = mini(JOY_BASE + int(js_round(level / 2.0)), 4 + 2 * level) + int(tinfo.goal)
		if patron.size():
			goal += maxi(0, int(patron.tired) - PATRON_FREE) * PATRON_TIRED
			for fl in mini(int(patron.deep), map.stairs.size()):
				saw_stairs[fl] = true  # 前に下りた階段の場所は おぼえている
		hp = hp_max
		stress = float(comfort.entranceStress)
		joy = 0.0
		cell = map.entrance
		outcome = ""
		carried = ""
		dull = 0
		dull_joy = 0.0
		moods = []  # [steps の番号, 気持ち]
		since_room = MOOD_ROOM_GAP
		dark_run = 0
		saw_chest = false
		visited = {cell: true}
		fought = {}
		steps = []
		step("enter")
		pressure = int(js_round(level * 10 * float(job.atk)))
		dead_ends = {}
		plan = []
		tried = {}
		known_pits = {}
		met_guards = {}
		saw_door = false
		saw_sign = false
		dark_room = false
		# 欲張りな人は宝へ まっしぐら、勇敢な人は魔物をさがす
		lure = 0.95 if trait_id == "greedy" else float(like.lure)
		seek_lair = maxf(float(like.seekLair), 0.5) if trait_id == "brave" else float(like.seekLair)
		wary = false
		brave = not dark and (r() < like.brave or bool(tinfo.brave))
		posts = map.lairs.size() + map.guards.size() + map.lurks.size()
		monster_power = float(input.monsterPower)
		boss_power = float(input.bossPower)
		barred_c = Callable(self, "barred")
		boss_alive = boss_power > 0 and map.boss >= 0
		look()
		hear_rumor(id)

	func turn() -> void:
		var step_down := false
		if lead == null and cell == map.stairs[cell / CELLS] and not down.has(cell / CELLS):
			var c := down_choice()
			set_down(c)
			if c == "go":
				step_down = true
			else:
				plan = []
				step("no" + c)
		elif lead == null and below_calls() and (content(goal) or (aims_down() and joy >= goal * DOWN_JOY)) and plan.is_empty():
			var to_stairs: Variant = map.path_to(cell, func(i): return i == map.stairs[cell / CELLS], -1, barred_c)
			if to_stairs != null:
				plan = to_stairs
			else:
				set_down("lost")
		# となりの隠し扉は1つにつき1回さがす。鍵の扉は、鍵がなければ覚えておく（組では先頭の人がする）
		for i in (map.nb[cell] if lead == null else PackedInt32Array()):
			if map.g[i] == "secret" and not found.has(i) and not tried.has(i):
				tried[i] = true
				if r() < best(func(m): return m.like.find + float(m.job.find)):
					found[i] = true
					joy += SECRET_JOY * (1 + 0.6 * forge.secret)
					step("secret")
			if map.g[i] == "door" and not has_key and not can_pick() and not saw_door:
				saw_door = true
				step("locked")
		if has_key and saw_door and plan.is_empty():
			var p: Variant = map.path_to(cell, func(i): return map.g[i] == "door" and not visited.has(i), -1, barred_c)
			if p != null:
				plan = p
		var fresh: Array = []
		if plan.is_empty() and lead == null:
			for i in map.nb[cell]:
				if not visited.has(i) and not barred(i):
					fresh.append(i)
		var next: int
		# 弱って用心しているとき：見えている休む所へ寄る。なければ、見えている巣のまわりをよける
		#   臆病な人は、けがをする前から巣をよける
		var careful := lead == null and (hp < hp_max or trait_id == "coward") and not dark and risk() > RISK_CAREFUL * patience(goal, carried, false)
		var rest: Variant = rest_way() if careful and weak(REST_HP) else null
		if careful and rest == null and fresh.size() > 1:
			var scary := threats()
			var calm := fresh.filter(func(i): return not scary.has(map.roam_zone[i]) and not scary.has(map.guard_zone[i]))
			if calm.size():
				fresh = calm
		var way := choose_way() if lead == null else -1
		if way >= 0:  # えらばなかった道の口には、入らない
			var node: int = map.node_of[cell]
			fresh = fresh.filter(func(i): return i == way or not map.ways[node].has(i))
			# 見る所がなくなったとき・行き止まりから もどってきたときも、えらんだ道へ
			if (fresh.is_empty() and plan.is_empty()) or (plan.size() and plan[plan.size() - 1] != way and map.ways[node].has(plan[plan.size() - 1])):
				var p: Variant = map.path_to(cell, func(i): return i == way, -1, barred_c)
				if p != null:
					plan = p
		# はぐれた人は、仲間のいる方へ歩く
		var friend := lost_friend() if parted else null
		var search: Variant = map.path_to(cell, func(i): return i == friend.cell, -1, barred_c) if friend != null and friend.cell != cell else null
		if lead != null:
			plan = []
			next = lead.trod
		elif step_down:
			plan = []
			next = cell + CELLS
		elif rest != null:
			if rest_goal != rest[rest.size() - 1]:
				rest_goal = rest[rest.size() - 1]
				step("seekrest")
			plan = []
			next = rest[0]
		elif search != null and search.size():
			plan = []
			next = search[0]
		elif fresh.size():
			plan = []
			var pick := r()
			var song: Variant = hear_song()
			var to_chest: Variant = null if song != null else seek(known_chests) if (shared.chestLeft > 0 or map.mirages.size()) and pick < lure else null
			var to_post: Variant = seek(known_posts) if to_chest == null and pick >= lure and pick < lure + seek_lair and not careful else null
			if song != null:
				next = song[0]
			elif to_chest != null:
				next = to_chest[0]
			elif to_post != null:
				next = to_post[0]
			else:
				next = fresh[int(floor(r() * fresh.size()))]
		else:
			if plan.is_empty():
				var song: Variant = hear_song()
				plan = song if song != null else []
			if plan.is_empty() and (shared.chestLeft > 0 or map.mirages.size()) and r() < lure:
				var s: Variant = seek(known_chests)
				plan = s if s != null else []
			if plan.is_empty():
				var p: Variant = map.path_to(cell, func(i): return not visited.has(i) and not barred(i), -1, barred_c)
				plan = p if p != null else []
			if plan.is_empty():
				outcome = "satisfied" if content_end(goal) else "bored"
				return
			# 行き止まり（細い通路のつきあたり）はがっかりする
			if map.g[cell] == "path" and map.floor_nb[cell].size() <= 1 and not dead_ends.has(cell):
				dead_ends[cell] = true
				stress += DEAD_END_STRESS * like.deadEnd * (SIGN_CALM if saw_sign else 1.0)
				step("deadEnd")
			next = plan.pop_front()
		cell = next
		trod = cell
		if step_down or (lead != null and map.g[cell] == "landing" and not visited.has(cell)):
			step("godown")
		met_now = false
		boss_now = false
		trap_seen = -1
		walked_n += 1
		sicken()
		sticky_left = maxi(0, sticky_left - 1)
		numb_left = maxi(0, numb_left - 1)
		var first := not visited.has(cell)
		visited[cell] = true
		var st = stress_map[cell]
		stress = maxf(0, stress + (float(st) if st != null else 0.0))
		if first:
			joy += (JOY_NEW_ROOM if not HALL_PARTS.has(map.g[cell]) or is_easy(cell) else JOY_NEW_PATH) * joy_factor * like.newJoy
		var part: String = map.g[cell]
		if WINDS.has(part):
			stress = maxf(0, stress - WIND_REST - 0.03 * tool_lv("wind_r"))
		if lead == null:
			look()
		step("walk")
		if cell == way and way_why != "":
			step("way" + way_why)
			shared.wayWhy[way_why] = shared.wayWhy.get(way_why, 0) + maxi(1, mates.size())
			for m in (mates if mates.size() else [self]):
				m.way_hope = way_why if way_why in ["loot", "fight", "rest"] and m.way_like(way_why) > 0 else ""
		if is_easy(cell):
			if first and since_room >= MOOD_ROOM_GAP:
				moods.append([steps.size() - 1, "room"])
			since_room = 0
		elif HALL_PARTS.has(map.g[cell]):
			since_room += 1
		dark_run = dark_run + 1 if lit.size() and not lit[cell] else 0
		if dark_run == MOOD_DARK_RUN:
			moods.append([steps.size() - 1, "dark"])
		# 勘定科目の札（試作）：在庫＝宝が見えて楽しい、客＝立ち止まってひと休み（1人1回ずつ）
		if not card_zones.is_empty():
			if not card_seen.has("stock") and card_zones.get("stock", {}).has(cell):
				card_seen["stock"] = true
				joy += CARD_STOCK_JOY
			if not card_seen.has("guest") and card_zones.get("guest", {}).has(cell):
				card_seen["guest"] = true
				stress = maxf(0, stress - CARD_GUEST_REST)
				dull = 0
		# ボスの部屋に入ると、ボスが立ちはだかる（となりのボスのマスへ）
		if lead == null and boss_alive and brave and not shared.bossDown and cell != map.boss and map.boss_zone.has(cell) and not visited.has(map.boss):
			cell = map.boss
			first = true
			visited[cell] = true
			part = "boss"
			look()
			trod = cell
			step("walk")
		# 暗いダンジョン：1つ目の部屋を見回ったら、こわくなって帰る
		if dark:
			if part != "entrance" and (part != "path" or is_easy(cell)):
				dark_room = true
			elif dark_room:
				step("dark")
				outcome = "satisfied" if joy >= goal else "bored"
				return
		var hunted := hp < hp_max * HUNT_HP
		if dark and part != "treasure":
			pass
		elif first and part == "bell" and knows(cell):
			step("knew:bell")
		elif first and part == "bell":
			if not ring_bell():
				outcome = "defeated"
				return
		elif map.guard_zone[cell] >= 0 and not post_empty(map.guard_zone[cell]) and not met_guards.has(map.guard_zone[cell]) and not NO_FIGHT.has(part) and (part == "guard" or sticky_left > 0 or meet(GUARD_MEET * (EASY_MEET if is_easy(cell) else 1.0) * (HUNT_MEET if hunted else 1))):
			var post := map.guard_zone[cell]
			var sneak := bool(blind[cell])
			met_guards[post] = true
			if part != "guard" and hp < hp_max * HUNT_HP:
				step("hunt")
			if not post_fight(post, post_power(post) * card_power(cell) * (SURPRISE if sneak else 1.0), "surprise" if sneak else "guard"):
				outcome = "defeated"
				return
		# 巣からうろついてきた魔物と出くわす
		elif map.roam_zone[cell] >= 0 and not post_empty(map.roam_zone[cell]) and visited.size() - int(fought.get(map.roam_zone[cell], -REMEET)) >= REMEET and not NO_FIGHT.has(part) and (sticky_left > 0 or meet((LAIR_MEET if part == "lair" else ROAM_MEET * (EASY_MEET if is_easy(cell) else 1.0)) * (HUNT_MEET if hunted else 1))):
			var post := map.roam_zone[cell]
			var sneak: bool = part != "lair" and bool(blind[cell])
			fought[post] = visited.size()
			if part != "lair" and hp < hp_max * HUNT_HP:
				step("hunt")
			if not post_fight(post, post_power(post) * card_power(cell) * (SURPRISE if sneak else 1.0), "surprise" if sneak else "lair"):
				outcome = "defeated"
				return
		elif first and part == "key":
			has_key = true
			joy += KEY_JOY
			step("key")
		elif first and part == "door":
			joy += DOOR_JOY
			step("door" if has_key else "pick")
		elif first and part == "secret":
			step("walk")
		elif part == "pit" and not known_pits.has(cell) and knows(cell):
			known_pits[cell] = true
			step("knew:pit")
		elif part == "pit" and not known_pits.has(cell):
			known_pits[cell] = true
			for m in mates:
				m.known_pits[cell] = true  # うしろの人は、先頭を見て よける
			if r() < (best(func(m): return (m.like.spotTrap + float(m.job.spot)) * float(m.job.trapMul)) + (EASY_SPOT if is_easy(cell) else 0.0)) * (1 - 0.3 * forge.pit) * off_guard():
				joy += SPOT_JOY
				step("spot:pit")
			elif trap_rate.pit < 1 and r() >= trap_rate.pit:
				step("walk")  # うごかなかった
			else:
				var damage: float = js_round(hit_base * PIT_DAMAGE * (1 + 0.35 * forge.pit) * (0.5 + r()) * 10) / 10
				if damage >= hp:
					hp = 0
					step("fall", {"opponent": "pit", "damage": damage})
					outcome = "defeated"
					betrayed()
					return
				hp = js_round((hp - damage) * 10) / 10
				stress += PIT_STRESS + 2 * forge.pit
				step("pit", {"damage": damage})
				betrayed()
				chain_at["hurt"] = walked_n
				cell = map.entrance
				plan = []
				step("walk")
		# ボスにたどり着く人はたまにしかいない
		elif first and part == "boss" and boss_power > 0 and (not shared.bossDown or (lead != null and lead.boss_now)):
			boss_now = true
			shared.bossReached += 1
			if map.boss_team.size():
				step("call")
			if not fight((boss_power + BOSS_BASE) * BOSS_MULTIPLIER * (1 + minf(ALLY_MAX, ALLY_BOOST * map.boss_team.size())), "boss"):
				outcome = "defeated"
				return
			if hp >= hp_max * BOSS_BEAT_HP:
				shared.bossFalls += 1
				shared.bossDown = shared.bossFalls >= int(input.get("bossLives", 1))  # 魔王城のヴェルは、2回まで立ち上がる
			else:
				outcome = "pinch"
				return
		elif first and not dark and monster_power > 0 and bool(blind[cell]) and meet(BLIND_CHANCE):
			if not fight(minf(monster_power / (posts * 2 if posts else 3), one_power() * POST_OUT * POST_FORCE / 2) * SURPRISE * job_ward(), "surprise"):
				outcome = "defeated"
				return
		elif first and not posts and monster_power > 0 and (part == "path" or part == "torch") and meet(AMBUSH_CHANCE * (EASY_AMBUSH if is_easy(cell) else 1.0)):
			if not fight(minf(monster_power / 3, one_power() * POST_OUT * POST_FORCE) * job_ward(), "ambush"):
				outcome = "defeated"
				return
		elif first and GATES.has(part):
			stress += GATE_STRESS
			if lead == null:
				step("shut")
		elif first and part == "sticky":
			sticky_left = STICKY_STEPS + int(tool_lv("sticky") / 3)
			stress += STICKY_STRESS
			step("sticky")
		elif first and part == "plaza":
			if map.quiet.get(cell, false):
				relief()
				joy += PLAZA_JOY + 0.15 * tool_lv("plaza")
				stress = maxf(0, stress - PLAZA_REST)
				dull = 0
				shared.springFees += PLAZA_TIP
				step("plaza")
			else:
				stress += PLAZA_SCARE
				step("scared")
		elif first and part == "stage":
			joy += STAGE_JOY
			dull = 0
			step("song")
		elif first and part == "mirage" and knows(cell):
			step("knew:mirage")
		elif first and part == "mirage":
			if r() < (like.spotMimic + float(job.mimic)) * (1 - 0.07 * tool_lv("mirage")):
				joy += SPOT_JOY
				step("spot:mirage")
			else:
				stress += MIRAGE_STRESS
				step("mirage")
		elif first and part == "warp" and not warped and map.warp.has(cell) and knows(cell):
			step("knew:warp")
		elif part == "warp" and not warped and map.warp.has(cell) and not knows(cell):
			warped = true
			for m in mates:
				m.warped = true  # とばされるのは先頭の1人だけ
			step("warp")
			stress += maxf(0.0, WARP_STRESS - 0.15 * tool_lv("warp"))
			cell = map.warp[cell]
			visited[cell] = true
			plan = []
			look()
			step("walk")
		elif first and part == "bench":
			relief()
			hp = js_round(minf(hp_max, hp + hp_max * BENCH_HEAL) * 10) / 10
			stress = maxf(0, stress - BENCH_REST)
			dull = 0
			step("rest")
		elif first and part == "decor":
			joy += DECOR_JOY
			step("decor")
		elif first and part == "sign":
			saw_sign = true
			dull = 0
			var p: Variant = map.path_to(cell, func(i): return map.g[i] == "treasure" and not visited.has(i), -1, barred_c)
			if p != null:
				known_chests[p[p.size() - 1]] = true
			step("sign")
		elif part == "stall":
			visit_stall(cell)
		elif part == "paidspring" and not paid_spring and hp < hp_max * PAID_SPRING_HP:
			paid_spring = true
			venom = 0
			relief()
			shared.springFees += PAID_SPRING_FEE
			hp = js_round(minf(hp_max, hp + hp_max * PAID_SPRING_HEAL) * 10) / 10
			step("heal")
		elif first and part == "spring":
			venom = 0
			relief()
			hp = js_round(minf(hp_max, hp + hp_max * SPRING_HEAL) * 10) / 10
			stress = maxf(0, stress - SPRING_REST)
			joy += SPRING_JOY
			step("heal")
		elif first and part == "trap" and knows(cell):
			trap_seen = cell
			step("knew:trap")
		elif first and part == "trap" and lead != null and (lead.trap_seen == cell or r() >= TEAM_TRAP):
			step("walk")  # 先頭の人が見つけたか、かかったのを見て よけた
		elif first and part == "trap" and r() < (best(func(m): return m.spot_here()) + (EASY_SPOT if is_easy(cell) else 0.0)) * (1 - 0.3 * forge.trap) * off_guard():
			trap_seen = cell
			joy += SPOT_JOY
			step("spot:trap")
		elif first and part == "trap" and trap_rate.trap < 1 and r() >= trap_rate.trap:
			step("walk")  # うごかなかった
		elif first and part == "trap":
			var damage: float = js_round(hit_base * TRAP_DAMAGE * trap_hit(cell) * (1 + 0.35 * forge.trap) * (0.5 + r()) * 10) / 10
			if damage >= hp:
				hp = 0
				step("fall", {"opponent": "trap", "damage": damage})
				outcome = "defeated"
				betrayed()
				return
			hp = js_round((hp - damage) * 10) / 10
			var tk := trap_kind(cell)
			if str(tk.job) == job_key and float(tk.get("weaken", 1.0)) < 1 and not weakened:
				weakened = true
				pressure = maxi(1, int(js_round(pressure * float(tk.weaken))))
			if int(tk.get("venom", 0)) > 0 and job_key != "priest":
				if venom_all == 0:
					shared.poisoned += 1
				venom = int(tk.venom)
				venom_all = venom
			note_hit(damage)
			var numb := int(tk.get("numb", 0))
			if numb > 0:
				numb_left = numb
				sticky_left = maxi(sticky_left, numb)
				shared.numbed += 1
			step("trap", {"damage": damage, "numb": true} if numb > 0 else {"damage": damage})
			feel(MOOD_TRAP)
			betrayed()
			chain_at["hurt"] = walked_n
		elif first and part == "treasure":
			saw_chest = true
			# 宝箱は、来た人それぞれが1度ずつ開けられる（ユーザー指示 2026-12-23）。中の宝があるかぎり必ず見つかる。持ち帰れるのは1人1つで、もう持っている人は、のぞくだけ
			if carried != "":
				pass
			elif shared.chestLeft > 0:
				var chest: Dictionary = shared.chest
				var rr: float = r() * shared.chestLeft
				var id_ = null
				for k in chest.keys():
					rr -= chest[k]
					if rr < 0:
						id_ = k
						break
				if id_ == null:
					for k in chest.keys():
						if chest[k] > 0:
							id_ = k
							break
				var item: Dictionary = input.items[id_]
				if item.get("mimic", false) and (dark or r() < like.spotMimic + float(job.mimic)):
					joy += SPOT_JOY
					step("spot:mimic")
				elif item.get("mimic", false):
					stress += MIMIC_STRESS
					if not fight(pressure * MIMIC_POWER, "mimic"):
						outcome = "defeated"
						return
					if fled_now:
						outcome = "pinch"
						return
					chest[id_] -= 1
					shared.chestLeft -= 1
					shared.mimicsBeaten += 1
				else:
					chest[id_] -= 1
					shared.chestLeft -= 1
					carried = id_
					got_loot = true
					joy += float(item.joy) * like.lootJoy
					if chain("spoils", "won"):
						joy += CHAIN_SPOILS_JOY
					if item.get("heal", 0):
						hp = js_round(minf(hp_max, hp + hp_max * float(item.heal)) * 10) / 10
					step("loot", {"opponent": id_})
					feel(MOOD_LOOT)
			else:
				stress += EMPTY_CHEST_STRESS
				if not chest_missed:
					chest_missed = true
					shared.chestShort += 1
				step("empty")
		startle()
		mood = move_toward(mood, 0.0, MOOD_FADE)
		# 僧侶は ピンチのとき1回だけ いのって体力を もどす
		if hp < hp_max * pinch_line and float(job.pray) > 0 and not prayed and not early_fled and not grouped:
			prayed = true
			hp = js_round(minf(hp_max, hp + hp_max * float(job.pray)) * 10) / 10
			step("pray")
		# 変化のない歩数をかぞえる（新しい細い道の少しのわくわくは数えない）
		if joy - dull_joy > JOY_NEW_PATH * joy_factor * like.newJoy + 0.001:
			dull = 0
		else:
			dull += 1
			if dull == DULL_LIMIT + 1:
				moods.append([steps.size() - 1, "long"])
			if dull > DULL_LIMIT:
				stress += DULL_STRESS
		dull_joy = joy
		if grouped:
			return  # 帰るかどうかは、みんなの様子を見て決める（team_after）
		if feels_pinch():
			outcome = "pinch"
		elif stress >= stress_limit:
			outcome = "stressed"
		# 宝箱を見るまでは、楽しくても帰らない
		elif friend != null:
			pass  # 仲間をおいては帰らない
		elif content(goal) and (map.treasures.is_empty() or saw_chest or like.wish == "win") and done_here():
			outcome = "satisfied"
		elif not dark and give_up(goal, carried):
			wary = true
			outcome = "pinch"
		elif hp < hp_max * pinch_line:  # ほんとうはピンチなのに、気づかずに進む
			dare()

	# 組の中で、自分は帰りたいか（わけ。まだなら ""）
	func wants_home(leading: bool) -> String:
		if feels_pinch():
			return "pinch"
		if stress >= stress_limit:
			return "stressed"
		if content(goal) and (map.treasures.is_empty() or saw_chest or like.wish == "win") and done_here():
			return "satisfied"
		if give_up(goal, carried) if leading else risk() > patience(goal, carried, chest_in_sight(carried)):
			return "wary"
		if leading and hp < hp_max * pinch_line:
			dare()
		return ""

	# 組になる（はじめ・合流）：知っていることを分け合う。先頭は Lvのいちばん高い人
	static func team_up(team: Array) -> void:
		team.sort_custom(func(a, b): return a.level > b.level if a.level != b.level else a.number < b.number)
		for k in ["known_chests", "known_posts", "known_rests", "found", "tried"]:
			var all: Dictionary = {}
			for w in team:
				all.merge(w.get(k))
			for w in team:
				w.set(k, all)
		for w in team:
			w.mates = team
			w.lead = null
			w.grouped = true
			if w.parted:
				w.parted = false
				w.friends = []
				w.nerve /= ALONE_NERVE

	# はぐれて1人になる
	func part() -> void:
		friends = mates.filter(func(m): return m != self)
		mates = []
		lead = null
		grouped = false
		parted = true
		was_parted = true
		nerve *= ALONE_NERVE
		plan = []
		trod = cell
		for k in ["known_chests", "known_posts", "known_rests", "found", "tried"]:
			set(k, get(k).duplicate())
		step("alone")

	# 1歩のあと：倒れた仲間・はぐれた仲間・回復・帰るかどうか。まだ中を歩く組（の配列）を返す
	static func team_after(team: Array) -> Array:
		var out: Array = []
		var here: Array = []
		var fallen := false
		for w in team:
			if w.outcome == "defeated":
				fallen = true
			elif w.cell != w.trod:
				w.part()  # 落とし穴・魔法陣で1人だけ とばされた
				w.shared.parted += 1
				if w.outcome == "":
					out.append([w])
			else:
				here.append(w)
		if here.is_empty():
			return out
		for w in here:
			if w.covered > 0:
				w.step("cover", {"damage": w.covered})
			w.covered = 0.0
		if fallen:
			for w in here:
				w.nerve *= MOURN_NERVE
				w.stress += MOURN_STRESS
				w.step("mourn")
		if here.size() == 1:
			here[0].part()
			if here[0].outcome == "":
				out.append(here)
			return out
		if here.size() < team.size():
			for w in here:
				w.mates = here
				w.lead = null
		# 鍵は組で1つあればよい
		if here.any(func(w): return w.has_key):
			for w in here:
				w.has_key = true
		# 僧侶が、いちばん弱った仲間を回復する
		for p in here:
			if float(p.job.pray) > 0 and p.heals < TEAM_HEALS and p.outcome == "":
				var weakest: Walker = here[0]
				for w in here:
					if w.hp / w.hp_max < weakest.hp / weakest.hp_max:
						weakest = w
				if weakest.hp < weakest.hp_max * TEAM_HEAL_HP and not weakest.early_fled:
					p.heals += 1
					weakest.hp = js_round(minf(weakest.hp_max, weakest.hp + weakest.hp_max * float(p.job.pray)) * 10) / 10
					p.step("pray")
					if weakest != p:
						weakest.step("healed")
						p.shared.healed += 1
		if not team_leaves(here):
			out.append(here)
		return out

	# 帰るかどうかを組で決める。リーダーがこわくなった・仲間がピンチ・半分より多くが帰りたい、のどれかなら みんなで帰る
	static func team_leaves(here: Array) -> bool:
		var head: Walker = here[0]
		var why: Array = here.map(func(w): return w.outcome if w.outcome != "" else w.wants_home(w == head))
		var stubborn := head.trait_id in ["greedy", "brave"]
		var home: bool = here.any(func(w): return w.outcome != "") or why[0] in ["wary", "pinch", "stressed"]
		for i in here.size():
			if why[i] == "pinch" and (not stubborn or here[i].hp < here[i].hp_max * STUBBORN_HP):
				home = true
		if why.filter(func(x): return x != "").size() * 2 > here.size():
			home = true
		if not home:
			return false
		if not head.steps[head.steps.size() - 1].event in ["wary", "doom", "oops"]:
			head.step("leadhome")
		for i in here.size():
			var w: Walker = here[i]
			if w.hp < w.hp_max * w.pinch_line:
				w.outcome = "pinch"
			elif why[i] == "wary" or why[i] == "":
				# 仲間に合わせて帰る人：楽しめていれば満足、まだなら「無理をせず引き返した」
				if w.content_end(w.goal):
					w.outcome = "satisfied"
				else:
					w.outcome = "pinch"
					w.wary = true
					if not w.steps[w.steps.size() - 1].event in ["wary", "doom"]:
						w.step("wary")
			else:
				w.outcome = why[i]
		return true

	# はぐれた人が、仲間のいるマスに来たら合流する
	static func rejoin(teams: Array) -> Array:
		if teams.size() < 2:
			return teams
		var out: Array = []
		for t in teams:
			var met: Variant = null
			for o in out:
				if o[0].cell == t[0].cell:
					met = o
					break
			if met == null:
				out.append(t)
				continue
			for w in t + met:
				if w.parted:
					w.step("rejoin")
			var joined: Array = met + t
			team_up(joined)
			out[out.find(met)] = joined
		return out

	# パーティが中を歩く（全員が1歩ずつ、いっしょに進む）
	static func walk_party(ws: Array) -> void:
		var teams: Array = [ws.duplicate()]
		team_up(teams[0])
		for n in MAX_STEPS:
			var next_teams: Array = []
			for team in teams:
				var head: Walker = team[0]
				if team.size() == 1:
					head.turn()
					if head.outcome == "":
						next_teams.append(team)
					continue
				var before := head.walked_n
				head.lead = null
				head.turn()
				if head.walked_n != before:
					for i in range(1, team.size()):
						team[i].lead = head
						team[i].turn()
				next_teams.append_array(team_after(team))
			teams = rejoin(next_teams)
			if teams.is_empty():
				break

	func finish(id: int) -> Dictionary:
		if outcome == "":
			outcome = "satisfied" if content_end(goal) else "bored"
		var turn := steps.size() - 1  # ここまでが行き。このあとは帰り道
		# 宝を持って帰る人を、帰り道の見張りが追いかける（1つの見張りにつき1回）
		var back: Array = []
		homeward = true
		var wrong := {}  # 帰り道の何歩めで「道をまちがえた」と気づいたか → そのまちがいで歩きはじめた歩
		if outcome != "defeated":
			var home := plan_home() if not dark and not input.get("noLost", false) else {}
			if home.is_empty():
				back = map.route(cell, map.entrance, barred_c)
			else:
				back = [cell] + home.path
				wrong = home.wrong
			if back.is_empty():
				back = map.route(cell, map.entrance, Callable(self, "blocked"))
			# 風の道のせいで帰り道がない：風にさからって帰り、つかれて「ストレスで帰った」になる
			if back.is_empty() and map.has_wind:
				against_wind = true
				back = map.push_back(cell, map.entrance)
				if outcome == "satisfied" or outcome == "bored":
					outcome = "stressed"
			back = back.slice(1)
		var whole := [cell] + back
		if outcome != "defeated" and not dark:
			back = _way_home(back, carried, wrong)
			if lost and hp > 0 and hp >= hp_max * pinch_line and stress >= stress_limit and (outcome == "satisfied" or outcome == "bored"):
				outcome = "stressed"  # 楽しく帰るはずが、迷ってへとへとに
			if hp <= 0:
				outcome = "defeated"
			elif hp < hp_max * pinch_line and (outcome == "satisfied" or outcome == "bored"):
				outcome = "pinch"  # 楽しく帰るはずが、帰り道でふらふらに
		# 記念撮影：生きて帰る人が、帰り道（と帰りはじめの場所）で記念撮影スポットのとなりを通る
		var photo := false
		if outcome != "defeated" and map.g.has("photo"):
			for c in whole:
				if map.g[c] == "photo" or Array(map.nb[c]).any(func(n): return map.g[n] == "photo"):
					photo = true
					break
			if photo:
				shared.photos += 1
		# 倒れた人が持っていた宝は、宝箱にもどる
		if outcome == "defeated" and carried != "":
			shared.chest[carried] += 1
			shared.chestLeft += 1
			carried = ""
		# ヴィータ（持ち主の決定 2026-12-21）のために：歩いたマスの数・歩いた回数・いちばん減った体力
		#   low_at：いちばん体力が減ったとき、それまでに歩いたマスの数（どれだけ奥でこわい思いをしたか）
		var low := float(hp_max)
		var low_at := 0
		var walked := {}
		for st in steps:
			walked[st.cell] = true
			if float(st.hp) < low:
				low = float(st.hp)
				low_at = walked.size()
		return {"id": "a%d" % id, "type": type, "job": job_id, "level": level, "hpMax": hp_max, "cells": visited.size(), "stepCount": steps.size(), "moods": moods, "low": low, "lowAt": low_at, "stressLimit": stress_limit, "goal": goal, "steps": steps, "outcome": outcome, "chains": chained.keys(), "againstWind": against_wind, "loot": carried, "back": back, "turn": turn, "earlyFled": early_fled, "at": cell, "trait": trait_id, "wary": wary, "tempted": tempted, "greed": tempted or dared, "fooled": (tempted or dared) and outcome in ["pinch", "defeated"], "doomed": doomed, "wish": wish_done(), "lost": lost, "party": party, "parted": was_parted, "regular": regular, "told": told.keys(),
			"shopped": shopped, "calm": wary and outcome == "pinch" and hp >= hp_max * pinch_line, "sour": wary and outcome == "pinch" and (low >= hp_max or joy < goal * RISK_SOUR)}

	# 帰り道：宝を持つ人は見張りに追われ、だれもが 帰りのワナ・伏兵の巣にあう（1か所につき1人1回）。のこりの道を返す（倒れたら空）
	func _way_home(back: Array, carried: String, wrong := {}) -> Array:
		var shop: int = map.g.find("stall") if not input.get("stall", {}).is_empty() else -1
		if not (map.guards.size() and carried != "") and not map.lurks.size() and not map.g.has("backtrap") and shop < 0 and wrong.is_empty() and fade.is_empty() and venom <= 0:
			return back
		var done := {}
		var bitten := 0
		var k := 0
		var past := 0  # もう歩いて steps に入れた歩数
		var stray := {}  # 迷いこんだ歩
		for w in wrong:
			for i in range(int(wrong[w]), int(w) + 1):
				stray[i] = true
		while k < back.size():
			var c: int = back[k]
			var hits: Array = []
			var post: int = map.guard_zone[c]
			var den: int = map.roam_zone[c]
			if stray.has(past + k) and den >= 0 and float(input.monsterPower) > 0 and not done.has(den) and not met_posts.has(den) and not post_empty(den) and not NO_FIGHT.has(map.g[c]) and way_rng.next() < LOST_MEET:
				done[den] = true
				hits.append(["lostmeet", den])
			if wrong.has(past + k):
				hits.append(["lost", c])
			if carried != "" and post >= 0 and not done.has(post) and not post_empty(post):
				done[post] = true
				var load := LOAD_CHASE * clampf(float(input.items[carried].get("cost", 0)) / 40.0, 0, 1) if input.items.has(carried) else 0.0
				if r() < CHASE_CHANCE * float(job.escape) * (1 + load):
					hits.append(["chase", post])
			var lurk: int = map.lurk_zone[c]
			if lurk >= 0 and float(input.monsterPower) > 0 and not done.has(lurk) and not post_empty(lurk) and r() < LURK_MEET:
				done[lurk] = true
				hits.append(["knew:lurk" if knows(lurk) else "lurk", lurk])
			if map.g[c] == "backtrap" and knows(c):
				hits.append(["knew:hometrap", c])
			elif map.g[c] == "backtrap" and r() >= (like.spotTrap + float(job.spot)) * float(job.trapMul) * (1 - 0.3 * forge.trap) * off_guard() and (trap_rate.trap >= 1 or r() < trap_rate.trap):
				hits.append(["hometrap", c])
			if shop >= 0 and not done.has("shop") and (c == shop or map.nb[c].has(shop)):
				done["shop"] = true
				if hp < hp_max and shopped in ["", "no"] or venom > 0:
					hits.append(["shop", shop])
			if fade.size() and fade[c] and not done.has("fade"):
				done["fade"] = true
				hits.append(["fade", c])
			if hits.is_empty():
				k += 1
				continue
			for w in back.slice(0, k + 1):
				cell = w
				sicken()
				step("walk")
			for h in hits:
				if h[0] == "shop":
					visit_stall(h[1], back.size() - 1 - k)
				elif str(h[0]).begins_with("knew:"):
					step(h[0], {"post": h[1]})
				elif h[0] == "hometrap":
					shared.homeTraps += 1
					var damage: float = js_round(hp * minf(0.8, HOME_TRAP_BITE * (1 + 0.2 * forge.trap) * (0.7 + 0.6 * r())) * pow(HOME_TRAP_WARY, bitten) * 10) / 10
					hp = maxf(1.0, js_round((hp - damage) * 10) / 10)
					bitten += 1
					step("hometrap", {"damage": damage})
					betrayed()
				elif h[0] == "fade":
					stress += FADE_STRESS
					step("fade")
				elif h[0] == "lost":
					lost += 1
					shared.lost += 1
					stress += LOST_STRESS * (SIGN_CALM if saw_sign else 1.0)
					step("lost")
				elif h[0] == "lostmeet":
					shared.lostFights += 1
					post_fight(h[1], post_power(h[1]), "lair")
				else:
					step(h[0], {"post": h[1]})
					if h[0] == "lurk":
						shared.homeFights += 1
					post_fight(h[1], post_power(h[1]) * (LURK_POWER if h[0] == "lurk" else 1.0), "guard" if h[0] == "chase" else "lurk")
				if hp <= 0:
					shared.homeFalls += 1
					return []
			back = back.slice(k + 1)
			past += k + 1
			k = 0
		# のこりの毒は、出口へ歩きながら へっていく
		var sick := mini(venom, back.size() - 1)
		for i in sick:
			cell = back[i]
			sicken()
			step("walk")
		return back.slice(maxi(0, sick))

	# 帰り道を、おぼえている道だけで考える。{path: 歩くマス, wrong: {まちがいに気づいた歩: まちがえはじめた歩}}。前の歩き方でよければ空
	# 乱数はこの人だけのもの（way_rng）。いっしょに帰るパーティは、はじめの1人が考えた道をみんなで歩く
	func plan_home() -> Dictionary:
		var key := "%d-%d" % [party, cell]
		if party >= 0 and mates.size() > 1 and shared.homes.has(key):
			if way_rng == null:
				way_rng = Rng.new(job_seed ^ Rng.imul(number + 9, 0x2545F491))
			return shared.homes[key]
		if map.route(cell, map.entrance, barred_c).is_empty():
			return {}  # 風の道などで、帰り道がまったくない（finish が考える）
		if way_rng == null:
			way_rng = Rng.new(job_seed ^ Rng.imul(number + 9, 0x2545F491))
		var from := cell
		var crew: Array = mates if mates.size() else [self]
		for m in crew:
			memo.merge(m.visited)
			memo.merge(m.memo)
		var sure: bool = crew.any(func(m): return m.regular)  # 常連は道を知っている
		var sense: float = crew.reduce(func(a, m): return minf(a, float(LOST_TYPE[m.type]) * (LOST_REGULAR if m.regular else 1.0) * (LOST_SIGN if m.saw_sign else 1.0)), 9.0)
		var strange := func(i: int) -> bool: return barred(i) or not memo.has(i)
		var path: Array = []
		var wrong := {}
		var asked := {}  # もう考えた分かれ道
		var came := -1  # 部屋に入ってきた道の口
		var bends := 0
		var feel := 0
		var feeling := -1  # 手さぐりで歩きはじめた歩
		while cell != map.entrance:
			var way: Array = map.route(cell, map.entrance, barred_c if sure or feel >= LOST_FEEL else strange)
			if way.is_empty():
				# 知らない所（魔法陣で とばされた・来た道が一方通行）：まだ見ていない近い所へ、手さぐりで歩く
				if feeling < 0:
					feeling = path.size()
				var p: Variant = map.path_to(cell, func(i): return not memo.has(i), -1, barred_c)
				if p == null or p.is_empty():
					feel = LOST_FEEL
					continue
				path.append_array(p)
				feel += p.size()
				cell = p[p.size() - 1]
				memo[cell] = true
				look()
				continue
			if feeling >= 0 and path.size():
				wrong[path.size() - 1] = feeling
				feeling = -1
			var astray := false
			for next in way.slice(1):
				var node: int = map.node_of[cell] if map.node_of.size() else -1
				if node >= 0 and map.ways[node].has(next) and next != came and not asked.has(node) and wrong.size() < LOST_TIMES:
					asked[node] = true
					var here: Dictionary = map.ways[node]
					var other: Array = here.keys().filter(func(m): return m != next and m != came and not barred(m))
					if other.size() and not here[next].cells.has(map.entrance):
						var p := LOST_BASE + LOST_MORE * (other.size() - 1) + LOST_TURNS * mini(5, bends)
						p += (LOST_DARK if dim(cell) else 0.0) + (LOST_FADE if fade.size() and fade[cell] else 0.0) + (LOST_WEAK if weak(REST_HP) else 0.0)
						if map.sign_nodes.has(node):
							p *= LOST_SIGN
						if way_rng.next() < minf(LOST_CAP, p * sense):
							var gone := _go_astray(other[int(way_rng.next() * other.size())], node)
							if gone.size():
								shared.lostAt[cell] = shared.lostAt.get(cell, 0) + crew.size()
								var start := path.size()
								path.append_array(gone)
								wrong[path.size() - 1] = start
								cell = gone[gone.size() - 1]
								look()
								came = -1
								astray = true
								break
				if map.node_of.size() and map.node_of[next] >= 0 and map.node_of[cell] < 0:
					came = cell
				if blind.size() > next and blind[next]:
					bends += 1
				path.append(next)
				cell = next
				memo[cell] = true
			if not astray:
				break
		cell = from
		var out := {"path": path, "wrong": wrong}
		if party >= 0 and mates.size() > 1:
			shared.homes[key] = out
		return out

	# まちがえた道の口へ入り、行き止まり・次の部屋・LOST_WALK 歩のどれかまで歩く（知らなければ、とちゅうの曲がり角でも気づかない）
	func _go_astray(mouth: int, node: int) -> Array:
		var p: Variant = map.path_to(cell, func(i): return i == mouth, -1, func(i): return barred(i) or (i != mouth and map.node_of[i] != node))
		if p == null or p.is_empty():
			return []
		var out: Array = p
		var last: int = out[out.size() - 2] if out.size() > 1 else cell
		var at := mouth
		for k in LOST_WALK:
			if at == map.entrance or (map.node_of[at] >= 0 and map.node_of[at] != node):
				break
			var on: Array = Array(map.nb[at]).filter(func(i): return i != last and not barred(i) and map.node_of[i] != node)
			if on.is_empty():
				break
			last = at
			at = on[int(way_rng.next() * on.size())]
			out.append(at)
			memo[at] = true
		return out

	# からくり舞台が聞こえたら、そこへ行く道（聞こえても行かない人もいる。舞台ごとに1回きめる）
	func hear_song() -> Variant:
		for i in map.stages:
			if visited.has(i) or shunned(i):
				continue
			var far: int = map.stages[i][cell]
			if far < 0 or far > STAGE_RANGE + int(tool_lv("stage") / 2):
				continue
			if not stage_will.has(i):
				stage_will[i] = r() < STAGE_PULL
			if stage_will[i]:
				var p: Variant = map.path_to(cell, func(c): return c == i, -1, barred)
				if p != null and p.size():
					return p
		return null

	func _pick_type() -> String:
		var x := r()
		var mix = input.get("mix")
		for id in TYPE_IDS:
			x -= float(mix[id]) if mix is Dictionary and mix.has(id) else TYPES[id].share
			if x < 0:
				return id
		return TYPE_IDS[TYPE_IDS.size() - 1]

# input: {rooms, cols, rows, comfort, visitors, level, monsterPower, bossPower, chest:{中身:数}, items, forge, trapRate:{trap,pit}（うごく確率）, seed, dark, mix,
#         undead・ghost（魔物の力のうち ゾンビ・スケルトン・ゴースト／ゴーストの割合。なければ0）, job（ネームド冒険者など職業をきめるとき）}
static func run(input: Dictionary) -> Dictionary:
	var map := Grid.new(input)
	if not input.get("dark", false) and not input.get("noWays", false):  # noWays：分かれ道をえらばない（くらべる用）
		map.find_ways(input.comfort.get("easy", []))
	var seed_v = input.get("seed")
	var seed_i: int = int(seed_v) if typeof(seed_v) in [TYPE_INT, TYPE_FLOAT] else hash_text(str(seed_v) if seed_v else "dungeon")
	var rng := Rng.new(seed_i)
	var chest := {}
	var chest_left := 0
	var c_in = input.get("chest")
	if c_in is Dictionary:
		for k in c_in:
			chest[k] = int(c_in[k])
			chest_left += int(c_in[k])
	var shared := {"chest": chest, "chestLeft": chest_left, "downs": range(map.stairs.size() - 1).map(func(_f): return {}), "chestShort": 0, "wins": 0, "mimicsBeaten": 0, "bossReached": 0, "bossDown": false, "bossFalls": 0, "left": {}, "emptied": 0, "homeTraps": 0, "homeFights": 0, "homeFalls": 0, "lost": 0, "lostFights": 0, "lostAt": {}, "homes": {}, "earlyFled": 0, "springFees": 0.0, "poisoned": 0, "numbed": 0, "stall": {"sold": 0, "cures": 0, "refused": 0, "scared": 0, "soldOut": 0}, "photos": 0, "knew": 0, "duped": 0, "covers": 0, "healed": 0, "parted": 0, "forks": {}, "wayWhy": {}}
	var adventurers: Array = []
	# 勘定科目の札（試作）：札から CARD_RADIUS 歩までのマス
	var zones := {}
	var cards = input.get("cards")
	if cards is Dictionary:
		for k in cards:
			var dist := map.dist_from(int(k))
			if not zones.has(cards[k]):
				zones[cards[k]] = {}
			for i in dist.size():
				if dist[i] >= 0 and dist[i] <= CARD_RADIUS:
					zones[cards[k]][i] = true
	var visitors := 0 if map.entrance < 0 else maxi(0, int(input.visitors))
	# パーティは暗いダンジョンとシミュレーションの市民にはいない（input.solo：みんな1人ずつ。くらべる用）
	var patrons: Array = input.get("patrons", [])
	var teaming: bool = not input.get("dark", false) and not input.get("citizen", false) and not input.get("solo", false)
	var parties := 0
	var at := 0
	while at < visitors:
		var together := 1
		if teaming and at % PARTY_SIZE == 0 and Walker.in_party(seed_i, at):
			together = mini(PARTY_SIZE, visitors - at)
		var ws: Array = []
		for i in range(at, at + together):
			var w := Walker.new()
			w.map = map
			w.input = input
			w.rng = rng
			w.job_seed = seed_i
			w.shared = shared
			w.card_zones = zones
			if i % PARTY_SIZE == 0 and i / PARTY_SIZE < patrons.size():
				w.patron = patrons[i / PARTY_SIZE]
			ws.append(w)
		if together == 1:
			adventurers.append(ws[0].walk(at))
		else:
			for k in together:
				ws[k].party = parties
				ws[k].setup(at + k)
				ws[k].trod = ws[k].cell
			parties += 1
			Walker.walk_party(ws)
			for k in together:
				adventurers.append(ws[k].finish(at + k))
			for w in ws:  # たがいに持ち合ったままだと、メモリーから消えない
				w.mates = []
				w.lead = null
				w.friends = []
		at += together
	for k in patrons.size():
		if k * PARTY_SIZE < adventurers.size():
			adventurers[k * PARTY_SIZE]["patron"] = patrons[k].name
	var counts := {}
	for k in OUTCOMES:
		counts[k] = 0
	for a in adventurers:
		counts[a.outcome] += 1
	# 倒れた人のヴィータは、その場でとれる（歩くのが終わってから数える。乱数の順はここまで同じ）
	var carry := {"carried": 0, "upgraded": 0, "rescued": 0}
	var depth := map.dist_from(map.entrance)
	var party_alive := {}
	for i in adventurers.size():
		if adventurers[i].outcome != "defeated" and Walker.in_party(seed_i, i):
			party_alive[int(i / PARTY_SIZE)] = true
	for ai in adventurers.size():
		var a: Dictionary = adventurers[ai]
		if a.outcome != "defeated":
			continue
		var spot: int = a.at
		# 生きている仲間が、先に連れ帰る（パーティ）
		if Walker.in_party(seed_i, ai) and party_alive.has(int(ai / PARTY_SIZE)) and rng.next() < PARTY_SAVE:
			carry.rescued += 1
			a.rescued = true
			continue
		carry.carried += 1
		if spot >= 0 and depth[spot] >= DEEP_SOUL_STEPS and rng.next() < DEEP_SOUL_UP:
			carry.upgraded += 1
	var taken := {}
	for k in chest:
		taken[k] = 0
	var treasure_taken := 0
	for a in adventurers:
		if a.loot != "":
			taken[a.loot] += 1
			treasure_taken += 1
	# 連携が決まった人数・社員の道の道具につかまった人数・帰り道がなかった人数
	var chains := {}
	for k in CHAIN_IDS:
		chains[k] = 0
	var tools := {"sticky": 0, "plaza": 0, "wind": 0, "stage": 0, "mirage": 0, "warp": 0}
	var against := 0
	for a in adventurers:
		for k in a.chains:
			chains[k] += 1
		if a.againstWind:
			against += 1
		var used := {}
		for st in a.steps:
			match st.event:
				"sticky", "plaza", "mirage", "warp": used[st.event] = true
				"song": used["stage"] = true
				"walk":
					if WINDS.has(map.g[st.cell]):
						used["wind"] = true
		for k in used:
			tools[k] += 1
	# かんたんなしかけ に会った人数（よびがねは、鳴らした回数）
	var gims := {"boo": 0, "bell": 0, "shut": 0, "fade": 0}
	for a in adventurers:
		var met := {}
		for st in a.steps:
			if gims.has(st.event):
				met[st.event] = true
		for k in met:
			gims[k] += 1
	var stress_sum := 0.0
	for a in adventurers:
		stress_sum += a.steps[a.steps.size() - 1].stress / a.stressLimit
	var avg_stress := int(js_round(stress_sum / visitors * 100)) if visitors else 0
	var by_type := {}
	for t in TYPE_IDS:
		by_type[t] = {}
		for k in OUTCOMES:
			by_type[t][k] = 0
	for a in adventurers:
		by_type[a.type][a.outcome] += 1
	var by_job := {}
	for j in JOB_IDS:
		by_job[j] = {}
		for k in OUTCOMES:
			by_job[j][k] = 0
	for a in adventurers:
		by_job[a.job][a.outcome] += 1
	# 自分で引き返した人（wary）・そのうち落ち着いて帰った人（calm：あわてた落とし物なし）・楽しむ前に帰った人（sour：口コミが悪い）・宝につられて進んだ人
	var wishes := {}  # 好みごとの [来た人, 目当てがかなった人]
	for t in TYPE_IDS:
		var group := adventurers.filter(func(a): return a.type == t)
		wishes[t] = [group.size(), group.filter(func(a): return a.wish).size()]
	var mind := {}
	for k in ["wary", "calm", "sour", "tempted", "greed", "fooled", "doomed"]:
		mind[k] = adventurers.filter(func(a): return a[k]).size()
	# 生きて帰った人が見た場所（マス→話す人の数）
	var told := {}
	for a in adventurers:
		if a.outcome != "defeated":
			for c in a.told:
				told[c] = told.get(c, 0) + 1
	# 売店：生きて帰った人のうち、足もとを見られたと思う人・親切だと思う人（口コミが動く）
	for k in ["gouged", "kind"]:
		shared.stall[k] = adventurers.filter(func(a): return a.shopped == k and a.outcome != "defeated").size()
	return {"gridCells": map.cells_n, "downs": shared.downs, "chestShort": shared.chestShort, "stall": shared.stall, "poisoned": shared.poisoned, "numbed": shared.numbed, "forks": shared.forks, "wayWhy": shared.wayWhy, "lost": adventurers.filter(func(a): return a.lost > 0).size(), "lostAt": shared.lostAt, "lostFights": shared.lostFights, "told": told, "knew": shared.knew, "duped": shared.duped, "regulars": adventurers.filter(func(a): return a.regular).size(), "parties": parties, "covers": shared.covers, "healed": shared.healed, "parted": shared.parted, "wishes": wishes, "wary": mind.wary, "calm": mind.calm, "sour": mind.sour, "tempted": mind.tempted, "greed": mind.greed, "fooled": mind.fooled, "doomed": mind.doomed, "adventurers": adventurers, "chains": chains, "tools": tools, "gims": gims, "againstWind": against, "counts": counts, "byType": by_type, "byJob": by_job, "visitors": visitors, "treasureTaken": treasure_taken, "taken": taken, "chestLeft": chest, "mimicsBeaten": shared.mimicsBeaten, "mimicFalls": adventurers.filter(func(a): return a.steps.any(func(st): return st.event == "fall" and st.get("opponent") == "mimic")).size(), "wins": shared.wins, "avgStress": avg_stress, "bossReached": shared.bossReached, "bossDown": shared.bossDown, "bossFalls": shared.bossFalls, "earlyFled": shared.earlyFled, "carry": carry, "springFees": shared.springFees, "photos": shared.photos, "emptied": shared.emptied, "homeTraps": shared.homeTraps, "homeFights": shared.homeFights, "homeFalls": shared.homeFalls, "links": map.links, "lairs": map.lairs, "guards": map.guards, "lurks": map.lurks}

# ひと月ぶん うわさを進める。rumors＝{"マス": [パーツ, 広まり1〜100]}、told＝run の結果。新しい記録を返す
static func spreadRumor(rumors: Dictionary, rooms: Array, told: Dictionary) -> Dictionary:
	var out := {}
	for key in rumors:
		var part: String = rumors[key][0]
		var c := int(key)
		var v := int(rumors[key][1])
		if rooms[c] != part:
			v -= RUMOR_OLD
		elif told.has(c):
			v = mini(100, v + mini(RUMOR_STEP, int(told[c]) * RUMOR_PER))
		else:
			v -= RUMOR_FADE
		if v > 0:
			out[key] = [part, v]
	for c in told:
		if RUMOR_PARTS.has(rooms[c]) and not out.has(str(c)):
			out[str(c)] = [rooms[c], mini(RUMOR_STEP, int(told[c]) * RUMOR_PER)]
	return out

static func validRumors(x) -> bool:
	if not (x is Dictionary) or x.size() > CELLS * FLOOR_MAX:
		return false
	for key in x:
		if not (key is String) or not key.is_valid_int() or str(int(key)) != key or int(key) < 0 or int(key) >= CELLS * FLOOR_MAX:
			return false
		var e = x[key]
		if not (e is Array) or e.size() != 2 or not RUMOR_PARTS.has(e[0]) or typeof(e[1]) != TYPE_INT or e[1] < 1 or e[1] > 100:
			return false
	return true

# 満足度（0〜100）：生きて帰った人の気分の平均から、倒しすぎをひく
const MOOD := {"satisfied": 100, "pinch": 80, "bored": 40, "stressed": 0}
# 倒しすぎの線（改善指示1-2：死亡率1割前後が「危ないけど面白い」。この線をこえると「こわい店」）
const KILL_LINE := 0.35
static func mood(counts: Dictionary) -> Dictionary:
	var visitors := 0
	for k in OUTCOMES:
		visitors += int(counts.get(k, 0))
	var defeated := int(counts.get("defeated", 0))
	var alive := visitors - defeated
	if not visitors:
		return {"score": 0, "label": "―", "cause": null}
	var kill := float(defeated) / visitors
	var score := 0.0
	if alive:
		for k in MOOD:
			score += MOOD[k] * int(counts.get(k, 0))
		score /= alive
	if kill > KILL_LINE:
		score -= (kill - KILL_LINE) * 200
	score = js_round(clampf(score, 0, 100))
	var loss := {"defeated": (kill - KILL_LINE) * 200 if kill > KILL_LINE else 0.0, "stressed": 100.0 * counts.get("stressed", 0) / alive if alive else 0.0, "bored": 60.0 * counts.get("bored", 0) / alive if alive else 0.0}
	var cause := "defeated"
	for k in ["stressed", "bored"]:
		if loss[k] > loss[cause]:
			cause = k
	var label := "ちょうどいい" if score >= 70 else "まあまあ" if score >= 45 else "こわすぎる" if cause == "defeated" else "ストレスが多い" if cause == "stressed" else "ものたりない"
	return {"score": int(score), "label": label, "cause": cause if loss[cause] > 0 else null}

# ===== 巡回観察・シミュレーションの下ごしらえ（JS の sample・flow・issues・validWalk） =====
# 体力の線：行き（入口→引き返した所）と帰り（引き返した所→入口）を、それぞれ HP_POINTS に分けて、冒険者の体力の割合（0〜1）を見る。
#   avg 平均・lo／hi 下から2割と8割の人・fallsIn／fallsHome 行き・帰りで倒れた人数。はじめの HP_POINTS が行き、のこりが帰り
const HP_POINTS := 16
static func hpCurve(result: Dictionary) -> Dictionary:
	var out := {"avg": [], "lo": [], "hi": [], "n": result.adventurers.size(), "fallsIn": 0, "fallsHome": 0}
	var at: Array = []
	for i in HP_POINTS * 2:
		at.append([])
	for a in result.adventurers:
		var turn: int = a.turn
		var fell: bool = a.outcome == "defeated"
		var home: int = a.steps.size() - 1 - turn + a.back.size()
		for i in HP_POINTS * 2:
			var hp := 0.0
			if i < HP_POINTS:
				hp = a.steps[int(js_round(float(turn) * i / (HP_POINTS - 1)))].hp
			else:
				hp = a.steps[mini(a.steps.size() - 1, turn + int(js_round(float(home) * (i - HP_POINTS + 1) / HP_POINTS)))].hp
			at[i].append(clampf(hp / a.hpMax, 0, 1))
		if fell:
			var gone_home: bool = a.steps.size() - 1 > turn
			out["fallsHome" if gone_home else "fallsIn"] += 1
	for i in HP_POINTS * 2:
		var v: Array = at[i]
		v.sort()
		var sum := 0.0
		for x in v:
			sum += x
		out.avg.append(sum / v.size() if v.size() else 0.0)
		out.lo.append(v[int(v.size() * 0.2)] if v.size() else 0.0)
		out.hi.append(v[mini(v.size() - 1, int(v.size() * 0.8))] if v.size() else 0.0)
	return out

const EVENTS := ["boo", "bell", "knew:bell", "shut", "fade", "lost", "godown", "nohurt", "notired", "nodull", "wayloot", "wayfight", "waysafe", "waylight", "waydim", "wayrest", "waynarrow", "wayrumor", "waygood", "duped", "knew:trap", "knew:pit", "knew:hometrap", "knew:lurk", "knew:warp", "knew:mirage", "cover", "healed", "alone", "rejoin", "mourn", "leadhome", "wary", "tempt", "dare", "oops", "doom", "seekrest", "enter", "walk", "sticky", "plaza", "buy", "gouged", "cure", "walk:venom", "trap:venom", "pricey", "scared", "song", "mirage", "spot:mirage", "warp", "chain:stagger", "chain:relax", "chain:spoils", "chain:relief", "mood:room", "mood:dark", "mood:long", "heal", "rest", "decor", "sign", "secret", "locked", "key", "door", "pit", "spot:pit", "spot:trap", "spot:mimic", "win:guard", "fall:guard", "win:surprise", "fall:surprise", "call", "hunt", "hide", "chase", "fall:pit", "win:lair", "win:boss", "win:ambush", "win:mimic", "fall:lair", "fall:boss", "fall:ambush", "fall:mimic", "fall:trap", "trap", "lurk", "win:lurk", "fall:lurk", "hometrap", "empty", "deadEnd", "dark", "pray", "pick", "trap:numb"]
static var _loot_re: RegEx
static func valid_event(e) -> bool:
	if not (e is String):
		return false
	if EVENTS.has(e):
		return true
	if not _loot_re:
		_loot_re = RegEx.create_from_string("^loot:[a-z][a-z0-9-]{0,39}$")
	return _loot_re.search(e) != null

# 帰り方の割合を保ったまま最大n人の足取りを小さく残す
static func sample(result: Dictionary, n := 8) -> Array:
	var list: Array = result.adventurers
	if list.is_empty():
		return []
	var size := mini(n, list.size())
	var quota: Array = []
	for k in OUTCOMES:
		var g: Array = list.filter(func(a): return a.outcome == k)
		if g.size():
			var exact := float(g.size()) / list.size() * size
			quota.append({"g": g, "exact": exact, "take": maxi(1, int(floor(exact)))})
	var left := size
	for q in quota:
		left -= q.take
	var order: Array = range(quota.size())
	order.sort_custom(func(a, b):
		var fa: float = quota[a].exact - floor(quota[a].exact)
		var fb: float = quota[b].exact - floor(quota[b].exact)
		return fa > fb if fa != fb else a < b)
	for i in order:
		var q: Dictionary = quota[i]
		if left > 0 and q.take < q.g.size():
			q.take += 1
			left -= 1
	while left < 0:
		var best = null
		for q in quota:
			if q.take > 1 and (best == null or q.take > best.take):
				best = q
		if best == null:
			break
		best.take -= 1
		left += 1
	var picked: Array = []
	# パーティが来ていれば、1組は3人そろって見本に入れる（帰り方の割合を変えずに入れられる組から）。のこりは1人で来た人を先に
	var team := -1
	var fits: Array = []
	for p in int(result.get("parties", 0)):
		var members: Array = list.filter(func(a): return a.party == p)
		if members.size() > 1 and quota.all(func(q): return members.filter(func(a): return q.g.has(a)).size() <= q.take):
			fits.append([members.reduce(func(n, x): return n + x.steps.size(), 0), p])
	if fits.size():  # 冒険の長さが まん中の組
		fits.sort()
		team = fits[fits.size() / 2][1]
		picked = list.filter(func(a): return a.party == team)
	for q in quota:
		var g: Array = q.g.filter(func(a): return a.party != team or team < 0)
		var alone: Array = g.filter(func(a): return a.party < 0)
		var left_n: int = q.take - picked.filter(func(a): return a.outcome == q.g[0].outcome).size()
		if alone.size() >= left_n:
			g = alone
		for i in left_n:
			picked.append(g[int(floor(float(i) * g.size() / left_n))])
	if not picked.any(func(a): return a.loot != ""):
		var finder = null
		for a in list:
			if a.loot != "" and picked.any(func(p): return p.outcome == a.outcome):
				finder = a
				break
		if finder != null:
			for i in picked.size():
				if picked[i].outcome == finder.outcome and (team < 0 or picked[i].party != team):
					picked[i] = finder
					break
	# 欲が出た人も、いれば1人は見本に入れる（同じ帰り方の、1人で来た人と入れかえる）
	if not picked.any(func(a): return a.greed):
		for a in list:
			var spot: Array = range(picked.size()).filter(func(i): return a.greed and a.party < 0 and picked[i].outcome == a.outcome and picked[i].party < 0 and picked[i].loot == "")
			if spot.size():
				picked[spot[0]] = a
				break
	# 育つ常連は、かならず見本に入れる（なるべく同じ帰り方の人と入れかえる）
	for a in list:
		if a.has("patron") and not picked.has(a):
			var room: Array = range(picked.size()).filter(func(i): return not picked[i].has("patron") and (team < 0 or picked[i].party != team))
			var same: Array = room.filter(func(i): return picked[i].outcome == a.outcome)
			if same.size() or room.size():
				picked[same[0] if same.size() else room[room.size() - 1]] = a
	picked.sort_custom(func(a, b): return int(a.id.substr(1)) < int(b.id.substr(1)))
	var out: Array = []
	for a in picked:
		var steps: Array = []
		var mk := 0
		for si in a.steps.size():
			var st: Dictionary = a.steps[si]
			var ev: String = st.event
			if st.has("opponent") and st.opponent:
				ev = "%s:%s" % [st.event, st.opponent]
			elif st.has("numb"):
				ev += ":numb"  # しびれ薬のワナ
			elif st.has("venom") and st.event in ["walk", "trap"]:
				ev += ":venom"  # 毒にかかっている（巡回観察で、体力の棒がむらさきになる）
			steps.append([st.cell, ev, int(js_round(st.hp / a.hpMax * 100)), mini(200, int(js_round(st.stress / a.stressLimit * 100)))])
			# 気持ちは、その歩のすぐあとに mood:〜 のできごととして残す（形は ほかのできごとと同じ）
			while mk < a.moods.size() and a.moods[mk][0] == si:
				var last: Array = steps[steps.size() - 1]
				steps.append([last[0], "mood:" + a.moods[mk][1], last[2], last[3]])
				mk += 1
		var w := {"type": a.type, "job": a.job, "trait": a.get("trait", "usual"), "level": a.level, "outcome": a.outcome, "loot": a.loot, "steps": steps, "back": a.back}
		if team >= 0 and a.party == team:
			w["party"] = 0  # いっしょに来た組の番号（1人で来た人には付けない）
		if a.regular:
			w["regular"] = true
		if a.has("patron"):
			w["patron"] = a.patron
		out.append(w)
	return out

static func valid_walk(list) -> bool:
	if not (list is Array) or list.size() > 8:
		return false
	var is_int := func(v, mx: int) -> bool:
		return (typeof(v) == TYPE_INT or (typeof(v) == TYPE_FLOAT and v == floor(v))) and v >= 0 and v <= mx
	var lre := RegEx.create_from_string("^([a-z][a-z0-9-]{0,39})?$")
	for a in list:
		if not (a is Dictionary) or not TYPE_IDS.has(a.get("type")) or not JOB_IDS.has(a.get("job")) or not TRAITS.has(a.get("trait")) or not is_int.call(a.get("level"), 99) or a.level < 1 or not OUTCOMES.has(a.get("outcome")):
			return false
		if a.has("regular") and typeof(a.regular) != TYPE_BOOL:
			return false
		if a.has("patron") and (not (a.patron is String) or a.patron.length() > 12):
			return false
		if a.has("party") and not is_int.call(a.party, 7):
			return false
		if not (a.get("loot") is String) or lre.search(a.loot) == null:
			return false
		var steps = a.get("steps")
		if not (steps is Array) or steps.size() < 1 or steps.size() > MAX_STEPS * 2 + CELLS * FLOOR_MAX:
			return false
		for s in steps:
			if not (s is Array) or s.size() != 4 or not is_int.call(s[0], CELLS * FLOOR_MAX - 1) or not valid_event(s[1]) or not is_int.call(s[2], 100) or not is_int.call(s[3], 200):
				return false
		var back = a.get("back")
		if not (back is Array) or back.size() > CELLS * FLOOR_MAX:
			return false
		for c in back:
			if not is_int.call(c, CELLS * FLOOR_MAX - 1):
				return false
	return true

# 魔物のチーム：近く（ALLY_RANGE 歩以内）で助け合う巣・見張り（とボス）の組 [[a, b], …]
static func teamLinks(input: Dictionary) -> Array:
	return Grid.new(input).links

# 人の流れ：マスごとに通った人数と、引き返した・倒れたマス
static func flow(result: Dictionary) -> Dictionary:
	var passed := []
	passed.resize(int(result.get("gridCells", CELLS)))
	passed.fill(0)
	var ends: Array = []
	for a in result.adventurers:
		var seen := {}
		for st in a.steps:
			seen[st.cell] = true
		for c in a.back:
			seen[c] = true
		for c in seen:
			passed[c] += 1
		ends.append({"cell": a.steps[a.steps.size() - 1].cell, "outcome": a.outcome})
	var mx := 0
	for v in passed:
		if v > mx:
			mx = v
	return {"pass": passed, "ends": ends, "max": mx}

static func _bfs_near(rooms: Array, start: int, limit: int) -> PackedInt32Array:
	var dist := PackedInt32Array()
	dist.resize(rooms.size())
	dist.fill(-1)
	dist[start] = 0
	var q := [start]
	var k := 0
	while k < q.size():
		var i: int = q[k]
		k += 1
		if limit >= 0 and dist[i] >= limit:
			continue
		var x := i % W
		for m in [i - 1 if x > 0 else -1, i + 1 if x < W - 1 else -1, i - W, i + W, Grid.mate_of(rooms, i)]:
			if m >= 0 and m < rooms.size() and rooms[m] and rooms[m] != "tunnel" and dist[m] < 0:
				dist[m] = dist[i] + 1
				q.append(m)
	return dist

# 入口からの歩数（zone のマスは通らない）。とどかないマスは -1
static func _bfs_avoid(rooms: Array, start: int, zone: Dictionary) -> PackedInt32Array:
	var dist := PackedInt32Array()
	dist.resize(rooms.size())
	dist.fill(-1)
	dist[start] = 0
	var q := [start]
	var k := 0
	while k < q.size():
		var i: int = q[k]
		k += 1
		var x := i % W
		for m in [i - 1 if x > 0 else -1, i + 1 if x < W - 1 else -1, i - W, i + W, Grid.mate_of(rooms, i)]:
			if m >= 0 and m < rooms.size() and rooms[m] and rooms[m] != "tunnel" and dist[m] < 0 and not zone.has(m):
				dist[m] = dist[i] + 1
				q.append(m)
	return dist

# ボスの部屋（ボスととなりのマス）を通らないと行けない宝箱のマス
static func guardedChests(rooms: Array) -> Array:
	var start := rooms.find("entrance")
	var boss_c := rooms.find("boss")
	if start < 0 or boss_c < 0:
		return []
	var zone := {boss_c: true}
	for i in [boss_c - 1, boss_c + 1, boss_c - W, boss_c + W]:
		if i >= 0 and i < rooms.size() and abs(i % W - boss_c % W) <= 1:
			zone[i] = true
	zone.erase(start)
	var dist := _bfs_near(rooms, start, -1)
	var around := _bfs_avoid(rooms, start, zone)
	return range(rooms.size()).filter(func(i): return rooms[i] == "treasure" and dist[i] > 0 and around[i] < 0)

# 歩いた結果から「気づいた所・課題」を出す
static func issues(result: Dictionary, rooms: Array, max_n := 4) -> Array:
	var list: Array = result.adventurers
	var n := list.size()
	if not n:
		return []
	var mn := maxi(2, int(ceil(n * 0.08)))
	var tally := {}
	var add := func(kind: String, cell: int, by) -> void:
		var key := "%s|%d" % [kind, cell]
		if not tally.has(key):
			tally[key] = {"kind": kind, "cell": cell, "count": 0, "by": {}}
		var v: Dictionary = tally[key]
		v.count += 1
		if by:
			v.by[by] = v.by.get(by, 0) + 1
	var kill: float = float(result.counts.defeated) / n
	for a in list:
		var last: Dictionary = a.steps[a.steps.size() - 1]
		if a.outcome == "defeated" and kill > KILL_LINE:
			add.call("defeated", last.cell, last.get("opponent") if last.get("opponent") else last.event)
		if a.outcome == "stressed":
			add.call("stressed", last.cell, null)
		if a.outcome == "bored":
			add.call("bored", last.cell, null)
		var once := {}
		for st in a.steps:
			var opp = st.get("opponent")
			var key = "deadEnd" if st.event == "deadEnd" else "trap" if (st.event == "trap" or st.event == "hometrap" or st.event == "pit" or (st.event == "fall" and (opp == "trap" or opp == "pit"))) else "bossDown" if (st.event == "win" and opp == "boss" and result.bossDown) else null
			if key and not once.has(key + str(st.cell)):
				once[key + str(st.cell)] = true
				add.call(key, st.cell, null)
	var found: Array = tally.values().filter(func(v): return v.kind == "bossDown" or v.count >= mn)
	var passed: Array = flow(result)["pass"]
	var start := rooms.find("entrance")
	if start >= 0:
		var dist := _bfs_near(rooms, start, -1)
		var near_boss := {}
		var boss := rooms.find("boss")
		if boss >= 0:
			var bd := _bfs_near(rooms, boss, 3)
			for i in rooms.size():
				if bd[i] >= 0:
					near_boss[i] = true
		var unseen: Array = []
		for i in rooms.size():
			if dist[i] > 0 and not passed[i] and rooms[i] != "secret" and not near_boss.has(i):
				unseen.append(i)
		if unseen.size() >= 4:
			var far: int = unseen[0]
			for b in unseen:
				if dist[b] > dist[far]:
					far = b
			found.append({"kind": "unseen", "cell": far, "count": unseen.size(), "by": {}})
		# だれも開けに来なかった宝箱（ボスの部屋の中や向こうは「ボスが守る宝箱」）
		var guarded := guardedChests(rooms)
		for i in rooms.size():
			if rooms[i] == "treasure" and dist[i] > 0 and not passed[i]:
				found.append({"kind": "guarded" if guarded.has(i) else "lonelyChest", "cell": i, "count": n, "by": {}})
	var weight := {"bossDown": 6, "guarded": 5, "lonelyChest": 1.5, "defeated": 1.3, "stressed": 1.3, "bored": 1, "deadEnd": 0.7, "trap": 0.5, "unseen": 0.15}
	var idx: Array = range(found.size())
	idx.sort_custom(func(a, b):
		var wa: float = found[a].count * weight[found[a].kind]
		var wb: float = found[b].count * weight[found[b].kind]
		return wa > wb if wa != wb else a < b)
	var out: Array = []
	for i in idx.slice(0, max_n):
		var v: Dictionary = found[i]
		var by = null
		var top := -1
		for k in v.by:
			if v.by[k] > top:
				top = v.by[k]
				by = k
		out.append({"kind": v.kind, "cell": v.cell, "count": v.count, "visitors": n, "by": by})
	return out
