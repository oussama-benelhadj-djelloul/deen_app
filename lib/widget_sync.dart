import 'dart:convert';

import 'package:home_widget/home_widget.dart';

import 'adhkar_data.dart';
import 'prayer_service.dart';

// Feeds the home screen widgets (next prayer, today's prayers, dhikr).
//
// Widgets can't run Dart, so the app precomputes everything they need for
// the coming days and stores it as one JSON value. The native widgets
// (android/app/src/main/kotlin/.../widgets, ios/DeenWidgets) read it, pick
// the entries for the current time and refresh themselves, offline, even if
// the app isn't opened for a while.
class WidgetSync {
  // Shared storage between the iOS app and its widget extension
  static const appGroupId = 'group.com.example.deenApp';
  static const _dataKey = 'deen_widget_data';

  static const iOSWidgetName = 'DeenWidgets';
  static const _androidProviders = [
    'com.example.deen_app.widgets.NextPrayerWidget',
    'com.example.deen_app.widgets.TodayPrayersWidget',
    'com.example.deen_app.widgets.DhikrWidget',
  ];

  static const _prayerDays = 30;
  static const _adhkarDays = 7;
  // A new dhikr every 2 hours within each part of the day
  static const _dhikrInterval = Duration(hours: 2);
  // Only short adhkar fit a widget
  static const _maxDhikrLength = 110;

  static Future<void> init() => HomeWidget.setAppGroupId(appGroupId);

  // Re-sends the data with the saved location
  static Future<void> refresh() async {
    final location = await SavedLocation.load();
    if (location != null) await update(location);
  }

  static Future<void> update(SavedLocation location) async {
    try {
      final calculator = PrayerCalculator(location);
      final now = DateTime.now();
      final today = DateTime(now.year, now.month, now.day);

      // Yesterday too, so "since Isha" works right after midnight
      final days = [
        for (var i = -1; i < _prayerDays; i++) today.add(Duration(days: i)),
      ];
      final prayers = [
        for (final day in days)
          for (final slot in calculator.forDay(day))
            [slot.time.millisecondsSinceEpoch, slot.name],
      ];

      final adhkar = await _dhikrSchedule(calculator, today);

      final data = jsonEncode({
        'location': location.name,
        'prayers': prayers,
        'adhkar': adhkar,
      });
      await HomeWidget.saveWidgetData<String>(_dataKey, data);
      // Each call needs both names; iOS reloads all its widgets at once
      for (final provider in _androidProviders) {
        await HomeWidget.updateWidget(
          iOSName: iOSWidgetName,
          qualifiedAndroidName: provider,
        );
      }
    } catch (_) {
      // Widgets are a bonus: never let them break the app
    }
  }

  // [start time, label, text] entries. Which adhkar depends on the part of
  // the day: morning after Fajr, tasbih after Dhuhr, evening after Asr and
  // sleep adhkar after Isha.
  static Future<List<List<Object>>> _dhikrSchedule(
    PrayerCalculator calculator,
    DateTime today,
  ) async {
    final chapters = {for (final c in await HisnAlMuslim.chapters()) c.id: c};
    List<String> pool(List<int> ids) => [
      for (final id in ids)
        for (final d in chapters[id]?.adhkar ?? const <Dhikr>[])
          if (_plainLength(d.text) <= _maxDhikrLength) d.text,
    ];

    final morning = pool([27]);
    final tasbih = pool([130, 129, 107]);
    final evening = pool([27]);
    final sleep = pool([28, 1]);

    final entries = <List<Object>>[];
    var counter = 0;
    void addWindow(DateTime from, DateTime to, String label, List<String> p) {
      if (p.isEmpty) return;
      for (var t = from; t.isBefore(to); t = t.add(_dhikrInterval)) {
        entries.add([t.millisecondsSinceEpoch, label, p[counter % p.length]]);
        counter++;
      }
    }

    for (var i = -1; i < _adhkarDays; i++) {
      final day = today.add(Duration(days: i));
      final t = calculator.forDay(day);
      final nextFajr = calculator.forDay(day.add(const Duration(days: 1)))[0];
      // t: Fajr, sunrise, Dhuhr, Asr, Maghrib, Isha
      addWindow(t[0].time, t[2].time, 'أذكار الصباح', morning);
      addWindow(t[2].time, t[3].time, 'تسبيح واستغفار', tasbih);
      addWindow(t[3].time, t[5].time, 'أذكار المساء', evening);
      addWindow(t[5].time, nextFajr.time, 'أذكار النوم', sleep);
    }
    return entries;
  }

  // Length without Arabic diacritics
  static int _plainLength(String s) =>
      s.replaceAll(RegExp('[ً-ْٰ]'), '').length;
}
