// ignore_for_file: use_build_context_synchronously

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_map_marker_cluster/flutter_map_marker_cluster.dart';
import 'package:latlong2/latlong.dart';
import 'package:geolocator/geolocator.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:url_launcher/url_launcher.dart';

import '../providers/app_settings_provider.dart';
import '../providers/charging_provider.dart';
import '../services/location_service.dart';
import '../models/charging_station.dart';
import '../constants/app_constants.dart' as app_constants;
import '../utils/app_translations.dart';
import 'settings_screen.dart';

class MapScreen extends StatefulWidget {
  const MapScreen({super.key});

  @override
  State<MapScreen> createState() => _MapScreenState();
}

class _MapScreenState extends State<MapScreen>
    with AutomaticKeepAliveClientMixin {
  final LocationService _locationService = LocationService();
  final MapController _mapController = MapController();
  final TextEditingController _searchController = TextEditingController();
  Position? _userPosition;
  bool _isLocating = false;
  bool _isSearching = false;
  bool _showDetailedMarkers = true;
  bool _isMapMoving = false;
  double _currentZoom = 13.0;
  LatLng? _lastLoadedCenter;
  Timer? _reloadDebounce;
  Timer? _movementDebounce;
  StreamSubscription<Position>? _livePositionSubscription;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _initializeLocation();
      _startLiveTracking();
    });
  }

  @override
  void dispose() {
    _reloadDebounce?.cancel();
    _movementDebounce?.cancel();
    _livePositionSubscription?.cancel();
    _mapController.dispose();
    _searchController.dispose();
    _locationService.dispose();
    super.dispose();
  }

  /// 1. Fix: Unified Location Logic
  Future<void> _initializeLocation() async {
    if (_isLocating) {
      return;
    }

    _isLocating = true;
    print('🌍 Requesting current location...');

    try {
      final position = await _locationService.getCurrentLocation(
        forceRefresh: true,
      );

      if (!mounted) {
        return;
      }

      if (position != null) {
        final target = LatLng(position.latitude, position.longitude);
        print(
          '✅ Real Location Found: ${position.latitude}, ${position.longitude}',
        );
        setState(() {
          _userPosition = position;
        });
        _moveToAndReload(target, zoom: 13.0);
        _startLiveTracking();
      } else {
        print('📍 GPS failed, not moving to fallback location.');
        setState(() {
          _userPosition = null;
        });
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                AppTranslations.text(context, 'map.locationFailed'),
              ),
            ),
          );
        }
      }
    } finally {
      _isLocating = false;
    }
  }

  Future<void> _startLiveTracking() async {
    await _livePositionSubscription?.cancel();

    final permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied ||
        permission == LocationPermission.deniedForever) {
      return;
    }

    _livePositionSubscription = _locationService
        .getPositionStream(
          accuracy: LocationAccuracy.high,
          intervalMs: 1000,
          distanceFilterMeters: 5,
        )
        .listen((position) {
          if (!mounted) {
            return;
          }

          setState(() {
            _userPosition = position;
          });
        });
  }

  void _moveToAndReload(LatLng target, {double zoom = 13.0}) {
    _mapController.move(target, zoom);
    _loadStationsIfNeeded(target, force: true);
    setState(() {
      _currentZoom = zoom;
    });
  }

  Future<void> _searchLocation() async {
    final query = _searchController.text.trim();
    if (query.isEmpty || _isSearching) {
      return;
    }

    setState(() {
      _isSearching = true;
    });

    try {
      final target = await _locationService.searchLocation(query);
      if (!mounted) {
        return;
      }

      if (target == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              AppTranslations.text(context, 'map.locationNotFound'),
            ),
          ),
        );
        return;
      }

      _mapController.move(target, 13.0);
      _loadStationsIfNeeded(target, force: true);
    } finally {
      if (mounted) {
        setState(() {
          _isSearching = false;
        });
      }
    }
  }

  void _setZoom(double zoom) {
    final clampedZoom = zoom.clamp(3.0, 18.0);
    _currentZoom = clampedZoom;
    _mapController.move(_mapController.camera.center, clampedZoom);
  }

  void _zoomIn() => _setZoom(_currentZoom + 1);

  void _zoomOut() => _setZoom(_currentZoom - 1);

  void _handleMapPositionChanged(MapCamera camera, bool hasGesture) {
    final showDetailedMarkers = _showDetailedMarkers
        ? camera.zoom > 11.8
        : camera.zoom > 12.2;
    _currentZoom = camera.zoom;

    if (hasGesture) {
      _movementDebounce?.cancel();
      if (!_isMapMoving && mounted) {
        setState(() {
          _isMapMoving = true;
        });
      } else {
        _isMapMoving = true;
      }

      _movementDebounce = Timer(const Duration(milliseconds: 220), () {
        if (!mounted) {
          return;
        }
        setState(() {
          _isMapMoving = false;
        });
      });
    }

    if (showDetailedMarkers != _showDetailedMarkers && mounted) {
      setState(() {
        _showDetailedMarkers = showDetailedMarkers;
      });
    }

    if (hasGesture) {
      _reloadDebounce?.cancel();
      _reloadDebounce = Timer(const Duration(milliseconds: 450), () {
        if (!mounted) {
          return;
        }

        final center = _mapController.camera.center;
        _loadStationsIfNeeded(center);
      });
    }
  }

  void _loadStationsIfNeeded(LatLng center, {bool force = false}) {
    if (!force && _lastLoadedCenter != null) {
      final distanceMeters = Geolocator.distanceBetween(
        _lastLoadedCenter!.latitude,
        _lastLoadedCenter!.longitude,
        center.latitude,
        center.longitude,
      );

      if (distanceMeters < 700) {
        return;
      }
    }

    _lastLoadedCenter = center;
    context.read<ChargingProvider>().loadStations(
      center.latitude,
      center.longitude,
    );
  }

  Widget _buildBrandIcon(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Container(
      width: 34,
      height: 34,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(10),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: isDark
              ? const [Color(0xFF14B8A6), Color(0xFF34D399)]
              : const [Color(0xFF0D9488), Color(0xFF22C55E)],
        ),
        border: Border.all(
          color: isDark ? const Color(0x66FFFFFF) : const Color(0x22000000),
          width: 1,
        ),
        boxShadow: [
          BoxShadow(
            color: isDark ? const Color(0x5522D3EE) : const Color(0x33000000),
            blurRadius: isDark ? 12 : 8,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Stack(
        alignment: Alignment.center,
        children: const [
          Icon(Icons.location_on, color: Colors.white, size: 20),
          Positioned(
            bottom: 5,
            child: Icon(Icons.bolt, color: Color(0xFFFFD54F), size: 11),
          ),
        ],
      ),
    );
  }

  Widget _buildLogoTitle(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        _buildBrandIcon(context),
        const SizedBox(width: 10),
        RichText(
          text: TextSpan(
            children: [
              TextSpan(
                text: 'Lataus',
                style: TextStyle(
                  color: isDark
                      ? const Color(0xFF9CDCFE)
                      : const Color(0xFF2563EB),
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.2,
                ),
              ),
              TextSpan(
                text: 'väylä',
                style: TextStyle(
                  color: isDark
                      ? const Color(0xFF34D399)
                      : const Color(0xFF0D9488),
                  fontSize: 20,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 0.2,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final mapTheme = context.select<AppSettingsProvider, String>(
      (settings) => settings.mapTheme,
    );
    final tileConfig = _tileConfigForTheme(mapTheme);

    return Scaffold(
      appBar: AppBar(
        titleSpacing: 12,
        title: _buildLogoTitle(context),
        actions: [
          IconButton(
            icon: const Icon(Icons.settings),
            tooltip: AppTranslations.text(context, 'tab.settings'),
            onPressed: () {
              Navigator.of(
                context,
              ).push(MaterialPageRoute(builder: (_) => const SettingsScreen()));
            },
          ),
        ],
      ),
      body: Stack(
        children: [
          FlutterMap(
            mapController: _mapController,
            options: MapOptions(
              initialCenter: const LatLng(60.1699, 24.9384),
              initialZoom: 13.0,
              // 2. Fix: Removed setState from here to stop the "Zoom Freeze"
              interactionOptions: const InteractionOptions(
                flags: InteractiveFlag.all,
              ),
              onPositionChanged: _handleMapPositionChanged,
            ),
            children: [
              TileLayer(
                urlTemplate: tileConfig.urlTemplate,
                subdomains: tileConfig.subdomains,
                userAgentPackageName: 'com.lataushinta.app',
              ),

              // CLUSTERING: The most efficient way to show many pins
              Consumer<ChargingProvider>(
                builder: (context, provider, child) {
                  return MarkerClusterLayerWidget(
                    options: MarkerClusterLayerOptions(
                      maxClusterRadius: 45,
                      size: const Size(40, 40),
                      markers: _buildMarkers(context, provider),
                      builder: (context, markers) =>
                          _buildCluster(markers.length),
                    ),
                  );
                },
              ),

              if (_userPosition != null)
                MarkerLayer(
                  markers: [
                    Marker(
                      point: LatLng(
                        _userPosition!.latitude,
                        _userPosition!.longitude,
                      ),
                      width: 40,
                      height: 40,
                      child: const Icon(
                        Icons.person_pin_circle,
                        color: Colors.blue,
                        size: 40,
                      ),
                    ),
                  ],
                ),
            ],
          ),
          Positioned(
            top: 8,
            left: 16,
            right: 16,
            child: Material(
              elevation: 4,
              borderRadius: BorderRadius.circular(14),
              child: TextField(
                controller: _searchController,
                textInputAction: TextInputAction.search,
                onSubmitted: (_) => _searchLocation(),
                decoration: InputDecoration(
                  hintText: AppTranslations.text(context, 'map.searchHint'),
                  prefixIcon: const Icon(Icons.search),
                  suffixIcon: _isSearching
                      ? const Padding(
                          padding: EdgeInsets.all(12),
                          child: SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          ),
                        )
                      : IconButton(
                          icon: const Icon(Icons.arrow_forward),
                          onPressed: _searchLocation,
                        ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: BorderSide.none,
                  ),
                  filled: true,
                  fillColor: Colors.white,
                ),
              ),
            ),
          ),
          Positioned(
            top: 78,
            right: 12,
            child: Column(
              children: [
                _buildMapActionButton(
                  icon: Icons.my_location,
                  onPressed: _initializeLocation,
                  tooltip: AppTranslations.text(context, 'map.locationButton'),
                ),
                const SizedBox(height: 8),
                _buildMapActionButton(
                  icon: Icons.tune,
                  onPressed: () => _showFilterDialog(context),
                  tooltip: AppTranslations.text(context, 'map.filters'),
                ),
                const SizedBox(height: 14),
                _buildZoomButton(Icons.add, _zoomIn),
                const SizedBox(height: 8),
                _buildZoomButton(Icons.remove, _zoomOut),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildZoomButton(IconData icon, VoidCallback onPressed) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Material(
      color: isDark ? const Color(0xFF1E293B) : Colors.white,
      elevation: 3,
      shape: const CircleBorder(),
      child: IconButton(icon: Icon(icon), onPressed: onPressed),
    );
  }

  Widget _buildMapActionButton({
    required IconData icon,
    required VoidCallback onPressed,
    required String tooltip,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Material(
      color: isDark ? const Color(0xFF1E293B) : Colors.white,
      elevation: 3,
      shape: const CircleBorder(),
      child: IconButton(
        tooltip: tooltip,
        icon: Icon(icon),
        onPressed: onPressed,
      ),
    );
  }

  // --- METHODS MOVED INSIDE THE CLASS ---

  Widget _buildCluster(int count) => Container(
    decoration: BoxDecoration(
      color: Colors.blue.shade800,
      shape: BoxShape.circle,
      border: Border.all(color: Colors.white, width: 2),
    ),
    child: Center(
      child: Text(
        '$count',
        style: const TextStyle(
          color: Colors.white,
          fontWeight: FontWeight.bold,
        ),
      ),
    ),
  );

  List<Marker> _buildMarkers(BuildContext context, ChargingProvider provider) {
    final showDetailedMarkers = _showDetailedMarkers && !_isMapMoving;
    final maxDetailedMarkers = showDetailedMarkers ? 45 : 120;
    final stations = provider.filteredStations.length > maxDetailedMarkers
        ? provider.filteredStations.take(maxDetailedMarkers)
        : provider.filteredStations;

    return stations.map((station) {
      final rowCount = _markerRowCount(station);
      final Color markerColor = !station.hasPrice
          ? Colors.blueGrey
          : station.pricePerKwh < 0.45
          ? Colors.green
          : (station.pricePerKwh < 0.55 ? Colors.orange : Colors.red);

      return Marker(
        point: LatLng(station.latitude, station.longitude),
        width: showDetailedMarkers ? 132 : 15,
        height: showDetailedMarkers ? (16 + (rowCount * 20)).toDouble() : 15,
        child: GestureDetector(
          onTap: () => _showStationDetails(context, station),
          child: showDetailedMarkers
              ? _detailedTag(station, markerColor)
              : _simpleDot(markerColor, station.dataSource),
        ),
      );
    }).toList();
  }

  Widget _detailedTag(ChargingStation s, Color color) {
    final connectorEntries = s.effectiveConnectorCounts.entries.toList()
      ..sort((a, b) => a.key.compareTo(b.key));
    const maxRows = 4;
    final visibleEntries = connectorEntries.take(maxRows).toList();
    final hiddenCount = connectorEntries.length - visibleEntries.length;
    final typePrices = s.effectiveTypePrices;

    final isMock = s.dataSource.toLowerCase() == 'mock';

    return Container(
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: Colors.white),
      ),
      child: Stack(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(3, 3, 3, 3),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                ...visibleEntries.map((entry) {
                final type = entry.key;
                final count = entry.value;
                final typePrice = typePrices[type];
                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 0),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _buildConnectorTypeIcon(
                        type,
                        iconSize: 11,
                        filledBackground: true,
                      ),
                      const SizedBox(width: 2),
                      Text(
                        'x$count',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 9,
                          fontWeight: FontWeight.w700,
                          height: 1,
                        ),
                      ),
                      const SizedBox(width: 3),
                      if (typePrice != null)
                        Text(
                          '${typePrice.toStringAsFixed(2)}€',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 8,
                            fontWeight: FontWeight.w700,
                            height: 1,
                          ),
                        )
                      else
                        const Icon(Icons.money_off, color: Colors.white, size: 10),
                    ],
                  ),
                );
                }),
                if (hiddenCount > 0)
                  Text(
                    '+$hiddenCount',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 8,
                      fontWeight: FontWeight.w700,
                      height: 1,
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _simpleDot(Color color, String source) {
    final isMock = source.toLowerCase() == 'mock';
    return Container(
      decoration: BoxDecoration(
        color: color,
        shape: BoxShape.circle,
        border: Border.all(
          color: isMock ? const Color(0xFF334155) : const Color(0xFF0F766E),
          width: 2,
        ),
      ),
    );
  }

  int _markerRowCount(ChargingStation station) {
    const maxRows = 4;
    final typeCount = station.effectiveConnectorCounts.length;
    if (typeCount <= maxRows) {
      return typeCount.clamp(1, maxRows);
    }
    // Extra row for "+N" summary when not all connector types fit in marker.
    return maxRows + 1;
  }

  void _showStationDetails(BuildContext context, ChargingStation station) {
    final connectorCounts = station.effectiveConnectorCounts;
    final typePrices = station.effectiveTypePrices;
    final typePricingComponents = station.typePricingComponents;
    final typeSpeeds = station.effectiveTypeSpeedsKw;
    final typeVoltages = station.effectiveTypeVoltagesV;
    final stationCapabilities = station.capabilities;
    final placeInfo = _resolvePlaceInfo(station);
    final googlePlaceUrl =
        'https://www.google.com/search?q=${Uri.encodeComponent('${placeInfo.name} ${placeInfo.address}')}';
    final operatorUrl = station.operatorWebsite ?? _operatorWebsite(station.operator);
    final sourceColor = station.dataSource.toLowerCase() == 'mock'
        ? const Color(0xFF334155)
        : const Color(0xFF0F766E);

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (context) => SafeArea(
        child: SingleChildScrollView(
          child: Padding(
            padding: EdgeInsets.fromLTRB(
              16,
              14,
              16,
              MediaQuery.of(context).viewInsets.bottom + 20,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        station.name,
                        style: const TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: sourceColor,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        '${AppTranslations.text(context, 'station.source')}: ${_sourceLabel(context, station.dataSource)}',
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w600,
                          fontSize: 12,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),

                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          placeInfo.name,
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Icon(Icons.place_outlined, size: 16),
                            const SizedBox(width: 6),
                            Expanded(child: Text(placeInfo.address)),
                          ],
                        ),
                        if (placeInfo.amenities.isNotEmpty) ...[
                          const SizedBox(height: 10),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: placeInfo.amenities
                                .map(
                                  (amenity) => Chip(
                                    visualDensity: VisualDensity.compact,
                                    avatar: Icon(
                                      amenity == 'food'
                                          ? Icons.restaurant
                                          : Icons.shopping_bag_outlined,
                                      size: 16,
                                    ),
                                    label: Text(
                                      _amenityLabel(context, amenity),
                                    ),
                                  ),
                                )
                                .toList(),
                          ),
                        ],
                        const SizedBox(height: 10),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            if (placeInfo.websiteUrl != null)
                              OutlinedButton.icon(
                                onPressed: () async {
                                  await _openUrl(
                                    context,
                                    placeInfo.websiteUrl!,
                                  );
                                },
                                icon: const Icon(Icons.language, size: 16),
                                label: Text(
                                  AppTranslations.text(
                                    context,
                                    'station.placeWebsite',
                                  ),
                                ),
                              ),
                            OutlinedButton.icon(
                              onPressed: () async {
                                await _navigateToStation(context, station);
                              },
                              icon: const Icon(Icons.navigation_outlined, size: 16),
                              label: Text(
                                AppTranslations.text(
                                  context,
                                  'common.navigate',
                                ),
                              ),
                            ),
                            OutlinedButton.icon(
                              onPressed: () async {
                                await _openUrl(context, googlePlaceUrl);
                              },
                              icon: const Icon(Icons.travel_explore, size: 16),
                              label: Text(
                                AppTranslations.text(
                                  context,
                                  'station.googleSearch',
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),

                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${AppTranslations.text(context, 'station.operator')}: ${station.operator}',
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        const SizedBox(height: 6),
                        if (operatorUrl != null)
                          TextButton.icon(
                            onPressed: () async {
                              await _openUrl(context, operatorUrl);
                            },
                            icon: const Icon(Icons.public, size: 16),
                            label: Text(
                              AppTranslations.text(
                                context,
                                'station.operatorWebsite',
                              ),
                            ),
                          ),
                        Text(
                          station.hasAvailabilityData
                              ? '${AppTranslations.text(context, 'station.availability')}: ${station.availableEvses}/${station.totalEvses}'
                              : '${AppTranslations.text(context, 'station.availability')}: ${AppTranslations.text(context, 'station.availabilityUnknown')}',
                        ),
                        if (station.evseStatusCounts.isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.only(top: 4),
                            child: Text(
                              '${AppTranslations.text(context, 'station.statuses')}: ${station.evseStatusCounts.entries.map((e) => '${_formatCapability(context, e.key)} ${e.value}').join(', ')}',
                            ),
                          ),
                      ],
                    ),
                  ),
                ),

                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          AppTranslations.text(context, 'info.attributionTitle'),
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            _attributionChip(
                              context,
                              label: AppTranslations.text(context, 'source.osm'),
                              color: const Color(0xFF2563EB),
                            ),
                            _attributionChip(
                              context,
                              label: AppTranslations.text(context, 'source.afir'),
                              color: const Color(0xFF0F766E),
                            ),
                            _attributionChip(
                              context,
                              label: AppTranslations.text(context, 'source.ocm'),
                              color: const Color(0xFF7C3AED),
                            ),
                            _attributionChip(
                              context,
                              label: AppTranslations.text(context, 'source.mcn'),
                              color: const Color(0xFF9A3412),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Text(
                          AppTranslations.text(context, 'info.attributionBody'),
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                ),

                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          AppTranslations.text(context, 'station.connectors'),
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 6),
                        ...connectorCounts.entries.map((entry) {
                          final type = entry.key;
                          final count = entry.value;
                          final typePrice = typePrices[type];
                          final components = typePricingComponents[type] ?? const <String>[];
                          final speedKw = typeSpeeds[type] ?? station.powerKw;
                          final voltageV =
                              typeVoltages[type] ?? station.voltageV;
                          return Card(
                            margin: const EdgeInsets.only(bottom: 8),
                            child: Padding(
                              padding: const EdgeInsets.all(10),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      _buildConnectorTypeIcon(type),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              '$type x$count',
                                              style: const TextStyle(fontWeight: FontWeight.w600),
                                            ),
                                            Text(
                                              '${_formatSpeed(speedKw)}  •  ${voltageV}V',
                                              style: Theme.of(context).textTheme.bodySmall,
                                            ),
                                          ],
                                        ),
                                      ),
                                      typePrice != null
                                          ? Text('${typePrice.toStringAsFixed(2)} €/kWh')
                                          : Row(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                const Icon(Icons.money_off, size: 14),
                                                const SizedBox(width: 4),
                                                Text(
                                                  AppTranslations.text(
                                                    context,
                                                    'price.unavailable',
                                                  ),
                                                ),
                                              ],
                                            ),
                                    ],
                                  ),
                                  if (components.isNotEmpty) ...[
                                    const SizedBox(height: 6),
                                    Text(
                                      AppTranslations.text(
                                        context,
                                        'station.pricingComponents',
                                      ),
                                      style: const TextStyle(fontWeight: FontWeight.w600),
                                    ),
                                    const SizedBox(height: 4),
                                    ...components.map(
                                      (component) => Padding(
                                        padding: const EdgeInsets.only(bottom: 2),
                                        child: Text('• $component'),
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          );
                        }),
                        if (stationCapabilities.isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.only(top: 6),
                            child: Text(
                              '${AppTranslations.text(context, 'station.capabilities')}: ${stationCapabilities.map((c) => _formatCapability(context, c)).join(', ')}',
                            ),
                          ),
                        Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: Text(
                            '${AppTranslations.text(context, 'station.voltage')}: ${station.voltageV} V',
                          ),
                        ),
                      ],
                    ),
                  ),
                ),

                if (!station.hasAvailabilityData)
                  Card(
                    color: const Color(0xFFFFFBEB),
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            AppTranslations.text(context, 'afir.missingTitle'),
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              color: Color(0xFF92400E),
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            AppTranslations.text(context, 'afir.missingBody'),
                          ),
                          TextButton(
                            onPressed: () async {
                              await _openUrl(
                                context,
                                'https://www.fintraffic.fi/en/road/afir-data',
                              );
                            },
                            child: Text(
                              AppTranslations.text(context, 'afir.whatIs'),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),

                const SizedBox(height: 10),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    onPressed: () async {
                      await _openUrl(context, googlePlaceUrl);
                    },
                    icon: const Icon(Icons.navigation_outlined),
                    label: Text(
                      AppTranslations.text(context, 'common.navigate'),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  String _formatSpeed(int speedKw) {
    if (speedKw >= 150) {
      return '${speedKw}kW (Ultra)';
    }
    if (speedKw >= 50) {
      return '${speedKw}kW (Fast)';
    }
    return '${speedKw}kW (AC)';
  }

  String _sourceLabel(BuildContext context, String source) {
    switch (source.toLowerCase()) {
      case 'mock':
        return AppTranslations.text(context, 'source.mock');
      case 'open charge map':
        return AppTranslations.text(context, 'source.ocm');
      case 'afir':
      default:
        return AppTranslations.text(context, 'source.afir');
    }
  }

  String _amenityLabel(BuildContext context, String amenity) {
    switch (amenity) {
      case 'food':
        return AppTranslations.text(context, 'amenity.food');
      case 'shop':
      default:
        return AppTranslations.text(context, 'amenity.shop');
    }
  }

  Widget _attributionChip(
    BuildContext context, {
    required String label,
    required Color color,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: color,
          fontWeight: FontWeight.w700,
          fontSize: 12,
        ),
      ),
    );
  }

  _PlaceInfo _resolvePlaceInfo(ChargingStation station) {
    final name = station.name;
    final address = station.address;
    final operatorLower = station.operator.toLowerCase();
    final combined = '$name $address $operatorLower'.toLowerCase();

    if (combined.contains('raisio') &&
        (combined.contains('k-supermarket') || combined.contains('k-lataus'))) {
      return const _PlaceInfo(
        name: 'K-Supermarket Raisio Center',
        address: 'Voudinkatu 5, 21200 Raisio',
        websiteUrl: 'https://www.k-ruoka.fi/kauppa/k-supermarket-raisio-center',
        amenities: ['food', 'shop'],
      );
    }

    final amenities = <String>{};
    if (combined.contains('market') ||
        combined.contains('supermarket') ||
        combined.contains('abc') ||
        combined.contains('kauppa')) {
      amenities.add('shop');
    }
    if (combined.contains('abc') ||
        combined.contains('restaurant') ||
        combined.contains('food') ||
        combined.contains('kahvila') ||
        combined.contains('grill')) {
      amenities.add('food');
    }

    return _PlaceInfo(
      name: name,
      address: address,
      websiteUrl: station.operatorWebsite ?? _operatorWebsite(station.operator),
      amenities: amenities.toList()..sort(),
    );
  }

  String? _operatorWebsite(String operatorName) {
    final normalized = operatorName.trim().toLowerCase();

    const known = <String, String>{
      'k-lataus': 'https://www.k-lataus.fi',
      'virta': 'https://www.virta.global',
      'fortum': 'https://www.fortum.com',
      'recharge': 'https://rechargeinfra.com',
      'abc': 'https://www.abc.fi',
      'ionity': 'https://www.ionity.eu',
      'enlight': 'https://www.enlight.global',
    };

    for (final entry in known.entries) {
      if (normalized.contains(entry.key)) {
        return entry.value;
      }
    }
    return null;
  }

  Future<void> _openUrl(BuildContext context, String url) async {
    final uri = Uri.tryParse(url);
    if (uri == null) {
      return;
    }

    final opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!opened && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(AppTranslations.text(context, 'common.linkOpenFailed')),
        ),
      );
    }
  }

  Future<void> _navigateToStation(BuildContext context, ChargingStation station) async {
    final label = Uri.encodeComponent(station.name);
    final lat = station.latitude.toStringAsFixed(6);
    final lon = station.longitude.toStringAsFixed(6);

    final uriCandidates = <Uri>[
      Uri.parse('geo:$lat,$lon?q=$lat,$lon($label)'),
      Uri.parse('https://www.google.com/maps/dir/?api=1&destination=$lat,$lon&travelmode=driving'),
    ];

    for (final uri in uriCandidates) {
      final opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (opened) {
        return;
      }
    }

    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(AppTranslations.text(context, 'common.linkOpenFailed')),
        ),
      );
    }
  }

  Widget _buildConnectorTypeIcon(
    String connectorType, {
    double iconSize = 14,
    bool filledBackground = false,
  }) {
    final type = connectorType.toLowerCase();

    Color color = Colors.grey.shade700;
    String? assetPath;

    if (type.contains('ccs')) {
      color = Colors.deepPurple;
      assetPath = 'assets/icons/ccs.svg';
    } else if (type.contains('chademo')) {
      color = Colors.teal;
      assetPath = 'assets/icons/chademo.svg';
    } else if (type.contains('type 2')) {
      color = Colors.indigo;
      assetPath = 'assets/icons/type2.svg';
    }

    return Container(
      width: iconSize + 10,
      height: iconSize + 10,
      decoration: BoxDecoration(
        color: filledBackground ? Colors.white : color.withValues(alpha: 0.15),
        shape: BoxShape.circle,
      ),
      child: Padding(
        padding: const EdgeInsets.all(2),
        child: assetPath != null
            ? SvgPicture.asset(
                assetPath,
                fit: BoxFit.contain,
                colorFilter: ColorFilter.mode(
                  filledBackground ? color : color.withValues(alpha: 0.95),
                  BlendMode.srcIn,
                ),
              )
            : Icon(
                Icons.ev_station,
                size: iconSize,
                color: filledBackground ? color : color.withValues(alpha: 0.95),
              ),
      ),
    );
  }

  void _showFilterDialog(BuildContext context) {
    final provider = context.read<ChargingProvider>();
    final filters = provider.filterOptions;
    final stationTypes = provider.stations
        .expand((station) => station.effectiveConnectorCounts.keys)
        .toSet();
    final availableTypes =
        stationTypes.isEmpty
              ? app_constants.plugTypes.take(3).toList()
              : stationTypes.toList()
          ..sort();
    final stationOperators = provider.stations
        .map((station) => station.operator)
        .where((operator) => operator.trim().isNotEmpty)
        .toSet();
    final availableOperators = stationOperators.toList()..sort();
    final stationCapabilities = provider.stations
        .expand((station) => station.capabilities)
        .toSet();
    final availableCapabilities = stationCapabilities.toList()..sort();
    final selectedTypes = Set<String>.from(filters.selectedPlugTypes);
    final selectedOperators = Set<String>.from(filters.selectedOperators);
    final selectedCapabilities = Set<String>.from(filters.selectedCapabilities);
    bool availableOnly = filters.availableOnly;
    String selectedPriceAvailability = filters.priceAvailability;
    double selectedMinVoltage = filters.minVoltageV;
    String selectedSpeedCategory = filters.chargingSpeedCategory;

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(AppTranslations.text(context, 'map.filters')),
        content: StatefulBuilder(
          builder: (context, setDialogState) {
            return SizedBox(
              width: double.maxFinite,
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxHeight: MediaQuery.of(context).size.height * 0.7,
                ),
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      CheckboxListTile(
                        title: Text(
                          AppTranslations.text(context, 'map.availableOnly'),
                        ),
                        value: availableOnly,
                        dense: true,
                        onChanged: (v) {
                          setDialogState(() {
                            availableOnly = v ?? true;
                            provider.updateFilters(
                              filters.copyWith(
                                availableOnly: availableOnly,
                                chargingSpeedCategory: selectedSpeedCategory,
                                selectedPlugTypes: Set<String>.from(
                                  selectedTypes,
                                ),
                                selectedOperators: Set<String>.from(
                                  selectedOperators,
                                ),
                                selectedCapabilities: Set<String>.from(
                                  selectedCapabilities,
                                ),
                                minVoltageV: selectedMinVoltage,
                              ),
                            );
                          });
                        },
                      ),
                      const SizedBox(height: 6),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          AppTranslations.text(
                            context,
                            'map.priceAvailability',
                          ),
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          _buildSpeedChip(
                            label: AppTranslations.text(
                              context,
                              'map.price.all',
                            ),
                            value: 'all',
                            selectedValue: selectedPriceAvailability,
                            onSelected: (value) {
                              setDialogState(() {
                                selectedPriceAvailability = value;
                                provider.updateFilters(
                                  filters.copyWith(
                                    availableOnly: availableOnly,
                                    chargingSpeedCategory:
                                        selectedSpeedCategory,
                                    selectedPlugTypes: Set<String>.from(
                                      selectedTypes,
                                    ),
                                    selectedOperators: Set<String>.from(
                                      selectedOperators,
                                    ),
                                    selectedCapabilities: Set<String>.from(
                                      selectedCapabilities,
                                    ),
                                    priceAvailability:
                                        selectedPriceAvailability,
                                    minVoltageV: selectedMinVoltage,
                                  ),
                                );
                              });
                            },
                          ),
                          _buildSpeedChip(
                            label: AppTranslations.text(
                              context,
                              'map.price.known',
                            ),
                            value: 'known',
                            selectedValue: selectedPriceAvailability,
                            onSelected: (value) {
                              setDialogState(() {
                                selectedPriceAvailability = value;
                                provider.updateFilters(
                                  filters.copyWith(
                                    availableOnly: availableOnly,
                                    chargingSpeedCategory:
                                        selectedSpeedCategory,
                                    selectedPlugTypes: Set<String>.from(
                                      selectedTypes,
                                    ),
                                    selectedOperators: Set<String>.from(
                                      selectedOperators,
                                    ),
                                    selectedCapabilities: Set<String>.from(
                                      selectedCapabilities,
                                    ),
                                    priceAvailability:
                                        selectedPriceAvailability,
                                    minVoltageV: selectedMinVoltage,
                                  ),
                                );
                              });
                            },
                          ),
                          _buildSpeedChip(
                            label: AppTranslations.text(
                              context,
                              'map.price.missing',
                            ),
                            value: 'missing',
                            selectedValue: selectedPriceAvailability,
                            onSelected: (value) {
                              setDialogState(() {
                                selectedPriceAvailability = value;
                                provider.updateFilters(
                                  filters.copyWith(
                                    availableOnly: availableOnly,
                                    chargingSpeedCategory:
                                        selectedSpeedCategory,
                                    selectedPlugTypes: Set<String>.from(
                                      selectedTypes,
                                    ),
                                    selectedOperators: Set<String>.from(
                                      selectedOperators,
                                    ),
                                    selectedCapabilities: Set<String>.from(
                                      selectedCapabilities,
                                    ),
                                    priceAvailability:
                                        selectedPriceAvailability,
                                    minVoltageV: selectedMinVoltage,
                                  ),
                                );
                              });
                            },
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          AppTranslations.text(context, 'map.speedCategory'),
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          _buildSpeedChip(
                            label: AppTranslations.text(
                              context,
                              'map.speed.all',
                            ),
                            value: 'all',
                            selectedValue: selectedSpeedCategory,
                            onSelected: (value) {
                              setDialogState(() {
                                selectedSpeedCategory = value;
                                provider.updateFilters(
                                  filters.copyWith(
                                    availableOnly: availableOnly,
                                    chargingSpeedCategory:
                                        selectedSpeedCategory,
                                    selectedPlugTypes: Set<String>.from(
                                      selectedTypes,
                                    ),
                                    selectedOperators: Set<String>.from(
                                      selectedOperators,
                                    ),
                                    selectedCapabilities: Set<String>.from(
                                      selectedCapabilities,
                                    ),
                                    priceAvailability:
                                        selectedPriceAvailability,
                                    minVoltageV: selectedMinVoltage,
                                  ),
                                );
                              });
                            },
                          ),
                          _buildSpeedChip(
                            label: AppTranslations.text(
                              context,
                              'map.speed.ac',
                            ),
                            value: 'ac',
                            selectedValue: selectedSpeedCategory,
                            onSelected: (value) {
                              setDialogState(() {
                                selectedSpeedCategory = value;
                                provider.updateFilters(
                                  filters.copyWith(
                                    availableOnly: availableOnly,
                                    chargingSpeedCategory:
                                        selectedSpeedCategory,
                                    selectedPlugTypes: Set<String>.from(
                                      selectedTypes,
                                    ),
                                    selectedCapabilities: Set<String>.from(
                                      selectedCapabilities,
                                    ),
                                    priceAvailability:
                                        selectedPriceAvailability,
                                    minVoltageV: selectedMinVoltage,
                                  ),
                                );
                              });
                            },
                          ),
                          _buildSpeedChip(
                            label: AppTranslations.text(
                              context,
                              'map.speed.fast',
                            ),
                            value: 'fast',
                            selectedValue: selectedSpeedCategory,
                            onSelected: (value) {
                              setDialogState(() {
                                selectedSpeedCategory = value;
                                provider.updateFilters(
                                  filters.copyWith(
                                    availableOnly: availableOnly,
                                    chargingSpeedCategory:
                                        selectedSpeedCategory,
                                    selectedPlugTypes: Set<String>.from(
                                      selectedTypes,
                                    ),
                                    selectedCapabilities: Set<String>.from(
                                      selectedCapabilities,
                                    ),
                                    priceAvailability:
                                        selectedPriceAvailability,
                                    minVoltageV: selectedMinVoltage,
                                  ),
                                );
                              });
                            },
                          ),
                          _buildSpeedChip(
                            label: AppTranslations.text(
                              context,
                              'map.speed.ultra',
                            ),
                            value: 'ultra',
                            selectedValue: selectedSpeedCategory,
                            onSelected: (value) {
                              setDialogState(() {
                                selectedSpeedCategory = value;
                                provider.updateFilters(
                                  filters.copyWith(
                                    availableOnly: availableOnly,
                                    chargingSpeedCategory:
                                        selectedSpeedCategory,
                                    selectedPlugTypes: Set<String>.from(
                                      selectedTypes,
                                    ),
                                    selectedCapabilities: Set<String>.from(
                                      selectedCapabilities,
                                    ),
                                    priceAvailability:
                                        selectedPriceAvailability,
                                    minVoltageV: selectedMinVoltage,
                                  ),
                                );
                              });
                            },
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          AppTranslations.text(context, 'map.connectorTypes'),
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                      ),
                      ...availableTypes.map((type) {
                        final isSelected = selectedTypes.contains(type);
                        return CheckboxListTile(
                          secondary: _buildConnectorTypeIcon(type),
                          title: Text(type),
                          value: isSelected,
                          dense: true,
                          onChanged: (checked) {
                            setDialogState(() {
                              if (checked ?? false) {
                                selectedTypes.add(type);
                              } else {
                                selectedTypes.remove(type);
                              }

                              provider.updateFilters(
                                filters.copyWith(
                                  availableOnly: availableOnly,
                                  chargingSpeedCategory: selectedSpeedCategory,
                                  selectedPlugTypes: Set<String>.from(
                                    selectedTypes,
                                  ),
                                  selectedOperators: Set<String>.from(
                                    selectedOperators,
                                  ),
                                  selectedCapabilities: Set<String>.from(
                                    selectedCapabilities,
                                  ),
                                  priceAvailability: selectedPriceAvailability,
                                  minVoltageV: selectedMinVoltage,
                                ),
                              );
                            });
                          },
                        );
                      }),
                      if (availableOperators.isNotEmpty) ...[
                        const SizedBox(height: 6),
                        Align(
                          alignment: Alignment.centerLeft,
                          child: Text(
                            AppTranslations.text(context, 'map.operators'),
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                        ),
                        ...availableOperators.map((operator) {
                          final isSelected = selectedOperators.contains(
                            operator,
                          );
                          return CheckboxListTile(
                            title: Text(operator),
                            value: isSelected,
                            dense: true,
                            onChanged: (checked) {
                              setDialogState(() {
                                if (checked ?? false) {
                                  selectedOperators.add(operator);
                                } else {
                                  selectedOperators.remove(operator);
                                }

                                provider.updateFilters(
                                  filters.copyWith(
                                    availableOnly: availableOnly,
                                    chargingSpeedCategory:
                                        selectedSpeedCategory,
                                    selectedPlugTypes: Set<String>.from(
                                      selectedTypes,
                                    ),
                                    selectedOperators: Set<String>.from(
                                      selectedOperators,
                                    ),
                                    selectedCapabilities: Set<String>.from(
                                      selectedCapabilities,
                                    ),
                                    priceAvailability:
                                        selectedPriceAvailability,
                                    minVoltageV: selectedMinVoltage,
                                  ),
                                );
                              });
                            },
                          );
                        }),
                      ],
                      if (availableCapabilities.isNotEmpty) ...[
                        const SizedBox(height: 6),
                        Align(
                          alignment: Alignment.centerLeft,
                          child: Text(
                            AppTranslations.text(context, 'map.capabilities'),
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                        ),
                        ...availableCapabilities.map((capability) {
                          final isSelected = selectedCapabilities.contains(
                            capability,
                          );
                          return CheckboxListTile(
                            title: Text(_formatCapability(context, capability)),
                            value: isSelected,
                            dense: true,
                            onChanged: (checked) {
                              setDialogState(() {
                                if (checked ?? false) {
                                  selectedCapabilities.add(capability);
                                } else {
                                  selectedCapabilities.remove(capability);
                                }

                                provider.updateFilters(
                                  filters.copyWith(
                                    availableOnly: availableOnly,
                                    chargingSpeedCategory:
                                        selectedSpeedCategory,
                                    selectedPlugTypes: Set<String>.from(
                                      selectedTypes,
                                    ),
                                    selectedOperators: Set<String>.from(
                                      selectedOperators,
                                    ),
                                    selectedCapabilities: Set<String>.from(
                                      selectedCapabilities,
                                    ),
                                    priceAvailability:
                                        selectedPriceAvailability,
                                    minVoltageV: selectedMinVoltage,
                                  ),
                                );
                              });
                            },
                          );
                        }),
                      ],
                      const SizedBox(height: 6),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          AppTranslations.text(context, 'map.minVoltage'),
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                      ),
                      Wrap(
                        spacing: 8,
                        children: [
                          _buildVoltageChip(
                            label: AppTranslations.text(
                              context,
                              'map.speed.all',
                            ),
                            value: 0,
                            selectedValue: selectedMinVoltage,
                            onSelected: (value) {
                              setDialogState(() {
                                selectedMinVoltage = value;
                                provider.updateFilters(
                                  filters.copyWith(
                                    availableOnly: availableOnly,
                                    chargingSpeedCategory:
                                        selectedSpeedCategory,
                                    selectedPlugTypes: Set<String>.from(
                                      selectedTypes,
                                    ),
                                    selectedOperators: Set<String>.from(
                                      selectedOperators,
                                    ),
                                    selectedCapabilities: Set<String>.from(
                                      selectedCapabilities,
                                    ),
                                    priceAvailability:
                                        selectedPriceAvailability,
                                    minVoltageV: selectedMinVoltage,
                                  ),
                                );
                              });
                            },
                          ),
                          _buildVoltageChip(
                            label: '>= 400V',
                            value: 400,
                            selectedValue: selectedMinVoltage,
                            onSelected: (value) {
                              setDialogState(() {
                                selectedMinVoltage = value;
                                provider.updateFilters(
                                  filters.copyWith(
                                    availableOnly: availableOnly,
                                    chargingSpeedCategory:
                                        selectedSpeedCategory,
                                    selectedPlugTypes: Set<String>.from(
                                      selectedTypes,
                                    ),
                                    selectedOperators: Set<String>.from(
                                      selectedOperators,
                                    ),
                                    selectedCapabilities: Set<String>.from(
                                      selectedCapabilities,
                                    ),
                                    priceAvailability:
                                        selectedPriceAvailability,
                                    minVoltageV: selectedMinVoltage,
                                  ),
                                );
                              });
                            },
                          ),
                          _buildVoltageChip(
                            label: '>= 800V',
                            value: 800,
                            selectedValue: selectedMinVoltage,
                            onSelected: (value) {
                              setDialogState(() {
                                selectedMinVoltage = value;
                                provider.updateFilters(
                                  filters.copyWith(
                                    availableOnly: availableOnly,
                                    chargingSpeedCategory:
                                        selectedSpeedCategory,
                                    selectedPlugTypes: Set<String>.from(
                                      selectedTypes,
                                    ),
                                    selectedCapabilities: Set<String>.from(
                                      selectedCapabilities,
                                    ),
                                    minVoltageV: selectedMinVoltage,
                                  ),
                                );
                              });
                            },
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(AppTranslations.text(context, 'common.done')),
          ),
        ],
      ),
    );
  }

  Widget _buildSpeedChip({
    required String label,
    required String value,
    required String selectedValue,
    required ValueChanged<String> onSelected,
  }) {
    final selected = selectedValue == value;
    return ChoiceChip(
      label: Text(label),
      selected: selected,
      onSelected: (_) => onSelected(value),
    );
  }

  Widget _buildVoltageChip({
    required String label,
    required double value,
    required double selectedValue,
    required ValueChanged<double> onSelected,
  }) {
    final selected = selectedValue == value;
    return ChoiceChip(
      label: Text(label),
      selected: selected,
      onSelected: (_) => onSelected(value),
    );
  }

  String _formatCapability(BuildContext context, String raw) {
    final translated = AppTranslations.text(context, 'cap.$raw');
    if (translated != 'cap.$raw') {
      return translated;
    }

    final words = raw
        .toLowerCase()
        .split('_')
        .where((word) => word.isNotEmpty)
        .map((word) => '${word[0].toUpperCase()}${word.substring(1)}')
        .toList();
    return words.join(' ');
  }

  _TileConfig _tileConfigForTheme(String mapTheme) {
    switch (mapTheme) {
      case 'dark':
        return const _TileConfig(
          urlTemplate:
              'https://{s}.basemaps.cartocdn.com/dark_all/{z}/{x}/{y}{r}.png',
          subdomains: ['a', 'b', 'c', 'd'],
        );
      case 'light':
        return const _TileConfig(
          urlTemplate:
              'https://{s}.basemaps.cartocdn.com/light_all/{z}/{x}/{y}{r}.png',
          subdomains: ['a', 'b', 'c', 'd'],
        );
      default:
        return const _TileConfig(
          urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
          subdomains: [],
        );
    }
  }
}

class _TileConfig {
  final String urlTemplate;
  final List<String> subdomains;

  const _TileConfig({required this.urlTemplate, required this.subdomains});
}

class _PlaceInfo {
  final String name;
  final String address;
  final String? websiteUrl;
  final List<String> amenities;

  const _PlaceInfo({
    required this.name,
    required this.address,
    this.websiteUrl,
    this.amenities = const [],
  });
}
