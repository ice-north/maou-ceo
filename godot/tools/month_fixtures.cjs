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

// 巡回観察の記録：入力（patrolInput）・再生計画（PatrolCore.plan）・いくつかの時刻での魔物の場所と体力
function patrolRecord(d, report, walk) {
  const input = context.patrolInput(d, report, walk), plan = run("PatrolCore").plan(input);
  const probes = [];
  for (const f of [0, 0.13, 0.37, 0.5, 0.71, 0.9, 1.01]) {
    const time = plan.duration * f;
    probes.push({ time, at: plan.monsters.map(m => run("PatrolCore").monsterAt(m, time)), hp: Object.keys(plan.fights).concat(["boss", "nobody"]).map(id => [id, run("PatrolCore").unitHp(plan, id, time)]) });
  }
  const out = JSON.parse(JSON.stringify(plan));
  out.map.idOf = Object.fromEntries(plan.map.idOf);
  return { id: d.id, input: clean(input), plan: clean(out), probes };
}
// こわしたセーブ（保存の形を1か所ずつこわす）。検証の答えを JS と Godot でくらべる
const MUTATIONS = [
  { path: [] }, { path: ["seed"], value: -1 }, { path: ["seed"], value: 1.5 }, { path: ["turn"], value: 0 }, { path: ["turn"], value: 999 }, { path: ["maka"], value: "5" }, { path: ["material"], value: null },
  { path: ["monsters", "bogus:lv1"], value: 1 }, { path: ["monsters", "slime:lv9"], value: 1 }, { path: ["monsters", "slime:lv2"], value: 3 }, { path: ["research", "extra"], value: 1 }, { path: ["build", "kind"], value: "castle" }, { path: ["build", "size"], value: 4 },
  { path: ["view", "scale"], value: 5 }, { path: ["map", "lands"], value: [] }, { path: ["map", "cities", 0, "name"], value: "<b>" }, { path: ["map", "ruins", 0, "id"], value: "ruin-x" }, { path: ["map", "terrainMarks", 0, "terrain"], value: "moon" },
  { path: ["dungeons", 0, "floors"], value: 1 }, { path: ["dungeons", 0, "rating"], value: 0 }, { path: ["dungeons", 0, "last", "reason"], value: 5 }, { path: ["dungeons", 0, "last", "visitors"], value: "x" }, { path: ["dungeons", 0, "retreat"], value: "run" },
  { path: ["dungeons", 0, "lastWalk"], value: [{}] }, { path: ["dungeons", 0, "integrity"], value: 4 }, { path: ["dungeons", 0, "story", "months"], value: 1.5 }, { path: ["dungeons", 0, "reviews"], value: [{ month: 1, level: 1, stars: 6, text: "a" }] },
  { path: ["dungeons", 0, "reviews"], value: [{ month: 1, level: 1, stars: 3, text: "よい" }] }, { path: ["dungeons", 0, "ruinId"], value: "ruin-0" },
  { path: ["log"], value: Array(101).fill("a") }, { path: ["log", 0], value: "<x>" }, { path: ["settlement"], del: true }, { path: ["settlement"], value: { month: 0 } }, { path: ["tutorial", "built"], value: 1 }, { path: ["outcome"], value: null },
  { path: ["debt"], value: -1 }, { path: ["cashSalesOpening"], value: 1e9 }, { path: ["cumulativeProfit"], value: -2e9 }, { path: ["saleDraft", "x"], value: 1.5 }, { path: ["saleDraft", "x"], value: 2 },
  { path: ["lastCashReport"], value: { month: 30, opening: 0, income: 0, spent: 0, closing: 0, change: 0 } }, { path: ["lastCashReport"], value: { month: 3, opening: 0, income: 0, spent: 0, closing: 0, change: -5 } },
  { path: ["stats", "visitors"], value: -1 }, { path: ["eventHistory"], value: [{ month: 1, id: "nope", choice: 0 }] }, { path: ["monthEffect"], value: { visitors: 2, level: 0 } }, { path: ["monthEffect"], value: { visitors: 1, level: 2 } }, { path: ["monthEffect"], del: true },
  { path: ["people", 0, "name"], value: "a<b" }, { path: ["lord", "rank"], value: 99 }, { path: ["talksSeen"], value: ["bad id!"] }, { path: ["books"], value: null }, { path: ["rescueUsed"], value: 0 }, { path: ["soulLots"], value: "x" },
];
const games = [];
// 遊び方：plain＝ふつう、grow＝素材を買って2つ目（廃墟か塔）と鉱山を建てる・戦って守る、poor＝お金を使いすぎてあと払いがふえる
for (const [seed, style] of [[11, "plain"], [4242, "grow"], [90210, "plain"], [777777, "grow"], [123457, "poor"], [31337, "grow"], [2024, "poor"]]) {
  const ops = [];
  const S = () => run("state");
  const D = (i = 0) => S().dungeons[i];
  // op：game＝ゲームの関数、core＝CompanyCore の関数（state を先頭に）、set＝状態に直接書く、seen＝物語の場面を見た
  const rec = (op, name, args, fn) => {
    const result = fn(), entry = { op, name, args: clean(args), result: clean(result), after: snap(), valid: context.validCompany(S()),
      // 物語：条件がそろって まだ見ていない会話・月末の上に出せる会話・ミルカの簿記メモ
      talks: run("TALKS.filter(t=>!state.talksSeen.includes(t.id)&&(!state.outcome||t.rank)&&t.when(state)).map(t=>t.id)"),
      memo: run("monthMemoId(state,state.monthReport)") };
    // 巡回観察：月を進めたら先月の記録、予想ならその答えで、巡回の入力と再生計画を作る
    if (name === "advanceMonth") entry.patrol = S().dungeons.filter(d => d.lastWalk.length).map(d => patrolRecord(d, d.last, d.lastWalk));
    if (name === "forecastMonth" && result) entry.patrol = [patrolRecord(args[0].$d ? S().dungeons.find(d => d.id === args[0].$d) : args[0], result)];
    ops.push(entry); return result;
  };
  // 保存のたしかめ：保存する形（snapshot）と、こわしたセーブを検証がはねるか
  const saveRecord = () => {
    const snapState = run("CompanyStorage").snapshot(S());
    const results = MUTATIONS.map(m => { const c = JSON.parse(JSON.stringify(snapState)); let o = c; for (const k of m.path.slice(0, -1)) { if (o == null || typeof o !== "object") return null; o = o[k]; } if (o == null || typeof o !== "object") return null; const last = m.path[m.path.length - 1]; if (m.del) delete o[last]; else o[last] = m.value; let ok; try { ok = context.validCompany(c); } catch { ok = false; } return ok; });
    const noMap = JSON.parse(JSON.stringify(snapState, (k, v) => k === "map" ? undefined : v));
    return { snapshot: clean(noMap), mutations: results };
  };
  const game = (name, ...args) => rec("game", name, args, () => context[name](...args.map(a => a && a.$d ? S().dungeons.find(d => d.id === a.$d) : a)));
  const core = (name, ...args) => rec("core", name, args, () => run("CompanyCore")[name](S(), ...args));
  const set = (key, value) => rec("set", key, [value], () => { const parts = key.split("."); let o = S(); while (parts.length > 1) o = o[parts.shift()]; o[parts[0]] = JSON.parse(JSON.stringify(value)); });
  const seen = (id) => rec("seen", id, [], () => { if (!S().talksSeen.includes(id)) S().talksSeen.push(id); });
  // 会話を見終えた（とじた）ときと同じ：見たことを残し、パーツの段階を開け、あとの処理
  const talk = (id) => rec("talk", id, [], () => { const t = run("TALKS").find(t => t.id === id); S().talksSeen.push(id); if (t.unlock) run("CompanyCore").unlockStep(S(), t.unlock); if (t.after) t.after(S()); });
  const talksNow = () => { for (let i = 0; i < 4; i++) { const t = run("pendingTalk()"); if (!t) break; talk(t.id); } };
  const dref = (d) => ({ $d: d.id });

  run(`state = initialState(${seed}); saveReady = false; state.introSeen = true;`);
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
  if (style === "grow") set("dungeons.0.retreat", "hold");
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
    talksNow();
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
    if (m === 4 || m === 9) ops[ops.length - 1].save = saveRecord();
  }
  ops[ops.length - 1].save = saveRecord();
  games.push({ start, ops });
  console.log(`種${seed}：操作${ops.length}、${S().turn - 1}か月、ダンジョン${S().dungeons.length}、魔貨${S().maka}、${S().outcome || "続く"}`);
}
const out = path.join(__dirname, "..", "tests", "month_fixtures.json");
fs.writeFileSync(out, JSON.stringify({ games, mutations: MUTATIONS }));
console.log(`${out} に書きました（${(fs.statSync(out).size / 1e6).toFixed(1)}MB）`);
