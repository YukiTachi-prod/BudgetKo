import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/group_wallet_models.dart';
import '../providers/group_wallet_provider.dart';
import '../providers/notification_provider.dart';
import '../theme/app_theme.dart';
import 'flat_components.dart';

class NotificationDrawer extends StatelessWidget {
  const NotificationDrawer({super.key});

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<NotificationProvider>();
    final notifications = provider.notifications;
    final unreadCount = provider.unreadNotifications.length;
    final theme = Theme.of(context);

    return Drawer(
      child: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 18, 12, 14),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('Notifications', style: theme.textTheme.titleLarge),
                  if (unreadCount > 0)
                    TextButton(
                      onPressed: () {
                        provider.markAllAsRead();
                      },
                      child: const Text('Mark all read'),
                    ),
                ],
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: notifications.isEmpty
                  ? Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          FlatIconBadge(
                            icon: Icons.notifications_none_rounded,
                            color: theme.colorScheme.secondary,
                            size: 48,
                            iconSize: 24,
                            radius: 16,
                          ),
                          const SizedBox(height: 12),
                          Text(
                            'No notifications',
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: theme.colorScheme.secondary,
                            ),
                          ),
                        ],
                      ),
                    )
                  : ListView.separated(
                      padding: const EdgeInsets.all(14),
                      itemCount: notifications.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 10),
                      itemBuilder: (context, index) {
                        final notification = notifications[index];
                        final isRead = notification.isRead;
                        return FlatCard(
                          color: isRead
                              ? AppTheme.surfaceSubtle(
                                  context,
                                ).withValues(alpha: 0.55)
                              : theme.colorScheme.primaryContainer,
                          radius: AppTheme.innerRadius,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 12,
                          ),
                          onTap: () {
                            provider.markAsRead(notification.id);
                            final isDeleteVote =
                                notification.actionType ==
                                    AppNotification
                                        .actionGroupWalletDeleteVote &&
                                notification.actionPayload != null;
                            showDialog(
                              context: context,
                              builder: (ctx) => AlertDialog(
                                title: Text(notification.title),
                                content: Text(notification.message),
                                actions: [
                                  TextButton(
                                    onPressed: () {
                                      provider.closeNotification(
                                        notification.id,
                                      );
                                      Navigator.pop(ctx);
                                    },
                                    child: const Text('Close'),
                                  ),
                                  if (isDeleteVote)
                                    FilledButton(
                                      style: FilledButton.styleFrom(
                                        backgroundColor:
                                            theme.colorScheme.error,
                                        foregroundColor: Colors.white,
                                      ),
                                      onPressed: () async {
                                        final messenger = ScaffoldMessenger.of(
                                          context,
                                        );
                                        final groupWallet = context
                                            .read<GroupWalletProvider>();
                                        final result = await groupWallet
                                            .initiateOrConfirmDeleteVote(
                                              notification.actionPayload!,
                                            );
                                        provider.closeNotification(
                                          notification.id,
                                        );
                                        provider.syncGroupWalletDeleteVotes(
                                          groupWallet,
                                        );
                                        if (ctx.mounted) Navigator.pop(ctx);
                                        if (result ==
                                            VoteDeleteResult.deleted) {
                                          messenger.showSnackBar(
                                            const SnackBar(
                                              content: Text(
                                                'Group wallet removed (2/3 majority reached).',
                                              ),
                                            ),
                                          );
                                        } else if (result ==
                                            VoteDeleteResult.voted) {
                                          messenger.showSnackBar(
                                            const SnackBar(
                                              content: Text(
                                                'Removal vote confirmed. Waiting for 2/3 majority.',
                                              ),
                                            ),
                                          );
                                        } else {
                                          messenger.showSnackBar(
                                            SnackBar(
                                              content: Text(
                                                groupWallet.connectionError ??
                                                    'Could not record vote.',
                                              ),
                                              backgroundColor:
                                                  theme.colorScheme.error,
                                            ),
                                          );
                                        }
                                      },
                                      child: const Text('Confirm Removal'),
                                    ),
                                ],
                              ),
                            );
                          },
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Padding(
                                padding: const EdgeInsets.only(top: 2),
                                child: FlatIconBadge(
                                  icon: Icons.notifications_rounded,
                                  color: isRead
                                      ? theme.colorScheme.secondary
                                      : theme.colorScheme.primary,
                                  size: 32,
                                  iconSize: 16,
                                  radius: 10,
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      notification.title,
                                      style: theme.textTheme.titleSmall
                                          ?.copyWith(
                                            fontWeight: isRead
                                                ? FontWeight.w500
                                                : FontWeight.w700,
                                          ),
                                    ),
                                    const SizedBox(height: 3),
                                    Text(
                                      notification.message,
                                      style: theme.textTheme.bodySmall,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ],
                                ),
                              ),
                              IconButton(
                                icon: const Icon(Icons.close_rounded, size: 16),
                                tooltip: 'Close notification',
                                visualDensity: VisualDensity.compact,
                                onPressed: () {
                                  provider.closeNotification(notification.id);
                                },
                              ),
                            ],
                          ),
                        );
                      },
                    ),
            ),
            if (notifications.isNotEmpty)
              Padding(
                padding: const EdgeInsets.all(12.0),
                child: TextButton(
                  onPressed: () {
                    provider.clearAll();
                  },
                  child: Text(
                    'Clear All',
                    style: TextStyle(color: theme.colorScheme.error),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
