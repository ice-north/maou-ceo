"use strict";

const STORY_EVENTS = [
  {id:"merchant",title:"宝の行商人がやってきた",text:"古びた銀貨を３個、６魔貨で売ってくれるそうです。",choices:["６魔貨で買う", "今回は見送る"]},
  {id:"festival",title:"街で冒険ブーム！",text:"チラシをまくと、次の１か月は来訪者が25%増えます。魔物と宝の消費も増えるかもしれません。",choices:["５魔貨でチラシをまく", "いつもどおり営業する"]},
  {id:"veteran",title:"強い冒険者が出発した",text:"迎え入れると、次の１か月は冒険者の予想Lvが２上がります。目立たず営業するなら強者は避けられますが、来訪者が半分になります。",choices:["挑戦を受ける", "来訪者を半分にして目立たず営業する"]},
  {id:"lostChild",title:"迷子の子どもがやってきた",text:"森で迷った人間の子どもが、ダンジョンにまよいこんだ。こわがらせずに帰せば、いい噂になるかもしれない。",choices:["出口まで送ってあげる（認知度+10）", "宝を１個おみやげに持たせる（認知度+20、宝−1）"]},
  {id:"oldMap",title:"先代魔王の古い地図",text:"先代の魔王が残した、ぼろぼろの地図を見つけた。まだ力が少し残っているようだ。",choices:["地図の力を取り込む（魔力+8）", "素材にかえる（素材+40）"]},
  {id:"rival",title:"ライバル魔物があらわれた！",text:"近くの洞窟の魔物が「次の魔王はおれだ！」と言いふらしている。負けていられない。",choices:["負けじと噂を流す（10魔貨・全店の認知度+8）", "気にせず経営に集中する"]},
  {id:"bargain",title:"素材の大安売り",text:"人間の商人が、あまった素材を安く売っている。",choices:["20魔貨で素材を40買う", "今回は見送る"]},
];
// イベントはゲームごとにシャッフルした順で出す（同じ順のくり返しを避ける）
function storyEventOrder(seed) {
  const order=STORY_EVENTS.map((_,i)=>i),random=mulberry32((seed||1)*31+7);
  for(let i=order.length-1;i>0;i--){const j=Math.floor(random()*(i+1));[order[i],order[j]]=[order[j],order[i]];}
  return order;
}

function validExperience(s) {
  const integer=n=>Number.isSafeInteger(n)&&n>=0&&n<=1e9;
  if(!s.stats || !["visitors","souls","escaped","losses","loot","raids","injuries","profitableMonths"].every(k=>integer(s.stats[k])))return false;
  if((!Array.isArray(s.eventHistory)||s.eventHistory.length>24||!s.eventHistory.every(e=>integer(e.month)&&e.month<=24&&STORY_EVENTS.some(t=>t.id===e.id)&&[0,1].includes(e.choice))))return false;
  if(s.monthEffect!==null && (!s.monthEffect || !Number.isFinite(s.monthEffect.visitors)||s.monthEffect.visitors<0.5||s.monthEffect.visitors>1.25||![0,2].includes(s.monthEffect.level)))return false;
  return s.dungeons.every(d=>(d.story&&["visitors","souls","escaped","loot","months"].every(k=>integer(d.story[k])))&&Array.isArray(d.reviews)&&d.reviews.length<=8&&d.reviews.every(r=>integer(r.month)&&integer(r.level)&&Number.isInteger(r.stars)&&r.stars>=1&&r.stars<=5&&typeof r.text==="string"&&r.text.length<=200&&!/[<>]/.test(r.text)));
}

// 次に来る冒険者のLv（宝の魅力・首都・イベント）
function adventurerLevel(d) {
  const route=cityAccess(d.x,d.y);
  // いい宝ほど、むずかしいダンジョンほど、強い冒険者がうわさを聞いてやってくる
  const level=Math.max(1,Math.round(2+CompanyCore.chestLure(d)/3+(route?.city.capital?1:0)+(state.monthEffect?.level||0)+CompanyCore.deptEffect(state,"pr").level+CompanyCore.roomDanger(d).levelBonus));
  // 開店して間もないうちは初心者がやって来る：1か月目はLv1、2か月目はLv2まで、3か月目はLv3まで。そのあとは宝しだい
  const months=d.operatingMonths||0;
  return months<CompanyCore.BEGINNER_MONTHS?Math.min(level,months+1):level;
}
// 魔物全体の強さ（魔物の巣に分かれて住む）とボスの強さ
function dungeonPowers(d,level) {
  const effects=CompanyCore.monsterEffects(d,level,MONSTERS,monsterPower);
  const monster=effects.power*CompanyCore.rankPowerFactor(state)*CompanyCore.deptEffect(state,"monster").power+CompanyCore.subBossPower(state,d);
  const boss=CompanyCore.bossPower(CompanyCore.person(state,d.bossId));
  return {monster,boss,total:monster+boss*2,effects};
}
// DungeonSim に渡す入力（ダンジョンの中の形・居心地・魔物と宝）
function simInput(d,visitors,level,seed) {
  const area=CompanyCore.roomArea(d),p=dungeonPowers(d,level);
  return {rooms:CompanyCore.roomsOf(d),cols:area.cols,rows:area.rows,comfort:CompanyCore.roomComfort(d),visitors,level,monsterPower:p.monster,bossPower:p.boss,chest:d.chest,items:CompanyCore.chestItemsFor(d.chest),forge:state.forge,seed,dark:CompanyCore.darkDungeon(state,d),mix:CompanyCore.monthTheme(state).mix};
}
const FORECAST_VISITORS=40;
let forecastMemo={key:"",value:null};
function forecastBattle(d) {
  const level=adventurerLevel(d),p=dungeonPowers(d,level);
  const key=JSON.stringify([d.id,state.turn,level,p.monster,p.boss,d.rooms,d.entranceWide,d.chest,d.size,state.forge]);
  if(forecastMemo.key===key)return forecastMemo.value;
  const rooms=CompanyCore.roomStats(d);
  const sim=DungeonSim.run(simInput(d,FORECAST_VISITORS,level,`forecast|${d.id}|${state.turn}`));
  const mood=DungeonSim.mood(sim.counts),shares={};
  for(const k of DungeonSim.OUTCOMES)shares[k]=sim.counts[k]/FORECAST_VISITORS;
  const pressure=level*10,rate=shares.defeated;
  const warning=!rooms.ok?`ダンジョンの中：${rooms.problem}`:!totalGarrison(d)?"魔物を置くと営業できます":!CompanyCore.chestGoods(d)?"宝箱に宝を入れると冒険者が来ます"
    :d.chest.mimic>CompanyCore.chestGoods(d)?"ミミックが多すぎ！ だまされた冒険者のストレスがたまり、ヴィータより評判が下がりそう"
    :mood.cause==="defeated"?"倒しすぎ注意！ 生きて帰る人が減ると、満足度と人気が下がります"
    :level*3>p.total?"冒険者が強すぎてボスがけがをしそう。魔物を増やそう"
    :mood.cause==="stressed"&&mood.score<70?`せまい・くらい道でストレスがたまっています。細い道を2マス幅に広げる・${CompanyCore.partUnlocked(state,"torch")?"たいまつ・":""}入口を広げよう`
    :mood.cause==="bored"&&mood.score<70&&CompanyCore.chestLure(d)<9?"宝箱の中身が地味で、ものたりないようです。装備や回復薬を入れてみよう"
    :mood.cause==="bored"&&mood.score<70?`見る所や手ごたえが少なく、ものたりないようです。${CompanyCore.partUnlocked(state,"lair")?"魔物の巣や":"宝箱や"}部屋を足そう`
    :mood.score>=70?"ちょうどいい！ 戦って、楽しんで、ほどよく帰ってくれそうです":"もう少し。帰り方のバランスを見てみよう";
  const value={level,power:p.total,pressure,rate,counts:sim.counts,shares,mood,satisfaction:mood.score,warning,sim};
  forecastMemo={key,value};
  return value;
}

const OUTCOME_SHORT={satisfied:"満足",pinch:"ピンチ",stressed:"ストレス",bored:"ものたりない",defeated:"倒れた"};
function outcomeBarHTML(counts) {
  const total=DungeonSim.OUTCOMES.reduce((n,k)=>n+(counts[k]||0),0)||1;
  const parts=DungeonSim.OUTCOMES.filter(k=>counts[k]).map(k=>{const pct=Math.round(counts[k]/total*100);return `<span class="out-${k}" style="flex:${counts[k]}" title="${DungeonSim.LABELS[k]} ${pct}%">${pct>=12?`${OUTCOME_SHORT[k]}${pct}%`:""}</span>`;}).join("");
  const legend=DungeonSim.OUTCOMES.map(k=>`<li><i class="out-${k}"></i>${OUTCOME_SHORT[k]} ${Math.round((counts[k]||0)/total*100)}%</li>`).join("");
  return `<div class="outcomeBar" role="img" aria-label="${DungeonSim.OUTCOMES.map(k=>`${OUTCOME_SHORT[k]}${Math.round((counts[k]||0)/total*100)}%`).join("、")}">${parts}</div><ul class="outcomeLegend">${legend}</ul>`;
}

function battleComparisonHTML(d) {
  const f=forecastBattle(d),max=Math.max(f.power,f.pressure,1);
  const effect=state.monthEffect;
  const notice=effect?`<p class="eventEffect">次の１か月だけ：${effect.level?`冒険者Lv＋${effect.level}`:`来訪者${effect.visitors===0.5?"半分":"25%アップ"}`}</p>`:"";
  const meter=`<p class="balanceText">冒険者${FORECAST_VISITORS}人を歩かせた予想 ／ 予想満足度 <b>${f.satisfaction}</b>（${f.mood.label}）</p>${outcomeBarHTML(f.counts)}`;
  // 倒しすぎの予想なら、人気がどれだけ下がりそうか（宣伝部の広報で軽くなる分も）
  const raw=CompanyCore.ratingChange(f.satisfaction),guard=CompanyCore.deptEffect(state,"pr").guard;
  const fall=f.mood.cause==="defeated"&&raw<0?`<p class="guardNote">倒しすぎると、人気が★${(-raw).toFixed(2)}下がりそう${guard?`。宣伝部の広報のおかげで ★${(-CompanyCore.guardedRatingChange(raw,guard)).toFixed(2)} ですむ（${Math.round(guard*100)}%へる）`:"。宣伝部に担当がいると、広報で下がり方をへらせる"}</p>`:"";
  return `<section class="battleComparison"><b>次に来る冒険者の予想：Lv${f.level}</b>${notice}${meter}${fall}<div class="strengthRow"><span>ダンジョンの守り</span><meter min="0" max="${max}" value="${f.power}">${Math.round(f.power)}</meter><strong>${Math.round(f.power)}</strong></div><div class="strengthRow"><span>冒険者の戦力</span><meter min="0" max="${max}" value="${f.pressure}">${f.pressure}</meter><strong>${f.pressure}</strong></div><p>${f.warning}</p></section>`;
}

function dungeonIdentity(d) {
  if(!d.story.months)return "これから育つ、新しいダンジョン";
  const rate=d.story.souls/Math.max(1,d.story.visitors);
  if(rate>0.65)return "命がけの難関ダンジョン";
  if(d.story.loot/d.story.months>=4)return "お宝でうわさのダンジョン";
  if(d.rating>=3.5&&d.last.avgLevel<=5)return "初心者に人気のダンジョン";
  if(d.rating>=3.8)return "口コミで人気のダンジョン";
  return "冒険者が腕を試すダンジョン";
}

function recordExperience(d,report) {
  const stats=state.stats;
  stats.visitors+=report.visitors;stats.souls+=report.souls;stats.escaped+=report.escaped;
  const taken=report.treasureTaken??report.treasureLoss;
  stats.losses+=report.monsterLoss;stats.loot+=taken;stats.raids+=report.raidLoss;
  if(report.raidLoss||report.bossDown||report.reason.includes("ボス負傷"))stats.injuries++;
  d.story.visitors+=report.visitors;d.story.souls+=report.souls;d.story.escaped+=report.escaped;d.story.loot+=taken;
  if(report.visitors)d.story.months++;
  // Reviews are written only by survivors, and refer to this month's actual result.
  if(!report.escaped)return;
  const alive=Math.max(1,report.escaped),share=k=>(report[k]||0)/alive;
  let stars=4,text="仲間は倒れたけど、宝を見つけて帰ってこられた！";
  if(report.souls/Math.max(1,report.visitors)>0.72){stars=1;text="難しすぎる！ 仲間がたくさん倒れてしまった。";}
  else if(share("stressed")>0.35){stars=2;text="道がせまくて暗くて、つかれた……。もっと歩きやすいといいのに。";}
  else if(share("bored")>0.4){stars=2;text="見る所が少なくて、ものたりなかった。";}
  else if(!taken){stars=3;text="宝を探したけど、持ち帰れなかった。でも冒険は楽しかった。";}
  else if(share("pinch")>0.45){stars=4;text="あぶなかった！ ぎりぎりで逃げ帰ったけど、ドキドキした。";}
  else if(report.avgLevel>=10){stars=5;text="手ごわい魔物と勝負！ 苦労したぶん、宝がうれしい。";}
  else if(share("satisfied")>0.55){stars=5;text="ほどよく戦えて宝も見つかった。また来たい！";}
  // いい宝を持ち帰った人は、自慢の口コミを書く。ミミックにだまされた人はこわかったと書く
  const best=Object.keys(report.taken||{}).filter(k=>report.taken[k]>0&&CompanyCore.itemInfo(k)?.fame>=1).sort((a,b)=>CompanyCore.itemInfo(b).fame-CompanyCore.itemInfo(a).fame)[0];
  if(best&&stars>=2&&report.souls/Math.max(1,report.visitors)<=0.72){const item=CompanyCore.itemInfo(best);stars=Math.max(stars,item.fame>=3?5:4);text=item.crafted?`めずらしい「${item.name}」を手に入れた！ どこにも売っていない宝だ。`:`${item.name}を手に入れた！ みんなに自慢しよう。`;}
  else if(report.mimics>0&&stars>=3){stars=3;text="宝箱だと思ったらミミックだった！ びっくりしたけど、話のたねになった。";}
  d.reviews.unshift({month:state.turn,level:report.avgLevel,stars,text});d.reviews=d.reviews.slice(0,8);
}

function reviewsHTML(d) {
  return `<section class="travelerReviews"><h3>魔導掲示板</h3>${d.reviews.length?d.reviews.map(r=>`<article><b>${"★".repeat(r.stars)}${"☆".repeat(5-r.stars)}</b><span> 冒険者Lv${r.level}・${r.month}か月目</span><p>${r.text}</p></article>`).join(""):'<p>生還した冒険者が、ここに口コミを書きます。</p>'}</section>`;
}

function pendingStoryEvent() {
  if(state.outcome||state.settlement||state.turn%3!==2||state.turn>CompanyCore.scenario(state).months||state.eventHistory.some(e=>e.month===state.turn))return null;
  const order=storyEventOrder(state.seed);
  return STORY_EVENTS[order[Math.floor(state.turn/3)%order.length]];
}

function openStoryEvent() {
  if(!pendingStoryEvent())return false;
  state.eventOpen=true;render();return true;
}

function resolveStoryEvent(index) {
  const event=pendingStoryEvent();
  if(!event||![0,1].includes(index))return false;
  const quiet=state.dungeons.slice().sort((a,b)=>(a.awareness??70)-(b.awareness??70))[0];
  if(event.id==="lostChild") {
    if(!quiet){addLog("まだダンジョンがないので、子どもを街まで送りとどけた。");}
    else if(index===1) {
      const d=state.dungeons.find(d=>CompanyCore.chestGoods(d)>0);
      if(!d){addLog("おみやげにする宝がありません。出口まで送ってあげよう。");return false;}
      CompanyCore.takeFromChest(d,1);d.awareness=Math.min(100,(d.awareness??70)+20);
    } else quiet.awareness=Math.min(100,(quiet.awareness??70)+10);
  }
  if(event.id==="oldMap") {
    if(index===0){state.lord.power+=8;CompanyCore.updateRank(state);}else state.material+=40;
  }
  if(event.id==="rival"&&index===0) {
    if(state.maka<10){addLog("お金が足りないので、もう一つの選択肢をえらぼう。");return false;}
    state.maka-=10;state.dungeons.forEach(d=>{d.awareness=Math.min(100,(d.awareness??70)+8);});
  }
  if(event.id==="bargain"&&index===0) {
    if(state.maka<20){addLog("お金が足りないので、もう一つの選択肢をえらぼう。");return false;}
    state.maka-=20;state.material+=40;
  }
  if(index===0&&["merchant","festival"].includes(event.id)) {
    const cost=event.id==="merchant"?6:5;
    if(state.maka<cost){addLog("お金が足りないので、もう一つの選択肢をえらぼう。");return false;}
    if(event.id==="merchant") {
      const d=state.dungeons[0];
      if(!d){addLog("銀貨を入れられるダンジョンがありません。今回は見送ろう。");return false;}
      d.chest.coins+=3;
    }
    state.maka-=cost;
  }
  state.monthEffect=event.id==="festival"&&index===0?{visitors:1.25,level:0}:event.id==="veteran"?{visitors:index===1?0.5:1,level:index===0?2:0}:null;
  state.eventHistory.push({month:state.turn,id:event.id,choice:index});state.eventOpen=false;
  addLog(`${event.title}：${event.choices[index]}`);return true;
}

function campaignGrade() {
  const s=state.stats,operated=state.dungeons.filter(d=>d.operatingMonths>0&&d.integrity>0).length;
  const breakdown=CompanyCore.gradeBreakdown(state);
  const {score,rank,toS}=CompanyCore.gradeRank(breakdown);
  const titles=[];
  if(state.cumulativeProfit>0)titles.push("もうけ上手");
  if(state.dungeons.some(d=>d.rating>=4))titles.push("人気ダンジョンの魔王");
  if(!s.injuries&&s.visitors)titles.push("ボスを大切にした魔王");
  if(typeof rivalKnown==="function"&&rivalKnown()&&state.lord.rank>CompanyCore.rival(state).rank)titles.push("ゾルガに勝った魔王");
  if(s.loot>=20)titles.push("お宝たっぷりの魔王");
  if(operated>=2)titles.push("２店舗のオーナー");
  if(state.lord)titles.unshift(`称号「${CompanyCore.ranks[state.lord.rank].name}」`);
  if(!titles.length)titles.push("挑戦する魔物");
  const advice=!s.visitors?"次は魔物と宝をそろえ、街から道がつながる場所で営業しよう。":state.debt?"ヴィータを売って、月末の支払いを先に確かめよう。":s.injuries>2?"強い宝を置く前に、冒険者の予想Lvと守りを比べてみよう。":operated<2?"１店舗目が安定したら、工場で素材を増やして２店舗目へ！":state.cumulativeProfit<=0?"宝や魔物の消費を見て、使う量を少しずつ調整しよう。":"次は違う立地や宝で、新しい経営に挑戦してみよう。";
  return {score,rank,toS,titles,advice,breakdown};
}

function gradeHTML() {
  const grade=campaignGrade();
  return `<div class="gradeHero"><span>あなたの魔王成績</span><strong>${grade.rank}</strong><b>${grade.score} / 100点</b></div><p>${state.outcome}</p><p>${grade.rank==="S"?"最高ランクです！":grade.toS}</p><div class="gradeBreakdown">${grade.breakdown.map(row=>`<div><b>${row.label} ${row.points}/${row.max}点</b><p>${row.detail}</p></div>`).join("")}</div><ul class="titleList">${grade.titles.map(t=>`<li>${t}</li>`).join("")}</ul><div class="resultFlow"><span>来た冒険者<b>${state.stats.visitors}人</b></span><span>合計のもうけ<b>${state.cumulativeProfit}</b></span><span>ボスのけが<b>${state.stats.injuries}回</b></span></div><h3>次のチャレンジへ</h3><p>${grade.advice}</p>${state.outcome.includes("目標達成")&&state.scenarioId!=="master"?'<button data-experience="continue">今の会社で発展チャレンジへ</button>':""}`;
}

const HERO_SVG='<svg class="heroArt" viewBox="0 0 120 110" aria-hidden="true"><path d="M30 34 L22 8 L44 28 Z M90 34 L98 8 L76 28 Z" fill="#6b3d8f"/><path d="M14 92 C10 52 30 26 60 26 C90 26 110 52 106 92 C96 104 24 104 14 92 Z" fill="#8e5bb8"/><ellipse cx="44" cy="58" rx="9" ry="11" fill="#fff"/><ellipse cx="76" cy="58" rx="9" ry="11" fill="#fff"/><circle cx="46" cy="60" r="5" fill="#20382f"/><circle cx="74" cy="60" r="5" fill="#20382f"/><path d="M48 80 Q60 88 72 80" stroke="#20382f" stroke-width="4" fill="none" stroke-linecap="round"/><path d="M52 80 L55 86 L58 80" fill="#fff"/></svg>';
// タイトル画面（セーブしない。ページを開いたときだけ表示）
let titleOpen=typeof document!=="undefined";
// タイトルの中の画面：title（ロゴとはじめる）／ slots（セーブえらび）
let titleView="title";
// タイトル画面の背景：夜の山にあるダンジョン。入口が光り、冒険者が歩いて向かい、ヴィータの光がのぼっていく（絵はすべてこのファイルで描いたもの）
function titleSceneSVG() {
  let seed=7;const rnd=()=>{seed=(seed*16807)%2147483647;return seed/2147483647;};
  const stars=Array.from({length:110},()=>{const x=Math.round(rnd()*1600),y=Math.round(rnd()*520),r=(rnd()*1.6+0.5).toFixed(1),d=(rnd()*4).toFixed(2);return `<circle class="tStar" cx="${x}" cy="${y}" r="${r}" style="animation-delay:-${d}s"/>`;}).join("");
  const walker=(i,lamp)=>`<g class="tWalker" style="animation-delay:-${i*3.2}s"><g class="tStep" style="animation-delay:-${i*0.17}s"><circle cx="0" cy="-26" r="5.5"/><path d="M-6 -20 L6 -20 L8 0 L3 0 L1 -8 L-1 -8 L-3 0 L-8 0 Z"/>${lamp?'<path d="M7 -17 L13 -12" stroke="#0c0716" stroke-width="2.4"/><circle class="tLamp" cx="14" cy="-10" r="3.2"/>':'<path d="M-7 -19 L-15 -36" stroke="#0c0716" stroke-width="2.6" stroke-linecap="round"/>'}</g></g>`;
  const souls=[0,1,2,3,4,5,6].map(i=>`<circle class="tSoul" cx="${905+((i*37)%70)}" cy="690" r="${5+(i%3)*2}" style="animation-delay:-${(i*1.13).toFixed(2)}s"/>`).join("");
  const bat=(x,y,d)=>`<g class="tBat" style="animation-delay:-${d}s"><path transform="translate(${x} ${y})" d="M0 0 C-6 -8 -14 -8 -22 -2 C-16 -3 -12 0 -10 4 C-7 1 -3 1 0 4 C3 1 7 1 10 4 C12 0 16 -3 22 -2 C14 -8 6 -8 0 0 Z"/></g>`;
  const windows=[[1335,452],[1371,430],[1409,470],[1447,445],[1388,505]].map(([x,y],i)=>`<rect class="tWindow" x="${x}" y="${y}" width="7" height="12" rx="3" style="animation-delay:-${i*0.7}s"/>`).join("");
  return `<svg class="titleArt" viewBox="0 0 1600 900" preserveAspectRatio="xMidYMax slice" aria-hidden="true">
  <defs>
    <linearGradient id="tSky" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#07051a"/><stop offset=".38" stop-color="#1d0f3d"/><stop offset=".66" stop-color="#4a1b4f"/><stop offset=".82" stop-color="#9a3b3a"/><stop offset="1" stop-color="#e07a35"/></linearGradient>
    <radialGradient id="tMoonGlow"><stop offset="0" stop-color="#fff0c8" stop-opacity=".55"/><stop offset=".45" stop-color="#ffd59a" stop-opacity=".14"/><stop offset="1" stop-color="#ffd59a" stop-opacity="0"/></radialGradient>
    <radialGradient id="tCaveGlow"><stop offset="0" stop-color="#ffd27a" stop-opacity=".95"/><stop offset=".35" stop-color="#ff8a2a" stop-opacity=".55"/><stop offset="1" stop-color="#ff5a1a" stop-opacity="0"/></radialGradient>
    <linearGradient id="tFog" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#c9a8ff" stop-opacity="0"/><stop offset=".6" stop-color="#b996ff" stop-opacity=".18"/><stop offset="1" stop-color="#8f6ad8" stop-opacity=".05"/></linearGradient>
    <linearGradient id="tPath" x1="0" y1="1" x2="0" y2="0"><stop offset="0" stop-color="#6b3a3a"/><stop offset="1" stop-color="#b0562f"/></linearGradient>
    <radialGradient id="tCrown"><stop offset="0" stop-color="#fff3b0"/><stop offset="1" stop-color="#e5a52a"/></radialGradient>
    <filter id="tBlur" x="-50%" y="-50%" width="200%" height="200%"><feGaussianBlur stdDeviation="3"/></filter>
  </defs>
  <rect width="1600" height="900" fill="url(#tSky)"/>
  <g class="tStars">${stars}</g>
  <circle cx="1420" cy="120" r="240" fill="url(#tMoonGlow)"/>
  <circle cx="1420" cy="120" r="58" fill="#fff1d2"/><circle cx="1400" cy="104" r="10" fill="#f0dcb4"/><circle cx="1438" cy="142" r="14" fill="#f0dcb4"/><circle cx="1444" cy="96" r="6" fill="#f0dcb4"/>
  ${bat(380,210,0)}${bat(520,150,4)}${bat(260,300,8)}
  <path fill="#3a1f52" d="M0 600 L90 520 L170 560 L260 470 L360 545 L470 480 L560 560 L640 500 L720 555 L800 470 L880 540 L980 460 L1090 540 L1180 490 L1290 560 L1400 500 L1500 560 L1600 520 L1600 900 L0 900 Z"/>
  <path fill="#26143a" d="M0 680 L120 600 L230 650 L330 580 L450 640 L560 600 L700 650 L1180 640 L1260 590 L1300 560 L1320 520 L1500 520 L1530 560 L1600 600 L1600 900 L0 900 Z"/>
  <g fill="#1a0e2b"><path d="M1300 560 L1300 470 L1290 470 L1312 420 L1334 470 L1324 470 L1324 520 L1352 520 L1352 430 L1340 430 L1371 360 L1402 430 L1390 430 L1390 520 L1420 520 L1420 450 L1408 450 L1436 395 L1464 450 L1452 450 L1452 560 Z"/></g>
  ${windows}
  <path fill="#150a22" d="M640 900 L640 760 C700 700 760 640 830 600 C880 570 920 560 960 570 C1010 585 1060 630 1110 680 C1160 730 1200 780 1260 820 L1320 900 Z"/>
  <ellipse cx="935" cy="690" rx="190" ry="120" fill="url(#tCaveGlow)" class="tCaveGlow"/>
  <path fill="#2b0f08" d="M880 735 C880 660 905 630 935 630 C965 630 990 660 990 735 Z"/>
  <path fill="#ffb347" class="tCaveMouth" d="M893 735 C893 672 912 648 935 648 C958 648 977 672 977 735 Z"/>
  <path fill="#0d0614" d="M872 738 L998 738 L1004 748 L866 748 Z"/>
  <g class="tTorch"><rect x="860" y="690" width="5" height="45" fill="#3a2414"/><path class="tFlame" d="M862 690 C852 676 860 664 862 656 C866 666 874 676 862 690 Z"/></g>
  <g class="tTorch"><rect x="1005" y="690" width="5" height="45" fill="#3a2414"/><path class="tFlame" style="animation-delay:-.4s" d="M1007 690 C997 676 1005 664 1007 656 C1011 666 1019 676 1007 690 Z"/></g>
  <g filter="url(#tBlur)">${souls}</g>
  <path fill="url(#tPath)" opacity=".75" d="M700 900 C760 860 820 820 880 790 C905 776 920 760 925 748 L945 748 C944 765 935 785 905 805 C860 835 830 870 820 900 Z"/>
  <g class="tWalkers" fill="#0c0716">${walker(0,true)}${walker(1,false)}${walker(2,false)}${walker(3,true)}</g>
  <rect class="tFogBand" x="-200" y="700" width="2000" height="200" fill="url(#tFog)"/>
  <path fill="#0b0613" d="M0 900 L0 790 C80 770 160 790 240 770 C330 748 420 760 500 742 C560 730 610 745 650 770 C700 800 720 850 730 900 Z"/>
  <path fill="#0b0613" d="M1600 900 L1600 800 C1520 790 1460 810 1390 800 C1320 790 1290 820 1270 900 Z"/>
  <g class="tHero" transform="translate(655 748)">
    <path fill="#0b0613" d="M-62 8 C-60 -40 -40 -70 -24 -82 L-30 -112 L-12 -92 C-4 -96 4 -96 12 -92 L30 -112 L24 -82 C40 -70 60 -40 62 8 Z"/>
    <path class="tCape" fill="#3d1250" d="M-52 6 C-60 -30 -46 -58 -22 -70 L22 -70 C46 -58 60 -30 52 6 C30 -2 -30 -2 -52 6 Z" opacity=".9"/>
    <path fill="url(#tCrown)" d="M-20 -104 L-14 -122 L-6 -108 L0 -126 L6 -108 L14 -122 L20 -104 Z"/>
    <ellipse class="tEye" cx="-11" cy="-80" rx="5" ry="3.5"/><ellipse class="tEye" cx="11" cy="-80" rx="5" ry="3.5"/>
    <path d="M44 -66 L58 10" stroke="#0b0613" stroke-width="6" stroke-linecap="round"/><circle class="tOrbGlow" cx="43" cy="-74" r="22" fill="#b46bff" opacity=".35" filter="url(#tBlur)"/><circle class="tOrb" cx="43" cy="-74" r="8" fill="#e6c8ff"/>
  </g>
  </svg>`;
}
const TITLE_CROWN='<svg class="logoCrown" viewBox="0 0 64 40" aria-hidden="true"><path d="M4 34 L8 10 L20 22 L32 4 L44 22 L56 10 L60 34 Z" fill="#ffd25a" stroke="#5a2a08" stroke-width="3" stroke-linejoin="round"/><circle cx="32" cy="24" r="4" fill="#c0306a"/><circle cx="16" cy="28" r="2.6" fill="#4fb0ff"/><circle cx="48" cy="28" r="2.6" fill="#4fb0ff"/></svg>';
// タイトル画面の背景：洞くつの絵（art/bg_cave.png）に、青いヴィータの火がゆらゆらのぼる。絵がなければ夜の風景（titleSceneSVG）
function titleBackdropHTML() {
  const wisps=Array.from({length:14},(_,i)=>`<i class="tWisp" style="left:${(i*73+17)%100}%;animation-delay:-${(i*1.37%9).toFixed(2)}s;animation-duration:${(8+i%5*1.4).toFixed(1)}s;--s:${(0.6+(i*7%5)/6).toFixed(2)}"></i>`).join("");
  return `<div class="titleBackdrop"><img class="titleBgArt" src="art/bg_cave.png" alt="" draggable="false" onerror="this.replaceWith(document.createRange().createContextualFragment(titleSceneSVG()))"><div class="titleVeil"></div><div class="titleWisps">${wisps}</div></div>`;
}
// ロゴは art/title_logo.png（ユーザーが用意した絵）。読めなければ文字のロゴ
function titleLogoHTML() {
  return `<h1 class="titleLogo"><img class="titleLogoArt" src="art/title_logo.png" alt="魔王CEOのダンジョンカンパニー" draggable="false" onerror="this.hidden=true;this.nextElementSibling.hidden=false"><span class="titleLogoText" hidden>${TITLE_CROWN}<span class="logoSub">魔王CEOの</span><span class="logoMain">ダンジョンカンパニー</span><span class="logoEn">DEMON CEO: THE DUNGEON COMPANY</span></span></h1>`;
}
function titleHTML() {
  if(titleView==="slots")return slotsHTML();
  return `<div class="titleScene">${titleBackdropHTML()}<div class="titleContent">${titleLogoHTML()}<div class="titleMenu"><button class="titleStart" data-experience="titleStart">はじめる</button></div></div></div>`;
}
// セーブえらび：3つの枠。からっぽの枠を押すと新しいゲーム
function slotCardHTML(info) {
  const head=`<span class="slotNo">セーブ ${info.slot}</span>`;
  if(info.status==="ok")return `<div class="slotCard filled"><button class="slotMain" data-experience="slot" data-slot="${info.slot}">${head}<b>${info.turn}か月目・「${info.rank}」</b><span class="slotStats">魔貨 ${info.maka}・魔力 ${info.power}・ダンジョン ${info.stores}</span>${info.outcome?`<span class="slotDone">${info.outcome.includes("目標達成")?"目標達成！":"チャレンジ終了"}</span>`:""}<span class="slotGo">つづきから ▶</span></button><button class="slotDelete" data-experience="slotDelete" data-slot="${info.slot}" aria-label="セーブ${info.slot}をけす">けす</button></div>`;
  if(info.status==="empty")return `<div class="slotCard empty"><button class="slotMain" data-experience="slot" data-slot="${info.slot}">${head}<b>からっぽ</b><span class="slotGo">ニューゲーム ▶</span></button></div>`;
  return `<div class="slotCard broken"><button class="slotMain" data-experience="slot" data-slot="${info.slot}">${head}<b>${info.status==="old"?"前の版のセーブ":"読めないセーブ"}</b><span class="slotStats">この版では読めません。押すと新しく始めます。</span><span class="slotGo">ニューゲーム ▶</span></button></div>`;
}
function slotsHTML() {
  return `<div class="titleScene slotScene">${titleBackdropHTML()}<div class="slotShade"></div><div class="slotContent"><h2 class="slotTitle">セーブをえらぶ</h2><p class="slotLead">つづきから遊ぶか、からっぽの枠で新しく始めよう。</p><div class="slotList">${SAVE_SLOTS.map(n=>slotCardHTML(slotSummary(n))).join("")}</div><button class="titleSub" data-experience="slotBack">もどる</button></div></div>`;
}
const EPILOGUE=[
  "平和にあきていた人々は、あなたのダンジョンで久しぶりに胸をおどらせた。",
  "倒しすぎず、帰しすぎず。冒険者がまた来たくなる場所を作ったのは、ほかでもないあなただ。",
  "はぐれ魔族だったあなたは、多くの配下を従える、この時代の魔王になった。",
];
// 称号ごとの物語（称号アップのときに一言そえる）
const RANK_STORY=[
  "",
  "人間の村で「森に新しいダンジョンができたらしい」と噂になりはじめた。",
  "まわりの魔物たちが、あなたを「親分」と呼ぶようになった。",
  "人間の王様が、あなたの名前を聞いて顔をしかめたという。",
  "「先代の魔王の再来か？」――街では勇者をさがす声が上がっている。これからは本名「ヴェルゼ・クロウ」を名のろう。",
  "",
];
function rankUpHTML() {
  const rank=CompanyCore.ranks[state.lord.rank],next=CompanyCore.ranks[state.lord.rank+1];
  if(!next)return `<div class="rankUp maouEnding">${HERO_SVG}<p class="rankUpName">「${rank.name}」</p>${EPILOGUE.map(t=>`<p>${t}</p>`).join("")}<p class="endingStats">魔力${state.lord.power}・配下${CompanyCore.followers(state)}・来た冒険者${state.stats.visitors}人</p><p class="hint">経営はこのまま続けられます。チャレンジの目標もたしかめよう。</p><div class="storyChoices"><button data-experience="celebrate">魔王として経営をつづける</button></div></div>`;
  return `<div class="rankUp">${HERO_SVG}<p class="rankUpName">「${rank.name}」</p>${RANK_STORY[state.lord.rank]?`<p class="rankStory">${RANK_STORY[state.lord.rank]}</p>`:""}<p>${rank.bonus}</p><p class="hint">つぎの称号「${next.name}」：魔力${next.power}・配下${next.followers}（いま魔力${state.lord.power}・配下${CompanyCore.followers(state)}）</p><div class="storyChoices"><button data-experience="celebrate">つづける</button></div></div>`;
}

// 効果音（WebAudioで合成。設定はセーブとは別にlocalStorageへ）
const SOUND_KEY="demon-ceo-sound";
let soundContext=null;
function soundEnabled(){try{return typeof localStorage!=="undefined"&&localStorage.getItem(SOUND_KEY)!=="off";}catch{return false;}}
function setSoundEnabled(on){try{localStorage.setItem(SOUND_KEY,on?"on":"off");}catch{}}
const SOUND_NOTES={
  coin:[[988,.06,"square"],[1319,.12,"square"]],
  absorb:[[330,.12,"sine"],[494,.12,"sine"],[740,.22,"sine"]],
  fanfare:[[523,.12,"triangle"],[659,.12,"triangle"],[784,.12,"triangle"],[1047,.36,"triangle"]],
  hit:[[180,.05,"square"]],
  soul:[[660,.08,"sine"],[880,.14,"sine"]],
  pop:[[420,.05,"triangle"],[260,.08,"triangle"]],
  bell:[[784,.18,"sine"],[1175,.3,"sine"]],
  click:[[880,.035,"triangle"],[1320,.05,"triangle"]],
  back:[[660,.035,"triangle"],[440,.06,"triangle"]],
};
// ボタンを押した音：ほかの効果音を鳴らすボタンでは鳴らさない（同じ押しで2つ重ねない）
let pendingClick=null;
function buttonSound(button){
  const back=button.matches('[aria-label="閉じる"],[data-experience="close"],.storyBack,.talkBack')||/^(×|閉じる|とじる|もどる|戻る|やめる)$/.test(button.textContent.trim());
  pendingClick=back?"back":"click";
  setTimeout(()=>{if(pendingClick){const name=pendingClick;pendingClick=null;playSound(name);}},0);
}
if(typeof document!=="undefined")document.addEventListener("click",e=>{
  const button=e.target.closest?.("button,[role=button]");
  if(button&&!button.disabled)buttonSound(button);
},true);
function playSound(name){
  if(!soundEnabled()||typeof window==="undefined")return;
  const Ctx=window.AudioContext||window.webkitAudioContext;const notes=SOUND_NOTES[name];
  if(!Ctx||!notes)return;
  if(name!=="click"&&name!=="back")pendingClick=null;
  try{
    soundContext ||= new Ctx();
    if(soundContext.state==="suspended")soundContext.resume();
    let t=soundContext.currentTime;
    for(const [freq,len,type] of notes){
      const osc=soundContext.createOscillator(),gain=soundContext.createGain();
      osc.type=type;osc.frequency.value=freq;
      gain.gain.setValueAtTime(.0001,t);gain.gain.exponentialRampToValueAtTime(name==="click"||name==="back"?.045:.08,t+.008);gain.gain.exponentialRampToValueAtTime(.0001,t+len);
      osc.connect(gain).connect(soundContext.destination);osc.start(t);osc.stop(t+len+.02);t+=len*.85;
    }
  }catch{}
}

// BGM：WebAudioで合成する静かな曲（暗い短調。低いドローンと、まばらなベルの分散和音）。効果音と同じ設定でON/OFF。
//   ブラウザーは押す前に音を出せないので、セーブをえらんでゲームが始まったときに鳴らしはじめる
const BGM_BEAT=0.62, BGM_ROOT=110; // ラ（A2）
const BGM_CHORDS=[[0,3,7],[-4,0,3],[-7,-4,0],[-5,-2,2]]; // ラ短調：i → VI → iv → v
const bgm={timer:null,master:null,step:0,next:0};
function bgmTone(freq,start,len,type,peak,attack){
  const ctx=soundContext,osc=ctx.createOscillator(),gain=ctx.createGain();
  osc.type=type;osc.frequency.value=freq;gain.gain.setValueAtTime(.0001,start);gain.gain.exponentialRampToValueAtTime(peak,start+attack);gain.gain.exponentialRampToValueAtTime(.0001,start+len);
  osc.connect(gain).connect(bgm.master);osc.start(start);osc.stop(start+len+.05);
}
function bgmBeat(step,t){
  const chord=BGM_CHORDS[Math.floor(step/16)%BGM_CHORDS.length],hz=n=>BGM_ROOT*Math.pow(2,n/12);
  if(step%16===0){bgmTone(hz(chord[0])/2,t,BGM_BEAT*17,"triangle",.09,2.2);bgmTone(hz(chord[0]+7)/2*1.003,t,BGM_BEAT*17,"sine",.05,2.6);}
  const h=(Math.imul(step+7,2654435761)>>>0)%7;
  if(step%2===0||h<2){const tone=chord[(step>>1)%3]+12*(1+(h%2));bgmTone(hz(tone),t,2.4,"sine",h<2?.03:.045,.02);}
}
function bgmTick(){if(!soundContext)return;while(bgm.next<soundContext.currentTime+.8){bgmBeat(bgm.step,bgm.next);bgm.step++;bgm.next+=BGM_BEAT;}}
function startBgm(){
  if(bgm.timer||!soundEnabled()||typeof window==="undefined")return;
  const Ctx=window.AudioContext||window.webkitAudioContext;if(!Ctx)return;
  try{
    soundContext ||= new Ctx();if(soundContext.state==="suspended")soundContext.resume();
    const filter=soundContext.createBiquadFilter();filter.type="lowpass";filter.frequency.value=1800;
    bgm.master=soundContext.createGain();bgm.master.gain.setValueAtTime(.0001,soundContext.currentTime);bgm.master.gain.exponentialRampToValueAtTime(.35,soundContext.currentTime+3);
    bgm.master.connect(filter).connect(soundContext.destination);bgm.step=0;bgm.next=soundContext.currentTime+.2;bgm.timer=setInterval(bgmTick,250);bgmTick();
  }catch{}
}
function stopBgm(){
  if(!bgm.timer)return;clearInterval(bgm.timer);bgm.timer=null;
  const m=bgm.master;bgm.master=null;try{m.gain.cancelScheduledValues(soundContext.currentTime);m.gain.setValueAtTime(m.gain.value,soundContext.currentTime);m.gain.exponentialRampToValueAtTime(.0001,soundContext.currentTime+.6);setTimeout(()=>m.disconnect(),800);}catch{}
}
// 「はじめる」：音は鳴らさず、真っ黒なコウモリの大群が飛び出して画面をうめつくし、黒くなって次の画面へ
let titleLeaving=false;
const BAT_SVG='<svg viewBox="-32 -14 64 28" aria-hidden="true"><g class="batWing batWingL"><path d="M-3 -2 C-10 -12 -22 -12 -31 -4 C-24 -5 -20 -1 -19 4 C-15 0 -10 0 -7 4 C-6 0 -4 -1 -3 0 Z"/></g><g class="batWing batWingR"><path d="M3 -2 C10 -12 22 -12 31 -4 C24 -5 20 -1 19 4 C15 0 10 0 7 4 C6 0 4 -1 3 0 Z"/></g><path d="M0 -8 L-2.5 -11 L-2.5 -5 C-4 -3 -4 3 0 7 C4 3 4 -3 2.5 -5 L2.5 -11 Z"/></svg>';
function titleLeave(root,done){
  if(titleLeaving)return;
  titleLeaving=true;pendingClick=null;
  const still=typeof matchMedia==="function"&&matchMedia("(prefers-reduced-motion: reduce)").matches;
  let seed=11;const rnd=()=>{seed=(seed*16807)%2147483647;return seed/2147483647;};
  const bats=still?"":Array.from({length:110},(_,i)=>{
    const a=-Math.PI*(.05+.9*rnd()),dist=200+rnd()*600;
    const dx=Math.round(Math.cos(a)*dist),dy=Math.round(Math.sin(a)*dist*.6),s=(6+rnd()*12).toFixed(2),d=(i*.006+rnd()*.08).toFixed(2),f=(.09+rnd()*.06).toFixed(2);
    return `<i class="titleBat" style="--dx:${dx}px;--dy:${dy}px;--r:${Math.round(dx/60)}deg;--s:${s};animation-delay:${d}s;--flap:${f}s;left:${8+rnd()*84}%;top:${25+rnd()*70}%">${BAT_SVG}</i>`;
  }).join("");
  const veil=document.createElement("div");veil.className="titleBats";veil.innerHTML=`<div class="titleDark"></div>${bats}`;
  root.appendChild(veil);
  setTimeout(()=>{done();veil.classList.add("titleBatsOut");setTimeout(()=>{veil.remove();titleLeaving=false;},700);},still?350:1250);
}
function closeExperience() {
  if(titleOpen)return; // タイトルとセーブえらびは、枠をえらぶまで閉じない
  if(!state.introSeen)state.introSeen=true;
  if(state.lord&&state.lord.celebrated<state.lord.rank)state.lord.celebrated=state.lord.rank;
  state.eventOpen=false;state.scoreOpen=false;
  document.getElementById("experienceModal")?.setAttribute("hidden","");
}

function renderExperience() {
  let root=document.getElementById("experienceModal");
  if(!root){root=document.createElement("div");root.id="experienceModal";root.className="companyModal experienceModal";root.hidden=true;root.innerHTML='<section class="companyDialog" role="dialog" aria-modal="true" aria-labelledby="experienceTitle"><header><b id="experienceTitle"></b><button data-experience="close" aria-label="閉じる">×</button></header><div id="experienceBody"></div></section>';document.body.appendChild(root);
    root.addEventListener("click",e=>{
      const action=e.target.closest("[data-experience]")?.dataset.experience;
      if(e.target===root||action==="close")closeExperience();
      if(action==="event"){if(resolveStoryEvent(Number(e.target.closest("[data-choice]").dataset.choice))){closeExperience();render();}}
      if(action==="titleStart"){titleLeave(root,()=>{titleView="slots";renderExperience();});return;}
      if(action==="slotBack"){titleView="title";renderExperience();return;}
      if(action==="slotDelete"){const n=Number(e.target.closest("[data-slot]").dataset.slot);if(window.confirm(`セーブ${n}をけしますか？ もとにもどせません。`)){deleteSlot(n);renderExperience();}return;}
      if(action==="slot"){const n=Number(e.target.closest("[data-slot]").dataset.slot),info=slotSummary(n);
        if(info.status==="old"||info.status==="broken"){if(!window.confirm(`セーブ${n}はこの版では読めません。新しく始めますか？（前のセーブは別の場所に残します）`))return;}
        const how=chooseSlot(n);if(!how)return;titleOpen=false;titleView="title";prologueLine=0;playSound("bell");startBgm();
        if(how==="loaded")addLog(`セーブ${n}をつづきから遊びます。`);
        render();renderExperience();return;}
      if(action==="prologueNext"||action==="prologueBack"){e.stopPropagation();prologueLine=clamp(prologueLine+(action==="prologueNext"?1:-1),0,PROLOGUE_SCRIPT.length-1);renderExperience();return;}
      if(action==="prologueDone"){state.introSeen=true;prologueLine=0;closeExperience();render();return;}
      if(action==="celebrate"){closeExperience();render();}
      if(action==="continue"){const result=CompanyCore.continueScenario(state);addLog(result.message);if(result.ok)closeExperience();render();}
    });
    document.addEventListener("keydown",e=>{if(e.key==="Escape")closeExperience();});
  }
  document.documentElement.classList.add("booted"); // ここまで来たら地図を出してよい（タイトルは同じ描画で上に出る）
  root.classList.toggle("storyMode",!titleOpen&&!state.introSeen);
  if(titleOpen){root.hidden=false;root.classList.add("titleMode");document.getElementById("experienceTitle").textContent="";document.getElementById("experienceBody").innerHTML=titleHTML();return;}
  root.classList.remove("titleMode");
  const intro=!state.introSeen;
  const event=!intro&&state.eventOpen?pendingStoryEvent():null;
  const rankUp=!intro&&!event&&state.lord&&state.lord.rank>state.lord.celebrated&&!(typeof RANK_TALKS!=="undefined"&&RANK_TALKS.every(id=>typeof STORY!=="undefined"&&STORY[id]));// 称号アップはふつう全画面の場面（RANK_TALKS）で祝う。台本がないときだけ小窓
  root.hidden=!intro&&!event&&!rankUp&&!state.scoreOpen;
  if(intro){document.getElementById("experienceTitle").textContent="はじまりの物語";showStage(document.getElementById("experienceBody"),prologueHTML());return;}
  if(rankUp){if(root.dataset.shownRank!==String(state.lord.rank)){root.dataset.shownRank=String(state.lord.rank);playSound("fanfare");}document.getElementById("experienceTitle").textContent=state.lord.rank===CompanyCore.ranks.length-1?"魔王誕生！":"称号アップ！";document.getElementById("experienceBody").innerHTML=rankUpHTML();return;}
  if(event){document.getElementById("experienceTitle").textContent=event.title;document.getElementById("experienceBody").innerHTML=`<p>${event.text}</p><div class="storyChoices">${event.choices.map((c,i)=>`<button data-experience="event" data-choice="${i}">${c}</button>`).join("")}</div>`;}
  if(state.scoreOpen){document.getElementById("experienceTitle").textContent="今回の成績表";document.getElementById("experienceBody").innerHTML=gradeHTML();}
}

function openAdventureReplay(index) {
  const report=state.monthReport[index],d=state.dungeons[index];
  if(!report||!d||d.name!==report.name)return;
  openPatrol(`${report.name}の巡回：${state.settlement?.month??state.turn-1}か月目の記録`,patrolInput(d,report,d.lastWalk),"この月の営業の記録です。");
}
