import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// App-wide locale selection, persisted in SharedPreferences.
/// Only `en` and `te` are supported. Default is `en`.
///
/// Every API call reads [current] synchronously to set the Accept-Language
/// header. Screens that should re-fetch when the user switches language
/// listen to [notifier].
class LocaleService {
  LocaleService._();

  static const String _prefsKey = 'app_locale';
  static const String english = 'en';
  static const String telugu = 'te';
  static const List<String> supported = [english, telugu];

  static final ValueNotifier<String> notifier = ValueNotifier<String>(english);

  static String get current => notifier.value;

  static Future<void> init() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getString(_prefsKey);
    if (saved != null && supported.contains(saved)) {
      notifier.value = saved;
    }
  }

  static Future<void> set(String locale) async {
    if (!supported.contains(locale)) return;
    if (notifier.value == locale) return;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefsKey, locale);
    notifier.value = locale;
  }

  static String displayName(String locale) {
    switch (locale) {
      case telugu:
        return 'తెలుగు (Telugu)';
      case english:
      default:
        return 'English';
    }
  }
}
