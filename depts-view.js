// 部署の画面：会社の部（製作部・宣伝部・経理部・調査部）の担当をえらび、効き目を見る。
// 部の正本は state.depts（部のid → 社員のid）、効き目は CompanyCore.deptEffect。部はミルカの案内（DEPTS[部].talk）を見ると できる。
let deptsView = null; // {pick: 担当をえらんでいる部のid か null}

function deptOpen(dept) { return Boolean(state.talksSeen?.includes(CompanyCore.DEPTS[dept].talk)); }
function anyDeptOpen() { return CompanyCore.DEPT_IDS.some(deptOpen); }
const DEPT_LEADS = {
  craft: "宝を自作し、しかけをきたえる。担当の種族で作れる物が決まる",
  pr: "毎月、公開中のダンジョンの噂を広める。担当の種族で呼べる冒険者が変わる",
  finance: "お金と魂の係。来月の魂のねだんがわかり、担当の種族で節約や高値売りができる",
  intel: "人間のようすをさぐる。討伐隊の予報を出し、人間の警戒を下げる"
};
const DEPT_ICONS = { craft: "anvil", pr: "bulb", finance: "coin", intel: "target" };

// 担当の札（attr はボタンの data 属性の名前：部署の画面は data-dept、製作部の画面は data-work）
function deptHeadHTML(dept, attr) {
  const head = CompanyCore.deptHead(state, dept), name = CompanyCore.DEPTS[dept].name;
  if (!head) return `<div class="craftHead empty"><b>担当がいません</b><span>${name}に担当の魔族を任命すると、はたらきはじめます。</span><button class="primary" ${attr}="pick" data-dept-id="${dept}">担当をえらぶ</button></div>`;
  const k = CompanyCore.deptSkill(dept, head.race);
  return `<div class="craftHead"><span class="craftHeadName"><small>担当</small><b>${companyText(head.name)}</b>${companyText(head.race)} Lv${head.level}</span><span class="craftHeadSkill"><b>${k.name}</b>${k.hint}</span><span class="craftHeadWage">月給${head.wage}魔貨</span><button ${attr}="pick" data-dept-id="${dept}">担当を変える</button></div>`;
}
// 担当えらび：社員ごとに、その部での得意を出す
function deptPickHTML(dept, attr) {
  const jobs = { boss: "ボス", subBoss: "サブボス", manager: "管理官" }, locked = Boolean(state.outcome || state.settlement);
  const rows = state.people.map((p) => {
    const job = CompanyCore.assignment(state, p.id), k = CompanyCore.deptSkill(dept, p.race);
    const where = !job ? "待機中" : !job.dungeon ? `${CompanyCore.DEPTS[job.role].name}の担当` : `${companyText(job.dungeon.name)}の${jobs[job.role]}`;
    let detail = k.hint;
    if (dept === "craft") {
      const shapes = k.shapes.map((x) => CompanyCore.craftShapes[x].name).join("・"), forge = k.forge.map((x) => CompanyCore.forgeParts[x].name).join("・") || "なし";
      const soulTop = Object.keys(CompanyCore.CRAFT_SOUL_LEVELS).filter((x) => x !== "none" && p.level >= CompanyCore.CRAFT_SOUL_LEVELS[x]).pop();
      detail = `作れる形：${shapes}　きたえる：${forge}　こめる魂：${soulTop ? `${CompanyCore.craftSouls[soulTop].name}まで` : "まだ こめられない"}`;
    }
    const here = job?.role === dept && !job.dungeon;
    return `<article class="craftPickRow"><div><b>${companyText(p.name)}</b>　${companyText(p.race)} Lv${p.level}<small>${where}・月給${p.wage}魔貨</small></div>
      <div><b>${k.name}</b><small>${detail}</small></div>
      <button ${attr}="assign" data-dept-id="${dept}" data-value="${p.id}" ${here || locked ? "disabled" : ""}>${here ? "担当中" : job ? "ここから移す" : "担当にする"}</button></article>`;
  }).join("");
  const lead = dept === "craft" ? "担当の魔族の種族で、作れる形と きたえられるしかけが決まります。レベルが上がると、いい魂をこめられます（Lv3で銀・Lv5で金・Lv7で虹）。宝を作るほど、担当の腕が上がります。" : "担当の魔族の種族で、得意なことがちがいます。レベルが上がるほど、よく効きます。";
  return `<p class="forgeLead">${lead}ほかの役職から移すと、その役職は空きます。担当には毎月 月給を払います。</p>
    <div class="craftPickList">${rows}</div><div class="craftPickFoot"><button ${attr}="hire">社員を雇う（社員の画面へ）</button>${CompanyCore.deptHead(state, dept) ? `<button ${attr}="unpick">もどる</button>` : ""}</div>`;
}

// 部ごとの、いまの効き目
function deptPercent(x) { const v = Math.round((x - 1) * 100); return `${v > 0 ? "+" : ""}${v}%`; }
function raidChance(d) { return Math.max(0, Math.min(0.8, ((d.threat || 0) - 12) / 110 * (TERRAIN[d.terrain]?.danger || 1))); }
function deptEffectHTML(dept) {
  const e = CompanyCore.deptEffect(state, dept), head = CompanyCore.deptHead(state, dept);
  if (!head) return `<p class="hint">担当がいないので、まだ はたらいていません。</p>`;
  if (dept === "craft") {
    const k = CompanyCore.craftSkill(head.race);
    return `<ul class="deptFx"><li>作れる形：${k.shapes.map((x) => CompanyCore.craftShapes[x].name).join("・")}</li><li>きたえる：${k.forge.map((x) => CompanyCore.forgeParts[x].name).join("・") || "なし"}</li></ul>`;
  }
  if (dept === "pr") {
    const items = [`毎月、公開中のダンジョンの認知度 +${e.auto}`];
    if (e.visitors !== 1) items.push(`来る冒険者 ${deptPercent(e.visitors)}`);
    if (e.level) items.push(`来る冒険者のLv +${e.level}（いい魂が出やすい）`);
    if (e.rumor !== 1) items.push(`「噂を流す」の効き目 ×${e.rumor}`);
    return `<ul class="deptFx">${items.map((t) => `<li>${t}</li>`).join("")}</ul>`;
  }
  if (dept === "finance") {
    const month = soulMonth(), rows = state.soulLots.map((lot) => {
      const now = soulPrice(lot, month), next = soulPrice(lot, month + 1);
      const shown = e.foresight === "exact" ? `${next.toFixed(1)}` : next > now ? "上がりそう" : next < now ? "下がりそう" : "かわらない";
      return `<span>${lot.quality} <b>${now.toFixed(1)}</b> → <b class="${next > now ? "rateUp" : next < now ? "rateDown" : ""}">${shown}</b></span>`;
    }).join("");
    const items = [];
    if (e.upkeep !== 1) items.push(`ダンジョンの維持費 ${deptPercent(e.upkeep)}`);
    if (e.drops !== 1) items.push(`落とし物 ${deptPercent(e.drops)}`);
    if (e.soul !== 1) items.push(`魂を売るねだん ${deptPercent(e.soul)}`);
    return `<p class="deptLabel">来月の魂のねだん${e.foresight === "exact" ? "" : "（担当Lv3で数字がわかる）"}</p><div class="deptRates">${rows}</div>${items.length ? `<ul class="deptFx">${items.map((t) => `<li>${t}</li>`).join("")}</ul>` : ""}`;
  }
  if (dept === "intel") {
    const rows = state.dungeons.filter((d) => d.opened).map((d) => {
      const c = raidChance(d), shown = e.forecast === "exact" ? `${Math.round(c * 100)}%` : c < 0.1 ? "低い" : c < 0.3 ? "ふつう" : "高い";
      return `<span>${companyText(d.name)}：討伐隊 <b class="${c >= 0.3 ? "rateDown" : ""}">${shown}</b>・来る冒険者 Lv${adventurerLevel(d)}</span>`;
    }).join("") || `<span>公開中のダンジョンがありません</span>`;
    return `<p class="deptLabel">来月の予報${e.forecast === "exact" ? "" : "（担当Lv3で数字がわかる）"}</p><div class="deptRates">${rows}</div><ul class="deptFx"><li>人間の警戒 毎月 ${deptPercent(e.threat)}</li></ul>`;
  }
  return "";
}

function renderDepts() {
  if (typeof document === "undefined") return;
  const btn = document.getElementById("deptsBtn"); if (btn) btn.hidden = !anyDeptOpen();
  let root = document.getElementById("deptsModal");
  if (!deptsView) { if (root) root.hidden = true; return; }
  if (!root) {
    root = document.createElement("div"); root.id = "deptsModal"; root.className = "companyModal workshopModal deptsModal"; root.hidden = true;
    root.innerHTML = '<section class="companyDialog" role="dialog" aria-modal="true" aria-labelledby="deptsTitle"><header><b id="deptsTitle">部署</b><button data-dept="close" aria-label="閉じる">×</button></header><div id="deptsBody"></div></section>';
    document.body.appendChild(root);
    root.addEventListener("click", (e) => { const b = e.target.closest("[data-dept]"); if (b && !b.disabled) deptsAction(b.dataset.dept, b.dataset.deptId, b.dataset.value); });
  }
  const body = document.getElementById("deptsBody");
  if (deptsView.pick) {
    document.getElementById("deptsTitle").textContent = `${CompanyCore.DEPTS[deptsView.pick].name}の担当をえらぶ`;
    body.innerHTML = deptPickHTML(deptsView.pick, "data-dept");
  } else {
    document.getElementById("deptsTitle").textContent = "部署";
    body.innerHTML = `<div class="deptCards">${CompanyCore.DEPT_IDS.map((k) => {
      const d = CompanyCore.DEPTS[k];
      if (!deptOpen(k)) return `<section class="deptCard locked"><h3>${uiIcon(DEPT_ICONS[k])}${d.name}</h3><p class="hint">まだ ありません。会社が育つと、ミルカが作ってくれます。</p></section>`;
      return `<section class="deptCard"><h3>${uiIcon(DEPT_ICONS[k])}${d.name}</h3><p class="deptLead">${DEPT_LEADS[k]}</p>${deptHeadHTML(k, "data-dept")}<div class="deptBody">${deptEffectHTML(k)}</div>${k === "craft" ? `<button class="primary deptOpen" data-dept="workshop" ${CompanyCore.deptHead(state, "craft") ? "" : "disabled"}>製作部をひらく</button>` : ""}</section>`;
    }).join("")}</div><p class="hint deptWage">部の担当の月給：毎月 ${CompanyCore.deptWage(state)}魔貨</p>`;
  }
  root.hidden = false;
}
function deptsAction(act, dept, value) {
  if (act === "close") deptsView = null;
  else if (act === "pick") deptsView.pick = dept;
  else if (act === "unpick") deptsView.pick = null;
  else if (act === "hire") { deptsView = null; state.adminOpen = "people"; render(); return; }
  else if (act === "workshop") { deptsView = null; openWorkshop(); return; }
  else if (act === "assign") { const r = CompanyCore.assign(state, value, null, dept); addLog(r.message); if (r.ok) deptsView.pick = null; render(); return; }
  renderDepts();
}
function openDepts() { if (!anyDeptOpen()) return; deptsView = { pick: null }; renderDepts(); }
