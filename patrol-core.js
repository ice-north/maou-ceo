(function(root,factory){const api=factory();if(typeof module!=="undefined"&&module.exports)module.exports=api;root.PatrolCore=api;})(globalThis,function(){
  "use strict";
  // 巡回観察の再生計画（DOMなし）。DungeonSim が実際に歩かせた冒険者の足取り（DungeonSim.sample）を、そのまま時間の流れに直す。
  // 画面の冒険者は月の結果から帰り方の割合を保って選んだ代表なので、見えるものと月の数字が一致する。
  // 1マス歩く・戦う・見る時間（×1の速さで秒）。ゆっくり目で、どこを通ってだれと戦うかを目で追えるように
  const MOVE=0.22,FIGHT=1.8,LOOK=0.08,GAP=1.4,MAX_MONSTERS=10;
  // 魔物が1マス歩く時間・立ち止まる割合。うろつく広さは DungeonSim と同じ（巣6歩・見張り3歩）
  const M_STEP=0.6,M_REST=0.35,ROAM_RANGE=6,GUARD_RANGE=3;
  function scaled(total,part,reps){if(!total||!reps)return 0;let n=Math.round(reps*part/total);if(part>0)n=Math.max(1,n);if(part<total&&reps>1)n=Math.min(reps-1,n);return Math.max(0,Math.min(reps,n));}

  // プレイヤーが作った方眼紙から、入口とつながるマスだけの図を作る（1マス＝1つの場所）
  function customLayout(grid,cols,rows,width,lit){
    const N=width||50,open=i=>i>=0&&i<grid.length&&i%N<cols&&Math.floor(i/N)<rows&&grid[i]!==""&&grid[i]!=="tunnel";
    const near=i=>[i%N>0?i-1:-1,i%N<N-1?i+1:-1,i-N,i+N].filter(open);
    const start=Math.max(0,grid.indexOf("entrance")),order=[start],seen=new Set([start]);for(let k=0;k<order.length;k++)for(const n of near(order[k]))if(!seen.has(n)){seen.add(n);order.push(n);}
    const idOf=new Map(order.map((cell,id)=>[cell,id]));
    // wide：2×2に広がった床の一部（部屋）。そうでない床は細い通路に見せる
    const block=new Uint8Array(grid.length);for(let y=0;y+1<rows;y++)for(let x=0;x+1<cols;x++){const i=y*N+x;if(open(i)&&open(i+1)&&open(i+N)&&open(i+N+1))block[i]=block[i+1]=block[i+N]=block[i+N+1]=1;}
    const rooms=order.map((cell,id)=>({id,cell,x:cell%N,y:Math.floor(cell/N),kind:grid[cell],wide:Boolean(block[cell]),dark:Boolean(lit)&&!lit[cell]}));
    const edges=[];for(const cell of order)for(const n of near(cell))if(idOf.get(n)>idOf.get(cell))edges.push([idOf.get(cell),idOf.get(n)]);
    const find=kind=>rooms.findIndex(r=>r.kind===kind);
    return{cols,rows,rooms,edges,idOf,entrance:0,treasure:find("treasure"),treasures:rooms.filter(r=>r.kind==="treasure").map(r=>r.id),boss:find("boss")};
  }

  // input: {rooms, roomCols, roomRows, roomWidth, walk, garrison, monsterTotal, monsterLoss, bossName, bossLevel, actual}
  function plan(input){
    const map=customLayout(input.rooms,input.roomCols,input.roomRows,input.roomWidth,input.lit),room=cell=>map.idOf.get(cell)??0;
    const garrison=Object.entries(input.garrison||{}).filter(([,n])=>n>0),stocked=garrison.reduce((n,[,c])=>n+c,0);
    const totalMonsters=stocked?Math.max(stocked,input.monsterTotal|0):0,repM=Math.min(MAX_MONSTERS,totalMonsters);
    const kinds=[];if(repM){let left=repM;garrison.forEach(([key,count],i)=>{const n=i===garrison.length-1?left:Math.min(left,Math.max(1,Math.round(repM*count/stocked)));for(let k=0;k<n;k++)kinds.push(key);left-=n;});}
    // 魔物は魔物の巣と見張りに分かれ、そのまわりをうろつく（巣は ROAM_RANGE 歩・見張りは GUARD_RANGE 歩まで）。巣がなければ床や たいまつの所をうろつく
    const posts=map.rooms.filter(r=>r.kind==="lair"||r.kind==="guard").map(r=>r.id),halls=map.rooms.filter(r=>["path","torch"].includes(r.kind)).map(r=>r.id);
    const homes=posts.length?posts:halls.length?[halls[Math.floor(halls.length/2)]]:[map.boss>=0?map.boss:0];
    const monsters=kinds.slice(0,repM).map((key,i)=>({id:`m${i}`,key,home:homes[i%homes.length],room:homes[i%homes.length],fallAt:null,route:[]}));
    // 持ち場ごとの魔物の数（本当の数。魔物の力と同じく、持ち場に同じだけ分かれる）
    //   抜け道の先にかくれた持ち場も数に入れる（CompanyCore.postMonsters と同じ分け方：マスの順に、あまりは前から）
    const allPosts=monsterPosts(input.rooms,input.roomCols,input.roomRows,input.roomWidth||50),split=splitCount(allPosts,stocked),postCounts=posts.map(r=>split[allPosts.indexOf(map.rooms[r].cell)]||0);
    const adj=map.rooms.map(()=>[]);for(const[a,b]of map.edges){adj[a].push(b);adj[b].push(a);}
    const bfs=from=>{const d=new Int32Array(map.rooms.length).fill(-1),q=[from];d[from]=0;for(let k=0;k<q.length;k++)for(const n of adj[q[k]])if(d[n]<0){d[n]=d[q[k]]+1;q.push(n);}return d;};
    const homeDist=new Map(homes.map(h=>[h,bfs(h)])),range=h=>posts.length?map.rooms[h].kind==="lair"?ROAM_RANGE:GUARD_RANGE:99;
    const boss=input.bossName&&map.boss>=0?{name:input.bossName,level:input.bossLevel||1,race:input.bossRace||"",room:map.boss}:null;
    let fallBudget=input.actual?.visitors?scaled(totalMonsters,Math.min(totalMonsters,input.monsterLoss|0),repM):0;
    const adventurers=(input.walk||[]).map((w,i)=>{
      // 同じマスでの「歩く」と「戦う」などは1つの滞在にまとめる
      const visits=[];let t=i*GAP;
      const add=(cell,event,hp,stress,opponent)=>{
        const last=visits[visits.length-1];
        if(last&&last.cell===cell&&event==="look")return;
        // 魔物の作戦（仲間を呼ぶ・弱った人をねらう・追いかける）は、つづく戦いのしるしとして残す
        if(last&&last.cell===cell&&["call","hunt","chase"].includes(last.event))(last.notes||=[]).push(last.event);
        if(last&&last.cell===cell){last.event=event;last.opponent=opponent;last.hpAfter=hp;last.stress=stress;last.leave=last.arrive+FIGHT;t=last.leave;return;}
        if(visits.length)t+=MOVE;
        const stay=event==="look"?LOOK:FIGHT;visits.push({cell,room:room(cell),arrive:t,leave:t+stay,event,opponent,hpBefore:last?last.hpAfter:hp,hpAfter:hp,stress});t+=stay;
      };
      for(const[cell,code,hp,stress]of w.steps){
        const[event,who]=code.split(":");
        const kind=["win","fall","trap","loot","empty","heal","rest","decor","sign","secret","locked","key","door","pit","spot","call","hunt","hide","chase","dark"].includes(event)?event:"look";
        add(cell,kind,hp/100,stress/100,who==="boss"?"boss":who==="trap"?"trap":who==="pit"?"pit":who);
      }
      const deathVisit=w.outcome==="defeated"?visits.length-1:-1;
      if(w.outcome!=="defeated")for(const cell of w.back){t+=MOVE;visits.push({cell,room:room(cell),arrive:t,leave:t+LOOK,event:"look",hpBefore:visits[visits.length-1].hpAfter,hpAfter:visits[visits.length-1].hpAfter,stress:visits[visits.length-1].stress});t+=LOOK;}
      return{id:`a${i}`,type:w.type,level:w.level,fate:w.outcome==="defeated"?"defeated":"escaped",reason:w.outcome,loot:w.loot,visits,deathVisit,end:t};
    });
    // 魔物との戦い：その部屋の魔物を相手にする。月にやられた魔物の割合ぶん、冒険者が勝った戦いで魔物がたおれる
    const encounters=[];adventurers.forEach(a=>a.visits.forEach(v=>{if(["win","fall"].includes(v.event))encounters.push({a,v});}));
    encounters.sort((x,y)=>x.v.arrive-y.v.arrive);
    const busy=new Map();
    for(const{v}of encounters){
      if(["boss","trap","mimic","pit"].includes(v.opponent))continue;
      // 戦うのは、その場所にいちばん近い持ち場（巣と戦ったなら巣、見張りなら見張り）の魔物。いま別の戦いをしていない魔物から
      const want=v.opponent==="lair"?"lair":v.opponent==="guard"?"guard":null,near=h=>homeDist.get(h)[v.room]<0?1e9:homeDist.get(h)[v.room];
      const kindHomes=homes.filter(h=>!want||map.rooms[h].kind===want),pool=kindHomes.length?kindHomes:homes,home=pool.reduce((a,b)=>near(b)<near(a)?b:a,pool[0]);
      const free=m=>!(busy.get(m.id)||[]).some(([a,b])=>a<v.leave&&v.arrive<b);
      const alive=monsters.filter(m=>m.home===home&&(m.fallAt===null||m.fallAt>v.arrive));
      // その持ち場の魔物がみんな戦っていたら、近いほかの持ち場の手のあいた魔物が来る
      const others=monsters.filter(m=>m.home!==home&&m.fallAt===null&&free(m)).sort((a,b)=>near(a.home)-near(b.home));
      const standing=alive.find(m=>m.fallAt===null&&free(m))||others[0]||alive.find(m=>m.fallAt===null);
      const target=standing||alive[0]||monsters.find(m=>m.fallAt===null);
      if(target)(busy.get(target.id)||busy.set(target.id,[]).get(target.id)).push([v.arrive,v.leave]);
      if(v.opponent==="surprise")v.surprise=true;
      v.opponent=target?.id||"trap";
      if(v.event==="win"&&standing&&fallBudget>0){standing.fallAt=v.leave;v.kills=[standing.id];fallBudget--;}
    }
    // 魔物とボスの戦い（体力のバー用）：相手ごとに、いつ戦い、勝ったか・たおれたか
    const fights={};for(const{a,v}of encounters){const id=v.opponent==="boss"?"boss":v.opponent;if(!id||["trap","pit","mimic"].includes(id))continue;(fights[id]||=[]).push({arrive:v.arrive,leave:v.leave,lost:v.event==="win",kill:Boolean(v.kills?.includes(id))||(id==="boss"&&v.event==="win"&&a.fate!=="defeated"&&v.hpAfter>=BOSS_BEAT)});}
    for(const list of Object.values(fights))list.sort((x,y)=>x.arrive-y.arrive);
    const duration=Math.max(4,...adventurers.map(a=>a.end))+1.2;
    // 魔物の歩く道すじ：持ち場のまわりをうろつき、戦いの時刻までに その場所へ歩いて行く
    const fightAt={};for(const{v}of encounters)if(v.opponent&&v.opponent!=="boss")(fightAt[v.opponent]||=[]).push(v);
    for(const m of monsters)m.route=wander(m,(fightAt[m.id]||[]).sort((x,y)=>x.arrive-y.arrive),m.fallAt??duration,adj,bfs,homeDist.get(m.home),range(m.home));
    const count=k=>adventurers.filter(a=>a.reason===k).length;
    return{map,kind:input.kind||"cave",monsters,posts:posts.map((room,i)=>({room,count:postCounts[i]})),boss,adventurers,duration,fights,
      counts:{adventurers:adventurers.length,defeated:count("defeated"),escaped:adventurers.length-count("defeated"),looters:adventurers.filter(a=>a.loot).length,monsters:repM,monstersFallen:monsters.filter(m=>m.fallAt!==null).length,satisfied:count("satisfied"),pinch:count("pinch"),stressed:count("stressed"),bored:count("bored")},
      actual:input.actual||{visitors:0,souls:0,escaped:0,treasureTaken:0,monsterLoss:0}};
  }
  // 魔物が入口から行ける（抜け道も通る）魔物の巣と見張りのマス（マスの順）
  function monsterPosts(grid,cols,rows,N){
    const open=i=>i>=0&&i<grid.length&&i%N<cols&&Math.floor(i/N)<rows&&grid[i]!=="",start=grid.indexOf("entrance");if(start<0)return[];
    const seen=new Uint8Array(grid.length),q=[start];seen[start]=1;for(let k=0;k<q.length;k++){const i=q[k];for(const n of [i%N>0?i-1:-1,i%N<N-1?i+1:-1,i-N,i+N])if(open(n)&&!seen[n]){seen[n]=1;q.push(n);}}
    const list=[];for(let i=0;i<grid.length;i++)if(seen[i]&&(grid[i]==="lair"||grid[i]==="guard"))list.push(i);return list;
  }
  // total 匹を持ち場の数で同じだけに分ける（あまりは前の持ち場から1匹ずつ）
  function splitCount(posts,total){const n=posts.length;return posts.map((_,i)=>n?Math.floor(total/n)+(i<total%n?1:0):0);}
  // 魔物がうろつく道すじ [{t,room}]。となりの2つの間は歩く（同じ場所なら立ち止まる）。
  //   持ち場から range 歩以内をうろつき、戦いの時刻までに その場所へ行く。間に合わないときは急いで歩く
  function wander(m,fights,end,adj,bfs,zone,range){
    const rnd=rng(m.id),key=[{t:0,room:m.home}];let t=0,room=m.home,prev=-1;
    const ok=n=>zone[n]>=0&&(zone[n]<=range||zone[n]<zone[room]);
    const go=(next,dt)=>{key.push({t,room});t+=dt;key.push({t,room:next});prev=room;room=next;};
    const roam=(limit,dist)=>{
      while(t+M_STEP<=limit){
        const opts=adj[room].filter(n=>ok(n)&&(!dist||t+M_STEP+dist[n]*M_STEP<=limit));
        if(!opts.length||rnd()<M_REST){t+=M_STEP;continue;}
        const fwd=opts.filter(n=>n!==prev),list=fwd.length?fwd:opts;go(list[Math.floor(rnd()*list.length)],M_STEP);
      }
    };
    for(const v of fights){
      if(v.arrive>=end)break;
      const dist=bfs(v.room);if(dist[room]<0)continue;
      roam(v.arrive,dist);
      const steps=dist[room],dt=steps?Math.max(0.12,Math.min(M_STEP,(v.arrive-t)/steps)):0;
      while(dist[room]>0){const next=adj[room].find(n=>dist[n]===dist[room]-1);go(next,dt);}
      key.push({t:Math.max(t,v.arrive),room});t=Math.max(t,v.leave);key.push({t,room});prev=-1;
    }
    roam(end,null);key.push({t:Math.max(t,end),room});
    return key;
  }
  function rng(text){let h=2166136261;for(const c of String(text)){h^=c.charCodeAt(0);h=Math.imul(h,16777619);}let v=h>>>0;return()=>{v+=0x6D2B79F5;let x=v;x=Math.imul(x^(x>>>15),x|1);x^=x+Math.imul(x^(x>>>7),x|61);return((x^(x>>>14))>>>0)/4294967296;};}
  // いまの魔物の場所：a から b へ p の割合まで歩いた所（a===b なら立ち止まっている）
  function monsterAt(m,time){
    const r=m.route;if(!r||!r.length)return{a:m.room,b:m.room,p:0,moving:false};
    if(time<=r[0].t)return{a:r[0].room,b:r[0].room,p:0,moving:false};
    let lo=0,hi=r.length-1;if(time>=r[hi].t)return{a:r[hi].room,b:r[hi].room,p:0,moving:false};
    while(hi-lo>1){const mid=(lo+hi)>>1;if(r[mid].t<=time)lo=mid;else hi=mid;}
    const A=r[lo],B=r[hi],p=B.t>A.t?(time-A.t)/(B.t-A.t):1;return{a:A.room,b:B.room,p,moving:A.room!==B.room};
  }
  // 魔物・ボスの体力（0〜1）：戦うたびに少しずつへり（負けた戦いは大きく）、たおれる戦いでは0まで。冒険者の体力は足取りの記録の値
  const BOSS_BEAT=0.6;
  function unitHp(plan,id,time){
    let hp=1;
    for(const f of plan.fights?.[id]||[]){
      if(time<f.arrive)break;
      const p=Math.min(1,(time-f.arrive)/Math.max(0.01,f.leave-f.arrive));
      if(f.kill){hp*=1-p;if(p>=1)return 0;continue;}
      hp=Math.max(0.15,hp-(f.lost?0.3:0.12)*p);
    }
    return hp;
  }
  return{plan,customLayout,scaled,unitHp,monsterAt,splitCount,monsterPosts,MOVE,FIGHT};
});
