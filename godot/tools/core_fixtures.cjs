// company-core.js の関数を、いろいろな入力で呼んで「引数・答え・呼んだあとの引数」を書き出す。
// Godot の tests/core_compare.gd が同じ関数を同じ引数で呼び、答えと書きかわった状態が同じかを確かめる。
// 使い方（リポジトリのルートで）：node godot/tools/core_fixtures.cjs
const fs = require("fs"), path = require("path");
const root = path.join(__dirname, "..", "..");
const C = require(path.join(root, "company-core.js"));
const W = 50, at = (x, y) => y * W + x;
function rng(seed) { let v = seed >>> 0; return () => { v += 0x6D2B79F5; let t = v; t = Math.imul(t ^ (t >>> 15), t | 1); t ^= t + Math.imul(t ^ (t >>> 7), t | 61); return ((t ^ (t >>> 14)) >>> 0) / 4294967296; }; }
const PARTS = Object.keys(C.roomParts);
// ランダムな形：入口からほり進み、ところどころにパーツを置く（こわれた形もまじる）
function randomRooms(seed, n) {
  const r = rng(seed), g = C.emptyRooms();
  let x = 0, y = Math.floor(r() * n);
  g[at(x, y)] = "entrance";
  for (let k = 0; k < n * 6; k++) {
    const d = Math.floor(r() * 4); x = Math.max(0, Math.min(n - 1, x + [1, -1, 0, 0][d])); y = Math.max(0, Math.min(n - 1, y + [0, 0, 1, -1][d]));
    if (g[at(x, y)] === "") g[at(x, y)] = r() < 0.12 ? PARTS[Math.floor(r() * PARTS.length)] : "path";
    if (r() < 0.15 && x + 1 < n && y + 1 < n) for (const c of [at(x + 1, y), at(x, y + 1), at(x + 1, y + 1)]) if (!g[c]) g[c] = "path";
  }
  // 入口とボスは1つまで
  let seenE = false, seenB = false;
  for (let i = 0; i < g.length; i++) { if (g[i] === "entrance") { if (seenE) g[i] = "path"; seenE = true; } if (g[i] === "boss") { if (seenB) g[i] = "path"; seenB = true; } }
  if (!seenB && r() < 0.8) g[at(x, y)] = "boss";
  return g;
}
function allParts() {
  const g = C.defaultRooms(), set = (x, y, v) => { g[at(x, y)] = v; };
  set(2, 9, "trap"); set(13, 6, "guard"); set(9, 13, "pit"); set(13, 12, "spring"); set(9, 5, "bench"); set(7, 13, "decor"); set(6, 6, "sign");
  for (let x = 15; x <= 17; x++) set(x, 9, "path"); set(15, 9, "door"); set(17, 9, "treasure"); set(4, 9, "key");
  set(10, 18, "secret"); set(10, 19, "treasure"); for (let y = 11; y <= 12; y++) set(7, y, "tunnel"); set(7, 12, "guard"); set(8, 12, "tunnel");
  return g;
}
function dungeon(id, kind, size, rooms, extra = {}) {
  const d = { id, name: `テスト${id}`, kind, size, terrain: ["plains", "forest", "mountain", "swamp", "coast"][id.length % 5], rooms, rocks: [], entranceWide: false, garrison: { "slime:lv1": 5, "bat:lv1": 2 }, opened: true, last: { visitors: 3 }, ...extra };
  return d;
}
function company(d, extra = {}) {
  return { outcome: "", settlement: null, turn: 5, material: 60, talksSeen: ["merchant"], remodeled: false, unlocks: { start: 1, light: 2 }, general: [], people: [{ id: "p1", licenses: ["poisonA"] }, { id: "p2", licenses: ["architect"] }, { id: "p3", licenses: [] }], dungeons: [d], ...extra };
}
// 長い配列（方眼紙など2500マス）は {"$rle":[[値,つづく数],...]} にちぢめる（Godot がもどす）
function pack(v) {
  if (Array.isArray(v)) {
    if (v.length >= 500 && v.every(x => x === null || typeof x !== "object")) { const out = []; for (const x of v) { const last = out[out.length - 1]; if (last && last[0] === x) last[1]++; else out.push([x, 1]); } return { $rle: out }; }
    return v.map(pack);
  }
  if (v && typeof v === "object") return Object.fromEntries(Object.entries(v).map(([k, x]) => [k, pack(x)]));
  return v;
}
const cases = [], copy = v => JSON.parse(JSON.stringify(v));
// 関数の引数（魔物のねだんなど）は {"$fn":名前} で書き、ここと core_compare.gd の FNS で同じ関数にする
const FNS = { price: k => k.startsWith("slime") ? 3 : 5 + k.length, power: k => k.length / 3, rand: () => 0.37 };
const isFn = v => v && typeof v === "object" && !Array.isArray(v) && Object.keys(v).length === 1 && typeof v.$fn === "string";
function call(fn, ...args) {
  const before = copy(args), live = args.map(a => isFn(a) ? FNS[a.$fn] : a);
  const result = C[fn](...live);
  cases.push(pack({ fn, args: before, result: result === undefined ? null : copy(result), after: copy(live) }));
}
const layouts = [["simple", C.simpleRooms()], ["loop", C.defaultRooms()], ["ruin", C.ruinRooms()], ["all", allParts()], ["empty", C.emptyRooms()]];
for (let i = 0; i < 30; i++) layouts.push([`random${i}`, randomRooms(1000 + i, i % 3 === 0 ? 30 : 20)]);
let n = 0;
for (const [name, rooms] of layouts) for (const kind of ["cave", "tower", "ruin"]) {
  const size = name.startsWith("random") && rooms.some((v, i) => v && (i % W >= 20 || Math.floor(i / W) >= 20)) ? 2 : (n++ % 3) + 1;
  const d = dungeon(`d${name}${kind}`, kind, size, rooms, { entranceWide: n % 2 === 0 });
  for (const fn of ["roomStats", "roomComfort", "roomDanger", "roomRating", "storeRole", "bossCare", "postMonsters", "capacity"]) call(fn, d);
  call("validRooms", rooms); call("layoutCost", rooms);
}
for (const [id, size, old] of [["d1", 1, 0], ["d7", 2, 0], ["dx", 3, 2], ["d12", 2, 1], ["cave-3", 3, 0]]) call("makeRocks", { id, size }, old);
for (const terrain of ["plains", "forest", "mountain", "swamp", "coast", "unknown"]) for (const size of [1, 2, 3]) for (const kind of ["cave", "tower", "ruin"]) call("constructionCost", terrain, size, kind);
for (const kind of ["cave", "tower", "ruin"]) for (const size of [1, 2, 3]) { const d = dungeon("dq", kind, size, C.emptyRooms(), { terrain: "forest" }); for (const to of [1, 2, 3, 4, 2.5]) call("expansionQuote", d, to, 3); call("expansionQuote", d, 3, 2); call("relocationQuote", d, "mountain"); }
// 状態を書きかえる操作：パーツを置く・おてほん・全部うめる・入口を広げる・元にもどす
const unlockSets = [{ start: 1 }, { start: 1, light: 2 }, { start: 1, light: 2, monsters: 3, comfort: 4, tricks: 5 }];
const generals = [[], ["p1"], ["p1", "p2"], ["p3", "p9"]];
for (let k = 0; k < 160; k++) {
  const r = rng(77 + k), kind = ["cave", "tower", "ruin"][k % 3], size = 1 + (k % 2);
  const base = k % 5 === 0 ? C.emptyRooms() : k % 5 === 1 ? C.simpleRooms() : k % 5 === 2 ? C.ruinRooms() : randomRooms(5000 + k, 20);
  const d = dungeon(`d${k}`, kind, size, base, { rocks: kind === "cave" ? C.makeRocks({ id: `d${k}`, size }).filter(i => !base[i]) : [] });
  const s = company(d, { material: Math.floor(r() * 40), unlocks: unlockSets[k % 3], general: generals[k % 4], outcome: k % 23 === 0 ? "目標達成" : "", settlement: k % 29 === 0 ? { month: 1 } : null, talksSeen: k % 2 ? ["merchant"] : [] });
  const parts = ["", ...PARTS, "nope"];
  for (let j = 0; j < 6; j++) {
    const index = r() < 0.1 ? Math.floor(r() * 2600) - 50 : Math.floor(r() * 25) * W + Math.floor(r() * 25);
    call("placeRoom", s, d.id, index, parts[Math.floor(r() * parts.length)]);
  }
  call("placeRoom", s, d.id, at(0, Math.floor(r() * 20)), "entrance");
  call("placeRoom", s, d.id, d.rocks[0] ?? 0, "path");
  call("templateRooms", s, d.id, ["loop", "simple", "huh"][k % 3]);
  call("resetRooms", s, k % 7 ? d.id : "none");
  call("widenEntrance", s, d.id);
  call("undoRooms", s, d.id, k % 4 ? C.simpleRooms() : [1, 2], k % 3);
  call("undoRooms", s, d.id, base, 2);
  for (const part of PARTS) call("partUnlocked", s, part);
  call("darkDungeon", s, d); call("stepReady", s, "light"); call("unlockStep", s, ["light", "monsters", "nope"][k % 3]);
}
// ===== 経済・会社・帳簿 =====
const P = { $fn: "price" }, PW = { $fn: "power" }, R = { $fn: "rand" };
for (const seed of [1, 77, 4242, 99991, 2147483000]) for (let m = 0; m <= 26; m++) {
  call("soulRates", seed, m); call("soulNews", seed, m); call("monsterNews", seed, m, (m % 9) + 1); call("monsterNews", seed, m, 0);
  for (const id of ["normal", "rainbow", "nope"]) call("soulNewsFactor", seed, m, id);
  for (const id of C.MARKET_KINDS) call("monsterMarket", seed, m, id, (seed + m) % 10);
  call("monsterMarket", seed, m, "slime");
}
call("soulNews", 5, 3.5);
for (let lv = 0; lv <= 14; lv++) { call("soulChances", lv); call("rollSoul", lv, R); call("levelCap", lv * 25); call("nextLevelCap", lv * 25); call("escapeDrop", lv, lv * 1.7); call("rankFor", lv * 40, lv * 15); }
for (const [n, r] of [[3, 2.5], [7, 0.1], [10, 7.3], [0, 30]]) call("saleCash", n, r);
call("emptySouls"); call("soulValue", [{ id: "gold", count: 3 }, { id: "normal", count: 5 }]); call("soulValue", null);
call("validSouls", C.emptySouls()); call("validSouls", [{ id: "normal", quality: "普通", count: 1 }]); call("validSouls", C.emptySouls().map((l, i) => i === 2 ? { ...l, count: -1 } : l));
const CRAFTS = [];
for (const sh of ["ring", "sword", "staff", "crown", "axe"]) for (const so of ["none", "normal", "silver", "gold", "rainbow"]) for (const co of ["red", "gold"]) { call("craftId", sh, so, co); call("craftItem", `my-${sh}-${so}-${co}`); if (sh !== "axe") CRAFTS.push(`my-${sh}-${so}-${co}`); }
for (const id of ["coins", "mimic", "relic", "my-ring-gold-blue", "x", 3]) call("itemInfo", id);
for (const v of [0, 45, 70, 80, 24, 25]) { call("ratingChange", v); call("guardedRatingChange", -0.5 + v / 100, v / 100); }
call("generalLicenseTops"); call("licenseProblems");
for (const id of [...C.LICENSE_IDS, "nope"]) call("licensePlace", id);
for (const part of ["trap", "pit", "secret", "torch"]) { call("forgeLicensed", part); for (const lv of [1, 2, 3]) call("forgeLicenseNeed", part, lv); }
for (const race of ["大スライム", "ゴブリン", "鬼族", "死霊族", "竜族", "魔族"]) { call("rollStats", race, null); call("rollStats", race, `k|${race}`); call("craftSkill", race); for (const dp of C.DEPT_IDS) call("deptSkill", dp, race); }
for (const v of ["boss", "pr", "craft", "nope"]) call("likeName", v);
// 会社
const RACES = ["大スライム", "ゴブリン", "鬼族", "死霊族", "竜族"];
const TALKS = ["merchant", "prDept", "workshop", "financeDept", "intelDept", "monsterDept", "tricks"];
function makeCompany(k) {
  const r = rng(9000 + k);
  const s = { seed: 1000 + k * 37, turn: 2 + (k % 20), maka: Math.floor(r() * 900), material: Math.floor(r() * 200), debt: k % 4 === 0 ? 30 : 0, outcome: "", settlement: null, nextId: 1, mines: [{ id: "m1", name: "鉱山", investedMaterials: 10 }], monsters: { "slime:lv1": 4, "bat:lv1": 2 }, research: { dept: k % 4 }, cumulativeProfit: Math.floor(r() * 600) - 50, scoreOpen: false,
    stats: { visitors: k % 5 ? 20 + k : 0, escaped: 9 + (k % 7), injuries: k % 3 }, map: { cities: [{ id: "c1", name: "東の街", x: 300, y: 300 }, { id: "c2", name: "西の街", x: 900, y: 500 }, { id: "c3", name: "北の都", x: 600, y: 200 }, { id: "c4", name: "港町", x: 1500, y: 900 }, { id: "c5", name: "山の村", x: 2000, y: 300 }] }, dungeons: [] };
  C.newCompany(s);
  s.lord.power = [0, 20, 70, 160, 320, 600][k % 6]; s.talksSeen = TALKS.slice(0, k % (TALKS.length + 1)); s.unlocks = { start: 1, light: 2, monsters: 3, comfort: 4, tricks: 5 };
  for (let i = 0; i < 3 + (k % 4); i++) { const race = RACES[(k + i) % 5]; const p = { id: `person-${s.nextId++}`, name: `${race}${i}`, race, level: 1 + ((k + i) % 9), xp: (k * i) % 7, injury: (k + i) % 6 === 0 ? 1 : 0, absence: 0, wage: 1 + (i % 3), stats: C.rollStats(race, `t${k}|${i}`), licenses: [[], ["boki2"], ["trapper"], ["poisonA"], ["beastkeeper"], ["boki1"], ["architect"]][(k + i) % 7], examTurn: i === 1 ? s.turn : 0, likes: C.LIKE_IDS[(k + i) % C.LIKE_IDS.length] }; s.people.push(p); }
  const kinds = ["cave", "tower", "ruin"];
  for (let j = 0; j < 1 + (k % 3); j++) {
    const kind = kinds[(k + j) % 3], size = 1 + ((k + j) % 2), rooms = kind === "ruin" ? C.ruinRooms() : [C.simpleRooms(), C.defaultRooms(), allParts()][(k + j) % 3];
    const d = { id: `d${k}-${j}`, name: `ダンジョン${j}`, kind, size, terrain: ["plains", "forest", "mountain", "swamp", "coast"][(k + j) % 5], x: 250 + j * 400 + (k % 5) * 60, y: 280 + (k % 4) * 100, rooms, rocks: kind === "cave" ? C.makeRocks({ id: `d${k}-${j}`, size }).filter(i => !rooms[i]) : [], ruinId: kind === "ruin" ? `ruin-${j}` : null, chest: { ...C.emptyChest(), coins: (k + j) % 4, sword: (k * j) % 3, mimic: k % 2, ...(k % 3 === 0 ? { "my-ring-normal-red": 2 } : {}) }, entranceWide: k % 2 === 0, opened: (k + j) % 4 !== 0, awareness: (k * 13 + j * 7) % 101, bossId: null, subBossId: null, managerId: null, investedMaterials: 50 + k, integrity: (k + j) % 5 ? 100 : 0, operatingMonths: (k + j) % 3, garrison: { "slime:lv1": 6 + k % 5, "zombie:lv1": k % 4, "ghost:lv1": k % 2, "snake:lv1": 1, "rat:lv1": k % 3 * 10 }, last: (k + j) % 3 ? { visitors: 5, satisfaction: 40 + (k * 11) % 50 } : { visitors: 0 }, threat: 3 };
    if (k % 5 === 1) d.rumorMonth = s.turn;
    s.dungeons.push(d);
  }
  return s;
}
for (let k = 0; k < 36; k++) {
  const s = makeCompany(k), ids = s.people.map(p => p.id), d0 = s.dungeons[0];
  if (k % 9 === 0) s.outcome = "目標達成！";
  call("valid", s);
  call("assign", s, ids[0], d0.id, "boss"); call("assign", s, ids[1], null, ["craft", "pr", "finance", "intel", "monster"][k % 5]); call("assign", s, ids[2], null, "general"); call("assign", s, ids[3] || ids[0], null, C.DEPT_IDS[(k + 2) % 5]);
  if (s.dungeons[1]) { call("assign", s, ids[4] || ids[1], s.dungeons[1].id, ["subBoss", "manager", "boss", "chef"][k % 4]); call("assign", s, ids[5] || ids[2], s.dungeons[1].id, "manager"); }
  call("assign", s, ids[2], null, null); call("assign", s, "person-99", d0.id, "boss");
  call("valid", s); call("derive", s);
  for (const id of [...ids, "person-99", null]) call("assignment", s, id);
  call("candidatePool", s); for (const i of [0, 2, 3, -1]) call("candidateStats", s, i);
  call("hire", s, k % 3); call("hire", s, k % 3); call("hireTaken", s, k % 3); call("hire", s, 7);
  for (const dp of [...C.DEPT_IDS, "nope"]) { call("deptHead", s, dp); call("deptEffect", s, dp); }
  call("deptWage", s); call("deptResearchCost", s); call("researchDept", s);
  for (const p of s.people.slice(0, 4)) { for (const st of C.STAT_IDS) { call("statOf", p, st); call("statBonus", p, st); } call("bossPower", p); call("licenseBooks", p); call("likesJob", p, "boss"); for (const L of C.LICENSE_IDS) { call("examEligible", p, L); call("examChance", p, L); call("canExam", s, p, L); } call("takeExam", s, p.id, C.LICENSE_IDS[k % C.LICENSE_IDS.length]); call("train", s, p.id); }
  call("bossPower", null); call("statOf", null, "str");
  call("generalOpen", s); call("licenseReady", s);
  for (const part of ["trap", "pit", "secret"]) { call("forgeLicenseMax", s, part); call("forgeQuote", s, part); call("canForge", s, part); call("forgePart", s, part); }
  s.soulLots[0].count = 12; s.soulLots[1].count = 5; s.soulLots[2].count = k % 3;
  call("craftHead", s); call("craftLevel", s);
  for (const id of CRAFTS.filter((_, i) => i % 7 === k % 7)) { call("canCraft", s, C.craftItem(id).shape, C.craftItem(id).soul); call("fillChest", s, d0.id, id, 1 + (k % 3)); }
  for (const it of ["coins", "relic", "mimic", "nope"]) call("fillChest", s, d0.id, it, [1, 3, 0, 1000][k % 4]);
  call("craftGrow", s, 7);
  for (const d of s.dungeons) { for (const fn of ["chestCount", "chestGoods", "chestLure", "awarenessFactor", "demolitionQuote"]) call(fn, d); call("chestCost", d.chest); call("chestFame", d.chest); call("chestText", d.chest); call("chestItemsFor", d.chest); call("validChest", d.chest); call("salary", s, d); call("subBossPower", s, d); call("managerUpkeep", s, d); call("rivalLair", s, d); call("rivalFactor", s, d); call("monsterEffects", d, 3 + (k % 6), null, PW); call("updateAwareness", d, k % 3, k % 4, 60 + k % 30); call("takeFromChest", d, 1 + (k % 3)); }
  call("chestText", {}); call("validChest", { coins: 1 }); call("validChest", { ...C.emptyChest(), wow: 1 });
  call("followers", s); call("updateRank", s); call("rankPowerFactor", s); call("monthTheme", s); call("monthTheme", s, 2); call("monthTheme", s, 9 + k); call("rival", s); call("roleSynergy", s);
  call("absorbSouls", s, "normal", 3); call("absorbSouls", s, "silver", 99); call("absorbSouls", s, "gold", 1);
  call("spreadRumor", s, d0.id, s.turn); call("spreadRumor", s, d0.id, s.turn); call("surveyTown", s, s.turn); call("surveyTown", s, s.turn);
  call("scenario", s); call("goals", s); call("gradeBreakdown", s); call("gradeRank", C.gradeBreakdown(s)); call("closingMonth", s, s.turn); call("closingMonth", s, 12); call("continueScenario", s);
  call("expand", s, d0.id, 2, 3); call("expand", s, d0.id, 3, 3);
  call("relocate", s, d0.id, { reachable: true, blocked: false, x: 500, y: 400, terrain: "forest" }); call("relocate", s, d0.id, { reachable: true, x: -1, y: 400, terrain: "forest" });
  // 帳簿
  call("balanceSheet", s, P); call("newBooks", s, P); call("bookSnap", s, P);
  s.books.buildings = { [d0.id]: 120 + k, m1: 33.3 }; s.books.pl = { soulGain: 40, upkeep: -12.4, other: 2 }; s.books.cf = { soulGain: 30, capex: -20, borrow: 10 };
  call("postBooks", s, "upkeep", { equity: 100, cash: 50, debt: 0 }, { equity: 90.5, cash: 41, debt: 5 }); call("postBooks", s, "monsterBuy", { equity: 100, cash: 50, debt: 0 }, { equity: 98, cash: 40, debt: 0 }); call("postBooks", s, "absorb", { equity: 100, cash: 50, debt: 0 }, { equity: 70, cash: 50, debt: 0 }); call("postBooks", s, "nope", { equity: 1, cash: 1, debt: 0 }, { equity: 2, cash: 2, debt: 0 });
  call("bookMonsterBuy", s, "slime:lv1", 12); call("bookMonsterBuy", s, "Bad!", 3); call("bookMonsterBuy", s, "bat:lv1", 0);
  call("depreciate", s); call("validBooks", s.books); call("closeBooks", s, s.turn, P); call("validBooks", s.books);
  call("valid", s);
  call("demolish", s, s.dungeons[s.dungeons.length - 1].id, "dungeon"); call("demolish", s, "m1", "mine"); call("demolish", s, "nope", "dungeon");
  // こわれたセーブ
  const bad = makeCompany(k); const breakers = [x => { x.people[0].id = "p1"; }, x => { x.lord.rank = 9; }, x => { x.talksSeen.push("bad-name"); }, x => { x.dungeons[0].awareness = 120; }, x => { x.depts.pr = "person-77"; }, x => { x.general = ["person-1"]; x.talksSeen = []; }, x => { x.hired.taken = [0, 0]; }, x => { x.crafted = ["my-axe-none-red"]; }, x => { x.dungeons[0].rumorMonth = -1; }, x => { x.people[0].name = "<b>"; }, x => { x.people[1].stats.str = 11; }, x => { delete x.depts.monster; }];
  breakers[k % breakers.length](bad); call("valid", bad);
}
// 試験と、しかけをきたえる（受かる・きたえられる道もためす）
for (let k = 0; k < 30; k++) {
  const s = makeCompany(k + 100);
  s.talksSeen = [...TALKS]; s.maka = 2000; s.material = 300; s.soulLots[0].count = 20; s.soulLots[1].count = 10;
  s.people.forEach(p => { p.injury = 0; p.licenses = []; p.examTurn = 0; });
  const [a, b, c] = s.people;
  b.race = ["鬼族", "竜族", "ゴブリン", "死霊族"][k % 4];
  call("assign", s, b.id, null, "craft"); call("assign", s, a.id, null, "general");
  for (let t = 0; t < 4; t++) {
    s.turn += 1;
    for (const p of s.people) for (const L of C.LICENSE_IDS) if (C.examEligible(p, L)) { call("takeExam", s, p.id, L); break; }
    for (const part of ["trap", "pit", "secret"]) call("forgePart", s, part);
  }
  call("valid", s);
}
call("newCompany", { nextId: 5 }); call("emptyDepts"); call("emptyForge"); call("validForge", { trap: 1, pit: 2, secret: 0 }); call("validForge", { trap: 3, pit: 0, secret: 0 }); call("validForge", { trap: 0, pit: 0 });
call("bookStatements", { equity: 100 }, { equity: 151.4 }, { soulGain: 60.4, upkeep: -10.2, fx: 1.5, other: 3 }, { soulGain: 50.2, upkeep: -10, capex: -30, borrow: 20 }, 0.6, 80, 115);
call("validBooks", null); call("validBooks", { capital: 1 });
fs.writeFileSync(path.join(__dirname, "..", "tests", "core_fixtures.json"), JSON.stringify({ cases }));
console.log(`${cases.length}件の呼び出しを書き出しました`);
