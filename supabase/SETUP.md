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
   - Codes and links are **one-time use** and expire after an hour — each
     device needs its own email. (Passwords below sidestep all of this.)

3c. **Or skip emails entirely: set a password** (recommended). On any
   device that's already signed in: Account tab → *Password sign-in* →
   set a password. From then on every device signs in with email +
   password — no emailed codes, no template edit needed, and no email
   rate limit. Password auth is on by default in Supabase; nothing to
   configure in the dashboard.

3d. **Optional: your own email sender (lifts the rate limit).** Supabase's
   built-in mailer allows only a **few emails per hour** — fine once
   passwords are set, cramped while testing. To lift it (~5 min, free):
   - https://resend.com → sign up (free tier: 3,000 emails/month) →
     **API Keys** → create one.
   - Resend dashboard → **Domains**: either verify a domain you own, or
     use their onboarding address to start.
   - Supabase Dashboard → **Authentication → Emails → SMTP Settings** →
     Enable custom SMTP:
     - Host: `smtp.resend.com` · Port: `465`
     - Username: `resend` · Password: *the API key*
     - Sender email: an address on your verified domain (or the Resend
       onboarding one) · Sender name: `Marginalia`
   - Save. Sign-in emails now come from your sender, sooner and without
     the shared-pool throttle (and they stop landing in spam).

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

- Sign-in: emailed 6-digit code / magic link, email + password, or Google
  OAuth, via Supabase Auth. Sessions persist in the browser's localStorage;
  each device signs in once. On iPhone, sign in *inside* the app you'll
  keep using — the pinned home-screen app and Safari have separate storage,
  so a session created by tapping a link in Safari never reaches the
  pinned app. The Account tab shows a build stamp so you can tell whether
  a pinned app is still serving a stale cached bundle.
- Data: four tables (`books`, `quotes`, `notes`, `events`), each row keyed by
  `(user_id, id)` with the record JSON in `data`. RLS means a user can only
  ever see their own rows.
- Merge: the event log unions by id (append-only, conflict-free). Books,
  quotes, and notes resolve last-write-wins on a client-supplied `updated_at`;
  quote/note deletions propagate via tombstones instead of resurrecting.
- Triggers: on sign-in, after any local change (3s debounce), and the
  "Sync now" button. The full state is reconciled every round — no fragile
  incremental cursors at this scale.
