import 'package:flutter/material.dart';

import '../data/store.dart';
import '../models/platte.dart';
import '../screens/detail_screen.dart';
import 'record_card.dart';

/// Gestapelte Karten wie in einer Wallet-App.
/// 1. Antippen: Karte fährt im Stapel aus. 2. Antippen: Detailseite.
class WalletView extends StatefulWidget {
  const WalletView({
    super.key,
    required this.items,
    required this.emptyText,
    this.showIndex = false,
  });

  final List<Platte> items;
  final String emptyText;

  /// Buchstaben als Zwischenüberschriften (bei Sortierung nach Interpret)
  final bool showIndex;

  @override
  State<WalletView> createState() => _WalletViewState();
}

class _WalletViewState extends State<WalletView> {
  static const double _visible = 74;

  final _scroll = ScrollController();
  String? _expanded;

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  static String letterOf(Platte p) {
    final key = PlattenStore.sortKey(p.artist);
    final l = key.isEmpty ? '#' : key[0].toUpperCase();
    return RegExp('[A-Z]').hasMatch(l) ? l : '#';
  }

  void _tap(Platte p, bool last, BuildContext itemContext) {
    if (last || _expanded == p.id) {
      Navigator.of(context).push(MaterialPageRoute(builder: (_) => DetailScreen(id: p.id)));
      return;
    }
    setState(() => _expanded = p.id);
    Future.delayed(const Duration(milliseconds: 280), () {
      if (!mounted || !itemContext.mounted) return;
      Scrollable.ensureVisible(
        itemContext,
        duration: const Duration(milliseconds: 250),
        alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final items = widget.items;
    final theme = Theme.of(context);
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
                widget.emptyText,
                textAlign: TextAlign.center,
                style: const TextStyle(color: Color(0xFF8C8577), fontSize: 16),
              ),
            ],
          ),
        ),
      );
    }

    bool header(int i) =>
        widget.showIndex && (i == 0 || letterOf(items[i]) != letterOf(items[i - 1]));

    return ListView.builder(
      controller: _scroll,
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 120),
      itemCount: items.length,
      itemBuilder: (context, i) {
        final p = items[i];
        final last = i == items.length - 1;
        final open = last || p.id == _expanded;
        // Vor einer neuen Buchstabengruppe die Karte sauber abschneiden.
        final clip = !open && i + 1 < items.length && header(i + 1);

        final Widget card = Builder(
          builder: (itemContext) => TweenAnimationBuilder<double>(
            tween: Tween(end: open ? 1.0 : _visible / cardHeight),
            duration: const Duration(milliseconds: 260),
            curve: Curves.easeOutCubic,
            builder: (_, f, child) => Align(
              alignment: Alignment.topCenter,
              heightFactor: f,
              child: child,
            ),
            child: Padding(
              padding: EdgeInsets.only(bottom: open && !last ? 10 : 0),
              child: RecordCard(
                platte: p,
                hint: p.id == _expanded && !last,
                onTap: () => _tap(p, last, itemContext),
              ),
            ),
          ),
        );
        final body = clip ? ClipRect(child: card) : card;
        if (!header(i)) return body;

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              color: theme.scaffoldBackgroundColor,
              padding: EdgeInsets.fromLTRB(4, i == 0 ? 0 : 14, 4, 8),
              child: Text(
                letterOf(p),
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 1.5,
                  color: theme.colorScheme.primary,
                ),
              ),
            ),
            body,
          ],
        );
      },
    );
  }
}
