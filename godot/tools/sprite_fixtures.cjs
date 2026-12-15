// pixel-sprites.js のドット絵を全部書き出す（Godot の scripts/pixel_sprites.gd と同じかを tests/sprite_compare.gd でくらべる）
const fs = require("fs"), path = require("path");
const PS = require(path.join(__dirname, "../../pixel-sprites.js"));
const out = { frames: {}, treasures: {} };
for (const id of PS.IDS) for (const dir of ["down", "up", "right"]) for (const f of [0, 1]) out.frames[`${id}|${dir}|${f}`] = PS.frame(id, dir, f).px.map((c) => c || "");
for (const shape of ["ring", "sword", "staff", "crown"]) for (const metal of ["#c9a85a", "#8fa0b8", "#b05a4a"]) for (const soul of ["none", "normal", "silver", "gold", "rainbow"]) out.treasures[`${shape}|${metal}|${soul}`] = PS.treasure(shape, metal, soul).px.map((c) => c || "");
fs.writeFileSync(path.join(__dirname, "../tests/sprite_fixtures.json"), JSON.stringify(out));
console.log("frames", Object.keys(out.frames).length, "treasures", Object.keys(out.treasures).length);
