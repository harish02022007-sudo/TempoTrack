import 'package:flutter_test/flutter_test.dart';
import 'package:tempotrack_mobile/core/database/app_store.dart';
import 'package:tempotrack_mobile/core/models/business_models.dart';

AppStore _createStoreWithCompanies() {
  final store = AppStore();
  store.addCompany(name: 'Alpha Metals', contactPerson: 'A', phone: '9000000001', location: 'Ambattur');
  store.addCompany(name: 'Beta Tools', contactPerson: 'B', phone: '9000000002', location: 'Guindy');
  return store;
}

void main() {
  test('App restart snapshot preserves offline trips and pending Outbox queue', () {
    final store1 = _createStoreWithCompanies();
    store1.toggleOnlineStatus(); // go offline
    final added = store1.addTrip(
      tripDate: DateTime(2026, 12, 21),
      pickupCompany: store1.companies[0],
      destinationCompany: store1.companies[1],
      items: const [TripItem(id: 'i1', itemName: 'Rods', quantity: 200, unit: 'kg')],
      distanceKm: 18,
      baseCharge: 1750,
    );

    final snapshot = store1.exportSnapshotJson();

    final store2 = AppStore.empty();
    store2.importSnapshotJson(snapshot);

    expect(store2.trips.any((t) => t.id == added.id), isTrue);
    expect(store2.outbox.any((o) => o.entityId == added.id), isTrue);
    expect(store2.pendingSyncCount, store1.pendingSyncCount);
  });

  test('Duplicate Outbox entries are coalesced into a single idempotent entry', () {
    final store = _createStoreWithCompanies();
    final trip = store.addTrip(
      tripDate: DateTime(2026, 12, 21),
      pickupCompany: store.companies[0],
      destinationCompany: store.companies[1],
      items: const [TripItem(id: 'i2', itemName: 'Steel', quantity: 50, unit: 'kg')],
      distanceKm: 12,
      baseCharge: 900,
    );

    final queueCountAfterAdd = store.pendingSyncCount;
    store.updateTripStatus(trip.id, TripStatus.inProgress);
    store.updateTripStatus(trip.id, TripStatus.completed);

    expect(store.pendingSyncCount, queueCountAfterAdd);
    expect(store.outbox.where((o) => o.entityId == trip.id).length, 1);
  });

  test('Transient sync failure retains records and increments retryCount', () async {
    final store = _createStoreWithCompanies();
    store.setSimulateSyncFailure(true);
    final before = store.pendingSyncCount;
    expect(before, greaterThan(0));

    final synced = await store.syncNow();
    expect(synced, 0);
    expect(store.pendingSyncCount, before);
    expect(store.outbox.every((o) => o.retryCount == 1 && o.lastError != null), isTrue);

    store.setSimulateSyncFailure(false);
    final recovered = await store.syncNow();
    expect(recovered, before);
    expect(store.pendingSyncCount, 0);
  });

  test('Version conflict preserves both versions until explicitly resolved', () {
    final store = _createStoreWithCompanies();
    final trip = store.addTrip(
      tripDate: DateTime(2026, 12, 21),
      pickupCompany: store.companies[0],
      destinationCompany: store.companies[1],
      items: const [TripItem(id: 'c1', itemName: 'Rods', quantity: 100, unit: 'kg')],
      distanceKm: 10,
      baseCharge: 1200,
    );
    final conflict = store.recordVersionConflict(
      entityType: 'trip',
      entityId: trip.id,
      remoteVersion: trip.version + 2,
      remoteSummary: '${trip.tripCode} • ₹2,900 (web edit)',
    );

    expect(store.conflictCount, 1);
    expect(store.trips.firstWhere((t) => t.id == trip.id).syncStatus, SyncStatus.conflict);

    store.resolveConflict(conflictId: conflict.id, keepLocal: true);
    expect(store.conflictCount, 0);
    expect(store.trips.firstWhere((t) => t.id == trip.id).syncStatus, SyncStatus.pending);
  });

  test('Financial record cannot be silently deleted when payments exist', () {
    final store = _createStoreWithCompanies();
    final paidTrip = store.addTrip(
      tripDate: DateTime(2026, 12, 21),
      pickupCompany: store.companies[0],
      destinationCompany: store.companies[1],
      items: const [TripItem(id: 'p1', itemName: 'Steel', quantity: 50, unit: 'kg')],
      distanceKm: 10,
      baseCharge: 1000,
    );
    store.addPayment(
      tripId: paidTrip.id,
      paymentDate: DateTime(2026, 12, 21),
      amount: 500,
      method: PaymentMethod.cash,
    );
    expect(() => store.softDeleteTrip(paidTrip.id), throwsStateError);

    final unpaid = store.addTrip(
      tripDate: DateTime(2026, 12, 21),
      pickupCompany: store.companies[0],
      destinationCompany: store.companies[1],
      items: const [TripItem(id: 'u1', itemName: 'Bolts', quantity: 10, unit: 'boxes')],
      distanceKm: 8,
      baseCharge: 600,
    );
    store.softDeleteTrip(unpaid.id);
    expect(store.trips.any((t) => t.id == unpaid.id), isFalse);
    expect(store.allTripsIncludingDeleted.any((t) => t.id == unpaid.id), isTrue);
  });

  test('Main Admin is blocked from creating payments, fuel, or expenses', () {
    final store = _createStoreWithCompanies();
    final trip = store.addTrip(
      tripDate: DateTime(2026, 12, 22),
      pickupCompany: store.companies[0],
      destinationCompany: store.companies[1],
      items: const [TripItem(id: 'm1', itemName: 'Dies', quantity: 1, unit: 'units')],
      distanceKm: 15,
      baseCharge: 1500,
    );
    store.setUserRole('main_admin');
    expect(store.isDriver, isFalse);

    expect(
      () => store.addPayment(tripId: trip.id, paymentDate: DateTime(2026, 12, 22), amount: 100, method: PaymentMethod.cash),
      throwsStateError,
    );
    expect(
      () => store.addFuelRecord(purchaseDate: DateTime(2026, 12, 22), fuelStation: 'Pump', litres: 10, pricePerLitre: 92),
      throwsStateError,
    );
    expect(
      () => store.addExpense(expenseDate: DateTime(2026, 12, 22), category: 'Washing', description: 'Wash', vendor: 'Shop', amount: 200),
      throwsStateError,
    );
  });
}
