-- Private storage. The RPC always takes the owner from the verified JWT.
begin;
create schema if not exists scarrlett;
revoke all on schema scarrlett from public, anon, authenticated;
create table scarrlett.clocks (
  owner uuid primary key references auth.users(id) on delete cascade,
  revision bigint not null default 0
);
create table scarrlett.items (
  owner uuid not null references scarrlett.clocks(owner) on delete cascade,
  key text not null, revision bigint not null, op uuid not null, value jsonb,
  primary key(owner,key), unique(owner,revision)
);
create table scarrlett.receipts (
  owner uuid not null references scarrlett.clocks(owner) on delete cascade,
  op uuid not null, primary key(owner,op)
);
alter table scarrlett.clocks enable row level security;
alter table scarrlett.items enable row level security;
alter table scarrlett.receipts enable row level security;
revoke all on all tables in schema scarrlett from public,anon,authenticated;
-- All direct reads and writes are denied. The only caller-controlled identifiers
-- are within one owner's namespace. The per-user lock serialises commit order.
create function scarrlett.sync_owner(since bigint, edits jsonb) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  uid uuid := auth.uid();
  rev bigint;
  item jsonb;
  k text;
  token uuid;
  oldrow scarrlett.items%rowtype;
  mismatches jsonb := '[]';
  page jsonb;
begin
  if uid is null or coalesce((auth.jwt()->>'is_anonymous')::boolean,false) then raise exception 'Authentication required'; end if;
  if since is null or since < 0 or edits is null or jsonb_typeof(edits)<>'array'
      or jsonb_array_length(edits)>100 or pg_column_size(edits)>8000000 then
    raise exception 'Invalid batch';
  end if;
  insert into scarrlett.clocks(owner) values(uid) on conflict do nothing;
  select revision into rev from scarrlett.clocks where owner=uid for update;
  if since>rev then raise exception 'Invalid cursor'; end if;
  for item in select * from jsonb_array_elements(edits) loop
    k:=item->>'key';token:=(item->>'op')::uuid;
    if token is null or k is null or length(k)>512 or k !~ '^(reaction\.|mix\.|entry\.|pin\.|styles$|offset\.|pref\.|history$|resume$)'
        or (item->>'base') is null or (item->>'base')::bigint<0 or pg_column_size(item)>1000000 then
      raise exception 'Invalid change';
    end if;
    if exists(select 1 from scarrlett.receipts where owner=uid and op=token) then continue; end if;
    select * into oldrow from scarrlett.items where owner=uid and key=k;
    if coalesce(oldrow.revision,0)<>(item->>'base')::bigint then
      if oldrow.key is null then raise exception 'Invalid revision'; end if;
      mismatches:=mismatches || jsonb_build_array(to_jsonb(oldrow)-'owner');
      continue;
    end if;
    rev:=rev+1;
    insert into scarrlett.items(owner,key,revision,op,value) values(uid,k,rev,token,item->'value')
      on conflict(owner,key) do update set revision=excluded.revision,op=excluded.op,value=excluded.value;
    insert into scarrlett.receipts(owner,op) values(uid,token);
  end loop;
  update scarrlett.clocks set revision=rev where owner=uid;
  select coalesce(jsonb_agg(to_jsonb(q) order by q.revision),'[]'::jsonb) into page
    from (select key,revision,op,value from scarrlett.items where owner=uid and revision>since order by revision limit 200) q;
  return jsonb_build_object('changes',page,'conflicts',mismatches);
end;
$$;
revoke all on function scarrlett.sync_owner(bigint,jsonb) from public,anon;
grant usage on schema scarrlett to authenticated;
grant execute on function scarrlett.sync_owner(bigint,jsonb) to authenticated;

create function public.scarrlett_sync_v1(since bigint,edits jsonb) returns jsonb
language sql security invoker set search_path = '' as $$
  select scarrlett.sync_owner(since,edits)
$$;
revoke all on function public.scarrlett_sync_v1(bigint,jsonb) from public,anon;
grant execute on function public.scarrlett_sync_v1(bigint,jsonb) to authenticated;
-- The API role has no table privileges, even for a direct database query.
-- RLS remains a second layer if a read grant is added in a later migration.
create policy own_clock on scarrlett.clocks for select to authenticated using (owner=(select auth.uid()));
create policy own_item on scarrlett.items for select to authenticated using (owner=(select auth.uid()));
create policy own_receipt on scarrlett.receipts for select to authenticated using (owner=(select auth.uid()));
commit;
