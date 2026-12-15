(function(root,factory){const api=factory();if(typeof module!=="undefined"&&module.exports)module.exports=api;root.DungeonSim=api;})(globalThis,function(){
  "use strict";
  // 冒険者が1人ずつダンジョンを歩くシミュレーション（DOMなし）。月の結果も巡回観察も、ここで歩いた結果をそのまま使う。
  // 冒険者は体力・ストレス・楽しさを持ち、まだ見ていない所と宝を目ざして進む。
  //   満足（楽しさが目標に届いた）・ピンチ（体力3割未満）・ストレス（限界）・ものたりない（見る所がない）で帰り、体力が0になると倒れる。
  // 方眼紙の大きさ（CompanyCore.GRID_W×GRID_H と同じ）。1人が歩く最大の歩数
  const W=50,H=50,CELLS=W*H,MAX_STEPS=800;
  const HP_BASE=20,HP_PER_LEVEL=6,PINCH=0.3;
  const STRESS_BASE=26,JOY_BASE=10;
  const DAMAGE=1.4,BOSS_MULTIPLIER=25,BOSS_BASE=3,BOSS_BEAT_HP=0.6,AMBUSH_CHANCE=0.1,TRAP_DAMAGE=0.12,FIND_TREASURE=0.6;
  // ミミック：冒険者の力の6割の強さでおそいかかる。だまされるとストレス
  const MIMIC_POWER=0.6,MIMIC_STRESS=8;
  // 戦いの楽しさは手ごたえ（受けたダメージ）しだい。楽勝だとあまり楽しくない
  // 新しいマスを見る楽しさ：広い所（2×2に広がった床・置き物のマス）は少し、細い通路はほんの少し
  const JOY_NEW_PATH=0.08,JOY_NEW_ROOM=0.22,JOY_WIN_MAX=5,DEAD_END_STRESS=2,EMPTY_CHEST_STRESS=3;
  // 回復の泉：はじめて通ると体力が半分もどり、ストレスが少しへり、ほっとして楽しい
  const SPRING_HEAL=0.5,SPRING_REST=4,SPRING_JOY=1;
  // しかけ：
  //   隠し扉（secret）：見つけるまでは壁。となりに来たとき、タイプごとの find の割合で見つける。見つけるとわくわく
  //   落とし穴（pit）：はじめてふむと落ちて、少しけがをし、入口まで もどされる（見ぬくこともある）。一度落ちた穴は気をつけて通る
  //   鍵（key）と鍵の扉（door）：鍵を手に入れた人だけが扉を通れる。鍵を持たずに扉を見た人は、鍵を見つけたら もどってくる
  //   見張り（guard）：まわり3マスを魔物が見回っていて、そこを歩くと ときどき出くわして戦う
  //   魔物の巣（lair）：魔物は巣にとどまらず、巣から ROAM_RANGE 歩以内をうろつく。そこを歩く冒険者と出くわすと戦う
  //     （出くわす割合は1歩ごとに ROAM_MEET、巣のマスでは LAIR_MEET。1つの巣の魔物とは1人1回）
  //   魔物の巣と見張りは、冒険者に負けるたびに少し弱る（その月のうちは もどらない）
  const SECRET_JOY=2.5,PIT_DAMAGE=0.08,PIT_STRESS=5,KEY_JOY=0.5,DOOR_JOY=1.5,GUARD_RANGE=3,GUARD_MEET=0.3,ROAM_RANGE=6,ROAM_MEET=0.14,LAIR_MEET=0.6,TIRE=0.015,TIRE_MIN=0.75,SPOT_JOY=0.3;
  // 住みごこちのパーツと広い通路：
  //   休けい所（bench）：はじめて通るとストレスがへり、体力が少しもどる
  //   かざり（decor）：見るとわくわくする
  //   道しるべ（sign）：見た人は行き止まりでイライラしにくい
  //   広い通路（comfort.easy）：部屋のように見て楽しく、ワナや落とし穴を見ぬきやすく、戦いではよけやすい（魔物の力が少し下がる）
  const BENCH_REST=3,BENCH_HEAL=0.1,DECOR_JOY=1.2,SIGN_CALM=0.5,EASY_SPOT=0.2,EASY_FIGHT=0.85;
  // 見通し：広い通路では魔物が来るのが見えるので、見張りに出くわしにくく（×EASY_MEET）待ちぶせにもあいにくい（×EASY_AMBUSH）。
  //   細道のまがり角（comfort.blind＝死角）では、物かげの魔物が BLIND_CHANCE で不意打ちしてくる（力×SURPRISE）
  const EASY_MEET=0.5,EASY_AMBUSH=0.4,BLIND_CHANCE=0.12,SURPRISE=1.25;
  // 魔物の作戦：
  //   仲間を呼ぶ：近く（ALLY_RANGE 歩以内、魔物の抜け道は歩数に数えない）にほかの巣や見張りがあると、戦いに助けが来る（1か所ごとに力+ALLY_BOOST、最大+ALLY_MAX）
  //   弱った冒険者をねらう：体力が HUNT_HP 未満の冒険者には、見張りが HUNT_MEET 倍 出くわしやすい
  //   強すぎる相手からはかくれる：冒険者の力が魔物の 1/HIDE_RATIO 倍をこえると、戦わずにやりすごす（負けて弱らない）
  //   ボスを守る：ボスの近く（抜け道でつながっていてもよい）の巣・見張りは、ボス戦に助けに来る
  //   宝どろぼうを追いかける：宝を持って帰る冒険者を、帰り道の見張りが CHASE_CHANCE で追いかけて取りかえしに来る
  const ALLY_RANGE=4,ALLY_BOOST=0.25,ALLY_MAX=0.5,HUNT_HP=0.5,HUNT_MEET=2,HIDE_RATIO=0.12,CHASE_CHANCE=0.5;
  // 見通し：冒険者は見えた物しか知らない。立っているマスから上下左右・ななめにまっすぐ見通せる所が見える
  //   （明るい所は VIEW マス先まで、暗い所は VIEW_DARK マス先まで。壁・見つけていない隠し扉で止まる）。
  //   見えた宝箱や魔物の巣を覚えて、そこを目ざす。まだ何も見えていなければ、行っていない方へ手さぐりで進む。道しるべを見ると、いちばん近い宝箱の場所が分かる
  const VIEW=6,VIEW_DARK=2;
  // 冒険者のタイプ（お客さんの好み）。lure：宝箱へ向かう割合、seekLair：魔物の巣へ向かう割合、
  //   newJoy・winJoy・lootJoy：新しいマス・戦い・宝の楽しさの倍率、brave：ボスに挑む割合、deadEnd：行き止まりのがっかりの倍率
  const TYPES={
    treasure:{name:"宝さがし",share:0.4,lure:0.7,seekLair:0,newJoy:1,winJoy:0.8,lootJoy:3,brave:0.05,deadEnd:1,find:0.2,spotTrap:0.1,spotMimic:0.35},
    fighter:{name:"腕だめし",share:0.25,lure:0.3,seekLair:0.6,newJoy:0.7,winJoy:1.6,lootJoy:0.8,brave:0.25,deadEnd:1,find:0.1,spotTrap:0.05,spotMimic:0.1},
    explorer:{name:"探検ずき",share:0.35,lure:0.3,seekLair:0,newJoy:1.8,winJoy:0.8,lootJoy:1,brave:0.08,deadEnd:2.5,find:0.45,spotTrap:0.4,spotMimic:0.1},
  };
  const TYPE_IDS=Object.keys(TYPES);
  function pickType(random,mix){let r=random();for(const id of TYPE_IDS){r-=mix?.[id]??TYPES[id].share;if(r<0)return id;}return TYPE_IDS[TYPE_IDS.length-1];}// mix：今月のお題でタイプの割合を変える（なければいつもの割合）
  const OUTCOMES=["satisfied","pinch","stressed","bored","defeated"];
  const LABELS={satisfied:"満足して帰った",pinch:"ピンチで逃げ帰った",stressed:"ストレスで帰った",bored:"ものたりなくて帰った",defeated:"倒れた（魂になった）"};

  function rng(seed){let v=seed>>>0;return()=>{v+=0x6D2B79F5;let t=v;t=Math.imul(t^(t>>>15),t|1);t^=t+Math.imul(t^(t>>>7),t|61);return((t^(t>>>14))>>>0)/4294967296;};}
  function hashText(text){let h=2166136261;for(const c of String(text)){h^=c.charCodeAt(0);h=Math.imul(h,16777619);}return h>>>0;}

  function grid(input){
    const g=input.rooms,cols=input.cols,rows=input.rows;
    const inside=i=>i>=0&&i<CELLS&&i%W<cols&&Math.floor(i/W)<rows;
    // 冒険者が歩けるマス（魔物の抜け道 tunnel は冒険者には壁）。魔物は抜け道も通れる（mnb）
    const open=i=>inside(i)&&g[i]!==""&&g[i]!=="tunnel",monsterOpen=i=>inside(i)&&g[i]!=="";
    // となりのマス（上下左右）を先に作っておく。50×50でも速く歩けるように
    const nb=Array.from({length:CELLS},(_,i)=>open(i)?[i%W>0?i-1:-1,i%W<W-1?i+1:-1,i-W,i+W].filter(open):[]);
    const near=i=>nb[i];
    const mnb=Array.from({length:CELLS},(_,i)=>monsterOpen(i)?[i%W>0?i-1:-1,i%W<W-1?i+1:-1,i-W,i+W].filter(monsterOpen):[]);
    // 道のり（from から各マスまで）
    const distFrom=from=>{const dist=new Int32Array(CELLS).fill(-1);if(from<0)return dist;const q=[from];dist[from]=0;for(let k=0;k<q.length;k++)for(const n of nb[q[k]])if(dist[n]<0){dist[n]=dist[q[k]]+1;q.push(n);}return dist;};
    // from から、条件に合う一番近いマスまでの道（from は入れない）。なければ null
    // avoid：通らないマス（ボスをこわがる人はボスのマスを通らない）
    // blocked：その人がまだ通れないマス（見つけていない隠し扉・鍵のない扉）
    const pathTo=(from,goal,avoid=-1,blocked=null)=>{const prev=new Int32Array(CELLS).fill(-2),q=[from];prev[from]=-1;
      for(let k=0;k<q.length;k++){const c=q[k];if(c!==from&&goal(c)){const p=[];for(let i=c;i!==from;i=prev[i])p.push(i);return p.reverse();}for(const n of nb[c])if(prev[n]===-2&&n!==avoid&&!(blocked&&blocked(n))){prev[n]=c;q.push(n);}}return null;};
    const route=(from,to,blocked=null)=>from===to?[from]:(()=>{const p=pathTo(from,c=>c===to,-1,blocked);return p?[from,...p]:[];})();
    const entrance=g.indexOf("entrance"),fromEntrance=distFrom(entrance),reach=[];for(let i=0;i<CELLS;i++)if(fromEntrance[i]>=0)reach.push(i);
    // 宝箱はいくつでも置ける（場所は冒険者に見えるまで分からない）
    const treasures=reach.filter(i=>g[i]==="treasure");
    // 魔物の巣・見張りは、魔物が入口から行ける所ならよい（抜け道の先にかくした巣は、助けに来る予備の部隊になる）
    const mreach=new Uint8Array(CELLS);if(entrance>=0&&open(entrance)){const q=[entrance];mreach[entrance]=1;for(let k=0;k<q.length;k++)for(const n of mnb[q[k]])if(!mreach[n]){mreach[n]=1;q.push(n);}}
    const lairs=[],guards=[];for(let i=0;i<CELLS;i++)if(mreach[i]){if(g[i]==="lair")lairs.push(i);else if(g[i]==="guard")guards.push(i);}
    const fighters=[...lairs,...guards];
    // 巣の魔物がうろつく範囲：巣から ROAM_RANGE 歩以内のマス（いちばん近い巣。魔物は抜け道も通る）
    const roamZone=new Int32Array(CELLS).fill(-1);
    if(lairs.length){const d=new Int32Array(CELLS).fill(-1),q=[...lairs];lairs.forEach(i=>{d[i]=0;roamZone[i]=i;});for(let k=0;k<q.length;k++){const c=q[k];if(d[c]>=ROAM_RANGE)continue;for(const n of mnb[c])if(d[n]<0){d[n]=d[c]+1;roamZone[n]=roamZone[c];q.push(n);}}}
    // 見張りの見回る範囲：見張りから GUARD_RANGE 歩以内のマス（いちばん近い見張り）
    const guardZone=new Int32Array(CELLS).fill(-1);
    if(guards.length){const d=new Int32Array(CELLS).fill(-1),q=[...guards];guards.forEach(i=>{d[i]=0;guardZone[i]=i;});for(let k=0;k<q.length;k++){const c=q[k];if(d[c]>=GUARD_RANGE)continue;for(const n of mnb[c])if(d[n]<0){d[n]=d[c]+1;guardZone[n]=guardZone[c];q.push(n);}}}
    // 仲間：それぞれの巣・見張りから ALLY_RANGE 歩以内にある、ほかの巣・見張りの数（links：助け合う2か所の組）
    const allies={},links=[];
    // 抜け道（tunnel）を通るときは歩数に数えない（すぐ駆けつけられる）
    const teamDist=from=>{const d=new Map([[from,0]]),q=[from];for(let k=0;k<q.length;k++){const c=q[k],dc=d.get(c);if(dc>=ALLY_RANGE)continue;for(const m of mnb[c]){const dm=dc+(g[m]==="tunnel"?0:1);if(dm<=ALLY_RANGE&&(!d.has(m)||dm<d.get(m))){d.set(m,dm);if(g[m]==="tunnel")q.splice(k+1,0,m);else q.push(m);}}}return d;};
    for(const f of fighters){let n=0;for(const c of teamDist(f).keys())if(c!==f&&fighters.includes(c)){n++;if(f<c)links.push([f,c]);}allies[f]=n;}
    // ボスを守りに来る魔物：ボスから ALLY_RANGE 歩以内（抜け道は数えない）の巣・見張り
    const b=g.indexOf("boss"),bossTeam=b>=0&&fromEntrance[b]>=0?[...teamDist(b).keys()].filter(c=>fighters.includes(c)):[];if(b>=0)for(const c of bossTeam)links.push([Math.min(b,c),Math.max(b,c)]);
    return{g,open,near,bossTeam,distFrom,pathTo,route,reach,entrance,treasures,guardZone,roamZone,guards,allies,links,boss:b>=0&&fromEntrance[b]>=0?b:-1,lairs};
  }

  function walkOne(map,input,random,id,shared){
    const forge={trap:0,pit:0,secret:0,...(input.forge||{})};
    const type=pickType(random,input.mix),like=TYPES[type];
    const level=Math.max(1,Math.round(input.level+(random()*3|0)-1)),hpMax=HP_BASE+level*HP_PER_LEVEL;
    // 初心者（Lv1〜3）は小さなダンジョンでも楽しめる（満足に要る楽しさ Lv1=6・Lv2=8・Lv3=10、Lv4からは前と同じ）
    const stressLimit=STRESS_BASE+level,goal=Math.min(JOY_BASE+Math.round(level/2),4+2*level);
    let hp=hpMax,stress=input.comfort.entranceStress,joy=0,cell=map.entrance,outcome=null,carried="",sawChest=false;
    const visited=new Set([cell]),fought=new Set(),steps=[{cell,event:"enter",hp,stress,joy}];
    const pressure=level*10,deadEnds=new Set();let plan=[];
    // しかけの記憶：見つけた隠し扉・ためした隠し扉・知っている落とし穴・会った見張り・鍵
    const found=new Set(),tried=new Set(),knownPits=new Set(),metGuards=new Set();let hasKey=false,sawDoor=false,sawSign=false,darkRoom=false;
    const blocked=i=>map.g[i]==="secret"&&!found.has(i)||map.g[i]==="door"&&!hasKey;
    // 見えた宝箱・魔物の巣と見張り（覚えておく）
    const knownChests=new Set(),knownPosts=new Set();
    const look=()=>{
      const x0=cell%W,y0=Math.floor(cell/W),range=input.dark?1:input.comfort.lit?.[cell]===false?VIEW_DARK:VIEW;
      for(const[dx,dy]of [[1,0],[-1,0],[0,1],[0,-1],[1,1],[1,-1],[-1,1],[-1,-1]]){
        let x=x0,y=y0;
        for(let k=1;k<=range;k++){
          const px=x,py=y;x+=dx;y+=dy;if(x<0||y<0||x>=W||y>=H)break;const i=y*W+x;
          if(!map.open(i)||map.g[i]==="secret"&&!found.has(i))break;
          // ななめは、かどの両がわが壁なら見えない
          if(dx&&dy&&!map.open(py*W+x)&&!map.open(y*W+px))break;
          if(map.g[i]==="treasure")knownChests.add(i);else if(map.g[i]==="lair"||map.g[i]==="guard")knownPosts.add(i);
          if(map.g[i]==="door"&&!hasKey)break;
        }
      }
    };
    const seek=set=>{const a=avoid();for(const i of set)if(!visited.has(i)&&i!==a){const p=map.pathTo(cell,c=>set.has(c)&&!visited.has(c),a,blocked);return p&&p.length?p:null;}return null;};
    // ボスの部屋に入る勇気がある人は少ない。ほかの人はボスのマスに近づかない（ボスが倒されたあとは関係ない）
    const brave=!input.dark&&random()<like.brave,avoid=()=>brave||shared.bossDown?-1:map.boss;
    // 魔物は魔物の巣（まわりをうろつく）と見張りに分かれる。負けるたびに少し弱る（shared.tired：その場所が負けた回数）
    const posts=map.lairs.length+map.guards.length,postPower=c=>posts?input.monsterPower/posts*Math.max(TIRE_MIN,1-TIRE*(shared.tired[c]||0))*(1+Math.min(ALLY_MAX,ALLY_BOOST*(map.allies[c]||0))):0;
    // 巣や見張りでの戦い。強すぎる相手からはかくれ、仲間がいれば呼ぶ。勝てば true（かくれたときも true）、冒険者が倒れたら false
    const postFight=(post,power,opponent)=>{
      if(power*(input.comfort.easy?.[cell]?EASY_FIGHT:1)<pressure*HIDE_RATIO){steps.push({cell,event:"hide",hp,stress,joy});return true;}
      if(map.allies[post])steps.push({cell,event:"call",hp,stress,joy});
      if(!fight(power,opponent))return false;
      shared.tired[post]=(shared.tired[post]||0)+1;return true;
    };
    const fight=(power,opponent)=>{
      // ダメージはばらつきが大きい（たまに大けが）。弱い魔物でも運が悪いと倒れ、強い魔物でも運がよければ帰れる
      if(input.comfort.easy?.[cell])power*=EASY_FIGHT;
      const damage=Math.round(hpMax*power/Math.max(1,pressure)*DAMAGE*-Math.log(1-random()*0.999)*10)/10;
      if(damage>=hp){hp=0;steps.push({cell,event:"fall",opponent,hp,stress,joy,damage});return false;}
      hp=Math.round((hp-damage)*10)/10;joy+=Math.max(0.5,Math.min(JOY_WIN_MAX,damage/hpMax*25))*like.winJoy;shared.wins++;steps.push({cell,event:"win",opponent,hp,stress,joy,damage});return true;
    };
    look();
    for(let n=0;n<MAX_STEPS&&!outcome;n++){
      // となりに隠し扉があれば、見つけられるか ためす（1つの扉につき1回）。鍵の扉は、鍵がなければ覚えておく
      for(const i of map.near(cell)){
        if(map.g[i]==="secret"&&!found.has(i)&&!tried.has(i)){tried.add(i);if(random()<like.find){found.add(i);joy+=SECRET_JOY*(1+0.6*forge.secret);steps.push({cell,event:"secret",hp,stress,joy});}}
        if(map.g[i]==="door"&&!hasKey&&!sawDoor){sawDoor=true;steps.push({cell,event:"locked",hp,stress,joy});}
      }
      // 鍵を持ったまま、まだ開けていない扉を知っていれば、そこへ向かう
      if(hasKey&&sawDoor&&!plan.length){const a=avoid(),p=map.pathTo(cell,i=>map.g[i]==="door"&&!visited.has(i),a,blocked);if(p)plan=p;}
      // 次のマス：まだ見ていない所。宝がありそうなら宝の方へ。なければ、まだ見ていない所まで引き返す
      const fresh=plan.length?[]:map.near(cell).filter(i=>!visited.has(i)&&i!==avoid()&&!blocked(i));
      let next;
      if(fresh.length){plan=[];
        const pick=random();
        // 見えた宝箱・魔物の巣があれば、そこへ向かう（見えていない物の場所は知らない）
        const toChest=shared.chestLeft>0&&pick<like.lure?seek(knownChests):null,toPost=!toChest&&pick>=like.lure&&pick<like.lure+like.seekLair?seek(knownPosts):null;
        next=toChest?toChest[0]:toPost?toPost[0]:fresh[Math.floor(random()*fresh.length)];
      }else{
        // まだ見ていない一番近い所までの道。見る所がもうなければ帰る
        // 引き返すときも、見えたのにまだ行っていない宝箱を覚えていれば そこへ
        if(!plan.length&&shared.chestLeft>0&&random()<like.lure)plan=seek(knownChests)||[];
        if(!plan.length){const a=avoid();plan=map.pathTo(cell,i=>!visited.has(i)&&i!==a&&!blocked(i),a,blocked)||[];}
        if(!plan.length){outcome=joy>=goal?"satisfied":"bored";break;}
        // 行き止まり（細い通路のつきあたり）はがっかりする
        if(map.g[cell]==="path"&&map.near(cell).length<=1&&!deadEnds.has(cell)){deadEnds.add(cell);stress+=DEAD_END_STRESS*like.deadEnd*(sawSign?SIGN_CALM:1);steps.push({cell,event:"deadEnd",hp,stress,joy});}
        next=plan.shift();
      }
      cell=next;const first=!visited.has(cell);visited.add(cell);
      stress=Math.max(0,stress+(input.comfort.stress[cell]??0));if(first)joy+=(map.g[cell]!=="path"||input.comfort.easy?.[cell]?JOY_NEW_ROOM:JOY_NEW_PATH)*(input.comfort.joyFactor??1)*like.newJoy;
      const part=map.g[cell];look();
      steps.push({cell,event:"walk",hp,stress,joy});
      // 暗いダンジョン（明かりを知る前）：冒険者は1つ目の部屋を見回ったら、こわくなって帰る。魔物ともしかけとも出会わない
      if(input.dark){if(part!=="entrance"&&(part!=="path"||input.comfort.easy?.[cell]))darkRoom=true;else if(darkRoom){steps.push({cell,event:"dark",hp,stress,joy});outcome=joy>=goal?"satisfied":"bored";break;}}
      if(input.dark&&part!=="treasure"){}
      else if(map.guardZone[cell]>=0&&!metGuards.has(map.guardZone[cell])&&!["boss","treasure","trap","pit","key","door","bench","decor","sign"].includes(part)&&(part==="guard"||random()<GUARD_MEET*(input.comfort.easy?.[cell]?EASY_MEET:1)*(hp<hpMax*HUNT_HP?HUNT_MEET:1))){
        const post=map.guardZone[cell],sneak=Boolean(input.comfort.blind?.[cell]);metGuards.add(post);
        if(part!=="guard"&&hp<hpMax*HUNT_HP)steps.push({cell,event:"hunt",hp,stress,joy});
        if(!postFight(post,postPower(post)*(sneak?SURPRISE:1),sneak?"surprise":"guard")){outcome="defeated";break;}}
      // 巣からうろついてきた魔物と出くわす（巣のマスでは出くわしやすい）。弱った冒険者は見つかりやすい
      else if(map.roamZone[cell]>=0&&!fought.has(map.roamZone[cell])&&!["boss","treasure","trap","pit","key","door","bench","decor","sign"].includes(part)&&random()<(part==="lair"?LAIR_MEET:ROAM_MEET*(input.comfort.easy?.[cell]?EASY_MEET:1))*(hp<hpMax*HUNT_HP?HUNT_MEET:1)){
        const post=map.roamZone[cell],sneak=part!=="lair"&&Boolean(input.comfort.blind?.[cell]);fought.add(post);
        if(part!=="lair"&&hp<hpMax*HUNT_HP)steps.push({cell,event:"hunt",hp,stress,joy});
        if(!postFight(post,postPower(post)*(sneak?SURPRISE:1),sneak?"surprise":"lair")){outcome="defeated";break;}}
      else if(first&&part==="key"){hasKey=true;joy+=KEY_JOY;steps.push({cell,event:"key",hp,stress,joy});}
      else if(first&&part==="door"){joy+=DOOR_JOY;steps.push({cell,event:"door",hp,stress,joy});}
      else if(first&&part==="secret"){steps.push({cell,event:"walk",hp,stress,joy});}
      else if(part==="pit"&&!knownPits.has(cell)){knownPits.add(cell);
        if(random()<(like.spotTrap+(input.comfort.easy?.[cell]?EASY_SPOT:0))*(1-0.3*forge.pit)){joy+=SPOT_JOY;steps.push({cell,event:"spot:pit",hp,stress,joy});}
        else{const damage=Math.round(hpMax*PIT_DAMAGE*(1+0.35*forge.pit)*(0.5+random())*10)/10;if(damage>=hp){hp=0;steps.push({cell,event:"fall",opponent:"pit",hp,stress,joy,damage});outcome="defeated";break;}
          hp=Math.round((hp-damage)*10)/10;stress+=PIT_STRESS+2*forge.pit;steps.push({cell,event:"pit",hp,stress,joy,damage});cell=map.entrance;plan=[];steps.push({cell,event:"walk",hp,stress,joy});}}
      // ボスにたどり着く人はたまにしかいない。ボスを倒されると、その月はもう戦えない（このあとしばらくお休み）
      else if(first&&part==="boss"&&input.bossPower>0&&!shared.bossDown){shared.bossReached++;if(map.bossTeam.length)steps.push({cell,event:"call",hp,stress,joy});if(!fight((input.bossPower+BOSS_BASE)*BOSS_MULTIPLIER*(1+Math.min(ALLY_MAX,ALLY_BOOST*map.bossTeam.length)),"boss")){outcome="defeated";break;}
        // 体力をたっぷり残して勝てるほど強い冒険者だけがボスを倒す。そうでなければボスに追い返される
        if(hp>=hpMax*BOSS_BEAT_HP)shared.bossDown=true;else{outcome="pinch";break;}}
      else if(first&&!input.dark&&input.monsterPower>0&&input.comfort.blind?.[cell]&&random()<BLIND_CHANCE){if(!fight(input.monsterPower/(posts?posts*2:3)*SURPRISE,"surprise")){outcome="defeated";break;}}
      else if(first&&!posts&&input.monsterPower>0&&["path","torch"].includes(part)&&random()<AMBUSH_CHANCE*(input.comfort.easy?.[cell]?EASY_AMBUSH:1)){if(!fight(input.monsterPower/3,"ambush")){outcome="defeated";break;}}
      else if(first&&part==="bench"){hp=Math.round(Math.min(hpMax,hp+hpMax*BENCH_HEAL)*10)/10;stress=Math.max(0,stress-BENCH_REST);steps.push({cell,event:"rest",hp,stress,joy});}
      else if(first&&part==="decor"){joy+=DECOR_JOY;steps.push({cell,event:"decor",hp,stress,joy});}
      else if(first&&part==="sign"){sawSign=true;const p=map.pathTo(cell,i=>map.g[i]==="treasure"&&!visited.has(i),-1,blocked);if(p)knownChests.add(p[p.length-1]);steps.push({cell,event:"sign",hp,stress,joy});}
      else if(first&&part==="spring"){hp=Math.round(Math.min(hpMax,hp+hpMax*SPRING_HEAL)*10)/10;stress=Math.max(0,stress-SPRING_REST);joy+=SPRING_JOY;steps.push({cell,event:"heal",hp,stress,joy});}
      else if(first&&part==="trap"&&random()<(like.spotTrap+(input.comfort.easy?.[cell]?EASY_SPOT:0))*(1-0.3*forge.trap)){joy+=SPOT_JOY;steps.push({cell,event:"spot:trap",hp,stress,joy});}
      else if(first&&part==="trap"){const damage=Math.round(hpMax*TRAP_DAMAGE*(1+0.35*forge.trap)*(0.5+random())*10)/10;if(damage>=hp){hp=0;steps.push({cell,event:"fall",opponent:"trap",hp,stress,joy,damage});outcome="defeated";break;}hp=Math.round((hp-damage)*10)/10;steps.push({cell,event:"trap",hp,stress,joy,damage});}
      else if(first&&part==="treasure"){
        sawChest=true;
        // 持ち帰れる宝は1人1つ。もう持っている人は、のぞくだけ
        if(carried){}
        // 宝箱を見つけたら、入っている数に比例して中身が決まる
        else if(shared.chestLeft>0&&random()<FIND_TREASURE){
          let r=random()*shared.chestLeft,id=null;for(const k of Object.keys(shared.chest)){r-=shared.chest[k];if(r<0){id=k;break;}}id??=Object.keys(shared.chest).find(k=>shared.chest[k]>0);
          const item=input.items[id];
          if(item.mimic&&(input.dark||random()<like.spotMimic)){joy+=SPOT_JOY;steps.push({cell,event:"spot:mimic",hp,stress,joy});}
          else if(item.mimic){stress+=MIMIC_STRESS;if(!fight(pressure*MIMIC_POWER,"mimic")){outcome="defeated";break;}shared.chest[id]--;shared.chestLeft--;shared.mimicsBeaten++;}
          else{shared.chest[id]--;shared.chestLeft--;carried=id;joy+=item.joy*like.lootJoy;if(item.heal)hp=Math.round(Math.min(hpMax,hp+hpMax*item.heal)*10)/10;steps.push({cell,event:"loot",opponent:id,hp,stress,joy});}
        }else{stress+=EMPTY_CHEST_STRESS;steps.push({cell,event:"empty",hp,stress,joy});}
      }
      if(hp<hpMax*PINCH)outcome="pinch";
      else if(stress>=stressLimit)outcome="stressed";
      // 冒険者は宝さがしに来ている。宝箱を見るまでは、楽しくても帰らない
      else if(joy>=goal&&(!map.treasures.length||sawChest))outcome="satisfied";
    }
    outcome??=joy>=goal?"satisfied":"bored";
    // 宝を持って帰る人を、帰り道の見張りが追いかける（1つの見張りにつき1回）
    let back=outcome==="defeated"?[]:map.route(cell,map.entrance,blocked).slice(1);
    if(carried&&outcome!=="defeated"&&map.guards.length&&!input.dark){
      const chased=new Set();
      for(let k=0;k<back.length;k++){
        const c=back[k],post=map.guardZone[c];
        if(post<0||chased.has(post))continue;
        chased.add(post);if(random()>=CHASE_CHANCE)continue;
        for(const w of back.slice(0,k+1)){cell=w;steps.push({cell,event:"walk",hp,stress,joy});}
        steps.push({cell,event:"chase",hp,stress,joy});
        if(!postFight(post,postPower(post),"guard")){outcome="defeated";back=[];break;}
        back=back.slice(k+1);k=-1;
      }
    }
    // 倒れた人が持っていた宝は、ダンジョンに残る（宝箱にもどる）
    if(outcome==="defeated"&&carried){shared.chest[carried]++;shared.chestLeft++;carried="";}
    const loot=carried;
    return{id:`a${id}`,type,level,hpMax,stressLimit,goal,steps,outcome,loot,back};
  }

  // input: {rooms, cols, rows, comfort, visitors, level, monsterPower, bossPower, chest:{中身:数}, items:CompanyCore.chestItemsFor(chest), forge:{trap,pit,secret}（工房できたえた段階）, seed, dark}
  //   dark：明かりを知る前の暗いダンジョン（1つ目の部屋を見たら帰る。だれも倒れない）
  function run(input){
    const map=grid(input),random=rng(typeof input.seed==="number"?input.seed:hashText(input.seed||"dungeon"));
    const chest={...(input.chest||{})},shared={chest,chestLeft:Object.values(chest).reduce((n,v)=>n+v,0),wins:0,mimicsBeaten:0,bossReached:0,bossDown:false,tired:{}},adventurers=[];
    // 入口がない形には誰も入れない
    const visitors=map.entrance<0?0:Math.max(0,input.visitors|0);
    for(let i=0;i<visitors;i++)adventurers.push(walkOne(map,input,random,i,shared));
    const counts=Object.fromEntries(OUTCOMES.map(k=>[k,0]));adventurers.forEach(a=>counts[a.outcome]++);
    // 生きて帰った人が持ち帰った宝
    const taken=Object.fromEntries(Object.keys(input.chest||{}).map(k=>[k,0]));adventurers.forEach(a=>{if(a.loot)taken[a.loot]++;});
    const treasureTaken=Object.values(taken).reduce((n,v)=>n+v,0);
    const avgStress=visitors?Math.round(adventurers.reduce((n,a)=>n+a.steps[a.steps.length-1].stress/a.stressLimit,0)/visitors*100):0;
    // タイプごとの帰り方（どのお客さんを満足させられているか）
    const byType=Object.fromEntries(TYPE_IDS.map(t=>[t,Object.fromEntries(OUTCOMES.map(k=>[k,0]))]));adventurers.forEach(a=>byType[a.type][a.outcome]++);
    return{adventurers,counts,byType,visitors,treasureTaken,taken,chestLeft:chest,mimicsBeaten:shared.mimicsBeaten,mimicFalls:adventurers.filter(a=>a.steps.some(s=>s.event==="fall"&&s.opponent==="mimic")).length,wins:shared.wins,avgStress,bossReached:shared.bossReached,bossDown:shared.bossDown};
  }

  // 満足度（0〜100）：生きて帰った人の気分の平均から、倒しすぎをひく
  const MOOD={satisfied:100,pinch:80,bored:40,stressed:0};
  function mood(counts){
    const visitors=OUTCOMES.reduce((n,k)=>n+(counts[k]||0),0),alive=visitors-(counts.defeated||0);
    if(!visitors)return{score:0,label:"―",cause:null};
    const kill=(counts.defeated||0)/visitors;
    let score=alive?Object.entries(MOOD).reduce((n,[k,v])=>n+v*(counts[k]||0),0)/alive:0;
    if(kill>0.55)score-=(kill-0.55)*200;
    score=Math.round(Math.max(0,Math.min(100,score)));
    // 一番の原因（満足度を下げているもの）
    const loss={defeated:kill>0.55?(kill-0.55)*200:0,stressed:alive?100*(counts.stressed||0)/alive:0,bored:alive?60*(counts.bored||0)/alive:0};
    const cause=Object.entries(loss).sort((a,b)=>b[1]-a[1])[0];
    const label=score>=70?"ちょうどいい":score>=45?"まあまあ":cause[0]==="defeated"?"こわすぎる":cause[0]==="stressed"?"ストレスが多い":"ものたりない";
    return{score,label,cause:cause[1]>0?cause[0]:null};
  }
  // 巡回観察と「先月の様子」のために、帰り方の割合を保ったまま最大n人の足取りを小さく残す
  // steps は [マス, できごと, 体力%, ストレス%]。できごと：enter / walk / heal（回復の泉） / win:相手 / fall:相手 / trap / loot / empty / deadEnd
  const EVENTS=["enter","walk","heal","rest","decor","sign","secret","locked","key","door","pit","spot:pit","spot:trap","spot:mimic","win:guard","fall:guard","win:surprise","fall:surprise","call","hunt","hide","chase","fall:pit","win:lair","win:boss","win:ambush","win:mimic","fall:lair","fall:boss","fall:ambush","fall:mimic","fall:trap","trap","empty","deadEnd","dark"];
  const validEvent=e=>EVENTS.includes(e)||/^loot:[a-z][a-z0-9-]{0,39}$/.test(e);
  function sample(result,n=8){
    const list=result.adventurers;if(!list.length)return[];
    const size=Math.min(n,list.length),groups=OUTCOMES.map(k=>list.filter(a=>a.outcome===k)).filter(g=>g.length);
    // 最大剰余法で人数を割りふる（少ない帰り方も1人は残す）
    const quota=groups.map(g=>({g,exact:g.length/list.length*size}));quota.forEach(q=>{q.take=Math.max(1,Math.floor(q.exact));});
    let left=size-quota.reduce((n,q)=>n+q.take,0);
    quota.slice().sort((a,b)=>(b.exact-Math.floor(b.exact))-(a.exact-Math.floor(a.exact))).forEach(q=>{if(left>0&&q.take<q.g.length){q.take++;left--;}});
    while(left<0){const q=quota.filter(q=>q.take>1).sort((a,b)=>b.take-a.take)[0];if(!q)break;q.take--;left++;}
    const picked=[];quota.forEach(q=>{for(let i=0;i<q.take;i++)picked.push(q.g[Math.floor(i*q.g.length/q.take)]);});
    // 宝を持ち帰った人がいれば、同じ帰り方の中から1人は入れる（巡回観察で宝の中身が見えるように）
    if(!picked.some(a=>a.loot)){const finder=list.find(a=>a.loot&&picked.some(p=>p.outcome===a.outcome));if(finder){const i=picked.findIndex(p=>p.outcome===finder.outcome);picked[i]=finder;}}
    picked.sort((a,b)=>Number(a.id.slice(1))-Number(b.id.slice(1)));
    return picked.map(a=>({type:a.type,level:a.level,outcome:a.outcome,loot:a.loot,steps:a.steps.map(st=>[st.cell,st.opponent?`${st.event}:${st.opponent}`:st.event,Math.round(st.hp/a.hpMax*100),Math.min(200,Math.round(st.stress/a.stressLimit*100))]),back:a.back}));
  }
  // 編集画面用：助け合う魔物の巣・見張りの組（input は run と同じ rooms・cols・rows）
  function teamLinks(input){return grid(input).links;}
  function validWalk(list){
    const int=(v,max)=>Number.isSafeInteger(v)&&v>=0&&v<=max;
    return Array.isArray(list)&&list.length<=8&&list.every(a=>a&&TYPE_IDS.includes(a.type)&&int(a.level,99)&&a.level>=1&&OUTCOMES.includes(a.outcome)&&typeof a.loot==="string"&&/^([a-z][a-z0-9-]{0,39})?$/.test(a.loot)&&Array.isArray(a.steps)&&a.steps.length>=1&&a.steps.length<=MAX_STEPS*2+CELLS&&a.steps.every(s=>Array.isArray(s)&&s.length===4&&int(s[0],CELLS-1)&&validEvent(s[1])&&int(s[2],100)&&int(s[3],200))&&Array.isArray(a.back)&&a.back.length<=CELLS&&a.back.every(c=>int(c,CELLS-1)));
  }
  // 人の流れ：マスごとに通った人数（1人1回、帰り道もふくむ）と、引き返した・倒れたマス
  function flow(result){
    const pass=new Array(CELLS).fill(0),ends=[];
    for(const a of result.adventurers){const seen=new Set();for(const st of a.steps)seen.add(st.cell);for(const c of a.back)seen.add(c);seen.forEach(c=>pass[c]++);ends.push({cell:a.steps[a.steps.length-1].cell,outcome:a.outcome});}
    return{pass,ends,max:pass.reduce((m,v)=>v>m?v:m,0)};
  }
  // ためしに営業したあとの「見つかった課題」：つまずいた人が多いマスを、多い順に最大 max こ。
  //   kind：defeated（倒れすぎ。倒れる人が55%をこえたときだけ）・stressed（ストレスで帰った）・bored（ものたりなくて帰った）
  //         deadEnd（行き止まりでがっかり）・trap（ワナ・落とし穴にかかった）・bossDown（ボスがたおされた）・unseen（だれも来なかったマス）
  //   by：倒れた相手（lair・guard・ambush・surprise・trap・pit・boss・mimic）
  function issues(result,rooms,max=4){
    const list=result.adventurers,n=list.length;if(!n)return[];
    const min=Math.max(2,Math.ceil(n*0.08)),tally=new Map();
    const add=(kind,cell,by)=>{const key=`${kind}|${cell}`,v=tally.get(key)||{kind,cell,count:0,by:{}};v.count++;if(by)v.by[by]=(v.by[by]||0)+1;tally.set(key,v);};
    const kill=result.counts.defeated/n;
    for(const a of list){
      const last=a.steps[a.steps.length-1];
      if(a.outcome==="defeated"&&kill>0.55)add("defeated",last.cell,last.opponent||last.event);
      if(a.outcome==="stressed")add("stressed",last.cell);
      if(a.outcome==="bored")add("bored",last.cell);
      const once=new Set();
      for(const st of a.steps){
        const key=st.event==="deadEnd"?"deadEnd":st.event==="trap"||st.event==="pit"||(st.event==="fall"&&(st.opponent==="trap"||st.opponent==="pit"))?"trap":st.event==="win"&&st.opponent==="boss"&&result.bossDown?"bossDown":null;
        if(key&&!once.has(key+st.cell)){once.add(key+st.cell);add(key,st.cell);}
      }
    }
    const found=[...tally.values()].filter(v=>v.kind==="bossDown"||v.count>=min);
    // だれも来なかったマス（道・部屋）。4マス以上あれば、いちばん入口から遠い所に1つ
    const pass=flow(result).pass,start=rooms.indexOf("entrance");
    if(start>=0){
      const dist=new Int16Array(CELLS).fill(-1),q=[start];dist[start]=0;
      for(let k=0;k<q.length;k++){const i=q[k],x=i%W;for(const m of [x>0?i-1:-1,x<W-1?i+1:-1,i-W,i+W])if(m>=0&&m<CELLS&&rooms[m]&&rooms[m]!=="tunnel"&&dist[m]<0){dist[m]=dist[i]+1;q.push(m);}}
      // ボスのまわり（3歩以内）は、来る人が少ないのがふつうなので数えない
      const nearBoss=new Uint8Array(CELLS),boss=rooms.indexOf("boss");
      if(boss>=0){const bd=new Int8Array(CELLS).fill(-1),bq=[boss];bd[boss]=0;nearBoss[boss]=1;for(let k=0;k<bq.length;k++){const i=bq[k],x=i%W;if(bd[i]>=3)continue;for(const m of [x>0?i-1:-1,x<W-1?i+1:-1,i-W,i+W])if(m>=0&&m<CELLS&&rooms[m]&&rooms[m]!=="tunnel"&&bd[m]<0){bd[m]=bd[i]+1;nearBoss[m]=1;bq.push(m);}}}
      const unseen=[];for(let i=0;i<CELLS;i++)if(dist[i]>0&&!pass[i]&&rooms[i]!=="secret"&&!nearBoss[i])unseen.push(i);
      if(unseen.length>=4){const far=unseen.reduce((a,b)=>dist[b]>dist[a]?b:a);found.push({kind:"unseen",cell:far,count:unseen.length,by:{}});}
    }
    const weight={bossDown:6,defeated:1.3,stressed:1.3,bored:1,deadEnd:0.7,trap:0.5,unseen:0.15};
    return found.sort((a,b)=>b.count*weight[b.kind]-a.count*weight[a.kind]).slice(0,max).map(v=>({kind:v.kind,cell:v.cell,count:v.count,visitors:n,by:Object.entries(v.by).sort((a,b)=>b[1]-a[1])[0]?.[0]||null}));
  }
  return{run,mood,ROAM_RANGE,GUARD_RANGE,sample,validWalk,flow,teamLinks,issues,ALLY_RANGE,TYPES,TYPE_IDS,SPRING_HEAL,OUTCOMES,LABELS,EVENTS,PINCH,hashText,W,H};
});
