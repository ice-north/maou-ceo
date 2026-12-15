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
function call(fn, ...args) {
  const before = copy(args), live = copy(args);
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
fs.writeFileSync(path.join(__dirname, "..", "tests", "core_fixtures.json"), JSON.stringify({ cases }));
console.log(`${cases.length}件の呼び出しを書き出しました`);
