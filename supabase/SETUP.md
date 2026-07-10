# Turning sync on — Supabase setup

The app ships with sync built in but dormant: without backend keys it runs
local-only, exactly as before. These are the one-time steps to light it up.
Everything below is on the Supabase **free tier** — no card needed.

## Your part (~10 minutes, one time)

1. **Create the project**
   - https://supabase.com → sign up (GitHub login works) → **New project**.
   - Name: `marginalia`. Pick any region near you. Set the database password
     it asks for (you won't need it day-to-day; keep it somewhere safe).

2. **Create the tables**
   - Dashboard → **SQL Editor** → New query → paste the whole of
     [`schema.sql`](./schema.sql) → **Run**. Should say "Success. No rows returned".

2b. **Already ran schema.sql before notes existed?** (i.e. the project was
   set up on the 3-table schema): run
   [`migrations/2026-07-10-notes.sql`](./migrations/2026-07-10-notes.sql)
   the same way — it adds just the `notes` table. Until then the app keeps
   book notes device-local and says so on the Account tab; nothing breaks.

3. **Point auth back at the app**
   - Dashboard → **Authentication → URL Configuration**:
     - Site URL: `https://jinxefg.github.io/marginalia/`
     - Redirect URLs: add `https://jinxefg.github.io/marginalia/**`
   - Email sign-in (magic links) is on by default — nothing else to enable.

3b. **Put the 6-digit code in the sign-in email** (needed for the in-app
   code sign-in — the reliable path on a phone, where tapping the emailed
   link opens the browser instead of the installed home-screen app):
   - Dashboard → **Authentication → Email Templates → Magic Link**
   - Add a line with `{{ .Token }}` to the template body, e.g.:
     `<p>Or enter this code in the app: {{ .Token }}</p>`
   - Save. The same email then carries both the link and the code; typing
     the code in the Account tab signs that device in once, for good.

4. **Send me two values** (Settings → API):
   - **Project URL** (`https://<ref>.supabase.co`)
   - **anon / public key** (the long `eyJ...` one — it's the *publishable*
     key, safe to embed in the web app; row-level security does the guarding.
     Never the `service_role` key.)

Then I rebuild with the keys baked in, redeploy to your Pages site, and
magic-link sign-in + sync are live.

## Optional, later: "Continue with Google"

The Google button is already in the app but needs a Google OAuth client:
Supabase Dashboard → Authentication → Providers → Google, following their
guide (needs a free Google Cloud project for the client ID/secret). Magic
links work without any of this. Apple sign-in stays parked until the $99
Apple Developer account happens.

## How the app is built with keys (my side)

```sh
flutter build web --base-href /marginalia/ \
  --dart-define=SUPABASE_URL=https://<ref>.supabase.co \
  --dart-define=SUPABASE_ANON_KEY=eyJ...
```

No keys are committed to this repo; they're injected at build time.

## How sync works (for future reference)

- Sign-in: magic link (email) or Google OAuth, via Supabase Auth. Sessions
  persist in the browser; each device signs in once.
- Data: four tables (`books`, `quotes`, `notes`, `events`), each row keyed by
  `(user_id, id)` with the record JSON in `data`. RLS means a user can only
  ever see their own rows.
- Merge: the event log unions by id (append-only, conflict-free). Books,
  quotes, and notes resolve last-write-wins on a client-supplied `updated_at`;
  quote/note deletions propagate via tombstones instead of resurrecting.
- Triggers: on sign-in, after any local change (3s debounce), and the
  "Sync now" button. The full state is reconciled every round — no fragile
  incremental cursors at this scale.
