import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'config.dart';
import 'data/store.dart';
import 'screens/home_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await store.load();
  runApp(const PlattenApp());
}

class PlattenApp extends StatelessWidget {
  const PlattenApp({super.key});

  @override
  Widget build(BuildContext context) {
    // Weinrot als Akzentfarbe, passend zum App-Icon.
    final scheme = ColorScheme.fromSeed(
      seedColor: const Color(0xFF8E1B2A),
      brightness: Brightness.dark,
    ).copyWith(
      primary: const Color(0xFFB0283A),
      onPrimary: Colors.white,
      primaryContainer: const Color(0xFF5C1420),
      onPrimaryContainer: const Color(0xFFFFDADC),
      secondaryContainer: const Color(0xFF4A1A21),
      onSecondaryContainer: const Color(0xFFFFDADC),
    );
    return MaterialApp(
      title: appName,
      debugShowCheckedModeBanner: false,
      locale: const Locale('de'),
      supportedLocales: const [Locale('de')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      theme: ThemeData(
        colorScheme: scheme,
        useMaterial3: true,
        scaffoldBackgroundColor: const Color(0xFF111111),
        appBarTheme: const AppBarTheme(
          backgroundColor: Color(0xFF111111),
          surfaceTintColor: Colors.transparent,
        ),
      ),
      home: const HomeScreen(),
    );
  }
}
