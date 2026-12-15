(function(root,factory){const api=factory();if(typeof module!=="undefined"&&module.exports)module.exports=api;root.PatrolCore=api;})(globalThis,function(){
  "use strict";
  // 巡回観察の再生計画（DOMなし）。DungeonSim が実際に歩かせた冒険者の足取り（DungeonSim.sample）を、そのまま時間の流れに直す。
  // 画面の冒険者は月の結果から帰り方の割合を保って選んだ代表なので、見えるものと月の数字が一致する。
  // 1マス歩く・戦う・見る時間（×1の速さで秒）。ゆっくり目で、どこを通ってだれと戦うかを目で追えるように
  const MOVE=0.22,FIGHT=1.8,LOOK=0.08,GAP=1.4,MAX_MONSTERS=10;
  function scaled(total,part,reps){if(!total||!reps)return 0;let n=Math.round(reps*part/total);if(part>0)n=Math.max(1,n);if(part<total&&reps>1)n=Math.min(reps-1,n);return Math.max(0,Math.min(reps,n));}

  // プレイヤーが作った方眼紙から、入口とつながるマスだけの図を作る（1マス＝1つの場所）
  function customLayout(grid,cols,rows,width,lit){
    const N=width||50,open=i=>i>=0&&i<grid.length&&i%N<cols&&Math.floor(i/N)<rows&&grid[i]!==""&&grid[i]!=="tunnel";
    const near=i=>[i%N>0?i-1:-1,i%N<N-1?i+1:-1,i-N,i+N].filter(open);
    const start=Math.max(0,grid.indexOf("entrance")),order=[start],seen=new Set([start]);for(let k=0;k<order.length;k++)for(const n of near(order[k]))if(!seen.has(n)){seen.add(n);order.push(n);}
    const idOf=new Map(order.map((cell,id)=>[cell,id]));
    const rooms=order.map((cell,id)=>({id,cell,x:cell%N,y:Math.floor(cell/N),kind:grid[cell],dark:Boolean(lit)&&!lit[cell]}));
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
    // 魔物は魔物の巣に住む。巣がなければ通路や部屋をうろつく
    const lairs=map.rooms.filter(r=>r.kind==="lair"||r.kind==="guard").map(r=>r.id),halls=map.rooms.filter(r=>["path","room","torch"].includes(r.kind)).map(r=>r.id);
    const homes=lairs.length?lairs:halls.length?halls:[map.boss>=0?map.boss:0];
    const monsters=kinds.slice(0,repM).map((key,i)=>({id:`m${i}`,key,room:homes[i%homes.length],fallAt:null}));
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
    for(const{v}of encounters){
      if(["boss","trap","mimic","pit"].includes(v.opponent))continue;
      const alive=monsters.filter(m=>m.room===v.room&&(m.fallAt===null||m.fallAt>v.arrive));
      const standing=alive.find(m=>m.fallAt===null)||monsters.find(m=>m.fallAt===null&&m.room===v.room);
      const target=standing||alive[0]||monsters.find(m=>m.fallAt===null);
      if(v.opponent==="surprise")v.surprise=true;
      v.opponent=target?.id||"trap";
      if(v.event==="win"&&standing&&fallBudget>0){standing.fallAt=v.leave;v.kills=[standing.id];fallBudget--;}
    }
    // 魔物とボスの戦い（体力のバー用）：相手ごとに、いつ戦い、勝ったか・たおれたか
    const fights={};for(const{a,v}of encounters){const id=v.opponent==="boss"?"boss":v.opponent;if(!id||["trap","pit","mimic"].includes(id))continue;(fights[id]||=[]).push({arrive:v.arrive,leave:v.leave,lost:v.event==="win",kill:Boolean(v.kills?.includes(id))||(id==="boss"&&v.event==="win"&&a.fate!=="defeated"&&v.hpAfter>=BOSS_BEAT)});}
    for(const list of Object.values(fights))list.sort((x,y)=>x.arrive-y.arrive);
    const duration=Math.max(4,...adventurers.map(a=>a.end))+1.2;
    const count=k=>adventurers.filter(a=>a.reason===k).length;
    return{map,kind:input.kind||"cave",monsters,boss,adventurers,duration,fights,
      counts:{adventurers:adventurers.length,defeated:count("defeated"),escaped:adventurers.length-count("defeated"),looters:adventurers.filter(a=>a.loot).length,monsters:repM,monstersFallen:monsters.filter(m=>m.fallAt!==null).length,satisfied:count("satisfied"),pinch:count("pinch"),stressed:count("stressed"),bored:count("bored")},
      actual:input.actual||{visitors:0,souls:0,escaped:0,treasureTaken:0,monsterLoss:0}};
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
  return{plan,customLayout,scaled,unitHp,MOVE,FIGHT};
});
