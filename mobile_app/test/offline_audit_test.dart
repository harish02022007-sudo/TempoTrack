import 'package:flutter_test/flutter_test.dart';
import 'package:tempotrack_mobile/core/database/app_store.dart';
import 'package:tempotrack_mobile/core/models/business_models.dart';

void main() {
  test('App restart snapshot preserves offline trips and pending Outbox queue', () {
    final store1 = AppStore();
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

    // Simulate brand-new app launch
    final store2 = AppStore.empty();
    store2.importSnapshotJson(snapshot);

    expect(store2.trips.any((t) => t.id == added.id), isTrue);
    expect(store2.outbox.any((o) => o.entityId == added.id), isTrue);
    expect(store2.pendingSyncCount, store1.pendingSyncCount);
  });

  test('Duplicate Outbox entries are coalesced into a single idempotent entry', () {
    final store = AppStore();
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
    final store = AppStore();
    store.setSimulateSyncFailure(true);
    final before = store.pendingSyncCount;
    expect(before, greaterThan(0));

    final synced = await store.syncNow();
    expect(synced, 0);
    expect(store.pendingSyncCount, before);
    expect(store.outbox.every((o) => o.retryCount == 1 && o.lastError != null), isTrue);

    // Recover and sync successfully
    store.setSimulateSyncFailure(false);
    final recovered = await store.syncNow();
    expect(recovered, before);
    expect(store.pendingSyncCount, 0);
  });

  test('Version conflict preserves both versions until explicitly resolved', () {
    final store = AppStore();
    final trip = store.trips.first;
    final conflict = store.recordVersionConflict(
      entityType: 'trip',
      entityId: trip.id,
      remoteVersion: trip.version + 2,
      remoteSummary: '${trip.tripCode} • ₹2,900 (web edit)',
    );

    expect(store.conflictCount, 1);
    expect(
      store.trips.firstWhere((t) => t.id == trip.id).syncStatus,
      SyncStatus.conflict,
    );

    store.resolveConflict(conflictId: conflict.id, keepLocal: true);
    expect(store.conflictCount, 0);
    expect(
      store.trips.firstWhere((t) => t.id == trip.id).syncStatus,
      SyncStatus.pending,
    );
  });

  test('Financial record cannot be silently deleted when payments exist', () {
    final store = AppStore();
    final paidTrip = store.trips.firstWhere((t) => store.paidForTrip(t.id) > 0);
    expect(() => store.softDeleteTrip(paidTrip.id), throwsStateError);

    // Unpaid trip can only be soft-deleted (still preserved in history!)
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
    final store = AppStore();
    store.setUserRole('main_admin');
    expect(store.isDriver, isFalse);

    expect(
      () => store.addPayment(
        tripId: store.trips.first.id,
        paymentDate: DateTime(2026, 12, 22),
        amount: 100,
        method: PaymentMethod.cash,
      ),
      throwsStateError,
    );
    expect(
      () => store.addFuelRecord(
        purchaseDate: DateTime(2026, 12, 22),
        fuelStation: 'Pump',
        litres: 10,
        pricePerLitre: 92,
      ),
      throwsStateError,
    );
    expect(
      () => store.addExpense(
        expenseDate: DateTime(2026, 12, 22),
        category: 'Washing',
        description: 'Wash',
        vendor: 'Shop',
        amount: 200,
      ),
      throwsStateError,
    );
  });
}
