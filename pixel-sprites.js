(function(root,factory){const api=factory();if(typeof module!=="undefined"&&module.exports)module.exports=api;root.PixelSprites=api;})(globalThis,function(){
  "use strict";
  // ファミコン風のちびキャラ（32×32ドット）。絵のファイルは使わず、ドットの方眼に形を置いて作る（DOMなし）。
  //   冒険者（宝さがし・腕だめし・探検ずき）と人の形の魔物・ボスは 下・上・横（左は横を左右反転）の3方向×歩く2コマ。
  //   スライム・コウモリ・ヘビなどは向きのない2コマ。最後に finish が光とかげ・ふちどりを自動でつける。
  // 1枚 = {w:32,h:32,px:[色の文字列 or null]}。描くのは draw（ブラウザーだけ。ドットがぼけないように拡大する）。
  const S=32,OUT="#1a1220",EYE="#1a1220",WHITE="#f8f8f0";
  const blank=()=>({w:S,h:S,px:new Array(S*S).fill(null)});
  const set=(b,x,y,c)=>{x=Math.round(x);y=Math.round(y);if(x>=0&&y>=0&&x<S&&y<S)b.px[y*S+x]=c;};
  const rect=(b,x,y,w,h,c)=>{for(let j=0;j<h;j++)for(let i=0;i<w;i++)set(b,x+i,y+j,c);};
  const oval=(b,cx,cy,rx,ry,c,clip=S)=>{for(let y=0;y<S&&y<=clip;y++)for(let x=0;x<S;x++){const dx=(x+0.5-cx)/rx,dy=(y+0.5-cy)/ry;if(dx*dx+dy*dy<=1)set(b,x,y,c);}};
  const tri=(b,ax,ay,bx,by,cx,cy,c)=>{const s=(px,py,qx,qy,rx,ry)=>(px-rx)*(qy-ry)-(qx-rx)*(py-ry);for(let y=0;y<S;y++)for(let x=0;x<S;x++){const px=x+0.5,py=y+0.5,d1=s(px,py,ax,ay,bx,by),d2=s(px,py,bx,by,cx,cy),d3=s(px,py,cx,cy,ax,ay);if(!((d1<0||d2<0||d3<0)&&(d1>0||d2>0||d3>0)))set(b,x,y,c);}};
  const shade=(hex,k)=>{const n=parseInt(hex.slice(1),16),f=v=>Math.max(0,Math.min(255,Math.round(v*k)));return"#"+[(n>>16)&255,(n>>8)&255,n&255].map(f).map(v=>v.toString(16).padStart(2,"0")).join("");};
  const mix=(hex,to,k)=>{const a=parseInt(hex.slice(1),16),b=parseInt(to.slice(1),16),f=(sh)=>Math.round(((a>>sh)&255)*(1-k)+((b>>sh)&255)*k);return"#"+[16,8,0].map(f).map(v=>v.toString(16).padStart(2,"0")).join("");};
  // 仕上げ（左上から光が当たる）：
  //   色のまとまりごとに、左上のふちを明るく・右下のふちを暗く、その内がわにもう1段うすいかげ（丸みが出る）。
  //   ふちどりは、左上がわはとなりの色を暗くした色（やわらかい）、右下がわは黒に近い色（しまって見える）
  function finish(b){
    const p=b.px,at=(x,y)=>x>=0&&y>=0&&x<S&&y<S?p[y*S+x]:null,next=p.slice();
    // 目・ほお・小さなかざり（少ないドットの色）のまわりにはかげをつけない（顔がよごれて見えないように）
    const count=new Map();for(const c of p)if(c)count.set(c,(count.get(c)||0)+1);
    const tiny=(c)=>c===EYE||c===WHITE||(count.get(c)||0)<8;
    for(let y=0;y<S;y++)for(let x=0;x<S;x++){
      const c=p[y*S+x];if(!c||tiny(c))continue;
      const same=(dx,dy)=>{const n=at(x+dx,y+dy);return n===c||(n&&tiny(n));},empty=(dx,dy)=>!at(x+dx,y+dy);
      if(!same(1,0)||!same(0,1))next[y*S+x]=mix(shade(c,0.7),"#2a1838",0.18);       // 右下のふち：暗く、少し紫がかったかげ
      else if(!same(-1,0)||!same(0,-1))next[y*S+x]=mix(c,"#fff6dc",0.24);            // 左上のふち：明るく
      else if(empty(2,0)||empty(0,2))next[y*S+x]=shade(c,0.87);                       // 外がわのふちの内がわに、もう1段（丸み）
    }
    const out=next.slice();
    for(let y=0;y<S;y++)for(let x=0;x<S;x++){
      if(next[y*S+x])continue;
      const right=at(x+1,y),down=at(x,y+1),left=at(x-1,y),up=at(x,y-1);
      if(!(right||down||left||up))continue;
      // 形の右下がわ（左か上に色がある）は濃いふち。左上がわは、となりの色を暗くした色
      out[y*S+x]=left||up?OUT:mix(shade(right||down,0.42),OUT,0.35);
    }
    b.px=out;return b;
  }

  // 人の形（冒険者・ゾンビ・ガイコツ・ゴブリン・鬼）。o の色と、前・後ろに足す物（behind / front）で作り分ける
  function person(o,dir,f){
    const b=blank(),side=dir==="side",up=dir==="up";
    if(o.behind)o.behind(b,dir,f);
    // 足（2コマで交互に上げる。横向きは開く・そろう）
    const leg=(x,top,len)=>{rect(b,x,top,3,len,o.pants);rect(b,x,top+len,3,2,o.boots);};
    if(side){if(f===0){leg(12,25,3);leg(18,25,3);}else{leg(14,25,3);leg(16,25,2);}}
    else{leg(12,25,f===0?2:3);leg(17,25,f===0?3:2);}
    // 体と腕
    if(side){rect(b,12,19,8,7,o.tunic);if(o.belt)rect(b,12,23,8,1,o.belt);}
    else{rect(b,11,19,10,7,o.tunic);if(o.belt)rect(b,11,23,10,1,o.belt);if(o.collar&&!up)rect(b,14,19,4,1,o.collar);}
    if(side){const ax=f===0?17:15;rect(b,ax,20,3,4,o.sleeve||o.tunic);rect(b,ax+(f===0?1:0),24,2,2,o.hand||o.skin);}
    else{const l=f===0?4:5,r=f===0?5:4;rect(b,9,20,2,l,o.sleeve||o.tunic);rect(b,9,20+l,2,1,o.hand||o.skin);rect(b,21,20,2,r,o.sleeve||o.tunic);rect(b,21,20+r,2,1,o.hand||o.skin);}
    // 頭（ちびキャラなので大きく）
    const hx=16,hy=11;
    oval(b,hx,hy,8.5,8,o.hair||o.skin);
    if(!up){
      if(side){oval(b,hx+2.5,hy+2,6,5.5,o.skin);rect(b,hx+7,hy+1,2,2,o.skin);}
      else oval(b,hx,hy+2,7,5.5,o.skin);
    }
    if(o.head)o.head(b,dir,f);
    if(!up&&!o.noEyes){
      const ec=o.eye||EYE;
      if(side){rect(b,hx+4,hy+1,2,3,ec);if(!o.eye)set(b,hx+4,hy+1,WHITE);}
      else{rect(b,hx-4,hy+1,2,3,ec);rect(b,hx+2,hy+1,2,3,ec);if(!o.eye){set(b,hx-4,hy+1,WHITE);set(b,hx+2,hy+1,WHITE);}if(o.blush){set(b,hx-6,hy+4,o.blush);set(b,hx+5,hy+4,o.blush);}}
    }
    if(o.face&&!up)o.face(b,dir,f);
    if(o.front)o.front(b,dir,f);
    return finish(b);
  }

  // ── 冒険者 ──
  const ADV={
    // 腕だめし：かぶと・赤い服・剣と盾
    warrior:{skin:"#f0b888",hair:"#a8b0c0",tunic:"#c03838",belt:"#704020",pants:"#604030",boots:"#40281c",collar:"#e0b030",blush:"#e88878",
      head:(b,dir)=>{rect(b,8,8,17,1,"#7880a0");if(dir!=="side"){rect(b,15,1,2,3,"#d84040");}else rect(b,11,1,3,3,"#d84040");},
      behind:(b,dir)=>{if(dir==="up"){rect(b,9,18,14,8,"#3858b8");set(b,16,21,"#e0b030");set(b,16,22,"#e0b030");}},
      front:(b,dir,f)=>{
        if(dir==="down"){rect(b,4,19,6,7,"#3858b8");rect(b,6,21,2,2,"#e0b030");rect(b,24,11,2,11,"#e0e8f0");rect(b,22,21,6,1,"#e0b030");rect(b,24,22,2,2,"#704020");}
        else if(dir==="side"){const y=f===0?8:9;rect(b,21,y,2,12,"#e0e8f0");rect(b,19,y+11,6,1,"#e0b030");rect(b,21,y+12,2,2,"#704020");}
        else{rect(b,23,12,2,10,"#e0e8f0");rect(b,21,21,6,1,"#e0b030");}
      }},
    // 宝さがし：みどりのバンダナ・茶色のベスト・大きな袋
    treasure:{skin:"#f0b888",hair:"#6a4020",tunic:"#8a5a30",collar:"#e8d8b0",sleeve:"#e8d8b0",pants:"#505878",boots:"#40281c",blush:"#e88878",
      head:(b,dir)=>{rect(b,8,4,17,4,"#38a048");if(dir==="down"){rect(b,9,4,15,1,"#58c068");}if(dir==="side"){rect(b,5,7,4,2,"#38a048");rect(b,4,9,3,2,"#38a048");}if(dir==="up"){rect(b,13,8,6,2,"#38a048");rect(b,14,10,2,3,"#38a048");}},
      behind:(b,dir)=>{if(dir==="down")oval(b,24,16,5,5,"#d8c090");if(dir==="side")oval(b,9,18,5,6,"#d8c090");},
      front:(b,dir)=>{if(dir==="up"){oval(b,16,21,8,7,"#d8c090");rect(b,14,14,4,2,"#a08850");set(b,16,22,"#e0b030");set(b,17,22,"#e0b030");}if(dir==="down"){set(b,24,13,"#a08850");set(b,25,13,"#a08850");}}},
    // 探検ずき：つばの広いぼうし・青緑の服・せなかのリュック・ランタン
    explorer:{skin:"#f0b888",hair:"#c08038",tunic:"#3890a0",belt:"#704020",pants:"#b09860",boots:"#503020",blush:"#e88878",
      behind:(b,dir)=>{if(dir==="down"){rect(b,7,18,3,6,"#8a5a30");rect(b,22,18,3,6,"#8a5a30");}if(dir==="side")rect(b,7,17,6,8,"#8a5a30");},
      head:(b,dir)=>{oval(b,16,6,12.5,2.6,"#8a6030");oval(b,16,4,7,3.5,"#8a6030");rect(b,9,5,15,1,"#c04030");if(dir==="side")rect(b,4,6,4,1,"#8a6030");},
      front:(b,dir,f)=>{if(dir==="up"){rect(b,10,17,12,9,"#8a5a30");rect(b,11,18,10,1,"#a87040");rect(b,15,20,2,2,"#e0b030");}
        if(dir==="side"){const y=f===0?24:25;rect(b,20,y,1,2,"#40281c");rect(b,19,y+2,3,3,"#f8d848");set(b,20,y+3,WHITE);}
        if(dir==="down"){rect(b,22,25,1,1,"#40281c");rect(b,21,26,3,3,"#f8d848");set(b,22,27,WHITE);}}},
  };

  // ── 魔物（向きのない2コマ） ──
  function slime(f,color,light,crown){
    const b=blank(),cy=f===0?24:25.5,rx=f===0?11:12.5,ry=f===0?10:8.5;
    oval(b,16,cy,rx,ry,color,29);oval(b,11.5,cy-ry*0.45,2.6,2,light,29);set(b,10,Math.round(cy-ry*0.55),WHITE);
    const ey=Math.round(cy-2);rect(b,12,ey,2,3,EYE);rect(b,18,ey,2,3,EYE);set(b,12,ey,WHITE);set(b,18,ey,WHITE);
    rect(b,14,ey+4,4,1,shade(color,0.5));
    if(crown){const top=Math.round(cy-ry)-5;rect(b,11,top+3,10,3,"#e0b030");tri(b,11,top+3,13,top-1,14,top+3,"#e0b030");tri(b,14.5,top+3,16,top-2,17.5,top+3,"#e0b030");tri(b,18,top+3,19,top-1,21,top+3,"#e0b030");set(b,16,top+4,"#d84040");}
    return finish(b);
  }
  function bat(f){
    const b=blank(),c="#7048a0",wing="#583888";
    if(f===0){tri(b,13,14,1,4,5,19,wing);tri(b,19,14,31,4,27,19,wing);}else{tri(b,13,16,1,24,7,13,wing);tri(b,19,16,31,24,25,13,wing);}
    oval(b,16,16,5,5,c);tri(b,11,13,12,7,15,12,c);tri(b,21,13,20,7,17,12,c);
    rect(b,13,15,2,2,"#f04848");rect(b,17,15,2,2,"#f04848");set(b,14,19,WHITE);set(b,17,19,WHITE);
    return finish(b);
  }
  function snake(f){
    const b=blank(),c="#60a038",belly="#d8d070",hy=f===0?11:12;
    oval(b,16,27,10,3.5,c);oval(b,15,23.5,7.5,3,c);rect(b,17,hy+2,4,10,c);rect(b,18,hy+4,2,8,belly);
    oval(b,19.5,hy,5.5,4,c);rect(b,20,hy-1,2,2,"#f8d848");set(b,21,hy-1,EYE);
    if(f===1){rect(b,25,hy+1,3,1,"#e03838");set(b,28,hy,"#e03838");set(b,28,hy+2,"#e03838");}
    for(let x=9;x<24;x+=4)set(b,x,27,shade(c,0.6));
    return finish(b);
  }
  // 大ネズミ：灰色の丸い体・大きな耳・長いしっぽ
  function rat(f){
    const b=blank(),c="#8a8078",ear="#e0a0a0",cy=f===0?22:23;
    for(let i=0;i<8;i++)set(b,25+Math.round(i*0.6),cy+3-Math.round(Math.sin(i*0.8+f)*2),"#d09090");
    oval(b,15,cy,9,6.5,c);oval(b,8,cy-2,5.5,4.5,c);oval(b,7,cy-7,2.8,2.8,c);oval(b,7,cy-7,1.6,1.6,ear);oval(b,12,cy-7,2.8,2.8,c);oval(b,12,cy-7,1.6,1.6,ear);
    rect(b,7,cy-3,2,2,EYE);set(b,7,cy-3,WHITE);set(b,3,cy-1,"#e07080");
    rect(b,9,cy+5,2,2,"#c09080");rect(b,18,cy+5,2,2,"#c09080");if(f===1){rect(b,12,cy+5,2,2,"#c09080");}
    return finish(b);
  }
  // 大グモ：黒むらさきの丸い体・8本の足・赤い目
  function spider(f){
    const b=blank(),c="#403048",leg="#584868",up=f===0?0:1;
    for(const s of[-1,1])for(let i=0;i<4;i++){const kx=16+s*(6+i*1.5),ky=13+i*3,tx=16+s*(12+i*1.2),ty=20+i*2+(i%2===up?0:-2);
      for(let k=0;k<=6;k++){set(b,16+s*3+(kx-16-s*3)*k/6,16+(ky-16)*k/6,leg);set(b,kx+(tx-kx)*k/6,ky+(ty-ky)*k/6,leg);}}
    oval(b,16,20,7,6,c);oval(b,16,12,5,4.5,c);rect(b,15,20,2,3,"#c04040");
    rect(b,13,11,2,2,"#f04848");rect(b,17,11,2,2,"#f04848");set(b,14,13,"#f04848");set(b,17,13,"#f04848");
    return finish(b);
  }
  // ゴースト：白くすけた体・すその波
  function ghost(f){
    const b=blank(),c="#d8e0f0",dy=f===0?0:-1;
    oval(b,16,13+dy,9,9,c);rect(b,7,13+dy,18,11,c);
    for(let x=7;x<25;x+=3){const d=((x-7)/3+f)%2;rect(b,x,24+dy,3,d?3:1,c);}
    rect(b,4,15+dy,4,3,c);rect(b,24,13+dy,4,3,c);
    oval(b,12.5,12+dy,2,2.6,"#304060");oval(b,19.5,12+dy,2,2.6,"#304060");oval(b,16,18+dy,2,1.6,"#304060");
    return finish(b);
  }
  // ガーゴイル：灰色の石のからだ・つの・こうもりの羽
  function gargoyle(f){
    const b=blank(),c="#788088",wing="#585e68",dark="#4a5058";
    if(f===0){tri(b,11,14,0,5,5,21,wing);tri(b,21,14,32,5,27,21,wing);}else{tri(b,11,15,0,11,6,23,wing);tri(b,21,15,32,11,26,23,wing);}
    oval(b,16,21,7,7,c);oval(b,16,11,6.5,6,c);
    tri(b,11,8,9,1,13,6,dark);tri(b,21,8,23,1,19,6,dark);
    rect(b,12,10,3,2,"#f8d848");rect(b,17,10,3,2,"#f8d848");rect(b,13,15,6,1,dark);set(b,14,16,WHITE);set(b,17,16,WHITE);
    rect(b,10,27,4,3,c);rect(b,18,27,4,3,c);
    for(let y=19;y<26;y+=3)rect(b,13,y,6,1,dark);
    return finish(b);
  }
  const ZOMBIE={skin:"#88b070",hair:"#3a3a30",tunic:"#4a5a80",pants:"#3a3850",boots:"#2a2420",eye:"#f04848",
    face:(b,dir)=>{if(dir==="down")rect(b,14,16,4,1,"#405030");},front:(b,dir)=>{if(dir==="down"){set(b,12,22,"#88b070");set(b,19,24,"#88b070");}}};
  const SKELETON={skin:"#e8e0c8",hair:"#e8e0c8",tunic:"#e8e0c8",pants:"#e8e0c8",boots:"#c8c0a8",sleeve:"#e8e0c8",noEyes:true,
    face:(b,dir)=>{if(dir==="side"){rect(b,19,11,3,3,EYE);rect(b,21,16,3,1,EYE);}else{rect(b,11,11,4,3,EYE);rect(b,17,11,4,3,EYE);rect(b,13,16,6,1,EYE);set(b,15,15,EYE);}},
    front:(b,dir)=>{const x0=dir==="side"?12:11,w=dir==="side"?8:10;for(let y=20;y<25;y+=2)rect(b,x0+1,y,w-2,1,"#5a5048");}};
  // ── ボス（社員の種族）──
  const GOBLIN={skin:"#70a040",hair:"#70a040",tunic:"#7a5030",belt:"#503018",pants:"#5a4028",boots:"#3a2818",eye:"#f8d848",
    head:(b,dir)=>{if(dir!=="side"){tri(b,8,10,1,6,8,14,"#70a040");tri(b,24,10,31,6,24,14,"#70a040");}else tri(b,10,10,3,5,9,14,"#70a040");},
    face:(b,dir)=>{if(dir==="down"){rect(b,13,16,6,1,"#304818");set(b,13,17,WHITE);set(b,18,17,WHITE);}},
    front:(b,dir)=>{if(dir==="down"){rect(b,23,13,3,11,"#8a6030");rect(b,22,11,5,4,"#8a6030");}if(dir==="side")rect(b,20,9,3,13,"#8a6030");}};
  const ONI={skin:"#c84838",hair:"#2a1a20",tunic:"#e0b030",belt:"#2a1a20",pants:"#e0b030",boots:"#2a1a20",sleeve:"#c84838",eye:"#f8f0a0",
    head:(b,dir)=>{if(dir!=="side"){tri(b,9,6,8,-1,12,4,"#f0e8d0");tri(b,23,6,24,-1,20,4,"#f0e8d0");}else tri(b,14,4,15,-2,18,3,"#f0e8d0");},
    face:(b,dir)=>{if(dir==="down"){rect(b,13,16,6,1,"#5a1810");set(b,13,15,WHITE);set(b,18,15,WHITE);}},
    front:(b,dir)=>{for(let y=20;y<26;y+=2)rect(b,dir==="side"?12:11,y,dir==="side"?8:10,1,"#2a1a20");if(dir==="down"){rect(b,23,8,4,15,"#7880a0");for(let y=9;y<21;y+=3){set(b,22,y,"#c8d0e0");set(b,27,y,"#c8d0e0");}}if(dir==="side")rect(b,20,6,4,15,"#7880a0");}};
  function undead(f){
    const b=blank(),robe="#4a3070",dark="#2a1840";
    oval(b,16,12,9,9,robe);rect(b,8,14,16,12,robe);
    for(let x=8;x<24;x+=4){const d=(x/4+f)%2;rect(b,x,26,4,d?2:4,robe);}
    oval(b,16,13,6,5.5,dark);rect(b,12,12,3,2,"#58f0f0");rect(b,17,12,3,2,"#58f0f0");
    rect(b,24,4,2,24,"#8a6030");oval(b,25,4,3,3,"#58f0f0");rect(b,22,17,3,3,"#c0b8d0");
    return finish(b);
  }
  function dragon(f){
    const b=blank(),c="#b83830",belly="#f0d8a0",wing="#802820";
    if(f===0){tri(b,10,15,0,4,6,20,wing);tri(b,22,15,32,4,26,20,wing);}else{tri(b,10,16,0,12,7,22,wing);tri(b,22,16,32,12,25,22,wing);}
    tri(b,22,26,31,30,24,22,c);
    oval(b,16,22,8,7,c);oval(b,16,23,5,5,belly);
    oval(b,16,10,8,7,c);oval(b,16,14,5,3,belly);
    tri(b,10,6,7,-1,13,4,"#f0e8d0");tri(b,22,6,25,-1,19,4,"#f0e8d0");
    rect(b,11,9,3,3,"#f8d848");rect(b,18,9,3,3,"#f8d848");set(b,12,10,EYE);set(b,19,10,EYE);
    rect(b,14,15,1,1,EYE);rect(b,17,15,1,1,EYE);
    rect(b,10,28,4,2,c);rect(b,18,28,4,2,c);
    return finish(b);
  }

  const MAKERS={
    adv_warrior:(d,f)=>person(ADV.warrior,d,f),adv_treasure:(d,f)=>person(ADV.treasure,d,f),adv_explorer:(d,f)=>person(ADV.explorer,d,f),
    zombie:(d,f)=>person(ZOMBIE,d,f),skeleton:(d,f)=>person(SKELETON,d,f),
    boss_goblin:(d,f)=>person(GOBLIN,d,f),boss_oni:(d,f)=>person(ONI,d,f),
    slime:(d,f)=>slime(f,"#48b868","#b8f0c0"),bat:(d,f)=>bat(f),snake:(d,f)=>snake(f),rat:(d,f)=>rat(f),spider:(d,f)=>spider(f),ghost:(d,f)=>ghost(f),gargoyle:(d,f)=>gargoyle(f),
    boss_slime:(d,f)=>slime(f,"#3890d0","#b8e0f8",true),boss_undead:(d,f)=>undead(f),boss_dragon:(d,f)=>dragon(f),
  };
  // 向きを持つもの（それ以外は、横向きのとき左右反転だけ）
  const DIRECTIONAL=new Set(["adv_warrior","adv_treasure","adv_explorer","zombie","skeleton","boss_goblin","boss_oni"]);
  const IDS=Object.keys(MAKERS);
  // 冒険者のタイプ・魔物のid・社員の種族から、絵のidへ
  const ADVENTURER={treasure:"adv_treasure",fighter:"adv_warrior",explorer:"adv_explorer"};
  const BOSS={"大スライム":"boss_slime","ゴブリン":"boss_goblin","鬼族":"boss_oni","死霊族":"boss_undead","竜族":"boss_dragon"};
  const memo=new Map();
  // dir：down / up / left / right。left は right を左右反転して描く
  function frame(id,dir,f){
    const view=!DIRECTIONAL.has(id)?"down":dir==="up"?"up":dir==="down"?"down":"side",key=`${id}|${view}|${f&1}`;
    if(!memo.has(key))memo.set(key,MAKERS[id](view,f&1));
    return memo.get(key);
  }
  // 動いた向き（dx, dy）から dir
  function facing(dx,dy,prev){if(Math.abs(dx)<1e-3&&Math.abs(dy)<1e-3)return prev||"down";return Math.abs(dx)>Math.abs(dy)?(dx>0?"right":"left"):(dy>0?"down":"up");}
  // ブラウザーだけ：1枚を小さな canvas にして覚えておき、ぼかさずに拡大して描く（x はまん中、foot は足もと）
  const canvases=new Map();
  function image(id,dir,f){
    if(typeof document==="undefined")return null;
    const fr=frame(id,dir,f),key=fr;
    if(canvases.has(key))return canvases.get(key);
    const c=document.createElement("canvas");c.width=S;c.height=S;const x=c.getContext("2d"),img=x.createImageData(S,S);
    fr.px.forEach((col,i)=>{if(!col)return;const n=parseInt(col.slice(1),16);img.data.set([(n>>16)&255,(n>>8)&255,n&255,255],i*4);});
    x.putImageData(img,0,0);canvases.set(key,c);return c;
  }
  function draw(ctx,id,dir,f,x,foot,size){
    const c=image(id,dir,f);if(!c||!MAKERS[id])return false;
    const flip=dir==="left"&&true;
    ctx.save();ctx.imageSmoothingEnabled=false;ctx.translate(Math.round(x),Math.round(foot));if(flip)ctx.scale(-1,1);
    ctx.drawImage(c,-size/2,-size*31/32,size,size);ctx.restore();return true;
  }
  // 自作の宝（製作部）：形（ring・sword・staff・crown）、本体の色、こめた魂の宝石の色。向きはない1枚
  const GEMS={none:"#7d7686",normal:"#8fb0c8",silver:"#dfe3ee",gold:"#e2b64a",rainbow:"#c27ad6"};
  function treasure(shape,metal,soul){
    const key=`treasure|${shape}|${metal}|${soul}`;if(memo.has(key))return memo.get(key);
    const b=blank(),gem=GEMS[soul]||GEMS.none,dark=shade(metal,0.72),steel="#b9bcc8",wood="#6e4d33";
    const jewel=(cx,cy,r)=>{oval(b,cx,cy,r,r,gem);if(r>=2.5){set(b,cx-1,cy-1,WHITE);}if(soul==="rainbow"){set(b,cx+1,cy,"#6fc0d8");set(b,cx,cy+1,"#e0c060");set(b,cx-1,cy+1,"#d86a6a");}};
    if(shape==="ring"){
      oval(b,16,20,10,8,metal);oval(b,16,20,6.5,4.6,null);
      rect(b,12,9,8,4,dark);tri(b,11,9,21,9,16,4,metal);jewel(16,9,3.6);
    }else if(shape==="sword"){
      for(let i=0;i<17;i++){rect(b,9+i,21-i,3,3,steel);}set(b,26,4,steel);set(b,27,3,steel);
      for(let i=0;i<15;i++)set(b,11+i,21-i,"#e6e8ef");
      for(let i=-4;i<=4;i++)rect(b,9+i,19+i,2,2,metal);
      rect(b,5,24,4,4,wood);rect(b,3,26,3,3,wood);jewel(4,28,2.6);
    }else if(shape==="staff"){
      for(let i=0;i<20;i++)rect(b,8+Math.round(i*0.55),29-i,3,2,wood);
      oval(b,20,9,6.5,6.5,metal);oval(b,20,9,4.2,4.2,null);rect(b,17,13,6,3,dark);jewel(20,9,4);
    }else{
      rect(b,5,18,22,7,metal);rect(b,5,24,22,2,dark);
      tri(b,5,19,11,19,6,8,metal);tri(b,12,19,20,19,16,5,metal);tri(b,21,19,27,19,26,8,metal);
      oval(b,6,8,1.8,1.8,gem);oval(b,26,8,1.8,1.8,gem);oval(b,16,5,2,2,gem);
      jewel(16,21,3);oval(b,9,21,1.6,1.6,gem);oval(b,23,21,1.6,1.6,gem);
    }
    const out=finish(b);memo.set(key,out);return out;
  }
  // ブラウザーだけ：1枚を画像のURLにする（HTMLの <img> に使う）
  const urls=new Map();
  function dataURL(fr,scale=1){
    if(typeof document==="undefined")return"";
    const key=fr;if(urls.has(key))return urls.get(key);
    const c=document.createElement("canvas");c.width=S;c.height=S;const x=c.getContext("2d"),img=x.createImageData(S,S);
    fr.px.forEach((col,i)=>{if(!col)return;const n=parseInt(col.slice(1),16);img.data.set([(n>>16)&255,(n>>8)&255,n&255,255],i*4);});
    x.putImageData(img,0,0);const url=c.toDataURL();urls.set(key,url);return url;
  }
  return{SIZE:S,IDS,DIRECTIONAL,ADVENTURER,BOSS,frame,facing,draw,treasure,dataURL};
});
