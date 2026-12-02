create or replace function public.qa_matrix_collect(e jsonb) returns boolean
language plpgsql security definer set search_path='' as $$
begin
 if not quoteauthority.reserve_analytics_event() then return false; end if;
 insert into quoteauthority.website_events(event_id,visit_id,event_name,step,source,medium,device)
 values((e->>'event_id')::uuid,(e->>'visit_id')::uuid,e->>'event_name',(e->>'step')::smallint,e->>'source',e->>'medium',e->>'device')
 on conflict do nothing;
 return true;
end $$;
revoke all on function public.qa_matrix_collect(jsonb) from public,anon,authenticated;
grant execute on function public.qa_matrix_collect(jsonb) to service_role;
select cron.schedule('qa-expire-website-events','14 7 * * *',$job$delete from quoteauthority.website_events where received_at<now()-interval '90 days'$job$);
