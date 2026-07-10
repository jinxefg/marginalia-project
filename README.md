# Marginalia ✒️

A quotes-first reading tracker. Track your books, keep the lines worth keeping,
and watch streaks/stats/badges fall out of your actual reading history.
Cream, terracotta, and sage; no clutter.

**Live at https://jinxefg.github.io/marginalia/** — hosted on **GitHub Pages**
(the `marginalia/` directory of the `jinxefg.github.io` repo), *not* Vercel;
Vercel hosts Read Later, a different app. Deploys are `flutter build web` with
Supabase keys injected at build time, rsynced into the pages repo. Backend is
Supabase (auth + sync); see `supabase/SETUP.md`.

## Layout

```
marginalia/
├── CONCEPT.md          ← living concept doc + decisions log
├── NAME_RESEARCH.md    ← name availability pass (2026-07-09)
└── app/                ← the Flutter app
    ├── lib/
    │   ├── theme.dart              ← palette + Material 3 theme (Lora serif for quotes)
    │   ├── models/models.dart      ← Book, Quote, ReadingEvent (pure Dart)
    │   ├── store/                  ← ChangeNotifier state + JSON persistence seam
    │   ├── stats/                  ← streaks, yearly/lifetime stats, badges — all
    │   │                             pure functions over the event log
    │   ├── import/kindle_clippings.dart  ← My Clippings.txt parser (the Kindle hook)
    │   ├── catalog/catalog.dart    ← Open Library + Google Books search (keyless)
    │   └── ui/                     ← Library / Quotes / Stats
    └── test/                       ← 44 tests (parser, stats, badges, store, catalog, smoke)
```

## Design decisions (see CONCEPT.md for the full log)

- **Event log is the source of truth.** Every action (book added, session
  logged, finished, quote saved) is an append-only `ReadingEvent`. Streaks,
  year-to-year stats, lifetime stats, and badge unlocks are all *derived* —
  no stored counters that can drift.
- **Quotes first.** Quotes are a top-level tab, not a buried section.
- **Kindle hook**: Kindle has no API; `My Clippings.txt` (the highlights file
  at every Kindle's USB root) is the one legit integration. Import is
  idempotent — re-import a grown file and only new highlights land, with
  their original highlight dates feeding history.
- **No Goodreads dependency**: their API is dead. Covers/metadata come from
  Open Library (primary) + Google Books (fallback), both free and keyless.
  Goodreads CSV import is a planned onboarding path.
- **Targets**: iOS, Android, Windows (native, per Allysa 2026-07-09).
  v0 storage is a local JSON document behind a `Storage` interface — that
  interface is where sync plugs in if/when it's wanted.

## Dev

```sh
cd app
flutter pub get
flutter test      # 44 tests, no device needed
flutter run       # needs a device/emulator or Windows desktop
```

Fonts: Lora (OFL, bundled in `assets/fonts/`).
