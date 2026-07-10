/// The notes-table migration, bundled so the Account tab can hand it over
/// as a copy-paste. Source of truth: supabase/migrations/2026-07-10-notes.sql
/// — keep the two in sync if the schema ever changes.
library;

const String notesMigrationSql = '''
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
''';
