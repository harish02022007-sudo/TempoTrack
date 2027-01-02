import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../core/database/app_store.dart';
import '../../core/localization/app_strings.dart';
import '../../core/models/business_models.dart';
import '../../core/services/api_client.dart';
import '../../core/services/app_update_service.dart';
import '../../core/theme/app_theme.dart';
import 'sync_center_screen.dart';

class DriverProfileScreen extends StatefulWidget {
  final VoidCallback onLogout;
  const DriverProfileScreen({super.key, required this.onLogout});

  @override
  State<DriverProfileScreen> createState() => _DriverProfileScreenState();
}

class _DriverProfileScreenState extends State<DriverProfileScreen> {
  String _fullName = '';
  String _email = '';
  String _phone = '';
  bool _checkingUpdate = false;

  @override
  void initState() {
    super.initState();
    _loadProfileInfo();
  }

  Future<void> _loadProfileInfo() async {
    final prefs = await SharedPreferences.getInstance();
    final user = ApiClient.currentUser;
    final activeEmail = (user?['email']?.toString() ??
            prefs.getString('tempotrack_active_account') ??
            '')
        .trim();
    final cachedName = activeEmail.isNotEmpty
        ? (prefs.getString('tempotrack_profile_name_${activeEmail.toLowerCase()}') ?? '')
        : '';
    final cachedPhone = activeEmail.isNotEmpty
        ? (prefs.getString('tempotrack_profile_phone_${activeEmail.toLowerCase()}') ?? '')
        : '';
    if (!mounted) return;
    setState(() {
      _email = activeEmail;
      _fullName = (user?['full_name']?.toString() ?? '').trim().isNotEmpty
          ? user!['full_name'].toString().trim()
          : (cachedName.isNotEmpty ? cachedName : (activeEmail.isNotEmpty ? activeEmail.split('@').first : 'Driver'));
      _phone = (user?['phone']?.toString() ?? '').trim().isNotEmpty
          ? user!['phone'].toString().trim()
          : cachedPhone;
    });
  }

  String _initials(String name) {
    final parts = name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
    if (parts.isEmpty) return 'D';
    if (parts.length == 1) return parts.first.substring(0, 1).toUpperCase();
    return '${parts.first[0]}${parts.last[0]}'.toUpperCase();
  }

  Future<void> _openEditSheet(AppStore store, bool isTamil) async {
    final nameCtrl = TextEditingController(text: _fullName);
    final phoneCtrl = TextEditingController(text: _phone);
    final vehCtrl = TextEditingController(text: store.vehicleNumber);
    bool saving = false;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) => Padding(
          padding: EdgeInsets.fromLTRB(20, 4, 20, MediaQuery.viewInsetsOf(ctx).bottom + 20),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  isTamil ? 'சுயவிவரத்தைத் திருத்து' : 'Edit Profile',
                  style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: nameCtrl,
                  textCapitalization: TextCapitalization.words,
                  decoration: InputDecoration(
                    labelText: isTamil ? 'முழுப் பெயர்' : 'Full Name',
                    prefixIcon: const Icon(Icons.person_outline_rounded),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: phoneCtrl,
                  keyboardType: TextInputType.phone,
                  decoration: InputDecoration(
                    labelText: isTamil ? 'தொலைபேசி எண்' : 'Phone Number',
                    prefixIcon: const Icon(Icons.phone_outlined),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: vehCtrl,
                  textCapitalization: TextCapitalization.characters,
                  decoration: InputDecoration(
                    labelText: isTamil ? 'வாகன எண்' : 'Vehicle Number',
                    hintText: 'TN 37 AB 1234',
                    prefixIcon: const Icon(Icons.local_shipping_outlined),
                    helperText: isTamil
                        ? 'அனைத்து பில்களிலும் தானாக நிரப்பப்படும்'
                        : 'Auto-fills in all Company & Daily bills',
                  ),
                ),
                const SizedBox(height: 18),
                ElevatedButton.icon(
                  onPressed: saving
                      ? null
                      : () async {
                          final name = nameCtrl.text.trim();
                          final phone = phoneCtrl.text.trim();
                          final veh = vehCtrl.text.trim().toUpperCase().replaceAll(RegExp(r'\s+'), ' ');
                          if (name.length < 2) return;
                          if (veh.isNotEmpty && veh.length < 4) return;
                          setSheetState(() => saving = true);

                          final prefs = await SharedPreferences.getInstance();
                          final keyEmail = _email.toLowerCase();
                          if (keyEmail.isNotEmpty) {
                            await prefs.setString('tempotrack_profile_name_$keyEmail', name);
                            await prefs.setString('tempotrack_profile_phone_$keyEmail', phone);
                            if (veh.isNotEmpty) {
                              await prefs.setString('tempotrack_vehicle_no_$keyEmail', veh);
                            }
                          }
                          if (veh.isNotEmpty) {
                            store.setVehicleNumber(veh);
                          }
                          store.setDriverName(name);
                          if (ApiClient.isConfigured && ApiClient.isAuthenticated) {
                            try {
                              await ApiClient.updateDriverProfile(
                                fullName: name,
                                phone: phone,
                                vehicleNumber: veh.isEmpty ? null : veh,
                                preferredLanguage: isTamil ? 'ta' : 'en',
                              );
                            } catch (_) {
                              // Keep local profile edits safe while offline.
                            }
                          }
                          if (!mounted) return;
                          setState(() {
                            _fullName = name;
                            _phone = phone;
                          });
                          if (!ctx.mounted) return;
                          Navigator.of(ctx).pop();
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              backgroundColor: AppColors.success,
                              content: Text(
                                isTamil
                                    ? 'சுயவிவரம் வெற்றிகரமாக புதுப்பிக்கப்பட்டது!'
                                    : 'Profile updated successfully!',
                              ),
                            ),
                          );
                        },
                  icon: saving
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                        )
                      : const Icon(Icons.save_rounded, size: 18),
                  label: Text(isTamil ? 'மாற்றங்களைச் சேமி' : 'Save Changes'),
                ),
              ],
            ),
          ),
        ),
      ),
    );

    nameCtrl.dispose();
    phoneCtrl.dispose();
    vehCtrl.dispose();
  }

  Future<void> _checkUpdates(bool isTamil) async {
    setState(() => _checkingUpdate = true);
    final info = await AppUpdateService.checkForUpdate(forceCheck: true);
    if (!mounted) return;
    setState(() => _checkingUpdate = false);
    if (info == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: AppColors.success,
          content: Text(
            isTamil
                ? 'நீங்கள் புதிய பதிப்பைப் பயன்படுத்துகிறீர்கள் (v${AppUpdateService.currentVersion})'
                : 'You are on the latest version (v${AppUpdateService.currentVersion})',
          ),
        ),
      );
      return;
    }
    await AppUpdateService.maybeShowUpdateDialog(context, isTamil: isTamil);
  }

  @override
  Widget build(BuildContext context) {
    final scope = AppStringsScope.of(context);
    final s = scope.strings;
    final store = scope.store;
    final ta = s.isTamil;

    return AnimatedBuilder(
      animation: store,
      builder: (context, _) {
        final completed = store.trips.where((t) => t.status == TripStatus.completed).toList();
        final totalKm = completed.fold<double>(0, (sum, t) => sum + t.distanceKm);
        final totalRev = completed.fold<double>(0, (sum, t) => sum + t.totalRevenue);
        final totalPaid = store.payments.fold<double>(0, (sum, p) => sum + p.amount);
        final pendingDue = (totalRev - totalPaid).clamp(0.0, double.infinity);

        return Scaffold(
          appBar: AppBar(
            title: Text(ta ? 'ஓட்டுநர் சுயவிவரம்' : 'Driver Profile'),
            actions: [
              IconButton(
                tooltip: ta ? 'திருத்து' : 'Edit Profile',
                onPressed: () => _openEditSheet(store, ta),
                icon: const Icon(Icons.edit_rounded),
              ),
            ],
          ),
          body: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              // Hero Header Card
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [Color(0xFF071A3D), Color(0xFF1D4ED8)],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(22),
                ),
                child: Column(
                  children: [
                    Row(
                      children: [
                        CircleAvatar(
                          radius: 32,
                          backgroundColor: Colors.white.withValues(alpha: 0.2),
                          child: Text(
                            _initials(_fullName),
                            style: const TextStyle(
                              fontSize: 22,
                              fontWeight: FontWeight.w900,
                              color: Colors.white,
                            ),
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                _fullName.isNotEmpty ? _fullName : (ta ? 'ஓட்டுநர்' : 'Driver'),
                                style: const TextStyle(
                                  fontSize: 20,
                                  fontWeight: FontWeight.w800,
                                  color: Colors.white,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              if (_email.isNotEmpty) ...[
                                const SizedBox(height: 2),
                                Text(
                                  _email,
                                  style: const TextStyle(fontSize: 12.5, color: Colors.white70),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ],
                              const SizedBox(height: 6),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                decoration: BoxDecoration(
                                  color: Colors.white.withValues(alpha: 0.18),
                                  borderRadius: BorderRadius.circular(999),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const Icon(Icons.local_shipping_rounded, size: 13, color: Colors.white),
                                    const SizedBox(width: 5),
                                    Text(
                                      store.vehicleNumber.isNotEmpty
                                          ? store.vehicleNumber
                                          : (ta ? 'வாகன எண் சேர்க்கவும்' : 'No Vehicle No.'),
                                      style: const TextStyle(
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w800,
                                        color: Colors.white,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: Colors.white,
                          side: const BorderSide(color: Colors.white54),
                        ),
                        onPressed: () => _openEditSheet(store, ta),
                        icon: const Icon(Icons.edit_rounded, size: 16),
                        label: Text(ta ? 'சுயவிவரம் & வாகன எண் திருத்து' : 'Edit Profile & Vehicle No.'),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              // Career Stats Grid
              Text(
                ta ? 'உங்கள் செயல்பாட்டு சுருக்கம்' : 'Career Summary',
                style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 10),
              GridView.count(
                crossAxisCount: 2,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                crossAxisSpacing: 10,
                mainAxisSpacing: 10,
                childAspectRatio: 1.85,
                children: [
                  _StatBox(
                    icon: Icons.local_shipping_rounded,
                    color: AppColors.primaryBlue,
                    label: ta ? 'முடிந்த பயணங்கள்' : 'Completed Trips',
                    value: '${completed.length}',
                  ),
                  _StatBox(
                    icon: Icons.route_rounded,
                    color: AppColors.cyanAccent,
                    label: ta ? 'மொத்த தூரம்' : 'Total Distance',
                    value: '${totalKm.toStringAsFixed(0)} km',
                  ),
                  _StatBox(
                    icon: Icons.trending_up_rounded,
                    color: AppColors.tealAccent,
                    label: ta ? 'மொத்த வருவாய்' : 'Total Revenue',
                    value: '₹${totalRev.toStringAsFixed(0)}',
                  ),
                  _StatBox(
                    icon: Icons.account_balance_wallet_rounded,
                    color: AppColors.success,
                    label: ta ? 'பெற்ற தொகை' : 'Collected',
                    value: '₹${totalPaid.toStringAsFixed(0)}',
                  ),
                  _StatBox(
                    icon: Icons.pending_actions_rounded,
                    color: pendingDue > 0 ? AppColors.danger : AppColors.success,
                    label: ta ? 'நிலுவைத் தொகை' : 'Pending Due',
                    value: '₹${pendingDue.toStringAsFixed(0)}',
                  ),
                  _StatBox(
                    icon: Icons.business_rounded,
                    color: const Color(0xFF7C3AED),
                    label: ta ? 'நிறுவனங்கள்' : 'Companies',
                    value: '${store.companies.length}',
                  ),
                ],
              ),
              const SizedBox(height: 16),

              // Account Details Card
              Card(
                child: Column(
                  children: [
                    ListTile(
                      leading: const Icon(Icons.phone_outlined, color: AppColors.primaryBlue),
                      title: Text(ta ? 'தொலைபேசி எண்' : 'Phone Number'),
                      subtitle: Text(_phone.isNotEmpty ? _phone : (ta ? 'சேர்க்கப்படவில்லை' : 'Not added yet')),
                    ),
                    const Divider(height: 1),
                    ListTile(
                      leading: const Icon(Icons.verified_user_outlined, color: AppColors.tealAccent),
                      title: Text(ta ? 'மின்னஞ்சல்' : 'Email'),
                      subtitle: Text(_email.isNotEmpty ? _email : '—'),
                    ),
                    const Divider(height: 1),
                    ListTile(
                      leading: const Icon(Icons.local_shipping_outlined, color: AppColors.cyanAccent),
                      title: Text(ta ? 'வாகன எண் (நிலையானது)' : 'Constant Vehicle Number'),
                      subtitle: Text(
                        store.vehicleNumber.isNotEmpty
                            ? store.vehicleNumber
                            : (ta ? 'பில்லில் தானாக நிரப்ப சேர்க்கவும்' : 'Tap edit to set default'),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),

              // Sync & App Version Card
              Card(
                child: Column(
                  children: [
                    ListTile(
                      leading: Icon(
                        store.pendingSyncCount > 0 ? Icons.cloud_upload_rounded : Icons.cloud_done_rounded,
                        color: store.pendingSyncCount > 0 ? AppColors.warning : AppColors.success,
                      ),
                      title: Text(ta ? 'ஒத்திசைவு நிலை' : 'Cloud Sync Status'),
                      subtitle: Text(
                        store.pendingSyncCount > 0
                            ? (ta ? '${store.pendingSyncCount} பதிவு நிலுவையில்' : '${store.pendingSyncCount} pending upload(s)')
                            : (ta ? 'அனைத்து தரவும் பாதுகாப்பாக ஒத்திசைந்தது' : 'All records synced safely'),
                      ),
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(builder: (_) => const SyncCenterScreen()),
                      ),
                    ),
                    const Divider(height: 1),
                    ListTile(
                      leading: const Icon(Icons.system_update_rounded, color: AppColors.primaryBlue),
                      title: Text(ta ? 'புதுப்பிப்புகளைச் சரிபார்' : 'Check for App Updates'),
                      subtitle: Text('TempoTrack v${AppUpdateService.currentVersion}'),
                      trailing: _checkingUpdate
                          ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                          : const Icon(Icons.chevron_right_rounded),
                      onTap: _checkingUpdate ? null : () => _checkUpdates(ta),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              // Sign Out
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.danger,
                    side: const BorderSide(color: AppColors.danger),
                    padding: const EdgeInsets.symmetric(vertical: 14),
                  ),
                  onPressed: () {
                    Navigator.of(context).pop();
                    widget.onLogout();
                  },
                  icon: const Icon(Icons.logout_rounded),
                  label: Text(ta ? 'வெளியேறு' : 'Sign Out', style: const TextStyle(fontWeight: FontWeight.w700)),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _StatBox extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String label;
  final String value;

  const _StatBox({
    required this.icon,
    required this.color,
    required this.label,
    required this.value,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        child: Row(
          children: [
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(icon, color: color, size: 18),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    value,
                    style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w900),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  Text(
                    label,
                    style: const TextStyle(fontSize: 10.5, color: AppColors.secondaryText),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
