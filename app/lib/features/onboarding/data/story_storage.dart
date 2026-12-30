import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../../city/data/city.dart';

/// Persists whether the player has already seen the one-time opening story.
abstract class StoryStorage {
  Future<bool> hasSeen();
  Future<void> markSeen();
}

/// Device-backed storage using [FlutterSecureStorage].
///
/// Falls back to `true` if platform storage is unavailable (e.g. headless widget tests)
/// so existing test suites that mount `CityPage` directly are not unexpectedly blocked.
class DeviceStoryStorage implements StoryStorage {
  const DeviceStoryStorage([this._storage = const FlutterSecureStorage()]);

  static const _key = 'opening_story_seen_v1';
  final FlutterSecureStorage _storage;

  @override
  Future<bool> hasSeen() async {
    try {
      final raw = await _storage.read(key: _key);
      return raw == '1';
    } catch (_) {
      return true;
    }
  }

  @override
  Future<void> markSeen() async {
    try {
      await _storage.write(key: _key, value: '1');
    } catch (_) {
      // Best-effort persistence.
    }
  }
}

/// In-memory implementation for deterministic tests.
class MemoryStoryStorage implements StoryStorage {
  MemoryStoryStorage({bool seen = false}) : _seen = seen;

  bool _seen;

  @override
  Future<bool> hasSeen() async => _seen;

  @override
  Future<void> markSeen() async => _seen = true;
}

/// True only for a brand-new player who has not progressed past Palace 1 or claimed any tutorial step.
/// Existing players never see the opening story.
bool isBrandNewCityForStory(City city) {
  if (city.palaceLevel > 1) return false;
  final tut = city.tutorial;
  if (tut == null) return false;
  final active = (tut['active'] as bool?) ?? false;
  if (!active) return false;
  final claimed = (tut['claimed_count'] as num?)?.toInt() ?? 0;
  return claimed == 0;
}
