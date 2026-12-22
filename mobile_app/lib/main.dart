import 'package:flutter/material.dart';
import 'core/database/app_store.dart';
import 'core/localization/app_strings.dart';
import 'core/theme/app_theme.dart';
import 'features/authentication/welcome_screen.dart';
import 'features/authentication/login_screen.dart';
import 'features/dashboard/main_shell.dart';

void main() {
  runApp(const TempoTrackApp());
}

class TempoTrackApp extends StatefulWidget {
  const TempoTrackApp({super.key});

  @override
  State<TempoTrackApp> createState() => _TempoTrackAppState();
}

class _TempoTrackAppState extends State<TempoTrackApp> {
  final AppStore _store = AppStore();
  Locale _locale = const Locale('en');
  bool _isDark = false;
  bool _showWelcome = true;
  bool _isLoggedIn = false;

  void _toggleLanguage() {
    setState(() {
      _locale = _locale.languageCode == 'en'
          ? const Locale('ta')
          : const Locale('en');
    });
  }

  void _toggleTheme() {
    setState(() {
      _isDark = !_isDark;
    });
  }

  @override
  void dispose() {
    _store.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final strings = AppStrings(_locale);

    Widget home;
    if (_showWelcome) {
      home = WelcomeScreen(
        onContinue: () => setState(() => _showWelcome = false),
      );
    } else if (!_isLoggedIn) {
      home = LoginScreen(
        onLoginSuccess: () => setState(() => _isLoggedIn = true),
      );
    } else {
      home = MainShell(
        onLogout: () => setState(() => _isLoggedIn = false),
      );
    }

    return AppStringsScope(
      strings: strings,
      store: _store,
      onToggleLanguage: _toggleLanguage,
      onToggleTheme: _toggleTheme,
      isDarkMode: _isDark,
      child: MaterialApp(
        title: 'TempoTrack',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light(),
        darkTheme: AppTheme.dark(),
        themeMode: _isDark ? ThemeMode.dark : ThemeMode.light,
        locale: _locale,
        builder: (context, child) {
          final width = MediaQuery.sizeOf(context).width;
          if (width <= 520 || child == null) {
            return child ?? const SizedBox.shrink();
          }
          // Center in a phone-sized viewport when previewing on desktop Chrome.
          return Container(
            color: const Color(0xFF070C16),
            alignment: Alignment.center,
            padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 12),
            child: Container(
              width: 412,
              height: 860,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(32),
                border: Border.all(color: const Color(0xFF1E2D45), width: 3),
                boxShadow: const [
                  BoxShadow(
                    color: Colors.black54,
                    blurRadius: 36,
                    offset: Offset(0, 18),
                  ),
                ],
              ),
              clipBehavior: Clip.antiAlias,
              child: child,
            ),
          );
        },
        home: home,
      ),
    );
  }
}
