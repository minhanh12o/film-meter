import 'package:flutter/material.dart';

const kBg = Color(0xFF12100E);
const kCard = Color(0xFF1C1915);
const kRaised = Color(0xFF241E16);
const kLine = Color(0xFF2E2924);
const kLineStrong = Color(0xFF3A332B);
const kText = Color(0xFFF2EADF);
const kMuted = Color(0xFFA89C8C);
const kAmber = Color(0xFFF0A43A);
const kRed = Color(0xFFE0503A);
const kWarn = Color(0xFFFF8A73);
const kOk = Color(0xFF7FD1A3);

const kMono = TextStyle(fontFamily: 'monospace', letterSpacing: 1.5, fontSize: 11, color: kMuted);
const kBig = TextStyle(fontFamily: 'Anton', color: kText, height: 1.05);

ThemeData buildTheme() {
  final base = ThemeData(
    useMaterial3: true,
    brightness: Brightness.dark,
    colorScheme: const ColorScheme.dark(
      primary: kAmber,
      onPrimary: kBg,
      secondary: kAmber,
      surface: kCard,
      onSurface: kText,
      error: kWarn,
    ),
    scaffoldBackgroundColor: kBg,
  );
  return base.copyWith(
    appBarTheme: const AppBarTheme(
      backgroundColor: kBg,
      foregroundColor: kText,
      elevation: 0,
      scrolledUnderElevation: 0,
      titleTextStyle: TextStyle(fontFamily: 'Anton', fontSize: 24, letterSpacing: 1, color: kText),
    ),
    navigationBarTheme: const NavigationBarThemeData(
      backgroundColor: Color(0xFF171411),
      indicatorColor: kRaised,
      labelTextStyle: WidgetStatePropertyAll(TextStyle(fontSize: 12, color: kText)),
    ),
    inputDecorationTheme: const InputDecorationTheme(
      filled: true,
      fillColor: kCard,
      border: OutlineInputBorder(borderRadius: BorderRadius.all(Radius.circular(12)), borderSide: BorderSide(color: kLineStrong)),
      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.all(Radius.circular(12)), borderSide: BorderSide(color: kLineStrong)),
      focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.all(Radius.circular(12)), borderSide: BorderSide(color: kAmber)),
      labelStyle: TextStyle(color: kMuted),
    ),
    snackBarTheme: const SnackBarThemeData(backgroundColor: kRaised, contentTextStyle: TextStyle(color: kText)),
  );
}
