// Persönliche Einstellungen fürs Geschenk.
// Hier kann der Begrüßungstext jederzeit angepasst werden.

const String appName = 'Plattenregal';

const String welcomeTitle = 'Frohe Weihnachten!';

const String welcomeText =
    'Hier ist Platz für deine ganze Sammlung. '
    'Fotografiere Vorder- und Rückseite deiner Platten und blättere '
    'durch dein Regal, wann immer du willst.\n\nViel Spaß damit!';

/// Build-Nummer, wird beim Bauen von GitHub eingesetzt.
const String buildNumber = String.fromEnvironment('BUILD', defaultValue: 'lokal');
