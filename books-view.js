// 決算書の画面（損益計算書・貸借対照表・キャッシュフロー計算書・仕訳）。
// 数字は CompanyCore の帳簿（state.books）から作る。1年（12か月）ごと、とチャレンジの最後の月に決算をする（closeYear）。
// いまの期の途中も「今期（途中）」として、同じ形で見られる。
let booksView = null; // {period: 決算の番号 or "now", tab: "pl"|"bs"|"cf"|"journal"}

const BOOK_TABS = [["pl", "損益計算書"], ["bs", "貸借対照表"], ["cf", "キャッシュフロー"], ["journal", "仕訳帳"]];

// 決算：期を締めて、決算書を開く
function closeYear(month) {
  const report = CompanyCore.closeBooks(state, month, monsterCost);
  addLog(`第${report.year}期の決算をしました（${report.from}〜${report.to}か月目）。当期純利益 ${bookNumber(report.pl.net)}魔貨。`);
  booksView = { period: state.books.reports.length - 1, tab: "pl", fresh: true };
  if (typeof playSound === "function") playSound("fanfare");
  return report;
}

// いまの期の途中の数字（まだ締めない）
function interimReport() {
  const b = state.books, close = CompanyCore.balanceSheet(state, monsterCost);
  const snap = {}; for (const k of Object.keys(b.open)) snap[k] = close[k];
  return { year: b.year, from: b.from, to: Math.max(b.from, state.turn - 1), open: b.open, close: snap, invest: Math.round(b.invest), buys: { ...b.buys }, interim: true,
    ...CompanyCore.bookStatements(b.open, snap, b.pl, b.cf, b.absorb, b.cashOpen, state.maka) };
}
function booksReport() {
  if (!booksView) return null;
  return booksView.period === "now" ? interimReport() : state.books.reports[booksView.period] || null;
}

// 数字：マイナスは▲（決算書の書き方）
function bookNumber(v) { const n = Math.round(v) || 0; return n < 0 ? `▲${(-n).toLocaleString()}` : n.toLocaleString(); }
const bookName = (k) => CompanyCore.bookAccounts[k]?.name || k;
const bookRow = (label, value, cls = "") => `<tr class="${cls}"><th>${label}</th><td>${value === null ? "" : bookNumber(value)}</td></tr>`;
const bookRows = (lines, keys, sign = 1) => keys.filter((k) => lines[k]).map((k) => bookRow(bookName(k), lines[k] * sign)).join("");
const PL_ORDER = { sales: ["soulGain", "mine"], cost: ["monsterUse", "treasureUse"], sga: ["upkeep", "salary", "ad", "train", "hire", "research", "repair", "move", "depreciation"], other: ["drops", "fx", "gift", "event", "disposal", "other"] };

function plHTML(r) {
  const l = r.pl.lines, p = r.pl;
  return `<table class="bookTable">
    <tr class="bookHead"><th>Ⅰ　売上高</th><td></td></tr>${bookRows(l, PL_ORDER.sales)}${bookRow("売上高　合計", p.sales, "bookSum")}
    <tr class="bookHead"><th>Ⅱ　売上原価</th><td></td></tr>${bookRows(l, PL_ORDER.cost, -1)}${bookRow("売上原価　合計", -p.cost, "bookSum")}
    ${bookRow("売上総利益（あらり）", p.gross, "bookTotal")}
    <tr class="bookHead"><th>Ⅲ　販売費及び一般管理費</th><td></td></tr>${bookRows(l, PL_ORDER.sga, -1)}${bookRow("販売費及び一般管理費　合計", -p.sga, "bookSum")}
    ${bookRow("営業利益", p.operating, "bookTotal")}
    <tr class="bookHead"><th>Ⅳ　営業外・特別の損益（本業以外）</th><td></td></tr>${bookRows(l, PL_ORDER.other)}${bookRow("営業外・特別の損益　合計", p.other, "bookSum")}
    ${bookRow("当期純利益", p.net, "bookGrand")}
  </table>
  <p class="bookNote">魂の取り込み（魔王への上納）${bookNumber(r.absorb)}魔貨は、もうけから出したもの（費用ではない）なので、利益のたくわえから引きます。</p>`;
}

function bsHTML(r) {
  const o = r.open, c = r.close, row = (label, k, cls = "") => `<tr class="${cls}"><th>${label}</th><td>${bookNumber(o[k])}</td><td>${bookNumber(c[k])}</td></tr>`;
  const head = `<tr class="bookCols"><th></th><td>期首</td><td>期末</td></tr>`;
  return `<div class="bookBS">
    <table class="bookTable"><caption>資産の部（持っているもの）</caption>${head}
      ${row("現金（魔貨）", "cash")}${row("魂（棚卸資産）", "souls")}${row("素材", "material")}${row("魔物在庫（倉庫・配置）", "monsters")}${row("商品（宝箱の中身）", "chest")}${row("建物（ダンジョン・工場）", "buildings")}
      ${row("資産　合計", "assets", "bookGrand")}</table>
    <table class="bookTable"><caption>負債・純資産の部（借り・元手・たくわえ）</caption>${head}
      ${row("借入金（魔界銀行のあと払い）", "debt")}${row("負債　合計", "debt", "bookSum")}
      ${row("元手（資本金）", "capital")}${row("利益のたくわえ（利益剰余金）", "retained")}${row("純資産　合計", "equity", "bookSum")}
      <tr class="bookGrand"><th>負債・純資産　合計</th><td>${bookNumber(o.debt + o.equity)}</td><td>${bookNumber(c.debt + c.equity)}</td></tr></table>
  </div>
  <p class="bookNote">左（資産）と右（負債＋純資産）の合計は、いつも同じになります（貸借一致）。「棚卸資産」「在庫」「商品」は、売ったり使ったりするために持っている物のこと。長く働く魔物は、動物園の動物と同じく「備品」に振り替える考え方もあります。</p>`;
}

function cfHTML(r) {
  const l = r.cf.lines, keys = (sec) => Object.keys(l).filter((k) => CompanyCore.bookAccounts[k]?.cf === sec);
  const rows = (sec) => keys(sec).map((k) => bookRow(k === "settle" ? "そのほかの入出金" : k === "upkeep" ? "維持費・給料の支払い" : k === "fx" ? "魂を売った収入" : bookName(k), l[k])).join("");
  return `<table class="bookTable">
    <tr class="bookHead"><th>Ⅰ　営業活動によるキャッシュ・フロー</th><td></td></tr>${rows("op")}${bookRow("営業活動　合計", r.cf.op, "bookSum")}
    <tr class="bookHead"><th>Ⅱ　投資活動によるキャッシュ・フロー</th><td></td></tr>${rows("inv")}${bookRow("投資活動　合計", r.cf.inv, "bookSum")}
    <tr class="bookHead"><th>Ⅲ　財務活動によるキャッシュ・フロー</th><td></td></tr>${r.cf.fin ? bookRow(r.cf.fin > 0 ? "あと払いで借りた（魔界銀行）" : "あと払いを返した（魔界銀行）", r.cf.fin) : ""}${bookRow("財務活動　合計", r.cf.fin, "bookSum")}
    ${bookRow("現金の増減", r.cf.change, "bookTotal")}${bookRow("期首の現金", r.cf.open)}${bookRow("期末の現金", r.cf.close, "bookGrand")}
  </table>
  <p class="bookNote">もうけ（当期純利益 ${bookNumber(r.pl.net)}）と、お金のふえ方（${bookNumber(r.cf.change)}）はちがいます。魂や魔物を持っているあいだは、もうけでもお金にはなっていません。</p>`;
}

// 魔物の種類の名前（game.js の MONSTERS）
function bookMonsterName(id) { return (typeof MONSTERS !== "undefined" && MONSTERS.find((m) => m.id === id)?.name) || "魔物"; }
// 仕訳帳：この期の取引を、借方（左）と貸方（右）にまとめて書く
function journalEntries(r) {
  const l = r.pl.lines, c = r.cf.lines, out = [], add = (debit, credit, v, note) => { const n = Math.round(Math.abs(v)); if (n) out.push({ debit, credit, n, note }); };
  if (l.soulGain) add("魂（棚卸資産）", "魂の獲得高", l.soulGain, "倒れた冒険者の魂を、いつものねだんで記帳");
  if (l.drops) add("現金", "雑収入", l.drops, "生きて帰った冒険者の落とし物（本業以外のもうけ）");
  if (l.mine) add("素材", "素材の産出", l.mine, "工場で掘った素材");
  if (l.monsterUse) add("魔物消耗費", "魔物在庫", l.monsterUse, "戦って減った魔物（在庫から費用へ）");
  if (l.treasureUse) add("宝の持ち出し（売上原価）", "商品（宝箱の中身）", l.treasureUse, "冒険者が持ち帰った宝（お客さんに渡した商品の原価）");
  if (l.upkeep) add("維持費・運搬費", r.cf.fin > 0 ? "現金・借入金" : "現金", l.upkeep, "ダンジョンの維持費と社員の給料");
  for (const k of ["ad", "train", "hire", "research", "repair", "move"]) if (l[k]) add(bookName(k), k === "repair" ? "素材" : "現金・素材", l[k]);
  if (l.depreciation) add("減価償却費", "建物", l.depreciation, "建物のねうちを毎月少しずつ減らす");
  if (c.fx) { const gain = l.fx || 0; add("現金", "魂（棚卸資産）", c.fx - gain, "魂を売った（いつものねだんの分）"); if (gain) add(gain > 0 ? "現金" : "為替差損", gain > 0 ? "為替差益" : "魂（棚卸資産）", gain, "レートがいつもとちがった分"); }
  // 魔物は「魔物在庫」（仕入れた商品と同じ）。種類ごとに「魔物在庫（スライム）／現金」と書く
  const buys = Object.entries(r.buys || {}), named = buys.reduce((n, [, v]) => n + Math.round(v), 0), cash = Math.round(-(c.monsterBuy || 0));
  for (const [id, v] of buys) add(`魔物在庫（${bookMonsterName(id)}）`, "現金", v, "魔物を仕入れた");
  if (cash - named) add("魔物在庫", "現金", cash - named, "魔物を仕入れた");
  if (l.monsterDeal) add(l.monsterDeal > 0 ? "魔物在庫" : "魔物の仕入れの差額", l.monsterDeal > 0 ? "魔物の仕入れの差額" : "魔物在庫", l.monsterDeal, "相場や魔物管理部のおかげで、いつものねだんより安く（高く）買えた分");
  if (c.materialBuy) add("素材", "現金", c.materialBuy, "素材を買った");
  if (r.invest) add("建物", "素材・現金", r.invest, "建てた・掘った・広げた");
  if (l.gift) add("素材・魔物", "もらい物（受贈益）", l.gift);
  if (l.event) add(l.event > 0 ? "持ち物" : "できごとの損益", l.event > 0 ? "できごとの損益" : "持ち物", l.event);
  if (l.disposal) add(l.disposal > 0 ? "現金・素材" : "建物の除却損", "建物", l.disposal, "建物をこわした");
  if (r.absorb) add("利益のたくわえ", "魂（棚卸資産）", r.absorb, "魂を取り込んで魔力にした（魔王への上納）");
  if (r.cf.fin > 0) add("現金", "借入金", r.cf.fin, "払いきれない分を魔界銀行に借りた（あと払い）");
  if (r.cf.fin < 0) add("借入金", "現金", r.cf.fin, "魔界銀行に返した");
  return out;
}
function journalHTML(r) {
  const list = journalEntries(r);
  return `<table class="bookTable bookJournal"><tr class="bookCols"><th>借方（左）</th><td>金額</td><th>貸方（右）</th><td>金額</td></tr>
    ${list.map((e) => `<tr><th>${e.debit}</th><td>${e.n.toLocaleString()}</td><th>${e.credit}</th><td>${e.n.toLocaleString()}</td></tr>${e.note ? `<tr class="bookMemo"><th colspan="4">${e.note}</th></tr>` : ""}`).join("") || '<tr><th colspan="4">この期の取引はまだありません。</th></tr>'}
  </table>
  <p class="bookNote">簿記では、ひとつの取引を左（借方：ふえた物・使った費用）と右（貸方：へった物・もうけ・借り）の両方に、同じ金額で書きます。</p>`;
}

// ミルカのひとこと：数字の読み方
function booksAdvice(r) {
  const p = r.pl, c = r.close, margin = p.sales ? Math.round(p.net / p.sales * 100) : 0, own = c.assets > 0 ? Math.round(c.equity / c.assets * 100) : 0;
  const tips = [];
  tips.push(p.net >= 0 ? `黒字です！ 売上のうち${margin}%がもうけになりました。` : `赤字です。費用（とくに${bookName(Object.entries(p.lines).filter(([, v]) => v < 0).sort((a, b) => a[1] - b[1])[0]?.[0] || "upkeep")}）を見直そう。`);
  tips.push(`持ち物のうち、自分のもの（純資産）は${own}%。${own >= 70 ? "借りが少なく、じょうぶな会社です。" : "あと払いが多めです。早めに返そう。"}`);
  if (r.cf.change < p.net) tips.push("もうけほどお金はふえていません。魂を売るとお金になります。");
  // 簿記のひとこと（台本の bokiTips から、月ごとに1つ）
  const memo = typeof storyLines === "function" && typeof STORY !== "undefined" && STORY.bokiTips ? STORY.bokiTips.lines : [];
  if (memo.length) tips.push(`<span class="bookMemoTip">ミルカの簿記メモ：</span>${memo[(state.turn || 1) % memo.length].text.replace(/\n/g, "")}`);
  return tips;
}

function renderBooks() {
  if (typeof document === "undefined") return;
  let root = document.getElementById("booksModal");
  if (!booksView) { if (root) root.hidden = true; return; }
  if (!root) {
    root = document.createElement("div"); root.id = "booksModal"; root.className = "companyModal booksModal"; root.hidden = true;
    root.innerHTML = '<section class="companyDialog" role="dialog" aria-modal="true" aria-labelledby="booksTitle"><header><b id="booksTitle">決算書</b><button data-books="close" aria-label="閉じる">×</button></header><div id="booksBody"></div></section>';
    document.body.appendChild(root);
    root.addEventListener("click", (e) => {
      const b = e.target.closest("[data-books]"); if (!b) return;
      const act = b.dataset.books;
      if (act === "close") booksView = null;
      else if (act === "tab") booksView.tab = b.dataset.tab;
      else if (act === "period") booksView.period = b.dataset.period === "now" ? "now" : Number(b.dataset.period);
      renderBooks();
    });
  }
  const r = booksReport(); if (!r) { booksView = null; root.hidden = true; return; }
  const periods = state.books.reports.map((p, i) => `<button class="${booksView.period === i ? "active" : ""}" data-books="period" data-period="${i}">第${p.year}期</button>`).join("")
    + `<button class="${booksView.period === "now" ? "active" : ""}" data-books="period" data-period="now">今期（途中）</button>`;
  const tabs = BOOK_TABS.map(([id, name]) => `<button class="${booksView.tab === id ? "active" : ""}" data-books="tab" data-tab="${id}">${name}</button>`).join("");
  const body = { pl: plHTML, bs: bsHTML, cf: cfHTML, journal: journalHTML }[booksView.tab](r);
  const lead = { pl: "この期に、どれだけもうかったか", bs: "期の終わりに、会社が何を持ち、何を借りているか", cf: "お金（魔貨）が、どこから入って、どこへ出たか", journal: "取引を、借方と貸方に分けて書いた記録" }[booksView.tab];
  document.getElementById("booksTitle").textContent = `${r.interim ? "今期の途中の数字" : `第${r.year}期　決算書`}（${r.from}〜${r.to}か月目）`;
  document.getElementById("booksBody").innerHTML = `
    <div class="bookTop"><nav class="bookPeriods">${periods}</nav><div class="bookSummary"><span>当期純利益<b>${bookNumber(r.pl.net)}</b></span><span>売上高<b>${bookNumber(r.pl.sales)}</b></span><span>純資産<b>${bookNumber(r.close.equity)}</b></span><span>現金<b>${bookNumber(r.cf.close)}</b></span></div></div>
    <nav class="bookTabs">${tabs}</nav>
    <p class="bookLead">${lead}　<small>（単位：魔貨）</small></p>
    <div class="bookSheet">${body}</div>
    <ul class="bookAdvice">${booksAdvice(r).map((t) => `<li>${t}</li>`).join("")}</ul>`;
  root.hidden = false;
}
function openBooks() { booksView = { period: state.books.reports.length ? state.books.reports.length - 1 : "now", tab: "pl" }; renderBooks(); }
