import 'dart:io';

import 'package:flutter/material.dart';

import '../data/store.dart';
import '../models/platte.dart';
import 'detail_screen.dart';

/// Alle Platten der Sammlung, die wertvollste zuerst.
class ValueListScreen extends StatelessWidget {
  const ValueListScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final gold = Theme.of(context).colorScheme.primary;
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final all = store.sammlung;
        final rated = all.where((p) => p.marketValue != null).toList()
          ..sort((a, b) => b.marketValue!.compareTo(a.marketValue!));
        final unrated = all.where((p) => p.marketValue == null).toList();
        final items = [...rated, ...unrated];

        return Scaffold(
          appBar: AppBar(title: const Text('Nach Wert')),
          body: ListView.builder(
            padding: const EdgeInsets.fromLTRB(8, 4, 8, 40),
            itemCount: items.length,
            itemBuilder: (context, i) {
              final p = items[i];
              final hasCover = p.frontPath != null && File(p.frontPath!).existsSync();
              final tile = ListTile(
                leading: SizedBox(
                  width: 88,
                  child: Row(
                    children: [
                      SizedBox(
                        width: 32,
                        child: Text(
                          p.marketValue == null ? '' : '${i + 1}',
                          textAlign: TextAlign.center,
                          style: const TextStyle(color: Colors.white54, fontSize: 14),
                        ),
                      ),
                      const SizedBox(width: 8),
                      ClipRRect(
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
                    ],
                  ),
                ),
                title: Text(p.artist, maxLines: 1, overflow: TextOverflow.ellipsis),
                subtitle: Text(p.album, maxLines: 1, overflow: TextOverflow.ellipsis),
                trailing: Text(
                  p.marketValueText,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: p.marketValue == null ? Colors.white38 : gold,
                  ),
                ),
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => DetailScreen(id: p.id)),
                ),
              );
              if (i != rated.length) return tile;
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 20, 16, 8),
                    child: Text('Noch ohne Marktwert',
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
