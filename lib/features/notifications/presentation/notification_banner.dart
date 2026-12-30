import 'package:flutter/material.dart';

class NotificationBanner extends StatelessWidget {
  const NotificationBanner({
    super.key,
    required this.open,
    required this.dismiss,
  });
  final VoidCallback open;
  final VoidCallback dismiss;

  @override
  Widget build(BuildContext context) => Material(
    color: Theme.of(context).colorScheme.primaryContainer,
    child: Row(
      children: [
        Expanded(
          child: ListTile(
            dense: true,
            leading: const Icon(Icons.notifications_outlined),
            title: const Text('You have a new update.'),
            subtitle: const Text('Tap to view the date.'),
            onTap: open,
          ),
        ),
        IconButton(
          tooltip: 'Dismiss update',
          icon: const Icon(Icons.close),
          onPressed: dismiss,
        ),
      ],
    ),
  );
}
