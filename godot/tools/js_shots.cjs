// JS版（index.html）を、Godot の写真と同じ状態にして写真をとる。見くらべ用（確認の道具で、テストではない）。
//   1) MAOU_SHOT_STATE=1 xvfb-run godot --path godot --resolution 1280x720 --script res://tests/ui_shot.gd -- <フォルダ>
//      → <フォルダ>/<名前>.png と、そのときの状態 <名前>.json ができる
//   2) node godot/tools/js_shots.cjs <フォルダ> [出力フォルダ]
//      → 出力フォルダ（なければ <フォルダ>/js）に JS版の <名前>.png と、上に JS・下に Godot をならべた pair_<名前>.png
// 状態は JSON をそのまま state に入れる（セーブの検証は通さない）。開く画面は下の SHOTS で名前ごとに決める。
const path = require("path"), fs = require("fs"), { chromium } = require("playwright");

const dir = process.argv[2];
if (!dir) { console.log("使い方：node godot/tools/js_shots.cjs <Godot の写真のフォルダ> [出力フォルダ]"); process.exit(1); }
const out = process.argv[3] || path.join(dir, "js");
fs.mkdirSync(out, { recursive: true });
const indexUrl = "file://" + path.resolve(__dirname, "../../index.html");

// 名前の頭 → ページの中で動かす文（state を入れたあと）。会話（talk_）は state のとおりに出る。
const D = "state.dungeons[0]";
const SHOTS = [
  [/^04_build/, `openDrawer("build")`],
  [/^0[67]_rooms/, `openRoomsEditor(${D}.id)`],
  [/^08_rooms_trial/, `openRoomsEditor(${D}.id); roomsTrialStart(${D})`, 2500],
  [/^11_report/, `state.reportOpen = true`],
  [/^13_patrol/, `openPatrol(${D}.name + "の巡回：来月の予想", patrolInput(${D}, forecastMonth(${D})), "予想")`, 300],
  [/^14_patrol/, `openPatrol(${D}.name + "の巡回：来月の予想", patrolInput(${D}, forecastMonth(${D})), "予想")`, 6000],
  [/^15_research/, `openDrawer("research")`],
  [/^16_log/, `openDrawer("log")`],
  [/^17_admin/, `openCompanyAdmin("list")`],
  [/^18_admin/, `openCompanyAdmin("people")`],
  [/^19_admin/, `openCompanyAdmin("facilities")`],
  [/^20_admin/, `openCompanyAdmin("goals")`],
  [/^21_depts/, `openDepts()`],
  [/^22_depts/, `deptsSel = "finance"; openDepts()`],
  [/^23_depts/, `openDepts(); deptsView.pick = "craft"; renderDepts()`],
  [/^24_pr/, `openDepts("pr")`],
  [/^25_workshop/, `openWorkshop()`],
  [/^26_forge/, `openWorkshop(null, "forge")`],
  [/^27_licenses/, `openCompanyAdmin("licenses")`],
  [/^28_books/, `openBooks()`],
  [/^29_books_(\w+)/, (m) => `openBooks(); booksView.tab = "${m[1]}"; renderBooks()`],
  [/^30_score/, `state.scoreOpen = true; renderExperience()`],
];

(async () => {
  const browser = await chromium.launch();
  const page = await browser.newPage({ viewport: { width: 1280, height: 720 }, deviceScaleFactor: 1 });
  page.on("pageerror", (e) => console.log("  ページのエラー：", e.message));
  const names = fs.readdirSync(dir).filter((f) => f.endsWith(".json")).map((f) => f.slice(0, -5)).sort();
  for (const name of names) {
    if (/^0[12]_/.test(name)) continue; // タイトルとセーブえらびは state と関係ないので別にとる
    const json = fs.readFileSync(path.join(dir, name + ".json"), "utf8");
    await page.goto(indexUrl);
    await page.waitForTimeout(300);
    let code = "", wait = 600;
    for (const [re, act, w] of SHOTS) { const m = name.match(re); if (m) { code = typeof act === "function" ? act(m) : act; wait = w || wait; break; } }
    const talkB = /^talk_.*_b$/.test(name);
    const err = await page.evaluate(({ json, code }) => {
      try {
        chooseSlot(1); titleOpen = false; saveReady = false;
        state = JSON.parse(json);
        prepareCompany(); syncSouls();
        state.reportOpen = Boolean(state.settlement);
        render(); renderExperience();
        if (code) { (0, eval)(code); render(); }
        return null;
      } catch (e) { return String(e && e.stack || e); }
    }, { json, code });
    if (err) console.log(name, "うまく開けない：", err.split("\n")[0]);
    if (talkB) { // 会話の3行目
      for (let i = 0; i < 2; i++) { await page.evaluate(() => { talkLine = Math.min(talkLine + 1, 99); renderTalk?.(); }).catch(() => {}); }
    }
    await page.waitForTimeout(wait);
    if (/^talk_/.test(name)) await page.evaluate(() => document.querySelectorAll(".fadeChar").forEach((e) => { e.style.animation = "none"; e.style.opacity = 1; }));
    await page.screenshot({ path: path.join(out, name + ".png") });
    console.log("shot", name);
  }
  // 上に JS、下に Godot をならべる
  const pair = await browser.newPage({ viewport: { width: 1280, height: 1460 }, deviceScaleFactor: 1 });
  for (const name of names) {
    const js = path.join(out, name + ".png"), gd = path.join(dir, name + ".png");
    if (!fs.existsSync(js) || !fs.existsSync(gd)) continue;
    const src = (f) => "data:image/png;base64," + fs.readFileSync(f).toString("base64"); // about:blank からは file:// の絵を読めない
    await pair.setContent(`<body style="margin:0;background:#000;color:#fff;font:14px sans-serif">
      <div style="height:20px">JS：${name}</div><img src="${src(js)}" style="display:block;width:1280px;height:720px">
      <div style="height:20px">Godot</div><img src="${src(gd)}" style="display:block;width:1280px;height:720px"></body>`);
    await pair.waitForTimeout(100);
    await pair.screenshot({ path: path.join(out, "pair_" + name + ".png") });
  }
  await browser.close();
})();
