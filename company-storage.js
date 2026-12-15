(function(root,factory){const api=factory();if(typeof module!=="undefined"&&module.exports)module.exports=api;root.CompanyStorage=api;})(globalThis,function(){
  "use strict";
  // 保存形式。形を変えたら上げる（開発中は旧形式を読み替えず、「新しく始めてください」と伝える）
  const VERSION = 26;
  // 画面の開閉や操作中の値、正本から作り直せる値は保存しない
  const TRANSIENT=["adminOpen","marketOpen","resourcesOpen","eventOpen","scoreOpen","reportOpen","soulValue"];
  function decode(raw,validate){try{const saved=JSON.parse(raw);return saved&&saved.version===VERSION&&validate(saved.state)?saved:null;}catch{return null;}}
  // 読めない理由：empty（なし）/ old（古い形式）/ broken（こわれている）/ ok
  function inspect(raw,validate){if(raw===null||raw===undefined)return"empty";let saved;try{saved=JSON.parse(raw);}catch{return"broken";}if(!saved||typeof saved!=="object")return"broken";if(Number.isInteger(saved.version)&&saved.version<VERSION)return"old";return decode(raw,validate)?"ok":"broken";}
  function snapshot(state){
    const clean=JSON.parse(JSON.stringify(state));
    clean.build.armed=false;clean.build.relocateId=null;clean.view.dragging=false;clean.view.moved=false;delete clean.view.start;clean.selected=null;
    for(const key of TRANSIENT)delete clean[key];
    for(const d of clean.dungeons)delete d.bossState;
    return clean;
  }
  function save(storage,key,state,validate,manual){
    const clean=snapshot(state);if(!validate(clean))throw Error("Invalid state");
    const raw=JSON.stringify({version:VERSION,state:clean}),previous=storage.getItem(key);if(previous===raw)return false;
    // 古い形式のセーブは一度だけ別の場所に残す（上書きで消さない）
    if(inspect(previous,validate)==="old"&&storage.getItem(key+"-old")===null)storage.setItem(key+"-old",previous);
    const valid=decode(previous,validate);if(valid&&(manual||valid.state.turn!==state.turn))storage.setItem(key+"-backup",previous);
    storage.setItem(key,raw);return true;
  }
  function load(storage,key,validate){return decode(storage.getItem(key),validate)?.state||null;}
  return{VERSION,decode,inspect,snapshot,save,load};
});
