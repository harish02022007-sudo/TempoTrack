import 'package:material_ui/material_ui.dart';
import '../../core/database/app_store.dart';
import '../../core/localization/app_strings.dart';
import '../../core/models/business_models.dart';
import '../../core/theme/app_theme.dart';

class ExpensesScreen extends StatelessWidget {
  const ExpensesScreen({super.key});

  void _openAddFuelSheet(BuildContext context, AppStore store, bool isTamil) {
    final stationCtrl = TextEditingController();
    final litresCtrl = TextEditingController();
    final priceCtrl = TextEditingController(text: '92.40');
    final odoCtrl = TextEditingController();
    PaymentMethod method = PaymentMethod.cash;

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) {
          final litres = double.tryParse(litresCtrl.text.trim()) ?? 0;
          final price = double.tryParse(priceCtrl.text.trim()) ?? 0;
          final total = litres * price;

          return Padding(
            padding: EdgeInsets.fromLTRB(20, 4, 20, MediaQuery.viewInsetsOf(ctx).bottom + 20),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    isTamil ? 'டீசல் கொள்முதல் பதிவு' : 'Log Diesel Purchase',
                    style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: stationCtrl,
                    decoration: InputDecoration(
                      labelText: isTamil ? 'பெட்ரோல் பங்க் பெயர்' : 'Fuel Station',
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: litresCtrl,
                          keyboardType: const TextInputType.numberWithOptions(decimal: true),
                          onChanged: (_) => setSheetState(() {}),
                          decoration: InputDecoration(
                            labelText: isTamil ? 'லிட்டர்' : 'Litres',
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: TextField(
                          controller: priceCtrl,
                          keyboardType: const TextInputType.numberWithOptions(decimal: true),
                          onChanged: (_) => setSheetState(() {}),
                          decoration: InputDecoration(
                            labelText: isTamil ? '1 லிட்டர் விலை (₹)' : 'Price / L (₹)',
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: odoCtrl,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: InputDecoration(
                      labelText: isTamil ? 'ஓடோமீட்டர் அளவு (விருப்பம்)' : 'Odometer Reading (optional)',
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
                  const SizedBox(height: 12),
                  Text(
                    isTamil
                        ? 'மொத்த டீசல் தொகை: ₹${total.toStringAsFixed(2)}'
                        : 'Total Purchase: ₹${total.toStringAsFixed(2)}',
                    style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: AppColors.primaryBlue),
                  ),
                  const SizedBox(height: 14),
                  ElevatedButton(
                    onPressed: () {
                      try {
                        store.addFuelRecord(
                          purchaseDate: DateTime.now(),
                          fuelStation: stationCtrl.text.isEmpty ? 'Diesel Station' : stationCtrl.text,
                          litres: double.tryParse(litresCtrl.text.trim()) ?? 0,
                          pricePerLitre: double.tryParse(priceCtrl.text.trim()) ?? 0,
                          odometerReading: double.tryParse(odoCtrl.text.trim()),
                          method: method,
                        );
                        Navigator.of(ctx).pop();
                      } on ArgumentError catch (e) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(backgroundColor: AppColors.danger, content: Text(e.message.toString())),
                        );
                      }
                    },
                    child: Text(isTamil ? 'டீசல் சேமி' : 'Save Diesel Purchase'),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  void _openAddExpenseSheet(BuildContext context, AppStore store, bool isTamil) {
    String category = kExpenseCategories.first;
    final descCtrl = TextEditingController();
    final vendorCtrl = TextEditingController();
    final amountCtrl = TextEditingController();
    PaymentMethod method = PaymentMethod.cash;

    showModalBottomSheet<void>(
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
                  isTamil ? 'செலவு பதிவு' : 'Add Vehicle Expense',
                  style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: category,
                  decoration: InputDecoration(
                    labelText: isTamil ? 'செலவு வகை' : 'Category',
                  ),
                  items: kExpenseCategories
                      .map((c) => DropdownMenuItem(
                            value: c,
                            child: Text(expenseCategoryLocalized(c, isTamil)),
                          ))
                      .toList(),
                  onChanged: (v) {
                    if (v != null) setSheetState(() => category = v);
                  },
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: descCtrl,
                  decoration: InputDecoration(
                    labelText: isTamil ? 'விவரம்' : 'Description',
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: vendorCtrl,
                  decoration: InputDecoration(
                    labelText: isTamil ? 'கடை / பட்டறை' : 'Vendor / Workshop',
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: amountCtrl,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: InputDecoration(
                    labelText: isTamil ? 'தொகை (₹)' : 'Amount (₹)',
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
                const SizedBox(height: 14),
                ElevatedButton(
                  onPressed: () {
                    try {
                      store.addExpense(
                        expenseDate: DateTime.now(),
                        category: category,
                        description: descCtrl.text,
                        vendor: vendorCtrl.text,
                        amount: double.tryParse(amountCtrl.text.trim()) ?? 0,
                        method: method,
                      );
                      Navigator.of(ctx).pop();
                    } on ArgumentError catch (e) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(backgroundColor: AppColors.danger, content: Text(e.message.toString())),
                      );
                    }
                  },
                  child: Text(isTamil ? 'செலவு சேமி' : 'Save Expense'),
                ),
              ],
            ),
          ),
        ),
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
        appBar: AppBar(title: Text(s.navExpenses)),
        body: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            if (store.isDriver) ...[
              Row(
                children: [
                  Expanded(
                    child: ElevatedButton.icon(
                      onPressed: () => _openAddFuelSheet(context, store, s.isTamil),
                      icon: const Icon(Icons.local_gas_station_rounded, size: 18),
                      label: Text(s.isTamil ? 'டீசல்' : 'Add Diesel'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => _openAddExpenseSheet(context, store, s.isTamil),
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size.fromHeight(52),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                      ),
                      icon: const Icon(Icons.build_rounded, size: 18),
                      label: Text(s.isTamil ? 'செலவு' : 'Add Expense'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 18),
            ],
            Text(
              s.isTamil ? 'டீசல் கொள்முதல் (பயன்பாடு அல்ல)' : 'Diesel Purchases (not consumption)',
              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            ...store.fuelRecords.map(
              (f) => Card(
                margin: const EdgeInsets.only(bottom: 10),
                child: ListTile(
                  leading: const Icon(Icons.local_gas_station_rounded, color: AppColors.primaryBlue),
                  title: Text(f.fuelStation, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
                  subtitle: Text(
                    '${f.purchaseDate.day.toString().padLeft(2, '0')}/${f.purchaseDate.month.toString().padLeft(2, '0')}/${f.purchaseDate.year} • ${f.litres} ${s.isTamil ? 'லி' : 'L'} × ₹${f.pricePerLitre.toStringAsFixed(2)} • ${f.method.labelLocalized(s.isTamil)}',
                  ),
                  trailing: Text('₹${f.totalAmount.toStringAsFixed(0)}',
                      style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                ),
              ),
            ),
            const SizedBox(height: 14),
            Text(
              s.isTamil ? 'பராமரிப்பு & பிற செலவுகள்' : 'Maintenance & Other Expenses',
              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            ...store.expenses.map(
              (e) => Card(
                margin: const EdgeInsets.only(bottom: 10),
                child: ListTile(
                  leading: const Icon(Icons.build_rounded, color: AppColors.warning),
                  title: Text(e.description, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
                  subtitle: Text(
                    '${e.expenseDate.day.toString().padLeft(2, '0')}/${e.expenseDate.month.toString().padLeft(2, '0')}/${e.expenseDate.year} • ${expenseCategoryLocalized(e.category, s.isTamil)}${e.vendor.isNotEmpty ? ' • ${e.vendor}' : ''}',
                  ),
                  trailing: Text('₹${e.amount.toStringAsFixed(0)}',
                      style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
