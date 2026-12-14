"use strict";

// 画面のアイコン（線で描くSVG）。classic scriptのグローバルとして使う
const UI_ICONS = {
  calendar: '<rect x="3" y="5" width="18" height="16" rx="2"/><path d="M3 10h18M8 3v4M16 3v4"/>',
  coin: '<circle cx="12" cy="12" r="8.5"/><path d="M12 7v10M14.8 9.3H11a1.8 1.8 0 0 0 0 3.6h2a1.8 1.8 0 0 1 0 3.6H9.2"/>',
  material: '<path d="M12 3 4 7.5v9L12 21l8-4.5v-9z"/><path d="M4 7.5 12 12l8-4.5M12 12v9"/>',
  monster: '<path d="M4.5 19c0-7 3.5-11 7.5-11s7.5 4 7.5 11z"/><path d="M9.5 13.5v1M14.5 13.5v1M7 8 5.5 4.5 9.5 7M17 8l1.5-3.5L14.5 7"/>',
  rival: '<path d="M5 20c0-6 3-10 7-10s7 4 7 10"/><path d="M8 11 6 4l4 4M16 11l2-7-4 4M10 15l1 1M14 15l-1 1"/>',
  crown: '<path d="M4 18h16M4.5 18 3 8l5 4 4-7 4 7 5-4-1.5 10z"/>',
  soul: '<path d="M12 3c3.5 4 6.5 6.5 6.5 10.5a6.5 6.5 0 0 1-13 0c0-2.4 1.1-4 2.4-5.2 0 2.2 1 3.3 2.3 3.3 0-3.2-.3-5.4 1.8-8.6z"/>',
  next: '<path d="M6 5v14l9-7z" fill="currentColor"/><path d="M18 5v14"/>',
  castle: '<path d="M4 21V9h3V5h2v4h2V5h2v4h2V5h2v4h3v12z"/><path d="M10 21v-4a2 2 0 0 1 4 0v4"/>',
  pickaxe: '<path d="M4 20 13.5 10.5"/><path d="M7 5.5C11 3 16 3.5 20 8M12.5 4C16 4 19.5 7 20 11"/>',
  people: '<circle cx="9" cy="8" r="3.2"/><path d="M3 20c0-3.6 2.7-6 6-6s6 2.4 6 6"/><circle cx="17" cy="9" r="2.6"/><path d="M15.5 14.2c3 .2 5.5 2.2 5.5 5.3"/>',
  shop: '<path d="M3 9.5 5 4h14l2 5.5"/><path d="M3 9.5h18a3 3 0 0 1-6 0 3 3 0 0 1-6 0 3 3 0 0 1-6 0z"/><path d="M5 13v8h14v-8M10 21v-5h4v5"/>',
  cart: '<path d="M3 4h2.2l2.4 11h10.8l2.1-8H6.4"/><circle cx="9" cy="19.5" r="1.3"/><circle cx="17" cy="19.5" r="1.3"/>',
  target: '<circle cx="12" cy="12" r="8.5"/><circle cx="12" cy="12" r="5"/><circle cx="12" cy="12" r="1.4" fill="currentColor"/>',
  book: '<path d="M4 5.5A2.5 2.5 0 0 1 6.5 3H20v15H6.5A2.5 2.5 0 0 0 4 20.5z"/><path d="M4 20.5A2.5 2.5 0 0 1 6.5 18H20v3H6.5"/>',
  scroll: '<path d="M9 6h11M9 12h11M9 18h11"/><circle cx="5" cy="6" r="1" fill="currentColor"/><circle cx="5" cy="12" r="1" fill="currentColor"/><circle cx="5" cy="18" r="1" fill="currentColor"/>',
  trophy: '<path d="M8 4h8v5a4 4 0 0 1-8 0z"/><path d="M8 5.5H4.5v1.5A3 3 0 0 0 8 10M16 5.5h3.5v1.5A3 3 0 0 1 16 10M12 13v4M8.5 21h7M9.5 17h5"/>',
  save: '<path d="M5 3h11l3 3v15H5z"/><path d="M8 3v5h7V3M8 21v-7h8v7"/>',
  load: '<path d="M3 7.5A2.5 2.5 0 0 1 5.5 5H9l2 2h7.5A2.5 2.5 0 0 1 21 9.5v8a2.5 2.5 0 0 1-2.5 2.5h-13A2.5 2.5 0 0 1 3 17.5z"/>',
  sound: '<path d="M4 9h4l5-4v14l-5-4H4z"/><path d="M16.5 9a4 4 0 0 1 0 6M19 6.5a7.5 7.5 0 0 1 0 11"/>',
  mute: '<path d="M4 9h4l5-4v14l-5-4H4z"/><path d="M16 9.5l5 5M21 9.5l-5 5"/>',
  menu: '<path d="M4 6h16M4 12h16M4 18h16"/>',
  reset: '<path d="M4.5 12a7.5 7.5 0 1 0 2.2-5.3"/><path d="M4 4v4h4"/>',
  zoomIn: '<circle cx="11" cy="11" r="7"/><path d="M16.5 16.5 21 21M11 8v6M8 11h6"/>',
  zoomOut: '<circle cx="11" cy="11" r="7"/><path d="M16.5 16.5 21 21M8 11h6"/>',
  fit: '<path d="M4 9V4h5M20 9V4h-5M4 15v5h5M20 15v5h-5"/>',
  close: '<path d="M6 6l12 12M18 6 6 18"/>',
  door: '<path d="M5 21V5a2 2 0 0 1 2-2h10a2 2 0 0 1 2 2v16M3 21h18"/><circle cx="14.5" cy="12.5" r="1" fill="currentColor"/>',
  path: '<path d="M4 20c4-2 4-6 8-8s4-6 8-8"/><path d="M5 12h.01M9 6h.01M15 19h.01M19 13h.01"/>',
  chest: '<rect x="3" y="9" width="18" height="11" rx="1.5"/><path d="M3 9a5 5 0 0 1 5-5h8a5 5 0 0 1 5 5M3 13h18"/><rect x="10.5" y="11.5" width="3" height="4" rx=".8"/>',
  trap: '<path d="M3 20h18M5 20l2.5-8 2.5 8M10 20l2-11 2 11M14 20l2.5-8 2.5 8"/>',
  wide: '<path d="M4 3v18M20 3v18"/><path d="M12 4v3M12 10.5v3M12 17v3"/>',
  torch: '<path d="M10 11h4l-1 10h-2z"/><path d="M12 2c2 2.2 3 3.8 3 5.4A3 3 0 0 1 12 10a3 3 0 0 1-3-2.6C9 5.8 10 4.2 12 2z"/>',
  moon: '<path d="M20 14.5A8 8 0 0 1 9.5 4a8 8 0 1 0 10.5 10.5z"/>',
  eraser: '<path d="m8 20-4.5-4.5a1.5 1.5 0 0 1 0-2.1L13.4 3.5a1.5 1.5 0 0 1 2.1 0l5 5a1.5 1.5 0 0 1 0 2.1L11 20zM8 20h12M9 8l7 7"/>',
  move: '<path d="M12 3v18M3 12h18M12 3 9 6M12 3l3 3M12 21l-3-3M12 21l3-3M3 12l3-3M3 12l3 3M21 12l-3-3M21 12l-3 3"/>',
  spring: '<path d="M12 3c3 4 5 6.6 5 9.3A5 5 0 0 1 7 12.3C7 9.6 9 7 12 3z"/><path d="M4 20c2.5-1.4 5-1.4 8 0s5.5 1.4 8 0"/>',
  secret: '<rect x="4" y="3" width="16" height="18" rx="1"/><path d="M4 9h16M4 15h16M10 3v6M14 9v6M10 15v6"/><path d="M17 12h.01"/>',
  pit: '<ellipse cx="12" cy="9" rx="8" ry="3"/><path d="M4 9v4c0 1.7 3.6 3 8 3s8-1.3 8-3V9"/><path d="M12 13v7M9 18l3 2 3-2"/>',
  key: '<circle cx="8" cy="12" r="4"/><path d="M12 12h9M18 12v3M21 12v2"/>',
  door: '<path d="M6 21V5a6 6 0 0 1 12 0v16"/><path d="M4 21h16"/><rect x="10" y="12" width="4" height="4" rx="1"/><path d="M12 12v-1.5a1.2 1.2 0 0 1 0 0"/>',
  bench: '<path d="M4 11h16M5 11v-3h14v3M6 11v7M18 11v7M4 15h16"/>',
  decor: '<path d="M12 3l2.4 4.9 5.4.8-3.9 3.8.9 5.4L12 15.4 7.2 17.9l.9-5.4L4.2 8.7l5.4-.8z"/><path d="M8 21h8"/>',
  sign: '<path d="M12 21V3"/><path d="M12 5h7l2 2.5-2 2.5h-7z"/><path d="M12 12H5l-2 2.5L5 17h7"/>',
  comfort: '<path d="M3 11l9-7 9 7"/><path d="M5 10v10h14V10"/><path d="M10 20v-5h4v5"/>',
  tunnel: '<path d="M3 20V12a9 9 0 0 1 18 0v8"/><path d="M8 20v-6a4 4 0 0 1 8 0v6"/><path d="M12 6v2"/>',
  guard: '<path d="M12 3l7 3v5c0 4.5-3 8-7 10-4-2-7-5.5-7-10V6z"/><circle cx="12" cy="11" r="2.5"/><path d="M8 11h1.5M14.5 11H16"/>',
  undo: '<path d="M9 7H4V2"/><path d="M4 7a9 9 0 1 1-1.6 6"/>',
  flow: '<path d="M3 17c4 0 4-10 9-10s5 10 9 10"/><circle cx="6" cy="14" r="1.5"/><circle cx="12" cy="7" r="1.5"/><circle cx="18" cy="14" r="1.5"/>',
  org: '<rect x="9" y="3" width="6" height="5" rx="1"/><rect x="2.5" y="16" width="6" height="5" rx="1"/><rect x="9" y="16" width="6" height="5" rx="1"/><rect x="15.5" y="16" width="6" height="5" rx="1"/><path d="M12 8v4M5.5 16v-4h13v4M12 12v4"/>',
  anvil: '<path d="M3 7h13a5 5 0 0 0 5 3v1a6 6 0 0 1-6 3h-1l1 4h3v2H6v-2h3l1-4H8a5 5 0 0 1-5-5z"/>',
  build: '<path d="m14 6 4-4 4 4-4 4zM16 8 4 20M3 16l5 5"/>',
  bulb: '<path d="M9 18h6M10 21h4"/><path d="M12 3a6 6 0 0 0-4 10.5c.7.7 1 1.5 1 2.5h6c0-1 .3-1.8 1-2.5A6 6 0 0 0 12 3z"/>',
  hourglass: '<path d="M6 3h12M6 21h12M7 3c0 5 10 5 10 9s-10 4-10 9M17 3c0 5-10 5-10 9s10 4 10 9"/>',
  debt: '<path d="M6 3h9l3 3v15H6z"/><path d="M9 10h6M9 14h6M9 18h3"/>',
};

// アイコン1つのSVG文字列。名前がなければ空文字
function uiIcon(name, label) {
  const body = UI_ICONS[name];
  if (!body) return "";
  return `<svg class="uiIcon" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round" ${label ? `role="img" aria-label="${label}"` : 'aria-hidden="true"'}>${body}</svg>`;
}

// data-icon を持つ要素の先頭にアイコンを入れる（何度呼んでも二重にしない）
function applyIcons(root) {
  if (typeof document === "undefined") return;
  (root || document).querySelectorAll("[data-icon]").forEach((el) => {
    const current = el.querySelector(":scope > .uiIcon");
    if (current && current.dataset.name === el.dataset.icon) return;
    current?.remove();
    el.insertAdjacentHTML("afterbegin", uiIcon(el.dataset.icon));
    el.querySelector(":scope > .uiIcon").dataset.name = el.dataset.icon;
  });
}

// ドロップダウンのかわりの「えらぶボタン」。えらんだ値は隠し入力に入り、input・change を出すので、今までどおり .value で読める。
// options: [{value, html, disabled}]。inputAttrs は隠し入力につける属性（id="..." や data-... など）
function choiceGroupHTML(inputAttrs, label, options, selected) {
  const value = options.some((o) => String(o.value) === String(selected) && !o.disabled) ? String(selected) : String(options.find((o) => !o.disabled)?.value ?? options[0]?.value ?? "");
  return `<div class="choiceGroup" role="radiogroup" aria-label="${label}"><input type="hidden" ${inputAttrs} value="${value}">${options.map((o) => `<button type="button" class="choice" role="radio" data-choice-value="${o.value}" aria-checked="${String(o.value) === value}" ${o.disabled ? "disabled" : ""}>${o.html}</button>`).join("")}</div>`;
}
// 隠し入力の値に合わせて、押されているボタンを直す
function syncChoices(root) {
  if (typeof document === "undefined") return;
  (root || document).querySelectorAll(".choiceGroup").forEach((group) => {
    const input = group.querySelector("input[type=hidden]");
    group.querySelectorAll("[data-choice-value]").forEach((b) => b.setAttribute("aria-checked", String(b.dataset.choiceValue === input.value)));
  });
}
if (typeof document !== "undefined") {
  document.addEventListener("click", (e) => {
    const button = e.target.closest?.("[data-choice-value]");
    if (!button || button.disabled) return;
    const group = button.closest(".choiceGroup"), input = group?.querySelector("input[type=hidden]");
    if (!input || input.value === button.dataset.choiceValue) return;
    input.value = button.dataset.choiceValue;
    syncChoices(group.parentElement);
    input.dispatchEvent(new Event("input", { bubbles: true }));
    input.dispatchEvent(new Event("change", { bubbles: true }));
  });
  // プログラムから値を入れて change を出したときも、ボタンを合わせる
  document.addEventListener("change", (e) => { if (e.target.matches?.(".choiceGroup > input[type=hidden]")) syncChoices(e.target.closest(".choiceGroup").parentElement); }, true);
}
