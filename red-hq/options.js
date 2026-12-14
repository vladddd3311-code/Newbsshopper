const enabled=document.getElementById("enabled"),key=document.getElementById("key"),status=document.getElementById("status");
chrome.storage.local.get(["enabled","apiKey","lastStatus"]).then(c=>{enabled.checked=!!c.enabled;key.value=c.apiKey||"";status.textContent=c.lastStatus||"Not started"});
document.getElementById("save").onclick=async()=>{await chrome.storage.local.set({enabled:enabled.checked,apiKey:key.value});status.textContent="Saved"};
