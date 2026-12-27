import '../../../core/api/api_client.dart';
import 'rally_models.dart';

class RallyRepository {
  RallyRepository({required ApiClient api}) : _api = api;

  final ApiClient _api;

  Future<WarOverview> getWarOverview() async {
    final json = await _api.get('/alliance/war');
    return WarOverview.fromJson(json);
  }

  Future<RallyInfo> getRally(int rallyId) async {
    final json = await _api.get('/alliance/rallies/$rallyId');
    return RallyInfo.fromJson(json['rally'] as Map<String, dynamic>);
  }

  Future<RallyInfo> openRally({
    required String targetType,
    required int toX,
    required int toY,
    required int durationMinutes,
    required List<Map<String, dynamic>> troops,
    String formation = 'balanced',
    int? heroId,
  }) async {
    final json = await _api.post('/alliance/rallies', {
      'target_type': targetType,
      'to_x': toX,
      'to_y': toY,
      'duration_minutes': durationMinutes,
      'troops': troops,
      'formation': formation,
      if (heroId != null) 'hero_id': heroId,
    });
    return RallyInfo.fromJson(json['rally'] as Map<String, dynamic>);
  }

  Future<RallyJoinPreview> previewJoin({
    required int rallyId,
    required List<Map<String, dynamic>> troops,
  }) async {
    final json = await _api.post('/alliance/rallies/$rallyId/preview', {
      'troops': troops,
    });
    return RallyJoinPreview.fromJson(json);
  }

  Future<RallyInfo> joinRally({
    required int rallyId,
    required List<Map<String, dynamic>> troops,
  }) async {
    final json = await _api.post('/alliance/rallies/$rallyId/join', {
      'troops': troops,
    });
    return RallyInfo.fromJson(json['rally'] as Map<String, dynamic>);
  }

  Future<RallyInfo> withdraw(int rallyId) async {
    final json = await _api.post('/alliance/rallies/$rallyId/withdraw');
    return RallyInfo.fromJson(json['rally'] as Map<String, dynamic>);
  }

  Future<RallyInfo> kick(int rallyId, int participantId) async {
    final json =
        await _api.post('/alliance/rallies/$rallyId/kick/$participantId');
    return RallyInfo.fromJson(json['rally'] as Map<String, dynamic>);
  }

  Future<RallyInfo> cancel(int rallyId) async {
    final json = await _api.post('/alliance/rallies/$rallyId/cancel');
    return RallyInfo.fromJson(json['rally'] as Map<String, dynamic>);
  }
}
