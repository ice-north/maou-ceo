"use strict";

// art フォルダの絵を canvas に描くための読みこみ（読み終わったら artImageListeners を呼ぶ。まだなら null）
const ART_IMAGE_CACHE = {}, artImageListeners = [];
function artImage(name) {
  if (typeof Image === "undefined") return null;
  let img = ART_IMAGE_CACHE[name];
  if (!img) {
    img = new Image();
    img.onload = () => artImageListeners.forEach((listener) => listener(name));
    img.src = `art/${name}.png`;
    ART_IMAGE_CACHE[name] = img;
  }
  return img.complete && img.naturalWidth ? img : null;
}

// 画面は16:9の固定。舞台（body）は1280×720で、ウィンドウに合わせて拡大・縮小する（1920×1080では1.5倍）
const STAGE_W = 1280, STAGE_H = 720;
// 舞台の倍率（マウスの位置を舞台の座標になおすときに割る）
function stageScale() {
  if (typeof document === "undefined" || !document.body) return 1;
  return document.body.getBoundingClientRect().width / STAGE_W || 1;
}
function fitStage() {
  const k = Math.min(innerWidth / STAGE_W, innerHeight / STAGE_H), root = document.documentElement.style;
  root.setProperty("--stage-k", String(k));
  root.setProperty("--stage-x", `${(innerWidth - STAGE_W * k) / 2}px`);
  root.setProperty("--stage-y", `${(innerHeight - STAGE_H * k) / 2}px`);
}
if (typeof document !== "undefined" && typeof window !== "undefined") { fitStage(); window.addEventListener("resize", fitStage); }

function companyText(value){return String(value).replace(/[&<>"']/g,c=>({"&":"&amp;","<":"&lt;",">":"&gt;",'"':"&quot;","'":"&#39;"}[c]));}
function openCompanyAdmin(page="people"){state.adminOpen=page;state.marketOpen=false;state.resourcesOpen=false;state.reportOpen=false;renderCompanyAdmin();}
// 社員の能力値（5つ）と資格
function personStatsHTML(p){
  const stats=CompanyCore.STAT_IDS.map(k=>{const v=CompanyCore.statOf(p,k);return `<span class="statCell" title="${CompanyCore.STATS[k].hint}">${CompanyCore.STATS[k].name}<i class="statBar"><i style="width:${v*10}%"></i></i><b>${v}</b></span>`;}).join("");
  const lic=(p.licenses||[]).map(id=>`<span class="licenseBadge" title="${CompanyCore.LICENSES[id].hint}">${CompanyCore.LICENSES[id].name}</span>`).join("");
  return `<div class="statLine">${stats}</div><p class="licenseLine">好きな仕事：${CompanyCore.likeName(p.likes)}${CompanyCore.licenseReady(state)||lic?`　資格：${lic||"まだない"}`:""}</p>`;
}
// 社員リスト：顔写真（種族のドット絵）・名前・仕事・能力値・資格を、名刺のような札で見る
// 社員の顔写真：種族の絵（art/face_<種族>.png、全身の絵から顔を切り出したもの）。なければボスのドット絵
const RACE_FACES={"大スライム":"slime","ゴブリン":"goblin","鬼族":"oni","死霊族":"shiryo","竜族":"dragon"};
function staffFaceFile(race){const f=RACE_FACES[race]?`art/face_${RACE_FACES[race]}.png`:"";return f&&typeof ART_FILES!=="undefined"&&ART_FILES.has(f)?f:"";}
function staffPhotoHTML(p){
  const face=staffFaceFile(p.race);
  if(face)return `<span class="staffPhoto face"><img src="${face}" alt="${companyText(p.race)}"></span>`;
  const id=typeof PixelSprites!=="undefined"?PixelSprites.BOSS[p.race]:null,url=id?PixelSprites.dataURL(PixelSprites.frame(id,"down",0)):"";
  const tint=["#2c2440","#24323c","#3a2a2a","#283426","#33293a","#2e3036"][Number(String(p.id).replace(/\D/g,""))%6];
  return `<span class="staffPhoto" style="background-color:${tint}">${url?`<img src="${url}" alt="">`:`<b>${companyText(p.race).slice(0,1)}</b>`}</span>`;
}
function staffJobText(p){
  const roles={boss:"ボス",subBoss:"サブボス",manager:"管理官"},job=CompanyCore.assignment(state,p.id);
  if(!job)return"待機中";if(job.role==="general")return"総務部";if(!job.dungeon)return `${CompanyCore.DEPTS[job.role].name}の担当`;return `${companyText(job.dungeon.name)}の${roles[job.role]}`;
}
function staffListHTML(){
  const wage=state.people.reduce((n,p)=>n+(CompanyCore.assignment(state,p.id)?p.wage:0),0);
  const cards=state.people.map(p=>{
    const job=CompanyCore.assignment(state,p.id),lic=(p.licenses||[]).map(id=>`<span class="licenseBadge" title="${CompanyCore.LICENSES[id].hint}">${CompanyCore.LICENSES[id].name}</span>`).join("");
    const stats=CompanyCore.STAT_IDS.map(k=>{const v=CompanyCore.statOf(p,k);return `<span class="statCell" title="${CompanyCore.STATS[k].hint}">${CompanyCore.STATS[k].name}<i class="statBar"><i style="width:${v*10}%"></i></i><b>${v}</b></span>`;}).join("");
    return `<article class="staffCard${job?"":" idle"}">${staffPhotoHTML(p)}<div class="staffHead"><b class="staffName">${companyText(p.name)}</b><span class="staffRace">${companyText(p.race)} Lv${p.level}</span><span class="staffJob">${staffJobText(p)}</span><span class="staffMeta">${p.injury?`けが・あと${p.injury}か月`:"元気"}・月給${p.wage}魔貨・好き：${CompanyCore.likeName(p.likes)}</span></div><div class="staffStats">${stats}</div><div class="staffLic">資格：${lic||"<span class=\"hint\">まだない</span>"}</div></article>`;
  }).join("");
  return `<p>社員 ${state.people.length}人（はたらいている人の月給 合計${wage}魔貨）。採用や任命は「採用・任命」、資格の試験は「資格」で。</p><div class="staffGrid">${cards}</div>`;
}
function candidateStatsText(i){const st=CompanyCore.candidateStats(state,i);if(!st)return"";const top=CompanyCore.STAT_IDS.reduce((a,k)=>st[k]>st[a]?k:a,CompanyCore.STAT_IDS[0]);return `とくい：${CompanyCore.STATS[top].name}${st[top]}`;}
// 今月の採用候補（3人）。同じ種族でも、能力値・好きな仕事・資格・月給がちがう
const CANDIDATE_TAGS={ace:"とがった才能",licensed:"資格もち",plain:"お手ごろ"};
function candidateOptionHTML(c,i){
  const taken=CompanyCore.hireTaken(state,i),stats=CompanyCore.STAT_IDS.map(k=>`${CompanyCore.STATS[k].name}${c.stats[k]}`).join(" ");
  return `<b>${companyText(c.name)}（${companyText(c.race)} Lv${c.level}）</b><small class="candTag">${CANDIDATE_TAGS[c.kind]}${taken?"・入社ずみ":""}</small><small>採用${c.cost}魔貨・月給${c.wage}魔貨</small><small class="candStats">${stats}</small><small>好きな仕事：${CompanyCore.likeName(c.likes)}${c.license?`・資格：${CompanyCore.LICENSES[c.license].name}`:""}</small>`;
}
function candidatesHTML(disabled){
  const pool=CompanyCore.candidatePool(state),next=CompanyCore.candidates.find(c=>c.power>state.lord.power);
  // はじめにえらんでおくのは、まだ雇っていない候補のうち、いまのお金で雇える最初の人（いなければ、まだ雇っていない最初の人）
  const open=(c,i)=>!CompanyCore.hireTaken(state,i),afford=pool.findIndex((c,i)=>open(c,i)&&c.cost<=state.maka),first=afford>=0?afford:pool.findIndex(open);
  return `<p class="hint">今月の採用候補（毎月かわります）。好きな仕事につくと、部の働きがLv+1（ボスなら少し強く）。資格は1人1つまで。${next?`魔力${next.power}で${next.race}も来るようになります。`:""}</p><div class="hireRow">${choiceGroupHTML('id="hireCandidate"',"採用候補",pool.map((c,i)=>({value:i,disabled:CompanyCore.hireTaken(state,i),html:candidateOptionHTML(c,i)})),Math.max(0,first))}<button data-admin="hire" ${disabled||first<0?"disabled":""}>採用して待機</button></div>`;
}
// 資格のページ：資格ごとに、受ける社員をえらんで試験を受ける
function licensesPageHTML(locked){
  if(!CompanyCore.licenseReady(state))return"";
  const sec=CompanyCore.SECRETARY;
  return `<p>資格は試験に受かると持てます。受験料を払い、1人1か月に1回。合格の見こみは、資格にかかわる能力値で決まります（Lvが3上がるごとに能力値も上がる）。資格は1人1つまで。上の級に受かると持ちかえになり、下の級のこともできます。資格を持つ魔族を「部署」の総務部（魔商簿記は経理部）に入れると、できることがふえます。</p><p class="hint secretaryNote">秘書の${sec.name}は${CompanyCore.LICENSES[sec.license].name}を持っています（秘書なので部署には入りません）。</p>`+CompanyCore.LICENSE_IDS.map(id=>{
    const L=CompanyCore.LICENSES[id],place=CompanyCore.licensePlace(id),who=state.people.filter(p=>CompanyCore.examEligible(p,id));
    const holders=state.people.filter(p=>CompanyCore.hasLicense(p,id)).map(p=>companyText(p.name)+(L.place?(state.depts[L.place]===p.id?`（${place}）`:""):state.general.includes(p.id)?"（総務部）":""));
    const options=who.map(p=>({value:p.id,disabled:p.examTurn===state.turn||Boolean(p.injury),html:`<b>${companyText(p.name)}</b><small>${p.examTurn===state.turn?"今月は受験ずみ":p.injury?"お休み中":`合格${CompanyCore.examChance(p,id)}%`}</small>`}));
    const best=[...who].filter(p=>p.examTurn!==state.turn&&!p.injury).sort((a,b)=>CompanyCore.examChance(b,id)-CompanyCore.examChance(a,id))[0];
    return `<article class="employeeRow licenseCard"><div class="licenseHead"><b>${L.name}</b><small>${CompanyCore.STATS[L.stat].name}がものをいう・受験料${L.fee}魔貨${L.needs?`・${CompanyCore.LICENSES[L.needs].name}のあと`:""}</small></div><p class="hint">${place}にいると：${L.hint}</p><p class="licenseLine">持っている：${holders.join("・")||"まだいない"}</p>${options.length?`<div class="examRow">${choiceGroupHTML(`data-exam="${id}"`,`${L.name}を受ける社員`,options,best?.id)}<button data-admin="exam" data-id="${id}" ${locked||!best||state.maka<L.fee?"disabled":""}>試験を受ける</button></div>`:L.needs&&!state.people.some(p=>CompanyCore.hasLicense(p,L.needs))?`<p class="hint">まず${CompanyCore.LICENSES[L.needs].name}に受かろう。</p>`:""}</article>`;
  }).join("");
}
function adminResult(result){addLog(result.message);prepareCompany();render();}

function renderCompanyAdmin(){
  let root=document.getElementById("companyAdmin");
  if(!root){root=document.createElement("div");root.id="companyAdmin";root.className="companyModal adminModal";root.hidden=true;root.innerHTML='<section class="companyDialog" role="dialog" aria-modal="true" aria-labelledby="adminTitle"><header><b id="adminTitle">社員と会社</b><button data-admin="close" aria-label="閉じる">×</button></header><nav class="adminTabs" aria-label="会社のメニュー"><button data-admin-page="list">社員リスト</button><button data-admin-page="people">採用・任命</button><button data-admin-page="licenses" hidden>資格</button><button data-admin-page="facilities">店舗一覧</button><button data-admin-page="goals">目標</button><button data-admin-page="saves">セーブ</button></nav><div id="adminBody"></div></section>';document.body.appendChild(root);
    root.addEventListener("click",event=>{
      if(event.target===root){state.adminOpen=false;renderCompanyAdmin();return;}
      const page=event.target.closest("[data-admin-page]");if(page){state.adminOpen=page.dataset.adminPage;renderCompanyAdmin();return;}
      const button=event.target.closest("[data-admin]");if(!button)return;
      const action=button.dataset.admin,id=button.dataset.id;
      if(action==="close"){state.adminOpen=false;renderCompanyAdmin();return;}
      if(action==="hire")return adminResult(CompanyCore.hire(state,Number(document.getElementById("hireCandidate").value)));
      if(action==="train")return adminResult(CompanyCore.train(state,id));
      if(action==="exam"){const who=root.querySelector(`[data-exam="${id}"]`)?.value;const r=CompanyCore.takeExam(state,who,id);if(r.ok&&typeof playSound==="function")playSound(r.passed?"fanfare":"back");return adminResult(r);}
      if(action==="assign"){
        const value=root.querySelector(`[data-assignment="${id}"]`).value;
        const[dungeonId,role]=value==="wait"?[null,null]:CompanyCore.DEPT_IDS.includes(value)||value==="general"?[null,value]:value.split("|");
        const current=CompanyCore.assignment(state,id),destination=state.dungeons.find(d=>d.id===dungeonId),previous=role==="general"?null:CompanyCore.DEPT_IDS.includes(role)?state.depts[role]:destination?.[role+"Id"];
        if((current?.dungeon?.id??null)===dungeonId&&current?.role===role)return adminResult({ok:true,message:"すでにその役職に任命されています。"});
        if((current||previous&&previous!==id)&&!window.confirm("社員の配置を変えます。前任者は待機し、育ったレベルは残ります。ボスが不在になる店は休業します。よろしいですか？"))return;
        return adminResult(CompanyCore.assign(state,id,dungeonId,role));
      }
      if(action==="move")return beginRelocation(id);
      if(action==="expand")return adminResult(CompanyCore.expand(state,id,Number(document.getElementById("expandSize-"+id).value),maxDungeonScale()));
      if(action==="demolish"){
        const type=button.dataset.type,list=type==="mine"?state.mines:state.dungeons,d=list.find(d=>d.id===id);if(!d)return;
        if(!window.confirm(`${d.name}を解体します。素材${CompanyCore.demolitionQuote(d)}を回収し、社員と魔物は手持ちに戻ります。建物は消えます。よろしいですか？`))return;
        return adminResult(CompanyCore.demolish(state,id,type));
      }
      if(action==="continue")return adminResult(CompanyCore.continueScenario(state));
      if(action==="scenario"){
        if(state.turn!==1||state.dungeons.length||state.mines.length)return;
        state.scenarioId=document.getElementById("scenarioChoice").value;state.scenarioProfitStart=state.cumulativeProfit;return adminResult({ok:true,message:"チャレンジを選びました。"});
      }
      if(action==="backup"){if(!loadCompany(button.dataset.kind==="manual",true))addLog("読み込める前のセーブがありません。今の冒険はそのままです。");render();}
    });
    document.addEventListener("keydown",event=>{if(event.key==="Escape"){state.adminOpen=false;root.hidden=true;}});
  }
  root.hidden=!state.adminOpen;if(root.hidden)return;
  const body=document.getElementById("adminBody"),locked=Boolean(state.outcome||state.settlement),disabled=locked?"disabled":"";
  if(state.adminOpen==="licenses"&&!CompanyCore.licenseReady(state))state.adminOpen="people";root.querySelector('[data-admin-page="licenses"]').hidden=!CompanyCore.licenseReady(state);
  root.querySelectorAll("[data-admin-page]").forEach(b=>b.setAttribute("aria-pressed",String(b.dataset.adminPage===state.adminOpen)));
  if(state.adminOpen==="people"){
    const roles={boss:"ボス",subBoss:"サブボス",manager:"管理官"};
    body.innerHTML=`<p>社員 ${state.people.length}人。交代した社員も待機名簿に残ります。配置中の社員に月給を払います。</p><p class="hint">強い魔族は、魔王（あなた）の魔力が大きくないと来てくれません。いまの魔力${state.lord.power}：社員はLv${CompanyCore.levelCap(state.lord.power)}まで育ちます${CompanyCore.nextLevelCap(state.lord.power)?`（魔力${CompanyCore.nextLevelCap(state.lord.power).power}でLv${CompanyCore.nextLevelCap(state.lord.power).level}まで）`:""}。</p>`+candidatesHTML(disabled)+state.people.map(p=>{const job=CompanyCore.assignment(state,p.id);return `<article class="employeeRow"><div><b>${companyText(p.name)} / ${companyText(p.race)} Lv${p.level}</b><p>${job?!job.dungeon?(job.role==="general"?"総務部":`${CompanyCore.DEPTS[job.role].name}の担当`):`${companyText(job.dungeon.name)}の${roles[job.role]}`:"待機中"} / ${p.injury?`けが・あと${p.injury}か月`:"元気"} / 月給${p.wage}魔貨</p>${personStatsHTML(p)}<p class="hint">部の得意：${(typeof deptOpen==="function"?CompanyCore.DEPT_IDS.filter(deptOpen):[]).map(k=>`${CompanyCore.DEPTS[k].name}「${CompanyCore.deptSkill(k,p.race).name}」`).join("・")||"部ができると、ここに出ます"}</p></div>${choiceGroupHTML(`data-assignment="${p.id}"`,`${companyText(p.name)}の任命先`,[{value:"wait",html:"待機"},...(typeof deptOpen==="function"?CompanyCore.DEPT_IDS.filter(deptOpen).map(k=>({value:k,html:`${CompanyCore.DEPTS[k].name}<small>担当</small>`})):[]),...(CompanyCore.generalOpen(state)?[{value:"general",html:"総務部<small>資格の席</small>"}]:[]),...state.dungeons.flatMap(d=>Object.keys(roles).map(role=>({value:`${d.id}|${role}`,html:`${companyText(d.name)}<small>${roles[role]}</small>`})))],job?!job.dungeon?job.role:`${job.dungeon.id}|${job.role}`:"wait")}<div class="actionRow"><button data-admin="assign" data-id="${p.id}" ${disabled}>任命する</button><button data-admin="train" data-id="${p.id}" ${locked||p.level>=CompanyCore.levelCap(state.lord.power)||state.maka<8+p.level*4?"disabled":""}>${p.level>=CompanyCore.levelCap(state.lord.power)&&p.level<10?"魔力が足りない":`育成 ${8+p.level*4}魔貨`}</button></div></article>`;}).join("");
  }
  if(state.adminOpen==="list")body.innerHTML=staffListHTML();
  if(state.adminOpen==="licenses")body.innerHTML=licensesPageHTML(locked);
  if(state.adminOpen==="facilities"){
    body.innerHTML='<p>移転では社員・魔物・宝を引き継ぎます。広げられる大きさは「建設の研究」で増えます。広げても中の形はそのままです。</p>'+state.dungeons.map(d=>{return `<article class="employeeRow"><h3>${companyText(d.name)}</h3><p>魔物 ${totalGarrison(d)}/${dungeonCapacity(d)}匹 / 宝 ${CompanyCore.chestCount(d)}個 / ボス ${companyText(d.bossState.name)}</p><p>${CompanyCore.dungeonKinds[d.kind].name}・いまの大きさ：${CompanyCore.dungeonSizes[d.size].name}（${CompanyCore.dungeonSizes[d.size].cells}×${CompanyCore.dungeonSizes[d.size].cells}マス）</p>${d.size<CompanyCore.MAX_SIZE?choiceGroupHTML(`id="expandSize-${d.id}"`,"広げる大きさ",[2,3].filter(n=>n>d.size).map(n=>({value:n,disabled:n>maxDungeonScale(),html:`<b>${CompanyCore.dungeonSizes[n].name}</b><small>${CompanyCore.dungeonSizes[n].cells}×${CompanyCore.dungeonSizes[n].cells}マス</small>${n>maxDungeonScale()?"<small>研究で解放</small>":""}`})),d.size+1):`<input type="hidden" id="expandSize-${d.id}" value="${d.size}">`}<p data-expansion-quote="${d.id}"></p><div class="actionRow"><button data-admin="expand" data-id="${d.id}" ${disabled}>選んだ大きさに広げる</button><button data-admin="move" data-id="${d.id}" ${disabled||d.kind==="ruin"?"disabled":""}>${d.kind==="ruin"?"廃墟は動かせない":"移転する"}</button><button data-admin="demolish" data-id="${d.id}" data-type="dungeon" ${disabled}>解体・素材回収</button></div></article>`;}).join("")+state.mines.map(m=>`<article class="employeeRow"><b>${companyText(m.name)}</b><p>毎月の素材 ${m.yield}個</p><button data-admin="demolish" data-id="${m.id}" data-type="mine" ${disabled}>工場を解体する</button></article>`).join("");
    const quotes=()=>state.dungeons.forEach(d=>{const quote=CompanyCore.expansionQuote(d,Number(document.getElementById("expandSize-"+d.id).value),maxDungeonScale());body.querySelector(`[data-expansion-quote="${d.id}"]`).textContent=quote===null?(d.size>=CompanyCore.MAX_SIZE?"いちばん大きいダンジョンです。":"建設の研究を進めると、もっと大きくできます。"):`必要な素材 ${quote} / 手持ち ${state.material}`;body.querySelector(`[data-admin="expand"][data-id="${d.id}"]`).disabled=locked||quote===null||state.material<quote;});body.onchange=quotes;quotes();
  }else body.onchange=null;
  if(state.adminOpen==="goals"){
    const goal=CompanyCore.goals(state),config=goal.config;
    body.innerHTML=`<h3>${config.name}</h3><p>${config.months}か月目までに達成しよう。</p><ul><li>営業した店舗 ${goal.stores} / ${config.stores}</li><li>このチャレンジのもうけ ${goal.profit} / ${config.profit}</li><li>あと払い ${state.debt} / ０魔貨</li><li>称号「${CompanyCore.ranks[config.rank].name}」（魔力${CompanyCore.ranks[config.rank].power}・配下${CompanyCore.ranks[config.rank].followers}）：${goal.rank?"達成":`挑戦中（いま魔力${state.lord.power}・配下${CompanyCore.followers(state)}）`}</li><li class="hint">配下＝ダンジョンに置いた魔物の数＋店に任命した社員1人につき10（待機中の社員は数えません）</li></ul><p>発展チャレンジでは、前のチャレンジ終了後からのもうけを数えます。</p>${state.outcome?.includes("目標達成")&&config.id!=="master"?'<button data-admin="continue">今の会社で次のチャレンジへ</button>':""}${state.turn===1&&!state.dungeons.length&&!state.mines.length?`<p class="choiceLabel">最初の目標</p>${choiceGroupHTML('id="scenarioChoice"',"最初の目標",Object.values(CompanyCore.scenarios).map(s=>({value:s.id,html:`<b>${s.name}</b><small>${s.months}か月</small>`})),config.id)}<button data-admin="scenario">この目標で遊ぶ</button>`:""}`;
  }
  if(state.adminOpen==="saves")body.innerHTML='<p>セーブ形式を更新しました。以前のセーブも読み込めます。前のセーブを読むと、今の進行はその時点へ戻ります。</p><button data-admin="backup" data-kind="auto">ひとつ前の自動セーブを読む</button><button data-admin="backup" data-kind="manual">ひとつ前の手動セーブを読む</button>';
}

function beginRelocation(id){const d=state.dungeons.find(d=>d.id===id);if(!d||state.outcome||state.settlement)return;if(d.kind==="ruin"){addLog("廃墟は動かせません。");return;}state.adminOpen=false;state.selected=null;state.build={type:"dungeon",kind:d.kind,size:d.size,armed:true,relocateId:id};addLog("移転先を地図でえらぼう。素材の費用はカーソルの横に出ます。");render();}

function mapPixelsPerWorld(){return Math.max(0.01,Math.min(els.map.clientWidth/WORLD_W,els.map.clientHeight/MAP_H)*state.view.scale);}
function applyMapTransform(){document.getElementById("mapViewport")?.setAttribute("transform",`translate(${state.view.x} ${state.view.y}) scale(${state.view.scale})`);document.querySelectorAll(".dungeonHit").forEach(el=>el.setAttribute("r",Math.max(42,22/mapPixelsPerWorld())));}
function zoomMap(factor,clientX,clientY){const svg=els.map.querySelector("svg");if(!svg)return;const point=svg.createSVGPoint();point.x=clientX;point.y=clientY;const anchor=point.matrixTransform(svg.getScreenCTM().inverse()),old=state.view.scale,next=clamp(old*factor,0.65,3.2);state.view.x=anchor.x-(anchor.x-state.view.x)/old*next;state.view.y=anchor.y-(anchor.y-state.view.y)/old*next;state.view.scale=next;applyMapTransform();}

function installMapInteractions(){
  const pointers=new Map();let pinch=null;
  const stop=event=>{pointers.delete(event.pointerId);state.view.dragging=false;pinch=null;els.map.classList.remove("dragging");if(els.map.hasPointerCapture?.(event.pointerId))els.map.releasePointerCapture(event.pointerId);};
  els.map.addEventListener("pointerdown",event=>{
    if(event.button!==0&&event.pointerType!=="touch")return;
    pointers.set(event.pointerId,{x:event.clientX,y:event.clientY});
    if(pointers.size===2){const[a,b]=[...pointers.values()];pinch={distance:Math.hypot(a.x-b.x,a.y-b.y)};state.view.moved=true;state.view.dragging=false;return;}
    if(state.build.armed)return;
    state.view.dragging=true;state.view.moved=false;state.view.start={x:event.clientX,y:event.clientY,vx:state.view.x,vy:state.view.y};els.map.classList.add("dragging");els.map.setPointerCapture?.(event.pointerId);
  });
  els.map.addEventListener("pointermove",event=>{
    if(pointers.has(event.pointerId))pointers.set(event.pointerId,{x:event.clientX,y:event.clientY});
    if(pointers.size===2&&pinch){const[a,b]=[...pointers.values()],next=Math.hypot(a.x-b.x,a.y-b.y);if(pinch.distance>0)zoomMap(next/pinch.distance,(a.x+b.x)/2,(a.y+b.y)/2);pinch.distance=next;state.view.moved=true;return;}
    if(!state.view.dragging)return;
    const dx=event.clientX-state.view.start.x,dy=event.clientY-state.view.start.y,matrix=els.map.querySelector("svg").getScreenCTM().inverse();state.view.x=state.view.start.vx+dx*matrix.a;state.view.y=state.view.start.vy+dy*matrix.d;state.view.moved=Math.abs(dx)+Math.abs(dy)>4;applyMapTransform();
  });
  els.map.addEventListener("pointerup",stop);els.map.addEventListener("pointercancel",stop);els.map.addEventListener("lostpointercapture",stop);
  els.map.addEventListener("wheel",event=>{event.preventDefault();zoomMap(event.deltaY<0?1.12:0.9,event.clientX,event.clientY);},{passive:false});
  document.getElementById("zoomIn")?.addEventListener("click",()=>{const r=els.map.getBoundingClientRect();zoomMap(1.3,r.x+r.width/2,r.y+r.height/2);});
  document.getElementById("zoomOut")?.addEventListener("click",()=>{const r=els.map.getBoundingClientRect();zoomMap(1/1.3,r.x+r.width/2,r.y+r.height/2);});
  document.getElementById("resetMapView")?.addEventListener("click",()=>{state.view.x=0;state.view.y=0;state.view.scale=1;applyMapTransform();});
}
