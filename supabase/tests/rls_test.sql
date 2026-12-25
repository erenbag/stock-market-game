-- Who may touch the cloud copy of a ledger, tested with real roles and JWT claims.
-- Run: npx supabase@3.8.0 test db
-- Player A is a0000000-…-01, player B is b0000000-…-02. Everything is rolled back.
begin;
select plan(58);

-- The three helpers do what PostgREST does for a request: set the claims, then the role.
create function pg_temp.sign_in(player uuid) returns void language plpgsql as $$
begin
  perform set_config('request.jwt.claims',
    json_build_object('sub', player, 'role', 'authenticated')::text, true);
  perform set_config('role', 'authenticated', true);
end $$;
create function pg_temp.visit(visitor text) returns void language plpgsql as $$
begin
  perform set_config('request.jwt.claims', json_build_object('role', visitor)::text, true);
  perform set_config('role', visitor, true);
end $$;
-- Rows a statement really touched: an update that RLS filters reports no error.
create function pg_temp.touched(statement text) returns bigint language plpgsql as $$
declare
  n bigint;
begin
  execute statement;
  get diagnostics n = row_count;
  return n;
end $$;

insert into auth.users (id, email) values
  ('a0000000-0000-4000-8000-000000000001', 'a@example.test'),
  ('b0000000-0000-4000-8000-000000000002', 'b@example.test');
insert into auth.identities (provider_id, user_id, provider, identity_data) values
  ('a', 'a0000000-0000-4000-8000-000000000001', 'google', '{"sub": "a"}'),
  ('b', 'b0000000-0000-4000-8000-000000000002', 'google', '{"sub": "b"}');

-- 1. What exists in `public` -------------------------------------------------------------

select is_empty(
  $$ select c.relname from pg_catalog.pg_class c
     where c.relnamespace = 'public'::regnamespace and c.relkind in ('r', 'p')
       and not c.relrowsecurity $$,
  'every table in public has row level security on');
select is_empty(
  $$ select c.relname from pg_catalog.pg_class c
     where c.relnamespace = 'public'::regnamespace and c.relkind in ('v', 'm', 'f') $$,
  'no view or foreign table in public: they would go around row level security');
select results_eq(
  $$ select c.relname::text collate "default" from pg_catalog.pg_class c
     where c.relnamespace = 'public'::regnamespace and c.relkind in ('r', 'p') $$,
  array['progress_copies'],
  'the only table is progress_copies');
select columns_are('public', 'progress_copies',
  array['user_id', 'version', 'ledger_schema', 'market_marker', 'ledger_gz', 'updated_at'],
  'no column for a name, a photo or a device');

-- Reads the access list itself, so that TRUNCATE, TRIGGER, REFERENCES and MAINTAIN count too.
select results_eq(
  $$ select (coalesce(r.rolname, 'public') || ' ' || a.privilege_type) collate "default"
     from pg_catalog.pg_class c
     cross join lateral aclexplode(c.relacl) a
     left join pg_catalog.pg_roles r on r.oid = a.grantee
     where c.oid = 'public.progress_copies'::regclass and a.grantee <> c.relowner
     order by 1 $$,
  array['authenticated INSERT', 'authenticated SELECT', 'authenticated UPDATE'],
  'only a signed-in player has rights on the table: read, insert, update');
select is_empty(
  $$ select attname from pg_catalog.pg_attribute
     where attrelid = 'public.progress_copies'::regclass and attacl is not null $$,
  'no extra rights on single columns');
select results_eq(
  $$ select (p.proname || ' ' || coalesce(r.rolname, 'public')) collate "default"
     from pg_catalog.pg_proc p
     cross join lateral aclexplode(coalesce(p.proacl, acldefault('f', p.proowner))) a
     left join pg_catalog.pg_roles r on r.oid = a.grantee
     where p.pronamespace = 'public'::regnamespace and a.grantee <> p.proowner
     order by 1 $$,
  array['delete_my_account authenticated'],
  'the only function an API role can run is delete_my_account, and only a signed-in player');
select is_empty(
  $$ select proname from pg_catalog.pg_proc
     where pronamespace = 'public'::regnamespace
       and not coalesce(proconfig, '{}') @> array['search_path=""'] $$,
  'every function in public has an empty search path');
select results_eq(
  $$ select proname::text collate "default" from pg_catalog.pg_proc
     where pronamespace = 'public'::regnamespace and prosecdef $$,
  array['delete_my_account'],
  'delete_my_account is the only function that runs with the rights of its owner');

-- 2. The owner's own copy, and the version -----------------------------------------------

select pg_temp.sign_in('a0000000-0000-4000-8000-000000000001');
select is(current_user::text, 'authenticated', 'the role is really switched');
select throws_ok(
  $$ insert into public.progress_copies (user_id, version, ledger_schema, ledger_gz)
     values ('a0000000-0000-4000-8000-000000000001', 2, 2, '\x1f8b01') $$,
  'P0001', 'the first version must be 1 but is 2', 'a first copy cannot start at version 2');
select throws_ok(
  $$ insert into public.progress_copies (user_id, version, ledger_schema, ledger_gz)
     values ('a0000000-0000-4000-8000-000000000001', 0, 2, '\x1f8b01') $$,
  'P0001', 'the first version must be 1 but is 0', 'nor at version 0');
select lives_ok(
  $$ insert into public.progress_copies
       (user_id, version, ledger_schema, market_marker, ledger_gz, updated_at)
     values ('a0000000-0000-4000-8000-000000000001', 1, 2, 'market-1', '\x1f8ba1',
             '2001-01-01T00:00:00Z') $$,
  'A stores a first copy');
select results_eq(
  $$ select version, ledger_schema, market_marker, ledger_gz from public.progress_copies $$,
  $$ values (1::bigint, 2, 'market-1', '\x1f8ba1'::bytea) $$,
  'A reads it back');
select is((select updated_at from public.progress_copies), now(),
  'the time of an insert is the server''s, not the one the client sent');
select is(pg_temp.touched(
  $$ update public.progress_copies set version = 2, ledger_gz = '\x1f8ba2',
       updated_at = '2001-01-01T00:00:00Z' where version = 1 $$), 1::bigint,
  'version 1 becomes 2');
select is((select updated_at from public.progress_copies), now(),
  'the time of an update is the server''s too');
select is(pg_temp.touched(
  $$ update public.progress_copies set version = 3 where version = 2 $$), 1::bigint,
  'version 2 becomes 3');
select is(pg_temp.touched(
  $$ update public.progress_copies set version = 4 where version = 3 $$), 1::bigint,
  'version 3 becomes 4');
select throws_ok(
  $$ update public.progress_copies set version = 6 where version = 4 $$,
  'P0001', 'version must be 5 but is 6', 'a version cannot be skipped');
select throws_ok(
  $$ update public.progress_copies set version = 4, ledger_gz = '\x1f8bff' where version = 4 $$,
  'P0001', 'version must be 5 but is 4', 'a copy cannot change under the same version');
select throws_ok(
  $$ update public.progress_copies set version = 3 where version = 4 $$,
  'P0001', 'version must be 5 but is 3', 'a version cannot go back');
select throws_ok(
  $$ update public.progress_copies set version = null where version = 4 $$,
  'P0001', 'version must be 5 but is <NULL>', 'a version cannot be null');
select throws_ok(
  $$ insert into public.progress_copies (user_id, version, ledger_schema, ledger_gz)
     values ('a0000000-0000-4000-8000-000000000001', 5, 2, '\x1f8bff')
     on conflict (user_id) do update
       set version = excluded.version, ledger_gz = excluded.ledger_gz $$,
  'P0001', 'the first version must be 1 but is 5',
  'an upsert cannot replace a copy without knowing its version');
select throws_ok(
  $$ insert into public.progress_copies (user_id, version, ledger_schema, ledger_gz)
     values ('a0000000-0000-4000-8000-000000000001', 1, 2, '\x1f8bff') $$,
  '23505', null, 'the first upload of a second phone is refused');
select throws_ok(
  $$ update public.progress_copies set version = 5, ledger_schema = 0 $$,
  '23514', null, 'a ledger schema below 1 is refused');
select throws_ok(
  $$ update public.progress_copies set version = 5, ledger_gz = null $$,
  '23502', null, 'a copy without a ledger is refused');

-- 3. Size and form of the ledger ---------------------------------------------------------------------------

select lives_ok(
  $$ update public.progress_copies set version = 5,
       ledger_gz = '\x1f8b'::bytea || convert_to(repeat('x', 2097150), 'UTF8') $$,
  'a ledger of exactly 2 MiB fits');
select throws_ok(
  $$ update public.progress_copies set version = 6,
       ledger_gz = '\x1f8b'::bytea || convert_to(repeat('x', 2097151), 'UTF8') $$,
  '23514',
  'new row for relation "progress_copies" violates check constraint "progress_copies_ledger_gz_check"',
  'one byte more is refused');
-- Two ways a client can send the bytes wrongly in JSON; both arrive as text, not as gzip.
select throws_ok(
  $$ update public.progress_copies set version = 6, ledger_gz = j.ledger_gz
     from json_to_record('{"ledger_gz": "H4sIAAAAAAAA"}') as j(ledger_gz bytea) $$,
  '23514',
  'new row for relation "progress_copies" violates check constraint "ledger_gz_is_gzip"',
  'base64 text is refused');
select throws_ok(
  $$ update public.progress_copies set version = 6, ledger_gz = j.ledger_gz
     from json_to_record('{"ledger_gz": [31, 139, 8, 0]}') as j(ledger_gz bytea) $$,
  '23514',
  'new row for relation "progress_copies" violates check constraint "ledger_gz_is_gzip"',
  'a JSON array of numbers is refused');
select lives_ok(
  $$ update public.progress_copies set version = 6, market_marker = repeat('x', 1024) $$,
  'a market marker of 1024 bytes fits');
select throws_ok(
  $$ update public.progress_copies set version = 7, market_marker = repeat('x', 1025) $$,
  '23514', null, 'the marker is no way around the size limit');

-- 4. Another player --------------------------------------------------------------------------

select pg_temp.sign_in('b0000000-0000-4000-8000-000000000002');
select is_empty($$ select user_id from public.progress_copies $$, 'B does not see A''s copy');
select throws_ok(
  $$ insert into public.progress_copies (user_id, version, ledger_schema, ledger_gz)
     values ('a0000000-0000-4000-8000-000000000001', 1, 2, '\x1f8bff') $$,
  '42501', 'new row violates row-level security policy for table "progress_copies"',
  'B cannot insert in A''s name');
select lives_ok(
  $$ insert into public.progress_copies (user_id, version, ledger_schema, ledger_gz)
     values ('b0000000-0000-4000-8000-000000000002', 1, 2, '\x1f8bb1') $$,
  'B stores a copy of their own');

select pg_temp.sign_in('a0000000-0000-4000-8000-000000000001');
select is_empty(
  $$ select 1 from public.progress_copies
     where user_id = 'b0000000-0000-4000-8000-000000000002' $$,
  'A reads 0 rows of B');
select is(pg_temp.touched(
  $$ update public.progress_copies set version = 2, ledger_gz = '\x1f8bff'
     where user_id = 'b0000000-0000-4000-8000-000000000002' $$), 0::bigint,
  'A updates 0 rows of B');
select throws_ok(
  $$ update public.progress_copies set version = 7,
       user_id = 'b0000000-0000-4000-8000-000000000002'
     where user_id = 'a0000000-0000-4000-8000-000000000001' $$,
  '42501', 'new row violates row-level security policy for table "progress_copies"',
  'A cannot give their copy to B');
select throws_ok($$ delete from public.progress_copies $$,
  '42501', 'permission denied for table progress_copies',
  'A cannot delete a copy, not even their own, without deleting the account');
select throws_ok($$ truncate public.progress_copies $$,
  '42501', 'permission denied for table progress_copies',
  'A cannot empty the table: TRUNCATE does not ask row level security');

-- 5. Visitors without an account, and the secret key -------------------------------------------

select pg_temp.visit('anon');
select is(current_user::text, 'anon', 'the role is really switched to anon');
select throws_ok($$ select 1 from public.progress_copies $$,
  '42501', 'permission denied for table progress_copies', 'anon cannot read');
select throws_ok(
  $$ insert into public.progress_copies (user_id, version, ledger_schema, ledger_gz)
     values ('a0000000-0000-4000-8000-000000000001', 1, 2, '\x1f8bff') $$,
  '42501', 'permission denied for table progress_copies', 'anon cannot insert');
select throws_ok($$ update public.progress_copies set version = 7 $$,
  '42501', 'permission denied for table progress_copies', 'anon cannot update');
select throws_ok($$ delete from public.progress_copies $$,
  '42501', 'permission denied for table progress_copies', 'anon cannot delete');
select throws_ok($$ truncate public.progress_copies $$,
  '42501', 'permission denied for table progress_copies', 'anon cannot truncate');
select throws_ok($$ select public.delete_my_account() $$,
  '42501', 'permission denied for function delete_my_account',
  'anon cannot call delete_my_account');

select pg_temp.visit('service_role');
select throws_ok($$ select 1 from public.progress_copies $$,
  '42501', 'permission denied for table progress_copies',
  'a leaked secret key does not open the ledgers');

-- 6. Deleting the account ------------------------------------------------------------------------

-- An operator that calls every pair of ids equal. If delete_my_account() looked names up on
-- the caller's search path, A's call would delete every player.
reset role;
create schema decoy;
grant usage on schema decoy to authenticated;
create function decoy.always(uuid, uuid) returns boolean language sql immutable
  as 'select true';
create operator decoy.= (leftarg = uuid, rightarg = uuid, function = decoy.always);

select pg_temp.sign_in('a0000000-0000-4000-8000-000000000001');
set local search_path = decoy, pg_catalog;
select public.delete_my_account();
reset role;
set local search_path = public, extensions;

select is((select count(*) from auth.users
  where id = 'a0000000-0000-4000-8000-000000000001'), 0::bigint, 'A is gone');
select is((select count(*) from auth.identities
  where user_id = 'a0000000-0000-4000-8000-000000000001'), 0::bigint,
  'A''s Google identity is gone');
select is((select count(*) from public.progress_copies
  where user_id = 'a0000000-0000-4000-8000-000000000001'), 0::bigint, 'A''s copy is gone');
select is((select count(*) from auth.users
  where id = 'b0000000-0000-4000-8000-000000000002'), 1::bigint, 'B is still there');
select is((select count(*) from auth.identities
  where user_id = 'b0000000-0000-4000-8000-000000000002'), 1::bigint,
  'B''s identity is still there');
select is((select count(*) from public.progress_copies
  where user_id = 'b0000000-0000-4000-8000-000000000002'), 1::bigint,
  'B''s copy is still there');

-- A's token stays valid until it expires, up to an hour after the account is gone.
select pg_temp.sign_in('a0000000-0000-4000-8000-000000000001');
select throws_ok(
  $$ insert into public.progress_copies (user_id, version, ledger_schema, ledger_gz)
     values ('a0000000-0000-4000-8000-000000000001', 1, 2, '\x1f8bff') $$,
  '23503', null, 'the old session of a deleted account cannot write');
select lives_ok($$ select public.delete_my_account() $$,
  'a repeated delete, after a lost answer, is no error');
reset role;
select is((select count(*) from auth.users
  where id = 'b0000000-0000-4000-8000-000000000002'), 1::bigint, 'and touches nobody else');

select * from finish();
rollback;
