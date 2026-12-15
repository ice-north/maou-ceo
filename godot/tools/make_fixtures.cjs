// 本物の JS（company-core.js・dungeon-sim.js）で、いくつかのダンジョンを歩かせた結果を書き出す。
// Godot の tests/compare.gd が同じ入力で歩かせて、1歩ずつ同じになるかを確かめる。
// 使い方（リポジトリのルートで）：node godot/tools/make_fixtures.cjs
const fs = require("fs"), path = require("path");
const root = path.join(__dirname, "..", "..");
const C = require(path.join(root, "company-core.js")), Sim = require(path.join(root, "dungeon-sim.js"));
const W = 50, at = (x, y) => y * W + x;
// なんでも入りの形：見張り・ワナ・落とし穴・隠し扉・鍵と扉・泉・休けい所・かざり・道しるべ・抜け道
function allParts() {
  const g = C.defaultRooms(), set = (x, y, v) => { g[at(x, y)] = v; };
  set(2, 9, "trap"); set(13, 6, "guard"); set(9, 13, "pit"); set(13, 12, "spring"); set(9, 5, "bench"); set(7, 13, "decor"); set(6, 6, "sign");
  for (let x = 15; x <= 17; x++) set(x, 9, "path"); set(15, 9, "door"); set(17, 9, "treasure"); set(4, 9, "key");
  set(10, 18, "secret"); set(10, 19, "treasure");
  for (let y = 11; y <= 12; y++) set(7, y, "tunnel"); set(7, 12, "guard"); set(8, 12, "tunnel");
  return g;
}
const layouts = [
  { name: "一本道", kind: "cave", rooms: C.simpleRooms() },
  { name: "バイパスつき", kind: "cave", rooms: C.defaultRooms() },
  { name: "廃墟", kind: "ruin", rooms: C.ruinRooms() },
  { name: "塔", kind: "tower", rooms: C.defaultRooms(), wide: true },
  { name: "なんでも入り", kind: "cave", rooms: allParts() },
];
const cases = [];
for (const lay of layouts) for (const [level, seed, monster, boss, chest, forge, dark] of [
  [1, 11, 6, 1, { coins: 2, potion: 1 }, null, false],
  [3, 2024, 14, 3, { coins: 1, sword: 2, mimic: 1 }, { trap: 1, pit: 2, secret: 1 }, false],
  [6, 987654321, 30, 5, { blade: 1, relic: 1, potion: 2, mimic: 2 }, null, false],
  [2, 7, 8, 1, { coins: 3 }, null, true],
]) {
  const d = { kind: lay.kind, size: "small", rooms: lay.rooms, entranceWide: Boolean(lay.wide) };
  const comfort = C.roomComfort(d);
  const input = { rooms: lay.rooms, cols: 20, rows: 20, comfort, visitors: 40, level, monsterPower: monster, bossPower: boss, chest, items: C.chestItemsFor(chest), forge, seed, dark };
  const r = Sim.run(input);
  cases.push({
    name: `${lay.name} Lv${level}${dark ? " 暗い" : ""}`, kind: lay.kind, wide: Boolean(lay.wide), rooms: lay.rooms, level, seed, monsterPower: monster, bossPower: boss, chest, forge, dark,
    problem: C.roomStats(d).problem,
    comfort: { stress: comfort.stress, lit: comfort.lit, easy: comfort.easy, blind: comfort.blind, entranceStress: comfort.entranceStress, joyFactor: comfort.joyFactor },
    result: { counts: r.counts, avgStress: r.avgStress, wins: r.wins, mimicFalls: r.mimicFalls, sample: Sim.sample(r), issues: Sim.issues(r, lay.rooms), flow: Sim.flow(r), bossDown: r.bossDown, bossReached: r.bossReached, mood: Sim.mood(r.counts),
      adventurers: r.adventurers.map(a => ({ type: a.type, level: a.level, outcome: a.outcome, loot: a.loot, back: a.back, steps: a.steps })) },
  });
}
fs.writeFileSync(path.join(__dirname, "..", "tests", "fixtures.json"), JSON.stringify({ items: Object.fromEntries(Object.keys(C.chestItemsFor({ coins: 1, potion: 1, sword: 1, blade: 1, relic: 1, mimic: 1 })).map(k => [k, C.itemInfo(k)])), cases }));
console.log(`${cases.length}件、${cases.reduce((n, c) => n + c.result.adventurers.reduce((m, a) => m + a.steps.length, 0), 0)}歩を書き出しました`);
