import 'package:adhan/adhan.dart' as adhan;
import 'package:shared_preferences/shared_preferences.dart';

// The user's chosen location, kept on the device so the app can open
// straight on the prayer times and work without internet.
class SavedLocation {
  final double latitude;
  final double longitude;
  // Shown in the prayer page header, e.g. "باب الزوار, الجزائر العاصمة"
  final String name;
  // ISO country code (e.g. "DZ"), picks the local calculation method
  final String countryCode;

  const SavedLocation({
    required this.latitude,
    required this.longitude,
    required this.name,
    required this.countryCode,
  });

  static const _kLat = 'location.latitude';
  static const _kLng = 'location.longitude';
  static const _kName = 'location.name';
  static const _kCountry = 'location.countryCode';

  static Future<SavedLocation?> load() async {
    final prefs = await SharedPreferences.getInstance();
    final lat = prefs.getDouble(_kLat);
    final lng = prefs.getDouble(_kLng);
    final name = prefs.getString(_kName);
    if (lat == null || lng == null || name == null) return null;
    return SavedLocation(
      latitude: lat,
      longitude: lng,
      name: name,
      countryCode: prefs.getString(_kCountry) ?? '',
    );
  }

  Future<void> save() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setDouble(_kLat, latitude);
    await prefs.setDouble(_kLng, longitude);
    await prefs.setString(_kName, name);
    await prefs.setString(_kCountry, countryCode);
  }
}

class PrayerSlot {
  final String name;
  final DateTime time; // local time
  const PrayerSlot(this.name, this.time);
}

// Calculates prayer times on the device (astronomical formulas, no internet)
class PrayerCalculator {
  final adhan.Coordinates _coordinates;
  final adhan.CalculationParameters _params;

  PrayerCalculator(SavedLocation location)
    : _coordinates = adhan.Coordinates(location.latitude, location.longitude),
      _params = _paramsFor(location.countryCode);

  // The six times for the given day, in order
  List<PrayerSlot> forDay(DateTime day) {
    final t = adhan.PrayerTimes(
      _coordinates,
      adhan.DateComponents.from(day),
      _params,
    );
    return [
      PrayerSlot('الفجر', t.fajr.toLocal()),
      PrayerSlot('الصبح', t.sunrise.toLocal()),
      PrayerSlot('الظهر', t.dhuhr.toLocal()),
      PrayerSlot('العصر', t.asr.toLocal()),
      PrayerSlot('المغرب', t.maghrib.toLocal()),
      PrayerSlot('العشاء', t.isha.toLocal()),
    ];
  }

  // The next time after [now]; after Isha that's tomorrow's Fajr
  PrayerSlot next(DateTime now) {
    for (final slot in forDay(now)) {
      if (slot.time.isAfter(now)) return slot;
    }
    return forDay(now.add(const Duration(days: 1))).first;
  }

  // Calculation method used by the official authorities of each country.
  // Anything not listed uses Muslim World League (Fajr 18°, Isha 17°), which
  // is also what Algeria's Ministry of Religious Affairs uses.
  static adhan.CalculationParameters _paramsFor(String countryCode) {
    final code = countryCode.toUpperCase();
    final params = switch (code) {
      'SA' || 'YE' => adhan.CalculationMethod.umm_al_qura.getParameters(),
      'AE' || 'OM' || 'BH' => adhan.CalculationMethod.dubai.getParameters(),
      'QA' => adhan.CalculationMethod.qatar.getParameters(),
      'KW' => adhan.CalculationMethod.kuwait.getParameters(),
      'EG' ||
      'SD' ||
      'LY' ||
      'SY' ||
      'LB' ||
      'JO' ||
      'PS' ||
      'IQ' => adhan.CalculationMethod.egyptian.getParameters(),
      'PK' ||
      'IN' ||
      'BD' ||
      'AF' => adhan.CalculationMethod.karachi.getParameters(),
      'TR' => adhan.CalculationMethod.turkey.getParameters(),
      'IR' => adhan.CalculationMethod.tehran.getParameters(),
      'SG' ||
      'MY' ||
      'ID' ||
      'BN' => adhan.CalculationMethod.singapore.getParameters(),
      'US' ||
      'CA' => adhan.CalculationMethod.north_america.getParameters(),
      'GB' => adhan.CalculationMethod.moon_sighting_committee.getParameters(),
      // Morocco: Fajr 19°, Isha 17°
      'MA' => adhan.CalculationParameters(fajrAngle: 19, ishaAngle: 17),
      // Tunisia: Fajr 18°, Isha 18°
      'TN' => adhan.CalculationParameters(fajrAngle: 18, ishaAngle: 18),
      _ => adhan.CalculationMethod.muslim_world_league.getParameters(),
    };
    // Hanafi Asr where it's the main school
    if (const {'PK', 'IN', 'BD', 'AF', 'TR'}.contains(code)) {
      params.madhab = adhan.Madhab.hanafi;
    }
    return params;
  }
}
