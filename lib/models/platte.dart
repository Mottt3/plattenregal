class Platte {
  Platte({
    required this.id,
    required this.artist,
    required this.album,
    this.year,
    this.label = '',
    this.genre = '',
    this.notes = '',
    this.barcode = '',
    this.country = '',
    this.format = '',
    this.discogsId,
    this.discogsMaster = false,
    List<Map<String, String>>? tracks,
    this.place = '',
    this.price,
    this.condMedia = '',
    this.condSleeve = '',
    this.frontPath,
    this.backPath,
    this.wish = false,
    this.favorite = false,
    DateTime? added,
  })  : added = added ?? DateTime.now(),
        tracks = tracks ?? [];

  final String id;
  String artist;
  String album;
  int? year;
  String label;
  String genre;
  String notes;
  String barcode;
  String country;

  /// Pressung / Format, z. B. "Vinyl, LP, Album, Reissue"
  String format;
  int? discogsId;

  /// true, wenn discogsId ein Album ("master") statt einer Pressung ist
  bool discogsMaster;

  /// Titelliste von Discogs: {pos, title, dur}
  List<Map<String, String>> tracks;

  /// Kaufinfos: Laden/Ort und Preis in Euro. Das Kaufdatum ist [added].
  String place;
  double? price;

  /// Zustand nach Goldmine-Skala (M, NM, VG+, VG, G+, G, F, P)
  String condMedia;
  String condSleeve;
  String? frontPath;
  String? backPath;

  /// true = steht auf der Wunschliste, false = in der Sammlung
  bool wish;
  bool favorite;
  DateTime added;

  Map<String, dynamic> toJson() => {
        'id': id,
        'artist': artist,
        'album': album,
        'year': year,
        'label': label,
        'genre': genre,
        'notes': notes,
        'barcode': barcode,
        'country': country,
        'format': format,
        'discogsId': discogsId,
        'discogsMaster': discogsMaster,
        'tracks': tracks,
        'place': place,
        'price': price,
        'condMedia': condMedia,
        'condSleeve': condSleeve,
        'frontPath': frontPath,
        'backPath': backPath,
        'wish': wish,
        'favorite': favorite,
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
        barcode: (j['barcode'] ?? '') as String,
        country: (j['country'] ?? '') as String,
        format: (j['format'] ?? '') as String,
        discogsId: j['discogsId'] as int?,
        discogsMaster: (j['discogsMaster'] ?? false) as bool,
        tracks: ((j['tracks'] as List?) ?? const [])
            .map((t) => (t as Map).map((k, v) => MapEntry('$k', '$v')))
            .toList(),
        place: (j['place'] ?? '') as String,
        price: (j['price'] as num?)?.toDouble(),
        condMedia: (j['condMedia'] ?? '') as String,
        condSleeve: (j['condSleeve'] ?? '') as String,
        frontPath: j['frontPath'] as String?,
        backPath: j['backPath'] as String?,
        wish: (j['wish'] ?? false) as bool,
        favorite: (j['favorite'] ?? false) as bool,
        added: DateTime.tryParse((j['added'] ?? '') as String),
      );
}

const conditionGrades = {
  'M': 'Mint (M) – neu, ungespielt',
  'NM': 'Near Mint (NM) – fast wie neu',
  'VG+': 'Very Good Plus (VG+) – leichte Spuren',
  'VG': 'Very Good (VG) – hörbare Spuren',
  'G+': 'Good Plus (G+) – deutlich gebraucht',
  'G': 'Good (G) – stark gebraucht',
  'F': 'Fair (F) – beschädigt',
  'P': 'Poor (P) – kaum spielbar',
};

String formatDate(DateTime d) =>
    '${d.day.toString().padLeft(2, '0')}.${d.month.toString().padLeft(2, '0')}.${d.year}';

String formatPrice(double p) => '${p.toStringAsFixed(2).replaceAll('.', ',')} €';
