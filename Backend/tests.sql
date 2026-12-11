-- Run in a dedicated Supabase TEST project after schema.sql. All rows roll back.
begin;
insert into auth.users(id,email) values
 ('df860cc1-9675-428a-b046-efb4f8a5a257','family-a@example.invalid'),
 ('4eb213c1-c927-4195-ac63-06f3296b2ce1','family-b@example.invalid');
set local role authenticated;
select set_config('request.jwt.claim.sub','df860cc1-9675-428a-b046-efb4f8a5a257',true);
do $$
declare a jsonb:='{"id":"test-record-a","occurredAt":"2024-01-01T00:00:00Z","volumeMl":60,"source":"manual","note":""}';b jsonb;result jsonb;
begin
 result:=public.diary_save(a,true,0,false);
 if result->>'status'<>'ok' or jsonb_array_length(result->'records')<>1 then raise exception 'first insert failed';end if;
 result:=public.diary_save(a,true,0,false);
 if jsonb_array_length(result->'records')<>1 then raise exception 'retry duplicated record';end if;
 b:=a||'{"id":"test-record-b","volumeMl":90,"occurredAt":"2024-01-01T00:30:00Z"}';
 if public.diary_save(b,true,0,false)->>'status'<>'duplicate' then raise exception '30 minute duplicate not detected';end if;
 if jsonb_array_length(public.diary_snapshot()->'records')<>1 then raise exception 'unconfirmed row saved';end if;
 if public.diary_save(b,true,0,true)->>'status'<>'ok' then raise exception 'confirmation failed';end if;
 a:=a||'{"volumeMl":80}';
 if public.diary_save(a,false,1,false)->>'status'<>'ok' then raise exception 'edit failed';end if;
 if public.diary_save(a,false,1,false)->>'status'<>'conflict' then raise exception 'stale edit accepted';end if;
 if public.diary_delete('test-record-a',1)->>'status'<>'conflict' then raise exception 'stale delete accepted';end if;
 if public.diary_delete('test-record-a',2)->>'status'<>'ok' then raise exception 'delete failed';end if;
 if public.diary_save(a,false,2,false)->>'status'<>'conflict' then raise exception 'deleted row revived';end if;
end $$;
select set_config('request.jwt.claim.sub','4eb213c1-c927-4195-ac63-06f3296b2ce1',true);
do $$ begin
 if jsonb_array_length(public.diary_snapshot()->'records')<>0 then raise exception 'account data leaked';end if;
 if exists(select 1 from public.family_diary) then raise exception 'RLS bypass';end if;
end $$;
rollback;
