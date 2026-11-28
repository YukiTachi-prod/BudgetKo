import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../database/budget_database.dart';
import '../providers/group_wallet_provider.dart';
import '../providers/ledger_provider.dart';
import '../providers/settings_provider.dart';
import '../providers/temp_group_pool_provider.dart';
import '../theme/app_theme.dart';
import '../widgets/flat_components.dart';
import 'group_wallet_screen.dart';
import 'temp_group_pool_screen.dart';

class MainTab extends StatefulWidget {
  final VoidCallback? onAddAccount;
  final ValueChanged<Account>? onEditAccount;
  final VoidCallback? onAddCategory;
  final ValueChanged<BudgetCategory>? onEditCategory;
  final ValueChanged<LedgerTransaction>? onEditTransaction;
  final ValueChanged<int>? onNavigateToTab;

  const MainTab({
    super.key,
    this.onAddAccount,
    this.onEditAccount,
    this.onAddCategory,
    this.onEditCategory,
    this.onEditTransaction,
    this.onNavigateToTab,
  });

  @override
  State<MainTab> createState() => _MainTabState();
}

class _MainTabState extends State<MainTab> {
  bool _showAllCategories = false;

  String _formatAmount(double amount, String currency, bool isHidden) {
    if (isHidden) {
      return '$currency ••••••';
    }
    final formatted = NumberFormat('#,##0.00').format(amount.abs());
    return amount < 0 ? '-$currency$formatted' : '$currency$formatted';
  }

  String _formatMetric(
    double amount,
    String currency,
    bool isHidden, {
    required String prefix,
  }) {
    if (isHidden) {
      return '••••••';
    }
    final formatted = NumberFormat('#,##0.00').format(amount.abs());
    return '$prefix$currency$formatted';
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<LedgerProvider>();
    final settings = context.watch<SettingsProvider>();
    final currency = settings.currency;
    final isHidden = settings.hideTotalAmount;
    final theme = Theme.of(context);
    final incomeColor = AppTheme.incomeColor(theme.brightness);
    final expenseColor = AppTheme.expenseColor(theme.brightness);
    final transferColor = AppTheme.transferColor(theme.brightness);

    final totalMoney = provider.accounts.fold<double>(
      0.0,
      (sum, acc) => sum + acc.currentBalance,
    );

    final totalIncome = provider.allTransactions
        .where((tx) => tx.transactionType == TransactionType.income.index)
        .fold<double>(0.0, (sum, tx) => sum + tx.amount);

    final totalExpenses = provider.allTransactions
        .where((tx) => tx.transactionType == TransactionType.expense.index)
        .fold<double>(0.0, (sum, tx) => sum + tx.amount);

    final recentTransactions = provider.recentTransactions.take(5).toList();

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // ── Main Hero Card: Total Balance ────────────────────────────
          FlatCard(
            padding: const EdgeInsets.all(22.0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      children: [
                        FlatIconBadge(
                          icon: Icons.account_balance_wallet_outlined,
                          color: theme.colorScheme.primary,
                          size: 32,
                          iconSize: 17,
                          radius: 10,
                        ),
                        const SizedBox(width: 10),
                        Text(
                          'Total Balance',
                          style: theme.textTheme.labelLarge?.copyWith(
                            color: theme.colorScheme.secondary,
                          ),
                        ),
                      ],
                    ),
                    IconButton(
                      icon: Icon(
                        isHidden
                            ? Icons.visibility_off_outlined
                            : Icons.visibility_outlined,
                        size: 20,
                        color: theme.colorScheme.secondary,
                      ),
                      style: IconButton.styleFrom(
                        backgroundColor: AppTheme.surfaceSubtle(context),
                      ),
                      tooltip: isHidden
                          ? 'Show total amount'
                          : 'Hide total amount',
                      visualDensity: VisualDensity.compact,
                      onPressed: () => settings.toggleHideTotalAmount(),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                InkWell(
                  onTap: () => settings.toggleHideTotalAmount(),
                  borderRadius: BorderRadius.circular(12),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 2.0),
                    child: Text(
                      _formatAmount(totalMoney, currency, isHidden),
                      style: theme.textTheme.headlineMedium?.copyWith(
                        fontSize: 32,
                        fontWeight: FontWeight.w700,
                        letterSpacing: isHidden ? 2.5 : -0.8,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                FlatPill(
                  label:
                      '${provider.accounts.length} ${provider.accounts.length == 1 ? 'account' : 'accounts'} active',
                  color: theme.colorScheme.secondary,
                  fontSize: 11,
                ),
              ],
            ),
          ),

          const SizedBox(height: 12),

          // ── Cash Flow Summary (Income / Expenses) ───────────────────
          Row(
            children: [
              Expanded(
                child: FlatCard(
                  padding: const EdgeInsets.all(16.0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          FlatIconBadge(
                            icon: Icons.keyboard_arrow_down_rounded,
                            color: incomeColor,
                            size: 28,
                            iconSize: 18,
                            radius: 9,
                          ),
                          const SizedBox(width: 8),
                          Flexible(
                            child: Text(
                              'Total Income',
                              style: theme.textTheme.labelMedium,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Text(
                        _formatMetric(
                          totalIncome,
                          currency,
                          isHidden,
                          prefix: '+',
                        ),
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                          color: isHidden ? null : incomeColor,
                          letterSpacing: isHidden ? 1.5 : -0.3,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: FlatCard(
                  padding: const EdgeInsets.all(16.0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          FlatIconBadge(
                            icon: Icons.keyboard_arrow_up_rounded,
                            color: expenseColor,
                            size: 28,
                            iconSize: 18,
                            radius: 9,
                          ),
                          const SizedBox(width: 8),
                          Flexible(
                            child: Text(
                              'Total Expenses',
                              style: theme.textTheme.labelMedium,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Text(
                        _formatMetric(
                          totalExpenses,
                          currency,
                          isHidden,
                          prefix: '-',
                        ),
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                          color: isHidden ? null : expenseColor,
                          letterSpacing: isHidden ? 1.5 : -0.3,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),

          // ── Group Wallet Callout / Summary Card ─────────────────────
          Consumer<GroupWalletProvider>(
            builder: (context, groupProvider, _) {
              final hasActive = groupProvider.currentWallet != null;
              final pool = groupProvider.collectivePoolBalance;
              final gCurrency =
                  groupProvider.currentWallet?.currency ?? currency;

              return FlatCard(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 14,
                ),
                child: Row(
                  children: [
                    FlatIconBadge(
                      icon: Icons.groups_rounded,
                      color: theme.colorScheme.primary,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Flexible(
                                child: Text(
                                  hasActive
                                      ? groupProvider.currentWallet!.name
                                      : 'Group Wallet',
                                  style: theme.textTheme.titleSmall,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              if (hasActive) ...[
                                const SizedBox(width: 8),
                                FlatPill(
                                  label: pool >= 0 ? 'Pool Active' : 'Deficit',
                                  color: pool >= 0 ? incomeColor : expenseColor,
                                  fontSize: 10,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 2,
                                  ),
                                ),
                              ],
                            ],
                          ),
                          const SizedBox(height: 3),
                          Text(
                            hasActive
                                ? 'Collective pool: $gCurrency${NumberFormat('#,##0.00').format(pool)} • ${groupProvider.members.length} members'
                                : 'Sync a collective budget with group members via Supabase.',
                            style: theme.textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    TextButton(
                      onPressed: () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => const GroupWalletScreen(),
                          ),
                        );
                      },
                      style: TextButton.styleFrom(
                        backgroundColor: theme.colorScheme.primaryContainer,
                        visualDensity: VisualDensity.compact,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                      ),
                      child: const Text('Open'),
                    ),
                  ],
                ),
              );
            },
          ),

          const SizedBox(height: 12),

          // ── Temporary Group Pool Callout Card ───────────────────────
          Builder(
            builder: (context) {
              TempGroupPoolProvider? tempPoolProvider;
              try {
                tempPoolProvider = context.watch<TempGroupPoolProvider>();
              } catch (_) {
                tempPoolProvider = null;
              }
              final activePool = tempPoolProvider?.activePool;
              final pCurrency = activePool?.currency ?? currency;

              return FlatCard(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 14,
                ),
                child: Row(
                  children: [
                    FlatIconBadge(
                      icon: Icons.donut_large_rounded,
                      color: theme.colorScheme.primary,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Flexible(
                                child: Text(
                                  activePool != null
                                      ? activePool.name
                                      : 'Temporary Group Pool',
                                  style: theme.textTheme.titleSmall,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              if (activePool != null) ...[
                                const SizedBox(width: 8),
                                FlatPill(
                                  label: 'Temp',
                                  color: theme.colorScheme.primary,
                                  fontSize: 10,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 2,
                                  ),
                                ),
                              ],
                            ],
                          ),
                          const SizedBox(height: 3),
                          Text(
                            activePool != null
                                ? 'Pool: $pCurrency${NumberFormat('#,##0.00').format(activePool.totalPooled)} • ${activePool.participants.length} ${activePool.participants.length == 1 ? 'person' : 'people'}'
                                : 'Split a meal & track change back — isolated from your wallets.',
                            style: theme.textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    TextButton(
                      onPressed: () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => const TempGroupPoolScreen(),
                          ),
                        );
                      },
                      style: TextButton.styleFrom(
                        backgroundColor: theme.colorScheme.primaryContainer,
                        visualDensity: VisualDensity.compact,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                      ),
                      child: const Text('Pool'),
                    ),
                  ],
                ),
              );
            },
          ),

          const SizedBox(height: 24),

          // ── Accounts ────────────────────────────────────────────────
          FlatSectionHeader(
            title: 'Accounts',
            trailing: widget.onAddAccount != null
                ? TextButton.icon(
                    onPressed: widget.onAddAccount,
                    icon: const Icon(Icons.add_rounded, size: 16),
                    label: const Text('Add Account'),
                    style: TextButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                    ),
                  )
                : null,
          ),
          const SizedBox(height: 10),
          if (provider.accounts.isEmpty)
            FlatCard(
              padding: const EdgeInsets.all(24.0),
              child: Column(
                children: [
                  FlatIconBadge(
                    icon: Icons.account_balance_wallet_outlined,
                    color: theme.colorScheme.secondary,
                    size: 48,
                    iconSize: 24,
                    radius: 16,
                  ),
                  const SizedBox(height: 12),
                  Text('No accounts yet', style: theme.textTheme.titleSmall),
                  const SizedBox(height: 4),
                  Text(
                    'Add your bank, e-wallet, or cash account to begin.',
                    style: theme.textTheme.bodySmall,
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            )
          else
            Column(
              children: provider.accounts.map((acc) {
                final accColor = Color(acc.colorHex);
                final isLow = acc.currentBalance < acc.minBalance;
                return FlatCard(
                  margin: const EdgeInsets.only(bottom: 10.0),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 14,
                  ),
                  onTap: widget.onEditAccount != null
                      ? () => widget.onEditAccount!(acc)
                      : null,
                  child: Row(
                    children: [
                      Container(
                        width: 6,
                        height: 36,
                        decoration: BoxDecoration(
                          color: accColor,
                          borderRadius: BorderRadius.circular(
                            AppTheme.pillRadius,
                          ),
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Row(
                          children: [
                            Flexible(
                              child: Text(
                                acc.name,
                                style: theme.textTheme.titleSmall,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            if (isLow) ...[
                              const SizedBox(width: 6),
                              FlatPill(
                                label: 'Low',
                                color: expenseColor,
                                fontSize: 10,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 7,
                                  vertical: 2,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        isHidden
                            ? '$currency ••••••'
                            : '$currency${NumberFormat('#,##0.00').format(acc.currentBalance)}',
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                          letterSpacing: isHidden ? 1.5 : -0.2,
                          color: isLow ? expenseColor : null,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                      if (widget.onEditAccount != null) ...[
                        const SizedBox(width: 6),
                        Icon(
                          Icons.chevron_right_rounded,
                          size: 18,
                          color: theme.colorScheme.secondary,
                        ),
                      ],
                    ],
                  ),
                );
              }).toList(),
            ),

          const SizedBox(height: 24),

          // ── Categories ──────────────────────────────────────────────
          FlatSectionHeader(
            title: 'Categories',
            trailing: widget.onAddCategory != null
                ? TextButton.icon(
                    onPressed: widget.onAddCategory,
                    icon: const Icon(Icons.add_rounded, size: 16),
                    label: const Text('Add Category'),
                    style: TextButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                    ),
                  )
                : null,
          ),
          const SizedBox(height: 10),
          if (provider.categories.isEmpty)
            FlatCard(
              padding: const EdgeInsets.all(24.0),
              child: Text(
                'No categories yet. Add one to start tracking!',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.secondary,
                ),
                textAlign: TextAlign.center,
              ),
            )
          else
            FlatCard(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ...(_showAllCategories || provider.categories.length <= 5
                          ? provider.categories
                          : provider.categories.take(5))
                      .map((cat) {
                        final catColor = Color(cat.colorHex);
                        final budgetStr = cat.dailyBudgetLimit != null
                            ? '$currency${cat.dailyBudgetLimit!.toStringAsFixed(0)}/d'
                            : cat.weeklyBudgetLimit != null
                            ? '$currency${cat.weeklyBudgetLimit!.toStringAsFixed(0)}/w'
                            : cat.monthlyBudgetLimit != null
                            ? '$currency${cat.monthlyBudgetLimit!.toStringAsFixed(0)}/m'
                            : null;
                        return InkWell(
                          onTap: widget.onEditCategory != null
                              ? () => widget.onEditCategory!(cat)
                              : null,
                          borderRadius: BorderRadius.circular(12),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 4,
                              vertical: 10,
                            ),
                            child: Row(
                              children: [
                                Container(
                                  width: 10,
                                  height: 10,
                                  decoration: BoxDecoration(
                                    color: catColor,
                                    shape: BoxShape.circle,
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Text(
                                    cat.name,
                                    style: theme.textTheme.bodyMedium?.copyWith(
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                                if (budgetStr != null) ...[
                                  FlatPill(
                                    label: budgetStr,
                                    color: catColor,
                                    fontSize: 10.5,
                                  ),
                                  const SizedBox(width: 6),
                                ],
                                Icon(
                                  Icons.chevron_right_rounded,
                                  size: 18,
                                  color: theme.colorScheme.secondary.withValues(
                                    alpha: 0.6,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      }),
                  if (provider.categories.length > 5) ...[
                    const Divider(height: 1),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton(
                        onPressed: () => setState(
                          () => _showAllCategories = !_showAllCategories,
                        ),
                        child: Text(
                          _showAllCategories
                              ? 'Show less'
                              : 'Show all (${provider.categories.length})',
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),

          const SizedBox(height: 24),

          // ── Recent Activity ─────────────────────────────────────────
          FlatSectionHeader(
            title: 'Recent Activity',
            trailing: widget.onNavigateToTab != null
                ? TextButton(
                    onPressed: () => widget.onNavigateToTab!(1),
                    style: TextButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                    ),
                    child: const Text('View All'),
                  )
                : null,
          ),
          const SizedBox(height: 10),
          if (recentTransactions.isEmpty)
            FlatCard(
              padding: const EdgeInsets.all(24.0),
              child: Center(
                child: Text(
                  'No transactions recorded yet.',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.secondary,
                  ),
                ),
              ),
            )
          else
            Column(
              children: recentTransactions.map((tx) {
                final isInc =
                    tx.transactionType == TransactionType.income.index;
                final isTransfer =
                    tx.transactionType == TransactionType.transfer.index;
                final cat = provider.categories
                    .where((c) => c.id == tx.categoryId)
                    .firstOrNull;
                final catColor = cat?.colorHex != null
                    ? Color(cat!.colorHex)
                    : null;
                final txColor = isInc
                    ? incomeColor
                    : (isTransfer ? transferColor : expenseColor);

                return FlatCard(
                  margin: const EdgeInsets.only(bottom: 10.0),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 12,
                  ),
                  onTap: widget.onEditTransaction != null
                      ? () => widget.onEditTransaction!(tx)
                      : null,
                  child: Row(
                    children: [
                      FlatIconBadge(
                        icon: isTransfer
                            ? Icons.swap_horiz_rounded
                            : (isInc
                                  ? Icons.keyboard_arrow_down_rounded
                                  : Icons.keyboard_arrow_up_rounded),
                        color: txColor,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Flexible(
                                  child: Text(
                                    tx.notes?.isNotEmpty == true
                                        ? tx.notes!
                                        : (isTransfer
                                              ? 'Transfer'
                                              : (isInc ? 'Income' : 'Expense')),
                                    style: theme.textTheme.titleSmall,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                if (cat != null) ...[
                                  const SizedBox(width: 8),
                                  FlatPill(
                                    label: cat.name,
                                    color:
                                        catColor ?? theme.colorScheme.primary,
                                    fontSize: 10,
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 2,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                            const SizedBox(height: 3),
                            Text(
                              DateFormat(
                                'MMM d, yyyy • hh:mm a',
                              ).format(tx.date),
                              style: theme.textTheme.bodySmall,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        isHidden
                            ? '••••••'
                            : '${isInc ? '+' : (isTransfer ? '' : '-')}$currency${NumberFormat('#,##0.00').format(tx.amount)}',
                        style: theme.textTheme.titleSmall?.copyWith(
                          color: isHidden ? null : txColor,
                          fontWeight: FontWeight.w700,
                          letterSpacing: isHidden ? 1.5 : -0.2,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  ),
                );
              }).toList(),
            ),
        ],
      ),
    );
  }
}
