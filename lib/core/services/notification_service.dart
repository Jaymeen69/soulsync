import 'dart:convert';
import 'dart:io';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:http/http.dart' as http;
import '../config/api_config.dart';

/// Top-level background handler required by Firebase Messaging.
@pragma('vm:entry-point')
Future<void> soulsyncFcmBackgroundHandler(RemoteMessage message) async {
  try {
    if (Firebase.apps.isEmpty) {
      await Firebase.initializeApp();
    }
  } catch (_) {}
}

/// Manages Firebase Cloud Messaging (Spark free plan) & local foreground notifications.
class NotificationService {
  NotificationService._();

  static final FlutterLocalNotificationsPlugin _local =
      FlutterLocalNotificationsPlugin();
  static bool _initialized = false;
  static bool _fcmListenersAttached = false;
  static String? _lastRegisteredUserId;
  static void Function(String route)? onNavigateRoute;

  static void _handleNotificationData(Map<String, dynamic> data) {
    final type = (data['type'] ?? '').toString();
    if (type == 'love_pulse' || type == 'pulse') {
      onNavigateRoute?.call('/connect');
    } else if (type == 'chat_message' ||
        type == 'incoming_call' ||
        type == 'missed_call') {
      onNavigateRoute?.call('/chat');
    } else if (type == 'safety_alert' || type == 'sos') {
      onNavigateRoute?.call('/safety');
    }
  }

  /// Double-beat ("lub-dub") heartbeat vibration pattern in milliseconds.
  static final Int64List heartbeatVibrationPattern =
      Int64List.fromList(<int>[0, 140, 90, 220, 420, 140, 90, 220]);

  /// Plays a subtle two-beat heartbeat haptic sequence on supported devices.
  static Future<void> triggerHeartbeatVibration() async {
    try {
      await HapticFeedback.heavyImpact();
      await Future.delayed(const Duration(milliseconds: 140));
      await HapticFeedback.mediumImpact();
      await Future.delayed(const Duration(milliseconds: 360));
      await HapticFeedback.heavyImpact();
      await Future.delayed(const Duration(milliseconds: 140));
      await HapticFeedback.mediumImpact();
    } catch (_) {}
  }

  static const AndroidNotificationChannel _channel = AndroidNotificationChannel(
    'soulsync_alerts',
    'SoulSync Couple Alerts',
    description: 'Messages, Mood Sync, Gifts, Letters, and Safety Alerts',
    importance: Importance.high,
  );

  static final AndroidNotificationChannel _pulseChannel =
      AndroidNotificationChannel(
    'soulsync_love_pulse',
    'Love Pulses & Heartbeat',
    description: 'Real-time Love Pulses with heartbeat vibration',
    importance: Importance.max,
    enableVibration: true,
    vibrationPattern: heartbeatVibrationPattern,
  );

  static Future<void> initializeForUser(String userId) async {
    if (kIsWeb) return;
    try {
      if (!_initialized) {
        const androidInit = AndroidInitializationSettings('@mipmap/ic_launcher');
        const initSettings = InitializationSettings(android: androidInit);
        await _local.initialize(
          initSettings,
          onDidReceiveNotificationResponse: (NotificationResponse resp) {
            final payload = resp.payload;
            if (payload != null && payload.isNotEmpty) {
              try {
                final decoded = jsonDecode(payload);
                if (decoded is Map<String, dynamic>) {
                  _handleNotificationData(decoded);
                }
              } catch (_) {}
            }
          },
        );
        final androidPlugin = _local.resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>();
        await androidPlugin?.createNotificationChannel(_channel);
        await androidPlugin?.createNotificationChannel(_pulseChannel);
        _initialized = true;
      }

      if (Firebase.apps.isEmpty) {
        debugPrint('[SoulSync FCM] Firebase not configured (missing google-services.json).');
        return;
      }

      final fcm = FirebaseMessaging.instance;
      await fcm.requestPermission(alert: true, badge: true, sound: true);
      FirebaseMessaging.onBackgroundMessage(soulsyncFcmBackgroundHandler);

      if (_lastRegisteredUserId != userId) {
        final token = await fcm.getToken();
        if (token != null && token.isNotEmpty) {
          await _uploadToken(userId, token);
          _lastRegisteredUserId = userId;
        }
        fcm.onTokenRefresh.listen((newTok) => _uploadToken(userId, newTok));
      }

      if (!_fcmListenersAttached) {
        _fcmListenersAttached = true;
        FirebaseMessaging.onMessage.listen((RemoteMessage msg) {
          final notif = msg.notification;
          final isPulse = (msg.data['type'] ?? '').toString() == 'love_pulse';
          if (isPulse) {
            triggerHeartbeatVibration();
          }
          if (notif == null && !isPulse) return;
          final ch = isPulse ? _pulseChannel : _channel;
          _local.show(
            notif?.hashCode ?? DateTime.now().millisecondsSinceEpoch,
            notif?.title ?? (msg.data['sender_name'] != null ? '💖 ${msg.data['sender_name']} sent a Love Pulse' : 'SoulSync'),
            notif?.body ?? (msg.data['pulse_type']?.toString() ?? ''),
            NotificationDetails(
              android: AndroidNotificationDetails(
                ch.id,
                ch.name,
                channelDescription: ch.description,
                importance: ch.importance,
                priority: Priority.max,
                enableVibration: true,
                vibrationPattern: isPulse ? heartbeatVibrationPattern : null,
              ),
            ),
            payload: jsonEncode(msg.data),
          );
        });

        FirebaseMessaging.onMessageOpenedApp.listen((RemoteMessage msg) {
          _handleNotificationData(msg.data);
        });

        final initialMsg = await fcm.getInitialMessage();
        if (initialMsg != null) {
          _handleNotificationData(initialMsg.data);
        }
      }
    } catch (e) {
      debugPrint('[SoulSync FCM] Setup skipped: $e');
    }
  }

  static Future<void> _uploadToken(String userId, String token) async {
    try {
      await http
          .post(
            Uri.parse('${ApiConfig.baseUrl}/api/notifications/fcm-token'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({
              'user_id': userId,
              'fcm_token': token,
              'platform': Platform.isAndroid ? 'android' : 'other',
            }),
          )
          .timeout(const Duration(seconds: 20));
    } catch (_) {}
  }

  static Future<void> unregisterForUser(String userId) async {
    _lastRegisteredUserId = null;
    if (kIsWeb) return;
    try {
      await http
          .post(
            Uri.parse('${ApiConfig.baseUrl}/api/notifications/fcm-unregister'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({'user_id': userId}),
          )
          .timeout(const Duration(seconds: 10));
      if (Firebase.apps.isNotEmpty) {
        await FirebaseMessaging.instance.deleteToken();
      }
    } catch (_) {}
  }
}
