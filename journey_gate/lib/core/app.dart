import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'api.dart';

/// Brand palette taken from the Journey Gate logo.
class C {
  static const navy = Color(0xFF1D3F65);
  static const navyDark = Color(0xFF142D49);
  static const blue = Color(0xFF5C92C1);
  static const gold = Color(0xFFA3915F);
  static const goldSoft = Color(0xFFF6F1E4);
  static const blueSoft = Color(0xFFEAF2F9);
  static const bg = Color(0xFFF3F5F8);
  static const ink = Color(0xFF14263B);
  static const muted = Color(0xFF6C7B8D);
  static const line = Color(0xFFE2E7ED);
  static const green = Color(0xFF2E8B62);
  static const red = Color(0xFFC0473F);
}

/// Contact details of the agency. The admin panel overrides them; these are
/// the values used until the server has been reached once.
class AppConfig {
  /// Where the phone app finds the server. The web app uses its own address.
  static const apiBase = 'https://red-thunder-b9ee.fbgfft.workers.dev';
  static String get whatsapp => app.contact['whatsapp'] ?? '9647700000000';
  static String get phone => app.contact['phone'] ?? '+9647700000000';
  static String get email => app.contact['email'] ?? 'info@journeygate.app';
  static const version = '1.0.0';
}

final app = AppState();

/// Values the landing page passes in the web URL, e.g. ?from=BGW&to=IST.
/// Empty on phones, where the app is not opened from a URL.
final Map<String, String> launchParams = Uri.base.queryParameters;

/// A date from [launchParams], ignored when missing, malformed or in the past.
DateTime? launchDate(String key) {
  final d = DateTime.tryParse(launchParams[key] ?? '');
  if (d == null || d.isBefore(dateOnly(DateTime.now()))) return null;
  return dateOnly(d);
}

/// Picks the Arabic or English text for the current language.
String t(String ar, String en) => app.isAr ? ar : en;

ThemeData buildTheme() {
  final base = ThemeData(
    useMaterial3: true,
    fontFamily: 'Tajawal',
    scaffoldBackgroundColor: C.bg,
    colorScheme: ColorScheme.fromSeed(
      seedColor: C.navy,
      primary: C.navy,
      secondary: C.gold,
      surface: Colors.white,
    ),
  );
  return base.copyWith(
    textTheme: base.textTheme.apply(bodyColor: C.ink, displayColor: C.ink),
    appBarTheme: const AppBarTheme(
      backgroundColor: Colors.white,
      foregroundColor: C.ink,
      elevation: 0,
      scrolledUnderElevation: 0.5,
      surfaceTintColor: Colors.white,
      titleTextStyle: TextStyle(
          fontFamily: 'Tajawal',
          fontSize: 18,
          fontWeight: FontWeight.w700,
          color: C.ink),
    ),
    dividerTheme: const DividerThemeData(color: C.line, thickness: 1, space: 1),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.white,
      shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: Colors.white,
      hintStyle: const TextStyle(color: C.muted, fontSize: 14),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: C.line)),
      enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: C.line)),
      focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: C.navy, width: 1.6)),
    ),
  );
}

// ---------------------------------------------------------------- formatting

String money(int v) {
  final s = v.toString();
  final b = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) b.write(',');
    b.write(s[i]);
  }
  return app.isAr ? '$b د.ع' : 'IQD $b';
}

const _monthsAr = [
  'كانون الثاني', 'شباط', 'آذار', 'نيسان', 'أيار', 'حزيران', 'تموز', 'آب',
  'أيلول', 'تشرين الأول', 'تشرين الثاني', 'كانون الأول'
];
const _monthsEn = [
  'January', 'February', 'March', 'April', 'May', 'June', 'July', 'August',
  'September', 'October', 'November', 'December'
];
const _daysAr = [
  'الاثنين', 'الثلاثاء', 'الأربعاء', 'الخميس', 'الجمعة', 'السبت', 'الأحد'
];
const _daysEn = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

String monthName(int m) => app.isAr ? _monthsAr[m - 1] : _monthsEn[m - 1];
String dayName(DateTime d) =>
    app.isAr ? _daysAr[d.weekday - 1] : _daysEn[d.weekday - 1];

/// "الخميس، 31 كانون الأول" / "Thu, 31 December"
String fmtDate(DateTime d) => app.isAr
    ? '${dayName(d)}، ${d.day} ${monthName(d.month)}'
    : '${dayName(d)}, ${d.day} ${monthName(d.month)}';

String fmtShort(DateTime d) => '${d.day}/${d.month.toString().padLeft(2, '0')}';

String fmtTime(DateTime d) =>
    '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';

String fmtDur(int minutes) {
  final h = minutes ~/ 60, m = minutes % 60;
  if (app.isAr) return m == 0 ? '$h س' : '$h س $m د';
  return m == 0 ? '${h}h' : '${h}h ${m}m';
}

DateTime dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

// -------------------------------------------------------------------- models

class Traveler {
  Traveler(
      {required this.id,
      required this.first,
      required this.last,
      required this.passport,
      this.type = 'adult'});
  final String id;
  String first, last, passport, type;

  String get name => '$first $last'.toUpperCase();
  String get typeLabel => switch (type) {
        'child' => t('طفل', 'Child'),
        'infant' => t('رضيع', 'Infant'),
        _ => t('بالغ', 'Adult'),
      };

  Map<String, dynamic> toJson() => {
        'id': id,
        'first': first,
        'last': last,
        'passport': passport,
        'type': type
      };
  static Traveler fromJson(Map<String, dynamic> j) => Traveler(
      id: j['id'],
      first: j['first'],
      last: j['last'],
      passport: j['passport'],
      type: j['type'] ?? 'adult');
}

class Booking {
  Booking(
      {required this.id,
      required this.type,
      required this.title,
      required this.subtitle,
      required this.date,
      required this.amount,
      required this.method,
      required this.lines,
      this.key = '',
      this.synced = false,
      this.status = 'active'});
  final String id, type, title, subtitle, method;

  /// Secret known only to this device and the server; proves the booking is ours.
  final String key;

  /// Whether the server has received this booking.
  bool synced;
  final DateTime date;
  final int amount;
  final List<String> lines;

  /// active (awaiting review), confirmed, issued or canceled.
  String status;

  String get statusLabel => switch (status) {
        'confirmed' => t('مؤكد', 'Confirmed'),
        'issued' => t('تم الإصدار', 'Issued'),
        'canceled' => t('ملغى', 'Canceled'),
        _ => t('قيد المراجعة', 'Under review'),
      };

  /// A booking whose date has passed shows under "past".
  String get bucket {
    if (status == 'canceled') return 'canceled';
    return date.isBefore(dateOnly(DateTime.now())) ? 'past' : 'active';
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'type': type,
        'title': title,
        'subtitle': subtitle,
        'method': method,
        'date': date.toIso8601String(),
        'amount': amount,
        'lines': lines,
        'key': key,
        'synced': synced,
        'status': status
      };
  static Booking fromJson(Map<String, dynamic> j) => Booking(
      id: j['id'],
      type: j['type'],
      title: j['title'],
      subtitle: j['subtitle'],
      method: j['method'],
      date: DateTime.parse(j['date']),
      amount: j['amount'],
      lines: List<String>.from(j['lines']),
      key: j['key'] ?? '',
      synced: j['synced'] ?? false,
      status: j['status']);
}

class Recent {
  Recent(this.from, this.to, this.date);
  final String from, to;
  final DateTime date;
  Map<String, dynamic> toJson() =>
      {'from': from, 'to': to, 'date': date.toIso8601String()};
  static Recent fromJson(Map<String, dynamic> j) =>
      Recent(j['from'], j['to'], DateTime.parse(j['date']));
}

// --------------------------------------------------------------------- state

class AppState extends ChangeNotifier {
  bool isAr = true;
  String userName = '';
  String userPhone = '';
  List<Traveler> travelers = [];
  List<Booking> bookings = [];
  List<Recent> recents = [];

  /// Contact details last received from the server.
  Map<String, String> contact = {};
  SharedPreferences? _p;

  Future<void> load() async {
    try {
      _p = await SharedPreferences.getInstance();
      final raw = _p!.getString('jg_state');
      if (raw == null) return;
      final j = jsonDecode(raw) as Map<String, dynamic>;
      isAr = j['isAr'] ?? true;
      userName = j['userName'] ?? '';
      userPhone = j['userPhone'] ?? '';
      travelers = [for (final x in j['travelers'] ?? []) Traveler.fromJson(x)];
      bookings = [for (final x in j['bookings'] ?? []) Booking.fromJson(x)];
      recents = [for (final x in j['recents'] ?? []) Recent.fromJson(x)];
      contact = Map<String, String>.from(j['contact'] ?? {});
    } catch (_) {
      // Unreadable saved state: start clean rather than crash on launch.
    }
  }

  void save() {
    notifyListeners();
    _p?.setString(
        'jg_state',
        jsonEncode({
          'isAr': isAr,
          'userName': userName,
          'userPhone': userPhone,
          'travelers': travelers,
          'bookings': bookings,
          'recents': recents,
          'contact': contact,
        }));
  }

  bool _syncing = false;

  /// Sends bookings the server has not received yet and picks up the status
  /// the agency set for each one. Safe to call often; does nothing offline.
  Future<void> sync() async {
    if (_syncing) return;
    _syncing = true;
    try {
      final cfg = await Api.config();
      if (cfg == null) return;
      contact = {for (final e in cfg.entries) e.key: '${e.value}'};
      final mine = bookings.where((b) => b.key.isNotEmpty).toList();
      for (final b in mine.where((b) => !b.synced)) {
        b.synced = await Api.sendBooking(b);
        // A booking canceled while offline is canceled on the server too.
        if (b.synced && b.status == 'canceled') await Api.cancel(b);
      }
      final st = await Api.statuses(mine.where((b) => b.synced).toList());
      for (final b in mine) {
        final s = st?[b.id];
        if (s is String && b.status != 'canceled') b.status = s;
      }
      save();
    } finally {
      _syncing = false;
    }
  }

  void cancelBooking(Booking b) {
    b.status = 'canceled';
    save();
    if (b.synced) Api.cancel(b);
  }

  void setLang(bool ar) {
    isAr = ar;
    save();
  }

  void addRecent(Recent r) {
    recents.removeWhere((x) => x.from == r.from && x.to == r.to);
    recents.insert(0, r);
    if (recents.length > 5) recents.removeLast();
    save();
  }

  void addBooking(Booking b) {
    bookings.insert(0, b);
    save();
    sync();
  }
}
