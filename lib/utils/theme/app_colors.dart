import 'package:flutter/material.dart';

class AppColors {
  // Premium brand — near-black primary + warm coral accent
  static const Color primaryColor = Color(0xFF18181B); // zinc-900
  static const Color primaryDark = Color(0xFF09090B); // zinc-950
  static const Color primaryLight = Color(0xFFFAFAFA);

  static const Color accentColor = Color(0xFFE85C4B); // warm coral
  static const Color secondaryColor = Color(0xFFF59E0B); // amber — sale/ratings

  static const Color backgroundColor = Color(0xFFFFFBF5); // warm cream
  static const Color surfaceColor = Colors.white;
  static const Color surfaceMuted = Color(0xFFF4F4F5); // zinc-100
  static const Color surfaceMutedDark = Color(0xFFE4E4E7); // zinc-200

  static const Color errorColor = Color(0xFFDC2626);
  static const Color successColor = Color(0xFF059669);

  static const Color textColor = Color(0xFF18181B); // zinc-900
  static const Color secondaryTextColor = Color(0xFF52525B); // zinc-600
  static const Color tertiaryTextColor = Color(0xFFA1A1AA); // zinc-400

  static const Color dividerColor = Color(0xFFE4E4E7);
  static const Color borderColor = Color(0xFFE4E4E7);

  // Warm sunset — used in splash + login hero gradient
  static const Color gradientStart = Color(0xFFFFB088); // peach
  static const Color gradientMiddle = Color(0xFFFF7A5C); // coral
  static const Color gradientEnd = Color(0xFFE85C4B); // deep coral

  static const Color authBorderColor = Color(0xFFE4E4E7);
  static const Color buttonTextColor = Colors.white;

  static final AppColors _instance = AppColors._internal();
  factory AppColors() => _instance;
  AppColors._internal();

  Color get white => Colors.white;
  Color get black => Colors.black;
  Color get newTextColor => textColor;
}

/// Theme data for each store category — accents used on chips/highlights,
/// header itself stays a clean light surface.
class CategoryTheme {
  final Color primary;
  final Color primaryDark;
  final Color primaryLight;
  final Color headerTextColor;
  final Color searchBarColor;
  final Color searchTextColor;
  final Color chipSelectedColor;
  final Color chipUnselectedColor;
  final Color chipSelectedTextColor;
  final Color chipUnselectedTextColor;

  const CategoryTheme({
    required this.primary,
    required this.primaryDark,
    required this.primaryLight,
    required this.headerTextColor,
    required this.searchBarColor,
    required this.searchTextColor,
    required this.chipSelectedColor,
    required this.chipUnselectedColor,
    required this.chipSelectedTextColor,
    required this.chipUnselectedTextColor,
  });

  static const List<CategoryTheme> themes = [
    // Build Store — warm coral
    CategoryTheme(
      primary: Color(0xFFE85C4B),
      primaryDark: Color(0xFFC94434),
      primaryLight: Color(0xFFFEF2F0),
      headerTextColor: Color(0xFF18181B),
      searchBarColor: Color(0xFFF4F4F5),
      searchTextColor: Color(0xFF52525B),
      chipSelectedColor: Color(0xFF18181B),
      chipUnselectedColor: Color(0xFFF4F4F5),
      chipSelectedTextColor: Colors.white,
      chipUnselectedTextColor: Color(0xFF52525B),
    ),
    // Food Store — emerald
    CategoryTheme(
      primary: Color(0xFF059669),
      primaryDark: Color(0xFF047857),
      primaryLight: Color(0xFFECFDF5),
      headerTextColor: Color(0xFF18181B),
      searchBarColor: Color(0xFFF4F4F5),
      searchTextColor: Color(0xFF52525B),
      chipSelectedColor: Color(0xFF18181B),
      chipUnselectedColor: Color(0xFFF4F4F5),
      chipSelectedTextColor: Colors.white,
      chipUnselectedTextColor: Color(0xFF52525B),
    ),
    // Local Store — indigo
    CategoryTheme(
      primary: Color(0xFF4F46E5),
      primaryDark: Color(0xFF4338CA),
      primaryLight: Color(0xFFEEF2FF),
      headerTextColor: Color(0xFF18181B),
      searchBarColor: Color(0xFFF4F4F5),
      searchTextColor: Color(0xFF52525B),
      chipSelectedColor: Color(0xFF18181B),
      chipUnselectedColor: Color(0xFFF4F4F5),
      chipSelectedTextColor: Colors.white,
      chipUnselectedTextColor: Color(0xFF52525B),
    ),
    // Local Services — plum
    CategoryTheme(
      primary: Color(0xFF9333EA),
      primaryDark: Color(0xFF7E22CE),
      primaryLight: Color(0xFFFAF5FF),
      headerTextColor: Color(0xFF18181B),
      searchBarColor: Color(0xFFF4F4F5),
      searchTextColor: Color(0xFF52525B),
      chipSelectedColor: Color(0xFF18181B),
      chipUnselectedColor: Color(0xFFF4F4F5),
      chipSelectedTextColor: Colors.white,
      chipUnselectedTextColor: Color(0xFF52525B),
    ),
  ];

  static CategoryTheme getTheme(int index) =>
      themes[index % themes.length];

  // Slug → theme. Mapping by slug instead of position keeps colors stable when
  // the API returns the four main categories in a different order (e.g. after
  // a re-seed renumbers IDs).
  static const Map<String, int> _slugIndex = {
    'dd-buildstore': 0,
    'build-store': 0,
    'dd-foodstore': 1,
    'food-store': 1,
    'local-store': 2,
    'local-services': 3,
  };

  static CategoryTheme forSlug(String? slug, {int fallbackIndex = 0}) {
    final idx = _slugIndex[slug];
    return themes[(idx ?? fallbackIndex) % themes.length];
  }
}
