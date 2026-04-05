class FilterOptions {
  final bool fastChargerOnly;
  final String chargingSpeedCategory;
  final Set<String> selectedPlugTypes;
  final Set<String> selectedOperators;
  final Set<String> selectedCapabilities;
  final String priceAvailability;
  final double maxDistance;
  final bool availableOnly;
  final double minVoltageV;

  FilterOptions({
    this.fastChargerOnly = false,
    this.chargingSpeedCategory = 'all',
    this.selectedPlugTypes = const {'Type 2', 'CCS', 'CHAdeMO'},
    this.selectedOperators = const {},
    this.selectedCapabilities = const {},
    this.priceAvailability = 'all',
    this.maxDistance = 50.0,
    this.availableOnly = true,
    this.minVoltageV = 0.0,
  });

  FilterOptions copyWith({
    bool? fastChargerOnly,
    String? chargingSpeedCategory,
    Set<String>? selectedPlugTypes,
    Set<String>? selectedOperators,
    Set<String>? selectedCapabilities,
    String? priceAvailability,
    double? maxDistance,
    bool? availableOnly,
    double? minVoltageV,
  }) {
    return FilterOptions(
      fastChargerOnly: fastChargerOnly ?? this.fastChargerOnly,
      chargingSpeedCategory:
          chargingSpeedCategory ?? this.chargingSpeedCategory,
      selectedPlugTypes: selectedPlugTypes ?? this.selectedPlugTypes,
        selectedOperators: selectedOperators ?? this.selectedOperators,
      selectedCapabilities:
          selectedCapabilities ?? this.selectedCapabilities,
      priceAvailability: priceAvailability ?? this.priceAvailability,
      maxDistance: maxDistance ?? this.maxDistance,
      availableOnly: availableOnly ?? this.availableOnly,
      minVoltageV: minVoltageV ?? this.minVoltageV,
    );
  }
}
