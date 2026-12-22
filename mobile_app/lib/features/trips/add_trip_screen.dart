import 'package:flutter/material.dart';
import '../../core/database/app_store.dart';
import '../../core/localization/app_strings.dart';
import '../../core/models/business_models.dart';
import '../../core/theme/app_theme.dart';

class _DraftGoodsRow {
  final TextEditingController nameCtrl;
  final TextEditingController qtyCtrl;
  String unit;

  _DraftGoodsRow({String name = '', String qty = '1', this.unit = 'kg'})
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
  final _distanceCtrl = TextEditingController();
  final _baseChargeCtrl = TextEditingController();
  final _extraChargeCtrl = TextEditingController(text: '0');
  final _notesCtrl = TextEditingController();

  DateTime _tripDate = DateTime.now();
  String? _pickupId;
  String? _destId;
  TripStatus _status = TripStatus.completed;
  final List<_DraftGoodsRow> _goodsRows = [_DraftGoodsRow()];

  @override
  void dispose() {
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
    if (picked != null) {
      setState(() => _tripDate = picked);
    }
  }

  void _save(AppStore store, AppStrings s) {
    if (!(_formKey.currentState?.validate() ?? false)) return;

    final companies = store.companies;
    if (companies.length < 2) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Add at least two companies first.')),
      );
      return;
    }

    final pickup = companies.firstWhere(
      (c) => c.id == _pickupId,
      orElse: () => companies.first,
    );
    final dest = companies.firstWhere(
      (c) => c.id == _destId,
      orElse: () => companies.length > 1 ? companies[1] : companies.first,
    );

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
      items.add(
        TripItem(
          id: generateUuidV4(),
          itemName: name,
          quantity: qty,
          unit: row.unit,
        ),
      );
    }

    try {
      final trip = store.addTrip(
        tripDate: _tripDate,
        pickupCompany: pickup,
        destinationCompany: dest,
        items: items,
        distanceKm: double.parse(_distanceCtrl.text.trim()),
        baseCharge: double.parse(_baseChargeCtrl.text.trim()),
        additionalCharge: double.tryParse(_extraChargeCtrl.text.trim()) ?? 0,
        status: _status,
        notes: _notesCtrl.text,
      );

      // Reset form cleanly for next trip entry
      _distanceCtrl.clear();
      _baseChargeCtrl.clear();
      _extraChargeCtrl.text = '0';
      _notesCtrl.clear();
      for (final row in _goodsRows) {
        row.dispose();
      }
      setState(() {
        _goodsRows
          ..clear()
          ..add(_DraftGoodsRow());
      });

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: AppColors.success,
          content: Text(
            store.isOnline
                ? 'Saved ${trip.tripCode} (₹${trip.totalRevenue.toStringAsFixed(0)}) • Queued for sync'
                : 'Saved offline: ${trip.tripCode} (₹${trip.totalRevenue.toStringAsFixed(0)})',
          ),
        ),
      );
    } on ArgumentError catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(backgroundColor: AppColors.danger, content: Text(e.message.toString())),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final scope = AppStringsScope.of(context);
    final s = scope.strings;
    final store = scope.store;

    return AnimatedBuilder(
      animation: store,
      builder: (context, _) {
        final companies = store.companies;
        _pickupId ??= companies.isNotEmpty ? companies.first.id : null;
        _destId ??= companies.length > 1
            ? companies[1].id
            : (companies.isNotEmpty ? companies.first.id : null);

        return Scaffold(
          appBar: AppBar(title: Text(s.navAddTrip)),
          body: Form(
            key: _formKey,
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                // Date + Offline status chip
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
                const SizedBox(height: 18),

                Text(
                  s.isTamil ? 'வழித்தட விவரம்' : 'Route Details',
                  style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  initialValue: _pickupId,
                  decoration: InputDecoration(
                    labelText: s.isTamil ? 'எடுக்கும் நிறுவனம்' : 'Pickup Company',
                    prefixIcon: const Icon(Icons.factory_outlined),
                  ),
                  items: companies
                      .map((c) => DropdownMenuItem(value: c.id, child: Text(c.name, overflow: TextOverflow.ellipsis)))
                      .toList(),
                  onChanged: (v) => setState(() => _pickupId = v),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: _destId,
                  decoration: InputDecoration(
                    labelText: s.isTamil ? 'இறக்கும் நிறுவனம்' : 'Destination Company',
                    prefixIcon: const Icon(Icons.location_on_outlined),
                  ),
                  items: companies
                      .map((c) => DropdownMenuItem(value: c.id, child: Text(c.name, overflow: TextOverflow.ellipsis)))
                      .toList(),
                  onChanged: (v) => setState(() => _destId = v),
                ),
                const SizedBox(height: 20),

                // Dynamic Multiple Goods Items Section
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
                                    labelText: s.isTamil ? 'சரக்கு பெயர்' : 'Item Name (e.g. Metal rods)',
                                    isDense: true,
                                  ),
                                ),
                              ),
                              if (_goodsRows.length > 1)
                                IconButton(
                                  icon: const Icon(Icons.delete_outline_rounded, color: AppColors.danger),
                                  onPressed: () {
                                    setState(() {
                                      row.dispose();
                                      _goodsRows.removeAt(idx);
                                    });
                                  },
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
                                  decoration: InputDecoration(
                                    labelText: s.isTamil ? 'அளவு' : 'Qty',
                                    isDense: true,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: DropdownButtonFormField<String>(
                                  initialValue: row.unit,
                                  decoration: InputDecoration(
                                    labelText: s.isTamil ? 'அலகு' : 'Unit',
                                    isDense: true,
                                  ),
                                  items: const ['kg', 'units', 'boxes', 'drums', 'tons']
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
                const SizedBox(height: 14),

                Text(
                  s.isTamil ? 'தூரம் & கட்டணம்' : 'Distance & Charges',
                  style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: _distanceCtrl,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        decoration: InputDecoration(labelText: s.isTamil ? 'தூரம் (கி.மீ)' : 'Distance (km)'),
                        validator: (v) {
                          final n = double.tryParse((v ?? '').trim());
                          if (n == null || n < 0) return 'Enter >= 0';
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
                          if (n == null || n < 0) return 'Invalid ₹';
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
                        validator: (v) {
                          final n = double.tryParse((v ?? '').trim());
                          if (n == null || n < 0) return 'Invalid ₹';
                          return null;
                        },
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
                        style: const TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w800,
                          color: AppColors.primaryBlue,
                        ),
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
        );
      },
    );
  }
}
