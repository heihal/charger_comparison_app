import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';
import 'dart:async';

/// Real GPS/Geolocation Service
/// Provides real-time location with caching and fallback
class LocationService {
  LocationService();

  Position? _lastPosition;
  StreamSubscription<Position>? _positionStream;

  static const Duration _freshMaxAge = Duration(seconds: 5);
  static const double _freshMinDistanceMeters = 5;

  /// Get current location.
  /// By default this asks for a fresh reading and avoids stale fallback.
  Future<Position?> getCurrentLocation({
    bool forceRefresh = true,
    bool allowFallback = false,
  }) async {
    try {
      if (!forceRefresh) {
        final lastKnownPosition = await Geolocator.getLastKnownPosition();
        if (lastKnownPosition != null) {
          _lastPosition = lastKnownPosition;
          print('ℹ️ Using last known location (non-refresh request)');
          return lastKnownPosition;
        }
      }

      // On web, this check can be unreliable and block debugging flow.
      // Browsers handle service state through permission prompts.
      if (!kIsWeb) {
        final serviceEnabled = await Geolocator.isLocationServiceEnabled();
        if (!serviceEnabled) {
          print('⚠️  Location services disabled on device');
          await Geolocator.openLocationSettings();
          return null;
        }
      }

      // Check permissions
      final permission = await _checkAndRequestPermission();
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        print('⚠️  Location permission denied');
        return null;
      }

      // Get a fresh position. For force refresh requests, avoid stale cache.
      try {
        final locationSettings = kIsWeb
            ? WebSettings(
                accuracy: LocationAccuracy.high,
                maximumAge: Duration.zero,
                timeLimit: const Duration(seconds: 12),
              )
            : const LocationSettings(
                accuracy: LocationAccuracy.high,
                timeLimit: Duration(seconds: 10),
              );

        final position = await _getFreshPosition(
          locationSettings,
          forceRefresh: forceRefresh,
        );

        if (position == null) {
          return null;
        }

        _lastPosition = position;
        print(
          '✅ Got GPS location: ${position.latitude}, ${position.longitude}',
        );
        return position;
      } catch (e) {
        print('⚠️  Error getting GPS location: $e');

        if (!allowFallback) {
          print('⚠️ Fresh location failed and fallback disabled');
          return null;
        }

        // Return cached position if available
        if (_lastPosition != null) {
          print('✅ Using cached position as fallback');
          return _lastPosition;
        }

        final lastKnownPosition = await Geolocator.getLastKnownPosition();
        if (lastKnownPosition != null) {
          print('✅ Using device last known position as fallback');
          _lastPosition = lastKnownPosition;
          return lastKnownPosition;
        }

        return null;
      }
    } catch (e) {
      print('Error in getCurrentLocation: $e');
      return null;
    }
  }

  Future<Position?> _getFreshPosition(
    LocationSettings locationSettings, {
    required bool forceRefresh,
  }) async {
    final position = await Geolocator.getCurrentPosition(
      locationSettings: locationSettings,
    );

    if (!forceRefresh) {
      return position;
    }

    if (_lastPosition == null) {
      return position;
    }

    final positionAge = DateTime.now().difference(position.timestamp);
    final distanceFromPrevious = Geolocator.distanceBetween(
      _lastPosition!.latitude,
      _lastPosition!.longitude,
      position.latitude,
      position.longitude,
    );

    final looksFresh =
        positionAge <= _freshMaxAge ||
        distanceFromPrevious >= _freshMinDistanceMeters;

    if (looksFresh) {
      return position;
    }

    // Some browsers can still return stale values for getCurrentPosition.
    // A one-shot stream read usually yields a fresher fix.
    final streamSettings = kIsWeb
        ? WebSettings(
            accuracy: LocationAccuracy.high,
            maximumAge: Duration.zero,
            timeLimit: const Duration(seconds: 15),
          )
        : const LocationSettings(
            accuracy: LocationAccuracy.high,
            distanceFilter: 0,
            timeLimit: Duration(seconds: 15),
          );

    try {
      final streamPosition = await Geolocator.getPositionStream(
        locationSettings: streamSettings,
      ).first.timeout(const Duration(seconds: 15));
      return streamPosition;
    } catch (_) {
      return position;
    }
  }

  /// Search for a city/place name and return coordinates.
  Future<LatLng?> searchLocation(String query) async {
    final cleanedQuery = query.trim();
    if (cleanedQuery.isEmpty) {
      return null;
    }

    try {
      final uri = Uri.parse(
        'https://nominatim.openstreetmap.org/search?q=${Uri.encodeComponent(cleanedQuery)}&format=jsonv2&limit=1&addressdetails=1&countrycodes=fi',
      );

      final response = await http.get(
        uri,
        headers: const {
          'Accept': 'application/json',
          'User-Agent': 'LatausHinta/1.0',
        },
      ).timeout(const Duration(seconds: 8));

      if (response.statusCode != 200) {
        return null;
      }

      final decoded = jsonDecode(response.body);
      if (decoded is! List || decoded.isEmpty) {
        return null;
      }

      final firstMatch = decoded.first;
      if (firstMatch is! Map<String, dynamic>) {
        return null;
      }

      final latitude = double.tryParse(firstMatch['lat']?.toString() ?? '');
      final longitude = double.tryParse(firstMatch['lon']?.toString() ?? '');
      if (latitude == null || longitude == null) {
        return null;
      }

      return LatLng(latitude, longitude);
    } catch (e) {
      print('⚠️  Search location failed: $e');
      return null;
    }
  }

  /// Stream position updates (lightweight - max 2 updates per second)
  Stream<Position> getPositionStream({
    LocationAccuracy accuracy = LocationAccuracy.best,
    int intervalMs = 500, // Update max every 500ms to avoid freezing
    int distanceFilterMeters = 10, // Only update if moved 10m+
  }) {
    final locationSettings = kIsWeb
        ? WebSettings(
            accuracy: accuracy,
            distanceFilter: distanceFilterMeters,
            maximumAge: Duration.zero,
            timeLimit: const Duration(seconds: 15),
          )
        : LocationSettings(
            accuracy: accuracy,
            distanceFilter: distanceFilterMeters,
            timeLimit: const Duration(seconds: 10),
          );

    return Geolocator.getPositionStream(
      locationSettings: locationSettings,
    ).asyncExpand((position) async* {
      // Throttle updates to avoid excessive rebuilds
      _lastPosition = position;
      yield position;
      // Wait minimum interval between updates
      await Future.delayed(Duration(milliseconds: intervalMs));
    });
  }

  /// Check and request location permission
  Future<LocationPermission> _checkAndRequestPermission() async {
    LocationPermission permission = await Geolocator.checkPermission();

    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }

    if (permission == LocationPermission.deniedForever && !kIsWeb) {
      print(
        '⚠️  Location permission permanently denied. Opening app settings...',
      );
      await Geolocator.openAppSettings();
    }

    return permission;
  }

  /// Check if location services are enabled
  Future<bool> isLocationServiceEnabled() async {
    return await Geolocator.isLocationServiceEnabled();
  }

  /// Get distance between two points in meters
  double getDistance(
    double startLatitude,
    double startLongitude,
    double endLatitude,
    double endLongitude,
  ) {
    return Geolocator.distanceBetween(
      startLatitude,
      startLongitude,
      endLatitude,
      endLongitude,
    );
  }

  /// Clear cached position
  void clearCache() {
    _lastPosition = null;
  }

  /// Stop listening to position stream
  Future<void> stopPositionStream() async {
    await _positionStream?.cancel();
    _positionStream = null;
  }

  /// Cleanup
  void dispose() {
    stopPositionStream();
    clearCache();
  }
}
