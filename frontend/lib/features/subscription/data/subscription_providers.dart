import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'subscription_models.dart';
import 'subscription_repository.dart';

/// The outlet whose toggles the features table shows. Null means the session's outlet.
final subscriptionOutletProvider = StateProvider.autoDispose<String?>((ref) => null);

/// `GET /subscription` for one outlet id (null = the session's outlet).
final subscriptionViewProvider = FutureProvider.autoDispose.family<SubscriptionView, String?>(
  (ref, outletId) => ref.watch(subscriptionRepositoryProvider).subscription(outletId: outletId),
);

final subscriptionInvoicesProvider = FutureProvider.autoDispose<List<SaasInvoiceRow>>(
  (ref) => ref.watch(subscriptionRepositoryProvider).invoices(),
);
