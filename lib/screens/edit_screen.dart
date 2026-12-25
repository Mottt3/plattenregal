import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../data/store.dart';
import '../models/platte.dart';
import '../services/discogs.dart';
import 'scanner_screen.dart';

/// Neue Platte anlegen oder bestehende bearbeiten.
class EditScreen extends StatefulWidget {
  const EditScreen({super.key, this.existing, required this.wish});

  final Platte? existing;
  final bool wish;

  @override
  State<EditScreen> createState() => _EditScreenState();
}

class _EditScreenState extends State<EditScreen> {
  final _form = GlobalKey<FormState>();
  final _picker = ImagePicker();
  late final TextEditingController _artist, _album, _year, _label, _genre, _notes,
      _format, _country;
  String _barcode = '';
  int? _discogsId;
  bool _discogsMaster = false;
  bool _searching = false;
  late DateTime _bought;
  late final TextEditingController _place, _price;
  String _condMedia = '', _condSleeve = '';

  final _artistFocus = FocusNode();
  final _albumFocus = FocusNode();
  String _artistQuery = '';
  String _albumQuery = '';
  List<DiscogsAlbum> _albumSug = const [];
  Timer? _albumTimer;
  String _albumsFor = '';
  bool _loadingAlbums = false;
  List<DiscogsAlbum> _albums = const [];

  String? _front; // aktueller Pfad (gespeichert)
  String? _back;
  XFile? _newFront; // neu aufgenommen, noch nicht gespeichert
  XFile? _newBack;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final p = widget.existing;
    _artist = TextEditingController(text: p?.artist ?? '');
    _album = TextEditingController(text: p?.album ?? '');
    _year = TextEditingController(text: p?.year?.toString() ?? '');
    _label = TextEditingController(text: p?.label ?? '');
    _genre = TextEditingController(text: p?.genre ?? '');
    _notes = TextEditingController(text: p?.notes ?? '');
    _format = TextEditingController(text: p?.format ?? '');
    _country = TextEditingController(text: p?.country ?? '');
    _barcode = p?.barcode ?? '';
    _bought = p?.added ?? DateTime.now();
    _place = TextEditingController(text: p?.place ?? '');
    _price = TextEditingController(
        text: p?.price == null ? '' : p!.price!.toStringAsFixed(2).replaceAll('.', ','));
    // Standard: Near Mint
    _condMedia = (p == null || p.condMedia.isEmpty) ? 'NM' : p.condMedia;
    _condSleeve = (p == null || p.condSleeve.isEmpty) ? 'NM' : p.condSleeve;
    _discogsId = p?.discogsId;
    _discogsMaster = p?.discogsMaster ?? false;
    _artistFocus.addListener(() {
      if (!_artistFocus.hasFocus) _loadAlbums(_artist.text);
    });
    _albumFocus.addListener(() {
      if (mounted) setState(() {});
      if (_albumFocus.hasFocus) _updateAlbumSuggestions();
    });
    _album.addListener(_updateAlbumSuggestions);
    _front = p?.frontPath;
    _back = p?.backPath;
  }

  @override
  void dispose() {
    for (final c in [_artist, _album, _year, _label, _genre, _notes, _format, _country, _place, _price]) {
      c.dispose();
    }
    _albumTimer?.cancel();
    _artistFocus.dispose();
    _albumFocus.dispose();
    super.dispose();
  }

  Future<void> _pick(bool front) async {
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      builder: (c) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: const Text('Foto aufnehmen'),
              onTap: () => Navigator.pop(c, ImageSource.camera),
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('Aus der Galerie wählen'),
              onTap: () => Navigator.pop(c, ImageSource.gallery),
            ),
          ],
        ),
      ),
    );
    if (source == null) return;
    try {
      final x = await _picker.pickImage(
        source: source,
        maxWidth: 1600,
        maxHeight: 1600,
        imageQuality: 85,
      );
      if (x == null) return;
      setState(() {
        if (front) {
          _newFront = x;
        } else {
          _newBack = x;
        }
      });
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Foto konnte nicht geladen werden: $e')),
      );
    }
  }

  void _toast(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _scan() async {
    final code = await Navigator.of(context).push<String>(
      MaterialPageRoute(builder: (_) => const ScannerScreen()),
    );
    if (code == null || code.isEmpty || !mounted) return;
    setState(() {
      _searching = true;
      // Nur echte Barcodes merken, keine Katalog- oder Matrixnummern.
      final digits = code.replaceAll(RegExp(r'[\s-]'), '');
      if (RegExp(r'^\d{8,14}$').hasMatch(digits)) _barcode = digits;
    });
    try {
      final hits = await sucheBarcode(code);
      if (!mounted) return;
      if (hits.isEmpty) {
        _toast('Dazu hat Discogs nichts gefunden. Versuch es über Interpret und Album.');
        return;
      }
      final hit = hits.length == 1 ? hits.first : await _choose(hits);
      if (hit == null || !mounted) return;
      await _apply(hit);
      _toast('Gefunden: ${hit.artist} – ${hit.album}');
    } on DiscogsException catch (e) {
      _toast(e.message);
    } catch (e) {
      _toast('Suche fehlgeschlagen: $e');
    } finally {
      if (mounted) setState(() => _searching = false);
    }
  }

  /// Übernimmt eine gefundene Pressung ins Formular.
  Future<void> _apply(DiscogsTreffer hit) async {
    setState(() {
      if (hit.artist.isNotEmpty) _artist.text = hit.artist;
      if (hit.album.isNotEmpty) _album.text = hit.album;
      _year.text = hit.year?.toString() ?? '';
      _label.text = hit.label;
      if (hit.genre.isNotEmpty) _genre.text = hit.genre;
      _format.text = hit.format;
      _country.text = hit.country;
      _discogsId = hit.id;
      _discogsMaster = hit.isMaster;
    });
    if (_newFront == null && _front == null) {
      final path = await ladeCover(hit.coverUrl);
      if (path != null && mounted) setState(() => _newFront = XFile(path));
    }
  }

  /// Lädt im Hintergrund alle Alben des Interpreten.
  Future<void> _loadAlbums(String artist) async {
    final a = artist.trim();
    if (a.length < 2 || a.toLowerCase() == _albumsFor.toLowerCase()) return;
    _albumsFor = a;
    setState(() => _loadingAlbums = true);
    try {
      final list = await albenVon(a);
      if (!mounted || _albumsFor != a) return;
      setState(() => _albums = list);
      _updateAlbumSuggestions();
      if (list.isEmpty) _toast('Keine Alben von „$a“ gefunden. Probier „Bei Discogs suchen“.');
    } on DiscogsException catch (e) {
      _albumsFor = '';
      _toast(e.message);
    } catch (e) {
      _albumsFor = '';
      _toast('Alben konnten nicht geladen werden: $e');
    } finally {
      if (mounted) setState(() => _loadingAlbums = false);
    }
  }

  /// Gezielte Suche nach Interpret + Album (Button).
  Future<void> _searchTitle() async {
    final artist = _artist.text.trim(), album = _album.text.trim();
    if (artist.isEmpty || album.isEmpty) {
      _toast('Bitte erst Interpret und Album eintragen.');
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() => _searching = true);
    List<DiscogsAlbum> found;
    try {
      found = await sucheAlbum(artist, album);
    } on DiscogsException catch (e) {
      _toast(e.message);
      if (mounted) setState(() => _searching = false);
      return;
    } catch (e) {
      _toast('Suche fehlgeschlagen: $e');
      if (mounted) setState(() => _searching = false);
      return;
    }
    if (!mounted) return;
    setState(() => _searching = false);
    if (found.isEmpty) {
      _toast('Discogs hat dazu nichts gefunden. Stimmt die Schreibweise?');
      return;
    }
    final pick = found.length == 1 ? found.first : await _chooseAlbum(found);
    if (pick != null && mounted) await _pickAlbum(pick);
  }

  Future<DiscogsAlbum?> _chooseAlbum(List<DiscogsAlbum> list) {
    return showModalBottomSheet<DiscogsAlbum>(
      context: context,
      isScrollControlled: true,
      builder: (c) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.of(c).size.height * 0.7),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Padding(
                padding: EdgeInsets.fromLTRB(20, 20, 20, 8),
                child: Text('Welches Album meinst du?',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
              ),
              Flexible(
                child: ListView(
                  shrinkWrap: true,
                  children: [
                    for (final a in list)
                      ListTile(
                        leading: _thumb(a.thumb),
                        title: Text(a.album),
                        subtitle: Text([a.artist, if (a.year != null) '${a.year}'].join(' · ')),
                        onTap: () => Navigator.pop(c, a),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _thumb(String url) => ClipRRect(
        borderRadius: BorderRadius.circular(4),
        child: SizedBox(
          width: 44,
          height: 44,
          child: url.startsWith('https://')
              ? Image.network(url,
                  fit: BoxFit.cover, errorBuilder: (_, __, ___) => const Icon(Icons.album))
              : const Icon(Icons.album),
        ),
      );

  /// Album gewählt: Pressungen laden und auswählen lassen.
  Future<void> _pickAlbum(DiscogsAlbum a) async {
    FocusScope.of(context).unfocus();
    setState(() {
      _album.text = a.album;
      if (a.genre.isNotEmpty) _genre.text = a.genre;
      _searching = true;
    });
    try {
      final list = await pressungen(a);
      if (!mounted) return;
      if (list.isEmpty) {
        await _apply(DiscogsTreffer(
          id: a.id,
          artist: a.artist,
          album: a.album,
          year: a.year,
          genre: a.genre,
          coverUrl: a.coverUrl,
          isMaster: a.isMaster,
        ));
        return;
      }
      final hit = list.length == 1 ? list.first : await _choose(list);
      if (hit != null && mounted) await _apply(hit);
    } on DiscogsException catch (e) {
      _toast(e.message);
    } catch (e) {
      _toast('Suche fehlgeschlagen: $e');
    } finally {
      if (mounted) setState(() => _searching = false);
    }
  }

  /// Mehrere Pressungen zum selben Barcode: auswählen lassen.
  Future<DiscogsTreffer?> _choose(List<DiscogsTreffer> hits) {
    // Verschiedene Alben in der Liste: Interpret und Titel mit anzeigen.
    final mixed = hits.map((h) => '${h.artist}|${h.album}'.toLowerCase()).toSet().length > 1;
    return showModalBottomSheet<DiscogsTreffer>(
      context: context,
      isScrollControlled: true,
      builder: (c) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.of(c).size.height * 0.7),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Padding(
                padding: EdgeInsets.fromLTRB(20, 20, 20, 8),
                child: Text('Welche Pressung ist es?',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
              ),
              const Padding(
                padding: EdgeInsets.fromLTRB(20, 0, 20, 8),
                child: Text('Tipp: Label und Katalognummer stehen meist auf dem Etikett der Platte.',
                    style: TextStyle(color: Colors.white54, fontSize: 13)),
              ),
              Flexible(
                child: ListView(
                  shrinkWrap: true,
                  children: [
                    for (final h in hits)
                      ListTile(
                        leading: SizedBox(
                          width: 52,
                          child: Text(h.year?.toString() ?? '?',
                              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
                        ),
                        title: Text(mixed
                            ? '${h.artist} – ${h.album}'
                            : [
                                if (h.country.isNotEmpty) h.country,
                                if (h.label.isNotEmpty) h.label,
                              ].join(' · ')),
                        subtitle: Text([
                          if (mixed && h.country.isNotEmpty) h.country,
                          if (mixed && h.label.isNotEmpty) h.label,
                          if (h.catno.isNotEmpty) h.catno,
                          if (h.format.isNotEmpty) h.format,
                        ].join(' · ')),
                        onTap: () => Navigator.pop(c, h),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    final old = widget.existing;
    final id = old?.id ?? store.newId();

    if (old == null) {
      final dup = store.findDuplicate(
        id: id,
        barcode: _barcode,
        artist: _artist.text,
        album: _album.text,
      );
      if (dup != null) {
        final where = dup.wish ? 'auf der Wunschliste' : 'in der Sammlung';
        final go = await showDialog<bool>(
          context: context,
          builder: (c) => AlertDialog(
            icon: const Icon(Icons.copy_all_outlined),
            title: const Text('Schon vorhanden'),
            content: Text('„${dup.album}“ von ${dup.artist} ist bereits $where. '
                'Trotzdem noch einmal speichern?'),
            actions: [
              TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Abbrechen')),
              FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Trotzdem speichern')),
            ],
          ),
        );
        if (go != true) return;
      }
    }

    setState(() => _saving = true);
    var front = _front, back = _back;
    if (_newFront != null) {
      await store.deleteImage(old?.frontPath);
      front = await store.saveImage(_newFront!, id, 'vorne');
    }
    if (_newBack != null) {
      await store.deleteImage(old?.backPath);
      back = await store.saveImage(_newBack!, id, 'hinten');
    }

    final p = Platte(
      id: id,
      artist: _artist.text.trim(),
      album: _album.text.trim(),
      year: int.tryParse(_year.text.trim()),
      label: _label.text.trim(),
      genre: _genre.text.trim(),
      notes: _notes.text.trim(),
      format: _format.text.trim(),
      country: _country.text.trim(),
      barcode: _barcode,
      discogsId: _discogsId,
      discogsMaster: _discogsMaster,
      tracks: (old != null && old.discogsId == _discogsId) ? old.tracks : [],
      place: _place.text.trim(),
      price: double.tryParse(_price.text.trim().replaceAll('€', '').replaceAll(',', '.').trim()),
      condMedia: _condMedia,
      condSleeve: _condSleeve,
      frontPath: front,
      backPath: back,
      wish: old?.wish ?? widget.wish,
      favorite: old?.favorite ?? false,
      // Wert bleibt, solange Pressung und Zustand gleich sind.
      marketValue: old != null && old.discogsId == _discogsId && old.condMedia == _condMedia
          ? old.marketValue
          : null,
      marketChecked: old != null && old.discogsId == _discogsId && old.condMedia == _condMedia
          ? old.marketChecked
          : null,
      marketSource: old != null && old.discogsId == _discogsId && old.condMedia == _condMedia
          ? old.marketSource
          : '',
      marketCurrency: old?.marketCurrency ?? 'EUR',
      added: _bought,
    );
    await store.upsert(p);
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final isNew = widget.existing == null;
    final title = isNew ? (widget.wish ? 'Neuer Wunsch' : 'Neue Platte') : 'Bearbeiten';

    return Scaffold(
      appBar: AppBar(
        title: Text(title),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: FilledButton(
              onPressed: _saving ? null : _save,
              child: const Text('Speichern'),
            ),
          ),
        ],
      ),
      body: Form(
        key: _form,
        autovalidateMode: AutovalidateMode.onUserInteraction,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 40),
          children: [
            _ScanButton(searching: _searching, onTap: _searching ? null : _scan),
            if (_barcode.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text('Barcode: $_barcode',
                    style: const TextStyle(color: Colors.white54, fontSize: 13)),
              ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: _PhotoTile(
                    label: 'Vorderseite',
                    file: _newFront?.path ?? _front,
                    onTap: () => _pick(true),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _PhotoTile(
                    label: 'Rückseite',
                    file: _newBack?.path ?? _back,
                    onTap: () => _pick(false),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),
            _artistField(),
            _albumField(),
            Align(
              alignment: Alignment.centerLeft,
              child: FilledButton.tonalIcon(
                onPressed: _searching ? null : _searchTitle,
                icon: const Icon(Icons.search),
                label: const Text('Bei Discogs suchen'),
              ),
            ),
            const SizedBox(height: 18),
            _field(_year, 'Erscheinungsjahr', number: true),
            _field(_label, 'Label'),
            _field(_genre, 'Genre'),
            _field(_format, 'Pressung / Format'),
            _field(_country, 'Land'),
            if (!(widget.existing?.wish ?? widget.wish)) ...[
              _section('Zustand'),
              _condition('Zustand Platte', _condMedia, (v) => setState(() => _condMedia = v)),
              _condition('Zustand Cover', _condSleeve, (v) => setState(() => _condSleeve = v)),
              _section('Kauf'),
              _dateField(),
              _field(_place, 'Gekauft bei (Laden, Flohmarkt, Online …)'),
              _priceField(),
            ],
            _section('Sonstiges'),
            _field(_notes, 'Notizen', lines: 4),
          ],
        ),
      ),
    );
  }

  Widget _artistField() {
    return RawAutocomplete<String>(
      textEditingController: _artist,
      focusNode: _artistFocus,
      optionsBuilder: (v) async {
        final q = v.text.trim();
        if (q.length < 2 || !_artistFocus.hasFocus) return const <String>[];
        _artistQuery = q;
        await Future<void>.delayed(const Duration(milliseconds: 400));
        if (_artistQuery != q) return const <String>[];
        try {
          final names = await sucheInterpreten(q);
          return names.where((n) => n.toLowerCase() != q.toLowerCase() || names.length > 1);
        } catch (_) {
          return const <String>[];
        }
      },
      onSelected: (name) {
        _artist.text = name;
        FocusScope.of(context).unfocus();
        _loadAlbums(name);
      },
      fieldViewBuilder: (ctx, ctrl, focus, onSubmit) => _field(
        ctrl,
        'Interpret',
        required: true,
        focus: focus,
        hint: 'Tippen – Vorschläge kommen von Discogs',
      ),
      optionsViewBuilder: (ctx, onSel, options) => _optionsView<String>(
        options,
        onSel,
        (n) => ListTile(
          dense: true,
          leading: const Icon(Icons.person_outline),
          title: Text(n, style: const TextStyle(fontSize: 16)),
        ),
      ),
    );
  }

  /// Vorschläge unter dem Album-Feld: eigene Liste plus Discogs-Nachfrage.
  void _updateAlbumSuggestions() {
    if (!mounted) return;
    final q = _album.text.trim().toLowerCase();
    final local = _albums.where((a) => a.album.toLowerCase().contains(q)).toList();
    setState(() => _albumSug = local);
    _albumTimer?.cancel();
    final artist = _artist.text.trim();
    if (q.length < 3 || artist.isEmpty || local.length >= 5) return;
    _albumQuery = q;
    _albumTimer = Timer(const Duration(milliseconds: 450), () async {
      try {
        final remote = await albumVorschlaege(artist, _album.text.trim());
        if (!mounted || _albumQuery != q) return;
        final seen = _albumSug.map((a) => a.album.toLowerCase()).toSet();
        setState(() => _albumSug = [
              ..._albumSug,
              ...remote.where((a) => seen.add(a.album.toLowerCase())),
            ]);
      } catch (_) {}
    });
  }

  Widget _albumField() {
    final show = _albumFocus.hasFocus && _albumSug.isNotEmpty;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _field(
          _album,
          'Album',
          required: true,
          focus: _albumFocus,
          hint: _loadingAlbums
              ? 'Lade Alben …'
              : _albums.isNotEmpty
                  ? '${_albums.length} Alben gefunden'
                  : null,
          suffix: _loadingAlbums
              ? const Padding(
                  padding: EdgeInsets.all(14),
                  child: SizedBox(
                      width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)),
                )
              : null,
        ),
        if (show)
          TextFieldTapRegion(
            child: Container(
              margin: const EdgeInsets.only(bottom: 14),
              constraints: const BoxConstraints(maxHeight: 320),
              decoration: BoxDecoration(
                color: const Color(0xFF262626),
                borderRadius: BorderRadius.circular(12),
              ),
              clipBehavior: Clip.antiAlias,
              child: ListView(
                padding: EdgeInsets.zero,
                shrinkWrap: true,
                children: [
                  for (final a in _albumSug)
                    ListTile(
                      leading: _thumb(a.thumb),
                      title: Text(a.album),
                      subtitle: a.year != null ? Text('${a.year}') : null,
                      onTap: () => _pickAlbum(a),
                    ),
                ],
              ),
            ),
          ),
      ],
    );
  }

  Widget _optionsView<T extends Object>(
    Iterable<T> options,
    AutocompleteOnSelected<T> onSelected,
    Widget Function(T) tile,
  ) {
    return Align(
      alignment: Alignment.topLeft,
      child: Material(
        color: const Color(0xFF262626),
        elevation: 8,
        borderRadius: BorderRadius.circular(12),
        clipBehavior: Clip.antiAlias,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: 320,
            maxWidth: MediaQuery.of(context).size.width - 40,
          ),
          child: ListView(
            padding: EdgeInsets.zero,
            shrinkWrap: true,
            children: [
              for (final o in options) InkWell(onTap: () => onSelected(o), child: tile(o)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _section(String title) => Padding(
        padding: const EdgeInsets.only(top: 10, bottom: 12),
        child: Text(title,
            style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: Theme.of(context).colorScheme.primary)),
      );

  Widget _condition(String label, String value, ValueChanged<String> onChanged) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: DropdownButtonFormField<String>(
        initialValue: value,
        isExpanded: true,
        decoration: InputDecoration(labelText: label, border: const OutlineInputBorder()),
        items: [
          const DropdownMenuItem(value: '', child: Text('– nicht angegeben –')),
          for (final e in conditionGrades.entries)
            DropdownMenuItem(value: e.key, child: Text(e.value, overflow: TextOverflow.ellipsis)),
        ],
        onChanged: (v) => onChanged(v ?? ''),
      ),
    );
  }

  Widget _dateField() {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: InkWell(
        borderRadius: BorderRadius.circular(4),
        onTap: () async {
          final d = await showDatePicker(
            context: context,
            initialDate: _bought,
            firstDate: DateTime(1950),
            lastDate: DateTime.now().add(const Duration(days: 1)),
            helpText: 'Wann gekauft?',
          );
          if (d != null) setState(() => _bought = d);
        },
        child: InputDecorator(
          decoration: const InputDecoration(
            labelText: 'Gekauft am',
            border: OutlineInputBorder(),
            suffixIcon: Icon(Icons.calendar_today_outlined),
          ),
          child: Text(formatDate(_bought), style: const TextStyle(fontSize: 16)),
        ),
      ),
    );
  }

  Widget _priceField() {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: TextFormField(
        controller: _price,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        decoration: const InputDecoration(
          labelText: 'Preis',
          suffixText: '€',
          border: OutlineInputBorder(),
        ),
        validator: (v) {
          final t = (v ?? '').trim().replaceAll('€', '').replaceAll(',', '.').trim();
          if (t.isEmpty) return null;
          return double.tryParse(t) == null ? 'Bitte eine Zahl wie 24,99 eingeben' : null;
        },
      ),
    );
  }

  Widget _field(TextEditingController c, String label,
      {bool required = false,
      bool number = false,
      int lines = 1,
      FocusNode? focus,
      String? hint,
      Widget? suffix}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: TextFormField(
        controller: c,
        focusNode: focus,
        maxLines: lines,
        keyboardType: number ? TextInputType.number : TextInputType.text,
        textCapitalization:
            number ? TextCapitalization.none : TextCapitalization.sentences,
        decoration: InputDecoration(
          labelText: required ? '$label *' : label,
          helperText: hint,
          suffixIcon: suffix,
          border: const OutlineInputBorder(),
        ),
        validator: (v) {
          final t = (v ?? '').trim();
          if (required && t.isEmpty) return 'Bitte ausfüllen';
          if (number && t.isNotEmpty) {
            final n = int.tryParse(t);
            if (n == null || n < 1900 || n > 2100) return 'Bitte ein Jahr wie 1977 eingeben';
          }
          return null;
        },
      ),
    );
  }
}

class _PhotoTile extends StatelessWidget {
  const _PhotoTile({required this.label, required this.file, required this.onTap});

  final String label;
  final String? file;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final has = file != null && File(file!).existsSync();
    return AspectRatio(
      aspectRatio: 1,
      child: Material(
        color: const Color(0xFF1C1C1C),
        borderRadius: BorderRadius.circular(14),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (has) Image.file(File(file!), fit: BoxFit.cover, cacheWidth: 600),
              if (!has)
                Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(Icons.add_a_photo_outlined, size: 32, color: Colors.white60),
                    const SizedBox(height: 8),
                    Text(label, style: const TextStyle(color: Colors.white60)),
                  ],
                ),
              if (has)
                Positioned(
                  left: 8,
                  bottom: 8,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: Colors.black54,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(label, style: const TextStyle(fontSize: 12)),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ScanButton extends StatelessWidget {
  const _ScanButton({required this.searching, required this.onTap});
  final bool searching;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: scheme.primaryContainer,
      borderRadius: BorderRadius.circular(16),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              SizedBox(
                width: 36,
                height: 36,
                child: searching
                    ? const Padding(
                        padding: EdgeInsets.all(6),
                        child: CircularProgressIndicator(strokeWidth: 3),
                      )
                    : Icon(Icons.qr_code_scanner, size: 32, color: scheme.onPrimaryContainer),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(searching ? 'Suche bei Discogs …' : 'Barcode scannen',
                        style: TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w700,
                            color: scheme.onPrimaryContainer)),
                    const SizedBox(height: 2),
                    Text('Oder Katalog-/Matrixnummer – füllt alles automatisch aus',
                        style: TextStyle(fontSize: 13, color: scheme.onPrimaryContainer)),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
