import 'package:material_ui/material_ui.dart';
import '../../core/localization/app_strings.dart';
import '../../core/theme/app_theme.dart';
import '../analytics/analytics_screen.dart';
import '../companies/companies_screen.dart';
import '../payments/payments_screen.dart';
import '../reports/reports_screen.dart';
import 'sync_center_screen.dart';

class MoreScreen extends StatelessWidget {
  final VoidCallback onLogout;
  const MoreScreen({super.key, required this.onLogout});

  @override
  Widget build(BuildContext context) {
    final scope = AppStringsScope.of(context);
    final s = scope.strings;
    final store = scope.store;

    return AnimatedBuilder(
      animation: store,
      builder: (context, _) => Scaffold(
        appBar: AppBar(title: Text(s.navMore)),
        body: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Card(
              child: SwitchListTile(
                secondary: const Icon(Icons.language_rounded, color: AppColors.cyanAccent),
                title: Text(s.language, style: const TextStyle(fontWeight: FontWeight.w600)),
                subtitle: Text(s.isTamil ? 'தமிழ்' : 'English'),
                value: s.isTamil,
                onChanged: (_) => scope.onToggleLanguage(),
              ),
            ),
            const SizedBox(height: 8),
            Card(
              child: SwitchListTile(
                secondary: const Icon(Icons.dark_mode_rounded, color: AppColors.primaryBlue),
                title: Text(s.darkMode, style: const TextStyle(fontWeight: FontWeight.w600)),
                value: scope.isDarkMode,
                onChanged: (_) => scope.onToggleTheme(),
              ),
            ),
            const SizedBox(height: 14),
            Card(
              child: Column(
                children: [
                  ListTile(
                    leading: const Icon(Icons.insights_rounded, color: Color(0xFF7C3AED)),
                    title: Text(s.analytics, style: const TextStyle(fontWeight: FontWeight.w700)),
                    subtitle: Text(
                      s.isTamil ? 'மாத ஒப்பீடு, நிறுவனம் & லாபப் பகுப்பாய்வு' : 'Advanced Analytics & comparisons',
                    ),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(builder: (_) => const AnalyticsScreen()),
                    ),
                  ),
                  const Divider(height: 1),
                  ListTile(
                    leading: const Icon(Icons.business_rounded, color: AppColors.cyanAccent),
                    title: Text(s.companies, style: const TextStyle(fontWeight: FontWeight.w600)),
                    subtitle: Text('${store.companies.length} companies'),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(builder: (_) => const CompaniesScreen()),
                    ),
                  ),
                  const Divider(height: 1),
                  ListTile(
                    leading: const Icon(Icons.payments_rounded, color: AppColors.tealAccent),
                    title: Text(s.payments, style: const TextStyle(fontWeight: FontWeight.w600)),
                    subtitle: Text('${store.payments.length} recorded'),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(builder: (_) => const PaymentsScreen()),
                    ),
                  ),
                  const Divider(height: 1),
                  ListTile(
                    leading: const Icon(Icons.bar_chart_rounded, color: AppColors.primaryBlue),
                    title: Text(s.reports, style: const TextStyle(fontWeight: FontWeight.w600)),
                    subtitle: Text(s.isTamil ? 'மாதாந்திர நிதி அறிக்கை' : 'Monthly P&L snapshot'),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(builder: (_) => const ReportsScreen()),
                    ),
                  ),
                  const Divider(height: 1),
                  ListTile(
                    leading: Icon(
                      Icons.sync_rounded,
                      color: store.pendingSyncCount > 0 ? AppColors.warning : AppColors.success,
                    ),
                    title: Text(s.syncCenter, style: const TextStyle(fontWeight: FontWeight.w600)),
                    subtitle: Text('${store.pendingSyncCount} pending in Outbox'),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(builder: (_) => const SyncCenterScreen()),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),
            OutlinedButton.icon(
              onPressed: onLogout,
              style: OutlinedButton.styleFrom(
                minimumSize: const Size.fromHeight(48),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              ),
              icon: const Icon(Icons.logout_rounded),
              label: Text(s.isTamil ? 'வெளியேறு' : 'Sign Out'),
            ),
          ],
        ),
      ),
    );
  }
}
