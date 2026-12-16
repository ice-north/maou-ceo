// 自動プレイでバランスを総点検する道具（ゲームの数字は変えない）。
// ゲームの全部のスクリプトを DOM なしで読み（audit.test.cjs と同じやり方）、いくつかの「遊び方」で
// たくさんの種（世界）を 24 か月まで遊ばせて、詰み・極端なもうけ・だれも来ない月を数える。
//
// 使い方（リポジトリのルートで）：
//   node tools/autoplay.cjs                 … 30 の種 × 9 の遊び方。結果を tools/autoplay-report.md に書く
//   node tools/autoplay.cjs --seeds 10      … 種の数を変える
//   node tools/autoplay.cjs --only ふつう    … 1つの遊び方だけ
//   node tools/autoplay.cjs --verbose       … 1 ゲームずつの結果も出す
//   node tools/autoplay.cjs --report        … 遊びなおさず、前の結果から報告だけ作りなおす
//
// 12か月（はじめての経営）・18か月（３店舗チェーン）・24か月（魔界の名店）の目標をたしかめる。
// 目標に届かずチャレンジが終わったときは、そこで「終わった」と記録したうえで、
// お金の流れを24か月まで見るために、こっそり次のチャレンジへ進めて続ける（「ためしに続けた」と書く）。
"use strict";
const fs = require("fs"), vm = require("vm"), path = require("path");
const root = path.join(__dirname, "..");
const FILES = ["company-core.js", "company-storage.js", "dungeon-sim.js", "company-ui.js", "ui-icons.js", "world-gen.js", "game.js", "experience.js", "story-text.js", "story-view.js", "patrol-core.js", "pixel-sprites.js", "patrol-view.js", "rooms-view.js", "books-view.js", "workshop-view.js", "depts-view.js", "management.js"];
const SOURCE = FILES.map(f => fs.readFileSync(path.join(root, f), "utf8")).join("\n");
const SCRIPT = new vm.Script(SOURCE);

const args = process.argv.slice(2);
const opt = (name, def) => { const i = args.indexOf(name); return i >= 0 ? args[i + 1] : def; };
const SEED_COUNT = Number(opt("--seeds", 30));
const ONLY = opt("--only", null);
const VERBOSE = args.includes("--verbose");
const REPORT_ONLY = args.includes("--report"); // 遊びなおさず、前の結果（autoplay-results.json）から報告だけ作る
const MONTHS = 24;
const OUT = opt("--out", path.join(__dirname, "autoplay-report.md"));

// ---------------------------------------------------------------------------
// 遊び方（戦略）。数字は「どうふるまうか」だけで、ゲームの数字ではない。
//   fill      … ダンジョンの定員のうち、魔物で埋める割合
//   strong    … 買える中でいちばん強い魔物を買う（false ならいちばん安い）
//   treasure  … 宝箱に入れる宝と、箱に残しておきたい数
//   absorb    … 手に入れた魂のうち、売らずに取り込む（魔力にする）割合
//   maxStores … 建てるダンジョンの数の上限
//   kinds     … 2つ目から建てる作り方の好み
//   mines     … 鉱山（素材）を建てる数
//   research  … 魔物の研究・建設の研究・部署の研修をする
//   reserve   … 手元に残したい魔貨（これより使わない）
//   idle      … 最初のダンジョンを建てて公開したら、あとは月を進めるだけ
//   overspend … 毎月お金を使い切る（素材と魔物を買えるだけ買う）
//   rumor     … 宣伝部ができたら噂を流す・街の調査をする
// ---------------------------------------------------------------------------
const BASE = { fill: 0.5, strong: false, treasure: ["coins", 3], absorb: 0.35, maxStores: 4, kinds: ["cave"], mines: 1, research: true, reserve: 25, rumor: true };
const STRATEGIES = [
  { id: "ふつう", note: "ほどほどに魔物と宝を置き、魂は売って少し取り込む。ふえたら2つ目・3つ目を建てる", fill: 0.5, strong: false, treasure: ["coins", 3], absorb: 0.35, maxStores: 4, kinds: ["cave"], mines: 1, research: true, reserve: 25, rumor: true },
  { id: "なにもしない", note: "最初のダンジョンを開けたら、あとは月を進めて精算するだけ", idle: true },
  { id: "魔物ぎっしり", note: "定員いっぱいまで、いちばん強い魔物を置く", fill: 1, strong: true, treasure: ["coins", 3], absorb: 0.35, maxStores: 4, kinds: ["cave"], mines: 1, research: true, reserve: 10, rumor: true },
  { id: "魔物すくなめ", note: "魔物は3匹だけ。やさしい店にする", fill: 0, fixedMonsters: 3, strong: false, treasure: ["potion", 3], absorb: 0.35, maxStores: 4, kinds: ["cave"], mines: 1, research: true, reserve: 25, rumor: true },
  { id: "どんどん建てる", note: "素材を買ってでも、ダンジョンと鉱山を早く多く建てる", fill: 0.4, strong: false, treasure: ["coins", 2], absorb: 0.3, maxStores: 6, kinds: ["cave"], mines: 2, research: true, reserve: 10, buildFast: true, rumor: true },
  { id: "魂をためる", note: "魂はほとんど売らず、取り込んで魔力（称号）を上げる", fill: 0.5, strong: false, treasure: ["coins", 3], absorb: 0.9, maxStores: 4, kinds: ["cave"], mines: 1, research: true, reserve: 25, rumor: true },
  { id: "魂は売るだけ", note: "魂は全部売る。取り込まない", fill: 0.5, strong: false, treasure: ["coins", 3], absorb: 0, maxStores: 4, kinds: ["cave"], mines: 1, research: true, reserve: 25, rumor: true },
  { id: "塔と廃墟", note: "2つ目からは廃墟か塔を建て、いい宝（鉄の剣）を入れる", fill: 0.5, strong: false, treasure: ["sword", 2], absorb: 0.35, maxStores: 4, kinds: ["ruin", "tower"], mines: 1, research: true, reserve: 25, rumor: true },
  { id: "使いすぎ", note: "毎月、素材と魔物を買えるだけ買ってお金を使い切る", fill: 1, strong: true, treasure: ["sword", 4], absorb: 0.2, maxStores: 4, kinds: ["cave"], mines: 0, research: true, reserve: 0, overspend: true, rumor: false },
].map(st => ({ ...BASE, ...st }));
// ダンジョン1つだけの収支くらべ（12か月、鉱山なし、店は1つ）。1つずつ条件を変える
const SINGLE = { maxStores: 1, mines: 0, rumor: false, months: 12 };
const VARIANTS = [
  { id: "1店：基本（スライム半分・銀貨3）" },
  { id: "1店：魔物4匹", fill: 0, fixedMonsters: 4 },
  { id: "1店：魔物を定員いっぱい", fill: 1 },
  { id: "1店：強い魔物を半分", strong: true },
  { id: "1店：宝は回復薬3", treasure: ["potion", 3] },
  { id: "1店：宝は鉄の剣2", treasure: ["sword", 2] },
  { id: "1店：宝は銀貨8", treasure: ["coins", 8] },
  { id: "1店：宝は欠けた魔剣2", treasure: ["blade", 2] },
  { id: "1店：宝は妖光の秘宝1", treasure: ["relic", 1] },
  { id: "1店：形は一本道のまま", keepSimple: true },
  { id: "1店：街から遠め（道のり180以上）", minCity: 180 },
  { id: "1店：街からもっと遠め（道のり240以上）", minCity: 240 },
  { id: "1店：討伐隊が来ても最後まで戦う", retreat: "hold" },
].map(v => ({ ...BASE, ...SINGLE, note: v.id, ...v }));

function newGame(seed) {
  const storage = new Map();
  const context = vm.createContext({ console: { log() {}, warn() {}, error() {} }, localStorage: { getItem: k => storage.get(k) || null, setItem: (k, v) => storage.set(k, v), removeItem: k => storage.delete(k) } });
  SCRIPT.runInContext(context);
  const run = code => vm.runInContext(code, context);
  run(`state = initialState(${seed}); saveReady = false; state.introSeen = true;`);
  return { context, run, S: () => run("state"), C: run("CompanyCore") };
}

function playGame(seed, st) {
  const g = newGame(seed), { context: cx, run, S, C } = g;
  const months = [], events = [];
  const milestones = {}; // 12/18/24 の目標
  let forced = false, bankrupt = null, endedAt = null;
  const note = (m, text) => events.push(`${m}か月目：${text}`);

  // 会話（物語の案内）を見終える：パーツの段階が開き、部署ができる
  const talks = () => {
    for (let i = 0; i < 6; i++) {
      const s = S(), list = run("TALKS");
      const t = list.find(t => !s.talksSeen.includes(t.id) && (!s.outcome || t.rank) && (s.settlement ? t.settlement : true) && t.when(s));
      if (!t) break;
      s.talksSeen.push(t.id); if (s.talksSeen.length > 60) s.talksSeen.splice(0, s.talksSeen.length - 60);
      if (t.unlock) C.unlockStep(s, t.unlock);
      if (t.after) t.after(s);
    }
  };
  // 建てる場所：街から道がつながり、街から 115 以上はなれ、ほかの施設から 60 以上はなれた所のうち、人がいちばん来そうな所
  const bestSite = (type, kind, size) => {
    const s = S(); let best = null;
    s.build = { type, kind, size, armed: true, relocateId: null };
    if (kind === "ruin") {
      for (const r of s.map.ruins) {
        if (s.dungeons.some(d => d.ruinId === r.id)) continue;
        const p = { x: r.x, y: r.y }, near = cx.cityAccess(p.x, p.y);
        if (!near) continue;
        const cost = cx.buildCostAt(p.x, p.y), score = cx.dungeonDemand(p.x, p.y, cx.terrainAt(p.x, p.y), 6, 3, near);
        if (!best || score > best.score) best = { p, cost, score };
      }
      return best;
    }
    for (const c of s.map.cities) for (const r of [120, 150, 185, 220]) for (let a = 0; a < 16; a++) {
      const p = { x: Math.round(c.x + Math.cos(a / 16 * Math.PI * 2) * r), y: Math.round(c.y + Math.sin(a / 16 * Math.PI * 2) * r) };
      if (!cx.isLand(p)) continue;
      const near = cx.cityAccess(p.x, p.y);
      if (!near || near.d < (st.minCity || 115)) continue;
      if ([...s.dungeons, ...s.mines].some(f => cx.distance(f, p) < 60) || s.map.cities.some(f => cx.distance(f, p) < 100)) continue;
      const cost = cx.buildCostAt(p.x, p.y);
      const score = type === "mine" ? cx.miningPreview(p.x, p.y).yield * 10 - cost : cx.dungeonDemand(p.x, p.y, cx.terrainAt(p.x, p.y), 6, 3, near) - cost / 20;
      if (!best || score > best.score) best = { p, cost, score };
    }
    return best;
  };
  const strongestKey = () => { const ranks = cx.monsterRanks(); return st.strong ? ranks.slice().sort((a, b) => cx.monsterPower(b) - cx.monsterPower(a))[0] : "slime:lv1"; };
  // 魔物を目標の数までうめる（倉庫 → 足りなければ買う）
  const restock = (d) => {
    const s = S(), cap = cx.dungeonCapacity(d), have = cx.totalGarrison(d);
    const target = st.fixedMonsters ? Math.min(cap, st.fixedMonsters) : Math.max(4, Math.round(cap * st.fill));
    let need = target - have;
    if (need <= 0) return;
    // 倉庫にある魔物から先に
    for (const [key, n] of Object.entries(s.monsters)) { if (need <= 0) break; const k = Math.min(n, need); if (k > 0 && cx.deployMonsters(d, key, k)) need -= k; }
    if (need <= 0) return;
    const key = strongestKey(), price = cx.monsterBuyPrice(key);
    const afford = Math.floor(Math.max(0, s.maka - st.reserve) / price), buy = Math.min(need, afford);
    if (buy > 0 && cx.buyMonsters(key, buy)) cx.deployMonsters(d, key, buy);
  };
  const refillChest = (d) => {
    const s = S(), [item, want] = st.treasure, have = C.chestGoods(d);
    if (have >= want) return;
    const cost = C.itemInfo(item).cost;
    let n = Math.min(want - have, Math.floor(s.material / cost));
    if (n <= 0 && item !== "coins") { n = Math.min(want - have, Math.floor(s.material / 3)); if (n > 0) C.fillChest(s, d.id, "coins", n); return; }
    if (n > 0) C.fillChest(s, d.id, item, n);
  };
  // 中の形：パーツが開いたら、おてほん（バイパスつき）を置き直してたいまつや巣を足す
  const layoutStep = {};
  const relayout = (d) => {
    const s = S(); if (d.kind === "ruin") return;
    const key = C.PART_STEPS.filter(p => s.unlocks[p.id]).length;
    if (layoutStep[d.id] === key || st.keepSimple) return;
    const which = s.material >= C.TEMPLATE_COST + 10 ? "loop" : "simple";
    if (C.templateRooms(s, d.id, which).ok) layoutStep[d.id] = key;
  };
  // ボスがいないダンジョンに、雇える中でいちばんよい魔族を雇って任命する
  const hireBoss = (d) => {
    const s = S(); if (d.bossId) return true;
    const idle = s.people.find(p => !C.assignment(s, p.id) && !p.injury);
    if (idle) { C.assign(s, idle.id, d.id, "boss"); return Boolean(d.bossId); }
    const pool = C.candidatePool(s);
    const order = pool.map((c, i) => ({ c, i })).filter(x => !C.hireTaken(s, x.i) && x.c.cost <= s.maka - st.reserve / 2).sort((a, b) => b.c.level - a.c.level || a.c.cost - b.c.cost);
    for (const { i } of order) { const r = C.hire(s, i); if (r.ok) { const p = s.people[s.people.length - 1]; C.assign(s, p.id, d.id, "boss"); return Boolean(d.bossId); } }
    return false;
  };
  const build = (type, kind, size) => {
    const s = S(), site = bestSite(type, kind, size);
    if (site && type === "dungeon") site.dist = cx.cityAccess(site.p.x, site.p.y).d;
    if (!site) return null;
    if (s.material < site.cost && (st.buildFast || st.overspend)) { const gap = site.cost - s.material; if (s.maka - st.reserve >= gap) cx.buyMaterials(gap); }
    if (s.material < site.cost) return null;
    s.build = { type, kind, size, armed: true, relocateId: null };
    const before = s.dungeons.length + s.mines.length;
    cx.buildAt(site.p);
    if (s.dungeons.length + s.mines.length === before) return null;
    return type === "mine" ? s.mines[s.mines.length - 1] : s.dungeons[s.dungeons.length - 1];
  };
  const prepareAndOpen = (d) => {
    const s = S();
    if (st.retreat) d.retreat = st.retreat;
    if (d.kind !== "ruin" && !C.roomStats(d).ok) { if (!C.templateRooms(s, d.id, s.material >= C.TEMPLATE_COST ? "loop" : "simple").ok) return false; }
    if (!hireBoss(d)) return false;
    restock(d); refillChest(d);
    return cx.openDungeon(d);
  };
  // 魂：取り込む割合ぶんは取り込み、残りは売る（両替所が開いてから）
  const handleSouls = () => {
    const s = S();
    for (const lot of s.soulLots) {
      if (lot.count <= 0) continue;
      const keep = st.idle ? 0 : Math.floor(lot.count * st.absorb + (lot.id !== "normal" && st.absorb >= 0.3 ? 0.99 : 0));
      if (keep > 0) C.absorbSouls(s, lot.id, keep);
      if (lot.count > 0 && cx.marketReady()) cx.tradeSoul(lot.id, lot.count);
    }
  };

  // ---- はじめ：最初のダンジョン（洞くつの小）を建てて公開する ----
  const first = build("dungeon", "cave", 1);
  if (!first) return { seed, strategy: st.id, months, events: ["最初のダンジョンを建てる場所がない"], milestones, failed: "建てられない" };
  C.templateRooms(S(), first.id, "simple");
  restock(first); refillChest(first);
  if (st.retreat) first.retreat = st.retreat;
  if (!cx.openDungeon(first)) note(0, "最初のダンジョンを公開できなかった");

  let zeroStreak = 0;
  const lastMonth = st.months || MONTHS;
  for (let m = 1; m <= lastMonth; m++) {
    let s = S();
    cx.advanceMonth();
    if (S().eventOpen || cx.pendingStoryEvent()) { if (!cx.resolveStoryEvent(1)) cx.resolveStoryEvent(0); S().eventOpen = false; cx.advanceMonth(); }
    s = S();
    if (!s.settlement) { note(m, "月を進められなかった"); endedAt = m; break; }
    const report = s.monthReport.map(r => ({ ...r }));
    // 月末：会話（両替商）→ 魂 → 精算
    talks();
    handleSouls();
    cx.finishSettlement();
    if (S().settlement) cx.autoSettle();
    if (S().settlement) { cx.finishSettlement(); }
    s = S();
    const opened = s.dungeons.filter(d => d.opened);
    const visitors = report.reduce((n, r) => n + r.visitors, 0);
    const profit = report.reduce((n, r) => n + r.profit, 0) - C.deptWage(s);
    const zeroStores = report.filter((r, i) => s.dungeons[i] && s.dungeons[i].opened && r.visitors === 0).map((r, i) => r.reason);
    months.push({ m, maka: s.maka, debt: s.debt, material: s.material, visitors, souls: report.reduce((n, r) => n + r.souls, 0), profit, cum: s.cumulativeProfit,
      stores: opened.length, rank: s.lord.rank, power: s.lord.power, followers: C.followers(s), zero: zeroStores.length, zeroReasons: zeroStores,
      perStore: report.map(r => ({ v: r.visitors, p: r.profit, sat: r.satisfaction, lv: r.avgLevel, souls: r.souls, raid: r.raidLoss, bossDown: r.bossDown, why: r.reason })), worth: Math.round(C.balanceSheet(s, cx.monsterCost).net ?? 0) });
    if (visitors === 0 && opened.length) zeroStreak++; else zeroStreak = 0;
    if (zeroStreak === 3) note(m, "3か月つづけて、どの店にもだれも来ない");
    // チャレンジの終わり
    if (s.outcome) {
      const goal = C.goals(s);
      if (s.outcome.startsWith("経営破綻")) { bankrupt = m; note(m, s.outcome); endedAt = m; break; }
      milestones[goal.config.months] = { won: goal.won, forced, stores: goal.stores, profit: goal.profit, rank: s.lord.rank, power: s.lord.power, followers: C.followers(s), debt: s.debt, need: { ...goal.config, power: C.ranks[goal.config.rank].power, followers: C.ranks[goal.config.rank].followers } };
      if (goal.config.months >= MONTHS) { endedAt = m; break; }
      if (!goal.won) { forced = true; s.outcome = "目標達成！（ためしに続ける）"; }
      if (!C.continueScenario(s).ok) { endedAt = m; break; }
    }
    if (m >= lastMonth) { endedAt = m; break; }
    talks();
    if (st.idle) continue;

    // ---- 月のはじめの準備 ----
    s = S();
    for (const d of s.dungeons) {
      relayout(d);
      if (!d.opened) { prepareAndOpen(d); continue; }
      if (!d.bossId) hireBoss(d);
      if (d.integrity < 3 && s.material >= 20) cx.repairDungeon(d);
      restock(d); refillChest(d);
    }
    // 宣伝部ができたら、噂・調査
    if (st.rumor && cx.deptOpen && cx.deptOpen("pr")) {
      for (const d of s.dungeons) if (d.opened && s.maka > st.reserve + 10) C.spreadRumor(s, d.id, s.turn);
      if (s.maka > st.reserve + 10) C.surveyTown(s, s.turn);
    }
    // 研究：魔物の種類（素材）、建設（魔貨）、部署の研修
    if (st.research) {
      if (s.material >= cx.monsterTypeResearchCost() + 60 && s.research.monsterTypes < 4 + (m > 12 ? 3 : 0)) cx.researchMonsters("type");
      if (s.maka >= cx.demonTrainingCost() + st.reserve + 40 && m >= 6 && cx.demonSkillLevel() < 1) cx.researchMonsters("demon");
    }
    // 部の担当：宣伝部・経理部ができていたら、安い魔族を雇って任命する
    for (const dept of ["pr", "finance", "monster"]) {
      if (st.overspend || !cx.deptOpen || !cx.deptOpen(dept) || s.depts[dept]) continue;
      if (s.maka < 60 + st.reserve) continue;
      const pool = C.candidatePool(s);
      const i = pool.findIndex((c, i) => !C.hireTaken(s, i) && c.cost <= s.maka - st.reserve - 30);
      if (i >= 0 && C.hire(s, i).ok) C.assign(s, s.people[s.people.length - 1].id, null, dept);
    }
    // 鉱山
    if (s.mines.length < st.mines && m >= 2 && s.maka > st.reserve) { const mine = build("mine", "cave", 1); if (mine) note(m, `鉱山を建てた（月に素材${mine.yield}）`); }
    // 2つ目から：魔貨と素材に余裕があれば建てる
    const storeGoal = Math.min(st.maxStores, C.scenario(s).stores + (st.buildFast ? 2 : 0));
    const wantMore = s.dungeons.length < storeGoal && (st.buildFast || s.dungeons.every(d => d.opened && d.last.visitors > 0)) && (st.buildFast ? m >= 2 : m >= 4);
    if (wantMore && s.maka >= 40 + st.reserve) {
      const kinds = s.dungeons.length === 0 ? ["cave"] : st.kinds;
      const kind = kinds[s.dungeons.length % kinds.length];
      const size = Math.min(cx.maxDungeonScale(), st.buildFast ? 1 : cx.maxDungeonScale());
      if (!st.buildFast && S().material < 150 && s.maka > 150 + st.reserve) cx.buyMaterials(Math.min(150, s.maka - 100 - st.reserve));
      let d = build("dungeon", kind, size) || (kind !== "cave" ? build("dungeon", "cave", 1) : null);
      if (d) { note(m, `${C.dungeonKinds[d.kind].name}（${C.dungeonSizes[d.size].name}）を建てた`); prepareAndOpen(d); }
    }
    // 素材が少なくなったら買う
    if (S().material < 30 && S().maka > 60 + st.reserve) cx.buyMaterials(30);
    // 使いすぎ：残りのお金を全部、素材と魔物に
    if (st.overspend) {
      const s2 = S(); if (s2.maka > 2) { cx.buyMaterials(Math.min(999, Math.floor(s2.maka / 2))); const key = strongestKey(), price = cx.monsterBuyPrice(key), n = Math.floor(S().maka / price); if (n > 0) cx.buyMonsters(key, Math.min(999, n)); }
    }
  }
  const s = S();
  return { seed, strategy: st.id, months, events, milestones, bankrupt, forced, endedAt, final: { maka: s.maka, debt: s.debt, stores: s.dungeons.filter(d => d.opened).length, rank: s.lord.rank, power: s.lord.power, followers: C.followers(s), people: s.people.length, cum: s.cumulativeProfit } };
}

// ---------------------------------------------------------------------------
// 集計
// ---------------------------------------------------------------------------
const pct = (a, b) => b ? `${Math.round(a / b * 100)}%` : "-";
const med = (xs) => { if (!xs.length) return 0; const a = xs.slice().sort((x, y) => x - y); return a[Math.floor(a.length / 2)]; };
const RANKS = ["はぐれ魔族", "ダンジョンの主", "魔物の親分", "魔将", "魔王候補", "魔王"];

function summarize(results) {
  const by = {};
  for (const r of results) (by[r.strategy] ||= []).push(r);
  const lines = [];
  const tableRows = [];
  for (const st of STRATEGIES) {
    const rs = by[st.id]; if (!rs) continue;
    const n = rs.length;
    const won = k => rs.filter(r => r.milestones[k]?.won && !r.milestones[k]?.forced).length;
    const won12 = won(12), won18 = rs.filter(r => r.milestones[18]?.won && !r.milestones[12]?.won === false && !r.forced).length;
    const chain = (k) => rs.filter(r => [12, 18, 24].filter(x => x <= k).every(x => r.milestones[x]?.won) && !r.milestones[k]?.forced).length;
    const bank = rs.filter(r => r.bankrupt).length;
    const zeroMonths = rs.reduce((n, r) => n + r.months.filter(m => m.zero > 0).length, 0), allMonths = rs.reduce((n, r) => n + r.months.length, 0);
    const deadGames = rs.filter(r => r.events.some(e => e.includes("3か月つづけて"))).length;
    const maxMonth = Math.max(...rs.flatMap(r => r.months.map(m => m.profit)));
    const finalMaka = rs.map(r => r.final?.maka ?? 0);
    const finalWorth = rs.map(r => r.months.at(-1)?.worth ?? 0);
    const redMonths = rs.reduce((n, r) => n + r.months.filter(m => m.profit < 0).length, 0);
    const kill = pct(rs.reduce((n, r) => n + r.months.reduce((a, m) => a + m.souls, 0), 0), rs.reduce((n, r) => n + r.months.reduce((a, m) => a + m.visitors, 0), 0));
    tableRows.push(`| ${st.id} | ${pct(chain(12), n)} | ${pct(chain(18), n)} | ${pct(chain(24), n)} | ${pct(bank, n)} | ${pct(redMonths, allMonths)} | ${kill} | ${pct(zeroMonths, allMonths)} | ${deadGames} | ${med(finalMaka)}（${Math.min(...finalMaka)}〜${Math.max(...finalMaka)}） | ${maxMonth} |`);
  }
  lines.push("| 遊び方 | 12か月の目標 | 18か月まで | 24か月まで | 経営破綻 | 赤字の月 | 倒す割合 | だれも来ない店がある月 | 3か月だれも来ない | 24か月目の魔貨 中央（最小〜最大） | 1か月の最高もうけ |");
  lines.push("|---|---|---|---|---|---|---|---|---|---|---|");
  lines.push(...tableRows);
  return lines.join("\n");
}

function whyMissed(results) {
  // 目標のどこが足りなかったか（店の数・もうけ・称号・あと払い）
  const out = {};
  for (const r of results) for (const k of [12, 18, 24]) {
    const ms = r.milestones[k]; if (!ms || ms.won) continue;
    const key = `${r.strategy}|${k}`; const o = (out[key] ||= { n: 0, stores: 0, profit: 0, rank: 0, power: 0, followers: 0, debt: 0 });
    o.n++;
    if (ms.stores < ms.need.stores) o.stores++;
    if (ms.profit < ms.need.profit) o.profit++;
    if (ms.rank < ms.need.rank) { o.rank++; if (ms.power < ms.need.power) o.power++; if (ms.followers < ms.need.followers) o.followers++; }
    if (ms.debt > 0) o.debt++;
  }
  return out;
}

function zeroReasons(results) {
  const count = {};
  for (const r of results) for (const m of r.months) for (const reason of m.zeroReasons) {
    for (const part of reason.split(" / ")) {
      if (/お休み|休業|公開していない|来られません|からっぽ|こわれた|けが/.test(part)) count[part] = (count[part] || 0) + 1;
    }
  }
  return Object.entries(count).sort((a, b) => b[1] - a[1]).slice(0, 8);
}

function playMany(st, seeds) {
  return seeds.map(seed => {
    let r;
    try { r = playGame(seed, st); } catch (e) { r = { seed, strategy: st.id, months: [], events: [`エラー：${e.message}`], milestones: {}, error: e.stack }; }
    if (VERBOSE) console.error(`${st.id} 種${seed}：${r.months.length}か月 魔貨${r.final?.maka} 店${r.final?.stores} 称号${r.final?.rank} ${[12, 18, 24].map(k => r.milestones[k] ? (r.milestones[k].won ? "○" : "×") : "-").join("")} ${r.bankrupt ? "破綻" + r.bankrupt : ""}`);
    return r;
  });
}

// 遊び方ごとに別のプロセスで同時に動かす（CPU の数まで）
async function main() {
  const seeds = Array.from({ length: SEED_COUNT }, (_, i) => 1000 + i * 7919);
  const strategies = [...STRATEGIES, ...VARIANTS].filter(s => !ONLY || s.id === ONLY);
  const t0 = Date.now(), { execFile } = require("child_process"), queue = REPORT_ONLY ? [] : strategies.slice(), done = {};
  const saved = path.join(__dirname, "autoplay-results.json");
  if (REPORT_ONLY) for (const r of JSON.parse(fs.readFileSync(saved, "utf8"))) (done[r.strategy] ||= []).push(r);
  const workers = Math.max(1, Math.min(require("os").cpus().length, strategies.length));
  await Promise.all(Array.from({ length: workers }, async () => {
    while (queue.length) {
      const st = queue.shift();
      const out = await new Promise((ok, ng) => execFile(process.execPath, [__filename, "--worker", st.id, "--seeds", String(SEED_COUNT), ...(VERBOSE ? ["--verbose"] : [])], { maxBuffer: 1 << 30 }, (e, so, se) => { if (se) process.stderr.write(se); e ? ng(e) : ok(so); }));
      done[st.id] = JSON.parse(out);
      console.log(`${st.id}：${seeds.length}ゲーム（${((Date.now() - t0) / 1000).toFixed(0)}秒）`);
    }
  }));
  const all = strategies.flatMap(st => done[st.id] || []);
  const results = all.filter(r => STRATEGIES.some(s => s.id === r.strategy)), singles = all.filter(r => VARIANTS.some(s => s.id === r.strategy));
  if (!REPORT_ONLY) fs.writeFileSync(saved, JSON.stringify(all));
  const md = [];
  const used = STRATEGIES.filter(s => strategies.includes(s));
  md.push(`# 自動プレイの結果（${seeds.length}の種 × ${used.length}の遊び方、${MONTHS}か月）`, "");
  md.push("遊び方：", ...used.map(s => `- **${s.id}**：${s.note}`), "");
  md.push(summarize(results), "");
  md.push("- 「18か月まで」「24か月まで」は、12か月目からつづけて目標を達成できた割合。", "");
  const miss = whyMissed(results);
  md.push("## 目標に届かなかった理由（数はゲームの数、重なりあり）", "", "| 遊び方 | 期限 | 届かなかった | 店の数 | もうけ | 称号（魔力が足りない・配下が足りない） | あと払い |", "|---|---|---|---|---|---|---|");
  for (const [k, o] of Object.entries(miss).sort((a, b) => STRATEGIES.findIndex(s => s.id === a[0].split("|")[0]) - STRATEGIES.findIndex(s => s.id === b[0].split("|")[0]) || Number(a[0].split("|")[1]) - Number(b[0].split("|")[1]))) { const [s, m] = k.split("|"); md.push(`| ${s} | ${m}か月 | ${o.n} | ${o.stores} | ${o.profit} | ${o.rank}（${o.power}・${o.followers}） | ${o.debt} |`); }
  md.push("", "## だれも来なかった店の理由（月×店の数）", "", ...zeroReasons(results).map(([t, n]) => `- ${t}：${n}`), "");
  md.push("## ボスがけがをした原因（公開中の店×月のうちの割合）", "", "| 遊び方 | 店×月 | 討伐隊が来た | 冒険者にボスを倒された | 冒険者が強すぎた |", "|---|---|---|---|---|");
  for (const st of used) {
    const ps = results.filter(r => r.strategy === st.id).flatMap(r => r.months.flatMap(m => m.perStore)).filter(p => p.v > 0 || /けが/.test(p.why));
    const c = k => pct(ps.filter(p => p.why.includes(k)).length, ps.length);
    md.push(`| ${st.id} | ${ps.length} | ${c("討伐隊")} | ${c("ボスを倒した")} | ${c("冒険者が強すぎて")} |`);
  }
  md.push("");
  if (singles.length) {
    md.push("## ダンジョン1つだけの収支くらべ（12か月、鉱山なし）", "", "1つの条件だけ変えて、同じ種で遊んだ平均。4〜12か月目の1か月あたり。", "", "| 条件 | もうけ | 赤字の月 | 来た人 | 魂 | 満足度 | お休みの月 | 討伐隊 | 12か月目の魔貨 |", "|---|---|---|---|---|---|---|---|---|");
    for (const v of VARIANTS) {
      const rs = singles.filter(r => r.strategy === v.id); if (!rs.length) continue;
      const ms = rs.flatMap(r => r.months.slice(3)), ps = ms.map(m => m.perStore[0]).filter(Boolean);
      const avg = (xs) => xs.length ? Math.round(xs.reduce((a, b) => a + b, 0) / xs.length * 10) / 10 : 0;
      md.push(`| ${v.id.replace("1店：", "")} | ${avg(ms.map(m => m.profit))} | ${pct(ms.filter(m => m.profit < 0).length, ms.length)} | ${avg(ps.map(p => p.v))} | ${avg(ps.map(p => p.souls))} | ${avg(ps.filter(p => p.v).map(p => p.sat))} | ${pct(ps.filter(p => !p.v).length, ps.length)} | ${pct(ps.filter(p => p.raid).length, ps.length)} | ${avg(rs.map(r => r.final?.maka ?? 0))} |`);
    }
    md.push("");
  }
  // 月ごとの平均（ふつう）
  for (const sid of ["ふつう"]) {
    const rs = results.filter(r => r.strategy === sid); if (!rs.length) continue;
    md.push(`## 「${sid}」の月ごとの平均`, "", "| 月 | 魔貨 | あと払い | 来た人 | 魂 | もうけ | 店 | 称号 |", "|---|---|---|---|---|---|---|---|");
    for (let m = 1; m <= MONTHS; m++) {
      const ms = rs.map(r => r.months[m - 1]).filter(Boolean); if (!ms.length) continue;
      const avg = k => Math.round(ms.reduce((n, x) => n + x[k], 0) / ms.length * 10) / 10;
      md.push(`| ${m} | ${avg("maka")} | ${avg("debt")} | ${avg("visitors")} | ${avg("souls")} | ${avg("profit")} | ${avg("stores")} | ${avg("rank")} |`);
    }
    md.push("");
  }
  const errors = results.filter(r => r.error);
  if (errors.length) md.push("## エラー", "", ...errors.slice(0, 5).map(r => "```\n" + r.strategy + " " + r.seed + "\n" + r.error + "\n```"));
  fs.writeFileSync(OUT, md.join("\n") + "\n");
  console.log(`${OUT} に書きました`);
}
if (args.includes("--worker")) {
  const st = [...STRATEGIES, ...VARIANTS].find(s => s.id === opt("--worker"));
  process.stdout.write(JSON.stringify(playMany(st, Array.from({ length: SEED_COUNT }, (_, i) => 1000 + i * 7919))));
} else main();
