import 'package:material_ui/material_ui.dart';
import '../../core/database/app_store.dart';
import '../../core/localization/app_strings.dart';
import '../../core/theme/app_theme.dart';
import 'company_bill_screen.dart';

class CompaniesScreen extends StatelessWidget {
  const CompaniesScreen({super.key});

  void _openAddCompany(BuildContext context, AppStore store, bool isTamil) {
    final nameCtrl = TextEditingController();
    final contactCtrl = TextEditingController();
    final phoneCtrl = TextEditingController();
    final locCtrl = TextEditingController();

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => Padding(
        padding: EdgeInsets.fromLTRB(20, 4, 20, MediaQuery.viewInsetsOf(ctx).bottom + 20),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(isTamil ? 'புதிய நிறுவனம்' : 'Add Company',
                  style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
              const SizedBox(height: 12),
              TextField(
                controller: nameCtrl,
                decoration: InputDecoration(labelText: isTamil ? 'நிறுவனத்தின் பெயர்' : 'Company Name'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: contactCtrl,
                decoration: InputDecoration(labelText: isTamil ? 'தொடர்பு நபர்' : 'Contact Person'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: phoneCtrl,
                keyboardType: TextInputType.phone,
                decoration: InputDecoration(labelText: isTamil ? 'தொலைபேசி எண்' : 'Phone Number'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: locCtrl,
                decoration: InputDecoration(labelText: isTamil ? 'முகவரி / இடம்' : 'Location'),
              ),
              const SizedBox(height: 14),
              ElevatedButton(
                onPressed: () {
                  try {
                    store.addCompany(
                      name: nameCtrl.text,
                      contactPerson: contactCtrl.text,
                      phone: phoneCtrl.text,
                      location: locCtrl.text,
                    );
                    Navigator.of(ctx).pop();
                  } on ArgumentError catch (e) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(backgroundColor: AppColors.danger, content: Text(e.message.toString())),
                    );
                  }
                },
                child: Text(isTamil ? 'நிறுவனம் சேமி' : 'Save Company'),
              ),
            ],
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
        appBar: AppBar(
          title: Text(s.companies),
          actions: [
            IconButton(
              tooltip: s.isTamil ? 'பில் உருவாக்கு (PDF)' : 'Generate Bill (PDF)',
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(builder: (_) => const CompanyBillScreen()),
              ),
              icon: const Icon(Icons.picture_as_pdf_rounded),
            ),
          ],
        ),
        floatingActionButton: FloatingActionButton.extended(
          onPressed: () => _openAddCompany(context, store, s.isTamil),
          icon: const Icon(Icons.add_rounded),
          label: Text(s.isTamil ? 'சேர்' : 'Add'),
        ),
        body: ListView.builder(
          padding: const EdgeInsets.all(16),
          itemCount: store.companies.length,
          itemBuilder: (context, index) {
            final c = store.companies[index];
            final companyTrips = store.tripsForCompany(c);
            final pending = store.pendingForCompany(c.id);
            final statusLabel = companyTrips.isEmpty
                ? (s.isTamil ? 'பயணங்கள் இல்லை' : 'No Trips')
                : (pending > 0
                    ? (s.isTamil ? 'நிலுவை' : 'Pending')
                    : (s.isTamil ? 'தீர்ந்தது' : 'Settled'));
            return Card(
              margin: const EdgeInsets.only(bottom: 10),
              child: ListTile(
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => CompanyBillScreen(initialCompany: c),
                  ),
                ),
                leading: const Icon(Icons.business_rounded, color: AppColors.cyanAccent),
                title: Text(c.name, style: const TextStyle(fontWeight: FontWeight.w700)),
                subtitle: Text(
                  s.isTamil
                      ? '${c.location}\n${c.contactPerson} • ${c.phone}\n${companyTrips.length} பயணம் • பில் எடுக்க தட்டவும்'
                      : '${c.location}\n${c.contactPerson} • ${c.phone}\n${companyTrips.length} trip(s) • Tap to generate PDF bill',
                ),
                isThreeLine: true,
                trailing: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      '₹${pending.toStringAsFixed(0)}',
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        color: companyTrips.isEmpty
                            ? AppColors.secondaryText
                            : (pending > 0 ? AppColors.danger : AppColors.success),
                      ),
                    ),
                    Text(
                      statusLabel,
                      style: const TextStyle(fontSize: 11, color: AppColors.secondaryText),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
