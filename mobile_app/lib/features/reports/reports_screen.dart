import 'package:material_ui/material_ui.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import '../../core/database/app_store.dart';
import '../../core/localization/app_strings.dart';
import '../../core/models/business_models.dart';
import '../../core/services/api_client.dart';
import '../../core/theme/app_theme.dart';
import '../analytics/widgets/analytics_charts.dart';

class ReportsScreen extends StatefulWidget {
  const ReportsScreen({super.key});

  @override
  State<ReportsScreen> createState() => _ReportsScreenState();
}

class _DaySummary {
  final DateTime date;
  int trips = 0;
  double distanceKm = 0;
  double revenue = 0;
  double collected = 0;
  double expenses = 0;

  _DaySummary(this.date);

  double get profit => revenue - expenses;
}

class _ReportsScreenState extends State<ReportsScreen> {
  DateTime _selectedMonth = DateTime(DateTime.now().year, DateTime.now().month, 1);
  int _dayWindow = 7; // 7, 14, or 30 days
  DateTime _compareDayA = DateTime.now().subtract(const Duration(days: 1));
  DateTime _compareDayB = DateTime.now();

  static const _monthsEn = [
    'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
  ];

  void _shiftMonth(int delta) {
    setState(() {
      _selectedMonth = DateTime(_selectedMonth.year, _selectedMonth.month + delta, 1);
    });
  }

  String _fmtMonth(DateTime d) => '${_monthsEn[d.month - 1]} ${d.year}';

  String _fmtDayShort(DateTime d) => '${d.day}/${d.month}';

  String _fmtRs(double v) {
    final neg = v < 0;
    final abs = v.abs().toStringAsFixed(0);
    return '${neg ? '-' : ''}₹$abs';
  }

  String _fmtDateFull(DateTime d) =>
      '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';

  Future<void> _downloadDayBillPdf({
    required DateTime date,
    required List<TripRecord> trips,
    required List<FuelRecord> fuel,
    required List<ExpenseRecord> expenses,
    required bool isTamil,
  }) async {
    final vehicleNo = AppStringsScope.of(context).store.vehicleNumber.trim();
    try {
      pw.ThemeData? pdfTheme;
      try {
        final baseFont = await PdfGoogleFonts.notoSansRegular();
        final boldFont = await PdfGoogleFonts.notoSansBold();
        pdfTheme = pw.ThemeData.withFont(base: baseFont, bold: boldFont);
      } catch (_) {}

      final doc = pw.Document(theme: pdfTheme);
      final primary = PdfColor.fromHex('#0F2A56');
      final accent = PdfColor.fromHex('#1D4ED8');
      final lightBg = PdfColor.fromHex('#F1F5F9');
      final borderCol = PdfColor.fromHex('#CBD5E1');
      final success = PdfColor.fromHex('#15803D');
      final danger = PdfColor.fromHex('#B91C1C');

      final totalRev = trips
          .where((t) => t.status != TripStatus.cancelled)
          .fold(0.0, (s, t) => s + t.totalRevenue);
      final totalKm = trips
          .where((t) => t.status != TripStatus.cancelled)
          .fold(0.0, (s, t) => s + t.distanceKm);
      final totalExp = fuel.fold(0.0, (s, f) => s + f.totalAmount) +
          expenses.fold(0.0, (s, e) => s + e.amount);
      final net = totalRev - totalExp;
      final dateLabel = _fmtDateFull(date);
      final driverName = ApiClient.currentUser?['full_name']?.toString() ?? 'TempoTrack Driver';
      final stamp =
          '${date.year}${date.month.toString().padLeft(2, '0')}${date.day.toString().padLeft(2, '0')}';

      doc.addPage(
        pw.MultiPage(
          pageFormat: PdfPageFormat.a4,
          margin: const pw.EdgeInsets.all(28),
          footer: (ctx) => pw.Align(
            alignment: pw.Alignment.centerRight,
            child: pw.Text(
              'Generated via TempoTrack  |  Page ${ctx.pageNumber} of ${ctx.pagesCount}',
              style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey600),
            ),
          ),
          build: (ctx) => [
            pw.Container(
              padding: const pw.EdgeInsets.all(16),
              decoration: pw.BoxDecoration(
                color: primary,
                borderRadius: pw.BorderRadius.circular(8),
              ),
              child: pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: [
                  pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.Text(
                        'TEMPOTRACK',
                        style: pw.TextStyle(
                          color: PdfColors.white,
                          fontSize: 19,
                          fontWeight: pw.FontWeight.bold,
                        ),
                      ),
                      pw.SizedBox(height: 2),
                      pw.Text(
                        'Daily Trip Bill & Expense Statement',
                        style: const pw.TextStyle(color: PdfColors.grey300, fontSize: 10),
                      ),
                    ],
                  ),
                  pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.end,
                    children: [
                      pw.Text(
                        'DATE: $dateLabel',
                        style: pw.TextStyle(
                          color: PdfColors.white,
                          fontSize: 11,
                          fontWeight: pw.FontWeight.bold,
                        ),
                      ),
                      pw.SizedBox(height: 2),
                      pw.Text(
                        'Driver: $driverName',
                        style: const pw.TextStyle(color: PdfColors.grey200, fontSize: 9),
                      ),
                      if (vehicleNo.isNotEmpty)
                        pw.Text(
                          'Vehicle No: $vehicleNo',
                          style: const pw.TextStyle(color: PdfColors.grey200, fontSize: 9),
                        ),
                      pw.Text(
                        'Trips: ${trips.length}  |  Distance: ${totalKm.toStringAsFixed(1)} km',
                        style: const pw.TextStyle(color: PdfColors.grey200, fontSize: 9),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            pw.SizedBox(height: 16),
            pw.Text(
              'TRIPS ON $dateLabel (${trips.length})',
              style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold, color: primary),
            ),
            pw.SizedBox(height: 6),
            if (trips.isEmpty)
              pw.Text('No trips recorded on this date.', style: const pw.TextStyle(fontSize: 10))
            else
              pw.TableHelper.fromTextArray(
                headerDecoration: pw.BoxDecoration(color: primary),
                headerStyle: pw.TextStyle(color: PdfColors.white, fontSize: 8, fontWeight: pw.FontWeight.bold),
                cellStyle: const pw.TextStyle(fontSize: 8),
                border: pw.TableBorder.all(color: borderCol, width: 0.5),
                cellPadding: const pw.EdgeInsets.symmetric(horizontal: 5, vertical: 5),
                headers: ['Trip Code', 'Route', 'Goods', 'KM', 'Base', 'Extra', 'Status', 'Total'],
                data: trips.map((t) {
                  final goods = t.items.map((i) => '${i.itemName} (${i.quantity} ${i.unit})').join(', ');
                  return [
                    t.tripCode,
                    '${t.pickupCompanyName} -> ${t.destinationCompanyName}',
                    goods.isEmpty ? '-' : goods,
                    t.distanceKm.toStringAsFixed(0),
                    t.baseCharge.toStringAsFixed(0),
                    t.additionalCharge.toStringAsFixed(0),
                    t.status.label,
                    'Rs. ${t.totalRevenue.toStringAsFixed(2)}',
                  ];
                }).toList(),
              ),
            if (fuel.isNotEmpty || expenses.isNotEmpty) ...[
              pw.SizedBox(height: 16),
              pw.Text(
                'FUEL & EXPENSES ON $dateLabel',
                style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold, color: primary),
              ),
              pw.SizedBox(height: 6),
              pw.TableHelper.fromTextArray(
                headerDecoration: pw.BoxDecoration(color: accent),
                headerStyle: pw.TextStyle(color: PdfColors.white, fontSize: 8, fontWeight: pw.FontWeight.bold),
                cellStyle: const pw.TextStyle(fontSize: 8),
                border: pw.TableBorder.all(color: borderCol, width: 0.5),
                cellPadding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 5),
                headers: ['Type', 'Details', 'Method', 'Amount'],
                data: [
                  ...fuel.map((f) => [
                        'Diesel',
                        '${f.fuelStation} (${f.litres} L x Rs.${f.pricePerLitre.toStringAsFixed(2)})',
                        f.method.label,
                        'Rs. ${f.totalAmount.toStringAsFixed(2)}',
                      ]),
                  ...expenses.map((e) => [
                        e.category,
                        e.description,
                        e.method.label,
                        'Rs. ${e.amount.toStringAsFixed(2)}',
                      ]),
                ],
              ),
            ],
            pw.SizedBox(height: 16),
            pw.Align(
              alignment: pw.Alignment.centerRight,
              child: pw.Container(
                width: 240,
                padding: const pw.EdgeInsets.all(12),
                decoration: pw.BoxDecoration(
                  color: lightBg,
                  borderRadius: pw.BorderRadius.circular(6),
                  border: pw.Border.all(color: borderCol, width: 0.8),
                ),
                child: pw.Column(
                  children: [
                    pw.Row(
                      mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                      children: [
                        pw.Text('Total Revenue:', style: const pw.TextStyle(fontSize: 9)),
                        pw.Text('Rs. ${totalRev.toStringAsFixed(2)}', style: pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold, color: success)),
                      ],
                    ),
                    pw.SizedBox(height: 4),
                    pw.Row(
                      mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                      children: [
                        pw.Text('Total Expenses:', style: const pw.TextStyle(fontSize: 9)),
                        pw.Text('Rs. ${totalExp.toStringAsFixed(2)}', style: pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold, color: danger)),
                      ],
                    ),
                    pw.Divider(color: borderCol, height: 12),
                    pw.Row(
                      mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                      children: [
                        pw.Text('Net Profit:', style: pw.TextStyle(fontSize: 11, fontWeight: pw.FontWeight.bold)),
                        pw.Text('Rs. ${net.toStringAsFixed(2)}', style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold, color: net >= 0 ? success : danger)),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      );

      final bytes = await doc.save();
      await Printing.sharePdf(bytes: bytes, filename: 'TempoTrack_DayBill_$stamp.pdf');
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: AppColors.danger,
          content: Text(isTamil ? 'பில் PDF உருவாக்க முடியவில்லை: $e' : 'Daily bill PDF failed: $e'),
        ),
      );
    }
  }

  void _showDayTripsSheet(BuildContext context, AppStore store, DateTime date, bool isTamil) {
    final target = DateTime(date.year, date.month, date.day);
    bool sameDay(DateTime d) =>
        d.year == target.year && d.month == target.month && d.day == target.day;

    final dayTrips = store.trips.where((t) => sameDay(t.tripDate)).toList()
      ..sort((a, b) => b.tripCode.compareTo(a.tripCode));
    final dayFuel = store.fuelRecords.where((f) => sameDay(f.purchaseDate)).toList();
    final dayExpenses = store.expenses.where((e) => sameDay(e.expenseDate)).toList();
    final totalRev = dayTrips
        .where((t) => t.status != TripStatus.cancelled)
        .fold(0.0, (s, t) => s + t.totalRevenue);
    final totalExp = dayFuel.fold(0.0, (s, f) => s + f.totalAmount) +
        dayExpenses.fold(0.0, (s, e) => s + e.amount);

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.55,
          minChildSize: 0.35,
          maxChildSize: 0.9,
          builder: (_, scrollCtrl) => ListView(
            controller: scrollCtrl,
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.calendar_today_rounded, size: 18, color: AppColors.primaryBlue),
                      const SizedBox(width: 8),
                      Text(
                        _fmtDateFull(target),
                        style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800),
                      ),
                    ],
                  ),
                  Chip(
                    label: Text(
                      isTamil ? '${dayTrips.length} பயணம்' : '${dayTrips.length} trip(s)',
                      style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700),
                    ),
                    visualDensity: VisualDensity.compact,
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      '${isTamil ? 'வருவாய்' : 'Revenue'}: ${_fmtRs(totalRev)}',
                      style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: AnalyticsPalette.earningsGreen),
                    ),
                  ),
                  Expanded(
                    child: Text(
                      '${isTamil ? 'செலவு' : 'Expenses'}: ${_fmtRs(totalExp)}',
                      style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: AnalyticsPalette.expenseRed),
                    ),
                  ),
                  Text(
                    '${isTamil ? 'லாபம்' : 'Net'}: ${_fmtRs(totalRev - totalExp)}',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w800,
                      color: (totalRev - totalExp) >= 0 ? AnalyticsPalette.earningsGreen : AnalyticsPalette.expenseRed,
                    ),
                  ),
                ],
              ),
              const Divider(height: 22),
              if (dayTrips.isNotEmpty || dayFuel.isNotEmpty || dayExpenses.isNotEmpty) ...[
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: () => _downloadDayBillPdf(
                      date: target,
                      trips: dayTrips,
                      fuel: dayFuel,
                      expenses: dayExpenses,
                      isTamil: isTamil,
                    ),
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.danger,
                      padding: const EdgeInsets.symmetric(vertical: 11),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    icon: const Icon(Icons.picture_as_pdf_rounded, size: 18),
                    label: Text(
                      isTamil
                          ? '${_fmtDateFull(target)} பில் பதிவிறக்கு (PDF)'
                          : 'Download Day Bill PDF (${_fmtDateFull(target)})',
                      style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
                    ),
                  ),
                ),
                const SizedBox(height: 14),
              ],
              Text(
                isTamil ? 'அன்றைய பயணங்கள் (${dayTrips.length})' : 'Trips on ${_fmtDateFull(target)} (${dayTrips.length})',
                style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 8),
              if (dayTrips.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: Text(
                    isTamil ? 'இந்த நாளில் பயணங்கள் எதுவும் இல்லை.' : 'No trips recorded on this date.',
                    style: const TextStyle(color: AppColors.secondaryText, fontSize: 13),
                  ),
                )
              else
                ...dayTrips.map(
                  (t) => Card(
                    margin: const EdgeInsets.only(bottom: 8),
                    child: ListTile(
                      title: Text(
                        '${t.pickupCompanyName} → ${t.destinationCompanyName}',
                        style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      subtitle: Text(
                        '${t.tripCode} • ${t.distanceKm.toStringAsFixed(0)} ${isTamil ? 'கி.மீ' : 'km'} • ${t.status.labelLocalized(isTamil)}'
                        '${t.items.isNotEmpty ? '\n${t.items.map((i) => '${i.itemName} (${i.quantity} ${i.unit})').join(', ')}' : ''}',
                        style: const TextStyle(fontSize: 11.5),
                      ),
                      trailing: Text(
                        _fmtRs(t.totalRevenue),
                        style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14, color: AnalyticsPalette.earningsGreen),
                      ),
                    ),
                  ),
                ),
              if (dayFuel.isNotEmpty || dayExpenses.isNotEmpty) ...[
                const SizedBox(height: 12),
                Text(
                  isTamil ? 'அன்றைய செலவுகள்' : 'Fuel & Expenses',
                  style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 8),
                ...dayFuel.map(
                  (f) => Card(
                    margin: const EdgeInsets.only(bottom: 6),
                    child: ListTile(
                      dense: true,
                      leading: const Icon(Icons.local_gas_station_rounded, color: AppColors.primaryBlue, size: 19),
                      title: Text(f.fuelStation, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5)),
                      subtitle: Text('${f.litres} ${isTamil ? 'லி' : 'L'} × ₹${f.pricePerLitre.toStringAsFixed(2)}'),
                      trailing: Text(
                        _fmtRs(f.totalAmount),
                        style: const TextStyle(fontWeight: FontWeight.w800, color: AnalyticsPalette.expenseRed),
                      ),
                    ),
                  ),
                ),
                ...dayExpenses.map(
                  (e) => Card(
                    margin: const EdgeInsets.only(bottom: 6),
                    child: ListTile(
                      dense: true,
                      leading: const Icon(Icons.build_rounded, color: AppColors.warning, size: 19),
                      title: Text(e.description, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5)),
                      subtitle: Text(e.category),
                      trailing: Text(
                        _fmtRs(e.amount),
                        style: const TextStyle(fontWeight: FontWeight.w800, color: AnalyticsPalette.expenseRed),
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  _DaySummary _buildSingleDaySummary(AppStore store, DateTime date) {
    final target = DateTime(date.year, date.month, date.day);
    final summary = _DaySummary(target);
    bool sameDay(DateTime d) =>
        d.year == target.year && d.month == target.month && d.day == target.day;

    for (final t in store.trips) {
      if (t.status == TripStatus.cancelled) continue;
      if (sameDay(t.tripDate)) {
        summary.trips += 1;
        summary.distanceKm += t.distanceKm;
        summary.revenue += t.totalRevenue;
      }
    }
    for (final p in store.payments) {
      if (sameDay(p.paymentDate)) summary.collected += p.amount;
    }
    for (final f in store.fuelRecords) {
      if (sameDay(f.purchaseDate)) summary.expenses += f.totalAmount;
    }
    for (final e in store.expenses) {
      if (sameDay(e.expenseDate)) summary.expenses += e.amount;
    }
    return summary;
  }

  Future<void> _pickCompareDay(bool isDayA) async {
    final initial = isDayA ? _compareDayA : _compareDayB;
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(2020),
      lastDate: DateTime(2035),
    );
    if (picked != null && mounted) {
      setState(() {
        if (isDayA) {
          _compareDayA = picked;
        } else {
          _compareDayB = picked;
        }
      });
    }
  }

  List<_DaySummary> _buildDailySeries(AppStore store, int days) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final list = List.generate(days, (i) {
      final d = today.subtract(Duration(days: days - 1 - i));
      return _DaySummary(d);
    });
    final byKey = <String, _DaySummary>{
      for (final s in list) '${s.date.year}-${s.date.month}-${s.date.day}': s,
    };

    for (final t in store.trips) {
      if (t.status == TripStatus.cancelled) continue;
      final k = '${t.tripDate.year}-${t.tripDate.month}-${t.tripDate.day}';
      final bucket = byKey[k];
      if (bucket != null) {
        bucket.trips += 1;
        bucket.distanceKm += t.distanceKm;
        bucket.revenue += t.totalRevenue;
      }
    }
    for (final p in store.payments) {
      final k = '${p.paymentDate.year}-${p.paymentDate.month}-${p.paymentDate.day}';
      final bucket = byKey[k];
      if (bucket != null) {
        bucket.collected += p.amount;
      }
    }
    for (final f in store.fuelRecords) {
      final k = '${f.purchaseDate.year}-${f.purchaseDate.month}-${f.purchaseDate.day}';
      final bucket = byKey[k];
      if (bucket != null) {
        bucket.expenses += f.totalAmount;
      }
    }
    for (final e in store.expenses) {
      final k = '${e.expenseDate.year}-${e.expenseDate.month}-${e.expenseDate.day}';
      final bucket = byKey[k];
      if (bucket != null) {
        bucket.expenses += e.amount;
      }
    }
    return list;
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
      builder: (context, _) {
        final start = DateTime(_selectedMonth.year, _selectedMonth.month, 1);
        final end = DateTime(_selectedMonth.year, _selectedMonth.month + 1, 0);
        final snap = store.computeFinancialSnapshot(startDate: start, endDate: end);

        final dailySeries = _buildDailySeries(store, _dayWindow);
        final chartSlice = dailySeries.length > 7
            ? dailySeries.sublist(dailySeries.length - 7)
            : dailySeries;

        final todaySummary = dailySeries.isNotEmpty ? dailySeries.last : null;
        final yesterdaySummary = dailySeries.length >= 2 ? dailySeries[dailySeries.length - 2] : null;
        final dayASummary = _buildSingleDaySummary(store, _compareDayA);
        final dayBSummary = _buildSingleDaySummary(store, _compareDayB);

        final dailyCounts = <DateTime, int>{
          for (final t in store.trips.where((t) => t.status != TripStatus.cancelled))
            DateTime(t.tripDate.year, t.tripDate.month, t.tripDate.day):
                0,
        };
        for (final t in store.trips.where((t) => t.status != TripStatus.cancelled)) {
          final key = DateTime(t.tripDate.year, t.tripDate.month, t.tripDate.day);
          dailyCounts[key] = (dailyCounts[key] ?? 0) + 1;
        }

        final marginPct = snap.revenueEarned > 0
            ? ((snap.operatingProfit / snap.revenueEarned) * 100)
            : 0.0;
        final collectionPct = snap.revenueEarned > 0
            ? ((snap.cashCollected / snap.revenueEarned) * 100).clamp(0.0, 100.0)
            : 0.0;

        return Scaffold(
          appBar: AppBar(title: Text(s.reports)),
          body: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              // Month Switcher
              Card(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      IconButton(
                        onPressed: () => _shiftMonth(-1),
                        icon: const Icon(Icons.chevron_left_rounded),
                      ),
                      Row(
                        children: [
                          const Icon(Icons.calendar_month_rounded, size: 18, color: AppColors.primaryBlue),
                          const SizedBox(width: 6),
                          Text(
                            _fmtMonth(_selectedMonth),
                            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
                          ),
                        ],
                      ),
                      IconButton(
                        onPressed: () => _shiftMonth(1),
                        icon: const Icon(Icons.chevron_right_rounded),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),

              // Vibrant Hero Operating Profit Card
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: snap.operatingProfit >= 0
                        ? const [Color(0xFF071A3D), Color(0xFF1D4ED8), Color(0xFF0891B2)]
                        : const [Color(0xFF450A0A), Color(0xFF991B1B), Color(0xFFEA580C)],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(22),
                  boxShadow: [
                    BoxShadow(
                      color: (snap.operatingProfit >= 0 ? AppColors.primaryBlue : AppColors.danger)
                          .withValues(alpha: 0.3),
                      blurRadius: 20,
                      offset: const Offset(0, 8),
                    ),
                  ],
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          isTamil ? 'செயல்பாட்டு லாபம்' : 'Operating Profit',
                          style: const TextStyle(color: Colors.white70, fontSize: 13, fontWeight: FontWeight.w600),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.18),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Text(
                            '${marginPct.toStringAsFixed(0)}% ${isTamil ? 'மார்ஜின்' : 'margin'}',
                            style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w700),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      _fmtRs(snap.operatingProfit),
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 34,
                        fontWeight: FontWeight.w900,
                        letterSpacing: -0.5,
                      ),
                    ),
                    const SizedBox(height: 12),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(999),
                      child: LinearProgressIndicator(
                        value: collectionPct / 100.0,
                        minHeight: 7,
                        backgroundColor: Colors.white.withValues(alpha: 0.2),
                        valueColor: const AlwaysStoppedAnimation<Color>(Color(0xFF67E8F9)),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      isTamil
                          ? 'வசூல் விகிதம்: ${collectionPct.toStringAsFixed(0)}% (${_fmtRs(snap.cashCollected)} / ${_fmtRs(snap.revenueEarned)})'
                          : 'Collection rate: ${collectionPct.toStringAsFixed(0)}% (${_fmtRs(snap.cashCollected)} / ${_fmtRs(snap.revenueEarned)})',
                      style: const TextStyle(color: Colors.white70, fontSize: 11.5, fontWeight: FontWeight.w600),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),

              // Colorful KPI Grid
              GridView.count(
                crossAxisCount: 2,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                mainAxisSpacing: 10,
                crossAxisSpacing: 10,
                childAspectRatio: 1.38,
                children: [
                  KpiMetricCard(
                    title: isTamil ? 'முடிந்த பயணங்கள்' : 'Completed Trips',
                    value: '${snap.completedTrips}',
                    icon: Icons.local_shipping_rounded,
                    color: AnalyticsPalette.tripsBlue,
                  ),
                  KpiMetricCard(
                    title: isTamil ? 'மொத்த தூரம்' : 'Total Distance',
                    value: '${snap.distanceKm.toStringAsFixed(1)} ${isTamil ? 'கி.மீ' : 'km'}',
                    icon: Icons.route_rounded,
                    color: AnalyticsPalette.distanceCyan,
                  ),
                  KpiMetricCard(
                    title: isTamil ? 'மொத்த வருவாய்' : 'Revenue Earned',
                    value: _fmtRs(snap.revenueEarned),
                    icon: Icons.trending_up_rounded,
                    color: AnalyticsPalette.earningsGreen,
                  ),
                  KpiMetricCard(
                    title: isTamil ? 'பெற்ற தொகை' : 'Cash Collected',
                    value: _fmtRs(snap.cashCollected),
                    icon: Icons.payments_rounded,
                    color: AnalyticsPalette.paymentsTeal,
                  ),
                  KpiMetricCard(
                    title: isTamil ? 'நிலுவைத் தொகை' : 'Outstanding',
                    value: _fmtRs(snap.outstandingBalance),
                    icon: Icons.pending_actions_rounded,
                    color: AnalyticsPalette.pendingOrange,
                  ),
                  KpiMetricCard(
                    title: isTamil ? 'மொத்த செலவுகள்' : 'Total Expenses',
                    value: _fmtRs(snap.totalExpenses),
                    icon: Icons.receipt_long_rounded,
                    color: AnalyticsPalette.expenseRed,
                  ),
                ],
              ),
              const SizedBox(height: 16),

              // Revenue vs Cash vs Expenses Bar Comparison
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        isTamil ? 'வருவாய் vs வசூல் vs செலவு' : 'Revenue vs Collections vs Expenses',
                        style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
                      ),
                      const SizedBox(height: 10),
                      HorizontalBarChart(
                        items: [
                          BarDatum(
                            label: isTamil ? 'மொத்த வருவாய்' : 'Revenue Earned',
                            value: snap.revenueEarned,
                            valueLabel: _fmtRs(snap.revenueEarned),
                            color: AnalyticsPalette.earningsGreen,
                          ),
                          BarDatum(
                            label: isTamil ? 'பெற்ற தொகை' : 'Cash Collected',
                            value: snap.cashCollected,
                            valueLabel: _fmtRs(snap.cashCollected),
                            color: AnalyticsPalette.paymentsTeal,
                          ),
                          BarDatum(
                            label: isTamil ? 'மொத்த செலவுகள்' : 'Total Expenses',
                            value: snap.totalExpenses,
                            valueLabel: _fmtRs(snap.totalExpenses),
                            color: AnalyticsPalette.expenseRed,
                          ),
                          BarDatum(
                            label: isTamil ? 'நிலுவைத் தொகை' : 'Outstanding Balance',
                            value: snap.outstandingBalance,
                            valueLabel: _fmtRs(snap.outstandingBalance),
                            color: AnalyticsPalette.pendingOrange,
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),

              // Expense Mix Donut Chart
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        isTamil ? 'செலவுப் பங்கீடு' : 'Expense Breakdown',
                        style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
                      ),
                      const SizedBox(height: 12),
                      DonutChartView(
                        centerLabel: isTamil ? 'செலவு' : 'Expenses',
                        centerValue: _fmtRs(snap.totalExpenses),
                        slices: [
                          DonutSlice(
                            label: isTamil ? 'டீசல் கொள்முதல்' : 'Diesel Purchases',
                            value: snap.dieselPurchases,
                            valueLabel: _fmtRs(snap.dieselPurchases),
                            color: AnalyticsPalette.amber,
                          ),
                          DonutSlice(
                            label: isTamil ? 'பராமரிப்பு' : 'Maintenance',
                            value: snap.maintenanceExpenses,
                            valueLabel: _fmtRs(snap.maintenanceExpenses),
                            color: AnalyticsPalette.profitPurple,
                          ),
                          DonutSlice(
                            label: isTamil ? 'பிற செலவுகள்' : 'Other Expenses',
                            value: snap.otherExpenses,
                            valueLabel: _fmtRs(snap.otherExpenses),
                            color: AnalyticsPalette.distanceCyan,
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 18),

              // DAY-BY-DAY COMPARISON SECTION
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 8,
                runSpacing: 6,
                children: [
                  Text(
                    isTamil ? 'நாள் வாரியான ஒப்பீடு' : 'Day-by-Day Comparison',
                    style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
                  ),
                  Wrap(
                    spacing: 4,
                    runSpacing: 4,
                    children: [7, 14, 30].map((d) {
                      final selected = _dayWindow == d;
                      return ChoiceChip(
                        label: Text(
                          isTamil ? '$dநா' : '${d}d',
                          style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700),
                        ),
                        selected: selected,
                        visualDensity: VisualDensity.compact,
                        onSelected: (_) => setState(() => _dayWindow = d),
                      );
                    }).toList(),
                  ),
                ],
              ),
              const SizedBox(height: 10),

              // Today vs Yesterday Comparison Card
              if (todaySummary != null && yesterdaySummary != null)
                Card(
                  color: isDark
                      ? AppColors.primaryBlue.withValues(alpha: 0.14)
                      : AppColors.primaryBlue.withValues(alpha: 0.06),
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          isTamil ? 'இன்று vs நேற்று' : 'Today vs Yesterday',
                          style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800),
                        ),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            Expanded(
                              child: _DeltaBox(
                                label: isTamil ? 'வருவாய்' : 'Revenue',
                                today: _fmtRs(todaySummary.revenue),
                                yesterday: _fmtRs(yesterdaySummary.revenue),
                                diff: todaySummary.revenue - yesterdaySummary.revenue,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: _DeltaBox(
                                label: isTamil ? 'செலவு' : 'Expenses',
                                today: _fmtRs(todaySummary.expenses),
                                yesterday: _fmtRs(yesterdaySummary.expenses),
                                diff: todaySummary.expenses - yesterdaySummary.expenses,
                                invertColor: true,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: _DeltaBox(
                                label: isTamil ? 'லாபம்' : 'Profit',
                                today: _fmtRs(todaySummary.profit),
                                yesterday: _fmtRs(yesterdaySummary.profit),
                                diff: todaySummary.profit - yesterdaySummary.profit,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              const SizedBox(height: 12),

              // Compare Any Two Specific Days Card (additive — keeps Today vs Yesterday & Day-by-Day intact)
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        alignment: WrapAlignment.spaceBetween,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: 8,
                        runSpacing: 6,
                        children: [
                          Text(
                            isTamil ? 'குறிப்பிட்ட இரு நாட்களை ஒப்பிடு' : 'Compare Specific Days',
                            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800),
                          ),
                          ActionChip(
                            label: Text(
                              isTamil ? 'நேற்று vs இன்று' : 'Yesterday vs Today',
                              style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700),
                            ),
                            visualDensity: VisualDensity.compact,
                            onPressed: () => setState(() {
                              final now = DateTime.now();
                              _compareDayA = now.subtract(const Duration(days: 1));
                              _compareDayB = now;
                            }),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: () => _pickCompareDay(true),
                              style: OutlinedButton.styleFrom(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
                              ),
                              icon: const Icon(Icons.calendar_today_rounded, size: 14),
                              label: FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text(
                                  '${isTamil ? 'நாள் A' : 'Day A'}: ${_fmtDayShort(_compareDayA)}/${_compareDayA.year}',
                                  maxLines: 1,
                                  style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700),
                                ),
                              ),
                            ),
                          ),
                          const Padding(
                            padding: EdgeInsets.symmetric(horizontal: 6),
                            child: Text('vs', style: TextStyle(fontWeight: FontWeight.w800, color: AppColors.secondaryText)),
                          ),
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: () => _pickCompareDay(false),
                              style: OutlinedButton.styleFrom(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
                              ),
                              icon: const Icon(Icons.event_rounded, size: 14),
                              label: FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text(
                                  '${isTamil ? 'நாள் B' : 'Day B'}: ${_fmtDayShort(_compareDayB)}/${_compareDayB.year}',
                                  maxLines: 1,
                                  style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      GroupedBarChart(
                        labelA: _fmtDayShort(_compareDayA),
                        labelB: _fmtDayShort(_compareDayB),
                        colorA: AnalyticsPalette.tripsBlue,
                        colorB: AnalyticsPalette.earningsGreen,
                        pairs: [
                          GroupedBarPair(
                            label: isTamil ? 'வருவாய்' : 'Revenue',
                            valueA: dayASummary.revenue,
                            valueB: dayBSummary.revenue,
                            formattedA: _fmtRs(dayASummary.revenue),
                            formattedB: _fmtRs(dayBSummary.revenue),
                          ),
                          GroupedBarPair(
                            label: isTamil ? 'வசூல்' : 'Collected',
                            valueA: dayASummary.collected,
                            valueB: dayBSummary.collected,
                            formattedA: _fmtRs(dayASummary.collected),
                            formattedB: _fmtRs(dayBSummary.collected),
                          ),
                          GroupedBarPair(
                            label: isTamil ? 'செலவு' : 'Expenses',
                            valueA: dayASummary.expenses,
                            valueB: dayBSummary.expenses,
                            formattedA: _fmtRs(dayASummary.expenses),
                            formattedB: _fmtRs(dayBSummary.expenses),
                          ),
                          GroupedBarPair(
                            label: isTamil ? 'லாபம்' : 'Profit',
                            valueA: dayASummary.profit,
                            valueB: dayBSummary.profit,
                            formattedA: _fmtRs(dayASummary.profit),
                            formattedB: _fmtRs(dayBSummary.profit),
                          ),
                        ],
                      ),
                      const Divider(height: 20),
                      _CompareDayRow(
                        label: isTamil ? 'பயணங்கள்' : 'Trips',
                        a: '${dayASummary.trips}',
                        b: '${dayBSummary.trips}',
                        diff: (dayBSummary.trips - dayASummary.trips).toDouble(),
                        isCount: true,
                      ),
                      _CompareDayRow(
                        label: isTamil ? 'தூரம் (கி.மீ)' : 'Distance',
                        a: '${dayASummary.distanceKm.toStringAsFixed(0)} km',
                        b: '${dayBSummary.distanceKm.toStringAsFixed(0)} km',
                        diff: dayBSummary.distanceKm - dayASummary.distanceKm,
                        suffix: ' km',
                      ),
                      _CompareDayRow(
                        label: isTamil ? 'வருவாய்' : 'Revenue',
                        a: _fmtRs(dayASummary.revenue),
                        b: _fmtRs(dayBSummary.revenue),
                        diff: dayBSummary.revenue - dayASummary.revenue,
                      ),
                      _CompareDayRow(
                        label: isTamil ? 'வசூல்' : 'Collected',
                        a: _fmtRs(dayASummary.collected),
                        b: _fmtRs(dayBSummary.collected),
                        diff: dayBSummary.collected - dayASummary.collected,
                      ),
                      _CompareDayRow(
                        label: isTamil ? 'செலவுகள்' : 'Expenses',
                        a: _fmtRs(dayASummary.expenses),
                        b: _fmtRs(dayBSummary.expenses),
                        diff: dayBSummary.expenses - dayASummary.expenses,
                        invertColor: true,
                      ),
                      _CompareDayRow(
                        label: isTamil ? 'நிகர லாபம்' : 'Net Profit',
                        a: _fmtRs(dayASummary.profit),
                        b: _fmtRs(dayBSummary.profit),
                        diff: dayBSummary.profit - dayASummary.profit,
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),

              // Grouped Bar Chart (Daily Revenue vs Expenses — last 7 days)
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        isTamil ? 'தினசரி வருவாய் vs செலவு (கடைசி 7 நாட்கள்)' : 'Daily Revenue vs Expenses (Last 7 Days)',
                        style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        isTamil ? 'விவரம் காண பார்களைத் தட்டவும்' : 'Tap any bar pair to inspect exact figures',
                        style: const TextStyle(fontSize: 11, color: AppColors.secondaryText),
                      ),
                      const SizedBox(height: 12),
                      GroupedBarChart(
                        labelA: isTamil ? 'வருவாய்' : 'Revenue',
                        labelB: isTamil ? 'செலவு' : 'Expenses',
                        colorA: AnalyticsPalette.earningsGreen,
                        colorB: AnalyticsPalette.expenseRed,
                        pairs: chartSlice
                            .map((d) => GroupedBarPair(
                                  label: _fmtDayShort(d.date),
                                  valueA: d.revenue,
                                  valueB: d.expenses,
                                  formattedA: _fmtRs(d.revenue),
                                  formattedB: _fmtRs(d.expenses),
                                ))
                            .toList(),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),

              // Daily Net Profit Trend Line Chart
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        isTamil ? 'தினசரி லாபப் போக்கு' : 'Daily Profit Trend',
                        style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800),
                      ),
                      const SizedBox(height: 10),
                      TrendLineChart(
                        color: AnalyticsPalette.profitPurple,
                        points: chartSlice
                            .map((d) => TrendPoint(
                                  label: _fmtDayShort(d.date),
                                  value: d.profit,
                                  formatted: _fmtRs(d.profit),
                                ))
                            .toList(),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),

              // Swipeable Monthly Trip Activity Heatmap Calendar
              Builder(
                builder: (context) {
                  final now = DateTime.now();
                  DateTime earliest = DateTime(now.year, now.month, 1);
                  for (final t in store.trips) {
                    final m = DateTime(t.tripDate.year, t.tripDate.month, 1);
                    if (m.isBefore(earliest)) earliest = m;
                  }
                  for (final e in store.expenses) {
                    final m = DateTime(e.expenseDate.year, e.expenseDate.month, 1);
                    if (m.isBefore(earliest)) earliest = m;
                  }
                  for (final f in store.fuelRecords) {
                    final m = DateTime(f.purchaseDate.year, f.purchaseDate.month, 1);
                    if (m.isBefore(earliest)) earliest = m;
                  }
                  DateTime latest = DateTime(now.year, now.month, 1);
                  for (final t in store.trips) {
                    final m = DateTime(t.tripDate.year, t.tripDate.month, 1);
                    if (m.isAfter(latest)) latest = m;
                  }
                  return Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: MonthlyActivityHeatmapCalendar(
                        dailyCounts: dailyCounts,
                        startMonth: earliest,
                        endMonth: latest,
                        isTamil: isTamil,
                        onDayTap: (day) => _showDayTripsSheet(context, store, day, isTamil),
                      ),
                    ),
                  );
                },
              ),
              const SizedBox(height: 12),

              // Day-by-Day Table Cards (reverse chronological)
              Text(
                isTamil ? 'தினசரி விவரப் பட்டியல் ($_dayWindow நாட்கள்)' : 'Daily Breakdown ($_dayWindow days)',
                style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 8),
              ...dailySeries.reversed.where((d) => d.trips > 0 || d.revenue > 0 || d.expenses > 0 || d.collected > 0).map(
                    (d) => Card(
                      margin: const EdgeInsets.only(bottom: 8),
                      child: ListTile(
                        onTap: () => _showDayTripsSheet(context, store, d.date, isTamil),
                        leading: Container(
                          width: 44,
                          height: 44,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: (d.profit >= 0 ? AnalyticsPalette.earningsGreen : AnalyticsPalette.expenseRed)
                                .withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Text(
                            _fmtDayShort(d.date),
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w800,
                              color: d.profit >= 0 ? AnalyticsPalette.earningsGreen : AnalyticsPalette.expenseRed,
                            ),
                          ),
                        ),
                        title: Text(
                          isTamil
                              ? '${d.trips} பயணம் • ${d.distanceKm.toStringAsFixed(0)} கி.மீ'
                              : '${d.trips} trip(s) • ${d.distanceKm.toStringAsFixed(0)} km',
                          style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
                        ),
                        subtitle: Text(
                          isTamil
                              ? 'வருவாய் ${_fmtRs(d.revenue)} • செலவு ${_fmtRs(d.expenses)}'
                              : 'Rev ${_fmtRs(d.revenue)} • Exp ${_fmtRs(d.expenses)}',
                          style: const TextStyle(fontSize: 11.5),
                        ),
                        trailing: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Text(
                              _fmtRs(d.profit),
                              style: TextStyle(
                                fontWeight: FontWeight.w800,
                                fontSize: 14,
                                color: d.profit >= 0 ? AnalyticsPalette.earningsGreen : AnalyticsPalette.expenseRed,
                              ),
                            ),
                            Text(
                              isTamil ? 'லாபம்' : 'Net',
                              style: const TextStyle(fontSize: 10, color: AppColors.secondaryText),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
              const SizedBox(height: 20),
            ],
          ),
        );
      },
    );
  }
}

class _DeltaBox extends StatelessWidget {
  final String label;
  final String today;
  final String yesterday;
  final double diff;
  final bool invertColor;

  const _DeltaBox({
    required this.label,
    required this.today,
    required this.yesterday,
    required this.diff,
    this.invertColor = false,
  });

  @override
  Widget build(BuildContext context) {
    final isPositive = invertColor ? diff <= 0 : diff >= 0;
    final color = diff == 0
        ? AppColors.secondaryText
        : (isPositive ? AnalyticsPalette.earningsGreen : AnalyticsPalette.expenseRed);
    final sign = diff > 0 ? '+' : (diff < 0 ? '-' : '');
    return Container(
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: Theme.of(context).cardColor,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: const TextStyle(fontSize: 10, color: AppColors.secondaryText)),
          const SizedBox(height: 2),
          Text(today, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800)),
          Text(
            '$sign₹${diff.abs().toStringAsFixed(0)}',
            style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: color),
          ),
        ],
      ),
    );
  }
}

class _CompareDayRow extends StatelessWidget {
  final String label;
  final String a;
  final String b;
  final double diff;
  final bool isCount;
  final bool invertColor;
  final String? suffix;

  const _CompareDayRow({
    required this.label,
    required this.a,
    required this.b,
    required this.diff,
    this.isCount = false,
    this.invertColor = false,
    this.suffix,
  });

  @override
  Widget build(BuildContext context) {
    final isPositive = invertColor ? diff <= 0 : diff >= 0;
    final color = diff == 0
        ? AppColors.secondaryText
        : (isPositive ? AnalyticsPalette.earningsGreen : AnalyticsPalette.expenseRed);
    final sign = diff > 0 ? '+' : (diff < 0 ? '-' : '');
    final diffText = isCount
        ? '$sign${diff.abs().toInt()}'
        : (suffix != null
            ? '$sign${diff.abs().toStringAsFixed(0)}$suffix'
            : '$sign₹${diff.abs().toStringAsFixed(0)}');

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Expanded(
            flex: 3,
            child: Text(label, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
          ),
          Expanded(
            flex: 2,
            child: Text(a, textAlign: TextAlign.right, style: const TextStyle(fontSize: 12)),
          ),
          Expanded(
            flex: 2,
            child: Text(b, textAlign: TextAlign.right, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800)),
          ),
          SizedBox(
            width: 58,
            child: Text(
              diffText,
              textAlign: TextAlign.right,
              style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: color),
            ),
          ),
        ],
      ),
    );
  }
}
