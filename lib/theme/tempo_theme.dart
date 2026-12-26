import 'package:material_ui/material_ui.dart';
import 'package:google_fonts/google_fonts.dart';

enum TempoThemePreset {
  candySky('Sculpey Studio', 'Warm putty, cerulean, terracotta & sage'),
  sunsetPeach('Terracotta Sun', 'Warm sand, burnt clay, ochre & olive'),
  matchaMint('Matcha Kiln', 'Oat porcelain, celadon sage & persimmon'),
  lavenderDream('Plum Ceramic', 'Warm dove, dusty plum & eucalyptus'),
  berryPop('Coastal Stone', 'Shell linen, fjord blue & coral clay');

  const TempoThemePreset(this.label, this.tagline);
  final String label;
  final String tagline;

  static TempoThemePreset fromKey(String? key) {
    return TempoThemePreset.values.firstWhere(
      (e) => e.name == key,
      orElse: () => TempoThemePreset.candySky,
    );
  }
}

@immutable
class TempoPalette extends ThemeExtension<TempoPalette> {
  const TempoPalette({
    required this.isDark,
    required this.preset,
    required this.schedule,
    required this.scheduleSoft,
    required this.scheduleCard,
    required this.deadline,
    required this.deadlineSoft,
    required this.deadlineCard,
    required this.routine,
    required this.routineSoft,
    required this.routineCard,
    required this.accent,
    required this.accentSoft,
    required this.accentSecondary,
    required this.sunshine,
    required this.sunshineCard,
    required this.canvasBg,
    required this.canvasBgBottom,
    required this.claySurface,
    required this.claySurfaceElevated,
    required this.clayWell,
    required this.clayBorder,
    required this.clayHighlight,
    required this.clayShadow,
    required this.textPrimary,
    required this.textSecondary,
    required this.textMuted,
    required this.warning,
    required this.success,
    required this.danger,
  });

  final bool isDark;
  final TempoThemePreset preset;

  // Artisanal polymer-clay tones sampled directly from our studio sculptures
  final Color schedule;
  final Color scheduleSoft;
  final Color scheduleCard;
  final Color deadline;
  final Color deadlineSoft;
  final Color deadlineCard;
  final Color routine;
  final Color routineSoft;
  final Color routineCard;

  final Color accent;
  final Color accentSoft;
  final Color accentSecondary;
  final Color sunshine;
  final Color sunshineCard;

  // Warm studio putty / espresso clay canvas & porcelain surfaces
  final Color canvasBg;
  final Color canvasBgBottom;
  final Color claySurface;
  final Color claySurfaceElevated;
  final Color clayWell;
  final Color clayBorder;
  final Color clayHighlight;
  final Color clayShadow;

  // High-contrast warm ink
  final Color textPrimary;
  final Color textSecondary;
  final Color textMuted;
  final Color warning;
  final Color success;
  final Color danger;

  Color get bgTop => canvasBg;
  Color get bgMid => canvasBg;
  Color get bgBottom => canvasBgBottom;
  Color get glassFill => claySurface;
  Color get glassFillStrong => claySurfaceElevated;
  Color get glassBorder => clayBorder;
  Color get glassHighlight => clayHighlight;

  Color colorForType(String type) {
    switch (type) {
      case 'schedule':
        return schedule;
      case 'deadline':
        return deadline;
      case 'routine':
        return routine;
      default:
        return accent;
    }
  }

  Color softColorForType(String type) {
    switch (type) {
      case 'schedule':
        return scheduleSoft;
      case 'deadline':
        return deadlineSoft;
      case 'routine':
        return routineSoft;
      default:
        return accentSoft;
    }
  }

  Color cardFillForType(String type) {
    switch (type) {
      case 'schedule':
        return scheduleCard;
      case 'deadline':
        return deadlineCard;
      case 'routine':
        return routineCard;
      default:
        return claySurface;
    }
  }

  static TempoPalette of(BuildContext context) {
    return Theme.of(context).extension<TempoPalette>() ??
        TempoPalette.forPreset(TempoThemePreset.candySky, Brightness.light);
  }

  static TempoPalette forPreset(TempoThemePreset preset, Brightness brightness) {
    final dark = brightness == Brightness.dark;
    switch (preset) {
      case TempoThemePreset.candySky:
        return dark
            ? const TempoPalette(
                isDark: true,
                preset: TempoThemePreset.candySky,
                schedule: Color(0xFF77A8DE),
                scheduleSoft: Color(0xFF283442),
                scheduleCard: Color(0xFF242B34),
                deadline: Color(0xFFEA8473),
                deadlineSoft: Color(0xFF422A27),
                deadlineCard: Color(0xFF332422),
                routine: Color(0xFF72C69F),
                routineSoft: Color(0xFF233830),
                routineCard: Color(0xFF212E29),
                accent: Color(0xFFE6A756),
                accentSoft: Color(0xFF3C3023),
                accentSecondary: Color(0xFFDF8C8C),
                sunshine: Color(0xFFEBC066),
                sunshineCard: Color(0xFF362D21),
                canvasBg: Color(0xFF1A1614), // Warm espresso clay
                canvasBgBottom: Color(0xFF1F1A17),
                claySurface: Color(0xFF26201D),
                claySurfaceElevated: Color(0xFF302925),
                clayWell: Color(0xFF151210),
                clayBorder: Color(0xFF3E3530),
                clayHighlight: Color(0x38FFF5E6),
                clayShadow: Color(0xCC0A0706),
                textPrimary: Color(0xFFF7F1E8),
                textSecondary: Color(0xFFD2C7BC),
                textMuted: Color(0xFF9C9085),
                warning: Color(0xFFEBB854),
                success: Color(0xFF72C69F),
                danger: Color(0xFFE87266),
              )
            : const TempoPalette(
                isDark: false,
                preset: TempoThemePreset.candySky,
                schedule: Color(0xFF4A7FB5), // Alarm-clock cerulean
                scheduleSoft: Color(0xFFE2ECF6),
                scheduleCard: Color(0xFFF3F6F9),
                deadline: Color(0xFFD96452), // Hourglass & tomato terracotta
                deadlineSoft: Color(0xFFF9E5E0),
                deadlineCard: Color(0xFFFCF4F1),
                routine: Color(0xFF47A67D), // Flame & sprout sage mint
                routineSoft: Color(0xFFDEF2E8),
                routineCard: Color(0xFFF2F9F5),
                accent: Color(0xFF8B6A9E), // Stacked-tray dusty lavender clay
                accentSoft: Color(0xFFEEE8F2),
                accentSecondary: Color(0xFFD98791), // Dusty rose clay
                sunshine: Color(0xFFDFAB42), // Clock-bell butter ochre
                sunshineCard: Color(0xFFFAF3E1),
                canvasBg: Color(0xFFF5EFE6), // Warm putty studio paper
                canvasBgBottom: Color(0xFFF1E9DD),
                claySurface: Color(0xFFFFFDF9), // Warm porcelain
                claySurfaceElevated: Color(0xFFFFFFFF),
                clayWell: Color(0xFFEBE3D7),
                clayBorder: Color(0xFFE7DDD0),
                clayHighlight: Color(0xFFFFFFFF),
                clayShadow: Color(0xFFB5A48F), // Warm taupe shadow
                textPrimary: Color(0xFF2A221E), // Warm dark espresso ink
                textSecondary: Color(0xFF5D524A),
                textMuted: Color(0xFF8A7D73),
                warning: Color(0xFFC98A2B),
                success: Color(0xFF3E9972),
                danger: Color(0xFFC94F42),
              );

      case TempoThemePreset.sunsetPeach:
        return dark
            ? const TempoPalette(
                isDark: true,
                preset: TempoThemePreset.sunsetPeach,
                schedule: Color(0xFF79A8C9),
                scheduleSoft: Color(0xFF28343E),
                scheduleCard: Color(0xFF242C32),
                deadline: Color(0xFFEB8464),
                deadlineSoft: Color(0xFF452B23),
                deadlineCard: Color(0xFF36241F),
                routine: Color(0xFF8AB87E),
                routineSoft: Color(0xFF2A3628),
                routineCard: Color(0xFF242E22),
                accent: Color(0xFFE49A5A),
                accentSoft: Color(0xFF3F2E22),
                accentSecondary: Color(0xFFDF7D8C),
                sunshine: Color(0xFFEFC162),
                sunshineCard: Color(0xFF3B3021),
                canvasBg: Color(0xFF1D1714),
                canvasBgBottom: Color(0xFF231B17),
                claySurface: Color(0xFF2B221E),
                claySurfaceElevated: Color(0xFF362B26),
                clayWell: Color(0xFF171210),
                clayBorder: Color(0xFF473A33),
                clayHighlight: Color(0x38FFF1E3),
                clayShadow: Color(0xCC0D0806),
                textPrimary: Color(0xFFFBF3EA),
                textSecondary: Color(0xFFD8C6B8),
                textMuted: Color(0xFFA38F82),
                warning: Color(0xFFEBB854),
                success: Color(0xFF8AB87E),
                danger: Color(0xFFE87266),
              )
            : const TempoPalette(
                isDark: false,
                preset: TempoThemePreset.sunsetPeach,
                schedule: Color(0xFF4D84A8),
                scheduleSoft: Color(0xFFE2EEF5),
                scheduleCard: Color(0xFFF4F7F9),
                deadline: Color(0xFFD45E3E),
                deadlineSoft: Color(0xFFFBE5DC),
                deadlineCard: Color(0xFFFDF4F0),
                routine: Color(0xFF619457),
                routineSoft: Color(0xFFE4F0E0),
                routineCard: Color(0xFFF4F8F2),
                accent: Color(0xFFCF7B40),
                accentSoft: Color(0xFFF7E9DC),
                accentSecondary: Color(0xFFC96B7C),
                sunshine: Color(0xFFD9A136),
                sunshineCard: Color(0xFFFAF2DF),
                canvasBg: Color(0xFFF8EFE6),
                canvasBgBottom: Color(0xFFF3E6DA),
                claySurface: Color(0xFFFFFDFA),
                claySurfaceElevated: Color(0xFFFFFFFF),
                clayWell: Color(0xFFEEE2D5),
                clayBorder: Color(0xFFEADCD0),
                clayHighlight: Color(0xFFFFFFFF),
                clayShadow: Color(0xFFC2A48E),
                textPrimary: Color(0xFF30201A),
                textSecondary: Color(0xFF664E44),
                textMuted: Color(0xFF91786D),
                warning: Color(0xFFC98A2B),
                success: Color(0xFF53854A),
                danger: Color(0xFFC94F42),
              );

      case TempoThemePreset.matchaMint:
        return dark
            ? const TempoPalette(
                isDark: true,
                preset: TempoThemePreset.matchaMint,
                schedule: Color(0xFF7CAEC4),
                scheduleSoft: Color(0xFF23333A),
                scheduleCard: Color(0xFF1F2B30),
                deadline: Color(0xFFE48470),
                deadlineSoft: Color(0xFF3E2924),
                deadlineCard: Color(0xFF30221F),
                routine: Color(0xFF7CC49E),
                routineSoft: Color(0xFF21382E),
                routineCard: Color(0xFF1E2F28),
                accent: Color(0xFF76B59C),
                accentSoft: Color(0xFF223630),
                accentSecondary: Color(0xFFB5C46E),
                sunshine: Color(0xFFE5BE5E),
                sunshineCard: Color(0xFF332F20),
                canvasBg: Color(0xFF161A18),
                canvasBgBottom: Color(0xFF1B201D),
                claySurface: Color(0xFF222824),
                claySurfaceElevated: Color(0xFF2B332E),
                clayWell: Color(0xFF121513),
                clayBorder: Color(0xFF39443E),
                clayHighlight: Color(0x36F0FFF7),
                clayShadow: Color(0xCC080B09),
                textPrimary: Color(0xFFF2F6F2),
                textSecondary: Color(0xFFC6D1C9),
                textMuted: Color(0xFF8E9B92),
                warning: Color(0xFFE5BE5E),
                success: Color(0xFF7CC49E),
                danger: Color(0xFFE48470),
              )
            : const TempoPalette(
                isDark: false,
                preset: TempoThemePreset.matchaMint,
                schedule: Color(0xFF4C8099),
                scheduleSoft: Color(0xFFE1EEF3),
                scheduleCard: Color(0xFFF3F7F9),
                deadline: Color(0xFFCF644E),
                deadlineSoft: Color(0xFFF9E5DF),
                deadlineCard: Color(0xFFFCF4F2),
                routine: Color(0xFF478F6E),
                routineSoft: Color(0xFFDFEFE7),
                routineCard: Color(0xFFF2F8F5),
                accent: Color(0xFF4E8C75),
                accentSoft: Color(0xFFE1EFEA),
                accentSecondary: Color(0xFF8FA349),
                sunshine: Color(0xFFD4A43D),
                sunshineCard: Color(0xFFF8F2DF),
                canvasBg: Color(0xFFF2F4EC),
                canvasBgBottom: Color(0xFFECEFE4),
                claySurface: Color(0xFFFEFFFC),
                claySurfaceElevated: Color(0xFFFFFFFF),
                clayWell: Color(0xFFE4E8DC),
                clayBorder: Color(0xFFE0E5D8),
                clayHighlight: Color(0xFFFFFFFF),
                clayShadow: Color(0xFFA2AD9B),
                textPrimary: Color(0xFF202B25),
                textSecondary: Color(0xFF4C5D54),
                textMuted: Color(0xFF788980),
                warning: Color(0xFFC98A2B),
                success: Color(0xFF3F8263),
                danger: Color(0xFFC45242),
              );

      case TempoThemePreset.lavenderDream:
        return dark
            ? const TempoPalette(
                isDark: true,
                preset: TempoThemePreset.lavenderDream,
                schedule: Color(0xFF899CE0),
                scheduleSoft: Color(0xFF292D42),
                scheduleCard: Color(0xFF242736),
                deadline: Color(0xFFE3859E),
                deadlineSoft: Color(0xFF402731),
                deadlineCard: Color(0xFF322128),
                routine: Color(0xFF74BFAA),
                routineSoft: Color(0xFF213632),
                routineCard: Color(0xFF1E2D2A),
                accent: Color(0xFFB592D4),
                accentSoft: Color(0xFF33293F),
                accentSecondary: Color(0xFFDF8CA8),
                sunshine: Color(0xFFE8BE6A),
                sunshineCard: Color(0xFF362E22),
                canvasBg: Color(0xFF1A161D),
                canvasBgBottom: Color(0xFF201B24),
                claySurface: Color(0xFF27212C),
                claySurfaceElevated: Color(0xFF322B38),
                clayWell: Color(0xFF141117),
                clayBorder: Color(0xFF42394A),
                clayHighlight: Color(0x36FBF4FF),
                clayShadow: Color(0xCC0A080C),
                textPrimary: Color(0xFFF7F2FA),
                textSecondary: Color(0xFFD2C7DA),
                textMuted: Color(0xFF9C8FA6),
                warning: Color(0xFFE8BE6A),
                success: Color(0xFF74BFAA),
                danger: Color(0xFFE3859E),
              )
            : const TempoPalette(
                isDark: false,
                preset: TempoThemePreset.lavenderDream,
                schedule: Color(0xFF5B6EB5),
                scheduleSoft: Color(0xFFE5E8F6),
                scheduleCard: Color(0xFFF5F6FA),
                deadline: Color(0xFFC9607C),
                deadlineSoft: Color(0xFFF7E4EA),
                deadlineCard: Color(0xFFFCF4F6),
                routine: Color(0xFF4A9985),
                routineSoft: Color(0xFFDFEFEA),
                routineCard: Color(0xFFF2F8F6),
                accent: Color(0xFF8562A6),
                accentSoft: Color(0xFFEDE6F4),
                accentSecondary: Color(0xFFC4708C),
                sunshine: Color(0xFFD9A643),
                sunshineCard: Color(0xFFFAF3E2),
                canvasBg: Color(0xFFF4EFF5),
                canvasBgBottom: Color(0xFFEEE7F0),
                claySurface: Color(0xFFFFFDFF),
                claySurfaceElevated: Color(0xFFFFFFFF),
                clayWell: Color(0xFFE9E0EC),
                clayBorder: Color(0xFFE5DCE8),
                clayHighlight: Color(0xFFFFFFFF),
                clayShadow: Color(0xFFB1A1BA),
                textPrimary: Color(0xFF2A2130),
                textSecondary: Color(0xFF5C4E66),
                textMuted: Color(0xFF887A91),
                warning: Color(0xFFC98A2B),
                success: Color(0xFF3F8A77),
                danger: Color(0xFFC24F68),
              );

      case TempoThemePreset.berryPop:
        return dark
            ? const TempoPalette(
                isDark: true,
                preset: TempoThemePreset.berryPop,
                schedule: Color(0xFF72B5CC),
                scheduleSoft: Color(0xFF21333B),
                scheduleCard: Color(0xFF1D2B31),
                deadline: Color(0xFFE57E78),
                deadlineSoft: Color(0xFF402626),
                deadlineCard: Color(0xFF322020),
                routine: Color(0xFF7DC28E),
                routineSoft: Color(0xFF223628),
                routineCard: Color(0xFF1E2D23),
                accent: Color(0xFF72A4C4),
                accentSoft: Color(0xFF23323C),
                accentSecondary: Color(0xFFE0887E),
                sunshine: Color(0xFFE8BE62),
                sunshineCard: Color(0xFF362E20),
                canvasBg: Color(0xFF16191B),
                canvasBgBottom: Color(0xFF1B1F22),
                claySurface: Color(0xFF22272A),
                claySurfaceElevated: Color(0xFF2C3236),
                clayWell: Color(0xFF111416),
                clayBorder: Color(0xFF3B4348),
                clayHighlight: Color(0x36F2FAFF),
                clayShadow: Color(0xCC080A0B),
                textPrimary: Color(0xFFF2F5F7),
                textSecondary: Color(0xFFC5CDD2),
                textMuted: Color(0xFF8D989E),
                warning: Color(0xFFE8BE62),
                success: Color(0xFF7DC28E),
                danger: Color(0xFFE57E78),
              )
            : const TempoPalette(
                isDark: false,
                preset: TempoThemePreset.berryPop,
                schedule: Color(0xFF3E849E),
                scheduleSoft: Color(0xFFDFEEF3),
                scheduleCard: Color(0xFFF2F7F9),
                deadline: Color(0xFFD45F58),
                deadlineSoft: Color(0xFFF9E4E2),
                deadlineCard: Color(0xFFFCF4F3),
                routine: Color(0xFF4B9962),
                routineSoft: Color(0xFFE0F0E4),
                routineCard: Color(0xFFF2F8F4),
                accent: Color(0xFF4B7A99),
                accentSoft: Color(0xFFE2ECF2),
                accentSecondary: Color(0xFFD4726A),
                sunshine: Color(0xFFD9A640),
                sunshineCard: Color(0xFFFAF3E1),
                canvasBg: Color(0xFFF1F3F2),
                canvasBgBottom: Color(0xFFEAECEB),
                claySurface: Color(0xFFFEFFFE),
                claySurfaceElevated: Color(0xFFFFFFFF),
                clayWell: Color(0xFFE3E7E6),
                clayBorder: Color(0xFFDFE3E2),
                clayHighlight: Color(0xFFFFFFFF),
                clayShadow: Color(0xFFA0ABA8),
                textPrimary: Color(0xFF20282A),
                textSecondary: Color(0xFF4D5A5E),
                textMuted: Color(0xFF7A878A),
                warning: Color(0xFFC98A2B),
                success: Color(0xFF408A56),
                danger: Color(0xFFC74E47),
              );
    }
  }

  @override
  TempoPalette copyWith({bool? isDark, TempoThemePreset? preset}) {
    return TempoPalette.forPreset(
      preset ?? this.preset,
      (isDark ?? this.isDark) ? Brightness.dark : Brightness.light,
    );
  }

  @override
  TempoPalette lerp(ThemeExtension<TempoPalette>? other, double t) {
    if (other is! TempoPalette) return this;
    return TempoPalette(
      isDark: t < 0.5 ? isDark : other.isDark,
      preset: t < 0.5 ? preset : other.preset,
      schedule: Color.lerp(schedule, other.schedule, t)!,
      scheduleSoft: Color.lerp(scheduleSoft, other.scheduleSoft, t)!,
      scheduleCard: Color.lerp(scheduleCard, other.scheduleCard, t)!,
      deadline: Color.lerp(deadline, other.deadline, t)!,
      deadlineSoft: Color.lerp(deadlineSoft, other.deadlineSoft, t)!,
      deadlineCard: Color.lerp(deadlineCard, other.deadlineCard, t)!,
      routine: Color.lerp(routine, other.routine, t)!,
      routineSoft: Color.lerp(routineSoft, other.routineSoft, t)!,
      routineCard: Color.lerp(routineCard, other.routineCard, t)!,
      accent: Color.lerp(accent, other.accent, t)!,
      accentSoft: Color.lerp(accentSoft, other.accentSoft, t)!,
      accentSecondary: Color.lerp(accentSecondary, other.accentSecondary, t)!,
      sunshine: Color.lerp(sunshine, other.sunshine, t)!,
      sunshineCard: Color.lerp(sunshineCard, other.sunshineCard, t)!,
      canvasBg: Color.lerp(canvasBg, other.canvasBg, t)!,
      canvasBgBottom: Color.lerp(canvasBgBottom, other.canvasBgBottom, t)!,
      claySurface: Color.lerp(claySurface, other.claySurface, t)!,
      claySurfaceElevated:
          Color.lerp(claySurfaceElevated, other.claySurfaceElevated, t)!,
      clayWell: Color.lerp(clayWell, other.clayWell, t)!,
      clayBorder: Color.lerp(clayBorder, other.clayBorder, t)!,
      clayHighlight: Color.lerp(clayHighlight, other.clayHighlight, t)!,
      clayShadow: Color.lerp(clayShadow, other.clayShadow, t)!,
      textPrimary: Color.lerp(textPrimary, other.textPrimary, t)!,
      textSecondary: Color.lerp(textSecondary, other.textSecondary, t)!,
      textMuted: Color.lerp(textMuted, other.textMuted, t)!,
      warning: Color.lerp(warning, other.warning, t)!,
      success: Color.lerp(success, other.success, t)!,
      danger: Color.lerp(danger, other.danger, t)!,
    );
  }
}

class TempoTheme {
  static ThemeData build(TempoThemePreset preset, Brightness brightness) {
    final palette = TempoPalette.forPreset(preset, brightness);
    final baseText = GoogleFonts.plusJakartaSansTextTheme(
      brightness == Brightness.dark
          ? ThemeData.dark().textTheme
          : ThemeData.light().textTheme,
    );

    final textTheme = baseText.copyWith(
      displayLarge: GoogleFonts.fredoka(
        fontSize: 32,
        fontWeight: FontWeight.w500,
        color: palette.textPrimary,
        letterSpacing: -0.4,
        height: 1.12,
      ),
      displaySmall: GoogleFonts.fredoka(
        fontSize: 26,
        fontWeight: FontWeight.w500,
        color: palette.textPrimary,
        letterSpacing: -0.3,
      ),
      headlineMedium: GoogleFonts.fredoka(
        fontSize: 21,
        fontWeight: FontWeight.w500,
        color: palette.textPrimary,
        letterSpacing: -0.2,
      ),
      titleLarge: GoogleFonts.fredoka(
        fontSize: 18,
        fontWeight: FontWeight.w500,
        color: palette.textPrimary,
      ),
      titleMedium: GoogleFonts.plusJakartaSans(
        fontSize: 15.5,
        fontWeight: FontWeight.w700,
        color: palette.textPrimary,
        letterSpacing: -0.1,
      ),
      titleSmall: GoogleFonts.plusJakartaSans(
        fontSize: 14,
        fontWeight: FontWeight.w700,
        color: palette.textPrimary,
      ),
      bodyLarge: GoogleFonts.plusJakartaSans(
        fontSize: 15.5,
        fontWeight: FontWeight.w500,
        color: palette.textPrimary,
        height: 1.45,
      ),
      bodyMedium: GoogleFonts.plusJakartaSans(
        fontSize: 13.5,
        fontWeight: FontWeight.w500,
        color: palette.textSecondary,
        height: 1.45,
      ),
      bodySmall: GoogleFonts.plusJakartaSans(
        fontSize: 12,
        fontWeight: FontWeight.w600,
        color: palette.textMuted,
        height: 1.35,
      ),
      labelLarge: GoogleFonts.plusJakartaSans(
        fontSize: 13.5,
        fontWeight: FontWeight.w700,
        color: palette.textPrimary,
      ),
      labelSmall: GoogleFonts.plusJakartaSans(
        fontSize: 11,
        fontWeight: FontWeight.w700,
        color: palette.textMuted,
        letterSpacing: 0.4,
      ),
    );

    final colorScheme = ColorScheme.fromSeed(
      seedColor: palette.schedule,
      brightness: brightness,
      primary: palette.schedule,
      secondary: palette.deadline,
      surface: palette.claySurface,
      error: palette.danger,
    );

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: palette.canvasBg,
      textTheme: textTheme,
      extensions: [palette],
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: palette.clayWell,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 14,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(18),
          borderSide: BorderSide.none,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(18),
          borderSide: BorderSide.none,
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(18),
          borderSide: BorderSide(color: palette.schedule, width: 1.8),
        ),
        hintStyle: textTheme.bodyMedium?.copyWith(color: palette.textMuted),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: palette.claySurface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        backgroundColor:
            palette.isDark ? const Color(0xFF3A312C) : const Color(0xFF2A221E),
        contentTextStyle: GoogleFonts.plusJakartaSans(
          color: const Color(0xFFF7F1E8),
          fontWeight: FontWeight.w600,
          fontSize: 13.5,
        ),
      ),
      tooltipTheme: TooltipThemeData(
        decoration: BoxDecoration(
          color: palette.isDark
              ? const Color(0xFF3A312C)
              : const Color(0xFF2A221E),
          borderRadius: BorderRadius.circular(12),
        ),
        textStyle: GoogleFonts.plusJakartaSans(
          color: const Color(0xFFF7F1E8),
          fontSize: 12,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}
