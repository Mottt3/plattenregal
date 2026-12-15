import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

/// Wird beim Bauen aus dem GitHub-Secret DISCOGS_TOKEN eingesetzt.
const discogsToken = String.fromEnvironment('DISCOGS_TOKEN');

const _userAgent = 'Plattenregal/0.2 +https://github.com/Mottt3/plattenregal';

class DiscogsException implements Exception {
  DiscogsException(this.message);
  final String message;
  @override
  String toString() => message;
}

class DiscogsTreffer {
  DiscogsTreffer({
    required this.id,
    required this.artist,
    required this.album,
    this.year,
    this.label = '',
    this.genre = '',
    this.country = '',
    this.format = '',
    this.coverUrl = '',
  });

  final int id;
  final String artist;
  final String album;
  final int? year;
  final String label;
  final String genre;
  final String country;
  final String format;
  final String coverUrl;
}

String _cleanArtist(String a) => a
    .replaceAll(RegExp(r'\s*\(\d+\)$'), '') // "Nirvana (2)" -> "Nirvana"
    .replaceAll(RegExp(r'\*$'), '')
    .trim();

String _listText(dynamic v, {int max = 99}) {
  if (v is List) {
    return v.map((e) => '$e').toSet().take(max).join(', ');
  }
  return '';
}

/// Sucht Pressungen zu einem Barcode.
Future<List<DiscogsTreffer>> sucheBarcode(String barcode) async {
  if (discogsToken.isEmpty) {
    throw DiscogsException('Der Discogs-Zugang fehlt noch in dieser App-Version.');
  }
  final uri = Uri.https('api.discogs.com', '/database/search', {
    'barcode': barcode,
    'type': 'release',
    'per_page': '20',
  });
  final http.Response res;
  try {
    res = await http.get(uri, headers: {
      'User-Agent': _userAgent,
      'Authorization': 'Discogs token=$discogsToken',
    }).timeout(const Duration(seconds: 15));
  } catch (_) {
    throw DiscogsException('Keine Verbindung zu Discogs. Ist das Internet an?');
  }
  if (res.statusCode == 401) {
    throw DiscogsException('Discogs lehnt den Zugang ab (Token ungültig).');
  }
  if (res.statusCode == 429) {
    throw DiscogsException('Zu viele Anfragen. Bitte kurz warten.');
  }
  if (res.statusCode != 200) {
    throw DiscogsException('Discogs antwortet gerade nicht (${res.statusCode}).');
  }

  final data = jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
  final results = (data['results'] as List?) ?? const [];
  return results.whereType<Map<String, dynamic>>().map((r) {
    final title = (r['title'] ?? '') as String;
    final i = title.indexOf(' - ');
    final artist = i > 0 ? title.substring(0, i) : title;
    final album = i > 0 ? title.substring(i + 3) : '';
    final genres = [
      ...((r['genre'] as List?) ?? const []),
      ...((r['style'] as List?) ?? const []).take(2),
    ];
    return DiscogsTreffer(
      id: (r['id'] as num?)?.toInt() ?? 0,
      artist: _cleanArtist(artist),
      album: album.trim(),
      year: int.tryParse('${r['year'] ?? ''}'),
      label: _listText(r['label'], max: 1),
      genre: _listText(genres, max: 3),
      country: (r['country'] ?? '') as String,
      format: _listText(r['format']),
      coverUrl: (r['cover_image'] ?? '') as String,
    );
  }).toList();
}

/// Lädt das Cover von Discogs in eine temporäre Datei.
Future<String?> ladeCover(String url) async {
  if (!url.startsWith('https://') || url.endsWith('spacer.gif')) return null;
  try {
    final res = await http
        .get(Uri.parse(url), headers: {'User-Agent': _userAgent})
        .timeout(const Duration(seconds: 20));
    if (res.statusCode != 200 || res.bodyBytes.length < 2000) return null;
    final dir = await getTemporaryDirectory();
    final f = File('${dir.path}/discogs_${DateTime.now().millisecondsSinceEpoch}.jpg');
    await f.writeAsBytes(res.bodyBytes);
    return f.path;
  } catch (_) {
    return null;
  }
}
