# Godot 移行の計画

**移行は終わりました。** HTML 版（`index.html` と JS）は 2026-12-15 に凍結し、2026-12-16 に Godot 版へ一本化して消しました（段階 5b。HTML 版は git の履歴に残っています）。
移しているあいだは、すべての段階で **JS と同じ入力から同じ答えが出る**ことをテストで確かめていました（シミュレーション800人・company-core 約6500回・月の流れ・台本・ドット絵がすべて一致）。いまは Godot 版が正本で、新しい機能はここに足します。
下の「決まりごと」は書き写しのときのもの。関数名・状態の形・キーは JS と同じ名前のままなので、コメントの「○○.js の △△」は、もとの名前を示しています。

## 決まりごと
- 関数の名前・状態（`state`）の形・キーの名前は JS と同じにする（キャメルケースのまま）。
- セーブ（`scripts/core/company_storage.gd`）は JS と同じ決まり（はじめ version 26、いまは 31＝ネームド冒険者の記録・評価の口コミ（直近50人）・ワナの作動率・宝箱補充係・まねっこダンジョンと子会社（M&A）・保存しない項目・`-backup`・`-old`・枠のキー）で、中身だけ JSON の文字ではなく `var_to_bytes` のバイト列にする（Godot の JSON は小数の最後の桁がずれ、読みもどすと数が変わるため）。置き場所は `user://saves/<キー>.sav`（`FileStorage`）。ブラウザー版のセーブは読まない。
- 表（パーツ・大きさ・資格など）は、もとは `company-core.js` から書き出した `scripts/core/core_data.gd`。一本化してからは、このファイルを直接直す。
- 数のあつかいは JS に合わせる：`js_round`＝floor(x+0.5)、`imul` は16ビットに分けてかける、表のキーは文字列（`js_str`）。
- 乱数は mulberry32 を同じに書き写す。
- `sin`・`cos`・`exp`・`hypot` は Godot のものを使わず、`scripts/core/js_math.gd` の `js_sin`・`js_cos`・`js_exp`・`js_hypot` を使う（V8 と同じ fdlibm の計算。Godot の計算は最後の1桁がずれることがあり、地図や人数が変わってしまう。どの機械でも同じ答えになる）。
- 部ができているかは `G.deptOpen(部)`・`G.deptOpenAny()`。中のパーツ・冒険者の絵と吹き出しの表は `ui.gd` の `PART_ART`・`ADV_ART`・`BUBBLES`。
- 幅を決めて折り返す文字は `UI.label(…, 幅)` を使う（場所を先に決めると折り返さないので、関数の中の順番を変えない）。
- GDScript の小数の書き方は、桁が長いと最後の1桁がずれる。長い桁の定数はビットで書く（`js_math.gd` の `from_words`）。Godot の JSON の読みも最後の1桁がずれるので、比べるテストは小さな差を同じとみなす。
- JS の `sort` はならびを保つ（同じ値は前の順のまま）が、Godot の `sort_custom` は保たない。同じ値がありうる所は、元の番号でくらべる。

## 段階
| 段階 | 中身 | 状態 |
|---|---|---|
| 0 | 冒険者のシミュレーション（`dungeon-sim.js` の `run`・`mood`）と、中を作る・ためしに営業の試作画面 | できた（22711歩すべて一致） |
| 1a | `company-core.js` の中を作る部分（大きさ・建設費・岩・パーツの段階と資格・おてほん・`roomStats`・`roomComfort`・`roomDanger`・`roomRating`・`placeRoom`・`undoRooms` など） | できた（6452回の呼び出しすべて一致） |
| 1b | 経済：魂のレートとニュース・魔物の相場とニュース・宝の中身と自作の宝・製作部・しかけをきたえる | できた |
| 1c | 会社：社員・採用候補・資格と試験・部署と効き目・称号・ライバル・今月のお題・認知度と噂・チャレンジと成績・`newCompany`・検証・`derive` | できた |
| 1d | 帳簿：`balanceSheet`・記帳・減価償却・決算・帳簿の検証 | できた（1a〜1d で `company-core.js` の関数135個、21501回の呼び出しがすべて一致） |
| 2 | ゲームの状態と月の流れ（`scripts/core/game_core.gd`：地図・街までの道・魔物・`initialState`・`newDungeon`・建てる・魔物と宝・公開・`operatingMonth`・`advanceMonth`・できごと・魂を売る・月末の精算・おまかせ精算・研究・修理・記帳 `booked`・`bookMonth`・決算）。JS で7つの種を最大12か月遊んだ操作の列を Godot でくり返し、操作ごとに答えと状態全体をくらべる | できた（771操作すべて一致） |
| 2a | セーブ（`company-storage.js` → `scripts/core/company_storage.gd`、`validCompany`・`validExperience`・セーブ枠 `chooseSlot`・`persistCompany`・`loadCompany`・`slotSummary`・`deleteSlot` は `game_core.gd`）。月の流れのくらべで、操作ごとの検証の答え・保存する形・こわしたセーブ53通りの検証をくらべ、`tests/storage_test.gd` でバックアップ・古いセーブ・枠を確かめる | できた（771操作の検証・21回の保存がすべて一致） |
| 2b | `dungeon-sim.js` の残り（`issues`・`sample`・`flow`）、`patrol-core.js`（`scripts/patrol_core.gd`、巡回の入力 `patrolInput` は `game_core.gd`）。月を進めるたびと予想のたびに、入力・再生計画・魔物の場所と体力を JS とくらべる | できた（巡回98回すべて一致） |
| 3 | 世界の形（`scripts/core/world_gen.gd`：高さ・地形・海岸線 `lands`）。川（`rivers`）は画面を移すときに | できた（地図ごと一致） |
| 4a | 画面の土台：タイトル・セーブえらび（3枠）・上の帯（状態と目標）・地図（`scripts/ui/map_view.gd`：海・地面・がけ・川・道・山と木と街の絵・名前・海の大へびとコンパス。絵は裏のスレッドで作り `user://map_cache` に残す）・下の「つぎにやること」（`nextCompanyTask`）とコマンド・☰メニュー（セーブ・ロード・タイトルへ）・建設／研究／記録の小窓 | できた |
| 4b | 建設（作り方・大きさ・場所えらび・はじめは洞くつの小だけ・工場）とダンジョンの詳細（公開の準備・魔物の購入と配置・宝箱・守りの設定・修復・先月のけっか） | できた |
| 4c | 中を作る（`scripts/ui/rooms_editor.gd`：本物のダンジョンを `placeRoom` で書きかえる、パーツの段階と資格、おてほん・全部うめる・入口を広げる・元にもどす、予想と「さっきの形とくらべると」、ためしに営業と課題）・巡回観察（`scripts/ui/patrol_view.gd`：真上から、`patrol_core.gd` の再生） | できた（斜めの表示は 4h、色分けと札は 4i、右の欄・拡大・キー操作・盛り土は 4j） |
| 4d | 月を進める・できごと・月末のけっか・あと払いの精算（おまかせ精算）・両替所・素材のお店とお助け便 | できた（両替所のグラフ・ニュースは 4g） |
| 4e | 物語と案内（`scripts/story/story.gd`：台本の読み方 `parseStory`・会話の出る条件 `TALKS`・称号の場面のあとの一言・ミルカの簿記メモ・文節の区切り。`scripts/ui/talk_view.gd`：はじまりの物語・全画面の場面（背景・立ち絵・見出し・スキップ）・地図の下の案内（胸から上）。`story_text_view.gd`：ふりがなつきで1文字ずつフェード）。見終えるとパーツの段階が開き、両替所も開く | できた（台本307行・会話の条件1632回すべて一致。決算書のミルカのひとことは 4f。効果音・BGMは指示があるまで入れない） |
| 4f | 社員と会社（`scripts/ui/admin_view.gd`：社員リスト・採用・任命・育成・資格の試験・店舗一覧（広げる・移転・解体）・目標・前のセーブ）・部署（`depts_view.gd`：総務部・各部の担当と効き目・宣伝部の噂と街の人の調査）・製作部（`workshop_view.gd`：宝を自作する・しかけをきたえる）・決算書（`books_view.gd`：損益計算書・貸借対照表・キャッシュフロー・仕訳帳・ミルカのひとこと。決算をすると自動で開く）・成績表（`score_view.gd`）。小窓の土台は `dialog_view.gd`。下のコマンド（社員・店舗・目標・部署・成績表）・研究の「部署の研修」・案内の「社員名簿へ」「宣伝部へ」・目標のライバルの札 | できた（宝のドット絵は 4j、テスターは 4g） |
| 4g | テスター（`scripts/ui/tester_screen.gd`：`scenes/tester.tscn` か起動の引数 `--tester` で開く。物語・経営・セーブをとばし、作り方・大きさ・開店月・ボス・魔物・宝・しかけ・冒険者のLv・お題・人数をえらんで「中を作る」と「1か月うごかす（巡回観察）」。冒険者のLvとお題は `G.testerLevel`・`Core.testerTheme` でテスターの中だけ差しかえる。形は `user://dungeon_tester.json` に残し、書き出し・読みこみは HTML 版と同じ JSON）・両替所の魂のレートの板とグラフ（`rate_chart.gd`、`rateSvgHTML` の書き写し）・魂のニュース・魔物の相場のグラフとニュース・魔物の札の ▲高い／▼安い。中を作るのパーツの欄は、パーツがふえて入りきらないと3列になる | できた（斜めの巡回は 4h） |
| 4h | 巡回観察の斜めの表示（`patrol_view.gd` の `_draw_iso`：`drawPatrolIso` の書き写し。床の絵を菱形にゆがめ、壁は掘ったマスのまわりの低いブロック（壁の絵を上と左右の面に貼る・となりも壁の面は描かない・冒険者やボスのななめ前の壁は半透明）、人物・宝箱・壁を x+y の順に描く。「斜めで見る／真上で見る」・＋−・全体・冒険者を追う、ドラッグ・ホイール・ピンチ。向きは `last_mode` でゲームを終えるまで覚え、テスターははじめから斜め）。真上の表示のボスの絵が種族の名前で引けていなかったのも直した | できた |
| 4i | 中を作るのいごこち／人の流れの色分け（魔物の数の札・チームの点線・うろつく範囲・課題の番号の札も） | 済み |
| 4j | 残りの細部：ファミコン風のドット絵 `scripts/pixel_sprites.gd`（`pixel-sprites.js` の書き写し。冒険者・魔物・ボスの向きと歩く2コマ・自作の宝。`node godot/tools/sprite_fixtures.cjs` → `res://tests/sprite_compare.gd` で162枚が JS と同じ）・ためしに営業を `PatrolCore.plan` で（魔物がうろつく・吹き出し・体力のバー・魂・できごとの一行、押すと終わる）・中を作るの右の欄（課題・形の評価のメーター・ヒント・むずかしさの内訳・お客さんの好み・住みごこちチェック）とつくる→ためす→みつける→なおすの4段・拡大と縮小（＋−・全体・ホイール・中ボタンでうごかす）・矢印キーとEnterで置く・盛り土の9スライス（`grid_view.gd` の `draw_bank`）と壁の正面・巡回観察の真上の表示にも盛り土とドット絵とできごとの記録（`patrol_events`）・製作部の宝のドット絵・タイトルのコウモリの大群（`title_bats.gd`） | 済み |
| 5a | 総監査の補い：店の詳細（店の役割・お題・宣伝（認知度）・倒す割合（旧称：活かさず殺さずメーター）（予想の帰り方・守りと戦力）・ボスの採用と製作部へ・修復・店舗一覧へ・名前を変える `renameDungeon`・結果のうちわけと赤字のアドバイス `lossAdvice`・常連の冒険者 `regularText`）・月の報告（会社全体の魔貨の増減・店ごとの帰り方）・両替所の「不足分だけ売る」・地図（ゾルガのねぐら `rivalLairSpots`・うずしおと船の動き・人の多さ）・☰の「はじめから」とセーブの「けす」（確かめの小窓 `UI.confirm`）・中を作るの何も掘っていないときの案内と作り方ごとの説明・お知らせが小窓にかぶらない | 済み |
| 5b | Godot に一本化：HTML 版のゲーム・テスト・JS とくらべるテストと書き出しの道具（`tools/*.cjs`・`tests/*_compare.gd`）を消した。台本は `story/story_text.txt`（と下書き `story/scenario_draft.txt`）が正本。台本エディターだけ `tools/scenario-editor/` に移して txt を直接ひらいて保存するように。台本のたしかめは `tests/story_test.gd` | 済み |
| 6 | 効果音とBGM（指示があってから）・コントローラーの操作・仕上げ・書き出し（Windows／Steam など） | これから |

## 確かめ方（リポジトリのルートで）
まとめて回すには `godot/tools/check.sh`（全部・5分ほど）か `godot/tools/check.sh --quick`（速いものだけ）。Godot がなければ `godot/tools/setup_godot.sh` が Linux 用を自分で入れる。プルリクエストを出すと GitHub でも同じ物が回る（`.github/workflows/check.yml`）。1つずつ回すときは下のとおり。
```sh
godot --headless --path godot --script res://tests/story_test.gd
godot --headless --path godot --script res://tests/storage_test.gd
godot --headless --path godot --script res://tests/sim_test.gd
godot --headless --path godot --script res://tests/ui_test.gd       # 画面のボタンを押して、状態と帳簿をたしかめる
xvfb-run -a godot --path godot --resolution 1280x720 --script res://tests/tester_test.gd -- <写真のフォルダー>
xvfb-run -a godot --path godot --resolution 1280x720 --script res://tests/ui_shot.gd -- <写真のフォルダー>
```
GDScript に書きまちがいがあると headless の Godot が止まらないことがあるので、自動で回すときは `timeout` をつける。
