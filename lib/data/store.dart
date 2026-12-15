import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';

import '../models/platte.dart';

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
        sortMode = SortMode.values.firstWhere(
          (m) => m.name == s['sort'],
          orElse: () => SortMode.artist,
        );
      }
    } catch (_) {}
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
  Future<void> refreshMarketValue(Platte p, Future<double?> Function(int) fetch) async {
    if (!p.canHaveMarketValue) return;
    p.marketValue = await fetch(p.discogsId!);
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
    await upsert(p);
  }

  Future<void> markWelcomeShown() async {
    welcomeShown = true;
    await _saveSettings();
  }

  Future<void> _saveSettings() async {
    await _settingsFile.writeAsString(
        jsonEncode({'welcomeShown': welcomeShown, 'sort': sortMode.name}));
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

  Future<void> _save() async {
    final tmp = File('${_dataFile.path}.tmp');
    await tmp.writeAsString(jsonEncode(_all.map((p) => p.toJson()).toList()));
    await tmp.rename(_dataFile.path);
  }
}
