import 'package:flutter/material.dart';
import '../../core/localization/app_strings.dart';
import '../../core/theme/app_theme.dart';

class LoginScreen extends StatelessWidget {
  final VoidCallback onLoginSuccess;
  const LoginScreen({super.key, required this.onLoginSuccess});

  @override
  Widget build(BuildContext context) {
    final scope = AppStringsScope.of(context);
    final s = scope.strings;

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
            const SizedBox(height: 16),
            Text(
              s.signIn,
              style: Theme.of(context).textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 8),
            Text(
              s.isTamil
                  ? 'ஓட்டுநர்களுக்கான ஆன்ட்ராய்டு செயலி மட்டும். முதன்மை நிர்வாகிகள் இணையதள டாஷ்போர்டைப் பயன்படுத்தவும்.'
                  : 'Drivers only — use this Android app to record trips, payments, fuel & expenses. Main Admin signs in on the Web Portal.',
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: AppColors.secondaryText),
            ),
            const SizedBox(height: 28),
            TextField(
              keyboardType: TextInputType.emailAddress,
              decoration: InputDecoration(
                labelText: s.isTamil ? 'மின்னஞ்சல் / தொலைபேசி' : 'Email / Phone',
                prefixIcon: const Icon(Icons.person_outline_rounded),
              ),
            ),
            const SizedBox(height: 16),
            TextField(
              obscureText: true,
              decoration: InputDecoration(
                labelText: s.isTamil ? 'கடவுச்சொல்' : 'Password',
                prefixIcon: const Icon(Icons.lock_outline_rounded),
              ),
            ),
            const SizedBox(height: 24),
            ElevatedButton(
              onPressed: onLoginSuccess,
              child: Text(s.signIn),
            ),
          ],
        ),
      ),
    );
  }
}
