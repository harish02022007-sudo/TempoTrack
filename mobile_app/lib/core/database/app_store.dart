import 'dart:convert';
import 'dart:math';
import 'package:flutter/foundation.dart';
import '../models/business_models.dart';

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
  DateTime? _lastSyncedAt;
  int _tripCounter = 43;

  final List<CompanyRecord> _companies = [];
  final List<TripRecord> _trips = [];
  final List<PaymentRecord> _payments = [];
  final List<FuelRecord> _fuelRecords = [];
  final List<ExpenseRecord> _expenses = [];
  final List<SyncOutboxItem> _outbox = [];
  final List<SyncConflict> _conflicts = [];
  final List<SyncLogEntry> _syncLogs = [];
  bool _simulateSyncFailure = false;

  AppStore() {
    _seedInitialDemoRecords();
  }

  /// Creates an empty store ready to hydrate from persisted snapshot JSON.
  AppStore.empty();

  // ---- Getters ----
  bool get isOnline => _isOnline;
  bool get isSyncing => _isSyncing;
  String get userRole => _userRole;
  bool get isDriver => _userRole == 'driver';
  DateTime? get lastSyncedAt => _lastSyncedAt;

  void setUserRole(String role) {
    _userRole = role == 'main_admin' ? 'main_admin' : 'driver';
    notifyListeners();
  }
  int get pendingSyncCount => _outbox.length;
  int get conflictCount => _conflicts.length;
  bool get simulateSyncFailure => _simulateSyncFailure;

  List<CompanyRecord> get companies => List.unmodifiable(_companies);
  List<TripRecord> get trips =>
      List.unmodifiable(_trips.where((t) => t.deletedAt == null));
  List<TripRecord> get allTripsIncludingDeleted => List.unmodifiable(_trips);
  List<PaymentRecord> get payments => List.unmodifiable(_payments);
  List<FuelRecord> get fuelRecords => List.unmodifiable(_fuelRecords);
  List<ExpenseRecord> get expenses => List.unmodifiable(_expenses);
  List<SyncOutboxItem> get outbox => List.unmodifiable(_outbox);
  List<SyncConflict> get conflicts => List.unmodifiable(_conflicts);
  List<SyncLogEntry> get syncLogs => List.unmodifiable(_syncLogs);

  void _seedInitialDemoRecords() {
    final now = DateTime.now();
    _lastSyncedAt = now.subtract(const Duration(minutes: 12));

    _companies.addAll([
      const CompanyRecord(
        id: 'c1',
        name: 'Sri Murugan Steel Works',
        contactPerson: 'Senthil Kumar',
        phone: '+91 98401 22310',
        location: 'Ambattur, Chennai',
        syncStatus: SyncStatus.synced,
      ),
      const CompanyRecord(
        id: 'c2',
        name: 'Kaveri Precision Tools',
        contactPerson: 'Ramesh Babu',
        phone: '+91 94442 18765',
        location: 'Guindy, Chennai',
        syncStatus: SyncStatus.synced,
      ),
      const CompanyRecord(
        id: 'c3',
        name: 'Lakshmi Foundry Pvt Ltd',
        contactPerson: 'Meenakshi Sundaram',
        phone: '+91 98412 55901',
        location: 'Thirumudivakkam',
        syncStatus: SyncStatus.synced,
      ),
      const CompanyRecord(
        id: 'c4',
        name: 'Apex Auto Components',
        contactPerson: 'Karthik Raj',
        phone: '+91 97890 44123',
        location: 'Sriperumbudur',
        syncStatus: SyncStatus.synced,
      ),
    ]);

    _trips.addAll([
      TripRecord(
        id: 't1',
        tripCode: 'TRP-2026-041',
        tripDate: DateTime(now.year, now.month, now.day),
        pickupCompanyId: 'c1',
        pickupCompanyName: 'Sri Murugan Steel Works',
        destinationCompanyId: 'c2',
        destinationCompanyName: 'Kaveri Precision Tools',
        items: const [
          TripItem(id: 'i1', itemName: 'Metal rods', quantity: 500, unit: 'kg'),
          TripItem(id: 'i2', itemName: 'Machine patterns', quantity: 2, unit: 'units'),
        ],
        distanceKm: 28,
        baseCharge: 2200,
        additionalCharge: 300,
        status: TripStatus.completed,
        syncStatus: SyncStatus.synced,
        updatedAt: now,
      ),
      TripRecord(
        id: 't2',
        tripCode: 'TRP-2026-042',
        tripDate: DateTime(now.year, now.month, now.day),
        pickupCompanyId: 'c3',
        pickupCompanyName: 'Lakshmi Foundry Pvt Ltd',
        destinationCompanyId: 'c4',
        destinationCompanyName: 'Apex Auto Components',
        items: const [
          TripItem(id: 'i3', itemName: 'Cast iron housings', quantity: 420, unit: 'kg'),
        ],
        distanceKm: 34,
        baseCharge: 3000,
        status: TripStatus.completed,
        syncStatus: SyncStatus.synced,
        updatedAt: now,
      ),
      TripRecord(
        id: 't3',
        tripCode: 'TRP-2026-043',
        tripDate: DateTime(now.year, now.month, now.day),
        pickupCompanyId: 'c2',
        pickupCompanyName: 'Kaveri Precision Tools',
        destinationCompanyId: 'c1',
        destinationCompanyName: 'Sri Murugan Steel Works',
        items: const [
          TripItem(id: 'i4', itemName: 'Machinery components', quantity: 180, unit: 'kg'),
        ],
        distanceKm: 22,
        baseCharge: 1800,
        status: TripStatus.inProgress,
        syncStatus: SyncStatus.pending,
        updatedAt: now,
      ),
    ]);

    _outbox.add(
      SyncOutboxItem(
        id: generateUuidV4(),
        entityType: 'trip',
        entityId: 't3',
        operation: 'UPSERT',
        summary: 'TRP-2026-043 (₹1,800)',
        createdAt: now,
      ),
    );

    _payments.addAll([
      PaymentRecord(
        id: 'p1',
        tripId: 't1',
        tripCode: 'TRP-2026-041',
        companyId: 'c1',
        companyName: 'Sri Murugan Steel Works',
        paymentDate: DateTime(now.year, now.month, now.day),
        amount: 1500,
        method: PaymentMethod.cash,
        syncStatus: SyncStatus.synced,
      ),
      PaymentRecord(
        id: 'p2',
        tripId: 't2',
        tripCode: 'TRP-2026-042',
        companyId: 'c3',
        companyName: 'Lakshmi Foundry Pvt Ltd',
        paymentDate: DateTime(now.year, now.month, now.day),
        amount: 3000,
        method: PaymentMethod.upi,
        referenceNo: 'UPI4356129081',
        syncStatus: SyncStatus.synced,
      ),
    ]);

    _fuelRecords.add(
      FuelRecord(
        id: 'f1',
        purchaseDate: now.subtract(const Duration(days: 1)),
        fuelStation: 'IndianOil — Ambattur OT',
        litres: 32,
        pricePerLitre: 92.39,
        odometerReading: 48240,
        method: PaymentMethod.upi,
        syncStatus: SyncStatus.synced,
      ),
    );

    _expenses.addAll([
      ExpenseRecord(
        id: 'e1',
        expenseDate: now.subtract(const Duration(days: 4)),
        category: 'Vehicle Servicing',
        description: 'Oil filter & brake pad check',
        vendor: 'Sakthi Auto Garage',
        amount: 3200,
        method: PaymentMethod.cash,
        syncStatus: SyncStatus.synced,
      ),
      ExpenseRecord(
        id: 'e2',
        expenseDate: now.subtract(const Duration(days: 9)),
        category: 'Tyre Replacement',
        description: 'Rear left tyre rotation & patch',
        vendor: 'Madras Tyre Care',
        amount: 650,
        method: PaymentMethod.upi,
        syncStatus: SyncStatus.synced,
      ),
    ]);

    _syncLogs.add(
      SyncLogEntry(
        timestamp: _lastSyncedAt!,
        message: 'Initial demo snapshot loaded (Phase 3 offline-first engine ready).',
      ),
    );
  }

  // ---- Computed Financial Queries (match PostgreSQL RPC rules) ----
  double paidForTrip(String tripId) => _payments
      .where((p) => p.tripId == tripId)
      .fold(0.0, (sum, p) => sum + p.amount);

  double balanceForTrip(TripRecord trip) {
    if (trip.status == TripStatus.cancelled) return 0;
    final remaining = trip.totalRevenue - paidForTrip(trip.id);
    return remaining < 0 ? 0 : remaining;
  }

  double pendingForCompany(String companyId) {
    final billed = _trips
        .where((t) =>
            t.deletedAt == null &&
            t.status == TripStatus.completed &&
            t.pickupCompanyId == companyId)
        .fold(0.0, (sum, t) => sum + t.totalRevenue);
    final paid = _payments
        .where((p) => p.companyId == companyId)
        .fold(0.0, (sum, p) => sum + p.amount);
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

    _tripCounter++;
    final code = 'TRP-${tripDate.year}-${_tripCounter.toString().padLeft(3, '0')}';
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
      '$code (₹${record.totalRevenue.toStringAsFixed(0)})',
    );
    notifyListeners();
    return record;
  }

  void updateTripStatus(String tripId, TripStatus newStatus) {
    final idx = _trips.indexWhere((t) => t.id == tripId);
    if (idx == -1) return;
    final current = _trips[idx];
    final updated = current.copyWith(
      status: newStatus,
      version: current.version + 1,
      syncStatus: SyncStatus.pending,
      updatedAt: DateTime.now(),
    );
    _trips[idx] = updated;
    _enqueue('trip', updated.id, 'UPSERT', '${updated.tripCode} → ${newStatus.label}');
    notifyListeners();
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
      throw ArgumentError('Payment amount must be greater than ₹0.');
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
        'Payment (₹${amount.toStringAsFixed(0)}) exceeds remaining balance (₹${remaining.toStringAsFixed(0)}).',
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
      throw ArgumentError('Expense amount must be greater than ₹0.');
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
        'Cannot delete trip with recorded payments (₹${paid.toStringAsFixed(0)}). Reverse or review payments first.',
      );
    }
    final current = _trips[idx];
    final deleted = current.copyWith(
      deletedAt: DateTime.now(),
      version: current.version + 1,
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
        localSummary = '${t.tripCode} • ₹${t.totalRevenue.toStringAsFixed(0)} (v${t.version})';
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

    if (conflict.entityType == 'trip') {
      final tIdx = _trips.indexWhere((t) => t.id == conflict.entityId);
      if (tIdx != -1) {
        _trips[tIdx] = _trips[tIdx].copyWith(
          version: (conflict.remoteVersion > conflict.localVersion
                  ? conflict.remoteVersion
                  : conflict.localVersion) +
              1,
          syncStatus: keepLocal ? SyncStatus.pending : SyncStatus.synced,
          updatedAt: DateTime.now(),
        );
      }
    }

    if (keepLocal) {
      _enqueue(conflict.entityType, conflict.entityId, 'UPSERT',
          'Conflict resolved (kept local): ${conflict.localSummary}');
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

  // ---- App Restart Snapshot Persistence (JSON-serializable) ----
  String exportSnapshotJson() {
    final payload = {
      'tripCounter': _tripCounter,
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
              })
          .toList(),
      'trips': _trips
          .map((t) => {
                'id': t.id,
                'tripCode': t.tripCode,
                'tripDate': t.tripDate.toIso8601String(),
                'pickupCompanyId': t.pickupCompanyId,
                'pickupCompanyName': t.pickupCompanyName,
                'destinationCompanyId': t.destinationCompanyId,
                'destinationCompanyName': t.destinationCompanyName,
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
    };
    return jsonEncode(payload);
  }

  void importSnapshotJson(String jsonStr) {
    final map = jsonDecode(jsonStr) as Map<String, dynamic>;
    _tripCounter = (map['tripCounter'] as int?) ?? 43;
    final last = map['lastSyncedAt'] as String?;
    _lastSyncedAt = last != null ? DateTime.parse(last) : null;

    _companies
      ..clear()
      ..addAll(((map['companies'] as List<dynamic>?) ?? []).map((raw) {
        final m = raw as Map<String, dynamic>;
        return CompanyRecord(
          id: m['id'] as String,
          name: m['name'] as String,
          contactPerson: m['contactPerson'] as String,
          phone: m['phone'] as String,
          location: m['location'] as String,
          version: (m['version'] as int?) ?? 1,
          syncStatus: SyncStatus.values.byName(m['syncStatus'] as String),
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
        return TripRecord(
          id: m['id'] as String,
          tripCode: m['tripCode'] as String,
          tripDate: DateTime.parse(m['tripDate'] as String),
          pickupCompanyId: m['pickupCompanyId'] as String,
          pickupCompanyName: m['pickupCompanyName'] as String,
          destinationCompanyId: m['destinationCompanyId'] as String,
          destinationCompanyName: m['destinationCompanyName'] as String,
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
            ? 'Network restored — ready to sync ${_outbox.length} pending item(s).'
            : 'Offline mode enabled — new records save safely to local queue.',
      ),
    );
    notifyListeners();
  }

  /// Idempotent enqueue: coalesces repeated edits to the same (entityType, entityId)
  /// so the same record is never queued twice.
  void _enqueue(String type, String id, String op, String summary) {
    final existingIdx = _outbox.indexWhere(
      (o) => o.entityType == type && o.entityId == id,
    );
    if (existingIdx != -1) {
      _outbox[existingIdx] = SyncOutboxItem(
        id: _outbox[existingIdx].id,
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

  Future<int> syncNow() async {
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

    await Future<void>.delayed(const Duration(milliseconds: 250));

    // Handle transient network/server failure safely with retry tracking
    if (_simulateSyncFailure) {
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

    final count = _outbox.length;
    final syncedIds = _outbox.map((o) => o.entityId).toSet();

    for (var i = 0; i < _trips.length; i++) {
      if (syncedIds.contains(_trips[i].id) && _trips[i].syncStatus != SyncStatus.conflict) {
        _trips[i] = _trips[i].copyWith(syncStatus: SyncStatus.synced);
      }
    }
    for (var i = 0; i < _companies.length; i++) {
      if (syncedIds.contains(_companies[i].id)) {
        _companies[i] = _companies[i].copyWith(syncStatus: SyncStatus.synced);
      }
    }
    for (var i = 0; i < _payments.length; i++) {
      if (syncedIds.contains(_payments[i].id)) {
        _payments[i] = _payments[i].copyWith(syncStatus: SyncStatus.synced);
      }
    }
    for (var i = 0; i < _fuelRecords.length; i++) {
      if (syncedIds.contains(_fuelRecords[i].id)) {
        _fuelRecords[i] = _fuelRecords[i].copyWith(syncStatus: SyncStatus.synced);
      }
    }
    for (var i = 0; i < _expenses.length; i++) {
      if (syncedIds.contains(_expenses[i].id)) {
        _expenses[i] = _expenses[i].copyWith(syncStatus: SyncStatus.synced);
      }
    }

    _outbox.clear();
    _lastSyncedAt = DateTime.now();
    _isSyncing = false;
    _syncLogs.insert(
      0,
      SyncLogEntry(
        timestamp: _lastSyncedAt!,
        message: 'Synced $count queued record(s) idempotently (local copies preserved).',
      ),
    );
    notifyListeners();
    return count;
  }
}
