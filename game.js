"use strict";

const WORLD_W = 2400;
const WORLD_H = 1400;
const SVG_NS = "http://www.w3.org/2000/svg";
// 世界地図は「ななめ上から見下ろす」形で描く。地面は縦を TILT 倍につぶし、山・木・街・ダンジョンは立てて描く。
// 陸のふちには CLIFF の厚み（がけ）をつける。保存する座標（x,y）は真上から見た世界の座標のまま
const TILT = 0.62, CLIFF = 24, MAP_H = Math.round(WORLD_H * TILT + CLIFF + 30);
function screenY(y) { return y * TILT; }

const RUIN_NAMES = ["古い砦", "忘れられた塔", "石の神殿"];
const TERRAIN = {
  plains: { name: "平地", cost: 1.8, visitors: 1.12, danger: 1.2 },
  forest: { name: "森", cost: 0.92, visitors: 0.86, danger: 0.9 },
  mountain: { name: "山地", cost: 0.62, visitors: 0.64, danger: 0.72 },
  swamp: { name: "湿地", cost: 1.08, visitors: 0.58, danger: 0.76 },
  coast: { name: "海岸", cost: 1.15, visitors: 0.95, danger: 0.95 },
};

const MONSTERS = [
  { id: "slime", name: "スライム", cost: 2, power: 1 },
  { id: "bat", name: "コウモリ", cost: 3, power: 1.25 },
  { id: "snake", name: "ヘビ", cost: 4, power: 1.55 },
  { id: "zombie", name: "ゾンビ", cost: 5, power: 2.1 },
  { id: "skeleton", name: "スケルトン", cost: 7, power: 2.8 },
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

function noise(x, y, seed) {
  return (
    Math.sin(x * 0.019 + seed * 0.13) +
    Math.cos(y * 0.023 - seed * 0.17) +
    Math.sin((x + y) * 0.011 + seed * 0.07)
  ) / 3;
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

function makeCoast(cx, cy, rx, ry, rng, seed, points = 72) {
  const result = [];
  const phase = rng() * Math.PI * 2;
  for (let i = 0; i < points; i += 1) {
    const a = (Math.PI * 2 * i) / points;
    const ripple =
      1 +
      Math.sin(a * 3 + phase) * 0.12 +
      Math.sin(a * 7 + seed) * 0.08 +
      (rng() - 0.5) * 0.18;
    result.push({
      x: clamp(cx + Math.cos(a) * rx * ripple, 20, WORLD_W - 20),
      y: clamp(cy + Math.sin(a) * ry * ripple, 20, WORLD_H - 20),
    });
  }
  return result;
}

function generateMap(seed) {
  const rng = mulberry32(seed);
  const lands = [
    makeCoast(720 + rng() * 170, 640 + rng() * 120, 500, 360, rng, seed + 1, 132),
    makeCoast(1630 + rng() * 130, 470 + rng() * 120, 360, 260, rng, seed + 2, 108),
    makeCoast(1640 + rng() * 120, 1060 + rng() * 80, 285, 178, rng, seed + 3, 86),
  ];
  for (let i = 0; i < 8; i += 1) {
    lands.push(makeCoast(220 + rng() * 1900, 150 + rng() * 1080, 45 + rng() * 78, 28 + rng() * 58, rng, seed + 20 + i, 42));
  }

  const cities = [];
  let attempts = 0;
  while (cities.length < 16 && attempts < 1400) {
    attempts += 1;
    const p = { x: 90 + rng() * (WORLD_W - 180), y: 80 + rng() * (WORLD_H - 160) };
    if (!isLand(p, lands)) continue;
    const terrain = terrainAt(p.x, p.y, lands, seed);
    if (terrain === "mountain" || terrain === "swamp") continue;
    if (cities.some((c) => distance(c, p) < 135)) continue;
    cities.push({
      id: `city-${cities.length + 1}`,
      name: NAMES[cities.length],
      x: p.x,
      y: p.y,
      size: cities.length < 2 ? 95 + Math.round(rng() * 18) : 35 + Math.round(rng() * 44),
      capital: cities.length < 2,
    });
  }

  const resources = [];
  attempts = 0;
  while (resources.length < 28 && attempts < 1400) {
    attempts += 1;
    const p = { x: 60 + rng() * (WORLD_W - 120), y: 60 + rng() * (WORLD_H - 120) };
    if (!isLand(p, lands)) continue;
    if (resources.some((r) => distance(r, p) < 70)) continue;
    const terrain = terrainAt(p.x, p.y, lands, seed);
    resources.push({
      id: `resource-${resources.length + 1}`,
      x: p.x,
      y: p.y,
      type: terrain === "mountain" || rng() > 0.42 ? "ore" : "mana",
      power: 12 + Math.round(rng() * 28),
    });
  }

  const terrainMarks = [];
  for (let i = 0; i < 260; i += 1) {
    const p = { x: 30 + rng() * (WORLD_W - 60), y: 30 + rng() * (WORLD_H - 60) };
    if (!isLand(p, lands)) continue;
    const terrain = terrainAt(p.x, p.y, lands, seed);
    if (terrain === "plains") continue;
    terrainMarks.push({ ...p, terrain, scale: 0.7 + rng() * 0.8 });
  }

  // 廃墟：昔の砦や塔。街のある陸地に数か所だけあり、ダンジョンとして直して使える
  const ruins = [];
  const cityLands = lands.filter((land) => cities.some((c) => isLand(c, [land])));
  attempts = 0;
  while (ruins.length < 3 && attempts < 1400) {
    attempts += 1;
    const p = { x: 80 + rng() * (WORLD_W - 160), y: 80 + rng() * (WORLD_H - 160) };
    if (!cityLands.some((land) => isLand(p, [land]))) continue;
    const near = Math.min(...cities.map((c) => distance(c, p)));
    if (near < 80 || near > 220) continue;
    if (ruins.some((r) => distance(r, p) < 260) || resources.some((r) => distance(r, p) < 40)) continue;
    ruins.push({ id: `ruin-${ruins.length + 1}`, name: RUIN_NAMES[ruins.length], x: Math.round(p.x), y: Math.round(p.y), size: rng() < 0.35 ? 2 : 1 });
  }

  return { seed, lands, cities, resources, terrainMarks, ruins };
}
// まだダンジョンにしていない廃墟のうち、点の近くにあるもの
function ruinNear(point, range = 50) {
  if (!point) return null;
  const used = new Set(state.dungeons.map((d) => d.ruinId));
  return state.map.ruins.filter((r) => !used.has(r.id) && distance(r, point) <= range).sort((a, b) => distance(a, point) - distance(b, point))[0] || null;
}

function isLand(point, lands = state.map.lands) {
  return lands.some((land) => pointInPolygon(point, land));
}

function terrainAt(x, y, lands = state.map.lands, seed = state.seed) {
  const p = { x, y };
  if (!isLand(p, lands)) return "sea";
  const edge = Math.min(...lands.flatMap((land) => land.map((v) => distance(p, v))));
  const n = noise(x, y, seed);
  if (edge < 32) return "coast";
  if (n > 0.42) return "mountain";
  if (n < -0.42) return "swamp";
  if (n > 0.05) return "forest";
  return "plains";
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
    research: { monsterTypes: 1, monsterLevel: 1 },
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
  return CompanyCore.newCompany(company);
}

// ダンジョンの全項目（保存される正本）。建設とテストはここから作る
function newDungeon(fields) {
  return {
    garrison: {}, bossId: null, subBossId: null, managerId: null,
    chest: CompanyCore.emptyChest(), retreat: "safe", integrity: 3, operatingMonths: 0,
    rating: 3.0, threat: 0, awareness: 45, kind: "cave", ruinId: null, rooms: CompanyCore.emptyRooms(), rocks: [], entranceWide: false, lastWalk: [],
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
    ["calendar", "いま", state.outcome ? "チャレンジ終了" : state.settlement ? `${state.settlement.month}か月目・月末` : `${state.turn}か月目`],
    ["coin", "お金（魔貨）", `${state.maka}`],
    ["material", "素材", `${state.material}`],
    ["monster", "手持ちの魔物", `${totalMonsterStock()}匹`],
    ["crown", "称号・魔力", `${state.lord ? CompanyCore.ranks[state.lord.rank].name : "はぐれ魔物"}<small class="powerValue">魔力${state.lord?.power || 0}</small>`],
    ["soul", "魂のねうち", `${state.soulValue}`],
  ];
  els.statusGrid.innerHTML = items
    .map(([icon, label, value]) => `<div class="status status-${icon}" title="${label}">${uiIcon(icon)}<label>${label}</label><strong>${value}</strong></div>`)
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
    els.map.classList.toggle("building",state.build.armed);applyMapTransform();return;
  }
  const svg = svgEl("svg", { class: "worldMap", viewBox: `0 0 ${WORLD_W} ${MAP_H}` });
  svg.innerHTML = `
    <defs>
      <filter id="populationBlur"><feGaussianBlur stdDeviation="18" /></filter>
      <marker id="routeArrow" markerWidth="14" markerHeight="12" viewBox="0 0 8 6" refX="8" refY="3" orient="auto" markerUnits="userSpaceOnUse">
        <path d="M0 0 L8 3 L0 6 Z" fill="#ffd17a"></path>
      </marker>
      <linearGradient id="seaDepth" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#1b4a63"></stop><stop offset="1" stop-color="#2b6f8c"></stop></linearGradient>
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
  state.map.lands.forEach((land) => ground.appendChild(svgEl("path", { class: "landCliff", d: polygonPath(land), transform: `translate(0 ${CLIFF / TILT})` })));
  state.map.lands.forEach((land) => ground.appendChild(svgEl("path", { class: "land", d: polygonPath(land) })));
  state.map.lands.forEach((land) => ground.appendChild(svgEl("path", { class: "landShade", d: polygonPath(land) })));
  ground.appendChild(renderPopulationLayer());
  ground.appendChild(renderTerrainLayer(false));
  const routes = svgEl("g", { id: "routeHolder" });routes.appendChild(renderDungeonRoutes());ground.appendChild(routes);
  viewport.appendChild(ground);
  // 立っているもの（ななめの位置に立てて描く）
  viewport.appendChild(renderTerrainLayer(true));
  state.map.resources.forEach((resource) => viewport.appendChild(renderResource(resource)));
  state.map.cities.forEach((city) => viewport.appendChild(renderCity(city)));
  const facilities=svgEl("g",{id:"facilityLayer"});
  renderFacilities(facilities);
  viewport.appendChild(facilities);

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

// 地形のしるし。upright=false は地面に寝ているもの（湿地・海辺。縦をつぶした地面の中で描く）、
// upright=true は立っているもの（山・木。ななめの位置に立てて、奥から手前の順に描く）
function renderTerrainLayer(upright) {
  const layer = svgEl("g", { class: upright ? "terrainLayer standing" : "terrainLayer" });
  const marks = state.map.terrainMarks.filter((m) => (m.terrain === "mountain" || m.terrain === "forest") === upright);
  [...marks].sort((a, b) => a.y - b.y).forEach((mark) => {
    const x = mark.x, k = mark.scale;
    if (mark.terrain === "mountain") {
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
  g.appendChild(svgEl("ellipse", { class: "spriteShadow", cx: x + 3, cy: y + 2, rx: w + 5, ry: 5 }));
  g.appendChild(svgEl("rect", { x: x - w / 2 - 4, y: y - w, width: w + 8, height: w, rx: 1 }));
  g.appendChild(svgEl("path", { class: "cityRoof", d: `M${x - w / 2 - 7} ${y - w} L${x} ${y - w * 1.9} L${x + w / 2 + 7} ${y - w} Z` }));
  g.appendChild(svgEl("rect", { class: "cityDoor", x: x - 2.5, y: y - 6, width: 5, height: 6 }));
  const text = svgEl("text", { x: x + w / 2 + 12, y: y - 2 });
  text.textContent = city.name;
  g.appendChild(text);
  return g;
}

function renderResource(resource) {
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
  g.appendChild(svgEl("ellipse", { class: "spriteShadow", cx: x + 5, cy: ground + 1, rx: 24, ry: 7 }));
  if (dungeon.kind === "tower") g.appendChild(svgEl("path", { class: "cave towerBody", d: towerPath(x, y) }));
  else if (dungeon.kind === "ruin") g.appendChild(svgEl("path", { class: "cave ruinBody", d: ruinPath(x, y) }));
  else g.appendChild(svgEl("path", { class: "cave", d: `M${x - 25} ${y + 17} Q${x} ${y - 30} ${x + 25} ${y + 17} Z` }));
  g.appendChild(svgEl("path", { class: "caveMouth", d: dungeon.kind === "cave" ? `M${x - 12} ${y + 17} Q${x} ${y - 5} ${x + 12} ${y + 17} Z` : `M${x - 6} ${y + 17} L${x - 6} ${y + 4} Q${x} ${y - 3} ${x + 6} ${y + 4} L${x + 6} ${y + 17} Z` }));
  return g;
}
// まだ使っていない廃墟（灰色）。建設で「廃墟を使う」をえらぶと、ここを直してダンジョンにできる
function renderRuin(ruin) {
  const g = svgEl("g", { class: "ruinMark", "data-ruin": ruin.id }), ground = screenY(ruin.y);
  g.appendChild(svgEl("ellipse", { class: "spriteShadow", cx: ruin.x + 5, cy: ground + 1, rx: 24, ry: 7 }));
  g.appendChild(svgEl("path", { d: ruinPath(ruin.x, ground - 14) }));
  const text = svgEl("text", { x: ruin.x, y: ground + 22 });
  text.textContent = `${ruin.name}（廃墟）`;
  g.appendChild(text);
  return g;
}

// 素材の工場：小屋と、上の三角の屋根（rect が工場をえらぶ所）
function renderMine(mine) {
  const x = mine.x, y = screenY(mine.y), g = svgEl("g", { class: "mineGroup" });
  g.appendChild(svgEl("ellipse", { class: "spriteShadow", cx: x + 3, cy: y + 1, rx: 15, ry: 4.5 }));
  g.appendChild(svgEl("rect", { class: "mineMark", "data-kind": "mine", "data-id": mine.id, x: x - 10, y: y - 16, width: 20, height: 16, rx: 2 }));
  g.appendChild(svgEl("path", { class: "mineRoof", d: `M${x - 13} ${y - 16} L${x} ${y - 25} L${x + 13} ${y - 16} Z` }));
  return g;
}

function renderBuildPanel() {
  const maxScale = maxDungeonScale();
  state.build.size = clamp(state.build.size, 1, maxScale);
  // 作り方（穴を掘る・建物を建てる・廃墟を使う）と、大きさ：小・中・大のボタン（研究で大きいものが作れるようになる）
  els.sizeChoices.hidden = state.build.type === "mine";
  const freeRuins = state.map.ruins.filter((r) => !state.dungeons.some((d) => d.ruinId === r.id)).length;
  const kinds = choiceGroupHTML('id="kindSelect"', "作り方", Object.entries(CompanyCore.dungeonKinds).map(([id, k]) => ({
    value: id, disabled: id === "ruin" && !freeRuins, html: `<b>${k.verb}</b><small>${k.name}</small><small>${id === "ruin" ? (freeRuins ? `内装だけ（のこり${freeRuins}）` : "空きなし") : k.hint}</small>`,
  })), state.build.kind);
  const sizes = state.build.kind === "ruin" ? `<p class="hint">${CompanyCore.dungeonKinds.ruin.hint}。大きさは廃墟ごとに決まっています。</p>` : choiceGroupHTML('id="sizeSelect"', "ダンジョンの大きさ", [1, 2, 3].map((size) => {
    const info = CompanyCore.dungeonSizes[size];
    return { value: size, disabled: size > maxScale, html: `<b>${info.name}</b><small>${info.cells}×${info.cells}マス</small><small>${size > maxScale ? "研究で解放" : `素材${costRange(size, state.build.kind)}`}</small>` };
  }), state.build.size);
  els.sizeChoices.innerHTML = `<div class="kindChoices">${kinds}</div>${sizes}`;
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
      <button class="smallButton" data-research="demon" type="button" ${demonSkillLevel()>=CompanyCore.MAX_SIZE-1 || totalDemonCount() <= 0 || state.maka < trainingCost ? "disabled" : ""}>
        建設の研究 ${demonSkillLevel()>=CompanyCore.MAX_SIZE-1?"完了":`魔貨${trainingCost}`}
      </button>
    </div>
    <div class="researchMeta">
      <span>魔物 ${state.research.monsterTypes}/${MONSTERS.length}${nextMonster ? ` 次: ${nextMonster.name}` : ""} / Lv${state.research.monsterLevel}</span>
      <span>建てられる大きさ ${CompanyCore.dungeonSizes[maxDungeonScale()].name}まで</span>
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
    addLog(ruin ? `${ruin.name}を直してダンジョンにした。中の形は昔のまま残っています。魔物と宝を置けば営業できます。` : `${dungeon.name}（${CompanyCore.dungeonKinds[dungeon.kind].name}）を建設。中を作り、魔物と宝を置くと営業を始められます。`);
  }
  state.build.armed = false;
}

function researchMonsters(kind) {
  if(state.outcome||state.settlement)return;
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
  els.tooltip.style.left = `${clamp(event.clientX - rect.left + 16, 8, rect.width - 260)}px`;
  els.tooltip.style.top = `${clamp(event.clientY - rect.top + 16, 8, rect.height - 120)}px`;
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
