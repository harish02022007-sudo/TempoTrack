import 'dart:async';
import 'dart:math' as math;
import 'package:material_ui/material_ui.dart';
import '../../core/database/app_store.dart';
import '../../core/localization/app_strings.dart';
import '../../core/models/business_models.dart';
import '../../core/services/api_client.dart';
import '../../core/services/supabase_service.dart';
import '../../core/theme/app_theme.dart';

class HomeScreen extends StatefulWidget {
  final VoidCallback onAddTrip;
  const HomeScreen({super.key, required this.onAddTrip});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  Timer? _reminderTimer;
  final Set<String> _notifiedTripIds = {};
  AppStore? _store;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _store = AppStringsScope.of(context).store;
    _reminderTimer ??= Timer.periodic(
      const Duration(seconds: 30),
      (_) => _checkUpcomingReminders(),
    );
    WidgetsBinding.instance.addPostFrameCallback((_) => _checkUpcomingReminders());
  }

  @override
  void dispose() {
    _reminderTimer?.cancel();
    super.dispose();
  }

  List<TripRecord> _duePlannedTrips(AppStore store) {
    final now = DateTime.now();
    return store.trips.where((t) {
      if (t.status != TripStatus.planned || t.plannedAt == null) return false;
      final diffMinutes = t.plannedAt!.difference(now).inMinutes;
      // Show reminder from 60 minutes before up to 30 minutes after planned time.
      return diffMinutes <= 60 && diffMinutes >= -30;
    }).toList()
      ..sort((a, b) => a.plannedAt!.compareTo(b.plannedAt!));
  }

  void _checkUpcomingReminders() {
    if (!mounted || _store == null) return;
    final due = _duePlannedTrips(_store!);
    for (final trip in due) {
      if (_notifiedTripIds.contains(trip.id)) continue;
      _notifiedTripIds.add(trip.id);
      final diffMin = trip.plannedAt!.difference(DateTime.now()).inMinutes;
      final whenText = diffMin > 0
          ? 'in $diffMin min'
          : (diffMin == 0 ? 'now' : '${-diffMin} min ago');
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          duration: const Duration(seconds: 7),
          backgroundColor: AppColors.warning,
          content: Text(
            'Upcoming Trip Reminder: ${trip.tripCode} (${trip.pickupCompanyName} → ${trip.destinationCompanyName}) starts $whenText!',
            style: const TextStyle(color: Colors.black87, fontWeight: FontWeight.w700),
          ),
          action: SnackBarAction(
            label: 'Start',
            textColor: AppColors.deepNavy,
            onPressed: () => _store!.updateTripStatus(trip.id, TripStatus.inProgress),
          ),
        ),
      );
    }
    if (due.isNotEmpty) {
      setState(() {});
    }
  }

  String _formatDateTime(DateTime d) {
    final hour12 = d.hour % 12 == 0 ? 12 : d.hour % 12;
    final min = d.minute.toString().padLeft(2, '0');
    final suffix = d.hour < 12 ? 'AM' : 'PM';
    return '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')} • $hour12:$min $suffix';
  }

  @override
  Widget build(BuildContext context) {
    final scope = AppStringsScope.of(context);
    final s = scope.strings;
    final store = scope.store;

    return AnimatedBuilder(
      animation: store,
      builder: (context, _) {
        final todayTrips = store.todayTrips;
        final pendingSync = store.pendingSyncCount;
        final dueReminders = _duePlannedTrips(store);

        return Scaffold(
          appBar: AppBar(
            title: Text(s.appName, style: const TextStyle(fontWeight: FontWeight.w800)),
            actions: [
              Padding(
                padding: const EdgeInsets.only(right: 12),
                child: ActionChip(
                  onPressed: () => store.toggleOnlineStatus(),
                  avatar: Icon(
                    store.isOnline ? Icons.cloud_done_rounded : Icons.cloud_off_rounded,
                    size: 16,
                    color: store.isOnline ? AppColors.tealAccent : AppColors.warning,
                  ),
                  label: Text(
                    store.isOnline
                        ? (pendingSync > 0
                            ? (s.isTamil ? '$pendingSync நிலுவை' : '$pendingSync pending')
                            : (s.isTamil ? 'ஆன்லைன்' : 'Online'))
                        : (s.isTamil ? 'ஆஃப்லைன்' : 'Offline'),
                    style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700),
                  ),
                  visualDensity: VisualDensity.compact,
                ),
              ),
            ],
          ),
          body: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              // Animated Personalized Greeting
              _AnimatedDriverGreeting(isTamil: s.isTamil),
              const SizedBox(height: 14),

              // 1-Hour Planned Trip Reminder Banner(s)
              ...dueReminders.map((trip) {
                final diffMin = trip.plannedAt!.difference(DateTime.now()).inMinutes;
                final timing = diffMin > 0
                    ? (s.isTamil ? '$diffMin நிமிடங்களில்' : 'In $diffMin min')
                    : (diffMin == 0
                        ? (s.isTamil ? 'இப்போது' : 'Starting now')
                        : (s.isTamil ? '${-diffMin} நிமிடம் தாமதம்' : '${-diffMin} min ago'));
                return Container(
                  margin: const EdgeInsets.only(bottom: 12),
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: AppColors.warning.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: AppColors.warning.withValues(alpha: 0.6)),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(Icons.notifications_active_rounded, color: AppColors.warning, size: 24),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '${s.isTamil ? 'திட்டமிட்ட பயண நினைவூட்டல்' : 'Planned Trip Reminder'} • $timing',
                              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              '${trip.tripCode}: ${trip.pickupCompanyName} → ${trip.destinationCompanyName}',
                              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                            ),
                            Text(
                              _formatDateTime(trip.plannedAt!),
                              style: const TextStyle(fontSize: 11, color: AppColors.secondaryText),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      FilledButton(
                        onPressed: () => store.updateTripStatus(trip.id, TripStatus.inProgress),
                        style: FilledButton.styleFrom(
                          backgroundColor: AppColors.primaryBlue,
                          visualDensity: VisualDensity.compact,
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                        ),
                        child: Text(
                          s.isTamil ? 'தொடங்கு' : 'Mark Started',
                          style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700),
                        ),
                      ),
                    ],
                  ),
                );
              }),

              // Hero revenue card (live from AppStore)
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [AppColors.deepNavy, AppColors.primaryBlue],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      s.todayRevenue,
                      style: const TextStyle(color: Colors.white70, fontSize: 13, fontWeight: FontWeight.w500),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      '₹${store.todayRevenue.toStringAsFixed(0)}',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 34,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.5,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          '${s.isTamil ? 'இன்று வசூல்' : 'Collected'}: ₹${store.todayCollected.toStringAsFixed(0)}',
                          style: const TextStyle(color: AppColors.cyanAccent, fontSize: 12, fontWeight: FontWeight.w600),
                        ),
                        if (pendingSync > 0)
                          Text(
                            s.isTamil ? '$pendingSync ஒத்திசைக்க' : '$pendingSync to sync',
                            style: const TextStyle(color: Colors.amberAccent, fontSize: 12, fontWeight: FontWeight.w600),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(
                      child: _MiniStatCard(
                        label: s.todayTrips,
                        value: '${todayTrips.length}',
                        icon: Icons.local_shipping_rounded,
                        color: AppColors.primaryBlue,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _MiniStatCard(
                        label: s.todayKm,
                        value: '${store.todayDistanceKm.toStringAsFixed(0)} ${s.isTamil ? 'கி.மீ' : 'km'}',
                        icon: Icons.route_rounded,
                        color: AppColors.cyanAccent,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),

              IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(
                      child: _MiniStatCard(
                        label: s.pendingBalance,
                        value: '₹${store.totalOutstandingBalance.toStringAsFixed(0)}',
                        icon: Icons.account_balance_wallet_rounded,
                        color: AppColors.danger,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Material(
                        color: AppColors.tealAccent.withValues(alpha: 0.14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(18),
                          side: BorderSide(color: AppColors.tealAccent.withValues(alpha: 0.45)),
                        ),
                        child: InkWell(
                          onTap: widget.onAddTrip,
                          borderRadius: BorderRadius.circular(18),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                const Icon(Icons.add_circle_rounded, color: AppColors.tealAccent, size: 24),
                                const SizedBox(height: 6),
                                Text(s.navAddTrip, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15.5)),
                                const SizedBox(height: 2),
                                Text(
                                  s.isTamil ? 'புதிய பதிவு' : 'Quick entry',
                                  style: const TextStyle(fontSize: 12, color: AppColors.secondaryText),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),

              Text(s.recentTrips, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
              const SizedBox(height: 10),
              ...store.trips.take(4).map(
                    (trip) => Card(
                      margin: const EdgeInsets.only(bottom: 10),
                      child: ListTile(
                        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                        title: Text(
                          '${trip.pickupCompanyName} → ${trip.destinationCompanyName}',
                          style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        subtitle: Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: Text(
                            trip.status == TripStatus.planned && trip.plannedAt != null
                                ? '${trip.tripCode} • ⏰ ${_formatDateTime(trip.plannedAt!)}'
                                : '${trip.tripDate.day.toString().padLeft(2, '0')}/${trip.tripDate.month.toString().padLeft(2, '0')}/${trip.tripDate.year} • ${trip.tripCode} • ${trip.items.map((i) => i.itemName).join(', ')}',
                            style: const TextStyle(fontSize: 12),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        trailing: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Text('₹${trip.totalRevenue.toStringAsFixed(0)}',
                                style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                            const SizedBox(height: 2),
                            Text(
                              trip.syncStatus == SyncStatus.synced
                                  ? (s.isTamil ? 'ஒத்திசைந்தது' : 'Synced')
                                  : (s.isTamil ? 'நிலுவையில்' : 'Pending Sync'),
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: trip.syncStatus == SyncStatus.synced
                                    ? AppColors.success
                                    : AppColors.warning,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
            ],
          ),
        );
      },
    );
  }
}

class _MiniStatCard extends StatelessWidget {
  final String label;
  final String value;
  final IconData icon;
  final Color color;

  const _MiniStatCard({
    required this.label,
    required this.value,
    required this.icon,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, color: color, size: 22),
            const SizedBox(height: 6),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(value, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
            ),
            const SizedBox(height: 2),
            Flexible(
              child: Text(
                label,
                style: const TextStyle(fontSize: 12, color: AppColors.secondaryText),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _AnimatedDriverGreeting extends StatefulWidget {
  final bool isTamil;
  const _AnimatedDriverGreeting({required this.isTamil});

  @override
  State<_AnimatedDriverGreeting> createState() => _AnimatedDriverGreetingState();
}

class _AnimatedDriverGreetingState extends State<_AnimatedDriverGreeting>
    with TickerProviderStateMixin {
  late final AnimationController _entryCtrl;
  late final AnimationController _waveCtrl;
  late final AnimationController _shimmerCtrl;
  late final Animation<double> _fade;
  late final Animation<Offset> _slide;

  @override
  void initState() {
    super.initState();
    _entryCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 700),
    )..forward();
    _fade = CurvedAnimation(parent: _entryCtrl, curve: Curves.easeOut);
    _slide = Tween<Offset>(
      begin: const Offset(0, 0.25),
      end: Offset.zero,
    ).animate(CurvedAnimation(parent: _entryCtrl, curve: Curves.easeOutCubic));

    _waveCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    )..repeat();

    _shimmerCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2800),
    )..repeat();
  }

  @override
  void dispose() {
    _entryCtrl.dispose();
    _waveCtrl.dispose();
    _shimmerCtrl.dispose();
    super.dispose();
  }

  String _resolveFirstName() {
    String raw = '';
    final store = AppStringsScope.of(context).store;
    final apiUser = ApiClient.currentUser;
    if (apiUser != null && (apiUser['full_name']?.toString().trim().isNotEmpty ?? false)) {
      raw = apiUser['full_name'].toString();
    } else if (store.driverName.trim().isNotEmpty) {
      raw = store.driverName;
    } else if (apiUser != null) {
      raw = (apiUser['email'] ?? '').toString();
    } else {
      final sbUser = SupabaseService.currentUser;
      if (sbUser != null) {
        raw = (sbUser.userMetadata?['full_name'] ?? sbUser.email ?? '').toString();
      }
    }
    raw = raw.trim();
    if (raw.isEmpty) return widget.isTamil ? 'ஓட்டுநர்' : 'Driver';
    if (raw.contains('@')) {
      raw = raw.split('@').first.replaceAll(RegExp(r'[^a-zA-Z]'), ' ').trim();
    }
    final first = raw.split(RegExp(r'\s+')).first;
    if (first.isEmpty) return widget.isTamil ? 'ஓட்டுநர்' : 'Driver';
    return first[0].toUpperCase() + first.substring(1);
  }

  (String, String) _timeGreeting() {
    final h = DateTime.now().hour;
    if (h >= 5 && h < 12) {
      return (widget.isTamil ? 'காலை வணக்கம்' : 'Good Morning', '☀️');
    } else if (h >= 12 && h < 17) {
      return (widget.isTamil ? 'மதிய வணக்கம்' : 'Good Afternoon', '🌤️');
    } else if (h >= 17 && h < 21) {
      return (widget.isTamil ? 'மாலை வணக்கம்' : 'Good Evening', '🌇');
    }
    return (widget.isTamil ? 'மீண்டும் வருக' : 'Welcome back', '🌙');
  }

  @override
  Widget build(BuildContext context) {
    final store = AppStringsScope.of(context).store;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return AnimatedBuilder(
      animation: store,
      builder: (context, _) {
        final firstName = _resolveFirstName();
        final (timeText, timeEmoji) = _timeGreeting();
        return FadeTransition(
          opacity: _fade,
          child: SlideTransition(
            position: _slide,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: AnimatedBuilder(
                        animation: _shimmerCtrl,
                        builder: (context, child) {
                          final shift = _shimmerCtrl.value * 2.0 - 0.5;
                          return ShaderMask(
                            blendMode: BlendMode.srcIn,
                            shaderCallback: (bounds) => LinearGradient(
                              colors: isDark
                                  ? const [
                                      Colors.white,
                                      AppColors.cyanAccent,
                                      Colors.white,
                                    ]
                                  : const [
                                      AppColors.deepNavy,
                                      AppColors.primaryBlue,
                                      AppColors.cyanAccent,
                                      AppColors.deepNavy,
                                    ],
                              stops: isDark
                                  ? const [0.0, 0.5, 1.0]
                                  : const [0.0, 0.45, 0.65, 1.0],
                              begin: Alignment(shift - 0.6, 0),
                              end: Alignment(shift + 0.6, 0),
                            ).createShader(bounds),
                            child: child,
                          );
                        },
                        child: Text(
                          widget.isTamil ? 'வணக்கம், $firstName!' : 'Hi, $firstName!',
                          style: const TextStyle(
                            fontSize: 25,
                            fontWeight: FontWeight.w900,
                            letterSpacing: -0.3,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    AnimatedBuilder(
                      animation: _waveCtrl,
                      builder: (context, child) {
                        final angle = math.sin(_waveCtrl.value * math.pi * 2) * 0.28;
                        return Transform.rotate(
                          angle: angle,
                          alignment: Alignment.bottomCenter,
                          child: child,
                        );
                      },
                      child: const Text('👋', style: TextStyle(fontSize: 24)),
                    ),
                  ],
                ),
                const SizedBox(height: 3),
                Text(
                  '$timeText $timeEmoji  •  ${widget.isTamil ? 'பாதுகாப்பான பயணம் அமையட்டும் 🚚' : 'Have a safe drive today 🚚'}',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                    color: isDark ? Colors.white70 : AppColors.secondaryText,
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
