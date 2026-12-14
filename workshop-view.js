// 製作部の画面：担当の魔族をえらび、宝を自作する（形・こめる魂・色）と、しかけ（ワナ・落とし穴・隠し扉）をきたえる。
// 作れる物は担当の種族（形・しかけ）とレベル（魂）で決まる（CompanyCore.craftSkill・canCraft・canForge）。
// 性能と作る処理は CompanyCore（craftItem・fillChest・forgePart）。ここは見た目と押したときだけ。
let workshopView = null; // {tab:"treasure"|"forge", shape, soul, color, target:ダンジョンid, qty, pick:担当えらび中}

const WORKSHOP_TABS = [["treasure", "宝を自作する"], ["forge", "しかけをきたえる"]];
const WORKSHOP_QTYS = [1, 3, 5];
// 製作部が使えるのは、ミルカの案内（workshop）を見たあと
function workshopReady() { return state.talksSeen.includes("workshop"); }

function workshopItem(v = workshopView) { return CompanyCore.craftItem(CompanyCore.craftId(v.shape, v.soul, v.color)); }
function treasureArtHTML(shape, soul, color, size = 64) {
  const fr = typeof PixelSprites !== "undefined" ? PixelSprites.treasure(shape, CompanyCore.craftColors[color].hex, soul) : null;
  const url = fr ? PixelSprites.dataURL(fr) : "";
  return url ? `<img class="treasureArt soul-${soul}" src="${url}" width="${size}" height="${size}" alt="">` : "";
}
function soulCount(id) { return state.soulLots.find((l) => l.id === id)?.count || 0; }
// いまの選びで何個まで作れるか（素材と魂）
function craftLimit(item) {
  const bySoul = item.soul === "none" ? 999 : soulCount(item.soul);
  return Math.min(999, Math.floor(state.material / item.material), bySoul);
}
function statBarHTML(label, value, max, base) {
  const w = Math.min(100, Math.round(value / max * 100)), b = base == null ? null : Math.min(100, Math.round(base / max * 100));
  return `<div class="craftStat"><span>${label}</span><i><em style="width:${w}%"></em>${b == null ? "" : `<s style="left:${b}%"></s>`}</i><b>${value}</b></div>`;
}

function treasureTabHTML() {
  const v = workshopView, item = workshopItem(), plain = CompanyCore.craftItem(CompanyCore.craftId(v.shape, "none", v.color));
  const d = state.dungeons.find((x) => x.id === v.target);
  const head = CompanyCore.craftHead(state), skill = CompanyCore.craftSkill(head?.race);
  const shapes = Object.entries(CompanyCore.craftShapes).map(([id, f]) => { const ok = skill.shapes.includes(id); return `<button class="craftShape ${v.shape === id ? "active" : ""} ${ok ? "" : "cannot"}" data-work="shape" data-value="${id}">${treasureArtHTML(id, "none", v.color, 48)}<b>${f.name}</b><small>${ok ? `素材${f.cost}` : "担当は作れない"}</small></button>`; }).join("");
  const souls = Object.entries(CompanyCore.craftSouls).map(([id, p]) => {
    const n = id === "none" ? null : soulCount(id), need = CompanyCore.CRAFT_SOUL_LEVELS[id], ok = head && head.level >= need;
    return `<button class="craftSoul soul-${id} ${v.soul === id ? "active" : ""} ${ok ? "" : "cannot"}" data-work="soul" data-value="${id}"><b>${p.name}</b><small>${!ok ? `担当Lv${need}から` : n == null ? "魂を使わない" : `×${p.power}　手持ち${n}`}</small></button>`;
  }).join("");
  const colors = Object.entries(CompanyCore.craftColors).map(([id, c]) => `<button class="craftColor ${v.color === id ? "active" : ""}" data-work="color" data-value="${id}" aria-label="${c.name}"><i style="background:${c.hex}"></i>${c.name.replace(/い$|色の$/, "")}</button>`).join("");
  const targets = state.dungeons.map((x) => `<button class="${v.target === x.id ? "active" : ""}" data-work="target" data-value="${x.id}">${x.name}</button>`).join("") || `<p class="hint">まだダンジョンがありません</p>`;
  const limit = craftLimit(item), qty = v.qty, blocked = Boolean(state.outcome || state.settlement);
  const need = `素材 ${item.material * qty}（手持ち${state.material}）${item.soul === "none" ? "" : `・${CompanyCore.craftSouls[item.soul].name} ${qty}個（手持ち${soulCount(item.soul)}）`}`;
  const recent = state.crafted.length ? `<div class="craftRecent"><span>前に作った宝</span>${state.crafted.map((id) => { const t = CompanyCore.craftItem(id); return `<button data-work="recent" data-value="${id}" title="${t.name}">${treasureArtHTML(t.shape, t.soul, t.color, 32)}</button>`; }).join("")}</div>` : "";
  const can = CompanyCore.canCraft(state, v.shape, v.soul);
  const why = blocked ? "月末を終えてから作ろう" : !can.ok ? (skill.shapes.includes(v.shape) ? `担当がLv${CompanyCore.CRAFT_SOUL_LEVELS[v.soul]}になると作れる` : "担当の魔族では作れない") : !d ? "入れるダンジョンをえらぼう" : limit < qty ? (item.soul !== "none" && soulCount(item.soul) < qty ? `${CompanyCore.craftSouls[item.soul].name}が足りない` : "素材が足りない") : "";
  return `<div class="craftBench">
    <div class="craftPick">
      <p class="craftLabel">１ 形</p><div class="craftShapes">${shapes}</div>
      <p class="craftLabel">２ こめる魂 <small>いい魂ほど強い宝になる（魂は1個につき1つ使う）</small></p><div class="craftSouls">${souls}</div>
      <p class="craftLabel">３ 色 <small>見た目と名前だけ</small></p><div class="craftColors">${colors}</div>
      ${recent}
    </div>
    <div class="craftPreview">
      <div class="craftShow">${treasureArtHTML(v.shape, v.soul, v.color, 80)}</div>
      <h3>${item.name}</h3><p class="craftKind">自作の宝${item.heal ? "・体力が少しもどる" : ""}</p>
      ${statBarHTML("呼ぶ力", item.lure, 60, plain.lure)}${statBarHTML("楽しさ", item.joy, 50, plain.joy)}${statBarHTML("評判", item.fame, 20, plain.fame)}
      <p class="craftHint">${can.ok ? item.hint : can.message}</p>
      <div class="craftTargets"><span>入れる宝箱</span>${targets}</div>
      <div class="craftQty">${WORKSHOP_QTYS.map((n) => `<button class="${qty === n ? "active" : ""}" data-work="qty" data-value="${n}">${n}個</button>`).join("")}</div>
      <p class="craftNeed">${need}</p>
      <button class="primary craftMake" data-work="make" ${why ? "disabled" : ""}>${why || `作って${d.name}の宝箱に入れる`}</button>
    </div>
  </div>`;
}

function forgeTabHTML() {
  const blocked = Boolean(state.outcome || state.settlement);
  const cards = Object.entries(CompanyCore.forgeParts).map(([id, info]) => {
    const lv = state.forge[id], open = CompanyCore.partUnlocked(state, id), cost = CompanyCore.forgeQuote(state, id);
    const pips = Array.from({ length: CompanyCore.FORGE_MAX }, (_, i) => `<i class="${i < lv ? "on" : ""}"></i>`).join("");
    const art = typeof TOOL_ART !== "undefined" && TOOL_ART[id] ? `<span class="forgeArt" style="background-image:url(art/${TOOL_ART[id]}.png)"></span>` : "";
    let action;
    const able = CompanyCore.canForge(state, id);
    if (!open) action = `<p class="hint">${info.name}を知ったら、きたえられるよ</p>`;
    else if (!able.ok) action = `<p class="hint forgeCannot">${able.message}</p>`;
    else if (!cost) action = `<p class="forgeDone">いちばん強い！</p>`;
    else {
      const enough = state.material >= cost.material && soulCount(cost.soul) >= cost.souls;
      action = `<p class="craftNeed">素材 ${cost.material}・${CompanyCore.craftSouls[cost.soul].name} ${cost.souls}個</p><button class="primary" data-work="forge" data-value="${id}" ${blocked || !enough ? "disabled" : ""}>${blocked ? "月末を終えてから" : enough ? `段階${lv + 1}にきたえる` : "素材か魂が足りない"}</button>`;
    }
    return `<section class="forgeCard ${open && able.ok ? "" : "locked"}">${art}<h3>${info.name}</h3><div class="forgePips">${pips}</div>
      <p class="forgeNow">${lv ? `いま：${info.steps[lv - 1]}` : "まだ きたえていない"}</p>
      ${cost && open ? `<p class="forgeNext">次：${info.steps[lv]}</p>` : ""}<p class="hint">${info.hint}</p>${action}</section>`;
  }).join("");
  return `<p class="forgeLead">きたえると、会社のすべてのダンジョンの しかけが強くなります。強いワナは倒れる人をふやしますが、倒しすぎると満足度が下がるので気をつけよう。</p><div class="forgeCards">${cards}</div>`;
}

// 担当の魔族の札と、担当えらび
function headHTML() {
  const head = CompanyCore.craftHead(state);
  if (!head) return `<div class="craftHead empty"><b>担当がいません</b><span>担当の魔族を任命すると、宝を作ったり しかけをきたえたりできます。</span><button class="primary" data-work="pick">担当をえらぶ</button></div>`;
  const k = CompanyCore.craftSkill(head.race);
  return `<div class="craftHead"><span class="craftHeadName"><small>担当</small><b>${companyText(head.name)}</b>${companyText(head.race)} Lv${head.level}</span><span class="craftHeadSkill"><b>${k.name}</b>${k.hint}</span><span class="craftHeadWage">月給${head.wage}魔貨</span><button data-work="pick">担当を変える</button></div>`;
}
function pickHTML() {
  const jobs = { boss: "ボス", subBoss: "サブボス", manager: "管理官" };
  const rows = state.people.map((p) => {
    const job = CompanyCore.assignment(state, p.id), k = CompanyCore.craftSkill(p.race);
    const where = !job ? "待機中" : job.role === "craft" ? "いまの担当" : `${companyText(job.dungeon.name)}の${jobs[job.role]}`;
    const shapes = k.shapes.map((x) => CompanyCore.craftShapes[x].name).join("・"), forge = k.forge.map((x) => CompanyCore.forgeParts[x].name).join("・") || "なし";
    const soulTop = Object.keys(CompanyCore.CRAFT_SOUL_LEVELS).filter((x) => x !== "none" && p.level >= CompanyCore.CRAFT_SOUL_LEVELS[x]).pop();
    return `<article class="craftPickRow"><div><b>${companyText(p.name)}</b>　${companyText(p.race)} Lv${p.level}<small>${where}</small></div>
      <div><b>${k.name}</b><small>作れる形：${shapes}　きたえる：${forge}　こめる魂：${soulTop ? `${CompanyCore.craftSouls[soulTop].name}まで` : "まだ こめられない"}</small></div>
      <button data-work="assign" data-value="${p.id}" ${job?.role === "craft" || state.outcome || state.settlement ? "disabled" : ""}>${job?.role === "craft" ? "担当中" : job ? "ここから移す" : "担当にする"}</button></article>`;
  }).join("");
  return `<p class="forgeLead">担当の魔族の種族で、作れる形と きたえられるしかけが決まります。レベルが上がると、いい魂をこめられます（Lv3で銀・Lv5で金・Lv7で虹）。宝を作るほど、担当の腕が上がります。ダンジョンから移すと、その役職は空きます。</p>
    <div class="craftPickList">${rows}</div><div class="craftPickFoot"><button data-work="hire">社員を雇う（社員の画面へ）</button>${CompanyCore.craftHead(state) ? `<button data-work="unpick">もどる</button>` : ""}</div>`;
}

function renderWorkshop() {
  if (typeof document === "undefined") return;
  const btn = document.getElementById("workshopBtn"); if (btn) btn.hidden = !workshopReady();
  let root = document.getElementById("workshopModal");
  if (!workshopView) { if (root) root.hidden = true; return; }
  if (!root) {
    root = document.createElement("div"); root.id = "workshopModal"; root.className = "companyModal workshopModal"; root.hidden = true;
    root.innerHTML = '<section class="companyDialog" role="dialog" aria-modal="true" aria-labelledby="workshopTitle"><header><b id="workshopTitle">製作部</b><button data-work="close" aria-label="閉じる">×</button></header><div id="workshopBody"></div></section>';
    document.body.appendChild(root);
    root.addEventListener("click", (e) => { const b = e.target.closest("[data-work]"); if (b && !b.disabled) workshopAction(b.dataset.work, b.dataset.value); });
  }
  if (!state.dungeons.some((d) => d.id === workshopView.target)) workshopView.target = state.dungeons[0]?.id || null;
  const tabs = WORKSHOP_TABS.map(([id, name]) => `<button class="${workshopView.tab === id ? "active" : ""}" data-work="tab" data-value="${id}">${name}</button>`).join("");
  const picking = workshopView.pick || !CompanyCore.craftHead(state);
  document.getElementById("workshopBody").innerHTML = `${headHTML()}${picking ? pickHTML() : `<nav class="bookTabs workshopTabs">${tabs}<span class="workshopStock">素材 <b>${state.material}</b>　魂 ${state.soulLots.map((l) => `${l.quality}<b>${l.count}</b>`).join(" ")}</span></nav>${workshopView.tab === "forge" ? forgeTabHTML() : treasureTabHTML()}`}`;
  root.hidden = false;
}

function workshopAction(act, value) {
  const v = workshopView;
  if (act === "close") workshopView = null;
  else if (act === "tab") v.tab = value;
  else if (["shape", "soul", "color", "target"].includes(act)) v[act] = value;
  else if (act === "qty") v.qty = Number(value);
  else if (act === "pick") v.pick = true;
  else if (act === "unpick") v.pick = false;
  else if (act === "hire") { workshopView = null; state.adminOpen = "people"; render(); return; }
  else if (act === "assign") {
    const r = CompanyCore.assign(state, value, null, "craft"); addLog(r.message);
    if (r.ok) { v.pick = false; const k = CompanyCore.craftSkill(CompanyCore.craftHead(state).race); if (!k.shapes.includes(v.shape)) v.shape = k.shapes[0]; }
    render(); return;
  }
  else if (act === "recent") { const t = CompanyCore.craftItem(value); if (t) Object.assign(v, { shape: t.shape, soul: t.soul, color: t.color }); }
  else if (act === "make") {
    const r = CompanyCore.fillChest(state, v.target, CompanyCore.craftId(v.shape, v.soul, v.color), v.qty);
    addLog(r.message); if (r.ok) { state.tutorial.treasure = true; if (typeof playSound === "function") playSound("coin"); }
    render(); return;
  } else if (act === "forge") {
    const r = CompanyCore.forgePart(state, value);
    addLog(r.message); if (r.ok && typeof playSound === "function") playSound("fanfare");
    render(); return;
  }
  renderWorkshop();
}
function openWorkshop(target, tab = "treasure") {
  if (!workshopReady()) return;
  const last = state.crafted[0] && CompanyCore.craftItem(state.crafted[0]);
  const skill = CompanyCore.craftSkill(CompanyCore.craftHead(state)?.race), shape = last && skill.shapes.includes(last.shape) ? last.shape : skill.shapes[skill.shapes.length - 1];
  workshopView = { tab, shape, soul: last?.soul || "none", color: last?.color || "black", target: target || state.selected?.id || state.dungeons[0]?.id || null, qty: 1, pick: false };
  renderWorkshop();
}
