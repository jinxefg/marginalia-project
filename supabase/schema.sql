-- Marginalia sync schema. Run once in the Supabase SQL editor
-- (Dashboard → SQL Editor → New query → paste → Run).
--
-- Four tables, one shape: (user_id, id, data jsonb, updated_at[, deleted]).
-- updated_at is the CLIENT's logical timestamp (last-write-wins clock), not
-- a server write time — the app supplies it on every upsert. Row-level
-- security pins every row to its owner; the anon key alone can read nothing.

create table public.books (
  user_id    uuid not null references auth.users (id) on delete cascade,
  id         text not null,
  data       jsonb not null,
  updated_at timestamptz not null,
  deleted    boolean not null default false,
  primary key (user_id, id)
);

create table public.quotes (
  user_id    uuid not null references auth.users (id) on delete cascade,
  id         text not null,
  data       jsonb not null,
  updated_at timestamptz not null,
  deleted    boolean not null default false,
  primary key (user_id, id)
);

create table public.notes (
  user_id    uuid not null references auth.users (id) on delete cascade,
  id         text not null,
  data       jsonb not null,
  updated_at timestamptz not null,
  deleted    boolean not null default false,
  primary key (user_id, id)
);

-- Append-only event log: the source of truth for streaks/stats/badges.
-- No deleted column on purpose — history doesn't get erased, and the app
-- inserts with ignore-duplicates so existing rows are never rewritten.
create table public.events (
  user_id    uuid not null references auth.users (id) on delete cascade,
  id         text not null,
  data       jsonb not null,
  updated_at timestamptz not null,
  primary key (user_id, id)
);

alter table public.books  enable row level security;
alter table public.quotes enable row level security;
alter table public.notes  enable row level security;
alter table public.events enable row level security;

create policy "own rows" on public.books
  for all to authenticated
  using (user_id = (select auth.uid()))
  with check (user_id = (select auth.uid()));

create policy "own rows" on public.quotes
  for all to authenticated
  using (user_id = (select auth.uid()))
  with check (user_id = (select auth.uid()));

create policy "own rows" on public.notes
  for all to authenticated
  using (user_id = (select auth.uid()))
  with check (user_id = (select auth.uid()));

create policy "own rows" on public.events
  for all to authenticated
  using (user_id = (select auth.uid()))
  with check (user_id = (select auth.uid()));
