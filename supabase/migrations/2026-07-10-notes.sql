-- Adds the notes table to a project created from the pre-notes schema.sql.
-- Run once in the Supabase SQL editor (Dashboard → SQL Editor → New query →
-- paste → Run). Fresh projects don't need this — schema.sql now includes it.
--
-- Until this runs, the app keeps notes device-local and says so on the
-- Account tab; nothing breaks and the other tables keep syncing.

create table public.notes (
  user_id    uuid not null references auth.users (id) on delete cascade,
  id         text not null,
  data       jsonb not null,
  updated_at timestamptz not null,
  deleted    boolean not null default false,
  primary key (user_id, id)
);

alter table public.notes enable row level security;

create policy "own rows" on public.notes
  for all to authenticated
  using (user_id = (select auth.uid()))
  with check (user_id = (select auth.uid()));
