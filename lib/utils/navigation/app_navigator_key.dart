import 'package:flutter/material.dart';

/// Global navigator key, so non-widget code (e.g. [ApiService]'s response
/// handling) can push a screen without needing a [BuildContext] of its own.
/// Used specifically for the rare `area_required` defensive redirect — see
/// ApiService._get's handling and MaterialApp's `navigatorKey:`.
final GlobalKey<NavigatorState> appNavigatorKey = GlobalKey<NavigatorState>();
