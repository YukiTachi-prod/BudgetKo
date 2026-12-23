import 'package:flutter/material.dart';
import 'package:flutter_colorpicker/flutter_colorpicker.dart';
import 'package:provider/provider.dart';
import '../database/budget_database.dart';
import '../providers/ledger_provider.dart';
import '../services/update_service.dart';
import '../theme/app_theme.dart';
import '../utils/math_util.dart';
import '../widgets/notification_bell.dart';
import '../widgets/notification_drawer.dart';
import '../widgets/patch_update_dialog.dart';
import 'budget_analytics_screen.dart';
import 'expenses_tab.dart';
import 'group_wallet_screen.dart';
import 'loans_and_subscriptions_tab.dart';
import 'main_tab.dart';
import 'settings_screen.dart';
import 'temp_group_pool_screen.dart';
import 'transaction_entry_screen.dart';

class BudgetScreen extends StatefulWidget {
  final UpdateService? updateService;

  const BudgetScreen({super.key, this.updateService});

  @override
  State<BudgetScreen> createState() => _BudgetScreenState();
}

class _BudgetScreenState extends State<BudgetScreen>
    with WidgetsBindingObserver {
  late final UpdateService _updateService;
  bool _isCheckingPatch = false;
  bool _isPatchDialogVisible = false;
  String? _dismissedPatchPromptKey;

  @override
  void initState() {
    super.initState();
    _updateService = widget.updateService ?? UpdateService();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _checkForPatchOnOpen();
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _checkForPatchOnOpen();
    }
  }

  Future<void> _checkForPatchOnOpen() async {
    if (_isCheckingPatch || _isPatchDialogVisible || !mounted) return;
    _isCheckingPatch = true;
    try {
      final result = await _updateService.checkForPatchOnly();
      if (!mounted || _isPatchDialogVisible) return;
      if (result.status == UpdateStatus.patchAvailable ||
          result.status == UpdateStatus.restartRequired) {
        final promptKey =
            '${result.status.name}_${result.currentPatchNumber ?? 0}_${result.nextPatchNumber ?? 0}';
        if (_dismissedPatchPromptKey == promptKey) return;
        _isPatchDialogVisible = true;
        try {
          await showPatchUpdateDialog(
            context: context,
            updateService: _updateService,
            initialResult: result,
          );
          _dismissedPatchPromptKey = promptKey;
        } finally {
          _isPatchDialogVisible = false;
        }
      }
    } finally {
      _isCheckingPatch = false;
    }
  }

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
                        Text(
                          'Account Color',
                          style: theme.textTheme.labelLarge,
                        ),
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
                              isExpanded: true,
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
    return DefaultTabController(
      length: 4,
      child: Scaffold(
        appBar: AppBar(
          leadingWidth: 100,
          leading: Padding(
            padding: const EdgeInsets.only(left: 4),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  icon: const Icon(Icons.groups_rounded, size: 21),
                  onPressed: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => const GroupWalletScreen(),
                      ),
                    );
                  },
                  tooltip: 'Group Wallet Window',
                ),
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
              ],
            ),
          ),
          bottom: const PreferredSize(
            preferredSize: Size.fromHeight(48),
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: 8),
              child: TabBar(
                isScrollable: false,
                labelPadding: EdgeInsets.zero,
                indicatorPadding: EdgeInsets.symmetric(
                  horizontal: 2,
                  vertical: 6,
                ),
                tabs: [
                  Tab(
                    child: Padding(
                      padding: EdgeInsets.symmetric(horizontal: 6),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text('Wallet', maxLines: 1, softWrap: false),
                      ),
                    ),
                  ),
                  Tab(
                    child: Padding(
                      padding: EdgeInsets.symmetric(horizontal: 6),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text('Expenses', maxLines: 1, softWrap: false),
                      ),
                    ),
                  ),
                  Tab(
                    child: Padding(
                      padding: EdgeInsets.symmetric(horizontal: 6),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          'Loans & Subs',
                          maxLines: 1,
                          softWrap: false,
                        ),
                      ),
                    ),
                  ),
                  Tab(
                    child: Padding(
                      padding: EdgeInsets.symmetric(horizontal: 6),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text('Analytics', maxLines: 1, softWrap: false),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            const NotificationBell(),
            IconButton(
              icon: const Icon(Icons.settings_rounded, size: 20),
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
                  onEditAccount: (acc) => _showAccountDialog(context, acc),
                  onAddCategory: () => _showCategoryDialog(context),
                  onEditCategory: (cat) => _showCategoryDialog(context, cat),
                  onEditTransaction: (tx) {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) =>
                            TransactionEntryScreen(transactionToEdit: tx),
                      ),
                    );
                  },
                  onNavigateToTab: (index) {
                    DefaultTabController.of(tabCtx).animateTo(index);
                  },
                );
              },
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
          icon: const Icon(Icons.add, size: 20),
          label: const Text('Add Transaction'),
        ),
      ),
    );
  }
}
