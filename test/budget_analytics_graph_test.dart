import 'package:drift/native.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:tasker/database/budget_database.dart';
import 'package:tasker/models/analytics_date_filter.dart';
import 'package:tasker/providers/ledger_provider.dart';
import 'package:tasker/providers/settings_provider.dart';
import 'package:tasker/screens/budget_analytics_screen.dart';
import 'package:tasker/widgets/budget_analytics.dart';

void main() {
  group('AnalyticsDateFilter unit tests', () {
    final fixedNow = DateTime(2026, 12, 1, 15, 30);

    test('today resolves to single calendar day', () {
      const filter = AnalyticsDateFilter.today();
      final range = filter.resolveRange(now: fixedNow)!;
      expect(range.start, DateTime(2026, 12, 1));
      expect(range.end, DateTime(2026, 12, 1));
      expect(range.dayCount, 1);
      expect(range.isSingleDay, isTrue);
      expect(range.priorRange.start, DateTime(2026, 11, 30));
      expect(range.priorRange.end, DateTime(2026, 11, 30));
    });

    test('last7Days resolves to 7 inclusive days ending today', () {
      const filter = AnalyticsDateFilter.last7Days();
      final range = filter.resolveRange(now: fixedNow)!;
      expect(range.start, DateTime(2026, 11, 25));
      expect(range.end, DateTime(2026, 12, 1));
      expect(range.dayCount, 7);
      expect(range.contains(DateTime(2026, 11, 24, 23, 59)), isFalse);
      expect(range.contains(DateTime(2026, 11, 25, 0, 0)), isTrue);
      expect(range.contains(DateTime(2026, 12, 1, 23, 59)), isTrue);
    });

    test('last30Days resolves to 30 inclusive days ending today', () {
      const filter = AnalyticsDateFilter.last30Days();
      final range = filter.resolveRange(now: fixedNow)!;
      expect(range.start, DateTime(2026, 11, 2));
      expect(range.end, DateTime(2026, 12, 1));
      expect(range.dayCount, 30);
    });

    test('lastXDays resolves to X inclusive days and clamps values < 1', () {
      final range10 = const AnalyticsDateFilter.lastXDays(
        10,
      ).resolveRange(now: fixedNow)!;
      expect(range10.start, DateTime(2026, 11, 22));
      expect(range10.end, DateTime(2026, 12, 1));
      expect(range10.dayCount, 10);

      final rangeZero = const AnalyticsDateFilter.lastXDays(
        0,
      ).resolveRange(now: fixedNow)!;
      expect(rangeZero.dayCount, 1);
      expect(rangeZero.start, DateTime(2026, 12, 1));
    });

    test('customRange clamps start and end within data entry window', () {
      final dataWindow = AnalyticsDateRange(
        start: DateTime(2026, 10, 10),
        end: DateTime(2026, 11, 20),
      );

      final clamped = AnalyticsDateFilter.customRange(
        start: DateTime(2026, 9, 1),
        end: DateTime(2026, 12, 15),
      ).resolveRange(now: fixedNow, dataWindow: dataWindow)!;

      expect(clamped.start, DateTime(2026, 10, 10));
      expect(clamped.end, DateTime(2026, 11, 20));

      // Reversed dates clamp so start <= end
      final reversed = AnalyticsDateFilter.customRange(
        start: DateTime(2026, 11, 15),
        end: DateTime(2026, 10, 20),
      ).resolveRange(now: fixedNow, dataWindow: dataWindow)!;
      expect(reversed.start, DateTime(2026, 11, 15));
      expect(reversed.end, DateTime(2026, 11, 15));

      // No data entries and no custom dates -> null
      expect(
        const AnalyticsDateFilter.customRange().resolveRange(
          now: fixedNow,
          dataWindow: null,
        ),
        isNull,
      );
    });
  });

  group('BudgetAnalytics line graph day & date mapping tests', () {
    final fixedNow = DateTime(2026, 12, 1, 14, 0);

    testWidgets(
      'Last 7 Days maps expense to matching rolling day index and weekday label',
      (tester) async {
        // Range: Nov 25 (index 0) .. Dec 1 (index 6)
        // Nov 27 is index 2
        final txNov27 = LedgerTransaction(
          id: 1,
          amount: 25.0,
          date: DateTime(2026, 11, 27, 14, 0),
          transactionType: TransactionType.expense.index,
          fromAccountId: 1,
          categoryId: 1,
        );

        const category = BudgetCategory(
          id: 1,
          name: 'Food',
          iconCodePoint: 0xe000,
          colorHex: 0xFF00FF00,
          isExpense: true,
        );

        await tester.pumpWidget(
          MaterialApp(
            home: ChangeNotifierProvider(
              create: (_) => SettingsProvider(),
              child: Scaffold(
                body: SingleChildScrollView(
                  child: BudgetAnalytics(
                    accounts: const [],
                    categories: const [category],
                    categoryExpenses: const {1: 25.0},
                    recentTransactions: [txNov27],
                    allTransactions: [txNov27],
                    dateFilter: const AnalyticsDateFilter.last7Days(),
                    now: fixedNow,
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final lineChartFinder = find.byType(LineChart);
        expect(lineChartFinder, findsOneWidget);

        final lineChart = tester.widget<LineChart>(lineChartFinder);
        final barData = lineChart.data.lineBarsData.first;
        expect(barData.isCurved, isTrue);
        expect(barData.preventCurveOverShooting, isTrue);
        expect(barData.spots.length, 7);

        expect(barData.spots.firstWhere((s) => s.x == 2.0).y, 25.0);
        expect(barData.spots.firstWhere((s) => s.x == 0.0).y, 0.0);

        final bottomTitles = lineChart.data.titlesData.bottomTitles;
        for (int i = 0; i < 7; i++) {
          final expectedDate = DateTime(2026, 11, 25 + i);
          final expectedDayText = DateFormat('EEE').format(expectedDate);

          final titleWidget = bottomTitles.sideTitles.getTitlesWidget(
            i.toDouble(),
            TitleMeta(
              min: 0,
              max: 6,
              parentAxisSize: 100,
              axisSide: AxisSide.bottom,
              appliedInterval: 1,
              sideTitles: bottomTitles.sideTitles,
              formattedValue: '$i',
              axisPosition: 0,
              rotationQuarterTurns: 0,
            ),
          );
          expect(titleWidget, isA<Text>());
          expect((titleWidget as Text).data, expectedDayText);
        }
      },
    );

    testWidgets(
      'Last 30 Days maps expense to matching index and dd/MM start label',
      (tester) async {
        // Range: Nov 2 (index 0) .. Dec 1 (index 29)
        // Nov 6 is index 4
        final txNov6 = LedgerTransaction(
          id: 2,
          amount: 80.0,
          date: DateTime(2026, 11, 6, 12, 0),
          transactionType: TransactionType.expense.index,
          fromAccountId: 1,
          categoryId: 1,
        );

        const category = BudgetCategory(
          id: 1,
          name: 'Bills',
          iconCodePoint: 0xe000,
          colorHex: 0xFF00FF00,
          isExpense: true,
        );

        await tester.pumpWidget(
          MaterialApp(
            home: ChangeNotifierProvider(
              create: (_) => SettingsProvider(),
              child: Scaffold(
                body: SingleChildScrollView(
                  child: BudgetAnalytics(
                    accounts: const [],
                    categories: const [category],
                    categoryExpenses: const {1: 80.0},
                    recentTransactions: [txNov6],
                    allTransactions: [txNov6],
                    dateFilter: const AnalyticsDateFilter.last30Days(),
                    now: fixedNow,
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final lineChart = tester.widget<LineChart>(find.byType(LineChart));
        final barData = lineChart.data.lineBarsData.first;
        expect(barData.spots.length, 30);
        expect(barData.spots.firstWhere((s) => s.x == 4.0).y, 80.0);

        final bottomTitles = lineChart.data.titlesData.bottomTitles;
        final expectedStartText = DateFormat('dd/MM').format(
          DateTime(2026, 11, 2),
        );
        final titleWidget = bottomTitles.sideTitles.getTitlesWidget(
          0.0,
          TitleMeta(
            min: 0,
            max: 29,
            parentAxisSize: 100,
            axisSide: AxisSide.bottom,
            appliedInterval: 1,
            sideTitles: bottomTitles.sideTitles,
            formattedValue: '0',
            axisPosition: 0,
            rotationQuarterTurns: 0,
          ),
        );
        expect(titleWidget, isA<Text>());
        expect((titleWidget as Text).data, expectedStartText);
      },
    );

    testWidgets('Today shows single-day total summary instead of LineChart', (
      tester,
    ) async {
      final txToday = LedgerTransaction(
        id: 3,
        amount: 42.5,
        date: fixedNow,
        transactionType: TransactionType.expense.index,
        fromAccountId: 1,
        categoryId: 1,
      );

      const category = BudgetCategory(
        id: 1,
        name: 'Food',
        iconCodePoint: 0xe000,
        colorHex: 0xFF00FF00,
        isExpense: true,
      );

      await tester.pumpWidget(
        MaterialApp(
          home: ChangeNotifierProvider(
            create: (_) => SettingsProvider(),
            child: Scaffold(
              body: SingleChildScrollView(
                child: BudgetAnalytics(
                  accounts: const [],
                  categories: const [category],
                  categoryExpenses: const {1: 42.5},
                  recentTransactions: [txToday],
                  allTransactions: [txToday],
                  dateFilter: const AnalyticsDateFilter.today(),
                  now: fixedNow,
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(LineChart), findsNothing);
      expect(find.text("Today's Total"), findsOneWidget);
      expect(find.textContaining('42.50'), findsOneWidget);
    });

    testWidgets(
      'merges budget limits, account balances, and expense categories into phone-storage-style stacked progress bars',
      (tester) async {
        final tx1 = LedgerTransaction(
          id: 10,
          amount: 300.0,
          date: fixedNow,
          transactionType: TransactionType.expense.index,
          fromAccountId: 1,
          categoryId: 1,
        );
        final tx2 = LedgerTransaction(
          id: 11,
          amount: 100.0,
          date: fixedNow,
          transactionType: TransactionType.expense.index,
          fromAccountId: 2,
          categoryId: 2,
        );

        const accounts = [
          Account(
            id: 1,
            name: 'Cash',
            iconCodePoint: 0xe000,
            colorHex: 0xFF3B82F6,
            initialBalance: 750.0,
            currentBalance: 750.0,
            minBalance: 0.0,
          ),
          Account(
            id: 2,
            name: 'Bank',
            iconCodePoint: 0xe000,
            colorHex: 0xFF10B981,
            initialBalance: 250.0,
            currentBalance: 250.0,
            minBalance: 0.0,
          ),
        ];

        const categories = [
          BudgetCategory(
            id: 1,
            name: 'Food',
            iconCodePoint: 0xe000,
            colorHex: 0xFFF97316,
            isExpense: true,
            monthlyBudgetLimit: 600.0,
          ),
          BudgetCategory(
            id: 2,
            name: 'Transport',
            iconCodePoint: 0xe000,
            colorHex: 0xFF8B5CF6,
            isExpense: true,
            monthlyBudgetLimit: 400.0,
          ),
        ];

        await tester.pumpWidget(
          MaterialApp(
            home: ChangeNotifierProvider(
              create: (_) => SettingsProvider(),
              child: Scaffold(
                body: SingleChildScrollView(
                  child: BudgetAnalytics(
                    accounts: accounts,
                    categories: categories,
                    categoryExpenses: const {1: 300.0, 2: 100.0},
                    recentTransactions: [tx1, tx2],
                    allTransactions: [tx1, tx2],
                    dateFilter: const AnalyticsDateFilter.last30Days(),
                    now: fixedNow,
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // No legacy per-row LinearProgressIndicators remain in BudgetAnalytics
        expect(find.byType(LinearProgressIndicator), findsNothing);

        // Merged Budget Usage stacked bar
        expect(
          find.byKey(const Key('budget_limits_stacked_bar')),
          findsOneWidget,
        );
        expect(find.text('Budget Usage (Last 30 Days)'), findsOneWidget);

        // Merged Account Balances stacked bar (75% Cash / 25% Bank)
        expect(
          find.byKey(const Key('account_balances_stacked_bar')),
          findsOneWidget,
        );
        expect(find.text('75%'), findsOneWidget);
        expect(find.text('25%'), findsOneWidget);

        // Tap right half of the bottom switcher to view Expense Categories stacked bar
        final balancesCenter = tester.getCenter(find.text('Account Balances'));
        await tester.tapAt(Offset(balancesCenter.dx + 80, balancesCenter.dy));
        await tester.pumpAndSettle();

        expect(
          find.byKey(const Key('expense_categories_stacked_bar')),
          findsOneWidget,
        );
        expect(find.text('Expense Categories'), findsOneWidget);
        expect(find.text('75%'), findsOneWidget);
        expect(find.text('25%'), findsOneWidget);
      },
    );
  });

  group('BudgetAnalyticsTab filter UI tests', () {
    late BudgetDatabase db;
    late LedgerProvider ledgerProvider;
    late SettingsProvider settingsProvider;

    setUp(() async {
      db = BudgetDatabase(NativeDatabase.memory());
      ledgerProvider = LedgerProvider(db);
      settingsProvider = SettingsProvider();
      await ledgerProvider.preload();
      await ledgerProvider.addAccount('Cash', 1000.0);
    });

    tearDown(() async {
      ledgerProvider.dispose();
      settingsProvider.dispose();
      await db.close();
    });

    Future<void> pumpTab(WidgetTester tester) async {
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider.value(value: ledgerProvider),
            ChangeNotifierProvider.value(value: settingsProvider),
          ],
          child: const MaterialApp(home: Scaffold(body: BudgetAnalyticsTab())),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets(
      'Section visibility toggle uses 3-line menu icon instead of settings icon',
      (tester) async {
        await pumpTab(tester);

        expect(find.byIcon(Icons.settings_rounded), findsNothing);
        expect(find.byIcon(Icons.menu_rounded), findsOneWidget);

        await tester.tap(find.byIcon(Icons.menu_rounded));
        await tester.pumpAndSettle();

        expect(find.text('VISIBLE SECTIONS'), findsOneWidget);
      },
    );

    testWidgets(
      'Last X Days allows changing day count and updates chart title',
      (tester) async {
        await pumpTab(tester);

        // Default is Last 7 Days
        expect(find.text('Last 7 Days'), findsOneWidget);
        expect(find.text('Expenses (Last 7 Days)'), findsOneWidget);

        // Open dropdown and select Last X Days
        await tester.tap(find.text('Last 7 Days'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Last X Days').last);
        await tester.pumpAndSettle();

        expect(find.text('Expenses (Last 14 Days)'), findsOneWidget);

        // Tap increment button -> 15 days
        await tester.tap(find.byKey(const Key('analytics_custom_days_increment')));
        await tester.pumpAndSettle();
        expect(find.text('Expenses (Last 15 Days)'), findsOneWidget);

        // Enter custom value 10
        await tester.enterText(
          find.byKey(const Key('analytics_custom_days_input')),
          '10',
        );
        await tester.pumpAndSettle();
        expect(find.text('Expenses (Last 10 Days)'), findsOneWidget);
      },
    );

    testWidgets(
      'Custom Range shows empty state without transactions and bounded From/To with transactions',
      (tester) async {
        await pumpTab(tester);

        // Select Custom Range when there are no transactions
        await tester.tap(find.text('Last 7 Days'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Custom Range').last);
        await tester.pumpAndSettle();

        expect(
          find.textContaining('No data entries yet'),
          findsAtLeastNWidgets(1),
        );

        // Add two transactions spanning Nov 10 to Nov 20, 2026
        final accountId = ledgerProvider.accounts.first.id;
        final foodCategoryId = ledgerProvider.categories
            .firstWhere((c) => c.isExpense)
            .id;

        await ledgerProvider.addTransaction(
          amount: 50.0,
          date: DateTime(2026, 11, 10, 10, 0),
          type: TransactionType.expense,
          fromAccountId: accountId,
          categoryId: foodCategoryId,
        );
        await ledgerProvider.addTransaction(
          amount: 75.0,
          date: DateTime(2026, 11, 20, 15, 0),
          type: TransactionType.expense,
          fromAccountId: accountId,
          categoryId: foodCategoryId,
        );
        await tester.pumpAndSettle();

        // From and To buttons should now be visible and bounded to Nov 10 - Nov 20, 2026
        expect(
          find.byKey(const Key('analytics_custom_from_button')),
          findsOneWidget,
        );
        expect(
          find.byKey(const Key('analytics_custom_to_button')),
          findsOneWidget,
        );
        expect(find.text('Nov 10, 2026'), findsOneWidget);
        expect(find.text('Nov 20, 2026'), findsOneWidget);
        expect(
          find.text('Window: Nov 10 – Nov 20, 2026'),
          findsOneWidget,
        );
      },
    );
  });
}
