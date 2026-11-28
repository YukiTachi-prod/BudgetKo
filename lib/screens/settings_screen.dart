import 'package:flutter/material.dart';
import 'package:flutter_colorpicker/flutter_colorpicker.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import '../database/budget_database.dart';
import '../providers/group_wallet_provider.dart';
import '../providers/ledger_provider.dart';
import '../providers/notification_provider.dart';
import '../providers/settings_provider.dart';
import '../providers/temp_group_pool_provider.dart';
import '../services/export_service.dart';
import '../services/update_service.dart';
import '../theme/app_theme.dart';
import '../widgets/flat_components.dart';

class SettingsScreen extends StatefulWidget {
  final UpdateService? updateService;

  const SettingsScreen({super.key, this.updateService});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  late final UpdateService _updateService;
  bool _isCheckingUpdates = false;
  String? _currentVersion;
  int? _currentPatchNumber;

  @override
  void initState() {
    super.initState();
    _updateService = widget.updateService ?? UpdateService();
    _loadCurrentVersion();
  }

  Future<void> _loadCurrentVersion() async {
    try {
      final results = await Future.wait([
        _updateService.getCurrentVersion(),
        _updateService.getCurrentPatchNumber(),
      ]);
      if (mounted) {
        setState(() {
          _currentVersion = results[0] as String?;
          _currentPatchNumber = results[1] as int?;
        });
      }
    } catch (_) {}
  }

  Future<void> _scanForUpdates() async {
    if (_isCheckingUpdates) return;
    setState(() => _isCheckingUpdates = true);

    final result = await _updateService.checkForUpdates();

    if (!mounted) return;
    setState(() {
      _isCheckingUpdates = false;
      _currentVersion = result.currentVersion;
      _currentPatchNumber = result.currentPatchNumber;
    });

    switch (result.status) {
      case UpdateStatus.patchAvailable:
        _showPatchAvailableDialog(result);
        break;
      case UpdateStatus.restartRequired:
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Update patch downloaded! Restart BudgetKo to apply it.',
            ),
          ),
        );
        break;
      case UpdateStatus.updateAvailable:
        _showUpdateAvailableDialog(result);
        break;
      case UpdateStatus.upToDate:
        final patchSuffix = result.currentPatchNumber != null
            ? ' • Patch #${result.currentPatchNumber}'
            : '';
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'You\'re up to date! (v${result.currentVersion}$patchSuffix)',
            ),
          ),
        );
        break;
      case UpdateStatus.noReleasesFound:
      case UpdateStatus.error:
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              result.errorMessage ?? 'Could not check for updates.',
            ),
          ),
        );
        break;
    }
  }

  void _showPatchAvailableDialog(UpdateCheckResult result) {
    bool isDownloading = false;
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              title: const Text('Quick Patch Available'),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'A lightweight diff patch is available via Shorebird — no full APK download required.',
                  ),
                  if (isDownloading) ...[
                    const SizedBox(height: 16),
                    const Row(
                      children: [
                        SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                        SizedBox(width: 12),
                        Text('Downloading patch...'),
                      ],
                    ),
                  ],
                ],
              ),
              actions: [
                TextButton(
                  onPressed: isDownloading ? null : () => Navigator.pop(ctx),
                  child: const Text('Later'),
                ),
                FilledButton.icon(
                  onPressed: isDownloading
                      ? null
                      : () async {
                          setDialogState(() => isDownloading = true);
                          final downloadResult = await _updateService
                              .downloadPatch();
                          if (!ctx.mounted) return;
                          Navigator.pop(ctx);
                          if (!mounted) return;
                          if (downloadResult.status ==
                              UpdateStatus.restartRequired) {
                            ScaffoldMessenger.of(this.context).showSnackBar(
                              const SnackBar(
                                content: Text(
                                  'Patch downloaded! Restart BudgetKo to apply.',
                                ),
                              ),
                            );
                          } else {
                            ScaffoldMessenger.of(this.context).showSnackBar(
                              SnackBar(
                                content: Text(
                                  downloadResult.errorMessage ??
                                      'Could not download patch.',
                                ),
                              ),
                            );
                          }
                        },
                  icon: const Icon(Icons.bolt_rounded, size: 18),
                  label: const Text('Download Patch'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  Future<void> _openExternalUrl(String url) async {
    final uri = Uri.tryParse(url);
    if (uri == null) return;
    final launched = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!launched && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not open browser for download.')),
      );
    }
  }

  void _showUpdateAvailableDialog(UpdateCheckResult result) {
    final theme = Theme.of(context);
    showDialog(
      context: context,
      builder: (ctx) {
        return AlertDialog(
          title: const Text('Update Available'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 12,
                  ),
                  decoration: BoxDecoration(
                    color: AppTheme.surfaceSubtle(context),
                    borderRadius: BorderRadius.circular(AppTheme.innerRadius),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        result.releaseName ??
                            result.latestVersion ??
                            'New Release',
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Installed: v${result.currentVersion}  →  Latest: ${result.latestVersion}',
                        style: theme.textTheme.bodySmall,
                      ),
                      if (result.apkAssetName != null) ...[
                        const SizedBox(height: 4),
                        Text(
                          'APK: ${result.apkAssetName}',
                          style: theme.textTheme.bodySmall,
                        ),
                      ],
                    ],
                  ),
                ),
                if (result.releaseNotes != null) ...[
                  const SizedBox(height: 14),
                  Text('Release Notes', style: theme.textTheme.labelLarge),
                  const SizedBox(height: 6),
                  Text(result.releaseNotes!, style: theme.textTheme.bodySmall),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Later'),
            ),
            if (result.releasePageUrl != null &&
                result.releasePageUrl != result.downloadUrl)
              TextButton(
                onPressed: () {
                  Navigator.pop(ctx);
                  _openExternalUrl(result.releasePageUrl!);
                },
                child: const Text('Release Page'),
              ),
            if (result.downloadUrl != null)
              FilledButton.icon(
                onPressed: () {
                  Navigator.pop(ctx);
                  _openExternalUrl(result.downloadUrl!);
                },
                icon: const Icon(Icons.download_rounded, size: 18),
                label: Text(
                  result.hasDirectApk ? 'Download APK' : 'Open Release',
                ),
              ),
          ],
        );
      },
    );
  }

  T? _maybeRead<T>() {
    try {
      return context.read<T>();
    } on ProviderNotFoundException {
      return null;
    }
  }

  Future<void> _deleteAllData() async {
    final settings = context.read<SettingsProvider>();
    final ledger = _maybeRead<LedgerProvider>();
    final tempPool = _maybeRead<TempGroupPoolProvider>();
    final notifications = _maybeRead<NotificationProvider>();
    final groupWallet = _maybeRead<GroupWalletProvider>();

    await settings.resetAllSettings();
    await ledger?.clearAllData();
    await tempPool?.clearAllData();
    notifications?.clearAll();
    await groupWallet?.clearLocalData();
  }

  void _showDeleteAllDataFlow() {
    final deleteCtrl = TextEditingController();
    showDialog(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            final isValid = deleteCtrl.text.trim().toLowerCase() == 'delete';
            final errorColor = Theme.of(context).colorScheme.error;
            return AlertDialog(
              title: Text(
                'Delete All Data',
                style: TextStyle(color: errorColor),
              ),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'This will permanently erase all accounts, transactions, loans, subscriptions, temporary group pools, notifications, and settings.',
                  ),
                  const SizedBox(height: 12),
                  const Text('Type "delete" below to continue.'),
                  const SizedBox(height: 10),
                  TextField(
                    controller: deleteCtrl,
                    autofocus: true,
                    decoration: const InputDecoration(
                      hintText: 'Type "delete"',
                    ),
                    onChanged: (_) => setDialogState(() {}),
                  ),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: const Text('Cancel'),
                ),
                FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: errorColor,
                    foregroundColor: Colors.white,
                  ),
                  onPressed: isValid
                      ? () {
                          Navigator.pop(ctx);
                          _showFinalConfirmDeleteDialog();
                        }
                      : null,
                  child: const Text('Continue'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  void _showFinalConfirmDeleteDialog() {
    final confirmCtrl = TextEditingController();
    bool isDeleting = false;
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            final isValid =
                !isDeleting &&
                confirmCtrl.text.trim().toLowerCase() == 'confirm';
            final errorColor = Theme.of(context).colorScheme.error;
            return AlertDialog(
              title: Text(
                'Final Confirmation',
                style: TextStyle(color: errorColor),
              ),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'This action cannot be undone. Type "confirm" below to permanently delete all data.',
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: confirmCtrl,
                    autofocus: true,
                    enabled: !isDeleting,
                    decoration: const InputDecoration(
                      hintText: 'Type "confirm"',
                    ),
                    onChanged: (_) => setDialogState(() {}),
                  ),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: isDeleting ? null : () => Navigator.pop(ctx),
                  child: const Text('Cancel'),
                ),
                FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: errorColor,
                    foregroundColor: Colors.white,
                  ),
                  onPressed: isValid
                      ? () async {
                          setDialogState(() => isDeleting = true);
                          await _deleteAllData();
                          if (ctx.mounted) Navigator.pop(ctx);
                          if (mounted) {
                            ScaffoldMessenger.of(this.context).showSnackBar(
                              const SnackBar(
                                content: Text('All data has been deleted.'),
                              ),
                            );
                          }
                        }
                      : null,
                  child: const Text('Delete Everything'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final settings = Provider.of<SettingsProvider>(context);
    final theme = Theme.of(context);
    final activeAccent = settings.themeColor != null
        ? Color(settings.themeColor!)
        : theme.colorScheme.primary;

    return Scaffold(
      appBar: AppBar(title: const Text('Settings'), centerTitle: true),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 36),
        children: [
          _buildSectionHeader(context, 'Appearance'),
          FlatCard(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Column(
              children: [
                SwitchListTile(
                  title: const Text('Dark Mode'),
                  subtitle: const Text(
                    'Light: Crisp Porcelain, Dark: Matte Obsidian',
                  ),
                  value: settings.isDarkMode,
                  onChanged: (val) => settings.toggleDarkMode(val),
                ),
                const Divider(indent: 16, endIndent: 16),
                ListTile(
                  title: const Text('Button Color Scheme'),
                  subtitle: const Text(
                    'Customize the accent/button color for the app',
                  ),
                  trailing: GestureDetector(
                    onTap: () {
                      showDialog(
                        context: context,
                        builder: (ctx) {
                          Color selectedColor = activeAccent;
                          return AlertDialog(
                            title: const Text('Choose Color Scheme'),
                            content: SingleChildScrollView(
                              child: ColorPicker(
                                pickerColor: selectedColor,
                                onColorChanged: (c) => selectedColor = c,
                                pickerAreaHeightPercent: 0.8,
                              ),
                            ),
                            actions: [
                              TextButton(
                                onPressed: () {
                                  settings.setThemeColor(null);
                                  Navigator.pop(ctx);
                                },
                                child: const Text('Reset Default'),
                              ),
                              TextButton(
                                onPressed: () => Navigator.pop(ctx),
                                child: const Text('Cancel'),
                              ),
                              FilledButton(
                                onPressed: () {
                                  settings.setThemeColor(
                                    selectedColor.toARGB32(),
                                  );
                                  Navigator.pop(ctx);
                                },
                                child: const Text('Select'),
                              ),
                            ],
                          );
                        },
                      );
                    },
                    child: Container(
                      width: 44,
                      height: 28,
                      decoration: BoxDecoration(
                        color: activeAccent,
                        borderRadius: BorderRadius.circular(
                          AppTheme.pillRadius,
                        ),
                        border: Border.all(color: theme.dividerColor),
                      ),
                    ),
                  ),
                ),
                const Divider(indent: 16, endIndent: 16),
                ListTile(
                  title: const Text('Font Size'),
                  trailing: FlatDropdownPill<String>(
                    value: settings.fontSize,
                    items: ['Small', 'Medium', 'Large']
                        .map((s) => DropdownMenuItem(value: s, child: Text(s)))
                        .toList(),
                    onChanged: (val) {
                      if (val != null) settings.setFontSize(val);
                    },
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 20),
          _buildSectionHeader(context, 'Preferences'),
          FlatCard(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Column(
              children: [
                SwitchListTile(
                  title: const Text('Hide Total Amount'),
                  subtitle: const Text(
                    'Mask total balance in the Wallet tab by default',
                  ),
                  value: settings.hideTotalAmount,
                  onChanged: (val) => settings.setHideTotalAmount(val),
                ),
                const Divider(indent: 16, endIndent: 16),
                ListTile(
                  title: const Text('Currency Symbol'),
                  trailing: FlatDropdownPill<String>(
                    value: settings.currency,
                    items: ['₱', '\$', '€', '£', '¥', '₹', '₩']
                        .map((c) => DropdownMenuItem(value: c, child: Text(c)))
                        .toList(),
                    onChanged: (val) {
                      if (val != null) settings.setCurrency(val);
                    },
                  ),
                ),
                const Divider(indent: 16, endIndent: 16),
                ListTile(
                  leading: FlatIconBadge(
                    icon: Icons.file_download_outlined,
                    color: theme.colorScheme.primary,
                  ),
                  title: const Text('Export to CSV'),
                  subtitle: const Text(
                    'Export your accounts and ledger transactions',
                  ),
                  trailing: OutlinedButton(
                    onPressed: () async {
                      final db = _maybeRead<BudgetDatabase>();
                      if (db == null) return;
                      await DataExportService(db).exportLedgerToCsv();
                    },
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 8,
                      ),
                      minimumSize: const Size(0, 36),
                    ),
                    child: const Text('Export'),
                  ),
                  onTap: () async {
                    final db = _maybeRead<BudgetDatabase>();
                    if (db == null) return;
                    await DataExportService(db).exportLedgerToCsv();
                  },
                ),
              ],
            ),
          ),

          const SizedBox(height: 20),
          _buildSectionHeader(context, 'App Updates'),
          FlatCard(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: ListTile(
              leading: FlatIconBadge(
                icon: Icons.system_update_outlined,
                color: theme.colorScheme.primary,
              ),
              title: const Text('Scan for Updates'),
              subtitle: Text(
                _currentVersion != null
                    ? 'v$_currentVersion${_currentPatchNumber != null ? ' (Patch #$_currentPatchNumber)' : ''} • Shorebird & GitHub'
                    : 'Check Shorebird patches & GitHub Releases',
              ),
              trailing: _isCheckingUpdates
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : FilledButton(
                      onPressed: _scanForUpdates,
                      style: FilledButton.styleFrom(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 8,
                        ),
                        minimumSize: const Size(0, 36),
                      ),
                      child: const Text('Scan'),
                    ),
              onTap: _isCheckingUpdates ? null : _scanForUpdates,
            ),
          ),

          const SizedBox(height: 20),
          _buildSectionHeader(context, 'Danger Zone'),
          FlatCard(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: ListTile(
              leading: FlatIconBadge(
                icon: Icons.delete_forever_outlined,
                color: theme.colorScheme.error,
              ),
              title: Text(
                'Delete All Data',
                style: TextStyle(
                  color: theme.colorScheme.error,
                  fontWeight: FontWeight.w600,
                ),
              ),
              subtitle: const Text(
                'Permanently erase all local accounts, transactions, pools, and settings',
              ),
              trailing: OutlinedButton(
                onPressed: _showDeleteAllDataFlow,
                style: OutlinedButton.styleFrom(
                  foregroundColor: theme.colorScheme.error,
                  side: BorderSide(color: theme.colorScheme.error),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 8,
                  ),
                  minimumSize: const Size(0, 36),
                ),
                child: const Text('Delete'),
              ),
              onTap: _showDeleteAllDataFlow,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSectionHeader(BuildContext context, String title) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(left: 6, bottom: 8),
      child: Text(
        title.toUpperCase(),
        style: theme.textTheme.labelSmall?.copyWith(
          letterSpacing: 1.0,
          fontWeight: FontWeight.w700,
          color: theme.colorScheme.secondary,
        ),
      ),
    );
  }
}
