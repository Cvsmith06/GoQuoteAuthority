import {importInsights,ImportError} from './core.mjs';
// A short-lived, one-use job nonce is issued by the private Postgres scheduler.
// No Meta credential or Supabase service key is put into the HTTP job queue.
Deno.serve(async req => {
  const response=(status:number,data:unknown)=>Response.json(data,{status,headers:{'Cache-Control':'no-store'}});
  if(req.method!=='POST')return response(405,{error:'POST required'});
  const reader=req.body?.getReader();if(!reader)return response(400,{error:'Invalid job'});
  const parts:Uint8Array[]=[];let size=0;
  while(true){const {value,done}=await reader.read();if(done)break;size+=value.length;if(size>1024){await reader.cancel();return response(413,{error:'Invalid job'});}parts.push(value);}
  let input;
  try{input=JSON.parse(await new Blob(parts).text());}catch{return response(400,{error:'Invalid job'});}
  if(!/^[0-9a-f-]{36}$/.test(input.run_id||'')||!/^[0-9a-f]{64}$/.test(input.nonce||''))return response(401,{error:'Unauthorized'});
  const service=Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!;
  async function rpc(name:string,args:unknown){
    const res=await fetch(Deno.env.get('SUPABASE_URL')+'/rest/v1/rpc/'+name,{method:'POST',headers:{apikey:service,Authorization:'Bearer '+service,'Content-Type':'application/json'},body:JSON.stringify(args),signal:AbortSignal.timeout(20000)});
    if(!res.ok)throw new Error('database_error');
    return res.status===204?null:await res.json();
  }
  let job;
  try{job=await rpc('qa_meta_claim',{job_id:input.run_id,job_nonce:input.nonce});}catch{return response(503,{error:'Database unavailable'});}
  if(!job)return response(401,{error:'Unauthorized or expired job'});
  try{
    const report=await importInsights(Deno.env.get('META_ADS_READ_TOKEN'),job.start_day,job.end_day);
    await rpc('qa_meta_finish',{job_id:input.run_id,report_rows:report.rows,account:report.account,error_code:null});
    return response(200,{synced:true,rows:report.rows.length});
  }catch(e){
    const code=e instanceof ImportError?e.code:'database_error';
    try{await rpc('qa_meta_finish',{job_id:input.run_id,report_rows:[],account:null,error_code:code});}catch{/* The next job marks an interrupted run; never log credentials or API bodies. */}
    return response(502,{synced:false,error:code});
  }
});
