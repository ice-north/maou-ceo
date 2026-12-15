const fs = require('node:fs');
const http = require('node:http');
const path = require('node:path');
const {spawn} = require('node:child_process');
const assert = require('node:assert/strict');

(async () => {
  const server = http.createServer((req,res) => {
    const file=path.join(__dirname,decodeURIComponent(req.url.split('?')[0])==='/'?'index.html':decodeURIComponent(req.url.split('?')[0]));
    if(!file.startsWith(__dirname+path.sep)){res.writeHead(403);return res.end();}
    try{res.setHeader('Content-Type',file.endsWith('.js')?'application/javascript; charset=utf-8':file.endsWith('.css')?'text/css':'text/html; charset=utf-8');res.end(fs.readFileSync(file));}catch{res.writeHead(404);res.end();}
  });
  await new Promise(r=>server.listen(0,'127.0.0.1',r));
  const browser=spawn('C:/Program Files (x86)/Microsoft/Edge/Application/msedge.exe',['--headless=new','--disable-gpu','--no-first-run','--remote-debugging-port=19387','--remote-allow-origins=*','--user-data-dir='+path.join(__dirname,'.playtest-profile'),'about:blank'],{windowsHide:true,stdio:'ignore'});
  let socket;
  try{
    let tabs;
    for(let i=0;i<50;i++){try{tabs=await(await fetch('http://127.0.0.1:19387/json')).json();if(tabs.some(t=>t.type==='page'))break;}catch{}await new Promise(r=>setTimeout(r,200));}
    socket=new WebSocket(tabs.find(t=>t.type==='page').webSocketDebuggerUrl);
    await new Promise(r=>socket.addEventListener('open',r,{once:true}));
    let id=0;const calls=new Map(),errors=[];
    socket.addEventListener('message',e=>{const v=JSON.parse(e.data);if(v.id){const p=calls.get(v.id);if(p){calls.delete(v.id);clearTimeout(p.timer);v.error?p.reject(v.error):p.resolve(v.result);}}if(v.method==='Runtime.exceptionThrown')errors.push(JSON.stringify(v.params.exceptionDetails));if(v.method==='Page.javascriptDialogOpening')socket.send(JSON.stringify({id:++id,method:'Page.handleJavaScriptDialog',params:{accept:true}}));});
    const send=(method,params={})=>new Promise((resolve,reject)=>{const n=++id;const timer=setTimeout(()=>{calls.delete(n);reject(Error('Timeout '+method));},15000);calls.set(n,{resolve,reject,timer});socket.send(JSON.stringify({id:n,method,params}));});
    const ev=async(fn,arg)=>{const expression=typeof fn==='function'?'('+fn.toString()+')('+JSON.stringify(arg)+')':fn;const r=await send('Runtime.evaluate',{expression,returnByValue:true,awaitPromise:true});if(r.exceptionDetails)throw Error(JSON.stringify(r.exceptionDetails));return r.result.value;};
    const mouse=async p=>{await send('Input.dispatchMouseEvent',{type:'mousePressed',button:'left',clickCount:1,...p});await send('Input.dispatchMouseEvent',{type:'mouseReleased',button:'left',clickCount:1,...p});};
    // 秘書の案内が出ていたら、本物の「とじる」で閉じてから押す
    const dismissTalk=async()=>{await ev(()=>{const b=document.querySelector('#booksModal:not([hidden]) [data-books=close]');if(b)b.click();});for(let i=0;i<6;i++){const p=await ev(()=>{const b=document.querySelector('#talkLayer:not([hidden]) [data-talk=skip]');if(!b)return null;const r=b.getBoundingClientRect();return{x:r.x+r.width/2,y:r.y+r.height/2};});if(!p)return;await mouse(p);}};
    const click=async selector=>{if(!selector.includes('data-talk'))await dismissTalk();return mouse(await ev(selector=>{const el=document.querySelector(selector);if(!el||el.disabled)throw Error('Missing/disabled '+selector);el.scrollIntoView({block:'center'});const r=el.getBoundingClientRect();if(!r.width||!r.height)throw Error('Hidden '+selector);return{x:r.x+r.width/2,y:r.y+r.height/2};},selector));};
    const set=(selector,value)=>ev(({selector,value})=>{const el=document.querySelector(selector);el.value=String(value);el.dispatchEvent(new Event('input',{bubbles:true}));el.dispatchEvent(new Event('change',{bubbles:true}));},{selector,value});
    const screenPoint=pos=>ev(pos=>{const svg=document.querySelector('#map svg'),p=svg.createSVGPoint();p.x=pos.x;p.y=pos.y*(typeof TILT==='number'?TILT:1);const q=p.matrixTransform(document.getElementById('mapViewport').getScreenCTM());return{x:q.x,y:q.y};},pos);
    const worldClick=async pos=>mouse(await screenPoint(pos));
    // 建設の小窓（地図の上）を開く。開いていれば何もしない
    const openBuild=async()=>{if(await ev(()=>document.querySelector('[data-drawer-panel="build"]').hidden))await click('[data-drawer="build"]');};
    // 開いている小窓を閉じる（地図上の施設をクリックする前に）
    const closeDrawers=async()=>{if(await ev(`Boolean(document.querySelector('[data-drawer-panel]:not([hidden]) [data-drawer-close]'))`))await click('[data-drawer-panel]:not([hidden]) [data-drawer-close]');};
    const capture=async name=>{const r=await send('Page.captureScreenshot',{format:'png'});fs.writeFileSync(name,Buffer.from(r.data,'base64'));};
    await send('Runtime.enable');
    await send('Page.enable');
    await send('Page.addScriptToEvaluateOnNewDocument',{source:'localStorage.clear();'});
    // 地図上の点が、地図の上の小窓（建設中の帯は左下に出る）や地図ボタン、詳細に隠れないか
    await send('Page.addScriptToEvaluateOnNewDocument',{source:`window.__playtestFree=p=>{const svg=document.querySelector('#map svg'),q=svg.createSVGPoint();q.x=p.x;q.y=p.y*(typeof TILT==='number'?TILT:1);const s=q.matrixTransform(document.getElementById('mapViewport').getScreenCTM());const shell=document.querySelector('.mapShell').getBoundingClientRect();if(s.x<shell.left+60+580&&s.y>shell.bottom-100)return false;if(s.x<shell.left+60||s.y<shell.top+20||s.x>shell.right-20||s.y>shell.bottom-20)return false;const hit=document.elementFromPoint(s.x,s.y);return Boolean(hit&&hit.closest('#map'));};`});
    await send('Emulation.setDeviceMetricsOverride',{width:1440,height:1000,deviceScaleFactor:1,mobile:false});
    await send('Page.navigate',{url:'http://127.0.0.1:'+server.address().port+'/index.html'});
    for(let i=0;i<50;i++){if(await ev(()=>typeof state!=='undefined'&&Boolean(document.getElementById('nextTask')?.textContent)))break;await new Promise(r=>setTimeout(r,150));}
    assert.equal(await ev('state.maka'),100);assert.equal(await ev('state.material'),260);
    // 初回はタイトルとプロローグが出る。実際のボタンで進めて閉じる
    // タイトル →「はじめる」→ セーブえらび（からっぽの枠1）→ はじまりの物語
    await click('[data-experience="titleStart"]');await new Promise(r=>setTimeout(r,2200)); /* ドーンとコウモリのあと、セーブえらびが出るのを待つ */await capture('playtest-slots.png');await click('[data-experience="slot"][data-slot="1"]');
    assert.equal(await ev('saveReady&&saveSlot===1&&!state.introSeen'),true);
    for(let i=0;i<4;i++)await click('.storyNext');await capture('playtest-story.png');
    await click('.storySkip');assert.equal(await ev('state.introSeen'),true);
    assert.equal(await ev('document.querySelector("#talkLayer:not([hidden])")?.dataset.talk'),'build');await capture('playtest-talk.png');
    await click('#zoomIn');assert.ok(await ev('state.view.scale>1'));await click('#resetMapView');assert.equal(await ev('state.view.scale'),1);
    assert.equal(await ev('document.getElementById("companyAdminBtn").hidden'),true,'社員はダンジョンを建ててから');
    const visibleSite=(index=0)=>ev(index=>{
      // 地図は ななめ見下ろしで描くので、場所は画面の絵ではなく世界の座標（state.map）からえらぶ
      const cities=state.map.cities.map(c=>({x:c.x,y:c.y}));
      const facilities=[...state.dungeons,...state.mines].map(f=>({x:f.x,y:f.y}));
      return state.map.terrainMarks.filter(m=>m.terrain==='forest').map(m=>({x:m.x,y:m.y})).map(p=>({...p,d:Math.min(...cities.map(c=>Math.hypot(p.x-c.x,p.y-c.y)))})).filter(p=>p.d>65&&p.d<420&&facilities.every(f=>Math.hypot(p.x-f.x,p.y-f.y)>110)&&window.__playtestFree(p)).sort((a,b)=>Math.abs(a.d-180)-Math.abs(b.d-180))[index];
    },index);
    const site=await visibleSite();assert.ok(site,'Visible forest site');
    await openBuild();await click('#startBuildBtn');await worldClick(site);assert.equal(await ev('state.dungeons.length'),1);
    const firstId=await ev('state.dungeons[0].id');await click('#companyAdminBtn');await click('[data-admin="hire"]');
    const hiredId=await ev('state.people.at(-1).id');await click('[data-admin="train"][data-id="'+hiredId+'"]');assert.equal(await ev(id=>CompanyCore.person(state,id).level,hiredId),2);await set('[data-assignment="'+hiredId+'"]',firstId+'|subBoss');await click('[data-admin="assign"][data-id="'+hiredId+'"]');assert.equal(await ev('state.dungeons[0].subBossId'),hiredId);await capture('playtest-roster.png');await click('[data-admin="close"]');
    await click('#closeDetailBtn');await click('.dungeonHit');assert.equal(await ev('document.getElementById("detailPanel").hidden'),false);
    // 新しいダンジョンは真っ黒な方眼紙。案内から中を作る画面を開き、おてほんで掘る
    const digTemplate=async()=>{assert.equal(await ev('document.getElementById("roomsModal").hidden'),false);await click('[data-rooms="template"][data-template="loop"]');assert.equal(await ev('CompanyCore.roomStats(roomsDungeon()).ok'),true);await click('[data-rooms="close"]');assert.equal(await ev('document.getElementById("roomsModal").hidden'),true);};
    await click('#closeDetailBtn');await click('#guideAction');await digTemplate();
    await click('#guideAction');assert.equal(await ev('document.activeElement.id'),'prepare-monsters');
    assert.ok(await ev(()=>{const b=document.querySelector('[data-manage="buy"]').getBoundingClientRect(),p=document.getElementById('detailPanel').getBoundingClientRect();return b.top>=p.top&&b.bottom<=p.bottom;}),'Buy button must be visible after guide');
    await click('#tab-results');assert.equal(await ev('document.getElementById("panel-results").hidden'),false);await click('#tab-prepare');
    assert.equal(await ev('document.querySelectorAll(".strengthRow meter").length'),2);
    await click('.dungeonIdentity summary');await set('#dungeonName','はじめての洞窟');await click('[data-manage="rename"]');assert.equal(await ev('state.dungeons[0].name'),'はじめての洞窟');await capture('playtest-detail.png');
    await click('[data-quantity="monsterQuantity"][data-count="5"]');assert.equal(await ev('document.getElementById("monsterQuantity").value'),'5');
    await click('[data-quantity="monsterQuantity"][data-count="10"]');await click('[data-manage="buy"]');assert.equal(await ev('totalGarrison(state.dungeons[0])'),0);
    await click('[data-quantity="monsterQuantity"][data-count="available"]');assert.equal(await ev('document.getElementById("monsterQuantity").value'),'22');assert.equal(await ev('totalGarrison(state.dungeons[0])'),0);
    await set('#monsterQuantity',22);await click('[data-manage="deploy"]');assert.equal(await ev('totalGarrison(state.dungeons[0])'),22);
    await set('#monsterQuantity',999);assert.equal(await ev('document.querySelector("[data-manage=deploy]").disabled'),true);assert.equal(await ev('totalGarrison(state.dungeons[0])'),22);
    const reservePurchase=await ev('Math.floor(state.maka/2)');await set('#monsterQuantity',reservePurchase);await click('[data-manage="buy"]');assert.ok(await ev('state.maka<2'));
    await click('[data-prep-jump="treasure"]');assert.equal(await ev('document.activeElement.id'),'prepare-treasure');
    await click('[data-quantity="treasureQuantity"][data-count="3"]');await click('[data-manage="treasure"]');
    // 準備ができたら公開する（公開するまで冒険者は来ない）
    assert.equal(await ev('state.dungeons[0].opened'),false);await click('[data-manage="open"]');assert.equal(await ev('state.dungeons[0].opened'),true);await click('#closeDetailBtn');
    const sellAll=async(absorb=false)=>{
      const lots=await ev(()=>state.soulLots.filter(l=>l.count>0).map(l=>({id:l.id,count:l.count})));
      if(!lots.length)return;
      await click('#sellSoulsBtn');
      // 称号が勝利条件にあるので、3か月目から称号が上がるまで支払いに困らない分だけ魂を取り込む
      if(absorb){
        for(const lot of lots){
          const count=await ev(({id,count})=>{if(state.lord.rank>=1)return 0;const need=Math.ceil((CompanyCore.ranks[1].power-state.lord.power)/CompanyCore.soulPower[id]);for(let n=Math.min(count,Math.max(0,need));n>0;n--)if(!absorbPaymentGap(id,n))return n;return 0;},lot);
          if(count){await set('#sell-'+lot.id,count);await click('[data-absorb-lot="'+lot.id+'"]');lot.count-=count;}
        }
        // 称号が上がるとお祝いの画面が出るので閉じて、両替所に戻る
        if(await ev('!document.getElementById("experienceModal").hidden')){await capture('playtest-rankup.png');await click('[data-experience="close"]');}
        if(await ev('!document.querySelector("[data-sell-lot]")'))await click('#sellSoulsBtn');
      }
      for(const lot of lots){if(!lot.count)continue;await set('#sell-'+lot.id,lot.count);await click('[data-sell-lot="'+lot.id+'"]');}
    };
    // 素材が足りなければ素材のお店で買う（お金が足りなければ魂を売ってから）
    const topUp=async need=>{const missing=await ev(n=>Math.max(0,n-state.material),need);if(!missing)return;if(await ev(n=>state.maka<n*2,missing)){await sellAll();if(await ev('!document.getElementById("companyModal").hidden'))await click('#closeCompanyModal');}await click('#resourceShop');await set('#materialQuantity',await ev(n=>Math.min(n,state.maka),missing));await click('[data-company="materials"]');await click('#closeCompanyModal');};
    const reports=[];
    let merchantSeen=false;
    for(let month=1;month<=12;month++){
      if(month>1){
        // パーツはだんだんふえる。5か月目には たいまつ・魔物の巣・回復の泉が使えるので、プレイヤーのように最初のダンジョンを作り直す
        if(month===5&&await ev('state.material>=CompanyCore.TEMPLATE_COST&&state.dungeons[0].kind!=="ruin"')){assert.equal(await ev('["light","monsters","comfort"].every(k=>state.unlocks[k])'),true);await ev(id=>{state.selected={type:'dungeon',id};render();},await ev('state.dungeons[0].id'));await click('[data-manage="rooms"]');await digTemplate();assert.ok(await ev('state.dungeons[0].rooms.includes("torch")'));await click('#closeDetailBtn');}
        if(month===9){
          // 9か月目は研究・広げる・移転・工場をまとめて試すので、先に魂を売ってお金と素材をそろえる
          // 建設の研究（魔貨）を先にして、残りの魔貨で素材を買う（素材を先に買うと魔貨が足りなくなることがある）
          await sellAll();if(await ev('!document.getElementById("companyModal").hidden'))await click('#closeCompanyModal');
          // ここは画面の操作（研究・広げる・移転・工場）を確かめる所。ボスのけがや討伐隊で魔貨が少ない月もあるので、足りなければ用意しておく
          await ev('state.maka=Math.max(state.maka,demonTrainingCost()+260)');
          await click('[data-drawer="research"]');await click('[data-research="demon"]');await click('[data-drawer="research"]');
          await topUp(120);
          await click('[data-drawer="research"]');await click('[data-research="level"]');assert.equal(await ev('state.research.monsterTypes'),1);assert.equal(await ev('state.research.monsterLevel'),2);await click('[data-drawer="research"]');
          await click('#companyAdminBtn');await click('[data-admin-page="facilities"]');await set('#expandSize-'+firstId,2);await click('[data-admin="expand"][data-id="'+firstId+'"]');assert.equal(await ev('state.dungeons[0].size'),2);await capture('playtest-facilities.png');await click('[data-admin="close"]');
          await click('#companyAdminBtn');const secondId=await ev('state.dungeons[1].id'),previousBoss=await ev('state.dungeons[1].bossId');await set('[data-assignment="'+hiredId+'"]',secondId+'|boss');await click('[data-admin="assign"][data-id="'+hiredId+'"]');assert.equal(await ev('state.dungeons[1].bossId'),hiredId);if(previousBoss)assert.equal(await ev(id=>CompanyCore.assignment(state,id),previousBoss),null);await click('[data-admin="close"]');
          const beforeMove=await ev(()=>{const d=state.dungeons[0];return{x:d.x,y:d.y,boss:d.bossId,monsters:totalGarrison(d),treasure:CompanyCore.chestCount(d)};});
          // 宝箱の中身も素材を使うので、移転の前にも素材を補充する
          await topUp(120);
          await click('#companyAdminBtn');await click('[data-admin-page="facilities"]');await click('[data-admin="move"][data-id="'+firstId+'"]');
          let relocated=false;for(let i=0;i<30;i++){const candidate=await visibleSite(i);if(!candidate)break;const cursor=await screenPoint(candidate);await send('Input.dispatchMouseEvent',{type:'mouseMoved',...cursor});const hint=await ev('document.getElementById("tooltip").textContent');const quote=hint.match(/必要な素材\s+(\d+)/);if(hint.includes('つながる街')&&quote&&Number(quote[1])<=await ev('state.material')){await worldClick(candidate);relocated=true;break;}}
          assert.ok(relocated,'A reachable relocation site must be available');assert.equal(await ev('state.dungeons[0].bossId'),beforeMove.boss);assert.equal(await ev('totalGarrison(state.dungeons[0])'),beforeMove.monsters);assert.equal(await ev('CompanyCore.chestCount(state.dungeons[0])'),beforeMove.treasure);await click('#closeDetailBtn');
          await topUp(60);
          await openBuild();await click('#buildTypeMine');await openBuild();await click('#startBuildBtn');await worldClick(beforeMove);assert.equal(await ev('state.mines.length'),2);const temporaryMine=await ev('state.mines.at(-1).id');await click('#closeDetailBtn');await click('#companyAdminBtn');await click('[data-admin-page="facilities"]');await click('[data-admin="demolish"][data-id="'+temporaryMine+'"]');assert.equal(await ev('state.mines.length'),1);await click('[data-admin="close"]');await openBuild();await click('#buildTypeDungeon');
        }
        if(month===2){
          await openBuild();await click('#buildTypeMine');await openBuild();await click('#startBuildBtn');
          const resource=await ev(()=>{
            const blocked=state.map.cities.map(c=>({x:c.x,y:c.y})).concat(state.dungeons.map(d=>({x:d.x,y:d.y})));
            return state.map.resources.map(r=>({x:r.x,y:r.y})).find(p=>blocked.every(q=>Math.hypot(p.x-q.x,p.y-q.y)>65)&&window.__playtestFree(p));
          });
          assert.ok(resource);await worldClick(resource);assert.equal(await ev('state.mines.length'),1);await click('#closeDetailBtn');await openBuild();await click('#buildTypeDungeon');
        }
        if(month===4){
          const second=await visibleSite();assert.ok(second,'Second visible site');
          // 2つ目のボスを先に採用しておく（建設と素材の買い物でお金を使う前に）
          const staff=await ev('state.people.length');if(await ev('!CompanyCore.candidatePool(state).some((c,i)=>!CompanyCore.hireTaken(state,i)&&c.cost<=state.maka)'))await sellAll();if(await ev('!document.getElementById("companyModal").hidden'))await click('#closeCompanyModal');await click('#companyAdminBtn');await click('[data-admin="hire"]');assert.equal(await ev('state.people.length'),staff+1,'hire a new boss');const employee=await ev('state.people.at(-1).id');await click('[data-admin="close"]');
          // 建てる素材と、中を作る「おてほん」の素材をそろえておく（足りなければ魂を売ってお金を作る）
          // 地図によっては建てられない候補もあるので、次の候補も試す
          // 2つ目は地図の廃墟を直して使う（安く、中の形もできている）。使える廃墟がなければ洞くつを掘る
          let ruin=await ev(()=>{const near=[...state.dungeons,...state.mines,...state.map.cities];return state.map.ruins.find(r=>!state.dungeons.some(d=>d.ruinId===r.id)&&cityAccess(r.x,r.y)&&near.every(f=>distance(f,r)>=55)&&window.__playtestFree(r)&&buildCostAt(r.x,r.y)<=state.material+state.maka-10)||null;});
          if(ruin){await openBuild();await click('#sizeChoices [data-choice-value="ruin"]');assert.equal(await ev('state.build.kind'),'ruin');await topUp(await ev(r=>buildCostAt(r.x,r.y),ruin));}
          // 素材が足りなければ廃墟はあきらめて、ふつうの洞くつを建てる
          if(ruin&&await ev(r=>state.material<buildCostAt(r.x,r.y),ruin)){ruin=null;await openBuild();await click('#sizeChoices [data-choice-value="cave"]');if(await ev('!document.getElementById("companyModal").hidden'))await click('#closeCompanyModal');}
          if(ruin){await openBuild();await click('#startBuildBtn');await worldClick(ruin);assert.equal(await ev('state.dungeons.length'),2);assert.equal(await ev('state.dungeons[1].kind'),'ruin');assert.equal(await ev('CompanyCore.roomStats(state.dungeons[1]).ok'),true);if(await ev('state.build.armed'))await click('#cancelBuild');await openBuild();await click('#sizeChoices [data-choice-value="cave"]');}
          for(let k=0;k<6&&await ev('state.dungeons.length')<2;k++){const spot=k?await visibleSite(k):second;if(!spot)break;await topUp(await ev(p=>buildCostAt(p.x,p.y)+CompanyCore.TEMPLATE_COST,spot));await openBuild();if(!await ev('state.build.armed'))await click('#startBuildBtn');await worldClick(spot);}
          assert.equal(await ev('state.dungeons.length'),2);if(await ev('state.build.armed'))await click('#cancelBuild');await click('#closeDetailBtn');
          const secondBossTarget=await ev('state.dungeons[1].id');await click('#companyAdminBtn');await set('[data-assignment="'+employee+'"]',secondBossTarget+'|boss');await click('[data-admin="assign"][data-id="'+employee+'"]');await click('[data-admin="close"]');
          if(await ev('state.dungeons[1].kind')!=='ruin'){await ev(id=>{state.selected={type:'dungeon',id};render();},secondBossTarget);await click('[data-manage="rooms"]');await digTemplate();await click('#closeDetailBtn');}
        }
        const ids=await ev('state.dungeons.map(d=>d.id)');
        await closeDrawers();
        for(const dungeonId of ids){
          await click('[data-kind="dungeon"][data-id="'+dungeonId+'"] .dungeonHit');
          const s=await ev(id=>{const d=state.dungeons.find(d=>d.id===id);return{count:totalGarrison(d),stock:state.monsters['slime:lv1']||0,cash:state.maka,treasure:CompanyCore.chestCount(d),material:state.material,integrity:d.integrity};},dungeonId);
          const desired=Math.max(0,22-s.count),buy=Math.min(Math.max(0,desired-s.stock),Math.floor(s.cash/2));
          if(buy){await set('#monsterQuantity',buy);await click('[data-manage="buy"]');}
          const deploy=Math.min(desired,s.stock+buy);
          if(deploy){await set('#monsterQuantity',deploy);await click('[data-manage="deploy"]');}
          if(s.treasure<2&&s.material>=12){await set('#treasureQuantity',3);await click('[data-manage="treasure"]');}
          if(await ev('!!document.querySelector("[data-manage=open]:not(:disabled)")'))await click('[data-manage="open"]');
          if(s.integrity<3&&s.material>=32){await click('.bossSettings summary');await click('[data-manage="repair"]');}
          await click('#closeDetailBtn');
        }
      }
      await click('#nextMonthBtn');
      if(await ev('Boolean(document.querySelector("#experienceModal:not([hidden]) [data-experience=event]"))')){
        await capture('playtest-event.png');await click('[data-experience="event"][data-choice="1"]');await click('#nextMonthBtn');
      }
      assert.equal(await ev('state.outcome'),'','Settlement must precede outcome');
      assert.ok(await ev('document.querySelector(".cashReport").textContent.includes("手元のお金の増減")'));
      assert.ok(await ev('companyCashReport().opening+companyCashReport().income-companyCashReport().spent===state.maka'));
      const summary=await ev(()=>state.monthReport.map(d=>({visitors:d.visitors,souls:d.souls,escaped:d.escaped,revenue:d.revenue,drops:d.drops||0,cost:d.cost,profit:d.profit})));
      summary.forEach(r=>{assert.equal(r.visitors,r.souls+r.escaped);assert.equal(r.profit,r.revenue+r.drops-r.cost);});reports.push(summary);
      if(month===1){
        await capture('playtest-cash.png');
        // 1か月目は真っ暗：冒険者は1つ目の部屋を見て帰るので魂はなく、両替所もまだない
        assert.equal(await ev('state.soulLots.reduce((n,l)=>n+l.count,0)'),0);assert.equal(await ev('state.dungeons[0].last.souls'),0);
        assert.equal(await ev('document.getElementById("sellSoulsBtn").hidden'),true);assert.equal(await ev('Boolean(document.querySelector(\'[data-company="market"]\'))'),false);
        const money=await ev('state.maka');await click('[data-replay="0"]');
        const frame1=await send('Page.captureScreenshot',{format:'png'});await new Promise(r=>setTimeout(r,500));const frame2=await send('Page.captureScreenshot',{format:'png'});
        assert.notEqual(frame1.data,frame2.data,'Adventure scene must animate');fs.writeFileSync('playtest-adventure.png',Buffer.from(frame2.data,'base64'));
        await send('Emulation.setDeviceMetricsOverride',{width:390,height:844,deviceScaleFactor:1,mobile:true});await capture('playtest-adventure-mobile.png');assert.equal(await ev('document.documentElement.scrollWidth>innerWidth'),false);await send('Emulation.setDeviceMetricsOverride',{width:1440,height:1000,deviceScaleFactor:1,mobile:false});
        await click('[data-patrol="speed"]');assert.equal(await ev('patrolSession.speed'),2);
        await click('[data-patrol="skip"]');await new Promise(r=>setTimeout(r,300));assert.equal(await ev('document.getElementById("patrolSummary").hidden'),false);assert.equal(await ev('state.maka'),money);await click('[data-patrol="close"]');
        assert.ok(await ev('state.dungeons[0].reviews.length>0'));
      }
      // 明かりのあと、はじめて魂を手に入れた月末に両替商が来る（全画面）。とじると両替所がひらき、レートのグラフが出る
      if(!merchantSeen&&await ev('state.talksSeen.includes("candle")&&state.soulLots.some(l=>l.count>0)')){
        assert.equal(await ev('document.querySelector("#talkLayer.talkScene:not([hidden])")?.dataset.talk'),'merchant');await capture('playtest-merchant.png');
        await dismissTalk();merchantSeen=true;
        assert.equal(await ev('state.marketOpen'),true);assert.equal(await ev('document.querySelectorAll("#companyModalBody .rateChart").length'),4);
        const soulCount=await ev('state.soulLots.reduce((n,l)=>n+l.count,0)');
        // 落とし物であと払いが精算済みなら、不足分の売却は不要（ボタンは無効）
        if(await ev(`!document.querySelector('[data-company="planShortfall"]')?.disabled`)){
          await click('[data-company="planShortfall"]');assert.equal(await ev('state.soulLots.reduce((n,l)=>n+l.count,0)'),soulCount);
          await capture('playtest-sale-plan.png');await click('[data-company="sellSelected"]');
        }
        await click('[data-company="report"]');
      }
      await click('#closeCompanyModal');await sellAll(month>=3);
      if(await ev('document.getElementById("companyModal").hidden'))await click('#nextMonthBtn');
      await click('[data-company="finish"]');assert.equal(await ev('state.settlement'),null);
      if(month===1){await click('#systemMenuBtn');await click('#saveCompany');const money=await ev('state.maka');await click('#systemMenuBtn');await click('#loadCompany');assert.equal(await ev('state.maka'),money);}
      if(await ev('Boolean(state.outcome)'))break;
    }
    const outcome=await ev('state.outcome');assert.ok(outcome,'Challenge must end');
    assert.ok(await ev('document.querySelector(".gradeHero strong").textContent.length>0'));await capture('playtest-grade.png');await click('[data-experience="close"]');
    await capture('playtest-desktop.png');
    await send('Emulation.setDeviceMetricsOverride',{width:390,height:844,deviceScaleFactor:1,mobile:true});await capture('playtest-mobile.png');
    await send('Emulation.setTouchEmulationEnabled',{enabled:true,maxTouchPoints:2});
    await closeDrawers();
    const center=await ev(()=>{const r=document.getElementById('map').getBoundingClientRect();return{x:r.x+r.width/2,y:r.y+r.height/2};});
    await send('Input.dispatchTouchEvent',{type:'touchStart',touchPoints:[{id:1,x:center.x-35,y:center.y},{id:2,x:center.x+35,y:center.y}]});await send('Input.dispatchTouchEvent',{type:'touchMove',touchPoints:[{id:1,x:center.x-65,y:center.y},{id:2,x:center.x+65,y:center.y}]});await send('Input.dispatchTouchEvent',{type:'touchEnd',touchPoints:[]});assert.ok(await ev('state.view.scale>1'),'Pinch zoom must work');await click('#resetMapView');assert.equal(await ev('state.view.dragging'),false);assert.ok(await ev(()=>document.querySelector('.dungeonHit').getBoundingClientRect().width>=43.5));
    await click('#scoreCompany');await capture('playtest-grade-mobile.png');assert.equal(await ev('document.getElementById("experienceBody").scrollWidth>document.getElementById("experienceBody").clientWidth'),false);await click('[data-experience="close"]');
    await click('#companyAdminBtn');await capture('playtest-roster-mobile.png');assert.equal(await ev('document.getElementById("adminBody").scrollWidth>document.getElementById("adminBody").clientWidth'),false);await click('[data-admin="close"]');
    await click('#scoreCompany');const cashBefore=await ev('state.maka');await click('[data-experience="continue"]');assert.equal(await ev('state.scenarioId'),'growth');assert.equal(await ev('state.turn'),13);assert.equal(await ev('state.maka'),cashBefore);await click('#companyAdminBtn');await click('[data-admin-page="goals"]');await capture('playtest-growth.png');await click('[data-admin="close"]');
    assert.equal(await ev('document.documentElement.scrollWidth>innerWidth'),false);assert.deepEqual(errors,[]);
    console.log(JSON.stringify({passed:true,mode:'Initial budget, visible map symbols, UI actions only',months:reports.length,outcome,browserErrors:errors},null,2));
  }finally{if(socket)socket.close();browser.kill();server.closeAllConnections();server.close();}
})().catch(e=>{console.error(e);process.exitCode=1;});
