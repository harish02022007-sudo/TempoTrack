import 'package:flutter_test/flutter_test.dart';
import 'package:tempotrack_mobile/core/database/app_store.dart';
import 'package:tempotrack_mobile/core/models/business_models.dart';

AppStore _createStoreWithCompanies() {
  final store = AppStore();
  store.addCompany(name: 'Company A', contactPerson: 'Owner A', phone: '9000000001', location: 'Chennai');
  store.addCompany(name: 'Company B', contactPerson: 'Owner B', phone: '9000000002', location: 'Guindy');
  return store;
}

void main() {
  test('AppStore starts completely empty with zero sample data', () {
    final store = AppStore();
    expect(store.companies, isEmpty);
    expect(store.trips, isEmpty);
    expect(store.payments, isEmpty);
    expect(store.fuelRecords, isEmpty);
    expect(store.expenses, isEmpty);
  });

  test('Offline trip saves locally with multiple goods and queues in Outbox', () {
    final store = _createStoreWithCompanies();
    store.toggleOnlineStatus(); // go offline
    final initialTrips = store.trips.length;
    final initialQueue = store.pendingSyncCount;

    final trip = store.addTrip(
      tripDate: DateTime(2026, 12, 21),
      pickupCompany: store.companies[0],
      destinationCompany: store.companies[1],
      items: const [
        TripItem(id: 'x1', itemName: 'Metal rods', quantity: 500, unit: 'kg'),
        TripItem(id: 'x2', itemName: 'Patterns', quantity: 2, unit: 'units'),
      ],
      distanceKm: 25,
      baseCharge: 1800,
      additionalCharge: 200,
    );

    expect(store.trips.length, initialTrips + 1);
    expect(trip.totalRevenue, 2000);
    expect(trip.items.length, 2);
    expect(trip.syncStatus, SyncStatus.pending);
    expect(store.pendingSyncCount, initialQueue + 1);
  });

  test('Sync pauses offline and preserves local records when syncing online', () async {
    final store = _createStoreWithCompanies();
    store.toggleOnlineStatus(); // offline
    final pausedCount = await store.syncNow();
    expect(pausedCount, 0);
    expect(store.pendingSyncCount, greaterThan(0));

    final companyCountBeforeSync = store.companies.length;
    store.toggleOnlineStatus(); // back online
    final syncedCount = await store.syncNow();
    expect(syncedCount, greaterThan(0));
    expect(store.pendingSyncCount, 0);
    expect(store.companies.length, companyCountBeforeSync);
  });

  test('Overpayment is rejected and Dec/Jan partial payments reconcile cleanly', () {
    final store = _createStoreWithCompanies();
    final trip = store.addTrip(
      tripDate: DateTime(2026, 12, 10),
      pickupCompany: store.companies[0],
      destinationCompany: store.companies[1],
      items: const [TripItem(id: 'g1', itemName: 'Steel', quantity: 100, unit: 'kg')],
      distanceKm: 20,
      baseCharge: 2000,
    );

    store.addPayment(
      tripId: trip.id,
      paymentDate: DateTime(2026, 12, 12),
      amount: 1000,
      method: PaymentMethod.cash,
    );
    expect(store.balanceForTrip(trip), 1000);

    expect(
      () => store.addPayment(
        tripId: trip.id,
        paymentDate: DateTime(2026, 12, 15),
        amount: 1500,
        method: PaymentMethod.upi,
      ),
      throwsArgumentError,
    );

    store.addPayment(
      tripId: trip.id,
      paymentDate: DateTime(2027, 1, 5),
      amount: 1000,
      method: PaymentMethod.upi,
    );
    expect(store.balanceForTrip(trip), 0);
  });

  test('Fuel purchase auto-calculates total = litres * pricePerLitre', () {
    final store = AppStore();
    final fuel = store.addFuelRecord(
      purchaseDate: DateTime(2026, 12, 15),
      fuelStation: 'Test Pump',
      litres: 15,
      pricePerLitre: 100,
    );
    expect(fuel.totalAmount, 1500.0);
  });
}
