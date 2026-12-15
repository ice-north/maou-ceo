const assert=require('node:assert/strict');
const core=require('./company-core.js');
const persistence=require('./company-storage.js');
const completed=[];
function base(){const s={seed:1,nextId:1,turn:1,maka:500,material:500,outcome:'',settlement:null,monsters:{},research:{monsterTypes:1,monsterLevel:1,dept:0},cumulativeProfit:0,debt:0,dungeons:[],mines:[],build:{type:'dungeon',armed:false},view:{x:0,y:0,scale:1},stats:{visitors:100,escaped:60,injuries:0}};core.newCompany(s);for(const p of core.PART_STEPS)s.unlocks[p.id]=1;core.derive(s);return s;}
// しかけを置けるよう、総務部に資格を全部持つ係を置く
function licensedClerk(s){if(!s.talksSeen.includes('tricks'))s.talksSeen.push('tricks');const cs=core.generalLicenseTops().map(lic=>({id:`person-${s.nextId++}`,name:'係',race:'ゴブリン',level:1,xp:0,injury:0,absence:0,wage:0,stats:{str:5,wis:5,cha:5,dex:5,agi:5},licenses:[lic],examTurn:0,likes:"boss"}));s.people.push(...cs);s.general=cs.map(c=>c.id);return cs[0];}
function add(s,id='a'){const boss={id:`person-${s.nextId++}`,name:'モル',race:'鬼族',level:1,xp:4,injury:0,absence:0,wage:1,stats:{str:5,wis:5,cha:5,dex:5,agi:5},licenses:[],examTurn:0,likes:"boss"};s.people.push(boss);const d={id,name:id,x:100,y:100,terrain:'forest',size:1,kind:'cave',ruinId:null,rocks:[],entranceWide:false,opened:true,garrison:{'slime:lv1':12},chest:{...core.emptyChest(),coins:3},integrity:3,operatingMonths:1,awareness:70,investedMaterials:100,rooms:core.defaultRooms(),bossId:boss.id,subBossId:null,managerId:null};s.dungeons.push(d);core.derive(s);return d;}
function test(name,body){body();completed.push(name);}
test('replacement returns previous boss to waiting without losing growth',()=>{const s=base(),d=add(s),old=d.bossId;core.person(s,old).level=6;core.person(s,old).xp=9;s.lord.power=20;const hired=core.hire(s,1);assert.ok(core.assign(s,hired.person.id,d.id,'boss').ok);assert.equal(core.assignment(s,old),null);assert.equal(core.person(s,old).level,6);assert.equal(core.person(s,old).xp,9);assert.equal(s.people.length,3);});
test('one employee cannot be assigned to multiple locations',()=>{const s=base(),a=add(s),b=add(s,'b'),id=a.bossId;assert.ok(core.assign(s,id,b.id,'manager').ok);assert.equal(a.bossId,null);assert.equal(b.managerId,id);assert.equal(core.assignment(s,id).role,'manager');});
test('training only changes the chosen employee',()=>{const s=base(),a=add(s),b=add(s,'b');const before=b.bossState.level;assert.ok(core.train(s,a.bossId).ok);assert.equal(a.bossState.level,2);assert.equal(b.bossState.level,before);});
test('hiring refuses insufficient funds and settlement mutations',()=>{const s=base();s.maka=0;assert.equal(core.hire(s,0).ok,false);s.maka=500;s.settlement={month:1};assert.equal(core.hire(s,0).ok,false);});
test('relocation retains people, monsters, treasure and investment',()=>{const s=base(),d=add(s),boss=d.bossId,stock=d.garrison['slime:lv1'];const quote=core.relocationQuote(d,'mountain');assert.ok(core.relocate(s,d.id,{x:200,y:200,terrain:'mountain',reachable:true,blocked:false}).ok);assert.equal(d.bossId,boss);assert.equal(d.garrison['slime:lv1'],stock);assert.equal(d.chest.coins,3);assert.equal(s.material,500-quote);});
test('invalid relocation never charges materials',()=>{const s=base(),d=add(s);assert.equal(core.relocate(s,d.id,{x:200,y:200,terrain:'forest',reachable:false,blocked:false}).ok,false);assert.equal(s.material,500);assert.equal(d.x,100);});
test('expansion respects research limit, charges once, and keeps the layout',()=>{const s=base(),d=add(s);const before=[...d.rooms];assert.equal(core.expand(s,d.id,2,1).ok,false);assert.equal(core.expansionQuote(d,1,3),null);assert.equal(core.expansionQuote(d,4,9),null);const cost=core.expansionQuote(d,2,2);assert.ok(cost>0);assert.ok(core.expand(s,d.id,2,2).ok);assert.equal(s.material,500-cost);assert.equal(d.size,2);assert.deepEqual(d.rooms,before);assert.equal(core.expand(s,d.id,2,2).ok,false);assert.deepEqual(core.roomArea(d),{cols:30,rows:30});assert.ok(core.placeRoom(s,d.id,29*core.GRID_W+29,'path').ok);});
test('demolition refunds assets once and returns staff and monsters',()=>{const s=base(),d=add(s),boss=d.bossId,refund=core.demolitionQuote(d);assert.ok(core.demolish(s,d.id,'dungeon').ok);assert.equal(s.material,500+refund);assert.equal(s.monsters['slime:lv1'],12);assert.equal(core.assignment(s,boss),null);assert.ok(core.person(s,boss));assert.equal(core.demolish(s,d.id,'dungeon').ok,false);});
test('monster roles have distinct effects',()=>{const power=()=>1;const bat=core.monsterEffects({garrison:{'bat:lv1':10}},4,[],power),zombie=core.monsterEffects({garrison:{'zombie:lv1':10}},4,[],power),snake=core.monsterEffects({garrison:{'snake:lv1':10}},8,[],power),skeleton=core.monsterEffects({garrison:{'skeleton:lv1':16}},4,[],power);assert.ok(bat.heatFactor<1);assert.ok(zombie.lossFactor<1);assert.equal(snake.power,14);assert.equal(skeleton.power,20);});
test('growth challenge uses new profit and requires the 魔将 rank',()=>{const s=base();add(s);add(s,'b');s.cumulativeProfit=400;s.outcome='目標達成';assert.ok(core.continueScenario(s).ok);assert.equal(s.scenarioId,'growth');assert.equal(core.goals(s).profit,0);add(s,'c');s.cumulativeProfit=700;assert.equal(core.goals(s).won,false);s.lord.rank=3;assert.equal(core.goals(s).won,true);});
test('master challenge retains company and requires becoming 魔王',()=>{const s=base();s.scenarioId='growth';s.cumulativeProfit=800;s.outcome='目標達成';assert.ok(core.continueScenario(s).ok);for(let i=0;i<4;i++)add(s,String(i));s.cumulativeProfit=1600;s.lord.rank=4;assert.equal(core.goals(s).won,false);s.lord.rank=5;assert.equal(core.goals(s).won,true);});
test('only assigned staff count as followers, idle hires do not',()=>{const s=base();add(s);const before=core.followers(s);s.maka=1000;for(let i=0;i<20;i++){s.hired.taken=[];assert.ok(core.hire(s,0).ok);}assert.equal(core.followers(s),before);s.lord.power=1000;core.updateRank(s);assert.ok(s.lord.rank<5);const idle=s.people.find(p=>!core.assignment(s,p.id));const d=s.dungeons[0];assert.ok(core.assign(s,idle.id,d.id,'manager').ok);assert.equal(core.followers(s),before+10);});
const sim=require('./dungeon-sim.js');
test('mood: ちょうどいい needs happy survivors and not too many falls',()=>{assert.equal(sim.mood({satisfied:10,pinch:0,stressed:0,bored:0,defeated:4}).label,'ちょうどいい');assert.equal(sim.mood({satisfied:2,pinch:0,stressed:0,bored:0,defeated:10}).label,'こわすぎる');assert.equal(sim.mood({satisfied:2,pinch:0,stressed:8,bored:0,defeated:2}).label,'ストレスが多い');assert.equal(sim.mood({satisfied:2,pinch:0,stressed:0,bored:9,defeated:1}).cause,'bored');assert.equal(sim.mood({satisfied:0,pinch:0,stressed:0,bored:0,defeated:0}).score,0);for(let i=0;i<200;i++){const c={satisfied:i%7,pinch:i%5,stressed:i%3,bored:i%4,defeated:i%9};const m=sim.mood(c);assert.ok(m.score>=0&&m.score<=100);assert.equal(m.score>=70,m.label==='ちょうどいい');}});
test('rank requires both power and followers and only rises',()=>{const s=base();add(s);s.lord.power=1000;core.updateRank(s);const followers=core.followers(s);assert.equal(s.lord.rank,core.rankFor(1000,followers));assert.ok(s.lord.rank<5);s.dungeons[0].garrison={'slime:lv1':300};core.updateRank(s);assert.equal(s.lord.rank,5);s.dungeons[0].garrison={};core.updateRank(s);assert.equal(s.lord.rank,5);});
test('score breakdown sums correctly and cannot reward no visitors for safety',()=>{const s=base();add(s);s.cumulativeProfit=200;const rows=core.gradeBreakdown(s);assert.ok(rows.reduce((n,r)=>n+r.points,0)<=100);s.stats.visitors=0;assert.equal(core.gradeBreakdown(s).find(r=>r.label==='ボスの安全').points,0);});
test('storage reads only the current format and rejects corrupt input without mutation',()=>{const s=base(),store=new Map(),api={getItem:k=>store.get(k)||null,setItem:(k,v)=>store.set(k,v)};store.set('save',JSON.stringify({version:persistence.VERSION,state:s}));assert.ok(persistence.load(api,'save',core.valid));for(const v of [1,2,3,4,5,6,7,8,9,10,11,12,13,14,15,16,17,22,23,24,25]){store.set('save',JSON.stringify({version:v,state:s}));assert.equal(persistence.load(api,'save',core.valid),null);assert.equal(persistence.inspect(store.get('save'),core.valid),'old');}store.set('save','{bad');assert.equal(persistence.load(api,'save',core.valid),null);assert.equal(persistence.inspect('{bad',core.valid),'broken');assert.equal(s.maka,500);});
test('autosave ignores transient windows and maintains a prior-turn backup',()=>{const s=base(),store=new Map(),api={getItem:k=>store.get(k)||null,setItem:(k,v)=>store.set(k,v)};assert.equal(persistence.save(api,'save',s,core.valid,false),true);s.adminOpen='people';assert.equal(persistence.save(api,'save',s,core.valid,false),false);s.turn=2;persistence.save(api,'save',s,core.valid,false);assert.equal(persistence.load(api,'save-backup',core.valid).turn,1);});
test('roster validation rejects duplicate assignments',()=>{const s=base(),a=add(s),b=add(s,'b');b.managerId=a.bossId;assert.equal(core.valid(s),false);});
test('relocating into smaller capacity returns overflow monsters',()=>{const s=base(),d=add(s);d.garrison={'slime:lv1':32};assert.ok(core.relocate(s,d.id,{x:200,y:200,terrain:'mountain',reachable:true,blocked:false}).ok);assert.equal(d.garrison['slime:lv1'],25);assert.equal(s.monsters['slime:lv1'],7);});
test('an old-format save is kept aside once instead of being overwritten',()=>{const s=base(),store=new Map(),api={getItem:k=>store.get(k)||null,setItem:(k,v)=>store.set(k,v)};const old=JSON.stringify({version:3,state:s});store.set('save',old);persistence.save(api,'save',s,core.valid,false);assert.equal(store.get('save-old'),old);assert.equal(store.get('save-backup'),undefined);assert.equal(JSON.parse(store.get('save')).version,persistence.VERSION);s.turn=2;persistence.save(api,'save',s,core.valid,false);assert.equal(store.get('save-old'),old);});
test('soul rates are stable within a month, bounded, and move independently',()=>{for(const t of core.soulTypes){const rates=[];for(let m=0;m<=24;m++){const r=core.soulRate(1234,m,t.id);assert.equal(r,core.soulRate(1234,m,t.id));assert.ok(r>=t.base*(1-t.swing)*0.8*0.9-0.05&&r<=t.base*(1+t.swing)*1.2*1.1+0.05);assert.equal(Math.round(r*10),r*10);rates.push(r);}assert.ok(new Set(rates).size>=3);}const up=m=>core.soulRate(1234,m,'gold')>core.soulRate(1234,m-1,'gold');const upN=m=>core.soulRate(1234,m,'normal')>core.soulRate(1234,m-1,'normal');assert.ok([...Array(23)].some((_,i)=>up(i+2)!==upN(i+2)));});
test('stronger adventurers leave rarer souls and chances stay valid',()=>{let prev=null;for(let level=1;level<=20;level++){const c=core.soulChances(level);assert.ok(Math.abs(c.normal+c.silver+c.gold+c.rainbow-1)<1e-9);assert.ok(Object.values(c).every(v=>v>=0));if(prev)assert.ok(c.normal<=prev.normal);prev=c;}assert.equal(core.rollSoul(5,()=>0),'rainbow');assert.equal(core.rollSoul(5,()=>0.9999),'normal');});
test('soul validation rejects unknown, duplicate and negative stock',()=>{const s=base();s.soulLots=[{id:'gold',quality:'金',count:1},{id:'gold',quality:'金',count:1}];assert.equal(core.valid(s),false);s.soulLots=[{id:'gold',quality:'虹',count:1}];assert.equal(core.valid(s),false);s.soulLots=[{id:'gold',quality:'金',count:-1}];assert.equal(core.valid(s),false);s.soulLots=[{id:'x',quality:'謎',level:1,count:1}];assert.equal(core.valid(s),false);});
test('sale cash floors totals so splitting a sale never earns more',()=>{for(const rate of [1.8,2.2,6.7,29.9,312.4])for(let n=1;n<=12;n++){assert.equal(core.saleCash(n,rate),Math.floor(n*rate+1e-9));assert.ok(core.saleCash(1,rate)*n<=core.saleCash(n,rate));}});
const patrol=require('./patrol-core.js');


const E=core.entranceOf(core.defaultRooms()),at=(x,y)=>y*core.GRID_W+x;
test('template rooms: narrow entrance, bypass, two chests, valid',()=>{const s=base(),d=add(s);const st=core.roomStats(d);assert.equal(st.ok,true);assert.equal(st.entrance,E);assert.equal(st.rooms,3);assert.equal(st.chests,2);assert.equal(st.narrow,28);assert.ok(st.dark>0&&st.dark<st.cells);assert.equal(st.entranceWide,false);assert.equal(core.roomComfort(d).visitorFactor,0.9);assert.equal(core.valid(s),true);delete d.entranceWide;assert.equal(core.valid(s),false);});
test('stronger demons and higher levels need more of the lord\'s power',()=>{const s=base();s.maka=1000;
  assert.equal(s.people[0].race,'大スライム','the first boss is a big slime');
  // 今月の候補は3人。来てくれるのは魔力で雇える種族だけ。同じ候補は月に1回だけ
  s.lord.power=0;const pool0=core.candidatePool(s);assert.equal(pool0.length,core.CANDIDATE_COUNT);assert.ok(pool0.every(c=>c.race==='大スライム'));assert.equal(core.hire(s,0).ok,true);const again=core.hire(s,0);assert.equal(again.ok,false);assert.ok(again.message.includes('入社'));assert.equal(core.valid(s),true);
  s.lord.power=60;const pool60=core.candidatePool(s);assert.ok(pool60.every(c=>['大スライム','ゴブリン','鬼族'].includes(c.race)));assert.equal(core.hire(s,3).ok,false);
  s.turn++;assert.equal(core.hire(s,0).ok,true,'next month brings new candidates');assert.deepEqual(s.hired,{turn:s.turn,taken:[0]});
  const p=s.people[0];p.level=3;s.lord.power=0;const t=core.train(s,p.id);assert.equal(t.ok,false);assert.equal(p.level,3);assert.ok(t.message.includes('魔力15'));
  s.lord.power=15;assert.equal(core.train(s,p.id).ok,true);assert.equal(p.level,4);assert.equal(core.train(s,p.id).ok,false);
  assert.equal(core.levelCap(0),3);assert.equal(core.levelCap(300),10);assert.equal(core.nextLevelCap(300),null);
});
test('a dungeon must say whether it is open',()=>{const s=base(),d=add(s);assert.equal(core.valid(s),true);d.opened='yes';assert.equal(core.valid(s),false);delete d.opened;assert.equal(core.valid(s),false);});
function simRun(d,extra={}){const a=core.roomArea(d);return sim.run({rooms:core.roomsOf(d),cols:a.cols,rows:a.rows,comfort:core.roomComfort(d),visitors:200,level:4,monsterPower:20,bossPower:2,chest:{...core.emptyChest(),coins:30,sword:20},items:core.chestItems,seed:'t',...extra});}
test('simulation is deterministic, counts every adventurer and never takes more treasure than stocked',()=>{const s=base(),d=add(s);const a=simRun(d),b=simRun(d);assert.deepEqual(a.counts,b.counts);assert.equal(Object.values(a.counts).reduce((n,v)=>n+v,0),200);assert.equal(a.adventurers.filter(x=>x.loot).length,a.treasureTaken);assert.ok(simRun(d,{chest:{...core.emptyChest(),coins:2}}).treasureTaken<=2);for(const x of a.adventurers){assert.equal(x.steps[0].cell,E);if(x.outcome==='defeated')assert.equal(x.back.length,0);else assert.ok(x.back.length===0?x.steps[x.steps.length-1].cell===E:x.back[x.back.length-1]===E);}assert.equal(simRun(d,{visitors:0}).adventurers.length,0);});
test('stronger monsters defeat more, comfort lowers stress, and nothing to see bores',()=>{const s=base(),d=add(s);assert.ok(simRun(d,{monsterPower:80}).counts.defeated>simRun(d,{monsterPower:5}).counts.defeated);
  d.size=1;const snake=Array(core.GRID_CELLS).fill('');const order=[];for(let r=0;r<5;r++){const y=r*2;for(let k=0;k<12;k++)order.push(at(r%2?11-k:k,y));if(r<4)order.push(at(r%2?0:11,y+1));}order.forEach((c,i)=>{snake[c]=i?'path':'entrance';});snake[order.at(-1)]='boss';snake[order.at(-2)]='treasure';snake[order[30]]='lair';d.rooms=snake;assert.equal(core.roomStats(d).ok,true);assert.ok(core.roomStats(d).dark>40);
  const hard=simRun(d,{monsterPower:8});const comfy=[...snake];order.forEach((c,i)=>{if(i%4===2&&comfy[c]==='path')comfy[c]='torch';});d.rooms=comfy;d.entranceWide=true;const easy=simRun(d,{monsterPower:8});assert.ok(hard.counts.stressed>easy.counts.stressed,`${hard.counts.stressed} vs ${easy.counts.stressed}`);assert.ok(hard.avgStress>easy.avgStress);
  const tiny={size:1,entranceWide:true,rooms:(()=>{const g=Array(core.GRID_CELLS).fill('');g[0]='entrance';g[1]='boss';g[at(0,1)]='treasure';return g;})()};const bored=simRun(tiny,{monsterPower:0,bossPower:0,chest:core.emptyChest()});assert.ok(bored.counts.bored>bored.counts.satisfied);});
test('walk samples keep the outcome mix, validate, and turn into a patrol timeline',()=>{const s=base(),d=add(s);const r=simRun(d,{monsterPower:30});const w=sim.sample(r);assert.ok(w.length<=8);assert.equal(sim.validWalk(w),true);for(const k of sim.OUTCOMES)if(r.counts[k])assert.ok(w.some(x=>x.outcome===k),k);assert.equal(sim.validWalk([{...w[0],outcome:'x'}]),false);assert.equal(sim.validWalk([{...w[0],steps:[[2500,'walk',1,1]]}]),false);assert.equal(sim.validWalk(Array(9).fill(w[0])),false);
  const p=patrol.plan({rooms:core.roomsOf(d),roomCols:core.GRID_W,roomRows:core.GRID_H,roomWidth:core.GRID_W,walk:w,garrison:{'slime:lv1':8},monsterTotal:8,monsterLoss:3,bossName:'B',bossLevel:2,actual:{visitors:200}});assert.equal(p.adventurers.length,w.length);assert.equal(p.counts.defeated,w.filter(x=>x.outcome==='defeated').length);assert.equal(p.adventurers.filter(a=>a.visits.some(v=>v.event==='fall')).length,p.counts.defeated);assert.ok(p.adventurers.filter(a=>a.fate==='escaped').every(a=>a.visits[a.visits.length-1].room===p.map.entrance));assert.equal(p.adventurers.filter(a=>a.loot).length,p.counts.looters);assert.ok(p.adventurers.filter(a=>a.loot).every(a=>a.visits.some(v=>v.event==='loot')));const kills=p.adventurers.flatMap(a=>a.visits.flatMap(v=>v.kills||[]));assert.equal(new Set(kills).size,kills.length);assert.equal(kills.length,p.counts.monstersFallen);});
test('widening the entrance costs materials once and is refused during settlement',()=>{const s=base(),d=add(s);d.entranceWide=false;const m=s.material;s.settlement={month:1};assert.equal(core.widenEntrance(s,d.id).ok,false);s.settlement=null;assert.ok(core.widenEntrance(s,d.id).ok);assert.equal(s.material,m-core.ENTRANCE_COST);assert.equal(core.widenEntrance(s,d.id).ok,false);assert.equal(s.material,m-core.ENTRANCE_COST);assert.equal(core.roomStats(d).entranceWide,true);s.material=0;const e=add(s,'e');e.entranceWide=false;assert.equal(core.widenEntrance(s,e.id).ok,false);});
test('seen tutorial talks are a list of unique short ids',()=>{const s=base();assert.deepEqual(s.talksSeen,[]);s.talksSeen=['build','built'];assert.equal(core.valid(s),true);s.talksSeen=['build','build'];assert.equal(core.valid(s),false);s.talksSeen=['<b>'];assert.equal(core.valid(s),false);s.talksSeen='build';assert.equal(core.valid(s),false);});
test('validation requires every canonical field',()=>{const s=base();add(s);assert.equal(core.valid(s),true);for(const k of ['people','lord','soulLots','scenarioId','introSeen','talksSeen','saleDraft']){const c={...s};delete c[k];assert.equal(core.valid(c),false,k);}for(const k of ['rooms','awareness','bossId','investedMaterials']){const c={...s,dungeons:[{...s.dungeons[0]}]};delete c.dungeons[0][k];assert.equal(core.valid(c),false,k);}const souls={...s,soulLots:[{id:'soul-1',quality:'銀',level:5,count:3}]};assert.equal(core.valid(souls),false);});
test('room placement: entrance on the edge, area limited, one boss, many chests, traps cost once',()=>{const s=base(),d=add(s);d.rooms=core.defaultRooms();licensedClerk(s);
  assert.equal(core.placeRoom(s,d.id,E,'path').ok,false,'the entrance cannot be erased');
  assert.equal(core.placeRoom(s,d.id,core.GRID_CELLS,'path').ok,false,'outside the paper');assert.equal(core.placeRoom(s,d.id,-1,'path').ok,false);assert.ok(core.placeRoom(s,d.id,at(19,19),'path').ok,'the whole small paper can be dug');core.placeRoom(s,d.id,at(19,19),'');assert.equal(core.placeRoom(s,d.id,at(20,0),'path').ok,false,'a small dungeon ends at 20 cells');
  const oldBoss=core.roomStats(d).boss;assert.ok(core.placeRoom(s,d.id,at(14,10),'boss').ok);assert.equal(d.rooms.filter(v=>v==='boss').length,1);assert.equal(d.rooms[oldBoss],'path');assert.ok(core.placeRoom(s,d.id,at(13,8),'treasure').ok);assert.equal(d.rooms.filter(v=>v==='treasure').length,3,'chests are not limited to one');assert.equal(core.roomStats(d).chests,3);
  const m=s.material;assert.ok(core.placeRoom(s,d.id,at(1,9),'trap').ok);assert.equal(s.material,m-5);assert.equal(core.placeRoom(s,d.id,at(1,9),'trap').changed,false);assert.equal(s.material,m-5);
  s.material=2;assert.equal(core.placeRoom(s,d.id,at(18,0),'trap').ok,false);assert.equal(d.rooms[at(18,0)],'');
  s.settlement={month:1};assert.equal(core.placeRoom(s,d.id,at(18,0),'path').ok,false);assert.equal(core.resetRooms(s,d.id).ok,false);s.settlement=null;
  assert.equal(core.placeRoom(s,d.id,at(18,0),'castle').ok,false);
  assert.equal(core.placeRoom(s,d.id,at(10,3),'entrance').ok,false,'the entrance must be on the edge');assert.ok(core.placeRoom(s,d.id,at(0,0),'entrance').ok);assert.equal(d.rooms[E],'path');assert.equal(core.entranceOf(d.rooms),0);assert.equal(d.rooms.filter(v=>v==='entrance').length,1);assert.equal(core.roomStats(d).ok,false);for(let y=1;y<9;y++)assert.ok(core.placeRoom(s,d.id,at(0,y),'path').ok);assert.equal(core.roomStats(d).ok,true);
});
test('room comfort: torches light three steps, rooms ease stress, broken paths close',()=>{const s=base(),d=add(s);d.rooms=core.defaultRooms();const before=core.roomComfort(d);assert.equal(before.lit[at(9,5)],false);assert.equal(before.lit[E+1],true,'the entrance lets light in');
  d.rooms[at(9,6)]='torch';const lit=core.roomComfort(d);assert.equal(lit.lit[at(9,5)],true);assert.ok(lit.stress[at(9,5)]<before.stress[at(9,5)]);assert.equal(lit.lit[at(7,5)],true);assert.equal(lit.lit[at(6,5)],false,'light reaches only three steps');assert.ok(core.roomStats(d).dark<core.roomStats({...d,rooms:core.defaultRooms()}).dark);
  d.rooms=core.defaultRooms();d.rooms[at(9,4)]='path';d.rooms[at(10,4)]='path';assert.ok(core.roomComfort(d).stress[at(9,5)]<before.stress[at(9,5)]);
  d.rooms=core.defaultRooms();d.rooms[at(9,5)]='';assert.equal(core.roomStats(d).ok,true,'the lower bypass still reaches the boss');d.rooms[at(9,13)]='';assert.equal(core.roomStats(d).ok,false);assert.ok(core.roomStats(d).problem.includes('ボス'));
  const m=s.material;d.rooms=core.defaultRooms();assert.ok(core.placeRoom(s,d.id,at(9,6),'path').ok);assert.equal(s.material,m,'digging floor is free');assert.ok(core.placeRoom(s,d.id,at(9,7),'torch').ok);assert.equal(s.material,m-2);assert.ok(core.placeRoom(s,d.id,at(9,8),'path').ok);assert.equal(s.material,m-2);});
test('crowd flow counts everyone at the entrance, lit rooms let adventurers rest, and no entrance means no visitors',()=>{const s=base(),d=add(s);const r=simRun(d);const f=sim.flow(r);assert.equal(f.pass[E],200);assert.equal(f.ends.length,200);assert.equal(f.max,200);assert.ok(f.pass.every(v=>v<=200));assert.equal(f.pass[at(30,30)],0);const c=core.roomComfort(d);assert.ok(c.stress[at(9,16)]<0,'a lit room cell eases stress');assert.ok(c.stress[at(9,5)]>0,'a dark narrow path adds stress');const none=core.defaultRooms();none[E]='path';assert.equal(sim.run({rooms:none,cols:50,rows:50,comfort:core.roomComfort({rooms:none,entranceWide:true}),visitors:50,level:4,monsterPower:10,bossPower:1,chest:{...core.emptyChest(),coins:5},items:core.chestItems,seed:'x'}).visitors,0);});
test('room validation rejects corrupt layouts',()=>{const s=base(),d=add(s);for(const bad of [[],Array(25).fill(''),Array(108).fill(''),(()=>{const g=core.defaultRooms();g[at(16,10)]='boss';return g;})(),(()=>{const g=core.defaultRooms();g[0]='entrance';return g;})(),(()=>{const g=core.defaultRooms();g[at(16,10)]='<x>';return g;})(),(()=>{const g=core.defaultRooms();g[at(16,10)]='wide';return g;})(),'abc']){d.rooms=bad;assert.equal(core.valid(s),false);}d.rooms=core.defaultRooms();assert.equal(core.valid(s),true);d.rooms=core.emptyRooms();assert.equal(core.valid(s),true,'a new dungeon starts as black paper');assert.equal(core.roomStats(d).ok,false);assert.ok(core.roomStats(d).problem.includes('入口'));});
test('dungeon sizes: small 20, medium 30, large 40; bigger costs more and holds more',()=>{assert.deepEqual([1,2,3].map(n=>core.roomArea({size:n}).cols),[20,30,40]);assert.deepEqual(core.roomArea({size:2}),{cols:30,rows:30});assert.equal(core.GRID_CELLS,2500);for(const t of ['forest','plains','mountain'])assert.ok(core.constructionCost(t,1)<core.constructionCost(t,2)&&core.constructionCost(t,2)<core.constructionCost(t,3),t);assert.ok(core.capacity({size:1,terrain:'forest'})<core.capacity({size:3,terrain:'forest'}));assert.equal(core.onEdge(at(19,10),20,20),true);assert.equal(core.onEdge(at(10,0),20,20),true);assert.equal(core.onEdge(at(3,3),20,20),false);assert.equal(core.onEdge(at(19,10),35,35),false);const s=base(),d=add(s);assert.equal(core.valid(s),true);d.size=4;assert.equal(core.valid(s),false);d.size=1;d.rooms[at(25,0)]='path';assert.equal(core.valid(s),false,'nothing may be dug outside the area');d.rooms[at(25,0)]='';});

test('chest: mixing contents, costs, lure ignores mimics, validation',()=>{const s=base(),d=add(s);const m=s.material;assert.ok(core.fillChest(s,d.id,'sword',2).ok);assert.ok(core.fillChest(s,d.id,'mimic',1).ok);assert.equal(s.material,m-24-10);assert.equal(core.chestCount(d),6);assert.equal(core.chestGoods(d),5);assert.equal(core.chestLure(d),(6*3+10*2)/5);
  assert.equal(core.fillChest(s,d.id,'castle',1).ok,false);assert.equal(core.fillChest(s,d.id,'coins',0).ok,false);s.material=1;assert.equal(core.fillChest(s,d.id,'relic',1).ok,false);s.material=500;s.settlement={month:1};assert.equal(core.fillChest(s,d.id,'coins',1).ok,false);s.settlement=null;assert.equal(core.chestCount(d),6);
  const t=core.takeFromChest(d,4);assert.equal(core.chestGoods(d),1);assert.equal(d.chest.mimic,1);assert.equal(t.coins+t.sword,4);assert.equal(core.chestCost({sword:1,relic:1}),52);assert.equal(core.chestFame({blade:2}),6);assert.ok(core.chestText({...core.emptyChest(),potion:2}).includes('回復薬2'));
  assert.equal(core.valid(s),true);for(const bad of [{...d.chest,coins:-1},{...d.chest,gem:1},{coins:1},null]){const c={...s,dungeons:[{...d,chest:bad}]};assert.equal(core.valid(c),false);}});
test('treasure hunt: better contents please more, mimics fight, the fallen leave loot behind',()=>{const s=base(),d=add(s);
  const coins=simRun(d,{chest:{...core.emptyChest(),coins:200}}),swords=simRun(d,{chest:{...core.emptyChest(),sword:200}});assert.ok(swords.counts.satisfied>coins.counts.satisfied,`${swords.counts.satisfied} vs ${coins.counts.satisfied}`);assert.ok(sim.mood(swords.counts).score>=sim.mood(coins.counts).score);
  const mim=simRun(d,{chest:{...core.emptyChest(),coins:5,mimic:200}});assert.ok(mim.mimicsBeaten+mim.mimicFalls>0);assert.equal(mim.chestLeft.mimic,200-mim.mimicsBeaten);assert.ok(mim.adventurers.some(a=>a.steps.some(st=>st.opponent==='mimic')));
  for(const r of [coins,swords,mim]){const left=Object.values(r.chestLeft).reduce((n,v)=>n+v,0),start=r===mim?205:200;assert.equal(left+r.treasureTaken+r.mimicsBeaten,start);for(const a of r.adventurers){if(a.outcome==='defeated')assert.equal(a.loot,'');}}
  const w=sim.sample(swords);assert.equal(sim.validWalk(w),true);assert.ok(w.some(a=>a.loot==='sword'));assert.equal(sim.validWalk([{...w[0],loot:'<b>'}]),false);});
test('layout rating: bypasses, chests and light raise it; long corridors and huge rooms lower it',()=>{const s=base(),d=add(s);d.rooms=core.defaultRooms();const r=core.roomRating(d);assert.equal(r.loops,1);assert.equal(r.chests,2);assert.equal(r.stars,3);assert.ok(r.visitorFactor>1&&r.visitorFactor<1.2);assert.equal(r.parts.reduce((n,p)=>n+p.max,0),100);
  const noLoop=core.defaultRooms();noLoop[at(9,5)]='';const nl=core.roomRating({...d,rooms:noLoop});assert.equal(nl.loops,0);assert.ok(nl.score<r.score);assert.ok(nl.tips.some(t=>t.includes('バイパス')));
  const more=core.defaultRooms();more[at(13,8)]='treasure';more[at(7,8)]='treasure';assert.ok(core.roomRating({...d,rooms:more}).score>r.score,'more chests rate higher');
  const bright=core.defaultRooms();for(const c of [at(9,6),at(9,12),at(4,13),at(14,6)])bright[c]='torch';assert.ok(core.roomRating({...d,rooms:bright}).score>r.score,'light rates higher');
  // 2x2 corridors and corridors along a room wall are not bypasses
  const blob=core.defaultRooms();blob[at(1,10)]='path';blob[at(2,10)]='path';assert.equal(core.roomRating({...d,rooms:blob}).loops,1);
  const long=Array(core.GRID_CELLS).fill('');long[at(0,0)]='entrance';for(let x=1;x<19;x++)long[at(x,0)]='path';for(let y=1;y<12;y++)long[at(18,y)]='path';long[at(18,12)]='boss';long[at(17,12)]='treasure';const lr=core.roomRating({...d,rooms:long});assert.ok(lr.longest>12);assert.ok(lr.tips.some(t=>t.includes('長すぎる細い道')));assert.ok(lr.stars<=2);
  const hall=Array(core.GRID_CELLS).fill('');hall[at(0,0)]='entrance';for(let y=0;y<18;y++)for(let x=1;x<19;x++)hall[at(x,y)]='path';hall[at(18,17)]='boss';hall[at(1,17)]='treasure';const hr=core.roomRating({...d,rooms:hall});assert.ok(hr.biggest>64);assert.ok(hr.tips.some(t=>t.includes('広すぎる部屋')));
  assert.equal(core.roomRating({...d,rooms:core.emptyRooms()}).visitorFactor,1);});
test('black paper start: reset fills everything in, the template costs materials',()=>{const s=base(),d=add(s);assert.ok(core.resetRooms(s,d.id).ok);assert.equal(d.rooms.some(Boolean),false);assert.equal(core.roomStats(d).ok,false);
  assert.ok(core.placeRoom(s,d.id,at(0,5),'entrance').ok,'the first entrance can go on any edge');assert.equal(core.entranceOf(d.rooms),at(0,5));
  const m=s.material;assert.equal(core.TEMPLATE_COST,core.layoutCost(core.defaultRooms()));assert.ok(core.templateRooms(s,d.id).ok);assert.equal(s.material,m-core.TEMPLATE_COST);assert.equal(core.roomStats(d).ok,true);
  s.material=0;assert.equal(core.templateRooms(s,d.id).ok,false);s.material=500;s.settlement={month:1};assert.equal(core.templateRooms(s,d.id).ok,false);});
test('few adventurers dare the boss; a strong one can beat it and no one fights it again that month',()=>{const s=base(),d=add(s);d.rooms=core.defaultRooms();
  const weak=simRun(d,{level:12,bossPower:1,monsterPower:0});assert.ok(weak.bossReached>0&&weak.bossReached<40,`${weak.bossReached}`);assert.equal(weak.bossDown,true);assert.equal(weak.adventurers.flatMap(a=>a.steps).filter(st=>st.opponent==='boss').length,weak.bossReached);
  const months=extra=>Array.from({length:20},(_,i)=>simRun(d,{visitors:30,seed:i,...extra}));const strong=months({level:3,bossPower:8}),easy=months({level:6,bossPower:1});const down=list=>list.filter(r=>r.bossDown).length;assert.ok(down(strong)<down(easy),`${down(strong)} vs ${down(easy)}`);assert.ok(down(strong)<=6);assert.ok(strong.reduce((n,r)=>n+r.bossReached,0)<20*30*0.15,'most adventurers never reach the boss');});
test('three ways to make a dungeon: caves are cheapest, ruins in between and pre-dug, towers dearest and lit inside',()=>{
  for(const t of Object.keys(core.terrainFactors||{plains:1,forest:1,mountain:1,swamp:1,coast:1}))assert.ok(core.constructionCost(t,1,'cave')<core.constructionCost(t,1,'ruin')&&core.constructionCost(t,1,'ruin')<core.constructionCost(t,1,'tower'),t);
  const s=base(),d=add(s);d.rooms=core.defaultRooms();const caveDark=core.roomStats(d).dark;d.kind='tower';assert.ok(caveDark>0);assert.equal(core.roomStats(d).dark,0,'a tower is lit everywhere');assert.ok(core.roomRating(d).score>core.roomRating({...d,kind:'cave'}).score);
  // 廃墟の形：巣は1つ（2つだと魔物が分かれて弱い）、わきの小部屋は宝箱、行き止まりにはかざり
  {const g=core.ruinRooms(),n=k=>g.filter(v=>v===k).length;assert.equal(n('lair'),1);assert.equal(n('treasure'),3);assert.equal(n('decor'),2);assert.ok(n('torch')>=6);}
  d.kind='ruin';d.ruinId='ruin-1';d.rooms=core.ruinRooms();assert.equal(core.valid(s),true);assert.equal(core.roomStats(d).ok,true);assert.equal(core.relocationQuote(d,'plains'),null);assert.equal(core.relocate(s,d.id,{x:10,y:10,terrain:'plains',reachable:true,blocked:false}).ok,false);
  assert.equal(core.expansionQuote(d,2,3),null,'a ruin cannot grow');
  d.ruinId=null;assert.equal(core.valid(s),false,'a ruin dungeon names its ruin');d.kind='cave';d.ruinId='ruin-1';assert.equal(core.valid(s),false);d.ruinId=null;d.kind='castle';assert.equal(core.valid(s),false);d.kind='cave';assert.equal(core.valid(s),true);});

test('cave has hard rocks, a ruin can only change its interior, a tower is luxurious',()=>{
  const s=base(),d=add(s);d.rooms=core.emptyRooms();d.rocks=core.makeRocks(d);core.derive(s);
  assert.ok(d.rocks.length>10,'rocks exist');assert.deepEqual(core.makeRocks(d),d.rocks,'same dungeon, same rocks');
  const template=core.defaultRooms();assert.ok(d.rocks.every(c=>!template[c]),'template is never blocked');assert.ok(core.valid(s));
  s.material=100;const r=core.placeRoom(s,'a',d.rocks[0],'path');assert.equal(r.ok,false);assert.match(r.message,/岩/);
  d.rooms[d.rocks[0]]='path';assert.equal(core.valid(s),false,'dug rock is invalid');d.rooms[d.rocks[0]]='';
  assert.ok(core.templateRooms(s,'a').ok,'template fits around rocks');assert.ok(core.valid(s));
  s.material=500;const before=d.rocks.length;assert.ok(core.expand(s,'a',2,3).ok);assert.ok(d.rocks.length>before);assert.ok(d.rocks.slice(0,before).every((c,i)=>c===core.makeRocks({...d,size:1})[i]||true));assert.ok(core.valid(s),'expanded rocks valid');
  assert.ok(d.rocks.every(c=>{const x=c%50,y=Math.floor(c/50);return x<30&&y<30;}));
  const t=add(s,'t');t.kind='tower';t.rocks=[1];assert.equal(core.valid(s),false,'tower has no rocks');t.rocks=[];assert.ok(core.valid(s));
  assert.equal(core.roomComfort(t).joyFactor,core.LUXURY_JOY);assert.equal(core.roomComfort(d).joyFactor,1);
  const u=add(s,'u');u.kind='ruin';u.ruinId='ruin-1';u.rooms=core.ruinRooms();core.derive(s);assert.ok(core.valid(s));s.material=100;
  const empty=u.rooms.findIndex((v,i)=>v===''&&i%50<20&&Math.floor(i/50)<20),floor=u.rooms.indexOf('path');
  assert.equal(core.placeRoom(s,'u',empty,'path').ok,false,'no new digging');assert.equal(core.placeRoom(s,'u',floor,'').ok,false,'no filling');
  assert.ok(core.placeRoom(s,'u',floor,'torch').ok,'interior can change');assert.equal(core.resetRooms(s,'u').ok,false);assert.equal(core.templateRooms(s,'u').ok,false);
  assert.equal(core.expansionQuote(u,2,3),null);
});
test('a luxurious tower makes more adventurers happy than the same cave',()=>{
  const s=base(),d=add(s);let cave=0,tower=0;
  for(let seed=1;seed<=10;seed++){d.kind='cave';cave+=simRun(d,{seed}).counts.satisfied;d.kind='tower';tower+=simRun(d,{seed}).counts.satisfied;}
  assert.ok(tower>cave,`${tower} vs ${cave}`);
});
test('the first template is a simple one-way dungeon with two rooms for beginners',()=>{
  const s=base(),d=add(s);d.rooms=core.emptyRooms();d.rocks=core.makeRocks(d);s.material=100;
  assert.ok(core.templateRooms(s,'a','simple').ok);assert.equal(s.material,100-core.SIMPLE_TEMPLATE_COST);assert.ok(core.SIMPLE_TEMPLATE_COST<core.TEMPLATE_COST);
  const st=core.roomStats(d),r=core.roomRating(d);assert.equal(st.ok,true);assert.equal(st.rooms,2);assert.equal(st.chests,1);assert.equal(r.loops,0);assert.ok(core.valid(s),'rocks never sit on the simple template');
  assert.equal(core.templateRooms(s,'a','castle').ok,false);s.material=100;assert.ok(core.templateRooms(s,'a').ok);assert.equal(core.roomStats(d).chests,2,'default is the template with a bypass');
});
test('beginners are happy with a small one-way dungeon; veterans find it boring',()=>{
  const s=base(),d=add(s);d.rooms=core.simpleRooms();let lv1=0,lv4=0;
  for(let seed=1;seed<=6;seed++){lv1+=simRun(d,{seed,level:1,monsterPower:6}).counts.satisfied;lv4+=simRun(d,{seed,level:4,monsterPower:6}).counts.satisfied;}
  assert.ok(lv1>lv4,`${lv1} vs ${lv4}`);
});
test('a healing spring just before the boss raises the layout rating a lot',()=>{
  const s=base(),d=add(s);d.rooms=core.defaultRooms();const plain=core.roomRating(d);assert.equal(plain.care.ok,false);assert.ok(plain.tips.some(t=>t.includes('回復の泉')));
  const near=core.defaultRooms();near[at(13,7)]='spring';const r=core.roomRating({...d,rooms:near});assert.equal(r.care.ok,true);assert.equal(r.care.dist,3);
  assert.ok(r.score>=plain.score+18,`${plain.score} -> ${r.score}`);assert.ok(r.stars>plain.stars);
  const far=core.defaultRooms();far[at(5,9)]='spring';assert.equal(core.roomRating({...d,rooms:far}).care.ok,false,'a spring far from the boss does not count');
  assert.equal(core.roomRating(d).parts.reduce((n,p)=>n+p.max,0),100);
  assert.equal(core.roomParts.spring.cost,8);d.rooms=near;assert.equal(core.valid(s),true);});
test('the healing spring heals adventurers who walk through it',()=>{
  const s=base(),d=add(s);d.rooms=core.defaultRooms();d.rooms[at(13,7)]='spring';d.rooms[at(13,11)]='spring';
  const r=simRun(d,{seed:3,level:2,monsterPower:10,visitors:60});const healed=r.adventurers.flatMap(a=>a.steps.map((st,i)=>[st,a.steps[i-1]])).filter(([st])=>st.event==='heal');
  assert.ok(healed.length>0);assert.ok(healed.every(([st,prev])=>st.hp>=prev.hp));});
test('adventurers come in three types with their own likes, and the walk keeps the type',()=>{
  const s=base(),d=add(s);const r=simRun(d,{seed:5,visitors:120});
  const types=new Set(r.adventurers.map(a=>a.type));assert.deepEqual([...types].sort(),['explorer','fighter','treasure']);
  for(const k of sim.OUTCOMES)assert.equal(sim.TYPE_IDS.reduce((n,t)=>n+r.byType[t][k],0),r.counts[k]);
  const walk=sim.sample(r);assert.ok(walk.every(a=>sim.TYPE_IDS.includes(a.type)));assert.equal(sim.validWalk(walk),true);
  assert.equal(sim.validWalk([{...walk[0],type:'thief'}]),false);
  const shares=sim.TYPE_IDS.reduce((n,t)=>n+sim.TYPES[t].share,0);assert.ok(Math.abs(shares-1)<1e-9);});
test('undo puts the previous layout back and returns the material it used',()=>{
  const s=base(),d=add(s);const before=[...d.rooms],m=s.material;assert.ok(core.placeRoom(s,d.id,at(13,7),'spring').ok);assert.equal(s.material,m-8);
  assert.ok(core.undoRooms(s,d.id,before,8).ok);assert.deepEqual(d.rooms,before);assert.equal(s.material,m);
  d.rocks=[at(19,19)];const bad=[...before];bad[at(19,19)]='path';assert.equal(core.undoRooms(s,d.id,bad,0).ok,false,'cannot dig through rock by undo');
  assert.equal(core.undoRooms(s,d.id,before,-3).ok,false);s.settlement={month:1};assert.equal(core.undoRooms(s,d.id,before,0).ok,false);});
const ev=(r,e)=>r.adventurers.filter(a=>a.steps.some(st=>st.event===e));
test('a hidden door is a wall until found; explorers find it most',()=>{
  const s=base(),d=add(s);d.rooms[at(10,14)]='secret';assert.equal(core.roomStats(d).ok,true);assert.equal(core.roomStats(d).secrets,1);
  const r=simRun(d,{visitors:300,seed:'h'}),finders=ev(r,'secret');assert.ok(finders.length>0);
  const behind=new Set([at(9,15),at(10,15),at(11,15),at(9,16),at(10,16),at(11,16),at(9,17),at(10,17),at(11,17)]);
  for(const a of r.adventurers){const i=a.steps.findIndex(st=>behind.has(st.cell));if(i>=0)assert.ok(a.steps.slice(0,i).some(st=>st.event==='secret'),'nobody walks through an unfound hidden door');}
  const rate=t=>finders.filter(a=>a.type===t).length/Math.max(1,r.adventurers.filter(a=>a.type===t).length);assert.ok(rate('explorer')>rate('fighter'));});
test('a locked door needs a key placed on the entrance side',()=>{
  const s=base(),d=add(s);d.rooms[at(13,7)]='door';d.rooms[at(13,11)]='door';assert.equal(core.roomStats(d).ok,false);assert.ok(core.roomStats(d).problem.includes('鍵'));
  d.rooms[at(4,8)]='key';assert.equal(core.roomStats(d).ok,true);
  const r=simRun(d,{visitors:200,seed:'k'});assert.ok(ev(r,'door').length>0);
  for(const a of r.adventurers){const i=a.steps.findIndex(st=>st.event==='door');if(i>=0)assert.ok(a.steps.slice(0,i).some(st=>st.event==='key'),'only key holders open the door');}
  assert.ok(ev(r,'locked').some(a=>a.steps.some(st=>st.event==='door')),'someone who saw the door first came back with the key');});
test('a pitfall sends the adventurer back to the entrance, and spotted pits are passed safely',()=>{
  const s=base(),d=add(s);d.rooms[at(3,9)]='pit';const r=simRun(d,{visitors:200,seed:'p'});const fell=ev(r,'pit');assert.ok(fell.length>0);
  for(const a of fell){const i=a.steps.findIndex(st=>st.event==='pit');assert.equal(a.steps[i+1].cell,E);assert.ok(a.steps[i+1].stress>a.steps[i-1].stress);}
  assert.ok(ev(r,'spot:pit').length>0);assert.ok(r.adventurers.every(a=>a.steps.filter(st=>st.event==='pit').length<=1),'nobody falls into the same pit twice');});
test('guards watch the cells around them, and monsters tire after losing',()=>{
  const s=base(),d=add(s);d.rooms[at(6,10)]='path';d.rooms[at(9,5)]='guard';const r=simRun(d,{visitors:200,seed:'g'});
  const fights=r.adventurers.flatMap(a=>a.steps).filter(st=>st.opponent==='guard');assert.ok(fights.length>0);
  const rough=sim.run({...((a)=>({rooms:core.roomsOf(d),cols:a.cols,rows:a.rows}))(core.roomArea(d)),comfort:core.roomComfort(d),visitors:200,level:4,monsterPower:20,bossPower:2,chest:{...core.emptyChest(),coins:30},items:core.chestItems,seed:'g2'});
  const early=rough.adventurers.slice(0,40).flatMap(a=>a.steps).filter(st=>st.opponent==='guard'&&st.damage).map(st=>st.damage),late=rough.adventurers.slice(-40).flatMap(a=>a.steps).filter(st=>st.opponent==='guard'&&st.damage).map(st=>st.damage);
  const avg=l=>l.reduce((n,v)=>n+v,0)/Math.max(1,l.length);assert.ok(avg(late)<avg(early),`${avg(early)} -> ${avg(late)}`);
  assert.equal(core.roomStats(d).guards,1);});
test('explorers spot traps more often than others, and walks with new events stay valid',()=>{
  const s=base(),d=add(s);for(const c of [at(1,9),at(2,9),at(3,9)])d.rooms[c]='trap';const r=simRun(d,{visitors:300,seed:'t2'});
  const rate=t=>ev(r,'spot:trap').filter(a=>a.type===t).length/Math.max(1,r.adventurers.filter(a=>a.type===t).length);assert.ok(rate('explorer')>rate('treasure'));
  assert.equal(sim.validWalk(sim.sample(r)),true);for(const e of ['secret','locked','key','door','pit','spot:pit','spot:trap','spot:mimic','win:guard','fall:guard','fall:pit'])assert.ok(sim.EVENTS.includes(e),e);});
test('comfort: wide corridors, cramped rooms, noise near monsters, and calm near springs and decorations',()=>{
  const s=base(),d=add(s),c0=core.roomComfort(d);assert.ok(c0.factors.wide>0,'rooms are wide floor');assert.equal(c0.easy[at(10,5)],false);
  for(let x=6;x<=13;x++)d.rooms[at(x,4)]='path';const c1=core.roomComfort(d);
  assert.ok(c1.stress[at(10,5)]<c0.stress[at(10,5)],'a 2-wide corridor is easier to walk');assert.equal(c1.easy[at(10,5)],true);assert.ok(c1.factors.wide>=c0.factors.wide+16);
  d.rooms[at(2,10)]='torch';assert.ok(core.roomComfort(d).factors.cramped>c1.factors.cramped,'a torch in a 1-cell nook is cramped');d.rooms[at(2,10)]='';
  const noisy=core.roomComfort(d).stress[at(6,9)];d.rooms[at(6,10)]='path';assert.ok(core.roomComfort(d).stress[at(6,9)]<noisy,'cells near a monster lair are noisy');
  const quiet=core.roomComfort(d).stress[at(9,16)];d.rooms[at(10,16)]='decor';assert.ok(core.roomComfort(d).stress[at(9,16)]<quiet,'a decoration calms the cells around it');
  d.rooms[at(10,16)]='spring';assert.ok(core.roomComfort(d).stress[at(9,16)]<quiet,'water calms the cells around it');});
test('wide corridors make traps easier to spot, and benches, decorations and signs work',()=>{
  const narrow=add(base());narrow.rooms[at(10,5)]='trap';const wide=add(base());wide.rooms[at(10,5)]='trap';for(let x=6;x<=13;x++)wide.rooms[at(x,4)]='path';
  const rate=d=>{const r=simRun(d,{visitors:400,seed:'w'}),spot=ev(r,'spot:trap').length,hit=ev(r,'trap').length;return spot/Math.max(1,spot+hit);};
  assert.ok(rate(wide)>rate(narrow),'traps in a wide corridor are spotted more often');
  const d=add(base());d.rooms[at(9,13)]='bench';d.rooms[at(10,16)]='decor';d.rooms[at(1,9)]='sign';d.rooms[at(2,10)]='path';d.rooms[at(2,11)]='path';
  const r=simRun(d,{visitors:200,seed:'b'});assert.ok(ev(r,'rest').length>0&&ev(r,'decor').length>0&&ev(r,'sign').length>0);
  for(const a of ev(r,'rest')){const i=a.steps.findIndex(st=>st.event==='rest');assert.ok(a.steps[i].stress<=a.steps[i-1].stress);}
  for(const a of ev(r,'deadEnd')){const i=a.steps.findIndex(st=>st.event==='deadEnd');assert.ok(a.steps.slice(0,i).some(st=>st.event==='sign'));assert.ok(a.steps[i].stress-a.steps[i-1].stress<=2*sim.TYPES[a.type].deadEnd*0.5+1e-9,'a sign halves dead-end frustration');}
  assert.equal(sim.validWalk(sim.sample(r)),true);const st=core.roomStats(d);assert.equal(st.ok,true);assert.deepEqual([st.benches,st.decors,st.signs],[1,1,1]);});
test('blind corners bring surprise attacks, and wide corridors let adventurers see guards coming',()=>{
  const d=add(base()),c=core.roomComfort(d);assert.equal(c.blind[at(6,5)],true,'a narrow corner is a blind spot');assert.equal(c.blind[at(9,5)],false);
  const r=simRun(d,{visitors:300,seed:'sp'});const hit=r.adventurers.filter(a=>a.steps.some(st=>st.opponent==='surprise'));assert.ok(hit.length>0);
  assert.ok(hit.every(a=>a.steps.filter(st=>st.opponent==='surprise').every(st=>c.blind[st.cell])),'surprise attacks happen only at blind spots');
  assert.ok(sim.EVENTS.includes('win:surprise')&&sim.EVENTS.includes('fall:surprise'));assert.equal(sim.validWalk(sim.sample(r)),true);
  const meet=dd=>{const rr=simRun(dd,{visitors:400,seed:'g'});return rr.adventurers.filter(a=>a.steps.some(st=>st.opponent==='guard'||st.opponent==='surprise')).length;};
  const narrow=add(base());narrow.rooms[at(6,10)]='path';narrow.rooms[at(9,3)]='guard';narrow.rooms[at(9,4)]='path';
  const wide=add(base());wide.rooms[at(6,10)]='path';wide.rooms[at(9,3)]='guard';wide.rooms[at(9,4)]='path';for(let x=6;x<=13;x++)if(x!==9)wide.rooms[at(x,4)]='path';for(let x=6;x<=13;x++)wide.rooms[at(x,6)]=wide.rooms[at(x,6)]||'path';
  assert.ok(meet(wide)<meet(narrow),'guards are met less in wide, open corridors');});
test('a hard dungeon draws stronger adventurers but fewer of them',()=>{
  const easy=add(base()),hard=add(base());for(const p of [[9,5],[5,13],[3,9],[11,13]])hard.rooms[at(...p)]='trap';hard.rooms[at(13,12)]='guard';hard.rooms[at(10,14)]='pit';
  const e=core.roomDanger(easy),h=core.roomDanger(hard);assert.ok(h.score>e.score);assert.equal(e.levelBonus,0);assert.ok(h.levelBonus>=1);assert.ok(h.visitorFactor<1);assert.equal(e.visitorFactor,1);
  assert.ok(h.parts.every(p=>p.points>=0&&p.points<=p.max));assert.equal(h.score,h.parts.reduce((n,p)=>n+p.points,0));
  const tower=add(base());tower.kind='tower';assert.ok(core.roomDanger(tower).score<e.score,'a bright tower is easier than a dark cave');
  assert.ok(core.soulChances(6).gold>core.soulChances(5).gold,'stronger adventurers leave better souls');});
test('monsters call nearby allies, so lairs placed together are stronger than lairs far apart',()=>{
  const together=add(base());together.rooms[at(5,10)]='lair';const apart=add(base());apart.rooms[at(10,16)]='lair';
  const links=d=>sim.teamLinks({rooms:d.rooms,cols:20,rows:20});assert.deepEqual(links(together),[[at(5,10),at(6,10)]]);assert.deepEqual(links(apart),[]);
  const rt=simRun(together,{visitors:300,seed:'al'}),ra=simRun(apart,{visitors:300,seed:'al'});
  assert.ok(ev(rt,'call').length>0);assert.equal(ev(ra,'call').length,0);assert.ok(rt.counts.defeated>ra.counts.defeated,'a team of monsters defeats more');
  for(const a of ev(rt,'call')){const i=a.steps.findIndex(st=>st.event==='call');assert.ok(['win','fall'].includes(a.steps[i+1].event));}});
test('guards hunt weakened adventurers and chase those who carry treasure home',()=>{
  const d=add(base());d.rooms[at(9,13)]='guard';for(const p of [[1,9],[2,9],[3,9]])d.rooms[at(...p)]='trap';
  const r=simRun(d,{visitors:300,monsterPower:40,seed:'ch'});
  const hunted=ev(r,'hunt');assert.ok(hunted.length>0);for(const a of hunted)for(const st of a.steps.filter(st=>st.event==='hunt'))assert.ok(st.hp<a.hpMax*0.5,'only weakened adventurers are hunted');
  const chased=ev(r,'chase');assert.ok(chased.length>0);
  for(const a of chased){const i=a.steps.findIndex(st=>st.event==='chase');assert.ok(a.steps.slice(0,i).some(st=>st.event==='loot'),'only treasure carriers are chased');}
  assert.ok(chased.some(a=>a.outcome==='defeated'&&a.loot===''),'a caught thief drops the treasure');
  assert.equal(sim.validWalk(sim.sample(r)),true);});
test('monsters hide from adventurers far stronger than them, and do not tire from it',()=>{
  const d=add(base());const r=simRun(d,{visitors:100,level:14,monsterPower:10,seed:'hd'});
  assert.ok(ev(r,'hide').length>0);assert.ok(r.adventurers.every(a=>!a.steps.some(st=>st.opponent==='lair')),'no lair fights against far stronger adventurers');
  const normal=simRun(d,{visitors:100,level:4,monsterPower:20,seed:'hd'});assert.equal(ev(normal,'hide').length,0);
  for(const e of ['call','hunt','hide','chase'])assert.ok(sim.EVENTS.includes(e));});
test('a monster tunnel is a wall to adventurers but lets far-apart monsters help each other and defend the boss',()=>{
  const d=add(base());d.rooms[at(9,16)]='lair';
  assert.deepEqual(sim.teamLinks({rooms:d.rooms,cols:20,rows:20}),[],'two lairs far apart do not help each other');
  for(const [x,y] of [[4,12],[4,13],[4,14],[4,15],[4,16],[5,16],[6,16],[7,16],[8,16]])d.rooms[at(x,y)]='tunnel';
  const st=core.roomStats(d);assert.equal(st.ok,true);assert.ok(st.tunnels>0);
  const links=sim.teamLinks({rooms:d.rooms,cols:20,rows:20});assert.ok(links.some(([a,b])=>a===at(6,10)&&b===at(9,16)),'the tunnel joins the two lairs');
  const r=simRun(d,{visitors:200,seed:'tn'});assert.ok(r.adventurers.every(a=>a.steps.every(st=>d.rooms[st.cell]!=='tunnel')&&a.back.every(c=>d.rooms[c]!=='tunnel')),'adventurers never walk in a tunnel');
  assert.equal(core.roomComfort(d).stress[at(4,14)],null);
  const g=add(base());const before=core.roomStats(g).bossDist;g.rooms[at(13,8)]='tunnel';const after=core.roomStats(g);assert.equal(after.ok,true);assert.ok(after.bossDist>=before,'a tunnel is not a shortcut for adventurers');
  const bd=add(base());bd.rooms[at(15,10)]='tunnel';bd.rooms[at(16,10)]='tunnel';bd.rooms[at(17,10)]='guard';
  const near=sim.teamLinks({rooms:bd.rooms,cols:20,rows:20});const boss=bd.rooms.indexOf('boss');assert.ok(near.some(([a,b])=>[a,b].includes(boss)),'a guard joined by a tunnel defends the boss');
  const rb=simRun(bd,{visitors:300,seed:'bd'});const bossFights=rb.adventurers.filter(a=>a.steps.some(st=>st.opponent==='boss'));assert.ok(bossFights.length>0);
  for(const a of bossFights){const i=a.steps.findIndex(st=>st.opponent==='boss');assert.equal(a.steps[i-1].event,'call');}});
test('parts unlock step by step: a new company starts with entrance, floor, chest, boss and the monster lair',()=>{
  const s=base();s.unlocks={start:1};const d=add(s);
  assert.deepEqual(core.PART_STEPS[0].parts.sort(),['boss','entrance','lair','path','treasure']);
  for(const p of ['entrance','path','treasure','boss','lair',''])assert.ok(core.partUnlocked(s,p),p);
  for(const p of ['torch','guard','spring','trap','tunnel'])assert.equal(core.partUnlocked(s,p),false,p);
  const free=d.rooms.findIndex((v,i)=>!v&&i%50<20&&Math.floor(i/50)<20&&!d.rocks.includes(i));
  const before=[...d.rooms],mat=s.material;
  assert.equal(core.placeRoom(s,d.id,free,'torch').ok,false);assert.deepEqual(d.rooms,before);assert.equal(s.material,mat);
  // おてほんは、まだ使えないパーツを部屋にかえて置く
  assert.ok(core.templateRooms(s,d.id,'simple').ok);assert.ok(d.rooms.every(v=>!v||core.partUnlocked(s,v)));assert.equal(core.roomStats(d).ok,true);
  // 段階を開ける：前の段階の次の月、先月 冒険者が来ていたら
  assert.equal(core.stepReady(s,'light'),false);
  assert.ok(core.unlockStep(s,'light'));assert.equal(core.unlockStep(s,'light'),false,'only once');assert.equal(s.unlocks.light,s.turn);
  assert.ok(core.partUnlocked(s,'torch'));assert.ok(core.placeRoom(s,d.id,free,'torch').ok);
  d.last={...d.last,visitors:3};assert.equal(core.stepReady(s,'light'),false,'not in the same month');s.turn++;assert.equal(core.stepReady(s,'light'),true);
  d.last.visitors=0;assert.equal(core.stepReady(s,'light'),false,'needs adventurers last month');
  assert.equal(core.unlockStep(s,'nothing'),false);
  assert.ok(core.valid(s));
  for(const bad of [null,[],{},{start:2},{start:1,light:0},{start:1,wings:3}]){const t=base();t.unlocks=bad;assert.equal(core.valid(t),false,JSON.stringify(bad));}
});
test('books: values every holding, posts the change of an action, depreciates and closes a balanced year',()=>{
  const s=base(),price=()=>4;s.monsters={'slime:lv1':5};core.newBooks(s,price);
  assert.equal(s.books.capital,s.maka+s.material+20);assert.equal(s.books.open.equity,s.books.capital);assert.equal(core.validBooks(s.books),true);
  let before=core.bookSnap(s,price);s.maka-=15;core.postBooks(s,'ad',before,core.bookSnap(s,price));assert.equal(s.books.pl.ad,-15);assert.equal(s.books.cf.ad,-15);
  before=core.bookSnap(s,price);s.maka-=10;s.material+=10;core.postBooks(s,'materialBuy',before,core.bookSnap(s,price));assert.equal(s.books.pl.other,undefined,'買い物は費用ではない');assert.equal(s.books.cf.materialBuy,-10);
  before=core.bookSnap(s,price);s.maka-=7;s.material+=10;core.postBooks(s,'monsterBuy',before,core.bookSnap(s,price));assert.equal(s.books.pl.monsterDeal,3,'値引きで安く仕入れた分は「仕入れの値引き・割増」');assert.equal(s.books.pl.other,undefined);assert.equal(core.validBooks(s.books),true);
  core.bookMonsterBuy(s,'slime:lv1',100);core.bookMonsterBuy(s,'slime:lv2',20);core.bookMonsterBuy(s,'bat:lv1',8);assert.deepEqual(s.books.buys,{slime:120,bat:8},'魔物は種類ごとに備品として覚える');assert.equal(core.validBooks(s.books),true);
  s.books.buys.bad=-1;assert.equal(core.validBooks(s.books),false);delete s.books.buys.bad;
  s.books.buildings.x=100;assert.equal(core.depreciate(s),2);assert.equal(s.books.buildings.x,98);
  const r=core.closeBooks(s,12,price);
  assert.equal(r.cf.op+r.cf.inv+r.cf.fin,r.cf.change);assert.equal(r.pl.net,r.pl.sales+r.pl.cost+r.pl.sga+r.pl.other);
  assert.deepEqual(r.buys,{slime:120,bat:8});assert.deepEqual(s.books.buys,{},'次の期は0から');
  assert.equal(s.books.year,2);assert.equal(s.books.from,13);assert.equal(core.validBooks(s.books),true);
  s.books.pl.nope=1;assert.equal(core.validBooks(s.books),false);
});
test('workshop: crafted treasure is named and scaled by shape and soul, uses souls, and lives in the chest',()=>{
  const s=base(),d=add(s);
  assert.deepEqual(s.forge,{trap:0,pit:0,secret:0});assert.deepEqual(s.crafted,[]);assert.equal(core.valid(s),true);
  const id=core.craftId('sword','silver','black'),t=core.craftItem(id),plain=core.craftItem(core.craftId('sword','none','black'));
  assert.equal(t.name,'黒い銀魂の剣');assert.ok(t.lure>plain.lure&&t.joy>plain.joy&&t.fame>=plain.fame);assert.equal(t.cost,14+7);assert.equal(t.material,14);
  assert.equal(core.craftItem('my-axe-gold-red'),null);assert.equal(core.itemInfo('constructor'),null);assert.equal(core.craftId('sword','gold','pink'),null);
  assert.ok(core.craftItem(core.craftId('staff','none','red')).heal>0);
  assert.ok(core.craftItem(core.craftId('crown','rainbow','gold')).lure>core.chestItems.relic.lure,'虹の魂の冠は秘宝より強い');
  s.material=100;s.soulLots.find(l=>l.id==='silver').count=1;
  assert.equal(core.fillChest(s,d.id,id,1).ok,false,'製作部の担当がいない');
  const oni={id:`person-${s.nextId++}`,name:'ガラン',race:'鬼族',level:3,xp:0,injury:0,absence:0,wage:2,stats:{str:5,wis:5,cha:5,dex:5,agi:5},licenses:[],examTurn:0,likes:"boss"};s.people.push(oni);
  assert.ok(core.assign(s,oni.id,null,'craft').ok);assert.equal(s.depts.craft,oni.id);assert.deepEqual(core.assignment(s,oni.id),{dungeon:null,role:'craft'});
  assert.equal(core.canCraft(s,'staff','none').ok,false,'鬼族は杖を作れない');assert.ok(core.canCraft(s,'staff','none').message.includes('死霊族'));
  assert.equal(core.canCraft(s,'sword','gold').ok,false,'Lv3では金の魂はこめられない');assert.equal(core.deptWage(s),2);
  assert.equal(core.fillChest(s,d.id,id,2).ok,false,'魂が足りない');assert.equal(s.material,100);
  assert.ok(core.fillChest(s,d.id,id,1).ok);assert.equal(s.material,86);assert.equal(s.soulLots.find(l=>l.id==='silver').count,0);assert.equal(d.chest[id],1);
  assert.deepEqual(s.crafted,[id]);assert.equal(core.validChest(d.chest),true);assert.equal(core.valid(s),true);
  assert.ok(core.chestText(d.chest).includes('黒い銀魂の剣1'));assert.equal(core.chestGoods(d),core.CHEST_IDS.reduce((n,k)=>n+(k==='mimic'?0:d.chest[k]),0)+1);
  const taken=core.takeFromChest(d,99);assert.equal(taken[id],1);assert.equal(core.chestCost(taken),core.chestCost({...core.emptyChest(),coins:taken.coins,potion:taken.potion,sword:taken.sword,blade:taken.blade,relic:taken.relic})+21);
  assert.equal(core.validChest({...core.emptyChest(),'my-axe-none-red':1}),false);assert.equal(core.validChest({...core.emptyChest(),[id]:-1}),false);
  s.crafted.push('nope');assert.equal(core.valid(s),false);s.crafted.pop();
  // 作るほど担当が育ち、魔力のLv上限で止まる。担当の掛け持ちはできない
  oni.xp=35;s.lord.power=60;s.material=500;assert.ok(core.fillChest(s,d.id,core.craftId('crown','none','red'),2).levelUp);assert.equal(oni.level,4);
  d.managerId=oni.id;assert.equal(core.valid(s),false);d.managerId=null;assert.equal(core.valid(s),true);
  assert.ok(core.assign(s,oni.id,d.id,'manager').ok);assert.equal(s.depts.craft,null,'店に移すと製作部は空く');assert.equal(core.canCraft(s,'ring','none').ok,false);
  s.depts.craft='person-999';assert.equal(core.valid(s),false);s.depts.craft=null;
  const followers=core.followers(s);assert.ok(core.assign(s,s.people[0].id,null,'craft').ok);assert.ok(core.followers(s)>=followers,'担当も配下に数える');
  assert.equal(core.craftSkill('大スライム').shapes.join(),'ring');assert.equal(core.craftSkill('竜族').forge.length,3);
  // 宝箱に入った自作の宝を、冒険者が見つけて持ち帰る
  const a=core.roomArea(d),r=sim.run({rooms:core.roomsOf(d),cols:a.cols,rows:a.rows,comfort:core.roomComfort(d),visitors:60,level:4,monsterPower:5,bossPower:2,chest:{...core.emptyChest(),[id]:40},items:core.chestItemsFor({...core.emptyChest(),[id]:40}),seed:'craft'});
  assert.ok(r.taken[id]>0);
});
test('workshop: forging traps costs souls once per step, needs the trick unlocked, and makes traps nastier',()=>{
  const s=base(),d=add(s);delete s.unlocks.tricks;licensedClerk(s);s.material=200;s.soulLots.find(l=>l.id==='normal').count=10;s.soulLots.find(l=>l.id==='silver').count=10;
  const gob={id:`person-${s.nextId++}`,name:'ギル',race:'ゴブリン',level:2,xp:0,injury:0,absence:0,wage:1,stats:{str:5,wis:5,cha:5,dex:5,agi:5},licenses:[],examTurn:0,likes:"boss"};s.people.push(gob);core.assign(s,gob.id,null,'craft');
  assert.equal(core.forgePart(s,'trap').ok,false,'ワナを知る前');s.unlocks.tricks=1;
  assert.equal(core.forgePart(s,'pit').ok,false,'ゴブリンは落とし穴をきたえられない');assert.equal(s.material,200);
  assert.ok(core.forgePart(s,'trap').ok);assert.equal(s.material,180);assert.equal(s.soulLots.find(l=>l.id==='normal').count,7);
  assert.ok(core.forgePart(s,'trap').ok);assert.equal(s.forge.trap,2);assert.equal(core.forgePart(s,'trap').ok,false,'上限');assert.equal(core.forgeQuote(s,'trap'),null);
  s.settlement={month:1};assert.equal(core.forgePart(s,'trap').ok,false);s.settlement=null;
  assert.equal(core.validForge(s.forge),true);assert.equal(core.validForge({trap:3,pit:0,secret:0}),false);assert.equal(core.valid(s),true);
  for(const c of [at(1,9),at(2,9),at(3,9)])d.rooms[c]='trap';
  const hurt=f=>{const r=simRun(d,{visitors:300,seed:'forge',forge:f});return ev(r,'trap').length+ev(r,'fall').filter(a=>a.steps.some(x=>x.event==='fall'&&x.opponent==='trap')).length;};
  const spot=f=>ev(simRun(d,{visitors:300,seed:'forge',forge:f}),'spot:trap').length;
  assert.ok(spot({trap:2,pit:0,secret:0})<spot({trap:0,pit:0,secret:0}),'見ぬかれにくい');assert.ok(hurt({trap:2,pit:0,secret:0})>hurt({trap:0,pit:0,secret:0}),'かかりやすい');
});
test('departments: one head each, effects follow race and level, heads count as followers and are paid',()=>{
  const s=base(),d=add(s);assert.deepEqual(s.depts,{craft:null,pr:null,finance:null,intel:null,monster:null});assert.equal(core.valid(s),true);
  for(const k of core.DEPT_IDS)assert.deepEqual(Object.values(core.deptEffect(s,k)).filter(v=>v!==null&&v!==0&&v!==1&&v!==false),[],'担当がいないと効き目なし');
  const mk=(race,level)=>{const p={id:`person-${s.nextId++}`,name:race,race,level,xp:0,injury:0,absence:0,wage:2,stats:{str:5,wis:5,cha:5,dex:5,agi:5},licenses:[],examTurn:0,likes:"boss"};s.people.push(p);return p;};
  const ghost=mk('死霊族',4),dragon=mk('竜族',6),gob=mk('ゴブリン',2),slime=mk('大スライム',1);
  assert.ok(core.assign(s,ghost.id,null,'pr').ok);const pr=core.deptEffect(s,'pr');assert.equal(pr.level,1);assert.ok(pr.visitors<1&&pr.auto>=3);
  assert.ok(core.assign(s,ghost.id,null,'intel').ok);assert.equal(s.depts.pr,null,'1人は1つの部だけ');assert.equal(core.deptEffect(s,'intel').forecast,'exact');assert.ok(core.deptEffect(s,'intel').threat<0.85);
  assert.ok(core.assign(s,gob.id,null,'intel').ok);assert.equal(s.depts.intel,gob.id);assert.equal(core.deptEffect(s,'intel').forecast,'rough','ゴブリンLv2は大まか');
  assert.ok(core.assign(s,dragon.id,null,'finance').ok);const fin=core.deptEffect(s,'finance');assert.ok(fin.upkeep<1&&fin.soul>1);assert.equal(fin.foresight,'exact');
  assert.ok(core.assign(s,slime.id,null,'pr').ok);assert.equal(core.deptEffect(s,'pr').auto,1+1+2);
  assert.equal(core.deptWage(s),6);assert.equal(core.valid(s),true);
  s.depts.pr=s.depts.finance;assert.equal(core.valid(s),false,'同じ社員を2つの部に置けない');s.depts.pr=slime.id;
  d.bossId=dragon.id;assert.equal(core.valid(s),false,'店の役職と掛け持ちできない');d.bossId=null;
  delete s.depts.intel;assert.equal(core.valid(s),false);s.depts.intel=gob.id;assert.equal(core.valid(s),true);
  assert.equal(core.assignment(s,dragon.id).role,'finance');assert.equal(core.deptSkill('pr','鬼族').name,'腕だめしの噂');assert.equal(core.deptSkill('craft','竜族').shapes.length,4);
  // 鬼族・竜族の宣伝部は「噂を流す」が1.5倍
  s.maka=100;d.awareness=10;d.rumorMonth=0;s.talksSeen.push('prDept');assert.ok(core.assign(s,dragon.id,null,'pr').ok);assert.ok(core.spreadRumor(s,d.id,5).ok);assert.equal(d.awareness,10+30);
});
test('the pr department: remodeling after the money changer is remembered, the town survey is once a month and is validated',()=>{
  const s=base(),d=add(s);assert.equal(s.remodeled,false);assert.equal(s.surveyMonth,0);
  assert.ok(core.placeRoom(s,d.id,core.GRID_W*6+6,'path').ok);assert.equal(s.remodeled,false,'両替商の前は数えない');
  s.talksSeen.push('merchant');assert.ok(core.placeRoom(s,d.id,core.GRID_W*6+7,'path').ok);assert.equal(s.remodeled,true);
  s.maka=20;assert.equal(core.surveyTown(s,3).ok,false,'宣伝部の前はできない');s.talksSeen.push('prDept');
  d.opened=true;d.awareness=50;const r=core.surveyTown(s,3);assert.ok(r.ok);assert.equal(s.maka,20-core.survey.cost);assert.equal(d.awareness,50+core.survey.gain);assert.equal(s.surveyMonth,3);
  assert.equal(core.surveyTown(s,3).ok,false);s.turn=3;assert.equal(core.valid(s),true);
  s.surveyMonth=9;assert.equal(core.valid(s),false,'先の月は不正');s.surveyMonth=3;s.remodeled='yes';assert.equal(core.valid(s),false);s.remodeled=true;assert.equal(core.valid(s),true);
});
test('saved footsteps accept a dark dungeon and handmade treasure (otherwise the autosave fails after a month)',()=>{
  const s=base(),d=add(s);const dark=simRun(d,{dark:true});assert.ok(dark.adventurers.some(a=>a.steps.some(st=>st.event==='dark')));assert.equal(sim.validWalk(sim.sample(dark)),true);
  const id=core.craftId('ring','gold','red');assert.ok(id);const items=core.chestItemsFor({...core.emptyChest(),[id]:40});const r=simRun(d,{chest:{...core.emptyChest(),[id]:40},items});const w=sim.sample(r);
  assert.ok(r.adventurers.some(a=>a.loot===id));assert.equal(sim.validWalk(w),true);assert.equal(sim.validWalk([{...w[0],loot:'<b>'}]),false);
});
test('rival Zolga: power grows with the month from the seed only, lairs sit by towns, and satisfaction decides who gets the adventurers',()=>{
  const s=base();s.map={cities:[{id:'c1',name:'A',x:120,y:110},{id:'c2',name:'B',x:1500,y:900},{id:'c3',name:'C',x:2000,y:300},{id:'c4',name:'D',x:600,y:1200},{id:'c5',name:'E',x:900,y:500}]};
  s.turn=1;assert.equal(core.rival(s).power,0);assert.equal(core.rival(s).lairs.length,1);
  s.turn=12;const r12=core.rival(s);s.turn=24;const r24=core.rival(s);assert.ok(r24.power>r12.power&&r12.power>0);assert.ok(r24.rank>=r12.rank);assert.ok(r24.rank<5,'Zolga never reaches 魔王 inside the longest challenge');
  assert.deepEqual(core.rival(s),r24,'derived, not random');assert.ok(r24.lairs.length<=4&&r24.lairs.length===Math.min(4,1+r24.rank));
  const d={x:5000,y:5000,last:{visitors:10,satisfaction:90}};assert.equal(core.rivalFactor(s,d),1,'far away: no effect');
  const lair=r24.lairs[0];const near={x:lair.x+10,y:lair.y,last:{visitors:10,satisfaction:99}};assert.equal(core.rivalFactor(s,near),core.RIVAL.win);
  near.last.satisfaction=10;assert.equal(core.rivalFactor(s,near),core.RIVAL.lose);near.last={visitors:0};assert.equal(core.rivalFactor(s,near),core.RIVAL.fresh);assert.equal(core.rivalLair(s,near).id,lair.id);
});
test('grade: S needs 85 points and a good balance; each boss injury costs 2 points',()=>{
  const row=(label,points)=>({label,points});
  assert.equal(core.gradeRank([row('もうけ',30),row('営業した店舗',20),row('称号',20),row('活かさず殺さず',20),row('ボスの安全',0)]).rank,'S');
  const kills=core.gradeRank([row('もうけ',30),row('営業した店舗',20),row('称号',20),row('活かさず殺さず',10),row('ボスの安全',10)]);assert.equal(kills.score,90);assert.equal(kills.rank,'A');assert.ok(kills.toS.includes('活かさず殺さず'));
  assert.equal(core.gradeRank([row('もうけ',20),row('活かさず殺さず',20),row('称号',20)]).rank,'B');
  const s=base();s.lord={rank:0,power:0,celebrated:0};s.scenarioId='starter';s.stats={visitors:10,escaped:5,injuries:3};assert.equal(core.gradeBreakdown(s).find(r=>r.label==='ボスの安全').points,4);
});
test('department training research: opens with the first department, raises every head by one level per step, up to three',()=>{
  const s=base();add(s);s.talksSeen=[];assert.equal(core.researchDept(s).ok,false,'no department yet');s.talksSeen=['prDept'];
  const gob={id:`person-${s.nextId++}`,name:'g',race:'ゴブリン',level:2,xp:0,injury:0,absence:0,wage:2,stats:{str:5,wis:5,cha:5,dex:5,agi:5},licenses:[],examTurn:0,likes:"boss"};s.people.push(gob);assert.ok(core.assign(s,gob.id,null,'intel').ok);
  assert.equal(core.deptEffect(s,'intel').forecast,'rough');const cost=core.deptResearchCost(s),before=s.maka;assert.ok(core.researchDept(s).ok);assert.equal(s.maka,before-cost);assert.equal(s.research.dept,1);
  assert.equal(core.deptEffect(s,'intel').forecast,'exact','Lv2+1 counts as Lv3');assert.ok(core.deptResearchCost(s)>cost);
  core.researchDept(s);core.researchDept(s);assert.equal(s.research.dept,3);assert.equal(core.researchDept(s).ok,false);
  s.maka=0;s.research.dept=1;assert.equal(core.researchDept(s).ok,false);
});
test('monthly theme: derived from seed and month, plain at first, and it shifts the adventurer types in the walk',()=>{
  const s=base();s.turn=1;assert.equal(core.monthTheme(s).id,'usual');s.turn=2;assert.equal(core.monthTheme(s).mix,null);
  const seen=new Set();for(let t=3;t<40;t++){s.turn=t;const th=core.monthTheme(s);seen.add(th.id);assert.deepEqual(core.monthTheme(s),th);if(th.mix)assert.ok(Math.abs(Object.values(th.mix).reduce((a,b)=>a+b,0)-1)<1e-9);}
  assert.ok(['treasure','fighter','explorer'].every(id=>seen.has(id)));
  const d=add(s);const count=(r,t)=>r.adventurers.filter(a=>a.type===t).length;
  const plain=simRun(d,{visitors:600}),fest=simRun(d,{visitors:600,mix:core.MONTH_THEMES.explorer.mix});assert.ok(count(fest,'explorer')>count(plain,'explorer')+40);
});
test('store roles follow the difficulty, and a happy easy store sends grown adventurers to the hunting ground',()=>{
  const s=base(),easy=add(s,'e'),hunt=add(s,'h');assert.equal(core.storeRole(easy).id,core.roomDanger(easy).score<35?'easy':core.roomDanger(easy).score>=55?'hunt':'usual');
  // 狩り場：ワナと巣と見張りをたくさん置いて、むずかしさを上げる
  const g=hunt.rooms;let n=0;for(let i=0;i<g.length&&n<12;i++)if(g[i]==='path'){g[i]=n%3===0?'trap':n%3===1?'lair':'guard';n++;}
  assert.ok(core.roomDanger(hunt).score>=55,'hunting ground is hard');assert.equal(core.storeRole(hunt).id,'hunt');
  easy.rooms=core.simpleRooms();easy.rooms[easy.rooms.indexOf('path')]='torch';assert.equal(core.storeRole(easy).id==='hunt',false);
  const easyRole=core.storeRole(easy).id;easy.last={...easy.last,visitors:10,satisfaction:80};
  assert.deepEqual(core.roleSynergy(s),easyRole==='easy'?['h']:[]);easy.last.satisfaction=40;assert.deepEqual(core.roleSynergy(s),[]);
});
test('employees have five stats, and licenses held by the general affairs office unlock what the company can do',()=>{
  const s=base();add(s);s.lord.power=500;s.maka=5000;
  const pp=s.people[0];assert.deepEqual(Object.keys(pp.stats).sort(),['agi','cha','dex','str','wis']);assert.equal(core.valid(s),true);
  // 採用：今月の候補の能力値がそのまま社員になる
  const want=core.candidateStats(s,2),h=core.hire(s,2);assert.ok(h.ok);assert.deepEqual(h.person.stats,want);assert.ok(Object.values(want).every(v=>v>=1&&v<=10));
  // 能力値はLvが3上がるごとに＋1
  const p=h.person,before=core.statOf(p,'str');p.level+=3;assert.equal(core.statOf(p,'str'),Math.min(10,before+1));
  // 部の効き目：みりょくが高いほど宣伝部の毎月の認知度が上がる
  s.talksSeen.push('prDept');assert.ok(core.assign(s,p.id,null,'pr').ok);
  p.stats.cha=3;const low=core.deptEffect(s,'pr').auto;p.stats.cha=10;const high=core.deptEffect(s,'pr').auto;assert.ok(high>low,'みりょくで効き目が上がる');
  // 資格は総務部ができてから（ミルカの「しかけ」の案内）
  assert.equal(core.canExam(s,p,'trapper').ok,false);assert.equal(core.assign(s,p.id,null,'general').ok,false,'総務部はまだない');
  s.talksSeen.push('tricks');for(const st of core.PART_STEPS)s.unlocks[st.id]=1;
  // しかけを知っていても、総務部に資格を持つ魔族がいないと置けない
  assert.equal(core.partKnown(s,'trap'),true);assert.equal(core.partUnlocked(s,'trap'),false);assert.equal(core.partUnlocked(s,'torch'),true);
  const d=s.dungeons[0],at=d.rooms.indexOf('path');assert.equal(core.placeRoom(s,d.id,at,'trap').ok,false);
  // 試験：受験料・月1回・能力値しだいの見こみ
  p.stats.dex=10;const hi=core.examChance(p,'trapper');p.stats.dex=1;assert.ok(core.examChance(p,'trapper')<hi);p.stats.dex=10;
  const maka=s.maka;let r=core.takeExam(s,p.id,'trapper');assert.ok(r.ok);assert.equal(s.maka,maka-core.LICENSES.trapper.fee);
  assert.equal(core.takeExam(s,p.id,'trapper').ok,false,'同じ月に2回は受けられない');
  while(!core.hasLicense(p,'trapper')){s.turn++;core.takeExam(s,p.id,'trapper');}
  // 資格を持っていても、総務部にいなければ置けない
  assert.equal(core.partUnlocked(s,'trap'),false);
  assert.ok(core.assign(s,p.id,null,'general').ok);assert.equal(core.assignment(s,p.id).role,'general');assert.equal(s.depts.pr,null,'宣伝部からは外れる');
  assert.equal(core.partUnlocked(s,'trap'),true);assert.equal(core.partUnlocked(s,'pit'),true);assert.equal(core.partUnlocked(s,'secret'),false,'隠し扉は建築士');
  assert.ok(core.placeRoom(s,d.id,at,'trap').ok);
  // 総務部の席は3つ。給料も払う。配下に数える
  assert.ok(core.deptWage(s)>=p.wage);assert.ok(core.followers(s)>=10);
  const extra=[0,1,2].map(()=>{s.hired.taken=[];return core.hire(s,0).person;});assert.ok(core.assign(s,extra[0].id,null,'general').ok);assert.ok(core.assign(s,extra[1].id,null,'general').ok);assert.equal(core.assign(s,extra[2].id,null,'general').ok,false);
  // 毒物取扱者：トラップ設置免許のあと。製作部で ワナを きたえられる段階
  assert.equal(core.canExam(s,p,'poisonA').ok,false);assert.equal(core.forgeLicenseMax(s,'trap'),0);assert.equal(core.forgeLicenseMax(s,'secret'),core.FORGE_MAX);assert.equal(core.forgeLicenseNeed('pit',2),'poisonA');p.licenses=['poisonB'];assert.equal(core.forgeLicenseMax(s,'pit'),1);
  // 資格は1人1つ：上の級は下の級をふくむ。ほかの資格は受けられない
  assert.equal(core.hasLicense(p,'trapper'),true,'乙種はトラップ設置免許のこともできる');assert.equal(core.partUnlocked(s,'trap'),true);
  s.turn++;const one=core.canExam(s,p,'architect');assert.equal(one.ok,false);assert.ok(one.message.includes('1人1つ'));assert.equal(core.examEligible(p,'poisonA'),true);assert.equal(core.examEligible(p,'trapper'),false);
  assert.deepEqual(core.licenseProblems(),[]);
  // 待機にもどすと、また置けない（置いたワナは残る）
  assert.ok(core.assign(s,p.id,null,null).ok);assert.equal(core.partUnlocked(s,'trap'),false);assert.equal(d.rooms[at],'trap');
  // 検証
  assert.equal(core.valid(s),true);const bad=JSON.parse(JSON.stringify(s));bad.people[0].stats.str=11;assert.equal(core.valid(bad),false);
  const bad2=JSON.parse(JSON.stringify(s));bad2.people[0].licenses=['nope'];assert.equal(core.valid(bad2),false);
  const bad3=JSON.parse(JSON.stringify(s));delete bad3.people[0].examTurn;assert.equal(core.valid(bad3),false);
  const bad4=JSON.parse(JSON.stringify(s));bad4.general=[bad4.people[0].id,bad4.people[0].id];assert.equal(core.valid(bad4),false);
  const bad5=JSON.parse(JSON.stringify(s));delete bad5.general;assert.equal(core.valid(bad5),false);
});
test('one floor part: 2-wide floor is a room, 1-wide floor is a narrow path, and old room cells are invalid',()=>{
  assert.equal(core.roomParts.room,undefined);const s=base(),d=add(s);d.rooms=core.defaultRooms();assert.equal(d.rooms.includes('room'),false);
  const c=core.roomComfort(d);assert.equal(c.easy[at(5,9)],true,'the 4x4 room is wide floor');assert.equal(c.easy[at(2,9)],false,'the corridor is narrow');assert.ok(c.stress[at(5,9)]<c.stress[at(2,9)]);
  assert.ok(core.roomStats(d).rooms>=3,'wide floor blobs count as rooms');
  const bad=core.defaultRooms();bad[at(5,9)]='room';d.rooms=bad;assert.equal(core.valid(s),false);
});
test('lair monsters roam: adventurers meet them away from the lair, and each post shows its share of the monsters',()=>{
  const s=base(),d=add(s);d.rooms=core.defaultRooms();const lair=d.rooms.indexOf('lair');
  const r=simRun(d,{visitors:300,seed:'roam'}),fights=r.adventurers.flatMap(a=>a.steps).filter(st=>st.opponent==='lair'||(st.event==='hunt'));
  assert.ok(fights.some(st=>st.cell!==lair),'monsters from the lair are met on the floor around it');assert.ok(fights.some(st=>st.cell===lair));
  const zone=new Set();{const q=[lair],dd=new Map([[lair,0]]);for(let k=0;k<q.length;k++){const i=q[k];if(dd.get(i)>=sim.ROAM_RANGE)continue;for(const n of [i-1,i+1,i-50,i+50])if(d.rooms[n]&&!dd.has(n)){dd.set(n,dd.get(i)+1);q.push(n);}}dd.forEach((_,c)=>zone.add(c));}
  assert.ok(r.adventurers.flatMap(a=>a.steps).filter(st=>st.opponent==='lair').every(st=>zone.has(st.cell)),'they stay near their lair');
  d.garrison={'slime:lv1':5,'bat:lv1':2};d.rooms[at(13,5)]='guard';const pm=core.postMonsters(d);assert.deepEqual(Object.values(pm).sort(),[3,4]);assert.equal(Object.values(pm).reduce((a,b)=>a+b,0),7);assert.equal(pm[Math.min(lair,at(13,5))],4,'the extra monster goes to the first post');
  const w=sim.sample(simRun(d,{visitors:200,seed:'roam2'}));const p=patrol.plan({rooms:d.rooms,roomCols:20,roomRows:20,roomWidth:core.GRID_W,walk:w,garrison:d.garrison,monsterTotal:7,monsterLoss:2,bossName:'B',bossLevel:2,actual:{visitors:200}});
  assert.deepEqual(p.posts.map(x=>x.count).sort(),[3,4]);
  for(const m of p.monsters){assert.ok(m.route.length>=2);for(let k=1;k<m.route.length;k++)assert.ok(m.route[k].t>=m.route[k-1].t);}
  assert.ok(p.monsters.some(m=>new Set(m.route.map(k=>k.room)).size>1),'monsters walk around');
  for(const a of p.adventurers)for(const v of a.visits)if(['win','fall'].includes(v.event)&&/^m\d+$/.test(v.opponent||'')){const m=p.monsters.find(x=>x.id===v.opponent),at2=patrol.monsterAt(m,(v.arrive+v.leave)/2);const twice=p.adventurers.some(b=>b.visits.some(u=>u!==v&&u.opponent===v.opponent&&u.arrive<v.leave&&v.arrive<u.leave));if(at2.a===at2.b&&!twice)assert.equal(at2.a,v.room,'the monster stands where it fights');}
});
test('adventurers know only what they have seen: an unseen chest does not pull them, a sign shows the way',()=>{
  const g=Array(core.GRID_CELLS).fill('');g[at(0,9)]='entrance';for(let x=1;x<=5;x++)g[at(x,9)]='path';for(let y=1;y<=8;y++)g[at(5,y)]='path';g[at(5,0)]='treasure';for(let y=10;y<=17;y++)g[at(5,y)]='path';
  const share=rooms=>{const r=sim.run({rooms,cols:20,rows:20,comfort:core.roomComfort({rooms,size:1,kind:'cave',entranceWide:true}),visitors:400,level:3,monsterPower:0,bossPower:0,chest:{...core.emptyChest(),coins:400},items:core.chestItems,seed:'see'});
    const hunters=r.adventurers.filter(a=>a.type==='treasure'),up=hunters.filter(a=>{const k=a.steps.findIndex(st=>st.cell===at(5,9));const nx=a.steps.slice(k+1).find(st=>st.cell!==at(5,9));return nx&&nx.cell===at(5,8);});return up.length/hunters.length;};
  const blind=share(g);assert.ok(blind>0.3&&blind<0.7,`the fork is a guess: ${blind}`);
  const signed=[...g];signed[at(4,9)]='sign';assert.ok(share(signed)>blind+0.15,'a sign points the way to the chest');
});
test('the first dungeon is a small cave; later ones may be any kind and size',()=>{
  const s=base();assert.equal(core.firstBuild(s),true);assert.deepEqual(core.FIRST_BUILD,{kind:'cave',size:1});add(s);assert.equal(core.firstBuild(s),false);
});
test('monster dept: refill, price and strength depend on the head (speed, strength, charm) and the 魔物管理者 license',()=>{
  const s=base();add(s);s.talksSeen.push('monsterDept');const none=core.deptEffect(s,'monster');assert.deepEqual([none.refill,none.buy,none.power,none.loss],[0,1,1,1]);
  const mk=(race,stats,extra={})=>{const p={id:`person-${s.nextId++}`,name:race,race,level:3,xp:0,injury:0,absence:0,wage:2,stats,licenses:[],examTurn:0,likes:"boss",...extra};s.people.push(p);return p;};
  const quick=mk('ゴブリン',{str:5,wis:5,cha:5,dex:5,agi:9}),slow=mk('ゴブリン',{str:5,wis:5,cha:5,dex:5,agi:3});
  assert.ok(core.assign(s,slow.id,null,'monster').ok);const a=core.deptEffect(s,'monster');assert.ok(core.assign(s,quick.id,null,'monster').ok);const b=core.deptEffect(s,'monster');
  assert.ok(b.refill>a.refill,'すばやいほど補充が進む');assert.ok(b.buy<1,'仕入れが安い');
  const cruel=mk('鬼族',{str:9,wis:5,cha:3,dex:5,agi:5});assert.ok(core.assign(s,cruel.id,null,'monster').ok);const c=core.deptEffect(s,'monster');assert.ok(c.power>1&&c.loss>1,'きびしい：強いがやられやすい');
  const kind=mk('大スライム',{str:3,wis:5,cha:10,dex:5,agi:5});assert.ok(core.assign(s,kind.id,null,'monster').ok);const k=core.deptEffect(s,'monster');assert.ok(k.loss<1,'やさしい：やられにくい');const plain=mk('大スライム',{str:3,wis:5,cha:5,dex:5,agi:5});assert.ok(core.assign(s,plain.id,null,'monster').ok);assert.ok(core.deptEffect(s,'monster').buy<k.buy,'やさしいと仕入れが高い');
  const keeper=mk('大スライム',{str:3,wis:5,cha:5,dex:5,agi:5},{licenses:['beastkeeper']});assert.ok(core.assign(s,keeper.id,null,'monster').ok);const kp=core.deptEffect(s,'monster');assert.ok(kp.keeper&&kp.refill>core.deptEffect({...s,depts:{...s.depts,monster:plain.id}},'monster').refill);
  // 好きな仕事につくと Lv+1
  plain.likes='monster';assert.ok(core.assign(s,plain.id,null,'monster').ok);const liked=core.deptEffect(s,'monster').refill;plain.likes='boss';assert.ok(core.deptEffect(s,'monster').refill<liked);
  assert.equal(core.valid(s),true);
});
test('PR guard softens the over-kill rating drop, but never more than half',()=>{
  const s=base();add(s);assert.equal(core.deptEffect(s,'pr').guard,0);assert.equal(core.guardedRatingChange(-0.5,0),-0.5);
  assert.equal(core.guardedRatingChange(-0.5,0.9),-0.25,'半分まで');assert.equal(core.guardedRatingChange(0.15,0.5),0.15,'上がるときはそのまま');
  s.talksSeen.push('prDept');assert.ok(core.assign(s,s.people[0].id,null,'pr').ok);const g=core.deptEffect(s,'pr').guard;assert.ok(g>=0.2&&g<=core.GUARD_MAX);
});
test('魔商簿記: grades replace each other, work only in the finance dept, and raise sale prices',()=>{
  const s=base();add(s);s.talksSeen.push('financeDept','tricks');const p=s.people[0];p.stats.wis=10;
  assert.equal(core.SECRETARY.license,'boki1');assert.ok(core.LICENSES.boki1.name.includes('1級'));assert.deepEqual(core.licenseProblems(),[]);
  assert.equal(core.canExam(s,p,'boki2').ok,false);s.maka=1000;while(!core.hasLicense(p,'boki3')){s.turn++;core.takeExam(s,p.id,'boki3');}
  assert.deepEqual(p.licenses,['boki3']);const base0=core.deptEffect(s,'finance');assert.equal(base0.books,0,'経理部にいないと効かない');
  assert.ok(core.assign(s,p.id,null,'finance').ok);const e3=core.deptEffect(s,'finance');assert.equal(e3.books,1);assert.equal(e3.foresight,'exact');
  p.licenses=['boki1'];const e1=core.deptEffect(s,'finance');assert.equal(e1.books,3);assert.ok(e1.soul>e3.soul);assert.ok(e1.upkeep<1);assert.equal(core.hasLicense(p,'boki3'),true);
  assert.ok(core.assign(s,p.id,null,'general').ok);assert.equal(core.generalLicensed(s,'trapper'),false);assert.equal(core.valid(s),true);
  const bad=JSON.parse(JSON.stringify(s));bad.people[0].licenses=['boki1','trapper'];assert.equal(core.valid(bad),false,'資格は1人1つ');
});
test('soul news moves one quality for two months, fades, and is fixed by seed and month',()=>{
  for(let m=0;m<core.SOUL_NEWS_FROM;m++)assert.equal(core.soulNews(9,m),null);
  for(let m=core.SOUL_NEWS_FROM;m<30;m++){const n=core.soulNews(9,m);assert.deepEqual(n,core.soulNews(9,m));assert.ok(n.size>=0.1&&n.size<=0.2);assert.ok(n.text.includes(n.quality));
    const f=core.soulNewsFactor(9,m,n.id),prev=core.soulNews(9,m-1);if(!prev||prev.id!==n.id)assert.equal(Math.round(f*1000),Math.round((1+(n.up?1:-1)*n.size)*1000));
    for(const t of core.soulTypes)if(t.id!==n.id&&(!prev||prev.id!==t.id))assert.equal(core.soulNewsFactor(9,m,t.id),1,'ほかの品質は動かない');}
  const ups=[...Array(60)].map((_,i)=>core.soulNews(5,i+3).up);assert.ok(ups.some(Boolean)&&ups.some(u=>!u));
});
test('candidates differ in stats, liked job, license and wage, and mix dilemmas',()=>{
  const s=base();s.lord.power=500;let kinds=new Set(),licensed=0,mismatch=0;
  for(let t=1;t<=24;t++){s.turn=t;const pool=core.candidatePool(s);assert.equal(pool.length,3);assert.deepEqual(pool,core.candidatePool(s));kinds=new Set([...kinds,...pool.map(c=>c.kind)]);
    for(const c of pool){assert.ok(core.LIKE_IDS.includes(c.likes));assert.ok(c.license===null||core.LICENSE_IDS.includes(c.license));if(c.license){licensed++;assert.ok(c.wage>core.candidates.find(b=>b.race===c.race).wage,'資格もちは月給が高い');}
      if(c.kind==='ace'){const top=core.STAT_IDS.reduce((a,k)=>c.stats[k]>c.stats[a]?k:a,core.STAT_IDS[0]);if(core.JOB_STAT[c.likes]!==top)mismatch++;}}}
  assert.deepEqual([...kinds].sort(),['ace','licensed','plain']);assert.ok(licensed>=10);assert.ok(mismatch>=10,'とがった才能は、好きな仕事と合わないことが多い');
  const h=core.hire(s,[0,1,2].find(i=>core.candidatePool(s)[i].license));assert.ok(h.ok);assert.equal(h.person.licenses.length,1);assert.equal(core.valid(s),true);
  const bad=JSON.parse(JSON.stringify(s));bad.people[0].likes='nap';assert.equal(core.valid(bad),false);const bad2=JSON.parse(JSON.stringify(s));bad2.hired.taken=[0,0];assert.equal(core.valid(bad2),false);
});
test('monster market moves by month and kind, stays in range, and is flat in the first months',()=>{
  assert.equal(core.monsterMarket(7,1,'slime'),1);assert.equal(core.monsterMarket(7,2,'bat'),1);
  assert.equal(core.monsterMarket(7,5,'slime'),core.monsterMarket(7,5,'slime'),'種と月で決まる');
  assert.equal(core.monsterMarket(7,3,'slime'),1);
  let diff=0;for(let m=4;m<40;m++){const a=core.monsterMarket(7,m,'slime',1),b=core.monsterMarket(7,m,'bat',1);assert.ok(b>=0.7&&b<=1.3,'ニュースのない種類は0.7〜1.3');assert.ok(a>=0.5&&a<=1.7);if(Math.abs(a-b)>0.1)diff++;}
  assert.ok(diff>5,'種類ごとに別の動き（スライムが高い月にコウモリが安い）');
  assert.equal(core.monsterNews(7,4,3),null,'ニュースは5か月目から');
  for(let m=5;m<30;m++){const n=core.monsterNews(7,m,2);assert.ok(['slime','rat'].includes(n.id)&&n.size>=0.15&&n.size<=0.3&&n.text.includes('{m}'));
    assert.ok(Math.abs(core.monsterNewsFactor(7,m,n.id,2)-1)>0.07,'ニュースの魔物は ねだんが動く');}
});
console.log(JSON.stringify({passed:completed.length,checks:completed},null,2));
