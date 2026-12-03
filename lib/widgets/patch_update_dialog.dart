import 'package:flutter/material.dart';
import '../services/update_service.dart';

/// Displays a modal dialog prompting the user to download a Shorebird OTA patch
/// and/or restart BudgetKo to apply it.
Future<void> showPatchUpdateDialog({
  required BuildContext context,
  required UpdateService updateService,
  required UpdateCheckResult initialResult,
}) {
  return showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (ctx) => _PatchUpdateDialog(
      updateService: updateService,
      initialResult: initialResult,
    ),
  );
}

class _PatchUpdateDialog extends StatefulWidget {
  final UpdateService updateService;
  final UpdateCheckResult initialResult;

  const _PatchUpdateDialog({
    required this.updateService,
    required this.initialResult,
  });

  @override
  State<_PatchUpdateDialog> createState() => _PatchUpdateDialogState();
}

class _PatchUpdateDialogState extends State<_PatchUpdateDialog> {
  late UpdateStatus _status;
  int? _nextPatchNumber;
  bool _isDownloading = false;
  bool _isRestarting = false;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _status = widget.initialResult.status;
    _nextPatchNumber = widget.initialResult.nextPatchNumber;
  }

  Future<void> _downloadPatch() async {
    if (_isDownloading) return;
    setState(() {
      _isDownloading = true;
      _errorMessage = null;
    });

    final result = await widget.updateService.downloadPatch();
    if (!mounted) return;

    if (result.status == UpdateStatus.restartRequired) {
      setState(() {
        _isDownloading = false;
        _status = UpdateStatus.restartRequired;
        _nextPatchNumber = result.nextPatchNumber;
      });
    } else if (result.status == UpdateStatus.upToDate) {
      Navigator.of(context).pop();
    } else {
      setState(() {
        _isDownloading = false;
        _errorMessage = result.errorMessage ?? 'Could not download patch.';
      });
    }
  }

  Future<void> _restartNow() async {
    if (_isRestarting) return;
    setState(() => _isRestarting = true);
    try {
      await widget.updateService.restartApp();
    } finally {
      if (mounted) {
        setState(() => _isRestarting = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isReadyToRestart = _status == UpdateStatus.restartRequired;
    final theme = Theme.of(context);
    final readyMessage = _nextPatchNumber != null
        ? 'Patch #$_nextPatchNumber has been downloaded. Restart BudgetKo to apply it (if the app closes, reopen it).'
        : 'A new update patch has been downloaded. Restart BudgetKo to apply it (if the app closes, reopen it).';

    return AlertDialog(
      title: Text(
        isReadyToRestart ? 'Update Ready' : 'Patch Update Available',
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            isReadyToRestart
                ? readyMessage
                : 'A new update patch is available for BudgetKo. Download it now and restart to apply.',
          ),
          if (_isDownloading) ...[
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
          if (_errorMessage != null) ...[
            const SizedBox(height: 12),
            Text(
              _errorMessage!,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.error,
              ),
            ),
          ],
        ],
      ),
      actions: [
        TextButton(
          onPressed: (_isDownloading || _isRestarting)
              ? null
              : () => Navigator.of(context).pop(),
          child: const Text('Later'),
        ),
        if (isReadyToRestart)
          FilledButton.icon(
            onPressed: _isRestarting ? null : _restartNow,
            icon: const Icon(Icons.autorenew, size: 18),
            label: const Text('Restart Now'),
          )
        else
          FilledButton.icon(
            onPressed: _isDownloading ? null : _downloadPatch,
            icon: const Icon(Icons.bolt_rounded, size: 18),
            label: Text(_errorMessage != null ? 'Retry' : 'Download Patch'),
          ),
      ],
    );
  }
}
