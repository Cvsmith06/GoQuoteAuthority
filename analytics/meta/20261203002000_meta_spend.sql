-- Read-only Meta reporting, isolated from lead intake and notification delivery.
alter table quoteauthority.ad_spend add column if not exists import_source text not null default 'manual';
alter table quoteauthority.ad_spend add column if not exists import_account_id text;
create unique index if not exists qa_meta_spend_day_campaign on quoteauthority.ad_spend(import_account_id,spend_date,campaign_id) where import_source='meta';

create table quoteauthority.meta_import_runs (
 id uuid primary key default gen_random_uuid(), nonce_hash text not null,
 created_at timestamptz not null default now(), started_at timestamptz, finished_at timestamptz,
 status text not null check(status in ('queued','running','success','error')),
 start_day date not null, end_day date not null, error_code text, row_count integer,
 check(end_day>=start_day and end_day-start_day<=34)
);
create index qa_meta_runs_recent on quoteauthority.meta_import_runs(created_at desc);
create table quoteauthority.meta_import_days (
 spend_date date primary key, imported_at timestamptz not null default now()
);
create table quoteauthority.meta_connection (
 account_id text primary key check(account_id='1754179285682137'), account_name text,
 currency text, timezone text, last_success timestamptz,
 renew_by date not null default '2027-01-30'
);
insert into quoteauthority.meta_connection(account_id) values('1754179285682137');
alter table quoteauthority.meta_import_runs enable row level security;
alter table quoteauthority.meta_import_days enable row level security;
alter table quoteauthority.meta_connection enable row level security;
revoke all on quoteauthority.meta_import_runs,quoteauthority.meta_import_days,quoteauthority.meta_connection from public,anon,authenticated;

create function public.qa_meta_enqueue() returns jsonb
language plpgsql security definer set search_path='' as $$
declare secret text; job uuid; request_id bigint; today date := (now() at time zone 'America/Chicago')::date;
begin
 perform pg_advisory_xact_lock(741793,1);
 if exists(select 1 from quoteauthority.meta_import_runs where created_at>now()-interval '5 minutes') then return jsonb_build_object('queued',false); end if;
 update quoteauthority.meta_import_runs set status='error',error_code='interrupted',finished_at=now()
 where status in ('queued','running') and created_at<=now()-interval '10 minutes';
 if exists(select 1 from quoteauthority.meta_import_runs where status in ('queued','running')) then return jsonb_build_object('queued',false); end if;
 delete from quoteauthority.meta_import_runs where created_at<now()-interval '90 days';
 secret:=encode(extensions.gen_random_bytes(32),'hex');
 insert into quoteauthority.meta_import_runs(nonce_hash,status,start_day,end_day)
 values(encode(extensions.digest(secret,'sha256'),'hex'),'queued',today-35,today-1) returning id into job;
 select net.http_post(
   url:='https://xbvtbukcmysvfkwprjha.supabase.co/functions/v1/meta-ad-spend',
   headers:='{"Content-Type":"application/json"}'::jsonb,
   body:=jsonb_build_object('run_id',job,'nonce',secret),timeout_milliseconds:=120000
 ) into request_id;
 return jsonb_build_object('queued',true,'request_id',request_id);
end $$;
revoke all on function public.qa_meta_enqueue() from public,anon,authenticated;
grant execute on function public.qa_meta_enqueue() to service_role;

create function public.qa_meta_claim(job_id uuid,job_nonce text) returns jsonb
language sql security definer set search_path='' as $$
 with claimed as (
 update quoteauthority.meta_import_runs set status='running',started_at=now()
 where id=job_id and status='queued' and created_at>now()-interval '5 minutes'
 and nonce_hash=encode(extensions.digest(job_nonce,'sha256'),'hex')
 returning start_day,end_day
 ) select to_jsonb(claimed) from claimed;
$$;
revoke all on function public.qa_meta_claim(uuid,text) from public,anon,authenticated;
grant execute on function public.qa_meta_claim(uuid,text) to service_role;

create function public.qa_meta_finish(job_id uuid,report_rows jsonb,account jsonb,error_code text) returns void
language plpgsql security definer set search_path='' as $$
declare job quoteauthority.meta_import_runs; r jsonb;
begin
 select * into job from quoteauthority.meta_import_runs where id=job_id for update;
 if job.id is null or job.status<>'running' or job.created_at<now()-interval '10 minutes' then raise exception 'Inactive import'; end if;
 if error_code is not null then
   update quoteauthority.meta_import_runs set status='error',finished_at=now(),error_code=case when qa_meta_finish.error_code ~ '^[a-z_]{1,40}$' then qa_meta_finish.error_code else 'import_error' end where id=job_id;
   return;
 end if;
 if account->>'id' is distinct from '1754179285682137' or account->>'currency' is distinct from 'USD' or account->>'timezone' is distinct from 'America/Chicago' then raise exception 'Account mismatch'; end if;
 if report_rows is null or jsonb_typeof(report_rows)<>'array' or jsonb_array_length(report_rows)>20000 then raise exception 'Invalid report'; end if;
 for r in select value from jsonb_array_elements(report_rows) loop
   if r->>'day' is null or (r->>'day')::date not between job.start_day and job.end_day
      or r->>'campaign_id' is null or r->>'campaign_id' !~ '^[0-9]{1,30}$'
      or length(r->>'campaign_name') not between 1 and 1000 or r->>'campaign_name' is null
      or r->>'spend' is null or r->>'spend' !~ '^[0-9]+(\.[0-9]{1,2})?$' or (r->>'spend')::numeric>=1e9
      or r->>'impressions' is null or r->>'impressions' !~ '^[0-9]+$' or (r->>'impressions')::numeric>2147483647
      or r->>'clicks' is null or r->>'clicks' !~ '^[0-9]+$' or (r->>'clicks')::numeric>2147483647 then raise exception 'Invalid report row'; end if;
 end loop;
 -- Replace only this imported account/range, atomically after every page passes.
 delete from quoteauthority.ad_spend where import_source='meta' and import_account_id='1754179285682137' and spend_date between job.start_day and job.end_day;
 insert into quoteauthority.ad_spend(id,spend_date,platform,campaign_id,campaign_name,spend,impressions,clicks,import_source,import_account_id)
 select md5('qa-meta-v1:1754179285682137:'||(r->>'day')||':'||(r->>'campaign_id'))::uuid,
 (r->>'day')::date,'Meta',r->>'campaign_id',r->>'campaign_name',(r->>'spend')::numeric,(r->>'impressions')::integer,(r->>'clicks')::integer,'meta','1754179285682137'
 from jsonb_array_elements(report_rows) r;
 insert into quoteauthority.meta_import_days(spend_date)
 select generate_series(job.start_day::timestamp,job.end_day::timestamp,interval '1 day')::date
 on conflict(spend_date) do update set imported_at=now();
 update quoteauthority.meta_connection set account_name=left(account->>'name',200),currency=account->>'currency',timezone=account->>'timezone',last_success=now() where account_id='1754179285682137';
 update quoteauthority.meta_import_runs set status='success',finished_at=now(),row_count=jsonb_array_length(report_rows),error_code=null where id=job_id;
end $$;
revoke all on function public.qa_meta_finish(uuid,jsonb,jsonb,text) from public,anon,authenticated;
grant execute on function public.qa_meta_finish(uuid,jsonb,jsonb,text) to service_role;

-- Preserve manual entries, but prefer the complete imported account snapshot on
-- covered dates. A zero is recorded only after a successful complete API read.
create view quoteauthority.effective_ad_spend with (security_invoker=true) as
 select a.* from quoteauthority.ad_spend a
 where a.import_source='meta' or not (
   lower(trim(a.platform)) in ('meta','facebook','instagram','meta ads','facebook ads','instagram ads','meta (unspecified)')
   and exists(select 1 from quoteauthority.meta_import_days d where d.spend_date=a.spend_date)
 );
revoke all on quoteauthority.effective_ad_spend from public,anon,authenticated;

create function public.qa_meta_status(start_day date,end_day date) returns jsonb
language sql stable security definer set search_path='' as $$
 select to_jsonb(c)||jsonb_build_object(
 'run',(select jsonb_build_object('status',status,'created_at',created_at,'finished_at',finished_at,'error_code',error_code,'row_count',row_count) from quoteauthority.meta_import_runs order by created_at desc limit 1),
 'covered_days',(select count(*) from quoteauthority.meta_import_days where spend_date>=start_day and spend_date<end_day),
 'covered_through',(select max(spend_date) from quoteauthority.meta_import_days),
 'manual_rows_superseded',(select count(*) from quoteauthority.ad_spend a where a.import_source<>'meta' and a.spend_date>=start_day and a.spend_date<end_day and lower(trim(a.platform)) in ('meta','facebook','instagram','meta ads','facebook ads','instagram ads','meta (unspecified)') and exists(select 1 from quoteauthority.meta_import_days d where d.spend_date=a.spend_date))
 ) from quoteauthority.meta_connection c;
$$;
revoke all on function public.qa_meta_status(date,date) from public,anon,authenticated;
grant execute on function public.qa_meta_status(date,date) to service_role;

create or replace function public.qa_matrix_inputs(start_day date, end_day date)
returns jsonb language sql stable security definer set search_path = '' as $$
with bounds as (
 select start_day::timestamp at time zone 'America/Chicago' as a,
 end_day::timestamp at time zone 'America/Chicago' as b
), spend as (
 select platform,campaign_id,(array_agg(campaign_name order by spend_date desc))[1] campaign_name,sum(spend) spend,case when count(clicks)=count(*) then sum(clicks) end clicks,case when count(impressions)=count(*) then sum(impressions) end impressions
 from quoteauthority.effective_ad_spend where spend_date >= start_day and spend_date < end_day group by platform,campaign_id,case when campaign_id is null then campaign_name end
) , measured_spend as (
 select * from spend
 union all
 select 'Meta',null::text,'No campaign spend',0::numeric,0::bigint,0::bigint
 where not exists(select 1 from spend where lower(platform)='meta')
 and exists(select 1 from quoteauthority.meta_import_days where spend_date>=start_day and spend_date<end_day)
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
 'meta',public.qa_meta_status(start_day,end_day),
 'overhead',(select sum(amount) from quoteauthority.portal_operating_costs where expense_day>=start_day and expense_day<end_day),
 'spend',coalesce((select jsonb_agg(to_jsonb(s.*)) from measured_spend as s),'[]'::jsonb),
 'funnel',coalesce((select jsonb_agg(to_jsonb(funnel)) from funnel),'[]'::jsonb))
from bounds where end_day>start_day and end_day-start_day<=366;
$$;
revoke all on function public.qa_matrix_inputs(date,date) from public,anon,authenticated;
grant execute on function public.qa_matrix_inputs(date,date) to service_role;

