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

  /// Buchstaben-Leiste am Rand (sinnvoll bei Sortierung nach Interpret)
  final bool showIndex;

  @override
  State<WalletView> createState() => _WalletViewState();
}

class _WalletViewState extends State<WalletView> {
  static const double _visible = 74;
  static const double _topPad = 8;

  final _scroll = ScrollController();
  String? _expanded;

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _openDetail(Platte p) {
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => DetailScreen(id: p.id)));
  }

  void _tap(Platte p, bool last, BuildContext itemContext) {
    if (last || _expanded == p.id) {
      _openDetail(p);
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

  /// Erster Listenplatz je Anfangsbuchstabe des Interpreten.
  Map<String, int> _letters() {
    final map = <String, int>{};
    for (var i = 0; i < widget.items.length; i++) {
      final key = PlattenStore.sortKey(widget.items[i].artist);
      var l = key.isEmpty ? '#' : key[0].toUpperCase();
      if (!RegExp('[A-Z]').hasMatch(l)) l = '#';
      map.putIfAbsent(l, () => i);
    }
    return map;
  }

  void _jumpTo(int index) {
    if (!_scroll.hasClients) return;
    var offset = _topPad + index * _visible;
    final exp = widget.items.indexWhere((p) => p.id == _expanded);
    if (exp >= 0 && exp < index) offset += cardHeight - _visible;
    _scroll.jumpTo(offset.clamp(0, _scroll.position.maxScrollExtent));
  }

  @override
  Widget build(BuildContext context) {
    final items = widget.items;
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
                style: const TextStyle(color: Colors.white60, fontSize: 16),
              ),
            ],
          ),
        ),
      );
    }

    final letters = widget.showIndex && items.length >= 8 ? _letters() : <String, int>{};
    final withBar = letters.length > 1;

    return Stack(
      children: [
        ListView.builder(
          controller: _scroll,
          padding: EdgeInsets.fromLTRB(16, _topPad, withBar ? 30 : 16, 120),
          itemCount: items.length,
          itemBuilder: (context, i) {
            final p = items[i];
            final last = i == items.length - 1;
            final open = last || p.id == _expanded;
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
                  child: RecordCard(
                    platte: p,
                    hint: p.id == _expanded && !last,
                    onTap: () => _tap(p, last, itemContext),
                  ),
                ),
              ),
            );
          },
        ),
        if (withBar)
          Positioned(
            right: 2,
            top: 8,
            bottom: 96,
            width: 24,
            child: _LetterBar(
              letters: letters.keys.toList(),
              onLetter: (l) => _jumpTo(letters[l]!),
            ),
          ),
      ],
    );
  }
}

class _LetterBar extends StatelessWidget {
  const _LetterBar({required this.letters, required this.onLetter});

  final List<String> letters;
  final ValueChanged<String> onLetter;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, box) {
        void pick(double y) {
          final i = (y / box.maxHeight * letters.length).floor().clamp(0, letters.length - 1);
          onLetter(letters[i]);
        }

        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: (d) => pick(d.localPosition.dy),
          onVerticalDragUpdate: (d) => pick(d.localPosition.dy),
          child: Column(
            children: [
              for (final l in letters)
                Expanded(
                  child: Center(
                    child: Text(
                      l,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: Theme.of(context).colorScheme.primary,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}
