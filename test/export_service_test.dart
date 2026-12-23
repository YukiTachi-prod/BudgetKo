import 'package:csv/csv.dart';
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tasker/database/budget_database.dart';
import 'package:tasker/providers/ledger_provider.dart';
import 'package:tasker/providers/settings_provider.dart';
import 'package:tasker/screens/settings_screen.dart';
import 'package:tasker/services/export_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late BudgetDatabase db;
  late LedgerProvider ledger;
  late SettingsProvider settings;

  late int cashAccountId;
  late int bankAccountId;
  late int foodCategoryId;
  late int allowanceCategoryId;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    db = BudgetDatabase(NativeDatabase.memory());
    ledger = LedgerProvider(db);
    settings = SettingsProvider();
    await Future.wait([ledger.preload(), settings.preload()]);

    await ledger.addAccount('Cash', 1000.0);
    await ledger.addAccount('Bank', 2000.0);
    cashAccountId = ledger.accounts.firstWhere((a) => a.name == 'Cash').id;
    bankAccountId = ledger.accounts.firstWhere((a) => a.name == 'Bank').id;

    await ledger.addCategory('Allowance', false, null);
    foodCategoryId = ledger.categories.firstWhere((c) => c.name == 'Food').id;
    allowanceCategoryId = ledger.categories
        .firstWhere((c) => c.name == 'Allowance')
        .id;

    // 1. Food expense
    await ledger.addTransaction(
      amount: 120.0,
      date: DateTime(2026, 12, 1, 12, 0),
      type: TransactionType.expense,
      fromAccountId: cashAccountId,
      categoryId: foodCategoryId,
      notes: 'Lunch',
    );
    // 2. Allowance income
    await ledger.addTransaction(
      amount: 500.0,
      date: DateTime(2026, 12, 2, 9, 0),
      type: TransactionType.income,
      fromAccountId: bankAccountId,
      categoryId: allowanceCategoryId,
      notes: 'Weekly allowance',
    );
    // 3. Another Allowance income
    await ledger.addTransaction(
      amount: 750.0,
      date: DateTime(2026, 12, 9, 9, 0),
      type: TransactionType.income,
      fromAccountId: bankAccountId,
      categoryId: allowanceCategoryId,
      notes: 'Bonus allowance',
    );
    // 4. Transfer (no category)
    await ledger.addTransaction(
      amount: 300.0,
      date: DateTime(2026, 12, 10, 15, 0),
      type: TransactionType.transfer,
      fromAccountId: bankAccountId,
      toAccountId: cashAccountId,
      notes: 'ATM withdrawal',
    );
  });

  tearDown(() async {
    ledger.dispose();
    settings.dispose();
    await db.close();
  });

  group('DataExportService unit tests', () {
    test(
      'default export includes all columns, all transactions, and resolves names',
      () async {
        final service = DataExportService(db);
        final result = await service.buildLedgerCsv();

        expect(result.exportedTransactionCount, 4);
        expect(result.totalTransactionCount, 4);

        final parsed = csv.decode(result.csvData);
        expect(parsed, hasLength(5));
        expect(parsed.first, [
          'ID',
          'Amount',
          'Date',
          'Type',
          'Notes',
          'From Account',
          'To Account',
          'Category',
        ]);

        // Food row
        expect(parsed[1][1], '120.0');
        expect(parsed[1][3], 'expense');
        expect(parsed[1][4], 'Lunch');
        expect(parsed[1][5], 'Cash');
        expect(parsed[1][6], '');
        expect(parsed[1][7], 'Food');

        // Transfer row resolves both From Account and To Account
        expect(parsed[4][3], 'transfer');
        expect(parsed[4][5], 'Bank');
        expect(parsed[4][6], 'Cash');
        expect(parsed[4][7], '');
      },
    );

    test('exports only selected columns in order', () async {
      final service = DataExportService(db);
      final result = await service.buildLedgerCsv(
        options: const CsvExportOptions(
          columns: [
            CsvExportColumn.date,
            CsvExportColumn.amount,
            CsvExportColumn.notes,
          ],
        ),
      );

      final parsed = csv.decode(result.csvData);
      expect(parsed, hasLength(5));
      expect(parsed.first, ['Date', 'Amount', 'Notes']);
      expect(parsed[1], [
        DateTime(2026, 12, 1, 12, 0).toIso8601String(),
        '120.0',
        'Lunch',
      ]);
    });

    test(
      'filters transactions to specific categories (e.g. Allowance only)',
      () async {
        final service = DataExportService(db);
        final result = await service.buildLedgerCsv(
          options: CsvExportOptions(
            columns: const [
              CsvExportColumn.amount,
              CsvExportColumn.category,
              CsvExportColumn.notes,
            ],
            categoryIds: {allowanceCategoryId},
          ),
        );

        expect(result.exportedTransactionCount, 2);
        expect(result.totalTransactionCount, 4);

        final parsed = csv.decode(result.csvData);
        expect(parsed, hasLength(3));
        expect(parsed.first, ['Amount', 'Category', 'Notes']);
        expect(parsed[1], ['500.0', 'Allowance', 'Weekly allowance']);
        expect(parsed[2], ['750.0', 'Allowance', 'Bonus allowance']);
      },
    );

    test(
      'can include uncategorized/transfer rows alongside specific categories',
      () async {
        final service = DataExportService(db);
        final result = await service.buildLedgerCsv(
          options: CsvExportOptions(
            columns: const [CsvExportColumn.type, CsvExportColumn.notes],
            categoryIds: {foodCategoryId},
            includeUncategorized: true,
          ),
        );

        expect(result.exportedTransactionCount, 2);
        final parsed = csv.decode(result.csvData);
        expect(parsed, hasLength(3));
        expect(parsed[1], ['expense', 'Lunch']);
        expect(parsed[2], ['transfer', 'ATM withdrawal']);
      },
    );

    test('throws ArgumentError when no columns are selected', () async {
      final service = DataExportService(db);
      expect(
        () => service.buildLedgerCsv(
          options: const CsvExportOptions(columns: []),
        ),
        throwsArgumentError,
      );
    });
  });

  group('SettingsScreen CSV export dialog widget tests', () {
    testWidgets(
      'lets user select specific columns and Allowance category before exporting',
      (tester) async {
        String? capturedCsv;
        final exportService = DataExportService(
          db,
          onShare: (_, csvData) async {
            capturedCsv = csvData;
          },
        );

        await tester.pumpWidget(
          MultiProvider(
            providers: [
              ChangeNotifierProvider<SettingsProvider>.value(value: settings),
              Provider<BudgetDatabase>.value(value: db),
              ChangeNotifierProvider<LedgerProvider>.value(value: ledger),
            ],
            child: MaterialApp(
              home: SettingsScreen(exportService: exportService),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Scroll to and tap Export to CSV
        final exportTile = find.text('Export to CSV');
        await tester.ensureVisible(exportTile);
        await tester.pumpAndSettle();
        await tester.tap(exportTile);
        await tester.pumpAndSettle();

        // Dialog shows default summary: all 4 transactions and all 8 columns
        expect(
          find.text('4 of 4 transactions • 8 of 8 columns'),
          findsOneWidget,
        );

        // Clear all columns -> confirm button becomes disabled
        await tester.tap(find.byKey(const Key('csv_toggle_all_columns')));
        await tester.pumpAndSettle();
        expect(
          find.text('Select at least one column to export.'),
          findsOneWidget,
        );
        FilledButton confirmBtn = tester.widget(
          find.byKey(const Key('csv_export_confirm')),
        );
        expect(confirmBtn.onPressed, isNull);

        // Pick only Amount, Notes, Category
        await tester.tap(find.byKey(const Key('csv_column_amount')));
        await tester.tap(find.byKey(const Key('csv_column_notes')));
        await tester.tap(find.byKey(const Key('csv_column_category')));
        await tester.pumpAndSettle();

        // Switch to Specific Categories -> disabled until at least one chosen
        await tester.tap(find.byKey(const Key('csv_categories_specific')));
        await tester.pumpAndSettle();
        expect(
          find.text('Select at least one category to export.'),
          findsOneWidget,
        );
        confirmBtn = tester.widget(find.byKey(const Key('csv_export_confirm')));
        expect(confirmBtn.onPressed, isNull);

        // Select only Allowance
        final allowanceChip = find.byKey(
          Key('csv_category_$allowanceCategoryId'),
        );
        await tester.ensureVisible(allowanceChip);
        await tester.pumpAndSettle();
        await tester.tap(allowanceChip);
        await tester.pumpAndSettle();

        expect(
          find.text('2 of 4 transactions • 3 of 8 columns'),
          findsOneWidget,
        );

        // Tap Export CSV
        await tester.tap(find.byKey(const Key('csv_export_confirm')));
        await tester.pumpAndSettle();

        expect(capturedCsv, isNotNull);
        final parsed = csv.decode(capturedCsv!);
        expect(parsed, hasLength(3));
        expect(parsed.first, ['Amount', 'Notes', 'Category']);
        expect(parsed[1], ['500.0', 'Weekly allowance', 'Allowance']);
        expect(parsed[2], ['750.0', 'Bonus allowance', 'Allowance']);
      },
    );
  });
}
