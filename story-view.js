// 会話（立ち絵つき）：はじめの物語（プロローグ）と、秘書が案内するチュートリアル。
// 立ち絵は art フォルダの画像。なければ順に次の候補をためし、最後は仮の絵（SVG）を出す。
const SECRETARY_NAME = "ミルカ";
// 主人公はふだん「ヴェル」。魔王候補（称号4）からは本名「ヴェルゼ・クロウ」で呼ばれる
const LORD_NAME = "ヴェル", LORD_FULL_NAME = "ヴェルゼ・クロウ", LORD_FULL_RANK = 4;
function lordName() { return (state.lord?.rank || 0) >= LORD_FULL_RANK ? LORD_FULL_NAME : LORD_NAME; }
const SLIME_NAME = "ポヨン";

// 人物ごとの名前と、表情ごとの画像の候補（上から順にためす）
const CAST = {
  lord: { get name() { return lordName(); }, side: "left", faces: ["normal", "happy", "determined", "surprised", "troubled"] },
  secretary: { name: SECRETARY_NAME, side: "right", faces: ["normal", "smile", "explain", "worried", "surprised", "proud"] },
  slime: { name: SLIME_NAME, side: "right", faces: ["normal", "happy", "surprised"] },
  // ゲームの中で出会う人たち（右側に立つ）
  soul_merchant: { name: "魂の商人", side: "right", faces: ["normal"] },
  bank_officer: { name: "魔界銀行の係員", side: "right", faces: ["normal"] },
  hero_captain: { name: "討伐隊長", side: "right", faces: ["normal"] },
  regular_adventurer: { name: "常連の冒険者", side: "right", faces: ["normal"] },
};
// art フォルダにある立ち絵（ここにある名前は最初に読む。ない名前は候補を順にためす）。絵を足したら、ここにも足す
const ART_FILES = new Set([
  "lord_normal", "lord_happy", "lord_determined", "lord_surprised", "lord_troubled",
  "secretary_normal", "secretary_smile", "secretary_explain", "secretary_worried", "secretary_surprised", "secretary_proud",
  "soul_merchant_normal", "bank_officer_normal", "hero_captain_normal", "regular_adventurer",
].map((name) => `art/${name}.png`));
// 主人公は称号で姿が変わる（はぐれ魔族・ダンジョンの主 → 1、魔物の親分・魔将 → 2、魔王候補・魔王 → 3）
function lordStage() { const rank = state.lord?.rank || 0; return rank >= 4 ? 3 : rank >= 2 ? 2 : 1; }
function artCandidates(who, face) {
  const files = [];
  const add = (name) => { for (const ext of ["png", "webp", "jpg"]) files.push(`art/${name}.${ext}`); };
  if (who === "lord") {
    for (let stage = lordStage(); stage >= 1; stage--) { add(`lord${stage}_${face}`); if (face !== "normal") add(`lord${stage}_normal`); }
    add(`lord_${face}`); add("lord_normal"); add("lord");
  } else {
    add(`${who}_${face}`); if (face !== "normal") add(`${who}_normal`); add(who);
  }
  // あるとわかっている絵を先に（読めない候補を何度もためさない）
  const list = [...new Set(files)];
  return [...list.filter((f) => ART_FILES.has(f)), ...list.filter((f) => !ART_FILES.has(f))];
}
// 仮の立ち絵（画像がないとき）
const FALLBACK_ART = {
  lord: '<svg viewBox="0 0 200 300" class="artFallback"><path d="M58 92 L40 30 L86 78 Z M142 92 L160 30 L114 78 Z" fill="#5b3380"/><path d="M20 290 C14 170 52 84 100 84 C148 84 186 170 180 290 Z" fill="#7d4fa8"/><path d="M30 290 C40 220 60 190 100 190 C140 190 160 220 170 290 Z" fill="#3d1250"/><ellipse cx="78" cy="140" rx="14" ry="17" fill="#fff"/><ellipse cx="122" cy="140" rx="14" ry="17" fill="#fff"/><circle cx="80" cy="143" r="7" fill="#20142c"/><circle cx="120" cy="143" r="7" fill="#20142c"/><path d="M84 172 Q100 182 116 172" stroke="#20142c" stroke-width="5" fill="none" stroke-linecap="round"/><path d="M70 74 L78 50 L90 66 L100 42 L110 66 L122 50 L130 74 Z" fill="#ffd25a" stroke="#6b3a08" stroke-width="3"/></svg>',
  secretary: '<svg viewBox="0 0 200 300" class="artFallback"><path d="M40 150 C0 120 4 80 30 70 C34 100 48 118 70 128 Z M160 150 C200 120 196 80 170 70 C166 100 152 118 130 128 Z" fill="#3b2a52"/><path d="M70 74 L62 40 L86 66 Z M130 74 L138 40 L114 66 Z" fill="#b04a6e"/><circle cx="100" cy="118" r="52" fill="#e47fa0"/><path d="M50 290 C52 210 70 170 100 170 C130 170 148 210 150 290 Z" fill="#2f2346"/><path d="M84 176 L100 230 L116 176 Z" fill="#f4efe6"/><circle cx="80" cy="116" r="15" fill="#fff" stroke="#2a2030" stroke-width="4"/><circle cx="120" cy="116" r="15" fill="#fff" stroke="#2a2030" stroke-width="4"/><path d="M95 116 L105 116" stroke="#2a2030" stroke-width="4"/><circle cx="82" cy="118" r="6" fill="#2a2030"/><circle cx="118" cy="118" r="6" fill="#2a2030"/><path d="M88 146 Q100 154 112 146" stroke="#2a2030" stroke-width="4" fill="none" stroke-linecap="round"/><rect x="118" y="200" width="44" height="58" rx="4" fill="#d8b46a" stroke="#5a4420" stroke-width="3"/><rect x="126" y="212" width="28" height="4" fill="#5a4420"/><rect x="126" y="222" width="22" height="4" fill="#5a4420"/></svg>',
  slime: '<svg viewBox="0 0 200 300" class="artFallback"><path d="M16 290 C10 220 46 150 100 150 C154 150 190 220 184 290 Z" fill="#5fb7e8"/><path d="M40 250 C40 210 66 184 96 180" stroke="#c9ecff" stroke-width="10" fill="none" stroke-linecap="round" opacity=".7"/><ellipse cx="78" cy="226" rx="10" ry="14" fill="#14324a"/><ellipse cx="122" cy="226" rx="10" ry="14" fill="#14324a"/><path d="M88 258 Q100 266 112 258" stroke="#14324a" stroke-width="5" fill="none" stroke-linecap="round"/><path d="M70 156 L76 136 L88 150 L100 130 L112 150 L124 136 L130 156 Z" fill="#ffd25a" stroke="#6b3a08" stroke-width="3"/></svg>',
};
// 画像が読めなかったら次の候補へ。最後は仮の絵
function artFail(img) {
  const list = (img.dataset.next || "").split("|").filter(Boolean);
  if (list.length) { img.dataset.next = list.slice(1).join("|"); img.src = list[0]; return; }
  const holder = document.createElement("div");
  holder.className = img.className + " artFallbackBox";
  holder.innerHTML = FALLBACK_ART[img.dataset.who] || FALLBACK_ART.lord;
  img.replaceWith(holder);
}
function portraitHTML(who, face, klass) {
  const list = artCandidates(who, face);
  return `<img class="${klass}" data-who="${who}" src="${list[0]}" data-next="${list.slice(1).join("|")}" onerror="artFail(this)" alt="${CAST[who].name}" draggable="false">`;
}

// はじめの物語。who がないのはナレーション
const PROLOGUE_SCRIPT = [
  { text: "魔王が討たれて90年余りが過ぎた。" },
  { text: "世界からは闇が消え、人々は平和を<ruby>謳歌<rt>おうか</rt></ruby>していた。" },
  { text: "けれど平和が長すぎて、人々は刺激のない毎日に、少しずつ退屈しはじめている。" },
  { who: "lord", face: "troubled", text: "……はらへった。魂がほしい。でも、おれはまだ弱い、ただの魔族だ。" },
  { who: "secretary", face: "surprised", text: "あっ、そこの魔族さん！ もしかして、おなかがすいてますか？" },
  { who: "lord", face: "surprised", text: `……なんだ、おまえは。おれは${LORD_NAME}。ただの はぐれ魔族だぞ。` },
  { who: "secretary", face: "smile", text: `わたしは${SECRETARY_NAME}。わたしも弱い魔族で、戦いはからっきしです。でも、計算と帳簿なら だれにも負けません！` },
  { who: "secretary", face: "worried", text: "ずっと考えていた作戦があるんです。でも、わたし一人では始められなくて……。" },
  { who: "secretary", face: "explain", text: "この世界の魔族や魔物は、人間の魂を取り込んで強くなります。でも、道ばたでおそうのは古いやり方です。" },
  { who: "secretary", face: "proud", text: "これからは「ダンジョン経営」の時代！ 人間のほうから来てもらうんです。" },
  { who: "lord", face: "happy", text: "人間が自分から来るのか！ それはいい。" },
  { who: "secretary", face: "explain", text: "ただし、倒しすぎはダメ。こわがって、だれも来なくなります。帰しすぎても魂は集まりません。" },
  { who: "secretary", face: "smile", text: "「活かさず殺さず」。楽しませて、口コミで客を呼ぶのがコツです！" },
  { who: "secretary", face: "explain", text: "集めた魂は「売る」とお金に、「取り込む」とあなたの魔力になります。魔力が大きくなると、強い仲間も来てくれますよ。" },
  { who: "secretary", face: "explain", text: `${LORD_NAME}さんは魔物たちをまとめる「社長」、わたしはお金と計画の「秘書」。二人で組みませんか？` },
  { who: "lord", face: "surprised", text: "……なんで、おれなんだ？ 弱い はぐれ魔族なら、ほかにもいくらでもいるだろう。" },
  { who: "secretary", face: "worried", text: "それは……まだ、ひみつです。" },
  { text: `${SECRETARY_NAME}は一瞬だけ、${LORD_NAME}の胸のあたりを じっと見つめた。` },
  { who: "secretary", face: "smile", text: "でも、まちがっていない自信はあります。わたし、計算はまちがえませんから！" },
  { who: "lord", face: "troubled", text: "……ふん。まだ、おまえを信用したわけじゃない。" },
  { who: "lord", face: "determined", text: "だが、はらがへっているのは本当だ。ためしに、その作戦にのってやる。うまくいかなかったら、そこまでだぞ。" },
  { who: "secretary", face: "proud", text: `はい、${LORD_NAME}さま！ まずは一つ、ダンジョンを成功させてみせます！` },
];
let prologueLine = 0;

// 全画面の会話（はじまりの物語・物語の場面）。背景はタイトルと同じ夜の風景
// act は押したときの属性：プロローグは data-experience、物語の場面は data-talk
const PROLOGUE_ACT = { attr: "data-experience", next: "prologueNext", back: "prologueBack", done: "prologueDone", doneLabel: "ダンジョン経営をはじめる" };
function storyStageHTML(script, index, act = PROLOGUE_ACT, chapter = "") {
  const line = script[index], total = script.length, speaker = line.who ? CAST[line.who] : null;
  const seen = script.slice(0, index + 1);
  const last = (who) => [...seen].reverse().find((l) => l.who === who);
  // 左と右に、それぞれいちばん最後に話した人が立つ（右は秘書や、ゲームで出会う人たち）
  const lastOnSide = (side) => [...seen].reverse().find((l) => l.who && CAST[l.who].side === side)?.who;
  const actors = ["left", "right"].map(lastOnSide).filter(Boolean).map((who) => {
    const face = last(who).face || "normal";
    return `<div class="storyActor side-${CAST[who].side} ${line.who === who ? "speaking" : "listening"}">${portraitHTML(who, face, "storyArt")}</div>`;
  }).join("");
  const end = index === total - 1;
  return `<div class="storyStage">${titleSceneSVG()}<div class="storyShade"></div><div class="storyActors">${actors}</div>
    ${chapter ? `<p class="storyChapter">${chapter}</p>` : ""}
    <button class="storySkip" ${act.attr}="${act.done}">スキップ</button>
    <div class="storyBox ${speaker ? "" : "narration"}" ${act.attr}="${end ? act.done : act.next}">
      ${speaker ? `<b class="storyName side-${speaker.side}">${speaker.name}</b>` : ""}
      <p>${line.text}</p>
      <div class="storyNav"><span class="storyCount">${index + 1} / ${total}</span>${index ? `<button ${act.attr}="${act.back}">もどる</button>` : ""}<button class="storyNext" ${act.attr}="${end ? act.done : act.next}">${end ? act.doneLabel : "つぎへ ▶"}</button></div>
    </div></div>`;
}
// 会話を1つ進めるとき、背景と人物を作り直さず、絵と文字だけを差しかえる（画面がゆれないように）
function showStage(container, html) {
  const now = container.querySelector(":scope > .storyStage");
  if (!now) { container.innerHTML = html; return; }
  const box = document.createElement("div");
  box.innerHTML = html;
  const next = box.querySelector(".storyStage");
  ["storyChapter", "storySkip", "storyBox"].forEach((klass) => {
    const a = now.querySelector(`:scope > .${klass}`), b = next.querySelector(`:scope > .${klass}`);
    if (a && b) a.replaceWith(b); else if (a) a.remove(); else if (b) now.appendChild(b);
  });
  const actors = now.querySelector(".storyActors"), wanted = [...next.querySelectorAll(".storyActor")];
  ["left", "right"].forEach((side) => {
    const a = actors.querySelector(`.side-${side}`), b = wanted.find((el) => el.classList.contains(`side-${side}`));
    if (!b) { if (a) a.remove(); return; }
    if (!a) { actors.appendChild(b); return; }
    a.className = b.className;
    const ia = a.querySelector("img"), ib = b.querySelector("img");
    if (ia && ib && ia.dataset.who === ib.dataset.who && ia.getAttribute("src") === ib.getAttribute("src")) return;
    a.replaceChildren(...b.childNodes);
  });
}
function prologueHTML() {
  return storyStageHTML(PROLOGUE_SCRIPT, prologueLine);
}

// チュートリアルの会話。上から順に、条件がそろって まだ見ていないものを1つ出す（見たら state.talksSeen に残す）
function readyToOpen(d) { return !d.opened && typeof openChecklist === "function" && openChecklist(d).every((c) => c.ok); }
const TALKS = [
  { id: "build", when: (s) => !s.dungeons.length, lines: [
    { who: "secretary", face: "explain", text: `${LORD_NAME}さま、まずはダンジョンを作りましょう！ 下の「建設」を押してください。` },
    { who: "secretary", face: "smile", text: "① 作り方 → ② 大きさ → ③ 地図で場所、の順にえらびます。はじめは安い「穴を掘る」か「廃墟を使う」がおすすめです。" },
  ] },
  { id: "built", when: (s) => s.dungeons.length > 0, lines: [
    { who: "secretary", face: "proud", text: `やりましたね、${LORD_NAME}さま！ ダンジョンができました！ でも中はまだ真っ黒です。` },
    { who: "secretary", face: "explain", text: "入口からボスの部屋と宝箱まで、道を掘りましょう。はじめは「一本道のおてほん」を置くと楽ですよ。" },
    { who: "slime", face: "normal", text: `ぷるぷる……ボスの${SLIME_NAME}です。がんばって守ります……。` },
    { who: "lord", face: "happy", text: "たのんだぞ、ポヨン。" },
  ] },
  { id: "rooms", when: (s) => s.dungeons.some((d) => CompanyCore.roomStats(d).ok), lines: [
    { who: "secretary", face: "smile", text: "道がつながりました！ 次は魔物と宝箱です。" },
    { who: "secretary", face: "explain", text: "ダンジョンをえらんで、魔物を置き、宝箱に宝を入れましょう。宝が入っていないと、冒険者は来てくれません。" },
    { who: "secretary", face: "smile", text: "ひとつ、ひみつのコツを。ボスの部屋の手前に「回復の泉」を置くと、ダンジョンの評価がぐんと上がりますよ。置いたら「さっきの形とくらべると」で、よくなったか見てくださいね。" },
  ] },
  { id: "open", when: (s) => s.dungeons.some(readyToOpen), lines: [
    { who: "secretary", face: "proud", text: "準備ができました！ 「公開する」を押すと、来月から冒険者がやって来ます。" },
    { who: "secretary", face: "explain", text: "公開したら、右上の「１か月進める」で時間を進めましょう。" },
  ] },
  // はじめての成功：ここでヴェルがミルカを信じ、はじめて名前で呼ぶ（全画面の場面）
  { id: "firstGuests", scene: "第1話　はじめての成功", when: (s) => s.turn > 1 && s.dungeons.some((d) => d.opened && d.last.visitors > 0), lines: [
    { text: "はじめてのダンジョンに、人間の冒険者たちがやって来た。" },
    { who: "regular_adventurer", face: "normal", text: "ふう、楽しかった！ このダンジョンのこと、手帳に書いておこう。友だちにも教えてあげよう！" },
    { who: "secretary", face: "proud", text: `${LORD_NAME}さま、見ましたか！ 冒険者が来てくれました。作戦、成功です！` },
    { who: "lord", face: "surprised", text: "……本当に、人間のほうから来た。" },
    { who: "lord", face: "happy", text: "帰っていく人間たち、楽しそうな顔をしていたな。" },
    { who: "secretary", face: "smile", text: "「活かさず殺さず」です。楽しんだ冒険者は うわさを広めて、また仲間をつれて来てくれます。" },
    { who: "lord", face: "troubled", text: "……正直に言う。半分は、うそっぱちだと思っていた。" },
    { who: "lord", face: "determined", text: `だが、おまえの計算は本物だ。これからも たのむぞ、${SECRETARY_NAME}。` },
    { who: "secretary", face: "surprised", text: "……！ いま、はじめて名前で呼んでくれましたね。" },
    { who: "secretary", face: "proud", text: `はい！ どこまでもお供します、${LORD_NAME}さま！` },
    { text: "こうして、はぐれ魔族と計算好きの秘書の、ダンジョン経営がはじまった。" },
    { who: "secretary", face: "explain", text: "倒れた冒険者は魂に、生きて帰った冒険者は落とし物を残します。魂は「魂の両替所」で売ってお金にするか、取り込んで魔力にしましょう。" },
  ] },
  // 魂がたまったら、魂の商人があいさつに来る
  { id: "merchant", when: (s) => s.talksSeen.includes("firstGuests") && s.soulLots.some((lot) => lot.count > 0), lines: [
    { who: "soul_merchant", face: "normal", text: "ひっひっひ……。魂を手に入れたようじゃな。わしは魂の商人。「魂の両替所」で買い取っておるよ。" },
    { who: "soul_merchant", face: "normal", text: "ねだんは月ごとに変わる。銀・金・虹の魂は、高く買うぞい。" },
    { who: "secretary", face: "explain", text: `値段の高い月をねらって売るのがコツです。売らずに取り込めば、${LORD_NAME}さまの魔力になりますよ。` },
    { who: "lord", face: "determined", text: "売るか、取り込むか……。よく考えて決めよう。" },
  ] },
  // 討伐隊がせめてきたとき
  { id: "raid", when: (s) => s.dungeons.some((d) => d.last.raidLoss > 0), lines: [
    { who: "hero_captain", face: "normal", text: "魔物のすみかはここか！ 人々をおびやかすダンジョンは、討伐隊がゆるさん！" },
    { who: "lord", face: "surprised", text: "くっ……人間の討伐隊か！" },
    { who: "secretary", face: "worried", text: "冒険者を倒しすぎると、街に目をつけられて討伐隊が来ます。ボスがけがをすると、しばらくお休みです……。" },
    { who: "secretary", face: "explain", text: "「活かさず殺さず」を思い出してください。倒しすぎず、満足して帰ってもらうのが いちばんです。" },
  ] },
  // はじめて「あと払い」になったとき
  { id: "bank", when: (s) => s.debt > 0, lines: [
    { who: "bank_officer", face: "normal", text: "魔界銀行です。お支払いが足りなかったので、今月は「あと払い」にしておきました。" },
    { who: "bank_officer", face: "normal", text: "あと払いが40魔貨になると、経営破綻です。お気をつけて。" },
    { who: "lord", face: "troubled", text: "……借金か。いやな響きだ。" },
    { who: "secretary", face: "worried", text: "魂を売るか、落とし物のお金で返しましょう。お金が入ると、先にあと払いへ回ります。" },
  ] },
  // 少し慣れたら、しかけを教える
  { id: "tricks", when: (s) => s.turn >= 3 && s.talksSeen.includes("firstGuests") && s.dungeons.some((d) => d.opened), lines: [
    { who: "secretary", face: "explain", text: `${LORD_NAME}さま、ダンジョンには「しかけ」も作れます。` },
    { who: "secretary", face: "smile", text: "隠し扉の奥に宝をかくすと、探検ずきが大よろこび。鍵の扉の先にボスを置けば、冒険者は鍵をさがして歩き回ります。" },
    { who: "secretary", face: "worried", text: "落とし穴は入口まで もどしてしまうので、置きすぎるとストレスで帰っちゃいます。見張りの魔物は、まわりを見回って戦ってくれますよ。" },
    { who: "lord", face: "determined", text: "なるほど。冒険者の歩き方を、こちらで決められるわけだな。" },
  ] },
];
let talkLine = 0;
function pendingTalk() {
  if (!state.introSeen || state.outcome) return null;
  return TALKS.find((t) => !state.talksSeen.includes(t.id) && t.when(state)) || null;
}
function talkBlocked() {
  if (typeof document === "undefined") return true;
  if (typeof titleOpen !== "undefined" && titleOpen) return true;
  return ["experienceModal", "companyModal", "companyAdmin", "roomsModal", "patrolModal"].some((id) => { const el = document.getElementById(id); return el && !el.hidden; }) || Boolean(state.settlement || state.build.armed);
}
function renderTalk() {
  if (typeof document === "undefined") return;
  let layer = document.getElementById("talkLayer");
  const talk = talkBlocked() ? null : pendingTalk();
  if (!talk) { if (layer) layer.hidden = true; return; }
  if (!layer) {
    layer = document.createElement("div");
    layer.id = "talkLayer";
    layer.className = "talkLayer";
    document.body.appendChild(layer);
    layer.addEventListener("click", (e) => {
      const current = pendingTalk();
      if (!current) return;
      const act = e.target.closest("[data-talk]")?.dataset.talk;
      if (!act) return;
      if (act === "back") { talkLine = Math.max(0, talkLine - 1); renderTalk(); return; }
      if (act === "skip" || talkLine >= current.lines.length - 1) { state.talksSeen.push(current.id); talkLine = 0; layer.hidden = true; render(); return; }
      talkLine++; renderTalk();
    });
  }
  if (layer.dataset.talk !== talk.id) { layer.dataset.talk = talk.id; talkLine = 0; }
  layer.hidden = false;
  layer.classList.toggle("talkScene", Boolean(talk.scene));
  if (talk.scene) {
    showStage(layer, storyStageHTML(talk.lines, Math.min(talkLine, talk.lines.length - 1), { attr: "data-talk", next: "next", back: "back", done: "skip", doneLabel: "経営をつづける" }, talk.scene));
    return;
  }
  const line = talk.lines[Math.min(talkLine, talk.lines.length - 1)], speaker = CAST[line.who];
  layer.innerHTML = `<div class="talkPanel side-${speaker.side}${talkLine ? "" : " enter"}" data-talk="next"><div class="talkActor">${portraitHTML(line.who, line.face, "talkArt")}</div>
    <div class="talkText"><b>${speaker.name}</b><p>${line.text}</p><div class="talkNav"><button data-talk="skip" class="talkSkip">とじる</button><button data-talk="next" class="talkNext">${talkLine >= talk.lines.length - 1 ? "わかった" : "つぎへ ▶"}</button></div></div></div>`;
}
