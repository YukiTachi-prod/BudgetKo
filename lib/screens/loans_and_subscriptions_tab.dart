import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../database/budget_database.dart';
import '../providers/ledger_provider.dart';
import '../providers/notification_provider.dart';
import '../providers/settings_provider.dart';
import '../theme/app_theme.dart';
import '../utils/date_util.dart';
import '../utils/math_util.dart';
import '../widgets/flat_components.dart';

class LoansAndSubscriptionsTab extends StatelessWidget {
  static final NumberFormat _amountFormat = NumberFormat('#,##0.00');
  static final DateFormat _isoDateFormat = DateFormat('yyyy-MM-dd');

  const LoansAndSubscriptionsTab({super.key});

  void _showLoanDialog(
    BuildContext context, {
    Loan? loanToEdit,
    bool isOutgoing = false,
  }) {
    final provider = context.read<LedgerProvider>();
    final isEditOutgoing = loanToEdit?.isOutgoing ?? isOutgoing;
    final creditorCtrl = TextEditingController(
      text: loanToEdit?.creditorName ?? '',
    );
    final amountCtrl = TextEditingController(
      text: loanToEdit?.amount.toString() ?? '',
    );
    final remainingCtrl = TextEditingController(
      text: loanToEdit?.remainingAmount.toString() ?? '',
    );
    final notesCtrl = TextEditingController(text: loanToEdit?.notes ?? '');
    DateTime selectedDate =
        loanToEdit?.dueDate ?? DateTime.now().add(const Duration(days: 30));
    int? selectedAccountId =
        loanToEdit?.accountId ??
        (provider.accounts.isNotEmpty ? provider.accounts.first.id : null);
    bool isPaid = loanToEdit?.isPaid ?? false;

    showDialog(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (context, setState) {
            final theme = Theme.of(context);
            return AlertDialog(
              title: Text(loanToEdit == null ? 'Add Loan' : 'Edit Loan'),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextField(
                      controller: creditorCtrl,
                      decoration: InputDecoration(
                        labelText: isEditOutgoing
                            ? 'Debtor Name (owes you)'
                            : 'Creditor Name (you owe)',
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: amountCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Total Loan Amount',
                      ),
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: remainingCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Remaining Amount',
                      ),
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<int>(
                      initialValue: selectedAccountId,
                      decoration: const InputDecoration(
                        labelText: 'Pay from Account',
                      ),
                      items: provider.accounts.map((a) {
                        return DropdownMenuItem(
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
                              const SizedBox(width: 8),
                              Text(a.name),
                            ],
                          ),
                        );
                      }).toList(),
                      onChanged: (v) => setState(() => selectedAccountId = v),
                    ),
                    const SizedBox(height: 14),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'Due: ${_isoDateFormat.format(selectedDate)}',
                          style: theme.textTheme.bodyMedium,
                        ),
                        TextButton(
                          onPressed: () async {
                            final date = await showDatePicker(
                              context: context,
                              initialDate: selectedDate,
                              firstDate: DateTime.now().subtract(
                                const Duration(days: 365),
                              ),
                              lastDate: DateTime.now().add(
                                const Duration(days: 365 * 10),
                              ),
                            );
                            if (date != null) {
                              setState(() => selectedDate = date);
                            }
                          },
                          child: const Text('Pick Date'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: notesCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Notes (Optional)',
                      ),
                    ),
                    if (loanToEdit != null) ...[
                      const SizedBox(height: 8),
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: const Text('Mark as Fully Paid'),
                        value: isPaid,
                        onChanged: (val) => setState(() => isPaid = val),
                      ),
                    ],
                  ],
                ),
              ),
              actions: [
                if (loanToEdit != null)
                  TextButton(
                    onPressed: () {
                      provider.deleteLoan(loanToEdit.id);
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
                    final creditor = creditorCtrl.text.trim();
                    final amount = parseAmount(amountCtrl.text);
                    final remaining = remainingCtrl.text.isNotEmpty
                        ? parseAmount(remainingCtrl.text)
                        : amount;
                    if (creditor.isNotEmpty && selectedAccountId != null) {
                      if (loanToEdit == null) {
                        provider.addLoan(
                          creditorName: creditor,
                          amount: amount,
                          remainingAmount: remaining,
                          dueDate: selectedDate,
                          accountId: selectedAccountId!,
                          isOutgoing: isEditOutgoing,
                          notes: notesCtrl.text.trim().isEmpty
                              ? null
                              : notesCtrl.text.trim(),
                        );
                      } else {
                        provider.updateLoan(
                          loanId: loanToEdit.id,
                          creditorName: creditor,
                          amount: amount,
                          remainingAmount: remaining,
                          dueDate: selectedDate,
                          isPaid: isPaid,
                          accountId: selectedAccountId!,
                          isOutgoing: isEditOutgoing,
                          notes: notesCtrl.text.trim().isEmpty
                              ? null
                              : notesCtrl.text.trim(),
                        );
                      }
                      Navigator.pop(ctx);
                    }
                  },
                  child: Text(loanToEdit == null ? 'Add' : 'Save'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  void _checkNotificationsSafely(
    BuildContext context,
    LedgerProvider provider,
  ) {
    try {
      context.read<NotificationProvider>().checkLedgerWarnings(provider);
    } catch (_) {}
  }

  void _showMarkSubscriptionPaidDialog(
    BuildContext context,
    Subscription sub,
    String currency,
  ) {
    final provider = context.read<LedgerProvider>();
    showDialog(
      context: context,
      builder: (ctx) {
        return AlertDialog(
          title: const Text('Mark Subscription as Paid?'),
          content: Text(
            'Have you already paid "${sub.name}" ($currency${sub.cost.toStringAsFixed(2)})?',
          ),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.pop(ctx);
                _showSubscriptionDialog(context, sub);
              },
              child: const Text('Edit'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('No'),
            ),
            FilledButton(
              onPressed: () async {
                await provider.updateSubscription(
                  subscriptionId: sub.id,
                  name: sub.name,
                  cost: sub.cost,
                  billingCycle: sub.billingCycle,
                  nextBillingDate: sub.nextBillingDate,
                  isActive: false,
                  accountId: sub.accountId,
                  notes: sub.notes,
                );
                if (ctx.mounted) Navigator.pop(ctx);
              },
              child: const Text('Yes, Paid'),
            ),
          ],
        );
      },
    );
  }

  void _showSubscriptionDialog(
    BuildContext context, [
    Subscription? subToEdit,
  ]) {
    final provider = context.read<LedgerProvider>();
    final nameCtrl = TextEditingController(text: subToEdit?.name ?? '');
    final costCtrl = TextEditingController(
      text: subToEdit?.cost.toString() ?? '',
    );
    final notesCtrl = TextEditingController(text: subToEdit?.notes ?? '');
    final parsedCycle = parseBillingCycle(
      subToEdit?.billingCycle ?? 'Every 1 Month',
    );
    final intervalCtrl = TextEditingController(
      text: parsedCycle.interval.toString(),
    );
    String selectedUnit = parsedCycle.unit;
    DateTime selectedDate =
        subToEdit?.nextBillingDate ??
        DateTime.now().add(const Duration(days: 30));
    int? selectedAccountId =
        subToEdit?.accountId ??
        (provider.accounts.isNotEmpty ? provider.accounts.first.id : null);
    bool isActive = subToEdit?.isActive ?? true;
    bool isRecurringPayment = subToEdit?.isRecurringPayment ?? false;

    showDialog(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (context, setState) {
            final theme = Theme.of(context);
            return AlertDialog(
              title: Text(
                subToEdit == null ? 'Add Subscription' : 'Edit Subscription',
              ),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextField(
                      controller: nameCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Subscription Name (e.g. Netflix)',
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: costCtrl,
                      decoration: const InputDecoration(labelText: 'Cost'),
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Text('Every', style: theme.textTheme.labelLarge),
                        const SizedBox(width: 8),
                        SizedBox(
                          width: 68,
                          child: TextField(
                            controller: intervalCtrl,
                            keyboardType: TextInputType.number,
                            textAlign: TextAlign.center,
                            decoration: const InputDecoration(hintText: '1'),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: DropdownButtonFormField<String>(
                            initialValue: selectedUnit,
                            isExpanded: true,
                            decoration: const InputDecoration(
                              labelText: 'Period',
                            ),
                            items: billingCycleUnits
                                .map(
                                  (u) => DropdownMenuItem(
                                    value: u,
                                    child: Text(u),
                                  ),
                                )
                                .toList(),
                            onChanged: (v) =>
                                setState(() => selectedUnit = v ?? 'Months'),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<int>(
                      initialValue: selectedAccountId,
                      decoration: const InputDecoration(
                        labelText: 'Pay from Account',
                      ),
                      items: provider.accounts.map((a) {
                        return DropdownMenuItem(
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
                              const SizedBox(width: 8),
                              Text(a.name),
                            ],
                          ),
                        );
                      }).toList(),
                      onChanged: (v) => setState(() => selectedAccountId = v),
                    ),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Recurring payment'),
                      value: isRecurringPayment,
                      onChanged: (value) =>
                          setState(() => isRecurringPayment = value),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'Renewal: ${_isoDateFormat.format(selectedDate)}',
                          style: theme.textTheme.bodyMedium,
                        ),
                        TextButton(
                          onPressed: () async {
                            final date = await showDatePicker(
                              context: context,
                              initialDate: selectedDate,
                              firstDate: DateTime.now().subtract(
                                const Duration(days: 30),
                              ),
                              lastDate: DateTime.now().add(
                                const Duration(days: 365 * 5),
                              ),
                            );
                            if (date != null) {
                              setState(() => selectedDate = date);
                            }
                          },
                          child: const Text('Pick Date'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: notesCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Notes (Optional)',
                      ),
                    ),
                    if (subToEdit != null) ...[
                      const SizedBox(height: 8),
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: const Text('Paid'),
                        value: !isActive,
                        onChanged: (val) => setState(() => isActive = !val),
                      ),
                    ],
                  ],
                ),
              ),
              actions: [
                if (subToEdit != null)
                  TextButton(
                    onPressed: () {
                      provider.deleteSubscription(subToEdit.id);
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
                  onPressed: () async {
                    final name = nameCtrl.text.trim();
                    final cost = parseAmount(costCtrl.text);
                    final interval =
                        int.tryParse(intervalCtrl.text.trim()) ?? 1;
                    final billingCycle = formatBillingCycle(
                      interval,
                      selectedUnit,
                    );
                    if (name.isNotEmpty && selectedAccountId != null) {
                      if (subToEdit == null) {
                        await provider.addSubscription(
                          name: name,
                          cost: cost,
                          billingCycle: billingCycle,
                          nextBillingDate: selectedDate,
                          accountId: selectedAccountId!,
                          isRecurringPayment: isRecurringPayment,
                          notes: notesCtrl.text.trim().isEmpty
                              ? null
                              : notesCtrl.text.trim(),
                        );
                      } else {
                        await provider.updateSubscription(
                          subscriptionId: subToEdit.id,
                          name: name,
                          cost: cost,
                          billingCycle: billingCycle,
                          nextBillingDate: selectedDate,
                          isActive: isActive,
                          accountId: selectedAccountId!,
                          isRecurringPayment: isRecurringPayment,
                          notes: notesCtrl.text.trim().isEmpty
                              ? null
                              : notesCtrl.text.trim(),
                        );
                      }
                      if (context.mounted) {
                        _checkNotificationsSafely(context, provider);
                      }
                      if (ctx.mounted) Navigator.pop(ctx);
                    }
                  },
                  child: Text(subToEdit == null ? 'Add' : 'Save'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  Widget _buildLoansList(
    BuildContext context,
    List<Loan> loansList,
    LedgerProvider provider,
    String currency,
    bool isOutgoing,
  ) {
    final theme = Theme.of(context);
    final incomeColor = AppTheme.incomeColor(theme.brightness);
    final expenseColor = AppTheme.expenseColor(theme.brightness);

    if (loansList.isEmpty) {
      return FlatCard(
        padding: const EdgeInsets.all(20),
        child: Text(
          'No active loans here. Add one above!',
          style: theme.textTheme.bodyMedium?.copyWith(
            color: theme.colorScheme.secondary,
          ),
          textAlign: TextAlign.center,
        ),
      );
    }

    return Column(
      children: loansList.map((loan) {
        final badgeColor = loan.isPaid
            ? incomeColor
            : (isOutgoing ? incomeColor : expenseColor);

        return FlatCard(
          margin: const EdgeInsets.only(bottom: 10),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
          onTap: () => _showLoanDialog(context, loanToEdit: loan),
          child: Row(
            children: [
              FlatIconBadge(
                icon: loan.isPaid
                    ? Icons.check
                    : (isOutgoing
                          ? Icons.keyboard_arrow_down_rounded
                          : Icons.keyboard_arrow_up_rounded),
                color: badgeColor,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      loan.creditorName,
                      style: theme.textTheme.titleSmall?.copyWith(
                        decoration: loan.isPaid
                            ? TextDecoration.lineThrough
                            : null,
                        color: loan.isPaid ? theme.colorScheme.secondary : null,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      'Due: ${_isoDateFormat.format(loan.dueDate)}',
                      style: theme.textTheme.bodySmall,
                    ),
                    if (loan.notes != null && loan.notes!.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        loan.notes!,
                        style: theme.textTheme.bodySmall?.copyWith(
                          fontStyle: FontStyle.italic,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ],
                ),
              ),
              if (!loan.isPaid) ...[
                const SizedBox(width: 8),
                SizedBox(
                  height: 32,
                  child: FilledButton.tonal(
                    style: FilledButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      minimumSize: const Size(0, 32),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(
                          AppTheme.pillRadius,
                        ),
                      ),
                    ),
                    onPressed: () {
                      provider.updateLoan(
                        loanId: loan.id,
                        creditorName: loan.creditorName,
                        amount: loan.amount,
                        remainingAmount: loan.remainingAmount,
                        dueDate: loan.dueDate,
                        isPaid: true,
                        accountId: loan.accountId,
                        isOutgoing: loan.isOutgoing,
                        notes: loan.notes,
                      );
                    },
                    child: const Text('Paid', style: TextStyle(fontSize: 12)),
                  ),
                ),
              ],
              const SizedBox(width: 10),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    '$currency${_amountFormat.format(loan.remainingAmount)}',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: loan.isPaid
                          ? theme.colorScheme.secondary
                          : (isOutgoing ? incomeColor : expenseColor),
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                  if (loan.isPaid)
                    Text(
                      'of $currency${loan.amount.toStringAsFixed(2)}',
                      style: theme.textTheme.labelSmall,
                    ),
                ],
              ),
            ],
          ),
        );
      }).toList(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<LedgerProvider>();
    final currency = context.watch<SettingsProvider>().currency;
    final theme = Theme.of(context);
    final incomeColor = AppTheme.incomeColor(theme.brightness);
    final transferColor = AppTheme.transferColor(theme.brightness);

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          FlatSectionHeader(
            title: 'Incoming Loans',
            trailing: IconButton(
              icon: Icon(Icons.add, color: theme.colorScheme.primary),
              style: IconButton.styleFrom(
                backgroundColor: theme.colorScheme.primaryContainer,
              ),
              onPressed: () => _showLoanDialog(context, isOutgoing: false),
            ),
          ),
          const SizedBox(height: 10),
          _buildLoansList(
            context,
            provider.loans.where((l) => !l.isOutgoing).toList(),
            provider,
            currency,
            false,
          ),
          const SizedBox(height: 24),

          FlatSectionHeader(
            title: 'Outgoing Loans',
            trailing: IconButton(
              icon: Icon(Icons.add, color: theme.colorScheme.primary),
              style: IconButton.styleFrom(
                backgroundColor: theme.colorScheme.primaryContainer,
              ),
              onPressed: () => _showLoanDialog(context, isOutgoing: true),
            ),
          ),
          const SizedBox(height: 10),
          _buildLoansList(
            context,
            provider.loans.where((l) => l.isOutgoing).toList(),
            provider,
            currency,
            true,
          ),

          const SizedBox(height: 24),

          FlatSectionHeader(
            title: 'Subscriptions & Bills',
            trailing: IconButton(
              icon: Icon(Icons.add, color: theme.colorScheme.primary),
              style: IconButton.styleFrom(
                backgroundColor: theme.colorScheme.primaryContainer,
              ),
              onPressed: () => _showSubscriptionDialog(context),
            ),
          ),
          const SizedBox(height: 10),
          if (provider.subscriptions.isEmpty)
            FlatCard(
              padding: const EdgeInsets.all(20),
              child: Text(
                'No active subscriptions. Add one above!',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.secondary,
                ),
                textAlign: TextAlign.center,
              ),
            )
          else
            Column(
              children: provider.subscriptions.map((sub) {
                final acc =
                    provider.accountById(sub.accountId) ??
                    provider.accounts.firstOrNull;
                final accName = acc?.name ?? 'Unknown';
                final accColor = acc != null
                    ? Color(acc.colorHex)
                    : theme.colorScheme.secondary;
                final isPaid = !sub.isActive;
                final isDueNow =
                    sub.isActive && calendarDaysUntil(sub.nextBillingDate) <= 0;

                return FlatCard(
                  margin: const EdgeInsets.only(bottom: 10),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 14,
                  ),
                  onTap: () {
                    if (isDueNow) {
                      _showMarkSubscriptionPaidDialog(context, sub, currency);
                    } else {
                      _showSubscriptionDialog(context, sub);
                    }
                  },
                  child: Row(
                    children: [
                      FlatIconBadge(
                        icon: isPaid
                            ? Icons.check
                            : Icons.autorenew,
                        color: isPaid ? incomeColor : transferColor,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Wrap(
                              spacing: 6,
                              runSpacing: 4,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                Text(
                                  sub.name,
                                  style: theme.textTheme.titleSmall?.copyWith(
                                    color: isPaid
                                        ? theme.colorScheme.secondary
                                        : null,
                                    decoration: isPaid
                                        ? TextDecoration.lineThrough
                                        : null,
                                  ),
                                ),
                                if (isPaid)
                                  FlatPill(
                                    label: 'Paid',
                                    color: incomeColor,
                                    fontSize: 10,
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 7,
                                      vertical: 2,
                                    ),
                                  ),
                                FlatPill(
                                  label: accName,
                                  color: accColor,
                                  fontSize: 10,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 7,
                                    vertical: 2,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'Next Bill: ${_isoDateFormat.format(sub.nextBillingDate)}',
                              style: theme.textTheme.bodySmall,
                            ),
                            Text(
                              isPaid
                                  ? 'Paid'
                                  : subscriptionDueStatus(sub.nextBillingDate),
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: isPaid
                                    ? incomeColor
                                    : (isDueNow
                                          ? theme.colorScheme.error
                                          : theme.colorScheme.secondary),
                                fontWeight: isPaid || isDueNow
                                    ? FontWeight.w600
                                    : null,
                              ),
                            ),
                            if (sub.notes != null && sub.notes!.isNotEmpty) ...[
                              const SizedBox(height: 2),
                              Text(
                                sub.notes!,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  fontStyle: FontStyle.italic,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(width: 10),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(
                            '$currency${_amountFormat.format(sub.cost)}',
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w700,
                              color: isPaid
                                  ? theme.colorScheme.secondary
                                  : transferColor,
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                          Text(
                            shortBillingCycleLabel(sub.billingCycle),
                            style: theme.textTheme.labelSmall,
                          ),
                        ],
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
