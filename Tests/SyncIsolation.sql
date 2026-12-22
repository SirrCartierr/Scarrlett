-- Isolated transaction. Both test users and all generated rows roll back.
begin;
do $test$
declare a uuid := gen_random_uuid(); b uuid := gen_random_uuid(); packet jsonb; page jsonb;
begin
 if has_function_privilege('anon','public.scarrlett_sync_v1(bigint,jsonb)','execute') then raise exception 'Guest access'; end if;
 if has_table_privilege('authenticated','scarrlett.items','select') then raise exception 'Direct access'; end if;
 insert into auth.users(id) values (a),(b);
 perform set_config('request.jwt.claims',jsonb_build_object('sub',a,'role','authenticated')::text,true);
 set local role authenticated;
 packet:=jsonb_build_array(jsonb_build_object('key','pref.look','op',gen_random_uuid(),'base',0,'value','{}'::jsonb));
 page:=public.scarrlett_sync_v1(0,packet);
 if (page#>>'{changes,0,revision}')::int is distinct from 1 then raise exception 'Initial write';end if;
 page:=public.scarrlett_sync_v1(1,packet);
 if jsonb_array_length(page->'changes')<>0 then raise exception 'Replay'; end if;
 page:=public.scarrlett_sync_v1(1,jsonb_set(packet,'{0,op}',to_jsonb(gen_random_uuid())));
 if jsonb_array_length(page->'conflicts')<>1 then raise exception 'Conflict'; end if;
 perform set_config('request.jwt.claims',jsonb_build_object('sub',b,'role','authenticated')::text,true);
 if jsonb_array_length(public.scarrlett_sync_v1(0,'[]')->'changes')<>0 then raise exception 'Isolation'; end if;
 page:=public.scarrlett_sync_v1(0,packet);
 if jsonb_array_length(page->'changes')<>1 then raise exception 'Second writer'; end if;
 page:=public.scarrlett_sync_v1(1,jsonb_build_array(jsonb_build_object('key','pref.look','op',gen_random_uuid(),'base',1)));
 if (page#>>'{changes,0,revision}')::int is distinct from 2 or page#>>'{changes,0,value}' is not null then raise exception 'Delete'; end if;
 reset role;
end $test$;
select 'isolation, guest denial, replay, conflict, deletion passed' as result;
rollback;
