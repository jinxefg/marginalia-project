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
const String kBuildStamp = 'build 13 · 2026-07-11';

abstract final class SyncConfig {
  static const url = String.fromEnvironment('SUPABASE_URL');
  static const anonKey = String.fromEnvironment('SUPABASE_ANON_KEY');

  static const enabled = url != '' && anonKey != '';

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
