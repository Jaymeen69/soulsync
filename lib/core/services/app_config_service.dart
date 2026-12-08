import 'dart:convert';
import 'package:http/http.dart' as http;
import '../../features/auth/presentation/providers/auth_provider.dart';

/// Synchronizes remote feature flags, game catalog, gift catalog, and app settings from /api/app-config.
class AppConfigService {
  AppConfigService._();
  static final AppConfigService instance = AppConfigService._();

  Map<String, dynamic> _features = {};
  Map<String, dynamic> _settings = {};
  List<Map<String, dynamic>> _games = [];
  List<Map<String, dynamic>> _gifts = [];
  DateTime? _lastFetch;

  Map<String, dynamic> get settings => _settings;
  List<Map<String, dynamic>> get games => _games;
  List<Map<String, dynamic>> get gifts => _gifts;

  Future<void> sync({bool force = false}) async {
    if (!force && _lastFetch != null && DateTime.now().difference(_lastFetch!).inSeconds < 45) {
      return;
    }
    try {
      final res = await http
          .get(Uri.parse('${AuthNotifier.apiBaseUrl}/api/app-config'))
          .timeout(const Duration(seconds: 12));
      if (res.statusCode == 200) {
        final d = jsonDecode(res.body) as Map<String, dynamic>;
        _features = (d['features'] as Map<String, dynamic>?) ?? {};
        _settings = (d['settings'] as Map<String, dynamic>?) ?? {};
        _games = (d['games'] as List<dynamic>? ?? []).cast<Map<String, dynamic>>();
        _gifts = (d['gifts'] as List<dynamic>? ?? []).cast<Map<String, dynamic>>();
        _lastFetch = DateTime.now();
      }
    } catch (_) {}
  }

  bool isFeatureEnabled(String key) {
    final general = (_settings['general'] as Map<String, dynamic>?) ?? {};
    if (general['maintenance_mode'] == true) return false;
    final f = _features[key] as Map<String, dynamic>?;
    if (f == null) return true;
    return f['enabled'] != false && f['maintenance_mode'] != true;
  }

  String unavailableMessage(String key) {
    final general = (_settings['general'] as Map<String, dynamic>?) ?? {};
    if (general['maintenance_mode'] == true) {
      return (general['maintenance_message'] ?? 'App is under maintenance.').toString();
    }
    final f = _features[key] as Map<String, dynamic>?;
    return (f?['unavailable_message'] ?? 'This feature is temporarily unavailable.').toString();
  }

  bool isGameEnabled(String gameId) {
    if (_games.isEmpty) return true;
    return _games.any((g) => g['id'] == gameId && g['enabled'] != false);
  }
}
