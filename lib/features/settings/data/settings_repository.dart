import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/logging/app_logger.dart';
import '../domain/user_settings.dart';

/// Preferences storage. A corrupt or unreadable value falls back to the
/// defaults instead of blocking the app at start-up.
abstract class SettingsRepository {
  Future<UserSettings> load();

  Future<void> save(UserSettings settings);
}

class PreferencesSettingsRepository implements SettingsRepository {
  PreferencesSettingsRepository({AppLogger? logger}) : _logger = logger ?? AppLogger.instance;

  static const String storageKey = 'novum.settings.v1';

  final AppLogger _logger;

  @override
  Future<UserSettings> load() async {
    try {
      final preferences = await SharedPreferences.getInstance();
      final raw = preferences.getString(storageKey);
      if (raw == null || raw.isEmpty) {
        return const UserSettings();
      }
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) {
        return const UserSettings();
      }
      return UserSettings.fromJson(decoded);
    } on Object catch (error) {
      _logger.warning('Settings could not be read; using defaults', name: 'settings', error: error);
      return const UserSettings();
    }
  }

  @override
  Future<void> save(UserSettings settings) async {
    final preferences = await SharedPreferences.getInstance();
    await preferences.setString(storageKey, jsonEncode(settings.toJson()));
  }
}

class InMemorySettingsRepository implements SettingsRepository {
  InMemorySettingsRepository([UserSettings settings = const UserSettings()]) : _settings = settings;

  UserSettings _settings;

  @override
  Future<UserSettings> load() async => _settings;

  @override
  Future<void> save(UserSettings settings) async {
    _settings = settings;
  }
}
