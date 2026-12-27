// 会話（立ち絵つき）：はじめの物語（プロローグ）と、秘書が案内するチュートリアル。
// 立ち絵は art フォルダの画像。なければ順に次の候補をためし、最後は仮の絵（SVG）を出す。
const SECRETARY_NAME = "ミルカ";
// 主人公はふだん「ヴェル」。魔王候補（称号4）からは本名「ヴェルゼ・クロウ」で呼ばれる
const LORD_NAME = "ヴェル", LORD_FULL_NAME = "ヴェルゼ・クロウ", LORD_FULL_RANK = 4;
function lordName() { return (state.lord?.rank || 0) >= LORD_FULL_RANK ? LORD_FULL_NAME : LORD_NAME; }
const SLIME_NAME = "ポヨン";

// 人物ごとの名前と、表情ごとの画像の候補（上から順にためす）
// bust：案内の小さな枠に胸から上を出すときの、顔の横の位置と頭のてっぺん（絵の幅・高さに対する割合）。絵を差しかえたら合わせる
const CAST = {
  lord: { get name() { return lordName(); }, side: "left", faces: ["normal", "happy", "determined", "surprised", "troubled"], bust: [0.54, 0.03] },
  secretary: { name: SECRETARY_NAME, side: "right", faces: ["normal", "smile", "explain", "worried", "surprised", "proud"], bust: [0.40, 0.055] },
  slime: { name: SLIME_NAME, side: "right", faces: ["normal", "happy", "surprised", "troubled"] },
  // ゲームの中で出会う人たち（右側に立つ）
  soul_merchant: { name: "両替商", side: "right", faces: ["normal"], bust: [0.49, 0.2] },
  bank_officer: { name: "リブラ", side: "right", faces: ["normal"], bust: [0.45, 0.075] },
  hero_captain: { name: "討伐隊長", side: "right", faces: ["normal"], bust: [0.43, 0.06] },
  regular_adventurer: { name: "常連の冒険者", side: "right", faces: ["normal"], bust: [0.45, 0.06] },
  // 正体をかくした声（台本の「？？？：」）。名前の札は「？？？」で、立ち絵は出さない（その側に立っていた人も消える）。
  //   「誰だ！？」のあとで本当の名前（ミルカ：）にすると、そこで姿が現れる
  rookie: { name: "新米の冒険者", side: "right", faces: ["normal"] },
  sister: { name: "新米の妹", side: "right", faces: ["normal"] },
  guest: { name: "冒険者", side: "left", faces: ["normal"], hidden: true },
  unknown: { name: "？？？", side: "right", faces: ["normal"], hidden: true },
  // ゾルガ・サキュバス・ハーピーは顔が右向きなので左、魔女は左向きなので右に置く
  zolga: { name: "ゾルガ", side: "left", faces: ["normal", "laugh", "angry", "surprised", "troubled"], bust: [0.5, 0.04] },
  succubus: { name: "サキュバス", side: "left", faces: ["normal"], bust: [0.5, 0.05] },
  harpy: { name: "ハーピー", side: "left", faces: ["normal"], bust: [0.5, 0.05] },
  goblin: { name: "ゴブリン", side: "left", faces: ["normal", "happy", "surprised", "troubled"], bust: [0.5, 0.13] },
  witch: { name: "魔女", side: "right", faces: ["normal", "happy", "surprised", "troubled"], bust: [0.45, 0.05] },
  // 人物表の社員（ゲームでは証明写真が出る）
  zerii: { name: "ゼリィ", side: "right", faces: ["normal"] },
  kiki: { name: "キキ", side: "right", faces: ["normal"] },
  nokojii: { name: "ノコじい", side: "right", faces: ["normal"] },
  haneko: { name: "ハネコ", side: "right", faces: ["normal"] },
  ruga: { name: "ルガ", side: "right", faces: ["normal"] },
  akane: { name: "アカネ", side: "right", faces: ["normal"] },
  // 立ち絵のある社員（art＝絵のファイルの頭の名前）
  pikku: { name: "ピック", side: "right", faces: ["normal"], art: "imp", bust: [0.4, 0.02] },
  sora: { name: "ソラ", side: "right", faces: ["normal"], art: "harpy", bust: [0.5, 0.04] },
  gantsu: { name: "ガンツ", side: "right", faces: ["normal"], art: "dwarf", bust: [0.4, 0.04] },
  garo: { name: "ガロ", side: "right", faces: ["normal"], art: "werewolf", bust: [0.33, 0.01] },
  garan: { name: "ガラン", side: "right", faces: ["normal"], art: "oni", bust: [0.38, 0.02] },
  silva: { name: "シルヴァ", side: "right", faces: ["normal"], art: "darkelf", bust: [0.46, 0.03] },
  bull: { name: "ブル", side: "right", faces: ["normal"], art: "minotaur", bust: [0.38, 0.0] },
  rore: { name: "ローレ", side: "right", faces: ["normal"], art: "siren", bust: [0.43, 0.02] },
  nero: { name: "ネロ", side: "right", faces: ["normal"], art: "shiryo", bust: [0.55, 0.03] },
  vlad: { name: "ヴラド", side: "right", faces: ["normal"], art: "vampire", bust: [0.45, 0.03] },
  lilim: { name: "リリム", side: "right", faces: ["normal"], art: "succubus", bust: [0.42, 0.05] },
  bald: { name: "バルド", side: "right", faces: ["normal"], art: "ghostknight", bust: [0.5, 0.01] },
  nox: { name: "ノクス", side: "right", faces: ["normal"], art: "lich", bust: [0.53, 0.04] },
  valg: { name: "ヴァルグ", side: "right", faces: ["normal"], art: "dragon", bust: [0.33, 0.02] },
  iwao: { name: "イワオ", side: "right", faces: ["normal"], art: "golem", bust: [0.42, 0.02] },
  mike: { name: "ミケ", side: "right", faces: ["normal"], art: "catsith", bust: [0.36, 0.0] },
  dongo: { name: "ドンゴ", side: "right", faces: ["normal"], art: "orc", bust: [0.42, 0.01] },
  toto: { name: "トト", side: "right", faces: ["normal"], art: "mummy", bust: [0.42, 0.01] },
  yomi: { name: "ヨミ", side: "right", faces: ["normal"], art: "necromancer", bust: [0.42, 0.01] },
  koyuki: { name: "コユキ", side: "right", faces: ["normal"], art: "yukionna", bust: [0.44, 0.08] },
};
// art フォルダにある立ち絵（ここにある名前は最初に読む。ない名前は候補を順にためす）。絵を足したら、ここにも足す
const ART_FILES = new Set([
  "lord_normal", "lord_happy", "lord_determined", "lord_surprised", "lord_troubled",
  "secretary_normal", "secretary_smile", "secretary_explain", "secretary_worried", "secretary_surprised", "secretary_proud",
  "soul_merchant_normal", "bank_officer_normal", "hero_captain_normal", "regular_adventurer",
  "goblin_happy", "goblin_surprised", "goblin_troubled", "witch_happy", "witch_surprised", "witch_troubled", "lord2_normal", "lord2_happy", "lord2_determined", "lord2_surprised", "lord2_troubled", "lord3_normal", "lord3_happy", "lord3_determined", "lord3_surprised", "lord3_troubled", "bg_night", "bg_throne", "bg_dungeon_open", "bg_backyard", "cg_meet", "cg_first_guest", "cg_zolga", "cg_heir", "cg_maou",
  "bg_forest", "bg_cave", "bg_ruins", "bg_town", "bg_office",
  "zolga_normal", "zolga_laugh", "zolga_angry", "zolga_surprised", "zolga_troubled",
  "succubus_normal", "harpy_normal", "witch_normal",
  "slime_normal", "slime_happy", "slime_surprised", "slime_troubled", "rookie_normal", "sister_normal", "imp_normal", "dwarf_normal", "werewolf_normal", "darkelf_normal", "minotaur_normal", "siren_normal", "vampire_normal", "ghostknight_normal", "lich_normal", "golem_normal", "catsith_normal", "orc_normal", "mummy_normal", "necromancer_normal", "yukionna_normal",
  "cg_castle", "cg_exit_light", "cg_night_ledger", "cg_zorutaro", "cg_poyon_pat", "bg_manor", "bg_inn",
  "goblin_normal", "oni_normal", "shiryo_normal", "dragon_normal",
  "face_slime", "face_goblin", "face_oni", "face_shiryo", "face_dragon",
].map((name) => `art/${name}.png`));
// 会話の背景（台本の「背景：森」）。「夜」はタイトルと同じ夜の風景
const BACKGROUNDS = { "森": "forest", "洞くつ": "cave", "廃墟": "ruins", "街": "town", "事務所": "office", "夜": "night", "玉座の間": "throne", "にぎやかな店": "dungeon_open", "ひかえ室": "backyard", "出会いの絵": "cg_meet", "はじめての客の絵": "cg_first_guest", "ゾルガの絵": "cg_zolga", "コインの絵": "cg_heir", "魔王誕生の絵": "cg_maou", "魔王城の絵": "cg_castle", "出口の明かりの絵": "cg_exit_light", "夜の帳簿の絵": "cg_night_ledger", "ゾルタロウの絵": "cg_zorutaro", "なでる手の絵": "cg_poyon_pat", "屋敷": "manor", "宿": "inn" };
// 主人公は称号で姿が変わる（はぐれ魔族・ダンジョンの主 → 1、魔物の親分・魔将 → 2、魔王候補・魔王 → 3）
function lordStage() { const rank = state.lord?.rank || 0; return rank >= 4 ? 3 : rank >= 2 ? 2 : 1; }
function artCandidates(who, face) {
  const files = [];
  const add = (name) => { for (const ext of ["png", "webp", "jpg"]) files.push(`art/${name}.${ext}`); };
  if (who === "lord") {
    for (let stage = lordStage(); stage >= 1; stage--) { add(`lord${stage}_${face}`); if (face !== "normal") add(`lord${stage}_normal`); }
    add(`lord_${face}`); add("lord_normal"); add("lord");
  } else {
    const art = CAST[who]?.art || who;
    add(`${art}_${face}`); if (face !== "normal") add(`${art}_normal`); add(art);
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

// 台本（story-text.js の STORY_TEXT）を読む。まちがった行は飛ばして STORY_ERRORS に残す（ゲームは止めない）
const FACE_WORDS = { "ふつう": ["normal"], "えがお": ["happy", "smile"], "けつい": ["determined"], "おどろき": ["surprised"], "こまり": ["troubled"], "せつめい": ["explain"], "しんぱい": ["worried"], "とくい": ["proud"], "わらい": ["laugh"], "いかり": ["angry"] };
// 表情のあとに書ける動き（ゲームだけで動く。試し見では止まったまま）
const MOVE_WORDS = { "はねる": "hop", "ふるえる": "shake", "しずむ": "sink" };
const STORY_ERRORS = [];
function storyRuby(text) {
  return text.replace(/｜([^｜《》]+)《([^》]+)》/g, "<ruby>$1<rt>$2</rt></ruby>").replace(/([一-龠々〆ヵヶ]+)《([^》]+)》/g, "<ruby>$1<rt>$2</rt></ruby>");
}
function parseStory(source, errors = STORY_ERRORS) {
  const scenes = {}, speakers = {};
  for (const [who, c] of Object.entries(CAST)) speakers[who === "lord" ? LORD_NAME : c.name] = who;
  speakers["???"] = "unknown";
  let current = null;
  source.split(/\r?\n/).forEach((raw, i) => {
    const line = raw.trim(), at = `台本 ${i + 1}行目`;
    if (!line || line.startsWith("※") || line.startsWith("//")) return;
    if (/^[＃#]/.test(line)) {
      const m = line.slice(1).trim().match(/^([A-Za-z]\w*)[\s　]*(.*)$/);
      if (!m) { errors.push(`${at}：＃のあとに場面の名前（英字）がありません`); current = null; return; }
      const scene = { title: m[2].split("※")[0].trim(), lines: [], bg: "" };
      if (scenes[m[1]]) errors.push(`${at}：場面「${m[1]}」が2回あります（あとの方は使いません）`); else scenes[m[1]] = scene;
      current = scene;
      return;
    }
    if (!current) { errors.push(`${at}：＃の行より前に せりふがあります`); return; }
    const bg = line.match(/^背景[\s　]*[：:](.+)$/);
    if (bg) {
      const word = bg[1].trim();
      if (!(word in BACKGROUNDS)) { errors.push(`${at}：背景「${word}」はありません（${Object.keys(BACKGROUNDS).join("・")}）`); return; }
      current.bg = BACKGROUNDS[word];
      return;
    }
    const m = line.match(/^([^：:（(]+)(?:[（(]([^）)]*)[）)])?[：:](.+)$/);
    if (!m) { errors.push(`${at}：「名前：せりふ」の形になっていません`); return; }
    const name = m[1].trim(), marks = (m[2] || "").split("・").map((w) => w.trim()).filter(Boolean), faceWord = marks.filter((w) => !MOVE_WORDS[w]).pop() || "ふつう", move = marks.find((w) => MOVE_WORDS[w]), text = storyRuby(m[3].trim()).replace(/／/g, "\n");
    if (name === "ナレーション") { current.lines.push({ text, bg: current.bg }); return; }
    const who = speakers[name];
    if (!who) { errors.push(`${at}：「${name}」という人はいません（${Object.keys(speakers).join("・")}・ナレーション）`); return; }
    const face = (FACE_WORDS[faceWord] || []).find((f) => CAST[who].faces.includes(f));
    if (!face) { errors.push(`${at}：${name}に「${faceWord}」の表情はありません`); return; }
    current.lines.push({ who, face, text, bg: current.bg, ...(move ? { move: MOVE_WORDS[move] } : {}) });
  });
  return scenes;
}
const STORY = parseStory(typeof STORY_TEXT === "string" ? STORY_TEXT : "");
// 場面のせりふ。台本にない・空っぽなら、止まらないように1行だけ出す
function storyLines(id) {
  const scene = STORY[id];
  if (scene && scene.lines.length) return scene.lines;
  if (!STORY_ERRORS.some((e) => e.includes(`「${id}」`))) STORY_ERRORS.push(`場面「${id}」が台本にありません`);
  return [{ text: "……" }];
}
// はじめの物語（台本の prologue）。who がないのはナレーション
const PROLOGUE_SCRIPT = storyLines("prologue");
let prologueLine = 0;

// 全画面の会話（はじまりの物語・物語の場面）。背景は台本の「背景：」（書かなければタイトルと同じ夜の風景）
// act は押したときの属性：プロローグは data-experience、物語の場面は data-talk
const PROLOGUE_ACT = { attr: "data-experience", next: "prologueNext", back: "prologueBack", done: "prologueDone", doneLabel: "ダンジョン経営をはじめる" };
function storyStageHTML(script, index, act = PROLOGUE_ACT, chapter = "") {
  const line = script[index], total = script.length, speaker = line.who ? CAST[line.who] : null;
  const seen = script.slice(0, index + 1);
  const last = (who) => [...seen].reverse().find((l) => l.who === who);
  // 左と右に、それぞれいちばん最後に話した人が立つ（右は秘書や、ゲームで出会う人たち）
  const lastOnSide = (side) => [...seen].reverse().find((l) => l.who && CAST[l.who].side === side)?.who;
  const actors = ["left", "right"].map(lastOnSide).filter((who) => who && !CAST[who].hidden).map((who) => {
    const face = last(who).face || "normal";
    return `<div class="storyActor side-${CAST[who].side} ${line.who === who ? "speaking" : "listening"}">${portraitHTML(who, face, "storyArt")}</div>`;
  }).join("");
  const end = index === total - 1;
  return `<div class="storyStage">${storyBgHTML(line.bg)}<div class="storyShade"></div><div class="storyActors">${actors}</div>
    ${chapter ? `<p class="storyChapter">${chapter}</p>` : ""}
    <button class="storySkip" ${act.attr}="${act.done}">スキップ</button>
    <div class="storyBox ${speaker ? "" : "narration"}" ${act.attr}="${end ? act.done : act.next}">
      ${speaker ? `<b class="storyName side-${speaker.side}">${speaker.name}</b>` : ""}
      <p class="fadeText">${fadeTextHTML(line.text)}</p>
      <div class="storyNav"><span class="storyCount">${index + 1} / ${total}</span><button class="storyBack" ${index ? `${act.attr}="${act.back}"` : 'disabled aria-hidden="true"'}>もどる</button><button class="storyNext" ${act.attr}="${end ? act.done : act.next}">${end ? act.doneLabel : "つぎへ"}</button></div>
    </div></div>`;
}
// せりふを1文字ずつフェードで出す。ふりがな（ruby）はまとまりで1文字あつかい
// 出している途中に押すと、まず全部を出す（すぐ次へ進まない）
const FADE_STEP = 35, FADE_TIME = 280;
let fadeUntil = 0;
// 文字の種類（文節で改行するため）：ひらがな・カタカナ・漢字・開きかっこ・閉じかっこと句読点・空白・そのほか
function charKind(p) {
  if (p.startsWith("<ruby")) return "kanji";
  if (/^[ぁ-ゖゝゞ]$/.test(p)) return "hira";
  if (/^[ァ-ヺー]$/.test(p)) return "kata";
  if (/^[一-龠々〆ヵヶ]$/.test(p)) return "kanji";
  if (/^[「『（(［【〈]$/.test(p)) return "open";
  if (/^[」』）)］】〉]$/.test(p)) return "bracket";
  if (/^[、。，．！？!?…‥・：:]$/.test(p)) return "close";
  if (/^[\s　]$/.test(p)) return "space";
  return "other";
}
// 文節の切れ目：句読点・閉じかっこ・空白のあと、ひらがなから漢字・カタカナ・数字・かっこに変わる所、かっこの前
function phraseBreak(prev, cur) {
  if (cur === "close" || cur === "bracket" || cur === "space") return false;
  // 「建設」を のように、閉じかっこのすぐあとの助詞はつなげる
  if (prev === "bracket") return cur !== "hira";
  if (prev === "close" || prev === "space") return true;
  if (cur === "open") return true;
  return prev === "hira" && cur !== "hira";
}
// 文節ごとに折り返さない<span class="ph">でまとめる（行のはしで言葉がちぎれないように）
function fadeTextHTML(html) {
  let i = 0, prev = "", group = "";
  const parts = String(html).match(/<ruby>[\s\S]*?<\/ruby>|<[^>]+>|&[^;\s]+;|[\s\S]/g) || [];
  let out = "";
  const flush = () => { if (group) out += `<span class="ph">${group}</span>`; group = ""; };
  for (const p of parts) {
    if (p.startsWith("<") && !p.startsWith("<ruby")) { flush(); out += p; prev = ""; continue; }
    if (p === "\n") { flush(); out += "<br>"; prev = ""; continue; }
    const kind = charKind(p);
    if (prev && phraseBreak(prev, kind)) flush();
    // ルビは ruby 自身をフェードさせる（span で包むと、ふりがなだけ先に出てしまう）
    group += p.startsWith("<ruby") ? p.replace("<ruby>", `<ruby class="fadeChar" style="--i:${i++}">`) : `<span class="fadeChar" style="--i:${i++}">${p}</span>`;
    prev = kind;
  }
  flush();
  const still = typeof matchMedia === "function" && matchMedia("(prefers-reduced-motion: reduce)").matches;
  fadeUntil = still || typeof performance === "undefined" ? 0 : performance.now() + i * FADE_STEP + FADE_TIME;
  return out;
}
function finishFade() {
  if (typeof document === "undefined") return false;
  if (!fadeUntil || performance.now() >= fadeUntil) { fadeUntil = 0; return false; }
  document.querySelectorAll(".fadeText").forEach((p) => p.classList.add("fadeDone"));
  fadeUntil = 0;
  return true;
}
if (typeof document !== "undefined") {
  document.addEventListener("click", (e) => {
    if (!e.target.closest(".storyBox, .talkPanel") || e.target.closest(".storySkip, .talkSkip, .storyBack")) return;
    if (finishFade()) { e.preventDefault(); e.stopImmediatePropagation(); }
  }, true);
}
// 背景の絵（ないときや「夜」はタイトルと同じ夜の風景）
function storyBgHTML(bg) {
  return `<div class="storyBg" data-bg="${bg || ""}">${bg ? `<img class="storyBgArt" src="art/${bg.startsWith("cg_") ? bg : "bg_" + bg}.png" alt="" draggable="false" onerror="this.replaceWith(document.createRange().createContextualFragment(titleSceneSVG()))">` : titleSceneSVG()}</div>`;
}
// 会話を1つ進めるとき、背景と人物を作り直さず、絵と文字だけを差しかえる（画面がゆれないように）
function showStage(container, html) {
  const now = container.querySelector(":scope > .storyStage");
  if (!now) { container.innerHTML = html; return; }
  const box = document.createElement("div");
  box.innerHTML = html;
  const next = box.querySelector(".storyStage");
  const bgNow = now.querySelector(":scope > .storyBg"), bgNext = next.querySelector(":scope > .storyBg");
  if (bgNow && bgNext && bgNow.dataset.bg !== bgNext.dataset.bg) bgNow.replaceWith(bgNext);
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
// 称号が上がったときの全画面の場面（称号1〜5）。見終えると称号アップを祝ったことにする（state.lord.celebrated）
const RANK_TALKS = ["rankLord", "rankBoss", "rankGeneral", "rankHeir", "rankMaou"];
function rankNoteLines(n) {
  const rank = CompanyCore.ranks[n], next = CompanyCore.ranks[n + 1];
  if (!next) return [{ text: `来た冒険者${state.stats.visitors}人のうち、${state.stats.escaped}人が生きて帰り、${state.stats.souls}人が倒れて、ヴィータがあなたの力になった。` }, { text: `魔力${state.lord.power}・配下${CompanyCore.followers(state)}。経営はこのまま続けられます。` }];
  return [{ text: `称号「${rank.name}」になった。${rank.bonus}。` }, { text: `つぎの称号「${next.name}」：魔力${next.power}・配下${next.followers}（いま 魔力${state.lord.power}・配下${CompanyCore.followers(state)}）` }];
}
// 売っていないヴィータの数と、いつものねだんでのねうち（簿記の会話の条件）
function soulStockCount(s) { return s.soulLots.reduce((n, l) => n + l.count, 0); }
function soulStockValue(s) { return s.soulLots.reduce((n, l) => n + CompanyCore.soulType(l.id).base * l.count, 0); }
// ミルカの月のひとこと：その月にあったことから1行（台本の memo* の場面）。月末の結果のいちばん上に出す
function monthMemoId(s, report) {
  const list = report || [], sum = (k) => list.reduce((n, d) => n + (d[k] || 0), 0), visitors = sum("visitors"), profit = sum("profit");
  const hits = [
    ["memoDefeat", visitors >= 5 && sum("souls") / visitors > 0.55],
    ["memoInjury", s.people.some((p) => p.injury > 0 && s.dungeons.some((d) => d.bossId === p.id))],
    ["memoLoss", list.length > 0 && profit < 0],
    ["memoCash", profit > 0 && soulStockValue(s) > s.maka],
    ["memoDebt", s.debt > 0],
    ["memoTreasure", sum("treasureLoss") > 0],
    ["memoDrops", sum("drops") > 0],
    ["memoMonsterUse", sum("monsterLoss") > 0],
  ].filter(([, ok]) => ok).map(([id]) => id);
  // 大事なこと（倒しすぎ・けが・赤字）は先に。ほかは月ごとに順番に
  const urgent = hits.filter((id) => ["memoDefeat", "memoInjury", "memoLoss"].includes(id));
  return urgent[0] || (hits.length ? hits[(s.turn || 0) % hits.length] : "memoQuiet");
}
function monthMemoHTML() {
  if (!state.talksSeen.includes("firstGuests") || typeof STORY === "undefined") return "";
  const line = STORY[monthMemoId(state, state.monthReport)]?.lines[0];
  return line ? `<p class="bokiMemo"><b>ミルカの簿記メモ</b>${line.text.replace(/\n/g, "")}</p>` : "";
}
const TALKS = [
  ...RANK_TALKS.map((id, i) => ({ id, scene: true, rank: i + 1, settlement: true, sound: "fanfare", when: (s) => s.lord.rank >= i + 1 && s.lord.celebrated < i + 1, after: (s) => { s.lord.celebrated = Math.max(s.lord.celebrated, i + 1); }, get lines() { return [...storyLines(id), ...rankNoteLines(i + 1)]; } })),
  { id: "build", when: (s) => !s.dungeons.length, get lines() { return storyLines("build"); } },
  { id: "built", when: (s) => s.dungeons.length > 0, get lines() { return storyLines("built"); } },
  { id: "open", when: (s) => s.dungeons.some(readyToOpen), get lines() { return storyLines("open"); } },
  // はじめての成功：ここでヴェルがミルカを信じ、はじめて名前で呼ぶ（全画面の場面）
  { id: "firstGuests", scene: true, when: (s) => s.turn > 1 && s.dungeons.some((d) => d.opened && d.last.visitors > 0), get lines() { return storyLines("firstGuests"); } },
  { id: "chestDeep", when: (s) => s.talksSeen.includes("firstGuests"), get lines() { return storyLines("chestDeep"); } },
  // 第1話のすぐあと：洞くつが暗くて人間がこわがっている。ミルカがロウソクをくれて「たいまつ」が使えるようになる（全画面）
  { id: "candle", scene: true, unlock: "light", when: (s) => s.talksSeen.includes("firstGuests"), get lines() { return storyLines("candle"); } },
  // 明かりのあと、はじめてヴィータが集まった月末に、両替商があらわれる（全画面・月末の結果の上に出す）。見たら両替所とねだんのグラフが使える
  { id: "merchant", scene: true, settlement: true, when: (s) => s.talksSeen.includes("candle") && s.soulLots.some((lot) => lot.count > 0), after: (s) => { if (s.settlement) { s.marketOpen = true; s.reportOpen = false; } }, get lines() { return storyLines("merchant"); } },
  // 討伐隊がせめてきたとき
  { id: "raid", when: (s) => s.dungeons.some((d) => d.last.raidLoss > 0), get lines() { return storyLines("raid"); } },
  // はじめて「あと払い」になったとき
  { id: "bank", when: (s) => s.debt > 0, get lines() { return storyLines("bank"); } },
  // はじめて決算をしたあと（決算書の読み方）
  { id: "books", when: (s) => s.books.reports.length > 0, get lines() { return storyLines("books"); } },
  // 使えるパーツを1か月ごとに1段ずつふやす（前の段階の次の月、先月 冒険者が来ていたら）
  { id: "nest", unlock: "monsters", when: (s) => CompanyCore.stepReady(s, "light"), get lines() { return storyLines("nest"); } },
  { id: "comfort", unlock: "comfort", when: (s) => CompanyCore.stepReady(s, "monsters"), get lines() { return storyLines("comfort"); } },
  // 両替商のあと、ダンジョンを改築したら（state.remodeled）、次は宣伝。最初にできる部
  { id: "prDept", when: (s) => s.talksSeen.includes("merchant") && s.remodeled && s.dungeons.some((d) => d.opened), get lines() { return storyLines("prDept"); } },
  { id: "workshop", when: (s) => s.talksSeen.includes("prDept") && s.talksSeen.includes("comfort") && s.dungeons.some((d) => d.opened), get lines() { return storyLines("workshop"); } },
  { id: "tricks", unlock: "tricks", when: (s) => CompanyCore.stepReady(s, "comfort"), get lines() { return storyLines("tricks"); } },
  { id: "financeDept", when: (s) => s.talksSeen.includes("tricks") && s.talksSeen.includes("merchant"), get lines() { return storyLines("financeDept"); } },
  // 宣伝部のあと、ダンジョンが2つになるか、魔物を20匹置いたら
  { id: "monsterDept", when: (s) => s.talksSeen.includes("prDept") && (s.dungeons.length >= 2 || s.dungeons.reduce((n, d) => n + Object.values(d.garrison || {}).reduce((a, b) => a + b, 0), 0) >= 20), get lines() { return storyLines("monsterDept"); } },
  { id: "intelDept", when: (s) => s.talksSeen.includes("raid") || (s.talksSeen.includes("financeDept") && s.turn >= 8), get lines() { return storyLines("intelDept"); } },
  // ライバルの魔王候補「ゾルガ」（第2話）：明かりのあと、3か月目から。パーツの案内が先
  { id: "rivalAppear", scene: true, when: (s) => s.talksSeen.includes("candle") && s.turn >= 3 && s.dungeons.some((d) => d.opened), get lines() { return storyLines("rivalAppear"); } },
  { id: "rivalPass", scene: true, when: (s) => s.talksSeen.includes("rivalAppear") && s.lord.rank > CompanyCore.rival(s).rank, get lines() { return storyLines("rivalPass"); } },
  // 魔物の相場（4か月目から）：相場のグラフとニュースの読み方（全画面）
  { id: "market", scene: true, when: (s) => s.talksSeen.includes("firstGuests") && s.turn >= CompanyCore.MONSTER_MARKET_FROM && s.dungeons.some((d) => d.opened), get lines() { return storyLines("market"); } },
  // ミルカの簿記の豆知識（物語の案内が先。第1話のあとから）
  ...[
    ["bokiMonster", (s) => s.dungeons.some((d) => Object.values(d.garrison || {}).some((n) => n > 0))],
    ["bokiBuilding", (s) => s.dungeons.some((d) => d.opened) && s.talksSeen.includes("bokiMonster")],
    ["bokiChest", (s) => s.dungeons.some((d) => d.opened && d.last.visitors > 0) && s.talksSeen.includes("bokiBuilding")],
    ["bokiPeople", (s) => s.people.length >= 2],
    ["bokiSoul", (s) => s.tutorial.traded],
    ["bokiAbsorb", (s) => s.lord.power > 0],
    ["bokiLicense", (s) => s.people.some((p) => p.licenses.length > 0)],
    ["bokiRuin", (s) => s.dungeons.some((d) => d.kind === "ruin")],
    ["bokiRaid", (s) => s.talksSeen.includes("raid")],
    ["bokiInjury", (s) => s.people.some((p) => p.injury > 0 && s.dungeons.some((d) => d.bossId === p.id))],
    ["bokiControl", (s) => s.talksSeen.includes("financeDept") && !s.depts.finance],
    ["bokiCraft", (s) => s.crafted.length >= 3],
    ["bokiCash", (s) => s.turn >= 5 && soulStockValue(s) > s.maka],
    ["bokiClosing", (s) => s.talksSeen.includes("books")],
    // 魔界銀行のリブラとミルカのかけ合い（はじめての「あと払い」の案内のあと）
    ["bankLoan", (s) => s.talksSeen.includes("bank") && soulStockCount(s) > 0],
    ["bankImpair", (s) => s.talksSeen.includes("bankLoan") && s.turn >= 6 && s.dungeons.some((d) => d.opened && d.last.visitors <= 3)],
    ["bankMonster", (s) => s.talksSeen.includes("bankLoan") && typeof MONSTERS !== "undefined" && s.research.monsterTypes >= MONSTERS.findIndex((m) => m.id === "zombie") + 1],
    ["bankRepay", (s) => s.talksSeen.includes("bankLoan") && s.debt > 0 && soulStockCount(s) > 0],
    ["bokiGargoyle", (s) => typeof MONSTERS !== "undefined" && s.research.monsterTypes >= MONSTERS.findIndex((m) => m.id === "gargoyle") + 1],
  ].map(([id, when]) => ({ id, when: (s) => s.talksSeen.includes("firstGuests") && when(s), get lines() { return storyLines(id); } })),
];
let talkLine = 0;
function pendingTalk() {
  if (!state.introSeen) return null;
  // チャレンジが終わったあとも、称号の場面（エンディング）だけは出す
  return TALKS.find((t) => !state.talksSeen.includes(t.id) && (!state.outcome || t.rank) && t.when(state)) || null;
}
// 月末の結果を見ているあいだも出してよい会話（両替商）
function settlementTalk() {
  if (typeof document === "undefined" || !state.settlement || !state.introSeen) return null;
  if (typeof titleOpen !== "undefined" && titleOpen) return null;
  if (["experienceModal", "companyAdmin", "roomsModal", "patrolModal"].some((id) => { const el = document.getElementById(id); return el && !el.hidden; })) return null;
  return TALKS.find((t) => t.settlement && !state.talksSeen.includes(t.id) && (!state.outcome || t.rank) && t.when(state)) || null;
}
function currentTalk() { return talkBlocked() ? settlementTalk() : pendingTalk(); }
function talkBlocked() {
  if (typeof document === "undefined") return true;
  if (typeof titleOpen !== "undefined" && titleOpen) return true;
  return ["experienceModal", "companyModal", "companyAdmin", "roomsModal", "patrolModal"].some((id) => { const el = document.getElementById(id); return el && !el.hidden; }) || Boolean(state.settlement || state.build.armed);
}
function renderTalk() {
  if (typeof document === "undefined") return;
  let layer = document.getElementById("talkLayer");
  const talk = currentTalk();
  if (!talk) { if (layer) layer.hidden = true; return; }
  if (!layer) {
    layer = document.createElement("div");
    layer.id = "talkLayer";
    layer.className = "talkLayer";
    document.body.appendChild(layer);
    layer.addEventListener("click", (e) => {
      const current = currentTalk();
      if (!current) return;
      const act = e.target.closest("[data-talk]")?.dataset.talk;
      if (!act) return;
      if (act === "back") { talkLine = Math.max(0, talkLine - 1); renderTalk(); return; }
      if (act === "skip" || talkLine >= current.lines.length - 1) { state.talksSeen.push(current.id); if (current.unlock && CompanyCore.unlockStep(state, current.unlock)) playSound("coin"); current.after?.(state); talkLine = 0; layer.hidden = true; render(); return; }
      talkLine++; renderTalk();
    });
  }
  if (layer.dataset.talk !== talk.id) { layer.dataset.talk = talk.id; talkLine = 0; if (talk.sound) playSound(talk.sound); }
  // 同じ行を出しているあいだは作り直さない（ほかの画面の更新で、文字のフェードがやり直しにならないように）
  const shown = `${talk.id}:${talkLine}`;
  if (!layer.hidden && layer.dataset.shown === shown && layer.firstElementChild) return;
  layer.dataset.shown = shown;
  layer.hidden = false;
  layer.classList.toggle("talkScene", Boolean(talk.scene));
  if (talk.scene) {
    showStage(layer, storyStageHTML(talk.lines, Math.min(talkLine, talk.lines.length - 1), { attr: "data-talk", next: "next", back: "back", done: "skip", doneLabel: "経営をつづける" }, STORY[talk.id]?.title || ""));
    return;
  }
  // ナレーションの行（話す人なし）は、立ち絵も名札も出さずに地の文として出す
  const line = talk.lines[Math.min(talkLine, talk.lines.length - 1)], speaker = CAST[line.who] || { name: "", side: "left", hidden: true, narration: true };
  // 枠はいつも同じ所・同じ大きさ。立ち絵は話す人の側（左右）に、胸から上（バストアップ）を枠なしでセリフ枠の後ろに少し入りこませて出す
  const [fx, ty] = speaker.bust || [0.5, 0.05];
  const art = speaker.hidden ? "" : `<div class="talkBust" style="--fx:${fx};--ty:${ty}">${portraitHTML(line.who, line.face, "talkArt")}</div>`;
  layer.innerHTML = `<div class="talkPanel side-${speaker.side}${talkLine ? "" : " enter"}" data-talk="next"><div class="talkActor left">${speaker.side === "left" ? art : ""}</div>
    <div class="talkText${speaker.narration ? " narration" : ""}">${speaker.narration ? "" : `<b>${speaker.name}</b>`}<p class="fadeText">${fadeTextHTML(line.text)}</p><div class="talkNav"><button data-talk="skip" class="talkSkip">とじる</button><button data-talk="next" class="talkNext">${talkLine >= talk.lines.length - 1 ? "わかった" : "つぎへ"}</button></div></div><div class="talkActor right">${speaker.side === "right" ? art : ""}</div></div>`;
}

// 9スライスの会話の枠（art/frame_talk.png）。読めたら html に .nineFrame をつける（なければ story.css の いまの枠）
if (typeof document !== "undefined" && typeof Image !== "undefined") {
  const nineFrame = new Image();
  nineFrame.onload = () => document.documentElement.classList.add("nineFrame");
  nineFrame.src = "art/frame_talk.png";
}
