import {classifyTraffic} from './attribution.mjs';
// Collection is opt-in and disabled until a reviewed endpoint is supplied.
// Visit identifiers are page-scoped; no persistent cookies or cross-site IDs.
export function installCollector({endpoint,consent=false}={}) {
 if(!consent || !endpoint || !globalThis.crypto?.randomUUID) return ()=>{};
 const url=new URL(endpoint,location.origin);
 if(url.protocol!=='https:' || url.origin!==location.origin) throw new Error('Use an approved same-origin HTTPS collector');
 const visit_id=crypto.randomUUID();
 const attribution=classifyTraffic({search:location.search,referrer:document.referrer});
 const device=matchMedia('(max-width: 767px)').matches?'mobile':'desktop';
 const allowed=new Set(['page_view','form_start','step_complete','submit_attempt','submit_error','lead']);
 const send=({event,step})=>{
  if(!allowed.has(event))return;
  if(event==='step_complete'&&![1,2,3].includes(step))return;
  // Lead counts must be reconciled with server-confirmed submissions.
  const payload={event_id:crypto.randomUUID(),visit_id,event_name:event,step:event==='step_complete'?step:null,...attribution,device};
  fetch(url.href,{method:'POST',headers:{'Content-Type':'application/json'},body:JSON.stringify(payload),keepalive:true,credentials:'omit'}).catch(()=>{});
 };
 const listener=e=>send(e.detail||{});
 window.addEventListener('qa:analytics',listener);
 send({event:'page_view'});
 return ()=>window.removeEventListener('qa:analytics',listener);
}
