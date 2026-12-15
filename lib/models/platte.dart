class Platte {
  Platte({
    required this.id,
    required this.artist,
    required this.album,
    this.year,
    this.label = '',
    this.genre = '',
    this.notes = '',
    this.frontPath,
    this.backPath,
    this.wish = false,
    DateTime? added,
  }) : added = added ?? DateTime.now();

  final String id;
  String artist;
  String album;
  int? year;
  String label;
  String genre;
  String notes;
  String? frontPath;
  String? backPath;

  /// true = steht auf der Wunschliste, false = in der Sammlung
  bool wish;
  DateTime added;

  Map<String, dynamic> toJson() => {
        'id': id,
        'artist': artist,
        'album': album,
        'year': year,
        'label': label,
        'genre': genre,
        'notes': notes,
        'frontPath': frontPath,
        'backPath': backPath,
        'wish': wish,
        'added': added.toIso8601String(),
      };

  factory Platte.fromJson(Map<String, dynamic> j) => Platte(
        id: j['id'] as String,
        artist: (j['artist'] ?? '') as String,
        album: (j['album'] ?? '') as String,
        year: j['year'] as int?,
        label: (j['label'] ?? '') as String,
        genre: (j['genre'] ?? '') as String,
        notes: (j['notes'] ?? '') as String,
        frontPath: j['frontPath'] as String?,
        backPath: j['backPath'] as String?,
        wish: (j['wish'] ?? false) as bool,
        added: DateTime.tryParse((j['added'] ?? '') as String),
      );
}
