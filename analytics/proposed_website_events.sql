-- Proposed migration; review and test before applying.
-- No direct browser access. Collector must validate and rate-limit requests.
begin;
create table if not exists quoteauthority.website_events (
 event_id uuid primary key,
 visit_id uuid not null,
 event_name text not null check (event_name in ('page_view','form_start','step_complete','submit_attempt','submit_error','lead')),
 step smallint,
 source text not null check (source in ('facebook','instagram','meta','google','bing','tiktok','youtube','email','referral','direct','unknown','other')),
 medium text not null check (medium in ('paid','organic','referral','email','direct','unknown','other')),
 device text not null check (device in ('mobile','desktop','tablet','unknown')),
 received_at timestamptz not null default now(),
 check ((event_name='step_complete' and step is not null and step between 1 and 3) or (event_name<>'step_complete' and step is null))
);
alter table quoteauthority.website_events enable row level security;
revoke all on quoteauthority.website_events from public, anon, authenticated;
grant select, insert, delete on quoteauthority.website_events to service_role;
create index if not exists website_events_received_idx on quoteauthority.website_events(received_at);
create index if not exists website_events_visit_idx on quoteauthority.website_events(visit_id);
create unique index if not exists website_events_once_idx on quoteauthority.website_events(visit_id,event_name,coalesce(step,0)) where event_name in ('page_view','form_start','step_complete','lead');
commit;
-- Retention, consent, bot protection, admin-only aggregation and server-confirmed
-- lead reconciliation must be implemented before enabling collection.
