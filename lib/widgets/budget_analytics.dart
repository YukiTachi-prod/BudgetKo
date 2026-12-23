import 'package:flutter/material.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../models/analytics_date_filter.dart';
import '../providers/settings_provider.dart';
import '../database/budget_database.dart';
import '../theme/app_theme.dart';

enum _ChartGranularity { daily, weekly, monthly }

class _CategoryTrend {
  final bool hasEnoughData;
  final String message;
  final bool isIncrease;

  const _CategoryTrend({
    required this.hasEnoughData,
    required this.message,
    required this.isIncrease,
  });
}

class _StorageBarSegment {
  final Color color;
  final double value;

  const _StorageBarSegment({required this.color, required this.value});
}

class _StackedStorageBar extends StatelessWidget {
  static const double _barHeight = 16.0;

  final List<_StorageBarSegment> segments;
  final double totalCapacity;

  const _StackedStorageBar({
    super.key,
    required this.segments,
    required this.totalCapacity,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final trackColor = AppTheme.surfaceSubtle(context);
    final activeSegments = segments.where((s) => s.value > 0).toList();

    if (activeSegments.isEmpty || totalCapacity <= 0) {
      return Container(
        height: _barHeight,
        decoration: BoxDecoration(
          color: trackColor,
          borderRadius: BorderRadius.circular(AppTheme.pillRadius),
        ),
      );
    }

    const int scale = 10000;
    final usedTotal = activeSegments.fold<double>(
      0.0,
      (sum, seg) => sum + seg.value,
    );
    final effectiveCapacity = totalCapacity > usedTotal
        ? totalCapacity
        : usedTotal;
    final remaining = (effectiveCapacity - usedTotal).clamp(
      0.0,
      effectiveCapacity,
    );
    final remainingFlex = ((remaining / effectiveCapacity) * scale).round();

    return LayoutBuilder(
      builder: (context, constraints) {
        final showGaps =
            activeSegments.length > 1 &&
            constraints.maxWidth >= activeSegments.length * 8;
        final children = <Widget>[];

        for (var i = 0; i < activeSegments.length; i++) {
          final seg = activeSegments[i];
          final flex = ((seg.value / effectiveCapacity) * scale).round().clamp(
            1,
            scale,
          );
          if (i > 0 && showGaps) {
            children.add(
              SizedBox(
                width: 2,
                height: _barHeight,
                child: ColoredBox(color: theme.cardColor),
              ),
            );
          }
          children.add(
            Expanded(
              flex: flex,
              child: ColoredBox(
                color: seg.color,
                child: const SizedBox(height: _barHeight),
              ),
            ),
          );
        }

        if (remainingFlex > 0) {
          if (showGaps) {
            children.add(
              SizedBox(
                width: 2,
                height: _barHeight,
                child: ColoredBox(color: theme.cardColor),
              ),
            );
          }
          children.add(Expanded(flex: remainingFlex, child: const SizedBox()));
        }

        return ClipRRect(
          borderRadius: BorderRadius.circular(AppTheme.pillRadius),
          child: ColoredBox(
            color: trackColor,
            child: SizedBox(
              height: _barHeight,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: children,
              ),
            ),
          ),
        );
      },
    );
  }
}

class _AnalyticsPeriodSnapshot {
  final AnalyticsDateRange? resolvedRange;
  final String filterLabel;
  final bool hasPriorData;
  final Map<int, double> currentCategoryTotals;
  final Map<int, double> priorCategoryTotals;
  final List<FlSpot> spots;

  const _AnalyticsPeriodSnapshot({
    required this.resolvedRange,
    required this.filterLabel,
    required this.hasPriorData,
    required this.currentCategoryTotals,
    required this.priorCategoryTotals,
    required this.spots,
  });
}

class BudgetAnalytics extends StatefulWidget {
  final List<Account> accounts;
  final List<BudgetCategory> categories;
  final Map<int, double> categoryExpenses;
  final List<LedgerTransaction> recentTransactions;
  final List<LedgerTransaction> allTransactions;
  final AnalyticsDateFilter dateFilter;
  final DateTime? now;

  const BudgetAnalytics({
    super.key,
    required this.accounts,
    required this.categories,
    required this.categoryExpenses,
    required this.recentTransactions,
    this.allTransactions = const [],
    required this.dateFilter,
    this.now,
  });

  @override
  State<BudgetAnalytics> createState() => _BudgetAnalyticsState();
}

class _BudgetAnalyticsState extends State<BudgetAnalytics> {
  static final DateFormat _weekdayFormat = DateFormat('EEE');
  static final DateFormat _dayMonthFormat = DateFormat('dd/MM');
  static final DateFormat _monthShortFormat = DateFormat('MMM');
  static final DateFormat _monthYearShortFormat = DateFormat('MMM yy');
  static final DateFormat _monthYearFullFormat = DateFormat('MMMM yyyy');
  static final DateFormat _tooltipDayFormat = DateFormat('EEE, MMM d');
  static final DateFormat _tooltipDayYearFormat = DateFormat('EEE, MMM d, y');
  static final DateFormat _tooltipWeekFormat = DateFormat('MMM d');
  static final DateFormat _tooltipWeekYearFormat = DateFormat('MMM d, y');

  final PageController _chartPageController = PageController(initialPage: 1000);
  final PageController _donutPageController = PageController(initialPage: 1000);

  List<LedgerTransaction> get _sourceTransactions =>
      widget.allTransactions.isNotEmpty
      ? widget.allTransactions
      : widget.recentTransactions;

  _ChartGranularity _granularityFor(AnalyticsDateRange range) {
    final days = range.dayCount;
    if (days <= 60) return _ChartGranularity.daily;
    if (days <= 180) return _ChartGranularity.weekly;
    return _ChartGranularity.monthly;
  }

  int _bucketCountFor(AnalyticsDateRange range) {
    switch (_granularityFor(range)) {
      case _ChartGranularity.daily:
        return range.dayCount;
      case _ChartGranularity.weekly:
        return (range.dayCount / 7).ceil();
      case _ChartGranularity.monthly:
        return (range.end.year - range.start.year) * 12 +
            (range.end.month - range.start.month) +
            1;
    }
  }

  /// Computes range, prior-period comparison totals, and chart spots in a
  /// single pass instead of re-scanning all transactions for every category.
  _AnalyticsPeriodSnapshot _buildSnapshot() {
    final source = _sourceTransactions;
    final dataWindow = AnalyticsDateFilter.dataWindowFromDates(
      source.map((tx) => tx.date),
    );
    final range = widget.dateFilter.resolveRange(
      now: widget.now,
      dataWindow: dataWindow,
    );
    final filterLabel = widget.dateFilter.label(
      now: widget.now,
      dataWindow: dataWindow,
    );

    if (range == null) {
      return _AnalyticsPeriodSnapshot(
        resolvedRange: null,
        filterLabel: filterLabel,
        hasPriorData: false,
        currentCategoryTotals: const {},
        priorCategoryTotals: const {},
        spots: const [],
      );
    }

    final priorRange = range.priorRange;
    final expenseIdx = TransactionType.expense.index;
    bool hasPriorData = false;
    final currentTotals = <int, double>{};
    final priorTotals = <int, double>{};

    for (final tx in source) {
      final inPrior = priorRange.contains(tx.date);
      if (inPrior) hasPriorData = true;

      if (tx.transactionType != expenseIdx || tx.categoryId == null) continue;
      final catId = tx.categoryId!;
      if (range.contains(tx.date)) {
        currentTotals[catId] = (currentTotals[catId] ?? 0.0) + tx.amount;
      } else if (inPrior) {
        priorTotals[catId] = (priorTotals[catId] ?? 0.0) + tx.amount;
      }
    }

    final spots = range.isSingleDay ? const <FlSpot>[] : _getSpots(range);
    return _AnalyticsPeriodSnapshot(
      resolvedRange: range,
      filterLabel: filterLabel,
      hasPriorData: hasPriorData,
      currentCategoryTotals: currentTotals,
      priorCategoryTotals: priorTotals,
      spots: spots,
    );
  }

  _CategoryTrend _getCategoryTrend(
    BudgetCategory c,
    _AnalyticsPeriodSnapshot snapshot,
  ) {
    final range = snapshot.resolvedRange;
    if (range == null || !snapshot.hasPriorData) {
      return const _CategoryTrend(
        hasEnoughData: false,
        message: 'No prior data',
        isIncrease: false,
      );
    }

    final days = range.dayCount;
    final periodSpan = days == 1 ? '1 day' : '$days days';
    final currentAmount = snapshot.currentCategoryTotals[c.id] ?? 0.0;
    final priorAmount = snapshot.priorCategoryTotals[c.id] ?? 0.0;

    if (priorAmount == 0) {
      if (currentAmount > 0) {
        return _CategoryTrend(
          hasEnoughData: true,
          message: 'New / $periodSpan',
          isIncrease: true,
        );
      }
      return _CategoryTrend(
        hasEnoughData: true,
        message: '0% / $periodSpan',
        isIncrease: false,
      );
    }

    final diff = currentAmount - priorAmount;
    final percent = (diff / priorAmount) * 100;
    final absPercent = percent.abs().toStringAsFixed(0);

    if (diff > 0) {
      return _CategoryTrend(
        hasEnoughData: true,
        message: '$absPercent% / $periodSpan',
        isIncrease: true,
      );
    }
    if (diff < 0) {
      return _CategoryTrend(
        hasEnoughData: true,
        message: '$absPercent% / $periodSpan',
        isIncrease: false,
      );
    }
    return _CategoryTrend(
      hasEnoughData: true,
      message: '0% / $periodSpan',
      isIncrease: false,
    );
  }

  @override
  void dispose() {
    _chartPageController.dispose();
    _donutPageController.dispose();
    super.dispose();
  }

  DateTime _getBucketStartDate(int index, AnalyticsDateRange range) {
    switch (_granularityFor(range)) {
      case _ChartGranularity.daily:
        return analyticsAddCalendarDays(range.start, index);
      case _ChartGranularity.weekly:
        return analyticsAddCalendarDays(range.start, index * 7);
      case _ChartGranularity.monthly:
        return DateTime(range.start.year, range.start.month + index, 1);
    }
  }

  String _formatTooltipDate(int index, AnalyticsDateRange range) {
    final granularity = _granularityFor(range);
    final spansYears = range.start.year != range.end.year;
    final bucketStart = _getBucketStartDate(index, range);
    switch (granularity) {
      case _ChartGranularity.daily:
        return (spansYears ? _tooltipDayYearFormat : _tooltipDayFormat).format(
          bucketStart,
        );
      case _ChartGranularity.weekly:
        final rawEnd = analyticsAddCalendarDays(bucketStart, 6);
        final bucketEnd = rawEnd.isAfter(range.end) ? range.end : rawEnd;
        final fmt = spansYears ? _tooltipWeekYearFormat : _tooltipWeekFormat;
        return '${fmt.format(bucketStart)} – ${fmt.format(bucketEnd)}';
      case _ChartGranularity.monthly:
        return _monthYearFullFormat.format(bucketStart);
    }
  }

  Widget _buildBottomTitle(
    double value,
    TitleMeta meta,
    AnalyticsDateRange range,
  ) {
    if (value != value.toInt()) {
      return const SizedBox.shrink();
    }
    final int i = value.toInt();
    final int bucketCount = _bucketCountFor(range);
    if (i < 0 || i >= bucketCount) return const SizedBox.shrink();

    final granularity = _granularityFor(range);
    final bucketDate = _getBucketStartDate(i, range);

    if (granularity == _ChartGranularity.daily && bucketCount <= 7) {
      return Text(
        _weekdayFormat.format(bucketDate),
        style: const TextStyle(fontSize: 10),
      );
    }

    final int targetLabels = granularity == _ChartGranularity.monthly ? 6 : 5;
    final int step = (bucketCount / targetLabels).ceil().clamp(1, bucketCount);
    final bool isLast = i == bucketCount - 1;
    if (i % step != 0 && !isLast) {
      return const SizedBox.shrink();
    }
    if (!isLast && (bucketCount - 1 - i) < (step * 0.6).ceil()) {
      return const SizedBox.shrink();
    }

    final String text;
    if (granularity == _ChartGranularity.monthly) {
      final spansYears = range.start.year != range.end.year;
      text = (spansYears ? _monthYearShortFormat : _monthShortFormat).format(
        bucketDate,
      );
    } else {
      text = _dayMonthFormat.format(bucketDate);
    }

    return Text(text, style: const TextStyle(fontSize: 10));
  }

  List<FlSpot> _getSpots(AnalyticsDateRange range) {
    final Map<int, double> grouped = {};
    final granularity = _granularityFor(range);
    final bucketCount = _bucketCountFor(range);

    for (final tx in widget.recentTransactions) {
      if (tx.transactionType != TransactionType.expense.index) continue;
      if (!range.contains(tx.date)) continue;

      final int bucketIndex;
      switch (granularity) {
        case _ChartGranularity.daily:
          bucketIndex =
              analyticsInclusiveDays(range.start, analyticsDateOnly(tx.date)) -
              1;
          break;
        case _ChartGranularity.weekly:
          bucketIndex =
              (analyticsInclusiveDays(range.start, analyticsDateOnly(tx.date)) -
                  1) ~/
              7;
          break;
        case _ChartGranularity.monthly:
          bucketIndex =
              (tx.date.year - range.start.year) * 12 +
              (tx.date.month - range.start.month);
          break;
      }

      if (bucketIndex >= 0 && bucketIndex < bucketCount) {
        grouped[bucketIndex] = (grouped[bucketIndex] ?? 0) + tx.amount;
      }
    }

    return List<FlSpot>.generate(
      bucketCount,
      (i) => FlSpot(i.toDouble(), grouped[i] ?? 0.0),
    );
  }

  double _barWidthFor(int bucketCount) {
    if (bucketCount <= 7) return 16;
    if (bucketCount <= 14) return 10;
    if (bucketCount <= 31) return 5;
    return 3;
  }

  Widget _buildSingleDaySummary(
    BuildContext context, {
    required ThemeData theme,
    required String currency,
    required String filterLabel,
    required bool hasRange,
  }) {
    if (!hasRange) {
      return Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text('Expenses ($filterLabel)', style: theme.textTheme.titleMedium),
          const Spacer(),
          Text(
            'No data entries yet.',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.secondary,
            ),
          ),
          const Spacer(),
        ],
      );
    }

    final totalSpent = widget.categoryExpenses.values.fold(
      0.0,
      (a, b) => a + b,
    );
    final subtitle = widget.dateFilter.type == AnalyticsFilterType.today
        ? "Today's Total"
        : 'Day Total';

    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Text(
          'Expenses ($filterLabel)',
          style: theme.textTheme.titleMedium,
          overflow: TextOverflow.ellipsis,
        ),
        const Spacer(),
        Text(
          subtitle,
          style: theme.textTheme.titleLarge?.copyWith(color: Colors.grey),
        ),
        const SizedBox(height: 8),
        Text(
          '$currency${totalSpent.toStringAsFixed(2)}',
          style: theme.textTheme.displayLarge?.copyWith(
            fontWeight: FontWeight.bold,
            color: theme.colorScheme.primary,
          ),
        ),
        const Spacer(),
      ],
    );
  }

  Widget _buildTrendRow(ThemeData theme, _CategoryTrend trend) {
    if (!trend.hasEnoughData) {
      return Text(
        'No prior data',
        style: TextStyle(
          fontSize: 11,
          color: theme.colorScheme.onSurface.withValues(alpha: 0.5),
          fontStyle: FontStyle.italic,
        ),
      );
    }
    final trendColor = trend.isIncrease
        ? (theme.brightness == Brightness.dark
              ? const Color(0xFFEF9A9A)
              : Colors.red.shade700)
        : (theme.brightness == Brightness.dark
              ? const Color(0xFFA5D6A7)
              : Colors.green.shade700);

    return Row(
      children: [
        Icon(
          trend.isIncrease ? Icons.trending_up : Icons.trending_down,
          size: 13,
          color: trendColor,
        ),
        const SizedBox(width: 4),
        Expanded(
          child: Text(
            trend.message,
            style: TextStyle(
              fontSize: 11,
              color: trendColor,
              fontWeight: FontWeight.w500,
            ),
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );
  }

  String _formatSharePercent(double value, double total) {
    if (total <= 0 || value <= 0) return '0%';
    final pct = (value / total) * 100;
    if (pct < 1) return '<1%';
    return '${pct.toStringAsFixed(0)}%';
  }

  Widget _buildBudgetUsageSection(
    BuildContext context, {
    required ThemeData theme,
    required String currency,
    required String filterLabel,
    required int dayCount,
    required _AnalyticsPeriodSnapshot snapshot,
  }) {
    final budgeted =
        <({BudgetCategory category, double spent, double limit})>[];
    double totalSpent = 0.0;
    double totalLimit = 0.0;

    for (final c in widget.categories) {
      double? baseLimit;
      String basePeriod = '';
      if (c.dailyBudgetLimit != null) {
        baseLimit = c.dailyBudgetLimit;
        basePeriod = 'Daily';
      } else if (c.weeklyBudgetLimit != null) {
        baseLimit = c.weeklyBudgetLimit;
        basePeriod = 'Weekly';
      } else if (c.monthlyBudgetLimit != null) {
        baseLimit = c.monthlyBudgetLimit;
        basePeriod = 'Monthly';
      }
      if (baseLimit == null) continue;

      final double limit;
      if (basePeriod == 'Daily') {
        limit = baseLimit * dayCount;
      } else if (basePeriod == 'Weekly') {
        limit = baseLimit * (dayCount / 7.0);
      } else {
        limit = baseLimit * (dayCount / 30.0);
      }

      final spent = widget.categoryExpenses[c.id] ?? 0.0;
      totalSpent += spent;
      totalLimit += limit;
      budgeted.add((category: c, spent: spent, limit: limit));
    }

    if (budgeted.isEmpty) return const SizedBox.shrink();

    final sortedForBar = [...budgeted]
      ..sort((a, b) => b.spent.compareTo(a.spent));
    final totalUsedPct = totalLimit > 0
        ? ((totalSpent / totalLimit) * 100).toStringAsFixed(0)
        : '0';

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8.0, vertical: 6.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  'Budget Usage ($filterLabel)',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 8),
              Text(
                '$currency${totalSpent.toStringAsFixed(2)} / $currency${totalLimit.toStringAsFixed(2)} ($totalUsedPct%)',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurface,
                  fontWeight: FontWeight.w600,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          _StackedStorageBar(
            key: const Key('budget_limits_stacked_bar'),
            segments: sortedForBar
                .map(
                  (entry) => _StorageBarSegment(
                    color: Color(entry.category.colorHex),
                    value: entry.spent,
                  ),
                )
                .toList(),
            totalCapacity: totalLimit > totalSpent ? totalLimit : totalSpent,
          ),
          const SizedBox(height: 12),
          ...budgeted.map((entry) {
            final c = entry.category;
            final ratio = entry.limit > 0 ? entry.spent / entry.limit : 0.0;
            Color statusColor = theme.colorScheme.onSurface;
            if (ratio > 0.9) {
              statusColor = AppTheme.expenseColor(theme.brightness);
            } else if (ratio > 0.75) {
              statusColor = AppTheme.warningColor(theme.brightness);
            }

            return Padding(
              padding: const EdgeInsets.symmetric(vertical: 5.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 10,
                        height: 10,
                        decoration: BoxDecoration(
                          color: Color(c.colorHex),
                          borderRadius: BorderRadius.circular(3),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          c.name,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        '$currency${entry.spent.toStringAsFixed(2)} / $currency${entry.limit.toStringAsFixed(2)}',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: statusColor,
                          fontWeight: FontWeight.w600,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 2),
                  Padding(
                    padding: const EdgeInsets.only(left: 18),
                    child: _buildTrendRow(
                      theme,
                      _getCategoryTrend(c, snapshot),
                    ),
                  ),
                ],
              ),
            );
          }),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final currency = context.watch<SettingsProvider>().currency;
    final theme = Theme.of(context);
    final snapshot = _buildSnapshot();
    final range = snapshot.resolvedRange;
    final filterLabel = snapshot.filterLabel;
    final dayCount = range?.dayCount ?? 1;
    final isSingleDay = range == null || range.isSingleDay;

    return Column(
      children: [
        _buildBudgetUsageSection(
          context,
          theme: theme,
          currency: currency,
          filterLabel: filterLabel,
          dayCount: dayCount,
          snapshot: snapshot,
        ),
        const SizedBox(height: 16),
        SizedBox(
          height: 250,
          child: isSingleDay
              ? _buildSingleDaySummary(
                  context,
                  theme: theme,
                  currency: currency,
                  filterLabel: filterLabel,
                  hasRange: range != null,
                )
              : Stack(
                  children: [
                    PageView.builder(
                      controller: _chartPageController,
                      physics: const NeverScrollableScrollPhysics(),
                      itemBuilder: (context, index) {
                        final pageType = index % 2;
                        final spots = snapshot.spots;
                        final bucketCount = spots.length;
                        if (pageType == 0) {
                          return Column(
                            children: [
                              Text(
                                'Expenses ($filterLabel)',
                                style: theme.textTheme.titleMedium,
                                overflow: TextOverflow.ellipsis,
                              ),
                              Expanded(
                                child: Padding(
                                  padding: const EdgeInsets.only(
                                    right: 16.0,
                                    top: 16.0,
                                  ),
                                  child: LineChart(
                                    LineChartData(
                                      lineTouchData: LineTouchData(
                                        touchTooltipData: LineTouchTooltipData(
                                          getTooltipColor: (spot) => theme
                                              .colorScheme
                                              .surfaceContainerHighest,
                                          getTooltipItems: (touchedSpots) {
                                            return touchedSpots.map((spot) {
                                              final int i = spot.x.toInt();
                                              final dateLabel =
                                                  _formatTooltipDate(i, range);
                                              return LineTooltipItem(
                                                '$dateLabel\n$currency${spot.y.toStringAsFixed(2)}',
                                                TextStyle(
                                                  color: theme
                                                      .colorScheme
                                                      .onSurface,
                                                  fontWeight: FontWeight.bold,
                                                ),
                                              );
                                            }).toList();
                                          },
                                        ),
                                      ),
                                      gridData: FlGridData(
                                        show: true,
                                        drawVerticalLine: false,
                                        getDrawingHorizontalLine: (value) =>
                                            FlLine(
                                              color: theme.colorScheme.onSurface
                                                  .withValues(alpha: 0.2),
                                              strokeWidth: 1.5,
                                              dashArray: [4, 4],
                                            ),
                                      ),
                                      titlesData: FlTitlesData(
                                        topTitles: const AxisTitles(
                                          sideTitles: SideTitles(
                                            showTitles: false,
                                          ),
                                        ),
                                        rightTitles: const AxisTitles(
                                          sideTitles: SideTitles(
                                            showTitles: false,
                                          ),
                                        ),
                                        leftTitles: AxisTitles(
                                          sideTitles: SideTitles(
                                            showTitles: true,
                                            reservedSize: 36,
                                            getTitlesWidget: (value, meta) {
                                              if (value != value.toInt()) {
                                                return const SizedBox.shrink();
                                              }
                                              return Text(
                                                value.toInt().toString(),
                                                style: const TextStyle(
                                                  fontSize: 10,
                                                ),
                                              );
                                            },
                                          ),
                                        ),
                                        bottomTitles: AxisTitles(
                                          sideTitles: SideTitles(
                                            showTitles: true,
                                            reservedSize: 22,
                                            interval: 1,
                                            getTitlesWidget: (value, meta) =>
                                                _buildBottomTitle(
                                                  value,
                                                  meta,
                                                  range,
                                                ),
                                          ),
                                        ),
                                      ),
                                      borderData: FlBorderData(show: false),
                                      minY: 0,
                                      lineBarsData: [
                                        LineChartBarData(
                                          spots: spots,
                                          isCurved: true,
                                          curveSmoothness: 0.35,
                                          preventCurveOverShooting: true,
                                          color: theme.colorScheme.primary,
                                          barWidth: 3,
                                          isStrokeCapRound: true,
                                          dotData: const FlDotData(show: false),
                                          belowBarData: BarAreaData(
                                            show: true,
                                            color: theme.colorScheme.primary
                                                .withValues(alpha: 0.2),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          );
                        } else {
                          return Column(
                            children: [
                              Text(
                                'Expenses (Bar - $filterLabel)',
                                style: theme.textTheme.titleMedium,
                                overflow: TextOverflow.ellipsis,
                              ),
                              const SizedBox(height: 16),
                              Expanded(
                                child: Padding(
                                  padding: const EdgeInsets.only(
                                    right: 16.0,
                                    top: 16.0,
                                  ),
                                  child: BarChart(
                                    BarChartData(
                                      barTouchData: BarTouchData(
                                        touchTooltipData: BarTouchTooltipData(
                                          getTooltipColor: (group) => theme
                                              .colorScheme
                                              .surfaceContainerHighest,
                                          getTooltipItem:
                                              (
                                                group,
                                                groupIndex,
                                                rod,
                                                rodIndex,
                                              ) {
                                                final int i = group.x;
                                                final dateLabel =
                                                    _formatTooltipDate(
                                                      i,
                                                      range,
                                                    );
                                                return BarTooltipItem(
                                                  '$dateLabel\n$currency${rod.toY.toStringAsFixed(2)}',
                                                  TextStyle(
                                                    color: theme
                                                        .colorScheme
                                                        .onSurface,
                                                    fontWeight: FontWeight.bold,
                                                  ),
                                                );
                                              },
                                        ),
                                      ),
                                      gridData: FlGridData(
                                        show: true,
                                        drawVerticalLine: false,
                                        getDrawingHorizontalLine: (value) =>
                                            FlLine(
                                              color: theme.colorScheme.onSurface
                                                  .withValues(alpha: 0.2),
                                              strokeWidth: 1.5,
                                              dashArray: [4, 4],
                                            ),
                                      ),
                                      titlesData: FlTitlesData(
                                        topTitles: const AxisTitles(
                                          sideTitles: SideTitles(
                                            showTitles: false,
                                          ),
                                        ),
                                        rightTitles: const AxisTitles(
                                          sideTitles: SideTitles(
                                            showTitles: false,
                                          ),
                                        ),
                                        leftTitles: AxisTitles(
                                          sideTitles: SideTitles(
                                            showTitles: true,
                                            reservedSize: 36,
                                            getTitlesWidget: (value, meta) {
                                              if (value != value.toInt()) {
                                                return const SizedBox.shrink();
                                              }
                                              return Text(
                                                value.toInt().toString(),
                                                style: const TextStyle(
                                                  fontSize: 10,
                                                ),
                                              );
                                            },
                                          ),
                                        ),
                                        bottomTitles: AxisTitles(
                                          sideTitles: SideTitles(
                                            showTitles: true,
                                            reservedSize: 22,
                                            interval: 1,
                                            getTitlesWidget: (value, meta) =>
                                                _buildBottomTitle(
                                                  value,
                                                  meta,
                                                  range,
                                                ),
                                          ),
                                        ),
                                      ),
                                      borderData: FlBorderData(show: false),
                                      barGroups: spots
                                          .map(
                                            (spot) => BarChartGroupData(
                                              x: spot.x.toInt(),
                                              barRods: [
                                                BarChartRodData(
                                                  toY: spot.y,
                                                  color:
                                                      theme.colorScheme.primary,
                                                  width: _barWidthFor(
                                                    bucketCount,
                                                  ),
                                                  borderRadius:
                                                      const BorderRadius.vertical(
                                                        top: Radius.circular(4),
                                                      ),
                                                ),
                                              ],
                                            ),
                                          )
                                          .toList(),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          );
                        }
                      },
                    ),
                    Row(
                      children: [
                        Expanded(
                          child: GestureDetector(
                            behavior: HitTestBehavior.translucent,
                            onTap: () {
                              _chartPageController.previousPage(
                                duration: const Duration(milliseconds: 150),
                                curve: Curves.easeOut,
                              );
                            },
                          ),
                        ),
                        Expanded(
                          child: GestureDetector(
                            behavior: HitTestBehavior.translucent,
                            onTap: () {
                              _chartPageController.nextPage(
                                duration: const Duration(milliseconds: 150),
                                curve: Curves.easeOut,
                              );
                            },
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
        ),

        const SizedBox(height: 24),
        SizedBox(
          height: 310,
          child: Stack(
            children: [
              PageView.builder(
                controller: _donutPageController,
                physics: const NeverScrollableScrollPhysics(),
                itemBuilder: (context, index) {
                  final pageType = index % 2;
                  if (pageType == 0) {
                    // Phone-storage-style stacked bar for account balances
                    final activeAccounts =
                        widget.accounts
                            .where((a) => a.currentBalance > 0)
                            .toList()
                          ..sort(
                            (a, b) =>
                                b.currentBalance.compareTo(a.currentBalance),
                          );
                    final totalBalance = activeAccounts.fold<double>(
                      0.0,
                      (sum, a) => sum + a.currentBalance,
                    );

                    return Column(
                      children: [
                        Text(
                          'Account Balances',
                          style: theme.textTheme.titleMedium,
                        ),
                        if (activeAccounts.isNotEmpty) ...[
                          const SizedBox(height: 4),
                          Text(
                            '$currency${totalBalance.toStringAsFixed(2)} total',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.secondary,
                              fontWeight: FontWeight.w600,
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                          const SizedBox(height: 12),
                          Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12.0,
                            ),
                            child: _StackedStorageBar(
                              key: const Key('account_balances_stacked_bar'),
                              segments: activeAccounts
                                  .map(
                                    (a) => _StorageBarSegment(
                                      color: Color(a.colorHex),
                                      value: a.currentBalance,
                                    ),
                                  )
                                  .toList(),
                              totalCapacity: totalBalance,
                            ),
                          ),
                          const SizedBox(height: 12),
                        ] else
                          const SizedBox(height: 16),
                        Expanded(
                          child: activeAccounts.isEmpty
                              ? const Center(
                                  child: Text(
                                    'No positive account balances to display.',
                                  ),
                                )
                              : ListView.builder(
                                  itemCount: activeAccounts.length,
                                  itemBuilder: (context, idx) {
                                    final a = activeAccounts[idx];
                                    final share = _formatSharePercent(
                                      a.currentBalance,
                                      totalBalance,
                                    );
                                    return Padding(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 14.0,
                                        vertical: 6.0,
                                      ),
                                      child: Row(
                                        children: [
                                          Container(
                                            width: 10,
                                            height: 10,
                                            decoration: BoxDecoration(
                                              color: Color(a.colorHex),
                                              borderRadius:
                                                  BorderRadius.circular(3),
                                            ),
                                          ),
                                          const SizedBox(width: 10),
                                          Expanded(
                                            child: Text(
                                              a.name,
                                              style: theme.textTheme.bodyMedium
                                                  ?.copyWith(
                                                    fontWeight: FontWeight.w600,
                                                  ),
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                          ),
                                          const SizedBox(width: 8),
                                          Text(
                                            '$currency${a.currentBalance.toStringAsFixed(2)}',
                                            style: theme.textTheme.bodyMedium
                                                ?.copyWith(
                                                  fontWeight: FontWeight.w600,
                                                  fontFeatures: const [
                                                    FontFeature.tabularFigures(),
                                                  ],
                                                ),
                                          ),
                                          const SizedBox(width: 6),
                                          SizedBox(
                                            width: 36,
                                            child: Text(
                                              share,
                                              textAlign: TextAlign.right,
                                              style: theme.textTheme.labelSmall
                                                  ?.copyWith(
                                                    color: theme
                                                        .colorScheme
                                                        .secondary,
                                                    fontFeatures: const [
                                                      FontFeature.tabularFigures(),
                                                    ],
                                                  ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    );
                                  },
                                ),
                        ),
                      ],
                    );
                  } else {
                    // Phone-storage-style stacked bar for expense categories
                    final activeCategories =
                        widget.categories
                            .where(
                              (c) => (widget.categoryExpenses[c.id] ?? 0.0) > 0,
                            )
                            .toList()
                          ..sort(
                            (a, b) => (widget.categoryExpenses[b.id] ?? 0.0)
                                .compareTo(
                                  widget.categoryExpenses[a.id] ?? 0.0,
                                ),
                          );
                    final totalExpense = activeCategories.fold<double>(
                      0.0,
                      (sum, c) => sum + (widget.categoryExpenses[c.id] ?? 0.0),
                    );

                    return Column(
                      children: [
                        Text(
                          'Expense Categories',
                          style: theme.textTheme.titleMedium,
                        ),
                        if (activeCategories.isNotEmpty) ...[
                          const SizedBox(height: 4),
                          Text(
                            '$currency${totalExpense.toStringAsFixed(2)} spent',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.secondary,
                              fontWeight: FontWeight.w600,
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                        ],
                        if (!snapshot.hasPriorData) ...[
                          const SizedBox(height: 4),
                          Text(
                            'Not enough data to calculate rates for this filter',
                            style: TextStyle(
                              fontSize: 11,
                              color: theme.colorScheme.onSurface.withValues(
                                alpha: 0.5,
                              ),
                              fontStyle: FontStyle.italic,
                            ),
                          ),
                        ],
                        if (activeCategories.isNotEmpty) ...[
                          const SizedBox(height: 10),
                          Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12.0,
                            ),
                            child: _StackedStorageBar(
                              key: const Key('expense_categories_stacked_bar'),
                              segments: activeCategories
                                  .map(
                                    (c) => _StorageBarSegment(
                                      color: Color(c.colorHex),
                                      value:
                                          widget.categoryExpenses[c.id] ?? 0.0,
                                    ),
                                  )
                                  .toList(),
                              totalCapacity: totalExpense,
                            ),
                          ),
                        ],
                        const SizedBox(height: 10),
                        Expanded(
                          child: activeCategories.isEmpty
                              ? const Center(
                                  child: Text(
                                    'No expenses recorded in this period.',
                                  ),
                                )
                              : ListView.builder(
                                  itemCount: activeCategories.length,
                                  itemBuilder: (context, idx) {
                                    final c = activeCategories[idx];
                                    final amount =
                                        widget.categoryExpenses[c.id] ?? 0.0;
                                    final share = _formatSharePercent(
                                      amount,
                                      totalExpense,
                                    );
                                    final trend = _getCategoryTrend(
                                      c,
                                      snapshot,
                                    );

                                    return Padding(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 14.0,
                                        vertical: 5.0,
                                      ),
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Row(
                                            children: [
                                              Container(
                                                width: 10,
                                                height: 10,
                                                decoration: BoxDecoration(
                                                  color: Color(c.colorHex),
                                                  borderRadius:
                                                      BorderRadius.circular(3),
                                                ),
                                              ),
                                              const SizedBox(width: 10),
                                              Expanded(
                                                child: Text(
                                                  c.name,
                                                  style: theme
                                                      .textTheme
                                                      .bodyMedium
                                                      ?.copyWith(
                                                        fontWeight:
                                                            FontWeight.w600,
                                                      ),
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                ),
                                              ),
                                              const SizedBox(width: 8),
                                              Text(
                                                '$currency${amount.toStringAsFixed(2)}',
                                                style: theme
                                                    .textTheme
                                                    .bodyMedium
                                                    ?.copyWith(
                                                      fontWeight:
                                                          FontWeight.w600,
                                                      fontFeatures: const [
                                                        FontFeature.tabularFigures(),
                                                      ],
                                                    ),
                                              ),
                                              const SizedBox(width: 6),
                                              SizedBox(
                                                width: 36,
                                                child: Text(
                                                  share,
                                                  textAlign: TextAlign.right,
                                                  style: theme
                                                      .textTheme
                                                      .labelSmall
                                                      ?.copyWith(
                                                        color: theme
                                                            .colorScheme
                                                            .secondary,
                                                        fontFeatures: const [
                                                          FontFeature.tabularFigures(),
                                                        ],
                                                      ),
                                                ),
                                              ),
                                            ],
                                          ),
                                          const SizedBox(height: 2),
                                          Padding(
                                            padding: const EdgeInsets.only(
                                              left: 20,
                                            ),
                                            child: _buildTrendRow(theme, trend),
                                          ),
                                        ],
                                      ),
                                    );
                                  },
                                ),
                        ),
                      ],
                    );
                  }
                },
              ),
              Row(
                children: [
                  Expanded(
                    child: GestureDetector(
                      behavior: HitTestBehavior.translucent,
                      onTap: () {
                        _donutPageController.previousPage(
                          duration: const Duration(milliseconds: 150),
                          curve: Curves.easeOut,
                        );
                      },
                    ),
                  ),
                  Expanded(
                    child: GestureDetector(
                      behavior: HitTestBehavior.translucent,
                      onTap: () {
                        _donutPageController.nextPage(
                          duration: const Duration(milliseconds: 150),
                          curve: Curves.easeOut,
                        );
                      },
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        Center(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: AppTheme.surfaceSubtle(context),
              borderRadius: BorderRadius.circular(AppTheme.pillRadius),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.touch_app,
                  size: 14,
                  color: theme.colorScheme.secondary,
                ),
                const SizedBox(width: 6),
                Text(
                  'Tap left or right to switch views',
                  style: theme.textTheme.labelSmall,
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
      ],
    );
  }
}
