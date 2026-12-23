import 'package:flutter/material.dart';
import '../database/budget_database.dart';
import '../services/export_service.dart';
import '../theme/app_theme.dart';

/// Shows a dialog letting the user choose which CSV columns and categories to
/// include in a ledger export. Returns the chosen [CsvExportOptions], or `null`
/// if dismissed.
Future<CsvExportOptions?> showCsvExportDialog({
  required BuildContext context,
  required List<BudgetCategory> categories,
  required List<LedgerTransaction> transactions,
}) {
  return showDialog<CsvExportOptions>(
    context: context,
    builder: (ctx) =>
        _CsvExportDialog(categories: categories, transactions: transactions),
  );
}

class _CsvExportDialog extends StatefulWidget {
  final List<BudgetCategory> categories;
  final List<LedgerTransaction> transactions;

  const _CsvExportDialog({
    required this.categories,
    required this.transactions,
  });

  @override
  State<_CsvExportDialog> createState() => _CsvExportDialogState();
}

class _CsvExportDialogState extends State<_CsvExportDialog> {
  final Set<CsvExportColumn> _selectedColumns = {...CsvExportColumn.values};
  bool _filterSpecificCategories = false;
  final Set<int> _selectedCategoryIds = {};
  bool _includeUncategorized = false;

  late final List<BudgetCategory> _sortedCategories;
  late final bool _hasUncategorizedTransactions;

  @override
  void initState() {
    super.initState();
    _sortedCategories = [...widget.categories]
      ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    _hasUncategorizedTransactions = widget.transactions.any(
      (tx) => tx.categoryId == null,
    );
  }

  CsvExportOptions _buildOptions() {
    final orderedColumns = [
      for (final col in CsvExportColumn.values)
        if (_selectedColumns.contains(col)) col,
    ];
    return CsvExportOptions(
      columns: orderedColumns,
      categoryIds: _filterSpecificCategories
          ? Set<int>.unmodifiable(_selectedCategoryIds)
          : null,
      includeUncategorized: _filterSpecificCategories && _includeUncategorized,
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final options = _buildOptions();
    final matchingCount = widget.transactions
        .where(options.matchesTransaction)
        .length;
    final totalCount = widget.transactions.length;

    final allColumnsSelected =
        _selectedColumns.length == CsvExportColumn.values.length;
    final allCategoriesSelected =
        _selectedCategoryIds.length == _sortedCategories.length &&
        (!_hasUncategorizedTransactions || _includeUncategorized);

    String? validationMessage;
    if (_selectedColumns.isEmpty) {
      validationMessage = 'Select at least one column to export.';
    } else if (_filterSpecificCategories &&
        _selectedCategoryIds.isEmpty &&
        !_includeUncategorized) {
      validationMessage = 'Select at least one category to export.';
    }

    return AlertDialog(
      title: const Text('Export to CSV'),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 440, maxHeight: 480),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'COLUMNS',
                    style: theme.textTheme.labelSmall?.copyWith(
                      letterSpacing: 0.8,
                      fontWeight: FontWeight.w700,
                      color: theme.colorScheme.secondary,
                    ),
                  ),
                  TextButton(
                    key: const Key('csv_toggle_all_columns'),
                    onPressed: () {
                      setState(() {
                        if (allColumnsSelected) {
                          _selectedColumns.clear();
                        } else {
                          _selectedColumns.addAll(CsvExportColumn.values);
                        }
                      });
                    },
                    style: TextButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                    ),
                    child: Text(allColumnsSelected ? 'Clear' : 'Select All'),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: CsvExportColumn.values.map((column) {
                  final selected = _selectedColumns.contains(column);
                  return FilterChip(
                    key: Key('csv_column_${column.name}'),
                    label: Text(column.header),
                    selected: selected,
                    showCheckmark: true,
                    onSelected: (val) {
                      setState(() {
                        if (val) {
                          _selectedColumns.add(column);
                        } else {
                          _selectedColumns.remove(column);
                        }
                      });
                    },
                  );
                }).toList(),
              ),
              const SizedBox(height: 18),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'CATEGORIES',
                    style: theme.textTheme.labelSmall?.copyWith(
                      letterSpacing: 0.8,
                      fontWeight: FontWeight.w700,
                      color: theme.colorScheme.secondary,
                    ),
                  ),
                  if (_filterSpecificCategories &&
                      (_sortedCategories.isNotEmpty ||
                          _hasUncategorizedTransactions))
                    TextButton(
                      key: const Key('csv_toggle_all_categories'),
                      onPressed: () {
                        setState(() {
                          if (allCategoriesSelected) {
                            _selectedCategoryIds.clear();
                            _includeUncategorized = false;
                          } else {
                            _selectedCategoryIds.addAll(
                              _sortedCategories.map((c) => c.id),
                            );
                            if (_hasUncategorizedTransactions) {
                              _includeUncategorized = true;
                            }
                          }
                        });
                      },
                      style: TextButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                      ),
                      child: Text(
                        allCategoriesSelected ? 'Clear' : 'Select All',
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  ChoiceChip(
                    key: const Key('csv_categories_all'),
                    label: const Text('All Categories'),
                    selected: !_filterSpecificCategories,
                    onSelected: (_) {
                      setState(() => _filterSpecificCategories = false);
                    },
                  ),
                  ChoiceChip(
                    key: const Key('csv_categories_specific'),
                    label: const Text('Specific Categories'),
                    selected: _filterSpecificCategories,
                    onSelected: (_) {
                      setState(() => _filterSpecificCategories = true);
                    },
                  ),
                ],
              ),
              if (_filterSpecificCategories) ...[
                const SizedBox(height: 10),
                if (_sortedCategories.isEmpty && !_hasUncategorizedTransactions)
                  Text(
                    'No categories found yet.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.secondary,
                    ),
                  )
                else
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      ..._sortedCategories.map((category) {
                        final selected = _selectedCategoryIds.contains(
                          category.id,
                        );
                        return FilterChip(
                          key: Key('csv_category_${category.id}'),
                          avatar: Container(
                            width: 10,
                            height: 10,
                            decoration: BoxDecoration(
                              color: Color(category.colorHex),
                              shape: BoxShape.circle,
                            ),
                          ),
                          label: Text(category.name),
                          selected: selected,
                          showCheckmark: true,
                          onSelected: (val) {
                            setState(() {
                              if (val) {
                                _selectedCategoryIds.add(category.id);
                              } else {
                                _selectedCategoryIds.remove(category.id);
                              }
                            });
                          },
                        );
                      }),
                      if (_hasUncategorizedTransactions)
                        FilterChip(
                          key: const Key('csv_category_uncategorized'),
                          label: const Text('Uncategorized / Transfers'),
                          selected: _includeUncategorized,
                          showCheckmark: true,
                          onSelected: (val) {
                            setState(() => _includeUncategorized = val);
                          },
                        ),
                    ],
                  ),
              ],
              const SizedBox(height: 16),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: AppTheme.surfaceSubtle(context),
                  borderRadius: BorderRadius.circular(AppTheme.innerRadius),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '$matchingCount of $totalCount ${totalCount == 1 ? 'transaction' : 'transactions'} • ${_selectedColumns.length} of ${CsvExportColumn.values.length} columns',
                      key: const Key('csv_export_summary'),
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontWeight: FontWeight.w600,
                        color: theme.colorScheme.onSurface,
                      ),
                    ),
                    if (validationMessage != null) ...[
                      const SizedBox(height: 4),
                      Text(
                        validationMessage,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.error,
                        ),
                      ),
                    ] else if (matchingCount == 0) ...[
                      const SizedBox(height: 4),
                      Text(
                        'No transactions match this filter. The CSV will contain headers only.',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.secondary,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          key: const Key('csv_export_confirm'),
          onPressed: options.isValid
              ? () => Navigator.pop(context, options)
              : null,
          child: const Text('Export CSV'),
        ),
      ],
    );
  }
}
