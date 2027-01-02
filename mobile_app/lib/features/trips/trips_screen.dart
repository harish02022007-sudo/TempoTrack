import 'package:material_ui/material_ui.dart';
import '../../core/database/app_store.dart';
import '../../core/localization/app_strings.dart';
import '../../core/models/business_models.dart';
import '../../core/theme/app_theme.dart';
import 'add_trip_screen.dart';

class TripsScreen extends StatefulWidget {
  const TripsScreen({super.key});

  @override
  State<TripsScreen> createState() => _TripsScreenState();
}

class _TripsScreenState extends State<TripsScreen> {
  String _query = '';
  TripStatus? _statusFilter;

  String _formatDate(DateTime d) =>
      '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';

  String _formatDateTime(DateTime d) {
    final hour12 = d.hour % 12 == 0 ? 12 : d.hour % 12;
    final min = d.minute.toString().padLeft(2, '0');
    final suffix = d.hour < 12 ? 'AM' : 'PM';
    return '${_formatDate(d)} • $hour12:$min $suffix';
  }

  void _openEditTripSheet(BuildContext context, AppStore store, TripRecord trip, bool isTamil) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => AddTripScreen(editingTrip: trip),
      ),
    );
  }

  void _openTripDetails(BuildContext context, AppStore store, TripRecord initialTrip, bool isTamil) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => AnimatedBuilder(
        animation: store,
        builder: (context, _) {
          final trip = store.trips.where((t) => t.id == initialTrip.id).firstOrNull ?? initialTrip;
          final paid = store.paidForTrip(trip.id);
          final balance = store.balanceForTrip(trip);
          final tripPayments = store.payments.where((p) => p.tripId == trip.id).toList();

          return SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(trip.tripCode, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
                        Chip(
                          label: Text(
                            trip.syncStatus == SyncStatus.synced
                                ? (isTamil ? 'ஒத்திசைந்தது' : 'Synced')
                                : (isTamil ? 'நிலுவையில்' : 'Pending Sync'),
                            style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700),
                          ),
                          visualDensity: VisualDensity.compact,
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        const Icon(Icons.calendar_today_rounded, size: 13, color: AppColors.secondaryText),
                        const SizedBox(width: 5),
                        Text(
                          trip.plannedAt != null
                              ? '${isTamil ? 'தேதி' : 'Date'}: ${_formatDateTime(trip.plannedAt!)}'
                              : '${isTamil ? 'தேதி' : 'Date'}: ${_formatDate(trip.tripDate)}',
                          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.secondaryText),
                        ),
                      ],
                    ),
                    Builder(
                      builder: (_) {
                        final match = RegExp(
                          r'\[Time:\s*([^\]]+)\]',
                          caseSensitive: false,
                        ).firstMatch(trip.notes);
                        if (match == null) return const SizedBox.shrink();
                        return Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                            decoration: BoxDecoration(
                              color: AppColors.tealAccent.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(
                                color: AppColors.tealAccent.withValues(alpha: 0.35),
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(Icons.timer_outlined, size: 14, color: AppColors.tealAccent),
                                const SizedBox(width: 6),
                                Flexible(
                                  child: Text(
                                    match.group(1)!,
                                    style: const TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                      color: AppColors.tealAccent,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                    const SizedBox(height: 6),
                    Text(
                      '${trip.pickupLocationType.labelLocalized(isTamil)} → ${trip.destinationLocationType.labelLocalized(isTamil)} • ${trip.tripCategory.labelLocalized(isTamil)}',
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: AppColors.primaryBlue,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text('${trip.pickupCompanyName} → ${trip.destinationCompanyName}',
                        style: const TextStyle(fontWeight: FontWeight.w600)),
                    if (trip.pickupAddress.trim().isNotEmpty || trip.pickupContactName.trim().isNotEmpty || trip.pickupPhone.trim().isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Text(
                        '${isTamil ? 'ஏற்றுமிடம்' : 'Pickup'} (${trip.pickupLocationType.labelLocalized(isTamil)}): '
                        '${[trip.pickupAddress, trip.pickupContactName, trip.pickupPhone].where((v) => v.trim().isNotEmpty).join(' • ')}',
                        style: const TextStyle(fontSize: 12, color: AppColors.secondaryText),
                      ),
                    ],
                    if (trip.destinationAddress.trim().isNotEmpty || trip.destinationContactName.trim().isNotEmpty || trip.destinationPhone.trim().isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        '${isTamil ? 'இறக்குமிடம்' : 'Destination'} (${trip.destinationLocationType.labelLocalized(isTamil)}): '
                        '${[trip.destinationAddress, trip.destinationContactName, trip.destinationPhone].where((v) => v.trim().isNotEmpty).join(' • ')}',
                        style: const TextStyle(fontSize: 12, color: AppColors.secondaryText),
                      ),
                    ],
                    const SizedBox(height: 4),
                    Text(
                      '${trip.distanceKm.toStringAsFixed(0)} ${isTamil ? 'கி.மீ' : 'km'} • ${isTamil ? 'நிலை' : 'Status'}: ${trip.status.labelLocalized(isTamil)}',
                      style: const TextStyle(fontSize: 12, color: AppColors.secondaryText),
                    ),
                    const Divider(height: 24),
                    Text(isTamil ? 'சரக்கு விவரம்' : 'Goods Items',
                        style: const TextStyle(fontWeight: FontWeight.w700)),
                    const SizedBox(height: 8),
                    ...trip.items.map(
                      (item) => Padding(
                        padding: const EdgeInsets.only(bottom: 4),
                        child: Text('• ${item.itemName} — ${item.quantity} ${item.unit}'),
                      ),
                    ),
                    const Divider(height: 24),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        _AmtBlock(label: isTamil ? 'வருவாய்' : 'Revenue', value: '₹${trip.totalRevenue.toStringAsFixed(0)}'),
                        _AmtBlock(label: isTamil ? 'பெற்றது' : 'Paid', value: '₹${paid.toStringAsFixed(0)}', color: AppColors.success),
                        _AmtBlock(
                          label: isTamil ? 'நிலுவை' : 'Balance',
                          value: '₹${balance.toStringAsFixed(0)}',
                          color: balance > 0 ? AppColors.danger : AppColors.success,
                        ),
                      ],
                    ),
                    if (tripPayments.isNotEmpty) ...[
                      const SizedBox(height: 16),
                      Text(isTamil ? 'கட்டண வரலாறு' : 'Payment History',
                          style: const TextStyle(fontWeight: FontWeight.w700)),
                      const SizedBox(height: 6),
                      ...tripPayments.map(
                        (p) => Text('• ₹${p.amount.toStringAsFixed(0)} (${p.method.labelLocalized(isTamil)})'),
                      ),
                    ],
                    const SizedBox(height: 18),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: () {
                              Navigator.of(ctx).pop();
                              _openEditTripSheet(context, store, trip, isTamil);
                            },
                            icon: const Icon(Icons.edit_rounded, size: 18),
                            label: Text(isTamil ? 'திருத்து' : 'Edit'),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: ElevatedButton(
                            onPressed: () => Navigator.of(ctx).pop(),
                            child: Text(isTamil ? 'மூடு' : 'Close'),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scope = AppStringsScope.of(context);
    final s = scope.strings;
    final store = scope.store;

    return AnimatedBuilder(
      animation: store,
      builder: (context, _) {
        final q = _query.trim().toLowerCase();
        final list = store.trips.where((t) {
          if (_statusFilter != null && t.status != _statusFilter) return false;
          if (q.isEmpty) return true;
          return t.tripCode.toLowerCase().contains(q) ||
              t.pickupCompanyName.toLowerCase().contains(q) ||
              t.destinationCompanyName.toLowerCase().contains(q) ||
              t.tripCategory.label.toLowerCase().contains(q) ||
              t.pickupLocationType.shortLabel.toLowerCase().contains(q) ||
              t.destinationLocationType.shortLabel.toLowerCase().contains(q) ||
              t.pickupAddress.toLowerCase().contains(q) ||
              t.destinationAddress.toLowerCase().contains(q) ||
              t.items.any((i) => i.itemName.toLowerCase().contains(q));
        }).toList()
          ..sort((a, b) {
            final cmpDate = DateTime(b.tripDate.year, b.tripDate.month, b.tripDate.day)
                .compareTo(DateTime(a.tripDate.year, a.tripDate.month, a.tripDate.day));
            if (cmpDate != 0) return cmpDate;
            return b.tripCode.compareTo(a.tripCode);
          });

        return Scaffold(
          appBar: AppBar(title: Text('${s.navTrips} (${list.length})')),
          body: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                child: TextField(
                  onChanged: (v) => setState(() => _query = v),
                  decoration: InputDecoration(
                    hintText: s.isTamil ? 'பயணம் / நிறுவனம் / சரக்கு தேடு...' : 'Search trip, company, goods...',
                    prefixIcon: const Icon(Icons.search_rounded),
                    isDense: true,
                  ),
                ),
              ),
              SizedBox(
                height: 44,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(
                        label: Text(s.isTamil ? 'அனைத்தும்' : 'All'),
                        selected: _statusFilter == null,
                        onSelected: (_) => setState(() => _statusFilter = null),
                      ),
                    ),
                    ...TripStatus.values.map(
                      (st) => Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: ChoiceChip(
                          label: Text(st.labelLocalized(s.isTamil)),
                          selected: _statusFilter == st,
                          onSelected: (_) => setState(() => _statusFilter = st),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 6),
              Expanded(
                child: list.isEmpty
                    ? Center(
                        child: Text(
                          s.isTamil ? 'பயணங்கள் இல்லை' : 'No matching trips found',
                          style: const TextStyle(color: AppColors.secondaryText),
                        ),
                      )
                    : ListView.builder(
                        padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                        itemCount: list.length,
                        itemBuilder: (context, index) {
                          final trip = list[index];
                          final balance = store.balanceForTrip(trip);
                          return Card(
                            margin: const EdgeInsets.only(bottom: 10),
                            child: ListTile(
                              onTap: () => _openTripDetails(context, store, trip, s.isTamil),
                              contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                              title: Text(
                                '${trip.pickupCompanyName} → ${trip.destinationCompanyName}',
                                style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              subtitle: Padding(
                                padding: const EdgeInsets.only(top: 4),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      '${trip.pickupLocationType.labelLocalized(s.isTamil)} → ${trip.destinationLocationType.labelLocalized(s.isTamil)} • ${trip.tripCategory.labelLocalized(s.isTamil)}',
                                      style: const TextStyle(
                                        fontSize: 10.5,
                                        fontWeight: FontWeight.w700,
                                        color: AppColors.primaryBlue,
                                      ),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      s.isTamil
                                          ? '${_formatDate(trip.tripDate)} • ${trip.tripCode} • ${trip.items.length} பொருள் • ${trip.distanceKm.toStringAsFixed(0)} கி.மீ'
                                          : '${_formatDate(trip.tripDate)} • ${trip.tripCode} • ${trip.items.length} item(s) • ${trip.distanceKm.toStringAsFixed(0)} km',
                                      style: const TextStyle(fontSize: 12),
                                    ),
                                  ],
                                ),
                              ),
                              trailing: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                crossAxisAlignment: CrossAxisAlignment.end,
                                children: [
                                  Text(
                                    '₹${trip.totalRevenue.toStringAsFixed(0)}',
                                    style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    balance > 0
                                        ? (s.isTamil ? 'நிலுவை ₹${balance.toStringAsFixed(0)}' : 'Due ₹${balance.toStringAsFixed(0)}')
                                        : (trip.syncStatus == SyncStatus.synced
                                            ? (s.isTamil ? 'ஒத்திசைந்தது' : 'Synced')
                                            : (s.isTamil ? 'நிலுவையில்' : 'Pending')),
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w600,
                                      color: balance > 0
                                          ? AppColors.danger
                                          : (trip.syncStatus == SyncStatus.synced
                                              ? AppColors.tealAccent
                                              : AppColors.warning),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _AmtBlock extends StatelessWidget {
  final String label;
  final String value;
  final Color? color;
  const _AmtBlock({required this.label, required this.value, this.color});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: const TextStyle(fontSize: 11, color: AppColors.secondaryText)),
        const SizedBox(height: 2),
        Text(value, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: color)),
      ],
    );
  }
}
