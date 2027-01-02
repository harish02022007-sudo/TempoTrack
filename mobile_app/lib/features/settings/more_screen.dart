import 'package:material_ui/material_ui.dart';
import '../../core/localization/app_strings.dart';
import '../../core/services/api_client.dart';
import '../../core/theme/app_theme.dart';
import '../analytics/analytics_screen.dart';
import '../companies/companies_screen.dart';
import '../feedback/feedback_screen.dart';
import '../payments/payments_screen.dart';
import '../reports/reports_screen.dart';
import '../tutorial/tamil_video_guide_screen.dart';
import '../tutorial/tutorial_screen.dart';
import 'profile_screen.dart';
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
              child: ListTile(
                leading: CircleAvatar(
                  backgroundColor: AppColors.primaryBlue.withValues(alpha: 0.15),
                  child: const Icon(Icons.person_rounded, color: AppColors.primaryBlue),
                ),
                title: Text(
                  ApiClient.currentUser?['full_name']?.toString().trim().isNotEmpty == true
                      ? ApiClient.currentUser!['full_name'].toString().trim()
                      : (s.isTamil ? 'ஓட்டுநர் சுயவிவரம்' : 'Driver Profile'),
                  style: const TextStyle(fontWeight: FontWeight.w800),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                subtitle: Text(
                  store.vehicleNumber.isNotEmpty
                      ? '${store.vehicleNumber} • ${s.isTamil ? 'சுயவிவரம் & புள்ளிவிவரங்கள்' : 'Profile & career stats'}'
                      : (s.isTamil ? 'சுயவிவரம், வாகன எண் & புள்ளிவிவரங்கள்' : 'View profile, vehicle no. & stats'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => DriverProfileScreen(onLogout: onLogout),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 8),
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
                    subtitle: Text(
                      s.isTamil
                          ? '${store.companies.length} நிறுவனங்கள்'
                          : '${store.companies.length} companies',
                    ),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(builder: (_) => const CompaniesScreen()),
                    ),
                  ),
                  const Divider(height: 1),
                  ListTile(
                    leading: const Icon(Icons.payments_rounded, color: AppColors.tealAccent),
                    title: Text(s.payments, style: const TextStyle(fontWeight: FontWeight.w600)),
                    subtitle: Text(
                      s.isTamil
                          ? '${store.payments.length} பதிவு செய்யப்பட்டது'
                          : '${store.payments.length} recorded',
                    ),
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
                    leading: const Icon(Icons.rate_review_rounded, color: Colors.amber),
                    title: Text(
                      s.isTamil ? 'கருத்து & மதிப்பாய்வு' : 'Feedback & Reviews',
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                    subtitle: Text(
                      s.isTamil ? 'நிர்வாகிக்கு மதிப்பீடு மற்றும் கருத்து அனுப்பவும்' : 'Send ratings & feedback to Admin',
                    ),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(builder: (_) => const FeedbackScreen()),
                    ),
                  ),
                  const Divider(height: 1),
                  ListTile(
                    leading: const Icon(Icons.ondemand_video_rounded, color: AppColors.danger),
                    title: Text(
                      s.isTamil ? 'தமிழ் வீடியோ வழிகாட்டி' : 'Watch Tamil Video Guide',
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    subtitle: Text(
                      s.isTamil
                          ? 'முழு ஆப் விளக்கம் (ஆஃப்லைன் தமிழ் ஆடியோ வீடியோ)'
                          : 'Offline full app tutorial video (Tamil audio)',
                    ),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const TamilVideoGuideScreen(),
                      ),
                    ),
                  ),
                  const Divider(height: 1),
                  ListTile(
                    leading: const Icon(Icons.play_circle_fill_rounded, color: AppColors.primaryBlue),
                    title: Text(
                      s.isTamil ? 'பயன்பாட்டு வழிகாட்டி' : 'App Guide & Tutorial',
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    subtitle: Text(
                      s.isTamil
                          ? 'ஆப் பயன்படுத்தும் முழு விளக்கம் (தமிழ் / English)'
                          : 'Complete step-by-step driver guide (14 chapters)',
                    ),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (ctx) => TutorialScreen(
                          onComplete: () => Navigator.of(ctx).pop(),
                        ),
                      ),
                    ),
                  ),
                  const Divider(height: 1),
                  ListTile(
                    leading: Icon(
                      Icons.sync_rounded,
                      color: store.pendingSyncCount > 0 ? AppColors.warning : AppColors.success,
                    ),
                    title: Text(s.syncCenter, style: const TextStyle(fontWeight: FontWeight.w600)),
                    subtitle: Text(
                      s.isTamil
                          ? '${store.pendingSyncCount} பதிவு ஒத்திசைக்க காத்திருக்கிறது'
                          : '${store.pendingSyncCount} pending in Outbox',
                    ),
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
              onPressed: () async {
                if (store.pendingSyncCount == 0) {
                  onLogout();
                  return;
                }
                final action = await showDialog<String>(
                  context: context,
                  builder: (ctx) => AlertDialog(
                    title: Text(
                      s.isTamil ? 'ஒத்திசைக்கப்படாத தரவுகள் உள்ளன!' : 'Unsynced Records Waiting!',
                    ),
                    content: Text(
                      s.isTamil
                          ? '${store.pendingSyncCount} பதிவு(கள்) இன்னும் PostgreSQL-க்கு ஒத்திசைக்கப்படவில்லை. முதலில் ஒத்திசைக்க விரும்புகிறீர்களா?'
                          : 'You have ${store.pendingSyncCount} record(s) still waiting in the Outbox queue. Sync them before signing out so they are backed up in PostgreSQL.',
                    ),
                    actions: [
                      TextButton(
                        onPressed: () => Navigator.of(ctx).pop('cancel'),
                        child: Text(s.isTamil ? 'ரத்து' : 'Cancel'),
                      ),
                      TextButton(
                        onPressed: () => Navigator.of(ctx).pop('sync'),
                        child: Text(s.isTamil ? 'இப்போது ஒத்திசை' : 'Sync Now'),
                      ),
                      FilledButton(
                        onPressed: () => Navigator.of(ctx).pop('logout'),
                        style: FilledButton.styleFrom(backgroundColor: AppColors.danger),
                        child: Text(s.isTamil ? 'வெளியேறு' : 'Sign Out Anyway'),
                      ),
                    ],
                  ),
                );
                if (action == 'sync') {
                  await store.syncNow();
                } else if (action == 'logout') {
                  onLogout();
                }
              },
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
