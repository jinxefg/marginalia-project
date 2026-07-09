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
      await SyncEngine(_store, SupabaseRemote(_client)).sync();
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
