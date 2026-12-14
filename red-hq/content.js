const channels={"1469044402881298442":"rare","1405286175677222973":"epic","1405280666224033824":"supreme","1405287179969630289":"gummy"};
const seen=new Set(); let busy=false;
setInterval(async()=>{
 if(busy)return; busy=true;
 try {
 const channel=location.pathname.split("/")[3], rarity=channels[channel]; if(!rarity)return;
 for(const el of document.querySelectorAll('li[id^="chat-messages-"]')){
  if(seen.has(el.id))continue;
  const date=Date.parse(el.querySelector("time")?.getAttribute("datetime")||"");
  if(!Number.isFinite(date)||Date.now()-date>90000||date>Date.now()+10000)continue;
  const text=el.textContent;
  const job=text.match(/gameInstanceId=([0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12})/i);
  const field=text.match(/\|\s*([A-Za-z ]+?)\s+(?:Rare|Epic|Supreme|Gummy) Sprout Detected!/i);
  if(!job||!field)continue;
  const names={"Sunflower":"Sunflower Field","Dandelion":"Dandelion Field","Mushroom":"Mushroom Field","Blue Flower":"Blue Flower Field","Clover":"Clover Field","Strawberry":"Strawberry Field","Spider":"Spider Field","Bamboo":"Bamboo Field","Pineapple":"Pineapple Patch","Stump":"Stump Field","Cactus":"Cactus Field","Pumpkin":"Pumpkin Patch","Pine Tree":"Pine Tree Forest","Rose":"Rose Field","Mountain Top":"Mountain Top Field","Coconut":"Coconut Field","Pepper":"Pepper Patch"};
  const fieldName=names[field[1].trim()]; if(!fieldName)continue;
  const ack=await chrome.runtime.sendMessage({kind:"report",channel,jobId:job[1],level:rarity,fieldName,messageId:el.id,date});
  if(ack?.ok){seen.add(el.id);if(seen.size>1000)seen.delete(seen.values().next().value);}
 }
 }catch(e){console.warn("Red HQ bridge",e.message)}finally{busy=false}
},3000);
