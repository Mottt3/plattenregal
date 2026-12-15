import 'dart:io';

import 'package:flutter/material.dart';

import '../models/platte.dart';

const double cardHeight = 220;

const _palette = [
  Color(0xFFB23A2E),
  Color(0xFF2E5EAA),
  Color(0xFF2F7D5B),
  Color(0xFF8A4FB0),
  Color(0xFFC9822B),
  Color(0xFF2B8A9A),
  Color(0xFF9C2F62),
  Color(0xFF4F5D75),
];

Color colorFor(String s) {
  var h = 0;
  for (final c in s.codeUnits) {
    h = (h * 31 + c) & 0x7fffffff;
  }
  return _palette[h % _palette.length];
}

/// Eine Karte im Wallet-Stapel. Oben stehen Interpret und Album,
/// damit sie auch im Stapel lesbar bleiben.
class RecordCard extends StatelessWidget {
  const RecordCard({super.key, required this.platte, this.onTap, this.hint = false});

  final Platte platte;
  final VoidCallback? onTap;

  /// Ausgefahrene Karte: Hinweis zum zweiten Antippen zeigen
  final bool hint;

  @override
  Widget build(BuildContext context) {
    final base = colorFor(platte.artist);
    final hasCover = platte.frontPath != null && File(platte.frontPath!).existsSync();

    return Hero(
      tag: 'card-${platte.id}',
      child: Material(
        color: Colors.transparent,
        child: Container(
          height: cardHeight,
          foregroundDecoration: hint
              ? BoxDecoration(
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: const Color(0xFFC9A45C), width: 1.2),
                )
              : null,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            boxShadow: const [
              BoxShadow(color: Colors.black54, blurRadius: 14, offset: Offset(0, -2)),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(18),
            child: InkWell(
              onTap: onTap,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if (hasCover)
                    Image.file(
                      File(platte.frontPath!),
                      fit: BoxFit.cover,
                      cacheWidth: 900,
                    )
                  else
                    _VinylBackground(color: base),
                  const DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [Color(0xDD000000), Color(0x00000000)],
                        stops: [0, 0.55],
                      ),
                    ),
                  ),
                  if (hint)
                    Positioned(
                      right: 12,
                      bottom: 12,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                        decoration: BoxDecoration(
                          color: Colors.black87,
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text('Details', style: TextStyle(color: Colors.white, fontSize: 12)),
                            SizedBox(width: 4),
                            Icon(Icons.chevron_right, size: 16, color: Colors.white),
                          ],
                        ),
                      ),
                    ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(18, 14, 18, 14),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                platte.artist,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 19,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                platte.album,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(color: Colors.white70, fontSize: 14),
                              ),
                            ],
                          ),
                        ),
                        if (platte.favorite)
                          const Padding(
                            padding: EdgeInsets.only(left: 8, top: 3),
                            child: Icon(Icons.star, size: 16, color: Color(0xFFC9A45C)),
                          ),
                        if (platte.year != null)
                          Padding(
                            padding: const EdgeInsets.only(left: 8, top: 2),
                            child: Text(
                              '${platte.year}',
                              style: const TextStyle(
                                color: Colors.white70,
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _VinylBackground extends StatelessWidget {
  const _VinylBackground({required this.color});
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [color, Color.lerp(color, Colors.black, 0.45)!],
        ),
      ),
      child: Align(
        alignment: const Alignment(0.85, 0.9),
        child: Icon(Icons.album, size: 120, color: Colors.black.withAlpha(70)),
      ),
    );
  }
}
