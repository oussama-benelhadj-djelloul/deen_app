// Drives the app through its main screens and pauses on each one, printing
// "SHOT:<name>" so tool/screenshots.sh can capture the device screen.
// Used to compare the UI before and after a refactor:
//   tool/screenshots.sh .screenshots/after
import 'package:deen_app/adhkar_data.dart';
import 'package:deen_app/main.dart' as app;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hudu_ui/hudu_ui.dart';
import 'package:integration_test/integration_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('screenshots', (tester) async {
    // Fresh start: no saved location, theme or permission state
    final prefs = await SharedPreferences.getInstance();
    await prefs.clear();
    // Skip the one-time "Alarms & reminders" settings page
    await prefs.setBool('notifications.exactAlarmAsked', true);
    // A blinking cursor would make screenshots differ between runs
    EditableText.debugDeterministicCursor = true;

    await app.main();

    Future<void> wait(int ms) async {
      final end = DateTime.now().add(Duration(milliseconds: ms));
      while (DateTime.now().isBefore(end)) {
        await Future<void>.delayed(const Duration(milliseconds: 50));
        await tester.pump();
      }
    }

    // Lets the screen settle, then holds still while it's captured
    Future<void> shot(String name) async {
      await wait(1500);
      debugPrint('SHOT:$name');
      await wait(2500);
    }

    // Onboarding
    await wait(1500);
    await shot('01_onboarding');

    // Location search with suggestions open
    await tester.tap(find.text('🌿 مرحبا بك'));
    await wait(800);
    await tester.enterText(find.byType(TextField), 'الجزائر');
    await wait(4000);
    await shot('02_location_search');

    await tester.tap(find.byType(InkWell).first);
    await wait(500);
    await tester.tap(find.text('التالي'));

    // Prayer times (loading screen shows for 2.5 s)
    await wait(5000);
    await shot('03_prayer_times_light');
    AppTheme.toggle();
    await shot('04_prayer_times_dark');
    AppTheme.toggle();
    await wait(500);

    // Adhkar tab: categories, chapters of the first category, reader
    await tester.tap(find.text('الأذكار'));
    await shot('05_adhkar_categories');

    final category = adhkarCategories.first;
    await tester.tap(find.text(category.title));
    await shot('06_adhkar_chapters');

    final chapter = await HisnAlMuslim.chapter(category.chapterIds.first);
    await tester.tap(find.text(chapter!.title).last);
    await shot('07_dhikr_reader');

    // The same adhkar screens in dark mode
    AppTheme.toggle();
    await shot('08_dhikr_reader_dark');
    await tester.tap(find.byIcon(Icons.chevron_right).last);
    await wait(600);
    await tester.tap(find.byIcon(Icons.chevron_right).last);
    await shot('09_adhkar_categories_dark');
    AppTheme.toggle();
  });
}
