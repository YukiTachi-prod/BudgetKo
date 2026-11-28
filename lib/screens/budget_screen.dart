import 'package:flutter/material.dart';
import 'package:flutter_colorpicker/flutter_colorpicker.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../database/budget_database.dart';
import '../providers/ledger_provider.dart';
import '../providers/settings_provider.dart';
import '../services/export_service.dart';
import '../theme/app_theme.dart';
import '../utils/math_util.dart';
import '../widgets/flat_components.dart';
import '../widgets/notification_bell.dart';
import '../widgets/notification_drawer.dart';
import 'budget_analytics_screen.dart';
import 'expenses_tab.dart';
import 'group_wallet_screen.dart';
import 'loans_and_subscriptions_tab.dart';
import 'main_tab.dart';
import 'settings_screen.dart';
import 'temp_group_pool_screen.dart';
import 'transaction_entry_screen.dart';

class BudgetScreen extends StatefulWidget {
  const BudgetScreen({super.key});

  @override
  State<BudgetScreen> createState() => _BudgetScreenState();
}

class _BudgetScreenState extends State<BudgetScreen> {
  bool _showAllCategories = false;
  final NumberFormat _amountFormat = NumberFormat('#,##0.00');

  void _showAccountDialog(BuildContext context, [Account? accountToEdit]) {
    final nameCtrl = TextEditingController(text: accountToEdit?.name ?? '');
    final balanceCtrl = TextEditingController(
      text: accountToEdit?.currentBalance.toString() ?? '',
    );
    final minBalanceCtrl = TextEditingController(
      text: accountToEdit?.minBalance.toString() ?? '0.0',
    );
    int? selectedColorHex = accountToEdit?.colorHex;

    showDialog(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (context, setState) {
            final theme = Theme.of(context);
            final currentColorHex =
                selectedColorHex ?? AppTheme.lightAccent.toARGB32();

            return AlertDialog(
              title: Text(
                accountToEdit == null ? 'Add Account' : 'Edit Account',
              ),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextField(
                      controller: nameCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Account Name (e.g. GCash)',
                      ),
                    ),
                    const SizedBox(height: 14),
                    TextField(
                      controller: balanceCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Initial Balance',
                      ),
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                    ),
                    const SizedBox(height: 14),
                    TextField(
                      controller: minBalanceCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Minimum Balance (Warning trigger)',
                      ),
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                    ),
                    const SizedBox(height: 18),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text('Account Color', style: theme.textTheme.labelLarge),
                        GestureDetector(
                          onTap: () {
                            showDialog(
                              context: context,
                              builder: (colorCtx) {
                                Color tempColor = Color(currentColorHex);
                                return AlertDialog(
                                  title: const Text('Pick Account Color'),
                                  content: SingleChildScrollView(
                                    child: ColorPicker(
                                      pickerColor: tempColor,
                                      onColorChanged: (c) => tempColor = c,
                                      pickerAreaHeightPercent: 0.8,
                                    ),
                                  ),
                                  actions: [
                                    TextButton(
                                      onPressed: () => Navigator.pop(colorCtx),
                                      child: const Text('Cancel'),
                                    ),
                                    FilledButton(
                                      onPressed: () {
                                        setState(() {
                                          selectedColorHex = tempColor
                                              .toARGB32();
                                        });
                                        Navigator.pop(colorCtx);
                                      },
                                      child: const Text('Select'),
                                    ),
                                  ],
                                );
                              },
                            );
                          },
                          child: Container(
                            width: 48,
                            height: 30,
                            decoration: BoxDecoration(
                              color: Color(currentColorHex),
                              borderRadius: BorderRadius.circular(
                                AppTheme.pillRadius,
                              ),
                              border: Border.all(color: theme.dividerColor),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              actions: [
                if (accountToEdit != null)
                  TextButton(
                    onPressed: () {
                      context.read<LedgerProvider>().deleteAccount(
                        accountToEdit.id,
                      );
                      Navigator.pop(ctx);
                    },
                    child: Text(
                      'Delete',
                      style: TextStyle(color: theme.colorScheme.error),
                    ),
                  ),
                TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: const Text('Cancel'),
                ),
                FilledButton(
                  onPressed: () {
                    final name = nameCtrl.text.trim();
                    final balance = parseAmount(balanceCtrl.text);
                    final minBalance = parseAmount(minBalanceCtrl.text);
                    if (name.isNotEmpty) {
                      if (accountToEdit == null) {
                        context.read<LedgerProvider>().addAccount(
                          name,
                          balance,
                          colorHex: currentColorHex,
                          minBalance: minBalance,
                        );
                      } else {
                        context.read<LedgerProvider>().updateAccount(
                          accountToEdit.id,
                          name,
                          balance,
                          colorHex: currentColorHex,
                          minBalance: minBalance,
                        );
                      }
                      Navigator.pop(ctx);
                    }
                  },
                  child: Text(accountToEdit == null ? 'Add' : 'Save'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  void _showCategoryDialog(
    BuildContext context, [
    BudgetCategory? categoryToEdit,
  ]) {
    final nameCtrl = TextEditingController(text: categoryToEdit?.name ?? '');

    String selectedPeriod = 'Monthly';
    String limitText = '';
    if (categoryToEdit != null) {
      if (categoryToEdit.dailyBudgetLimit != null) {
        selectedPeriod = 'Daily';
        limitText = categoryToEdit.dailyBudgetLimit.toString();
      } else if (categoryToEdit.weeklyBudgetLimit != null) {
        selectedPeriod = 'Weekly';
        limitText = categoryToEdit.weeklyBudgetLimit.toString();
      } else if (categoryToEdit.monthlyBudgetLimit != null) {
        selectedPeriod = 'Monthly';
        limitText = categoryToEdit.monthlyBudgetLimit.toString();
      }
    }

    final limitCtrl = TextEditingController(text: limitText);
    bool isExpense = categoryToEdit?.isExpense ?? true;
    int? selectedColorHex = categoryToEdit?.colorHex;

    showDialog(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (context, setState) {
            final theme = Theme.of(context);
            final currentColorHex =
                selectedColorHex ??
                (isExpense
                    ? const Color(0xFF8B5CF6).toARGB32()
                    : AppTheme.incomeColor(theme.brightness).toARGB32());

            return AlertDialog(
              title: Text(
                categoryToEdit == null ? 'Add Category' : 'Edit Category',
              ),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextField(
                      controller: nameCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Category Name (e.g. Food)',
                      ),
                    ),
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        Text('Type', style: theme.textTheme.labelLarge),
                        const SizedBox(width: 12),
                        ChoiceChip(
                          label: const Text('Expense'),
                          selected: isExpense,
                          onSelected: (v) {
                            setState(() {
                              isExpense = true;
                            });
                          },
                        ),
                        const SizedBox(width: 8),
                        ChoiceChip(
                          label: const Text('Income'),
                          selected: !isExpense,
                          onSelected: (v) {
                            setState(() {
                              isExpense = false;
                            });
                          },
                        ),
                      ],
                    ),
                    if (isExpense) const SizedBox(height: 14),
                    if (isExpense)
                      Row(
                        children: [
                          Expanded(
                            flex: 2,
                            child: DropdownButtonFormField<String>(
                              initialValue: selectedPeriod,
                              decoration: const InputDecoration(
                                labelText: 'Period',
                              ),
                              items: ['Daily', 'Weekly', 'Monthly']
                                  .map(
                                    (p) => DropdownMenuItem(
                                      value: p,
                                      child: Text(p),
                                    ),
                                  )
                                  .toList(),
                              onChanged: (val) {
                                if (val != null) {
                                  setState(() {
                                    selectedPeriod = val;
                                  });
                                }
                              },
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            flex: 3,
                            child: TextField(
                              controller: limitCtrl,
                              decoration: const InputDecoration(
                                labelText: 'Limit (Optional)',
                              ),
                              keyboardType:
                                  const TextInputType.numberWithOptions(
                                    decimal: true,
                                  ),
                            ),
                          ),
                        ],
                      ),
                    const SizedBox(height: 18),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'Category Color',
                          style: theme.textTheme.labelLarge,
                        ),
                        GestureDetector(
                          onTap: () {
                            showDialog(
                              context: context,
                              builder: (colorCtx) {
                                Color tempColor = Color(currentColorHex);
                                return AlertDialog(
                                  title: const Text('Pick Category Color'),
                                  content: SingleChildScrollView(
                                    child: ColorPicker(
                                      pickerColor: tempColor,
                                      onColorChanged: (c) => tempColor = c,
                                      pickerAreaHeightPercent: 0.8,
                                    ),
                                  ),
                                  actions: [
                                    TextButton(
                                      onPressed: () => Navigator.pop(colorCtx),
                                      child: const Text('Cancel'),
                                    ),
                                    FilledButton(
                                      onPressed: () {
                                        setState(() {
                                          selectedColorHex = tempColor
                                              .toARGB32();
                                        });
                                        Navigator.pop(colorCtx);
                                      },
                                      child: const Text('Select'),
                                    ),
                                  ],
                                );
                              },
                            );
                          },
                          child: Container(
                            width: 48,
                            height: 30,
                            decoration: BoxDecoration(
                              color: Color(currentColorHex),
                              borderRadius: BorderRadius.circular(
                                AppTheme.pillRadius,
                              ),
                              border: Border.all(color: theme.dividerColor),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              actions: [
                if (categoryToEdit != null)
                  TextButton(
                    onPressed: () {
                      context.read<LedgerProvider>().deleteCategory(
                        categoryToEdit.id,
                      );
                      Navigator.pop(ctx);
                    },
                    child: Text(
                      'Delete',
                      style: TextStyle(color: theme.colorScheme.error),
                    ),
                  ),
                TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: const Text('Cancel'),
                ),
                FilledButton(
                  onPressed: () {
                    final name = nameCtrl.text.trim();
                    final limit = limitCtrl.text.isNotEmpty
                        ? parseAmount(limitCtrl.text)
                        : null;

                    double? dailyLimit;
                    double? weeklyLimit;
                    double? monthlyLimit;

                    if (limit != null) {
                      if (selectedPeriod == 'Daily') {
                        dailyLimit = limit;
                      } else if (selectedPeriod == 'Weekly') {
                        weeklyLimit = limit;
                      } else {
                        monthlyLimit = limit;
                      }
                    }

                    if (name.isNotEmpty) {
                      if (categoryToEdit == null) {
                        context.read<LedgerProvider>().addCategory(
                          name,
                          isExpense,
                          monthlyLimit,
                          dailyLimit: dailyLimit,
                          weeklyLimit: weeklyLimit,
                          colorHex: currentColorHex,
                        );
                      } else {
                        context.read<LedgerProvider>().updateCategory(
                          categoryToEdit.id,
                          name,
                          isExpense,
                          monthlyLimit,
                          dailyLimit: dailyLimit,
                          weeklyLimit: weeklyLimit,
                          colorHex: currentColorHex,
                        );
                      }
                      Navigator.pop(ctx);
                    }
                  },
                  child: Text(categoryToEdit == null ? 'Add' : 'Save'),
                ),
              ],
            );
          },
        );
      },
    );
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

    final totalMoney = provider.accounts.fold(
      0.0,
      (sum, acc) => sum + acc.currentBalance,
    );
    final totalExpenses = provider.recentTransactions
        .where((tx) => tx.transactionType == TransactionType.expense.index)
        .fold(0.0, (sum, tx) => sum + tx.amount);

    return DefaultTabController(
      length: 5,
      child: Scaffold(
        appBar: AppBar(
          title: Builder(
            builder: (context) {
              final tabController = DefaultTabController.of(context);
              return AnimatedBuilder(
                animation: tabController,
                builder: (context, _) {
                  const titles = [
                    'Main',
                    'Wallet',
                    'Expenses',
                    'Loans & Subs',
                    'Analytics',
                  ];
                  final index = tabController.index;
                  return Text(
                    index >= 0 && index < titles.length
                        ? titles[index]
                        : 'BudgetKo',
                  );
                },
              );
            },
          ),
          centerTitle: true,
          leadingWidth: 108,
          leading: Padding(
            padding: const EdgeInsets.only(left: 4),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  icon: const Icon(Icons.file_download_outlined, size: 20),
                  onPressed: () async {
                    final db = context.read<BudgetDatabase>();
                    await DataExportService(db).exportLedgerToCsv();
                  },
                  tooltip: 'Export to CSV',
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: AppTheme.surfaceSubtle(context),
                    borderRadius: BorderRadius.circular(AppTheme.pillRadius),
                  ),
                  child: DropdownButtonHideUnderline(
                    child: DropdownButton<String>(
                      value: currency,
                      isDense: true,
                      dropdownColor: theme.cardColor,
                      borderRadius: BorderRadius.circular(14),
                      icon: Icon(
                        Icons.keyboard_arrow_down_rounded,
                        size: 16,
                        color: theme.colorScheme.secondary,
                      ),
                      style: theme.textTheme.labelLarge,
                      onChanged: (String? newValue) {
                        if (newValue != null) {
                          settings.setCurrency(newValue);
                        }
                      },
                      items: <String>['\$', '€', '£', '¥', '₱', '₹', '₽']
                          .map<DropdownMenuItem<String>>((String value) {
                            return DropdownMenuItem<String>(
                              value: value,
                              child: Text(value),
                            );
                          })
                          .toList(),
                    ),
                  ),
                ),
              ],
            ),
          ),
          bottom: PreferredSize(
            preferredSize: const Size.fromHeight(48),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: const TabBar(
                isScrollable: true,
                tabAlignment: TabAlignment.start,
                indicatorPadding: EdgeInsets.symmetric(
                  horizontal: 2,
                  vertical: 6,
                ),
                tabs: [
                  Tab(text: 'Main'),
                  Tab(text: 'Wallet'),
                  Tab(text: 'Expenses'),
                  Tab(text: 'Loans & Subs'),
                  Tab(text: 'Analytics'),
                ],
              ),
            ),
          ),
          actions: [
            IconButton(
              icon: const Icon(Icons.donut_large_rounded, size: 20),
              onPressed: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => const TempGroupPoolScreen(),
                  ),
                );
              },
              tooltip: 'Temporary Group Pool',
            ),
            IconButton(
              icon: const Icon(Icons.groups_rounded, size: 21),
              onPressed: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const GroupWalletScreen()),
                );
              },
              tooltip: 'Group Wallet Window',
            ),
            const NotificationBell(),
            IconButton(
              icon: const Icon(Icons.settings_outlined, size: 20),
              onPressed: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const SettingsScreen()),
                );
              },
              tooltip: 'Settings',
            ),
          ],
        ),
        endDrawer: const NotificationDrawer(),
        body: TabBarView(
          children: [
            Builder(
              builder: (tabCtx) {
                return MainTab(
                  onAddAccount: () => _showAccountDialog(context),
                  onNavigateToTab: (index) {
                    DefaultTabController.of(tabCtx).animateTo(index);
                  },
                );
              },
            ),
            // ── Wallet Tab ───────────────────────────────────────────
            SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  FlatSectionHeader(
                    title: 'Accounts',
                    subtitle: settings.hideTotalAmount
                        ? '($currency••••••)'
                        : '($currency${_amountFormat.format(totalMoney)})',
                    trailing: IconButton(
                      icon: Icon(
                        Icons.add_rounded,
                        color: theme.colorScheme.primary,
                      ),
                      style: IconButton.styleFrom(
                        backgroundColor: theme.colorScheme.primaryContainer,
                      ),
                      onPressed: () => _showAccountDialog(context),
                      tooltip: 'Add Account',
                    ),
                  ),
                  const SizedBox(height: 12),
                  if (provider.accounts.isEmpty)
                    FlatCard(
                      padding: const EdgeInsets.all(24),
                      child: Text(
                        'No accounts yet. Add one to start tracking!',
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: theme.colorScheme.secondary,
                        ),
                        textAlign: TextAlign.center,
                      ),
                    )
                  else
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: provider.accounts.map((acc) {
                        final accColor = Color(acc.colorHex);
                        final isLow = acc.currentBalance < acc.minBalance;
                        return FlatCard(
                          margin: const EdgeInsets.only(bottom: 10),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 14,
                          ),
                          onTap: () => _showAccountDialog(context, acc),
                          child: Row(
                            children: [
                              Container(
                                width: 12,
                                height: 12,
                                decoration: BoxDecoration(
                                  color: accColor,
                                  shape: BoxShape.circle,
                                ),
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
                                    if (acc.minBalance > 0) ...[
                                      const SizedBox(height: 2),
                                      Text(
                                        'Min: $currency${_amountFormat.format(acc.minBalance)}',
                                        style: theme.textTheme.bodySmall,
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                              const SizedBox(width: 8),
                              Text(
                                '$currency${_amountFormat.format(acc.currentBalance)}',
                                style: theme.textTheme.titleMedium?.copyWith(
                                  fontWeight: FontWeight.w700,
                                  color: isLow ? expenseColor : null,
                                  fontFeatures: const [
                                    FontFeature.tabularFigures(),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 6),
                              Icon(
                                Icons.chevron_right_rounded,
                                size: 18,
                                color: theme.colorScheme.secondary,
                              ),
                            ],
                          ),
                        );
                      }).toList(),
                    ),

                  const SizedBox(height: 24),
                  FlatSectionHeader(
                    title: 'Categories',
                    trailing: IconButton(
                      icon: Icon(
                        Icons.add_rounded,
                        color: theme.colorScheme.primary,
                      ),
                      style: IconButton.styleFrom(
                        backgroundColor: theme.colorScheme.primaryContainer,
                      ),
                      onPressed: () => _showCategoryDialog(context),
                      tooltip: 'Add Category',
                    ),
                  ),
                  const SizedBox(height: 12),
                  if (provider.categories.isEmpty)
                    FlatCard(
                      padding: const EdgeInsets.all(24),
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
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 8,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          ...(_showAllCategories ||
                                      provider.categories.length <= 5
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
                                  onTap: () =>
                                      _showCategoryDialog(context, cat),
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
                                            style: theme.textTheme.bodyMedium
                                                ?.copyWith(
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
                                          color: theme.colorScheme.secondary
                                              .withValues(alpha: 0.6),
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
                                  () =>
                                      _showAllCategories = !_showAllCategories,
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
                  const FlatSectionHeader(title: 'Recent Transactions'),
                  const SizedBox(height: 12),

                  if (provider.recentTransactions.isEmpty)
                    FlatCard(
                      padding: const EdgeInsets.all(24),
                      child: Text(
                        'No transactions recorded yet.',
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: theme.colorScheme.secondary,
                        ),
                        textAlign: TextAlign.center,
                      ),
                    )
                  else
                    ListView.builder(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      itemCount: provider.recentTransactions.length > 5
                          ? 5
                          : provider.recentTransactions.length,
                      itemBuilder: (context, index) {
                        final tx = provider.recentTransactions[index];
                        final isInc =
                            tx.transactionType == TransactionType.income.index;
                        final isTransfer =
                            tx.transactionType ==
                            TransactionType.transfer.index;

                        BudgetCategory? cat;
                        if (tx.categoryId != null) {
                          for (final c in provider.categories) {
                            if (c.id == tx.categoryId) {
                              cat = c;
                              break;
                            }
                          }
                        }
                        final catColor = cat != null
                            ? Color(cat.colorHex)
                            : null;
                        final txColor = isInc
                            ? incomeColor
                            : (isTransfer ? transferColor : expenseColor);

                        return FlatCard(
                          margin: const EdgeInsets.only(bottom: 10),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 12,
                          ),
                          onTap: () {
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => TransactionEntryScreen(
                                  transactionToEdit: tx,
                                ),
                              ),
                            );
                          },
                          child: Row(
                            children: [
                              FlatIconBadge(
                                icon: isTransfer
                                    ? Icons.swap_horiz_rounded
                                    : (isInc
                                          ? Icons.arrow_downward_rounded
                                          : Icons.arrow_upward_rounded),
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
                                                      : (isInc
                                                            ? 'Income'
                                                            : 'Expense')),
                                            style: theme.textTheme.titleSmall,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ),
                                        if (cat != null) ...[
                                          const SizedBox(width: 8),
                                          FlatPill(
                                            label: cat.name,
                                            color: catColor!,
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
                                '${isInc ? '+' : (isTransfer ? '' : '-')}$currency${_amountFormat.format(tx.amount)}',
                                style: theme.textTheme.titleSmall?.copyWith(
                                  color: txColor,
                                  fontWeight: FontWeight.w700,
                                  fontFeatures: const [
                                    FontFeature.tabularFigures(),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        );
                      },
                    ),

                  const SizedBox(height: 12),
                  FlatCard(
                    color: AppTheme.surfaceSubtle(context),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 14,
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'Total Expenses',
                          style: theme.textTheme.labelLarge?.copyWith(
                            color: theme.colorScheme.secondary,
                          ),
                        ),
                        Text(
                          '$currency${_amountFormat.format(totalExpenses)}',
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                            color: expenseColor,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const ExpensesTab(),
            const LoansAndSubscriptionsTab(),
            const BudgetAnalyticsTab(),
          ],
        ),
        floatingActionButton: FloatingActionButton.extended(
          onPressed: () {
            Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const TransactionEntryScreen()),
            );
          },
          icon: const Icon(Icons.add_rounded, size: 20),
          label: const Text('Add Transaction'),
        ),
      ),
    );
  }
}
