-- Owner reporting for live Sites leads. Keys are opaque portal lead IDs.
create table if not exists quoteauthority.portal_lead_values (
 lead_id uuid primary key, quality text check(quality in ('qualified','invalid','duplicate')),
 revenue numeric(12,2) check(revenue >= 0), direct_cost numeric(12,2) check(direct_cost >= 0)
);
alter table quoteauthority.portal_lead_values enable row level security;
revoke all on quoteauthority.portal_lead_values from public, anon, authenticated;

create table if not exists quoteauthority.portal_operating_costs (
 expense_day date not null, category text not null, amount numeric(12,2) not null check (amount>=0),
 primary key(expense_day,category)
);
alter table quoteauthority.portal_operating_costs enable row level security;
revoke all on quoteauthority.portal_operating_costs from public,anon,authenticated;
create or replace function public.qa_matrix_set_overhead(d date,c text,amount numeric)
returns void language sql security definer set search_path='' as $$
 insert into quoteauthority.portal_operating_costs values(d,lower(trim(c)),amount)
 on conflict(expense_day,category) do update set amount=excluded.amount;
$$;
revoke all on function public.qa_matrix_set_overhead(date,text,numeric) from public,anon,authenticated;
grant execute on function public.qa_matrix_set_overhead(date,text,numeric) to service_role;
create or replace function public.qa_matrix_inputs(start_day date, end_day date)
returns jsonb language sql stable security definer set search_path = '' as $$
with bounds as (
 select start_day::timestamp at time zone 'America/Chicago' as a,
 end_day::timestamp at time zone 'America/Chicago' as b
), spend as (
 select platform,campaign_name,sum(spend) spend,case when count(clicks)=count(*) then sum(clicks) end clicks,case when count(impressions)=count(*) then sum(impressions) end impressions
 from quoteauthority.ad_spend where spend_date >= start_day and spend_date < end_day group by 1,2
), visits as (
 select visit_id,source,device,min(received_at) filter(where event_name='page_view') viewed,
 min(received_at) filter(where event_name='form_start') started,
 min(received_at) filter(where step=1) s1,min(received_at) filter(where step=2) s2,
 min(received_at) filter(where event_name='submit_attempt') attempted,
 min(received_at) filter(where event_name='lead') finished,
 bool_or(event_name='submit_error') failed
 from quoteauthority.website_events,bounds where received_at<b
 and visit_id in (select visit_id from quoteauthority.website_events where event_name='page_view' and received_at>=a and received_at<b)
 group by 1,2,3
), funnel as (
 select source,device,count(*) views,count(started) starts,count(s1) filter(where started is not null) coverage,
 count(s2) filter(where started is not null and s1 is not null) insurance,
 count(attempted) filter(where started is not null and s1 is not null and s2 is not null) attempts,
 count(finished) filter(where started is not null and s1 is not null and s2 is not null and attempted is not null) confirmations,
 count(*) filter(where failed) errors
 from visits where viewed is not null group by 1,2
)
select jsonb_build_object('fromMs',extract(epoch from a)*1000,'toMs',extract(epoch from b)*1000,
 'overhead',(select sum(amount) from quoteauthority.portal_operating_costs where expense_day>=start_day and expense_day<end_day),
 'spend',coalesce((select jsonb_agg(to_jsonb(s.*)) from spend as s),'[]'::jsonb),
 'funnel',coalesce((select jsonb_agg(to_jsonb(funnel)) from funnel),'[]'::jsonb))
from bounds where end_day>start_day and end_day-start_day<=366;
$$;
revoke all on function public.qa_matrix_inputs(date,date) from public,anon,authenticated;
grant execute on function public.qa_matrix_inputs(date,date) to service_role;

create or replace function public.qa_matrix_values(ids uuid[]) returns jsonb
language sql stable security definer set search_path='' as $$
 select coalesce(jsonb_agg(to_jsonb(v)), '[]'::jsonb) from quoteauthority.portal_lead_values v
 where v.lead_id=any(ids) and cardinality(ids)<=250;
$$;
revoke all on function public.qa_matrix_values(uuid[]) from public,anon,authenticated;
grant execute on function public.qa_matrix_values(uuid[]) to service_role;
create or replace function public.qa_matrix_set_value(id uuid,q text,r numeric,c numeric)
returns void language sql security definer set search_path='' as $$
 insert into quoteauthority.portal_lead_values (lead_id,quality,revenue,direct_cost) values (id,q,r,c)
 on conflict(lead_id) do update set quality=excluded.quality,revenue=excluded.revenue,direct_cost=excluded.direct_cost;
$$;
revoke all on function public.qa_matrix_set_value(uuid,text,numeric,numeric) from public,anon,authenticated;
grant execute on function public.qa_matrix_set_value(uuid,text,numeric,numeric) to service_role;
-- Re-entering a daily manual campaign total replaces that same manual row.
create or replace function public.qa_matrix_set_spend(d date,p text,c text,amount numeric,views integer,taps integer)
returns void language plpgsql security definer set search_path='' as $$
declare k uuid := md5('qa-manual-v1:'||d::text||':'||lower(trim(p))||':'||lower(trim(c)))::uuid;
begin
 if d is null or length(trim(p)) not between 1 and 80 or length(trim(c)) not between 1 and 120 or amount is null or amount<0 or views<0 or taps<0 then raise exception 'Invalid daily spend'; end if;
 insert into quoteauthority.ad_spend(id,spend_date,platform,campaign_name,spend,impressions,clicks)
 values(k,d,trim(p),trim(c),amount,views,taps)
 on conflict(id) do update set spend=excluded.spend, impressions=excluded.impressions, clicks=excluded.clicks;
end $$;
revoke all on function public.qa_matrix_set_spend(date,text,text,numeric,integer,integer) from public,anon,authenticated;
grant execute on function public.qa_matrix_set_spend(date,text,text,numeric,integer,integer) to service_role;
