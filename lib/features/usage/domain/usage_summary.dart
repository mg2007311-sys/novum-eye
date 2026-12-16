import 'package:flutter/foundation.dart';

/// What this account has used in the current period.
///
/// Shown so a person can see the cost of the assistant before a bill arrives.
@immutable
class UsageSummary {
  const UsageSummary({
    required this.requests,
    required this.audioSeconds,
    required this.imageCount,
    required this.estimatedCostUsd,
    required this.periodStart,
    required this.periodEnd,
  });

  factory UsageSummary.fromJson(Map<String, dynamic> json) {
    final periodStart = DateTime.tryParse(json['period_start'] as String? ?? '');
    final periodEnd = DateTime.tryParse(json['period_end'] as String? ?? '');
    if (periodStart == null || periodEnd == null) {
      throw const FormatException('Usage period is missing.');
    }
    return UsageSummary(
      requests: (json['requests'] as num?)?.toInt() ?? 0,
      audioSeconds: (json['audio_seconds'] as num?)?.toDouble() ?? 0,
      imageCount: (json['images'] as num?)?.toInt() ?? 0,
      estimatedCostUsd: (json['estimated_cost_usd'] as num?)?.toDouble() ?? 0,
      periodStart: periodStart,
      periodEnd: periodEnd,
    );
  }

  final int requests;
  final double audioSeconds;
  final int imageCount;
  final double estimatedCostUsd;
  final DateTime periodStart;
  final DateTime periodEnd;

  String get costLabel => '\$${estimatedCostUsd.toStringAsFixed(2)}';

  String get audioLabel => '${(audioSeconds / 60).toStringAsFixed(1)} min';
}
