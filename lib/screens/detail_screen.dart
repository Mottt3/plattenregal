import 'dart:io';

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../data/store.dart';
import '../models/platte.dart';
import '../services/discogs.dart';
import '../widgets/record_card.dart';
import 'edit_screen.dart';

class DetailScreen extends StatelessWidget {
  const DetailScreen({super.key, required this.id});
  final String id;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final p = store.byId(id);
        if (p == null) return const Scaffold();
        return Scaffold(
          appBar: AppBar(
            actions: [
              IconButton(
                tooltip: p.favorite ? 'Kein Favorit mehr' : 'Als Favorit markieren',
                icon: Icon(p.favorite ? Icons.star : Icons.star_border),
                onPressed: () => store.toggleFavorite(p),
              ),
              IconButton(
                tooltip: 'Bearbeiten',
                icon: const Icon(Icons.edit_outlined),
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => EditScreen(existing: p, wish: p.wish)),
                ),
              ),
              IconButton(
                tooltip: 'Löschen',
                icon: const Icon(Icons.delete_outline),
                onPressed: () => _confirmDelete(context, p),
              ),
            ],
          ),
          body: ListView(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 40),
            children: [
              Hero(
                tag: 'card-${p.id}',
                child: _Covers(platte: p),
              ),
              const SizedBox(height: 22),
              Text(p.artist,
                  style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w800, height: 1.1)),
              const SizedBox(height: 4),
              Text(p.album, style: const TextStyle(fontSize: 18, color: Colors.white70)),
              const SizedBox(height: 18),
              _InfoTable(platte: p),
              if (p.canHaveMarketValue) _MarketValue(platte: p),
              if (p.discogsId != null || p.tracks.isNotEmpty) _Tracklist(platte: p),
              if (p.notes.trim().isNotEmpty) ...[
                const SizedBox(height: 18),
                const Text('Notizen', style: TextStyle(color: Colors.white54, fontSize: 13)),
                const SizedBox(height: 4),
                Text(p.notes, style: const TextStyle(fontSize: 16, height: 1.4)),
              ],
              const SizedBox(height: 26),
              FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFF1DB954),
                  foregroundColor: Colors.black,
                  minimumSize: const Size.fromHeight(52),
                ),
                onPressed: () => _openSpotify(context, p),
                icon: const Icon(Icons.play_arrow_rounded),
                label: const Text('Auf Spotify anhören',
                    style: TextStyle(fontWeight: FontWeight.w700)),
              ),
              if (p.wish) ...[
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(52)),
                  onPressed: () async {
                    await store.moveToCollection(p);
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text('„${p.album}“ ist jetzt in der Sammlung.')),
                      );
                      Navigator.of(context).pop();
                    }
                  },
                  icon: const Icon(Icons.check),
                  label: const Text('Gekauft – in die Sammlung'),
                ),
              ],
            ],
          ),
        );
      },
    );
  }

  Future<void> _openSpotify(BuildContext context, Platte p) async {
    final query = '${p.artist} ${p.album}'.trim();
    final uri = Uri.https('open.spotify.com', '/search/$query');
    final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!ok && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Spotify konnte nicht geöffnet werden.')),
      );
    }
  }

  Future<void> _confirmDelete(BuildContext context, Platte p) async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Platte löschen?'),
        content: Text('„${p.album}“ von ${p.artist} wird mit den Fotos entfernt.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Abbrechen')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Löschen')),
        ],
      ),
    );
    if (yes == true) {
      if (context.mounted) Navigator.of(context).pop();
      await store.delete(p);
    }
  }
}

/// Vorder- und Rückseite zum Wischen.
class _Covers extends StatefulWidget {
  const _Covers({required this.platte});
  final Platte platte;

  @override
  State<_Covers> createState() => _CoversState();
}

class _CoversState extends State<_Covers> {
  int _page = 0;

  @override
  Widget build(BuildContext context) {
    final p = widget.platte;
    final sides = <String?>[p.frontPath, p.backPath];
    final labels = ['Vorderseite', 'Rückseite'];

    return Material(
      color: Colors.transparent,
      child: Column(
        children: [
          AspectRatio(
            aspectRatio: 1,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(18),
              child: PageView.builder(
                itemCount: 2,
                onPageChanged: (i) => setState(() => _page = i),
                itemBuilder: (_, i) {
                  final path = sides[i];
                  if (path != null && File(path).existsSync()) {
                    return Image.file(File(path), fit: BoxFit.cover);
                  }
                  return Container(
                    color: colorFor(p.artist),
                    alignment: Alignment.center,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.photo_camera_outlined,
                            size: 48, color: Colors.white.withAlpha(150)),
                        const SizedBox(height: 8),
                        Text('Kein Foto der ${labels[i]}',
                            style: const TextStyle(color: Colors.white70)),
                      ],
                    ),
                  );
                },
              ),
            ),
          ),
          const SizedBox(height: 10),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              for (var i = 0; i < 2; i++)
                AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  margin: const EdgeInsets.symmetric(horizontal: 4),
                  width: _page == i ? 22 : 8,
                  height: 8,
                  decoration: BoxDecoration(
                    color: _page == i ? Colors.white : Colors.white30,
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
              const SizedBox(width: 10),
              Text(labels[_page], style: const TextStyle(color: Colors.white54, fontSize: 13)),
            ],
          ),
        ],
      ),
    );
  }
}

class _InfoTable extends StatelessWidget {
  const _InfoTable({required this.platte});
  final Platte platte;

  @override
  Widget build(BuildContext context) {
    final rows = <(String, String)>[
      if (platte.year != null) ('Jahr', '${platte.year}'),
      if (platte.label.isNotEmpty) ('Label', platte.label),
      if (platte.genre.isNotEmpty) ('Genre', platte.genre),
      if (platte.format.isNotEmpty) ('Pressung', platte.format),
      if (platte.country.isNotEmpty) ('Land', platte.country),
      if (platte.barcode.isNotEmpty) ('Barcode', platte.barcode),
      if (platte.condMedia.isNotEmpty) ('Zustand Platte', platte.condMedia),
      if (platte.condSleeve.isNotEmpty) ('Zustand Cover', platte.condSleeve),
      (platte.wish ? 'Auf der Liste seit' : 'Gekauft am', formatDate(platte.added)),
      if (platte.place.isNotEmpty) ('Gekauft bei', platte.place),
      if (platte.price != null) ('Preis', formatPrice(platte.price!)),
    ];
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      decoration: BoxDecoration(
        color: const Color(0xFF1C1C1C),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        children: [
          for (final r in rows)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Row(
                children: [
                  SizedBox(
                    width: 130,
                    child: Text(r.$1, style: const TextStyle(color: Colors.white54)),
                  ),
                  Expanded(child: Text(r.$2, style: const TextStyle(fontSize: 16))),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// Titelliste: wird einmal von Discogs geladen und dann gespeichert.
class _Tracklist extends StatefulWidget {
  const _Tracklist({required this.platte});
  final Platte platte;

  @override
  State<_Tracklist> createState() => _TracklistState();
}

class _TracklistState extends State<_Tracklist> {
  bool _loading = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    if (widget.platte.tracks.isEmpty) _load();
  }

  Future<void> _load() async {
    final p = widget.platte;
    if (p.discogsId == null) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final t = await titelliste(p.discogsId!, master: p.discogsMaster);
      if (t.isNotEmpty) {
        p.tracks = t;
        await store.upsert(p);
      }
    } on DiscogsException catch (e) {
      _error = e.message;
    } catch (_) {
      _error = 'Titelliste konnte nicht geladen werden.';
    }
    if (mounted) setState(() => _loading = false);
  }

  @override
  Widget build(BuildContext context) {
    final tracks = widget.platte.tracks;
    return Padding(
      padding: const EdgeInsets.only(top: 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Titelliste', style: TextStyle(color: Colors.white54, fontSize: 13)),
          const SizedBox(height: 6),
          if (_loading)
            const Padding(
              padding: EdgeInsets.all(12),
              child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
            )
          else if (tracks.isEmpty)
            Row(
              children: [
                Expanded(
                  child: Text(_error ?? 'Keine Titelliste vorhanden.',
                      style: const TextStyle(color: Colors.white60)),
                ),
                if (_error != null)
                  TextButton(onPressed: _load, child: const Text('Nochmal')),
              ],
            )
          else
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              decoration: BoxDecoration(
                color: const Color(0xFF1C1C1C),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Column(
                children: [
                  for (final t in tracks)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          SizedBox(
                            width: 36,
                            child: Text(t['pos'] ?? '',
                                style: const TextStyle(color: Colors.white54)),
                          ),
                          Expanded(
                            child: Text(t['title'] ?? '', style: const TextStyle(fontSize: 15)),
                          ),
                          if ((t['dur'] ?? '').isNotEmpty)
                            Text(t['dur']!, style: const TextStyle(color: Colors.white54)),
                        ],
                      ),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// Marktwert von Discogs: wird automatisch aktualisiert, wenn älter als 7 Tage.
class _MarketValue extends StatefulWidget {
  const _MarketValue({required this.platte});
  final Platte platte;

  @override
  State<_MarketValue> createState() => _MarketValueState();
}

class _MarketValueState extends State<_MarketValue> {
  bool _loading = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    if (widget.platte.marketValueStale) _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      await store.refreshMarketValue(widget.platte, bewerteRecord);
    } on DiscogsException catch (e) {
      _error = e.message;
    } catch (_) {
      _error = 'Marktwert konnte nicht geladen werden.';
    }
    if (mounted) setState(() => _loading = false);
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.platte;
    final gold = Theme.of(context).colorScheme.primary;
    String text;
    if (_loading) {
      text = 'Wird abgefragt …';
    } else if (_error != null) {
      text = _error!;
    } else if (p.marketValue != null) {
      text = p.marketSource == 'lowest' ? 'ab ${p.marketValueText}' : 'ca. ${p.marketValueText}';
    } else if (p.marketChecked != null) {
      text = 'Gerade kein Angebot auf Discogs';
    } else {
      text = '–';
    }
    return Container(
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.fromLTRB(16, 12, 6, 12),
      decoration: BoxDecoration(
        color: const Color(0xFF1C1C1C),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          Icon(Icons.sell_outlined, color: gold),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                    p.marketSource.startsWith('cond:')
                        ? 'Marktwert bei Zustand ${p.marketSource.substring(5)}'
                        : 'Marktwert (Discogs)',
                    style: const TextStyle(color: Colors.white54, fontSize: 13)),
                const SizedBox(height: 2),
                Text(text,
                    style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                        color: p.marketValue != null && !_loading ? gold : null)),
                if (p.marketChecked != null && !_loading)
                  Text(
                      'Stand ${formatDate(p.marketChecked!)} · '
                      '${p.marketSource == 'lowest' ? 'günstigstes Angebot (Zustand unbekannt)' : 'Discogs-Preisvorschlag'}',
                      style: const TextStyle(color: Colors.white38, fontSize: 12)),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Aktualisieren',
            onPressed: _loading ? null : _load,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
    );
  }
}
