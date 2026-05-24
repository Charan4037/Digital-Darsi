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
    // Build Store — premium orange
    CategoryTheme(
      primary: Color(0xFFEA580C),
      primaryDark: Color(0xFFC2410C),
      primaryLight: Color(0xFFFFF7ED),
      headerTextColor: Color(0xFF18181B),
      searchBarColor: Color(0xFFF4F4F5),
      searchTextColor: Color(0xFF52525B),
      chipSelectedColor: Color(0xFF18181B),
      chipUnselectedColor: Color(0xFFF4F4F5),
      chipSelectedTextColor: Colors.white,
      chipUnselectedTextColor: Color(0xFF52525B),
    ),
    // Food Store — premium emerald green
    CategoryTheme(
      primary: Color(0xFF109D59),
      primaryDark: Color(0xFF0F9D58),
      primaryLight: Color(0xFFE8F5E9),
      headerTextColor: Color(0xFF18181B),
      searchBarColor: Color(0xFFF4F4F5),
      searchTextColor: Color(0xFF52525B),
      chipSelectedColor: Color(0xFF18181B),
      chipUnselectedColor: Color(0xFFF4F4F5),
      chipSelectedTextColor: Colors.white,
      chipUnselectedTextColor: Color(0xFF52525B),
    ),
    // General Store — premium royal blue
    CategoryTheme(
      primary: Color(0xFF1A73E8),
      primaryDark: Color(0xFF1557B0),
      primaryLight: Color(0xFFE8F0FE),
      headerTextColor: Color(0xFF18181B),
      searchBarColor: Color(0xFFF4F4F5),
      searchTextColor: Color(0xFF52525B),
      chipSelectedColor: Color(0xFF18181B),
      chipUnselectedColor: Color(0xFFF4F4F5),
      chipSelectedTextColor: Colors.white,
      chipUnselectedTextColor: Color(0xFF52525B),
    ),
    // Services — premium violet/purple
    CategoryTheme(
      primary: Color(0xFF7C3AED),
      primaryDark: Color(0xFF6D28D9),
      primaryLight: Color(0xFFF5F3FF),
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

  // Robust contains-based mapping for theme matching
  static CategoryTheme forSlug(String? slug, {int fallbackIndex = 1}) {
    if (slug == null) return themes[fallbackIndex % themes.length];
    final normalized = slug.toLowerCase().replaceAll('_', '-');
    if (normalized.contains('food')) return themes[1];
    if (normalized.contains('build')) return themes[0];
    if (normalized.contains('service')) return themes[3];
    if (normalized.contains('store')) return themes[2];
    return themes[fallbackIndex % themes.length];
  }

  // Robust contains-based mapping for theme matching by resource/image URL
  static CategoryTheme forUrl(String? url, {int fallbackIndex = 1}) {
    if (url == null) return themes[fallbackIndex % themes.length];
    final lower = url.toLowerCase();
    if (lower.contains('foodstore') || lower.contains('food-store')) return themes[1];
    if (lower.contains('buildstore') || lower.contains('build-store')) return themes[0];
    if (lower.contains('services') || lower.contains('local-services')) return themes[3];
    if (lower.contains('store')) return themes[2];
    return themes[fallbackIndex % themes.length];
  }

  // Robust contains-based mapping for emoji resolution
  static String emojiForSlug(String? slug) {
    if (slug == null) return '🛍️';
    final normalized = slug.toLowerCase().replaceAll('_', '-');
    if (normalized.contains('food')) return '🥑';
    if (normalized.contains('build')) return '🧱';
    if (normalized.contains('service')) return '🛠️';
    if (normalized.contains('store')) return '🛍️';
    return '🛍️';
  }

  // Robust contains-based mapping for dynamic department icons
  static IconData iconForSlug(String? slug) {
    if (slug == null) return Icons.shopping_bag_rounded;
    final normalized = slug.toLowerCase().replaceAll('_', '-');
    if (normalized.contains('food')) return Icons.restaurant_rounded;
    if (normalized.contains('build')) return Icons.construction_rounded;
    if (normalized.contains('service')) return Icons.room_service_rounded;
    if (normalized.contains('store')) return Icons.shopping_bag_rounded;
    return Icons.shopping_bag_rounded;
  }
}
