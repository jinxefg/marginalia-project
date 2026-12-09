# Security — what the repo exposes, and what it doesn't

Marginalia is a public-facing PWA backed by Supabase. This file states plainly
what someone who clones, forks, or reads these repos can reach — and the rules
that keep your reading data out of their hands.

## Your reading data is NOT in git

Your books, reviews, private notes, quotes, and reading history live in exactly
two places:

1. **Your device** — IndexedDB (web) / local storage (native). Never committed.
2. **Your Supabase project** — rows keyed to your account, guarded by RLS (below).

Neither the `marginalia` source repo nor the `jinxefg.github.io` deploy repo
contains any of it. A git user who clones either repo gets the *app*, not your
library. The only personal references in-repo are your first name and product
decisions in the docs (`CONCEPT.md`, `LAYOUT_SPEC.md`) — no data.

**Rule:** never commit a Goodreads export, a `My Clippings.txt`, a DB dump, or
any real library data. There is no code path that writes those into the repo;
keep it that way.

## The Supabase anon key is public *on purpose* — and safe

The compiled web bundle (`jinxefg.github.io/marginalia/main.dart.js`) contains
the Supabase **URL** and **anon key**. This is by design: the anon key is a
*publishable* key. Anyone can read it out of the shipped JS — that is true of
every Supabase web app and is not a leak. What makes it safe is two layers:

- **Row-Level Security** (`supabase/schema.sql`). Every table has
  `enable row level security` plus a policy `for all to authenticated using
  (user_id = auth.uid())`. A caller sees only their own rows, and only after
  signing in as that user.
- **The anon role has no policy at all.** With RLS on and no `anon` policy,
  an unauthenticated caller holding the anon key reads **zero rows**. The key
  lets the app *reach* Supabase; it grants no access to your data.

So: a stranger with your anon key cannot read your library. They'd need to
authenticate *as you* — i.e. your password / OAuth — which the key doesn't give.

**Rule:** only the **anon** key is ever injected into a build (`config.dart`
reads `SUPABASE_ANON_KEY` only). The **service_role** key bypasses RLS and must
NEVER touch this repo, a build, CI, or the bundle. Keys are passed at build time
via `--dart-define`; none are committed.

## Verify on the Supabase dashboard (only you can)

The code guarantees above hold only if your live project matches `schema.sql`:

1. **RLS is enabled on every table** (books, quotes, notes, events) with the
   `own rows` policy. Table editor → each table → shimmer "RLS enabled"; or
   re-run `schema.sql`. If any table shows RLS *disabled*, its rows are world-
   readable to the anon key — fix immediately.
2. **Public sign-ups.** Anyone with the anon key can create an account on your
   project. They can't see your rows (RLS), but it's effectively single-user —
   consider Auth → Providers → disable "Allow new users to sign up" once your
   own account exists, so strangers can't open accounts on your project.

## If a key is ever exposed

Rotate it in Supabase (Settings → API → roll key), rebuild, redeploy. The anon
key rotating is low-stakes (it was public anyway). If the **service_role** key
is ever exposed anywhere, rotate it *and* audit — that one bypasses RLS.
