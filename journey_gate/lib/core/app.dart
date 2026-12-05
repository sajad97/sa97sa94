import 'dart:convert';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'api.dart';
import 'notify.dart';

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
  static const apiBase = 'https://journey-gat.fbgfft.workers.dev';
  static String get whatsapp => app.contact['whatsapp'] ?? '9647700000000';
  static String get phone => app.contact['phone'] ?? '+9647700000000';
  static String get email => app.contact['email'] ?? 'info@journeygate.app';
  static const version = '1.1.0';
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
    fontFamily: 'Almarai',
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
          fontFamily: 'Almarai',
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

/// 2026-03-09, the date format the server keeps.
String? ymd(DateTime? d) => d == null
    ? null
    : '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

DateTime? _day(dynamic v) => v is String && v.isNotEmpty ? DateTime.tryParse(v) : null;

class Traveler {
  Traveler(
      {required this.id,
      required this.first,
      required this.last,
      required this.passport,
      this.type = 'adult',
      this.gender = '',
      this.nationality = '',
      this.birth,
      this.expiry,
      this.updated = 0});
  final String id;
  String first, last, passport, type;

  /// 'M', 'F' or '' when not given.
  String gender;
  String nationality;
  DateTime? birth, expiry;

  /// When this traveler was last edited (ms), so the newest copy wins.
  int updated;

  String get name => '$first $last'.toUpperCase();

  bool get expired => expiry != null && expiry!.isBefore(dateOnly(DateTime.now()));

  /// Most countries want the passport valid six months after arrival.
  bool validFor(DateTime travel) =>
      expiry == null || !expiry!.isBefore(travel.add(const Duration(days: 183)));

  /// What the agency needs to issue the ticket.
  Map<String, dynamic> forBooking() => {
        'name': name,
        'type': type,
        'gender': gender,
        'birth': ymd(birth),
        'nationality': nationality,
        'passport': passport,
        'expiry': ymd(expiry),
      };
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
        'type': type,
        'gender': gender,
        'nationality': nationality,
        'birth': ymd(birth),
        'expiry': ymd(expiry),
        'updated': updated,
      };
  static Traveler fromJson(Map<String, dynamic> j) => Traveler(
      id: j['id'],
      first: j['first'],
      last: j['last'],
      passport: j['passport'] ?? '',
      type: j['type'] ?? 'adult',
      gender: j['gender'] ?? '',
      nationality: j['nationality'] ?? '',
      birth: _day(j['birth']),
      expiry: _day(j['expiry']),
      updated: j['updated'] ?? 0);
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
      this.ticket = false,
      this.extra = const {},
      this.tracking = const {},
      this.status = 'active'});
  final String id, type, title, subtitle, method;

  /// Secret known only to this device and the server; proves the booking is ours.
  final String key;

  /// Whether the server has received this booking.
  bool synced;

  /// Whether the agency has attached the ticket PDF.
  bool ticket;

  /// Details for the agency that the customer does not see (e.g. fare offers).
  final Map<String, dynamic> extra;

  /// The flight's status as the agency last set it: state, time, gate, ...
  Map<String, dynamic> tracking;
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
        'ticket': ticket,
        'extra': extra,
        'tracking': tracking,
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
      ticket: j['ticket'] == true || j['ticket'] is Map,
      extra: Map<String, dynamic>.from(j['extra'] ?? {}),
      tracking: Map<String, dynamic>.from(j['tracking'] ?? {}),
      status: j['status']);

  /// "متأخرة · الموعد 14:30 · بوابة B12", or '' before any update.
  String get trackingLabel {
    final tr = tracking;
    final time = DateTime.tryParse('${tr['time'] ?? ''}');
    return [
      flightStateLabel(tr['state']),
      if (time != null) '${t('الموعد', 'Time')} ${fmtShort(time)} ${fmtTime(time)}',
      if ('${tr['terminal'] ?? ''}'.isNotEmpty) '${t('صالة', 'Terminal')} ${tr['terminal']}',
      if ('${tr['gate'] ?? ''}'.isNotEmpty) '${t('بوابة', 'Gate')} ${tr['gate']}',
      if ('${tr['note'] ?? ''}'.isNotEmpty) '${tr['note']}',
    ].where((x) => x.isNotEmpty).join(' · ');
  }
}

String flightStateLabel(dynamic state) => switch (state) {
      'on_time' => t('في موعدها', 'On time'),
      'delayed' => t('متأخرة', 'Delayed'),
      'changed' => t('تغيّر الموعد', 'Time changed'),
      'boarding' => t('بدأ الصعود', 'Boarding'),
      'departed' => t('أقلعت', 'Departed'),
      'landed' => t('هبطت', 'Landed'),
      'canceled' => t('أُلغيت الرحلة', 'Flight canceled'),
      _ => '',
    };

class Recent {
  Recent(this.from, this.to, this.date);
  final String from, to;
  final DateTime date;
  Map<String, dynamic> toJson() =>
      {'from': from, 'to': to, 'date': date.toIso8601String()};
  static Recent fromJson(Map<String, dynamic> j) =>
      Recent(j['from'], j['to'], DateTime.parse(j['date']));
}

/// A change the agency made to one of the customer's bookings.
class Notice {
  Notice(this.id, this.bookingId, this.kind, this.at, {this.read = false});
  final int id;
  final String bookingId, kind;
  final DateTime at;
  bool read;

  Booking? get booking {
    for (final b in app.bookings) {
      if (b.id == bookingId) return b;
    }
    return null;
  }

  String get title => switch (kind) {
        'confirmed' => t('تم تأكيد حجزك', 'Your booking is confirmed'),
        'issued' => t('تم إصدار حجزك', 'Your booking is issued'),
        'canceled' => t('تم إلغاء الحجز', 'Booking canceled'),
        'ticket' => t('تذكرتك جاهزة للتحميل', 'Your ticket is ready'),
        'flight' => t('تحديث على حالة رحلتك', 'Your flight status changed'),
        'reminder' => t('رحلتك غداً، استعد للسفر', 'Your trip is tomorrow'),
        _ => t('تحديث على حجزك', 'Booking update'),
      };

  Map<String, dynamic> toJson() => {
        'id': id,
        'bookingId': bookingId,
        'kind': kind,
        'at': at.toIso8601String(),
        'read': read
      };
  static Notice fromJson(Map<String, dynamic> j) => Notice(
      j['id'], j['bookingId'], j['kind'], DateTime.parse(j['at']),
      read: j['read'] ?? false);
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

  /// Session token of the signed-in customer; empty for a guest.
  String token = '';

  /// The verified phone number of the account (international digits).
  String accountPhone = '';

  /// Set once the user has signed in or chosen to continue as a guest.
  bool onboarded = false;

  List<Notice> notices = [];

  /// Travelers deleted here that the account copy should drop too.
  List<String> removedTravelers = [];

  /// This device's support conversation: its id and the key that proves it.
  String chatId = '', chatKey = '';

  /// Replies from the support team not yet read.
  int supportUnread = 0;
  bool get signedIn => token.isNotEmpty;
  int get unread => notices.where((n) => !n.read).length;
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
      token = j['token'] ?? '';
      accountPhone = j['accountPhone'] ?? '';
      onboarded = j['onboarded'] ?? false;
      notices = [for (final x in j['notices'] ?? []) Notice.fromJson(x)];
      removedTravelers = List<String>.from(j['removedTravelers'] ?? []);
      chatId = j['chatId'] ?? '';
      chatKey = j['chatKey'] ?? '';
      supportUnread = j['supportUnread'] ?? 0;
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
          'token': token,
          'accountPhone': accountPhone,
          'onboarded': onboarded,
          'notices': notices,
          'removedTravelers': removedTravelers,
          'chatId': chatId,
          'chatKey': chatKey,
          'supportUnread': supportUnread,
        }));
  }

  bool _syncing = false;

  /// Sends bookings the server has not received yet, brings in the bookings
  /// of the signed-in account from other devices, and picks up statuses,
  /// tickets and notices. Safe to call often; does nothing offline.
  Future<void> sync() async {
    if (_syncing) return;
    _syncing = true;
    try {
      final cfg = await Api.config();
      if (cfg == null) return;
      contact = {
        for (final k in ['whatsapp', 'phone', 'email'])
          if (cfg[k] != null) k: '${cfg[k]}'
      };
      for (final b in bookings.where((b) => b.key.isNotEmpty && !b.synced)) {
        b.synced = await Api.sendBooking(b);
        // A booking canceled while offline is canceled on the server too.
        if (b.synced && b.status == 'canceled') await Api.cancel(b);
      }
      if (signedIn) {
        await syncTravelers();
        final r = await Api.myBookings();
        if (r.status == 401) {
          _signedOut();
        } else if (r.ok) {
          for (final j in r.data!['bookings'] as List) {
            final remote = Booking.fromJson({...j, 'synced': true});
            final i = bookings.indexWhere((b) => b.id == remote.id);
            if (i < 0) bookings.add(remote);
          }
          bookings.sort((a, b) => b.date.compareTo(a.date));
        }
      }
      final mine = bookings.where((b) => b.key.isNotEmpty && b.synced).toList();
      if (mine.isNotEmpty) {
        final st = await Api.status(mine);
        final statuses = (st?['statuses'] ?? {}) as Map;
        final tickets = (st?['tickets'] ?? {}) as Map;
        final tracking = (st?['tracking'] ?? {}) as Map;
        for (final b in mine) {
          final s = statuses[b.id];
          if (s is String) b.status = s;
          if (tickets[b.id] is bool) b.ticket = tickets[b.id];
          if (tracking[b.id] is Map) {
            b.tracking = Map<String, dynamic>.from(tracking[b.id]);
          }
        }
        final known = {for (final n in notices) n.id};
        final recent = DateTime.now().subtract(const Duration(days: 2));
        for (final n in (st?['notifications'] ?? []) as List) {
          if (known.contains(n['id'])) continue;
          final notice = Notice(n['id'], n['booking_id'], n['kind'],
              DateTime.parse(n['at']).toLocal());
          notices.add(notice);
          // News from the last two days also shows as a phone notification.
          if (notice.at.isAfter(recent)) {
            LocalNotify.show(notice.id, notice.title,
                [notice.booking?.title ?? '', notice.bookingId].where((x) => x.isNotEmpty).join(' · '));
          }
        }
        notices.sort((a, b) => b.id.compareTo(a.id));
        if (notices.length > 100) notices = notices.sublist(0, 100);
      }
      await _checkSupport();
      save();
    } finally {
      _syncing = false;
    }
  }

  /// Whether the support team replied since the chat was last opened.
  Future<void> _checkSupport() async {
    if (chatId.isEmpty) return;
    final r = await Api.support(after: 0, peek: true);
    final n = r.data?['unread'];
    if (n is! int) return;
    if (n > supportUnread) {
      LocalNotify.show(900000 + n, t('رد جديد من الدعم', 'New reply from support'),
          t('افتح المحادثة لقراءة الرد', 'Open the chat to read it'));
    }
    supportUnread = n;
  }

  /// Creates this device's support conversation id on first use.
  void ensureChat() {
    if (chatId.isNotEmpty) return;
    final r = Random.secure();
    String hex(int n) => List.generate(n, (_) => r.nextInt(16).toRadixString(16)).join();
    chatId = 'C${hex(16)}';
    chatKey = hex(32);
    save();
  }

  // ---------------------------------------------------------------- travelers

  /// Adds or updates a saved traveler, here and in the account.
  void putTraveler(Traveler tr) {
    tr.updated = DateTime.now().millisecondsSinceEpoch;
    if (!travelers.contains(tr)) travelers.add(tr);
    save();
    syncTravelers();
  }

  void deleteTraveler(Traveler tr) {
    travelers.remove(tr);
    removedTravelers.add(tr.id);
    save();
    syncTravelers();
  }

  /// Merges the saved travelers with the account's, newest edit winning.
  Future<void> syncTravelers() async {
    if (!signedIn) return;
    final r = await Api.travelers(travelers, removedTravelers);
    if (!r.ok) return;
    travelers = [
      for (final x in r.data!['travelers'] as List)
        Traveler.fromJson(Map<String, dynamic>.from(x))
    ];
    removedTravelers = [];
    save();
  }

  /// Called after the code is verified: guest bookings made on this device
  /// join the account, and the account's other bookings come in.
  Future<void> signIn(String newToken, String phone, String name) async {
    token = newToken;
    accountPhone = phone;
    onboarded = true;
    if (name.isNotEmpty) userName = name;
    if (userPhone.isEmpty) {
      userPhone = phone.startsWith('964') ? '0${phone.substring(3)}' : '+$phone';
    }
    save();
    final local = bookings.where((b) => b.key.isNotEmpty && b.synced).toList();
    if (local.isNotEmpty) await Api.claim(local);
    await syncTravelers();
    await sync();
  }

  Future<void> signOut() async {
    await Api.logout();
    _signedOut();
  }

  // The account's bookings stay on the server and return at the next sign-in.
  void _signedOut() {
    token = '';
    accountPhone = '';
    bookings = bookings.where((b) => !b.synced).toList();
    notices = [];
    // Passport details stay in the account, not on a signed-out phone.
    travelers = [];
    removedTravelers = [];
    save();
  }

  void markNoticesRead() {
    if (unread == 0) return;
    for (final n in notices) {
      n.read = true;
    }
    save();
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
