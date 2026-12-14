const channels={"1469044402881298442":"rare","1405286175677222973":"epic","1405280666224033824":"supreme","1405287179969630289":"gummy"};
chrome.runtime.onMessage.addListener((m,s,reply)=>{
 if(m.kind!=="report"||!s.url?.startsWith("https://discord.com/channels/1263581820612513935/")||channels[m.channel]!==m.level)return;
 (async()=>{
  const cfg=await chrome.storage.local.get(["enabled","apiKey"]);
  if(!cfg.enabled)return {ok:false};
  if(Date.now()-m.date>90000)return {ok:false};
  const response=await fetch("https://hopper-railway-production.up.railway.app/report",{method:"POST",headers:{"Content-Type":"application/json"},body:JSON.stringify({apiKey:cfg.apiKey||"REPLACE_WITH_YOUR_API_KEY",jobId:m.jobId,level:m.level,fieldName:m.fieldName,placeId:1537690962,searcherTag:"RedHQ",source:"red_hq"})});
  const ack=await response.json();const ok=response.ok&&ack.status==="ok";
  await chrome.storage.local.set({lastStatus:ok?"Sent "+m.level+" / "+m.fieldName:"HTTP "+response.status});
  return {ok};
 })().then(reply).catch(async()=>{await chrome.storage.local.set({lastStatus:"Railway request failed"});reply({ok:false})});return true;
});
