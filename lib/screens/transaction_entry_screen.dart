import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../database/budget_database.dart';
import '../providers/ledger_provider.dart';
import '../providers/settings_provider.dart';
import '../theme/app_theme.dart';
import '../utils/math_util.dart';
import '../widgets/flat_components.dart';

class TransactionEntryScreen extends StatefulWidget {
  final LedgerTransaction? transactionToEdit;

  const TransactionEntryScreen({super.key, this.transactionToEdit});

  @override
  State<TransactionEntryScreen> createState() => _TransactionEntryScreenState();
}

class _TransactionEntryScreenState extends State<TransactionEntryScreen> {
  static final RegExp _operatorSplitRegex = RegExp(r'[+\-]');

  TransactionType _type = TransactionType.expense;
  String _amountStr = '0';
  bool _saving = false;
  int? _selectedFromAccountId;
  int? _selectedToAccountId;
  int? _selectedCategoryId;
  late final TextEditingController _notesController;

  @override
  void initState() {
    super.initState();
    _notesController = TextEditingController(
      text: widget.transactionToEdit?.notes ?? '',
    );
    if (widget.transactionToEdit != null) {
      final tx = widget.transactionToEdit!;
      _type = TransactionType.values[tx.transactionType];
      _amountStr = tx.amount.toString();
      if (_amountStr.endsWith('.0')) {
        _amountStr = _amountStr.substring(0, _amountStr.length - 2);
      }
      _selectedFromAccountId = tx.fromAccountId;
      _selectedToAccountId = tx.toAccountId;
      _selectedCategoryId = tx.categoryId;
    } else {
      final provider = context.read<LedgerProvider>();
      _selectedFromAccountId = provider.lastUsedAccountId;
      final categoryId = provider.lastUsedCategoryId;
      if (provider.categories.any((c) => c.id == categoryId && c.isExpense)) {
        _selectedCategoryId = categoryId;
      }
    }
  }

  @override
  void dispose() {
    _notesController.dispose();
    super.dispose();
  }

  void _onNumpadTap(String value) {
    setState(() {
      if (value == '⌫') {
        if (_amountStr.length > 1) {
          _amountStr = _amountStr.substring(0, _amountStr.length - 1);
        } else {
          _amountStr = '0';
        }
      } else if (value == '.') {
        if (!_amountStr.split(_operatorSplitRegex).last.contains('.')) {
          _amountStr += '.';
        }
      } else if (value == '=') {
        _amountStr = parseAmount(_amountStr).toString();
        if (_amountStr.endsWith('.0')) {
          _amountStr = _amountStr.substring(0, _amountStr.length - 2);
        }
      } else {
        if (_amountStr == '0' && value != '+' && value != '-') {
          _amountStr = value;
        } else {
          _amountStr += value;
        }
      }
    });
  }

  double _calculateHypotheticalBalance(LedgerProvider provider) {
    if (_selectedFromAccountId == null) return 0.0;
    final acc = provider.accounts.firstWhere(
      (a) => a.id == _selectedFromAccountId,
    );
    double balance = acc.currentBalance;
    final amount = parseAmount(_amountStr);

    if (widget.transactionToEdit != null) {
      final oldTx = widget.transactionToEdit!;
      final oldType = TransactionType.values[oldTx.transactionType];
      if (oldTx.fromAccountId == _selectedFromAccountId) {
        if (oldType == TransactionType.expense ||
            oldType == TransactionType.transfer) {
          balance += oldTx.amount;
        } else if (oldType == TransactionType.income) {
          balance -= oldTx.amount;
        }
      }
      if (oldTx.toAccountId == _selectedFromAccountId &&
          oldType == TransactionType.transfer) {
        balance -= oldTx.amount;
      }
    }

    if (_type == TransactionType.expense || _type == TransactionType.transfer) {
      balance -= amount;
    } else if (_type == TransactionType.income) {
      balance += amount;
    }

    return balance;
  }

  Future<void> _saveTransaction() async {
    final amount = parseAmount(_amountStr);
    if (_saving) return;
    if (!amount.isFinite || amount <= 0 || _selectedFromAccountId == null) {
      return;
    }

    if (_type == TransactionType.transfer && _selectedToAccountId == null) {
      return;
    }
    if (_type != TransactionType.transfer && _selectedCategoryId == null) {
      return;
    }

    final provider = context.read<LedgerProvider>();
    final currency = context.read<SettingsProvider>().currency;

    if (_type == TransactionType.expense || _type == TransactionType.transfer) {
      final newBalance = _calculateHypotheticalBalance(provider);
      if (newBalance < 0) {
        final acc = provider.accounts.firstWhere(
          (a) => a.id == _selectedFromAccountId,
        );
        showDialog(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('Negative Balance Warning'),
            content: Text(
              'This transaction will cause the account "${acc.name}" to drop to a negative balance ($currency${newBalance.toStringAsFixed(2)}).\n\nTransaction is blocked.',
            ),
            actions: [
              FilledButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('OK'),
              ),
            ],
          ),
        );
        return;
      }
    }

    setState(() => _saving = true);
    try {
      final noteText = _notesController.text.trim();
      final String? notes = noteText.isEmpty ? null : noteText;

      if (widget.transactionToEdit != null) {
        await provider.updateTransaction(
          transactionId: widget.transactionToEdit!.id,
          amount: amount,
          date: widget.transactionToEdit!.date,
          type: _type,
          fromAccountId: _selectedFromAccountId!,
          toAccountId: _type == TransactionType.transfer
              ? _selectedToAccountId
              : null,
          categoryId: _type != TransactionType.transfer
              ? _selectedCategoryId
              : null,
          notes: notes,
        );
      } else {
        await provider.addTransaction(
          amount: amount,
          date: DateTime.now(),
          type: _type,
          fromAccountId: _selectedFromAccountId!,
          toAccountId: _type == TransactionType.transfer
              ? _selectedToAccountId
              : null,
          categoryId: _type != TransactionType.transfer
              ? _selectedCategoryId
              : null,
          notes: notes,
        );
      }

      if (!mounted) return;
      Navigator.pop(context);
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(error.toString())));
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<LedgerProvider>();
    final currency = context.watch<SettingsProvider>().currency;
    final theme = Theme.of(context);
    final isTransfer = _type == TransactionType.transfer;
    final accentTypeColor = _type == TransactionType.income
        ? AppTheme.incomeColor(theme.brightness)
        : (_type == TransactionType.transfer
              ? AppTheme.transferColor(theme.brightness)
              : AppTheme.expenseColor(theme.brightness));

    return Scaffold(
      resizeToAvoidBottomInset: false,
      appBar: AppBar(
        title: Text(
          widget.transactionToEdit != null
              ? 'Edit Transaction'
              : 'New Transaction',
        ),
        actions: widget.transactionToEdit != null
            ? [
                IconButton(
                  icon: Icon(
                    Icons.delete_outline,
                    color: theme.colorScheme.error,
                  ),
                  onPressed: () async {
                    await context.read<LedgerProvider>().deleteTransaction(
                      widget.transactionToEdit!.id,
                    );
                    if (!context.mounted) return;
                    Navigator.pop(context);
                  },
                ),
              ]
            : null,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 36),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Smooth Segmented Control for Type
            SegmentedButton<TransactionType>(
              showSelectedIcon: false,
              segments: const [
                ButtonSegment(
                  value: TransactionType.expense,
                  label: Text('Expense'),
                ),
                ButtonSegment(
                  value: TransactionType.income,
                  label: Text('Income'),
                ),
                ButtonSegment(
                  value: TransactionType.transfer,
                  label: Text('Transfer'),
                ),
              ],
              selected: {_type},
              onSelectionChanged: (set) => setState(() {
                _type = set.first;
                _selectedCategoryId = null;
              }),
            ),

            const SizedBox(height: 18),

            // Flat Amount Display Card
            FlatCard(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
              child: Column(
                children: [
                  FlatPill(
                    label: _type == TransactionType.income
                        ? 'Income'
                        : (_type == TransactionType.transfer
                              ? 'Transfer'
                              : 'Expense'),
                    color: accentTypeColor,
                    fontSize: 11,
                  ),
                  const SizedBox(height: 10),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      '$currency$_amountStr',
                      style: theme.textTheme.displayLarge?.copyWith(
                        color: accentTypeColor,
                      ),
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 14),

            // Dynamic Selectors in a Flat Card
            FlatCard(
              padding: const EdgeInsets.all(14),
              child: Column(
                children: [
                  DropdownButtonFormField<int>(
                    initialValue: _selectedFromAccountId,
                    hint: const Text('From Account'),
                    items: provider.accounts
                        .map(
                          (a) => DropdownMenuItem(
                            value: a.id,
                            child: Row(
                              children: [
                                Container(
                                  width: 10,
                                  height: 10,
                                  decoration: BoxDecoration(
                                    color: Color(a.colorHex),
                                    shape: BoxShape.circle,
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Text(a.name),
                              ],
                            ),
                          ),
                        )
                        .toList(),
                    onChanged: (v) =>
                        setState(() => _selectedFromAccountId = v),
                  ),
                  if (isTransfer) const SizedBox(height: 12),
                  if (isTransfer)
                    DropdownButtonFormField<int>(
                      initialValue: _selectedToAccountId,
                      hint: const Text('To Account'),
                      items: provider.accounts
                          .map(
                            (a) => DropdownMenuItem(
                              value: a.id,
                              child: Row(
                                children: [
                                  Container(
                                    width: 10,
                                    height: 10,
                                    decoration: BoxDecoration(
                                      color: Color(a.colorHex),
                                      shape: BoxShape.circle,
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Text(a.name),
                                ],
                              ),
                            ),
                          )
                          .toList(),
                      onChanged: (v) =>
                          setState(() => _selectedToAccountId = v),
                    ),
                  if (!isTransfer) const SizedBox(height: 12),
                  if (!isTransfer)
                    DropdownButtonFormField<int>(
                      key: ValueKey(_type),
                      initialValue:
                          provider.categories.any(
                            (c) =>
                                c.id == _selectedCategoryId &&
                                c.isExpense ==
                                    (_type == TransactionType.expense),
                          )
                          ? _selectedCategoryId
                          : null,
                      hint: const Text('Category'),
                      items: provider.categories
                          .where(
                            (c) =>
                                c.isExpense ==
                                (_type == TransactionType.expense),
                          )
                          .map(
                            (c) => DropdownMenuItem(
                              value: c.id,
                              child: Row(
                                children: [
                                  Container(
                                    width: 10,
                                    height: 10,
                                    decoration: BoxDecoration(
                                      color: Color(c.colorHex),
                                      shape: BoxShape.circle,
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Text(c.name),
                                ],
                              ),
                            ),
                          )
                          .toList(),
                      onChanged: (v) => setState(() => _selectedCategoryId = v),
                    ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _notesController,
                    maxLength: 50,
                    textInputAction: TextInputAction.done,
                    decoration: const InputDecoration(
                      labelText: 'Note',
                      hintText: 'Note (optional)',
                      counterText: '',
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 14),

            // 4x4 Smooth Flat Numpad
            _buildNumpad(context),

            const SizedBox(height: 18),

            SizedBox(
              height: 52,
              child: FilledButton(
                onPressed: _saving ? null : _saveTransaction,
                style: FilledButton.styleFrom(
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(AppTheme.pillRadius),
                  ),
                ),
                child: const Text(
                  'Save',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildNumpad(BuildContext context) {
    final theme = Theme.of(context);
    final keys = [
      '7',
      '8',
      '9',
      '+',
      '4',
      '5',
      '6',
      '-',
      '1',
      '2',
      '3',
      '⌫',
      '.',
      '0',
      '00',
      '=',
    ];
    final operatorKeys = {'+', '-', '⌫', '='};

    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: keys.length,
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 4,
        childAspectRatio: 1.55,
        crossAxisSpacing: 8,
        mainAxisSpacing: 8,
      ),
      itemBuilder: (context, index) {
        final keyLabel = keys[index];
        final isOperator = operatorKeys.contains(keyLabel);

        return FilledButton.tonal(
          style: FilledButton.styleFrom(
            backgroundColor: isOperator
                ? theme.colorScheme.primaryContainer
                : theme.cardColor,
            foregroundColor: isOperator
                ? theme.colorScheme.primary
                : theme.colorScheme.onSurface,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(AppTheme.innerRadius),
            ),
            elevation: 0,
            padding: EdgeInsets.zero,
          ),
          onPressed: () => _onNumpadTap(keyLabel),
          child: Text(
            keyLabel,
            style: TextStyle(
              fontSize: 22,
              fontWeight: isOperator ? FontWeight.w700 : FontWeight.w600,
            ),
          ),
        );
      },
    );
  }
}
