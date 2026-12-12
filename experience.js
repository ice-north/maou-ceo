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
  // いい宝ほど、強い冒険者がうわさを聞いてやってくる
  const level=Math.max(1,Math.round(2+CompanyCore.chestLure(d)/3+(route?.city.capital?1:0)+(state.monthEffect?.level||0)));
  // 開店して間もないうちは初心者がやって来る：1か月目はLv1、2か月目はLv2まで、3か月目はLv3まで。そのあとは宝しだい
  const months=d.operatingMonths||0;
  return months<CompanyCore.BEGINNER_MONTHS?Math.min(level,months+1):level;
}
// 魔物全体の強さ（魔物の巣に分かれて住む）とボスの強さ
function dungeonPowers(d,level) {
  const effects=CompanyCore.monsterEffects(d,level,MONSTERS,monsterPower);
  const monster=effects.power*CompanyCore.rankPowerFactor(state)+CompanyCore.subBossPower(state,d);
  const boss=CompanyCore.person(state,d.bossId)?d.bossState.level:0;
  return {monster,boss,total:monster+boss*2,effects};
}
// DungeonSim に渡す入力（ダンジョンの中の形・居心地・魔物と宝）
function simInput(d,visitors,level,seed) {
  const area=CompanyCore.roomArea(d),p=dungeonPowers(d,level);
  return {rooms:CompanyCore.roomsOf(d),cols:area.cols,rows:area.rows,comfort:CompanyCore.roomComfort(d),visitors,level,monsterPower:p.monster,bossPower:p.boss,chest:d.chest,items:CompanyCore.chestItems,seed};
}
const FORECAST_VISITORS=40;
let forecastMemo={key:"",value:null};
function forecastBattle(d) {
  const level=adventurerLevel(d),p=dungeonPowers(d,level);
  const key=JSON.stringify([d.id,state.turn,level,p.monster,p.boss,d.rooms,d.entranceWide,d.chest,d.size]);
  if(forecastMemo.key===key)return forecastMemo.value;
  const rooms=CompanyCore.roomStats(d);
  const sim=DungeonSim.run(simInput(d,FORECAST_VISITORS,level,`forecast|${d.id}|${state.turn}`));
  const mood=DungeonSim.mood(sim.counts),shares={};
  for(const k of DungeonSim.OUTCOMES)shares[k]=sim.counts[k]/FORECAST_VISITORS;
  const pressure=level*10,rate=shares.defeated;
  const warning=!rooms.ok?`ダンジョンの中：${rooms.problem}`:!totalGarrison(d)?"魔物を置くと営業できます":!CompanyCore.chestGoods(d)?"宝箱に宝を入れると冒険者が来ます"
    :d.chest.mimic>CompanyCore.chestGoods(d)?"ミミックが多すぎ！ だまされた冒険者のストレスがたまり、魂より評判が下がりそう"
    :mood.cause==="defeated"?"倒しすぎ注意！ 生きて帰る人が減ると、満足度と人気が下がります"
    :level*3>p.total?"冒険者が強すぎてボスがけがをしそう。魔物を増やそう"
    :mood.cause==="stressed"&&mood.score<70?"せまい・くらい道でストレスがたまっています。通路を部屋にかえる・たいまつ・入口を広げよう"
    :mood.cause==="bored"&&mood.score<70&&CompanyCore.chestLure(d)<9?"宝箱の中身が地味で、ものたりないようです。装備や回復薬を入れてみよう"
    :mood.cause==="bored"&&mood.score<70?"見る所や手ごたえが少なく、ものたりないようです。魔物の巣や部屋を足そう"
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
  return `<section class="battleComparison"><b>次に来る冒険者の予想：Lv${f.level}</b>${notice}${meter}<div class="strengthRow"><span>ダンジョンの守り</span><meter min="0" max="${max}" value="${f.power}">${Math.round(f.power)}</meter><strong>${Math.round(f.power)}</strong></div><div class="strengthRow"><span>冒険者の戦力</span><meter min="0" max="${max}" value="${f.pressure}">${f.pressure}</meter><strong>${f.pressure}</strong></div><p>${f.warning}</p></section>`;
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
  const best=["relic","blade","sword"].find(k=>report.taken?.[k]>0);
  if(best&&stars>=2&&report.souls/Math.max(1,report.visitors)<=0.72){stars=Math.max(stars,best==="sword"?4:5);text=`${CompanyCore.chestItems[best].name}を手に入れた！ みんなに自慢しよう。`;}
  else if(report.mimics>0&&stars>=3){stars=3;text="宝箱だと思ったらミミックだった！ びっくりしたけど、話のたねになった。";}
  d.reviews.unshift({month:state.turn,level:report.avgLevel,stars,text});d.reviews=d.reviews.slice(0,8);
}

function reviewsHTML(d) {
  return `<section class="travelerReviews"><h3>たびログ</h3>${d.reviews.length?d.reviews.map(r=>`<article><b>${"★".repeat(r.stars)}${"☆".repeat(5-r.stars)}</b><span> 冒険者Lv${r.level}・${r.month}か月目</span><p>${r.text}</p></article>`).join(""):'<p>生還した冒険者が、ここに口コミを書きます。</p>'}</section>`;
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
  const score=breakdown.reduce((sum,row)=>sum+row.points,0);
  const titles=[];
  if(state.cumulativeProfit>0)titles.push("もうけ上手");
  if(state.dungeons.some(d=>d.rating>=4))titles.push("人気ダンジョンの魔王");
  if(!s.injuries&&s.visitors)titles.push("ボスを大切にした魔王");
  if(s.loot>=20)titles.push("お宝たっぷりの魔王");
  if(operated>=2)titles.push("２店舗のオーナー");
  if(state.lord)titles.unshift(`称号「${CompanyCore.ranks[state.lord.rank].name}」`);
  if(!titles.length)titles.push("挑戦する魔物");
  const advice=!s.visitors?"次は魔物と宝をそろえ、街から道がつながる場所で営業しよう。":state.debt?"魂を売って、月末の支払いを先に確かめよう。":s.injuries>2?"強い宝を置く前に、冒険者の予想Lvと守りを比べてみよう。":operated<2?"１店舗目が安定したら、工場で素材を増やして２店舗目へ！":state.cumulativeProfit<=0?"宝や魔物の消費を見て、使う量を少しずつ調整しよう。":"次は違う立地や宝で、新しい経営に挑戦してみよう。";
  return {score,rank:score>=80?"S":score>=60?"A":score>=40?"B":"C",titles,advice,breakdown};
}

function gradeHTML() {
  const grade=campaignGrade();
  return `<div class="gradeHero"><span>あなたの魔王成績</span><strong>${grade.rank}</strong><b>${grade.score} / 100点</b></div><p>${state.outcome}</p><p>${grade.rank==="S"?"最高ランクです！":`Sランクまであと${80-grade.score}点`}</p><div class="gradeBreakdown">${grade.breakdown.map(row=>`<div><b>${row.label} ${row.points}/${row.max}点</b><p>${row.detail}</p></div>`).join("")}</div><ul class="titleList">${grade.titles.map(t=>`<li>${t}</li>`).join("")}</ul><div class="resultFlow"><span>来た冒険者<b>${state.stats.visitors}人</b></span><span>合計のもうけ<b>${state.cumulativeProfit}</b></span><span>ボスのけが<b>${state.stats.injuries}回</b></span></div><h3>次のチャレンジへ</h3><p>${grade.advice}</p>${state.outcome.includes("目標達成")&&state.scenarioId!=="master"?'<button data-experience="continue">今の会社で発展チャレンジへ</button>':""}`;
}

const HERO_SVG='<svg class="heroArt" viewBox="0 0 120 110" aria-hidden="true"><path d="M30 34 L22 8 L44 28 Z M90 34 L98 8 L76 28 Z" fill="#6b3d8f"/><path d="M14 92 C10 52 30 26 60 26 C90 26 110 52 106 92 C96 104 24 104 14 92 Z" fill="#8e5bb8"/><ellipse cx="44" cy="58" rx="9" ry="11" fill="#fff"/><ellipse cx="76" cy="58" rx="9" ry="11" fill="#fff"/><circle cx="46" cy="60" r="5" fill="#20382f"/><circle cx="74" cy="60" r="5" fill="#20382f"/><path d="M48 80 Q60 88 72 80" stroke="#20382f" stroke-width="4" fill="none" stroke-linecap="round"/><path d="M52 80 L55 86 L58 80" fill="#fff"/></svg>';
const PROLOGUE=[
  {title:"平和すぎる世界",text:"先代の魔王が討たれて、世界は平和になった。けれど人々は、刺激のない毎日に、少しずつうんざりしている。"},
  {title:"魔物は、魂で強くなる",text:"この世界の魔物は、人間の魂を取り込んで強くなる。強い魔物は道ばたで人を襲う。でも、あなたはまだ弱い、ただ一匹の魔物にすぎない。"},
  {title:"そうだ、ダンジョンを作ろう",text:"人間のほうから来てくれる場所を作ればいい。倒しすぎず、帰しすぎず。口コミで客を呼び、魂を集めて、次の時代の魔王になるのだ！"},
];
let prologuePage=0;
// タイトル画面（セーブしない。ページを開いたときだけ表示）
let titleOpen=typeof document!=="undefined";
function titleHTML() {
  const playing=state.turn>1||state.dungeons.length>0;
  const where=playing?`${state.turn}か月目・称号「${CompanyCore.ranks[state.lord?.rank||0].name}」`:"";
  return `<div class="titleScreen">${HERO_SVG}<h1>魔王CEOの<br>最強カンパニー</h1><p class="titleTagline">一匹の魔物から、次の時代の魔王へ。<br>ダンジョンを経営して、人間の魂を集めよう。</p><div class="storyChoices"><button class="titleStart" data-experience="titleStart">${playing?`つづきから<small>${where}</small>`:"はじめる"}</button>${playing?'<button data-experience="titleReset">はじめから</button>':""}</div><p class="hint">倒しすぎず、帰しすぎず。「活かさず殺さず」がもうけのコツ。</p></div>`;
}
function prologueHTML() {
  const page=PROLOGUE[prologuePage],last=prologuePage===PROLOGUE.length-1;
  return `<div class="prologue">${HERO_SVG}<p class="prologueStep">${prologuePage+1} / ${PROLOGUE.length}</p><p>${page.text}</p>${last?`<ol class="rankRoad">${CompanyCore.ranks.map(r=>`<li>${r.name}</li>`).join("")}</ol><p class="hint">魂は「売る」とお金に、「取り込む」とあなたの力になります。</p>`:""}<div class="storyChoices">${prologuePage?'<button data-experience="prologueBack">もどる</button>':""}<button data-experience="${last?"prologueDone":"prologueNext"}">${last?"ダンジョン経営をはじめる":"つぎへ"}</button></div></div>`;
}
const EPILOGUE=[
  "平和にあきていた人々は、あなたのダンジョンで久しぶりに胸をおどらせた。",
  "倒しすぎず、帰しすぎず。冒険者がまた来たくなる場所を作ったのは、ほかでもないあなただ。",
  "はぐれ魔物だったあなたは、多くの配下を従える、この時代の魔王になった。",
];
// 称号ごとの物語（称号アップのときに一言そえる）
const RANK_STORY=[
  "",
  "人間の村で「森に新しいダンジョンができたらしい」と噂になりはじめた。",
  "まわりの魔物たちが、あなたを「親分」と呼ぶようになった。",
  "人間の王様が、あなたの名前を聞いて顔をしかめたという。",
  "「先代の魔王の再来か？」――街では勇者をさがす声が上がっている。",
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
};
function playSound(name){
  if(!soundEnabled()||typeof window==="undefined")return;
  const Ctx=window.AudioContext||window.webkitAudioContext;const notes=SOUND_NOTES[name];
  if(!Ctx||!notes)return;
  try{
    soundContext ||= new Ctx();
    if(soundContext.state==="suspended")soundContext.resume();
    let t=soundContext.currentTime;
    for(const [freq,len,type] of notes){
      const osc=soundContext.createOscillator(),gain=soundContext.createGain();
      osc.type=type;osc.frequency.value=freq;
      gain.gain.setValueAtTime(.0001,t);gain.gain.exponentialRampToValueAtTime(.08,t+.01);gain.gain.exponentialRampToValueAtTime(.0001,t+len);
      osc.connect(gain).connect(soundContext.destination);osc.start(t);osc.stop(t+len+.02);t+=len*.85;
    }
  }catch{}
}

function closeExperience() {
  if(titleOpen){titleOpen=false;document.getElementById("experienceModal")?.setAttribute("hidden","");renderExperience();return;}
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
      if(action==="titleStart"){titleOpen=false;playSound("bell");renderExperience();return;}
      if(action==="titleReset"){titleOpen=false;renderExperience();document.getElementById("resetBtn")?.click();return;}
      if(action==="prologueNext"||action==="prologueBack"){prologuePage=clamp(prologuePage+(action==="prologueNext"?1:-1),0,PROLOGUE.length-1);renderExperience();}
      if(action==="prologueDone"){state.introSeen=true;prologuePage=0;closeExperience();render();}
      if(action==="celebrate"){closeExperience();render();}
      if(action==="continue"){const result=CompanyCore.continueScenario(state);addLog(result.message);if(result.ok)closeExperience();render();}
    });
    document.addEventListener("keydown",e=>{if(e.key==="Escape")closeExperience();});
  }
  if(titleOpen){root.hidden=false;root.classList.add("titleMode");document.getElementById("experienceTitle").textContent="";document.getElementById("experienceBody").innerHTML=titleHTML();return;}
  root.classList.remove("titleMode");
  const intro=!state.introSeen;
  const event=!intro&&state.eventOpen?pendingStoryEvent():null;
  const rankUp=!intro&&!event&&state.lord&&state.lord.rank>state.lord.celebrated;
  root.hidden=!intro&&!event&&!rankUp&&!state.scoreOpen;
  if(intro){document.getElementById("experienceTitle").textContent=PROLOGUE[prologuePage].title;document.getElementById("experienceBody").innerHTML=prologueHTML();return;}
  if(rankUp){if(root.dataset.shownRank!==String(state.lord.rank)){root.dataset.shownRank=String(state.lord.rank);playSound("fanfare");}document.getElementById("experienceTitle").textContent=state.lord.rank===CompanyCore.ranks.length-1?"魔王誕生！":"称号アップ！";document.getElementById("experienceBody").innerHTML=rankUpHTML();return;}
  if(event){document.getElementById("experienceTitle").textContent=event.title;document.getElementById("experienceBody").innerHTML=`<p>${event.text}</p><div class="storyChoices">${event.choices.map((c,i)=>`<button data-experience="event" data-choice="${i}">${c}</button>`).join("")}</div>`;}
  if(state.scoreOpen){document.getElementById("experienceTitle").textContent="今回の成績表";document.getElementById("experienceBody").innerHTML=gradeHTML();}
}

function openAdventureReplay(index) {
  const report=state.monthReport[index],d=state.dungeons[index];
  if(!report||!d||d.name!==report.name)return;
  openPatrol(`${report.name}の巡回：${state.settlement?.month??state.turn-1}か月目の記録`,patrolInput(d,report,d.lastWalk),"この月の営業の記録です。");
}
