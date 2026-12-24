import 'package:flutter/material.dart';
import '../../core/localization/app_strings.dart';
import '../../core/services/supabase_service.dart';
import '../../core/theme/app_theme.dart';

class LoginScreen extends StatefulWidget {
  final ValueChanged<String> onLoginSuccess;
  const LoginScreen({super.key, required this.onLoginSuccess});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _nameCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();
  bool _isSignUp = false;
  bool _isLoading = false;
  String? _errorText;
  String? _infoText;

  @override
  void dispose() {
    _nameCtrl.dispose();
    _emailCtrl.dispose();
    _passwordCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit(bool isTamil) async {
    final name = _nameCtrl.text.trim();
    final email = _emailCtrl.text.trim().toLowerCase();
    final password = _passwordCtrl.text;

    if (_isSignUp && name.length < 2) {
      setState(() {
        _errorText = isTamil ? 'முழுப் பெயரை உள்ளிடவும்.' : 'Please enter your full name.';
        _infoText = null;
      });
      return;
    }
    if (email.isEmpty || (SupabaseService.isReady && !email.contains('@'))) {
      setState(() {
        _errorText = isTamil
            ? 'சரியான மின்னஞ்சல் முகவரியை உள்ளிடவும்.'
            : 'Please enter a valid email address.';
        _infoText = null;
      });
      return;
    }
    if (SupabaseService.isReady && password.length < 6) {
      setState(() {
        _errorText = isTamil
            ? 'கடவுச்சொல் குறைந்தது 6 எழுத்துகள் இருக்க வேண்டும்.'
            : 'Password must be at least 6 characters.';
        _infoText = null;
      });
      return;
    }

    // Offline local fallback when launched without --dart-define Supabase config.
    if (!SupabaseService.isReady) {
      setState(() {
        _errorText = null;
        _infoText = null;
      });
      widget.onLoginSuccess(email);
      return;
    }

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
          setState(() {
            _isLoading = false;
            _infoText = isTamil
                ? 'கணக்கு உருவாக்கப்பட்டது! உங்கள் மின்னஞ்சலைச் சரிபார்த்து உள்நுழையவும்.'
                : 'Account created! Please check your email to confirm, then sign in.';
            _isSignUp = false;
          });
          return;
        }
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
    final cloudConnected = SupabaseService.isReady;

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
                  cloudConnected
                      ? (s.isTamil ? 'PostgreSQL இணைக்கப்பட்டுள்ளது' : 'Supabase PostgreSQL Connected')
                      : (s.isTamil ? 'ஆஃப்லைன் உள்ளூர் சேமிப்பு' : 'Local-only mode (no SUPABASE_URL)'),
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
                    ButtonSegment(
                      value: false,
                      label: Text(s.isTamil ? 'உள்நுழை' : 'Sign In'),
                    ),
                    ButtonSegment(
                      value: true,
                      label: Text(s.isTamil ? 'பதிவு செய்' : 'Sign Up'),
                    ),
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
            const SizedBox(height: 22),
            ElevatedButton(
              onPressed: _isLoading ? null : () => _submit(s.isTamil),
              child: _isLoading
                  ? const SizedBox(
                      height: 20,
                      width: 20,
                      child: CircularProgressIndicator(strokeWidth: 2.2),
                    )
                  : Text(_isSignUp ? (s.isTamil ? 'கணக்கு உருவாக்கு' : 'Create Driver Account') : s.signIn),
            ),
          ],
        ),
      ),
    );
  }
}
