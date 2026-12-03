export const ACCOUNT = '1754179285682137';
export const VERSION = 'v27.0';
export class ImportError extends Error {
  constructor(code) { super(code); this.code = code; }
}
const fail = code => { throw new ImportError(code); };
const day = s => typeof s === 'string' && /^\d{4}-\d\d-\d\d$/.test(s) && Number.isFinite(Date.parse(s)) && new Date(s).toISOString().startsWith(s);
function integer(value) {
  if (!/^\d+$/.test(String(value)) || !Number.isSafeInteger(Number(value)) || Number(value) > 2147483647) fail('invalid_metrics');
  return Number(value);
}
export function normalizeRows(rows, start, end) {
  const keys = new Set();
  return rows.map(r => {
    if (r.account_id !== ACCOUNT || r.account_currency !== 'USD') fail('account_mismatch');
    if (!day(r.date_start) || r.date_start !== r.date_stop || r.date_start < start || r.date_start > end) fail('invalid_dates');
    if (!/^\d{1,30}$/.test(r.campaign_id) || typeof r.campaign_name !== 'string' || !r.campaign_name.trim() || r.campaign_name.length > 1000) fail('invalid_campaign');
    if (!/^\d+(\.\d{1,2})?$/.test(String(r.spend)) || Number(r.spend) >= 1e9) fail('invalid_metrics');
    const key = r.date_start + ':' + r.campaign_id;
    if (keys.has(key)) fail('duplicate_rows');
    keys.add(key);
    return {day:r.date_start,campaign_id:r.campaign_id,campaign_name:r.campaign_name,spend:Number(r.spend),impressions:integer(r.impressions),clicks:integer(r.clicks)};
  });
}
export async function importInsights(token, start, end, fetcher=fetch) {
  if (!token) fail('token_missing');
  if (!day(start) || !day(end) || end < start || Date.parse(end)-Date.parse(start)>34*86400000) fail('invalid_dates');
  const base = `https://graph.facebook.com/${VERSION}/act_${ACCOUNT}`;
  async function get(url) {
    let res;
    try { res = await fetcher(url, {headers:{Authorization:'Bearer '+token},redirect:'error',signal:AbortSignal.timeout(15000)}); }
    catch { fail('network_error'); }
    let data;
    try { data = await res.json(); } catch { fail('invalid_response'); }
    if (!res.ok || data.error) {
      const code = Number(data.error?.code);
      fail(code===190?'token_expired':code===10||code===200?'permission_denied':res.status===429||[4,17,32,613].includes(code)?'rate_limited':'meta_api_error');
    }
    return data;
  }
  const account = await get(base+'?fields=account_id,name,currency,timezone_name');
  if (account.account_id !== ACCOUNT || account.currency !== 'USD') fail('account_mismatch');
  let accountToday;
  try { accountToday = new Intl.DateTimeFormat('en-CA',{timeZone:account.timezone_name,year:'numeric',month:'2-digit',day:'2-digit'}).format(new Date()); }
  catch { fail('invalid_timezone'); }
  if (typeof account.timezone_name!=='string' || !account.timezone_name || end>=accountToday) fail('invalid_dates');
  const params = new URLSearchParams({fields:'account_id,account_currency,campaign_id,campaign_name,date_start,date_stop,spend,impressions,clicks',level:'campaign',time_increment:'1',time_range:JSON.stringify({since:start,until:end}),limit:'500'});
  let url = base+'/insights?'+params, rows = [];
  const cursors = new Set();
  for (let page=0;page<40;page++) {
    const data = await get(url);
    if (!Array.isArray(data.data)) fail('invalid_response');
    rows.push(...data.data);
    if (rows.length>20000) fail('report_too_large');
    if (!data.paging?.next) return {account:{id:ACCOUNT,name:String(account.name||'Quote Authority LLC').slice(0,200),currency:account.currency,timezone:account.timezone_name},rows:normalizeRows(rows,start,end)};
    // Never follow a token-bearing URL from a response. Rebuild only this account's
    // Insights URL using the opaque cursor, preserving the original report scope.
    const after = data.paging.cursors?.after;
    if (typeof after!=='string' || !after || after.length>4096 || cursors.has(after)) fail('invalid_pagination');
    const next = new URL(data.paging.next);
    if (next.origin!=='https://graph.facebook.com' || next.pathname!==`/${VERSION}/act_${ACCOUNT}/insights`) fail('invalid_pagination');
    cursors.add(after);params.set('after',after);url=base+'/insights?'+params;
  }
  fail('report_too_large');
}
