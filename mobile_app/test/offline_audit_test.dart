import 'dart:async';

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

  test('Remote hydration preserves pending outbox items and unsynced local changes', () {
    final store = _createStoreWithCompanies();
    final localOnly = store.addTrip(
      tripDate: DateTime(2026, 12, 23),
      pickupCompany: store.companies[0],
      destinationCompany: store.companies[1],
      items: const [TripItem(id: 'l1', itemName: 'Frames', quantity: 4, unit: 'pcs')],
      distanceKm: 22,
      baseCharge: 2200,
    );
    final pendingBefore = store.pendingSyncCount;

    store.hydrateFromRemote({
      'companies': [],
      'customers': [],
      'trips': [
        {
          'id': '99999999-9999-9999-9999-999999999999',
          'trip_code': 'TRP-2026-099',
          'trip_date': '2026-12-20',
          'pickup_location_name': 'Remote Pickup',
          'destination_location_name': 'Remote Drop',
          'distance_km': 10,
          'base_charge': 900,
          'additional_charge': 0,
          'status': 'Completed',
          'version': 1,
        },
      ],
      'trip_items': [],
      'payments': [],
      'fuel_records': [],
      'expenses': [],
    });

    expect(store.pendingSyncCount, pendingBefore);
    expect(store.outbox.any((o) => o.entityId == localOnly.id), isTrue);
    expect(store.trips.any((t) => t.id == localOnly.id), isTrue);
    expect(store.trips.any((t) => t.id == '99999999-9999-9999-9999-999999999999'), isTrue);
  });

  test('Remote hydration records conflict when server version is newer than pending local edit', () {
    final store = _createStoreWithCompanies();
    final trip = store.addTrip(
      tripDate: DateTime(2026, 12, 24),
      pickupCompany: store.companies[0],
      destinationCompany: store.companies[1],
      items: const [TripItem(id: 'r1', itemName: 'Coils', quantity: 2, unit: 'pcs')],
      distanceKm: 15,
      baseCharge: 1800,
    );

    store.hydrateFromRemote({
      'companies': [],
      'customers': [],
      'trips': [
        {
          'id': trip.id,
          'trip_code': trip.tripCode,
          'trip_date': '2026-12-24',
          'pickup_location_name': 'Alpha Metals',
          'destination_location_name': 'Beta Tools',
          'distance_km': 15,
          'base_charge': 2400,
          'additional_charge': 0,
          'status': 'Completed',
          'version': trip.version + 2,
        },
      ],
      'trip_items': [],
      'payments': [],
      'fuel_records': [],
      'expenses': [],
    });

    expect(store.conflictCount, 1);
    final kept = store.trips.firstWhere((t) => t.id == trip.id);
    expect(kept.syncStatus, SyncStatus.conflict);
    expect(kept.baseCharge, 1800);
    expect(store.outbox.any((o) => o.entityId == trip.id), isTrue);

    // Resolving keepLocal rebases onto server version so next OCC upsert succeeds.
    final conflictId = store.conflicts.first.id;
    store.resolveConflict(conflictId: conflictId, keepLocal: true);
    expect(store.conflictCount, 0);
    final rebased = store.trips.firstWhere((t) => t.id == trip.id);
    expect(rebased.version, trip.version + 2);
    expect(rebased.syncStatus, SyncStatus.pending);
  });

  test('Snapshot persistence preserves conflicts and version fields', () {
    final store1 = _createStoreWithCompanies();
    final trip = store1.addTrip(
      tripDate: DateTime(2026, 12, 25),
      pickupCompany: store1.companies[0],
      destinationCompany: store1.companies[1],
      items: const [TripItem(id: 's1', itemName: 'Parts', quantity: 3, unit: 'boxes')],
      distanceKm: 12,
      baseCharge: 1200,
    );
    store1.recordVersionConflict(
      entityType: 'trip',
      entityId: trip.id,
      remoteVersion: 3,
      remoteSummary: 'Server v3',
    );
    final json = store1.exportSnapshotJson();

    final store2 = AppStore.empty();
    store2.importSnapshotJson(json);
    expect(store2.conflictCount, 1);
    expect(store2.conflicts.first.remoteVersion, 3);
  });

  test('updateTripStatus and softDeleteTrip keep server base version', () {
    final store = _createStoreWithCompanies();
    final trip = store.addTrip(
      tripDate: DateTime(2026, 12, 26),
      pickupCompany: store.companies[0],
      destinationCompany: store.companies[1],
      items: const [TripItem(id: 'v1', itemName: 'Bolts', quantity: 2, unit: 'boxes')],
      distanceKm: 10,
      baseCharge: 1000,
    );
    expect(trip.version, 1);

    final opIdAfterAdd = store.outbox.firstWhere((o) => o.entityId == trip.id).id;
    store.updateTripStatus(trip.id, TripStatus.completed);

    final updated = store.trips.firstWhere((t) => t.id == trip.id);
    expect(updated.version, 1);
    expect(updated.syncStatus, SyncStatus.pending);
    final opIdAfterEdit = store.outbox.firstWhere((o) => o.entityId == trip.id).id;
    expect(opIdAfterEdit, isNot(equals(opIdAfterAdd)));

    store.softDeleteTrip(trip.id);
    final deleted = store.allTripsIncludingDeleted.firstWhere((t) => t.id == trip.id);
    expect(deleted.version, 1);
  });

  test('resolveConflict rebases keepLocal strictly onto authoritative remoteVersion', () {
    final store = _createStoreWithCompanies();
    final trip = store.addTrip(
      tripDate: DateTime(2026, 12, 26),
      pickupCompany: store.companies[0],
      destinationCompany: store.companies[1],
      items: const [TripItem(id: 'rc1', itemName: 'Pipe', quantity: 1, unit: 'pcs')],
      distanceKm: 8,
      baseCharge: 900,
    );
    final conflict = SyncConflict(
      id: 'conf-authoritative',
      entityType: 'trip',
      entityId: trip.id,
      localVersion: 5,
      remoteVersion: 2,
      localSummary: 'Local v5',
      remoteSummary: 'Server v2',
      detectedAt: DateTime(2026, 12, 26),
    );
    final jsonWithConflict = store.exportSnapshotJson();
    final store2 = AppStore.empty()..importSnapshotJson(jsonWithConflict);
    // Record conflict with localVersion > remoteVersion to verify remoteVersion wins.
    store2.recordVersionConflict(
      entityType: conflict.entityType,
      entityId: conflict.entityId,
      remoteVersion: conflict.remoteVersion,
      remoteSummary: conflict.remoteSummary,
    );
    // Even if local had a higher version number, keeping local must rebase to remoteVersion (2).
    store2.resolveConflict(conflictId: store2.conflicts.first.id, keepLocal: true);
    expect(store2.trips.firstWhere((t) => t.id == trip.id).version, 2);
    expect(store2.trips.firstWhere((t) => t.id == trip.id).syncStatus, SyncStatus.pending);
  });

  test('In-flight edit survives older upload ack and stays pending', () async {
    final store = _createStoreWithCompanies();
    final trip = store.addTrip(
      tripDate: DateTime(2026, 12, 27),
      pickupCompany: store.companies[0],
      destinationCompany: store.companies[1],
      items: const [TripItem(id: 'if1', itemName: 'Tiles', quantity: 5, unit: 'boxes')],
      distanceKm: 14,
      baseCharge: 1400,
    );
    final gate = Completer<void>();
    final sentVersions = <int>[];
    final firstOpId = store.outbox.firstWhere((o) => o.entityId == trip.id).id;

    final syncFuture = store.syncNow(
      upsertHandler: (entityType, payload) async {
        if (entityType == 'trip') {
          sentVersions.add(payload['version'] as int);
          await gate.future;
          return {'status': 'synced', 'version': 2, 'updated_at': '2027-01-01T12:00:00Z'};
        }
        return {'status': 'synced', 'version': 1};
      },
    );

    // Edit trip while first upload is still in flight.
    store.updateTripStatus(trip.id, TripStatus.completed);
    final newerOpId = store.outbox.firstWhere((o) => o.entityId == trip.id).id;
    expect(newerOpId, isNot(equals(firstOpId)));

    // Complete the older upload ack deterministically.
    gate.complete();
    await syncFuture;

    expect(sentVersions, [1]);
    // Newer outbox operation must still exist and trip must remain pending.
    expect(store.outbox.any((o) => o.entityId == trip.id && o.id == newerOpId), isTrue);
    final afterAck = store.trips.firstWhere((t) => t.id == trip.id);
    expect(afterAck.syncStatus, SyncStatus.pending);
    expect(afterAck.version, 2);

    // Next sync uploads the newer edit with the updated server base version (2).
    final syncedNext = await store.syncNow(
      upsertHandler: (entityType, payload) async {
        if (entityType == 'trip') {
          sentVersions.add(payload['version'] as int);
          return {'status': 'synced', 'version': 3, 'updated_at': '2027-01-01T12:01:00Z'};
        }
        return {'status': 'synced', 'version': 1};
      },
    );
    expect(syncedNext, 1);
    expect(sentVersions, [1, 2]);
    expect(store.outbox.where((o) => o.entityId == trip.id), isEmpty);
    final finalTrip = store.trips.firstWhere((t) => t.id == trip.id);
    expect(finalTrip.syncStatus, SyncStatus.synced);
    expect(finalTrip.version, 3);
  });

  test('Failed upload retains exact pending operation without duplicating on retry', () async {
    final store = _createStoreWithCompanies();
    final trip = store.addTrip(
      tripDate: DateTime(2026, 12, 28),
      pickupCompany: store.companies[0],
      destinationCompany: store.companies[1],
      items: const [TripItem(id: 'fl1', itemName: 'Cement', quantity: 10, unit: 'bags')],
      distanceKm: 9,
      baseCharge: 950,
    );
    final opId = store.outbox.firstWhere((o) => o.entityId == trip.id).id;

    await store.syncNow(
      upsertHandler: (entityType, payload) async {
        if (entityType == 'trip') {
          throw Exception('network down');
        }
        return {'status': 'synced', 'version': 1};
      },
    );

    expect(store.outbox.where((o) => o.entityId == trip.id).length, 1);
    final retained = store.outbox.firstWhere((o) => o.entityId == trip.id);
    expect(retained.id, opId);
    expect(retained.retryCount, 1);
    expect(store.trips.firstWhere((t) => t.id == trip.id).syncStatus, SyncStatus.pending);
  });
}
