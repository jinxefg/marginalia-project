import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'catalog/catalog.dart';
import 'config.dart';
import 'store/storage.dart';
import 'store/store.dart';
import 'sync/sync_service.dart';
import 'theme.dart';
import 'ui/home.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final store = MarginaliaStore(defaultStorage());
  store.load();

  SyncService? sync;
  if (SyncConfig.enabled) {
    // publishableKey takes either the legacy anon JWT or a new sb_publishable_ key.
    // Implicit flow, deliberately: PKCE binds an emailed sign-in link to the
    // browser that requested it (the code verifier lives in its storage), but
    // on a phone the mail app opens links wherever it pleases. Implicit puts
    // the session in the link itself, so it signs in whichever browser lands.
    await Supabase.initialize(
      url: SyncConfig.url,
      publishableKey: SyncConfig.anonKey,
      authOptions:
          const FlutterAuthClientOptions(authFlowType: AuthFlowType.implicit),
    );
    sync = SyncService(store)..init();
  }

  runApp(MarginaliaApp(store: store, catalog: MergedCatalog.live(), sync: sync));
}

class MarginaliaApp extends StatelessWidget {
  const MarginaliaApp({
    super.key,
    required this.store,
    required this.catalog,
    this.sync,
  });

  final MarginaliaStore store;
  final BookCatalog catalog;
  final SyncService? sync;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Marginalia',
      theme: marginaliaTheme(),
      debugShowCheckedModeBanner: false,
      home: HomeShell(store: store, catalog: catalog, sync: sync),
    );
  }
}
