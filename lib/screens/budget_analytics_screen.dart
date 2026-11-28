import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../database/budget_database.dart';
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
  String _dateFilter = 'This Week';

  bool _showSectionFilter = false;
  bool _showCharts = true;
  bool _showLoans = true;
  bool _showSubscriptions = true;

  bool _isWithinFilter(DateTime date) {
    final now = DateTime.now();
    switch (_dateFilter) {
      case 'Today':
        return date.year == now.year &&
            date.month == now.month &&
            date.day == now.day;
      case 'This Week':
        final startOfWeek = DateTime(
          now.year,
          now.month,
          now.day - (now.weekday - 1),
        );
        final endOfWeek = DateTime(
          startOfWeek.year,
          startOfWeek.month,
          startOfWeek.day + 7,
        );
        return !date.isBefore(startOfWeek) && date.isBefore(endOfWeek);
      case 'This Month':
        return date.year == now.year && date.month == now.month;
      case 'This Year':
        return date.year == now.year;
      default:
        return true;
    }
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

    final filteredTransactions = provider.recentTransactions
        .where((tx) => _isWithinFilter(tx.date))
        .toList();

    final Map<int, double> categoryExpenses = {};
    for (var tx in filteredTransactions) {
      if (tx.transactionType == TransactionType.expense.index &&
          tx.categoryId != null) {
        categoryExpenses[tx.categoryId!] =
            (categoryExpenses[tx.categoryId!] ?? 0) + tx.amount;
      }
    }

    final activeLoansCount = provider.loans.where((l) => !l.isPaid).length;
    final totalBorrowed = provider.loans.fold(0.0, (sum, l) => sum + l.amount);
    final totalRemaining = provider.loans.fold(
      0.0,
      (sum, l) => sum + l.remainingAmount,
    );
    final debtProgress = totalBorrowed > 0
        ? (totalBorrowed - totalRemaining) / totalBorrowed
        : 0.0;

    final activeSubsCount = provider.subscriptions
        .where((s) => s.isActive)
        .length;
    double monthlyCostSum = 0.0;
    for (final sub in provider.subscriptions.where((s) => s.isActive)) {
      monthlyCostSum += monthlyEquivalentCost(sub.cost, sub.billingCycle);
    }

    Subscription? nextSub;
    final today = DateTime.now();
    final activeSubs = provider.subscriptions.where((s) => s.isActive).toList();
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
                    Icons.tune_rounded,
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
                FlatDropdownPill<String>(
                  value: _dateFilter,
                  items: ['Today', 'This Week', 'This Month', 'This Year']
                      .map((f) => DropdownMenuItem(value: f, child: Text(f)))
                      .toList(),
                  onChanged: (val) {
                    if (val != null) {
                      setState(() => _dateFilter = val);
                    }
                  },
                ),
              ],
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
                  dateFilter: _dateFilter,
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
                          icon: Icons.money_off_rounded,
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
                          icon: Icons.autorenew_rounded,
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
