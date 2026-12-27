import 'package:material_ui/material_ui.dart';
import '../../core/database/app_store.dart';
import '../../core/localization/app_strings.dart';
import '../../core/models/business_models.dart';
import '../../core/theme/app_theme.dart';

class _DraftGoodsRow {
  final TextEditingController nameCtrl;
  final TextEditingController qtyCtrl;
  String unit = 'kg';

  _DraftGoodsRow({String name = '', String qty = '1'})
      : nameCtrl = TextEditingController(text: name),
        qtyCtrl = TextEditingController(text: qty);

  void dispose() {
    nameCtrl.dispose();
    qtyCtrl.dispose();
  }
}

class AddTripScreen extends StatefulWidget {
  const AddTripScreen({super.key});

  @override
  State<AddTripScreen> createState() => _AddTripScreenState();
}

class _AddTripScreenState extends State<AddTripScreen> {
  final _formKey = GlobalKey<FormState>();

  DateTime _tripDate = DateTime.now();
  TimeOfDay _plannedTime = const TimeOfDay(hour: 9, minute: 0);
  TripCategory _category = TripCategory.industrialGoods;
  TripStatus _status = TripStatus.completed;

  // Pickup (independent location type + saved/one-time customer or company)
  LocationType _pickupType = LocationType.company;
  String? _pickupCustomerId;
  String? _pickupSavedKey;
  bool _pickupSaveToDir = false;
  final _pickupNameCtrl = TextEditingController();
  final _pickupAddressCtrl = TextEditingController();
  final _pickupContactCtrl = TextEditingController();
  final _pickupPhoneCtrl = TextEditingController();

  // Destination (independent location type + saved/one-time customer or company)
  LocationType _destType = LocationType.company;
  String? _destCustomerId;
  String? _destSavedKey;
  bool _destSaveToDir = false;
  final _destNameCtrl = TextEditingController();
  final _destAddressCtrl = TextEditingController();
  final _destContactCtrl = TextEditingController();
  final _destPhoneCtrl = TextEditingController();

  final _distanceCtrl = TextEditingController();
  final _baseChargeCtrl = TextEditingController();
  final _extraChargeCtrl = TextEditingController(text: '0');
  final _notesCtrl = TextEditingController();
  final List<_DraftGoodsRow> _goodsRows = [_DraftGoodsRow()];

  @override
  void dispose() {
    _pickupNameCtrl.dispose();
    _pickupAddressCtrl.dispose();
    _pickupContactCtrl.dispose();
    _pickupPhoneCtrl.dispose();
    _destNameCtrl.dispose();
    _destAddressCtrl.dispose();
    _destContactCtrl.dispose();
    _destPhoneCtrl.dispose();
    _distanceCtrl.dispose();
    _baseChargeCtrl.dispose();
    _extraChargeCtrl.dispose();
    _notesCtrl.dispose();
    for (final row in _goodsRows) {
      row.dispose();
    }
    super.dispose();
  }

  double get _computedTotal {
    final base = double.tryParse(_baseChargeCtrl.text.trim()) ?? 0;
    final extra = double.tryParse(_extraChargeCtrl.text.trim()) ?? 0;
    return base + extra;
  }

  String _formatDate(DateTime d) =>
      '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _tripDate,
      firstDate: DateTime(2020),
      lastDate: DateTime(2035),
    );
    if (picked != null) setState(() => _tripDate = picked);
  }

  Future<void> _pickPlannedTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: _plannedTime,
    );
    if (picked != null) setState(() => _plannedTime = picked);
  }

  String _formatTime(TimeOfDay t) {
    final hour = t.hourOfPeriod == 0 ? 12 : t.hourOfPeriod;
    final min = t.minute.toString().padLeft(2, '0');
    final suffix = t.period == DayPeriod.am ? 'AM' : 'PM';
    return '$hour:$min $suffix';
  }

  void _applySavedCustomer({required bool isPickup, required CustomerRecord c}) {
    setState(() {
      if (isPickup) {
        _pickupCustomerId = c.id;
        _pickupSavedKey = 'customer:${c.id}';
        _pickupNameCtrl.text = c.customerName;
        _pickupAddressCtrl.text = c.address;
        _pickupContactCtrl.text = c.customerName;
        _pickupPhoneCtrl.text = c.phone;
      } else {
        _destCustomerId = c.id;
        _destSavedKey = 'customer:${c.id}';
        _destNameCtrl.text = c.customerName;
        _destAddressCtrl.text = c.address;
        _destContactCtrl.text = c.customerName;
        _destPhoneCtrl.text = c.phone;
      }
    });
  }

  void _applySavedCompany({required bool isPickup, required CompanyRecord c}) {
    setState(() {
      if (isPickup) {
        _pickupType = LocationType.company;
        _pickupCustomerId = null;
        _pickupSavedKey = 'company:${c.id}';
        _pickupSaveToDir = false;
        _pickupNameCtrl.text = c.name;
        _pickupAddressCtrl.text = c.location;
        _pickupContactCtrl.text = c.contactPerson;
        _pickupPhoneCtrl.text = c.phone;
      } else {
        _destType = LocationType.company;
        _destCustomerId = null;
        _destSavedKey = 'company:${c.id}';
        _destSaveToDir = false;
        _destNameCtrl.text = c.name;
        _destAddressCtrl.text = c.location;
        _destContactCtrl.text = c.contactPerson;
        _destPhoneCtrl.text = c.phone;
      }
    });
  }

  void _save(AppStore store, AppStrings s) {
    if (!(_formKey.currentState?.validate() ?? false)) return;

    final items = <TripItem>[];
    for (final row in _goodsRows) {
      final name = row.nameCtrl.text.trim();
      final qty = double.tryParse(row.qtyCtrl.text.trim()) ?? 0;
      if (name.isEmpty || qty <= 0) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              s.isTamil
                  ? 'ஒவ்வொரு சரக்கிற்கும் பெயர் மற்றும் அளவு (>0) உள்ளிடவும்.'
                  : 'Enter a name and quantity (> 0) for each goods item.',
            ),
          ),
        );
        return;
      }
      items.add(TripItem(id: generateUuidV4(), itemName: name, quantity: qty, unit: row.unit));
    }

    try {
      String? pickupCustId = _pickupCustomerId;
      if (pickupCustId == null && _pickupSaveToDir && _pickupNameCtrl.text.trim().length >= 2) {
        pickupCustId = store
            .addCustomer(
              customerType: _pickupType == LocationType.house ? CustomerType.individual : CustomerType.business,
              customerName: _pickupNameCtrl.text,
              phone: _pickupPhoneCtrl.text,
              address: _pickupAddressCtrl.text,
            )
            .id;
      }

      String? destCustId = _destCustomerId;
      if (destCustId == null && _destSaveToDir && _destNameCtrl.text.trim().length >= 2) {
        destCustId = store
            .addCustomer(
              customerType: _destType == LocationType.house ? CustomerType.individual : CustomerType.business,
              customerName: _destNameCtrl.text,
              phone: _destPhoneCtrl.text,
              address: _destAddressCtrl.text,
            )
            .id;
      }

      final DateTime? plannedAt = _status == TripStatus.planned
          ? DateTime(
              _tripDate.year,
              _tripDate.month,
              _tripDate.day,
              _plannedTime.hour,
              _plannedTime.minute,
            )
          : null;

      final trip = store.addFlexibleTrip(
        tripDate: _tripDate,
        plannedAt: plannedAt,
        tripCategory: _category,
        pickupLocationType: _pickupType,
        pickupCustomerId: pickupCustId,
        pickupLocationName: _pickupNameCtrl.text,
        pickupAddress: _pickupAddressCtrl.text,
        pickupContactName: _pickupContactCtrl.text,
        pickupPhone: _pickupPhoneCtrl.text,
        destinationLocationType: _destType,
        destinationCustomerId: destCustId,
        destinationLocationName: _destNameCtrl.text,
        destinationAddress: _destAddressCtrl.text,
        destinationContactName: _destContactCtrl.text,
        destinationPhone: _destPhoneCtrl.text,
        items: items,
        distanceKm: double.parse(_distanceCtrl.text.trim()),
        baseCharge: double.parse(_baseChargeCtrl.text.trim()),
        additionalCharge: double.tryParse(_extraChargeCtrl.text.trim()) ?? 0,
        status: _status,
        notes: _notesCtrl.text,
      );

      for (final row in _goodsRows) {
        row.dispose();
      }
      setState(() {
        _pickupCustomerId = null;
        _destCustomerId = null;
        _pickupSavedKey = null;
        _destSavedKey = null;
        _pickupSaveToDir = false;
        _destSaveToDir = false;
        _pickupNameCtrl.clear();
        _pickupAddressCtrl.clear();
        _pickupContactCtrl.clear();
        _pickupPhoneCtrl.clear();
        _destNameCtrl.clear();
        _destAddressCtrl.clear();
        _destContactCtrl.clear();
        _destPhoneCtrl.clear();
        _distanceCtrl.clear();
        _baseChargeCtrl.clear();
        _extraChargeCtrl.text = '0';
        _notesCtrl.clear();
        _goodsRows
          ..clear()
          ..add(_DraftGoodsRow());
      });

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: AppColors.success,
          content: Text(
            plannedAt != null
                ? 'Saved ${trip.tripCode} • Reminder 1 hr before ${_formatTime(_plannedTime)} on ${_formatDate(_tripDate)}'
                : 'Saved ${trip.tripCode} (${trip.pickupLocationType.shortLabel} → ${trip.destinationLocationType.shortLabel}) • ₹${trip.totalRevenue.toStringAsFixed(0)}',
          ),
        ),
      );
    } on ArgumentError catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(backgroundColor: AppColors.danger, content: Text(e.message.toString())),
      );
    }
  }

  Widget _buildLocationCard({
    required String title,
    required bool isPickup,
    required LocationType selectedType,
    required ValueChanged<LocationType> onTypeChanged,
    required List<CompanyRecord> companies,
    required List<CustomerRecord> customers,
    required String? selectedSavedKey,
    required TextEditingController nameCtrl,
    required TextEditingController addressCtrl,
    required TextEditingController contactCtrl,
    required TextEditingController phoneCtrl,
    required bool saveToDir,
    required ValueChanged<bool> onSaveToDirChanged,
    required bool isTamil,
  }) {
    final validKey = selectedSavedKey != null &&
            ((selectedSavedKey.startsWith('company:') &&
                    companies.any((c) => 'company:${c.id}' == selectedSavedKey)) ||
                (selectedSavedKey.startsWith('customer:') &&
                    customers.any((c) => 'customer:${c.id}' == selectedSavedKey)))
        ? selectedSavedKey
        : null;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: LocationType.values
                  .map(
                    (type) => ChoiceChip(
                      label: Text(type.labelLocalized(isTamil), style: const TextStyle(fontSize: 12)),
                      selected: selectedType == type,
                      onSelected: (_) => onTypeChanged(type),
                    ),
                  )
                  .toList(),
            ),
            if (companies.isNotEmpty || customers.isNotEmpty) ...[
              const SizedBox(height: 10),
              DropdownButtonFormField<String?>(
                key: ValueKey('saved_${isPickup ? 'pickup' : 'dest'}_${validKey ?? 'none'}'),
                initialValue: validKey,
                isExpanded: true,
                decoration: InputDecoration(
                  labelText: isTamil
                      ? 'சேமித்த நிறுவனம் / வாடிக்கையாளர்'
                      : 'Saved Company / Customer (optional)',
                  prefixIcon: const Icon(Icons.business_rounded, size: 18),
                  isDense: true,
                ),
                items: [
                  DropdownMenuItem<String?>(
                    value: null,
                    child: Text(isTamil ? 'புதிய / ஒருமுறை முகவரி' : 'One-Time Location'),
                  ),
                  ...companies.map(
                    (co) => DropdownMenuItem<String?>(
                      value: 'company:${co.id}',
                      child: Text(
                        '${co.name}${co.location.isNotEmpty ? ' • ${co.location}' : ''}',
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                  ...customers.map(
                    (cu) => DropdownMenuItem<String?>(
                      value: 'customer:${cu.id}',
                      child: Text(
                        '${cu.customerName} (${isTamil ? 'வாடிக்கையாளர்' : 'Customer'})',
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                ],
                onChanged: (key) {
                  if (key == null) {
                    setState(() {
                      if (isPickup) {
                        _pickupCustomerId = null;
                        _pickupSavedKey = null;
                      } else {
                        _destCustomerId = null;
                        _destSavedKey = null;
                      }
                    });
                  } else if (key.startsWith('company:')) {
                    final cid = key.substring('company:'.length);
                    final found = companies.firstWhere((c) => c.id == cid);
                    _applySavedCompany(isPickup: isPickup, c: found);
                  } else if (key.startsWith('customer:')) {
                    final cid = key.substring('customer:'.length);
                    final found = customers.firstWhere((c) => c.id == cid);
                    _applySavedCustomer(isPickup: isPickup, c: found);
                  }
                },
              ),
            ],
            const SizedBox(height: 10),
            TextFormField(
              controller: nameCtrl,
              decoration: InputDecoration(
                labelText: isTamil ? 'இடத்தின் பெயர் *' : 'Location Name *',
                isDense: true,
              ),
              validator: (v) => (v ?? '').trim().isEmpty ? (isTamil ? 'தேவை' : 'Required') : null,
            ),
            const SizedBox(height: 10),
            TextFormField(
              controller: addressCtrl,
              decoration: InputDecoration(
                labelText: isTamil ? 'முழு முகவரி *' : 'Full Address *',
                isDense: true,
              ),
              validator: (v) => (v ?? '').trim().isEmpty ? (isTamil ? 'தேவை' : 'Required') : null,
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: contactCtrl,
                    decoration: InputDecoration(
                      labelText: isTamil ? 'தொடர்பு நபர்' : 'Contact Person',
                      isDense: true,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: TextField(
                    controller: phoneCtrl,
                    keyboardType: TextInputType.phone,
                    decoration: InputDecoration(
                      labelText: isTamil ? 'தொலைபேசி' : 'Phone',
                      isDense: true,
                    ),
                  ),
                ),
              ],
            ),
            if (validKey == null) ...[
              const SizedBox(height: 6),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                dense: true,
                title: Text(
                  isTamil ? 'இவரை வாடிக்கையாளர்களில் சேமி' : 'Save customer for future trips',
                  style: const TextStyle(fontSize: 12),
                ),
                value: saveToDir,
                onChanged: (v) => onSaveToDirChanged(v ?? false),
              ),
            ],
          ],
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
        appBar: AppBar(title: Text(s.navAddTrip)),
        body: Form(
          key: _formKey,
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              // Section 1: Trip Info
              InkWell(
                onTap: _pickDate,
                borderRadius: BorderRadius.circular(14),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                  decoration: BoxDecoration(
                    color: AppColors.cyanAccent.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: AppColors.cyanAccent.withValues(alpha: 0.35)),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.today_rounded, size: 18, color: AppColors.cyanAccent),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          '${s.isTamil ? 'தேதி' : 'Trip Date'}: ${_formatDate(_tripDate)}',
                          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
                        ),
                      ),
                      Icon(
                        store.isOnline ? Icons.cloud_done_outlined : Icons.cloud_off_rounded,
                        size: 18,
                        color: store.isOnline ? AppColors.tealAccent : AppColors.warning,
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<TripCategory>(
                initialValue: _category,
                decoration: InputDecoration(
                  labelText: s.isTamil ? 'பயண வகை' : 'Trip Category',
                  prefixIcon: const Icon(Icons.category_outlined),
                ),
                items: TripCategory.values
                    .map((c) => DropdownMenuItem(value: c, child: Text(c.labelLocalized(s.isTamil))))
                    .toList(),
                onChanged: (v) {
                  if (v != null) setState(() => _category = v);
                },
              ),
              const SizedBox(height: 14),

              // Section 2: Pickup
              _buildLocationCard(
                title: s.isTamil ? 'பிக்கப் விவரம்' : 'Pickup Details',
                isPickup: true,
                selectedType: _pickupType,
                onTypeChanged: (t) => setState(() => _pickupType = t),
                companies: store.companies,
                customers: store.customers,
                selectedSavedKey: _pickupSavedKey,
                nameCtrl: _pickupNameCtrl,
                addressCtrl: _pickupAddressCtrl,
                contactCtrl: _pickupContactCtrl,
                phoneCtrl: _pickupPhoneCtrl,
                saveToDir: _pickupSaveToDir,
                onSaveToDirChanged: (v) => setState(() => _pickupSaveToDir = v),
                isTamil: s.isTamil,
              ),
              const SizedBox(height: 12),

              // Section 3: Destination (completely independent!)
              _buildLocationCard(
                title: s.isTamil ? 'சேருமிடம் விவரம்' : 'Destination Details',
                isPickup: false,
                selectedType: _destType,
                onTypeChanged: (t) => setState(() => _destType = t),
                companies: store.companies,
                customers: store.customers,
                selectedSavedKey: _destSavedKey,
                nameCtrl: _destNameCtrl,
                addressCtrl: _destAddressCtrl,
                contactCtrl: _destContactCtrl,
                phoneCtrl: _destPhoneCtrl,
                saveToDir: _destSaveToDir,
                onSaveToDirChanged: (v) => setState(() => _destSaveToDir = v),
                isTamil: s.isTamil,
              ),
              const SizedBox(height: 16),

              // Section 4: Goods Items
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    s.isTamil ? 'சரக்குகள் (${_goodsRows.length})' : 'Goods Items (${_goodsRows.length})',
                    style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
                  ),
                  TextButton.icon(
                    onPressed: () => setState(() => _goodsRows.add(_DraftGoodsRow())),
                    icon: const Icon(Icons.add_rounded, size: 18),
                    label: Text(s.isTamil ? 'சேர்' : 'Add Item'),
                  ),
                ],
              ),
              ..._goodsRows.asMap().entries.map((entry) {
                final idx = entry.key;
                final row = entry.value;
                return Card(
                  margin: const EdgeInsets.only(bottom: 10),
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: TextField(
                                controller: row.nameCtrl,
                                decoration: InputDecoration(
                                  labelText: s.isTamil ? 'சரக்கு பெயர்' : 'Item Name',
                                  isDense: true,
                                ),
                              ),
                            ),
                            if (_goodsRows.length > 1)
                              IconButton(
                                icon: const Icon(Icons.delete_outline_rounded, color: AppColors.danger),
                                onPressed: () => setState(() {
                                  row.dispose();
                                  _goodsRows.removeAt(idx);
                                }),
                              ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            Expanded(
                              child: TextField(
                                controller: row.qtyCtrl,
                                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                                decoration: InputDecoration(labelText: s.isTamil ? 'அளவு' : 'Qty', isDense: true),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: DropdownButtonFormField<String>(
                                initialValue: row.unit,
                                decoration: InputDecoration(labelText: s.isTamil ? 'அலகு' : 'Unit', isDense: true),
                                items: const ['kg', 'pieces', 'units', 'boxes', 'drums', 'tons']
                                    .map((u) => DropdownMenuItem(value: u, child: Text(u)))
                                    .toList(),
                                onChanged: (v) {
                                  if (v != null) setState(() => row.unit = v);
                                },
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                );
              }),
              const SizedBox(height: 12),

              // Section 5: Distance & Charges
              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: _distanceCtrl,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      decoration: InputDecoration(labelText: s.isTamil ? 'தூரம் (கி.மீ)' : 'Distance (km)'),
                      validator: (v) {
                        final n = double.tryParse((v ?? '').trim());
                        if (n == null || n < 0) return s.isTamil ? '0 அல்லது மேல் உள்ளிடவும்' : 'Enter >= 0';
                        return null;
                      },
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: DropdownButtonFormField<TripStatus>(
                      initialValue: _status,
                      decoration: InputDecoration(labelText: s.isTamil ? 'நிலை' : 'Status'),
                      items: TripStatus.values
                          .map((st) => DropdownMenuItem(value: st, child: Text(st.labelLocalized(s.isTamil))))
                          .toList(),
                      onChanged: (v) {
                        if (v != null) setState(() => _status = v);
                      },
                    ),
                  ),
                ],
              ),
              if (_status == TripStatus.planned) ...[
                const SizedBox(height: 12),
                InkWell(
                  onTap: _pickPlannedTime,
                  borderRadius: BorderRadius.circular(14),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                    decoration: BoxDecoration(
                      color: AppColors.warning.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: AppColors.warning.withValues(alpha: 0.45)),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.notifications_active_rounded, size: 20, color: AppColors.warning),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '${s.isTamil ? 'திட்டமிட்ட நேரம்' : 'Planned Time'}: ${_formatTime(_plannedTime)}',
                                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
                              ),
                              Text(
                                s.isTamil
                                    ? 'பயணத்திற்கு 1 மணி நேரத்திற்கு முன்பு நினைவூட்டப்படும்'
                                    : 'You will be notified 1 hour before this planned trip',
                                style: const TextStyle(fontSize: 11, color: AppColors.secondaryText),
                              ),
                            ],
                          ),
                        ),
                        Text(
                          s.isTamil ? 'மாற்று' : 'Change',
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: AppColors.primaryBlue,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: _baseChargeCtrl,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      onChanged: (_) => setState(() {}),
                      decoration: InputDecoration(labelText: s.isTamil ? 'வாடகை (₹)' : 'Base Charge (₹)'),
                      validator: (v) {
                        final n = double.tryParse((v ?? '').trim());
                        if (n == null || n < 0) return s.isTamil ? 'தவறான தொகை' : 'Invalid ₹';
                        return null;
                      },
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: TextFormField(
                      controller: _extraChargeCtrl,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      onChanged: (_) => setState(() {}),
                      decoration: InputDecoration(labelText: s.isTamil ? 'கூடுதல் (₹)' : 'Extra Charge (₹)'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                decoration: BoxDecoration(
                  color: AppColors.primaryBlue.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: AppColors.primaryBlue.withValues(alpha: 0.25)),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      s.isTamil ? 'மொத்த பயண வருவாய்' : 'Total Trip Revenue',
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    Text(
                      '₹${_computedTotal.toStringAsFixed(0)}',
                      style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: AppColors.primaryBlue),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _notesCtrl,
                decoration: InputDecoration(
                  labelText: s.isTamil ? 'குறிப்புகள் (விருப்பம்)' : 'Notes (optional)',
                  prefixIcon: const Icon(Icons.note_alt_outlined),
                ),
              ),
              const SizedBox(height: 20),
              ElevatedButton.icon(
                onPressed: () => _save(store, s),
                icon: const Icon(Icons.save_rounded),
                label: Text(s.saveTrip),
              ),
              const SizedBox(height: 16),
            ],
          ),
        ),
      ),
    );
  }
}
