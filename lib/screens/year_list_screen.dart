import 'dart:io';

import 'package:flutter/material.dart';

import '../data/store.dart';
import '../models/platte.dart';
import 'detail_screen.dart';

/// Alle Platten der Sammlung nach Erscheinungsjahr, gruppiert nach Jahrzehnt.
class YearListScreen extends StatefulWidget {
  const YearListScreen({super.key});

  @override
  State<YearListScreen> createState() => _YearListScreenState();
}

class _YearListScreenState extends State<YearListScreen> {
  bool _newestFirst = false;

  static String _group(Platte p) => p.year == null ? 'Ohne Jahr' : '${(p.year! ~/ 10) * 10}er';

  @override
  Widget build(BuildContext context) {
    final gold = Theme.of(context).colorScheme.primary;
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final all = store.sammlung;
        final dated = all.where((p) => p.year != null).toList()
          ..sort((a, b) {
            final c = _newestFirst ? b.year!.compareTo(a.year!) : a.year!.compareTo(b.year!);
            return c != 0
                ? c
                : PlattenStore.sortKey(a.artist).compareTo(PlattenStore.sortKey(b.artist));
          });
        final items = [...dated, ...all.where((p) => p.year == null)];

        return Scaffold(
          appBar: AppBar(
            title: const Text('Zeitreise'),
            actions: [
              TextButton.icon(
                onPressed: () => setState(() => _newestFirst = !_newestFirst),
                icon: const Icon(Icons.swap_vert),
                label: Text(_newestFirst ? 'Neueste zuerst' : 'Älteste zuerst'),
              ),
              const SizedBox(width: 8),
            ],
          ),
          body: ListView.builder(
            padding: const EdgeInsets.fromLTRB(8, 0, 8, 40),
            itemCount: items.length,
            itemBuilder: (context, i) {
              final p = items[i];
              final hasCover = p.frontPath != null && File(p.frontPath!).existsSync();
              final tile = ListTile(
                leading: ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: SizedBox(
                    width: 48,
                    height: 48,
                    child: hasCover
                        ? Image.file(File(p.frontPath!), fit: BoxFit.cover, cacheWidth: 150)
                        : Container(
                            color: const Color(0xFF1C1C1C),
                            child: const Icon(Icons.album, color: Colors.white24),
                          ),
                  ),
                ),
                title: Text(p.artist, maxLines: 1, overflow: TextOverflow.ellipsis),
                subtitle: Text(p.album, maxLines: 1, overflow: TextOverflow.ellipsis),
                trailing: Text(
                  p.year?.toString() ?? '–',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: p.year == null ? Colors.white38 : gold,
                  ),
                ),
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => DetailScreen(id: p.id)),
                ),
              );
              if (i > 0 && _group(items[i - 1]) == _group(p)) return tile;
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 18, 16, 6),
                    child: Text(_group(p),
                        style: TextStyle(color: gold, fontWeight: FontWeight.w700)),
                  ),
                  tile,
                ],
              );
            },
          ),
        );
      },
    );
  }
}
