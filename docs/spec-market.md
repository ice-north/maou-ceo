# 仕様：お客・人気・市場

CLAUDE.md から移した仕様です（2026-12-17）。決まりを変えたら、この文書を直してください。
認知度と評価（★）・今月のお題・流行りと魔導掲示板・ネームド冒険者・魔物の相場・M&A。

## 人気と評価

- ダンジョンの `awareness`（認知度0〜100）が来訪者に掛かり、満足度（倒す割合・宝の持ち帰り）が人気と口コミに効く。噂を流す（宣伝）は1店舗につき月1回。
- ダンジョンの評価（ユーザー指示：直近50人の平均を小数第1位まで）：`d.rating` は `d.scores`（直近 `REVIEW_MAX`＝50人の口コミの★1〜5、保存する）の平均（`reviewAverage`、小数第1位。だれも来ていなければ `REVIEW_START`＝3）。月の営業で `monthReviews` が来た人の口コミを作る：生きて帰った人が1人1つ、帰り方で★（`REVIEW_SCORE`：満足5・ピンチ4.2・ものたりない2.6・ストレス1）、宝を持ち帰った人は+`REVIEW_TREASURE`（★の低い人から）、倒れた人が `REVIEW_KILL_LINE`＝55%をこえた分は「こわい店」の★1（`REVIEW_SCARY`、宣伝部の広報 `guard` でへる）。ならびは店と月で決まるまぜかた。`addReviews` が足して古い分をすてる、`reviewPreview` は予想（活かさず殺さずメーターの「口コミの予想」）。評価は来る人に `dungeonDemand` の rating/3 で掛かる。ネームド冒険者の口コミは何人ぶんにもなる（`NAMED_GAIN`・`NAMED_LOSS`・`NAMED_MEH` の reviews と score）。検証は 50人まで・★1〜5・評価が平均と同じ。古い `d.reviews` は魔導掲示板の文の口コミ（別のもの）。星評価：`G.starReview(d)` が 評価、絵の星（評価を整数にした1〜5、公開前は0、`starCount` は地図用の軽い方）、口コミの人数 `count`、よい所・わるい所の短い理由（各 `STAR_REASONS_MAX`＝3まで。先月の満足度・倒されすぎ・ストレス・ものたりない・持ち帰った宝の自慢・形の評価 `roomRating` の星・宝箱の中身 `chestLure`・休業のわけ）を返す。店の詳細のいちばん上（`_star_review`：星・★3.7・直近N人の平均）と、地図のダンジョン名のうしろ（★3.7）に出す。
- 今月のお題（`CompanyCore.monthTheme`、`MONTH_THEMES`：ふつう・宝さがし祭り・腕だめし大会・探検ブーム。2か月目までは ふつう、あとは種と月から決まり保存しない）が冒険者のタイプの割合 `mix` を変える（`DungeonSim.run` の `input.mix`、予想と月次の両方）。編集画面の「お客さんの好み」と店の詳細に出す。店の役割（`storeRole`：むずかしさで やさしい店・ふつう・狩りの店）。満足度70以上の やさしい店に冒険者が来た月は、狩りの店の認知度+`ROLE_SYNERGY`（`roleSynergy`、口コミで強い人が流れる）。宣伝部の街の声に、ためしの課題（`DungeonSim.issues`）からの口コミとゾルガとのくらべを足す。月の報告の「常連の冒険者」（`regularHTML`）は `d.lastWalk` でいちばんLvの高い人の帰り方を一行で出すだけ（保存しない）。

## 流行りとネームド冒険者

- 流行りと魔導掲示板（ユーザーの案：人間側の はやりすたりを読むのが判断の中心）：`CompanyCore.trend(seed,month)`（種と月だけで決まり保存しない。`TREND_FROM`＝5か月目から6か月で1めぐり `TREND_CYCLE`：兆し sign → 噂 rumor → ブーム boom×2 → 終わり end → しずか calm）。はやるのは魔物1種類（めぐり c で安い方から 3+2c 種類のうち1つ）か作り方1つ（3割）。`TREND_PHASES` の price（はやりの魔物の仕入れ値、`trendPrice` を `monsterMarket` に掛ける。相場・ニュースと重ねても 0.45〜2倍にとめる）と visit（その魔物を置いた店・その作り方の店の来る人、`trendVisit`、月次と予想の両方）。だれでも噂・ブーム・終わりは分かり、兆しは宣伝部の担当がいるとき、来月の見通しは調査部の担当がいるとき（`trendKnown`）。書きこみは `snsPosts`（はやりの書きこみは段階ごとに 1・3・6・2、ほかはふだんの書きこみ）、文は `G.snsText`、ミルカの報告は `G.snsReport`。全画面の会話 `sns`（第1話のあと5か月目から、公開した店があれば）を見ると下のコマンド「魔導掲示板」（小窓、`game_screen.gd` の `sns_open`・`_sns`）が出る（`G.snsReady`）。月の報告の上に一行と「魔導掲示板を見る」、店の詳細に `_trend_note`（効いているか・理由・倍率）。`tests/sim_test.gd` の `trend_checks` が確かめる。
- ネームド冒険者（ユーザーの案）：`CompanyCore.NAMED`（6人。id・名前・Lv・タイプ・好きな作り方 `kind`・倒したときの魂 `soul`・宣伝の強さ `fans`・性格。名前は 魔導掲示板の `SNS_USERS` と同じ人）。`NAMED_FROM`＝6か月目から、月のはじめ（`state.turn += 1` のすぐあと）に `planNamed` が その月の予定 `s.named.plan`＝{id,dungeonId,month} を決める（種と月で半分の月、公開した店があるとき、倒していない人で Lv≦3＋月/2、好きな作り方の店を先に）。月の営業のあと `G.resolveNamed` が その人1人だけで `DungeonSim.run`（タイプを1つにした mix）を歩かせ、帰り方で `applyNamed`：倒す＝`soul` の魂+1（帳簿は魂の獲得）・`NAMED_LOSS`・`gone`／満足・ピンチ＝`NAMED_GAIN`×fans×(1+0.25×なかよし度)・なかよし度+1（`NAMED_FRIEND` 4段）／ものたりない・ストレス＝`NAMED_MEH`／店がお休み＝なにもなし。認知度0〜100にとめる。けっかは月の報告の理由とログ、`s.named.last`、魔導掲示板（`G.namedPosts`）。店の詳細に `_named_note`、魔導掲示板の下に会った人（`_named_list`）。保存は `s.named`＝{met:{id:{visits,friend,gone}},plan,last}（`newCompany` の `emptyNamed`、検証 `validNamed`）。倒した人は 魔導掲示板に書きこまない。`tests/sim_test.gd` の `named_checks`・`storage_test.gd`・`ui_test.gd` が確かめる。

## 魔物の相場

- 魔物の仕入れ値には月ごとの相場がある（ユーザーの案：先物のように。`CompanyCore.monsterMarket(seed,month,種類,買える種類の数)`、ふだん0.7〜1.3倍、`MONSTER_MARKET_FROM`＝4か月目から、種と月と種類で決まり保存しない。種類のidは `MARKET_KINDS`＝`MONSTERS` と同じ順。魔物のニュース `monsterNews`（`MONSTER_NEWS_FROM`＝5か月目から、買える種類の1つを15〜30%、次の月は半分、`monsterNewsFactor`。`monsterNewsHTML` で相場の上に出し、魔物管理部の担当がいると来月のニュースも））。`monsterBuyPrice`＝`monsterCost`×魔物管理部の `buy`×相場。店の詳細の魔物の札に ▲高い・▼安い、`monsterMarketHTML` に種類ごとの相場のグラフ（魂のレートと同じ `rateSvgHTML`、この8か月とmonsterCostの点線。魔物管理部の担当がいると来月の見通しを白い丸で。仕入れなので安い＝緑・高い＝赤）。いつものねだんとの差は決算の「魔物の仕入れの差額（相場・値引き）」`monsterDeal`。チュートリアルは全画面の場面 `market`（ミルカ、事務所。第1話のあと4か月目から、公開した店があれば。グラフ・点線・ニュース・魔物管理部の見通しの読み方）。

## M&A（まねっこダンジョン）

- M&A（ユーザーの案）：`COPY_FROM`＝9か月目から `COPY_EVERY`＝5か月ごとに、評価のいちばん高い公開した店のそばに他社のまねっこダンジョンが1つできる（`G.spawnCopycat`、`s.copycats` 最大 `COPY_MAX`＝3。街と廃墟から90・ほかの物から70はなす。名前・もうけ・純資産・維持費は種と月で決まる）。買っていないまねっこは、まねた店の来る人×`COPY_STEAL`（0.88、重なっても `COPY_STEAL_MIN`＝0.7まで、`copyFactor`、月次と予想の両方）。社員と会社の小窓の「店舗」のページで「子会社にする」（`buyCopycat`、値段 `copyPrice`＝純資産 `assets`＋のれん `goodwill`（もうけ×`GOODWILL_MONTHS`＝8）。帳簿は投資の「子会社の買収」`subsidiary`、貸借対照表は「子会社株式（純資産＋のれん）」`subsidiaryValue`）。買った次の月から毎月 `subsidiaryMonth` が配当（もうけ×0.7〜1.3、「子会社からの配当」`dividend`）を入れ、のれんを `GOODWILL_AMORT`＝20か月で償却（「のれん償却」`goodwill`）。子会社は中を作れず、プレイヤーが動かすことはない。地図に灰色（他社）・金色（子会社）の洞くつ、店の詳細に `G.copyNoteText`。はじめてできると全画面の会話 `copycat`（ミルカがM&A・のれんを説明）。検証 `validCopycats`。`tests/sim_test.gd` の `copycat_checks`・`storage_test.gd`・`ui_test.gd` が確かめる。数は仮。
