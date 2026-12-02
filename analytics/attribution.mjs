// Pure source classification. No network requests, cookies or personal data.
export function classifyTraffic({search='',referrer=''}={}) {
 const p=new URLSearchParams(search);
 const s=(p.get('utm_source')||'').trim().toLowerCase();
 const m=(p.get('utm_medium')||'').trim().toLowerCase();
 const aliases={fb:'facebook',facebook:'facebook',ig:'instagram',instagram:'instagram',meta:'meta',google:'google',bing:'bing',microsoft:'bing',tiktok:'tiktok',youtube:'youtube',email:'email'};
 const medium=['cpc','ppc','paid','paid_social','paid_search','paid-social','paid-search','display','cpm'].includes(m)?'paid':m==='organic'?'organic':m==='email'?'email':m==='referral'?'referral':'unknown';
 if(s)return {source:aliases[s]||'other',medium};
 if(p.has('gclid')||p.has('gbraid')||p.has('wbraid'))return {source:'google',medium:'paid'};
 if(p.has('msclkid'))return {source:'bing',medium:'paid'};
 if(p.has('ttclid'))return {source:'tiktok',medium:'paid'};
 let host='';
 try{host=new URL(referrer).hostname.toLowerCase()}catch{}
 const domain=d=>host===d||host.endsWith('.'+d);
 if(domain('facebook.com')||domain('fb.com'))return {source:'facebook',medium:'unknown'};
 if(domain('instagram.com'))return {source:'instagram',medium:'unknown'};
 if(p.has('fbclid'))return {source:'meta',medium:'unknown'};
 if(domain('google.com'))return {source:'google',medium:'organic'};
 if(domain('bing.com'))return {source:'bing',medium:'organic'};
 if(domain('youtube.com'))return {source:'youtube',medium:'referral'};
 if(domain('tiktok.com'))return {source:'tiktok',medium:'unknown'};
 if(domain('goquoteauthority.com'))return {source:'unknown',medium:'unknown'};
 return host?{source:'referral',medium:'referral'}:{source:'direct',medium:'direct'};
}
