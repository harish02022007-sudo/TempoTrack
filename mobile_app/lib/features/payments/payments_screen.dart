import 'package:material_ui/material_ui.dart';
import '../../core/database/app_store.dart';
import '../../core/localization/app_strings.dart';
import '../../core/models/business_models.dart';
import '../../core/theme/app_theme.dart';

class PaymentsScreen extends StatelessWidget {
  const PaymentsScreen({super.key});

  String _formatDate(DateTime d) =>
      '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';

  void _openRecordPayment(BuildContext context, AppStore store, bool isTamil) {
    final openTrips = store.trips
        .where((t) => t.status != TripStatus.cancelled && store.balanceForTrip(t) > 0)
        .toList()
      ..sort((a, b) {
        final cmpDate = DateTime(b.tripDate.year, b.tripDate.month, b.tripDate.day)
            .compareTo(DateTime(a.tripDate.year, a.tripDate.month, a.tripDate.day));
        if (cmpDate != 0) return cmpDate;
        return b.tripCode.compareTo(a.tripCode);
      });

    if (openTrips.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            isTamil
                ? 'அனைத்து பயணங்களுக்கும் கட்டணம் முழுமையாக பெறப்பட்டுவிட்டது!'
                : 'All active trips are already fully paid!',
          ),
        ),
      );
      return;
    }

    String tripId = openTrips.first.id;
    final amountCtrl = TextEditingController();
    final refCtrl = TextEditingController();
    PaymentMethod method = PaymentMethod.upi;

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) {
          final selected = openTrips.firstWhere((t) => t.id == tripId);
          final paid = store.paidForTrip(selected.id);
          final remaining = store.balanceForTrip(selected);

          return Padding(
            padding: EdgeInsets.fromLTRB(20, 4, 20, MediaQuery.viewInsetsOf(ctx).bottom + 20),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(isTamil ? 'கட்டணம் பதிவு' : 'Record Payment',
                      style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    initialValue: tripId,
                    isExpanded: true,
                    itemHeight: null,
                    decoration: InputDecoration(
                      labelText: isTamil ? 'பயணத்தைத் தேர்ந்தெடு' : 'Select Trip',
                    ),
                    selectedItemBuilder: (context) => openTrips
                        .map((t) => Align(
                              alignment: Alignment.centerLeft,
                              child: Text(
                                '${t.pickupCompanyName} → ${t.destinationCompanyName} (${t.tripCode})',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
                              ),
                            ))
                        .toList(),
                    items: openTrips.map((t) {
                      final due = store.balanceForTrip(t);
                      return DropdownMenuItem(
                        value: t.id,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 6),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                '${t.pickupCompanyName} → ${t.destinationCompanyName}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                '${_formatDate(t.tripDate)} • ${t.tripCode} • ${isTamil ? 'நிலுவை' : 'Due'} ₹${due.toStringAsFixed(0)}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 11.5,
                                  color: AppColors.danger,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    }).toList(),
                    onChanged: (v) {
                      if (v != null) setSheetState(() => tripId = v);
                    },
                  ),
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    decoration: BoxDecoration(
                      color: AppColors.danger.withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: AppColors.danger.withValues(alpha: 0.3)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${selected.pickupCompanyName} → ${selected.destinationCompanyName}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          '${_formatDate(selected.tripDate)} • ${selected.tripCode}',
                          style: const TextStyle(fontSize: 11.5, color: AppColors.secondaryText),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          isTamil
                              ? 'மொத்தம் ₹${selected.totalRevenue.toStringAsFixed(0)} • பெற்றது ₹${paid.toStringAsFixed(0)} • நிலுவை ₹${remaining.toStringAsFixed(0)}'
                              : 'Total ₹${selected.totalRevenue.toStringAsFixed(0)} • Paid ₹${paid.toStringAsFixed(0)} • Due ₹${remaining.toStringAsFixed(0)}',
                          style: const TextStyle(
                            fontSize: 12,
                            color: AppColors.danger,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: amountCtrl,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: InputDecoration(
                      labelText: isTamil ? 'பெற்ற தொகை (₹)' : 'Payment Amount (₹)',
                    ),
                  ),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<PaymentMethod>(
                    initialValue: method,
                    decoration: InputDecoration(
                      labelText: isTamil ? 'கட்டண முறை' : 'Payment Method',
                    ),
                    items: PaymentMethod.values
                        .map((m) => DropdownMenuItem(value: m, child: Text(m.labelLocalized(isTamil))))
                        .toList(),
                    onChanged: (v) {
                      if (v != null) setSheetState(() => method = v);
                    },
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: refCtrl,
                    decoration: InputDecoration(
                      labelText: isTamil ? 'குறிப்பு எண் (விருப்பம்)' : 'Reference No. (optional)',
                    ),
                  ),
                  const SizedBox(height: 14),
                  ElevatedButton(
                    onPressed: () {
                      try {
                        store.addPayment(
                          tripId: tripId,
                          paymentDate: DateTime.now(),
                          amount: double.tryParse(amountCtrl.text.trim()) ?? 0,
                          method: method,
                          referenceNo: refCtrl.text,
                        );
                        Navigator.of(ctx).pop();
                      } on ArgumentError catch (e) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(backgroundColor: AppColors.danger, content: Text(e.message.toString())),
                        );
                      }
                    },
                    child: Text(isTamil ? 'கட்டணம் சேமி' : 'Save Payment'),
                  ),
                ],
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
      builder: (context, _) => Scaffold(
        appBar: AppBar(title: Text(s.payments)),
        floatingActionButton: store.isDriver
            ? FloatingActionButton.extended(
                onPressed: () => _openRecordPayment(context, store, s.isTamil),
                icon: const Icon(Icons.add_rounded),
                label: Text(s.isTamil ? 'பதிவு' : 'Record'),
              )
            : null,
        body: ListView.builder(
          padding: const EdgeInsets.all(16),
          itemCount: store.payments.length,
          itemBuilder: (context, index) {
            final p = store.payments[index];
            return Card(
              margin: const EdgeInsets.only(bottom: 10),
              child: ListTile(
                leading: const Icon(Icons.payments_rounded, color: AppColors.tealAccent),
                title: Text('${p.tripCode} • ${p.companyName}',
                    style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
                subtitle: Text(
                  '${p.paymentDate.day.toString().padLeft(2, '0')}/${p.paymentDate.month.toString().padLeft(2, '0')}/${p.paymentDate.year} • ${p.method.labelLocalized(s.isTamil)}${p.referenceNo.isNotEmpty ? ' • ${p.referenceNo}' : ''}',
                ),
                trailing: Text(
                  '₹${p.amount.toStringAsFixed(0)}',
                  style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16, color: AppColors.success),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
