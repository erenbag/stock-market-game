import 'package:material_ui/material_ui.dart';

/// Colour and type tokens from the approved Figma file
/// "borsa-oyunu — Faz 4" (collection `tokens`, mode `dark`).
/// Rising/falling colours always appear together with ▲/▼.
abstract final class AppColors {
  static const bg = Color(0xFF0F172A);
  static const surface = Color(0xFF1E293B);
  static const surface2 = Color(0xFF334155);
  /// Outlines of labels and quotes.
  static const outline = Color(0xFF64748B);
  static const text = Color(0xFFF1F5F9);
  static const textMuted = Color(0xFF94A3B8);
  static const up = Color(0xFF4ADE80);
  static const down = Color(0xFFF87171);

  /// Falling candles: darker than [down], so that they differ from [up] in
  /// brightness too.
  static const candleDown = Color(0xFFEF4444);
  static const accent = Color(0xFF38BDF8);
  static const warning = Color(0xFFFBBF24);
  static const onWarning = Color(0xFF1C1917);
}

/// Type scale used in the screens (Roboto, the Android default).
abstract final class AppText {
  static const caption = TextStyle(fontSize: 12, color: AppColors.textMuted);
  static const body = TextStyle(fontSize: 14, color: AppColors.text);
  static const rowTitle =
      TextStyle(fontSize: 15, fontWeight: FontWeight.w500, color: AppColors.text);
  static const cash =
      TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: AppColors.text);
  static const title =
      TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: AppColors.text);
  static const price =
      TextStyle(fontSize: 32, fontWeight: FontWeight.w700, color: AppColors.text);
}

ThemeData buildAppTheme() {
  const scheme = ColorScheme.dark(
    surface: AppColors.bg,
    onSurface: AppColors.text,
    primary: AppColors.accent,
    onPrimary: AppColors.onWarning,
    secondary: AppColors.accent,
    // The chosen icon of the bottom bar; black if it is not given.
    secondaryContainer: AppColors.surface2,
    onSecondaryContainer: AppColors.text,
    error: AppColors.down,
  );
  return ThemeData(
    colorScheme: scheme,
    scaffoldBackgroundColor: AppColors.bg,
    useMaterial3: true,
  );
}
