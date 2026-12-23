import 'package:flutter_test/flutter_test.dart';
import 'package:tempotrack_mobile/core/database/app_store.dart';
import 'package:tempotrack_mobile/core/models/business_models.dart';

void main() {
  test('Supports House -> House, House -> Company, Shop -> Warehouse & one-time customer', () {
    final store = AppStore();

    final houseTrip = store.addFlexibleTrip(
      tripDate: DateTime(2026, 12, 24),
      tripCategory: TripCategory.houseShifting,
      pickupLocationType: LocationType.house,
      pickupLocationName: 'Rajesh House',
      pickupAddress: 'Gandhipuram, Coimbatore',
      destinationLocationType: LocationType.house,
      destinationLocationName: 'New Residence',
      destinationAddress: 'RS Puram, Coimbatore',
      items: const [
        TripItem(id: 'f1', itemName: 'Sofa', quantity: 1, unit: 'pieces'),
        TripItem(id: 'f2', itemName: 'Cardboard Boxes', quantity: 12, unit: 'pieces'),
      ],
      distanceKm: 8,
      baseCharge: 2500,
    );

    expect(houseTrip.pickupLocationType, LocationType.house);
    expect(houseTrip.destinationLocationType, LocationType.house);
    expect(houseTrip.tripCategory, TripCategory.houseShifting);
    expect(houseTrip.pickupCustomerId, isNull); // one-time customer!
    expect(houseTrip.items.length, 2);

    final mixedTrip = store.addFlexibleTrip(
      tripDate: DateTime(2026, 12, 24),
      tripCategory: TripCategory.commercialDelivery,
      pickupLocationType: LocationType.shop,
      pickupLocationName: 'Sri Lakshmi Furniture',
      destinationLocationType: LocationType.warehouse,
      destinationLocationName: 'Main Depot',
      items: const [TripItem(id: 'm1', itemName: 'Dining Table', quantity: 2, unit: 'pieces')],
      distanceKm: 14,
      baseCharge: 1800,
    );
    expect(mixedTrip.pickupLocationType, LocationType.shop);
    expect(mixedTrip.destinationLocationType, LocationType.warehouse);
  });

  test('Soft-deleting a saved customer preserves historical trip snapshot intact', () {
    final store = AppStore();
    final cust = store.addCustomer(
      customerType: CustomerType.individual,
      customerName: 'Rajesh Kumar',
      phone: '9840012345',
      address: 'Gandhipuram, Coimbatore',
    );

    expect(store.findDuplicateCustomer('rajesh kumar', ''), isNotNull);

    final trip = store.addFlexibleTrip(
      tripDate: DateTime(2026, 12, 24),
      tripCategory: TripCategory.houseShifting,
      pickupLocationType: LocationType.house,
      pickupCustomerId: cust.id,
      pickupLocationName: cust.customerName,
      pickupAddress: cust.address,
      destinationLocationType: LocationType.company,
      destinationLocationName: 'ABC Engineering',
      destinationAddress: 'Peelamedu, Coimbatore',
      items: const [TripItem(id: 'h1', itemName: 'Washing Machine', quantity: 1, unit: 'pieces')],
      distanceKm: 11,
      baseCharge: 1600,
    );

    store.softDeleteCustomer(cust.id);
    expect(store.customers, isEmpty);
    // Trip snapshot remains completely intact!
    final stored = store.trips.firstWhere((t) => t.id == trip.id);
    expect(stored.pickupCompanyName, 'Rajesh Kumar');
    expect(stored.pickupAddress, 'Gandhipuram, Coimbatore');
  });
}
