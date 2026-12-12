"use strict";

// ダンジョンの中を作る画面。パーツ（通路・広い通路・たいまつ・魔物部屋・ワナ・ボス部屋・宝部屋）をえらび、マスを押して置く。
// 判定と居心地は CompanyCore.roomStats / roomComfort / placeRoom（DOMなし）、冒険者の動きは DungeonSim。ここは表示と操作だけ。
const ROOM_TOOLS = [
  { id: "path", icon: "path" },
  { id: "wide", icon: "wide" },
  { id: "torch", icon: "torch" },
  { id: "lair", icon: "monster" },
  { id: "trap", icon: "trap" },
  { id: "boss", icon: "crown" },
  { id: "treasure", icon: "chest" },
  { id: "", icon: "eraser", name: "けす", hint: "マスを岩にもどす" },
];
const ROOM_ICON = { entrance: "door", path: "path", wide: "wide", torch: "torch", lair: "monster", trap: "trap", boss: "crown", treasure: "chest" };
let roomsEditor = null;

function roomToolInfo(tool) {
  const part = CompanyCore.roomParts[tool.id];
  return { name: tool.name || part.name, hint: tool.hint || part.hint, cost: part?.cost || 0 };
}

function openRoomsEditor(id) {
  if (typeof document === "undefined") return;
  const d = state.dungeons.find((d) => d.id === id);
  if (!d) return;
  let root = document.getElementById("roomsModal");
  if (!root) {
    root = document.createElement("div");
    root.id = "roomsModal";
    root.className = "companyModal roomsModal";
    root.hidden = true;
    root.innerHTML = '<section class="companyDialog roomsDialog" role="dialog" aria-modal="true" aria-labelledby="roomsTitle"><header><b id="roomsTitle"></b><button data-rooms="close" aria-label="閉じる">×</button></header><div id="roomsBody"></div></section>';
    document.body.appendChild(root);
    root.addEventListener("click", roomsClick);
    document.addEventListener("keydown", (e) => {
      if (e.key === "Escape" && roomsEditor && document.getElementById("patrolModal")?.hidden !== false) { closeRoomsEditor(); e.stopImmediatePropagation(); }
    }, true);
  }
  roomsEditor = { id, tool: roomsEditor?.tool ?? "lair" };
  if (state.tutorial) state.tutorial.rooms = true;
  root.hidden = false;
  render();
  root.querySelector(".roomGrid button:not(:disabled)")?.focus({ preventScroll: true });
}

function closeRoomsEditor() {
  roomsEditor = null;
  const root = document.getElementById("roomsModal");
  if (root) root.hidden = true;
  render();
}

function roomsClick(e) {
  const root = document.getElementById("roomsModal");
  if (e.target === root || e.target.closest('[data-rooms="close"]')) { closeRoomsEditor(); return; }
  const d = roomsEditor && state.dungeons.find((d) => d.id === roomsEditor.id);
  if (!d) return;
  const tool = e.target.closest("[data-room-tool]");
  if (tool) { roomsEditor.tool = tool.dataset.roomTool; renderRoomsEditor(); return; }
  const cell = e.target.closest("[data-room-cell]");
  if (cell) {
    const result = CompanyCore.placeRoom(state, d.id, Number(cell.dataset.roomCell), roomsEditor.tool);
    if (!result.ok) { addLog(result.message); render(); return; }
    if (result.changed) { playSound(roomsEditor.tool === "" ? "pop" : "coin"); render(); }
    return;
  }
  if (e.target.closest('[data-rooms="entrance"]')) {
    const result = CompanyCore.widenEntrance(state, d.id); addLog(result.message); if (result.ok) playSound("coin"); render(); return;
  }
  if (e.target.closest('[data-rooms="reset"]')) {
    if (!window.confirm("ダンジョンの中を最初の形にもどしますか？（ワナの素材はもどりません）")) return;
    const result = CompanyCore.resetRooms(state, d.id); addLog(result.message); render(); return;
  }
  if (e.target.closest('[data-rooms="peek"]')) {
    openPatrol(`${d.name}の巡回：来月の予想`, patrolInput(d, forecastMonth(d)), "今の形と準備で営業したときの予想です（実際は少し変わります）。");
  }
}

// 冒険者を歩かせた予想から、次に何をすればよいかを一言で返す
function roomsAdvice(d, stats, f) {
  if (!stats.ok) return { tone: "bad", text: stats.problem + "。道は上下左右にとなりあったマスでつながります。" };
  if (!totalGarrison(d)) return { tone: "info", text: "形はOK。魔物を置くと、冒険者が歩いて戦います。" };
  if (f.mood.cause === "defeated") return { tone: "bad", text: "こわすぎ！ 魔物部屋かワナを減らすか、奥に置こう。" };
  if (f.mood.score < 70 && f.mood.cause === "stressed") return { tone: "warn", text: `ストレスで帰る人が多い。${stats.entranceWide ? "" : "入口を広げる・"}広い通路にかえる・たいまつで明るくしよう。` };
  if (f.mood.score < 70 && f.mood.cause === "bored") return { tone: "warn", text: "ものたりない人が多い。魔物部屋を足すか、見る所（道）をふやそう。" };
  if (f.mood.score < 70) return { tone: "warn", text: "もう少し。帰り方のバランスを見て直そう。" };
  return { tone: "good", text: "ちょうどいい！ 来月の様子を「のぞいてみる」で確かめよう。" };
}

function renderRoomsEditor() {
  if (typeof document === "undefined" || !roomsEditor) return;
  const root = document.getElementById("roomsModal");
  const d = state.dungeons.find((d) => d.id === roomsEditor.id);
  if (!root || !d) { if (root) root.hidden = true; roomsEditor = null; return; }
  const grid = CompanyCore.roomsOf(d), stats = CompanyCore.roomStats(d), comfort = CompanyCore.roomComfort(d), f = forecastBattle(d), N = CompanyCore.ROOM_GRID;
  const locked = Boolean(state.outcome || state.settlement);
  const reach = new Set();
  // 入口からつながっているマス（表示用）
  { const open = (i) => i % N < stats.cols && Math.floor(i / N) < stats.rows && grid[i] !== ""; const q = [0]; reach.add(0);
    for (let k = 0; k < q.length; k++) { const i = q[k], x = i % N; for (const n of [x > 0 ? i - 1 : -1, x < N - 1 ? i + 1 : -1, i - N, i + N]) if (n >= 0 && n < N * N && open(n) && !reach.has(n)) { reach.add(n); q.push(n); } } }
  document.getElementById("roomsTitle").textContent = `${d.name}の中を作る`;
  const tools = ROOM_TOOLS.map((tool) => {
    const info = roomToolInfo(tool), active = roomsEditor.tool === tool.id;
    return `<button class="roomTool${active ? " active" : ""}" data-room-tool="${tool.id}" aria-pressed="${active}" title="${info.hint}">${uiIcon(tool.icon)}<span>${info.name}</span>${info.cost ? `<small>素材${info.cost}</small>` : ""}</button>`;
  }).join("");
  const cells = grid.map((part, i) => {
    const x = i % N, y = Math.floor(i / N), usable = x < stats.cols && y < stats.rows;
    if (!usable) return `<button class="roomCell lockedCell" disabled aria-label="まだ掘れないマス（広げると使える）"></button>`;
    const name = part === "entrance" ? "入口" : part ? CompanyCore.roomParts[part].name : "岩";
    const cut = part && !reach.has(i), dark = part && i !== 0 && !comfort.lit[i];
    return `<button class="roomCell room-${part || "rock"}${cut ? " cutOff" : ""}${dark ? " darkCell" : ""}" data-room-cell="${i}" ${locked || i === 0 ? "disabled" : ""} aria-label="${x + 1}列${y + 1}段：${name}${dark ? "（くらい）" : ""}${cut ? "（つながっていない）" : ""}">${part ? uiIcon(ROOM_ICON[part]) : ""}<span>${part ? name : ""}</span>${dark ? `<i class="darkMark">${uiIcon("moon")}</i>` : ""}</button>`;
  }).join("");
  const advice = roomsAdvice(d, stats, f);
  const ready = stats.ok && totalGarrison(d);
  const facts = [
    ["予想満足度", ready ? `${f.satisfaction}（${f.mood.label}）` : "―"],
    ["1マスのストレス", stats.ok ? stats.stressPerStep.toFixed(1) : "―"],
    ["くらいマス", `${stats.dark}`],
    ["入口", stats.entranceWide ? "広い" : "せまい"],
    ["ボスまで", stats.bossDist >= 0 ? `${stats.bossDist}マス` : "―"],
    ["魔物部屋・ワナ", `${stats.lairs}・${stats.traps}`],
  ].map(([k, v]) => `<div><span>${k}</span><b>${v}</b></div>`).join("");
  document.getElementById("roomsBody").innerHTML = `
    <p class="roomsLead">パーツをえらんで、マスを押して置こう。入口からボス部屋と宝部屋まで道をつなげると営業できます。せまい道・くらい道（🌙）は冒険者のストレスになります。</p>
    ${locked ? '<p class="roomsAdvice warn">月末の確認中は変えられません。</p>' : ""}
    <div class="roomTools" role="toolbar" aria-label="置くパーツ">${tools}</div>
    <div class="roomsMain">
      <div class="roomGrid" style="--room-cols:${N}">${cells}</div>
      <div class="roomsSide">
        <p class="roomsAdvice ${advice.tone}">${advice.text}</p>
        ${ready ? outcomeBarHTML(f.counts) : ""}
        <div class="roomFacts">${facts}</div>
        <p class="hint">広さ ${stats.cols}×${stats.rows}マス。店を広げる・階を増やすと、使えるマスが増えます。素材 ${state.material}</p>
        <div class="actionRow"><button data-rooms="peek" ${stats.ok && totalGarrison(d) ? "" : "disabled"}>${uiIcon("castle")}のぞいてみる</button>${stats.entranceWide ? "" : `<button data-rooms="entrance" ${locked || state.material < CompanyCore.ENTRANCE_COST ? "disabled" : ""}>${uiIcon("door")}入口を広げる 素材${CompanyCore.ENTRANCE_COST}</button>`}<button class="quietAction" data-rooms="reset" ${locked ? "disabled" : ""}>最初の形にもどす</button></div>
      </div>
    </div>`;
}
