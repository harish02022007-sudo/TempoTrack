import 'package:material_ui/material_ui.dart';
import '../../core/database/app_store.dart';
import '../../core/localization/app_strings.dart';
import '../../core/models/business_models.dart';
import '../../core/theme/app_theme.dart';

class PaymentsScreen extends StatelessWidget {
  const PaymentsScreen({super.key});

  void _openRecordPayment(BuildContext context, AppStore store, bool isTamil) {
    final openTrips = store.trips
        .where((t) => t.status != TripStatus.cancelled && store.balanceForTrip(t) > 0)
        .toList();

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
                    decoration: InputDecoration(
                      labelText: isTamil ? 'பயணத்தைத் தேர்ந்தெடு' : 'Select Trip',
                    ),
                    items: openTrips
                        .map((t) => DropdownMenuItem(
                              value: t.id,
                              child: Text(
                                '${t.tripCode} — ${isTamil ? 'நிலுவை' : 'Due'} ₹${store.balanceForTrip(t).toStringAsFixed(0)}',
                              ),
                            ))
                        .toList(),
                    onChanged: (v) {
                      if (v != null) setSheetState(() => tripId = v);
                    },
                  ),
                  const SizedBox(height: 8),
                  Text(
                    isTamil
                        ? 'மீதி நிலுவைத் தொகை: ₹${remaining.toStringAsFixed(0)}'
                        : 'Remaining balance: ₹${remaining.toStringAsFixed(0)}',
                    style: const TextStyle(fontSize: 12, color: AppColors.danger, fontWeight: FontWeight.w700),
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
