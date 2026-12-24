import 'package:flutter_test/flutter_test.dart';
import 'package:tempotrack_mobile/core/database/app_store.dart';
import 'package:tempotrack_mobile/core/models/business_models.dart';
import 'package:tempotrack_mobile/core/services/driver_analytics_engine.dart';

void main() {
  test('Company frequency deduplicates same company on both ends & excludes house trips', () {
    final store = AppStore();
    // Same company at both pickup & destination -> must count ONCE!
    store.addFlexibleTrip(
      tripDate: DateTime(2026, 11, 5),
      tripCategory: TripCategory.industrialGoods,
      pickupLocationType: LocationType.company,
      pickupLocationName: 'ABC Industries',
      destinationLocationType: LocationType.company,
      destinationLocationName: 'ABC Industries',
      items: const [TripItem(id: '1', itemName: 'Rods', quantity: 10, unit: 'kg')],
      distanceKm: 12,
      baseCharge: 2000,
    );
    // House-shifting trip -> MUST be excluded from company analytics!
    store.addFlexibleTrip(
      tripDate: DateTime(2026, 11, 8),
      tripCategory: TripCategory.houseShifting,
      pickupLocationType: LocationType.house,
      pickupLocationName: 'Rajesh House',
      destinationLocationType: LocationType.house,
      destinationLocationName: 'New Home',
      items: const [TripItem(id: '2', itemName: 'Sofa', quantity: 1, unit: 'pieces')],
      distanceKm: 8,
      baseCharge: 1500,
    );

    final engine = DriverAnalyticsEngine(store);
    final range = DateRange(DateTime(2026, 11, 1), DateTime(2026, 11, 30));
    final kpis = engine.computeKpis(range);
    final companies = engine.companyMetrics(range);

    expect(kpis.totalTrips, 2); // Overall includes house trip
    expect(kpis.totalEarnings, 3500);
    expect(companies.length, 1); // Only ABC Industries
    expect(companies.first.tripCount, 1); // Not double counted!
    expect(companies.first.totalEarnings, 2000);
  });

  test('Month comparison handles zero previous period and negative profit accurately', () {
    final store = AppStore();
    final t = store.addFlexibleTrip(
      tripDate: DateTime(2026, 11, 12),
      tripCategory: TripCategory.commercialDelivery,
      pickupLocationType: LocationType.shop,
      pickupLocationName: 'Shop A',
      destinationLocationType: LocationType.warehouse,
      destinationLocationName: 'Depot',
      items: const [TripItem(id: '1', itemName: 'Boxes', quantity: 5, unit: 'boxes')],
      distanceKm: 20,
      baseCharge: 1000,
    );
    store.addPayment(
      tripId: t.id,
      paymentDate: DateTime(2026, 11, 12),
      amount: 400,
      method: PaymentMethod.upi,
    );
    store.addExpense(
      expenseDate: DateTime(2026, 11, 14),
      category: 'Repairs',
      description: 'Brake repair',
      vendor: 'Garage',
      amount: 1600,
    );

    final engine = DriverAnalyticsEngine(store);
    final cmp = engine.compareMonths(
      const YearMonth(2026, 10),
      const YearMonth(2026, 11),
    );

    expect(cmp.earningsPct, isNull); // No division-by-zero when Oct is 0
    expect(cmp.kpisB.totalEarnings, 1000);
    expect(cmp.kpisB.collectedPayments, 400);
    expect(cmp.kpisB.pendingPayments, 600);
    expect(cmp.kpisB.netProfit, -600); // True negative profit!
    expect(formatInr(123450), '₹1,23,450');
    expect(formatInr(-600), '-₹600');
  });
}
