import 'package:material_ui/material_ui.dart';
import '../../core/localization/app_strings.dart';
import '../../core/theme/app_theme.dart';

class ReportsScreen extends StatelessWidget {
  const ReportsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final scope = AppStringsScope.of(context);
    final s = scope.strings;
    final store = scope.store;

    return AnimatedBuilder(
      animation: store,
      builder: (context, _) {
        final now = DateTime.now();
        final start = DateTime(now.year, now.month, 1);
        final end = DateTime(now.year, now.month + 1, 0);
        final snap = store.computeFinancialSnapshot(startDate: start, endDate: end);

        return Scaffold(
          appBar: AppBar(title: Text(s.reports)),
          body: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [AppColors.deepNavy, AppColors.primaryBlue],
                  ),
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      s.isTamil ? 'செயல்பாட்டு லாபம் (இந்த மாதம்)' : 'Operating Profit (This Month)',
                      style: const TextStyle(color: Colors.white70, fontSize: 13),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      '₹${snap.operatingProfit.toStringAsFixed(0)}',
                      style: const TextStyle(color: Colors.white, fontSize: 32, fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      s.isTamil
                          ? 'வருவாய் − மொத்த செலவுகள் (பண வரவு தனியாகக் காட்டப்பட்டுள்ளது)'
                          : 'Revenue Earned − Total Expenses (cash flow shown separately)',
                      style: const TextStyle(color: AppColors.cyanAccent, fontSize: 11),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              _ReportTile(
                label: s.isTamil ? 'முடிந்த பயணங்கள்' : 'Completed Trips',
                value: '${snap.completedTrips}',
              ),
              _ReportTile(
                label: s.isTamil ? 'மொத்த தூரம்' : 'Total Distance',
                value: '${snap.distanceKm.toStringAsFixed(1)} ${s.isTamil ? 'கி.மீ' : 'km'}',
              ),
              _ReportTile(
                label: s.isTamil ? 'மொத்த வருவாய்' : 'Revenue Earned',
                value: '₹${snap.revenueEarned.toStringAsFixed(0)}',
                valueColor: AppColors.primaryBlue,
              ),
              _ReportTile(
                label: s.isTamil ? 'பெறப்பட்ட தொகை (இந்த மாதம்)' : 'Cash Collected (Period)',
                value: '₹${snap.cashCollected.toStringAsFixed(0)}',
                valueColor: AppColors.success,
              ),
              _ReportTile(
                label: s.isTamil ? 'நிலுவைத் தொகை' : 'Outstanding Balance',
                value: '₹${snap.outstandingBalance.toStringAsFixed(0)}',
                valueColor: AppColors.danger,
              ),
              const Divider(height: 24),
              _ReportTile(
                label: s.isTamil ? 'டீசல் கொள்முதல் (பயன்பாடு அல்ல)' : 'Diesel Purchases (not consumption)',
                value: '₹${snap.dieselPurchases.toStringAsFixed(0)}',
              ),
              _ReportTile(
                label: s.isTamil ? 'பராமரிப்பு செலவுகள்' : 'Maintenance Expenses',
                value: '₹${snap.maintenanceExpenses.toStringAsFixed(0)}',
              ),
              _ReportTile(
                label: s.isTamil ? 'பிற செலவுகள்' : 'Other Expenses',
                value: '₹${snap.otherExpenses.toStringAsFixed(0)}',
              ),
              _ReportTile(
                label: s.isTamil ? 'மொத்த செலவுகள்' : 'Total Expenses',
                value: '₹${snap.totalExpenses.toStringAsFixed(0)}',
                valueColor: AppColors.warning,
              ),
            ],
          ),
        );
      },
    );
  }
}

class _ReportTile extends StatelessWidget {
  final String label;
  final String value;
  final Color? valueColor;
  const _ReportTile({required this.label, required this.value, this.valueColor});

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: ListTile(
        title: Text(label, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
        trailing: Text(
          value,
          style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: valueColor),
        ),
      ),
    );
  }
}
