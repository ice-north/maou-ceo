// 月の流れを JS で何か月も遊び、操作ごとの「答え」と「あとの状態」を書き出す（Godot の tests/month_compare.gd がくり返して比べる）。
// ゲームの全部のスクリプトを DOM なしで読み（audit.test.cjs と同じ）、決まった遊び方で操作する。
// 使い方（リポジトリのルートで）：node godot/tools/month_fixtures.cjs
"use strict";
const fs = require("fs"), vm = require("vm"), path = require("path");
const root = path.join(__dirname, "..", "..");
const files = ["company-core.js", "company-storage.js", "dungeon-sim.js", "company-ui.js", "ui-icons.js", "world-gen.js", "game.js", "experience.js", "story-text.js", "story-view.js", "patrol-core.js", "pixel-sprites.js", "patrol-view.js", "rooms-view.js", "books-view.js", "workshop-view.js", "depts-view.js", "management.js"];
const storage = new Map();
const context = vm.createContext({ console, localStorage: { getItem: k => storage.get(k) || null, setItem: (k, v) => storage.set(k, v), removeItem: k => storage.delete(k) } });
vm.runInContext(files.map(f => fs.readFileSync(path.join(root, f), "utf8")).join("\n"), context);
const run = (code) => vm.runInContext(code, context);

// 長い配列（方眼紙など）は {"$rle":[[値,つづく数],...]} にちぢめる
function pack(v) {
  if (Array.isArray(v)) {
    if (v.length >= 500 && v.every(x => x === null || typeof x !== "object")) { const out = []; for (const x of v) { const last = out[out.length - 1]; if (last && last[0] === x) last[1]++; else out.push([x, 1]); } return { $rle: out }; }
    return v.map(pack);
  }
  if (v && typeof v === "object") { const o = {}; for (const k of Object.keys(v)) o[k] = pack(v[k]); return o; }
  return v;
}
const clean = (v) => v === undefined ? null : pack(JSON.parse(JSON.stringify(v)));
// 地図は最初に1回だけくらべる。見た目だけの値（view）はくらべない
const snap = () => clean(run(`JSON.parse(JSON.stringify(state,(k,v)=>k==="map"||k==="view"?undefined:v))`));

const games = [];
// 遊び方：plain＝ふつう、grow＝素材を買って2つ目（廃墟か塔）と鉱山を建てる・戦って守る、poor＝お金を使いすぎてあと払いがふえる
for (const [seed, style] of [[11, "plain"], [4242, "grow"], [90210, "plain"], [777777, "grow"], [123457, "poor"], [31337, "grow"], [2024, "poor"]]) {
  const ops = [];
  const S = () => run("state");
  const D = (i = 0) => S().dungeons[i];
  // op：game＝ゲームの関数、core＝CompanyCore の関数（state を先頭に）、set＝状態に直接書く、seen＝物語の場面を見た
  const rec = (op, name, args, fn) => { const result = fn(); ops.push({ op, name, args: clean(args), result: clean(result), after: snap() }); return result; };
  const game = (name, ...args) => rec("game", name, args, () => context[name](...args.map(a => a && a.$d ? S().dungeons.find(d => d.id === a.$d) : a)));
  const core = (name, ...args) => rec("core", name, args, () => run("CompanyCore")[name](S(), ...args));
  const set = (key, value) => rec("set", key, [value], () => { const parts = key.split("."); let o = S(); while (parts.length > 1) o = o[parts.shift()]; o[parts[0]] = JSON.parse(JSON.stringify(value)); });
  const seen = (id) => rec("seen", id, [], () => { if (!S().talksSeen.includes(id)) S().talksSeen.push(id); });
  const dref = (d) => ({ $d: d.id });

  run(`state = initialState(${seed}); saveReady = false;`);
  const start = { seed, map: clean(S().map), state: snap() };
  // 建てる場所：街のまわりで、道がつながり、ほかの施設から55以上はなれた所
  const site = (skip = 0) => {
    for (const c of S().map.cities.slice(skip)) for (const r of [100, 130, 160]) for (let a = 0; a < 12; a++) {
      const p = { x: Math.round(c.x + Math.cos(a / 12 * Math.PI * 2) * r), y: Math.round(c.y + Math.sin(a / 12 * Math.PI * 2) * r) };
      if (!context.isLand(p) || !context.cityAccess(p.x, p.y)) continue;
      if ([...S().dungeons, ...S().mines, ...S().map.cities].some(f => context.distance(f, p) < 55)) continue;
      return p;
    }
    return null;
  };
  const restock = (d) => {
    const key = "slime:lv1", cap = context.dungeonCapacity(d), have = context.totalGarrison(d);
    if (have < cap / 2) { const n = Math.min(cap - have, 8); if ((S().monsters[key] || 0) < n) game("buyMonsters", key, n); game("deployMonsters", dref(d), key, Math.min(n, S().monsters[key] || 0)); }
    if (run("CompanyCore").chestGoods(d) < 3) game("placeTreasure", dref(d), seed % 2 ? "coins" : "potion", 3);
  };
  set("build", { type: "dungeon", kind: "cave", size: 1, armed: true, relocateId: null });
  game("buildAt", site());
  const d0 = D();
  core("templateRooms", d0.id, "simple");
  game("buyMonsters", "slime:lv1", 6);
  game("deployMonsters", dref(D()), "slime:lv1", 10);
  game("placeTreasure", dref(D()), "coins", 4);
  game("openDungeon", dref(D()));
  game("forecastMonth", dref(D()));
  if (style === "grow") set("dungeons.0.retreat", "fight");
  for (let m = 1; m <= 20 && !S().outcome; m++) {
    game("advanceMonth");
    if (S().eventOpen) { game("resolveStoryEvent", (seed + m) % 2); game("advanceMonth"); }
    if (!S().settlement) break;
    if (m === 1) core("unlockStep", "light");
    if (m === 2) seen("merchant");
    if (m === 3) core("unlockStep", "monsters");
    if (m === 4) seen("prDept");
    if (m >= 2) {
      const lots = S().soulLots.filter(l => l.count > 0);
      if (lots[0]) game("tradeSoul", lots[0].id, Math.ceil(lots[0].count / 2));
      if (lots[1]) core("absorbSouls", lots[1].id, 1);
    }
    if (m >= 5 && m % 2) { core("spreadRumor", D().id, S().settlement ? S().turn : S().turn); core("surveyTown", S().turn); }
    game("finishSettlement");
    if (S().settlement) game("autoSettle");
    if (S().settlement) game("finishSettlement");
    if (S().outcome && run("CompanyCore").goals(S()).won && S().scenarioId === "starter") core("continueScenario");
    if (S().outcome) break;
    for (const d of S().dungeons) if (d.opened) restock(d);
    if (m === 5) { core("hire", 0); const p = S().people[S().people.length - 1]; if (p) core("assign", p.id, null, "pr"); }
    if (m === 6) { game("researchMonsters", "type"); game("buyMonsters", "rat:lv1", 4); game("deployMonsters", dref(D()), "rat:lv1", 4); }
    if (style === "poor") { game("buyMonsters", "slime:lv1", Math.max(1, Math.floor(S().maka / 2))); game("buyMaterials", Math.min(999, Math.max(1, S().maka))); }
    if (style === "grow" && m === 3) { set("build", { type: "mine", kind: "cave", size: 1, armed: true, relocateId: null }); game("buildAt", site(1)); }
    if (style === "grow" && m === 6) { if (S().material < 260) game("buyMaterials", Math.max(1, Math.min(S().maka - 10, 260 - S().material))); }
    if (style === "grow" && m === 9) { game("researchMonsters", "level"); game("researchMonsters", "demon"); }
    if (m === 7 && S().material > 120) {
      const ruin = S().map.ruins.find(r => !S().dungeons.some(d => d.ruinId === r.id));
      const p = style === "grow" && seed % 2 === 0 && ruin ? { x: ruin.x, y: ruin.y } : site(3);
      if (p) {
        set("build", { type: "dungeon", kind: style === "grow" ? (seed % 2 === 0 ? "ruin" : "tower") : "cave", size: 1, armed: true, relocateId: null });
        game("buildAt", p);
        const d = S().dungeons[S().dungeons.length - 1];
        if (d && d !== D()) { if (d.kind !== "ruin") core("templateRooms", d.id, "loop"); if (!d.bossId) { core("hire", 1); const b = S().people[S().people.length - 1]; core("assign", b.id, d.id, "boss"); } restock(d); game("openDungeon", dref(d)); }
      }
    }
    if (m === 8) { game("buyMaterials", 20); const i = D().rooms.indexOf("path"); if (i >= 0) core("placeRoom", D().id, i, "torch"); }
    if (m === 9 && D().bossId) core("train", D().bossId);
    if (m === 10) game("repairDungeon", dref(D()));
    if (m % 3 === 0) game("forecastMonth", dref(D()));
  }
  games.push({ start, ops });
  console.log(`種${seed}：操作${ops.length}、${S().turn - 1}か月、ダンジョン${S().dungeons.length}、魔貨${S().maka}、${S().outcome || "続く"}`);
}
const out = path.join(__dirname, "..", "tests", "month_fixtures.json");
fs.writeFileSync(out, JSON.stringify({ games }));
console.log(`${out} に書きました（${(fs.statSync(out).size / 1e6).toFixed(1)}MB）`);
