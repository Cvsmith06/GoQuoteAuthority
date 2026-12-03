// Shared attribution rules. Never infer Facebook vs Instagram from fbclid alone.
export function platformSource(data = {}) {
  const source = String(data.utm_source || '').trim().toLowerCase();
  const aliases = { facebook: 'Facebook', fb: 'Facebook', instagram: 'Instagram', ig: 'Instagram',
    google: 'Google', google_ads: 'Google', adwords: 'Google', gmb: 'Google',
    bing: 'Bing', microsoft: 'Bing', tiktok: 'TikTok', linkedin: 'LinkedIn',
    youtube: 'YouTube', pinterest: 'Pinterest', twitter: 'X / Twitter', x: 'X / Twitter',
    email: 'Email', newsletter: 'Email', meta: 'Meta (unspecified)' };
  if (Object.hasOwn(aliases, source)) return aliases[source];
  if (source) return 'Other campaign';
  const host = String(data.referrer_host || '').toLowerCase().replace(/\.$/, '');
  const domain = base => host === base || host.endsWith('.' + base);
  if (domain('facebook.com') || domain('fb.com')) return 'Facebook';
  if (domain('instagram.com')) return 'Instagram';
  if (domain('google.com') || /^(?:www\.)?google\.(?:co\.uk|ca|com\.au|fr|de|co\.in)$/.test(host)) return 'Google';
  for (const [base, label] of [['bing.com','Bing'], ['tiktok.com','TikTok'], ['linkedin.com','LinkedIn'],
    ['youtube.com','YouTube'], ['pinterest.com','Pinterest'], ['t.co','X / Twitter'], ['twitter.com','X / Twitter'], ['x.com','X / Twitter']]) {
    if (domain(base)) return label;
  }
  if (data.google_click === true) return 'Google';
  if (data.meta_click === true) return 'Meta (unspecified)';
  if (host && !['goquoteauthority.com','www.goquoteauthority.com'].includes(host)) return 'Other referral';
  return 'Direct / unknown';
}

export function platformContext(href, referrer = '') {
  const url = new URL(href);
  let referrer_host = '';
  try { referrer_host = new URL(referrer).hostname; } catch {}
  return { utm_source: (url.searchParams.get('utm_source') || '').slice(0, 160), referrer_host,
    google_click: ['gclid','gbraid','wbraid'].some(key => url.searchParams.has(key)),
    meta_click: url.searchParams.has('fbclid') };
}
