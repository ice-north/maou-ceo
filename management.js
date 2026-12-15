"use strict";

const SAVE_KEY = "demon-ceo-management-v1";

// 保存しない値（ボスの参照・称号・魂のねうち）を正本から作り直す。全項目は initialState で作る
function prepareCompany() {
  CompanyCore.derive(state);
  syncSouls();
}

function soulMonth() { return state.settlement?.month ?? state.turn; }
function soulPrice(lot, month = soulMonth()) { return CompanyCore.soulRate(state.seed, month, lot.id); }
// 経理部の「魂の目利き」があると高く売れる
function lotCash(lot, count) { return CompanyCore.saleCash(count, soulPrice(lot) * CompanyCore.deptEffect(state, "finance").soul); }
function unsoldSoulCash() { return state.soulLots.reduce((sum, lot) => sum + lotCash(lot, lot.count), 0); }
function syncSouls() { state.soulValue = CompanyCore.soulValue(state.soulLots); }
function rateTrend(lot) {
  const now = soulPrice(lot), before = soulPrice(lot, soulMonth() - 1);
  return now > before ? `<b class="rateUp">▲${(now - before).toFixed(1)}</b>` : now < before ? `<b class="rateDown">▼${(before - now).toFixed(1)}</b>` : `<b class="rateFlat">→0.0</b>`;
}
// レートの動き（FXのグラフのように）：この8か月の線と、点線の「いつものねだん」。いまの月は大きな点
const RATE_MONTHS = 8;
function rateChartHTML(lot) {
  const now = soulMonth(), from = Math.max(1, now - RATE_MONTHS + 1), months = []; for (let m = from; m <= now; m++) months.push(m);
  return rateSvgHTML(months.map((m) => soulPrice(lot, m)), CompanyCore.soulType(lot.id).base, `${lot.quality}の魂のレートの動き`);
}
// レートのグラフ（FXのように）：この8か月の線と、点線の「いつものねだん」。next があれば来月の見通しを点線と白い丸で
function rateSvgHTML(values, base, label, next = null) {
  const all = next === null ? values : [...values, next], lo = Math.min(base, ...all), hi = Math.max(base, ...all), span = Math.max(hi - lo, base * 0.05);
  const W = 140, H = 44, slots = RATE_MONTHS + (next === null ? 0 : 1), X = (k) => all.length > 1 ? 6 + k * (W - 12) / (slots - 1) : W - 6, Y = (v) => 5 + (hi - v) / span * (H - 10);
  const line = values.map((v, k) => `${X(k).toFixed(1)},${Y(v).toFixed(1)}`).join(" "), last = values.length - 1;
  const ahead = next === null ? "" : `<line class="rateAhead" x1="${X(last).toFixed(1)}" y1="${Y(values[last]).toFixed(1)}" x2="${X(last + 1).toFixed(1)}" y2="${Y(next).toFixed(1)}"/><circle class="rateNext" cx="${X(last + 1).toFixed(1)}" cy="${Y(next).toFixed(1)}" r="2.6"/>`;
  const level = values[last] >= base * 1.04 ? ["high", "いつもより高い"] : values[last] <= base * 0.96 ? ["low", "いつもより安い"] : ["usual", "いつもくらい"];
  return `<svg class="rateChart" viewBox="0 0 ${W} ${H}" aria-label="${label}"><line class="rateBase" x1="2" x2="${W - 2}" y1="${Y(base).toFixed(1)}" y2="${Y(base).toFixed(1)}"/><polyline class="rateLine" points="${line}"/>${ahead}${values.map((v, k) => `<circle class="${k === last ? "rateNow" : "ratePoint"}" cx="${X(k).toFixed(1)}" cy="${Y(v).toFixed(1)}" r="${k === last ? 3.2 : 1.6}"/>`).join("")}</svg><em class="rateLevel ${level[0]}">${level[1]}</em>`;
}
// 魂のニュース：今月のニュースと、先月のニュースのなごり（次の月は半分、そのあとは消える）
function soulNewsHTML() {
  const m = soulMonth(), now = CompanyCore.soulNews(state.seed, m), prev = CompanyCore.soulNews(state.seed, m - 1);
  if (!now && !prev) return "";
  const pct = (n, half) => `${n.up ? "+" : "−"}${Math.round(n.size * (half ? 50 : 100))}%`;
  const lines = [];
  if (now) lines.push(`<p class="soulNewsLine">${uiIcon("scroll")}<b>魂のニュース</b>「${now.text}」<span class="${now.up ? "rateUp" : "rateDown"}">${now.quality} ${pct(now)}</span></p>`);
  if (prev) lines.push(`<p class="soulNewsLine fading">先月のニュースのなごり：「${prev.text}」<span>${prev.quality} ${pct(prev, true)}（来月には消える）</span></p>`);
  return `<div class="soulNews">${lines.join("")}</div>`;
}
function soulRateBoardHTML() {
  return soulNewsHTML() + `<div class="soulRateBoard" aria-label="今月の魂のレート">${state.soulLots.map(lot => `<div class="soulRate soul-${lot.id}"><span>${lot.quality}の魂</span><strong>1魂＝${soulPrice(lot).toFixed(1)}魔貨</strong>${rateTrend(lot)}${rateChartHTML(lot)}<small>手持ち ${lot.count}個 ／ 取り込むと魔力＋${CompanyCore.soulPower[lot.id]}</small></div>`).join("")}</div><p class="hint">売る＝魔貨に、取り込む＝魔力に。▲▼は先月とくらべて、点線はいつものねだん。</p>`;
}
function integerInput(id) {
  const value = Number(document.getElementById(id)?.value);
  return Number.isSafeInteger(value) && value > 0 && value <= 999 ? value : 0;
}

// セーブは3つの枠。枠1は前からのキーのまま、枠2・3は -slot2・-slot3。手動セーブは各枠の -manual
const SAVE_SLOTS = [1, 2, 3];
let saveSlot = 1;
// ブラウザーでは、タイトルで枠をえらぶまで保存しない（まちがって別の枠を上書きしないため）
let saveReady = typeof document === "undefined";
function slotKey(slot = saveSlot) { return slot === 1 ? SAVE_KEY : `${SAVE_KEY}-slot${slot}`; }
function persistCompany(manual = false) {
  if (!saveReady) return;
  try {
    CompanyStorage.save(localStorage,slotKey()+(manual?"-manual":""),state,validCompany,manual);
    if (manual) addLog("手動セーブしました。");
  } catch { addLog("保存できませんでした。ブラウザの保存設定を確認してください。"); }
}

// セーブの状態：empty / old（前の版）/ broken / ok
function savedStatus(manual = false, slot = saveSlot) {
  try { return CompanyStorage.inspect(localStorage.getItem(slotKey(slot)+(manual ? "-manual" : "")), validCompany); } catch { return "broken"; }
}
// セーブ枠の見出し（タイトルのセーブえらびで使う）
function slotSummary(slot) {
  const status = savedStatus(false, slot);
  if (status !== "ok") return { slot, status };
  try {
    const saved = JSON.parse(localStorage.getItem(slotKey(slot))).state;
    return { slot, status, turn: saved.turn, maka: saved.maka, power: saved.lord.power, stores: saved.dungeons.length, outcome: saved.outcome, rank: CompanyCore.ranks[saved.lord.rank]?.name || "" };
  } catch { return { slot, status: "broken" }; }
}
// 枠をえらぶ：セーブがあれば読み込み、なければ新しいゲーム（はじめの物語から）
function chooseSlot(slot) {
  if (!SAVE_SLOTS.includes(slot)) return false;
  saveSlot = slot;
  const status = savedStatus(false, slot);
  if (status === "ok" && loadCompany()) { saveReady = true; return "loaded"; }
  state = initialState();
  prepareCompany();
  saveReady = true;
  persistCompany();
  return "new";
}
function deleteSlot(slot) {
  if (!SAVE_SLOTS.includes(slot)) return;
  for (const end of ["", "-backup", "-manual", "-manual-backup"]) localStorage.removeItem?.(slotKey(slot) + end);
}

function loadCompany(manual = false,backup = false) {
  try {
    const key=slotKey()+(manual?"-manual":"")+(backup?"-backup":"");
    const candidate=CompanyStorage.load(localStorage,key,validCompany);
    if(!candidate)return false;
    candidate.build.armed = false;
    candidate.build.relocateId=null;
    candidate.view.dragging = false;
    candidate.view.moved = false;
    candidate.selected = null;
    candidate.marketOpen = false;
    candidate.resourcesOpen = false;
    candidate.eventOpen = false;
    candidate.scoreOpen = false;
    candidate.adminOpen=false;
    candidate.reportOpen = Boolean(candidate.settlement);
    state = candidate;
    prepareCompany();
    syncSouls();
    return true;
  } catch { return false; }
}

function validCompany(s) {
  const number = (n, min = 0, max = 1e9) => Number.isFinite(n) && n >= min && n <= max;
  const integer = (n, min = 0, max = 1e9) => Number.isSafeInteger(n) && number(n, min, max);
  const text = (v) => typeof v === "string" && v.length <= 500 && !/[<>]/.test(v);
  const point = (p) => p && number(p.x, 0, WORLD_W) && number(p.y, 0, WORLD_H);
  const list = (v, check, max = 10000) => Array.isArray(v) && v.length <= max && v.every(check);
  const counts = (v) => v && typeof v === "object" && !Array.isArray(v) && Object.entries(v).every(([key,n]) => /^\w+:lv[1-5]$/.test(key) && MONSTERS.some(m => key.startsWith(`${m.id}:lv`)) && integer(n));
  if (!s || !integer(s.seed) || !integer(s.turn, 1, CompanyCore.scenario(s).months+1) || !integer(s.maka) || !integer(s.material) || !counts(s.monsters)) return false;
  if (!s.research || !integer(s.research.monsterTypes, 1, MONSTERS.length) || !integer(s.research.monsterLevel, 1, MAX_MONSTER_LEVEL) || !integer(s.research.dept, 0, CompanyCore.DEPT_RESEARCH_MAX) || Object.keys(s.research).length !== 3 || !s.demons || !integer(s.demons.training)) return false;
  if (!s.build || !["dungeon","mine"].includes(s.build.type) || !CompanyCore.dungeonKinds[s.build.kind] || !integer(s.build.size,1,CompanyCore.MAX_SIZE) || Object.keys(s.build).length !== 5) return false;
  if (!s.view || !number(s.view.x,-1e7,1e7) || !number(s.view.y,-1e7,1e7) || !number(s.view.scale,0.65,3.2)) return false;
  if (!s.map || !list(s.map.lands, p => list(p, point,1000) && p.length >= 3,100) || !s.map.lands.length) return false;
  if (!list(s.map.cities,c => point(c) && text(c.id) && text(c.name) && number(c.size),100) || !list(s.map.resources,r => point(r) && ["ore","mana"].includes(r.type) && number(r.power),1000) || !list(s.map.terrainMarks,m => point(m) && TERRAIN[m.terrain] && number(m.scale,0.1,10))) return false;
  if (!list(s.map.ruins,r => point(r) && /^ruin-\d+$/.test(r.id) && text(r.name) && integer(r.size,1,CompanyCore.MAX_SIZE),10)) return false;
  const ruinIds = Array.isArray(s.dungeons) ? s.dungeons.map(d => d?.ruinId).filter(Boolean) : [];
  if (new Set(ruinIds).size !== ruinIds.length || !ruinIds.every(id => s.map.ruins.some(r => r.id === id))) return false;
  const facility = d => point(d) && text(d.id) && text(d.name) && TERRAIN[d.terrain];
  if (!list(s.dungeons,d => facility(d) && integer(d.size,1,CompanyCore.MAX_SIZE) && !("floors" in d) && counts(d.garrison) && number(d.rating,1,5) && number(d.threat,0,100) && d.last && Object.entries(d.last).every(([k,v]) => k === "reason" ? text(v) : k === "taken" ? CompanyCore.validChest(v) : number(v,-1e9)) && integer(d.integrity,0,3) && ["safe","hold"].includes(d.retreat) && integer(d.operatingMonths) && DungeonSim.validWalk(d.lastWalk))) return false;
  if (!list(s.mines,m => facility(m) && integer(m.yield) && integer(m.total))) return false;
  if (!list(s.log,text,100)) return false;
  if (!list(s.monthReport,r => text(r.name) && Object.entries(r).every(([k,v]) => ["name","reason"].includes(k) ? text(v) : k === "taken" ? CompanyCore.validChest(v) : number(v,-1e9)))) return false;
  if (s.settlement !== null && (!s.settlement || !integer(s.settlement.month,1,CompanyCore.scenario(s).months) || s.turn !== s.settlement.month + 1)) return false;
  if (!s.tutorial || typeof s.tutorial !== "object" || !["built","deployed","treasure","traded","operated","rooms"].every(k => typeof s.tutorial[k] === "boolean")) return false;
  if (!text(s.outcome) || typeof s.rescueUsed !== "boolean") return false;
  if(!["cashOpening","cashSalesOpening","debt","cashSales"].every(k=>integer(s[k]))||s.cashSalesOpening>s.cashSales||!number(s.cumulativeProfit,-1e9))return false;
  if(!CompanyCore.validBooks(s.books))return false;
  if((!Object.entries(s.saleDraft).every(([id,n])=>text(id)&&integer(n))))return false;
  if(s.lastCashReport&&(!integer(s.lastCashReport.month,1,24)||!["opening","income","spent","closing"].every(k=>integer(s.lastCashReport[k]))||!number(s.lastCashReport.change,-1e9)))return false;
  return validExperience(s) && CompanyCore.valid(s);
}

// 魔貨を受け取る（あと払いがあれば先に払う）。魂の売却と落とし物で共通
function receiveCash(cash) {
  const payment = Math.min(cash, state.debt);
  state.debt -= payment;
  state.maka += cash - payment;
  state.cashSales += cash;
  return payment;
}

function tradeSoul(lotId, count) {
  if (state.outcome || !Number.isSafeInteger(count) || count < 1) return false;
  const lot = state.soulLots.find(l => l.id === lotId);
  if (!lot || count > lot.count) return false;
  const cash = lotCash(lot, count);
  lot.count -= count;
  state.saleDraft[lotId]=0;
  const payment = receiveCash(cash);
  state.tutorial.traded = true;
  syncSouls();
  playSound("coin");
  addLog(`魂を売って${cash}魔貨。あと払いを${payment}魔貨清算しました。`);
  return true;
}

function finishSettlement() {
  if (!state.settlement || state.outcome) return;
  const afterPayment = Math.max(0,state.debt-state.maka);
  const soulCash = unsoldSoulCash();
  if (soulCash > 0 && marketReady() && afterPayment > 0 && (afterPayment >= 40 || state.settlement.month === CompanyCore.scenario(state).months)) {
    state.marketOpen = true; state.reportOpen = false;
    addLog("まだ売れる魂があるよ。先に売って、あと払いを減らそう。");
    render(); return;
  }
  const payment = Math.min(state.maka, state.debt);
  state.maka -= payment; state.debt -= payment;
  const month = state.settlement.month;
  state.lastCashReport={month,...companyCashReport()};
  if (CompanyCore.closingMonth(state, month)) booksCloseMonth = month;
  state.cashOpening=state.maka;
  state.cashSalesOpening=state.cashSales;
  if (state.debt >= 40) state.outcome = "経営破綻：あと払いが40魔貨に達しました。";
  else if (month >= CompanyCore.scenario(state).months) {
    const goal=CompanyCore.goals(state);
    state.outcome = goal.won ? `目標達成！「${goal.config.name}」をクリアしました。` : `チャレンジ終了：「${goal.config.name}」の目標をたしかめ、次に挑戦しよう。`;
  }
  state.settlement = null;
  state.marketOpen = false; state.reportOpen = false;
  if(state.outcome)state.scoreOpen=true;
  render();
}

function buyMaterials(count) {
  if (state.outcome || state.settlement || !Number.isSafeInteger(count) || count < 1 || count > 999) return false;
  if (state.maka < count) { addLog("素材を買うお金が足りません。"); return false; }
  state.maka -= count; state.material += count;
  addLog(`素材を${count}個買いました。${count}魔貨使いました。`);
  return true;
}

function requestRescue() {
  if (state.outcome || state.settlement || state.rescueUsed || state.mines.length || state.material >= 32) return false;
  state.rescueUsed = true;
  state.material += 50;
  state.monsters[monsterKey(MONSTERS[0],1)] = (state.monsters[monsterKey(MONSTERS[0],1)] || 0) + 5;
  addLog("魔界からお助け便！ 素材50個とスライム５匹をもらいました。１回だけ使えます。");
  return true;
}

// 公開する前のチェック（中を作る → ボス → 魔物 → 宝）。全部そろうと「公開する」が押せる
function openChecklist(d) {
  return [
    { label: "中を作る（入口からボスと宝箱まで道がつながる）", ok: CompanyCore.roomStats(d).ok },
    { label: "ボスがいる", ok: Boolean(CompanyCore.person(state, d.bossId)) },
    { label: "魔物を置く", ok: totalGarrison(d) > 0 },
    { label: "宝箱に宝を入れる", ok: CompanyCore.chestGoods(d) > 0 },
    { label: "街から道がつながっている", ok: Boolean(cityAccess(d.x, d.y)) },
  ];
}

function openDungeon(d) {
  if (!d || d.opened || state.outcome || state.settlement) return false;
  const missing = openChecklist(d).find((c) => !c.ok);
  if (missing) { addLog(`${d.name}はまだ公開できません：${missing.label}`); return false; }
  d.opened = true;
  addLog(`${d.name}を公開しました！ 来月から冒険者がやって来ます。`);
  return true;
}

function renderDungeonDetail(d) {
  prepareCompany();
  const last = d.last;
  const boss = d.bossState;
  const route = cityAccess(d.x,d.y);
  els.detailTitle.textContent = d.name;
  const rooms = CompanyCore.roomStats(d);
  els.detailBody.innerHTML = `
    <div class="dungeonState ${!d.bossId || !route || !rooms.ok || !totalGarrison(d) || !CompanyCore.chestGoods(d) || boss.injury || !d.integrity ? "needsCare" : "readyState"}">${!d.integrity ? "こわれています。修理しましょう" : !route ? "街から陸の道がなく、冒険者が来られません" : !d.bossId ? "社員名簿からボスを任命しよう" : !rooms.ok ? `ダンジョンの中：${rooms.problem}` : boss.injury ? "ボスがお休み中です" : !totalGarrison(d) ? "魔物を置くと、準備が進みます" : !CompanyCore.chestGoods(d) ? "あと少し！ 宝箱に宝を入れましょう" : !d.opened ? "準備OK！ 「公開する」を押すと冒険者が来ます" : "営業の準備OK！ １か月進めましょう"}</div>
    ${d.opened ? "" : `<div id="prepare-open" class="managementSection openSection"><h3>公開する</h3><ul class="wide openChecklist">${openChecklist(d).map((c) => `<li class="${c.ok ? "done" : ""}">${c.ok ? "✓" : "・"} ${c.label}</li>`).join("")}</ul><button class="wide primary" data-manage="open" ${openChecklist(d).every((c) => c.ok) && !state.outcome && !state.settlement ? "" : "disabled"}>公開する</button><p class="wide hint">公開すると、来月から冒険者がやって来ます。公開する前に「ダンジョンをのぞく」で、来月のようすを予想できます。</p></div>`}
    <div class="kpis">${[
      ["ここにいる魔物", `${totalGarrison(d)} / ${dungeonCapacity(d)}匹`], ["宝箱の中身", `${CompanyCore.chestCount(d)}個`], ["人気・認知度", `★${d.rating.toFixed(1)} ・ ${d.awareness}`], ["先月の満足度", last.visitors ? `${last.satisfaction ?? "―"}` : "―"],
    ].map(([label, value]) => `<div class="kpi"><span>${label}</span><strong>${value}</strong></div>`).join("")}</div>
    <p class="kpiFlow">満足度が高い → 口コミで<b>人気★</b>と<b>認知度</b>が上がる → 来る冒険者が増える</p>
    ${(r => `<p class="themeNote roleNote">${uiIcon("shop")}<span><b>店の役割：${r.name}</b>${r.hint}。${r.id === "easy" ? "狩り場の店があると、ここで育った冒険者がそちらへ向かう" : r.id === "hunt" ? "満足度の高いやさしい店があると、毎月 認知度が上がる" : "中を作る画面のむずかしさで変わる"}</span></p>`)(CompanyCore.storeRole(d))}
    ${rivalNoteHTML(d)}
    ${(t => t.mix ? `<p class="themeNote">${uiIcon("calendar")}<span><b>今月のお題「${t.name}」</b>${t.hint}</span></p>` : "")(CompanyCore.monthTheme(state))}
    <div class="detailTabs" role="tablist" aria-label="ダンジョンのメニュー"><button id="tab-prepare" role="tab" aria-selected="true" aria-controls="panel-prepare" data-detail-tab="prepare">営業のじゅんび</button><button id="tab-results" role="tab" aria-selected="false" aria-controls="panel-results" data-detail-tab="results">先月のけっか</button></div>
    <div id="panel-prepare" role="tabpanel" aria-labelledby="tab-prepare">
    <button class="patrolButton" data-patrol-forecast="1">ダンジョンをのぞく（来月の予想）</button>
    <button class="roomsButton${rooms.ok ? "" : " needsRooms"}" data-manage="rooms">${uiIcon("build")}<span>ダンジョンの中を作る<small>${rooms.ok ? `1マスのストレス ${rooms.stressPerStep.toFixed(1)}・くらいマス${rooms.dark}・入口${rooms.entranceWide ? "広い" : "せまい"}` : rooms.problem}</small></span></button>
    <nav class="prepNavigation" aria-label="準備するもの"><button data-prep-jump="monsters">魔物の準備へ</button><button data-prep-jump="treasure">宝の準備へ</button></nav>
    <div id="prepare-monsters" class="managementSection"><h3>１ 魔物をえらぶ</h3>
      <p class="wide choiceLabel">種類と強さ</p><div class="wide">${choiceGroupHTML('id="monsterChoice"', "魔物の種類と強さ", monsterRanks().map((key) => ({ value: key, html: `<b>${monsterLabel(key)}</b><small>１匹${monsterBuyPrice(key)}魔貨${state.turn >= CompanyCore.MONSTER_MARKET_FROM ? marketMark(monsterMarket(key)) : ""}</small>` })), d.orderDraft?.monsterChoice)}</div>
      ${monsterMarketHTML()}
      <label class="quantityLabel">何匹？<input id="monsterQuantity" type="number" min="1" max="999" value="5" aria-label="魔物数量"></label>
      <div class="quantityPresets wide" aria-label="魔物の数"><button data-quantity="monsterQuantity" data-count="1">１匹</button><button data-quantity="monsterQuantity" data-count="5">５匹</button><button data-quantity="monsterQuantity" data-count="10">10匹</button><button data-quantity="monsterQuantity" data-count="available">置けるだけ</button></div>
      <p id="monsterCostPreview" class="wide costPreview"></p>
      <p id="monsterRoleDescription" class="wide hint"></p>${lockedMonstersHTML()}
      <div class="actionRow wide"><button data-manage="buy">魔物を買う</button><button data-manage="deploy">手持ちから置く</button></div><button class="quietAction wide" data-manage="withdraw">手持ちにもどす</button>
    </div>
    <div id="prepare-treasure" class="managementSection"><h3>２ 宝箱に入れる</h3>
      <p class="wide chestNow">いまの中身：<b>${CompanyCore.chestText(d.chest)}</b></p>
      <p class="wide choiceLabel">入れる物</p><div class="wide">${choiceGroupHTML('id="treasureChoice"', "宝箱に入れる物", CompanyCore.CHEST_IDS.map((id) => { const t = CompanyCore.chestItems[id]; return { value: id, html: `<b>${t.name}</b><small>素材${t.cost}</small>` }; }), d.orderDraft?.treasureChoice)}</div>
      <p id="treasureHint" class="wide hint"></p>
      <label class="quantityLabel">何個？<input id="treasureQuantity" type="number" min="1" max="999" value="3" aria-label="宝数量"></label><div class="quantityPresets wide" aria-label="宝の数"><button data-quantity="treasureQuantity" data-count="1">１個</button><button data-quantity="treasureQuantity" data-count="3">３個</button><button data-quantity="treasureQuantity" data-count="5">５個</button><button data-quantity="treasureQuantity" data-count="available">作れるだけ</button></div><p id="treasureCostPreview" class="wide costPreview"></p><button class="wide" data-manage="treasure">作って宝箱に入れる</button>${workshopReady()?`<button class="wide quietAction" data-manage="workshop">製作部で宝を自作する</button>`:""}
      <p class="wide hint">いい宝ほど強い冒険者が来て、持ち帰られると口コミで評判が上がります。中身が地味だと、ものたりなく感じます。</p>
    </div>
    <div id="prepare-rumor" class="managementSection"><h3>３ 宣伝（認知度 ${Math.round(d.awareness)}）</h3><p class="wide hint">認知度が高いほど冒険者が来ます。満足した冒険者の口コミでも上がり、営業しないと下がります。${deptOpen("pr")?"噂を流す・街の人の調査は宣伝部でできます。":"宣伝は、会社が育つと ミルカが宣伝部を作ってくれます。"}</p>${deptOpen("pr")?'<button class="wide" data-manage="prDept">宣伝部へ</button>':""}</div>
    <details class="strengthDetails"><summary>活かさず殺さずメーター（予想：${forecastBattle(d).mood.label}）</summary>${battleComparisonHTML(d)}</details>
    <details id="prepare-boss" class="bossSettings"><summary>ボス・守りの設定</summary>
    <p>${boss.name} Lv${boss.level} ${boss.injury ? `負傷・あと${boss.injury}か月` : "勤務中"}</p>
    <button data-manage="roster">社員名簿で採用・任命・育成</button>
    <p class="choiceLabel">強い敵が来たら</p>${choiceGroupHTML('id="retreatPolicy"', "強い敵が来たら", [{ value: "safe", html: "早めに逃げる" }, { value: "hold", html: "最後まで戦う" }], d.retreat)}
    <p class="hint">早めに逃げると魔物とボスの被害が減りますが、残った宝の半分と建物のじょうぶさ１を失います。最後まで戦うと宝と建物を守れますが、魔物の被害とボスのお休みが増えます。</p>
    <div class="actionRow"><button data-manage="roster">サブボス・管理官を任命</button><button data-manage="repair">修復 素材20</button></div>
    <button data-manage="facilities">店舗一覧で移転・拡張・解体</button>
    </details><div class="dungeonIdentity"><b>${CompanyCore.dungeonKinds[d.kind].name}・${dungeonIdentity(d)}</b><details><summary>名前をつける</summary><label>ダンジョン名 <input id="dungeonName" maxlength="24" aria-label="ダンジョン名"></label><button data-manage="rename">名前を変える</button></details></div>
    <p class="hint">${route ? `冒険者が来る街：${route.city.name} / 道のり：${route.d < 145 ? "近い" : route.d < 300 ? "ほどよい" : "遠い"}` : "街から陸の道がつながっていません。冒険者は来られません。"}</p></div>
    <div id="panel-results" role="tabpanel" aria-labelledby="tab-results" hidden>
      ${last.visitors ? '<button class="patrolButton" data-patrol-last="1">先月の様子を見る</button>' : ""}
      <div class="resultFlow"><span>来た人 <b>${last.visitors}人</b></span><span>倒した人 <b>${last.souls}人</b></span><span>帰った人 <b>${last.escaped || 0}人</b></span></div>
      <div class="moneyResult ${last.profit < 0 ? "loss" : "gain"}"><span>営業のもうけ（ねうち）</span><strong>${signedNumber(last.profit)}</strong></div>
      <p>魂のねうち ${last.revenue} ＋ 帰った人の落とし物 ${last.drops ?? 0}魔貨 − 消耗品や運営の費用 ${last.cost}</p><p class="hint">魂は売ってはじめて魔貨になります。この店が今月直接払った運営費は${last.upkeep || 0}魔貨です。会社全体のお金の増減は月次報告で見られます。</p>
      <p>満足度 ${last.visitors ? `${last.satisfaction ?? "―"}（${DungeonSim.mood(lastCounts(last)).label}）` : "―"} / 認知度 ${d.awareness}</p>
      ${last.visitors ? outcomeBarHTML(lastCounts(last)) : ""}
      ${lossAdviceHTML(last)}
      <p>人気 ${d.rating.toFixed(1)}★ / 人間の警戒 ${Math.round(d.threat || 0)} / 建物のじょうぶさ ${d.integrity}/3</p>
      <p>${last.reason || "まだ営業していません。１か月進めると結果が出ます。"}</p>
      <details><summary>くわしい経営データ</summary><p>売上のうち、もうけの割合 ${last.margin}% / 維持費 ${last.upkeep || 0} / 魔物の消費 ${last.monsterLoss || 0}匹</p></details>
      ${reviewsHTML(d)}
    </div>`;
  document.getElementById("dungeonName").value=d.name;
  if (d.orderDraft) {
    for (const id of ["monsterChoice", "monsterQuantity", "treasureChoice", "treasureQuantity"]) {
      const element = document.getElementById(id);
      if (d.orderDraft[id] !== undefined && element.type !== "hidden") element.value = d.orderDraft[id];
    }
  }
  syncChoices(els.detailBody);
  updatePreparationPreview();
  if(!state.outcome&&!state.settlement&&(!totalGarrison(d)||!CompanyCore.chestGoods(d)))focusPreparation(!totalGarrison(d)?"monsters":"treasure");
}

function focusPreparation(target) {
  const section=document.getElementById(`prepare-${target}`);
  if(!section)return;
  document.getElementById("panel-prepare").hidden=false;
  document.getElementById("panel-results").hidden=true;
  for(const name of ["prepare","results"])document.getElementById(`tab-${name}`).setAttribute("aria-selected",String(name==="prepare"));
  if(section.tagName==="DETAILS")section.open=true;
  section.tabIndex=-1;
  section.scrollIntoView({block:"start"});
  // パネルが低いときも、すぐ押すボタン（買う・入れる）は見えるようにする
  section.querySelector(".actionRow")?.scrollIntoView({block:"nearest"});
  section.focus({preventScroll:true});
}

function signedNumber(number) { return `${number>0?"+":""}${number}`; }
function companyCashReport() {
  const income=state.cashSales-state.cashSalesOpening;
  return {opening:state.cashOpening,income,spent:state.cashOpening+income-state.maka,closing:state.maka,change:state.maka-state.cashOpening};
}

// 赤字の月に、いちばん大きい費用と次の一手を短く示す
function lossAdvice(r) {
  if (!r || r.profit >= 0 || !r.visitors || r.monsterCost === undefined) return "";
  const items = [
    {name:"やられた魔物の買い直し",value:r.monsterCost,tip:"冒険者に魔物がたくさんやられています。強い魔物を少し混ぜるか、宝を安くして冒険者のLvを下げよう"},
    {name:"持ち帰られた宝",value:r.treasureCost,tip:"宝がたくさん持ち出されています。安い宝にするか、魔物を足して倒す割合を少し上げよう"},
    {name:"維持費・給料",value:r.upkeep,tip:"店の維持費や給料が、今の客の数には重めです。噂を流して客を増やそう"},
  ].sort((a,b)=>b.value-a.value);
  const fewSouls = r.souls / r.visitors < CompanyCore.sweetZone.low;
  return `赤字のわけ：いちばん大きい費用は「${items[0].name}」（${items[0].value}魔貨）。${fewSouls ? "倒した人が少なく、魂のねうちが足りません。魔物を増やして、倒す割合を25〜55%に近づけよう" : items[0].tip}`;
}
function lossAdviceHTML(r) { const text = lossAdvice(r); return text ? `<p class="lossAdvice">${text}</p>` : ""; }

function cashReportHTML() {
  const cash=state.settlement?companyCashReport():state.lastCashReport||companyCashReport();
  const unsold=unsoldSoulCash();
  return `<section class="cashReport"><h3>会社全体の魔貨の増減</h3><div class="moneyResult ${cash.change<0?"loss":"gain"}"><span>手元のお金の増減</span><strong>${signedNumber(cash.change)}魔貨</strong></div><div class="cashBreakdown"><span>月はじめ <b>${cash.opening}魔貨</b></span><span>魂を売ったお金・落とし物 <b>＋${cash.income}魔貨</b></span><span>買い物・運営・支払い <b>−${cash.spent}魔貨</b></span><span>${state.settlement?"いま":"月おわり"} <b>${cash.closing}魔貨</b></span></div><p>売っていない魂：今のねだんで${unsold}魔貨分。営業が黒字でも、魂を売るまではお金が増えません。</p></section>`;
}

function shortfallSalePlan() {
  let remaining=Math.max(0,state.debt-state.maka);
  const plan=[];
  for(const lot of state.soulLots.filter(l=>l.count>0).slice().sort((a,b)=>soulPrice(a)-soulPrice(b))) {
    if(!remaining)break;
    let count=Math.min(lot.count,Math.ceil(remaining/soulPrice(lot)));
    while(count<lot.count&&lotCash(lot,count)<remaining)count++;
    plan.push({id:lot.id,count});remaining=Math.max(0,remaining-lotCash(lot,count));
  }
  return {plan,remaining};
}

// 月末に魂を取り込んだ後、残りの魂を全部売っても払えない額（0なら問題なし）
function absorbPaymentGap(lotId, count) {
  const lot = state.soulLots.find(l => l.id === lotId);
  if (!state.settlement || !lot || !Number.isSafeInteger(count) || count < 1 || count > lot.count) return 0;
  const shortage = Math.max(0, state.debt - state.maka);
  const before = Math.max(0, shortage - unsoldSoulCash());
  const after = Math.max(0, shortage - (unsoldSoulCash() - lotCash(lot, count)));
  return after > before ? after : 0;
}

function autoSettle() {
  if(!state.settlement||state.outcome||!marketReady())return false;
  const result=shortfallSalePlan();
  result.plan.forEach(s=>tradeSoul(s.id,s.count));
  state.marketOpen=false;
  if(Math.max(0,state.debt-state.maka)>0&&unsoldSoulCash()>0)return false;
  finishSettlement();
  return !state.settlement;
}

function sellSelectedSouls(selection) {
  if(state.outcome||!Array.isArray(selection)||!selection.length||new Set(selection.map(s=>s.id)).size!==selection.length)return false;
  if(!selection.every(s=>Number.isSafeInteger(s.count)&&s.count>0&&state.soulLots.some(l=>l.id===s.id&&l.count>=s.count)))return false;
  selection.forEach(s=>tradeSoul(s.id,s.count));
  return true;
}

function saleSelection() {
  return [...document.querySelectorAll("[data-sale-lot]")].map(input=>({id:input.dataset.saleLot,count:Number(input.value)}));
}

function updateSalePreview() {
  const summary=document.getElementById("saleSelectionSummary");
  if(!summary)return;
  let count=0,cash=0,invalid=false;
  for(const selected of saleSelection()) {
    const lot=state.soulLots.find(l=>l.id===selected.id);
    const valid=lot&&Number.isSafeInteger(selected.count)&&selected.count>=0&&selected.count<=lot.count;
    invalid ||= !valid;
    if(valid){count+=selected.count;cash+=lotCash(lot,selected.count);}
    for(const kind of ["sell","absorb"]){const button=document.querySelector(`[data-${kind}-lot="${selected.id}"]`);if(button)button.disabled=Boolean(state.outcome)||!valid||!selected.count;}
  }
  summary.textContent=invalid?"数は０から手持ちの数までの整数を入れてください。":`${count}個を売ると${cash}魔貨。支払後の不足は${Math.max(0,state.debt-state.maka-cash)}魔貨です。`;
  const button=document.querySelector('[data-company="sellSelected"]');
  if(button){button.disabled=Boolean(state.outcome)||invalid||!count;button.textContent=`選んだ${count}個を売る（${cash}魔貨）`;}
}

// まだ買えない魔物（研究「種類研究」で上から順にふえる）
function lockedMonstersHTML() {
  const locked = MONSTERS.slice(state.research.monsterTypes);
  return locked.length ? `<p class="wide hint lockedMonsters">研究でふえる魔物：${locked.map((m) => m.name).join("・")}（研究の「種類研究」で、次は${locked[0].name}）</p>` : "";
}

function updatePreparationPreview() {
  const key = document.getElementById("monsterChoice")?.value;
  const m = document.getElementById("monsterCostPreview");
  const t = document.getElementById("treasureCostPreview");
  if (m && key) m.textContent = `${integerInput("monsterQuantity")}匹買うと ${monsterBuyPrice(key) * integerInput("monsterQuantity")}魔貨${monsterBuyPrice(key)!==monsterCost(key)?`（いつものねだんなら${monsterCost(key) * integerInput("monsterQuantity")}魔貨。${[monsterMarket(key)!==1?`相場×${monsterMarket(key).toFixed(2)}`:"",CompanyCore.deptEffect(state,"monster").buy!==1?"魔物管理部のおかげ":""].filter(Boolean).join("・")}）`:""} / 手持ち ${state.monsters[key] || 0}匹`;
  const role=document.getElementById("monsterRoleDescription");if(role&&key)role.textContent=CompanyCore.monsterRoles[parseMonsterKey(key).monster.id];
  const treasure = CompanyCore.chestItems[document.getElementById("treasureChoice")?.value];
  if (t && treasure) t.textContent = `必要な素材 ${treasure.cost * integerInput("treasureQuantity")} / 持っている素材 ${state.material}`;
  const hint = document.getElementById("treasureHint"); if (hint && treasure) hint.textContent = `【${treasure.kind}】${treasure.hint}`;
  const d=state.selected?.type==="dungeon"?findSelected():null;
  if(d&&key&&m) {
    const amount=integerInput("monsterQuantity"),room=dungeonCapacity(d)-totalGarrison(d),stock=state.monsters[key]||0;
    m.textContent+=` / 空き ${room}匹`;
    const blocked=Boolean(state.outcome||state.settlement);
    for(const [action,disabled] of [["buy",!amount||monsterBuyPrice(key)*amount>state.maka],["deploy",!amount||amount>stock||amount>room],["withdraw",!amount||amount>(d.garrison?.[key]||0)]]) {
      const button=els.detailBody.querySelector(`[data-manage="${action}"]`);if(button)button.disabled=blocked||disabled;
    }
    const button=els.detailBody.querySelector('[data-manage="treasure"]');
    if(button)button.disabled=blocked||!treasure||!integerInput("treasureQuantity")||treasure.cost*integerInput("treasureQuantity")>state.material;
  }
}

// 魔物の仕入れ値（魔物管理部の担当しだいで安く、やさしい担当だと少し高く）
// 魔物の相場（月ごとに上がり下がり）。month を変えると来月の見通し
function marketKinds() { return state.research?.monsterTypes || 1; }
function monsterMarket(key, month = state.turn) { return CompanyCore.monsterMarket(state.seed, month, parseMonsterKey(key).monster.id, marketKinds()); }
// 魔物のニュース：今月のニュースと、先月のなごり。魔物管理部の担当がいると、来月のニュースも
function monsterNewsHTML() {
  const m = state.turn, k = marketKinds(), name = (n) => MONSTERS.find((x) => x.id === n.id)?.name || "魔物", text = (n) => n.text.replaceAll("{m}", name(n));
  const now = CompanyCore.monsterNews(state.seed, m, k), prev = CompanyCore.monsterNews(state.seed, m - 1, k), next = CompanyCore.deptHead(state, "monster") ? CompanyCore.monsterNews(state.seed, m + 1, k) : null;
  const pct = (n, half) => `${n.up ? "+" : "−"}${Math.round(n.size * (half ? 50 : 100))}%`, lines = [];
  // 仕入れは安いほうがうれしいので、上がる＝赤・下がる＝緑
  if (now) lines.push(`<p class="soulNewsLine">${uiIcon("scroll")}<b>魔物のニュース</b>「${text(now)}」<span class="${now.up ? "mkUp" : "mkDown"}">${name(now)} ${pct(now)}</span></p>`);
  if (prev) lines.push(`<p class="soulNewsLine fading">先月のニュースのなごり：「${text(prev)}」<span>${name(prev)} ${pct(prev, true)}（来月には消える）</span></p>`);
  if (next) lines.push(`<p class="soulNewsLine ahead">魔物管理部の見通し：来月「${text(next)}」<span>${name(next)} ${pct(next)}</span></p>`);
  return lines.length ? `<div class="soulNews monsterNews">${lines.join("")}</div>` : "";
}
function monsterBuyPrice(key, month = state.turn) { return Math.max(1, Math.ceil(monsterCost(key) * CompanyCore.deptEffect(state, "monster").buy * monsterMarket(key, month) - 1e-9)); }
// 相場のしるし：高い・安い・ふつう
function marketMark(rate) { return rate >= 1.1 ? `<em class="mkUp">▲高い</em>` : rate <= 0.9 ? `<em class="mkDown">▼安い</em>` : `<em class="mkFlat">ふつう</em>`; }
// 今月の魔物の相場：種類ごとに、この8か月の相場のグラフ（魂のレートと同じ形）。魔物管理部の担当がいると、来月の見通しも
function monsterMarketHTML() {
  if (state.turn < CompanyCore.MONSTER_MARKET_FROM) return `<p class="wide hint marketNote">魔物の仕入れ値は、${CompanyCore.MONSTER_MARKET_FROM}か月目から月ごとに上がり下がりします（相場）。</p>`;
  const kinds = [...new Set(monsterRanks().map((k) => parseMonsterKey(k).monster.id))], head = CompanyCore.deptHead(state, "monster");
  const from = Math.max(1, state.turn - RATE_MONTHS + 1), months = []; for (let m = from; m <= state.turn; m++) months.push(m);
  const card = (id) => { const m = MONSTERS.find((x) => x.id === id), rate = (mo) => CompanyCore.monsterMarket(state.seed, mo, id, marketKinds()), now = rate(state.turn), cost = monsterCost(`${id}:lv1`);
    return `<div class="marketCard"><span>${m.name}<b>×${now.toFixed(2)}</b></span><small>Lv1 いつも${cost} → いま${monsterBuyPrice(`${id}:lv1`)}魔貨</small>${rateSvgHTML(months.map((mo) => rate(mo) * cost), cost, `${m.name}の相場の動き`, head ? rate(state.turn + 1) * cost : null)}</div>`; };
  return `<div class="wide marketBoard">${monsterNewsHTML()}<p class="marketTitle"><b>今月の魔物の相場</b><small>点線はいつものねだん。${head ? "白い丸は来月の見通し（魔物管理部）" : "魔物管理部の担当がいると、来月の見通しも出ます"}</small></p>${kinds.map(card).join("")}</div>`;
}
function buyMonsters(key, quantity) {
  if (state.outcome || state.settlement) return false;
  if (!monsterRanks().includes(key) || !Number.isSafeInteger(quantity) || quantity < 1 || quantity > 999) return false;
  const cost = monsterBuyPrice(key) * quantity;
  if (state.maka < cost) { addLog(`魔貨不足。必要${cost}。`); return false; }
  state.maka -= cost;
  state.monsters[key] = (state.monsters[key] || 0) + quantity;
  CompanyCore.bookMonsterBuy(state, key, cost);
  addLog(`仕入（${monsterLabel(key)}）${cost} / 魔貨 ${cost}。在庫+${quantity}。`);
  return true;
}

function deployMonsters(d, key, quantity, withdraw = false) {
  if (state.outcome || state.settlement || !d || !monsterRanks().includes(key) || !Number.isSafeInteger(quantity) || quantity < 1 || quantity > 999) return false;
  const available = withdraw ? (d.garrison[key] || 0) : (state.monsters[key] || 0);
  if (quantity > available || (!withdraw && totalGarrison(d) + quantity > dungeonCapacity(d))) {
    addLog("数量が在庫または配置上限を超えています。"); return false;
  }
  const delta = withdraw ? -quantity : quantity;
  state.monsters[key] = (state.monsters[key] || 0) - delta;
  d.garrison[key] = (d.garrison[key] || 0) + delta;
  if (!withdraw) state.tutorial.deployed = true;
  addLog(`${d.name}: ${monsterLabel(key)} ${quantity}匹を${withdraw ? "回収" : "配置"}。`);
  return true;
}

function placeTreasure(d, id, quantity) {
  if (!d) return false;
  const result = CompanyCore.fillChest(state, d.id, id, quantity);
  addLog(result.message);
  if (result.ok) state.tutorial.treasure = true;
  return result.ok;
}

function lastCounts(r) { return { satisfied:r.satisfied||0, pinch:r.pinch||0, stressed:r.stressed||0, bored:r.bored||0, defeated:r.souls||0 }; }
function outcomeCounts(c) { return { satisfied:c.satisfied, pinch:c.pinch, stressed:c.stressed, bored:c.bored }; }

// Same formulas as operatingMonth, without randomness or changes, for the patrol preview.
function forecastMonth(d) {
  const near = cityAccess(d.x, d.y), boss = d.bossState, garrison = totalGarrison(d);
  const hasBoss = Boolean(CompanyCore.person(state,d.bossId));
  const rooms = CompanyCore.roomStats(d);
  const open = Boolean(near) && hasBoss && !boss.injury && d.integrity > 0 && garrison > 0 && CompanyCore.chestGoods(d) > 0 && rooms.ok;
  const visitors = open ? Math.min(dungeonCapacity(d) * 2, Math.round(dungeonDemand(d.x,d.y,d.terrain,CompanyCore.chestLure(d),d.rating,near)*(state.monthEffect?.visitors||1)*CompanyCore.deptEffect(state,"pr").visitors*CompanyCore.awarenessFactor(d)*CompanyCore.rivalFactor(state,d)*CompanyCore.roomComfort(d).visitorFactor*CompanyCore.roomRating(d).visitorFactor*CompanyCore.roomDanger(d).visitorFactor)) : 0;
  const level = adventurerLevel(d), p = dungeonPowers(d, level);
  const sim = DungeonSim.run(simInput(d, visitors, level, `preview|${d.id}|${state.turn}`));
  const souls = sim.counts.defeated, escaped = visitors - souls;
  return { forecast:true, visitors, souls, escaped, bossReached:sim.bossReached, bossDown:sim.bossDown ? 1 : 0, ...outcomeCounts(sim.counts), drops:Math.round(CompanyCore.escapeDrop(escaped,level)*CompanyCore.deptEffect(state,"finance").drops), avgLevel:level, treasureTaken:sim.treasureTaken, taken:sim.taken, mimics:sim.mimicsBeaten+sim.mimicFalls, monsterLoss:Math.min(garrison, visitors ? Math.max(1, Math.round(escaped * level / (12 + p.total / 8) * p.effects.lossFactor * CompanyCore.deptEffect(state,"monster").loss)) : 0), walk:DungeonSim.sample(sim) };
}

const BOSS_DOWN_MONTHS = 2, BOSS_GRACE_MONTHS = CompanyCore.BEGINNER_MONTHS;
function operatingMonth(d, random) {
  const boss = d.bossState;
  const near = cityAccess(d.x, d.y);
  const distanceToCity = near?.d ?? 800;
  const terrain = TERRAIN[d.terrain];
  const garrison = totalGarrison(d);
  const injured = boss.injury > 0;
  if (injured) boss.injury--;
  const hasBoss=Boolean(CompanyCore.person(state,d.bossId));
  const rooms = CompanyCore.roomStats(d);
  const open = d.opened && Boolean(near) && hasBoss && !injured && d.integrity > 0 && garrison > 0 && CompanyCore.chestGoods(d) > 0 && rooms.ok;
  const demand = dungeonDemand(d.x,d.y,d.terrain,CompanyCore.chestLure(d),d.rating,near)*(state.monthEffect?.visitors||1)*CompanyCore.deptEffect(state,"pr").visitors*CompanyCore.awarenessFactor(d)*CompanyCore.rivalFactor(state,d);
  // せまい入口だと入るのをためらう人がいる。形の評価（星）が高いと人が集まる
  const visitors = open ? Math.min(dungeonCapacity(d) * 2, Math.round(demand * CompanyCore.roomComfort(d).visitorFactor * CompanyCore.roomRating(d).visitorFactor*CompanyCore.roomDanger(d).visitorFactor * (0.9 + random() * 0.2))) : 0;
  const level = visitors ? adventurerLevel(d) : 0;
  const powers = dungeonPowers(d, Math.max(1, level)), effects = powers.effects, power = powers.total;
  // 冒険者を1人ずつ歩かせる。倒れた人が魂になり、宝を見つけた人が持ち帰る
  const sim = DungeonSim.run(simInput(d, visitors, Math.max(1, level), Math.floor(random() * 4294967296)));
  const killed = sim.counts.defeated;
  const escaped = visitors - killed;
  // 宝箱は歩いた結果のとおりに減る（持ち帰られた宝と、たおされたミミック）
  const taken = sim.taken, treasureTaken = sim.treasureTaken, mimicCost = sim.mimicsBeaten * CompanyCore.chestItems.mimic.cost;
  d.chest = { ...sim.chestLeft };
  let loot = treasureTaken, stolenCost = 0;
  const keeper = CompanyCore.deptEffect(state, "monster");
  const losses = Math.min(garrison, visitors ? Math.max(1, Math.round(escaped * level / (12 + power / 8)*effects.lossFactor*keeper.loss)) : 0);
  let remaining = losses;
  let consumedCost = 0;
  const lostKeys = {};
  for (const [key, count] of Object.entries(d.garrison || {})) {
    const lost = Math.min(count, remaining);
    d.garrison[key] -= lost;
    if (lost) lostKeys[key] = lost;
    consumedCost += lost * monsterCost(key);
    remaining -= lost;
  }
  // 魔物管理部：やられた魔物を、倉庫の手持ちから自動でうめる（担当がてきぱきしているほど多く）
  let refilled = 0;
  if (keeper.refill > 0) for (const [key, lost] of Object.entries(lostKeys)) {
    const n = Math.min(state.monsters[key] || 0, Math.floor(lost * keeper.refill + 1e-9));
    if (n > 0) { state.monsters[key] -= n; d.garrison[key] += n; refilled += n; }
  }
  const proximity = clamp((220 - distanceToCity) / 150, 0, 1.5);
  // 調査部がいると、人間の警戒が下がる
  d.threat = clamp(((d.threat || 0) * 0.7 + (proximity * 15 + killed * 0.65)*effects.heatFactor) * CompanyCore.deptEffect(state,"intel").threat, 0, 100);
  const raid = open && random() < clamp((d.threat - 12) / 110 * terrain.danger, 0, 0.8);
  const overwhelmed = visitors > 0 && level * 3 > power;
  const reason = [];
  if(effects.lossFactor<1)reason.push("ねばり強い魔物（ゾンビ・ゴースト）がいて、やられる魔物が減った");
  if(losses&&keeper.loss<1)reason.push("魔物管理部のおかげで、やられる魔物が減った");
  if(losses&&keeper.loss>1)reason.push("魔物管理部のきびしい訓練で魔物は強いが、やられる魔物がふえた");
  if(refilled)reason.push(`魔物管理部のおかげで、やられた魔物を手持ちから${refilled}匹うめた`);
  else if(losses&&keeper.refill>0)reason.push("魔物管理部が魔物をうめようとしたが、手持ちの魔物がいなかった");
  if(effects.heatFactor<1)reason.push("目くらましの魔物（コウモリ・ゴースト）がいて、街に目をつけられにくくなった");
  if (raid || overwhelmed) {
    boss.injury = d.retreat === "safe" ? 1 : 2;
    const riskLoss = Math.min(totalGarrison(d), Math.ceil(totalGarrison(d) * (d.retreat === "safe" ? 0.15 : 0.4)));
    let left = riskLoss;
    for (const [key, count] of Object.entries(d.garrison || {})) {
      const lost = Math.min(left, count); d.garrison[key] -= lost; consumedCost += lost * monsterCost(key); left -= lost;
    }
    reason.push(raid ? "人間の討伐隊がせめてきて、ボスがけがをした" : "冒険者が強すぎて、ボスがけがをした");
    if (d.retreat === "safe") {
      const stolen = Math.ceil(CompanyCore.chestGoods(d) / 2), stolenItems = CompanyCore.takeFromChest(d, stolen);
      stolenCost = CompanyCore.chestCost(stolenItems); loot += stolen;
      d.integrity = Math.max(0, d.integrity - 1);
      reason.push(`早めに逃げてボスを守った。でも宝を${stolen}個とられ、建物が少しこわれた`);
    } else reason.push("最後まで戦って、宝と建物を守った");
  }
  // 冒険者にボスを倒されると、ボスはけがをして、しばらくダンジョンを使えない
  // 開店して3か月（BOSS_GRACE_MONTHS）は、ボスがなんとか持ちこたえる（始めたばかりで休業して詰まないように）
  const bossDown = sim.bossDown && (d.operatingMonths || 0) >= BOSS_GRACE_MONTHS;
  if (bossDown) { boss.injury = Math.max(boss.injury, BOSS_DOWN_MONTHS); reason.push(`冒険者がボスを倒した！ ボスがけがをして、${BOSS_DOWN_MONTHS}か月お休み`); }
  else if (sim.bossDown) reason.push("強い冒険者にボスが倒されかけた！ 開店したばかりなので、なんとか持ちこたえた");
  if (injured) { boss.absence++; if (boss.absence >= 2) d.integrity = Math.max(0, d.integrity - 1); }
  else boss.absence = 0;
  if(!hasBoss){d.bosslessMonths=(d.bosslessMonths||0)+1;if(d.bosslessMonths>=2)d.integrity=Math.max(0,d.integrity-1);}else d.bosslessMonths=0;
  // ボスは倒した冒険者の数で育つ。ただし主人公の魔力で決まるLvの上限までで止まる
  if (open && boss.level < CompanyCore.levelCap(state.lord.power)) { boss.xp += killed; if (boss.xp >= boss.level * 12) { boss.xp -= boss.level * 12; boss.level++; } }
  if (visitors > 0) d.operatingMonths = (d.operatingMonths || 0) + 1;
  const logistics = Math.ceil(Math.max(0, distanceToCity - 220) / 100);
  const baseUpkeep=2+d.size*2+logistics;
  const upkeep = d.integrity > 0 ? Math.ceil(baseUpkeep*CompanyCore.managerUpkeep(state,d)*CompanyCore.deptEffect(state,"finance").upkeep)+CompanyCore.salary(state,d) : 0;
  const paid = Math.min(state.maka, upkeep);
  state.maka -= paid; state.debt += upkeep - paid;
  let revenue = 0;
  // Stronger adventurers leave silver, gold and rainbow souls more often.
  for (let i = 0; i < killed; i++) {
    const id = CompanyCore.rollSoul(level, random);
    const lot = state.soulLots.find((s) => s.id === id);
    lot.count++; revenue += CompanyCore.soulType(lot.id).base;
  }
  revenue = Math.round(revenue);
  const drops = open ? Math.round(CompanyCore.escapeDrop(escaped, level) * CompanyCore.deptEffect(state, "finance").drops) : 0;
  if (drops) receiveCash(drops);
  const mood = DungeonSim.mood(sim.counts), satisfied = visitors ? mood.score : 0;
  // いい宝を持ち帰った人が自慢して、評判と認知度が上がる
  const fame = CompanyCore.chestFame(taken), fameRating = Math.min(0.3, fame * 0.03);
  // 倒しすぎで人気が下がるときは、宣伝部の広報が下がり方をへらす（半分まで）
  const rawChange = CompanyCore.ratingChange(satisfied), guard = mood.cause === "defeated" ? CompanyCore.deptEffect(state, "pr").guard : 0, change = CompanyCore.guardedRatingChange(rawChange, guard);
  if (visitors) d.rating = clamp(d.rating + change + fameRating, 1, 5);
  CompanyCore.updateAwareness(d, visitors, escaped, satisfied);
  if (fame) d.awareness = Math.min(100, d.awareness + Math.min(12, fame));
  if (visitors) reason.unshift(`満足度${satisfied}（${mood.label}）`);
  if (!rooms.ok) reason.push(`ダンジョンの中の道がつながっていないので、お休み（${rooms.problem}）`);
  if (visitors && sim.counts.stressed / Math.max(1, escaped) > 0.3) reason.push("せまい・くらい道でストレスがたまり、とちゅうで帰る人が多かった");
  if (visitors && sim.counts.bored / Math.max(1, escaped) > 0.35) reason.push(CompanyCore.chestLure(d) < 9 && sim.treasureTaken ? "宝箱の中身が地味で、ものたりなくて帰る人が多かった" : "見る所が少なく、ものたりなくて帰る人が多かった");
  if (fame) reason.push(`${CompanyCore.chestText(taken)}を持ち帰った冒険者が自慢して、評判が上がった`);
  if (sim.mimicsBeaten + sim.mimicFalls) reason.push(`ミミックが${sim.mimicsBeaten + sim.mimicFalls}回おそいかかった${sim.mimicFalls ? `（${sim.mimicFalls}人が魂に）` : ""}`);
  if (!d.opened) reason.push("まだ公開していないので、冒険者は来ません。準備ができたら「公開する」を押そう");
  if (!garrison) reason.push("魔物がいないので、お休み");
  if (!hasBoss) reason.push("ボスが不在で休業。社員名簿から任命しよう");
  if (!near) reason.push("街から陸の道がつながらず、冒険者が来られません");
  if (!CompanyCore.chestGoods(d)) reason.push("宝箱がからっぽ。宝を入れよう");
  if (injured) reason.push("ボスがけがを治していて、お休み");
  if (distanceToCity > 380) reason.push("街から遠いので、客が少なく、運ぶお金も多くかかる");
  if (visitors && mood.cause === "defeated" && rawChange < 0) reason.push(guard ? `倒しすぎて人気が下がった。宣伝部の広報のおかげで、下がり方が${Math.round(guard * 100)}%へった` : "倒しすぎて、人気が下がりました");
  if (state.debt) reason.push("あと払いが残っている");
  if (!d.integrity) reason.push("建物がこわれた。修理しよう");
  const treasureCost = CompanyCore.chestCost(taken) + stolenCost + mimicCost;
  const cost = consumedCost + treasureCost + upkeep;
  d.last = { visitors, escaped, souls: killed, avgLevel: level, revenue, drops, cost, profit: revenue + drops - cost,
    margin: revenue + drops ? Math.round((revenue + drops - cost) / (revenue + drops) * 100) : 0, upkeep, monsterCost: consumedCost, treasureCost, monsterLoss: garrison - totalGarrison(d),
    treasureLoss: loot, treasureTaken, taken, mimics: sim.mimicsBeaten + sim.mimicFalls, fame, raidLoss: raid ? 1 : 0, bossReached: sim.bossReached, bossDown: bossDown ? 1 : 0, satisfaction: satisfied, ...outcomeCounts(sim.counts), awareness: d.awareness, refilled, reason: reason.join(" / ") || "冒険者と魔物の強さがちょうどいい" };
  d.lastWalk = DungeonSim.sample(sim);
  const report={name:d.name,...d.last};
  recordExperience(d,report);
  return report;
}

function advanceMonth() {
  prepareCompany();
  if (state.outcome) return;
  if (state.settlement) { state.marketOpen = false; state.reportOpen = true; render(); return; }
  if (openStoryEvent()) return;
  const random = mulberry32(state.seed + state.turn * 7919);
  const booksBefore = CompanyCore.bookSnap(state, monsterCost), soulsBefore = CompanyCore.balanceSheet(state, monsterCost).souls;
  state.monthReport = state.dungeons.map((d) => operatingMonth(d, random));
  // 部の担当の月給（会社全体の費用）と、宣伝部の毎月の宣伝（公開中のダンジョンの認知度が上がる）
  const craftPay = CompanyCore.deptWage(state), prAuto = CompanyCore.deptEffect(state, "pr").auto;
  if (prAuto) state.dungeons.forEach((d) => { if (d.opened) d.awareness = Math.min(100, (d.awareness ?? 70) + prAuto); });
  const hunts = CompanyCore.roleSynergy(state);
  if (hunts.length) { state.dungeons.forEach((d) => { if (hunts.includes(d.id)) d.awareness = Math.min(100, (d.awareness ?? 70) + CompanyCore.ROLE_SYNERGY); }); addLog(`やさしい店で腕を上げた冒険者が、狩り場をめざしている（狩り場の認知度＋${CompanyCore.ROLE_SYNERGY}）。`); }
  if (craftPay) { const paid = Math.min(state.maka, craftPay); state.maka -= paid; state.debt += craftPay - paid; state.cumulativeProfit -= craftPay; }
  const activeBossIds=new Set(state.dungeons.map(d=>d.bossId));
  state.people.forEach(p=>{if(!activeBossIds.has(p.id)&&p.injury>0)p.injury--;});
  if(state.monthReport.reduce((n,d)=>n+d.profit,0)>0)state.stats.profitableMonths++;
  state.monthEffect=null;
  state.cumulativeProfit += state.monthReport.reduce((n, d) => n + d.profit, 0);
  state.mines.forEach((mine) => { state.material += mine.yield; mine.total += mine.yield; });
  bookMonth(booksBefore, soulsBefore, craftPay);
  state.tutorial.operated ||= state.monthReport.some((d) => d.visitors > 0);
  syncSouls();
  const completed = state.turn;
  state.turn++;
  state.settlement = {month:completed};
  state.marketOpen = false;
  state.reportOpen = true;
  state.selected = null;
  playSound("bell");
  addLog(`${completed}か月目のけっか：もうけ${state.monthReport.reduce((n, d) => n + d.profit, 0) - craftPay}。${craftPay ? `（部の担当の月給${craftPay}魔貨をふくむ）` : ""}`);
  render(); persistCompany();
}

// 魂の両替所は、両替商が来てから（はじめて魂を手に入れた月末）使える
// 常連の冒険者：その月に来た人の中で、いちばん強い人（足取りの記録から）。どう帰ったかを一言で
const REGULAR_FATE = { satisfied: "満足して帰った。「また来るよ」", pinch: "ぎりぎりで逃げ帰った。「スリル満点だったな」", stressed: "へとへとで帰った。「次はもっと明るくしてくれ」", bored: "ものたりなそうに帰った。「もう少し見どころがほしいな」", defeated: "……今月は、帰ってこなかった" };
function regularHTML(d, report) {
  if (!d || !report.visitors || !Array.isArray(d.lastWalk) || !d.lastWalk.length) return "";
  const r = d.lastWalk.reduce((a, b) => (b.level > a.level ? b : a));
  return `<p class="regularNote">常連の冒険者（${DungeonSim.TYPES[r.type].name}・Lv${r.level}）は、${REGULAR_FATE[r.outcome] || "帰っていった"}</p>`;
}
// 下のコマンドは、使うときが来てから1つずつふやす（はじめは 建設・素材のお店・目標・記録）
function commandsShown() { return { people: state.dungeons.length > 0, facilities: state.dungeons.some((d) => d.opened), research: state.tutorial.traded }; }
// ライバル（ゾルガ）は、物語でミルカが知らせてから画面に出す
function rivalKnown() { return state.talksSeen.includes("rivalAppear"); }
function rivalNoteHTML(d) {
  if (!rivalKnown()) return "";
  const lair = CompanyCore.rivalLair(state, d);
  if (!lair) return "";
  const r = CompanyCore.rival(state), f = CompanyCore.rivalFactor(state, d);
  const how = f > 1 ? `こちらの満足度（${d.last.satisfaction}）が上。冒険者がこちらに流れてくる（来る人×${f}）` : f === CompanyCore.RIVAL.fresh ? `まだ評判がない。冒険者をとられている（来る人×${f}）` : `ゾルガの評判（満足度${r.mood}）に負けて、冒険者をとられている（来る人×${f}）`;
  return `<p class="rivalNote ${f > 1 ? "win" : "lose"}">${uiIcon("rival")}<span><b>${lair.city}のそばに、${r.name}のねぐら</b>${how}</span></p>`;
}
function marketReady() { return state.talksSeen.includes("merchant"); }
function sellSouls() { if (!marketReady()) return; prepareCompany(); state.resourcesOpen = false; state.marketOpen = true; state.selected = null; render(); }

// 案内用の素材の目安（小さい1層のダンジョン／工場を、高めの地形で建てた場合）
const STORE_MATERIAL_GUIDE = Math.round((48 + 26 + 18) * 1.15);
const MINE_MATERIAL_GUIDE = Math.round(42 * 1.1);
function nextCompanyTask() {
  if (state.outcome) return {text:state.outcome,label:"チャレンジ終了",action:"done"};
  if (state.settlement) return {text:"魂を売って支払いをたしかめよう",label:"月末の確認",action:"settlement"};
  if (state.build.armed) return {text:"地図で建てたい場所をえらぼう",label:"場所をえらぶ",action:"placing"};
  if (!state.mines.length && state.material < 32) return {text:"素材が少ないよ。お店で買うか、お助け便を使おう",label:"素材のお店",action:"resources"};
  if (!state.dungeons.length) return {text:"まずはダンジョンを作ろう",label:"建設をはじめる",action:"build"};
  for (const d of state.dungeons) {
    if(!cityAccess(d.x,d.y))return{text:`${d.name}には街からの道がありません。移転か解体で立て直そう`,label:"場所を変える",action:"facilities",id:d.id};
    if(!d.bossId)return{text:`${d.name}にボスを任命しよう`,label:"社員名簿へ",action:"people",id:d.id};
    const rooms = CompanyCore.roomStats(d);
    if (!rooms.ok) return {text:`${d.name}の中：${rooms.problem}`,label:"中を作る",action:"rooms",id:d.id};
    if (!d.integrity) return {text:`${d.name}がこわれているよ`,label:state.material < 20 ? "素材のお店" : "修理する",action:state.material < 20 ? "resources" : "dungeon",id:d.id,focus:"boss"};
    if (!totalGarrison(d)) {
      if (!totalMonsterStock() && state.maka < 2 && state.soulValue && marketReady()) return {text:"魂を売って魔物を買うお金を作ろう",label:"魂を売る",action:"market"};
      return {text:`${d.name}に魔物を置こう`,label:"魔物を置く",action:"dungeon",id:d.id,focus:"monsters"};
    }
    if (CompanyCore.chestGoods(d) && !d.opened) return {text:`${d.name}の準備ができた！ 公開すると冒険者が来るよ`,label:"公開する",action:"open",id:d.id};
    if (!CompanyCore.chestGoods(d)) return {text:`${d.name}の宝箱がからっぽだよ`,label:state.material < 4 ? "素材のお店" : "宝を入れる",action:state.material < 4 ? "resources" : "dungeon",id:d.id,focus:"treasure"};
  }
  if (state.soulValue && marketReady() && (!state.tutorial.traded || state.debt)) return {text:"魂を売ってお金にしよう",label:"魂を売る",action:"market"};
  const firstOpen = state.dungeons.find(d => d.operatingMonths > 0);
  if (firstOpen && !state.tutorial.rooms) return {text:`${firstOpen.name}の中を作ってみよう。「掘る」で道と部屋を作り、冒険者の流れを作ろう`,label:"中を作る",action:"rooms",id:firstOpen.id};
  const goal = CompanyCore.goals(state), nextStore = state.dungeons.length + 1;
  const wantsStore = state.tutorial.operated && state.dungeons.length < goal.config.stores;
  if (wantsStore && state.material >= STORE_MATERIAL_GUIDE) return {text:`目標は${goal.config.stores}店舗。${nextStore}店舗目を建てよう`,label:"建設をはじめる",action:"build"};
  if (wantsStore && !state.mines.length) return state.material >= MINE_MATERIAL_GUIDE
    ? {text:`${nextStore}店舗目には素材が約${STORE_MATERIAL_GUIDE}いるよ。先に素材を掘る工場を建てよう`,label:"工場を建てる",action:"buildMine"}
    : {text:`${nextStore}店舗目の前に、工場を建てる素材（約${MINE_MATERIAL_GUIDE}）をお店で買おう`,label:"素材のお店",action:"resources"};
  const goalRank = CompanyCore.scenario(state).rank, nextRank = CompanyCore.ranks[state.lord.rank + 1];
  const followerGap = nextRank && state.lord.rank < goalRank && state.lord.power >= nextRank.power ? nextRank.followers - CompanyCore.followers(state) : 0;
  if (followerGap > 0) {
    const idle = state.people.some(p => !CompanyCore.assignment(state, p.id));
    const roomy = state.dungeons.find(d => dungeonCapacity(d) > totalGarrison(d));
    const text = `魔力は足りているよ。「${nextRank.name}」まで配下があと${followerGap}。配下は、配置した魔物と、店に任命した社員（1人10）です`;
    if (idle) return {text,label:"社員名簿へ",action:"people"};
    if (roomy) return {text,label:"魔物を置く",action:"dungeon",id:roomy.id,focus:"monsters"};
  }
  if (nextRank && state.lord.rank < goalRank && state.lord.power < nextRank.power && state.soulLots.some(l => l.count > 0) && marketReady() && state.maka >= 20) return {text:`魂を取り込んで魔力を${nextRank.power}にすると「${nextRank.name}」に近づくよ`,label:"魂を取り込む",action:"market"};
  const quiet = state.dungeons.find(d => d.awareness < 40 && d.rumorMonth !== state.turn && state.maka >= CompanyCore.rumor.cost + 10);
  if (quiet && deptOpen("pr")) return {text:`${quiet.name}はまだ知られていないよ。宣伝部で噂を流して客を呼ぼう`,label:"宣伝部へ",action:"pr"};
  const resting = state.dungeons.find(d=>d.bossState.injury);
  if(resting)return {text:`${resting.name}のボスはあと${resting.bossState.injury}か月お休み。月を進めて回復を待とう`,label:"１か月休む",action:"month"};
  if (wantsStore) return {text:`${nextStore}店舗目の素材をためよう（いま${state.material}／目安${STORE_MATERIAL_GUIDE}）。工場が毎月掘ってくれます`,label:"１か月進める",action:"month"};
  return {text:"準備OK！ １か月進めて冒険者を待とう",label:"１か月進める",action:"month"};
}

// 地図の上の小窓（建設・研究・記録）を1つだけ開く。null で全部閉じる
function openDrawer(name) {
  if (typeof document === "undefined") return;
  document.querySelectorAll("[data-drawer-panel]").forEach(panel => { panel.hidden = panel.dataset.drawerPanel !== name; });
  document.querySelectorAll("[data-drawer]").forEach(button => { const open = button.dataset.drawer === name; button.classList.toggle("active", open); button.setAttribute("aria-expanded", String(open)); });
}
function toggleDrawer(name) {
  const panel = document.querySelector(`[data-drawer-panel="${name}"]`);
  openDrawer(panel && !panel.hidden ? null : name);
}

function setButtonLabel(button, text) {
  const label = button.querySelector(".label");
  if (label) label.textContent = text; else button.textContent = text;
}

function renderManagement() {
  if (typeof renderRoomsEditor === "function") renderRoomsEditor();
  prepareCompany();
  const goal=CompanyCore.goals(state);
  const chip=(icon,label,value,done)=>`<span class="goalChip${done?" done":""}">${uiIcon(icon)}<small>${label}</small><b>${value}</b></span>`;
  document.getElementById("scenarioProgress").innerHTML = `<b class="goalName">${uiIcon("target")}${state.outcome ? "チャレンジ終了" : goal.config.name}</b>`
    + chip("shop","営業した店",`${goal.stores}/${goal.config.stores}`,goal.stores>=goal.config.stores)
    + chip("coin","もうけ",`${goal.profit}/${goal.config.profit}`,goal.profit>=goal.config.profit)
    + chip("crown","称号",CompanyCore.ranks[goal.config.rank].name,goal.rank)
    + (rivalKnown()?(r=>chip("rival","ライバル",`${r.name}・${r.rankName}`,state.lord.rank>r.rank))(CompanyCore.rival(state)):"")
    + chip("debt","あと払い",`${state.debt}`,state.debt===0)
    + chip("hourglass","期限",`${goal.config.months}か月目`,false);
  const task = nextCompanyTask();
  document.getElementById("nextTask").textContent = task.text;
  document.getElementById("guideAction").textContent = task.label;
  document.getElementById("guideAction").disabled = ["done","placing"].includes(task.action);
  els.nextMonthBtn.disabled = Boolean(state.outcome);
  setButtonLabel(els.nextMonthBtn, state.settlement ? "月末の確認" : "１か月進める");
  if (state.build.armed) openDrawer("build");
  document.querySelector('[data-drawer-panel="build"]')?.classList.toggle("armed", Boolean(state.build.armed));
  document.getElementById("cancelBuild").hidden = !state.build.armed;
  els.startBuildBtn.disabled = Boolean(state.outcome || state.settlement);
  els.detailBody.querySelectorAll("[data-manage]").forEach(button => { if(state.outcome||state.settlement)button.disabled=true; });
  els.buildTypeMine.disabled = !state.tutorial.operated || Boolean(state.outcome);
  if (els.buildTypeMine.disabled && state.build.type === "mine") state.build.type = "dungeon";
  els.researchPanel.querySelectorAll("button").forEach((button) => { if (!state.tutorial.traded || state.outcome || state.settlement) button.disabled = true; });
  const researchLock = document.getElementById("researchLock");
  if (researchLock) { researchLock.hidden = Boolean(state.tutorial.traded && !state.settlement); researchLock.textContent = state.settlement ? "月末の確認を終えると研究できます。" : "魂を一度売ると、研究できるようになります。"; }
  document.getElementById("sellSoulsBtn").hidden = !marketReady();
  const shown = commandsShown();
  document.getElementById("companyAdminBtn").hidden = !shown.people;
  document.getElementById("facilitiesBtn").hidden = !shown.facilities;
  document.querySelector('[data-drawer="research"]').hidden = !shown.research;
  const modal = document.getElementById("companyModal");
  modal.hidden = !state.marketOpen && !state.reportOpen && !state.resourcesOpen;
  document.getElementById("companyModalTitle").textContent = state.resourcesOpen ? "素材のお店・お助け便" : state.marketOpen ? `魂の両替所 / ${soulMonth()}か月目のレート` : `${state.turn - 1}か月目のけっか`;
  const body = document.getElementById("companyModalBody");
  if (state.resourcesOpen) {
    body.innerHTML = `<p>素材１個＝１魔貨 / お金 ${state.maka}魔貨 / 素材 ${state.material}個</p><label>買う数 <input id="materialQuantity" type="number" min="1" max="999" value="20"></label><button data-company="materials" ${state.settlement || state.outcome ? "disabled" : ""}>素材を買う</button><p>素材が32個未満で、工場がまだないときは、１回だけお助け便を頼めます。</p><button data-company="rescue" ${state.rescueUsed || state.mines.length || state.material >= 32 || state.settlement || state.outcome ? "disabled" : ""}>お助け便：素材50個・スライム５匹</button>${state.soulValue ? '<button data-company="market">魂を売ってお金にする</button>' : ""}`;
  } else if (state.marketOpen) {
    const shortage=Math.max(0,state.debt-state.maka);
    body.innerHTML = soulRateBoardHTML() + `<p>手元 ${state.maka}魔貨 / あと払い ${state.debt}魔貨 / 支払いの不足 ${shortage}魔貨</p><button data-company="planShortfall" ${!shortage||!state.soulValue||state.outcome?"disabled":""}>不足分の売却数を入れる</button>` +
      (state.soulLots.filter((l) => l.count > 0).map((lot) => `<div class="marketRow"><span>${lot.quality}の魂 ×${lot.count}</span><input aria-label="売却数量" id="sell-${lot.id}" data-sale-lot="${lot.id}" type="number" min="0" max="${lot.count}" value="${Math.min(lot.count,state.saleDraft[lot.id]??1)}"><span class="soulActions"><button data-sell-lot="${lot.id}">売る</button><button class="absorbButton" data-absorb-lot="${lot.id}">取り込む</button></span></div>`).join("") || "<p>魂はまだありません。</p>") + '<p id="saleSelectionSummary" aria-live="polite"></p><button data-company="sellSelected">選んだ分を売る</button>';
    updateSalePreview();
  } else body.innerHTML = monthMemoHTML() + (state.monthReport.map((d, i) => `<section class="reportEntry"><h3>${d.name}</h3><div class="resultFlow"><span>来た人 <b>${d.visitors}人</b></span><span>倒した人 <b>${d.souls}人</b></span><span>帰った人 <b>${d.escaped}人</b></span></div>${regularHTML(state.dungeons[i], d)}<div class="moneyResult ${d.profit < 0 ? "loss" : "gain"}"><span>今月のもうけ</span><strong>${d.profit > 0 ? "+" : ""}${d.profit}</strong></div>${d.visitors?`<p class="satisfactionLine">満足度 <b>${d.satisfaction ?? "―"}</b>（${DungeonSim.mood(lastCounts(d)).label}） ／ 認知度 ${d.awareness ?? "―"}</p>${outcomeBarHTML(lastCounts(d))}`:""}<p>魔物が${d.monsterLoss}匹減り、宝が${d.treasureLoss}個持ち帰られました${d.taken && d.treasureTaken ? `（${CompanyCore.chestText(d.taken)}）` : ""}。${d.drops ? `帰った人の落とし物で <b>+${d.drops}魔貨</b>。` : ""}</p>${lossAdviceHTML(d)}<p>${d.reason}</p><details><summary>くわしい数字</summary><p>魂のねうち ${d.revenue} ＋ 落とし物 ${d.drops ?? 0} − かかった費用 ${d.cost} = もうけ ${d.profit}（売上のうち、もうけの割合 ${d.margin}%）</p><p>費用のうちわけ：魔物の買い直し ${d.monsterCost ?? "―"} ／ 持ち帰られた宝 ${d.treasureCost ?? "―"} ／ 維持費・給料 ${d.upkeep ?? "―"}</p><p>冒険者の平均 Lv${d.avgLevel}</p></details></section>`).join("") || "<p>営業したダンジョンはありません。</p>");
  if (state.settlement) {
    const shortage=Math.max(0,state.debt-state.maka);
    body.innerHTML += `<div class="settlementActions"><p>あと払い ${state.debt}魔貨 − 手持ちからの支払い ${Math.min(state.maka,state.debt)}魔貨 = 残り ${shortage}魔貨</p><p>${shortage ? (marketReady() ? "魂を売ると、残りの支払いを減らせます。" : "落とし物のお金で、少しずつ返していこう。") : "支払いの準備OK。この月を終えられます。"}</p>${marketReady() ? `<button data-company="${state.marketOpen ? "report" : "market"}">${state.marketOpen ? "けっかにもどる" : "魂を売る"}</button>` : ""}<button data-company="finish">${shortage ? "支払いを確認して月末を終える" : "月末を終える"}</button>${shortage&&marketReady()&&unsoldSoulCash()>0?'<button class="autoSettle" data-company="autoSettle">おまかせ：足りない分だけ魂を売って月末を終える</button>':""}</div>`;
  }
  if(state.reportOpen&&!state.resourcesOpen&&!state.marketOpen) {
    body.innerHTML=cashReportHTML()+(marketReady()?soulNewsHTML():"")+body.innerHTML;
    body.querySelectorAll(".moneyResult span").forEach(label=>{if(label.textContent==="今月のもうけ")label.textContent="営業のもうけ（ねうち）";});
    body.querySelectorAll(".reportEntry").forEach((entry,index)=>{
      const button=document.createElement("button");button.dataset.replay=String(index);button.className="patrolButton";button.textContent="この月の巡回を見る（冒険者と魔物の戦い）";entry.prepend(button);
    });
  }
  document.getElementById("scoreCompany").hidden=!state.outcome;
  renderExperience();
  renderCompanyAdmin();
}

const originalRender = render;
render = function () { prepareCompany(); if(typeof document==="undefined")return;originalRender(); renderManagement(); persistCompany(); renderTalk(); renderBooks(); renderWorkshop(); renderDepts(); };
const originalBuildAt = buildAt;
buildAt = function (p) {
  prepareCompany();
  if (state.outcome || state.settlement || !state.build.armed) return;
  if(state.build.relocateId){
    const d=state.dungeons.find(d=>d.id===state.build.relocateId);
    if(!d||!p||!isLand(p)){addLog("移転先は陸地をえらぼう。");return;}
    const blocked=[...state.dungeons,...state.mines,...state.map.cities].some(f=>f.id!==d.id&&distance(f,p)<55);
    const result=CompanyCore.relocate(state,d.id,{...p,terrain:terrainAt(p.x,p.y),reachable:Boolean(cityAccess(p.x,p.y)),blocked});
    addLog(result.message);if(result.ok){state.build.armed=false;state.build.relocateId=null;state.selected={type:"dungeon",id:d.id};openDrawer(null);}return;
  }
  // 廃墟を使うときは、えらんだ廃墟の場所に建てる
  if(state.build.type==="dungeon"&&state.build.kind==="ruin"&&!CompanyCore.firstBuild(state)){const ruin=ruinNear(p);if(!ruin){addLog("廃墟を使うときは、地図の灰色の建物（廃墟）をえらぼう。");return;}p={x:ruin.x,y:ruin.y};}
  if(p&&isLand(p)&&state.build.type==="dungeon"&&!cityAccess(p.x,p.y)){addLog("街からの道が見つかりません。別の陸地をえらぼう。");return;}
  if (p && [...state.dungeons, ...state.mines, ...state.map.cities].some((f) => distance(p, f) < 55)) { addLog("施設や街から55以上離してください。"); return; }
  const before = state.dungeons.length, minesBefore = state.mines.length;
  originalBuildAt(p);
  prepareCompany();
  if (state.dungeons.length > before) state.tutorial.built = true;
  if (state.dungeons.length > before || state.mines.length > minesBefore) openDrawer(null);
};

// ── 決算の記帳 ──
// お金や持ち物が動く操作を包んで、前とあとの「純資産」と「魔貨」「あと払い」の差を、その操作の勘定に記帳する（CompanyCore.postBooks）。
// 中で別の操作を呼んでも、記帳はいちばん外がわで1回だけ。建てた・掘った分は建物のねうちに足す（投資）。こわした建物は帳簿から消す
let bookDepth = 0, booksCloseMonth = null;
function booked(account, fn, capexTarget) {
  return function (...args) {
    if (bookDepth || !state.books) return fn.apply(this, args);
    bookDepth++;
    const before = CompanyCore.bookSnap(state, monsterCost), ids = new Set([...state.dungeons, ...state.mines].map(f => f.id));
    let result;
    try { result = fn.apply(this, args); } finally { bookDepth--; }
    const alive = new Set([...state.dungeons, ...state.mines].map(f => f.id)), b = state.books;
    for (const id of Object.keys(b.buildings)) if (!alive.has(id)) delete b.buildings[id];
    const target = capexTarget && capexTarget(args, ids);
    if (target && alive.has(target)) {
      const spent = before.equity - CompanyCore.bookSnap(state, monsterCost).equity;
      if (spent) b.buildings[target] = Math.max(0, (b.buildings[target] || 0) + spent);
      if (spent > 0) b.invest += spent;
    }
    CompanyCore.postBooks(state, target ? "capex" : account, before, CompanyCore.bookSnap(state, monsterCost));
    if (booksCloseMonth) { const month = booksCloseMonth; booksCloseMonth = null; closeYear(month); }
    return result;
  };
}
// 月の営業：魂の獲得・落とし物・素材の産出・魔物の消耗・宝の持ち出し・維持費・減価償却に分けて記帳。合わない分は「その他」
function bookMonth(before, soulsBefore, craftPay = 0) {
  const b = state.books, add = (k, v) => { if (v) b.pl[k] = (b.pl[k] || 0) + v; }, sum = (k) => state.monthReport.reduce((n, r) => n + (r[k] || 0), 0);
  const lines = { soulGain: CompanyCore.balanceSheet(state, monsterCost).souls - soulsBefore, drops: sum("drops"), mine: state.mines.reduce((n, m) => n + m.yield, 0),
    monsterUse: -sum("monsterCost"), treasureUse: -sum("treasureCost"), upkeep: -sum("upkeep") - craftPay };
  const depreciation = CompanyCore.depreciate(state);   // 建物のねうちを減らし、減価償却費を記帳
  const after = CompanyCore.bookSnap(state, monsterCost);
  for (const [k, v] of Object.entries(lines)) add(k, v);
  const known = Object.values(lines).reduce((n, v) => n + v, 0);
  add("other", Math.round((after.equity - before.equity - known + depreciation) * 100) / 100);
  const cash = after.cash - before.cash, debt = after.debt - before.debt, drops = lines.drops;
  if (drops) b.cf.drops = (b.cf.drops || 0) + drops;
  if (cash - debt - drops) b.cf.upkeep = (b.cf.upkeep || 0) + cash - debt - drops;
  if (debt) b.cf.borrow = (b.cf.borrow || 0) + debt;
}
// 記帳する操作（中で呼ばれるものは、外がわの勘定にまとめて入る）
const roomsTarget = (args) => args[1];
const newFacility = (args, ids) => [...state.dungeons, ...state.mines].find(f => !ids.has(f.id))?.id;
tradeSoul = booked("fx", tradeSoul);
autoSettle = booked("fx", autoSettle);
finishSettlement = booked("settle", finishSettlement);
buyMaterials = booked("materialBuy", buyMaterials);
requestRescue = booked("gift", requestRescue);
buyMonsters = booked("monsterBuy", buyMonsters);
researchMonsters = booked("research", researchMonsters);
resolveStoryEvent = booked("event", resolveStoryEvent);
deployMonsters = booked("deploy", deployMonsters);
buildAt = booked("move", buildAt, newFacility);
for (const [name, account] of [["hire","hire"],["train","train"],["spreadRumor","ad"],["surveyTown","ad"],["demolish","disposal"],["absorbSouls","absorb"],["fillChest","chest"],["relocate","move"],["forgePart","research"],["takeExam","train"]]) CompanyCore[name] = booked(account, CompanyCore[name]);
for (const name of ["placeRoom","templateRooms","undoRooms","resetRooms","widenEntrance","expand"]) CompanyCore[name] = booked("capex", CompanyCore[name], roomsTarget);
function repairDungeon(d) {
  if (!d || d.integrity >= 3 || state.material < 20) return false;
  state.material -= 20; d.integrity = 3; addLog("施設を修復しました。"); return true;
}
repairDungeon = booked("repair", repairDungeon);

if(typeof document!=="undefined") {
// 画面の骨組み（上の状態・下のコマンド・地図の上の小窓）は index.html にある。ここではつなぐだけ
applyIcons();
document.querySelectorAll("[data-drawer]").forEach(button=>button.addEventListener("click",()=>toggleDrawer(button.dataset.drawer)));
document.getElementById("openBooksBtn")?.addEventListener("click",()=>{prepareCompany();openBooks();});
document.getElementById("deptsBtn")?.addEventListener("click",()=>{prepareCompany();openDepts();});
document.querySelectorAll("[data-drawer-close]").forEach(button=>button.addEventListener("click",()=>{
  if(button.closest('[data-drawer-panel="build"]')&&state.build.armed){state.build.armed=false;state.build.relocateId=null;render();}
  openDrawer(null);
}));
const systemMenuBtn=document.getElementById("systemMenuBtn"),systemMenuList=document.getElementById("systemMenuList");
function setSystemMenu(open){systemMenuList.hidden=!open;systemMenuBtn.setAttribute("aria-expanded",String(open));}
systemMenuBtn.addEventListener("click",e=>{e.stopPropagation();setSystemMenu(systemMenuList.hidden);});
systemMenuList.addEventListener("click",()=>setSystemMenu(false));
document.addEventListener("click",e=>{if(!systemMenuList.hidden&&!e.target.closest(".systemMenu"))setSystemMenu(false);});
document.addEventListener("keydown",e=>{if(e.key==="Escape")setSystemMenu(false);});
document.getElementById("facilitiesBtn").onclick=()=>openCompanyAdmin("facilities");
document.getElementById("goalsBtn").onclick=()=>openCompanyAdmin("goals");
document.getElementById("guideAction").onclick = () => {
  const task = nextCompanyTask();
  // 建設は小窓をひらいて、① 作り方 → ② 大きさ → ③ 場所 の順にえらんでもらう
  if (task.action === "build") { state.build.type = "dungeon"; openDrawer("build"); render(); }
  if (task.action === "buildMine") { state.build.type = "mine"; openDrawer("build"); render(); }
  if (["month","settlement"].includes(task.action)) advanceMonth();
  if (task.action === "market") { state.resourcesOpen = false; sellSouls(); }
  if (task.action === "resources") document.getElementById("resourceShop").click();
  if(["people","facilities"].includes(task.action))openCompanyAdmin(task.action);
  if (task.action === "open") { const d = state.dungeons.find((x) => x.id === task.id); state.selected = {type:"dungeon",id:task.id}; openDungeon(d); render(); persistCompany(); }
  if (task.action === "dungeon") { state.selected = {type:"dungeon",id:task.id}; render(); if(task.focus)focusPreparation(task.focus); }
  if (task.action === "pr") { openDepts("pr"); return; }
  if (task.action === "rooms") { state.selected = {type:"dungeon",id:task.id}; openRoomsEditor(task.id); }
};
document.getElementById("resourceShop").onclick = () => { state.resourcesOpen = true; state.marketOpen = false; state.reportOpen = false; render(); };
document.getElementById("scoreCompany").onclick=()=>{state.scoreOpen=true;render();};
document.getElementById("companyAdminBtn").onclick=()=>openCompanyAdmin();
const soundToggle=document.getElementById("soundToggle");
const showSound=()=>{const on=soundEnabled();setButtonLabel(soundToggle,on?"音 ON":"音 OFF");soundToggle.dataset.icon=on?"sound":"mute";applyIcons(soundToggle.parentElement);soundToggle.setAttribute("aria-pressed",String(on));};
soundToggle.onclick=()=>{setSoundEnabled(!soundEnabled());showSound();playSound("coin");if(soundEnabled())startBgm();else stopBgm();};
showSound();
const feedback = document.createElement("div");
feedback.id = "actionFeedback"; feedback.className = "actionFeedback"; feedback.setAttribute("role", "status"); feedback.hidden = true;
document.body.appendChild(feedback);
let feedbackTimer;
const originalAddLog = addLog;
addLog = function (text) { originalAddLog(text); feedback.textContent = text; feedback.hidden = false; clearTimeout(feedbackTimer); feedbackTimer = setTimeout(() => { feedback.hidden = true; }, 4500); };
function rememberPreparation(event) {
  if (["monsterChoice", "monsterQuantity", "treasureChoice", "treasureQuantity"].includes(event.target.id)) {
    const d = findSelected();
    if (d) { d.orderDraft ||= {}; d.orderDraft[event.target.id] = event.target.value; }
  }
  updatePreparationPreview();
}
els.detailBody.addEventListener("input", rememberPreparation);
els.detailBody.addEventListener("change", rememberPreparation);
els.detailBody.addEventListener("click", (e) => {
  const jump=e.target.closest("[data-prep-jump]");
  if(jump){focusPreparation(jump.dataset.prepJump);return;}
  const preset=e.target.closest("[data-quantity]");
  if(preset) {
    const d=findSelected(),input=document.getElementById(preset.dataset.quantity);
    if(!d||!input)return;
    let amount=Number(preset.dataset.count);
    if(preset.dataset.count==="available") {
      const key=document.getElementById("monsterChoice").value;
      const treasure=CompanyCore.chestItems[document.getElementById("treasureChoice").value];
      amount=preset.dataset.quantity==="monsterQuantity"?Math.min(state.monsters[key]||0,dungeonCapacity(d)-totalGarrison(d),999):Math.min(999,Math.floor(state.material/treasure.cost));
    }
    if(amount<1){addLog(preset.dataset.quantity==="monsterQuantity"?"置ける魔物がいません。手持ちの数と空き枠をたしかめよう。":"素材が足りません。素材のお店や工場で増やそう。");return;}
    input.value=String(amount);input.dispatchEvent(new Event("input",{bubbles:true}));return;
  }
  const tab = e.target.closest("[data-detail-tab]"); if (!tab) return;
  for (const name of ["prepare", "results"]) {
    const active = name === tab.dataset.detailTab;
    document.getElementById(`panel-${name}`).hidden = !active;
    document.getElementById(`tab-${name}`).setAttribute("aria-selected", String(active));
  }
});
const modal = document.createElement("div");
modal.id = "companyModal"; modal.className = "companyModal"; modal.hidden = true;
modal.innerHTML = '<section class="companyDialog"><header><b id="companyModalTitle"></b><button id="closeCompanyModal" aria-label="閉じる">×</button></header><div id="companyModalBody"></div></section>';
document.body.appendChild(modal);
function closeCompanyModal() { state.resourcesOpen = false; state.marketOpen = false; state.reportOpen = false; render(); }
document.getElementById("closeCompanyModal").onclick = closeCompanyModal;
modal.addEventListener("click", (e) => { if (e.target === modal) closeCompanyModal(); });
document.getElementById("saveCompany").onclick = () => { persistCompany(true); render(); };
document.getElementById("loadCompany").onclick = () => { if (!loadCompany(true)) addLog(savedStatus(true) === "old" ? "前の版のセーブは、この版では読めません。今の冒険はそのまま続けられます。" : "セーブを読み込めませんでした。今の冒険はそのまま続けられます。"); render(); };
document.getElementById("cancelBuild").onclick = () => { state.build.armed = false; state.build.relocateId=null;render(); };
document.addEventListener("keydown", (e) => { if (e.key === "Escape") { state.build.armed = false; state.selected = null; state.resourcesOpen = false; state.marketOpen = false; state.reportOpen = false; render(); } });
els.detailBody.addEventListener("change", (e) => { if (e.target.id === "retreatPolicy") { const d = findSelected(); if (d) d.retreat = e.target.value; persistCompany(); } });
els.detailBody.addEventListener("click", (e) => {
  if (e.target.closest("[data-patrol-last]")) { const d = findSelected(); if (d) openPatrol(`${d.name}の巡回：先月の記録`, patrolInput(d, d.last, d.lastWalk), "先月の営業の記録です。"); return; }
  if (e.target.closest("[data-patrol-forecast]")) { const d = findSelected(); if (d) openPatrol(`${d.name}の巡回：来月の予想`, patrolInput(d, forecastMonth(d)), "今の準備で営業したときの予想です（実際は運で少し変わります）。"); return; }
  const button = e.target.closest("[data-manage]");
  if (!button || state.outcome || state.settlement) return;
  const d = findSelected(); if (!d) return;
  const key = document.getElementById("monsterChoice")?.value;
  const quantity = integerInput("monsterQuantity");
  if(button.dataset.manage==="rooms"){openRoomsEditor(d.id);return;}
  if(button.dataset.manage==="roster"){openCompanyAdmin("people");return;}
  if(button.dataset.manage==="facilities"){openCompanyAdmin("facilities");return;}
  if(button.dataset.manage==="rename") {
    const name=document.getElementById("dungeonName").value.trim();
    if(!name||name.length>24||/[<>"&]/.test(name)){addLog("名前は１〜24文字で、文字と数字を使ってください。");return;}
    d.name=name;addLog(`${name}という名前にしました。`);
  }
  if (button.dataset.manage === "open") openDungeon(d);
  if (button.dataset.manage === "prDept") { openDepts("pr"); return; }
  if (button.dataset.manage === "buy") buyMonsters(key, quantity);
  if (button.dataset.manage === "deploy") deployMonsters(d, key, quantity);
  if (button.dataset.manage === "withdraw") deployMonsters(d, key, quantity, true);
  if (button.dataset.manage === "workshop") { openWorkshop(d.id); return; }
  if (button.dataset.manage === "treasure") placeTreasure(d, document.getElementById("treasureChoice")?.value, integerInput("treasureQuantity"));
  if (button.dataset.manage === "repair") repairDungeon(d);
  render(); persistCompany();
});
modal.addEventListener("click", (e) => {
  const button = e.target.closest("[data-sell-lot]"); if (!button || state.outcome || !marketReady()) return;
  const lot = state.soulLots.find((l) => l.id === button.dataset.sellLot);
  const count = lot ? Number(document.getElementById(`sell-${lot.id}`).value) : 0;
  if (!lot || !count || count > lot.count) return;
  tradeSoul(lot.id, count); render();
});
modal.addEventListener("click", (e) => {
  const button = e.target.closest("[data-absorb-lot]"); if (!button || state.outcome || !marketReady()) return;
  const count = Number(document.getElementById(`sell-${button.dataset.absorbLot}`)?.value);
  const gap = absorbPaymentGap(button.dataset.absorbLot, count);
  if (gap && !window.confirm(`取り込むと、月末の支払いが${gap}魔貨足りなくなり、あと払いが残ります（あと払いが40魔貨になると経営破綻）。それでも取り込みますか？`)) return;
  const result = CompanyCore.absorbSouls(state, button.dataset.absorbLot, count);
  addLog(result.message); if (result.ok) { syncSouls(); playSound("absorb"); } render();
});
modal.addEventListener("click", (e) => {
  const replay=e.target.closest("[data-replay]");
  if(replay){openAdventureReplay(Number(replay.dataset.replay));return;}
  const action = e.target.closest("[data-company]")?.dataset.company;
  if (!action) return;
  if (action === "market") { if (!marketReady()) return; state.resourcesOpen = false; state.marketOpen = true; }
  if (action === "report") { state.resourcesOpen = false; state.marketOpen = false; state.reportOpen = true; }
  if (action === "materials") buyMaterials(integerInput("materialQuantity"));
  if (action === "rescue") requestRescue();
  if (action === "planShortfall") {
    state.saleDraft={};
    state.soulLots.forEach(lot=>{state.saleDraft[lot.id]=0;});
    const result=shortfallSalePlan();
    result.plan.forEach(s=>{state.saleDraft[s.id]=s.count;});
    if(result.remaining)addLog(`手持ちの魂を売っても、あと${result.remaining}魔貨足りません。`);
  }
  if (action === "sellSelected") {
    const selection=saleSelection();
    if(selection.some(s=>!Number.isSafeInteger(s.count)||s.count<0))return;
    sellSelectedSouls(selection.filter(s=>s.count>0));
  }
  if (action === "finish") { finishSettlement(); return; }
  if (action === "autoSettle") { autoSettle(); render(); return; }
  render();
});
modal.addEventListener("input",e=>{
  const id=e.target.dataset.saleLot;
  if(!id)return;
  const count=Number(e.target.value);
  if(Number.isSafeInteger(count)&&count>=0)state.saleDraft[id]=count;
  updateSalePreview();
});
els.resetBtn.addEventListener("click", () => { prepareCompany(); render(); persistCompany(); });
prepareCompany(); render();
}
