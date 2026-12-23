import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tasker/database/budget_database.dart';
import 'package:tasker/providers/ledger_provider.dart';
import 'package:tasker/providers/notification_provider.dart';
import 'package:tasker/providers/temp_group_pool_provider.dart';
import 'package:tasker/utils/debug_data_seeder.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('DebugDataSeeder', () {
    late BudgetDatabase db;
    late LedgerProvider ledger;
    late TempGroupPoolProvider tempPools;
    late NotificationProvider notifications;

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      db = BudgetDatabase(NativeDatabase.memory());
      ledger = LedgerProvider(db);
      tempPools = TempGroupPoolProvider();
      notifications = NotificationProvider();

      await Future.wait([
        ledger.preload(),
        tempPools.preload(),
        notifications.preload(),
      ]);
    });

    tearDown(() async {
      ledger.dispose();
      tempPools.dispose();
      notifications.dispose();
      await db.close();
    });

    test(
      'seeds rich dataset with exact balance integrity across accounts, categories, transactions, loans, subscriptions, and temp pools',
      () async {
        final anchor = DateTime(2026, 12, 23, 14, 30);
        final didSeed = await DebugDataSeeder.seedIfEmpty(
          db: db,
          ledgerProvider: ledger,
          tempGroupPoolProvider: tempPools,
          now: anchor,
        );

        expect(didSeed, isTrue);
        expect(ledger.accounts.length, 8);
        expect(ledger.categories.length, 16);
        expect(ledger.allTransactions.length, greaterThanOrEqualTo(900));
        expect(ledger.loans.length, 12);
        expect(ledger.subscriptions.length, 15);
        expect(tempPools.pools.length, 3);
        expect(tempPools.activePool?.name, 'Friday Ramen Night');

        // Verify every account has non-negative balance and matches exact ledger math
        final expectedBalances = {
          for (final acc in ledger.accounts) acc.id: acc.initialBalance,
        };
        for (final tx in ledger.allTransactions) {
          final type = TransactionType.values[tx.transactionType];
          if (type == TransactionType.income) {
            expectedBalances[tx.fromAccountId] =
                (expectedBalances[tx.fromAccountId] ?? 0) + tx.amount;
          } else if (type == TransactionType.expense) {
            expectedBalances[tx.fromAccountId] =
                (expectedBalances[tx.fromAccountId] ?? 0) - tx.amount;
          } else if (type == TransactionType.transfer) {
            expectedBalances[tx.fromAccountId] =
                (expectedBalances[tx.fromAccountId] ?? 0) - tx.amount;
            expectedBalances[tx.toAccountId!] =
                (expectedBalances[tx.toAccountId!] ?? 0) + tx.amount;
          }
        }

        for (final acc in ledger.accounts) {
          expect(acc.currentBalance, greaterThanOrEqualTo(0));
          expect(
            acc.currentBalance,
            closeTo(expectedBalances[acc.id]!, 0.05),
            reason: 'Balance mismatch for ${acc.name}',
          );
        }

        // Verify all three transaction types and multi-month history exist
        expect(
          ledger.allTransactions.any(
            (t) => t.transactionType == TransactionType.income.index,
          ),
          isTrue,
        );
        expect(
          ledger.allTransactions.any(
            (t) => t.transactionType == TransactionType.expense.index,
          ),
          isTrue,
        );
        expect(
          ledger.allTransactions.any(
            (t) => t.transactionType == TransactionType.transfer.index,
          ),
          isTrue,
        );
        final oldest = ledger.allTransactions.last.date;
        expect(anchor.difference(oldest).inDays, greaterThan(300));

        // Verify ledger warnings fire for seeded low-balance, overdue loans, and due subscriptions
        notifications.checkLedgerWarnings(ledger);
        expect(
          notifications.notifications.any(
            (n) => n.title == 'Low Balance Warning',
          ),
          isTrue,
        );
        expect(
          notifications.notifications.any(
            (n) => n.title == 'Overdue Loan Warning',
          ),
          isTrue,
        );
        expect(
          notifications.notifications.any(
            (n) => n.title == 'You have a subscription/bill due',
          ),
          isTrue,
        );
      },
    );

    test(
      'seedIfEmpty is idempotent and does not duplicate on subsequent launches',
      () async {
        final first = await DebugDataSeeder.seedIfEmpty(
          db: db,
          ledgerProvider: ledger,
          tempGroupPoolProvider: tempPools,
        );
        final initialTxCount = ledger.allTransactions.length;
        final initialPoolCount = tempPools.pools.length;

        final second = await DebugDataSeeder.seedIfEmpty(
          db: db,
          ledgerProvider: ledger,
          tempGroupPoolProvider: tempPools,
        );

        expect(first, isTrue);
        expect(second, isFalse);
        expect(ledger.allTransactions.length, initialTxCount);
        expect(tempPools.pools.length, initialPoolCount);
      },
    );

    test('force: true wipes and re-seeds cleanly', () async {
      await DebugDataSeeder.seedIfEmpty(
        db: db,
        ledgerProvider: ledger,
        tempGroupPoolProvider: tempPools,
        transactionCount: 200,
      );
      final forced = await DebugDataSeeder.seedIfEmpty(
        db: db,
        ledgerProvider: ledger,
        tempGroupPoolProvider: tempPools,
        force: true,
        transactionCount: 150,
      );

      expect(forced, isTrue);
      expect(ledger.accounts.length, 8);
      expect(ledger.loans.length, 12);
      expect(ledger.subscriptions.length, 15);
      expect(tempPools.pools.length, 3);
    });
  });
}
