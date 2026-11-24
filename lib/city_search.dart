import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

// Offline city search over assets/data/cities.json (towns with 15,000+
// people, from GeoNames, CC BY 4.0). Regenerate with tool/build_cities.py.

class City {
  final String arabicName;
  final String englishName;
  final String region;
  final String country;
  final String countryCode;
  final double latitude;
  final double longitude;

  const City({
    required this.arabicName,
    required this.englishName,
    required this.region,
    required this.country,
    required this.countryCode,
    required this.latitude,
    required this.longitude,
  });

  // Arabic when we have it, otherwise the international name
  String get name => arabicName.isNotEmpty ? arabicName : englishName;
}

class CityIndex {
  final List<City> _cities;
  // Normalized words of each city's names, same order as _cities
  final List<List<String>> _words;
  final List<List<String>> _fullNames;

  CityIndex._(this._cities, this._words, this._fullNames);

  static Future<CityIndex>? _loading;

  // Loads once; later calls reuse the same index
  static Future<CityIndex> load() => _loading ??= rootBundle
      .loadString('assets/data/cities.json')
      .then((json) => compute(_build, json));

  // Up to [limit] matches, best first: exact name, then names starting with
  // the query, then names with a word starting with it. Ties go to the
  // bigger town (the list is sorted by population).
  List<City> search(String query, {int limit = 3}) {
    final q = normalize(query);
    if (q.isEmpty) return const [];

    final exact = <City>[];
    final prefix = <City>[];
    final word = <City>[];
    for (var i = 0; i < _cities.length; i++) {
      final names = _fullNames[i];
      if (names.contains(q)) {
        exact.add(_cities[i]);
      } else if (names.any((n) => n.startsWith(q))) {
        prefix.add(_cities[i]);
      } else if (word.length < limit && _words[i].any((w) => w.startsWith(q))) {
        word.add(_cities[i]);
      }
      if (exact.length >= limit) break;
    }
    return [...exact, ...prefix, ...word].take(limit).toList();
  }

  // Makes spelling variants compare equal: Arabic diacritics and letter
  // forms, Latin case and accents, punctuation.
  static String normalize(String s) {
    final b = StringBuffer();
    for (final r in s.toLowerCase().runes) {
      final c = String.fromCharCode(r);
      // Arabic diacritics and tatweel
      if ((r >= 0x064B && r <= 0x0652) || r == 0x0670 || r == 0x0640) continue;
      b.write(_fold[c] ?? c);
    }
    return b.toString().replaceAll(RegExp(r"[\s'’\-_.,()]+"), ' ').trim();
  }

  static const _fold = {
    'أ': 'ا', 'إ': 'ا', 'آ': 'ا', 'ٱ': 'ا', //
    'ة': 'ه', 'ى': 'ي', 'ئ': 'ي', 'ؤ': 'و',
    'à': 'a', 'â': 'a', 'ä': 'a', 'á': 'a',
    'é': 'e', 'è': 'e', 'ê': 'e', 'ë': 'e',
    'î': 'i', 'ï': 'i', 'í': 'i',
    'ô': 'o', 'ö': 'o', 'ó': 'o',
    'û': 'u', 'ü': 'u', 'ù': 'u', 'ú': 'u',
    'ç': 'c', 'ñ': 'n',
  };
}

// Runs in a background isolate so the UI doesn't stutter while parsing
CityIndex _build(String json) {
  final data = jsonDecode(json) as Map<String, dynamic>;
  final countries = (data['countries'] as Map).cast<String, String>();
  final regions = (data['regions'] as Map).cast<String, String>();

  final cities = <City>[];
  final words = <List<String>>[];
  final fullNames = <List<String>>[];

  for (final row in data['cities'] as List) {
    final r = row as List;
    final ar = r[0] as String;
    final en = r[1] as String;
    final fr = r[2] as String;
    final regionKey = r[3] as String;
    final code = regionKey.split('.').first;

    cities.add(
      City(
        arabicName: ar,
        englishName: en,
        region: regions[regionKey] ?? '',
        country: countries[code] ?? code,
        countryCode: code,
        latitude: (r[4] as num).toDouble(),
        longitude: (r[5] as num).toDouble(),
      ),
    );

    final names = {
      for (final n in [ar, en, fr])
        if (n.isNotEmpty) CityIndex.normalize(n),
    };
    // Each name also without a leading "ال", so "جزائر" finds "الجزائر"
    final w = <String>{};
    for (final n in names) {
      for (final part in n.split(' ')) {
        w.add(part);
        if (part.startsWith('ال') && part.length > 2) w.add(part.substring(2));
      }
    }
    fullNames.add(names.toList());
    words.add(w.toList());
  }
  return CityIndex._(cities, words, fullNames);
}
