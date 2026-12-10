import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../catalog/catalog.dart';
import '../store/store.dart';
import '../sync/sync_service.dart';
import 'account_screen.dart';
import 'library_screen.dart';
import 'quotes_screen.dart';
import 'sky_screen.dart';
import 'stats_screen.dart';

class HomeShell extends StatefulWidget {
  const HomeShell({super.key, required this.store, required this.catalog, this.sync});

  final MarginaliaStore store;
  final BookCatalog catalog;
  final SyncService? sync;

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  // Deep-linkable start tab (`?tab=stats`) — lets a pinned PWA shortcut
  // open somewhere other than the Library.
  late int _tab = switch (Uri.base.queryParameters['tab']) {
    'quotes' => 1,
    'sky' => 2,
    'stats' => 3,
    'account' => 4,
    _ => 0,
  };

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(
        index: _tab,
        children: [
          LibraryScreen(store: widget.store, catalog: widget.catalog),
          QuotesScreen(store: widget.store),
          // The sky animates forever, and an IndexedStack keeps hidden
          // children alive — without this the loop ticks at 60fps behind
          // every other tab (build 17; part of "lags some").
          TickerMode(
            enabled: _tab == 2,
            child: SkyScreen(store: widget.store),
          ),
          StatsScreen(store: widget.store),
          AccountScreen(store: widget.store, sync: widget.sync),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: (i) => setState(() => _tab = i),
        destinations: const [
          NavigationDestination(
            icon: Icon(LucideIcons.libraryBig),
            label: 'Library',
          ),
          NavigationDestination(
            icon: Icon(LucideIcons.quote),
            label: 'Quotes',
          ),
          NavigationDestination(
            icon: Icon(LucideIcons.star),
            label: 'Sky',
          ),
          NavigationDestination(
            icon: Icon(LucideIcons.chartLine),
            label: 'Stats',
          ),
          NavigationDestination(
            icon: Icon(LucideIcons.userRound),
            label: 'Account',
          ),
        ],
      ),
    );
  }
}
