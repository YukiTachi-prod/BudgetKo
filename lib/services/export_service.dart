import 'dart:io';
import 'package:csv/csv.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import '../database/budget_database.dart';

enum CsvExportColumn {
  id('ID'),
  amount('Amount'),
  date('Date'),
  type('Type'),
  notes('Notes'),
  fromAccount('From Account'),
  toAccount('To Account'),
  category('Category');

  final String header;

  const CsvExportColumn(this.header);
}

class CsvExportOptions {
  /// Columns to include in the exported CSV, in output order.
  final List<CsvExportColumn> columns;

  /// When `null`, transactions from all categories (including uncategorized and
  /// transfers) are exported. When non-null, only transactions whose
  /// `categoryId` is in [categoryIds] (or `null` when [includeUncategorized] is
  /// `true`) are exported.
  final Set<int>? categoryIds;

  /// Applies only when [categoryIds] is non-null: whether to include
  /// transactions that have no category (e.g. transfers).
  final bool includeUncategorized;

  const CsvExportOptions({
    this.columns = CsvExportColumn.values,
    this.categoryIds,
    this.includeUncategorized = false,
  });

  bool get isAllCategories => categoryIds == null;

  bool get hasCategorySelection =>
      categoryIds == null || categoryIds!.isNotEmpty || includeUncategorized;

  bool get isValid => columns.isNotEmpty && hasCategorySelection;

  bool matchesTransaction(LedgerTransaction tx) {
    final selected = categoryIds;
    if (selected == null) return true;
    final txCategoryId = tx.categoryId;
    if (txCategoryId == null) return includeUncategorized;
    return selected.contains(txCategoryId);
  }
}

class CsvExportResult {
  final String csvData;
  final int exportedTransactionCount;
  final int totalTransactionCount;

  const CsvExportResult({
    required this.csvData,
    required this.exportedTransactionCount,
    required this.totalTransactionCount,
  });
}

typedef CsvShareCallback =
    Future<void> Function(String fileName, String csvData);

class DataExportService {
  final BudgetDatabase _db;
  final CsvShareCallback? _onShare;

  DataExportService(this._db, {CsvShareCallback? onShare}) : _onShare = onShare;

  Future<CsvExportResult> buildLedgerCsv({
    CsvExportOptions options = const CsvExportOptions(),
  }) async {
    final selectedColumns = _deduplicateColumns(options.columns);
    if (selectedColumns.isEmpty) {
      throw ArgumentError('At least one CSV column must be selected.');
    }

    final results = await Future.wait([
      _db.select(_db.transactions).get(),
      _db.select(_db.accounts).get(),
      _db.select(_db.categories).get(),
    ]);

    final transactions = results[0] as List<LedgerTransaction>;
    final accounts = results[1] as List<Account>;
    final categories = results[2] as List<BudgetCategory>;

    final accountNames = {for (final a in accounts) a.id: a.name};
    final categoryNames = {for (final c in categories) c.id: c.name};

    final filtered = transactions.where(options.matchesTransaction).toList();

    final rows = <List<dynamic>>[
      selectedColumns.map((column) => column.header).toList(),
    ];

    for (final tx in filtered) {
      rows.add(
        selectedColumns
            .map(
              (column) => _cellValue(
                tx,
                column,
                accountNames: accountNames,
                categoryNames: categoryNames,
              ),
            )
            .toList(),
      );
    }

    final csvData = csv.encode(rows);
    return CsvExportResult(
      csvData: csvData,
      exportedTransactionCount: filtered.length,
      totalTransactionCount: transactions.length,
    );
  }

  Future<CsvExportResult> exportLedgerToCsv({
    CsvExportOptions options = const CsvExportOptions(),
  }) async {
    final result = await buildLedgerCsv(options: options);
    final fileName =
        'ledger_export_${DateTime.now().millisecondsSinceEpoch}.csv';

    if (_onShare != null) {
      await _onShare(fileName, result.csvData);
      return result;
    }

    final directory = await getApplicationDocumentsDirectory();
    final path = '${directory.path}/$fileName';
    final file = File(path);
    await file.writeAsString(result.csvData);

    await SharePlus.instance.share(
      ShareParams(files: [XFile(path)], text: 'My Budget Ledger Export'),
    );
    return result;
  }

  List<CsvExportColumn> _deduplicateColumns(List<CsvExportColumn> columns) {
    final seen = <CsvExportColumn>{};
    return [
      for (final col in columns)
        if (seen.add(col)) col,
    ];
  }

  dynamic _cellValue(
    LedgerTransaction tx,
    CsvExportColumn column, {
    required Map<int, String> accountNames,
    required Map<int, String> categoryNames,
  }) {
    switch (column) {
      case CsvExportColumn.id:
        return tx.id;
      case CsvExportColumn.amount:
        return tx.amount;
      case CsvExportColumn.date:
        return tx.date.toIso8601String();
      case CsvExportColumn.type:
        if (tx.transactionType >= 0 &&
            tx.transactionType < TransactionType.values.length) {
          return TransactionType.values[tx.transactionType].name;
        }
        return tx.transactionType.toString();
      case CsvExportColumn.notes:
        return tx.notes ?? '';
      case CsvExportColumn.fromAccount:
        return accountNames[tx.fromAccountId] ?? '${tx.fromAccountId}';
      case CsvExportColumn.toAccount:
        final toId = tx.toAccountId;
        if (toId == null) return '';
        return accountNames[toId] ?? '$toId';
      case CsvExportColumn.category:
        final catId = tx.categoryId;
        if (catId == null) return '';
        return categoryNames[catId] ?? '$catId';
    }
  }
}
