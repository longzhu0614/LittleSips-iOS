begin;
create table if not exists public.family_diary (
 owner_id uuid not null references auth.users(id) on delete cascade,
 id text not null check(id ~ '^[A-Za-z0-9_-]{1,80}$'),occurred_at timestamptz not null,
 volume_ml integer not null check(volume_ml between 1 and 1000),
 source text not null check(source in ('manual','voice','widget','device','simulator')),
 note text not null default '' check(char_length(note)<=200),
 created_at timestamptz not null default now(),updated_at timestamptz not null default now(),
 revision bigint not null default 1,primary key(owner_id,id)
);
create index if not exists family_diary_time on public.family_diary(owner_id,occurred_at);
create table if not exists public.family_diary_versions (
 owner_id uuid primary key references auth.users(id) on delete cascade,generation bigint not null default 0
);
alter table public.family_diary enable row level security;
alter table public.family_diary_versions enable row level security;
drop policy if exists own_diary_read on public.family_diary;
create policy own_diary_read on public.family_diary for select to authenticated using((select auth.uid())=owner_id);
drop policy if exists own_diary_version on public.family_diary_versions;
create policy own_diary_version on public.family_diary_versions for select to authenticated using((select auth.uid())=owner_id);
revoke all on public.family_diary,public.family_diary_versions from anon,authenticated;
grant select on public.family_diary,public.family_diary_versions to authenticated;
create or replace function public.diary_snapshot() returns jsonb
language plpgsql security definer set search_path='' as $$
declare who uuid:=auth.uid();output jsonb;
begin
 if who is null then raise exception 'authentication required' using errcode='42501';end if;
 perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(who::text,0));
 select jsonb_build_object('status','ok','generation',coalesce((select generation from public.family_diary_versions where owner_id=who),0),
 'records',coalesce(jsonb_agg(jsonb_build_object('revision',revision,'feed',jsonb_build_object('id',id,'occurredAt',occurred_at,'volumeMl',volume_ml,'source',source,'note',note,'createdAt',created_at,'updatedAt',updated_at)) order by occurred_at desc),'[]'::jsonb))
 into output from public.family_diary where owner_id=who;return output;
end $$;
create or replace function public.diary_save(p_record jsonb,p_is_new boolean,p_revision bigint,p_allow_duplicate boolean default false) returns jsonb
language plpgsql security definer set search_path='' as $$
declare who uuid:=auth.uid();r public.family_diary;near public.family_diary;had boolean;at_time timestamptz;ml integer;record_id text;memo text;origin text;
begin
 if who is null then raise exception 'authentication required' using errcode='42501';end if;
 record_id:=p_record->>'id';memo:=coalesce(p_record->>'note','');origin:=p_record->>'source';
 if record_id is null or record_id !~ '^[A-Za-z0-9_-]{1,80}$' or char_length(memo)>200
 or jsonb_typeof(p_record->'volumeMl') is distinct from 'number' or (p_record->>'volumeMl') !~ '^[0-9]{1,4}$'
 or origin is null or origin not in('manual','voice','widget','device','simulator')
 or p_record->>'occurredAt' is null or (p_record->>'occurredAt') !~ '^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}(\.\d+)?(Z|[+-]\d{2}:\d{2})$'
 or p_is_new is null or p_allow_duplicate is null or p_revision is null or p_revision<0 then
 raise exception 'invalid record' using errcode='22023';end if;
 ml:=(p_record->>'volumeMl')::integer;at_time:=(p_record->>'occurredAt')::timestamptz;
 if ml not between 1 and 1000 or at_time<'2000-01-01T00:00:00Z'::timestamptz or at_time>now()+interval '60 seconds' then
 raise exception 'invalid amount or timestamp' using errcode='22023';end if;
 -- Serialize the duplicate check and insert across phones on this account.
 perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(who::text,0));
 select * into r from public.family_diary where owner_id=who and id=record_id;had:=found;
 if p_is_new then
  if had then
   if r.occurred_at=at_time and r.volume_ml=ml and r.note=memo and r.source=origin then return public.diary_snapshot();end if;
   return jsonb_build_object('status','conflict');
  end if;
  if not p_allow_duplicate then
   select * into near from public.family_diary where owner_id=who and occurred_at between at_time-interval '30 minutes' and at_time+interval '30 minutes'
   order by abs(extract(epoch from(occurred_at-at_time))) limit 1;
   if found then return jsonb_build_object('status','duplicate','duplicate',jsonb_build_object('id',near.id,'occurredAt',near.occurred_at,'volumeMl',near.volume_ml,'source',near.source,'note',near.note,'createdAt',near.created_at,'updatedAt',near.updated_at));end if;
  end if;
  insert into public.family_diary(owner_id,id,occurred_at,volume_ml,source,note) values(who,record_id,at_time,ml,origin,memo);
 else
  if not had or r.revision<>p_revision then return jsonb_build_object('status','conflict');end if;
  update public.family_diary set occurred_at=at_time,volume_ml=ml,note=memo,updated_at=now(),revision=revision+1 where owner_id=who and id=record_id;
 end if;
 insert into public.family_diary_versions(owner_id,generation) values(who,1) on conflict(owner_id) do update set generation=public.family_diary_versions.generation+1;
 return public.diary_snapshot();
end $$;
create or replace function public.diary_delete(p_id text,p_revision bigint) returns jsonb
language plpgsql security definer set search_path='' as $$
declare who uuid:=auth.uid();rev bigint;
begin
 if who is null then raise exception 'authentication required' using errcode='42501';end if;
 perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(who::text,0));
 select revision into rev from public.family_diary where owner_id=who and id=p_id;
 if not found then return public.diary_snapshot();end if;
 if rev is distinct from p_revision then return jsonb_build_object('status','conflict');end if;
 delete from public.family_diary where owner_id=who and id=p_id;
 insert into public.family_diary_versions(owner_id,generation) values(who,1) on conflict(owner_id) do update set generation=public.family_diary_versions.generation+1;
 return public.diary_snapshot();
end $$;
revoke all on function public.diary_snapshot(),public.diary_save(jsonb,boolean,bigint,boolean),public.diary_delete(text,bigint) from public,anon,authenticated;
grant execute on function public.diary_snapshot(),public.diary_save(jsonb,boolean,bigint,boolean),public.diary_delete(text,bigint) to authenticated;
commit;
