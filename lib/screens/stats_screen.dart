import 'package:flutter/material.dart';

import '../data/store.dart';
import '../models/platte.dart';
import '../services/discogs.dart';
import 'detail_screen.dart';
import 'value_list_screen.dart';

/// Statistiken und Wert der Sammlung.
class StatsScreen extends StatefulWidget {
  const StatsScreen({super.key});

  @override
  State<StatsScreen> createState() => _StatsScreenState();
}

class _StatsScreenState extends State<StatsScreen> {
  bool _updating = false;
  bool _cancel = false;
  int _done = 0, _total = 0;

  static const _months = [
    'Jan', 'Feb', 'Mär', 'Apr', 'Mai', 'Jun', 'Jul', 'Aug', 'Sep', 'Okt', 'Nov', 'Dez',
  ];

  @override
  void dispose() {
    _cancel = true;
    super.dispose();
  }

  /// Alle Marktwerte nacheinander abfragen (Discogs erlaubt ~60 Anfragen pro Minute).
  Future<void> _updateAll() async {
    final todo = store.sammlung.where((p) => p.canHaveMarketValue).toList();
    if (todo.isEmpty) return;
    setState(() {
      _updating = true;
      _cancel = false;
      _done = 0;
      _total = todo.length;
    });
    String? error;
    for (final p in todo) {
      if (_cancel || !mounted) break;
      try {
        await store.refreshMarketValue(p, bewerteRecord);
      } on DiscogsException catch (e) {
        error = e.message;
        if (e.message.contains('Zu viele')) {
          await Future<void>.delayed(const Duration(seconds: 30));
        }
      } catch (_) {}
      if (!mounted) return;
      setState(() => _done++);
      await Future<void>.delayed(const Duration(milliseconds: 1100));
    }
    if (!mounted) return;
    setState(() => _updating = false);
    if (error != null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final gold = Theme.of(context).colorScheme.primary;
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final all = store.sammlung;
        if (all.isEmpty) {
          return Scaffold(
            appBar: AppBar(title: const Text('Statistiken')),
            body: const Center(
              child: Text('Erfasse ein paar Platten,\ndann gibt es hier Zahlen.',
                  textAlign: TextAlign.center, style: TextStyle(color: Color(0xFF8C8577))),
            ),
          );
        }

        final withValue = all.where((p) => p.marketValue != null).toList();
        final value = withValue.fold<double>(0, (s, p) => s + p.marketValue!);
        final withPrice = all.where((p) => p.price != null).toList();
        final spent = withPrice.fold<double>(0, (s, p) => s + p.price!);
        final canValue = all.where((p) => p.canHaveMarketValue).length;

        Map<String, int> count(Iterable<String> keys) {
          final m = <String, int>{};
          for (final k in keys) {
            if (k.isNotEmpty) m[k] = (m[k] ?? 0) + 1;
          }
          return m;
        }

        final artists = count(all.map((p) => p.artist));
        final genres = count(all.expand(
            (p) => p.genre.split(',').map((g) => g.trim())));
        final decades = count(all.where((p) => p.year != null).map((p) => '${(p.year! ~/ 10) * 10}er'));
        final years = all.where((p) => p.year != null).toList()
          ..sort((a, b) => a.year!.compareTo(b.year!));
        final mostValuable = [...withValue]..sort((a, b) => b.marketValue!.compareTo(a.marketValue!));

        final now = DateTime.now();
        final monthly = <String, int>{};
        for (var i = 11; i >= 0; i--) {
          final d = DateTime(now.year, now.month - i);
          monthly['${_months[d.month - 1]} ${d.year % 100}'] = all
              .where((p) => p.added.year == d.year && p.added.month == d.month)
              .length;
        }

        return Scaffold(
          appBar: AppBar(title: const Text('Statistiken')),
          body: ListView(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 40),
            children: [
              GridView.count(
                crossAxisCount: 2,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                mainAxisSpacing: 12,
                crossAxisSpacing: 12,
                childAspectRatio: 1.55,
                children: [
                  _Tile('Platten', '${all.length}',
                      sub: '${all.where((p) => p.favorite).length} Favoriten'),
                  _Tile('Marktwert', formatPrice(value),
                      sub: '${withValue.length} von ${all.length} bewertet', gold: true),
                  _Tile('Ausgegeben', formatPrice(spent),
                      sub: '${withPrice.length} mit Preis'),
                  _Tile(
                    'Ø Preis',
                    withPrice.isEmpty ? '–' : formatPrice(spent / withPrice.length),
                    sub: 'pro Platte',
                  ),
                ],
              ),
              const SizedBox(height: 12),
              if (canValue > 0)
                _updating
                    ? Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          LinearProgressIndicator(value: _total == 0 ? null : _done / _total),
                          const SizedBox(height: 6),
                          Row(
                            children: [
                              Expanded(
                                child: Text('Marktwerte: $_done von $_total abgefragt',
                                    style: const TextStyle(color: Colors.white60, fontSize: 13)),
                              ),
                              TextButton(
                                onPressed: () => setState(() => _cancel = true),
                                child: const Text('Stopp'),
                              ),
                            ],
                          ),
                        ],
                      )
                    : OutlinedButton.icon(
                        onPressed: _updateAll,
                        icon: const Icon(Icons.refresh),
                        label: Text('Alle Marktwerte aktualisieren ($canValue)'),
                      ),
              const Padding(
                padding: EdgeInsets.only(top: 6),
                child: Text(
                  'Marktwert = Discogs-Preisvorschlag für den eingetragenen Zustand der Platte, '
                  'sonst das günstigste Angebot. Ein Richtwert.',
                  style: TextStyle(color: Colors.white38, fontSize: 12),
                ),
              ),
              if (mostValuable.isNotEmpty)
                InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => const ValueListScreen()),
                  ),
                  child: _Section('Wertvollste Platten', [
                    for (final p in mostValuable.take(3))
                      _Line('${p.artist} – ${p.album}', p.marketValueText, gold: gold),
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text('Alle Platten nach Wert',
                                style: TextStyle(color: gold, fontWeight: FontWeight.w600)),
                          ),
                          Icon(Icons.chevron_right, color: gold),
                        ],
                      ),
                    ),
                  ]),
                ),
              _Section('Top-Interpreten', _bars(artists, gold, 5)),
              if (genres.isNotEmpty) _Section('Genres', _bars(genres, gold, 6)),
              if (decades.isNotEmpty)
                _Section('Jahrzehnte', _bars(decades, gold, 12, sortByKey: true)),
              if (years.isNotEmpty)
                _Section('Älteste Platte', [_yearLine(context, years.first, gold)]),
              if (years.length > 1)
                _Section('Neueste Platte', [_yearLine(context, years.last, gold)]),
              _Section('Neu im Regal (12 Monate)', _bars(monthly, gold, 12, keepOrder: true)),
            ],
          ),
        );
      },
    );
  }

  Widget _yearLine(BuildContext context, Platte p, Color gold) => InkWell(
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => DetailScreen(id: p.id)),
        ),
        child: _Line('${p.artist} – ${p.album}', '${p.year}', gold: gold),
      );

  List<Widget> _bars(Map<String, int> m, Color gold, int max,
      {bool sortByKey = false, bool keepOrder = false}) {
    final entries = m.entries.toList();
    if (sortByKey) {
      entries.sort((a, b) => a.key.compareTo(b.key));
    } else if (!keepOrder) {
      entries.sort((a, b) => b.value.compareTo(a.value));
    }
    final shown = keepOrder || sortByKey ? entries : entries.take(max).toList();
    final top = shown.fold<int>(1, (s, e) => e.value > s ? e.value : s);
    return [
      for (final e in shown)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 5),
          child: Row(
            children: [
              SizedBox(
                width: 120,
                child: Text(e.key, maxLines: 1, overflow: TextOverflow.ellipsis),
              ),
              Expanded(
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: FractionallySizedBox(
                    widthFactor: e.value == 0 ? 0.01 : e.value / top,
                    child: Container(
                      height: 12,
                      decoration: BoxDecoration(
                        color: gold.withAlpha(e.value == 0 ? 40 : 220),
                        borderRadius: BorderRadius.circular(6),
                      ),
                    ),
                  ),
                ),
              ),
              SizedBox(
                width: 32,
                child: Text('${e.value}',
                    textAlign: TextAlign.right, style: const TextStyle(color: Colors.white70)),
              ),
            ],
          ),
        ),
    ];
  }
}

class _Tile extends StatelessWidget {
  const _Tile(this.label, this.value, {this.sub, this.gold = false});
  final String label, value;
  final String? sub;
  final bool gold;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFF161616),
        borderRadius: BorderRadius.circular(14),
        border: gold ? Border.all(color: Theme.of(context).colorScheme.primary, width: 1) : null,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(label, style: const TextStyle(color: Colors.white54, fontSize: 13)),
          const SizedBox(height: 4),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(value,
                style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w800,
                  color: gold ? Theme.of(context).colorScheme.primary : null,
                )),
          ),
          if (sub != null)
            Text(sub!,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: Colors.white38, fontSize: 12)),
        ],
      ),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section(this.title, this.children);
  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 26),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title,
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: Theme.of(context).colorScheme.primary,
              )),
          const SizedBox(height: 8),
          ...children,
        ],
      ),
    );
  }
}

class _Line extends StatelessWidget {
  const _Line(this.left, this.right, {required this.gold});
  final String left, right;
  final Color gold;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Expanded(child: Text(left, maxLines: 1, overflow: TextOverflow.ellipsis)),
          const SizedBox(width: 12),
          Text(right, style: TextStyle(color: gold, fontWeight: FontWeight.w700)),
        ],
      ),
    );
  }
}
