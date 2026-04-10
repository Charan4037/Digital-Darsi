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
