import 'dart:async';

import 'package:cupertino_ui/cupertino_ui.dart'
    show
        CupertinoLocalizations,
        DefaultCupertinoLocalizations,
        GlobalCupertinoLocalizations;
import 'package:material_ui/material_ui.dart';
import 'package:flutter_localizations/flutter_localizations.dart'
    hide GlobalMaterialLocalizations, GlobalCupertinoLocalizations;
import 'package:shared_preferences/shared_preferences.dart';
import 'core/database/app_store.dart';
import 'core/localization/app_strings.dart';
import 'core/services/api_client.dart';
import 'core/services/supabase_service.dart';
import 'core/theme/app_theme.dart';
import 'features/authentication/welcome_screen.dart';
import 'features/authentication/login_screen.dart';
import 'features/authentication/splash_screen.dart';
import 'features/dashboard/main_shell.dart';
import 'features/tutorial/tutorial_screen.dart';

const String _kActiveAccountKey = 'tempotrack_active_account';
const String _kStorePrefix = 'tempotrack_store_';
const String _kTutorialPrefix = 'tempotrack_tutorial_done_';
const String _kPendingRegTutorialPrefix = 'tempotrack_pending_reg_tutorial_';
const String _kVehicleNoPrefix = 'tempotrack_vehicle_no_';
const String _kLocaleKey = 'tempotrack_locale';
const String _kDarkModeKey = 'tempotrack_dark_mode';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    await SupabaseService.initialize();
  } catch (e) {
    SupabaseService.logDebug('Supabase init skipped/failed: $e');
  }
  runApp(const TempoTrackApp());
}

class TempoTrackApp extends StatefulWidget {
  const TempoTrackApp({super.key});

  @override
  State<TempoTrackApp> createState() => _TempoTrackAppState();
}

class _TempoTrackAppState extends State<TempoTrackApp> {
  final AppStore _store = AppStore();
  SharedPreferences? _prefs;
  String? _activeAccount;
  bool _hydrating = false;
  bool _autoSyncQueued = false;
  bool _initialized = false;
  bool _splashDone = false;

  Locale _locale = const Locale('en');
  bool _isDark = false;
  bool _showWelcome = true;
  bool _isLoggedIn = false;
  bool _showFirstTimeTutorial = false;

  @override
  void initState() {
    super.initState();
    _store.addListener(_onStoreChanged);
    _restoreSession();
    // Keep the logo splash crisp (~2.2s) regardless of background network sync speed.
    Future<void>.delayed(const Duration(milliseconds: 2200), () {
      if (mounted) {
        setState(() => _splashDone = true);
      }
    });
  }

  String _storeKeyFor(String account) => '$_kStorePrefix${account.trim().toLowerCase()}';
  String _tutorialKeyFor(String account) => '$_kTutorialPrefix${account.trim().toLowerCase()}';
  String _pendingRegTutorialKeyFor(String account) =>
      '$_kPendingRegTutorialPrefix${account.trim().toLowerCase()}';

  Future<void> _completeFirstTimeTutorial() async {
    final account = _activeAccount;
    if (account != null) {
      _prefs ??= await SharedPreferences.getInstance();
      await _prefs?.setBool(_tutorialKeyFor(account), true);
      await _prefs?.remove(_pendingRegTutorialKeyFor(account));
    }
    if (mounted) {
      setState(() => _showFirstTimeTutorial = false);
    }
  }

  Future<void> _restoreSession() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      _prefs = prefs;
      final savedAccount = (prefs.getString(_kActiveAccountKey) ?? '').trim().toLowerCase();

      // Always restore user's saved theme & language preference (even before login).
      final savedLocale = prefs.getString(_kLocaleKey);
      final savedDark = prefs.getBool(_kDarkModeKey);
      if (savedLocale == 'ta' || savedLocale == 'en') {
        _locale = Locale(savedLocale!);
      }
      if (savedDark != null) {
        _isDark = savedDark;
      }

      // 1. Prefer live FastAPI JWT session when API_BASE_URL is configured.
      if (ApiClient.isConfigured) {
        // If user has not explicitly signed out, enter their offline/local session
        // immediately so splash never kicks them back to the Login screen on slow
        // networks or Render cold starts.
        if (savedAccount.isNotEmpty) {
          _activeAccount = savedAccount;
          _hydrateStoreFor(savedAccount);
          if (mounted) {
            setState(() {
              _showWelcome = false;
              _isLoggedIn = true;
              _initialized = true;
            });
          }
          // Silently refresh JWT & sync in the background.
          unawaited(() async {
            final restored = await ApiClient.restoreSession();
            if (restored) {
              _syncVehicleFromUserOrCache(savedAccount, notify: true);
              await _syncAndPullFromPostgres();
            }
          }());
          return;
        }

        // No saved active account (user signed out or fresh install).
        final restored = await ApiClient.restoreSession();
        if (restored && ApiClient.currentUser != null) {
          final email = ((ApiClient.currentUser!['email'] as String?) ?? 'driver').toLowerCase();
          _activeAccount = email;
          await prefs.setString(_kActiveAccountKey, email);
          _hydrateStoreFor(email);
          if (mounted) {
            setState(() {
              _showWelcome = false;
              _isLoggedIn = true;
              _initialized = true;
            });
          }
          _syncAndPullFromPostgres();
          return;
        }
        if (mounted) {
          setState(() => _initialized = true);
        }
        return;
      }

      // 2. Staged fallback: Supabase Auth session when API_BASE_URL is not set.
      if (SupabaseService.isReady && SupabaseService.currentUser != null) {
        final email = (SupabaseService.currentUser!.email ?? 'driver').toLowerCase();
        _activeAccount = email;
        await prefs.setString(_kActiveAccountKey, email);
        _hydrateStoreFor(email);
        if (mounted) {
          setState(() {
            _showWelcome = false;
            _isLoggedIn = true;
            _initialized = true;
          });
        }
        _syncAndPullFromPostgres();
        return;
      }

      // 3. Fallback to saved local session email when running offline/signed-in.
      if (savedAccount.isNotEmpty) {
        _activeAccount = savedAccount;
        _hydrateStoreFor(savedAccount);
        if (mounted) {
          setState(() {
            _showWelcome = false;
            _isLoggedIn = true;
            _initialized = true;
          });
        }
        return;
      }
    } catch (e) {
      SupabaseService.logDebug('Restore session error: $e');
    }
    if (mounted) {
      setState(() => _initialized = true);
    }
  }

  Future<void> _syncAndPullFromPostgres() async {
    final useFastApi = ApiClient.isConfigured && ApiClient.isAuthenticated;
    final useSupabase = !useFastApi && SupabaseService.isReady && SupabaseService.currentUser != null;
    if (!useFastApi && !useSupabase) return;

    try {
      if (useSupabase) {
        await SupabaseService.ensureDriverWorkspace();
      }
      if (useFastApi && _activeAccount != null) {
        final remoteVeh = await ApiClient.fetchVehicleNumber();
        if (remoteVeh != null && remoteVeh.isNotEmpty) {
          _store.setVehicleNumber(remoteVeh);
          await _prefs?.setString(_vehicleKeyFor(_activeAccount!), remoteVeh);
        } else if (_store.vehicleNumber.isNotEmpty) {
          await ApiClient.updateVehicleNumber(_store.vehicleNumber);
        }
      }
      if (_store.pendingSyncCount > 0 && _store.isOnline) {
        await _store.syncNow();
      }
      final remote = useFastApi
          ? await ApiClient.fetchAllDriverRecords()
          : await SupabaseService.fetchAllDriverRecords();
      if (remote.isNotEmpty && _store.pendingSyncCount == 0) {
        _hydrating = true;
        try {
          _store.hydrateFromRemote(remote);
        } finally {
          _hydrating = false;
        }
        _persistActiveStore();
      }
    } catch (e) {
      SupabaseService.logDebug('Cloud sync/pull failed (keeping local data safe): $e');
    }
  }

  String _vehicleKeyFor(String account) => '$_kVehicleNoPrefix${account.trim().toLowerCase()}';

  void _syncVehicleFromUserOrCache(String account, {bool notify = false}) {
    final normalized = account.trim().toLowerCase();
    final remoteName = ApiClient.currentUser?['full_name']?.toString().trim() ?? '';
    if (remoteName.isNotEmpty) {
      _store.setDriverName(remoteName, notify: notify);
      _prefs?.setString('tempotrack_profile_name_$normalized', remoteName);
    } else {
      final cachedName = _prefs?.getString('tempotrack_profile_name_$normalized') ?? '';
      if (cachedName.trim().isNotEmpty) {
        _store.setDriverName(cachedName, notify: notify);
      }
    }
    final remoteVeh = ApiClient.currentUser?['vehicle_number']?.toString().trim() ?? '';
    if (remoteVeh.isNotEmpty) {
      _store.setVehicleNumber(remoteVeh, notify: notify);
      _prefs?.setString(_vehicleKeyFor(normalized), remoteVeh.toUpperCase());
      return;
    }
    final cachedVeh = _prefs?.getString(_vehicleKeyFor(normalized)) ?? '';
    if (cachedVeh.trim().isNotEmpty) {
      _store.setVehicleNumber(cachedVeh, notify: notify);
    }
  }

  Future<void> _hydrateStoreFor(String account) async {
    final raw = _prefs?.getString(_storeKeyFor(account));
    _hydrating = true;
    try {
      if (raw != null && raw.isNotEmpty) {
        _store.importSnapshotJson(raw);
      } else {
        _store.resetForAccount();
      }
      _syncVehicleFromUserOrCache(account);
    } catch (_) {
      _store.resetForAccount();
      _syncVehicleFromUserOrCache(account);
    } finally {
      _hydrating = false;
    }
  }

  void _persistActiveStore() {
    final account = _activeAccount;
    final prefs = _prefs;
    if (account == null || prefs == null) return;
    prefs.setString(_storeKeyFor(account), _store.exportSnapshotJson());
  }

  void _onStoreChanged() {
    if (_hydrating) return;
    _persistActiveStore();

    // Auto-upload queued records to FastAPI JWT / Supabase PostgreSQL in the background.
    final canSync = (ApiClient.isConfigured && ApiClient.isAuthenticated) ||
        (SupabaseService.isReady && SupabaseService.currentUser != null);
    if (canSync &&
        _store.isOnline &&
        !_store.isSyncing &&
        _store.pendingSyncCount > 0 &&
        !_autoSyncQueued) {
      _autoSyncQueued = true;
      Future<void>.microtask(() async {
        try {
          await _store.syncNow();
          _persistActiveStore();
        } finally {
          _autoSyncQueued = false;
        }
      });
    }
  }

  Future<void> _handleLogin(String account) async {
    final normalized = account.trim().toLowerCase();
    _prefs ??= await SharedPreferences.getInstance();
    _activeAccount = normalized;
    _hydrateStoreFor(normalized);
    await _prefs?.setString(_kActiveAccountKey, normalized);
    final pendingAfterReg = _prefs?.getBool(_pendingRegTutorialKeyFor(normalized)) ?? false;
    final seenTutorial = _prefs?.getBool(_tutorialKeyFor(normalized)) ?? false;
    final shouldShowTutorial = pendingAfterReg && !seenTutorial;
    if (shouldShowTutorial) {
      // Mark consumed immediately so the guide appears strictly once after registration + login.
      await _prefs?.setBool(_tutorialKeyFor(normalized), true);
      await _prefs?.remove(_pendingRegTutorialKeyFor(normalized));
    }
    await _syncAndPullFromPostgres();
    if (mounted) {
      setState(() {
        _showWelcome = false;
        _isLoggedIn = true;
        _showFirstTimeTutorial = shouldShowTutorial;
      });
    }
  }

  Future<void> _handleLogout() async {
    final canSync = (ApiClient.isConfigured && ApiClient.isAuthenticated) ||
        (SupabaseService.isReady && SupabaseService.currentUser != null);
    if (canSync && _store.pendingSyncCount > 0 && _store.isOnline) {
      await _store.syncNow();
    }
    _persistActiveStore();
    await _prefs?.remove(_kActiveAccountKey);
    if (ApiClient.isConfigured) {
      await ApiClient.logout();
    } else {
      await SupabaseService.signOut();
    }
    _hydrating = true;
    _store.resetForAccount();
    _hydrating = false;
    _activeAccount = null;
    if (mounted) {
      setState(() => _isLoggedIn = false);
    }
  }

  Future<void> _toggleLanguage() async {
    final nextCode = _locale.languageCode == 'en' ? 'ta' : 'en';
    setState(() {
      _locale = Locale(nextCode);
    });
    _prefs ??= await SharedPreferences.getInstance();
    await _prefs?.setString(_kLocaleKey, nextCode);
  }

  Future<void> _toggleTheme() async {
    final nextDark = !_isDark;
    setState(() {
      _isDark = nextDark;
    });
    _prefs ??= await SharedPreferences.getInstance();
    await _prefs?.setBool(_kDarkModeKey, nextDark);
  }

  @override
  void dispose() {
    _store.removeListener(_onStoreChanged);
    _store.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final strings = AppStrings(_locale);

    Widget home;
    if (!_initialized || !_splashDone) {
      home = const AnimatedSplashScreen(key: ValueKey('splash'));
    } else if (_showWelcome) {
      home = WelcomeScreen(
        key: const ValueKey('welcome'),
        onContinue: () => setState(() => _showWelcome = false),
      );
    } else if (!_isLoggedIn) {
      home = LoginScreen(
        key: const ValueKey('login'),
        onLoginSuccess: _handleLogin,
      );
    } else if (_showFirstTimeTutorial) {
      home = TutorialScreen(
        key: const ValueKey('tutorial'),
        isFirstLogin: true,
        onComplete: _completeFirstTimeTutorial,
      );
    } else {
      home = MainShell(
        key: const ValueKey('main'),
        onLogout: _handleLogout,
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
        localizationsDelegates: const [
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
          _FallbackCupertinoLocalizationsDelegate(),
        ],
        supportedLocales: const [
          Locale('en'),
          Locale('ta'),
        ],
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
        home: AnimatedSwitcher(
          duration: const Duration(milliseconds: 450),
          switchInCurve: Curves.easeOut,
          switchOutCurve: Curves.easeIn,
          child: home,
        ),
      ),
    );
  }
}

/// Fallback CupertinoLocalizations delegate so Tamil ('ta') never logs
/// "A CupertinoLocalizations delegate that supports the ta locale was not found."
class _FallbackCupertinoLocalizationsDelegate
    extends LocalizationsDelegate<CupertinoLocalizations> {
  const _FallbackCupertinoLocalizationsDelegate();

  @override
  bool isSupported(Locale locale) => locale.languageCode == 'ta';

  @override
  Future<CupertinoLocalizations> load(Locale locale) =>
      DefaultCupertinoLocalizations.load(locale);

  @override
  bool shouldReload(covariant _FallbackCupertinoLocalizationsDelegate old) =>
      false;
}
