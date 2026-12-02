// Only authenticated owner-report requests from the Sites worker can invoke RPCs.
const publicKey = {"key_ops":["verify"],"ext":true,"kty":"EC","x":"bFABC1I8LubR4CWDy4yi4HI-Mp-p01L-QHH-_OtsYLc","y":"gtR_MbEwvecbHG4k4qo2iOM18PWEzXiII4O0Dz_WLaY","crv":"P-256"};
import {validateEvent} from './validate-event.mjs';
Deno.serve(async req => {
  if(req.method !== 'POST') return new Response(null,{status:405});
  const timestamp = req.headers.get('x-qa-time') || '';
  if(!/^\d{13}$/.test(timestamp) || Math.abs(Date.now()-Number(timestamp))>60000) return new Response(null,{status:401});
  const reader=req.body?.getReader();
  if(!reader) return new Response(null,{status:400});
  let bytes=0; const chunks=[];
  while(true){const {value,done}=await reader.read();if(done)break;bytes+=value.length;
    if(bytes>24000){await reader.cancel();return new Response(null,{status:413});}chunks.push(value);}
  const body=await new Blob(chunks).text();
  try {
    const key=await crypto.subtle.importKey('jwk',publicKey,{name:'ECDSA',namedCurve:'P-256'},false,['verify']);
    const sig=Uint8Array.from(atob(req.headers.get('x-qa-signature')||''),c=>c.charCodeAt(0));
    if(!await crypto.subtle.verify({name:'ECDSA',hash:'SHA-256'},key,sig,new TextEncoder().encode(timestamp+'\n'+body)))return new Response(null,{status:401});
  } catch{return new Response(null,{status:401});}
  if(Deno.env.get('QA_ANALYTICS_PAUSED')==='true')return new Response(null,{status:503});
  let e;try{e=validateEvent(JSON.parse(body));}catch{}
  if(!e)return new Response(null,{status:400});
  const token=Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!;
  const res=await fetch(Deno.env.get('SUPABASE_URL')+'/rest/v1/rpc/qa_matrix_collect',{method:'POST',
    headers:{apikey:token,authorization:'Bearer '+token,'content-type':'application/json'},body:JSON.stringify({e})});
  if(!res.ok)return new Response(null,{status:503});
  return new Response(null,{status:await res.json()?204:429});
});
