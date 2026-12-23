import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../database/budget_database.dart';
import '../models/analytics_date_filter.dart';
import '../providers/ledger_provider.dart';
import '../providers/settings_provider.dart';
import '../theme/app_theme.dart';
import '../utils/date_util.dart';
import '../widgets/budget_analytics.dart';
import '../widgets/flat_components.dart';

class BudgetAnalyticsTab extends StatefulWidget {
  const BudgetAnalyticsTab({super.key});

  @override
  State<BudgetAnalyticsTab> createState() => _BudgetAnalyticsTabState();
}

class _BudgetAnalyticsTabState extends State<BudgetAnalyticsTab> {
  static const int _maxCustomDays = 36500;
  static final DateFormat _shortMonthDayFormat = DateFormat('MMM d');
  static final DateFormat _fullDateFormat = DateFormat('MMM d, y');

  AnalyticsFilterType _filterType = AnalyticsFilterType.last7Days;
  int _customDays = 14;
  late final TextEditingController _customDaysController =
      TextEditingController(text: '$_customDays');
  DateTime? _customStart;
  DateTime? _customEnd;

  bool _showSectionFilter = false;
  bool _showCharts = true;
  bool _showLoans = true;
  bool _showSubscriptions = true;

  @override
  void dispose() {
    _customDaysController.dispose();
    super.dispose();
  }

  void _setCustomDays(int days) {
    final clamped = days.clamp(1, _maxCustomDays);
    setState(() {
      _customDays = clamped;
      _customDaysController.text = '$clamped';
      _customDaysController.selection = TextSelection.collapsed(
        offset: _customDaysController.text.length,
      );
    });
  }

  Future<void> _pickCustomDate({
    required bool isStart,
    required AnalyticsDateRange dataWindow,
    required AnalyticsDateRange currentRange,
  }) async {
    final initialDate = isStart ? currentRange.start : currentRange.end;
    final picked = await showDatePicker(
      context: context,
      initialDate: dataWindow.clampDate(initialDate),
      firstDate: dataWindow.start,
      lastDate: dataWindow.end,
      helpText: isStart ? 'Select start date' : 'Select end date',
    );
    if (picked == null || !mounted) return;

    final clampedPicked = dataWindow.clampDate(picked);
    setState(() {
      if (isStart) {
        _customStart = clampedPicked;
        final existingEnd = dataWindow.clampDate(
          _customEnd ?? currentRange.end,
        );
        _customEnd = clampedPicked.isAfter(existingEnd)
            ? clampedPicked
            : existingEnd;
      } else {
        _customEnd = clampedPicked;
        final existingStart = dataWindow.clampDate(
          _customStart ?? currentRange.start,
        );
        _customStart = clampedPicked.isBefore(existingStart)
            ? clampedPicked
            : existingStart;
      }
    });
  }

  String _formatWindowSpan(AnalyticsDateRange range) {
    if (range.start == range.end) {
      return _fullDateFormat.format(range.start);
    }
    if (range.start.year == range.end.year) {
      return '${_shortMonthDayFormat.format(range.start)} – ${_fullDateFormat.format(range.end)}';
    }
    return '${_fullDateFormat.format(range.start)} – ${_fullDateFormat.format(range.end)}';
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<LedgerProvider>();
    final settings = context.watch<SettingsProvider>();
    final currency = settings.currency;
    final theme = Theme.of(context);
    final incomeColor = AppTheme.incomeColor(theme.brightness);
    final expenseColor = AppTheme.expenseColor(theme.brightness);
    final transferColor = AppTheme.transferColor(theme.brightness);

    final dataWindow = AnalyticsDateFilter.dataWindowFromDates(
      provider.allTransactions.map((tx) => tx.date),
    );
    final dateFilter = AnalyticsDateFilter(
      type: _filterType,
      customDays: _customDays,
      customStart: _customStart,
      customEnd: _customEnd,
    );
    final resolvedRange = dateFilter.resolveRange(dataWindow: dataWindow);

    final filteredTransactions = resolvedRange == null
        ? <LedgerTransaction>[]
        : provider.allTransactions
              .where((tx) => resolvedRange.contains(tx.date))
              .toList();

    final Map<int, double> categoryExpenses = {};
    for (var tx in filteredTransactions) {
      if (tx.transactionType == TransactionType.expense.index &&
          tx.categoryId != null) {
        categoryExpenses[tx.categoryId!] =
            (categoryExpenses[tx.categoryId!] ?? 0) + tx.amount;
      }
    }

    int activeLoansCount = 0;
    double totalBorrowed = 0.0;
    double totalRemaining = 0.0;
    for (final loan in provider.loans) {
      if (!loan.isPaid) activeLoansCount++;
      totalBorrowed += loan.amount;
      totalRemaining += loan.remainingAmount;
    }
    final debtProgress = totalBorrowed > 0
        ? (totalBorrowed - totalRemaining) / totalBorrowed
        : 0.0;

    final activeSubs = provider.subscriptions.where((s) => s.isActive).toList();
    final activeSubsCount = activeSubs.length;
    double monthlyCostSum = 0.0;
    for (final sub in activeSubs) {
      monthlyCostSum += monthlyEquivalentCost(sub.cost, sub.billingCycle);
    }

    Subscription? nextSub;
    final today = DateTime.now();
    if (activeSubs.isNotEmpty) {
      final upcomingSubs = activeSubs
          .where((s) => calendarDaysUntil(s.nextBillingDate, from: today) >= 0)
          .toList();
      final candidates = upcomingSubs.isNotEmpty ? upcomingSubs : activeSubs;
      candidates.sort((a, b) {
        final aDays = calendarDaysUntil(a.nextBillingDate, from: today);
        final bDays = calendarDaysUntil(b.nextBillingDate, from: today);
        return upcomingSubs.isNotEmpty
            ? aDays.compareTo(bDays)
            : bDays.compareTo(aDays);
      });
      nextSub = candidates.first;
    }

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          FlatSectionHeader(
            title: 'Analytics Filter',
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  icon: Icon(
                    Icons.menu_rounded,
                    size: 20,
                    color: _showSectionFilter
                        ? theme.colorScheme.primary
                        : theme.colorScheme.secondary,
                  ),
                  style: IconButton.styleFrom(
                    backgroundColor: _showSectionFilter
                        ? theme.colorScheme.primaryContainer
                        : Colors.transparent,
                  ),
                  tooltip: 'Hide/Show Sections',
                  onPressed: () {
                    setState(() => _showSectionFilter = !_showSectionFilter);
                  },
                ),
                const SizedBox(width: 4),
                FlatDropdownPill<AnalyticsFilterType>(
                  value: _filterType,
                  items: const [
                    DropdownMenuItem(
                      value: AnalyticsFilterType.today,
                      child: Text('Today'),
                    ),
                    DropdownMenuItem(
                      value: AnalyticsFilterType.last7Days,
                      child: Text('Last 7 Days'),
                    ),
                    DropdownMenuItem(
                      value: AnalyticsFilterType.last30Days,
                      child: Text('Last 30 Days'),
                    ),
                    DropdownMenuItem(
                      value: AnalyticsFilterType.lastXDays,
                      child: Text('Last X Days'),
                    ),
                    DropdownMenuItem(
                      value: AnalyticsFilterType.customRange,
                      child: Text('Custom Range'),
                    ),
                  ],
                  onChanged: (val) {
                    if (val != null) {
                      setState(() {
                        _filterType = val;
                        if (val == AnalyticsFilterType.customRange &&
                            dataWindow != null) {
                          _customStart = dataWindow.clampDate(
                            _customStart ?? dataWindow.start,
                          );
                          _customEnd = dataWindow.clampDate(
                            _customEnd ?? dataWindow.end,
                          );
                          if (_customStart!.isAfter(_customEnd!)) {
                            _customEnd = _customStart;
                          }
                        }
                      });
                    }
                  },
                ),
              ],
            ),
          ),
          if (_filterType == AnalyticsFilterType.lastXDays)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: FlatCard(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'CUSTOM WINDOW',
                          style: theme.textTheme.labelSmall?.copyWith(
                            letterSpacing: 0.8,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        if (resolvedRange != null)
                          Text(
                            _formatWindowSpan(resolvedRange),
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: theme.colorScheme.secondary,
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Text('Last', style: theme.textTheme.bodyMedium),
                        const SizedBox(width: 8),
                        IconButton(
                          key: const Key('analytics_custom_days_decrement'),
                          icon: const Text(
                            '-',
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w700,
                              height: 1.0,
                            ),
                          ),
                          style: IconButton.styleFrom(
                            backgroundColor: AppTheme.surfaceSubtle(context),
                            visualDensity: VisualDensity.compact,
                          ),
                          onPressed: _customDays > 1
                              ? () => _setCustomDays(_customDays - 1)
                              : null,
                        ),
                        const SizedBox(width: 6),
                        SizedBox(
                          width: 72,
                          child: TextField(
                            key: const Key('analytics_custom_days_input'),
                            controller: _customDaysController,
                            keyboardType: TextInputType.number,
                            textAlign: TextAlign.center,
                            inputFormatters: [
                              FilteringTextInputFormatter.digitsOnly,
                            ],
                            decoration: InputDecoration(
                              isDense: true,
                              contentPadding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 8,
                              ),
                              filled: true,
                              fillColor: AppTheme.surfaceSubtle(context),
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(
                                  AppTheme.innerRadius,
                                ),
                                borderSide: BorderSide.none,
                              ),
                            ),
                            onChanged: (value) {
                              final parsed = int.tryParse(value);
                              if (parsed != null && parsed >= 1) {
                                final clamped = parsed.clamp(1, _maxCustomDays);
                                setState(() => _customDays = clamped);
                              }
                            },
                            onEditingComplete: () {
                              _setCustomDays(_customDays);
                              FocusScope.of(context).unfocus();
                            },
                          ),
                        ),
                        const SizedBox(width: 6),
                        IconButton(
                          key: const Key('analytics_custom_days_increment'),
                          icon: const Icon(Icons.add, size: 18),
                          style: IconButton.styleFrom(
                            backgroundColor: AppTheme.surfaceSubtle(context),
                            visualDensity: VisualDensity.compact,
                          ),
                          onPressed: _customDays < _maxCustomDays
                              ? () => _setCustomDays(_customDays + 1)
                              : null,
                        ),
                        const SizedBox(width: 8),
                        Text(
                          _customDays == 1 ? 'day' : 'days',
                          style: theme.textTheme.bodyMedium,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          if (_filterType == AnalyticsFilterType.customRange)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: FlatCard(
                padding: const EdgeInsets.all(14),
                child: dataWindow == null || resolvedRange == null
                    ? Row(
                        children: [
                          Icon(
                            Icons.notes_rounded,
                            size: 18,
                            color: theme.colorScheme.secondary,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'No data entries yet. Add a transaction to choose a date range.',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: theme.colorScheme.secondary,
                              ),
                            ),
                          ),
                        ],
                      )
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                'DATE RANGE',
                                style: theme.textTheme.labelSmall?.copyWith(
                                  letterSpacing: 0.8,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              Flexible(
                                child: Text(
                                  'Window: ${_formatWindowSpan(dataWindow)}',
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    color: theme.colorScheme.secondary,
                                  ),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          Row(
                            children: [
                              Expanded(
                                child: _DatePickerPill(
                                  key: const Key(
                                    'analytics_custom_from_button',
                                  ),
                                  label: 'From',
                                  date: resolvedRange.start,
                                  onTap: () => _pickCustomDate(
                                    isStart: true,
                                    dataWindow: dataWindow,
                                    currentRange: resolvedRange,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: _DatePickerPill(
                                  key: const Key('analytics_custom_to_button'),
                                  label: 'To',
                                  date: resolvedRange.end,
                                  onTap: () => _pickCustomDate(
                                    isStart: false,
                                    dataWindow: dataWindow,
                                    currentRange: resolvedRange,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
              ),
            ),
          AnimatedCrossFade(
            duration: const Duration(milliseconds: 180),
            crossFadeState: _showSectionFilter
                ? CrossFadeState.showSecond
                : CrossFadeState.showFirst,
            firstChild: const SizedBox.shrink(),
            secondChild: Padding(
              padding: const EdgeInsets.only(top: 12),
              child: FlatCard(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'VISIBLE SECTIONS',
                      style: theme.textTheme.labelSmall?.copyWith(
                        letterSpacing: 0.8,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        FilterChip(
                          label: const Text('Charts & Budgets'),
                          selected: _showCharts,
                          showCheckmark: true,
                          onSelected: (val) =>
                              setState(() => _showCharts = val),
                        ),
                        FilterChip(
                          label: const Text('Loans Summary'),
                          selected: _showLoans,
                          showCheckmark: true,
                          onSelected: (val) => setState(() => _showLoans = val),
                        ),
                        FilterChip(
                          label: const Text('Subscriptions'),
                          selected: _showSubscriptions,
                          showCheckmark: true,
                          onSelected: (val) =>
                              setState(() => _showSubscriptions = val),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 16),
          if (_showCharts) ...[
            if (provider.categories.isNotEmpty)
              FlatCard(
                padding: const EdgeInsets.all(16.0),
                child: BudgetAnalytics(
                  accounts: provider.accounts,
                  categories: provider.categories,
                  categoryExpenses: categoryExpenses,
                  recentTransactions: filteredTransactions,
                  allTransactions: provider.allTransactions,
                  dateFilter: dateFilter,
                ),
              )
            else
              FlatCard(
                padding: const EdgeInsets.all(24),
                child: Text(
                  'No categories available yet.',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.secondary,
                  ),
                  textAlign: TextAlign.center,
                ),
              ),
            const SizedBox(height: 24),
          ],
          if (_showLoans || _showSubscriptions) ...[
            const FlatSectionHeader(title: 'Loans & Subscriptions Analytics'),
            const SizedBox(height: 12),
            if (_showLoans)
              FlatCard(
                padding: const EdgeInsets.all(18.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        FlatIconBadge(
                          icon: Icons.money_off,
                          color: expenseColor,
                          size: 36,
                          iconSize: 18,
                          radius: 11,
                        ),
                        const SizedBox(width: 12),
                        Text(
                          'Loans Summary',
                          style: theme.textTheme.titleMedium,
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text('Active Debts', style: theme.textTheme.bodySmall),
                        Text(
                          '$activeLoansCount',
                          style: theme.textTheme.titleSmall,
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'Total borrowed',
                          style: theme.textTheme.bodySmall,
                        ),
                        Text(
                          '$currency${totalBorrowed.toStringAsFixed(2)}',
                          style: theme.textTheme.bodyMedium?.copyWith(
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'Total remaining',
                          style: theme.textTheme.bodySmall,
                        ),
                        Text(
                          '$currency${totalRemaining.toStringAsFixed(2)}',
                          style: theme.textTheme.titleSmall?.copyWith(
                            color: expenseColor,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'Paid Off Progress',
                          style: theme.textTheme.labelSmall,
                        ),
                        Text(
                          '${(debtProgress * 100).toStringAsFixed(0)}% paid',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: incomeColor,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(AppTheme.pillRadius),
                      child: LinearProgressIndicator(
                        value: debtProgress,
                        color: incomeColor,
                        backgroundColor: AppTheme.surfaceSubtle(context),
                        minHeight: 8,
                      ),
                    ),
                  ],
                ),
              ),
            if (_showLoans && _showSubscriptions) const SizedBox(height: 12),
            if (_showSubscriptions)
              FlatCard(
                padding: const EdgeInsets.all(18.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        FlatIconBadge(
                          icon: Icons.autorenew,
                          color: transferColor,
                          size: 36,
                          iconSize: 18,
                          radius: 11,
                        ),
                        const SizedBox(width: 12),
                        Text(
                          'Subscriptions',
                          style: theme.textTheme.titleMedium,
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text('Active', style: theme.textTheme.bodySmall),
                        Text(
                          '$activeSubsCount',
                          style: theme.textTheme.titleSmall,
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'Est. Monthly Cost',
                          style: theme.textTheme.bodySmall,
                        ),
                        Text(
                          '$currency${monthlyCostSum.toStringAsFixed(2)}',
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: AppTheme.surfaceSubtle(context),
                        borderRadius: BorderRadius.circular(
                          AppTheme.innerRadius,
                        ),
                      ),
                      child: nextSub != null
                          ? Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Next Bill',
                                  style: theme.textTheme.labelSmall,
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  '${nextSub.name} ($currency${nextSub.cost.toStringAsFixed(2)})',
                                  style: theme.textTheme.titleSmall,
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  'Due: ${nextSub.nextBillingDate.toString().split(' ')[0]} • ${subscriptionDueStatus(nextSub.nextBillingDate, today: today)}',
                                  style: theme.textTheme.bodySmall,
                                ),
                              ],
                            )
                          : Text(
                              'No upcoming bills.',
                              style: theme.textTheme.bodySmall,
                            ),
                    ),
                  ],
                ),
              ),
          ],
        ],
      ),
    );
  }
}

class _DatePickerPill extends StatelessWidget {
  static final DateFormat _pillDateFormat = DateFormat('MMM d, y');

  final String label;
  final DateTime date;
  final VoidCallback onTap;

  const _DatePickerPill({
    super.key,
    required this.label,
    required this.date,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      color: AppTheme.surfaceSubtle(context),
      borderRadius: BorderRadius.circular(AppTheme.innerRadius),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: theme.colorScheme.secondary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      _pillDateFormat.format(date),
                      style: theme.textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              Icon(
                Icons.keyboard_arrow_down_rounded,
                size: 16,
                color: theme.colorScheme.secondary,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
