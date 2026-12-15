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
  bool _searching = false;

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
    _discogsId = p?.discogsId;
    _front = p?.frontPath;
    _back = p?.backPath;
  }

  @override
  void dispose() {
    for (final c in [_artist, _album, _year, _label, _genre, _notes, _format, _country]) {
      c.dispose();
    }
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
      _barcode = code;
    });
    try {
      final hits = await sucheBarcode(code);
      if (!mounted) return;
      if (hits.isEmpty) {
        _toast('Zu diesem Barcode hat Discogs nichts gefunden. Bitte von Hand ausfüllen.');
        return;
      }
      final hit = hits.length == 1 ? hits.first : await _choose(hits);
      if (hit == null || !mounted) return;
      setState(() {
        _artist.text = hit.artist;
        _album.text = hit.album;
        _year.text = hit.year?.toString() ?? '';
        _label.text = hit.label;
        _genre.text = hit.genre;
        _format.text = hit.format;
        _country.text = hit.country;
        _discogsId = hit.id;
      });
      if (_newFront == null && _front == null) {
        final path = await ladeCover(hit.coverUrl);
        if (path != null && mounted) setState(() => _newFront = XFile(path));
      }
      _toast('Gefunden: ${hit.artist} – ${hit.album}');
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
              Flexible(
                child: ListView(
                  shrinkWrap: true,
                  children: [
                    for (final h in hits)
                      ListTile(
                        title: Text('${h.artist} – ${h.album}'),
                        subtitle: Text([
                          if (h.year != null) '${h.year}',
                          if (h.country.isNotEmpty) h.country,
                          if (h.label.isNotEmpty) h.label,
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
      frontPath: front,
      backPath: back,
      wish: old?.wish ?? widget.wish,
      added: old?.added,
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
            _field(_artist, 'Interpret', required: true),
            _field(_album, 'Album', required: true),
            _field(_year, 'Erscheinungsjahr', number: true),
            _field(_label, 'Label'),
            _field(_genre, 'Genre'),
            _field(_format, 'Pressung / Format'),
            _field(_country, 'Land'),
            _field(_notes, 'Notizen', lines: 4),
          ],
        ),
      ),
    );
  }

  Widget _field(TextEditingController c, String label,
      {bool required = false, bool number = false, int lines = 1}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: TextFormField(
        controller: c,
        maxLines: lines,
        keyboardType: number ? TextInputType.number : TextInputType.text,
        textCapitalization:
            number ? TextCapitalization.none : TextCapitalization.sentences,
        decoration: InputDecoration(
          labelText: required ? '$label *' : label,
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
                    Text('Füllt Interpret, Album, Jahr & Co. automatisch aus',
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
