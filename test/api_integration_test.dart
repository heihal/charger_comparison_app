// Integration Test - Real API Calls
// Run with: flutter test test/api_integration_test.dart

import 'package:flutter_test/flutter_test.dart';
import 'package:lataus_hinta/services/charging_service.dart';

void main() {
  group('Real API Integration Tests', () {
    final service = ChargingService();

    // Default location: Helsinki, Finland
    const testLatitude = 60.1699;
    const testLongitude = 24.9384;
    const testRadius = 50.0;

    test('Digitraffic AFIR API - Fetch Finnish charging stations', () async {
      final stations = await service.getChargingStations(
        latitude: testLatitude,
        longitude: testLongitude,
        radiusKm: testRadius,
      );

      expect(stations, isNotEmpty);
      expect(stations.length, greaterThan(0));

      // Verify data structure
      final station = stations.first;
      expect(station.id, isNotNull);
      expect(station.name, isNotEmpty);
      expect(station.latitude, greaterThan(59));
      expect(station.latitude, lessThan(70));
      expect(station.longitude, greaterThan(19));
      expect(station.longitude, lessThan(30));
      expect(station.plugTypes, isNotEmpty);
      expect(station.pricePerKwh, greaterThan(0));

      print('✅ Fetched ${stations.length} real charging stations');
      for (var station in stations.take(3)) {
        print('  • ${station.name} (${station.operator}) - '
            '${station.pricePerKwh}€/kWh - ${station.plugTypes.join(", ")}');
      }
    });

    test('Distance calculation', () {
      const helsinkiLat = 60.1699;
      const helsinkiLon = 24.9384;
      const espooLat = 60.1680;
      const espooLon = 24.7690;

      final distance = service.calculateDistance(
        helsinkiLat,
        helsinkiLon,
        espooLat,
        espooLon,
      );

      expect(distance, greaterThan(0));
      expect(distance, lessThan(50)); // Espoo is ~15km from Helsinki

      print('✅ Distance Helsinki to Espoo: ${distance.toStringAsFixed(2)} km');
    });

    test('Filter by fast chargers (>50kW)', () async {
      final stations = await service.getChargingStations(
        latitude: testLatitude,
        longitude: testLongitude,
        radiusKm: testRadius,
      );

      final fastChargers =
          stations.where((s) => s.powerKw >= 50).toList();

      expect(fastChargers, isNotEmpty);
      for (var station in fastChargers.take(3)) {
        print('⚡ ${station.name} - ${station.powerKw}kW');
      }
    });

    test('Filter by charger type (CCS)', () async {
      final stations = await service.getChargingStations(
        latitude: testLatitude,
        longitude: testLongitude,
        radiusKm: testRadius,
      );

      final ccsChargers = stations
          .where((s) => s.plugTypes.contains('CCS'))
          .toList();

      expect(ccsChargers, isNotEmpty);
      print('✅ Found ${ccsChargers.length} CCS chargers');
    });

    test('Find cheapest station', () async {
      final stations = await service.getChargingStations(
        latitude: testLatitude,
        longitude: testLongitude,
        radiusKm: testRadius,
      );

      if (stations.isEmpty) {
        print('⚠️  No stations found for comparison');
        return;
      }

      final cheapest = stations.reduce(
        (a, b) => a.pricePerKwh < b.pricePerKwh ? a : b,
      );

      print('💰 Cheapest station: ${cheapest.name} (${cheapest.pricePerKwh}€/kWh)');
      expect(cheapest.pricePerKwh, greaterThan(0));
    });

    test('Find most expensive station', () async {
      final stations = await service.getChargingStations(
        latitude: testLatitude,
        longitude: testLongitude,
        radiusKm: testRadius,
      );

      if (stations.isEmpty) {
        print('⚠️  No stations found for comparison');
        return;
      }

      final mostExpensive = stations.reduce(
        (a, b) => a.pricePerKwh > b.pricePerKwh ? a : b,
      );

      print('💸 Most expensive station: ${mostExpensive.name} '
          '(${mostExpensive.pricePerKwh}€/kWh)');
      expect(mostExpensive.pricePerKwh, greaterThan(0));
    });

    test('Price range analysis', () async {
      final stations = await service.getChargingStations(
        latitude: testLatitude,
        longitude: testLongitude,
        radiusKm: testRadius,
      );

      if (stations.isEmpty) return;

      final prices = stations.map((s) => s.pricePerKwh).toList();
      final avgPrice = prices.reduce((a, b) => a + b) / prices.length;
      final minPrice = prices.reduce((a, b) => a < b ? a : b);
      final maxPrice = prices.reduce((a, b) => a > b ? a : b);

      print('📊 Price Analysis:');
      print('   Min: €${minPrice.toStringAsFixed(2)}/kWh');
      print('   Avg: €${avgPrice.toStringAsFixed(2)}/kWh');
      print('   Max: €${maxPrice.toStringAsFixed(2)}/kWh');
      print('   Range: €${(maxPrice - minPrice).toStringAsFixed(2)}/kWh');
    });

    test('Availability check', () async {
      final stations = await service.getChargingStations(
        latitude: testLatitude,
        longitude: testLongitude,
        radiusKm: testRadius,
      );

      if (stations.isEmpty) return;

      final available = stations.where((s) => s.available).length;
      final unavailable = stations.length - available;

      print('🔋 Availability:');
      print('   Available: $available');
      print('   Unavailable: $unavailable');
      print('   Availability Rate: ${((available / stations.length) * 100).toStringAsFixed(1)}%');
    });

    test('Operator diversity', () async {
      final stations = await service.getChargingStations(
        latitude: testLatitude,
        longitude: testLongitude,
        radiusKm: testRadius,
      );

      if (stations.isEmpty) return;

      final operators = <String>{};
      for (var station in stations) {
        operators.add(station.operator);
      }

      print('🏢 Operator Diversity: ${operators.length} operators');
      for (var op in operators.toList().take(5)) {
        final count = stations.where((s) => s.operator == op).length;
        print('   • $op: $count stations');
      }
    });
  });
}
