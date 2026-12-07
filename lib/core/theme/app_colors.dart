import 'package:material_ui/material_ui.dart';

/// Zentrale Farbpalette der App.
///
/// Hintergrund, Karten, Texte und Akzente hier ändern. AppTheme ordnet diese
/// Farben den Material-Komponenten zu; Seiten verwenden dafür Theme.of(context).
class AppColors {
  static const sage = Color(0xFF2F5D46);
  static const terracotta = Color(0xFFA4552A);

  // Helle Flächen: neutrales Graugrün, weiße Karten und dezente Abstufungen.
  static const lightBackground = Color(0xFFF2F4F1);
  static const card = Color(0xFFFFFFFF);
  static const lightText = Color(0xFF1F2A24);
  static const muted = Color(0xFF5E665F);
  static const line = Color(0xFFDDE3DA);
  static const softGreen = Color(0xFFE5EDE2);
  static const cream = Color(0xFFEAF0E8);
  static const lightOutline = Color(0xFFA7B2A3);
  static const surfaceHighest = Color(0xFFE0E7DD);

  // Dunkle Flächen und die dazugehörigen kontrastreichen Vordergrundfarben.
  static const darkBackground = Color(0xFF14130F);
  static const darkSurface = Color(0xFF1F1D18);
  static const darkLine = Color(0xFF3A372F);
  static const darkText = Color(0xFFEFE9DD);
  static const darkPrimary = Color(0xFFA9CDB5);
  static const darkSecondary = Color(0xFFE0A47E);
  static const darkMuted = Color(0xFFBDB6A8);
  static const darkOutline = Color(0xFF6B665B);
  static const darkPrimaryContainer = Color(0xFF26342B);
  static const darkOnPrimaryContainer = Color(0xFFCFE5D6);
  static const darkSurfaceLow = Color(0xFF1A1914);
  static const darkSurfaceHigh = Color(0xFF282520);
  static const darkSurfaceHighest = Color(0xFF302D27);

  // Hinweise und Warnungen nutzen in allen Bereichen dieselbe Farbfamilie.
  static const warningBackground = Color(0xFFF6E9CF);
  static const warningText = Color(0xFF80511E);
  static const darkWarningBackground = Color(0xFF3B3021);
  static const darkWarningText = Color(0xFFF2D7A7);
  static const warningHighlight = Color(0xFFF4E9BD);
  static const destructive = Color(0xFF8A3A2C);

  // Wiederkehrende Illustrationen und Kategorien.
  static const avatarBackground = Color(0xFF547F64);
  static const avatarForeground = Color(0xFFB9CEA1);
  static const illustrationBase = Color(0xFFD8DED2);
  static const categoryMeat = Color(0xFF9B614E);
  static const categoryFish = Color(0xFF467A87);
  static const categoryVegetables = Color(0xFF547B4C);
  static const categoryDessert = Color(0xFF9A6A7D);
  static const categoryStarch = Color(0xFFA1783E);

  // Text und Schatten liegen auf Rezeptfotos in beiden Darstellungen gleich.
  static const photoText = Color(0xFFFFFFFF);
  static const photoShade = Color(0xFF11291E);
}
