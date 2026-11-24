import 'package:deen_app/prayertimes_page.dart';
import 'package:deen_app/design.dart';
import 'package:deen_app/prayer_service.dart';
import 'package:deen_app/city_search.dart';
import 'package:flutter/material.dart';
import 'dart:async';

class LocationPermissionPage extends StatefulWidget {
  const LocationPermissionPage({Key? key}) : super(key: key);

  @override
  State<LocationPermissionPage> createState() => _LocationPermissionPageState();
}

class _LocationPermissionPageState extends State<LocationPermissionPage> {
  final TextEditingController _searchController = TextEditingController();
  final FocusNode _focusNode = FocusNode();
  List<LocationSuggestion> _suggestions = [];
  bool _isSearching = false;
  bool _showSuggestions = false;
  LocationSuggestion? _selectedLocation;
  Timer? _debounce;
  String _lastQuery = '';

  @override
  void initState() {
    super.initState();
    _searchController.addListener(_onSearchChanged);
    // Start reading the built-in city list right away so the first search
    // is instant
    CityIndex.load();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _searchController.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  void _onSearchChanged() {
    final query = _searchController.text.trim();

    // The listener also fires on cursor/selection changes; only react to new text
    if (query == _lastQuery) return;
    _lastQuery = query;

    _debounce?.cancel();

    // Text was set by selecting a suggestion, don't search again
    if (_selectedLocation != null && query == _selectedLocation!.city) return;
    _selectedLocation = null;

    if (query.isEmpty) {
      setState(() {
        _suggestions = [];
        _showSuggestions = false;
        _isSearching = false;
      });
      return;
    }

    setState(() {
      _isSearching = true;
    });

    // Short pause so we search once the user stops typing for a moment
    _debounce = Timer(const Duration(milliseconds: 150), () {
      _searchLocation(query);
    });
  }

  // Searches the city list built into the app, so it works offline
  Future<void> _searchLocation(String query) async {
    final index = await CityIndex.load();
    // Max 3 so the list never overlaps the button below
    final results = index
        .search(query, limit: 3)
        .map(
          (c) => LocationSuggestion(
            displayName: c.country.isNotEmpty
                ? '${c.name}، ${c.country}'
                : c.name,
            latitude: c.latitude,
            longitude: c.longitude,
            city: c.name,
            region: c.region,
            country: c.country,
            countryCode: c.countryCode,
          ),
        )
        .toList();

    // Ignore stale results if the user kept typing
    if (!mounted || query != _searchController.text.trim()) return;

    setState(() {
      _suggestions = results;
      _showSuggestions = results.isNotEmpty;
      _isSearching = false;
    });
  }

  void _selectLocation(LocationSuggestion location) {
    _debounce?.cancel();
    setState(() {
      _selectedLocation = location;
      _searchController.text = location.city;
      _showSuggestions = false;
      _suggestions = [];
      _isSearching = false;
    });
    _focusNode.unfocus();
  }

  Future<void> _handleNext() async {
    final selected = _selectedLocation;
    if (selected == null) return;

    // Remember it so next launches open straight on the prayer times, offline
    final location = SavedLocation(
      latitude: selected.latitude,
      longitude: selected.longitude,
      name: selected.headerName,
      countryCode: selected.countryCode,
    );
    await location.save();
    if (!mounted) return;

    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => PrayerTimesPage(location: location),
      ),
    );
  }

  void _useCurrentLocation() async {
    // You'll need to add location permission package
    // For now, this is a placeholder
    // You can use geolocator package: https://pub.dev/packages/geolocator
    print('Use current location');
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () {
        _focusNode.unfocus();
        setState(() {
          _showSuggestions = false;
        });
      },
      child: Scaffold(
        backgroundColor: AppColors.background,
        body: SafeArea(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: EdgeInsets.fromLTRB(16, 16, 16, 0),
                child: SizedBox(
                  height: 40,
                  child: Align(
                    alignment: Alignment.centerRight,
                    child: Text(
                      'أين أنت الآن؟ 🗺️',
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
              ),
              const SizedBox(height: 9),
              Padding(
                padding: EdgeInsets.symmetric(horizontal: 16),
                child: Text(
                  'نحتاج عنوانك لضبط مواقيت الصلاة والقبلة إن شاء الله.',
                  textDirection: TextDirection.rtl,
                  textAlign: TextAlign.right,
                  style: TextStyle(
                    fontSize: 16,
                    height: 1.5,
                    color: AppColors.zinc400,
                  ),
                ),
              ),

              // Search field, centered in the free space. Suggestions open
              // below it without moving it.
              Expanded(
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    return Stack(
                      children: [
                        Positioned(
                          top: (constraints.maxHeight / 2 - 23).clamp(
                            0.0,
                            double.infinity,
                          ),
                          left: 16,
                          right: 16,
                          bottom: 0,
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              _buildSearchField(),
                              if (_showSuggestions && _suggestions.isNotEmpty)
                                Flexible(child: _buildSuggestions()),
                            ],
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ),

              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                child: SizedBox(
                  height: 46,
                  child: ElevatedButton(
                    onPressed: _selectedLocation != null ? _handleNext : null,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.foreground,
                      foregroundColor: AppColors.background,
                      disabledBackgroundColor: AppColors.zinc200,
                      disabledForegroundColor: AppColors.zinc400,
                      elevation: 0,
                      padding: EdgeInsets.zero,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      // Buttons don't inherit the app font, so set it here
                      textStyle: const TextStyle(
                        fontFamily: 'IBMPlexArabic',
                        fontSize: 16,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    child: const Text(
                      'التالي',
                      textDirection: TextDirection.rtl,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSearchField() {
    return Container(
      height: 46,
      padding: const EdgeInsets.only(left: 12, right: 12),
      decoration: BoxDecoration(
        color: AppColors.zinc100,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        textDirection: TextDirection.rtl,
        children: [
          // Spinner takes the icon's place while searching
          SizedBox(
            width: 23,
            height: 23,
            child: _isSearching
                ? const Center(child: ArcSpinner())
                : Icon(Icons.my_location, size: 23, color: AppColors.zinc400),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: TextField(
              controller: _searchController,
              focusNode: _focusNode,
              textDirection: TextDirection.rtl,
              textAlign: TextAlign.right,
              cursorColor: AppColors.zinc700,
              style: TextStyle(
                fontFamily: 'IBMPlexArabic',
                fontSize: 16,
                fontWeight: FontWeight.w500,
                color: AppColors.zinc700,
              ),
              decoration: InputDecoration.collapsed(
                hintText: 'أدخل مدينتك من فضلك.',
                hintTextDirection: TextDirection.rtl,
                hintStyle: TextStyle(
                  fontFamily: 'IBMPlexArabic',
                  fontSize: 16,
                  fontWeight: FontWeight.w500,
                  color: AppColors.zinc400,
                ),
              ),
              onTap: () {
                setState(() {
                  if (_suggestions.isNotEmpty) {
                    _showSuggestions = true;
                  }
                });
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSuggestions() {
    return Container(
      margin: const EdgeInsets.only(top: 8),
      decoration: BoxDecoration(
        color: AppColors.zinc100,
        borderRadius: BorderRadius.circular(12),
      ),
      clipBehavior: Clip.antiAlias,
      child: ListView.separated(
        shrinkWrap: true,
        padding: EdgeInsets.zero,
        itemCount: _suggestions.length,
        separatorBuilder: (context, index) => Divider(
          height: 1,
          thickness: 1,
          indent: 16,
          endIndent: 16,
          color: AppColors.zinc200,
        ),
        itemBuilder: (context, index) {
          final suggestion = _suggestions[index];
          return InkWell(
            onTap: () => _selectLocation(suggestion),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    suggestion.city.isNotEmpty
                        ? suggestion.city
                        : suggestion.displayName,
                    textDirection: TextDirection.rtl,
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w500,
                      color: AppColors.zinc700,
                    ),
                  ),
                  if (suggestion.country.isNotEmpty)
                    Text(
                      [
                        suggestion.region,
                        suggestion.country,
                      ].where((s) => s.isNotEmpty).toSet().join('، '),
                      textDirection: TextDirection.rtl,
                      style: TextStyle(fontSize: 14, color: AppColors.zinc400),
                    ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

class LocationSuggestion {
  final String displayName;
  final double latitude;
  final double longitude;
  final String city;
  final String region;
  final String country;
  final String countryCode;

  LocationSuggestion({
    required this.displayName,
    required this.latitude,
    required this.longitude,
    required this.city,
    required this.region,
    required this.country,
    this.countryCode = '',
  });

  // "City, Region" as shown in the prayer times header
  String get headerName {
    if (city.isEmpty) return displayName;
    // Skip the region when it just repeats the city ("ولاية وهران")
    if (region.isEmpty || region.contains(city)) return city;
    return '$city, $region';
  }
}
