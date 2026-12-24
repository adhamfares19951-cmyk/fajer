import 'dart:math';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// A random id for this phone, made once and kept in secure storage.
/// It names the installation only: nothing about the phone or its owner is read.
class DeviceId {
  DeviceId([this._storage = const FlutterSecureStorage()]);

  static const storageKey = 'device_id';
  final FlutterSecureStorage _storage;
  Future<String>? _value;

  /// Always the same value; two callers at once share one read.
  Future<String> read() => _value ??= _load();

  Future<String> _load() async {
    try {
      final saved = await _storage.read(key: storageKey);
      if (saved != null && saved.isNotEmpty) return saved;
      final created = uuidV4();
      await _storage.write(key: storageKey, value: created);
      return created;
    } catch (_) {
      // Storage is not readable now: use a temporary id and try again next time.
      _value = null;
      return uuidV4();
    }
  }

  static String uuidV4([Random? random]) {
    final rng = random ?? Random.secure();
    final bytes = List<int>.generate(16, (_) => rng.nextInt(256));
    bytes[6] = (bytes[6] & 0x0f) | 0x40;
    bytes[8] = (bytes[8] & 0x3f) | 0x80;
    final hex = bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
    return '${hex.substring(0, 8)}-${hex.substring(8, 12)}-'
        '${hex.substring(12, 16)}-${hex.substring(16, 20)}-${hex.substring(20)}';
  }
}
