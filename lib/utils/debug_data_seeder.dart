import 'dart:math';
import 'package:drift/drift.dart';
import 'package:flutter/material.dart';
import '../database/budget_database.dart';
import '../models/temp_group_pool_models.dart';
import '../providers/ledger_provider.dart';
import '../providers/temp_group_pool_provider.dart';

class _AccountSpec {
  final String name;
  final int colorHex;
  final int iconCodePoint;
  final double initialBalance;
  final double minBalance;

  const _AccountSpec({
    required this.name,
    required this.colorHex,
    required this.iconCodePoint,
    required this.initialBalance,
    required this.minBalance,
  });
}

class _CategorySpec {
  final String name;
  final bool isExpense;
  final int colorHex;
  final int iconCodePoint;
  final double? dailyLimit;
  final double? weeklyLimit;
  final double? monthlyLimit;
  final double minAmount;
  final double maxAmount;
  final List<String> sampleNotes;

  const _CategorySpec({
    required this.name,
    required this.isExpense,
    required this.colorHex,
    required this.iconCodePoint,
    this.dailyLimit,
    this.weeklyLimit,
    this.monthlyLimit,
    required this.minAmount,
    required this.maxAmount,
    required this.sampleNotes,
  });
}

/// Generates a large, realistic dataset for stress-testing charts, tables,
/// budgets, loans, subscriptions, notifications, and temporary group pools.
///
/// Automatically invoked from `main.dart` only when `kDebugMode` is true and
/// the local database is empty.
class DebugDataSeeder {
  DebugDataSeeder._();

  static const int defaultTransactionCount = 1000;
  static const int defaultHistoryDays = 400;

  static final List<_AccountSpec> _accountSpecs = [
    _AccountSpec(
      name: 'Cash Wallet',
      colorHex: const Color(0xFFF59E0B).toARGB32(),
      iconCodePoint: Icons.payments_outlined.codePoint,
      initialBalance: 18000,
      minBalance: 500,
    ),
    _AccountSpec(
      name: 'GCash',
      colorHex: const Color(0xFF2563EB).toARGB32(),
      iconCodePoint: Icons.phone_android_rounded.codePoint,
      initialBalance: 35000,
      minBalance: 1500,
    ),
    _AccountSpec(
      name: 'Maya',
      colorHex: const Color(0xFF10B981).toARGB32(),
      iconCodePoint: Icons.account_balance_wallet.codePoint,
      initialBalance: 28000,
      minBalance: 1000,
    ),
    _AccountSpec(
      name: 'BPI Savings',
      colorHex: const Color(0xFFDC2626).toARGB32(),
      iconCodePoint: Icons.account_balance.codePoint,
      initialBalance: 145000,
      minBalance: 10000,
    ),
    _AccountSpec(
      name: 'BDO Checking',
      colorHex: const Color(0xFF1D4ED8).toARGB32(),
      iconCodePoint: Icons.account_balance_outlined.codePoint,
      initialBalance: 92000,
      minBalance: 5000,
    ),
    _AccountSpec(
      name: 'GoTyme Stash',
      colorHex: const Color(0xFF0D9488).toARGB32(),
      iconCodePoint: Icons.savings_outlined.codePoint,
      initialBalance: 64000,
      minBalance: 3000,
    ),
    _AccountSpec(
      name: 'Travel Fund',
      colorHex: const Color(0xFF8B5CF6).toARGB32(),
      iconCodePoint: Icons.flight_takeoff_rounded.codePoint,
      initialBalance: 42000,
      minBalance: 0,
    ),
    _AccountSpec(
      name: 'Petty Reserve',
      colorHex: const Color(0xFF64748B).toARGB32(),
      iconCodePoint: Icons.wallet_outlined.codePoint,
      initialBalance: 2500,
      minBalance: 5000, // Intentionally triggers low-balance warning in debug
    ),
  ];

  static final List<_CategorySpec> _categorySpecs = [
    // Expense categories
    _CategorySpec(
      name: 'Food',
      isExpense: true,
      colorHex: const Color(0xFFF97316).toARGB32(),
      iconCodePoint: Icons.fastfood.codePoint,
      dailyLimit: 550,
      minAmount: 85,
      maxAmount: 480,
      sampleNotes: const [
        'Lunch bento',
        'Ramen & gyoza',
        'Chicken teriyaki',
        'Street food run',
        'Breakfast tapsilog',
        'Dinner takeout',
      ],
    ),
    _CategorySpec(
      name: 'Transport',
      isExpense: true,
      colorHex: const Color(0xFF3B82F6).toARGB32(),
      iconCodePoint: Icons.directions_bus.codePoint,
      weeklyLimit: 1800,
      minAmount: 35,
      maxAmount: 420,
      sampleNotes: const [
        'Grab ride to office',
        'MRT reload',
        'Gas refill',
        'Parking fee',
        'Toll top-up',
        'Airport shuttle',
      ],
    ),
    _CategorySpec(
      name: 'Groceries',
      isExpense: true,
      colorHex: const Color(0xFF16A34A).toARGB32(),
      iconCodePoint: Icons.shopping_cart_outlined.codePoint,
      monthlyLimit: 14000,
      minAmount: 450,
      maxAmount: 3600,
      sampleNotes: const [
        'Weekly market run',
        'S&R bulk stock',
        'Fresh produce & eggs',
        'Pantry restock',
        'Supermarket checkout',
      ],
    ),
    _CategorySpec(
      name: 'Coffee & Snacks',
      isExpense: true,
      colorHex: const Color(0xFF92400E).toARGB32(),
      iconCodePoint: Icons.local_cafe_outlined.codePoint,
      weeklyLimit: 1400,
      minAmount: 95,
      maxAmount: 340,
      sampleNotes: const [
        'Iced Spanish latte',
        'Matcha oat milk',
        'Bakery pastries',
        'Cold brew + croissant',
        'Afternoon milk tea',
      ],
    ),
    _CategorySpec(
      name: 'Dining Out',
      isExpense: true,
      colorHex: const Color(0xFFEC4899).toARGB32(),
      iconCodePoint: Icons.restaurant_outlined.codePoint,
      monthlyLimit: 7500,
      minAmount: 320,
      maxAmount: 2200,
      sampleNotes: const [
        'Samgyup night',
        'Sushi bar dinner',
        'Weekend brunch',
        'Pizza with friends',
        'Hotpot dinner',
      ],
    ),
    _CategorySpec(
      name: 'Utilities',
      isExpense: true,
      colorHex: const Color(0xFF06B6D4).toARGB32(),
      iconCodePoint: Icons.bolt_outlined.codePoint,
      monthlyLimit: 8000,
      minAmount: 650,
      maxAmount: 4200,
      sampleNotes: const [
        'Electric bill',
        'Fiber internet',
        'Water utility',
        'Mobile postpaid',
        'Condo assoc dues',
      ],
    ),
    _CategorySpec(
      name: 'Rent & Housing',
      isExpense: true,
      colorHex: const Color(0xFF6366F1).toARGB32(),
      iconCodePoint: Icons.home_outlined.codePoint,
      monthlyLimit: 20000,
      minAmount: 14000,
      maxAmount: 18500,
      sampleNotes: const [
        'Monthly apartment rent',
        'Home repair supplies',
        'Hardware store',
      ],
    ),
    _CategorySpec(
      name: 'Entertainment',
      isExpense: true,
      colorHex: const Color(0xFFA855F7).toARGB32(),
      iconCodePoint: Icons.movie_outlined.codePoint,
      monthlyLimit: 4500,
      minAmount: 220,
      maxAmount: 1850,
      sampleNotes: const [
        'Cinema tickets',
        'Steam sale game',
        'Concert pass',
        'Board game cafe',
        'Bowling night',
      ],
    ),
    _CategorySpec(
      name: 'Shopping',
      isExpense: true,
      colorHex: const Color(0xFFE11D48).toARGB32(),
      iconCodePoint: Icons.shopping_bag.codePoint,
      monthlyLimit: 9000,
      minAmount: 300,
      maxAmount: 4500,
      sampleNotes: const [
        'Uniqlo basics',
        'Running shoes',
        'Desk organizer',
        'Online parcel',
        'Gift shopping',
      ],
    ),
    _CategorySpec(
      name: 'Health & Fitness',
      isExpense: true,
      colorHex: const Color(0xFF14B8A6).toARGB32(),
      iconCodePoint: Icons.favorite_outline.codePoint,
      monthlyLimit: 4000,
      minAmount: 180,
      maxAmount: 2400,
      sampleNotes: const [
        'Pharmacy vitamins',
        'Gym pass',
        'Dental checkup',
        'Protein powder',
        'Clinic consult',
      ],
    ),
    _CategorySpec(
      name: 'Tech & Gadgets',
      isExpense: true,
      colorHex: const Color(0xFF475569).toARGB32(),
      iconCodePoint: Icons.devices_other_outlined.codePoint,
      minAmount: 450,
      maxAmount: 5500,
      sampleNotes: const [
        'USB-C hub',
        'Keycap set',
        'SSD upgrade',
        'Phone case & glass',
        'Cloud storage',
      ],
    ),
    _CategorySpec(
      name: 'Travel',
      isExpense: true,
      colorHex: const Color(0xFF0EA5E9).toARGB32(),
      iconCodePoint: Icons.luggage_outlined.codePoint,
      minAmount: 800,
      maxAmount: 6500,
      sampleNotes: const [
        'Hotel booking',
        'Ferry tickets',
        'Flight seat sale',
        'Weekend Airbnb',
        'Souvenir snacks',
      ],
    ),

    // Income categories
    _CategorySpec(
      name: 'Salary',
      isExpense: false,
      colorHex: const Color(0xFF22C55E).toARGB32(),
      iconCodePoint: Icons.attach_money.codePoint,
      minAmount: 24000,
      maxAmount: 36000,
      sampleNotes: const [
        'Bi-weekly payroll',
        'Monthly salary',
        'Payday deposit',
      ],
    ),
    _CategorySpec(
      name: 'Freelance',
      isExpense: false,
      colorHex: const Color(0xFF10B981).toARGB32(),
      iconCodePoint: Icons.laptop_mac_outlined.codePoint,
      minAmount: 3500,
      maxAmount: 18000,
      sampleNotes: const [
        'UI design sprint',
        'Mobile app consulting',
        'Client milestone',
        'Weekend bugfix bounty',
      ],
    ),
    _CategorySpec(
      name: 'Investments',
      isExpense: false,
      colorHex: const Color(0xFF059669).toARGB32(),
      iconCodePoint: Icons.trending_up.codePoint,
      minAmount: 450,
      maxAmount: 4200,
      sampleNotes: const [
        'Quarterly dividend',
        'High-yield interest',
        'ETF payout',
      ],
    ),
    _CategorySpec(
      name: 'Reimbursements',
      isExpense: false,
      colorHex: const Color(0xFF84CC16).toARGB32(),
      iconCodePoint: Icons.redeem_outlined.codePoint,
      minAmount: 300,
      maxAmount: 3500,
      sampleNotes: const [
        'Team lunch split back',
        'Office expense refund',
        'Cashback reward',
      ],
    ),
  ];

  /// Seeds fake data if the database has no accounts/transactions yet (or
  /// unconditionally when [force] is true).
  ///
  /// Returns `true` if any fake data was seeded.
  static Future<bool> seedIfEmpty({
    required BudgetDatabase db,
    required LedgerProvider ledgerProvider,
    required TempGroupPoolProvider tempGroupPoolProvider,
    bool force = false,
    int transactionCount = defaultTransactionCount,
    int historyDays = defaultHistoryDays,
    int randomSeed = 42,
    DateTime? now,
  }) async {
    final shouldSeedLedger =
        force ||
        (ledgerProvider.accounts.isEmpty &&
            ledgerProvider.allTransactions.isEmpty &&
            ledgerProvider.loans.isEmpty &&
            ledgerProvider.subscriptions.isEmpty);
    final shouldSeedPools = force || tempGroupPoolProvider.pools.isEmpty;

    if (!shouldSeedLedger && !shouldSeedPools) {
      return false;
    }

    final anchor = now ?? DateTime.now();
    final rng = Random(randomSeed);

    if (shouldSeedLedger) {
      await _seedLedger(
        db: db,
        ledgerProvider: ledgerProvider,
        forceClear: force,
        transactionCount: transactionCount,
        historyDays: historyDays,
        rng: rng,
        now: anchor,
      );
    }

    if (shouldSeedPools) {
      await _seedTempGroupPools(
        tempGroupPoolProvider: tempGroupPoolProvider,
        forceClear: force,
      );
    }

    debugPrint(
      '[DebugDataSeeder] Seeded ${ledgerProvider.accounts.length} accounts, '
      '${ledgerProvider.categories.length} categories, '
      '${ledgerProvider.allTransactions.length} transactions, '
      '${ledgerProvider.loans.length} loans, '
      '${ledgerProvider.subscriptions.length} subscriptions, and '
      '${tempGroupPoolProvider.pools.length} temporary group pools.',
    );

    return true;
  }

  static Future<void> _seedLedger({
    required BudgetDatabase db,
    required LedgerProvider ledgerProvider,
    required bool forceClear,
    required int transactionCount,
    required int historyDays,
    required Random rng,
    required DateTime now,
  }) async {
    await db.transaction(() async {
      if (forceClear) {
        await db.delete(db.transactions).go();
        await db.delete(db.loans).go();
        await db.delete(db.subscriptions).go();
        await db.delete(db.accounts).go();
        await db.delete(db.categories).go();
      } else {
        // Clear seeded default categories so we insert the full consistent set.
        await db.delete(db.categories).go();
      }

      // 1. Insert accounts and capture IDs
      final accountIds = <int>[];
      final balances = <int, double>{};
      for (final spec in _accountSpecs) {
        final id = await db
            .into(db.accounts)
            .insert(
              AccountsCompanion.insert(
                name: spec.name,
                iconCodePoint: spec.iconCodePoint,
                colorHex: spec.colorHex,
                initialBalance: Value(spec.initialBalance),
                currentBalance: Value(spec.initialBalance),
                minBalance: Value(spec.minBalance),
              ),
            );
        accountIds.add(id);
        balances[id] = spec.initialBalance;
      }

      // 2. Insert categories and capture IDs
      final expenseCategoryIds = <int>[];
      final expenseSpecsById = <int, _CategorySpec>{};
      final incomeCategoryIds = <int>[];
      final incomeSpecsById = <int, _CategorySpec>{};
      int? rentCategoryId;
      int? utilitiesCategoryId;
      int? salaryCategoryId;

      for (final spec in _categorySpecs) {
        final id = await db
            .into(db.categories)
            .insert(
              CategoriesCompanion.insert(
                name: spec.name,
                iconCodePoint: spec.iconCodePoint,
                colorHex: spec.colorHex,
                isExpense: spec.isExpense,
                dailyBudgetLimit: Value(spec.dailyLimit),
                weeklyBudgetLimit: Value(spec.weeklyLimit),
                monthlyBudgetLimit: Value(spec.monthlyLimit),
              ),
            );
        if (spec.isExpense) {
          expenseCategoryIds.add(id);
          expenseSpecsById[id] = spec;
          if (spec.name == 'Rent & Housing') rentCategoryId = id;
          if (spec.name == 'Utilities') utilitiesCategoryId = id;
        } else {
          incomeCategoryIds.add(id);
          incomeSpecsById[id] = spec;
          if (spec.name == 'Salary') salaryCategoryId = id;
        }
      }

      // Exclude Petty Reserve (last account) from normal spending so it stays
      // below its minBalance and triggers a low-balance warning.
      final activeAccountIds = accountIds.sublist(0, accountIds.length - 1);
      final pettyReserveId = accountIds.last;
      final salaryAccountId = accountIds[3]; // BPI Savings

      // 3. Build a large set of realistic transactions across [historyDays]
      final txCompanions = <TransactionsCompanion>[];

      double roundCents(double value) => (value * 100).roundToDouble() / 100.0;

      double randomBetween(double min, double max) =>
          roundCents(min + rng.nextDouble() * (max - min));

      void recordIncome({
        required double amount,
        required DateTime date,
        required int accountId,
        required int categoryId,
        required String note,
      }) {
        balances[accountId] = roundCents((balances[accountId] ?? 0) + amount);
        txCompanions.add(
          TransactionsCompanion.insert(
            amount: amount,
            date: date,
            transactionType: TransactionType.income.index,
            fromAccountId: accountId,
            categoryId: Value(categoryId),
            notes: Value(note),
          ),
        );
      }

      bool recordExpense({
        required double amount,
        required DateTime date,
        required int categoryId,
        required String note,
        int? preferredAccountId,
      }) {
        int? chosenId;
        if (preferredAccountId != null &&
            (balances[preferredAccountId] ?? 0) >= amount) {
          chosenId = preferredAccountId;
        } else {
          // Pick a random active account that can cover the expense
          final candidates = activeAccountIds
              .where((id) => (balances[id] ?? 0) >= amount)
              .toList();
          if (candidates.isEmpty) return false;
          chosenId = candidates[rng.nextInt(candidates.length)];
        }

        balances[chosenId] = roundCents((balances[chosenId] ?? 0) - amount);
        txCompanions.add(
          TransactionsCompanion.insert(
            amount: amount,
            date: date,
            transactionType: TransactionType.expense.index,
            fromAccountId: chosenId,
            categoryId: Value(categoryId),
            notes: Value(note),
          ),
        );
        return true;
      }

      void recordTransfer({required double amount, required DateTime date}) {
        final funded = activeAccountIds
            .where((id) => (balances[id] ?? 0) >= amount + 500)
            .toList();
        if (funded.isEmpty || activeAccountIds.length < 2) return;
        final fromId = funded[rng.nextInt(funded.length)];
        final others = activeAccountIds.where((id) => id != fromId).toList();
        final toId = others[rng.nextInt(others.length)];

        balances[fromId] = roundCents((balances[fromId] ?? 0) - amount);
        balances[toId] = roundCents((balances[toId] ?? 0) + amount);
        txCompanions.add(
          TransactionsCompanion.insert(
            amount: amount,
            date: date,
            transactionType: TransactionType.transfer.index,
            fromAccountId: fromId,
            toAccountId: Value(toId),
            notes: const Value('Account transfer'),
          ),
        );
      }

      // 3a. Regular bi-weekly paydays & monthly rent/utilities over historyDays
      //     (generated chronologically so balances stay healthy & realistic)
      for (int daysAgo = historyDays; daysAgo >= 0; daysAgo--) {
        final day = DateTime(now.year, now.month, now.day - daysAgo);
        if (salaryCategoryId != null && (day.day == 15 || day.day == 28)) {
          final payTime = DateTime(day.year, day.month, day.day, 9, 30);
          if (!payTime.isAfter(now)) {
            recordIncome(
              amount: randomBetween(28000, 34000),
              date: payTime,
              accountId: salaryAccountId,
              categoryId: salaryCategoryId,
              note: 'Bi-weekly payroll',
            );
          }
        }
        if (rentCategoryId != null && day.day == 1) {
          final rentTime = DateTime(day.year, day.month, day.day, 10, 0);
          if (!rentTime.isAfter(now)) {
            recordExpense(
              amount: 16500.0,
              date: rentTime,
              categoryId: rentCategoryId,
              note: 'Monthly apartment rent',
              preferredAccountId: salaryAccountId,
            );
          }
        }
        if (utilitiesCategoryId != null && day.day == 5) {
          final utilTime = DateTime(day.year, day.month, day.day, 14, 15);
          if (!utilTime.isAfter(now)) {
            recordExpense(
              amount: randomBetween(2400, 4100),
              date: utilTime,
              categoryId: utilitiesCategoryId,
              note: 'Electric & fiber bills',
              preferredAccountId: accountIds[1], // GCash
            );
          }
        }
      }

      // 3b. Ensure guaranteed activity today and in the last 14 days so
      //     Today / Last 7 Days / prior-period trends always look rich.
      final everydayExpenseIds = expenseCategoryIds
          .where((id) => id != rentCategoryId)
          .toList();
      for (int daysAgo = 13; daysAgo >= 0; daysAgo--) {
        final entriesToday = daysAgo == 0 ? 5 : 2 + rng.nextInt(3);
        for (int j = 0; j < entriesToday; j++) {
          final catId =
              everydayExpenseIds[rng.nextInt(everydayExpenseIds.length)];
          final spec = expenseSpecsById[catId]!;
          final hour = daysAgo == 0
              ? rng.nextInt(max(1, now.hour + 1))
              : 7 + rng.nextInt(15);
          final minute = rng.nextInt(60);
          final dt = DateTime(
            now.year,
            now.month,
            now.day - daysAgo,
            hour,
            minute,
          );
          recordExpense(
            amount: randomBetween(spec.minAmount, spec.maxAmount),
            date: dt.isAfter(now) ? now : dt,
            categoryId: catId,
            note: spec.sampleNotes[rng.nextInt(spec.sampleNotes.length)],
          );
        }
      }

      // 3c. Fill up to [transactionCount] total transactions spread across
      //     [historyDays] with realistic daily expenses, side income, & transfers
      final remaining = max(0, transactionCount - txCompanions.length);
      for (int i = 0; i < remaining; i++) {
        final daysAgo = rng.nextInt(historyDays + 1);
        final hour = daysAgo == 0
            ? rng.nextInt(max(1, now.hour + 1))
            : 6 + rng.nextInt(17);
        final minute = rng.nextInt(60);
        final dt = DateTime(
          now.year,
          now.month,
          now.day - daysAgo,
          hour,
          minute,
        );
        final txDate = dt.isAfter(now) ? now : dt;

        final roll = rng.nextDouble();
        if (roll < 0.08) {
          // Side income (Freelance / Investments / Reimbursements)
          final nonSalaryIncome = incomeCategoryIds
              .where((id) => id != salaryCategoryId)
              .toList();
          final catId = nonSalaryIncome[rng.nextInt(nonSalaryIncome.length)];
          final spec = incomeSpecsById[catId]!;
          final accId = activeAccountIds[rng.nextInt(activeAccountIds.length)];
          recordIncome(
            amount: randomBetween(spec.minAmount, spec.maxAmount),
            date: txDate,
            accountId: accId,
            categoryId: catId,
            note: spec.sampleNotes[rng.nextInt(spec.sampleNotes.length)],
          );
        } else if (roll < 0.17) {
          // Transfer between accounts
          recordTransfer(amount: randomBetween(500, 6000), date: txDate);
        } else {
          // Regular expense
          final catId =
              everydayExpenseIds[rng.nextInt(everydayExpenseIds.length)];
          final spec = expenseSpecsById[catId]!;
          recordExpense(
            amount: randomBetween(spec.minAmount, spec.maxAmount),
            date: txDate,
            categoryId: catId,
            note: spec.sampleNotes[rng.nextInt(spec.sampleNotes.length)],
          );
        }
      }

      // One small expense on Petty Reserve so it has history while staying low
      recordExpense(
        amount: 350.0,
        date: now.subtract(const Duration(days: 2)),
        categoryId: everydayExpenseIds.first,
        note: 'Emergency cab fare',
        preferredAccountId: pettyReserveId,
      );

      // Batch-insert all generated transactions
      await db.batch((batch) {
        batch.insertAll(db.transactions, txCompanions);
      });

      // Persist final synchronized account balances
      for (final entry in balances.entries) {
        await (db.update(db.accounts)..where((a) => a.id.equals(entry.key)))
            .write(AccountsCompanion(currentBalance: Value(entry.value)));
      }

      // 4. Batch-insert fake loans (incoming & outgoing, active, paid, overdue)
      final loanCompanions = <LoansCompanion>[
        LoansCompanion.insert(
          creditorName: 'BPI Personal Loan',
          amount: 50000,
          remainingAmount: 22500,
          dueDate: now.add(const Duration(days: 12)),
          accountId: accountIds[3],
          isPaid: const Value(false),
          isOutgoing: const Value(false),
          notes: const Value('Monthly installment #7 of 12'),
        ),
        LoansCompanion.insert(
          creditorName: 'Laptop 0% Installment',
          amount: 42000,
          remainingAmount: 14000,
          dueDate: now.add(const Duration(days: 5)),
          accountId: accountIds[4],
          isPaid: const Value(false),
          isOutgoing: const Value(false),
          notes: const Value('4 months remaining'),
        ),
        LoansCompanion.insert(
          creditorName: 'Marco (Concert Tickets)',
          amount: 4500,
          remainingAmount: 4500,
          dueDate: now.subtract(const Duration(days: 3)),
          accountId: accountIds[1],
          isPaid: const Value(false),
          isOutgoing: const Value(false),
          notes: const Value('Overdue - pay via GCash'),
        ),
        LoansCompanion.insert(
          creditorName: 'Dental Braces Plan',
          amount: 30000,
          remainingAmount: 9000,
          dueDate: now.add(const Duration(days: 20)),
          accountId: accountIds[2],
          isPaid: const Value(false),
          isOutgoing: const Value(false),
          notes: const Value('Quarterly adjustment'),
        ),
        LoansCompanion.insert(
          creditorName: 'Furniture Split',
          amount: 12000,
          remainingAmount: 0,
          dueDate: now.subtract(const Duration(days: 25)),
          accountId: accountIds[3],
          isPaid: const Value(true),
          isOutgoing: const Value(false),
          notes: const Value('Settled in full'),
        ),
        LoansCompanion.insert(
          creditorName: 'Bike Gear Loan',
          amount: 8500,
          remainingAmount: 0,
          dueDate: now.subtract(const Duration(days: 60)),
          accountId: accountIds[0],
          isPaid: const Value(true),
          isOutgoing: const Value(false),
        ),
        LoansCompanion.insert(
          creditorName: 'Kenji (Airbnb Split)',
          amount: 6200,
          remainingAmount: 3100,
          dueDate: now.add(const Duration(days: 8)),
          accountId: accountIds[1],
          isPaid: const Value(false),
          isOutgoing: const Value(true),
          notes: const Value('Half already sent'),
        ),
        LoansCompanion.insert(
          creditorName: 'Hannah (Flight Booking)',
          amount: 9800,
          remainingAmount: 9800,
          dueDate: now.subtract(const Duration(days: 1)),
          accountId: accountIds[2],
          isPaid: const Value(false),
          isOutgoing: const Value(true),
          notes: const Value('Promised on payday'),
        ),
        LoansCompanion.insert(
          creditorName: 'Liam (Camera Lens)',
          amount: 15000,
          remainingAmount: 5000,
          dueDate: now.add(const Duration(days: 18)),
          accountId: accountIds[5],
          isPaid: const Value(false),
          isOutgoing: const Value(true),
        ),
        LoansCompanion.insert(
          creditorName: 'Sofia (Group Gift)',
          amount: 1800,
          remainingAmount: 0,
          dueDate: now.subtract(const Duration(days: 14)),
          accountId: accountIds[1],
          isPaid: const Value(true),
          isOutgoing: const Value(true),
          notes: const Value('Paid via Maya'),
        ),
        LoansCompanion.insert(
          creditorName: 'Devon (Gym Buddy Pass)',
          amount: 2400,
          remainingAmount: 1200,
          dueDate: now.add(const Duration(days: 27)),
          accountId: accountIds[0],
          isPaid: const Value(false),
          isOutgoing: const Value(true),
        ),
        LoansCompanion.insert(
          creditorName: 'Aunt Clara (Home Repair)',
          amount: 20000,
          remainingAmount: 0,
          dueDate: now.subtract(const Duration(days: 90)),
          accountId: accountIds[3],
          isPaid: const Value(true),
          isOutgoing: const Value(true),
        ),
      ];

      await db.batch((batch) {
        batch.insertAll(db.loans, loanCompanions);
      });

      // 5. Batch-insert fake subscriptions & bills (diverse cycles & due dates)
      final subCompanions = <SubscriptionsCompanion>[
        SubscriptionsCompanion.insert(
          name: 'Fiber Internet 300Mbps',
          cost: 1899,
          billingCycle: 'Every 1 Month',
          nextBillingDate: DateTime(now.year, now.month, now.day),
          accountId: accountIds[1],
          isActive: const Value(true),
          isRecurringPayment: const Value(true),
          notes: const Value('Auto-debit via GCash'),
        ),
        SubscriptionsCompanion.insert(
          name: 'Spotify Duo',
          cost: 219,
          billingCycle: 'Every 1 Month',
          nextBillingDate: now.add(const Duration(days: 2)),
          accountId: accountIds[2],
          isActive: const Value(true),
          isRecurringPayment: const Value(true),
          notes: const Value('Shared music plan'),
        ),
        SubscriptionsCompanion.insert(
          name: 'Netflix Standard',
          cost: 449,
          billingCycle: 'Every 1 Month',
          nextBillingDate: now.add(const Duration(days: 3)),
          accountId: accountIds[2],
          isActive: const Value(true),
          isRecurringPayment: const Value(true),
        ),
        SubscriptionsCompanion.insert(
          name: 'Electricity Bill (Meralco)',
          cost: 3450,
          billingCycle: 'Every 1 Month',
          nextBillingDate: now.subtract(const Duration(days: 1)),
          accountId: accountIds[3],
          isActive: const Value(true),
          isRecurringPayment: const Value(true),
          notes: const Value('Check meter reading'),
        ),
        SubscriptionsCompanion.insert(
          name: 'iCloud+ 200GB',
          cost: 179,
          billingCycle: 'Every 1 Month',
          nextBillingDate: now.add(const Duration(days: 9)),
          accountId: accountIds[1],
          isActive: const Value(true),
          isRecurringPayment: const Value(true),
        ),
        SubscriptionsCompanion.insert(
          name: 'YouTube Premium',
          cost: 239,
          billingCycle: 'Every 1 Month',
          nextBillingDate: now.add(const Duration(days: 14)),
          accountId: accountIds[2],
          isActive: const Value(true),
          isRecurringPayment: const Value(true),
        ),
        SubscriptionsCompanion.insert(
          name: 'Gym Membership',
          cost: 2200,
          billingCycle: 'Every 1 Month',
          nextBillingDate: now.add(const Duration(days: 19)),
          accountId: accountIds[4],
          isActive: const Value(true),
          isRecurringPayment: const Value(true),
        ),
        SubscriptionsCompanion.insert(
          name: 'Drinking Water Delivery',
          cost: 240,
          billingCycle: 'Every 2 Weeks',
          nextBillingDate: now.add(const Duration(days: 6)),
          accountId: accountIds[0],
          isActive: const Value(true),
          isRecurringPayment: const Value(true),
          notes: const Value('4 gallons bi-weekly'),
        ),
        SubscriptionsCompanion.insert(
          name: 'Laundry Pickup',
          cost: 350,
          billingCycle: 'Every 1 Week',
          nextBillingDate: now.add(const Duration(days: 4)),
          accountId: accountIds[0],
          isActive: const Value(true),
          isRecurringPayment: const Value(false),
        ),
        SubscriptionsCompanion.insert(
          name: 'Coffee Bean Subscription',
          cost: 680,
          billingCycle: 'Every 3 Weeks',
          nextBillingDate: now.add(const Duration(days: 11)),
          accountId: accountIds[5],
          isActive: const Value(true),
          isRecurringPayment: const Value(true),
        ),
        SubscriptionsCompanion.insert(
          name: 'Domain & Cloud Hosting',
          cost: 2800,
          billingCycle: 'Every 1 Year',
          nextBillingDate: now.add(const Duration(days: 75)),
          accountId: accountIds[3],
          isActive: const Value(true),
          isRecurringPayment: const Value(true),
          notes: const Value('Annual renewal'),
        ),
        SubscriptionsCompanion.insert(
          name: 'GitHub Copilot',
          cost: 580,
          billingCycle: 'Every 1 Month',
          nextBillingDate: now.add(const Duration(days: 22)),
          accountId: accountIds[2],
          isActive: const Value(true),
          isRecurringPayment: const Value(true),
        ),
        SubscriptionsCompanion.insert(
          name: 'Pet Food Auto-Order',
          cost: 1350,
          billingCycle: 'Every 2 Months',
          nextBillingDate: now.add(const Duration(days: 34)),
          accountId: accountIds[1],
          isActive: const Value(true),
          isRecurringPayment: const Value(true),
        ),
        SubscriptionsCompanion.insert(
          name: 'Car Insurance',
          cost: 14500,
          billingCycle: 'Every 1 Year',
          nextBillingDate: now.add(const Duration(days: 140)),
          accountId: accountIds[3],
          isActive: const Value(true),
          isRecurringPayment: const Value(false),
        ),
        SubscriptionsCompanion.insert(
          name: 'Water Bill (Maynilad)',
          cost: 520,
          billingCycle: 'Every 1 Month',
          nextBillingDate: now.subtract(const Duration(days: 5)),
          accountId: accountIds[1],
          isActive: const Value(false),
          isRecurringPayment: const Value(true),
          notes: const Value('Paid this cycle'),
        ),
      ];

      await db.batch((batch) {
        batch.insertAll(db.subscriptions, subCompanions);
      });
    });

    await ledgerProvider.refreshData();
  }

  static Future<void> _seedTempGroupPools({
    required TempGroupPoolProvider tempGroupPoolProvider,
    required bool forceClear,
  }) async {
    if (forceClear) {
      await tempGroupPoolProvider.clearAllData();
    }

    // Pool 1: Unique shares with mixed categories, notes, owedTo, and change
    await tempGroupPoolProvider.createPool(
      name: 'Friday Ramen Night',
      currency: '₱',
      isEqualShare: false,
    );
    await tempGroupPoolProvider.addCategory('Card');
    await tempGroupPoolProvider.addParticipant(
      name: 'Alex',
      amountPaid: 1000,
      amountToPay: 540,
      category: TempGroupPool.defaultCashCategory,
      notes: 'Tonkotsu ramen + gyoza',
    );
    await tempGroupPoolProvider.addParticipant(
      name: 'Sam',
      amountPaid: 500,
      amountToPay: 485,
      category: TempGroupPool.defaultECashCategory,
      notes: 'Sent via GCash',
    );
    await tempGroupPoolProvider.addParticipant(
      name: 'Jamie',
      amountPaid: 300,
      amountToPay: 460,
      category: TempGroupPool.defaultCashCategory,
      owedTo: 'Alex',
      notes: 'Short 160, paying tomorrow',
    );
    await tempGroupPoolProvider.addParticipant(
      name: 'Mina',
      amountPaid: 600,
      amountToPay: 420,
      category: 'Card',
      notes: 'Shoyu ramen + iced tea',
    );
    await tempGroupPoolProvider.addParticipant(
      name: 'Kenji',
      amountPaid: 500,
      amountToPay: 500,
      category: TempGroupPool.defaultECashCategory,
      notes: 'Exact amount',
    );
    await tempGroupPoolProvider.addParticipant(
      name: 'Chloe',
      amountPaid: 1000,
      amountToPay: 635,
      category: TempGroupPool.defaultCashCategory,
      notes: 'Spicy miso + karaage',
    );
    // Mark Mina's change as resolved so Change Back tab shows mixed states
    final mina = tempGroupPoolProvider.activePool!.participants.firstWhere(
      (p) => p.name == 'Mina',
    );
    await tempGroupPoolProvider.setParticipantChangeResolved(mina.id, true);

    // Pool 2: Equal share weekend trip
    await tempGroupPoolProvider.createPool(
      name: 'Tagaytay Weekend Trip',
      currency: '₱',
      isEqualShare: true,
      equalShareAmount: 1850,
    );
    await tempGroupPoolProvider.addCategory('Bank Transfer');
    final tripMembers = [
      ('Yuki', 2000.0, TempGroupPool.defaultECashCategory, null, 'Driver'),
      ('Liam', 2000.0, 'Bank Transfer', null, 'Villa booking'),
      ('Sofia', 1850.0, TempGroupPool.defaultECashCategory, null, 'Exact'),
      ('Marco', 1500.0, TempGroupPool.defaultCashCategory, 'Liam', 'Bal 350'),
      ('Hannah', 2500.0, TempGroupPool.defaultCashCategory, null, 'Snacks'),
      ('Devon', 1850.0, 'Bank Transfer', null, null),
      ('Noah', 1000.0, TempGroupPool.defaultECashCategory, 'Yuki', 'Bal 850'),
      ('Aria', 2000.0, TempGroupPool.defaultCashCategory, null, 'Gas share'),
    ];
    for (final (name, paid, cat, owedTo, notes) in tripMembers) {
      await tempGroupPoolProvider.addParticipant(
        name: name,
        amountPaid: paid,
        amountToPay: 1850,
        category: cat,
        owedTo: owedTo,
        notes: notes,
      );
    }

    // Pool 3: Office Coffee Run
    await tempGroupPoolProvider.createPool(
      name: 'Office Coffee Run',
      currency: '₱',
      isEqualShare: false,
    );
    final coffeeOrders = [
      ('Rin', 200.0, 175.0, TempGroupPool.defaultCashCategory, 'Iced latte'),
      ('Kai', 500.0, 195.0, TempGroupPool.defaultCashCategory, 'Caramel macch'),
      ('Bea', 165.0, 165.0, TempGroupPool.defaultECashCategory, 'Americano'),
      (
        'Toby',
        100.0,
        210.0,
        TempGroupPool.defaultCashCategory,
        'Matcha + cake',
      ),
      ('Eli', 300.0, 240.0, TempGroupPool.defaultECashCategory, 'Cold brew'),
      ('Zoe', 200.0, 185.0, TempGroupPool.defaultCashCategory, 'Mocha'),
    ];
    for (final (name, paid, toPay, cat, note) in coffeeOrders) {
      await tempGroupPoolProvider.addParticipant(
        name: name,
        amountPaid: paid,
        amountToPay: toPay,
        category: cat,
        notes: note,
      );
    }

    // Select Friday Ramen Night as the default active pool
    final ramenPool = tempGroupPoolProvider.pools.firstWhere(
      (p) => p.name == 'Friday Ramen Night',
    );
    await tempGroupPoolProvider.selectPool(ramenPool.id);
  }
}
