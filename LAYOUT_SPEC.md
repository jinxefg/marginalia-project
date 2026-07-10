# Marginalia — Layout Rebuild Spec

Source: Allysa (Jinx), Discord #marginalia-project, 2026-07-10.
Goal: replace the clunky inline-book-info main screen with clean, easy-to-navigate shelves.

## Shelves (Goodreads-style tabs/areas)
- **Read**, **Currently Reading**, **Want to Read**, **DNF** as separate areas/tabs.
- Sub-categorize books **by genre** *inside* Read and Want to Read.
- **DNF is NOT sub-categorized** — flat list.
- **No tags** anywhere. Allysa is not big on tags for any of it.

## Currently Reading — special treatment
- Give it more prominence: **info, notes, etc. surfaced at the top**, not buried.
- **NOT sub-categorized by genre** (Allysa, 2026-07-10). Flat.
- Render **list style with more info shown per book** — not the compact cover grid the other shelves use.

## Shelf navigation — Spotify-playlist model (Allysa, 2026-07-10)
Allysa doesn't love the current top-tab bar. Redesign shelf/genre navigation as a **condensed vertical list**, each entry a row:
- **Themed tile thumbnail on the left**, **name on the right**. Rows **stacked, small thumbnails, compact**.
- Tapping a row drills into that shelf/genre — make getting into a genre *easy*.
- Two-level feel: list of shelves/genres → tap → the books. Replaces the top-tabs-then-inline-sections layout with this cleaner drill-in.

### Row thumbnails — abstract stardust tiles, NOT cover mosaics (Allysa, 2026-07-10, FINAL)
- **Superseded:** earlier idea was a mosaic built from a few random real book covers (Spotify-album-art style). Allysa chose abstract instead — resolves the discretion tension cleanly (no real covers anywhere on the shelf list).
- Each row tile is a **different-colored, stardust/ethereal-themed generated image** (celestial gradients, nebula/starfield texture — same airy-cosmic family as the rest of the vibe).
- **Genre/shelf name overlaid ON TOP of the image** (text over the tile), not off to the side text-only.
- Each shelf/genre gets its **own color theme** so tiles are visually distinguishable at a glance. Deterministic per genre (same genre → same tile every time), not random per render.

## Genre ordering — by popularity, not alphabetical (Allysa, 2026-07-10)
- Order genre sub-shelves by **how many books the user has in each genre, descending** (most-read at top).
- Explicitly **NOT alphabetical** — e.g. Children's should not float to the top just because of the letter C when it's not popular for her.
- Uncategorized still sorts last.

## Discretion-first listings (privacy)
- Book listings **do NOT auto-show the cover / cover metadata** by default — for discretion (glanceable in public without exposing what she's reading).
- The cover **appears only when a book is clicked** into detail: more info, review notes, when it was read, etc.

## Related follow-up scope (sequenced after shelf build lands)
- More achievements — **volume, variety, and depth** for now (Allysa, 2026-07-10). No streaks yet.
  - Volume: books-read milestones (e.g. 10 / 25 / 50 / 100).
  - Variety: distinct genres read (e.g. 3 / 5 / 10 genres).
  - Depth: long books, rereads, notes written — reward engagement, not just count.
  - Design earned tiers, not padding.
- Replace emoji with a proper line-icon set (Lucide/Feather style, one visual family) for achievements + nav.

## Visual vibe (Allysa, 2026-07-10)
- **Stardust / airy cosmic** aesthetic — light, spacious, celestial. Not heavy/dark-space.
- Palette + icons are an **explicit must-do**, not optional polish — Allysa re-flagged both ("we still need to change icons and colors etc. too", 2026-07-10). Greenlit to move the palette toward the airy-cosmic feel, not just tweak.
- Replace ALL emoji app-wide with the cosmic line-icon family (nav + achievements + the ✨ enrich button etc.) — one consistent set.
- Achievement icons: celestial line-art (constellations, comets, moons, etc.) over generic badges.

## Sequencing
Shelf build 6 landed & is live; Allysa eyeballed it and gave the refinements above ("layout isnt bad, but..."). Next: ONE focused follow-up build folding in — Spotify-playlist shelf nav, popularity genre ordering, currently-reading list view, discretion covers, currently-reading prominence, achievements (volume/variety/depth), cosmic line-icon system. Never two workers on the same checkout (collision bit us 2026-07-09/10).

## Status — SHIPPED as build 7 (2026-07-10, "Yes lets do it!")
Everything above landed in one pass: playlist shelf nav (stardust banner rows, name over the art, curated per-genre themes + FNV-hash fallback for custom genres — deterministic, `lib/ui/stardust.dart`), popularity ordering (`lib/library/shelves.dart`), currently-reading rich list rows w/ log-session quick action, discretion covers (covers ONLY on the book sheet), DNF status + flat shelf, achievements (volume 10/50/100, variety 3/5/10 genres, depth: doorstopper/reread/10 notes), Lucide line icons app-wide (zero emoji left), airy stardust palette (moonlit paper / deep-space ink / dusk-blue / starlight gold — deliberately blue-not-violet given her Read-later purple veto). Awaiting her veto pass on palette + tiles + icons.
