import 'package:material_ui/material_ui.dart';
import '../../core/localization/app_strings.dart';
import '../../core/services/driver_analytics_engine.dart';
import 'widgets/analytics_charts.dart';

class CompanyAnalyticsDetailScreen extends StatelessWidget {
  final CompanyMetric metric;

  const CompanyAnalyticsDetailScreen({super.key, required this.metric});

  @override
  Widget build(BuildContext context) {
    final isTamil = AppStringsScope.of(context).strings.isTamil;
    final now = DateTime.now();
    final endYm = YearMonth.fromDate(now);
    final months = List.generate(6, (i) => endYm.addMonths(-(5 - i)));

    final tripByMonth = <YearMonth, int>{for (final m in months) m: 0};
    final revByMonth = <YearMonth, double>{for (final m in months) m: 0};

    for (final t in metric.trips) {
      final ym = YearMonth.fromDate(t.tripDate);
      if (tripByMonth.containsKey(ym)) {
        tripByMonth[ym] = (tripByMonth[ym] ?? 0) + 1;
        if (t.status.name == 'completed') {
          revByMonth[ym] = (revByMonth[ym] ?? 0) + t.totalRevenue;
        }
      }
    }

    return Scaffold(
      appBar: AppBar(title: Text(metric.displayName, overflow: TextOverflow.ellipsis)),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          GridView.count(
            crossAxisCount: 2,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 10,
            crossAxisSpacing: 10,
            childAspectRatio: 1.38,
            children: [
              KpiMetricCard(
                title: isTamil ? 'மொத்த பயணங்கள்' : 'Total Trips',
                value: '${metric.tripCount}',
                icon: Icons.local_shipping_rounded,
                color: AnalyticsPalette.tripsBlue,
              ),
              KpiMetricCard(
                title: isTamil ? 'மொத்த வருவாய்' : 'Total Earnings',
                value: formatInr(metric.totalEarnings),
                icon: Icons.currency_rupee_rounded,
                color: AnalyticsPalette.earningsGreen,
              ),
              KpiMetricCard(
                title: isTamil ? 'மொத்த தூரம்' : 'Total Distance',
                value: '${metric.totalKm.toStringAsFixed(1)} ${isTamil ? 'கி.மீ' : 'km'}',
                icon: Icons.route_rounded,
                color: AnalyticsPalette.distanceCyan,
              ),
              KpiMetricCard(
                title: isTamil ? 'சராசரி / பயணம்' : 'Avg / Trip',
                value: formatInr(metric.avgEarningsPerTrip),
                icon: Icons.analytics_outlined,
                color: AnalyticsPalette.profitPurple,
              ),
              KpiMetricCard(
                title: isTamil ? 'பெற்றது' : 'Collected',
                value: formatInr(metric.collectedPayments),
                icon: Icons.payments_rounded,
                color: AnalyticsPalette.paymentsTeal,
              ),
              KpiMetricCard(
                title: isTamil ? 'நிலுவை' : 'Pending',
                value: formatInr(metric.pendingPayments),
                icon: Icons.pending_actions_rounded,
                color: AnalyticsPalette.pendingOrange,
              ),
            ],
          ),
          const SizedBox(height: 16),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    isTamil ? 'மாதாந்திர பயண வரலாறு' : 'Month-wise Trip History',
                    style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 12),
                  TrendLineChart(
                    color: AnalyticsPalette.tripsBlue,
                    points: months
                        .map((m) => TrendPoint(
                              label: m.shortLabel,
                              value: (tripByMonth[m] ?? 0).toDouble(),
                              formatted: isTamil
                                  ? '${tripByMonth[m] ?? 0} பயணம்'
                                  : '${tripByMonth[m] ?? 0} trip(s)',
                            ))
                        .toList(),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    isTamil ? 'மாதாந்திர வருவாய் வரலாறு' : 'Month-wise Revenue History',
                    style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 12),
                  TrendLineChart(
                    color: AnalyticsPalette.earningsGreen,
                    points: months
                        .map((m) => TrendPoint(
                              label: m.shortLabel,
                              value: revByMonth[m] ?? 0,
                              formatted: formatInr(revByMonth[m] ?? 0),
                            ))
                        .toList(),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          Text(
            isTamil
                ? 'தொடர்புடைய பயணங்கள் (${metric.trips.length})'
                : 'Associated Trips (${metric.trips.length})',
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 8),
          ...metric.trips.map((t) => Card(
                margin: const EdgeInsets.only(bottom: 8),
                child: ListTile(
                  title: Text(
                    '${t.pickupCompanyName} → ${t.destinationCompanyName}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
                  ),
                  subtitle: Text(
                    '${t.tripCode} • ${t.tripDate.day}/${t.tripDate.month}/${t.tripDate.year} • ${t.distanceKm.toStringAsFixed(1)} km',
                    style: const TextStyle(fontSize: 11.5),
                  ),
                  trailing: Text(
                    formatInr(t.totalRevenue),
                    style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      color: AnalyticsPalette.earningsGreen,
                    ),
                  ),
                ),
              )),
        ],
      ),
    );
  }
}
