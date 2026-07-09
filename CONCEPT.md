# Marginalia — Concept Doc

*Working name (availability pass: `NAME_RESEARCH.md`). Started 2026-07-09 from
Allysa's brief in #ideas-and-brainstorming. This is the living home for the idea —
update as decisions land.*

## The pitch

A reading tracker in the Goodreads/Kindle-achievements space, but **quotes-first**,
**clutter-free**, and genuinely pleasant on both mobile and desktop. Marginalia —
the notes readers leave in margins — is the concept AND the name.

## What Allysa asked for (2026-07-09, near-verbatim)

- Similar to Goodreads + the way Kindle achievements work, integratable with the
  data on each
- Quotes like Goodreads has, but **more prominent than their section**
- More user-friendly interface than Goodreads; mobile AND desktop friendly
- No real focus on friends/adding people; **maybe a following system eventually**
- **Cream, terracotta, and sage** color palette; not a lot of clutter
- Pull book covers + info like Goodreads does

## Reality checks already established (2026-07-09)

- **Goodreads API is dead** (killed 2020, no new keys) and **Kindle has no public
  API** for reading data/achievements. True live sync is off the table.
  → Onboarding path: **Goodreads CSV export import** (official, user-initiated).
- **Covers + metadata are solved** without Goodreads: **Open Library** +
  **Google Books** APIs (free) give covers, ISBNs, descriptions, authors.
  We build our own catalog/data layer — we own it.
- Shape of the product: **our own tracker + Goodreads CSV migration**, not a
  Goodreads mirror.

## Achievements & stats (decided 2026-07-09, Allysa)

**All three, not either/or:**
- **Streaks** — reading-day streaks (StoryGraph-style consistency).
- **Stats** — pages/books/quotes tracked, broken out **year-to-year AND lifetime**.
- **Unlockable badges** — gamified milestones (genre completionist, night-owl
  reader, X quotes saved, etc.).

Design implication: the data model needs a per-event log (reading sessions,
quote saves, finishes) with timestamps so both yearly rollups and lifetime
totals fall out of the same source, and badge rules can query it.

## Platform (decided 2026-07-09, Allysa)

**Native apps for Windows, iOS, and Android — NOT a website.** This is a real
fork from the earlier PWA lean, so flagging the tradeoff for a real conversation:
hitting all three natively from one codebase points at a cross-platform
framework — **Flutter** (Dart, one codebase → iOS/Android/Windows, great for a
custom cream/terracotta/sage design) or **.NET MAUI** (C#, strong Windows story).
Flutter is my lean for a design-forward reading app. Backend/API + the
Open-Library/Google-Books catalog layer stay platform-agnostic behind it.
*(To confirm with Allysa before scaffolding.)*

## Open questions (for Allysa)

*(none right now — framework and Kindle import both decided 2026-07-09)*

## Decisions log

- 2026-07-09 — Allysa: name direction is **Marginalia** (over Dog Eared, which
  failed diligence: live trademark + direct-category apps).
- 2026-07-09 — Allysa: **committed to Marginalia** as the name.
- 2026-07-09 — Allysa: achievements = **streaks + stats + badges**, with stats
  and achievements tracked **year-to-year and lifetime**.
- 2026-07-09 — Allysa: build as **native apps (Windows/iOS/Android)**, not a website.
- 2026-07-09 — Allysa: likes `marginalia.io` but **no budget right now** — hold
  on the ~$60 backorder; revisit before it drops (mid-to-late July). Not lost yet.
- 2026-07-09 — Allysa: framework is **Flutter** ("let's start building it with
  Flutter"). Build started same day.
- 2026-07-09 — Allysa: **yes to the Kindle hook** — import `My Clippings.txt`
  (the highlights file on every Kindle) as an early feature feeding the
  quotes-first angle.

## Not yet started

No repo, no code. Next likely steps: pick the cross-platform framework, then
feature map + data model sketch (event-log-based so stats/streaks/badges all
derive from it), then a v0 scaffold.
