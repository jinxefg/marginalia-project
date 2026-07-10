import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../config.dart';
import '../store/store.dart';
import 'engine.dart';
import 'supabase_remote.dart';

enum SyncStatus { idle, syncing, error }

/// Owns the auth session and decides when to sync: on sign-in, on demand,
/// and (debounced) after every local mutation. Never constructed unless
/// SyncConfig.enabled — everything here may touch Supabase.instance.
class SyncService extends ChangeNotifier {
  SyncService(this._store);

  final MarginaliaStore _store;

  SyncStatus status = SyncStatus.idle;
  String? lastError;
  DateTime? lastSyncedAt;

  /// The backend is missing the notes table (migration not run yet).
  /// Notes stay device-local until it is; the Account screen explains.
  bool notesTableMissing = false;

  Timer? _debounce;
  bool _syncing = false;
  bool _dirtyWhileSyncing = false;
  StreamSubscription<AuthState>? _authSub;

  SupabaseClient get _client => Supabase.instance.client;

  User? get user => _client.auth.currentUser;
  bool get signedIn => user != null;

  void init() {
    _authSub = _client.auth.onAuthStateChange.listen((change) {
      if (change.event == AuthChangeEvent.signedIn ||
          change.event == AuthChangeEvent.initialSession) {
        if (signedIn) syncNow();
      }
      notifyListeners();
    });
    // Local mutations → schedule a push. The engine persists only when it
    // pulled something, and scheduling is suppressed during a sync, so a
    // round that changes nothing schedules nothing.
    _store.addListener(_onStoreChanged);
  }

  void _onStoreChanged() {
    if (!signedIn || _syncing) return;
    _debounce?.cancel();
    _debounce = Timer(const Duration(seconds: 3), syncNow);
  }

  Future<void> syncNow() async {
    if (!signedIn) return;
    if (_syncing) {
      _dirtyWhileSyncing = true;
      return;
    }
    _syncing = true;
    status = SyncStatus.syncing;
    notifyListeners();
    try {
      final report = await SyncEngine(_store, SupabaseRemote(_client)).sync();
      notesTableMissing = report.notesSkipped;
      lastSyncedAt = DateTime.now();
      status = SyncStatus.idle;
      lastError = null;
    } catch (e) {
      status = SyncStatus.error;
      lastError = '$e';
      debugPrint('marginalia sync failed: $e');
    } finally {
      _syncing = false;
      notifyListeners();
      if (_dirtyWhileSyncing) {
        _dirtyWhileSyncing = false;
        _onStoreChanged();
      }
    }
  }

  Future<void> sendMagicLink(String email) => _client.auth.signInWithOtp(
        email: email,
        emailRedirectTo: SyncConfig.redirectUrl,
      );

  /// The same email carries a 6-digit code; verifying it signs in HERE, in
  /// this app's own storage context. That matters on a phone: tapping the
  /// link opens the browser, whose session the home-screen app can't see —
  /// the code is the path that keeps the installed app signed in for good.
  Future<void> verifyEmailCode(String email, String code) =>
      _client.auth.verifyOTP(
        type: OtpType.email,
        email: email,
        token: code,
      );

  /// Whether this account has a password set. Supabase doesn't expose it
  /// directly, so we keep a metadata flag — stamped when a password is set
  /// through the app, or backfilled the moment a password sign-in works
  /// (which proves one exists).
  bool get hasPassword => user?.userMetadata?['has_password'] == true;

  /// Email + password: no email round-trip at all, so it works in any
  /// context (pinned home-screen app included) and never touches the email
  /// sender's rate limit. The password is set once from a signed-in device.
  Future<void> signInWithPassword(String email, String password) async {
    await _client.auth.signInWithPassword(email: email, password: password);
    if (!hasPassword) {
      // Signing in WITH a password proves the account has one; backfill the
      // flag for accounts that set theirs before the flag existed. Best
      // effort — the sign-in itself already succeeded.
      try {
        await _client.auth
            .updateUser(UserAttributes(data: {'has_password': true}));
      } on Exception {
        // ignore: the flag heals on the next password action
      }
    }
    notifyListeners();
  }

  /// Gives the signed-in account a password (or replaces the old one) so
  /// every future device can skip the email dance entirely.
  Future<void> setPassword(String password) async {
    await _client.auth.updateUser(
      UserAttributes(password: password, data: {'has_password': true}),
    );
    notifyListeners();
  }

  Future<void> signInWithGoogle() => _client.auth.signInWithOAuth(
        OAuthProvider.google,
        redirectTo: SyncConfig.redirectUrl,
      );

  Future<void> signOut() async {
    await _client.auth.signOut();
    notifyListeners();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _authSub?.cancel();
    _store.removeListener(_onStoreChanged);
    super.dispose();
  }
}
