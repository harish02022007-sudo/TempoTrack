import 'dart:typed_data';
import 'package:flutter/services.dart' show MissingPluginException;
import 'package:material_ui/material_ui.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import '../../core/localization/app_strings.dart';
import '../../core/models/business_models.dart';
import '../../core/services/api_client.dart';
import '../../core/theme/app_theme.dart';

class CompanyBillScreen extends StatefulWidget {
  final CompanyRecord? initialCompany;
  const CompanyBillScreen({super.key, this.initialCompany});

  @override
  State<CompanyBillScreen> createState() => _CompanyBillScreenState();
}

class _CompanyBillScreenState extends State<CompanyBillScreen> {
  String? _selectedCompanyId;
  late DateTime _fromDate;
  late DateTime _toDate;
  DateTime _billDate = DateTime.now();

  late final TextEditingController _billNoCtrl;
  late final TextEditingController _driverNameCtrl;
  final _vehicleNoCtrl = TextEditingController();
  final _notesCtrl = TextEditingController(
    text: 'Thank you for your business and continued support. Kindly arrange the balance payment at your convenience.',
  );
  bool _generating = false;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _selectedCompanyId = widget.initialCompany?.id;
    _fromDate = DateTime(now.year, now.month, 1);
    _toDate = DateTime(now.year, now.month, now.day);
    final stamp =
        '${now.year}${now.month.toString().padLeft(2, '0')}${now.day.toString().padLeft(2, '0')}';
    _billNoCtrl = TextEditingController(text: 'TT-BILL-$stamp');
    final userName = ApiClient.currentUser?['full_name']?.toString() ?? 'TempoTrack Driver';
    _driverNameCtrl = TextEditingController(text: userName);
    final defaultVeh = ApiClient.currentUser?['vehicle_number']?.toString().trim() ?? '';
    if (defaultVeh.isNotEmpty) {
      _vehicleNoCtrl.text = defaultVeh.toUpperCase();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_vehicleNoCtrl.text.trim().isEmpty) {
      final storeVeh = AppStringsScope.of(context).store.vehicleNumber;
      if (storeVeh.isNotEmpty) {
        _vehicleNoCtrl.text = storeVeh;
      }
    }
  }

  @override
  void dispose() {
    _billNoCtrl.dispose();
    _driverNameCtrl.dispose();
    _vehicleNoCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  String _fmtDate(DateTime d) =>
      '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';

  String _fmtRs(double v) => 'Rs. ${v.toStringAsFixed(2)}';

  int get _rangeDays => _toDate.difference(_fromDate).inDays + 1;

  void _applyPreset(String preset) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    setState(() {
      switch (preset) {
        case 'this_month':
          final start = DateTime(now.year, now.month, 1);
          _fromDate = start;
          _toDate = today.difference(start).inDays >= 31
              ? start.add(const Duration(days: 30))
              : today;
        case 'last_month':
          final start = DateTime(now.year, now.month - 1, 1);
          final end = DateTime(now.year, now.month, 0);
          _fromDate = start;
          _toDate = end.difference(start).inDays >= 31
              ? start.add(const Duration(days: 30))
              : end;
        case 'last_30':
          _fromDate = today.subtract(const Duration(days: 29));
          _toDate = today;
        case 'last_7':
          _fromDate = today.subtract(const Duration(days: 6));
          _toDate = today;
      }
    });
  }

  Future<void> _pickFromDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _fromDate,
      firstDate: DateTime(2020),
      lastDate: DateTime(2035),
    );
    if (picked == null) return;
    setState(() {
      _fromDate = picked;
      if (_toDate.isBefore(_fromDate)) {
        _toDate = _fromDate;
      } else if (_toDate.difference(_fromDate).inDays > 30) {
        _toDate = _fromDate.add(const Duration(days: 30));
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            backgroundColor: AppColors.warning,
            content: Text(
              'Bill date range is limited to 1 month (max 31 days). End date adjusted.',
              style: TextStyle(color: Colors.black87, fontWeight: FontWeight.w600),
            ),
          ),
        );
      }
    });
  }

  Future<void> _pickToDate() async {
    final maxEnd = _fromDate.add(const Duration(days: 30));
    final picked = await showDatePicker(
      context: context,
      initialDate: _toDate.isAfter(maxEnd) ? maxEnd : (_toDate.isBefore(_fromDate) ? _fromDate : _toDate),
      firstDate: _fromDate,
      lastDate: maxEnd,
    );
    if (picked != null) {
      setState(() => _toDate = picked);
    }
  }

  Future<void> _pickBillDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _billDate,
      firstDate: DateTime(2020),
      lastDate: DateTime(2035),
    );
    if (picked != null) setState(() => _billDate = picked);
  }

  Future<Uint8List> _buildPdfBytes({
    required CompanyRecord company,
    required List<TripRecord> trips,
    required List<PaymentRecord> payments,
    required double totalBilled,
    required double totalPaid,
    required double totalDistance,
  }) async {
    final store = AppStringsScope.of(context).store;
    pw.ThemeData? pdfTheme;
    try {
      final baseFont = await PdfGoogleFonts.notoSansRegular();
      final boldFont = await PdfGoogleFonts.notoSansBold();
      pdfTheme = pw.ThemeData.withFont(base: baseFont, bold: boldFont);
    } catch (_) {
      // Offline fallback — built-in font (ASCII only)
    }

    final doc = pw.Document(theme: pdfTheme);
    final balanceDue = (totalBilled - totalPaid) < 0 ? 0.0 : (totalBilled - totalPaid);
    final billNo = _billNoCtrl.text.trim().isEmpty ? 'TT-BILL' : _billNoCtrl.text.trim();
    final driverName = _driverNameCtrl.text.trim().isEmpty ? 'TempoTrack Driver' : _driverNameCtrl.text.trim();
    final vehicleNo = _vehicleNoCtrl.text.trim().toUpperCase();
    if (vehicleNo.length >= 4) {
      if (store.vehicleNumber != vehicleNo) {
        store.setVehicleNumber(vehicleNo);
        if (ApiClient.isConfigured && ApiClient.isAuthenticated) {
          ApiClient.updateVehicleNumber(vehicleNo).catchError((_) => vehicleNo);
        }
      }
    }
    final notes = _notesCtrl.text.trim();

    final primary = PdfColor.fromHex('#0F2A56');
    final accent = PdfColor.fromHex('#1D4ED8');
    final lightBg = PdfColor.fromHex('#F1F5F9');
    final borderCol = PdfColor.fromHex('#CBD5E1');
    final danger = PdfColor.fromHex('#B91C1C');
    final success = PdfColor.fromHex('#15803D');

    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(28),
        footer: (ctx) => pw.Container(
          alignment: pw.Alignment.centerRight,
          padding: const pw.EdgeInsets.only(top: 8),
          decoration: pw.BoxDecoration(
            border: pw.Border(top: pw.BorderSide(color: borderCol, width: 0.5)),
          ),
          child: pw.Text(
            'Generated via TempoTrack  |  Page ${ctx.pageNumber} of ${ctx.pagesCount}',
            style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey600),
          ),
        ),
        build: (ctx) => [
          // Header Banner
          pw.Container(
            padding: const pw.EdgeInsets.all(16),
            decoration: pw.BoxDecoration(
              color: primary,
              borderRadius: pw.BorderRadius.circular(8),
            ),
            child: pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Text(
                      'TEMPOTRACK',
                      style: pw.TextStyle(
                        color: PdfColors.white,
                        fontSize: 20,
                        fontWeight: pw.FontWeight.bold,
                        letterSpacing: 1.5,
                      ),
                    ),
                    pw.SizedBox(height: 2),
                    pw.Text(
                      'Transport Services Statement & Invoice',
                      style: const pw.TextStyle(color: PdfColors.grey300, fontSize: 10),
                    ),
                  ],
                ),
                pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.end,
                  children: [
                    pw.Text(
                      'BILL NO: $billNo',
                      style: pw.TextStyle(
                        color: PdfColors.white,
                        fontSize: 11,
                        fontWeight: pw.FontWeight.bold,
                      ),
                    ),
                    pw.SizedBox(height: 3),
                    pw.Text(
                      'Bill Date: ${_fmtDate(_billDate)}',
                      style: const pw.TextStyle(color: PdfColors.grey200, fontSize: 9),
                    ),
                    pw.Text(
                      'Period: ${_fmtDate(_fromDate)} to ${_fmtDate(_toDate)}',
                      style: const pw.TextStyle(color: PdfColors.grey200, fontSize: 9),
                    ),
                  ],
                ),
              ],
            ),
          ),
          pw.SizedBox(height: 16),

          // Bill To & From Info
          pw.Row(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Expanded(
                child: pw.Container(
                  padding: const pw.EdgeInsets.all(10),
                  decoration: pw.BoxDecoration(
                    color: lightBg,
                    borderRadius: pw.BorderRadius.circular(6),
                    border: pw.Border.all(color: borderCol, width: 0.6),
                  ),
                  child: pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.Text(
                        'BILLED TO',
                        style: pw.TextStyle(fontSize: 8, fontWeight: pw.FontWeight.bold, color: accent),
                      ),
                      pw.SizedBox(height: 4),
                      pw.Text(company.name, style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold)),
                      if (company.contactPerson.isNotEmpty)
                        pw.Text('Attn: ${company.contactPerson}', style: const pw.TextStyle(fontSize: 9)),
                      if (company.phone.isNotEmpty)
                        pw.Text('Phone: ${company.phone}', style: const pw.TextStyle(fontSize: 9)),
                      if (company.location.isNotEmpty)
                        pw.Text('Address: ${company.location}', style: const pw.TextStyle(fontSize: 9)),
                    ],
                  ),
                ),
              ),
              pw.SizedBox(width: 12),
              pw.Expanded(
                child: pw.Container(
                  padding: const pw.EdgeInsets.all(10),
                  decoration: pw.BoxDecoration(
                    color: lightBg,
                    borderRadius: pw.BorderRadius.circular(6),
                    border: pw.Border.all(color: borderCol, width: 0.6),
                  ),
                  child: pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.Text(
                        'TRANSPORT PROVIDER',
                        style: pw.TextStyle(fontSize: 8, fontWeight: pw.FontWeight.bold, color: accent),
                      ),
                      pw.SizedBox(height: 4),
                      pw.Text(driverName, style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold)),
                      if (vehicleNo.isNotEmpty)
                        pw.Text('Vehicle No: $vehicleNo', style: const pw.TextStyle(fontSize: 9)),
                      pw.Text('Total Trips: ${trips.length}', style: const pw.TextStyle(fontSize: 9)),
                      pw.Text('Total Distance: ${totalDistance.toStringAsFixed(1)} km', style: const pw.TextStyle(fontSize: 9)),
                    ],
                  ),
                ),
              ),
            ],
          ),
          pw.SizedBox(height: 16),

          // Trips Table
          pw.Text(
            'TRIP DETAILS (${trips.length})',
            style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold, color: primary),
          ),
          pw.SizedBox(height: 6),
          pw.TableHelper.fromTextArray(
            headerDecoration: pw.BoxDecoration(color: primary),
            headerStyle: pw.TextStyle(color: PdfColors.white, fontSize: 8, fontWeight: pw.FontWeight.bold),
            cellStyle: const pw.TextStyle(fontSize: 8),
            border: pw.TableBorder.all(color: borderCol, width: 0.5),
            cellPadding: const pw.EdgeInsets.symmetric(horizontal: 5, vertical: 5),
            headers: ['Date', 'Trip Code', 'Route', 'Goods', 'KM', 'Base', 'Extra', 'Total'],
            data: trips.map((t) {
              final goods = t.items.map((i) => '${i.itemName} (${i.quantity} ${i.unit})').join(', ');
              return [
                _fmtDate(t.tripDate),
                t.tripCode,
                '${t.pickupCompanyName} -> ${t.destinationCompanyName}',
                goods.isEmpty ? '-' : goods,
                t.distanceKm.toStringAsFixed(0),
                t.baseCharge.toStringAsFixed(0),
                t.additionalCharge.toStringAsFixed(0),
                t.totalRevenue.toStringAsFixed(2),
              ];
            }).toList(),
          ),
          pw.SizedBox(height: 16),

          // Payments Table (if any)
          if (payments.isNotEmpty) ...[
            pw.Text(
              'PAYMENTS RECEIVED (${payments.length})',
              style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold, color: primary),
            ),
            pw.SizedBox(height: 6),
            pw.TableHelper.fromTextArray(
              headerDecoration: pw.BoxDecoration(color: accent),
              headerStyle: pw.TextStyle(color: PdfColors.white, fontSize: 8, fontWeight: pw.FontWeight.bold),
              cellStyle: const pw.TextStyle(fontSize: 8),
              border: pw.TableBorder.all(color: borderCol, width: 0.5),
              cellPadding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 5),
              headers: ['Payment Date', 'Trip Code', 'Method', 'Reference', 'Amount'],
              data: payments.map((p) {
                return [
                  _fmtDate(p.paymentDate),
                  p.tripCode.isEmpty ? '-' : p.tripCode,
                  p.method.label,
                  p.referenceNo.isEmpty ? '-' : p.referenceNo,
                  _fmtRs(p.amount),
                ];
              }).toList(),
            ),
            pw.SizedBox(height: 16),
          ],

          // Summary Box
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
                  _pdfSummaryRow('Total Billed:', _fmtRs(totalBilled)),
                  pw.SizedBox(height: 4),
                  _pdfSummaryRow('Total Paid:', _fmtRs(totalPaid), valueColor: success),
                  pw.Divider(color: borderCol, height: 12),
                  _pdfSummaryRow(
                    'Balance Due:',
                    _fmtRs(balanceDue),
                    bold: true,
                    valueColor: balanceDue > 0 ? danger : success,
                  ),
                ],
              ),
            ),
          ),

          if (notes.isNotEmpty) ...[
            pw.SizedBox(height: 18),
            pw.Text('Terms / Notes:', style: pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold)),
            pw.SizedBox(height: 3),
            pw.Text(notes, style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey700)),
          ],
          pw.SizedBox(height: 28),
          pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Container(width: 140, height: 0.6, color: PdfColors.grey500),
                  pw.SizedBox(height: 4),
                  pw.Text('Receiver Signature', style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey700)),
                ],
              ),
              pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.end,
                children: [
                  pw.Container(width: 140, height: 0.6, color: PdfColors.grey500),
                  pw.SizedBox(height: 4),
                  pw.Text('Driver / Provider Signature', style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey700)),
                ],
              ),
            ],
          ),
        ],
      ),
    );

    return doc.save();
  }

  pw.Widget _pdfSummaryRow(
    String label,
    String value, {
    bool bold = false,
    PdfColor? valueColor,
  }) =>
      pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: [
          pw.Text(
            label,
            style: pw.TextStyle(
              fontSize: bold ? 11 : 9,
              fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
            ),
          ),
          pw.Text(
            value,
            style: pw.TextStyle(
              fontSize: bold ? 12 : 9,
              fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
              color: valueColor ?? PdfColors.black,
            ),
          ),
        ],
      );

  Future<void> _handleExport({
    required bool shareOnly,
    required CompanyRecord company,
    required List<TripRecord> trips,
    required List<PaymentRecord> payments,
    required double totalBilled,
    required double totalPaid,
    required double totalDistance,
  }) async {
    if (trips.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          backgroundColor: AppColors.warning,
          content: Text(
            'No trips found for this company in the selected date range.',
            style: TextStyle(color: Colors.black87),
          ),
        ),
      );
      return;
    }

    setState(() => _generating = true);
    try {
      final bytes = await _buildPdfBytes(
        company: company,
        trips: trips,
        payments: payments,
        totalBilled: totalBilled,
        totalPaid: totalPaid,
        totalDistance: totalDistance,
      );
      final safeName = company.name.replaceAll(RegExp(r'[^a-zA-Z0-9]+'), '_');
      final fileName = 'TempoTrack_Bill_${safeName}_${_fromDate.year}${_fromDate.month.toString().padLeft(2, '0')}.pdf';

      if (shareOnly) {
        await Printing.sharePdf(bytes: bytes, filename: fileName);
      } else {
        await Printing.layoutPdf(
          name: fileName,
          onLayout: (_) async => bytes,
        );
      }
    } on MissingPluginException {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          duration: Duration(seconds: 6),
          backgroundColor: AppColors.danger,
          content: Text(
            'PDF plugin not registered yet. Stop the app (press q) and run flutter run again (Hot Restart cannot load new plugins).',
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: AppColors.danger,
          content: Text('PDF generation failed: $e'),
        ),
      );
    } finally {
      if (mounted) setState(() => _generating = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scope = AppStringsScope.of(context);
    final isTamil = scope.strings.isTamil;
    final store = scope.store;

    return AnimatedBuilder(
      animation: store,
      builder: (context, _) {
        final companies = store.companies;
        if (_selectedCompanyId == null && companies.isNotEmpty) {
          _selectedCompanyId = companies.first.id;
        }
        final company = companies.where((c) => c.id == _selectedCompanyId).firstOrNull;
        final trips = company == null
            ? const <TripRecord>[]
            : store
                .tripsForCompany(company, startDate: _fromDate, endDate: _toDate)
                .where((t) => t.status != TripStatus.cancelled)
                .toList();
        final payments = company == null
            ? const <PaymentRecord>[]
            : store.paymentsForCompany(company, startDate: _fromDate, endDate: _toDate);

        final totalBilled = trips.fold(0.0, (s, t) => s + t.totalRevenue);
        final totalPaid = trips.fold(0.0, (s, t) => s + store.paidForTrip(t.id));
        final totalDistance = trips.fold(0.0, (s, t) => s + t.distanceKm);
        final balanceDue = (totalBilled - totalPaid) < 0 ? 0.0 : (totalBilled - totalPaid);

        return Scaffold(
          appBar: AppBar(
            title: Text(isTamil ? 'நிறுவன பில் (PDF)' : 'Company Bill Generator'),
          ),
          body: companies.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(
                      isTamil
                          ? 'முதலில் More → Companies பக்கத்தில் ஒரு நிறுவனத்தைச் சேர்க்கவும்.'
                          : 'Add a company in More → Companies first to generate bills.',
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: AppColors.secondaryText),
                    ),
                  ),
                )
              : ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    // Company & Date Controls
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              isTamil ? 'பில் விவரங்கள்' : 'Bill Settings',
                              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
                            ),
                            const SizedBox(height: 10),
                            DropdownButtonFormField<String>(
                              initialValue: company?.id,
                              isExpanded: true,
                              decoration: InputDecoration(
                                labelText: isTamil ? 'நிறுவனம்' : 'Company',
                                prefixIcon: const Icon(Icons.business_rounded, size: 18),
                                isDense: true,
                              ),
                              items: companies
                                  .map((c) => DropdownMenuItem(
                                        value: c.id,
                                        child: Text(c.name, overflow: TextOverflow.ellipsis),
                                      ))
                                  .toList(),
                              onChanged: (id) => setState(() => _selectedCompanyId = id),
                            ),
                            const SizedBox(height: 10),
                            Wrap(
                              spacing: 6,
                              runSpacing: 6,
                              children: [
                                ActionChip(
                                  label: Text(isTamil ? 'இந்த மாதம்' : 'This Month', style: const TextStyle(fontSize: 11)),
                                  onPressed: () => _applyPreset('this_month'),
                                ),
                                ActionChip(
                                  label: Text(isTamil ? 'கடந்த மாதம்' : 'Last Month', style: const TextStyle(fontSize: 11)),
                                  onPressed: () => _applyPreset('last_month'),
                                ),
                                ActionChip(
                                  label: Text(isTamil ? 'கடந்த 30 நாட்கள்' : 'Last 30 Days', style: const TextStyle(fontSize: 11)),
                                  onPressed: () => _applyPreset('last_30'),
                                ),
                                ActionChip(
                                  label: Text(isTamil ? 'கடந்த 7 நாட்கள்' : 'Last 7 Days', style: const TextStyle(fontSize: 11)),
                                  onPressed: () => _applyPreset('last_7'),
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            Row(
                              children: [
                                Expanded(
                                  child: OutlinedButton.icon(
                                    onPressed: _pickFromDate,
                                    icon: const Icon(Icons.date_range_rounded, size: 16),
                                    label: Text('${isTamil ? 'முதல்' : 'From'}\n${_fmtDate(_fromDate)}',
                                        textAlign: TextAlign.center, style: const TextStyle(fontSize: 11)),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: OutlinedButton.icon(
                                    onPressed: _pickToDate,
                                    icon: const Icon(Icons.event_rounded, size: 16),
                                    label: Text('${isTamil ? 'வரை' : 'To'}\n${_fmtDate(_toDate)}',
                                        textAlign: TextAlign.center, style: const TextStyle(fontSize: 11)),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            Text(
                              isTamil
                                  ? 'தேர்வு: $_rangeDays நாள் (அதிகபட்சம் 1 மாதம் / 31 நாட்கள்)'
                                  : 'Selected: $_rangeDays day(s) (maximum 1 month / 31 days)',
                              style: const TextStyle(fontSize: 11, color: AppColors.secondaryText),
                            ),
                            const SizedBox(height: 10),
                            Row(
                              children: [
                                Expanded(
                                  child: TextField(
                                    controller: _billNoCtrl,
                                    decoration: InputDecoration(
                                      labelText: isTamil ? 'பில் எண்' : 'Bill No',
                                      isDense: true,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: OutlinedButton.icon(
                                    onPressed: _pickBillDate,
                                    icon: const Icon(Icons.calendar_today_rounded, size: 14),
                                    label: Text(
                                      '${isTamil ? 'பில் தேதி' : 'Bill'}: ${_fmtDate(_billDate)}',
                                      style: const TextStyle(fontSize: 11),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            Row(
                              children: [
                                Expanded(
                                  child: TextField(
                                    controller: _driverNameCtrl,
                                    decoration: InputDecoration(
                                      labelText: isTamil ? 'ஓட்டுநர் / நிறுவனம்' : 'Driver / Business',
                                      isDense: true,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: TextField(
                                    controller: _vehicleNoCtrl,
                                    decoration: InputDecoration(
                                      labelText: isTamil ? 'வாகன எண் (விருப்பம்)' : 'Vehicle No (opt.)',
                                      isDense: true,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            TextField(
                              controller: _notesCtrl,
                              maxLines: 2,
                              decoration: InputDecoration(
                                labelText: isTamil ? 'பில் குறிப்புகள் / விதிமுறைகள்' : 'Bill Notes / Terms',
                                isDense: true,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),

                    // Summary KPIs
                    Row(
                      children: [
                        Expanded(
                          child: _BillMetric(
                            label: isTamil ? 'பயணங்கள்' : 'Trips',
                            value: '${trips.length}',
                            color: AppColors.primaryBlue,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: _BillMetric(
                            label: isTamil ? 'மொத்தம்' : 'Billed',
                            value: '₹${totalBilled.toStringAsFixed(0)}',
                            color: AppColors.cyanAccent,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: _BillMetric(
                            label: isTamil ? 'பெற்றது' : 'Paid',
                            value: '₹${totalPaid.toStringAsFixed(0)}',
                            color: AppColors.success,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: _BillMetric(
                            label: isTamil ? 'நிலுவை' : 'Due',
                            value: '₹${balanceDue.toStringAsFixed(0)}',
                            color: balanceDue > 0 ? AppColors.danger : AppColors.success,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),

                    // PDF Action Buttons
                    if (company != null)
                      Row(
                        children: [
                          Expanded(
                            child: ElevatedButton.icon(
                              onPressed: _generating
                                  ? null
                                  : () => _handleExport(
                                        shareOnly: true,
                                        company: company,
                                        trips: trips,
                                        payments: payments,
                                        totalBilled: totalBilled,
                                        totalPaid: totalPaid,
                                        totalDistance: totalDistance,
                                      ),
                              icon: const Icon(Icons.download_rounded),
                              label: Text(
                                _generating
                                    ? (isTamil ? 'உருவாக்குகிறது...' : 'Generating...')
                                    : (isTamil ? 'PDF பதிவிறக்கு' : 'Download PDF'),
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: _generating
                                  ? null
                                  : () => _handleExport(
                                        shareOnly: false,
                                        company: company,
                                        trips: trips,
                                        payments: payments,
                                        totalBilled: totalBilled,
                                        totalPaid: totalPaid,
                                        totalDistance: totalDistance,
                                      ),
                              style: OutlinedButton.styleFrom(
                                minimumSize: const Size.fromHeight(48),
                              ),
                              icon: const Icon(Icons.print_rounded),
                              label: Text(isTamil ? 'பார்வை / அச்சு' : 'Preview / Print'),
                            ),
                          ),
                        ],
                      ),
                    const SizedBox(height: 18),

                    // Live Trip List Preview
                    Text(
                      isTamil
                          ? 'இணைக்கப்பட்ட பயணங்கள் (${trips.length}) • ${totalDistance.toStringAsFixed(1)} கி.மீ'
                          : 'Trips Included (${trips.length}) • ${totalDistance.toStringAsFixed(1)} km',
                      style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: 8),
                    if (trips.isEmpty)
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.all(18),
                          child: Text(
                            isTamil
                                ? 'தேர்ந்தெடுக்கப்பட்ட தேதியில் இந்த நிறுவனத்திற்கு பயணங்கள் இல்லை.'
                                : 'No trips matched this company in the selected date range.',
                            style: const TextStyle(color: AppColors.secondaryText, fontSize: 13),
                          ),
                        ),
                      )
                    else
                      ...trips.map((t) {
                        final paid = store.paidForTrip(t.id);
                        final due = (t.totalRevenue - paid) < 0 ? 0.0 : (t.totalRevenue - paid);
                        return Card(
                          margin: const EdgeInsets.only(bottom: 8),
                          child: ListTile(
                            title: Text(
                              '${t.tripCode} • ${_fmtDate(t.tripDate)}',
                              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
                            ),
                            subtitle: Text(
                              '${t.pickupCompanyName} → ${t.destinationCompanyName}\n'
                              '${t.distanceKm.toStringAsFixed(0)} km • ${t.items.map((i) => '${i.itemName} (${i.quantity} ${i.unit})').join(', ')}',
                              style: const TextStyle(fontSize: 11),
                            ),
                            isThreeLine: true,
                            trailing: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                Text(
                                  '₹${t.totalRevenue.toStringAsFixed(0)}',
                                  style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14),
                                ),
                                Text(
                                  due > 0 ? 'Due ₹${due.toStringAsFixed(0)}' : 'Paid',
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600,
                                    color: due > 0 ? AppColors.danger : AppColors.success,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      }),
                    const SizedBox(height: 24),
                  ],
                ),
        );
      },
    );
  }
}

class _BillMetric extends StatelessWidget {
  final String label;
  final String value;
  final Color color;
  const _BillMetric({required this.label, required this.value, required this.color});

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
        child: Column(
          children: [
            Text(value, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: color)),
            const SizedBox(height: 2),
            Text(label, style: const TextStyle(fontSize: 10, color: AppColors.secondaryText)),
          ],
        ),
      ),
    );
  }
}
