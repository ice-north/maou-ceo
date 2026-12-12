(function(root,factory){const api=factory();if(typeof module!=="undefined"&&module.exports)module.exports=api;root.CompanyStorage=api;})(globalThis,function(){
  "use strict";
  function decode(raw,validate){try{const saved=JSON.parse(raw);return saved&&[1,2,3].includes(saved.version)&&validate(saved.state)?saved:null;}catch{return null;}}
  function snapshot(state){const clean=JSON.parse(JSON.stringify(state));clean.build.armed=false;clean.build.relocateId=null;clean.view.dragging=false;clean.view.moved=false;delete clean.view.start;clean.selected=null;for(const key of ["adminOpen","marketOpen","resourcesOpen","eventOpen","scoreOpen","reportOpen"])delete clean[key];return clean;}
  function save(storage,key,state,validate,manual){const clean=snapshot(state);if(!validate(clean))throw Error("Invalid state");const raw=JSON.stringify({version:3,state:clean}),previous=storage.getItem(key);if(previous===raw)return false;const valid=decode(previous,validate);if(valid&&(manual||valid.state.turn!==state.turn||valid.version!==3))storage.setItem(key+"-backup",previous);storage.setItem(key,raw);return true;}
  function load(storage,key,validate){return decode(storage.getItem(key),validate)?.state||null;}
  return{decode,snapshot,save,load};
});
