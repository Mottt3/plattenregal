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
    this.groupOf,
  });

  final List<Platte> items;
  final String emptyText;

  /// Liefert die Zwischenüberschrift (Buchstabe, Jahrzehnt, Monat) einer Platte
  final String Function(Platte)? groupOf;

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

    final g = widget.groupOf;
    bool header(int i) => g != null && (i == 0 || g(items[i]) != g(items[i - 1]));

    return ListView.builder(
      controller: _scroll,
      padding: EdgeInsets.fromLTRB(16, 8, g != null ? 4 : 16, 120),
      itemCount: items.length,
      itemBuilder: (context, i) {
        final p = items[i];
        final last = i == items.length - 1;
        final open = last || p.id == _expanded;
        final showLetter = header(i);

        return Builder(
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
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: RecordCard(
                      platte: p,
                      hint: p.id == _expanded && !last,
                      onTap: () => _tap(p, last, itemContext),
                    ),
                  ),
                  if (g != null)
                    SizedBox(
                      width: 30,
                      child: showLetter
                          ? Padding(
                              padding: const EdgeInsets.only(top: 16),
                              child: Text(
                                g(p),
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: theme.colorScheme.primary,
                                ),
                              ),
                            )
                          : null,
                    ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Anfangsbuchstabe für die Zwischenüberschriften ("The" wird ignoriert).
class WalletViewLetters {
  static String of(String text) {
    final key = PlattenStore.sortKey(text);
    final l = key.isEmpty ? '#' : key[0].toUpperCase();
    return RegExp('[A-Z]').hasMatch(l) ? l : '#';
  }
}
