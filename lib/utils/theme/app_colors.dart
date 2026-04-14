import 'package:flutter/material.dart';

class AppColors {
  // Gradient colors from the logo (orange to purple to blue-green)
  static const Color primaryColor = Color(0xFFFF6B35); // Orange
  static const Color secondaryColor = Color(0xFF8B5CF6); // Purple
  static const Color accentColor = Color(0xFF06B6D4); // Blue-green/teal
  static const Color backgroundColor = Color(0xFFF5F5F5);
  static const Color surfaceColor = Colors.white;
  static const Color errorColor = Color(0xFFD32F2F);
  static const Color textColor = Color(0xFF212121);
  static const Color secondaryTextColor = Color(0xFF757575);
  static const Color dividerColor = Color(0xFFE0E0E0);
  static const Color borderColor = Color(0xFFE0E0E0);

  // Additional gradient colors
  static const Color gradientStart = Color(0xFFFF6B35); // Orange
  static const Color gradientMiddle = Color(0xFFEC4899); // Pink
  static const Color gradientEnd = Color(0xFF06B6D4); // Teal

  // Auth specific colors
  static const Color authBorderColor = Color(0xFFE0E0E0);
  static const Color buttonTextColor = Colors.white;

  // Static instance for singleton pattern
  static final AppColors _instance = AppColors._internal();
  factory AppColors() => _instance;
  AppColors._internal();

  // Backward compatibility
  Color get white => Colors.white;
  Color get black => Colors.black;
  Color get newTextColor => textColor;
}

/// Theme data for each store category — drives the header/page theming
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
    // Build Store — warm orange
    CategoryTheme(
      primary: Color(0xFFFF6B35),
      primaryDark: Color(0xFFE55A25),
      primaryLight: Color(0xFFFFF3ED),
      headerTextColor: Colors.white,
      searchBarColor: Color(0x33FFFFFF),
      searchTextColor: Color(0xCCFFFFFF),
      chipSelectedColor: Colors.white,
      chipUnselectedColor: Color(0x33FFFFFF),
      chipSelectedTextColor: Color(0xFFFF6B35),
      chipUnselectedTextColor: Color(0xE6FFFFFF),
    ),
    // Food Store — fresh green
    CategoryTheme(
      primary: Color(0xFF0B8A49),
      primaryDark: Color(0xFF067A3E),
      primaryLight: Color(0xFFEDF7F1),
      headerTextColor: Colors.white,
      searchBarColor: Color(0x33FFFFFF),
      searchTextColor: Color(0xCCFFFFFF),
      chipSelectedColor: Colors.white,
      chipUnselectedColor: Color(0x33FFFFFF),
      chipSelectedTextColor: Color(0xFF0B8A49),
      chipUnselectedTextColor: Color(0xE6FFFFFF),
    ),
    // Local Store — rich blue
    CategoryTheme(
      primary: Color(0xFF1565C0),
      primaryDark: Color(0xFF0D47A1),
      primaryLight: Color(0xFFE8F0FE),
      headerTextColor: Colors.white,
      searchBarColor: Color(0x33FFFFFF),
      searchTextColor: Color(0xCCFFFFFF),
      chipSelectedColor: Colors.white,
      chipUnselectedColor: Color(0x33FFFFFF),
      chipSelectedTextColor: Color(0xFF1565C0),
      chipUnselectedTextColor: Color(0xE6FFFFFF),
    ),
    // Local Services — deep purple
    CategoryTheme(
      primary: Color(0xFF7B1FA2),
      primaryDark: Color(0xFF6A1B9A),
      primaryLight: Color(0xFFF3E5F5),
      headerTextColor: Colors.white,
      searchBarColor: Color(0x33FFFFFF),
      searchTextColor: Color(0xCCFFFFFF),
      chipSelectedColor: Colors.white,
      chipUnselectedColor: Color(0x33FFFFFF),
      chipSelectedTextColor: Color(0xFF7B1FA2),
      chipUnselectedTextColor: Color(0xE6FFFFFF),
    ),
  ];

  static CategoryTheme getTheme(int index) =>
      themes[index % themes.length];
}
