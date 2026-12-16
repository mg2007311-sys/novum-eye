import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers.dart';
import '../data/usage_api.dart';
import '../domain/usage_summary.dart';

final usageApiProvider = Provider<UsageApi>((ref) => UsageApi(client: ref.watch(apiClientProvider)));

/// The account's usage, or null while the backend is not connected.
///
/// Returning null instead of a fabricated figure keeps the screen honest: a
/// demo build says usage is unavailable rather than showing a made-up cost.
final usageProvider = FutureProvider<UsageSummary?>((ref) async {
  final config = ref.watch(appConfigProvider);
  if (config.useMockBackend) {
    return null;
  }
  return ref.watch(usageApiProvider).fetch();
});
