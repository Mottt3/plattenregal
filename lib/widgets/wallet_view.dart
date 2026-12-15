import 'package:flutter/material.dart';

import '../models/platte.dart';
import '../screens/detail_screen.dart';
import 'record_card.dart';

/// Gestapelte Karten wie in einer Wallet-App.
/// Jede Karte zeigt nur ihren oberen Streifen, die unterste ganz.
class WalletView extends StatelessWidget {
  const WalletView({super.key, required this.items, required this.emptyText});

  final List<Platte> items;
  final String emptyText;

  static const double _visible = 74;

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.album, size: 72, color: Colors.white.withAlpha(60)),
              const SizedBox(height: 16),
              Text(
                emptyText,
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.white60, fontSize: 16),
              ),
            ],
          ),
        ),
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 120),
      itemCount: items.length,
      itemBuilder: (context, i) {
        final p = items[i];
        final last = i == items.length - 1;
        final card = RecordCard(
          platte: p,
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute(builder: (_) => DetailScreen(id: p.id)),
          ),
        );
        if (last) return card;
        return Align(
          alignment: Alignment.topCenter,
          heightFactor: _visible / cardHeight,
          child: card,
        );
      },
    );
  }
}
