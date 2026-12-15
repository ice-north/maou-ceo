"use strict";

// Patrol view: watch adventurers walk, fight and go home. Everything shown is a real walk from DungeonSim
// (kept by DungeonSim.sample, so the mix of outcomes matches the month), turned into a timeline by PatrolCore.plan.
const PATROL_W=720,PATROL_H=420;
const PATROL_COLORS={slime:"#5fbf6a",rat:"#8a8078",bat:"#7b5ca8",snake:"#c9a227",spider:"#584868",zombie:"#7f9a74",skeleton:"#e8e2d0",ghost:"#d8e0f0",gargoyle:"#788088"};
let patrolSession=null;

function patrolRoomRects(map){
  // 方眼紙の1マスをそのまま1枚のタイルとして描く。掘ったところだけが画面に収まるように広げる
  const xs=map.rooms.map(r=>r.x),ys=map.rooms.map(r=>r.y),x0=Math.min(...xs),y0=Math.min(...ys),cols=Math.max(...xs)-x0+1,rows=Math.max(...ys)-y0+1;
  const cell=Math.min(60,(PATROL_W-24)/cols,(PATROL_H-24)/rows),ox=(PATROL_W-cell*cols)/2-x0*cell,oy=(PATROL_H-cell*rows)/2-y0*cell;
  const dug=new Set(map.rooms.map(r=>`${r.x},${r.y}`)),open=(r,dx,dy)=>dug.has(`${r.x+dx},${r.y+dy}`);
  return map.rooms.map(r=>({x:ox+r.x*cell,y:oy+r.y*cell,w:cell,h:cell,cx:ox+(r.x+0.5)*cell,cy:oy+(r.y+0.5)*cell,cell,up:open(r,0,-1),down:open(r,0,1),left:open(r,-1,0),right:open(r,1,0),ul:open(r,-1,-1),ur:open(r,1,-1),dl:open(r,-1,1),dr:open(r,1,1)}));
}
function patrolSlot(rect,index,total,spread=0.28){const a=index/Math.max(1,total)*Math.PI*2+0.6,r=total>1?rect.w*spread:0;return{x:rect.cx+Math.cos(a)*r,y:rect.cy+Math.sin(a)*r*0.8};}

const PATROL_LEAVE={satisfied:"満足して帰っていった（いい口コミを書いてくれそう）",pinch:"ピンチになって逃げ帰った",stressed:"せまくて暗い道にうんざりして帰った",bored:"見る所がなくて、ものたりなそうに帰った"};
function patrolEvents(plan){
  const events=[],name=id=>{if(id==="boss")return plan.boss?`ボス${plan.boss.name}`:"ボス";if(id==="trap")return "わな";if(id==="pit")return "落とし穴";if(id==="guard")return "見張りの魔物";if(id==="mimic")return "ミミック";const m=plan.monsters.find(m=>m.id===id);return m?monsterLabel(m.key):"魔物";};
  for(const a of plan.adventurers){
    const label=`${DungeonSim.TYPES[a.type]?.name||"冒険者"}Lv${a.level}`;
    a.visits.forEach((v,k)=>{
      if(k===0)events.push({t:v.arrive,text:`${label}が入口からやってきた`});
      if(v.surprise&&["win","fall"].includes(v.event))events.push({t:v.arrive,text:`まがり角の物かげから、魔物が${label}に不意打ち！`});
      for(const note of v.notes||[]){
        if(note==="chase")events.push({t:v.arrive,text:`宝を持って帰る${label}を、見張りの魔物が追いかけてきた！`});
        if(note==="hunt")events.push({t:v.arrive,text:`弱った${label}を、見張りの魔物がねらってきた！`});
        if(note==="call")events.push({t:v.arrive,text:v.opponent==="boss"?"魔物たちが抜け道を通って、ボスを守りに来た！":`魔物が仲間を呼んだ！ 近くの魔物が助けに来た`});
      }
      if(v.event==="hide")events.push({t:v.leave,text:`${label}が強すぎて、魔物はかくれてやりすごした`});
      if(v.event==="win")events.push({t:v.leave,text:v.kills?.length?`${label}が${name(v.opponent)}をたおした`:`${label}が${name(v.opponent)}と戦って先へ進んだ`,kind:v.kills?.length?"monster":null,count:v.kills?.length||0});
      if(v.event==="fall")events.push({t:v.leave,text:`${label}が${name(v.opponent)}にやられ、魂になった！`,kind:"defeated"});
      if(v.event==="secret")events.push({t:v.leave,text:`${label}が隠し扉を見つけた！`});
      if(v.event==="locked")events.push({t:v.leave,text:`${label}は鍵のかかった扉を見つけた。鍵をさがそう`});
      if(v.event==="key")events.push({t:v.leave,text:`${label}が鍵を手に入れた`});
      if(v.event==="door")events.push({t:v.leave,text:`${label}が鍵で扉を開けた`});
      if(v.event==="pit")events.push({t:v.leave,text:`${label}が落とし穴に落ちて、入口まで もどされた！`});
      if(v.event==="spot")events.push({t:v.leave,text:`${label}が${v.opponent==="mimic"?"ミミック":v.opponent==="pit"?"落とし穴":"ワナ"}を見ぬいた`});
      if(v.event==="rest")events.push({t:v.leave,text:`${label}が休けい所でひと息ついた`});
      if(v.event==="decor")events.push({t:v.leave,text:`${label}がかざりを見て「すごい！」`});
      if(v.event==="sign")events.push({t:v.leave,text:`${label}が道しるべを読んだ`});
      if(v.event==="dark")events.push({t:v.leave,text:`${label}「暗くて何も見えないや……」`});
      if(v.event==="heal")events.push({t:v.leave,text:`${label}が回復の泉でひと休みした`});
      if(v.event==="trap")events.push({t:v.leave,text:`${label}がワナにかかった！`});
      if(v.event==="loot")events.push({t:v.leave,text:`${label}が宝箱から${CompanyCore.itemInfo(v.opponent)?.name||"宝"}を見つけた！`,kind:a.loot?"loot":null});
      if(v.opponent==="mimic"&&["win","fall"].includes(v.event))events.push({t:v.arrive,text:`宝箱がミミックだった！ ${label}がびっくり`});
      if(v.event==="empty")events.push({t:v.leave,text:`${label}は宝を見つけられなかった`});
    });
    if(a.fate==="escaped")events.push({t:a.end,text:`${label}が${PATROL_LEAVE[a.reason]}`,kind:"escaped"});
  }
  return events.sort((x,y)=>x.t-y.t);
}

function patrolPosition(a,t,rects){
  const v=a.visits;if(t<v[0].arrive)return null;
  for(let k=0;k<v.length;k++){
    if(t<=v[k].leave)return{room:v[k].room,visit:v[k],moving:false,p:{x:rects[v[k].room].cx,y:rects[v[k].room].cy}};
    const next=v[k+1];if(next&&t<next.arrive){const f=(t-v[k].leave)/(next.arrive-v[k].leave),a0=rects[v[k].room],b0=rects[next.room];return{moving:true,p:{x:a0.cx+(b0.cx-a0.cx)*f,y:a0.cy+(b0.cy-a0.cy)*f}};}
  }
  return null;
}

// 冒険者・魔物・ボスはファミコン風のドット絵（PixelSprites）で描く（足もとを y に合わせる）。なければ下の手描きにもどる
const PATROL_BOSS_ART={"大スライム":"unit_boss_slime","ゴブリン":"unit_boss_goblin","鬼族":"unit_boss_oni","死霊族":"unit_boss_undead","竜族":"unit_boss_dragon"},PATROL_ADV_ART={treasure:"unit_adv_treasure",fighter:"unit_adv_warrior",explorer:"unit_adv_explorer"};
function patrolSprite(ctx,name,x,y,size,dir="down"){const id=name&&name.replace(/^unit_/,"");if(!id||typeof PixelSprites==="undefined"||!PixelSprites.IDS.includes(id))return false;ctx.fillStyle="rgba(0,0,0,.45)";ctx.beginPath();ctx.ellipse(x,y+size*0.12,size*0.32,size*0.1,0,0,7);ctx.fill();return PixelSprites.draw(ctx,id,dir,Math.floor((patrolSession?.time||0)*4+x)%2,x,y+size*0.15,size);}
function drawMonster(ctx,key,x,y,s,t,hp){
  const id=key.split(":lv")[0];
  if(patrolSprite(ctx,PATROL_COLORS[id]?`unit_${id}`:"",x,y+s*0.5+Math.sin(t*4+x)*s*0.08,s*3.8)){if(hp!==undefined)drawHp(ctx,x,y-s*1.7,s*2,hp);return;}
  const color=PATROL_COLORS[id]||"#888",bob=Math.sin(t*4+x)*s*0.08;
  ctx.save();ctx.translate(x,y+bob);ctx.fillStyle=color;ctx.strokeStyle="#20382f";ctx.lineWidth=1.5;
  if(id==="slime"){ctx.beginPath();ctx.moveTo(-s,s*0.5);ctx.quadraticCurveTo(-s,-s*0.9,0,-s*0.9);ctx.quadraticCurveTo(s,-s*0.9,s,s*0.5);ctx.closePath();ctx.fill();ctx.stroke();}
  else if(id==="bat"){const flap=Math.sin(t*14)*0.5;ctx.beginPath();ctx.moveTo(0,0);ctx.lineTo(-s*1.3,-s*(0.6+flap));ctx.lineTo(-s*0.6,s*0.2);ctx.lineTo(0,0);ctx.lineTo(s*1.3,-s*(0.6+flap));ctx.lineTo(s*0.6,s*0.2);ctx.closePath();ctx.fill();ctx.stroke();ctx.beginPath();ctx.arc(0,0,s*0.45,0,7);ctx.fill();ctx.stroke();}
  else if(id==="snake"){ctx.lineWidth=s*0.5;ctx.strokeStyle=color;ctx.lineCap="round";ctx.beginPath();for(let i=0;i<=8;i++){const px=-s+i*s/4,py=Math.sin(i*1.2+t*5)*s*0.3+s*0.3;i?ctx.lineTo(px,py):ctx.moveTo(px,py);}ctx.stroke();ctx.fillStyle=color;ctx.beginPath();ctx.arc(s,Math.sin(9.6+t*5)*s*0.3+s*0.1,s*0.38,0,7);ctx.fill();}
  else if(id==="zombie"||id==="skeleton"){ctx.fillRect(-s*0.45,-s*0.4,s*0.9,s*1.1);ctx.strokeRect(-s*0.45,-s*0.4,s*0.9,s*1.1);ctx.beginPath();ctx.arc(0,-s*0.75,s*0.42,0,7);ctx.fill();ctx.stroke();if(id==="zombie"){ctx.fillRect(s*0.45,-s*0.3,s*0.6,s*0.22);}else{ctx.strokeStyle="#20382f";for(let i=0;i<3;i++){ctx.beginPath();ctx.moveTo(-s*0.35,-s*0.15+i*s*0.28);ctx.lineTo(s*0.35,-s*0.15+i*s*0.28);ctx.stroke();}}}
  ctx.fillStyle="#20382f";const eyeY=id==="zombie"||id==="skeleton"?-s*0.8:id==="snake"?-9e9:-s*0.25;if(eyeY>-1e9){ctx.beginPath();ctx.arc(-s*0.2,eyeY,s*0.1,0,7);ctx.arc(s*0.2,eyeY,s*0.1,0,7);ctx.fill();}
  ctx.restore();
  if(hp!==undefined)drawHp(ctx,x,y-s*1.5,s*2,hp);
}
function drawBoss(ctx,x,y,s,t,hp,race){
  if(patrolSprite(ctx,PATROL_BOSS_ART[race],x,y+s*0.8+Math.sin(t*2)*2,s*3.2)){if(hp!==undefined)drawHp(ctx,x,y-s*1.9,s*2,hp);return;}
  ctx.save();ctx.translate(x,y+Math.sin(t*2)*2);ctx.fillStyle="#8e5bb8";ctx.strokeStyle="#20382f";ctx.lineWidth=2;
  ctx.beginPath();ctx.moveTo(-s,s*0.8);ctx.quadraticCurveTo(-s*1.1,-s,0,-s);ctx.quadraticCurveTo(s*1.1,-s,s,s*0.8);ctx.closePath();ctx.fill();ctx.stroke();
  ctx.fillStyle="#6b3d8f";ctx.beginPath();ctx.moveTo(-s*0.7,-s*0.7);ctx.lineTo(-s*0.9,-s*1.5);ctx.lineTo(-s*0.3,-s*0.95);ctx.moveTo(s*0.7,-s*0.7);ctx.lineTo(s*0.9,-s*1.5);ctx.lineTo(s*0.3,-s*0.95);ctx.fill();
  ctx.fillStyle="#fff";ctx.beginPath();ctx.arc(-s*0.32,-s*0.25,s*0.2,0,7);ctx.arc(s*0.32,-s*0.25,s*0.2,0,7);ctx.fill();ctx.fillStyle="#b3402f";ctx.beginPath();ctx.arc(-s*0.32,-s*0.22,s*0.09,0,7);ctx.arc(s*0.32,-s*0.22,s*0.09,0,7);ctx.fill();
  ctx.restore();if(hp!==undefined)drawHp(ctx,x,y-s*1.8,s*2,hp);
}
function drawAdventurer(ctx,x,y,s,a,t,carrying){
  if(patrolSprite(ctx,PATROL_ADV_ART[a.type],x,y+s*0.8,s*3.6)){if(carrying){ctx.fillStyle="#e4b33d";ctx.strokeStyle="#20382f";ctx.lineWidth=1;ctx.beginPath();ctx.arc(x-s*0.7,y+s*0.3,s*0.3,0,7);ctx.fill();ctx.stroke();}return;}
  ctx.save();ctx.translate(x,y);ctx.strokeStyle="#20382f";ctx.lineWidth=1.5;
  ctx.fillStyle=a.level>=8?"#c0392b":a.level>=5?"#2d6fb3":"#3f8f5a";ctx.fillRect(-s*0.4,-s*0.2,s*0.8,s);ctx.strokeRect(-s*0.4,-s*0.2,s*0.8,s);
  ctx.fillStyle="#f2c9a0";ctx.beginPath();ctx.arc(0,-s*0.55,s*0.38,0,7);ctx.fill();ctx.stroke();
  ctx.strokeStyle="#d9dde3";ctx.lineWidth=2.5;ctx.beginPath();ctx.moveTo(s*0.45,s*0.3);ctx.lineTo(s*0.95,-s*0.5+Math.sin(t*10)*s*0.1);ctx.stroke();
  if(carrying){ctx.fillStyle="#e4b33d";ctx.strokeStyle="#20382f";ctx.lineWidth=1;ctx.beginPath();ctx.arc(-s*0.6,s*0.3,s*0.3,0,7);ctx.fill();ctx.stroke();}
  ctx.restore();
}
// 体力のバー（緑。冒険者・魔物・ボスの頭の上に いつも出す）
function drawHp(ctx,x,y,w,hp,h=4){ctx.fillStyle="#140c1c";ctx.fillRect(x-w/2-1,y-1,w+2,h+2);ctx.fillStyle="#2a3a2e";ctx.fillRect(x-w/2,y,w,h);ctx.fillStyle="#4cc86e";ctx.fillRect(x-w/2,y,w*Math.max(0,Math.min(1,hp)),h);ctx.fillStyle="rgba(255,255,255,.35)";ctx.fillRect(x-w/2,y,w*Math.max(0,Math.min(1,hp)),1);}
function drawSpark(ctx,x,y,t){ctx.save();ctx.translate(x,y);ctx.rotate(t*9);ctx.strokeStyle="#ffd36b";ctx.lineWidth=2;for(let i=0;i<4;i++){ctx.rotate(Math.PI/4);ctx.beginPath();ctx.moveTo(0,4);ctx.lineTo(0,10+Math.sin(t*30)*3);ctx.stroke();}ctx.restore();}

function drawPatrol(ctx,s){
  const {plan,rects,time:t}=s;ctx.clearRect(0,0,PATROL_W,PATROL_H);
  ctx.fillStyle="#1d2b26";ctx.fillRect(0,0,PATROL_W,PATROL_H);
  const TILE={entrance:"#3f7a5e",path:"#5e5040",torch:"#8a7658",lair:"#4d5a78",trap:"#7a463a",boss:"#5e3a78",treasure:"#8f7428",spring:"#2f6f8a",secret:"#4a4038",pit:"#2a2020",key:"#8a7658",door:"#6b4a2a",guard:"#4d5a78",bench:"#8a7658",decor:"#8a7658",sign:"#5e5040"};
  // 絵があれば、壁と床を作り方ごとの絵でしきつめ、置いた物を絵で描く
  const cell0=rects[0]?.cell||20,art=typeof roomArtSet==="function"?roomArtSet(ctx,plan.kind,cell0):{},sprites=art.floor&&typeof ROOM_SPRITES!=="undefined"?ROOM_SPRITES:null;
  if(art.wall){ctx.save();ctx.translate(rects[0].x-plan.map.rooms[0].x*cell0,rects[0].y-plan.map.rooms[0].y*cell0);ctx.fillStyle=art.wall;ctx.fillRect(-PATROL_W,-PATROL_H,PATROL_W*3,PATROL_H*3);ctx.restore();ctx.fillStyle="rgba(6,4,4,.55)";ctx.fillRect(0,0,PATROL_W,PATROL_H);}
  plan.map.rooms.forEach((room,i)=>{const r=rects[i];
    if(sprites){ctx.save();ctx.translate(r.x-room.x*cell0,r.y-room.y*cell0);ctx.fillStyle=room.kind==="secret"?art.wall:art.floor;ctx.fillRect(room.x*cell0,room.y*cell0,cell0,cell0);ctx.restore();
      if((room.kind==="path"||room.kind==="sign")&&!room.wide){const pad=r.w*0.22;ctx.save();ctx.translate(r.x-room.x*cell0,r.y-room.y*cell0);ctx.fillStyle=art.wall;const X=room.x*cell0,Y=room.y*cell0;
        if(!r.up)ctx.fillRect(X,Y,r.w,pad);if(!r.down)ctx.fillRect(X,Y+r.h-pad,r.w,pad);if(!r.left)ctx.fillRect(X,Y,pad,r.h);if(!r.right)ctx.fillRect(X+r.w-pad,Y,pad,r.h);
        ctx.fillRect(X,Y,pad,pad);ctx.fillRect(X+r.w-pad,Y,pad,pad);ctx.fillRect(X,Y+r.h-pad,pad,pad);ctx.fillRect(X+r.w-pad,Y+r.h-pad,pad,pad);ctx.restore();}
      // 壁に面したふちの盛り土（中を作る画面と同じ）
      if(room.kind!=="secret"&&typeof drawWallFace==="function")drawWallFace(ctx,plan.kind,r.x,r.y,r.w,r,(room.kind==="path"||room.kind==="sign")&&!room.wide,null,room.dark);
      if(room.kind!=="secret"&&typeof drawEarthBank==="function")drawEarthBank(ctx,plan.kind,r.x,r.y,r.w,r,(room.kind==="path"||room.kind==="sign")&&!room.wide);
      const sp=room.kind!=="treasure"&&sprites[room.kind]&&artImage(sprites[room.kind]);if(sp)ctx.drawImage(sp,r.x,r.y,r.w,r.h);
      if(room.dark){ctx.fillStyle="rgba(8,10,20,.5)";ctx.fillRect(r.x,r.y,r.w,r.h);}
      return;}
    ctx.fillStyle=room.kind==="path"&&room.wide?"#8a7658":TILE[room.kind]||"#5e5040";ctx.fillRect(r.x,r.y,r.w,r.h);
    // 通路は細く見せる（ふちを岩の色で囲む。となりの床へは開ける）
    if(room.kind==="path"&&!room.wide){const pad=r.w*0.22;ctx.fillStyle="#2a221a";
      if(!r.up)ctx.fillRect(r.x,r.y,r.w,pad);if(!r.down)ctx.fillRect(r.x,r.y+r.h-pad,r.w,pad);if(!r.left)ctx.fillRect(r.x,r.y,pad,r.h);if(!r.right)ctx.fillRect(r.x+r.w-pad,r.y,pad,r.h);
      ctx.fillRect(r.x,r.y,pad,pad);ctx.fillRect(r.x+r.w-pad,r.y,pad,pad);ctx.fillRect(r.x,r.y+r.h-pad,pad,pad);ctx.fillRect(r.x+r.w-pad,r.y+r.h-pad,pad,pad);}
    if(room.kind==="trap"){ctx.fillStyle="#d9c7b4";for(let k=0;k<3;k++){const bx=r.x+r.w*(0.25+k*0.25),by=r.y+r.h*0.8;ctx.beginPath();ctx.moveTo(bx-r.w*0.08,by);ctx.lineTo(bx,by-r.h*0.35);ctx.lineTo(bx+r.w*0.08,by);ctx.fill();}}
    if(room.kind==="torch"){ctx.fillStyle="#6b4a22";ctx.fillRect(r.cx-r.w*0.04,r.cy-r.h*0.05,r.w*0.08,r.h*0.3);ctx.fillStyle="#ffcf6b";ctx.beginPath();ctx.arc(r.cx,r.cy-r.h*0.12,r.w*(0.12+Math.sin(t*12+i)*0.02),0,7);ctx.fill();}
    if(room.dark){ctx.fillStyle="rgba(8,10,20,.5)";ctx.fillRect(r.x,r.y,r.w,r.h);}
    const label={entrance:"入口",treasure:"宝",boss:"ボス",spring:"泉",secret:"隠",pit:"穴",key:"鍵",door:"扉",guard:"見",bench:"休",decor:"像",sign:"札"}[room.kind];if(label){ctx.fillStyle="#fff3d8";ctx.font=`bold ${Math.max(10,r.cell*0.24)}px sans-serif`;ctx.textAlign="center";ctx.fillText(label,r.cx,r.y+Math.max(11,r.cell*0.27));}});
  // 宝箱はいくつでも。持ち帰られたあとの箱は色がくすむ
  for(const room of plan.map.treasures||[]){const tr=rects[room],total=plan.adventurers.filter(a=>a.visits.some(v=>v.event==="loot"&&v.room===room)).length,looted=plan.adventurers.filter(a=>a.visits.some(v=>v.event==="loot"&&v.room===room&&v.leave<=t)).length;
  const box=typeof artImage==="function"&&artImage(looted&&looted>=total?"room_chest_open":"room_chest");if(box){ctx.drawImage(box,tr.x,tr.y,tr.w,tr.h);continue;}
  ctx.fillStyle=looted&&looted>=total?"#7a6a45":"#e4b33d";ctx.strokeStyle="#20382f";ctx.lineWidth=2;const cw=Math.min(24,tr.w*0.5),ch=cw*0.66;ctx.fillRect(tr.cx-cw/2,tr.cy,cw,ch);ctx.strokeRect(tr.cx-cw/2,tr.cy,cw,ch);}
  const size=Math.max(7,Math.min(16,rects[0].cell*0.26));
  // Who is fighting whom right now.
  const fighting=new Map();
  for(const a of plan.adventurers){const pos=patrolPosition(a,t,rects);if(pos&&!pos.moving&&["win","fall"].includes(pos.visit.event))fighting.set(pos.visit.opponent,{a,v:pos.visit});}
  // 魔物は持ち場（巣・見張り）から出てうろつき、戦う時刻には その場所へ歩いて行く（PatrolCore.monsterAt）
  plan.monsters.forEach((m,k)=>{if(m.fallAt!==null&&t>=m.fallAt)return;const f=fighting.get(m.id),spot=PatrolCore.monsterAt(m,t),a=rects[spot.a],b=rects[spot.b];const off=((k%3)-1)*a.w*0.2,offY=((Math.floor(k/3)%2)-0.5)*a.h*0.16;const slot=f?{x:a.cx+a.w*0.16,y:a.cy-a.h*0.05}:{x:a.cx+(b.cx-a.cx)*spot.p+off,y:a.cy+(b.cy-a.cy)*spot.p+offY};const shake=f?Math.sin(t*40)*2:0,hp=PatrolCore.unitHp(plan,m.id,t);drawMonster(ctx,m.key,slot.x+shake,slot.y,size,t,hp);if(f)drawSpark(ctx,slot.x,slot.y-size*0.4,t);});
  // 持ち場ごとの魔物の数の札
  for(const post of plan.posts||[]){const r=rects[post.room];if(!r)continue;const label=`×${post.count}`,fs=Math.max(9,Math.min(13,r.cell*0.3));ctx.font=`bold ${fs}px sans-serif`;const w=ctx.measureText(label).width+fs*0.6,h=fs*1.25,cx=r.x+r.w*0.85,cy=r.y+h*0.1;ctx.fillStyle="rgba(26,16,34,.88)";ctx.strokeStyle="#c9a85a";ctx.lineWidth=1.5;ctx.beginPath();ctx.roundRect(cx-w/2,cy-h/2,w,h,h/2);ctx.fill();ctx.stroke();ctx.fillStyle="#fff3d8";ctx.textAlign="center";ctx.textBaseline="middle";ctx.fillText(label,cx,cy+1);ctx.textBaseline="alphabetic";}
  for(const m of plan.monsters){if(m.fallAt===null||t<m.fallAt||t>m.fallAt+0.8)continue;const slot=rects[PatrolCore.monsterAt(m,m.fallAt).a];const p=(t-m.fallAt)/0.8;ctx.fillStyle=`rgba(255,255,255,${1-p})`;for(let i=0;i<6;i++){const a=i/6*Math.PI*2;ctx.beginPath();ctx.arc(slot.cx+Math.cos(a)*p*24,slot.cy+Math.sin(a)*p*24,3,0,7);ctx.fill();}}
  // ミミック：宝箱が口を開けておそいかかる
  {const f=fighting.get("mimic");if(f){const r=rects[f.v.room],x=r.cx+r.w*0.16+Math.sin(t*35)*2,y=r.cy,open=Math.abs(Math.sin(t*9))*size*0.5;ctx.fillStyle="#b5652e";ctx.strokeStyle="#20382f";ctx.lineWidth=2;ctx.fillRect(x-size,y,size*2,size);ctx.strokeRect(x-size,y,size*2,size);ctx.save();ctx.translate(x-size,y);ctx.rotate(-open/size*0.6);ctx.fillRect(0,-size*0.7,size*2,size*0.7);ctx.strokeRect(0,-size*0.7,size*2,size*0.7);ctx.restore();ctx.fillStyle="#fff";for(let k=0;k<4;k++){ctx.beginPath();ctx.moveTo(x-size+k*size/2+2,y);ctx.lineTo(x-size+k*size/2+size/4+2,y-size*0.25);ctx.lineTo(x-size+(k+1)*size/2,y);ctx.fill();}ctx.fillStyle="#e33";ctx.beginPath();ctx.arc(x-size*0.4,y-open-size*0.35,size*0.12,0,7);ctx.arc(x+size*0.4,y-open-size*0.35,size*0.12,0,7);ctx.fill();drawSpark(ctx,x,y-size*0.5,t);}}
  if(plan.boss){const r=rects[plan.boss.room],f=fighting.get("boss"),hp=PatrolCore.unitHp(plan,"boss",t);drawBoss(ctx,r.cx+(f?Math.sin(t*35)*2:0),r.cy+r.h*0.08,size*1.5,t,hp,plan.boss.race);ctx.fillStyle="#fff3d8";ctx.font="bold 11px sans-serif";ctx.textAlign="center";ctx.fillText(`Lv${plan.boss.level}`,r.cx,r.y+r.h-3);if(f)drawSpark(ctx,r.cx,r.cy-size,t);}
  plan.adventurers.forEach((a,i)=>{
    const pos=patrolPosition(a,t,rects);
    if(!pos){
      if(a.fate==="defeated"&&t>a.end&&t<a.end+2){const r=rects[a.visits[a.visits.length-1].room],p=(t-a.end)/2;ctx.fillStyle=`rgba(190,140,255,${1-p})`;ctx.shadowColor="#c9a0ff";ctx.shadowBlur=12;ctx.beginPath();ctx.arc(r.cx+((i%3)-1)*10,r.cy-p*40,6,0,7);ctx.fill();ctx.shadowBlur=0;}
      return;
    }
    let {x,y}=pos.p;
    const carrying=a.loot&&a.visits.some(v=>v.event==="loot"&&v.leave<=t);
    const inFight=!pos.moving&&["win","fall"].includes(pos.visit.event);
    if(pos.moving)y+=Math.abs(Math.sin(t*12+i))*-3;
    else if(inFight){const r=rects[pos.room];x=r.cx-r.w*0.16+(i%3-1)*size*0.5;y=r.cy+r.h*0.08+(i%2)*size;}
    else{const o=patrolSlot(rects[pos.room],i,plan.adventurers.length,0.32);x=o.x;y=o.y+size*0.6;}
    drawAdventurer(ctx,x+(inFight?Math.sin(t*38+i)*2:0),y,size,a,t,carrying);
    // 体力（実際に歩いた記録の値）とストレス
    const v=pos.visit||a.visits.filter(q=>q.leave<=t).pop()||a.visits[0],p=pos.moving?1:Math.min(1,(t-v.arrive)/Math.max(0.01,v.leave-v.arrive));
    drawHp(ctx,x,y-size*1.3,size*2,v.hpBefore+(v.hpAfter-v.hpBefore)*p);
    if(v.stress>0.6){ctx.fillStyle=v.stress>=1?"#e05a4a":"#e0a94a";ctx.font=`bold ${Math.round(size*0.9)}px sans-serif`;ctx.textAlign="center";ctx.fillText("💢",x+size*0.9,y-size*1.4);}
  });
}

function patrolStatus(s){
  const t=s.time,done=s.events.filter(e=>e.t<=t),count=k=>done.filter(e=>e.kind===k).reduce((n,e)=>n+(e.count||1),0),c=s.plan.counts;
  document.getElementById("patrolCounters").innerHTML=`<span>倒れた冒険者 <b>${count("defeated")}/${c.defeated}</b></span><span>帰った <b>${count("escaped")}/${c.escaped}</b></span><span>宝の持ち帰り <b>${count("loot")}/${c.looters}</b></span><span>やられた魔物 <b>${count("monster")}/${c.monstersFallen}</b></span>`;
  const log=document.getElementById("patrolLog"),recent=done.slice(-3).reverse().map(e=>`<li>${e.text}</li>`).join("");
  const fresh=done.length-Number(log.dataset.size||0);
  if(fresh>0&&fresh<=2&&!s.paused){const e=done[done.length-1],sound={defeated:"soul",monster:"pop",loot:"coin"}[e.kind];if(sound)playSound(sound);}
  if(log.dataset.size!==String(done.length)){log.innerHTML=recent||"<li>冒険者を待っています…</li>";log.dataset.size=String(done.length);}
  document.getElementById("patrolProgress").value=Math.min(1,t/s.plan.duration);
}

function patrolLoop(now){
  const s=patrolSession;if(!s)return;
  const dt=Math.min(0.1,(now-(s.last||now))/1000);s.last=now;
  if(!s.paused)s.time=Math.min(s.plan.duration,s.time+dt*s.speed);
  if(patrolMode==="iso"){if(s.follow)isoFollow(s,dt);drawPatrolIso(s.ctx,s);}
  else{s.ctx.setTransform(s.ratio,0,0,s.ratio,0,0);drawPatrol(s.ctx,s);}
  patrolStatus(s);
  if(s.time>=s.plan.duration&&!s.finished){s.finished=true;document.getElementById("patrolSummary").hidden=false;}
  s.frame=requestAnimationFrame(patrolLoop);
}

function closePatrol(){if(patrolSession)cancelAnimationFrame(patrolSession.frame);patrolSession=null;document.getElementById("patrolModal")?.setAttribute("hidden","");}

function openPatrol(title,input,note){
  let root=document.getElementById("patrolModal");
  if(!root){
    root=document.createElement("div");root.id="patrolModal";root.className="companyModal patrolModal";root.hidden=true;
    root.innerHTML='<section class="companyDialog patrolDialog" role="dialog" aria-modal="true" aria-labelledby="patrolTitle"><header><b id="patrolTitle"></b><button data-patrol="close" aria-label="閉じる">×</button></header><div class="patrolStage"><canvas id="patrolCanvas" width="720" height="420" role="img"></canvas><div class="patrolCamRow"><button class="patrolCam" data-patrol="zoomIn" aria-label="拡大" hidden>＋</button><button class="patrolCam" data-patrol="zoomOut" aria-label="縮小" hidden>−</button><button class="patrolCam" data-patrol="fit" hidden>全体</button><button class="patrolCam" data-patrol="follow" aria-pressed="false" hidden>冒険者を追う</button></div></div><progress id="patrolProgress" max="1" value="0" aria-label="再生位置"></progress><div class="patrolControls"><button data-patrol="pause">一時停止</button><button data-patrol="speed">速さ ×1</button><button data-patrol="restart">もう一度</button><button data-patrol="skip">結果まで進める</button><button data-patrol="view">斜めで見る</button></div><div id="patrolCounters" class="patrolCounters" aria-live="polite"></div><ol id="patrolLog" class="patrolLog" aria-live="polite"></ol><div id="patrolSummary" class="patrolSummary" hidden></div><p id="patrolNote" class="hint"></p></section>';
    document.body.appendChild(root);
    root.addEventListener("click",e=>{
      const action=e.target.closest("[data-patrol]")?.dataset.patrol,s=patrolSession;
      if(e.target===root||action==="close"){closePatrol();return;}
      if(!s||!action)return;
      if(action==="pause"){s.paused=!s.paused;e.target.textContent=s.paused?"再生":"一時停止";}
      if(action==="speed"){s.speed=s.speed===2?4:s.speed===4?1:2;e.target.textContent=`速さ ×${s.speed}`;}
      if(action==="restart"){s.time=0;s.finished=false;s.paused=false;root.querySelector('[data-patrol="pause"]').textContent="一時停止";document.getElementById("patrolSummary").hidden=true;}
      if(action==="skip")s.time=s.plan.duration;
      if(action==="view"){patrolMode=patrolMode==="iso"?"flat":"iso";if(patrolMode==="iso")s.cam=isoFit(s);isoSyncButtons();}
      if(action==="zoomIn"){isoZoom(s.cam,1.25);}
      if(action==="zoomOut"){isoZoom(s.cam,0.8);}
      if(action==="fit"){s.cam=isoFit(s,true);isoSyncButtons();}
      if(action==="follow"){s.follow=!s.follow;isoSyncButtons();}
    });
    document.addEventListener("keydown",e=>{if(e.key==="Escape"&&patrolSession)closePatrol();});
  }
  closePatrol();
  const plan=PatrolCore.plan(input),canvas=document.getElementById("patrolCanvas"),ratio=Math.min(3,(window.devicePixelRatio||1)*(typeof stageScale==="function"?stageScale():1));
  canvas.width=PATROL_W*ratio;canvas.height=PATROL_H*ratio;const ctx=canvas.getContext("2d");ctx.setTransform(ratio,0,0,ratio,0,0);
  const a=plan.actual,c=plan.counts;
  canvas.setAttribute("aria-label",`${title}。冒険者${c.adventurers}人のうち、満足${c.satisfied}人、ピンチ${c.pinch}人、ストレス${c.stressed}人、ものたりない${c.bored}人が帰り、${c.defeated}人が倒れた。`);
  document.getElementById("patrolTitle").textContent=title;
  document.getElementById("patrolNote").textContent=`${note} 画面は実際に歩いた冒険者から帰り方の割合を保って選んだ${c.adventurers}人です。実際の数字：来た人${a.visitors}人／倒した人${a.souls}人／帰った人${a.escaped}人／宝の持ち帰り${a.treasureTaken}個／魔物の消費${a.monsterLoss}匹。`;
  const counts={satisfied:a.satisfied||0,pinch:a.pinch||0,stressed:a.stressed||0,bored:a.bored||0,defeated:a.souls||0},m=DungeonSim.mood(counts);
  document.getElementById("patrolSummary").innerHTML=!a.visitors?"<b>冒険者は来ませんでした。</b><p>魔物・宝・ボス・街への道がそろっているか確かめよう。</p>":`<b>満足度 ${m.score}（${m.label}）</b>${outcomeBarHTML(counts)}<p>${m.cause==="defeated"?"倒しすぎ！ 生きて帰る人が少ないと、口コミが広がりません。":m.cause==="stressed"&&m.score<70?"ストレスで帰る人が多い。広い通路・たいまつ・入口を広げよう。":m.cause==="bored"&&m.score<70?"ものたりない人が多い。魔物部屋や見る所を足そう。":m.score>=70?"ちょうどいい！ ほどよく戦って、楽しんで帰りました。":"もう少し。帰り方のバランスを見てみよう。"}</p>`;
  root.querySelector('[data-patrol="pause"]').textContent="一時停止";root.querySelector('[data-patrol="speed"]').textContent="速さ ×1";
  document.getElementById("patrolSummary").hidden=true;document.getElementById("patrolLog").dataset.size="";
  root.hidden=false;
  patrolSession={plan,ctx,ratio,rects:patrolRoomRects(plan.map),grid:isoGridRects(plan.map),walls:isoWalls(plan.map),events:patrolEvents(plan),time:0,speed:1,paused:false,finished:false,last:0,follow:false};
  patrolSession.cam=isoFit(patrolSession);isoBindCanvas(canvas);isoSyncButtons();
  if(window.matchMedia?.("(prefers-reduced-motion: reduce)").matches)patrolSession.time=plan.duration;
  patrolSession.frame=requestAnimationFrame(patrolLoop);
}

function patrolInput(d,report,walk){
  const garrison={...(d.garrison||{})},current=Object.values(garrison).reduce((n,c)=>n+c,0);
  if(!current&&report.monsterLoss)garrison["slime:lv1"]=report.monsterLoss;
  const monsterTotal=Math.max(1,(current||0)+(report.forecast?0:report.monsterLoss||0));
  const boss=d.bossId?d.bossState:null;
  const area=CompanyCore.roomArea(d);
  return{rooms:CompanyCore.roomsOf(d),roomCols:area.cols,roomRows:area.rows,roomWidth:CompanyCore.GRID_W,lit:CompanyCore.roomComfort(d).lit,walk:walk||report.walk||[],garrison,monsterTotal,monsterLoss:report.monsterLoss||0,bossName:boss?.name,bossLevel:boss?.level,bossRace:boss?.race,kind:d.kind,
    actual:{visitors:report.visitors,souls:report.souls,escaped:report.escaped||0,treasureTaken:report.treasureTaken??report.treasureLoss??0,monsterLoss:report.monsterLoss||0,satisfied:report.satisfied||0,pinch:report.pinch||0,stressed:report.stressed||0,bored:report.bored||0}};
}

// ===== 斜めから見る（クオータービュー）試作 =====
// データは方眼紙のまま。方眼のマス (x, y) を等角投影で画面に置きかえるだけ（床は菱形、掘っていないマスのうち床にとなり合うマスは低い壁のブロック）。
// 床・壁・置いた物・冒険者・魔物は 奥から手前（x + y の小さい順）に描く。人物のドット絵は立てて置き、動く向きで 正面・背面・横をえらぶ。
// 冒険者の手前の壁は うすくして、うしろが見えるようにする。拡大・縮小（ボタン・ホイール・ピンチ）とドラッグで動かせる。「追う」で冒険者の多い所を追う
let patrolMode="flat"; // "flat"＝真上（いままで）・"iso"＝斜め（試作）。セーブには書かない
const ISO_TW=48,ISO_TH=24,ISO_WALL=0.65; // 菱形の幅・高さ（拡大1のとき）、壁の高さ（菱形の高さに対する割合。低めにして奥を見やすく）
function isoGridRects(map){return map.rooms.map(r=>({x:r.x,y:r.y,w:1,h:1,cx:r.x+0.5,cy:r.y+0.5,cell:1}));}
// 方眼の座標 → 画面の座標
function isoPoint(cam,gx,gy){return{x:cam.x+(gx-gy)*ISO_TW/2*cam.zoom,y:cam.y+(gx+gy)*ISO_TH/2*cam.zoom};}
function isoBounds(map){let a=1e9,b=-1e9,c=1e9,d=-1e9;for(const r of [...map.rooms,...isoWalls(map)])for(const [dx,dy] of [[0,0],[1,0],[0,1],[1,1]]){const sx=(r.x+dx-r.y-dy)*ISO_TW/2,sy=(r.x+dx+r.y+dy)*ISO_TH/2;a=Math.min(a,sx);b=Math.max(b,sx);c=Math.min(c,sy);d=Math.max(d,sy);}return{x0:a,x1:b,y0:c-ISO_TH*ISO_WALL*2,y1:d};}
// 全体が入る拡大。大きなダンジョンで人物が小さくなりすぎるときは、菱形の幅 ISO_NEAR_TILE で入口から始め、冒険者を追う（whole なら全体を見せる）
const ISO_MIN_TILE=36,ISO_NEAR_TILE=64;
function isoFit(s,whole=false){
  const b=isoBounds(s.plan.map),fit=Math.min((PATROL_W-20)/(b.x1-b.x0),(PATROL_H-20)/(b.y1-b.y0)),near=!whole&&fit*ISO_TW<ISO_MIN_TILE;
  const cam={zoom:Math.max(0.2,Math.min(2.4,near?ISO_NEAR_TILE/ISO_TW:fit)),x:0,y:0};s.follow=near;
  if(!near){cam.x=PATROL_W/2-(b.x0+b.x1)/2*cam.zoom;cam.y=PATROL_H/2-(b.y0+b.y1)/2*cam.zoom;}
  else{const e=s.plan.map.rooms.find(r=>r.kind==="entrance")||s.plan.map.rooms[0];isoCenter(cam,e.x+0.5,e.y+0.5);}
  return cam;
}
function isoCenter(cam,gx,gy){cam.x=PATROL_W/2-(gx-gy)*ISO_TW/2*cam.zoom;cam.y=PATROL_H/2-(gx+gy)*ISO_TH/2*cam.zoom;}
function isoZoom(cam,factor,px=PATROL_W/2,py=PATROL_H/2){const z=Math.max(0.2,Math.min(3,cam.zoom*factor)),k=z/cam.zoom;cam.x=px-(px-cam.x)*k;cam.y=py-(py-cam.y)*k;cam.zoom=z;}
// 動く向き（画面の上での動き）から、ドット絵の向きをえらぶ
function isoFacing(dx,dy){if(Math.abs(dx)<1e-6&&Math.abs(dy)<1e-6)return"down";if(Math.abs(dx)>Math.abs(dy)*2.2)return dx>0?"right":"left";return dy>0?"down":"up";}
// 壁のブロックを置くマス（掘っていないマスで、床と8方向でとなり合うもの）
function isoWalls(map){
  const dug=new Set(map.rooms.filter(r=>r.kind!=="secret").map(r=>`${r.x},${r.y}`)),walls=new Map();
  for(const r of map.rooms){if(r.kind==="secret")continue;for(let dy=-1;dy<=1;dy++)for(let dx=-1;dx<=1;dx++){const k=`${r.x+dx},${r.y+dy}`;if(!dug.has(k)&&!walls.has(k))walls.set(k,{x:r.x+dx,y:r.y+dy});}}
  return[...walls.values()];
}
function isoTileMatrix(ctx,cam,ratio){ctx.setTransform(ratio*ISO_TW/2*cam.zoom,ratio*ISO_TH/2*cam.zoom,-ratio*ISO_TW/2*cam.zoom,ratio*ISO_TH/2*cam.zoom,ratio*cam.x,ratio*cam.y);}
function isoDiamond(ctx,cam,gx,gy,lift=0){const p=[isoPoint(cam,gx,gy),isoPoint(cam,gx+1,gy),isoPoint(cam,gx+1,gy+1),isoPoint(cam,gx,gy+1)];ctx.beginPath();p.forEach((q,i)=>i?ctx.lineTo(q.x,q.y-lift):ctx.moveTo(q.x,q.y-lift));ctx.closePath();}
function drawPatrolIso(ctx,s){
  const {plan,time:t}=s,cam=s.cam,ratio=s.ratio,gr=s.grid,map=plan.map,z=cam.zoom,P=(gx,gy)=>isoPoint(cam,gx,gy);
  const C=WALL_FACE_ISO[plan.kind]||WALL_FACE_ISO.cave;
  ctx.setTransform(ratio,0,0,ratio,0,0);ctx.fillStyle="#0d0a12";ctx.fillRect(0,0,PATROL_W,PATROL_H);
  // 床：作り方の床の絵を、菱形にゆがめて しきつめる（絵がなければ色）
  const art=typeof roomArtSet==="function"?roomArtSet(ctx,plan.kind,0.5):{},sprites=typeof ROOM_SPRITES!=="undefined"?ROOM_SPRITES:{};
  isoTileMatrix(ctx,cam,ratio);
  const shown=map.rooms.filter(r=>{const q=isoPoint(cam,r.x+0.5,r.y+0.5),m=ISO_TW*z*1.5;return q.x>-m&&q.x<PATROL_W+m&&q.y>-m&&q.y<PATROL_H+m;});
  for(const r of shown){
    ctx.fillStyle=r.kind==="secret"?C.top:art.floor||(r.wide?"#8a7658":"#5e5040");ctx.fillRect(r.x,r.y,1.002,1.002);
    const sp=r.kind!=="treasure"&&r.kind!=="boss"&&sprites[r.kind]&&typeof artImage==="function"&&artImage(sprites[r.kind]);if(sp)ctx.drawImage(sp,r.x,r.y,1,1);
    if(r.dark){ctx.fillStyle="rgba(8,10,20,.5)";ctx.fillRect(r.x,r.y,1.002,1.002);}
  }
  ctx.strokeStyle="rgba(0,0,0,.18)";ctx.lineWidth=0.03;for(const r of shown)ctx.strokeRect(r.x,r.y,1,1);
  // 壁ぎわの床に落ちる影（壁に面した辺から、うすく3段）
  if(!s.wallSet)s.wallSet=new Set(s.walls.map(w=>`${w.x},${w.y}`));
  for(const r of shown){if(r.kind==="secret")continue;for(const[dx,dy]of[[-1,0],[0,-1],[1,0],[0,1]]){if(!s.wallSet.has(`${r.x+dx},${r.y+dy}`))continue;
    for(let k=0;k<3;k++){const t0=k*0.09,a=[.32,.18,.08][k];ctx.fillStyle=`rgba(6,4,10,${a})`;
      if(dx===-1)ctx.fillRect(r.x+t0,r.y,0.09,1);else if(dx===1)ctx.fillRect(r.x+1-t0-0.09,r.y,0.09,1);else if(dy===-1)ctx.fillRect(r.x,r.y+t0,1,0.09);else ctx.fillRect(r.x,r.y+1-t0-0.09,1,0.09);}}}
  ctx.setTransform(ratio,0,0,ratio,0,0);
  // 人物の位置（方眼の座標）。ここから奥→手前の順をきめる
  const items=[],H=ISO_TH*ISO_WALL*z,size=Math.max(6,Math.min(34,ISO_TW*z*0.2)),fighting=new Map(),units=[];
  for(const a of plan.adventurers){const pos=patrolPosition(a,t,gr);if(pos&&!pos.moving&&["win","fall"].includes(pos.visit.event))fighting.set(pos.visit.opponent,{a,v:pos.visit});}
  plan.adventurers.forEach((a,i)=>{
    const pos=patrolPosition(a,t,gr);
    if(!pos){if(a.fate==="defeated"&&t>a.end&&t<a.end+2){const r=gr[a.visits[a.visits.length-1].room];items.push({d:r.cx+r.cy,draw:()=>{const q=P(r.cx,r.cy),p=(t-a.end)/2;ctx.fillStyle=`rgba(190,140,255,${1-p})`;ctx.shadowColor="#c9a0ff";ctx.shadowBlur=12;ctx.beginPath();ctx.arc(q.x+((i%3)-1)*size,q.y-size-p*60*z,Math.max(3,size*0.45),0,7);ctx.fill();ctx.shadowBlur=0;}});}return;}
    let gx=pos.p.x,gy=pos.p.y;const inFight=!pos.moving&&["win","fall"].includes(pos.visit.event);
    if(inFight){gx-=0.18;gy+=0.12+(i%3-1)*0.12;}else if(!pos.moving){const o=patrolSlot(gr[pos.room],i,plan.adventurers.length,0.26);gx=o.x;gy=o.y;}
    const ahead=patrolPosition(a,t+0.08,gr),q0=P(gx,gy),q1=ahead?P(ahead.p.x,ahead.p.y):q0,dir=pos.moving?isoFacing(q1.x-P(pos.p.x,pos.p.y).x,q1.y-P(pos.p.x,pos.p.y).y):inFight?"right":"down";
    units.push({gx,gy});
    const carrying=a.loot&&a.visits.some(v=>v.event==="loot"&&v.leave<=t),v=pos.visit||a.visits.filter(q=>q.leave<=t).pop()||a.visits[0],p=pos.moving?1:Math.min(1,(t-v.arrive)/Math.max(0.01,v.leave-v.arrive));
    items.push({d:gx+gy,draw:()=>{const q=P(gx,gy),hop=pos.moving?-Math.abs(Math.sin(t*12+i))*3*z:0,x=q.x+(inFight?Math.sin(t*38+i)*2:0),y=q.y+hop;
      if(!patrolSprite(ctx,PATROL_ADV_ART[a.type],x,y,size*3.6,dir))drawAdventurer(ctx,x,y-size*0.8,size,a,t,false);
      if(carrying){ctx.fillStyle="#e4b33d";ctx.strokeStyle="#20382f";ctx.lineWidth=1;ctx.beginPath();ctx.arc(x-size*0.8,y-size*0.6,size*0.32,0,7);ctx.fill();ctx.stroke();}
      drawHp(ctx,x,y-size*3.7,size*2.2,v.hpBefore+(v.hpAfter-v.hpBefore)*p,Math.max(3,size*0.3));
      if(v.stress>0.6){ctx.font=`bold ${Math.round(size*0.9)}px sans-serif`;ctx.textAlign="center";ctx.fillText("💢",x+size*1.1,y-size*3.3);}}});
  });
  plan.monsters.forEach((m,k)=>{
    if(m.fallAt!==null&&t>=m.fallAt){if(t<m.fallAt+0.8){const r=gr[PatrolCore.monsterAt(m,m.fallAt).a];items.push({d:r.cx+r.cy,draw:()=>{const q=P(r.cx,r.cy),p=(t-m.fallAt)/0.8;ctx.fillStyle=`rgba(255,255,255,${1-p})`;for(let i=0;i<6;i++){const a=i/6*Math.PI*2;ctx.beginPath();ctx.arc(q.x+Math.cos(a)*p*24*z,q.y-size+Math.sin(a)*p*12*z,3,0,7);ctx.fill();}}});}return;}
    const f=fighting.get(m.id),spot=PatrolCore.monsterAt(m,t),a=gr[spot.a],b=gr[spot.b],off=((k%3)-1)*0.2,offY=((Math.floor(k/3)%2)-0.5)*0.16;
    const gx=f?a.cx+0.16:a.cx+(b.cx-a.cx)*spot.p+off,gy=f?a.cy-0.05:a.cy+(b.cy-a.cy)*spot.p+offY,q0=P(a.cx,a.cy),q1=P(b.cx,b.cy),dir=f?"left":spot.p>0&&spot.a!==spot.b?isoFacing(q1.x-q0.x,q1.y-q0.y):"down";
    items.push({d:gx+gy,draw:()=>{const q=P(gx,gy),hp=PatrolCore.unitHp(plan,m.id,t),id=m.key.split(":lv")[0],x=q.x+(f?Math.sin(t*40)*2:0),y=q.y+Math.sin(t*4+k)*size*0.08;
      if(!patrolSprite(ctx,PATROL_COLORS[id]?`unit_${id}`:"",x,y,size*3.6,dir))drawMonster(ctx,m.key,x,y-size*0.5,size,t);
      drawHp(ctx,x,y-size*3,size*2,hp,Math.max(3,size*0.3));if(f)drawSpark(ctx,x,y-size*1.2,t);}});
  });
  if(plan.boss){const r=gr[plan.boss.room],f=fighting.get("boss");units.push({gx:r.cx,gy:r.cy});items.push({d:r.cx+r.cy+0.01,draw:()=>{const q=P(r.cx,r.cy),hp=PatrolCore.unitHp(plan,"boss",t),x=q.x+(f?Math.sin(t*35)*2:0),y=q.y+Math.sin(t*2)*2;
    if(!patrolSprite(ctx,PATROL_BOSS_ART[plan.boss.race],x,y,size*4.8,f?"left":"down"))drawBoss(ctx,x,y-size*1.2,size*1.5,t,undefined,plan.boss.race);
    drawHp(ctx,x,y-size*4.7,size*2.8,hp,Math.max(3,size*0.32));ctx.fillStyle="#fff3d8";ctx.font=`bold ${Math.max(10,size*0.8)}px sans-serif`;ctx.textAlign="center";ctx.fillText(`ボス Lv${plan.boss.level}`,x,y+size*0.9);if(f)drawSpark(ctx,x,y-size*2,t);}});}
  // 宝箱（立てて置く）とミミック
  for(const room of map.treasures||[]){const r=gr[room],total=plan.adventurers.filter(a=>a.visits.some(v=>v.event==="loot"&&v.room===room)).length,looted=plan.adventurers.filter(a=>a.visits.some(v=>v.event==="loot"&&v.room===room&&v.leave<=t)).length,open=looted&&looted>=total;
    items.push({d:r.cx+r.cy-0.02,draw:()=>{const q=P(r.cx+0.15,r.cy-0.15),box=typeof artImage==="function"&&artImage(open?"room_chest_open":"room_chest"),w=ISO_TW*z*0.62;
      const mimic=fighting.get("mimic");if(mimic&&mimic.v.room===room){const sh=Math.sin(t*35)*2;ctx.fillStyle="#b5652e";ctx.fillRect(q.x-w/2+sh,q.y-w*0.6,w,w*0.6);ctx.fillStyle="#e33";ctx.beginPath();ctx.arc(q.x-w*0.18+sh,q.y-w*0.45,w*0.07,0,7);ctx.arc(q.x+w*0.18+sh,q.y-w*0.45,w*0.07,0,7);ctx.fill();drawSpark(ctx,q.x,q.y-w*0.7,t);return;}
      if(box)ctx.drawImage(box,q.x-w/2,q.y-w*0.85,w,w);else{ctx.fillStyle=open?"#7a6a45":"#e4b33d";ctx.strokeStyle="#20382f";ctx.lineWidth=2;ctx.fillRect(q.x-w/3,q.y-w*0.4,w*0.66,w*0.4);ctx.strokeRect(q.x-w/3,q.y-w*0.4,w*0.66,w*0.4);}}});}
  // 壁のブロック：作り方の壁の絵を、上の面（菱形）と左右の面（平行四辺形）にゆがめて貼る。
  // となりも壁の面は描かず（継ぎ目を消す）、絵の位置は方眼の座標にそろえて つなげる。
  // 冒険者やボスより手前（x + y が大きい）で、ななめ前の近くにある壁は うすくする
  const isWall=(x,y)=>s.wallSet.has(`${x},${y}`),wallArt=art.wall||C.top;
  // 画面の外の壁は描かない（拡大して大きなダンジョンを見るとき軽くする）
  const off=(gx,gy)=>{const q=P(gx,gy),m=ISO_TW*z*1.5;return q.x<-m||q.x>PATROL_W+m||q.y<-m||q.y>PATROL_H+m+H;};
  for(const w of s.walls){if(off(w.x+0.5,w.y+0.5))continue;const d=w.x+w.y+1;let see=1;for(const u of units){const ahead=w.x+0.5+w.y+0.5-(u.gx+u.gy),side=Math.abs((w.x+0.5-w.y-0.5)-(u.gx-u.gy));if(ahead>0&&ahead<=3.2&&side<=1.6){see=0.3;break;}}
    const openL=!isWall(w.x,w.y+1),openR=!isWall(w.x+1,w.y);
    items.push({d,wall:true,draw:()=>{ctx.globalAlpha=see;
      const face=(o,bx,by,u0,shade)=>{ctx.setTransform(ratio*bx,ratio*by,0,-ratio*H,ratio*o.x,ratio*o.y);
        ctx.fillStyle=wallArt;ctx.fillRect(u0,0,1.002,1.002);
        ctx.fillStyle=`rgba(10,6,14,${shade})`;ctx.fillRect(u0,0,1.002,1.002);
        ctx.fillStyle="rgba(10,6,14,.35)";ctx.fillRect(u0,0,1.002,0.22);       // 足もとは暗く
        ctx.fillStyle="rgba(255,236,200,.07)";ctx.fillRect(u0,0.78,1.002,0.22);};// 上のほうは少し明るく
      // 左の面：方眼の x の向きに沿う（原点は P(0, y+1)）。右の面：方眼の −y の向き（原点は P(x+1, 0)）
      if(openL)face(P(0,w.y+1),ISO_TW/2*z,ISO_TH/2*z,w.x,0.44);
      if(openR)face(P(w.x+1,0),ISO_TW/2*z,-ISO_TH/2*z,-(w.y+1),0.64);
      // 上の面：床と同じゆがめ方で、H だけ持ち上げる
      const lift=-H*ratio;ctx.setTransform(ratio*ISO_TW/2*z,ratio*ISO_TH/2*z,-ratio*ISO_TW/2*z,ratio*ISO_TH/2*z,ratio*cam.x,ratio*cam.y+lift);
      ctx.fillStyle=wallArt;ctx.fillRect(w.x,w.y,1.002,1.002);ctx.fillStyle="rgba(255,236,200,.08)";ctx.fillRect(w.x,w.y,1.002,1.002);
      // ふち：床に面した辺だけ。手前の辺は光が当たって明るく、奥の辺は暗く
      ctx.lineWidth=0.05;ctx.lineCap="round";
      const edge=(x0,y0,x1,y1,col)=>{ctx.strokeStyle=col;ctx.beginPath();ctx.moveTo(x0,y0);ctx.lineTo(x1,y1);ctx.stroke();};
      if(openL)edge(w.x,w.y+1,w.x+1,w.y+1,C.rim);
      if(openR)edge(w.x+1,w.y,w.x+1,w.y+1,C.rim);
      if(!isWall(w.x-1,w.y))edge(w.x,w.y,w.x,w.y+1,C.line);
      if(!isWall(w.x,w.y-1))edge(w.x,w.y,w.x+1,w.y,C.line);
      ctx.setTransform(ratio,0,0,ratio,0,0);ctx.globalAlpha=1;}});}
  items.sort((a,b)=>a.d-b.d||(a.wall?-1:0)-(b.wall?-1:0));
  for(const it of items)it.draw();
  // 文字（入口・持ち場の魔物の数）はいちばん上に
  ctx.textAlign="center";
  for(const r of map.rooms){if(r.kind!=="entrance")continue;const q=P(r.x+0.5,r.y+0.5);ctx.font=`bold ${Math.max(10,size*0.8)}px sans-serif`;ctx.fillStyle="#fff3d8";ctx.strokeStyle="#140c1c";ctx.lineWidth=3;ctx.strokeText("入口",q.x,q.y+size*0.5);ctx.fillText("入口",q.x,q.y+size*0.5);}
  for(const post of plan.posts||[]){const r=gr[post.room];if(!r)continue;const q=P(r.cx,r.cy),label=`×${post.count}`,fs=Math.max(9,Math.min(14,size*0.7));ctx.font=`bold ${fs}px sans-serif`;const w=ctx.measureText(label).width+fs*0.6,h=fs*1.25,cx=q.x+ISO_TW*z*0.3,cy=q.y+h*0.2;ctx.fillStyle="rgba(26,16,34,.88)";ctx.strokeStyle="#c9a85a";ctx.lineWidth=1.5;ctx.beginPath();ctx.roundRect(cx-w/2,cy-h/2,w,h,h/2);ctx.fill();ctx.stroke();ctx.fillStyle="#fff3d8";ctx.textBaseline="middle";ctx.fillText(label,cx,cy+1);ctx.textBaseline="alphabetic";}
}
// 壁の絵がないときの色と、上の面のふちの色（rim＝手前の明るいふち、line＝奥の暗いふち）
const WALL_FACE_ISO={cave:{top:"#6e5638",rim:"rgba(222,190,140,.55)",line:"rgba(20,12,6,.7)"},ruin:{top:"#6a6256",rim:"rgba(214,206,186,.5)",line:"rgba(18,14,10,.7)"},tower:{top:"#5a5268",rim:"rgba(200,190,224,.5)",line:"rgba(12,8,18,.7)"}};
// 「追う」：動いている冒険者のまん中へ、カメラを少しずつ寄せる
function isoFollow(s,dt){
  const pts=s.plan.adventurers.map(a=>patrolPosition(a,s.time,s.grid)).filter(Boolean);if(!pts.length)return;
  const gx=pts.reduce((n,p)=>n+p.p.x,0)/pts.length,gy=pts.reduce((n,p)=>n+p.p.y,0)/pts.length,goal={...s.cam};isoCenter(goal,gx,gy);
  const k=Math.min(1,dt*2.5);s.cam.x+=(goal.x-s.cam.x)*k;s.cam.y+=(goal.y-s.cam.y)*k;
}
// ドラッグ・ホイール・ピンチ（スマホのタッチもふくむ）。canvas の見た目の大きさと PATROL_W のちがいは割って直す
function isoBindCanvas(canvas){
  if(canvas.dataset.isoBound)return;canvas.dataset.isoBound="1";
  const touches=new Map();let pinch=0;
  const local=e=>{const b=canvas.getBoundingClientRect();return{x:(e.clientX-b.left)*PATROL_W/b.width,y:(e.clientY-b.top)*PATROL_H/b.height};};
  canvas.addEventListener("pointerdown",e=>{const s=patrolSession;if(!s||patrolMode!=="iso")return;try{canvas.setPointerCapture(e.pointerId);}catch{}touches.set(e.pointerId,local(e));s.follow=false;isoSyncButtons();if(touches.size===2){const [a,b]=[...touches.values()];pinch=Math.hypot(a.x-b.x,a.y-b.y);}});
  canvas.addEventListener("pointermove",e=>{const s=patrolSession;if(!s||patrolMode!=="iso"||!touches.has(e.pointerId))return;const p=local(e),old=touches.get(e.pointerId);touches.set(e.pointerId,p);
    if(touches.size===1){s.cam.x+=p.x-old.x;s.cam.y+=p.y-old.y;}
    else if(touches.size===2){const [a,b]=[...touches.values()],dist=Math.hypot(a.x-b.x,a.y-b.y);if(pinch>0)isoZoom(s.cam,dist/pinch,(a.x+b.x)/2,(a.y+b.y)/2);pinch=dist;}
    e.preventDefault();});
  const up=e=>{touches.delete(e.pointerId);pinch=0;};canvas.addEventListener("pointerup",up);canvas.addEventListener("pointercancel",up);
  canvas.addEventListener("wheel",e=>{const s=patrolSession;if(!s||patrolMode!=="iso")return;e.preventDefault();const p=local(e);isoZoom(s.cam,e.deltaY<0?1.15:1/1.15,p.x,p.y);},{passive:false});
}
function isoSyncButtons(){
  const root=document.getElementById("patrolModal");if(!root)return;const iso=patrolMode==="iso";
  root.classList.toggle("patrolIso",iso);
  const v=root.querySelector('[data-patrol="view"]');if(v)setPatrolLabel(v,iso?"真上で見る":"斜めで見る");
  root.querySelectorAll(".patrolCam").forEach(b=>b.hidden=!iso);
  const f=root.querySelector('[data-patrol="follow"]');if(f){f.setAttribute("aria-pressed",String(Boolean(patrolSession?.follow)));setPatrolLabel(f,patrolSession?.follow?"追うのをやめる":"冒険者を追う");}
}
function setPatrolLabel(b,text){b.textContent=text;}
