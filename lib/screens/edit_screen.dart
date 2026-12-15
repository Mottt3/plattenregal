import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../data/store.dart';
import '../models/platte.dart';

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
  late final TextEditingController _artist, _album, _year, _label, _genre, _notes;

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
    _front = p?.frontPath;
    _back = p?.backPath;
  }

  @override
  void dispose() {
    for (final c in [_artist, _album, _year, _label, _genre, _notes]) {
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

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _saving = true);

    final old = widget.existing;
    final id = old?.id ?? store.newId();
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
