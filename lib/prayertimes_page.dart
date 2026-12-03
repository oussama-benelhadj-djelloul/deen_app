import 'package:flutter/material.dart';
import 'dart:async';
import 'package:flutter_svg/flutter_svg.dart';
import 'prayer_service.dart';
import 'widget_sync.dart';
import 'prayer_notifications.dart';
import 'design.dart';
import 'adhkar_page.dart';
import 'adhkar_data.dart';
import 'home_page.dart';

class PrayerTimesPage extends StatefulWidget {
  final SavedLocation location;

  const PrayerTimesPage({super.key, required this.location});

  @override
  State<PrayerTimesPage> createState() => _PrayerTimesPageState();
}

class _PrayerTimesPageState extends State<PrayerTimesPage> {
  // Times are calculated on the device, so they show instantly and offline
  late final PrayerCalculator _calculator = PrayerCalculator(widget.location);
  // The welcome loading screen shows briefly before the times appear
  bool _isLoading = true;
  Timer? _loadingTimer;

  // Left to right, as shown in the nav bar
  static const _tabs = [
    NavTab.svg(
      'assets/icons/adhkar.svg',
      'الأذكار',
      selectedSvg: 'assets/icons/adhkar_filled.svg',
    ),
    NavTab(Icons.schedule, 'الصلاة', selectedIcon: Icons.watch_later),
  ];
  static const _adhkarTab = 0;
  static const _prayerTab = 1;
  int _selectedTab = _prayerTab;
  // Refreshes the countdown to the next prayer
  Timer? _clock;

  @override
  void initState() {
    super.initState();
    // Fresh data for the home screen widgets (location may have changed)
    WidgetSync.update(widget.location);
    _startLoading();
    pendingAdhkarChapter.addListener(_showPendingAdhkar);
    _clock = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  // The loading screen shows at least 2.5 s, and stays while the
  // notification prompt is open (it only appears the first time)
  Future<void> _startLoading() async {
    final minimum = Completer<void>();
    _loadingTimer = Timer(const Duration(milliseconds: 2500), minimum.complete);
    await PrayerNotifications.requestPermission();
    await minimum.future;
    if (mounted) setState(() => _isLoading = false);
    _showPendingAdhkar();
    // Reminders 2 minutes before each prayer
    await PrayerNotifications.schedule(widget.location);
  }

  // A tapped adhkar notification: go to the Adhkar tab, which opens the
  // chapter itself
  void _showPendingAdhkar() {
    if (pendingAdhkarChapter.value == null || _isLoading || !mounted) return;
    if (_selectedTab != _adhkarTab) setState(() => _selectedTab = _adhkarTab);
  }

  @override
  void dispose() {
    pendingAdhkarChapter.removeListener(_showPendingAdhkar);
    _clock?.cancel();
    _loadingTimer?.cancel();
    super.dispose();
  }

  String _getTimeUntilNextPrayer(PrayerSlot next, DateTime now) {
    // Round up to whole minutes so it says "1 minute" until the prayer starts
    final totalMinutes = (next.time.difference(now).inSeconds / 60).ceil();
    final hours = totalMinutes ~/ 60;
    final minutes = totalMinutes % 60;

    if (totalMinutes <= 0) return 'حان الآن';
    final parts = [
      if (hours > 0) _arabicCount(hours, 'ساعة', 'ساعتين', 'ساعات'),
      if (minutes > 0) _arabicCount(minutes, 'دقيقة', 'دقيقتين', 'دقائق'),
    ];
    return 'بعد ${parts.join(' و')}';
  }

  // Arabic counted noun: 1 ساعة, 2 ساعتين, 3-10 ساعات, 11+ ساعة
  String _arabicCount(int n, String one, String two, String few) {
    if (n == 1) return one;
    if (n == 2) return two;
    if (n <= 10) return '$n $few';
    return '$n $one';
  }

  // 24-hour time without a leading zero on the hour, e.g. 6:15, 17:35
  String _formatTime(DateTime t) =>
      '${t.hour}:${t.minute.toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    if (_isLoading) return const _LoadingView();

    return Scaffold(
      backgroundColor: AppColors.background,
      // Bottom handled per page so content can pass under the glass bar
      body: SafeArea(
        bottom: false,
        child: TabSlideSwitcher(
          index: _selectedTab,
          child: _selectedTab == _prayerTab
              ? Column(
                  children: [
                    _buildHeader(),
                    Expanded(child: _buildContent()),
                  ],
                )
              : _selectedTab == _adhkarTab
              ? const AdhkarPage()
              : ComingSoonView(tab: _tabs[_selectedTab]),
        ),
      ),
      // The glass bar floats over the content, which scrolls behind it
      extendBody: kUseGlassNavBar,
      bottomNavigationBar: kUseGlassNavBar
          ? AppGlassNavBar(
              tabs: _tabs,
              selectedIndex: _selectedTab,
              onTap: (i) => setState(() => _selectedTab = i),
            )
          : AppBottomNavBar(
              tabs: _tabs,
              selectedIndex: _selectedTab,
              onTap: (i) => setState(() => _selectedTab = i),
            ),
    );
  }

  // When the app opened directly on this page (saved location) there is no
  // location page underneath to go back to, so open it instead.
  void _changeLocation() {
    final navigator = Navigator.of(context);
    if (navigator.canPop()) {
      navigator.pop();
    } else {
      navigator.pushReplacement(
        MaterialPageRoute(builder: (_) => const LocationPermissionPage()),
      );
    }
  }

  Widget _buildHeader() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(15, 17, 15, 0),
      child: SizedBox(
        height: 24,
        child: Row(
          textDirection: TextDirection.ltr,
          children: [
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: _changeLocation,
              child: Text(
                'تغيير',
                style: TextStyle(
                  fontSize: 16,
                  leadingDistribution: TextLeadingDistribution.even,
                  height: 1.5,
                  fontWeight: FontWeight.w600,
                  color: AppColors.zinc700,
                ),
              ),
            ),
            // Light / dark toggle: shows the mode a tap switches to (moon in
            // light mode, sun in dark mode)
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: AppTheme.toggle,
              child: Padding(
                padding: const EdgeInsets.only(left: 11, right: 4),
                child: SvgPicture.asset(
                  AppTheme.isDark
                      ? 'assets/icons/sun.svg'
                      : 'assets/icons/moon.svg',
                  width: 22,
                  height: 22,
                  colorFilter: ColorFilter.mode(
                    AppColors.zinc700,
                    BlendMode.srcIn,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                widget.location.name,
                textDirection: TextDirection.rtl,
                textAlign: TextAlign.right,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 16,
                  leadingDistribution: TextLeadingDistribution.even,
                  height: 1.5,
                  color: AppColors.zinc400,
                ),
              ),
            ),
            const SizedBox(width: 12),
            Icon(Icons.my_location, size: 22, color: AppColors.zinc500),
          ],
        ),
      ),
    );
  }

  // Content is anchored to the bottom, above the nav bar, like the design.
  // Scrolls only if the screen is too short to fit it.
  Widget _buildContent() {
    final now = DateTime.now();
    final today = _calculator.forDay(now);
    final next = _calculator.next(now);
    return CustomScrollView(
      slivers: [
        SliverFillRemaining(
          hasScrollBody: false,
          child: Column(
            children: [
              const Spacer(),
              _buildNextPrayerCard(next, now),
              const SizedBox(height: 20),
              Padding(
                padding: EdgeInsets.symmetric(horizontal: 15),
                child: SizedBox(
                  height: 32,
                  child: Align(
                    alignment: Alignment.centerRight,
                    child: Text(
                      'مواقيت الصلاة',
                      textDirection: TextDirection.rtl,
                      style: TextStyle(
                        fontSize: 24,
                        height: 32 / 24,
                        leadingDistribution: TextLeadingDistribution.even,
                        fontWeight: FontWeight.w700,
                        color: AppColors.zinc600,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              for (final slot in today)
                _buildPrayerTimeItem(slot.name, _formatTime(slot.time)),
              // Keeps the list above the nav bar (glass bar floats over).
              // Builder reads the padding from inside the Scaffold, which
              // includes the bar's height.
              Builder(
                builder: (context) =>
                    SizedBox(height: 14 + MediaQuery.paddingOf(context).bottom),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildNextPrayerCard(PrayerSlot next, DateTime now) {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 15),
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
      decoration: BoxDecoration(
        color: AppColors.zinc100,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            height: 23,
            child: Align(
              alignment: Alignment.centerRight,
              child: Text(
                'الصلاة القادمة إن شاء الله',
                textDirection: TextDirection.rtl,
                style: TextStyle(
                  fontSize: 16,
                  height: 23 / 16,
                  leadingDistribution: TextLeadingDistribution.even,
                  fontWeight: FontWeight.w500,
                  color: AppColors.zinc600,
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),
          SizedBox(
            height: 28,
            child: Row(
              textDirection: TextDirection.ltr,
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Text(
                  _getTimeUntilNextPrayer(next, now),
                  textDirection: TextDirection.rtl,
                  style: TextStyle(
                    fontSize: 14,
                    height: 22 / 14,
                    leadingDistribution: TextLeadingDistribution.even,
                    fontWeight: FontWeight.w500,
                    color: AppColors.zinc500,
                  ),
                ),
                Text(
                  next.name,
                  textDirection: TextDirection.rtl,
                  style: TextStyle(
                    fontSize: 18,
                    height: 28 / 18,
                    leadingDistribution: TextLeadingDistribution.even,
                    fontWeight: FontWeight.w600,
                    color: AppColors.zinc600,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPrayerTimeItem(String name, String time) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 15),
      child: SizedBox(
        height: 38.66,
        child: Row(
          textDirection: TextDirection.ltr,
          children: [
            Text(
              time,
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w600,
                color: AppColors.zinc600,
              ),
            ),
            const Spacer(),
            Text(
              name,
              textDirection: TextDirection.rtl,
              style: TextStyle(fontSize: 16, color: AppColors.zinc400),
            ),
          ],
        ),
      ),
    );
  }
}

// Shown full screen for a moment when the prayer page opens
class _LoadingView extends StatelessWidget {
  const _LoadingView();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      body: Center(
        child: Padding(
          // Design places the group 2.5pt below the screen's center
          padding: const EdgeInsets.only(top: 5),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                height: 40,
                child: Center(
                  child: Text(
                    'السلام عليكم 🌿',
                    textDirection: TextDirection.rtl,
                    style: TextStyle(
                      fontSize: 32,
                      height: 40 / 32,
                      leadingDistribution: TextLeadingDistribution.even,
                      fontWeight: FontWeight.w700,
                      color: AppColors.foreground,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 8.5),
              SizedBox(
                height: 24,
                child: Center(
                  child: Text(
                    'امنحنا دقيقة، نحن نُهيّئ كل شيء لك بهدوء.',
                    textDirection: TextDirection.rtl,
                    style: TextStyle(
                      fontSize: 16,
                      height: 24 / 16,
                      leadingDistribution: TextLeadingDistribution.even,
                      color: AppColors.zinc400,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 16.25),
              const ArcSpinner(),
            ],
          ),
        ),
      ),
    );
  }
}
