// 世界地図の地形づくり（DOMなし）。種(seed)から高さと湿り気の場を作り、
// 陸の形（海岸線）・地形・川を決める。同じ種なら いつも同じ地図になる。
const WorldGen = (() => {
  const Math = globalThis.Math, Map = globalThis.Map, Float32Array = globalThis.Float32Array; // 手元に置いて速く読む
  const STEP = 12; // 海岸線をとる方眼の細かさ

  function hash(ix, iy, seed) {
    let h = Math.imul(ix, 374761393) ^ Math.imul(iy, 668265263) ^ Math.imul(seed, 1442695041);
    h = Math.imul(h ^ (h >>> 13), 1274126177);
    return ((h ^ (h >>> 16)) >>> 0) / 4294967296;
  }
  function valueNoise(x, y, seed) {
    const ix = Math.floor(x), iy = Math.floor(y), fx = x - ix, fy = y - iy;
    const u = fx * fx * (3 - 2 * fx), v = fy * fy * (3 - 2 * fy);
    const a = hash(ix, iy, seed), b = hash(ix + 1, iy, seed), c = hash(ix, iy + 1, seed), d = hash(ix + 1, iy + 1, seed);
    return (a + (b - a) * u + (c - a) * v + (a - b - c + d) * u * v) * 2 - 1;
  }
  function fbm(x, y, seed, octaves = 5) {
    let sum = 0, amp = 0.5, freq = 1, norm = 0;
    for (let i = 0; i < octaves; i++) {
      sum += valueNoise(x * freq, y * freq, seed + i * 101) * amp;
      norm += amp; amp *= 0.5; freq *= 2.03;
    }
    return sum / norm;
  }
  function rng(seed) {
    let value = seed >>> 0;
    return () => {
      value += 0x6D2B79F5;
      let t = value;
      t = Math.imul(t ^ (t >>> 15), t | 1);
      t ^= t + Math.imul(t ^ (t >>> 7), t | 61);
      return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
    };
  }

  // 大陸の中心と大きさ。大陸5つ（大きいもの2つ）と島
  const plans = new Map();
  function plan(seed, W, H) {
    const key = `${seed}|${W}|${H}`;
    if (plans.has(key)) return plans.get(key);
    const r = rng(seed ^ 0x5bd1e995), blobs = [];
    // 陸を大きめにして、街と街の間にダンジョンを建てる場所を広くとる（ユーザー指示）
    const sizes = [[560, 380], [500, 340], [400, 280], [360, 250], [300, 220]];
    for (const [rx, ry] of sizes) {
      let best = null;
      for (let t = 0; t < 40; t++) {
        const c = { x: 300 + r() * (W - 600), y: 260 + r() * (H - 520) };
        const gap = Math.min(Infinity, ...blobs.map((b) => Math.hypot((b.x - c.x) / (b.rx + rx), (b.y - c.y) / (b.ry + ry))));
        if (!best || gap > best.gap) best = { ...c, gap };
      }
      const k = 0.85 + r() * 0.3;
      blobs.push({ x: best.x, y: best.y, rx: rx * k, ry: ry * k, angle: r() * Math.PI, weight: 1 });
    }
    for (let i = 0; i < 12; i++) {
      const rx = 45 + r() * 70;
      blobs.push({ x: 120 + r() * (W - 240), y: 110 + r() * (H - 220), rx, ry: rx * (0.6 + r() * 0.4), angle: r() * Math.PI, weight: 0.75 });
    }
    const p = { blobs, seed };
    plans.set(key, p);
    if (plans.size > 8) plans.delete(plans.keys().next().value);
    return p;
  }

  // 高さ：0より上が陸。ふちに近いほど海になる
  function elevation(x, y, seed, W, H) {
    const p = plan(seed, W, H);
    const wx = x + fbm(x / 260, y / 260, seed + 11, 3) * 110;
    const wy = y + fbm(x / 260 + 40, y / 260 + 40, seed + 17, 3) * 110;
    // 大陸どうしが重なる所は海峡にする（いちばん近い大陸と2番目の大陸の差を見る）
    let first = -1, second = -1, isle = -1;
    for (const b of p.blobs) {
      const c = Math.cos(b.angle), s = Math.sin(b.angle), dx = wx - b.x, dy = wy - b.y;
      const u = (dx * c + dy * s) / b.rx, v = (-dx * s + dy * c) / b.ry;
      const m = (1 - Math.hypot(u, v)) * b.weight;
      if (b.weight < 1) isle = Math.max(isle, m);
      else if (m > first) { second = first; first = m; }
      else if (m > second) second = m;
    }
    const mask = Math.max(first - Math.max(0, second + 0.3) * 2.2, isle);
    const detail = fbm(x / 150, y / 150, seed + 3, 5);
    const margin = Math.min(x, y, W - x, H - y);
    const edge = Math.min(1, Math.max(0, (margin - 30) / 110));
    return (mask * 0.95 + detail * 0.32 + 0.04) * edge - (1 - edge) * 0.6;
  }
  // 山なみ（尾根のような細長い高まり）
  function ridge(x, y, seed) {
    const n = 1 - Math.abs(fbm(x / 230, y / 230, seed + 29, 4));
    return n * n;
  }
  function moisture(x, y, seed) {
    return fbm(x / 210, y / 210, seed + 47, 4);
  }

  // 陸の上の地形：海辺は別に決める。山・湿地・森・平地
  function landTerrain(x, y, seed, W, H) {
    return classify(elevation(x, y, seed, W, H), x, y, seed);
  }
  // 高さ e がわかっているときの地形（絵を描くときに高さを使い回す）
  function classify(e, x, y, seed) {
    const r = ridge(x, y, seed), m = moisture(x, y, seed);
    if (r * 0.75 + e * 0.55 > 0.93) return "mountain";
    if (e < 0.34 && m > 0.06) return "swamp";
    if (m > -0.06 + e * 0.15) return "forest";
    return "plains";
  }

  // 方眼の高さ → 海岸線（つながった輪）。marching squares で、陸を同じ側に見て回る
  function contours(values, cols, rows, step) {
    const at = (i, j) => values[j * cols + i];
    const segs = new Map();
    const pointOn = (key, i1, j1, i2, j2) => {
      const a = at(i1, j1), b = at(i2, j2), t = a / (a - b);
      return { key, x: (i1 + (i2 - i1) * t) * step, y: (j1 + (j2 - j1) * t) * step };
    };
    for (let j = 0; j < rows - 1; j++) for (let i = 0; i < cols - 1; i++) {
      const corners = [[i, j], [i + 1, j], [i + 1, j + 1], [i, j + 1]];
      const land = corners.map(([a, b]) => at(a, b) > 0);
      if (land.every(Boolean) || !land.some(Boolean)) continue;
      const keys = [`h${i},${j}`, `v${i + 1},${j}`, `h${i},${j + 1}`, `v${i},${j}`];
      const cross = [];
      for (let k = 0; k < 4; k++) {
        const n = (k + 1) % 4;
        if (land[k] !== land[n]) cross.push({ ...pointOn(keys[k], ...corners[k], ...corners[n]), enter: !land[k] });
      }
      let pairs;
      if (cross.length === 2) pairs = [cross[0].enter ? [cross[0], cross[1]] : [cross[1], cross[0]]];
      else {
        const center = (at(i, j) + at(i + 1, j) + at(i + 1, j + 1) + at(i, j + 1)) / 4 > 0;
        const [c0, c1, c2, c3] = cross;
        // c0 と c2 は同じ向き。真ん中が陸なら陸どうしをつなぐ
        pairs = center === c0.enter ? [[c0, c3], [c2, c1]] : [[c0, c1], [c2, c3]];
        pairs = pairs.map(([a, b]) => (a.enter ? [a, b] : [b, a]));
      }
      for (const [a, b] of pairs) segs.set(a.key, { from: a, to: b.key });
    }
    const loops = [];
    while (segs.size) {
      const [startKey] = segs.keys();
      const loop = [];
      let key = startKey;
      while (segs.has(key)) {
        const s = segs.get(key);
        segs.delete(key);
        loop.push({ x: s.from.x, y: s.from.y });
        key = s.to;
      }
      if (loop.length >= 3) loops.push(loop);
    }
    return loops;
  }

  function area(poly) {
    let a = 0;
    for (let i = 0, j = poly.length - 1; i < poly.length; j = i++) a += (poly[j].x * poly[i].y - poly[i].x * poly[j].y);
    return a / 2;
  }
  function simplify(points, eps) {
    // 輪を2つに分けて Douglas-Peucker
    const far = points.reduce((best, p, i) => (Math.hypot(p.x - points[0].x, p.y - points[0].y) > Math.hypot(points[best].x - points[0].x, points[best].y - points[0].y) ? i : best), 0);
    const dp = (pts) => {
      if (pts.length < 3) return pts;
      const a = pts[0], b = pts[pts.length - 1], len = Math.hypot(b.x - a.x, b.y - a.y) || 1;
      let idx = 0, max = 0;
      for (let i = 1; i < pts.length - 1; i++) {
        const d = Math.abs((b.x - a.x) * (a.y - pts[i].y) - (a.x - pts[i].x) * (b.y - a.y)) / len;
        if (d > max) { max = d; idx = i; }
      }
      if (max <= eps) return [a, b];
      return [...dp(pts.slice(0, idx + 1)).slice(0, -1), ...dp(pts.slice(idx))];
    };
    const first = dp(points.slice(0, far + 1)), second = dp([...points.slice(far), points[0]]);
    return [...first.slice(0, -1), ...second.slice(0, -1)];
  }

  // 陸の形（多角形の配列）。湖（穴）と小さすぎる島は除く
  function lands(seed, W, H) {
    const cols = Math.floor(W / STEP) + 1, rows = Math.floor(H / STEP) + 1;
    const values = new Float32Array(cols * rows);
    for (let j = 0; j < rows; j++) for (let i = 0; i < cols; i++) {
      const edge = i === 0 || j === 0 || i === cols - 1 || j === rows - 1;
      const v = edge ? -1 : elevation(i * STEP, j * STEP, seed, W, H);
      values[j * cols + i] = Math.abs(v) < 1e-6 ? -1e-6 : v;
    }
    const loops = contours(values, cols, rows, STEP);
    const biggest = loops.reduce((best, l) => (Math.abs(area(l)) > Math.abs(best ? area(best) : 0) ? l : best), null);
    if (!biggest) return [];
    const sign = Math.sign(area(biggest));
    return loops
      .filter((l) => Math.sign(area(l)) === sign && Math.abs(area(l)) > 2600)
      .sort((a, b) => Math.abs(area(b)) - Math.abs(area(a)))
      .slice(0, 60)
      .map((l) => {
        let eps = 2.5, out = simplify(l, eps);
        while (out.length > 900) out = simplify(l, (eps *= 1.5));
        return out.map((p) => ({ x: Math.round(p.x * 10) / 10, y: Math.round(p.y * 10) / 10 }));
      })
      .filter((l) => l.length >= 3);
  }

  // 川：高い所から、いちばん低くなる向きへ海まで流す（isLand は陸かどうかを答える関数）
  function rivers(seed, W, H, isLand) {
    const r = rng(seed ^ 0x2545f491), result = [];
    const starts = [];
    for (let t = 0; t < 900 && starts.length < 60; t++) {
      const p = { x: 80 + r() * (W - 160), y: 80 + r() * (H - 160) };
      if (!isLand(p)) continue;
      const e = elevation(p.x, p.y, seed, W, H) + ridge(p.x, p.y, seed) * 0.35;
      if (e > 0.62) starts.push(p);
    }
    const near = (a, list, d) => list.some((riv) => riv.some((q) => Math.hypot(q.x - a.x, q.y - a.y) < d));
    for (const s of starts) {
      if (result.length >= 14 || near(s, result, 110)) continue;
      const path = [{ x: s.x, y: s.y }];
      let p = s, ok = false, prevAngle = null;
      for (let k = 0; k < 220; k++) {
        const here = elevation(p.x, p.y, seed, W, H);
        let best = null;
        for (let a = 0; a < 16; a++) {
          const ang = (a / 16) * Math.PI * 2;
          if (prevAngle !== null && Math.cos(ang - prevAngle) < 0.2) continue;
          const q = { x: p.x + Math.cos(ang) * 14, y: p.y + Math.sin(ang) * 14 };
          const e = elevation(q.x, q.y, seed, W, H);
          if (!best || e < best.e) best = { q, e, ang };
        }
        if (!best) break;
        // くぼ地では低くならなくても少しだけ進む（湖で止まらないように）
        if (best.e > here + 0.02) break;
        p = best.q; prevAngle = best.ang;
        if (!isLand(p)) { path.push(p); ok = true; break; }
        if (near(p, result, 12)) { path.push(p); ok = true; break; }
        path.push(p);
      }
      if (ok && path.length >= 7) result.push(path.map((q) => ({ x: Math.round(q.x), y: Math.round(q.y) })));
    }
    return result;
  }

  return { elevation, ridge, moisture, landTerrain, classify, lands, rivers, contours, simplify, area, fbm };
})();
if (typeof module !== "undefined") module.exports = WorldGen;
