import 'dart:async';
import 'dart:convert';
import 'package:http/http.dart' as http;
import '../../features/auth/presentation/providers/auth_provider.dart';

/// Manages real-time user presence heartbeats for the authenticated user.
///
/// The backend marks a user Online only while [online] is true AND the latest
/// heartbeat is within 60 seconds, preventing stale Online status after
/// backgrounding, force-close, or network drops.
class PresenceService {
  PresenceService._();

  static const Duration heartbeatInterval = Duration(seconds: 20);
  static Timer? _timer;
  static bool _isForeground = true;
  static bool _sending = false;

  static void start() {
    _isForeground = true;
    _timer?.cancel();
    sendHeartbeat(online: true);
    _timer = Timer.periodic(heartbeatInterval, (_) {
      if (_isForeground) {
        sendHeartbeat(online: true);
      }
    });
  }

  static void stop({bool sendOffline = false}) {
    _timer?.cancel();
    _timer = null;
    if (sendOffline) {
      sendHeartbeat(online: false);
    }
  }

  static void setForeground(bool isForeground) {
    _isForeground = isForeground;
    if (isForeground) {
      start();
    } else {
      _timer?.cancel();
      _timer = null;
      sendHeartbeat(online: false);
    }
  }

  static Future<void> sendHeartbeat({required bool online}) async {
    if (_sending) return;
    final headers = AuthNotifier.authHeaders();
    final hasAuth = headers.containsKey('Authorization') &&
        (headers['Authorization'] ?? '').length > 8;
    if (!hasAuth) return;

    _sending = true;
    try {
      await http
          .post(
            Uri.parse('${AuthNotifier.apiBaseUrl}/api/presence/heartbeat'),
            headers: headers,
            body: jsonEncode({'online': online}),
          )
          .timeout(const Duration(seconds: 8));
    } catch (_) {
      // Presence is best-effort; backend TTL expires stale Online status.
    } finally {
      _sending = false;
    }
  }
}
