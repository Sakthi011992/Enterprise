import 'package:flutter/material.dart';

import '../../../core/ui/ui.dart';
import 'online_l10n.dart';

/// Where a product or a modifier group can show, in display order (PLAN 2.1).
const productChannelKeys = ['POS', 'QR', 'KIOSK', 'DELIVERY'];

/// What a new product shows on until someone says otherwise.
const defaultProductChannels = ['POS', 'QR', 'KIOSK'];

/// The channels in display order, without duplicates or unknown names.
List<String> orderedChannels(Iterable<String> channels) => [
      for (final k in productChannelKeys)
        if (channels.contains(k)) k,
    ];

/// The `channels` and `foodType` part of a product save (PATCH /products/:id). A blank food type is sent as null.
Map<String, dynamic> productChannelsPayload(Iterable<String> channels, String? foodType) => {
      'channels': orderedChannels(channels),
      'foodType': (foodType == null || foodType.isEmpty) ? null : foodType,
    };

String _channelLabel(BuildContext context, String key) {
  final l = context.onlL10n;
  return switch (key) {
    'POS' => l.onl_channel_pos,
    'QR' => l.onl_channel_qr,
    'KIOSK' => l.onl_channel_kiosk,
    _ => l.onl_channel_delivery,
  };
}

/// Four checkboxes: POS, QR menu, Kiosk, Delivery apps. Keys: `<keyPrefix>-POS` and so on.
class ChannelChecks extends StatelessWidget {
  const ChannelChecks({super.key, required this.keyPrefix, required this.selected, required this.enabled, required this.onChanged});

  final String keyPrefix;
  final Set<String> selected;
  final bool enabled;
  final ValueChanged<Set<String>> onChanged;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 8,
      runSpacing: 4,
      children: [
        for (final k in productChannelKeys)
          SizedBox(
            width: 190,
            child: Material(
              type: MaterialType.transparency,
              child: CheckboxListTile(
                key: ValueKey('$keyPrefix-$k'),
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                dense: true,
                title: Text(_channelLabel(context, k)),
                value: selected.contains(k),
                onChanged: enabled
                    ? (v) {
                        final next = {...selected};
                        if (v == true) {
                          next.add(k);
                        } else {
                          next.remove(k);
                        }
                        onChanged(next);
                      }
                    : null,
              ),
            ),
          ),
      ],
    );
  }
}

/// The "Channels" group of the product editor: where the product is sold and its food type.
class ProductChannelsCard extends StatelessWidget {
  const ProductChannelsCard({
    super.key,
    required this.channels,
    required this.foodType,
    required this.canEdit,
    required this.onChannelsChanged,
    required this.onFoodTypeChanged,
  });

  final Set<String> channels;

  /// `VEG`, `NON_VEG`, `EGG`, or null for not set.
  final String? foodType;
  final bool canEdit;
  final ValueChanged<Set<String>> onChannelsChanged;
  final ValueChanged<String?> onFoodTypeChanged;

  @override
  Widget build(BuildContext context) {
    final l = context.onlL10n;
    final t = context.tokens;
    return AppCard(
      key: const ValueKey('onl-pe-card'),
      title: l.onl_pe_title,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(l.onl_pe_hint, style: TextStyle(color: t.color.content.secondary)),
          SizedBox(height: t.spacing.sm),
          ChannelChecks(keyPrefix: 'onl-pe-ch', selected: channels, enabled: canEdit, onChanged: onChannelsChanged),
          SizedBox(height: t.spacing.md),
          AppSelect<String>(
            key: const ValueKey('onl-pe-food-type'),
            label: l.onl_pe_food_type,
            value: foodType ?? '',
            items: [
              AppSelectItem('', l.onl_food_none),
              AppSelectItem('VEG', l.onl_food_veg),
              AppSelectItem('NON_VEG', l.onl_food_non_veg),
              AppSelectItem('EGG', l.onl_food_egg),
            ],
            onChanged: canEdit ? (v) => onFoodTypeChanged((v == null || v.isEmpty) ? null : v) : (_) {},
          ),
          if (channels.contains('DELIVERY') && foodType == null)
            Padding(
              padding: EdgeInsets.only(top: t.spacing.xs),
              child: Text(l.onl_pe_food_type_hint, key: const ValueKey('onl-pe-food-type-hint'), style: TextStyle(color: t.color.content.secondary)),
            ),
        ],
      ),
    );
  }
}
