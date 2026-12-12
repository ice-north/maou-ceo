(function(root,factory){const api=factory();if(typeof module!=="undefined"&&module.exports)module.exports=api;root.PatrolCore=api;})(globalThis,function(){
  "use strict";
  // Plans what the patrol view shows. Representatives are scaled from the monthly numbers so that
  // what the player sees (falls, escapes, loot, monster losses) matches the calculation.
  const MOVE=0.9,FIGHT=1.3,LOOK=0.35,GAP=1.1,MAX_ADVENTURERS=8,MAX_MONSTERS=10;
  function rng(seed){let v=seed>>>0;return()=>{v+=0x6D2B79F5;let t=v;t=Math.imul(t^(t>>>15),t|1);t^=t+Math.imul(t^(t>>>7),t|61);return((t^(t>>>14))>>>0)/4294967296;};}
  function hashText(text){let h=2166136261;for(const c of String(text)){h^=c.charCodeAt(0);h=Math.imul(h,16777619);}return h>>>0;}
  function scaled(total,part,reps){if(!total||!reps)return 0;let n=Math.round(reps*part/total);if(part>0)n=Math.max(1,n);if(part<total&&reps>1)n=Math.min(reps-1,n);return Math.max(0,Math.min(reps,n));}
  function shuffle(list,random){for(let i=list.length-1;i>0;i--){const j=Math.floor(random()*(i+1));[list[i],list[j]]=[list[j],list[i]];}return list;}

  function layout(size,floors,random){
    const cols=Math.min(7,3+size),rows=Math.min(5,1+floors),rooms=[];
    for(let y=0;y<rows;y++)for(let x=0;x<cols;x++)rooms.push({id:rooms.length,x,y,kind:"hall"});
    const at=(x,y)=>x>=0&&y>=0&&x<cols&&y<rows?y*cols+x:-1,edges=new Set(),key=(a,b)=>a<b?`${a}-${b}`:`${b}-${a}`;
    const seen=new Set([at(0,rows-1)]),stack=[at(0,rows-1)];
    while(stack.length){const cur=stack[stack.length-1],r=rooms[cur];const next=shuffle([[1,0],[-1,0],[0,1],[0,-1]].map(([dx,dy])=>at(r.x+dx,r.y+dy)).filter(i=>i>=0&&!seen.has(i)),random);if(!next.length){stack.pop();continue;}edges.add(key(cur,next[0]));seen.add(next[0]);stack.push(next[0]);}
    for(const r of rooms)for(const [dx,dy] of [[1,0],[0,1]]){const j=at(r.x+dx,r.y+dy);if(j>=0&&random()<0.18)edges.add(key(r.id,j));}
    const links=rooms.map(()=>[]);for(const e of edges){const[a,b]=e.split("-").map(Number);links[a].push(b);links[b].push(a);}
    const entrance=at(0,rows-1),prev=new Array(rooms.length).fill(-1),dist=new Array(rooms.length).fill(-1),queue=[entrance];dist[entrance]=0;
    for(let i=0;i<queue.length;i++)for(const n of links[queue[i]])if(dist[n]<0){dist[n]=dist[queue[i]]+1;prev[n]=queue[i];queue.push(n);}
    const treasure=dist.indexOf(Math.max(...dist)),path=[];for(let i=treasure;i>=0;i=prev[i])path.unshift(i);
    const boss=path[path.length-2];
    rooms[entrance].kind="entrance";rooms[treasure].kind="treasure";if(boss!==entrance)rooms[boss].kind="boss";
    return{cols,rows,rooms,edges:[...edges].map(e=>e.split("-").map(Number)),links,entrance,treasure,boss,path};
  }

  function plan(input){
    const random=rng(hashText(input.seedText||"patrol")),map=layout(input.size||1,input.floors||1,random);
    const visitors=Math.max(0,input.visitors|0),souls=Math.min(visitors,Math.max(0,input.souls|0)),escaped=visitors-souls;
    const repA=Math.min(MAX_ADVENTURERS,visitors),defeated=scaled(visitors,souls,repA),escapedReps=repA-defeated;
    const looters=escaped&&input.treasureTaken>0?Math.min(escapedReps,Math.max(1,Math.round(escapedReps*Math.min(escaped,input.treasureTaken)/escaped))):0;
    const garrison=Object.entries(input.garrison||{}).filter(([,n])=>n>0),stocked=garrison.reduce((n,[,c])=>n+c,0),totalMonsters=stocked?Math.max(stocked,input.monsterTotal|0):0;
    const repM=Math.min(MAX_MONSTERS,totalMonsters),fallen=visitors?Math.min(repM,scaled(totalMonsters,Math.min(totalMonsters,input.monsterLoss|0),repM)):0;
    // Representative monsters keep the garrison's mix of species.
    const kinds=[];if(repM){let left=repM;garrison.forEach(([key,count],i)=>{const n=i===garrison.length-1?left:Math.min(left,Math.max(1,Math.round(repM*count/stocked)));for(let k=0;k<n;k++)kinds.push(key);left-=n;});}
    const pathRooms=map.path.slice(1,-1).filter(r=>r!==map.boss),open=map.rooms.filter(r=>r.kind==="hall").map(r=>r.id);
    const monsters=kinds.slice(0,repM).map((key,i)=>({id:`m${i}`,key,fated:i<fallen,room:i<fallen?(pathRooms.length?pathRooms[i%pathRooms.length]:map.boss):(i%2&&open.length?open[Math.floor(random()*open.length)]:pathRooms[Math.floor(random()*Math.max(1,pathRooms.length))]??map.boss),fallAt:null}));
    shuffle(monsters,random);
    const boss=input.bossName?{name:input.bossName,level:input.bossLevel||1,room:map.boss}:null;
    const hasFoe=room=>monsters.some(m=>m.room===room)||(boss&&boss.room===room);
    const hasStableFoe=room=>monsters.some(m=>m.room===room&&!m.fated)||(boss&&boss.room===room);
    const fates=shuffle([...Array(defeated).fill("defeated"),...Array(escapedReps).fill("escaped")],random);
    let lootLeft=looters;
    const lastFated=Math.max(0,...monsters.filter(m=>m.fated).map(m=>map.path.indexOf(m.room)));
    const adventurers=fates.map((fate,i)=>{
      const loot=fate==="escaped"&&lootLeft-->0,level=Math.max(1,(input.avgLevel||3)+Math.floor(random()*3)-1);
      const last=map.path.length-1;
      let turn=fate==="defeated"?1+Math.floor(random()*last):loot?last:Math.max(lastFated,1+Math.floor(random()*Math.max(1,last-1)));
      if(fate==="defeated"){const foes=map.path.slice(1).map((r,k)=>k+1).filter(k=>hasStableFoe(map.path[k]));if(foes.length)turn=random()<0.4&&foes.includes(map.path.indexOf(map.boss))?map.path.indexOf(map.boss):foes[Math.floor(random()*foes.length)];}
      const route=[];
      map.path.slice(0,turn+1).forEach((room,k)=>{route.push(room);const side=map.links[room].filter(n=>!map.path.includes(n));if(k>0&&k<turn&&side.length&&random()<0.3){const s=side[Math.floor(random()*side.length)];route.push(s,room);}});
      if(fate==="escaped")route.push(...map.path.slice(0,turn).reverse());
      let t=i*GAP;const visits=route.map((room,k)=>{if(k)t+=MOVE;const stay=hasFoe(room)?FIGHT:room===map.treasure?FIGHT:LOOK;const v={room,arrive:t,leave:t+stay,event:"look"};t+=stay;return v;});
      return{id:`a${i}`,level,fate,loot,visits,deathVisit:fate==="defeated"?visits.length-1:-1,end:t};
    });
    // Resolve encounters in time order: escapes defeat fated monsters, defeats happen at the planned room.
    const encounters=[];adventurers.forEach(a=>a.visits.forEach((v,k)=>encounters.push({a,v,k})));
    encounters.sort((x,y)=>x.v.arrive-y.v.arrive);
    const noEscapes=!adventurers.some(a=>a.fate==="escaped");
    for(const {a,v,k} of encounters){
      const alive=monsters.filter(m=>m.room===v.room&&(m.fallAt===null||m.fallAt>v.arrive));
      const bossHere=boss&&boss.room===v.room;
      if(v.room===map.treasure&&a.loot){v.event="loot";continue;}
      const fated=alive.filter(m=>m.fated&&m.fallAt===null);
      if(a.fate==="defeated"&&k===a.deathVisit){v.event="fall";v.opponent=(alive.find(m=>!m.fated)||alive[0])?.id||(bossHere?"boss":"trap");if(noEscapes&&fated.length){fated.forEach(m=>{m.fallAt=v.leave;});v.kills=fated.map(m=>m.id);}continue;}
      if(!alive.length&&!bossHere){v.event="look";continue;}
      v.opponent=(fated[0]||alive[0])?.id||"boss";
      if((a.fate==="escaped"||noEscapes)&&fated.length){fated.forEach(m=>{m.fallAt=v.leave;});v.event="win";v.kills=fated.map(m=>m.id);continue;}
      v.event="fight";
    }
    // Any fated monster nobody reached falls in the last fight of the month, so counts always match.
    for(const m of monsters.filter(m=>m.fated&&m.fallAt===null)){const last=encounters.filter(e=>["fight","win","fall"].includes(e.v.event)).pop();if(last){m.fallAt=last.v.leave;m.room=last.v.room;(last.v.kills??=[]).push(m.id);}else m.fallAt=0;}
    adventurers.forEach(a=>{if(a.fate==="defeated"){a.visits=a.visits.slice(0,a.deathVisit+1);a.end=a.visits[a.visits.length-1].leave;}});
    const duration=Math.max(4,...adventurers.map(a=>a.end))+1.2;
    return{map,monsters,boss,adventurers,duration,counts:{adventurers:repA,defeated,escaped:escapedReps,looters,monsters:repM,monstersFallen:monsters.filter(m=>m.fallAt!==null).length},actual:{visitors,souls,escaped,treasureTaken:input.treasureTaken|0,monsterLoss:input.monsterLoss|0}};
  }
  return{plan,layout,scaled,MOVE,FIGHT};
});
