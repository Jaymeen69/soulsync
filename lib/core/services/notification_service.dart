import 'dart:convert';
import 'dart:io';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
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
  static String? _lastRegisteredUserId;
  static void Function(String route)? onNavigateRoute;

  static void _handleNotificationData(Map<String, dynamic> data) {
    final type = (data['type'] ?? '').toString();
    if (type == 'chat_message' ||
        type == 'incoming_call' ||
        type == 'missed_call') {
      onNavigateRoute?.call('/chat');
    } else if (type == 'safety_alert' || type == 'sos') {
      onNavigateRoute?.call('/safety');
    }
  }

  static const AndroidNotificationChannel _channel = AndroidNotificationChannel(
    'soulsync_alerts',
    'SoulSync Couple Alerts',
    description: 'Messages, Love Pulses, Mood Sync, Gifts, Letters, and Safety Alerts',
    importance: Importance.high,
  );

  static Future<void> initializeForUser(String userId) async {
    if (kIsWeb) return;
    try {
      if (!_initialized) {
        const androidInit = AndroidInitializationSettings('@mipmap/ic_launcher');
        const initSettings = InitializationSettings(android: androidInit);
        await _local.initialize(initSettings);
        final androidPlugin = _local.resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>();
        await androidPlugin?.createNotificationChannel(_channel);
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

      FirebaseMessaging.onMessage.listen((RemoteMessage msg) {
        final notif = msg.notification;
        if (notif == null) return;
        _local.show(
          notif.hashCode,
          notif.title ?? 'SoulSync',
          notif.body ?? '',
          NotificationDetails(
            android: AndroidNotificationDetails(
              _channel.id,
              _channel.name,
              channelDescription: _channel.description,
              importance: Importance.high,
              priority: Priority.high,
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
