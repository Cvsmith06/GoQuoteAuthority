import test from 'node:test';
import assert from 'node:assert/strict';
import {ACCOUNT,VERSION,importInsights,normalizeRows} from './core.mjs';
import {buildOwnerMatrix} from './matrix.mjs';
const account={account_id:ACCOUNT,name:'Quote Authority LLC',currency:'USD',timezone_name:'America/Chicago'};
const row={account_id:ACCOUNT,account_currency:'USD',campaign_id:'101',campaign_name:'Bundle',date_start:'2025-12-01',date_stop:'2025-12-01',spend:'12.34',impressions:'100',clicks:'5'};
test('empty account produces verified zero rows, not an error',async()=>{
 const result=await importInsights('test','2025-11-01','2025-12-01',async u=>Response.json(String(u).includes('/insights')?{data:[]}:account));
 assert.equal(result.rows.length,0);assert.equal(result.account.id,ACCOUNT);
});
test('pagination rebuilds exact account scope; authorization never appears in URL',async()=>{
 const seen=[];
 const result=await importInsights('private-test','2025-12-01','2025-12-02',async (u,o)=>{
  seen.push(u);assert(!u.includes('private-test'));assert.equal(o.redirect,'error');assert.equal(o.headers.Authorization,'Bearer private-test');
  if(seen.length===1)return Response.json(account);
  if(seen.length===2)return Response.json({data:[row],paging:{next:`https://graph.facebook.com/${VERSION}/act_${ACCOUNT}/insights?access_token=should-not-copy`,cursors:{after:'NEXT'}}});
  assert.equal(new URL(u).searchParams.get('after'),'NEXT');assert.equal(new URL(u).searchParams.get('level'),'campaign');
  return Response.json({data:[{...row,date_start:'2025-12-02',date_stop:'2025-12-02',spend:'2.01'}]});
 });
 assert.equal(result.rows.reduce((s,r)=>s+Math.round(r.spend*100),0),1435);
});
test('invalid account, currency, metrics, duplicate rows and wrong-day totals fail closed',()=>{
 for(const bad of [{account_id:'395218891456626'},{account_currency:'EUR'},{spend:'-1'},{spend:'1.001'},{clicks:'NaN'},{impressions:'2147483648'},{date_stop:'2025-12-02'}]){
  assert.throws(()=>normalizeRows([{...row,...bad}],'2025-12-01','2025-12-01'));
 }
 assert.throws(()=>normalizeRows([row,row],'2025-12-01','2025-12-01'),/duplicate_rows/);
});
test('permission and token failures have sanitized errors, never fake zeros',async()=>{
 await assert.rejects(importInsights('private-test','2025-12-01','2025-12-01',async()=>Response.json({error:{code:190,message:'private-test'}},{status:400})),{message:'token_expired'});
 const pacific=await importInsights('private-test','2025-12-01','2025-12-01',async u=>Response.json(String(u).includes('/insights')?{data:[]}:{...account,timezone_name:'America/Los_Angeles'}));
 assert.equal(pacific.account.timezone,'America/Los_Angeles');
});
test('hostile pagination cannot receive token or commit a partial report',async()=>{
 let calls=0;
 await assert.rejects(importInsights('private-test','2025-12-01','2025-12-01',async()=>Response.json(++calls===1?account:{data:[row],paging:{next:'https://evil.example/steal',cursors:{after:'x'}}})),/invalid_pagination/);
 assert.equal(calls,2);
});
test('campaign IDs survive renaming and ambiguous names cannot double count paid leads',()=>{
 const leads=[{id:'a',campaign:'101',source:'Facebook',attribution:'{"utm_medium":"paid_social"}'},{id:'b',campaign:'Bundle',source:'Instagram',attribution:'{"utm_medium":"paid_social"}'}];
 const spend=[{platform:'Meta',campaign_id:'101',campaign_name:'Bundle',spend:20},{platform:'Meta',campaign_id:'102',campaign_name:'Bundle',spend:30}];
 const r=buildOwnerMatrix(leads,[],spend,[],[]);
 assert.equal(r.ad,50);assert.deepEqual(r.spend.map(x=>x.paidLeads),[1,0]);assert.equal(r.spend[0].paidCpl,20);
});
