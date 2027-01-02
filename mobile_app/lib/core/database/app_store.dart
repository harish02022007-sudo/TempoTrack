import 'dart:convert';
import 'dart:math';
import 'package:flutter/foundation.dart';
import '../models/business_models.dart';
import '../services/api_client.dart';
import '../services/supabase_service.dart';

/// Generates RFC 4122 v4 UUIDs offline with zero external package overhead.
String generateUuidV4() {
  final rng = Random.secure();
  final bytes = List<int>.generate(16, (_) => rng.nextInt(256));
  bytes[6] = (bytes[6] & 0x0f) | 0x40;
  bytes[8] = (bytes[8] & 0x3f) | 0x80;
  String hex(int b) => b.toRadixString(16).padLeft(2, '0');
  final h = bytes.map(hex).toList();
  return '${h[0]}${h[1]}${h[2]}${h[3]}-'
      '${h[4]}${h[5]}-'
      '${h[6]}${h[7]}-'
      '${h[8]}${h[9]}-'
      '${h[10]}${h[11]}${h[12]}${h[13]}${h[14]}${h[15]}';
}

const List<String> kExpenseCategories = [
  'Vehicle Servicing',
  'Engine Oil',
  'Tyre Replacement',
  'Repairs',
  'Spare Parts',
  'Insurance',
  'Permits & Tolls',
  'Washing',
  'Other',
];

String expenseCategoryLocalized(String category, bool isTamil) => !isTamil
    ? category
    : switch (category) {
        'Vehicle Servicing' => 'வாகன சர்வீசிங்',
        'Engine Oil' => 'இன்ஜின் ஆயில்',
        'Tyre Replacement' => 'டயர் மாற்றம்',
        'Repairs' => 'பழுது நீக்கம்',
        'Spare Parts' => 'உதிரி பாகங்கள்',
        'Insurance' => 'காப்பீடு',
        'Permits & Tolls' => 'அனுமதி & சுங்கக் கட்டணம்',
        'Washing' => 'வாகன கழுவல்',
        'Other' => 'மற்றவை',
        _ => category,
      };

const Set<String> kMaintenanceCategories = {
  'Vehicle Servicing',
  'Engine Oil',
  'Tyre Replacement',
  'Repairs',
  'Spare Parts',
};

/// Offline-first local repository implementing:
///   - UUID-keyed records safe for offline creation
///   - Outbox sync queue with idempotent retry & conflict preservation
///   - Exact same financial rules as Supabase PostgreSQL functions
///
/// Mirrors the Supabase schema identically so swapping in the Drift SQLite
/// adapter + Supabase Flutter client requires zero UI changes.
class AppStore extends ChangeNotifier {
  bool _isOnline = true;
  bool _isSyncing = false;
  String _userRole = 'driver'; // V1 active roles: 'driver' | 'main_admin'
  String _vehicleNumber = '';
  String _driverName = '';
  DateTime? _lastSyncedAt;
  int _tripCounter = 0;

  final List<CompanyRecord> _companies = [];
  final List<CustomerRecord> _customers = [];
  final List<TripRecord> _trips = [];
  final List<PaymentRecord> _payments = [];
  final List<FuelRecord> _fuelRecords = [];
  final List<ExpenseRecord> _expenses = [];
  final List<SyncOutboxItem> _outbox = [];
  final List<SyncConflict> _conflicts = [];
  final List<SyncLogEntry> _syncLogs = [];
  bool _simulateSyncFailure = false;

  /// Clean production-ready constructor — zero hardcoded sample/demo data.
  AppStore();

  /// Creates an empty store ready to hydrate from persisted snapshot JSON.
  AppStore.empty();

  // ---- Getters ----
  bool get isOnline => _isOnline;
  bool get isSyncing => _isSyncing;
  String get userRole => _userRole;
  bool get isDriver => _userRole == 'driver';
  String get vehicleNumber => _vehicleNumber;
  String get driverName => _driverName;
  DateTime? get lastSyncedAt => _lastSyncedAt;

  void setDriverName(String value, {bool notify = true}) {
    final normalized = value.trim();
    if (_driverName == normalized) return;
    _driverName = normalized;
    if (notify) notifyListeners();
  }

  void setVehicleNumber(String value, {bool notify = true}) {
    final normalized = value.trim().toUpperCase().replaceAll(RegExp(r'\s+'), ' ');
    if (_vehicleNumber == normalized) return;
    _vehicleNumber = normalized;
    if (notify) notifyListeners();
  }

  void setUserRole(String role) {
    _userRole = role == 'main_admin' ? 'main_admin' : 'driver';
    notifyListeners();
  }
  int get pendingSyncCount => _outbox.length;
  int get conflictCount => _conflicts.length;
  bool get simulateSyncFailure => _simulateSyncFailure;

  List<CompanyRecord> get companies => List.unmodifiable(_companies);
  List<CustomerRecord> get customers =>
      List.unmodifiable(_customers.where((c) => c.deletedAt == null));
  List<TripRecord> get trips =>
      List.unmodifiable(_trips.where((t) => t.deletedAt == null));
  List<TripRecord> get allTripsIncludingDeleted => List.unmodifiable(_trips);
  List<PaymentRecord> get payments => List.unmodifiable(_payments);
  List<FuelRecord> get fuelRecords => List.unmodifiable(_fuelRecords);
  List<ExpenseRecord> get expenses => List.unmodifiable(_expenses);
  List<SyncOutboxItem> get outbox => List.unmodifiable(_outbox);
  List<SyncConflict> get conflicts => List.unmodifiable(_conflicts);
  List<SyncLogEntry> get syncLogs => List.unmodifiable(_syncLogs);

  // ---- Computed Financial Queries (match PostgreSQL RPC rules) ----
  double paidForTrip(String tripId) => _payments
      .where((p) => p.tripId == tripId)
      .fold(0.0, (sum, p) => sum + p.amount);

  double balanceForTrip(TripRecord trip) {
    if (trip.status == TripStatus.cancelled) return 0;
    final remaining = trip.totalRevenue - paidForTrip(trip.id);
    return remaining < 0 ? 0 : remaining;
  }

  bool _tripMatchesCompany(TripRecord t, CompanyRecord c) {
    final norm = c.name.trim().toLowerCase();
    if (t.pickupCompanyId == c.id || t.destinationCompanyId == c.id) return true;
    if (norm.isEmpty) return false;
    return t.pickupCompanyName.trim().toLowerCase() == norm ||
        t.destinationCompanyName.trim().toLowerCase() == norm;
  }

  List<TripRecord> tripsForCompany(
    CompanyRecord company, {
    DateTime? startDate,
    DateTime? endDate,
  }) {
    final start = startDate != null
        ? DateTime(startDate.year, startDate.month, startDate.day)
        : null;
    final end = endDate != null
        ? DateTime(endDate.year, endDate.month, endDate.day, 23, 59, 59)
        : null;

    return _trips.where((t) {
      if (t.deletedAt != null) return false;
      if (!_tripMatchesCompany(t, company)) return false;
      if (start != null && t.tripDate.isBefore(start)) return false;
      if (end != null && t.tripDate.isAfter(end)) return false;
      return true;
    }).toList()
      ..sort((a, b) => a.tripDate.compareTo(b.tripDate));
  }

  List<PaymentRecord> paymentsForCompany(
    CompanyRecord company, {
    DateTime? startDate,
    DateTime? endDate,
  }) {
    final norm = company.name.trim().toLowerCase();
    final matchedTripIds = _trips
        .where((t) => t.deletedAt == null && _tripMatchesCompany(t, company))
        .map((t) => t.id)
        .toSet();
    final start = startDate != null
        ? DateTime(startDate.year, startDate.month, startDate.day)
        : null;
    final end = endDate != null
        ? DateTime(endDate.year, endDate.month, endDate.day, 23, 59, 59)
        : null;

    return _payments.where((p) {
      final matches = p.companyId == company.id ||
          matchedTripIds.contains(p.tripId) ||
          (norm.isNotEmpty && p.companyName.trim().toLowerCase() == norm);
      if (!matches) return false;
      if (start != null && p.paymentDate.isBefore(start)) return false;
      if (end != null && p.paymentDate.isAfter(end)) return false;
      return true;
    }).toList()
      ..sort((a, b) => a.paymentDate.compareTo(b.paymentDate));
  }

  double pendingForCompany(String companyId) {
    final comp = _companies.where((c) => c.id == companyId).firstOrNull;
    if (comp == null) {
      final billed = _trips
          .where((t) =>
              t.deletedAt == null &&
              t.status != TripStatus.cancelled &&
              t.pickupCompanyId == companyId)
          .fold(0.0, (sum, t) => sum + t.totalRevenue);
      final paid = _payments
          .where((p) => p.companyId == companyId)
          .fold(0.0, (sum, p) => sum + p.amount);
      final bal = billed - paid;
      return bal < 0 ? 0 : bal;
    }

    final matchedTrips = tripsForCompany(comp)
        .where((t) => t.status != TripStatus.cancelled)
        .toList();
    final billed = matchedTrips.fold(0.0, (sum, t) => sum + t.totalRevenue);
    final paid = matchedTrips.fold(0.0, (sum, t) => sum + paidForTrip(t.id));
    final bal = billed - paid;
    return bal < 0 ? 0 : bal;
  }

  bool _isSameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  List<TripRecord> get todayTrips {
    final today = DateTime.now();
    return trips.where((t) => _isSameDay(t.tripDate, today)).toList();
  }

  double get todayDistanceKm =>
      todayTrips.fold(0.0, (sum, t) => sum + t.distanceKm);

  double get todayRevenue => todayTrips
      .where((t) => t.status != TripStatus.cancelled)
      .fold(0.0, (sum, t) => sum + t.totalRevenue);

  double get todayCollected {
    final today = DateTime.now();
    return _payments
        .where((p) => _isSameDay(p.paymentDate, today))
        .fold(0.0, (sum, p) => sum + p.amount);
  }

  double get totalOutstandingBalance => trips
      .where((t) => t.status == TripStatus.completed)
      .fold(0.0, (sum, t) => sum + balanceForTrip(t));

  FinancialSnapshot computeFinancialSnapshot({
    required DateTime startDate,
    required DateTime endDate,
  }) {
    final start = DateTime(startDate.year, startDate.month, startDate.day);
    final end = DateTime(endDate.year, endDate.month, endDate.day, 23, 59, 59);

    bool inRange(DateTime d) => !d.isBefore(start) && !d.isAfter(end);

    final completed = trips
        .where((t) => t.status == TripStatus.completed && inRange(t.tripDate))
        .toList();

    final revEarned = completed.fold(0.0, (s, t) => s + t.totalRevenue);
    final km = completed.fold(0.0, (s, t) => s + t.distanceKm);
    final cashCollected = _payments
        .where((p) => inRange(p.paymentDate))
        .fold(0.0, (s, p) => s + p.amount);

    final outstanding = trips
        .where((t) => t.status == TripStatus.completed && !t.tripDate.isAfter(end))
        .fold(0.0, (sum, t) {
      final paidUpToEnd = _payments
          .where((p) => p.tripId == t.id && !p.paymentDate.isAfter(end))
          .fold(0.0, (ps, p) => ps + p.amount);
      return sum + (t.totalRevenue - paidUpToEnd);
    });

    final diesel = _fuelRecords
        .where((f) => inRange(f.purchaseDate))
        .fold(0.0, (s, f) => s + f.totalAmount);

    final maint = _expenses
        .where((e) =>
            inRange(e.expenseDate) && kMaintenanceCategories.contains(e.category))
        .fold(0.0, (s, e) => s + e.amount);

    final other = _expenses
        .where((e) =>
            inRange(e.expenseDate) && !kMaintenanceCategories.contains(e.category))
        .fold(0.0, (s, e) => s + e.amount);

    return FinancialSnapshot(
      completedTrips: completed.length,
      distanceKm: km,
      revenueEarned: revEarned,
      cashCollected: cashCollected,
      outstandingBalance: outstanding < 0 ? 0 : outstanding,
      dieselPurchases: diesel,
      maintenanceExpenses: maint,
      otherExpenses: other,
    );
  }

  // ---- Offline-First Mutations (always write locally + enqueue Outbox) ----
  CompanyRecord addCompany({
    required String name,
    required String contactPerson,
    required String phone,
    required String location,
  }) {
    final trimmed = name.trim();
    if (trimmed.length < 2) {
      throw ArgumentError('Company name must be at least 2 characters.');
    }
    final duplicate = _companies.any(
      (c) => c.name.trim().toLowerCase() == trimmed.toLowerCase(),
    );
    if (duplicate) {
      throw ArgumentError('A company with this name already exists.');
    }

    final record = CompanyRecord(
      id: generateUuidV4(),
      name: trimmed,
      contactPerson: contactPerson.trim(),
      phone: phone.trim(),
      location: location.trim(),
      syncStatus: SyncStatus.pending,
    );
    _companies.insert(0, record);
    _enqueue('company', record.id, 'UPSERT', record.name);
    notifyListeners();
    return record;
  }

  // ---- Saved Customer Directory (driver-owned, soft-delete safe) ----
  CustomerRecord? findDuplicateCustomer(String name, String phone) {
    final n = name.trim().toLowerCase();
    final p = phone.trim();
    for (final c in _customers.where((x) => x.deletedAt == null)) {
      if (c.customerName.trim().toLowerCase() == n ||
          (p.isNotEmpty && c.phone.trim() == p)) {
        return c;
      }
    }
    return null;
  }

  CustomerRecord addCustomer({
    required CustomerType customerType,
    required String customerName,
    String phone = '',
    String address = '',
    String notes = '',
  }) {
    final trimmed = customerName.trim();
    if (trimmed.length < 2) {
      throw ArgumentError('Customer name must be at least 2 characters.');
    }
    final record = CustomerRecord(
      id: generateUuidV4(),
      customerType: customerType,
      customerName: trimmed,
      phone: phone.trim(),
      address: address.trim(),
      notes: notes.trim(),
      syncStatus: SyncStatus.pending,
    );
    _customers.insert(0, record);
    _enqueue('customer', record.id, 'UPSERT', record.customerName);
    notifyListeners();
    return record;
  }

  void softDeleteCustomer(String customerId) {
    final idx = _customers.indexWhere((c) => c.id == customerId && c.deletedAt == null);
    if (idx == -1) return;
    _customers[idx] = _customers[idx].copyWith(
      deletedAt: DateTime.now(),
      syncStatus: SyncStatus.pending,
    );
    _enqueue('customer', customerId, 'SOFT_DELETE', _customers[idx].customerName);
    notifyListeners();
  }

  String _nextTripCode(int year) {
    final prefix = 'TRP-$year-';
    final existing = <String>{};
    var maxNum = _tripCounter;
    for (final t in _trips) {
      final upper = t.tripCode.trim().toUpperCase();
      existing.add(upper);
      if (upper.startsWith(prefix)) {
        final parsed = int.tryParse(upper.substring(prefix.length));
        if (parsed != null && parsed > maxNum) {
          maxNum = parsed;
        }
      }
    }
    var seq = maxNum + 1;
    var code = '$prefix${seq.toString().padLeft(3, '0')}';
    while (existing.contains(code.toUpperCase())) {
      seq++;
      code = '$prefix${seq.toString().padLeft(3, '0')}';
    }
    _tripCounter = seq;
    return code;
  }

  TripRecord addFlexibleTrip({
    required DateTime tripDate,
    DateTime? plannedAt,
    TripCategory tripCategory = TripCategory.industrialGoods,
    required LocationType pickupLocationType,
    String? pickupCustomerId,
    required String pickupLocationName,
    String pickupAddress = '',
    String pickupContactName = '',
    String pickupPhone = '',
    required LocationType destinationLocationType,
    String? destinationCustomerId,
    required String destinationLocationName,
    String destinationAddress = '',
    String destinationContactName = '',
    String destinationPhone = '',
    required List<TripItem> items,
    required double distanceKm,
    required double baseCharge,
    double additionalCharge = 0,
    TripStatus status = TripStatus.completed,
    String notes = '',
  }) {
    if (pickupLocationName.trim().isEmpty || destinationLocationName.trim().isEmpty) {
      throw ArgumentError('Pickup and destination location names are required.');
    }
    if (items.isEmpty) {
      throw ArgumentError('Add at least one goods item.');
    }
    if (distanceKm < 0 || baseCharge < 0 || additionalCharge < 0) {
      throw ArgumentError('Distance and charges cannot be negative.');
    }

    final code = _nextTripCode(tripDate.year);
    final record = TripRecord(
      id: generateUuidV4(),
      tripCode: code,
      tripDate: tripDate,
      plannedAt: plannedAt,
      tripCategory: tripCategory,
      pickupCompanyId: pickupCustomerId ?? '',
      pickupCompanyName: pickupLocationName.trim(),
      pickupLocationType: pickupLocationType,
      pickupCustomerId: pickupCustomerId,
      pickupAddress: pickupAddress.trim(),
      pickupContactName: pickupContactName.trim(),
      pickupPhone: pickupPhone.trim(),
      destinationCompanyId: destinationCustomerId ?? '',
      destinationCompanyName: destinationLocationName.trim(),
      destinationLocationType: destinationLocationType,
      destinationCustomerId: destinationCustomerId,
      destinationAddress: destinationAddress.trim(),
      destinationContactName: destinationContactName.trim(),
      destinationPhone: destinationPhone.trim(),
      items: List.unmodifiable(items),
      distanceKm: distanceKm,
      baseCharge: baseCharge,
      additionalCharge: additionalCharge,
      status: status,
      notes: notes.trim(),
      syncStatus: SyncStatus.pending,
      updatedAt: DateTime.now(),
    );
    _trips.insert(0, record);
    _enqueue('trip', record.id, 'UPSERT', '$code (₹${record.totalRevenue.toStringAsFixed(0)})');
    notifyListeners();
    return record;
  }

  TripRecord addTrip({
    required DateTime tripDate,
    required CompanyRecord pickupCompany,
    required CompanyRecord destinationCompany,
    required List<TripItem> items,
    required double distanceKm,
    required double baseCharge,
    double additionalCharge = 0,
    TripStatus status = TripStatus.completed,
    String notes = '',
  }) {
    if (items.isEmpty) {
      throw ArgumentError('Add at least one goods item.');
    }
    if (distanceKm < 0 || baseCharge < 0 || additionalCharge < 0) {
      throw ArgumentError('Distance and charges cannot be negative.');
    }

    final code = _nextTripCode(tripDate.year);
    final record = TripRecord(
      id: generateUuidV4(),
      tripCode: code,
      tripDate: tripDate,
      pickupCompanyId: pickupCompany.id,
      pickupCompanyName: pickupCompany.name,
      destinationCompanyId: destinationCompany.id,
      destinationCompanyName: destinationCompany.name,
      items: List.unmodifiable(items),
      distanceKm: distanceKm,
      baseCharge: baseCharge,
      additionalCharge: additionalCharge,
      status: status,
      notes: notes.trim(),
      syncStatus: SyncStatus.pending,
      updatedAt: DateTime.now(),
    );
    _trips.insert(0, record);
    _enqueue(
      'trip',
      record.id,
      'UPSERT',
      '$code (â‚¹${record.totalRevenue.toStringAsFixed(0)})',
    );
    notifyListeners();
    return record;
  }

  void updateTripStatus(String tripId, TripStatus newStatus) {
    final idx = _trips.indexWhere((t) => t.id == tripId);
    if (idx == -1) return;
    final current = _trips[idx];
    // PostgreSQL owns record versions; preserve the base version until server ack.
    final updated = current.copyWith(
      status: newStatus,
      syncStatus: SyncStatus.pending,
      updatedAt: DateTime.now(),
    );
    _trips[idx] = updated;
    _enqueue('trip', updated.id, 'UPSERT', '${updated.tripCode} → ${newStatus.label}');
    notifyListeners();
  }

  /// Updates an existing trip's editable fields while preserving its server-owned
  /// version and trip code. Queues a fresh outbox upsert.
  TripRecord updateTrip({
    required String tripId,
    required DateTime tripDate,
    DateTime? plannedAt,
    required TripCategory tripCategory,
    required TripStatus status,
    LocationType? pickupLocationType,
    String? pickupCustomerId,
    String? pickupCompanyId,
    required String pickupCompanyName,
    required String pickupAddress,
    required String pickupContactName,
    required String pickupPhone,
    LocationType? destinationLocationType,
    String? destinationCustomerId,
    String? destinationCompanyId,
    required String destinationCompanyName,
    required String destinationAddress,
    required String destinationContactName,
    required String destinationPhone,
    required List<TripItem> items,
    required double distanceKm,
    required double baseCharge,
    required double additionalCharge,
    required String notes,
  }) {
    final idx = _trips.indexWhere((t) => t.id == tripId);
    if (idx == -1) {
      throw ArgumentError('Trip not found.');
    }
    final current = _trips[idx];
    final updated = TripRecord(
      id: current.id,
      tripCode: current.tripCode,
      tripDate: tripDate,
      plannedAt: plannedAt,
      tripCategory: tripCategory,
      pickupCompanyId: pickupCompanyId ?? current.pickupCompanyId,
      pickupCompanyName: pickupCompanyName.trim(),
      pickupLocationType: pickupLocationType ?? current.pickupLocationType,
      pickupCustomerId: pickupCustomerId ?? current.pickupCustomerId,
      pickupAddress: pickupAddress.trim(),
      pickupContactName: pickupContactName.trim(),
      pickupPhone: pickupPhone.trim(),
      destinationCompanyId: destinationCompanyId ?? current.destinationCompanyId,
      destinationCompanyName: destinationCompanyName.trim(),
      destinationLocationType: destinationLocationType ?? current.destinationLocationType,
      destinationCustomerId: destinationCustomerId ?? current.destinationCustomerId,
      destinationAddress: destinationAddress.trim(),
      destinationContactName: destinationContactName.trim(),
      destinationPhone: destinationPhone.trim(),
      items: items,
      distanceKm: distanceKm,
      baseCharge: baseCharge,
      additionalCharge: additionalCharge,
      status: status,
      notes: notes.trim(),
      version: current.version, // Server owns version.
      syncStatus: SyncStatus.pending,
      updatedAt: DateTime.now(),
      deletedAt: current.deletedAt,
    );
    _trips[idx] = updated;
    _enqueue('trip', updated.id, 'UPSERT', '${updated.tripCode} (edited)');
    notifyListeners();
    return updated;
  }

  PaymentRecord addPayment({
    required String tripId,
    required DateTime paymentDate,
    required double amount,
    required PaymentMethod method,
    String referenceNo = '',
  }) {
    if (!isDriver) {
      throw StateError('Forbidden: Only drivers can record payments.');
    }
    if (amount <= 0) {
      throw ArgumentError('Payment amount must be greater than â‚¹0.');
    }
    final trip = _trips.firstWhere(
      (t) => t.id == tripId && t.deletedAt == null,
      orElse: () => throw ArgumentError('Selected trip not found.'),
    );
    if (trip.status == TripStatus.cancelled) {
      throw ArgumentError('Cannot record payment against a Cancelled trip.');
    }
    final remaining = balanceForTrip(trip);
    if (amount > remaining + 0.001) {
      throw ArgumentError(
        'Payment (â‚¹${amount.toStringAsFixed(0)}) exceeds remaining balance (â‚¹${remaining.toStringAsFixed(0)}).',
      );
    }

    final payment = PaymentRecord(
      id: generateUuidV4(),
      tripId: trip.id,
      tripCode: trip.tripCode,
      companyId: trip.pickupCompanyId,
      companyName: trip.pickupCompanyName,
      paymentDate: paymentDate,
      amount: amount,
      method: method,
      referenceNo: referenceNo.trim(),
      syncStatus: SyncStatus.pending,
    );
    _payments.insert(0, payment);
    _enqueue(
      'payment',
      payment.id,
      'UPSERT',
      '${trip.tripCode} — ₹${amount.toStringAsFixed(0)} (${method.label})',
    );
    notifyListeners();
    return payment;
  }

  FuelRecord addFuelRecord({
    required DateTime purchaseDate,
    required String fuelStation,
    required double litres,
    required double pricePerLitre,
    double? odometerReading,
    PaymentMethod method = PaymentMethod.cash,
  }) {
    if (!isDriver) {
      throw StateError('Forbidden: Only drivers can log diesel purchases.');
    }
    if (litres <= 0 || pricePerLitre <= 0) {
      throw ArgumentError('Litres and price per litre must be greater than 0.');
    }
    final record = FuelRecord(
      id: generateUuidV4(),
      purchaseDate: purchaseDate,
      fuelStation: fuelStation.trim(),
      litres: litres,
      pricePerLitre: pricePerLitre,
      odometerReading: odometerReading,
      method: method,
      syncStatus: SyncStatus.pending,
    );
    _fuelRecords.insert(0, record);
    _enqueue(
      'fuel_record',
      record.id,
      'UPSERT',
      '${litres.toStringAsFixed(1)} L — ₹${record.totalAmount.toStringAsFixed(0)}',
    );
    notifyListeners();
    return record;
  }

  ExpenseRecord addExpense({
    required DateTime expenseDate,
    required String category,
    required String description,
    required String vendor,
    required double amount,
    PaymentMethod method = PaymentMethod.cash,
  }) {
    if (!isDriver) {
      throw StateError('Forbidden: Only drivers can log vehicle expenses.');
    }
    if (amount <= 0) {
      throw ArgumentError('Expense amount must be greater than â‚¹0.');
    }
    if (description.trim().length < 2) {
      throw ArgumentError('Please enter a short description.');
    }
    final record = ExpenseRecord(
      id: generateUuidV4(),
      expenseDate: expenseDate,
      category: category,
      description: description.trim(),
      vendor: vendor.trim(),
      amount: amount,
      method: method,
      syncStatus: SyncStatus.pending,
    );
    _expenses.insert(0, record);
    _enqueue(
      'expense',
      record.id,
      'UPSERT',
      '$category — ₹${amount.toStringAsFixed(0)}',
    );
    notifyListeners();
    return record;
  }

  // ---- Safe Soft Delete (blocks deleting trips with valid payments) ----
  void softDeleteTrip(String tripId) {
    final idx = _trips.indexWhere((t) => t.id == tripId && t.deletedAt == null);
    if (idx == -1) return;
    final paid = paidForTrip(tripId);
    if (paid > 0) {
      throw StateError(
        'Cannot delete trip with recorded payments (â‚¹${paid.toStringAsFixed(0)}). Reverse or review payments first.',
      );
    }
    final current = _trips[idx];
    // PostgreSQL owns record versions; preserve the base version until server ack.
    final deleted = current.copyWith(
      deletedAt: DateTime.now(),
      syncStatus: SyncStatus.pending,
      updatedAt: DateTime.now(),
    );
    _trips[idx] = deleted;
    _enqueue('trip', deleted.id, 'SOFT_DELETE', '${deleted.tripCode} (soft deleted)');
    _syncLogs.insert(
      0,
      SyncLogEntry(
        timestamp: DateTime.now(),
        message: 'Soft-deleted ${deleted.tripCode} (record preserved in history).',
      ),
    );
    notifyListeners();
  }

  // ---- Conflict Detection & Explicit Resolution (never silent overwrite) ----
  SyncConflict recordVersionConflict({
    required String entityType,
    required String entityId,
    required int remoteVersion,
    required String remoteSummary,
  }) {
    int localVersion = 1;
    String localSummary = entityId;

    if (entityType == 'trip') {
      final idx = _trips.indexWhere((t) => t.id == entityId);
      if (idx != -1) {
        final t = _trips[idx];
        localVersion = t.version;
        localSummary = '${t.tripCode} â€¢ â‚¹${t.totalRevenue.toStringAsFixed(0)} (v${t.version})';
        _trips[idx] = t.copyWith(syncStatus: SyncStatus.conflict);
      }
    }

    final conflict = SyncConflict(
      id: generateUuidV4(),
      entityType: entityType,
      entityId: entityId,
      localVersion: localVersion,
      remoteVersion: remoteVersion,
      localSummary: localSummary,
      remoteSummary: remoteSummary,
      detectedAt: DateTime.now(),
    );
    _conflicts.insert(0, conflict);
    _syncLogs.insert(
      0,
      SyncLogEntry(
        timestamp: DateTime.now(),
        message: 'Conflict detected for $entityType/$entityId (local v$localVersion vs remote v$remoteVersion). Preserved both versions.',
        isError: true,
      ),
    );
    notifyListeners();
    return conflict;
  }

  void resolveConflict({
    required String conflictId,
    required bool keepLocal,
  }) {
    final idx = _conflicts.indexWhere((c) => c.id == conflictId);
    if (idx == -1) return;
    final conflict = _conflicts.removeAt(idx);
    // Always rebase onto the authoritative server version when keeping local
    // changes so the next OCC-checked upsert matches the server row version.
    final nextVersion = conflict.remoteVersion;
    final nextStatus = keepLocal ? SyncStatus.pending : SyncStatus.synced;

    switch (conflict.entityType) {
      case 'trip':
        final i = _trips.indexWhere((t) => t.id == conflict.entityId);
        if (i != -1) {
          _trips[i] = _trips[i].copyWith(
            version: nextVersion,
            syncStatus: nextStatus,
            updatedAt: DateTime.now(),
          );
        }
      case 'company':
        final i = _companies.indexWhere((c) => c.id == conflict.entityId);
        if (i != -1) {
          _companies[i] = _companies[i].copyWith(
            version: nextVersion,
            syncStatus: nextStatus,
          );
        }
      case 'customer':
        final i = _customers.indexWhere((c) => c.id == conflict.entityId);
        if (i != -1) {
          _customers[i] = _customers[i].copyWith(
            version: nextVersion,
            syncStatus: nextStatus,
          );
        }
      case 'payment':
        final i = _payments.indexWhere((p) => p.id == conflict.entityId);
        if (i != -1) {
          _payments[i] = _payments[i].copyWith(
            version: nextVersion,
            syncStatus: nextStatus,
          );
        }
      case 'fuel_record':
        final i = _fuelRecords.indexWhere((f) => f.id == conflict.entityId);
        if (i != -1) {
          _fuelRecords[i] = _fuelRecords[i].copyWith(
            version: nextVersion,
            syncStatus: nextStatus,
          );
        }
      case 'expense':
        final i = _expenses.indexWhere((e) => e.id == conflict.entityId);
        if (i != -1) {
          _expenses[i] = _expenses[i].copyWith(
            version: nextVersion,
            syncStatus: nextStatus,
          );
        }
    }

    if (keepLocal) {
      _enqueue(conflict.entityType, conflict.entityId, 'UPSERT',
          'Conflict resolved (kept local): ${conflict.localSummary}');
    } else {
      _outbox.removeWhere(
        (o) => o.entityType == conflict.entityType && o.entityId == conflict.entityId,
      );
    }
    _syncLogs.insert(
      0,
      SyncLogEntry(
        timestamp: DateTime.now(),
        message: 'Conflict ${conflict.id} resolved (${keepLocal ? 'kept local' : 'accepted remote'}).',
      ),
    );
    notifyListeners();
  }

  void resetForAccount() {
    _tripCounter = 0;
    _vehicleNumber = '';
    _driverName = '';
    _lastSyncedAt = null;
    _companies.clear();
    _customers.clear();
    _trips.clear();
    _payments.clear();
    _fuelRecords.clear();
    _expenses.clear();
    _outbox.clear();
    _conflicts.clear();
    _syncLogs.clear();
    notifyListeners();
  }

  // ---- App Restart Snapshot Persistence (JSON-serializable) ----
  String exportSnapshotJson() {
    final payload = {
      'tripCounter': _tripCounter,
      'vehicleNumber': _vehicleNumber,
      'driverName': _driverName,
      'lastSyncedAt': _lastSyncedAt?.toIso8601String(),
      'companies': _companies
          .map((c) => {
                'id': c.id,
                'name': c.name,
                'contactPerson': c.contactPerson,
                'phone': c.phone,
                'location': c.location,
                'version': c.version,
                'syncStatus': c.syncStatus.name,
                'deletedAt': c.deletedAt?.toIso8601String(),
              })
          .toList(),
      'customers': _customers
          .map((c) => {
                'id': c.id,
                'customerType': c.customerType.name,
                'customerName': c.customerName,
                'phone': c.phone,
                'address': c.address,
                'notes': c.notes,
                'version': c.version,
                'syncStatus': c.syncStatus.name,
                'deletedAt': c.deletedAt?.toIso8601String(),
              })
          .toList(),
      'trips': _trips
          .map((t) => {
                'id': t.id,
                'tripCode': t.tripCode,
                'tripDate': t.tripDate.toIso8601String(),
                'plannedAt': t.plannedAt?.toIso8601String(),
                'tripCategory': t.tripCategory.name,
                'pickupCompanyId': t.pickupCompanyId,
                'pickupCompanyName': t.pickupCompanyName,
                'pickupLocationType': t.pickupLocationType.name,
                'pickupCustomerId': t.pickupCustomerId,
                'pickupAddress': t.pickupAddress,
                'pickupContactName': t.pickupContactName,
                'pickupPhone': t.pickupPhone,
                'destinationCompanyId': t.destinationCompanyId,
                'destinationCompanyName': t.destinationCompanyName,
                'destinationLocationType': t.destinationLocationType.name,
                'destinationCustomerId': t.destinationCustomerId,
                'destinationAddress': t.destinationAddress,
                'destinationContactName': t.destinationContactName,
                'destinationPhone': t.destinationPhone,
                'items': t.items.map((i) => i.toJson()).toList(),
                'distanceKm': t.distanceKm,
                'baseCharge': t.baseCharge,
                'additionalCharge': t.additionalCharge,
                'status': t.status.name,
                'notes': t.notes,
                'version': t.version,
                'syncStatus': t.syncStatus.name,
                'updatedAt': t.updatedAt.toIso8601String(),
                'deletedAt': t.deletedAt?.toIso8601String(),
              })
          .toList(),
      'payments': _payments
          .map((p) => {
                'id': p.id,
                'tripId': p.tripId,
                'tripCode': p.tripCode,
                'companyId': p.companyId,
                'companyName': p.companyName,
                'paymentDate': p.paymentDate.toIso8601String(),
                'amount': p.amount,
                'method': p.method.name,
                'referenceNo': p.referenceNo,
                'version': p.version,
                'syncStatus': p.syncStatus.name,
                'deletedAt': p.deletedAt?.toIso8601String(),
              })
          .toList(),
      'fuelRecords': _fuelRecords
          .map((f) => {
                'id': f.id,
                'purchaseDate': f.purchaseDate.toIso8601String(),
                'fuelStation': f.fuelStation,
                'litres': f.litres,
                'pricePerLitre': f.pricePerLitre,
                'odometerReading': f.odometerReading,
                'method': f.method.name,
                'version': f.version,
                'syncStatus': f.syncStatus.name,
                'deletedAt': f.deletedAt?.toIso8601String(),
              })
          .toList(),
      'expenses': _expenses
          .map((e) => {
                'id': e.id,
                'expenseDate': e.expenseDate.toIso8601String(),
                'category': e.category,
                'description': e.description,
                'vendor': e.vendor,
                'amount': e.amount,
                'method': e.method.name,
                'version': e.version,
                'syncStatus': e.syncStatus.name,
                'deletedAt': e.deletedAt?.toIso8601String(),
              })
          .toList(),
      'outbox': _outbox
          .map((o) => {
                'id': o.id,
                'entityType': o.entityType,
                'entityId': o.entityId,
                'operation': o.operation,
                'summary': o.summary,
                'createdAt': o.createdAt.toIso8601String(),
                'retryCount': o.retryCount,
                'lastError': o.lastError,
              })
          .toList(),
      'conflicts': _conflicts
          .map((c) => {
                'id': c.id,
                'entityType': c.entityType,
                'entityId': c.entityId,
                'localVersion': c.localVersion,
                'remoteVersion': c.remoteVersion,
                'localSummary': c.localSummary,
                'remoteSummary': c.remoteSummary,
                'detectedAt': c.detectedAt.toIso8601String(),
              })
          .toList(),
    };
    return jsonEncode(payload);
  }

  void importSnapshotJson(String jsonStr) {
    final map = jsonDecode(jsonStr) as Map<String, dynamic>;
    _tripCounter = (map['tripCounter'] as int?) ?? 0;
    final savedVeh = (map['vehicleNumber'] as String?) ?? '';
    if (savedVeh.trim().isNotEmpty) {
      _vehicleNumber = savedVeh.trim().toUpperCase();
    }
    final savedName = (map['driverName'] as String?) ?? '';
    if (savedName.trim().isNotEmpty) {
      _driverName = savedName.trim();
    }
    final last = map['lastSyncedAt'] as String?;
    _lastSyncedAt = last != null ? DateTime.parse(last) : null;

    _companies
      ..clear()
      ..addAll(((map['companies'] as List<dynamic>?) ?? []).map((raw) {
        final m = raw as Map<String, dynamic>;
        final del = m['deletedAt'] as String?;
        return CompanyRecord(
          id: m['id'] as String,
          name: m['name'] as String,
          contactPerson: m['contactPerson'] as String,
          phone: m['phone'] as String,
          location: m['location'] as String,
          version: (m['version'] as int?) ?? 1,
          syncStatus: SyncStatus.values.byName(m['syncStatus'] as String),
          deletedAt: del != null ? DateTime.parse(del) : null,
        );
      }));

    _customers
      ..clear()
      ..addAll(((map['customers'] as List<dynamic>?) ?? []).map((raw) {
        final m = raw as Map<String, dynamic>;
        final del = m['deletedAt'] as String?;
        return CustomerRecord(
          id: m['id'] as String,
          customerType: CustomerType.values.byName(
            (m['customerType'] as String?) ?? CustomerType.individual.name,
          ),
          customerName: m['customerName'] as String,
          phone: (m['phone'] as String?) ?? '',
          address: (m['address'] as String?) ?? '',
          notes: (m['notes'] as String?) ?? '',
          version: (m['version'] as int?) ?? 1,
          syncStatus: SyncStatus.values.byName(
            (m['syncStatus'] as String?) ?? SyncStatus.pending.name,
          ),
          deletedAt: del != null ? DateTime.parse(del) : null,
        );
      }));

    _trips
      ..clear()
      ..addAll(((map['trips'] as List<dynamic>?) ?? []).map((raw) {
        final m = raw as Map<String, dynamic>;
        final items = ((m['items'] as List<dynamic>?) ?? []).map((ir) {
          final im = ir as Map<String, dynamic>;
          return TripItem(
            id: im['id'] as String,
            itemName: im['item_name'] as String,
            quantity: (im['quantity'] as num).toDouble(),
            unit: im['unit'] as String,
          );
        }).toList();
        final del = m['deletedAt'] as String?;
        final planned = m['plannedAt'] as String?;
        return TripRecord(
          id: m['id'] as String,
          tripCode: m['tripCode'] as String,
          tripDate: DateTime.parse(m['tripDate'] as String),
          plannedAt: planned != null ? DateTime.parse(planned) : null,
          tripCategory: TripCategory.values.byName(
            (m['tripCategory'] as String?) ?? TripCategory.industrialGoods.name,
          ),
          pickupCompanyId: m['pickupCompanyId'] as String,
          pickupCompanyName: m['pickupCompanyName'] as String,
          pickupLocationType: LocationType.values.byName(
            (m['pickupLocationType'] as String?) ?? LocationType.company.name,
          ),
          pickupCustomerId: m['pickupCustomerId'] as String?,
          pickupAddress: (m['pickupAddress'] as String?) ?? '',
          pickupContactName: (m['pickupContactName'] as String?) ?? '',
          pickupPhone: (m['pickupPhone'] as String?) ?? '',
          destinationCompanyId: m['destinationCompanyId'] as String,
          destinationCompanyName: m['destinationCompanyName'] as String,
          destinationLocationType: LocationType.values.byName(
            (m['destinationLocationType'] as String?) ?? LocationType.company.name,
          ),
          destinationCustomerId: m['destinationCustomerId'] as String?,
          destinationAddress: (m['destinationAddress'] as String?) ?? '',
          destinationContactName: (m['destinationContactName'] as String?) ?? '',
          destinationPhone: (m['destinationPhone'] as String?) ?? '',
          items: items,
          distanceKm: (m['distanceKm'] as num).toDouble(),
          baseCharge: (m['baseCharge'] as num).toDouble(),
          additionalCharge: (m['additionalCharge'] as num).toDouble(),
          status: TripStatus.values.byName(m['status'] as String),
          notes: (m['notes'] as String?) ?? '',
          version: (m['version'] as int?) ?? 1,
          syncStatus: SyncStatus.values.byName(m['syncStatus'] as String),
          updatedAt: DateTime.parse(m['updatedAt'] as String),
          deletedAt: del != null ? DateTime.parse(del) : null,
        );
      }));

    _payments
      ..clear()
      ..addAll(((map['payments'] as List<dynamic>?) ?? []).map((raw) {
        final m = raw as Map<String, dynamic>;
        final del = m['deletedAt'] as String?;
        return PaymentRecord(
          id: m['id'] as String,
          tripId: m['tripId'] as String,
          tripCode: m['tripCode'] as String,
          companyId: m['companyId'] as String,
          companyName: m['companyName'] as String,
          paymentDate: DateTime.parse(m['paymentDate'] as String),
          amount: (m['amount'] as num).toDouble(),
          method: PaymentMethod.values.byName(m['method'] as String),
          referenceNo: (m['referenceNo'] as String?) ?? '',
          version: (m['version'] as int?) ?? 1,
          syncStatus: SyncStatus.values.byName(
            (m['syncStatus'] as String?) ?? SyncStatus.pending.name,
          ),
          deletedAt: del != null ? DateTime.parse(del) : null,
        );
      }));

    _fuelRecords
      ..clear()
      ..addAll(((map['fuelRecords'] as List<dynamic>?) ?? []).map((raw) {
        final m = raw as Map<String, dynamic>;
        final del = m['deletedAt'] as String?;
        return FuelRecord(
          id: m['id'] as String,
          purchaseDate: DateTime.parse(m['purchaseDate'] as String),
          fuelStation: m['fuelStation'] as String,
          litres: (m['litres'] as num).toDouble(),
          pricePerLitre: (m['pricePerLitre'] as num).toDouble(),
          odometerReading: (m['odometerReading'] as num?)?.toDouble(),
          method: PaymentMethod.values.byName(
            (m['method'] as String?) ?? PaymentMethod.cash.name,
          ),
          version: (m['version'] as int?) ?? 1,
          syncStatus: SyncStatus.values.byName(
            (m['syncStatus'] as String?) ?? SyncStatus.pending.name,
          ),
          deletedAt: del != null ? DateTime.parse(del) : null,
        );
      }));

    _expenses
      ..clear()
      ..addAll(((map['expenses'] as List<dynamic>?) ?? []).map((raw) {
        final m = raw as Map<String, dynamic>;
        final del = m['deletedAt'] as String?;
        return ExpenseRecord(
          id: m['id'] as String,
          expenseDate: DateTime.parse(m['expenseDate'] as String),
          category: m['category'] as String,
          description: m['description'] as String,
          vendor: m['vendor'] as String,
          amount: (m['amount'] as num).toDouble(),
          method: PaymentMethod.values.byName(
            (m['method'] as String?) ?? PaymentMethod.cash.name,
          ),
          version: (m['version'] as int?) ?? 1,
          syncStatus: SyncStatus.values.byName(
            (m['syncStatus'] as String?) ?? SyncStatus.pending.name,
          ),
          deletedAt: del != null ? DateTime.parse(del) : null,
        );
      }));

    _outbox
      ..clear()
      ..addAll(((map['outbox'] as List<dynamic>?) ?? []).map((raw) {
        final m = raw as Map<String, dynamic>;
        return SyncOutboxItem(
          id: m['id'] as String,
          entityType: m['entityType'] as String,
          entityId: m['entityId'] as String,
          operation: m['operation'] as String,
          summary: m['summary'] as String,
          createdAt: DateTime.parse(m['createdAt'] as String),
          retryCount: (m['retryCount'] as int?) ?? 0,
          lastError: m['lastError'] as String?,
        );
      }));

    _conflicts
      ..clear()
      ..addAll(((map['conflicts'] as List<dynamic>?) ?? []).map((raw) {
        final m = raw as Map<String, dynamic>;
        return SyncConflict(
          id: m['id'] as String,
          entityType: m['entityType'] as String,
          entityId: m['entityId'] as String,
          localVersion: (m['localVersion'] as int?) ?? 1,
          remoteVersion: (m['remoteVersion'] as int?) ?? 1,
          localSummary: (m['localSummary'] as String?) ?? '',
          remoteSummary: (m['remoteSummary'] as String?) ?? '',
          detectedAt: DateTime.parse(m['detectedAt'] as String),
        );
      }));

    notifyListeners();
  }

  void setSimulateSyncFailure(bool value) {
    _simulateSyncFailure = value;
    notifyListeners();
  }

  // ---- Sync Engine (Outbox Pattern with Deduplication & Retry) ----
  void toggleOnlineStatus() {
    _isOnline = !_isOnline;
    _syncLogs.insert(
      0,
      SyncLogEntry(
        timestamp: DateTime.now(),
        message: _isOnline
            ? 'Network restored â€” ready to sync ${_outbox.length} pending item(s).'
            : 'Offline mode enabled â€” new records save safely to local queue.',
      ),
    );
    notifyListeners();
  }

  /// Idempotent enqueue: coalesces repeated edits to the same (entityType, entityId)
  /// so the same record is never queued twice, while issuing a FRESH operation id
  /// on every mutation so an older in-flight ack can never delete a newer edit.
  void _enqueue(String type, String id, String op, String summary) {
    final existingIdx = _outbox.indexWhere(
      (o) => o.entityType == type && o.entityId == id,
    );
    if (existingIdx != -1) {
      _outbox[existingIdx] = SyncOutboxItem(
        id: generateUuidV4(),
        entityType: type,
        entityId: id,
        operation: op,
        summary: summary,
        createdAt: DateTime.now(),
        retryCount: _outbox[existingIdx].retryCount,
      );
      return;
    }
    _outbox.add(
      SyncOutboxItem(
        id: generateUuidV4(),
        entityType: type,
        entityId: id,
        operation: op,
        summary: summary,
        createdAt: DateTime.now(),
      ),
    );
  }

  TripCategory _parseTripCategory(String? label) => switch (label) {
        'House Shifting' => TripCategory.houseShifting,
        'Furniture Delivery' => TripCategory.furnitureDelivery,
        'Commercial Delivery' => TripCategory.commercialDelivery,
        'Warehouse Transport' => TripCategory.warehouseTransport,
        'Other' => TripCategory.other,
        _ => TripCategory.industrialGoods,
      };

  TripStatus _parseTripStatus(String? label) => switch (label) {
        'Planned' => TripStatus.planned,
        'In Progress' => TripStatus.inProgress,
        'Cancelled' => TripStatus.cancelled,
        _ => TripStatus.completed,
      };

  PaymentMethod _parsePaymentMethod(String? label) => switch (label) {
        'UPI' => PaymentMethod.upi,
        'Bank Transfer' => PaymentMethod.bankTransfer,
        'Other' => PaymentMethod.other,
        _ => PaymentMethod.cash,
      };

  LocationType _parseLocationType(String? name) => switch (name) {
        'house' => LocationType.house,
        'shop' => LocationType.shop,
        'warehouse' => LocationType.warehouse,
        _ => LocationType.company,
      };

  /// Records a conflict once per (entityType, entityId) without duplicating entries.
  void _recordConflict({
    required String entityType,
    required String entityId,
    required int localVersion,
    required int remoteVersion,
    required String localSummary,
    required String remoteSummary,
  }) {
    final existingIdx = _conflicts.indexWhere(
      (c) => c.entityType == entityType && c.entityId == entityId,
    );
    final entry = SyncConflict(
      id: existingIdx != -1 ? _conflicts[existingIdx].id : generateUuidV4(),
      entityType: entityType,
      entityId: entityId,
      localVersion: localVersion,
      remoteVersion: remoteVersion,
      localSummary: localSummary,
      remoteSummary: remoteSummary,
      detectedAt: DateTime.now(),
    );
    if (existingIdx != -1) {
      _conflicts[existingIdx] = entry;
    } else {
      _conflicts.add(entry);
    }
  }

  /// Reconciles remote PostgreSQL records with local state WITHOUT discarding
  /// pending Outbox operations or overwriting unsynced local edits.
  void hydrateFromRemote(Map<String, dynamic> data) {
    final rawCompanies = (data['companies'] as List<dynamic>?) ?? [];
    final rawCustomers = (data['customers'] as List<dynamic>?) ?? [];
    final rawTrips = (data['trips'] as List<dynamic>?) ?? [];
    final rawItems = (data['trip_items'] as List<dynamic>?) ?? [];
    final rawPayments = (data['payments'] as List<dynamic>?) ?? [];
    final rawFuel = (data['fuel_records'] as List<dynamic>?) ?? [];
    final rawExpenses = (data['expenses'] as List<dynamic>?) ?? [];

    Set<String> pendingIdsFor(String entityType) => _outbox
        .where((o) => o.entityType == entityType)
        .map((o) => o.entityId)
        .toSet();

    final pendingCompanies = pendingIdsFor('company');
    final pendingCustomers = pendingIdsFor('customer');
    final pendingTrips = pendingIdsFor('trip');
    final pendingPayments = pendingIdsFor('payment');
    final pendingFuel = pendingIdsFor('fuel_record');
    final pendingExpenses = pendingIdsFor('expense');

    final localCompaniesById = {for (final c in _companies) c.id: c};
    final localCustomersById = {for (final c in _customers) c.id: c};
    final localTripsById = {for (final t in _trips) t.id: t};
    final localPaymentsById = {for (final p in _payments) p.id: p};
    final localFuelById = {for (final f in _fuelRecords) f.id: f};
    final localExpensesById = {for (final e in _expenses) e.id: e};

    final compMap = <String, String>{};
    final nextCompanies = <CompanyRecord>[];
    final seenCompanies = <String>{};
    for (final r in rawCompanies) {
      final m = r as Map<String, dynamic>;
      final id = m['id'] as String;
      seenCompanies.add(id);
      final remoteVersion = (m['version'] as int?) ?? 1;
      final del = m['deleted_at'] as String?;
      final remote = CompanyRecord(
        id: id,
        name: m['name'] as String,
        contactPerson: (m['contact_person'] as String?) ?? '',
        phone: (m['phone'] as String?) ?? '',
        location: (m['location'] as String?) ?? '',
        version: remoteVersion,
        syncStatus: SyncStatus.synced,
        deletedAt: del != null ? DateTime.parse(del) : null,
      );
      if (pendingCompanies.contains(id) && localCompaniesById.containsKey(id)) {
        var local = localCompaniesById[id]!;
        if (remoteVersion > local.version) {
          local = local.copyWith(syncStatus: SyncStatus.conflict);
          _recordConflict(
            entityType: 'company',
            entityId: id,
            localVersion: local.version,
            remoteVersion: remoteVersion,
            localSummary: 'Local: ${local.name} (v${local.version})',
            remoteSummary: 'Server: ${remote.name} (v$remoteVersion)',
          );
        }
        nextCompanies.add(local);
        compMap[id] = local.name;
      } else {
        nextCompanies.add(remote);
        compMap[id] = remote.name;
      }
    }
    for (final local in _companies) {
      if (pendingCompanies.contains(local.id) && !seenCompanies.contains(local.id)) {
        nextCompanies.add(local);
        compMap[local.id] = local.name;
      }
    }
    _companies
      ..clear()
      ..addAll(nextCompanies);

    final nextCustomers = <CustomerRecord>[];
    final seenCustomers = <String>{};
    for (final r in rawCustomers) {
      final m = r as Map<String, dynamic>;
      final id = m['id'] as String;
      seenCustomers.add(id);
      final remoteVersion = (m['version'] as int?) ?? 1;
      final del = m['deleted_at'] as String?;
      final remote = CustomerRecord(
        id: id,
        customerType: (m['customer_type'] as String?) == 'business'
            ? CustomerType.business
            : CustomerType.individual,
        customerName: m['customer_name'] as String,
        phone: (m['phone'] as String?) ?? '',
        address: (m['address'] as String?) ?? '',
        notes: (m['notes'] as String?) ?? '',
        version: remoteVersion,
        syncStatus: SyncStatus.synced,
        deletedAt: del != null ? DateTime.parse(del) : null,
      );
      if (pendingCustomers.contains(id) && localCustomersById.containsKey(id)) {
        var local = localCustomersById[id]!;
        if (remoteVersion > local.version) {
          local = local.copyWith(syncStatus: SyncStatus.conflict);
          _recordConflict(
            entityType: 'customer',
            entityId: id,
            localVersion: local.version,
            remoteVersion: remoteVersion,
            localSummary: 'Local: ${local.customerName} (v${local.version})',
            remoteSummary: 'Server: ${remote.customerName} (v$remoteVersion)',
          );
        }
        nextCustomers.add(local);
      } else {
        nextCustomers.add(remote);
      }
    }
    for (final local in _customers) {
      if (pendingCustomers.contains(local.id) && !seenCustomers.contains(local.id)) {
        nextCustomers.add(local);
      }
    }
    _customers
      ..clear()
      ..addAll(nextCustomers);

    final itemsByTrip = <String, List<TripItem>>{};
    for (final r in rawItems) {
      final m = r as Map<String, dynamic>;
      final tid = m['trip_id'] as String;
      itemsByTrip.putIfAbsent(tid, () => []).add(
            TripItem(
              id: m['id'] as String,
              itemName: m['item_name'] as String,
              quantity: (m['quantity'] as num).toDouble(),
              unit: (m['unit'] as String?) ?? 'kg',
            ),
          );
    }

    final tripCodeById = <String, String>{};
    final tripNameById = <String, String>{};
    final nextTrips = <TripRecord>[];
    final seenTrips = <String>{};
    for (final r in rawTrips) {
      final m = r as Map<String, dynamic>;
      final id = m['id'] as String;
      seenTrips.add(id);
      final code = m['trip_code'] as String;
      final remoteVersion = (m['version'] as int?) ?? 1;
      final pickupCompId = (m['pickup_company_id'] as String?) ?? '';
      final destCompId = (m['destination_company_id'] as String?) ?? '';
      final pickupName = (m['pickup_location_name'] as String?) ??
          compMap[pickupCompId] ??
          (m['pickup_location'] as String?) ??
          'Pickup';
      final destName = (m['destination_location_name'] as String?) ??
          compMap[destCompId] ??
          (m['destination_location'] as String?) ??
          'Destination';
      final del = m['deleted_at'] as String?;
      final updated = m['updated_at'] as String?;
      final plannedRaw = (m['planned_at'] as String?) ?? (m['start_time'] as String?);
      final remote = TripRecord(
        id: id,
        tripCode: code,
        tripDate: DateTime.parse(m['trip_date'] as String),
        plannedAt: plannedRaw != null && plannedRaw.isNotEmpty
            ? DateTime.tryParse(plannedRaw)?.toLocal()
            : null,
        tripCategory: _parseTripCategory(m['trip_category'] as String?),
        pickupCompanyId: pickupCompId,
        pickupCompanyName: pickupName,
        pickupLocationType: _parseLocationType(m['pickup_location_type'] as String?),
        pickupCustomerId: m['pickup_customer_id'] as String?,
        pickupAddress: (m['pickup_address'] as String?) ?? (m['pickup_location'] as String?) ?? '',
        pickupContactName: (m['pickup_contact_name'] as String?) ?? '',
        pickupPhone: (m['pickup_phone'] as String?) ?? '',
        destinationCompanyId: destCompId,
        destinationCompanyName: destName,
        destinationLocationType: _parseLocationType(m['destination_location_type'] as String?),
        destinationCustomerId: m['destination_customer_id'] as String?,
        destinationAddress: (m['destination_address'] as String?) ?? (m['destination_location'] as String?) ?? '',
        destinationContactName: (m['destination_contact_name'] as String?) ?? '',
        destinationPhone: (m['destination_phone'] as String?) ?? '',
        items: itemsByTrip[id] ?? const [],
        distanceKm: (m['distance_km'] as num?)?.toDouble() ?? 0,
        baseCharge: (m['base_charge'] as num?)?.toDouble() ?? 0,
        additionalCharge: (m['additional_charge'] as num?)?.toDouble() ?? 0,
        status: _parseTripStatus(m['status'] as String?),
        notes: (m['notes'] as String?) ?? '',
        version: remoteVersion,
        syncStatus: SyncStatus.synced,
        updatedAt: updated != null ? DateTime.parse(updated) : DateTime.now(),
        deletedAt: del != null ? DateTime.parse(del) : null,
      );
      if (pendingTrips.contains(id) && localTripsById.containsKey(id)) {
        var local = localTripsById[id]!;
        if (remoteVersion > local.version) {
          local = local.copyWith(syncStatus: SyncStatus.conflict);
          _recordConflict(
            entityType: 'trip',
            entityId: id,
            localVersion: local.version,
            remoteVersion: remoteVersion,
            localSummary: 'Local: ${local.tripCode} (${local.status.label}, ₹${local.totalRevenue}, v${local.version})',
            remoteSummary: 'Server: ${remote.tripCode} (${remote.status.label}, ₹${remote.totalRevenue}, v$remoteVersion)',
          );
        }
        nextTrips.add(local);
        tripCodeById[id] = local.tripCode;
        tripNameById[id] = local.pickupCompanyName;
      } else {
        nextTrips.add(remote);
        tripCodeById[id] = code;
        tripNameById[id] = pickupName;
      }
    }
    for (final local in _trips) {
      if (pendingTrips.contains(local.id) && !seenTrips.contains(local.id)) {
        nextTrips.add(local);
        tripCodeById[local.id] = local.tripCode;
        tripNameById[local.id] = local.pickupCompanyName;
      }
    }
    _trips
      ..clear()
      ..addAll(nextTrips);
    _tripCounter = _trips.fold<int>(0, (maxVal, t) {
      final parts = t.tripCode.split('-');
      final n = parts.length >= 3 ? int.tryParse(parts.last) : null;
      return (n != null && n > maxVal) ? n : maxVal;
    });

    final nextPayments = <PaymentRecord>[];
    final seenPayments = <String>{};
    for (final r in rawPayments) {
      final m = r as Map<String, dynamic>;
      final id = m['id'] as String;
      seenPayments.add(id);
      final tid = m['trip_id'] as String;
      final cid = (m['company_id'] as String?) ?? '';
      final remoteVersion = (m['version'] as int?) ?? 1;
      final del = m['deleted_at'] as String?;
      final remote = PaymentRecord(
        id: id,
        tripId: tid,
        tripCode: tripCodeById[tid] ?? '',
        companyId: cid,
        companyName: compMap[cid] ?? tripNameById[tid] ?? '',
        paymentDate: DateTime.parse(m['payment_date'] as String),
        amount: (m['amount'] as num).toDouble(),
        method: _parsePaymentMethod(m['payment_method'] as String?),
        referenceNo: (m['reference_no'] as String?) ?? '',
        version: remoteVersion,
        syncStatus: SyncStatus.synced,
        deletedAt: del != null ? DateTime.parse(del) : null,
      );
      if (pendingPayments.contains(id) && localPaymentsById.containsKey(id)) {
        var local = localPaymentsById[id]!;
        if (remoteVersion > local.version) {
          local = local.copyWith(syncStatus: SyncStatus.conflict);
          _recordConflict(
            entityType: 'payment',
            entityId: id,
            localVersion: local.version,
            remoteVersion: remoteVersion,
            localSummary: 'Local: ₹${local.amount} (${local.tripCode}, v${local.version})',
            remoteSummary: 'Server: ₹${remote.amount} (${remote.tripCode}, v$remoteVersion)',
          );
        }
        nextPayments.add(local);
      } else {
        nextPayments.add(remote);
      }
    }
    for (final local in _payments) {
      if (pendingPayments.contains(local.id) && !seenPayments.contains(local.id)) {
        nextPayments.add(local);
      }
    }
    _payments
      ..clear()
      ..addAll(nextPayments);

    final nextFuel = <FuelRecord>[];
    final seenFuel = <String>{};
    for (final r in rawFuel) {
      final m = r as Map<String, dynamic>;
      final id = m['id'] as String;
      seenFuel.add(id);
      final remoteVersion = (m['version'] as int?) ?? 1;
      final del = m['deleted_at'] as String?;
      final remote = FuelRecord(
        id: id,
        purchaseDate: DateTime.parse(m['purchase_date'] as String),
        fuelStation: (m['fuel_station'] as String?) ?? '',
        litres: (m['litres'] as num).toDouble(),
        pricePerLitre: (m['price_per_litre'] as num).toDouble(),
        odometerReading: (m['odometer_reading'] as num?)?.toDouble(),
        method: _parsePaymentMethod(m['payment_method'] as String?),
        version: remoteVersion,
        syncStatus: SyncStatus.synced,
        deletedAt: del != null ? DateTime.parse(del) : null,
      );
      if (pendingFuel.contains(id) && localFuelById.containsKey(id)) {
        var local = localFuelById[id]!;
        if (remoteVersion > local.version) {
          local = local.copyWith(syncStatus: SyncStatus.conflict);
          _recordConflict(
            entityType: 'fuel_record',
            entityId: id,
            localVersion: local.version,
            remoteVersion: remoteVersion,
            localSummary: 'Local: ${local.litres}L @ ${local.fuelStation} (v${local.version})',
            remoteSummary: 'Server: ${remote.litres}L @ ${remote.fuelStation} (v$remoteVersion)',
          );
        }
        nextFuel.add(local);
      } else {
        nextFuel.add(remote);
      }
    }
    for (final local in _fuelRecords) {
      if (pendingFuel.contains(local.id) && !seenFuel.contains(local.id)) {
        nextFuel.add(local);
      }
    }
    _fuelRecords
      ..clear()
      ..addAll(nextFuel);

    final nextExpenses = <ExpenseRecord>[];
    final seenExpenses = <String>{};
    for (final r in rawExpenses) {
      final m = r as Map<String, dynamic>;
      final id = m['id'] as String;
      seenExpenses.add(id);
      final remoteVersion = (m['version'] as int?) ?? 1;
      final del = m['deleted_at'] as String?;
      final remote = ExpenseRecord(
        id: id,
        expenseDate: DateTime.parse(m['expense_date'] as String),
        category: (m['category'] as String?) ?? 'Other',
        description: (m['description'] as String?) ?? '',
        vendor: (m['vendor'] as String?) ?? '',
        amount: (m['amount'] as num).toDouble(),
        method: _parsePaymentMethod(m['payment_method'] as String?),
        version: remoteVersion,
        syncStatus: SyncStatus.synced,
        deletedAt: del != null ? DateTime.parse(del) : null,
      );
      if (pendingExpenses.contains(id) && localExpensesById.containsKey(id)) {
        var local = localExpensesById[id]!;
        if (remoteVersion > local.version) {
          local = local.copyWith(syncStatus: SyncStatus.conflict);
          _recordConflict(
            entityType: 'expense',
            entityId: id,
            localVersion: local.version,
            remoteVersion: remoteVersion,
            localSummary: 'Local: ${local.category} ₹${local.amount} (v${local.version})',
            remoteSummary: 'Server: ${remote.category} ₹${remote.amount} (v$remoteVersion)',
          );
        }
        nextExpenses.add(local);
      } else {
        nextExpenses.add(remote);
      }
    }
    for (final local in _expenses) {
      if (pendingExpenses.contains(local.id) && !seenExpenses.contains(local.id)) {
        nextExpenses.add(local);
      }
    }
    _expenses
      ..clear()
      ..addAll(nextExpenses);

    // IMPORTANT: Never clear _outbox during remote hydration.
    // Pending offline operations remain queued until confirmed by the server.
    _lastSyncedAt = DateTime.now();
    final pendingNote = _outbox.isEmpty ? '' : ' (${_outbox.length} pending local change(s) preserved)';
    _syncLogs.insert(
      0,
      SyncLogEntry(
        timestamp: _lastSyncedAt!,
        message: 'Loaded ${rawTrips.length} trip(s), ${rawPayments.length} payment(s) from PostgreSQL$pendingNote.',
      ),
    );
    notifyListeners();
  }

  Future<int> syncNow({
    Future<Map<String, dynamic>> Function(String entityType, Map<String, dynamic> payload)?
        upsertHandler,
  }) async {
    if (!_isOnline) {
      _syncLogs.insert(
        0,
        SyncLogEntry(
          timestamp: DateTime.now(),
          message: 'Sync paused: device is offline. Local records remain safe.',
          isError: true,
        ),
      );
      notifyListeners();
      return 0;
    }
    if (_outbox.isEmpty || _isSyncing) return 0;

    _isSyncing = true;
    notifyListeners();

    // Handle transient network/server failure safely with retry tracking
    if (_simulateSyncFailure) {
      await Future<void>.delayed(const Duration(milliseconds: 200));
      for (var i = 0; i < _outbox.length; i++) {
        _outbox[i] = _outbox[i].copyWith(
          retryCount: _outbox[i].retryCount + 1,
          lastError: 'Simulated transient network timeout — queued for retry.',
        );
      }
      _isSyncing = false;
      _syncLogs.insert(
        0,
        SyncLogEntry(
          timestamp: DateTime.now(),
          message: 'Sync failed transiently — ${_outbox.length} item(s) retained with incremented retry count.',
          isError: true,
        ),
      );
      notifyListeners();
      return 0;
    }

    // 1. FastAPI JWT sync (preferred Option B backend) or injected test handler
    final useCustomHandler = upsertHandler != null;
    final useFastApi = useCustomHandler || (ApiClient.isConfigured && ApiClient.isAuthenticated);
    // 2. Fallback: direct Supabase PostgreSQL sync during staged transition
    final useSupabase = !useFastApi && SupabaseService.isReady && SupabaseService.currentUser != null;

    if (useFastApi || useSupabase) {
      const order = {
        'company': 0,
        'customer': 1,
        'trip': 2,
        'payment': 3,
        'fuel_record': 4,
        'expense': 5,
      };
      final pending = List<SyncOutboxItem>.from(_outbox)
        ..sort((a, b) => (order[a.entityType] ?? 9).compareTo(order[b.entityType] ?? 9));

      final succeededOpIds = <String>{};
      final succeededEntityKeys = <String>{};
      final failed = <SyncOutboxItem>[];

      String isoDate(DateTime d) =>
          '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
      String? nullableUuid(String? raw) => (raw == null || raw.trim().isEmpty) ? null : raw.trim();

      void applyServerAck(String entityType, String entityId, Map<String, dynamic> ack) {
        final serverVersion = (ack['version'] as num?)?.toInt();
        final serverUpdatedRaw = ack['updated_at'] as String?;
        final serverUpdated = serverUpdatedRaw != null ? DateTime.tryParse(serverUpdatedRaw) : null;
        if (serverVersion == null && serverUpdated == null) return;
        switch (entityType) {
          case 'company':
            final i = _companies.indexWhere((c) => c.id == entityId);
            if (i != -1 && serverVersion != null) {
              _companies[i] = _companies[i].copyWith(version: serverVersion);
            }
          case 'customer':
            final i = _customers.indexWhere((c) => c.id == entityId);
            if (i != -1 && serverVersion != null) {
              _customers[i] = _customers[i].copyWith(version: serverVersion);
            }
          case 'trip':
            final i = _trips.indexWhere((t) => t.id == entityId);
            if (i != -1) {
              _trips[i] = _trips[i].copyWith(
                version: serverVersion ?? _trips[i].version,
                updatedAt: serverUpdated ?? _trips[i].updatedAt,
              );
            }
          case 'payment':
            final i = _payments.indexWhere((p) => p.id == entityId);
            if (i != -1 && serverVersion != null) {
              _payments[i] = _payments[i].copyWith(version: serverVersion);
            }
          case 'fuel_record':
            final i = _fuelRecords.indexWhere((f) => f.id == entityId);
            if (i != -1 && serverVersion != null) {
              _fuelRecords[i] = _fuelRecords[i].copyWith(version: serverVersion);
            }
          case 'expense':
            final i = _expenses.indexWhere((e) => e.id == entityId);
            if (i != -1 && serverVersion != null) {
              _expenses[i] = _expenses[i].copyWith(version: serverVersion);
            }
        }
      }

      void markEntityConflict(String entityType, String entityId) {
        switch (entityType) {
          case 'company':
            final i = _companies.indexWhere((c) => c.id == entityId);
            if (i != -1) _companies[i] = _companies[i].copyWith(syncStatus: SyncStatus.conflict);
          case 'customer':
            final i = _customers.indexWhere((c) => c.id == entityId);
            if (i != -1) _customers[i] = _customers[i].copyWith(syncStatus: SyncStatus.conflict);
          case 'trip':
            final i = _trips.indexWhere((t) => t.id == entityId);
            if (i != -1) _trips[i] = _trips[i].copyWith(syncStatus: SyncStatus.conflict);
          case 'payment':
            final i = _payments.indexWhere((p) => p.id == entityId);
            if (i != -1) _payments[i] = _payments[i].copyWith(syncStatus: SyncStatus.conflict);
          case 'fuel_record':
            final i = _fuelRecords.indexWhere((f) => f.id == entityId);
            if (i != -1) _fuelRecords[i] = _fuelRecords[i].copyWith(syncStatus: SyncStatus.conflict);
          case 'expense':
            final i = _expenses.indexWhere((e) => e.id == entityId);
            if (i != -1) _expenses[i] = _expenses[i].copyWith(syncStatus: SyncStatus.conflict);
        }
      }

      for (final item in pending) {
        try {
          if (useFastApi) {
            Map<String, dynamic>? payload;
            switch (item.entityType) {
              case 'company':
                final rec = _companies.where((c) => c.id == item.entityId).firstOrNull;
                if (rec != null) {
                  payload = {
                    'id': rec.id,
                    'name': rec.name,
                    'contact_person': rec.contactPerson.isEmpty ? null : rec.contactPerson,
                    'phone': rec.phone.isEmpty ? null : rec.phone,
                    'location': rec.location.isEmpty ? null : rec.location,
                    'version': rec.version,
                    'deleted_at': rec.deletedAt?.toIso8601String(),
                  };
                }
              case 'customer':
                final rec = _customers.where((c) => c.id == item.entityId).firstOrNull;
                if (rec != null) {
                  payload = {
                    'id': rec.id,
                    'customer_type': rec.customerType.name,
                    'customer_name': rec.customerName,
                    'phone': rec.phone.isEmpty ? null : rec.phone,
                    'address': rec.address.isEmpty ? null : rec.address,
                    'notes': rec.notes.isEmpty ? null : rec.notes,
                    'version': rec.version,
                    'deleted_at': rec.deletedAt?.toIso8601String(),
                  };
                }
              case 'trip':
                final rec = _trips.where((t) => t.id == item.entityId).firstOrNull;
                if (rec != null) {
                  payload = {
                    'id': rec.id,
                    'trip_code': rec.tripCode,
                    'trip_date': isoDate(rec.tripDate),
                    'start_time': rec.plannedAt?.toUtc().toIso8601String(),
                    'planned_at': rec.plannedAt?.toUtc().toIso8601String(),
                    'trip_category': rec.tripCategory.label,
                    'pickup_company_id': nullableUuid(rec.pickupCompanyId),
                    'pickup_location_type': rec.pickupLocationType.name,
                    'pickup_customer_id': nullableUuid(rec.pickupCustomerId),
                    'pickup_location_name': rec.pickupCompanyName,
                    'pickup_location': rec.pickupAddress,
                    'pickup_address': rec.pickupAddress,
                    'pickup_contact_name': rec.pickupContactName.isEmpty ? null : rec.pickupContactName,
                    'pickup_phone': rec.pickupPhone.isEmpty ? null : rec.pickupPhone,
                    'destination_company_id': nullableUuid(rec.destinationCompanyId),
                    'destination_location_type': rec.destinationLocationType.name,
                    'destination_customer_id': nullableUuid(rec.destinationCustomerId),
                    'destination_location_name': rec.destinationCompanyName,
                    'destination_location': rec.destinationAddress,
                    'destination_address': rec.destinationAddress,
                    'destination_contact_name': rec.destinationContactName.isEmpty ? null : rec.destinationContactName,
                    'destination_phone': rec.destinationPhone.isEmpty ? null : rec.destinationPhone,
                    'distance_km': rec.distanceKm,
                    'base_charge': rec.baseCharge,
                    'additional_charge': rec.additionalCharge,
                    'total_revenue': rec.totalRevenue,
                    'status': rec.status.label,
                    'notes': rec.notes.isEmpty ? null : rec.notes,
                    'version': rec.version,
                    'deleted_at': rec.deletedAt?.toIso8601String(),
                    'items': rec.items.map((i) => i.toJson()).toList(),
                  };
                }
              case 'payment':
                final rec = _payments.where((p) => p.id == item.entityId).firstOrNull;
                if (rec != null) {
                  payload = {
                    'id': rec.id,
                    'trip_id': rec.tripId,
                    'company_id': nullableUuid(rec.companyId),
                    'payment_date': isoDate(rec.paymentDate),
                    'amount': rec.amount,
                    'payment_method': rec.method.label,
                    'reference_no': rec.referenceNo.isEmpty ? null : rec.referenceNo,
                    'version': rec.version,
                    'deleted_at': rec.deletedAt?.toIso8601String(),
                  };
                }
              case 'fuel_record':
                final rec = _fuelRecords.where((f) => f.id == item.entityId).firstOrNull;
                if (rec != null) {
                  payload = {
                    'id': rec.id,
                    'purchase_date': isoDate(rec.purchaseDate),
                    'fuel_station': rec.fuelStation,
                    'litres': rec.litres,
                    'price_per_litre': rec.pricePerLitre,
                    'total_amount': rec.totalAmount,
                    'odometer_reading': rec.odometerReading,
                    'payment_method': rec.method.label,
                    'version': rec.version,
                    'deleted_at': rec.deletedAt?.toIso8601String(),
                  };
                }
              case 'expense':
                final rec = _expenses.where((e) => e.id == item.entityId).firstOrNull;
                if (rec != null) {
                  payload = {
                    'id': rec.id,
                    'expense_date': isoDate(rec.expenseDate),
                    'category': rec.category,
                    'description': rec.description,
                    'vendor': rec.vendor.isEmpty ? null : rec.vendor,
                    'amount': rec.amount,
                    'payment_method': rec.method.label,
                    'version': rec.version,
                    'deleted_at': rec.deletedAt?.toIso8601String(),
                  };
                }
            }
            if (payload != null) {
              final ack = upsertHandler != null
                  ? await upsertHandler(item.entityType, payload)
                  : await ApiClient.upsertEntity(item.entityType, payload);
              applyServerAck(item.entityType, item.entityId, ack);
              succeededOpIds.add(item.id);
              succeededEntityKeys.add('${item.entityType}:${item.entityId}');
            } else {
              // Local record is missing; retain outbox entry rather than silently dropping it.
              failed.add(item.copyWith(
                retryCount: item.retryCount + 1,
                lastError: 'Local record ${item.entityType}:${item.entityId} not found in store.',
              ));
            }
          } else {
            var uploaded = false;
            switch (item.entityType) {
              case 'company':
                final rec = _companies.where((c) => c.id == item.entityId).firstOrNull;
                if (rec != null) {
                  await SupabaseService.upsertCompany(rec);
                  uploaded = true;
                }
              case 'customer':
                final rec = _customers.where((c) => c.id == item.entityId).firstOrNull;
                if (rec != null) {
                  await SupabaseService.upsertCustomer(rec);
                  uploaded = true;
                }
              case 'trip':
                final rec = _trips.where((t) => t.id == item.entityId).firstOrNull;
                if (rec != null) {
                  await SupabaseService.upsertTripWithItems(rec);
                  uploaded = true;
                }
              case 'payment':
                final rec = _payments.where((p) => p.id == item.entityId).firstOrNull;
                if (rec != null) {
                  await SupabaseService.upsertPayment(rec);
                  uploaded = true;
                }
              case 'fuel_record':
                final rec = _fuelRecords.where((f) => f.id == item.entityId).firstOrNull;
                if (rec != null) {
                  await SupabaseService.upsertFuelRecord(rec);
                  uploaded = true;
                }
              case 'expense':
                final rec = _expenses.where((e) => e.id == item.entityId).firstOrNull;
                if (rec != null) {
                  await SupabaseService.upsertExpense(rec);
                  uploaded = true;
                }
            }
            if (uploaded) {
              succeededOpIds.add(item.id);
              succeededEntityKeys.add('${item.entityType}:${item.entityId}');
            } else {
              failed.add(item.copyWith(
                retryCount: item.retryCount + 1,
                lastError: 'Local record ${item.entityType}:${item.entityId} not found in store.',
              ));
            }
          }
        } on SyncConflictException catch (conflictErr) {
          markEntityConflict(conflictErr.entityType, conflictErr.entityId);
          _recordConflict(
            entityType: conflictErr.entityType,
            entityId: conflictErr.entityId,
            localVersion: conflictErr.clientVersion,
            remoteVersion: conflictErr.serverVersion,
            localSummary: item.summary,
            remoteSummary: 'Server v${conflictErr.serverVersion}: ${conflictErr.message}',
          );
          failed.add(item.copyWith(
            retryCount: item.retryCount + 1,
            lastError: conflictErr.message,
          ));
        } catch (err) {
          failed.add(item.copyWith(
            retryCount: item.retryCount + 1,
            lastError: ApiClient.extractError(err),
          ));
        }
      }

      // Remove ONLY the exact outbox operation IDs confirmed by the server.
      // Any edit made while an upload was in flight received a fresh operation id
      // and is preserved untouched.
      final failedByOpId = {
        for (final f in failed) f.id: f,
      };
      final nextOutbox = <SyncOutboxItem>[];
      for (final existing in _outbox) {
        if (succeededOpIds.contains(existing.id)) {
          continue;
        }
        if (failedByOpId.containsKey(existing.id)) {
          nextOutbox.add(failedByOpId[existing.id]!);
        } else {
          nextOutbox.add(existing);
        }
      }
      _outbox
        ..clear()
        ..addAll(nextOutbox);

      // Only mark entities as synced if no pending operation remains for them.
      _markSyncedByEntityKeys(succeededEntityKeys);
      _lastSyncedAt = DateTime.now();
      _isSyncing = false;
      _syncLogs.insert(
        0,
        SyncLogEntry(
          timestamp: _lastSyncedAt!,
          message: failed.isEmpty
              ? 'Synced ${succeededOpIds.length} record(s) to ${useFastApi ? 'FastAPI PostgreSQL' : 'Supabase PostgreSQL'}.'
              : 'Synced ${succeededOpIds.length} record(s); ${failed.length} failed/conflicted and retained for retry.',
          isError: failed.isNotEmpty,
        ),
      );
      notifyListeners();
      return succeededOpIds.length;
    }

    // Fallback when running offline unit tests without --dart-define Supabase config.
    await Future<void>.delayed(const Duration(milliseconds: 200));
    final count = _outbox.length;
    _markSynced(_outbox.map((o) => o.entityId).toSet());
    _outbox.clear();
    _lastSyncedAt = DateTime.now();
    _isSyncing = false;
    _syncLogs.insert(
      0,
      SyncLogEntry(
        timestamp: _lastSyncedAt!,
        message: 'Synced $count queued record(s) locally (Supabase not configured).',
      ),
    );
    notifyListeners();
    return count;
  }

  void _markSyncedByEntityKeys(Set<String> syncedEntityKeys) {
    final stillPendingKeys = _outbox.map((o) => '${o.entityType}:${o.entityId}').toSet();
    bool canMarkSynced(String type, String id, SyncStatus status) =>
        syncedEntityKeys.contains('$type:$id') &&
        !stillPendingKeys.contains('$type:$id') &&
        status != SyncStatus.conflict;

    for (var i = 0; i < _trips.length; i++) {
      final rec = _trips[i];
      if (canMarkSynced('trip', rec.id, rec.syncStatus)) {
        _trips[i] = rec.copyWith(syncStatus: SyncStatus.synced);
      }
    }
    for (var i = 0; i < _customers.length; i++) {
      final rec = _customers[i];
      if (canMarkSynced('customer', rec.id, rec.syncStatus)) {
        _customers[i] = rec.copyWith(syncStatus: SyncStatus.synced);
      }
    }
    for (var i = 0; i < _companies.length; i++) {
      final rec = _companies[i];
      if (canMarkSynced('company', rec.id, rec.syncStatus)) {
        _companies[i] = rec.copyWith(syncStatus: SyncStatus.synced);
      }
    }
    for (var i = 0; i < _payments.length; i++) {
      final rec = _payments[i];
      if (canMarkSynced('payment', rec.id, rec.syncStatus)) {
        _payments[i] = rec.copyWith(syncStatus: SyncStatus.synced);
      }
    }
    for (var i = 0; i < _fuelRecords.length; i++) {
      final rec = _fuelRecords[i];
      if (canMarkSynced('fuel_record', rec.id, rec.syncStatus)) {
        _fuelRecords[i] = rec.copyWith(syncStatus: SyncStatus.synced);
      }
    }
    for (var i = 0; i < _expenses.length; i++) {
      final rec = _expenses[i];
      if (canMarkSynced('expense', rec.id, rec.syncStatus)) {
        _expenses[i] = rec.copyWith(syncStatus: SyncStatus.synced);
      }
    }
  }

  void _markSynced(Set<String> syncedIds) {
    final stillPendingIds = _outbox.map((o) => o.entityId).toSet();
    bool canMark(String id, SyncStatus status) =>
        syncedIds.contains(id) &&
        !stillPendingIds.contains(id) &&
        status != SyncStatus.conflict;

    for (var i = 0; i < _trips.length; i++) {
      if (canMark(_trips[i].id, _trips[i].syncStatus)) {
        _trips[i] = _trips[i].copyWith(syncStatus: SyncStatus.synced);
      }
    }
    for (var i = 0; i < _customers.length; i++) {
      if (canMark(_customers[i].id, _customers[i].syncStatus)) {
        _customers[i] = _customers[i].copyWith(syncStatus: SyncStatus.synced);
      }
    }
    for (var i = 0; i < _companies.length; i++) {
      if (canMark(_companies[i].id, _companies[i].syncStatus)) {
        _companies[i] = _companies[i].copyWith(syncStatus: SyncStatus.synced);
      }
    }
    for (var i = 0; i < _payments.length; i++) {
      if (canMark(_payments[i].id, _payments[i].syncStatus)) {
        _payments[i] = _payments[i].copyWith(syncStatus: SyncStatus.synced);
      }
    }
    for (var i = 0; i < _fuelRecords.length; i++) {
      if (canMark(_fuelRecords[i].id, _fuelRecords[i].syncStatus)) {
        _fuelRecords[i] = _fuelRecords[i].copyWith(syncStatus: SyncStatus.synced);
      }
    }
    for (var i = 0; i < _expenses.length; i++) {
      if (canMark(_expenses[i].id, _expenses[i].syncStatus)) {
        _expenses[i] = _expenses[i].copyWith(syncStatus: SyncStatus.synced);
      }
    }
  }
}
