-- Preserve the existing Meta account timezone and label it in reports.
create or replace function public.qa_meta_finish(job_id uuid,report_rows jsonb,account jsonb,error_code text) returns void
language plpgsql security definer set search_path='' as $$
declare job quoteauthority.meta_import_runs; r jsonb;
begin
 select * into job from quoteauthority.meta_import_runs where id=job_id for update;
 if job.id is null or job.status<>'running' or job.created_at<now()-interval '10 minutes' then raise exception 'Inactive import'; end if;
 if error_code is not null then
   update quoteauthority.meta_import_runs set status='error',finished_at=now(),error_code=case when qa_meta_finish.error_code ~ '^[a-z_]{1,40}$' then qa_meta_finish.error_code else 'import_error' end where id=job_id;
   return;
 end if;
 if account->>'id' is distinct from '1754179285682137' or account->>'currency' is distinct from 'USD' or not exists(select 1 from pg_catalog.pg_timezone_names where name=account->>'timezone') then raise exception 'Account mismatch'; end if;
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
 select md5('qa-meta-v1:1754179285682137:'||(item->>'day')||':'||(item->>'campaign_id'))::uuid,
 (item->>'day')::date,'Meta',item->>'campaign_id',item->>'campaign_name',(item->>'spend')::numeric,(item->>'impressions')::integer,(item->>'clicks')::integer,'meta','1754179285682137'
 from jsonb_array_elements(report_rows) item;
 insert into quoteauthority.meta_import_days(spend_date)
 select generate_series(job.start_day::timestamp,job.end_day::timestamp,interval '1 day')::date
 on conflict(spend_date) do update set imported_at=now();
 update quoteauthority.meta_connection set account_name=left(account->>'name',200),currency=account->>'currency',timezone=account->>'timezone',last_success=now() where account_id='1754179285682137';
 update quoteauthority.meta_import_runs set status='success',finished_at=now(),row_count=jsonb_array_length(report_rows),error_code=null where id=job_id;
end $$;
revoke all on function public.qa_meta_finish(uuid,jsonb,jsonb,text) from public,anon,authenticated;
grant execute on function public.qa_meta_finish(uuid,jsonb,jsonb,text) to service_role;

