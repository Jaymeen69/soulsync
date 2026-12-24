import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

/// Centralized error sanitizer and retry helper for SoulSync network calls.
/// Ensures raw technical exceptions, IPs, ports, and endpoints are never shown to users.
class ApiErrorHandler {
  ApiErrorHandler._();

  /// Safely decodes a JSON object response; throws a clean user-friendly error on HTML/plain-text errors.
  static Map<String, dynamic> decodeJsonMap(http.Response res) {
    final trimmed = res.body.trim();
    if (trimmed.isEmpty) {
      if (res.statusCode == 401) {
        throw Exception(sessionExpiredMsg);
      }
      if (res.statusCode == 408 || res.statusCode == 504) {
        throw Exception(timeoutMsg);
      }
      if (res.statusCode >= 500 || res.statusCode == 404) {
        throw Exception(serverUnavailableMsg);
      }
      return <String, dynamic>{};
    }
    try {
      final decoded = jsonDecode(trimmed);
      if (decoded is Map<String, dynamic>) {
        return decoded;
      }
      throw Exception(serverUnavailableMsg);
    } on FormatException {
      if (kDebugMode) {
        debugPrint('[SoulSync API] Non-JSON HTTP ${res.statusCode} response received.');
      }
      if (res.statusCode == 401) {
        throw Exception(sessionExpiredMsg);
      }
      if (res.statusCode == 408 || res.statusCode == 504) {
        throw Exception(timeoutMsg);
      }
      throw Exception(serverUnavailableMsg);
    }
  }

  static const String noInternetMsg =
      'No internet connection. Check your connection and try again.';
  static const String serverUnavailableMsg =
      'Our server is currently unavailable. Please try again shortly.';
  static const String databaseUnavailableMsg =
      'Our service is temporarily unavailable. Please try again later.';
  static const String sessionExpiredMsg =
      'Your session has expired. Please sign in again.';
  static const String timeoutMsg =
      'Request timed out. Please try again.';
  static const String googleAuthFailedMsg =
      'Google sign-in failed. Please try again.';
  static const String googleConfigErrorMsg =
      'Sign-in is temporarily unavailable. Please contact support if the issue continues.';
  static const String invalidCredentialsMsg =
      'Incorrect email or password.';
  static const String accountExistsMsg =
      'An account with this email already exists.';
  static const String otpSendFailedMsg =
      "We couldn't send your verification code. Please try again.";
  static const String invalidOtpMsg =
      'The verification code is incorrect.';
  static const String expiredOtpMsg =
      'Your OTP has expired. Request a new OTP.';

  /// Converts any exception or raw error string into a safe, user-friendly message.
  static String friendlyMessage(Object error, {String? fallback}) {
    final raw = error.toString().replaceFirst('Exception: ', '').trim();
    final lower = raw.toLowerCase();

    if (kDebugMode) {
      debugPrint('[SoulSync API Error] ${raw.replaceAll(RegExp(r'https?://[^\s]+'), '[REDACTED_URL]')}');
    }

    if (error is TimeoutException || lower.contains('timeoutexception') || lower.contains('timed out')) {
      return timeoutMsg;
    }

    if (lower.contains('failed host lookup') ||
        lower.contains('network is unreachable') ||
        lower.contains('no address associated') ||
        lower.contains('software caused connection abort')) {
      return noInternetMsg;
    }

    if (lower.contains('google sign-in was cancelled') || lower.contains('cancelled')) {
      return 'Google sign-in was cancelled.';
    }

    if (lower.contains('missing id token') ||
        lower.contains('not configured for this build') ||
        lower.contains('apiexception: 10') ||
        lower.contains('developer_error') ||
        lower.contains('sign_in_failed') ||
        lower.contains('12500')) {
      return googleConfigErrorMsg;
    }

    if (lower.contains('google sign-in failed') || lower.contains('google auth')) {
      return googleAuthFailedMsg;
    }

    if (lower.contains('incorrect email') ||
        lower.contains('incorrect password') ||
        lower.contains('invalid credentials') ||
        lower.contains('invalid email or password')) {
      return invalidCredentialsMsg;
    }

    if (lower.contains('session expired') ||
        lower.contains('invalid or expired session')) {
      return sessionExpiredMsg;
    }

    if (lower.contains('already exists') || lower.contains('already registered')) {
      return accountExistsMsg;
    }

    if (lower.contains('expired') && (lower.contains('otp') || lower.contains('code'))) {
      return expiredOtpMsg;
    }

    if ((lower.contains('incorrect') || lower.contains('invalid')) &&
        (lower.contains('otp') || lower.contains('verification code'))) {
      return invalidOtpMsg;
    }

    if (lower.contains('unable to send') ||
        lower.contains('failed to send') ||
        lower.contains('smtp') ||
        lower.contains('mailer')) {
      return otpSendFailedMsg;
    }

    if (error is SocketException ||
        error is http.ClientException ||
        error is HandshakeException ||
        lower.contains('clientexception') ||
        lower.contains('socketexception') ||
        lower.contains('no route to host') ||
        lower.contains('connection refused') ||
        lower.contains('connection reset') ||
        lower.contains('errno =')) {
      return serverUnavailableMsg;
    }

    // Strip any accidental URLs, IPs, ports, or stack traces from backend/unknown messages.
    if (RegExp(r'(https?://|\d{1,3}\.\d{1,3}\.\d{1,3}\.\d{1,3}|:\d{4,5}|stacktrace|#0\s)').hasMatch(raw)) {
      return fallback ?? serverUnavailableMsg;
    }

    return raw.isEmpty ? (fallback ?? serverUnavailableMsg) : raw;
  }

  /// Retries idempotent GET requests on transient network/5xx errors without duplicating writes.
  static Future<http.Response> getWithRetry(
    Uri uri, {
    Map<String, String>? headers,
    Duration timeout = const Duration(seconds: 15),
    int maxAttempts = 2,
  }) async {
    Object? lastError;
    for (int attempt = 1; attempt <= maxAttempts; attempt++) {
      try {
        final res = await http.get(uri, headers: headers).timeout(timeout);
        if (res.statusCode >= 500 && attempt < maxAttempts) {
          await Future.delayed(Duration(milliseconds: 500 * attempt));
          continue;
        }
        return res;
      } catch (e) {
        lastError = e;
        if (attempt < maxAttempts) {
          await Future.delayed(Duration(milliseconds: 500 * attempt));
        }
      }
    }
    throw Exception(friendlyMessage(lastError ?? serverUnavailableMsg));
  }
}
