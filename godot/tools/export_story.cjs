// 台本（story-text.js の STORY_TEXT）を Godot へ渡す。
//   godot/story/story_text.txt …… 台本の中身そのもの（Godot はこれを読む。直接書きかえず、台本を直したらこれを作り直す）
//   godot/tests/story_fixtures.json …… JS が読んだ結果（場面・行・まちがい）と、せりふの文節の区切り（Godot の tests/story_compare.gd がくらべる）
// 使い方（リポジトリのルートで）：node godot/tools/export_story.cjs
"use strict";
const fs = require("fs"), vm = require("vm"), path = require("path");
const root = path.join(__dirname, "..", "..");
const files = ["company-core.js", "company-storage.js", "dungeon-sim.js", "company-ui.js", "ui-icons.js", "world-gen.js", "game.js", "experience.js", "story-text.js", "story-view.js"];
const context = vm.createContext({ console });
vm.runInContext(files.map(f => fs.readFileSync(path.join(root, f), "utf8")).join("\n"), context);
const run = (code) => vm.runInContext(code, context);

const text = run("STORY_TEXT");
fs.mkdirSync(path.join(__dirname, "..", "story"), { recursive: true });
fs.writeFileSync(path.join(__dirname, "..", "story", "story_text.txt"), text);

// 文節：fadeTextHTML の <span class="ph"> ごとに、中の文字（ふりがなは <ruby>…</ruby> のまま）を1つの文字列に。改行は "\n"
function phrases(line) {
  const html = run("fadeTextHTML")(line);
  const out = [];
  const re = /<span class="ph">([\s\S]*?)<\/span>(?=<span class="ph">|<br>|$)|<br>/g;
  let m;
  while ((m = re.exec(html))) {
    if (m[0] === "<br>") { out.push("\n"); continue; }
    out.push(m[1].replace(/<span class="fadeChar" style="--i:\d+">([\s\S]*?)<\/span>/g, "$1").replace(/<ruby class="fadeChar" style="--i:\d+">/g, "<ruby>"));
  }
  return out;
}
const errors = [];
const scenes = run("parseStory")(text, errors);
const out = { errors, scenes: {} };
for (const [id, s] of Object.entries(scenes)) out.scenes[id] = { title: s.title, lines: s.lines.map(l => ({ who: l.who || null, face: l.face || null, text: l.text, bg: l.bg, phrases: phrases(l.text) })) };
// まちがった台本も読ませて、同じまちがいの文が出るかをくらべる
const bad = "せりふ：前\n＃1x\n＃ok　見出し※メモ\n背景：海\nだれか：こんにちは\nミルカ（ねむい）：ふわぁ\nミルカ（えがお）：はい\nこれは形がちがう\n＃ok　もう一度\n？？？：だれ？\n???：だれだ\n";
const badErrors = [];
const badScenes = run("parseStory")(bad, badErrors);
out.bad = { source: bad, errors: badErrors, scenes: Object.fromEntries(Object.entries(badScenes).map(([id, s]) => [id, { title: s.title, lines: s.lines.map(l => ({ who: l.who || null, face: l.face || null, text: l.text, bg: l.bg })) }])) };
fs.writeFileSync(path.join(__dirname, "..", "tests", "story_fixtures.json"), JSON.stringify(out));
console.log(`台本：${Object.keys(scenes).length}場面、まちがい${errors.length}件 → godot/story/story_text.txt`);
