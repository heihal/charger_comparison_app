import 'dart:math';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';
import 'package:lataus_hinta/models/charging_station.dart';

class ChargingService {
  /// Real Finnish EV Charging API
  /// Digitraffic AFIR API - Official Finnish infrastructure data (FREE - no API key)
  /// Uses correct v1 endpoints with GeoJSON format
  
  // Production endpoints
  static const String baseUrl = 'https://afir.digitraffic.fi/api/charging-network/v1';
  static const String digitrafficLocationsUrl = '$baseUrl/locations';
  static const String digitrafficStatusUrl = '$baseUrl/locations/statuses';
  static const String digitrafficTariffsUrl = '$baseUrl/tariffs';
  static const String digitrafficOperatorsUrl = '$baseUrl/operators';
  static const String openChargeMapBaseUrl = 'https://api.openchargemap.io/v3';
  static const String openChargeMapPoiUrl = '$openChargeMapBaseUrl/poi';
  
  Future<List<ChargingStation>> getChargingStations({
    required double latitude,
    required double longitude,
    required double radiusKm,
  }) async {
    final digitrafficFuture = _fetchFromDigitraffic(
      latitude,
      longitude,
      radiusKm,
    ).catchError((e) {
      print('❌ Digitraffic API error: $e');
      return <ChargingStation>[];
    });

    final openChargeMapFuture = _fetchFromOpenChargeMap(
      latitude,
      longitude,
      radiusKm,
    ).catchError((e) {
      print('❌ Open Charge Map error: $e');
      return <ChargingStation>[];
    });

    final results = await Future.wait([
      digitrafficFuture,
      openChargeMapFuture,
    ]);

    final digitrafficStations = results[0];
    final openChargeMapStations = results[1];
    final mergedStations = _mergeStationLists(
      digitrafficStations,
      openChargeMapStations,
    );

    if (mergedStations.isNotEmpty) {
      print('✅ Loaded ${digitrafficStations.length} AFIR stations and ${openChargeMapStations.length} Open Charge Map stations');
      print('✅ Returning ${mergedStations.length} merged stations');
      return mergedStations;
    }

    print('⚠️ No stations found in either API, using fallback mock data');
    return _getMockChargingStations(latitude, longitude);
  }

  Future<List<ChargingStation>> _fetchFromOpenChargeMap(
    double latitude,
    double longitude,
    double radiusKm,
  ) async {
    final apiKey = _openChargeMapApiKey();
    if (apiKey == null) {
      print('⚠️ Open Charge Map API key is missing');
      return const [];
    }

    try {
      print('🔄 Fetching from Open Charge Map...');
      final searchPlans = [
        {
          'countrycode': 'FI',
          'distance': radiusKm.toStringAsFixed(1),
        },
        {
          'distance': '300',
        },
      ];

      for (final searchPlan in searchPlans) {
        final queryParameters = <String, String>{
          'output': 'json',
          'client': 'LatausVayla',
          'key': apiKey,
          'latitude': latitude.toStringAsFixed(6),
          'longitude': longitude.toStringAsFixed(6),
          'distanceunit': 'km',
          'maxresults': '200',
          ...searchPlan,
        };

        final response = await http.get(
          Uri.parse(openChargeMapPoiUrl).replace(queryParameters: queryParameters),
          headers: const {
            'Accept': 'application/json',
            'User-Agent': 'LatausVayla/1.0',
          },
        ).timeout(const Duration(seconds: 20));

        if (response.statusCode != 200) {
          throw Exception('Open Charge Map returned ${response.statusCode}');
        }

        final decoded = jsonDecode(response.body);
        if (decoded is! List || decoded.isEmpty) {
          print('⚠️ Open Charge Map search returned no stations for ${searchPlan['countrycode'] ?? 'broader search'}');
          continue;
        }

        final stations = <ChargingStation>[];
        for (final item in decoded) {
          if (item is! Map) continue;
          final station = _parseOpenChargeMapStation(
            Map<String, dynamic>.from(item),
            latitude,
            longitude,
            radiusKm,
          );
          if (station != null) {
            stations.add(station);
          }
        }

        if (stations.isNotEmpty) {
          print('📍 Found ${stations.length} Open Charge Map stations within ${radiusKm}km radius');
          return stations;
        }
      }

      return const [];
    } catch (e) {
      print('Open Charge Map fetch error: $e');
      rethrow;
    }
  }

  /// Fetch from Digitraffic AFIR API (Official Finnish EV infrastructure)
  /// Free API, no authentication needed, returns real-time data in GeoJSON format
  Future<List<ChargingStation>> _fetchFromDigitraffic(
    double latitude,
    double longitude,
    double radiusKm,
  ) async {
    try {
      // Use the locations endpoint which returns all charging point locations
      print('🔄 Fetching from Digitraffic AFIR API...');
      final response = await http
          .get(
            Uri.parse(digitrafficLocationsUrl),
            headers: {
              'Accept': 'application/json',
              'Accept-Encoding': 'gzip, deflate',
            },
          )
          .timeout(const Duration(seconds: 15));

      print('📡 Response status: ${response.statusCode}');
      print('📡 Response length: ${response.body.length} bytes');
      
      if (response.statusCode == 200) {
        // Debug: print first 200 chars
        print('📡 Response preview: ${response.body.substring(0, (response.body.length > 200 ? 200 : response.body.length))}');
        
        final Map<String, dynamic> geojson = jsonDecode(response.body);
        // GeoJSON structure: { "type": "FeatureCollection", "features": [...] }
        final List<dynamic> features = geojson['features'] ?? [];
        final tariffLookup = await _fetchTariffLookup();
        final statusesByEvseId = await _fetchStatusesByEvseId();
        final operatorDirectory = await _fetchOperatorDirectory();
        print(
          '💶 Tariff lookup loaded: byId=${tariffLookup.pricesById.length}, byOperator=${tariffLookup.infoByOperator.length}',
        );
        print('🏢 Operator directory loaded: ${operatorDirectory.length}');
        
        print('📍 Found ${features.length} features in response');

        final stations = <ChargingStation>[];
        for (var feature in features) {
          final station = _parseDigitrafficStation(
            feature,
            latitude,
            longitude,
            radiusKm,
            tariffLookup,
            statusesByEvseId,
            operatorDirectory,
          );
          if (station != null) {
            stations.add(station);
          }
        }
        print('🎯 Filtered to ${stations.length} stations within ${radiusKm}km radius');
        return stations;
      } else {
        throw Exception('Digitraffic API returned ${response.statusCode}: ${response.body.substring(0, (response.body.length > 100 ? 100 : response.body.length))}');
      }
    } catch (e) {
      print('Digitraffic fetch error: $e');
      rethrow;
    }
  }

  /// Parse Digitraffic GeoJSON feature
  /// GeoJSON format: { "type": "Feature", "geometry": { "type": "Point", "coordinates": [lon, lat] }, "properties": {...} }
/// Parse Digitraffic GeoJSON feature with 2026 Localized String support
  ChargingStation? _parseDigitrafficStation(
    Map<String, dynamic> feature,
    double userLat,
    double userLon,
    double radiusKm,
    _TariffLookup tariffLookup,
    Map<String, String> statusesByEvseId,
    Map<String, _OperatorInfo> operatorDirectory,
  ) {
    try {
      final geometry = feature['geometry'] as Map<String, dynamic>?;
      final coordinates = geometry?['coordinates'] as List<dynamic>?;
      
      if (coordinates == null || coordinates.length < 2) return null;

      // GeoJSON is [Longitude, Latitude]
      final double lon = (coordinates[0] as num).toDouble();
      final double lat = (coordinates[1] as num).toDouble();

      final distance = calculateDistance(userLat, userLon, lat, lon);
      if (distance > radiusKm) return null;

      final properties = feature['properties'] as Map<String, dynamic>? ?? {};

      // FIX: Use _safeString to handle {fi: "...", en: "..."} maps
      final String id = properties['id']?.toString() ?? 'unknown';
      final String name = _safeString(properties['name'], 'Latausasema');
      final String address = _safeString(properties['address'], 'Osoite tuntematon');
      
      // Fix Operator parsing
      String operatorName = 'Independent';
      final opData = properties['operator'];
      String? operatorCountryCode;
      String? operatorPartyId;
      String? operatorWebsite;
      if (opData is Map) {
        // Digitraffic 2026 often nests name inside 'details' or directly
        operatorName = _safeString(opData['details']?['name'] ?? opData['name'], 'Independent');
        operatorWebsite = opData['details']?['website']?.toString() ?? opData['website']?.toString();
        operatorCountryCode = opData['countryCode']?.toString();
        operatorPartyId = opData['partyId']?.toString();
        final operatorId = opData['id']?.toString();
        if ((operatorCountryCode == null || operatorPartyId == null) &&
            operatorId != null &&
            operatorId.contains('*')) {
          final parts = operatorId.split('*');
          if (parts.length == 2) {
            operatorCountryCode ??= parts[0];
            operatorPartyId ??= parts[1];
          }
        }
      } else if (opData is String) {
        operatorName = opData;
      }
      final operatorKey = _operatorKey(operatorCountryCode, operatorPartyId);
      final directoryInfo = operatorKey == null ? null : operatorDirectory[operatorKey];
      if ((operatorName == 'Independent' || operatorName.trim().isEmpty) &&
          directoryInfo != null) {
        operatorName = directoryInfo.name;
      }
      operatorWebsite ??= directoryInfo?.website;

      // Extract charger info from EVSEs
      final List<dynamic> evses = properties['evses'] ?? [];
      final plugTypes = <String>{};
      final connectorCounts = <String, int>{};
      final typePrices = <String, double>{};
      final typePricingComponents = <String, List<String>>{};
      final typeSpeedsKw = <String, int>{};
      final typeVoltagesV = <String, int>{};
      final capabilities = <String>{};
      double maxPowerKw = 0;
      int maxVoltageV = 0;
      double? parsedStationPrice;
      int totalEvses = 0;
      int availableEvses = 0;
      int knownEvseStatuses = 0;
      final evseStatusCounts = <String, int>{};

      for (var evse in evses) {
        if (evse is! Map) continue;
        totalEvses++;

        final evseId = evse['id']?.toString();
        final evseStatus = evseId == null ? null : statusesByEvseId[evseId];
        if (evseStatus != null && evseStatus.isNotEmpty) {
          knownEvseStatuses++;
          evseStatusCounts[evseStatus] = (evseStatusCounts[evseStatus] ?? 0) + 1;
          if (_isEvseAvailable(evseStatus)) {
            availableEvses++;
          }
        }

        final evseCapabilities = (evse['capabilities'] as List?) ?? const [];
        for (final capability in evseCapabilities) {
          final value = capability?.toString();
          if (value != null && value.isNotEmpty) {
            capabilities.add(value);
          }
        }
        
        final connectors = evse['connectors'] ?? [];
        for (var connector in connectors) {
          if (connector is! Map) continue;
          // Standard is usually a String in 2026 AFIR
          final type = connector['standard']?.toString() ?? '';
          final normalizedStandard = type.toUpperCase();
          String? normalizedType;
          if (normalizedStandard.contains('COMBO') ||
              normalizedStandard.contains('CCS') ||
              normalizedStandard.contains('T2_COMBO')) {
            normalizedType = 'CCS';
          } else if (normalizedStandard.contains('CHADEMO')) {
            normalizedType = 'CHAdeMO';
          } else if (normalizedStandard.contains('IEC_62196_T2') ||
              normalizedStandard.contains('TYPE_2') ||
              normalizedStandard.contains('TYPE2') ||
              normalizedStandard.endsWith('_T2')) {
            normalizedType = 'Type 2';
          }

          if (normalizedType != null) {
            plugTypes.add(normalizedType);
            connectorCounts[normalizedType] =
                (connectorCounts[normalizedType] ?? 0) + 1;

            final connectorPower =
                _readNum(connector, ['maxElectricPower', 'max_electric_power']) ??
                _readNum(evse, ['maxElectricPower', 'max_electric_power']) ??
                22;
            final normalizedPowerKw = _normalizePowerKw(connectorPower);
            final previous = typeSpeedsKw[normalizedType] ?? 0;
            final roundedPower = normalizedPowerKw.round();
            if (roundedPower > previous) {
              typeSpeedsKw[normalizedType] = roundedPower;
            }
            if (normalizedPowerKw > maxPowerKw) {
              maxPowerKw = normalizedPowerKw;
            }

            final connectorVoltage =
                _readNum(connector, ['maxVoltage', 'max_voltage']) ??
                _readNum(evse, ['maxVoltage', 'max_voltage']) ??
                400;
            final roundedVoltage = connectorVoltage.round();
            final previousVoltage = typeVoltagesV[normalizedType] ?? 0;
            if (roundedVoltage > previousVoltage) {
              typeVoltagesV[normalizedType] = roundedVoltage;
            }
            if (roundedVoltage > maxVoltageV) {
              maxVoltageV = roundedVoltage;
            }

            final connectorTariffPrice =
              _resolveTariffInfo(
                connector['tariffIds'],
                tariffLookup,
                operatorKey,
              );
            final evseTariffPrice =
              _resolveTariffInfo(
                evse['tariffIds'],
                tariffLookup,
                operatorKey,
              );
            final connectorPrice = _extractPricePerKwh(connector);
            final evsePrice = _extractPricePerKwh(evse);
            final operatorFallbackPrice =
              operatorKey == null ? null : tariffLookup.infoByOperator[operatorKey];
            final candidateInfo = connectorTariffPrice ??
                evseTariffPrice ??
                operatorFallbackPrice;
            final candidatePrice = candidateInfo?.energyPrice ??
                connectorPrice ??
                evsePrice;
            if (candidatePrice != null && candidatePrice > 0) {
              typePrices[normalizedType] = candidatePrice;
              if (candidateInfo != null && candidateInfo.components.isNotEmpty) {
                typePricingComponents[normalizedType] = candidateInfo.components;
              }
              parsedStationPrice ??= candidatePrice;
            }
          }
        }

        final power =
            _readNum(evse, ['maxElectricPower', 'max_electric_power']) ?? 0;
        final normalizedPower = _normalizePowerKw(power);
        if (normalizedPower > maxPowerKw) maxPowerKw = normalizedPower;

        final evsePrice = _extractPricePerKwh(evse);
        if (evsePrice != null && evsePrice > 0) {
          parsedStationPrice ??= evsePrice;
        }
      }

      if ((parsedStationPrice == null || parsedStationPrice <= 0) &&
          operatorKey != null) {
        final operatorFallbackPrice = tariffLookup.infoByOperator[operatorKey];
        if (operatorFallbackPrice != null && operatorFallbackPrice.energyPrice > 0) {
          parsedStationPrice = operatorFallbackPrice.energyPrice;
        }
      }

      if (plugTypes.isEmpty) plugTypes.add('Type 2');

      final hasStationPrice = parsedStationPrice != null && parsedStationPrice > 0;
      final stationPrice = hasStationPrice ? parsedStationPrice : 0.0;
      final pricingComponents = typePricingComponents.values
          .expand((components) => components)
          .toSet()
          .toList()
        ..sort();
      final hasMultiComponentPricing = typePricingComponents.values
          .any((components) => components.length > 1);
      final hasAvailabilityData = knownEvseStatuses > 0;
      final stationAvailable = hasAvailabilityData ? availableEvses > 0 : true;
      for (final type in plugTypes) {
        if (hasStationPrice) {
          typePrices[type] = typePrices[type] ?? stationPrice;
        }
        typeSpeedsKw[type] = typeSpeedsKw[type] ?? (maxPowerKw > 0 ? maxPowerKw.toInt() : 22);
        typeVoltagesV[type] = typeVoltagesV[type] ?? (maxVoltageV > 0 ? maxVoltageV : 400);
      }

      return ChargingStation(
        id: id,
        name: name,
        dataSource: 'AFIR',
        operator: operatorName,
        operatorWebsite: operatorWebsite,
        latitude: lat,
        longitude: lon,
        pricePerKwh: stationPrice,
        hasPrice: hasStationPrice,
        available: stationAvailable,
        plugTypes: plugTypes.toList(),
        connectorCounts: connectorCounts,
        typePrices: typePrices,
        typePricingComponents: typePricingComponents,
        typeSpeedsKw: typeSpeedsKw,
        typeVoltagesV: typeVoltagesV,
        capabilities: capabilities.toList()..sort(),
        hasMultiComponentPricing: hasMultiComponentPricing,
        pricingComponents: pricingComponents,
        hasAvailabilityData: hasAvailabilityData,
        availableEvses: availableEvses,
        totalEvses: totalEvses,
        evseStatusCounts: evseStatusCounts,
        powerKw: maxPowerKw > 0 ? maxPowerKw.toInt() : 22,
        voltageV: maxVoltageV > 0 ? maxVoltageV : 400,
        address: address,
      );
    } catch (e) {
      // This will now tell you which station ID failed so you can debug
      print('❌ Error parsing station ${feature['properties']?['id']}: $e');
      return null;
    }
  }

  Future<_TariffLookup> _fetchTariffLookup() async {
    try {
      final headers = {
        'Accept': 'application/json',
        'Accept-Encoding': 'gzip, deflate',
      };

      final pricesById = <String, double>{};
      final infoById = <String, _TariffInfo>{};
      final infoByOperator = <String, _TariffInfo>{};
      final latestByOperator = <String, DateTime>{};

      void ingestTariffs(List<dynamic> tariffs) {
        for (final tariff in tariffs) {
          if (tariff is! Map) continue;
          final tariffId = tariff['id']?.toString();
          final tariffInfo = _buildTariffInfo(tariff);
          if (tariffInfo == null || tariffInfo.energyPrice <= 0) {
            continue;
          }

          if (tariffId != null && tariffId.isNotEmpty) {
            infoById[tariffId.toLowerCase()] = tariffInfo;
            pricesById[tariffId.toLowerCase()] = tariffInfo.energyPrice;
          }

          final operatorKey = _operatorKey(
            tariff['countryCode']?.toString(),
            tariff['partyId']?.toString(),
          );
          if (operatorKey == null) {
            continue;
          }

          final startDateRaw = tariff['startDateTime']?.toString();
          final startDate =
              startDateRaw == null ? null : DateTime.tryParse(startDateRaw);
          final previous = latestByOperator[operatorKey];
          if (previous == null || (startDate != null && startDate.isAfter(previous))) {
            latestByOperator[operatorKey] = startDate ?? previous ?? DateTime.fromMillisecondsSinceEpoch(0);
            infoByOperator[operatorKey] = tariffInfo;
          }
        }
      }

      // Prefer full snapshot so we do not miss tariff IDs that are outside page 1.
      final snapshotResponse = await http
          .get(Uri.parse('$digitrafficTariffsUrl/all'), headers: headers)
          .timeout(const Duration(seconds: 20));

      if (snapshotResponse.statusCode == 200) {
        final json = jsonDecode(snapshotResponse.body) as Map<String, dynamic>;
        final tariffs = (json['tariffs'] as List?) ?? const [];
        ingestTariffs(tariffs);

        return _TariffLookup(
          pricesById: pricesById,
          infoById: infoById,
          infoByOperator: infoByOperator,
        );
      }

      // Fallback: cursor-based pagination via regular endpoint.
      String? cursor;
      do {
        final uri = cursor == null
            ? Uri.parse('$digitrafficTariffsUrl?limit=500')
            : Uri.parse('$digitrafficTariffsUrl?limit=500&cursor=$cursor');

        final response = await http
            .get(uri, headers: headers)
            .timeout(const Duration(seconds: 15));

        if (response.statusCode != 200) {
          break;
        }

        final json = jsonDecode(response.body) as Map<String, dynamic>;
        final tariffs = (json['tariffs'] as List?) ?? const [];
        ingestTariffs(tariffs);

        final pagination = json['pagination'];
        cursor = (pagination is Map) ? pagination['nextCursor']?.toString() : null;
      } while (cursor != null && cursor.isNotEmpty);

      return _TariffLookup(
        pricesById: pricesById,
        infoById: infoById,
        infoByOperator: infoByOperator,
      );
    } catch (_) {
      return const _TariffLookup();
    }
  }

  Future<Map<String, _OperatorInfo>> _fetchOperatorDirectory() async {
    try {
      final response = await http
          .get(
            Uri.parse(digitrafficOperatorsUrl),
            headers: {
              'Accept': 'application/json',
              'Accept-Encoding': 'gzip, deflate',
            },
          )
          .timeout(const Duration(seconds: 15));

      if (response.statusCode != 200) {
        return const {};
      }

      final json = jsonDecode(response.body) as Map<String, dynamic>;
      final operators = (json['operators'] as List?) ?? const [];
      final map = <String, _OperatorInfo>{};

      for (final item in operators) {
        if (item is! Map) continue;

        final countryCode = item['countryCode']?.toString();
        final partyId = item['partyId']?.toString();
        final key = _operatorKey(countryCode, partyId);
        if (key == null) continue;

        final details = item['details'];
        final name = _safeString(
          details is Map ? details['name'] : item['name'],
          'Independent',
        );
        final website = details is Map ? details['website']?.toString() : null;
        map[key] = _OperatorInfo(name: name, website: website);
      }

      return map;
    } catch (_) {
      return const {};
    }
  }

  Future<Map<String, String>> _fetchStatusesByEvseId() async {
    try {
      final response = await http
          .get(
            Uri.parse('$digitrafficStatusUrl?limit=500'),
            headers: {
              'Accept': 'application/json',
              'Accept-Encoding': 'gzip, deflate',
            },
          )
          .timeout(const Duration(seconds: 15));

      if (response.statusCode != 200) {
        return const {};
      }

      final json = jsonDecode(response.body) as Map<String, dynamic>;
      final statuses = (json['statuses'] as List?) ?? const [];
      final map = <String, String>{};

      for (final item in statuses) {
        if (item is! Map) continue;
        final evseId = item['evseId']?.toString();
        final status = item['status']?.toString();
        if (evseId == null || evseId.isEmpty || status == null || status.isEmpty) {
          continue;
        }
        map[evseId] = status;
      }

      return map;
    } catch (_) {
      return const {};
    }
  }

  bool _isEvseAvailable(String status) {
    switch (status.toUpperCase()) {
      case 'AVAILABLE':
      case 'RESERVABLE':
        return true;
      default:
        return false;
    }
  }

  double _normalizePowerKw(double rawPower) {
    // AFIR maxElectricPower is often in watts; convert when values are clearly W-scale.
    return rawPower > 1000 ? rawPower / 1000 : rawPower;
  }

  _TariffInfo? _resolveTariffInfo(
    dynamic tariffIds,
    _TariffLookup tariffLookup,
    String? operatorKey,
  ) {
    if (tariffIds is List) {
      for (final id in tariffIds) {
        final key = id?.toString().toLowerCase();
        if (key == null || key.isEmpty) {
          continue;
        }
        final info = tariffLookup.infoById[key];
        if (info != null && info.energyPrice > 0) {
          return info;
        }
      }
    }

    if (operatorKey != null) {
      return tariffLookup.infoByOperator[operatorKey];
    }

    return null;
  }

  String? _operatorKey(String? countryCode, String? partyId) {
    if (countryCode == null || partyId == null) {
      return null;
    }

    final country = countryCode.trim().toUpperCase();
    final party = partyId.trim().toUpperCase();
    if (country.isEmpty || party.isEmpty) {
      return null;
    }

    return '$country|$party';
  }

  String? _openChargeMapApiKey() {
    final key = dotenv.env['OPENCHARGING_API_KEY']?.trim();
    if (key == null || key.isEmpty || key.startsWith('YOUR_')) {
      return null;
    }
    return key;
  }

  ChargingStation? _parseOpenChargeMapStation(
    Map<String, dynamic> poi,
    double userLat,
    double userLon,
    double radiusKm,
  ) {
    try {
      final addressInfo = poi['AddressInfo'] is Map
          ? Map<String, dynamic>.from(poi['AddressInfo'] as Map)
          : <String, dynamic>{};
      final connections = poi['Connections'] is List ? poi['Connections'] as List : const [];
      final operatorInfo = poi['OperatorInfo'] is Map
          ? Map<String, dynamic>.from(poi['OperatorInfo'] as Map)
          : <String, dynamic>{};
      final statusType = poi['StatusType'] is Map
          ? Map<String, dynamic>.from(poi['StatusType'] as Map)
          : <String, dynamic>{};

      final lat = _readNum(addressInfo, ['Latitude', 'latitude']);
      final lon = _readNum(addressInfo, ['Longitude', 'longitude']);
      if (lat == null || lon == null) {
        return null;
      }

      final distance = calculateDistance(userLat, userLon, lat, lon);
      if (distance > radiusKm) {
        return null;
      }

      final poiId = poi['ID']?.toString() ?? 'ocm_unknown';
      final siteTitle = _safeString(
        addressInfo['Title'] ?? addressInfo['AddressLine1'] ?? poi['GeneralComments'],
        'Open Charge Map station',
      );
      final operatorName = _safeString(
        operatorInfo['Title'] ?? operatorInfo['WebsiteURL'],
        'Open Charge Map',
      );
      final operatorWebsite = operatorInfo['WebsiteURL']?.toString();

      final plugTypes = <String>{};
      final connectorCounts = <String, int>{};
      final typeSpeedsKw = <String, int>{};
      final typeVoltagesV = <String, int>{};
      final capabilities = <String>{};
      double maxPowerKw = 0;
      int maxVoltageV = 0;
      int totalEvses = 0;
      int availableEvses = 0;
      int knownConnectionStatuses = 0;

      for (final connection in connections) {
        if (connection is! Map) continue;
        final conn = Map<String, dynamic>.from(connection);
        final quantity = _readNum(conn, ['Quantity', 'quantity'])?.round() ?? 1;
        totalEvses += quantity;

        final connectionStatus = conn['StatusType'] is Map
            ? Map<String, dynamic>.from(conn['StatusType'] as Map)
            : <String, dynamic>{};
        final isOperational = (connectionStatus['IsOperational'] == true) ||
            (connectionStatus['isOperational'] == true) ||
            (conn['StatusTypeID']?.toString() == '50');
        if (connectionStatus.isNotEmpty || conn['StatusTypeID'] != null) {
          knownConnectionStatuses++;
          if (isOperational) {
            availableEvses += quantity;
          }
        }

        final connectionType = conn['ConnectionType'] is Map
            ? Map<String, dynamic>.from(conn['ConnectionType'] as Map)
            : <String, dynamic>{};
        final connectionLabel = _safeString(
          connectionType['FormalName'] ?? connectionType['Title'] ?? conn['Comments'],
          'Type 2',
        );
        final normalizedType = _normalizeConnectorType(connectionLabel);
        plugTypes.add(normalizedType);
        connectorCounts[normalizedType] = (connectorCounts[normalizedType] ?? 0) + quantity;

        final powerKw = _readNum(conn, ['PowerKW', 'powerKW']) ?? 0;
        if (powerKw > maxPowerKw) {
          maxPowerKw = powerKw;
        }
        final voltageV = _readNum(conn, ['Voltage', 'voltage'])?.round() ?? 0;
        if (voltageV > maxVoltageV) {
          maxVoltageV = voltageV;
        }
        final roundedPower = powerKw.round();
        if (roundedPower > (typeSpeedsKw[normalizedType] ?? 0)) {
          typeSpeedsKw[normalizedType] = roundedPower;
        }
        if (voltageV > (typeVoltagesV[normalizedType] ?? 0)) {
          typeVoltagesV[normalizedType] = voltageV;
        }

        final comments = conn['Comments']?.toString();
        if (comments != null && comments.trim().isNotEmpty) {
          capabilities.add(comments.trim());
        }
      }

      final usageCost = poi['UsageCost']?.toString().trim() ?? '';
      final statusIsOperational = statusType['IsOperational'] == true || statusType['isOperational'] == true;
      final hasAvailabilityData = knownConnectionStatuses > 0 || statusType.isNotEmpty;
      final available = hasAvailabilityData
          ? (availableEvses > 0 || statusIsOperational)
          : true;

      if (plugTypes.isEmpty) {
        plugTypes.add('Type 2');
      }

      return ChargingStation(
        id: poiId,
        name: siteTitle,
        dataSource: 'Open Charge Map',
        operator: operatorName,
        operatorWebsite: operatorWebsite,
        latitude: lat,
        longitude: lon,
        pricePerKwh: 0.0,
        hasPrice: false,
        available: available,
        plugTypes: plugTypes.toList()..sort(),
        connectorCounts: connectorCounts,
        typePrices: const {},
        typePricingComponents: const {},
        typeSpeedsKw: typeSpeedsKw,
        typeVoltagesV: typeVoltagesV,
        capabilities: capabilities.toList()..sort(),
        hasMultiComponentPricing: false,
        pricingComponents: usageCost.isNotEmpty ? [usageCost] : const [],
        hasAvailabilityData: hasAvailabilityData,
        availableEvses: availableEvses,
        totalEvses: totalEvses,
        evseStatusCounts: const {},
        powerKw: maxPowerKw > 0 ? maxPowerKw.round() : 22,
        voltageV: maxVoltageV > 0 ? maxVoltageV : 400,
        address: _buildOpenChargeMapAddress(addressInfo),
      );
    } catch (e) {
      print('❌ Error parsing Open Charge Map POI ${poi['ID']}: $e');
      return null;
    }
  }

  String _normalizeConnectorType(String label) {
    final normalized = label.toUpperCase();
    if (normalized.contains('COMBO') || normalized.contains('CCS') || normalized.contains('T2_COMBO')) {
      return 'CCS';
    }
    if (normalized.contains('CHADEMO')) {
      return 'CHAdeMO';
    }
    if (normalized.contains('IEC 62196-2') ||
        normalized.contains('TYPE 2') ||
        normalized.contains('TYPE2') ||
        normalized.contains('MENNEKES') ||
        normalized.contains('T2')) {
      return 'Type 2';
    }
    return label;
  }

  String _buildOpenChargeMapAddress(Map<String, dynamic> addressInfo) {
    final parts = [
      addressInfo['AddressLine1']?.toString(),
      addressInfo['AddressLine2']?.toString(),
      addressInfo['Town']?.toString(),
      addressInfo['Postcode']?.toString(),
    ].where((part) => part != null && part.trim().isNotEmpty).cast<String>().toList();

    if (parts.isEmpty) {
      return 'No address available';
    }

    return parts.map((part) => part.trim()).join(', ');
  }

  List<ChargingStation> _mergeStationLists(
    List<ChargingStation> digitrafficStations,
    List<ChargingStation> openChargeMapStations,
  ) {
    final merged = <ChargingStation>[];
    final seenKeys = <String>{};

    void addStation(ChargingStation station) {
      final key = _stationMergeKey(station);
      if (seenKeys.add(key)) {
        merged.add(station);
      }
    }

    for (final station in digitrafficStations) {
      addStation(station);
    }

    for (final station in openChargeMapStations) {
      addStation(station);
    }

    return merged;
  }

  String _stationMergeKey(ChargingStation station) {
    final name = station.name.trim().toLowerCase();
    final operator = station.operator.trim().toLowerCase();
    final lat = station.latitude.toStringAsFixed(4);
    final lon = station.longitude.toStringAsFixed(4);
    return '$name|$operator|$lat|$lon';
  }

  /// HELPER: The "Magic Fix" for the _JsonMap error
  /// Checks if value is a String or a Map with localized versions
  String _safeString(dynamic value, String fallback) {
    if (value == null) return fallback;
    if (value is String) return value;
    if (value is Map) {
      // Priority: Finnish -> English -> Swedish -> any first key
      return value['fi']?.toString() ?? 
             value['en']?.toString() ?? 
             value['sv']?.toString() ??
             value.values.first?.toString() ?? 
             fallback;
    }
    return value.toString();
  }
  double? _readNum(Map<dynamic, dynamic> map, List<String> keys) {
    for (final key in keys) {
      final value = map[key];
      if (value is num) {
        return value.toDouble();
      }
      if (value is String) {
        final normalized = value.replaceAll(',', '.').trim();
        final parsed = double.tryParse(normalized);
        if (parsed != null) {
          return parsed;
        }
      }
    }
    return null;
  }

  // Attempts to find a per-kWh tariff from common AFIR/OCPP field shapes.
  double? _extractPricePerKwh(Map<dynamic, dynamic> source) {
    final direct = _readNum(source, [
      'pricePerKwh',
      'price_per_kwh',
      'price',
      'energyPrice',
      'energy_price',
    ]);
    if (direct != null && direct > 0) {
      return direct;
    }

    final tariff = source['tariff'];
    final tariffPrice = _extractFromTariffObject(tariff);
    if (tariffPrice != null && tariffPrice > 0) {
      return tariffPrice;
    }

    final tariffs = source['tariffs'];
    if (tariffs is List) {
      for (final item in tariffs) {
        final price = _extractFromTariffObject(item);
        if (price != null && price > 0) {
          return price;
        }
      }
    }

    return null;
  }

  double? _extractFromTariffObject(dynamic tariff) {
    if (tariff is! Map) {
      return null;
    }

    final fromTopLevel = _readNum(
      tariff,
      ['pricePerKwh', 'price_per_kwh', 'energyPrice', 'energy_price', 'price'],
    );
    if (fromTopLevel != null && fromTopLevel > 0) {
      return fromTopLevel;
    }

    final elements = tariff['elements'];
    if (elements is List) {
      for (final element in elements) {
        if (element is! Map) continue;
        final priceComponents = element['priceComponents'] ?? element['price_components'];
        if (priceComponents is! List) continue;

        for (final component in priceComponents) {
          if (component is! Map) continue;
          final type = component['type']?.toString().toUpperCase();
          if (type == 'ENERGY') {
            final price = _readNum(component, ['price', 'amount', 'value']);
            if (price != null && price > 0) {
              return price;
            }
          }
        }
      }
    }

    return null;
  }

  _TariffInfo? _buildTariffInfo(dynamic tariff) {
    final energyPrice = _extractFromTariffObject(tariff);
    if (energyPrice == null || energyPrice <= 0) {
      return null;
    }

    final components = _extractTariffComponents(tariff);
    return _TariffInfo(energyPrice: energyPrice, components: components);
  }

  List<String> _extractTariffComponents(dynamic tariff) {
    if (tariff is! Map) {
      return const [];
    }

    final lines = <String>{};
    final elements = tariff['elements'];
    if (elements is! List) {
      return const [];
    }

    for (final element in elements) {
      if (element is! Map) continue;
      final restrictions = element['restrictions'];
      final restrictionParts = <String>[];
      if (restrictions is Map) {
        final startTime = restrictions['startTime']?.toString();
        final endTime = restrictions['endTime']?.toString();
        if (startTime != null && endTime != null) {
          restrictionParts.add('$startTime-$endTime');
        }
        final minDuration = restrictions['minDuration'];
        if (minDuration != null) {
          restrictionParts.add('min ${minDuration}s');
        }
      }

      final priceComponents = element['priceComponents'] ?? element['price_components'];
      if (priceComponents is! List) continue;
      for (final component in priceComponents) {
        if (component is! Map) continue;
        final type = component['type']?.toString().toUpperCase();
        final price = _readNum(component, ['price', 'amount', 'value']);
        if (type == null || type.isEmpty || price == null || price <= 0) {
          continue;
        }

        final base = '$type ${price.toStringAsFixed(2)}';
        if (restrictionParts.isEmpty) {
          lines.add(base);
        } else {
          lines.add('$base (${restrictionParts.join(', ')})');
        }
      }
    }

    return lines.toList()..sort();
  }

  List<ChargingStation> _getMockChargingStations(
    double lat,
    double lon,
  ) {
    final stations = [
      // Helsinki - Kamppi (ABC Fast Charging)
      ChargingStation(
        id: 'fin_abc_hki_kamppi',
        name: 'ABC Kamppi',
        dataSource: 'Mock',
        operator: 'ABC',
        latitude: 60.1690,
        longitude: 24.9385,
        pricePerKwh: 0.59,
        available: true,
        plugTypes: ['CCS'],
        powerKw: 150,
        address: 'Kampintori 1, 00100 Helsinki',
      ),
      // Helsinki - Kalasatama (Virta)
      ChargingStation(
        id: 'fin_virta_hki_kalasatama',
        name: 'Virta Kalasatama',
        dataSource: 'Mock',
        operator: 'Virta',
        latitude: 60.1840,
        longitude: 25.0000,
        pricePerKwh: 0.47,
        available: true,
        plugTypes: ['CCS', 'Type 2'],
        powerKw: 120,
        address: 'Kalasatamanranta 8, 00680 Helsinki',
      ),
      // Espoo - Tapiola (Recharge Fast)
      ChargingStation(
        id: 'fin_recharge_espoo_tapiola',
        name: 'Recharge Tapiola',
        dataSource: 'Mock',
        operator: 'Recharge',
        latitude: 60.1680,
        longitude: 24.7690,
        pricePerKwh: 0.55,
        available: true,
        plugTypes: ['CCS'],
        powerKw: 200,
        address: 'Tuomiokirkontie 1, 02100 Espoo',
      ),
      // Vantaa - Airport (Enlight)
      ChargingStation(
        id: 'fin_enlight_vantaa_airport',
        name: 'Enlight Helsinki Airport',
        dataSource: 'Mock',
        operator: 'Enlight',
        latitude: 60.3172,
        longitude: 25.0055,
        pricePerKwh: 0.69,
        available: true,
        plugTypes: ['CCS', 'Type 2', 'CHAdeMO'],
        powerKw: 175,
        address: 'Helsinki Airport, 01530 Vantaa',
      ),
      // Helsinki - Hakaniemi (K-Lataus)
      ChargingStation(
        id: 'fin_k_lataus_hki_hakaniemi',
        name: 'K-Lataus Hakaniemi',
        dataSource: 'Mock',
        operator: 'K-Lataus',
        latitude: 60.1805,
        longitude: 24.9590,
        pricePerKwh: 0.45,
        available: true,
        plugTypes: ['Type 2', 'CCS'],
        powerKw: 22,
        address: 'Hämeentie 147, 00560 Helsinki',
      ),
      // Espoo - Leppävaara (Fortum)
      ChargingStation(
        id: 'fin_fortum_espoo_leppavaara',
        name: 'Fortum Charge & Drive Leppävaara',
        dataSource: 'Mock',
        operator: 'Fortum',
        latitude: 60.2200,
        longitude: 24.8050,
        pricePerKwh: 0.42,
        available: true,
        plugTypes: ['CCS', 'Type 2'],
        powerKw: 150,
        address: 'Kilonkartanontie 3, 02610 Espoo',
      ),
      // Helsinki - Pasila (ABC)
      ChargingStation(
        id: 'fin_abc_hki_pasila',
        name: 'ABC Pasila',
        dataSource: 'Mock',
        operator: 'ABC',
        latitude: 60.2000,
        longitude: 24.9350,
        pricePerKwh: 0.58,
        available: false,
        plugTypes: ['CCS'],
        powerKw: 150,
        address: 'Pasilantie 7, 00410 Helsinki',
      ),
      // Tampere - Keskusta (Virta)
      ChargingStation(
        id: 'fin_virta_tampere_keskusta',
        name: 'Virta Tampere',
        dataSource: 'Mock',
        operator: 'Virta',
        latitude: 61.4978,
        longitude: 23.7610,
        pricePerKwh: 0.48,
        available: true,
        plugTypes: ['CCS', 'Type 2'],
        powerKw: 120,
        address: 'Hämeenkatu 1, 33100 Tampere',
      ),
      // Turku - Kauppatori (Recharge)
      ChargingStation(
        id: 'fin_recharge_turku_kauppatori',
        name: 'Recharge Turku',
        dataSource: 'Mock',
        operator: 'Recharge',
        latitude: 60.4548,
        longitude: 22.2603,
        pricePerKwh: 0.52,
        available: true,
        plugTypes: ['CCS'],
        powerKw: 150,
        address: 'Kauppatori 1, 20100 Turku',
      ),
      // Jyväskylä - Keskusta (K-Lataus)
      ChargingStation(
        id: 'fin_k_lataus_jyv_keskusta',
        name: 'K-Lataus Jyväskylä',
        dataSource: 'Mock',
        operator: 'K-Lataus',
        latitude: 62.2366,
        longitude: 25.7482,
        pricePerKwh: 0.46,
        available: true,
        plugTypes: ['Type 2', 'CCS'],
        powerKw: 50,
        address: 'Kauppakatu 21, 40100 Jyväskylä',
      ),
    ];

    return stations;
  }

  double calculateDistance(double lat1, double lon1, double lat2, double lon2) {
    const double earthRadiusKm = 6371;

    double dLat = _degreesToRadians(lat2 - lat1);
    double dLon = _degreesToRadians(lon2 - lon1);

    double a = sin(dLat / 2) * sin(dLat / 2) +
        cos(_degreesToRadians(lat1)) *
            cos(_degreesToRadians(lat2)) *
            sin(dLon / 2) *
            sin(dLon / 2);

    double c = 2 * atan2(sqrt(a), sqrt(1 - a));
    return earthRadiusKm * c;
  }

  double _degreesToRadians(double degrees) {
    return degrees * pi / 180;
  }
}

class _TariffLookup {
  final Map<String, double> pricesById;
  final Map<String, _TariffInfo> infoById;
  final Map<String, _TariffInfo> infoByOperator;

  const _TariffLookup({
    this.pricesById = const {},
    this.infoById = const {},
    this.infoByOperator = const {},
  });
}

class _TariffInfo {
  final double energyPrice;
  final List<String> components;

  const _TariffInfo({required this.energyPrice, this.components = const []});
}

class _OperatorInfo {
  final String name;
  final String? website;

  const _OperatorInfo({required this.name, this.website});
}
