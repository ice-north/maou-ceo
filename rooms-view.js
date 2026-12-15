"use strict";

// ダンジョンの中を作る画面。方眼紙（小20・中30・大40マス四方）に入口と床（細い通路・広げた部屋）を掘り、たいまつ・魔物の巣・ワナ・ボス・宝箱を置く。
// 方眼紙は canvas に描く（最大2500マス）。床・抜け道・けすはドラッグでまとめて塗れる（指でもマウスでも）。
// 拡大・縮小と「うごかす」で広い方眼紙を見て回れる。「人の流れ」で、冒険者がよく通る所と引き返した所が見える。
// 判定と居心地は CompanyCore.roomStats / roomComfort / placeRoom（DOMなし）、冒険者の動きは DungeonSim。ここは表示と操作だけ。
const ROOM_TOOLS = [
  { id: "path", icon: "path", name: "掘る", hint: "掘ると床になる（ドラッグでまとめて掘れる）。通路も部屋も同じ「掘る」で作る：1マス幅に掘ると細い通路（せまくてストレスがたまる）、2×2より広く掘ると部屋（歩きやすい）" },
  { id: "entrance", icon: "door" },
  { id: "torch", icon: "torch" },
  { id: "lair", icon: "monster" },
  { id: "guard", icon: "guard" },
  { id: "tunnel", icon: "tunnel" },
  { id: "trap", icon: "trap" },
  { id: "pit", icon: "pit" },
  { id: "spring", icon: "spring" },
  { id: "secret", icon: "secret" },
  { id: "key", icon: "key" },
  { id: "door", icon: "door" },
  { id: "bench", icon: "bench" },
  { id: "decor", icon: "decor" },
  { id: "sign", icon: "sign" },
  { id: "boss", icon: "crown" },
  { id: "treasure", icon: "chest" },
  { id: "", icon: "eraser", name: "けす", hint: "マスを岩にもどす" },
  { id: "move", icon: "move", name: "うごかす", hint: "方眼紙を動かして見る（掘らない）" },
];
const PAINT_TOOLS = ["path", "tunnel", ""];
// パーツの欄は、使いみちごとにまとめて、絵で見せる
const TOOL_GROUPS = [
  { name: "掘る", tools: ["path", "entrance", "", "move"] },
  { name: "置く", tools: ["treasure", "boss", "torch"] },
  { name: "魔物", tools: ["lair", "guard", "tunnel"] },
  { name: "いごこち", tools: ["spring", "bench", "decor", "sign"] },
  { name: "しかけ", tools: ["trap", "pit", "secret", "key", "door"] },
];
const TOOL_ART = { entrance: "room_entrance", torch: "room_torch", lair: "room_lair", guard: "room_guard", tunnel: "room_tunnel", trap: "room_trap", pit: "room_pit", spring: "room_spring", secret: "room_secret", key: "room_key", door: "room_door", bench: "room_bench", decor: "room_decor", sign: "room_sign", boss: "room_boss", treasure: "room_chest" };
function toolArtHTML(tool, kind) {
  const floor = `art/room_floor_${kind}.png`, wall = `art/room_wall_${kind}.png`;
  if (tool.id === "path") return `<span class="partArt dig" style="background-image:url(${floor}),url(${floor}),url(${wall});background-size:34% 100%,76% 50%,cover;background-position:30% 0,100% 100%,0 0"></span>`;
  if (tool.id === "" || tool.id === "move") return `<span class="partArt icon">${uiIcon(tool.icon)}</span>`;
  return `<span class="partArt" style="background-image:url(art/${TOOL_ART[tool.id]}.png),url(${floor})"></span>`;
}
const ROOM_ZOOMS = [6, 10, 16, 24];
const ROOM_COLORS = { path: "#6a5a46", torch: "#8a7656", lair: "#3d4a6c", trap: "#7a3d33", boss: "#5b3374", treasure: "#8a6d22", entrance: "#2f7a5a", spring: "#2f6f8a", secret: "#5a4c3c", pit: "#1c1414", key: "#8a7656", door: "#6b4a2a", guard: "#3d4a6c", bench: "#8a7656", decor: "#8a7656", sign: "#6a5a46", tunnel: "#3a2550" };
const FLOW_COLORS = { satisfied: "#38b071", pinch: "#e09a2e", stressed: "#b070f0", bored: "#a8b2c4", defeated: "#e8503c" };
let roomsEditor = null, roomsPaint = null;

// 元にもどす・さっきとくらべる：置く前の形と、そのときの予想を覚えておく（ひと操作ずつ、最大30回）
const ROOM_HISTORY = 30;
function roomsSummary(d) {
  const stats = CompanyCore.roomStats(d), ready = stats.ok && totalGarrison(d) > 0;
  const f = ready ? forecastBattle(d) : null, rating = CompanyCore.roomRating(d), n = f ? f.sim.visitors || 1 : 1;
  return { ready, satisfaction: f ? f.satisfaction : null, defeated: f ? Math.round(f.counts.defeated / n * 100) : null, stressed: f ? Math.round(f.counts.stressed / n * 100) : null, score: stats.ok ? rating.score : null };
}
function roomsBegin(d) { return { rooms: [...d.rooms], material: state.material, summary: roomsSummary(d) }; }
function roomsCommit(d, before) {
  if (!before || d.rooms.every((v, i) => v === before.rooms[i])) return;
  roomsEditor.history.push({ rooms: before.rooms, spent: Math.max(0, before.material - state.material), summary: before.summary });
  if (roomsEditor.history.length > ROOM_HISTORY) roomsEditor.history.shift();
  roomsEditor.compare = before.summary;
  if (roomsEditor.issues) roomsEditor.issues.stale = true;
  roomsEditor.focus = -1;
}
function roomsUndo(d) {
  const last = roomsEditor.history.pop();
  if (!last) return;
  const result = CompanyCore.undoRooms(state, d.id, last.rooms, last.spent);
  addLog(result.message);
  if (!result.ok) { roomsEditor.history = []; roomsEditor.compare = null; }
  else { playSound("pop"); if (roomsEditor.issues) roomsEditor.issues.stale = true; roomsEditor.compare = roomsEditor.history.length ? roomsEditor.history[roomsEditor.history.length - 1].summary : null; }
  render();
}
// さっき（ひとつ前の形）とくらべて、よくなった・悪くなったを矢印で見せる
function roomsDeltaHTML(d) {
  const before = roomsEditor.compare, now = roomsSummary(d);
  if (!before) return "";
  const rows = [["満足度", "satisfaction", 1, ""], ["形の評価", "score", 1, "点"], ["倒れる人", "defeated", 0, "%"], ["ストレスで帰る人", "stressed", -1, "%"]].map(([label, key, good, unit]) => {
    if (before[key] === null || now[key] === null) return "";
    const diff = now[key] - before[key];
    // good：1＝ふえるとよい、-1＝へるとよい、0＝どちらともいえない（魂はふえるが、こわすぎは困る）
    const tone = !diff ? "same" : good === 0 ? "info" : diff * good > 0 ? "up" : "down";
    return `<span class="delta ${tone}">${label}<b>${diff > 0 ? "▲" : diff < 0 ? "▼" : "→"}${diff ? Math.abs(diff) + unit : ""}</b></span>`;
  }).join("");
  return rows ? `<div class="roomDelta"><small>さっきの形とくらべると</small>${rows}</div>` : "";
}
// 冒険者のタイプごとに、満足して帰った割合
function roomsTypesHTML(f) {
  const theme = CompanyCore.monthTheme(state);
  return `<div class="roomTypes"><small>お客さんの好み（満足して帰った割合）</small>${DungeonSim.TYPE_IDS.map((t) => {
    const c = f.sim.byType[t], total = DungeonSim.OUTCOMES.reduce((n, k) => n + c[k], 0), pct = total ? Math.round(c.satisfied / total * 100) : 0;
    return `<div class="roomType type-${t}${theme.id === t ? " themed" : ""}"><span>${DungeonSim.TYPES[t].name}</span><i style="--pct:${pct}%"></i><b>${total ? pct + "%" : "―"}</b></div>`;
  }).join("")}<p class="hint">${theme.mix ? `今月のお題「${theme.name}」：${theme.hint}。` : "宝さがし＝宝箱と中身、腕だめし＝魔物の巣、探検ずき＝広い道とバイパス（行き止まりが大きらい）が好き。"}</p></div>`;
}

// 住みごこちチェック：人が家を快適と感じるものを、ダンジョンの形から数える（CompanyCore.roomComfort）
function roomsComfortHTML(d, stats) {
  const f = CompanyCore.roomComfort(d).factors;
  const rows = [
    [f.thin ? f.wide / f.thin >= 0.3 : false, "広い通路（2マス幅）", f.thin ? `${f.wide}/${f.thin}マス` : "―", "通路を2マス幅にすると歩きやすく、ワナや魔物もよけやすい"],
    [!f.cramped, "せまい所", `${f.cramped}マス`, "たいまつや宝箱のまわりを2×2より広く掘ると、きゅうくつでない"],
    [f.corners <= 4, "死角（細道のまがり角）", `${f.corners}マス`, "見通しが悪く、物かげから魔物が不意打ちしてくる。広い通路やまっすぐな道は見通しがよい"],
    [stats.dark <= stats.cells * 0.3, "くらいマス", `${stats.dark}マス`, "たいまつで明るく"],
    [f.noisy <= 6, "うるさい所（魔物の近く）", `${f.noisy}マス`, "魔物の巣や見張りのまわり2マスは落ちつかない"],
    [f.calm > 0, "やすらぐ所（泉・かざりの近く）", `${f.calm}マス`, "回復の泉やかざりのまわりはほっとする"],
    [stats.benches + stats.decors + stats.signs > 0, "休けい所・かざり・道しるべ", `${stats.benches}・${stats.decors}・${stats.signs}`, "長い道に休けい所、分かれ道に道しるべ"],
  ];
  return `<div class="roomComfort"><small>住みごこちチェック</small><ul>${rows.map(([ok, label, value, hint]) => `<li class="${ok ? "good" : "warn"}" title="${hint}"><i>${ok ? "○" : "△"}</i><span>${label}</span><b>${value}</b></li>`).join("")}</ul><p class="hint">△の所を直すと、ストレスで帰る人がへります。「いごこち」で方眼紙の色を見よう。</p></div>`;
}

// むずかしさ：やさしい＝人がたくさん来て満足しやすい。むずかしい＝強い冒険者が来て、いい魂がとれやすい（来る人は少しへる）
function roomsDangerHTML(d) {
  const r = CompanyCore.roomDanger(d), next = CompanyCore.DANGER_STEPS.find((v) => v > r.score);
  const effect = r.levelBonus ? `強い冒険者がLv+${r.levelBonus}で来て、銀・金・虹の魂がとれやすい。こわがって来る人は×${r.visitorFactor.toFixed(2)}。` : `${next - r.score}点でむずかしくなり、強い冒険者（Lv+1）が来るようになる。`;
  return `<div class="roomDanger"><p><span>むずかしさ</span><b class="danger-${r.levelBonus}">${r.label}</b><small>${r.score}点</small></p>
    <ul>${r.parts.map((p) => `<li><span>${p.label}</span><meter min="0" max="${p.max}" value="${p.points}"></meter><b>${p.points}/${p.max}</b></li>`).join("")}</ul>
    <p class="hint">${effect}やさしくするとお客さんが満足しやすく、むずかしくすると強い冒険者を狩れる。どちらにするかは社長しだい。</p></div>`;
}

function roomsDungeon() { return roomsEditor && state.dungeons.find((d) => d.id === roomsEditor.id); }
function roomsLocked() { return Boolean(state.outcome || state.settlement); }

// 1マスに今のパーツを置く。ドラッグ中は方眼紙だけ描き直し、指をはなしたら全体を描き直す
function roomsApply(index, painting) {
  const d = roomsDungeon();
  if (!d) return false;
  const result = CompanyCore.placeRoom(state, d.id, index, roomsEditor.tool);
  if (!result.ok) {
    // なぞっている途中で入口を通っても止めない
    // 岩や廃墟の壁もとばして、なぞり続けられるようにする
    if (painting && (d.rooms[index] === "entrance" || d.rocks.includes(index) || (d.kind === "ruin" && (d.rooms[index] === "" || roomsEditor.tool === "")))) return true;
    addLog(result.message); roomsPaint = null; render(); return false;
  }
  if (result.changed) {
    if (!painting || !roomsPaint?.sounded) { playSound(roomsEditor.tool === "" ? "pop" : "coin"); if (roomsPaint) roomsPaint.sounded = true; }
    // 入口を置いたら、そのまま通路を掘れるようにする
    if (roomsEditor.tool === "entrance") roomsEditor.tool = "path";
    if (painting) { roomsPaint.changed = true; drawRoomsCanvas(); } else { roomsCommit(d, roomsEditor.pending); roomsEditor.pending = null; render(); }
  }
  return true;
}
// a から b まで、上下左右だけで進むマスの列（a は入れない）。速くなぞっても道がとぎれない
function roomsLine(a, b) {
  const N = CompanyCore.GRID_W, list = [];
  let x = a % N, y = Math.floor(a / N);
  const bx = b % N, by = Math.floor(b / N);
  while (x !== bx || y !== by) {
    if (Math.abs(bx - x) >= Math.abs(by - y)) x += Math.sign(bx - x); else y += Math.sign(by - y);
    list.push(y * N + x);
  }
  return list;
}
function roomsCellAt(e) {
  const canvas = document.getElementById("roomCanvas"), r = canvas.getBoundingClientRect(), z = ROOM_ZOOMS[roomsEditor.zoom], area = CompanyCore.roomArea(roomsDungeon());
  const k = stageScale(), x = Math.floor((e.clientX - r.left) / k / z), y = Math.floor((e.clientY - r.top) / k / z);
  return x >= 0 && y >= 0 && x < area.cols && y < area.rows ? y * CompanyCore.GRID_W + x : -1;
}
function roomsPointerDown(e) {
  if (!roomsEditor || e.target.id !== "roomCanvas" || e.button > 0) return;
  e.preventDefault();
  e.target.focus({ preventScroll: true });
  e.target.setPointerCapture?.(e.pointerId);
  roomsEditor.keyboard = false;
  if (roomsEditor.trial && roomsEditor.tool !== "move") { roomsTrialStop(true); return; }
  if (roomsEditor.tool === "move") { roomsPaint = { pan: true, x: e.clientX, y: e.clientY }; return; }
  if (roomsLocked()) return;
  const index = roomsCellAt(e);
  if (index < 0) return;
  roomsEditor.cursor = index;
  const before = roomsBegin(roomsDungeon());
  if (PAINT_TOOLS.includes(roomsEditor.tool)) { roomsPaint = { last: index, sounded: false, changed: false, before }; roomsApply(index, true); }
  else { roomsEditor.pending = before; roomsApply(index, false); }
}
function roomsPointerMove(e) {
  if (!roomsPaint) return;
  if (roomsPaint.pan) {
    const wrap = document.querySelector(".roomCanvasWrap");
    wrap.scrollLeft -= (e.clientX - roomsPaint.x) / stageScale(); wrap.scrollTop -= (e.clientY - roomsPaint.y) / stageScale();
    roomsPaint.x = e.clientX; roomsPaint.y = e.clientY; return;
  }
  const index = roomsCellAt(e);
  if (index < 0 || index === roomsPaint.last) return;
  for (const cell of roomsLine(roomsPaint.last, index)) { if (!roomsApply(cell, true)) return; }
  if (roomsPaint) roomsPaint.last = index;
}
function roomsPointerUp() {
  if (!roomsPaint) return;
  const changed = roomsPaint.changed, before = roomsPaint.before;
  roomsPaint = null;
  if (changed) { const d = roomsDungeon(); if (d) roomsCommit(d, before); render(); }
}
// キーボード：矢印でマスを選び、Enter・スペースで置く。＋・−で拡大・縮小
function roomsKey(e) {
  if (!roomsEditor || e.target.id !== "roomCanvas") return;
  const N = CompanyCore.GRID_W, move = { ArrowLeft: [-1, 0], ArrowRight: [1, 0], ArrowUp: [0, -1], ArrowDown: [0, 1] }[e.key];
  if (move) {
    e.preventDefault();
    const area = CompanyCore.roomArea(roomsDungeon()), c = roomsEditor.cursor, x = Math.max(0, Math.min(area.cols - 1, c % N + move[0])), y = Math.max(0, Math.min(area.rows - 1, Math.floor(c / N) + move[1]));
    roomsEditor.cursor = y * N + x; roomsEditor.keyboard = true; drawRoomsCanvas(); roomsScrollTo(roomsEditor.cursor, false); return;
  }
  if (e.key === "Enter" || e.key === " ") { e.preventDefault(); roomsEditor.keyboard = true; if (roomsEditor.tool !== "move" && !roomsLocked()) { roomsEditor.pending = roomsBegin(roomsDungeon()); roomsApply(roomsEditor.cursor, false); } else drawRoomsCanvas(); return; }
  if ((e.ctrlKey || e.metaKey) && e.key.toLowerCase() === "z") { e.preventDefault(); if (!roomsLocked()) roomsUndo(roomsDungeon()); return; }
  if (e.key === "+" || e.key === "=") { e.preventDefault(); roomsZoom(1); }
  if (e.key === "-") { e.preventDefault(); roomsZoom(-1); }
}

// 作り方ごとの説明：洞くつ＝岩と暗さ、塔＝自由で明るく豪華、廃墟＝形は決まっていて内装だけ
// まだ何も掘っていないときは、まず小さな一本道をすすめる
function beginnerTip(d) {
  return `はじめてなら、入口→宝の部屋→ボスの部屋の小さな一本道がおすすめ。開店したばかりのダンジョンには、Lv1の初心者がやって来ます。`;
}
function roomsLead(d) {
  const open = roomsToolOpen, tricks = ["secret", "pit", "key", "guard"].filter(open).map((id) => CompanyCore.roomParts[id].name);
  const common = `冒険者は入口から流れこみ、まだ見ていない所と宝箱を目ざして歩きます。${tricks.length ? `${tricks.join("・")}で、冒険者の歩き方を変えられます。` : ""}ぐるっと回れる道（バイパス）・たくさんの宝箱${open("torch") ? "・明るい道" : ""}は評価が上がり、長すぎる通路や広すぎる部屋は下がります。`;
  const light = open("torch") ? "たいまつで明るくしよう。" : "暗いと冒険者はストレスを感じます。";
  if (d.kind === "ruin") return `廃墟は壁がこわせないので、新しく掘ることはできません。床の上のパーツだけ置きかえられます。${common}`;
  if (d.kind === "tower") return `塔は岩がなく、好きな形に組めます。中はぜんぶ明るく、豪華なので冒険者が見て回るのを楽しみます。入口からボスの部屋までつなげて、宝箱も置こう（ドラッグでまとめて作れる）。${common}`;
  return `洞くつは暗いので、${light}灰色のかたい岩は掘れないので、よけて「掘る」で道を作ろう。1マス幅は通路、広く掘れば部屋になる（ドラッグでまとめて掘れる）。入口からボスの部屋までつなげて、宝箱も置こう。${common}`;
}

// まだ使えないパーツ（ミルカとの会話でふえる）は、パーツの欄に出さない。「けす」と「うごかす」はいつでも
function roomsToolOpen(id) { return id === "" || id === "move" || CompanyCore.partUnlocked(state, id); }
// まだ使えないパーツの名前が入った言葉は出さない（形の評価のヒントなど）
function roomsLockedWords(text) { return Object.entries(CompanyCore.roomParts).some(([id, p]) => !CompanyCore.partUnlocked(state, id) && text.includes(p.name)); }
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
    root.addEventListener("pointerdown", roomsPointerDown);
    root.addEventListener("pointermove", roomsPointerMove);
    root.addEventListener("keydown", roomsKey);
    document.addEventListener("pointerup", roomsPointerUp);
    document.addEventListener("pointercancel", roomsPointerUp);
    document.addEventListener("keydown", (e) => {
      if (e.key === "Escape" && roomsEditor && document.getElementById("patrolModal")?.hidden !== false) { closeRoomsEditor(); e.stopImmediatePropagation(); }
    }, true);
  }
  const entrance = Math.max(0, CompanyCore.entranceOf(d.rooms));
  roomsEditor = { id, tool: CompanyCore.entranceOf(d.rooms) < 0 ? "entrance" : roomsEditor?.tool ?? "path", zoom: 2, fitZoom: true, flow: roomsEditor?.flow ?? false, comfort: roomsEditor?.comfort ?? false, cursor: entrance, keyboard: false, history: [], compare: null, pending: null, trial: null, issues: null, result: null, focus: -1 };
  document.getElementById("roomsBody").dataset.dungeon = "";
  if (state.tutorial) state.tutorial.rooms = true;
  root.hidden = false;
  render();
  document.getElementById("roomCanvas")?.focus({ preventScroll: true });
}

function closeRoomsEditor() {
  if (roomsEditor?.trial) cancelAnimationFrame(roomsEditor.trial.frame);
  roomsEditor = null; roomsPaint = null;
  const root = document.getElementById("roomsModal");
  if (root) root.hidden = true;
  render();
}

// 拡大・縮小しても、見ていた所の真ん中がずれないようにする
function roomsZoom(step) {
  const next = Math.max(0, Math.min(ROOM_ZOOMS.length - 1, roomsEditor.zoom + step));
  if (next === roomsEditor.zoom) return;
  const wrap = document.querySelector(".roomCanvasWrap"), z = ROOM_ZOOMS[roomsEditor.zoom];
  const cx = (wrap.scrollLeft + wrap.clientWidth / 2) / z, cy = (wrap.scrollTop + wrap.clientHeight / 2) / z;
  roomsEditor.zoom = next;
  renderRoomsEditor();
  const nz = ROOM_ZOOMS[next];
  wrap.scrollLeft = cx * nz - wrap.clientWidth / 2; wrap.scrollTop = cy * nz - wrap.clientHeight / 2;
}
// あるマスが見える所までスクロールする（center なら真ん中に）
function roomsScrollTo(index, center) {
  const wrap = document.querySelector(".roomCanvasWrap");
  if (!wrap) return;
  const N = CompanyCore.GRID_W, z = ROOM_ZOOMS[roomsEditor.zoom], x = (index % N + 0.5) * z, y = (Math.floor(index / N) + 0.5) * z;
  if (center || x < wrap.scrollLeft + z || x > wrap.scrollLeft + wrap.clientWidth - z) wrap.scrollLeft = x - wrap.clientWidth / 2;
  if (center || y < wrap.scrollTop + z || y > wrap.scrollTop + wrap.clientHeight - z) wrap.scrollTop = y - wrap.clientHeight / 2;
}
// 掘ったところ全体の真ん中を見せる
function roomsCenterOnDug(d) {
  const N = CompanyCore.GRID_W;
  let x0 = N, y0 = N, x1 = -1, y1 = -1;
  d.rooms.forEach((v, i) => { if (!v) return; const x = i % N, y = Math.floor(i / N); x0 = Math.min(x0, x); y0 = Math.min(y0, y); x1 = Math.max(x1, x); y1 = Math.max(y1, y); });
  if (x1 < 0) return;
  roomsScrollTo(Math.round((y0 + y1) / 2) * N + Math.round((x0 + x1) / 2), true);
}

function roomsClick(e) {
  const root = document.getElementById("roomsModal");
  if (e.target === root || e.target.closest('[data-rooms="close"]')) { closeRoomsEditor(); return; }
  const d = roomsDungeon();
  if (!d) return;
  const tool = e.target.closest("[data-room-tool]");
  if (tool) { roomsEditor.tool = tool.dataset.roomTool; renderRoomsEditor(); return; }
  const action = e.target.closest("[data-rooms]")?.dataset.rooms;
  if (action === "zoomIn") { roomsZoom(1); return; }
  if (action === "zoomOut") { roomsZoom(-1); return; }
  if (action === "flow") { roomsEditor.flow = !roomsEditor.flow; if (roomsEditor.flow) roomsEditor.comfort = false; renderRoomsEditor(); return; }
  if (action === "comfort") { roomsEditor.comfort = !roomsEditor.comfort; if (roomsEditor.comfort) roomsEditor.flow = false; renderRoomsEditor(); return; }
  if (action === "center") { roomsCenterOnDug(d); return; }
  if (action === "undo") { if (!roomsLocked()) roomsUndo(d); return; }
  if (action === "entrance") {
    const result = CompanyCore.widenEntrance(state, d.id); addLog(result.message); if (result.ok) playSound("coin"); render(); return;
  }
  if (action === "template") {
    const which = e.target.closest("[data-rooms]").dataset.template || "loop", t = CompanyCore.templates[which];
    if (d.rooms.some(Boolean) && !window.confirm(`今の形を消して、${t.name}の形にしますか？（素材${t.cost}。今まで使った素材はもどりません）`)) return;
    const before = roomsBegin(d), result = CompanyCore.templateRooms(state, d.id, which); addLog(result.message); if (result.ok) roomsCommit(d, before); if (result.ok) playSound("coin"); render(); roomsCenterOnDug(d); return;
  }
  if (action === "reset") {
    if (!window.confirm("全部うめて、真っ黒な方眼紙にもどしますか？（使った素材はもどりません）")) return;
    const before = roomsBegin(d), result = CompanyCore.resetRooms(state, d.id); addLog(result.message); if (result.ok) roomsCommit(d, before); render(); roomsCenterOnDug(d); return;
  }
  if (action === "trial") { if (CompanyCore.roomStats(d).ok && totalGarrison(d)) roomsTrialStart(d); return; }
  if (action === "trialStop") { roomsTrialStop(true); return; }
  if (action === "trialSpeed") { const t = roomsEditor.trial; if (t) { t.speed = t.speed === 1 ? 2 : t.speed === 2 ? 4 : 1; renderRoomsEditor(); } return; }
  if (action === "issue") {
    const issue = roomsEditor.issues?.list[Number(e.target.closest("[data-issue]").dataset.issue)];
    if (!issue) return;
    const tool = issueText(issue).tool;
    if (tool && ROOM_TOOLS.some((x) => x.id === tool)) roomsEditor.tool = tool;
    roomsEditor.focus = issue.cell; roomsEditor.cursor = issue.cell;
    renderRoomsEditor(); roomsScrollTo(issue.cell, true); return;
  }
}

// 冒険者を歩かせた予想から、次に何をすればよいかを一言で返す
function roomsAdvice(d, stats, f) {
  if (stats.entrance < 0) return { tone: "info", text: "まずは入口から。方眼紙のふちに入口を置き、「掘る」でボスまで道をつなげよう（広く掘れば部屋になる）。宝箱も置こう。" };
  if (!stats.ok) return { tone: "bad", text: stats.problem + "。道は上下左右にとなりあったマスでつながります。" };
  if (!totalGarrison(d)) return { tone: "info", text: "形はOK。魔物を置くと、冒険者が歩いて戦います。" };
  if (f.mood.cause === "defeated") return { tone: "bad", text: "こわすぎ！ 魔物の巣かワナを減らすか、奥に置こう。" };
  if (f.mood.score < 70 && f.mood.cause === "stressed") return { tone: "warn", text: `ストレスで帰る人が多い。「人の流れ」で引き返した所を見て、${stats.entranceWide ? "" : "入口を広げる・"}細い通路を2マス幅にする${roomsToolOpen("torch") ? "・たいまつで明るくする" : ""}${roomsToolOpen("bench") ? "・休けい所を置く" : ""}。「いごこち」で赤い所が見えます。` };
  if (f.mood.score < 70 && f.mood.cause === "bored") return { tone: "warn", text: `ものたりない人が多い。${roomsToolOpen("lair") ? "魔物の巣を足すか、" : "宝箱を足すか、"}見る所（部屋）をふやそう。` };
  if (f.mood.score < 70) return { tone: "warn", text: "もう少し。帰り方のバランスを見て直そう。" };
  if (f.sim.bossDown) return { tone: "warn", text: "ボスまで強い冒険者がたどり着いて、ボスが倒されそう。ボスを奥に置くか、魔物をふやそう。倒されると、しばらくお休みです。" };
  return { tone: "good", text: "ちょうどいい！ 来月の様子を「ためしに営業」で確かめよう。" };
}

// 入口からつながっているマス
function roomsReach(g) {
  const N = CompanyCore.GRID_W, start = CompanyCore.entranceOf(g), reach = new Uint8Array(g.length);
  if (start < 0) return reach;
  const q = [start]; reach[start] = 1;
  for (let k = 0; k < q.length; k++) { const i = q[k], x = i % N; for (const n of [x > 0 ? i - 1 : -1, x < N - 1 ? i + 1 : -1, i - N, i + N]) if (n >= 0 && n < g.length && g[n] && g[n] !== "tunnel" && !reach[n]) { reach[n] = 1; q.push(n); } }
  return reach;
}

// マスの中の小さな絵（canvas）。小さく縮めたときは色だけ
// 方眼紙の絵（art/room_*.png）。床・壁・岩はつなげてしきつめる（2マスで絵1枚）。置く物はマスの上に1枚
const ROOM_SPRITES = { entrance: "room_entrance", torch: "room_torch", lair: "room_lair", guard: "room_guard", trap: "room_trap", pit: "room_pit", spring: "room_spring", secret: "room_secret", key: "room_key", door: "room_door", bench: "room_bench", decor: "room_decor", sign: "room_sign", boss: "room_boss", treasure: "room_chest" };
const ROOM_TILES = { cave: { floor: "room_floor_cave", wall: "room_wall_cave" }, tower: { floor: "room_floor_tower", wall: "room_wall_tower" }, ruin: { floor: "room_floor_ruin", wall: "room_wall_ruin" } };
function roomPattern(ctx, name, z) {
  const img = artImage(name);
  if (!img) return null;
  const pattern = ctx.createPattern(img, "repeat");
  pattern.setTransform(new DOMMatrix().scale((2 * z) / img.naturalWidth));
  return pattern;
}
function roomArtSet(ctx, kind, z) {
  const tiles = ROOM_TILES[kind] || ROOM_TILES.cave;
  return { floor: roomPattern(ctx, tiles.floor, z), wall: roomPattern(ctx, tiles.wall, z), rock: roomPattern(ctx, "room_rock_cave", z) };
}
// 絵を読み終えたら方眼紙を描き直す（1回にまとめる）
let roomsArtRedraw = false;
artImageListeners.push((name) => {
  if (!/^room_/.test(name) || roomsArtRedraw || typeof requestAnimationFrame === "undefined") return;
  roomsArtRedraw = true;
  requestAnimationFrame(() => { roomsArtRedraw = false; if (roomsEditor) drawRoomsCanvas(); });
});

// 掘った所のふちの「盛り土」（RPGの自動タイルのように、壁に面した側だけにつける）。
// open：上下左右とななめのマスが歩けるか。narrow：細い通路（ふちが pad だけ内側）。
// でこぼこは方眼紙の上の位置から決めるので、となりのマスとつながる。塔は石の幅木でまっすぐ
const BANK_COLORS = {
  cave: { slope: "#6e5638", top: "#9c8058", dark: "#2e2216" },
  ruin: { slope: "#5a5248", top: "#857a6a", dark: "#26221e" },
  tower: { slope: "#3c3646", top: "#625a70", dark: "#1e1a24" },
};
// 盛り土の9スライス画像 art/room_bank_<作り方>.png（縦4段×横3列の同じ大きさの正方形。上の3段が9スライス＝
// 床を壁でかこんだときの 左上・上・右上／左・まん中・右／左下・下・右下、4段目の左が へこんだ角（4すみに小さな盛り土）。
// まん中と4段目の右2つは使わないので すきとおったままでよい）。1マスを4つに分け、たて・よこ・ななめの
// 3マスで それぞれの4分の1をえらぶ（RPGの自動タイルの形）ので、どんな形の部屋でもつなぎ目が合う。画像がなければ下の描き方
function drawBankSlices(ctx, img, x, y, z, open, narrow) {
  const pw = img.naturalWidth / 3, ph = img.naturalHeight / 4, pad = narrow ? Math.max(1, z * 0.22) : 0, cx = x + z / 2, cy = y + z / 2;
  for (const [sx, sy, v, h, dg] of [[-1, -1, "up", "left", "ul"], [1, -1, "up", "right", "ur"], [-1, 1, "down", "left", "dl"], [1, 1, "down", "right", "dr"]]) {
    const V = !open[v], H = !open[h];
    let col, row;
    if (V && H) { col = sx < 0 ? 0 : 2; row = sy < 0 ? 0 : 2; }
    else if (V) { col = 1; row = sy < 0 ? 0 : 2; }
    else if (H) { col = sx < 0 ? 0 : 2; row = 1; }
    else if (narrow || !open[dg]) { col = 0; row = 3; } // 細い通路は角の柱がいつも壁
    else continue;
    const x0 = sx < 0 ? x + (H ? pad : 0) : cx, x1 = sx < 0 ? cx : x + z - (H ? pad : 0);
    const y0 = sy < 0 ? y + (V ? pad : 0) : cy, y1 = sy < 0 ? cy : y + z - (V ? pad : 0);
    ctx.drawImage(img, col * pw + (sx < 0 ? 0 : pw / 2), row * ph + (sy < 0 ? 0 : ph / 2), pw / 2, ph / 2, x0, y0, x1 - x0, y1 - y0);
  }
}
function bankNoise(t) { return 0.55 * Math.sin(t * 2.3) + 0.3 * Math.sin(t * 5.1 + 1.1) + 0.15 * Math.sin(t * 11.3 + 2.3); }
function drawEarthBank(ctx, kind, x, y, z, open, narrow) {
  const sheet = typeof artImage === "function" ? artImage(`room_bank_${BANK_COLORS[kind] ? kind : "cave"}`) : null;
  if (sheet) { drawBankSlices(ctx, sheet, x, y, z, open, narrow); return; }
  const c = BANK_COLORS[kind] || BANK_COLORS.cave, smooth = kind === "tower", pad = narrow ? Math.max(1, z * 0.22) : 0;
  const b = narrow ? z * 0.15 : z * 0.34, steps = Math.max(4, Math.round(z / 2.5));
  const cx = x + z / 2, cy = y + z / 2, half = z / 2;
  // 4つの辺を「上の辺」として回して描く。along：その辺の向きの、方眼紙の上の位置（でこぼこ用）
  const sides = [
    ["up", 0, (u) => (cx + u) / z, ["left", "right"]],
    ["right", 90, (u) => (cy + u) / z + 37, ["up", "down"]],
    ["down", 180, (u) => (cx - u) / z + 71, ["right", "left"]],
    ["left", -90, (u) => (cy - u) / z + 113, ["down", "up"]],
  ];
  ctx.save();
  const base = ctx.getTransform();
  for (const [side, angle, along, [before, after]] of sides) {
    if (open[side]) continue;
    // 辺のはじ：となりも歩ける側は、マスのはしまで（となりの盛り土とつながる）
    const u0 = -half + (open[before] ? 0 : pad), u1 = half - (open[after] ? 0 : pad), top = -half + pad;
    if (u1 <= u0) continue;
    ctx.setTransform(base.multiply(new DOMMatrix().translate(cx, cy).rotate(angle)));
    // でこぼこの線（scale：山の高さに対する割合、phase：上の面はずらして自然に）
    const shape = (scale, phase, extra) => {
      ctx.beginPath(); ctx.moveTo(u0, top);
      for (let k = 0; k <= steps; k++) { const u = u0 + (u1 - u0) * k / steps, n = smooth ? 0 : bankNoise(along(u) + phase); ctx.lineTo(u, top + b * scale * (smooth ? 1 : 0.7 + 0.3 * n) + extra); }
      ctx.lineTo(u1, top); ctx.closePath();
    };
    ctx.fillStyle = "rgba(10,6,2,.30)"; shape(1, 0, b * 0.45); ctx.fill();   // 床に落ちる影
    ctx.fillStyle = c.slope; shape(1, 0, 0); ctx.fill();                       // 土の山のすそ
    ctx.fillStyle = c.top; shape(0.62, 0.6, 0); ctx.fill();                   // 山の上の明るい面
    ctx.fillStyle = c.dark; ctx.fillRect(u0, top, u1 - u0, Math.max(1, b * 0.14)); // 壁のきわは暗く
  }
  ctx.setTransform(base);
  // 外がわの角（上と左がどちらも壁）：2つの山がぶつかる所を丸くうめる
  for (const [a, bb, sx, sy] of [["up", "left", -1, -1], ["up", "right", 1, -1], ["down", "left", -1, 1], ["down", "right", 1, 1]]) {
    if (open[a] || open[bb]) continue;
    const ox = cx + sx * (half - pad), oy = cy + sy * (half - pad);
    // 角から内がわへ向く向きにそろえて、正方形から円をくりぬいた形（すみの丸み）をぬる
    ctx.setTransform(base.multiply(new DOMMatrix().translate(ox, oy).scale(-sx, -sy)));
    const fillet = (d, R, color) => {
      ctx.fillStyle = color; ctx.beginPath(); ctx.moveTo(0, 0); ctx.lineTo(d + R, 0); ctx.lineTo(d + R, d);
      ctx.arc(d + R, d + R, R, -Math.PI / 2, Math.PI, true); ctx.lineTo(0, d + R); ctx.closePath(); ctx.fill();
    };
    fillet(b * 0.6, b * 0.6, c.slope); fillet(b * 0.3, b * 0.38, c.top);
    const lip = Math.max(1, b * 0.14); ctx.fillStyle = c.dark; ctx.fillRect(0, 0, b * 1.3, lip); ctx.fillRect(0, 0, lip, b * 1.3);
    ctx.setTransform(base);
  }
  // 内がわの角：上と左が歩けて、ななめが壁（細い通路は角の柱がいつも壁）なら、角に小さな丸い盛り土
  for (const [a, bb, diag, sx, sy] of [["up", "left", "ul", -1, -1], ["up", "right", "ur", 1, -1], ["down", "left", "dl", -1, 1], ["down", "right", "dr", 1, 1]]) {
    if (!open[a] || !open[bb] || (!narrow && open[diag])) continue;
    const px = cx + sx * (half - pad), py = cy + sy * (half - pad), r = b * 0.85;
    const start = sx < 0 ? (sy < 0 ? 0 : -Math.PI / 2) : (sy < 0 ? Math.PI / 2 : Math.PI);
    const wedge = (rr, color) => { ctx.fillStyle = color; ctx.beginPath(); ctx.moveTo(px, py); ctx.arc(px, py, rr, start, start + Math.PI / 2); ctx.fill(); };
    wedge(r * 1.45, "rgba(10,6,2,.30)"); wedge(r, c.slope); wedge(r * 0.6, c.top);
  }
  ctx.restore();
}

// 壁の正面（ななめ上から見たときに見える、床のすぐ上の立ち上がり）。床のマスの上が壁のときだけ、上のマスに向かって描く。
// 洞くつは岩の地層、塔はれんが、廃墟はくずれたれんが。上のふちは明るく、下ほど暗い
const WALL_FACE = {
  cave: { face: "#4a3c30", line: "#2a2018", rim: "#8a7458", fleck: "#6e5c48" },
  ruin: { face: "#4e4840", line: "#26221e", rim: "#958a78", fleck: "#6a6258" },
  tower: { face: "#4a4458", line: "#221e2c", rim: "#8e86a2", fleck: "#5e5870" },
};
function drawWallFace(ctx, kind, x, y, z, open, narrow, wallArt, dim) {
  if (open.up) return;
  const c = WALL_FACE[kind] || WALL_FACE.cave, pad = narrow ? Math.max(1, z * 0.22) : 0, h = z * 0.5;
  const x0 = x + (open.left ? 0 : pad), x1 = x + z - (open.right ? 0 : pad), bottom = y + pad, top = bottom - h, w = x1 - x0;
  if (w <= 0) return;
  ctx.save();
  ctx.beginPath(); ctx.rect(x0, top, w, h); ctx.clip();
  ctx.fillStyle = wallArt || c.face; ctx.fillRect(x0, top, w, h);
  ctx.fillStyle = c.face; ctx.globalAlpha = wallArt ? 0.72 : 1; ctx.fillRect(x0, top, w, h); ctx.globalAlpha = 1;
  const lw = Math.max(1, z / 24), gx = x / z, gy = y / z;
  if (kind === "cave") {
    // でこぼこの地層のすじと、明るい石つぶ
    ctx.strokeStyle = c.line; ctx.lineWidth = lw;
    for (const [k, ph] of [[0.38, 0], [0.7, 3.1]]) { ctx.beginPath(); for (let t = 0; t <= 6; t++) { const px = x0 + w * t / 6, py = top + h * k + h * 0.08 * bankNoise((px / z) * 1.7 + ph + gy * 5); t ? ctx.lineTo(px, py) : ctx.moveTo(px, py); } ctx.stroke(); }
    ctx.fillStyle = c.fleck; for (let k = 0; k < 3; k++) { const u = (bankNoise(gx * 3.1 + k * 1.7 + gy) + 1) / 2, v = (bankNoise(gx * 2.3 + k * 2.9 + gy * 1.3) + 1) / 2; ctx.fillRect(x0 + w * u, top + h * (0.2 + 0.6 * v), lw * 2, lw * 1.5); }
  } else {
    // れんが：3段、1段ごとに半分ずらす。廃墟はところどころ欠けている
    const rows = 3, bh = h / rows, bw = z / 2;
    ctx.fillStyle = c.line;
    for (let r = 1; r < rows; r++) ctx.fillRect(x0, top + r * bh - lw / 2, w, lw);
    for (let r = 0; r < rows; r++) {
      const off = (r % 2) * bw / 2 + (Math.round(gy) % 2) * bw / 4;
      for (let bx = x - bw + off; bx < x + z; bx += bw) {
        ctx.fillStyle = c.line; ctx.fillRect(bx, top + r * bh, lw, bh);
        ctx.fillStyle = c.rim; ctx.globalAlpha = 0.28; ctx.fillRect(bx + lw, top + r * bh + lw / 2, bw - lw, lw); ctx.globalAlpha = 1;
        if (kind === "ruin" && bankNoise(bx / z * 4.7 + r * 2.3 + gy * 3.3) > 0.62) { ctx.fillStyle = c.line; ctx.globalAlpha = 0.85; ctx.fillRect(bx + bw * 0.2, top + r * bh + bh * 0.25, bw * 0.55, bh * 0.6); ctx.globalAlpha = 1; }
      }
    }
  }
  // 上ほど明るく、下ほど暗く（床ぎわのかげ）
  const grad = ctx.createLinearGradient(0, top, 0, bottom);
  grad.addColorStop(0, "rgba(255,236,200,.10)"); grad.addColorStop(0.55, "rgba(0,0,0,0)"); grad.addColorStop(1, "rgba(0,0,0,.5)");
  ctx.fillStyle = grad; ctx.fillRect(x0, top, w, h);
  // 上のふち（壁の上面との角）は明るい線
  ctx.fillStyle = c.rim; ctx.fillRect(x0, top, w, Math.max(1, lw * 1.4));
  ctx.fillStyle = "rgba(0,0,0,.45)"; ctx.fillRect(x0, top + Math.max(1, lw * 1.4), w, lw * 0.8);
  // 正面がとぎれる所（となりが壁、またはとなりの上が開いている）は、角のかげ
  const endW = Math.max(1, z * 0.08);
  if (!(open.left && !open.ul)) { ctx.fillStyle = "rgba(0,0,0,.4)"; ctx.fillRect(x0, top, endW, h); }
  if (!(open.right && !open.ur)) { ctx.fillStyle = "rgba(0,0,0,.4)"; ctx.fillRect(x1 - endW, top, endW, h); }
  if (dim) { ctx.fillStyle = "rgba(6,6,16,.42)"; ctx.fillRect(x0, top, w, h); }   // 明かりのとどかない所は暗く
  ctx.restore();
}

function drawRoomGlyph(ctx, part, x, y, z) {
  const sprite = ROOM_SPRITES[part] && artImage(ROOM_SPRITES[part]);
  if (sprite) { ctx.drawImage(sprite, x, y, z, z); return; }
  const cx = x + z / 2, cy = y + z / 2, s = z * 0.32;
  ctx.lineWidth = Math.max(1, z / 12);
  if (part === "torch") { ctx.fillStyle = "#6b4a22"; ctx.fillRect(cx - s * 0.15, cy, s * 0.3, s); ctx.fillStyle = "#ffcf6b"; ctx.beginPath(); ctx.arc(cx, cy - s * 0.2, s * 0.5, 0, 7); ctx.fill(); }
  if (part === "lair") { ctx.fillStyle = "#9fd08a"; ctx.beginPath(); ctx.arc(cx, cy + s * 0.2, s * 0.8, Math.PI, 0); ctx.lineTo(cx + s * 0.8, cy + s * 0.6); ctx.lineTo(cx - s * 0.8, cy + s * 0.6); ctx.fill(); ctx.fillStyle = "#20382f"; ctx.fillRect(cx - s * 0.4, cy, s * 0.22, s * 0.22); ctx.fillRect(cx + s * 0.18, cy, s * 0.22, s * 0.22); }
  if (part === "trap") { ctx.fillStyle = "#e8d6c0"; for (let k = -1; k <= 1; k++) { ctx.beginPath(); ctx.moveTo(cx + k * s * 0.7 - s * 0.3, cy + s * 0.6); ctx.lineTo(cx + k * s * 0.7, cy - s * 0.6); ctx.lineTo(cx + k * s * 0.7 + s * 0.3, cy + s * 0.6); ctx.fill(); } }
  if (part === "boss") { ctx.fillStyle = "#f0c75e"; ctx.beginPath(); ctx.moveTo(cx - s, cy + s * 0.6); ctx.lineTo(cx - s, cy - s * 0.5); ctx.lineTo(cx - s * 0.4, cy); ctx.lineTo(cx, cy - s * 0.8); ctx.lineTo(cx + s * 0.4, cy); ctx.lineTo(cx + s, cy - s * 0.5); ctx.lineTo(cx + s, cy + s * 0.6); ctx.fill(); }
  if (part === "treasure") { ctx.fillStyle = "#f0c75e"; ctx.strokeStyle = "#3a2a10"; ctx.fillRect(cx - s, cy - s * 0.5, s * 2, s * 1.3); ctx.strokeRect(cx - s, cy - s * 0.5, s * 2, s * 1.3); ctx.beginPath(); ctx.moveTo(cx - s, cy); ctx.lineTo(cx + s, cy); ctx.stroke(); }
  if (part === "secret") { ctx.strokeStyle = "rgba(255,240,220,.55)"; ctx.setLineDash([z / 8, z / 8]); ctx.strokeRect(cx - s, cy - s, s * 2, s * 2); ctx.setLineDash([]); ctx.fillStyle = "#f0e0c0"; ctx.fillRect(cx - s * 0.12, cy - s * 0.12, s * 0.24, s * 0.24); }
  if (part === "pit") { ctx.fillStyle = "#000"; ctx.beginPath(); ctx.ellipse(cx, cy, s * 0.95, s * 0.6, 0, 0, 7); ctx.fill(); ctx.strokeStyle = "#7a5a4a"; ctx.stroke(); }
  if (part === "key") { ctx.strokeStyle = "#f0c75e"; ctx.beginPath(); ctx.arc(cx - s * 0.4, cy, s * 0.4, 0, 7); ctx.moveTo(cx, cy); ctx.lineTo(cx + s, cy); ctx.lineTo(cx + s, cy + s * 0.4); ctx.stroke(); }
  if (part === "door") { ctx.fillStyle = "#3a2410"; ctx.fillRect(cx - s * 0.8, cy - s, s * 1.6, s * 2); ctx.fillStyle = "#f0c75e"; ctx.fillRect(cx - s * 0.2, cy - s * 0.1, s * 0.4, s * 0.4); }
  if (part === "guard") { ctx.fillStyle = "#9fd08a"; ctx.beginPath(); ctx.moveTo(cx, cy - s); ctx.lineTo(cx + s * 0.8, cy - s * 0.5); ctx.lineTo(cx + s * 0.7, cy + s * 0.3); ctx.lineTo(cx, cy + s); ctx.lineTo(cx - s * 0.7, cy + s * 0.3); ctx.lineTo(cx - s * 0.8, cy - s * 0.5); ctx.fill(); ctx.fillStyle = "#20382f"; ctx.fillRect(cx - s * 0.15, cy - s * 0.2, s * 0.3, s * 0.3); }
  if (part === "spring") { ctx.fillStyle = "#9fe3ff"; ctx.beginPath(); ctx.moveTo(cx, cy - s); ctx.quadraticCurveTo(cx + s * 0.9, cy + s * 0.1, cx, cy + s * 0.7); ctx.quadraticCurveTo(cx - s * 0.9, cy + s * 0.1, cx, cy - s); ctx.fill(); }
  if (part === "bench") { ctx.fillStyle = "#c08a4a"; ctx.fillRect(cx - s, cy - s * 0.1, s * 2, s * 0.35); ctx.fillRect(cx - s * 0.85, cy + s * 0.25, s * 0.25, s * 0.6); ctx.fillRect(cx + s * 0.6, cy + s * 0.25, s * 0.25, s * 0.6); ctx.fillRect(cx - s, cy - s * 0.7, s * 2, s * 0.25); }
  if (part === "decor") { ctx.fillStyle = "#e8e2f8"; ctx.beginPath(); ctx.arc(cx, cy - s * 0.45, s * 0.35, 0, 7); ctx.fill(); ctx.fillRect(cx - s * 0.3, cy - s * 0.15, s * 0.6, s * 0.6); ctx.fillStyle = "#b8a8d8"; ctx.fillRect(cx - s * 0.7, cy + s * 0.45, s * 1.4, s * 0.45); }
  if (part === "sign") { ctx.fillStyle = "#6b4a22"; ctx.fillRect(cx - s * 0.1, cy - s * 0.6, s * 0.2, s * 1.6); ctx.fillStyle = "#e0c088"; ctx.beginPath(); ctx.moveTo(cx - s * 0.8, cy - s * 0.8); ctx.lineTo(cx + s * 0.6, cy - s * 0.8); ctx.lineTo(cx + s, cy - s * 0.45); ctx.lineTo(cx + s * 0.6, cy - s * 0.1); ctx.lineTo(cx - s * 0.8, cy - s * 0.1); ctx.fill(); }
  if (part === "entrance") { ctx.strokeStyle = "#e8fff2"; ctx.strokeRect(cx - s * 0.6, cy - s, s * 1.2, s * 2); ctx.fillStyle = "#e8fff2"; ctx.fillRect(cx + s * 0.15, cy, s * 0.25, s * 0.25); }
}

// まわり8マスが歩けるか（隠し扉は壁に見えるので壁あつかい）
function roomsOpenAround(g, i) {
  const N = CompanyCore.GRID_W, col = i % N, row = Math.floor(i / N), rows = g.length / N;
  const ok = (dx, dy) => { const c = col + dx, r = row + dy; if (c < 0 || c >= N || r < 0 || r >= rows) return false; const p = g[r * N + c]; return CompanyCore.walkable(p) && p !== "secret"; };
  return { up: ok(0, -1), down: ok(0, 1), left: ok(-1, 0), right: ok(1, 0), ul: ok(-1, -1), ur: ok(1, -1), dl: ok(-1, 1), dr: ok(1, 1) };
}
function drawRoomsCanvas() {
  const d = roomsDungeon(), canvas = typeof document !== "undefined" && document.getElementById("roomCanvas");
  if (!d || !canvas) return;
  const N = CompanyCore.GRID_W, area = CompanyCore.roomArea(d), z = ROOM_ZOOMS[roomsEditor.zoom], dpr = Math.min(3, (window.devicePixelRatio || 1) * stageScale());
  const w = area.cols * z, h = area.rows * z;
  if (canvas.width !== Math.round(w * dpr) || canvas.height !== Math.round(h * dpr)) { canvas.width = Math.round(w * dpr); canvas.height = Math.round(h * dpr); canvas.style.width = `${w}px`; canvas.style.height = `${h}px`; }
  const ctx = canvas.getContext("2d");
  ctx.setTransform(dpr, 0, 0, dpr, 0, 0);
  const g = d.rooms, comfort = CompanyCore.roomComfort(d), reach = roomsReach(g);
  // 魔物が行ける所（抜け道もふくむ）。抜け道の先の巣や見張りは「つながっていない」の赤にしない
  const monsterReach = new Uint8Array(g.length);
  { const start = CompanyCore.entranceOf(g); if (start >= 0) { const q = [start]; monsterReach[start] = 1; for (let k = 0; k < q.length; k++) { const i = q[k], x = i % N; for (const n of [x > 0 ? i - 1 : -1, x < N - 1 ? i + 1 : -1, i - N, i + N]) if (n >= 0 && n < g.length && g[n] && !monsterReach[n]) { monsterReach[n] = 1; q.push(n); } } } }
  // 岩と方眼の線（10マスごとに少し太く）。大きく見ているときは壁・床・岩を絵でしきつめる
  const art = z >= 10 ? roomArtSet(ctx, d.kind, z) : {}, wallFill = art.wall || "#0b0908", wallShade = `rgba(6,4,4,${d.kind === "tower" ? 0.66 : 0.5})`;
  ctx.fillStyle = wallFill; ctx.fillRect(0, 0, w, h);
  if (art.wall) { ctx.fillStyle = wallShade; ctx.fillRect(0, 0, w, h); }
  ctx.lineWidth = 1;
  for (const [step, color] of [[1, z >= 10 ? "rgba(255,240,220,.07)" : null], [10, "rgba(255,240,220,.16)"]]) {
    if (!color) continue;
    ctx.strokeStyle = color; ctx.beginPath();
    for (let i = 0; i <= area.cols; i += step) { ctx.moveTo(i * z + 0.5, 0); ctx.lineTo(i * z + 0.5, h); }
    for (let i = 0; i <= area.rows; i += step) { ctx.moveTo(0, i * z + 0.5); ctx.lineTo(w, i * z + 0.5); }
    ctx.stroke();
  }
  // 洞くつのかたい岩（掘れない）は灰色のごつごつで見せる
  for (const i of d.rocks) {
    const x = (i % N) * z, y = Math.floor(i / N) * z;
    if (art.rock) { ctx.fillStyle = art.rock; ctx.fillRect(x, y, z, z); continue; }
    ctx.fillStyle = "#5d5650"; ctx.fillRect(x, y, z, z);
    ctx.fillStyle = "#857c73"; ctx.fillRect(x + z * 0.15, y + z * 0.15, z * 0.45, z * 0.35);
    ctx.fillStyle = "#3b3631"; ctx.fillRect(x + z * 0.5, y + z * 0.6, z * 0.4, z * 0.3);
  }
  // 入口を置くときは、置けるふちを光らせる
  if (roomsEditor.tool === "entrance") { const lw = Math.max(2, z / 4); ctx.strokeStyle = "rgba(240,199,94,.7)"; ctx.lineWidth = lw; ctx.strokeRect(lw / 2, lw / 2, w - lw, h - lw); }
  const pad = Math.max(1, z * 0.22);
  for (let i = 0; i < g.length; i++) {
    const part = g[i];
    if (!part || i % N >= area.cols || Math.floor(i / N) >= area.rows) continue;
    const x = (i % N) * z, y = Math.floor(i / N) * z;
    ctx.fillStyle = art.floor && part !== "secret" ? art.floor : part === "secret" && art.wall ? art.wall : ROOM_COLORS[part]; ctx.fillRect(x, y, z, z);
    // 1マス幅の床（2×2に広がっていない）は細い通路に見せる。広がった床は部屋
    const narrow = (part === "path" || part === "sign") && !comfort.easy[i];
    if (narrow) {
      // 通路は細く見せる（となりに床がない側を壁でふさぐ）
      const col = i % N; ctx.fillStyle = wallFill;
      if (i < N || !CompanyCore.walkable(g[i - N])) ctx.fillRect(x, y, z, pad);
      if (i >= g.length - N || !CompanyCore.walkable(g[i + N])) ctx.fillRect(x, y + z - pad, z, pad);
      if (col === 0 || !CompanyCore.walkable(g[i - 1])) ctx.fillRect(x, y, pad, z);
      if (col === N - 1 || !CompanyCore.walkable(g[i + 1])) ctx.fillRect(x + z - pad, y, pad, z);
      ctx.fillRect(x, y, pad, pad); ctx.fillRect(x + z - pad, y, pad, pad); ctx.fillRect(x, y + z - pad, pad, pad); ctx.fillRect(x + z - pad, y + z - pad, pad, pad);
    }
    // 絵のときは、上が壁なら壁の正面を立て、壁に面したふちに盛り土（掘った所が一段低く見える）
    if (art.floor && part !== "secret" && part !== "tunnel") drawWallFace(ctx, d.kind, x, y, z, roomsOpenAround(g, i), narrow, art.wall, part !== "entrance" && !comfort.lit[i]);
    if (art.floor && part !== "secret" && part !== "tunnel") drawEarthBank(ctx, d.kind, x, y, z, roomsOpenAround(g, i), narrow);
    if (part === "tunnel") {
      // 魔物の抜け道：岩の中の細い紫のすじ（冒険者には壁）
      ctx.fillStyle = wallFill; ctx.fillRect(x, y, z, z);
      if (art.wall) { ctx.fillStyle = wallShade; ctx.fillRect(x, y, z, z); }
      ctx.fillStyle = art.wall ? "#9a5ce0" : "#3a2550"; const t = Math.max(1, z * (art.wall ? 0.16 : 0.3)), col = i % N;
      if (art.wall) { ctx.shadowColor = "#b070ff"; ctx.shadowBlur = z * 0.5; }
      ctx.fillRect(x + (z - t) / 2, y + (z - t) / 2, t, t);
      if (col > 0 && g[i - 1] === "tunnel") ctx.fillRect(x, y + (z - t) / 2, z / 2, t);
      if (col < N - 1 && g[i + 1] === "tunnel") ctx.fillRect(x + z / 2, y + (z - t) / 2, z / 2, t);
      if (i >= N && g[i - N] === "tunnel") ctx.fillRect(x + (z - t) / 2, y, t, z / 2);
      if (i < g.length - N && g[i + N] === "tunnel") ctx.fillRect(x + (z - t) / 2, y + z / 2, t, z / 2);
      ctx.shadowBlur = 0;
      continue;
    }
    if (z >= 10) drawRoomGlyph(ctx, part, x, y, z);
    if (part !== "entrance" && !comfort.lit[i]) { ctx.fillStyle = "rgba(6,6,16,.42)"; ctx.fillRect(x, y, z, z); }
    if (!reach[i] && !(monsterReach[i] && (part === "lair" || part === "guard"))) { ctx.fillStyle = "rgba(255,90,70,.35)"; ctx.fillRect(x, y, z, z); }
  }
  // 巣の魔物がうろつく所（巣から6歩以内）を赤くうすく見せる
  const lairs = [];
  g.forEach((v, i) => { if (v === "lair" && monsterReach[i]) lairs.push(i); });
  if (lairs.length && !roomsPaint) {
    const dist = new Int8Array(g.length).fill(-1), q = [...lairs];
    lairs.forEach((i) => { dist[i] = 0; });
    for (let k = 0; k < q.length; k++) { const i = q[k], x = i % N; if (dist[i] >= DungeonSim.ROAM_RANGE) continue; for (const n of [x > 0 ? i - 1 : -1, x < N - 1 ? i + 1 : -1, i - N, i + N]) if (n >= 0 && n < g.length && g[n] && dist[n] < 0) { dist[n] = dist[i] + 1; q.push(n); } }
    ctx.fillStyle = "rgba(255,130,90,.10)";
    for (let i = 0; i < g.length; i++) if (dist[i] > 0 && reach[i]) ctx.fillRect((i % N) * z, Math.floor(i / N) * z, z, z);
  }
  // 見張りの魔物が見回る所（見張りから3歩以内）を青くうすく見せる
  const guards = [];
  g.forEach((v, i) => { if (v === "guard" && reach[i]) guards.push(i); });
  if (guards.length) {
    const dist = new Int8Array(g.length).fill(-1), q = [...guards];
    guards.forEach((i) => { dist[i] = 0; });
    for (let k = 0; k < q.length; k++) { const i = q[k], x = i % N; if (dist[i] >= 3) continue; for (const n of [x > 0 ? i - 1 : -1, x < N - 1 ? i + 1 : -1, i - N, i + N]) if (n >= 0 && n < g.length && g[n] && (reach[n] || g[n] === "tunnel") && dist[n] < 0) { dist[n] = dist[i] + 1; q.push(n); } }
    ctx.fillStyle = "rgba(110,170,255,.16)";
    for (let i = 0; i < g.length; i++) if (dist[i] > 0 && reach[i]) ctx.fillRect((i % N) * z, Math.floor(i / N) * z, z, z);
  }
  // いごこち：1歩ごとのストレスが少ない所は緑、多い所は赤。広い通路には白い点
  if (roomsEditor.comfort && !roomsPaint) {
    for (let i = 0; i < g.length; i++) {
      const v = comfort.stress[i];
      if (v === null || v === undefined || !g[i] || g[i] === "entrance") continue;
      const r = Math.min(1, v / 0.7);
      ctx.fillStyle = `rgba(${Math.round(60 + 190 * r)},${Math.round(200 - 140 * r)},80,.45)`;
      ctx.fillRect((i % N) * z, Math.floor(i / N) * z, z, z);
      if (comfort.blind[i] && z >= 10) { const cx = (i % N + 0.5) * z, cy = (Math.floor(i / N) + 0.5) * z, r2 = z * 0.22; ctx.fillStyle = "#ffd35a"; ctx.beginPath(); ctx.moveTo(cx, cy - r2); ctx.lineTo(cx + r2, cy + r2 * 0.8); ctx.lineTo(cx - r2, cy + r2 * 0.8); ctx.fill(); }
      if (comfort.easy[i] && z >= 10) { ctx.fillStyle = "rgba(255,255,255,.8)"; ctx.beginPath(); ctx.arc((i % N + 0.5) * z, (Math.floor(i / N) + 0.5) * z, Math.max(1.5, z * 0.08), 0, 7); ctx.fill(); }
    }
  }
  // 魔物のチーム：近く（4歩以内）で助け合う巣・見張りを点線でつなぐ
  const links = DungeonSim.teamLinks({ rooms: g, cols: area.cols, rows: area.rows });
  if (links.length && !roomsPaint) {
    ctx.strokeStyle = "rgba(160,220,140,.85)"; ctx.lineWidth = Math.max(1.5, z / 8); ctx.setLineDash([z / 4, z / 5]);
    for (const [a, b] of links) { ctx.beginPath(); ctx.moveTo((a % N + 0.5) * z, (Math.floor(a / N) + 0.5) * z); ctx.lineTo((b % N + 0.5) * z, (Math.floor(b / N) + 0.5) * z); ctx.stroke(); }
    ctx.setLineDash([]);
  }
  // 魔物の数：魔物の巣と見張りに、そこにいる魔物の数の札（魔物は持ち場に同じだけ分かれる）
  if (!roomsPaint && z >= 10) {
    const counts = CompanyCore.postMonsters(d), fs = Math.max(9, Math.round(z * 0.42));
    ctx.font = `bold ${fs}px sans-serif`; ctx.textAlign = "center"; ctx.textBaseline = "middle";
    for (const [cell, n] of Object.entries(counts)) {
      const c = Number(cell), label = `×${n}`, w = ctx.measureText(label).width + fs * 0.6, h = fs * 1.25;
      const cx = Math.min(area.cols * z - w / 2, (c % N + 0.85) * z), cy = Math.max(h / 2, Math.floor(c / N) * z + h * 0.1);
      ctx.fillStyle = n ? "rgba(26,16,34,.88)" : "rgba(90,30,30,.88)"; ctx.strokeStyle = n ? "#c9a85a" : "#e8806a"; ctx.lineWidth = 1.5;
      ctx.beginPath(); ctx.roundRect(cx - w / 2, cy - h / 2, w, h, h / 2); ctx.fill(); ctx.stroke();
      ctx.fillStyle = n ? "#fff3d8" : "#ffd0c0"; ctx.fillText(label, cx, cy + 1);
    }
    ctx.textBaseline = "alphabetic";
  }
  // 人の流れ：よく通る所ほど赤く、引き返した・倒れた所に印
  if (roomsEditor.flow && !roomsPaint) {
    const f = forecastBattle(d);
    if (CompanyCore.roomStats(d).ok && f.sim.adventurers.length) {
      const flow = DungeonSim.flow(f.sim);
      for (let i = 0; i < g.length; i++) {
        if (!flow.pass[i]) continue;
        const r = flow.pass[i] / flow.max;
        ctx.fillStyle = `rgba(255,${Math.round(220 - 170 * r)},60,${0.18 + 0.5 * r})`;
        ctx.fillRect((i % N) * z, Math.floor(i / N) * z, z, z);
      }
      const ends = new Map();
      for (const e of flow.ends) { const m = ends.get(e.cell) || {}; m[e.outcome] = (m[e.outcome] || 0) + 1; ends.set(e.cell, m); }
      for (const [cell, m] of ends) {
        const [outcome, count] = Object.entries(m).sort((a, b) => b[1] - a[1])[0];
        const rad = Math.max(2, z * (0.18 + 0.3 * Math.min(1, count / (f.sim.adventurers.length * 0.15))));
        ctx.fillStyle = FLOW_COLORS[outcome]; ctx.strokeStyle = "#140f18"; ctx.lineWidth = 1;
        ctx.beginPath(); ctx.arc((cell % N + 0.5) * z, (Math.floor(cell / N) + 0.5) * z, rad, 0, 7); ctx.fill(); ctx.stroke();
      }
    }
  }
  // 見つかった課題の札（番号）と、札から飛んだマスの印
  if (roomsEditor.issues && !roomsEditor.trial) {
    const r = Math.max(7, z * 0.42);
    ctx.globalAlpha = roomsEditor.issues.stale ? 0.45 : 1;
    roomsEditor.issues.list.forEach((issue, k) => {
      const cx = (issue.cell % N + 0.5) * z, cy = (Math.floor(issue.cell / N) + 0.5) * z - r * 0.6;
      ctx.fillStyle = "#1a1220"; ctx.fillRect(cx - 1, cy, 2, r * 1.4);
      ctx.beginPath(); ctx.arc(cx, cy, r, 0, 7); ctx.fillStyle = ISSUE_COLORS[issue.kind]; ctx.fill(); ctx.lineWidth = 2; ctx.strokeStyle = "#1a1220"; ctx.stroke();
      ctx.fillStyle = "#fff8e8"; ctx.font = `bold ${Math.round(r * 1.2)}px sans-serif`; ctx.textAlign = "center"; ctx.textBaseline = "middle"; ctx.fillText(String(k + 1), cx, cy + 1);
    });
    ctx.globalAlpha = 1; ctx.textBaseline = "alphabetic";
  }
  if (roomsEditor.focus >= 0) { const c = roomsEditor.focus; ctx.strokeStyle = "#f0c75e"; ctx.lineWidth = 3; ctx.setLineDash([4, 3]); ctx.strokeRect((c % N) * z - 3, Math.floor(c / N) * z - 3, z + 6, z + 6); ctx.setLineDash([]); }
  if (roomsEditor.keyboard) {
    const c = roomsEditor.cursor; ctx.strokeStyle = "#fff6e3"; ctx.lineWidth = 2;
    ctx.strokeRect((c % N) * z + 1, Math.floor(c / N) * z + 1, z - 2, z - 2);
  }
}

function renderRoomsEditor() {
  if (typeof document === "undefined" || !roomsEditor) return;
  const root = document.getElementById("roomsModal");
  const d = roomsDungeon();
  if (!root || !d) { if (root) root.hidden = true; roomsEditor = null; return; }
  const body = document.getElementById("roomsBody");
  const fresh = body.dataset.dungeon !== d.id || !document.getElementById("roomCanvas");
  if (fresh) {
    body.dataset.dungeon = d.id;
    roomsEditor.fitZoom = true;
    body.innerHTML = `
      <div class="roomsMain">
        <div class="roomsPalette">
          <p class="roomsAdvice warn roomsLockNote" hidden>月末の確認中は変えられません。</p>
          <div class="roomTools" role="toolbar" aria-label="置くパーツ"></div>
        </div>
        <div class="roomsBoard">
          <div class="roomsStart roomsAdvice"></div>
          <div class="roomViewTools">
            <button data-rooms="zoomOut" aria-label="小さく">${uiIcon("zoomOut")}</button>
            <button data-rooms="zoomIn" aria-label="大きく">${uiIcon("zoomIn")}</button>
            <button data-rooms="center">${uiIcon("fit")}全体</button>
            <button data-rooms="flow" aria-pressed="false">${uiIcon("flow")}人の流れ</button>
            <button data-rooms="comfort" aria-pressed="false">${uiIcon("comfort")}いごこち</button>
            <button data-rooms="undo">${uiIcon("undo")}元にもどす</button>
          </div>
          <div class="roomCanvasWrap"><div class="roomCanvasInner"><canvas id="roomCanvas" tabindex="0" aria-label="ダンジョンの方眼紙（矢印でマスを選び、Enterで置く）"></canvas><canvas id="roomUnits" aria-hidden="true"></canvas></div></div>
          <p class="roomTrialLog" aria-live="polite" hidden></p>
          <p class="roomComfortLegend" hidden><span style="color:#3cc850">■落ちつく</span> <span style="color:#d0a050">■ふつう</span> <span style="color:#fa3c50">■ストレス大</span>　白い点＝広い通路（見通しがよい）　<span style="color:#ffd35a">▲</span>＝死角（不意打ち）</p>
          <p class="roomFlowLegend" hidden>赤いほど人がよく通る道。印は帰った所：<span style="color:${FLOW_COLORS.satisfied}">●満足</span> <span style="color:${FLOW_COLORS.pinch}">●ピンチ</span> <span style="color:${FLOW_COLORS.stressed}">●ストレス</span> <span style="color:${FLOW_COLORS.bored}">●ものたりない</span> <span style="color:${FLOW_COLORS.defeated}">●倒れた</span></p>
        </div>
        <div class="roomsSide"></div>
      </div>`;
  }
  document.getElementById("roomsTitle").textContent = `${d.name}の中を作る`;
  const stats = CompanyCore.roomStats(d), f = forecastBattle(d), locked = roomsLocked();
  body.querySelector(".roomsLockNote").hidden = !locked;
  // まだ何も掘っていないときだけ、一本道のおてほんをすぐ置けるボタンを出す
  const start = body.querySelector(".roomsStart"), blank = d.kind !== "ruin" && !d.rooms.some(Boolean);
  start.hidden = !blank;
  if (blank) start.innerHTML = `<p>${beginnerTip(d)}</p><button data-rooms="template" data-template="simple" ${locked || state.material < CompanyCore.SIMPLE_TEMPLATE_COST ? "disabled" : ""}>${uiIcon("build")}一本道のおてほんを置く 素材${CompanyCore.SIMPLE_TEMPLATE_COST}</button>`;
  // 廃墟は壁がこわせないので「けす」を出さない
  if (d.kind === "ruin" && roomsEditor.tool === "") roomsEditor.tool = "torch";
  if (!roomsToolOpen(roomsEditor.tool)) roomsEditor.tool = d.kind === "ruin" ? "move" : "path";
  // 知っていても資格の要るパーツは、総務部に資格を持つ魔族がいるまで押せない札にする
  const needsLicense = (id) => id && CompanyCore.roomParts[id] && CompanyCore.partKnown(state, id) && !CompanyCore.partUnlocked(state, id);
  const shown = ROOM_TOOLS.filter((tool) => !(d.kind === "ruin" && tool.id === "") && (roomsToolOpen(tool.id) || needsLicense(tool.id)));
  body.querySelector(".roomTools").innerHTML = TOOL_GROUPS.map((g) => {
    const tools = g.tools.map((id) => shown.find((t) => t.id === id)).filter(Boolean);
    return tools.length ? `<section class="toolGroup"><h4>${g.name}</h4><div class="toolGrid">${tools.map((tool) => {
      const info = roomToolInfo(tool), active = roomsEditor.tool === tool.id;
      if (needsLicense(tool.id)) return `<button class="roomTool needsLicense" disabled title="総務部に「${CompanyCore.LICENSES[CompanyCore.partLicense(tool.id)].name}」を持つ魔族がいると置ける">${toolArtHTML(tool, d.kind)}<span class="partName">${info.name}</span><small class="partCost">資格</small></button>`;
      return `<button class="roomTool${active ? " active" : ""}" data-room-tool="${tool.id}" aria-pressed="${active}" title="${info.hint}">${toolArtHTML(tool, d.kind)}<span class="partName">${info.name}</span>${info.cost ? `<small class="partCost">${info.cost}</small>` : ""}</button>`;
    }).join("")}</div></section>` : "";
  }).join("") + (shown.some((t) => needsLicense(t.id)) ? `<p class="hint licenseHint">「資格」の札は、総務部に資格を持つ魔族がいると置けます（社員と会社の「資格」で試験）。</p>` : "");
  body.querySelector('[data-rooms="zoomOut"]').disabled = roomsEditor.zoom === 0;
  body.querySelector('[data-rooms="zoomIn"]').disabled = roomsEditor.zoom === ROOM_ZOOMS.length - 1;
  body.querySelector('[data-rooms="flow"]').setAttribute("aria-pressed", String(roomsEditor.flow));
  body.querySelector('[data-rooms="undo"]').disabled = locked || !roomsEditor.history.length;
  body.querySelector(".roomFlowLegend").hidden = !roomsEditor.flow;
  body.querySelector('[data-rooms="comfort"]').setAttribute("aria-pressed", String(roomsEditor.comfort));
  body.querySelector(".roomComfortLegend").hidden = !roomsEditor.comfort;
  body.querySelector(".roomCanvasWrap").classList.toggle("panning", roomsEditor.tool === "move");
  const advice = roomsAdvice(d, stats, f);
  const ready = stats.ok && totalGarrison(d);
  const facts = [
    ["予想満足度", ready ? `${f.satisfaction}（${f.mood.label}）` : "―"],
    ["1マスのストレス", stats.ok ? stats.stressPerStep.toFixed(1) : "―"],
    ["掘ったマス・くらいマス", `${stats.cells}・${stats.dark}`],
    ["入口", stats.entranceWide ? "広い" : "せまい"],
    ["ボスまで・宝箱まで", stats.ok ? `${stats.bossDist}・${stats.treasureDist}マス` : "―"],
    ["宝箱・ボスまで来た人", ready ? `${stats.chests}個・${f.sim.bossReached}/${f.sim.visitors}人` : `${stats.chests}個・―`],
    ["部屋・魔物の巣・見張り", `${stats.rooms}・${stats.lairs}・${stats.guards}`],
    ["魔物の抜け道", `${stats.tunnels}マス`],
    ["ワナ・落とし穴", `${stats.traps}・${stats.pits}`],
    ["隠し扉・鍵・鍵の扉", `${stats.secrets}・${stats.keys}・${stats.doors}`],
  ].map(([k, v]) => `<div><span>${k}</span><b>${v}</b></div>`).join("");
  const rating = CompanyCore.roomRating(d);
  const ratingHTML = stats.ok ? `<div class="roomRating"><p><span>形の評価</span><b aria-label="星${rating.stars}つ">${"★".repeat(rating.stars)}<i>${"★".repeat(5 - rating.stars)}</i></b><small>${rating.score}点・来る人×${rating.visitorFactor.toFixed(2)}</small></p>
    <ul>${rating.parts.map((p) => `<li title="${p.detail}"><span>${p.label}</span><meter min="0" max="${p.max}" value="${p.points}"></meter><b>${p.points}/${p.max}</b></li>`).join("")}</ul>
    ${rating.tips.filter((t) => !roomsLockedWords(t)).length ? `<p class="roomRatingTip">${rating.tips.filter((t) => !roomsLockedWords(t)).slice(0, 2).join("。")}。</p>` : `<p class="roomRatingTip">すばらしい形！</p>`}</div>` : "";
  body.querySelector(".roomsSide").innerHTML = `
    ${roomsPdcaHTML(d, ready)}
    ${(roomsEditor.trial || (roomsEditor.issues && !roomsEditor.issues.stale)) && advice.tone === "good" ? "" : `<p class="roomsAdvice ${advice.tone}">${advice.text}</p>`}
    <div class="actionRow">${stats.entranceWide ? "" : `<button data-rooms="entrance" ${locked || state.material < CompanyCore.ENTRANCE_COST ? "disabled" : ""}>${uiIcon("door")}入口を広げる 素材${CompanyCore.ENTRANCE_COST}</button>`}${d.kind === "ruin" ? "" : `${Object.entries(CompanyCore.templates).map(([id, t]) => `<button data-rooms="template" data-template="${id}" ${locked || state.material < t.cost ? "disabled" : ""}>${uiIcon("build")}${t.name} 素材${t.cost}</button>`).join("")}<button class="quietAction" data-rooms="reset" ${locked || !d.rooms.some(Boolean) ? "disabled" : ""}>全部うめる</button>`}</div>
    ${roomsDeltaHTML(d)}
    ${ratingHTML}
    ${stats.ok ? roomsDangerHTML(d) : ""}
    ${ready ? outcomeBarHTML(f.counts) : ""}
    ${ready ? roomsTypesHTML(f) : ""}
    ${stats.ok ? roomsComfortHTML(d, stats) : ""}
    <div class="roomFacts">${facts}</div>
    <p class="hint">大きさ「${CompanyCore.dungeonSizes[d.size].name}」${stats.cols}×${stats.rows}マス。広げると右と下に増えます。素材 ${state.material}</p>
    <p class="hint">${roomsLead(d)}</p>`;
  // 開いたときは、使える広さが入るいちばん大きな拡大にする（小さすぎるときは10マス単位で見て回る）
  if (roomsEditor.fitZoom) {
    const wrap = body.querySelector(".roomCanvasWrap"), area = CompanyCore.roomArea(d);
    let zoom = 1;
    for (let k = ROOM_ZOOMS.length - 1; k >= 1; k--) if (area.cols * ROOM_ZOOMS[k] <= wrap.clientWidth && area.rows * ROOM_ZOOMS[k] <= wrap.clientHeight) { zoom = k; break; }
    roomsEditor.zoom = zoom; roomsEditor.fitZoom = false;
    body.querySelector('[data-rooms="zoomOut"]').disabled = zoom === 0;
    body.querySelector('[data-rooms="zoomIn"]').disabled = zoom === ROOM_ZOOMS.length - 1;
  }
  drawRoomsCanvas();
  if (fresh) roomsCenterOnDug(d);
}

// ── つくる → ためす → みつける → なおす ──
// 「ためしに営業」：予想の冒険者40人（forecastBattle）から、帰り方の割合を保って TRIAL_WALKERS 人を選び、方眼紙の上をドット絵で歩かせる。
// 終わると、40人がつまずいたマスに番号の札（DungeonSim.issues）が立ち、右の札を押すとそのマスへ飛んで、直すのに向いたパーツを持つ。
// 形を変えると札は「前の結果」になり、もう一度ためすようにすすめる。
const TRIAL_WALKERS = 10;
const ISSUE_COLORS = { defeated: "#e8503c", stressed: "#b070f0", bored: "#a8b2c4", deadEnd: "#e09a2e", trap: "#d0a050", bossDown: "#f0c75e", unseen: "#6aa8d8" };
function issueText(issue) {
  const n = issue.count, of = `${issue.visitors}人中${n}人`, open = roomsToolOpen;
  const by = issue.by === "boss" ? "ボス" : issue.by === "trap" || issue.by === "pit" ? "ワナ" : "魔物";
  const d = typeof roomsDungeon === "function" && roomsEditor ? roomsDungeon() : null, dark = d && !CompanyCore.roomComfort(d).lit[issue.cell];
  // まだ使えないパーツはすすめない（使えるものの中から、いちばん向いたものを持つ）
  const pick = (...options) => options.find(([tool]) => !tool || open(tool)) || [null, ""];
  switch (issue.kind) {
    case "defeated": { if (by === "ワナ") return { title: `${of}が、ここで倒れた（ワナ）`, hint: "倒しすぎ。ワナをへらすか、奥に移そう。", tool: null };
      const [tool, hint] = pick(["spring", "倒しすぎ。手前に回復の泉や休けい所を置くか、魔物をへらそう。"], [null, "倒しすぎ。魔物の数をへらすか、ボスを奥に置こう。"]);
      return { title: `${of}が、ここで倒れた（${by}）`, hint, tool }; }
    case "stressed": { const [tool, hint] = pick(...(dark ? [["torch", "ここは暗くてこわいみたい。たいまつで明るくしよう。"]] : []), ["bench", "細い道を2マス幅にするか、休けい所やかざりを近くに置こう。"], ["torch", "細い道を2マス幅にするか、たいまつで明るくしよう。"], ["path", "細い道がつづいて つかれたみたい。床を2マス幅に広げて、部屋を作ろう。"]);
      return { title: `${of}が、ここでストレスで帰った`, hint, tool }; }
    case "bored": return { title: `${of}が、ここで「ものたりない」と帰った`, hint: open("lair") ? "この先に見どころを。宝箱・魔物の巣・新しい部屋を足そう。" : "この先に見どころを。宝箱や新しい部屋を足そう。", tool: "treasure" };
    case "deadEnd": { const [tool, hint] = pick(["sign", "道しるべを置くか、ぐるっと回れる道につなげよう。"], ["path", "行き止まりの先を、ほかの道とつなげて ぐるっと回れるようにしよう。"]);
      return { title: `${of}が、行き止まりでがっかり`, hint, tool }; }
    case "trap": return { title: `${of}が、ワナにかかった`, hint: "ワナはドキドキするけど、多いとストレス。ちょうどよい数に。", tool: null };
    case "bossDown": { const [tool, hint] = pick(["guard", "ボスの近くに魔物の巣や見張りを置くと、ボス戦に助けに来ます。"], ["boss", "ボスを入口から遠い奥に置こう。魔物の数をふやすのも手です。"]);
      return { title: `ボスがたおされた（${n}人に負けた）`, hint, tool }; }
    default: { const [tool, hint] = pick(["sign", "入口から遠いか、行き止まりの先。道しるべや宝箱でさそおう。"], ["treasure", "入口から遠いか、行き止まりの先。宝箱を置いて さそおう。"]);
      return { title: `${n}マスに、だれも来なかった`, hint, tool }; }
  }
}
function roomsStage() {
  if (roomsEditor.trial) return 1;
  if (roomsEditor.issues) return roomsEditor.issues.stale ? 3 : 2;
  return 0;
}
function roomsPdcaHTML(d, ready) {
  const stage = roomsStage(), steps = ["つくる", "ためす", "みつける", "なおす"];
  const strip = `<ol class="pdca" aria-label="すすめ方">${steps.map((s, i) => `<li class="${i === stage ? "on" : i < stage ? "done" : ""}">${s}</li>`).join("")}</ol>`;
  const t = roomsEditor.trial;
  const buttons = t
    ? `<div class="actionRow trialRow"><button data-rooms="trialStop">${uiIcon("flow")}結果を見る</button><button data-rooms="trialSpeed">はやさ ×${t.speed}</button></div>`
    : `<div class="actionRow trialRow"><button class="trialButton" data-rooms="trial" ${ready ? "" : "disabled"}>${uiIcon("castle")}${roomsEditor.issues ? "もう一度ためす" : "ためしに営業"}</button></div>`;
  let issues = "";
  if (roomsEditor.issues && !t) {
    const { list, stale, satisfaction } = roomsEditor.issues;
    issues = `<div class="roomIssues${stale ? " stale" : ""}">
      <p><b>見つかった課題</b><small>${stale ? "形を変えたので、前の結果です" : `満足度 ${satisfaction}`}</small></p>
      ${list.length ? list.map((issue, k) => { const x = issueText(issue); return `<button class="issueCard" data-rooms="issue" data-issue="${k}"><i style="background:${ISSUE_COLORS[issue.kind]}">${k + 1}</i><span><b>${x.title}</b><small>${x.hint}</small></span></button>`; }).join("") : `<p class="roomsAdvice good">大きな課題はありません！</p>`}
    </div>`;
  }
  const lead = t ? "冒険者が歩いています。どこで困っているか見てみよう。" : !ready ? "" : roomsEditor.issues?.stale ? "直したら、もう一度ためして くらべよう。" : roomsEditor.issues ? "札を押すと、そのマスへ飛びます。" : "形ができたら、冒険者を歩かせてみよう。";
  return `<div class="roomsPdca">${strip}${buttons}${lead ? `<p class="hint">${lead}</p>` : ""}${issues}</div>`;
}
function roomsTrialStart(d) {
  const f = forecastBattle(d);
  if (!f.sim.adventurers.length) return;
  roomsTrialStop(false);
  const walk = DungeonSim.sample(f.sim, TRIAL_WALKERS);
  const report = { visitors: f.sim.visitors, souls: f.counts.defeated, escaped: f.sim.visitors - f.counts.defeated, monsterLoss: Math.min(totalGarrison(d), Math.round(f.sim.wins * 0.25)), ...outcomeCounts(f.counts) };
  const plan = PatrolCore.plan(patrolInput(d, report, walk));
  roomsEditor.trial = { plan, events: patrolEvents(plan), time: 0, speed: 1, last: 0, frame: 0, face: new Map(), prev: new Map(), shown: "" };
  roomsEditor.result = { list: DungeonSim.issues(f.sim, d.rooms), stale: false, satisfaction: f.satisfaction };
  roomsEditor.issues = null; roomsEditor.focus = -1;
  if (window.matchMedia?.("(prefers-reduced-motion: reduce)").matches) roomsEditor.trial.time = plan.duration;
  playSound("pop");
  renderRoomsEditor();
  roomsCenterOnDug(d);
  roomsEditor.trial.frame = requestAnimationFrame(roomsTrialLoop);
}
// show：最後まで見た（または「結果を見る」）なら課題の札を立てる
function roomsTrialStop(show) {
  if (!roomsEditor?.trial) return;
  cancelAnimationFrame(roomsEditor.trial.frame);
  roomsEditor.trial = null;
  if (show && roomsEditor.result) { roomsEditor.issues = roomsEditor.result; playSound(roomsEditor.result.list.length ? "pop" : "coin"); }
  const units = document.getElementById("roomUnits");
  units?.getContext("2d").clearRect(0, 0, units.width, units.height);
  const log = document.querySelector(".roomTrialLog");
  if (log) log.hidden = true;
  renderRoomsEditor();
}
function roomsTrialLoop(now) {
  const t = roomsEditor?.trial;
  if (!t) return;
  const dt = Math.min(0.1, (now - (t.last || now)) / 1000); t.last = now;
  t.time = Math.min(t.plan.duration, t.time + dt * t.speed);
  drawRoomsUnits();
  if (t.time >= t.plan.duration) { roomsTrialStop(true); return; }
  t.frame = requestAnimationFrame(roomsTrialLoop);
}
// ドット絵の小さな吹き出し（7×7）
const EMOTES = {
  surprise: ["..#..", "..#..", "..#..", "..#..", ".....", "..#.."],
  heart: [".#.#.", "#####", "#####", ".###.", "..#.."],
  note: ["..##.", "..#.#", "..#..", ".##..", ".##.."],
  angry: ["#.#.#", ".###.", "##.##", ".###.", "#.#.#"],
  dots: [".....", ".....", "#.#.#", ".....", "....."],
};
const EMOTE_COLORS = { surprise: "#e8503c", heart: "#e86890", note: "#3a8a5a", angry: "#e8503c", dots: "#5a5060" };
function drawEmote(ctx, name, x, y, px) {
  const rows = EMOTES[name], w = 7 * px, h = (rows.length + 2) * px, left = Math.round(x - w / 2), top = Math.round(y - h);
  ctx.fillStyle = "#1a1220"; ctx.fillRect(left - px, top - px, w + 2 * px, h + 2 * px);
  ctx.fillStyle = "#f8f4e8"; ctx.fillRect(left, top, w, h); ctx.fillRect(left + 3 * px, top + h, px, px);
  ctx.fillStyle = EMOTE_COLORS[name];
  rows.forEach((r, j) => [...r].forEach((c, i) => { if (c === "#") ctx.fillRect(left + (i + 1) * px, top + (j + 1) * px, px, px); }));
}
// 体力のバー（緑）。冒険者・魔物・ボスの頭の上に いつも出す。px はドットの大きさ
function roomsHpBar(ctx, x, y, w, hp, px) {
  const h = Math.max(2, px * 2), left = Math.round(x - w / 2), top = Math.round(y), fill = Math.round(w * Math.max(0, Math.min(1, hp)));
  ctx.fillStyle = "#140c1c"; ctx.fillRect(left - 1, top - 1, Math.round(w) + 2, h + 2);
  ctx.fillStyle = "#2a3a2e"; ctx.fillRect(left, top, Math.round(w), h);
  ctx.fillStyle = "#4cc86e"; ctx.fillRect(left, top, fill, h);
  ctx.fillStyle = "rgba(255,255,255,.35)"; ctx.fillRect(left, top, fill, Math.max(1, px * 0.5));
}
function drawRoomsUnits() {
  const t = roomsEditor?.trial, canvas = document.getElementById("roomUnits"), base = document.getElementById("roomCanvas");
  if (!t || !canvas || !base) return;
  if (canvas.width !== base.width || canvas.height !== base.height) { canvas.width = base.width; canvas.height = base.height; canvas.style.width = base.style.width; canvas.style.height = base.style.height; }
  const ctx = canvas.getContext("2d"), dpr = canvas.width / (parseFloat(base.style.width) || base.width);
  ctx.setTransform(dpr, 0, 0, dpr, 0, 0); ctx.clearRect(0, 0, canvas.width, canvas.height); ctx.imageSmoothingEnabled = false;
  const z = ROOM_ZOOMS[roomsEditor.zoom], plan = t.plan, time = t.time, size = Math.max(14, z * 1.35), px = Math.max(1, Math.round(size / 16));
  if (t.z !== z) { t.z = z; t.rects = plan.map.rooms.map((r) => ({ x: r.x * z, y: r.y * z, w: z, h: z, cx: (r.x + 0.5) * z, cy: (r.y + 0.5) * z, cell: z })); }
  const rects = t.rects, units = [];
  const fighting = new Map();
  for (const a of plan.adventurers) { const pos = patrolPosition(a, time, rects); if (pos && !pos.moving && ["win", "fall"].includes(pos.visit.event)) fighting.set(pos.visit.opponent, { a, v: pos.visit }); }
  // 魔物：持ち場（巣・見張り）から出て、まわりをうろつく。戦う時刻には その場所へ歩いて行く
  plan.monsters.forEach((m, k) => {
    if (m.fallAt !== null && time >= m.fallAt) { const at = rects[PatrolCore.monsterAt(m, m.fallAt).a]; if (time < m.fallAt + 0.8) units.push({ y: at.cy, draw: () => drawPuff(ctx, at.cx, at.cy, (time - m.fallAt) / 0.8, z) }); return; }
    const f = fighting.get(m.id), spot = PatrolCore.monsterAt(m, time), a = rects[spot.a], b = rects[spot.b];
    // 同じマスにいても重ならないよう、魔物ごとに少しずらす
    const off = ((k % 3) - 1) * z * 0.22, offY = ((Math.floor(k / 3) % 2) - 0.5) * z * 0.18;
    const x = f ? a.cx + z * 0.3 + Math.sin(time * 40) * 1.5 : a.cx + (b.cx - a.cx) * spot.p + off, y = f ? a.cy + z * 0.2 : a.cy + (b.cy - a.cy) * spot.p + z * 0.25 + offY;
    const id = PixelSprites.IDS.includes(m.key.split(":lv")[0]) ? m.key.split(":lv")[0] : "slime";
    const dir = f ? "left" : spot.moving ? PixelSprites.facing(b.cx - a.cx, b.cy - a.cy, "down") : (t.mface?.get(m.id) || "down"); (t.mface ||= new Map()).set(m.id, dir);
    const hp = PatrolCore.unitHp(plan, m.id, time), lift = id === "bat" ? -size * 0.25 : 0;
    units.push({ y, draw: () => { shadow(ctx, x, y, size); PixelSprites.draw(ctx, id, dir, Math.floor(time * (spot.moving ? 4 : 1.5) + k) % 2, x, y + lift, size); roomsHpBar(ctx, x, y + lift - size * 0.85, size * 0.6, hp, px); if (f) drawSparkPx(ctx, (x + rects[f.v.room].cx) / 2, y - size * 0.5, time, px); } });
  });
  if (plan.boss) {
    const r = rects[plan.boss.room], f = fighting.get("boss"), id = PixelSprites.BOSS[plan.boss.race] || "boss_slime", big = size * 1.5;
    const x = r.cx + (f ? z * 0.3 + Math.sin(time * 40) * 1.5 : 0), y = r.cy + z * 0.35;
    const hp = PatrolCore.unitHp(plan, "boss", time);
    units.push({ y, draw: () => { shadow(ctx, x, y, big); PixelSprites.draw(ctx, id, f ? "left" : "down", Math.floor(time * 1.5) % 2, x, y, big); roomsHpBar(ctx, x, y - big * 0.9, big * 0.6, hp, px); if (f) drawSparkPx(ctx, x - z * 0.4, y - big * 0.5, time, px); } });
  }
  // 冒険者：足取りのとおりに歩く。向きは動いた方向、歩くと足が動く
  plan.adventurers.forEach((a, i) => {
    const pos = patrolPosition(a, time, rects);
    if (!pos) {
      if (a.fate === "defeated" && time > a.end && time < a.end + 1.8) { const r = rects[a.visits[a.visits.length - 1].room]; units.push({ y: 1e9, draw: () => drawSoul(ctx, r.cx, r.cy - (time - a.end) / 1.8 * z * 1.6, 1 - (time - a.end) / 1.8, px) }); }
      return;
    }
    let { x, y } = pos.p; y += z * 0.3;
    const inFight = !pos.moving && ["win", "fall"].includes(pos.visit.event);
    if (inFight) { x -= z * 0.3 - Math.sin(time * 38 + i) * 1.5; }
    else if (!pos.moving) { const o = patrolSlot(rects[pos.room], i, plan.adventurers.length, 0.22); x = o.x; y = o.y + z * 0.3; }
    const prev = t.prev.get(a.id); t.prev.set(a.id, { x, y });
    const dir = inFight ? "right" : prev ? PixelSprites.facing(x - prev.x, y - prev.y, t.face.get(a.id)) : "down"; t.face.set(a.id, dir);
    const frame = pos.moving ? Math.floor(time * 5 + i) % 2 : Math.floor(time * 1.2 + i) % 2;
    const v = pos.visit || a.visits.filter((q) => q.leave <= time).pop() || a.visits[0];
    const p = pos.moving ? 1 : Math.min(1, (time - v.arrive) / Math.max(0.01, v.leave - v.arrive)), hp = v.hpBefore + (v.hpAfter - v.hpBefore) * p;
    const home = pos.moving && a.fate !== "defeated" && a.visits.indexOf(v) > a.visits.findIndex((q) => q.event === "look" && q.leave >= a.end - 0.5);
    let emote = null;
    if (!pos.moving && ["trap", "pit", "locked", "secret", "dark"].includes(v.event)) emote = "surprise";
    else if (!pos.moving && v.event === "win" && v.surprise) emote = "surprise";
    else if (!pos.moving && ["heal", "rest"].includes(v.event)) emote = "heart";
    else if (!pos.moving && v.event === "loot") emote = "note";
    else if (v.stress >= 0.8) emote = "angry";
    else if (home && a.reason === "satisfied") emote = "note";
    else if (home && a.reason === "bored") emote = "dots";
    units.push({ y, draw: () => {
      shadow(ctx, x, y, size);
      PixelSprites.draw(ctx, PixelSprites.ADVENTURER[a.type] || "adv_explorer", dir, frame, x, y - (pos.moving ? Math.abs(Math.sin(time * 10 + i)) * px : 0), size);
      roomsHpBar(ctx, x, y - size - 4, size * 0.7, hp, px);
      if (emote) drawEmote(ctx, emote, x + size * 0.35, y - size - 7 - px * 2, Math.max(1, Math.round(px * 0.8)));
    } });
  });
  units.sort((a, b) => a.y - b.y).forEach((u) => u.draw());
  // いまのできごと（いちばん新しいもの）を方眼紙の下に
  const ev = t.events.filter((e) => e.t <= time).pop(), log = document.querySelector(".roomTrialLog");
  if (log) { log.hidden = false; const text = ev ? ev.text : "冒険者がやってきた！"; if (t.shown !== text) { t.shown = text; log.textContent = text; } }
}
function shadow(ctx, x, y, size) { ctx.fillStyle = "rgba(0,0,0,.4)"; ctx.beginPath(); ctx.ellipse(x, y, size * 0.32, size * 0.1, 0, 0, 7); ctx.fill(); }
function drawSparkPx(ctx, x, y, time, px) {
  const k = Math.floor(time * 12) % 2, s = px * (k ? 3 : 2);
  ctx.fillStyle = k ? "#f8f0a0" : "#f0c75e";
  ctx.fillRect(x - px / 2, y - s * 2, px, s * 4); ctx.fillRect(x - s * 2, y - px / 2, s * 4, px);
  ctx.fillRect(x - s, y - s, px, px); ctx.fillRect(x + s, y - s, px, px); ctx.fillRect(x - s, y + s, px, px); ctx.fillRect(x + s, y + s, px, px);
}
function drawPuff(ctx, x, y, p, z) {
  ctx.fillStyle = `rgba(240,236,224,${1 - p})`; const s = Math.max(2, z * 0.12);
  for (let i = 0; i < 6; i++) { const a = i / 6 * Math.PI * 2; ctx.fillRect(x + Math.cos(a) * p * z * 0.8 - s / 2, y + Math.sin(a) * p * z * 0.6 - s / 2, s, s); }
}
// 倒れた冒険者の魂（むらさきの火の玉）がのぼる
function drawSoul(ctx, x, y, alpha, px) {
  const rows = ["..#..", ".###.", "#####", "#####", ".###."];
  ctx.globalAlpha = Math.max(0, alpha); ctx.fillStyle = "#c9a0ff";
  rows.forEach((r, j) => [...r].forEach((c, i) => { if (c === "#") ctx.fillRect(x + (i - 2.5) * px * 1.5, y + (j - 2.5) * px * 1.5, px * 1.5, px * 1.5); }));
  ctx.globalAlpha = 1;
}
