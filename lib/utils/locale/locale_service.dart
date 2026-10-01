import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// App-wide locale selection, persisted in SharedPreferences.
/// Only `en` and `te` are supported. Default is `te`.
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

  static final ValueNotifier<String> notifier = ValueNotifier<String>(telugu);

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

class Loc {
  static const Map<String, Map<String, String>> _localizedValues = {
    'en': {
      'deliver_to': 'Deliver to',
      'search_hint': 'Search for products, brands...',
      'shop_by_category': 'Shop by Category',
      'explore_collections': 'Explore collections from this store',
      'view_all': 'View all',
      'just_for_you': 'Just for you',
      'curated_picks': 'Curated picks from selected store',
      'add_to_cart': 'ADD',
      'added': 'ADDED',
      'min_delivery': '15 MIN',
      'profile_title': 'Profile',
      'edit_profile': 'Edit Profile',
      'my_orders': 'My Orders',
      'wishlist': 'Wishlist',
      'my_addresses': 'My Addresses',
      'delivery_area': 'Delivery Area',
      'payment_methods': 'Payment Methods',
      'settings': 'Settings',
      'help_support': 'Help & Support',
      'logout': 'Logout',
      'guest_user': 'Guest User',
      'total_orders': 'Total Orders',
      'language': 'Language',
      'telugu': 'తెలుగు (Telugu)',
      'english': 'English',
      'save': 'Save Changes',
      'empty_wishlist_msg': 'Tap the heart icon on products to keep track of them.',
      'admin_dashboard': 'Admin Dashboard',
      'delete_my_account': 'Delete My Account',
      'logout_confirm_message': 'Are you sure you want to logout?',
      'logged_out_success': 'Logged out successfully',
      'delete_account_title': 'Delete account',
      'delete_account_message':
          'This will permanently delete your account and all your data, '
          'and you will be logged out. Continue?',
      'delete_label': 'Delete',
      'account_deleted_success': 'Your account has been deleted.',
    },
    'te': {
      'deliver_to': 'డెలివరీ చిరునామా',
      'search_hint': 'ఉత్పత్తులు, బ్రాండ్‌ల కోసం వెతకండి...',
      'shop_by_category': 'వర్గం వారీగా షాపింగ్ చేయండి',
      'explore_collections': 'ఈ స్టోర్ నుండి కలెక్షన్‌లను అన్వేషించండి',
      'view_all': 'మొత్తం చూడండి',
      'just_for_you': 'ముఖ్యంగా మీ కోసం',
      'curated_picks': 'ఎంచుకున్న స్టోర్ నుండి ఉత్తమ ఉత్పత్తులు',
      'add_to_cart': 'కార్ట్‌కు చేర్చు',
      'added': 'చేర్చబడింది',
      'min_delivery': '15 నిమిషాలు',
      'profile_title': 'ప్రొఫైల్',
      'edit_profile': 'ప్రొఫైల్ సవరించు',
      'my_orders': 'నా ఆర్డర్లు',
      'wishlist': 'ఇష్టమైనవి (విష్‌లిస్ట్)',
      'my_addresses': 'నా చిరునామాలు',
      'delivery_area': 'డెలివరీ ప్రాంతం',
      'payment_methods': 'చెల్లింపు పద్ధతులు',
      'settings': 'సెట్టింగులు',
      'help_support': 'సహాయం & మద్దతు',
      'logout': 'లాగౌట్',
      'guest_user': 'అతిథి వినియోగదారు',
      'total_orders': 'మొత్తం ఆర్డర్లు',
      'language': 'భాష',
      'telugu': 'తెలుగు (Telugu)',
      'english': 'English',
      'save': 'మార్పులను సేవ్ చేయి',
      'empty_wishlist_msg': 'ఉత్పత్తులను ఇష్టమైనవిగా గుర్తించడానికి గుండె గుర్తుపై నొక్కండి.',
      'admin_dashboard': 'అడ్మిన్ డాష్‌బోర్డ్',
      'delete_my_account': 'నా ఖాతాను తొలగించండి',
      'logout_confirm_message': 'మీరు ఖచ్చితంగా లాగ్ అవుట్ చేయాలనుకుంటున్నారా?',
      'logged_out_success': 'విజయవంతంగా లాగ్ అవుట్ అయ్యారు',
      'delete_account_title': 'ఖాతాను తొలగించండి',
      'delete_account_message':
          'ఇది మీ ఖాతాను మరియు మీ మొత్తం డేటాను శాశ్వతంగా తొలగిస్తుంది, '
          'మరియు మీరు లాగ్ అవుట్ చేయబడతారు. కొనసాగించాలా?',
      'delete_label': 'తొలగించు',
      'account_deleted_success': 'మీ ఖాతా తొలగించబడింది.',
    }
  };

  static String get(String key) {
    final lang = LocaleService.current;
    return _localizedValues[lang]?[key] ?? _localizedValues['en']?[key] ?? key;
  }
}

