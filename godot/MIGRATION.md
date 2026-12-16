# Godot 移行の計画

HTML 版（ルートの `index.html` と JS）は**凍結しました**（2026-12-15、ユーザーの決定）。これからの本体は Godot 版です。
HTML 版には機能を足さず、書き写すときの「お手本」としてだけ使います。すべての段階で **JS と同じ入力から同じ答えが出る**ことをテストで確かめます。
新しい機能は、移行が終わってから Godot 版に足します（それまでは JS と同じ答えを保つ）。

## 決まりごと
- 関数の名前・状態（`state`）の形・キーの名前は JS と同じにする（キャメルケースのまま）。
- セーブ（`scripts/core/company_storage.gd`）は JS と同じ決まり（version 26・保存しない項目・`-backup`・`-old`・枠のキー）で、中身だけ JSON の文字ではなく `var_to_bytes` のバイト列にする（Godot の JSON は小数の最後の桁がずれ、読みもどすと数が変わるため）。置き場所は `user://saves/<キー>.sav`（`FileStorage`）。ブラウザー版のセーブは読まない。
- 表（パーツ・大きさ・資格など）は手で写さず、`tools/export_data.cjs` で `company-core.js` から `scripts/core/core_data.gd` を作る（自動生成。直接書きかえない）。
- 数のあつかいは JS に合わせる：`js_round`＝floor(x+0.5)、`imul` は16ビットに分けてかける、表のキーは文字列（`js_str`）。
- 乱数は mulberry32 を同じに書き写す。
- `sin`・`cos`・`exp`・`hypot` は Godot のものを使わず、`scripts/core/js_math.gd` の `js_sin`・`js_cos`・`js_exp`・`js_hypot` を使う（V8 と同じ fdlibm の計算。Godot の計算は最後の1桁がずれることがあり、地図や人数が変わってしまう。どの機械でも同じ答えになる）。
- GDScript の小数の書き方は、桁が長いと最後の1桁がずれる。長い桁の定数はビットで書く（`js_math.gd` の `from_words`）。Godot の JSON の読みも最後の1桁がずれるので、比べるテストは小さな差を同じとみなす。
- JS の `sort` はならびを保つ（同じ値は前の順のまま）が、Godot の `sort_custom` は保たない。同じ値がありうる所は、元の番号でくらべる。
- 画面（`scripts/ui/`）から、お金や持ち物が動く `company_core.gd` の操作（`placeRoom`・`templateRooms`・`undoRooms`・`hire`・`fillChest` など）を呼ぶときは、`Core.〜` を直接呼ばず `G.coreOp("名前", [引数])` を使う（JS の `booked` と同じ記帳をする。直接呼ぶと帳簿に「その他の損益」が出る）。
- 部ができているかは `G.deptOpen(部)`・`G.deptOpenAny()`。中のパーツ・冒険者の絵と吹き出しの表は `ui.gd` の `PART_ART`・`ADV_ART`・`BUBBLES`。
- 幅を決めて折り返す文字は `UI.label(…, 幅)` を使う（場所を先に決めると折り返さないので、関数の中の順番を変えない）。
- Godot 側を直したら、比べるテストを回す（下の「確かめ方」）。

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
| 4c | 中を作る（`scripts/ui/rooms_editor.gd`：本物のダンジョンを `placeRoom` で書きかえる、パーツの段階と資格、おてほん・全部うめる・入口を広げる・元にもどす、予想と「さっきの形とくらべると」、ためしに営業と課題）・巡回観察（`scripts/ui/patrol_view.gd`：真上から、`patrol_core.gd` の再生） | できた（斜めの表示・色分け・課題の札は 4g） |
| 4d | 月を進める・できごと・月末のけっか・あと払いの精算（おまかせ精算）・両替所・素材のお店とお助け便 | できた（グラフ・ニュースは 4g） |
| 4e | 物語と案内（`scripts/story/story.gd`：台本の読み方 `parseStory`・会話の出る条件 `TALKS`・称号の場面のあとの一言・ミルカの簿記メモ・文節の区切り。`scripts/ui/talk_view.gd`：はじまりの物語・全画面の場面（背景・立ち絵・見出し・スキップ）・地図の下の案内（胸から上）。`story_text_view.gd`：ふりがなつきで1文字ずつフェード）。見終えるとパーツの段階が開き、両替所も開く | できた（台本307行・会話の条件1632回すべて一致。効果音・BGM は 5） |
| 4f | 社員と会社（`scripts/ui/admin_view.gd`：社員リスト・採用・任命・育成・資格の試験・店舗一覧（広げる・移転・解体）・目標・前のセーブ）・部署（`depts_view.gd`：総務部・各部の担当と効き目・宣伝部の噂と街の人の調査）・製作部（`workshop_view.gd`：宝を自作する・しかけをきたえる）・決算書（`books_view.gd`：損益計算書・貸借対照表・キャッシュフロー・仕訳帳・ミルカのひとこと。決算をすると自動で開く）・成績表（`score_view.gd`）。小窓の土台は `dialog_view.gd`。下のコマンド（社員・店舗・目標・部署・成績表）・研究の「部署の研修」・案内の「社員名簿へ」「宣伝部へ」・目標のライバルの札 | できた（宝のドット絵は形ごとの簡単な絵。テスターはまだ） |
| 4g | テスター（`scripts/core/tester_core.gd`・`scripts/ui/tester_view.gd`：タイトルの「ダンジョンのテスター」か起動の引数 `-- --tester`。ゲームのセーブには書かず、テスト中のダンジョンは `demon-ceo-dungeon-tester` に残す。冒険者のLvとお題は `G.testerLevel`・`G.testerTheme` で差しかえる。巡回は斜めで開く）・レートと相場のグラフ（`scripts/ui/rate_chart.gd`：両替所の魂のレート、店の詳細の魔物の相場と ▲高い・▼安い、魂と魔物のニュース、魔物管理部の来月の見通し。月のけっかにも魂のニュース）・巡回観察の斜めの表示（`scripts/ui/patrol_iso.gd`、`patrol_view.gd` の `patrolMode`＝"flat"/"iso"。切りかえ・拡大・全体・追う・ドラッグ・ホイール）・中を作る（いごこち・人の流れの色分け、住みごこちチェック、課題の番号の札（押すとそのマスへ飛びパーツを持つ、形を変えると前の結果）、すすめ方の4段階、魔物のチームの点線と持ち場の札、盛り土と壁の正面、矢印キーとEnter）・宝のドット絵（`scripts/pixel_sprites.gd` の `treasure`、JS と同じドット） | できた（まだ：冒険者・魔物・ボスのドット絵（`PixelSprites` の人物。斜めの人物の向きは左右の反転だけ）、中を作るの拡大・縮小と「うごかす」、ためしに営業で魔物が歩く表示、おてほん・全部うめるの確かめ、称号アップの小窓） |
| 5a | 効果音とBGM（`scripts/ui/sound.gd`：HTML 版と同じ9つの音とBGMを、音のファイルなしで合成。設定は `user://sound.cfg` でセーブとは別、☰メニューの「効果音」。ボタンの音は木に入ったボタンを1か所で聞き、操作の音は `G.opHook` から） | できた（耳では まだ聞いていない。音の大きさは実機で確かめる） |
| 5b | 仕上げ・書き出し（Windows／Steam など）・コントローラー | これから |

## 確かめ方（リポジトリのルートで）
まとめて回すには `godot/tools/check.sh`（全部・5分ほど）か `godot/tools/check.sh --quick`（速いものだけ）。Godot がなければ `godot/tools/setup_godot.sh` が Linux 用を自分で入れる。プルリクエストを出すと GitHub でも同じ物が回る（`.github/workflows/check.yml`）。1つずつ回すときは下のとおり。
```sh
node godot/tools/export_data.cjs          # 表を作り直す
node godot/tools/make_fixtures.cjs        # シミュレーションの答えを JS で作る
node godot/tools/core_fixtures.cjs        # company-core の答えを JS で作る
node godot/tools/month_fixtures.cjs       # 月の流れを JS で遊んで記録する
godot --headless --path godot --script res://tests/compare.gd
godot --headless --path godot --script res://tests/core_compare.gd
godot --headless --path godot --script res://tests/month_compare.gd
godot --headless --path godot --script res://tests/storage_test.gd
godot --headless --path godot --script res://tests/ui_test.gd       # 画面のボタンを押して、状態と帳簿をたしかめる
# 画面ごとのたしかめ：ui_test_editor（中を作る）・ui_test_iso（斜めの巡回）・ui_test_tester（テスター）・ui_test_charts（グラフとニュース）・ui_test_sound（音と宝の絵）
```
`tests/fixtures.json`・`tests/core_fixtures.json`・`tests/month_fixtures.json` は大きいのでコミットしない。
GDScript に書きまちがいがあると headless の Godot が止まらないことがあるので、自動で回すときは `timeout` をつける。
