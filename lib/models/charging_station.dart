class ChargingStation {
  final String id;
  final String name;
  final String dataSource;
  final String operator;
  final String? operatorWebsite;
  final double latitude;
  final double longitude;
  final double pricePerKwh;
  final bool hasPrice;
  final bool available;
  final List<String> plugTypes;
  final int powerKw;
  final int voltageV;
  final String address;
  final Map<String, int> connectorCounts;
  final Map<String, double> typePrices;
  final Map<String, int> typeSpeedsKw;
  final Map<String, int> typeVoltagesV;
  final Map<String, List<String>> typePricingComponents;
  final List<String> capabilities;
  final bool hasAvailabilityData;
  final int availableEvses;
  final int totalEvses;
  final Map<String, int> evseStatusCounts;
  final bool hasMultiComponentPricing;
  final List<String> pricingComponents;

  ChargingStation({
    required this.id,
    required this.name,
    this.dataSource = 'AFIR',
    required this.operator,
    this.operatorWebsite,
    required this.latitude,
    required this.longitude,
    required this.pricePerKwh,
    this.hasPrice = true,
    required this.available,
    required this.plugTypes,
    required this.powerKw,
    this.voltageV = 400,
    required this.address,
    this.connectorCounts = const {},
    this.typePrices = const {},
    this.typeSpeedsKw = const {},
    this.typeVoltagesV = const {},
    this.typePricingComponents = const {},
    this.capabilities = const [],
    this.hasAvailabilityData = false,
    this.availableEvses = 0,
    this.totalEvses = 0,
    this.evseStatusCounts = const {},
    this.hasMultiComponentPricing = false,
    this.pricingComponents = const [],
  });

  bool isFastCharger() => powerKw > 50;

  Map<String, int> get effectiveConnectorCounts {
    if (connectorCounts.isNotEmpty) {
      return connectorCounts;
    }

    final counts = <String, int>{};
    for (final type in plugTypes) {
      counts[type] = (counts[type] ?? 0) + 1;
    }
    return counts;
  }

  Map<String, double> get effectiveTypePrices {
    if (typePrices.isNotEmpty) {
      return typePrices;
    }

    if (!hasPrice) {
      return const {};
    }

    return {
      for (final entry in effectiveConnectorCounts.entries) entry.key: pricePerKwh,
    };
  }

  Map<String, int> get effectiveTypeSpeedsKw {
    if (typeSpeedsKw.isNotEmpty) {
      return typeSpeedsKw;
    }

    return {
      for (final entry in effectiveConnectorCounts.entries) entry.key: powerKw,
    };
  }

  Map<String, int> get effectiveTypeVoltagesV {
    if (typeVoltagesV.isNotEmpty) {
      return typeVoltagesV;
    }

    return {
      for (final entry in effectiveConnectorCounts.entries) entry.key: voltageV,
    };
  }

  factory ChargingStation.fromJson(Map<String, dynamic> json) {
    // 1. IMPORTANT: In GeoJSON, all data is inside 'properties'
    final props = json['properties'] as Map<String, dynamic>? ?? {};
    final geometry = json['geometry'] as Map<String, dynamic>? ?? {};
    final coordinates = geometry['coordinates'] as List? ?? [0.0, 0.0];

    // 2. This helper fixes the "_JsonMap" error by checking if the value is a Map
    String parseLocalized(dynamic value, String fallback) {
      if (value == null) return fallback;
      if (value is String) return value;
      if (value is Map) {
        // Digitraffic uses {"fi": "...", "en": "..."}
        return value['fi']?.toString() ?? 
               value['en']?.toString() ?? 
               value.values.first?.toString() ?? 
               fallback;
      }
      return value.toString();
    }

    try {
      final parsedPrice =
          (props['price'] is num) ? (props['price'] as num).toDouble() : 0.0;
      final hasParsedPrice = parsedPrice > 0;
      final evses = (props['evses'] as List?) ?? const [];
      final parsedCapabilities = <String>{};
      for (final evse in evses) {
        if (evse is! Map) {
          continue;
        }
        final caps = (evse['capabilities'] as List?) ?? const [];
        for (final cap in caps) {
          final value = cap?.toString();
          if (value != null && value.isNotEmpty) {
            parsedCapabilities.add(value);
          }
        }
      }

      return ChargingStation(
        // Use 'props' for everything except geometry
        id: (json['id'] ?? props['id'] ?? 'unknown').toString(),
        name: parseLocalized(props['name'], 'Latausasema'),
        operator: parseLocalized(props['operator']?['name'] ?? props['operator'], 'Tuntematon'),
        
        // GeoJSON coordinates are [Longitude, Latitude]
        longitude: (coordinates[0] as num).toDouble(),
        latitude: (coordinates[1] as num).toDouble(),
        
        // Safety for price: Digitraffic AFIR prices can be complex
        pricePerKwh: hasParsedPrice ? parsedPrice : 0.0,
        hasPrice: hasParsedPrice,
            
        available: props['status'] == 'AVAILABLE' || (props['available'] == true),
        
        plugTypes: (props['connectors'] as List?)
                ?.map((c) {
                  final standard = parseLocalized(c['standard'], 'Type 2').toUpperCase();
                  if (standard.contains('COMBO') ||
                      standard.contains('CCS') ||
                      standard.contains('T2_COMBO')) {
                    return 'CCS';
                  }
                  if (standard.contains('CHADEMO')) {
                    return 'CHAdeMO';
                  }
                  if (standard.contains('IEC_62196_T2') ||
                      standard.contains('TYPE_2') ||
                      standard.contains('TYPE2') ||
                      standard.endsWith('_T2')) {
                    return 'Type 2';
                  }
                  return parseLocalized(c['standard'], 'Type 2');
                })
                .toList() ?? ['Type 2'],
        connectorCounts: {
          for (final type in ((props['connectors'] as List?)
                      ?.map((c) => parseLocalized(c['standard'], 'Type 2'))
                      .toList() ??
                  ['Type 2']))
            type: ((((props['connectors'] as List?)
                            ?.map((c) => parseLocalized(c['standard'], 'Type 2'))
                            .toList() ??
                        ['Type 2'])
                    .where((t) => t == type)
                    .length))
        },
        typePrices: {
          for (final type in ((props['connectors'] as List?)
                      ?.map((c) => parseLocalized(c['standard'], 'Type 2'))
                      .toList() ??
                  ['Type 2']))
          if (hasParsedPrice) type: parsedPrice,
        },
        typeSpeedsKw: {
          for (final type in ((props['connectors'] as List?)
                      ?.map((c) => parseLocalized(c['standard'], 'Type 2'))
                      .toList() ??
                  ['Type 2']))
            type: (props['max_power'] ?? props['power'] ?? 22) as int,
        },
        typeVoltagesV: {
          for (final type in ((props['connectors'] as List?)
                      ?.map((c) => parseLocalized(c['standard'], 'Type 2'))
                      .toList() ??
                  ['Type 2']))
            type: (props['max_voltage'] ?? props['voltage'] ?? 400) as int,
        },
          capabilities: parsedCapabilities.toList()..sort(),
                
        powerKw: (props['max_power'] ?? props['power'] ?? 22) as int,
        voltageV: (props['max_voltage'] ?? props['voltage'] ?? 400) as int,
        address: parseLocalized(props['address']?['street'] ?? props['address'], 'Ei osoitetta'),
      );
    } catch (e) {
      // If it still fails, this will tell you exactly WHICH part of the JSON broke
      print("❌ CRASHED during parsing! Error: $e");
      print("JSON properties: $props");
      rethrow;
    }
  }
}