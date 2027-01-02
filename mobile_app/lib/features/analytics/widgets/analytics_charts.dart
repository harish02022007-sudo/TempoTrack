import 'dart:math' as math;
import 'package:material_ui/material_ui.dart';
import '../../../core/theme/app_theme.dart';

class AnalyticsPalette {
  static const Color tripsBlue = Color(0xFF2563EB);
  static const Color earningsGreen = Color(0xFF059669);
  static const Color paymentsTeal = Color(0xFF0D9488);
  static const Color pendingOrange = Color(0xFFEA580C);
  static const Color expenseRed = Color(0xFFDC2626);
  static const Color profitPurple = Color(0xFF7C3AED);
  static const Color distanceCyan = Color(0xFF0891B2);
  static const Color amber = Color(0xFFD97706);

  static const List<Color> series = [
    tripsBlue,
    earningsGreen,
    profitPurple,
    paymentsTeal,
    pendingOrange,
    distanceCyan,
    expenseRed,
    amber,
  ];
}

class KpiMetricCard extends StatelessWidget {
  final String title;
  final String value;
  final IconData icon;
  final Color color;
  final String? trendText;
  final bool? trendPositive;
  final VoidCallback? onTap;

  const KpiMetricCard({
    super.key,
    required this.title,
    required this.value,
    required this.icon,
    required this.color,
    this.trendText,
    this.trendPositive,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: isDark
                  ? [color.withValues(alpha: 0.24), color.withValues(alpha: 0.10)]
                  : [color.withValues(alpha: 0.14), color.withValues(alpha: 0.04)],
            ),
            border: Border.all(color: color.withValues(alpha: isDark ? 0.38 : 0.26)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Container(
                    padding: const EdgeInsets.all(7),
                    decoration: BoxDecoration(
                      color: color.withValues(alpha: isDark ? 0.3 : 0.18),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(icon, size: 18, color: isDark ? Colors.white : color),
                  ),
                  if (trendText != null)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                      decoration: BoxDecoration(
                        color: (trendPositive == null
                                ? Colors.grey
                                : (trendPositive!
                                    ? AnalyticsPalette.earningsGreen
                                    : AnalyticsPalette.expenseRed))
                            .withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (trendPositive != null)
                            Icon(
                              trendPositive! ? Icons.trending_up_rounded : Icons.trending_down_rounded,
                              size: 12,
                              color: trendPositive!
                                  ? AnalyticsPalette.earningsGreen
                                  : AnalyticsPalette.expenseRed,
                            ),
                          const SizedBox(width: 2),
                          Text(
                            trendText!,
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                              color: trendPositive == null
                                  ? (isDark ? Colors.white70 : Colors.black54)
                                  : (trendPositive!
                                      ? AnalyticsPalette.earningsGreen
                                      : AnalyticsPalette.expenseRed),
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                value,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 19,
                  fontWeight: FontWeight.w800,
                  color: isDark ? Colors.white : const Color(0xFF0F172A),
                ),
              ),
              const SizedBox(height: 2),
              Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: isDark ? Colors.white70 : const Color(0xFF475569),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class BarDatum {
  final String label;
  final double value;
  final String valueLabel;
  final Color color;
  final VoidCallback? onTap;

  const BarDatum({
    required this.label,
    required this.value,
    required this.valueLabel,
    required this.color,
    this.onTap,
  });
}

class HorizontalBarChart extends StatelessWidget {
  final List<BarDatum> items;
  final String emptyMessage;

  const HorizontalBarChart({
    super.key,
    required this.items,
    this.emptyMessage = 'No records available',
  });

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) {
      return _EmptyChartState(message: emptyMessage);
    }
    final maxVal = items.map((e) => e.value.abs()).fold(0.0, math.max);
    final safeMax = maxVal <= 0 ? 1.0 : maxVal;

    return Column(
      children: items.map((item) {
        final fraction = (item.value.abs() / safeMax).clamp(0.0, 1.0);
        return InkWell(
          onTap: item.onTap,
          borderRadius: BorderRadius.circular(10),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 2),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        item.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      item.valueLabel,
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w800,
                        color: item.color,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 5),
                ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: LinearProgressIndicator(
                    value: fraction,
                    minHeight: 8,
                    backgroundColor: item.color.withValues(alpha: 0.14),
                    valueColor: AlwaysStoppedAnimation<Color>(item.color),
                  ),
                ),
              ],
            ),
          ),
        );
      }).toList(),
    );
  }
}

class GroupedBarPair {
  final String label;
  final double valueA;
  final double valueB;
  final String formattedA;
  final String formattedB;

  const GroupedBarPair({
    required this.label,
    required this.valueA,
    required this.valueB,
    required this.formattedA,
    required this.formattedB,
  });
}

class GroupedBarChart extends StatefulWidget {
  final List<GroupedBarPair> pairs;
  final String labelA;
  final String labelB;
  final Color colorA;
  final Color colorB;

  const GroupedBarChart({
    super.key,
    required this.pairs,
    required this.labelA,
    required this.labelB,
    required this.colorA,
    required this.colorB,
  });

  @override
  State<GroupedBarChart> createState() => _GroupedBarChartState();
}

class _GroupedBarChartState extends State<GroupedBarChart> {
  int? _selectedIndex;

  @override
  Widget build(BuildContext context) {
    if (widget.pairs.isEmpty) {
      return const _EmptyChartState(message: 'No comparison data available');
    }
    final maxVal = widget.pairs
        .map((p) => math.max(p.valueA.abs(), p.valueB.abs()))
        .fold(0.0, math.max);
    final safeMax = maxVal <= 0 ? 1.0 : maxVal;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 14,
          children: [
            _LegendDot(color: widget.colorA, label: widget.labelA),
            _LegendDot(color: widget.colorB, label: widget.labelB),
          ],
        ),
        const SizedBox(height: 12),
        if (_selectedIndex != null && _selectedIndex! < widget.pairs.length) ...[
          Builder(builder: (_) {
            final p = widget.pairs[_selectedIndex!];
            return Container(
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: widget.colorA.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                '${p.label} — ${widget.labelA}: ${p.formattedA} • ${widget.labelB}: ${p.formattedB}',
                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
              ),
            );
          }),
        ],
        SizedBox(
          height: 150,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: widget.pairs.asMap().entries.map((entry) {
              final i = entry.key;
              final p = entry.value;
              final hA = ((p.valueA.abs() / safeMax) * 110).clamp(4.0, 110.0);
              final hB = ((p.valueB.abs() / safeMax) * 110).clamp(4.0, 110.0);
              final selected = _selectedIndex == i;
              return Expanded(
                child: GestureDetector(
                  onTap: () => setState(() => _selectedIndex = selected ? null : i),
                  child: Container(
                    color: Colors.transparent,
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Container(
                              width: 12,
                              height: p.valueA == 0 ? 3 : hA,
                              decoration: BoxDecoration(
                                color: widget.colorA.withValues(alpha: selected ? 1 : 0.85),
                                borderRadius: const BorderRadius.vertical(top: Radius.circular(4)),
                              ),
                            ),
                            const SizedBox(width: 4),
                            Container(
                              width: 12,
                              height: p.valueB == 0 ? 3 : hB,
                              decoration: BoxDecoration(
                                color: widget.colorB.withValues(alpha: selected ? 1 : 0.85),
                                borderRadius: const BorderRadius.vertical(top: Radius.circular(4)),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text(
                          p.label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 10.5,
                            fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
        ),
      ],
    );
  }
}

class TrendPoint {
  final String label;
  final double value;
  final String formatted;

  const TrendPoint({
    required this.label,
    required this.value,
    required this.formatted,
  });
}

class TrendLineChart extends StatefulWidget {
  final List<TrendPoint> points;
  final Color color;

  const TrendLineChart({
    super.key,
    required this.points,
    required this.color,
  });

  @override
  State<TrendLineChart> createState() => _TrendLineChartState();
}

class _TrendLineChartState extends State<TrendLineChart> {
  int? _selected;

  @override
  Widget build(BuildContext context) {
    if (widget.points.isEmpty) {
      return const _EmptyChartState(message: 'No trend data available');
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (_selected != null && _selected! < widget.points.length)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(
              '${widget.points[_selected!].label}: ${widget.points[_selected!].formatted}',
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: widget.color),
            ),
          ),
        SizedBox(
          height: 130,
          width: double.infinity,
          child: CustomPaint(
            painter: _LineChartPainter(
              values: widget.points.map((p) => p.value).toList(),
              color: widget.color,
            ),
          ),
        ),
        const SizedBox(height: 6),
        Row(
          children: widget.points.asMap().entries.map((e) {
            return Expanded(
              child: InkWell(
                onTap: () => setState(() => _selected = e.key),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 2),
                  child: Text(
                    e.value.label,
                    textAlign: TextAlign.center,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: _selected == e.key ? FontWeight.w800 : FontWeight.w500,
                      color: _selected == e.key ? widget.color : null,
                    ),
                  ),
                ),
              ),
            );
          }).toList(),
        ),
      ],
    );
  }
}

class _LineChartPainter extends CustomPainter {
  final List<double> values;
  final Color color;

  _LineChartPainter({required this.values, required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    if (values.isEmpty) return;
    final minV = math.min(0.0, values.reduce(math.min));
    final maxV = math.max(0.0, values.reduce(math.max));
    final span = (maxV - minV) == 0 ? 1.0 : (maxV - minV);

    double yFor(double v) =>
        size.height - 12 - ((v - minV) / span) * (size.height - 24);

    // Zero baseline
    final zeroY = yFor(0);
    canvas.drawLine(
      Offset(0, zeroY),
      Offset(size.width, zeroY),
      Paint()
        ..color = Colors.grey.withValues(alpha: 0.35)
        ..strokeWidth = 1,
    );

    final dx = values.length == 1 ? 0.0 : size.width / (values.length - 1);
    final path = Path();
    final fillPath = Path();

    for (var i = 0; i < values.length; i++) {
      final x = values.length == 1 ? size.width / 2 : i * dx;
      final y = yFor(values[i]);
      if (i == 0) {
        path.moveTo(x, y);
        fillPath.moveTo(x, zeroY);
        fillPath.lineTo(x, y);
      } else {
        path.lineTo(x, y);
        fillPath.lineTo(x, y);
      }
      if (i == values.length - 1) {
        fillPath.lineTo(x, zeroY);
        fillPath.close();
      }
    }

    canvas.drawPath(
      fillPath,
      Paint()
        ..color = color.withValues(alpha: 0.14)
        ..style = PaintingStyle.fill,
    );
    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..strokeWidth = 2.6
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );

    for (var i = 0; i < values.length; i++) {
      final x = values.length == 1 ? size.width / 2 : i * dx;
      final y = yFor(values[i]);
      canvas.drawCircle(Offset(x, y), 4.5, Paint()..color = color);
      canvas.drawCircle(Offset(x, y), 2.2, Paint()..color = Colors.white);
    }
  }

  @override
  bool shouldRepaint(covariant _LineChartPainter oldDelegate) =>
      oldDelegate.values != values || oldDelegate.color != color;
}

class DonutSlice {
  final String label;
  final double value;
  final String valueLabel;
  final Color color;
  final VoidCallback? onTap;

  const DonutSlice({
    required this.label,
    required this.value,
    required this.valueLabel,
    required this.color,
    this.onTap,
  });
}

class DonutChartView extends StatefulWidget {
  final List<DonutSlice> slices;
  final String centerLabel;
  final String centerValue;

  const DonutChartView({
    super.key,
    required this.slices,
    required this.centerLabel,
    required this.centerValue,
  });

  @override
  State<DonutChartView> createState() => _DonutChartViewState();
}

class _DonutChartViewState extends State<DonutChartView> {
  final Set<int> _hidden = {};

  @override
  Widget build(BuildContext context) {
    final visible = widget.slices
        .asMap()
        .entries
        .where((e) => !_hidden.contains(e.key) && e.value.value > 0)
        .map((e) => e.value)
        .toList();
    if (widget.slices.isEmpty) {
      return const _EmptyChartState(message: 'No data to display');
    }

    return Row(
      children: [
        SizedBox(
          width: 120,
          height: 120,
          child: Stack(
            alignment: Alignment.center,
            children: [
              CustomPaint(
                size: const Size(120, 120),
                painter: _DonutPainter(visible),
              ),
              Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    widget.centerValue,
                    style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  Text(
                    widget.centerLabel,
                    style: const TextStyle(fontSize: 10, color: Colors.grey),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: widget.slices.asMap().entries.map((entry) {
              final i = entry.key;
              final s = entry.value;
              final isHidden = _hidden.contains(i);
              return InkWell(
                onTap: () {
                  if (s.onTap != null) {
                    s.onTap!();
                  } else {
                    setState(() {
                      if (isHidden) {
                        _hidden.remove(i);
                      } else {
                        _hidden.add(i);
                      }
                    });
                  }
                },
                borderRadius: BorderRadius.circular(8),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(
                    children: [
                      Container(
                        width: 10,
                        height: 10,
                        decoration: BoxDecoration(
                          color: isHidden ? Colors.grey : s.color,
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          s.label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                            decoration: isHidden ? TextDecoration.lineThrough : null,
                          ),
                        ),
                      ),
                      Text(
                        s.valueLabel,
                        style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800),
                      ),
                    ],
                  ),
                ),
              );
            }).toList(),
          ),
        ),
      ],
    );
  }
}

class _DonutPainter extends CustomPainter {
  final List<DonutSlice> slices;
  _DonutPainter(this.slices);

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.width / 2 - 12;
    const stroke = 18.0;
    final total = slices.fold(0.0, (s, e) => s + e.value);

    if (total <= 0) {
      canvas.drawCircle(
        center,
        radius,
        Paint()
          ..color = Colors.grey.withValues(alpha: 0.2)
          ..style = PaintingStyle.stroke
          ..strokeWidth = stroke,
      );
      return;
    }

    var start = -math.pi / 2;
    for (final s in slices) {
      final sweep = (s.value / total) * math.pi * 2;
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: radius),
        start,
        sweep,
        false,
        Paint()
          ..color = s.color
          ..style = PaintingStyle.stroke
          ..strokeWidth = stroke
          ..strokeCap = StrokeCap.butt,
      );
      start += sweep;
    }
  }

  @override
  bool shouldRepaint(covariant _DonutPainter oldDelegate) =>
      oldDelegate.slices != slices;
}

class MonthlyActivityHeatmapCalendar extends StatefulWidget {
  final Map<DateTime, int> dailyCounts;
  final DateTime startMonth;
  final DateTime endMonth;
  final bool isTamil;
  final ValueChanged<DateTime>? onDayTap;

  const MonthlyActivityHeatmapCalendar({
    super.key,
    required this.dailyCounts,
    required this.startMonth,
    required this.endMonth,
    required this.isTamil,
    this.onDayTap,
  });

  @override
  State<MonthlyActivityHeatmapCalendar> createState() =>
      _MonthlyActivityHeatmapCalendarState();
}

class _MonthlyActivityHeatmapCalendarState
    extends State<MonthlyActivityHeatmapCalendar> {
  late PageController _pageCtrl;
  late DateTime _minMonth;
  late int _monthCount;
  late int _currentIndex;

  static const _monthsEn = [
    'January',
    'February',
    'March',
    'April',
    'May',
    'June',
    'July',
    'August',
    'September',
    'October',
    'November',
    'December',
  ];

  static const _monthsTa = [
    'ஜனவரி',
    'பிப்ரவரி',
    'மார்ச்',
    'ஏப்ரல்',
    'மே',
    'ஜூன்',
    'ஜூலை',
    'ஆகஸ்ட்',
    'செப்டம்பர்',
    'அக்டோபர்',
    'நவம்பர்',
    'டிசம்பர்',
  ];

  @override
  void initState() {
    super.initState();
    _syncBounds(resetToLatest: true);
    _pageCtrl = PageController(initialPage: _currentIndex);
  }

  void _syncBounds({bool resetToLatest = false}) {
    _minMonth = DateTime(widget.startMonth.year, widget.startMonth.month, 1);
    final maxM = DateTime(widget.endMonth.year, widget.endMonth.month, 1);
    final diff = (maxM.year - _minMonth.year) * 12 + (maxM.month - _minMonth.month);
    _monthCount = math.max(1, diff + 1);
    if (resetToLatest) {
      _currentIndex = _monthCount - 1;
    } else if (_currentIndex >= _monthCount) {
      _currentIndex = _monthCount - 1;
    }
  }

  @override
  void didUpdateWidget(covariant MonthlyActivityHeatmapCalendar oldWidget) {
    super.didUpdateWidget(oldWidget);
    final oldCount = _monthCount;
    _syncBounds();
    if (oldCount != _monthCount && _pageCtrl.hasClients) {
      _pageCtrl.jumpToPage(_currentIndex);
    }
  }

  @override
  void dispose() {
    _pageCtrl.dispose();
    super.dispose();
  }

  DateTime _monthForIndex(int idx) =>
      DateTime(_minMonth.year, _minMonth.month + idx, 1);

  int _daysInMonth(DateTime m) => DateTime(m.year, m.month + 1, 0).day;

  String _monthTitle(DateTime m) {
    final name = widget.isTamil ? _monthsTa[m.month - 1] : _monthsEn[m.month - 1];
    final days = _daysInMonth(m);
    return widget.isTamil
        ? '$name ${m.year} • $days நாள் வரைபடம்'
        : '$name ${m.year} • $days-Day Activity Heatmap';
  }

  @override
  Widget build(BuildContext context) {
    final activeMonth = _monthForIndex(_currentIndex);
    final canPrev = _currentIndex > 0;
    final canNext = _currentIndex < _monthCount - 1;
    final maxCount = widget.dailyCounts.values.fold(0, math.max);
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final weekdays = widget.isTamil
        ? const ['தி', 'செ', 'பு', 'வி', 'வெ', 'ச', 'ஞா']
        : const ['M', 'T', 'W', 'T', 'F', 'S', 'S'];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                _monthTitle(activeMonth),
                style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            IconButton(
              visualDensity: VisualDensity.compact,
              onPressed: canPrev
                  ? () => _pageCtrl.previousPage(
                        duration: const Duration(milliseconds: 280),
                        curve: Curves.easeOutCubic,
                      )
                  : null,
              icon: const Icon(Icons.chevron_left_rounded, size: 22),
            ),
            IconButton(
              visualDensity: VisualDensity.compact,
              onPressed: canNext
                  ? () => _pageCtrl.nextPage(
                        duration: const Duration(milliseconds: 280),
                        curve: Curves.easeOutCubic,
                      )
                  : null,
              icon: const Icon(Icons.chevron_right_rounded, size: 22),
            ),
          ],
        ),
        const SizedBox(height: 2),
        Text(
          widget.isTamil
              ? 'மாதங்களை மாற்ற இடது/வலது ஸ்வைப் செய்யவும் • விவரம் காண தேதியைத் தட்டவும்'
              : 'Swipe left/right to switch months • Tap any date for trips',
          style: const TextStyle(fontSize: 11, color: AppColors.secondaryText),
        ),
        const SizedBox(height: 10),
        Row(
          children: weekdays
              .map((w) => Expanded(
                    child: Center(
                      child: Text(
                        w,
                        style: const TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w700,
                          color: AppColors.secondaryText,
                        ),
                      ),
                    ),
                  ))
              .toList(),
        ),
        const SizedBox(height: 6),
        SizedBox(
          height: 226,
          child: PageView.builder(
            controller: _pageCtrl,
            itemCount: _monthCount,
            onPageChanged: (idx) => setState(() => _currentIndex = idx),
            itemBuilder: (context, idx) {
              final month = _monthForIndex(idx);
              final daysCount = _daysInMonth(month);
              final leadingBlanks = month.weekday - 1; // Mon = 0 .. Sun = 6
              final totalSlots = leadingBlanks + daysCount;
              final rows = (totalSlots / 7).ceil();

              return Column(
                children: List.generate(rows, (r) {
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 5),
                    child: Row(
                      children: List.generate(7, (c) {
                        final cellIndex = r * 7 + c;
                        final dayNum = cellIndex - leadingBlanks + 1;
                        if (dayNum < 1 || dayNum > daysCount) {
                          return const Expanded(child: SizedBox(height: 31));
                        }
                        final day = DateTime(month.year, month.month, dayNum);
                        final count = widget.dailyCounts[day] ?? 0;
                        final intensity = maxCount == 0 ? 0.0 : count / maxCount;
                        final isToday = day == today;
                        final color = count == 0
                            ? Colors.grey.withValues(alpha: 0.14)
                            : AnalyticsPalette.tripsBlue
                                .withValues(alpha: 0.28 + intensity * 0.72);
                        return Expanded(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 2.5),
                            child: Tooltip(
                              message: '${day.day}/${day.month}/${day.year}: $count trip(s)',
                              child: InkWell(
                                onTap: widget.onDayTap == null
                                    ? null
                                    : () => widget.onDayTap!(day),
                                borderRadius: BorderRadius.circular(8),
                                child: Container(
                                  height: 31,
                                  alignment: Alignment.center,
                                  decoration: BoxDecoration(
                                    color: color,
                                    borderRadius: BorderRadius.circular(8),
                                    border: isToday
                                        ? Border.all(
                                            color: AnalyticsPalette.tripsBlue,
                                            width: 1.8,
                                          )
                                        : null,
                                  ),
                                  child: Text(
                                    '$dayNum',
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: isToday || count > 0
                                          ? FontWeight.w800
                                          : FontWeight.w600,
                                      color: intensity > 0.55 ? Colors.white : null,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        );
                      }),
                    ),
                  );
                }),
              );
            },
          ),
        ),
      ],
    );
  }
}

class ActivityHeatmapGrid extends StatelessWidget {
  final Map<DateTime, int> dailyCounts;
  final int days;
  final ValueChanged<DateTime>? onDayTap;

  const ActivityHeatmapGrid({
    super.key,
    required this.dailyCounts,
    this.days = 28,
    this.onDayTap,
  });

  @override
  Widget build(BuildContext context) {
    final today = DateTime.now();
    final base = DateTime(today.year, today.month, today.day);
    final maxCount = dailyCounts.values.fold(0, math.max);

    return Wrap(
      spacing: 6,
      runSpacing: 6,
      children: List.generate(days, (idx) {
        final day = base.subtract(Duration(days: days - 1 - idx));
        final count = dailyCounts[day] ?? 0;
        final intensity = maxCount == 0 ? 0.0 : count / maxCount;
        final color = count == 0
            ? Colors.grey.withValues(alpha: 0.16)
            : AnalyticsPalette.tripsBlue.withValues(alpha: 0.28 + intensity * 0.72);
        return Tooltip(
          message: '${day.day}/${day.month}: $count trip(s)',
          child: InkWell(
            onTap: onDayTap == null ? null : () => onDayTap!(day),
            borderRadius: BorderRadius.circular(7),
            child: Container(
              width: 28,
              height: 28,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: color,
                borderRadius: BorderRadius.circular(7),
              ),
              child: Text(
                '${day.day}',
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                  color: intensity > 0.55 ? Colors.white : null,
                ),
              ),
            ),
          ),
        );
      }),
    );
  }
}

class _LegendDot extends StatelessWidget {
  final Color color;
  final String label;
  const _LegendDot({required this.color, required this.label});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(3)),
        ),
        const SizedBox(width: 5),
        Text(label, style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600)),
      ],
    );
  }
}

class _EmptyChartState extends StatelessWidget {
  final String message;
  const _EmptyChartState({required this.message});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 22, horizontal: 12),
      decoration: BoxDecoration(
        color: Colors.grey.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        children: [
          const Icon(Icons.insert_chart_outlined_rounded, color: Colors.grey, size: 28),
          const SizedBox(height: 6),
          Text(message, style: const TextStyle(fontSize: 12, color: Colors.grey)),
        ],
      ),
    );
  }
}
