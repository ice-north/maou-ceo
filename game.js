"use strict";

const WORLD_W = 2400;
const WORLD_H = 1400;
// 街の数と、街どうしの間（広くあけて、ダンジョンを建てる場所をふやす）
const CITY_COUNT = 12, CITY_GAP = 240;
const SVG_NS = "http://www.w3.org/2000/svg";
// 世界地図は「ななめ上から見下ろす」形で描く。地面は縦を TILT 倍につぶし、山・木・街・ダンジョンは立てて描く。
// 陸のふちには CLIFF の厚み（がけ）をつける。保存する座標（x,y）は真上から見た世界の座標のまま
const TILT = 0.62, CLIFF = 12, MAP_H = Math.round(WORLD_H * TILT + CLIFF + 30);
function screenY(y) { return y * TILT; }
// 陸かどうかを速く調べる方眼（landRaster）の大きさと、作ったものの置き場
const LAND_CELL = 8;
const landRasters = new WeakMap();

const RUIN_NAMES = ["古い砦", "忘れられた塔", "石の神殿"];
const TERRAIN = {
  plains: { name: "平地", cost: 1.8, visitors: 1.12, danger: 1.2 },
  forest: { name: "森", cost: 0.92, visitors: 0.86, danger: 0.9 },
  mountain: { name: "山地", cost: 0.62, visitors: 0.64, danger: 0.72 },
  swamp: { name: "湿地", cost: 1.08, visitors: 0.58, danger: 0.76 },
  coast: { name: "海岸", cost: 1.15, visitors: 0.95, danger: 0.95 },
};

// 雑魚の魔物（配置する消耗品）。研究「種類研究」で上から順にふえる。強いほど1匹が高く、力あたりの値段も少し高い（ユーザー指示：種類をふやし、コストも高く）
const MONSTERS = [
  { id: "slime", name: "スライム", cost: 2, power: 1 },
  { id: "rat", name: "大ネズミ", cost: 3, power: 1.1 },
  { id: "bat", name: "コウモリ", cost: 4, power: 1.25 },
  { id: "snake", name: "ヘビ", cost: 5, power: 1.55 },
  { id: "spider", name: "大グモ", cost: 7, power: 1.8 },
  { id: "zombie", name: "ゾンビ", cost: 9, power: 2.1 },
  { id: "skeleton", name: "スケルトン", cost: 12, power: 2.8 },
  { id: "ghost", name: "ゴースト", cost: 16, power: 3.3 },
  { id: "gargoyle", name: "ガーゴイル", cost: 22, power: 4.2 },
];

const MAX_MONSTER_LEVEL = 5;


const NAMES = [
  "アルディア",
  "ベリン",
  "カルミア",
  "ドルセン",
  "エルウッド",
  "ファルク",
  "グレンナ",
  "ハーヴィク",
  "イストラ",
  "ジュノ",
  "カルテン",
  "リス",
  "モルディア",
  "ネヴィス",
  "オルタ",
  "ヴァレン",
  "セリア",
  "ラグナ",
];

const els = typeof document==="undefined"?{}:{
  map: document.getElementById("map"),
  tooltip: document.getElementById("tooltip"),
  statusGrid: document.getElementById("statusGrid"),
  log: document.getElementById("log"),
  detailPanel: document.getElementById("detailPanel"),
  detailTitle: document.getElementById("detailTitle"),
  detailBody: document.getElementById("detailBody"),
  closeDetailBtn: document.getElementById("closeDetailBtn"),
  sellSoulsBtn: document.getElementById("sellSoulsBtn"),
  nextMonthBtn: document.getElementById("nextMonthBtn"),
  resetBtn: document.getElementById("resetBtn"),
  buildTypeDungeon: document.getElementById("buildTypeDungeon"),
  buildTypeMine: document.getElementById("buildTypeMine"),
  sizeChoices: document.getElementById("sizeChoices"),
  startBuildBtn: document.getElementById("startBuildBtn"),
  buildHint: document.getElementById("buildHint"),
  researchPanel: document.getElementById("researchPanel"),
};

let state = initialState();

function mulberry32(seed) {
  let value = seed >>> 0;
  return () => {
    value += 0x6D2B79F5;
    let t = value;
    t = Math.imul(t ^ (t >>> 15), t | 1);
    t ^= t + Math.imul(t ^ (t >>> 7), t | 61);
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  };
}

function clamp(value, min, max) {
  return Math.max(min, Math.min(max, value));
}

function distance(a, b) {
  return Math.hypot(a.x - b.x, a.y - b.y);
}

function pointInPolygon(point, polygon) {
  let inside = false;
  for (let i = 0, j = polygon.length - 1; i < polygon.length; j = i++) {
    const xi = polygon[i].x;
    const yi = polygon[i].y;
    const xj = polygon[j].x;
    const yj = polygon[j].y;
    const intersect = yi > point.y !== yj > point.y && point.x < ((xj - xi) * (point.y - yi)) / (yj - yi) + xi;
    if (intersect) inside = !inside;
  }
  return inside;
}

function polygonPath(points) {
  return points.map((p, index) => `${index ? "L" : "M"}${p.x.toFixed(1)} ${p.y.toFixed(1)}`).join(" ") + " Z";
}

function polygonArea(points) {
  return Math.abs(WorldGen.area(points));
}

// 陸地の中で、ふちから離れた点をえらぶ（rng は乱数）
function randomPointOn(land, rng, test, tries = 300) {
  const xs = land.map((p) => p.x), ys = land.map((p) => p.y);
  const box = { x0: Math.min(...xs), x1: Math.max(...xs), y0: Math.min(...ys), y1: Math.max(...ys) };
  for (let t = 0; t < tries; t++) {
    const p = { x: Math.round(box.x0 + rng() * (box.x1 - box.x0)), y: Math.round(box.y0 + rng() * (box.y1 - box.y0)) };
    if (pointInPolygon(p, land) && test(p)) return p;
  }
  return null;
}

function generateMap(seed) {
  const rng = mulberry32(seed);
  // 陸の形は、高さの場の「海面より上」の輪郭（大陸5つ＋島）
  const lands = WorldGen.lands(seed, WORLD_W, WORLD_H);
  const terrain = (p) => terrainAt(p.x, p.y, lands, seed);
  const city = (p) => !["mountain", "swamp"].includes(terrain(p)) && p.x > 90 && p.x < WORLD_W - 140 && p.y > 80 && p.y < WORLD_H - 80;

  // 街：大きい陸ほど多く。首都は大きい2つの陸に1つずつ
  const cities = [];
  const addCity = (p, capital) => cities.push({
    id: `city-${cities.length + 1}`, name: NAMES[cities.length], x: Math.round(p.x), y: Math.round(p.y),
    size: capital ? 95 + Math.round(rng() * 18) : 35 + Math.round(rng() * 44), capital,
  });
  const spaced = (gap) => (p) => city(p) && cities.every((c) => distance(c, p) >= gap);
  const big = lands.filter((land) => polygonArea(land) > 30000);
  const inland = (p) => spaced(220)(p) && seaDistance(p.x, p.y, lands) > 90 && p.x > 220 && p.x < WORLD_W - 320;
  big.slice(0, 2).forEach((land) => { const p = randomPointOn(land, rng, inland) || randomPointOn(land, rng, spaced(220)); if (p) addCity(p, true); });
  big.slice(2).forEach((land) => { const p = randomPointOn(land, rng, spaced(220)); if (p) addCity(p, false); });
  const weights = big.map(polygonArea), total = weights.reduce((a, b) => a + b, 0);
  // 街は12。街と街の間を広くあけて、ダンジョンを建てやすい場所をふやす（ユーザー指示）
  for (let attempts = 0; cities.length < CITY_COUNT && attempts < 600; attempts++) {
    let pick = rng() * total, land = big[0];
    for (let i = 0; i < big.length; i++) { pick -= weights[i]; if (pick <= 0) { land = big[i]; break; } }
    const p = randomPointOn(land, rng, spaced(CITY_GAP), 20);
    if (p) addCity(p, false);
  }

  const resources = [];
  for (let attempts = 0; resources.length < 28 && attempts < 1400; attempts++) {
    const p = { x: 60 + rng() * (WORLD_W - 120), y: 60 + rng() * (WORLD_H - 120) };
    if (!isLand(p, lands)) continue;
    if (resources.some((r) => distance(r, p) < 70) || cities.some((c) => distance(c, p) < 40)) continue;
    resources.push({
      id: `resource-${resources.length + 1}`, x: Math.round(p.x), y: Math.round(p.y),
      type: terrain(p) === "mountain" || rng() > 0.42 ? "ore" : "mana",
      power: 12 + Math.round(rng() * 28),
    });
  }

  // 廃墟：昔の砦や塔。街のある陸地に数か所だけあり、ダンジョンとして直して使える
  const ruins = [];
  const cityLands = lands.filter((land) => cities.some((c) => pointInPolygon(c, land)));
  for (let attempts = 0; ruins.length < 3 && attempts < 1400; attempts++) {
    const p = { x: 80 + rng() * (WORLD_W - 160), y: 80 + rng() * (WORLD_H - 160) };
    if (!cityLands.some((land) => pointInPolygon(p, land)) || seaDistance(p.x, p.y, lands) < 40) continue;
    const near = Math.min(...cities.map((c) => distance(c, p)));
    if (near < 80 || near > 220) continue;
    if (ruins.some((r) => distance(r, p) < 260) || resources.some((r) => distance(r, p) < 40)) continue;
    ruins.push({ id: `ruin-${ruins.length + 1}`, name: RUIN_NAMES[ruins.length], x: Math.round(p.x), y: Math.round(p.y), size: rng() < 0.35 ? 2 : 1 });
  }

  // 地形のしるし：方眼を少しずらして置く。山なみ・森は多めに、街や施設の上にはのせない
  const terrainMarks = [];
  const busy = [...cities, ...resources, ...ruins];
  for (let gy = 24; gy < WORLD_H; gy += 26) for (let gx = 24; gx < WORLD_W; gx += 26) {
    const p = { x: gx + (rng() - 0.5) * 20, y: gy + (rng() - 0.5) * 20 };
    if (!isLand(p, lands)) continue;
    const t = terrain(p), chance = { mountain: 0.55, forest: 0.75, swamp: 0.3, coast: 0.08, plains: 0.12 }[t];
    if (rng() > chance) continue;
    if (busy.some((b) => distance(b, p) < 34)) continue;
    // 岩場：山なみのすそ（尾根がやや高い平地と森）に小さな岩山を置く。地形は山と同じしるしで、小さく描く
    const rocky = (t === "plains" || t === "forest") && WorldGen.ridge(p.x, p.y, seed) > 0.62;
    const kind = rocky ? "mountain" : t === "plains" ? "forest" : t; // 平地にも木立
    const scale = rocky ? 0.42 + rng() * 0.18 : kind === "mountain" ? 0.8 + WorldGen.ridge(p.x, p.y, seed) * 0.8 + rng() * 0.25 : 0.65 + rng() * 0.5;
    terrainMarks.push({ x: Math.round(p.x), y: Math.round(p.y), terrain: kind, scale: Math.round(scale * 100) / 100 });
  }

  return { seed, lands, cities, resources, terrainMarks, ruins };
}
// まだダンジョンにしていない廃墟のうち、点の近くにあるもの
function ruinNear(point, range = 50) {
  if (!point) return null;
  const used = new Set(state.dungeons.map((d) => d.ruinId));
  return state.map.ruins.filter((r) => !used.has(r.id) && distance(r, point) <= range).sort((a, b) => distance(a, point) - distance(b, point))[0] || null;
}

// 陸かどうかを速く答えるための方眼（陸の配列ごとに作って覚えておく）。
// ふちが通るマスだけ多角形で正しく調べるので、答えは多角形で調べたときと同じ
function landRaster(lands) {
  if (landRasters.has(lands)) return landRasters.get(lands);
  const cols = Math.ceil(WORLD_W / LAND_CELL) + 1, rows = Math.ceil(WORLD_H / LAND_CELL) + 1;
  const cell = new Int16Array(cols * rows); // 0 海、k+1 陸k、-1 ふち
  lands.forEach((land, k) => {
    for (let r = 0; r < rows; r++) {
      const y = (r + 0.5) * LAND_CELL, xs = [];
      for (let i = 0, j = land.length - 1; i < land.length; j = i++) {
        const a = land[i], b = land[j];
        if ((a.y > y) !== (b.y > y)) xs.push(a.x + ((y - a.y) * (b.x - a.x)) / (b.y - a.y));
      }
      xs.sort((a, b) => a - b);
      for (let n = 0; n + 1 < xs.length; n += 2) {
        for (let c = Math.max(0, Math.ceil(xs[n] / LAND_CELL - 0.5)); c < cols && (c + 0.5) * LAND_CELL < xs[n + 1]; c++) cell[r * cols + c] = k + 1;
      }
    }
  });
  lands.forEach((land) => {
    for (let i = 0, j = land.length - 1; i < land.length; j = i++) {
      const a = land[j], b = land[i], steps = Math.max(1, Math.ceil(distance(a, b) / 2));
      for (let s = 0; s <= steps; s++) {
        const c = Math.floor((a.x + ((b.x - a.x) * s) / steps) / LAND_CELL), r = Math.floor((a.y + ((b.y - a.y) * s) / steps) / LAND_CELL);
        for (let dr = -1; dr <= 1; dr++) for (let dc = -1; dc <= 1; dc++) {
          const rr = r + dr, cc = c + dc;
          if (rr >= 0 && rr < rows && cc >= 0 && cc < cols) cell[rr * cols + cc] = -1;
        }
      }
    }
  });
  // 海までのきょり（マスの中心から。chamfer 法）
  const dist = new Float32Array(cols * rows);
  for (let i = 0; i < dist.length; i++) dist[i] = cell[i] === 0 ? 0 : cell[i] < 0 ? LAND_CELL / 2 : 1e9;
  const D = LAND_CELL, DD = LAND_CELL * Math.SQRT2;
  for (let r = 0; r < rows; r++) for (let c = 0; c < cols; c++) {
    const i = r * cols + c;
    if (c > 0) dist[i] = Math.min(dist[i], dist[i - 1] + D);
    if (r > 0) {
      dist[i] = Math.min(dist[i], dist[i - cols] + D);
      if (c > 0) dist[i] = Math.min(dist[i], dist[i - cols - 1] + DD);
      if (c < cols - 1) dist[i] = Math.min(dist[i], dist[i - cols + 1] + DD);
    }
  }
  for (let r = rows - 1; r >= 0; r--) for (let c = cols - 1; c >= 0; c--) {
    const i = r * cols + c;
    if (c < cols - 1) dist[i] = Math.min(dist[i], dist[i + 1] + D);
    if (r < rows - 1) {
      dist[i] = Math.min(dist[i], dist[i + cols] + D);
      if (c < cols - 1) dist[i] = Math.min(dist[i], dist[i + cols + 1] + DD);
      if (c > 0) dist[i] = Math.min(dist[i], dist[i + cols - 1] + DD);
    }
  }
  const raster = { cols, rows, cell, dist };
  landRasters.set(lands, raster);
  return raster;
}

// 点がのっている陸の番号（海なら -1）
function landIndexAt(point, lands = state.map.lands) {
  if (!(point.x >= 0 && point.y >= 0 && point.x < WORLD_W && point.y < WORLD_H)) return lands.findIndex((land) => pointInPolygon(point, land));
  const raster = landRaster(lands), v = raster.cell[Math.floor(point.y / LAND_CELL) * raster.cols + Math.floor(point.x / LAND_CELL)];
  if (v >= 0) return v - 1;
  return lands.findIndex((land) => pointInPolygon(point, land));
}

function isLand(point, lands = state.map.lands) {
  return landIndexAt(point, lands) >= 0;
}

// 海までのおよそのきょり
function seaDistance(x, y, lands = state.map.lands) {
  const raster = landRaster(lands);
  const c = clamp(Math.floor(x / LAND_CELL), 0, raster.cols - 1), r = clamp(Math.floor(y / LAND_CELL), 0, raster.rows - 1);
  return raster.dist[r * raster.cols + c];
}

function terrainAt(x, y, lands = state.map.lands, seed = state.seed) {
  if (!isLand({ x, y }, lands)) return "sea";
  if (seaDistance(x, y, lands) < 32) return "coast";
  return WorldGen.landTerrain(x, y, seed, WORLD_W, WORLD_H);
}

function populationAt(x, y) {
  if (!isLand({ x, y })) return 0;
  let value = 0;
  state.map.cities.forEach((city) => {
    const d = Math.hypot(city.x - x, city.y - y);
    value += city.size * Math.exp(-(d * d) / (2 * 145 * 145));
  });
  const terrain = terrainAt(x, y);
  const factor = { plains: 1.12, coast: 0.96, forest: 0.56, mountain: 0.24, swamp: 0.3, sea: 0 }[terrain];
  return Math.round(value * factor);
}

function nearestCity(x, y) {
  return state.map.cities.reduce((best, city) => {
    const d = Math.hypot(city.x - x, city.y - y);
    return !best || d < best.d ? { city, d } : best;
  }, null);
}

const travelMaps = new WeakMap();
const TRAVEL_STEP = 32;

function landSegment(a,b) {
  const steps = Math.max(1,Math.ceil(distance(a,b)/6));
  for (let i=0;i<=steps;i++) {
    if (!isLand({x:a.x+(b.x-a.x)*i/steps,y:a.y+(b.y-a.y)*i/steps})) return false;
  }
  return true;
}

function travelGrid() {
  if (travelMaps.has(state.map)) return travelMaps.get(state.map);
  const width=Math.ceil(WORLD_W/TRAVEL_STEP),height=Math.ceil(WORLD_H/TRAVEL_STEP);
  const points=Array.from({length:width*height},(_,i)=>({x:(i%width)*TRAVEL_STEP+16,y:Math.floor(i/width)*TRAVEL_STEP+16}));
  const land=points.map(p=>p.x<WORLD_W&&p.y<WORLD_H&&isLand(p));
  const edges=points.map((p,i)=>{
    if(!land[i])return [];
    return [-1,1,-width,width].map(n=>i+n).filter(j=>j>=0&&j<points.length&&land[j]&&distance(p,points[j])<=TRAVEL_STEP+1&&landSegment(p,points[j]));
  });
  const grid={width,height,points,land,edges,trees:new Map(),routes:new Map()};
  travelMaps.set(state.map,grid);
  return grid;
}

function attachToGrid(point,grid) {
  const col=Math.floor(point.x/TRAVEL_STEP),row=Math.floor(point.y/TRAVEL_STEP);
  const candidates=[];
  for(let dy=-2;dy<=2;dy++)for(let dx=-2;dx<=2;dx++) {
    const x=col+dx,y=row+dy,i=y*grid.width+x;
    if(x>=0&&x<grid.width&&y>=0&&y<grid.height&&grid.land[i])candidates.push(i);
  }
  candidates.sort((a,b)=>distance(point,grid.points[a])-distance(point,grid.points[b]));
  return candidates.find(i=>landSegment(point,grid.points[i])) ?? -1;
}

function cityAccess(x,y) {
  const target={x,y};
  if(!isLand(target))return null;
  const grid=travelGrid(),goal=attachToGrid(target,grid);
  if(goal<0)return null;
  const key=`${x}|${y}`;
  if(grid.routes.has(key))return grid.routes.get(key);
  if(!grid.trees.has(goal)) {
    const parent=new Int32Array(grid.points.length).fill(-1),queue=[goal];
    parent[goal]=goal;
    for(let cursor=0;cursor<queue.length;cursor++)for(const next of grid.edges[queue[cursor]]) {
      if(parent[next]<0){parent[next]=queue[cursor];queue.push(next);}
    }
    if(grid.trees.size>=64)grid.trees.clear();
    grid.trees.set(goal,parent);
  }
  const parent=grid.trees.get(goal);
  let best=null;
  grid.cityNodes ||= state.map.cities.map(city=>({city,start:attachToGrid(city,grid)}));
  for(const {city,start} of grid.cityNodes) {
    if(start<0||parent[start]<0)continue;
    const raw=[{x:city.x,y:city.y}];
    for(let i=start;;i=parent[i]){raw.push(grid.points[i]);if(i===goal)break;}
    raw.push(target);
    const points=[raw[0]];
    for(let i=0;i<raw.length-1;) {
      let j=raw.length-1;
      while(j>i+1&&!landSegment(raw[i],raw[j]))j--;
      points.push(raw[j]);i=j;
    }
    const d=points.slice(1).reduce((sum,p,i)=>sum+distance(points[i],p),0);
    if(!best||d<best.d)best={city,d,points};
  }
  if(grid.routes.size>=512)grid.routes.clear();
  grid.routes.set(key,best);
  return best;
}

function monsterKey(monster, level = 1) {
  return `${monster.id}:lv${level}`;
}

function parseMonsterKey(key) {
  const [id, levelPart] = key.split(":lv");
  const monster = MONSTERS.find((item) => item.id === id) || MONSTERS[0];
  return { monster, level: Number(levelPart || 1) };
}

function monsterLabel(key) {
  const { monster, level } = parseMonsterKey(key);
  return `${monster.name}Lv${level}`;
}

function monsterPower(key) {
  const { monster, level } = parseMonsterKey(key);
  return monster.power * (1 + (level - 1) * 0.72);
}

function monsterCost(key) {
  const { monster, level } = parseMonsterKey(key);
  return Math.ceil(monster.cost * (1 + (level - 1) * 0.85));
}

function monsterRanks() {
  const ranks = [];
  const unlockedTypes = state.research?.monsterTypes || 1;
  const maxLevel = state.research?.monsterLevel || 1;
  for (let level = 1; level <= maxLevel; level += 1) {
    MONSTERS.slice(0, unlockedTypes).forEach((monster) => {
      ranks.push(monsterKey(monster, level));
    });
  }
  return ranks;
}

function totalMonsterStock() {
  return Object.values(state.monsters).reduce((sum, count) => sum + count, 0);
}

function totalGarrison(dungeon) {
  return Object.values(dungeon.garrison).reduce((sum, count) => sum + count, 0);
}

function totalDemonCount() {
  return state.people.length;
}

function demonSkillLevel() {
  return Math.min(CompanyCore.MAX_SIZE - 1, Math.floor((state.demons?.training || 0) / 2));
}

function maxDungeonScale() {
  return Math.min(CompanyCore.MAX_SIZE, 1 + demonSkillLevel());
}

function strongestMonsterLabel(collection) {
  const found = Object.entries(collection || {})
    .filter(([, count]) => count > 0)
    .sort((a, b) => monsterPower(b[0]) - monsterPower(a[0]))[0];
  return found ? monsterLabel(found[0]) : "なし";
}

function removeFromGarrison(dungeon, amount) {
  if (!dungeon.garrison || amount <= 0) return;
  let remaining = amount;
  monsterRanks().forEach((key) => {
    if (remaining <= 0) return;
    const count = dungeon.garrison[key] || 0;
    const used = Math.min(count, remaining);
    dungeon.garrison[key] = count - used;
    remaining -= used;
  });
}

function initialState(seed = Math.floor(Date.now() % 1000000)) {
  const company = {
    seed,
    nextId:1,
    turn: 1,
    maka: 100,
    material: 260,
    monsters: { [monsterKey(MONSTERS[0], 1)]: 12 },
    demons: { training: 0 },
    research: { monsterTypes: 1, monsterLevel: 1, dept: 0 },
    dungeons: [],
    mines: [],
    map: generateMap(seed),
    build: { type: "dungeon", kind: "cave", size: 1, armed: false, relocateId: null },
    view: { x: 0, y: 0, scale: 1, dragging: false, moved: false },
    selected: null,
    log: ["最初のダンジョンを建てる場所を選んでください。街に近すぎると危険、遠すぎると客が来ません。"],
    // お金の記録
    cumulativeProfit: 0, cashSales: 0, debt: 0, cashOpening: 100, cashSalesOpening: 0,
    // 月の流れ
    outcome: "", monthReport: [], settlement: null, rescueUsed: false,
    tutorial: { built: false, deployed: false, treasure: false, traded: false, operated: false, rooms: false },
    // イベント・成績
    eventHistory: [], monthEffect: null,
    stats: { visitors: 0, souls: 0, escaped: 0, losses: 0, loot: 0, raids: 0, injuries: 0, profitableMonths: 0 },
  };
  // 社員・主人公・魂・チャレンジ
  // 決算の帳簿（元手＝はじめの持ち物のねうち）
  const s = CompanyCore.newCompany(company);
  CompanyCore.newBooks(s, monsterCost);
  return s;
}

// ダンジョンの全項目（保存される正本）。建設とテストはここから作る
function newDungeon(fields) {
  return {
    garrison: {}, bossId: null, subBossId: null, managerId: null,
    chest: CompanyCore.emptyChest(), retreat: "safe", integrity: 3, operatingMonths: 0,
    rating: 3.0, threat: 0, awareness: 45, kind: "cave", ruinId: null, rooms: CompanyCore.emptyRooms(), rocks: [], entranceWide: false, opened: false, lastWalk: [],
    reviews: [], story: { visitors: 0, souls: 0, escaped: 0, loot: 0, months: 0 },
    last: { visitors: 0, souls: 0, avgLevel: 0, revenue: 0, cost: 0, profit: 0, margin: 0, raidLoss: 0, bossReached: 0, bossDown: 0, upkeep: 0, taken: CompanyCore.emptyChest() },
    ...fields,
  };
}

function buildCostAt(x, y) {
  const terrain = terrainAt(x, y);
  if (state.build.type === "mine") return Math.round(42 * (terrain === "mountain" ? 0.75 : 1.1));
  if (state.build.kind === "ruin") { const ruin = ruinNear({ x, y }); return CompanyCore.constructionCost(terrain, ruin ? ruin.size : 1, "ruin"); }
  return CompanyCore.constructionCost(terrain, state.build.size, state.build.kind);
}

function dungeonCapacity(dungeon) {
  return CompanyCore.capacity(dungeon);
}

function miningPreview(x, y) {
  const terrain = terrainAt(x,y);
  const nearest = state.map.resources.reduce((best,r) => {
    const d = distance({x,y},r);
    return !best || d < best.distance ? {resource:r,distance:d} : best;
  },null);
  const bonus = Boolean(nearest && nearest.distance < 95);
  return {yield:Math.round((bonus ? nearest.resource.power : 8) * (terrain === "mountain" ? 1.35 : 0.95)),bonus};
}

function siteLabel(x, y) {
  const pop = populationAt(x, y);
  const near = state.build.type === "mine" ? nearestCity(x,y) : cityAccess(x,y);
  const terrain = terrainAt(x, y);
  const visitors = Math.round(dungeonDemand(x,y,terrain,CompanyCore.chestItems.coins.lure,3,near));
  let risk = "低";
  if (near && near.d < 90) risk = "極高";
  else if (near && near.d < 145) risk = "高";
  else if (pop > 42) risk = "中";
  return {
    terrain,
    pop,
    visitors: !near ? "なし" : visitors > 20 ? "多" : visitors > 9 ? "中" : "少",
    risk,
    city: near,
    cost: buildCostAt(x, y),
    mining: miningPreview(x,y),
  };
}

function dungeonDemand(x,y,terrain,lure,rating,near) {
  if(!near)return 0;
  const access=clamp(1-Math.max(0,near.d-140)/430,0.05,1);
  return (12+populationAt(x,y)*0.25+lure*0.45)*access*TERRAIN[terrain].visitors*(rating/3);
}

function addLog(text) {
  state.log.unshift(text);
  state.log = state.log.slice(0, 8);
}

function render() {
  renderStatus();
  renderMap();
  renderBuildPanel();
  renderResearchPanel();
  renderDetail();
  renderLog();
}

function renderStatus() {
  const items = [
    ["calendar", state.outcome ? "チャレンジ" : state.settlement ? "いま・月末の確認" : "いま", state.outcome ? "終わり" : state.settlement ? `${state.settlement.month}か月目` : `${state.turn}か月目`],
    ["coin", "お金（魔貨）", `${state.maka}`],
    ["material", "素材", `${state.material}`],
    ["monster", "手持ちの魔物", `${totalMonsterStock()}匹`],
    ["crown", `称号<small class="powerValue">魔力${state.lord?.power || 0}</small>`, `${state.lord ? CompanyCore.ranks[state.lord.rank].name : "はぐれ魔族"}`],
    ["soul", "魂のねうち", `${state.soulValue}`],
  ];
  els.statusGrid.innerHTML = items
    .map(([icon, label, value]) => `<div class="status status-${icon}" title="${label.replace(/<[^>]+>/g, " ")}">${uiIcon(icon)}<label>${label}</label><strong>${value}</strong></div>`)
    .join("");
}

function svgEl(name, attrs = {}, children = []) {
  const el = document.createElementNS(SVG_NS, name);
  Object.entries(attrs).forEach(([key, value]) => el.setAttribute(key, value));
  children.forEach((child) => el.appendChild(child));
  return el;
}

let renderedWorld=null;
function renderMap() {
  if(renderedWorld===state.map&&els.map.querySelector("svg")) {
    document.getElementById("routeHolder")?.replaceChildren(renderDungeonRoutes());const layer=document.getElementById("facilityLayer");layer.replaceChildren();
    renderFacilities(layer);
    const labels=document.getElementById("labelLayer");labels.replaceChildren();renderLabels(labels);
    els.map.classList.toggle("building",state.build.armed);applyMapTransform();return;
  }
  const svg = svgEl("svg", { class: "worldMap", viewBox: `0 0 ${WORLD_W} ${MAP_H}` });
  svg.innerHTML = `
    <defs>
      <filter id="populationBlur"><feGaussianBlur stdDeviation="18" /></filter>
      <marker id="routeArrow" markerWidth="14" markerHeight="12" viewBox="0 0 8 6" refX="8" refY="3" orient="auto" markerUnits="userSpaceOnUse">
        <path d="M0 0 L8 3 L0 6 Z" fill="#ffd17a"></path>
      </marker>
      <linearGradient id="seaDepth" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#123a62"></stop><stop offset="1" stop-color="#174870"></stop></linearGradient>
      <linearGradient id="landLight" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#ffffff" stop-opacity="0.10"></stop><stop offset="1" stop-color="#000000" stop-opacity="0.10"></stop></linearGradient>
    </defs>
    <rect class="sea" width="${WORLD_W}" height="${MAP_H}" fill="url(#seaDepth)" />
  `;
  const viewport = svgEl("g", {
    id: "mapViewport",
    transform: `translate(${state.view.x} ${state.view.y}) scale(${state.view.scale})`,
  });

  // 地面（縦をつぶす）：がけ → 陸 → 人の多さ → 湿地・海辺 → 冒険者の道
  const ground = svgEl("g", { id: "groundLayer", transform: `scale(1 ${TILT})` });
  // 海：浅瀬から深い海への色 → 岸に寄せる白い波（陸の上の面と、がけの下の両方）
  const water = seaImage();
  if (water) ground.appendChild(svgEl("image", { class: "seaImage", href: water, x: 0, y: 0, width: WORLD_W, height: WORLD_H, preserveAspectRatio: "none" }));
  [0, CLIFF / TILT].forEach((dy) => {
    const surf = svgEl("g", { class: "surfLayer", transform: dy ? `translate(0 ${dy})` : "" });
    ["far", "mid", "near"].forEach((ring) => state.map.lands.forEach((land) => surf.appendChild(svgEl("path", { class: `surf ${ring}`, d: polygonPath(land) }))));
    ground.appendChild(surf);
  });
  ground.appendChild(renderCompassRose());
  state.map.lands.forEach((land) => ground.appendChild(svgEl("path", { class: "landCliff", d: polygonPath(land), transform: `translate(0 ${CLIFF / TILT})` })));
  state.map.lands.forEach((land) => ground.appendChild(svgEl("path", { class: "land", d: polygonPath(land) })));
  const picture = terrainImage();
  if (picture) {
    const clip = svgEl("clipPath", { id: "landClip" });
    state.map.lands.forEach((land) => clip.appendChild(svgEl("path", { d: polygonPath(land) })));
    ground.appendChild(clip);
    ground.appendChild(svgEl("image", { class: "terrainImage", href: picture, x: 0, y: 0, width: WORLD_W, height: WORLD_H, preserveAspectRatio: "none", "clip-path": "url(#landClip)" }));
  }
  state.map.lands.forEach((land) => ground.appendChild(svgEl("path", { class: "landShade", d: polygonPath(land) })));
  ground.appendChild(renderPopulationLayer());
  ground.appendChild(renderTerrainLayer(false));
  ground.appendChild(renderRivers());
  ground.appendChild(renderRoads());
  const routes = svgEl("g", { id: "routeHolder" });routes.appendChild(renderDungeonRoutes());ground.appendChild(routes);
  viewport.appendChild(ground);
  viewport.appendChild(renderSeaLife());
  // 立っているもの（ななめの位置に立てて描く）
  viewport.appendChild(renderTerrainLayer(true));
  state.map.resources.forEach((resource) => viewport.appendChild(renderResource(resource)));
  state.map.cities.forEach((city) => viewport.appendChild(renderCity(city)));
  const facilities=svgEl("g",{id:"facilityLayer"});
  renderFacilities(facilities);
  viewport.appendChild(facilities);
  const labels=svgEl("g",{id:"labelLayer"});
  renderLabels(labels);
  viewport.appendChild(labels);

  svg.appendChild(viewport);
  els.map.innerHTML = "";
  els.map.appendChild(svg);
  els.map.classList.toggle("building", state.build.armed);
  renderedWorld=state.map;applyMapTransform();
}

// 廃墟・工場・ダンジョンを、奥（上）から手前（下）の順に描く（手前のものが前に重なる）
function renderFacilities(layer) {
  const items = [
    ...state.map.ruins.filter((r) => !state.dungeons.some((d) => d.ruinId === r.id)).map((r) => ({ y: r.y, el: () => renderRuin(r) })),
    ...state.mines.map((m) => ({ y: m.y, el: () => renderMine(m) })),
    ...state.dungeons.map((d) => ({ y: d.y, el: () => renderDungeon(d) })),
    ...rivalLairSpots().map((l) => ({ y: l.y, el: () => renderRivalLair(l) })),
  ];
  items.sort((a, b) => a.y - b.y).forEach((item) => layer.appendChild(item.el()));
}

function renderDungeonRoutes() {
  const layer = svgEl("g", { class: "routeLayer" });
  state.dungeons.forEach((dungeon) => {
    const near = cityAccess(dungeon.x, dungeon.y);
    if (!near) return;
    layer.appendChild(svgEl("path", {
      class: `dungeonRoute ${dungeon.last.visitors > 24 ? "high" : dungeon.last.visitors > 10 ? "mid" : "low"}`,
      d: near.points.map((p,i)=>`${i ? "L" : "M"}${p.x} ${p.y}`).join(" "),
      "marker-end": "url(#routeArrow)",
    }));
  });
  return layer;
}

function renderPopulationLayer() {
  const layer = svgEl("g", { class: "populationLayer" });
  for (let y = 45; y < WORLD_H; y += 42) {
    for (let x = 45; x < WORLD_W; x += 42) {
      const value = populationAt(x, y);
      if (value < 6) continue;
      const klass = value > 70 ? "high" : value > 28 ? "mid" : "low";
      layer.appendChild(svgEl("circle", { class: `population ${klass}`, cx: x, cy: y, r: clamp(value * 1.25, 15, 88) }));
    }
  }
  return layer;
}

// 川と道（地図から決まるので保存しない。地図ごとに一度だけ作って覚えておく）
const mapExtras = new WeakMap();
function smoothLine(points, rounds = 2) {
  let pts = points;
  for (let n = 0; n < rounds; n++) {
    const out = [pts[0]];
    for (let i = 0; i < pts.length - 1; i++) {
      const a = pts[i], b = pts[i + 1];
      out.push({ x: a.x * 0.75 + b.x * 0.25, y: a.y * 0.75 + b.y * 0.25 }, { x: a.x * 0.25 + b.x * 0.75, y: a.y * 0.25 + b.y * 0.75 });
    }
    out.push(pts[pts.length - 1]);
    pts = out;
  }
  return pts;
}
function linePath(points) {
  return points.map((p, i) => `${i ? "L" : "M"}${p.x.toFixed(1)} ${p.y.toFixed(1)}`).join(" ");
}
function extrasFor(map = state.map) {
  if (!mapExtras.has(map)) mapExtras.set(map, {});
  return mapExtras.get(map);
}
function mapRivers() {
  const extra = extrasFor();
  if (!extra.rivers) {
    const lands = state.map.lands;
    extra.rivers = WorldGen.rivers(state.map.seed ?? state.seed, WORLD_W, WORLD_H, (p) => isLand(p, lands)).map((r) => smoothLine(r));
  }
  return extra.rivers;
}
// 街どうしを結ぶ道：歩きやすい所を通る（山・湿地はさける）。全部の街がつながる最小の道＋近い街どうし
function mapRoads() {
  const extra = extrasFor();
  if (extra.roads) return extra.roads;
  const grid = travelGrid(), n = grid.points.length;
  const stepCost = { plains: 1, coast: 1.15, forest: 1.7, swamp: 3.2, mountain: 5, sea: 99 };
  const cost = grid.points.map((p, i) => (grid.land[i] ? stepCost[terrainAt(p.x, p.y)] : 99));
  const nodes = state.map.cities.map((city) => ({ city, start: attachToGrid(city, grid) })).filter((c) => c.start >= 0);
  const search = (start) => {
    const best = new Float64Array(n).fill(Infinity), parent = new Int32Array(n).fill(-1), heap = [[0, start]];
    best[start] = 0;
    while (heap.length) {
      let k = 0;
      for (let i = 1; i < heap.length; i++) if (heap[i][0] < heap[k][0]) k = i;
      const [d, i] = heap[k];
      heap[k] = heap[heap.length - 1]; heap.pop();
      if (d > best[i]) continue;
      for (const j of grid.edges[i]) {
        const nd = d + (cost[i] + cost[j]) / 2;
        if (nd < best[j]) { best[j] = nd; parent[j] = i; heap.push([nd, j]); }
      }
    }
    return { best, parent };
  };
  const trees = nodes.map((node) => search(node.start));
  const pairs = [];
  nodes.forEach((a, i) => nodes.forEach((b, j) => {
    if (j > i && Number.isFinite(trees[i].best[b.start])) pairs.push({ i, j, d: trees[i].best[b.start] });
  }));
  pairs.sort((a, b) => a.d - b.d);
  const group = nodes.map((_, i) => i), root = (i) => (group[i] === i ? i : (group[i] = root(group[i])));
  const chosen = [];
  pairs.forEach((p) => {
    const a = root(p.i), b = root(p.j);
    if (a !== b) { group[a] = b; chosen.push(p); }
    else if (p.d < 9) chosen.push(p); // 近い街どうしは、遠回りでも直接の道もつける
  });
  extra.roads = chosen.map(({ i, j }) => {
    const raw = [{ x: nodes[j].city.x, y: nodes[j].city.y }];
    for (let k = nodes[j].start; k >= 0; k = trees[i].parent[k]) {
      raw.push(grid.points[k]);
      if (k === nodes[i].start) break;
    }
    raw.push({ x: nodes[i].city.x, y: nodes[i].city.y });
    return { main: nodes[i].city.capital || nodes[j].city.capital, points: smoothLine(raw, 3) };
  });
  return extra.roads;
}

// 地面の色（平地・森・山・湿地・砂浜）と、光の当たり方（陰影）の絵。ブラウザーでだけ作る
function terrainImage() {
  const extra = extrasFor();
  if (extra.image !== undefined) return extra.image;
  extra.image = null;
  if (typeof document === "undefined") return null;
  const step = 8, cols = Math.ceil(WORLD_W / step), rows = Math.ceil(WORLD_H / step), seed = state.map.seed ?? state.seed;
  const canvas = document.createElement("canvas");
  canvas.width = cols; canvas.height = rows;
  const ctx = canvas.getContext("2d");
  if (!ctx) return null;
  const img = ctx.createImageData(cols, rows), elev = new Float32Array((cols + 2) * (rows + 2));
  for (let r = -1; r <= rows; r++) for (let c = -1; c <= cols; c++) elev[(r + 1) * (cols + 2) + c + 1] = WorldGen.elevation((c + 0.5) * step, (r + 0.5) * step, seed, WORLD_W, WORLD_H);
  const colors = { plains: [118, 136, 84], forest: [56, 88, 58], mountain: [128, 118, 98], swamp: [76, 90, 74], coast: [128, 140, 94] };
  for (let r = 0; r < rows; r++) for (let c = 0; c < cols; c++) {
    const x = (c + 0.5) * step, y = (r + 0.5) * step, o = (r * cols + c) * 4;
    // 海のマスも砂浜の色でうめる（陸の形で切りぬくので、海岸線がなめらかになる）
    if (!isLand({ x, y })) { img.data.set([170, 156, 118, 255], o); continue; }
    const e = elev[(r + 1) * (cols + 2) + c + 1], sea = seaDistance(x, y);
    let color = sea < 32 ? colors.coast : colors[WorldGen.classify(e, x, y, seed)];
    if (sea < 11) color = [170, 156, 118];
    const shade = (elev[r * (cols + 2) + c] - elev[(r + 2) * (cols + 2) + c + 2]) * 9;
    const k = clamp(1 + shade + WorldGen.fbm(x / 40, y / 40, seed + 71, 2) * 0.06, 0.7, 1.3);
    img.data[o] = clamp(color[0] * k, 0, 255); img.data[o + 1] = clamp(color[1] * k, 0, 255); img.data[o + 2] = clamp(color[2] * k, 0, 255); img.data[o + 3] = 255;
  }
  ctx.putImageData(img, 0, 0);
  try { extra.image = canvas.toDataURL("image/png"); } catch { extra.image = null; }
  return extra.image;
}

// 陸までのきょり（海のマスごと。8pxの方眼、chamfer 法）。地図ごとに覚えておく
function shoreField() {
  const extra = extrasFor();
  if (extra.shore) return extra.shore;
  const step = 8, cols = Math.ceil(WORLD_W / step), rows = Math.ceil(WORLD_H / step), dist = new Float32Array(cols * rows);
  // がけの足もと（陸を CLIFF だけ下へずらした所）も陸に数える：浅瀬と波が がけに寄りそうように
  const drop = CLIFF / TILT;
  for (let r = 0; r < rows; r++) for (let c = 0; c < cols; c++) { const x = (c + 0.5) * step, y = (r + 0.5) * step; dist[r * cols + c] = isLand({ x, y }) || isLand({ x, y: y - drop }) ? 0 : 1e9; }
  const D = step, DD = step * Math.SQRT2;
  const pass = (r, c, dr, dc) => {
    const i = r * cols + c;
    const look = (rr, cc, w) => { if (rr >= 0 && rr < rows && cc >= 0 && cc < cols) dist[i] = Math.min(dist[i], dist[rr * cols + cc] + w); };
    look(r, c - dc, D); look(r - dr, c, D); look(r - dr, c - dc, DD); look(r - dr, c + dc, DD);
  };
  for (let r = 0; r < rows; r++) for (let c = 0; c < cols; c++) pass(r, c, 1, 1);
  for (let r = rows - 1; r >= 0; r--) for (let c = cols - 1; c >= 0; c--) pass(r, c, -1, -1);
  extra.shore = { step, cols, rows, dist, at: (x, y) => dist[clamp(Math.floor(y / step), 0, rows - 1) * cols + clamp(Math.floor(x / step), 0, cols - 1)] };
  return extra.shore;
}

const SEA_OUTSIDE = [16, 40, 60]; // 地図の外の海（styles.css の .sea と .map の色）
// 海の色：岸のそばは明るい浅瀬、はなれるほど深い青。海の底の高さとでこぼこで、むらをつける。ブラウザーでだけ作る
function seaImage() {
  const extra = extrasFor();
  if (extra.sea !== undefined) return extra.sea;
  extra.sea = null;
  if (typeof document === "undefined") return null;
  const shore = shoreField(), { step, cols, rows } = shore, seed = state.map.seed ?? state.seed;
  const canvas = document.createElement("canvas");
  canvas.width = cols; canvas.height = rows;
  const ctx = canvas.getContext("2d");
  if (!ctx) return null;
  const img = ctx.createImageData(cols, rows);
  const stops = [[0, [112, 198, 192]], [16, [70, 168, 180]], [48, [44, 128, 160]], [110, [30, 92, 134]], [210, [22, 68, 110]], [340, SEA_OUTSIDE]];
  const mix = (a, b, t) => a.map((v, i) => v + (b[i] - v) * t);
  for (let r = 0; r < rows; r++) for (let c = 0; c < cols; c++) {
    const o = (r * cols + c) * 4, d = shore.dist[r * cols + c];
    if (!d) { img.data.set([78, 116, 112, 255], o); continue; }
    const x = (c + 0.5) * step, y = (r + 0.5) * step;
    const floor = WorldGen.elevation(x, y, seed, WORLD_W, WORLD_H);
    const depth = Math.max(0, d * (1 + Math.max(0, -floor) * 0.6) + WorldGen.fbm(x / 90, y / 90, seed + 91, 3) * 26);
    let k = stops.findIndex(([at]) => at > depth);
    const color = k < 0 ? stops[stops.length - 1][1] : k === 0 ? stops[0][1] : mix(stops[k - 1][1], stops[k][1], (depth - stops[k - 1][0]) / (stops[k][0] - stops[k - 1][0]));
    // さざなみのむら（細かいでこぼこで少しだけ明るさを変える）
    const shimmer = 1 + WorldGen.fbm(x / 26, y / 18, seed + 97, 2) * 0.07;
    // 地図のはしは、外の海の色（.sea）にそろえて境目を消す
    const edge = clamp(Math.min(x, y, WORLD_W - x, WORLD_H - y) / 140, 0, 1);
    const tint = mix(SEA_OUTSIDE, color.map((v) => v * shimmer), edge * edge * (3 - 2 * edge));
    img.data[o] = clamp(tint[0], 0, 255); img.data[o + 1] = clamp(tint[1], 0, 255); img.data[o + 2] = clamp(tint[2], 0, 255); img.data[o + 3] = 255;
  }
  ctx.putImageData(img, 0, 0);
  try { extra.sea = canvas.toDataURL("image/png"); } catch { extra.sea = null; }
  return extra.sea;
}

// 海の上のもの（波のしるし・人間の船・うずしお・海の魔物）。地図の種から決まるので保存しない
function seaLife() {
  const extra = extrasFor();
  if (extra.seaLife) return extra.seaLife;
  const shore = shoreField(), rng = mulberry32(((state.map.seed ?? state.seed) ^ 0x5ea5ea) >>> 0);
  const open = [];
  for (let y = 60; y < WORLD_H - 50; y += 46) for (let x = 50; x < WORLD_W - 50; x += 46) {
    const px = x + (rng() - 0.5) * 30, py = y + (rng() - 0.5) * 30;
    const rim = Math.min(px, py, WORLD_W - px, WORLD_H - py);
    if (shore.at(px, py) > 46) open.push({ x: px, y: py, d: Math.min(shore.at(px, py), rim * 1.2), rim });
  }
  const taken = [];
  const free = (p, gap) => taken.every((q) => Math.hypot(p.x - q.x, p.y - q.y) > gap);
  const take = (p, gap = 70) => { taken.push(p); return p; };
  // 海の魔物はいちばん深い所、うずしおは2番目に深い所（はなれた所）
  const deep = open.filter((p) => p.rim > 160).sort((a, b) => b.d - a.d);
  // ミドガルズオルム（大きいので、まわりが広く空いた いちばん深い所）
  const serpent = deep[0] ? take(deep[0]) : null;
  // 方位のマーク（古い地図のコンパスローズ）：広く空いた海。海の魔物からははなす
  const compass = open.filter((p) => p.rim > 170 && free(p, 380)).sort((a, b) => b.d - a.d)[0] || null;
  if (compass) take(compass);
  const whirl = deep.find((p) => free(p, 380) && p.d > 90) || null;
  if (whirl) take(whirl);
  // 船は、海辺の街の沖に（3そうまで）
  const ships = [];
  state.map.cities.forEach((city) => {
    if (ships.length >= 3 || seaDistance(city.x, city.y) > 60) return;
    const spot = open.filter((p) => p.d > 46 && p.d < 110 && free(p, 160)).sort((a, b) => Math.hypot(a.x - city.x, a.y - city.y) - Math.hypot(b.x - city.x, b.y - city.y))[0];
    if (spot && Math.hypot(spot.x - city.x, spot.y - city.y) < 260) ships.push({ ...take(spot), flip: spot.x < city.x });
  });
  const waves = open.filter((p) => p.d > 60 && rng() < 0.22 && free(p, 60)).slice(0, 46).map((p, i) => ({ ...p, size: 0.8 + rng() * 0.6, delay: (i * 0.37) % 5 }));
  extra.seaLife = { serpent, compass, whirl, ships, waves };
  return extra.seaLife;
}
function renderSeaLife() {
  const life = seaLife(), layer = svgEl("g", { class: "seaLife" });
  life.waves.forEach((w) => {
    const x = w.x, y = screenY(w.y), k = w.size;
    layer.appendChild(svgEl("path", { class: "waveMark", style: `animation-delay:-${w.delay.toFixed(2)}s`, d: `M${x - 14 * k} ${y} q${7 * k} ${-6 * k} ${14 * k} 0 q${7 * k} ${-6 * k} ${14 * k} 0` }));
  });
  if (life.whirl) {
    const x = life.whirl.x, y = screenY(life.whirl.y), g = svgEl("g", { class: "whirlpool", transform: `translate(${x} ${y}) scale(1 ${TILT})` });
    g.appendChild(svgEl("ellipse", { class: "whirlBase", rx: 34, ry: 34 }));
    const spin = svgEl("g", { class: "whirlSpin" });
    [0, 120, 240].forEach((a) => spin.appendChild(svgEl("path", { transform: `rotate(${a})`, d: "M0 0 C8 -4 14 -14 8 -22 C2 -30 -14 -30 -24 -20" })));
    g.appendChild(spin);
    layer.appendChild(g);
  }
  life.ships.forEach((ship) => {
    const x = ship.x, y = screenY(ship.y), g = svgEl("g", { class: "seaShip", transform: `translate(${x} ${y})${ship.flip ? " scale(-1 1)" : ""}` });
    const body = svgEl("g", { class: "shipBob" });
    body.appendChild(svgEl("ellipse", { class: "shipWake", cx: 6, cy: 2, rx: 22, ry: 4 }));
    body.appendChild(svgEl("path", { class: "shipHull", d: "M-16 -4 L16 -4 L11 4 L-12 4 Z" }));
    body.appendChild(svgEl("line", { class: "shipMast", x1: 0, y1: -4, x2: 0, y2: -30 }));
    body.appendChild(svgEl("path", { class: "shipSail", d: "M1 -28 Q14 -18 2 -8 Z" }));
    body.appendChild(svgEl("path", { class: "shipSail back", d: "M-1 -26 Q-11 -18 -1 -10 Z" }));
    body.appendChild(svgEl("path", { class: "shipFlag", d: "M0 -30 L8 -28 L0 -26 Z" }));
    g.appendChild(body);
    layer.appendChild(g);
  });
  if (life.serpent) layer.appendChild(renderMidgard(life.serpent));
  if (life.compass) {
    // 方角の字は、ななめにつぶさず立てて書く
    const { x, y } = life.compass, R = 74;
    [["北", 0, -1, "north"], ["東", 1, 0, ""], ["南", 0, 1, ""], ["西", -1, 0, ""]].forEach(([t, dx, dy, k]) => {
      const label = svgEl("text", { class: `compassLetter ${k}`, x: (x + dx * (R + 16)).toFixed(1), y: (screenY(y + dy * (R + 16)) + 6).toFixed(1), "text-anchor": "middle" });
      label.textContent = t;
      layer.appendChild(label);
    });
  }
  return layer;
}

// 古い地図の海の大へび「ミドガルズオルム」：波から出たり入ったりする胴（とげつき）と、竜の頭
function cubicAt(p0, p1, p2, p3, t) {
  const u = 1 - t;
  return { x: u * u * u * p0.x + 3 * u * u * t * p1.x + 3 * u * t * t * p2.x + t * t * t * p3.x, y: u * u * u * p0.y + 3 * u * u * t * p1.y + 3 * u * t * t * p2.y + t * t * t * p3.y };
}
function renderMidgard(at) {
  // 古い地図の銅版画のように：くすんだ色の面に、細いインクの線と影の斜線
  if (MAP_ART.has("map_serpent")) {
    const g = svgEl("g", { class: "midgard art" }), body = svgEl("g", { class: "serpentBob" });
    body.appendChild(mapSprite("map_serpent", at.x - 20, screenY(at.y) + 6, 270, 135));
    g.appendChild(body);
    return g;
  }
  const g = svgEl("g", { class: "midgard", transform: `translate(${at.x} ${screenY(at.y)}) scale(0.9)` });
  const body = svgEl("g", { class: "serpentBob" });
  const f = (n) => n.toFixed(1);
  // 胴のこぶ：外がわと内がわの線ではさんだ、先ほど細くなる帯。[入る所, 出る所, 高さ, 太さ]
  const arches = [[-152, -114, 20, 6], [-104, -54, 34, 9], [-44, 4, 28, 10]];
  arches.forEach(([x0, x1, h, w]) => {
    // こぶは進む向き（右）へ少し傾けて、うねって泳ぐように
    const span = x1 - x0, lean = span * 0.22;
    const o = [{ x: x0, y: 0 }, { x: x0 + lean, y: -h * 1.3 }, { x: x1 + lean * 0.4, y: -h * 1.15 }, { x: x1, y: 0 }];
    const i = [{ x: x1 - w, y: 0 }, { x: x1 - w + lean * 0.3, y: -(h - w) * 1.12 }, { x: x0 + w + lean * 0.8, y: -(h - w) * 1.28 }, { x: x0 + w, y: 0 }];
    body.appendChild(svgEl("path", { class: "midgardWake", d: `M${x0 - 12} 2 q6 -3 12 0 M${x1 - 2} 2 q7 -3 14 0` }));
    // 背中のひれ（とげを膜でつないだもの）
    let fin = "";
    for (let k = 0; k <= 8; k++) {
      const t = 0.12 + (k / 8) * 0.76, q = cubicAt(...o, t), q2 = cubicAt(...o, Math.min(1, t + 0.01));
      const ang = Math.atan2(q2.y - q.y, q2.x - q.x), len = (k % 2 ? 2.5 : 6) * Math.sin(Math.PI * (k / 8) * 0.9 + 0.15);
      fin += `${k ? "L" : "M"}${f(q.x + Math.sin(ang) * len)} ${f(q.y - Math.cos(ang) * len)} `;
      if (k < 8) { const m = cubicAt(...o, t + 0.76 / 16); fin += `L${f(m.x)} ${f(m.y)} `; }
    }
    body.appendChild(svgEl("path", { class: "midgardFin", d: fin + `L${f(cubicAt(...o, 0.88).x)} ${f(cubicAt(...o, 0.88).y)} L${f(cubicAt(...o, 0.12).x)} ${f(cubicAt(...o, 0.12).y)} Z` }));
    body.appendChild(svgEl("path", { class: "midgardSkin", d: `M${x0} 0 C${o[1].x} ${o[1].y} ${o[2].x} ${o[2].y} ${x1} 0 L${i[0].x} 0 C${i[1].x} ${i[1].y} ${i[2].x} ${i[2].y} ${i[3].x} 0 Z` }));
    // おなかの節（輪の線）と影の斜線
    let rings = "", hatch = "";
    for (let k = 1; k < 10; k++) {
      const t = k / 10, a = cubicAt(...o, t), b = cubicAt(...i, 1 - t);
      rings += `M${f(a.x + (b.x - a.x) * 0.55)} ${f(a.y + (b.y - a.y) * 0.55)} L${f(b.x)} ${f(b.y)} `;
      if (t > 0.5) hatch += `M${f(a.x + (b.x - a.x) * 0.1)} ${f(a.y + (b.y - a.y) * 0.1)} L${f(a.x + (b.x - a.x) * 0.45)} ${f(a.y + (b.y - a.y) * 0.45 + 2)} `;
    }
    body.appendChild(svgEl("path", { class: "midgardRings", d: rings }));
    body.appendChild(svgEl("path", { class: "midgardHatch", d: hatch }));
  });
  // しっぽ（水面から先だけ出して、くるっと巻く）
  body.appendChild(svgEl("path", { class: "midgardWake", d: "M-176 2 q7 -3 14 0" }));
  body.appendChild(svgEl("path", { class: "midgardSkin", d: "M-160 0 C-162 -14 -172 -22 -180 -18 C-186 -15 -184 -8 -178 -9 C-174 -10 -174 -14 -178 -14 C-172 -18 -166 -10 -166 0 Z" }));
  // 首と頭（左上へ持ち上げて、右を向いて口をあける）
  body.appendChild(svgEl("path", { class: "midgardWake", d: "M8 2 q8 -3 16 0" }));
  body.appendChild(svgEl("path", { class: "midgardFin", d: "M14 -20 L6 -30 L16 -32 L10 -44 L22 -44 L20 -56 L30 -54 L28 -38 L22 -24 Z" }));
  body.appendChild(svgEl("path", { class: "midgardSkin", d: "M12 0 C12 -28 16 -50 30 -62 L40 -56 C30 -46 24 -28 24 0 Z" }));
  body.appendChild(svgEl("path", { class: "midgardRings", d: "M22 -8 L14 -8 M23 -18 L14 -19 M24 -28 L16 -30 M27 -38 L19 -41 M31 -47 L24 -51" }));
  body.appendChild(svgEl("path", { class: "midgardSkin", d: "M26 -62 C30 -72 42 -76 54 -73 C62 -71 68 -68 70 -64 L54 -62 L66 -55 C58 -51 48 -50 40 -52 C32 -54 26 -57 26 -62 Z" }));
  body.appendChild(svgEl("path", { class: "midgardMouth", d: "M54 -62 L70 -64 L66 -55 Z" }));
  body.appendChild(svgEl("path", { class: "midgardLine", d: "M58 -63 l1.5 3 l1.5 -3.2 M62 -63.5 l1.5 3 l1.5 -3.3 M58 -57 l1.5 -2.6 l1.5 2.8" }));
  body.appendChild(svgEl("path", { class: "midgardFin", d: "M32 -68 L22 -82 L30 -74 L24 -88 L38 -72 Z" }));
  body.appendChild(svgEl("path", { class: "midgardLine", d: "M66 -68 l2 -0.5 M36 -60 q6 3 14 1" }));
  body.appendChild(svgEl("circle", { class: "midgardEye", cx: 46, cy: -67, r: 2.2 }));
  g.appendChild(body);
  return g;
}

// 方位のマーク（地面に寝かせて描く）と、そこから海に広がる方位の線
function renderCompassRose() {
  const c = seaLife().compass, layer = svgEl("g", { class: "compassLayer" });
  if (!c) return layer;
  const { x, y } = c, R = 74;
  const clip = svgEl("clipPath", { id: "worldClip" });
  clip.appendChild(svgEl("rect", { x: 0, y: 0, width: WORLD_W, height: WORLD_H }));
  layer.appendChild(clip);
  const lines = svgEl("g", { class: "rhumbLines", "clip-path": "url(#worldClip)" });
  for (let k = 0; k < 16; k++) {
    const a = (k / 16) * Math.PI * 2;
    lines.appendChild(svgEl("line", { class: k % 2 ? "minor" : "", x1: x + Math.cos(a) * R, y1: y + Math.sin(a) * R, x2: x + Math.cos(a) * 3000, y2: y + Math.sin(a) * 3000 }));
  }
  layer.appendChild(lines);
  const rose = svgEl("g", { class: "compassRose", transform: `translate(${x} ${y})` });
  if (MAP_ART.has("map_compass")) {
    // 絵の方位の星を地面に寝かせて（地面のつぶしにまかせる）、外に細い輪を1本
    rose.appendChild(svgEl("circle", { class: "roseRing", r: R }));
    rose.appendChild(svgEl("image", { class: "roseArt", href: "art/map_compass.png", x: -R, y: -R, width: R * 2, height: R * 2 }));
    layer.appendChild(rose);
    return layer;
  }
  rose.appendChild(svgEl("circle", { class: "roseRing", r: R }));
  rose.appendChild(svgEl("circle", { class: "roseRing inner", r: R - 7 }));
  rose.appendChild(svgEl("circle", { class: "roseRing inner", r: R * 0.42 }));
  const ticks = [];
  for (let k = 0; k < 32; k++) { const a = (k / 32) * Math.PI * 2, r0 = R - (k % 4 ? 4 : 7); ticks.push(`M${(Math.cos(a) * r0).toFixed(1)} ${(Math.sin(a) * r0).toFixed(1)} L${(Math.cos(a) * R).toFixed(1)} ${(Math.sin(a) * R).toFixed(1)}`); }
  rose.appendChild(svgEl("path", { class: "roseTicks", d: ticks.join(" ") }));
  // 星の先：ななめの短い4本 → 上下左右の長い4本（左右で明るさを分ける）
  const point = (a, len, w, klass) => {
    const tip = { x: Math.cos(a) * len, y: Math.sin(a) * len }, l = { x: Math.cos(a - Math.PI / 2) * w, y: Math.sin(a - Math.PI / 2) * w }, r = { x: Math.cos(a + Math.PI / 2) * w, y: Math.sin(a + Math.PI / 2) * w };
    rose.appendChild(svgEl("path", { class: `rosePoint light ${klass}`, d: `M0 0 L${l.x.toFixed(1)} ${l.y.toFixed(1)} L${tip.x.toFixed(1)} ${tip.y.toFixed(1)} Z` }));
    rose.appendChild(svgEl("path", { class: `rosePoint dark ${klass}`, d: `M0 0 L${r.x.toFixed(1)} ${r.y.toFixed(1)} L${tip.x.toFixed(1)} ${tip.y.toFixed(1)} Z` }));
  };
  [1, 3, 5, 7].forEach((k) => point((k * Math.PI) / 4, R * 0.55, 6, "small"));
  [0, 1, 2, 3].forEach((k) => point((k * Math.PI) / 2 - Math.PI / 2, R - 2, 9, k === 0 ? "north" : ""));
  rose.appendChild(svgEl("circle", { class: "roseHub", r: 3.5 }));
  layer.appendChild(rose);
  return layer;
}

function renderRivers() {
  const layer = svgEl("g", { class: "riverLayer" });
  mapRivers().forEach((river) => {
    const third = Math.max(2, Math.floor(river.length / 3));
    [0, 1, 2].forEach((part) => {
      const pts = river.slice(part * third, part === 2 ? river.length : (part + 1) * third + 1);
      if (pts.length > 1) layer.appendChild(svgEl("path", { class: `river w${part}`, d: linePath(pts) }));
    });
  });
  return layer;
}
function renderRoads() {
  const layer = svgEl("g", { class: "roadLayer" });
  const roads = mapRoads();
  roads.forEach((road) => layer.appendChild(svgEl("path", { class: `roadEdge ${road.main ? "main" : ""}`, d: linePath(road.points) })));
  roads.forEach((road) => layer.appendChild(svgEl("path", { class: `road ${road.main ? "main" : ""}`, d: linePath(road.points) })));
  return layer;
}

// 名前のふだ：ほかの名前や建物と重ならない置き場所を、近い順にためしてえらぶ
function renderLabels(layer) {
  const boxes = [], placed = [];
  const box = (x0, y0, x1, y1) => ({ x0, y0, x1, y1 });
  state.map.cities.forEach((c) => boxes.push(box(c.x - 17, screenY(c.y) - 33, c.x + 17, screenY(c.y) + 6)));
  state.dungeons.forEach((d) => boxes.push(box(d.x - 28, screenY(d.y) - 50, d.x + 28, screenY(d.y) + 8)));
  state.mines.forEach((m) => boxes.push(box(m.x - 14, screenY(m.y) - 27, m.x + 14, screenY(m.y) + 5)));
  state.map.resources.forEach((r) => boxes.push(box(r.x - 12, screenY(r.y) - 23, r.x + 12, screenY(r.y) + 3)));
  const freeRuins = state.map.ruins.filter((r) => !state.dungeons.some((d) => d.ruinId === r.id));
  freeRuins.forEach((r) => boxes.push(box(r.x - 23, screenY(r.y) - 35, r.x + 23, screenY(r.y) + 3)));
  // 山は文字の後ろに少しだけ見えてよいので、軽くさける
  const peaks = state.map.terrainMarks.filter((m) => m.terrain === "mountain").map((m) => box(m.x - 15 * m.scale, screenY(m.y) - 24 * m.scale, m.x + 15 * m.scale, screenY(m.y)));
  const overlap = (a, b) => Math.max(0, Math.min(a.x1, b.x1) - Math.max(a.x0, b.x0)) * Math.max(0, Math.min(a.y1, b.y1) - Math.max(a.y0, b.y0));
  const items = [
    ...state.map.cities.map((c) => ({ text: c.name, x: c.x, y: screenY(c.y), size: c.capital ? 36 : 30, klass: c.capital ? "capital" : "town", rank: c.capital ? 0 : 1, gap: 20, top: 34 })),
    ...freeRuins.map((r) => ({ text: `${r.name}（廃墟）`, x: r.x, y: screenY(r.y), size: 22, klass: "ruin", rank: 2, gap: 26, top: 36 })),
  ].sort((a, b) => a.rank - b.rank);
  items.forEach((item) => {
    const w = item.text.length * item.size, h = item.size, g = item.gap;
    const spots = [
      { a: "start", x: item.x + g, y: item.y - 4 }, { a: "end", x: item.x - g, y: item.y - 4 },
      { a: "middle", x: item.x, y: item.y + h + 4 }, { a: "middle", x: item.x, y: item.y - item.top - 4 },
      { a: "start", x: item.x + g - 4, y: item.y - item.top + 4 }, { a: "start", x: item.x + g - 4, y: item.y + h },
      { a: "end", x: item.x - g + 4, y: item.y - item.top + 4 }, { a: "end", x: item.x - g + 4, y: item.y + h },
      { a: "start", x: item.x + g + 18, y: item.y + h * 1.6 }, { a: "end", x: item.x - g - 18, y: item.y - item.top - h * 0.6 },
    ];
    let best = null;
    spots.forEach((s, i) => {
      const x0 = s.a === "start" ? s.x : s.a === "end" ? s.x - w : s.x - w / 2;
      const b = box(x0 - 4, s.y - h * 0.86 - 3, x0 + w + 4, s.y + h * 0.18 + 3);
      let cost = i * 12;
      placed.forEach((p) => { cost += overlap(b, p) * 6; });
      boxes.forEach((p) => { cost += overlap(b, p) * 5; });
      peaks.forEach((p) => { cost += overlap(b, p) * 0.3; });
      cost += (Math.max(0, -b.x0) + Math.max(0, b.x1 - WORLD_W) + Math.max(0, -b.y0) + Math.max(0, b.y1 - MAP_H)) * h * 4;
      if (!best || cost < best.cost) best = { cost, s, b };
    });
    placed.push(best.b);
    const text = svgEl("text", { class: `mapLabel ${item.klass}`, x: best.s.x.toFixed(1), y: best.s.y.toFixed(1), "text-anchor": best.s.a, style: `font-size:${item.size}px` });
    text.textContent = item.text;
    layer.appendChild(text);
  });
}

// 地形のしるし。upright=false は地面に寝ているもの（湿地・海辺。縦をつぶした地面の中で描く）、
// upright=true は立っているもの（山・木。ななめの位置に立てて、奥から手前の順に描く）
// 地図の絵（art/map_*.png）。足もとが絵の下のはしの真ん中。size は地図の上の大きさ（正方形）
const MAP_ART = new Set(["map_mountain1", "map_mountain2", "map_mountain3", "map_tree1", "map_tree2", "map_tree3", "map_town", "map_capital", "map_cave", "map_tower", "map_ruin_dungeon", "map_ruin", "map_mine", "map_ore", "map_mana", "map_serpent", "map_compass"]);
function mapSprite(name, x, foot, w, h = w, klass = "mapSprite") {
  // 絵の下に少し透明なすきまがあるので、その分だけ下げる
  return svgEl("image", { class: klass, href: `art/${name}.png`, x: (x - w / 2).toFixed(1), y: (foot - h * 0.985).toFixed(1), width: w.toFixed(1), height: h.toFixed(1), preserveAspectRatio: "xMidYMax meet" });
}
// 同じ場所ならいつも同じ形（地図を作り直しても変わらない）
function markPick(mark, n) { return Math.abs(Math.round(mark.x * 7 + mark.y * 13)) % n; }
function mountainArt(mark) { return mark.scale >= 1.45 ? "map_mountain1" : ["map_mountain1", "map_mountain2", "map_mountain3", "map_mountain2"][markPick(mark, 4)]; }
function treeArt(mark) { return ["map_tree1", "map_tree1", "map_tree2", "map_tree1", "map_tree2", "map_tree3"][markPick(mark, 6)]; }

function renderTerrainLayer(upright) {
  const layer = svgEl("g", { class: upright ? "terrainLayer standing" : "terrainLayer" });
  const marks = state.map.terrainMarks.filter((m) => (m.terrain === "mountain" || m.terrain === "forest") === upright);
  [...marks].sort((a, b) => a.y - b.y).forEach((mark) => {
    const x = mark.x, k = mark.scale;
    if (mark.terrain === "mountain" && MAP_ART.has(mountainArt(mark))) {
      layer.appendChild(mapSprite(mountainArt(mark), x, screenY(mark.y) + 3 * k, 36 * k));
    } else if (mark.terrain === "forest" && MAP_ART.has(treeArt(mark))) {
      layer.appendChild(mapSprite(treeArt(mark), x, screenY(mark.y) + 1, 28 * k));
    } else if (mark.terrain === "mountain") {
      const y = screenY(mark.y), w = 15 * k, h = 24 * k, g = svgEl("g", { class: "mountain3d" });
      g.appendChild(svgEl("ellipse", { class: "spriteShadow", cx: x + 4 * k, cy: y + 2, rx: w * 1.05, ry: w * 0.32 }));
      g.appendChild(svgEl("path", { class: "mountainLit", d: `M${x - w} ${y} L${x} ${y - h} L${x + 2 * k} ${y} Z` }));
      g.appendChild(svgEl("path", { class: "mountainDark", d: `M${x} ${y - h} L${x + w} ${y} L${x + 2 * k} ${y} Z` }));
      g.appendChild(svgEl("path", { class: "mountainSnow", d: `M${x - w * 0.3} ${y - h * 0.7} L${x} ${y - h} L${x + w * 0.3} ${y - h * 0.7} L${x + w * 0.08} ${y - h * 0.62} L${x - w * 0.1} ${y - h * 0.72} Z` }));
      layer.appendChild(g);
    } else if (mark.terrain === "forest") {
      const y = screenY(mark.y), g = svgEl("g", { class: "tree" });
      g.appendChild(svgEl("ellipse", { class: "spriteShadow", cx: x + 3 * k, cy: y + 1, rx: 9 * k, ry: 3 * k }));
      g.appendChild(svgEl("line", { x1: x, y1: y, x2: x, y2: y - 6 * k }));
      g.appendChild(svgEl("path", { d: `M${x} ${y - 24 * k} L${x - 9 * k} ${y - 5 * k} H${x + 9 * k} Z` }));
      g.appendChild(svgEl("path", { class: "treeShade", d: `M${x} ${y - 24 * k} L${x + 9 * k} ${y - 5 * k} H${x + 2 * k} Z` }));
      layer.appendChild(g);
    } else if (mark.terrain === "swamp") {
      layer.appendChild(svgEl("path", { class: "swamp", d: `M${x - 13} ${mark.y} C${x - 5} ${mark.y - 8}, ${x + 5} ${mark.y + 8}, ${x + 13} ${mark.y}` }));
    } else if (mark.terrain === "coast") {
      layer.appendChild(svgEl("path", { class: "coast", d: `M${x - 12} ${mark.y} C${x - 5} ${mark.y + 6}, ${x + 5} ${mark.y - 6}, ${x + 12} ${mark.y}` }));
    }
  });
  return layer;
}

// 街：小さな家（正面の壁・屋根）。rect は前と同じく街をえらぶ所
function renderCity(city) {
  const x = city.x, y = screenY(city.y), w = city.capital ? 15 : 12;
  const g = svgEl("g", { class: `city ${city.capital ? "capital" : ""}`, "data-kind": "city", "data-id": city.id });
  const art = city.capital ? "map_capital" : "map_town";
  if (MAP_ART.has(art)) {
    // えらぶ所は今までと同じ大きさの見えない四角
    g.appendChild(svgEl("rect", { class: "artHit", x: x - w / 2 - 4, y: y - w, width: w + 8, height: w, rx: 1 }));
    g.appendChild(mapSprite(art, x, y + 4, city.capital ? 78 : 58));
    return g;
  }
  g.appendChild(svgEl("ellipse", { class: "spriteShadow", cx: x + 3, cy: y + 2, rx: w + 5, ry: 5 }));
  g.appendChild(svgEl("rect", { x: x - w / 2 - 4, y: y - w, width: w + 8, height: w, rx: 1 }));
  g.appendChild(svgEl("path", { class: "cityRoof", d: `M${x - w / 2 - 7} ${y - w} L${x} ${y - w * 1.9} L${x + w / 2 + 7} ${y - w} Z` }));
  g.appendChild(svgEl("rect", { class: "cityDoor", x: x - 2.5, y: y - 6, width: 5, height: 6 }));
  return g;
}

function renderResource(resource) {
  const art = resource.type === "ore" ? "map_ore" : "map_mana";
  if (MAP_ART.has(art)) { const g = svgEl("g", { class: `resourceIcon ${resource.type}` }); g.appendChild(mapSprite(art, resource.x, screenY(resource.y) + 3, 36)); return g; }
  const g = svgEl("g", { class: `resourceIcon ${resource.type}`, transform: `translate(${resource.x} ${screenY(resource.y) - 9})` });
  g.appendChild(svgEl("ellipse", { class: "spriteShadow", cx: 2, cy: 10, rx: 10, ry: 3.5 }));
  if (resource.type === "ore") {
    g.appendChild(svgEl("path", { d: "M0 -10 L11 -2 L7 11 L-8 10 L-12 -3 Z" }));
  } else {
    g.appendChild(svgEl("path", { d: "M0 -13 C9 -5 10 4 0 13 C-10 4 -9 -5 0 -13 Z" }));
    g.appendChild(svgEl("circle", { cx: 0, cy: 2, r: 3 }));
  }
  return g;
}

// 建物の形（塔・廃墟）。x,y は足もとの中心
function towerPath(x, y) { return `M${x - 14} ${y + 17} L${x - 14} ${y - 14} L${x - 19} ${y - 14} L${x - 19} ${y - 24} L${x - 11} ${y - 24} L${x - 11} ${y - 19} L${x - 4} ${y - 19} L${x - 4} ${y - 24} L${x + 4} ${y - 24} L${x + 4} ${y - 19} L${x + 11} ${y - 19} L${x + 11} ${y - 24} L${x + 19} ${y - 24} L${x + 19} ${y - 14} L${x + 14} ${y - 14} L${x + 14} ${y + 17} Z`; }
function ruinPath(x, y) { return `M${x - 22} ${y + 15} L${x - 22} ${y - 6} L${x - 16} ${y - 10} L${x - 12} ${y - 2} L${x - 6} ${y - 16} L${x + 2} ${y - 8} L${x + 8} ${y - 20} L${x + 14} ${y - 12} L${x + 22} ${y - 4} L${x + 22} ${y + 15} Z`; }
function renderDungeon(dungeon) {
  const g = svgEl("g", { class: `facilityMarker kind-${dungeon.kind}`, "data-kind": "dungeon", "data-id": dungeon.id });
  // 足もと（地面の点）から少し上に立てて描く。光の輪は地面に寝た楕円
  const x = dungeon.x, ground = screenY(dungeon.y), y = ground - 15;
  g.appendChild(svgEl("circle", { class: "dungeonHit", cx: x, cy: y, r: 42 }));
  g.appendChild(svgEl("ellipse", { class: "dungeonHalo", cx: x, cy: ground, rx: 30, ry: 30 * TILT }));
  const art = { cave: "map_cave", tower: "map_tower", ruin: "map_ruin_dungeon" }[dungeon.kind];
  if (MAP_ART.has(art)) { g.appendChild(mapSprite(art, x, ground + 5, dungeon.kind === "tower" ? 84 : 72)); return g; }
  g.appendChild(svgEl("ellipse", { class: "spriteShadow", cx: x + 5, cy: ground + 1, rx: 24, ry: 7 }));
  if (dungeon.kind === "tower") g.appendChild(svgEl("path", { class: "cave towerBody", d: towerPath(x, y) }));
  else if (dungeon.kind === "ruin") g.appendChild(svgEl("path", { class: "cave ruinBody", d: ruinPath(x, y) }));
  else g.appendChild(svgEl("path", { class: "cave", d: `M${x - 25} ${y + 17} Q${x} ${y - 30} ${x + 25} ${y + 17} Z` }));
  g.appendChild(svgEl("path", { class: "caveMouth", d: dungeon.kind === "cave" ? `M${x - 12} ${y + 17} Q${x} ${y - 5} ${x + 12} ${y + 17} Z` : `M${x - 6} ${y + 17} L${x - 6} ${y + 4} Q${x} ${y - 3} ${x + 6} ${y + 4} L${x + 6} ${y + 17} Z` }));
  return g;
}
// ライバル「ゾルガ」のねぐら：街のそばの陸に、赤黒い洞くつで描く（物語でミルカが知らせてから。押せない）
const RIVAL_OFFSETS = [[70, 46], [-70, 46], [70, -40], [-70, -40], [0, 70], [0, -66], [100, 0], [-100, 0]];
function rivalLairSpots() {
  if (typeof rivalKnown !== "function" || !rivalKnown()) return [];
  const spots = [];
  for (const l of CompanyCore.rival(state).lairs) {
    const spot = RIVAL_OFFSETS.map(([dx, dy]) => ({ x: l.x + dx, y: l.y + dy })).find((p) => p.x > 20 && p.y > 20 && p.x < WORLD_W - 20 && p.y < WORLD_H - 20 && isLand(p) && ![...state.dungeons, ...spots].some((d) => Math.hypot(d.x - p.x, d.y - p.y) < 90));
    if (spot) spots.push({ ...l, x: spot.x, y: spot.y });
  }
  return spots;
}
function renderRivalLair(lair) {
  const g = svgEl("g", { class: "rivalLair" }), ground = screenY(lair.y);
  if (MAP_ART.has("map_cave")) g.appendChild(mapSprite("map_cave", lair.x, ground + 5, 60));
  else g.appendChild(svgEl("path", { class: "cave", d: `M${lair.x - 22} ${ground} Q${lair.x} ${ground - 40} ${lair.x + 22} ${ground} Z` }));
  const t = svgEl("text", { x: lair.x, y: ground - 50 }); t.textContent = CompanyCore.RIVAL.name; g.appendChild(t);
  return g;
}
// まだ使っていない廃墟（灰色）。建設で「廃墟を使う」をえらぶと、ここを直してダンジョンにできる
function renderRuin(ruin) {
  const g = svgEl("g", { class: "ruinMark", "data-ruin": ruin.id }), ground = screenY(ruin.y);
  if (MAP_ART.has("map_ruin")) { g.appendChild(mapSprite("map_ruin", ruin.x, ground + 5, 64)); return g; }
  g.appendChild(svgEl("ellipse", { class: "spriteShadow", cx: ruin.x + 5, cy: ground + 1, rx: 24, ry: 7 }));
  g.appendChild(svgEl("path", { d: ruinPath(ruin.x, ground - 14) }));
  return g;
}

// 素材の工場：小屋と、上の三角の屋根（rect が工場をえらぶ所）
function renderMine(mine) {
  const x = mine.x, y = screenY(mine.y), g = svgEl("g", { class: "mineGroup" });
  if (MAP_ART.has("map_mine")) {
    g.appendChild(mapSprite("map_mine", x, y + 4, 48));
    g.appendChild(svgEl("rect", { class: "mineMark artHit", "data-kind": "mine", "data-id": mine.id, x: x - 16, y: y - 30, width: 32, height: 30 }));
    return g;
  }
  g.appendChild(svgEl("ellipse", { class: "spriteShadow", cx: x + 3, cy: y + 1, rx: 15, ry: 4.5 }));
  g.appendChild(svgEl("rect", { class: "mineMark", "data-kind": "mine", "data-id": mine.id, x: x - 10, y: y - 16, width: 20, height: 16, rx: 2 }));
  g.appendChild(svgEl("path", { class: "mineRoof", d: `M${x - 13} ${y - 16} L${x} ${y - 25} L${x + 13} ${y - 16} Z` }));
  return g;
}

function renderBuildPanel() {
  const first = CompanyCore.firstBuild(state) && !state.build.relocateId, maxScale = first ? CompanyCore.FIRST_BUILD.size : maxDungeonScale();
  // 最初のダンジョンは「穴を掘る」の小だけ
  if (first && state.build.type === "dungeon") state.build.kind = CompanyCore.FIRST_BUILD.kind;
  state.build.size = clamp(state.build.size, 1, maxScale);
  // 作り方（穴を掘る・建物を建てる・廃墟を使う）と、大きさ：小・中・大のボタン（研究で大きいものが作れるようになる）
  els.sizeChoices.hidden = state.build.type === "mine";
  const freeRuins = state.map.ruins.filter((r) => !state.dungeons.some((d) => d.ruinId === r.id)).length;
  // ならびは安い順（洞くつ → 廃墟 → 塔）
  const kinds = choiceGroupHTML('id="kindSelect"', "作り方", ["cave", "ruin", "tower"].map((id) => [id, CompanyCore.dungeonKinds[id]]).map(([id, k]) => ({
    value: id, disabled: first ? id !== CompanyCore.FIRST_BUILD.kind : id === "ruin" && !freeRuins, html: `<span class="kindArt"><img src="art/${{ cave: "map_cave", tower: "map_tower", ruin: "map_ruin_dungeon" }[id]}.png" alt="" draggable="false"></span><b>${k.verb}</b><small class="kindName">${k.name}</small><small class="kindNote">${id === "ruin" ? (freeRuins ? `内装だけ・残り${freeRuins}` : "空きなし") : k.hint}</small>`,
  })), state.build.kind);
  const sizes = state.build.kind === "ruin" ? `<p class="hint">${CompanyCore.dungeonKinds.ruin.hint}。大きさは廃墟ごとに決まっています。</p>` : choiceGroupHTML('id="sizeSelect"', "ダンジョンの大きさ", [1, 2, 3].map((size) => {
    const info = CompanyCore.dungeonSizes[size];
    return { value: size, disabled: size > maxScale, html: `<span class="sizeArt" style="--cells:${info.cells}"><i></i></span><b>${info.name}</b><small>${info.cells}×${info.cells}マス</small><small class="sizeCost">${first && size > maxScale ? "2つ目から" : size > maxScale ? "研究で解放" : `素材 ${costRange(size, state.build.kind)}`}</small>` };
  }), state.build.size);
  els.sizeChoices.innerHTML = `<p class="buildStep"><i>1</i>作り方を選ぶ<small>${first ? "最初のダンジョンは「穴を掘る」の小から。2つ目から廃墟・塔・大きいダンジョンも作れる" : "安いのは「穴を掘る」と「廃墟を使う」"}</small></p><div class="kindChoices">${kinds}</div>`
    + `<p class="buildStep"><i>2</i>大きさを選ぶ</p>${sizes}`
    + `<p class="buildStep"><i>3</i>地図で場所を選ぶ<small>建てたあと：中を作る → 魔物と宝 → 公開</small></p>`;
  els.buildTypeDungeon.classList.toggle("active", state.build.type === "dungeon");
  els.buildTypeMine.classList.toggle("active", state.build.type === "mine");
  const sample = state.build.type === "mine" ? buildCostAt(WORLD_W / 2, WORLD_H / 2) : state.build.kind === "ruin" ? costRange(1, "ruin") : costRange(state.build.size, state.build.kind);
  els.buildHint.textContent = state.build.armed
    ? (state.build.kind === "ruin" ? "地図の廃墟（灰色の建物）をえらぼう。" : "地図で場所をえらぼう。海には作れません。")
    : `必要な素材の目安: ${sample}。場所によって変わります。`;
  if(state.build.relocateId)els.buildHint.textContent="移転先をえらぼう。社員・魔物・宝を引き継ぎます。費用はカーソルの横に表示します。";
}

// 地形によって変わる建設費のはば（いちばん安い〜いちばん高い）
function costRange(size, kind) {
  const costs = Object.keys(TERRAIN).map((t) => CompanyCore.constructionCost(t, size, kind));
  const lo = Math.min(...costs), hi = Math.max(...costs);
  return lo === hi ? `${lo}` : `${lo}〜${hi}`;
}

function monsterTypeResearchCost() {
  return 45 + state.research.monsterTypes * 35;
}

function monsterLevelResearchCost() {
  return 30 + state.research.monsterLevel * 25;
}

function demonTrainingCost() {
  return 70 + (state.demons.training || 0) * 35;
}

function deptOpenAny() { return CompanyCore.DEPT_IDS.some((k) => state.talksSeen.includes(CompanyCore.DEPTS[k].talk)); }
function renderResearchPanel() {
  const nextMonster = MONSTERS[state.research.monsterTypes];
  const typeDone = state.research.monsterTypes >= MONSTERS.length;
  const levelDone = state.research.monsterLevel >= MAX_MONSTER_LEVEL;
  const canLevelResearch = !levelDone;
  const typeCost = monsterTypeResearchCost();
  const levelCost = monsterLevelResearchCost();
  const trainingCost = demonTrainingCost();
  els.researchPanel.innerHTML = `
    <div class="researchHeader">
      <b>研究</b>
      <span>魔族スキルLv${demonSkillLevel()}</span>
    </div>
    <div class="researchActions">
      <button class="smallButton" data-research="type" type="button" ${typeDone || state.material < typeCost ? "disabled" : ""}>
        種類研究 ${typeDone ? "完了" : `素材${typeCost}`}
      </button>
      <button class="smallButton" data-research="level" type="button" ${!canLevelResearch || state.material < levelCost ? "disabled" : ""}>
        Lv研究 ${levelDone ? "完了" : `素材${levelCost}`}
      </button>
      ${deptOpenAny() ? `<button class="smallButton" data-research="dept" type="button" ${state.research.dept >= CompanyCore.DEPT_RESEARCH_MAX || state.maka < CompanyCore.deptResearchCost(state) ? "disabled" : ""}>
        部署の研修 ${state.research.dept >= CompanyCore.DEPT_RESEARCH_MAX ? "完了" : `魔貨${CompanyCore.deptResearchCost(state)}`}
      </button>` : ""}
      <button class="smallButton" data-research="demon" type="button" ${demonSkillLevel()>=CompanyCore.MAX_SIZE-1 || totalDemonCount() <= 0 || state.maka < trainingCost ? "disabled" : ""}>
        建設の研究 ${demonSkillLevel()>=CompanyCore.MAX_SIZE-1?"完了":`魔貨${trainingCost}`}
      </button>
    </div>
    <div class="researchMeta">
      <span>魔物 ${state.research.monsterTypes}/${MONSTERS.length}${nextMonster ? ` 次: ${nextMonster.name}` : ""} / Lv${state.research.monsterLevel}</span>
      <span>建てられる大きさ ${CompanyCore.dungeonSizes[maxDungeonScale()].name}まで</span>
      ${deptOpenAny() ? `<span>部署の研修 ${state.research.dept}/${CompanyCore.DEPT_RESEARCH_MAX}（どの部の担当も Lv＋${state.research.dept} の働き）</span>` : ""}
    </div>
  `;
}

function renderDetail() {
  if (!state.selected) {
    els.detailPanel.hidden = true;
    return;
  }
  const item = findSelected();
  if (!item) {
    state.selected = null;
    els.detailPanel.hidden = true;
    return;
  }
  els.detailPanel.hidden = false;
  if (state.selected.type === "dungeon") renderDungeonDetail(item);
  if (state.selected.type === "city") renderCityDetail(item);
  if (state.selected.type === "mine") renderMineDetail(item);
}

function renderCityDetail(city) {
  els.detailTitle.textContent = city.name;
  els.detailBody.innerHTML = `
    <div class="kpis">
      <div class="kpi"><span>人口圧</span><strong>${populationAt(city.x, city.y)}</strong></div>
      <div class="kpi"><span>規模</span><strong>${city.size}</strong></div>
      <div class="kpi"><span>警戒</span><strong>${city.capital ? "高" : "中"}</strong></div>
    </div>
    <div class="infoBox"><span>立地メモ</span><b>街の近くは来訪者が多い反面、ダンジョンが駆逐されやすくなります。</b></div>
  `;
}

function renderMineDetail(mine) {
  els.detailTitle.textContent = mine.name;
  els.detailBody.innerHTML = `
    <div class="kpis">
      <div class="kpi"><span>月産</span><strong>${mine.yield}</strong></div>
      <div class="kpi"><span>地形</span><strong>${TERRAIN[mine.terrain].name}</strong></div>
      <div class="kpi"><span>累計</span><strong>${mine.total}</strong></div>
    </div>
    <div class="infoBox"><span>役割</span><b>毎月、素材を生産します。ダンジョン拡張と宝の設置の土台です。</b></div>
  `;
}

function renderLog() {
  els.log.innerHTML = state.log.map((item) => `<li>${item}</li>`).join("");
}

function findSelected() {
  if (state.selected.type === "dungeon") return state.dungeons.find((item) => item.id === state.selected.id);
  if (state.selected.type === "city") return state.map.cities.find((item) => item.id === state.selected.id);
  if (state.selected.type === "mine") return state.mines.find((item) => item.id === state.selected.id);
  return null;
}

// クリックした所にいちばん近い施設・街。絵は足もとから上に立てて描くので、
// 見た目の位置（ななめの画面の上での絵の中心）どうしの距離でくらべる
function nearestClickableFacility(point) {
  if (!point) return null;
  const px = point.x, py = screenY(point.y);
  const items = [
    ...state.dungeons.map((d) => ({ type: "dungeon", id: d.id, x: d.x, y: screenY(d.y) - 15 })),
    ...state.mines.map((m) => ({ type: "mine", id: m.id, x: m.x, y: screenY(m.y) - 10 })),
    ...state.map.cities.map((c) => ({ type: "city", id: c.id, x: c.x, y: screenY(c.y) - 8 })),
  ];
  const best = items.reduce((b, item) => { const d = Math.hypot(item.x - px, item.y - py); return !b || d < b.d ? { ...item, d } : b; }, null);
  return best && best.d <= Math.max(48, 22 / mapPixelsPerWorld()) ? { type: best.type, id: best.id } : null;
}

function mapPoint(event) {
  const svg = els.map.querySelector("svg");
  if (!svg) return null;
  const point = svg.createSVGPoint();
  point.x = event.clientX;
  point.y = event.clientY;
  const transformed = point.matrixTransform(svg.getScreenCTM().inverse());
  return {
    x: (transformed.x - state.view.x) / state.view.scale,
    y: (transformed.y - state.view.y) / state.view.scale / TILT,
  };
}

function buildAt(point) {
  // 最初のダンジョンは「穴を掘る」の小だけ（画面でえらべなくしてあるが、念のためここでもそろえる）
  if (state.build.type === "dungeon" && CompanyCore.firstBuild(state)) { state.build.kind = CompanyCore.FIRST_BUILD.kind; state.build.size = CompanyCore.FIRST_BUILD.size; }
  if (!point || !isLand(point)) {
    addLog("海上には建設できません。陸地を選んでください。");
    return;
  }
  const cost = buildCostAt(point.x, point.y);
  if (state.material < cost) {
    addLog(`素材が足りません。必要素材${cost} / 所持${state.material}`);
    return;
  }
  state.material -= cost;
  const terrain = terrainAt(point.x, point.y);
  const ruin = state.build.type === "dungeon" && state.build.kind === "ruin" ? ruinNear(point, 1) : null;
  if (state.build.type === "mine") {
    const mine = {
      id: `mine-${state.nextId++}`,
      investedMaterials:cost,
      name: `採掘施設${state.mines.length + 1}`,
      x: point.x,
      y: point.y,
      terrain,
      yield: miningPreview(point.x,point.y).yield,
      total: 0,
    };
    state.mines.push(mine);
    state.selected = { type: "mine", id: mine.id };
    addLog(`${mine.name}を建設。月産素材${mine.yield}。`);
  } else {
    const dungeon = newDungeon({
      id: `dungeon-${state.nextId++}`,
      investedMaterials: cost,
      name: `第${state.dungeons.length + 1}ダンジョン`,
      x: point.x,
      y: point.y,
      terrain,
      size: ruin ? ruin.size : state.build.size,
      kind: ruin ? "ruin" : state.build.kind,
      ruinId: ruin ? ruin.id : null,
      ...(ruin ? { name: `${ruin.name}ダンジョン`, rooms: CompanyCore.ruinRooms(), awareness: CompanyCore.RUIN_AWARENESS } : {}),
      bossId: state.dungeons.length === 0 ? state.people.find((p) => !CompanyCore.assignment(state, p.id))?.id || null : null,
    });
    if (CompanyCore.dungeonKinds[dungeon.kind].rocks) dungeon.rocks = CompanyCore.makeRocks(dungeon);
    state.dungeons.push(dungeon);
    state.selected = { type: "dungeon", id: dungeon.id };
    addLog(ruin ? `${ruin.name}を直してダンジョンにした。中の形は昔のまま残っています。魔物と宝を置いて「公開する」を押せば営業できます。` : `${dungeon.name}（${CompanyCore.dungeonKinds[dungeon.kind].name}）を建設。中を作り、魔物と宝を置いて「公開する」を押すと営業を始められます。`);
  }
  state.build.armed = false;
}

function researchMonsters(kind) {
  if(state.outcome||state.settlement)return;
  if (kind === "dept") { const r = CompanyCore.researchDept(state); addLog(r.message); return; }
  if (kind === "demon") {
    if(demonSkillLevel()>=CompanyCore.MAX_SIZE-1)return;
    const cost = demonTrainingCost();
    if (totalDemonCount() <= 0 || state.maka < cost) return;
    const oldSkill = demonSkillLevel();
    state.maka -= cost;
    state.demons.training += 2;
    const newSkill = demonSkillLevel();
    addLog(newSkill > oldSkill
      ? `建設の研究が完了。建設スキルLv${newSkill}に上がり、「${CompanyCore.dungeonSizes[maxDungeonScale()].name}」のダンジョンまで建てられるようになりました。`
      : `魔族を鍛錬。次の建設スキルまであと${2 - (state.demons.training % 2)}回。`);
    return;
  }
  if (kind === "type") {
    const cost = monsterTypeResearchCost();
    if (state.research.monsterTypes >= MONSTERS.length || state.material < cost) return;
    state.material -= cost;
    const unlocked = MONSTERS[state.research.monsterTypes];
    state.research.monsterTypes += 1;
    addLog(`魔物種類研究が完了。${unlocked.name}Lv1を仕入れられるようになりました。`);
    return;
  }
  if (kind === "level") {
    const cost = monsterLevelResearchCost();
    if (state.research.monsterLevel >= MAX_MONSTER_LEVEL || state.material < cost) return;
    state.material -= cost;
    state.research.monsterLevel += 1;
    addLog(`魔物Lv研究が完了。Lv${state.research.monsterLevel}の仕入れが解禁されました。`);
  }
}

function showTooltip(event, html) {
  els.tooltip.hidden = false;
  els.tooltip.innerHTML = html;
  const rect = els.map.getBoundingClientRect();
  const k = stageScale(), w = rect.width / k, h = rect.height / k;
  els.tooltip.style.left = `${clamp((event.clientX - rect.left) / k + 16, 8, w - 260)}px`;
  els.tooltip.style.top = `${clamp((event.clientY - rect.top) / k + 16, 8, h - 120)}px`;
}

function hideTooltip() {
  els.tooltip.hidden = true;
}

function handleMapClick(event) {
  if (state.view.moved) {
    state.view.moved = false;
    return;
  }
  const point = mapPoint(event);
  const nearby = !state.build.armed ? nearestClickableFacility(point) : null;
  if(nearby){state.selected=nearby;render();return;}
  const target = event.target.closest("[data-kind]");
  if (target && !state.build.armed) {
    state.selected = { type: target.dataset.kind, id: target.dataset.id };
    render();
    return;
  }
  if (state.build.armed) {
    buildAt(point);
    render();
  }
}

function handleMapMove(event) {
  if (state.view.dragging) return;
  const target = event.target.closest("[data-kind]");
  if (target && !state.build.armed) {
    const item = target.dataset.kind === "city"
      ? state.map.cities.find((c) => c.id === target.dataset.id)
      : target.dataset.kind === "dungeon"
        ? state.dungeons.find((d) => d.id === target.dataset.id)
        : state.mines.find((m) => m.id === target.dataset.id);
    if (item) {
      const body = target.dataset.kind === "dungeon"
        ? `<b>${item.name}</b><span>来訪者 ${item.last.visitors} / 魂 ${item.last.souls} / 魔物 ${totalGarrison(item)}/${dungeonCapacity(item)}</span>`
        : target.dataset.kind === "city"
          ? `<b>${item.name}</b><span>人口圧 ${populationAt(item.x, item.y)} / ${item.capital ? "王都" : "街"}</span>`
          : `<b>${item.name}</b><span>月産素材 ${item.yield}</span>`;
      showTooltip(event, body);
      return;
    }
  }
  const point = mapPoint(event);
  if (state.build.armed && point && isLand(point)) {
    const site = siteLabel(point.x, point.y);
    if(state.build.relocateId){const d=state.dungeons.find(d=>d.id===state.build.relocateId);if(d){showTooltip(event,`<b>移転の候補</b><span>${site.city?`つながる街：${site.city.city.name}`:"街からの道がありません"}</span><span>必要な素材 ${CompanyCore.relocationQuote(d,site.terrain)} / 手持ち ${state.material}</span><span>社員・魔物・宝を引き継ぎます</span>`);return;}}
    if (state.build.type === "dungeon" && state.build.kind === "ruin") {
      const ruin = ruinNear(point);
      showTooltip(event, ruin ? `<b>${ruin.name}（廃墟）</b><span>大きさ: ${CompanyCore.dungeonSizes[ruin.size].name}（${CompanyCore.dungeonSizes[ruin.size].cells}×${CompanyCore.dungeonSizes[ruin.size].cells}マス）</span><span>中の形が残っている・うわさで認知度が高い</span><span>${site.city ? `つながる街: ${site.city.city.name}` : "注意：街から陸の道がありません"}</span><span>直すのに必要な素材: ${site.cost} / 持っている素材: ${state.material}</span>` : `<b>廃墟をえらぼう</b><span>地図の灰色の建物が廃墟です</span>`);
      return;
    }
    if (state.build.type === "mine") {
      showTooltip(event, `<b>素材を掘る工場の候補</b><span>地形: ${TERRAIN[site.terrain].name}</span><span>毎月とれる素材: ${site.mining.yield}個</span><span>資源ボーナス: ${site.mining.bonus ? "あり" : "なし"}</span><span>建設に必要な素材: ${site.cost}</span>`);
      return;
    }
    showTooltip(event, `<b>${CompanyCore.dungeonKinds[state.build.kind].name}の候補</b><span>地形: ${TERRAIN[site.terrain].name}</span><span>人口密度: ${site.pop > 55 ? "高" : site.pop > 22 ? "中" : "低"}</span><span>討伐される危険: ${site.risk}</span><span>${site.city ? `つながる街: ${site.city.city.name}` : "注意：街から陸の道がありません"}</span><span>来訪の目安: ${site.visitors}（安い宝を置いた場合）</span><span>必要な素材: ${site.cost} / 持っている素材: ${state.material}</span>`);
  } else {
    hideTooltip();
  }
}

if(typeof document!=="undefined") {
els.map.addEventListener("click", handleMapClick);
els.map.addEventListener("pointermove", handleMapMove);
els.map.addEventListener("pointerleave", hideTooltip);
installMapInteractions();
window.addEventListener("resize",applyMapTransform);

els.researchPanel.addEventListener("click", (event) => {
  const button = event.target.closest("[data-research]");
  if (!button) return;
  researchMonsters(button.dataset.research);
  render();
});

els.buildTypeDungeon.addEventListener("click", () => {
  state.build.type = "dungeon";
  renderBuildPanel();
});
els.buildTypeMine.addEventListener("click", () => {
  state.build.type = "mine";
  renderBuildPanel();
});
els.sizeChoices.addEventListener("change", (e) => {
  if (e.target.id === "kindSelect" && CompanyCore.dungeonKinds[e.target.value]) state.build.kind = e.target.value;
  else if (e.target.id === "sizeSelect") state.build.size = Number(e.target.value);
  else return;
  renderBuildPanel();
});
els.startBuildBtn.addEventListener("click", () => {
  state.build.relocateId=null;
  state.build.armed = true;
  state.selected = null;
  addLog("建設モード: マップ上の陸地をクリックして設置してください。");
  render();
});
els.closeDetailBtn.addEventListener("click", () => {
  state.selected = null;
  renderDetail();
});
els.nextMonthBtn.addEventListener("click", () => advanceMonth());
els.sellSoulsBtn.addEventListener("click", () => sellSouls());
els.resetBtn.addEventListener("click", () => {
  if (!window.confirm("今の冒険をやめて、はじめから遊びますか？ 手動セーブは残ります。")) return;
  state = initialState();
  render();
});

render();
}
