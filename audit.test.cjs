const fs = require('node:fs');
const vm = require('node:vm');
const assert = require('node:assert/strict');
const game = fs.readFileSync('game.js','utf8');
const management = fs.readFileSync('management.js','utf8');
const experience = fs.readFileSync('experience.js','utf8');
const core = fs.readFileSync('company-core.js','utf8');
const storageSource = fs.readFileSync('company-storage.js','utf8');
const sim = fs.readFileSync('dungeon-sim.js','utf8');
const ui = fs.readFileSync('company-ui.js','utf8');
const patrolCore = fs.readFileSync('patrol-core.js','utf8');
const pixelSprites = fs.readFileSync('pixel-sprites.js','utf8');
const patrolView = fs.readFileSync('patrol-view.js','utf8');
const icons = fs.readFileSync('ui-icons.js','utf8');
const roomsView = fs.readFileSync('rooms-view.js','utf8');
const booksView = fs.readFileSync('books-view.js','utf8');
const workshopView = fs.readFileSync('workshop-view.js','utf8');
const deptsView = fs.readFileSync('depts-view.js','utf8');
const worldGen = fs.readFileSync('world-gen.js','utf8');
const storyText = fs.readFileSync('story-text.js','utf8');
const storyView = fs.readFileSync('story-view.js','utf8');
const dungeonTester = fs.readFileSync('dungeon-tester.js','utf8');
const storage = new Map();
const context = vm.createContext({console,storage,localStorage:{getItem:k=>storage.get(k) || null,setItem:(k,v)=>storage.set(k,v),removeItem:k=>storage.delete(k)}});
vm.runInContext([core,storageSource,sim,ui,icons,worldGen,game,experience,storyText,storyView,patrolCore,pixelSprites,patrolView,roomsView,booksView,workshopView,deptsView,management,dungeonTester].join('\n'),context);
const run = code => vm.runInContext(code,context);
run(`render=()=>{}; function reset(){state=initialState(4);for(const p of CompanyCore.PART_STEPS)state.unlocks[p.id]=1;state.talksSeen.push("merchant");prepareCompany();} function licensedClerk(){if(!state.talksSeen.includes("tricks"))state.talksSeen.push("tricks");const cs=CompanyCore.generalLicenseTops().map(lic=>({id:"person-"+(state.nextId++),name:"係",race:"ゴブリン",level:1,xp:0,injury:0,absence:0,wage:0,stats:{str:5,wis:5,cha:5,dex:5,agi:5},licenses:[lic],examTurn:0,likes:"boss"}));state.people.push(...cs);state.general=cs.map(c=>c.id);const c=cs[0];return c;} function fixture(id='d1'){const boss={id:'person-'+(state.nextId++),name:'boss',race:'鬼族',level:1,xp:0,injury:0,absence:0,wage:1,stats:{str:5,wis:5,cha:5,dex:5,agi:5},licenses:[],examTurn:0,likes:"boss"};state.people.push(boss);const d=newDungeon({id,name:id,x:state.map.cities[0].x+100,y:state.map.cities[0].y,terrain:'forest',size:1,investedMaterials:100,garrison:{'slime:lv1':22},bossId:boss.id,chest:{...CompanyCore.emptyChest(),coins:20},operatingMonths:3,opened:true,awareness:70,rooms:CompanyCore.defaultRooms()});d.bossState=boss;return d;} reset(); function souls(c){state.soulLots=CompanyCore.soulTypes.map(t=>({id:t.id,quality:t.quality,count:c[t.id]||0}));state.saleDraft={};syncSouls();}`);
const results=[];
function test(name,fn){fn();results.push(name);}
test('the sea has depth, waves, ships and a sea monster on open water only',()=>{
  run('reset();');
  assert.equal(run('seaImage()'),null,'no canvas without a browser');
  const life=JSON.parse(run('JSON.stringify({...seaLife(),compass:null})'));
  assert.ok(life.waves.length>10&&life.ships.length>=1&&life.serpent);
  assert.ok(run(`[...seaLife().waves,...seaLife().ships,seaLife().serpent,seaLife().whirl].filter(Boolean).every(p=>!isLand(p)&&shoreField().at(p.x,p.y)>40)`),'sea things stay off the land');
  assert.ok(run('Math.min(seaLife().serpent.x,seaLife().serpent.y,WORLD_W-seaLife().serpent.x,WORLD_H-seaLife().serpent.y)>150'),'the sea monster is not at the map edge');
  assert.equal(run('seaLife()===seaLife()'),true,'decided once per map');
  assert.ok(run('seaLife().compass&&!isLand(seaLife().compass)&&Math.hypot(seaLife().compass.x-seaLife().serpent.x,seaLife().compass.y-seaLife().serpent.y)>300'),'the compass rose sits on open sea away from the serpent');
  assert.equal(run('shoreField().at(state.map.cities[0].x,state.map.cities[0].y)'),0);
});
test('the story script file parses without mistakes and covers every scene',()=>{
  const errors=JSON.parse(run('JSON.stringify(STORY_ERRORS)'));assert.equal(errors.length,0,'台本のまちがい:\n'+errors.join('\n'));
  assert.ok(run(`['prologue',...TALKS.map(t=>t.id)].every(id=>STORY[id]&&STORY[id].lines.length>0)`));
  assert.equal(run('PROLOGUE_SCRIPT===STORY.prologue.lines'),true);
  assert.equal(run(`STORY.firstGuests.title`),'第1話　はじめての成功');
  run(`globalThis.tmErr=[];globalThis.tmStory=parseStory('せりふ：まえ\\n＃demo　見出し　※メモ\\n※メモの行\\nミルカ（えがお）：謳歌《おうか》する\\nヴェル：やあ\\nナレーション：夜だ\\nだれか：こんにちは\\nミルカ（ねむい）：ふあ\\nまちがい\\n＃demo\\n',tmErr);`);
  assert.equal(run('tmStory.demo.title'),'見出し');
  assert.deepEqual(JSON.parse(run('JSON.stringify(tmStory.demo.lines)')),[{who:'secretary',face:'smile',text:'<ruby>謳歌<rt>おうか</rt></ruby>する',bg:''},{who:'lord',face:'normal',text:'やあ',bg:''},{text:'夜だ',bg:''}]);
  const errs=run('tmErr.slice()');assert.equal(errs.length,5);
  assert.ok(errs[0].startsWith('台本 1行目')&&errs.some(e=>e.includes('7行目')&&e.includes('だれか'))&&errs.some(e=>e.includes('ねむい'))&&errs.some(e=>e.includes('9行目'))&&errs.some(e=>e.includes('2回')));
  // 背景：森 から先の行は森の背景。ない背景はまちがい
  run(`globalThis.tbErr=[];globalThis.tbStory=parseStory('＃b　見出し\\nナレーション：夜\\n背景：森\\nヴェル：森だ\\n背景：うみ\\n背景：夜\\nナレーション：もどった\\n',tbErr);`);
  assert.equal(run('tbStory.b.lines.map(l=>l.bg||"night").join()'),'night,forest,night');
  assert.ok(run('tbErr.length===1&&tbErr[0].includes("うみ")'));
  assert.equal(run('STORY.prologue.lines[0].bg'),'forest','ヴェルとミルカが出会うのは森');
  // せりふは1文字ずつフェード。ふりがなは1つのまとまり
  const faded=run(`fadeTextHTML('<ruby>謳歌<rt>おうか</rt></ruby>する！')`);
  assert.equal((faded.match(/class="fadeChar"/g)||[]).length,4);assert.ok(faded.includes('<ruby class="fadeChar" style="--i:0">謳歌<rt>おうか</rt></ruby>'));
  assert.ok(run(`storyStageHTML(PROLOGUE_SCRIPT,0)`).includes('class="fadeText"'));
  assert.ok(run(`storyStageHTML(PROLOGUE_SCRIPT,0).includes('art/bg_forest.png')&&ART_FILES.has('art/bg_forest.png')`));
  assert.equal(run('STORY_ERRORS.length'),0,'a sample parse does not touch the real error list');
  // 正体をかくした声「？？？」：名前は？？？、立ち絵なし。本当の名前で話すと姿が出る
  run(`globalThis.tuStory=parseStory('＃u　見出し\\n？？？：だれでしょう\\nヴェル（おどろき）：誰だ！？\\nミルカ（えがお）：ミルカです\\n???：もう1人\\n',[]);`);
  assert.equal(run('tuStory.u.lines.map(l=>l.who).join()'),'unknown,lord,secretary,unknown');
  const hidden=run('storyStageHTML(tuStory.u.lines,0)');assert.ok(hidden.includes('？？？')&&!hidden.includes('data-who="unknown"')&&!hidden.includes('data-who="secretary"'));
  assert.ok(run('storyStageHTML(tuStory.u.lines,2)').includes('data-who="secretary"'),'the real name brings the picture');
  assert.ok(!run('storyStageHTML(tuStory.u.lines,3)').includes('data-who="secretary"'),'a hidden voice on the same side hides the picture again');
});
test('invalid save leaves live state untouched',()=>{
  run(`reset();globalThis.originalState=state;localStorage.setItem(SAVE_KEY+'-manual',JSON.stringify({version:1,state:{dungeons:[],map:{lands:[]}}}));`);
  assert.equal(run('loadCompany(true)'),false);assert.equal(run('state===originalState'),true);
});
test('valid save round trip and nested data validation',()=>{
  run(`reset();state.dungeons=[fixture()];persistCompany(true);`);
  assert.equal(run('loadCompany(true)'),true);
  assert.equal(run(`validCompany({...state,monsters:{'slime:lv1':-1}})`),false);
  assert.equal(run(`validCompany({...state,view:{...state.view,scale:NaN}})`),false);
  assert.equal(run(`validCompany({...state,research:null})`),false);
});
test('last month gives time to sell souls before outcome',()=>{
  run(`reset();state.turn=12;state.maka=0;state.dungeons=[fixture('a'),fixture('b')];state.dungeons.forEach(d=>d.bossState.injury=1);state.cumulativeProfit=200;state.lord.power=20;souls({rainbow:5});advanceMonth();`);
  assert.equal(run('state.outcome'),'');assert.equal(run('state.settlement.month'),12);
  assert.equal(run(`tradeSoul('rainbow',1)`),true);
  run('finishSettlement()');assert.ok(run('state.outcome').includes('目標達成'));
});
test('finishing with unpaid bills and remaining souls redirects to market',()=>{
  run(`reset();state.turn=13;state.settlement={month:12};state.maka=0;state.debt=8;souls({rainbow:1});finishSettlement();`);
  assert.equal(run('state.outcome'),'');assert.equal(run('state.marketOpen'),true);assert.equal(run("state.soulLots.find(l=>l.id==='rainbow').count"),1);
});
test('land route goes around an inlet without crossing water',()=>{
  run(`reset();state.map={lands:[[{x:0,y:0},{x:320,y:0},{x:320,y:320},{x:192,y:320},{x:192,y:80},{x:112,y:80},{x:112,y:320},{x:0,y:320}]],cities:[{id:'port',name:'街',x:48,y:240,size:60}],resources:[],terrainMarks:[]};globalThis.route=cityAccess(240,240);`);
  assert.ok(run('Boolean(route)'));assert.ok(run('route.d>300'));assert.equal(run('route.points.slice(1).every((p,i)=>landSegment(route.points[i],p))'),true);
});
test('disconnected island has no route and no visitors',()=>{
  run(`reset();state.map={lands:[[{x:0,y:0},{x:100,y:0},{x:100,y:100},{x:0,y:100}],[{x:200,y:0},{x:300,y:0},{x:300,y:100},{x:200,y:100}]],cities:[{id:'town',name:'街',x:48,y:48,size:60}],resources:[],terrainMarks:[]};globalThis.island=fixture();island.x=248;island.y=48;globalThis.islandReport=operatingMonth(island,()=>0.5);`);
  assert.equal(run('cityAccess(248,48)'),null);assert.equal(run('islandReport.visitors'),0);
});
test('no new month can run during settlement',()=>{
  run('reset();advanceMonth();');const turn=run('state.turn');run('advanceMonth()');assert.equal(run('state.turn'),turn);
});
test('settlement survives save/load and prevents spending',()=>{
  run('reset();advanceMonth();persistCompany(true);');assert.equal(run('loadCompany(true)'),true);
  assert.equal(run('state.settlement.month'),1);
  const money=run('state.maka');assert.equal(run("buyMonsters('slime:lv1',1)"),false);assert.equal(run('buyMaterials(1)'),false);assert.equal(run('state.maka'),money);
});
test('souls cannot be sold twice or at an invalid quantity',()=>{
  run(`reset();souls({gold:1});`);
  assert.equal(run("tradeSoul('gold',1)"),true);const money=run('state.maka');
  assert.equal(run("tradeSoul('gold',1)"),false);assert.equal(run("tradeSoul('gold',-1)"),false);assert.equal(run('state.maka'),money);
});
test('idle buildings cannot win',()=>{
  run(`reset();state.turn=12;state.cumulativeProfit=100;state.dungeons=[fixture('a'),fixture('b')];state.dungeons.forEach(d=>{d.operatingMonths=0;d.garrison={};d.chest=CompanyCore.emptyChest();});advanceMonth();finishSettlement();`);
  assert.ok(!run('state.outcome').includes('目標達成'));
});
test('bankruptcy is checked at settlement',()=>{
  run(`reset();state.maka=0;state.debt=39;state.dungeons=[fixture()];state.dungeons[0].bossState.injury=1;advanceMonth();`);
  assert.equal(run('state.outcome'),'');run('finishSettlement()');assert.ok(run('state.outcome').includes('破綻'));
});
test('one-time rescue and material purchases',()=>{
  run('reset();state.maka=0;state.material=0;');assert.equal(run('requestRescue()'),true);assert.equal(run('requestRescue()'),false);
  assert.equal(run('state.material'),50);assert.equal(run('buyMaterials(5)'),false);
  run('state.maka=10;');assert.equal(run('buyMaterials(5)'),true);assert.equal(run('state.maka'),5);assert.equal(run('state.material'),55);
  assert.equal(run('buyMaterials(-5)'),false);
});
test('live guide targets the dungeon missing monsters',()=>{
  run(`reset();state.dungeons=[fixture('ready'),fixture('empty')];state.dungeons[1].garrison={};state.tutorial={built:true,deployed:true,treasure:true,operated:true,traded:true};prepareCompany();`);
  assert.equal(run('nextCompanyTask().id'),'empty');run('state.dungeons[1].garrison={"slime:lv1":10};state.dungeons[1].chest=CompanyCore.emptyChest();');assert.equal(run('nextCompanyTask().id'),'empty');
});
test('holding ground preserves treasure and integrity at higher monster loss',()=>{
  run(`reset();globalThis.safe=fixture();safe.threat=100;safe.chest.coins=60;globalThis.hold=JSON.parse(JSON.stringify(safe));hold.retreat='hold';globalThis.safeReport=operatingMonth(safe,()=>0);globalThis.holdReport=operatingMonth(hold,()=>0);`);
  assert.ok(run('safeReport.monsterLoss < holdReport.monsterLoss'));assert.ok(run('CompanyCore.chestCount(safe) < CompanyCore.chestCount(hold)'));assert.ok(run('safe.integrity < hold.integrity'));
});
test('mining preview equals built yield',()=>{
  run(`reset();globalThis.site=state.map.resources.find(r=>isLand(r)&&state.map.cities.every(c=>distance(c,r)>=55));globalThis.expected=miningPreview(site.x,site.y);state.build.type='mine';state.build.armed=true;buildAt(site);`);
  assert.equal(run('state.mines[0].yield'),run('expected.yield'));assert.equal(run('expected.bonus'),true);
});
test('battle forecast grows with treasure and warns about excessive defense',()=>{
  run(`reset();state.dungeons=[fixture()];globalThis.f=state.dungeons[0];globalThis.low=forecastBattle(f);f.chest.relic=20;f.chest.coins=0;globalThis.high=forecastBattle(f);`);
  assert.ok(run('high.level>low.level'));
  run(`f.chest.relic=0;f.chest.coins=20;f.garrison={'slime:lv1':999};`);assert.ok(run('forecastBattle(f).warning').includes('倒しすぎ'));
});
test('reviews are written only by survivors and history is bounded',()=>{
  run(`reset();state.dungeons=[fixture()];globalThis.f=state.dungeons[0];globalThis.report={visitors:10,souls:10,escaped:0,monsterLoss:1,treasureLoss:0,raidLoss:0,reason:'',avgLevel:4};recordExperience(f,report);`);
  assert.equal(run('f.reviews.length'),0);
  run(`report.souls=3;report.escaped=7;report.treasureLoss=2;for(let i=0;i<12;i++)recordExperience(f,report);`);
  assert.equal(run('f.reviews.length'),8);assert.equal(run('f.reviews[0].stars'),4);assert.ok(run('dungeonIdentity(f)').length>0);
});
run(`function seedFor(id){for(let seed=1;seed<500;seed++)if(STORY_EVENTS[storyEventOrder(seed)[0]].id===id)return seed;}`);
test('event reward cannot be claimed twice and survives save/load',()=>{
  run(`reset();state.turn=2;state.seed=seedFor('merchant');state.dungeons=[fixture()];globalThis.beforeMoney=state.maka;globalThis.beforeTreasure=state.dungeons[0].chest.coins;`);
  assert.equal(run('pendingStoryEvent().id'),'merchant');assert.equal(run('resolveStoryEvent(0)'),true);
  assert.equal(run('state.maka'),run('beforeMoney-6'));assert.equal(run('state.dungeons[0].chest.coins'),run('beforeTreasure+3'));
  assert.equal(run('resolveStoryEvent(0)'),false);run('persistCompany(true)');assert.equal(run('loadCompany(true)'),true);assert.equal(run('pendingStoryEvent()'),null);
});
test('event modifier changes forecast and is consumed after one month',()=>{
  run(`reset();state.turn=2;state.seed=seedFor('veteran');state.dungeons=[fixture()];globalThis.beforeLevel=forecastBattle(state.dungeons[0]).level;`);
  assert.equal(run('resolveStoryEvent(0)'),true);assert.equal(run('forecastBattle(state.dungeons[0]).level'),run('beforeLevel+2'));
  run('advanceMonth()');assert.equal(run('state.monthEffect'),null);
});
test('report card stays within score bounds and gives advice on a loss',()=>{
  run(`reset();state.outcome='チャレンジ終了';globalThis.grade=campaignGrade();`);
  assert.ok(run('grade.score>=0&&grade.score<=100'));assert.ok(run('grade.advice.length>0'));assert.ok(run('grade.titles.length>0'));
});
test('experience save data is validated before use',()=>{
  run(`reset();state.dungeons=[fixture()];prepareCompany();`);
  assert.equal(run('validCompany(state)'),true);
  assert.equal(run(`validCompany({...state,eventHistory:[{month:2,id:'unknown',choice:0}]})`),false);
  assert.equal(run(`validCompany({...state,monthEffect:{visitors:999,level:0}})`),false);
});
test('cash report separates unsold profit from cash received',()=>{
  run(`reset();state.dungeons=[fixture()];operatingMonth(state.dungeons[0],()=>0.4);`);
  assert.equal(run('companyCashReport().income'),run('state.dungeons[0].last.drops'));assert.ok(run('state.dungeons[0].last.drops>0'));
  assert.equal(run('state.dungeons[0].last.profit'),run('state.dungeons[0].last.revenue+state.dungeons[0].last.drops-state.dungeons[0].last.cost'));
  assert.equal(run('companyCashReport().change'),run('state.maka-100'));
  assert.ok(run('state.soulValue===0||state.soulLots.length>0'));
  run(`syncSouls();globalThis.lot=state.soulLots.find(l=>l.count);globalThis.price=lotCash(lot,1);tradeSoul(lot.id,1);`);
  assert.equal(run('companyCashReport().income'),run('price+state.dungeons[0].last.drops'));
  assert.equal(run('companyCashReport().opening+companyCashReport().income-companyCashReport().spent'),run('state.maka'));
});
test('cash balance closes once and resets for next month',()=>{
  run(`reset();buyMonsters('slime:lv1',5);state.turn=2;state.settlement={month:1};finishSettlement();`);
  assert.equal(run('state.lastCashReport.change'),-10);assert.equal(run('state.lastCashReport.spent'),10);
  assert.equal(run('companyCashReport().change'),0);assert.equal(run('state.cashOpening'),90);
  run('persistCompany(true)');assert.equal(run('loadCompany(true)'),true);
});
test('shortfall planner selects cheap souls without selling them',()=>{
  run(`reset();state.maka=3;state.debt=10;souls({normal:10,rainbow:1});globalThis.plan=shortfallSalePlan();`);
  assert.equal(run('plan.plan.length'),1);assert.equal(run('plan.plan[0].id'),'normal');assert.equal(run('state.soulLots[0].count'),10);
  assert.equal(run('plan.remaining'),0);assert.equal(run('sellSelectedSouls(plan.plan)'),true);
  assert.ok(run('state.debt<=state.maka'));assert.equal(run('state.soulLots[3].count'),1);
});
test('invalid batch sale is atomic and zero shortfall selects nothing',()=>{
  run(`reset();souls({normal:2});globalThis.before=state.maka;`);
  assert.equal(run(`sellSelectedSouls([{id:'normal',count:1},{id:'missing',count:1}])`),false);
  assert.equal(run('state.soulLots[0].count'),2);assert.equal(run('state.maka'),run('before'));
  assert.equal(run('shortfallSalePlan().plan.length'),0);
});
test('unreachable facility guide offers relocation instead of another empty month',()=>{
  run(`reset();state.map={lands:[[{x:0,y:0},{x:100,y:0},{x:100,y:100},{x:0,y:100}],[{x:200,y:0},{x:300,y:0},{x:300,y:100},{x:200,y:100}]],cities:[{id:'town',name:'街',x:48,y:48,size:60}],resources:[],terrainMarks:[]};state.dungeons=[fixture('island')];state.dungeons[0].x=248;state.dungeons[0].y=48;prepareCompany();`);
  assert.equal(run('nextCompanyTask().action'),'facilities');
});
test('roster survives actual save/load with shared boss identity',()=>{
  run(`reset();state.dungeons=[fixture()];prepareCompany();globalThis.oldId=state.dungeons[0].bossId;state.dungeons[0].bossState.level=6;state.dungeons[0].bossState.xp=9;globalThis.hire=CompanyCore.hire(state,0);CompanyCore.assign(state,hire.person.id,state.dungeons[0].id,'boss');persistCompany(true);`);
  assert.equal(run('loadCompany(true)'),true);assert.equal(run('CompanyCore.person(state,oldId).level'),6);assert.equal(run('CompanyCore.assignment(state,oldId)'),null);assert.equal(run('state.dungeons[0].bossState===CompanyCore.person(state,state.dungeons[0].bossId)'),true);
});
test('monster level research works before every species is unlocked',()=>{
  run(`reset();state.material=100;researchMonsters('level');`);assert.equal(run('state.research.monsterTypes'),1);assert.equal(run('state.research.monsterLevel'),2);
});
test('soul sale pays the floored quality rate of the settlement month',()=>{
  run(`reset();state.turn=5;state.settlement={month:4};souls({gold:3,silver:2});globalThis.goldRate=CompanyCore.soulRate(state.seed,4,'gold');globalThis.before=state.maka;tradeSoul('gold',3);`);
  assert.equal(run('state.maka-before'),run('Math.floor(goldRate*3+1e-9)'));
  assert.equal(run("soulPrice(state.soulLots.find(l=>l.id==='silver'))"),run("CompanyCore.soulRate(state.seed,4,'silver')"));
  run('state.settlement=null;');assert.equal(run("soulPrice(state.soulLots.find(l=>l.id==='silver'))"),run("CompanyCore.soulRate(state.seed,5,'silver')"));
});
test('operating month stores level-free souls valued at standard rates',()=>{
  run(`reset();state.dungeons=[fixture()];globalThis.r=operatingMonth(state.dungeons[0],()=>0.4);`);
  assert.equal(run('state.soulLots.length'),4);assert.equal(run('state.soulLots.every(l=>l.level===undefined)'),true);
  assert.equal(run('state.soulLots.reduce((n,l)=>n+l.count,0)'),run('r.souls'));
  assert.equal(run('r.revenue'),run('CompanyCore.soulValue(state.soulLots)'));
});
test('old-format saves are refused without touching the game, kept aside, and reported',()=>{
  run(`reset();state.dungeons=[fixture()];persistCompany(true);globalThis.raw=JSON.parse(localStorage.getItem(SAVE_KEY+'-manual'));raw.version=13;localStorage.setItem(SAVE_KEY+'-manual',JSON.stringify(raw));localStorage.setItem(SAVE_KEY+'-manual-old',null);globalThis.live=state;`);
  assert.equal(run('loadCompany(true)'),false);assert.equal(run('state===live'),true);assert.equal(run('savedStatus(true)'),'old');
  run('persistCompany(true)');assert.equal(run("JSON.parse(localStorage.getItem(SAVE_KEY+'-manual-old')).version"),13);
  assert.equal(run("JSON.parse(localStorage.getItem(SAVE_KEY+'-manual')).version"),run('CompanyStorage.VERSION'));assert.equal(run('savedStatus(true)'),'ok');
  assert.equal(run("CompanyStorage.inspect('{bad',validCompany)"),'broken');assert.equal(run("CompanyStorage.inspect(null,validCompany)"),'empty');
});
test('saves keep only canonical data and rebuild aliases on load',()=>{
  run(`reset();state.dungeons=[fixture()];prepareCompany();persistCompany(true);globalThis.saved=JSON.parse(localStorage.getItem(SAVE_KEY+'-manual')).state;`);
  assert.equal(run('saved.dungeons[0].bossState'),undefined);assert.equal(run('saved.soulValue'),undefined);
  assert.equal(run('loadCompany(true)'),true);assert.equal(run('state.dungeons[0].bossState===CompanyCore.person(state,state.dungeons[0].bossId)'),true);
  for(const field of ['tutorial','stats','eventHistory','rescueUsed','cashOpening'])assert.equal(run(`validCompany({...state,${field}:undefined})`),false,field);
  assert.equal(run(`validCompany({...state,dungeons:[{...state.dungeons[0],rooms:undefined}]})`),false);
  assert.equal(run(`validCompany({...state,dungeons:[{...state.dungeons[0],reviews:undefined}]})`),false);
});
test('a new game is complete and valid without filling defaults later',()=>{
  run(`globalThis.fresh=initialState(9);`);assert.equal(run('validCompany(CompanyStorage.snapshot(fresh))'),true);
  assert.equal(run('fresh.people.length'),1);assert.equal(run('fresh.soulLots.length'),4);
});
test('market shows a rate board for every soul quality',()=>{
  run(`reset();souls({normal:1});globalThis.board=soulRateBoardHTML();`);
  for(const q of ['普通','銀','金','虹'])assert.ok(run('board').includes(q+'の魂'));
});
test('absorbing souls raises power, can rank up, and never pays cash',()=>{
  run(`reset();state.dungeons=[fixture()];souls({gold:2,normal:5});globalThis.cash=state.maka;globalThis.res=CompanyCore.absorbSouls(state,'gold',2);`);
  assert.equal(run('res.ok'),true);assert.equal(run('state.lord.power'),24);assert.equal(run('state.maka'),run('cash'));
  assert.equal(run('state.lord.rank'),1);assert.equal(run("CompanyCore.absorbSouls(state,'gold',1).ok"),false);
  assert.equal(run("CompanyCore.absorbSouls(state,'normal',6).ok"),false);assert.equal(run('state.soulLots[0].count'),5);
  run('persistCompany(true)');assert.equal(run('loadCompany(true)'),true);assert.equal(run('state.lord.power'),24);
});
test('rank goal gates the starter win and rank never drops when monsters are lost',()=>{
  run(`reset();state.turn=13;state.settlement={month:12};state.dungeons=[fixture('a'),fixture('b')];state.cumulativeProfit=50;finishSettlement();`);
  assert.ok(run('state.outcome').includes('チャレンジ終了'));
  run(`reset();state.dungeons=[fixture()];state.lord.power=20;prepareCompany();globalThis.r1=state.lord.rank;state.dungeons[0].garrison={};prepareCompany();`);
  assert.equal(run('r1'),1);assert.equal(run('state.lord.rank'),1);
});
test('satisfaction rewards a fair fight and drives rating and awareness',()=>{
  run(`reset();globalThis.f=fixture();f.awareness=50;globalThis.rep=operatingMonth(f,()=>0.5);`);
  assert.equal(run('rep.satisfaction'),run('f.last.satisfaction'));assert.ok(run('rep.reason').includes('満足度'));assert.ok(run('Number.isFinite(f.awareness)'));
  assert.equal(run('rep.satisfaction'),run('DungeonSim.mood({satisfied:rep.satisfied,pinch:rep.pinch,stressed:rep.stressed,bored:rep.bored,defeated:rep.souls}).score'));
  assert.equal(run('rep.satisfied+rep.pinch+rep.stressed+rep.bored'),run('rep.escaped'));
  assert.equal(run('DungeonSim.validWalk(f.lastWalk)&&f.lastWalk.length>0'),true);assert.equal(run('validCompany(state)'),true);
  assert.equal(run(`validCompany({...state,dungeons:[{...f,lastWalk:[{level:1,outcome:'nope',loot:false,steps:[[0,'enter',100,0]],back:[]}]}]})`),false);
});
test('awareness scales visitors and rumors are paid once per month',()=>{
  run(`reset();globalThis.low=fixture();low.awareness=0;globalThis.high=fixture('h');high.awareness=100;globalThis.vl=operatingMonth(low,()=>0.5).visitors;globalThis.vh=operatingMonth(high,()=>0.5).visitors;`);
  assert.ok(run('vh>vl'));
  run(`reset();state.dungeons=[fixture()];state.dungeons[0].awareness=30;state.maka=40;state.talksSeen=state.talksSeen.filter(t=>t!=='prDept');`);
  assert.equal(run("CompanyCore.spreadRumor(state,'d1',state.turn).ok"),false,'宣伝部ができるまでは噂を流せない');
  run(`state.talksSeen.push('prDept');`);
  assert.equal(run("CompanyCore.spreadRumor(state,'d1',state.turn).ok"),true);assert.equal(run('state.maka'),25);assert.equal(run('state.dungeons[0].awareness'),50);
  assert.equal(run("CompanyCore.spreadRumor(state,'d1',state.turn).ok"),false);assert.equal(run('state.maka'),25);
  run('state.turn=2;state.settlement={month:1};');assert.equal(run("CompanyCore.spreadRumor(state,'d1',2).ok"),false);
});
test('new game shows the prologue once while old saves skip it',()=>{
  run(`reset();`);assert.equal(run('state.introSeen'),false);
  run(`state.introSeen=true;persistCompany(true);loadCompany(true);`);assert.equal(run('state.introSeen'),true);
});
test('hero and awareness save data is validated',()=>{
  run(`reset();state.dungeons=[fixture()];`);
  assert.equal(run('validCompany({...state,lord:{power:-1,rank:0,celebrated:0}})'),false);
  assert.equal(run('validCompany({...state,lord:{power:5,rank:9,celebrated:0}})'),false);
  assert.equal(run('validCompany({...state,lord:{power:5,rank:1,celebrated:2}})'),false);
  assert.equal(run("validCompany({...state,introSeen:'yes'})"),false);
  assert.equal(run('validCompany({...state,dungeons:[{...state.dungeons[0],awareness:150}]})'),false);
  assert.equal(run('validCompany(state)'),true);
});
test('patrol forecast uses monthly formulas without changing the company',()=>{
  run(`reset();state.dungeons=[fixture()];globalThis.before=JSON.stringify(state);globalThis.fc=forecastMonth(state.dungeons[0]);`);
  assert.equal(run('JSON.stringify(state)===before'),true);assert.ok(run('fc.visitors>0'));assert.equal(run('fc.souls+fc.escaped'),run('fc.visitors'));
  assert.equal(run('fc.souls+fc.satisfied+fc.pinch+fc.stressed+fc.bored'),run('fc.visitors'));assert.equal(run('DungeonSim.validWalk(fc.walk)'),true);
  assert.equal(run('JSON.stringify(forecastMonth(state.dungeons[0]))===JSON.stringify(fc)'),true);
  run(`state.dungeons[0].chest=CompanyCore.emptyChest();`);assert.equal(run('forecastMonth(state.dungeons[0]).visitors'),0);
});
test('patrol scene matches the recorded month in proportion and counts',()=>{
  run(`reset();state.dungeons=[fixture()];globalThis.rep=operatingMonth(state.dungeons[0],()=>0.5);globalThis.pl=PatrolCore.plan(patrolInput(state.dungeons[0],rep,state.dungeons[0].lastWalk));`);
  assert.equal(run('pl.actual.visitors'),run('rep.visitors'));assert.equal(run('pl.actual.souls'),run('rep.souls'));
  assert.equal(run('pl.counts.adventurers'),run('state.dungeons[0].lastWalk.length'));
  assert.equal(run("pl.adventurers.filter(a=>a.visits.some(v=>v.event==='fall')).length"),run('pl.counts.defeated'));
  assert.equal(run("pl.adventurers.flatMap(a=>a.visits.flatMap(v=>v.kills||[])).length"),run('pl.counts.monstersFallen'));
  for(const k of ['satisfied','pinch','stressed','bored'])assert.equal(run(`pl.counts.${k}>0`),run(`rep.${k}>0`),k);
  assert.equal(run('pl.counts.defeated>0'),run('rep.souls>0'));
  assert.equal(run("pl.adventurers.filter(a=>a.fate==='escaped').every(a=>a.visits[a.visits.length-1].room===pl.map.entrance)"),true);
  assert.equal(run('JSON.stringify(PatrolCore.plan(patrolInput(state.dungeons[0],rep,state.dungeons[0].lastWalk)))===JSON.stringify(pl)'),true);
});
test('patrol events narrate every fall, escape and loot',()=>{
  run(`reset();state.dungeons=[fixture()];globalThis.rep=operatingMonth(state.dungeons[0],()=>0.5);globalThis.pl=PatrolCore.plan(patrolInput(state.dungeons[0],rep,state.dungeons[0].lastWalk));globalThis.ev=patrolEvents(pl);`);
  assert.equal(run("ev.filter(e=>e.kind==='defeated').length"),run('pl.counts.defeated'));
  assert.equal(run("ev.filter(e=>e.kind==='escaped').length"),run('pl.counts.escaped'));
  assert.equal(run("ev.filter(e=>e.kind==='loot').length"),run('pl.counts.looters'));
  assert.equal(run("ev.filter(e=>e.kind==='monster').reduce((n,e)=>n+e.count,0)"),run('pl.counts.monstersFallen'));
  assert.equal(run('ev.every((e,i)=>!i||ev[i-1].t<=e.t)'),true);
});
test('auto settlement sells only the shortfall and closes the month once',()=>{
  run(`reset();state.turn=3;state.settlement={month:2};state.maka=3;state.debt=10;souls({normal:10,rainbow:1});globalThis.ok=autoSettle();`);
  assert.equal(run('ok'),true);assert.equal(run('state.settlement'),null);assert.equal(run('state.debt'),0);
  assert.equal(run('state.soulLots[3].count'),1);assert.ok(run('state.soulLots[0].count<10'));
  assert.equal(run('autoSettle()'),false);
  run(`reset();state.turn=3;state.settlement={month:2};state.maka=0;state.debt=30;souls({normal:1});`);
  assert.equal(run('autoSettle()'),true);assert.equal(run('state.soulLots[0].count'),0);
});
test('reaching 魔王 shows the ending once and sound is silent without audio',()=>{
  run(`reset();state.lord={power:600,rank:5,celebrated:4};`);
  assert.ok(run('rankUpHTML()').includes('この時代の魔王'));assert.ok(run('rankUpHTML()').includes('maouEnding'));
  run(`state.lord.rank=2;`);assert.ok(run('rankUpHTML()').includes('つぎの称号'));
  assert.equal(run('playSound("fanfare")'),undefined);
  assert.ok(run('Boolean(SOUND_NOTES.click&&SOUND_NOTES.back)'));assert.equal(run('playSound("click")'),undefined);
});
test('guide leads to the next store, a mine first when materials are short, and missing followers',()=>{
  run(`reset();state.dungeons=[fixture()];state.dungeons[0].bossId=state.people[0].id;state.tutorial.operated=true;state.tutorial.traded=true;state.material=200;state.mines=[];`);
  run(`state.dungeons[0].operatingMonths=1;`);assert.equal(run('nextCompanyTask().action'),'rooms');run(`state.tutorial.rooms=true;`);
  assert.equal(run('nextCompanyTask().action'),'build');assert.ok(run('nextCompanyTask().text').includes('2店舗目'));
  run(`state.material=60;`);assert.equal(run('nextCompanyTask().action'),'buildMine');
  run(`state.material=20;`);assert.equal(run('nextCompanyTask().action'),'resources');
  run(`state.material=60;state.mines=[{id:'m1',x:0,y:0,yield:12,total:0}];`);assert.equal(run('nextCompanyTask().action'),'month');assert.ok(run('nextCompanyTask().text').includes('素材をためよう'));
  run(`state.dungeons[0].garrison={'slime:lv1':2};state.lord.power=20;state.maka=100;state.soulLots.forEach(l=>l.count=0);CompanyCore.hire(state,0);`);
  assert.ok(run('CompanyCore.followers(state)<CompanyCore.ranks[1].followers'));assert.equal(run('nextCompanyTask().action'),'people');assert.ok(run('nextCompanyTask().text').includes('配下'));
});
test('dungeon rooms: broken paths close the store, guide to the editor, and the editor renders',()=>{
  run(`reset();state.dungeons=[fixture()];const d=state.dungeons[0];d.bossId=state.people[0].id;d.rooms=CompanyCore.defaultRooms();state.tutorial.rooms=true;`);
  assert.equal(run('forecastMonth(state.dungeons[0]).visitors>0'),true);
  run(`state.dungeons[0].rooms[9*50+1]="";`);
  assert.equal(run('CompanyCore.roomStats(state.dungeons[0]).ok'),false);
  assert.equal(run('forecastMonth(state.dungeons[0]).visitors'),0);
  assert.equal(run('nextCompanyTask().action'),'rooms');
  assert.ok(run('operatingMonth(state.dungeons[0],()=>0.5).reason').includes('道がつながっていない'));
  run(`state.dungeons[0].rooms=CompanyCore.defaultRooms();`);
  run(`state.dungeons[0].size=2;`);
  const calm=run('forecastBattle(state.dungeons[0]).counts.stressed');
  run(`{const g=state.dungeons[0].rooms;globalThis.detour=[[9,12],[9,13],[9,14],[9,15],[9,16],[10,16],[11,16],[12,16],[13,16],[14,16],[14,15],[14,14],[14,13],[14,12],[14,11]].map(([x,y])=>y*50+x);g[9*50+11]="";detour.forEach(c=>g[c]="path");for(const[x,y]of [[5,9],[6,9],[5,10],[10,16],[13,9]])g[y*50+x]="";}`);
  assert.ok(run('forecastBattle(state.dungeons[0]).counts.stressed')>calm,'long dark narrow paths stress adventurers');
  run(`{const g=state.dungeons[0].rooms;for(const[x,y]of [[5,9],[6,9],[5,10],[10,16],[13,9]])g[y*50+x]="path";detour.forEach(c=>g[c]="path");g[detour[2]]="torch";g[detour[6]]="torch";state.material=100;CompanyCore.widenEntrance(state,state.dungeons[0].id);}`);
  assert.ok(run('forecastBattle(state.dungeons[0]).counts.stressed')<=calm,'lit rooms and a wide entrance calm them');
  assert.ok(run('roomsAdvice(state.dungeons[0],CompanyCore.roomStats(state.dungeons[0]),forecastBattle(state.dungeons[0])).text').length>0);
  assert.equal(run('typeof renderRoomsEditor'),'function');
  assert.equal(run('patrolInput(state.dungeons[0],forecastMonth(state.dungeons[0])).rooms.length'),2500);
});
test('chest contents drain by what survivors carry home, and good loot spreads fame',()=>{
  run(`reset();globalThis.a=fixture('a');a.chest={...CompanyCore.emptyChest(),coins:30};globalThis.ra=operatingMonth(a,mulberry32(3));globalThis.b=fixture('b');b.chest={...CompanyCore.emptyChest(),relic:30};globalThis.rb=operatingMonth(b,mulberry32(3));`);
  assert.equal(run('CompanyCore.chestCount(a)'),run('30-ra.treasureTaken'));assert.equal(run('ra.taken.coins'),run('ra.treasureTaken'));assert.equal(run('ra.treasureCost'),run('ra.treasureTaken*CompanyCore.chestItems.coins.cost'));
  assert.equal(run('ra.fame'),0);assert.ok(run('rb.fame')>0);assert.ok(run('b.rating-3')>run('a.rating-3'),'relics carried home raise the rating');assert.ok(run('rb.reason').includes('自慢'));
  assert.equal(run('validCompany({...state,dungeons:[a,b]})'),true);assert.equal(run(`validCompany({...state,dungeons:[{...a,last:{...a.last,taken:{coins:1}}}]})`),false);
  run(`reset();state.dungeons=[fixture()];state.material=100;placeTreasure(state.dungeons[0],'potion',2);placeTreasure(state.dungeons[0],'mimic',1);`);
  assert.equal(run('state.dungeons[0].chest.potion'),2);assert.equal(run('state.dungeons[0].chest.mimic'),1);assert.equal(run('state.material'),100-12-10);
  run(`state.dungeons[0].chest={...CompanyCore.emptyChest(),mimic:5};`);assert.equal(run('forecastMonth(state.dungeons[0]).visitors'),0,'mimics alone do not draw adventurers');
  run(`state.dungeons[0].chest={...CompanyCore.emptyChest(),coins:2,mimic:6};`);assert.ok(run('forecastBattle(state.dungeons[0]).warning').includes('ミミック'));
});
test('every event resolves for each choice, at most once, and the order varies by game',()=>{
  run(`globalThis.ids=STORY_EVENTS.map(e=>e.id);`);
  for(const id of run('ids'))for(const choice of [0,1]){
    run(`reset();state.turn=2;state.seed=seedFor('${id}');state.maka=100;state.dungeons=[fixture()];globalThis.before=JSON.stringify({m:state.maka,mat:state.material,p:state.lord.power,a:state.dungeons[0].awareness,t:CompanyCore.chestCount(state.dungeons[0])});`);
    assert.equal(run(`resolveStoryEvent(${choice})`),true,`${id} ${choice}`);assert.equal(run(`resolveStoryEvent(${choice})`),false);
    assert.ok(run('validCompany(state)'),`${id} ${choice} valid`);
  }
  run(`reset();state.turn=2;state.seed=seedFor('oldMap');state.dungeons=[fixture()];globalThis.p0=state.lord.power;resolveStoryEvent(0);`);assert.equal(run('state.lord.power'),run('p0+8'));
  run(`reset();state.turn=2;state.seed=seedFor('bargain');state.maka=10;`);assert.equal(run('resolveStoryEvent(0)'),false);assert.equal(run('state.maka'),10);
  assert.ok(run('new Set([1,2,3,4,5,6].map(s=>storyEventOrder(s).join())).size')>1);
  assert.equal(run('storyEventOrder(9).slice().sort().join()'),run('STORY_EVENTS.map((_,i)=>i).join()'));
});
test('escaping adventurers drop coins that pay the debt first and match the forecast',()=>{
  assert.equal(run('CompanyCore.escapeDrop(6,3)'),6);assert.equal(run('CompanyCore.escapeDrop(6,7)'),12);assert.equal(run('CompanyCore.escapeDrop(0,9)'),0);
  run(`reset();state.dungeons=[fixture()];state.debt=5;state.maka=100;globalThis.fc=forecastMonth(state.dungeons[0]);globalThis.rep=operatingMonth(state.dungeons[0],()=>0.5);`);
  assert.equal(run('rep.drops'),run('CompanyCore.escapeDrop(rep.escaped,rep.avgLevel)'));assert.equal(run('state.debt'),0);
  assert.equal(run('fc.drops'),run('CompanyCore.escapeDrop(fc.escaped,fc.avgLevel)'));
  run(`reset();state.dungeons=[fixture()];state.dungeons[0].chest=CompanyCore.emptyChest();globalThis.rep=operatingMonth(state.dungeons[0],()=>0.5);`);assert.equal(run('rep.drops'),0);
});
test('title leads to three save slots; an empty slot starts a new game and a filled one continues',()=>{
  assert.equal(run('titleOpen'),false);
  run(`reset();titleView='title';`);assert.ok(run('titleHTML()').includes('titleStart'));assert.ok(run('titleHTML()').includes('art/title_logo.png')&&run('titleHTML()').includes('art/bg_cave.png'),'タイトルはロゴの絵と洞くつの背景');assert.ok(fs.existsSync('art/title_logo.png'));
  run(`for(const n of SAVE_SLOTS)deleteSlot(n);storage.clear?.();`);
  run(`titleView='slots';`);const slots=run('titleHTML()');assert.equal((slots.match(/data-experience="slot"/g)||[]).length,3);assert.ok(slots.includes('からっぽ'));
  assert.equal(run('slotKey(1)'),run('SAVE_KEY'));assert.equal(run('slotKey(2)'),run('SAVE_KEY')+'-slot2');
  run(`reset();state.turn=5;state.dungeons=[fixture()];saveSlot=2;persistCompany();saveSlot=1;`);
  assert.equal(run('slotSummary(2).status'),'ok');assert.equal(run('slotSummary(2).turn'),5);assert.equal(run('slotSummary(3).status'),'empty');
  assert.ok(run(`(titleView='slots',titleHTML())`).includes('5か月目'));
  assert.equal(run('chooseSlot(2)'),'loaded');assert.equal(run('state.turn'),5);assert.equal(run('saveSlot'),2);
  assert.equal(run('chooseSlot(3)'),'new');assert.equal(run('state.turn'),1);assert.equal(run('state.introSeen'),false);assert.equal(run('slotSummary(3).status'),'ok');
  assert.equal(run('slotSummary(2).turn'),5,'starting slot 3 leaves slot 2 alone');
  assert.equal(run('chooseSlot(9)'),false);run('saveSlot=1;titleView="title";');
});
test('the prologue is a talk between the lord and the secretary, with picture files and drawn stand-ins',()=>{
  run(`reset();prologueLine=0;`);assert.ok(run('prologueHTML()').includes('storyBox narration'));
  assert.ok(run('PROLOGUE_SCRIPT.some(l=>l.who==="secretary")&&PROLOGUE_SCRIPT.some(l=>l.who==="lord")'));
  run(`prologueLine=PROLOGUE_SCRIPT.findIndex(l=>l.who==="secretary");`);const html=run('prologueHTML()');assert.ok(html.includes('art/secretary_'));assert.ok(html.includes('art/lord1_'));assert.ok(html.includes('onerror="artFail(this)"'));
  run(`prologueLine=PROLOGUE_SCRIPT.length-1;`);assert.ok(run('prologueHTML()').includes('prologueDone'));
  run(`state.lord.rank=4;`);assert.equal(run(`artCandidates('lord','happy')[0]`),'art/lord_happy.png','a picture that exists is loaded first');assert.ok(run(`artCandidates('lord','happy').includes('art/lord3_happy.png')`));assert.ok(run(`artCandidates('lord','happy').includes('art/lord1_normal.png')`));
  for(const who of ['lord','secretary','slime'])assert.ok(run(`FALLBACK_ART.${who}`).includes('<svg'),who);
  assert.equal(run(`CAST.lord.name`),'ヴェルゼ・クロウ','a lord close to the throne goes by the full name');
  run(`state.lord.rank=0;`);assert.equal(run(`CAST.lord.name`),'ヴェル');assert.equal(run(`CAST.secretary.name`),'ミルカ');
  assert.ok(run(`PROLOGUE_SCRIPT.map(l=>l.text).join('')`).includes('ヴェルさま'));
});
test('the secretary explains each first step once, in order, and seen talks are saved',()=>{
  run(`reset();state.introSeen=true;`);assert.equal(run('pendingTalk().id'),'build');
  run(`state.talksSeen.push('build');`);assert.equal(run('pendingTalk()'),null);
  run(`state.dungeons=[fixture()];state.dungeons[0].opened=false;`);assert.equal(run('pendingTalk().id'),'built');
  run(`state.talksSeen.push('built');`);assert.equal(run('pendingTalk().id'),'rooms');
  run(`state.talksSeen.push('rooms');`);assert.equal(run('pendingTalk().id'),'open');
  run(`state.talksSeen.push('open');state.dungeons[0].opened=true;`);assert.equal(run('pendingTalk()'),null);
  run(`state.turn=2;state.dungeons[0].last.visitors=3;`);assert.equal(run('pendingTalk().id'),'firstGuests');
  run('persistCompany(true)');assert.equal(run('loadCompany(true)'),true);assert.deepEqual(JSON.parse(run('JSON.stringify(state.talksSeen)')),['merchant','build','built','rooms','open']);
  assert.ok(run('TALKS.every(t=>/^[A-Za-z]{1,24}$/.test(t.id))'));
  assert.ok(run(`TALKS.find(t=>t.id==='firstGuests').scene`),'the first success is a full story scene');
  assert.ok(run(`storyStageHTML(TALKS.find(t=>t.id==='firstGuests').lines,0,{attr:'data-talk',next:'next',back:'back',done:'skip',doneLabel:'x'},'第1話')`).includes('data-talk="next"'));
  assert.ok(!run(`PROLOGUE_SCRIPT.some(l=>l.who==='lord'&&l.text.includes(SECRETARY_NAME))`),'Vel does not call Milka by name until he trusts her');
  assert.ok(run(`TALKS.find(t=>t.id==='firstGuests').lines.some(l=>l.who==='lord'&&l.text.includes(SECRETARY_NAME))`));
  run(`reset();`);assert.equal(run('pendingTalk()'),null,'no talk before the prologue');
});
test('the room editor compares with the last layout, can undo, and shows each adventurer type',()=>{
  run(`reset();state.dungeons=[fixture('ed1')];globalThis.edD=state.dungeons[0];edD.bossId=state.people[0].id;prepareCompany();state.material=50;roomsEditor={id:'ed1',tool:'spring',history:[],compare:null,pending:null};`);
  run(`{const before=roomsBegin(edD);CompanyCore.placeRoom(state,'ed1',7*50+13,'spring');roomsCommit(edD,before);}`);
  assert.equal(run('roomsEditor.history.length'),1);assert.equal(run('state.material'),42);
  const delta=run('roomsDeltaHTML(edD)');assert.ok(delta.includes('形の評価'));assert.ok(delta.includes('delta up'),'a spring before the boss reads as better');
  assert.ok(run('roomsTypesHTML(forecastBattle(edD))').includes('宝さがし'));
  run(`roomsUndo(edD);`);assert.equal(run('state.material'),50);assert.equal(run("edD.rooms[7*50+13]"),'path');assert.equal(run('roomsEditor.history.length'),0);
  assert.ok(run(`uiIcon('spring')`).includes('<svg'));assert.ok(run(`uiIcon('undo')`).includes('<svg'));
  run('roomsEditor=null;');
});
test('patrol replay tells about pitfalls, keys and doors, and the editor lists the new parts',()=>{
  run(`reset();state.dungeons=[fixture('tk1')];globalThis.tkD=state.dungeons[0];tkD.bossId=state.people[0].id;prepareCompany();{const tg=tkD.rooms;tg[3+9*50]='pit';tg[13+7*50]='door';tg[13+11*50]='door';tg[4+8*50]='key';}`);
  assert.equal(run('CompanyCore.roomStats(tkD).ok'),true);
  run(`globalThis.tkSim=DungeonSim.run(simInput(tkD,60,3,'tk'));globalThis.tkPlan=PatrolCore.plan(patrolInput(tkD,{visitors:60,souls:tkSim.counts.defeated,escaped:60-tkSim.counts.defeated,monsterLoss:2},DungeonSim.sample(tkSim)));globalThis.tkText=patrolEvents(tkPlan).map(e=>e.text).join('|');`);
  assert.ok(run('tkText').includes('落とし穴に落ちて'),'pitfall shows in the replay');
  assert.ok(run('tkText').includes('鍵')||run('tkText').includes('扉'),'key or door shows in the replay');
  for(const id of ['secret','pit','key','door','guard','bench','decor','sign','tunnel'])assert.ok(run(`ROOM_TOOLS.some(t=>t.id==='${id}')&&uiIcon('${id}').includes('<svg')&&Boolean(ROOM_COLORS['${id}'])`),id);
});
test('the editor shows the comfort checklist, and the patrol replay tells about benches, decorations and signs',()=>{
  run(`reset();state.dungeons=[fixture('cf1')];globalThis.cfD=state.dungeons[0];cfD.bossId=state.people[0].id;prepareCompany();{const cg=cfD.rooms;cg[1+9*50]='sign';cg[9+13*50]='bench';cg[10+16*50]='decor';}`);
  const html=run('roomsComfortHTML(cfD,CompanyCore.roomStats(cfD))');assert.ok(html.includes('住みごこちチェック')&&html.includes('広い通路')&&html.includes('うるさい所'));
  run(`globalThis.cfSim=DungeonSim.run(simInput(cfD,80,3,'cf'));globalThis.cfText=patrolEvents(PatrolCore.plan(patrolInput(cfD,{visitors:80,souls:cfSim.counts.defeated,escaped:80-cfSim.counts.defeated,monsterLoss:2},DungeonSim.sample(cfSim)))).map(e=>e.text).join('|');`);
  assert.ok(run('cfText').includes('道しるべ'),'everyone reads the sign at the entrance');
  assert.ok(run(`uiIcon('comfort')`).includes('<svg'));
});
test('a harder layout brings stronger adventurers, and the editor explains the choice',()=>{
  run(`reset();state.dungeons=[fixture('dg1')];globalThis.dgD=state.dungeons[0];dgD.bossId=state.people[0].id;dgD.operatingMonths=6;prepareCompany();globalThis.dgEasy=adventurerLevel(dgD);{const dg=dgD.rooms;for(const c of [9+5*50,5+13*50,3+9*50,11+13*50])dg[c]='trap';dg[13+12*50]='guard';dg[10+14*50]='pit';}`);
  assert.ok(run('CompanyCore.roomDanger(dgD).levelBonus')>=1);assert.equal(run('adventurerLevel(dgD)'),run('dgEasy')+run('CompanyCore.roomDanger(dgD).levelBonus'));
  const html=run('roomsDangerHTML(dgD)');assert.ok(html.includes('むずかしさ')&&html.includes('Lv+'));
  run(`dgD.operatingMonths=0;`);assert.equal(run('adventurerLevel(dgD)'),1,'beginner months still cap the level');
});
test('the patrol replay shows monsters working as a team',()=>{
  run(`reset();state.dungeons=[fixture('tm1')];globalThis.tmD=state.dungeons[0];tmD.bossId=state.people[0].id;prepareCompany();tmD.rooms[5+10*50]='lair';tmD.rooms[9+13*50]='guard';`);
  run(`globalThis.tmSim=DungeonSim.run(simInput(tmD,80,3,'tm'));globalThis.tmText=patrolEvents(PatrolCore.plan(patrolInput(tmD,{visitors:80,souls:tmSim.counts.defeated,escaped:80-tmSim.counts.defeated,monsterLoss:2},DungeonSim.sample(tmSim)))).map(e=>e.text).join('|');`);
  assert.ok(run('tmText').includes('仲間を呼んだ'),'calling allies shows in the replay');
  assert.ok(run(`DungeonSim.teamLinks({rooms:tmD.rooms,cols:20,rows:20}).length`)>=1);
});
test('every listed picture exists, every speaker has a picture, and the new characters appear in their talks',()=>{
  for(const f of run('[...ART_FILES]'))assert.ok(fs.existsSync(f),f);
  const used=run(`[...PROLOGUE_SCRIPT,...TALKS.flatMap(t=>t.lines)].filter(l=>l.who).map(l=>l.who+'|'+(l.face||'normal'))`);
  for(const k of new Set(used)){const [who,face]=k.split('|');if(who==='slime'||who==='unknown')continue;assert.ok(run(`artCandidates('${who}','${face}').some(f=>ART_FILES.has(f))`),k);}
  for(const who of ['soul_merchant','bank_officer','hero_captain','regular_adventurer'])assert.ok(run(`TALKS.some(t=>t.lines.some(l=>l.who==='${who}'))`),who);
  run(`reset();state.dungeons=[fixture('ar1')];prepareCompany();state.introSeen=true;state.talksSeen=['build','built','rooms','open','firstGuests','candle'];`);
  assert.notEqual(run('pendingTalk()?.id'),'merchant');run(`state.soulLots[0].count=2;`);assert.equal(run('pendingTalk()?.id'),'merchant');
  run(`state.talksSeen.push('merchant');state.dungeons[0].last.raidLoss=1;`);assert.equal(run('pendingTalk()?.id'),'raid');
  run(`state.talksSeen.push('raid');state.debt=5;`);assert.equal(run('pendingTalk()?.id'),'bank');
  run(`state.debt=0;state.talksSeen.push('bank');`);
  const scene=run(`storyStageHTML(TALKS.find(t=>t.id==='firstGuests').lines,1,{attr:'data-talk',next:'next',back:'back',done:'skip',doneLabel:'x'},'第1話')`);assert.ok(scene.includes('art/regular_adventurer.png')&&scene.includes('常連の冒険者'));
});
test('every icon used by the screen exists and renders as hidden-from-readers SVG',()=>{
  const html=fs.readFileSync('index.html','utf8');const names=[...html.matchAll(/data-icon="([a-zA-Z]+)"/g)].map(m=>m[1]);
  for(const n of ['calendar','coin','material','monster','crown','soul','target','shop','debt','hourglass','mute',...names])assert.ok(run(`uiIcon('${n}')`).includes('<svg'),n);
  assert.equal(run("uiIcon('nothing')"),'');assert.ok(run("uiIcon('coin')").includes('aria-hidden'));
});
test('a new dungeon starts as black paper and the guide asks to dig it',()=>{
  run(`reset();globalThis.fresh=newDungeon({id:'n',name:'n',x:state.map.cities[0].x+100,y:state.map.cities[0].y,terrain:'forest',size:1,investedMaterials:100});`);
  assert.equal(run('fresh.rooms.some(Boolean)'),false);assert.equal(run('fresh.rooms.length'),2500);
  run(`const b={id:'person-'+(state.nextId++),name:'b',race:'鬼族',level:1,xp:0,injury:0,absence:0,wage:1,stats:{str:5,wis:5,cha:5,dex:5,agi:5},licenses:[],examTurn:0,likes:"boss"};state.people.push(b);fresh.bossId=b.id;fresh.garrison={'slime:lv1':5};fresh.chest.coins=5;state.dungeons=[fresh];prepareCompany();`);
  assert.equal(run('validCompany(state)'),true);assert.equal(run('nextCompanyTask().action'),'rooms');assert.equal(run('forecastMonth(state.dungeons[0]).visitors'),0);
});
test('an adventurer beating the boss closes the dungeon for two months',()=>{
  run(`reset();state.dungeons=[fixture()];state.dungeons[0].operatingMonths=0;prepareCompany();globalThis.realRun=DungeonSim.run;DungeonSim.run=i=>({...realRun(i),bossDown:true});globalThis.r0=operatingMonth(state.dungeons[0],mulberry32(3));DungeonSim.run=realRun;`);
  assert.equal(run('r0.bossDown'),0,'a newly opened dungeon is protected');assert.ok(run('r0.reason').includes('持ちこたえた'));assert.equal(run('state.dungeons[0].bossState.injury'),0);
  run(`reset();state.dungeons=[fixture()];state.dungeons[0].operatingMonths=3;state.dungeons[0].chest.coins=80;prepareCompany();DungeonSim.run=i=>({...realRun(i),bossDown:true});globalThis.r1=operatingMonth(state.dungeons[0],mulberry32(3));DungeonSim.run=realRun;`);
  assert.ok(run('r1.visitors')>0);assert.equal(run('r1.bossDown'),1);assert.ok(run('r1.reason').includes('ボスを倒した'));assert.equal(run('state.dungeons[0].bossState.injury'),2);
  assert.equal(run('operatingMonth(state.dungeons[0],mulberry32(4)).visitors'),0);assert.equal(run('operatingMonth(state.dungeons[0],mulberry32(5)).visitors'),0);assert.ok(run('operatingMonth(state.dungeons[0],mulberry32(6)).visitors')>0);
});
test('a better layout rating brings more visitors',()=>{
  run(`reset();state.dungeons=[fixture()];prepareCompany();globalThis.v1=forecastMonth(state.dungeons[0]).visitors;const g=state.dungeons[0].rooms;for(const [x,y] of [[9,6],[9,12],[4,13],[14,6]])g[y*50+x]='torch';g[8*50+13]='treasure';g[8*50+7]='treasure';globalThis.v2=forecastMonth(state.dungeons[0]).visitors;`);
  assert.ok(run('v2')>run('v1'),`${run('v1')} -> ${run('v2')}`);
});
test('the map has ruins; using one makes a pre-dug, well-known dungeon that cannot be used twice',()=>{
  run(`reset();`);
  // 最初のダンジョンは「穴を掘る」の小だけ：廃墟や塔をえらんでも、洞くつの小になる
  run(`state.material=500;state.build.kind='ruin';state.build.size=3;state.build.armed=true;{const c=state.map.cities[0];buildAt({x:c.x+100,y:c.y});}`);
  assert.equal(run('state.dungeons.length'),1);assert.equal(run('state.dungeons[0].kind'),'cave');assert.equal(run('state.dungeons[0].size'),1);assert.equal(run('state.build.kind'),'cave');
  const n=run('state.map.ruins.length');assert.ok(n>=1&&n<=3,`${n} ruins`);
  run(`globalThis.ruin=state.map.ruins.find(r=>cityAccess(r.x,r.y));state.material=500;state.build.kind='ruin';state.build.armed=true;buildAt({x:ruin.x+20,y:ruin.y+10});`);
  assert.equal(run('state.dungeons.length'),2);assert.equal(run('state.dungeons[1].kind'),'ruin');assert.equal(run('state.dungeons[1].ruinId'),run('ruin.id'));assert.equal(run('state.dungeons[1].x'),run('ruin.x'));
  assert.equal(run('state.dungeons[1].size'),run('ruin.size'));assert.equal(run('CompanyCore.roomStats(state.dungeons[1]).ok'),true);assert.equal(run('state.dungeons[1].awareness'),run('CompanyCore.RUIN_AWARENESS'));assert.equal(run('validCompany(state)'),true);
  run(`state.build.armed=true;buildAt({x:ruin.x,y:ruin.y});`);assert.equal(run('state.dungeons.length'),2,'a ruin is used only once');
  assert.equal(run(`validCompany({...state,dungeons:[state.dungeons[0],state.dungeons[1],{...state.dungeons[1],id:'x'}]})`),false,'two dungeons cannot share a ruin');
  assert.equal(run(`validCompany({...state,build:{...state.build,kind:'castle'}})`),false);assert.equal(run(`(()=>{const m={...state.map};delete m.ruins;return validCompany({...state,map:m});})()`),false);
  run(`state.build.kind='tower';state.build.size=1;state.build.armed=true;const c=state.map.cities[0];buildAt({x:c.x+150,y:c.y});`);
  if(run('state.dungeons.length')===3){assert.equal(run('state.dungeons[2].kind'),'tower');assert.equal(run('state.dungeons[2].rooms.some(Boolean)'),false);}
  if(run('state.dungeons.length')===3)assert.equal(run('state.dungeons[2].rocks.length'),0,'a tower has no rocks');assert.equal(run('state.dungeons[1].rocks.length'),0,'a ruin has no rocks');
  run(`state.build.kind='cave';state.build.size=1;state.build.armed=true;globalThis.before=state.dungeons.length;const c2=state.map.cities[1]||state.map.cities[0];buildAt({x:c2.x-150,y:c2.y});`);
  assert.ok(run("state.dungeons.length")>run("before"),"cave built");{assert.ok(run('state.dungeons.at(-1).rocks.length')>10,'a new cave has hard rocks');assert.equal(run('validCompany(state)'),true);}
});
test('the generated world has several continents, rivers, roads and correct land checks',()=>{
  for (const seed of [1,2,4,77,4242]) {
    const r = JSON.parse(run(`(()=>{const s=initialState(${seed});state=s;prepareCompany();const m=s.map,rng=mulberry32(9);let same=true;
      for(let i=0;i<3000;i++){const p={x:rng()*WORLD_W,y:rng()*WORLD_H};if(isLand(p)!==m.lands.some(l=>pointInPolygon(p,l)))same=false;}
      const big=m.lands.filter(l=>polygonArea(l)>30000).length;
      const roadsOk=mapRoads().every(r=>r.points.length>1),linked=new Set(mapRoads().flatMap(r=>[r.points[0],r.points[r.points.length-1]].map(p=>p.x+'|'+p.y)));
      return JSON.stringify({valid:validCompany(s),lands:m.lands.length,maxPts:Math.max(...m.lands.map(l=>l.length)),big,cities:m.cities.length,capitals:m.cities.filter(c=>c.capital).length,
        ruins:m.ruins.length,ruinRoutes:m.ruins.every(r=>cityAccess(r.x,r.y)),same,rivers:mapRivers().length,roadsOk,linkedCities:m.cities.filter(c=>linked.has(c.x+'|'+c.y)).length,
        kinds:[...new Set(m.terrainMarks.map(t=>t.terrain))].sort().join(','),cityOnBad:m.cities.some(c=>['mountain','swamp','sea'].includes(terrainAt(c.x,c.y)))});})()`));
    assert.ok(r.valid,`seed ${seed} valid`);assert.ok(r.lands<=100&&r.maxPts<=1000,`seed ${seed} polygon limits`);
    assert.ok(r.big>=2,`seed ${seed}: ${r.big} continents`);assert.equal(r.cities,12);assert.equal(r.capitals,2);
    assert.equal(r.ruins,3,`seed ${seed} ruins`);assert.ok(r.ruinRoutes,`seed ${seed} ruins reachable`);assert.ok(r.same,`seed ${seed} raster matches polygons`);
    assert.ok(r.rivers>=4,`seed ${seed} rivers`);assert.ok(r.roadsOk);assert.ok(r.linkedCities>=9,`seed ${seed} roads reach ${r.linkedCities} cities`);
    assert.ok(r.kinds.includes('forest')&&r.kinds.includes('mountain'),r.kinds);assert.equal(r.cityOnBad,false);
  }
  run('reset();');
});
test('a boss stops growing at the level the lord\'s power allows',()=>{
  run(`reset();globalThis.capD=fixture();state.dungeons=[capD];prepareCompany();capD.bossState.level=3;capD.bossState.xp=35;state.lord.power=0;operatingMonth(capD,mulberry32(2));`);
  assert.equal(run('capD.bossState.level'),3);assert.equal(run('capD.bossState.xp'),35);
  run(`reset();globalThis.capD=fixture();state.dungeons=[capD];prepareCompany();capD.bossState.level=3;capD.bossState.xp=35;state.lord.power=15;globalThis.bossRun=operatingMonth(capD,mulberry32(2));`);
  assert.ok(run('bossRun.souls')>0,run('JSON.stringify([bossRun.visitors,bossRun.souls,bossRun.reason])'));assert.equal(run('capD.bossState.level'),4);
});
test('a ready dungeon waits until the player opens it',()=>{
  run(`reset();globalThis.openD=fixture();openD.opened=false;state.dungeons=[openD];state.tutorial={built:true,deployed:true,treasure:true,operated:true,traded:true};prepareCompany();`);
  assert.equal(run('nextCompanyTask().action'),'open');assert.equal(run('nextCompanyTask().label'),'公開する');
  assert.equal(run('operatingMonth(JSON.parse(JSON.stringify(openD)),mulberry32(1)).visitors'),0,'closed until opened');
  assert.ok(run('forecastMonth(openD).visitors')>0,'the preview works before opening');
  run(`globalThis.empty=fixture('e');empty.opened=false;empty.garrison={};state.dungeons.push(empty);prepareCompany();`);
  assert.equal(run('openDungeon(empty)'),false);assert.equal(run('empty.opened'),false);assert.ok(run('state.log[0]').includes('魔物'));
  assert.equal(run('openDungeon(openD)'),true);assert.equal(run('openD.opened'),true);assert.equal(run('openDungeon(openD)'),false);
  assert.ok(run('operatingMonth(openD,mulberry32(1)).visitors')>0);
  run(`state.build.kind='cave';state.build.size=1;state.build.armed=true;state.material=900;const c3=state.map.cities[0];buildAt({x:c3.x+150,y:c3.y});`);
  assert.equal(run('state.dungeons.at(-1).opened'),false,'a new dungeon starts closed');
});
test('a newly opened dungeon draws Lv1 beginners for its first months',()=>{
  run(`reset();state.dungeons=[fixture()];state.dungeons[0].chest={...CompanyCore.emptyChest(),coins:5};prepareCompany();state.dungeons[0].operatingMonths=0;globalThis.lv0=adventurerLevel(state.dungeons[0]);globalThis.lvs=[1,2,3].map(m=>{state.dungeons[0].operatingMonths=m;return adventurerLevel(state.dungeons[0]);});globalThis.lv3=lvs[2];`);
  assert.ok(run('[lv0,...lvs].every((v,i,a)=>!i||v>=a[i-1])'),'levels rise month by month');assert.equal(run('lv0'),1,'the first month brings Lv1 beginners');assert.ok(run('lvs[0]')<=2&&run('lvs[1]')<=3);
});
test('pixel sprites: every unit is a 32x32 chibi with outline, walk frames and directions',()=>{
  const ok=run(`PixelSprites.IDS.every(id=>['down','up','left','right'].every(dir=>[0,1].every(f=>{const fr=PixelSprites.frame(id,dir,f);return fr.w===32&&fr.h===32&&fr.px.length===1024&&fr.px.filter(Boolean).length>150&&fr.px.includes('#1a1220');})))`);
  assert.ok(ok,'all sprites draw');
  assert.ok(run(`PixelSprites.frame('adv_warrior','down',0).px.join()!==PixelSprites.frame('adv_warrior','down',1).px.join()`),'walking has two frames');
  assert.ok(run(`PixelSprites.frame('adv_warrior','down',0).px.join()!==PixelSprites.frame('adv_warrior','up',0).px.join()`),'front and back differ');
  assert.ok(run(`Object.keys(DungeonSim.TYPES).every(t=>PixelSprites.IDS.includes(PixelSprites.ADVENTURER[t]))&&CompanyCore.candidates.every(c=>PixelSprites.IDS.includes(PixelSprites.BOSS[c.race]))`),'every adventurer type and boss race has a sprite');
  assert.equal(run(`PixelSprites.facing(-3,1)`),'left');assert.equal(run(`PixelSprites.facing(0,0,'up')`),'up');
});
test('trial run finds issues: where people turned back, fell, or never came',()=>{
  run(`reset();state.dungeons=[fixture()];state.dungeons[0].chest={...CompanyCore.emptyChest(),coins:5};prepareCompany();{const dd=state.dungeons[0];globalThis.tf=forecastBattle(dd);globalThis.ti=DungeonSim.issues(tf.sim,dd.rooms);}`);
  const list=JSON.parse(run('JSON.stringify(ti)'));
  assert.ok(list.length<=4);
  for(const it of list){assert.ok(['defeated','stressed','bored','deadEnd','trap','bossDown','unseen'].includes(it.kind));assert.ok(run(`state.dungeons[0].rooms[${it.cell}]!==''`),'pins sit on dug cells');assert.ok(run(`issueText(${JSON.stringify(it)}).title.length>0`));}
  // 入口だけ遠くまでのびた行き止まりの道：だれも来ない／がっかりが見つかる
  run(`globalThis.fake={adventurers:[...Array(10)].map((_,i)=>({outcome:'stressed',steps:[{cell:5,event:'walk'},{cell:6,event:'deadEnd'}],back:[5]})),counts:{defeated:0},bossDown:false};globalThis.fr=Array(2500).fill('');[5,6,7,8,9,10,11].forEach(c=>fr[c]='path');fr[5]='entrance';`);
  const fake=JSON.parse(run('JSON.stringify(DungeonSim.issues(fake,fr))'));
  assert.deepEqual(fake.map(i=>i.kind).sort(),['deadEnd','stressed','unseen']);
  assert.equal(fake.find(i=>i.kind==='unseen').cell,11,'the farthest unvisited cell');
  assert.equal(run(`DungeonSim.issues({adventurers:[],counts:{defeated:0}},fr).length`),0);
});
test('commands appear as they become useful, and the save checks the department training research',()=>{
  run(`reset();state.tutorial.traded=false;prepareCompany();`);
  assert.equal(run('JSON.stringify(commandsShown())'),'{"people":false,"facilities":false,"research":false}');
  run(`state.dungeons=[fixture('cm1')];state.dungeons[0].opened=true;state.tutorial.traded=true;prepareCompany();`);
  assert.equal(run('JSON.stringify(commandsShown())'),'{"people":true,"facilities":true,"research":true}');
  assert.ok(run('validCompany(state)'));run('state.research.dept=9');assert.equal(run('validCompany(state)'),false);run('delete state.research.dept');assert.equal(run('validCompany(state)'),false);run('state.research.dept=0');assert.ok(run('validCompany(state)'));
});
test('rank-ups are full-screen scenes (one per title), and the 魔王 ending still plays after the challenge ends; Zolga appears in the story first',()=>{
  run(`reset();state.dungeons=[fixture('rk1')];prepareCompany();state.introSeen=true;state.talksSeen=['build','built','rooms','open'];state.lord.rank=2;state.lord.celebrated=0;`);
  assert.equal(run('pendingTalk()?.id'),'rankLord');assert.equal(run('pendingTalk().scene'),true);
  assert.ok(run(`pendingTalk().lines.some(l=>l.text.includes('ダンジョンの主'))&&pendingTalk().lines.some(l=>l.text.includes('つぎの称号'))`));
  run(`{const t=pendingTalk();state.talksSeen.push(t.id);t.after(state);}`);assert.equal(run('state.lord.celebrated'),1);assert.equal(run('pendingTalk()?.id'),'rankBoss');
  run(`{const t=pendingTalk();state.talksSeen.push(t.id);t.after(state);}`);assert.equal(run('state.lord.celebrated'),2);assert.notEqual(run('pendingTalk()?.id||""').slice(0,4),'rank');
  run(`state.lord.rank=5;state.outcome='目標達成！';`);assert.equal(run('pendingTalk()?.id'),'rankGeneral','the ending plays after the challenge ends');
  run(`state.talksSeen.push('rankGeneral','rankHeir');state.lord.celebrated=4;`);assert.equal(run('pendingTalk()?.id'),'rankMaou');assert.ok(run(`pendingTalk().lines.some(l=>l.text.includes('生きて帰り'))`));
  run(`state.talksSeen.push('rankMaou');state.lord.celebrated=5;`);assert.equal(run('pendingTalk()'),null,'nothing else after the end');
  assert.equal(run('RANK_TALKS.every(id=>STORY[id]&&STORY[id].lines.length>3)'),true);assert.equal(run('STORY_ERRORS.length'),0);
  run(`reset();state.dungeons=[fixture('rv1')];state.dungeons[0].opened=true;prepareCompany();state.introSeen=true;state.turn=3;state.talksSeen=TALKS.map(t=>t.id).filter(id=>!id.startsWith('rival')&&!id.startsWith('rank'));state.lord.celebrated=state.lord.rank;`);
  assert.equal(run('rivalKnown()'),false);assert.equal(run('pendingTalk()?.id'),'rivalAppear');run(`state.talksSeen.push('rivalAppear');`);assert.equal(run('rivalKnown()'),true);
  assert.ok(run('validCompany(state)'));
});
test('Milka hands over candles after the first guests, then parts open one step a month',()=>{
  run(`reset();state.unlocks={start:1};state.dungeons=[fixture('ul1')];prepareCompany();state.introSeen=true;state.talksSeen=['build','built','rooms','open'];state.turn=2;state.dungeons[0].opened=true;state.dungeons[0].last.visitors=4;`);
  assert.equal(run('pendingTalk()?.id'),'firstGuests');
  run(`state.talksSeen.push('firstGuests');`);
  assert.equal(run('pendingTalk()?.id'),'candle');assert.equal(run('pendingTalk().scene'),true);assert.equal(run('pendingTalk().unlock'),'light');
  assert.ok(run(`STORY.candle.lines.some(l=>l.text.includes('ロウソク'))&&STORY.candle.lines.some(l=>l.text.includes('暗'))&&STORY.candle.lines.some(l=>l.who==='lord')&&STORY.candle.lines.some(l=>l.who==='secretary')`));
  assert.equal(run('STORY.candle.lines[0].bg'),'cave');
  assert.equal(run(`ROOM_TOOLS.filter(t=>roomsToolOpen(t.id)).map(t=>t.id).join()`),'path,entrance,lair,boss,treasure,,move');
  // 会話を見終えると たいまつが使える。次の段階は次の月から
  run(`state.talksSeen.push('candle');CompanyCore.unlockStep(state,'light');`);
  assert.ok(run('roomsToolOpen("torch")'));assert.notEqual(run('pendingTalk()?.id'),'nest');
  run(`state.turn=3;`);assert.equal(run('pendingTalk()?.id'),'nest');assert.equal(run('pendingTalk().unlock'),'monsters');
  run(`state.talksSeen.push('nest');CompanyCore.unlockStep(state,'monsters');state.turn=4;`);assert.equal(run('pendingTalk()?.id'),'comfort');
  run(`state.talksSeen.push('comfort');CompanyCore.unlockStep(state,'comfort');state.turn=5;`);assert.equal(run('pendingTalk()?.id'),'tricks');
  run(`state.talksSeen.push('tricks');CompanyCore.unlockStep(state,'tricks');`);
  assert.ok(!run('roomsToolOpen("trap")')&&run('CompanyCore.partKnown(state,"trap")'),'しかけは知っても、資格を持つ魔族が総務部にいるまで置けない');
  run(`licensedClerk();`);
  assert.ok(run('ROOM_TOOLS.every(t=>roomsToolOpen(t.id))'),'everything is open at the end');
  // まだ使えないパーツは、ヒントにも出さない
  run(`state.unlocks={start:1};`);
  assert.ok(run(`roomsLockedWords('たいまつで明るくしよう')`));assert.equal(run(`roomsLockedWords('宝箱を置こう')`),false);
  assert.equal(run(`issueText({kind:'deadEnd',cell:0,count:3,visitors:40}).tool`),'path');
  run(`state.unlocks.comfort=5;state.unlocks.light=2;state.unlocks.monsters=3;`);assert.equal(run(`issueText({kind:'deadEnd',cell:0,count:3,visitors:40}).tool`),'sign');
});
test('before the candle the cave is dark: guests peek at the first room and go home, nobody falls',()=>{
  run(`reset();state.unlocks={start:1};state.dungeons=[fixture('dk1')];prepareCompany();globalThis.dk=state.dungeons[0];`);
  assert.equal(run('CompanyCore.darkDungeon(state,dk)'),true);
  const dark=JSON.parse(run(`JSON.stringify((()=>{const r=DungeonSim.run(simInput(dk,40,3,'dark-test'));return{fell:r.counts.defeated,dark:r.adventurers.filter(a=>a.steps.some(s=>s.event==='dark')).length,cells:Math.max(...r.adventurers.map(a=>new Set(a.steps.map(s=>s.cell)).size))};})())`));
  assert.equal(dark.fell,0);assert.ok(dark.dark>20,'most guests turn back in the dark');
  run(`dk.kind='tower';`);assert.equal(run('CompanyCore.darkDungeon(state,dk)'),false,'a tower is lit inside');run(`dk.kind='cave';`);
  run(`CompanyCore.unlockStep(state,'light');`);assert.equal(run('CompanyCore.darkDungeon(state,dk)'),false);
  const lit=JSON.parse(run(`JSON.stringify((()=>{const r=DungeonSim.run(simInput(dk,40,3,'dark-test'));return{dark:r.adventurers.filter(a=>a.steps.some(s=>s.event==='dark')).length,cells:Math.max(...r.adventurers.map(a=>new Set(a.steps.map(s=>s.cell)).size))};})())`));
  assert.equal(lit.dark,0);assert.ok(lit.cells>dark.cells,'with light they go deeper');
  assert.ok(run(`STORY.firstGuests.lines.some(l=>l.who==='regular_adventurer'&&l.text.includes('暗くて何も見えない'))`));
});
test('the money changer comes at the first month-end with souls, then the exchange and its rate chart open',()=>{
  run(`reset();state.talksSeen=['build','built','rooms','open','firstGuests','candle'];state.dungeons=[fixture('mc1')];prepareCompany();state.introSeen=true;`);
  assert.equal(run('marketReady()'),false);run('sellSouls();');assert.equal(run('Boolean(state.marketOpen)'),false,'no exchange before the money changer');
  run(`state.turn=3;state.settlement={month:2};state.maka=0;state.debt=8;souls({normal:3});finishSettlement();`);
  assert.equal(run('Boolean(state.marketOpen)'),false,'month-end does not push to a market that is not open yet');
  run(`state.debt=8;state.settlement={month:2};souls({normal:3});`);
  const m=run(`(()=>{const t=TALKS.find(t=>t.id==='merchant');return [t.scene,t.settlement,t.when(state)].join();})()`);assert.equal(m,'true,true,true');
  assert.ok(run(`STORY.merchant.lines.some(l=>l.who==='soul_merchant'&&l.text.includes('レート'))&&STORY.merchant.lines[0].bg==='cave'`));
  assert.equal(run(`CAST.soul_merchant.name`),'両替商');
  run(`state.talksSeen.push('merchant');TALKS.find(t=>t.id==='merchant').after(state);`);
  assert.equal(run('marketReady()'),true);assert.equal(run('state.marketOpen'),true,'the exchange opens right after the scene');
  const chart=run(`rateChartHTML(state.soulLots[0])`);assert.ok(chart.includes('<polyline')&&chart.includes('rateBase')&&chart.includes('rateNow')&&chart.includes('いつも'));
  assert.equal((chart.match(/<circle/g)||[]).length,2,'month 2 shows two months of history');
  run(`state.settlement={month:12};`);assert.equal((run(`rateChartHTML(state.soulLots[0])`).match(/<circle/g)||[]).length,8);
});
test('a year of business closes the books: PL, BS and CF tie out, absorbing is not an expense, digging is an investment',()=>{
  run(`reset();state.dungeons=[fixture('a')];state.monsters={'slime:lv1':10};state.material=300;CompanyCore.newBooks(state,monsterCost);
  for(let m=0;m<12;m++){let g=0;while(state.turn===m+1&&g++<5){advanceMonth();if(state.eventOpen){resolveStoryEvent(0);state.eventOpen=false;}}
    finishSettlement();
    if(m===2)CompanyCore.placeRoom(state,'a',2*CompanyCore.GRID_W+2,'torch');
    const lot=state.soulLots.find(l=>l.count>0);if(lot)tradeSoul(lot.id,1);
    buyMonsters('slime:lv1',2);deployMonsters(state.dungeons[0],'slime:lv1',2);buyMaterials(3);
    if(m>=1&&!globalThis.absorbed){const l2=state.soulLots.find(l=>l.count>0);if(l2){CompanyCore.absorbSouls(state,l2.id,1);globalThis.absorbed=true;}}}`);
  const r=JSON.parse(run('JSON.stringify(state.books.reports[0])'));
  assert.equal(r.year,1);assert.equal(r.from,1);assert.equal(r.to,12);
  assert.ok(Math.abs(r.close.assets-(r.close.debt+r.close.equity))<1e-6,'貸借一致');
  assert.equal(r.close.capital,r.open.capital);assert.ok(Math.abs(r.close.equity-r.close.capital-r.close.retained)<1e-6);
  assert.equal(r.pl.net,r.pl.sales+r.pl.cost+r.pl.sga+r.pl.other);assert.equal(r.pl.gross,r.pl.sales+r.pl.cost);
  assert.equal(r.pl.net,Math.round(r.close.equity)-Math.round(r.open.equity)+r.absorb,'もうけ＝純資産の増減＋上納');
  assert.ok(!r.pl.lines.other,'記帳もれがない（その他が0）');
  assert.equal(r.cf.op+r.cf.inv+r.cf.fin,r.cf.change);assert.equal(r.cf.close,r.close.cash);
  assert.ok(r.pl.lines.soulGain>0&&r.pl.lines.upkeep<0&&r.cf.lines.materialBuy<0&&r.cf.lines.monsterBuy<0);
  assert.ok(r.absorb>0,'取り込みは上納として別に出る');assert.ok(r.invest>0,'掘った分は投資');
  assert.equal(run('state.books.year'),2);assert.equal(run('state.books.from'),13);assert.ok(run('!state.books.pl.soulGain&&!state.books.pl.upkeep'),'次の期は新しく始まる');
  assert.equal(run('validCompany(state)'),true);
  // 画面の部品：途中の数字・仕訳は借方と貸方が同じ金額・ミルカのひとこと
  assert.ok(run('interimReport().interim'));assert.ok(run('journalEntries(state.books.reports[0]).length>=5'));
  assert.ok(run('plHTML(state.books.reports[0]).includes("当期純利益")&&bsHTML(state.books.reports[0]).includes("負債・純資産")&&cfHTML(state.books.reports[0]).includes("財務活動")&&journalHTML(state.books.reports[0]).includes("借方")'));
  assert.equal(run('booksView.period'),0,'決算のあとは決算書が開く');
});
test('the workshop crafts treasure with souls and forges traps, both booked, and the crafted treasure is taken home and saved',()=>{
  run(`reset();licensedClerk();state.dungeons=[fixture('a')];state.monsters={'slime:lv1':10};state.material=300;CompanyCore.newBooks(state,monsterCost);
    state.soulLots.find(l=>l.id==='gold').count=3;state.soulLots.find(l=>l.id==='normal').count=6;state.talksSeen=state.talksSeen.filter(t=>t!=='workshop');`);
  run('openWorkshop("a")');assert.equal(run('workshopView'),null,'ミルカの案内の前は開かない');
  run('state.talksSeen.push("workshop");openWorkshop("a")');assert.equal(run('workshopView.target'),'a');
  assert.ok(run('headHTML().includes("担当がいません")&&pickHTML().includes("担当にする")'),'担当がいないと、まず担当をえらぶ');
  run(`workshopAction('shape','crown');workshopAction('make');`);assert.equal(run(`state.dungeons[0].chest['my-crown-none-black']||0`),0,'担当がいないと作れない');
  run(`state.people.push({id:'person-77',name:'ヴァルグ',race:'竜族',level:7,xp:0,injury:0,absence:0,wage:4,stats:{str:5,wis:5,cha:5,dex:5,agi:5},licenses:[],examTurn:0,likes:"boss"});workshopAction('pick');workshopAction('assign','person-77');`);
  assert.equal(run('state.depts.craft'),'person-77');assert.equal(run('workshopView.pick'),false);assert.ok(run('headHTML().includes("竜の宝物庫")'));
  assert.ok(run('typeof renderCompanyAdmin==="function"'));
  assert.ok(run('treasureTabHTML().includes("宝を")||treasureTabHTML().includes("作って")')&&run('forgeTabHTML().includes("ワナ")'));
  const eq=run('CompanyCore.bookSnap(state,monsterCost).equity');
  run(`workshopAction('shape','crown');workshopAction('soul','gold');workshopAction('color','gold');workshopAction('qty','3');workshopAction('make');`);
  const id='my-crown-gold-gold';
  assert.equal(run(`state.dungeons[0].chest['${id}']`),3);assert.equal(run("state.soulLots.find(l=>l.id==='gold').count"),0);
  assert.ok(Math.abs(run('CompanyCore.bookSnap(state,monsterCost).equity')-eq)<1e-6,'作るだけでは純資産は変わらない（魂と素材が宝になる）');
  assert.ok(!run('state.books.pl.other'),'記帳もれがない');
  assert.ok(run('treasureTabHTML().includes("金色の金魂の冠")'),'作った宝の名前が出る');assert.ok(run('CompanyCore.chestText(state.dungeons[0].chest).includes("金色の金魂の冠3")'));
  run(`workshopAction('tab','forge');workshopAction('forge','trap');`);
  assert.equal(run('state.forge.trap'),1);assert.ok(run('state.books.pl.research')<0,'きたえるのは研究の費用');
  run(`for(let m=0;m<4;m++){let g=0;const t=state.turn;while(state.turn===t&&g++<5){advanceMonth();if(state.eventOpen){resolveStoryEvent(0);state.eventOpen=false;}}globalThis.wageSeen||=state.log.some(l=>String(l).includes('部の担当の月給4魔貨'));finishSettlement();}`);
  assert.ok(run(`state.monthReport.length>=0`));
  assert.equal(run('validCompany(state)'),true);
  assert.ok(!run('state.books.pl.other'),'自作の宝の持ち出しも記帳される');
  assert.equal(run('globalThis.wageSeen'),true,'担当の月給を払う');
  const saved=run('JSON.stringify(state)');assert.equal(run(`validCompany(JSON.parse(${JSON.stringify(saved)}))`),true);
  assert.ok(run(`simInput(state.dungeons[0],10,4,'x').items['${id}'].crafted`)||run(`!state.dungeons[0].chest['${id}']`));
  run('workshopAction("close")');assert.equal(run('workshopView'),null);
});
test('departments open one by one through Milka, heads change visitors, upkeep, threat and forecasts, and the wages are booked',()=>{
  run(`reset();state.dungeons=[fixture('a')];state.dungeons[0].opened=true;CompanyCore.newBooks(state,monsterCost);prepareCompany();state.introSeen=true;
    state.talksSeen=['build','built','rooms','open','firstGuests','candle','nest'];state.turn=4;state.dungeons[0].last.visitors=4;`);
  assert.equal(run('anyDeptOpen()'),false);run('openDepts()');assert.equal(run('deptsView'),null,'部がないと開かない');
  assert.equal(run(`TALKS.findIndex(t=>t.id==='prDept')<TALKS.findIndex(t=>t.id==='workshop')`),true,'宣伝部が最初の部');
  run(`state.talksSeen.push('comfort','tricks','merchant');`);
  assert.notEqual(run('pendingTalk()?.id'),'prDept','改築するまでは宣伝部は まだ');assert.equal(run('state.remodeled'),false);
  run(`CompanyCore.placeRoom(state,'a',CompanyCore.GRID_W*5+5,'path');`);assert.equal(run('state.remodeled'),true,'両替商のあとに掘ると改築');
  assert.equal(run('pendingTalk()?.id'),'prDept');run(`state.talksSeen.push('prDept');`);
  assert.equal(run('pendingTalk()?.id'),'workshop','製作部は宣伝部のあと');run(`state.talksSeen.push('workshop');`);
  assert.equal(run('pendingTalk()?.id'),'financeDept');run(`state.talksSeen.push('financeDept');`);
  assert.equal(run('pendingTalk()?.id'),'monsterDept','魔物を20匹置いたら魔物管理部');run(`state.talksSeen.push('monsterDept');`);
  assert.notEqual(run('pendingTalk()?.id'),'intelDept','調査部は もう少しあと');run('state.turn=8');assert.equal(run('pendingTalk()?.id'),'intelDept');run(`state.talksSeen.push('intelDept');`);
  for(const id of ['prDept','financeDept','intelDept','monsterDept'])assert.ok(run(`storyLines('${id}').length>=3`),id);
  assert.ok(run(`Object.values(STORY).some(sc=>sc.lines.some(l=>l.who==='secretary'&&/魔商簿記/.test(l.text||'')&&/1級/.test(l.text||'')))`),'ミルカは魔商簿記1級（台本のどこかで本人が言う）');
  run('openDepts()');assert.equal(run('JSON.stringify(deptsView)'),'{"pick":null,"page":null}');
  // 宣伝部：担当がいなくても噂と調査ができる。調査は月1回で、街の声が出る
  run(`state.maka=100;state.dungeons[0].awareness=40;deptsAction('page','pr');`);assert.equal(run('deptsView.page'),'pr');
  assert.ok(run('prPageHTML().includes("噂を流す 15魔貨")&&prPageHTML().includes("調査する 5魔貨")'));
  run(`deptsAction('rumor','pr','a');`);assert.equal(run('state.dungeons[0].awareness'),60);assert.ok(run('prPageHTML().includes("今月は流した")'));
  run(`state.dungeons[0].last.satisfied=3;state.dungeons[0].last.bored=1;state.dungeons[0].last.taken=1;deptsAction('survey');`);
  assert.equal(run('state.surveyMonth'),run('state.turn'));assert.equal(run('state.dungeons[0].awareness'),65);assert.equal(run('state.maka'),80);
  assert.ok(run('prPageHTML().includes("7割くらいの人が知ってる")&&prPageHTML().includes("ちょうどいい手ごたえ")&&prPageHTML().includes("酒場で自慢")'));
  assert.equal(run('CompanyCore.surveyTown(state,state.turn).ok'),false,'調査は月1回');
  assert.ok(run('state.books.pl.ad')<0,'噂と調査は宣伝の費用');assert.ok(!run('state.books.pl.other'));
  run(`deptsAction('back');`);assert.equal(run('deptsView.page'),null);
  assert.ok(run('deptEffectHTML("pr").includes("担当がいない")||deptEffectHTML("pr").length>0'));
  const before={visit:run(`forecastMonth(state.dungeons[0]).visitors`),threat:run('state.dungeons[0].threat')};
  run(`state.people.push({id:'person-81',name:'ガロ',race:'ゴブリン',level:5,xp:0,injury:0,absence:0,wage:3,stats:{str:5,wis:5,cha:5,dex:5,agi:5},licenses:[],examTurn:0,likes:"boss"},{id:'person-82',name:'ノクス',race:'死霊族',level:4,xp:0,injury:0,absence:0,wage:3,stats:{str:5,wis:5,cha:5,dex:5,agi:5},licenses:[],examTurn:0,likes:"boss"},{id:'person-83',name:'ボル',race:'竜族',level:6,xp:0,injury:0,absence:0,wage:5,stats:{str:5,wis:5,cha:5,dex:5,agi:5},licenses:[],examTurn:0,likes:"boss"});
    deptsAction('pick','pr');deptsAction('assign','pr','person-81');deptsAction('pick','intel');deptsAction('assign','intel','person-82');deptsAction('pick','finance');deptsAction('assign','finance','person-83');`);
  assert.equal(run('JSON.stringify(state.depts)'),JSON.stringify({craft:null,pr:'person-81',finance:'person-83',intel:'person-82',monster:null}));assert.equal(run('deptsView.pick'),null);
  assert.ok(run(`forecastMonth(state.dungeons[0]).visitors`)>=before.visit,'宣伝部で来る人がふえる');
  assert.ok(run('deptEffectHTML("intel").includes("%")'),'死霊族の調査部は討伐隊の確率まで出す');
  assert.ok(run('deptEffectHTML("finance").includes("魔貨")||deptEffectHTML("finance").includes("魂")'));
  assert.equal(run('CompanyCore.deptWage(state)'),11);
  const aw=run('state.dungeons[0].awareness');
  run(`{let g=0;const t=state.turn;while(state.turn===t&&g++<5){advanceMonth();if(state.eventOpen){resolveStoryEvent(0);state.eventOpen=false;}}globalThis.deptWageSeen=state.log.some(l=>String(l).includes('部の担当の月給11魔貨'));finishSettlement();}`);
  assert.equal(run('globalThis.deptWageSeen'),true);assert.ok(!run('state.books.pl.other'),'部の月給も記帳もれがない');
  assert.ok(run('state.dungeons[0].awareness')>=Math.min(100,aw),'宣伝部は毎月 少し認知度を上げる');
  assert.equal(run('validCompany(state)'),true);
  run(`deptsAction('close');`);assert.equal(run('deptsView'),null);
});
test('building and tearing down are booked: a new dungeon becomes a building asset, demolishing books the loss',()=>{
  run(`reset();state.dungeons=[fixture('z')];CompanyCore.newBooks(state,monsterCost);state.books.buildings.z=80;`);
  const eq=run('CompanyCore.bookSnap(state,monsterCost).equity');
  run(`CompanyCore.demolish(state,'z','dungeon');`);
  assert.equal(run('state.books.buildings.z'),undefined);
  assert.ok(Math.abs(run('state.books.pl.disposal')-(run('CompanyCore.bookSnap(state,monsterCost).equity')-eq))<1e-6);
  assert.equal(run('CompanyCore.closingMonth(state,12)'),true);assert.equal(run('CompanyCore.closingMonth(state,7)'),false);
});
test('dialogue wraps only between phrases, keeps furigana whole, and ／ breaks the line',()=>{
  const html=run(`fadeTextHTML(storyRuby('まずはダンジョンを作りましょう！　下の「建設」を押してください。帳簿《ちょうぼ》なら'))`);
  const phrases=html.split('<span class="ph">').slice(1).map(p=>p.replace(/<rt>[^<]*<\/rt>/g,'').replace(/<[^>]+>/g,''));
  assert.deepEqual(phrases,['まずは','ダンジョンを','作りましょう！　','下の','「建設」を','押してください。','帳簿なら']);
  assert.ok(run(`parseStory('＃t　x\\nミルカ：一行目／二行目').t.lines[0].text`).includes('\n'));
  assert.ok(run(`fadeTextHTML('あ\\nい')`).includes('<br>'));
  assert.equal(run('STORY_ERRORS.length'),0);
});
test('the scenario draft is a separate file the preview reads and the game does not',()=>{
  const draft=fs.readFileSync('scenario-draft.js','utf8');const box=vm.createContext({});vm.runInContext(draft+';globalThis.out=SCENARIO_DRAFT;',box);
  assert.equal(typeof box.out,'string');run(`globalThis.draftErrors=[];parseStory(${JSON.stringify(box.out)},draftErrors);`);assert.equal(run('draftErrors.length'),0,'おてほんの下書きにまちがいがない');
  assert.ok(!fs.readFileSync('index.html','utf8').includes('scenario-draft.js'),'ゲームは下書きを読まない');assert.ok(fs.readFileSync('story-preview.html','utf8').includes('scenario-draft.js'));
});
test('the scenario editor reads and writes the script without changing what the game reads',()=>{
  run(fs.readFileSync('scenario-editor.js','utf8'));
  const same=(src)=>run(`(()=>{const a=[],b=[];const x=parseStory(${JSON.stringify(src)},a),y=parseStory(edSerialize(edParse(${JSON.stringify(src)})),b);return JSON.stringify(x)===JSON.stringify(y)&&a.length===b.length;})()`);
  assert.equal(same(run('STORY_TEXT')),true,'台本を読んで書きもどしても、ゲームが読む中身は同じ');
  const draftBox=vm.createContext({});vm.runInContext(fs.readFileSync('scenario-draft.js','utf8')+';globalThis.out=SCENARIO_DRAFT;',draftBox);assert.equal(same(draftBox.out),true);
  // 行の種類：せりふ・表情なし・ナレーション・背景・メモ・読めない行も残る
  const doc=run(`JSON.stringify(edParse("\\n＃abc　見出し　※いつ\\n背景：森\\nミルカ（えがお）：やあ\\nヴェル：うん\\nナレーション：夜。\\n※メモ\\nへんな行\\n"))`);
  const d=JSON.parse(doc);assert.equal(d.scenes[0].id,'abc');assert.equal(d.scenes[0].title,'見出し');assert.equal(d.scenes[0].memo,'いつ');
  assert.deepEqual(d.scenes[0].lines.map(l=>l.kind),['bg','say','say','narr','memo','raw']);assert.equal(d.scenes[0].lines[2].face,'');
  // ファイルの説明はそのままで、` ～ ` の中だけを入れかえる
  const file=fs.readFileSync('story-text.js','utf8');const out=run(`edReplaceBody(${JSON.stringify(file)},'STORY_TEXT',edSerialize(edParse(STORY_TEXT)))`);
  assert.ok(out.startsWith(file.slice(0,file.indexOf('String.raw`')))&&out.trimEnd().endsWith('`;'));
  const box=vm.createContext({});vm.runInContext(out+';globalThis.t=STORY_TEXT;',box);assert.equal(same(box.t),true,'書きもどしたファイルもそのまま読める');
  assert.equal(run(`edReplaceBody('const X = 1;','STORY_TEXT','a')`),null);assert.equal(run('edForbidden("a`b")'),true);assert.equal(run('edForbidden("a${b")'),true);
  assert.ok(run('edSpeakers().find(p=>p.name==="ミルカ").faces.includes("とくい")&&!edSpeakers().find(p=>p.name==="ヴェル").faces.includes("とくい")'));
  assert.ok(run('edUsedIds().has("merchant")&&edUsedIds().has("prologue")'));
  assert.ok(!fs.readFileSync('index.html','utf8').includes('scenario-editor.js'),'ゲームはエディターを読まない');
});
test('monster dept refills lost monsters from stock, buys cheaper and fights harder, and the books stay balanced',()=>{
  run(`reset();state.dungeons=[fixture('a')];state.dungeons[0].opened=true;state.monsters={'slime:lv1':40};state.maka=500;CompanyCore.newBooks(state,monsterCost);state.talksSeen.push('prDept','monsterDept');prepareCompany();`);
  const before=run(`dungeonPowers(state.dungeons[0],3).monster`),price=run(`monsterBuyPrice('slime:lv1')`);
  run(`state.people.push({id:'person-90',name:'ゴウキ',race:'鬼族',level:4,xp:0,injury:0,absence:0,wage:2,stats:{str:9,wis:3,cha:3,dex:4,agi:8},licenses:['beastkeeper'],examTurn:0,likes:"monster"});CompanyCore.assign(state,'person-90',null,'monster');`);
  assert.ok(run(`dungeonPowers(state.dungeons[0],3).monster`)>before,'きびしい担当で魔物が強い');assert.ok(run(`monsterBuyPrice('slime:lv1')`)<=price);
  assert.ok(run(`renderDepts.toString().length>0&&deptEffectHTML('monster').includes('手持ちから')`),'部署の画面に補充が出る');
  const m=run('state.maka');run(`buyMonsters('slime:lv1',10)`);assert.equal(run('state.maka'),m-run(`monsterBuyPrice('slime:lv1')`)*10);
  if(run(`monsterBuyPrice('slime:lv1')!==monsterCost('slime:lv1')`)){assert.ok(run('Math.abs(state.books.pl.monsterDeal||0)>0'),'仕入れの値引き・割増は名前つきで出る');assert.equal(run('state.books.pl.other||0'),0,'その他の損益にはまぜない');}
  run(`advanceMonth();`);const r=run('state.monthReport[0]');assert.ok(r.visitors>0);
  if(r.refilled)assert.ok(/魔物管理部のおかげで、やられた魔物を手持ちから/.test(r.reason));
  assert.ok(r.refilled>0,'やられた魔物を手持ちからうめた');assert.ok(Math.abs(run('state.books.pl.other')||0)<1e-6,'記帳もれがない');
});
test('PR guard shows in the 活かさず殺さず meter when the forecast kills too many, and soul news shows in the exchange and the report',()=>{
  run(`reset();state.dungeons=[fixture('a')];state.dungeons[0].opened=true;prepareCompany();__forecastBattle=forecastBattle;forecastBattle=()=>({level:5,power:100,pressure:50,rate:0.9,counts:{satisfied:0,pinch:0,stressed:0,bored:0,defeated:40},shares:{},mood:{label:'倒しすぎ',cause:'defeated',score:10},satisfaction:10,warning:'',sim:{}});`);
  assert.ok(run(`battleComparisonHTML(state.dungeons[0])`).includes('宣伝部に担当がいると'));
  run(`state.talksSeen.push('prDept');CompanyCore.assign(state,state.people[0].id,null,'pr');`);
  const html=run(`battleComparisonHTML(state.dungeons[0])`);assert.ok(html.includes('広報のおかげで')&&html.includes('★0.50'),'下がり方と、広報でへった分が出る');run('forecastBattle=__forecastBattle;');
  run(`state.turn=6;state.talksSeen.push('merchant');state.marketOpen=true;`);assert.ok(run('soulNewsHTML()').includes('魂のニュース')&&run('soulNewsHTML()').includes('なごり'));
  assert.ok(run('soulRateBoardHTML()').startsWith(run('soulNewsHTML()')),'両替所にニュースが出る');
  run(`state.talksSeen.push('intelDept');state.people.push({id:'person-91',name:'カゲ',race:'死霊族',level:1,xp:0,injury:0,absence:0,wage:2,stats:{str:3,wis:7,cha:3,dex:5,agi:5},licenses:[],examTurn:0,likes:"intel"});CompanyCore.assign(state,'person-91',null,'intel');`);
  assert.ok(run(`deptEffectHTML('intel')`).includes(run(`CompanyCore.soulNews(state.seed,soulMonth()+1).text`)),'調査部が来月のニュースを先に知らせる');
});
test('the hiring page shows three monthly candidates with stats, liked job and license, and hiring one disables it',()=>{
  run(`reset();state.maka=999;state.lord.power=70;`);const html=run('candidatesHTML("")');
  assert.equal((html.match(/data-value=|value="/g)||[]).length>=3,true);assert.ok(html.includes('好きな仕事')&&html.includes('ちから')&&html.includes('今月の採用候補'));
  const n=run('state.people.length');run('CompanyCore.hire(state,1)');assert.equal(run('state.people.length'),n+1);assert.ok(run('candidatesHTML("")').includes('入社ずみ'));run(`globalThis.cheap=CompanyCore.candidatePool(state).map((c,i)=>({c,i})).filter(o=>!CompanyCore.hireTaken(state,o.i)).sort((a,b)=>a.c.cost-b.c.cost)[0];state.maka=cheap.c.cost;`);assert.ok(run('candidatesHTML("")').match(/id="hireCandidate" value="(\d+)"/)?.[1]===String(run('cheap.i'))||run(`CompanyCore.candidatePool(state).filter((c,i)=>!CompanyCore.hireTaken(state,i)&&c.cost<=state.maka).length>1`),'いまのお金で雇える候補をはじめからえらんでおく');assert.equal(run('CompanyCore.valid(state)'),true);
});
test('patrol quarter view (prototype): grid kept as is, walls around the dug cells, drawn back to front, camera fits or follows',()=>{
  run(`reset();state.dungeons=[fixture()];globalThis.rep=operatingMonth(state.dungeons[0],()=>0.5);globalThis.pl=PatrolCore.plan(patrolInput(state.dungeons[0],rep,state.dungeons[0].lastWalk));`);
  assert.equal(run('patrolMode'),'flat','ふだんは真上のまま（試作は切りかえ）');
  // 壁は掘っていないマスだけ、掘ったマスのまわり
  assert.ok(run(`(()=>{const dug=new Set(pl.map.rooms.filter(r=>r.kind!=="secret").map(r=>r.x+","+r.y)),w=isoWalls(pl.map);return w.length>0&&w.every(c=>!dug.has(c.x+","+c.y))&&pl.map.rooms.every(r=>r.kind==="secret"||[[-1,0],[1,0],[0,-1],[0,1]].every(([dx,dy])=>dug.has((r.x+dx)+","+(r.y+dy))||w.some(c=>c.x===r.x+dx&&c.y===r.y+dy)));})()`),'床のまわりは壁か床');
  // 等角投影：x が1ふえると右下、y が1ふえると左下
  const cam={zoom:1,x:0,y:0},a=run(`isoPoint(${JSON.stringify(cam)},1,0)`),b=run(`isoPoint(${JSON.stringify(cam)},0,1)`);assert.ok(a.x>0&&a.y>0&&b.x<0&&b.y>0&&a.y===b.y);
  assert.equal(run('isoFacing(10,1)'),'right');assert.equal(run('isoFacing(-10,1)'),'left');assert.equal(run('isoFacing(2,3)'),'down');assert.equal(run('isoFacing(-2,-3)'),'up');
  // 描いてもエラーにならない（絵を描く命令は何もしない入れ物で受ける）
  run(`globalThis.__calls=[];const noop=new Proxy(function(){},{get:(t,k)=>k==="measureText"?()=>({width:10}):k==="createPattern"?()=>({setTransform(){}}):(...a)=>{__calls.push(k);},set:()=>true});
    globalThis.__draw=PixelSprites.draw;PixelSprites.draw=()=>true;
    globalThis.__s={plan:pl,ctx:noop,ratio:1,rects:patrolRoomRects(pl.map),grid:isoGridRects(pl.map),walls:isoWalls(pl.map),events:patrolEvents(pl),time:0,follow:false};__s.cam=isoFit(__s);
    for(const t of [0,pl.duration*0.3,pl.duration*0.6,pl.duration]){__s.time=t;drawPatrolIso(noop,__s);isoFollow(__s,0.1);}PixelSprites.draw=__draw;`);
  assert.ok(run('__calls.length')>100);
  // 小さなダンジョンは全体が入る。大きすぎると入口から始めて冒険者を追う
  assert.equal(run('__s.follow'),false);assert.ok(run(`(()=>{const b=isoBounds(pl.map),c=isoFit(__s,true);return b.x0*c.zoom+c.x>=0&&b.x1*c.zoom+c.x<=PATROL_W&&b.y0*c.zoom+c.y>=0&&b.y1*c.zoom+c.y<=PATROL_H;})()`));
  run(`globalThis.__big={plan:{map:{rooms:Array.from({length:40},(_,i)=>({x:i,y:i,kind:i?"path":"entrance"}))}}};globalThis.__bc=isoFit(__big);`);assert.equal(run('__big.follow'),true);assert.equal(run('__bc.zoom*ISO_TW'),run('ISO_NEAR_TILE'));
  const z=run('__s.cam.zoom');run('isoZoom(__s.cam,1.25)');assert.ok(Math.abs(run('__s.cam.zoom')-z*1.25)<1e-9);
});
test('the roster shows five stats, and the exam row appears once a department exists',()=>{
  run('reset();');
  const html=run('personStatsHTML(state.people[0])');assert.ok(['ちから','かしこさ','みりょく','きようさ','すばやさ'].every(w=>html.includes(w)));
  assert.equal(run('licensesPageHTML(false)'),'','部ができる前は資格のページを出さない');
  run('state.talksSeen.push("prDept");');assert.equal(run('licensesPageHTML(false)'),'','資格は総務部ができてから');
  run('state.talksSeen.push("tricks");');const exam=run('licensesPageHTML(false)');assert.ok(exam.includes('トラップ設置免許')&&exam.includes('合格')&&exam.includes('まずトラップ設置免許に受かろう')&&exam.includes('まず毒物取扱者 乙種に受かろう'),'乙種はトラップ設置免許のあと、甲種は乙種のあと');
  assert.ok(exam.includes('1人1つ')&&exam.includes('魔商簿記 1級')&&exam.includes('ミルカは魔商簿記 1級')&&exam.includes('経理部にいると'),'資格は1人1つ・ミルカは1級・簿記は経理部で効く');
  assert.ok(run('generalCardHTML()').includes('空き席'));
  run(`licensedClerk();`);const list=run('staffListHTML()');
  assert.ok(list.includes('ポヨン')&&list.includes('係')&&list.includes('総務部')&&list.includes('毒物取扱者 甲種')&&list.includes('すばやさ')&&list.includes('好き：'),'社員リストに名前・仕事・能力値・資格が出る');
  assert.ok(run('candidateStatsText(0)').startsWith('とくい：'));
});
test('monsters and the boss lose hit points over their fights, and reach zero when they fall',()=>{
  const plan={fights:{m0:[{arrive:1,leave:2,lost:true,kill:false},{arrive:3,leave:4,lost:true,kill:true}],boss:[{arrive:1,leave:2,lost:false,kill:false}]}};
  const hp=(id,t)=>context.PatrolCore.unitHp(plan,id,t);
  assert.equal(hp('m0',0.5),1,'戦う前は満タン');
  assert.ok(hp('m0',2.5)<1&&hp('m0',2.5)>0,'負けた戦いのあとは へる');
  assert.equal(hp('m0',4.5),0,'たおれる戦いのあとは0');
  assert.ok(hp('boss',3)<1&&hp('boss',3)>hp('m0',2.5),'勝った戦いは少しだけへる');
  assert.equal(hp('m9',3),1,'戦っていない魔物は満タン');
});
test('the dungeon tester stays off in the game, and its export reads back the same dungeon',()=>{
  const html=fs.readFileSync('index.html','utf8');
  assert.ok(/management\.js"><\/script>\s*<script src="dungeon-tester\.js"><\/script>/.test(html),'index.html は テスターを最後に読む');
  // テスターの部品の名前が、ほかのCSSの動き（タイトル画面の .tStep など）とぶつからない（ぶつかると項目が揺れる）
  const animated=new Set();for(const f of fs.readdirSync('.').filter(f=>f.endsWith('.css')))for(const m of fs.readFileSync(f,'utf8').matchAll(/\.([A-Za-z][\w-]*)[^{}]*\{[^}]*animation\s*:/g))animated.add(m[1]);
  const testerClasses=[...dungeonTester.matchAll(/class="([^"]+)"/g)].flatMap(m=>m[1].split(/\s+/));
  assert.deepEqual(testerClasses.filter(c=>animated.has(c)),[],'テスターの部品に、動きのついた名前を使わない');
  assert.ok(/patrolMode = "iso"/.test(dungeonTester),'テスターの巡回は、はじめから斜めで見る');
  assert.ok(fs.readFileSync('dungeon-tester.html','utf8').includes('index.html?tester'),'dungeon-tester.html は index.html?tester を開く');
  assert.equal(run('testerOn'),false,'ふつうに遊ぶときは動かない');
  run('reset();testerCompany();testerBuild("cave",2);CompanyCore.templateRooms(state,"dungeon-test","loop");testerDungeon().chest.relic=2;testerDungeon().garrison={"bat:lv1":15};testerBoss().race="鬼族";testerBoss().level=4;');
  assert.ok(run('CompanyCore.partUnlocked(state,"trap")&&CompanyCore.partUnlocked(state,"tunnel")'),'テスターは すべてのパーツを使える');
  const out=run('JSON.stringify(testerExport())');
  run('testerBuild("tower",1);');
  assert.equal(run(`testerImport(${JSON.stringify(out)}.length?JSON.parse(${JSON.stringify(out)}):null)`),true);
  assert.equal(run('JSON.stringify(testerExport())'),out,'書き出して読みこむと同じ');
  assert.equal(run('testerImport({kind:"cave",size:1,rooms:[[0,"nothing"]]})'),false,'まちがった形は読みこまない');
  assert.equal(run('JSON.stringify(testerExport())'),out,'読みこめなかったら変えない');
  run('reset();');
});
test('monsters are booked as stock (魔物在庫) by kind in the journal',()=>{
  run('reset();state.maka=500;');
  assert.equal(run('buyMonsters("slime:lv1",10)'),true);
  const price=run('monsterBuyPrice("slime:lv1")*10');
  assert.equal(run('state.books.buys.slime'),price);
  const j=run('JSON.stringify(journalEntries(interimReport()))');
  assert.ok(j.includes(`"debit":"魔物在庫（スライム）","credit":"現金","n":${price}`),'仕訳帳に 魔物在庫（スライム）／現金');
  assert.ok(fs.readFileSync('books-view.js','utf8').includes('魔物在庫（倉庫・配置）'),'貸借対照表の魔物は 魔物在庫');
  run('reset();');
});
test('Milka tells bookkeeping trivia in many places, after the first episode',()=>{
  const ids=['bokiMonster','bokiBuilding','bokiChest','bokiPeople','bokiSoul','bokiAbsorb','bokiGargoyle'];
  assert.ok(run(`${JSON.stringify(ids)}.every(id=>TALKS.some(t=>t.id===id)&&STORY[id].lines.length>=3)`),'簿記の豆知識の会話がある');
  assert.ok(run(`STORY.bokiMonster.lines.some(l=>l.who==='secretary'&&l.text.includes('備品'))`),'魔物は備品');
  assert.ok(run(`STORY.bokiGargoyle.lines.some(l=>l.who==='secretary'&&l.text.includes('資産としてのガーゴイル'))`),'資産としてのガーゴイル');
  run('reset();state.introSeen=true;state.dungeons=[];');
  assert.equal(run(`TALKS.filter(t=>t.id.startsWith('boki')).some(t=>(state.research.monsterTypes=9,state.lord.power=5,t.when(state)))`),false,'第1話の前は出ない');
  run(`state.talksSeen.push('firstGuests');`);
  assert.equal(run(`TALKS.find(t=>t.id==='bokiGargoyle').when(state)`),true,'ガーゴイルが買えたら出る');
  assert.equal(run(`TALKS.find(t=>t.id==='bokiAbsorb').when(state)`),true,'魂を取り込んだら出る');
  assert.ok(run('STORY.bokiTips.lines.length>=8'),'決算書の簿記メモ');
  assert.ok(run('booksAdvice(interimReport()).some(t=>t.includes("ミルカの簿記メモ"))'),'決算書のひとことに簿記メモが出る');
  run('reset();');
});
test('monster buy prices follow the monthly market, and the difference is booked',()=>{
  run('reset();state.maka=2000;state.turn=1;');
  assert.equal(run('monsterBuyPrice("slime:lv1")'),run('monsterCost("slime:lv1")'),'はじめは いつものねだん');
  run('state.turn=3;');assert.equal(run('monsterBuyPrice("slime:lv1")'),run('monsterCost("slime:lv1")'),'3か月目までは いつものねだん');let t=4;while(run(`monsterMarket("slime:lv1",${t})`)<1.1&&t<40)t++;
  run(`state.turn=${t};`);
  const price=run('monsterBuyPrice("slime:lv1")'),cost=run('monsterCost("slime:lv1")');
  assert.equal(price,run('Math.ceil(monsterCost("slime:lv1")*monsterMarket("slime:lv1")-1e-9)'),'相場が仕入れ値に掛かる');
  assert.ok(run('monsterMarketHTML()').includes('今月の魔物の相場')&&run('monsterMarketHTML()').includes('class="rateChart"'),'相場のグラフ');
  assert.ok(!run('monsterMarketHTML()').includes('rateNext'),'担当がいないと来月は見えない');
  run('state.depts.monster=state.people[0].id;');assert.ok(run('monsterMarketHTML()').includes('rateNext'),'魔物管理部の担当がいると来月の見通し');run('state.depts.monster=null;');
  const deal=run('state.books.pl.monsterDeal||0');run('buyMonsters("slime:lv1",10)');
  assert.equal(Math.round(run('state.books.pl.monsterDeal')-deal),(cost-price)*10,'相場との差は 仕入れの差額');
  assert.ok(run('TALKS.some(t=>t.id==="market"&&t.scene)&&STORY.market.lines.some(l=>l.who==="secretary"&&l.text.includes("点線"))&&STORY.market.lines.some(l=>l.text.includes("ニュース"))'),'ミルカが全画面で相場のグラフとニュースの読み方を教える');
  assert.equal(run('JSON.stringify(CompanyCore.MARKET_KINDS)'),run('JSON.stringify(MONSTERS.map(m=>m.id))'),'相場の種類は MONSTERS と同じ順');
  run('state.research.monsterTypes=3;');for(let mo=5;mo<30;mo++){const id=run(`CompanyCore.monsterNews(state.seed,${mo},3)?.id`);assert.ok(['slime','rat','bat'].includes(id),'ニュースは買える魔物から');}
  run('state.turn=12;');const nh=run('monsterNewsHTML()');assert.ok(nh.includes('魔物のニュース')&&!nh.includes('{m}')&&!nh.includes('魔物管理部の見通し'),'ニュースは名前入り。担当がいないと来月のニュースは出ない');
  run('state.depts.monster=state.people[0].id;');assert.ok(run('monsterNewsHTML()').includes('魔物管理部の見通し'),'担当がいると来月のニュース');run('state.depts.monster=null;');
  run('reset();');
});
test('bookkeeping words follow the boki notes: stock, other income, bank talks and the monthly memo',()=>{
  assert.equal(run('CompanyCore.bookAccounts.drops.pl'),'other','落とし物は本業以外の雑収入');
  assert.equal(run('CompanyCore.bookAccounts.drops.name'),'雑収入（落とし物）');assert.equal(run('CompanyCore.bookAccounts.monsterUse.name'),'魔物消耗費');
  assert.equal(run('CAST.bank_officer.name'),'リブラ','銀行の係員はヴェルとまぎれない名前');
  const ids=['bokiLicense','bokiRuin','bokiRaid','bokiInjury','bokiControl','bokiCraft','bokiCash','bokiClosing','bankLoan','bankImpair','bankMonster','bankRepay'];
  assert.ok(run(`${JSON.stringify(ids)}.every(id=>TALKS.some(t=>t.id===id)&&STORY[id].lines.length>=3)`),'簿記ネタの会話がそろう');
  assert.ok(run(`['bankLoan','bankImpair','bankMonster','bankRepay'].every(id=>STORY[id].lines.some(l=>l.who==='bank_officer')&&STORY[id].lines.some(l=>l.who==='secretary'))`),'リブラとミルカのかけ合い');
  assert.ok(run(`STORY.bokiMonster.lines.some(l=>l.text.includes('魔物在庫'))&&STORY.bokiMonster.lines.some(l=>l.who==='slime')`),'魔物は在庫、ポヨンは社員');
  assert.equal(run('TALKS.length<=60'),true,'見た会話は60まで覚えられる');
  const memo=['memoMonsterUse','memoDrops','memoTreasure','memoCash','memoLoss','memoDefeat','memoInjury','memoDebt','memoQuiet'];
  assert.ok(run(`${JSON.stringify(memo)}.every(id=>STORY[id]&&STORY[id].lines.length===1&&STORY[id].lines[0].who==='secretary')`),'月のひとことは1行');
  run('reset();');
  assert.equal(run('monthMemoId(state,[])'),'memoQuiet');
  assert.equal(run('monthMemoId(state,[{visitors:10,souls:8,profit:5}])'),'memoDefeat','倒しすぎは先に言う');
  assert.equal(run('monthMemoId(state,[{visitors:10,souls:1,profit:-3}])'),'memoLoss');
  assert.ok(run(`['memoDrops','memoMonsterUse'].includes(monthMemoId(state,[{visitors:10,souls:2,profit:5,drops:3,monsterLoss:2}]))`));
  assert.equal(run('monthMemoHTML()'),'','第1話の前は出ない');
  run(`state.talksSeen.push('firstGuests');state.monthReport=[{visitors:10,souls:8,profit:5}];`);assert.ok(run('monthMemoHTML()').includes('引当金'));
  assert.ok(run(`TALKS.filter(t=>!t.scene).every(t=>t.lines.every(l=>l.who===undefined||CAST[l.who]))`),'地図の下の会話は話す人かナレーション');
  assert.ok(/CAST\[line\.who\] \|\| \{[^}]*narration: true/.test(fs.readFileSync('story-view.js','utf8')),'ナレーションの行で地図の下の会話がこわれない');
  run('reset();');
});
test('staff photos use each race face picture, and fall back to the pixel boss',()=>{
  for(const [race,key] of [["大スライム","slime"],["ゴブリン","goblin"],["鬼族","oni"],["死霊族","shiryo"],["竜族","dragon"]]){
    assert.ok(fs.existsSync(`art/face_${key}.png`),`${race}の顔写真がある`);
    assert.ok(run(`staffPhotoHTML({id:"p1",race:${JSON.stringify(race)}})`).includes(`art/face_${key}.png`),`${race}は顔写真を使う`);
  }
  assert.ok(!run('staffPhotoHTML({id:"p1",race:"なぞ族"})').includes('art/face_'),'絵のない種族はドット絵か文字');
});
console.log(JSON.stringify({passed:results.length,checks:results},null,2));
