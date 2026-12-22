-- Disposable pagination test. All rows are rolled back.
begin;
do $test$
declare u uuid := gen_random_uuid(); packet jsonb; page jsonb; i integer; lastrev bigint;
begin
 insert into auth.users(id) values (u);
 perform set_config('request.jwt.claims',jsonb_build_object('sub',u,'role','authenticated')::text,true);
 set local role authenticated;
 for i in 0..2 loop
   select jsonb_agg(jsonb_build_object('key','mix.' || id::text,'base',0,'op',gen_random_uuid(),'value',jsonb_build_object('mix',jsonb_build_object('_0',jsonb_build_object('id',id,'name','Test '||n,'created',1))))) into packet
   from (select n,gen_random_uuid() id from generate_series(100*i+1,least(100*i+100,251)) n) input;
   page:=public.scarrlett_sync_v1(0,packet);
 end loop;
 if jsonb_array_length(page->'changes') <> 200 then raise exception 'paging limit'; end if;
 lastrev:=(page#>>'{changes,199,revision}')::bigint;
 if lastrev<>200 then raise exception 'page cursor'; end if;
 page:=public.scarrlett_sync_v1(lastrev,packet);
 if jsonb_array_length(page->'changes')<>51 or jsonb_array_length(page->'conflicts')<>0 then raise exception 'replayed page'; end if;
 if jsonb_array_length(public.scarrlett_sync_v1(251,'[]')->'changes')<>0 then raise exception 'final cursor'; end if;
 reset role;
end $test$;
select '251 records, two pages and replay passed' as result;
rollback;
