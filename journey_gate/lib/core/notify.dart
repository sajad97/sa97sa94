import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart' show Color;
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

/// System notifications on the phone for booking updates and support
/// replies. They are shown when the app picks up news while it is running or
/// comes back from the background; on the web the app shows its own badge.
class LocalNotify {
  static final _plugin = FlutterLocalNotificationsPlugin();
  static bool _ready = false;

  static Future<void> init() async {
    if (kIsWeb) return;
    try {
      await _plugin.initialize(
          settings: const InitializationSettings(
              android: AndroidInitializationSettings('@mipmap/ic_launcher'),
              iOS: DarwinInitializationSettings()));
      _ready = true;
    } catch (_) {
      // Notifications are optional; the in-app inbox still works.
    }
  }

  /// Asks Android 13+ for permission; earlier versions allow it by default.
  static Future<void> askPermission() async {
    if (!_ready) return;
    try {
      await _plugin
          .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin>()
          ?.requestNotificationsPermission();
    } catch (_) {}
  }

  static Future<void> show(int id, String title, String body) async {
    if (!_ready) return;
    try {
      await _plugin.show(
          id: id,
          title: title,
          body: body,
          notificationDetails: const NotificationDetails(
              android: AndroidNotificationDetails(
                  'bookings', 'تحديثات الحجوزات',
                  channelDescription: 'حالة الحجز والتذاكر والرحلات والدعم',
                  importance: Importance.high,
                  priority: Priority.high,
                  color: Color(0xFF1D3F65)),
              iOS: DarwinNotificationDetails()));
    } catch (_) {}
  }
}
