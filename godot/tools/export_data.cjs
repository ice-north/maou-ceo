// company-core.js の表（パーツ・資格・大きさなど）を、Godot の scripts/core/core_data.gd に書き出す。
// 表を手で書き写すと JS とずれるので、表はいつもこれで作る。使い方（リポジトリのルートで）：node godot/tools/export_data.cjs
const fs = require("fs"), path = require("path");
const root = path.join(__dirname, "..", "..");
const C = require(path.join(root, "company-core.js"));
const NAMES = ["dungeonSizes", "FIRST_BUILD", "MAX_SIZE", "dungeonKinds", "LUXURY_JOY", "RUIN_AWARENESS", "roomParts", "PART_STEPS", "LICENSES", "LICENSE_IDS", "DANGER_STEPS", "STORE_ROLES", "ROLE_SYNERGY", "SPRING_NEAR", "ENTRANCE_COST", "TEMPLATE_COST", "SIMPLE_TEMPLATE_COST", "BEGINNER_MONTHS", "GRID_W", "GRID_H", "GRID_CELLS", "MONSTER_MARKET_FROM", "MONSTER_NEWS_FROM", "MARKET_KINDS", "SOUL_NEWS_FROM", "LIKE_IDS", "JOB_STAT", "CANDIDATE_COUNT", "GUARD_MAX", "BOOKS_SALE", "SECRETARY", "STATS", "STAT_IDS", "raceStats", "DEPT_STAT", "GENERAL_SEATS", "MONTH_THEMES", "DEPT_RESEARCH_MAX", "GRADE_S", "RIVAL", "survey", "DEPTS", "DEPT_IDS", "deptSkills", "craftSkills", "CRAFT_SOUL_LEVELS", "craftShapes", "craftSouls", "craftColors", "FORGE_MAX", "forgeParts", "forgeCosts", "bookAccounts", "BOOK_YEAR", "DEPRECIATION", "levelCaps", "chestItems", "CHEST_IDS", "ranks", "soulPower", "rumor", "sweetZone", "soulTypes", "candidates", "scenarios", "monsterRoles"];
const missing = NAMES.filter(n => C[n] === undefined);
if (missing.length) { console.error("company-core.js にない名前：" + missing.join(", ")); process.exit(1); }
// JSON はそのまま GDScript の式になる（キーは文字。JS のオブジェクトのキーもいつも文字）
const lines = ["extends RefCounted", "# 自動で作ったファイル（godot/tools/export_data.cjs）。手で直さない。company-core.js の表を変えたら作り直す", ""];
for (const n of NAMES) lines.push(`const ${n} = ${JSON.stringify(C[n])}`);
fs.writeFileSync(path.join(__dirname, "..", "scripts", "core", "core_data.gd"), lines.join("\n") + "\n");
console.log(`${NAMES.length}個の表を書き出しました`);
