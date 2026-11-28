import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/group_wallet_provider.dart';
import '../providers/ledger_provider.dart';
import '../providers/notification_provider.dart';
import '../theme/app_theme.dart';

class NotificationBell extends StatelessWidget {
  const NotificationBell({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Consumer<NotificationProvider>(
      builder: (context, provider, child) {
        final unreadCount = provider.unreadNotifications.length;

        return Stack(
          alignment: Alignment.center,
          children: [
            IconButton(
              icon: const Icon(Icons.notifications_outlined, size: 21),
              onPressed: () {
                provider.checkLedgerWarnings(context.read<LedgerProvider>());
                try {
                  final groupWallet = context.read<GroupWalletProvider>();
                  groupWallet.fetchDeleteVotes().then((_) {
                    provider.syncGroupWalletDeleteVotes(groupWallet);
                  });
                  provider.syncGroupWalletDeleteVotes(groupWallet);
                } on ProviderNotFoundException {
                  // GroupWalletProvider not mounted in isolated tests
                }
                Scaffold.of(context).openEndDrawer();
              },
              tooltip: 'Notifications',
            ),
            if (unreadCount > 0)
              Positioned(
                right: 7,
                top: 7,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 5,
                    vertical: 1.5,
                  ),
                  decoration: BoxDecoration(
                    color: AppTheme.expenseColor(theme.brightness),
                    borderRadius: BorderRadius.circular(AppTheme.pillRadius),
                  ),
                  constraints: const BoxConstraints(
                    minWidth: 17,
                    minHeight: 17,
                  ),
                  child: Text(
                    unreadCount > 99 ? '99+' : unreadCount.toString(),
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      height: 1.2,
                    ),
                    textAlign: TextAlign.center,
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}
