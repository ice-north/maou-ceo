// 台本エディター（godot/tools/scenario-editor/index.html）：台本 godot/story/story_text.txt と下書き scenario_draft.txt を、
// 場面の一覧・せりふの行・ゲームと同じ見た目の試し見で書けるようにする道具。ゲーム（Godot）はこの道具を読まず、txt だけを読む。
// 書いた文章は、ここで台本と同じ書き方の文字にもどして、ファイルをまるごと書きかえる。
// 試し見の見た目と台本の読み方（parseStory）は、凍結した HTML 版の story-view.js・experience.js のコピーを使う。

// ── 文字 ⇔ 場面と行（DOMなし。テストできる） ──
// 行の種類：say＝せりふ（who 名前・face 表情の言葉・text）／narr＝ナレーション／bg＝背景／memo＝※メモ／raw＝読めなかった行（そのまま残す）
function edParse(source) {
  const doc = { pre: [], scenes: [] };
  let scene = null;
  String(source).split(/\r?\n/).forEach((raw) => {
    const line = raw.trim();
    if (/^[＃#]/.test(line)) {
      const body = line.slice(1).trim(), m = body.match(/^([A-Za-z]\w*)[\s　]*(.*)$/);
      const rest = m ? m[2] : body, cut = rest.indexOf("※");
      scene = { id: m ? m[1] : "", title: (cut < 0 ? rest : rest.slice(0, cut)).trim(), memo: cut < 0 ? "" : rest.slice(cut + 1).trim(), lines: [] };
      doc.scenes.push(scene);
      return;
    }
    if (!scene) { if (line) doc.pre.push(raw); return; }
    if (!line) return;
    if (line.startsWith("※")) { scene.lines.push({ kind: "memo", text: line.slice(1).trim() }); return; }
    const bg = line.match(/^背景[\s　]*[：:](.+)$/);
    if (bg) { scene.lines.push({ kind: "bg", place: bg[1].trim() }); return; }
    const m = line.match(/^([^：:（(]+)(?:[（(]([^）)]*)[）)])?[：:](.+)$/);
    if (!m) { scene.lines.push({ kind: "raw", text: line }); return; }
    const who = m[1].trim(), text = m[3].trim();
    if (who === "ナレーション") scene.lines.push({ kind: "narr", text });
    else scene.lines.push({ kind: "say", who, face: (m[2] || "").trim(), text });
  });
  return doc;
}
// 「しんぱい・ふるえる」を、表情と動きに分ける・もどす
function edMarks(mark) {
  const w = (mark || "").split("・").map((x) => x.trim()).filter(Boolean);
  return { face: w.filter((x) => !MOVE_WORDS[x]).pop() || "ふつう", move: w.find((x) => MOVE_WORDS[x]) || "" };
}
function edMark(face, move) { return [face === "ふつう" ? "" : face, move].filter(Boolean).join("・"); }
function edLineText(l) {
  if (l.kind === "memo") return `※${l.text}`;
  if (l.kind === "bg") return `背景：${l.place}`;
  if (l.kind === "narr") return `ナレーション：${l.text}`;
  if (l.kind === "say") return `${l.who}${l.face ? `（${l.face}）` : ""}：${l.text}`;
  return l.text;
}
function edSceneText(s) {
  return [`＃${s.id}${s.title ? `　${s.title}` : ""}${s.memo ? `　※${s.memo}` : ""}`, ...s.lines.map(edLineText)].join("\n");
}
function edSerialize(doc) {
  return `\n${doc.pre.length ? doc.pre.join("\n") + "\n\n" : ""}${doc.scenes.map(edSceneText).join("\n\n")}\n`;
}
// 話す人と、その人が使える表情の言葉（story-view.js の CAST と FACE_WORDS から）
function edSpeakers() {
  return Object.entries(CAST).map(([id, c]) => ({ id, name: id === "lord" ? LORD_NAME : c.name, faces: Object.keys(FACE_WORDS).filter((w) => FACE_WORDS[w].some((f) => c.faces.includes(f))) }));
}
// ゲームが使っている場面の名前（変えたり消したりすると、ゲームで会話が出なくなる）
function edUsedIds() { return new Set(typeof ED_USED_IDS !== "undefined" ? ED_USED_IDS : []); }
const ED_FILES = {
  story: { name: "story_text.txt", label: "台本", hint: "ゲームで使う会話" },
  draft: { name: "scenario_draft.txt", label: "下書き", hint: "まだゲームに出さない話" },
};
const ED_AUTOSAVE = "demon-ceo-scenario-editor";

// ── 画面（ブラウザーだけ） ──
if (typeof document !== "undefined") (function () {
  const ed = {
    docs: { story: edParse(""), draft: edParse("") }, loaded: { story: false, draft: false },
    file: "story", scene: 0, line: 0, dirty: { story: false, draft: false }, handles: {}, rawMode: false, msg: "",
  };
  const $ = (id) => document.getElementById(id);
  const esc = (t) => String(t).replace(/[&<>"]/g, (c) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;" }[c]));
  const speakers = edSpeakers(), used = edUsedIds();
  const doc = () => ed.docs[ed.file], scene = () => doc().scenes[ed.scene];

  // 前に書いていた続き（ブラウザーに自動でとってある）
  try {
    const saved = JSON.parse(localStorage.getItem(ED_AUTOSAVE) || "null");
    if (saved && (saved.story || saved.draft)) ed.resume = saved;
  } catch { /* 読めなければ使わない */ }

  function autosave() {
    try { localStorage.setItem(ED_AUTOSAVE, JSON.stringify({ story: edSerialize(ed.docs.story), draft: edSerialize(ed.docs.draft), time: Date.now() })); } catch { /* 入りきらなくても止めない */ }
  }
  function changed(file = ed.file) { ed.dirty[file] = true; autosave(); render(); }

  // まちがい：ゲームと同じ読み方（parseStory）で調べる
  function errorsOf(file) {
    const list = [], text = edSerialize(ed.docs[file]);
    if (!ed.loaded[file] && !ed.dirty[file]) return list;
    parseStory(text, list);
    const ids = ed.docs[file].scenes.map((s) => s.id), other = ed.docs[file === "story" ? "draft" : "story"].scenes.map((s) => s.id);
    ids.forEach((id) => { if (id && other.includes(id)) list.push(`場面「${id}」が台本と下書きの両方にあります`); });
    if (file === "story") used.forEach((id) => { if (!ids.includes(id)) list.push(`ゲームが使う場面「${id}」が台本にありません`); });
    return list.map((e) => e.replace(/^台本 (\d+)行目/, (all, n) => `${lineLabel(file, Number(n))}`));
  }
  // 「台本 12行目」を「場面 build の3行目」にする
  function lineLabel(file, n) {
    const rows = edSerialize(ed.docs[file]).split("\n");
    let id = "", k = 0;
    for (let i = 0; i < n && i < rows.length; i++) { if (/^[＃#]/.test(rows[i].trim())) { id = rows[i].trim().slice(1).split(/[\s　]/)[0]; k = 0; } else if (rows[i].trim()) k++; }
    return id ? `場面「${id}」の${k}行目` : `${n}行目`;
  }

  // ── 描く ──
  function render() {
    const d = doc();
    if (ed.scene >= d.scenes.length) ed.scene = Math.max(0, d.scenes.length - 1);
    const s = scene();
    if (s && ed.line >= s.lines.length) ed.line = Math.max(0, s.lines.length - 1);
    $("edTabs").innerHTML = Object.entries(ED_FILES).map(([k, f]) => `<button class="${k === ed.file ? "on" : ""}" data-ed="file" data-v="${k}">${f.label}<small>${f.name}${ed.dirty[k] ? "・未保存" : ed.loaded[k] ? "" : "・まだひらいていない"}</small></button>`).join("");
    const errs = errorsOf(ed.file);
    $("edStatus").innerHTML = `${ed.msg ? `<span class="edMsg">${esc(ed.msg)}</span>` : ""}${errs.length ? `<span class="edBad">まちがい ${errs.length}</span>` : `<span class="edGood">まちがいなし</span>`}`;
    $("edErrors").innerHTML = errs.map((e) => `<li>${esc(e)}</li>`).join("");
    $("edErrors").hidden = !errs.length;
    $("edResume").hidden = !ed.resume;
    $("edOpen").hidden = ed.loaded.story && ed.loaded.draft;
    $("edScenes").innerHTML = d.scenes.map((x, i) => {
      const tag = ed.file === "story" ? (used.has(x.id) ? `<em class="use">ゲームで使用中</em>` : `<em class="wait">まだ出ない</em>`) : `<em class="wait">下書き</em>`;
      return `<button class="${i === ed.scene ? "on" : ""}" data-ed="scene" data-v="${i}"><b>${esc(x.title || "（見出しなし）")}</b><small>${esc(x.id || "名前なし")}・${x.lines.filter((l) => l.kind === "say" || l.kind === "narr").length}行 ${tag}</small></button>`;
    }).join("") + `<button class="edAdd" data-ed="newScene">＋ 場面を足す</button>`;
    if (!s) { $("edMain").innerHTML = `<p class="edEmpty">場面がありません。左の「＋ 場面を足す」から始めましょう。</p>`; $("edStage").innerHTML = ""; $("edPicker").innerHTML = ""; return; }
    const locked = ed.file === "story" && used.has(s.id);
    const otherLabel = ED_FILES[ed.file === "story" ? "draft" : "story"].label;
    let html = `<div class="edHead">
      <label>名前（英字）<input data-field="id" value="${esc(s.id)}" ${locked ? "readonly title=\"ゲームが使う名前なので変えられません\"" : ""}></label>
      <label class="grow">見出し<input data-field="title" value="${esc(s.title)}"></label>
      <label class="grow">メモ（いつ出すか など。ゲームには出ません）<input data-field="memo" value="${esc(s.memo)}"></label>
      <div class="edHeadBtns"><button data-ed="moveScene">${otherLabel}へうつす</button><button data-ed="dupScene">複製</button><button data-ed="delScene" class="danger">場面を消す</button><button data-ed="raw" class="${ed.rawMode ? "on" : ""}">文字で書く</button></div>
      ${locked ? `<p class="edNote">この場面はゲームで使われています（名前は変えられません）。</p>` : ed.file === "story" ? `<p class="edNote">この場面は、まだゲームに出ません。いつ出すかは Claude にたのんでください。</p>` : ""}
    </div>`;
    if (ed.rawMode) {
      html += `<textarea id="edRaw" class="edRaw" spellcheck="false">${esc(s.lines.map(edLineText).join("\n"))}</textarea><p class="edNote">書き方は台本と同じです（ミルカ（えがお）：せりふ／ナレーション：文／背景：森／※メモ）。「文字で書く」をもう一度押すと、行の表示にもどります。</p>`;
    } else {
      html += `<ol class="edLines">${s.lines.map((l, i) => lineRowHTML(l, i)).join("")}</ol>
        <div class="edAddRow"><button data-ed="add" data-v="say">＋ せりふ</button><button data-ed="add" data-v="narr">＋ ナレーション</button><button data-ed="add" data-v="bg">＋ 背景</button><button data-ed="add" data-v="memo">＋ メモ</button></div>`;
    }
    $("edMain").innerHTML = html;
    renderPicker();
    renderStage();
  }
  function lineRowHTML(l, i) {
    const on = i === ed.line ? " on" : "";
    const tools = `<span class="edRowBtns"><button data-ed="up" data-v="${i}" title="上へ（Alt+↑）">↑</button><button data-ed="down" data-v="${i}" title="下へ（Alt+↓）">↓</button><button data-ed="dup" data-v="${i}" title="複製">⧉</button><button data-ed="del" data-v="${i}" title="消す">×</button></span>`;
    if (l.kind === "bg") return `<li class="edRow bg${on}" data-row="${i}"><span class="who">背景</span><span class="place">${esc(l.place)}</span><span class="hintText">（右の「背景」からえらぶ）</span>${tools}</li>`;
    const who = l.kind === "say" ? `${esc(l.who)}${l.face ? `<small>（${esc(l.face)}）</small>` : ""}` : l.kind === "narr" ? "ナレーション" : l.kind === "memo" ? "※メモ" : "読めない行";
    return `<li class="edRow ${l.kind}${on}" data-row="${i}"><span class="who">${who}</span><textarea data-text="${i}" rows="1" spellcheck="false">${esc(l.text)}</textarea>${tools}</li>`;
  }
  // 選んだ行の、話す人・表情・背景をえらぶボタン
  function renderPicker() {
    const s = scene(), l = s && s.lines[ed.line];
    if (!l || ed.rawMode) { $("edPicker").innerHTML = ""; return; }
    let html = "";
    if (l.kind === "say" || l.kind === "narr") {
      html += `<p class="edPickLabel">話す人</p><div class="edChips">${speakers.map((p) => `<button class="${l.kind === "say" && l.who === p.name ? "on" : ""}" data-ed="who" data-v="${esc(p.name)}">${esc(p.name)}</button>`).join("")}<button class="${l.kind === "narr" ? "on" : ""}" data-ed="who" data-v="ナレーション">ナレーション</button></div>`;
      const p = l.kind === "say" && speakers.find((x) => x.name === l.who);
      if (p) html += `<p class="edPickLabel">表情</p><div class="edChips">${p.faces.map((f) => `<button class="${edMarks(l.face).face === f ? "on" : ""}" data-ed="face" data-v="${f}">${f}</button>`).join("")}</div>`
        + `<p class="edPickLabel">動き</p><div class="edChips">${["", ...Object.keys(MOVE_WORDS)].map((w) => `<button class="${edMarks(l.face).move === w ? "on" : ""}" data-ed="move" data-v="${w}">${w || "おまかせ"}</button>`).join("")}</div>`;
      html += `<p class="edPickLabel">文字の道具</p><div class="edChips"><button data-ed="ruby">ふりがな《》</button><button data-ed="br">ここで改行／</button><button data-ed="space">全角空白</button></div>
        <p class="edTip">ふりがな：漢字をえらんでから押す。　Ctrl+Enter：同じ人の次の行を足す。　Ctrl+S：保存。</p>`;
    } else if (l.kind === "bg") {
      html += `<p class="edPickLabel">背景</p><div class="edChips">${Object.keys(BACKGROUNDS).map((b) => `<button class="${l.place === b ? "on" : ""}" data-ed="place" data-v="${b}">${b}</button>`).join("")}</div>`;
    }
    $("edPicker").innerHTML = html;
  }

  // ── 試し見：ゲームと同じ会話の画面を、1280×720のまま縮めて出す ──
  function stageScript() {
    const s = scene(), list = [];
    const parsed = parseStory(`＃preview　${s.title}\n${s.lines.map(edLineText).join("\n")}`, list).preview;
    return parsed ? parsed.lines : [];
  }
  function stageIndex() {
    const s = scene();
    let n = -1;
    for (let i = 0; i < s.lines.length; i++) { const k = s.lines[i].kind; if (k === "say" || k === "narr") n++; if (i >= ed.line && n >= 0 && (k === "say" || k === "narr")) return n; }
    return Math.max(0, n);
  }
  function renderStage() {
    const script = stageScript(), box = $("edStage");
    if (!script.length) { box.innerHTML = `<p class="edEmpty">せりふを書くと、ここにゲームと同じ画面で出ます。</p>`; return; }
    const i = Math.min(stageIndex(), script.length - 1);
    const html = storyStageHTML(script, i, { attr: "data-stage", next: "next", back: "back", done: "end", doneLabel: "おわり" });
    let inner = box.querySelector(".edStageInner");
    if (!inner) { box.innerHTML = `<div class="edStageInner"></div>`; inner = box.querySelector(".edStageInner"); }
    showStage(inner, html);
    fitStagePreview();
  }
  function fitStagePreview() {
    const box = $("edStage"), inner = box.querySelector(".edStageInner");
    if (inner) inner.style.transform = `scale(${box.clientWidth / 1280})`;
  }
  // 試し見の「つぎへ」「もどる」で、選ぶ行も動かす
  function stageStep(dir) {
    const s = scene(), rows = s.lines.map((l, i) => (l.kind === "say" || l.kind === "narr" ? i : -1)).filter((i) => i >= 0);
    const at = rows.findIndex((i) => i >= ed.line), cur = at < 0 ? rows.length - 1 : at;
    const next = rows[Math.max(0, Math.min(rows.length - 1, cur + dir))];
    if (next !== undefined) { ed.line = next; render(); focusLine(); }
  }
  function focusLine() {
    const t = document.querySelector(`[data-text="${ed.line}"]`);
    if (t) { t.focus(); t.scrollIntoView({ block: "nearest" }); }
    document.querySelectorAll("textarea[data-text]").forEach(grow);
  }
  function grow(t) { t.style.height = "auto"; t.style.height = `${t.scrollHeight}px`; }

  // ── ひらく：Edge・Chrome でファイルをえらぶ（2つ同時でもよい）。えらんだファイルには、そのまま保存できる ──
  function fileKey(name) { return Object.keys(ED_FILES).find((k) => ED_FILES[k].name === name); }
  async function open() {
    if (!window.showOpenFilePicker) { ed.msg = "このブラウザーではファイルをひらけません。Edge か Chrome で開いてください"; render(); return; }
    try {
      const hs = await window.showOpenFilePicker({ multiple: true, types: [{ description: "台本", accept: { "text/plain": [".txt"] } }] });
      const got = [];
      for (const h of hs) {
        const k = fileKey(h.name);
        if (!k) { ed.msg = `えらんだのは ${h.name} です。story_text.txt か scenario_draft.txt をえらんでください`; continue; }
        if (ed.dirty[k] && !confirm(`${ED_FILES[k].label}に まだ保存していない分があります。すててファイルの内容をひらきますか？`)) continue;
        ed.docs[k] = edParse(await (await h.getFile()).text());
        ed.handles[k] = h; ed.loaded[k] = true; ed.dirty[k] = false; got.push(ED_FILES[k].label);
        if (k === ed.file) { ed.scene = 0; ed.line = 0; }
      }
      if (got.length) { ed.msg = `${got.join("と")}をひらきました`; if (!ed.loaded[ed.file]) ed.file = fileKey(hs.map((h) => h.name).find(fileKey)) || ed.file; }
    } catch (e) { ed.msg = e && e.name === "AbortError" ? "ひらくのをやめました" : `ひらけませんでした：${e && e.message}`; }
    render();
  }

  // ── 保存：えらんだファイルを、まるごと書きかえる。まだえらんでいなければ、ここでえらぶ ──
  async function save(file = ed.file) {
    const f = ED_FILES[file], body = edSerialize(ed.docs[file]);
    if (!ed.loaded[file] && !ed.dirty[file]) return;
    if (!window.showOpenFilePicker) {
      await navigator.clipboard?.writeText(body).catch(() => {});
      ed.msg = `このブラウザーはファイルに直接書けません。文字をコピーしたので、${f.name} の中身と入れかえてください（Edge か Chrome なら直接保存できます）`;
      render(); return;
    }
    try {
      if (!ed.handles[file]) {
        ed.msg = `godot/story/ の ${f.name} をえらんでください`; render();
        const [h] = await window.showOpenFilePicker({ types: [{ description: f.label, accept: { "text/plain": [".txt"] } }] });
        if (h.name !== f.name) { ed.msg = `えらんだのは ${h.name} です。${f.name} をえらんでください`; render(); return; }
        ed.handles[file] = h;
      }
      const h = ed.handles[file];
      if ((await h.requestPermission?.({ mode: "readwrite" })) === "denied") { ed.msg = "書きこみが許可されませんでした"; render(); return; }
      const w = await h.createWritable(); await w.write(body); await w.close();
      ed.loaded[file] = true; ed.dirty[file] = false; ed.msg = `${f.name} に保存しました（${new Date().toLocaleTimeString()}）`;
    } catch (e) { ed.msg = e && e.name === "AbortError" ? "保存をやめました" : `保存できませんでした：${e && e.message}`; }
    render();
  }

  // ── 操作 ──
  function act(a, v, el) {
    const d = doc(), s = scene();
    ed.msg = "";
    // まだファイルをひらいていないときに書きはじめると、保存でファイルの中身が消えてしまう
    if (!ed.loaded[ed.file] && !ed.dirty[ed.file] && !["file", "scene", "open", "save", "saveAll", "resume", "dropResume"].includes(a)) {
      ed.msg = "先に「ひらく」で台本のファイルをひらいてください"; render(); return;
    }
    if (a === "file") { ed.file = v; ed.scene = 0; ed.line = 0; render(); return; }
    if (a === "scene") { ed.scene = Number(v); ed.line = 0; render(); return; }
    if (a === "newScene") {
      let n = d.scenes.length + 1, id = `scene${n}`;
      const all = new Set([...ed.docs.story.scenes, ...ed.docs.draft.scenes].map((x) => x.id));
      while (all.has(id)) id = `scene${++n}`;
      d.scenes.push({ id, title: "新しい場面", memo: ed.file === "story" ? "いつ出すか" : "", lines: [{ kind: "say", who: SECRETARY_NAME, face: "", text: "" }] });
      ed.scene = d.scenes.length - 1; ed.line = 0; changed(); focusLine(); return;
    }
    if (a === "resume") { ed.docs.story = edParse(ed.resume.story); ed.docs.draft = edParse(ed.resume.draft); ed.dirty = { story: true, draft: true }; ed.resume = null; ed.msg = "前の続きを開きました。保存するとファイルに書きこみます"; render(); return; }
    if (a === "dropResume") { ed.resume = null; autosave(); render(); return; }
    if (a === "open") { open(); return; }
    if (a === "save") { save(); return; }
    if (a === "saveAll") { save("story").then(() => save("draft")); return; }
    if (!s) return;
    if (a === "raw") {
      if (ed.rawMode) { const t = $("edRaw"); if (t) s.lines = edParse(`＃x\n${t.value}`).scenes[0].lines; }
      ed.rawMode = !ed.rawMode; ed.line = 0; changed(); return;
    }
    if (a === "delScene") {
      if (ed.file === "story" && used.has(s.id)) { ed.msg = "ゲームで使っている場面は消せません"; render(); return; }
      if (!confirm(`場面「${s.title || s.id}」を消しますか？`)) return;
      d.scenes.splice(ed.scene, 1); changed(); return;
    }
    if (a === "dupScene") {
      const all = new Set([...ed.docs.story.scenes, ...ed.docs.draft.scenes].map((x) => x.id));
      let n = 2; while (all.has(`${s.id}${n}`)) n++;
      d.scenes.splice(ed.scene + 1, 0, { ...JSON.parse(JSON.stringify(s)), id: `${s.id}${n}`, title: `${s.title}（コピー）` });
      ed.scene++; changed(); return;
    }
    if (a === "moveScene" && !ed.loaded.story && !ed.dirty.story || a === "moveScene" && !ed.loaded.draft && !ed.dirty.draft) {
      ed.msg = "うつす前に「ひらく」で台本と下書きの両方をひらいてください"; render(); return;
    }
    if (a === "moveScene") {
      if (ed.file === "story" && used.has(s.id)) { ed.msg = "ゲームで使っている場面は、下書きへうつせません（複製してからうつしてください）"; render(); return; }
      const to = ed.file === "story" ? "draft" : "story";
      if (ed.docs[to].scenes.some((x) => x.id === s.id)) { ed.msg = `${ED_FILES[to].label}に同じ名前「${s.id}」の場面があります。名前を変えてからうつしてください`; render(); return; }
      d.scenes.splice(ed.scene, 1); ed.docs[to].scenes.push(s);
      ed.dirty[to] = true; ed.msg = `${ED_FILES[to].label}の最後にうつしました。両方のファイルを保存してください`;
      changed(); return;
    }
    const i = Number(v);
    if (a === "add") {
      const last = [...s.lines.slice(0, ed.line + 1)].reverse().find((l) => l.kind === "say");
      const line = v === "say" ? { kind: "say", who: last ? last.who : SECRETARY_NAME, face: "", text: "" } : v === "bg" ? { kind: "bg", place: "森" } : { kind: v, text: "" };
      const at = s.lines.length ? ed.line + 1 : 0;
      s.lines.splice(at, 0, line); ed.line = at; changed(); focusLine(); return;
    }
    if (a === "up" && i > 0) { [s.lines[i - 1], s.lines[i]] = [s.lines[i], s.lines[i - 1]]; ed.line = i - 1; changed(); return; }
    if (a === "down" && i < s.lines.length - 1) { [s.lines[i + 1], s.lines[i]] = [s.lines[i], s.lines[i + 1]]; ed.line = i + 1; changed(); return; }
    if (a === "dup") { s.lines.splice(i + 1, 0, { ...s.lines[i] }); ed.line = i + 1; changed(); focusLine(); return; }
    if (a === "del") { s.lines.splice(i, 1); ed.line = Math.max(0, Math.min(i, s.lines.length - 1)); changed(); return; }
    const l = s.lines[ed.line];
    if (!l) return;
    if (a === "who") {
      if (v === "ナレーション") s.lines[ed.line] = { kind: "narr", text: l.text };
      else s.lines[ed.line] = { kind: "say", who: v, face: l.kind === "say" && speakers.find((p) => p.name === v)?.faces.includes(edMarks(l.face).face) ? l.face : "", text: l.text };
      changed(); focusLine(); return;
    }
    if (a === "face") { l.face = edMark(v, edMarks(l.face).move); changed(); focusLine(); return; }
    if (a === "move") { l.face = edMark(edMarks(l.face).face, v); changed(); focusLine(); return; }
    if (a === "place") { l.place = v; changed(); return; }
    if (a === "ruby" || a === "br" || a === "space") insertAt(a);
  }
  // 文字の道具：えらんだ漢字に《よみ》、改行の ／、全角空白
  function insertAt(kind) {
    const t = document.querySelector(`[data-text="${ed.line}"]`);
    if (!t) return;
    const a = t.selectionStart, b = t.selectionEnd, picked = t.value.slice(a, b);
    let add = kind === "br" ? "／" : "　";
    if (kind === "ruby") {
      if (!picked) { ed.msg = "ふりがなをつけたい漢字を、先にえらんでください"; render(); return; }
      const yomi = prompt(`「${picked}」のよみ（ひらがな）`);
      if (!yomi) return;
      add = /^[一-龠々〆ヵヶ]+$/.test(picked) ? `${picked}《${yomi}》` : `｜${picked}《${yomi}》`;
    }
    t.value = t.value.slice(0, a) + add + t.value.slice(kind === "ruby" ? b : b);
    scene().lines[ed.line].text = t.value;
    const pos = a + add.length;
    changed(); const again = document.querySelector(`[data-text="${ed.line}"]`); if (again) { again.focus(); again.setSelectionRange(pos, pos); }
  }

  document.addEventListener("click", (e) => {
    const st = e.target.closest("[data-stage]");
    if (st) { if (finishFade()) return; const v = st.dataset.stage; if (v === "next") stageStep(1); else if (v === "back") stageStep(-1); return; }
    const b = e.target.closest("[data-ed]");
    if (b) { act(b.dataset.ed, b.dataset.v, b); return; }
    const row = e.target.closest("[data-row]");
    if (row && Number(row.dataset.row) !== ed.line) {
      ed.line = Number(row.dataset.row); const focusText = e.target.matches("textarea");
      renderPicker(); renderStage(); document.querySelectorAll(".edRow").forEach((r) => r.classList.toggle("on", Number(r.dataset.row) === ed.line));
      if (!focusText) focusLine();
    }
  });
  document.addEventListener("focusin", (e) => {
    const t = e.target.closest("[data-text]");
    if (t && Number(t.dataset.text) !== ed.line) { ed.line = Number(t.dataset.text); renderPicker(); renderStage(); document.querySelectorAll(".edRow").forEach((r) => r.classList.toggle("on", Number(r.dataset.row) === ed.line)); }
  });
  // 文字を打つたびに：行を直し、試し見だけ作り直す（打っている欄は作り直さない）
  document.addEventListener("input", (e) => {
    const s = scene();
    if (!s) return;
    const t = e.target;
    if (t.dataset.text !== undefined) { s.lines[Number(t.dataset.text)].text = t.value.replace(/\n/g, "／"); grow(t); }
    else if (t.dataset.field) { s[t.dataset.field] = t.dataset.field === "id" ? t.value.replace(/[^A-Za-z0-9_]/g, "") : t.value; }
    else if (t.id === "edRaw") { s.lines = edParse(`＃x\n${t.value}`).scenes[0].lines; }
    else return;
    ed.dirty[ed.file] = true; autosave();
    clearTimeout(ed.soon); ed.soon = setTimeout(() => {
      const errs = errorsOf(ed.file);
      $("edStatus").innerHTML = `${errs.length ? `<span class="edBad">まちがい ${errs.length}</span>` : `<span class="edGood">まちがいなし</span>`}`;
      $("edErrors").innerHTML = errs.map((x) => `<li>${esc(x)}</li>`).join(""); $("edErrors").hidden = !errs.length;
      $("edTabs").querySelectorAll("button").forEach((b) => { const k = b.dataset.v; b.querySelector("small").textContent = `${ED_FILES[k].name}${ed.dirty[k] ? "・未保存" : ""}`; });
      if (!ed.rawMode) renderStage();
      const btn = document.querySelector(`#edScenes button[data-v="${ed.scene}"] b`); if (btn) btn.textContent = s.title || "（見出しなし）";
    }, 150);
  });
  document.addEventListener("keydown", (e) => {
    if ((e.ctrlKey || e.metaKey) && e.key.toLowerCase() === "s") { e.preventDefault(); save(); return; }
    const t = e.target.closest && e.target.closest("[data-text]");
    if (!t) return;
    if ((e.ctrlKey || e.metaKey) && e.key === "Enter") { e.preventDefault(); act("add", "say"); return; }
    if (e.key === "Enter" && !e.shiftKey) { e.preventDefault(); return; } // 1行は1つのせりふ（改行は ／）
    if (e.altKey && e.key === "ArrowUp") { e.preventDefault(); act("up", t.dataset.text); focusLine(); }
    if (e.altKey && e.key === "ArrowDown") { e.preventDefault(); act("down", t.dataset.text); focusLine(); }
  });
  window.addEventListener("beforeunload", (e) => { if (ed.dirty.story || ed.dirty.draft) { e.preventDefault(); e.returnValue = ""; } });
  window.addEventListener("resize", fitStagePreview);
  render();
  document.querySelectorAll("textarea[data-text]").forEach(grow);
})();
