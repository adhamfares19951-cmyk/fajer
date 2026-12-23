import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'app_strings.dart';

/// Keeps the chosen language on the phone.
abstract class LocaleStorage {
  Future<String?> read();
  Future<void> write(String languageCode);
}

class DeviceLocaleStorage implements LocaleStorage {
  const DeviceLocaleStorage([this._storage = const FlutterSecureStorage()]);

  static const _key = 'language';
  final FlutterSecureStorage _storage;

  @override
  Future<String?> read() => _storage.read(key: _key);

  @override
  Future<void> write(String languageCode) =>
      _storage.write(key: _key, value: languageCode);
}

/// For tests.
class MemoryLocaleStorage implements LocaleStorage {
  MemoryLocaleStorage([this.languageCode]);

  String? languageCode;

  @override
  Future<String?> read() async => languageCode;

  @override
  Future<void> write(String languageCode) async =>
      this.languageCode = languageCode;
}

/// The language of every screen: Arabic until the player picks another one.
class LocaleCubit extends Cubit<Locale> {
  LocaleCubit(this._storage) : super(const Locale('ar'));

  final LocaleStorage _storage;
  bool _picked = false;

  Future<void> restore() async {
    try {
      final saved = await _storage.read();
      if (!isClosed && !_picked && saved != null && _supported(saved)) {
        emit(Locale(saved));
      }
    } catch (_) {
      // No storage: the game stays in Arabic.
    }
  }

  Future<void> choose(String languageCode) async {
    if (!_supported(languageCode)) return;
    _picked = true;
    emit(Locale(languageCode));
    try {
      await _storage.write(languageCode);
    } catch (_) {
      // Not saved: the choice still holds until the app closes.
    }
  }

  static bool _supported(String languageCode) =>
      AppStrings.supportedLocales.any((l) => l.languageCode == languageCode);
}
