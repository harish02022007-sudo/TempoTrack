import 'package:material_ui/material_ui.dart';
import '../../core/localization/app_strings.dart';
import '../../core/theme/app_theme.dart';

class WelcomeScreen extends StatelessWidget {
  final VoidCallback onContinue;
  const WelcomeScreen({super.key, required this.onContinue});

  @override
  Widget build(BuildContext context) {
    final scope = AppStringsScope.of(context);
    final s = scope.strings;

    return Scaffold(
      backgroundColor: AppColors.deepNavy,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Align(
                alignment: Alignment.topRight,
                child: OutlinedButton.icon(
                  onPressed: scope.onToggleLanguage,
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Colors.white,
                    side: const BorderSide(color: Colors.white24),
                  ),
                  icon: const Icon(Icons.language, size: 18),
                  label: Text(s.isTamil ? 'English' : 'தமிழ்'),
                ),
              ),
              const Spacer(),
              Container(
                width: 76,
                height: 76,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [AppColors.primaryBlue, AppColors.cyanAccent],
                  ),
                  borderRadius: BorderRadius.circular(22),
                ),
                child: const Icon(Icons.local_shipping_rounded, color: Colors.white, size: 40),
              ),
              const SizedBox(height: 24),
              Text(
                s.appName,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 34,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 10),
              Text(
                s.tagline,
                style: const TextStyle(color: Colors.white70, fontSize: 16),
              ),
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(
                  color: AppColors.cyanAccent.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppColors.cyanAccent.withValues(alpha: 0.3)),
                ),
                child: Text(
                  s.offlineReady,
                  style: const TextStyle(color: AppColors.cyanAccent, fontWeight: FontWeight.w600, fontSize: 13),
                ),
              ),
              const Spacer(),
              ElevatedButton.icon(
                onPressed: onContinue,
                icon: const Icon(Icons.arrow_forward_rounded),
                label: Text(s.getStarted),
              ),
              const SizedBox(height: 12),
            ],
          ),
        ),
      ),
    );
  }
}
