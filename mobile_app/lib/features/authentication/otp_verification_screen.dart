import 'dart:async';
import 'package:material_ui/material_ui.dart';
import '../../core/localization/app_strings.dart';
import '../../core/services/api_client.dart';
import '../../core/theme/app_theme.dart';

class OtpVerificationScreen extends StatefulWidget {
  final String email;
  final String purpose; // 'verify_email' | 'reset_password'
  final VoidCallback onVerified;

  const OtpVerificationScreen({
    super.key,
    required this.email,
    this.purpose = 'verify_email',
    required this.onVerified,
  });

  @override
  State<OtpVerificationScreen> createState() => _OtpVerificationScreenState();
}

class _OtpVerificationScreenState extends State<OtpVerificationScreen> {
  final _otpCtrl = TextEditingController();
  final _newPassCtrl = TextEditingController();
  Timer? _timer;
  int _secondsLeft = 60;
  bool _loading = false;
  String? _error;
  String? _info;

  @override
  void initState() {
    super.initState();
    _startCooldown();
  }

  void _startCooldown() {
    _timer?.cancel();
    setState(() => _secondsLeft = 60);
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) {
        t.cancel();
        return;
      }
      if (_secondsLeft <= 1) {
        t.cancel();
        setState(() => _secondsLeft = 0);
      } else {
        setState(() => _secondsLeft--);
      }
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _otpCtrl.dispose();
    _newPassCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final otp = _otpCtrl.text.trim();
    if (otp.length != 6) {
      setState(() => _error = 'Enter the 6-digit code sent to your email.');
      return;
    }
    if (widget.purpose == 'reset_password' && _newPassCtrl.text.length < 8) {
      setState(() => _error = 'New password must be at least 8 characters.');
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
      _info = null;
    });
    try {
      if (widget.purpose == 'reset_password') {
        await ApiClient.resetPassword(
          email: widget.email,
          otp: otp,
          newPassword: _newPassCtrl.text,
        );
      } else {
        await ApiClient.verifyOtp(
          email: widget.email,
          otp: otp,
          purpose: widget.purpose,
        );
      }
      if (!mounted) return;
      widget.onVerified();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = ApiClient.extractError(e);
      });
    }
  }

  Future<void> _resend() async {
    setState(() {
      _error = null;
      _info = null;
    });
    try {
      await ApiClient.resendOtp(email: widget.email, purpose: widget.purpose);
      if (!mounted) return;
      setState(() => _info = 'A new 6-digit verification code has been sent.');
      _startCooldown();
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = ApiClient.extractError(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final isTamil = AppStringsScope.of(context).strings.isTamil;
    final isReset = widget.purpose == 'reset_password';

    return Scaffold(
      appBar: AppBar(
        title: Text(
          isReset
              ? (isTamil ? 'கடவுச்சொல் மீட்டமைப்பு' : 'Reset Password')
              : (isTamil ? 'மின்னஞ்சல் OTP சரிபார்ப்பு' : 'Verify Email OTP'),
        ),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(24),
          children: [
            const Icon(Icons.mark_email_read_outlined, size: 52, color: AppColors.primaryBlue),
            const SizedBox(height: 16),
            Text(
              isTamil
                  ? '${widget.email} என்ற மின்னஞ்சலுக்கு அனுப்பப்பட்ட 6 இலக்க குறியீட்டை உள்ளிடவும்.'
                  : 'Enter the 6-digit verification code sent to ${widget.email}.',
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 14, color: AppColors.secondaryText),
            ),
            const SizedBox(height: 24),
            if (_error != null)
              Container(
                margin: const EdgeInsets.only(bottom: 14),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppColors.danger.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(_error!, style: const TextStyle(color: AppColors.danger, fontSize: 13)),
              ),
            if (_info != null)
              Container(
                margin: const EdgeInsets.only(bottom: 14),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppColors.success.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(_info!, style: const TextStyle(color: AppColors.success, fontSize: 13)),
              ),
            TextField(
              controller: _otpCtrl,
              keyboardType: TextInputType.number,
              maxLength: 6,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 26, letterSpacing: 10, fontWeight: FontWeight.w800),
              decoration: const InputDecoration(
                labelText: '6-Digit OTP',
                counterText: '',
              ),
            ),
            if (isReset) ...[
              const SizedBox(height: 16),
              TextField(
                controller: _newPassCtrl,
                obscureText: true,
                decoration: InputDecoration(
                  labelText: isTamil ? 'புதிய கடவுச்சொல் (8+ எழுத்துகள்)' : 'New Password (min 8 chars)',
                  prefixIcon: const Icon(Icons.lock_reset_rounded),
                ),
              ),
            ],
            const SizedBox(height: 22),
            ElevatedButton(
              onPressed: _loading ? null : _submit,
              child: _loading
                  ? const SizedBox(
                      height: 20,
                      width: 20,
                      child: CircularProgressIndicator(strokeWidth: 2.2),
                    )
                  : Text(isReset ? 'Reset Password' : 'Verify OTP'),
            ),
            const SizedBox(height: 14),
            TextButton(
              onPressed: (_secondsLeft > 0 || _loading) ? null : _resend,
              child: Text(
                _secondsLeft > 0
                    ? 'Resend OTP in ${_secondsLeft}s'
                    : (isTamil ? 'OTP மீண்டும் அனுப்பு' : 'Resend OTP'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
