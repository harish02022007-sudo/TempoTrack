import 'package:material_ui/material_ui.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import '../../core/database/app_store.dart';
import '../../core/localization/app_strings.dart';
import '../../core/models/business_models.dart';
import '../../core/services/driver_analytics_engine.dart';
import '../../core/theme/app_theme.dart';
import 'company_analytics_detail_screen.dart';
import 'widgets/analytics_charts.dart';

class AnalyticsScreen extends StatefulWidget {
  const AnalyticsScreen({super.key});

  @override
  State<AnalyticsScreen> createState() => _AnalyticsScreenState();
}

class _AnalyticsScreenState extends State<AnalyticsScreen> {
  int _sectionIndex = 0;
  AnalyticsDatePreset _preset = AnalyticsDatePreset.thisMonth;
  DateRange? _customRange;
  YearMonth _compareA = YearMonth.fromDate(DateTime.now()).addMonths(-1);
  YearMonth _compareB = YearMonth.fromDate(DateTime.now());
  CompanySortBy _companySort = CompanySortBy.tripCount;
  bool _refreshing = false;

  static const _sections = [
    'Overview',
    'Compare',
    'Companies',
    'Expenses',
    'Patterns',
    'Export',
  ];

  static const _sectionsTa = [
    'கண்ணோட்டம்',
    'ஒப்பீடு',
    'நிறுவனங்கள்',
    'செலவுகள்',
    'போக்குகள்',
    'ஏற்றுமதி',
  ];

  String _formatDate(DateTime d) =>
      '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';

  String _formatTrend(double? pct) {
    if (pct == null) return 'N/A';
    final sign = pct >= 0 ? '+' : '';
    return '$sign${pct.toStringAsFixed(0)}%';
  }

  Future<void> _refresh(AppStore store) async {
    setState(() => _refreshing = true);
    if (store.isOnline && store.pendingSyncCount > 0) {
      await store.syncNow();
    } else {
      await Future<void>.delayed(const Duration(milliseconds: 250));
    }
    if (mounted) setState(() => _refreshing = false);
  }

  void _openDateFilterSheet(bool isTamil) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                isTamil ? 'தேதி வரம்பைத் தேர்ந்தெடுக்கவும்' : 'Select Date Range',
                style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: AnalyticsDatePreset.values.map((p) {
                  final selected = _preset == p;
                  return ChoiceChip(
                    label: Text(p.label),
                    selected: selected,
                    onSelected: (_) async {
                      Navigator.of(ctx).pop();
                      if (p == AnalyticsDatePreset.custom) {
                        final picked = await showDateRangePicker(
                          context: context,
                          firstDate: DateTime(2020),
                          lastDate: DateTime.now().add(const Duration(days: 365)),
                        );
                        if (picked != null && mounted) {
                          setState(() {
                            _preset = p;
                            _customRange = DateRange(picked.start, picked.end);
                          });
                        }
                      } else {
                        setState(() => _preset = p);
                      }
                    },
                  );
                }).toList(),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _pickMonth(bool isFirst) async {
    final current = isFirst ? _compareA : _compareB;
    final picked = await showDatePicker(
      context: context,
      initialDate: DateTime(current.year, current.month, 1),
      firstDate: DateTime(2020),
      lastDate: DateTime(DateTime.now().year + 1, 12, 31),
      helpText: isFirst ? 'Select First Month (any date)' : 'Select Second Month (any date)',
    );
    if (picked != null && mounted) {
      setState(() {
        final ym = YearMonth(picked.year, picked.month);
        if (isFirst) {
          _compareA = ym;
        } else {
          _compareB = ym;
        }
      });
    }
  }

  Future<void> _exportPdf(
    DriverAnalyticsEngine engine,
    String reportType,
    String title,
    DateRange range,
    bool isTamil,
  ) async {
    try {
      final csvText = engine.buildCsvReport(
        reportType: reportType,
        range: range,
        compareA: _compareA,
        compareB: _compareB,
      );
      final rows = csvText
          .split('\n')
          .map((l) => l.trim())
          .where((l) => l.isNotEmpty)
          .map((line) => line.split(',').map((c) => c.replaceAll('"', '').trim()).toList())
          .toList();

      pw.ThemeData? pdfTheme;
      try {
        final baseFont = await PdfGoogleFonts.notoSansRegular();
        final boldFont = await PdfGoogleFonts.notoSansBold();
        pdfTheme = pw.ThemeData.withFont(base: baseFont, bold: boldFont);
      } catch (_) {}

      final doc = pw.Document(theme: pdfTheme);
      final primary = PdfColor.fromHex('#0F2A56');
      final borderCol = PdfColor.fromHex('#CBD5E1');
      final headers = rows.isNotEmpty ? rows.first : <String>['Metric', 'Value'];
      final dataRows = rows.length > 1 ? rows.sublist(1) : <List<String>>[];

      doc.addPage(
        pw.MultiPage(
          pageFormat: PdfPageFormat.a4,
          margin: const pw.EdgeInsets.all(28),
          footer: (ctx) => pw.Align(
            alignment: pw.Alignment.centerRight,
            child: pw.Text(
              'TempoTrack Analytics  |  Page ${ctx.pageNumber} of ${ctx.pagesCount}',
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
                        'TEMPOTRACK ANALYTICS',
                        style: pw.TextStyle(
                          color: PdfColors.white,
                          fontSize: 18,
                          fontWeight: pw.FontWeight.bold,
                        ),
                      ),
                      pw.SizedBox(height: 2),
                      pw.Text(
                        title,
                        style: const pw.TextStyle(color: PdfColors.grey300, fontSize: 11),
                      ),
                    ],
                  ),
                  pw.Text(
                    '${_formatDate(range.start)} - ${_formatDate(range.end)}',
                    style: const pw.TextStyle(color: PdfColors.grey200, fontSize: 9),
                  ),
                ],
              ),
            ),
            pw.SizedBox(height: 16),
            if (dataRows.isEmpty)
              pw.Text('No data available for the selected range.', style: const pw.TextStyle(fontSize: 11))
            else
              pw.TableHelper.fromTextArray(
                headerDecoration: pw.BoxDecoration(color: primary),
                headerStyle: pw.TextStyle(color: PdfColors.white, fontSize: 9, fontWeight: pw.FontWeight.bold),
                cellStyle: const pw.TextStyle(fontSize: 8.5),
                border: pw.TableBorder.all(color: borderCol, width: 0.5),
                cellPadding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 6),
                headers: headers,
                data: dataRows,
              ),
          ],
        ),
      );

      final bytes = await doc.save();
      final safe = reportType.replaceAll(RegExp(r'[^a-zA-Z0-9]+'), '_');
      await Printing.sharePdf(bytes: bytes, filename: 'TempoTrack_$safe.pdf');
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: AppColors.danger,
          content: Text(
            isTamil ? 'PDF உருவாக்க முடியவில்லை: $e' : 'PDF export failed: $e',
          ),
        ),
      );
    }
  }

  void _showKpiBreakdown(String title, List<MapEntry<String, String>> rows) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
              const SizedBox(height: 12),
              ...rows.map((e) => Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(e.key, style: const TextStyle(fontSize: 13.5, color: Colors.grey)),
                        Text(e.value, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800)),
                      ],
                    ),
                  )),
            ],
          ),
        ),
      ),
    );
  }

  void _showExpenseCategoryRecords(AppStore store, DateRange range, ExpenseCategoryMetric metric) {
    final records = metric.isFuel
        ? store.fuelRecords
            .where((f) => range.contains(f.purchaseDate))
            .map((f) => MapEntry(
                  '${f.fuelStation} (${f.litres.toStringAsFixed(1)} L)',
                  '${_formatDate(f.purchaseDate)} • ${formatInr(f.totalAmount)}',
                ))
            .toList()
        : store.expenses
            .where((e) => range.contains(e.expenseDate) && e.category == metric.category)
            .map((e) => MapEntry(
                  e.description,
                  '${_formatDate(e.expenseDate)} • ${formatInr(e.amount)}',
                ))
            .toList();

    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
          children: [
            Text('${metric.category} (${records.length})',
                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
            const SizedBox(height: 10),
            ...records.map((r) => ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(r.key, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5)),
                  subtitle: Text(r.value, style: const TextStyle(fontSize: 12)),
                )),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scope = AppStringsScope.of(context);
    final isTamil = scope.strings.isTamil;
    final store = scope.store;

    // Strict Driver-only access guard
    if (!store.isDriver) {
      return Scaffold(
        appBar: AppBar(title: Text(isTamil ? 'மேம்பட்ட பகுப்பாய்வு' : 'Advanced Analytics')),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text(
              isTamil
                  ? 'அனுமதி மறுக்கப்பட்டது: இந்தப் பகுப்பாய்வு ஓட்டுநர் கணக்குகளுக்கு மட்டுமே.'
                  : 'Access Denied: Driver Analytics is available exclusively to authenticated Driver accounts.',
              textAlign: TextAlign.center,
            ),
          ),
        ),
      );
    }

    return AnimatedBuilder(
      animation: store,
      builder: (context, _) {
        final engine = DriverAnalyticsEngine(store);
        final range = _preset.resolve(customRange: _customRange);
        final kpis = engine.computeKpis(range);
        final prevKpis = engine.computeKpis(range.previousPeriod);
        final lastSync = store.lastSyncedAt;

        return Scaffold(
          appBar: AppBar(
            title: Text(
              isTamil ? 'மேம்பட்ட பகுப்பாய்வு' : 'Advanced Analytics',
              style: const TextStyle(fontWeight: FontWeight.w800),
            ),
            actions: [
              IconButton(
                tooltip: isTamil ? 'பகுப்பாய்வைப் புதுப்பி' : 'Refresh analytics',
                onPressed: _refreshing ? null : () => _refresh(store),
                icon: _refreshing
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.refresh_rounded),
              ),
            ],
          ),
          body: ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
            children: [
              Text(
                isTamil
                    ? 'உங்கள் போக்குவரத்து வணிக செயல்பாட்டைப் புரிந்துகொள்ளுங்கள்.'
                    : 'Understand your transportation business performance.',
                style: const TextStyle(fontSize: 12.5, color: Colors.grey),
              ),
              const SizedBox(height: 10),
              // Compact Filter & Sync Bar
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => _openDateFilterSheet(isTamil),
                      icon: const Icon(Icons.date_range_rounded, size: 17),
                      label: Text(
                        _preset == AnalyticsDatePreset.custom
                            ? '${_formatDate(range.start)} – ${_formatDate(range.end)}'
                            : _preset.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Chip(
                    avatar: Icon(
                      store.isOnline ? Icons.cloud_done_rounded : Icons.cloud_off_rounded,
                      size: 15,
                      color: store.isOnline ? AnalyticsPalette.paymentsTeal : AnalyticsPalette.amber,
                    ),
                    label: Text(
                      store.isOnline
                          ? (lastSync == null
                              ? (isTamil ? 'சாதனம்' : 'Local')
                              : '${lastSync.hour.toString().padLeft(2, '0')}:${lastSync.minute.toString().padLeft(2, '0')}')
                          : (isTamil ? 'ஆஃப்லைன்' : 'Offline'),
                      style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700),
                    ),
                    visualDensity: VisualDensity.compact,
                  ),
                ],
              ),
              if (store.pendingSyncCount > 0) ...[
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(
                    color: AnalyticsPalette.amber.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    isTamil
                        ? '${store.pendingSyncCount} பதிவு(கள்) ஒத்திசைக்கப்படாமல் உள்ளன — பகுப்பாய்வில் சேர்க்கப்பட்டுள்ளன.'
                        : '${store.pendingSyncCount} local record(s) pending cloud sync — included in analytics.',
                    style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600),
                  ),
                ),
              ],
              const SizedBox(height: 12),

              // Section Selector Tabs (mobile-friendly horizontal scroll)
              SizedBox(
                height: 40,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: _sections.length,
                  separatorBuilder: (_, __) => const SizedBox(width: 8),
                  itemBuilder: (context, idx) => ChoiceChip(
                    label: Text(
                      isTamil ? _sectionsTa[idx] : _sections[idx],
                      style: const TextStyle(fontSize: 12.5),
                    ),
                    selected: _sectionIndex == idx,
                    onSelected: (_) => setState(() => _sectionIndex = idx),
                  ),
                ),
              ),
              const SizedBox(height: 14),

              // Global 8 KPI Cards (shown on Overview)
              if (_sectionIndex == 0) ...[
                _buildKpiGrid(kpis, prevKpis),
                const SizedBox(height: 16),
                _buildOverviewAndPnl(engine, kpis),
              ] else if (_sectionIndex == 1) ...[
                _buildMonthCompare(engine),
              ] else if (_sectionIndex == 2) ...[
                _buildCompanyAnalytics(engine, range),
              ] else if (_sectionIndex == 3) ...[
                _buildExpenseAnalytics(store, engine, range, kpis),
              ] else if (_sectionIndex == 4) ...[
                _buildPatternsAndVehicle(engine, range, kpis),
              ] else ...[
                _buildExportSection(engine, range, isTamil),
              ],
            ],
          ),
        );
      },
    );
  }

  Widget _buildKpiGrid(PeriodKpis kpis, PeriodKpis prev) {
    final tripPct = pctChange(prev.totalTrips.toDouble(), kpis.totalTrips.toDouble());
    final earnPct = pctChange(prev.totalEarnings, kpis.totalEarnings);
    final payPct = pctChange(prev.collectedPayments, kpis.collectedPayments);
    final expPct = pctChange(prev.totalExpenses, kpis.totalExpenses);
    final profPct = pctChange(prev.netProfit, kpis.netProfit);
    final kmPct = pctChange(prev.totalKm, kpis.totalKm);
    final avgPct = pctChange(prev.avgEarningsPerTrip, kpis.avgEarningsPerTrip);

    return GridView.count(
      crossAxisCount: 2,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      mainAxisSpacing: 10,
      crossAxisSpacing: 10,
      childAspectRatio: 1.32,
      children: [
        KpiMetricCard(
          title: 'Total Trips',
          value: '${kpis.totalTrips}',
          icon: Icons.local_shipping_rounded,
          color: AnalyticsPalette.tripsBlue,
          trendText: tripPct == null ? null : _formatTrend(tripPct),
          trendPositive: tripPct == null ? null : tripPct >= 0,
          onTap: () => _showKpiBreakdown('Trips Breakdown', [
            MapEntry('Completed', '${kpis.completedTrips}'),
            MapEntry('Planned', '${kpis.plannedTrips}'),
            MapEntry('In Progress', '${kpis.inProgressTrips}'),
            MapEntry('Cancelled', '${kpis.cancelledTrips}'),
          ]),
        ),
        KpiMetricCard(
          title: 'Total Earnings',
          value: formatInr(kpis.totalEarnings),
          icon: Icons.currency_rupee_rounded,
          color: AnalyticsPalette.earningsGreen,
          trendText: earnPct == null ? null : _formatTrend(earnPct),
          trendPositive: earnPct == null ? null : earnPct >= 0,
          onTap: () => _showKpiBreakdown('Earnings Breakdown', [
            MapEntry('Completed Trip Revenue', formatInr(kpis.totalEarnings)),
            MapEntry('Revenue / km', formatInr(kpis.revenuePerKm, decimals: true)),
            MapEntry('Avg / Trip', formatInr(kpis.avgEarningsPerTrip)),
          ]),
        ),
        KpiMetricCard(
          title: 'Collected Payments',
          value: formatInr(kpis.collectedPayments),
          icon: Icons.payments_rounded,
          color: AnalyticsPalette.paymentsTeal,
          trendText: payPct == null ? null : _formatTrend(payPct),
          trendPositive: payPct == null ? null : payPct >= 0,
        ),
        KpiMetricCard(
          title: 'Pending Payments',
          value: formatInr(kpis.pendingPayments),
          icon: Icons.pending_actions_rounded,
          color: AnalyticsPalette.pendingOrange,
        ),
        KpiMetricCard(
          title: 'Total Expenses',
          value: formatInr(kpis.totalExpenses),
          icon: Icons.receipt_long_rounded,
          color: AnalyticsPalette.expenseRed,
          trendText: expPct == null ? null : _formatTrend(expPct),
          // Higher expense is NOT positive performance!
          trendPositive: expPct == null ? null : expPct <= 0,
          onTap: () => _showKpiBreakdown('Expenses Breakdown', [
            MapEntry('Diesel / Fuel', formatInr(kpis.dieselExpenses)),
            MapEntry('Maintenance', formatInr(kpis.maintenanceExpenses)),
            MapEntry('Other Expenses', formatInr(kpis.otherExpenses)),
            MapEntry('Expense / km', formatInr(kpis.expensePerKm, decimals: true)),
          ]),
        ),
        KpiMetricCard(
          title: kpis.netProfit < 0 ? 'Net Loss' : 'Net Profit',
          value: formatInr(kpis.netProfit),
          icon: kpis.netProfit < 0 ? Icons.warning_amber_rounded : Icons.trending_up_rounded,
          color: kpis.netProfit < 0 ? AnalyticsPalette.expenseRed : AnalyticsPalette.profitPurple,
          trendText: profPct == null ? null : _formatTrend(profPct),
          trendPositive: profPct == null ? null : profPct >= 0,
          onTap: () => _showKpiBreakdown('Profit & Loss Formula', [
            MapEntry('Recognized Revenue', formatInr(kpis.totalEarnings)),
            MapEntry('Total Expenses', formatInr(kpis.totalExpenses)),
            MapEntry(kpis.netProfit < 0 ? 'Net Loss' : 'Net Profit', formatInr(kpis.netProfit)),
            MapEntry('Profit / Trip', formatInr(kpis.avgProfitPerTrip)),
            MapEntry('Profit / km', formatInr(kpis.profitPerKm, decimals: true)),
          ]),
        ),
        KpiMetricCard(
          title: 'Total Kilometres',
          value: '${kpis.totalKm.toStringAsFixed(0)} km',
          icon: Icons.route_rounded,
          color: AnalyticsPalette.distanceCyan,
          trendText: kmPct == null ? null : _formatTrend(kmPct),
          trendPositive: kmPct == null ? null : kmPct >= 0,
        ),
        KpiMetricCard(
          title: 'Avg / Trip',
          value: formatInr(kpis.avgEarningsPerTrip),
          icon: Icons.analytics_outlined,
          color: AnalyticsPalette.amber,
          trendText: avgPct == null ? null : _formatTrend(avgPct),
          trendPositive: avgPct == null ? null : avgPct >= 0,
        ),
      ],
    );
  }

  Widget _buildOverviewAndPnl(DriverAnalyticsEngine engine, PeriodKpis kpis) {
    final trend = engine.monthlyTrend(endMonth: YearMonth.fromDate(DateTime.now()), monthCount: 6);
    if (!kpis.hasAnyData && trend.every((t) => !t.kpis.hasAnyData)) {
      return _emptyCard('No trips, payments, or expenses recorded yet. Add your first trip to unlock live analytics.');
    }

    return Column(
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Revenue vs Expenses (6 Months)',
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
                const SizedBox(height: 12),
                GroupedBarChart(
                  labelA: 'Revenue',
                  labelB: 'Expenses',
                  colorA: AnalyticsPalette.earningsGreen,
                  colorB: AnalyticsPalette.expenseRed,
                  pairs: trend
                      .map((p) => GroupedBarPair(
                            label: p.month.shortLabel,
                            valueA: p.kpis.totalEarnings,
                            valueB: p.kpis.totalExpenses,
                            formattedA: formatInr(p.kpis.totalEarnings),
                            formattedB: formatInr(p.kpis.totalExpenses),
                          ))
                      .toList(),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Monthly Net Profit / Loss Trend',
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
                const SizedBox(height: 12),
                TrendLineChart(
                  color: AnalyticsPalette.profitPurple,
                  points: trend
                      .map((p) => TrendPoint(
                            label: p.month.shortLabel,
                            value: p.kpis.netProfit,
                            formatted: formatInr(p.kpis.netProfit),
                          ))
                      .toList(),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Unit Economics (Per Trip & Per km)',
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
                const SizedBox(height: 10),
                _metricRow('Revenue per km', formatInr(kpis.revenuePerKm, decimals: true)),
                _metricRow('Expense per km', formatInr(kpis.expensePerKm, decimals: true)),
                _metricRow('Profit per km', formatInr(kpis.profitPerKm, decimals: true),
                    valueColor: kpis.profitPerKm < 0 ? AnalyticsPalette.expenseRed : AnalyticsPalette.earningsGreen),
                _metricRow('Profit per completed trip', formatInr(kpis.avgProfitPerTrip),
                    valueColor: kpis.avgProfitPerTrip < 0 ? AnalyticsPalette.expenseRed : AnalyticsPalette.profitPurple),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildMonthCompare(DriverAnalyticsEngine engine) {
    final cmp = engine.compareMonths(_compareA, _compareB);
    final trend = engine.monthlyTrend(endMonth: _compareB, monthCount: 6);

    return Column(
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => _pickMonth(true),
                    child: Text(_compareA.shortLabel, style: const TextStyle(fontWeight: FontWeight.w800)),
                  ),
                ),
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 10),
                  child: Text('VS', style: TextStyle(fontWeight: FontWeight.w800, color: Colors.grey)),
                ),
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => _pickMonth(false),
                    child: Text(_compareB.shortLabel, style: const TextStyle(fontWeight: FontWeight.w800)),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Better Month: ${cmp.betterMonthLabel}',
                    style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: AnalyticsPalette.profitPurple)),
                const SizedBox(height: 10),
                _compareRow('Total Trips', '${cmp.kpisA.totalTrips}', '${cmp.kpisB.totalTrips}', _formatTrend(cmp.tripPct)),
                _compareRow('Earnings', formatInr(cmp.kpisA.totalEarnings), formatInr(cmp.kpisB.totalEarnings), _formatTrend(cmp.earningsPct)),
                _compareRow('Collected', formatInr(cmp.kpisA.collectedPayments), formatInr(cmp.kpisB.collectedPayments), null),
                _compareRow('Pending', formatInr(cmp.kpisA.pendingPayments), formatInr(cmp.kpisB.pendingPayments), null),
                _compareRow('Expenses', formatInr(cmp.kpisA.totalExpenses), formatInr(cmp.kpisB.totalExpenses), _formatTrend(cmp.expensePct), isExpense: true),
                _compareRow('Net Profit', formatInr(cmp.kpisA.netProfit), formatInr(cmp.kpisB.netProfit), _formatTrend(cmp.profitPct)),
                _compareRow('Distance', '${cmp.kpisA.totalKm.toStringAsFixed(0)} km', '${cmp.kpisB.totalKm.toStringAsFixed(0)} km', _formatTrend(cmp.kmPct)),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: GroupedBarChart(
              labelA: _compareA.shortLabel,
              labelB: _compareB.shortLabel,
              colorA: AnalyticsPalette.tripsBlue,
              colorB: AnalyticsPalette.profitPurple,
              pairs: [
                GroupedBarPair(
                  label: 'Earnings',
                  valueA: cmp.kpisA.totalEarnings,
                  valueB: cmp.kpisB.totalEarnings,
                  formattedA: formatInr(cmp.kpisA.totalEarnings),
                  formattedB: formatInr(cmp.kpisB.totalEarnings),
                ),
                GroupedBarPair(
                  label: 'Expenses',
                  valueA: cmp.kpisA.totalExpenses,
                  valueB: cmp.kpisB.totalExpenses,
                  formattedA: formatInr(cmp.kpisA.totalExpenses),
                  formattedB: formatInr(cmp.kpisB.totalExpenses),
                ),
                GroupedBarPair(
                  label: 'Profit',
                  valueA: cmp.kpisA.netProfit,
                  valueB: cmp.kpisB.netProfit,
                  formattedA: formatInr(cmp.kpisA.netProfit),
                  formattedB: formatInr(cmp.kpisB.netProfit),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Monthly Trip Count Trend',
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
                const SizedBox(height: 10),
                TrendLineChart(
                  color: AnalyticsPalette.tripsBlue,
                  points: trend
                      .map((p) => TrendPoint(
                            label: p.month.shortLabel,
                            value: p.kpis.totalTrips.toDouble(),
                            formatted: '${p.kpis.totalTrips} trips',
                          ))
                      .toList(),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildCompanyAnalytics(DriverAnalyticsEngine engine, DateRange range) {
    final companies = engine.companyMetrics(range, sortBy: _companySort);
    final months = List.generate(3, (i) => _compareB.addMonths(-(2 - i)));
    final matrix = engine.companyMonthMatrix(months);
    final insights = engine.generateCompanyInsights(months);

    if (companies.isEmpty) {
      return _emptyCard(
        'No company-associated trips in this date range.\n(House-shifting & personal trips are excluded from company frequency counts.)',
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 8,
          children: [
            _sortChip('Trips', CompanySortBy.tripCount),
            _sortChip('Earnings', CompanySortBy.totalEarnings),
            _sortChip('Avg/Trip', CompanySortBy.avgEarnings),
            _sortChip('Distance', CompanySortBy.totalKm),
          ],
        ),
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Company Trip Frequency',
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
                const SizedBox(height: 6),
                const Text(
                  'Counts unique trip IDs only (house/personal trips excluded). Tap a company for details.',
                  style: TextStyle(fontSize: 11, color: Colors.grey),
                ),
                const SizedBox(height: 10),
                HorizontalBarChart(
                  items: companies.asMap().entries.map((entry) {
                    final c = entry.value;
                    final color = AnalyticsPalette.series[entry.key % AnalyticsPalette.series.length];
                    return BarDatum(
                      label: '${c.displayName} (${c.tripSharePct.toStringAsFixed(0)}%)',
                      value: c.tripCount.toDouble(),
                      valueLabel: '${c.tripCount} trip(s)',
                      color: color,
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => CompanyAnalyticsDetailScreen(metric: c),
                        ),
                      ),
                    );
                  }).toList(),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Company Revenue Share',
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
                const SizedBox(height: 12),
                DonutChartView(
                  centerLabel: 'Companies',
                  centerValue: '${companies.length}',
                  slices: companies.take(5).toList().asMap().entries.map((entry) {
                    final c = entry.value;
                    return DonutSlice(
                      label: c.displayName,
                      value: c.totalEarnings,
                      valueLabel: formatInr(c.totalEarnings),
                      color: AnalyticsPalette.series[entry.key % AnalyticsPalette.series.length],
                    );
                  }).toList(),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Month-to-Month Company Matrix',
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
                const SizedBox(height: 10),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: DataTable(
                    columnSpacing: 18,
                    columns: [
                      const DataColumn(label: Text('Company', style: TextStyle(fontWeight: FontWeight.w800))),
                      ...months.map((m) => DataColumn(
                            label: Text(m.shortLabel, style: const TextStyle(fontWeight: FontWeight.w800)),
                          )),
                    ],
                    rows: matrix.take(8).map((row) {
                      return DataRow(cells: [
                        DataCell(Text(row.companyName, style: const TextStyle(fontWeight: FontWeight.w600))),
                        ...months.map((m) => DataCell(Text('${row.tripCountsByMonth[m] ?? 0}'))),
                      ]);
                    }).toList(),
                  ),
                ),
              ],
            ),
          ),
        ),
        if (insights.isNotEmpty) ...[
          const SizedBox(height: 12),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Factual Insights',
                      style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
                  const SizedBox(height: 8),
                  ...insights.map((line) => Padding(
                        padding: const EdgeInsets.only(bottom: 6),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Icon(Icons.lightbulb_outline_rounded, size: 16, color: AnalyticsPalette.amber),
                            const SizedBox(width: 8),
                            Expanded(child: Text(line, style: const TextStyle(fontSize: 12.5))),
                          ],
                        ),
                      )),
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildExpenseAnalytics(
    AppStore store,
    DriverAnalyticsEngine engine,
    DateRange range,
    PeriodKpis kpis,
  ) {
    final cats = engine.expenseBreakdown(range);
    final trend = engine.monthlyTrend(endMonth: YearMonth.fromDate(DateTime.now()), monthCount: 6);
    if (cats.isEmpty) {
      return _emptyCard('No diesel or expense records found for this date range.');
    }

    final ratio = kpis.totalEarnings <= 0 ? null : (kpis.totalExpenses / kpis.totalEarnings) * 100;

    return Column(
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Expense Category Breakdown',
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
                const SizedBox(height: 12),
                DonutChartView(
                  centerLabel: 'Total',
                  centerValue: formatInr(kpis.totalExpenses),
                  slices: cats.asMap().entries.map((entry) {
                    final m = entry.value;
                    return DonutSlice(
                      label: m.category,
                      value: m.amount,
                      valueLabel: '${m.sharePct.toStringAsFixed(0)}%',
                      color: AnalyticsPalette.series[entry.key % AnalyticsPalette.series.length],
                      onTap: () => _showExpenseCategoryRecords(store, range, m),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 12),
                _metricRow('Highest Category', '${cats.first.category} (${formatInr(cats.first.amount)})'),
                _metricRow('Expense-to-Revenue Ratio', ratio == null ? 'Unavailable (₹0 revenue)' : '${ratio.toStringAsFixed(1)}%'),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Monthly Expense Trend',
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
                const SizedBox(height: 12),
                TrendLineChart(
                  color: AnalyticsPalette.expenseRed,
                  points: trend
                      .map((p) => TrendPoint(
                            label: p.month.shortLabel,
                            value: p.kpis.totalExpenses,
                            formatted: formatInr(p.kpis.totalExpenses),
                          ))
                      .toList(),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildPatternsAndVehicle(
    DriverAnalyticsEngine engine,
    DateRange range,
    PeriodKpis kpis,
  ) {
    final weekdays = engine.weekdayCounts(range);
    const dayLabels = {1: 'Mon', 2: 'Tue', 3: 'Wed', 4: 'Thu', 5: 'Fri', 6: 'Sat', 7: 'Sun'};
    final distances = engine.distanceBuckets(range);
    final daily = engine.dailyTripCounts(range);
    final pickupTypes = engine.locationTypeCounts(range, isPickup: true);
    final destTypes = engine.locationTypeCounts(range, isPickup: false);

    return Column(
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Vehicle Performance',
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
                const SizedBox(height: 8),
                _metricRow('Total Kilometres', '${kpis.totalKm.toStringAsFixed(1)} km'),
                _metricRow('Avg km / Completed Trip', kpis.completedTrips == 0 ? '—' : '${(kpis.totalKm / kpis.completedTrips).toStringAsFixed(1)} km'),
                _metricRow('Diesel Purchased', '${kpis.totalLitres.toStringAsFixed(1)} L (${formatInr(kpis.dieselExpenses)})'),
                _metricRow('Fuel Cost / km', kpis.fuelCostPerKm == null ? 'Unavailable' : formatInr(kpis.fuelCostPerKm!, decimals: true)),
                _metricRow('Earnings / km', formatInr(kpis.revenuePerKm, decimals: true)),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Weekday Activity',
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
                const SizedBox(height: 10),
                HorizontalBarChart(
                  items: dayLabels.entries
                      .map((e) => BarDatum(
                            label: e.value,
                            value: (weekdays[e.key] ?? 0).toDouble(),
                            valueLabel: '${weekdays[e.key] ?? 0}',
                            color: AnalyticsPalette.tripsBlue,
                          ))
                      .toList(),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Trip Distance Distribution',
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
                const SizedBox(height: 10),
                HorizontalBarChart(
                  items: distances.entries
                      .map((e) => BarDatum(
                            label: e.key,
                            value: e.value.toDouble(),
                            valueLabel: '${e.value} trip(s)',
                            color: AnalyticsPalette.distanceCyan,
                          ))
                      .toList(),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Pickup & Destination Types',
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
                const SizedBox(height: 8),
                ...LocationType.values.map((t) => _metricRow(
                      t.label,
                      'Pickup: ${pickupTypes[t] ?? 0} • Drop: ${destTypes[t] ?? 0}',
                    )),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('28-Day Activity Heatmap',
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
                const SizedBox(height: 10),
                ActivityHeatmapGrid(dailyCounts: daily),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildExportSection(DriverAnalyticsEngine engine, DateRange range, bool isTamil) {
    final reports = [
      (
        'summary',
        isTamil ? 'மாதாந்திர செயல்திறன் சுருக்கம்' : 'Monthly Performance Summary',
        isTamil ? 'பயணங்கள், வருவாய், வசூல், நிலுவை, செலவுகள் & நிகர லாபம்' : 'Trips, earnings, collected, pending, expenses & net profit',
      ),
      (
        'comparison',
        isTamil ? 'மாதாந்திர ஒப்பீடு' : 'Month-to-Month Comparison',
        '${_compareA.shortLabel} vs ${_compareB.shortLabel}',
      ),
      (
        'company_trips',
        isTamil ? 'நிறுவனம் வாரியான பயணங்கள் & வருவாய்' : 'Company-wise Trips & Revenue',
        isTamil ? 'ஒவ்வொரு நிறுவனத்திற்கும் தனித்த பயணக் கணக்கு' : 'Deduplicated unique trips per company',
      ),
      (
        'expenses',
        isTamil ? 'செலவுப் பங்கீடு' : 'Expense Breakdown',
        isTamil ? 'டீசல், பராமரிப்பு & பிற செலவுகள்' : 'Diesel, maintenance & other operating costs',
      ),
    ];
    return Column(
      children: reports.map((r) => Card(
            margin: const EdgeInsets.only(bottom: 10),
            child: ListTile(
              leading: const Icon(Icons.picture_as_pdf_rounded, color: AppColors.danger),
              title: Text(r.$2, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
              subtitle: Text(r.$3, style: const TextStyle(fontSize: 12)),
              trailing: FilledButton.icon(
                onPressed: () => _exportPdf(engine, r.$1, r.$2, range, isTamil),
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.danger,
                  visualDensity: VisualDensity.compact,
                ),
                icon: const Icon(Icons.download_rounded, size: 16),
                label: const Text('PDF'),
              ),
            ),
          )).toList(),
    );
  }

  Widget _sortChip(String label, CompanySortBy sort) => ChoiceChip(
        label: Text(label, style: const TextStyle(fontSize: 12)),
        selected: _companySort == sort,
        onSelected: (_) => setState(() => _companySort = sort),
      );

  Widget _metricRow(String label, String value, {Color? valueColor}) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 5),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Expanded(child: Text(label, style: const TextStyle(fontSize: 13, color: Colors.grey))),
            Text(value, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: valueColor)),
          ],
        ),
      );

  Widget _compareRow(String label, String a, String b, String? pct, {bool isExpense = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        children: [
          Expanded(flex: 3, child: Text(label, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600))),
          Expanded(flex: 2, child: Text(a, textAlign: TextAlign.right, style: const TextStyle(fontSize: 12))),
          Expanded(flex: 2, child: Text(b, textAlign: TextAlign.right, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800))),
          if (pct != null)
            SizedBox(
              width: 48,
              child: Text(
                pct,
                textAlign: TextAlign.right,
                style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w700,
                  color: isExpense ? AnalyticsPalette.amber : AnalyticsPalette.tripsBlue,
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _emptyCard(String msg) => Card(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            children: [
              const Icon(Icons.analytics_outlined, size: 40, color: Colors.grey),
              const SizedBox(height: 10),
              Text(msg, textAlign: TextAlign.center, style: const TextStyle(fontSize: 13, color: Colors.grey)),
            ],
          ),
        ),
      );
}
