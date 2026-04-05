import 'package:lataus_hinta/models/charging_station.dart';
import 'dart:math';

class RouteOptimization {
  /// Calculate the cheapest route with intermediate charging stops
  /// 
  /// Returns ordered list of charging stations on the optimal route
  static List<ChargingStation> findCheapestRoute(
    double startLat,
    double startLon,
    double endLat,
    double endLon,
    List<ChargingStation> availableStations, {
    int maxStops = 3,
    double vehicleRangeKm = 400, // Typical EV range
  }) {
    // Filter stations that could be on the route
    final potentialStops = availableStations.where((station) {
      // Check if station is roughly between start and end
      final fromStart = _distance(startLat, startLon, station.latitude, station.longitude);
      final fromEnd = _distance(station.latitude, station.longitude, endLat, endLon);
      final directRoute = _distance(startLat, startLon, endLat, endLon);
      
      // Allow some deviation (1.2x) from direct route
      return (fromStart + fromEnd) <= (directRoute * 1.2);
    }).toList();

    // Sort by price (ascending)
    potentialStops.sort((a, b) => a.pricePerKwh.compareTo(b.pricePerKwh));

    // Take top cheapest stops
    return potentialStops.take(maxStops).toList();
  }

  /// Calculate total cost for a route
  static double calculateRouteCost(
    List<ChargingStation> route,
    double kwhNeeded, // Energy needed for entire trip
  ) {
    if (route.isEmpty) return 0;
    
    // Simple calculation: average price × kWh needed
    final avgPrice = route.fold<double>(
      0,
      (sum, station) => sum + station.pricePerKwh,
    ) / route.length;

    return avgPrice * kwhNeeded;
  }

  /// Estimate savings compared to most expensive chargers
  static String estimateSavings(
    List<ChargingStation> optimalRoute,
    List<ChargingStation> allStations,
    double kwhNeeded,
  ) {
    if (optimalRoute.isEmpty || allStations.isEmpty) return '0€';

    final optimalCost = calculateRouteCost(optimalRoute, kwhNeeded);
    
    // Get most expensive stations for comparison
    final expensiveRoute = allStations..sort((a, b) => b.pricePerKwh.compareTo(a.pricePerKwh));
    final maxCost = calculateRouteCost(expensiveRoute.take(3).toList(), kwhNeeded);

    final savings = maxCost - optimalCost;
    return '${savings.toStringAsFixed(2)}€';
  }

  static double _distance(double lat1, double lon1, double lat2, double lon2) {
    const earthRadiusKm = 6371;
    final dLat = _toRad(lat2 - lat1);
    final dLon = _toRad(lon2 - lon1);
    final a = sin(dLat / 2) * sin(dLat / 2) +
        cos(_toRad(lat1)) *
            cos(_toRad(lat2)) *
            sin(dLon / 2) *
            sin(dLon / 2);
    final c = 2 * atan2(sqrt(a), sqrt(1 - a));
    return earthRadiusKm * c;
  }

  static double _toRad(double degrees) => degrees * pi / 180;
}
