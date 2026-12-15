import 'package:flutter/material.dart';

import '../config.dart';
import '../data/store.dart';
import '../widgets/wallet_view.dart';
import 'edit_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _tab = 0;

  @override
  void initState() {
    super.initState();
    if (!store.welcomeShown) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _showWelcome());
    }
  }

  Future<void> _showWelcome() async {
    await showDialog<void>(
      context: context,
      builder: (c) => AlertDialog(
        icon: const Icon(Icons.album, size: 40),
        title: const Text(welcomeTitle),
        content: const Text(welcomeText),
        actions: [
          FilledButton(
            onPressed: () => Navigator.pop(c),
            child: const Text("Los geht's"),
          ),
        ],
      ),
    );
    await store.markWelcomeShown();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final sammlung = store.sammlung;
        final wunsch = store.wunschliste;
        final count = _tab == 0 ? sammlung.length : wunsch.length;
        final countText = _tab == 0
            ? (count == 1 ? '1 Platte' : '$count Platten')
            : (count == 1 ? '1 Wunsch' : '$count Wünsche');

        return Scaffold(
          appBar: AppBar(
            actions: [
              PopupMenuButton<SortMode>(
                tooltip: 'Sortieren',
                icon: const Icon(Icons.sort),
                initialValue: store.sortMode,
                onSelected: store.setSort,
                itemBuilder: (c) => [
                  for (final m in SortMode.values)
                    CheckedPopupMenuItem<SortMode>(
                      value: m,
                      checked: store.sortMode == m,
                      child: Text(sortLabels[m]!),
                    ),
                ],
              ),
              IconButton(
                tooltip: 'Info',
                icon: const Icon(Icons.info_outline),
                onPressed: () => showDialog<void>(
                  context: context,
                  builder: (c) => AlertDialog(
                    title: const Text(appName),
                    content: const Text('Version $buildNumber'),
                    actions: [
                      TextButton(onPressed: () => Navigator.pop(c), child: const Text('OK')),
                    ],
                  ),
                ),
              ),
            ],
            title: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _tab == 0 ? appName : 'Wunschliste',
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
                Text(countText,
                    style: const TextStyle(fontSize: 13, color: Colors.white60)),
              ],
            ),
          ),
          body: IndexedStack(
            index: _tab,
            children: [
              WalletView(
                items: sammlung,
                emptyText: 'Noch keine Platten im Regal.\nTippe unten auf „Platte hinzufügen“.',
              ),
              WalletView(
                items: wunsch,
                emptyText: 'Die Wunschliste ist leer.\nWelche Platte fehlt noch?',
              ),
            ],
          ),
          floatingActionButton: FloatingActionButton.extended(
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => EditScreen(wish: _tab == 1)),
            ),
            icon: const Icon(Icons.add),
            label: Text(_tab == 0 ? 'Platte hinzufügen' : 'Wunsch hinzufügen'),
          ),
          bottomNavigationBar: NavigationBar(
            selectedIndex: _tab,
            onDestinationSelected: (i) => setState(() => _tab = i),
            destinations: const [
              NavigationDestination(icon: Icon(Icons.album_outlined), selectedIcon: Icon(Icons.album), label: 'Sammlung'),
              NavigationDestination(icon: Icon(Icons.favorite_border), selectedIcon: Icon(Icons.favorite), label: 'Wunschliste'),
            ],
          ),
        );
      },
    );
  }
}
