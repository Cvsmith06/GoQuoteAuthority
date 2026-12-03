-- Execute as an administrative transaction. Every fixture and change is rolled back.
begin;
do $$
declare j uuid; j2 uuid; j3 uuid; payload jsonb; result jsonb; prior numeric;
 acct jsonb := '{"id":"1754179285682137","name":"QA transaction test","currency":"USD","timezone":"America/Los_Angeles"}';
begin
 if exists(select 1 from quoteauthority.ad_spend where spend_date='2020-01-01') then raise exception 'Fixture date occupied'; end if;
 if has_function_privilege('anon','public.qa_meta_enqueue()','execute') or has_function_privilege('authenticated','public.qa_meta_finish(uuid,jsonb,jsonb,text)','execute') then raise exception 'Excess RPC privileges'; end if;
 insert into quoteauthority.meta_import_runs(nonce_hash,status,start_day,end_day)
 values(encode(extensions.digest('transaction-nonce','sha256'),'hex'),'queued','2020-01-01','2020-01-01') returning id into j;
 if public.qa_meta_claim(j,'wrong') is not null then raise exception 'Wrong nonce accepted'; end if;
 if public.qa_meta_claim(j,'transaction-nonce') is null then raise exception 'Correct nonce rejected'; end if;
 if public.qa_meta_claim(j,'transaction-nonce') is not null then raise exception 'Replay accepted'; end if;
 perform public.qa_matrix_set_spend('2020-01-01','Meta','Bundle',99,1000,10);
 perform public.qa_matrix_set_spend('2020-01-01','Google','Search',7,700,7);
 payload := '[{"day":"2020-01-01","campaign_id":"101","campaign_name":"Bundle","spend":12.34,"impressions":100,"clicks":5}]';
 perform public.qa_meta_finish(j,payload,acct,null);
 result := public.qa_matrix_inputs('2020-01-01','2020-01-02');
 select sum((value->>'spend')::numeric) into prior from jsonb_array_elements(result->'spend');
 if prior<>19.34 or (result#>>'{meta,manual_rows_superseded}')::int<>1 then raise exception 'Manual overlap or total incorrect'; end if;
 insert into quoteauthority.meta_import_runs(nonce_hash,status,start_day,end_day) values('test','running','2020-01-01','2020-01-01') returning id into j2;
 perform public.qa_meta_finish(j2,payload,acct,null);
 if (select count(*) from quoteauthority.ad_spend where spend_date='2020-01-01' and import_source='meta')<>1 then raise exception 'Duplicate imported spend'; end if;
 insert into quoteauthority.meta_import_runs(nonce_hash,status,start_day,end_day) values('test','running','2020-01-01','2020-01-01') returning id into j3;
 begin
   perform public.qa_meta_finish(j3,payload||payload,acct,null);
   raise exception 'Duplicate report unexpectedly accepted';
 exception when unique_violation then null;
 end;
 if (select sum(spend) from quoteauthority.ad_spend where spend_date='2020-01-01' and import_source='meta')<>12.34 then raise exception 'Invalid report destroyed prior spend'; end if;
 -- Empty successful API snapshots clear corrected imported costs, preserve manual
 -- originals, and expose a verified zero rather than an unknown dash.
 perform public.qa_meta_finish(j3,'[]',acct,null);
 result:=public.qa_matrix_inputs('2020-01-01','2020-01-02');
 select sum((value->>'spend')::numeric) into prior from jsonb_array_elements(result->'spend');
 if prior<>7 or (select count(*) from jsonb_array_elements(result->'spend') v where v->>'platform'='Meta' and (v->>'spend')::numeric=0)<>1 then raise exception 'Zero-spend coverage incorrect'; end if;
 if (select sum(spend) from quoteauthority.ad_spend where spend_date='2020-01-01' and import_source='manual')<>106 then raise exception 'Manual originals modified'; end if;
end $$;
rollback;
select 'PASS: one-use authorization, permissions, overlap, totals, repeat imports, atomic rollback, and verified zero coverage' as result;
