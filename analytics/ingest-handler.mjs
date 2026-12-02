// Proposed server handler. Supply a server-only insert function and distributed rate limiter.
// Do not deploy until consent, origin, retention and abuse controls are reviewed.
import {validateEvent} from './validate-event.mjs';
export function makeHandler({origin,insert,allowRequest}){
 if(!origin||typeof insert!=='function'||typeof allowRequest!=='function')throw new Error('Missing required server controls');
 return async function handle(req){
  const reply=(status)=>new Response(null,{status,headers:{'Cache-Control':'no-store'}});
  if(req.method!=='POST')return reply(405);
  if(req.headers.get('origin')!==origin)return reply(403);
  if(!req.headers.get('content-type')?.startsWith('application/json'))return reply(415);
  try{
   if(!await allowRequest(req))return reply(429);
   const reader=req.body?.getReader();if(!reader)return reply(400);
   let bytes=0;const decoder=new TextDecoder();let body='';
   while(true){const {done,value}=await reader.read();if(done)break;bytes+=value.byteLength;if(bytes>2048){await reader.cancel();return reply(413)}body+=decoder.decode(value,{stream:true});}
   body+=decoder.decode();
   let parsed;try{parsed=JSON.parse(body)}catch{return reply(400)}
   const event=validateEvent(parsed);if(!event)return reply(400);
   await insert(event);return reply(204);
  }catch{return reply(503)}
 };
}
