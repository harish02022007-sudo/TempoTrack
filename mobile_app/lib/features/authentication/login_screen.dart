import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../core/localization/app_strings.dart';
import '../../core/services/api_client.dart';
import '../../core/services/supabase_service.dart';
import '../../core/theme/app_theme.dart';
import 'otp_verification_screen.dart';

class LoginScreen extends StatefulWidget {
  final ValueChanged<String> onLoginSuccess;
  const LoginScreen({super.key, required this.onLoginSuccess});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _nameCtrl = TextEditingController();
  final _vehicleNoCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();
  bool _isSignUp = false;
  bool _isLoading = false;
  String? _errorText;
  String? _infoText;

  @override
  void dispose() {
    _nameCtrl.dispose();
    _vehicleNoCtrl.dispose();
    _emailCtrl.dispose();
    _passwordCtrl.dispose();
    super.dispose();
  }

  Future<void> _markPendingTutorialAfterRegistration(String email) async {
    final normalized = email.trim().toLowerCase();
    if (normalized.isEmpty) return;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('tempotrack_pending_reg_tutorial_$normalized', true);
    await prefs.setBool('tempotrack_tutorial_done_$normalized', false);
  }

  void _openOtpScreen(String email, String purpose, {String? successMsg}) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => OtpVerificationScreen(
          email: email,
          purpose: purpose,
          onVerified: () async {
            if (purpose == 'verify_email') {
              await _markPendingTutorialAfterRegistration(email);
            }
            if (!mounted) return;
            Navigator.of(context).pop();
            setState(() {
              _isSignUp = false;
              _isLoading = false;
              _errorText = null;
              _infoText = successMsg ??
                  (purpose == 'reset_password'
                      ? 'Password updated! Sign in with your new password.'
                      : 'Email verified! You can now sign in.');
            });
          },
        ),
      ),
    );
  }

  Future<void> _forgotPassword() async {
    final email = _emailCtrl.text.trim().toLowerCase();
    if (!email.contains('@')) {
      setState(() => _errorText = 'Enter your email address first, then tap Forgot Password.');
      return;
    }
    setState(() {
      _isLoading = true;
      _errorText = null;
      _infoText = null;
    });
    try {
      await ApiClient.forgotPassword(email);
      if (!mounted) return;
      setState(() => _isLoading = false);
      _openOtpScreen(email, 'reset_password');
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _errorText = ApiClient.extractError(e);
      });
    }
  }

  Future<void> _submit(bool isTamil) async {
    final name = _nameCtrl.text.trim();
    final vehicleNo = _vehicleNoCtrl.text.trim().toUpperCase().replaceAll(RegExp(r'\s+'), ' ');
    final email = _emailCtrl.text.trim().toLowerCase();
    final password = _passwordCtrl.text;
    final useFastApi = ApiClient.isConfigured;

    if (_isSignUp && name.length < 2) {
      setState(() {
        _errorText = isTamil ? 'முழுப் பெயரை உள்ளிடவும்.' : 'Please enter your full name.';
        _infoText = null;
      });
      return;
    }
    if (_isSignUp && vehicleNo.length < 4) {
      setState(() {
        _errorText = isTamil
            ? 'சரியான வாகன எண்ணை உள்ளிடவும் (எ.கா. TN 37 AB 1234).'
            : 'Please enter a valid vehicle number (e.g. TN 37 AB 1234).';
        _infoText = null;
      });
      return;
    }
    if (email.isEmpty || ((useFastApi || SupabaseService.isReady) && !email.contains('@'))) {
      setState(() {
        _errorText = isTamil
            ? 'சரியான மின்னஞ்சல் முகவரியை உள்ளிடவும்.'
            : 'Please enter a valid email address.';
        _infoText = null;
      });
      return;
    }
    final minLen = useFastApi ? 8 : 6;
    if ((useFastApi || SupabaseService.isReady) && password.length < minLen) {
      setState(() {
        _errorText = isTamil
            ? 'கடவுச்சொல் குறைந்தது $minLen எழுத்துகள் இருக்க வேண்டும்.'
            : 'Password must be at least $minLen characters.';
        _infoText = null;
      });
      return;
    }

    // 1. Custom FastAPI JWT + 6-digit Email OTP flow
    if (useFastApi) {
      setState(() {
        _isLoading = true;
        _errorText = null;
        _infoText = null;
      });
      try {
        if (_isSignUp) {
          await ApiClient.register(
            fullName: name,
            email: email,
            vehicleNumber: vehicleNo,
            password: password,
            preferredLanguage: isTamil ? 'ta' : 'en',
          );
          final prefs = await SharedPreferences.getInstance();
          await prefs.setString('tempotrack_profile_name_$email', name);
          await prefs.setString('tempotrack_vehicle_no_$email', vehicleNo);
          if (!mounted) return;
          setState(() => _isLoading = false);
          _openOtpScreen(email, 'verify_email');
        } else {
          await ApiClient.login(identifier: email, password: password);
          if (!mounted) return;
          widget.onLoginSuccess(email);
        }
      } catch (e) {
        if (!mounted) return;
        final msg = ApiClient.extractError(e);
        if (msg.contains('password_setup_required')) {
          setState(() => _isLoading = false);
          await _forgotPassword();
          return;
        }
        if (msg.toLowerCase().contains('email verification required')) {
          setState(() => _isLoading = false);
          try {
            await ApiClient.resendOtp(email: email, purpose: 'verify_email');
          } catch (_) {
            // Even if cooldown is active, let the user enter their existing OTP.
          }
          if (!mounted) return;
          _openOtpScreen(email, 'verify_email');
          return;
        }
        setState(() {
          _isLoading = false;
          _errorText = msg;
        });
      }
      return;
    }

    // 2. Staged fallback: local-only mode if neither backend is configured
    if (!SupabaseService.isReady) {
      setState(() {
        _errorText = null;
        _infoText = null;
      });
      widget.onLoginSuccess(email);
      return;
    }

    // 3. Staged fallback: existing Supabase Auth
    setState(() {
      _isLoading = true;
      _errorText = null;
      _infoText = null;
    });

    try {
      if (_isSignUp) {
        final user = await SupabaseService.signUp(
          fullName: name,
          email: email,
          password: password,
          preferredLanguage: isTamil ? 'ta' : 'en',
        );
        if (!mounted) return;
        if (SupabaseService.currentUser == null || user == null) {
          await _markPendingTutorialAfterRegistration(email);
          if (!mounted) return;
          setState(() {
            _isLoading = false;
            _infoText = isTamil
                ? 'கணக்கு உருவாக்கப்பட்டது! உங்கள் மின்னஞ்சலைச் சரிபார்த்து உள்நுழையவும்.'
                : 'Account created! Please check your email to confirm, then sign in.';
            _isSignUp = false;
          });
          return;
        }
        await _markPendingTutorialAfterRegistration(email);
        if (!mounted) return;
        widget.onLoginSuccess(email);
      } else {
        await SupabaseService.signIn(email, password);
        if (!mounted) return;
        widget.onLoginSuccess(email);
      }
    } catch (e) {
      if (!mounted) return;
      final msg = e.toString().replaceFirst('Bad state: ', '').replaceFirst('AuthException: ', '');
      setState(() {
        _isLoading = false;
        _errorText = msg;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final scope = AppStringsScope.of(context);
    final s = scope.strings;
    final useFastApi = ApiClient.isConfigured;
    final cloudConnected = useFastApi || SupabaseService.isReady;

    return Scaffold(
      appBar: AppBar(
        title: Text(s.appName, style: const TextStyle(fontWeight: FontWeight.w700)),
        actions: [
          TextButton.icon(
            onPressed: scope.onToggleLanguage,
            icon: const Icon(Icons.language_rounded, size: 18),
            label: Text(s.isTamil ? 'EN' : 'தமிழ்'),
          ),
        ],
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(24),
          children: [
            const SizedBox(height: 10),
            Align(
              alignment: Alignment.centerLeft,
              child: Chip(
                avatar: Icon(
                  cloudConnected ? Icons.cloud_done_rounded : Icons.cloud_off_rounded,
                  size: 16,
                  color: cloudConnected ? AppColors.tealAccent : AppColors.warning,
                ),
                label: Text(
                  useFastApi
                      ? (s.isTamil ? 'JWT Auth இணைப்பு தயார்' : 'FastAPI JWT Connected')
                      : (cloudConnected
                          ? (s.isTamil ? 'PostgreSQL இணைக்கப்பட்டுள்ளது' : 'Supabase PostgreSQL Connected')
                          : (s.isTamil ? 'ஆஃப்லைன் உள்ளூர் சேமிப்பு' : 'Local-only mode')),
                  style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700),
                ),
                visualDensity: VisualDensity.compact,
              ),
            ),
            const SizedBox(height: 12),
            Text(
              _isSignUp ? (s.isTamil ? 'புதிய ஓட்டுநர் கணக்கு' : 'Create Driver Account') : s.signIn,
              style: Theme.of(context).textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 8),
            Text(
              s.isTamil
                  ? 'ஓட்டுநர்களுக்கான ஆன்ட்ராய்டு செயலி மட்டும். முதன்மை நிர்வாகிகள் இணையதள டாஷ்போர்டைப் பயன்படுத்தவும்.'
                  : 'Drivers only — trips, customers, payments, fuel & expenses are synced securely to PostgreSQL. Main Admin uses the Web Portal.',
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: AppColors.secondaryText),
            ),
            const SizedBox(height: 20),
            if (cloudConnected)
              Padding(
                padding: const EdgeInsets.only(bottom: 16),
                child: SegmentedButton<bool>(
                  segments: [
                    ButtonSegment(value: false, label: Text(s.isTamil ? 'உள்நுழை' : 'Sign In')),
                    ButtonSegment(value: true, label: Text(s.isTamil ? 'பதிவு செய்' : 'Sign Up')),
                  ],
                  selected: {_isSignUp},
                  onSelectionChanged: _isLoading
                      ? null
                      : (sel) => setState(() {
                            _isSignUp = sel.first;
                            _errorText = null;
                          }),
                ),
              ),
            if (_errorText != null)
              Container(
                margin: const EdgeInsets.only(bottom: 14),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppColors.danger.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppColors.danger.withValues(alpha: 0.4)),
                ),
                child: Text(_errorText!, style: const TextStyle(color: AppColors.danger, fontSize: 13)),
              ),
            if (_infoText != null)
              Container(
                margin: const EdgeInsets.only(bottom: 14),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppColors.success.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppColors.success.withValues(alpha: 0.4)),
                ),
                child: Text(_infoText!, style: const TextStyle(color: AppColors.success, fontSize: 13)),
              ),
            if (_isSignUp) ...[
              TextField(
                controller: _nameCtrl,
                textCapitalization: TextCapitalization.words,
                decoration: InputDecoration(
                  labelText: s.isTamil ? 'முழுப் பெயர்' : 'Full Name',
                  prefixIcon: const Icon(Icons.badge_outlined),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _vehicleNoCtrl,
                textCapitalization: TextCapitalization.characters,
                decoration: InputDecoration(
                  labelText: s.isTamil ? 'வாகன எண் (எ.கா. TN 37 AB 1234)' : 'Vehicle Number (e.g. TN 37 AB 1234)',
                  prefixIcon: const Icon(Icons.local_shipping_outlined),
                ),
              ),
              const SizedBox(height: 14),
            ],
            TextField(
              controller: _emailCtrl,
              keyboardType: TextInputType.emailAddress,
              onSubmitted: (_) => _submit(s.isTamil),
              decoration: InputDecoration(
                labelText: s.isTamil ? 'மின்னஞ்சல்' : 'Email Address',
                prefixIcon: const Icon(Icons.person_outline_rounded),
              ),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _passwordCtrl,
              obscureText: true,
              onSubmitted: (_) => _submit(s.isTamil),
              decoration: InputDecoration(
                labelText: s.isTamil ? 'கடவுச்சொல்' : 'Password',
                prefixIcon: const Icon(Icons.lock_outline_rounded),
              ),
            ),
            if (useFastApi && !_isSignUp)
              Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                  onPressed: _isLoading ? null : _forgotPassword,
                  child: Text(s.isTamil ? 'கடவுச்சொல் மறந்ததா? (OTP)' : 'Forgot Password / First-Time OTP Setup'),
                ),
              ),
            const SizedBox(height: 14),
            ElevatedButton(
              onPressed: _isLoading ? null : () => _submit(s.isTamil),
              child: _isLoading
                  ? const SizedBox(
                      height: 20,
                      width: 20,
                      child: CircularProgressIndicator(strokeWidth: 2.2),
                    )
                  : Text(_isSignUp ? (s.isTamil ? 'கணக்கு உருவாக்கு (OTP)' : 'Create Account & Send OTP') : s.signIn),
            ),
          ],
        ),
      ),
    );
  }
}
