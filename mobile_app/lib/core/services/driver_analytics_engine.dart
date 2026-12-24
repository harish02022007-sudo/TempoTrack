import '../database/app_store.dart';
import '../models/business_models.dart';

/// All global date presets supported by the Driver Advanced Analytics Dashboard.
enum AnalyticsDatePreset {
  today,
  yesterday,
  thisWeek,
  lastWeek,
  thisMonth,
  lastMonth,
  last3Months,
  last6Months,
  thisYear,
  custom,
}

extension AnalyticsDatePresetX on AnalyticsDatePreset {
  String get label => switch (this) {
        AnalyticsDatePreset.today => 'Today',
        AnalyticsDatePreset.yesterday => 'Yesterday',
        AnalyticsDatePreset.thisWeek => 'This Week',
        AnalyticsDatePreset.lastWeek => 'Last Week',
        AnalyticsDatePreset.thisMonth => 'This Month',
        AnalyticsDatePreset.lastMonth => 'Last Month',
        AnalyticsDatePreset.last3Months => 'Last 3 Months',
        AnalyticsDatePreset.last6Months => 'Last 6 Months',
        AnalyticsDatePreset.thisYear => 'This Year',
        AnalyticsDatePreset.custom => 'Custom Range',
      };

  DateRange resolve({DateTime? now, DateRange? customRange}) {
    final today = DateTime(
      (now ?? DateTime.now()).year,
      (now ?? DateTime.now()).month,
      (now ?? DateTime.now()).day,
    );
    switch (this) {
      case AnalyticsDatePreset.today:
        return DateRange(today, today);
      case AnalyticsDatePreset.yesterday:
        final y = today.subtract(const Duration(days: 1));
        return DateRange(y, y);
      case AnalyticsDatePreset.thisWeek:
        final monday = today.subtract(Duration(days: today.weekday - 1));
        return DateRange(monday, today);
      case AnalyticsDatePreset.lastWeek:
        final lastSun = today.subtract(Duration(days: today.weekday));
        final lastMon = lastSun.subtract(const Duration(days: 6));
        return DateRange(lastMon, lastSun);
      case AnalyticsDatePreset.thisMonth:
        return DateRange(
          DateTime(today.year, today.month, 1),
          DateTime(today.year, today.month + 1, 0),
        );
      case AnalyticsDatePreset.lastMonth:
        return DateRange(
          DateTime(today.year, today.month - 1, 1),
          DateTime(today.year, today.month, 0),
        );
      case AnalyticsDatePreset.last3Months:
        return DateRange(
          DateTime(today.year, today.month - 2, 1),
          DateTime(today.year, today.month + 1, 0),
        );
      case AnalyticsDatePreset.last6Months:
        return DateRange(
          DateTime(today.year, today.month - 5, 1),
          DateTime(today.year, today.month + 1, 0),
        );
      case AnalyticsDatePreset.thisYear:
        return DateRange(
          DateTime(today.year, 1, 1),
          DateTime(today.year, 12, 31),
        );
      case AnalyticsDatePreset.custom:
        return customRange ??
            DateRange(
              DateTime(today.year, today.month, 1),
              DateTime(today.year, today.month + 1, 0),
            );
    }
  }
}

class DateRange {
  final DateTime start;
  final DateTime end;

  const DateRange(this.start, this.end);

  bool contains(DateTime d) {
    final day = DateTime(d.year, d.month, d.day);
    final s = DateTime(start.year, start.month, start.day);
    final e = DateTime(end.year, end.month, end.day);
    return !day.isBefore(s) && !day.isAfter(e);
  }

  int get dayCount =>
      DateTime(end.year, end.month, end.day)
          .difference(DateTime(start.year, start.month, start.day))
          .inDays +
      1;

  DateRange get previousPeriod {
    final days = dayCount;
    final prevEnd = DateTime(start.year, start.month, start.day)
        .subtract(const Duration(days: 1));
    final prevStart = prevEnd.subtract(Duration(days: days - 1));
    return DateRange(prevStart, prevEnd);
  }
}

/// Year-Month key safe for cross-year comparisons.
class YearMonth implements Comparable<YearMonth> {
  final int year;
  final int month;

  const YearMonth(this.year, this.month);

  factory YearMonth.fromDate(DateTime d) => YearMonth(d.year, d.month);

  DateRange get range =>
      DateRange(DateTime(year, month, 1), DateTime(year, month + 1, 0));

  YearMonth addMonths(int delta) {
    final d = DateTime(year, month + delta, 1);
    return YearMonth(d.year, d.month);
  }

  String get shortLabel {
    const names = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'
    ];
    return '${names[month - 1]} ${year % 100}';
  }

  String get fullLabel {
    const names = [
      'January', 'February', 'March', 'April', 'May', 'June',
      'July', 'August', 'September', 'October', 'November', 'December'
    ];
    return '${names[month - 1]} $year';
  }

  @override
  int compareTo(YearMonth other) =>
      year != other.year ? year.compareTo(other.year) : month.compareTo(other.month);

  @override
  bool operator ==(Object other) =>
      other is YearMonth && other.year == year && other.month == month;

  @override
  int get hashCode => Object.hash(year, month);
}

enum CompanySortBy { tripCount, totalEarnings, avgEarnings, totalKm }

class PeriodKpis {
  final int totalTrips;
  final int completedTrips;
  final int plannedTrips;
  final int inProgressTrips;
  final int cancelledTrips;
  final double totalEarnings; // Completed trips only
  final double collectedPayments; // Actual recorded payments in period
  final double pendingPayments; // Completed earnings - payments (clamped >= 0 per trip)
  final double dieselExpenses;
  final double maintenanceExpenses;
  final double otherExpenses;
  final double totalExpenses;
  final double netProfit; // totalEarnings - totalExpenses
  final double totalKm;
  final double avgEarningsPerTrip;
  final double avgProfitPerTrip;
  final double revenuePerKm;
  final double expensePerKm;
  final double profitPerKm;
  final double totalLitres;
  final double? fuelCostPerKm; // null when litres or distance is 0

  const PeriodKpis({
    required this.totalTrips,
    required this.completedTrips,
    required this.plannedTrips,
    required this.inProgressTrips,
    required this.cancelledTrips,
    required this.totalEarnings,
    required this.collectedPayments,
    required this.pendingPayments,
    required this.dieselExpenses,
    required this.maintenanceExpenses,
    required this.otherExpenses,
    required this.totalExpenses,
    required this.netProfit,
    required this.totalKm,
    required this.avgEarningsPerTrip,
    required this.avgProfitPerTrip,
    required this.revenuePerKm,
    required this.expensePerKm,
    required this.profitPerKm,
    required this.totalLitres,
    this.fuelCostPerKm,
  });

  bool get hasAnyData =>
      totalTrips > 0 || collectedPayments > 0 || totalExpenses > 0;
}

class MonthComparison {
  final YearMonth monthA;
  final YearMonth monthB;
  final PeriodKpis kpisA;
  final PeriodKpis kpisB;

  const MonthComparison({
    required this.monthA,
    required this.monthB,
    required this.kpisA,
    required this.kpisB,
  });

  int get tripDiff => kpisB.totalTrips - kpisA.totalTrips;
  double get earningsDiff => kpisB.totalEarnings - kpisA.totalEarnings;
  double get expenseDiff => kpisB.totalExpenses - kpisA.totalExpenses;
  double get profitDiff => kpisB.netProfit - kpisA.netProfit;
  double get kmDiff => kpisB.totalKm - kpisA.totalKm;

  double? get tripPct => pctChange(kpisA.totalTrips.toDouble(), kpisB.totalTrips.toDouble());
  double? get earningsPct => pctChange(kpisA.totalEarnings, kpisB.totalEarnings);
  double? get expensePct => pctChange(kpisA.totalExpenses, kpisB.totalExpenses);
  double? get profitPct => pctChange(kpisA.netProfit, kpisB.netProfit);
  double? get kmPct => pctChange(kpisA.totalKm, kpisB.totalKm);

  /// Determines which month performed better by Net Profit (tie-breaker: Earnings).
  String get betterMonthLabel {
    if (!kpisA.hasAnyData && !kpisB.hasAnyData) return 'No records in either month';
    if (kpisB.netProfit > kpisA.netProfit) return monthB.fullLabel;
    if (kpisA.netProfit > kpisB.netProfit) return monthA.fullLabel;
    if (kpisB.totalEarnings > kpisA.totalEarnings) return monthB.fullLabel;
    if (kpisA.totalEarnings > kpisB.totalEarnings) return monthA.fullLabel;
    return 'Equal Performance';
  }
}

class CompanyMetric {
  final String companyKey; // normalized lower-case name for deduplication
  final String displayName;
  final int tripCount; // unique trip IDs only
  final int completedTripCount;
  final double tripSharePct; // % of total company-associated trip visits
  final double totalKm;
  final double totalEarnings; // completed trips only
  final double avgEarningsPerTrip;
  final double revenueSharePct;
  final double collectedPayments;
  final double pendingPayments;
  final List<TripRecord> trips;

  const CompanyMetric({
    required this.companyKey,
    required this.displayName,
    required this.tripCount,
    required this.completedTripCount,
    required this.tripSharePct,
    required this.totalKm,
    required this.totalEarnings,
    required this.avgEarningsPerTrip,
    required this.revenueSharePct,
    required this.collectedPayments,
    required this.pendingPayments,
    required this.trips,
  });
}

class ExpenseCategoryMetric {
  final String category;
  final double amount;
  final double sharePct;
  final int count;
  final bool isFuel;

  const ExpenseCategoryMetric({
    required this.category,
    required this.amount,
    required this.sharePct,
    required this.count,
    this.isFuel = false,
  });
}

class MonthlyTrendPoint {
  final YearMonth month;
  final PeriodKpis kpis;

  const MonthlyTrendPoint(this.month, this.kpis);
}

class CompanyMonthRow {
  final String companyName;
  final Map<YearMonth, int> tripCountsByMonth;
  final Map<YearMonth, double> revenueByMonth;

  const CompanyMonthRow({
    required this.companyName,
    required this.tripCountsByMonth,
    required this.revenueByMonth,
  });

  int totalTrips(List<YearMonth> months) =>
      months.fold(0, (s, m) => s + (tripCountsByMonth[m] ?? 0));
}

class LocationMetric {
  final String name;
  final LocationType type;
  final int count;

  const LocationMetric({
    required this.name,
    required this.type,
    required this.count,
  });
}

/// Safe percentage change helper — never divides by zero.
double? pctChange(double previous, double current) {
  if (previous == 0) return null;
  return ((current - previous) / previous.abs()) * 100.0;
}

/// Indian Rupee / Indian numbering format (e.g. ₹1,23,450 or -₹4,500).
String formatInr(double value, {bool decimals = false}) {
  final negative = value < 0;
  final absVal = value.abs();
  final fixed = decimals ? absVal.toStringAsFixed(2) : absVal.round().toString();
  final parts = fixed.split('.');
  final intPart = parts[0];
  final formattedInt = _groupIndian(intPart);
  final suffix = parts.length > 1 ? '.${parts[1]}' : '';
  return '${negative ? '-' : ''}₹$formattedInt$suffix';
}

String _groupIndian(String digits) {
  if (digits.length <= 3) return digits;
  final last3 = digits.substring(digits.length - 3);
  var rest = digits.substring(0, digits.length - 3);
  final groups = <String>[];
  while (rest.length > 2) {
    groups.insert(0, rest.substring(rest.length - 2));
    rest = rest.substring(0, rest.length - 2);
  }
  if (rest.isNotEmpty) groups.insert(0, rest);
  return '${groups.join(',')},$last3';
}

/// Pure Dart, unit-testable analytics engine calculating strictly from
/// the authenticated driver's real AppStore / Supabase PostgreSQL records.
class DriverAnalyticsEngine {
  final AppStore store;

  DriverAnalyticsEngine(this.store);

  /// Computes exact KPIs for any date range without double counting.
  PeriodKpis computeKpis(DateRange range) {
    final periodTrips = store.trips.where((t) => range.contains(t.tripDate)).toList();
    final completed = periodTrips.where((t) => t.status == TripStatus.completed).toList();
    final planned = periodTrips.where((t) => t.status == TripStatus.planned).length;
    final inProgress = periodTrips.where((t) => t.status == TripStatus.inProgress).length;
    final cancelled = periodTrips.where((t) => t.status == TripStatus.cancelled).length;

    final earnings = completed.fold(0.0, (s, t) => s + t.totalRevenue);
    final km = completed.fold(0.0, (s, t) => s + t.distanceKm);

    final collected = store.payments
        .where((p) => range.contains(p.paymentDate))
        .fold(0.0, (s, p) => s + p.amount);

    // Pending is strictly based on completed trips in this period minus ALL valid payments for those trips.
    final pending = completed.fold(0.0, (s, t) => s + store.balanceForTrip(t));

    final periodFuel = store.fuelRecords.where((f) => range.contains(f.purchaseDate)).toList();
    final diesel = periodFuel.fold(0.0, (s, f) => s + f.totalAmount);
    final litres = periodFuel.fold(0.0, (s, f) => s + f.litres);

    final periodExpenses = store.expenses.where((e) => range.contains(e.expenseDate)).toList();
    final maintenance = periodExpenses
        .where((e) => kMaintenanceCategories.contains(e.category))
        .fold(0.0, (s, e) => s + e.amount);
    final other = periodExpenses
        .where((e) => !kMaintenanceCategories.contains(e.category))
        .fold(0.0, (s, e) => s + e.amount);

    final totalExpenses = diesel + maintenance + other;
    final netProfit = earnings - totalExpenses;

    return PeriodKpis(
      totalTrips: periodTrips.length,
      completedTrips: completed.length,
      plannedTrips: planned,
      inProgressTrips: inProgress,
      cancelledTrips: cancelled,
      totalEarnings: earnings,
      collectedPayments: collected,
      pendingPayments: pending,
      dieselExpenses: diesel,
      maintenanceExpenses: maintenance,
      otherExpenses: other,
      totalExpenses: totalExpenses,
      netProfit: netProfit,
      totalKm: km,
      avgEarningsPerTrip: completed.isEmpty ? 0 : earnings / completed.length,
      avgProfitPerTrip: completed.isEmpty ? 0 : netProfit / completed.length,
      revenuePerKm: km <= 0 ? 0 : earnings / km,
      expensePerKm: km <= 0 ? 0 : totalExpenses / km,
      profitPerKm: km <= 0 ? 0 : netProfit / km,
      totalLitres: litres,
      fuelCostPerKm: (diesel > 0 && km > 0) ? diesel / km : null,
    );
  }

  /// Compares any two YearMonths (supports cross-year comparisons).
  MonthComparison compareMonths(YearMonth a, YearMonth b) => MonthComparison(
        monthA: a,
        monthB: b,
        kpisA: computeKpis(a.range),
        kpisB: computeKpis(b.range),
      );

  /// Returns monthly KPI trend series ending at [endMonth] spanning [monthCount] months.
  List<MonthlyTrendPoint> monthlyTrend({
    required YearMonth endMonth,
    int monthCount = 6,
  }) {
    final points = <MonthlyTrendPoint>[];
    for (var i = monthCount - 1; i >= 0; i--) {
      final ym = endMonth.addMonths(-i);
      points.add(MonthlyTrendPoint(ym, computeKpis(ym.range)));
    }
    return points;
  }

  /// Company-wise frequency & revenue analytics.
  /// Strict rules:
  ///   * ONLY trips with locationType == LocationType.company at pickup or destination.
  ///   * House/residential & unrelated personal trips are excluded.
  ///   * If the same company appears on BOTH ends of a trip, the trip ID is counted ONCE.
  List<CompanyMetric> companyMetrics(
    DateRange range, {
    CompanySortBy sortBy = CompanySortBy.tripCount,
  }) {
    final periodTrips = store.trips.where((t) => range.contains(t.tripDate)).toList();
    final tripsByCompany = <String, Map<String, TripRecord>>{};
    final displayNames = <String, String>{};

    void recordVisit(String rawName, TripRecord trip) {
      final trimmed = rawName.trim();
      if (trimmed.isEmpty) return;
      final key = trimmed.toLowerCase();
      displayNames.putIfAbsent(key, () => trimmed);
      tripsByCompany.putIfAbsent(key, () => {})[trip.id] = trip;
    }

    for (final trip in periodTrips) {
      if (trip.pickupLocationType == LocationType.company) {
        recordVisit(trip.pickupCompanyName, trip);
      }
      if (trip.destinationLocationType == LocationType.company) {
        recordVisit(trip.destinationCompanyName, trip);
      }
    }

    final totalVisits = tripsByCompany.values.fold(0, (s, m) => s + m.length);
    final totalRevenue = tripsByCompany.values.fold<double>(
      0,
      (s, m) =>
          s +
          m.values
              .where((t) => t.status == TripStatus.completed)
              .fold(0.0, (ts, t) => ts + t.totalRevenue),
    );

    final metrics = <CompanyMetric>[];
    for (final entry in tripsByCompany.entries) {
      final uniqueTrips = entry.value.values.toList()
        ..sort((a, b) => b.tripDate.compareTo(a.tripDate));
      final completed =
          uniqueTrips.where((t) => t.status == TripStatus.completed).toList();
      final km = completed.fold(0.0, (s, t) => s + t.distanceKm);
      final earnings = completed.fold(0.0, (s, t) => s + t.totalRevenue);
      final collected =
          uniqueTrips.fold(0.0, (s, t) => s + store.paidForTrip(t.id));
      final pending =
          completed.fold(0.0, (s, t) => s + store.balanceForTrip(t));

      metrics.add(CompanyMetric(
        companyKey: entry.key,
        displayName: displayNames[entry.key]!,
        tripCount: uniqueTrips.length,
        completedTripCount: completed.length,
        tripSharePct: totalVisits == 0 ? 0 : (uniqueTrips.length / totalVisits) * 100,
        totalKm: km,
        totalEarnings: earnings,
        avgEarningsPerTrip: completed.isEmpty ? 0 : earnings / completed.length,
        revenueSharePct: totalRevenue == 0 ? 0 : (earnings / totalRevenue) * 100,
        collectedPayments: collected,
        pendingPayments: pending,
        trips: uniqueTrips,
      ));
    }

    metrics.sort((a, b) => switch (sortBy) {
          CompanySortBy.tripCount => b.tripCount.compareTo(a.tripCount),
          CompanySortBy.totalEarnings => b.totalEarnings.compareTo(a.totalEarnings),
          CompanySortBy.avgEarnings => b.avgEarningsPerTrip.compareTo(a.avgEarningsPerTrip),
          CompanySortBy.totalKm => b.totalKm.compareTo(a.totalKm),
        });
    return metrics;
  }

  /// Month-to-month company matrix for multi-series comparison charts.
  List<CompanyMonthRow> companyMonthMatrix(List<YearMonth> months) {
    final map = <String, Map<YearMonth, Set<String>>>{};
    final revMap = <String, Map<YearMonth, double>>{};
    final names = <String, String>{};

    void add(String rawName, YearMonth ym, TripRecord trip) {
      final trimmed = rawName.trim();
      if (trimmed.isEmpty) return;
      final key = trimmed.toLowerCase();
      names.putIfAbsent(key, () => trimmed);
      final seen = map.putIfAbsent(key, () => {}).putIfAbsent(ym, () => {});
      final alreadyCounted = seen.contains(trip.id);
      seen.add(trip.id);
      if (!alreadyCounted && trip.status == TripStatus.completed) {
        final rm = revMap.putIfAbsent(key, () => {});
        rm[ym] = (rm[ym] ?? 0) + trip.totalRevenue;
      }
    }

    for (final ym in months) {
      final range = ym.range;
      for (final trip in store.trips.where((t) => range.contains(t.tripDate))) {
        if (trip.pickupLocationType == LocationType.company) {
          add(trip.pickupCompanyName, ym, trip);
        }
        if (trip.destinationLocationType == LocationType.company) {
          add(trip.destinationCompanyName, ym, trip);
        }
      }
    }

    final rows = map.entries.map((entry) {
      final counts = <YearMonth, int>{};
      final revs = <YearMonth, double>{};
      for (final ym in months) {
        counts[ym] = entry.value[ym]?.length ?? 0;
        revs[ym] = revMap[entry.key]?[ym] ?? 0;
      }
      return CompanyMonthRow(
        companyName: names[entry.key]!,
        tripCountsByMonth: counts,
        revenueByMonth: revs,
      );
    }).toList()
      ..sort((a, b) => b.totalTrips(months).compareTo(a.totalTrips(months)));

    return rows;
  }

  /// Generates factual, data-backed insights from the last two months in [months].
  List<String> generateCompanyInsights(List<YearMonth> months) {
    if (months.length < 2) return const [];
    final prev = months[months.length - 2];
    final curr = months.last;
    final rows = companyMonthMatrix(months);
    final insights = <String>[];

    for (final row in rows.take(4)) {
      final a = row.tripCountsByMonth[prev] ?? 0;
      final b = row.tripCountsByMonth[curr] ?? 0;
      if (a == 0 && b == 0) continue;
      if (b > a) {
        insights.add('${row.companyName} increased from $a to $b trip(s) in ${curr.shortLabel}.');
      } else if (b < a) {
        insights.add('${row.companyName} decreased from $a to $b trip(s) in ${curr.shortLabel}.');
      } else {
        insights.add('${row.companyName} remained steady at $b trip(s) across ${prev.shortLabel} & ${curr.shortLabel}.');
      }
    }
    return insights;
  }

  /// Expense breakdown including Diesel/Fuel + all recorded expense categories.
  List<ExpenseCategoryMetric> expenseBreakdown(DateRange range) {
    final fuelList = store.fuelRecords.where((f) => range.contains(f.purchaseDate)).toList();
    final fuelTotal = fuelList.fold(0.0, (s, f) => s + f.totalAmount);

    final byCat = <String, double>{};
    final countByCat = <String, int>{};

    for (final e in store.expenses.where((e) => range.contains(e.expenseDate))) {
      byCat[e.category] = (byCat[e.category] ?? 0) + e.amount;
      countByCat[e.category] = (countByCat[e.category] ?? 0) + 1;
    }

    final grandTotal = fuelTotal + byCat.values.fold(0.0, (s, v) => s + v);
    final list = <ExpenseCategoryMetric>[];

    if (fuelTotal > 0) {
      list.add(ExpenseCategoryMetric(
        category: 'Diesel / Fuel',
        amount: fuelTotal,
        sharePct: grandTotal == 0 ? 0 : (fuelTotal / grandTotal) * 100,
        count: fuelList.length,
        isFuel: true,
      ));
    }

    for (final entry in byCat.entries) {
      list.add(ExpenseCategoryMetric(
        category: entry.key,
        amount: entry.value,
        sharePct: grandTotal == 0 ? 0 : (entry.value / grandTotal) * 100,
        count: countByCat[entry.key] ?? 0,
      ));
    }

    list.sort((a, b) => b.amount.compareTo(a.amount));
    return list;
  }

  /// Trip counts grouped by weekday (1 = Mon ... 7 = Sun).
  Map<int, int> weekdayCounts(DateRange range) {
    final counts = {1: 0, 2: 0, 3: 0, 4: 0, 5: 0, 6: 0, 7: 0};
    for (final t in store.trips.where((t) => range.contains(t.tripDate))) {
      counts[t.tripDate.weekday] = (counts[t.tripDate.weekday] ?? 0) + 1;
    }
    return counts;
  }

  /// Trip distance buckets: Short (<15 km), Medium (15-50 km), Long (>50 km).
  Map<String, int> distanceBuckets(DateRange range) {
    int short = 0, medium = 0, long = 0;
    for (final t in store.trips.where((t) => range.contains(t.tripDate))) {
      if (t.distanceKm < 15) {
        short++;
      } else if (t.distanceKm <= 50) {
        medium++;
      } else {
        long++;
      }
    }
    return {'< 15 km': short, '15–50 km': medium, '> 50 km': long};
  }

  /// Daily trip count map for heatmap / daily trend.
  Map<DateTime, int> dailyTripCounts(DateRange range) {
    final counts = <DateTime, int>{};
    for (final t in store.trips.where((t) => range.contains(t.tripDate))) {
      final day = DateTime(t.tripDate.year, t.tripDate.month, t.tripDate.day);
      counts[day] = (counts[day] ?? 0) + 1;
    }
    return counts;
  }

  /// Location-type frequency for pickups & destinations (includes House/Shop/Warehouse/Company).
  Map<LocationType, int> locationTypeCounts(DateRange range, {required bool isPickup}) {
    final counts = {for (final t in LocationType.values) t: 0};
    for (final trip in store.trips.where((t) => range.contains(t.tripDate))) {
      final type = isPickup ? trip.pickupLocationType : trip.destinationLocationType;
      counts[type] = (counts[type] ?? 0) + 1;
    }
    return counts;
  }

  /// Top pickup or destination names regardless of location type.
  List<LocationMetric> topLocations(DateRange range, {required bool isPickup}) {
    final map = <String, LocationMetric>{};
    for (final trip in store.trips.where((t) => range.contains(t.tripDate))) {
      final name = (isPickup ? trip.pickupCompanyName : trip.destinationCompanyName).trim();
      final type = isPickup ? trip.pickupLocationType : trip.destinationLocationType;
      if (name.isEmpty) continue;
      final key = '${type.name}:${name.toLowerCase()}';
      final prev = map[key];
      map[key] = LocationMetric(name: name, type: type, count: (prev?.count ?? 0) + 1);
    }
    final list = map.values.toList()..sort((a, b) => b.count.compareTo(a.count));
    return list;
  }

  /// Generates RFC 4180 CSV report string for the selected report type.
  String buildCsvReport({
    required String reportType,
    required DateRange range,
    YearMonth? compareA,
    YearMonth? compareB,
  }) {
    final buf = StringBuffer();
    String esc(String v) => '"${v.replaceAll('"', '""')}"';

    switch (reportType) {
      case 'company_trips':
      case 'company_revenue':
        buf.writeln('Company,Trips,Completed,Distance (km),Revenue (INR),Avg/Trip (INR),Collected (INR),Pending (INR)');
        for (final c in companyMetrics(range)) {
          buf.writeln('${esc(c.displayName)},${c.tripCount},${c.completedTripCount},${c.totalKm.toStringAsFixed(1)},${c.totalEarnings.toStringAsFixed(2)},${c.avgEarningsPerTrip.toStringAsFixed(2)},${c.collectedPayments.toStringAsFixed(2)},${c.pendingPayments.toStringAsFixed(2)}');
        }
      case 'expenses':
        buf.writeln('Category,Entries,Amount (INR),Share (%)');
        for (final e in expenseBreakdown(range)) {
          buf.writeln('${esc(e.category)},${e.count},${e.amount.toStringAsFixed(2)},${e.sharePct.toStringAsFixed(1)}');
        }
      case 'comparison':
        final a = compareA ?? YearMonth.fromDate(DateTime.now()).addMonths(-1);
        final b = compareB ?? YearMonth.fromDate(DateTime.now());
        final cmp = compareMonths(a, b);
        buf.writeln('Metric,${esc(a.fullLabel)},${esc(b.fullLabel)}');
        buf.writeln('Total Trips,${cmp.kpisA.totalTrips},${cmp.kpisB.totalTrips}');
        buf.writeln('Earnings (INR),${cmp.kpisA.totalEarnings.toStringAsFixed(2)},${cmp.kpisB.totalEarnings.toStringAsFixed(2)}');
        buf.writeln('Collected (INR),${cmp.kpisA.collectedPayments.toStringAsFixed(2)},${cmp.kpisB.collectedPayments.toStringAsFixed(2)}');
        buf.writeln('Pending (INR),${cmp.kpisA.pendingPayments.toStringAsFixed(2)},${cmp.kpisB.pendingPayments.toStringAsFixed(2)}');
        buf.writeln('Expenses (INR),${cmp.kpisA.totalExpenses.toStringAsFixed(2)},${cmp.kpisB.totalExpenses.toStringAsFixed(2)}');
        buf.writeln('Net Profit (INR),${cmp.kpisA.netProfit.toStringAsFixed(2)},${cmp.kpisB.netProfit.toStringAsFixed(2)}');
        buf.writeln('Distance (km),${cmp.kpisA.totalKm.toStringAsFixed(1)},${cmp.kpisB.totalKm.toStringAsFixed(1)}');
      default:
        final k = computeKpis(range);
        buf.writeln('Metric,Value');
        buf.writeln('Total Trips,${k.totalTrips}');
        buf.writeln('Completed Trips,${k.completedTrips}');
        buf.writeln('Total Distance (km),${k.totalKm.toStringAsFixed(1)}');
        buf.writeln('Revenue Earned (INR),${k.totalEarnings.toStringAsFixed(2)}');
        buf.writeln('Collected Payments (INR),${k.collectedPayments.toStringAsFixed(2)}');
        buf.writeln('Pending Payments (INR),${k.pendingPayments.toStringAsFixed(2)}');
        buf.writeln('Diesel Expenses (INR),${k.dieselExpenses.toStringAsFixed(2)}');
        buf.writeln('Maintenance Expenses (INR),${k.maintenanceExpenses.toStringAsFixed(2)}');
        buf.writeln('Other Expenses (INR),${k.otherExpenses.toStringAsFixed(2)}');
        buf.writeln('Total Expenses (INR),${k.totalExpenses.toStringAsFixed(2)}');
        buf.writeln('Net Profit (INR),${k.netProfit.toStringAsFixed(2)}');
    }
    return buf.toString();
  }
}
