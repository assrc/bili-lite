import 'dart:async';

import 'package:flutter/material.dart';

import 'src/bili_api.dart';
import 'src/home_page.dart';
import 'src/settings.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();

  final store = AppSettingsStore();
  final settings = AppSettings();

  // Paint the app immediately. Secure storage can take several seconds to
  // warm up on some Android devices and must not hold the first frame hostage.
  runApp(
    SettingsProvider(
      settings: settings,
      child: BiliLiteApp(service: BiliApi()),
    ),
  );

  unawaited(_hydrateAndPersistSettings(store, settings));
}

Future<void> _hydrateAndPersistSettings(
  AppSettingsStore store,
  AppSettings settings,
) async {
  final loaded = await store.load();
  settings.replaceWith(loaded);

  // Coalesce rapid slider changes and handle storage failures without taking
  // down the application through an unhandled asynchronous error.
  Timer? settingsSaveTimer;
  settings.addListener(() {
    settingsSaveTimer?.cancel();
    settingsSaveTimer = Timer(const Duration(milliseconds: 300), () async {
      try {
        await store.save(settings);
      } catch (error) {
        debugPrint('Unable to persist app settings: $error');
      }
    });
  });
}

class BiliLiteApp extends StatelessWidget {
  const BiliLiteApp({super.key, required this.service});

  final BiliService service;

  static const _pink = Color(0xFFFB7299);

  static ThemeData _buildTheme(Brightness brightness) {
    final isDark = brightness == Brightness.dark;
    final background = isDark
        ? const Color(0xFF090B10)
        : const Color(0xFFF2F2F7);
    final surface = isDark ? const Color(0xFF121620) : Colors.white;
    final onSurface = isDark ? Colors.white : const Color(0xFF1C1C1E);
    final muted = isDark ? const Color(0xFF697383) : const Color(0xFF8E8E93);

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      scaffoldBackgroundColor: background,
      colorScheme: ColorScheme.fromSeed(
        brightness: brightness,
        seedColor: _pink,
        primary: _pink,
        secondary: const Color(0xFF43C6E8),
        surface: surface,
        error: const Color(0xFFFF6B7A),
        onSurface: onSurface,
      ),
      fontFamilyFallback: const ['PingFang SC', 'sans-serif'],
      appBarTheme: AppBarTheme(
        backgroundColor: background,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        foregroundColor: onSurface,
      ),
      cardTheme: CardThemeData(
        color: surface,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: isDark ? const Color(0xFF171B25) : const Color(0xFFF3F4F6),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide.none,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(
            color: isDark ? const Color(0x14FFFFFF) : const Color(0x14D1D5DB),
          ),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: _pink),
        ),
      ),
      textTheme: TextTheme(
        bodyMedium: TextStyle(color: onSurface),
        bodySmall: TextStyle(color: muted),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final themeMode = context.settings.themeMode;

    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'F哔哩哔哩',
      themeMode: themeMode,
      darkTheme: _buildTheme(Brightness.dark),
      theme: _buildTheme(Brightness.light),
      home: HomePage(service: service),
    );
  }
}
