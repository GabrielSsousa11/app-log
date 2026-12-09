import 'package:material_ui/material_ui.dart';

/// Identidade visual ESSENCE PRO: ameixa profunda, dourado e marfim.
class EssenceColors {
  static const ink = Color(0xFF2B1730);
  static const plum = Color(0xFF4A2550);
  static const gold = Color(0xFFB8925A);
  static const goldSoft = Color(0xFFF1E4CF);
  static const ivory = Color(0xFFFAF6F1);
  static const success = Color(0xFF2E7D5B);
  static const warning = Color(0xFFC77A1A);
  static const danger = Color(0xFFB3261E);
}

ThemeData buildTheme() {
  final scheme = ColorScheme.fromSeed(
    seedColor: EssenceColors.plum,
    primary: EssenceColors.plum,
    secondary: EssenceColors.gold,
    surface: Colors.white,
    brightness: Brightness.light,
  );
  final base = ThemeData(useMaterial3: true, colorScheme: scheme);
  return base.copyWith(
    scaffoldBackgroundColor: EssenceColors.ivory,
    appBarTheme: AppBarTheme(
      backgroundColor: EssenceColors.ivory,
      foregroundColor: EssenceColors.ink,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleTextStyle: base.textTheme.titleLarge?.copyWith(
          color: EssenceColors.ink, fontSize: 22, fontWeight: FontWeight.w700, letterSpacing: 0.2),
    ),
    cardTheme: CardThemeData(
      color: Colors.white,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: const BorderSide(color: Color(0x14000000)),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: Colors.white,
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: Color(0x22000000)),
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
    ),
    chipTheme: base.chipTheme.copyWith(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      side: const BorderSide(color: Color(0x22000000)),
      selectedColor: EssenceColors.goldSoft,
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: Colors.white,
      indicatorColor: EssenceColors.goldSoft,
      labelTextStyle: WidgetStatePropertyAll(
          base.textTheme.labelSmall?.copyWith(fontWeight: FontWeight.w600)),
    ),
    filledButtonTheme: FilledButtonThemeData(
      // Sem cor fixa: o botão principal usa a cor primária (ameixa) e a
      // variante "tonal" mantém o fundo claro com texto escuro legível.
      style: FilledButton.styleFrom(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
    ),
  );
}
