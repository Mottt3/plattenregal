import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:sensors_plus/sensors_plus.dart';
import 'package:share_plus/share_plus.dart';

import '../config.dart';
import '../data/store.dart';
import '../models/platte.dart';
import '../widgets/wallet_view.dart';
import '../services/discogs.dart' show pruefeZugang;
import 'detail_screen.dart';
import 'edit_screen.dart';
import 'stats_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _tab = 0;

  bool _searchOpen = false;
  final _search = TextEditingController();
  final Set<String> _genres = {};
  final Set<int> _decades = {};
  final Set<String> _labels = {};

  StreamSubscription<UserAccelerometerEvent>? _shake;
  DateTime _lastShake = DateTime(2000);
  bool _randomOpen = false;
  final _rnd = Random();

  bool _onlyFav = false;
  bool _backupBannerHidden = false;

  int get _filterCount =>
      _genres.length + _decades.length + _labels.length + (_onlyFav ? 1 : 0);

  @override
  void initState() {
    super.initState();
    _search.addListener(() => setState(() {}));
    try {
      _shake = userAccelerometerEventStream().listen((e) {
        final g = sqrt(e.x * e.x + e.y * e.y + e.z * e.z);
        final now = DateTime.now();
        if (g > 14 && now.difference(_lastShake).inMilliseconds > 1500) {
          _lastShake = now;
          final route = ModalRoute.of(context);
          if (route != null && route.isCurrent && !_randomOpen) _random();
        }
      }, onError: (_) {});
    } catch (_) {}
    if (!store.welcomeShown) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _showWelcome());
    }
  }

  @override
  void dispose() {
    _search.dispose();
    _shake?.cancel();
    super.dispose();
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

  /// "Was lege ich heute auf?"
  Future<void> _random() async {
    final all = store.sammlung;
    if (all.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Erst ein paar Platten erfassen, dann klappt der Zufall.')),
      );
      return;
    }
    _randomOpen = true;
    var p = all[_rnd.nextInt(all.length)];
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (c) => StatefulBuilder(
        builder: (c, setSheet) {
          final hasCover = p.frontPath != null && File(p.frontPath!).existsSync();
          return SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text('Heute auflegen:',
                      style: TextStyle(fontSize: 15, color: Colors.white60)),
                  const SizedBox(height: 14),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(14),
                    child: SizedBox(
                      width: 220,
                      height: 220,
                      child: hasCover
                          ? Image.file(File(p.frontPath!), fit: BoxFit.cover, cacheWidth: 600)
                          : Container(
                              color: const Color(0xFF1C1C1C),
                              child: const Icon(Icons.album, size: 120, color: Colors.white24),
                            ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Text(p.artist,
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
                  Text(p.album,
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontSize: 16, color: Colors.white70)),
                  const SizedBox(height: 18),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(48)),
                          onPressed: all.length < 2
                              ? null
                              : () => setSheet(() {
                                    Platte n;
                                    do {
                                      n = all[_rnd.nextInt(all.length)];
                                    } while (n.id == p.id);
                                    p = n;
                                  }),
                          icon: const Icon(Icons.shuffle),
                          label: const Text('Andere'),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: FilledButton.icon(
                          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(48)),
                          onPressed: () {
                            Navigator.pop(c);
                            Navigator.of(context).push(
                              MaterialPageRoute(builder: (_) => DetailScreen(id: p.id)),
                            );
                          },
                          icon: const Icon(Icons.album),
                          label: const Text('Ansehen'),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
    _randomOpen = false;
  }

  // ---------------------------------------------------------------- Backup

  void _busy(String text) {
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => PopScope(
        canPop: false,
        child: AlertDialog(
          content: Row(
            children: [
              const SizedBox(width: 28, height: 28, child: CircularProgressIndicator()),
              const SizedBox(width: 20),
              Expanded(child: Text(text)),
            ],
          ),
        ),
      ),
    );
  }

  void _toast(String text) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

  Future<void> _backup() async {
    _busy('Backup wird erstellt …');
    File file;
    try {
      file = await store.createBackup();
    } catch (e) {
      if (mounted) Navigator.of(context).pop();
      _toast('Backup fehlgeschlagen: $e');
      return;
    }
    if (!mounted) return;
    Navigator.of(context).pop();
    final res = await SharePlus.instance.share(ShareParams(
      files: [XFile(file.path, mimeType: 'application/zip')],
      subject: 'MROSEK Backup',
      text: 'Backup meiner Plattensammlung',
    ));
    if (res.status != ShareResultStatus.dismissed) {
      await store.markBackupDone();
      if (mounted) _toast('Backup erstellt. Am besten in Google Drive aufbewahren.');
    }
  }

  Future<void> _restore() async {
    final picked = await FilePicker.pickFiles(type: FileType.any);
    final path = (picked == null || picked.isEmpty) ? null : picked.first.path;
    if (path == null || !mounted) return;

    final replace = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Backup einspielen'),
        content: const Text('Soll die aktuelle Sammlung ersetzt werden, oder sollen die Platten '
            'aus dem Backup dazukommen? Doppelte werden beim Zusammenführen übersprungen.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c), child: const Text('Abbrechen')),
          TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('Ersetzen')),
          FilledButton(onPressed: () => Navigator.pop(c, false), child: const Text('Zusammenführen')),
        ],
      ),
    );
    if (replace == null || !mounted) return;
    _busy('Backup wird eingespielt …');
    try {
      final n = await store.restoreBackup(path, replace: replace);
      if (mounted) Navigator.of(context).pop();
      _toast(n == 1 ? '1 Platte übernommen.' : '$n Platten übernommen.');
    } on FormatException catch (e) {
      if (mounted) Navigator.of(context).pop();
      _toast(e.message);
    } catch (e) {
      if (mounted) Navigator.of(context).pop();
      _toast('Einspielen fehlgeschlagen: $e');
    }
  }

  // ---------------------------------------------------------- Discogs-Zugang

  Future<void> _discogsZugang() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => const _ZugangDialog(),
    );
    if (ok == true && mounted) _toast('Discogs ist verbunden.');
  }

  Widget? _zugangBanner() {
    if (_tab == 2 || store.hasDiscogs) return null;
    final gold = Theme.of(context).colorScheme.primary;
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 4, 16, 8),
      padding: const EdgeInsets.fromLTRB(14, 10, 10, 10),
      decoration: BoxDecoration(
        color: const Color(0xFF161616),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: gold.withAlpha(120)),
      ),
      child: Row(
        children: [
          Icon(Icons.key_outlined, color: gold),
          const SizedBox(width: 12),
          const Expanded(
            child: Text('Einmal den Discogs-Code eintragen, dann laufen Scanner, Suche und Marktwert.',
                style: TextStyle(fontSize: 14)),
          ),
          const SizedBox(width: 8),
          FilledButton(onPressed: _discogsZugang, child: const Text('Eintragen')),
        ],
      ),
    );
  }

  Widget? _backupBanner() {
    if (_tab != 0 || _backupBannerHidden || store.sammlung.length < 5) return null;
    final last = store.lastBackup;
    final days = last == null ? null : DateTime.now().difference(last).inDays;
    if (days != null && days < 30) return null;
    final gold = Theme.of(context).colorScheme.primary;
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 4, 16, 8),
      padding: const EdgeInsets.fromLTRB(14, 10, 6, 10),
      decoration: BoxDecoration(
        color: const Color(0xFF161616),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: gold.withAlpha(120)),
      ),
      child: Row(
        children: [
          Icon(Icons.cloud_upload_outlined, color: gold),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              days == null
                  ? 'Noch kein Backup. Sichere deine Sammlung in Google Drive.'
                  : 'Letztes Backup vor $days Tagen.',
              style: const TextStyle(fontSize: 14),
            ),
          ),
          TextButton(
            onPressed: () => setState(() => _backupBannerHidden = true),
            child: const Text('Später'),
          ),
          FilledButton(onPressed: _backup, child: const Text('Sichern')),
        ],
      ),
    );
  }

  static const _months = [
    'Jan', 'Feb', 'Mär', 'Apr', 'Mai', 'Jun', 'Jul', 'Aug', 'Sep', 'Okt', 'Nov', 'Dez',
  ];

  /// Zwischenüberschriften passend zur Sortierung.
  String Function(Platte)? _groupOf() {
    if (_search.text.trim().isNotEmpty) return null;
    return switch (store.sortMode) {
      SortMode.artist => (p) => WalletViewLetters.of(p.artist),
      SortMode.album => (p) => WalletViewLetters.of(p.album),
      SortMode.year => (p) =>
          p.year == null ? '–' : "'${((p.year! % 100) ~/ 10 * 10).toString().padLeft(2, '0')}",
      SortMode.added => (p) => _months[p.added.month - 1],
      SortMode.favorites => (p) => p.favorite ? '★' : WalletViewLetters.of(p.artist),
    };
  }

  static List<String> _genresOf(Platte p) =>
      p.genre.split(',').map((g) => g.trim()).where((g) => g.isNotEmpty).toList();

  static int? _decadeOf(Platte p) => p.year == null ? null : (p.year! ~/ 10) * 10;

  List<Platte> _apply(List<Platte> list) {
    final q = _search.text.trim().toLowerCase();
    return list.where((p) {
      if (q.isNotEmpty) {
        final hay = [p.artist, p.album, p.label, p.genre, p.notes, p.barcode, p.place, '${p.year ?? ''}']
            .join(' ')
            .toLowerCase();
        if (!q.split(RegExp(r'\s+')).every(hay.contains)) return false;
      }
      if (_onlyFav && !p.favorite) return false;
      if (_genres.isNotEmpty && !_genresOf(p).any(_genres.contains)) return false;
      if (_decades.isNotEmpty && !_decades.contains(_decadeOf(p))) return false;
      if (_labels.isNotEmpty && !_labels.contains(p.label)) return false;
      return true;
    }).toList();
  }

  Future<void> _openFilter(List<Platte> base) async {
    final genres = (base.expand(_genresOf).toSet().toList()..sort());
    final decades = (base.map(_decadeOf).whereType<int>().toSet().toList()..sort());
    final labels = (base.map((p) => p.label).where((l) => l.isNotEmpty).toSet().toList()..sort());

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (c) => StatefulBuilder(
        builder: (c, setSheet) {
          void toggle<T>(Set<T> set, T v) {
            setSheet(() => set.contains(v) ? set.remove(v) : set.add(v));
            setState(() {});
          }

          Widget group<T>(String title, List<T> values, Set<T> selected, String Function(T) text) {
            if (values.isEmpty) return const SizedBox.shrink();
            return Padding(
              padding: const EdgeInsets.only(bottom: 18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final v in values)
                        FilterChip(
                          label: Text(text(v)),
                          selected: selected.contains(v),
                          onSelected: (_) => toggle(selected, v),
                        ),
                    ],
                  ),
                ],
              ),
            );
          }

          return SafeArea(
            child: ConstrainedBox(
              constraints: BoxConstraints(maxHeight: MediaQuery.of(c).size.height * 0.75),
              child: ListView(
                shrinkWrap: true,
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
                children: [
                  Row(
                    children: [
                      const Expanded(
                        child: Text('Filter',
                            style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
                      ),
                      if (_filterCount > 0)
                        TextButton(
                          onPressed: () {
                            setSheet(() {
                              _onlyFav = false;
                              _genres.clear();
                              _decades.clear();
                              _labels.clear();
                            });
                            setState(() {});
                          },
                          child: const Text('Zurücksetzen'),
                        ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Padding(
                    padding: const EdgeInsets.only(bottom: 18),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: FilterChip(
                        avatar: const Icon(Icons.star, size: 18),
                        label: const Text('Nur Favoriten'),
                        selected: _onlyFav,
                        onSelected: (v) {
                          setSheet(() => _onlyFav = v);
                          setState(() {});
                        },
                      ),
                    ),
                  ),
                  if (genres.isEmpty && decades.isEmpty && labels.isEmpty)
                    const Text('Sobald Platten mit Genre, Jahr oder Label erfasst sind, '
                        'kannst du hier danach filtern.'),
                  group<String>('Genre', genres, _genres, (g) => g),
                  group<int>('Jahrzehnt', decades, _decades, (d) => '${d}er'),
                  group<String>('Label', labels, _labels, (l) => l),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final base = _tab == 1 ? store.wunschliste : store.sammlung;
        final shown = _apply(base);
        final filtered = _search.text.trim().isNotEmpty || _filterCount > 0;
        String n(int c) => _tab == 0
            ? (c == 1 ? '1 Platte' : '$c Platten')
            : (c == 1 ? '1 Wunsch' : '$c Wünsche');
        final countText = filtered ? '${shown.length} von ${n(base.length)}' : n(base.length);

        return Scaffold(
          appBar: _tab == 2 ? null : AppBar(
            title: _searchOpen
                ? TextField(
                    controller: _search,
                    autofocus: true,
                    textInputAction: TextInputAction.search,
                    decoration: const InputDecoration(
                      hintText: 'Interpret, Album, Label …',
                      border: InputBorder.none,
                    ),
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _tab == 0
                          ? Text.rich(
                              TextSpan(children: [
                                TextSpan(text: appName.replaceAll('.', '')),
                                TextSpan(
                                  text: '.',
                                  style: TextStyle(color: Theme.of(context).colorScheme.primary),
                                ),
                              ]),
                              style: const TextStyle(fontWeight: FontWeight.w800, letterSpacing: 2),
                            )
                          : const Text('Wunschliste',
                              style: TextStyle(fontWeight: FontWeight.w800, letterSpacing: 1)),
                      Text(countText,
                          style: const TextStyle(fontSize: 13, color: Color(0xFF8C8577))),
                    ],
                  ),
            actions: [
              if (_tab == 0 && !_searchOpen)
                IconButton(
                  tooltip: 'Zufallsplatte',
                  icon: const Icon(Icons.shuffle),
                  onPressed: _random,
                ),
              IconButton(
                tooltip: _searchOpen ? 'Suche schließen' : 'Suchen',
                icon: Icon(_searchOpen ? Icons.close : Icons.search),
                onPressed: () => setState(() {
                  if (_searchOpen) _search.clear();
                  _searchOpen = !_searchOpen;
                }),
              ),
              IconButton(
                tooltip: 'Filter',
                onPressed: () => _openFilter(base),
                icon: Badge(
                  isLabelVisible: _filterCount > 0,
                  label: Text('$_filterCount'),
                  child: const Icon(Icons.filter_list),
                ),
              ),
              PopupMenuButton<Object>(
                tooltip: 'Mehr',
                onSelected: (v) {
                  if (v is SortMode) {
                    store.setSort(v);
                  } else if (v == 'backup') {
                    _backup();
                  } else if (v == 'restore') {
                    _restore();
                  } else if (v == 'discogs') {
                    _discogsZugang();
                  } else if (v == 'info') {
                    showDialog<void>(
                      context: context,
                      builder: (c) => AlertDialog(
                        title: const Text(appName),
                        content: const Text('Version $buildNumber'),
                        actions: [
                          TextButton(onPressed: () => Navigator.pop(c), child: const Text('OK')),
                        ],
                      ),
                    );
                  }
                },
                itemBuilder: (c) => [
                  const PopupMenuItem<Object>(
                    enabled: false,
                    child: Text('Sortieren nach'),
                  ),
                  for (final m in SortMode.values)
                    CheckedPopupMenuItem<Object>(
                      value: m,
                      checked: store.sortMode == m,
                      child: Text(sortLabels[m]!),
                    ),
                  const PopupMenuDivider(),
                  const PopupMenuItem<Object>(value: 'backup', child: Text('Backup erstellen')),
                  const PopupMenuItem<Object>(value: 'restore', child: Text('Backup einspielen')),
                  const PopupMenuDivider(),
                  const PopupMenuItem<Object>(value: 'discogs', child: Text('Discogs-Zugang')),
                  const PopupMenuItem<Object>(value: 'info', child: Text('Info & Version')),
                ],
              ),
            ],
          ),
          body: Column(
            children: [
              if (_zugangBanner() case final banner?) banner,
              if (_backupBanner() case final banner?) banner,
              Expanded(child: IndexedStack(
            index: _tab,
            children: [
              WalletView(
                items: _tab == 0 ? shown : store.sammlung,
                groupOf: _groupOf(),
                emptyText: filtered && _tab == 0
                    ? 'Keine Platte passt zur Suche oder zum Filter.'
                    : 'Noch keine Platten im Regal.\nTippe unten auf „Platte hinzufügen“.',
              ),
              WalletView(
                items: _tab == 1 ? shown : store.wunschliste,
                groupOf: _groupOf(),
                emptyText: filtered && _tab == 1
                    ? 'Kein Wunsch passt zur Suche oder zum Filter.'
                    : 'Die Wunschliste ist leer.\nWelche Platte fehlt noch?',
              ),
              const StatsScreen(),
            ],
          )),
            ],
          ),
          floatingActionButton: _tab == 2 ? null : FloatingActionButton.extended(
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => EditScreen(wish: _tab == 1)),
            ),
            icon: const Icon(Icons.add),
            label: Text(_tab == 0 ? 'Platte hinzufügen' : 'Wunsch hinzufügen'),
          ),
          bottomNavigationBar: NavigationBar(
            selectedIndex: _tab,
            onDestinationSelected: (i) => setState(() {
              _tab = i;
              _onlyFav = false;
              _genres.clear();
              _decades.clear();
              _labels.clear();
            }),
            destinations: const [
              NavigationDestination(
                  icon: Icon(Icons.album_outlined),
                  selectedIcon: Icon(Icons.album),
                  label: 'Sammlung'),
              NavigationDestination(
                  icon: Icon(Icons.favorite_border),
                  selectedIcon: Icon(Icons.favorite),
                  label: 'Wunschliste'),
              NavigationDestination(
                  icon: Icon(Icons.insights_outlined),
                  selectedIcon: Icon(Icons.insights),
                  label: 'Statistik'),
            ],
          ),
        );
      },
    );
  }
}

/// Discogs-Code einfügen, prüfen und speichern.
class _ZugangDialog extends StatefulWidget {
  const _ZugangDialog();

  @override
  State<_ZugangDialog> createState() => _ZugangDialogState();
}

class _ZugangDialogState extends State<_ZugangDialog> {
  final _code = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final code = _code.text.replaceAll(RegExp(r'\s'), '');
    if (code.isEmpty) {
      setState(() => _error = 'Bitte den Code einfügen.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final problem = await pruefeZugang(code);
    if (!mounted) return;
    if (problem != null) {
      setState(() {
        _busy = false;
        _error = problem;
      });
      return;
    }
    await store.setDiscogsToken(code);
    if (mounted) Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Discogs-Zugang'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(store.hasDiscogs
                ? 'Discogs ist verbunden. Hier kannst du einen neuen Code eintragen.'
                : 'Feld gedrückt halten, „Einfügen“ wählen und speichern. Das ist nur einmal nötig.'),
            const SizedBox(height: 16),
            TextField(
              controller: _code,
              enabled: !_busy,
              autocorrect: false,
              enableSuggestions: false,
              onChanged: (_) {
                if (_error != null) setState(() => _error = null);
              },
              onSubmitted: (_) => _save(),
              decoration: InputDecoration(
                labelText: 'Code',
                errorText: _error,
                errorMaxLines: 3,
                border: const OutlineInputBorder(),
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.of(context).pop(false),
          child: const Text('Abbrechen'),
        ),
        FilledButton(
          onPressed: _busy ? null : _save,
          child: Text(_busy ? 'Prüfe …' : 'Speichern'),
        ),
      ],
    );
  }
}
