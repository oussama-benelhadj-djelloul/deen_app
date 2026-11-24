import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'design.dart';
import 'onboarding_screen.dart';
import 'prayer_service.dart';
import 'prayertimes_page.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // With a saved location the app opens straight on the prayer times
  final saved = await SavedLocation.load();
  runApp(MyApp(savedLocation: saved));
}

class MyApp extends StatelessWidget {
  final SavedLocation? savedLocation;
  const MyApp({super.key, this.savedLocation});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<bool>(
      valueListenable: AppTheme.isDarkNotifier,
      builder: (context, isDark, _) {
        final brightness = isDark ? Brightness.dark : Brightness.light;
        return MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: ThemeData(
            fontFamily: 'IBMPlexArabic',
            brightness: brightness,
            scaffoldBackgroundColor: AppColors.background,
          ),
          // Status bar icons follow the mode (dark icons on light pages)
          builder: (context, child) => AnnotatedRegion<SystemUiOverlayStyle>(
            value: isDark
                ? SystemUiOverlayStyle.light.copyWith(
                    statusBarColor: Colors.transparent,
                  )
                : SystemUiOverlayStyle.dark.copyWith(
                    statusBarColor: Colors.transparent,
                  ),
            child: child!,
          ),
          home: savedLocation != null
              ? PrayerTimesPage(location: savedLocation!)
              : const OnboardingScreen(),
        );
      },
    );
  }
}
