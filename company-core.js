(function(root,factory){const api=factory();if(typeof module!=="undefined"&&module.exports)module.exports=api;root.CompanyCore=api;})(globalThis,function(){
  "use strict";
  // 採用候補。強い魔族ほど、主人公の魔力（power）が大きくないと来てくれない
  const candidates=[{name:"プルン",race:"大スライム",level:1,cost:15,wage:1,power:0},{name:"ギル",race:"ゴブリン",level:2,cost:30,wage:1,power:15},{name:"ガラン",race:"鬼族",level:3,cost:55,wage:2,power:60},{name:"ネロ",race:"死霊族",level:5,cost:95,wage:3,power:150},{name:"ヴァルグ",race:"竜族",level:7,cost:160,wage:4,power:300}];
  // 魔力ごとの、社員を育てられるLvの上限（雇うときと同じ考え：魔力が大きいほど強い部下を持てる）
  const levelCaps=[{power:0,level:3},{power:15,level:4},{power:60,level:6},{power:150,level:8},{power:300,level:10}];
  function levelCap(power){let cap=levelCaps[0].level;for(const c of levelCaps)if(power>=c.power)cap=c.level;return cap;}
  function nextLevelCap(power){return levelCaps.find(c=>c.power>power)||null;}
  const scenarios={starter:{id:"starter",name:"はじめての経営",months:12,stores:2,profit:100,research:0},growth:{id:"growth",name:"３店舗チェーン",months:18,stores:3,profit:300,research:2},master:{id:"master",name:"魔界の名店",months:24,stores:4,profit:800,research:3}};
  scenarios.starter.rank=1;scenarios.growth.rank=3;scenarios.master.rank=5;
  const monsterRoles={slime:"安い費用で数をそろえやすい基本の魔物",bat:"目くらまし：多いほど、街の人間に目をつけられにくい",snake:"強い相手に強い：Lv７以上の冒険者には力が1.4倍",zombie:"ねばり強い：多いほど、やられる魔物が減る（最大35%）",skeleton:"チームワーク：16匹以上置くと力が1.25倍",rat:"数で押す：24匹以上置くと力が1.2倍",spider:"あみで待ちぶせ：Lv４以下の冒険者には力が1.3倍",ghost:"すりぬける：ねばり強く（ゾンビの半分）、目くらましもする（コウモリの半分）",gargoyle:"石のからだ：とても強いが、とても高い"};
  const clamp=(n,min,max)=>Math.max(min,Math.min(max,n));
  // The hero is a lone monster who grows into the next Demon Lord: power comes from absorbed souls, rule from followers.
  const ranks=[{name:"はぐれ魔族",power:0,followers:0,bonus:"まだ名もない、ひとりの魔族。"},{name:"ダンジョンの主",power:15,followers:15,bonus:"魔物の守り＋6%"},{name:"魔物の親分",power:60,followers:40,bonus:"魔物の守り＋12%"},{name:"魔将",power:150,followers:80,bonus:"魔物の守り＋18%"},{name:"魔王候補",power:300,followers:130,bonus:"魔物の守り＋24%"},{name:"魔王",power:500,followers:200,bonus:"魔物の守り＋30%。この時代の魔王になった！"}];
  const soulPower={normal:1,silver:3,gold:12,rainbow:100};
  const rumor={cost:15,gain:20};
  // 宣伝部の「街の人の調査」：会社で月1回。聞いて回るうちに、公開中のダンジョンの名前も少し広まる
  const survey={cost:5,gain:5};
  // Souls have no level: each quality is one stock with its own floating exchange rate.
  const soulTypes=[{id:"normal",quality:"普通",base:2.5,swing:0.12},{id:"silver",quality:"銀",base:7,swing:0.18},{id:"gold",quality:"金",base:30,swing:0.25},{id:"rainbow",quality:"虹",base:250,swing:0.35}];
  function hash01(a,b,c){let h=Math.imul(a|0,374761393)^Math.imul(b|0,668265263)^Math.imul(c|0,1274126177);h=Math.imul(h^(h>>>13),1274126177);h^=h>>>16;return(h>>>0)/4294967296;}
  function soulType(id){return soulTypes.find(t=>t.id===id)||null;}
  function soulRate(seed,month,id){const index=soulTypes.findIndex(t=>t.id===id);if(index<0)return 0;const t=soulTypes[index],wave=0.55*Math.sin(month*(0.9+index*0.37)+(seed%997)*0.013+index*1.9)+0.45*(hash01(seed,month,index+1)*2-1);return Math.round(t.base*(1+t.swing*wave)*soulNewsFactor(seed,month,id)*10)/10;}
  // 魂のニュース：SOUL_NEWS_FROM か月目から毎月1つ。どれか1つの品質のねだんが10〜20%動き、次の月は半分、そのあとは消える（種と月で決まり保存しない）
  const SOUL_NEWS_FROM=3;
  const soulNewsTexts={up:["勇者の噂で、{q}の魂が高騰","魔界の祭りで、{q}の魂がよく売れる","錬金術師が買い集めて、{q}の魂が上がった","魔王城の注文で、{q}の魂が品うす"],down:["討伐隊の動きで、{q}の魂が下落","商人がいっせいに売って、{q}の魂がだぶついた","聖なる祭りで、{q}の魂を買う人がへった","うわさがはずれて、{q}の魂が値下がり"]};
  function soulNews(seed,month){if(!Number.isSafeInteger(month)||month<SOUL_NEWS_FROM)return null;const h=k=>hash01(seed,month,100+k);const t=soulTypes[Math.min(soulTypes.length-1,Math.floor(h(1)*soulTypes.length))],up=h(2)<0.5,size=Math.round((0.1+h(3)*0.1)*100)/100,texts=soulNewsTexts[up?"up":"down"];
    return{month,id:t.id,quality:t.quality,up,size,text:texts[Math.min(texts.length-1,Math.floor(h(4)*texts.length))].replace("{q}",t.quality)};}
  function soulNewsFactor(seed,month,id){let f=1;const now=soulNews(seed,month),prev=soulNews(seed,month-1);if(now&&now.id===id)f*=1+(now.up?1:-1)*now.size;if(prev&&prev.id===id)f*=1+(prev.up?1:-1)*prev.size/2;return f;}
  // 魔物の相場（先物のように、月ごとにゆっくり上がり下がりする。種と月と魔物の種類で決まり、保存しない）。
  // 仕入れ値に掛ける倍率で、ふだんは0.7〜1.3（ニュースの月は もっと動く）。MONSTER_MARKET_FROM か月目までは いつも1。id：魔物の種類（"slime" など）
  // count：いま買える魔物の種類の数（研究の「種類研究」）。ニュースは買える種類の中から出る
  const MONSTER_MARKET_FROM=4,MONSTER_NEWS_FROM=5;
  const MARKET_KINDS=["slime","rat","bat","snake","spider","zombie","skeleton","ghost","gargoyle"]; // game.js の MONSTERS と同じ順（audit で確かめる）
  // 魔物のニュース：MONSTER_NEWS_FROM か月目から毎月1つ。買える魔物の1種類のねだんが15〜30%動き、次の月は半分、そのあとは消える。{m} は魔物の名前
  const monsterNewsTexts={up:["人間の街で{m}狩りの大会。{m}が品うすに","長雨で{m}の巣が水びたし。数がへった","魔界の貴族が{m}を買い集めている","{m}のえさが不作で、育つ数が少ない"],down:["{m}が大量発生！　あちこちの洞くつにあふれている","{m}の新しい巣がいくつも見つかった","豊作で{m}のえさがたっぷり。よく育った","となりの国の魔王が{m}を売りに出した"]};
  function monsterNews(seed,month,count){if(!Number.isSafeInteger(month)||month<MONSTER_NEWS_FROM)return null;const n=Math.max(1,Math.min(MARKET_KINDS.length,Math.floor(count)||1)),h=k=>hash01(seed,month,300+k);const id=MARKET_KINDS[Math.min(n-1,Math.floor(h(1)*n))],up=h(2)<0.5,size=Math.round((0.15+h(3)*0.15)*100)/100,texts=monsterNewsTexts[up?"up":"down"];
    return{month,id,up,size,text:texts[Math.min(texts.length-1,Math.floor(h(4)*texts.length))]};}
  function monsterNewsFactor(seed,month,id,count){let f=1;const now=monsterNews(seed,month,count),prev=monsterNews(seed,month-1,count);if(now&&now.id===id)f*=1+(now.up?1:-1)*now.size;if(prev&&prev.id===id)f*=1+(prev.up?1:-1)*prev.size/2;return f;}
  function monsterMarket(seed,month,id,count=MARKET_KINDS.length){if(month<MONSTER_MARKET_FROM)return 1;const i=hashText(id)%997,wave=0.62*Math.sin(month*(0.55+(i%7)*0.09)+(seed%991)*0.017+i*0.9)+0.38*(hash01(seed,month,i+7)*2-1);return Math.round((1+0.3*wave)*monsterNewsFactor(seed,month,id,count)*100)/100;}
  function soulRates(seed,month){return Object.fromEntries(soulTypes.map(t=>[t.id,soulRate(seed,month,t.id)]));}
  function soulChances(level){const n=Math.max(0,level-2),rainbow=Math.min(0.1,0.003*n),gold=Math.min(0.3,0.015*n),silver=Math.min(0.45,0.04*n);return{rainbow,gold,silver,normal:1-rainbow-gold-silver};}
  function rollSoul(level,random){const c=soulChances(level),x=random();return x<c.rainbow?"rainbow":x<c.rainbow+c.gold?"gold":x<c.rainbow+c.gold+c.silver?"silver":"normal";}
  function saleCash(count,rate){return Math.floor(count*rate+1e-9);}
  function soulValue(lots){return Math.round((lots||[]).reduce((sum,lot)=>sum+lot.count*(soulType(lot.id)?.base||0),0));}
  // 魂の在庫は品質ごとに1つずつ、soulTypes の順で持つ
  function emptySouls(){return soulTypes.map(t=>({id:t.id,quality:t.quality,count:0}));}
  function validSouls(lots){
    return Array.isArray(lots)&&lots.length===soulTypes.length&&lots.every((lot,i)=>lot&&Object.keys(lot).length===3&&lot.id===soulTypes[i].id&&lot.quality===soulTypes[i].quality&&Number.isSafeInteger(lot.count)&&lot.count>=0&&lot.count<=1e9);
  }
  const locked=s=>Boolean(s.outcome||s.settlement);
  const person=(s,id)=>s.people.find(p=>p.id===id);
  // ===== 会社の部（製作部・宣伝部・経理部・調査部） =====
  // それぞれ担当の魔族を1人任命する（s.depts：部のid → 社員のid か null）。効き目は担当の種族（得意）とレベルで決まる。担当の月給は毎月の費用
  const DEPTS={craft:{name:"製作部",talk:"workshop"},pr:{name:"宣伝部",talk:"prDept"},finance:{name:"経理部",talk:"financeDept"},intel:{name:"調査部",talk:"intelDept"},monster:{name:"魔物管理部",talk:"monsterDept"}};
  const DEPT_IDS=Object.keys(DEPTS);
  function emptyDepts(){return Object.fromEntries(DEPT_IDS.map(k=>[k,null]));}
  function deptHead(s,dept){const id=s.depts?.[dept];return id?person(s,id)||null:null;}
  function deptWage(s){return DEPT_IDS.reduce((n,k)=>n+(deptHead(s,k)?.wage||0),0)+(s.general||[]).reduce((n,id)=>n+(person(s,id)?.wage||0),0);}
  // 好きな仕事（社員ひとりひとりの「やりたい仕事」）。好きな仕事につくと、部の効き目のLvが＋1（ボスなら強さ＋0.5）
  const LIKE_IDS=["boss",...DEPT_IDS];
  function likeName(id){return id==="boss"?"ボス":DEPTS[id]?.name||"";}
  function likesJob(p,job){return Boolean(p&&p.likes===job);}
  // 宣伝部・経理部・調査部・魔物管理部の、種族ごとの得意（製作部は craftSkills）
  const deptSkills={
    pr:{
      "大スライム":{name:"かわいい噂",hint:"毎月の認知度がよく上がる"},
      "ゴブリン":{name:"にぎやかな噂",hint:"来る冒険者がふえる"},
      "鬼族":{name:"腕だめしの噂",hint:"「噂を流す」の効き目が1.5倍"},
      "死霊族":{name:"こわい噂",hint:"強い冒険者（Lv+1）が来て、いい魂がとれる。来る人は少しへる"},
      "竜族":{name:"伝説の噂",hint:"来る冒険者がふえ、「噂を流す」の効き目も1.5倍"}
    },
    finance:{
      "大スライム":{name:"ていねいな帳簿",hint:"来月の魂のねだんが、Lv1から正確にわかる。維持費が少しへる"},
      "ゴブリン":{name:"節約じょうず",hint:"ダンジョンの維持費がへる"},
      "鬼族":{name:"取り立て上手",hint:"生きて帰った冒険者の落とし物がふえる"},
      "死霊族":{name:"魂の目利き",hint:"魂を高く売れる"},
      "竜族":{name:"宝の番人",hint:"維持費がへり、魂も高く売れる"}
    },
    intel:{
      "大スライム":{name:"のんびり見はり",hint:"人間の警戒が少しずつ下がる"},
      "ゴブリン":{name:"すばしっこい斥候",hint:"人間の警戒が下がる"},
      "鬼族":{name:"にらみをきかせる",hint:"人間の警戒がよく下がる"},
      "死霊族":{name:"影の目",hint:"人間の警戒がとても下がり、予報がLv1から正確"},
      "竜族":{name:"竜の千里眼",hint:"人間の警戒がいちばん下がり、予報がLv1から正確"}
    },
    monster:{
      "大スライム":{name:"なかよし飼育",hint:"魔物がやられにくい"},
      "ゴブリン":{name:"まとめ買い",hint:"魔物の仕入れ値がもっと安い"},
      "鬼族":{name:"きびしい訓練",hint:"魔物が強くなるが、やられやすい"},
      "死霊族":{name:"よみがえりの術",hint:"やられた魔物の補充がよく進む"},
      "竜族":{name:"竜の威光",hint:"魔物が強くなり、補充もよく進む"}
    }
  };
  const NO_DEPT_SKILL={name:"見ならい",hint:"とくに得意はない"};
  function deptSkill(dept,race){return dept==="craft"?craftSkill(race):deptSkills[dept]?.[race]||NO_DEPT_SKILL;}
  // 部の効き目（担当がいないと、効き目なし）。Lv はレベル
  //   pr：auto＝毎月の認知度＋、visitors＝来る人の倍率、level＝来る冒険者のLv＋、rumor＝「噂を流す」の倍率
  //   finance：foresight＝来月の魂のねだん（"exact" 数字・"trend" 上がる下がるだけ）、upkeep・drops・soul＝維持費・落とし物・魂を売るねだんの倍率
  //   intel：threat＝人間の警戒の倍率（毎月）、forecast＝討伐隊の予報（"exact" ％・"rough" 低い/ふつう/高い）、news＝来月の魂のニュースが見える
  //   pr の guard＝広報：倒しすぎて人気が下がるとき、下がり方をへらす割合（GUARD_MAX まで。0にはしない）
  //   finance の books＝担当の魔商簿記（0〜3＝なし・3級・2級・1級）
  //   monster：refill＝やられた魔物を倉庫から自動でうめる割合、buy＝仕入れ値の倍率、power＝魔物の強さの倍率、loss＝やられる魔物の倍率
  //     （すばやさ＝てきぱき補充、ちから＝きびしい：強いがやられやすい、みりょく＝やさしい：やられにくいが、あまやかして仕入れが高い）
  function deptEffect(s,dept){
    const p=deptHead(s,dept),lv=p?Math.max(0,(p.level||0)+(s.research?.dept||0)+statBonus(p,DEPT_STAT[dept])+(likesJob(p,dept)?1:0)):0,race=p?.race;// 担当の能力値（宣伝部はみりょく・経理部はかしこさ・調査部はすばやさ）もLvに足す// 研究「部署の研修」で、どの部の担当も Lv が上がったのと同じ効き目
    if(dept==="pr"){const e={auto:0,visitors:1,level:0,rumor:1,guard:0};if(!p)return e;e.auto=1+Math.ceil(lv/2);e.guard=Math.round(clamp(0.2+0.05*lv,0.2,GUARD_MAX)*100)/100;
      if(race==="大スライム")e.auto+=2;if(race==="ゴブリン"||race==="竜族")e.visitors=1.06+0.01*lv;if(race==="鬼族"||race==="竜族")e.rumor=1.5;if(race==="死霊族"){e.level=1;e.visitors=0.95;}return e;}
    if(dept==="finance"){const e={foresight:null,upkeep:1,drops:1,soul:1,books:0};if(!p)return e;e.foresight=lv>=3||race==="大スライム"?"exact":"trend";
      if(race==="大スライム")e.upkeep=0.98;if(race==="ゴブリン")e.upkeep=0.92-0.01*lv;if(race==="竜族")e.upkeep=0.95-0.01*lv;if(race==="鬼族")e.drops=1.15+0.02*lv;if(race==="死霊族"||race==="竜族")e.soul=1.03+0.01*lv;
      // 魔商簿記：3級から来月のねだんが数字でわかり、級が上がるほど魂を高く売れる（1級は維持費もへる）
      e.books=licenseBooks(p);if(e.books){e.foresight="exact";e.soul=Math.round(e.soul*(1+BOOKS_SALE[e.books])*1000)/1000;if(e.books>=3)e.upkeep=Math.round(e.upkeep*0.95*1000)/1000;}return e;}
    if(dept==="intel"){const e={threat:1,forecast:null,news:false};if(!p)return e;e.forecast=lv>=3||race==="死霊族"||race==="竜族"?"exact":"rough";e.news=true;
      e.threat={"大スライム":0.95,"ゴブリン":0.9-0.01*lv,"鬼族":0.88-0.01*lv,"死霊族":0.82-0.01*lv,"竜族":0.8-0.01*lv}[race]??0.97;return e;}
    if(dept==="monster"){const e={refill:0,buy:1,power:1,loss:1,keeper:false};if(!p)return e;const str=Math.max(0,statBonus(p,"str")),cha=Math.max(0,statBonus(p,"cha"));e.keeper=hasLicense(p,"beastkeeper");
      e.refill=0.3+0.08*lv+(race==="死霊族"||race==="竜族"?0.2:0)+(e.keeper?0.15:0);
      e.buy=0.95-0.02*lv-(race==="ゴブリン"?0.08:0)-(e.keeper?0.05:0)+0.05*cha;
      e.power=1+0.04*str+(race==="鬼族"?0.08:race==="竜族"?0.05:0);
      e.loss=1+0.1*str-0.1*cha-(race==="大スライム"?0.1:0)+(race==="鬼族"?0.1:0);
      const r2=v=>Math.round(v*100)/100;e.refill=r2(clamp(e.refill,0,1));e.buy=r2(clamp(e.buy,0.7,1.15));e.power=r2(clamp(e.power,1,1.3));e.loss=r2(clamp(e.loss,0.6,1.4));return e;}
    return{};
  }
  // 広報で軽くできるのは、倒しすぎで人気が下がる分の半分まで（全部は消せない）
  const GUARD_MAX=0.5;
  function guardedRatingChange(change,guard){return change<0?Math.round(change*(1-clamp(guard||0,0,GUARD_MAX))*1000)/1000:change;}
  // 魔商簿記の級（1＝3級・2＝2級・3＝1級）ごとの、魂を売るねだんの上乗せ
  const BOOKS_SALE=[0,0.03,0.06,0.1];
  // 研究「部署の研修」：部が1つでもできたら、魔貨で最大 DEPT_RESEARCH_MAX 段階まで。どの部の担当も効き目のLvが＋1ずつ
  const DEPT_RESEARCH_MAX=3;
  function deptResearchCost(s){return 60+40*(s.research.dept||0);}
  function researchDept(s){if(locked(s))return{ok:false,message:"今は研究できません。"};if(!DEPT_IDS.some(k=>s.talksSeen.includes(DEPTS[k].talk)))return{ok:false,message:"部ができると、部署の研修ができます。"};
    if(s.research.dept>=DEPT_RESEARCH_MAX)return{ok:false,message:"部署の研修はもう完了しています。"};const cost=deptResearchCost(s);if(s.maka<cost)return{ok:false,message:`部署の研修には${cost}魔貨が必要です。`};
    s.maka-=cost;s.research.dept++;return{ok:true,message:`部署の研修をした。どの部の担当も、Lvが${s.research.dept}上がったのと同じ働きをする。`};}
  // 魔族の能力値（1〜10）。種族ごとの生まれつき＋ひとりひとりの個性（±1）。Lvが3上がるごとに全部＋1（10まで）
  const STATS={str:{name:"ちから",hint:"ボス・サブボスの強さ"},wis:{name:"かしこさ",hint:"経理部・管理官"},cha:{name:"みりょく",hint:"宣伝部"},dex:{name:"きようさ",hint:"製作部"},agi:{name:"すばやさ",hint:"調査部・魔物管理部"}};
  const STAT_IDS=Object.keys(STATS);
  const raceStats={"大スライム":{str:3,wis:3,cha:6,dex:3,agi:4},"ゴブリン":{str:4,wis:3,cha:4,dex:5,agi:6},"鬼族":{str:7,wis:3,cha:4,dex:4,agi:4},"死霊族":{str:3,wis:7,cha:3,dex:5,agi:5},"竜族":{str:7,wis:6,cha:6,dex:5,agi:5}};
  const PLAIN_STATS={str:4,wis:4,cha:4,dex:4,agi:4};
  function rollStats(race,key){const b=raceStats[race]||PLAIN_STATS;return Object.fromEntries(STAT_IDS.map(k=>[k,clamp(b[k]+(key===null?0:hashText(`${key}|${k}`)%3-1),1,10)]));}
  // 今月の採用候補の能力値（種と月で決まる。採用するとそのまま社員の能力値になる）
  function candidateStats(s,index){return candidatePool(s)[index]?.stats||null;}
  // 今月の採用候補（CANDIDATE_COUNT人。種と月で決まり、保存しない）。来てくれるのは魔力で雇える種族だけ
  //   同じ種族でも、能力値・好きな仕事・資格・月給がちがう。わざと迷うように、3つの型をまぜる：
  //   とがった人（ある能力値が＋2。でも好きな仕事はその能力値を使わない）・資格を持つ人（月給と採用費が高い）・ふつうの人（安い）
  const CANDIDATE_COUNT=3;
  const candidateNames={"大スライム":["プルン","モチ","ポテ","ぷにお","ゼリィ","タプン","ムニ"],"ゴブリン":["ギル","ゴブ太","ラッカ","チビ","ズック","ノコ","ピコ"],"鬼族":["ガラン","ゴウキ","アカネ","テツ","オボロ","ライ","ザンバ"],"死霊族":["ネロ","シェイド","モルテ","カゲ","リッチ","ユーレ","ボーン"],"竜族":["ヴァルグ","イグニ","ドラコ","ザフィル","ルビア","ゴルド","シグル"]};
  const JOB_STAT={boss:"str",craft:"dex",pr:"cha",finance:"wis",intel:"agi",monster:"agi"};
  function candidatePool(s){
    const power=s.lord?.power||0,open=candidates.filter(c=>power>=c.power),h=k=>hashText(`cand|${s.seed}|${s.turn}|${k}`);
    const kinds=["ace","licensed","plain"],shift=h("kind")%3,firsts=LICENSE_IDS.filter(id=>!LICENSES[id].needs);
    return Array.from({length:CANDIDATE_COUNT},(_,i)=>{
      // 種族は、魔力で雇える種族から えらぶ
      const base=open[Math.min(open.length-1,Math.floor(open.length*(h(`race${i}`)%1000)/1000))];
      const kind=kinds[(i+shift)%3],stats=rollStats(base.race,`hire|${s.seed}|${s.turn}|${i}`),names=candidateNames[base.race]||["ナナシ"];
      const top=STAT_IDS.reduce((a,k)=>stats[k]>stats[a]?k:a,STAT_IDS[0]);
      let likes,license=null,wage=base.wage,cost=base.cost;
      if(kind==="ace"){const talent=STAT_IDS[h(`talent${i}`)%STAT_IDS.length];stats[talent]=clamp(stats[talent]+2,1,10);const other=LIKE_IDS.filter(j=>JOB_STAT[j]!==talent);likes=other[h(`like${i}`)%other.length];cost=Math.round(base.cost*1.2);}
      else if(kind==="licensed"){license=firsts[h(`lic${i}`)%firsts.length];likes=LIKE_IDS[h(`like${i}`)%LIKE_IDS.length];wage=base.wage+1;cost=Math.round(base.cost*1.5);}
      else{const fit=LIKE_IDS.filter(j=>JOB_STAT[j]===top);likes=fit.length?fit[h(`like${i}`)%fit.length]:"boss";cost=Math.round(base.cost*0.8);}
      return{name:names[h(`name${i}`)%names.length],race:base.race,level:base.level,cost,wage,power:base.power,stats,likes,license,kind};
    });
  }
  function statOf(p,k){return p?.stats?clamp(p.stats[k]+Math.floor(((p.level||1)-1)/3),1,10):5;}
  // 能力値の効き目：5がふつう。7で＋1、9で＋2、3で−1（部の担当のLvに足す）
  function statBonus(p,k){return Math.floor((statOf(p,k)-5)/2);}
  const DEPT_STAT={craft:"dex",pr:"cha",finance:"wis",intel:"agi",monster:"agi"};
  // 資格：試験に受かると持てる。成功率を上げるのではなく、総務部にいる魔族の資格で「できること」がふえる
  // 資格を足すときは、ここに1行足すだけでよい（画面・試験・検証は この表から作る）。書けること：
  //   name＝名前 / stat＝ものをいう能力値（STATS のid） / need＝受かりやすくなる能力値 / fee＝受験料（魔貨）
  //   hint＝総務部にいると何ができるか（画面に出る） / needs＝先に持っていないと受けられない資格のid（なくてよい）
  //   parts＝置けるようになるパーツ（roomParts のid。1つのパーツに資格は1つまで）
  //   forge＝{parts:[しかけ],level:段階}＝製作部で そのしかけを level段目まで きたえられる
  //     （どの資格の forge にも出てこないしかけは、資格なしで FORGE_MAX まで きたえられる）
  //   place＝その資格が働く部署（DEPTS のid。書かなければ総務部） / books＝経理部での魔商簿記の級（1＝3級・2＝2級・3＝1級）
  //   できることの種類をふやすときは、その種類を読む関数（partLicense・forgeLicenseMax のような）を足す
  const LICENSES={
    trapper:{name:"トラップ設置免許",stat:"dex",need:3,fee:20,parts:["trap","pit"],hint:"ワナと落とし穴を置ける"},
    architect:{name:"ダンジョン建築士",stat:"wis",need:4,fee:30,parts:["secret","key","door"],hint:"隠し扉・鍵・鍵の扉を置ける"},
    beastkeeper:{name:"魔物管理者",stat:"str",need:4,fee:25,parts:["tunnel"],hint:"魔物の抜け道を置ける"},
    poisonB:{name:"毒物取扱者 乙種",stat:"wis",need:5,fee:30,needs:"trapper",forge:{parts:["trap","pit"],level:1},hint:"製作部で、ワナと落とし穴を1段目まで きたえられる"},
    poisonA:{name:"毒物取扱者 甲種",stat:"wis",need:7,fee:45,needs:"poisonB",forge:{parts:["trap","pit"],level:2},hint:"製作部で、ワナと落とし穴を2段目まで きたえられる"},
    boki3:{name:"魔商簿記 3級",stat:"wis",need:3,fee:15,place:"finance",books:1,hint:"来月の魂のねだんが数字でわかり、魂が3%高く売れる"},
    boki2:{name:"魔商簿記 2級",stat:"wis",need:5,fee:25,needs:"boki3",place:"finance",books:2,hint:"魂が6%高く売れる（3級のこともできる）"},
    boki1:{name:"魔商簿記 1級",stat:"wis",need:7,fee:40,needs:"boki2",place:"finance",books:3,hint:"魂が10%高く売れ、維持費も5%へる（2級のこともできる）"}
  };
  // 資格は1人1つまで。上の級（needs のつづき）に受かると持ちかえになり、下の級のこともできる
  // 秘書ミルカは魔商簿記1級を持っている（社員ではないので部署には入らない）
  const SECRETARY={name:"ミルカ",license:"boki1"};
  const LICENSE_IDS=Object.keys(LICENSES);
  // 総務部：資格を持つ魔族を GENERAL_SEATS 人まで置ける。ミルカの「しかけ」の案内でできる
  const GENERAL_SEATS=3;
  function generalOpen(s){return Boolean(s.talksSeen?.includes("tricks"));}
  function hasLicense(p,id){if(!p||!Array.isArray(p.licenses))return false;for(const held of p.licenses){let at=held;for(let i=0;at&&i<10;i++){if(at===id)return true;at=LICENSES[at]?.needs;}}return false;}
  // 総務部の資格を全部そろえるのに要る資格（それぞれの資格の いちばん上の級。テスターとテストで使う）
  function generalLicenseTops(){return LICENSE_IDS.filter(id=>!LICENSES[id].place&&!LICENSE_IDS.some(o=>LICENSES[o].needs===id));}
  function licensePlace(id){const place=LICENSES[id]?.place;return place?DEPTS[place].name:"総務部";}
  function licenseBooks(p){let n=0;for(const id of LICENSE_IDS)if(LICENSES[id].books&&hasLicense(p,id))n=Math.max(n,LICENSES[id].books);return n;}
  // その資格の試験を受けられる人か（持っていない・前の級を持っている・ほかの資格を持っていない）
  function examEligible(p,id){const L=LICENSES[id];if(!p||!L||hasLicense(p,id))return false;if(L.needs&&!hasLicense(p,L.needs))return false;return!p.licenses.length||p.licenses[0]===L.needs;}
  function generalMembers(s){return(s.general||[]).map(id=>person(s,id)).filter(Boolean);}
  function generalLicensed(s,id){return generalMembers(s).some(p=>hasLicense(p,id));}
  function partLicense(part){return LICENSE_IDS.find(id=>LICENSES[id].parts?.includes(part))||null;}
  // 製作部で しかけを きたえられる段階。資格の forge に出てくるしかけは、総務部の資格しだい
  function forgeLicensed(part){return LICENSE_IDS.some(id=>LICENSES[id].forge?.parts.includes(part));}
  function forgeLicenseMax(s,part){if(!forgeLicensed(part))return FORGE_MAX;return Math.max(0,...LICENSE_IDS.filter(id=>LICENSES[id].forge?.parts.includes(part)&&generalLicensed(s,id)).map(id=>LICENSES[id].forge.level));}
  // そのしかけを level段目に きたえるのに要る資格（いちばん下のもの）
  function forgeLicenseNeed(part,level){return LICENSE_IDS.filter(id=>LICENSES[id].forge?.parts.includes(part)&&LICENSES[id].forge.level>=level).sort((a,b)=>LICENSES[a].forge.level-LICENSES[b].forge.level)[0]||null;}
  // 資格の表がまちがっていないか（テストで確かめる）
  function licenseProblems(){const out=[];for(const id of LICENSE_IDS){const L=LICENSES[id];if(!L.name||!L.hint)out.push(`${id}：name と hint が要る`);if(!STATS[L.stat])out.push(`${id}：stat が能力値ではない`);if(!Number.isSafeInteger(L.need)||L.need<1||L.need>10)out.push(`${id}：need は1〜10`);if(!Number.isSafeInteger(L.fee)||L.fee<0)out.push(`${id}：fee は0以上`);if(L.needs&&(!LICENSES[L.needs]||L.needs===id))out.push(`${id}：needs の資格がない`);for(const part of L.parts||[]){if(!roomParts[part])out.push(`${id}：パーツ ${part} がない`);else if(partLicense(part)!==id)out.push(`${id}：パーツ ${part} はほかの資格にもある`);}if(L.forge){if(!Array.isArray(L.forge.parts)||!L.forge.parts.length||L.forge.parts.some(part=>!forgeParts[part]))out.push(`${id}：forge.parts はきたえられるしかけ`);if(!Number.isSafeInteger(L.forge.level)||L.forge.level<1||L.forge.level>FORGE_MAX)out.push(`${id}：forge.level は1〜${FORGE_MAX}`);}if(L.place!==undefined&&!DEPTS[L.place])out.push(`${id}：place が部署ではない`);if(L.books!==undefined&&(!Number.isSafeInteger(L.books)||L.books<1||L.books>BOOKS_SALE.length-1||L.place!=="finance"))out.push(`${id}：books は1〜${BOOKS_SALE.length-1}で、place は finance`);if(!L.parts?.length&&!L.forge&&!L.books)out.push(`${id}：できること（parts か forge か books）がない`);if(L.place&&(L.parts||L.forge))out.push(`${id}：parts と forge は総務部の資格だけ`);}for(const id of LICENSE_IDS){const seen=new Set();let at=id;while(LICENSES[at]?.needs){if(seen.has(at)){out.push(`${id}：needs が輪になっている`);break;}seen.add(at);at=LICENSES[at].needs;}}return out;}
  function examChance(p,id){const L=LICENSES[id];if(!p||!L)return 0;return clamp(Math.round((0.6+0.1*(statOf(p,L.stat)-L.need))*100),10,95);}
  function licenseReady(s){return generalOpen(s);}
  function canExam(s,p,id){const L=LICENSES[id];if(!p||!L)return{ok:false,message:"資格をえらんでください。"};if(!licenseReady(s))return{ok:false,message:"総務部ができると、資格の試験を受けられます。"};if(hasLicense(p,id))return{ok:false,message:`${p.name}は${L.name}をもう持っています。`};if(L.needs&&!hasLicense(p,L.needs))return{ok:false,message:`${L.name}は、${LICENSES[L.needs].name}を持っていると受けられます。`};if(!examEligible(p,id))return{ok:false,message:`資格は1人1つまで。${p.name}はもう${LICENSES[p.licenses[0]].name}を持っています。`};if(p.examTurn===s.turn)return{ok:false,message:`${p.name}は今月もう試験を受けました。来月また受けられます。`};if(p.injury)return{ok:false,message:`${p.name}はけがでお休み中です。`};if(s.maka<L.fee)return{ok:false,message:`受験料${L.fee}魔貨が足りません。`};return{ok:true};}
  function takeExam(s,pid,id){if(locked(s))return{ok:false,message:"月末を終えてから試験を受けよう。"};const p=person(s,pid),c=canExam(s,p,id);if(!c.ok)return c;const L=LICENSES[id],chance=examChance(p,id);
    s.maka-=L.fee;p.examTurn=s.turn;const roll=hashText(`exam|${s.seed}|${s.turn}|${p.id}|${id}`)%100;if(roll<chance){p.licenses=[id];return{ok:true,passed:true,message:`${p.name}が${L.name}に合格しました！ ${licensePlace(id)}にいると、${L.hint.replace(/。$/,"")}。`};}
    return{ok:true,passed:false,message:`${p.name}は${L.name}に落ちてしまった……（合格の見こみ${chance}%）。来月また受けられます。`};}
  function makePerson(s,spec){return{id:`person-${s.nextId++}`,name:spec.name,race:spec.race||"魔族",level:spec.level||1,xp:spec.xp||0,injury:spec.injury||0,absence:spec.absence||0,wage:spec.wage||1,stats:spec.stats||rollStats(spec.race,null),licenses:spec.license?[spec.license]:[],examTurn:0,likes:LIKE_IDS.includes(spec.likes)?spec.likes:"boss"};}
  function assignment(s,id){for(const d of s.dungeons)for(const role of ["boss","subBoss","manager"])if(d[role+"Id"]===id)return{dungeon:d,role};if(id&&s.depts)for(const k of DEPT_IDS)if(s.depts[k]===id)return{dungeon:null,role:k};if(id&&s.general?.includes(id))return{dungeon:null,role:"general"};return null;}
  // 新しい会社の、経営ロジックが持つ項目（社員・主人公・魂・チャレンジ）
  function newCompany(s){
    s.people=[];s.people.push(makePerson(s,{name:"ポヨン",race:"大スライム",likes:"boss"}));s.hired={turn:0,taken:[]};
    s.lord={power:0,rank:0,celebrated:0};s.scenarioId="starter";s.scenarioProfitStart=0;
    s.soulLots=emptySouls();s.saleDraft={};s.introSeen=false;s.talksSeen=[];s.unlocks={start:1};s.crafted=[];s.forge=emptyForge();s.depts=emptyDepts();s.general=[];s.remodeled=false;s.surveyMonth=0;
    return s;
  }
  // 保存しない値（ボスの参照・称号）を正本から作り直す。読み込み後と毎回の描画前に呼ぶ
  function derive(s){
    for(const d of s.dungeons)d.bossState=person(s,d.bossId)||{name:"ボス不在",level:1,xp:0,injury:0,absence:0};
    updateRank(s);
  }
  function hireTaken(s,index){return s.hired?.turn===s.turn&&s.hired.taken.includes(index);}
  function hire(s,index){if(locked(s))return{ok:false,message:"月末を終えてから採用しよう。"};const spec=candidatePool(s)[index];if(!spec)return{ok:false,message:"採用候補をえらんでください。"};if(hireTaken(s,index))return{ok:false,message:`${spec.name}はもう入社しました。来月また新しい候補が来ます。`};if((s.lord?.power||0)<spec.power)return{ok:false,message:`${spec.race}は、魔力が${spec.power}になると来てくれます（いま魔力${s.lord?.power||0}）。魂を取り込んで魔力を上げよう。`};if(s.maka<spec.cost)return{ok:false,message:"採用するお金が足りません。"};
    const name=s.people.some(q=>q.name===spec.name)?spec.name+s.nextId:spec.name;const p=makePerson(s,{...spec,name});s.maka-=spec.cost;s.people.push(p);if(s.hired.turn!==s.turn)s.hired={turn:s.turn,taken:[]};s.hired.taken.push(index);return{ok:true,person:p,message:`${p.name}が入社しました。まだ待機中です（好きな仕事：${likeName(p.likes)}）。`};}
  function assign(s,id,dungeonId,role){
    if(locked(s)||!person(s,id))return{ok:false,message:"今は任命できません。"};
    const target=dungeonId?s.dungeons.find(d=>d.id===dungeonId):null,dept=!dungeonId&&DEPT_IDS.includes(role)?role:null,general=!dungeonId&&role==="general";
    if(general&&!generalOpen(s))return{ok:false,message:"総務部はまだありません。"};
    if(general&&!s.general.includes(id)&&s.general.length>=GENERAL_SEATS)return{ok:false,message:`総務部の席は${GENERAL_SEATS}つまでです。だれかを待機にもどそう。`};
    if(general&&s.general.includes(id))return{ok:true,message:"すでに総務部にいます。"};
    if(dungeonId&&(!target||!["boss","subBoss","manager"].includes(role)))return{ok:false,message:"任命先を確認してください。"};
    for(const d of s.dungeons)for(const r of ["boss","subBoss","manager"])if(d[r+"Id"]===id)d[r+"Id"]=null;
    for(const k of DEPT_IDS)if(s.depts[k]===id)s.depts[k]=null;
    s.general=s.general.filter(g=>g!==id);
    if(target)target[role+"Id"]=id;
    if(dept)s.depts[dept]=id;
    if(general)s.general.push(id);
    derive(s);return{ok:true,message:target?`${person(s,id).name}を${target.name}に任命しました。前任者は待機しています。`:dept?`${person(s,id).name}を${DEPTS[dept].name}の担当に任命しました。前の担当は待機しています。`:general?`${person(s,id).name}を総務部に入れました。`:`${person(s,id).name}は待機になりました。`};
  }
  function train(s,id){const p=person(s,id),cost=p?8+p.level*4:0,cap=levelCap(s.lord?.power||0),next=nextLevelCap(s.lord?.power||0);if(p&&p.level>=cap&&cap<10)return{ok:false,message:`いまの魔力ではLv${cap}までしか育てられません。魔力${next.power}でLv${next.level}まで育てられます。`};if(locked(s)||!p||p.level>=10||s.maka<cost)return{ok:false,message:"育成の費用かレベル上限を確認してください。"};s.maka-=cost;p.level++;p.xp=0;return{ok:true,message:`${p.name}がLv${p.level}になりました。`};}
  function salary(s,d){return["boss","subBoss","manager"].reduce((sum,r)=>sum+(person(s,d[r+"Id"])?.wage||0),0);}
  function subBossPower(s,d){const p=person(s,d.subBossId);return p&&!p.injury?Math.max(1,6+p.level*3+(statOf(p,"str")-5)):0;}
  // ボスの強さ（Lv。ちからが7なら＋0.4）
  function bossPower(p){return p?Math.max(1,p.level+(statOf(p,"str")-5)*0.2+(likesJob(p,"boss")?0.5:0)):0;}
  // 管理官の、維持費の倍率（かしこいほど安い）
  function managerUpkeep(s,d){const p=person(s,d.managerId);return p?clamp(0.7-0.02*(statOf(p,"wis")-5),0.55,0.8):1;}
  function monsterEffects(d,level,definitions,powerOf){
    let power=0,total=0,bats=0,zombies=0;const count=Object.values(d.garrison||{}).reduce((a,b)=>a+b,0);
    for(const[key,n]of Object.entries(d.garrison||{})){const id=key.split(":lv")[0];let bonus=id==="snake"&&level>=7?1.4:id==="skeleton"&&count>=16?1.25:id==="rat"&&count>=24?1.2:id==="spider"&&level<=4?1.3:1;power+=powerOf(key)*n*bonus;total+=n;if(id==="bat")bats+=n;if(id==="zombie")zombies+=n;if(id==="ghost"){bats+=n/2;zombies+=n/2;}}
    return{power,lossFactor:1-0.35*zombies/Math.max(1,total),heatFactor:1-0.35*bats/Math.max(1,total)};
  }
  // ダンジョンの大きさ：小20×20・中30×30・大40×40の方眼紙。大きいほど建てる素材が多く、魔物も多く置ける
  const dungeonSizes={1:{name:"小",cells:20,base:92,capacity:32},2:{name:"中",cells:30,base:150,capacity:64},3:{name:"大",cells:40,base:220,capacity:96}};
  // 最初のダンジョンは「穴を掘る」の小だけ（ユーザー指示）。2つ目から、ほかの作り方と大きさをえらべる
  const FIRST_BUILD={kind:"cave",size:1};
  function firstBuild(s){return s.dungeons.length===0;}
  const MAX_SIZE=3;
  // 置ける魔物の数（山地は少しせまい）
  function capacity(d){return Math.floor(dungeonSizes[d.size].capacity*(d.terrain==="mountain"?0.8:1));}
  // ダンジョンの作り方：穴を掘る（洞くつ）・建物を建てる（塔）・地図にある廃墟を使う
  //   洞くつ：いちばん安い（山はとくに安い）。中は暗く、かたい岩（d.rocks）があって思ったとおりには掘れない
  //   塔：いちばん高い。岩がなく自由に作れ、窓とランプで全部明るく、豪華なので見て回る楽しさが大きい（joy×LUXURY_JOY）
  //   廃墟：地図に数か所だけ。構造（掘ったマス）は決まっていて、内装（パーツ）を変えるだけ。広げられず、動かせない。昔からのうわさで認知度が高い
  const dungeonKinds={
    cave:{name:"洞くつ",verb:"穴を掘る",factors:{plains:1,forest:0.8,mountain:0.62,swamp:0.95,coast:0.9},rocks:true,hint:"安い・暗い・岩あり"},
    tower:{name:"塔",verb:"建物を建てる",factors:{plains:1.5,forest:1.7,mountain:2.1,swamp:1.9,coast:1.7},lit:true,luxury:true,hint:"高い・自由・豪華"},
    ruin:{name:"廃墟",verb:"廃墟を使う",factors:{plains:1.1,forest:1.1,mountain:1.1,swamp:1.1,coast:1.1},fixed:true,hint:"形は決まっていて内装だけ変えられる"}
  };
  const LUXURY_JOY=1.4;
  // かたい岩：洞くつを掘ると、ところどころに掘れない岩のかたまりがある（ダンジョンごとに決まる）。
  // おてほんのマスには出ない。広げたときは、ふえた所にだけ岩ができる
  function hashText(text){let h=2166136261;for(const c of String(text)){h^=c.charCodeAt(0);h=Math.imul(h,16777619);}return h>>>0;}
  function makeRocks(d,oldSize=0){
    const n=dungeonSizes[d.size].cells,old=oldSize?dungeonSizes[oldSize].cells:0,loop=defaultRooms(),simple=simpleRooms(),template=loop.map((v,i)=>v||simple[i]),rocks=new Set();
    let v=hashText(`${d.id}|${d.size}`);const random=()=>{v=Math.imul(v^(v>>>15),2246822507)+0x6D2B79F5>>>0;return v/4294967296;};
    const inNew=(x,y)=>x>=0&&y>=0&&x<n&&y<n&&(x>=old||y>=old)&&!template[at(x,y)];
    const blobs=Math.round((n*n-old*old)/60);
    for(let b=0;b<blobs;b++){const cx=Math.floor(random()*n),cy=Math.floor(random()*n),r=1+Math.floor(random()*2);
      for(let y=cy-r;y<=cy+r;y++)for(let x=cx-r;x<=cx+r;x++)if(Math.abs(x-cx)+Math.abs(y-cy)<=r&&inNew(x,y)&&random()<0.85)rocks.add(at(x,y));}
    return[...rocks].sort((a,b)=>a-b);
  }
  function validRocks(d){const{cols,rows}=roomArea(d);return Array.isArray(d.rocks)&&d.rocks.length<=GRID_CELLS&&d.rocks.every((c,i)=>Number.isSafeInteger(c)&&c>=0&&c%GRID_W<cols&&Math.floor(c/GRID_W)<rows&&(i===0||c>d.rocks[i-1])&&d.rooms?.[c]==="")&&(dungeonKinds[d.kind]?.rocks||d.rocks.length===0);}
  const RUIN_AWARENESS=60;
  function constructionCost(terrain,size,kind="cave"){const factors=(dungeonKinds[kind]||dungeonKinds.cave).factors;return Math.round(dungeonSizes[size].base*(factors[terrain]||1));}
  // 広げるときは、廃墟も新しく掘る（洞くつと同じ値段）
  // 廃墟は構造が決まっているので広げられない
  function expansionQuote(d,size,limit){if(d.kind==="ruin"||!Number.isInteger(size)||size<=d.size||size>Math.min(MAX_SIZE,limit))return null;return Math.max(20,constructionCost(d.terrain,size,d.kind)-constructionCost(d.terrain,d.size,d.kind));}
  function expand(s,id,size,limit){const d=s.dungeons.find(d=>d.id===id),cost=d?expansionQuote(d,size,limit):null;if(locked(s)||!d||cost===null||s.material<cost)return{ok:false,message:"研究の上限と必要な素材を確認してください。"};s.material-=cost;d.investedMaterials+=cost;const oldSize=d.size;d.size=size;if(dungeonKinds[d.kind].rocks)d.rocks=[...d.rocks,...makeRocks(d,oldSize)].sort((a,b)=>a-b);return{ok:true,message:`${d.name}を${dungeonSizes[size].name}（${dungeonSizes[size].cells}×${dungeonSizes[size].cells}マス）に広げました。中の形・社員・魔物・宝はそのままです。`};}
  function relocationQuote(d,terrain){if(d.kind==="ruin")return null;return Math.max(10,Math.ceil(constructionCost(d.terrain,d.size,d.kind)*0.15))+Math.max(0,constructionCost(terrain,d.size,d.kind)-constructionCost(d.terrain,d.size,d.kind));}
  function relocate(s,id,location){const d=s.dungeons.find(d=>d.id===id);if(d?.kind==="ruin")return{ok:false,message:"廃墟は動かせません。"};if(locked(s)||!d||!location.reachable||location.blocked||!Number.isFinite(location.x)||!Number.isFinite(location.y)||location.x<0||location.x>2400||location.y<0||location.y>1400||!["plains","forest","mountain","swamp","coast"].includes(location.terrain))return{ok:false,message:"街から道がつながる、他の施設から離れた陸地をえらぼう。"};const cost=relocationQuote(d,location.terrain);if(s.material<cost)return{ok:false,message:`移転には素材${cost}が必要です。`};s.material-=cost;d.x=location.x;d.y=location.y;d.terrain=location.terrain;d.investedMaterials+=cost;d.threat=0;let overflow=Math.max(0,Object.values(d.garrison||{}).reduce((a,b)=>a+b,0)-capacity(d));for(const[key,n]of Object.entries(d.garrison||{})){const returned=Math.min(n,overflow);d.garrison[key]-=returned;s.monsters[key]=(s.monsters[key]||0)+returned;overflow-=returned;}return{ok:true,message:`${d.name}を移転しました。社員・宝を引き継ぎ、入りきらない魔物は手持ちへ戻りました。`};}
  function demolitionQuote(d){return Math.floor((d.investedMaterials||0)/2)+(d.chest?chestCost(d.chest):0);}
  function demolish(s,id,type){const list=type==="mine"?s.mines:s.dungeons,index=list.findIndex(d=>d.id===id);if(locked(s)||index<0)return{ok:false,message:"今は解体できません。"};const d=list[index],refund=demolitionQuote(d);if(type!=="mine")for(const[key,n]of Object.entries(d.garrison||{}))s.monsters[key]=(s.monsters[key]||0)+n;list.splice(index,1);s.material+=refund;return{ok:true,message:`${d.name}を解体。素材${refund}を回収し、社員と魔物は戻りました。`};}
  function followers(s){return s.people.filter(p=>assignment(s,p.id)).length*10+s.dungeons.reduce((n,d)=>n+Object.values(d.garrison||{}).reduce((a,b)=>a+b,0),0);}
  function rankFor(power,count){let r=0;ranks.forEach((rank,i)=>{if(power>=rank.power&&count>=rank.followers)r=i;});return r;}
  // 今月のお題：月ごとに、街で流行っている冒険のしかたが変わり、来る冒険者のタイプの割合が変わる（種と月だけで決まり保存しない。はじめの2か月はふつう）
  const MONTH_THEMES={
    usual:{name:"ふつうの月",hint:"いつもどおりの冒険者が来る",mix:null},
    treasure:{name:"宝さがし祭り",hint:"宝さがしの冒険者が多い。宝箱までの道を見なおそう",mix:{treasure:0.55,fighter:0.18,explorer:0.27}},
    fighter:{name:"腕だめし大会",hint:"腕だめしの冒険者が多い。魔物の巣と見張りが見せ場",mix:{treasure:0.28,fighter:0.45,explorer:0.27}},
    explorer:{name:"探検ブーム",hint:"探検ずきが多い。行き止まりをへらし、見て楽しいマスをふやそう",mix:{treasure:0.28,fighter:0.17,explorer:0.55}}};
  const THEME_ORDER=["usual","treasure","fighter","explorer","usual"];
  function monthTheme(s,turn=s.turn){const id=turn<=2?"usual":THEME_ORDER[hashText(`theme|${s.seed}|${turn}`)%THEME_ORDER.length];return{id,...MONTH_THEMES[id]};}
  // ライバルの魔王候補「ゾルガ」：魔力は月と種だけで決まる（保存しない）。称号が上がるほど、街のそばにねぐら（ダンジョン）がふえる。
  //   ねぐらから range 以内のダンジョンは冒険者を取り合う：先月の満足度がゾルガの評判 mood 以上なら来る人×win、下なら×lose、まだ来ていなければ×fresh
  const RIVAL={name:"ゾルガ",range:330,mood:[52,56,60,64,68,72],win:1.08,lose:0.85,fresh:0.93};
  function rival(s){const t=Math.max(0,(s.turn||1)-1),k=3.4+(hashText(`rival|${s.seed}`)%1000)/1000*0.5,power=Math.round(k*Math.pow(t,1.45));
    let rank=0;ranks.forEach((r,i)=>{if(power>=r.power)rank=i;});
    const cities=[...(s.map?.cities||[])].sort((a,b)=>hashText(`${s.seed}|${a.id}`)-hashText(`${s.seed}|${b.id}`)).slice(0,Math.min(4,1+rank));
    return{name:RIVAL.name,power,rank,rankName:ranks[rank].name,mood:RIVAL.mood[rank],lairs:cities.map(c=>({id:c.id,city:c.name,x:c.x,y:c.y}))};}
  function rivalLair(s,d){return rival(s).lairs.find(l=>Math.hypot(l.x-d.x,l.y-d.y)<RIVAL.range)||null;}
  function rivalFactor(s,d){const r=rival(s);if(!r.lairs.some(l=>Math.hypot(l.x-d.x,l.y-d.y)<RIVAL.range))return 1;if(!d.last?.visitors||!Number.isFinite(d.last.satisfaction))return RIVAL.fresh;return d.last.satisfaction>=r.mood?RIVAL.win:RIVAL.lose;}
  function updateRank(s){s.lord.rank=Math.max(s.lord.rank,rankFor(s.lord.power,followers(s)));return s.lord.rank;}
  function rankPowerFactor(s){return 1+0.06*(s.lord?.rank||0);}
  function absorbSouls(s,id,count){
    const lot=s.soulLots?.find(l=>l.id===id);
    if(s.outcome||!lot||!Number.isSafeInteger(count)||count<1||count>lot.count)return{ok:false,message:"取り込む数をたしかめよう。"};
    lot.count-=count;if(s.saleDraft)s.saleDraft[id]=0;s.lord.power+=soulPower[id]*count;const before=s.lord.rank;updateRank(s);
    return{ok:true,power:soulPower[id]*count,rankUp:s.lord.rank>before,message:`${lot.quality}の魂を${count}個取り込み、魔力が${soulPower[id]*count}上がった。`};
  }
  // 満足度は DungeonSim.mood（冒険者の帰り方）で決まる。ここの倒す割合25〜55%は、成績表の「活かさず殺さず」と赤字のアドバイスに使う
  const sweetZone={low:0.25,high:0.55};
  const curve=[[0,30],[0.25,70],[0.35,100],[0.45,100],[0.55,70],[0.75,25],[0.96,0]];
  // 生きて帰る冒険者は、逃げるときに持ち物を落としていく（魔貨）。帰すことにも得がある
  function escapeDrop(escaped,level){return Math.max(0,Math.floor(escaped||0))*(1+Math.floor(Math.max(0,level||0)/6));}
  function satisfactionCurve(r){if(r>=curve[curve.length-1][0])return 0;for(let i=1;i<curve.length;i++){const[a,va]=curve[i-1],[b,vb]=curve[i];if(r<=b)return va+(vb-va)*(r-a)/(b-a);}return 0;}
  function ratingChange(v){return v>=70?0.15:v>=45?0.05:v>=25?-0.2:-0.5;}
  function awarenessFactor(d){return 0.55+clamp(d.awareness??70,0,100)/100*0.65;}
  function updateAwareness(d,visitors,escaped,sat){const word=escaped?sat/100*Math.min(10,escaped):0;d.awareness=Math.round(clamp((d.awareness??70)+word-(visitors?2:4),0,100));}
  function spreadRumor(s,id,turn){const d=s.dungeons.find(d=>d.id===id);if(locked(s)||!d)return{ok:false,message:"今は噂を流せません。"};if(!s.talksSeen.includes(DEPTS.pr.talk))return{ok:false,message:"宣伝部ができると、噂を流せます。"};if(d.rumorMonth===turn)return{ok:false,message:"今月はもう噂を流しました。"};if(s.maka<rumor.cost)return{ok:false,message:`噂を流すには${rumor.cost}魔貨が必要です。`};if((d.awareness??70)>=100)return{ok:false,message:"もう十分に知られています。"};s.maka-=rumor.cost;d.awareness=Math.min(100,(d.awareness??70)+Math.round(rumor.gain*deptEffect(s,"pr").rumor));d.rumorMonth=turn;return{ok:true,message:`${d.name}の噂を街に流した。認知度が${d.awareness}になった。`};}
  // 街の人の調査（宣伝部）：月1回、調べた月は街の声（来た人の帰り方・タイプごとの好み）が見える
  function surveyTown(s,turn){if(locked(s))return{ok:false,message:"今は調査できません。"};if(!s.talksSeen.includes(DEPTS.pr.talk))return{ok:false,message:"宣伝部ができると、街の人を調査できます。"};if(s.surveyMonth===turn)return{ok:false,message:"今月はもう街の人を調査しました。"};if(s.maka<survey.cost)return{ok:false,message:`調査には${survey.cost}魔貨が必要です。`};
    s.maka-=survey.cost;s.surveyMonth=turn;s.dungeons.filter(d=>d.opened).forEach(d=>{d.awareness=Math.min(100,d.awareness+survey.gain);});return{ok:true,message:"街の人に話を聞いた。ダンジョンの名前も少し広まった。"};}
  // ===== 宝箱の中身 =====
  // 宝箱には中身を混ぜて入れられる。joy：見つけたときの楽しさ、fame：持ち帰られると口コミで広がる自慢の度合い、lure：うわさで冒険者を呼ぶ力。
  // ミミックは宝箱のふりをした魔物。開けた冒険者と戦い、だまされた人はストレスがたまる。冒険者に勝てば残り、負けると減る。
  const chestItems={
    coins:{name:"古びた銀貨",kind:"お金",cost:3,lure:6,joy:2,fame:0,hint:"安い。少しだけうれしい"},
    potion:{name:"回復薬",kind:"アイテム",cost:6,lure:7,joy:4,fame:0,heal:0.5,hint:"飲むと体力が半分回復。もっと冒険を楽しめる"},
    sword:{name:"鉄の剣",kind:"装備",cost:12,lure:10,joy:9,fame:1,hint:"冒険者がよろこぶ装備。持ち帰ると少し自慢される"},
    blade:{name:"欠けた魔剣",kind:"装備",cost:22,lure:16,joy:13,fame:3,hint:"強い冒険者が来る。持ち帰られると口コミで評判が上がる"},
    relic:{name:"妖光の秘宝",kind:"秘宝",cost:40,lure:28,joy:18,fame:6,hint:"大当たり！ とても強い冒険者が来て、持ち帰られると大きな評判になる"},
    mimic:{name:"ミミック",kind:"宝箱の魔物",cost:10,lure:0,joy:0,fame:0,mimic:true,hint:"開けた冒険者におそいかかる。魂がとれるが、だまされるとストレス。入れすぎに注意"}
  };
  const CHEST_IDS=Object.keys(chestItems);
  // 自作の宝（製作部）：形・こめる魂・色を組み合わせて作る。中身のidは "my-形-魂-色" で、idだけで性能が決まる（保存は宝箱の数だけ）
  //   形が性能の土台、こめた魂が強さを掛ける（魂は1個につき1つ使う）。色は見た目と名前だけ
  const craftShapes={
    ring:{name:"指輪",cost:8,lure:8,joy:8,fame:1,hint:"小さくて安い。宝さがしの冒険者がよろこぶ"},
    sword:{name:"剣",cost:14,lure:12,joy:10,fame:2,hint:"冒険者があこがれる武器。強い冒険者を呼ぶ"},
    staff:{name:"杖",cost:16,lure:10,joy:8,fame:2,heal:0.3,hint:"にぎると体力が少しもどる。もっと奥まで冒険してくれる"},
    crown:{name:"冠",cost:24,lure:15,joy:12,fame:5,hint:"持ち帰られると大評判。口コミが広がる"}
  };
  const craftSouls={none:{name:"なし",word:"",power:1},normal:{name:"普通の魂",word:"魂の",power:1.3},silver:{name:"銀の魂",word:"銀魂の",power:1.7},gold:{name:"金の魂",word:"金魂の",power:2.4},rainbow:{name:"虹の魂",word:"虹魂の",power:4}};
  const craftColors={red:{name:"赤い",hex:"#a8473f"},blue:{name:"青い",hex:"#4d6f9c"},black:{name:"黒い",hex:"#3b3446"},white:{name:"白い",hex:"#d8d2c2"},gold:{name:"金色の",hex:"#c9a24a"}};
  const CRAFT_RE=/^my-(ring|sword|staff|crown)-(none|normal|silver|gold|rainbow)-(red|blue|black|white|gold)$/;
  function craftId(shape,soul,color){const id=`my-${shape}-${soul}-${color}`;return CRAFT_RE.test(id)?id:null;}
  const craftMemo=new Map();
  function craftItem(id){
    const m=typeof id==="string"&&CRAFT_RE.exec(id);if(!m)return null;if(craftMemo.has(id))return craftMemo.get(id);
    const[,shape,soul,color]=m,f=craftShapes[shape],p=craftSouls[soul],t=soulType(soul);
    const item=Object.freeze({name:`${craftColors[color].name}${p.word}${f.name}`,kind:"自作の宝",crafted:true,shape,soul,color,
      material:f.cost,cost:f.cost+(t?t.base:0),lure:Math.round(f.lure*p.power),joy:Math.round(f.joy*p.power),fame:Math.round(f.fame*p.power),heal:f.heal||0,
      hint:`${f.hint}${t?`。${p.name}をこめて、ふつうの${f.name}の${p.power}倍の力`:""}`});craftMemo.set(id,item);return item;
  }
  // 宝箱の中身のid → 性能（もとからある宝と自作の宝）
  function itemInfo(id){return Object.hasOwn(chestItems,id)?chestItems[id]:craftItem(id);}
  function chestItemsFor(c){return Object.fromEntries(Object.keys(c||{}).map(k=>[k,itemInfo(k)]));}
  const chestKeys=c=>Object.keys(c||{}).filter(k=>itemInfo(k));
  function emptyChest(){return Object.fromEntries(CHEST_IDS.map(k=>[k,0]));}
  function validChest(c){return Boolean(c)&&typeof c==="object"&&!Array.isArray(c)&&Object.keys(c).length<=CHEST_IDS.length+24&&CHEST_IDS.every(k=>k in c)&&Object.keys(c).every(k=>itemInfo(k)&&Number.isSafeInteger(c[k])&&c[k]>=0&&c[k]<=9999);}
  function chestCount(d){return chestKeys(d.chest).reduce((n,k)=>n+(d.chest[k]||0),0);}
  // ミミックをのぞいた本物の宝の数
  function chestGoods(d){return chestKeys(d.chest).reduce((n,k)=>n+(itemInfo(k).mimic?0:d.chest[k]||0),0);}
  // うわさで冒険者を呼ぶ力：本物の宝の lure の平均（ミミックは数えない）
  function chestLure(d){const goods=chestGoods(d);return goods?chestKeys(d.chest).reduce((n,k)=>n+(itemInfo(k).mimic?0:itemInfo(k).lure*(d.chest[k]||0)),0)/goods:0;}
  function chestCost(taken){return chestKeys(taken).reduce((n,k)=>n+itemInfo(k).cost*(taken[k]||0),0);}
  function chestFame(taken){return chestKeys(taken).reduce((n,k)=>n+itemInfo(k).fame*(taken[k]||0),0);}
  function chestText(c,empty="からっぽ"){const parts=chestKeys(c).filter(k=>c[k]>0).map(k=>`${itemInfo(k).name}${c[k]}`);return parts.length?parts.join("・"):empty;}
  // 宝を作って宝箱に入れる。自作の宝は、こめる魂を1個につき1つ使う
  function fillChest(s,id,item,quantity){
    const d=s.dungeons.find(d=>d.id===id),t=itemInfo(item);
    if(locked(s)||!d)return{ok:false,message:"今は宝を入れられません。"};
    if(!t||!Number.isSafeInteger(quantity)||quantity<1||quantity>999)return{ok:false,message:"宝の種類か数がおかしいです。"};
    if(t.crafted){const can=canCraft(s,t.shape,t.soul);if(!can.ok)return can;}
    const material=t.crafted?t.material:t.cost,lot=t.crafted&&t.soul!=="none"?s.soulLots.find(l=>l.id===t.soul):null;
    if(s.material<material*quantity)return{ok:false,message:"宝の製作素材が足りません。"};
    if(lot&&lot.count<quantity)return{ok:false,message:`${craftSouls[t.soul].name}が足りません（あと${quantity-lot.count}個）。`};
    for(const k of Object.keys(d.chest))if(k!==item&&!d.chest[k]&&!Object.hasOwn(chestItems,k))delete d.chest[k];
    if(!(item in d.chest)&&Object.keys(d.chest).length>=CHEST_IDS.length+24)return{ok:false,message:"宝箱に入れる種類が多すぎます。"};
    if((d.chest[item]||0)+quantity>9999)return{ok:false,message:"宝箱がいっぱいです。"};
    s.material-=material*quantity;if(lot){lot.count-=quantity;if(s.saleDraft)s.saleDraft[lot.id]=0;}d.chest[item]=(d.chest[item]||0)+quantity;
    if(t.crafted&&!s.crafted.includes(item)){s.crafted.unshift(item);s.crafted.length=Math.min(s.crafted.length,8);}
    const head=t.crafted?craftHead(s):null,up=t.crafted&&craftGrow(s,quantity);
    return{ok:true,levelUp:up,message:`${d.name}の宝箱に${t.crafted?`自作の宝「${t.name}」`:t.name}を${quantity}個入れた。${up?`${head.name}の腕が上がった（Lv${head.level}）！`:""}`};
  }
  // 製作部：担当の魔族の種族で作れる形・きたえられるしかけが決まり、レベルでこめられる魂が決まる。s.craftHeadId が担当（社員のid か null）
  const craftSkills={
    "大スライム":{name:"ぷるぷる細工",shapes:["ring"],forge:[],hint:"やわらかい体で、小さな指輪をみがく"},
    "ゴブリン":{name:"器用な手先",shapes:["ring","sword"],forge:["trap"],hint:"指輪と剣を作り、ワナをきたえる"},
    "鬼族":{name:"かじ屋の腕",shapes:["sword","crown"],forge:["trap","pit"],hint:"力強く剣と冠を打ち、ワナと落とし穴をきたえる"},
    "死霊族":{name:"のろいの技",shapes:["ring","staff"],forge:["pit","secret"],hint:"魔力のこもった杖を作り、落とし穴と隠し扉をきたえる"},
    "竜族":{name:"竜の宝物庫",shapes:["ring","sword","staff","crown"],forge:["trap","pit","secret"],hint:"どんな宝も作れて、どのしかけもきたえる"}
  };
  const NO_SKILL={name:"見ならい",shapes:["ring"],forge:[],hint:"小さな指輪なら作れる"};
  // レベルでこめられる魂：Lv1〜2 普通・Lv3〜4 銀・Lv5〜6 金・Lv7〜 虹（魂なしはいつでも）
  const CRAFT_SOUL_LEVELS={none:1,normal:1,silver:3,gold:5,rainbow:7};
  function craftSkill(race){return craftSkills[race]||NO_SKILL;}
  function craftHead(s){return deptHead(s,"craft");}
  // 製作の腕前：Lv＋きようさ
  function craftLevel(s){const p=craftHead(s);return p?Math.max(1,p.level+statBonus(p,"dex")):0;}
  // その形・魂を、いまの担当が作れるか。作れないときは理由
  function canCraft(s,shape,soul){
    const p=craftHead(s);if(!p)return{ok:false,message:"製作部に担当の魔族を任命しよう。"};
    const k=craftSkill(p.race);
    if(!k.shapes.includes(shape)){const who=Object.entries(craftSkills).filter(([,v])=>v.shapes.includes(shape)).map(([r])=>r);return{ok:false,message:`${p.name}（${p.race}）は${craftShapes[shape]?.name||"その形"}を作れません。${who.join("・")}なら作れます。`};}
    const lv=craftLevel(s);if(lv<CRAFT_SOUL_LEVELS[soul])return{ok:false,message:`${craftSouls[soul].name}をこめるには、担当の腕前がLv${CRAFT_SOUL_LEVELS[soul]}になる必要があります（いまLv${lv}。Lvと きようさで上がる）。`};
    return{ok:true};
  }
  function canForge(s,part){const p=craftHead(s);if(!p)return{ok:false,message:"製作部に担当の魔族を任命しよう。"};if(!craftSkill(p.race).forge.includes(part)){const who=Object.entries(craftSkills).filter(([,v])=>v.forge.includes(part)).map(([r])=>r);return{ok:false,message:`${p.name}（${p.race}）は${forgeParts[part].name}をきたえられません。${who.join("・")}ならきたえられます。`};}return{ok:true};}
  // 作った数だけ担当が育つ（ボスと同じく、レベル×12で1つ上がる。魔力のLv上限まで）
  function craftGrow(s,n){const p=craftHead(s);if(!p||p.level>=levelCap(s.lord?.power||0))return false;p.xp+=n;let up=false;while(p.xp>=p.level*12&&p.level<levelCap(s.lord?.power||0)){p.xp-=p.level*12;p.level++;up=true;}return up;}
  // しかけをきたえる（製作部）：会社全体のワナ・落とし穴・隠し扉が強くなる。s.forge は しかけ → 段階（0〜2）
  const FORGE_MAX=2;
  const forgeParts={
    trap:{name:"ワナ",steps:["見ぬかれにくく、きずが深くなる","もっと見ぬかれにくく、もっと深いきず"],hint:"冒険者がかかりやすくなり、倒れる人がふえる"},
    pit:{name:"落とし穴",steps:["見ぬかれにくく、深くなる","もっと見ぬかれにくく、もっと深い"],hint:"落ちた冒険者のけがとストレスがふえる"},
    secret:{name:"隠し扉",steps:["見つけたときのわくわくが大きい","見つけたときのわくわくが、もっと大きい"],hint:"見つけた冒険者が、もっと楽しくなる"}
  };
  const forgeCosts=[{material:20,soul:"normal",souls:3},{material:40,soul:"silver",souls:2}];
  function emptyForge(){return{trap:0,pit:0,secret:0};}
  function validForge(f){return Boolean(f)&&typeof f==="object"&&!Array.isArray(f)&&Object.keys(f).length===3&&Object.keys(forgeParts).every(k=>Number.isSafeInteger(f[k])&&f[k]>=0&&f[k]<=FORGE_MAX);}
  function forgeQuote(s,part){const lv=s.forge?.[part];return forgeParts[part]&&lv<FORGE_MAX?forgeCosts[lv]:null;}
  function forgePart(s,part){
    const cost=forgeQuote(s,part),info=forgeParts[part];
    if(locked(s))return{ok:false,message:"月末を終えてからきたえよう。"};
    if(!info)return{ok:false,message:"きたえるしかけをえらぼう。"};
    if(!partUnlocked(s,part))return{ok:false,message:`${info.name}を置けるようになってから、きたえられます。`};
    const can=canForge(s,part);if(!can.ok)return can;
    if(s.forge[part]<FORGE_MAX&&s.forge[part]>=forgeLicenseMax(s,part)){const need=forgeLicenseNeed(part,s.forge[part]+1);return{ok:false,message:`${info.name}を${s.forge[part]+1}段目にきたえるには、総務部に「${LICENSES[need].name}」を持つ魔族が必要です。`};}
    if(!cost)return{ok:false,message:`${info.name}はもう いちばん強いです。`};
    const lot=s.soulLots.find(l=>l.id===cost.soul);
    if(s.material<cost.material||!lot||lot.count<cost.souls)return{ok:false,message:`素材${cost.material}と${craftSouls[cost.soul].name}${cost.souls}個が必要です。`};
    s.material-=cost.material;lot.count-=cost.souls;if(s.saleDraft)s.saleDraft[lot.id]=0;s.forge[part]++;
    return{ok:true,message:`${info.name}をきたえた（段階${s.forge[part]}）：${info.steps[s.forge[part]-1]}。`};
  }
  // 本物の宝を n 個取り出す（多く入っている物から）。取り出した中身を返す
  function takeFromChest(d,n){const taken=emptyChest();for(let i=0;i<n;i++){const k=chestKeys(d.chest).filter(k=>!itemInfo(k).mimic&&d.chest[k]>0).sort((a,b)=>d.chest[b]-d.chest[a])[0];if(!k)break;d.chest[k]--;taken[k]=(taken[k]||0)+1;}return taken;}

  // ===== ダンジョンの中（方眼紙） =====
  // 方眼紙（最大50×50）に、入口と床（1マス幅は細い通路、2×2に広げた所は部屋）を自分で掘って作る。人の流れ（どこを通り、どこで帰るか）を考えて道を引く。
  // 使える広さはダンジョンの大きさ（小20・中35・大50）。広げると右と下へ増える。新しいダンジョンは真っ黒（何も掘っていない）。入口は使える広さのふちに1つだけ置ける。入口からボスと宝箱（いくつでも）まで道がつながっていないと営業できない。
  const GRID_W=50,GRID_H=50,GRID_CELLS=GRID_W*GRID_H;
  // stress：そのマスを1歩通るごとにたまるストレス（暗いとさらに DARK_STRESS）。room：広い床（部屋）として数える
  //   床（path）は1つのパーツ。2×2に広がった床（roomComfort().easy）が部屋、それ以外は細い通路（通路と部屋はパーツで分けない）
  const roomParts={
    path:{name:"床",cost:0,stress:0.35,paint:true,hint:"掘った床。ドラッグで掘れる。1マス幅は細い通路（せまくてストレスがたまる）、2マス幅以上に広げた所は部屋（歩きやすい）"},
    torch:{name:"たいまつ",cost:2,stress:0.1,room:true,hint:"まわり3マスを明るくする。暗いとストレスがたまる。素材2"},
    lair:{name:"魔物の巣",cost:0,stress:0.2,room:true,hint:"魔物のすみか。魔物は巣にとどまらず、まわり6歩をうろついて、出会った冒険者と戦う（赤くうすい所）。巣が多いと魔物が分かれる（札は巣ごとの数）。4歩以内にほかの巣や見張りがあると仲間を呼んで強くなる（点線でつながる）。強すぎる冒険者からはかくれる"},
    spring:{name:"回復の泉",cost:8,stress:0,room:true,hint:"通った冒険者の体力が半分もどり、ストレスもへる。ボスの部屋の手前（4マス以内）に置くと、形の評価が大きく上がる。素材8"},
    secret:{name:"隠し扉",cost:6,stress:0.35,hint:"見つけるまでは壁に見える通り道。探検ずきがよく見つけ、見つけるとわくわくする。奥に宝をかくそう。素材6"},
    pit:{name:"落とし穴",cost:6,stress:0.35,hint:"はじめてふむと落ちて少しけがをし、入口まで もどされる（もう一度歩くのでストレス）。見ぬかれることもある。素材6"},
    key:{name:"鍵",cost:3,stress:0.06,room:true,hint:"鍵の台。ここを通った冒険者は鍵を手に入れ、鍵の扉を通れる。扉より入口側に置こう。素材3"},
    door:{name:"鍵の扉",cost:4,stress:0.3,hint:"鍵を持っている人だけが通れる。扉の先にボスや宝を置くと、冒険者は鍵をさがして歩き回る。素材4"},
    guard:{name:"見張り",cost:0,stress:0.2,room:true,hint:"魔物がまわり3マスを見回る。近くを歩く冒険者と、ときどき出くわして戦う。弱った冒険者をねらい、宝を持って帰る人を追いかける。帰り道に置くと宝を守れる"},
    bench:{name:"休けい所",cost:3,stress:0,room:true,hint:"ベンチでひと休み。はじめて通るとストレスがへり、体力も少しもどる。長い道のとちゅうに置こう。素材3"},
    decor:{name:"かざり",cost:4,stress:0,room:true,hint:"像や絵のかざり。見るとわくわくし、まわり2マスは落ちつく（ストレスがへる）。素材4"},
    sign:{name:"道しるべ",cost:2,stress:0.2,hint:"分かれ道の案内。冒険者は見えた物しか知らないが、道しるべを見るといちばん近い宝箱の場所が分かる。行き止まりでもイライラしにくい。素材2"},
    tunnel:{name:"魔物の抜け道",cost:2,stress:0,paint:true,monster:true,hint:"魔物だけが通れる細い道（冒険者には壁に見える）。はなれた巣や見張り・ボスの部屋をつなぐと、魔物がすぐ助けに来る。見張りは抜け道を通って見回る。素材2"},
    trap:{name:"ワナ",cost:5,stress:2,hint:"冒険者の体力をけずる。こわいのでストレスもたまる。素材5"},
    boss:{name:"ボス",cost:0,stress:0.3,only:true,room:true,hint:"ボスが待つマス。1つだけ。置き直すと前の場所は床になる"},
    treasure:{name:"宝箱",cost:0,stress:0.1,room:true,hint:"宝箱を置くマス。いくつでも置ける（中身はすべての宝箱で分け合う）。冒険者は宝箱を目ざして進む"},
    entrance:{name:"入口",cost:0,stress:0,only:true,hint:"冒険者が入ってくる所。使える広さのふちに1つだけ。置き直すと前の入口は床になる"}
  };
  // 使えるパーツはだんだんふえる（ミルカとの会話で1段ずつ）。s.unlocks は 段階のid → 開いた月
  //   はじめ：入口・床・宝箱・ボス → 明かり（第1話のあとロウソクをもらう）→ 魔物の巣と見張り → いごこち → しかけ
  //   「けす」（岩にもどす）はいつでも使える。廃墟にはじめからある物は、まだ使えなくてもそのまま働く
  const PART_STEPS=[
    {id:"start",parts:["entrance","path","treasure","boss","lair"]}, // 魔物の巣は最初から（最初のダンジョンでも魔物の居場所を決められる。ユーザー指示）
    {id:"light",parts:["torch"]},
    {id:"monsters",parts:["guard"]},
    {id:"comfort",parts:["spring","bench","decor","sign"]},
    {id:"tricks",parts:["trap","pit","secret","key","door","tunnel"]},
  ];
  // パーツを知っているか（ミルカの案内）。置けるか（partUnlocked）は、資格の要るパーツなら総務部に資格を持つ魔族がいること
  function partKnown(s,part){if(!part)return true;const step=PART_STEPS.find(p=>p.parts.includes(part));return Boolean(step&&s.unlocks[step.id]);}
  function partUnlocked(s,part){if(!partKnown(s,part))return false;const lic=partLicense(part);return!lic||generalLicensed(s,lic);}
  function unlockStep(s,id){if(!PART_STEPS.some(p=>p.id===id)||s.unlocks[id])return false;s.unlocks[id]=s.turn;return true;}
  // 次の段階を開けてよいか：前の段階を開けた月より後で、先月どこかのダンジョンに冒険者が来た
  // 明かりを知る前（ロウソクをもらう前）の洞くつと廃墟は真っ暗：冒険者は1つ目の部屋を見たら帰ってしまう（塔は中が明るい）
  function darkDungeon(s,d){return!partUnlocked(s,"torch")&&d.kind!=="tower";}
  function stepReady(s,prev){return Boolean(s.unlocks[prev])&&s.turn>s.unlocks[prev]&&s.dungeons.some(d=>d.opened&&d.last.visitors>0);}
  function validUnlocks(u){return Boolean(u)&&typeof u==="object"&&!Array.isArray(u)&&u.start===1&&Object.entries(u).every(([k,v])=>PART_STEPS.some(p=>p.id===k)&&Number.isSafeInteger(v)&&v>=1&&v<=10000);}
  // 住みごこち（人が家を快適と感じるもの）：
  //   広い所（2×2に広がった床＝部屋）は歩きやすくストレスが少なく（ROOM_STRESS、明るいとさらに LIT_REST）、ワナを見ぬきやすく戦いでもよけやすい（easy）
  //   2×2に広がっていない たいまつ・宝箱のマスは きゅうくつ・細道のまがり角は落ちつかず、見通しが悪い死角（blind：魔物の不意打ち）
  //   魔物の巣と見張りのまわり2マスは うるさい・泉とかざりのまわり2マスは やすらぐ
  const ROOM_STRESS=0.06,WIDE_REST=0.25,CRAMPED_STRESS=0.15,CORNER_STRESS=0.1,NOISE_STRESS=0.1,WATER_REST=0.2,DECOR_REST=0.1,NEAR_RANGE=2;
  const DARK_STRESS=0.3,LIT_REST=0.15,LIGHT_RANGE=3,NARROW_ENTRANCE_STRESS=6,ENTRANCE_COST=20,NARROW_ENTRANCE_VISITORS=0.9;
  function roomArea(d){const n=dungeonSizes[d.size]?.cells||GRID_W;return{cols:n,rows:n};}
  const at=(x,y)=>y*GRID_W+x;
  // 新しいダンジョンは真っ黒な方眼紙（何も掘っていない）から始める
  function emptyRooms(){return Array(GRID_CELLS).fill("");}
  // おてほん（小20×20に入る）：入口→通路→魔物の巣と宝箱の部屋→上と下の2本の通路（バイパス）→ボスの部屋。下の通路のわきに宝箱の小部屋
  function defaultRooms(){const g=emptyRooms(),fill=(x0,y0,x1,y1,v)=>{for(let y=y0;y<=y1;y++)for(let x=x0;x<=x1;x++)g[at(x,y)]=v;};
    g[at(0,9)]="entrance";fill(1,9,3,9,"path");fill(4,8,7,11,"path");g[at(5,8)]="torch";g[at(6,10)]="lair";g[at(4,11)]="treasure";
    fill(6,5,6,7,"path");fill(6,5,13,5,"path");fill(13,5,13,7,"path");fill(5,12,5,13,"path");fill(5,13,13,13,"path");fill(13,11,13,13,"path");
    fill(12,8,14,10,"path");g[at(12,8)]="torch";g[at(14,9)]="boss";fill(10,14,10,14,"path");fill(9,15,11,17,"path");g[at(10,15)]="torch";g[at(11,17)]="treasure";return g;}
  // はじめての一本道（Lv1の初心者むけ）：入口→通路→魔物の巣と宝箱の部屋→通路→ボスの部屋。部屋は2つだけ
  function simpleRooms(){const g=emptyRooms(),fill=(x0,y0,x1,y1,v)=>{for(let y=y0;y<=y1;y++)for(let x=x0;x<=x1;x++)g[at(x,y)]=v;};
    g[at(0,9)]="entrance";fill(1,9,4,9,"path");fill(5,8,7,10,"path");g[at(6,8)]="torch";g[at(5,10)]="lair";g[at(7,10)]="treasure";
    fill(8,9,11,9,"path");fill(12,8,14,10,"path");g[at(12,8)]="torch";g[at(14,9)]="boss";return g;}
  // 廃墟の中：昔のダンジョンの形が残っている（おてほんに、くずれた行き止まりの通路と小部屋がつく）
  function ruinRooms(){const g=defaultRooms(),fill=(x0,y0,x1,y1,v)=>{for(let y=y0;y<=y1;y++)for(let x=x0;x<=x1;x++)g[at(x,y)]=v;};
    fill(1,2,1,8,"path");fill(1,2,4,2,"path");fill(16,4,18,6,"path");fill(14,5,15,5,"path");fill(14,13,16,13,"path");fill(16,14,16,16,"path");
    // わきの小部屋は宝箱（見つけてうれしい場所）。巣は1つだけ（2つにすると魔物が半分ずつに分かれて弱くなる）。
    // 行き止まりの奥には かざり（探検ずきが がっかりしない）、長い通路には たいまつ（暗くて細い道のストレスをへらす）
    g[at(17,5)]="treasure";g[at(4,2)]="decor";g[at(16,16)]="decor";for(const [x,y] of [[1,5],[10,5],[10,13]])g[at(x,y)]="torch";return g;}
  function layoutCost(g){return g.reduce((n,v)=>n+(v?roomParts[v].cost:0),0);}
  function roomsOf(d){return d.rooms;}
  // 使える広さの外は掘れない（保存データも外に何もないこと）
  function insideArea(d){const{cols,rows}=roomArea(d);return d.rooms.every((v,i)=>!v||i%GRID_W<cols&&Math.floor(i/GRID_W)<rows);}
  // 持ち場（魔物の巣・見張り）ごとの魔物の数 {マス:数}。魔物は入口から行ける（抜け道も通る）持ち場に同じだけ分かれる（あまりはマスの順に前から1匹ずつ）
  function postMonsters(d){
    const g=roomsOf(d),{cols,rows}=roomArea(d),open=i=>i>=0&&i<GRID_CELLS&&i%GRID_W<cols&&Math.floor(i/GRID_W)<rows&&g[i]!=="",start=entranceOf(g),out={};
    if(start<0||!open(start))return out;
    const seen=new Uint8Array(GRID_CELLS),q=[start];seen[start]=1;for(let k=0;k<q.length;k++)for(const n of gridNear(q[k],open))if(!seen[n]){seen[n]=1;q.push(n);}
    const posts=[];for(let i=0;i<GRID_CELLS;i++)if(seen[i]&&(g[i]==="lair"||g[i]==="guard"))posts.push(i);
    const total=Object.values(d.garrison||{}).reduce((a,b)=>a+b,0),n=posts.length;
    posts.forEach((c,i)=>{out[c]=Math.floor(total/n)+(i<total%n?1:0);});return out;
  }
  // 冒険者が歩けるマス（魔物の抜け道は冒険者には壁）
  function walkable(v){return v!==""&&v!=="tunnel";}
  function entranceOf(g){return g.indexOf("entrance");}
  function onEdge(i,cols,rows){const x=i%GRID_W,y=Math.floor(i/GRID_W);return x<cols&&y<rows&&(x===0||y===0||x===cols-1||y===rows-1);}
  function validRooms(g){
    if(!Array.isArray(g)||g.length!==GRID_CELLS||!g.every(v=>v===""||Boolean(roomParts[v])))return false;
    return g.filter(v=>v==="entrance").length<=1&&g.filter(v=>v==="boss").length<=1;
  }
  function gridNear(i,open){const x=i%GRID_W,list=[];if(x>0)list.push(i-1);if(x<GRID_W-1)list.push(i+1);if(i>=GRID_W)list.push(i-GRID_W);if(i<GRID_CELLS-GRID_W)list.push(i+GRID_W);return list.filter(open);}
  // 入口からの道のり（マス数）とつながりを調べる
  function roomStats(d){
    const g=roomsOf(d),{cols,rows}=roomArea(d),open=i=>{const x=i%GRID_W,y=Math.floor(i/GRID_W);return x<cols&&y<rows&&walkable(g[i]);};
    const entrance=entranceOf(g),inArea=entrance>=0&&open(entrance);
    const dist=Array(g.length).fill(-1),queue=inArea?[entrance]:[];if(inArea)dist[entrance]=0;
    for(let k=0;k<queue.length;k++)for(const n of gridNear(queue[k],open))if(dist[n]<0){dist[n]=dist[queue[k]]+1;queue.push(n);}
    const reach=queue,count=kind=>reach.filter(i=>g[i]===kind).length,find=kind=>g.findIndex((v,i)=>v===kind&&open(i));
    const boss=find("boss"),bossDist=boss>=0?dist[boss]:-1,chestCells=reach.filter(i=>g[i]==="treasure"),anyChest=g.some((v,i)=>v==="treasure"&&open(i));
    const treasure=chestCells.length?chestCells.reduce((a,b)=>dist[b]<dist[a]?b:a):-1,treasureDist=treasure>=0?dist[treasure]:-1;
    const comfort=roomComfort(d),isRoom=i=>Boolean(roomParts[g[i]].room)||comfort.easy[i]&&g[i]==="path";
    const lairs=count("lair"),traps=count("trap"),branches=reach.filter(i=>g[i]==="path"&&!comfort.easy[i]&&gridNear(i,open).length>=3).length;
    // 部屋の数：となりあう広い所（2×2に広がった床と、置き物のマス）のかたまり
    const seen=new Set();let roomsCount=0;for(const i of reach){if(seen.has(i)||!isRoom(i))continue;roomsCount++;const q=[i];seen.add(i);for(let k=0;k<q.length;k++)for(const n of gridNear(q[k],open))if(!seen.has(n)&&isRoom(n)){seen.add(n);q.push(n);}}
    // 鍵の扉があるなら、扉を通らずに行ける所に鍵がいる
    const doors=count("door"),keys=count("key");let keyOk=true;
    if(doors&&inArea){const seenK=new Set([entrance]),qk=[entrance];for(let k=0;k<qk.length;k++)for(const n of gridNear(qk[k],open))if(!seenK.has(n)&&g[n]!=="door"){seenK.add(n);qk.push(n);}keyOk=[...seenK].some(i=>g[i]==="key");}
    const problem=!inArea?"入口を置こう（使える広さのふち）":boss<0?"ボスを置こう":!anyChest?"宝箱を置こう":bossDist<0?"入口からボスまで道をつなげよう":treasureDist<0?"入口から宝箱まで道をつなげよう":!keyOk?"鍵の扉より入口側に、鍵を置こう":"";
    const walk=reach.filter(i=>i!==entrance);
    const dark=walk.filter(i=>!comfort.lit[i]).length,narrow=walk.filter(i=>g[i]==="path"&&!comfort.easy[i]).length;
    const stressPerStep=walk.length?Math.round(walk.reduce((n,i)=>n+comfort.stress[i],0)/walk.length*10)/10:0;
    return{ok:!problem,problem,cols,rows,entrance,boss,treasure,chests:chestCells.length,bossDist,treasureDist,lairs,traps,guards:count("guard"),secrets:count("secret"),pits:count("pit"),tunnels:g.filter(v=>v==="tunnel").length,benches:count("bench"),decors:count("decor"),signs:count("sign"),doors,keys,branches,rooms:roomsCount,cells:reach.length,dark,narrow,stressPerStep,entranceWide:Boolean(d.entranceWide)};
  }
  // マスごとのストレスと明るさ。入口とたいまつのまわり3マスが明るい。明るい部屋では一息つける
  function roomComfort(d){
    const g=roomsOf(d),{cols,rows}=roomArea(d),inside=i=>i%GRID_W<cols&&Math.floor(i/GRID_W)<rows;
    const lit=Array(GRID_CELLS).fill(false),light=i=>{const x0=i%GRID_W,y0=Math.floor(i/GRID_W);for(let y=y0-LIGHT_RANGE;y<=y0+LIGHT_RANGE;y++)for(let x=x0-LIGHT_RANGE;x<=x0+LIGHT_RANGE;x++)if(x>=0&&y>=0&&x<cols&&y<rows&&Math.abs(x-x0)+Math.abs(y-y0)<=LIGHT_RANGE)lit[at(x,y)]=true;};
    if(dungeonKinds[d.kind]?.lit)lit.fill(true);else g.forEach((v,i)=>{if((v==="torch"||v==="entrance")&&inside(i))light(i);});
    const open=i=>i>=0&&i<GRID_CELLS&&inside(i)&&walkable(g[i]);
    // 2×2 に広がった床（広い通路・ひろびろした部屋）
    const block=new Uint8Array(GRID_CELLS);
    for(let y=0;y+1<rows;y++)for(let x=0;x+1<cols;x++){const i=at(x,y);if(open(i)&&open(i+1)&&open(i+GRID_W)&&open(i+GRID_W+1))block[i]=block[i+1]=block[i+GRID_W]=block[i+GRID_W+1]=1;}
    // まわり NEAR_RANGE マス（かべごしでも聞こえる・見える）
    const around=parts=>{const m=new Uint8Array(GRID_CELLS);g.forEach((v,i)=>{if(!parts.includes(v)||!inside(i))return;const x0=i%GRID_W,y0=Math.floor(i/GRID_W);for(let y=y0-NEAR_RANGE;y<=y0+NEAR_RANGE;y++)for(let x=x0-NEAR_RANGE;x<=x0+NEAR_RANGE;x++)if(x>=0&&y>=0&&x<cols&&y<rows&&Math.abs(x-x0)+Math.abs(y-y0)<=NEAR_RANGE)m[at(x,y)]=1;});return m;};
    const noisy=around(["lair","guard"]),water=around(["spring"]),decor=around(["decor"]);
    const thin=v=>!roomParts[v].room&&v!=="entrance";
    const corner=i=>{const x=i%GRID_W,l=x>0&&open(i-1),r=x+1<cols&&open(i+1),u=open(i-GRID_W),dn=open(i+GRID_W);return (l||r)&&(u||dn)&&[l,r,u,dn].filter(Boolean).length===2;};
    const easy=Array(GRID_CELLS).fill(false),blind=Array(GRID_CELLS).fill(false),factors={wide:0,thin:0,cramped:0,corners:0,noisy:0,calm:0};
    const stress=g.map((v,i)=>{
      if(!inside(i)||!walkable(v))return null;
      if(v==="entrance")return 0;
      // 2×2に広がった床は部屋（歩きやすい広い所）。1マス幅の床は細い通路
      const wideFloor=v==="path"&&block[i];
      let s=(wideFloor?ROOM_STRESS:roomParts[v].stress)+(lit[i]?(roomParts[v].room||wideFloor?-LIT_REST:0):DARK_STRESS);
      if(thin(v)){factors.thin++;if(block[i]){if(!wideFloor)s-=WIDE_REST;easy[i]=true;factors.wide++;}else if(corner(i)){s+=CORNER_STRESS;factors.corners++;blind[i]=true;}}
      else if(!block[i]&&["torch","treasure"].includes(v)){s+=CRAMPED_STRESS;factors.cramped++;}
      if(noisy[i]&&v!=="lair"&&v!=="guard"){s+=NOISE_STRESS;factors.noisy++;}
      if(water[i]&&v!=="spring"||decor[i]&&v!=="decor"){s-=(water[i]?WATER_REST:0)+(decor[i]?DECOR_REST:0);factors.calm++;}
      return Math.round(s*100)/100;
    });
    return{stress,lit,easy,blind,factors,entranceStress:d.entranceWide?0:NARROW_ENTRANCE_STRESS,visitorFactor:d.entranceWide?1:NARROW_ENTRANCE_VISITORS,joyFactor:dungeonKinds[d.kind]?.luxury?LUXURY_JOY:1};
  }
  // むずかしさ（0〜100点）：せまい道・死角・暗さ・ワナ・魔物の多さ。むずかしいダンジョンには強い冒険者（Lv+1・+2）が来て、
  //   いい魂（銀・金・虹）がとれやすい。そのかわり、こわがって来る人は少しへる（1段ごとに×0.93）
  // せまい道：歩けるマスのうち1マス幅の細い床の割合。NARROW_FULL（半分）で満点
  const DANGER_STEPS=[55,75],DANGER_VISITORS=0.07,NARROW_FULL=0.5;
  function roomDanger(d){
    const st=roomStats(d),f=roomComfort(d).factors;
    const parts=[
      {id:"narrow",label:"せまい道",max:25,points:st.cells>1?Math.round(Math.min(1,st.narrow/(st.cells-1)/NARROW_FULL)*25):0},
      {id:"blind",label:"死角（まがり角）",max:20,points:Math.min(20,f.corners*2)},
      {id:"dark",label:"暗さ",max:20,points:st.cells?Math.round(st.dark/st.cells*20):0},
      {id:"traps",label:"ワナ・落とし穴",max:20,points:Math.min(20,(st.traps+st.pits)*4)},
      {id:"monsters",label:"魔物の巣・見張り",max:15,points:Math.min(15,(st.lairs+st.guards)*3)},
    ];
    const score=parts.reduce((n,p)=>n+p.points,0),levelBonus=DANGER_STEPS.filter(v=>score>=v).length;
    const label=score>=DANGER_STEPS[1]?"とてもむずかしい":score>=DANGER_STEPS[0]?"むずかしい":score>=35?"ふつう":"やさしい";
    return{score,parts,levelBonus,label,visitorFactor:Math.round((1-DANGER_VISITORS*levelBonus)*100)/100};
  }
  // 店の役割：むずかしさで決まる。やさしい店（人数と口コミ）と狩り場（強い冒険者・いい魂）を両方もつと、
  //   やさしい店で腕を上げた冒険者が狩り場をめざす：満足度70以上のやさしい店があれば、公開中の狩り場の認知度が毎月＋ROLE_SYNERGY
  const ROLE_SYNERGY=3;
  const STORE_ROLES={easy:{name:"やさしい店",hint:"人数と口コミでかせぐ"},usual:{name:"ふつうの店",hint:"人数と魂のバランス"},hunt:{name:"狩り場",hint:"強い冒険者と、いい魂をねらう"}};
  function storeRole(d){const sc=roomDanger(d).score,id=sc>=DANGER_STEPS[0]?"hunt":sc<35?"easy":"usual";return{id,...STORE_ROLES[id]};}
  function roleSynergy(s){const open=s.dungeons.filter(d=>d.opened&&d.integrity>0);const easy=open.some(d=>storeRole(d).id==="easy"&&d.last?.visitors>0&&(d.last.satisfaction??0)>=70);return easy?open.filter(d=>storeRole(d).id==="hunt").map(d=>d.id):[];}
  // ボス前の回復ポイント：ボスまで SPRING_NEAR マス以内で、入口から見てボスより手前にある回復の泉
  const SPRING_NEAR=4;
  function bossCare(d){
    const g=roomsOf(d),{cols,rows}=roomArea(d),open=i=>i>=0&&i<GRID_CELLS&&i%GRID_W<cols&&Math.floor(i/GRID_W)<rows&&walkable(g[i]);
    const from=start=>{const dist=new Int32Array(GRID_CELLS).fill(-1);if(start<0||!open(start))return dist;const q=[start];dist[start]=0;for(let k=0;k<q.length;k++)for(const n of gridNear(q[k],open))if(dist[n]<0){dist[n]=dist[q[k]]+1;q.push(n);}return dist;};
    const boss=g.indexOf("boss"),fromEntrance=from(entranceOf(g)),fromBoss=from(boss);
    if(boss<0||fromEntrance[boss]<0)return{ok:false,spring:-1,dist:-1};
    const springs=g.map((v,i)=>v==="spring"&&fromEntrance[i]>=0&&fromEntrance[i]<fromEntrance[boss]&&fromBoss[i]>0&&fromBoss[i]<=SPRING_NEAR?i:-1).filter(i=>i>=0);
    const best=springs.length?springs.reduce((a,b)=>fromBoss[b]<fromBoss[a]?b:a):-1;
    return{ok:best>=0,spring:best,dist:best>=0?fromBoss[best]:-1};
  }
  // ダンジョンの形の評価（0〜100点・星1〜5）。来る冒険者の数にかかる（0.8〜1.2倍）
  //   バイパス（ぐるっと回れる道）20・宝箱の数15・明るさ20・細い道と広い所のつりあい25（長すぎる細い道、広すぎる部屋は減点）・ボス前の回復20
  const RATING_TARGET={1:{loops:2,chests:3,corridor:12},2:{loops:3,chests:5,corridor:16},3:{loops:4,chests:6,corridor:20}},BIG_ROOM=64;
  function roomRating(d){
    const stats=roomStats(d),g=roomsOf(d),t=RATING_TARGET[d.size]||RATING_TARGET[3];
    if(!stats.ok)return{score:0,stars:0,parts:[],tips:[stats.problem],loops:0,chests:stats.chests,visitorFactor:1};
    const{cols,rows}=roomArea(d),open=i=>i>=0&&i<GRID_CELLS&&i%GRID_W<cols&&Math.floor(i/GRID_W)<rows&&walkable(g[i]);
    const reach=[],seen=new Uint8Array(GRID_CELLS),q=[stats.entrance];seen[stats.entrance]=1;
    for(let k=0;k<q.length;k++){reach.push(q[k]);for(const n of gridNear(q[k],open))if(!seen[n]){seen[n]=1;q.push(n);}}
    // ひとまとまりの床：となりあう部屋のマス、2×2以上に広がった所は1つにまとめて数える
    const parent=new Int32Array(GRID_CELLS).map((_,i)=>i),findSet=i=>{while(parent[i]!==i){parent[i]=parent[parent[i]];i=parent[i];}return i;},join=(a,b)=>{a=findSet(a);b=findSet(b);if(a!==b)parent[a]=b;};
    const easy=roomComfort(d).easy,isRoom=i=>Boolean(roomParts[g[i]].room)||easy[i]&&g[i]==="path";
    for(const i of reach){const x=i%GRID_W;
      if(x+1<cols&&seen[i+1]&&isRoom(i)&&isRoom(i+1))join(i,i+1);
      if(seen[i+GRID_W]&&isRoom(i)&&isRoom(i+GRID_W))join(i,i+GRID_W);
      if(x+1<cols&&seen[i+1]&&seen[i+GRID_W]&&seen[i+GRID_W+1]){join(i,i+1);join(i,i+GRID_W);join(i,i+GRID_W+1);}}
    const nodes=new Set(reach.map(findSet)),edges=new Set();
    for(const i of reach)for(const n of [i+1,i+GRID_W])if(seen[n]&&(n!==i+1||i%GRID_W+1<cols)){const a=findSet(i),b=findSet(n);if(a!==b)edges.add(a<b?`${a}-${b}`:`${b}-${a}`);}
    const loops=Math.max(0,edges.size-nodes.size+1);
    // 部屋の大きさと通路の長さ（となりあう細いマスのかたまり）
    const sizeOf=new Map();for(const i of reach){const r=findSet(i);sizeOf.set(r,(sizeOf.get(r)||0)+1);}
    const biggest=Math.max(0,...reach.filter(isRoom).map(i=>sizeOf.get(findSet(i))));
    const narrowCells=reach.filter(i=>!isRoom(i)&&g[i]!=="entrance"&&sizeOf.get(findSet(i))===1);
    const narrowSet=new Set(narrowCells),done=new Set();let longest=0;for(const i of narrowCells){if(done.has(i))continue;let n=0;const st=[i];done.add(i);while(st.length){const c=st.pop();n++;for(const m of gridNear(c,open))if(!done.has(m)&&narrowSet.has(m)){done.add(m);st.push(m);}}longest=Math.max(longest,n);}
    const walk=reach.filter(i=>i!==stats.entrance),roomShare=walk.length?walk.filter(isRoom).length/walk.length:0,litShare=walk.length?walk.length-stats.dark:0;
    const lit=walk.length?litShare/walk.length:0,clamp01=v=>Math.max(0,Math.min(1,v));
    const shareScore=roomShare<0.3?roomShare/0.3:roomShare>0.75?clamp01((1-roomShare)/0.25):1;
    const care=bossCare(d);
    const parts=[
      {key:"loops",label:"バイパス",points:Math.round(20*clamp01(loops/t.loops)),max:20,detail:`ぐるっと回れる道 ${loops}本（${t.loops}本で満点）`},
      {key:"chests",label:"宝箱",points:Math.round(15*clamp01(stats.chests/t.chests)),max:15,detail:`宝箱 ${stats.chests}個（${t.chests}個で満点）`},
      {key:"light",label:"明るさ",points:Math.round(20*lit),max:20,detail:`明るいマス ${Math.round(lit*100)}%`},
      {key:"balance",label:"細い道と広い所",points:Math.round((10*shareScore+10*clamp01(1-(longest-t.corridor)/t.corridor)+10*clamp01(1-(biggest-BIG_ROOM)/BIG_ROOM))*25/30),max:25,detail:`広い所 ${Math.round(roomShare*100)}%・いちばん長い細い道 ${longest}マス・いちばん広い部屋 ${biggest}マス`},
      {key:"care",label:"ボス前の回復",points:care.ok?20:0,max:20,detail:care.ok?`ボスの${care.dist}マス手前に回復の泉がある`:`ボスの手前${SPRING_NEAR}マス以内に回復の泉がない`}];
    const score=parts.reduce((n,p)=>n+p.points,0),stars=score>=90?5:score>=75?4:score>=55?3:score>=35?2:1;
    const tips=[];
    if(!care.ok)tips.push("ボスの部屋の手前に回復の泉を置くと、評価が大きく上がる");
    if(loops<t.loops)tips.push(loops?"バイパス（ぐるっと回れる道）をもう少しふやそう":"ぐるっと回れる道（バイパス）を作ると評価アップ");
    if(stats.chests<t.chests)tips.push("宝箱をふやすと評価アップ");
    if(lit<0.7)tips.push("たいまつで明るくしよう");
    if(roomShare<0.3)tips.push("細い道ばかり。床を2マス幅に広げて部屋を作ろう");
    if(roomShare>0.75)tips.push("広い所ばかり。1マス幅の細い道でつなごう");
    if(longest>t.corridor)tips.push(`長すぎる細い道がある（${longest}マス）。とちゅうを2マス幅に広げて部屋を作ろう`);
    if(biggest>BIG_ROOM)tips.push(`広すぎる部屋がある（${biggest}マス）。分けよう`);
    return{score,stars,parts,tips,care,loops,chests:stats.chests,longest,biggest,lit,roomShare,visitorFactor:Math.round((0.8+0.4*score/100)*100)/100};
  }
  function widenEntrance(s,id){
    const d=s.dungeons.find(d=>d.id===id);
    if(locked(s)||!d)return{ok:false,message:"今は入口を広げられません。"};
    if(d.entranceWide)return{ok:false,message:"入口はもう広くなっています。"};
    if(s.material<ENTRANCE_COST)return{ok:false,message:`入口を広げるには素材${ENTRANCE_COST}が必要です。`};
    s.material-=ENTRANCE_COST;d.entranceWide=true;
    return{ok:true,message:`${d.name}の入口を広げた。入りやすくなり、来る人が少し増えます。`};
  }
  // 全部うめて、真っ黒な方眼紙にもどす（使った素材はもどらない）
  function resetRooms(s,id){const d=s.dungeons.find(d=>d.id===id);if(locked(s)||!d)return{ok:false,message:"今はダンジョンの中を変えられません。"};if(d.kind==="ruin")return{ok:false,message:"廃墟の形は変えられません。"};d.rooms=emptyRooms();return{ok:true,message:`${d.name}の中を真っ黒な方眼紙にもどした。`};}
  // おてほんの形にする（部屋とたいまつの素材がかかる。前の形の素材はもどらない）
  //   simple＝はじめての一本道（部屋2つ・宝箱1つ）、loop＝バイパスつき（部屋3つ・宝箱2つ）
  const TEMPLATE_COST=layoutCost(defaultRooms()),SIMPLE_TEMPLATE_COST=layoutCost(simpleRooms());
  const templates={simple:{name:"一本道のおてほん",rooms:simpleRooms,cost:SIMPLE_TEMPLATE_COST},loop:{name:"バイパスつきおてほん",rooms:defaultRooms,cost:TEMPLATE_COST}};
  function templateRooms(s,id,which="loop"){const d=s.dungeons.find(d=>d.id===id),t=templates[which];if(locked(s)||!d||!t)return{ok:false,message:"今はダンジョンの中を変えられません。"};if(d.kind==="ruin")return{ok:false,message:"廃墟の形は変えられません。"};
    if(s.material<t.cost)return{ok:false,message:`${t.name}には素材${t.cost}が必要です。`};
    markRemodel(s);s.material-=t.cost;d.rooms=t.rooms().map(v=>v&&!partUnlocked(s,v)?"path":v);return{ok:true,message:`${d.name}を${t.name}の形にした。ここから自分なりに作りかえよう。`};}
  // 両替商のあとに中を作りかえたら「改築した」（宣伝部の案内の条件）
  function markRemodel(s){if(s.talksSeen.includes("merchant"))s.remodeled=true;}
  // 開店して3か月は「初心者の時期」：やって来る冒険者のLvが1下がり、ボスは倒されても持ちこたえる
  const BEGINNER_MONTHS=3;
  // 1マスにパーツを置く（""で岩にもどす）。ボスと入口は1つだけなので、置き直すと前の場所は床になる
  function placeRoom(s,id,index,part){
    const d=s.dungeons.find(d=>d.id===id);
    if(locked(s)||!d)return{ok:false,message:"今はダンジョンの中を変えられません。"};
    const{cols,rows}=roomArea(d),x=index%GRID_W,y=Math.floor(index/GRID_W);
    if(!Number.isSafeInteger(index)||index<0||index>=GRID_CELLS||x>=cols||y>=rows)return{ok:false,message:"そこはまだ掘れません。ダンジョンを大きくすると使えます。"};
    if(part!==""&&!roomParts[part])return{ok:false,message:"そのパーツはありません。"};
    if(!partUnlocked(s,part))return{ok:false,message:`${roomParts[part].name}は、まだ使えません。`};
    const g=[...roomsOf(d)];if(g[index]===part)return{ok:true,changed:false,message:""};
    if(d.rocks.includes(index))return{ok:false,message:"かたい岩があって掘れません。よけて掘ろう。"};
    if(d.kind==="ruin"&&(g[index]===""||part===""))return{ok:false,message:"廃墟の壁はこわせず、新しく掘ることもできません。床の上の内装だけ変えられます。"};
    if(g[index]==="entrance")return{ok:false,message:"入口は消せません。別のふちに入口を置くと、そこへ動きます。"};
    if(part==="entrance"&&!onEdge(index,cols,rows))return{ok:false,message:"入口は、使える広さのいちばん外側のマスに置こう。"};
    const cost=part?roomParts[part].cost:0;
    if(s.material<cost)return{ok:false,message:`${roomParts[part].name}には素材${cost}が必要です。`};
    if(part&&roomParts[part].only)g.forEach((v,i)=>{if(v===part)g[i]="path";});
    g[index]=part;s.material-=cost;d.rooms=g;markRemodel(s);
    return{ok:true,changed:true,message:part?`${d.name}に${roomParts[part].name}を置いた。`:`${d.name}のマスを岩にもどした。`};
  }
  // 「元にもどす」：ひとつ前の形にもどし、そのとき使った素材を返す。形は今と同じ置き方のきまりを守っていること
  function undoRooms(s,id,rooms,refund){
    const d=s.dungeons.find(d=>d.id===id);
    if(locked(s)||!d)return{ok:false,message:"今はダンジョンの中を変えられません。"};
    if(!validRooms(rooms)||!Number.isSafeInteger(refund)||refund<0||refund>9999)return{ok:false,message:"もどせませんでした。"};
    const trial={...d,rooms};
    if(!insideArea(trial)||d.rocks.some(i=>rooms[i]))return{ok:false,message:"もどせませんでした。"};
    if(d.kind==="ruin"&&rooms.some((v,i)=>Boolean(v)!==Boolean(d.rooms[i])))return{ok:false,message:"もどせませんでした。"};
    d.rooms=[...rooms];s.material+=refund;
    return{ok:true,message:refund?`${d.name}をひとつ前の形にもどした（素材${refund}がもどった）。`:`${d.name}をひとつ前の形にもどした。`};
  }
  function scenario(s){return scenarios[s.scenarioId]||scenarios.starter;}
  function goals(s){const config=scenario(s),stores=s.dungeons.filter(d=>d.integrity>0&&d.operatingMonths>0).length,profit=s.cumulativeProfit-(s.scenarioProfitStart||0);const rank=(s.lord?.rank||0)>=config.rank;return{config,stores,profit,rank,won:stores>=config.stores&&profit>=config.profit&&rank&&s.debt===0};}
  function continueScenario(s){const next=s.scenarioId==="starter"?"growth":s.scenarioId==="growth"?"master":null;if(!next||!s.outcome?.includes("目標達成")||s.settlement)return{ok:false,message:"目標を達成すると次のチャレンジへ進めます。"};s.scenarioId=next;s.scenarioProfitStart=s.cumulativeProfit;s.outcome="";s.scoreOpen=false;return{ok:true,message:`${scenarios[next].name}へ！ 今の会社を引き継ぎます。`};}
  function gradeBreakdown(s){const stats=s.stats,config=scenario(s),profit=Math.max(0,s.cumulativeProfit-(s.scenarioProfitStart||0));
    const full=Math.max(300,config.profit*1.5),stores=s.dungeons.filter(d=>d.integrity>0&&d.operatingMonths>0).length,rank=s.lord?.rank||0;
    const killShare=stats.visitors?1-stats.escaped/stats.visitors:0,balance=stats.visitors?Math.round(20*satisfactionCurve(killShare)/100):0;
    return[{label:"もうけ",points:clamp(Math.round(30*profit/full),0,30),max:30,detail:`今回のもうけ ${profit}（${full}で満点）`},
      {label:"営業した店舗",points:clamp(Math.round(20*stores/config.stores),0,20),max:20,detail:`営業した店舗 ${stores} / 目標${config.stores}`},
      {label:"称号",points:clamp(Math.round(20*rank/Math.max(1,config.rank)),0,20),max:20,detail:`いまの称号「${ranks[rank].name}」／目標「${ranks[config.rank].name}」`},
      {label:"活かさず殺さず",points:balance,max:20,detail:`${stats.visitors}人中${stats.visitors-stats.escaped}人を倒し、${stats.escaped}人が生きて帰った（倒す割合25〜55%で満点）`},
      {label:"ボスの安全",points:stats.visitors>0?Math.max(0,10-2*stats.injuries):0,max:10,detail:`ボスのけが ${stats.injuries}回（1回ごとに−2点）`}];}
  // 成績のランク：Sは85点以上で、しかも「活かさず殺さず」が16点以上（倒しすぎ・帰しすぎのままではSにしない）
  const GRADE_S={score:85,balance:16};
  function gradeRank(breakdown){const score=breakdown.reduce((n,r)=>n+r.points,0),balance=breakdown.find(r=>r.label==="活かさず殺さず")?.points||0;
    const rank=score>=GRADE_S.score&&balance>=GRADE_S.balance?"S":score>=65?"A":score>=45?"B":"C";
    return{score,rank,toS:rank==="S"?"":score<GRADE_S.score?`Sランクまであと${GRADE_S.score-score}点`:`Sランクには「活かさず殺さず」${GRADE_S.balance}点以上がいる`};}
  // ── 決算（簿記）──
  // 1年（12か月）ごとに決算をして、損益計算書（PL）・貸借対照表（BS）・キャッシュフロー計算書（CF）を出す。
  // 会社の持ち物は「ねうち」（帳簿の値段）で数える：魔貨・魂（いつものねだん）・素材（1個1魔貨）・魔物（仕入れのねだん）・
  // 宝箱の中身（宝のねだん）・建物（建てた・掘ったのに使った分から、毎月少しずつ減らす＝減価償却）。あと払いは魔界銀行からの借り。
  // 純資産＝持ち物−借り。ひとつの操作の前後で純資産が変わった分を、その操作の勘定（もうけ・費用）に記帳する。
  // 現金（魔貨）の動きは、あと払いの増減を財務、そのほかを操作の勘定の営業・投資に記帳する。
  const BOOK_YEAR=12,DEPRECIATION=0.02;
  // 勘定：PLのどこに出るか（sales売上・cost売上原価・sga販売費と管理費・other営業外と特別）と、CFのどこに出るか（op営業・inv投資）
  const bookAccounts={
    soulGain:{name:"魂の獲得高",pl:"sales",cf:"op"},drops:{name:"雑収入（落とし物）",pl:"other",cf:"op"},mine:{name:"素材の産出",pl:"sales",cf:"op"},
    monsterUse:{name:"魔物消耗費",pl:"cost",cf:"op"},treasureUse:{name:"宝の持ち出し",pl:"cost",cf:"op"},
    upkeep:{name:"維持費・運搬費",pl:"sga",cf:"op"},salary:{name:"給料",pl:"sga",cf:"op"},ad:{name:"広告宣伝費（噂）",pl:"sga",cf:"op"},train:{name:"育成費",pl:"sga",cf:"op"},hire:{name:"採用費",pl:"sga",cf:"op"},
    research:{name:"研究費",pl:"sga",cf:"op"},repair:{name:"修繕費",pl:"sga",cf:"op"},move:{name:"移転費",pl:"sga",cf:"op"},depreciation:{name:"減価償却費",pl:"sga",cf:"op"},
    fx:{name:"為替差損益（魂の売却）",pl:"other",cf:"op"},monsterDeal:{name:"魔物の仕入れの差額（相場・値引き）",pl:"other",cf:"op"},gift:{name:"もらい物（受贈益）",pl:"other",cf:"op"},event:{name:"できごとの損益",pl:"other",cf:"op"},disposal:{name:"建物の除却損益",pl:"other",cf:"inv"},other:{name:"その他の損益",pl:"other",cf:"op"},
    monsterBuy:{name:"魔物の仕入",pl:null,cf:"op"},chest:{name:"宝箱への詰めかえ",pl:null,cf:"op"},deploy:{name:"魔物の配置",pl:null,cf:"op"},
    materialBuy:{name:"素材の購入",pl:null,cf:"inv"},capex:{name:"建物への投資",pl:null,cf:"inv"},settle:{name:"月末の精算",pl:null,cf:"op"},absorb:{name:"魂の取り込み（魔王への上納）",pl:null,cf:"op"},
  };
  // 持ち物のねうち。price(key)：魔物1匹の仕入れのねだん（monsterCost）
  function balanceSheet(s,price){
    const monsters=(m)=>Object.entries(m||{}).reduce((n,[k,c])=>n+price(k)*c,0);
    const a={cash:s.maka,souls:(s.soulLots||[]).reduce((n,l)=>n+soulType(l.id).base*l.count,0),material:s.material,
      monsters:monsters(s.monsters)+s.dungeons.reduce((n,d)=>n+monsters(d.garrison),0),chest:s.dungeons.reduce((n,d)=>n+chestCost(d.chest),0),
      buildings:Object.values(s.books?.buildings||{}).reduce((n,v)=>n+v,0)};
    const assets=Object.values(a).reduce((n,v)=>n+v,0),liabilities=s.debt,equity=assets-liabilities;
    return{...a,assets,debt:s.debt,liabilities,equity,capital:s.books?s.books.capital:equity,retained:s.books?equity-s.books.capital:0};
  }
  function newBooks(s,price){const b={capital:0,from:s.turn||1,year:1,pl:{},cf:{},buys:{},absorb:0,invest:0,buildings:{},open:null,cashOpen:0,reports:[]};s.books=b;b.capital=balanceSheet(s,price).equity;b.open=bsSnapshot(balanceSheet(s,price));b.cashOpen=s.maka;return b;}
  const BS_KEYS=["cash","souls","material","monsters","chest","buildings","assets","debt","equity","capital","retained"];
  function bsSnapshot(bs){const o={};for(const k of BS_KEYS)o[k]=bs[k];return o;}
  // 操作の前後をくらべて記帳する。before/after：{equity,cash,debt}
  function bookSnap(s,price){const bs=balanceSheet(s,price);return{equity:bs.equity,cash:s.maka,debt:s.debt};}
  function postBooks(s,account,before,after){
    const b=s.books,acc=bookAccounts[account];if(!b||!acc)return;
    const dEq=after.equity-before.equity,dCash=after.cash-before.cash,dDebt=after.debt-before.debt,add=(o,k,v)=>{if(Math.abs(v)>1e-9)o[k]=(o[k]||0)+v;};
    // 魔物の相場や魔物管理部の値引き・割増で、仕入れのねだんと在庫のねうち（monsterCost）に差が出た分は、その名前で出す
    if(account==="absorb")b.absorb+=-dEq;else add(b.pl,acc.pl?account:account==="monsterBuy"?"monsterDeal":"other",dEq);
    add(b.cf,account,dCash-dDebt);add(b.cf,"borrow",dDebt);
  }
  // 魔物は帳簿では「魔物在庫」（すぐ消耗する棚卸資産）。仕訳帳に「魔物在庫（スライム）／現金」と書けるよう、
  // この期に仕入れた魔物の種類ごとの金額（払った魔貨）を覚えておく。monster：魔物の種類のid（"slime:lv1" の ":lv" より前）
  function bookMonsterBuy(s,key,cash){const b=s.books,id=String(key).split(":lv")[0];if(!b||!(cash>0)||!/^[a-z]{1,20}$/.test(id))return;b.buys[id]=(b.buys[id]||0)+cash;}
  // 1か月ぶん、建物のねうちを減らす（減価償却）
  function depreciate(s){const b=s.books;let total=0;for(const id of Object.keys(b.buildings)){const v=b.buildings[id],d=Math.min(v,Math.max(0,Math.round(v*DEPRECIATION*100)/100));b.buildings[id]=v-d;total+=d;}if(total)b.pl.depreciation=(b.pl.depreciation||0)-total;return total;}
  // 期のまとめ（決算書の数字）。表に出すときは1魔貨単位に丸め、丸めの差は「その他の損益」に入れて、表の合計がそろうようにする
  function bookStatements(open,close,pl,cf,absorb,cashOpen,cashClose){
    const r=Math.round,lines={};for(const [k,v] of Object.entries(pl))if(k!=="other")lines[k]=r(v);
    const net=r(close.equity)-r(open.equity)+r(absorb);
    lines.other=net-Object.values(lines).reduce((n,v)=>n+v,0);if(!lines.other)delete lines.other;
    const sum=(sec)=>Object.entries(lines).filter(([k])=>bookAccounts[k].pl===sec).reduce((n,[,v])=>n+v,0);
    const sales=sum("sales"),cost=sum("cost"),gross=sales+cost,sga=sum("sga"),operating=gross+sga,other=sum("other");
    const cfl={};for(const [k,v] of Object.entries(cf))if(k!=="borrow")cfl[k]=r(v);
    const borrow=r(cf.borrow||0),cashChange=cashClose-cashOpen;
    const cfSum=(sec)=>Object.entries(cfl).filter(([k])=>bookAccounts[k].cf===sec).reduce((n,[,v])=>n+v,0);
    let op=cfSum("op");const inv=cfSum("inv");const diff=cashChange-(op+inv+borrow);if(diff){cfl.settle=(cfl.settle||0)+diff;op+=diff;}
    for(const k of Object.keys(cfl))if(!cfl[k])delete cfl[k];
    return{pl:{lines,sales,cost,gross,sga,operating,other,net},cf:{lines:cfl,op,inv,fin:borrow,change:cashChange,open:cashOpen,close:cashClose},absorb:r(absorb)};
  }
  // 決算：いまの期を締めて報告書を残し、次の期を始める
  function closeBooks(s,month,price){
    const b=s.books,close=bsSnapshot(balanceSheet(s,price)),st=bookStatements(b.open,close,b.pl,b.cf,b.absorb,b.cashOpen,s.maka);
    const report={year:b.year,from:b.from,to:month,open:b.open,close,invest:Math.round(b.invest),buys:{...b.buys},...st};
    b.reports.push(report);if(b.reports.length>4)b.reports.shift();
    b.year++;b.from=month+1;b.pl={};b.cf={};b.buys={};b.absorb=0;b.invest=0;b.open=close;b.cashOpen=s.maka;
    return report;
  }
  function closingMonth(s,month){return month%BOOK_YEAR===0||month===scenario(s).months;}
  function validBooks(b){
    const num=v=>Number.isFinite(v)&&Math.abs(v)<=1e9,map=(o,keys)=>o&&typeof o==="object"&&!Array.isArray(o)&&Object.entries(o).every(([k,v])=>(!keys||keys(k))&&num(v));
    const snap=o=>o&&BS_KEYS.every(k=>num(o[k]));
    if(!b||typeof b!=="object"||!num(b.capital)||!Number.isSafeInteger(b.from)||b.from<1||!Number.isSafeInteger(b.year)||b.year<1||!num(b.absorb)||!num(b.invest)||!num(b.cashOpen))return false;
    if(!map(b.pl,k=>bookAccounts[k]?.pl!==undefined)||!map(b.cf,k=>k==="borrow"||Boolean(bookAccounts[k]))||!map(b.buys,k=>/^[a-z]{1,20}$/.test(k))||!Object.values(b.buys).every(v=>v>0)||!map(b.buildings,k=>/^[\w-]{1,40}$/.test(k))||!Object.values(b.buildings).every(v=>v>=0)||!snap(b.open))return false;
    if(!Array.isArray(b.reports)||b.reports.length>4)return false;
    return b.reports.every(r=>r&&map(r.buys,k=>/^[a-z]{1,20}$/.test(k))&&Number.isSafeInteger(r.year)&&Number.isSafeInteger(r.from)&&Number.isSafeInteger(r.to)&&r.from<=r.to&&snap(r.open)&&snap(r.close)&&num(r.absorb)&&num(r.invest)&&r.pl&&map(r.pl.lines,k=>Boolean(bookAccounts[k]))&&["sales","cost","gross","sga","operating","other","net"].every(k=>num(r.pl[k]))&&r.cf&&map(r.cf.lines,k=>Boolean(bookAccounts[k]))&&["op","inv","fin","change","open","close"].every(k=>num(r.cf[k])));
  }

  // 経営ロジックが持つ項目の検証（保存形式version 4。全項目が必須）
  function validPersonExtras(p,turn){return Boolean(p.stats)&&typeof p.stats==="object"&&!Array.isArray(p.stats)&&Object.keys(p.stats).length===STAT_IDS.length&&STAT_IDS.every(k=>Number.isSafeInteger(p.stats[k])&&p.stats[k]>=1&&p.stats[k]<=10)&&Array.isArray(p.licenses)&&p.licenses.length<=LICENSE_IDS.length&&new Set(p.licenses).size===p.licenses.length&&p.licenses.every(id=>LICENSE_IDS.includes(id))&&p.licenses.length<=1&&Number.isSafeInteger(p.examTurn)&&p.examTurn>=0&&p.examTurn<=(Number.isSafeInteger(turn)?turn:1e9)&&LIKE_IDS.includes(p.likes);}
  function valid(s){
    const n=v=>Number.isSafeInteger(v)&&v>=0&&v<=1e9,id=v=>v===null||typeof v==="string";
    if(!scenarios[s.scenarioId]||!Number.isFinite(s.scenarioProfitStart)||!validSouls(s.soulLots)||!n(s.nextId))return false;
    if(!(s.lord&&n(s.lord.power)&&Number.isSafeInteger(s.lord.rank)&&s.lord.rank>=0&&s.lord.rank<ranks.length&&Number.isSafeInteger(s.lord.celebrated)&&s.lord.celebrated>=0&&s.lord.celebrated<=s.lord.rank))return false;
    if(typeof s.introSeen!=="boolean"||!Array.isArray(s.talksSeen)||s.talksSeen.length>60||new Set(s.talksSeen).size!==s.talksSeen.length||!s.talksSeen.every(t=>typeof t==="string"&&/^[A-Za-z]{1,24}$/.test(t))||typeof s.remodeled!=="boolean"||!Number.isSafeInteger(s.surveyMonth)||s.surveyMonth<0||s.surveyMonth>s.turn||!validUnlocks(s.unlocks)||!validForge(s.forge)||!Array.isArray(s.crafted)||s.crafted.length>8||new Set(s.crafted).size!==s.crafted.length||!s.crafted.every(id=>craftItem(id))||!s.saleDraft||typeof s.saleDraft!=="object"||Array.isArray(s.saleDraft))return false;
    if(!s.hired||typeof s.hired!=="object"||Array.isArray(s.hired)||Object.keys(s.hired).length!==2||!Number.isSafeInteger(s.hired.turn)||s.hired.turn<0||s.hired.turn>s.turn||!Array.isArray(s.hired.taken)||s.hired.taken.length>CANDIDATE_COUNT||new Set(s.hired.taken).size!==s.hired.taken.length||!s.hired.taken.every(i=>Number.isSafeInteger(i)&&i>=0&&i<CANDIDATE_COUNT))return false;
    if(!Array.isArray(s.dungeons)||!Array.isArray(s.mines))return false;
    if(!s.dungeons.every(d=>Boolean(dungeonSizes[d.size])&&Boolean(dungeonKinds[d.kind])&&validRocks(d)&&(d.kind==="ruin"?typeof d.ruinId==="string"&&/^ruin-\d+$/.test(d.ruinId):d.ruinId===null)&&validRooms(d.rooms)&&insideArea(d)&&validChest(d.chest)&&typeof d.entranceWide==="boolean"&&typeof d.opened==="boolean"&&Number.isFinite(d.awareness)&&d.awareness>=0&&d.awareness<=100&&(d.rumorMonth===undefined||n(d.rumorMonth))&&id(d.bossId)&&id(d.subBossId)&&id(d.managerId)&&n(d.investedMaterials)))return false;
    if(!s.mines.every(m=>n(m.investedMaterials)))return false;
    if(!Array.isArray(s.people)||s.people.length>500||!s.people.every(p=>typeof p.id==="string"&&/^person-\d+$/.test(p.id)&&typeof p.name==="string"&&p.name.length<=50&&!/[<>"&]/.test(p.name)&&typeof p.race==="string"&&!/[<>"&]/.test(p.race)&&n(p.level)&&p.level>=1&&n(p.xp)&&n(p.injury)&&n(p.absence)&&n(p.wage)&&validPersonExtras(p,s.turn)))return false;
    const ids=new Set(s.people.map(p=>p.id)),used=new Set();if(ids.size!==s.people.length)return false;
    for(const d of s.dungeons)for(const r of ["boss","subBoss","manager"]){const v=d[r+"Id"];if(v!==null){if(!ids.has(v)||used.has(v))return false;used.add(v);}}
    if(!s.depts||typeof s.depts!=="object"||Array.isArray(s.depts)||Object.keys(s.depts).length!==DEPT_IDS.length)return false;
    for(const k of DEPT_IDS){const v=s.depts[k];if(v===undefined)return false;if(v!==null){if(!ids.has(v)||used.has(v))return false;used.add(v);}}
    if(!Array.isArray(s.general)||s.general.length>GENERAL_SEATS||(s.general.length&&!generalOpen(s)))return false;
    for(const v of s.general){if(typeof v!=="string"||!ids.has(v)||used.has(v))return false;used.add(v);}
    return true;
  }

  return{MONSTER_MARKET_FROM,MONSTER_NEWS_FROM,MARKET_KINDS,monsterNews,monsterNewsFactor,monsterMarket,generalLicenseTops,SOUL_NEWS_FROM,soulNews,soulNewsFactor,LIKE_IDS,likeName,likesJob,JOB_STAT,CANDIDATE_COUNT,candidatePool,hireTaken,GUARD_MAX,guardedRatingChange,BOOKS_SALE,SECRETARY,licensePlace,licenseBooks,examEligible,STATS,STAT_IDS,raceStats,rollStats,candidateStats,statOf,statBonus,DEPT_STAT,LICENSES,LICENSE_IDS,hasLicense,GENERAL_SEATS,generalOpen,generalMembers,generalLicensed,partLicense,partKnown,forgeLicensed,forgeLicenseMax,forgeLicenseNeed,licenseProblems,examChance,licenseReady,canExam,takeExam,bossPower,managerUpkeep,craftLevel,ROLE_SYNERGY,STORE_ROLES,storeRole,roleSynergy,MONTH_THEMES,monthTheme,DEPT_RESEARCH_MAX,deptResearchCost,researchDept,GRADE_S,gradeRank,RIVAL,rival,rivalLair,rivalFactor,survey,surveyTown,markRemodel,DEPTS,DEPT_IDS,emptyDepts,deptHead,deptSkills,deptSkill,deptWage,deptEffect,craftSkills,CRAFT_SOUL_LEVELS,craftSkill,craftHead,canCraft,canForge,craftGrow,craftShapes,craftSouls,craftColors,craftId,craftItem,itemInfo,chestItemsFor,FORGE_MAX,forgeParts,forgeCosts,emptyForge,validForge,forgeQuote,forgePart,bookAccounts,BOOK_YEAR,DEPRECIATION,balanceSheet,newBooks,bookSnap,postBooks,bookMonsterBuy,depreciate,bookStatements,closeBooks,closingMonth,validBooks,PART_STEPS,partUnlocked,darkDungeon,unlockStep,stepReady,levelCap,nextLevelCap,levelCaps,chestItems,CHEST_IDS,emptyChest,validChest,chestCount,chestGoods,chestLure,chestCost,chestFame,chestText,fillChest,takeFromChest,emptySouls,newCompany,derive,roomParts,dungeonSizes,FIRST_BUILD,firstBuild,MAX_SIZE,capacity,roomComfort,widenEntrance,ENTRANCE_COST,roomArea,defaultRooms,simpleRooms,templates,SIMPLE_TEMPLATE_COST,BEGINNER_MONTHS,ruinRooms,makeRocks,validRocks,LUXURY_JOY,dungeonKinds,RUIN_AWARENESS,emptyRooms,layoutCost,TEMPLATE_COST,templateRooms,roomRating,roomDanger,DANGER_STEPS,bossCare,SPRING_NEAR,GRID_W,GRID_H,GRID_CELLS,entranceOf,onEdge,roomsOf,validRooms,roomStats,walkable,postMonsters,placeRoom,undoRooms,resetRooms,ranks,soulPower,rumor,followers,rankFor,updateRank,rankPowerFactor,absorbSouls,sweetZone,escapeDrop,ratingChange,awarenessFactor,updateAwareness,spreadRumor,soulTypes,soulType,soulRate,soulRates,soulChances,rollSoul,saleCash,soulValue,validSouls,candidates,scenarios,monsterRoles,person,assignment,hire,assign,train,salary,subBossPower,monsterEffects,constructionCost,expansionQuote,expand,relocationQuote,relocate,demolitionQuote,demolish,scenario,goals,continueScenario,gradeBreakdown,valid};
});
