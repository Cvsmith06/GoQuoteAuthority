// Pure validation for the proposed analytics ingestion endpoint.
// Authentication/rate limiting and database insertion must be handled separately.
const events=new Set(['page_view','form_start','step_complete','submit_attempt','submit_error','lead']);
const sources=new Set(['facebook','instagram','meta','google','bing','tiktok','youtube','email','referral','direct','unknown','other']);
const media=new Set(['paid','organic','referral','email','direct','unknown','other']);
const devices=new Set(['mobile','desktop','tablet','unknown']);
const keys=new Set(['event_id','visit_id','event_name','step','source','medium','device']);
const uuid=/^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i;
export function validateEvent(value){
 if(!value||typeof value!=='object'||Array.isArray(value))return null;
 if(Object.keys(value).length!==keys.size||Object.keys(value).some(k=>!keys.has(k)))return null;
 const {event_id,visit_id,event_name,step,source,medium,device}=value;
 if(typeof event_id!=='string'||typeof visit_id!=='string'||!uuid.test(event_id)||!uuid.test(visit_id))return null;
 if(!events.has(event_name)||!sources.has(source)||!media.has(medium)||!devices.has(device))return null;
 if(event_name==='step_complete'?![1,2,3].includes(step):step!==null)return null;
 return {event_id,visit_id,event_name,step,source,medium,device};
}
// Browser-reported lead events are funnel signals only, not authoritative lead counts.
