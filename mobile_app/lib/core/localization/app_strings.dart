import 'package:material_ui/material_ui.dart';
import '../database/app_store.dart';

class AppStrings {
  final Locale locale;
  AppStrings(this.locale);

  bool get isTamil => locale.languageCode == 'ta';

  String get appName => isTamil ? 'டெம்போ டிராக்' : 'TempoTrack';
  String get tagline => isTamil
      ? 'ஸ்மார்ட் போக்குவரத்து. எளிய நிர்வாகம்.'
      : 'Smart Transportation. Simple Management.';
  String get getStarted => isTamil ? 'தொடங்குங்கள்' : 'Get Started';
  String get signIn => isTamil ? 'உள்நுழைக' : 'Sign In';
  String get navHome => isTamil ? 'முகப்பு' : 'Home';
  String get navTrips => isTamil ? 'பயணங்கள்' : 'Trips';
  String get navAddTrip => isTamil ? 'புதிய பயணம்' : 'Add Trip';
  String get navExpenses => isTamil ? 'செலவுகள்' : 'Expenses';
  String get navMore => isTamil ? 'மேலும்' : 'More';
  String get offlineReady => isTamil
      ? 'ஆஃப்லைன் தயார் • SQLite/Outbox'
      : 'Offline-Ready • Local Outbox Sync';
  String get todayTrips => isTamil ? 'இன்றைய பயணங்கள்' : "Today's Trips";
  String get todayKm => isTamil ? 'இன்றைய தூரம்' : "Today's Distance";
  String get todayRevenue => isTamil ? 'இன்றைய வருவாய்' : "Today's Revenue";
  String get pendingBalance => isTamil ? 'நிலுவைத் தொகை' : 'Pending Balance';
  String get recentTrips => isTamil ? 'சமீபத்திய பயணங்கள்' : 'Recent Trips';
  String get saveTrip => isTamil ? 'பயணம் சேமி' : 'Save Trip';
  String get companies => isTamil ? 'நிறுவனங்கள்' : 'Companies';
  String get payments => isTamil ? 'கட்டணங்கள்' : 'Payments';
  String get fuel => isTamil ? 'டீசல் கொள்முதல்' : 'Diesel Purchases';
  String get reports => isTamil ? 'நிதி அறிக்கை' : 'Financial Reports';
  String get analytics => isTamil ? 'பகுப்பாய்வு' : 'Analytics';
  String get syncCenter => isTamil ? 'ஒத்திசைவு மையம்' : 'Sync Center';
  String get language => isTamil ? 'மொழி' : 'Language';
  String get darkMode => isTamil ? 'இருண்ட நிலை' : 'Dark Mode';
}

class AppStringsScope extends InheritedWidget {
  final AppStrings strings;
  final AppStore store;
  final VoidCallback onToggleLanguage;
  final VoidCallback onToggleTheme;
  final bool isDarkMode;

  const AppStringsScope({
    super.key,
    required this.strings,
    required this.store,
    required this.onToggleLanguage,
    required this.onToggleTheme,
    required this.isDarkMode,
    required super.child,
  });

  static AppStringsScope of(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<AppStringsScope>();
    assert(scope != null, 'AppStringsScope not found in widget tree');
    return scope!;
  }

  @override
  bool updateShouldNotify(covariant AppStringsScope oldWidget) =>
      strings.locale != oldWidget.strings.locale ||
      isDarkMode != oldWidget.isDarkMode ||
      store != oldWidget.store;
}
