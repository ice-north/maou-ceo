"use strict";

const WORLD_W = 2400;
const WORLD_H = 1400;
const SVG_NS = "http://www.w3.org/2000/svg";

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

const TREASURES = [
  { id: "none", name: "宝なし", cost: 0, lure: 0 },
  { id: "coins", name: "古びた銀貨", cost: 4, lure: 6 },
  { id: "blade", name: "欠けた魔剣", cost: 18, lure: 14 },
  { id: "relic", name: "妖光の秘宝", cost: 38, lure: 28 },
];

const SUBORDINATES = {
  manager: { name: "管理官", cost: 38, salary: 5, upkeepRate: 0.72 },
  boss: { name: "闘将", cost: 58, salary: 8, power: 18, threatControl: 5 },
};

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
  sizeSelect: document.getElementById("sizeSelect"),
  floorSelect: document.getElementById("floorSelect"),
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

  return { seed, lands, cities, resources, terrainMarks };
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
  if (dungeon.garrison) return Object.values(dungeon.garrison).reduce((sum, count) => sum + count, 0);
  return dungeon.monsters || 0;
}

function garrisonPower(dungeon) {
  if (!dungeon.garrison) return (dungeon.monsters || 0) * MONSTERS[0].power;
  return Object.entries(dungeon.garrison).reduce((sum, [key, count]) => sum + monsterPower(key) * count, 0);
}

function bossPower(dungeon) {
  return dungeon.staff?.boss ? SUBORDINATES.boss.power : 0;
}

function staffSalary(dungeon) {
  return (dungeon.staff?.manager ? SUBORDINATES.manager.salary : 0) + (dungeon.staff?.boss ? SUBORDINATES.boss.salary : 0);
}

function assignedDemonCount() {
  return state.dungeons.reduce((sum, dungeon) => sum + (dungeon.staff?.manager ? 1 : 0) + (dungeon.staff?.boss ? 1 : 0), 0);
}

function totalDemonCount() {
  if(state.people)return state.people.length;
  return (state.subordinates?.manager || 0) + (state.subordinates?.boss || 0) + assignedDemonCount();
}

function demonSkillLevel() {
  return Math.min(4, Math.floor((state.demons?.training || 0) / 2));
}

function maxDungeonScale() {
  return 1 + demonSkillLevel();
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
  return {
    seed,
    nextId:1,
    turn: 1,
    maka: 100,
    material: 260,
    monsters: { [monsterKey(MONSTERS[0], 1)]: 12 },
    subordinates: { manager: 1, boss: 0 },
    demons: { training: 0 },
    research: { monsterTypes: 1, monsterLevel: 1 },
    soulValue: 0,
    souls: {},
    dungeons: [],
    mines: [],
    map: generateMap(seed),
    build: { type: "dungeon", size: 1, floors: 1, armed: false },
    view: { x: 0, y: 0, scale: 1, dragging: false, moved: false },
    selected: null,
    log: ["最初のダンジョンを建てる場所を選んでください。街に近すぎると危険、遠すぎると客が来ません。"],
  };
}

function buildCostAt(x, y) {
  const terrain = terrainAt(x, y);
  if (state.build.type === "mine") return Math.round(42 * (terrain === "mountain" ? 0.75 : 1.1));
  const base = 48 + state.build.size * 26 + state.build.floors * 18;
  return Math.round(base * (TERRAIN[terrain]?.cost ?? 1));
}

function dungeonCapacity(dungeon) {
  return Math.floor((dungeon.size * 16 + dungeon.floors * 16) * (dungeon.terrain === "mountain" ? 0.8 : 1));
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

function dungeonUpkeep(dungeon, treasure) {
  const garrisonCost = Math.ceil(totalGarrison(dungeon) * 0.18);
  const structureCost = dungeon.size * 3 + dungeon.floors * 2;
  const treasureGuardCost = Math.ceil(treasure.cost * 0.12);
  const base = garrisonCost + structureCost + treasureGuardCost;
  const managed = dungeon.staff?.manager ? Math.ceil(base * SUBORDINATES.manager.upkeepRate) : base;
  return managed + staffSalary(dungeon);
}

function siteLabel(x, y) {
  const pop = populationAt(x, y);
  const near = state.build.type === "mine" ? nearestCity(x,y) : cityAccess(x,y);
  const terrain = terrainAt(x, y);
  const visitors = Math.round(dungeonDemand(x,y,terrain,TREASURES[1],3,near));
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

function dungeonDemand(x,y,terrain,treasure,rating,near) {
  if(!near)return 0;
  const access=clamp(1-Math.max(0,near.d-140)/430,0.05,1);
  return (12+populationAt(x,y)*0.25+treasure.lure*0.45)*access*TERRAIN[terrain].visitors*(rating/3);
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
    const layer=document.getElementById("facilityLayer");layer.replaceChildren(renderDungeonRoutes());
    state.mines.forEach(m=>layer.appendChild(renderMine(m)));state.dungeons.forEach(d=>layer.appendChild(renderDungeon(d)));
    els.map.classList.toggle("building",state.build.armed);applyMapTransform();return;
  }
  const svg = svgEl("svg", { class: "worldMap", viewBox: `0 0 ${WORLD_W} ${WORLD_H}` });
  svg.innerHTML = `
    <defs>
      <filter id="populationBlur"><feGaussianBlur stdDeviation="18" /></filter>
      <marker id="routeArrow" markerWidth="14" markerHeight="12" viewBox="0 0 8 6" refX="8" refY="3" orient="auto" markerUnits="userSpaceOnUse">
        <path d="M0 0 L8 3 L0 6 Z" fill="#ffd17a"></path>
      </marker>
    </defs>
    <rect class="sea" width="${WORLD_W}" height="${WORLD_H}" />
  `;
  const viewport = svgEl("g", {
    id: "mapViewport",
    transform: `translate(${state.view.x} ${state.view.y}) scale(${state.view.scale})`,
  });

  state.map.lands.forEach((land) => viewport.appendChild(svgEl("path", { class: "land", d: polygonPath(land) })));
  viewport.appendChild(renderPopulationLayer());
  viewport.appendChild(renderTerrainLayer());
  state.map.resources.forEach((resource) => viewport.appendChild(renderResource(resource)));
  state.map.cities.forEach((city) => viewport.appendChild(renderCity(city)));
  const facilities=svgEl("g",{id:"facilityLayer"});facilities.appendChild(renderDungeonRoutes());
  state.mines.forEach((mine) => facilities.appendChild(renderMine(mine)));
  state.dungeons.forEach((dungeon) => facilities.appendChild(renderDungeon(dungeon)));
  viewport.appendChild(facilities);

  svg.appendChild(viewport);
  els.map.innerHTML = "";
  els.map.appendChild(svg);
  els.map.classList.toggle("building", state.build.armed);
  renderedWorld=state.map;applyMapTransform();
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

function renderTerrainLayer() {
  const layer = svgEl("g", { class: "terrainLayer" });
  state.map.terrainMarks.forEach((mark) => {
    if (mark.terrain === "mountain") {
      layer.appendChild(svgEl("path", { class: "mountain", d: `M${mark.x - 10 * mark.scale} ${mark.y + 9 * mark.scale} L${mark.x} ${mark.y - 12 * mark.scale} L${mark.x + 12 * mark.scale} ${mark.y + 9 * mark.scale} Z` }));
    } else if (mark.terrain === "forest") {
      const g = svgEl("g", { class: "tree" });
      g.appendChild(svgEl("path", { d: `M${mark.x} ${mark.y - 12 * mark.scale} L${mark.x - 10 * mark.scale} ${mark.y + 5 * mark.scale} H${mark.x + 10 * mark.scale} Z` }));
      g.appendChild(svgEl("line", { x1: mark.x, y1: mark.y + 4 * mark.scale, x2: mark.x, y2: mark.y + 13 * mark.scale }));
      layer.appendChild(g);
    } else if (mark.terrain === "swamp") {
      layer.appendChild(svgEl("path", { class: "swamp", d: `M${mark.x - 13} ${mark.y} C${mark.x - 5} ${mark.y - 8}, ${mark.x + 5} ${mark.y + 8}, ${mark.x + 13} ${mark.y}` }));
    } else if (mark.terrain === "coast") {
      layer.appendChild(svgEl("path", { class: "coast", d: `M${mark.x - 12} ${mark.y} C${mark.x - 5} ${mark.y + 6}, ${mark.x + 5} ${mark.y - 6}, ${mark.x + 12} ${mark.y}` }));
    }
  });
  return layer;
}

function renderCity(city) {
  const g = svgEl("g", { class: `city ${city.capital ? "capital" : ""}`, "data-kind": "city", "data-id": city.id });
  g.appendChild(svgEl("rect", { x: city.x - 11, y: city.y - 11, width: 22, height: 22, rx: 3 }));
  const text = svgEl("text", { x: city.x + 16, y: city.y + 6 });
  text.textContent = city.name;
  g.appendChild(text);
  return g;
}

function renderResource(resource) {
  const g = svgEl("g", { class: `resourceIcon ${resource.type}`, transform: `translate(${resource.x} ${resource.y})` });
  if (resource.type === "ore") {
    g.appendChild(svgEl("path", { d: "M0 -10 L11 -2 L7 11 L-8 10 L-12 -3 Z" }));
  } else {
    g.appendChild(svgEl("path", { d: "M0 -13 C9 -5 10 4 0 13 C-10 4 -9 -5 0 -13 Z" }));
    g.appendChild(svgEl("circle", { cx: 0, cy: 2, r: 3 }));
  }
  return g;
}

function renderDungeon(dungeon) {
  const g = svgEl("g", { class: "facilityMarker", "data-kind": "dungeon", "data-id": dungeon.id });
  g.appendChild(svgEl("circle", { class: "dungeonHit", cx: dungeon.x, cy: dungeon.y, r: 42 }));
  g.appendChild(svgEl("circle", { class: "dungeonHalo", cx: dungeon.x, cy: dungeon.y, r: 26 }));
  g.appendChild(svgEl("path", { class: "cave", d: `M${dungeon.x - 25} ${dungeon.y + 17} Q${dungeon.x} ${dungeon.y - 30} ${dungeon.x + 25} ${dungeon.y + 17} Z` }));
  g.appendChild(svgEl("path", { class: "caveMouth", d: `M${dungeon.x - 12} ${dungeon.y + 17} Q${dungeon.x} ${dungeon.y - 5} ${dungeon.x + 12} ${dungeon.y + 17} Z` }));
  return g;
}

function renderMine(mine) {
  return svgEl("rect", { class: "mineMark", "data-kind": "mine", "data-id": mine.id, x: mine.x - 10, y: mine.y - 10, width: 20, height: 20, rx: 3 });
}

function renderBuildPanel() {
  const scaleLabels = ["小", "中", "大", "巨大", "魔城級"];
  const maxScale = maxDungeonScale();
  state.build.size = clamp(state.build.size, 1, maxScale);
  state.build.floors = clamp(state.build.floors, 1, maxScale);
  els.sizeSelect.innerHTML = scaleLabels
    .slice(0, maxScale)
    .map((label, index) => `<option value="${index + 1}">${label}</option>`)
    .join("");
  els.floorSelect.innerHTML = Array.from({ length: maxScale }, (_, index) => `<option value="${index + 1}">${index + 1}層</option>`).join("");
  els.sizeSelect.value = String(state.build.size);
  els.floorSelect.value = String(state.build.floors);
  els.buildTypeDungeon.classList.toggle("active", state.build.type === "dungeon");
  els.buildTypeMine.classList.toggle("active", state.build.type === "mine");
  els.sizeSelect.disabled = state.build.type === "mine";
  els.floorSelect.disabled = state.build.type === "mine";
  const sample = buildCostAt(WORLD_W / 2, WORLD_H / 2);
  els.buildHint.textContent = state.build.armed
    ? "地図で場所をえらぼう。海には作れません。"
    : `必要な素材の目安: ${sample}。場所によって変わります。`;
  if(state.build.relocateId)els.buildHint.textContent="移転先をえらぼう。社員・魔物・宝を引き継ぎます。費用はカーソルの横に表示します。";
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
      <button class="smallButton" data-research="demon" type="button" ${demonSkillLevel()>=4 || totalDemonCount() <= 0 || state.maka < trainingCost ? "disabled" : ""}>
        建設の研究 ${demonSkillLevel()>=4?"完了":`魔貨${trainingCost}`}
      </button>
    </div>
    <div class="researchMeta">
      <span>魔物 ${state.research.monsterTypes}/${MONSTERS.length}${nextMonster ? ` 次: ${nextMonster.name}` : ""} / Lv${state.research.monsterLevel}</span>
      <span>建設上限 ${maxDungeonScale()}</span>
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

function nearestClickableFacility(point) {
  if (!point) return null;
  const dungeon = state.dungeons.reduce((best, item) => {
    const d = Math.hypot(item.x - point.x, item.y - point.y);
    return !best || d < best.d ? { type: "dungeon", id: item.id, d } : best;
  }, null);
  const mine = state.mines.reduce((best, item) => {
    const d = Math.hypot(item.x - point.x, item.y - point.y);
    return !best || d < best.d ? { type: "mine", id: item.id, d } : best;
  }, dungeon);
  const city = state.map.cities.reduce((best, item) => {
    const d = Math.hypot(item.x - point.x, item.y - point.y);
    return !best || d < best.d ? { type: "city", id: item.id, d } : best;
  }, mine);
  return city && city.d <= Math.max(48,22/mapPixelsPerWorld()) ? { type: city.type, id: city.id } : null;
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
    y: (transformed.y - state.view.y) / state.view.scale,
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
    const dungeon = {
      id: `dungeon-${state.nextId++}`,
      investedMaterials:cost,
      name: `第${state.dungeons.length + 1}ダンジョン`,
      x: point.x,
      y: point.y,
      terrain,
      size: state.build.size,
      floors: state.build.floors,
      monsters: 0,
      garrison: {},
      staff: { manager: false, boss: false },
      bossId:state.dungeons.length===0?state.people?.find(p=>!CompanyCore.assignment(state,p.id))?.id||null:null,
      subBossId:null,
      managerId:null,
      boss: "暫定ボス",
      treasure: "none",
      rooms: CompanyCore.defaultRooms(),
      rating: 3.0,
      threat: 0,
      last: { visitors: 0, souls: 0, avgLevel: 0, revenue: 0, cost: 0, profit: 0, margin: 0, raidLoss: 0, upkeep: 0 },
    };
    state.dungeons.push(dungeon);
    state.selected = { type: "dungeon", id: dungeon.id };
    addLog(`${dungeon.name}を建設。魔物補充と宝の設置で営業を始められます。`);
  }
  state.build.armed = false;
}

function researchMonsters(kind) {
  if(state.outcome||state.settlement)return;
  if (kind === "demon") {
    if(demonSkillLevel()>=4)return;
    const cost = demonTrainingCost();
    if (totalDemonCount() <= 0 || state.maka < cost) return;
    const oldSkill = demonSkillLevel();
    state.maka -= cost;
    state.demons.training += 2;
    const newSkill = demonSkillLevel();
    addLog(newSkill > oldSkill
      ? `建設の研究が完了。建設スキルLv${newSkill}に上がり、規模${maxDungeonScale()}まで建設可能になりました。`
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

function hireSubordinate(kind) {
  const plan = SUBORDINATES[kind];
  if (!plan) return;
  if (state.maka < plan.cost) {
    addLog(`魔貨が足りません。${plan.name}の雇用は魔貨${plan.cost}です。`);
    return;
  }
  state.maka -= plan.cost;
  state.subordinates[kind] = (state.subordinates[kind] || 0) + 1;
  addLog(`${plan.name}を雇用。未配置${plan.name}${state.subordinates[kind]}名。`);
}

function assignSubordinate(dungeon, kind) {
  const plan = SUBORDINATES[kind];
  if (!dungeon || !plan) return;
  dungeon.staff ||= { manager: false, boss: false };
  if (dungeon.staff[kind]) return;
  if ((state.subordinates[kind] || 0) <= 0) {
    addLog(`未配置の${plan.name}がいません。`);
    return;
  }
  state.subordinates[kind] -= 1;
  dungeon.staff[kind] = true;
  if (kind === "boss") dungeon.boss = plan.name;
  addLog(`${dungeon.name}に${plan.name}を配置しました。`);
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
    if (state.build.type === "mine") {
      showTooltip(event, `<b>素材を掘る工場の候補</b><span>地形: ${TERRAIN[site.terrain].name}</span><span>毎月とれる素材: ${site.mining.yield}個</span><span>資源ボーナス: ${site.mining.bonus ? "あり" : "なし"}</span><span>建設に必要な素材: ${site.cost}</span>`);
      return;
    }
    showTooltip(event, `<b>ダンジョンの候補</b><span>地形: ${TERRAIN[site.terrain].name}</span><span>人口密度: ${site.pop > 55 ? "高" : site.pop > 22 ? "中" : "低"}</span><span>討伐される危険: ${site.risk}</span><span>${site.city ? `つながる街: ${site.city.city.name}` : "注意：街から陸の道がありません"}</span><span>来訪の目安: ${site.visitors}（安い宝を置いた場合）</span><span>必要な素材: ${site.cost} / 持っている素材: ${state.material}</span>`);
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

els.detailBody.addEventListener("click", (event) => {
  const button = event.target.closest("[data-action]");
  if (!button) return;
  const dungeon = button.dataset.id ? state.dungeons.find((item) => item.id === button.dataset.id) : null;
  if (button.dataset.action === "deploy") deployMonsters(dungeon);
  if (button.dataset.action === "buy") buyMonsters();
  if (button.dataset.action === "hireManager") hireSubordinate("manager");
  if (button.dataset.action === "hireBoss") hireSubordinate("boss");
  if (button.dataset.action === "assignManager") assignSubordinate(dungeon, "manager");
  if (button.dataset.action === "assignBoss") assignSubordinate(dungeon, "boss");
  if (button.dataset.action === "treasure") placeTreasure(dungeon, button.dataset.treasure);
  if (button.dataset.action === "clearTreasure" && dungeon) {
    dungeon.treasure = "none";
    addLog(`${dungeon.name}から宝を外しました。`);
  }
  render();
});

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
els.sizeSelect.addEventListener("change", () => {
  state.build.size = Number(els.sizeSelect.value);
  renderBuildPanel();
});
els.floorSelect.addEventListener("change", () => {
  state.build.floors = Number(els.floorSelect.value);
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
