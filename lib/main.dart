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

const gold = Color(0xFFC9A45C);
const ink = Color(0xFFF3EDE2);

class PlattenApp extends StatelessWidget {
  const PlattenApp({super.key});

  @override
  Widget build(BuildContext context) {
    // Schwarz und Gold, passend zum App-Icon.
    final scheme = ColorScheme.fromSeed(
      seedColor: gold,
      brightness: Brightness.dark,
    ).copyWith(
      primary: gold,
      onPrimary: const Color(0xFF1A140A),
      primaryContainer: const Color(0xFF3A2E17),
      onPrimaryContainer: const Color(0xFFF3E3BF),
      secondaryContainer: const Color(0xFF2E2614),
      onSecondaryContainer: const Color(0xFFF3E3BF),
      surface: const Color(0xFF141414),
      onSurface: ink,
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
        scaffoldBackgroundColor: const Color(0xFF0B0B0B),
        appBarTheme: const AppBarTheme(
          backgroundColor: Color(0xFF0B0B0B),
          surfaceTintColor: Colors.transparent,
          foregroundColor: ink,
          iconTheme: IconThemeData(color: gold),
          actionsIconTheme: IconThemeData(color: gold),
        ),
        floatingActionButtonTheme: const FloatingActionButtonThemeData(
          backgroundColor: gold,
          foregroundColor: Color(0xFF1A140A),
        ),
        navigationBarTheme: NavigationBarThemeData(
          backgroundColor: const Color(0xFF141414),
          indicatorColor: gold.withAlpha(50),
          iconTheme: WidgetStateProperty.resolveWith((s) => IconThemeData(
              color: s.contains(WidgetState.selected) ? gold : const Color(0xFF8C8577))),
          labelTextStyle: WidgetStateProperty.resolveWith((s) => TextStyle(
              fontSize: 12,
              color: s.contains(WidgetState.selected) ? gold : const Color(0xFF8C8577))),
        ),
      ),
      home: const HomeScreen(),
    );
  }
}
