import 'dart:convert';
import 'dart:io';

import 'package:archive/archive_io.dart';
import 'package:flutter/foundation.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';

import '../models/platte.dart';
import '../services/discogs.dart' as discogs;

enum SortMode { artist, album, year, added, favorites }

const sortLabels = {
  SortMode.artist: 'Interpret (A–Z)',
  SortMode.album: 'Album (A–Z)',
  SortMode.year: 'Erscheinungsjahr',
  SortMode.added: 'Zuletzt erworben',
  SortMode.favorites: 'Favoriten zuerst',
};

/// Die eine Datenquelle der App. Alles wird lokal auf dem Handy gespeichert.
final store = PlattenStore();

class PlattenStore extends ChangeNotifier {
  final List<Platte> _all = [];
  late Directory _dir;
  bool welcomeShown = false;
  DateTime? lastBackup;
  bool _nmDone = false;
  SortMode sortMode = SortMode.artist;

  File get _dataFile => File('${_dir.path}/platten.json');
  File get _settingsFile => File('${_dir.path}/einstellungen.json');
  Directory get _imageDir => Directory('${_dir.path}/bilder');

  Future<void> load() async {
    _dir = await getApplicationDocumentsDirectory();
    await _imageDir.create(recursive: true);
    try {
      if (await _dataFile.exists()) {
        final list = jsonDecode(await _dataFile.readAsString()) as List;
        _all
          ..clear()
          ..addAll(list.map((e) => Platte.fromJson(e as Map<String, dynamic>)));
      }
    } catch (e) {
      debugPrint('Konnte Sammlung nicht laden: $e');
    }
    try {
      if (await _settingsFile.exists()) {
        final s = jsonDecode(await _settingsFile.readAsString()) as Map;
        welcomeShown = (s['welcomeShown'] ?? false) as bool;
        lastBackup = DateTime.tryParse((s['lastBackup'] ?? '') as String);
        _nmDone = (s['nmDone'] ?? false) as bool;
        discogs.discogsToken = (s['discogsToken'] ?? '') as String;
        sortMode = SortMode.values.firstWhere(
          (m) => m.name == s['sort'],
          orElse: () => SortMode.artist,
        );
      }
    } catch (_) {}
    // Einmalig: fehlenden Zustand auf Near Mint setzen.
    if (!_nmDone) {
      var changed = false;
      for (final p in _all.where((p) => !p.wish)) {
        if (p.condMedia.isEmpty) {
          p.condMedia = 'NM';
          changed = true;
        }
        if (p.condSleeve.isEmpty) {
          p.condSleeve = 'NM';
          changed = true;
        }
      }
      if (changed) await _save();
      _nmDone = true;
      await _saveSettings();
    }
    notifyListeners();
  }

  List<Platte> get sammlung => _sorted(_all.where((p) => !p.wish));
  List<Platte> get wunschliste => _sorted(_all.where((p) => p.wish));

  Platte? byId(String id) {
    for (final p in _all) {
      if (p.id == id) return p;
    }
    return null;
  }

  /// Sortiert wie im Plattenladen: nach Interpret, "The" wird ignoriert.
  static String sortKey(String artist) {
    var s = artist.trim().toLowerCase();
    if (s.startsWith('the ')) s = s.substring(4);
    return s
        .replaceAll('ä', 'a')
        .replaceAll('ö', 'o')
        .replaceAll('ü', 'u')
        .replaceAll('ß', 'ss');
  }

  List<Platte> _sorted(Iterable<Platte> list) {
    final l = list.toList();
    int byArtist(Platte a, Platte b) => sortKey(a.artist).compareTo(sortKey(b.artist));
    int byAlbum(Platte a, Platte b) => sortKey(a.album).compareTo(sortKey(b.album));
    int byYear(Platte a, Platte b) => (a.year ?? 9999).compareTo(b.year ?? 9999);
    l.sort((a, b) {
      final order = switch (sortMode) {
        SortMode.artist => [byArtist, byYear, byAlbum],
        SortMode.album => [byAlbum, byArtist],
        SortMode.year => [byYear, byArtist, byAlbum],
        SortMode.added => [(Platte x, Platte y) => y.added.compareTo(x.added)],
        SortMode.favorites => [
            (Platte x, Platte y) => (y.favorite ? 1 : 0).compareTo(x.favorite ? 1 : 0),
            byArtist,
            byYear,
            byAlbum,
          ],
      };
      for (final f in order) {
        final c = f(a, b);
        if (c != 0) return c;
      }
      return 0;
    });
    return l;
  }

  /// Marktwert einer Platte neu abfragen und speichern.
  Future<void> refreshMarketValue(
      Platte p, Future<({double? value, String currency, String source})> Function(int, String) fetch) async {
    if (!p.canHaveMarketValue) return;
    final r = await fetch(p.discogsId!, p.condMedia);
    p.marketValue = r.value;
    p.marketCurrency = r.currency;
    p.marketSource = r.source;
    p.marketChecked = DateTime.now();
    await upsert(p);
  }

  Future<void> toggleFavorite(Platte p) async {
    p.favorite = !p.favorite;
    await upsert(p);
  }

  Future<void> setSort(SortMode m) async {
    sortMode = m;
    notifyListeners();
    await _saveSettings();
  }

  /// Sucht eine Platte, die es schon gibt (gleicher Barcode oder
  /// gleicher Interpret + Album).
  Platte? findDuplicate({
    required String id,
    required String barcode,
    required String artist,
    required String album,
  }) {
    String n(String s) => s.trim().toLowerCase();
    for (final p in _all) {
      if (p.id == id) continue;
      if (barcode.isNotEmpty && p.barcode == barcode) return p;
      if (n(p.artist) == n(artist) && n(p.album) == n(album)) return p;
    }
    return null;
  }

  String newId() => DateTime.now().microsecondsSinceEpoch.toString();

  Future<void> upsert(Platte p) async {
    final i = _all.indexWhere((e) => e.id == p.id);
    if (i >= 0) {
      _all[i] = p;
    } else {
      _all.add(p);
    }
    notifyListeners();
    await _save();
  }

  Future<void> delete(Platte p) async {
    _all.removeWhere((e) => e.id == p.id);
    for (final path in [p.frontPath, p.backPath]) {
      await deleteImage(path);
    }
    notifyListeners();
    await _save();
  }

  Future<void> moveToCollection(Platte p) async {
    p.wish = false;
    p.added = DateTime.now();
    if (p.condMedia.isEmpty) p.condMedia = 'NM';
    if (p.condSleeve.isEmpty) p.condSleeve = 'NM';
    await upsert(p);
  }

  Future<void> markWelcomeShown() async {
    welcomeShown = true;
    await _saveSettings();
  }

  bool get hasDiscogs => discogs.discogsToken.isNotEmpty;

  /// Der Code bleibt auf dem Handy und kommt bewusst nicht ins Backup.
  Future<void> setDiscogsToken(String token) async {
    discogs.discogsToken = token;
    notifyListeners();
    await _saveSettings();
  }

  Future<void> _saveSettings() async {
    await _settingsFile.writeAsString(
        jsonEncode({
      'welcomeShown': welcomeShown,
      'sort': sortMode.name,
      'lastBackup': lastBackup?.toIso8601String(),
      'nmDone': _nmDone,
      'discogsToken': discogs.discogsToken,
    }));
  }

  /// Kopiert ein aufgenommenes Foto dauerhaft in den App-Speicher.
  Future<String> saveImage(XFile picked, String id, String side) async {
    final ms = DateTime.now().millisecondsSinceEpoch;
    final target = '${_imageDir.path}/${id}_${side}_$ms.jpg';
    await File(picked.path).copy(target);
    return target;
  }

  Future<void> deleteImage(String? path) async {
    if (path == null) return;
    try {
      final f = File(path);
      if (await f.exists()) await f.delete();
    } catch (_) {}
  }

  // ---------------------------------------------------------------- Backup

  /// Packt Sammlung, Wunschliste und Fotos in eine ZIP-Datei.
  Future<File> createBackup() async {
    final tmp = await getTemporaryDirectory();
    final d = DateTime.now();
    final name = 'MROSEK-Backup-${d.year}-${d.month.toString().padLeft(2, '0')}-'
        '${d.day.toString().padLeft(2, '0')}.zip';
    final zipPath = '${tmp.path}/$name';
    final old = File(zipPath);
    if (await old.exists()) await old.delete();

    final entries = <Map<String, dynamic>>[];
    final images = <File>[];
    for (final p in _all) {
      final j = p.toJson();
      for (final key in ['frontPath', 'backPath']) {
        final path = j[key] as String?;
        if (path != null && File(path).existsSync()) {
          final f = File(path);
          images.add(f);
          j[key] = 'bilder/${f.uri.pathSegments.last}';
        } else {
          j[key] = null;
        }
      }
      entries.add(j);
    }
    final meta = File('${tmp.path}/backup.json');
    await meta.writeAsString(jsonEncode({
      'app': 'MROSEK',
      'version': 1,
      'created': d.toIso8601String(),
      'platten': entries,
    }));

    final enc = ZipFileEncoder();
    enc.create(zipPath);
    await enc.addFile(meta, 'backup.json');
    for (final f in images) {
      await enc.addFile(f, 'bilder/${f.uri.pathSegments.last}');
    }
    await enc.close();
    return File(zipPath);
  }

  Future<void> markBackupDone() async {
    lastBackup = DateTime.now();
    notifyListeners();
    await _saveSettings();
  }

  /// Spielt ein Backup ein. [replace]: vorhandene Sammlung ersetzen,
  /// sonst zusammenführen (Doppelte werden übersprungen).
  /// Gibt die Zahl der übernommenen Platten zurück.
  Future<int> restoreBackup(String zipPath, {required bool replace}) async {
    final tmp = await getTemporaryDirectory();
    final out = Directory('${tmp.path}/restore_${DateTime.now().millisecondsSinceEpoch}');
    await out.create(recursive: true);
    try {
      await extractFileToDisk(zipPath, out.path);
      final meta = File('${out.path}/backup.json');
      if (!await meta.exists()) {
        throw const FormatException('Das ist kein MROSEK-Backup.');
      }
      final data = jsonDecode(await meta.readAsString()) as Map<String, dynamic>;
      final list = ((data['platten'] as List?) ?? const [])
          .whereType<Map<String, dynamic>>()
          .toList();

      if (replace) {
        for (final p in [..._all]) {
          await deleteImage(p.frontPath);
          await deleteImage(p.backPath);
        }
        _all.clear();
      }

      var count = 0;
      for (final j in list) {
        final p = Platte.fromJson(j);
        if (!replace &&
            (byId(p.id) != null ||
                findDuplicate(id: p.id, barcode: p.barcode, artist: p.artist, album: p.album) !=
                    null)) {
          continue;
        }
        Future<String?> img(String? rel) async {
          if (rel == null) return null;
          final src = File('${out.path}/$rel');
          if (!await src.exists()) return null;
          final target = '${_imageDir.path}/${src.uri.pathSegments.last}';
          await src.copy(target);
          return target;
        }

        p.frontPath = await img(j['frontPath'] as String?);
        p.backPath = await img(j['backPath'] as String?);
        _all.add(p);
        count++;
      }
      notifyListeners();
      await _save();
      return count;
    } finally {
      try {
        await out.delete(recursive: true);
      } catch (_) {}
    }
  }

  Future<void> _save() async {
    final tmp = File('${_dataFile.path}.tmp');
    await tmp.writeAsString(jsonEncode(_all.map((p) => p.toJson()).toList()));
    await tmp.rename(_dataFile.path);
  }
}
