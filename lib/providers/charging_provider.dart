import 'package:flutter/material.dart';
import 'package:lataus_hinta/models/charging_station.dart';
import 'package:lataus_hinta/models/filter_options.dart';
import 'package:lataus_hinta/services/charging_service.dart';

class ChargingProvider extends ChangeNotifier {
  final ChargingService _chargingService = ChargingService();

  List<ChargingStation> _stations = [];
  List<ChargingStation> _filteredStations = [];
  FilterOptions _filterOptions = FilterOptions();
  bool _isLoading = false;
  String? _error;
  double _userLatitude = 60.1699; // Default: Helsinki
  double _userLongitude = 24.9384;

  List<ChargingStation> get stations => _stations;
  List<ChargingStation> get filteredStations => _filteredStations;
  FilterOptions get filterOptions => _filterOptions;
  bool get isLoading => _isLoading;
  String? get error => _error;
  double get userLatitude => _userLatitude;
  double get userLongitude => _userLongitude;

  Future<void> loadStations(double latitude, double longitude) async {
    _isLoading = true;
    _error = null;
    _userLatitude = latitude;
    _userLongitude = longitude;
    notifyListeners();

    try {
      _stations = await _chargingService.getChargingStations(
        latitude: latitude,
        longitude: longitude,
        radiusKm: 50,
      );
      _applyFilters();
    } catch (e) {
      _error = 'Failed to load charging stations: $e';
    }

    _isLoading = false;
    notifyListeners();
  }

  void updateFilters(FilterOptions options) {
    _filterOptions = options;
    _applyFilters();
    notifyListeners();
  }

  void _applyFilters() {
    _filteredStations = _stations.where((station) {
      // Check if available
      if (_filterOptions.availableOnly && !station.available) {
        return false;
      }

      // Check if fast charger
      if (_filterOptions.fastChargerOnly && !station.isFastCharger()) {
        return false;
      }

      // Check charging speed category
      switch (_filterOptions.chargingSpeedCategory) {
        case 'ac':
          if (station.powerKw >= 50) {
            return false;
          }
          break;
        case 'fast':
          if (station.powerKw < 50 || station.powerKw >= 150) {
            return false;
          }
          break;
        case 'ultra':
          if (station.powerKw < 150) {
            return false;
          }
          break;
        case 'all':
        default:
          break;
      }

      // Check minimum voltage
      if (station.voltageV < _filterOptions.minVoltageV) {
        return false;
      }

      // Check price availability filter
      switch (_filterOptions.priceAvailability) {
        case 'known':
          if (!station.hasPrice) {
            return false;
          }
          break;
        case 'missing':
          if (station.hasPrice) {
            return false;
          }
          break;
        case 'all':
        default:
          break;
      }

      // Check plug type
      bool hasMatchingPlug = station.plugTypes
          .any((plug) => _filterOptions.selectedPlugTypes.contains(plug));
      if (!hasMatchingPlug) {
        return false;
      }

      // Check operator selection (if any operator filters are active)
      if (_filterOptions.selectedOperators.isNotEmpty &&
          !_filterOptions.selectedOperators.contains(station.operator)) {
        return false;
      }

      // Check capability selection (if any capability filters are active)
      if (_filterOptions.selectedCapabilities.isNotEmpty) {
        final hasMatchingCapability = station.capabilities.any(
          (capability) =>
              _filterOptions.selectedCapabilities.contains(capability),
        );
        if (!hasMatchingCapability) {
          return false;
        }
      }

      // Check distance
      double distance = _chargingService.calculateDistance(
        _userLatitude,
        _userLongitude,
        station.latitude,
        station.longitude,
      );
      if (distance > _filterOptions.maxDistance) {
        return false;
      }

      return true;
    }).toList();

    // Sort by price
    _filteredStations.sort((a, b) {
      final aPrice = a.hasPrice ? a.pricePerKwh : double.infinity;
      final bPrice = b.hasPrice ? b.pricePerKwh : double.infinity;
      return aPrice.compareTo(bPrice);
    });
  }

  List<ChargingStation> getCheapestRoute(
    double startLat,
    double startLon,
    double endLat,
    double endLon,
    {int maxStops = 3}
  ) {
    final availableStations = _stations
        .where((s) => s.available && s.isFastCharger())
        .toList();

    availableStations.sort((a, b) {
      final aPrice = a.hasPrice ? a.pricePerKwh : double.infinity;
      final bPrice = b.hasPrice ? b.pricePerKwh : double.infinity;
      return aPrice.compareTo(bPrice);
    });

    return availableStations.take(maxStops).toList();
  }
}
