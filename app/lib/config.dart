import 'package:flutter/foundation.dart';

/// Backend wiring, injected at build time so no keys live in source:
///
///   flutter build web --dart-define=SUPABASE_URL=https://xyz.supabase.co \
///                     --dart-define=SUPABASE_ANON_KEY=eyJ...
///
/// The anon key is a publishable key (row-level security does the guarding),
/// but keeping it out of git means the repo never depends on one project.
/// Without both defines the app runs exactly as before: local-only, no sync.
/// Bumped on every web deploy; shown on the Account tab. A pinned iOS
/// home-screen app can serve a stale cached bundle for a launch or two —
/// this makes "which version is your phone actually running?" answerable.
const String kBuildStamp = 'build 22 · 2026-12-10';

abstract final class SyncConfig {
  static const url = String.fromEnvironment('SUPABASE_URL');
  static const anonKey = String.fromEnvironment('SUPABASE_ANON_KEY');

  // Interim local-only mode (2026-12-09, Allysa's call): the whole fleet is
  // moving OFF Supabase — its free-tier auto-pause kept taking the apps down.
  // Until the PocketBase host is up this is hard-false, so main() never calls
  // Supabase.initialize and the app ships with sync dark (on-device store only,
  // no sign-in, no network) — the same path the app already took when the
  // SUPABASE_* dart-defines were absent, just made unconditional. The
  // PocketBase port re-lights the seam (SupabaseRemote -> PocketBaseRemote
  // behind SyncRemote); the merge engine stays untouched. See
  // projects/pocketbase-migration/MARGINALIA-PORT.md.
  static bool get enabled => false;

  /// Where auth links (magic link / OAuth) land the user afterwards.
  /// On web that's wherever the app is served from; io targets would need
  /// platform deep links, which v1 doesn't wire up.
  static String? get redirectUrl {
    if (!kIsWeb) return null;
    final base = Uri.base;
    return Uri(
      scheme: base.scheme,
      host: base.host,
      port: base.hasPort ? base.port : null,
      path: base.path,
    ).toString();
  }
}
