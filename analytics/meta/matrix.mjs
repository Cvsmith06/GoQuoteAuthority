import { platformSource } from './platform.js';

export function matrixPlatform(value) {
  const source = String(value || '').trim().toLowerCase().replace(/[ _-]+ads$/, '');
  const aliases = { 'meta (unspecified)': 'meta', 'x / twitter': 'twitter', 'microsoft advertising': 'microsoft' };
  const name = platformSource({ utm_source: aliases[source] || source });
  if (name === 'Meta (unspecified)') return 'Meta';
  return name === 'Other campaign' ? source : name;
}

function campaignExpenses(spend) {
  const campaigns = new Map();
  for (const entry of spend) {
    const platform = matrixPlatform(entry.platform);
    const campaign = String(entry.campaign_name || '').trim();
    const key = JSON.stringify([platform, entry.campaign_id || campaign.toLowerCase()]);
    if (!campaigns.has(key)) {
      campaigns.set(key, { platform, campaign_name: campaign, ...(entry.campaign_id ? {campaign_id:entry.campaign_id} : {}), spend: 0, impressions: 0, clicks: 0 });
    }
    const total = campaigns.get(key);
    total.spend = Math.round((total.spend + Number(entry.spend)) * 100) / 100;
    for (const field of ['impressions', 'clicks']) {
      total[field] = total[field] == null || entry[field] == null ? null : total[field] + Number(entry[field]);
    }
  }
  return [...campaigns.values()];
}

export function buildOwnerMatrix(leads, values, spend, funnel, traffic, overhead=null) {
  spend = campaignExpenses(spend);
  const records=new Map(values.map(v=>[v.lead_id,v]));
  const groups={source:new Map(),zip:new Map(),city:new Map(),agent:new Map(),campaign:new Map()};
  function fresh(name){return {name,leads:0,contacted:0,quoted:0,sold:0,qualified:0,invalid:0,duplicate:0,unreviewed:0,revenueEntries:0,costEntries:0,revenue:0,cost:0,minutes:0,timed:0};}
  const total=fresh('All customer leads');
  function add(row,lead,v){
    row.leads++; row.contacted+=Number(lead.contacted);row.quoted+=Number(lead.quoted);row.sold+=Number(lead.sold);
    row[v?.quality || 'unreviewed']++;
    if(v?.revenue!=null){row.revenue+=Number(v.revenue);row.revenueEntries++;}
    if(v?.direct_cost!=null){row.cost+=Number(v.direct_cost);row.costEntries++;}
    if(lead.firstContact!=null){row.minutes+=(lead.firstContact-lead.created_at)/60000;row.timed++;}
  }
  for(const lead of leads){
    const v=records.get(lead.id);add(total,lead,v);
    for(const [dim,map] of Object.entries(groups)){
      const key=lead[dim]||'Unattributed';if(!map.has(key))map.set(key,fresh(key));add(map.get(key),lead,v);
    }
  }
  const sum=(rows,key)=>rows.reduce((s,r)=>s+Number(r[key]||0),0);
  const ad=spend.length?sum(spend,'spend'):null;
  const ratio=(n,d)=>n!=null && d>0?n/d:null;
  const gross=total.revenueEntries===total.leads?total.revenue:null;
  const costs=total.costEntries===total.leads?total.cost:null;
  const afterAds=gross!=null && ad!=null?gross-ad:null;
  const contribution=afterAds!=null && costs!=null?afterAds-costs:null;
  const normalize=s=>String(s||'').trim().toLowerCase();
  for(const entry of spend){
    const channel=normalize(entry.platform), campaign=normalize(entry.campaign_name);
    const matched=leads.filter(lead=>{
      const tags=JSON.parse(lead.attribution || '{}'), source=normalize(matrixPlatform(lead.source));
      const paid=tags.google_click || /^(cpc|ppc|cpm|display|paid|paid[-_ ]?(social|search|media))$/i.test((tags.utm_medium || '').trim());
      const sameName=normalize(lead.campaign)===campaign;
      const uniqueName=spend.filter(x=>normalize(x.platform)===channel && normalize(x.campaign_name)===campaign).length===1;
      const match=entry.campaign_id && String(lead.campaign)===entry.campaign_id || sameName && uniqueName;
      return paid && match && (source===channel || channel==='meta' && ['facebook','instagram','meta'].includes(source));
    });
    entry.paidLeads=matched.length;entry.paidCpl=ratio(entry.spend,matched.length);
  }
  return {total,groups:Object.fromEntries(Object.entries(groups).map(([k,m])=>[k,[...m.values()].sort((a,b)=>b.leads-a.leads||a.name.localeCompare(b.name))])),
    traffic,spend,funnel,ad,cpl:ratio(ad,total.leads),qualifiedCpl:ratio(ad,total.qualified),gross,costs,afterAds,
    overhead,contribution,profit:contribution!=null && overhead!=null?contribution-overhead:null};
}
