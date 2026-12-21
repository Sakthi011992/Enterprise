import 'package:flutter/material.dart';

import '../../../core/config/app_config.dart';

/// Lets a tester point the app at a backend without rebuilding it, for example
/// http://192.168.1.20:3000/api/v1 for a PC on the same Wi-Fi.
Future<void> showServerAddressDialog(BuildContext context, {VoidCallback? onSaved}) async {
  final controller = TextEditingController(text: AppConfig.apiBaseUrl);
  final saved = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Server address'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('The API address, ending in /api/v1.'),
          const SizedBox(height: 12),
          TextField(
            controller: controller,
            keyboardType: TextInputType.url,
            autocorrect: false,
            decoration: const InputDecoration(
              hintText: 'http://192.168.1.20:3000/api/v1',
              border: OutlineInputBorder(),
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () {
            controller.text = AppConfig.defaultApiBaseUrl;
          },
          child: const Text('Reset'),
        ),
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Save')),
      ],
    ),
  );
  if (saved != true) return;
  final text = AppConfig.normalizeApiBaseUrl(controller.text);
  await AppConfig.saveApiBaseUrl(text == AppConfig.defaultApiBaseUrl ? null : text);
  if (!context.mounted) return;
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(content: Text('Saved. Signing in now uses ${AppConfig.apiBaseUrl}')),
  );
  onSaved?.call();
}
