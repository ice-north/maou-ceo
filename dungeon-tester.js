// ダンジョンのテスター。dungeon-tester.html が index.html?tester を開いたときだけ動く（ふつうに遊ぶときは何もしない）。
// ゲームと同じスクリプトのあとに動き、物語・経営・セーブをとばして「中を作る」と「動かす」だけを試せるようにする。
// ゲームのセーブには何も書かない。テスト中のダンジョンは localStorage の TESTER_KEY（セーブとは別）に残す。
const TESTER_KEY = "demon-ceo-dungeon-tester";
const TESTER_RACES = ["大スライム", "ゴブリン", "鬼族", "死霊族", "竜族"];
const TESTER_VISITORS = [0, 10, 20, 40, 80]; // 0＝ゲームと同じ計算
const tester = { level: 0, theme: "auto", visitors: 0, run: 0, result: null, months: 3 };


function testerDungeon() { return state.dungeons[0]; }
function testerBoss() { return state.people[0]; }

// 物語をとばし、すべてのパーツ・資格・しかけを使える会社にする
function testerCompany() {
  state = initialState(7);
  state.introSeen = true;
  for (const t of TALKS) if (!state.talksSeen.includes(t.id)) state.talksSeen.push(t.id);
  for (const id of (typeof RANK_TALKS !== "undefined" ? RANK_TALKS : [])) if (!state.talksSeen.includes(id)) state.talksSeen.push(id);
  for (const st of CompanyCore.PART_STEPS) state.unlocks[st.id] = 1;
  // 資格は1人1つなので、総務部の資格を全部そろえる係を（資格ごとに）置く
  state.general = CompanyCore.generalLicenseTops().map((lic) => { const clerk = { id: `person-${state.nextId++}`, name: "係", race: "ゴブリン", level: 1, xp: 0, injury: 0, absence: 0, wage: 0, stats: { str: 5, wis: 5, cha: 5, dex: 5, agi: 5 }, licenses: [lic], examTurn: 0, likes: "boss" }; state.people.push(clerk); return clerk.id; });
  state.maka = 99999; state.material = 99999;
  if (state.tutorial) for (const k of Object.keys(state.tutorial)) if (typeof state.tutorial[k] === "boolean") state.tutorial[k] = true;
}

// 街から行けて、冒険者が来る場所をさがす
function testerSpot() {
  const city = state.map.cities[0];
  for (let r = 40; r <= 240; r += 20) for (let a = 0; a < 12; a++) {
    const x = Math.round(city.x + Math.cos(a / 12 * Math.PI * 2) * r), y = Math.round(city.y + Math.sin(a / 12 * Math.PI * 2) * r);
    if (terrainAt(x, y) !== "sea" && cityAccess(x, y)) return { x, y };
  }
  return { x: city.x, y: city.y };
}

// 新しいダンジョン（作り方・大きさ）。ボス・魔物・宝は前のままうつす
function testerBuild(kind, size) {
  const old = testerDungeon(), spot = testerSpot(), ruin = kind === "ruin" ? state.map.ruins[0] : null;
  const d = newDungeon({
    id: "dungeon-test", name: "テストダンジョン", x: spot.x, y: spot.y, terrain: terrainAt(spot.x, spot.y),
    size: ruin ? ruin.size : size, kind, ruinId: ruin ? ruin.id : null, investedMaterials: 0,
    rooms: ruin ? CompanyCore.ruinRooms() : CompanyCore.emptyRooms(),
    bossId: testerBoss().id, opened: true, awareness: 70, operatingMonths: tester.months,
    garrison: old ? { ...old.garrison } : { "slime:lv1": 10 },
    chest: old ? { ...old.chest } : { ...CompanyCore.emptyChest(), coins: 10, potion: 4 },
  });
  if (CompanyCore.dungeonKinds[kind].rocks) d.rocks = CompanyCore.makeRocks(d);
  state.dungeons = [d];
  tester.result = null;
}

function testerSave() {
  const d = testerDungeon(), b = testerBoss();
  try { localStorage.setItem(TESTER_KEY, JSON.stringify(testerExport(d, b))); } catch { /* 保存できなくても試せる */ }
}
function testerExport(d = testerDungeon(), b = testerBoss()) {
  return { kind: d.kind, size: d.size, rooms: d.rooms.map((v, i) => v ? [i, v] : null).filter(Boolean), rocks: d.rocks, entranceWide: d.entranceWide, garrison: d.garrison, chest: d.chest, boss: { race: b.race, level: b.level }, forge: state.forge, months: tester.months };
}
// 書き出した形を読みこむ（まちがっていたら何も変えない）
function testerImport(data) {
  if (!data || !CompanyCore.dungeonKinds[data.kind] || !CompanyCore.dungeonSizes[data.size] || !Array.isArray(data.rooms)) return false;
  const rooms = CompanyCore.emptyRooms();
  for (const [i, v] of data.rooms) { if (!Number.isInteger(i) || i < 0 || i >= rooms.length || !CompanyCore.roomParts[v]) return false; rooms[i] = v; }
  const chest = { ...CompanyCore.emptyChest() };
  for (const [k, n] of Object.entries(data.chest || {})) if (k in chest && Number.isSafeInteger(n) && n >= 0) chest[k] = n;
  const garrison = {};
  for (const [k, n] of Object.entries(data.garrison || {})) if (/^[a-z]+:lv\d$/.test(k) && Number.isSafeInteger(n) && n >= 0) garrison[k] = n;
  if (TESTER_RACES.includes(data.boss?.race)) testerBoss().race = data.boss.race;
  if (Number.isSafeInteger(data.boss?.level)) testerBoss().level = Math.max(1, Math.min(10, data.boss.level));
  testerBoss().stats = CompanyCore.rollStats(testerBoss().race, null);
  if (Number.isSafeInteger(data.months)) tester.months = Math.max(0, Math.min(12, data.months));
  testerBuild(data.kind, data.size);
  const d = testerDungeon();
  if (d.kind !== "ruin") { d.rooms = rooms; d.rocks = Array.isArray(data.rocks) ? data.rocks.filter((i) => Number.isInteger(i) && !rooms[i]) : d.rocks; }
  else for (const [i, v] of data.rooms) if (d.rooms[i]) d.rooms[i] = v; // 廃墟は掘ったマスの中身だけ
  d.entranceWide = Boolean(data.entranceWide);
  d.garrison = garrison; d.chest = chest;
  for (const id of Object.keys(state.forge)) if (Number.isSafeInteger(data.forge?.[id])) state.forge[id] = Math.max(0, Math.min(CompanyCore.FORGE_MAX, data.forge[id]));
  return true;
}

// 1か月うごかす：ゲームの月の営業と同じ計算で、毎回ちがう日の冒険者を歩かせ、巡回観察で見る
function testerRun() {
  const d = testerDungeon(), f = forecastMonth(d);
  const level = adventurerLevel(d), visitors = tester.visitors || f.visitors;
  if (!visitors) { tester.result = { closed: true, why: CompanyCore.roomStats(d).problem || forecastBattle(d).warning }; testerRender(); return; }
  tester.run++;
  const sim = DungeonSim.run(simInput(d, visitors, level, `tester|${tester.run}|${Date.now()}`));
  const souls = sim.counts.defeated, escaped = visitors - souls;
  const report = { forecast: true, visitors, souls, escaped, bossReached: sim.bossReached, bossDown: sim.bossDown ? 1 : 0, satisfied: sim.counts.satisfied, pinch: sim.counts.pinch, stressed: sim.counts.stressed, bored: sim.counts.bored, avgLevel: level, treasureTaken: sim.treasureTaken, taken: sim.taken, monsterLoss: 0, walk: DungeonSim.sample(sim) };
  tester.result = { sim, report, level, mood: DungeonSim.mood(sim.counts), issues: DungeonSim.issues(sim, d.rooms), visitors };
  testerRender();
  openPatrol(`テストの巡回：${tester.run}回目（冒険者Lv${level}・${visitors}人）`, patrolInput(d, report, report.walk), "テスターの営業です。毎回ちがう冒険者が来ます。");
}

const TESTER_ISSUES = { defeated: "倒れすぎ", stressed: "ストレスで帰った", bored: "ものたりなくて帰った", deadEnd: "行き止まりでがっかり", trap: "ワナ・落とし穴にかかった", bossDown: "ボスがたおされた", unseen: "だれも来なかった" };
function testerChoices(name, list, value) {
  return `<div class="tChoices">${list.map(([v, label]) => `<button data-t="${name}" data-v="${v}" class="${String(v) === String(value) ? "on" : ""}">${label}</button>`).join("")}</div>`;
}
function testerStepper(name, value, label) {
  return `<span class="testerStep"><button data-t="${name}" data-v="-1">−</button><b>${label ?? value}</b><button data-t="${name}" data-v="1">＋</button></span>`;
}
function testerHTML() {
  const d = testerDungeon(), b = testerBoss(), f = forecastBattle(d), stats = CompanyCore.roomStats(d), rating = CompanyCore.roomRating(d), danger = CompanyCore.roomDanger(d);
  const kinds = Object.entries(CompanyCore.dungeonKinds).map(([id, k]) => [id, k.name]);
  const sizes = Object.entries(CompanyCore.dungeonSizes).map(([id, s]) => [id, `${s.name}（${s.cells}×${s.cells}）`]);
  const monsters = MONSTERS.map((m) => { const n = d.garrison[`${m.id}:lv1`] || 0; return `<li><span>${m.name}</span>${testerStepper(`mon:${m.id}`, n)}</li>`; }).join("");
  const chest = CompanyCore.CHEST_IDS.map((id) => `<li><span>${CompanyCore.chestItems[id].name}</span>${testerStepper(`chest:${id}`, d.chest[id] || 0)}</li>`).join("");
  const themes = [["auto", "ゲームと同じ"], ...Object.entries(CompanyCore.MONTH_THEMES).map(([id, t]) => [id, t.name])];
  const r = tester.result;
  const result = !r ? `<p class="hint">「1か月うごかす」を押すと、ここに結果が出ます。</p>`
    : r.closed ? `<p class="tWarn">営業できません：${r.why}</p>`
    : `<p>来た人 <b>${r.visitors}人</b>（Lv${r.level}）・満足度 <b>${r.mood.score}</b>（${r.mood.label}）・倒れた（魂） <b>${r.report.souls}</b>・宝の持ち帰り <b>${r.report.treasureTaken}</b>・ボスまで <b>${r.report.bossReached}人</b>${r.report.bossDown ? "・<b class=\"tWarn\">ボスがたおされた</b>" : ""}</p>${outcomeBarHTML(r.sim.counts)}${r.issues.length ? `<ul class="tIssues">${r.issues.map((x, i) => `<li>${i + 1}. ${TESTER_ISSUES[x.kind] || x.kind}（${x.count}人）</li>`).join("")}</ul>` : ""}`;
  return `<div class="tHead"><h1>ダンジョンのテスター</h1><p>物語・経営・セーブをとばして、中を作ることと、冒険者を歩かせることだけを試せます。ゲームのセーブは変わりません。</p></div>
  <div class="tGrid">
    <section><h2>ダンジョン</h2>
      <h3>作り方</h3>${testerChoices("kind", kinds, d.kind)}
      <h3>大きさ</h3>${d.kind === "ruin" ? `<p class="hint">廃墟の大きさは決まっています（${CompanyCore.dungeonSizes[d.size].name}）</p>` : testerChoices("size", sizes, d.size)}
      <p class="hint">作り方や大きさを変えると、中はまっさらになります。</p>
      <h3>開店して何か月目</h3>${testerStepper("months", tester.months, `${tester.months + 1}か月目`)}<p class="hint">はじめの3か月は、冒険者のLvに上限があり、ボスはたおされません。</p>
      <div class="tActions"><button class="primary" data-t="edit">中を作る</button><button data-t="clear">中をまっさらにする</button></div>
      <p class="tStatus">${stats.ok ? "○ 営業できる形" : `× ${stats.problem}`}・形の評価 ★${rating.stars}・むずかしさ ${danger.score}</p>
    </section>
    <section><h2>ボスと魔物</h2>
      <h3>ボス</h3>${testerChoices("race", TESTER_RACES.map((x) => [x, x]), b.race)}<p>Lv ${testerStepper("bossLv", b.level)}</p>
      <h3>魔物（Lv1）</h3><ul class="tList">${monsters}</ul>
    </section>
    <section><h2>宝箱の中身</h2><ul class="tList">${chest}</ul>
      <h3>しかけのきたえ</h3><ul class="tList">${Object.keys(state.forge).map((id) => `<li><span>${CompanyCore.forgeParts[id].name}</span>${testerStepper(`forge:${id}`, state.forge[id], `${state.forge[id]}段`)}</li>`).join("")}</ul>
    </section>
    <section><h2>冒険者</h2>
      <h3>Lv</h3>${testerChoices("level", [[0, "ゲームと同じ"], ...[1, 2, 3, 4, 5, 6, 8, 10].map((n) => [n, `Lv${n}`])], tester.level)}
      <h3>今月のお題</h3>${testerChoices("theme", themes, tester.theme)}
      <h3>来る人数</h3>${testerChoices("visitors", TESTER_VISITORS.map((n) => [n, n ? `${n}人` : "ゲームと同じ"]), tester.visitors)}
      <p class="hint">いまの予想（40人）：満足度 ${f.satisfaction}（${f.mood.label}）・Lv${f.level}<br>${f.warning}</p>
      <div class="tActions"><button class="primary" data-t="run">1か月うごかす</button></div>
    </section>
  </div>
  <section class="tResult"><h2>うごかした結果${r && !r.closed ? `（${tester.run}回目）` : ""}</h2>${result}</section>
  <section class="tShare"><h2>形の書き出し・読みこみ</h2><textarea id="testerText" spellcheck="false" placeholder="「書き出す」を押すと、ここに形が出ます。ほかの人の形をはりつけて「読みこむ」こともできます。"></textarea><div class="tActions"><button data-t="export">書き出す</button><button data-t="import">読みこむ</button><span id="testerNote" class="hint"></span></div></section>`;
}

function testerRender() {
  const root = document.getElementById("testerPanel");
  if (!root) return;
  const text = document.getElementById("testerText")?.value || "";
  const top = root.scrollTop;
  root.innerHTML = testerHTML();
  document.getElementById("testerText").value = text;
  root.scrollTop = top;
  testerSave();
}

function testerClick(e) {
  const btn = e.target.closest("[data-t]");
  if (!btn) return;
  const t = btn.dataset.t, v = btn.dataset.v, d = testerDungeon(), b = testerBoss(), dug = d.rooms.some(Boolean) && d.kind !== "ruin";
  const ask = () => !dug || window.confirm("中をまっさらにして作りなおします。よいですか？");
  if (t === "kind" && v !== d.kind) { if (!ask()) return; testerBuild(v, Number(d.size)); }
  if (t === "size" && Number(v) !== d.size) { if (!ask()) return; testerBuild(d.kind, Number(v)); }
  if (t === "clear") { if (!ask()) return; testerBuild(d.kind, d.size); }
  if (t === "months") { tester.months = Math.max(0, Math.min(12, tester.months + Number(v))); d.operatingMonths = tester.months; }
  if (t === "race") { b.race = v; b.stats = CompanyCore.rollStats(v, null); }
  if (t === "bossLv") b.level = Math.max(1, Math.min(10, b.level + Number(v)));
  if (t.startsWith("mon:")) { const key = `${t.slice(4)}:lv1`; d.garrison[key] = Math.max(0, Math.min(99, (d.garrison[key] || 0) + Number(v) * 5)); if (!d.garrison[key]) delete d.garrison[key]; }
  if (t.startsWith("chest:")) { const id = t.slice(6); d.chest[id] = Math.max(0, Math.min(99, (d.chest[id] || 0) + Number(v))); }
  if (t.startsWith("forge:")) { const id = t.slice(6); state.forge[id] = Math.max(0, Math.min(CompanyCore.FORGE_MAX, state.forge[id] + Number(v))); }
  if (t === "level") tester.level = Number(v);
  if (t === "theme") tester.theme = v;
  if (t === "visitors") tester.visitors = Number(v);
  if (t === "edit") { openRoomsEditor(d.id); return; }
  if (t === "run") { testerRun(); return; }
  if (t === "export") { document.getElementById("testerText").value = JSON.stringify(testerExport()); document.getElementById("testerNote").textContent = "書き出しました。この文字をコピーして残せます。"; return; }
  if (t === "import") {
    let ok = false;
    try { ok = testerImport(JSON.parse(document.getElementById("testerText").value)); } catch { ok = false; }
    if (!ok) { document.getElementById("testerNote").textContent = "読みこめませんでした。書き出した文字をそのまま、はりつけてください。"; return; }
  }
  prepareCompany();
  testerRender();
}

// テスターの板（地図の上に重ねる。中を作る画面と巡回観察は、さらにその上に出る）
const TESTER_CSS = `
#testerPanel { position: absolute; inset: 0; z-index: 20; overflow: auto; padding: 18px 24px 28px; background: linear-gradient(180deg, #1c1230, #0d0818); color: #efe6ff; font-size: 14px; }
#testerPanel h1 { margin: 0; font-size: 24px; letter-spacing: .1em; color: #f3dca0; }
#testerPanel h2 { margin: 0 0 8px; font-size: 16px; color: #f3dca0; border-bottom: 1px solid rgba(214,178,106,.45); padding-bottom: 4px; }
#testerPanel h3 { margin: 10px 0 4px; font-size: 13px; color: #cdbfe6; }
#testerPanel p { margin: 4px 0; }
#testerPanel .tHead { display: flex; align-items: baseline; gap: 18px; margin-bottom: 12px; }
#testerPanel .tHead p { color: #bfb2d8; }
#testerPanel .tGrid { display: grid; grid-template-columns: repeat(4, 1fr); gap: 12px; }
#testerPanel section { background: rgba(30,20,48,.8); border: 1px solid rgba(214,178,106,.5); border-radius: 6px; padding: 10px 12px; }
#testerPanel .tResult, #testerPanel .tShare { margin-top: 12px; }
#testerPanel button { min-height: 26px; padding: 2px 10px; border-radius: 3px; font: inherit; font-size: 13px; color: #e9ddc0; background: rgba(20,12,34,.7); border: 1px solid rgba(214,178,106,.55); cursor: pointer; }
#testerPanel button:hover { border-color: #d6b26a; color: #fff3cf; }
#testerPanel button.on { color: #2a1704; background: linear-gradient(180deg, #ecd497, #c49a48); border-color: #f2dfae; }
#testerPanel button.primary { color: #2a1704; background: linear-gradient(180deg, #ecd497, #c49a48); border-color: #f2dfae; font-weight: 700; padding: 4px 16px; }
#testerPanel .tChoices { display: flex; flex-wrap: wrap; gap: 4px; }
#testerPanel .tActions { display: flex; flex-wrap: wrap; align-items: center; gap: 8px; margin-top: 10px; }
#testerPanel .testerStep { display: inline-flex; align-items: center; gap: 6px; }
#testerPanel .testerStep b { min-width: 52px; text-align: center; }
#testerPanel .testerStep button { min-width: 26px; padding: 0; }
#testerPanel .tList { list-style: none; margin: 0; padding: 0; }
#testerPanel .tList li { display: flex; justify-content: space-between; align-items: center; padding: 2px 0; }
#testerPanel .tStatus { margin-top: 10px; color: #f3dca0; }
#testerPanel .tWarn { color: #ff9c8a; }
#testerPanel .tIssues { margin: 6px 0 0; padding-left: 4px; list-style: none; display: flex; flex-wrap: wrap; gap: 4px 18px; }
#testerPanel .hint { color: #a99cbc; font-size: 12px; }
#testerPanel textarea { width: 100%; height: 60px; box-sizing: border-box; resize: none; font: 12px monospace; color: #efe6ff; background: #0b0714; border: 1px solid rgba(214,178,106,.4); border-radius: 3px; }
`;
const testerOn = typeof document !== "undefined" && typeof location !== "undefined" && /(^|[?&])tester\b/.test(location.search);
if (testerOn) {
  document.title = "ダンジョンのテスター";
  document.documentElement.classList.add("testerMode");
  // ゲームのセーブは使わない
  persistCompany = function () {};
  // 巡回は、はじめから斜め（3D）で見る（「真上で見る」でいつでも切りかえられる）
  patrolMode = "iso";
  // 冒険者のLvとお題は、テスターでえらんだら そちらを使う（0・auto はゲームと同じ）
  const baseLevel = adventurerLevel;
  adventurerLevel = function (d) { return tester.level || baseLevel(d); };
  const baseTheme = CompanyCore.monthTheme;
  CompanyCore.monthTheme = function (s, turn) {
    if (tester.theme === "auto") return baseTheme(s, turn);
    return { id: tester.theme, ...CompanyCore.MONTH_THEMES[tester.theme] };
  };
  const style = document.createElement("style");
  style.textContent = TESTER_CSS;
  document.head.appendChild(style);
  titleOpen = false;
  testerCompany();
  testerBuild("cave", 1);
  let saved = null;
  try { saved = JSON.parse(localStorage.getItem(TESTER_KEY)); } catch { saved = null; }
  if (saved) testerImport(saved);
  prepareCompany();
  render();
  const panel = document.createElement("div");
  panel.id = "testerPanel";
  document.body.appendChild(panel);
  panel.addEventListener("click", testerClick);
  testerRender();
  // 中を作る画面をとじたら、テスターの表示を新しくする（素材はへらさない）
  const baseClose = closeRoomsEditor;
  closeRoomsEditor = function () { baseClose(); state.material = 99999; state.maka = 99999; prepareCompany(); testerRender(); };
}
