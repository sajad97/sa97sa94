import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import 'app.dart';

/// Talks to the Journey Gate server (the Cloudflare Worker in src/worker.js).
/// Every call returns null when the server cannot be reached, so the app keeps
/// working offline and tries again later.
class Api {
  /// The web app calls the site it was loaded from; phones call [AppConfig.apiBase].
  static String get _base => kIsWeb ? Uri.base.origin : AppConfig.apiBase;

  static Future<Map<String, dynamic>?> _send(String path,
      [Map<String, dynamic>? body]) async {
    try {
      final uri = Uri.parse('$_base/api$path');
      final r = await (body == null
              ? http.get(uri)
              : http.post(uri,
                  headers: {'Content-Type': 'application/json'},
                  body: jsonEncode(body)))
          .timeout(const Duration(seconds: 12));
      if (r.statusCode != 200) return null;
      return jsonDecode(utf8.decode(r.bodyBytes)) as Map<String, dynamic>;
    } catch (_) {
      return null;
    }
  }

  static Future<Map<String, dynamic>?> config() => _send('/config');

  /// Discount percent for [code]; null when the server is unreachable.
  static Future<int?> discount(String code) async =>
      (await _send('/discount', {'code': code}))?['percent'] as int?;

  static Future<bool> sendBooking(Booking b) async =>
      await _send('/bookings', {
        ...b.toJson(),
        'name': app.userName,
        'phone': app.userPhone,
      }) !=
      null;

  static Future<bool> cancel(Booking b) async =>
      await _send('/bookings/cancel', {'id': b.id, 'key': b.key}) != null;

  static Future<Map<String, dynamic>?> statuses(List<Booking> list) async =>
      (await _send('/bookings/status', {
        'items': [
          for (final b in list) {'id': b.id, 'key': b.key}
        ]
      }))?['statuses'] as Map<String, dynamic>?;
}
