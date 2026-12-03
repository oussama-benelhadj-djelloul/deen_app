import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import 'adhkar_data.dart';
import 'prayer_service.dart';

// A plain notification 2 minutes before each prayer, and adhkar reminders
// 10 minutes after Fajr (morning), Asr (evening) and Isha (sleep). Tapping
// an adhkar reminder opens that chapter.
//
// Everything is scheduled on the device ahead of time from the locally
// calculated times, so it works offline and with the app closed. The
// schedule is rebuilt each time the prayer page opens.
class PrayerNotifications {
  static final _plugin = FlutterLocalNotificationsPlugin();
  static bool _ready = false;

  static const _before = Duration(minutes: 2);
  static const _exactAskedKey = 'notifications.exactAlarmAsked';
  static const _adhkarAfter = Duration(minutes: 10);
  // iOS keeps at most 64 pending notifications: 8 days x (5 + 3)
  static const _days = 8;
  // Index 1 of the day's slots is sunrise, which isn't a prayer
  static const _sunriseIndex = 1;
  static const _payloadPrefix = 'adhkar:';

  // Slot index (Fajr, Asr, Isha) -> (title, Hisn al-Muslim chapter)
  static const _adhkar = {
    0: ('أذكار الصباح', 27),
    3: ('أذكار المساء', 27),
    5: ('أذكار النوم', 28),
  };

  static const _details = NotificationDetails(
    android: AndroidNotificationDetails(
      'prayer_reminders',
      'تذكير الصلاة',
      channelDescription: 'تنبيه قبل كل صلاة بدقيقتين',
      importance: Importance.high,
      priority: Priority.high,
    ),
    iOS: DarwinNotificationDetails(),
  );

  static const _adhkarDetails = NotificationDetails(
    android: AndroidNotificationDetails(
      'adhkar_reminders',
      'تذكير الأذكار',
      channelDescription: 'أذكار الصباح والمساء والنوم',
      importance: Importance.high,
      priority: Priority.high,
    ),
    iOS: DarwinNotificationDetails(),
  );

  static Future<void> _init() async {
    if (_ready) return;
    tzdata.initializeTimeZones();
    await _plugin.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('@drawable/ic_notification'),
        // Permission is asked separately, on the loading screen
        iOS: DarwinInitializationSettings(
          requestAlertPermission: false,
          requestBadgePermission: false,
          requestSoundPermission: false,
        ),
      ),
      // Tapped while the app is running or in the background
      onDidReceiveNotificationResponse: (r) => _onTap(r.payload),
    );
    _ready = true;
    // Tapped while the app was closed: it was launched by the notification
    final launch = await _plugin.getNotificationAppLaunchDetails();
    if (launch?.didNotificationLaunchApp ?? false) {
      _onTap(launch!.notificationResponse?.payload);
    }
  }

  static void _onTap(String? payload) {
    if (payload == null || !payload.startsWith(_payloadPrefix)) return;
    final chapter = int.tryParse(payload.substring(_payloadPrefix.length));
    if (chapter != null) pendingAdhkarChapter.value = chapter;
  }

  // Shows the system "allow notifications" prompt. The system only shows
  // it once; later calls return the user's earlier answer.
  static Future<void> requestPermission() async {
    try {
      await _init();
      final android = _plugin
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >();
      if (android != null) {
        final allowed = await android.requestNotificationsPermission() ?? false;
        // Without "Alarms & reminders", Android may deliver a reminder up
        // to an hour late. Its settings page is shown once, and only to
        // users who accepted notifications.
        final prefs = await SharedPreferences.getInstance();
        if (allowed &&
            !(prefs.getBool(_exactAskedKey) ?? false) &&
            !(await android.canScheduleExactNotifications() ?? false)) {
          await prefs.setBool(_exactAskedKey, true);
          await android.requestExactAlarmsPermission();
        }
      }
      await _plugin
          .resolvePlatformSpecificImplementation<
            IOSFlutterLocalNotificationsPlugin
          >()
          ?.requestPermissions(alert: true, badge: false, sound: true);
    } catch (e) {
      debugPrint('Notification permission: $e');
    }
  }

  // Replaces the schedule with the coming prayers of [location]
  static Future<void> schedule(SavedLocation location) async {
    try {
      await _init();
      await _plugin.cancelAll();

      final mode = await _scheduleMode();
      final calculator = PrayerCalculator(location);
      final now = DateTime.now();
      final today = DateTime(now.year, now.month, now.day);
      var id = 0;

      for (var d = 0; d < _days; d++) {
        final slots = calculator.forDay(today.add(Duration(days: d)));
        for (var i = 0; i < slots.length; i++) {
          if (i == _sunriseIndex) continue;
          final at = slots[i].time.subtract(_before);
          if (!at.isAfter(now)) continue;
          await _plugin.zonedSchedule(
            id: id++,
            // An absolute instant, so UTC works whatever the phone's zone
            scheduledDate: tz.TZDateTime.from(at, tz.UTC),
            notificationDetails: _details,
            androidScheduleMode: mode,
            title: 'صلاة ${slots[i].name} بعد دقيقتين',
            body: location.name,
          );
        }
        for (final MapEntry(key: i, value: (title, chapter))
            in _adhkar.entries) {
          final at = slots[i].time.add(_adhkarAfter);
          if (!at.isAfter(now)) continue;
          await _plugin.zonedSchedule(
            id: id++,
            scheduledDate: tz.TZDateTime.from(at, tz.UTC),
            notificationDetails: _adhkarDetails,
            androidScheduleMode: mode,
            title: title,
            body: 'اضغط لقراءة $title',
            payload: '$_payloadPrefix$chapter',
          );
        }
      }
    } catch (e) {
      // Reminders are a bonus: never let them break the app
      debugPrint('Prayer notifications: $e');
    }
  }

  // On time when Android allows exact alarms; otherwise Android may
  // deliver it late (up to an hour).
  static Future<AndroidScheduleMode> _scheduleMode() async {
    final android = _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    final exact = await android?.canScheduleExactNotifications() ?? false;
    return exact
        ? AndroidScheduleMode.exactAllowWhileIdle
        : AndroidScheduleMode.inexactAllowWhileIdle;
  }
}
