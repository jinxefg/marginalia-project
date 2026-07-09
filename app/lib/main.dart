import 'package:flutter/material.dart';

import 'catalog/catalog.dart';
import 'store/storage.dart';
import 'store/store.dart';
import 'theme.dart';
import 'ui/home.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  final store = MarginaliaStore(JsonFileStorage());
  store.load();
  runApp(MarginaliaApp(store: store, catalog: MergedCatalog.live()));
}

class MarginaliaApp extends StatelessWidget {
  const MarginaliaApp({super.key, required this.store, required this.catalog});

  final MarginaliaStore store;
  final BookCatalog catalog;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Marginalia',
      theme: marginaliaTheme(),
      debugShowCheckedModeBanner: false,
      home: HomeShell(store: store, catalog: catalog),
    );
  }
}
