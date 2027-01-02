import 'package:material_ui/material_ui.dart';
import '../../core/database/app_store.dart';
import '../../core/localization/app_strings.dart';
import '../../core/models/business_models.dart';
import '../../core/theme/app_theme.dart';

class _DraftGoodsRow {
  final String? id;
  final TextEditingController nameCtrl;
  final TextEditingController qtyCtrl;
  String unit;

  _DraftGoodsRow({this.id, String name = '', String qty = '1', this.unit = 'kg'})
      : nameCtrl = TextEditingController(text: name),
        qtyCtrl = TextEditingController(text: qty);

  void dispose() {
    nameCtrl.dispose();
    qtyCtrl.dispose();
  }
}

class AddTripScreen extends StatefulWidget {
  final TripRecord? editingTrip;
  const AddTripScreen({super.key, this.editingTrip});

  @override
  State<AddTripScreen> createState() => _AddTripScreenState();
}

class _AddTripScreenState extends State<AddTripScreen> {
  final _formKey = GlobalKey<FormState>();

  bool get _isEditing => widget.editingTrip != null;

  DateTime _tripDate = DateTime.now();
  TimeOfDay _plannedTime = const TimeOfDay(hour: 9, minute: 0);
  TimeOfDay? _startTime;
  TimeOfDay? _endTime;
  TripCategory _category = TripCategory.industrialGoods;
  TripStatus _status = TripStatus.completed;

  // Pickup (independent location type + saved/one-time customer or company)
  LocationType _pickupType = LocationType.company;
  String? _pickupCustomerId;
  String? _pickupCompanyId;
  String? _pickupSavedKey;
  bool _pickupSaveToDir = false;
  final _pickupNameCtrl = TextEditingController();
  final _pickupAddressCtrl = TextEditingController();
  final _pickupContactCtrl = TextEditingController();
  final _pickupPhoneCtrl = TextEditingController();

  // Destination (independent location type + saved/one-time customer or company)
  LocationType _destType = LocationType.company;
  String? _destCustomerId;
  String? _destCompanyId;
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
  void initState() {
    super.initState();
    final t = widget.editingTrip;
    if (t != null) {
      _tripDate = t.tripDate;
      if (t.plannedAt != null) {
        _plannedTime = TimeOfDay(hour: t.plannedAt!.hour, minute: t.plannedAt!.minute);
      }
      _category = t.tripCategory;
      _status = t.status;
      _pickupType = t.pickupLocationType;
      _pickupCustomerId = t.pickupCustomerId;
      _pickupCompanyId = t.pickupCompanyId.isEmpty ? null : t.pickupCompanyId;
      _pickupSavedKey = t.pickupCustomerId != null && t.pickupCustomerId!.isNotEmpty
          ? 'customer:${t.pickupCustomerId}'
          : (t.pickupCompanyId.isNotEmpty ? 'company:${t.pickupCompanyId}' : null);
      _pickupNameCtrl.text = t.pickupCompanyName;
      _pickupAddressCtrl.text = t.pickupAddress;
      _pickupContactCtrl.text = t.pickupContactName;
      _pickupPhoneCtrl.text = t.pickupPhone;
      _destType = t.destinationLocationType;
      _destCustomerId = t.destinationCustomerId;
      _destCompanyId = t.destinationCompanyId.isEmpty ? null : t.destinationCompanyId;
      _destSavedKey = t.destinationCustomerId != null && t.destinationCustomerId!.isNotEmpty
          ? 'customer:${t.destinationCustomerId}'
          : (t.destinationCompanyId.isNotEmpty ? 'company:${t.destinationCompanyId}' : null);
      _destNameCtrl.text = t.destinationCompanyName;
      _destAddressCtrl.text = t.destinationAddress;
      _destContactCtrl.text = t.destinationContactName;
      _destPhoneCtrl.text = t.destinationPhone;
      _distanceCtrl.text = t.distanceKm.toString();
      _baseChargeCtrl.text = t.baseCharge.toString();
      _extraChargeCtrl.text = t.additionalCharge.toString();
      final timeMatch = RegExp(
        r'\[Time:\s*(\d{1,2}):(\d{2})\s*(AM|PM)\s*-\s*(\d{1,2}):(\d{2})\s*(AM|PM)[^\]]*\]\s*',
        caseSensitive: false,
      ).firstMatch(t.notes);
      if (timeMatch != null) {
        int to24(int h, String ap) {
          final isPm = ap.toUpperCase() == 'PM';
          if (h == 12) return isPm ? 12 : 0;
          return isPm ? h + 12 : h;
        }
        _startTime = TimeOfDay(
          hour: to24(int.parse(timeMatch.group(1)!), timeMatch.group(3)!),
          minute: int.parse(timeMatch.group(2)!),
        );
        _endTime = TimeOfDay(
          hour: to24(int.parse(timeMatch.group(4)!), timeMatch.group(6)!),
          minute: int.parse(timeMatch.group(5)!),
        );
        _notesCtrl.text = t.notes.replaceFirst(timeMatch.group(0)!, '').trim();
      } else {
        _notesCtrl.text = t.notes;
      }
      if (t.items.isNotEmpty) {
        for (final row in _goodsRows) {
          row.dispose();
        }
        _goodsRows
          ..clear()
          ..addAll(t.items.map((i) => _DraftGoodsRow(
                id: i.id,
                name: i.itemName,
                qty: i.quantity.toString(),
                unit: i.unit,
              )));
      }
    }
  }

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

  Future<void> _pickStartTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: _startTime ?? TimeOfDay.now(),
    );
    if (picked != null) setState(() => _startTime = picked);
  }

  Future<void> _pickEndTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: _endTime ?? _startTime ?? TimeOfDay.now(),
    );
    if (picked != null) setState(() => _endTime = picked);
  }

  int? get _durationMinutes {
    final s = _startTime;
    final e = _endTime;
    if (s == null || e == null) return null;
    var diff = (e.hour * 60 + e.minute) - (s.hour * 60 + s.minute);
    if (diff < 0) diff += 24 * 60; // overnight trip wrap
    return diff;
  }

  String _formatDuration(int mins, {required bool isTamil}) {
    final h = mins ~/ 60;
    final m = mins % 60;
    if (isTamil) {
      if (h == 0) return '$m நிமி';
      if (m == 0) return '$h மணி';
      return '$h மணி $m நிமி';
    }
    if (h == 0) return '${m}m';
    if (m == 0) return '${h}h';
    return '${h}h ${m}m';
  }

  String _composeNotesWithDuration(String rawNotes) {
    final cleaned = rawNotes
        .replaceAll(
          RegExp(r'\[Time:\s*\d{1,2}:\d{2}\s*(AM|PM)\s*-\s*\d{1,2}:\d{2}\s*(AM|PM)[^\]]*\]\s*',
              caseSensitive: false),
          '',
        )
        .trim();
    final mins = _durationMinutes;
    if (_startTime == null || _endTime == null || mins == null) return cleaned;
    final tag =
        '[Time: ${_formatTime(_startTime!)} - ${_formatTime(_endTime!)} (${_formatDuration(mins, isTamil: false)})]';
    return cleaned.isEmpty ? tag : '$tag $cleaned';
  }

  String _formatTime(TimeOfDay t) {
    final hour = t.hourOfPeriod == 0 ? 12 : t.hourOfPeriod;
    final min = t.minute.toString().padLeft(2, '0');
    final suffix = t.period == DayPeriod.am ? 'AM' : 'PM';
    return '$hour:$min $suffix';
  }

  InputDecoration _fieldDecoration({
    required String label,
    IconData? icon,
    String? hint,
  }) =>
      InputDecoration(
        labelText: label,
        hintText: hint,
        prefixIcon: icon != null ? Icon(icon, size: 19) : null,
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
      );

  Widget _sectionHeader({
    required String step,
    required String title,
    required String subtitle,
    required IconData icon,
    required Color color,
    Widget? trailing,
  }) {
    return Row(
      children: [
        Container(
          width: 38,
          height: 38,
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.14),
            borderRadius: BorderRadius.circular(11),
          ),
          child: Icon(icon, color: color, size: 20),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '$step  •  $title',
                style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 1),
              Text(
                subtitle,
                style: const TextStyle(fontSize: 11.5, color: AppColors.secondaryText),
              ),
            ],
          ),
        ),
        if (trailing != null) trailing,
      ],
    );
  }

  Widget _sectionCard({required Widget child}) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Card(
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(
          color: isDark ? Colors.white12 : const Color(0xFFE2E8F0),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: child,
      ),
    );
  }

  IconData _locationIcon(LocationType t) => switch (t) {
        LocationType.company => Icons.factory_rounded,
        LocationType.house => Icons.home_rounded,
        LocationType.shop => Icons.storefront_rounded,
        LocationType.warehouse => Icons.warehouse_rounded,
      };

  void _applySavedCustomer({required bool isPickup, required CustomerRecord c}) {
    setState(() {
      if (isPickup) {
        _pickupCustomerId = c.id;
        _pickupCompanyId = null;
        _pickupSavedKey = 'customer:${c.id}';
        _pickupNameCtrl.text = c.customerName;
        _pickupAddressCtrl.text = c.address;
        _pickupContactCtrl.text = c.customerName;
        _pickupPhoneCtrl.text = c.phone;
      } else {
        _destCustomerId = c.id;
        _destCompanyId = null;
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
        _pickupCompanyId = c.id;
        _pickupSavedKey = 'company:${c.id}';
        _pickupSaveToDir = false;
        _pickupNameCtrl.text = c.name;
        _pickupAddressCtrl.text = c.location;
        _pickupContactCtrl.text = c.contactPerson;
        _pickupPhoneCtrl.text = c.phone;
      } else {
        _destType = LocationType.company;
        _destCustomerId = null;
        _destCompanyId = c.id;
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
            backgroundColor: AppColors.warning,
            content: Text(
              s.isTamil
                  ? 'ஒவ்வொரு சரக்கிற்கும் பெயர் மற்றும் அளவு (>0) உள்ளிடவும்.'
                  : 'Enter a name and quantity (> 0) for each goods item.',
              style: const TextStyle(color: Colors.black87, fontWeight: FontWeight.w600),
            ),
          ),
        );
        return;
      }
      items.add(TripItem(id: row.id ?? generateUuidV4(), itemName: name, quantity: qty, unit: row.unit));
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

      final editing = widget.editingTrip;
      if (editing != null) {
        final updated = store.updateTrip(
          tripId: editing.id,
          tripDate: _tripDate,
          plannedAt: plannedAt,
          tripCategory: _category,
          status: _status,
          pickupLocationType: _pickupType,
          pickupCustomerId: pickupCustId,
          pickupCompanyId: _pickupCompanyId,
          pickupCompanyName: _pickupNameCtrl.text,
          pickupAddress: _pickupAddressCtrl.text,
          pickupContactName: _pickupContactCtrl.text,
          pickupPhone: _pickupPhoneCtrl.text,
          destinationLocationType: _destType,
          destinationCustomerId: destCustId,
          destinationCompanyId: _destCompanyId,
          destinationCompanyName: _destNameCtrl.text,
          destinationAddress: _destAddressCtrl.text,
          destinationContactName: _destContactCtrl.text,
          destinationPhone: _destPhoneCtrl.text,
          items: items,
          distanceKm: double.parse(_distanceCtrl.text.trim()),
          baseCharge: double.parse(_baseChargeCtrl.text.trim()),
          additionalCharge: double.tryParse(_extraChargeCtrl.text.trim()) ?? 0,
          notes: _composeNotesWithDuration(_notesCtrl.text),
        );
        Navigator.of(context).pop();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: AppColors.success,
            content: Text(
              s.isTamil
                  ? '${updated.tripCode} வெற்றிகரமாக புதுப்பிக்கப்பட்டது!'
                  : 'Updated ${updated.tripCode} • ₹${updated.totalRevenue.toStringAsFixed(0)}',
            ),
          ),
        );
        return;
      }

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
        notes: _composeNotesWithDuration(_notesCtrl.text),
      );

      for (final row in _goodsRows) {
        row.dispose();
      }
      setState(() {
        _startTime = null;
        _endTime = null;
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
    required String step,
    required String title,
    required String subtitle,
    required Color accentColor,
    required IconData headerIcon,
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
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final validKey = selectedSavedKey != null &&
            ((selectedSavedKey.startsWith('company:') &&
                    companies.any((c) => 'company:${c.id}' == selectedSavedKey)) ||
                (selectedSavedKey.startsWith('customer:') &&
                    customers.any((c) => 'customer:${c.id}' == selectedSavedKey)))
        ? selectedSavedKey
        : null;

    return _sectionCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _sectionHeader(
            step: step,
            title: title,
            subtitle: subtitle,
            icon: headerIcon,
            color: accentColor,
          ),
          const SizedBox(height: 16),

          Text(
            isTamil ? 'இடத்தின் வகை' : 'Location Type',
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.secondaryText),
          ),
          const SizedBox(height: 8),

          // Clean aligned 2x2 Location Type Grid
          GridView.count(
            crossAxisCount: 2,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 8,
            crossAxisSpacing: 8,
            childAspectRatio: 3.1,
            children: LocationType.values.map((type) {
              final selected = selectedType == type;
              return InkWell(
                borderRadius: BorderRadius.circular(11),
                onTap: () => onTypeChanged(type),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 160),
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(11),
                    color: selected
                        ? accentColor.withValues(alpha: isDark ? 0.25 : 0.14)
                        : (isDark ? Colors.white.withValues(alpha: 0.04) : const Color(0xFFF8FAFC)),
                    border: Border.all(
                      color: selected ? accentColor : (isDark ? Colors.white12 : const Color(0xFFE2E8F0)),
                      width: selected ? 1.5 : 1,
                    ),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        _locationIcon(type),
                        size: 16,
                        color: selected ? accentColor : AppColors.secondaryText,
                      ),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          type.labelLocalized(isTamil),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                            color: selected
                                ? (isDark ? Colors.white : const Color(0xFF0F172A))
                                : AppColors.secondaryText,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }).toList(),
          ),

          if (companies.isNotEmpty || customers.isNotEmpty) ...[
            const SizedBox(height: 16),
            DropdownButtonFormField<String?>(
              key: ValueKey('saved_${isPickup ? 'pickup' : 'dest'}_${validKey ?? 'none'}'),
              initialValue: validKey,
              isExpanded: true,
              decoration: _fieldDecoration(
                label: isTamil
                    ? 'சேமித்த நிறுவனம் / வாடிக்கையாளர்'
                    : 'Saved Company / Customer (optional)',
                icon: Icons.business_rounded,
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

          const SizedBox(height: 14),
          TextFormField(
            controller: nameCtrl,
            decoration: _fieldDecoration(
              label: isTamil ? 'இடத்தின் பெயர் *' : 'Location Name *',
              icon: Icons.place_outlined,
              hint: isTamil ? 'எ.கா: ABC தொழிற்சாலை' : 'e.g. ABC Industries',
            ),
            validator: (v) => (v ?? '').trim().isEmpty ? (isTamil ? 'தேவை' : 'Required') : null,
          ),

          const SizedBox(height: 14),
          TextFormField(
            controller: addressCtrl,
            decoration: _fieldDecoration(
              label: isTamil ? 'முழு முகவரி *' : 'Full Address *',
              icon: Icons.map_outlined,
              hint: isTamil ? 'தெரு, நகரம், அஞ்சல் குறியீடு' : 'Area, city, landmark',
            ),
            validator: (v) => (v ?? '').trim().isEmpty ? (isTamil ? 'தேவை' : 'Required') : null,
          ),

          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: contactCtrl,
                  decoration: _fieldDecoration(
                    label: isTamil ? 'தொடர்பு நபர்' : 'Contact Person',
                    icon: Icons.person_outline_rounded,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: TextField(
                  controller: phoneCtrl,
                  keyboardType: TextInputType.phone,
                  decoration: _fieldDecoration(
                    label: isTamil ? 'தொலைபேசி' : 'Phone',
                    icon: Icons.phone_outlined,
                  ),
                ),
              ),
            ],
          ),

          if (validKey == null) ...[
            const SizedBox(height: 8),
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              dense: true,
              controlAffinity: ListTileControlAffinity.leading,
              title: Text(
                isTamil ? 'இவரை வாடிக்கையாளர்களில் சேமி' : 'Save customer for future trips',
                style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
              ),
              value: saveToDir,
              onChanged: (v) => onSaveToDirChanged(v ?? false),
            ),
          ],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scope = AppStringsScope.of(context);
    final s = scope.strings;
    final store = scope.store;
    final isTamil = s.isTamil;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return AnimatedBuilder(
      animation: store,
      builder: (context, _) => Scaffold(
        appBar: AppBar(
          title: Text(
            _isEditing
                ? (isTamil
                    ? 'பயணம் திருத்து (${widget.editingTrip!.tripCode})'
                    : 'Edit Trip (${widget.editingTrip!.tripCode})')
                : s.navAddTrip,
            style: const TextStyle(fontWeight: FontWeight.w800),
          ),
          actions: [
            Padding(
              padding: const EdgeInsets.only(right: 12),
              child: Icon(
                store.isOnline ? Icons.cloud_done_outlined : Icons.cloud_off_rounded,
                size: 20,
                color: store.isOnline ? AppColors.tealAccent : AppColors.warning,
              ),
            ),
          ],
        ),
        body: Form(
          key: _formKey,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 32),
            children: [
              // STEP 1: Trip Info
              _sectionCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _sectionHeader(
                      step: '1',
                      title: isTamil ? 'பயண விவரம்' : 'Trip Info',
                      subtitle: isTamil ? 'தேதி மற்றும் பயண வகையைத் தேர்ந்தெடுக்கவும்' : 'Select date and transport type',
                      icon: Icons.event_note_rounded,
                      color: AppColors.primaryBlue,
                    ),
                    const SizedBox(height: 16),
                    InkWell(
                      onTap: _pickDate,
                      borderRadius: BorderRadius.circular(12),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
                        decoration: BoxDecoration(
                          color: AppColors.cyanAccent.withValues(alpha: isDark ? 0.14 : 0.1),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: AppColors.cyanAccent.withValues(alpha: 0.45)),
                        ),
                        child: Row(
                          children: [
                            const Icon(Icons.today_rounded, size: 20, color: AppColors.cyanAccent),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                '${isTamil ? 'பயண தேதி' : 'Trip Date'}: ${_formatDate(_tripDate)}',
                                style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800),
                              ),
                            ),
                            Text(
                              isTamil ? 'மாற்று' : 'Change',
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
                    const SizedBox(height: 14),
                    DropdownButtonFormField<TripCategory>(
                      initialValue: _category,
                      isExpanded: true,
                      decoration: _fieldDecoration(
                        label: isTamil ? 'பயண வகை' : 'Trip Category',
                        icon: Icons.category_outlined,
                      ),
                      items: TripCategory.values
                          .map((c) => DropdownMenuItem(value: c, child: Text(c.labelLocalized(isTamil))))
                          .toList(),
                      onChanged: (v) {
                        if (v != null) setState(() => _category = v);
                      },
                    ),
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        Expanded(
                          child: InkWell(
                            onTap: _pickStartTime,
                            borderRadius: BorderRadius.circular(12),
                            child: InputDecorator(
                              decoration: _fieldDecoration(
                                label: isTamil ? 'தொடக்க நேரம்' : 'Start Time',
                                icon: Icons.play_circle_outline_rounded,
                              ),
                              child: Text(
                                _startTime != null
                                    ? _formatTime(_startTime!)
                                    : (isTamil ? 'தேர்ந்தெடு' : 'Select'),
                                style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: InkWell(
                            onTap: _pickEndTime,
                            borderRadius: BorderRadius.circular(12),
                            child: InputDecorator(
                              decoration: _fieldDecoration(
                                label: isTamil ? 'முடிவு நேரம்' : 'End Time',
                                icon: Icons.stop_circle_outlined,
                              ),
                              child: Text(
                                _endTime != null
                                    ? _formatTime(_endTime!)
                                    : (isTamil ? 'தேர்ந்தெடு' : 'Select'),
                                style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                    if (_durationMinutes != null) ...[
                      const SizedBox(height: 10),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                        decoration: BoxDecoration(
                          color: AppColors.tealAccent.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: AppColors.tealAccent.withValues(alpha: 0.4)),
                        ),
                        child: Row(
                          children: [
                            const Icon(Icons.timer_outlined, size: 18, color: AppColors.tealAccent),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                isTamil
                                    ? 'மொத்த பயண நேரம்: ${_formatDuration(_durationMinutes!, isTamil: true)}'
                                    : 'Calculated Duration: ${_formatDuration(_durationMinutes!, isTamil: false)}',
                                style: const TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w800,
                                  color: AppColors.tealAccent,
                                ),
                              ),
                            ),
                            IconButton(
                              visualDensity: VisualDensity.compact,
                              padding: EdgeInsets.zero,
                              constraints: const BoxConstraints(),
                              onPressed: () => setState(() {
                                _startTime = null;
                                _endTime = null;
                              }),
                              icon: const Icon(Icons.close_rounded, size: 16),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 16),

              // STEP 2: Pickup
              _buildLocationCard(
                step: '2',
                title: isTamil ? 'ஏற்றுமிடம் (Pickup)' : 'Pickup Details',
                subtitle: isTamil ? 'பயணம் தொடங்கும் இடம்' : 'Starting location & contact',
                accentColor: const Color(0xFF059669),
                headerIcon: Icons.trip_origin_rounded,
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
                isTamil: isTamil,
              ),
              const SizedBox(height: 16),

              // STEP 3: Destination
              _buildLocationCard(
                step: '3',
                title: isTamil ? 'இறக்குமிடம் (Destination)' : 'Destination Details',
                subtitle: isTamil ? 'சரக்கு சேரும் இடம்' : 'Drop-off location & contact',
                accentColor: const Color(0xFFEA580C),
                headerIcon: Icons.location_on_rounded,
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
                isTamil: isTamil,
              ),
              const SizedBox(height: 16),

              // STEP 4: Goods Items
              _sectionCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _sectionHeader(
                      step: '4',
                      title: isTamil ? 'சரக்குகள் (${_goodsRows.length})' : 'Goods Items (${_goodsRows.length})',
                      subtitle: isTamil ? 'கொண்டு செல்லும் பொருட்கள்' : 'Add one or more loaded items',
                      icon: Icons.inventory_2_rounded,
                      color: const Color(0xFF7C3AED),
                      trailing: FilledButton.tonalIcon(
                        onPressed: () => setState(() => _goodsRows.add(_DraftGoodsRow())),
                        style: FilledButton.styleFrom(visualDensity: VisualDensity.compact),
                        icon: const Icon(Icons.add_rounded, size: 17),
                        label: Text(isTamil ? 'சேர்' : 'Add', style: const TextStyle(fontSize: 12)),
                      ),
                    ),
                    const SizedBox(height: 14),
                    ..._goodsRows.asMap().entries.map((entry) {
                      final idx = entry.key;
                      final row = entry.value;
                      return Container(
                        margin: EdgeInsets.only(bottom: idx == _goodsRows.length - 1 ? 0 : 12),
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: isDark ? Colors.white.withValues(alpha: 0.04) : const Color(0xFFF8FAFC),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: isDark ? Colors.white12 : const Color(0xFFE2E8F0),
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  isTamil ? 'பொருள் #${idx + 1}' : 'Item #${idx + 1}',
                                  style: const TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w800,
                                    color: Color(0xFF7C3AED),
                                  ),
                                ),
                                if (_goodsRows.length > 1)
                                  InkWell(
                                    onTap: () => setState(() {
                                      row.dispose();
                                      _goodsRows.removeAt(idx);
                                    }),
                                    child: const Icon(Icons.delete_outline_rounded, size: 19, color: AppColors.danger),
                                  ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            TextField(
                              controller: row.nameCtrl,
                              decoration: _fieldDecoration(
                                label: isTamil ? 'சரக்கு பெயர் *' : 'Item Name *',
                                hint: isTamil ? 'எ.கா: இரும்பு பாகங்கள்' : 'e.g. Steel rods',
                              ),
                            ),
                            const SizedBox(height: 12),
                            Row(
                              children: [
                                Expanded(
                                  child: TextField(
                                    controller: row.qtyCtrl,
                                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                                    decoration: _fieldDecoration(label: isTamil ? 'அளவு' : 'Qty'),
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: DropdownButtonFormField<String>(
                                    initialValue: row.unit,
                                    decoration: _fieldDecoration(label: isTamil ? 'அலகு' : 'Unit'),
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
                      );
                    }),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              // STEP 5: Distance, Status & Fare
              _sectionCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _sectionHeader(
                      step: '5',
                      title: isTamil ? 'தூரம் & வாடகை' : 'Distance & Fare',
                      subtitle: isTamil ? 'தொகை மற்றும் பயண நிலையை உள்ளிடவும்' : 'Trip distance, status & charges',
                      icon: Icons.currency_rupee_rounded,
                      color: const Color(0xFFD97706),
                    ),
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        Expanded(
                          child: TextFormField(
                            controller: _distanceCtrl,
                            keyboardType: const TextInputType.numberWithOptions(decimal: true),
                            decoration: _fieldDecoration(
                              label: isTamil ? 'தூரம் (கி.மீ)' : 'Distance (km)',
                              icon: Icons.route_rounded,
                            ),
                            validator: (v) {
                              final n = double.tryParse((v ?? '').trim());
                              if (n == null || n < 0) return isTamil ? '0 அல்லது மேல் உள்ளிடவும்' : 'Enter >= 0';
                              return null;
                            },
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: DropdownButtonFormField<TripStatus>(
                            initialValue: _status,
                            isExpanded: true,
                            decoration: _fieldDecoration(label: isTamil ? 'நிலை' : 'Status'),
                            items: TripStatus.values
                                .map((st) => DropdownMenuItem(value: st, child: Text(st.labelLocalized(isTamil))))
                                .toList(),
                            onChanged: (v) {
                              if (v != null) setState(() => _status = v);
                            },
                          ),
                        ),
                      ],
                    ),
                    if (_status == TripStatus.planned) ...[
                      const SizedBox(height: 14),
                      InkWell(
                        onTap: _pickPlannedTime,
                        borderRadius: BorderRadius.circular(12),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
                          decoration: BoxDecoration(
                            color: AppColors.warning.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: AppColors.warning.withValues(alpha: 0.5)),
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
                                      '${isTamil ? 'திட்டமிட்ட நேரம்' : 'Planned Time'}: ${_formatTime(_plannedTime)}',
                                      style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      isTamil
                                          ? 'பயணத்திற்கு 1 மணி நேரத்திற்கு முன்பு நினைவூட்டப்படும்'
                                          : 'Reminder triggers 1 hour before trip start',
                                      style: const TextStyle(fontSize: 11, color: AppColors.secondaryText),
                                    ),
                                  ],
                                ),
                              ),
                              Text(
                                isTamil ? 'மாற்று' : 'Change',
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
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        Expanded(
                          child: TextFormField(
                            controller: _baseChargeCtrl,
                            keyboardType: const TextInputType.numberWithOptions(decimal: true),
                            onChanged: (_) => setState(() {}),
                            decoration: _fieldDecoration(
                              label: isTamil ? 'வாடகை (₹)' : 'Base Charge (₹)',
                            ),
                            validator: (v) {
                              final n = double.tryParse((v ?? '').trim());
                              if (n == null || n < 0) return isTamil ? 'தவறான தொகை' : 'Invalid ₹';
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
                            decoration: _fieldDecoration(
                              label: isTamil ? 'கூடுதல் (₹)' : 'Extra Charge (₹)',
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          colors: [Color(0xFF071A3D), Color(0xFF1D4ED8)],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            isTamil ? 'மொத்த பயண வருவாய்' : 'Total Trip Revenue',
                            style: const TextStyle(color: Colors.white70, fontSize: 13.5, fontWeight: FontWeight.w600),
                          ),
                          Text(
                            '₹${_computedTotal.toStringAsFixed(0)}',
                            style: const TextStyle(
                              fontSize: 23,
                              fontWeight: FontWeight.w900,
                              color: Colors.white,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                    TextField(
                      controller: _notesCtrl,
                      maxLines: 2,
                      decoration: _fieldDecoration(
                        label: isTamil ? 'குறிப்புகள் (விருப்பம்)' : 'Notes (optional)',
                        icon: Icons.note_alt_outlined,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 22),

              // Save Button
              SizedBox(
                width: double.infinity,
                height: 54,
                child: ElevatedButton.icon(
                  onPressed: () => _save(store, s),
                  style: ElevatedButton.styleFrom(
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                  ),
                  icon: const Icon(Icons.save_rounded, size: 22),
                  label: Text(
                    _isEditing
                        ? (isTamil ? 'மாற்றங்களைச் சேமி' : 'Update Trip')
                        : s.saveTrip,
                    style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
