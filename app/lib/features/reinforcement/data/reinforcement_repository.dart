import '../../../core/api/api_client.dart';
import 'reinforcement_models.dart';

/// Dedicated repository for ally reinforcement actions and public alliance profile cards (Batch 20a).
class ReinforcementRepository {
  ReinforcementRepository({required ApiClient api}) : _api = api;

  final ApiClient _api;

  Future<ReinforcementOverview> fetchOverview() async {
    final data = await _api.get('/alliance/reinforcements');
    return ReinforcementOverview.fromJson(
      (data['reinforcements'] as Map<String, dynamic>?) ?? const {},
    );
  }

  Future<ReinforcementTargetInfo> fetchTargetCapacity(int cityId) async {
    final data = await _api.get('/alliance/reinforcements/target/$cityId');
    return ReinforcementTargetInfo.fromJson(
      (data['target'] as Map<String, dynamic>?) ?? const {},
    );
  }

  Future<ReinforcementOverview> sendReinforcement({
    required int targetCityId,
    required List<Map<String, dynamic>> troops,
    String? requestId,
  }) async {
    final data = await _api.post('/alliance/reinforcements/send', {
      'target_city_id': targetCityId,
      'troops': troops,
      if (requestId != null) 'request_id': requestId,
    });
    return ReinforcementOverview.fromJson(
      (data['reinforcements'] as Map<String, dynamic>?) ?? const {},
    );
  }

  Future<ReinforcementOverview> withdraw(int marchId) async {
    final data =
        await _api.post('/alliance/reinforcements/$marchId/withdraw');
    return ReinforcementOverview.fromJson(
      (data['reinforcements'] as Map<String, dynamic>?) ?? const {},
    );
  }

  Future<ReinforcementOverview> sendBack(int marchId) async {
    final data =
        await _api.post('/alliance/reinforcements/$marchId/send-back');
    return ReinforcementOverview.fromJson(
      (data['reinforcements'] as Map<String, dynamic>?) ?? const {},
    );
  }

  Future<AlliancePublicProfile> fetchPublicAlliance(int allianceId) async {
    final data = await _api.get('/alliances/$allianceId');
    return AlliancePublicProfile.fromJson(
      (data['alliance'] as Map<String, dynamic>?) ?? const {},
    );
  }

  Future<String> joinAlliance(int allianceId) async {
    final data = await _api.post('/alliances/$allianceId/join');
    final joinRes = (data['join_result'] as Map<String, dynamic>?) ?? const {};
    return (joinRes['status'] as String?) ?? 'joined';
  }
}
