import 'dart:ui' show FontVariation;

import 'package:flutter/material.dart';

// Hướng B · Tối giản Thuỵ Sĩ: nền trắng, chữ đen, một chấm đỏ duy nhất.
const kBg = Color(0xFFFFFFFF);
const kCard = Color(0xFFF4F4F4);
const kRaised = Color(0xFFF4F4F4);
const kLine = Color(0xFFE6E6E6);
const kLineStrong = Color(0xFFCFCFCF);
const kText = Color(0xFF000000);
const kMuted = Color(0xFF6B6B6B);
const kAmber = Color(0xFF000000); // màu nhấn chính = đen
const kRed = Color(0xFFE4002B); // chấm đỏ: điểm đo, trạng thái đang giữ
const kWarn = Color(0xFFC8102E);
const kOk = Color(0xFF1E7B34);

/// Archivo có trục độ rộng (wdth 62–125) và độ đậm (wght 100–900).
TextStyle arch(double size, {double weight = 400, double width = 100, Color color = kText, double? height}) => TextStyle(
      fontFamily: 'Archivo',
      fontSize: size,
      height: height,
      color: color,
      fontWeight: _w(weight),
      fontVariations: [FontVariation('wght', weight), FontVariation('wdth', width)],
    );

FontWeight _w(double w) {
  final i = ((w / 100).round() - 1).clamp(0, 8);
  return FontWeight.values[i];
}

final kMono = arch(13, color: kMuted);
final kBig = arch(40, weight: 700, width: 62, height: 0.95);

ThemeData buildTheme() {
  final base = ThemeData(
    useMaterial3: true,
    brightness: Brightness.light,
    fontFamily: 'Archivo',
    colorScheme: const ColorScheme.light(
      primary: kText,
      onPrimary: kBg,
      secondary: kText,
      surface: kBg,
      onSurface: kText,
      error: kWarn,
    ),
    scaffoldBackgroundColor: kBg,
    splashFactory: NoSplash.splashFactory,
  );
  return base.copyWith(
    appBarTheme: AppBarTheme(
      backgroundColor: kBg,
      foregroundColor: kText,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleTextStyle: arch(22, weight: 700, width: 75),
    ),
    inputDecorationTheme: const InputDecorationTheme(
      filled: false,
      border: UnderlineInputBorder(borderSide: BorderSide(color: kLineStrong)),
      enabledBorder: UnderlineInputBorder(borderSide: BorderSide(color: kLineStrong)),
      focusedBorder: UnderlineInputBorder(borderSide: BorderSide(color: kText, width: 2)),
      labelStyle: TextStyle(color: kMuted),
    ),
    snackBarTheme: const SnackBarThemeData(backgroundColor: kText, contentTextStyle: TextStyle(color: kBg)),
    dialogTheme: const DialogThemeData(backgroundColor: kBg),
    bottomSheetTheme: const BottomSheetThemeData(backgroundColor: kBg, showDragHandle: true),
    sliderTheme: const SliderThemeData(activeTrackColor: kText, thumbColor: kText, inactiveTrackColor: kLine),
  );
}
