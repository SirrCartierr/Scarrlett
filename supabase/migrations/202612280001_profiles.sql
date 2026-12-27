-- Separate from library mutations so older clients can continue syncing.
create table scarrlett.profiles (
  owner uuid primary key references auth.users(id) on delete cascade,
  revision bigint not null default 1,
  label text not null check (length(label)<=512),
  avatar text not null check (length(avatar)<=400000)
);
alter table scarrlett.profiles enable row level security;
revoke all on scarrlett.profiles from public, anon, authenticated;

create function public.scarrlett_profile_v1(expected bigint default null, display_name text default null, photo text default null)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare who uuid := auth.uid(); current_row scarrlett.profiles; accepted boolean := true;
begin
  if who is null then raise exception 'Authentication required'; end if;
  if expected = 0 then
    insert into scarrlett.profiles(owner,label,avatar) values(who,display_name,photo)
      on conflict (owner) do nothing;
    accepted := found;
  elsif expected is not null then
    update scarrlett.profiles set label=display_name,avatar=photo,revision=revision+1
      where owner=who and revision=expected;
    accepted := found;
  end if;
  select * into current_row from scarrlett.profiles where owner=who;
  return jsonb_build_object('revision',coalesce(current_row.revision,0),'name',coalesce(current_row.label,''),
    'photo',coalesce(current_row.avatar,''),'accepted',accepted);
end $$;
revoke all on function public.scarrlett_profile_v1(bigint,text,text) from public, anon;
grant execute on function public.scarrlett_profile_v1(bigint,text,text) to authenticated;
