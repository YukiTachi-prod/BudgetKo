import 'package:flutter/material.dart';
import '../database/budget_database.dart';
import 'package:drift/drift.dart';

class LedgerProvider extends ChangeNotifier {
  final BudgetDatabase _db;

  List<Account> accounts = [];
  List<BudgetCategory> categories = [];
  List<LedgerTransaction> allTransactions = [];
  List<LedgerTransaction> recentTransactions = [];
  List<Loan> loans = [];
  List<Subscription> subscriptions = [];

  Map<int, Account> _accountById = const {};
  Map<int, BudgetCategory> _categoryById = const {};
  double _totalBalance = 0.0;
  double _totalIncome = 0.0;
  double _totalExpenses = 0.0;

  Account? accountById(int? id) => id == null ? null : _accountById[id];
  BudgetCategory? categoryById(int? id) =>
      id == null ? null : _categoryById[id];
  double get totalBalance => _totalBalance;
  double get totalIncome => _totalIncome;
  double get totalExpenses => _totalExpenses;

  // Sticky defaults
  int? lastUsedAccountId;
  int? lastUsedCategoryId;

  Future<void>? _initFuture;

  LedgerProvider(this._db) {
    preload();
  }

  Future<void> preload() {
    return _initFuture ??= _loadInitialData();
  }

  Future<void> _loadInitialData() async {
    await refreshData();
    if (categories.isEmpty) {
      await _db.batch((batch) {
        batch.insertAll(_db.categories, [
          CategoriesCompanion.insert(
            name: 'Food',
            iconCodePoint: Icons.fastfood.codePoint,
            isExpense: true,
            colorHex: Colors.orange.toARGB32(),
          ),
          CategoriesCompanion.insert(
            name: 'Salary',
            iconCodePoint: Icons.attach_money.codePoint,
            isExpense: false,
            colorHex: Colors.green.toARGB32(),
          ),
          CategoriesCompanion.insert(
            name: 'Transport',
            iconCodePoint: Icons.directions_bus.codePoint,
            isExpense: true,
            colorHex: Colors.blue.toARGB32(),
          ),
        ]);
      });
      categories = await _db.select(_db.categories).get();
      _categoryById = {for (final c in categories) c.id: c};
      notifyListeners();
    }
  }

  Future<void> refreshData() async {
    final results = await Future.wait([
      _db.select(_db.accounts).get(),
      _db.select(_db.categories).get(),
      (_db.select(
        _db.transactions,
      )..orderBy([(t) => OrderingTerm.desc(t.date)])).get(),
      _db.select(_db.loans).get(),
      _db.select(_db.subscriptions).get(),
    ]);

    accounts = results[0] as List<Account>;
    categories = results[1] as List<BudgetCategory>;
    allTransactions = results[2] as List<LedgerTransaction>;
    recentTransactions = allTransactions.take(50).toList();
    loans = results[3] as List<Loan>;
    subscriptions = results[4] as List<Subscription>;

    _accountById = {for (final a in accounts) a.id: a};
    _categoryById = {for (final c in categories) c.id: c};

    double balance = 0.0;
    for (final a in accounts) {
      balance += a.currentBalance;
    }
    _totalBalance = balance;

    double income = 0.0;
    double expenses = 0.0;
    final incomeIdx = TransactionType.income.index;
    final expenseIdx = TransactionType.expense.index;
    for (final tx in allTransactions) {
      if (tx.transactionType == incomeIdx) {
        income += tx.amount;
      } else if (tx.transactionType == expenseIdx) {
        expenses += tx.amount;
      }
    }
    _totalIncome = income;
    _totalExpenses = expenses;

    notifyListeners();
  }

  Future<void> addAccount(
    String name,
    double initialBalance, {
    int? colorHex,
    double minBalance = 0.0,
    String? backgroundImagePath,
  }) async {
    await _db
        .into(_db.accounts)
        .insert(
          AccountsCompanion.insert(
            name: name,
            iconCodePoint: Icons.account_balance_wallet.codePoint,
            colorHex: colorHex ?? Colors.blue.toARGB32(),
            initialBalance: Value(initialBalance),
            currentBalance: Value(initialBalance),
            minBalance: Value(minBalance),
            backgroundImagePath: Value(backgroundImagePath),
          ),
        );
    await refreshData();
  }

  Future<void> addCategory(
    String name,
    bool isExpense,
    double? monthlyLimit, {
    double? dailyLimit,
    double? weeklyLimit,
    int? colorHex,
  }) async {
    await _db
        .into(_db.categories)
        .insert(
          CategoriesCompanion.insert(
            name: name,
            iconCodePoint: isExpense
                ? Icons.shopping_bag.codePoint
                : Icons.attach_money.codePoint,
            colorHex:
                colorHex ??
                (isExpense
                    ? Colors.purple.toARGB32()
                    : Colors.green.toARGB32()),
            isExpense: isExpense,
            monthlyBudgetLimit: Value(monthlyLimit),
            dailyBudgetLimit: Value(dailyLimit),
            weeklyBudgetLimit: Value(weeklyLimit),
          ),
        );
    await refreshData();
  }

  Future<void> updateAccount(
    int accountId,
    String name,
    double balance, {
    int? colorHex,
    double? minBalance,
    String? backgroundImagePath,
    bool clearBackgroundImage = false,
  }) async {
    await (_db.update(
      _db.accounts,
    )..where((a) => a.id.equals(accountId))).write(
      AccountsCompanion(
        name: Value(name),
        currentBalance: Value(balance),
        colorHex: colorHex != null ? Value(colorHex) : const Value.absent(),
        minBalance: minBalance != null
            ? Value(minBalance)
            : const Value.absent(),
        backgroundImagePath: clearBackgroundImage
            ? const Value(null)
            : (backgroundImagePath != null
                  ? Value(backgroundImagePath)
                  : const Value.absent()),
      ),
    );
    await refreshData();
  }

  Future<void> deleteAccount(int accountId) async {
    await _db.transaction(() async {
      final transfers =
          await (_db.select(_db.transactions)..where(
                (t) =>
                    t.transactionType.equals(TransactionType.transfer.index) &
                    (t.fromAccountId.equals(accountId) |
                        t.toAccountId.equals(accountId)),
              ))
              .get();
      for (final tx in transfers) {
        if (tx.fromAccountId != accountId) {
          await _adjustBalance(tx.fromAccountId, tx.amount);
        } else if (tx.toAccountId != null && tx.toAccountId != accountId) {
          await _adjustBalance(tx.toAccountId!, -tx.amount);
        }
      }
      await (_db.delete(_db.transactions)..where(
            (t) =>
                t.fromAccountId.equals(accountId) |
                t.toAccountId.equals(accountId),
          ))
          .go();
      await (_db.delete(
        _db.loans,
      )..where((l) => l.accountId.equals(accountId))).go();
      await (_db.delete(
        _db.subscriptions,
      )..where((s) => s.accountId.equals(accountId))).go();
      await (_db.delete(
        _db.accounts,
      )..where((a) => a.id.equals(accountId))).go();
    });
    if (lastUsedAccountId == accountId) lastUsedAccountId = null;
    await refreshData();
  }

  Future<void> updateCategory(
    int categoryId,
    String name,
    bool isExpense,
    double? monthlyLimit, {
    double? dailyLimit,
    double? weeklyLimit,
    int? colorHex,
  }) async {
    await (_db.update(
      _db.categories,
    )..where((c) => c.id.equals(categoryId))).write(
      CategoriesCompanion(
        name: Value(name),
        isExpense: Value(isExpense),
        monthlyBudgetLimit: Value(monthlyLimit),
        dailyBudgetLimit: Value(dailyLimit),
        weeklyBudgetLimit: Value(weeklyLimit),
        iconCodePoint: Value(
          isExpense
              ? Icons.shopping_bag.codePoint
              : Icons.attach_money.codePoint,
        ),
        colorHex: Value(
          colorHex ??
              (isExpense ? Colors.purple.toARGB32() : Colors.green.toARGB32()),
        ),
      ),
    );
    await refreshData();
  }

  Future<void> deleteCategory(int categoryId) async {
    await _db.transaction(() async {
      await (_db.update(_db.transactions)
            ..where((t) => t.categoryId.equals(categoryId)))
          .write(const TransactionsCompanion(categoryId: Value(null)));
      await (_db.delete(
        _db.categories,
      )..where((c) => c.id.equals(categoryId))).go();
    });
    if (lastUsedCategoryId == categoryId) lastUsedCategoryId = null;
    await refreshData();
  }

  Future<void> addTransaction({
    required double amount,
    required DateTime date,
    required TransactionType type,
    required int fromAccountId,
    int? toAccountId,
    int? categoryId,
    String? notes,
  }) async {
    _validateTransaction(amount, type, fromAccountId, toAccountId);
    await _db.transaction(() async {
      // 1. Insert Transaction
      await _db
          .into(_db.transactions)
          .insert(
            TransactionsCompanion.insert(
              amount: amount,
              date: date,
              transactionType: type.index,
              fromAccountId: fromAccountId,
              toAccountId: Value(toAccountId),
              categoryId: Value(categoryId),
              notes: Value(notes),
            ),
          );

      await _applyTransactionBalance(type, fromAccountId, toAccountId, amount);
      await _validateBalances({fromAccountId, ?toAccountId});
    });

    // Update sticky defaults
    lastUsedAccountId = fromAccountId;
    if (categoryId != null) lastUsedCategoryId = categoryId;

    await refreshData();
  }

  Future<void> updateTransaction({
    required int transactionId,
    required double amount,
    required DateTime date,
    required TransactionType type,
    required int fromAccountId,
    int? toAccountId,
    int? categoryId,
    String? notes,
  }) async {
    _validateTransaction(amount, type, fromAccountId, toAccountId);
    await _db.transaction(() async {
      final oldTx = await (_db.select(
        _db.transactions,
      )..where((t) => t.id.equals(transactionId))).getSingle();

      await _applyTransactionBalance(
        TransactionType.values[oldTx.transactionType],
        oldTx.fromAccountId,
        oldTx.toAccountId,
        -oldTx.amount,
      );
      await _applyTransactionBalance(type, fromAccountId, toAccountId, amount);
      await _validateBalances({
        fromAccountId,
        ?toAccountId,
        oldTx.fromAccountId,
        if (oldTx.toAccountId != null) oldTx.toAccountId!,
      });

      await (_db.update(
        _db.transactions,
      )..where((t) => t.id.equals(transactionId))).write(
        TransactionsCompanion(
          amount: Value(amount),
          date: Value(date),
          transactionType: Value(type.index),
          fromAccountId: Value(fromAccountId),
          toAccountId: Value(toAccountId),
          categoryId: Value(categoryId),
          notes: Value(notes),
        ),
      );
    });

    await refreshData();
  }

  Future<void> deleteTransaction(int transactionId) async {
    await _db.transaction(() async {
      final oldTx = await (_db.select(
        _db.transactions,
      )..where((t) => t.id.equals(transactionId))).getSingle();

      await _applyTransactionBalance(
        TransactionType.values[oldTx.transactionType],
        oldTx.fromAccountId,
        oldTx.toAccountId,
        -oldTx.amount,
      );
      await (_db.delete(
        _db.transactions,
      )..where((t) => t.id.equals(transactionId))).go();
    });
    await refreshData();
  }

  void _validateTransaction(
    double amount,
    TransactionType type,
    int fromAccountId,
    int? toAccountId,
  ) {
    if (!amount.isFinite || amount <= 0) {
      throw ArgumentError('Enter a positive, finite amount.');
    }
    if (type == TransactionType.transfer &&
        (toAccountId == null || toAccountId == fromAccountId)) {
      throw ArgumentError('Choose two different accounts for a transfer.');
    }
  }

  Future<void> _applyTransactionBalance(
    TransactionType type,
    int fromId,
    int? toId,
    double amount,
  ) async {
    await _adjustBalance(
      fromId,
      type == TransactionType.income ? amount : -amount,
    );
    if (type == TransactionType.transfer && toId != null) {
      await _adjustBalance(toId, amount);
    }
  }

  Future<void> _adjustBalance(int accountId, double delta) async {
    final account = await (_db.select(
      _db.accounts,
    )..where((a) => a.id.equals(accountId))).getSingleOrNull();
    if (account == null) {
      throw StateError('The selected account no longer exists.');
    }
    await _updateAccountBalance(accountId, account.currentBalance + delta);
  }

  Future<void> _validateBalances(Set<int> accountIds) async {
    final negative =
        await (_db.select(_db.accounts)..where(
              (a) =>
                  a.id.isIn(accountIds) &
                  a.currentBalance.isSmallerThanValue(0),
            ))
            .get();
    if (negative.isNotEmpty) {
      throw StateError(
        'This transaction would leave an account with a negative balance.',
      );
    }
  }

  Future<void> _updateAccountBalance(int accountId, double newBalance) async {
    await (_db.update(_db.accounts)..where((a) => a.id.equals(accountId)))
        .write(AccountsCompanion(currentBalance: Value(newBalance)));
  }

  // ── Loans Management ──────────────────────────────────────────
  Future<void> addLoan({
    required String creditorName,
    required double amount,
    required double remainingAmount,
    required DateTime dueDate,
    required int accountId,
    required bool isOutgoing,
    String? notes,
  }) async {
    await _db
        .into(_db.loans)
        .insert(
          LoansCompanion.insert(
            creditorName: creditorName,
            amount: amount,
            remainingAmount: remainingAmount,
            dueDate: dueDate,
            accountId: accountId,
            notes: Value(notes),
            isPaid: const Value(false),
            isOutgoing: Value(isOutgoing),
          ),
        );
    await refreshData();
  }

  Future<void> updateLoan({
    required int loanId,
    required String creditorName,
    required double amount,
    required double remainingAmount,
    required DateTime dueDate,
    required bool isPaid,
    required int accountId,
    required bool isOutgoing,
    String? notes,
  }) async {
    await _db.transaction(() async {
      final oldLoan = await (_db.select(
        _db.loans,
      )..where((l) => l.id.equals(loanId))).getSingle();

      if (!oldLoan.isPaid && isPaid) {
        await _adjustBalance(
          accountId,
          isOutgoing ? remainingAmount : -remainingAmount,
        );
      } else if (oldLoan.isPaid && !isPaid) {
        await _adjustBalance(
          accountId,
          isOutgoing ? -remainingAmount : remainingAmount,
        );
      }
      await (_db.update(_db.loans)..where((l) => l.id.equals(loanId))).write(
        LoansCompanion(
          creditorName: Value(creditorName),
          amount: Value(amount),
          remainingAmount: Value(remainingAmount),
          dueDate: Value(dueDate),
          isPaid: Value(isPaid),
          accountId: Value(accountId),
          notes: Value(notes),
          isOutgoing: Value(isOutgoing),
        ),
      );
    });
    await refreshData();
  }

  Future<void> deleteLoan(int loanId) async {
    await (_db.delete(_db.loans)..where((l) => l.id.equals(loanId))).go();
    await refreshData();
  }

  // ── Subscriptions Management ──────────────────────────────────
  Future<void> addSubscription({
    required String name,
    required double cost,
    required String billingCycle,
    required DateTime nextBillingDate,
    required int accountId,
    bool isRecurringPayment = false,
    String? notes,
  }) async {
    await _db
        .into(_db.subscriptions)
        .insert(
          SubscriptionsCompanion.insert(
            name: name,
            cost: cost,
            billingCycle: billingCycle,
            nextBillingDate: nextBillingDate,
            accountId: accountId,
            notes: Value(notes),
            isActive: const Value(true),
            isRecurringPayment: Value(isRecurringPayment),
          ),
        );
    await refreshData();
  }

  Future<void> updateSubscription({
    required int subscriptionId,
    required String name,
    required double cost,
    required String billingCycle,
    required DateTime nextBillingDate,
    required bool isActive,
    required int accountId,
    bool? isRecurringPayment,
    String? notes,
  }) async {
    await (_db.update(
      _db.subscriptions,
    )..where((s) => s.id.equals(subscriptionId))).write(
      SubscriptionsCompanion(
        name: Value(name),
        cost: Value(cost),
        billingCycle: Value(billingCycle),
        nextBillingDate: Value(nextBillingDate),
        isActive: Value(isActive),
        isRecurringPayment: isRecurringPayment == null
            ? const Value.absent()
            : Value(isRecurringPayment),
        accountId: Value(accountId),
        notes: Value(notes),
      ),
    );
    await refreshData();
  }

  Future<void> deleteSubscription(int subscriptionId) async {
    await (_db.delete(
      _db.subscriptions,
    )..where((s) => s.id.equals(subscriptionId))).go();
    await refreshData();
  }

  /// Permanently deletes all local ledger data and re-seeds default categories.
  Future<void> clearAllData() async {
    await _db.transaction(() async {
      await _db.delete(_db.transactions).go();
      await _db.delete(_db.loans).go();
      await _db.delete(_db.subscriptions).go();
      await _db.delete(_db.accounts).go();
      await _db.delete(_db.categories).go();
    });
    lastUsedAccountId = null;
    lastUsedCategoryId = null;
    await _loadInitialData();
  }
}
