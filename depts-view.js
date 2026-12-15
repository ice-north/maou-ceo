// 部署の画面：会社の部（製作部・宣伝部・経理部・調査部）の担当をえらび、効き目を見る。
// 部の正本は state.depts（部のid → 社員のid）、効き目は CompanyCore.deptEffect。部はミルカの案内（DEPTS[部].talk）を見ると できる。
let deptsView = null; // {pick: 担当をえらんでいる部のid か null, page: 開いている部の画面（"pr"）か null}

function deptOpen(dept) { return Boolean(state.talksSeen?.includes(CompanyCore.DEPTS[dept].talk)); }
function anyDeptOpen() { return CompanyCore.DEPT_IDS.some(deptOpen) || CompanyCore.generalOpen(state); }
const DEPT_LEADS = {
  craft: "宝を自作し、しかけをきたえる。担当の種族で作れる物が決まる",
  pr: "街の人を調査し、噂を流して、ダンジョンの認知度を高める。担当がいると毎月も広めてくれる",
  finance: "お金と魂の係。来月の魂のねだんがわかり、担当の種族で節約や高値売りができる",
  intel: "討伐隊のうごきをさぐる。討伐隊の予報と魂のニュースを先に知らせ、人間の警戒を下げる",
  monster: "魔物の世話係。やられた魔物を手持ちからうめ、仕入れ値を安くする。担当の能力値で得意がかわる"
};
const DEPT_ICONS = { craft: "anvil", pr: "bulb", finance: "coin", intel: "target", monster: "monster" };

// 総務部：資格を持つ魔族を置く席（3つ）。資格で、置けるパーツや きたえられる段階がふえる
function licenseBadgesHTML(p) { return (p.licenses || []).map((id) => `<span class="licenseBadge">${CompanyCore.LICENSES[id].name}</span>`).join("") || `<span class="hint">資格なし</span>`; }
function generalCardHTML() {
  const locked = Boolean(state.outcome || state.settlement), members = CompanyCore.generalMembers(state);
  const seats = Array.from({ length: CompanyCore.GENERAL_SEATS }, (_, i) => {
    const p = members[i];
    if (!p) return `<div class="generalSeat empty"><b>空き席</b></div>`;
    return `<div class="generalSeat"><b>${companyText(p.name)}</b><small>${companyText(p.race)} Lv${p.level}・月給${p.wage}魔貨</small><div>${licenseBadgesHTML(p)}</div><button data-dept="unseat" data-value="${p.id}" ${locked ? "disabled" : ""}>待機にもどす</button></div>`;
  }).join("");
  const can = CompanyCore.LICENSE_IDS.filter((id) => !CompanyCore.LICENSES[id].place && CompanyCore.generalLicensed(state, id)).map((id) => CompanyCore.LICENSES[id].hint);
  return `<section class="deptCard generalCard"><h3>${uiIcon("people")}総務部</h3><p class="deptLead">資格を持つ魔族を置くと、会社でできることがふえる</p><div class="generalSeats">${seats}</div><p class="generalCan">${can.length ? `いまできる：${can.join("／")}` : "まだ資格を持つ魔族がいません。"}</p><div class="actionRow"><button data-dept="pick" data-dept-id="general" ${locked || members.length >= CompanyCore.GENERAL_SEATS ? "disabled" : ""}>総務部に入れる</button><button class="primary" data-dept="exams">資格の試験へ</button></div></section>`;
}
function generalPickHTML() {
  const jobs = { boss: "ボス", subBoss: "サブボス", manager: "管理官" }, locked = Boolean(state.outcome || state.settlement);
  const rows = state.people.filter((p) => !state.general.includes(p.id)).map((p) => {
    const job = CompanyCore.assignment(state, p.id), where = !job ? "待機中" : !job.dungeon ? `${CompanyCore.DEPTS[job.role]?.name || "総務部"}の担当` : `${companyText(job.dungeon.name)}の${jobs[job.role]}`;
    return `<article class="craftPickRow"><div><b>${companyText(p.name)}</b>　${companyText(p.race)} Lv${p.level}<small>${where}・月給${p.wage}魔貨</small></div><div>${licenseBadgesHTML(p)}</div><button data-dept="assign" data-dept-id="general" data-value="${p.id}" ${locked ? "disabled" : ""}>${job ? "ここから移す" : "総務部に入れる"}</button></article>`;
  }).join("");
  return `<p class="forgeLead">総務部の席は${CompanyCore.GENERAL_SEATS}つ。資格は「社員と会社」の「資格」で試験を受けると持てます。ほかの役職から移すと、その役職は空きます。</p><div class="craftPickRows">${rows || "<p>総務部に入れられる社員がいません。</p>"}</div><div class="actionRow"><button data-dept="unpick">もどる</button></div>`;
}
// その部で効く能力値と資格
function deptStatText(dept, p) {
  const k = CompanyCore.DEPT_STAT[dept];
  const extra = dept === "monster" ? `・ちから${CompanyCore.statOf(p, "str")}・みりょく${CompanyCore.statOf(p, "cha")}` : "";
  return `${CompanyCore.STATS[k].name}${CompanyCore.statOf(p, k)}${extra}${CompanyCore.likesJob(p, dept) ? "・好きな仕事（Lv+1）" : ""}`;
}
// 担当の札（attr はボタンの data 属性の名前：部署の画面は data-dept、製作部の画面は data-work）
function deptHeadHTML(dept, attr) {
  const head = CompanyCore.deptHead(state, dept), name = CompanyCore.DEPTS[dept].name;
  if (!head) return `<div class="craftHead empty"><b>担当がいません</b><span>${dept === "pr" ? "担当の魔族を任命すると、毎月 噂を広めてくれます。" : `${name}に担当の魔族を任命すると、はたらきはじめます。`}</span><button class="primary" ${attr}="pick" data-dept-id="${dept}">担当をえらぶ</button></div>`;
  const k = CompanyCore.deptSkill(dept, head.race);
  return `<div class="craftHead"><span class="craftHeadName"><small>担当</small><b>${companyText(head.name)}</b>${companyText(head.race)} Lv${head.level}<small>${deptStatText(dept, head)}</small></span><span class="craftHeadSkill"><b>${k.name}</b>${k.hint}</span><span class="craftHeadWage">月給${head.wage}魔貨</span><button ${attr}="pick" data-dept-id="${dept}">担当を変える</button></div>`;
}
// 担当えらび：社員ごとに、その部での得意を出す
function deptPickHTML(dept, attr) {
  const jobs = { boss: "ボス", subBoss: "サブボス", manager: "管理官" }, locked = Boolean(state.outcome || state.settlement);
  const rows = state.people.map((p) => {
    const job = CompanyCore.assignment(state, p.id), k = CompanyCore.deptSkill(dept, p.race);
    const where = !job ? "待機中" : !job.dungeon ? (job.role === "general" ? "総務部" : `${CompanyCore.DEPTS[job.role].name}の担当`) : `${companyText(job.dungeon.name)}の${jobs[job.role]}`;
    let detail = k.hint;
    if (dept === "craft") {
      const shapes = k.shapes.map((x) => CompanyCore.craftShapes[x].name).join("・"), forge = k.forge.map((x) => CompanyCore.forgeParts[x].name).join("・") || "なし";
      const soulTop = Object.keys(CompanyCore.CRAFT_SOUL_LEVELS).filter((x) => x !== "none" && p.level + CompanyCore.statBonus(p, "dex") >= CompanyCore.CRAFT_SOUL_LEVELS[x]).pop();
      detail = `作れる形：${shapes}　きたえる：${forge}　こめる魂：${soulTop ? `${CompanyCore.craftSouls[soulTop].name}まで` : "まだ こめられない"}`;
    }
    const here = job?.role === dept && !job.dungeon;
    return `<article class="craftPickRow"><div><b>${companyText(p.name)}</b>　${companyText(p.race)} Lv${p.level}<small>${deptStatText(dept, p)}</small><small>${where}・月給${p.wage}魔貨・好き：${CompanyCore.likeName(p.likes)}${p.licenses.length ? `・${CompanyCore.LICENSES[p.licenses[0]].name}` : ""}</small></div>
      <div><b>${k.name}</b><small>${detail}</small></div>
      <button ${attr}="assign" data-dept-id="${dept}" data-value="${p.id}" ${here || locked ? "disabled" : ""}>${here ? "担当中" : job ? "ここから移す" : "担当にする"}</button></article>`;
  }).join("");
  const lead = dept === "craft" ? "担当の魔族の種族で、作れる形と きたえられるしかけが決まります。レベルが上がると、いい魂をこめられます（Lv3で銀・Lv5で金・Lv7で虹）。宝を作るほど、担当の腕が上がります。" : "担当の魔族の種族で、得意なことがちがいます。レベルと能力値が高いほど、よく効きます。";
  return `<p class="forgeLead">${lead}ほかの役職から移すと、その役職は空きます。担当には毎月 月給を払います。</p>
    <div class="craftPickList">${rows}</div><div class="craftPickFoot"><button ${attr}="hire">社員を雇う（社員の画面へ）</button>${CompanyCore.deptHead(state, dept) ? `<button ${attr}="unpick">もどる</button>` : ""}</div>`;
}

// 部ごとの、いまの効き目
function deptPercent(x) { const v = Math.round((x - 1) * 100); return `${v > 0 ? "+" : ""}${v}%`; }
function raidChance(d) { return Math.max(0, Math.min(0.8, ((d.threat || 0) - 12) / 110 * (TERRAIN[d.terrain]?.danger || 1))); }
function deptEffectHTML(dept) {
  const e = CompanyCore.deptEffect(state, dept), head = CompanyCore.deptHead(state, dept);
  const milka = dept === "finance" ? `<p class="hint secretaryNote">相談役：秘書の${CompanyCore.SECRETARY.name}（${CompanyCore.LICENSES[CompanyCore.SECRETARY.license].name}）。経理部に魔商簿記を持つ魔族を置くと、魂が高く売れる</p>` : "";
  if (!head) return `<p class="hint">${dept === "pr" ? "担当がいなくても、噂を流す・街の人の調査はできます。担当がいると、毎月 噂を広め、倒しすぎたときは広報で評判を守ってくれます。" : "担当がいないので、まだ はたらいていません。"}</p>${milka}`;
  if (dept === "craft") {
    const k = CompanyCore.craftSkill(head.race);
    return `<ul class="deptFx"><li>作れる形：${k.shapes.map((x) => CompanyCore.craftShapes[x].name).join("・")}</li><li>きたえる：${k.forge.map((x) => CompanyCore.forgeParts[x].name).join("・") || "なし"}</li></ul>`;
  }
  if (dept === "pr") {
    const items = [`毎月、公開中のダンジョンの認知度 +${e.auto}`];
    if (e.visitors !== 1) items.push(`来る冒険者 ${deptPercent(e.visitors)}`);
    if (e.level) items.push(`来る冒険者のLv +${e.level}（いい魂が出やすい）`);
    if (e.rumor !== 1) items.push(`「噂を流す」の効き目 ×${e.rumor}`);
    items.push(`広報：倒しすぎて人気が下がるとき、下がり方 −${Math.round(e.guard * 100)}%（${Math.round(CompanyCore.GUARD_MAX * 100)}%まで）`);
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
    if (e.books) items.push(`${CompanyCore.LICENSES[["", "boki3", "boki2", "boki1"][e.books]].name}のおかげで、魂が${Math.round(CompanyCore.BOOKS_SALE[e.books] * 100)}%高く売れる${e.books >= 3 ? "・維持費−5%" : ""}`);
    return `<p class="deptLabel">来月の魂のねだん${e.foresight === "exact" ? "" : "（担当Lv3か魔商簿記で数字がわかる）"}</p><div class="deptRates">${rows}</div>${items.length ? `<ul class="deptFx">${items.map((t) => `<li>${t}</li>`).join("")}</ul>` : ""}${milka}`;
  }
  if (dept === "intel") {
    const rows = state.dungeons.filter((d) => d.opened).map((d) => {
      const c = raidChance(d), shown = e.forecast === "exact" ? `${Math.round(c * 100)}%` : c < 0.1 ? "低い" : c < 0.3 ? "ふつう" : "高い";
      return `<span>${companyText(d.name)}：討伐隊 <b class="${c >= 0.3 ? "rateDown" : ""}">${shown}</b>・来る冒険者 Lv${adventurerLevel(d)}</span>`;
    }).join("") || `<span>公開中のダンジョンがありません</span>`;
    return `<p class="deptLabel">来月の予報${e.forecast === "exact" ? "" : "（担当Lv3で数字がわかる）"}</p><div class="deptRates">${rows}</div><ul class="deptFx"><li>人間の警戒 毎月 ${deptPercent(e.threat)}</li><li>${soulNewsPreview(e)}</li></ul>`;
  }
  if (dept === "monster") {
    const items = [`やられた魔物を、手持ちから ${Math.round(e.refill * 100)}% うめる`];
    if (e.buy !== 1) items.push(`魔物の仕入れ値 ${deptPercent(e.buy)}`);
    if (e.power !== 1) items.push(`魔物の強さ ${deptPercent(e.power)}`);
    if (e.loss !== 1) items.push(`やられる魔物 ${deptPercent(e.loss)}`);
    if (e.keeper) items.push("魔物管理者の資格で、補充と仕入れがさらによい");
    return `<ul class="deptFx">${items.map((t) => `<li>${t}</li>`).join("")}</ul><p class="hint">うめるには、倉庫に同じ魔物の手持ちが要ります。</p>`;
  }
  return "";
}

// 調査部の先読み：来月の魂のニュース（予報が正確なら中身まで、そうでなければ どの魂が動きそうかだけ）
function soulNewsPreview(e) {
  const next = CompanyCore.soulNews(state.seed, soulMonth() + 1);
  if (!next) return "来月の魂のニュース：まだ動きはなさそう";
  return e.forecast === "exact" ? `来月の魂のニュース：「${next.text}」（${next.up ? "+" : "−"}${Math.round(next.size * 100)}%）` : `来月の魂のニュース：${next.quality}の魂に動きがありそう`;
}
// 宣伝部の画面：噂を流す（店ごとに月1回）と、街の人の調査（会社で月1回）
function surveyVoices(d) {
  const tenth = Math.round(d.awareness / 10), voices = [tenth >= 10 ? `「${companyText(d.name)}？　知らない人はいないよ」` : tenth <= 0 ? `「${companyText(d.name)}？　ほとんど知られてないなあ」` : `「${companyText(d.name)}？　${tenth}割くらいの人が知ってるよ」`];
  if (!d.opened) return [`「${companyText(d.name)}？　まだ聞いたことないなあ」`];
  const L = d.last || {};
  if (!L.visitors) voices.push("「行ったって人は、まだいないなあ」");
  else {
    const counts = { satisfied: L.satisfied || 0, pinch: L.pinch || 0, stressed: L.stressed || 0, bored: L.bored || 0, defeated: L.souls || 0 };
    const top = Object.keys(counts).sort((a, b) => counts[b] - counts[a])[0];
    voices.push({ satisfied: "「ちょうどいい手ごたえだったって！　また行きたいってさ」", pinch: "「ぎりぎり帰れた、スリル満点だったって」", stressed: "「暗くて こわくて、へとへとになったって……」", bored: "「すぐ終わっちゃって、ものたりないってさ」", defeated: "「帰ってこない人が多いって、こわい噂だよ……」" }[top]);
    if (L.taken > 0) voices.push("「宝を持ち帰った人が、酒場で自慢してたよ」");
  }
  const f = forecastBattle(d), want = { treasure: "宝さがしの人「宝箱が もっと見たいな」", fighter: "腕だめしの人「もっと魔物と戦いたい！」", explorer: "探検ずきの人「行き止まりはいやだ。ぐるっと回れる道がいい」" };
  const pct = DungeonSim.TYPE_IDS.map((t) => { const c = f.sim.byType[t], n = DungeonSim.OUTCOMES.reduce((m, k) => m + c[k], 0); return { t, p: n ? c.satisfied / n : 1 }; }).sort((a, b) => a.p - b.p);
  if (pct[0].p < 0.7) voices.push(want[pct[0].t]);
  if (pct[pct.length - 1].p >= 0.7) voices.push(`${DungeonSim.TYPES[pct[pct.length - 1].t].name}の人には 人気みたい`);
  // 口コミ：ためしに営業と同じ「つまずいた所」から、いちばん多いものを街の声にする（どこを直すとよいかのヒント）
  const spot = { deadEnd: "「行き止まりばっかりで、がっかりしたって」", stressed: "「せまくて暗い道で、へとへとになったって」", trap: "「ワナにひっかかって、ひどい目にあったって」", defeated: "「魔物が強すぎて、仲間がたくさん倒れたって」", bored: "「すぐ見終わっちゃって、ものたりないって」", bossDown: "「ボスを倒した冒険者が、酒場で大いばりしてたよ」" };
  const issue = DungeonSim.issues(f.sim, d.rooms, 4).find((i) => spot[i.kind]);
  if (issue) voices.push(spot[issue.kind]);
  if (typeof rivalKnown === "function" && rivalKnown() && L.visitors && CompanyCore.rivalLair(state, d)) voices.push(CompanyCore.rivalFactor(state, d) > 1 ? `「${CompanyCore.RIVAL.name}のねぐらより、こっちのほうが楽しかったって」` : `「${CompanyCore.RIVAL.name}のねぐらのほうが、評判いいみたいだよ」`);
  return voices;
}
function prPageHTML() {
  const e = CompanyCore.deptEffect(state, "pr"), locked = Boolean(state.outcome || state.settlement), r = CompanyCore.rumor, sv = CompanyCore.survey;
  const gain = Math.round(r.gain * e.rumor);
  const rumors = state.dungeons.map((d) => {
    const done = d.rumorMonth === state.turn, full = d.awareness >= 100;
    return `<article class="prRow"><div><b>${companyText(d.name)}</b><small>${d.opened ? "公開中" : "公開前"}</small></div><span class="prBar"><i style="width:${Math.round(d.awareness)}%"></i></span><b class="prNum">${Math.round(d.awareness)}</b>
      <button data-dept="rumor" data-value="${d.id}" ${done || full || locked || state.maka < r.cost ? "disabled" : ""}>${done ? "今月は流した" : full ? "知れわたった" : `噂を流す ${r.cost}魔貨`}</button></article>`;
  }).join("") || `<p class="hint">ダンジョンがありません。</p>`;
  const surveyed = state.surveyMonth === state.turn, opened = state.dungeons.filter((d) => d.opened);
  const report = surveyed ? opened.map((d) => `<section class="prVoices"><h4>${companyText(d.name)}</h4>${surveyVoices(d).map((v) => `<p>${v}</p>`).join("")}</section>`).join("") || `<p class="hint">公開中のダンジョンがありません。</p>`
    : `<p class="hint">街で冒険者や人びとに話を聞きます。先月 来た人の感想と、タイプごとの好みがわかります。聞いて回るうちに、公開中のダンジョンの認知度も +${sv.gain}。</p>`;
  return `${deptHeadHTML("pr", "data-dept")}<div class="prCols">
    <div class="prCol"><h3>噂を流す</h3><p class="hint">ダンジョンごとに月1回。認知度 +${gain}。認知度が高いほど冒険者が来ます。</p><div class="prRows">${rumors}</div></div>
    <div class="prCol"><h3>街の人の調査</h3><button class="primary" data-dept="survey" ${surveyed || locked || state.maka < sv.cost ? "disabled" : ""}>${surveyed ? "今月は調査しました" : `調査する ${sv.cost}魔貨`}</button><div class="prReport">${report}</div></div>
  </div><div class="craftPickFoot"><button data-dept="back">部署にもどる</button></div>`;
}
let deptsSel = null; // 部署の画面で えらんでいる部（"general" か 部のid）
function deptCardHTML(k) {
  const d = CompanyCore.DEPTS[k];
  if (!deptOpen(k)) return `<section class="deptCard locked"><h3>${uiIcon(DEPT_ICONS[k])}${d.name}</h3><p class="hint">まだ ありません。会社が育つと、ミルカが作ってくれます。</p></section>`;
  return `<section class="deptCard"><h3>${uiIcon(DEPT_ICONS[k])}${d.name}</h3><p class="deptLead">${DEPT_LEADS[k]}</p>${deptHeadHTML(k, "data-dept")}<div class="deptBody">${deptEffectHTML(k)}</div>${k === "craft" ? `<button class="primary deptOpen" data-dept="workshop" ${CompanyCore.deptHead(state, "craft") ? "" : "disabled"}>製作部をひらく</button>` : k === "pr" ? `<button class="primary deptOpen" data-dept="page" data-dept-id="pr">宣伝部をひらく（噂・調査）</button>` : ""}</section>`;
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
    document.getElementById("deptsTitle").textContent = deptsView.pick === "general" ? "総務部に入れる魔族をえらぶ" : `${CompanyCore.DEPTS[deptsView.pick].name}の担当をえらぶ`;
    body.innerHTML = deptsView.pick === "general" ? generalPickHTML() : deptPickHTML(deptsView.pick, "data-dept");
  } else if (deptsView.page === "pr") {
    document.getElementById("deptsTitle").textContent = "宣伝部";
    body.innerHTML = prPageHTML();
  } else {
    document.getElementById("deptsTitle").textContent = "部署";
    // 左に部の一覧、右にえらんだ部の札（部がふえても 1つずつ広く見られるように）
    const general = CompanyCore.generalOpen(state), ids = [...(general ? ["general"] : []), ...CompanyCore.DEPT_IDS];
    if (!ids.includes(deptsSel) || (deptsSel !== "general" && !deptOpen(deptsSel))) deptsSel = ids.find((k) => k === "general" || deptOpen(k)) || ids[0];
    const tabs = ids.map((k) => {
      if (k === "general") return `<button class="deptTab${deptsSel === k ? " active" : ""}" data-dept="sel" data-dept-id="general">${uiIcon("people")}<b>総務部</b><small>${CompanyCore.generalMembers(state).length}/${CompanyCore.GENERAL_SEATS}人</small></button>`;
      const open = deptOpen(k), head = CompanyCore.deptHead(state, k);
      return `<button class="deptTab${deptsSel === k ? " active" : ""}${open ? "" : " locked"}" data-dept="sel" data-dept-id="${k}" ${open ? "" : "disabled"}>${uiIcon(DEPT_ICONS[k])}<b>${CompanyCore.DEPTS[k].name}</b><small>${!open ? "まだない" : head ? companyText(head.name) : "担当なし"}</small></button>`;
    }).join("");
    body.innerHTML = `<div class="deptLayout"><nav class="deptTabs" aria-label="部の一覧">${tabs}</nav><div class="deptPane">${deptsSel === "general" ? generalCardHTML() : deptCardHTML(deptsSel)}</div></div><p class="hint deptWage">部の担当の月給：毎月 ${CompanyCore.deptWage(state)}魔貨</p>`;
  }
  root.hidden = false;
}
function deptsAction(act, dept, value) {
  if (act === "close") deptsView = null;
  else if (act === "pick") deptsView.pick = dept;
  else if (act === "unpick") deptsView.pick = null;
  else if (act === "page") deptsView.page = dept;
  else if (act === "sel") deptsSel = dept;
  else if (act === "back") deptsView.page = null;
  else if (act === "rumor") { addLog(CompanyCore.spreadRumor(state, value, state.turn).message); render(); return; }
  else if (act === "survey") { addLog(CompanyCore.surveyTown(state, state.turn).message); render(); return; }
  else if (act === "unseat") { addLog(CompanyCore.assign(state, value, null, null).message); render(); return; }
  else if (act === "exams") { deptsView = null; state.adminOpen = "licenses"; render(); return; }
  else if (act === "hire") { deptsView = null; state.adminOpen = "people"; render(); return; }
  else if (act === "workshop") { deptsView = null; openWorkshop(); return; }
  else if (act === "assign") { const r = CompanyCore.assign(state, value, null, dept); addLog(r.message); if (r.ok) deptsView.pick = null; render(); return; }
  renderDepts();
}
function openDepts(page = null) { if (!anyDeptOpen()) return; deptsView = { pick: null, page: page && deptOpen(page) ? page : null }; renderDepts(); }
