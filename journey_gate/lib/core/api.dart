import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../data/tours.dart';
import 'app.dart';

/// The answer to a call: [data] on success, otherwise [status] (0 when the
/// server could not be reached) and the server's [error] code.
class Res {
  const Res(this.status, this.data, this.error);
  final int status;
  final Map<String, dynamic>? data;
  final String? error;
  bool get ok => status == 200 && data != null;
}

/// Talks to the Journey Gate server (the Cloudflare Worker in src/worker.js).
/// Nothing here throws: the app keeps working offline and tries again later.
class Api {
  /// The web app calls the site it was loaded from; phones call [AppConfig.apiBase].
  static String get base => kIsWeb ? Uri.base.origin : AppConfig.apiBase;

  static Future<Res> call(String path,
      {Map<String, dynamic>? body, String method = 'GET'}) async {
    try {
      final uri = Uri.parse('$base/api$path');
      final headers = {
        'Content-Type': 'application/json',
        if (app.token.isNotEmpty) 'Authorization': 'Bearer ${app.token}',
      };
      final r = await (switch (method) {
        'GET' => http.get(uri, headers: headers),
        'PUT' => http.put(uri, headers: headers, body: jsonEncode(body ?? {})),
        _ => http.post(uri, headers: headers, body: jsonEncode(body ?? {})),
      })
          .timeout(const Duration(seconds: 25));
      Map<String, dynamic>? data;
      try {
        data = jsonDecode(utf8.decode(r.bodyBytes)) as Map<String, dynamic>;
      } catch (_) {}
      return Res(r.statusCode, r.statusCode == 200 ? data : null,
          data?['error'] as String?);
    } catch (_) {
      return const Res(0, null, null);
    }
  }

  static Future<Map<String, dynamic>?> _post(String path, Map<String, dynamic> body) async =>
      (await call(path, body: body, method: 'POST')).data;

  static Future<Map<String, dynamic>?> config() async => (await call('/config')).data;

  /// The tours on offer; null when the server is unreachable.
  static Future<List<Tour>?> tours() async {
    final list = (await call('/tours')).data?['tours'];
    if (list is! List) return null;
    return [for (final x in list) Tour(Map<String, dynamic>.from(x))];
  }

  /// Discount percent for [code]; null when the server is unreachable.
  static Future<int?> discount(String code) async =>
      (await _post('/discount', {'code': code}))?['percent'] as int?;

  static Future<bool> sendBooking(Booking b) async =>
      await _post('/bookings', {
        ...b.toJson(),
        'name': app.userName,
        'phone': app.userPhone,
      }) !=
      null;

  static Future<bool> cancel(Booking b) async =>
      await _post('/bookings/cancel', {'id': b.id, 'key': b.key}) != null;

  static Future<Map<String, dynamic>?> status(List<Booking> list) => _post(
      '/bookings/status', {
    'items': [
      for (final b in list) {'id': b.id, 'key': b.key}
    ]
  });

  /// The printable invoice of [b]; the page saves it as a PDF.
  static Uri invoiceUrl(Booking b) => Uri.parse(
      '$base/invoice/?id=${b.id}&key=${Uri.encodeQueryComponent(b.key)}');

  /// A page of the website, e.g. '/terms/'.
  static Uri page(String path) => Uri.parse('$base$path');

  /// Link that downloads the ticket PDF of [b].
  static Uri ticketUrl(Booking b) => Uri.parse(
      '$base/api/bookings/${b.id}/ticket?key=${Uri.encodeQueryComponent(b.key)}');

  // ------------------------------------------------------------------ sign in

  static Future<Res> sendCode(String phone) =>
      call('/auth/otp', body: {'phone': phone}, method: 'POST');

  static Future<Res> verify(String phone, String code) => call('/auth/verify',
      body: {'phone': phone, 'code': code, 'name': app.userName},
      method: 'POST');

  static Future<void> logout() => call('/auth/logout', method: 'POST');

  static Future<Res> myBookings() => call('/me/bookings');

  static Future<void> claim(List<Booking> list) => call('/me/claim', method: 'POST', body: {
        'items': [
          for (final b in list) {'id': b.id, 'key': b.key}
        ]
      });

  static Future<Res> travelers(List<Traveler> list, List<String> removed) =>
      call('/me/travelers',
          method: 'PUT', body: {'travelers': list, 'removed': removed});

  // ------------------------------------------------------------------ support

  /// Messages of this device's conversation after message [after]. With
  /// [peek] the replies stay unread and the answer carries their count.
  static Future<Res> support({int after = 0, bool peek = false}) => call(
      '/support?chat=${app.chatId}&key=${app.chatKey}&after=$after${peek ? '&peek=1' : ''}');

  static Future<Res> sendSupport(String text, int after) =>
      call('/support', method: 'POST', body: {
        'chat': app.chatId,
        'key': app.chatKey,
        'text': text,
        'after': after,
        'name': app.userName,
        'phone': app.userPhone,
      });

  static Future<void> saveName(String name) =>
      call('/me', method: 'PUT', body: {'name': name});

  // ------------------------------------------------------------------ flights

  /// Live offers for one leg, or null when the server has no live prices (or
  /// cannot be reached) and the app should use its sample fares.
  static Future<List<dynamic>?> flights(
      {required String from,
      required String to,
      required DateTime date,
      required int adults,
      required int children,
      required int infants,
      required int cabin}) async {
    final d =
        '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';
    final r = await call(
        '/flights?from=$from&to=$to&date=$d&adults=$adults&children=$children&infants=$infants&cabin=$cabin');
    if (r.data?['source'] != 'live') return null;
    return r.data!['flights'] as List<dynamic>;
  }
}
