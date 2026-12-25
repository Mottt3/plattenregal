import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

/// Persönlicher Discogs-Zugang. Wird einmalig in der App eingetragen und nur
/// auf dem Handy gespeichert, steckt also nicht in der öffentlichen APK.
String discogsToken = '';

const _userAgent = 'Plattenregal/0.3 +https://github.com/Mottt3/plattenregal';

class DiscogsException implements Exception {
  DiscogsException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Eine konkrete Pressung (Discogs "release").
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
    this.catno = '',
    this.coverUrl = '',
    this.isMaster = false,
  });

  final int id;
  final bool isMaster;
  final String artist;
  final String album;
  final int? year;
  final String label;
  final String genre;
  final String country;
  final String format;
  final String catno;
  final String coverUrl;
}

/// Ein Album eines Interpreten (Discogs "master" oder einzelnes Release).
class DiscogsAlbum {
  DiscogsAlbum({
    required this.id,
    required this.isMaster,
    required this.artist,
    required this.album,
    this.year,
    this.genre = '',
    this.coverUrl = '',
    this.thumb = '',
  });

  final int id;
  final bool isMaster;
  final String artist;
  final String album;
  final int? year;
  final String genre;
  final String coverUrl;
  final String thumb;
}

String cleanArtist(String a) => a
    .replaceAll(RegExp(r'\s*\(\d+\)$'), '') // "Nirvana (2)" -> "Nirvana"
    .replaceAll(RegExp(r'\*$'), '')
    .trim();

String _listText(dynamic v, {int max = 99}) {
  if (v is List) return v.map((e) => '$e').toSet().take(max).join(', ');
  return '';
}

(String, String) _splitTitle(String title) {
  final i = title.indexOf(' - ');
  if (i <= 0) return ('', title.trim());
  return (cleanArtist(title.substring(0, i)), title.substring(i + 3).trim());
}

String _genreOf(Map<String, dynamic> r) => _listText([
      ...((r['genre'] as List?) ?? const []),
      ...((r['style'] as List?) ?? const []).take(2),
    ], max: 3);

int? _yearOf(dynamic v) => int.tryParse('${v ?? ''}'.split('-').first);

Future<Map<String, dynamic>> _get(String path, Map<String, String> params) async {
  if (discogsToken.isEmpty) {
    throw DiscogsException('Bitte zuerst den Discogs-Zugang eintragen (Menü oben rechts).');
  }
  final http.Response res;
  try {
    res = await http.get(Uri.https('api.discogs.com', path, params), headers: {
      'User-Agent': _userAgent,
      'Authorization': 'Discogs token=$discogsToken',
    }).timeout(const Duration(seconds: 15));
  } catch (_) {
    throw DiscogsException('Keine Verbindung zu Discogs. Ist das Internet an?');
  }
  if (res.statusCode == 401) {
    throw DiscogsException('Discogs lehnt den Code ab. Bitte im Menü oben rechts den Discogs-Zugang neu eintragen.');
  }
  if (res.statusCode == 429) {
    throw DiscogsException('Zu viele Anfragen. Bitte kurz warten.');
  }
  if (res.statusCode != 200) {
    throw DiscogsException('Discogs antwortet gerade nicht (${res.statusCode}).');
  }
  return jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
}

List<Map<String, dynamic>> _results(Map<String, dynamic> data, String key) =>
    ((data[key] as List?) ?? const []).whereType<Map<String, dynamic>>().toList();

DiscogsTreffer _trefferAusSuche(Map<String, dynamic> r) {
  final (artist, album) = _splitTitle((r['title'] ?? '') as String);
  return DiscogsTreffer(
    id: (r['id'] as num?)?.toInt() ?? 0,
    artist: artist,
    album: album,
    year: _yearOf(r['year']),
    label: _listText(r['label'], max: 1),
    genre: _genreOf(r),
    country: (r['country'] ?? '') as String,
    format: _listText(r['format']),
    catno: (r['catno'] ?? '') as String,
    coverUrl: (r['cover_image'] ?? '') as String,
  );
}

/// Kürzt eine Matrixnummer auf die Katalognummer am Anfang:
/// "SHVL 804 A-2" -> "SHVL 804", "PB 41447 A2 UTOPIA MS" -> "PB 41447".
/// Gibt null zurück, wenn nichts zu kürzen ist.
String? matrixStamm(String code) {
  final m = RegExp(r'^(.*?\d{2,})[\s.\-_/]*[A-D](?![A-Z]).*$', caseSensitive: false)
      .firstMatch(code.trim());
  final stamm = m?.group(1)?.trim();
  return (stamm == null || stamm.length < 4) ? null : stamm;
}

/// Sucht Pressungen zu Barcode, Katalognummer oder Matrixnummer.
/// Probiert mehrere Wege, der genaueste zuerst.
Future<List<DiscogsTreffer>> sucheBarcode(String code) async {
  final text = code.trim().replaceAll(RegExp(r'\s+'), ' ');
  final digits = text.replaceAll(RegExp(r'[\s-]'), '');
  final stamm = matrixStamm(text);
  final versuche = <Map<String, String>>[
    if (RegExp(r'^\d{8,14}$').hasMatch(digits)) {'barcode': digits},
    {'catno': text, 'format': 'Vinyl'},
    // Discogs führt Matrixnummern im selben Feld wie Barcodes.
    {'barcode': text, 'format': 'Vinyl'},
    if (stamm != null) {'catno': stamm, 'format': 'Vinyl'},
    if (stamm != null) {'barcode': stamm, 'format': 'Vinyl'},
    {'catno': text},
    {'q': text, 'format': 'Vinyl'},
  ];
  for (final v in versuche) {
    final list = _results(
        await _get('/database/search', {...v, 'type': 'release', 'per_page': '50'}), 'results');
    if (list.isNotEmpty) return list.map(_trefferAusSuche).toList();
  }
  return const [];
}

/// Vorschläge für den Interpreten.
Future<List<String>> sucheInterpreten(String q) async {
  final data = await _get('/database/search', {'q': q, 'type': 'artist', 'per_page': '8'});
  final seen = <String>{};
  return _results(data, 'results')
      .map((r) => cleanArtist((r['title'] ?? '') as String))
      .where((n) => n.isNotEmpty && seen.add(n.toLowerCase()))
      .toList();
}

DiscogsAlbum _albumAus(Map<String, dynamic> r, String artist, bool isMaster) {
  final (a, album) = _splitTitle((r['title'] ?? '') as String);
  return DiscogsAlbum(
    id: (r['id'] as num?)?.toInt() ?? 0,
    isMaster: isMaster,
    artist: a.isEmpty ? artist : a,
    album: album,
    year: _yearOf(r['year']),
    genre: _genreOf(r),
    coverUrl: (r['cover_image'] ?? '') as String,
    thumb: (r['thumb'] ?? '') as String,
  );
}

/// Alle Alben eines Interpreten (bis zu 300), nach Jahr sortiert.
Future<List<DiscogsAlbum>> albenVon(String artist) async {
  final raw = <Map<String, dynamic>>[];
  var isMaster = true;
  for (var page = 1; page <= 3; page++) {
    final data = await _get('/database/search', {
      'artist': artist,
      'type': 'master',
      'per_page': '100',
      'page': '$page',
    });
    final r = _results(data, 'results');
    raw.addAll(r);
    final pages = ((data['pagination'] as Map?)?['pages'] as num?)?.toInt() ?? 1;
    if (r.length < 100 || page >= pages) break;
  }
  if (raw.isEmpty) {
    isMaster = false;
    raw.addAll(_results(
        await _get('/database/search', {
          'artist': artist,
          'type': 'release',
          'format': 'Vinyl',
          'per_page': '100',
        }),
        'results'));
  }
  final seen = <String>{};
  final albums = <DiscogsAlbum>[];
  for (final r in raw) {
    final a = _albumAus(r, artist, isMaster);
    if (a.album.isEmpty || !seen.add(a.album.toLowerCase())) continue;
    albums.add(a);
  }
  albums.sort((x, y) => (x.year ?? 9999).compareTo(y.year ?? 9999));
  return albums;
}

/// Album-Vorschläge beim Tippen (direkt bei Discogs gefragt).
Future<List<DiscogsAlbum>> albumVorschlaege(String artist, String title) async {
  final data = await _get('/database/search', {
    'type': 'master',
    'artist': artist,
    'release_title': title,
    'per_page': '15',
  });
  return _results(data, 'results')
      .map((r) => _albumAus(r, artist, true))
      .where((a) => a.album.isNotEmpty)
      .toList();
}

/// Sucht gezielt nach Interpret + Albumtitel.
Future<List<DiscogsAlbum>> sucheAlbum(String artist, String album) async {
  Future<List<DiscogsAlbum>> run(String type, Map<String, String> extra) async {
    final data = await _get('/database/search', {
      'type': type,
      'per_page': '20',
      ...extra,
    });
    final seen = <String>{};
    final out = <DiscogsAlbum>[];
    for (final r in _results(data, 'results')) {
      final (a, t) = _splitTitle((r['title'] ?? '') as String);
      if (t.isEmpty || !seen.add('${a.toLowerCase()}|${t.toLowerCase()}')) continue;
      out.add(DiscogsAlbum(
        id: (r['id'] as num?)?.toInt() ?? 0,
        isMaster: type == 'master',
        artist: a.isEmpty ? artist : a,
        album: t,
        year: _yearOf(r['year']),
        genre: _genreOf(r),
        coverUrl: (r['cover_image'] ?? '') as String,
        thumb: (r['thumb'] ?? '') as String,
      ));
    }
    return out;
  }

  var list = await run('master', {'artist': artist, 'release_title': album});
  if (list.isEmpty) list = await run('master', {'q': '$artist $album'});
  if (list.isEmpty) {
    list = await run('release', {'artist': artist, 'release_title': album, 'format': 'Vinyl'});
  }
  return list;
}

/// Alle Vinyl-Pressungen eines Albums, älteste zuerst.
Future<List<DiscogsTreffer>> pressungen(DiscogsAlbum a) async {
  if (!a.isMaster) return const [];
  final data = await _get('/masters/${a.id}/versions', {
    'format': 'Vinyl',
    'per_page': '100',
    'sort': 'released',
    'sort_order': 'asc',
  });
  return _results(data, 'versions').map((v) {
    return DiscogsTreffer(
      id: (v['id'] as num?)?.toInt() ?? 0,
      artist: a.artist,
      album: a.album,
      year: _yearOf(v['released']),
      label: (v['label'] ?? '') as String,
      genre: a.genre,
      country: (v['country'] ?? '') as String,
      format: (v['format'] ?? '') as String,
      catno: (v['catno'] ?? '') as String,
      coverUrl: a.coverUrl,
    );
  }).toList();
}

const _gradeNames = {
  'Mint (M)': 'M',
  'Near Mint (NM or M-)': 'NM',
  'Very Good Plus (VG+)': 'VG+',
  'Very Good (VG)': 'VG',
  'Good Plus (G+)': 'G+',
  'Good (G)': 'G',
  'Fair (F)': 'F',
  'Poor (P)': 'P',
};

/// Ergebnis einer Bewertung: Wert, Währung und Quelle.
class Bewertung {
  Bewertung(this.value, this.currency, this.source);
  final double? value;
  final String currency;

  /// 'cond:NM' = Discogs-Preisvorschlag für diesen Zustand, 'lowest' = günstigstes Angebot
  final String source;
}

/// Discogs-Preisvorschläge je Zustand (M, NM, VG+ …).
Future<Map<String, (double, String)>> preisvorschlaege(int releaseId) async {
  final data = await _get('/marketplace/price_suggestions/$releaseId', {});
  final out = <String, (double, String)>{};
  data.forEach((k, v) {
    final code = _gradeNames[k];
    if (code != null && v is Map && v['value'] is num) {
      out[code] = ((v['value'] as num).toDouble(), '${v['currency'] ?? 'EUR'}');
    }
  });
  return out;
}

/// Wert passend zum Zustand; ersatzweise das günstigste Angebot.
Future<Bewertung> bewerte(int releaseId, String condition) async {
  final grade = condition.isEmpty ? 'NM' : condition;
  try {
    final s = await preisvorschlaege(releaseId);
    final hit = s[grade];
    if (hit != null) return Bewertung(hit.$1, hit.$2, 'cond:$grade');
  } on DiscogsException catch (e) {
    if (e.message.contains('Zu viele')) rethrow;
  }
  return Bewertung(await marktwert(releaseId), 'EUR', 'lowest');
}

/// Günstigstes aktuelles Angebot einer Pressung in Euro (null = keins).
Future<double?> marktwert(int releaseId) async {
  final data = await _get('/marketplace/stats/$releaseId', {'curr_abbr': 'EUR'});
  final lp = data['lowest_price'];
  if (lp is Map && lp['value'] is num) return (lp['value'] as num).toDouble();
  return null;
}

/// Titelliste einer Pressung oder eines Albums.
Future<List<Map<String, String>>> titelliste(int id, {bool master = false}) async {
  final data = await _get(master ? '/masters/$id' : '/releases/$id', {});
  return _results(data, 'tracklist')
      .where((t) => (t['type_'] ?? 'track') == 'track')
      .map((t) => {
            'pos': '${t['position'] ?? ''}',
            'title': '${t['title'] ?? ''}',
            'dur': '${t['duration'] ?? ''}',
          })
      .toList();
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

/// Für den Store: Bewertung als Record.
Future<({double? value, String currency, String source})> bewerteRecord(
    int releaseId, String condition) async {
  final b = await bewerte(releaseId, condition);
  return (value: b.value, currency: b.currency, source: b.source);
}

/// Prüft einen Zugangscode. Gibt null zurück, wenn er funktioniert,
/// sonst eine verständliche Fehlermeldung.
Future<String?> pruefeZugang(String token) async {
  try {
    final res = await http.get(Uri.https('api.discogs.com', '/oauth/identity'), headers: {
      'User-Agent': _userAgent,
      'Authorization': 'Discogs token=$token',
    }).timeout(const Duration(seconds: 15));
    if (res.statusCode == 200) return null;
    if (res.statusCode == 401) return 'Dieser Code stimmt nicht. Bitte noch einmal kopieren.';
    return 'Discogs antwortet gerade nicht (${res.statusCode}). Bitte später probieren.';
  } catch (_) {
    return 'Keine Verbindung zu Discogs. Ist das Internet an?';
  }
}
