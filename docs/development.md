# 開発の手引き（ファイル・テスト・これからの作業）

CLAUDE.md と README.md から移した、開発する人（AI）向けの文書です（2026-12-17）。

## HTML 版とのつながり

はじめは HTML（ブラウザー）で作り、2026-12-16 に Godot へ一本化して HTML 版を消した（ユーザーの決定。HTML 版は git の履歴にある）。Godot 版は HTML 版を関数名・状態の形・キーまで同じに書き写したもので、下の決まりに出てくる関数名（`roomStats`・`booked` など）は Godot でも同じ名前。ただし画面の関数（HTML 版の `〜HTML` など）は Godot では `scripts/ui/` の `_snake_case` の名前になっている（下の文は Godot の名前に直してある。`monsterMarketHTML`・`soulNewsHTML` のように HTML 版の名前のまま書いてある所は、コードのコメントにその名前がある）。コードのコメントの「○○.js の △△」は、もとの HTML 版の名前を示す。もとのファイルとの対応：`company-core.js`→`scripts/core/company_core.gd`（表は `core_data.gd`）・`dungeon-sim.js`→`scripts/dungeon_sim.gd`・`patrol-core.js`→`scripts/patrol_core.gd`・`pixel-sprites.js`→`scripts/pixel_sprites.gd`・`world-gen.js`→`scripts/core/world_gen.gd`・`company-storage.js`→`scripts/core/company_storage.gd`・`game.js`／`experience.js`／`management.js` の画面でない部分→`scripts/core/game_core.gd`（画面は `scripts/ui/`：地図 `map_view.gd`・経営の画面 `game_screen.gd`・中を作る `rooms_editor.gd`＋方眼紙 `scripts/grid_view.gd`・巡回観察 `patrol_view.gd`・社員と会社 `admin_view.gd`（履歴書 `resume.gd`）・部署 `depts_view.gd`・製作部 `workshop_view.gd`・決算書 `books_view.gd`・成績表 `score_view.gd`・相場のグラフ `rate_chart.gd`・会話 `talk_view.gd`＋`story_text_view.gd`・タイトル `title_screen.gd`＋`title_bats.gd`・テスター `tester_screen.gd`・部品 `ui.gd`・小窓の土台 `dialog_view.gd`）・`story-view.js`→`scripts/story/story.gd`（画面は `talk_view.gd`）・`story-text.js`→`story/story_text.txt`。

## ファイル構成

| ファイル | 担当 |
| --- | --- |
| `godot/project.godot` | Godot のプロジェクト（1280×720 の舞台を1920×1080 に拡大） |
| `godot/scripts/core/company_core.gd` | 経営のロジック（画面なし）のいちばん上の段：新しい会社・帳簿（決算）・セーブの検証。ほかのファイルは `Core = preload("…/company_core.gd")` だけを使い、`Core.関数名` で下の段の関数も呼べる |
| `godot/scripts/core/company_base.gd` → `company_rooms.gd` → `company_staff.gd` → `company_economy.gd` → `company_growth.gd` → `company_trip.gd` | `company_core.gd` の下の段（`extends` でつながる。2026-12-18 に分けた）。base＝表の名前と小さな道具、rooms＝大きさ・パーツ・方眼紙・形の評価、staff＝社員・部署・資格・配下と称号の計算、economy＝ヴィータ・相場・流行り・ネームド・口コミ・宝・製作、growth＝広げる・ライバル・満足度・噂・チャレンジ・M&A、trip＝社員の探索と町のにぎわい。下の段から上の段の関数は呼べないので、新しい関数は それを使う段か、それより上の段に置く |
| `godot/scripts/core/core_data.gd` | 会社の表（大きさ・作り方・パーツ・資格・部署など） |
| `godot/scripts/core/game_core.gd` | 地図・魔物・月の流れ・セーブの検証とセーブ枠 |
| `godot/scripts/core/company_storage.gd` | セーブ（version 43、バックアップ） |
| `godot/scripts/core/world_gen.gd` | 世界の形（種から大陸・地形・川・街） |
| `godot/scripts/core/js_math.gd` | `sin`・`cos`・`exp`・`hypot`（HTML 版と同じ計算） |
| `godot/scripts/dungeon_sim.gd` | 冒険者のシミュレーション（月の結果・予想・巡回観察の共通の元） |
| `godot/scripts/patrol_core.gd` | 巡回観察の再生計画 |
| `godot/scripts/core/first_try.gd` | ためしのほら穴（最初の遊び）のしくみ。画面は `scripts/ui/first_try_view.gd` |
| `godot/scripts/pixel_sprites.gd` | ドット絵（動くシートの切り出しと、コードで描くキャラ） |
| `godot/tools/units/make_gold_icon.py` | ゴールド（人間のお金）のアイコンを描く |
| `godot/tools/units/make_bosses.py` | ボスの動くシートを、ユーザーのポーズ表から作る（`docs/spec-ui.md`） |
| `godot/tools/map_tone.py` | ユーザーの地図の絵（`tools/map_drafts/`）を、いまの地図になじませて `art/` へ書く |
| `godot/tools/units/make_units.py`・`make_tiles.py`・`make_moods.py`・`make_plan.py` | 冒険者・村人・魔物の動くシートと、社員の技のマスの絵と、気持ちの吹き出しの絵と、図面のしるしの絵を作る道具（Python・numpy・Pillow。直したら `pngquant` をかける） |
| `godot/tools/iso_art.py` | 3D（斜め）のダンジョンの絵 `art/iso_*.png`（床・壁・立体の置き物・火）を作る。見せるのは `scripts/ui/iso_ground.gd` と `patrol_view.gd` |
| `godot/scripts/story/story.gd` | 台本の読み方と会話の出る条件 |
| `godot/scripts/ui/` | 画面（タイトル・地図の経営画面・中を作る・巡回観察・会話・社員と会社・部署・製作部・決算書・成績表・テスター） |
| `godot/story/` | 台本と下書き（txt） |
| `godot/art/`・`godot/fonts/` | 絵とフォント（しっぽり明朝 B1、SIL OFL。使う字だけをぬき出し、元にない記号 ◁▷▶☰✓ などを描き足してある。作り直しは `tools/font_symbols.py`） |
| `godot/tools/scenario-editor/` | 台本エディター（ブラウザーで開く道具。ゲームは読まない） |
| `godot/tests/` | テスト |
| `scenario.md` | あらすじ・人物・伏線・場面の出る条件のノート |
| `maou-ceo-kikakusho.md` | 企画の原案（将来の構想をふくむ） |
| `docs/spec-*.md`・`docs/features.md` | 仕様（ダンジョン・会社・市場・画面・物語）と、できていることの一覧 |
| `docs/manual/` | 遊ぶ人向けの説明書（絵つき）。絵は `screens.tsv`・`marks.tsv` の表どおりに `godot/tools/doc_shots.sh`（`tools/doc_shot.gd`）が撮る。取りこぼしは `godot/tools/manual_sync.sh` で見る |
| `docs/pv/` | PV（宣伝の動画）の絵コンテと表（`shots.tsv`）。`godot/tools/pv.sh`（`tools/pv_shot.gd`）が表どおりに録画して mp4 にする |
| `docs/development.md` | この文書（ファイル構成・テスト・次の作業） |
| `docs/future-notes.md` | 機能がふえたときに気をつけること（AI 向けの「こうなったら → こうする」） |
| `godot/tools/autoplay.gd`・`autoplay.sh` | 自動プレイでバランスを点検する道具（下の「バランスの点検」） |
| `tools/autoplay-report.md` | いまの自動プレイの結果（Godot 版） |
| `godot/tools/walker_report.gd` | 冒険者の動きの点検（性格・好みごとに、引き返す・宝・ボス・満足の割合。`-- snake` か `-- fork`） |
| `godot/tools/home_compare.gd` | 巣とワナの置き方くらべ（一本道 snake・分かれ道 fork。`godot --headless --path godot --script res://tools/home_compare.gd -- fork 16`） |
| `godot/tools/layout_compare.gd`・`tools/layout-compare.md` | 配置くらべ（適当配置・入口固め・奥引き込み を同じ部品でくらべる。`godot --headless --path godot --script res://tools/layout_compare.gd`） |
| `godot/tools/stall_compare.gd`・`tools/stall-compare.md` | 売店くらべ（場所・ねだん・店番。1分ほど。`-- --out ../tools/stall-compare.md`）。|
| `godot/tools/first30.gd` | 最初の30分しらべ（案内どおりに進めたとき、何か月目にどの会話が何ページ出るか・冒険者に何が起きるかを数える。15秒ほど）。結果と案は `docs/first30-plan.md` |
| `godot/tools/chest_compare.gd` | 宝箱くらべ（宝箱の数と中の宝の数で、取れた人・からっぽだった人を数える。30秒ほど）。24か月の会社全体は `tools/chest-autoplay.md` |
| `godot/tools/card_proto.gd`・`tools/card-proto.md`・`tools/card-proto.png` | 勘定科目の札の試作（ゲーム本体には入っていない）。札の置き場所くらべ。`godot --headless --path godot --script res://tools/card_proto.gd -- --out ../tools/card-proto.md --board /tmp/cards.json`、絵は `python3 godot/tools/card_proto_pic.py /tmp/cards.json tools/card-proto.png` |
| `godot/tools/siting_report.gd`・`tools/siting-report.md` | 立地と客層の点検（同じ作りの店をいろいろな場所に建てて、客層・来る人・倒れた割合・売上・★・討伐隊をくらべる。ゲームの数字は変えない） |
| `tools/autoplay-findings.md` | 自動プレイの結果を読んで分かったこと（気になる所・HTML 版とのくらべ） |
| `tools/income-review-2026-12-23.md` | 収入の調整の前の数字（お客の上限・1店の1か月・遊び方ごとのもうけ・直し方の案） |
| `tools/balance-review-2026-12-19.md` | 改善指示書のあとのバランス総点検（HTML 版・改善前・PR 21 後・いまの4つをくらべる） |

## テストの回し方

まとめて回すには、リポジトリのどこからでも `godot/tools/check.sh`（全部・5分ほど）か `godot/tools/check.sh --quick`（速いものだけ・1分ほど）。Godot がなければ Linux では `godot/tools/setup_godot.sh` が自分で入れます。プルリクエストを出すと GitHub でも同じテストが自動で回り、結果は ✅／❌ で出ます（`.github/workflows/check.yml`）。

1つずつ回すときは、Godot の実行ファイルを `godot` とすると、リポジトリのルートで：

```sh
godot --headless --path godot --script res://tests/story_test.gd
godot --headless --path godot --script res://tests/storage_test.gd
godot --headless --path godot --script res://tests/sim_test.gd
godot --headless --path godot --script res://tests/autoplay_test.gd
godot --headless --path godot --script res://tests/ui_test.gd
xvfb-run -a godot --path godot --resolution 1280x720 --script res://tests/tester_test.gd -- <写真のフォルダー>
xvfb-run -a godot --path godot --resolution 1280x720 --script res://tests/ui_shot.gd -- <写真のフォルダー>
```

（Windows では `xvfb-run -a` を付けずに動かします。）`rumor_lab_test.gd` は うわさの試作（`docs/depth-check.md`）、`story_test.gd` は台本と下書きのまちがい・ゲームが使う場面がそろっているか、`storage_test.gd` はセーブ、`works_test.gd` は数か月かかる仕事と うわさの広がり、`sim_test.gd` は冒険者のシミュレーション（ボスのうしろの宝箱・階段）、`autoplay_test.gd` はいくつかの種で最後の月まででたらめに遊ばせ、操作のたびにセーブの検証・帳簿の合わない分・マイナスの数がないかと、セーブの読みなおし・同じ種で同じ結果になるかを確かめます。`ui_test.gd` は画面のボタンを本当に押して状態と帳簿が正しく動くか、`tester_test.gd` はダンジョンのテスター、`detail_fit.gd` は店の詳細のどのタブもスクロールなしでおさまるか（`ui_shot.gd` と同じく xvfb で流す）、`ui_shot.gd` は画面を順に動かして写真をとります（セーブはメモリーに書くので、本物のセーブはさわりません）。

### くわしい決まり

まとめて回すのは、リポジトリのどこからでも `godot/tools/check.sh`（全部・5分ほど。画面を出すテスターと写真は xvfb-run があるときだけ）か `godot/tools/check.sh --quick`（速いものだけ）。1つずつ回すときは `godot/` で（Godot の実行ファイルを `godot` として。headless の Godot は書きまちがいで止まらないことがあるので `timeout` をつける）：

```sh
godot --headless --path . --check-only --script res://<直したスクリプト>
godot --headless --path . --script res://tests/story_test.gd
godot --headless --path . --script res://tests/storage_test.gd
godot --headless --path . --script res://tests/sim_test.gd
godot --headless --path . --script res://tests/autoplay_test.gd   # 自動で最後の月まで遊ばせ、操作のたびにセーブの検証・帳簿・マイナスがないかを確かめる
godot --headless --path . --script res://tests/ui_test.gd      # 画面のボタンを本当に押して、状態と帳簿をたしかめる
xvfb-run -a godot --path . --resolution 1280x720 --script res://tests/tester_test.gd -- <写真のフォルダー>
xvfb-run -a godot --path . --resolution 1280x720 --script res://tests/ui_shot.gd -- <写真のフォルダー>
```

警告はエラーにしていない（`project.godot` に設定なし。整数どうしの割り算は小数が切りすてられるので、JS と同じ小数がほしい所は `float()` にする）が、`:=` で型が決まらない所はエラーで止まるので、型ははっきり書く。ラムダは外の変数を値で取りこむ（書きかえたいときは配列に入れる）。画面のボタンを足したら `ui_test.gd` で押して状態が変わることを確かめる（`UI_TEST_TRACE=1` で、たしかめた項目を順に出す。とちゅうで止まったら240秒で時間切れの「だめ」になる）。画面を変えたら `ui_shot.gd` の写真（110枚ほど）を見て、文字のはみ出し・「保存できませんでした」がないかを確かめる（セーブはメモリーに書くので、本物のセーブはさわらない）。テストのために実際のプレイヤーのセーブを初期化しない。

## バランスの点検（自動プレイ）

数字（値段・強さ・来る人数・目標など）を変えたら、変える前と後で回して、結果をくらべる。

- `godot/tools/siting_report.gd`：同じ作りの店（洞くつ・小・一本道のおてほん・金貨3つ、魔物は倒れる人が1割前後になる数）を、街からの近さ・地形・首都かどうか・人の多さのちがう場所に1つずつ建て、9か月 営業させて `tools/siting-report.md` に書く（`godot/` で `godot --headless --path . --script res://tools/siting_report.gd -- --seeds 8 --sites 40 --out ../tools/siting-report.md`、10分ほど）。月ごとの職業の内訳は `game_core.gd` の `lastSims`（保存しない）から読む。`--no-bias` をつけると街の種類による客層を切って測る（くらべる用。`G.cityBiasOff`）。
- `godot/tools/autoplay.sh`：30の種 × 10の遊び方 × 24か月を、画面なしで自動で遊ばせ、`tools/autoplay-report.md` に書く（4つ同時に動かして20〜40分ほど。CPU 4つのクラウドで41分）。`--verbose` で1ゲームずつ「次の称号に足りない物」と魔王になった月も出す。
- `--seeds 10`：種の数を変える（速く見たいとき）。`--only バランス型`：1つの遊び方だけ。
- 1ゲームの月ごとのようすを見るとき（`godot/` で）：`godot --headless --path . --script res://tools/autoplay.gd -- --seeds 1 --only バランス型 --trace --json /tmp/a.bin`
- 遊び方（`autoplay.gd` の `STRATEGIES`）：バランス型・倒しまくる型・やさしい店型・宝重視型・魔物重視型・宣伝重視型・ヴィータを売る型・ヴィータを取り込む型・奥引き込み型（宝箱を奥だけにし、倒れる人が1割前後になるよう毎月 魔物の数を合わせる）・放置に近い型。数字は「どうふるまうか」だけで、ゲームの数字は変えない。
- 帳簿の「気になる行」のえらび方：`--slack wise`（ふだん。席のあき具合で生かすか直すか）・`fix`・`keep`・`leave`・`off`（起きない）。`--slacklog` で、起きた月と帳簿の行を出す。
- ゲームと同じスクリプト（`scripts/core/`・`dungeon_sim.gd`）を使い、乱数も種と月で決まるので、同じ版なら何度回しても同じ結果になる。
- 報告：破産・詰み（3か月だれも来ない）の割合、24か月目の魔貨と純資産、店の数、赤字の月、倒す割合、店の評価★、称号とチャレンジの目標、魔王に届いた月、もうけの内訳（帳簿の勘定ごと）、1つの店の1か月（客の上限に当たった割合）、だれも来なかった店の理由、「バランス型」の月ごとの平均。
- 遊び方の動き（建てる場所・魔物の数・宝・ヴィータの売り方）を変えたら、それも報告の頭に書く。

## 次の作業候補と既知の制約

0. コンテスト応募に向けた課題は `docs/contest-plan.md`。Godot 版でまだのこと：効果音とBGM（指示があってから）・コントローラーの操作の仕上げ（しくみは `pad.gd` にある。地図や方眼紙で十字キーでとなりへとぶ動き・「A：決定　B：もどる」の案内はまだ）・両替所の数を入れて売る操作（いまは1個・全部・不足分のボタン）・海の波のしるしの動き・書き出し（Windows／Steam など。ユーザーが言うまでしない）。
1. 長い遊び（3年目・10年目の目標）を通常UI操作で通しプレイし、複数シードで詰みや極端な収益を調べる。
2. 目標の月（1年・3年・10年）は めやす。達成した月に次へ進み、利益目標はその目標がはじまってからの増分。
3. 採点の利益はステージ単位だが、生還者・負傷などは会社の累計。集計単位を変更する際は表示と保存形式のversionを整合させる。
4. `game_core.gd` と `game_screen.gd` は大きい。小さく切り出すときは `ui_shot.gd`・`tester_test.gd` で回帰を確かめる。HTML 版とくらべるテストは一本化で消えたので、シミュレーションや経営の計算を変えるときは、変える前と後で同じ種の結果をくらべるなどして、意図しない変化がないかを確かめる。
5. 世界統一、本格的なCXO組織、8能力値と固有スキルの詳細な社員生成は企画全体として未完成。実装済みと断言しない。
6. 階は4つまで（ユーザー指示。`docs/spec-dungeon.md` の「次の階」、上限は `CompanyCore.FLOOR_MAX` と `DungeonSim.FLOOR_MAX`）。
7. ボスの交代制は 2026-12-18 にいしださんの改善指示（1-1）で入れた（`docs/spec-dungeon.md` の「ボスの交代」）。

## 決まりのくわしい元の文

`CLAUDE.md` には短くした決まりだけをのこした。ここは、短くする前の文（2026-12-17 まで）。

「魔王CEOのダンジョンカンパニー」は開発途中の日本語ダンジョン経営ゲーム。対象は小中学生。立地・魔物・宝の釣り合いを考え、冒険者を全滅させすぎず、奥へ引き込んでヴィータを集め、経営を続けることが核です。

遊びの核（ユーザー談）：ダンジョンを作り、その中で冒険者がタクティカルに動く。プレイヤーは冒険者の動線（どこを通り、どこで戦い、どこで宝を見て、どこで帰るか）を考えて、より最適な配置を目指す（お店の動線づくりのような配置パズル）。そのうえで、複数のダンジョンと会社をトータルで経営することがゲームの肝。新しい機能はこの2つ（動線の配置パズル・全体の経営）を深めるかで優先を決める。

ゲーム本体は `godot/`（Godot 4.4）。まず `README.md`（開き方・ファイル構成）、`godot/scripts/core/company_core.gd`、`godot/scripts/core/game_core.gd`、`godot/scripts/ui/game_screen.gd` を読み、現在のコードを確認してください。`maou-ceo-kikakusho.md` は将来構想を含む原案で、現状の実装仕様そのものではありません。

このリポジトリの持ち主はエンジニアではなく、制作はすべて AI にまかせている。次を守る。

- **人にコマンドを打たせない。** 環境の用意・テストは AI が自分でやる。「これを実行してください」と頼まない。どうしても人の手が要るときは、何のためかを やさしい言葉で言う。
- **直したら、自分でテストを回す。** `godot/tools/check.sh`（下の「検証」）。Godot がなければ、このスクリプトが自分で入れる。通ってから「できました」と言う。通らなければ、通るまで直す。
- **報告は、やさしい日本語で短く。** 何がどう変わったか（遊ぶ人から見て）・確かめたこと・まだ確かめていないこと。
- **決まりを変えたら、文も直す。** 仕様はこの `CLAUDE.md`、Godot 移行の記録は `godot/MIGRATION.md`。
- プルリクエストを出すと、GitHub が同じテストを自動で回す（`.github/workflows/check.yml`）。赤くなったら、記録を読んで直す。
- 機能がふえると困りそうな所は `docs/future-notes.md` に「こうなったら → こうする」の形でまとめてある。画面を足す・コントローラー対応・数字を変える・階数などの大きな作りかえの前に、合う項目を読む。

- `scripts/core/`（`company_core.gd`・`game_core.gd`・`company_storage.gd`・`world_gen.gd`）と `dungeon_sim.gd`・`patrol_core.gd`・`story.gd` は画面（ノード）なしで動き、テストできる。純粋な経営判断はできる限りこちらへ寄せ、画面（`scripts/ui/`）は表示と操作だけにする。`dungeon_sim.gd`（冒険者のシミュレーション）が月次の結果・予想・巡回観察の共通の元。`patrol_core.gd` は記録された足取りを再生用の時間の流れに直すだけ。`pixel_sprites.gd` は冒険者・魔物・ボスのファミコン風ドット絵。
- 乱数は mulberry32（種と月で決まる）。`sin`・`cos`・`exp`・`hypot` は `scripts/core/js_math.gd` の `js_sin` などを使う（どの機械でも同じ地図・同じ結果になるように）。数のあつかいは `js_round`（floor(x+0.5)）など HTML 版の決まりのまま。Godot の `sort_custom` は同じ値の順を保たないので、同じ値がありうる所は元の番号でくらべる。
- 効果音とBGMは、ユーザーが指示するまで入れない（下の決まりにある BGM・効果音は HTML 版にあったもので、Godot 版にはない）。

既存の動作を先に確認し、ユーザーの最新指示を優先する。無関係な全面書き換えは避ける。

AI にまかせて作るときの案内（もとの README）：

- AI（Claude など）向けの引き継ぎは `CLAUDE.md`、これから気をつけることは `docs/future-notes.md`。
- テストは `godot/tools/check.sh` が全部まとめて回す（AI が自分で回す）。プルリクエストを出すと GitHub でも自動で回り、結果は ✅／❌ で出る。
