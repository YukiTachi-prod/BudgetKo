import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tasker/database/budget_database.dart';
import 'package:tasker/models/analytics_date_filter.dart';
import 'package:tasker/providers/group_wallet_provider.dart';
import 'package:tasker/providers/ledger_provider.dart';
import 'package:tasker/providers/notification_provider.dart';
import 'package:tasker/providers/settings_provider.dart';
import 'package:tasker/providers/temp_group_pool_provider.dart';
import 'package:tasker/screens/expenses_tab.dart';
import 'package:tasker/screens/temp_group_pool_screen.dart';
import 'package:tasker/utils/math_util.dart';
import 'package:tasker/utils/uuid_util.dart';
import 'package:tasker/widgets/budget_analytics.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Utility unit tests', () {
    test(
      'parseAmount handles plain numbers, expressions, and invalid input',
      () {
        expect(parseAmount(''), 0.0);
        expect(parseAmount('   '), 0.0);
        expect(parseAmount('42'), 42.0);
        expect(parseAmount(' 123.45 '), 123.45);
        expect(parseAmount('100 + 50 - 25'), 125.0);
        expect(parseAmount('1200 / 4'), 300.0);
        expect(parseAmount('2.5 * 4'), 10.0);
        expect(parseAmount('not-a-number'), 0.0);
      },
    );

    test('generateUuidV4 returns valid unique RFC 4122 v4 UUIDs', () {
      final uuidPattern = RegExp(
        r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
      );
      final seen = <String>{};
      for (var i = 0; i < 20; i++) {
        final id = generateUuidV4();
        expect(uuidPattern.hasMatch(id), isTrue, reason: 'Invalid UUID: $id');
        expect(seen.add(id), isTrue);
      }
    });
  });

  group('LedgerProvider optimization & regression tests', () {
    late BudgetDatabase db;
    late LedgerProvider ledger;

    setUp(() async {
      db = BudgetDatabase(NativeDatabase.memory());
      ledger = LedgerProvider(db);
      await ledger.preload();
      await ledger.addAccount('Wallet', 1000.0, minBalance: 200.0);
      await ledger.addAccount('Savings', 500.0);
    });

    tearDown(() async {
      ledger.dispose();
      await db.close();
    });

    test('maintains cached totals and O(1) account/category lookups', () async {
      final wallet = ledger.accounts.first;
      final savings = ledger.accounts.last;
      final food = ledger.categories.firstWhere((c) => c.isExpense);
      final salary = ledger.categories.firstWhere((c) => !c.isExpense);

      expect(ledger.accountById(wallet.id)?.name, 'Wallet');
      expect(ledger.accountById(99999), isNull);
      expect(ledger.accountById(null), isNull);
      expect(ledger.categoryById(food.id)?.name, food.name);
      expect(ledger.categoryById(null), isNull);
      expect(ledger.totalBalance, 1500.0);
      expect(ledger.totalIncome, 0.0);
      expect(ledger.totalExpenses, 0.0);

      await ledger.addTransaction(
        amount: 250.0,
        date: DateTime.now(),
        type: TransactionType.income,
        fromAccountId: wallet.id,
        categoryId: salary.id,
      );
      await ledger.addTransaction(
        amount: 100.0,
        date: DateTime.now(),
        type: TransactionType.expense,
        fromAccountId: wallet.id,
        categoryId: food.id,
      );
      await ledger.addTransaction(
        amount: 50.0,
        date: DateTime.now(),
        type: TransactionType.transfer,
        fromAccountId: wallet.id,
        toAccountId: savings.id,
      );

      expect(ledger.totalBalance, 1650.0);
      expect(ledger.totalIncome, 250.0);
      expect(ledger.totalExpenses, 100.0);
    });

    test(
      'updateLoan adjusts persisted balance when toggling paid status',
      () async {
        final walletId = ledger.accounts.first.id;
        await ledger.addLoan(
          creditorName: 'Alice',
          amount: 300.0,
          remainingAmount: 300.0,
          dueDate: DateTime.now().add(const Duration(days: 5)),
          accountId: walletId,
          isOutgoing: false,
        );

        final loan = ledger.loans.single;
        // Mark incoming debt paid -> deducts remainingAmount from account
        await ledger.updateLoan(
          loanId: loan.id,
          creditorName: loan.creditorName,
          amount: loan.amount,
          remainingAmount: loan.remainingAmount,
          dueDate: loan.dueDate,
          isPaid: true,
          accountId: walletId,
          isOutgoing: false,
        );
        expect(ledger.accountById(walletId)?.currentBalance, 700.0);

        // Revert paid status -> restores remainingAmount
        await ledger.updateLoan(
          loanId: loan.id,
          creditorName: loan.creditorName,
          amount: loan.amount,
          remainingAmount: loan.remainingAmount,
          dueDate: loan.dueDate,
          isPaid: false,
          accountId: walletId,
          isOutgoing: false,
        );
        expect(ledger.accountById(walletId)?.currentBalance, 1000.0);
      },
    );
  });

  group('UI regression tests', () {
    late BudgetDatabase db;
    late LedgerProvider ledger;
    late SettingsProvider settings;
    late NotificationProvider notifications;
    late GroupWalletProvider groupWallet;
    late TempGroupPoolProvider tempPool;

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      db = BudgetDatabase(NativeDatabase.memory());
      ledger = LedgerProvider(db);
      settings = SettingsProvider();
      notifications = NotificationProvider();
      groupWallet = GroupWalletProvider();
      tempPool = TempGroupPoolProvider();

      await Future.wait([
        ledger.preload(),
        settings.preload(),
        notifications.preload(),
        groupWallet.preload(),
        tempPool.preload(),
      ]);
    });

    tearDown(() async {
      ledger.dispose();
      settings.dispose();
      notifications.dispose();
      groupWallet.dispose();
      tempPool.dispose();
      await db.close();
    });

    testWidgets(
      'ExpensesTab shows all matching expenses beyond the 50-item recentTransactions cap',
      (tester) async {
        await ledger.addAccount('Main', 100000.0);
        final accId = ledger.accounts.first.id;
        final catId = ledger.categories.firstWhere((c) => c.isExpense).id;
        final now = DateTime.now();

        for (var i = 0; i < 55; i++) {
          await ledger.addTransaction(
            amount: 10.0,
            date: now.subtract(Duration(hours: i)),
            type: TransactionType.expense,
            fromAccountId: accId,
            categoryId: catId,
          );
        }

        expect(ledger.recentTransactions.length, 50);
        expect(ledger.allTransactions.length, 55);

        await tester.pumpWidget(
          MultiProvider(
            providers: [
              ChangeNotifierProvider<LedgerProvider>.value(value: ledger),
              ChangeNotifierProvider<SettingsProvider>.value(value: settings),
            ],
            child: const MaterialApp(home: Scaffold(body: ExpensesTab())),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('55 expenses • This Week'), findsOneWidget);
        expect(find.textContaining('550.00'), findsOneWidget);
      },
    );

    testWidgets(
      'TempGroupPoolScreen create dialog works when Korean Won (₩) is selected in Settings',
      (tester) async {
        await settings.setCurrency('₩');

        await tester.pumpWidget(
          MultiProvider(
            providers: [
              ChangeNotifierProvider<SettingsProvider>.value(value: settings),
              ChangeNotifierProvider<TempGroupPoolProvider>.value(
                value: tempPool,
              ),
            ],
            child: const MaterialApp(home: TempGroupPoolScreen()),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text('Create Temporary Pool'));
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(find.text('New Temporary Group Pool'), findsOneWidget);
        expect(find.text('₩'), findsOneWidget);
      },
    );

    testWidgets(
      'BudgetAnalytics computes category trend accurately from single-pass snapshot',
      (tester) async {
        final fixedNow = DateTime(2026, 12, 10, 12, 0);
        const category = BudgetCategory(
          id: 1,
          name: 'Food',
          iconCodePoint: 0xe000,
          colorHex: 0xFFFF9800,
          isExpense: true,
          monthlyBudgetLimit: 1000.0,
        );

        final currentTx = LedgerTransaction(
          id: 1,
          amount: 150.0,
          date: DateTime(2026, 12, 8, 12, 0),
          transactionType: TransactionType.expense.index,
          fromAccountId: 1,
          categoryId: 1,
        );
        final priorTx = LedgerTransaction(
          id: 2,
          amount: 100.0,
          date: DateTime(2026, 12, 1, 12, 0),
          transactionType: TransactionType.expense.index,
          fromAccountId: 1,
          categoryId: 1,
        );

        await tester.pumpWidget(
          MaterialApp(
            home: ChangeNotifierProvider<SettingsProvider>.value(
              value: settings,
              child: Scaffold(
                body: SingleChildScrollView(
                  child: BudgetAnalytics(
                    accounts: const [],
                    categories: const [category],
                    categoryExpenses: const {1: 150.0},
                    recentTransactions: [currentTx],
                    allTransactions: [currentTx, priorTx],
                    dateFilter: const AnalyticsDateFilter.last7Days(),
                    now: fixedNow,
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('50% / 7 days'), findsOneWidget);
        expect(find.byIcon(Icons.trending_up), findsOneWidget);
      },
    );

    test(
      'NotificationProvider batches ledger warnings and clears closed low-balance state on recovery',
      () async {
        await ledger.addAccount('Checking', 50.0, minBalance: 100.0);
        int notifyCount = 0;
        notifications.addListener(() => notifyCount++);

        notifications.checkLedgerWarnings(ledger);
        expect(notifications.notifications, hasLength(1));
        expect(notifyCount, 1);

        // Close low-balance warning
        notifications.closeNotification(notifications.notifications.first.id);
        expect(notifications.notifications, isEmpty);

        // Recover balance above minimum -> clears suppression
        final acc = ledger.accounts.single;
        await ledger.updateAccount(acc.id, acc.name, 200.0, minBalance: 100.0);
        notifications.checkLedgerWarnings(ledger);
        expect(
          notifications.closedDueDates.containsKey('min_balance_${acc.id}'),
          isFalse,
        );

        // Drop below minimum again -> warning triggers again
        await ledger.updateAccount(acc.id, acc.name, 50.0, minBalance: 100.0);
        notifications.checkLedgerWarnings(ledger);
        expect(notifications.notifications, hasLength(1));
      },
    );
  });
}
