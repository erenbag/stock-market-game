-- The cloud copy of a player's ledger (docs/veri-modeli.md, section 10). One row for each
-- account; the phone stays the source of truth and the server does no arithmetic on money.
-- Clients write directly with the publishable key, so everything they may do is decided here.

create table public.progress_copies (
  user_id       uuid primary key references auth.users (id) on delete cascade,
  version       bigint not null check (version >= 1),        -- number of uploads
  ledger_schema integer not null check (ledger_schema >= 1), -- user_version of the SQLite file
  -- settings.market_marker of the ledger, about 200 bytes. Limited, because an unlimited text
  -- column would be a way around the limit of ledger_gz.
  market_marker text check (octet_length(market_marker) <= 1024),
  ledger_gz     bytea not null check (octet_length(ledger_gz) <= 2097152), -- gzip(SQLite file)
  updated_at    timestamptz not null default now(),
  -- Base64 text or a JSON array would be stored as is and fail only at the restore.
  constraint ledger_gz_is_gzip check (substr(ledger_gz, 1, 2) = '\x1f8b')
);

alter table public.progress_copies enable row level security;

-- Supabase grants every right on a new table to the three API roles, TRUNCATE included, and
-- TRUNCATE does not ask row level security. Take all of it back, then give what is needed.
-- service_role gets nothing: no part of the game uses the secret key.
revoke all on public.progress_copies from public, anon, authenticated, service_role;
grant select, insert, update on public.progress_copies to authenticated;

create policy copies_select_own on public.progress_copies
  for select to authenticated using ((select auth.uid()) = user_id);
create policy copies_insert_own on public.progress_copies
  for insert to authenticated with check ((select auth.uid()) = user_id);
create policy copies_update_own on public.progress_copies
  for update to authenticated using ((select auth.uid()) = user_id)
                              with check ((select auth.uid()) = user_id);
-- No policy and no right to delete: delete_my_account() removes the user and the copy goes
-- with it.

-- Versions are 1, 2, 3, … without a gap, so a phone that missed an upload always notices.
-- An insert starts at 1; an upsert therefore cannot replace a copy it has not seen.
create function public.check_progress_copy() returns trigger
language plpgsql set search_path = '' as $$
begin
  if tg_op = 'INSERT' and new.version is distinct from 1 then
    raise exception 'the first version must be 1 but is %', new.version;
  elsif tg_op = 'UPDATE' and new.version is distinct from old.version + 1 then
    raise exception 'version must be % but is %', old.version + 1, new.version;
  end if;
  new.updated_at := now(); -- the server's time, whatever the client sent
  return new;
end $$;
revoke all on function public.check_progress_copy()
  from public, anon, authenticated, service_role;

create trigger check_progress_copy before insert or update on public.progress_copies
  for each row execute function public.check_progress_copy();

-- Runs with the rights of its owner, because no API role may delete from auth.users. The empty
-- search_path is what keeps a caller from swapping `=` or a table for one of their own.
create function public.delete_my_account() returns void
language sql security definer set search_path = '' as $$
  delete from auth.users where id = (select auth.uid());
$$;
revoke all on function public.delete_my_account()
  from public, anon, authenticated, service_role;
grant execute on function public.delete_my_account() to authenticated;
