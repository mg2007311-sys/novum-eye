import '../../../core/errors/app_failure.dart';
import '../../../core/network/api_client.dart';
import '../domain/usage_summary.dart';

/// Reads the account's usage for the current period.
class UsageApi {
  UsageApi({required ApiClient client}) : _client = client;

  final ApiClient _client;

  Future<UsageSummary> fetch() async {
    final response = await _client.getJson('/v1/usage');
    try {
      return UsageSummary.fromJson(response);
    } on FormatException catch (error) {
      throw AppFailure.fromException(error).withMessage('Usage could not be read right now.');
    }
  }
}
